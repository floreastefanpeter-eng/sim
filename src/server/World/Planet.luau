--!strict
-- The planet: dark purple rock terrain with a few grey patches, a black
-- starry sky and a hard white sun. Everything is built from code when the server starts, so it stays in
-- Git and Rojo (Rojo syncs scripts, not terrain).
--
-- The ground is flat around the base (radius Config.World.FLAT_RADIUS),
-- rolls into dunes, craters and rock spires further out, and rises into a
-- ring of mountains at the edge of the map. Pure noise, no vegetation.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any

local WorldConfig = Config.World

local VOXEL = 4
-- Terrain is written in square chunks of this many voxel columns.
local CHUNK = 64
local MIN_Y = -24
local MAX_Y = 160

local Planet = {}

-- Colours for each terrain material: a deep dark purple ground, slightly
-- lighter purple rock, near-black basalt underneath, darker trails, and a
-- dusty grey used only for a few rare patches.
local MATERIAL_COLORS: { [Enum.Material]: Color3 } = {
	[Enum.Material.Ground] = Color3.fromRGB(56, 32, 82),
	[Enum.Material.Rock] = Color3.fromRGB(72, 44, 102),
	[Enum.Material.Basalt] = Color3.fromRGB(30, 18, 44),
	[Enum.Material.Slate] = Color3.fromRGB(40, 24, 60),
	[Enum.Material.Salt] = Color3.fromRGB(118, 114, 126),
}

type Crater = { x: number, z: number, radius: number, depth: number }
type Segment = { ax: number, az: number, bx: number, bz: number }

local function smoothstep(edge0: number, edge1: number, x: number): number
	local t = math.clamp((x - edge0) / (edge1 - edge0), 0, 1)
	return t * t * (3 - 2 * t)
end

local function distanceToSegment(px: number, pz: number, s: Segment): number
	local dx, dz = s.bx - s.ax, s.bz - s.az
	local lengthSq = dx * dx + dz * dz
	local t = if lengthSq > 0
		then math.clamp(((px - s.ax) * dx + (pz - s.az) * dz) / lengthSq, 0, 1)
		else 0
	local cx, cz = s.ax + dx * t, s.az + dz * t
	return math.sqrt((px - cx) ^ 2 + (pz - cz) ^ 2)
end

local function makeCraters(rng: Random): { Crater }
	local craters: { Crater } = {}
	local tries = 0
	while #craters < 14 and tries < 200 do
		tries += 1
		local angle = rng:NextNumber(0, math.pi * 2)
		local distance =
			rng:NextNumber(WorldConfig.FLAT_RADIUS + 90, WorldConfig.MAP_HALF_SIZE - 140)
		local radius = rng:NextNumber(18, 55)
		table.insert(craters, {
			x = math.cos(angle) * distance,
			z = math.sin(angle) * distance,
			radius = radius,
			depth = radius * rng:NextNumber(0.25, 0.4),
		})
	end
	return craters
end

-- Ground height at (x, z) in studs. 0 is the base's ground level.
local function heightAt(x: number, z: number, seed: number, craters: { Crater }): number
	local distance = math.sqrt(x * x + z * z)
	local h = math.noise(x / 260, z / 260, seed) * 26
		+ math.noise(x / 90, z / 90, seed + 11) * 9
		+ math.noise(x / 28, z / 28, seed + 23) * 2.5
	h += 6

	for _, crater in craters do
		local d = math.sqrt((x - crater.x) ^ 2 + (z - crater.z) ^ 2) / crater.radius
		if d < 1.35 then
			-- Bowl inside, raised rim just outside.
			local bowl = if d < 1 then -crater.depth * (1 - d * d) else 0
			local rim = crater.depth * 0.35 * math.exp(-((d - 1) * 6) ^ 2)
			h += bowl + rim
		end
	end

	-- Ring of mountains at the map edge so the world feels closed in.
	local edge =
		smoothstep(WorldConfig.MAP_HALF_SIZE - 260, WorldConfig.MAP_HALF_SIZE - 40, distance)
	if edge > 0 then
		local ridge = 1 - math.abs(math.noise(x / 120, z / 120, seed + 37))
		h += edge * (50 + ridge * 80)
	end

	-- Flat pad for the base, blending into the wild ground.
	local wild = smoothstep(WorldConfig.FLAT_RADIUS, WorldConfig.FLAT_RADIUS + 110, distance)
	return h * wild
end

local function writeTerrain()
	local terrain = workspace.Terrain
	local rng = Random.new(WorldConfig.SEED)
	local seed = WorldConfig.SEED % 1000 + 0.5
	local craters = makeCraters(rng)

	-- Dark paths from the airlock and rover bay out to the work sites.
	local paths: { Segment } = {}
	for _, path in WorldConfig.PATHS do
		table.insert(paths, { ax = path[1].X, az = path[1].Y, bx = path[2].X, bz = path[2].Y })
	end

	local half = WorldConfig.MAP_HALF_SIZE
	local columns = math.ceil(half * 2 / VOXEL)
	local layers = math.ceil((MAX_Y - MIN_Y) / VOXEL)

	for chunkX = 0, columns - 1, CHUNK do
		for chunkZ = 0, columns - 1, CHUNK do
			local sizeX = math.min(CHUNK, columns - chunkX)
			local sizeZ = math.min(CHUNK, columns - chunkZ)
			local materials = table.create(sizeX)
			local occupancies = table.create(sizeX)

			for i = 1, sizeX do
				local x = -half + (chunkX + i - 0.5) * VOXEL
				local matX = table.create(layers)
				local occX = table.create(layers)
				for j = 1, layers do
					matX[j] = table.create(sizeZ, Enum.Material.Air)
					occX[j] = table.create(sizeZ, 0)
				end

				for k = 1, sizeZ do
					local z = -half + (chunkZ + k - 0.5) * VOXEL
					local h = heightAt(x, z, seed, craters)
					-- Steepness decides bare rock vs dusty ground.
					local slope = math.abs(heightAt(x + VOXEL, z, seed, craters) - h)
						+ math.abs(heightAt(x, z + VOXEL, seed, craters) - h)

					local surface = Enum.Material.Ground
					if slope > 3.5 then
						surface = Enum.Material.Rock
					elseif math.noise(x / 34, z / 34, seed + 51) > 0.58 then
						-- Rare grey patches.
						surface = Enum.Material.Salt
					end
					if surface == Enum.Material.Ground then
						for _, path in paths do
							if distanceToSegment(x, z, path) < 5 then
								surface = Enum.Material.Slate
								break
							end
						end
					end

					for j = 1, layers do
						local bottom = MIN_Y + (j - 1) * VOXEL
						local fill = math.clamp((h - bottom) / VOXEL, 0, 1)
						if fill <= 0 then
							break
						end
						occX[j][k] = fill
						matX[j][k] = if h - bottom > VOXEL * 2
							then Enum.Material.Basalt
							else surface
					end
				end
				materials[i] = matX
				occupancies[i] = occX
			end

			local min = Vector3.new(-half + chunkX * VOXEL, MIN_Y, -half + chunkZ * VOXEL)
			local max = min + Vector3.new(sizeX * VOXEL, layers * VOXEL, sizeZ * VOXEL)
			terrain:WriteVoxels(Region3.new(min, max), VOXEL, materials, occupancies)
			-- Give the server a breather between chunks.
			task.wait()
		end
	end

	-- Rock spires and boulders scattered outside the base.
	for _ = 1, 40 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local distance = rng:NextNumber(WorldConfig.FLAT_RADIUS + 60, half - 120)
		local x, z = math.cos(angle) * distance, math.sin(angle) * distance
		local y = heightAt(x, z, seed, craters)
		local height = rng:NextNumber(18, 60)
		local radius = rng:NextNumber(3, 9)
		local lean = CFrame.Angles(rng:NextNumber(-0.25, 0.25), 0, rng:NextNumber(-0.25, 0.25))
		terrain:FillCylinder(
			CFrame.new(x, y + height / 2 - 2, z) * lean,
			height,
			radius,
			Enum.Material.Rock
		)
		terrain:FillBall(Vector3.new(x, y + height - 2, z), radius * 1.2, Enum.Material.Rock)
	end
	for _ = 1, 160 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local distance = rng:NextNumber(WorldConfig.FLAT_RADIUS + 15, half - 60)
		local x, z = math.cos(angle) * distance, math.sin(angle) * distance
		local y = heightAt(x, z, seed, craters)
		terrain:FillBall(
			Vector3.new(x, y, z),
			rng:NextNumber(2, 7),
			if rng:NextNumber() < 0.3 then Enum.Material.Basalt else Enum.Material.Rock
		)
	end
end

local function setLighting()
	-- Replace whatever sky and effects the place came with.
	for _, child in Lighting:GetChildren() do
		if
			child:IsA("Sky")
			or child:IsA("Atmosphere")
			or child:IsA("Clouds")
			or child:IsA("PostEffect")
		then
			child:Destroy()
		end
	end

	-- Space-dark sky full of stars. Roblox only draws stars at night, so the
	-- clock is set to night and the moon wears the sun's picture: a strong
	-- white sun in a black, starry sky.
	Lighting.ClockTime = WorldConfig.CLOCK_TIME
	Lighting.GeographicLatitude = 28
	Lighting.Brightness = WorldConfig.LIGHT_BRIGHTNESS
	Lighting.ExposureCompensation = WorldConfig.EXPOSURE
	Lighting.ColorShift_Top = Color3.fromRGB(255, 255, 255)
	Lighting.ColorShift_Bottom = Color3.fromRGB(0, 0, 0)
	Lighting.Ambient = Color3.fromRGB(26, 22, 24)
	Lighting.OutdoorAmbient = WorldConfig.OUTDOOR_AMBIENT
	Lighting.EnvironmentDiffuseScale = 0.35
	Lighting.EnvironmentSpecularScale = 0.5
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.05
	Lighting.FogEnd = 100000

	local sky = Instance.new("Sky")
	sky.Name = "PlanetSky"
	sky.StarCount = WorldConfig.STAR_COUNT
	sky.CelestialBodiesShown = true
	sky.MoonTextureId = "rbxasset://sky/sun.jpg"
	sky.MoonAngularSize = WorldConfig.SUN_SIZE
	sky.SunAngularSize = WorldConfig.SUN_SIZE
	sky.Parent = Lighting

	-- Almost no air: a faint violet glow on the horizon, black above.
	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.22
	atmosphere.Offset = 0
	atmosphere.Color = Color3.fromRGB(70, 40, 110)
	atmosphere.Decay = Color3.fromRGB(20, 8, 36)
	atmosphere.Glare = 0
	atmosphere.Haze = 0
	atmosphere.Parent = Lighting

	-- Bloom makes the sun, the neon strips and the lasers glow.
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.5
	bloom.Size = 24
	bloom.Threshold = 1.5
	bloom.Parent = Lighting

	local rays = Instance.new("SunRaysEffect")
	rays.Intensity = 0.12
	rays.Spread = 0.6
	rays.Parent = Lighting

	local grade = Instance.new("ColorCorrectionEffect")
	grade.Contrast = 0.1
	grade.Saturation = 0.05
	grade.TintColor = Color3.fromRGB(255, 248, 240)
	grade.Parent = Lighting
end

-- Lighting and gravity are instant; terrain takes a few seconds and yields.
function Planet.setScene()
	setLighting()
	workspace.Gravity = WorldConfig.GRAVITY
	local terrain = workspace.Terrain
	terrain.Decoration = false
	for material, color in MATERIAL_COLORS do
		terrain:SetMaterialColor(material, color)
	end
end

function Planet.buildTerrain()
	writeTerrain()
end

return Planet
