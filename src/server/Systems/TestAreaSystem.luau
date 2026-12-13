--!strict
-- Builds a tiny test station so life support can be play-tested on an empty
-- Baseplate in Studio:
--
--   * a closed room with a doorway, centred on the spawn, filled with an
--     invisible "Pressurised" box (oxygen refills inside)
--   * an oxygen refill station out on the open ground
--   * a row of task consoles (one per daily-task step) in front of the room
--
-- It only runs in Studio, only when Config.BUILD_TEST_AREA_IN_STUDIO is true
-- and the planet base (Config.World.BUILD_PLANET_BASE) is turned off,
-- and only when the place has no Pressurised parts yet. Once you build your
-- own station and tag it, this stops building and gets out of the way.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local DailyTasks = require(Shared:WaitForChild("DailyTasks"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log")) :: any

local OxygenConfig = Config.Oxygen
local TaskConfig = Config.Tasks

-- Room size inside the walls, in studs.
local ROOM_WIDTH = 32
local ROOM_HEIGHT = 14
local WALL = 1
local DOOR_WIDTH = 8
local DOOR_HEIGHT = 10
-- How far from the room's centre the refill station stands.
local STATION_DISTANCE = 60
-- How far in front of the room the row of task consoles stands, and the gap
-- between consoles.
local CONSOLE_DISTANCE = 32
local CONSOLE_SPACING = 7

local TestAreaSystem = {}

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	position: Vector3,
	color: Color3
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.Position = position
	part.Color = color
	part.Material = Enum.Material.Metal
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function addSign(part: BasePart, face: Enum.NormalId, text: string, color: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = color
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Parent = gui
end

-- Height of the ground at the world origin, ignoring spawn pads.
local function findGroundY(): number
	local params = RaycastParams.new()
	local spawns = {}
	for _, descendant in workspace:GetDescendants() do
		if descendant:IsA("SpawnLocation") then
			table.insert(spawns, descendant)
		end
	end
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = spawns
	local hit = workspace:Raycast(Vector3.new(0, 200, 0), Vector3.new(0, -400, 0), params)
	return if hit then hit.Position.Y else 0
end

local function hasSpawn(): boolean
	for _, descendant in workspace:GetDescendants() do
		if descendant:IsA("SpawnLocation") then
			return true
		end
	end
	return false
end

local function build()
	local groundY = findGroundY()
	local model = Instance.new("Model")
	model.Name = "OxygenTestArea"

	local wallColor = Color3.fromRGB(200, 204, 210)
	local half = ROOM_WIDTH / 2 + WALL / 2
	local wallY = groundY + ROOM_HEIGHT / 2
	local outer = ROOM_WIDTH + WALL * 2

	-- Back and side walls.
	makePart(
		model,
		"BackWall",
		Vector3.new(outer, ROOM_HEIGHT, WALL),
		Vector3.new(0, wallY, -half),
		wallColor
	)
	makePart(
		model,
		"LeftWall",
		Vector3.new(WALL, ROOM_HEIGHT, ROOM_WIDTH),
		Vector3.new(-half, wallY, 0),
		wallColor
	)
	makePart(
		model,
		"RightWall",
		Vector3.new(WALL, ROOM_HEIGHT, ROOM_WIDTH),
		Vector3.new(half, wallY, 0),
		wallColor
	)

	-- Front wall with a doorway (two side pieces and a piece above the door).
	local sideWidth = (outer - DOOR_WIDTH) / 2
	local sideX = DOOR_WIDTH / 2 + sideWidth / 2
	makePart(
		model,
		"FrontWallLeft",
		Vector3.new(sideWidth, ROOM_HEIGHT, WALL),
		Vector3.new(-sideX, wallY, half),
		wallColor
	)
	makePart(
		model,
		"FrontWallRight",
		Vector3.new(sideWidth, ROOM_HEIGHT, WALL),
		Vector3.new(sideX, wallY, half),
		wallColor
	)
	local lintelHeight = ROOM_HEIGHT - DOOR_HEIGHT
	local lintel = makePart(
		model,
		"FrontWallAboveDoor",
		Vector3.new(DOOR_WIDTH, lintelHeight, WALL),
		Vector3.new(0, groundY + DOOR_HEIGHT + lintelHeight / 2, half),
		wallColor
	)
	-- In Roblox the "Front" face points to -Z, so the outside of this wall (+Z)
	-- is the "Back" face.
	addSign(lintel, Enum.NormalId.Back, "HAB MODULE: AIR INSIDE", Color3.fromRGB(120, 230, 255))

	-- Roof with a light.
	local roof = makePart(
		model,
		"Roof",
		Vector3.new(outer, WALL, outer),
		Vector3.new(0, groundY + ROOM_HEIGHT + WALL / 2, 0),
		wallColor
	)
	local light = Instance.new("PointLight")
	light.Range = 30
	light.Brightness = 1.5
	light.Parent = roof

	-- The pressurised area: an invisible box filling the room. It is faintly
	-- tinted in the test area so you can see where the air is.
	local air = makePart(
		model,
		"PressurisedArea",
		Vector3.new(ROOM_WIDTH, ROOM_HEIGHT, ROOM_WIDTH),
		Vector3.new(0, groundY + ROOM_HEIGHT / 2, 0),
		Color3.fromRGB(120, 230, 255)
	)
	air.Material = Enum.Material.ForceField
	air.Transparency = 0.9
	air.CanCollide = false
	air.CanQuery = false
	air.CanTouch = false
	air.CastShadow = false
	CollectionService:AddTag(air, OxygenConfig.PRESSURISED_TAG)

	-- Refill station out on the open ground, straight out of the door.
	local stationColor = Color3.fromRGB(60, 200, 120)
	local station = makePart(
		model,
		"OxygenStation",
		Vector3.new(3, 6, 3),
		Vector3.new(0, groundY + 3, STATION_DISTANCE),
		stationColor
	)
	addSign(station, Enum.NormalId.Front, "O2", Color3.new(1, 1, 1))
	local glow = makePart(
		model,
		"OxygenStationLight",
		Vector3.new(3.2, 0.6, 3.2),
		Vector3.new(0, groundY + 6.3, STATION_DISTANCE),
		stationColor
	)
	glow.Material = Enum.Material.Neon
	CollectionService:AddTag(station, OxygenConfig.REFILL_STATION_TAG)

	-- One console per daily-task step, in a row in front of the door.
	local stations = DailyTasks.allStations()
	local startX = -(#stations - 1) * CONSOLE_SPACING / 2
	for index, stationId in stations do
		local def, stepIndex = DailyTasks.forStation(stationId)
		local console = makePart(
			model,
			`Console_{stationId}`,
			Vector3.new(3, 4, 2),
			Vector3.new(startX + (index - 1) * CONSOLE_SPACING, groundY + 2, CONSOLE_DISTANCE),
			Color3.fromRGB(70, 80, 110)
		)
		console:SetAttribute(TaskConfig.STATION_ID_ATTRIBUTE, stationId)
		CollectionService:AddTag(console, TaskConfig.STATION_TAG)
		if def and stepIndex then
			-- The Front face (-Z) looks back towards the room.
			addSign(console, Enum.NormalId.Front, def.steps[stepIndex].action, Color3.new(1, 1, 1))
		end
	end

	if not hasSpawn() then
		local spawn = Instance.new("SpawnLocation")
		spawn.Anchored = true
		spawn.Size = Vector3.new(6, 1, 6)
		spawn.Position = Vector3.new(0, groundY + 0.5, 0)
		spawn.Parent = model
	end

	model.Parent = workspace
	Log.info(
		"TestAreaSystem",
		"Built the test area. Walk out of the door to lose air; walk back in or use the O2 station to refill. Task consoles stand in a row outside the door."
	)
end

function TestAreaSystem.init()
	if
		not RunService:IsStudio()
		or not Config.BUILD_TEST_AREA_IN_STUDIO
		or Config.World.BUILD_PLANET_BASE
	then
		return
	end
	if #CollectionService:GetTagged(OxygenConfig.PRESSURISED_TAG) > 0 then
		return
	end
	build()
end

return TestAreaSystem
