--!strict
-- The crew tablet: shows today's tasks on the tablet in the astronaut's hand
-- and in a bigger on-screen view (press Q or tap the Tablet button).
--
-- Read-only: the server owns task progress and publishes it as the player
-- attribute "DailyTasks". This controller only draws it, marks the consoles
-- for your next steps, and hides prompts on consoles you have no job at.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local DailyTasks = require(Shared:WaitForChild("DailyTasks"))

type DailyState = DailyTasks.DailyState
type Progress = DailyTasks.Progress

local TaskConfig = Config.Tasks
local TabletConfig = Config.Tablet

local TOOL_NAME = "CrewTablet"
local PROMPT_NAME = "TaskPrompt"
local MARKER_NAME = "TaskMarker"
local ACTION_NAME = "ToggleCrewTablet"

local COLOR_BEZEL = Color3.fromRGB(24, 26, 34)
local COLOR_SCREEN = Color3.fromRGB(12, 18, 32)
local COLOR_ACCENT = Color3.fromRGB(110, 170, 255)
local COLOR_TEXT = Color3.fromRGB(230, 236, 245)
local COLOR_MUTED = Color3.fromRGB(140, 150, 170)
local COLOR_DONE = Color3.fromRGB(110, 230, 150)
local COLOR_OUTSIDE = Color3.fromRGB(255, 190, 90)
local COLOR_MARKER = Color3.fromRGB(255, 214, 80)

local TabletController = {}

local player = Players.LocalPlayer
local state: DailyState? = nil
local previousDone: { [string]: boolean } = {}

local bigGui: ScreenGui? = nil
local bigList: Frame? = nil
local bigHeader: TextLabel? = nil
local bigFooter: TextLabel? = nil
local toast: TextLabel? = nil
local screenGui: SurfaceGui? = nil
local screenList: Frame? = nil
local screenHeader: TextLabel? = nil

-- Small UI helpers -----------------------------------------------------------

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function label(parent: Instance, name: string, textSize: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.Gotham
	l.TextColor3 = COLOR_TEXT
	l.TextSize = textSize
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Center
	l.RichText = true
	l.Parent = parent
	return l
end

local function formatDuration(seconds: number): string
	local hours = seconds // 3600
	local minutes = (seconds % 3600) // 60
	if hours > 0 then
		return `{hours}h {minutes}m`
	elseif minutes > 0 then
		return `{minutes}m {seconds % 60}s`
	end
	return `{seconds}s`
end

-- Builds the inside of a tablet screen: a header line and a list frame.
local function buildScreen(parent: GuiObject, scale: number): (TextLabel, Frame)
	local padding = Instance.new("UIPadding")
	local pad = UDim.new(0, math.floor(12 * scale))
	padding.PaddingLeft = pad
	padding.PaddingRight = pad
	padding.PaddingTop = pad
	padding.PaddingBottom = pad
	padding.Parent = parent

	local header = label(parent, "Header", math.floor(16 * scale))
	header.Font = Enum.Font.GothamBold
	header.TextColor3 = COLOR_ACCENT
	header.Size = UDim2.new(1, 0, 0, math.floor(22 * scale))

	local list = Instance.new("Frame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.Position = UDim2.fromOffset(0, math.floor(28 * scale))
	list.Size = UDim2.new(1, 0, 1, -math.floor(28 * scale))
	list.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, math.floor(5 * scale))
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	return header, list
end

-- Draws one task row: a check box, the task name, and where to go next.
local function addRow(list: Frame, index: number, progress: Progress, scale: number)
	local def = DailyTasks.get(progress.id)
	if not def then
		return
	end
	local done = DailyTasks.isDone(progress)
	local rowHeight = math.floor(38 * scale)

	local row = Instance.new("Frame")
	row.Name = `Task{index}`
	row.LayoutOrder = index
	row.BackgroundColor3 = Color3.new(1, 1, 1)
	row.BackgroundTransparency = 0.94
	row.Size = UDim2.new(1, 0, 0, rowHeight)
	row.Parent = list
	corner(row, math.floor(6 * scale))

	local box = Instance.new("Frame")
	box.Name = "Check"
	local boxSize = math.floor(16 * scale)
	box.Size = UDim2.fromOffset(boxSize, boxSize)
	box.Position = UDim2.new(0, math.floor(8 * scale), 0.5, -boxSize // 2)
	box.BackgroundColor3 = if done then COLOR_DONE else COLOR_SCREEN
	box.Parent = row
	corner(box, math.floor(4 * scale))
	local stroke = Instance.new("UIStroke")
	stroke.Color = if done then COLOR_DONE else COLOR_MUTED
	stroke.Thickness = math.max(1, math.floor(1.5 * scale))
	stroke.Parent = box

	local textLeft = math.floor(32 * scale)
	local name = label(row, "Name", math.floor(14 * scale))
	name.Font = Enum.Font.GothamMedium
	name.Position = UDim2.fromOffset(textLeft, math.floor(3 * scale))
	name.Size = UDim2.new(1, -textLeft - math.floor(48 * scale), 0, math.floor(18 * scale))
	name.TextTruncate = Enum.TextTruncate.AtEnd
	name.Text = if done then `<s>{def.name}</s>` else def.name
	name.TextColor3 = if done then COLOR_MUTED else COLOR_TEXT

	local detail = label(row, "Detail", math.floor(12 * scale))
	detail.Position = UDim2.fromOffset(textLeft, math.floor(20 * scale))
	detail.Size = UDim2.new(1, -textLeft - math.floor(8 * scale), 0, math.floor(15 * scale))
	detail.TextTruncate = Enum.TextTruncate.AtEnd
	local nextStep = DailyTasks.nextStep(progress)
	if done then
		detail.Text = `Done · {def.room}`
		detail.TextColor3 = COLOR_MUTED
	elseif nextStep then
		local room = nextStep.room or def.room
		local outside = if nextStep.outside ~= nil then nextStep.outside else def.outside
		detail.Text = `{nextStep.action} · {room}`
		detail.TextColor3 = if outside then COLOR_OUTSIDE else COLOR_MUTED
	end

	if #def.steps > 1 then
		local steps = label(row, "Steps", math.floor(12 * scale))
		steps.TextXAlignment = Enum.TextXAlignment.Right
		steps.Position = UDim2.new(1, -math.floor(46 * scale), 0, math.floor(3 * scale))
		steps.Size = UDim2.fromOffset(math.floor(38 * scale), math.floor(18 * scale))
		steps.Text = `{progress.done}/{#def.steps}`
		steps.TextColor3 = if done then COLOR_DONE else COLOR_ACCENT
	end
end

local function drawList(list: Frame, scale: number)
	for _, child in list:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local current = state
	if not current then
		return
	end
	for index, progress in current.tasks do
		addRow(list, index, progress, scale)
	end
end

local function headerText(): string
	local current = state
	if not current then
		return "CREW TABLET · syncing…"
	end
	return `TODAY'S TASKS · {DailyTasks.countDone(current)}/{#current.tasks} done`
end

-- Big on-screen view -----------------------------------------------------------

local function buildBigView(parent: Instance)
	local gui = Instance.new("ScreenGui")
	gui.Name = "CrewTabletView"
	gui.ResetOnSpawn = false
	-- Hidden until the astronaut presses the tablet key.
	gui.Enabled = false
	gui.Parent = parent

	-- Tablet bezel.
	local bezel = Instance.new("Frame")
	bezel.Name = "Tablet"
	bezel.AnchorPoint = Vector2.new(0, 0)
	bezel.Position = UDim2.fromOffset(16, 16)
	bezel.Size = UDim2.fromOffset(380, 340)
	bezel.BackgroundColor3 = COLOR_BEZEL
	bezel.Parent = gui
	corner(bezel, 18)
	local bezelStroke = Instance.new("UIStroke")
	bezelStroke.Color = Color3.fromRGB(70, 76, 92)
	bezelStroke.Thickness = 2
	bezelStroke.Parent = bezel

	-- Screen inside the bezel.
	local screen = Instance.new("Frame")
	screen.Name = "Screen"
	screen.Position = UDim2.fromOffset(10, 10)
	screen.Size = UDim2.new(1, -20, 1, -34)
	screen.BackgroundColor3 = COLOR_SCREEN
	screen.Parent = bezel
	corner(screen, 10)
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(Color3.fromRGB(26, 36, 64), COLOR_SCREEN)
	gradient.Rotation = 90
	gradient.Parent = screen

	local header, list = buildScreen(screen, 1)

	-- Footer on the bezel: reset timer and the key hint.
	local footer = label(bezel, "Footer", 12)
	footer.TextColor3 = COLOR_MUTED
	footer.TextXAlignment = Enum.TextXAlignment.Center
	footer.Position = UDim2.new(0, 10, 1, -22)
	footer.Size = UDim2.new(1, -20, 0, 18)

	-- Toast for finished tasks, centred near the top of the screen.
	local toastLabel = label(gui, "Toast", 18)
	toastLabel.Font = Enum.Font.GothamBold
	toastLabel.TextColor3 = COLOR_DONE
	toastLabel.TextXAlignment = Enum.TextXAlignment.Center
	toastLabel.AnchorPoint = Vector2.new(0.5, 0)
	toastLabel.Position = UDim2.new(0.5, 0, 0, 70)
	toastLabel.Size = UDim2.fromOffset(500, 30)
	toastLabel.TextTransparency = 1
	toastLabel.TextStrokeTransparency = 1
	toastLabel.TextStrokeColor3 = Color3.new(0, 0, 0)

	bigGui = gui
	bigList = list
	bigHeader = header
	bigFooter = footer
	toast = toastLabel
end

local function showToast(text: string)
	local t = toast
	if not t then
		return
	end
	t.Text = text
	t.TextTransparency = 0
	t.TextStrokeTransparency = 0.5
	local fade = TweenService:Create(
		t,
		TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 2.5),
		{ TextTransparency = 1, TextStrokeTransparency = 1 }
	)
	fade:Play()
end

-- Screen on the tablet in your hand --------------------------------------------

local function attachHandScreen(tool: Tool)
	local handle = tool:WaitForChild("Handle", 10)
	if not handle or not handle:IsA("BasePart") then
		return
	end
	if screenGui then
		screenGui:Destroy()
	end

	local gui = Instance.new("SurfaceGui")
	gui.Name = "CrewTabletScreen"
	gui.Adornee = handle
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(450, 315)
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local screen = Instance.new("Frame")
	screen.Name = "Screen"
	screen.Size = UDim2.fromScale(1, 1)
	screen.BackgroundColor3 = COLOR_SCREEN
	screen.Parent = gui

	local header, list = buildScreen(screen, 0.95)
	screenGui = gui
	screenList = list
	screenHeader = header

	header.Text = headerText()
	drawList(list, 0.95)

	-- Clicking with the tablet out opens the big view too.
	tool.Activated:Connect(function()
		local big = bigGui
		if big then
			big.Enabled = not big.Enabled
		end
	end)
end

local function watchCharacter(character: Model)
	local existing = character:FindFirstChild(TOOL_NAME)
	if existing and existing:IsA("Tool") then
		task.spawn(attachHandScreen, existing)
	end
	character.ChildAdded:Connect(function(child)
		if child.Name == TOOL_NAME and child:IsA("Tool") then
			attachHandScreen(child)
		end
	end)
end

-- Consoles: mark the ones you have a job at, hide the rest ------------------

local function nextStations(): { [string]: boolean }
	local set: { [string]: boolean } = {}
	local current = state
	if not current then
		return set
	end
	for _, progress in current.tasks do
		local step = DailyTasks.nextStep(progress)
		if step then
			set[step.station] = true
		end
	end
	return set
end

local function getMarker(station: BasePart): BillboardGui
	local existing = station:FindFirstChild(MARKER_NAME)
	if existing and existing:IsA("BillboardGui") then
		return existing
	end
	local marker = Instance.new("BillboardGui")
	marker.Name = MARKER_NAME
	marker.Size = UDim2.fromOffset(28, 28)
	marker.StudsOffsetWorldSpace = Vector3.new(0, station.Size.Y / 2 + 2.5, 0)
	marker.AlwaysOnTop = true
	marker.MaxDistance = 400
	marker.LightInfluence = 0
	marker.Parent = station

	local diamond = Instance.new("Frame")
	diamond.AnchorPoint = Vector2.new(0.5, 0.5)
	diamond.Position = UDim2.fromScale(0.5, 0.5)
	diamond.Size = UDim2.fromOffset(16, 16)
	diamond.Rotation = 45
	diamond.BackgroundColor3 = COLOR_MARKER
	diamond.Parent = marker
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Thickness = 2
	stroke.Parent = diamond
	return marker
end

local function updateStation(station: Instance, wanted: { [string]: boolean })
	if not station:IsA("BasePart") then
		return
	end
	local stationId = station:GetAttribute(TaskConfig.STATION_ID_ATTRIBUTE)
	local active = typeof(stationId) == "string" and wanted[stationId] == true
	-- These are local changes: they only affect what this player sees.
	local prompt = station:FindFirstChild(PROMPT_NAME)
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Enabled = active
	end
	getMarker(station).Enabled = active
end

local function updateStations()
	local wanted = nextStations()
	for _, station in CollectionService:GetTagged(TaskConfig.STATION_TAG) do
		updateStation(station, wanted)
	end
end

local function watchStation(station: Instance)
	updateStation(station, nextStations())
	-- The server adds the prompt a moment after the console appears.
	station.ChildAdded:Connect(function(child)
		if child.Name == PROMPT_NAME then
			updateStation(station, nextStations())
		end
	end)
end

-- State --------------------------------------------------------------------

local function readState(): DailyState?
	local raw = player:GetAttribute(TaskConfig.STATE_ATTRIBUTE)
	if typeof(raw) ~= "string" then
		return nil
	end
	local ok, decoded = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	return if ok then DailyTasks.parse(decoded) else nil
end

local function refresh()
	local old = state
	state = readState()
	local current = state

	-- Celebrate tasks that just finished (not on first load or a new day).
	local done: { [string]: boolean } = {}
	if current then
		for _, progress in current.tasks do
			done[progress.id] = DailyTasks.isDone(progress)
		end
		if old and old.day == current.day then
			for id, isDone in done do
				local def = DailyTasks.get(id)
				if isDone and not previousDone[id] and def then
					local count = DailyTasks.countDone(current)
					if count == #current.tasks then
						showToast("All tasks done for today. Nice work, astronaut!")
					else
						showToast(`Task complete: {def.name}`)
					end
				end
			end
		elseif old and old.day ~= current.day then
			showToast("A new day: fresh tasks on your tablet")
		end
	end
	previousDone = done

	local text = headerText()
	if bigHeader then
		bigHeader.Text = text
	end
	if screenHeader then
		screenHeader.Text = text
	end
	if bigList then
		drawList(bigList, 1)
	end
	if screenList then
		drawList(screenList, 0.95)
	end
	updateStations()
end

local function updateFooter()
	local footer = bigFooter
	if not footer then
		return
	end
	local left = DailyTasks.secondsUntilReset(os.time(), TaskConfig.DAY_LENGTH_SECONDS)
	footer.Text = `New tasks in {formatDuration(left)} · {TabletConfig.TOGGLE_KEY.Name} to hide`
end

local function hideBackpackBar()
	-- The tablet must stay in hand, so hide the tool bar. SetCoreGuiEnabled
	-- can fail for a moment while the game loads, so retry a few times.
	for _ = 1, 10 do
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
		end)
		if ok then
			return
		end
		task.wait(0.5)
	end
end

-- Lifecycle ----------------------------------------------------------------

function TabletController.init()
	buildBigView(player:WaitForChild("PlayerGui"))
end

function TabletController.start()
	task.spawn(hideBackpackBar)

	ContextActionService:BindAction(
		ACTION_NAME,
		function(_, inputState)
			if inputState == Enum.UserInputState.Begin then
				local big = bigGui
				if big then
					big.Enabled = not big.Enabled
				end
			end
			return Enum.ContextActionResult.Sink
		end,
		true, -- also make an on-screen button on phones and tablets
		TabletConfig.TOGGLE_KEY
	)
	ContextActionService:SetTitle(ACTION_NAME, "Tablet")

	CollectionService:GetInstanceAddedSignal(TaskConfig.STATION_TAG):Connect(watchStation)
	for _, station in CollectionService:GetTagged(TaskConfig.STATION_TAG) do
		watchStation(station)
	end

	player:GetAttributeChangedSignal(TaskConfig.STATE_ATTRIBUTE):Connect(refresh)
	refresh()

	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		watchCharacter(player.Character)
	end

	while true do
		updateFooter()
		task.wait(1)
	end
end

return TabletController
