--!strict
-- Furniture for the crew quarters, built from parts. Like World/Decor.luau,
-- every builder takes a CFrame on the floor (bottom centre of the item)
-- whose LookVector is the side the item faces. Each item fits inside its
-- footprint from Shared/Cosmetics.luau.

local ServerScriptService = game:GetService("ServerScriptService")

local World = ServerScriptService:WaitForChild("Server"):WaitForChild("World")
local Build = require(World:WaitForChild("Build"))
local Decor = require(World:WaitForChild("Decor"))

local C = Build.COLORS
local WARM = Color3.fromRGB(255, 210, 160)
local WOOD = Color3.fromRGB(140, 100, 68)
local FABRIC = Color3.fromRGB(86, 104, 140)

local Furniture = {}

type Builder = (Model, CFrame) -> ()

local function bed(m: Model, cf: CFrame)
	-- Footprint 5 x 8: the head end is at the back (+Z).
	Build.part(m, "Frame", Vector3.new(5, 1.2, 8), cf * CFrame.new(0, 0.6, 0), C.hull)
	Build.part(
		m,
		"Mattress",
		Vector3.new(4.6, 0.7, 7.6),
		cf * CFrame.new(0, 1.55, 0),
		Color3.fromRGB(236, 232, 226),
		Enum.Material.Fabric
	)
	Build.part(
		m,
		"Blanket",
		Vector3.new(4.7, 0.25, 5),
		cf * CFrame.new(0, 1.95, -1.3),
		FABRIC,
		Enum.Material.Fabric
	)
	Build.part(
		m,
		"Pillow",
		Vector3.new(3.2, 0.5, 1.4),
		cf * CFrame.new(0, 2.1, 3),
		Color3.fromRGB(245, 245, 248),
		Enum.Material.Fabric
	)
	Build.part(m, "Headboard", Vector3.new(5, 4, 0.5), cf * CFrame.new(0, 2, 3.75), C.hullShade)
	local lamp =
		Build.neon(m, "ReadingLight", Vector3.new(2, 0.15, 0.3), cf * CFrame.new(0, 3.9, 3.4), WARM)
	Build.pointLight(lamp, 8, 0.6, WARM)
end

local function desk(m: Model, cf: CFrame)
	Build.part(
		m,
		"Top",
		Vector3.new(6, 0.25, 3),
		cf * CFrame.new(0, 2.6, 0),
		WOOD,
		Enum.Material.Wood
	)
	for _, x in { -2.7, 2.7 } do
		Build.part(m, "Leg", Vector3.new(0.3, 2.5, 2.6), cf * CFrame.new(x, 1.25, 0), C.graphite)
	end
	Build.part(m, "Monitor", Vector3.new(2.6, 1.6, 0.15), cf * CFrame.new(0, 3.75, 0.9), C.graphite)
	local screen = Build.part(
		m,
		"Screen",
		Vector3.new(2.4, 1.4, 0.05),
		cf * CFrame.new(0, 3.75, 0.8),
		C.screen
	)
	Build.screen(screen, "orbit", "HOME", Color3.fromRGB(255, 176, 96))
	Build.part(
		m,
		"Keyboard",
		Vector3.new(1.8, 0.08, 0.6),
		cf * CFrame.new(0, 2.76, -0.4),
		C.graphiteLight
	)
end

local function chair(m: Model, cf: CFrame)
	Build.column(m, "Stem", cf.Position, 1.6, 0.4, C.graphite)
	Build.disc(m, "Foot", (cf * CFrame.new(0, 0.15, 0)).Position, 1.8, 0.15, C.graphite)
	Build.part(
		m,
		"Seat",
		Vector3.new(1.8, 0.35, 1.8),
		cf * CFrame.new(0, 1.75, 0),
		FABRIC,
		Enum.Material.Fabric
	)
	Build.part(
		m,
		"Back",
		Vector3.new(1.8, 1.8, 0.3),
		cf * CFrame.new(0, 2.8, 0.8),
		FABRIC,
		Enum.Material.Fabric
	)
end

local function lamp(m: Model, cf: CFrame)
	Build.disc(m, "Foot", (cf * CFrame.new(0, 0.15, 0)).Position, 1.6, 0.15, C.graphite)
	Build.column(m, "Pole", cf.Position, 5.2, 0.2, C.graphite, Enum.Material.Metal)
	local shade = Build.column(
		m,
		"Shade",
		(cf * CFrame.new(0, 5, 0)).Position,
		1.2,
		1.6,
		Color3.fromRGB(245, 228, 200),
		Enum.Material.Fabric
	)
	shade.CastShadow = false
	local bulb =
		Build.ball(m, "Bulb", 0.6, (cf * CFrame.new(0, 5.4, 0)).Position, WARM, Enum.Material.Neon)
	Build.pointLight(bulb, 16, 0.9, WARM, true)
end

local function plant(m: Model, cf: CFrame)
	Decor.plant(m, cf.Position, 0.9)
end

local function rug(m: Model, cf: CFrame)
	Build.disc(
		m,
		"Rug",
		(cf * CFrame.new(0, 0.06, 0)).Position,
		8,
		0.06,
		Color3.fromRGB(120, 86, 150),
		Enum.Material.Fabric
	)
	Build.disc(
		m,
		"Inner",
		(cf * CFrame.new(0, 0.08, 0)).Position,
		5.6,
		0.04,
		Color3.fromRGB(196, 160, 220),
		Enum.Material.Fabric
	)
	for _, child in m:GetChildren() do
		if child:IsA("BasePart") then
			child.CanCollide = false
		end
	end
end

local function beanbag(m: Model, cf: CFrame)
	local bag = Build.part(
		m,
		"Bag",
		Vector3.new(3, 2.2, 3),
		cf * CFrame.new(0, 1.1, 0),
		Color3.fromRGB(230, 120, 70),
		Enum.Material.Fabric
	)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = bag
end

local function coffeeTable(m: Model, cf: CFrame)
	Decor.coffeeTable(m, cf.Position)
end

local function bookshelf(m: Model, cf: CFrame)
	Build.part(
		m,
		"Back",
		Vector3.new(6, 7, 0.3),
		cf * CFrame.new(0, 3.5, 0.85),
		WOOD,
		Enum.Material.Wood
	)
	for _, x in { -2.9, 2.9 } do
		Build.part(
			m,
			"Side",
			Vector3.new(0.25, 7, 2),
			cf * CFrame.new(x, 3.5, 0),
			WOOD,
			Enum.Material.Wood
		)
	end
	local rng = Random.new(5)
	local colors = {
		Color3.fromRGB(170, 60, 60),
		Color3.fromRGB(60, 100, 170),
		Color3.fromRGB(220, 190, 90),
		Color3.fromRGB(70, 140, 90),
		Color3.fromRGB(230, 230, 230),
	}
	for shelf = 0, 3 do
		local y = 0.2 + shelf * 1.75
		Build.part(
			m,
			"Shelf",
			Vector3.new(5.6, 0.2, 1.8),
			cf * CFrame.new(0, y, 0),
			WOOD,
			Enum.Material.Wood
		)
		if shelf < 3 then
			local x = -2.6
			while x < 2.3 do
				local w = rng:NextNumber(0.25, 0.45)
				local h = rng:NextNumber(0.9, 1.4)
				Build.part(
					m,
					"Book",
					Vector3.new(w, h, 1.2),
					cf * CFrame.new(x + w / 2, y + 0.1 + h / 2, 0.1),
					colors[rng:NextInteger(1, #colors)]
				)
				x += w + 0.04
			end
		end
	end
end

local function sofa(m: Model, cf: CFrame)
	Decor.sofa(m, cf, 7.6, Color3.fromRGB(70, 96, 140))
end

local function plush(m: Model, cf: CFrame)
	local purple = Color3.fromRGB(150, 100, 220)
	Build.ball(m, "Body", 1.4, (cf * CFrame.new(0, 0.7, 0)).Position, purple, Enum.Material.Fabric)
	Build.ball(m, "Head", 1.1, (cf * CFrame.new(0, 1.75, 0)).Position, purple, Enum.Material.Fabric)
	for _, x in { -0.22, 0.22 } do
		Build.ball(
			m,
			"Eye",
			0.25,
			(cf * CFrame.new(x, 1.85, -0.48)).Position,
			Color3.new(0.05, 0.05, 0.08)
		)
		Build.beam(
			m,
			"Antenna",
			(cf * CFrame.new(x, 2.2, 0)).Position,
			(cf * CFrame.new(x * 2, 2.8, 0)).Position,
			0.08,
			purple
		)
		Build.ball(
			m,
			"AntennaTip",
			0.22,
			(cf * CFrame.new(x * 2, 2.85, 0)).Position,
			Color3.fromRGB(120, 255, 200),
			Enum.Material.Neon
		)
	end
end

local function aquarium(m: Model, cf: CFrame)
	Build.part(m, "Stand", Vector3.new(6, 2.4, 3), cf * CFrame.new(0, 1.2, 0), C.graphite)
	local glass = Build.part(
		m,
		"Tank",
		Vector3.new(5.8, 3, 2.8),
		cf * CFrame.new(0, 3.9, 0),
		Color3.fromRGB(140, 200, 230),
		Enum.Material.Glass
	)
	glass.Transparency = 0.6
	local water = Build.part(
		m,
		"Water",
		Vector3.new(5.6, 2.6, 2.6),
		cf * CFrame.new(0, 3.8, 0),
		Color3.fromRGB(40, 120, 170),
		Enum.Material.Glass
	)
	water.Transparency = 0.5
	Build.ghost(water)
	Build.part(
		m,
		"Sand",
		Vector3.new(5.6, 0.3, 2.6),
		cf * CFrame.new(0, 2.55, 0),
		Color3.fromRGB(200, 180, 140),
		Enum.Material.Sand
	)
	local colors = {
		Color3.fromRGB(255, 140, 60),
		Color3.fromRGB(255, 220, 80),
		Color3.fromRGB(110, 200, 255),
	}
	for i, color in colors do
		local fish = Build.part(
			m,
			"Fish",
			Vector3.new(0.6, 0.35, 0.15),
			cf * CFrame.new(-1.8 + i * 0.9, 3.3 + (i % 2) * 0.8, 0.3 - i * 0.2),
			color,
			Enum.Material.Neon
		)
		Build.ghost(fish)
	end
	local light = Build.neon(
		m,
		"Light",
		Vector3.new(5.8, 0.15, 2.8),
		cf * CFrame.new(0, 5.45, 0),
		Color3.fromRGB(170, 230, 255)
	)
	Build.pointLight(light, 10, 0.6, Color3.fromRGB(120, 200, 255))
end

local function telescope(m: Model, cf: CFrame)
	for i = 0, 2 do
		local a = math.rad(i * 120)
		Build.beam(
			m,
			"Leg",
			(cf * CFrame.new(math.cos(a) * 1.3, 0, math.sin(a) * 1.3)).Position,
			(cf * CFrame.new(0, 3.4, 0)).Position,
			0.15,
			C.graphite
		)
	end
	local tube = CFrame.new((cf * CFrame.new(0, 3.9, 0)).Position)
		* cf.Rotation
		* CFrame.Angles(math.rad(35), 0, 0)
	Build.part(m, "Tube", Vector3.new(0.7, 0.7, 3.6), tube, C.hull)
	Build.part(
		m,
		"Lens",
		Vector3.new(0.75, 0.75, 0.2),
		tube * CFrame.new(0, 0, -1.8),
		Color3.fromRGB(230, 182, 60),
		Enum.Material.Metal
	)
	Build.part(m, "Eyepiece", Vector3.new(0.3, 0.3, 0.6), tube * CFrame.new(0, 0, 2), C.graphite)
end

local function globe(m: Model, cf: CFrame)
	Build.column(m, "Pedestal", cf.Position, 2.4, 1.6, C.graphite, Enum.Material.Metal)
	Build.disc(
		m,
		"Glow",
		(cf * CFrame.new(0, 2.45, 0)).Position,
		1.4,
		0.06,
		C.mint,
		Enum.Material.Neon
	)
	local planet = Build.ball(
		m,
		"HoloPlanet",
		2.2,
		(cf * CFrame.new(0, 3.8, 0)).Position,
		Color3.fromRGB(170, 110, 255),
		Enum.Material.ForceField
	)
	Build.ghost(planet)
	planet.CastShadow = false
	planet:SetAttribute("SpinSpeed", 20)
	Build.tag(planet, "BaseSpin")
	Build.pointLight(planet, 8, 0.6, Color3.fromRGB(170, 110, 255))
end

local function arcade(m: Model, cf: CFrame)
	local body = Color3.fromRGB(40, 36, 70)
	Build.part(m, "Cabinet", Vector3.new(3, 6.4, 2.6), cf * CFrame.new(0, 3.2, 0.2), body)
	Build.part(m, "Panel", Vector3.new(3, 0.3, 1), cf * CFrame.new(0, 3.4, -1.4), body)
	local screen = Build.part(
		m,
		"Screen",
		Vector3.new(2.4, 1.8, 0.05),
		cf * CFrame.new(0, 4.6, -1.13),
		C.screen
	)
	Build.screen(screen, "grid", "COMET RUN", Color3.fromRGB(255, 90, 200))
	Build.neon(
		m,
		"Marquee",
		Vector3.new(3, 0.8, 0.1),
		cf * CFrame.new(0, 6.1, -1.15),
		Color3.fromRGB(255, 90, 200)
	)
	for i, color in { Color3.fromRGB(255, 80, 80), Color3.fromRGB(80, 200, 255) } do
		Build.ball(
			m,
			"Button",
			0.3,
			(cf * CFrame.new(-0.2 + i * 0.5, 3.6, -1.5)).Position,
			color,
			Enum.Material.Neon
		)
	end
	Build.column(m, "Stick", (cf * CFrame.new(-0.8, 3.55, -1.5)).Position, 0.5, 0.15, C.graphite)
end

local function trophy(m: Model, cf: CFrame)
	Build.part(m, "Stand", Vector3.new(3, 3, 2), cf * CFrame.new(0, 1.5, 0), C.graphite)
	local gold = Color3.fromRGB(230, 182, 60)
	Build.column(
		m,
		"Stem",
		(cf * CFrame.new(0, 3, 0)).Position,
		0.8,
		0.35,
		gold,
		Enum.Material.Metal
	)
	local cup =
		Build.ball(m, "Cup", 1.3, (cf * CFrame.new(0, 4.3, 0)).Position, gold, Enum.Material.Metal)
	cup.Reflectance = 0.2
	Build.disc(m, "Base", (cf * CFrame.new(0, 3.1, 0)).Position, 1, 0.15, gold, Enum.Material.Metal)
	local spot =
		Build.neon(m, "Spot", Vector3.new(2.6, 0.1, 0.1), cf * CFrame.new(0, 3.02, -0.95), WARM)
	Build.pointLight(spot, 6, 0.5, WARM)
end

local BUILDERS: { [string]: Builder } = {
	bed = bed,
	desk = desk,
	chair = chair,
	lamp = lamp,
	plant = plant,
	rug = rug,
	beanbag = beanbag,
	coffee_table = coffeeTable,
	bookshelf = bookshelf,
	sofa = sofa,
	plush = plush,
	aquarium = aquarium,
	telescope = telescope,
	globe = globe,
	arcade = arcade,
	trophy = trophy,
}

-- Builds one piece of furniture into a new model under parent. nil if the
-- id has no builder.
function Furniture.build(itemId: string, parent: Instance, cf: CFrame): Model?
	local builder = BUILDERS[itemId]
	if not builder then
		return nil
	end
	local m = Instance.new("Model")
	m.Name = itemId
	builder(m, cf)
	m.WorldPivot = cf
	m.Parent = parent
	return m
end

function Furniture.has(itemId: string): boolean
	return BUILDERS[itemId] ~= nil
end

return Furniture
