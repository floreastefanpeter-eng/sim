--!strict
-- Oxygen HUD: a bar at the bottom of the screen that shows the oxygen the
-- server reports through player attributes. Read-only: the client never
-- changes oxygen itself.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local OxygenMath = require(Shared:WaitForChild("OxygenMath")) :: any

local OxygenConfig = Config.Oxygen

local COLOR_OK = Color3.fromRGB(90, 210, 255)
local COLOR_LOW = Color3.fromRGB(255, 80, 60)
local COLOR_TEXT = Color3.fromRGB(235, 240, 245)
local COLOR_REFILL = Color3.fromRGB(120, 255, 180)

local OxygenController = {}

type Hud = {
	gui: ScreenGui,
	fill: Frame,
	percent: TextLabel,
	status: TextLabel,
	stroke: UIStroke,
}

local hud: Hud? = nil
local fillTween: Tween? = nil
local flashTween: Tween? = nil

local function makeLabel(parent: Instance, name: string, size: UDim2, position: UDim2): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Size = size
	label.Position = position
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = COLOR_TEXT
	label.TextScaled = true
	label.Parent = parent
	return label
end

local function buildHud(parent: Instance): Hud
	local gui = Instance.new("ScreenGui")
	gui.Name = "OxygenHud"
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Parent = parent

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -24)
	panel.Size = UDim2.new(0.3, 0, 0, 64)
	panel.BackgroundColor3 = Color3.fromRGB(15, 20, 30)
	panel.BackgroundTransparency = 0.25
	panel.Parent = gui

	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MinSize = Vector2.new(240, 64)
	sizeLimit.MaxSize = Vector2.new(420, 64)
	sizeLimit.Parent = panel

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = panel

	local stroke = Instance.new("UIStroke")
	stroke.Color = COLOR_OK
	stroke.Thickness = 2
	stroke.Parent = panel

	makeLabel(panel, "Title", UDim2.fromOffset(40, 26), UDim2.fromOffset(10, 8)).Text = "O2"
	local percent = makeLabel(panel, "Percent", UDim2.fromOffset(60, 22), UDim2.new(1, -70, 0, 10))
	percent.TextXAlignment = Enum.TextXAlignment.Right

	local track = Instance.new("Frame")
	track.Name = "Track"
	track.Position = UDim2.fromOffset(56, 12)
	track.Size = UDim2.new(1, -136, 0, 18)
	track.BackgroundColor3 = Color3.fromRGB(40, 48, 60)
	track.Parent = panel
	Instance.new("UICorner").Parent = track

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = COLOR_OK
	fill.Parent = track
	Instance.new("UICorner").Parent = fill

	local status = makeLabel(panel, "Status", UDim2.new(1, -20, 0, 18), UDim2.fromOffset(10, 38))
	status.Font = Enum.Font.Gotham

	return { gui = gui, fill = fill, percent = percent, status = status, stroke = stroke }
end

local function setFlashing(ui: Hud, on: boolean)
	if on and not flashTween then
		local tween = TweenService:Create(
			ui.stroke,
			TweenInfo.new(0.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Transparency = 0.8 }
		)
		tween:Play()
		flashTween = tween
	elseif not on and flashTween then
		flashTween:Cancel()
		flashTween = nil
		ui.stroke.Transparency = 0
	end
end

local function refresh()
	local ui = hud
	if not ui then
		return
	end
	local player = Players.LocalPlayer
	local oxygen = player:GetAttribute("Oxygen")
	local maxOxygen = player:GetAttribute("MaxOxygen")
	if typeof(oxygen) ~= "number" or typeof(maxOxygen) ~= "number" or maxOxygen <= 0 then
		ui.gui.Enabled = false
		return
	end
	ui.gui.Enabled = true

	local fraction = math.clamp(oxygen / maxOxygen, 0, 1)
	local low = OxygenMath.isLow(oxygen, maxOxygen, OxygenConfig.WARNING_FRACTION)
	local pressurised = player:GetAttribute("InPressurisedArea") == true
	local color = if low then COLOR_LOW else COLOR_OK

	if fillTween then
		fillTween:Cancel()
	end
	local tween = TweenService:Create(
		ui.fill,
		TweenInfo.new(OxygenConfig.TICK_SECONDS, Enum.EasingStyle.Linear),
		{ Size = UDim2.fromScale(fraction, 1), BackgroundColor3 = color }
	)
	tween:Play()
	fillTween = tween

	ui.percent.Text = `{math.floor(fraction * 100 + 0.5)}%`
	ui.stroke.Color = color

	if pressurised then
		ui.status.Text = if fraction >= 1
			then "Pressurised: tank full"
			else "Pressurised: refilling"
		ui.status.TextColor3 = COLOR_REFILL
	elseif oxygen <= 0 then
		ui.status.Text = "OUT OF OXYGEN! Get inside now!"
		ui.status.TextColor3 = COLOR_LOW
	elseif low then
		ui.status.Text = "LOW OXYGEN: head back inside"
		ui.status.TextColor3 = COLOR_LOW
	else
		ui.status.Text = "No air outside: oxygen draining"
		ui.status.TextColor3 = COLOR_TEXT
	end

	setFlashing(ui, low and not pressurised)
end

function OxygenController.init()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	hud = buildHud(playerGui)
end

function OxygenController.start()
	local player = Players.LocalPlayer
	for _, name in { "Oxygen", "MaxOxygen", "InPressurisedArea" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()
end

return OxygenController
