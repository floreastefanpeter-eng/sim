--!strict
-- The rank and credits HUD, reward toasts, the promotion banner and the
-- daily reward panel. Only shows what the server publishes (player
-- attributes and the RewardToast remote); it never decides rewards itself.
--
-- * Top right: rank, an XP bar to the next rank, credits, and a gift button
--   that glows when today's daily reward is waiting.
-- * "+25 XP  +10 credits" toasts slide in under it after every reward.
-- * Reaching a new rank shows a banner in the middle of the screen.
-- * The daily reward panel shows the 7-day cycle. It opens by itself when a
--   reward is waiting (Config.DailyReward.AUTO_OPEN), or with the G key
--   (Config.DailyReward.TOGGLE_KEY) or the gift button. Its buttons free
--   the mouse from first person while it is open.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local CharacterOptions = require(Shared:WaitForChild("CharacterOptions"))
local DailyTasks = require(Shared:WaitForChild("DailyTasks"))
local Ranks = require(Shared:WaitForChild("Ranks"))

local player = Players.LocalPlayer

local COLOR_PANEL = Color3.fromRGB(20, 14, 36)
local COLOR_FIELD = Color3.fromRGB(38, 28, 62)
local COLOR_ACCENT = Color3.fromRGB(170, 110, 255)
local COLOR_TEXT = Color3.fromRGB(245, 240, 255)
local COLOR_MUTED = Color3.fromRGB(170, 155, 205)
local COLOR_XP = Color3.fromRGB(110, 200, 255)
local COLOR_GOLD = Color3.fromRGB(255, 200, 70)
local COLOR_OK = Color3.fromRGB(120, 230, 160)

local REMOTES_FOLDER = "Remotes"
local TOAST_REMOTE = "RewardToast"
local CLAIM_REMOTE = "ClaimDailyReward"
local HUD_WIDTH = 250
local MAX_TOASTS = 4

local ProgressionController = {}

local screen: ScreenGui
local hud: Frame
local rankLabel: TextLabel
local xpFill: Frame
local xpLabel: TextLabel
local creditsLabel: TextLabel
local giftButton: TextButton
local giftDot: Frame
local savingLabel: TextLabel
local toastList: Frame
local dailyPanel: Frame? = nil
local claimRemote: RemoteFunction? = nil

-- Small builders ----------------------------------------------------------------

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stroke(parent: Instance, color: Color3, transparency: number)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Transparency = transparency
	s.Thickness = 1.5
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
end

local function text(
	parent: Instance,
	value: string,
	size: number,
	color: Color3,
	font: Enum.Font
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Text = value
	label.TextSize = size
	label.TextColor3 = color
	label.Font = font
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Size = UDim2.new(1, 0, 0, size + 4)
	label.Parent = parent
	return label
end

local function coin(parent: Instance, size: number): Frame
	local c = Instance.new("Frame")
	c.Size = UDim2.fromOffset(size, size)
	c.BackgroundColor3 = COLOR_GOLD
	c.BorderSizePixel = 0
	corner(c, size)
	local inner = Instance.new("Frame")
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.Position = UDim2.fromScale(0.5, 0.5)
	inner.Size = UDim2.fromScale(0.5, 0.5)
	inner.BackgroundColor3 = Color3.fromRGB(230, 160, 40)
	inner.BorderSizePixel = 0
	corner(inner, size)
	inner.Parent = c
	c.Parent = parent
	return c
end

local function formatNumber(value: number): string
	local s = tostring(math.floor(value))
	local formatted = string.reverse((string.gsub(string.reverse(s), "(%d%d%d)", "%1,")))
	return (string.gsub(formatted, "^,", ""))
end

local function numberAttribute(name: string, fallback: number): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else fallback
end

-- HUD ---------------------------------------------------------------------------

local function buildHud()
	hud = Instance.new("Frame")
	hud.Name = "RankHud"
	hud.AnchorPoint = Vector2.new(1, 0)
	hud.Position = UDim2.new(1, -16, 0, 64)
	hud.Size = UDim2.fromOffset(HUD_WIDTH, 78)
	hud.BackgroundColor3 = COLOR_PANEL
	hud.BackgroundTransparency = 0.15
	hud.BorderSizePixel = 0
	corner(hud, 12)
	stroke(hud, COLOR_ACCENT, 0.6)
	hud.Parent = screen

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 12)
	pad.PaddingTop = UDim.new(0, 8)
	pad.Parent = hud

	rankLabel = text(hud, "Cadet", 16, COLOR_TEXT, Enum.Font.GothamBold)
	rankLabel.Size = UDim2.new(1, -40, 0, 20)

	local track = Instance.new("Frame")
	track.Position = UDim2.fromOffset(0, 26)
	track.Size = UDim2.new(1, -40, 0, 8)
	track.BackgroundColor3 = COLOR_FIELD
	track.BorderSizePixel = 0
	corner(track, 4)
	track.Parent = hud

	xpFill = Instance.new("Frame")
	xpFill.Size = UDim2.fromScale(0, 1)
	xpFill.BackgroundColor3 = COLOR_XP
	xpFill.BorderSizePixel = 0
	corner(xpFill, 4)
	xpFill.Parent = track

	xpLabel = text(hud, "", 12, COLOR_MUTED, Enum.Font.GothamMedium)
	xpLabel.Position = UDim2.fromOffset(0, 36)
	xpLabel.Size = UDim2.new(1, -40, 0, 14)

	local creditsRow = Instance.new("Frame")
	creditsRow.BackgroundTransparency = 1
	creditsRow.Position = UDim2.fromOffset(0, 52)
	creditsRow.Size = UDim2.new(1, -40, 0, 18)
	creditsRow.Parent = hud
	local icon = coin(creditsRow, 14)
	icon.Position = UDim2.fromOffset(0, 2)
	creditsLabel = text(creditsRow, "0", 15, COLOR_GOLD, Enum.Font.GothamBold)
	creditsLabel.Position = UDim2.fromOffset(20, 0)
	creditsLabel.Size = UDim2.new(1, -20, 1, 0)

	giftButton = Instance.new("TextButton")
	giftButton.Name = "DailyReward"
	giftButton.AnchorPoint = Vector2.new(1, 0.5)
	giftButton.Position = UDim2.new(1, 4, 0.5, -4)
	giftButton.Size = UDim2.fromOffset(38, 38)
	giftButton.BackgroundColor3 = COLOR_FIELD
	giftButton.AutoButtonColor = true
	giftButton.Text =
		string.upper(UserInputService:GetStringForKeyCode(Config.DailyReward.TOGGLE_KEY))
	giftButton.TextSize = 11
	giftButton.Font = Enum.Font.GothamBlack
	giftButton.TextColor3 = COLOR_GOLD
	corner(giftButton, 10)
	giftButton.Parent = hud

	giftDot = Instance.new("Frame")
	giftDot.AnchorPoint = Vector2.new(0.5, 0.5)
	giftDot.Position = UDim2.new(1, -3, 0, 3)
	giftDot.Size = UDim2.fromOffset(12, 12)
	giftDot.BackgroundColor3 = Color3.fromRGB(255, 90, 110)
	giftDot.BorderSizePixel = 0
	giftDot.Visible = false
	corner(giftDot, 6)
	giftDot.Parent = giftButton

	savingLabel = text(
		screen,
		"Progress is NOT being saved this session",
		12,
		COLOR_GOLD,
		Enum.Font.GothamMedium
	)
	savingLabel.AnchorPoint = Vector2.new(1, 0)
	savingLabel.Position = UDim2.new(1, -16, 0, 146)
	savingLabel.Size = UDim2.fromOffset(HUD_WIDTH, 14)
	savingLabel.TextXAlignment = Enum.TextXAlignment.Right
	savingLabel.Visible = false

	toastList = Instance.new("Frame")
	toastList.Name = "Toasts"
	toastList.AnchorPoint = Vector2.new(1, 0)
	toastList.Position = UDim2.new(1, -16, 0, 166)
	toastList.Size = UDim2.fromOffset(HUD_WIDTH, 300)
	toastList.BackgroundTransparency = 1
	toastList.Parent = screen
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Parent = toastList
end

local function refreshHud()
	local xp = numberAttribute(Ranks.XP_ATTRIBUTE, 0)
	local index = Ranks.indexForXp(xp)
	local rank = Ranks.get(index)
	rankLabel.Text = rank.name
	local into, span, fraction = Ranks.progress(xp)
	TweenService:Create(xpFill, TweenInfo.new(0.4), { Size = UDim2.fromScale(fraction, 1) }):Play()
	if span > 0 then
		local nextRank = Ranks.get(index + 1)
		xpLabel.Text = `{formatNumber(into)} / {formatNumber(span)} XP to {nextRank.name}`
	else
		xpLabel.Text = `{formatNumber(xp)} XP · highest rank`
	end
	creditsLabel.Text = formatNumber(numberAttribute(Ranks.CREDITS_ATTRIBUTE, 0))
	giftDot.Visible = player:GetAttribute("DailyRewardReady") == true
	savingLabel.Visible = player:GetAttribute("DataSaving") == false
end

-- The HUD stays hidden behind the title screen and the character creator.
local function inGame(): boolean
	return player:GetAttribute(CharacterOptions.JOINED_ATTRIBUTE) == true
		and player:GetAttribute(CharacterOptions.SAVED_ATTRIBUTE) == true
		and player:GetAttribute("DataLoaded") == true
end

-- Toasts ------------------------------------------------------------------------

local toastCount = 0

local function showToast(xp: number, credits: number, reason: string)
	toastCount += 1
	local toast = Instance.new("Frame")
	toast.LayoutOrder = toastCount
	toast.Size = UDim2.fromOffset(HUD_WIDTH, 44)
	toast.BackgroundColor3 = COLOR_PANEL
	toast.BackgroundTransparency = 0.1
	toast.BorderSizePixel = 0
	corner(toast, 10)
	stroke(toast, COLOR_OK, 0.5)

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 5)
	pad.Parent = toast

	local parts = {}
	if xp > 0 then
		table.insert(parts, `+{formatNumber(xp)} XP`)
	end
	if credits > 0 then
		table.insert(parts, `+{formatNumber(credits)} credits`)
	end
	local amount = text(toast, table.concat(parts, "   "), 15, COLOR_OK, Enum.Font.GothamBold)
	amount.Size = UDim2.new(1, 0, 0, 18)
	local why = text(toast, reason, 12, COLOR_MUTED, Enum.Font.GothamMedium)
	why.Position = UDim2.fromOffset(0, 19)
	why.Size = UDim2.new(1, 0, 0, 14)
	why.TextTruncate = Enum.TextTruncate.AtEnd

	-- Keep only the newest few.
	local existing = {}
	for _, child in toastList:GetChildren() do
		if child:IsA("Frame") then
			table.insert(existing, child)
		end
	end
	table.sort(existing, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	for i = 1, #existing - MAX_TOASTS + 1 do
		existing[i]:Destroy()
	end

	toast.Parent = toastList
	task.delay(4, function()
		if toast.Parent then
			local fade = TweenInfo.new(0.5)
			TweenService:Create(toast, fade, { BackgroundTransparency = 1 }):Play()
			for _, d in toast:GetDescendants() do
				if d:IsA("TextLabel") then
					TweenService:Create(d, fade, { TextTransparency = 1 }):Play()
				elseif d:IsA("UIStroke") then
					TweenService:Create(d, fade, { Transparency = 1 }):Play()
				end
			end
			task.wait(0.55)
			toast:Destroy()
		end
	end)
end

local function showPromotion(rankName: string)
	local banner = Instance.new("Frame")
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.Position = UDim2.fromScale(0.5, 0.3)
	banner.Size = UDim2.fromOffset(420, 96)
	banner.BackgroundColor3 = COLOR_PANEL
	banner.BackgroundTransparency = 0.05
	banner.BorderSizePixel = 0
	corner(banner, 14)
	stroke(banner, COLOR_GOLD, 0.2)

	local top = text(banner, "PROMOTED", 16, COLOR_GOLD, Enum.Font.GothamBlack)
	top.TextXAlignment = Enum.TextXAlignment.Center
	top.Position = UDim2.fromOffset(0, 14)
	local name = text(banner, rankName, 32, COLOR_TEXT, Enum.Font.GothamBlack)
	name.TextXAlignment = Enum.TextXAlignment.Center
	name.Position = UDim2.fromOffset(0, 40)

	local scale = Instance.new("UIScale")
	scale.Scale = 0.6
	scale.Parent = banner
	banner.Parent = screen
	TweenService:Create(
		scale,
		TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	):Play()
	task.delay(3.5, function()
		TweenService:Create(scale, TweenInfo.new(0.3), { Scale = 0 }):Play()
		task.wait(0.35)
		banner:Destroy()
	end)
end

local function onToast(payload: unknown)
	if typeof(payload) ~= "table" then
		return
	end
	local p = payload :: any
	local xp = if typeof(p.xp) == "number" then p.xp else 0
	local credits = if typeof(p.credits) == "number" then p.credits else 0
	local reason = if typeof(p.reason) == "string" then p.reason else ""
	if xp > 0 or credits > 0 then
		showToast(xp, credits, reason)
	end
	if typeof(p.newRank) == "string" then
		showPromotion(p.newRank)
	end
end

-- Daily reward panel ----------------------------------------------------------------

local function closeDaily()
	if dailyPanel then
		dailyPanel:Destroy()
		dailyPanel = nil
	end
end

local function formatCountdown(seconds: number): string
	local h = seconds // 3600
	local m = (seconds % 3600) // 60
	return if h > 0 then `{h}h {m}m` else `{m}m`
end

local function openDaily()
	closeDaily()
	local rewards = Config.DailyReward.REWARDS
	local ready = player:GetAttribute("DailyRewardReady") == true
	local streak = numberAttribute("DailyStreak", 1)
	local today = numberAttribute("DailyRewardDay", 1)

	local panel = Instance.new("Frame")
	panel.Name = "DailyReward"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(560, 270)
	panel.BackgroundColor3 = COLOR_PANEL
	panel.BorderSizePixel = 0
	corner(panel, 16)
	stroke(panel, COLOR_ACCENT, 0.4)
	-- Smaller screens (phones): shrink to fit.
	local camera = workspace.CurrentCamera
	if camera then
		local fit = Instance.new("UIScale")
		local view = camera.ViewportSize
		fit.Scale = math.min(1, (view.X - 24) / 560, (view.Y - 24) / 270)
		fit.Parent = panel
	end
	local scaleBox = Instance.new("Frame")
	scaleBox.BackgroundTransparency = 1
	scaleBox.Size = UDim2.fromScale(1, 1)
	scaleBox.Parent = panel
	dailyPanel = panel

	local title = text(scaleBox, "Daily supply drop", 24, COLOR_TEXT, Enum.Font.GothamBlack)
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.Position = UDim2.fromOffset(0, 16)
	local sub = text(
		scaleBox,
		if ready
			then `Day {streak} of your streak. Come back every day for bigger drops!`
			else `Claimed! Day {streak} streak. Next drop in {formatCountdown(
				DailyTasks.secondsUntilReset(os.time(), Config.Tasks.DAY_LENGTH_SECONDS)
			)}.`,
		14,
		COLOR_MUTED,
		Enum.Font.GothamMedium
	)
	sub.TextXAlignment = Enum.TextXAlignment.Center
	sub.Position = UDim2.fromOffset(0, 48)

	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Position = UDim2.fromOffset(20, 82)
	row.Size = UDim2.new(1, -40, 0, 104)
	row.Parent = scaleBox
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 8)
	layout.Parent = row

	for i, reward in rewards do
		local claimed = i < today or (i == today and not ready)
		local isToday = i == today
		local box = Instance.new("Frame")
		box.LayoutOrder = i
		box.Size = UDim2.fromOffset(66, 100)
		box.BackgroundColor3 = if isToday then Color3.fromRGB(58, 40, 96) else COLOR_FIELD
		box.BorderSizePixel = 0
		corner(box, 10)
		if isToday then
			stroke(box, COLOR_GOLD, 0)
		end
		box.Parent = row
		local dayLabel = text(box, `DAY {i}`, 12, COLOR_MUTED, Enum.Font.GothamBold)
		dayLabel.TextXAlignment = Enum.TextXAlignment.Center
		dayLabel.Position = UDim2.fromOffset(0, 6)
		local icon = coin(box, 26)
		icon.AnchorPoint = Vector2.new(0.5, 0)
		icon.Position = UDim2.new(0.5, 0, 0, 28)
		local amount =
			text(box, formatNumber(reward.credits), 15, COLOR_GOLD, Enum.Font.GothamBlack)
		amount.TextXAlignment = Enum.TextXAlignment.Center
		amount.Position = UDim2.fromOffset(0, 58)
		local xpText = text(box, `+{reward.xp} XP`, 11, COLOR_XP, Enum.Font.GothamBold)
		xpText.TextXAlignment = Enum.TextXAlignment.Center
		xpText.Position = UDim2.fromOffset(0, 78)
		if claimed then
			local shade = Instance.new("TextLabel")
			shade.Size = UDim2.fromScale(1, 1)
			shade.BackgroundColor3 = Color3.new(0, 0, 0)
			shade.BackgroundTransparency = 0.45
			shade.Text = "✓"
			shade.TextSize = 30
			shade.Font = Enum.Font.GothamBlack
			shade.TextColor3 = COLOR_OK
			corner(shade, 10)
			shade.Parent = box
		end
	end

	local status = text(scaleBox, "", 13, COLOR_MUTED, Enum.Font.GothamMedium)
	status.TextXAlignment = Enum.TextXAlignment.Center
	status.Position = UDim2.new(0, 0, 1, -24)

	local claim = Instance.new("TextButton")
	claim.AnchorPoint = Vector2.new(0.5, 1)
	claim.Position = UDim2.new(0.5, 0, 1, -30)
	claim.Size = UDim2.fromOffset(200, 40)
	claim.BackgroundColor3 = if ready then COLOR_ACCENT else COLOR_FIELD
	claim.Text = if ready then "Claim" else "Close"
	claim.TextSize = 18
	claim.Font = Enum.Font.GothamBlack
	claim.TextColor3 = COLOR_TEXT
	-- Frees the mouse while the panel is open, even in first person.
	claim.Modal = true
	corner(claim, 10)
	claim.Parent = scaleBox

	local close = Instance.new("TextButton")
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -10, 0, 10)
	close.Size = UDim2.fromOffset(30, 30)
	close.BackgroundColor3 = COLOR_FIELD
	close.Text = "X"
	close.TextSize = 16
	close.Font = Enum.Font.GothamBlack
	close.TextColor3 = COLOR_MUTED
	corner(close, 8)
	close.Parent = scaleBox
	close.Activated:Connect(closeDaily)

	local busy = false
	claim.Activated:Connect(function()
		if not ready then
			closeDaily()
			return
		end
		if busy or not claimRemote then
			return
		end
		busy = true
		status.Text = "Opening the drop..."
		local remote = claimRemote :: RemoteFunction
		local ok, success, message = pcall(function()
			return remote:InvokeServer()
		end)
		busy = false
		if ok and success == true then
			closeDaily()
		else
			status.Text = if ok and typeof(message) == "string"
				then message
				else "Couldn't reach the server. Try again."
		end
	end)

	panel.Parent = screen
end

-- Lifecycle -----------------------------------------------------------------------

function ProgressionController.init() end

function ProgressionController.start()
	screen = Instance.new("ScreenGui")
	screen.Name = "ProgressionHud"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = false
	screen.DisplayOrder = 10
	screen.Enabled = false
	buildHud()
	screen.Parent = player:WaitForChild("PlayerGui")

	local function toggleDaily()
		if dailyPanel then
			closeDaily()
		elseif screen.Enabled and Config.DailyReward.ENABLED then
			openDaily()
		end
	end
	giftButton.Activated:Connect(toggleDaily)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if not processed and input.KeyCode == Config.DailyReward.TOGGLE_KEY then
			toggleDaily()
		end
	end)

	local autoOpened = false
	local function refresh()
		screen.Enabled = inGame()
		refreshHud()
		if
			screen.Enabled
			and Config.DailyReward.ENABLED
			and Config.DailyReward.AUTO_OPEN
			and not autoOpened
			and player:GetAttribute("DailyRewardReady") == true
		then
			autoOpened = true
			-- Give the world a moment to appear first.
			task.delay(1.5, function()
				if player:GetAttribute("DailyRewardReady") == true then
					openDaily()
				end
			end)
		end
	end
	for _, name in
		{
			Ranks.XP_ATTRIBUTE,
			Ranks.CREDITS_ATTRIBUTE,
			"DailyRewardReady",
			"DailyStreak",
			"DataSaving",
			"DataLoaded",
			CharacterOptions.JOINED_ATTRIBUTE,
			CharacterOptions.SAVED_ATTRIBUTE,
		}
	do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	-- A new day: the reward is ready again, so it may open once more.
	player:GetAttributeChangedSignal("DailyRewardReady"):Connect(function()
		if player:GetAttribute("DailyRewardReady") == true then
			autoOpened = false
			refresh()
		end
	end)
	refresh()

	local remotes = ReplicatedStorage:WaitForChild(REMOTES_FOLDER)
	local toast = remotes:WaitForChild(TOAST_REMOTE) :: RemoteEvent
	toast.OnClientEvent:Connect(onToast)
	claimRemote = remotes:WaitForChild(CLAIM_REMOTE) :: RemoteFunction
end

return ProgressionController
