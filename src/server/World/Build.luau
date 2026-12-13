--!strict
-- Small helpers for building the base out of parts: plain blocks, wedges,
-- cylinders, beams between two points, glowing screens with made-up data,
-- air zones and signs. Every other file in World/ builds with these.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any

local Build = {}

-- The base's palette: bright white hull, graphite trim, cyan and mint light.
Build.COLORS = table.freeze({
	hull = Color3.fromRGB(214, 210, 204),
	hullShade = Color3.fromRGB(184, 180, 174),
	graphite = Color3.fromRGB(38, 42, 52),
	graphiteLight = Color3.fromRGB(62, 68, 82),
	glass = Color3.fromRGB(196, 186, 230),
	cyan = Color3.fromRGB(90, 220, 255),
	mint = Color3.fromRGB(120, 255, 200),
	-- The corridor floor tile, "green kiss": a soft pastel mint.
	greenKiss = Color3.fromRGB(176, 226, 200),
	greenKissDark = Color3.fromRGB(158, 212, 186),
	grout = Color3.fromRGB(86, 90, 92),
	foundation = Color3.fromRGB(62, 58, 70),
	screen = Color3.fromRGB(10, 16, 28),
	lightWarm = Color3.fromRGB(255, 206, 158),
	lightCool = Color3.fromRGB(255, 226, 192),
	leaf = Color3.fromRGB(70, 168, 84),
	leafDark = Color3.fromRGB(40, 120, 66),
})

-- The floor's top surface is at this height everywhere inside the base.
Build.FLOOR_TOP = 1

function Build.part(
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
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Interior glow is toned down so the base feels calm, not glaring: every
-- neon colour is darkened by this much and every lamp dimmed by LIGHT_SCALE.
Build.NEON_DIM = 0.4
Build.LIGHT_SCALE = 0.55

-- A neon colour after toning down.
function Build.glow(color: Color3): Color3
	return color:Lerp(Color3.new(0, 0, 0), Build.NEON_DIM)
end

-- A glowing part that casts no shadow (light strips, screens, LEDs).
function Build.neon(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3
): Part
	local p = Build.part(parent, name, size, cframe, Build.glow(color), Enum.Material.Neon)
	p.CastShadow = false
	return p
end

-- Decoration players walk through and rays ignore.
function Build.ghost(p: BasePart)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
end

function Build.wedge(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): WedgePart
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Roblox cylinders run along their X axis.
function Build.cylinder(
	parent: Instance,
	name: string,
	length: number,
	diameter: number,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local p =
		Build.part(parent, name, Vector3.new(length, diameter, diameter), cframe, color, material)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- A flat round disc lying on the ground, its top at `topY`.
function Build.disc(
	parent: Instance,
	name: string,
	center: Vector3,
	diameter: number,
	thickness: number,
	color: Color3,
	material: Enum.Material?
): Part
	return Build.cylinder(
		parent,
		name,
		thickness,
		diameter,
		CFrame.new(center - Vector3.new(0, thickness / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		material
	)
end

-- A thin ring of light lying on a floor whose top is at `center.Y`,
-- made of short straight pieces.
function Build.ring(
	parent: Instance,
	name: string,
	center: Vector3,
	radius: number,
	width: number,
	color: Color3
)
	local pieces = math.max(16, math.floor(radius * 1.2))
	local step = math.pi * 2 / pieces
	local length = 2 * radius * math.sin(step / 2) + 0.05
	for i = 0, pieces - 1 do
		local a = i * step
		local position = center + Vector3.new(math.cos(a) * radius, 0.02, math.sin(a) * radius)
		local strip = Build.neon(
			parent,
			name,
			Vector3.new(length, 0.06, width),
			-- Facing the centre, so the strip's length runs around the ring.
			CFrame.lookAt(position, center + Vector3.new(0, 0.02, 0)),
			color
		)
		Build.ghost(strip)
	end
end

-- Square floor tiles filling a circle (tile tops at `center.Y`). Tiles that
-- would poke past the edge are left out, so a grout border shows there.
function Build.roundTiles(
	parent: Instance,
	center: Vector3,
	radius: number,
	tile: number,
	colorA: Color3,
	colorB: Color3,
	material: Enum.Material
)
	local count = math.floor(radius / tile)
	for i = -count, count - 1 do
		for j = -count, count - 1 do
			local x0, z0 = i * tile, j * tile
			local far = math.max(
				math.sqrt(x0 * x0 + z0 * z0),
				math.sqrt((x0 + tile) ^ 2 + z0 * z0),
				math.sqrt(x0 * x0 + (z0 + tile) ^ 2),
				math.sqrt((x0 + tile) ^ 2 + (z0 + tile) ^ 2)
			)
			if far <= radius then
				local t = Build.part(
					parent,
					"Tile",
					Vector3.new(tile - 0.12, 0.2, tile - 0.12),
					CFrame.new(center.X + x0 + tile / 2, center.Y - 0.1, center.Z + z0 + tile / 2),
					if (i + j) % 2 == 0 then colorA else colorB,
					material
				)
				t.Reflectance = 0.04
			end
		end
	end
end

-- An upright cylinder standing on `base` (bottom centre).
function Build.column(
	parent: Instance,
	name: string,
	base: Vector3,
	height: number,
	diameter: number,
	color: Color3,
	material: Enum.Material?
): Part
	return Build.cylinder(
		parent,
		name,
		height,
		diameter,
		CFrame.new(base + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		material
	)
end

function Build.ball(
	parent: Instance,
	name: string,
	diameter: number,
	position: Vector3,
	color: Color3,
	material: Enum.Material?
): Part
	local p = Build.part(
		parent,
		name,
		Vector3.new(diameter, diameter, diameter),
		CFrame.new(position),
		color,
		material
	)
	p.Shape = Enum.PartType.Ball
	return p
end

-- A square beam from `a` to `b`.
function Build.beam(
	parent: Instance,
	name: string,
	a: Vector3,
	b: Vector3,
	width: number,
	color: Color3,
	material: Enum.Material?
): Part
	local length = (b - a).Magnitude
	return Build.part(
		parent,
		name,
		Vector3.new(width, width, length),
		CFrame.lookAt((a + b) / 2, b),
		color,
		material
	)
end

function Build.pointLight(
	parent: BasePart,
	range: number,
	brightness: number,
	color: Color3,
	shadows: boolean?
)
	local light = Instance.new("PointLight")
	light.Range = range
	light.Brightness = brightness * Build.LIGHT_SCALE
	light.Color = color
	light.Shadows = shadows == true
	light.Parent = parent
	return light
end

-- An invisible part tagged "Pressurised": oxygen refills inside it.
-- shape "Cylinder" makes a round zone (for the domes).
function Build.airZone(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	round: boolean?
)
	local zone = Build.part(parent, name, size, cframe, Color3.new(1, 1, 1))
	if round then
		zone.Shape = Enum.PartType.Cylinder
	end
	zone.Transparency = 1
	Build.ghost(zone)
	zone.CastShadow = false
	CollectionService:AddTag(zone, Config.Oxygen.PRESSURISED_TAG)
	return zone
end

function Build.tag(instance: Instance, tag: string)
	CollectionService:AddTag(instance, tag)
end

-- Plain text on one face of a part.
function Build.text(
	target: BasePart,
	face: Enum.NormalId,
	text: string,
	color: Color3,
	font: Enum.Font?
): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.MaxDistance = 120
	gui.Parent = target

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = color
	label.TextScaled = true
	label.Font = font or Enum.Font.GothamBold
	label.Parent = gui
	return gui
end

-- A floating label above something, seen from far away.
function Build.sign(
	parent: Instance,
	position: Vector3,
	text: string,
	color: Color3,
	maxDistance: number?
)
	local anchor =
		Build.part(parent, "SignAnchor", Vector3.new(1, 1, 1), CFrame.new(position), color)
	anchor.Transparency = 1
	Build.ghost(anchor)

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(240, 40)
	gui.MaxDistance = maxDistance or 320
	gui.LightInfluence = 0
	gui.Parent = anchor

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.5
	label.TextScaled = true
	label.Font = Enum.Font.GothamBlack
	label.Parent = gui
end

-- Screens -----------------------------------------------------------------------

-- Kinds of made-up data a screen can show. Purely decoration.
export type ScreenKind = "bars" | "wave" | "orbit" | "grid" | "text"

local function corner(parent: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function header(frame: Frame, title: string, accent: Color3)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromScale(0.05, 0.03)
	label.Size = UDim2.fromScale(0.9, 0.14)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = accent
	label.Text = title
	label.Parent = frame

	local line = Instance.new("Frame")
	line.BorderSizePixel = 0
	line.BackgroundColor3 = accent
	line.BackgroundTransparency = 0.5
	line.Position = UDim2.fromScale(0.05, 0.18)
	line.Size = UDim2.new(0.9, 0, 0, 2)
	line.Parent = frame
end

local function bars(frame: Frame, rng: Random, accent: Color3)
	local count = 9
	for i = 1, count do
		local h = rng:NextNumber(0.15, 0.68)
		local bar = Instance.new("Frame")
		bar.BorderSizePixel = 0
		bar.BackgroundColor3 = accent
		bar.BackgroundTransparency = if i % 3 == 0 then 0.1 else 0.45
		bar.AnchorPoint = Vector2.new(0, 1)
		bar.Position = UDim2.fromScale(0.06 + (i - 1) * 0.098, 0.92)
		bar.Size = UDim2.fromScale(0.07, h)
		bar.Parent = frame
		corner(bar, 3)
	end
end

local function wave(frame: Frame, rng: Random, accent: Color3)
	local points = 26
	local phase = rng:NextNumber(0, math.pi * 2)
	for i = 1, points do
		local t = (i - 1) / (points - 1)
		local y = 0.58 + math.sin(t * math.pi * 4 + phase) * 0.18 + rng:NextNumber(-0.04, 0.04)
		local dot = Instance.new("Frame")
		dot.BorderSizePixel = 0
		dot.BackgroundColor3 = accent
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Position = UDim2.fromScale(0.06 + t * 0.88, y)
		dot.Size = UDim2.fromScale(0.03, 0.05)
		dot.Parent = frame
		corner(dot, 6)
	end
end

local function orbit(frame: Frame, rng: Random, accent: Color3)
	for i = 1, 3 do
		local ring = Instance.new("Frame")
		ring.BackgroundTransparency = 1
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromScale(0.5, 0.6)
		ring.Size = UDim2.fromScale(0.25 * i, 0.22 * i)
		ring.Parent = frame
		corner(ring, 400)
		local stroke = Instance.new("UIStroke")
		stroke.Color = accent
		stroke.Transparency = 0.2 + i * 0.15
		stroke.Thickness = 2
		stroke.Parent = ring
	end
	local planet = Instance.new("Frame")
	planet.BorderSizePixel = 0
	planet.BackgroundColor3 = Color3.fromRGB(150, 90, 210)
	planet.AnchorPoint = Vector2.new(0.5, 0.5)
	planet.Position = UDim2.fromScale(0.5, 0.6)
	planet.Size = UDim2.fromScale(0.12, 0.14)
	planet.Parent = frame
	corner(planet, 400)
	local angle = rng:NextNumber(0, math.pi * 2)
	local ship = Instance.new("Frame")
	ship.BorderSizePixel = 0
	ship.BackgroundColor3 = Color3.new(1, 1, 1)
	ship.AnchorPoint = Vector2.new(0.5, 0.5)
	ship.Position = UDim2.fromScale(0.5 + math.cos(angle) * 0.25, 0.6 + math.sin(angle) * 0.22)
	ship.Size = UDim2.fromScale(0.03, 0.04)
	ship.Parent = frame
	corner(ship, 400)
end

local function grid(frame: Frame, rng: Random, accent: Color3)
	for row = 0, 3 do
		for col = 0, 4 do
			local cell = Instance.new("Frame")
			cell.BorderSizePixel = 0
			cell.BackgroundColor3 = if rng:NextNumber() < 0.18
				then Color3.fromRGB(255, 190, 90)
				else accent
			cell.BackgroundTransparency = rng:NextNumber(0.25, 0.8)
			cell.Position = UDim2.fromScale(0.06 + col * 0.178, 0.26 + row * 0.17)
			cell.Size = UDim2.fromScale(0.15, 0.13)
			cell.Parent = frame
			corner(cell, 3)
		end
	end
end

local function lines(frame: Frame, rng: Random, accent: Color3)
	local words = {
		"PRESSURE 101.3 kPa",
		"O2 21.0 %",
		"CO2 0.04 %",
		"HULL TEMP 21.4 C",
		"RADIATION 0.31 mSv",
		"SIGNAL LOCK OK",
		"POWER 84.2 kW",
		"WATER 96 %",
	}
	for i = 1, 5 do
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromScale(0.06, 0.24 + (i - 1) * 0.14)
		label.Size = UDim2.fromScale(0.88, 0.11)
		label.Font = Enum.Font.Code
		label.TextScaled = true
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextColor3 = accent
		label.TextTransparency = if i == 1 then 0 else 0.25
		label.Text = words[rng:NextInteger(1, #words)]
		label.Parent = frame
	end
end

local screenSeed = 0

-- Puts a decorative data display on the Front face of `target`.
function Build.screen(target: BasePart, kind: ScreenKind, title: string, accent: Color3?)
	screenSeed += 1
	local rng = Random.new(screenSeed * 31)
	local color = accent or Build.COLORS.cyan

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0
	gui.Brightness = 0.9
	gui.MaxDistance = 90
	gui.Parent = target

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Build.COLORS.screen
	frame.BorderSizePixel = 0
	frame.Parent = gui
	header(frame, title, color)

	if kind == "bars" then
		bars(frame, rng, color)
	elseif kind == "wave" then
		wave(frame, rng, color)
	elseif kind == "orbit" then
		orbit(frame, rng, color)
	elseif kind == "grid" then
		grid(frame, rng, color)
	else
		lines(frame, rng, color)
	end
	return gui
end

return Build
