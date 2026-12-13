--!strict
-- The crew uniform every astronaut wears, built from parts welded to the
-- body so it works without uploaded clothing. Runs on the server, so every
-- player sees the same thing.
--
-- Two models are put on the character:
-- * AstronautUniform: the suit itself, always on. A white pressure suit with
--   graphite panels and orange trim, neck ring, name tape, mission patches,
--   chest comms unit, wrist computer, cuff checklist, tool belt (pistol grip
--   tool, flashlight, tether reel, pouches), gloves, knee pads and boots.
-- * EvaKit (Config.Uniform.EVA_KIT_NAME): the bubble helmet with lamps and
--   the life support backpack. Built invisible; each client fades it in when
--   the astronaut leaves a pressurised area (see client HelmetController).
--
-- Positions are fractions of the body part they sit on (x = to the wearer's
-- right, y = up, z = backwards; 0.5 is the part's surface), so the pieces fit
-- R15 and R6 bodies. The helmet uses head sizes, the same units as the hair
-- in Look.luau, and is big enough that no hair style pokes through it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Ranks = require(Shared:WaitForChild("Ranks"))

local UNIFORM_MODEL_NAME = "AstronautUniform"
local RANK_MODEL_NAME = "RankInsignia"

-- Palette. Change these to recolour every suit.
local SUIT = Color3.fromRGB(226, 229, 236)
local PANEL = Color3.fromRGB(52, 56, 70)
local TRIM = Color3.fromRGB(255, 128, 40)
local METAL = Color3.fromRGB(165, 170, 182)
local SOLE = Color3.fromRGB(30, 30, 36)
local GLOW = Color3.fromRGB(90, 230, 255)
local MISSION = Color3.fromRGB(96, 50, 170)
local GLASS = Color3.fromRGB(205, 225, 255)

-- How see-through the helmet glass is once it is on (0 solid, 1 invisible).
local HELMET_GLASS_TRANSPARENCY = 0.78

local Uniform = {}

-- Body regions ------------------------------------------------------------------

-- A box on the body a piece is placed against: a body part, or part of one
-- on R6 bodies, where a whole arm is a single part.
type Region = {
	part: BasePart,
	center: Vector3,
	size: Vector3,
}

-- R6 stand-ins for the R15 parts: which part, and the slice of its height
-- (centre and height as fractions of the part).
local R6_REGIONS: { [string]: { part: string, y: number, height: number } } = {
	UpperTorso = { part = "Torso", y = 0.1, height = 0.8 },
	LowerTorso = { part = "Torso", y = -0.4, height = 0.2 },
	LeftUpperArm = { part = "Left Arm", y = 0.25, height = 0.5 },
	LeftLowerArm = { part = "Left Arm", y = -0.175, height = 0.35 },
	LeftHand = { part = "Left Arm", y = -0.425, height = 0.15 },
	RightUpperArm = { part = "Right Arm", y = 0.25, height = 0.5 },
	RightLowerArm = { part = "Right Arm", y = -0.175, height = 0.35 },
	RightHand = { part = "Right Arm", y = -0.425, height = 0.15 },
	LeftUpperLeg = { part = "Left Leg", y = 0.25, height = 0.5 },
	LeftLowerLeg = { part = "Left Leg", y = -0.175, height = 0.35 },
	LeftFoot = { part = "Left Leg", y = -0.425, height = 0.15 },
	RightUpperLeg = { part = "Right Leg", y = 0.25, height = 0.5 },
	RightLowerLeg = { part = "Right Leg", y = -0.175, height = 0.35 },
	RightFoot = { part = "Right Leg", y = -0.425, height = 0.15 },
}

local function findRegion(character: Model, name: string): Region?
	local part = character:FindFirstChild(name)
	if part and part:IsA("BasePart") then
		return { part = part, center = Vector3.zero, size = part.Size }
	end
	local r6 = R6_REGIONS[name]
	local whole = r6 and character:FindFirstChild(r6.part)
	if r6 and whole and whole:IsA("BasePart") then
		local size = whole.Size
		return {
			part = whole,
			center = Vector3.new(0, size.Y * r6.y, 0),
			size = Vector3.new(size.X, size.Y * r6.height, size.Z),
		}
	end
	return nil
end

-- The head as a region measured in head sizes, like the hair.
local function headRegion(character: Model): Region?
	local head = character:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return nil
	end
	local s = math.min(head.Size.X, head.Size.Y, head.Size.Z)
	return { part = head, center = Vector3.zero, size = Vector3.new(s, s, s) }
end

-- Pieces --------------------------------------------------------------------------

type Shape = "Box" | "Cylinder" | "Ellipsoid"

type Style = {
	color: Color3,
	material: Enum.Material?,
	shape: Shape?,
	-- For cylinders: the axis it runs along ("Y" upright is the default).
	axis: ("X" | "Y" | "Z")?,
	transparency: number?,
	reflectance: number?,
	name: string?,
}

-- One welded piece. size and offset are fractions of the region. For a
-- cylinder, size is the box it fills, so the two sides across its axis
-- should come out the same in studs.
local function piece(
	parent: Instance,
	region: Region,
	size: Vector3,
	offset: Vector3,
	style: Style
): Part
	local studs = region.size * size
	local position = region.center + region.size * offset
	local rotation = CFrame.identity

	local part = Instance.new("Part")
	part.Name = style.name or "Piece"
	part.Color = style.color
	part.Material = style.material or Enum.Material.SmoothPlastic
	part.Transparency = style.transparency or 0
	part.Reflectance = style.reflectance or 0
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth

	local shape = style.shape or "Box"
	if shape == "Cylinder" then
		part.Shape = Enum.PartType.Cylinder
		local axis = style.axis or "Y"
		-- A Roblox cylinder runs along its own X axis; turn it to the axis
		-- asked for.
		if axis == "Y" then
			part.Size = Vector3.new(studs.Y, studs.X, studs.Z)
			rotation = CFrame.Angles(0, 0, math.rad(90))
		elseif axis == "Z" then
			part.Size = Vector3.new(studs.Z, studs.Y, studs.X)
			rotation = CFrame.Angles(0, math.rad(90), 0)
		else
			part.Size = studs
		end
	elseif shape == "Ellipsoid" then
		part.Size = studs
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	else
		part.Size = studs
	end

	part.CFrame = region.part.CFrame * CFrame.new(position) * rotation
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = region.part
	weld.Part1 = part
	weld.Parent = part
	part.Parent = parent
	return part
end

-- A flat transparent plate with a picture drawn on one face, like a sewn-on
-- patch. draw gets the SurfaceGui to fill.
local function patch(
	parent: Instance,
	region: Region,
	size: Vector3,
	offset: Vector3,
	face: Enum.NormalId,
	draw: (SurfaceGui) -> ()
)
	local plate =
		piece(parent, region, size, offset, { color = SUIT, transparency = 1, name = "Patch" })
	plate.CastShadow = false
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 240
	gui.LightInfluence = 1
	gui.ClipsDescendants = true
	draw(gui)
	gui.Parent = plate
end

-- GUI helpers for the patches.
local function frame(
	parent: Instance,
	color: Color3,
	size: UDim2,
	position: UDim2,
	rounded: boolean?
): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Size = size
	f.Position = position
	if rounded then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = f
	end
	f.Parent = parent
	return f
end

local function label(
	parent: Instance,
	value: string,
	color: Color3,
	size: UDim2,
	position: UDim2
): TextLabel
	local l = Instance.new("TextLabel")
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = position
	l.Font = Enum.Font.GothamBlack
	l.TextScaled = true
	l.TextColor3 = color
	l.Text = value
	l.Parent = parent
	return l
end

-- The round crew patch: the purple planet with a ring under a white star.
local function drawMissionPatch(gui: SurfaceGui)
	local disc = frame(gui, MISSION, UDim2.fromScale(0.94, 0.94), UDim2.fromScale(0.5, 0.5), true)
	local border = Instance.new("UIStroke")
	border.Color = TRIM
	border.Thickness = 6
	border.Parent = disc
	frame(
		disc,
		Color3.fromRGB(150, 95, 230),
		UDim2.fromScale(0.42, 0.42),
		UDim2.fromScale(0.5, 0.56),
		true
	)
	local ring = frame(
		disc,
		Color3.fromRGB(245, 240, 255),
		UDim2.fromScale(0.78, 0.05),
		UDim2.fromScale(0.5, 0.58)
	)
	ring.Rotation = -16
	frame(disc, Color3.new(1, 1, 1), UDim2.fromScale(0.1, 0.1), UDim2.fromScale(0.5, 0.2), true)
	frame(disc, Color3.new(1, 1, 1), UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.27, 0.32), true)
	frame(disc, Color3.new(1, 1, 1), UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.74, 0.3), true)
	label(disc, "CREW", Color3.new(1, 1, 1), UDim2.fromScale(0.4, 0.13), UDim2.fromScale(0.5, 0.86))
end

-- The rectangular crew flag on the right sleeve.
local function drawCrewFlag(gui: SurfaceGui)
	local flag =
		frame(gui, Color3.new(1, 1, 1), UDim2.fromScale(1, 0.78), UDim2.fromScale(0.5, 0.5))
	frame(flag, MISSION, UDim2.fromScale(1, 0.34), UDim2.fromScale(0.5, 0.17))
	frame(flag, TRIM, UDim2.fromScale(1, 0.34), UDim2.fromScale(0.5, 0.83))
	frame(flag, MISSION, UDim2.fromScale(0.16, 0.22), UDim2.fromScale(0.5, 0.5), true)
end

local function drawNameTape(gui: SurfaceGui, name: string)
	local tape = frame(gui, PANEL, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5))
	frame(tape, TRIM, UDim2.fromScale(0.05, 1), UDim2.fromScale(0.025, 0.5))
	label(
		tape,
		string.upper(name),
		Color3.new(1, 1, 1),
		UDim2.fromScale(0.86, 0.72),
		UDim2.fromScale(0.54, 0.52)
	)
end

local function drawWristScreen(gui: SurfaceGui)
	local screen =
		frame(gui, Color3.fromRGB(10, 22, 30), UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5))
	label(screen, "LS OK", GLOW, UDim2.fromScale(0.8, 0.3), UDim2.fromScale(0.5, 0.3))
	label(
		screen,
		"COMM 2",
		Color3.fromRGB(255, 190, 120),
		UDim2.fromScale(0.8, 0.26),
		UDim2.fromScale(0.5, 0.7)
	)
end

-- The suit ------------------------------------------------------------------------

local function buildTorso(model: Model, character: Model, name: string)
	local chest = findRegion(character, "UpperTorso")
	if chest then
		-- Shoulder yoke, orange piping and side seams.
		piece(
			model,
			chest,
			Vector3.new(1.02, 0.14, 1.04),
			Vector3.new(0, 0.44, 0),
			{ color = PANEL }
		)
		piece(
			model,
			chest,
			Vector3.new(1.025, 0.025, 1.045),
			Vector3.new(0, 0.36, 0),
			{ color = TRIM }
		)
		for _, x in { -0.5, 0.5 } do
			piece(
				model,
				chest,
				Vector3.new(0.04, 0.86, 1.03),
				Vector3.new(x, -0.05, 0),
				{ color = PANEL }
			)
		end
		-- Front seam.
		piece(
			model,
			chest,
			Vector3.new(0.025, 0.62, 0.02),
			Vector3.new(0, 0.02, -0.505),
			{ color = PANEL }
		)
		-- Neck ring: the helmet locks onto this.
		piece(model, chest, Vector3.new(0.46, 0.1, 0.92), Vector3.new(0, 0.53, 0), {
			color = METAL,
			material = Enum.Material.Metal,
			shape = "Cylinder",
			name = "NeckRing",
		})
		piece(model, chest, Vector3.new(0.48, 0.03, 0.96), Vector3.new(0, 0.49, 0), {
			color = TRIM,
			shape = "Cylinder",
		})

		-- Name tape (wearer's right) and mission patch (wearer's left).
		patch(
			model,
			chest,
			Vector3.new(0.32, 0.11, 0.02),
			Vector3.new(0.25, 0.2, -0.51),
			Enum.NormalId.Front,
			function(gui)
				drawNameTape(gui, name)
			end
		)
		patch(
			model,
			chest,
			Vector3.new(0.2, 0.25, 0.02),
			Vector3.new(-0.25, 0.2, -0.51),
			Enum.NormalId.Front,
			drawMissionPatch
		)

		-- Chest comms unit with two knobs and status lights.
		piece(
			model,
			chest,
			Vector3.new(0.36, 0.2, 0.16),
			Vector3.new(0, -0.2, -0.58),
			{ color = PANEL }
		)
		piece(
			model,
			chest,
			Vector3.new(0.37, 0.025, 0.165),
			Vector3.new(0, -0.1, -0.58),
			{ color = TRIM }
		)
		for _, x in { -0.11, 0.11 } do
			piece(model, chest, Vector3.new(0.05, 0.0625, 0.06), Vector3.new(x, -0.23, -0.68), {
				color = METAL,
				material = Enum.Material.Metal,
				shape = "Cylinder",
				axis = "Z",
			})
		end
		for i, color in { GLOW, Color3.fromRGB(120, 255, 150), TRIM } do
			piece(
				model,
				chest,
				Vector3.new(0.025, 0.03, 0.02),
				Vector3.new(-0.04 + (i - 1) * 0.04, -0.15, -0.665),
				{
					color = color,
					material = Enum.Material.Neon,
				}
			)
		end

		-- Back plate with the two ports the backpack plugs into.
		piece(model, chest, Vector3.new(0.6, 0.7, 0.06), Vector3.new(0, 0, 0.53), { color = PANEL })
		for _, x in { -0.15, 0.15 } do
			piece(model, chest, Vector3.new(0.06, 0.075, 0.08), Vector3.new(x, 0.1, 0.59), {
				color = METAL,
				material = Enum.Material.Metal,
				shape = "Cylinder",
				axis = "Z",
			})
		end
	end

	local waist = findRegion(character, "LowerTorso")
	if waist then
		-- Tool belt with a buckle.
		piece(model, waist, Vector3.new(1.04, 0.6, 1.08), Vector3.new(0, 0.1, 0), { color = PANEL })
		piece(model, waist, Vector3.new(0.14, 0.42, 0.04), Vector3.new(0, 0.1, -0.56), {
			color = METAL,
			material = Enum.Material.Metal,
		})
		-- Two pouches with orange flaps.
		for _, x in { -0.3, 0.3 } do
			piece(
				model,
				waist,
				Vector3.new(0.16, 0.9, 0.16),
				Vector3.new(x, -0.15, -0.6),
				{ color = PANEL }
			)
			piece(
				model,
				waist,
				Vector3.new(0.165, 0.22, 0.17),
				Vector3.new(x, 0.2, -0.6),
				{ color = TRIM }
			)
		end
		-- Right hip: holstered pistol grip tool.
		piece(
			model,
			waist,
			Vector3.new(0.07, 1.3, 0.3),
			Vector3.new(0.55, -0.55, 0),
			{ color = PANEL }
		)
		piece(
			model,
			waist,
			Vector3.new(0.05, 0.75, 0.13),
			Vector3.new(0.55, 0.45, 0),
			{ color = SOLE }
		)
		piece(
			model,
			waist,
			Vector3.new(0.055, 0.25, 0.14),
			Vector3.new(0.55, 0.9, 0),
			{ color = TRIM }
		)
		-- Left hip: flashlight with a glowing lens.
		piece(model, waist, Vector3.new(0.06, 0.9, 0.12), Vector3.new(-0.56, -0.4, -0.12), {
			color = METAL,
			material = Enum.Material.Metal,
			shape = "Cylinder",
		})
		piece(model, waist, Vector3.new(0.062, 0.12, 0.124), Vector3.new(-0.56, -0.9, -0.12), {
			color = Color3.fromRGB(255, 250, 230),
			material = Enum.Material.Neon,
			shape = "Cylinder",
		})
		-- Back: safety tether reel.
		piece(model, waist, Vector3.new(0.15, 0.75, 0.14), Vector3.new(0.28, 0, 0.6), {
			color = METAL,
			material = Enum.Material.Metal,
			shape = "Cylinder",
			axis = "Z",
		})
		piece(model, waist, Vector3.new(0.06, 0.3, 0.16), Vector3.new(0.28, 0, 0.6), {
			color = TRIM,
			shape = "Cylinder",
			axis = "Z",
		})
	end
end

local function buildArm(model: Model, character: Model, side: string)
	local outward = if side == "Left" then -1 else 1
	local upper = findRegion(character, side .. "UpperArm")
	if upper then
		piece(
			model,
			upper,
			Vector3.new(1.04, 0.09, 1.04),
			Vector3.new(0, 0.08, 0),
			{ color = TRIM }
		)
		local face = if side == "Left" then Enum.NormalId.Left else Enum.NormalId.Right
		patch(
			model,
			upper,
			Vector3.new(0.02, 0.32, 0.4),
			Vector3.new(0.51 * outward, 0.26, 0),
			face,
			if side == "Left" then drawMissionPatch else drawCrewFlag
		)
	end

	local lower = findRegion(character, side .. "LowerArm")
	if lower then
		if side == "Left" then
			-- Wrist computer.
			piece(
				model,
				lower,
				Vector3.new(0.14, 0.4, 0.62),
				Vector3.new(-0.56, -0.15, 0),
				{ color = PANEL }
			)
			patch(
				model,
				lower,
				Vector3.new(0.02, 0.3, 0.48),
				Vector3.new(-0.64, -0.15, 0),
				Enum.NormalId.Left,
				drawWristScreen
			)
		else
			-- Cuff checklist with an orange strap.
			piece(
				model,
				lower,
				Vector3.new(0.12, 0.34, 0.6),
				Vector3.new(0.55, -0.12, 0),
				{ color = SUIT }
			)
			piece(
				model,
				lower,
				Vector3.new(0.13, 0.06, 0.61),
				Vector3.new(0.55, -0.12, 0),
				{ color = TRIM }
			)
		end
		-- Glove lock ring.
		piece(model, lower, Vector3.new(1.08, 0.1, 1.08), Vector3.new(0, -0.46, 0), {
			color = METAL,
			material = Enum.Material.Metal,
		})
	end

	local hand = findRegion(character, side .. "Hand")
	if hand then
		piece(
			model,
			hand,
			Vector3.new(1.1, 1.12, 1.1),
			Vector3.new(0, -0.02, 0),
			{ color = PANEL, name = "Glove" }
		)
		piece(model, hand, Vector3.new(1.12, 0.3, 1.12), Vector3.new(0, 0.42, 0), { color = TRIM })
	end
end

local function buildLeg(model: Model, character: Model, side: string)
	local outward = if side == "Left" then -1 else 1
	local upper = findRegion(character, side .. "UpperLeg")
	if upper then
		-- Thigh pocket.
		piece(
			model,
			upper,
			Vector3.new(0.1, 0.38, 0.5),
			Vector3.new(0.55 * outward, -0.02, -0.04),
			{ color = PANEL }
		)
		piece(
			model,
			upper,
			Vector3.new(0.11, 0.08, 0.51),
			Vector3.new(0.55 * outward, 0.18, -0.04),
			{ color = TRIM }
		)
	end

	local lower = findRegion(character, side .. "LowerLeg")
	if lower then
		piece(
			model,
			lower,
			Vector3.new(0.84, 0.28, 0.12),
			Vector3.new(0, 0.36, -0.55),
			{ color = PANEL, name = "KneePad" }
		)
		piece(
			model,
			lower,
			Vector3.new(1.08, 0.36, 1.08),
			Vector3.new(0, -0.32, 0),
			{ color = PANEL }
		)
		piece(
			model,
			lower,
			Vector3.new(1.09, 0.05, 1.09),
			Vector3.new(0, -0.13, 0),
			{ color = TRIM }
		)
	end

	local foot = findRegion(character, side .. "Foot")
	if foot then
		piece(
			model,
			foot,
			Vector3.new(1.1, 1.2, 1.18),
			Vector3.new(0, 0.05, -0.05),
			{ color = PANEL, name = "Boot" }
		)
		piece(
			model,
			foot,
			Vector3.new(1.14, 0.3, 1.24),
			Vector3.new(0, -0.45, -0.05),
			{ color = SOLE }
		)
	end
end

-- The EVA kit -----------------------------------------------------------------------

-- Marks a piece as part of the EVA kit: hidden now, with the transparency the
-- client fades it to when the kit goes on.
local function evaPiece(part: Part, shownTransparency: number?)
	part:SetAttribute("ShownTransparency", shownTransparency or 0)
	part.Transparency = 1
end

local function buildEvaKit(kit: Model, character: Model)
	local head = headRegion(character)
	if head then
		-- The bubble. Its size was checked against every hair style.
		local glass = piece(kit, head, Vector3.new(1.76, 2.06, 2.06), Vector3.new(0, 0.1, 0.15), {
			color = GLASS,
			material = Enum.Material.Glass,
			shape = "Ellipsoid",
			reflectance = 0.12,
			name = Config.Uniform.HELMET_GLASS_NAME,
		})
		glass.CastShadow = false
		evaPiece(glass, HELMET_GLASS_TRANSPARENCY)

		-- Lamps on both temples, with a spotlight in each.
		for _, x in { -0.86, 0.86 } do
			local housing =
				piece(kit, head, Vector3.new(0.16, 0.18, 0.42), Vector3.new(x, 0.45, -0.05), {
					color = SUIT,
				})
			evaPiece(housing)
			local lens =
				piece(kit, head, Vector3.new(0.13, 0.12, 0.04), Vector3.new(x, 0.45, -0.27), {
					color = Color3.fromRGB(235, 250, 255),
					material = Enum.Material.Neon,
					name = "HelmetLamp",
				})
			evaPiece(lens)
			local light = Instance.new("SpotLight")
			light.Face = Enum.NormalId.Front
			light.Angle = 60
			light.Brightness = 2.5
			light.Range = 22
			light.Color = Color3.fromRGB(225, 245, 255)
			light.Shadows = true
			light.Enabled = false
			light.Parent = lens
		end
	end

	local chest = findRegion(character, "UpperTorso")
	if chest then
		-- Life support backpack.
		evaPiece(
			piece(
				kit,
				chest,
				Vector3.new(0.8, 0.95, 0.5),
				Vector3.new(0, 0.02, 0.76),
				{ color = SUIT }
			)
		)
		evaPiece(
			piece(
				kit,
				chest,
				Vector3.new(0.66, 0.75, 0.04),
				Vector3.new(0, -0.04, 1.02),
				{ color = PANEL }
			)
		)
		evaPiece(piece(kit, chest, Vector3.new(0.3, 0.03, 0.02), Vector3.new(0, 0.38, 1.03), {
			color = GLOW,
			material = Enum.Material.Neon,
		}))
		-- Two oxygen bottles with orange caps.
		for _, x in { -0.49, 0.49 } do
			evaPiece(piece(kit, chest, Vector3.new(0.17, 0.82, 0.34), Vector3.new(x, -0.03, 0.76), {
				color = METAL,
				material = Enum.Material.Metal,
				shape = "Cylinder",
			}))
			evaPiece(piece(kit, chest, Vector3.new(0.14, 0.1, 0.28), Vector3.new(x, 0.42, 0.76), {
				color = TRIM,
				shape = "Cylinder",
			}))
		end
	end
end

-- Rank insignia --------------------------------------------------------------------

-- Shoulder boards on top of both shoulders, with the rank's stripes at the
-- outer end, and a small rank tab under the name tape.
local function buildRank(model: Model, character: Model, rank: Ranks.Rank)
	local chest = findRegion(character, "UpperTorso")
	if not chest then
		return
	end
	local GOLD = Color3.fromRGB(255, 196, 60)
	for _, sign in { -1, 1 } do
		if rank.goldEdge then
			piece(model, chest, Vector3.new(0.27, 0.03, 0.68), Vector3.new(sign * 0.36, 0.512, 0), {
				color = GOLD,
				material = Enum.Material.Metal,
				name = "BoardEdge",
			})
		end
		piece(model, chest, Vector3.new(0.24, 0.035, 0.62), Vector3.new(sign * 0.36, 0.518, 0), {
			color = PANEL,
			name = "ShoulderBoard",
		})
		-- Button at the neck end.
		piece(model, chest, Vector3.new(0.05, 0.02, 0.05), Vector3.new(sign * 0.27, 0.54, 0), {
			color = METAL,
			material = Enum.Material.Metal,
			shape = "Cylinder",
		})
		for i = 1, rank.stripes do
			piece(
				model,
				chest,
				Vector3.new(0.028, 0.012, 0.56),
				Vector3.new(sign * (0.445 - (i - 1) * 0.048), 0.54, 0),
				{
					color = rank.stripeColor,
					material = Enum.Material.Neon,
					name = "RankStripe",
				}
			)
		end
	end
	patch(
		model,
		chest,
		Vector3.new(0.2, 0.075, 0.02),
		Vector3.new(0.25, 0.085, -0.51),
		Enum.NormalId.Front,
		function(gui)
			local tab = frame(gui, PANEL, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5))
			label(
				tab,
				rank.short,
				rank.stripeColor,
				UDim2.fromScale(0.9, 0.8),
				UDim2.fromScale(0.5, 0.5)
			)
		end
	)
end

-- Public ------------------------------------------------------------------------------

-- The suit colour Look.applyBody paints the body with under the pieces.
Uniform.SUIT_COLOR = SUIT

-- (Re)builds the uniform and the hidden EVA kit. name goes on the name tape.
-- Call after Look.applyBody, which can replace body parts.
function Uniform.build(character: Model, name: string)
	for _, childName in { UNIFORM_MODEL_NAME, Config.Uniform.EVA_KIT_NAME } do
		local old = character:FindFirstChild(childName)
		if old then
			old:Destroy()
		end
	end

	local suit = Instance.new("Model")
	suit.Name = UNIFORM_MODEL_NAME
	buildTorso(suit, character, name)
	for _, side in { "Left", "Right" } do
		buildArm(suit, character, side)
		buildLeg(suit, character, side)
	end
	suit.Parent = character

	local kit = Instance.new("Model")
	kit.Name = Config.Uniform.EVA_KIT_NAME
	buildEvaKit(kit, character)
	kit.Parent = character
end

-- (Re)builds the rank insignia: shoulder boards and the rank tab. Call
-- after build, and again whenever the rank changes.
function Uniform.setRank(character: Model, rank: Ranks.Rank)
	local old = character:FindFirstChild(RANK_MODEL_NAME)
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = RANK_MODEL_NAME
	buildRank(model, character, rank)
	model.Parent = character
end

return Uniform
