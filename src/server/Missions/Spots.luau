--!strict
-- Finding places in the world: the ground under a point, free floor inside
-- the base's rooms, and the rooms themselves.
--
-- The rooms are found from the base's air zones (parts tagged "Pressurised"
-- inside workspace.PlanetBase): round zones are domes and box zones are
-- corridors. So the mission systems follow the base if its layout changes.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any

export type Room = {
	name: string,
	zone: BasePart,
	kind: "dome" | "corridor",
	center: Vector3,
	-- Domes: radius. Corridors: half the width.
	radius: number,
	floorY: number,
}

local Spots = {}

local rng = Random.new()

local function friendlyName(model: Instance?): string
	if not model then
		return "the base"
	end
	local name = model.Name
	if name:sub(1, 9) == "Corridor_" then
		return `{name:sub(10)} corridor`
	end
	return name
end

-- Every room of the base with air.
function Spots.rooms(): { Room }
	local base = workspace:FindFirstChild("PlanetBase")
	local rooms: { Room } = {}
	if not base then
		return rooms
	end
	for _, tagged in CollectionService:GetTagged(Config.Oxygen.PRESSURISED_TAG) do
		if not tagged:IsA("Part") or not tagged:IsDescendantOf(base) then
			continue
		end
		local zone = tagged :: Part
		if zone.Shape == Enum.PartType.Cylinder then
			-- Cylinders stand on end: X is the height, Y and Z the diameter.
			table.insert(rooms, {
				name = friendlyName(zone.Parent),
				zone = zone,
				kind = "dome" :: "dome",
				center = zone.Position,
				radius = math.min(zone.Size.Y, zone.Size.Z) / 2,
				floorY = zone.Position.Y - zone.Size.X / 2,
			})
		else
			table.insert(rooms, {
				name = friendlyName(zone.Parent),
				zone = zone,
				kind = "corridor" :: "corridor",
				center = zone.Position,
				radius = zone.Size.X / 2,
				floorY = zone.Position.Y - zone.Size.Y / 2,
			})
		end
	end
	table.sort(rooms, function(a: Room, b: Room)
		return a.name < b.name
	end)
	return rooms
end

function Spots.roomsOfKind(kind: "dome" | "corridor"): { Room }
	local result = {}
	for _, room in Spots.rooms() do
		if room.kind == kind then
			table.insert(result, room)
		end
	end
	return result
end

-- The first solid thing below `position` (ignoring players and `ignore`).
function Spots.groundBelow(position: Vector3, depth: number, ignore: { Instance }?): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	if ignore then
		for _, instance in ignore do
			table.insert(exclude, instance)
		end
	end
	params.FilterDescendantsInstances = exclude
	params.IgnoreWater = true
	return workspace:Raycast(position, Vector3.new(0, -depth, 0), params)
end

-- Height of the planet's surface at (x, z), or nil off the map.
function Spots.terrainHeight(x: number, z: number): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -500, 0), params)
	return if hit then hit.Position.Y else nil
end

-- A clear spot on a room's floor (not on furniture). Nil if none was found.
function Spots.floorSpot(room: Room, used: { Vector3 }?, minGap: number?): Vector3?
	local gap = minGap or 5
	for _ = 1, 30 do
		local probe: Vector3
		if room.kind == "dome" then
			local angle = rng:NextNumber(0, math.pi * 2)
			local distance = room.radius * math.sqrt(rng:NextNumber(0.08, 0.5))
			probe = Vector3.new(
				room.center.X + math.cos(angle) * distance,
				room.floorY + 6,
				room.center.Z + math.sin(angle) * distance
			)
		else
			local along = (room.zone.Size.Z / 2 - 6) * rng:NextNumber(-1, 1)
			local across = (room.radius - 2.5) * rng:NextNumber(-0.6, 0.6)
			local world = room.zone.CFrame:PointToWorldSpace(Vector3.new(across, 0, along))
			probe = Vector3.new(world.X, room.floorY + 6, world.Z)
		end
		local hit = Spots.groundBelow(probe, 10)
		-- The floor is within a stud of the zone's bottom; anything higher is
		-- furniture.
		if hit and math.abs(hit.Position.Y - room.floorY) < 1.5 then
			local ok = true
			if used then
				for _, other in used do
					if (other - hit.Position).Magnitude < gap then
						ok = false
						break
					end
				end
			end
			if ok then
				return hit.Position
			end
		end
	end
	return nil
end

-- A point on the planet's surface near `center`, at least `minRadius` away.
function Spots.groundSpot(center: Vector3, minRadius: number, maxRadius: number): Vector3?
	for _ = 1, 12 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local distance = rng:NextNumber(minRadius, maxRadius)
		local probe = center
			+ Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
		local hit = Spots.groundBelow(Vector3.new(probe.X, center.Y + 60, probe.Z), 140)
		if hit and hit.Instance == workspace.Terrain then
			return hit.Position
		end
	end
	return nil
end

-- Players -------------------------------------------------------------------

function Spots.aliveRoot(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	if not character then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil
	end
	return root, humanoid
end

-- True when the player is outside the base's air (and not in a rover cabin).
function Spots.isOutside(player: Player): boolean
	return player:GetAttribute("InPressurisedArea") == false
end

function Spots.isNear(player: Player, position: Vector3, range: number): boolean
	local root = Spots.aliveRoot(player)
	return root ~= nil and (root.Position - position).Magnitude <= range
end

return Spots
