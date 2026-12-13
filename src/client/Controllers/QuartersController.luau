--!strict
-- The crew quarters panel and decorating.
--
-- Panel (Config.Quarters.QUARTERS_KEY = H, the Quarters button, or the lift
-- in the base): go to your room, go back to the base, choose who may visit,
-- and visit crewmates in this server.
--
-- Decorating (in your own room): pick a piece of furniture you own from the
-- bar at the bottom, aim at the floor and click to place it. R turns it.
-- Point at something already placed: click to move it, X to put it away.
-- The preview turns red where it won't fit. The server checks again and
-- has the last word.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Cosmetics = require(Shared:WaitForChild("Cosmetics"))
local RoomLayout = require(Shared:WaitForChild("RoomLayout"))

local CrewUi = require(script.Parent.Parent:WaitForChild("Ui"):WaitForChild("CrewUi"))

type Placement = RoomLayout.Placement
type PublicState = Cosmetics.PublicState

local QUARTERS_PROMPT = "OpenQuarters"
local ROOMS_FOLDER = "CrewQuarters"
local ACCESS_LABELS =
	{ { "Everyone", "Everyone" }, { "Friends", "Friends" }, { "Private", "Only me" } }
local GHOST_OK = Color3.fromRGB(110, 230, 150)
local GHOST_BAD = Color3.fromRGB(255, 100, 100)

local QuartersController = {}

local player = Players.LocalPlayer
local remote: RemoteFunction? = nil
local busy = false

local panel: Frame
local statusLabel: TextLabel
local homeButton: TextButton
local baseButton: TextButton
local decorateButton: TextButton
local accessButtons: { [string]: TextButton } = {}
local crewList: ScrollingFrame
local toastLabel: TextLabel

local bar: Frame
local barList: ScrollingFrame
local barHint: TextLabel
local barToast: TextLabel

local decorating = false
local selectedItem: string? = nil
local movingId: string? = nil
local rotation = 0
local ghost: Part? = nil
local highlight: Highlight? = nil
local hovered: Model? = nil
local aimed: { x: number, z: number, ok: boolean }? = nil
local friendCache: { [number]: boolean } = {}

-- State ------------------------------------------------------------------------------

local function readState(): PublicState
	local raw = player:GetAttribute(Cosmetics.STATE_ATTRIBUTE)
	if typeof(raw) == "string" then
		local ok, decoded = pcall(function()
			return HttpService:JSONDecode(raw)
		end)
		if ok and typeof(decoded) == "table" then
			return decoded :: PublicState
		end
	end
	return { owned = {}, equipped = {}, access = Config.Quarters.DEFAULT_ACCESS }
end

local function whereAmI(): number
	local value = player:GetAttribute(Cosmetics.LOCATION_ATTRIBUTE)
	return if typeof(value) == "number" then value else 0
end

local function myRoom(): Model?
	local folder = workspace:FindFirstChild(ROOMS_FOLDER)
	local room = folder and folder:FindFirstChild(`Quarters_{player.UserId}`)
	if room and room:IsA("Model") then
		return room
	end
	return nil
end

local function placements(room: Model): { Placement }
	local list: { Placement } = {}
	local items = room:FindFirstChild("Items")
	if not items then
		return list
	end
	for _, child in items:GetChildren() do
		local id = child:GetAttribute("PlacementId")
		local item = child:GetAttribute("ItemId")
		local x = child:GetAttribute("PlacementX")
		local z = child:GetAttribute("PlacementZ")
		local r = child:GetAttribute("PlacementR")
		if
			typeof(id) == "string"
			and typeof(item) == "string"
			and typeof(x) == "number"
			and typeof(z) == "number"
			and typeof(r) == "number"
		then
			table.insert(list, { id = id, item = item, x = x, z = z, r = r })
		end
	end
	return list
end

local function isFriend(other: Player): boolean
	local cached = friendCache[other.UserId]
	if cached ~= nil then
		return cached
	end
	local ok, result = pcall(function()
		return player:IsFriendsWithAsync(other.UserId)
	end)
	friendCache[other.UserId] = ok and result == true
	return friendCache[other.UserId]
end

local function ask(...: any): boolean
	if busy or not remote then
		return false
	end
	local r = remote :: RemoteFunction
	busy = true
	local ok, success, message = pcall(r.InvokeServer, r, ...)
	busy = false
	local label = if decorating then barToast else toastLabel
	if ok then
		CrewUi.toast(label, tostring(message), success == true)
		return success == true
	end
	CrewUi.toast(label, "No answer from the server", false)
	return false
end

-- Panel ------------------------------------------------------------------------------

local renderPanel: () -> ()
local setDecorating: (boolean) -> ()

renderPanel = function()
	if not panel.Visible then
		return
	end
	local where = whereAmI()
	local state = readState()
	if where == 0 then
		statusLabel.Text = "You're in the base."
	elseif where == player.UserId then
		statusLabel.Text = "You're in your quarters."
	else
		local owner = Players:GetPlayerByUserId(where)
		statusLabel.Text = `You're visiting {if owner then owner.DisplayName else "a crewmate"}.`
	end
	homeButton.Visible = where ~= player.UserId
	baseButton.Visible = where ~= 0
	decorateButton.Visible = where == player.UserId
	for mode, button in accessButtons do
		local on = state.access == mode
		button.BackgroundColor3 = if on then CrewUi.ACCENT else CrewUi.CARD
		button.TextColor3 = if on then Color3.fromRGB(20, 20, 26) else CrewUi.TEXT
	end

	for _, child in crewList:GetChildren() do
		if child:IsA("Frame") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	local others: { Player } = {}
	for _, other in Players:GetPlayers() do
		if other ~= player then
			table.insert(others, other)
		end
	end
	table.sort(others, function(a: Player, b: Player): boolean
		local fa, fb = isFriend(a), isFriend(b)
		if fa ~= fb then
			return fa
		end
		return (a.DisplayName :: string) < (b.DisplayName :: string)
	end)
	if #others == 0 then
		local empty = CrewUi.label(crewList, "Nobody else is on this server yet.", 13, CrewUi.MUTED)
		empty.Size = UDim2.new(1, 0, 0, 30)
	end
	for i, other in others do
		local row = Instance.new("Frame")
		row.LayoutOrder = i
		row.Size = UDim2.new(1, -8, 0, 40)
		row.BackgroundColor3 = CrewUi.CARD
		row.Parent = crewList
		CrewUi.corner(row, 8)
		local star = if isFriend(other) then `<font color="#FFBA5C">★</font> ` else ""
		local name = CrewUi.label(row, `{star}{other.DisplayName}`, 14, CrewUi.TEXT, true)
		name.Position = UDim2.fromOffset(12, 0)
		name.Size = UDim2.new(1, -110, 1, 0)
		local visit = CrewUi.button(row, "Visit", CrewUi.ACCENT)
		visit.AnchorPoint = Vector2.new(1, 0.5)
		visit.Position = UDim2.new(1, -6, 0.5, 0)
		visit.Size = UDim2.fromOffset(80, 28)
		visit.Activated:Connect(function()
			if ask("visit", other.UserId) then
				panel.Visible = false
			end
		end)
	end
end

local function setPanel(open: boolean)
	if open and decorating then
		setDecorating(false)
	end
	panel.Visible = open
	renderPanel()
end

local function buildPanel()
	local gui = CrewUi.screenGui("CrewQuartersPanel", 20)
	local frame, _, close = CrewUi.panel(gui, "Crew quarters", 460, 470)
	panel = frame
	close.Activated:Connect(function()
		setPanel(false)
	end)

	statusLabel = CrewUi.label(panel, "", 14, CrewUi.MUTED)
	statusLabel.Position = UDim2.fromOffset(18, 42)
	statusLabel.Size = UDim2.new(1, -36, 0, 18)

	local actions = Instance.new("Frame")
	actions.BackgroundTransparency = 1
	actions.Position = UDim2.fromOffset(18, 68)
	actions.Size = UDim2.new(1, -36, 0, 36)
	actions.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = actions

	homeButton = CrewUi.button(actions, "Go to my quarters", CrewUi.ACCENT)
	homeButton.LayoutOrder = 1
	homeButton.Size = UDim2.fromOffset(150, 36)
	homeButton.Activated:Connect(function()
		if ask("home") then
			panel.Visible = false
		end
	end)
	decorateButton = CrewUi.button(actions, "Decorate", CrewUi.ACCENT)
	decorateButton.LayoutOrder = 2
	decorateButton.Size = UDim2.fromOffset(110, 36)
	decorateButton.Activated:Connect(function()
		panel.Visible = false
		setDecorating(true)
	end)
	baseButton = CrewUi.button(actions, "Back to base", CrewUi.CARD, CrewUi.TEXT)
	baseButton.LayoutOrder = 3
	baseButton.Size = UDim2.fromOffset(120, 36)
	baseButton.Activated:Connect(function()
		ask("leave")
	end)

	local accessTitle = CrewUi.label(panel, "Who may visit your quarters", 14, CrewUi.TEXT, true)
	accessTitle.Position = UDim2.fromOffset(18, 116)
	accessTitle.Size = UDim2.new(1, -36, 0, 18)
	local accessRow = Instance.new("Frame")
	accessRow.BackgroundTransparency = 1
	accessRow.Position = UDim2.fromOffset(18, 140)
	accessRow.Size = UDim2.new(1, -36, 0, 32)
	accessRow.Parent = panel
	local accessLayout = Instance.new("UIListLayout")
	accessLayout.FillDirection = Enum.FillDirection.Horizontal
	accessLayout.Padding = UDim.new(0, 8)
	accessLayout.SortOrder = Enum.SortOrder.LayoutOrder
	accessLayout.Parent = accessRow
	for i, pair in ACCESS_LABELS do
		local mode, text = pair[1], pair[2]
		local b = CrewUi.button(accessRow, text, CrewUi.CARD, CrewUi.TEXT)
		b.LayoutOrder = i
		b.Size = UDim2.new(1 / 3, -6, 1, 0)
		b.Activated:Connect(function()
			ask("access", mode)
		end)
		accessButtons[mode] = b
	end

	local crewTitle = CrewUi.label(panel, "Visit a crewmate  (★ = friend)", 14, CrewUi.TEXT, true)
	crewTitle.Position = UDim2.fromOffset(18, 186)
	crewTitle.Size = UDim2.new(1, -36, 0, 18)
	crewList = Instance.new("ScrollingFrame")
	crewList.BackgroundTransparency = 1
	crewList.BorderSizePixel = 0
	crewList.Position = UDim2.fromOffset(18, 210)
	crewList.Size = UDim2.new(1, -36, 1, -250)
	crewList.ScrollBarThickness = 6
	crewList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	crewList.CanvasSize = UDim2.new()
	crewList.Parent = panel
	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 6)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = crewList

	toastLabel = CrewUi.label(panel, "", 14, CrewUi.GOOD, true)
	toastLabel.AnchorPoint = Vector2.new(0.5, 1)
	toastLabel.Position = UDim2.new(0.5, 0, 1, -12)
	toastLabel.Size = UDim2.new(1, -40, 0, 20)
	toastLabel.TextXAlignment = Enum.TextXAlignment.Center
end

-- Decorating -------------------------------------------------------------------------

local function clearGhost()
	if ghost then
		ghost:Destroy()
		ghost = nil
	end
	aimed = nil
end

local function selectItem(itemId: string?, placementId: string?, r: number?)
	clearGhost()
	selectedItem = itemId
	movingId = placementId
	rotation = r or 0
	if itemId then
		local g = Instance.new("Part")
		g.Name = "PlacementPreview"
		g.Anchored = true
		g.CanCollide = false
		g.CanQuery = false
		g.CanTouch = false
		g.CastShadow = false
		g.Material = Enum.Material.ForceField
		g.Transparency = 0.2
		g.Parent = workspace
		ghost = g
	end
end

local function renderBar()
	for _, child in barList:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	local room = myRoom()
	local placed: { [string]: number } = {}
	if room then
		for _, p in placements(room) do
			placed[p.item] = (placed[p.item] or 0) + 1
		end
	end
	local state = readState()
	for i, item in Cosmetics.inCategory("Furniture") do
		if Cosmetics.isFree(item) or table.find(state.owned, item.id) then
			local count = placed[item.id] or 0
			local selected = selectedItem == item.id and movingId == nil
			local b = CrewUi.button(
				barList,
				`{item.name}\n{count}/{Config.Quarters.MAX_COPIES}`,
				if selected then CrewUi.ACCENT else CrewUi.CARD,
				if selected then nil else CrewUi.TEXT
			)
			b.LayoutOrder = i
			b.Size = UDim2.fromOffset(118, 50)
			b.TextSize = 12
			b.Activated:Connect(function()
				if selectedItem == item.id and movingId == nil then
					selectItem(nil)
				else
					selectItem(item.id)
				end
				renderBar()
			end)
		end
	end
end

local function buildBar()
	local gui = CrewUi.screenGui("CrewDecorate", 19)
	bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -16)
	bar.Size = UDim2.new(0.9, 0, 0, 120)
	bar.BackgroundColor3 = CrewUi.BG
	bar.BackgroundTransparency = 0.08
	bar.Visible = false
	bar.Parent = gui
	CrewUi.corner(bar, 12)
	CrewUi.stroke(bar, CrewUi.ACCENT, 0.7)
	local constraint = Instance.new("UISizeConstraint")
	constraint.MaxSize = Vector2.new(900, 120)
	constraint.Parent = bar

	barHint = CrewUi.label(
		bar,
		"Pick something, aim at the floor and click.  R turn  ·  click a placed item to move it  ·  X put it away",
		12,
		CrewUi.MUTED
	)
	barHint.Position = UDim2.fromOffset(14, 6)
	barHint.Size = UDim2.new(1, -130, 0, 18)

	barToast = CrewUi.label(bar, "", 12, CrewUi.GOOD, true)
	barToast.AnchorPoint = Vector2.new(1, 0)
	barToast.Position = UDim2.new(1, -110, 0, 6)
	barToast.Size = UDim2.fromOffset(220, 18)
	barToast.TextXAlignment = Enum.TextXAlignment.Right

	local done = CrewUi.button(bar, "Done", CrewUi.ACCENT)
	done.AnchorPoint = Vector2.new(1, 0)
	done.Position = UDim2.new(1, -12, 0, 8)
	done.Size = UDim2.fromOffset(86, 28)
	-- Frees the mouse in first person while decorating.
	done.Modal = true
	done.Activated:Connect(function()
		setDecorating(false)
	end)

	barList = Instance.new("ScrollingFrame")
	barList.BackgroundTransparency = 1
	barList.BorderSizePixel = 0
	barList.Position = UDim2.fromOffset(12, 44)
	barList.Size = UDim2.new(1, -24, 0, 66)
	barList.ScrollBarThickness = 4
	barList.ScrollingDirection = Enum.ScrollingDirection.X
	barList.AutomaticCanvasSize = Enum.AutomaticSize.X
	barList.CanvasSize = UDim2.new()
	barList.Parent = bar
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = barList
end

local function pointerRay(): Ray
	local camera = workspace.CurrentCamera
	local mouse = UserInputService:GetMouseLocation()
	return camera:ViewportPointToRay(mouse.X, mouse.Y)
end

local function setHovered(model: Model?)
	if hovered == model then
		return
	end
	hovered = model
	if highlight then
		highlight:Destroy()
		highlight = nil
	end
	if model then
		local h = Instance.new("Highlight")
		h.FillTransparency = 0.8
		h.OutlineColor = CrewUi.ACCENT
		h.Adornee = model
		h.Parent = model
		highlight = h
	end
end

local function update()
	local room = myRoom()
	local origin = room and room.PrimaryPart
	if not decorating or not room or not origin then
		return
	end
	local ray = pointerRay()

	if not selectedItem then
		local items = room:FindFirstChild("Items")
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = if items then { items } else {}
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 60, params)
		local model: Model? = nil
		if hit and items then
			local node: Instance? = hit.Instance
			while node and node.Parent ~= items do
				node = node.Parent
			end
			if node and node:IsA("Model") then
				model = node
			end
		end
		setHovered(model)
		return
	end
	setHovered(nil)

	-- Where the pointer meets the floor plane.
	local floorY = origin.Position.Y
	if math.abs(ray.Direction.Y) < 1e-4 then
		return
	end
	local t = (floorY - ray.Origin.Y) / ray.Direction.Y
	if t <= 0 or t > 80 then
		if ghost then
			ghost.Transparency = 1
		end
		aimed = nil
		return
	end
	local hit = ray.Origin + ray.Direction * t
	local localHit = origin.CFrame:PointToObjectSpace(hit)
	local x, z = RoomLayout.snap(localHit.X), RoomLayout.snap(localHit.Z)
	local problem = RoomLayout.check(placements(room), selectedItem, x, z, rotation, movingId)
	local footprint = RoomLayout.footprint(selectedItem, rotation) or Vector2.one
	aimed = { x = x, z = z, ok = problem == nil }
	if ghost then
		ghost.Size = Vector3.new(footprint.X, 2.5, footprint.Y)
		ghost.CFrame = origin.CFrame * CFrame.new(x, 1.25, z)
		ghost.Color = if problem then GHOST_BAD else GHOST_OK
		ghost.Transparency = 0.2
	end
	barHint.Text = problem or "Click to place  ·  R turn  ·  right click to cancel"
end

local function click()
	if not decorating then
		return
	end
	if selectedItem then
		local target = aimed
		if not target then
			return
		end
		if not target.ok then
			CrewUi.toast(barToast, barHint.Text, false)
			return
		end
		local ok = if movingId
			then ask("move", movingId, target.x, target.z, rotation)
			else ask("place", selectedItem, target.x, target.z, rotation)
		if ok and movingId then
			selectItem(nil)
		end
		task.defer(renderBar)
	elseif hovered then
		local id = hovered:GetAttribute("PlacementId")
		local item = hovered:GetAttribute("ItemId")
		local r = hovered:GetAttribute("PlacementR")
		if typeof(id) == "string" and typeof(item) == "string" then
			selectItem(item, id, if typeof(r) == "number" then r else 0)
			renderBar()
		end
	end
end

setDecorating = function(on: boolean)
	if on and whereAmI() ~= player.UserId then
		on = false
	end
	decorating = on
	bar.Visible = on
	selectItem(nil)
	setHovered(nil)
	if on then
		renderBar()
		barHint.Text =
			"Pick something, aim at the floor and click.  R turn  ·  click a placed item to move it  ·  X put it away"
	end
end

-- Controller -------------------------------------------------------------------------

function QuartersController.init()
	buildPanel()
	buildBar()
end

function QuartersController.start()
	task.spawn(function()
		local remotes = ReplicatedStorage:WaitForChild(Cosmetics.REMOTES_FOLDER)
		remote = remotes:WaitForChild(Cosmetics.QUARTERS_REMOTE) :: RemoteFunction
	end)

	local hudButton = CrewUi.hudButton("Quarters (H)", 2)
	hudButton.Activated:Connect(function()
		setPanel(not panel.Visible)
	end)

	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name == QUARTERS_PROMPT then
			setPanel(true)
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			if not processed then
				click()
			end
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton2 and decorating then
			selectItem(nil)
			renderBar()
			return
		end
		if processed then
			return
		end
		if input.KeyCode == Config.Quarters.QUARTERS_KEY then
			if decorating then
				setDecorating(false)
			else
				setPanel(not panel.Visible)
			end
		elseif decorating and input.KeyCode == Enum.KeyCode.R then
			rotation = (rotation + 1) % 4
		elseif
			decorating and (input.KeyCode == Enum.KeyCode.X or input.KeyCode == Enum.KeyCode.Delete)
		then
			local target = hovered
			local id = target and target:GetAttribute("PlacementId")
			if typeof(id) == "string" then
				ask("remove", id)
				setHovered(nil)
				task.defer(renderBar)
			end
		end
	end)

	RunService.RenderStepped:Connect(update)

	player:GetAttributeChangedSignal(Cosmetics.LOCATION_ATTRIBUTE):Connect(function()
		if decorating and whereAmI() ~= player.UserId then
			setDecorating(false)
		end
		renderPanel()
	end)
	player:GetAttributeChangedSignal(Cosmetics.STATE_ATTRIBUTE):Connect(function()
		renderPanel()
		if decorating then
			renderBar()
		end
	end)
	Players.PlayerAdded:Connect(function()
		renderPanel()
	end)
	Players.PlayerRemoving:Connect(function(other)
		friendCache[other.UserId] = nil
		task.defer(renderPanel)
	end)
end

return QuartersController
