--!strict
-- Base emergencies the whole crew solves together. Every few minutes one of
-- these breaks out somewhere in the base:
--
-- * Fire in a dome: flames that spread and burn anyone standing in them.
--   Hold E on each fire to put it out.
-- * Air leak in a corridor: the corridor loses its air (helmets go on and
--   tanks drain) until every crack is patched.
-- * Power cut: the base's lights go out until the breaker panels are reset.
--
-- Everyone gets an alarm banner, and the HUD lists what is left and the time
-- remaining (ReplicatedStorage.MissionState, attribute "Emergency"). Every
-- player who fixes something gets XP and credits, and a bonus when the
-- emergency is solved in time.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local MissionConfig = require(Shared:WaitForChild("MissionConfig"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log")) :: any

local Missions = script.Parent.Parent:WaitForChild("Missions")
local Net = require(Missions:WaitForChild("Net"))
local Objective = require(Missions:WaitForChild("Objective"))
local Spots = require(Missions:WaitForChild("Spots"))

type Objective = Objective.Objective
type Room = Spots.Room
type Kind = "fire" | "leak" | "power"

type Active = {
	kind: Kind,
	title: string,
	where: string,
	deadline: number,
	total: number,
	fixed: number,
	objectives: { Objective },
	helpers: { [Player]: true },
	finished: boolean,
	cleanup: () -> (),
	-- Fire only: the dome the fire is in.
	room: Room?,
}

local E = MissionConfig.Emergencies

local EmergencySystem = {}

local rng = Random.new()
local active: Active? = nil

local function now(): number
	return workspace:GetServerTimeNow()
end

local function publish()
	local a = active
	if not a or a.finished then
		Net.setState(MissionConfig.EMERGENCY_ATTRIBUTE, { active = false })
		return
	end
	local left = 0
	for _, objective in a.objectives do
		if not objective.done then
			left += 1
		end
	end
	Net.setState(MissionConfig.EMERGENCY_ATTRIBUTE, {
		active = true,
		kind = a.kind,
		title = a.title,
		where = a.where,
		deadline = a.deadline,
		left = left,
		fixed = a.fixed,
	})
end

local function remaining(a: Active): number
	local left = 0
	for _, objective in a.objectives do
		if not objective.done then
			left += 1
		end
	end
	return left
end

local function finish(a: Active, solved: boolean)
	if a.finished then
		return
	end
	a.finished = true
	for _, objective in a.objectives do
		if not objective.done then
			objective:destroy()
		end
	end
	local ok, err = pcall(a.cleanup)
	if not ok then
		Log.warn("EmergencySystem", `cleanup failed: {err}`)
	end
	if solved then
		Net.alertAll("success", `{a.title}: solved`, "Great teamwork. The base is safe again.")
		for helper in a.helpers do
			Net.reward(helper, E.SOLVED_XP, E.SOLVED_CREDITS, `Solved: {a.title}`)
		end
	else
		local text = if a.kind == "fire"
			then "The automatic sprinklers put it out. Nobody gets the bonus this time."
			elseif a.kind == "leak" then "The base computer sealed the corridor on its own."
			else "The backup generator brought the lights back."
		Net.alertAll("warning", `{a.title}: time ran out`, text)
	end
	if active == a then
		active = nil
	end
	publish()
end

local function onFixed(a: Active, player: Player, what: string)
	if a.finished then
		return
	end
	a.fixed += 1
	a.helpers[player] = true
	Net.reward(player, E.SPOT_XP, E.SPOT_CREDITS, what)
	if remaining(a) == 0 then
		finish(a, true)
	else
		publish()
	end
end

-- Fire -----------------------------------------------------------------------

local function addFire(a: Active, room: Room, used: { Vector3 }): boolean
	local spot = Spots.floorSpot(room, used, 6)
	if not spot then
		return false
	end
	table.insert(used, spot)
	local objective: Objective
	objective = Objective.create({
		parent = room.zone.Parent or workspace,
		kind = "fire",
		cframe = CFrame.new(spot),
		action = "Put out fire",
		objectText = "Fire",
		hold = E.EXTINGUISH_HOLD,
		marker = "FIRE",
		color = Color3.fromRGB(255, 120, 50),
		onDone = function(player: Player)
			onFixed(a, player, "Put out a fire")
		end,
	})
	table.insert(a.objectives, objective)
	return true
end

local function startFire(): Active?
	local domes = Spots.roomsOfKind("dome")
	if #domes == 0 then
		return nil
	end
	local room = domes[rng:NextInteger(1, #domes)]
	local a: Active = {
		kind = "fire",
		title = "Fire",
		where = room.name,
		deadline = now() + E.FIRE_TIME_LIMIT,
		total = 0,
		fixed = 0,
		objectives = {},
		helpers = {},
		finished = false,
		cleanup = function() end,
		room = room,
	}
	local used: { Vector3 } = {}
	for _ = 1, E.FIRE_START_SPOTS do
		addFire(a, room, used)
	end
	if #a.objectives == 0 then
		return nil
	end

	-- The fire spreads, and burns anyone standing in it.
	task.spawn(function()
		local lastSpread = now()
		while not a.finished do
			local dt = task.wait(0.5)
			if now() - lastSpread >= E.FIRE_SPREAD_SECONDS and remaining(a) < E.FIRE_MAX_SPOTS then
				lastSpread = now()
				if addFire(a, room, used) then
					Net.alertAll(
						"danger",
						"The fire is spreading",
						`More flames in the {room.name}.`
					)
					publish()
				end
			end
			for _, player in Players:GetPlayers() do
				local root, humanoid = Spots.aliveRoot(player)
				if root and humanoid then
					for _, objective in a.objectives do
						if
							not objective.done
							and (objective.core.Position - root.Position).Magnitude
								< E.FIRE_DAMAGE_RANGE
						then
							humanoid:TakeDamage(E.FIRE_DAMAGE_PER_SECOND * dt)
							break
						end
					end
				end
			end
		end
	end)
	return a
end

-- Air leak --------------------------------------------------------------------

local function startLeak(): Active?
	local corridors = Spots.roomsOfKind("corridor")
	if #corridors == 0 then
		return nil
	end
	local room = corridors[rng:NextInteger(1, #corridors)]
	local zone = room.zone
	local tag = Config.Oxygen.PRESSURISED_TAG
	local a: Active = {
		kind = "leak",
		title = "Air leak",
		where = room.name,
		deadline = now() + E.LEAK_TIME_LIMIT,
		total = 0,
		fixed = 0,
		objectives = {},
		helpers = {},
		finished = false,
		cleanup = function()
			if zone.Parent then
				CollectionService:AddTag(zone, tag)
			end
		end,
	}

	-- Cracks on the corridor's side walls, spread along its length.
	local half = zone.Size.Z / 2 - 8
	for i = 1, E.LEAK_SPOTS do
		local along = -half + (i - 0.5) / E.LEAK_SPOTS * half * 2 + rng:NextNumber(-3, 3)
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		-- Just inside the wall, about head height, facing into the corridor.
		local wallCf = zone.CFrame
			* CFrame.new(side * (room.radius - 0.7), -zone.Size.Y / 2 + 4.2, along)
			* CFrame.Angles(0, if side > 0 then math.rad(90) else math.rad(-90), 0)
		local objective = Objective.create({
			parent = zone.Parent or workspace,
			kind = "leak",
			cframe = wallCf,
			action = "Patch hull",
			objectText = "Hull crack",
			hold = E.PATCH_HOLD,
			marker = "AIR LEAK",
			color = Color3.fromRGB(140, 210, 255),
			onDone = function(player: Player)
				onFixed(a, player, "Patched a hull crack")
			end,
		})
		table.insert(a.objectives, objective)
	end

	-- No air in the corridor until it's fixed.
	CollectionService:RemoveTag(zone, tag)
	return a
end

-- Power cut ---------------------------------------------------------------------

local function startPowerCut(): Active?
	local base = workspace:FindFirstChild("PlanetBase")
	local domes = Spots.roomsOfKind("dome")
	if not base or #domes == 0 then
		return nil
	end

	-- Switch off every light and neon strip in the base, remembering them.
	local lights: { Light } = {}
	local neons: { BasePart } = {}
	for _, descendant in base:GetDescendants() do
		if descendant:IsA("Light") and descendant.Enabled then
			descendant.Enabled = false
			table.insert(lights, descendant)
		elseif descendant:IsA("BasePart") and descendant.Material == Enum.Material.Neon then
			descendant.Material = Enum.Material.SmoothPlastic
			table.insert(neons, descendant)
		end
	end
	-- Dim red emergency lamps in each dome.
	local emergencyLamps = Instance.new("Folder")
	emergencyLamps.Name = "EmergencyLighting"
	emergencyLamps.Parent = base
	for _, room in domes do
		local lamp = Instance.new("Part")
		lamp.Name = "EmergencyLamp"
		lamp.Anchored = true
		lamp.CanCollide = false
		lamp.CanQuery = false
		lamp.CanTouch = false
		lamp.Transparency = 1
		lamp.Size = Vector3.new(1, 1, 1)
		lamp.Position = Vector3.new(room.center.X, room.floorY + 12, room.center.Z)
		lamp.Parent = emergencyLamps
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 40, 30)
		light.Brightness = 1.2
		light.Range = room.radius * 1.3
		light.Parent = lamp
	end

	local a: Active = {
		kind = "power",
		title = "Power cut",
		where = "the whole base",
		deadline = now() + E.POWER_TIME_LIMIT,
		total = 0,
		fixed = 0,
		objectives = {},
		helpers = {},
		finished = false,
		cleanup = function()
			for _, light in lights do
				if light.Parent then
					light.Enabled = true
				end
			end
			for _, neon in neons do
				if neon.Parent then
					neon.Material = Enum.Material.Neon
				end
			end
			emergencyLamps:Destroy()
		end,
	}

	-- Breaker panels in different domes.
	local order = table.clone(domes)
	for i = #order, 2, -1 do
		local j = rng:NextInteger(1, i)
		order[i], order[j] = order[j], order[i]
	end
	for i = 1, math.min(E.BREAKERS, #order) do
		local room = order[i]
		local spot = Spots.floorSpot(room, nil)
		if spot then
			local facing = Vector3.new(room.center.X, spot.Y, room.center.Z)
			local cf = if (facing - spot).Magnitude > 0.5
				then CFrame.lookAt(spot, facing)
				else CFrame.new(spot)
			local objective = Objective.create({
				parent = room.zone.Parent or workspace,
				kind = "breaker",
				cframe = cf,
				action = "Reset breaker",
				objectText = `Breaker panel ({room.name})`,
				hold = E.BREAKER_HOLD,
				marker = "BREAKER",
				color = Color3.fromRGB(255, 210, 60),
				onDone = function(player: Player)
					onFixed(a, player, "Reset a breaker")
				end,
			})
			table.insert(a.objectives, objective)
		end
	end
	if #a.objectives == 0 then
		a.cleanup()
		return nil
	end
	return a
end

-- Running emergencies ---------------------------------------------------------------

local STARTERS: { [Kind]: () -> Active? } = {
	fire = startFire,
	leak = startLeak,
	power = startPowerCut,
}

local INTRO: { [Kind]: string } = {
	fire = "Fire in the %s! Find the flames and put them out.",
	leak = "Air leak in the %s! Patch the cracks before the air runs out.",
	power = "Power cut in %s! Reset the breaker panels.",
}

-- Starts an emergency now. kind = nil picks one at random. Returns false if
-- one is already running or the base has no rooms for it.
function EmergencySystem.trigger(kind: Kind?): boolean
	if active then
		return false
	end
	local kinds: { Kind } = { "fire", "leak", "power" }
	local pick: Kind = kind or kinds[rng:NextInteger(1, #kinds)]
	local a = STARTERS[pick]()
	if not a then
		return false
	end
	a.total = #a.objectives
	active = a
	Net.alertAll("danger", `EMERGENCY: {a.title}`, string.format(INTRO[pick], a.where))
	publish()
	Log.info("EmergencySystem", `{a.title} in {a.where}`)
	return true
end

function EmergencySystem.isActive(): boolean
	return active ~= nil
end

local function anyoneSpawned(): boolean
	for _, player in Players:GetPlayers() do
		if Spots.aliveRoot(player) then
			return true
		end
	end
	return false
end

function EmergencySystem.init() end

function EmergencySystem.start()
	publish()
	if not MissionConfig.Emergencies.ENABLED then
		return
	end
	local nextAt = os.clock() + E.FIRST_SECONDS
	while true do
		task.wait(1)
		local a = active
		if a then
			if now() >= a.deadline then
				finish(a, false)
				nextAt = os.clock() + rng:NextNumber(E.MIN_GAP, E.MAX_GAP)
			end
		elseif os.clock() >= nextAt then
			if anyoneSpawned() and EmergencySystem.trigger(nil) then
				nextAt = math.huge
			else
				nextAt = os.clock() + 20
			end
		end
		if not active and nextAt == math.huge then
			nextAt = os.clock() + rng:NextNumber(E.MIN_GAP, E.MAX_GAP)
		end
	end
end

return EmergencySystem
