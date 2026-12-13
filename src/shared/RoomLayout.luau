--!strict
-- The shape of a crew quarters room and the rules for placing furniture in
-- it. Shared so the client's placement preview and the server's check agree;
-- the server always checks again and has the last word.
--
-- Positions are in the room's own frame: (0, 0) is the middle of the floor,
-- X runs across the room and Z from the door (negative) to the window
-- (positive). r is a quarter turn count, 0 to 3.

local Cosmetics = require(script.Parent:WaitForChild("Cosmetics"))

export type Placement = {
	id: string,
	item: string,
	x: number,
	z: number,
	r: number,
}

local RoomLayout = {}

-- Inside size of the room in studs: width (X), height, depth (Z).
RoomLayout.SIZE = Vector3.new(32, 12, 26)
-- Positions snap to this grid.
RoomLayout.GRID = 0.5
-- Nothing may be placed in front of the door, so you can always walk in.
RoomLayout.DOOR_CLEAR = Vector2.new(8, 6)
-- Gap kept free along the walls.
RoomLayout.WALL_GAP = 0.5

local function snap(value: number): number
	return math.floor(value / RoomLayout.GRID + 0.5) * RoomLayout.GRID
end
RoomLayout.snap = snap

-- Footprint (X, Z) after turning r quarter turns.
function RoomLayout.footprint(itemId: string, r: number): Vector2?
	local item = Cosmetics.get(itemId)
	if not item or item.category ~= "Furniture" or not item.footprint then
		return nil
	end
	local f = item.footprint
	if r % 2 == 1 then
		return Vector2.new(f.Y, f.X)
	end
	return f
end

local function overlaps(
	ax: number,
	az: number,
	a: Vector2,
	bx: number,
	bz: number,
	b: Vector2
): boolean
	return math.abs(ax - bx) * 2 < a.X + b.X - 0.01 and math.abs(az - bz) * 2 < a.Y + b.Y - 0.01
end

-- Checks a placement against the room and the other placements (skip the one
-- with id `ignoreId`, the item being moved). Returns nil when it fits, or a
-- short reason the player can read.
function RoomLayout.check(
	placements: { Placement },
	itemId: string,
	x: number,
	z: number,
	r: number,
	ignoreId: string?
): string?
	if r ~= 0 and r ~= 1 and r ~= 2 and r ~= 3 then
		return "Bad rotation"
	end
	local f = RoomLayout.footprint(itemId, r)
	if not f then
		return "Not furniture"
	end
	if x ~= x or z ~= z or snap(x) ~= x or snap(z) ~= z then
		return "Bad position"
	end
	local halfW = RoomLayout.SIZE.X / 2 - RoomLayout.WALL_GAP
	local halfD = RoomLayout.SIZE.Z / 2 - RoomLayout.WALL_GAP
	if math.abs(x) + f.X / 2 > halfW + 0.01 or math.abs(z) + f.Y / 2 > halfD + 0.01 then
		return "Too close to the wall"
	end
	-- The door is in the middle of the -Z wall.
	local door = RoomLayout.DOOR_CLEAR
	local doorZ = -RoomLayout.SIZE.Z / 2 + door.Y / 2
	if overlaps(x, z, f, 0, doorZ, door) then
		return "Keep the doorway clear"
	end
	for _, other in placements do
		if other.id ~= ignoreId then
			local of = RoomLayout.footprint(other.item, other.r)
			-- A rug lies flat, so things can stand on it.
			if of and itemId ~= "rug" and other.item ~= "rug" then
				if overlaps(x, z, f, other.x, other.z, of) then
					return "Something is already there"
				end
			end
		end
	end
	return nil
end

-- The CFrame of a placement's floor point, given the room's floor origin.
function RoomLayout.toWorld(origin: CFrame, x: number, z: number, r: number): CFrame
	return origin * CFrame.new(x, 0, z) * CFrame.Angles(0, -r * math.pi / 2, 0)
end

return table.freeze(RoomLayout)
