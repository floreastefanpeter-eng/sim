--!strict
-- The laser range in the equipment dome.
--
-- * A rack (part tagged LaserRange.RACK_TAG) hands out a training rifle and
--   takes it back. The rifle only works inside the range (a part tagged
--   AREA_TAG) and goes back on the rack by itself if you walk out.
-- * The client asks to fire with FireLaser(aimPoint). The server checks the
--   astronaut holds a rifle, is in the range and is not firing too fast, then
--   casts the shot itself from the rifle's muzzle. A target only falls if the
--   server's own ray hits it.
-- * Every shot is shown to everyone else with LaserFired(shooter, from, to).
-- * Hits are counted in the player attribute RangeHits and shown on the
--   scoreboard. Lasers never hurt anyone.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local OxygenMath = require(Shared:WaitForChild("OxygenMath"))

local LaserRifle =
	require(script.Parent.Parent:WaitForChild("Equipment"):WaitForChild("LaserRifle"))

local RangeConfig = Config.LaserRange
local CHECK_SECONDS = 0.5
-- The muzzle must be this close to the shooter (stops spoofed rifles).
local MUZZLE_REACH = 8

local LaserRangeSystem = {}

local fireRemote: RemoteEvent
local firedRemote: RemoteEvent
local lastShot: { [Player]: number } = {}
local scoreboardLabels: { TextLabel } = {}

local function getRemotesFolder(): Folder
	local existing = ReplicatedStorage:FindFirstChild(RangeConfig.REMOTES_FOLDER)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = RangeConfig.REMOTES_FOLDER
	folder.Parent = ReplicatedStorage
	return folder
end

local function rootOf(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	if not character then
		return nil, nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return nil, nil
	end
	return root, humanoid
end

local function inRange(position: Vector3): boolean
	for _, area in CollectionService:GetTagged(RangeConfig.AREA_TAG) do
		if area:IsA("BasePart") then
			local round = area:IsA("Part") and area.Shape == Enum.PartType.Cylinder
			if OxygenMath.isPointInPart(position, area.CFrame, area.Size, round) then
				return true
			end
		end
	end
	return false
end

local function findRifle(player: Player): Tool?
	local containers: { Instance } = {}
	if player.Character then
		table.insert(containers, player.Character)
	end
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		table.insert(containers, backpack)
	end
	for _, container in containers do
		local tool = container:FindFirstChild(RangeConfig.RIFLE_NAME)
		if tool and tool:IsA("Tool") then
			return tool
		end
	end
	return nil
end

local function returnRifle(player: Player)
	local rifle = findRifle(player)
	if rifle then
		rifle:Destroy()
	end
end

-- Scoreboard ---------------------------------------------------------------------

local function refreshScoreboard()
	local scores = {}
	for _, player in Players:GetPlayers() do
		local hits = player:GetAttribute(RangeConfig.HITS_ATTRIBUTE)
		if typeof(hits) == "number" and hits > 0 then
			table.insert(scores, { name = player.DisplayName, hits = hits })
		end
	end
	table.sort(scores, function(a, b)
		return a.hits > b.hits
	end)
	for i, label in scoreboardLabels do
		local entry = scores[i]
		label.Text = if entry then `{i}.  {entry.name}   {entry.hits}` else `{i}.  ---`
	end
end

local function setupScoreboard(board: Instance)
	if not board:IsA("BasePart") then
		return
	end
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = board

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromRGB(10, 16, 28)
	frame.BorderSizePixel = 0
	frame.Parent = gui

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromScale(0.05, 0.04)
	title.Size = UDim2.fromScale(0.9, 0.2)
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.TextColor3 = RangeConfig.BEAM_COLOR
	title.Text = "LASER RANGE · TOP SHOTS"
	title.Parent = frame

	for i = 1, 5 do
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromScale(0.08, 0.28 + (i - 1) * 0.14)
		label.Size = UDim2.fromScale(0.84, 0.12)
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextColor3 = Color3.new(1, 1, 1)
		label.Parent = frame
		table.insert(scoreboardLabels, label)
	end
	refreshScoreboard()
end

-- Targets ------------------------------------------------------------------------

local function targetFor(part: Instance): Model?
	local current: Instance? = part.Parent
	while current and current ~= workspace do
		if current:IsA("Model") and CollectionService:HasTag(current, RangeConfig.TARGET_TAG) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function knockDown(target: Model)
	target:SetAttribute("Down", true)
	task.delay(RangeConfig.TARGET_RESET_SECONDS, function()
		if target.Parent then
			target:SetAttribute("Down", false)
		end
	end)
end

-- Firing ---------------------------------------------------------------------------

local function onFire(player: Player, aim: unknown)
	if typeof(aim) ~= "Vector3" then
		return
	end
	local aimPoint = aim :: Vector3
	if aimPoint ~= aimPoint or aimPoint.Magnitude > 1e5 then
		return -- NaN or absurd
	end

	local now = os.clock()
	local previous = lastShot[player]
	-- A little slack for network jitter.
	if previous and now - previous < RangeConfig.FIRE_COOLDOWN * 0.8 then
		return
	end

	local root = rootOf(player)
	local character = player.Character
	if not root or not character then
		return
	end
	local rifle = character:FindFirstChild(RangeConfig.RIFLE_NAME)
	if not rifle or not rifle:IsA("Tool") then
		return
	end
	local muzzle = rifle:FindFirstChild("Muzzle")
	if not muzzle or not muzzle:IsA("BasePart") then
		return
	end
	if not inRange(root.Position) then
		return
	end
	local from = muzzle.Position
	if (from - root.Position).Magnitude > MUZZLE_REACH then
		return
	end
	local offset = aimPoint - from
	if offset.Magnitude < 0.5 then
		return
	end
	lastShot[player] = now

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local direction = offset.Unit * RangeConfig.MAX_RANGE
	local result = workspace:Raycast(from, direction, params)
	local to = if result then result.Position else from + direction

	if result then
		local target = targetFor(result.Instance)
		if
			target
			and target:GetAttribute("Down") ~= true
			and result.Instance.Name:sub(1, 4) == "Face"
		then
			knockDown(target)
			local hits = player:GetAttribute(RangeConfig.HITS_ATTRIBUTE)
			player:SetAttribute(
				RangeConfig.HITS_ATTRIBUTE,
				(if typeof(hits) == "number" then hits else 0) + 1
			)
			refreshScoreboard()
		end
	end

	for _, other in Players:GetPlayers() do
		if other ~= player then
			firedRemote:FireClient(other, player, from, to)
		end
	end
end

-- Rack -----------------------------------------------------------------------------

local function setupRack(rack: Instance)
	if not rack:IsA("BasePart") or rack:FindFirstChild("RiflePrompt") then
		return
	end
	-- Two display rifles resting on the rack.
	for i = -1, 1, 2 do
		local display = LaserRifle.create()
		local handle = display:FindFirstChild("Handle") :: BasePart
		handle.Anchored = true
		handle:PivotTo(
			rack.CFrame * CFrame.new(0.9, 0.6 + i * 0.9, 0) * CFrame.Angles(0, 0, math.rad(90))
		)
		local model = Instance.new("Model")
		model.Name = "DisplayRifle"
		for _, child in display:GetChildren() do
			child.Parent = model
		end
		display:Destroy()
		model.Parent = rack
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RiflePrompt"
	prompt.ActionText = "Take / return rifle"
	prompt.ObjectText = "Training rifle"
	prompt.HoldDuration = 0.3
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = rack
	prompt.Triggered:Connect(function(player)
		if findRifle(player) then
			returnRifle(player)
			return
		end
		local root, humanoid = rootOf(player)
		if not root or not humanoid or not inRange(root.Position) then
			return
		end
		local character = player.Character
		if not character then
			return
		end
		local rifle = LaserRifle.create()
		rifle.Parent = player:FindFirstChildOfClass("Backpack") or character
		humanoid:EquipTool(rifle)
	end)
end

local function returnStrayRifles()
	for _, player in Players:GetPlayers() do
		local rifle = findRifle(player)
		if rifle then
			local root = rootOf(player)
			if not root or not inRange(root.Position) or rifle.Parent ~= player.Character then
				rifle:Destroy()
			end
		end
	end
end

function LaserRangeSystem.init()
	local folder = getRemotesFolder()
	fireRemote = Instance.new("RemoteEvent")
	fireRemote.Name = RangeConfig.FIRE_REMOTE
	fireRemote.Parent = folder
	firedRemote = Instance.new("RemoteEvent")
	firedRemote.Name = RangeConfig.FIRED_REMOTE
	firedRemote.Parent = folder
end

function LaserRangeSystem.start()
	fireRemote.OnServerEvent:Connect(onFire)
	Players.PlayerRemoving:Connect(function(player)
		lastShot[player] = nil
		task.delay(0.5, refreshScoreboard)
	end)

	CollectionService:GetInstanceAddedSignal(RangeConfig.RACK_TAG):Connect(setupRack)
	for _, rack in CollectionService:GetTagged(RangeConfig.RACK_TAG) do
		setupRack(rack)
	end
	CollectionService:GetInstanceAddedSignal(RangeConfig.SCOREBOARD_TAG):Connect(setupScoreboard)
	for _, board in CollectionService:GetTagged(RangeConfig.SCOREBOARD_TAG) do
		setupScoreboard(board)
	end

	while true do
		task.wait(CHECK_SECONDS)
		returnStrayRifles()
	end
end

return LaserRangeSystem
