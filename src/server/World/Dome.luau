--!strict
-- A dome: a low ring wall of flat segments with sliding doors where corridors
-- join, and a shallow dome of white hull and violet glass on top, ribbed and
-- capped with a light ring. Inside: a round floor with inlaid light rings,
-- cove lighting along the wall top, and a round air zone.
--
-- Angles: 0 degrees points east (+X), 90 south (+Z), 180 west, 270 north.

local Build = require(script.Parent:WaitForChild("Build"))
local Doors = require(script.Parent:WaitForChild("Doors"))

local C = Build.COLORS
local WALL = 1
local SHELL = 0.4
-- Elevation (degrees) of each ring of panels. The first band is solid
-- hull, the rest glass; the top is closed by a cap.
local BANDS = { 0, 22, 42, 60, 75 }

export type DomeSpec = {
	name: string,
	center: Vector2,
	radius: number,
	segments: number,
	wallHeight: number,
	-- Height of the dome shell above the wall.
	rise: number,
	accent: Color3,
	floorColor: Color3,
	floorMaterial: Enum.Material,
	-- Angles (degrees, multiples of 360/segments) that get a door.
	doors: { number },
	air: boolean,
}

export type DomeInfo = {
	model: Model,
	-- Outside face of the wall at each door, by angle: where a corridor starts.
	doorways: { [number]: Vector3 },
	-- Distance from the centre to the inside face of a wall segment.
	apothem: number,
}

local Dome = {}

local function trapezoid(
	parent: Instance,
	name: string,
	b0: Vector3,
	b1: Vector3,
	t0: Vector3,
	t1: Vector3,
	color: Color3,
	material: Enum.Material,
	transparency: number
)
	local x = (b1 - b0).Unit
	local wb = (b1 - b0).Magnitude
	local wt = (t1 - t0).Magnitude
	local midB = (b0 + b1) / 2
	local midT = (t0 + t1) / 2
	local y = (midT - midB).Unit
	local h = (midT - midB).Magnitude
	local z = x:Cross(y)
	local center = (midB + midT) / 2

	local pieces: { BasePart } = {}
	table.insert(
		pieces,
		Build.part(
			parent,
			name,
			Vector3.new(wt, h, SHELL),
			CFrame.fromMatrix(center, x, y),
			color,
			material
		)
	)
	local d = (wb - wt) / 2
	if d > 0.02 then
		-- Right-angled wedges fill the slanted sides of the trapezoid.
		table.insert(
			pieces,
			Build.wedge(
				parent,
				name,
				Vector3.new(SHELL, h, d),
				CFrame.fromMatrix(center + x * (wt / 2 + d / 2), z, y),
				color,
				material
			)
		)
		table.insert(
			pieces,
			Build.wedge(
				parent,
				name,
				Vector3.new(SHELL, h, d),
				CFrame.fromMatrix(center - x * (wt / 2 + d / 2), -z, y),
				color,
				material
			)
		)
	end
	for _, p in pieces do
		p.Transparency = transparency
		if transparency > 0 then
			p.CastShadow = false
		end
	end
end

function Dome.build(parent: Instance, spec: DomeSpec): DomeInfo
	local model = Instance.new("Model")
	model.Name = (spec.name:gsub("%s", ""))
	model.Parent = parent

	local R, N, H = spec.radius, spec.segments, spec.wallHeight
	local cx, cz = spec.center.X, spec.center.Y
	local floorY = Build.FLOOR_TOP
	local step = math.pi * 2 / N
	local apothem = R * math.cos(step / 2)
	local segmentLength = 2 * R * math.sin(step / 2)

	local doorAt: { [number]: boolean } = {}
	for _, angle in spec.doors do
		doorAt[math.round(angle / 360 * N) % N] = true
	end

	-- Foundation: a dark plinth a little wider than the dome, so the base
	-- stands on its own platform instead of the bare ground.
	local center = Vector3.new(cx, floorY, cz)
	Build.disc(
		model,
		"Foundation",
		Vector3.new(cx, floorY - 0.3, cz),
		R * 2 + 10,
		2,
		C.foundation,
		Enum.Material.Pavement
	)
	Build.ring(
		model,
		"FoundationLight",
		Vector3.new(cx, floorY - 0.28, cz),
		R + 4.6,
		0.35,
		spec.accent
	)

	-- Floor: a tiled disc on a grout slab, with a ring of light and a
	-- darker centre medallion.
	Build.disc(
		model,
		"Floor",
		center - Vector3.new(0, 0.2, 0),
		R * 2 + 2,
		2,
		C.grout,
		Enum.Material.Concrete
	)
	Build.roundTiles(
		model,
		center,
		apothem - 0.2,
		4,
		spec.floorColor,
		spec.floorColor:Lerp(Color3.new(0, 0, 0), 0.08),
		spec.floorMaterial
	)
	Build.disc(
		model,
		"FloorCentre",
		center + Vector3.new(0, 0.04, 0),
		R * 0.42,
		0.1,
		C.graphiteLight,
		Enum.Material.Marble
	)
	Build.ring(model, "FloorRing", center + Vector3.new(0, 0.02, 0), R * 0.62, 0.3, spec.accent)

	local doorways: { [number]: Vector3 } = {}
	for k = 0, N - 1 do
		local theta = k * step
		local outward = Vector3.new(math.cos(theta), 0, math.sin(theta))
		local wallBase = center + outward * (apothem + WALL / 2)
		local frame = CFrame.lookAt(wallBase, wallBase + outward)
		local length = segmentLength + 0.35

		if doorAt[k] then
			local side = (length - Doors.WIDTH) / 2
			for _, sign in { -1, 1 } do
				Build.part(
					model,
					"Wall",
					Vector3.new(side, H, WALL),
					frame * CFrame.new(sign * (Doors.WIDTH / 2 + side / 2), H / 2, 0),
					C.hull
				)
			end
			local lintel = H - Doors.HEIGHT
			Build.part(
				model,
				"WallAboveDoor",
				Vector3.new(Doors.WIDTH, lintel, WALL),
				frame * CFrame.new(0, Doors.HEIGHT + lintel / 2, 0),
				C.hull
			)
			Doors.build(model, `Door_{math.round(math.deg(theta))}`, frame, spec.accent)
			doorways[math.round(math.deg(theta)) % 360] = center + outward * (apothem + WALL)
		else
			if k % 2 == 1 then
				-- A wide window between a low wall and a high one.
				local sill, head = 4, 8.5
				Build.part(
					model,
					"Wall",
					Vector3.new(length, sill, WALL),
					frame * CFrame.new(0, sill / 2, 0),
					C.hull
				)
				Build.part(
					model,
					"Wall",
					Vector3.new(length, H - head, WALL),
					frame * CFrame.new(0, (H + head) / 2, 0),
					C.hull
				)
				for _, sign in { -1, 1 } do
					Build.part(
						model,
						"WindowPost",
						Vector3.new(1.6, head - sill, WALL),
						frame * CFrame.new(sign * (length / 2 - 0.8), (sill + head) / 2, 0),
						C.hull
					)
				end
				local window = Build.part(
					model,
					"Window",
					Vector3.new(length - 3.2, head - sill, 0.3),
					frame * CFrame.new(0, (sill + head) / 2, 0),
					C.glass,
					Enum.Material.Glass
				)
				window.Transparency = 0.55
				window.CastShadow = false
			else
				Build.part(
					model,
					"Wall",
					Vector3.new(length, H, WALL),
					frame * CFrame.new(0, H / 2, 0),
					C.hull
				)
			end
		end

		-- Inside trim: a graphite skirting and a cove light along the top.
		local inside = frame * CFrame.new(0, 0, -WALL / 2 - 0.1)
		if not doorAt[k] then
			Build.part(
				model,
				"Skirting",
				Vector3.new(length, 0.8, 0.2),
				inside * CFrame.new(0, 0.4, 0),
				C.graphite
			)
		end
		Build.neon(
			model,
			"CoveLight",
			Vector3.new(length, 0.25, 0.2),
			inside * CFrame.new(0, H - 0.6, 0),
			spec.accent
		)
		if k % 2 == 0 then
			local lamp = Build.neon(
				model,
				"WallLamp",
				Vector3.new(2.4, 0.3, 0.3),
				inside * CFrame.new(0, H - 1.4, -0.2),
				C.lightCool
			)
			Build.pointLight(lamp, R * 0.9, 0.9, C.lightCool, k % 4 == 0)
		end
	end

	-- The shell.
	local shellBase = floorY + H
	local function point(elevationDeg: number, theta: number): Vector3
		local e = math.rad(elevationDeg)
		return Vector3.new(
			cx + R * math.cos(e) * math.cos(theta),
			shellBase + spec.rise * math.sin(e),
			cz + R * math.cos(e) * math.sin(theta)
		)
	end
	for k = 0, N - 1 do
		local th0 = k * step - step / 2
		local th1 = th0 + step
		for band = 1, #BANDS - 1 do
			local a0, a1 = BANDS[band], BANDS[band + 1]
			local glass = band > 1
			trapezoid(
				model,
				if glass then "DomeGlass" else "DomeHull",
				point(a0, th0),
				point(a0, th1),
				point(a1, th0),
				point(a1, th1),
				if glass then C.glass else C.hull,
				if glass then Enum.Material.Glass else Enum.Material.SmoothPlastic,
				if glass then 0.6 else 0
			)
			Build.beam(model, "Rib", point(a0, th0), point(a1, th0), 0.6, C.hull)
			Build.beam(model, "RingRib", point(a0, th0), point(a0, th1), 0.5, C.hull)
		end
	end

	-- Cap: a white hub with a glowing ring under it.
	local top = BANDS[#BANDS]
	local capY = shellBase + spec.rise * math.sin(math.rad(top))
	local capDiameter = 2 * R * math.cos(math.rad(top)) + 0.8
	Build.disc(model, "Cap", Vector3.new(cx, capY + 0.6, cz), capDiameter, 1.2, C.hull)
	Build.disc(
		model,
		"CapLight",
		Vector3.new(cx, capY - 0.6, cz),
		capDiameter * 0.7,
		0.2,
		Build.glow(spec.accent),
		Enum.Material.Neon
	).CastShadow =
		false
	local capLamp = Build.neon(
		model,
		"CapLamp",
		Vector3.new(2, 0.4, 2),
		CFrame.new(cx, capY - 0.9, cz),
		C.lightWarm
	)
	Build.pointLight(capLamp, R * 1.4, 1.1, C.lightWarm, true)

	if spec.air then
		local height = H + spec.rise
		Build.airZone(
			model,
			"PressurisedArea",
			Vector3.new(height, apothem * 2, apothem * 2),
			CFrame.new(cx, floorY + height / 2, cz) * CFrame.Angles(0, 0, math.rad(90)),
			true
		)
	end

	Build.sign(model, Vector3.new(cx, capY + 6, cz), spec.name:upper(), spec.accent)

	return { model = model, doorways = doorways, apothem = apothem }
end

return Dome
