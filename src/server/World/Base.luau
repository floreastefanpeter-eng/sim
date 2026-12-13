--!strict
-- The base: a main research dome joined by corridors to three smaller domes,
-- an airlock out to the surface, an open rover bay and the outdoor work
-- sites. Built from parts in code so Rojo keeps it in sync.
--
-- Layout (north is -Z, looking down from above):
--
--                      Recreation dome
--                            |
--   Equipment dome --- Research dome (spawn) --- Bio dome
--  (laser range)             |
--          Rover Bay      Airlock (no air)
--         (open, no air)     |
--                 paths out to Solar Field, Comms Mast, Drill Site
--
-- Every doorway has a sliding door (World/Doors.luau). The domes and
-- corridors have air zones tagged "Pressurised"; the airlock and rover bay do
-- not. Task consoles are tagged "TaskStation" with their StationId.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local DailyTasks = require(Shared:WaitForChild("DailyTasks"))

local World = script.Parent
local Build = require(World:WaitForChild("Build"))
local Decor = require(World:WaitForChild("Decor"))
local Dome = require(World:WaitForChild("Dome"))
local Doors = require(World:WaitForChild("Doors"))

local C = Build.COLORS
local FLOOR_TOP = Build.FLOOR_TOP
local TaskConfig = Config.Tasks
local RangeConfig = Config.LaserRange

local CORRIDOR_WIDTH = 12
local CORRIDOR_WALL_HEIGHT = 7
local CORRIDOR_CEILING = 10
local CORRIDOR_CEILING_WIDTH = 7
local TILE = 3
local GROUT = 0.12

local ACCENT_RESEARCH = Color3.fromRGB(90, 220, 255)
local ACCENT_RECREATION = Color3.fromRGB(255, 176, 96)
local ACCENT_BIO = Color3.fromRGB(120, 255, 170)
local ACCENT_EQUIPMENT = Color3.fromRGB(110, 150, 255)
local ACCENT_AIRLOCK = Color3.fromRGB(255, 96, 96)

-- Dome centres (X, Z) and sizes.
local MAIN_RADIUS = 44
local SMALL_RADIUS = 31
local SMALL_DISTANCE = 106
local MAIN_CENTER = Vector2.new(0, 0)
local RECREATION_CENTER = Vector2.new(0, -SMALL_DISTANCE)
local BIO_CENTER = Vector2.new(SMALL_DISTANCE, 0)
local EQUIPMENT_CENTER = Vector2.new(-SMALL_DISTANCE, 0)
local AIRLOCK_CENTER = Vector2.new(0, 74)
local AIRLOCK_SIZE = Vector2.new(18, 16)
local ROVER_BAY_CENTER = Vector2.new(-62, 92)

local Base = {}

-- Helpers -----------------------------------------------------------------------

local function v3(p: Vector2, y: number?): Vector3
	return Vector3.new(p.X, y or FLOOR_TOP, p.Y)
end

-- A spot inside a dome `radius` studs from its centre at `angle` degrees
-- (0 = east, 90 = south), facing the centre.
local function spot(center: Vector2, angle: number, radius: number): CFrame
	local a = math.rad(angle)
	local position =
		Vector3.new(center.X + math.cos(a) * radius, FLOOR_TOP, center.Y + math.sin(a) * radius)
	return CFrame.lookAt(position, v3(center))
end

-- A task console: a slim pedestal with an angled glowing screen. The tagged
-- Body is what the task system gives its prompt to.
local function taskConsole(
	parent: Instance,
	stationId: string,
	cf: CFrame,
	accent: Color3
): BasePart
	local def, stepIndex = DailyTasks.forStation(stationId)
	local model = Instance.new("Model")
	model.Name = `Console_{stationId}`
	model.Parent = parent

	local body = Build.part(
		model,
		"Body",
		Vector3.new(3.6, 3.4, 1.8),
		cf * CFrame.new(0, 1.7, 0),
		C.hull,
		Enum.Material.SmoothPlastic
	)
	body:SetAttribute(TaskConfig.STATION_ID_ATTRIBUTE, stationId)
	CollectionService:AddTag(body, TaskConfig.STATION_TAG)

	Build.part(model, "Plinth", Vector3.new(4, 0.4, 2.2), cf * CFrame.new(0, 0.2, 0), C.graphite)
	Build.neon(
		model,
		"PlinthGlow",
		Vector3.new(4.02, 0.08, 2.22),
		cf * CFrame.new(0, 0.45, 0),
		accent
	)
	Build.neon(
		model,
		"EdgeLight",
		Vector3.new(0.12, 3, 0.1),
		cf * CFrame.new(-1.6, 1.8, -0.92),
		accent
	)
	Build.neon(
		model,
		"EdgeLight",
		Vector3.new(0.12, 3, 0.1),
		cf * CFrame.new(1.6, 1.8, -0.92),
		accent
	)

	local slabCf = cf * CFrame.new(0, 3.6, -0.15) * CFrame.Angles(math.rad(-30), 0, 0)
	local slab = Build.part(model, "ScreenSlab", Vector3.new(3.8, 0.25, 2.2), slabCf, C.graphite)
	slab.CanQuery = false
	-- The screen lies on the slab, its Front face looking up at the user.
	local screen = Build.part(
		model,
		"Screen",
		Vector3.new(3.4, 1.9, 0.05),
		slabCf * CFrame.new(0, 0.15, 0) * CFrame.Angles(math.rad(90), 0, 0),
		C.screen
	)
	screen.CanQuery = false
	if def and stepIndex then
		Build.screen(screen, "text", def.steps[stepIndex].action:upper(), accent)
	end
	return body
end

local function oxygenStation(parent: Instance, position: Vector3)
	local model = Instance.new("Model")
	model.Name = "OxygenStation"
	model.Parent = parent
	local green = Color3.fromRGB(60, 220, 140)
	local station = Build.part(
		model,
		"OxygenStation",
		Vector3.new(3, 6, 3),
		CFrame.new(position + Vector3.new(0, 3, 0)),
		C.hull
	)
	Build.text(station, Enum.NormalId.Front, "O2", green, Enum.Font.GothamBlack)
	Build.text(station, Enum.NormalId.Back, "O2", green, Enum.Font.GothamBlack)
	Build.neon(
		model,
		"Light",
		Vector3.new(3.2, 0.5, 3.2),
		CFrame.new(position + Vector3.new(0, 6.25, 0)),
		green
	)
	Build.neon(
		model,
		"Base",
		Vector3.new(3.4, 0.2, 3.4),
		CFrame.new(position + Vector3.new(0, 0.1, 0)),
		green
	)
	CollectionService:AddTag(station, Config.Oxygen.REFILL_STATION_TAG)
end

-- Corridors -----------------------------------------------------------------------

-- One rib of the corridor's six-sided profile, `z` studs along it.
local function profile(
	parent: Instance,
	name: string,
	base: CFrame,
	z: number,
	depth: number,
	color: Color3,
	inset: number,
	material: Enum.Material?,
	withWalls: boolean
)
	local half = CORRIDOR_WIDTH / 2 - inset
	local wallH = CORRIDOR_WALL_HEIGHT
	local topHalf = CORRIDOR_CEILING_WIDTH / 2 - inset * 0.6
	local ceiling = CORRIDOR_CEILING - inset
	for _, side in { -1, 1 } do
		if withWalls then
			Build.part(
				parent,
				name,
				Vector3.new(1, wallH, depth),
				base * CFrame.new(side * (half + 0.5), wallH / 2, z),
				color,
				material
			)
		end
		local a = Vector3.new(side * (half + 0.5), wallH, z)
		local b = Vector3.new(side * (topHalf + 0.5), ceiling + 0.5, z)
		local length = (b - a).Magnitude + 1
		local mid = (a + b) / 2
		local up = (b - a).Unit
		local right = Vector3.new(0, 0, 1):Cross(up)
		Build.part(
			parent,
			name,
			Vector3.new(1, length, depth),
			base * CFrame.fromMatrix(mid, right, up),
			color,
			material
		)
	end
	Build.part(
		parent,
		name,
		Vector3.new(topHalf * 2 + 1.6, 1, depth),
		base * CFrame.new(0, ceiling + 0.5, z),
		color,
		material
	)
end

local function tiledFloor(parent: Instance, base: CFrame, width: number, length: number)
	Build.part(
		parent,
		"Grout",
		Vector3.new(width + 2, FLOOR_TOP + 1, length),
		base * CFrame.new(0, -(FLOOR_TOP + 1) / 2 - 0.02, 0),
		C.grout,
		Enum.Material.Concrete
	)
	local across = math.floor(width / TILE)
	local along = math.max(1, math.floor(length / TILE))
	local tileW = width / across
	local tileL = length / along
	for i = 1, across do
		for j = 1, along do
			local tile = Build.part(
				parent,
				"Tile",
				Vector3.new(tileW - GROUT, 0.2, tileL - GROUT),
				base
					* CFrame.new(
						-width / 2 + (i - 0.5) * tileW,
						-0.1,
						-length / 2 + (j - 0.5) * tileL
					),
				if (i + j) % 2 == 0 then C.greenKiss else C.greenKissDark,
				Enum.Material.Marble
			)
			tile.Reflectance = 0.06
		end
	end
end

local function wayfinder(parent: Instance, cf: CFrame, front: string, back: string, accent: Color3)
	local panel = Build.part(parent, "Wayfinder", Vector3.new(6, 1.3, 0.25), cf, C.graphite)
	Build.ghost(panel)
	Build.text(panel, Enum.NormalId.Front, front:upper(), accent)
	Build.text(panel, Enum.NormalId.Back, back:upper(), accent)
	Build.neon(
		parent,
		"WayfinderGlow",
		Vector3.new(6, 0.08, 0.27),
		cf * CFrame.new(0, -0.7, 0),
		accent
	)
	for _, x in { -2.5, 2.5 } do
		Build.part(
			parent,
			"WayfinderRod",
			Vector3.new(0.1, 0.8, 0.1),
			cf * CFrame.new(x, 1.05, 0),
			C.graphite
		)
	end
end

-- A corridor from `from` to `to` (points on the floor at each end). `toName`
-- and `fromName` label the wall signs.
local function corridor(
	parent: Instance,
	name: string,
	from: Vector3,
	to: Vector3,
	fromName: string,
	toName: string,
	accent: Color3
)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local length = (to - from).Magnitude
	-- The corridor's own frame: -Z runs from `from` towards `to`.
	local base = CFrame.lookAt((from + to) / 2, to)
	local half = CORRIDOR_WIDTH / 2

	tiledFloor(model, base, CORRIDOR_WIDTH, length)
	-- The corridor's share of the base's foundation plinth.
	Build.part(
		model,
		"Foundation",
		Vector3.new(CORRIDOR_WIDTH + 8, 2, length + 4),
		base * CFrame.new(0, -1.3, 0),
		C.foundation,
		Enum.Material.Pavement
	)
	for _, side in { -1, 1 } do
		Build.neon(
			model,
			"FoundationLight",
			Vector3.new(0.35, 0.06, length + 4),
			base * CFrame.new(side * (CORRIDOR_WIDTH / 2 + 3.6), -0.27, 0),
			accent
		)
	end

	-- Walls with a long window band, chamfered ceiling.
	local sill, head = 3.2, 6.2
	for _, side in { -1, 1 } do
		local x = side * (half + 0.5)
		Build.part(
			model,
			"Wall",
			Vector3.new(1, sill, length),
			base * CFrame.new(x, sill / 2, 0),
			C.hull
		)
		Build.part(
			model,
			"Wall",
			Vector3.new(1, CORRIDOR_WALL_HEIGHT - head, length),
			base * CFrame.new(x, (head + CORRIDOR_WALL_HEIGHT) / 2, 0),
			C.hull
		)
		local glass = Build.part(
			model,
			"Window",
			Vector3.new(0.3, head - sill, length),
			base * CFrame.new(x, (sill + head) / 2, 0),
			C.glass,
			Enum.Material.Glass
		)
		glass.Transparency = 0.55
		glass.CastShadow = false
		-- Light strip where the floor meets the wall.
		Build.neon(
			model,
			"FloorLight",
			Vector3.new(0.18, 0.12, length),
			base * CFrame.new(side * (half - 0.15), 0.06, 0),
			C.mint
		)
		-- A soft rail under the window.
		Build.part(
			model,
			"Rail",
			Vector3.new(0.35, 0.3, length),
			base * CFrame.new(side * (half - 0.2), sill - 0.2, 0),
			C.hullShade
		)
	end
	-- Chamfers and ceiling as one continuous shell.
	profile(model, "Ceiling", base, 0, length, C.hull, 0, nil, false)

	-- Ceiling light strip.
	local strip = Build.neon(
		model,
		"CeilingLight",
		Vector3.new(1.2, 0.12, length - 2),
		base * CFrame.new(0, CORRIDOR_CEILING - 0.06, 0),
		C.lightCool
	)
	strip.CastShadow = false
	local lights = math.max(1, math.floor(length / 12))
	for i = 1, lights do
		local z = -length / 2 + (i - 0.5) * length / lights
		local anchor = Build.neon(
			model,
			"LightAnchor",
			Vector3.new(0.4, 0.1, 0.4),
			base * CFrame.new(0, CORRIDOR_CEILING - 0.15, z),
			C.lightCool
		)
		anchor.Transparency = 1
		Build.ghost(anchor)
		Build.pointLight(anchor, 18, 1, C.lightCool, i == 1)
	end

	-- Graphite ribs framing the tube every few studs.
	local ribs = math.max(2, math.floor(length / 8))
	for i = 0, ribs do
		local z = -length / 2 + i * length / ribs
		profile(model, "Rib", base, z, 0.6, C.graphite, 0.25, Enum.Material.Metal, true)
	end

	-- Planters along the walls, alternating sides, and benches between.
	local planters = math.floor((length - 8) / 9)
	for i = 1, planters do
		local z = -length / 2 + 4 + (i - 0.5) * (length - 8) / planters
		local side = if i % 2 == 0 then 1 else -1
		local boxCf = base * CFrame.new(side * (half - 0.9), 0, z)
		Build.part(
			model,
			"Planter",
			Vector3.new(1.6, 1.6, 5),
			boxCf * CFrame.new(0, 0.8, 0),
			C.hull
		)
		Build.neon(
			model,
			"PlanterGlow",
			Vector3.new(1.62, 0.1, 5),
			boxCf * CFrame.new(0, 0.2, 0),
			accent
		)
		for k = -1, 1 do
			Decor.plant(model, (boxCf * CFrame.new(0, 1.6, k * 1.6)).Position, 0.6)
		end
		if i % 2 == 1 and planters > 1 then
			local benchCf = base * CFrame.new(-side * (half - 0.9), 0, z)
			Build.part(
				model,
				"Bench",
				Vector3.new(1.6, 0.3, 4),
				benchCf * CFrame.new(0, 1.6, 0),
				C.graphite
			)
			Build.part(
				model,
				"BenchLeg",
				Vector3.new(1.2, 1.45, 0.4),
				benchCf * CFrame.new(0, 0.73, 0),
				C.hull
			)
		end
	end

	-- Hanging signs near each end. The face you see names the dome you are
	-- walking towards.
	for _, endSign in { -1, 1 } do
		local z = endSign * (length / 2 - 3)
		local turn = if endSign < 0 then CFrame.Angles(0, math.pi, 0) else CFrame.identity
		local ahead = if endSign < 0 then toName else fromName
		local behind = if endSign < 0 then fromName else toName
		wayfinder(model, base * CFrame.new(0, 8.6, z) * turn, ahead, behind, accent)
	end

	-- The air box reaches a little into the domes at each end so walking
	-- through a doorway never counts as being outside.
	Build.airZone(
		model,
		"PressurisedArea",
		Vector3.new(CORRIDOR_WIDTH, CORRIDOR_CEILING + 1, length + 6),
		base * CFrame.new(0, (CORRIDOR_CEILING + 1) / 2, 0)
	)
	return model
end

-- Airlock and rover bay ---------------------------------------------------------

-- A box room with flat walls and an optional sliding door in the north and
-- south walls. Returns the model.
local function airlock(parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = "Airlock"
	model.Parent = parent
	local cx, cz = AIRLOCK_CENTER.X, AIRLOCK_CENTER.Y
	local w, d, h = AIRLOCK_SIZE.X, AIRLOCK_SIZE.Y, 12

	Build.part(
		model,
		"Floor",
		Vector3.new(w + 2, FLOOR_TOP + 1, d + 2),
		CFrame.new(cx, FLOOR_TOP / 2 - 0.5, cz),
		C.graphiteLight,
		Enum.Material.DiamondPlate
	)
	Build.part(
		model,
		"Foundation",
		Vector3.new(w + 10, 2, d + 10),
		CFrame.new(cx, FLOOR_TOP - 1.3, cz),
		C.foundation,
		Enum.Material.Pavement
	)
	-- Hazard stripes along the floor edges.
	for _, x in { -w / 2 + 0.6, w / 2 - 0.6 } do
		Build.part(
			model,
			"Hazard",
			Vector3.new(0.8, 0.05, d),
			CFrame.new(cx + x, FLOOR_TOP + 0.03, cz),
			Color3.fromRGB(255, 196, 40)
		)
	end

	for _, side in { -1, 1 } do
		-- East and west walls.
		Build.part(
			model,
			"Wall",
			Vector3.new(1, h, d + 2),
			CFrame.new(cx + side * (w / 2 + 0.5), FLOOR_TOP + h / 2, cz),
			C.hull
		)
		-- North (-1) and south (+1) walls, each with a door.
		local z = cz + side * (d / 2 + 0.5)
		local frame = CFrame.new(cx, FLOOR_TOP, z)
		local piece = (w + 2 - Doors.WIDTH) / 2
		for _, s in { -1, 1 } do
			Build.part(
				model,
				"Wall",
				Vector3.new(piece, h, 1),
				frame * CFrame.new(s * (Doors.WIDTH / 2 + piece / 2), h / 2, 0),
				C.hull
			)
		end
		Build.part(
			model,
			"WallAboveDoor",
			Vector3.new(Doors.WIDTH, h - Doors.HEIGHT, 1),
			frame * CFrame.new(0, Doors.HEIGHT + (h - Doors.HEIGHT) / 2, 0),
			C.hull
		)
		Doors.build(model, if side < 0 then "InnerDoor" else "OuterDoor", frame, ACCENT_AIRLOCK)
	end
	Build.part(
		model,
		"Roof",
		Vector3.new(w + 2, 1, d + 2),
		CFrame.new(cx, FLOOR_TOP + h + 0.5, cz),
		C.hull
	)
	Build.part(
		model,
		"RoofBand",
		Vector3.new(w + 2.4, 0.6, d + 2.4),
		CFrame.new(cx, FLOOR_TOP + h - 0.3, cz),
		ACCENT_AIRLOCK
	)
	local lamp = Build.neon(
		model,
		"WarningLight",
		Vector3.new(4, 0.25, 1.4),
		CFrame.new(cx, FLOOR_TOP + h - 0.15, cz),
		Color3.fromRGB(255, 140, 120)
	)
	Build.pointLight(lamp, 18, 1.1, Color3.fromRGB(255, 170, 150), true)

	-- Suit-check panel and a bench.
	local panel = Build.part(
		model,
		"SuitCheck",
		Vector3.new(4, 2.4, 0.2),
		CFrame.new(cx + w / 2 - 0.15, FLOOR_TOP + 5.5, cz - 3) * CFrame.Angles(0, math.rad(90), 0),
		C.screen
	)
	Build.screen(panel, "text", "SUIT CHECK · NO AIR", ACCENT_AIRLOCK)
	Build.part(
		model,
		"Bench",
		Vector3.new(1.6, 0.3, 6),
		CFrame.new(cx + w / 2 - 1, FLOOR_TOP + 1.6, cz + 3),
		C.graphite
	)
	taskConsole(
		model,
		"AL_Seals",
		CFrame.lookAt(v3(Vector2.new(cx - 7, cz)), v3(AIRLOCK_CENTER)),
		ACCENT_AIRLOCK
	)

	-- A ramp from the outer door down to the ground.
	Build.wedge(
		model,
		"Ramp",
		Vector3.new(Doors.WIDTH + 2, FLOOR_TOP, 4),
		CFrame.new(cx, FLOOR_TOP / 2, cz + d / 2 + 1 + 2) * CFrame.Angles(0, math.pi, 0),
		C.graphiteLight,
		Enum.Material.DiamondPlate
	)

	Build.sign(model, Vector3.new(cx, FLOOR_TOP + h + 6, cz), "AIRLOCK · NO AIR", ACCENT_AIRLOCK)
	return model
end

-- An open-fronted hangar with the rover and its charger. No air.
local function roverBay(parent: Instance)
	local model = Instance.new("Model")
	model.Name = "RoverBay"
	model.Parent = parent
	local cx, cz = ROVER_BAY_CENTER.X, ROVER_BAY_CENTER.Y
	local w, d, h = 36, 30, 14
	local accent = Color3.fromRGB(255, 150, 60)

	Build.part(
		model,
		"Pad",
		Vector3.new(w + 2, 1, d + 2),
		CFrame.new(cx, 0.5, cz),
		C.graphiteLight,
		Enum.Material.Concrete
	)
	for _, x in { -w / 2 - 0.5, w / 2 + 0.5 } do
		Build.part(model, "Wall", Vector3.new(1, h, d), CFrame.new(cx + x, 1 + h / 2, cz), C.hull)
	end
	Build.part(
		model,
		"BackWall",
		Vector3.new(w + 2, h, 1),
		CFrame.new(cx, 1 + h / 2, cz - d / 2 - 0.5),
		C.hull
	)
	Build.part(model, "Roof", Vector3.new(w + 3, 1, d + 3), CFrame.new(cx, 1 + h + 0.5, cz), C.hull)
	Build.part(
		model,
		"RoofBand",
		Vector3.new(w + 3.4, 0.6, d + 3.4),
		CFrame.new(cx, 1 + h - 0.3, cz),
		accent
	)
	for i = -1, 1 do
		local lamp = Build.neon(
			model,
			"BayLight",
			Vector3.new(6, 0.25, 1.6),
			CFrame.new(cx + i * 11, 1 + h - 0.2, cz),
			C.lightCool
		)
		Build.pointLight(lamp, 24, 1, C.lightCool, i == 0)
	end
	-- Parking lines.
	for _, x in { -8, 8 } do
		Build.part(
			model,
			"Line",
			Vector3.new(0.4, 0.05, d - 4),
			CFrame.new(cx + x, 1.03, cz + 1),
			Color3.fromRGB(255, 196, 40)
		)
	end

	-- The rover.
	local rover = Instance.new("Model")
	rover.Name = "Rover"
	rover.Parent = model
	local p = Vector3.new(cx + 2, 1, cz + 3)
	Build.part(
		rover,
		"Chassis",
		Vector3.new(8, 1.5, 14),
		CFrame.new(p + Vector3.new(0, 3, 0)),
		C.hull
	)
	Build.part(
		rover,
		"Cabin",
		Vector3.new(7, 4, 6),
		CFrame.new(p + Vector3.new(0, 5.5, -3)),
		C.hull
	)
	Build.neon(
		rover,
		"CabinStripe",
		Vector3.new(7.05, 0.3, 6.05),
		CFrame.new(p + Vector3.new(0, 4.2, -3)),
		accent
	)
	local glass = Build.part(
		rover,
		"Windshield",
		Vector3.new(6.6, 2.4, 0.3),
		CFrame.new(p + Vector3.new(0, 6, -6.1)),
		Color3.fromRGB(120, 100, 170),
		Enum.Material.Glass
	)
	glass.Transparency = 0.3
	for _, x in { -4.6, 4.6 } do
		for _, z in { -4.5, 4.5 } do
			Build.cylinder(rover, "Wheel", 1.6, 4, CFrame.new(p + Vector3.new(x, 2, z)), C.graphite)
		end
	end
	for _, x in { -2.4, 2.4 } do
		Build.neon(
			rover,
			"Headlight",
			Vector3.new(1.2, 0.5, 0.1),
			CFrame.new(p + Vector3.new(x, 3.4, -7.05)),
			C.lightCool
		)
	end

	taskConsole(
		model,
		"RB_Charger",
		CFrame.lookAt(Vector3.new(cx - 15, 1, cz - 10), Vector3.new(cx, 1, cz - 10)),
		accent
	)
	taskConsole(
		model,
		"RB_Rover",
		CFrame.lookAt(Vector3.new(cx + 9, 1, cz + 7), Vector3.new(cx + 20, 1, cz + 7)),
		accent
	)
	Build.sign(model, Vector3.new(cx, 1 + h + 6, cz), "ROVER BAY · NO AIR", accent)
end

-- Outdoor sites -------------------------------------------------------------------

local function solarField(parent: Instance, center: Vector3)
	local model = Instance.new("Model")
	model.Name = "SolarField"
	model.Parent = parent
	for row = -1, 1 do
		for col = -2, 1 do
			local pos = center + Vector3.new(col * 14 + 7, 0, row * 14)
			Build.part(
				model,
				"Post",
				Vector3.new(0.6, 4, 0.6),
				CFrame.new(pos + Vector3.new(0, 2, 0)),
				C.graphite
			)
			local tilt = CFrame.new(pos + Vector3.new(0, 4.3, 0))
				* CFrame.Angles(math.rad(-25), 0, 0)
			local panel = Build.part(
				model,
				"Panel",
				Vector3.new(11, 0.3, 7),
				tilt,
				Color3.fromRGB(24, 32, 80),
				Enum.Material.Glass
			)
			panel.Reflectance = 0.35
			Build.part(
				model,
				"PanelFrame",
				Vector3.new(11.4, 0.2, 7.4),
				tilt * CFrame.new(0, -0.2, 0),
				C.hull
			)
		end
	end
	taskConsole(
		model,
		"EX_Solar",
		CFrame.lookAt(center + Vector3.new(0, 0, -26), center + Vector3.new(0, 0, -100)),
		Color3.fromRGB(255, 200, 80)
	)
	Build.sign(model, center + Vector3.new(0, 14, 0), "SOLAR FIELD", Color3.fromRGB(255, 200, 80))
end

local function commsMast(parent: Instance, center: Vector3)
	local model = Instance.new("Model")
	model.Name = "CommsMast"
	model.Parent = parent
	local accent = Color3.fromRGB(120, 200, 255)
	Build.part(
		model,
		"Pad",
		Vector3.new(16, 1, 16),
		CFrame.new(center + Vector3.new(0, 0.5, 0)),
		C.graphiteLight,
		Enum.Material.Concrete
	)
	Build.column(model, "Mast", center, 25, 1.6, C.hull)
	local dishCFrame = CFrame.new(center + Vector3.new(0, 25, 0))
		* CFrame.Angles(0, math.rad(40), 0)
		* CFrame.Angles(math.rad(-50), 0, 0)
	Build.cylinder(model, "Dish", 1, 16, dishCFrame * CFrame.Angles(0, math.rad(90), 0), C.hull)
	Build.cylinder(
		model,
		"Feed",
		6,
		0.5,
		dishCFrame * CFrame.new(0, 0, -3) * CFrame.Angles(0, math.rad(90), 0),
		C.graphite
	)
	local beacon = Build.ball(
		model,
		"Beacon",
		1,
		(dishCFrame * CFrame.new(0, 0, -6)).Position,
		Build.glow(Color3.fromRGB(255, 80, 80)),
		Enum.Material.Neon
	)
	Build.tag(beacon, "BaseBlink")
	taskConsole(
		model,
		"EX_CommsDish",
		CFrame.lookAt(center + Vector3.new(0, 1, 9), center + Vector3.new(0, 1, 0)),
		accent
	)
	Build.sign(model, center + Vector3.new(0, 34, 0), "COMMS MAST", accent)
end

-- A tracked excavator parked by the drill, bucket resting on the ground.
local function excavator(parent: Instance, cf: CFrame)
	local model = Instance.new("Model")
	model.Name = "Excavator"
	model.Parent = parent
	local yellow = Color3.fromRGB(255, 186, 50)
	for _, x in { -3.2, 3.2 } do
		Build.part(
			model,
			"Track",
			Vector3.new(2, 2.4, 11),
			cf * CFrame.new(x, 1.2, 0),
			C.graphite,
			Enum.Material.Rubber
		)
		for _, z in { -5.5, 5.5 } do
			Build.cylinder(
				model,
				"TrackEnd",
				2,
				2.4,
				cf * CFrame.new(x, 1.2, z),
				C.graphite,
				Enum.Material.Rubber
			)
		end
	end
	Build.column(model, "Turntable", (cf * CFrame.new(0, 2.4, 0)).Position, 0.8, 5, C.graphiteLight)
	Build.part(
		model,
		"Body",
		Vector3.new(7, 3, 8),
		cf * CFrame.new(0, 4.7, 1),
		yellow,
		Enum.Material.Metal
	)
	Build.part(
		model,
		"Counterweight",
		Vector3.new(7, 2, 2),
		cf * CFrame.new(0, 4.4, 5.6),
		C.graphite
	)
	Build.part(
		model,
		"Cab",
		Vector3.new(3.2, 3.6, 3.4),
		cf * CFrame.new(-1.8, 8, -1),
		yellow,
		Enum.Material.Metal
	)
	local glass = Build.part(
		model,
		"CabGlass",
		Vector3.new(3, 2.4, 0.2),
		cf * CFrame.new(-1.8, 8.3, -2.75),
		C.glass,
		Enum.Material.Glass
	)
	glass.Transparency = 0.3
	Build.neon(
		model,
		"Beacon",
		Vector3.new(0.6, 0.4, 0.6),
		cf * CFrame.new(-1.8, 10, -1),
		Color3.fromRGB(255, 150, 40)
	)
	-- Boom, stick and bucket.
	local root = (cf * CFrame.new(1.6, 5.5, -3)).Position
	local elbow = (cf * CFrame.new(1.6, 11, -9)).Position
	local wrist = (cf * CFrame.new(1.6, 3, -13)).Position
	Build.beam(model, "Boom", root, elbow, 1.4, yellow, Enum.Material.Metal)
	Build.beam(model, "Stick", elbow, wrist, 1, yellow, Enum.Material.Metal)
	Build.beam(
		model,
		"Piston",
		(cf * CFrame.new(1.6, 4.5, -3.5)).Position,
		(cf * CFrame.new(1.6, 9, -7.5)).Position,
		0.4,
		C.hullShade
	)
	Build.part(
		model,
		"Bucket",
		Vector3.new(3, 2, 2.4),
		CFrame.new(wrist + Vector3.new(0, -1, 0)) * cf.Rotation,
		C.graphite
	)
end

local function drillSite(parent: Instance, center: Vector3)
	local model = Instance.new("Model")
	model.Name = "DrillSite"
	model.Parent = parent
	local accent = Color3.fromRGB(255, 150, 60)
	Build.part(
		model,
		"Pad",
		Vector3.new(18, 1, 18),
		CFrame.new(center + Vector3.new(0, 0.5, 0)),
		C.graphiteLight,
		Enum.Material.Concrete
	)
	for _, corner in
		{
			Vector3.new(-4, 0, -4),
			Vector3.new(4, 0, -4),
			Vector3.new(-4, 0, 4),
			Vector3.new(4, 0, 4),
		}
	do
		local foot = center + corner + Vector3.new(0, 1, 0)
		local top = center + Vector3.new(0, 20, 0)
		Build.beam(model, "Leg", foot, top, 0.8, accent, Enum.Material.Metal)
	end
	Build.part(
		model,
		"Head",
		Vector3.new(3, 3, 3),
		CFrame.new(center + Vector3.new(0, 20, 0)),
		C.graphite
	)
	Build.column(model, "Pipe", center, 20, 1, C.hull)
	Build.neon(
		model,
		"HeadLight",
		Vector3.new(3.1, 0.3, 3.1),
		CFrame.new(center + Vector3.new(0, 18.4, 0)),
		accent
	)
	taskConsole(
		model,
		"EX_Drill",
		CFrame.lookAt(center + Vector3.new(0, 1, 11), center + Vector3.new(0, 1, 0)),
		accent
	)
	excavator(model, CFrame.lookAt(center + Vector3.new(24, 0, 20), center + Vector3.new(0, 0, 0)))
	Build.sign(model, center + Vector3.new(0, 26, 0), "DRILL SITE", accent)
end

-- Furnishing the domes --------------------------------------------------------------

local function research(model: Model, center: Vector2)
	local accent = ACCENT_RESEARCH
	Decor.holoTable(model, v3(center), accent)

	Decor.workstation(
		model,
		spot(center, 60, 36),
		{ "ORBIT TRACK", "TELEMETRY", "SIGNAL" },
		{ "orbit", "bars", "wave" },
		accent
	)
	Decor.workstation(
		model,
		spot(center, 120, 36),
		{ "GEOLOGY", "SPECTRUM", "CORE LOG" },
		{ "grid", "wave", "text" },
		accent
	)
	Decor.workstation(
		model,
		spot(center, 210, 36),
		{ "MISSION", "CREW STATUS", "POWER" },
		{ "text", "grid", "bars" },
		accent
	)
	Decor.workstation(
		model,
		spot(center, 330, 36),
		{ "WEATHER", "RADIATION", "DUST" },
		{ "wave", "bars", "grid" },
		accent
	)
	Decor.labBench(model, spot(center, 30, 37), accent)
	Decor.labBench(model, spot(center, 150, 37), accent)
	for i = -1, 1 do
		Decor.serverRack(model, spot(center, 242 + i * 5, 39), accent)
		Decor.serverRack(model, spot(center, 298 + i * 5, 39), accent)
	end
	-- Big displays high on the north-west and north-east walls.
	for _, angle in { 225, 315 } do
		local cf = spot(center, angle, MAIN_RADIUS * math.cos(math.pi / 16) - 0.4)
		Decor.bigScreen(
			model,
			cf * CFrame.new(0, 7.2, 0),
			10,
			4.4,
			if angle == 225 then "SURFACE MAP" else "DEEP SPACE LINK",
			if angle == 225 then "grid" else "orbit",
			accent
		)
	end

	taskConsole(model, "CM_Report", spot(center, 225, 26), accent)
	taskConsole(model, "CM_Uplink", spot(center, 315, 26), accent)
	taskConsole(model, "ML_Analyser", spot(center, 135, 24), accent)

	for _, angle in { 15, 75, 105, 165, 195, 255, 285, 345 } do
		local cf = spot(center, angle, 40)
		Decor.plant(model, cf.Position, 1.1)
	end
end

local function recreation(model: Model, center: Vector2)
	local accent = ACCENT_RECREATION
	-- Lounge: sofas facing a big screen at the north side.
	local screenCf = spot(center, 270, 22)
	Decor.bigScreen(model, screenCf * CFrame.new(0, 6, 0), 12, 5.5, "MOVIE NIGHT", "orbit", accent)
	Build.part(
		model,
		"ScreenStand",
		Vector3.new(12, 2.6, 1.2),
		screenCf * CFrame.new(0, 1.3, 0.4),
		C.graphite
	)
	local lounge = v3(center) + Vector3.new(0, 0, -6)
	Decor.coffeeTable(model, lounge)
	Decor.sofa(
		model,
		CFrame.lookAt(lounge + Vector3.new(0, 0, 6), lounge),
		10,
		Color3.fromRGB(70, 96, 140)
	)
	Decor.sofa(
		model,
		CFrame.lookAt(lounge + Vector3.new(-7, 0, 0), lounge),
		7,
		Color3.fromRGB(70, 96, 140)
	)
	Decor.sofa(
		model,
		CFrame.lookAt(lounge + Vector3.new(7, 0, 0), lounge),
		7,
		Color3.fromRGB(70, 96, 140)
	)

	-- Galley on the east side.
	Decor.galley(model, spot(center, 0, 26))
	for i = -1, 1, 2 do
		local seat = v3(center) + Vector3.new(21, 0, i * 3.5)
		Build.column(model, "Stool", seat, 2.4, 1.6, C.hull)
		Build.disc(model, "StoolTop", seat + Vector3.new(0, 2.5, 0), 1.8, 0.2, accent)
	end

	-- Sleep pods on the west side.
	for i, angle in { 160, 180, 200 } do
		Decor.sleepPod(
			model,
			spot(center, angle, 26),
			if i == 2 then accent else Color3.fromRGB(70, 96, 140)
		)
	end

	-- Exercise corner (south-east) and med corner (south-west).
	Decor.treadmill(model, spot(center, 50, 22))
	Decor.bike(model, spot(center, 30, 23))
	Decor.medBed(model, spot(center, 130, 23))
	taskConsole(model, "ML_Cabinet", spot(center, 148, 22), Color3.fromRGB(255, 120, 150))
	taskConsole(model, "HB_Recycler", spot(center, 330, 24), accent)

	for _, angle in { 70, 110, 225, 250, 290, 315, 345 } do
		Decor.plant(model, spot(center, angle, 27).Position, 1)
	end
end

local function bio(model: Model, center: Vector2)
	local accent = ACCENT_BIO
	Decor.tree(model, v3(center))
	for _, angle in { 30, 60, 90, 120, 240, 270, 300, 330 } do
		Decor.hydroRack(model, spot(center, angle, 22), 7)
	end
	Decor.waterTank(model, spot(center, 345, 27).Position)
	Decor.waterTank(model, spot(center, 15, 27).Position)
	taskConsole(model, "LS_Scrubber", spot(center, 150, 21), accent)
	taskConsole(model, "LS_O2Filter", spot(center, 210, 21), accent)
	Decor.bigScreen(
		model,
		spot(center, 0, 27) * CFrame.new(0, 7.5, 0.5),
		6,
		3,
		"GROWTH CYCLE",
		"bars",
		accent
	)
	for _, angle in { 45, 75, 105, 135, 225, 255, 285, 315 } do
		Decor.plant(model, spot(center, angle, 28).Position, 1.1)
	end
end

local function equipment(model: Model, center: Vector2)
	local accent = ACCENT_EQUIPMENT
	local c = v3(center)

	-- Laser range: shooting line east of the centre, targets to the west.
	local lineX = c.X + 4
	Build.part(
		model,
		"FiringCounter",
		Vector3.new(1.6, 3.2, 18),
		CFrame.new(lineX, FLOOR_TOP + 1.6, c.Z),
		C.hull
	)
	Build.part(
		model,
		"FiringCounterTop",
		Vector3.new(2, 0.2, 18.4),
		CFrame.new(lineX, FLOOR_TOP + 3.3, c.Z),
		C.graphite
	)
	Build.neon(
		model,
		"FiringLine",
		Vector3.new(0.3, 0.06, 18),
		CFrame.new(lineX + 1.4, FLOOR_TOP + 0.03, c.Z),
		accent
	)
	for _, z in { -9.5, 9.5 } do
		Build.neon(
			model,
			"LaneEdge",
			Vector3.new(26, 0.06, 0.25),
			CFrame.new(lineX - 13, FLOOR_TOP + 0.03, c.Z + z),
			accent
		)
	end
	-- Backstop behind the targets.
	Build.part(
		model,
		"Backstop",
		Vector3.new(1.2, 9, 22),
		CFrame.new(c.X - 27, FLOOR_TOP + 4.5, c.Z),
		C.graphite,
		Enum.Material.Metal
	)
	Build.neon(
		model,
		"BackstopGlow",
		Vector3.new(0.1, 0.2, 22),
		CFrame.new(c.X - 26.35, FLOOR_TOP + 8.6, c.Z),
		accent
	)

	local targetSpots = {
		Vector2.new(-24, -7),
		Vector2.new(-24, 0),
		Vector2.new(-24, 7),
		Vector2.new(-17, -4),
		Vector2.new(-17, 4),
		Vector2.new(-10, 0),
	}
	for i, offset in targetSpots do
		local position = c + Vector3.new(offset.X, 0, offset.Y)
		local cf = CFrame.lookAt(position, position + Vector3.new(1, 0, 0))
		local target = Instance.new("Model")
		target.Name = `Target{i}`
		target.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		target:SetAttribute("Down", false)
		target.Parent = model
		Build.part(
			target,
			"Post",
			Vector3.new(0.5, 3, 0.5),
			cf * CFrame.new(0, 1.5, 0.3),
			C.graphite
		)
		Build.part(
			target,
			"Foot",
			Vector3.new(2, 0.3, 2),
			cf * CFrame.new(0, 0.15, 0.3),
			C.graphite
		)
		local hinge = Build.part(
			target,
			"Hinge",
			Vector3.new(0.6, 0.6, 0.6),
			cf * CFrame.new(0, 3, 0),
			C.graphiteLight
		)
		hinge.CanQuery = false
		-- The face: rings stacked on a disc, all parts named Face*.
		local faceCf = cf * CFrame.new(0, 5, 0) * CFrame.Angles(0, math.rad(90), 0)
		Build.cylinder(target, "FaceDisc", 0.3, 4, faceCf, C.hull)
		Build.cylinder(target, "FaceRing", 0.32, 3, faceCf, Build.glow(accent), Enum.Material.Neon).CastShadow =
			false
		Build.cylinder(target, "FaceInner", 0.34, 2, faceCf, C.hull)
		Build.cylinder(
			target,
			"FaceBull",
			0.36,
			0.9,
			faceCf,
			Build.glow(Color3.fromRGB(255, 90, 90)),
			Enum.Material.Neon
		).CastShadow =
			false
		target.PrimaryPart = hinge
		Build.tag(target, RangeConfig.TARGET_TAG)
	end

	-- Rifle rack on the counter's north end.
	local rack = Build.part(
		model,
		"RifleRack",
		Vector3.new(1.4, 5, 4),
		CFrame.new(lineX + 2.5, FLOOR_TOP + 2.5, c.Z - 12),
		C.graphite,
		Enum.Material.Metal
	)
	Build.neon(
		model,
		"RackGlow",
		Vector3.new(1.45, 0.15, 4),
		CFrame.new(lineX + 2.5, FLOOR_TOP + 5.05, c.Z - 12),
		accent
	)
	Build.tag(rack, RangeConfig.RACK_TAG)
	local rackLabel = Build.part(
		model,
		"RackLabel",
		Vector3.new(4, 0.9, 0.1),
		CFrame.new(lineX + 3.25, FLOOR_TOP + 4.2, c.Z - 12) * CFrame.Angles(0, math.rad(-90), 0),
		C.graphite
	)
	Build.text(rackLabel, Enum.NormalId.Front, "TRAINING RIFLES", accent)

	-- Scoreboard above the backstop.
	local board = Build.part(
		model,
		"Scoreboard",
		Vector3.new(12, 5, 0.3),
		CFrame.new(c.X - 26, FLOOR_TOP + 12.5, c.Z) * CFrame.Angles(0, math.rad(-90), 0),
		C.screen
	)
	Build.tag(board, RangeConfig.SCOREBOARD_TAG)

	-- The range area: the laser system only lets rifles work inside it.
	local area = Build.part(
		model,
		"LaserRangeArea",
		Vector3.new(30, SMALL_RADIUS * 2, SMALL_RADIUS * 2),
		CFrame.new(c.X, FLOOR_TOP + 15, c.Z) * CFrame.Angles(0, 0, math.rad(90)),
		C.hull
	)
	area.Shape = Enum.PartType.Cylinder
	area.Transparency = 1
	Build.ghost(area)
	Build.tag(area, RangeConfig.AREA_TAG)

	-- Equipment side: suits and lockers to the north, tools and power to the south.
	Decor.lockers(model, spot(center, 270, 26), 5, accent)
	Decor.evaSuit(model, spot(center, 300, 24))
	Decor.evaSuit(model, spot(center, 240, 24))
	Decor.toolWall(model, spot(center, 90, 26))
	Decor.robotArm(model, spot(center, 60, 22), accent)
	Decor.serverRack(model, spot(center, 120, 26), accent)
	taskConsole(model, "PW_Conduits", spot(center, 45, 18), Color3.fromRGB(255, 210, 80))
	taskConsole(model, "PW_Coolant", spot(center, 135, 22), Color3.fromRGB(255, 210, 80))
	Build.sign(model, c + Vector3.new(0, 30, 0), "LASER RANGE", accent, 120)
end

-- Building it all ------------------------------------------------------------------

type DomePlan = {
	spec: Dome.DomeSpec,
	furnish: (Model, Vector2) -> (),
}

local DOMES: { DomePlan } = {
	{
		spec = {
			name = "Research Dome",
			center = MAIN_CENTER,
			radius = MAIN_RADIUS,
			segments = 16,
			wallHeight = 12,
			rise = 22,
			accent = ACCENT_RESEARCH,
			floorColor = Color3.fromRGB(204, 196, 184),
			floorMaterial = Enum.Material.Marble,
			doors = { 0, 90, 180, 270 },
			air = true,
		},
		furnish = research,
	},
	{
		spec = {
			name = "Recreation Dome",
			center = RECREATION_CENTER,
			radius = SMALL_RADIUS,
			segments = 12,
			wallHeight = 12,
			rise = 16,
			accent = ACCENT_RECREATION,
			floorColor = Color3.fromRGB(190, 166, 138),
			floorMaterial = Enum.Material.Limestone,
			doors = { 90 },
			air = true,
		},
		furnish = recreation,
	},
	{
		spec = {
			name = "Bio Dome",
			center = BIO_CENTER,
			radius = SMALL_RADIUS,
			segments = 12,
			wallHeight = 12,
			rise = 18,
			accent = ACCENT_BIO,
			floorColor = Color3.fromRGB(170, 208, 184),
			floorMaterial = Enum.Material.Marble,
			doors = { 180 },
			air = true,
		},
		furnish = bio,
	},
	{
		spec = {
			name = "Equipment Dome",
			center = EQUIPMENT_CENTER,
			radius = SMALL_RADIUS,
			segments = 12,
			wallHeight = 12,
			rise = 16,
			accent = ACCENT_EQUIPMENT,
			floorColor = Color3.fromRGB(132, 134, 142),
			floorMaterial = Enum.Material.Slate,
			doors = { 0 },
			air = true,
		},
		furnish = equipment,
	},
}

-- Builds the whole base under workspace.PlanetBase and returns it.
function Base.build(): Model
	local model = Instance.new("Model")
	model.Name = "PlanetBase"

	local built: { [string]: Dome.DomeInfo } = {}
	for _, plan in DOMES do
		local info = Dome.build(model, plan.spec)
		built[plan.spec.name] = info
		plan.furnish(info.model, plan.spec.center)
	end

	local main = built["Research Dome"]
	corridor(
		model,
		"Corridor_Recreation",
		main.doorways[270],
		built["Recreation Dome"].doorways[90],
		"Research Dome",
		"Recreation Dome",
		ACCENT_RECREATION
	)
	corridor(
		model,
		"Corridor_Bio",
		main.doorways[0],
		built["Bio Dome"].doorways[180],
		"Research Dome",
		"Bio Dome",
		ACCENT_BIO
	)
	corridor(
		model,
		"Corridor_Equipment",
		main.doorways[180],
		built["Equipment Dome"].doorways[0],
		"Research Dome",
		"Equipment Dome",
		ACCENT_EQUIPMENT
	)
	airlock(model)
	corridor(
		model,
		"Corridor_Airlock",
		main.doorways[90],
		v3(AIRLOCK_CENTER + Vector2.new(0, -AIRLOCK_SIZE.Y / 2 - 1)),
		"Research Dome",
		"Airlock",
		ACCENT_AIRLOCK
	)
	roverBay(model)

	local sites = Config.World.SITES
	solarField(model, Vector3.new(sites.SolarField.X, 0, sites.SolarField.Y))
	commsMast(model, Vector3.new(sites.CommsMast.X, 0, sites.CommsMast.Y))
	drillSite(model, Vector3.new(sites.DrillSite.X, 0, sites.DrillSite.Y))

	-- Refill points outside: just past the airlock and at each work site.
	oxygenStation(model, Vector3.new(10, 0, 88))
	oxygenStation(model, Vector3.new(sites.SolarField.X - 20, 0, sites.SolarField.Y - 30))
	oxygenStation(model, Vector3.new(sites.CommsMast.X + 14, 0, sites.CommsMast.Y + 14))
	oxygenStation(model, Vector3.new(sites.DrillSite.X - 14, 0, sites.DrillSite.Y - 14))

	-- Spawn in the research dome, south of the holo table, facing it.
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "BaseSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(6, 0.2, 6)
	spawn.CFrame = CFrame.new(MAIN_CENTER.X, FLOOR_TOP + 0.1, MAIN_CENTER.Y + 18)
	spawn.Color = ACCENT_RESEARCH
	spawn.Material = Enum.Material.Neon
	spawn.Transparency = 0.6
	spawn.Duration = 0
	spawn.Parent = model
	for _, decal in spawn:GetChildren() do
		if decal:IsA("Decal") then
			decal:Destroy()
		end
	end

	model.Parent = workspace
	return model
end

return Base
