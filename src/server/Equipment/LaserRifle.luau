--!strict
-- Builds the training rifle: a white, slim energy rifle with three blue
-- coils around the barrel, a glowing power cell and a small sight. The
-- barrel points along the Handle's front (-Z). A part called "Muzzle" marks
-- where the laser leaves the barrel.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any

local RangeConfig = Config.LaserRange

local WHITE = Color3.fromRGB(238, 240, 245)
local GRAPHITE = Color3.fromRGB(38, 42, 52)

local LaserRifle = {}

local function piece(
	tool: Tool,
	handle: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = handle.CFrame * offset
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = material ~= Enum.Material.Neon
	p.Parent = tool
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = p
	weld.Parent = p
	return p
end

-- A cylinder running along the barrel (Z).
local ALONG_Z = CFrame.Angles(0, math.rad(90), 0)

function LaserRifle.create(): Tool
	local tool = Instance.new("Tool")
	tool.Name = RangeConfig.RIFLE_NAME
	tool.ToolTip = "Training laser rifle"
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.Grip = CFrame.new(RangeConfig.GRIP_OFFSET)
		* CFrame.Angles(0, math.rad(RangeConfig.GRIP_TURN_DEGREES), 0)

	-- The receiver is the Handle.
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.42, 0.55, 2.2)
	handle.CFrame = CFrame.new()
	handle.Color = WHITE
	handle.Material = Enum.Material.SmoothPlastic
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool

	local blue = RangeConfig.BEAM_COLOR

	piece(tool, handle, "Stock", Vector3.new(0.36, 0.7, 1.3), CFrame.new(0, -0.1, 1.6), GRAPHITE)
	piece(tool, handle, "StockPad", Vector3.new(0.4, 0.8, 0.15), CFrame.new(0, -0.1, 2.3), WHITE)
	piece(
		tool,
		handle,
		"Grip",
		Vector3.new(0.3, 0.85, 0.42),
		CFrame.new(0, -0.6, 0.35) * CFrame.Angles(math.rad(-15), 0, 0),
		GRAPHITE
	)
	piece(
		tool,
		handle,
		"TriggerGuard",
		Vector3.new(0.12, 0.12, 0.5),
		CFrame.new(0, -0.45, -0.05),
		GRAPHITE
	)
	piece(tool, handle, "Shroud", Vector3.new(0.38, 0.4, 1.1), CFrame.new(0, 0.02, -1.5), WHITE)
	piece(
		tool,
		handle,
		"Barrel",
		Vector3.new(1.5, 0.24, 0.24),
		CFrame.new(0, 0.02, -2.6) * ALONG_Z,
		GRAPHITE,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	for i, z in { -2.15, -2.5, -2.85 } do
		piece(
			tool,
			handle,
			`Coil{i}`,
			Vector3.new(0.12, 0.36, 0.36),
			CFrame.new(0, 0.02, z) * ALONG_Z,
			blue,
			Enum.Material.Neon,
			Enum.PartType.Cylinder
		)
	end
	piece(
		tool,
		handle,
		"PowerCell",
		Vector3.new(0.12, 0.26, 0.8),
		CFrame.new(0.23, 0, 0.1),
		blue,
		Enum.Material.Neon
	)
	piece(
		tool,
		handle,
		"PowerCellL",
		Vector3.new(0.12, 0.26, 0.8),
		CFrame.new(-0.23, 0, 0.1),
		blue,
		Enum.Material.Neon
	)
	piece(
		tool,
		handle,
		"TopRail",
		Vector3.new(0.18, 0.08, 1.6),
		CFrame.new(0, 0.31, -0.3),
		GRAPHITE
	)
	piece(
		tool,
		handle,
		"Sight",
		Vector3.new(0.7, 0.2, 0.2),
		CFrame.new(0, 0.48, -0.3) * ALONG_Z,
		GRAPHITE,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	piece(
		tool,
		handle,
		"SightLens",
		Vector3.new(0.04, 0.16, 0.16),
		CFrame.new(0, 0.48, -0.66) * ALONG_Z,
		blue,
		Enum.Material.Neon,
		Enum.PartType.Cylinder
	)
	piece(
		tool,
		handle,
		"ForeGrip",
		Vector3.new(0.22, 0.45, 0.3),
		CFrame.new(0, -0.38, -1.4),
		GRAPHITE
	)

	local muzzle = piece(
		tool,
		handle,
		"Muzzle",
		Vector3.new(0.1, 0.1, 0.1),
		CFrame.new(0, 0.02, -3.4),
		blue,
		Enum.Material.Neon
	)
	muzzle.Transparency = 1
	local flash = Instance.new("PointLight")
	flash.Name = "Flash"
	flash.Color = blue
	flash.Range = 10
	flash.Brightness = 0
	flash.Parent = muzzle

	return tool
end

return LaserRifle
