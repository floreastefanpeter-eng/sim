--!strict
-- A sliding double door: a graphite frame with light strips and two white
-- leaves that slide apart into the wall. The server (DoorSystem) decides when
-- a door is open; every player's own client (DoorController) plays the slide,
-- so it looks smooth instead of stepping with the network.
--
-- What the systems look for in each door model (tagged Config.Doors.TAG):
--   PanelL, PanelR   the two leaves, each with a SlideX attribute (studs)
--   Sensor           invisible part holding the "Open" prompt
--   StatusLight*     neon strips the client recolours
--   attribute Open   true while the door is open

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any

local Build = require(script.Parent:WaitForChild("Build"))

local C = Build.COLORS
local DOOR_DEPTH = 1.8

local Doors = {}

Doors.WIDTH = 8
Doors.HEIGHT = 9.5

local function leafDecor(panel: BasePart, face: Enum.NormalId, seamOnRight: boolean, accent: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0.6
	gui.MaxDistance = 80
	gui.Parent = panel

	-- Which screen-side the seam is on depends on the face we look at.
	local seamX = if seamOnRight then 0.86 else 0.04

	local stripe = Instance.new("Frame")
	stripe.BorderSizePixel = 0
	stripe.BackgroundColor3 = accent
	stripe.Position = UDim2.fromScale(seamX, 0.08)
	stripe.Size = UDim2.fromScale(0.1, 0.84)
	stripe.Parent = gui

	local band = Instance.new("Frame")
	band.BorderSizePixel = 0
	band.BackgroundColor3 = Color3.fromRGB(205, 210, 220)
	band.Position = UDim2.fromScale(0, 0.47)
	band.Size = UDim2.fromScale(1, 0.06)
	band.Parent = gui

	local window = Instance.new("Frame")
	window.BorderSizePixel = 0
	window.BackgroundColor3 = Color3.fromRGB(30, 36, 50)
	window.Position = UDim2.fromScale(if seamOnRight then 0.3 else 0.24, 0.16)
	window.Size = UDim2.fromScale(0.46, 0.22)
	window.Parent = gui
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.3, 0)
	round.Parent = window
end

-- Builds a door whose opening's bottom centre is at `cframe`. The opening
-- runs along the CFrame's X axis; people walk through along its Z axis.
function Doors.build(parent: Instance, name: string, cframe: CFrame, accent: Color3?): Model
	local width, height = Doors.WIDTH, Doors.HEIGHT
	local color = accent or C.cyan

	local model = Instance.new("Model")
	model.Name = name
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:SetAttribute("Open", false)

	-- Frame: two jambs, a header and a threshold plate.
	for _, side in { -1, 1 } do
		local jamb = Build.part(
			model,
			"Jamb",
			Vector3.new(1, height + 1, DOOR_DEPTH),
			cframe * CFrame.new(side * (width / 2 + 0.5), (height + 1) / 2, 0),
			C.graphite,
			Enum.Material.Metal
		)
		jamb.Reflectance = 0.05
		for _, face in { -1, 1 } do
			Build.neon(
				model,
				"StatusLight",
				Vector3.new(0.18, height - 1.5, 0.1),
				cframe
					* CFrame.new(
						side * (width / 2 + 0.25),
						height / 2,
						face * (DOOR_DEPTH / 2 + 0.02)
					),
				color
			)
		end
	end
	Build.part(
		model,
		"Header",
		Vector3.new(width + 2, 1.2, DOOR_DEPTH),
		cframe * CFrame.new(0, height + 0.6, 0),
		C.graphite,
		Enum.Material.Metal
	)
	for _, face in { -1, 1 } do
		Build.neon(
			model,
			"StatusLightHeader",
			Vector3.new(width - 1, 0.16, 0.1),
			cframe * CFrame.new(0, height + 0.6, face * (DOOR_DEPTH / 2 + 0.02)),
			color
		)
	end
	Build.part(
		model,
		"Threshold",
		Vector3.new(width + 2, 0.12, DOOR_DEPTH + 0.6),
		cframe * CFrame.new(0, 0.06, 0),
		C.graphiteLight,
		Enum.Material.DiamondPlate
	)

	-- The two leaves, meeting in the middle.
	local leafWidth = width / 2 + 0.05
	for _, side in { -1, 1 } do
		local panel = Build.part(
			model,
			if side < 0 then "PanelL" else "PanelR",
			Vector3.new(leafWidth, height, 0.5),
			cframe * CFrame.new(side * width / 4, height / 2, 0),
			C.hull,
			Enum.Material.SmoothPlastic
		)
		panel:SetAttribute("SlideX", side * (width / 2))
		-- Seam side: the leaf's inner edge. Front face (-Z) sees +X on its left.
		leafDecor(panel, Enum.NormalId.Front, side > 0, color)
		leafDecor(panel, Enum.NormalId.Back, side < 0, color)
	end

	local sensor =
		Build.part(model, "Sensor", Vector3.new(1, 1, 1), cframe * CFrame.new(0, 4.5, 0), C.hull)
	sensor.Transparency = 1
	Build.ghost(sensor)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DoorPrompt"
	prompt.ActionText = "Open"
	prompt.ObjectText = "Door"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = sensor

	model.PrimaryPart = sensor
	Build.tag(model, Config.Doors.TAG)
	model.Parent = parent
	return model
end

return Doors
