--!strict
-- The character creator: after a new astronaut spawns, a panel lets them pick
-- a first and last name, skin tone, hair style and colour, and a classic
-- Roblox face.
--
-- While it is open the character can't move and the camera looks at their
-- face, so each pick shows up straight away. The server does the real work
-- (see server AppearanceSystem): it checks every pick, filters the names and
-- puts the look on the character for everyone to see.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local CharacterOptions = require(Shared:WaitForChild("CharacterOptions"))

type Looks = CharacterOptions.Looks
type Swatch = CharacterOptions.Swatch
type Face = CharacterOptions.Face

local COLOR_PANEL = Color3.fromRGB(20, 14, 36)
local COLOR_FIELD = Color3.fromRGB(38, 28, 62)
local COLOR_ACCENT = Color3.fromRGB(170, 110, 255)
local COLOR_TEXT = Color3.fromRGB(245, 240, 255)
local COLOR_MUTED = Color3.fromRGB(170, 155, 205)
local COLOR_ERROR = Color3.fromRGB(255, 120, 130)
local COLOR_OK = Color3.fromRGB(120, 230, 160)

local PANEL_WIDTH = 360
local PREVIEW_INTERVAL = 0.15
local CAMERA_STEP_NAME = "CharacterCreatorCamera"

local CharacterCreatorController = {}

local player = Players.LocalPlayer
local looks: Looks = table.clone(CharacterOptions.DEFAULT_LOOKS)
local isOpen = false
local gui: ScreenGui? = nil
local previewRemote: RemoteEvent? = nil
local saveRemote: RemoteFunction? = nil
local previewQueued = false
local lastPreview = 0

-- Small UI helpers -----------------------------------------------------------

local function round(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function text(
	parent: Instance,
	value: string,
	size: number,
	color: Color3,
	font: Enum.Font
): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, 0, 0, size + 6)
	l.Font = font
	l.Text = value
	l.TextSize = size
	l.TextColor3 = color
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextWrapped = true
	l.Parent = parent
	return l
end

local function sectionTitle(parent: Instance, value: string)
	text(parent, string.upper(value), 13, COLOR_MUTED, Enum.Font.GothamBold)
end

local function nameField(parent: Instance, placeholder: string): TextBox
	local box = Instance.new("TextBox")
	box.Size = UDim2.new(1, 0, 0, 40)
	box.BackgroundColor3 = COLOR_FIELD
	box.Font = Enum.Font.GothamMedium
	box.TextSize = 18
	box.TextColor3 = COLOR_TEXT
	box.PlaceholderText = placeholder
	box.PlaceholderColor3 = COLOR_MUTED
	box.Text = ""
	box.ClearTextOnFocus = false
	box.TextXAlignment = Enum.TextXAlignment.Left
	round(box, 8)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 12)
	pad.Parent = box
	-- Keep it short as they type; the server checks again.
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if #box.Text > CharacterOptions.NAME_MAX_LENGTH then
			box.Text = string.sub(box.Text, 1, CharacterOptions.NAME_MAX_LENGTH)
		end
	end)
	box.Parent = parent
	return box
end

-- Preview ------------------------------------------------------------------

-- Sends the current picks to the server, at most every PREVIEW_INTERVAL
-- seconds, always ending on the latest pick.
local function sendPreview()
	if previewQueued then
		return
	end
	local remaining = PREVIEW_INTERVAL - (os.clock() - lastPreview)
	previewQueued = true
	task.delay(math.max(remaining, 0), function()
		previewQueued = false
		lastPreview = os.clock()
		local remote = previewRemote
		if remote then
			remote:FireServer(looks)
		end
	end)
end

-- A row of colour circles. Calls onPick with the chosen number.
local function swatchRow(
	parent: Instance,
	swatches: { Swatch },
	selected: number,
	onPick: (number) -> ()
)
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.fromScale(1, 0)
	row.AutomaticSize = Enum.AutomaticSize.Y
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(34, 34)
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = row

	local strokes: { UIStroke } = {}
	local function highlight(index: number)
		for i, stroke in strokes do
			stroke.Enabled = i == index
		end
	end

	for i, swatch in swatches do
		local b = Instance.new("TextButton")
		b.Name = swatch.name
		b.LayoutOrder = i
		b.Text = ""
		b.AutoButtonColor = true
		b.BackgroundColor3 = swatch.color
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = b
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Color = Color3.new(1, 1, 1)
		stroke.Thickness = 3
		stroke.Parent = b
		strokes[i] = stroke
		b.Activated:Connect(function()
			highlight(i)
			onPick(i)
		end)
		b.Parent = row
	end
	highlight(selected)
	row.Parent = parent
end

-- A grid of face pictures (Roblox's own thumbnails of the catalog items),
-- with the name of the chosen face under it.
local function facePicker(
	parent: Instance,
	faces: { Face },
	selected: number,
	onPick: (number) -> ()
)
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.fromScale(1, 0)
	row.AutomaticSize = Enum.AutomaticSize.Y
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(70, 70)
	grid.CellPadding = UDim2.fromOffset(10, 10)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = row

	local nameLabel: TextLabel? = nil
	local strokes: { UIStroke } = {}
	local function highlight(index: number)
		for i, stroke in strokes do
			stroke.Enabled = i == index
		end
		if nameLabel then
			nameLabel.Text = faces[index].name
		end
	end

	for i, face in faces do
		local b = Instance.new("ImageButton")
		b.Name = face.name
		b.LayoutOrder = i
		b.BackgroundColor3 = Color3.fromRGB(235, 228, 245)
		b.Image = `rbxthumb://type=Asset&id={face.assetId}&w=150&h=150`
		b.ScaleType = Enum.ScaleType.Fit
		round(b, 12)
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Color = COLOR_ACCENT
		stroke.Thickness = 3
		stroke.Parent = b
		strokes[i] = stroke
		b.Activated:Connect(function()
			highlight(i)
			onPick(i)
		end)
		b.Parent = row
	end
	row.Parent = parent
	-- The chosen face's name, under the grid.
	nameLabel = text(parent, "", 14, COLOR_TEXT, Enum.Font.GothamMedium)
	highlight(selected)
end

-- "<  Short  >" picker for hair styles.
local function stylePicker(parent: Instance)
	local row = Instance.new("Frame")
	row.BackgroundColor3 = COLOR_FIELD
	row.Size = UDim2.new(1, 0, 0, 40)
	round(row, 8)

	local nameLabel = Instance.new("TextLabel")
	nameLabel.BackgroundTransparency = 1
	nameLabel.Size = UDim2.new(1, -96, 1, 0)
	nameLabel.Position = UDim2.fromOffset(48, 0)
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 18
	nameLabel.TextColor3 = COLOR_TEXT
	nameLabel.Parent = row

	local styles = CharacterOptions.HAIR_STYLES
	local function refresh()
		nameLabel.Text = styles[looks.hairStyle].name
	end

	local function arrow(label: string, x: number, step: number)
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(40, 32)
		b.AnchorPoint = Vector2.new(x, 0.5)
		b.Position = UDim2.new(x, if x == 0 then 4 else -4, 0.5, 0)
		b.BackgroundColor3 = COLOR_ACCENT
		b.Font = Enum.Font.GothamBold
		b.TextSize = 20
		b.TextColor3 = COLOR_TEXT
		b.Text = label
		round(b, 6)
		b.Activated:Connect(function()
			looks.hairStyle = (looks.hairStyle - 1 + step) % #styles + 1
			refresh()
			sendPreview()
		end)
		b.Parent = row
	end
	arrow("<", 0, -1)
	arrow(">", 1, 1)
	refresh()
	row.Parent = parent
end

-- Camera and controls ---------------------------------------------------------

local function getControls(): any
	local playerScripts = player:WaitForChild("PlayerScripts")
	local module = playerScripts:WaitForChild("PlayerModule", 5)
	if not module or not module:IsA("ModuleScript") then
		return nil
	end
	local ok, playerModule = pcall(require, module)
	if not ok then
		return nil
	end
	return (playerModule :: any):GetControls()
end

local function setControlsEnabled(enabled: boolean)
	local controls = getControls()
	if controls then
		if enabled then
			controls:Enable()
		else
			controls:Disable()
		end
	end
end

local function startCamera()
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	RunService:BindToRenderStep(CAMERA_STEP_NAME, Enum.RenderPriority.Camera.Value + 1, function()
		local character = player.Character
		local rootPart = character and character:FindFirstChild("HumanoidRootPart")
		if not rootPart or not rootPart:IsA("BasePart") then
			return
		end
		-- In front of the face, shifted right so the character sits on the
		-- left of the screen, clear of the panel.
		local face = rootPart.Position + Vector3.new(0, 1.4, 0)
		local eye = face + rootPart.CFrame.LookVector * 6.5 + Vector3.new(0, 0.3, 0)
		camera.CFrame = CFrame.lookAt(eye, face) * CFrame.new(1.7, 0, 0)
	end)
end

local function stopCamera()
	RunService:UnbindFromRenderStep(CAMERA_STEP_NAME)
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
end

-- Panel ---------------------------------------------------------------------

local function close()
	if not isOpen then
		return
	end
	isOpen = false
	stopCamera()
	task.spawn(setControlsEnabled, true)
	local screen = gui
	gui = nil
	if screen then
		local panel = screen:FindFirstChild("Panel")
		if panel and panel:IsA("Frame") then
			TweenService:Create(
				panel,
				TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Position = UDim2.new(1, PANEL_WIDTH + 40, 0.5, 0) }
			):Play()
		end
		task.delay(0.4, function()
			screen:Destroy()
		end)
	end
end

local function open()
	if isOpen then
		return
	end
	isOpen = true

	local screen = Instance.new("ScreenGui")
	screen.Name = "CharacterCreator"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 50
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(1, 0.5)
	panel.Position = UDim2.new(1, PANEL_WIDTH + 40, 0.5, 0)
	panel.Size = UDim2.new(0, PANEL_WIDTH, 0.9, 0)
	panel.BackgroundColor3 = COLOR_PANEL
	panel.BackgroundTransparency = 0.08
	round(panel, 16)
	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MaxSize = Vector2.new(PANEL_WIDTH, 720)
	sizeLimit.Parent = panel
	local border = Instance.new("UIStroke")
	border.Color = COLOR_ACCENT
	border.Transparency = 0.5
	border.Thickness = 2
	border.Parent = panel
	panel.Parent = screen

	-- Scrolls on small screens.
	local scroll = Instance.new("ScrollingFrame")
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Size = UDim2.new(1, 0, 1, -84)
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = COLOR_ACCENT
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 20)
	pad.PaddingLeft = UDim.new(0, 20)
	pad.PaddingRight = UDim.new(0, 20)
	pad.PaddingBottom = UDim.new(0, 12)
	pad.Parent = scroll
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = scroll
	scroll.Parent = panel

	text(scroll, "Create your astronaut", 24, COLOR_TEXT, Enum.Font.GothamBlack)
	text(scroll, "This is how the crew will see you.", 14, COLOR_MUTED, Enum.Font.Gotham)

	sectionTitle(scroll, "First name")
	local firstBox = nameField(scroll, "e.g. Nova")
	sectionTitle(scroll, "Last name")
	local lastBox = nameField(scroll, "e.g. Vega")

	sectionTitle(scroll, "Skin tone")
	swatchRow(scroll, CharacterOptions.SKIN_TONES, looks.skinTone, function(i)
		looks.skinTone = i
		sendPreview()
	end)

	sectionTitle(scroll, "Hair")
	stylePicker(scroll)

	sectionTitle(scroll, "Hair colour")
	swatchRow(scroll, CharacterOptions.HAIR_COLORS, looks.hairColor, function(i)
		looks.hairColor = i
		sendPreview()
	end)

	sectionTitle(scroll, "Face")
	facePicker(scroll, CharacterOptions.FACES, looks.face, function(i)
		looks.face = i
		sendPreview()
	end)

	-- Keep the list in the order it was built.
	for i, child in scroll:GetChildren() do
		if child:IsA("GuiObject") then
			child.LayoutOrder = i
		end
	end

	-- Footer: message line and the confirm button, always visible.
	local status = Instance.new("TextLabel")
	status.Name = "Status"
	status.BackgroundTransparency = 1
	status.AnchorPoint = Vector2.new(0.5, 1)
	status.Position = UDim2.new(0.5, 0, 1, -64)
	status.Size = UDim2.new(1, -40, 0, 18)
	status.Font = Enum.Font.GothamMedium
	status.TextSize = 14
	status.TextColor3 = COLOR_ERROR
	status.TextWrapped = true
	status.Text = ""
	status.Parent = panel

	local confirm = Instance.new("TextButton")
	confirm.Name = "Confirm"
	confirm.AnchorPoint = Vector2.new(0.5, 1)
	confirm.Position = UDim2.new(0.5, 0, 1, -14)
	confirm.Size = UDim2.new(1, -40, 0, 46)
	confirm.BackgroundColor3 = COLOR_ACCENT
	confirm.Font = Enum.Font.GothamBold
	confirm.TextSize = 20
	confirm.TextColor3 = COLOR_TEXT
	confirm.Text = "Start my mission"
	round(confirm, 23)
	confirm.Parent = panel

	local busy = false
	confirm.Activated:Connect(function()
		local remote = saveRemote
		if busy or not remote then
			return
		end
		local first, firstError = CharacterOptions.cleanName(firstBox.Text, "First name")
		local last, lastError = CharacterOptions.cleanName(lastBox.Text, "Last name")
		if not first or not last then
			status.TextColor3 = COLOR_ERROR
			status.Text = firstError or lastError or ""
			return
		end
		busy = true
		confirm.Text = "Checking..."
		status.Text = ""
		local ok, saved, message = pcall(function()
			return remote:InvokeServer(first, last, looks)
		end)
		busy = false
		confirm.Text = "Start my mission"
		if ok and saved == true then
			status.TextColor3 = COLOR_OK
			status.Text = if typeof(message) == "string" then message else ""
			task.delay(0.8, close)
		else
			status.TextColor3 = COLOR_ERROR
			status.Text = if ok and typeof(message) == "string"
				then message
				else "Couldn't reach the server. Try again."
		end
	end)

	screen.Parent = player:WaitForChild("PlayerGui")
	gui = screen

	TweenService:Create(
		panel,
		TweenInfo.new(0.5, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ Position = UDim2.new(1, -24, 0.5, 0) }
	):Play()

	startCamera()
	task.spawn(setControlsEnabled, false)
	sendPreview()
end

local function needsCreator(): boolean
	return Config.CharacterCreator.ENABLED
		and player:GetAttribute(CharacterOptions.SAVED_ATTRIBUTE) ~= true
end

local function onCharacterAdded(character: Model)
	if not needsCreator() then
		return
	end
	character:WaitForChild("HumanoidRootPart", 10)
	if isOpen then
		-- Died with the panel open: keep it, the camera follows the new body.
		sendPreview()
		return
	end
	open()
end

function CharacterCreatorController.init() end

function CharacterCreatorController.start()
	if not Config.CharacterCreator.ENABLED then
		return
	end
	local remotes = ReplicatedStorage:WaitForChild(CharacterOptions.REMOTES_FOLDER)
	previewRemote = remotes:WaitForChild(CharacterOptions.PREVIEW_REMOTE) :: RemoteEvent
	saveRemote = remotes:WaitForChild(CharacterOptions.SAVE_REMOTE) :: RemoteFunction

	player.CharacterAdded:Connect(onCharacterAdded)
	if player.Character then
		task.spawn(onCharacterAdded, player.Character)
	end
end

return CharacterCreatorController
