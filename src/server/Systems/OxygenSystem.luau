--!strict
-- Life support: every player has an oxygen tank that the server owns.
--
-- * Outside a pressurised area, oxygen drains. Inside one, it refills.
-- * A part tagged "Pressurised" (see Config.Oxygen) marks a safe area: the
--   part's box is the area, so make it invisible and non-colliding.
-- * A part tagged "OxygenStation" gets a "Refill oxygen" prompt that tops
--   the tank up anywhere, for example outside during a spacewalk.
-- * When the tank is empty the character slowly takes damage.
--
-- The numbers are published as player attributes (Oxygen, MaxOxygen,
-- InPressurisedArea) so the client HUD can read them. The client never sends
-- oxygen to the server, so it cannot cheat its own air supply.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log")) :: any
local OxygenMath = require(Shared:WaitForChild("OxygenMath")) :: any

local OxygenConfig = Config.Oxygen
local PROMPT_NAME = "OxygenRefillPrompt"
-- Only replicate a new value when it moved at least this much, to keep
-- network traffic low.
local ATTRIBUTE_STEP = 0.1

type TankState = {
	oxygen: number,
	maxOxygen: number,
}

local OxygenSystem = {}

local tanks: { [Player]: TankState } = {}
local pressurisedZones: { [BasePart]: true } = {}
local stationConnections: { [Instance]: RBXScriptConnection } = {}
local rates = {
	drainPerSecond = OxygenConfig.DRAIN_PER_SECOND,
	refillPerSecond = OxygenConfig.REFILL_PER_SECOND,
}

local function getAliveRoot(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	if not character then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil
	end
	return root :: BasePart, humanoid
end

local function isInPressurisedArea(position: Vector3): boolean
	for zone in pressurisedZones do
		if
			zone:IsDescendantOf(workspace)
			and OxygenMath.isPointInPart(
				position,
				zone.CFrame,
				zone.Size,
				zone:IsA("Part") and zone.Shape == Enum.PartType.Cylinder
			)
		then
			return true
		end
	end
	return false
end

local function publish(player: Player, tank: TankState, force: boolean?)
	local shown = player:GetAttribute("Oxygen")
	local rounded = math.floor(tank.oxygen * 10 + 0.5) / 10
	local atLimit = tank.oxygen == 0 or tank.oxygen == tank.maxOxygen
	if
		force
		or typeof(shown) ~= "number"
		or math.abs(shown - rounded) >= ATTRIBUTE_STEP
		or (atLimit and shown ~= rounded)
	then
		player:SetAttribute("Oxygen", rounded)
	end
	if player:GetAttribute("MaxOxygen") ~= tank.maxOxygen then
		player:SetAttribute("MaxOxygen", tank.maxOxygen)
	end
end

local function updatePlayer(player: Player, tank: TankState, dt: number)
	local root, humanoid = getAliveRoot(player)
	if not root or not humanoid then
		return
	end

	local pressurised = isInPressurisedArea(root.Position)
	if player:GetAttribute("InPressurisedArea") ~= pressurised then
		player:SetAttribute("InPressurisedArea", pressurised)
	end

	tank.oxygen = OxygenMath.step(tank.oxygen, tank.maxOxygen, pressurised, dt, rates)
	publish(player, tank)

	if tank.oxygen <= 0 and not pressurised then
		humanoid:TakeDamage(OxygenConfig.SUFFOCATION_DAMAGE_PER_SECOND * dt)
	end
end

-- Public API for other systems (missions, upgrades). ----------------------

function OxygenSystem.getOxygen(player: Player): number?
	local tank = tanks[player]
	return if tank then tank.oxygen else nil
end

function OxygenSystem.getMaxOxygen(player: Player): number?
	local tank = tanks[player]
	return if tank then tank.maxOxygen else nil
end

-- For the future "bigger tank" upgrade.
function OxygenSystem.setMaxOxygen(player: Player, maxOxygen: number)
	local tank = tanks[player]
	if not tank or maxOxygen ~= maxOxygen or maxOxygen <= 0 then
		return
	end
	tank.maxOxygen = maxOxygen
	tank.oxygen = math.min(tank.oxygen, maxOxygen)
	publish(player, tank, true)
end

-- Weather (dust storms) makes suits use air faster outside. 1 is normal.
function OxygenSystem.setDrainMultiplier(multiplier: number)
	if multiplier ~= multiplier or multiplier < 0 then
		return
	end
	rates.drainPerSecond = OxygenConfig.DRAIN_PER_SECOND * multiplier
end

function OxygenSystem.refill(player: Player)
	local tank = tanks[player]
	if not tank then
		return
	end
	tank.oxygen = tank.maxOxygen
	publish(player, tank, true)
end

-- Players ------------------------------------------------------------------

local function onPlayerAdded(player: Player)
	if tanks[player] then
		return
	end
	local tank: TankState =
		{ oxygen = OxygenConfig.DEFAULT_MAX, maxOxygen = OxygenConfig.DEFAULT_MAX }
	tanks[player] = tank
	publish(player, tank, true)
	player:SetAttribute("InPressurisedArea", false)

	-- A fresh character gets a full tank.
	player.CharacterAdded:Connect(function()
		OxygenSystem.refill(player)
	end)
end

local function onPlayerRemoving(player: Player)
	tanks[player] = nil
end

-- Tagged parts -------------------------------------------------------------

local function addZone(instance: Instance)
	if instance:IsA("BasePart") then
		pressurisedZones[instance] = true
	else
		Log.warn("OxygenSystem", `{instance:GetFullName()} is tagged Pressurised but is not a part`)
	end
end

local function removeZone(instance: Instance)
	if instance:IsA("BasePart") then
		pressurisedZones[instance] = nil
	end
end

local function addStation(instance: Instance)
	if not instance:IsA("BasePart") then
		Log.warn(
			"OxygenSystem",
			`{instance:GetFullName()} is tagged OxygenStation but is not a part`
		)
		return
	end
	local station = instance
	if stationConnections[station] then
		return
	end
	local prompt = station:FindFirstChild(PROMPT_NAME)
	if not prompt or not prompt:IsA("ProximityPrompt") then
		local newPrompt = Instance.new("ProximityPrompt")
		newPrompt.Name = PROMPT_NAME
		newPrompt.ActionText = "Refill oxygen"
		newPrompt.ObjectText = "Oxygen station"
		newPrompt.HoldDuration = 1
		newPrompt.MaxActivationDistance = OxygenConfig.REFILL_STATION_RANGE
		newPrompt.RequiresLineOfSight = false
		newPrompt.Parent = station
		prompt = newPrompt
	end

	stationConnections[station] = (prompt :: ProximityPrompt).Triggered:Connect(
		function(player: Player)
			-- Don't trust the trigger alone: check the player is really close.
			local root = getAliveRoot(player)
			if not root then
				return
			end
			local distance = (root.Position - station.Position).Magnitude
			if distance > OxygenConfig.REFILL_STATION_RANGE + 4 then
				return
			end
			OxygenSystem.refill(player)
		end
	)
end

local function removeStation(instance: Instance)
	local connection = stationConnections[instance]
	if connection then
		connection:Disconnect()
		stationConnections[instance] = nil
	end
end

-- Lifecycle ----------------------------------------------------------------

function OxygenSystem.init()
	CollectionService:GetInstanceAddedSignal(OxygenConfig.PRESSURISED_TAG):Connect(addZone)
	CollectionService:GetInstanceRemovedSignal(OxygenConfig.PRESSURISED_TAG):Connect(removeZone)
	CollectionService:GetInstanceAddedSignal(OxygenConfig.REFILL_STATION_TAG):Connect(addStation)
	CollectionService:GetInstanceRemovedSignal(OxygenConfig.REFILL_STATION_TAG)
		:Connect(removeStation)
end

function OxygenSystem.start()
	for _, zone in CollectionService:GetTagged(OxygenConfig.PRESSURISED_TAG) do
		addZone(zone)
	end
	for _, station in CollectionService:GetTagged(OxygenConfig.REFILL_STATION_TAG) do
		addStation(station)
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	while true do
		local dt = task.wait(OxygenConfig.TICK_SECONDS)
		for player, tank in tanks do
			updatePlayer(player, tank, dt)
		end
	end
end

return OxygenSystem
