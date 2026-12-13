--!strict
-- Puts the helmet and life support backpack on every astronaut outside, and
-- takes them off indoors, with a short animation.
--
-- The server builds the kit on each character, invisible (see server
-- Appearance/Uniform.luau), and says whether each player is in a pressurised
-- area (the InPressurisedArea player attribute, from OxygenSystem). This
-- controller only animates what it sees, for all players, so it can't be used
-- to cheat: oxygen is still worked out by the server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local CharacterOptions = require(Shared:WaitForChild("CharacterOptions"))

local SHOWN_ATTRIBUTE = "ShownTransparency"
-- How much bigger the glass starts when it drops on, and ends when it lifts.
local GLASS_START_SCALE = 1.22

type Watch = {
	kit: Model?,
	shown: boolean,
	ready: boolean,
	tweens: { Tween },
	connections: { RBXScriptConnection },
	characterConnections: { RBXScriptConnection },
	spawnId: number,
}

local HelmetController = {}

local localPlayer = Players.LocalPlayer
local watches: { [Player]: Watch } = {}
local toast: TextLabel? = nil
local toastId = 0

-- Toast for the local player ----------------------------------------------------

local function getToast(): TextLabel
	local existing = toast
	if existing and existing.Parent then
		return existing
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = "HelmetToast"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 20
	screen.IgnoreGuiInset = false

	local l = Instance.new("TextLabel")
	l.AnchorPoint = Vector2.new(0.5, 0)
	l.Position = UDim2.new(0.5, 0, 0, 70)
	l.Size = UDim2.fromOffset(0, 34)
	l.AutomaticSize = Enum.AutomaticSize.X
	l.BackgroundColor3 = Color3.fromRGB(20, 14, 36)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextSize = 16
	l.TextColor3 = Color3.fromRGB(235, 245, 255)
	l.TextTransparency = 1
	l.Text = ""
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = l
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 18)
	pad.PaddingRight = UDim.new(0, 18)
	pad.Parent = l
	l.Parent = screen
	screen.Parent = localPlayer:WaitForChild("PlayerGui")
	toast = l
	return l
end

local function showToast(message: string)
	local l = getToast()
	toastId += 1
	local id = toastId
	l.Text = message
	local fadeIn = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(l, fadeIn, { BackgroundTransparency = 0.15, TextTransparency = 0 }):Play()
	task.delay(2.2, function()
		if toastId == id then
			local fadeOut = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			TweenService:Create(l, fadeOut, { BackgroundTransparency = 1, TextTransparency = 1 })
				:Play()
		end
	end)
end

-- The kit ---------------------------------------------------------------------------

local function stopTweens(watch: Watch)
	for _, tween in watch.tweens do
		tween:Cancel()
	end
	table.clear(watch.tweens)
end

local function play(watch: Watch, instance: Instance, info: TweenInfo, goal: { [string]: any })
	local tween = TweenService:Create(instance, info, goal)
	table.insert(watch.tweens, tween)
	tween:Play()
end

-- Shows or hides the kit. animate = false snaps it (used when a new kit
-- appears, e.g. after a respawn or a change in the character creator).
local function setKit(watch: Watch, show: boolean, animate: boolean)
	local kit = watch.kit
	stopTweens(watch)
	if not kit or not kit.Parent then
		return
	end
	local seconds = if show
		then Config.Uniform.HELMET_ON_SECONDS
		else Config.Uniform.HELMET_OFF_SECONDS
	local fade = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local drop = TweenInfo.new(seconds, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

	for _, part in kit:GetDescendants() do
		if part:IsA("BasePart") then
			local shownValue = part:GetAttribute(SHOWN_ATTRIBUTE)
			local target = if show and typeof(shownValue) == "number" then shownValue else 1
			if animate then
				play(watch, part, fade, { Transparency = target })
			else
				part.Transparency = target
			end
			-- The glass drops down onto the neck ring, and lifts off.
			local mesh = part:FindFirstChildOfClass("SpecialMesh")
			if mesh and part.Name == Config.Uniform.HELMET_GLASS_NAME then
				local big = Vector3.one * GLASS_START_SCALE
				if animate and show then
					mesh.Scale = big
					play(watch, mesh, drop, { Scale = Vector3.one })
				elseif animate then
					play(watch, mesh, fade, { Scale = big })
				else
					mesh.Scale = Vector3.one
				end
			end
		elseif part:IsA("Light") then
			if show and animate then
				-- Lamps click on once the helmet is sealed.
				part.Enabled = false
				task.delay(seconds * 0.8, function()
					if watch.shown and part.Parent then
						part.Enabled = true
					end
				end)
			else
				part.Enabled = show
			end
		end
	end
end

local function wantsKit(player: Player): boolean
	local watch = watches[player]
	if not watch or not watch.ready then
		return false
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	-- Not while the new astronaut is still in the character creator.
	if player:GetAttribute(CharacterOptions.SAVED_ATTRIBUTE) == false then
		return false
	end
	return player:GetAttribute("InPressurisedArea") == false
end

local function refresh(player: Player)
	local watch = watches[player]
	if not watch then
		return
	end
	local show = wantsKit(player)
	if show == watch.shown then
		return
	end
	watch.shown = show
	setKit(watch, show, true)
	if player == localPlayer then
		showToast(
			if show then "Helmet sealed: on suit oxygen" else "Helmet off: breathing base air"
		)
	end
end

-- Characters ------------------------------------------------------------------------

local function useKit(player: Player, kit: Instance)
	local watch = watches[player]
	if not watch or not kit:IsA("Model") then
		return
	end
	stopTweens(watch)
	watch.kit = kit
	setKit(watch, watch.shown, false)
end

local function onCharacter(player: Player, character: Model)
	local watch = watches[player]
	if not watch then
		return
	end
	for _, c in watch.characterConnections do
		c:Disconnect()
	end
	table.clear(watch.characterConnections)
	stopTweens(watch)
	watch.kit = nil
	watch.shown = false
	watch.ready = false
	watch.spawnId += 1
	local spawnId = watch.spawnId

	table.insert(
		watch.characterConnections,
		character.ChildAdded:Connect(function(child)
			if child.Name == Config.Uniform.EVA_KIT_NAME then
				useKit(player, child)
			end
		end)
	)
	local existing = character:FindFirstChild(Config.Uniform.EVA_KIT_NAME)
	if existing then
		useKit(player, existing)
	end

	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		table.insert(
			watch.characterConnections,
			humanoid.Died:Connect(function()
				refresh(player)
			end)
		)
	end

	task.delay(Config.Uniform.SPAWN_GRACE_SECONDS, function()
		if watches[player] == watch and watch.spawnId == spawnId then
			watch.ready = true
			refresh(player)
		end
	end)
end

local function watchPlayer(player: Player)
	if watches[player] then
		return
	end
	local watch: Watch = {
		kit = nil,
		shown = false,
		ready = false,
		tweens = {},
		connections = {},
		characterConnections = {},
		spawnId = 0,
	}
	watches[player] = watch

	local function onChange()
		refresh(player)
	end
	table.insert(
		watch.connections,
		player:GetAttributeChangedSignal("InPressurisedArea"):Connect(onChange)
	)
	table.insert(
		watch.connections,
		player:GetAttributeChangedSignal(CharacterOptions.SAVED_ATTRIBUTE):Connect(onChange)
	)
	table.insert(
		watch.connections,
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
	)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
end

local function unwatchPlayer(player: Player)
	local watch = watches[player]
	if not watch then
		return
	end
	watches[player] = nil
	stopTweens(watch)
	for _, c in watch.connections do
		c:Disconnect()
	end
	for _, c in watch.characterConnections do
		c:Disconnect()
	end
end

function HelmetController.init() end

function HelmetController.start()
	if not Config.Uniform.ENABLED then
		return
	end
	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(unwatchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
end

return HelmetController
