--!strict
-- Furniture and decorative technology for the domes. None of it does
-- anything yet: it is there so the base looks lived in and full of the kind
-- of kit real crews use (mission consoles, server racks, glove boxes,
-- exercise machines, plant growth chambers, EVA suits).
--
-- Every function takes a CFrame on the floor (the bottom centre of the item)
-- whose LookVector is the side the item faces; a person using it stands in
-- front of it, along the LookVector.
--
-- Parts tagged "BaseSpin" (with a SpinSpeed attribute in degrees per second)
-- turn slowly and parts tagged "BaseBlink" flicker; the client's
-- AmbientController animates both.

local Build = require(script.Parent:WaitForChild("Build"))

local C = Build.COLORS
local SPIN_TAG = "BaseSpin"
local BLINK_TAG = "BaseBlink"

local Decor = {}

local rng = Random.new(77)

local function model(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

local function spin(p: BasePart, speed: number)
	p:SetAttribute("SpinSpeed", speed)
	Build.tag(p, SPIN_TAG)
end

local function blink(p: BasePart)
	Build.tag(p, BLINK_TAG)
end

-- Turns a CFrame around its own up axis.
local function yaw(cf: CFrame, degrees: number): CFrame
	return cf * CFrame.Angles(0, math.rad(degrees), 0)
end

-- Desk with three monitors, a keyboard and a chair.
function Decor.workstation(
	parent: Instance,
	cf: CFrame,
	titles: { string },
	kinds: { Build.ScreenKind },
	accent: Color3
): Model
	local m = model(parent, "Workstation")
	Build.part(
		m,
		"Desk",
		Vector3.new(7.5, 0.3, 3.2),
		cf * CFrame.new(0, 3.1, 0),
		C.graphite,
		Enum.Material.Metal
	)
	Build.neon(m, "DeskEdge", Vector3.new(7.5, 0.08, 0.08), cf * CFrame.new(0, 3.0, -1.6), accent)
	for _, x in { -3.2, 3.2 } do
		Build.part(m, "DeskLeg", Vector3.new(0.4, 2.95, 2.6), cf * CFrame.new(x, 1.48, 0.1), C.hull)
	end
	Build.part(
		m,
		"Keyboard",
		Vector3.new(2.6, 0.1, 0.8),
		cf * CFrame.new(0, 3.3, -0.5),
		C.graphiteLight
	)
	Build.neon(m, "KeyGlow", Vector3.new(2.4, 0.02, 0.6), cf * CFrame.new(0, 3.36, -0.5), accent).Transparency =
		0.5

	-- Monitors: the middle one straight, the outer two angled in.
	for i, x in { -2.6, 0, 2.6 } do
		local angle = if x < 0 then -22 else if x > 0 then 22 else 0
		local mount = yaw(cf * CFrame.new(x * 0.95, 0, 0.9 + math.abs(x) * 0.12), angle)
		Build.part(
			m,
			"Stand",
			Vector3.new(0.3, 1.2, 0.3),
			mount * CFrame.new(0, 3.85, 0.1),
			C.graphite
		)
		Build.part(
			m,
			"Bezel",
			Vector3.new(2.6, 1.6, 0.16),
			mount * CFrame.new(0, 5.1, 0.08),
			C.graphite
		)
		local screen = Build.part(
			m,
			"Screen",
			Vector3.new(2.45, 1.45, 0.05),
			mount * CFrame.new(0, 5.1, -0.02),
			C.screen,
			Enum.Material.SmoothPlastic
		)
		Build.screen(screen, kinds[(i - 1) % #kinds + 1], titles[(i - 1) % #titles + 1], accent)
	end

	-- Chair, facing the desk.
	local seat = cf * CFrame.new(0, 0, -2.8)
	Build.column(m, "ChairPost", seat.Position, 1.6, 0.4, C.graphite)
	Build.part(m, "ChairSeat", Vector3.new(2, 0.4, 2), seat * CFrame.new(0, 1.8, 0), C.hull)
	Build.part(m, "ChairBack", Vector3.new(2, 2.4, 0.3), seat * CFrame.new(0, 3.1, -1), C.hull)
	Build.neon(m, "ChairTrim", Vector3.new(2.02, 0.1, 0.32), seat * CFrame.new(0, 4.25, -1), accent)
	return m
end

-- A tall computer cabinet with rows of status lights.
function Decor.serverRack(parent: Instance, cf: CFrame, accent: Color3): Model
	local m = model(parent, "ServerRack")
	Build.part(
		m,
		"Cabinet",
		Vector3.new(3, 8, 2.6),
		cf * CFrame.new(0, 4, 0),
		C.graphite,
		Enum.Material.Metal
	)
	local glass = Build.part(
		m,
		"Door",
		Vector3.new(2.7, 7.4, 0.1),
		cf * CFrame.new(0, 4, -1.32),
		C.glass,
		Enum.Material.Glass
	)
	glass.Transparency = 0.5
	for row = 0, 9 do
		Build.part(
			m,
			"Unit",
			Vector3.new(2.5, 0.5, 0.1),
			cf * CFrame.new(0, 0.9 + row * 0.7, -1.2),
			C.graphiteLight,
			Enum.Material.Metal
		)
		for col = 0, 3 do
			local led = Build.neon(
				m,
				"Led",
				Vector3.new(0.14, 0.14, 0.05),
				cf * CFrame.new(-1 + col * 0.25, 0.9 + row * 0.7, -1.27),
				if rng:NextNumber() < 0.2 then Color3.fromRGB(255, 180, 60) else accent
			)
			if rng:NextNumber() < 0.35 then
				blink(led)
			end
		end
	end
	Build.neon(m, "TopGlow", Vector3.new(3, 0.1, 2.6), cf * CFrame.new(0, 8.05, 0), accent)
	return m
end

-- A round table projecting a slowly turning hologram of the planet.
function Decor.holoTable(parent: Instance, position: Vector3, accent: Color3): Model
	local m = model(parent, "HoloTable")
	Build.column(m, "Pedestal", position, 3, 4, C.graphite, Enum.Material.Metal)
	Build.disc(m, "Top", position + Vector3.new(0, 3.3, 0), 9, 0.3, C.hull)
	Build.disc(
		m,
		"TopRing",
		position + Vector3.new(0, 3.35, 0),
		8.4,
		0.06,
		Build.glow(accent),
		Enum.Material.Neon
	).CastShadow =
		false
	Build.disc(m, "Emitter", position + Vector3.new(0, 3.42, 0), 7.6, 0.06, C.screen)
	Build.disc(
		m,
		"EmitterGlow",
		position + Vector3.new(0, 3.48, 0),
		3,
		0.06,
		Build.glow(accent),
		Enum.Material.Neon
	).CastShadow =
		false

	local globe = Build.ball(
		m,
		"HoloPlanet",
		4.2,
		position + Vector3.new(0, 7.2, 0),
		Color3.fromRGB(170, 110, 255),
		Enum.Material.ForceField
	)
	Build.ghost(globe)
	globe.CastShadow = false
	spin(globe, 14)
	local core = Build.ball(
		m,
		"HoloCore",
		3.4,
		position + Vector3.new(0, 7.2, 0),
		Build.glow(accent),
		Enum.Material.Neon
	)
	core.Transparency = 0.75
	Build.ghost(core)
	core.CastShadow = false

	local ring = Build.cylinder(
		m,
		"HoloRing",
		0.08,
		7,
		CFrame.new(position + Vector3.new(0, 7.2, 0))
			* CFrame.Angles(0, 0, math.rad(90))
			* CFrame.Angles(math.rad(18), 0, 0),
		Build.glow(accent),
		Enum.Material.Neon
	)
	ring.Transparency = 0.55
	Build.ghost(ring)
	ring.CastShadow = false
	spin(ring, -20)

	local beam = Build.cylinder(
		m,
		"HoloBeam",
		3.4,
		3.8,
		CFrame.new(position + Vector3.new(0, 5.1, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		accent,
		Enum.Material.ForceField
	)
	beam.Transparency = 0.5
	Build.ghost(beam)
	beam.CastShadow = false

	local glow = Build.neon(
		m,
		"HoloLight",
		Vector3.new(0.5, 0.5, 0.5),
		CFrame.new(position + Vector3.new(0, 7.2, 0)),
		accent
	)
	glow.Transparency = 1
	Build.ghost(glow)
	Build.pointLight(glow, 14, 1.4, accent)
	return m
end

-- A science bench: a microscope, a rack of glowing sample tubes and a
-- sealed glove box.
function Decor.labBench(parent: Instance, cf: CFrame, accent: Color3): Model
	local m = model(parent, "LabBench")
	Build.part(m, "Bench", Vector3.new(9, 3, 3), cf * CFrame.new(0, 1.5, 0), C.hull)
	Build.part(
		m,
		"Top",
		Vector3.new(9.2, 0.25, 3.2),
		cf * CFrame.new(0, 3.12, 0),
		C.graphite,
		Enum.Material.Marble
	)

	-- Microscope.
	local scope = cf * CFrame.new(-3, 3.25, 0.2)
	Build.part(m, "ScopeBase", Vector3.new(1.2, 0.3, 1.4), scope * CFrame.new(0, 0.15, 0), C.hull)
	Build.part(
		m,
		"ScopeArm",
		Vector3.new(0.35, 1.8, 0.35),
		scope * CFrame.new(0, 1.1, 0.45),
		C.hull
	)
	Build.part(
		m,
		"ScopeHead",
		Vector3.new(0.5, 0.5, 1.1),
		scope * CFrame.new(0, 2, 0.1) * CFrame.Angles(math.rad(30), 0, 0),
		C.graphite
	)
	Build.part(
		m,
		"ScopeStage",
		Vector3.new(0.9, 0.1, 0.9),
		scope * CFrame.new(0, 0.9, -0.1),
		C.graphite
	)

	-- Sample tubes in a rack.
	local tubeColors = {
		Color3.fromRGB(120, 255, 200),
		Color3.fromRGB(255, 110, 200),
		Color3.fromRGB(90, 200, 255),
		Color3.fromRGB(255, 210, 90),
	}
	Build.part(
		m,
		"TubeRack",
		Vector3.new(2.4, 0.4, 0.8),
		cf * CFrame.new(-0.6, 3.45, 0.6),
		C.graphiteLight
	)
	for i = 0, 5 do
		local base = (cf * CFrame.new(-1.6 + i * 0.4, 3.45, 0.6)).Position
		local tube = Build.column(m, "Tube", base, 1.1, 0.25, C.glass, Enum.Material.Glass)
		tube.Transparency = 0.4
		Build.column(
			m,
			"Sample",
			base,
			0.7,
			0.18,
			tubeColors[i % #tubeColors + 1],
			Enum.Material.Neon
		).CastShadow =
			false
	end

	-- Glove box.
	local box = cf * CFrame.new(2.6, 3.25, 0.1)
	local shell = Build.part(
		m,
		"GloveBox",
		Vector3.new(3.4, 2.4, 2.4),
		box * CFrame.new(0, 1.2, 0),
		C.glass,
		Enum.Material.Glass
	)
	shell.Transparency = 0.55
	Build.part(m, "GloveBoxFrame", Vector3.new(3.6, 0.2, 2.6), box * CFrame.new(0, 2.45, 0), C.hull)
	for _, x in { -0.8, 0.8 } do
		Build.cylinder(
			m,
			"GlovePort",
			0.2,
			0.9,
			box * CFrame.new(x, 1.1, -1.22) * CFrame.Angles(0, math.rad(90), 0),
			C.graphite
		)
	end
	Build.neon(
		m,
		"GloveBoxLight",
		Vector3.new(3, 0.08, 0.1),
		box * CFrame.new(0, 2.3, -1.1),
		accent
	)
	return m
end

-- A large wall display in a graphite bezel.
function Decor.bigScreen(
	parent: Instance,
	cf: CFrame,
	width: number,
	height: number,
	title: string,
	kind: Build.ScreenKind,
	accent: Color3
): Model
	local m = model(parent, "BigScreen")
	Build.part(
		m,
		"Bezel",
		Vector3.new(width + 0.6, height + 0.6, 0.3),
		cf * CFrame.new(0, 0, 0.15),
		C.graphite
	)
	local screen = Build.part(
		m,
		"Screen",
		Vector3.new(width, height, 0.05),
		cf * CFrame.new(0, 0, -0.03),
		C.screen
	)
	Build.screen(screen, kind, title, accent)
	Build.neon(
		m,
		"Underglow",
		Vector3.new(width, 0.1, 0.1),
		cf * CFrame.new(0, -height / 2 - 0.4, 0),
		accent
	)
	return m
end

-- A potted plant: white pot, a ring of leaves and a few taller fronds.
function Decor.plant(parent: Instance, position: Vector3, scale: number?): Model
	local s = scale or 1
	local m = model(parent, "Plant")
	Build.column(m, "Pot", position, 1.6 * s, 1.8 * s, C.hull)
	Build.disc(m, "PotRim", position + Vector3.new(0, 1.62 * s, 0), 1.9 * s, 0.12, C.graphite)
	Build.disc(
		m,
		"Soil",
		position + Vector3.new(0, 1.55 * s, 0),
		1.6 * s,
		0.1,
		Color3.fromRGB(60, 44, 34),
		Enum.Material.Ground
	)
	local leaves = 7
	local turn = rng:NextNumber(0, 360)
	for i = 1, leaves do
		local angle = turn + i * 360 / leaves
		local tilt = rng:NextNumber(28, 52)
		local length = rng:NextNumber(1.6, 2.6) * s
		local leaf = Build.part(
			m,
			"Leaf",
			Vector3.new(0.7 * s, 0.08, length),
			CFrame.new(position + Vector3.new(0, 1.6 * s, 0))
				* CFrame.Angles(0, math.rad(angle), 0)
				* CFrame.Angles(math.rad(tilt), 0, 0)
				* CFrame.new(0, 0, -length / 2),
			if i % 2 == 0 then C.leaf else C.leafDark,
			Enum.Material.LeafyGrass
		)
		Build.ghost(leaf)
	end
	local bush = Build.ball(
		m,
		"Bush",
		1.5 * s,
		position + Vector3.new(0, 2.3 * s, 0),
		C.leafDark,
		Enum.Material.LeafyGrass
	)
	Build.ghost(bush)
	return m
end

-- A low modular sofa with a glowing kick strip.
function Decor.sofa(parent: Instance, cf: CFrame, length: number, color: Color3): Model
	local m = model(parent, "Sofa")
	Build.part(m, "Base", Vector3.new(length, 1.2, 3), cf * CFrame.new(0, 0.8, 0), C.hull)
	Build.neon(
		m,
		"Kick",
		Vector3.new(length - 0.4, 0.1, 0.1),
		cf * CFrame.new(0, 0.25, -1.4),
		C.mint
	)
	Build.part(
		m,
		"Back",
		Vector3.new(length, 2.4, 0.8),
		cf * CFrame.new(0, 2, 1.1),
		color,
		Enum.Material.Fabric
	)
	local seats = math.max(1, math.floor(length / 3))
	for i = 1, seats do
		local x = -length / 2 + (i - 0.5) * length / seats
		Build.part(
			m,
			"Cushion",
			Vector3.new(length / seats - 0.2, 0.6, 2.2),
			cf * CFrame.new(x, 1.7, -0.3),
			color,
			Enum.Material.Fabric
		)
	end
	for _, side in { -1, 1 } do
		Build.part(
			m,
			"Arm",
			Vector3.new(0.6, 1.6, 3),
			cf * CFrame.new(side * (length / 2 + 0.3), 1.6, 0),
			C.hull
		)
	end
	return m
end

function Decor.coffeeTable(parent: Instance, position: Vector3): Model
	local m = model(parent, "CoffeeTable")
	Build.column(m, "Stem", position, 1.4, 1, C.graphite)
	Build.disc(m, "Top", position + Vector3.new(0, 1.6, 0), 5, 0.25, C.glass, Enum.Material.Glass).Transparency =
		0.3
	Build.disc(
		m,
		"Rim",
		position + Vector3.new(0, 1.42, 0),
		5.1,
		0.08,
		Build.glow(C.mint),
		Enum.Material.Neon
	).CastShadow =
		false
	return m
end

-- A treadmill with a harness frame, like the one crews run on in orbit.
function Decor.treadmill(parent: Instance, cf: CFrame): Model
	local m = model(parent, "Treadmill")
	Build.part(m, "Deck", Vector3.new(3, 0.8, 7), cf * CFrame.new(0, 0.4, 0), C.graphite)
	Build.part(
		m,
		"Belt",
		Vector3.new(2.4, 0.06, 6.4),
		cf * CFrame.new(0, 0.83, 0),
		Color3.fromRGB(24, 24, 28),
		Enum.Material.Rubber
	)
	for _, x in { -1.4, 1.4 } do
		Build.part(m, "Post", Vector3.new(0.3, 4.5, 0.3), cf * CFrame.new(x, 3, -3), C.hull)
	end
	Build.part(m, "Bar", Vector3.new(3.1, 0.3, 0.3), cf * CFrame.new(0, 5.2, -3), C.hull)
	local panel = Build.part(
		m,
		"Panel",
		Vector3.new(2, 1.2, 0.1),
		cf * CFrame.new(0, 4.4, -3.2) * CFrame.Angles(math.rad(-20), math.rad(180), 0),
		C.screen
	)
	Build.screen(panel, "wave", "HEART RATE", C.mint)
	return m
end

-- An exercise bike with no seat post (crews strap in).
function Decor.bike(parent: Instance, cf: CFrame): Model
	local m = model(parent, "ExerciseBike")
	Build.part(m, "Base", Vector3.new(2, 0.4, 4.5), cf * CFrame.new(0, 0.2, 0), C.graphite)
	Build.cylinder(m, "Flywheel", 0.5, 2.6, cf * CFrame.new(0, 1.7, -1.2), C.hull)
	Build.neon(
		m,
		"FlywheelGlow",
		Vector3.new(0.52, 0.4, 0.4),
		cf * CFrame.new(0, 1.7, -1.2),
		C.cyan
	)
	Build.part(m, "Column", Vector3.new(0.4, 3, 0.4), cf * CFrame.new(0, 1.7, 0.8), C.hull)
	Build.part(m, "Seat", Vector3.new(1.2, 0.3, 1.6), cf * CFrame.new(0, 3.3, 1), C.graphite)
	Build.part(m, "Bars", Vector3.new(2, 0.25, 0.25), cf * CFrame.new(0, 3.8, -1.6), C.hull)
	return m
end

-- A crew sleeping pod: a white capsule with a curtain and reading light.
function Decor.sleepPod(parent: Instance, cf: CFrame, accent: Color3): Model
	local m = model(parent, "SleepPod")
	Build.part(m, "Shell", Vector3.new(5, 7, 0.4), cf * CFrame.new(0, 3.5, 1.4), C.hull)
	for _, side in { -1, 1 } do
		Build.part(m, "Side", Vector3.new(0.4, 7, 3.2), cf * CFrame.new(side * 2.5, 3.5, 0), C.hull)
	end
	Build.part(m, "Roof", Vector3.new(5.4, 0.4, 3.2), cf * CFrame.new(0, 7.2, 0), C.hull)
	Build.part(
		m,
		"Bed",
		Vector3.new(4.6, 0.8, 2.6),
		cf * CFrame.new(0, 1.4, 0),
		accent,
		Enum.Material.Fabric
	)
	Build.part(
		m,
		"Pillow",
		Vector3.new(1.2, 0.4, 1.8),
		cf * CFrame.new(-1.6, 2, 0.1),
		C.hull,
		Enum.Material.Fabric
	)
	local lamp = Build.neon(
		m,
		"ReadingLight",
		Vector3.new(1.4, 0.1, 0.3),
		cf * CFrame.new(0, 6.9, 0.8),
		C.lightWarm
	)
	Build.pointLight(lamp, 7, 0.7, C.lightWarm)
	local curtain = Build.part(
		m,
		"Curtain",
		Vector3.new(2.2, 6.4, 0.1),
		cf * CFrame.new(1.3, 3.6, -1.6),
		Color3.fromRGB(180, 186, 200),
		Enum.Material.Fabric
	)
	curtain.Transparency = 0.15
	return m
end

-- A galley counter with a food rehydration unit and a warmer.
function Decor.galley(parent: Instance, cf: CFrame): Model
	local m = model(parent, "Galley")
	Build.part(m, "Counter", Vector3.new(12, 3.2, 2.8), cf * CFrame.new(0, 1.6, 0), C.hull)
	Build.part(
		m,
		"Top",
		Vector3.new(12.2, 0.25, 3),
		cf * CFrame.new(0, 3.3, 0),
		C.graphite,
		Enum.Material.Marble
	)
	Build.neon(m, "Kick", Vector3.new(11.6, 0.1, 0.1), cf * CFrame.new(0, 0.2, -1.4), C.mint)
	-- Rehydration unit.
	Build.part(
		m,
		"Rehydrator",
		Vector3.new(2, 2.6, 1.6),
		cf * CFrame.new(-3.5, 4.7, 0.4),
		C.hullShade
	)
	local readout = Build.part(
		m,
		"Readout",
		Vector3.new(1.4, 0.8, 0.05),
		cf * CFrame.new(-3.5, 5.3, -0.42),
		C.screen
	)
	Build.screen(readout, "text", "WATER 96%", C.cyan)
	Build.part(
		m,
		"Nozzle",
		Vector3.new(0.3, 0.6, 0.3),
		cf * CFrame.new(-3.5, 3.9, -0.3),
		C.graphite
	)
	-- Food warmer (a small oven with a glowing window).
	Build.part(m, "Warmer", Vector3.new(2.6, 1.8, 1.8), cf * CFrame.new(0, 4.35, 0.3), C.graphite)
	Build.neon(
		m,
		"WarmerWindow",
		Vector3.new(1.8, 0.9, 0.05),
		cf * CFrame.new(0, 4.4, -0.62),
		Color3.fromRGB(255, 160, 80)
	).Transparency =
		0.3
	-- Pouches on a shelf.
	Build.part(m, "Shelf", Vector3.new(4, 0.2, 1.2), cf * CFrame.new(3.6, 6.2, 0.8), C.hull)
	for i = 0, 4 do
		Build.part(
			m,
			"Pouch",
			Vector3.new(0.6, 0.9, 0.2),
			cf * CFrame.new(2.2 + i * 0.7, 6.75, 0.8),
			if i % 2 == 0 then Color3.fromRGB(240, 170, 80) else Color3.fromRGB(120, 200, 140),
			Enum.Material.Foil
		)
	end
	return m
end

-- A medical bed with a monitor arm.
function Decor.medBed(parent: Instance, cf: CFrame): Model
	local m = model(parent, "MedBed")
	Build.part(m, "Base", Vector3.new(3, 2.2, 7), cf * CFrame.new(0, 1.1, 0), C.hull)
	Build.part(
		m,
		"Mattress",
		Vector3.new(2.8, 0.5, 6.6),
		cf * CFrame.new(0, 2.45, 0),
		C.hullShade,
		Enum.Material.Fabric
	)
	Build.neon(
		m,
		"Glow",
		Vector3.new(3.02, 0.1, 6.6),
		cf * CFrame.new(0, 0.4, 0),
		Color3.fromRGB(255, 120, 150)
	)
	Build.part(m, "ArmPost", Vector3.new(0.3, 5, 0.3), cf * CFrame.new(2, 2.5, 3.2), C.graphite)
	local screen = Build.part(
		m,
		"Monitor",
		Vector3.new(2.2, 1.4, 0.1),
		cf * CFrame.new(1.2, 5.2, 3.2) * CFrame.Angles(0, math.rad(200), 0),
		C.screen
	)
	Build.screen(screen, "wave", "VITALS", Color3.fromRGB(255, 120, 150))
	return m
end

-- A growth chamber: three shelves of leafy plants under pink grow lights.
function Decor.hydroRack(parent: Instance, cf: CFrame, length: number): Model
	local m = model(parent, "HydroRack")
	local shelves = 3
	for _, x in { -length / 2, length / 2 } do
		Build.part(m, "Upright", Vector3.new(0.4, 8, 2.6), cf * CFrame.new(x, 4, 0), C.hull)
	end
	for s = 0, shelves - 1 do
		local y = 0.8 + s * 2.5
		Build.part(m, "Tray", Vector3.new(length, 0.35, 2.4), cf * CFrame.new(0, y, 0), C.hull)
		Build.part(
			m,
			"Water",
			Vector3.new(length - 0.4, 0.05, 2.1),
			cf * CFrame.new(0, y + 0.2, 0),
			Color3.fromRGB(90, 180, 200),
			Enum.Material.Glass
		).Transparency =
			0.3
		local grow = Build.neon(
			m,
			"GrowLight",
			Vector3.new(length - 0.4, 0.12, 0.6),
			cf * CFrame.new(0, y + 2.2, 0),
			Color3.fromRGB(255, 90, 210)
		)
		if s == 1 then
			Build.pointLight(grow, 8, 0.8, Color3.fromRGB(255, 120, 220))
		end
		local count = math.floor(length / 1.1)
		for i = 1, count do
			local x = -length / 2 + (i - 0.5) * length / count
			for _, z in { -0.55, 0.55 } do
				local height = rng:NextNumber(0.5, 1.1)
				local leaf = Build.part(
					m,
					"Seedling",
					Vector3.new(0.7, height, 0.7),
					cf
						* CFrame.new(x, y + 0.2 + height / 2, z)
						* CFrame.Angles(0, math.rad(rng:NextNumber(0, 90)), 0),
					if (i + s) % 3 == 0 then Color3.fromRGB(150, 70, 140) else C.leaf,
					Enum.Material.LeafyGrass
				)
				Build.ghost(leaf)
			end
		end
	end
	return m
end

-- A tree in a round planter: the bio dome's centrepiece.
function Decor.tree(parent: Instance, position: Vector3): Model
	local m = model(parent, "Tree")
	Build.column(m, "Planter", position, 1.8, 12, C.hull)
	Build.disc(m, "PlanterRim", position + Vector3.new(0, 1.85, 0), 12.4, 0.2, C.graphite)
	Build.disc(
		m,
		"PlanterGlow",
		position + Vector3.new(0, 0.25, 0),
		12.3,
		0.1,
		Build.glow(C.mint),
		Enum.Material.Neon
	).CastShadow =
		false
	Build.disc(
		m,
		"Soil",
		position + Vector3.new(0, 1.75, 0),
		11.2,
		0.2,
		Color3.fromRGB(60, 44, 34),
		Enum.Material.Ground
	)
	local trunkColor = Color3.fromRGB(110, 80, 60)
	Build.column(
		m,
		"Trunk",
		position + Vector3.new(0, 1.6, 0),
		9,
		1.6,
		trunkColor,
		Enum.Material.Wood
	)
	for i = 1, 4 do
		local angle = math.rad(i * 90 + 20)
		local from = position + Vector3.new(0, 7 + i * 0.6, 0)
		local to = from + Vector3.new(math.cos(angle) * 4, 2.5, math.sin(angle) * 4)
		Build.beam(m, "Branch", from, to, 0.6, trunkColor, Enum.Material.Wood)
		Build.ball(
			m,
			"Canopy",
			rng:NextNumber(4, 5.5),
			to + Vector3.new(0, 0.8, 0),
			C.leaf,
			Enum.Material.LeafyGrass
		)
	end
	Build.ball(
		m,
		"CanopyTop",
		6.5,
		position + Vector3.new(0, 12.5, 0),
		C.leafDark,
		Enum.Material.LeafyGrass
	)
	for i = 1, 8 do
		local angle = math.rad(i * 45)
		Decor.plant(
			m,
			position + Vector3.new(math.cos(angle) * 4.2, 1.8, math.sin(angle) * 4.2),
			0.55
		)
	end
	return m
end

-- An upright water tank with a glass sight tube and pipes.
function Decor.waterTank(parent: Instance, position: Vector3): Model
	local m = model(parent, "WaterTank")
	Build.column(m, "Tank", position, 7, 4, C.hull)
	Build.column(m, "Band", position + Vector3.new(0, 2, 0), 0.4, 4.1, C.graphite)
	Build.column(m, "Band", position + Vector3.new(0, 5, 0), 0.4, 4.1, C.graphite)
	local sight = Build.column(
		m,
		"Sight",
		position + Vector3.new(0, 1, -2.05),
		5,
		0.5,
		Build.glow(Color3.fromRGB(90, 200, 255)),
		Enum.Material.Neon
	)
	sight.Transparency = 0.3
	sight.CastShadow = false
	Build.disc(m, "Lid", position + Vector3.new(0, 7.3, 0), 3.4, 0.3, C.graphite)
	return m
end

-- A row of suit lockers with glowing name strips.
function Decor.lockers(parent: Instance, cf: CFrame, count: number, accent: Color3): Model
	local m = model(parent, "Lockers")
	local width = 2.2
	for i = 0, count - 1 do
		local x = (i - (count - 1) / 2) * width
		Build.part(
			m,
			"Locker",
			Vector3.new(width - 0.1, 7.5, 2),
			cf * CFrame.new(x, 3.75, 0),
			C.hullShade
		)
		Build.part(
			m,
			"Handle",
			Vector3.new(0.15, 1.2, 0.15),
			cf * CFrame.new(x + 0.7, 3.8, -1.05),
			C.graphite
		)
		Build.neon(m, "Strip", Vector3.new(1.4, 0.12, 0.05), cf * CFrame.new(x, 6.6, -1.02), accent)
	end
	Build.part(
		m,
		"Bench",
		Vector3.new(width * count, 0.4, 1.6),
		cf * CFrame.new(0, 1.6, -2.4),
		C.graphite
	)
	return m
end

-- An empty EVA suit on a stand: white suit, gold visor, life-support pack.
function Decor.evaSuit(parent: Instance, cf: CFrame): Model
	local m = model(parent, "EvaSuit")
	Build.disc(m, "Stand", cf.Position + Vector3.new(0, 0.3, 0), 4, 0.3, C.graphite)
	Build.disc(
		m,
		"StandGlow",
		cf.Position + Vector3.new(0, 0.32, 0),
		3.6,
		0.06,
		Build.glow(C.cyan),
		Enum.Material.Neon
	).CastShadow =
		false
	local white = Color3.fromRGB(245, 245, 240)
	for _, x in { -0.6, 0.6 } do
		Build.part(
			m,
			"Leg",
			Vector3.new(1, 3, 1),
			cf * CFrame.new(x, 1.8, 0),
			white,
			Enum.Material.Fabric
		)
		Build.part(
			m,
			"Boot",
			Vector3.new(1.1, 0.7, 1.5),
			cf * CFrame.new(x, 0.65, -0.2),
			C.graphiteLight
		)
	end
	Build.part(
		m,
		"Torso",
		Vector3.new(2.6, 2.8, 1.6),
		cf * CFrame.new(0, 4.7, 0),
		white,
		Enum.Material.Fabric
	)
	Build.part(
		m,
		"ChestUnit",
		Vector3.new(1.6, 0.9, 0.4),
		cf * CFrame.new(0, 4.9, -0.95),
		C.hullShade
	)
	Build.neon(m, "ChestLights", Vector3.new(1, 0.12, 0.05), cf * CFrame.new(0, 5.1, -1.16), C.cyan)
	Build.part(m, "Pack", Vector3.new(2.4, 3, 1.2), cf * CFrame.new(0, 4.9, 1.3), C.hull)
	for _, x in { -1.6, 1.6 } do
		Build.part(
			m,
			"Arm",
			Vector3.new(0.9, 2.8, 0.9),
			cf * CFrame.new(x, 4.6, 0),
			white,
			Enum.Material.Fabric
		)
		Build.part(
			m,
			"Glove",
			Vector3.new(0.9, 0.7, 0.9),
			cf * CFrame.new(x, 2.9, 0),
			C.graphiteLight
		)
	end
	Build.part(m, "Collar", Vector3.new(1.8, 0.3, 1.6), cf * CFrame.new(0, 6.25, 0), C.hullShade)
	Build.ball(m, "Helmet", 2.1, (cf * CFrame.new(0, 7.3, 0)).Position, white)
	local visor = Build.ball(
		m,
		"Visor",
		1.7,
		(cf * CFrame.new(0, 7.3, -0.4)).Position,
		Color3.fromRGB(230, 170, 60),
		Enum.Material.Glass
	)
	visor.Reflectance = 0.5
	return m
end

-- A pegboard of tools above a work counter.
function Decor.toolWall(parent: Instance, cf: CFrame): Model
	local m = model(parent, "ToolWall")
	Build.part(m, "Board", Vector3.new(8, 4, 0.3), cf * CFrame.new(0, 6, 0.6), C.graphite)
	Build.part(m, "Counter", Vector3.new(8.4, 3, 2.4), cf * CFrame.new(0, 1.5, -0.2), C.hull)
	Build.part(
		m,
		"CounterTop",
		Vector3.new(8.6, 0.2, 2.6),
		cf * CFrame.new(0, 3.1, -0.2),
		C.graphiteLight,
		Enum.Material.DiamondPlate
	)
	local toolColor = Color3.fromRGB(255, 170, 60)
	for i = 0, 5 do
		local x = -3.2 + i * 1.3
		Build.part(
			m,
			"Tool",
			Vector3.new(0.25, 1.6 + (i % 3) * 0.4, 0.2),
			cf * CFrame.new(x, 6, 0.4),
			if i % 2 == 0 then toolColor else C.hullShade
		)
		Build.part(
			m,
			"ToolHead",
			Vector3.new(0.7, 0.3, 0.25),
			cf * CFrame.new(x, 7 + (i % 3) * 0.2, 0.4),
			C.graphiteLight
		)
	end
	Build.neon(
		m,
		"BoardLight",
		Vector3.new(7.6, 0.1, 0.2),
		cf * CFrame.new(0, 8.1, 0.4),
		C.lightWarm
	)
	return m
end

-- A robotic arm on a pedestal, frozen mid-reach.
function Decor.robotArm(parent: Instance, cf: CFrame, accent: Color3): Model
	local m = model(parent, "RobotArm")
	Build.column(m, "Base", cf.Position, 1, 3, C.graphite)
	local shoulder = cf.Position + Vector3.new(0, 1.8, 0)
	local elbow = (cf * CFrame.new(0, 5, -1.5)).Position
	local wrist = (cf * CFrame.new(0, 4.2, -4)).Position
	Build.ball(m, "Shoulder", 1.6, shoulder, C.hull)
	Build.beam(m, "UpperArm", shoulder, elbow, 0.9, C.hull)
	Build.ball(m, "Elbow", 1.2, elbow, C.graphite)
	Build.beam(m, "Forearm", elbow, wrist, 0.7, C.hull)
	Build.ball(m, "Wrist", 0.9, wrist, C.graphite)
	Build.neon(
		m,
		"Tool",
		Vector3.new(0.3, 0.3, 0.8),
		CFrame.lookAt(wrist, wrist + (wrist - elbow)) * CFrame.new(0, 0, -0.6),
		accent
	)
	return m
end

return Decor
