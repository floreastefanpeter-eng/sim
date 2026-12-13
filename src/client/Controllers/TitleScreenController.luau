--!strict
-- The title screen shown when a player first joins: the game's name in the
-- middle of a starry sky over the purple planet, and a button to join.
-- Nothing spawns until the button is pressed (see server JoinSystem).
--
-- The name and the button text come from Config (GAME_NAME, GAME_TAGLINE,
-- TitleScreen.JOIN_BUTTON_TEXT).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local CharacterOptions = require(Shared:WaitForChild("CharacterOptions"))

local COLOR_SPACE_TOP = Color3.fromRGB(26, 12, 52)
local COLOR_SPACE_BOTTOM = Color3.fromRGB(6, 4, 16)
local COLOR_PLANET_LIGHT = Color3.fromRGB(176, 104, 236)
local COLOR_PLANET_DARK = Color3.fromRGB(58, 22, 104)
local COLOR_GLOW = Color3.fromRGB(190, 140, 255)
local COLOR_TEXT = Color3.fromRGB(245, 240, 255)
local COLOR_MUTED = Color3.fromRGB(190, 175, 225)
local COLOR_BUTTON = Color3.fromRGB(140, 80, 230)
local COLOR_BUTTON_LIGHT = Color3.fromRGB(190, 130, 255)

local STAR_COUNT = 140
local JOIN_TIMEOUT = 15

local TitleScreenController = {}

local player = Players.LocalPlayer
local gui: ScreenGui? = nil
local root: Frame? = nil
local title: TextLabel? = nil
local tagline: TextLabel? = nil
local button: TextButton? = nil
local joining = false

local function round(parent: Instance, radius: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
end

local function gradient(parent: Instance, from: Color3, to: Color3, rotation: number)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(from, to)
	g.Rotation = rotation
	g.Parent = parent
end

local function circle(parent: Instance, size: UDim2, position: UDim2, color: Color3): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Size = size
	f.Position = position
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	round(f, UDim.new(0.5, 0))
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.DominantAxis = Enum.DominantAxis.Width
	aspect.Parent = f
	f.Parent = parent
	return f
end

local function addStars(parent: Instance)
	local random = Random.new(7)
	for i = 1, STAR_COUNT do
		local size = random:NextInteger(1, 3)
		local star = Instance.new("Frame")
		star.Name = "Star"
		star.BorderSizePixel = 0
		star.BackgroundColor3 = Color3.new(1, 1, 1)
		star.BackgroundTransparency = random:NextNumber(0.1, 0.6)
		star.Size = UDim2.fromOffset(size, size)
		star.Position = UDim2.fromScale(random:NextNumber(), random:NextNumber(0, 0.85))
		round(star, UDim.new(0.5, 0))
		star.Parent = parent
		-- Every few stars twinkle.
		if i % 4 == 0 then
			TweenService:Create(
				star,
				TweenInfo.new(
					random:NextNumber(1.2, 3),
					Enum.EasingStyle.Sine,
					Enum.EasingDirection.InOut,
					-1,
					true
				),
				{ BackgroundTransparency = 0.9 }
			):Play()
		end
	end
end

local function build(playerGui: PlayerGui)
	local screen = Instance.new("ScreenGui")
	screen.Name = "TitleScreen"
	screen.IgnoreGuiInset = true
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 100
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local group = Instance.new("Frame")
	group.Name = "Root"
	group.Size = UDim2.fromScale(1, 1)
	group.BackgroundColor3 = COLOR_SPACE_BOTTOM
	group.BorderSizePixel = 0
	gradient(group, COLOR_SPACE_TOP, COLOR_SPACE_BOTTOM, 90)
	group.Parent = screen

	addStars(group)

	-- A bright white sun, high on the right.
	local sunGlow =
		circle(group, UDim2.fromScale(0.14, 0.14), UDim2.fromScale(0.82, 0.18), Color3.new(1, 1, 1))
	sunGlow.BackgroundTransparency = 0.85
	circle(group, UDim2.fromScale(0.035, 0.035), UDim2.fromScale(0.82, 0.18), Color3.new(1, 1, 1))

	-- The purple planet rising from the bottom of the screen.
	local atmosphere =
		circle(group, UDim2.fromScale(1.5, 1.5), UDim2.fromScale(0.5, 1.68), COLOR_GLOW)
	atmosphere.BackgroundTransparency = 0.82
	local planet =
		circle(group, UDim2.fromScale(1.42, 1.42), UDim2.fromScale(0.5, 1.68), COLOR_PLANET_LIGHT)
	gradient(planet, COLOR_PLANET_LIGHT, COLOR_PLANET_DARK, 60)

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	titleLabel.Position = UDim2.fromScale(0.5, 0.4)
	titleLabel.Size = UDim2.fromScale(0.8, 0.16)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.GothamBlack
	titleLabel.Text = string.upper(Config.GAME_NAME)
	titleLabel.TextColor3 = COLOR_TEXT
	titleLabel.TextScaled = true
	local maxSize = Instance.new("UITextSizeConstraint")
	maxSize.MaxTextSize = 96
	maxSize.Parent = titleLabel
	local stroke = Instance.new("UIStroke")
	stroke.Color = COLOR_BUTTON
	stroke.Thickness = 3
	stroke.Transparency = 0.3
	stroke.Parent = titleLabel
	titleLabel.Parent = group

	local taglineLabel = Instance.new("TextLabel")
	taglineLabel.Name = "Tagline"
	taglineLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	taglineLabel.Position = UDim2.fromScale(0.5, 0.5)
	taglineLabel.Size = UDim2.fromScale(0.8, 0.05)
	taglineLabel.BackgroundTransparency = 1
	taglineLabel.Font = Enum.Font.GothamMedium
	taglineLabel.Text = Config.GAME_TAGLINE
	taglineLabel.TextColor3 = COLOR_MUTED
	taglineLabel.TextScaled = true
	local taglineMax = Instance.new("UITextSizeConstraint")
	taglineMax.MaxTextSize = 28
	taglineMax.Parent = taglineLabel
	taglineLabel.Parent = group

	local joinButton = Instance.new("TextButton")
	joinButton.Name = "JoinButton"
	joinButton.AnchorPoint = Vector2.new(0.5, 0.5)
	joinButton.Position = UDim2.fromScale(0.5, 0.62)
	joinButton.Size = UDim2.fromOffset(280, 60)
	joinButton.BackgroundColor3 = COLOR_BUTTON
	joinButton.AutoButtonColor = false
	joinButton.Font = Enum.Font.GothamBold
	joinButton.Text = Config.TitleScreen.JOIN_BUTTON_TEXT
	joinButton.TextColor3 = COLOR_TEXT
	joinButton.TextSize = 24
	round(joinButton, UDim.new(0, 30))
	local buttonStroke = Instance.new("UIStroke")
	buttonStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	buttonStroke.Color = Color3.new(1, 1, 1)
	buttonStroke.Transparency = 0.6
	buttonStroke.Thickness = 2
	buttonStroke.Parent = joinButton
	local scale = Instance.new("UIScale")
	scale.Parent = joinButton
	joinButton.Parent = group

	local hover = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	joinButton.MouseEnter:Connect(function()
		TweenService:Create(scale, hover, { Scale = 1.06 }):Play()
		TweenService:Create(joinButton, hover, { BackgroundColor3 = COLOR_BUTTON_LIGHT }):Play()
	end)
	joinButton.MouseLeave:Connect(function()
		TweenService:Create(scale, hover, { Scale = 1 }):Play()
		TweenService:Create(joinButton, hover, { BackgroundColor3 = COLOR_BUTTON }):Play()
	end)

	screen.Parent = playerGui
	gui = screen
	root = group
	title = titleLabel
	tagline = taglineLabel
	button = joinButton
end

local function playIntro()
	local titleLabel, taglineLabel, joinButton = title, tagline, button
	if not titleLabel or not taglineLabel or not joinButton then
		return
	end
	local ease = TweenInfo.new(1.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

	titleLabel.TextTransparency = 1
	titleLabel.Position = UDim2.fromScale(0.5, 0.44)
	TweenService
		:Create(titleLabel, ease, { TextTransparency = 0, Position = UDim2.fromScale(0.5, 0.4) })
		:Play()

	taglineLabel.TextTransparency = 1
	task.delay(0.4, function()
		TweenService:Create(taglineLabel, ease, { TextTransparency = 0 }):Play()
	end)

	joinButton.Visible = false
	task.delay(0.8, function()
		joinButton.Visible = true
	end)
end

local function close()
	local screen, group = gui, root
	if not screen or not group then
		return
	end
	gui = nil
	-- Fade every piece of the screen out together, then remove it.
	local info = TweenInfo.new(0.8, Enum.EasingStyle.Quad)
	local items: { Instance } = group:GetDescendants()
	table.insert(items, group)
	for _, item in items do
		if item:IsA("TextLabel") or item:IsA("TextButton") then
			TweenService:Create(item, info, { TextTransparency = 1, BackgroundTransparency = 1 })
				:Play()
		elseif item:IsA("Frame") then
			TweenService:Create(item, info, { BackgroundTransparency = 1 }):Play()
		elseif item:IsA("UIStroke") then
			TweenService:Create(item, info, { Transparency = 1 }):Play()
		end
	end
	task.delay(info.Time + 0.1, function()
		screen:Destroy()
	end)
end

local function waitForCharacter(timeout: number): boolean
	if player.Character then
		return true
	end
	local started = os.clock()
	while not player.Character and os.clock() - started < timeout do
		task.wait(0.1)
	end
	return player.Character ~= nil
end

local function getJoinRemote(): RemoteEvent?
	local remotes = ReplicatedStorage:WaitForChild(CharacterOptions.REMOTES_FOLDER, 10)
	local remote = remotes and remotes:WaitForChild(CharacterOptions.JOIN_REMOTE, 5)
	if remote and remote:IsA("RemoteEvent") then
		return remote
	end
	return nil
end

local function onJoinPressed()
	local joinButton = button
	if joining or not joinButton then
		return
	end
	joining = true
	joinButton.Text = "Launching..."
	print("[AstronautSim] Join pressed")

	local remote = getJoinRemote()
	if not remote then
		warn(
			"[AstronautSim] The server has no JoinGame remote. Check the Output for server errors."
		)
		joinButton.Text = "Server not ready, try again"
		joining = false
		return
	end
	remote:FireServer()

	if waitForCharacter(JOIN_TIMEOUT) then
		close()
	else
		warn(
			"[AstronautSim] Joined, but no character arrived. Check the Output for JoinSystem messages."
		)
		joinButton.Text = "Try again"
		joining = false
	end
end

function TitleScreenController.init()
	if not Config.TitleScreen.ENABLED then
		return
	end
	build(player:WaitForChild("PlayerGui") :: PlayerGui)
end

function TitleScreenController.start()
	local joinButton = button
	if not joinButton then
		return
	end
	playIntro()
	-- Connected straight away, so the button always responds.
	joinButton.Activated:Connect(onJoinPressed)
end

return TitleScreenController
