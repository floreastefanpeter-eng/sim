--!strict
-- One crew quarters room: tiled floor, walls in the room theme's colours, a
-- big window on the far wall, warm ceiling lights, the door back to the
-- base, and an Items folder the furniture goes in.
--
-- The room's floor origin (middle of the floor, on its top surface) is the
-- part named "Origin"; positions in Shared/RoomLayout.luau are relative to
-- it. The shell is a separate model so a new theme can repaint the room
-- without touching the furniture.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cosmetics = require(Shared:WaitForChild("Cosmetics"))
local RoomLayout = require(Shared:WaitForChild("RoomLayout"))

local World = ServerScriptService:WaitForChild("Server"):WaitForChild("World")
local Build = require(World:WaitForChild("Build"))

type Item = Cosmetics.Item

local C = Build.COLORS
local SIZE = RoomLayout.SIZE
local WALL = 1
local TILE = 3.2
local GROUT = 0.1
local WARM_LIGHT = Color3.fromRGB(255, 206, 160)
local DOOR_WIDTH = 6
local DOOR_HEIGHT = 8

local Room = {}

Room.EXIT_PROMPT_NAME = "LeaveQuarters"

local function floor(shell: Model, origin: CFrame, theme: Item)
	Build.part(
		shell,
		"Subfloor",
		Vector3.new(SIZE.X + WALL * 2, 1, SIZE.Z + WALL * 2),
		origin * CFrame.new(0, -0.6, 0),
		Color3.fromRGB(70, 66, 62),
		Enum.Material.Concrete
	)
	local across = math.floor(SIZE.X / TILE)
	local along = math.floor(SIZE.Z / TILE)
	local w = SIZE.X / across
	local d = SIZE.Z / along
	local a = theme.floorA or C.hullShade
	local b = theme.floorB or a
	local material = theme.material or Enum.Material.Marble
	for i = 1, across do
		for j = 1, along do
			local tile = Build.part(
				shell,
				"Tile",
				Vector3.new(w - GROUT, 0.2, d - GROUT),
				origin * CFrame.new(-SIZE.X / 2 + (i - 0.5) * w, -0.1, -SIZE.Z / 2 + (j - 0.5) * d),
				if (i + j) % 2 == 0 then a else b,
				material
			)
			tile.Reflectance = if material == Enum.Material.Marble then 0.05 else 0
		end
	end
end

local function walls(shell: Model, origin: CFrame, theme: Item)
	local wall = theme.wall or C.hull
	local accent = theme.accent or WARM_LIGHT
	local h = SIZE.Y
	local halfX, halfZ = SIZE.X / 2, SIZE.Z / 2

	-- Side walls.
	for _, side in { -1, 1 } do
		Build.part(
			shell,
			"Wall",
			Vector3.new(WALL, h, SIZE.Z + WALL * 2),
			origin * CFrame.new(side * (halfX + WALL / 2), h / 2, 0),
			wall
		)
	end

	-- Door wall (-Z) with the doorway in the middle.
	local doorZ = -halfZ - WALL / 2
	local piece = (SIZE.X - DOOR_WIDTH) / 2
	for _, side in { -1, 1 } do
		Build.part(
			shell,
			"Wall",
			Vector3.new(piece, h, WALL),
			origin * CFrame.new(side * (DOOR_WIDTH / 2 + piece / 2), h / 2, doorZ),
			wall
		)
	end
	Build.part(
		shell,
		"Wall",
		Vector3.new(DOOR_WIDTH, h - DOOR_HEIGHT, WALL),
		origin * CFrame.new(0, DOOR_HEIGHT + (h - DOOR_HEIGHT) / 2, doorZ),
		wall
	)

	-- Window wall (+Z): a wide window between a sill and a header.
	local sill, head = 2.6, 9.4
	local windowWidth = SIZE.X - 8
	local windowZ = halfZ + WALL / 2
	Build.part(
		shell,
		"Wall",
		Vector3.new(SIZE.X, sill, WALL),
		origin * CFrame.new(0, sill / 2, windowZ),
		wall
	)
	Build.part(
		shell,
		"Wall",
		Vector3.new(SIZE.X, h - head, WALL),
		origin * CFrame.new(0, head + (h - head) / 2, windowZ),
		wall
	)
	for _, side in { -1, 1 } do
		Build.part(
			shell,
			"Wall",
			Vector3.new((SIZE.X - windowWidth) / 2, head - sill, WALL),
			origin
				* CFrame.new(
					side * (windowWidth / 2 + (SIZE.X - windowWidth) / 4),
					(sill + head) / 2,
					windowZ
				),
			wall
		)
	end
	local glass = Build.part(
		shell,
		"Window",
		Vector3.new(windowWidth, head - sill, 0.3),
		origin * CFrame.new(0, (sill + head) / 2, windowZ),
		C.glass,
		Enum.Material.Glass
	)
	glass.Transparency = 0.7
	glass.CastShadow = false
	for i = 1, 3 do
		Build.part(
			shell,
			"Mullion",
			Vector3.new(0.3, head - sill, 0.5),
			origin
				* CFrame.new(
					-windowWidth / 2 + i * windowWidth / 4,
					(sill + head) / 2,
					windowZ - 0.2
				),
			C.graphite
		)
	end
	Build.part(
		shell,
		"WindowSill",
		Vector3.new(windowWidth + 0.6, 0.25, 1.2),
		origin * CFrame.new(0, sill, halfZ - 0.3),
		C.hullShade
	)

	-- Ceiling, with a lower soffit round the edge and warm recessed lights.
	Build.part(
		shell,
		"Ceiling",
		Vector3.new(SIZE.X + WALL * 2, 1, SIZE.Z + WALL * 2),
		origin * CFrame.new(0, h + 0.5, 0),
		wall
	)
	for x = -1, 1 do
		for z = -1, 1, 2 do
			local panel = Build.neon(
				shell,
				"CeilingLight",
				Vector3.new(3, 0.1, 3),
				origin * CFrame.new(x * 10, h - 0.05, z * 6),
				WARM_LIGHT
			)
			panel.Transparency = 0.25
			Build.pointLight(panel, 18, 0.75, WARM_LIGHT, x == 0)
		end
	end

	-- Skirting board, and a thin accent line of the theme colour above it.
	for _, side in { -1, 1 } do
		Build.part(
			shell,
			"Skirting",
			Vector3.new(0.2, 0.5, SIZE.Z),
			origin * CFrame.new(side * (halfX - 0.1), 0.25, 0),
			C.graphite
		)
		local line = Build.neon(
			shell,
			"AccentLine",
			Vector3.new(0.05, 0.08, SIZE.Z),
			origin * CFrame.new(side * (halfX - 0.03), 0.6, 0),
			accent
		)
		line.Transparency = 0.35
	end
end

local function door(shell: Model, origin: CFrame, ownerName: string, accent: Color3): BasePart
	local halfZ = SIZE.Z / 2
	local panel = Build.part(
		shell,
		"Door",
		Vector3.new(DOOR_WIDTH, DOOR_HEIGHT, 0.4),
		origin * CFrame.new(0, DOOR_HEIGHT / 2, -halfZ - WALL / 2),
		C.graphiteLight,
		Enum.Material.Metal
	)
	Build.neon(
		shell,
		"DoorLight",
		Vector3.new(DOOR_WIDTH, 0.15, 0.45),
		origin * CFrame.new(0, DOOR_HEIGHT + 0.1, -halfZ - WALL / 2),
		accent
	)
	-- Name plate over the door, facing into the room.
	local plate = Build.part(
		shell,
		"NamePlate",
		Vector3.new(10, 1.4, 0.1),
		origin * CFrame.new(0, DOOR_HEIGHT + 1.5, -halfZ + 0.06) * CFrame.Angles(0, math.pi, 0),
		C.graphite
	)
	Build.text(plate, Enum.NormalId.Front, `{ownerName:upper()}'S QUARTERS`, accent)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = Room.EXIT_PROMPT_NAME
	prompt.ActionText = "Back to base"
	prompt.ObjectText = "Door"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = panel
	return panel
end

local function buildShell(room: Model, origin: CFrame, theme: Item, ownerName: string)
	local old = room:FindFirstChild("Shell")
	if old then
		old:Destroy()
	end
	local shell = Instance.new("Model")
	shell.Name = "Shell"
	floor(shell, origin, theme)
	walls(shell, origin, theme)
	door(shell, origin, ownerName, theme.accent or WARM_LIGHT)
	Build.airZone(
		shell,
		"PressurisedArea",
		Vector3.new(SIZE.X + 2, SIZE.Y + 2, SIZE.Z + 2),
		origin * CFrame.new(0, SIZE.Y / 2, 0)
	)
	shell.Parent = room
end

-- Builds a room with its floor origin at `origin`.
function Room.build(
	parent: Instance,
	name: string,
	origin: CFrame,
	theme: Item,
	ownerName: string
): Model
	local room = Instance.new("Model")
	room.Name = name
	local anchor = Build.part(
		room,
		"Origin",
		Vector3.new(1, 0.2, 1),
		origin * CFrame.new(0, -0.1, 0),
		C.graphite
	)
	anchor.Transparency = 1
	Build.ghost(anchor)
	anchor.CFrame = origin
	room.PrimaryPart = anchor
	buildShell(room, origin, theme, ownerName)
	local items = Instance.new("Folder")
	items.Name = "Items"
	items.Parent = room
	room.Parent = parent
	return room
end

-- Repaints the room in another theme; the furniture stays.
function Room.retheme(room: Model, theme: Item, ownerName: string)
	local anchor = room.PrimaryPart
	if anchor then
		buildShell(room, anchor.CFrame, theme, ownerName)
	end
end

-- Where someone entering the room stands: just inside the door, facing in.
function Room.entry(room: Model): CFrame?
	local anchor = room.PrimaryPart
	if not anchor then
		return nil
	end
	return anchor.CFrame * CFrame.new(0, 3, -SIZE.Z / 2 + 3) * CFrame.Angles(0, math.pi, 0)
end

return Room
