--!strict
-- The base: pressurised modules joined by corridors, an airlock out to the
-- surface, an open rover bay, and three outdoor work sites. Built from parts
-- in code so Rojo keeps it in sync.
--
-- Layout (north is -Z, looking down from above):
--
--                 Command ---------- Med Lab
--                    |                  |
--   Power Room --- Hab (spawn) --- Life Support
--        |           |
--    Rover Bay    Airlock
--   (open, no air)   |  (no air)
--                 paths out to Solar Field, Comms Mast, Drill Site
--
-- Every room and corridor marked `air = true` gets an invisible box tagged
-- "Pressurised", so the oxygen system refills you inside. Consoles are tagged
-- "TaskStation" with their StationId, and the task system does the rest.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local DailyTasks = require(Shared:WaitForChild("DailyTasks"))

local OxygenConfig = Config.Oxygen
local TaskConfig = Config.Tasks

local FLOOR_TOP = 1
local WALL = 1
local CORRIDOR_WIDTH = 10
local CORRIDOR_HEIGHT = 11
local DOOR_HEIGHT = 10

local COLOR_HULL = Color3.fromRGB(214, 216, 224)
local COLOR_FLOOR = Color3.fromRGB(70, 74, 86)
local COLOR_TRIM = Color3.fromRGB(46, 50, 62)
local COLOR_CONSOLE = Color3.fromRGB(52, 58, 76)
local COLOR_LIGHT = Color3.fromRGB(235, 240, 255)

type ConsoleSpec = {
	station: string,
	-- Position relative to the room centre (X, Z). The console faces the centre.
	at: Vector2,
}

type RoomSpec = {
	name: string,
	center: Vector2,
	size: Vector2,
	height: number,
	air: boolean,
	accent: Color3,
	-- Doorway width on each side that has one.
	doors: { north: number?, south: number?, east: number?, west: number? },
	doorHeight: number?,
	consoles: { ConsoleSpec },
}

local Base = {}

-- Part helpers -----------------------------------------------------------------

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.Metal
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function cylinder(
	parent: Instance,
	name: string,
	length: number,
	diameter: number,
	cframe: CFrame,
	color: Color3
): Part
	-- Roblox cylinders run along X; callers rotate as needed.
	local p = part(parent, name, Vector3.new(length, diameter, diameter), cframe, color)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function airZone(parent: Instance, name: string, size: Vector3, cframe: CFrame)
	local zone = part(parent, name, size, cframe, Color3.new(1, 1, 1))
	zone.Transparency = 1
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	zone.CastShadow = false
	CollectionService:AddTag(zone, OxygenConfig.PRESSURISED_TAG)
end

local function surfaceText(target: BasePart, face: Enum.NormalId, text: string, color: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = target

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = color
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Parent = gui
end

local function roofSign(parent: Instance, position: Vector3, text: string, color: Color3)
	local anchor = part(parent, "SignAnchor", Vector3.new(1, 1, 1), CFrame.new(position), color)
	anchor.Transparency = 1
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(220, 40)
	gui.MaxDistance = 260
	gui.LightInfluence = 0
	gui.Parent = anchor

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.4
	label.TextScaled = true
	label.Font = Enum.Font.GothamBlack
	label.Parent = gui
end

-- A straight wall, optionally with a centred doorway. `cframe` sits at the
-- middle of the wall's base, with the wall running along its X axis.
local function wall(
	parent: Instance,
	name: string,
	cframe: CFrame,
	length: number,
	height: number,
	doorWidth: number?,
	doorHeight: number
)
	if not doorWidth then
		part(
			parent,
			name,
			Vector3.new(length, height, WALL),
			cframe * CFrame.new(0, height / 2, 0),
			COLOR_HULL
		)
		return
	end
	local side = (length - doorWidth) / 2
	local offset = doorWidth / 2 + side / 2
	for _, sign in { -1, 1 } do
		part(
			parent,
			name,
			Vector3.new(side, height, WALL),
			cframe * CFrame.new(sign * offset, height / 2, 0),
			COLOR_HULL
		)
	end
	local lintel = height - doorHeight
	if lintel > 0 then
		part(
			parent,
			`{name}AboveDoor`,
			Vector3.new(doorWidth, lintel, WALL),
			cframe * CFrame.new(0, doorHeight + lintel / 2, 0),
			COLOR_HULL
		)
	end
end

local function ceilingLight(parent: Instance, position: Vector3, range: number)
	local panel = part(
		parent,
		"CeilingLight",
		Vector3.new(6, 0.2, 2),
		CFrame.new(position),
		COLOR_LIGHT,
		Enum.Material.Neon
	)
	panel.CastShadow = false
	local light = Instance.new("PointLight")
	light.Range = range
	light.Brightness = 1.2
	light.Color = COLOR_LIGHT
	light.Shadows = true
	light.Parent = panel
end

-- Consoles ---------------------------------------------------------------------

local function console(
	parent: Instance,
	stationId: string,
	position: Vector3,
	facing: Vector3,
	accent: Color3
)
	local def, stepIndex = DailyTasks.forStation(stationId)
	local model = Instance.new("Model")
	model.Name = `Console_{stationId}`
	model.Parent = parent

	local look = Vector3.new(facing.X, position.Y, facing.Z)
	local base = CFrame.lookAt(position, look)

	-- The tagged body. Its Front face (-Z) looks at `facing`.
	local body =
		part(model, "Body", Vector3.new(4, 3.5, 2), base * CFrame.new(0, 1.75, 0), COLOR_CONSOLE)
	body:SetAttribute(TaskConfig.STATION_ID_ATTRIBUTE, stationId)
	CollectionService:AddTag(body, TaskConfig.STATION_TAG)

	local screen = part(
		model,
		"Screen",
		Vector3.new(3.4, 0.15, 1.6),
		base * CFrame.new(0, 3.9, -0.1) * CFrame.Angles(math.rad(35), 0, 0),
		accent,
		Enum.Material.Neon
	)
	screen.CastShadow = false
	if def and stepIndex then
		surfaceText(body, Enum.NormalId.Front, def.steps[stepIndex].action, Color3.new(1, 1, 1))
	end
	return body
end

-- Rooms and corridors --------------------------------------------------------------

local function room(parent: Instance, spec: RoomSpec)
	local model = Instance.new("Model")
	model.Name = (spec.name:gsub("%s", ""))
	model.Parent = parent

	local cx, cz = spec.center.X, spec.center.Y
	local w, d, h = spec.size.X, spec.size.Y, spec.height
	local doorHeight = spec.doorHeight or DOOR_HEIGHT
	local outerW, outerD = w + WALL * 2, d + WALL * 2

	part(
		model,
		"Floor",
		Vector3.new(outerW, FLOOR_TOP + 1, outerD),
		CFrame.new(cx, FLOOR_TOP / 2 - 0.5, cz),
		COLOR_FLOOR,
		Enum.Material.DiamondPlate
	)

	local y = FLOOR_TOP
	wall(
		model,
		"NorthWall",
		CFrame.new(cx, y, cz - d / 2 - WALL / 2),
		outerW,
		h,
		spec.doors.north,
		doorHeight
	)
	wall(
		model,
		"SouthWall",
		CFrame.new(cx, y, cz + d / 2 + WALL / 2),
		outerW,
		h,
		spec.doors.south,
		doorHeight
	)
	local turn = CFrame.Angles(0, math.rad(90), 0)
	wall(
		model,
		"EastWall",
		CFrame.new(cx + w / 2 + WALL / 2, y, cz) * turn,
		d,
		h,
		spec.doors.east,
		doorHeight
	)
	wall(
		model,
		"WestWall",
		CFrame.new(cx - w / 2 - WALL / 2, y, cz) * turn,
		d,
		h,
		spec.doors.west,
		doorHeight
	)

	-- Roof with a coloured band so modules are easy to tell apart.
	local roofY = y + h
	part(model, "Roof", Vector3.new(outerW, 1, outerD), CFrame.new(cx, roofY + 0.5, cz), COLOR_HULL)
	part(
		model,
		"RoofBand",
		Vector3.new(outerW + 0.4, 0.6, outerD + 0.4),
		CFrame.new(cx, roofY - 0.3, cz),
		spec.accent,
		Enum.Material.SmoothPlastic
	)
	part(
		model,
		"RoofHatch",
		Vector3.new(w * 0.5, 1.2, d * 0.5),
		CFrame.new(cx, roofY + 1.6, cz),
		COLOR_TRIM
	)

	-- Lights: one per ~16 studs of room.
	local countX = math.max(1, math.floor(w / 16))
	local countZ = math.max(1, math.floor(d / 16))
	for i = 1, countX do
		for j = 1, countZ do
			local lx = cx - w / 2 + (i - 0.5) * w / countX
			local lz = cz - d / 2 + (j - 0.5) * d / countZ
			ceilingLight(model, Vector3.new(lx, roofY - 0.2, lz), 26)
		end
	end

	if spec.air then
		airZone(model, "PressurisedArea", Vector3.new(w, h, d), CFrame.new(cx, y + h / 2, cz))
	end

	roofSign(
		model,
		Vector3.new(cx, roofY + 6, cz),
		if spec.air then spec.name:upper() else `{spec.name:upper()} · NO AIR`,
		spec.accent
	)

	local center = Vector3.new(cx, FLOOR_TOP, cz)
	for _, c in spec.consoles do
		console(
			model,
			c.station,
			Vector3.new(cx + c.at.X, FLOOR_TOP, cz + c.at.Y),
			center,
			spec.accent
		)
	end
	return model
end

-- A straight corridor between two points on the ground (along X or Z).
local function corridor(parent: Instance, name: string, from: Vector2, to: Vector2)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local length = (to - from).Magnitude
	local mid = (from + to) / 2
	local alongX = math.abs(to.X - from.X) > math.abs(to.Y - from.Y)
	local turn = if alongX then CFrame.identity else CFrame.Angles(0, math.rad(90), 0)
	local base = CFrame.new(mid.X, FLOOR_TOP, mid.Y) * turn

	local w, h = CORRIDOR_WIDTH, CORRIDOR_HEIGHT
	part(
		model,
		"Floor",
		Vector3.new(length, FLOOR_TOP + 1, w + WALL * 2),
		base * CFrame.new(0, -FLOOR_TOP / 2 - 0.5, 0),
		COLOR_FLOOR,
		Enum.Material.DiamondPlate
	)
	for _, sign in { -1, 1 } do
		part(
			model,
			"Wall",
			Vector3.new(length, h, WALL),
			base * CFrame.new(0, h / 2, sign * (w / 2 + WALL / 2)),
			COLOR_HULL
		)
		-- A strip of window along each side.
		local window = part(
			model,
			"Window",
			Vector3.new(length - 4, 2, WALL + 0.1),
			base * CFrame.new(0, 6, sign * (w / 2 + WALL / 2)),
			Color3.fromRGB(150, 130, 200),
			Enum.Material.Glass
		)
		window.Transparency = 0.4
	end
	part(
		model,
		"Roof",
		Vector3.new(length, 1, w + WALL * 2),
		base * CFrame.new(0, h + 0.5, 0),
		COLOR_HULL
	)

	local lights = math.max(1, math.floor(length / 20))
	for i = 1, lights do
		local offset = -length / 2 + (i - 0.5) * length / lights
		ceilingLight(model, (base * CFrame.new(offset, h - 0.2, 0)).Position, 20)
	end

	-- The air box reaches a little into the rooms at each end so walking
	-- through a doorway never counts as being outside.
	airZone(model, "PressurisedArea", Vector3.new(length + 4, h, w), base * CFrame.new(0, h / 2, 0))
end

-- Outdoor sites --------------------------------------------------------------------

local function oxygenStation(parent: Instance, position: Vector3)
	local station = part(
		parent,
		"OxygenStation",
		Vector3.new(3, 6, 3),
		CFrame.new(position + Vector3.new(0, 3, 0)),
		Color3.fromRGB(60, 200, 120)
	)
	surfaceText(station, Enum.NormalId.Front, "O2", Color3.new(1, 1, 1))
	surfaceText(station, Enum.NormalId.Back, "O2", Color3.new(1, 1, 1))
	local glow = part(
		parent,
		"OxygenStationLight",
		Vector3.new(3.2, 0.6, 3.2),
		CFrame.new(position + Vector3.new(0, 6.3, 0)),
		Color3.fromRGB(60, 200, 120),
		Enum.Material.Neon
	)
	glow.CastShadow = false
	CollectionService:AddTag(station, OxygenConfig.REFILL_STATION_TAG)
end

local function solarField(parent: Instance, center: Vector3)
	local model = Instance.new("Model")
	model.Name = "SolarField"
	model.Parent = parent
	for row = -1, 1 do
		for col = -2, 1 do
			local pos = center + Vector3.new(col * 14 + 7, 0, row * 14)
			part(
				model,
				"Post",
				Vector3.new(0.6, 4, 0.6),
				CFrame.new(pos + Vector3.new(0, 2, 0)),
				COLOR_TRIM
			)
			local panel = part(
				model,
				"Panel",
				Vector3.new(11, 0.3, 7),
				CFrame.new(pos + Vector3.new(0, 4.3, 0)) * CFrame.Angles(math.rad(-25), 0, 0),
				Color3.fromRGB(28, 36, 86),
				Enum.Material.Glass
			)
			panel.Reflectance = 0.3
		end
	end
	-- At the north end, facing the path in from the airlock.
	console(
		model,
		"EX_Solar",
		center + Vector3.new(0, 0, -26),
		center + Vector3.new(0, 0, -100),
		Color3.fromRGB(255, 200, 80)
	)
	roofSign(model, center + Vector3.new(0, 14, 0), "SOLAR FIELD", Color3.fromRGB(255, 200, 80))
end

local function commsMast(parent: Instance, center: Vector3)
	local model = Instance.new("Model")
	model.Name = "CommsMast"
	model.Parent = parent
	local up = CFrame.Angles(0, 0, math.rad(90))
	part(
		model,
		"Pad",
		Vector3.new(16, 1, 16),
		CFrame.new(center + Vector3.new(0, 0.5, 0)),
		COLOR_FLOOR,
		Enum.Material.Concrete
	)
	cylinder(model, "Mast", 24, 1.6, CFrame.new(center + Vector3.new(0, 13, 0)) * up, COLOR_HULL)
	-- The dish: a wide, shallow disc tilted to the sky, plus its receiver.
	local dishCFrame = CFrame.new(center + Vector3.new(0, 25, 0))
		* CFrame.Angles(0, math.rad(40), 0)
		* CFrame.Angles(math.rad(-50), 0, 0)
	cylinder(model, "Dish", 1, 16, dishCFrame * CFrame.Angles(0, math.rad(90), 0), COLOR_HULL)
	cylinder(
		model,
		"Feed",
		6,
		0.5,
		dishCFrame * CFrame.new(0, 0, -3) * CFrame.Angles(0, math.rad(90), 0),
		COLOR_TRIM
	)
	local beacon = part(
		model,
		"Beacon",
		Vector3.new(1, 1, 1),
		dishCFrame * CFrame.new(0, 0, -6),
		Color3.fromRGB(255, 80, 80),
		Enum.Material.Neon
	)
	beacon.Shape = Enum.PartType.Ball
	console(
		model,
		"EX_CommsDish",
		center + Vector3.new(0, 1, 9),
		center,
		Color3.fromRGB(120, 200, 255)
	)
	roofSign(model, center + Vector3.new(0, 34, 0), "COMMS MAST", Color3.fromRGB(120, 200, 255))
end

local function drillSite(parent: Instance, center: Vector3)
	local model = Instance.new("Model")
	model.Name = "DrillSite"
	model.Parent = parent
	local accent = Color3.fromRGB(255, 150, 60)
	part(
		model,
		"Pad",
		Vector3.new(18, 1, 18),
		CFrame.new(center + Vector3.new(0, 0.5, 0)),
		COLOR_FLOOR,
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
		local length = (top - foot).Magnitude
		part(
			model,
			"Leg",
			Vector3.new(0.8, 0.8, length),
			CFrame.lookAt((foot + top) / 2, top),
			accent
		)
	end
	part(
		model,
		"Head",
		Vector3.new(3, 3, 3),
		CFrame.new(center + Vector3.new(0, 20, 0)),
		COLOR_TRIM
	)
	cylinder(
		model,
		"Pipe",
		20,
		1,
		CFrame.new(center + Vector3.new(0, 10, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		COLOR_HULL
	)
	console(model, "EX_Drill", center + Vector3.new(0, 1, 11), center, accent)
	roofSign(model, center + Vector3.new(0, 26, 0), "DRILL SITE", accent)
end

local function rover(parent: Instance, position: Vector3)
	local model = Instance.new("Model")
	model.Name = "Rover"
	model.Parent = parent
	local body = Color3.fromRGB(230, 230, 236)
	part(
		model,
		"Chassis",
		Vector3.new(8, 1.5, 14),
		CFrame.new(position + Vector3.new(0, 3, 0)),
		body
	)
	part(model, "Cabin", Vector3.new(7, 4, 6), CFrame.new(position + Vector3.new(0, 5.5, -3)), body)
	local glass = part(
		model,
		"Windshield",
		Vector3.new(6.6, 2.4, 0.3),
		CFrame.new(position + Vector3.new(0, 6, -6.1)),
		Color3.fromRGB(120, 100, 170),
		Enum.Material.Glass
	)
	glass.Transparency = 0.3
	for _, x in { -4.6, 4.6 } do
		for _, z in { -4.5, 4.5 } do
			cylinder(
				model,
				"Wheel",
				1.6,
				4,
				CFrame.new(position + Vector3.new(x, 2, z)),
				COLOR_TRIM
			)
		end
	end
end

-- Building it all ------------------------------------------------------------------

local ROOMS: { RoomSpec } = {
	{
		name = "Hab",
		center = Vector2.new(0, 0),
		size = Vector2.new(44, 44),
		height = 16,
		air = true,
		accent = Color3.fromRGB(110, 170, 255),
		doors = {
			north = CORRIDOR_WIDTH,
			south = CORRIDOR_WIDTH,
			east = CORRIDOR_WIDTH,
			west = CORRIDOR_WIDTH,
		},
		consoles = { { station = "HB_Recycler", at = Vector2.new(-16, -16) } },
	},
	{
		name = "Command",
		center = Vector2.new(0, -90),
		size = Vector2.new(40, 30),
		height = 14,
		air = true,
		accent = Color3.fromRGB(120, 200, 255),
		doors = { south = CORRIDOR_WIDTH },
		consoles = {
			{ station = "CM_Report", at = Vector2.new(-8, -12) },
			{ station = "CM_Uplink", at = Vector2.new(8, -12) },
		},
	},
	{
		name = "Life Support",
		center = Vector2.new(95, 0),
		size = Vector2.new(34, 34),
		height = 14,
		air = true,
		accent = Color3.fromRGB(80, 220, 160),
		doors = { west = CORRIDOR_WIDTH, north = CORRIDOR_WIDTH },
		consoles = {
			{ station = "LS_Scrubber", at = Vector2.new(14, -7) },
			{ station = "LS_O2Filter", at = Vector2.new(14, 7) },
		},
	},
	{
		name = "Med Lab",
		center = Vector2.new(95, -90),
		size = Vector2.new(34, 30),
		height = 14,
		air = true,
		accent = Color3.fromRGB(255, 120, 150),
		doors = { south = CORRIDOR_WIDTH },
		consoles = {
			{ station = "ML_Cabinet", at = Vector2.new(-8, -12) },
			{ station = "ML_Analyser", at = Vector2.new(8, -12) },
		},
	},
	{
		name = "Power Room",
		center = Vector2.new(-95, 0),
		size = Vector2.new(34, 34),
		height = 14,
		air = true,
		accent = Color3.fromRGB(255, 210, 80),
		doors = { east = CORRIDOR_WIDTH, south = CORRIDOR_WIDTH },
		consoles = {
			{ station = "PW_Conduits", at = Vector2.new(-14, -7) },
			{ station = "PW_Coolant", at = Vector2.new(-14, 7) },
		},
	},
	{
		name = "Rover Bay",
		center = Vector2.new(-95, 95),
		size = Vector2.new(44, 40),
		height = 16,
		air = false,
		accent = Color3.fromRGB(255, 150, 60),
		doors = { north = CORRIDOR_WIDTH, south = 26 },
		doorHeight = 13,
		consoles = {
			{ station = "RB_Charger", at = Vector2.new(-19, -10) },
			{ station = "RB_Rover", at = Vector2.new(9, 4) },
		},
	},
	{
		name = "Airlock",
		center = Vector2.new(0, 80),
		size = Vector2.new(20, 20),
		height = 12,
		air = false,
		accent = Color3.fromRGB(255, 90, 90),
		doors = { north = CORRIDOR_WIDTH, south = 8 },
		consoles = { { station = "AL_Seals", at = Vector2.new(-7.5, 0) } },
	},
}

-- Corridors run between the room walls they join.
local CORRIDORS = {
	{ name = "Corridor_Hab_Command", from = Vector2.new(0, -23), to = Vector2.new(0, -74) },
	{ name = "Corridor_Hab_LifeSupport", from = Vector2.new(23, 0), to = Vector2.new(77, 0) },
	{
		name = "Corridor_LifeSupport_MedLab",
		from = Vector2.new(95, -18),
		to = Vector2.new(95, -74),
	},
	{ name = "Corridor_Hab_Power", from = Vector2.new(-23, 0), to = Vector2.new(-77, 0) },
	{ name = "Corridor_Power_RoverBay", from = Vector2.new(-95, 18), to = Vector2.new(-95, 74) },
	{ name = "Corridor_Hab_Airlock", from = Vector2.new(0, 23), to = Vector2.new(0, 69) },
}

local function habFurniture(parent: Instance)
	-- Bunks along the east wall, a galley table in the middle.
	for i = 0, 2 do
		local z = -12 + i * 12
		part(parent, "Bunk", Vector3.new(4, 1, 9), CFrame.new(18, FLOOR_TOP + 1.5, z), COLOR_TRIM)
		part(parent, "BunkTop", Vector3.new(4, 1, 9), CFrame.new(18, FLOOR_TOP + 6, z), COLOR_TRIM)
		part(
			parent,
			"Mattress",
			Vector3.new(3.6, 0.6, 8.4),
			CFrame.new(18, FLOOR_TOP + 2.3, z),
			Color3.fromRGB(110, 170, 255),
			Enum.Material.Fabric
		)
	end
	part(
		parent,
		"GalleyTable",
		Vector3.new(10, 0.5, 5),
		CFrame.new(-6, FLOOR_TOP + 3, 10),
		COLOR_HULL
	)
	part(parent, "TableLeg", Vector3.new(1, 3, 1), CFrame.new(-6, FLOOR_TOP + 1.5, 10), COLOR_TRIM)
end

-- Builds the whole base under workspace.PlanetBase and returns it.
function Base.build(): Model
	local model = Instance.new("Model")
	model.Name = "PlanetBase"

	for _, spec in ROOMS do
		local built = room(model, spec)
		if spec.name == "Hab" then
			habFurniture(built)
		elseif spec.name == "Rover Bay" then
			rover(built, Vector3.new(-95 + 2, FLOOR_TOP, 95 + 6))
		end
	end
	for _, c in CORRIDORS do
		corridor(model, c.name, c.from, c.to)
	end

	local sites = Config.World.SITES
	solarField(model, Vector3.new(sites.SolarField.X, 0, sites.SolarField.Y))
	commsMast(model, Vector3.new(sites.CommsMast.X, 0, sites.CommsMast.Y))
	drillSite(model, Vector3.new(sites.DrillSite.X, 0, sites.DrillSite.Y))

	-- Refill points outside: just past the airlock and at each work site.
	oxygenStation(model, Vector3.new(10, 0, 100))
	oxygenStation(model, Vector3.new(sites.SolarField.X - 20, 0, sites.SolarField.Y - 30))
	oxygenStation(model, Vector3.new(sites.CommsMast.X + 14, 0, sites.CommsMast.Y + 14))
	oxygenStation(model, Vector3.new(sites.DrillSite.X - 14, 0, sites.DrillSite.Y - 14))

	-- Spawn in the hab.
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "HabSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(6, 0.4, 6)
	spawn.CFrame = CFrame.new(0, FLOOR_TOP + 0.2, 6)
	spawn.Color = Color3.fromRGB(110, 170, 255)
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.Duration = 0
	spawn.Parent = model

	model.Parent = workspace
	return model
end

return Base
