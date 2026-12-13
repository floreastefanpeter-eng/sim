--!strict
-- Exploring the planet: caves dug into the mountain ring, mineral deposits
-- to mine, and the sample analyser where you hand them in.
--
-- * Caves: a tunnel into the mountains ending in a big chamber, with a
--   blinking beacon at the entrance. Lumen crystals grow in the tunnels and
--   rare Starcore in the chambers. Violetite is scattered on the open plain.
--   Meteor showers (WeatherSystem) leave meteorite fragments.
-- * Hold E on a deposit to mine it. You carry up to CARRY_LIMIT samples
--   (player attribute "CarriedSamples"). Mined deposits grow back.
-- * Hand samples in at the analyser in the rover bay for XP and credits.
--
-- Any part tagged "MineralDeposit" with a Mineral attribute (a mineral id
-- from Shared/Minerals.luau) works as a deposit, so you can place your own.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Minerals = require(Shared:WaitForChild("Minerals"))
local MissionConfig = require(Shared:WaitForChild("MissionConfig"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log")) :: any

local Missions = script.Parent.Parent:WaitForChild("Missions")
local Net = require(Missions:WaitForChild("Net"))
local Spots = require(Missions:WaitForChild("Spots"))

type MineralId = Minerals.MineralId

type Deposit = {
	core: BasePart,
	mineral: string,
	prompt: ProximityPrompt,
	resting: boolean,
	saved: { [BasePart]: number },
}

local X = MissionConfig.Exploration
local USE_RANGE = 9

local ExplorationSystem = {}

local rng = Random.new(Config.World.SEED + 7)
local deposits: { [BasePart]: Deposit } = {}
local carried: { [Player]: { string } } = {}
local folder: Folder? = nil

local function worldFolder(): Folder
	local existing = folder
	if existing then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = "Exploration"
	f.Parent = workspace
	folder = f
	return f
end

-- Carried samples ----------------------------------------------------------------

local function publishSamples(player: Player)
	player:SetAttribute(
		MissionConfig.SAMPLES_ATTRIBUTE,
		HttpService:JSONEncode(carried[player] or {})
	)
end

function ExplorationSystem.getSamples(player: Player): { string }
	return table.clone(carried[player] or {})
end

-- Deposits --------------------------------------------------------------------------

local function setResting(deposit: Deposit, resting: boolean)
	deposit.resting = resting
	deposit.prompt.Enabled = not resting
	local model = deposit.core.Parent
	local root: Instance = if model and model:IsA("Model") then model else deposit.core
	local parts: { Instance } = root:GetDescendants()
	table.insert(parts, root)
	for _, item in parts do
		if item:IsA("BasePart") then
			if resting then
				deposit.saved[item] = item.Transparency
				item.Transparency = 1
				item.CanCollide = false
			else
				item.Transparency = deposit.saved[item] or item.Transparency
				item.CanCollide = item == deposit.core
			end
		elseif item:IsA("Light") then
			item.Enabled = not resting
		end
	end
end

local function onMine(player: Player, deposit: Deposit)
	if deposit.resting or not Spots.isNear(player, deposit.core.Position, USE_RANGE + 5) then
		return
	end
	local mineral = Minerals.get(deposit.mineral)
	if not mineral then
		return
	end
	local list = carried[player]
	if not list then
		list = {}
		carried[player] = list
	end
	if #list >= X.CARRY_LIMIT then
		Net.alert(
			player,
			"info",
			"Sample bag full",
			"Hand your samples in at the analyser in the rover bay."
		)
		return
	end
	table.insert(list, mineral.id)
	publishSamples(player)

	local lifetime = deposit.core:GetAttribute("Lifetime")
	if typeof(lifetime) == "number" then
		-- One-off pickups (meteorite fragments) just disappear.
		local model = deposit.core.Parent
		if model and model:IsA("Model") then
			model:Destroy()
		else
			deposit.core:Destroy()
		end
		return
	end
	setResting(deposit, true)
	task.delay(X.RESPAWN_SECONDS, function()
		if deposit.core.Parent then
			setResting(deposit, false)
		end
	end)
end

local function addDeposit(instance: Instance)
	if not instance:IsA("BasePart") or deposits[instance] then
		return
	end
	local core = instance
	local mineralId = core:GetAttribute("Mineral")
	local mineral = Minerals.get(if typeof(mineralId) == "string" then mineralId else "")
	if not mineral then
		Log.warn("ExplorationSystem", `{core:GetFullName()} has no valid Mineral attribute`)
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "MinePrompt"
	prompt.ActionText = if mineral.id == "meteorite" then "Collect" else "Mine"
	prompt.ObjectText = mineral.name
	prompt.HoldDuration = if mineral.id == "meteorite" then 1 else X.MINE_HOLD
	prompt.MaxActivationDistance = USE_RANGE
	prompt.RequiresLineOfSight = false
	prompt.Parent = core

	local deposit: Deposit = {
		core = core,
		mineral = mineral.id,
		prompt = prompt,
		resting = false,
		saved = {},
	}
	deposits[core] = deposit
	prompt.Triggered:Connect(function(player: Player)
		onMine(player, deposit)
	end)

	local lifetime = core:GetAttribute("Lifetime")
	if typeof(lifetime) == "number" then
		task.delay(lifetime, function()
			if core.Parent then
				core:Destroy()
			end
		end)
	end
end

local function removeDeposit(instance: Instance)
	if instance:IsA("BasePart") and instance.Parent == nil then
		deposits[instance] = nil
	end
end

-- A glowing crystal cluster growing out of `cf` (its UpVector is the
-- surface normal). Returns the tagged core.
local function crystal(parent: Instance, mineralId: MineralId, cf: CFrame, scale: number): BasePart
	local mineral = Minerals.get(mineralId) :: Minerals.Mineral
	local model = Instance.new("Model")
	model.Name = `Deposit_{mineralId}`

	local core = Instance.new("Part")
	core.Name = "Rock"
	core.Anchored = true
	core.Size = Vector3.new(2.6, 1.2, 2.6) * scale
	core.CFrame = cf * CFrame.new(0, 0.3 * scale, 0)
	core.Color = Color3.fromRGB(34, 22, 48)
	core.Material = Enum.Material.Basalt
	core:SetAttribute("Mineral", mineralId)
	core.Parent = model

	local shards = rng:NextInteger(3, 5)
	for i = 1, shards do
		local length = rng:NextNumber(1.6, 3.4) * scale
		local width = rng:NextNumber(0.35, 0.7) * scale
		local lean = CFrame.Angles(
			rng:NextNumber(-0.5, 0.5),
			(i / shards) * math.pi * 2,
			rng:NextNumber(-0.5, 0.5)
		)
		local shard = Instance.new("Part")
		shard.Name = "Shard"
		shard.Anchored = true
		shard.CanCollide = false
		shard.CastShadow = false
		shard.Size = Vector3.new(width, length, width)
		shard.CFrame = cf
			* CFrame.new(
				rng:NextNumber(-0.6, 0.6) * scale,
				0.4 * scale,
				rng:NextNumber(-0.6, 0.6) * scale
			)
			* lean
			* CFrame.new(0, length / 2, 0)
		shard.Color = mineral.color
		shard.Material = Enum.Material.Neon
		shard.Transparency = 0.15
		shard.Parent = model
	end
	local light = Instance.new("PointLight")
	light.Color = mineral.color
	light.Brightness = if mineralId == "starcore" then 2.2 else 1.3
	light.Range = 12 * scale
	light.Parent = core

	model.PrimaryPart = core
	model.Parent = parent
	CollectionService:AddTag(core, X.DEPOSIT_TAG)
	return core
end

-- Caves -------------------------------------------------------------------------------

local function terrainParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	return params
end

-- Grows a crystal where a ray from `origin` in `direction` hits the cave wall.
local function crystalOnWall(
	parent: Instance,
	mineralId: MineralId,
	origin: Vector3,
	direction: Vector3,
	scale: number
)
	local hit = workspace:Raycast(origin, direction, terrainParams())
	if not hit then
		return
	end
	local up = hit.Normal
	local any = if math.abs(up.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis
	local right = any:Cross(up).Unit
	local back = right:Cross(up).Unit
	local cf = CFrame.fromMatrix(hit.Position, right, up, back)
	crystal(parent, mineralId, cf, scale)
end

local function beacon(parent: Instance, position: Vector3, number: number)
	local pole = Instance.new("Part")
	pole.Name = "CaveBeacon"
	pole.Anchored = true
	pole.Size = Vector3.new(0.6, 9, 0.6)
	pole.CFrame = CFrame.new(position + Vector3.new(0, 4.5, 0))
	pole.Color = Color3.fromRGB(62, 68, 82)
	pole.Material = Enum.Material.Metal
	pole.Parent = parent
	local lamp = Instance.new("Part")
	lamp.Name = "BeaconLamp"
	lamp.Anchored = true
	lamp.CanCollide = false
	lamp.Shape = Enum.PartType.Ball
	lamp.Size = Vector3.new(1.4, 1.4, 1.4)
	lamp.CFrame = CFrame.new(position + Vector3.new(0, 9.4, 0))
	lamp.Color = Color3.fromRGB(90, 230, 255)
	lamp.Material = Enum.Material.Neon
	lamp.Parent = parent
	local light = Instance.new("PointLight")
	light.Color = lamp.Color
	light.Range = 20
	light.Brightness = 2
	light.Parent = lamp

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(120, 30)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 3, 0)
	gui.MaxDistance = 260
	gui.LightInfluence = 0
	gui.Parent = lamp
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.Text = `CAVE {number}`
	label.TextColor3 = lamp.Color
	label.TextSize = 16
	label.TextStrokeTransparency = 0.4
	label.Parent = gui

	-- A slow blink.
	task.spawn(function()
		while lamp.Parent do
			lamp.Transparency = 0
			light.Enabled = true
			task.wait(1.2)
			lamp.Transparency = 0.7
			light.Enabled = false
			task.wait(0.8)
		end
	end)
end

local function surveyLamp(parent: Instance, origin: Vector3, radius: number)
	local hit = workspace:Raycast(origin, Vector3.new(0, -radius - 4, 0), terrainParams())
	if not hit then
		return
	end
	local lamp = Instance.new("Part")
	lamp.Name = "SurveyLamp"
	lamp.Anchored = true
	lamp.Size = Vector3.new(0.8, 1.2, 0.8)
	lamp.CFrame = CFrame.new(hit.Position + Vector3.new(0, 0.6, 0))
	lamp.Color = Color3.fromRGB(255, 200, 140)
	lamp.Material = Enum.Material.Neon
	lamp.Parent = parent
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 210, 160)
	light.Range = 22
	light.Brightness = 0.9
	light.Parent = lamp
end

local function digCave(parent: Instance, angleDegrees: number, number: number)
	local a = math.rad(angleDegrees)
	local dir = Vector3.new(math.cos(a), 0, math.sin(a))
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local half = Config.World.MAP_HALF_SIZE

	-- Walk out from the plain until the ground rises into the mountains.
	local r = half - 270
	local lowest = Spots.terrainHeight(dir.X * r, dir.Z * r) or 0
	local entranceR = half - 190
	while r < half - 150 do
		local h = Spots.terrainHeight(dir.X * r, dir.Z * r)
		if h then
			if h - lowest > 24 then
				entranceR = r - 14
				break
			end
			lowest = math.min(lowest, h)
		end
		r += 4
	end
	local entranceY = Spots.terrainHeight(dir.X * entranceR, dir.Z * entranceR) or 0

	local terrain = workspace.Terrain
	local R = X.TUNNEL_RADIUS
	local points: { Vector3 } = {}
	local step = 3
	for i = 0, X.CAVE_LENGTH, step do
		local wiggle = math.noise(i / 26, angleDegrees / 7, 3.3) * 14
		local center = dir * (entranceR + i)
			+ side * wiggle
			+ Vector3.new(0, entranceY + R * 0.55 - i * 0.11, 0)
		table.insert(points, center)
		terrain:FillBall(center, R, Enum.Material.Air)
	end
	local last = points[#points]
	local chamberCenter = last
		+ dir * (X.CHAMBER_RADIUS * 0.7)
		+ Vector3.new(0, X.CHAMBER_RADIUS * 0.35, 0)
	terrain:FillBall(chamberCenter, X.CHAMBER_RADIUS, Enum.Material.Air)
	-- A flatter floor in the chamber.
	terrain:FillBlock(
		CFrame.new(chamberCenter - Vector3.new(0, X.CHAMBER_RADIUS * 0.8, 0)),
		Vector3.new(X.CHAMBER_RADIUS * 1.6, 4, X.CHAMBER_RADIUS * 1.6),
		Enum.Material.Basalt
	)

	local cave = Instance.new("Folder")
	cave.Name = `Cave{number}`
	cave.Parent = parent

	local mouth = points[1]
	beacon(cave, Vector3.new(mouth.X, entranceY, mouth.Z) - dir * 12 + side * 8, number)

	for i, center in points do
		if i % 7 == 4 then
			surveyLamp(cave, center, R)
		end
		if i % 9 == 6 then
			local toSide = if i % 2 == 0 then side else -side
			crystalOnWall(
				cave,
				"lumen",
				center,
				(toSide * 1.2 - Vector3.yAxis * 0.4).Unit * (R + 6),
				0.9
			)
		end
	end
	surveyLamp(cave, chamberCenter, X.CHAMBER_RADIUS)
	-- The chamber: Starcore on the floor and Lumen around the walls.
	for k = 1, 2 do
		local turn = (k / 2) * math.pi * 2 + rng:NextNumber(-0.5, 0.5)
		local outward = Vector3.new(math.cos(turn), -1.1, math.sin(turn)).Unit
		crystalOnWall(cave, "starcore", chamberCenter, outward * (X.CHAMBER_RADIUS + 8), 1.2)
	end
	for k = 1, 3 do
		local turn = (k / 3) * math.pi * 2 + 0.6
		local outward = Vector3.new(math.cos(turn), -0.2, math.sin(turn)).Unit
		crystalOnWall(cave, "lumen", chamberCenter, outward * (X.CHAMBER_RADIUS + 8), 1)
	end
end

local function scatterSurface(parent: Instance)
	local placed = 0
	local tries = 0
	local flat = Config.World.FLAT_RADIUS
	while placed < X.SURFACE_DEPOSITS and tries < X.SURFACE_DEPOSITS * 8 do
		tries += 1
		local angle = rng:NextNumber(0, math.pi * 2)
		local distance = rng:NextNumber(120, flat + 200)
		local x, z = math.cos(angle) * distance, math.sin(angle) * distance
		local hit =
			workspace:Raycast(Vector3.new(x, 300, z), Vector3.new(0, -400, 0), terrainParams())
		if hit and hit.Normal.Y > 0.8 then
			crystal(
				parent,
				"violetite",
				CFrame.new(hit.Position) * CFrame.Angles(0, rng:NextNumber(0, 6), 0),
				0.8
			)
			placed += 1
		end
	end
end

-- The analyser in the rover bay ------------------------------------------------------------

local function onAnalyse(player: Player, analyser: BasePart)
	if not Spots.isNear(player, analyser.Position, USE_RANGE + 5) then
		return
	end
	local list = carried[player]
	if not list or #list == 0 then
		Net.alert(
			player,
			"info",
			"No samples",
			"Mine crystals in the caves and on the plain, then bring them here."
		)
		return
	end
	local xp, credits = 0, 0
	for _, id in list do
		local mineral = Minerals.get(id)
		if mineral then
			xp += mineral.xp
			credits += mineral.credits
		end
	end
	local count = #list
	carried[player] = {}
	publishSamples(player)
	Net.reward(player, xp, credits, `Analysed {count} sample{if count == 1 then "" else "s"}`)
end

local function setupAnalyser(instance: Instance)
	if not instance:IsA("BasePart") or instance:FindFirstChild("AnalysePrompt") then
		return
	end
	local analyser = instance
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "AnalysePrompt"
	prompt.ActionText = "Hand in samples"
	prompt.ObjectText = "Sample analyser"
	prompt.HoldDuration = 1
	prompt.MaxActivationDistance = USE_RANGE
	prompt.RequiresLineOfSight = false
	prompt.Parent = analyser
	prompt.Triggered:Connect(function(player: Player)
		onAnalyse(player, analyser)
	end)
end

local function buildAnalyser()
	local base = workspace:FindFirstChild("PlanetBase")
	local bay = base and base:FindFirstChild("RoverBay")
	local pad = bay and bay:FindFirstChild("Pad")
	if not bay or not pad or not pad:IsA("BasePart") then
		return
	end
	local floorY = pad.Position.Y + pad.Size.Y / 2
	local at = Vector3.new(pad.Position.X + 13, floorY, pad.Position.Z - 12)
	local cf = CFrame.lookAt(at, at + Vector3.new(0, 0, 1))

	local model = Instance.new("Model")
	model.Name = "SampleAnalyser"
	local body = Instance.new("Part")
	body.Name = "Analyser"
	body.Anchored = true
	body.Size = Vector3.new(4, 3.4, 2.6)
	body.CFrame = cf * CFrame.new(0, 1.7, 0)
	body.Color = Color3.fromRGB(236, 238, 242)
	body.Material = Enum.Material.SmoothPlastic
	body.Parent = model
	local window = Instance.new("Part")
	window.Name = "Window"
	window.Anchored = true
	window.CanCollide = false
	window.Size = Vector3.new(2.6, 1.2, 0.1)
	window.CFrame = cf * CFrame.new(0, 2.3, -1.32)
	window.Color = Color3.fromRGB(90, 230, 255)
	window.Material = Enum.Material.Neon
	window.Parent = model
	local sign = Instance.new("SurfaceGui")
	sign.Face = Enum.NormalId.Front
	sign.LightInfluence = 0
	sign.Parent = window
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.Text = "SAMPLES"
	label.TextColor3 = Color3.fromRGB(10, 30, 40)
	label.TextScaled = true
	label.Parent = sign
	model.Parent = bay
	CollectionService:AddTag(body, X.ANALYSER_TAG)
end

-- Lifecycle ---------------------------------------------------------------------------------

function ExplorationSystem.init()
	CollectionService:GetInstanceAddedSignal(X.DEPOSIT_TAG):Connect(addDeposit)
	CollectionService:GetInstanceRemovedSignal(X.DEPOSIT_TAG):Connect(removeDeposit)
	CollectionService:GetInstanceAddedSignal(X.ANALYSER_TAG):Connect(setupAnalyser)
end

function ExplorationSystem.start()
	Players.PlayerAdded:Connect(publishSamples)
	Players.PlayerRemoving:Connect(function(player: Player)
		carried[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		publishSamples(player)
	end
	for _, tagged in CollectionService:GetTagged(X.DEPOSIT_TAG) do
		addDeposit(tagged)
	end
	for _, tagged in CollectionService:GetTagged(X.ANALYSER_TAG) do
		setupAnalyser(tagged)
	end
	if not X.ENABLED then
		return
	end

	buildAnalyser()

	-- Caves and the plain's deposits need the planet's terrain.
	local waited = 0
	while not workspace:GetAttribute(MissionConfig.TERRAIN_READY_ATTRIBUTE) do
		waited += task.wait(1)
		if waited > 90 then
			Log.info("ExplorationSystem", "No planet terrain, so no caves")
			return
		end
	end
	local started = os.clock()
	local parent = worldFolder()
	for i, angle in X.CAVE_ANGLES do
		local ok, err = pcall(digCave, parent, angle, i)
		if not ok then
			Log.warn("ExplorationSystem", `Cave {i} failed: {err}`)
		end
		task.wait()
	end
	scatterSurface(parent)
	Log.info(
		"ExplorationSystem",
		`Caves and deposits ready in {string.format("%.1f", os.clock() - started)} s`
	)
end

return ExplorationSystem
