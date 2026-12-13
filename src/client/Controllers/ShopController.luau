--!strict
-- The crew shop panel. Opens with Config.Shop.SHOP_KEY (B), the Shop button
-- on the left of the screen, or the shop kiosk in the base.
--
-- Read-only view of the server's state: what you own and wear comes from
-- the player attribute CosmeticState, credits from the attribute Credits.
-- Every button only asks the server (ShopRequest / QuartersRequest), which
-- checks prices and ownership itself. Robux buttons open Roblox's own
-- purchase prompt for the item's developer product.

local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Cosmetics = require(Shared:WaitForChild("Cosmetics"))

local CrewUi = require(script.Parent.Parent:WaitForChild("Ui"):WaitForChild("CrewUi"))

type Item = Cosmetics.Item
type Category = Cosmetics.Category
type PublicState = Cosmetics.PublicState

local SHOP_PROMPT = "OpenShop"
local CREDITS_ATTRIBUTE = "Credits"
local WIDTH, HEIGHT = 760, 500

local ShopController = {}

local player = Players.LocalPlayer
local panel: Frame
local grid: ScrollingFrame
local creditsLabel: TextLabel
local toastLabel: TextLabel
local tabButtons: { [Category]: TextButton } = {}
local current: Category = "Uniform"
local shopRemote: RemoteFunction? = nil
local quartersRemote: RemoteFunction? = nil
local busy = false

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
	return { owned = {}, equipped = {}, access = "Friends" }
end

local function credits(): number
	local value = player:GetAttribute(CREDITS_ATTRIBUTE)
	return if typeof(value) == "number" then value else 0
end

local function owns(state: PublicState, item: Item): boolean
	return Cosmetics.isFree(item) or table.find(state.owned, item.id) ~= nil
end

-- The coloured picture at the top of a card.
local function preview(card: Frame, item: Item)
	local box = Instance.new("Frame")
	box.Name = "Preview"
	box.Position = UDim2.fromOffset(10, 10)
	box.Size = UDim2.new(1, -20, 0, 70)
	box.BackgroundColor3 = Color3.fromRGB(14, 16, 22)
	box.Parent = card
	CrewUi.corner(box, 8)

	local function swatch(color: Color3, size: UDim2, position: UDim2, round: boolean)
		local s = Instance.new("Frame")
		s.AnchorPoint = Vector2.new(0.5, 0.5)
		s.Size = size
		s.Position = position
		s.BackgroundColor3 = color
		s.Parent = box
		CrewUi.corner(s, if round then 100 else 6)
		return s
	end

	if item.category == "Uniform" and item.suit and item.trim then
		swatch(item.suit, UDim2.fromOffset(46, 54), UDim2.fromScale(0.5, 0.5), false)
		swatch(item.trim, UDim2.fromOffset(46, 6), UDim2.fromScale(0.5, 0.42), false)
	elseif item.category == "Helmet" and item.glass then
		local bubble =
			swatch(item.glass, UDim2.fromOffset(50, 50), UDim2.fromScale(0.5, 0.55), true)
		bubble.BackgroundTransparency = math.min(0.6, item.glassTransparency or 0.5)
		if item.style and item.style ~= "None" then
			swatch(
				item.accent or CrewUi.ACCENT,
				UDim2.fromOffset(30, 6),
				UDim2.fromScale(0.5, 0.15),
				false
			)
		end
	elseif item.category == "Theme" and item.floorA and item.wall then
		swatch(item.wall, UDim2.new(1, -16, 0, 30), UDim2.new(0.5, 0, 0, 22), false)
		swatch(item.floorA, UDim2.new(0.5, -10, 0, 26), UDim2.new(0.25, 2, 1, -18), false)
		swatch(
			item.floorB or item.floorA,
			UDim2.new(0.5, -10, 0, 26),
			UDim2.new(0.75, -2, 1, -18),
			false
		)
	else
		local icon = CrewUi.label(
			box,
			if item.category == "Emote" then "♪" else "▦",
			34,
			CrewUi.ACCENT,
			true
		)
		icon.Size = UDim2.fromScale(1, 1)
		icon.TextXAlignment = Enum.TextXAlignment.Center
	end
end

local function ask(remote: RemoteFunction?, ...: any)
	if busy or not remote then
		return
	end
	busy = true
	local ok, success, message = pcall(remote.InvokeServer, remote, ...)
	busy = false
	if ok then
		CrewUi.toast(toastLabel, tostring(message), success == true)
	else
		CrewUi.toast(toastLabel, "No answer from the server", false)
	end
end

local render: () -> ()

local function card(item: Item, state: PublicState, order: number)
	local frame = Instance.new("Frame")
	frame.Name = item.id
	frame.LayoutOrder = order
	frame.BackgroundColor3 = CrewUi.CARD
	frame.Parent = grid
	CrewUi.corner(frame, 10)

	preview(frame, item)

	local name = CrewUi.label(frame, item.name, 15, CrewUi.TEXT, true)
	name.Position = UDim2.fromOffset(10, 86)
	name.Size = UDim2.new(1, -20, 0, 18)
	local description = CrewUi.label(frame, item.description, 12, CrewUi.MUTED)
	description.Position = UDim2.fromOffset(10, 104)
	description.Size = UDim2.new(1, -20, 0, 30)
	description.TextYAlignment = Enum.TextYAlignment.Top

	local has = owns(state, item)
	local equipped = state.equipped[item.category] == item.id
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Position = UDim2.new(0, 10, 1, -40)
	row.Size = UDim2.new(1, -20, 0, 30)
	row.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 6)
	layout.Parent = row

	local function addButton(
		text: string,
		color: Color3,
		textColor: Color3?,
		onClick: (() -> ())?
	): TextButton
		local b = CrewUi.button(row, text, color, textColor)
		b.Size = UDim2.new(1, 0, 1, 0)
		b.TextSize = 13
		if onClick then
			local handler = onClick
			b.Activated:Connect(function()
				handler()
			end)
		else
			b.AutoButtonColor = false
		end
		return b
	end

	if has then
		if item.category == "Uniform" or item.category == "Helmet" then
			if equipped then
				addButton("Wearing", CrewUi.CARD_HOVER, CrewUi.GOOD)
			else
				addButton("Wear", CrewUi.ACCENT, nil, function()
					ask(shopRemote, "equip", item.id)
				end)
			end
		elseif item.category == "Emote" then
			addButton("Play", CrewUi.ACCENT, nil, function()
				ask(shopRemote, "emote", item.id)
			end)
		elseif item.category == "Theme" then
			if equipped then
				addButton("In your room", CrewUi.CARD_HOVER, CrewUi.GOOD)
			else
				addButton("Use in room", CrewUi.ACCENT, nil, function()
					ask(quartersRemote, "theme", item.id)
				end)
			end
		else
			addButton("Owned · place it in your room", CrewUi.CARD_HOVER, CrewUi.GOOD)
		end
		return
	end

	local buttons = 0
	if item.price > 0 then
		buttons += 1
		local affordable = credits() >= item.price
		addButton(
			`{item.price} credits`,
			if affordable then CrewUi.ACCENT else CrewUi.CARD_HOVER,
			if affordable then nil else CrewUi.MUTED,
			function()
				ask(shopRemote, "buy", item.id)
			end
		)
	end
	if item.productId > 0 then
		buttons += 1
		addButton(`R$ {item.robux}`, CrewUi.ROBUX, nil, function()
			MarketplaceService:PromptProductPurchase(player, item.productId)
		end)
	end
	if buttons == 2 then
		for _, child in row:GetChildren() do
			if child:IsA("TextButton") then
				child.Size = UDim2.new(0.5, -3, 1, 0)
			end
		end
	end
end

render = function()
	if not panel or not panel.Visible then
		return
	end
	creditsLabel.Text = `<font color="#FFBA5C">◆</font> {credits()} credits`
	for category, button in tabButtons do
		local selected = category == current
		button.BackgroundColor3 = if selected then CrewUi.ACCENT else CrewUi.CARD
		button.TextColor3 = if selected then Color3.fromRGB(20, 20, 26) else CrewUi.TEXT
	end
	for _, child in grid:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local state = readState()
	for i, item in Cosmetics.inCategory(current) do
		card(item, state, i)
	end
end

local function setOpen(open: boolean)
	panel.Visible = open
	if open then
		render()
	end
end

function ShopController.toggle()
	setOpen(not panel.Visible)
end

function ShopController.init()
	local gui = CrewUi.screenGui("CrewShop", 20)
	local frame, _, close = CrewUi.panel(gui, "Crew shop", WIDTH, HEIGHT)
	panel = frame
	close.Activated:Connect(function()
		setOpen(false)
	end)

	creditsLabel = CrewUi.label(panel, "", 16, CrewUi.TEXT, true)
	creditsLabel.AnchorPoint = Vector2.new(1, 0)
	creditsLabel.Position = UDim2.new(1, -56, 0, 14)
	creditsLabel.Size = UDim2.fromOffset(220, 24)
	creditsLabel.TextXAlignment = Enum.TextXAlignment.Right

	local note = CrewUi.label(
		panel,
		"Looks only: nothing here changes how the game plays.",
		12,
		CrewUi.MUTED
	)
	note.Position = UDim2.fromOffset(18, 40)
	note.Size = UDim2.new(1, -36, 0, 16)

	local tabs = Instance.new("Frame")
	tabs.BackgroundTransparency = 1
	tabs.Position = UDim2.fromOffset(14, 66)
	tabs.Size = UDim2.new(0, 140, 1, -110)
	tabs.Parent = panel
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabs
	for i, category in Cosmetics.CATEGORIES do
		local b = CrewUi.button(tabs, Cosmetics.CATEGORY_LABELS[category], CrewUi.CARD, CrewUi.TEXT)
		b.LayoutOrder = i
		b.Size = UDim2.new(1, 0, 0, 36)
		b.Activated:Connect(function()
			current = category
			grid.CanvasPosition = Vector2.zero
			render()
		end)
		tabButtons[category] = b
	end

	grid = Instance.new("ScrollingFrame")
	grid.BackgroundTransparency = 1
	grid.BorderSizePixel = 0
	grid.Position = UDim2.fromOffset(166, 66)
	grid.Size = UDim2.new(1, -180, 1, -110)
	grid.ScrollBarThickness = 6
	grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	grid.CanvasSize = UDim2.new()
	grid.Parent = panel
	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(176, 186)
	gridLayout.CellPadding = UDim2.fromOffset(10, 10)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = grid

	toastLabel = CrewUi.label(panel, "", 14, CrewUi.GOOD, true)
	toastLabel.AnchorPoint = Vector2.new(0.5, 1)
	toastLabel.Position = UDim2.new(0.5, 0, 1, -12)
	toastLabel.Size = UDim2.new(1, -40, 0, 20)
	toastLabel.TextXAlignment = Enum.TextXAlignment.Center
end

function ShopController.start()
	local remotes = ReplicatedStorage:WaitForChild(Cosmetics.REMOTES_FOLDER)
	task.spawn(function()
		shopRemote = remotes:WaitForChild(Cosmetics.SHOP_REMOTE) :: RemoteFunction
		quartersRemote = remotes:WaitForChild(Cosmetics.QUARTERS_REMOTE) :: RemoteFunction
	end)

	local hudButton = CrewUi.hudButton("Shop (B)", 1)
	hudButton.Activated:Connect(function()
		ShopController.toggle()
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Config.Shop.SHOP_KEY then
			ShopController.toggle()
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name == SHOP_PROMPT then
			setOpen(true)
		end
	end)

	player:GetAttributeChangedSignal(Cosmetics.STATE_ATTRIBUTE):Connect(render)
	player:GetAttributeChangedSignal(CREDITS_ATTRIBUTE):Connect(render)
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, _, purchased)
		if userId == player.UserId and purchased then
			CrewUi.toast(toastLabel, "Thanks! Your item is on its way", true)
		end
	end)
end

return ShopController
