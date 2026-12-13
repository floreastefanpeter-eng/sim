--!strict
-- Builds the world when the server starts: the base first (so players spawn
-- on a floor straight away), then lighting, then the planet's terrain, which
-- takes a few seconds and fills in around the base.
--
-- Turn it off with Config.World.BUILD_PLANET_BASE = false. It also leaves the
-- place alone if Workspace already has a model called "PlanetBase", so you
-- can save a copy into your place and edit it by hand later.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log")) :: any

local World = script.Parent.Parent:WaitForChild("World")
local Base = require(World:WaitForChild("Base"))
local Planet = require(World:WaitForChild("Planet"))

local WorldSystem = {}

local enabled = false

-- The default Baseplate template has a big grey floor and a spawn pad at the
-- centre. Hide them for this play session (your saved place is untouched).
local function clearTemplate()
	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate and baseplate:IsA("BasePart") then
		baseplate:Destroy()
	end
	for _, descendant in workspace:GetDescendants() do
		if descendant:IsA("SpawnLocation") and descendant.Name ~= "BaseSpawn" then
			descendant.Enabled = false
			descendant.Transparency = 1
			descendant.CanCollide = false
			for _, decal in descendant:GetChildren() do
				if decal:IsA("Decal") then
					decal:Destroy()
				end
			end
		end
	end
end

function WorldSystem.init()
	if not Config.World.BUILD_PLANET_BASE or workspace:FindFirstChild("PlanetBase") then
		return
	end
	enabled = true
	clearTemplate()
	Base.build()
	Planet.setScene()
end

function WorldSystem.start()
	if not enabled then
		return
	end
	local started = os.clock()
	Planet.buildTerrain()
	-- Caves and mineral deposits wait for this before digging into it.
	workspace:SetAttribute("PlanetTerrainReady", true)
	Log.info(
		"WorldSystem",
		`Planet terrain built in {string.format("%.1f", os.clock() - started)} s`
	)
end

return WorldSystem
