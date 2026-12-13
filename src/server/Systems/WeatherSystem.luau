--!strict
-- Planet weather. Every few minutes, after a warning, one of these hits:
--
-- * Dust storm: thick violet dust cuts visibility outside and suits use air
--   faster (OxygenSystem drain multiplier). When it clears, the storm has
--   damaged a work site, which becomes an EVA job.
-- * Meteor shower: rocks fall around anyone outside. A red ring on the ground
--   shows where each one lands; get clear or get hurt. Some impacts leave a
--   meteorite fragment worth collecting. Domes and rover cabins protect you.
--
-- The client draws the dust and the falling meteors (WeatherController);
-- the server decides where they land and who gets hurt.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local MissionConfig = require(Shared:WaitForChild("MissionConfig"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log")) :: any

local Missions = script.Parent.Parent:WaitForChild("Missions")
local Net = require(Missions:WaitForChild("Net"))
local Spots = require(Missions:WaitForChild("Spots"))

type Kind = "storm" | "shower"

local W = MissionConfig.Weather

local WeatherSystem = {}

local rng = Random.new()
local current: Kind? = nil

local function now(): number
	return workspace:GetServerTimeNow()
end

local function system(name: string): any
	local module = script.Parent:FindFirstChild(name)
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require, module)
		if ok then
			return result
		end
	end
	return nil
end

local function publish(phase: string, kind: Kind?, endsAt: number?)
	Net.setState(MissionConfig.WEATHER_ATTRIBUTE, {
		phase = phase,
		kind = kind,
		endsAt = endsAt,
	})
end

-- Dust storm -------------------------------------------------------------------

local function tweenAtmosphere(atmosphere: Atmosphere, goal: { [string]: any }, seconds: number)
	TweenService:Create(atmosphere, TweenInfo.new(seconds, Enum.EasingStyle.Sine), goal):Play()
end

local function runStorm()
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	local saved = if atmosphere
		then {
			Density = atmosphere.Density,
			Haze = atmosphere.Haze,
			Color = atmosphere.Color,
			Decay = atmosphere.Decay,
			Glare = atmosphere.Glare,
		}
		else nil

	if atmosphere then
		tweenAtmosphere(atmosphere, {
			Density = 0.62,
			Haze = 3,
			Color = Color3.fromRGB(122, 86, 132),
			Decay = Color3.fromRGB(70, 44, 82),
		}, 8)
	end
	local oxygen: any = system("OxygenSystem")
	if oxygen then
		oxygen.setDrainMultiplier(W.STORM_OXYGEN_DRAIN_MULTIPLIER)
	end

	task.wait(W.STORM_SECONDS)

	if oxygen then
		oxygen.setDrainMultiplier(1)
	end
	if atmosphere and saved then
		tweenAtmosphere(atmosphere, saved :: any, 10)
	end
	Net.alertAll("info", "The dust storm is over", "Check the work sites for damage.")
	local eva = system("EvaMissionSystem")
	if eva and eva.spawnJob then
		task.delay(6, eva.spawnJob, "storm")
	end
end

-- Meteor shower --------------------------------------------------------------------

local function insideAir(position: Vector3): boolean
	for _, room in Spots.rooms() do
		local zone = room.zone
		local localPoint = zone.CFrame:PointToObjectSpace(position)
		if room.kind == "dome" then
			if
				localPoint.Y * localPoint.Y + localPoint.Z * localPoint.Z
				< (room.radius + 6) ^ 2
			then
				return true
			end
		elseif
			math.abs(localPoint.X) < zone.Size.X / 2 + 4
			and math.abs(localPoint.Z) < zone.Size.Z / 2
		then
			return true
		end
	end
	return false
end

local function spawnFragment(position: Vector3)
	local fragment = Instance.new("Part")
	fragment.Name = "MeteoriteFragment"
	fragment.Anchored = true
	fragment.Shape = Enum.PartType.Ball
	fragment.Size = Vector3.new(1.8, 1.6, 1.8)
	fragment.CFrame = CFrame.new(position + Vector3.new(0, 0.6, 0))
		* CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0)
	fragment.Color = Color3.fromRGB(70, 46, 40)
	fragment.Material = Enum.Material.CrackedLava
	fragment:SetAttribute("Mineral", "meteorite")
	fragment:SetAttribute("Lifetime", W.FRAGMENT_LIFETIME)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 120, 60)
	light.Brightness = 1.2
	light.Range = 10
	light.Parent = fragment
	fragment.Parent = workspace
	-- MineralSystem gives it a "Collect" prompt and removes it in time.
	CollectionService:AddTag(fragment, MissionConfig.Exploration.DEPOSIT_TAG)
end

local function impact(position: Vector3)
	for _, player in Players:GetPlayers() do
		local root, humanoid = Spots.aliveRoot(player)
		if root and humanoid and Spots.isOutside(player) then
			local distance = (root.Position - position).Magnitude
			if distance < W.METEOR_RADIUS then
				local falloff = 1 - distance / W.METEOR_RADIUS * 0.6
				humanoid:TakeDamage(W.METEOR_DAMAGE * falloff)
			end
		end
	end
	if rng:NextNumber() < W.FRAGMENT_CHANCE then
		spawnFragment(position)
	end
end

local function dropMeteor(near: Vector3)
	local spot = Spots.groundSpot(near, 4, W.METEOR_SPREAD)
	if not spot or insideAir(spot) then
		return
	end
	local impactAt = now() + W.METEOR_WARNING
	Net.meteorRemote:FireAllClients({
		x = spot.X,
		y = spot.Y,
		z = spot.Z,
		impactAt = impactAt,
		fall = W.METEOR_FALL,
		radius = W.METEOR_RADIUS,
	})
	task.delay(W.METEOR_WARNING, impact, spot)
end

local function runShower()
	local endsAt = os.clock() + W.SHOWER_SECONDS
	local rovingCenters: { Vector3 } = {}
	for _, site in Config.World.SITES do
		table.insert(rovingCenters, Vector3.new(site.X, 0, site.Y))
	end
	while os.clock() < endsAt do
		for _, player in Players:GetPlayers() do
			local root = Spots.aliveRoot(player)
			if root and Spots.isOutside(player) then
				dropMeteor(root.Position)
			end
		end
		-- And a few on the work sites, for the show.
		if #rovingCenters > 0 and rng:NextNumber() < 0.5 then
			dropMeteor(rovingCenters[rng:NextInteger(1, #rovingCenters)])
		end
		task.wait(rng:NextNumber(W.METEOR_EVERY_MIN, W.METEOR_EVERY_MAX))
	end
	Net.alertAll(
		"info",
		"The meteor shower has passed",
		"Look for glowing fragments near the craters."
	)
end

-- Running weather -------------------------------------------------------------------

local WARNINGS: { [Kind]: { string } } = {
	storm = {
		"Dust storm approaching",
		"Visibility will drop and suits will use air faster. Head for shelter or a rover.",
	},
	shower = {
		"Meteor shower incoming",
		"Rocks will fall near anyone outside. Watch for red rings on the ground.",
	},
}

function WeatherSystem.trigger(kind: Kind?): boolean
	if current then
		return false
	end
	local pick: Kind = kind or (if rng:NextNumber() < 0.5 then "storm" else "shower")
	current = pick
	task.spawn(function()
		local warning = WARNINGS[pick]
		Net.alertAll("warning", warning[1], warning[2])
		publish("warning", pick, now() + W.WARNING_SECONDS)
		task.wait(W.WARNING_SECONDS)
		local length = if pick == "storm" then W.STORM_SECONDS else W.SHOWER_SECONDS
		publish("active", pick, now() + length)
		Log.info("WeatherSystem", `{pick} started`)
		local run: () -> () = if pick == "storm" then runStorm else runShower
		local ok, err = pcall(run)
		if not ok then
			Log.warn("WeatherSystem", `{pick} failed: {err}`)
		end
		publish("clear", nil, nil)
		current = nil
	end)
	return true
end

function WeatherSystem.init() end

function WeatherSystem.start()
	publish("clear", nil, nil)
	if not W.ENABLED then
		return
	end
	while true do
		task.wait(rng:NextNumber(W.MIN_GAP, W.MAX_GAP))
		if #Players:GetPlayers() > 0 then
			WeatherSystem.trigger(nil)
		end
		while current do
			task.wait(2)
		end
	end
end

return WeatherSystem
