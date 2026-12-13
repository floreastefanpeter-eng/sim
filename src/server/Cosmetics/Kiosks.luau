--!strict
-- The shop kiosk and the quarters lift that stand in the base. Both open a
-- panel on the player's screen through a ProximityPrompt the client
-- listens for (prompt names OpenShop and OpenQuarters).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any

local World = ServerScriptService:WaitForChild("Server"):WaitForChild("World")
local Build = require(World:WaitForChild("Build"))

local C = Build.COLORS
local SHOP_ACCENT = Color3.fromRGB(255, 196, 80)
local LIFT_ACCENT = Color3.fromRGB(255, 160, 110)

local Kiosks = {}

Kiosks.SHOP_PROMPT = "OpenShop"
Kiosks.QUARTERS_PROMPT = "OpenQuarters"

local function servicesModel(): Model
	local existing = workspace:FindFirstChild("CrewServices")
	if existing and existing:IsA("Model") then
		return existing
	end
	local model = Instance.new("Model")
	model.Name = "CrewServices"
	model.Parent = workspace
	return model
end

-- Faces the middle of the research dome (0, 0).
local function facing(position: Vector3): CFrame
	local target = Vector3.new(0, position.Y, 0)
	if (target - position).Magnitude < 0.1 then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, target)
end

local function prompt(parent: BasePart, name: string, action: string, object: string)
	local p = Instance.new("ProximityPrompt")
	p.Name = name
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = 0
	p.MaxActivationDistance = 9
	p.RequiresLineOfSight = false
	p.Parent = parent
end

function Kiosks.buildShop()
	local cf = facing(Config.Shop.KIOSK_POSITION)
	local model = Instance.new("Model")
	model.Name = "ShopKiosk"
	Build.part(model, "Plinth", Vector3.new(5, 0.4, 3), cf * CFrame.new(0, 0.2, 0), C.graphite)
	Build.neon(
		model,
		"PlinthGlow",
		Vector3.new(5.02, 0.08, 3.02),
		cf * CFrame.new(0, 0.45, 0),
		SHOP_ACCENT
	)
	local body =
		Build.part(model, "Body", Vector3.new(4.4, 6, 2.2), cf * CFrame.new(0, 3.4, 0.2), C.hull)
	local screen = Build.part(
		model,
		"Screen",
		Vector3.new(3.6, 3.2, 0.05),
		cf * CFrame.new(0, 4.4, -0.93),
		C.screen
	)
	Build.screen(screen, "bars", "CREW SHOP", SHOP_ACCENT)
	Build.neon(
		model,
		"Crown",
		Vector3.new(4.4, 0.3, 2.2),
		cf * CFrame.new(0, 6.55, 0.2),
		SHOP_ACCENT
	)
	Build.sign(model, (cf * CFrame.new(0, 8.5, 0)).Position, "CREW SHOP", SHOP_ACCENT, 90)
	prompt(body, Kiosks.SHOP_PROMPT, "Open shop", "Crew shop")
	model.Parent = servicesModel()
end

function Kiosks.buildLift()
	local cf = facing(Config.Quarters.LIFT_POSITION)
	local model = Instance.new("Model")
	model.Name = "QuartersLift"
	Build.part(model, "Pad", Vector3.new(6, 0.3, 6), cf * CFrame.new(0, 0.15, 0), C.graphite)
	Build.neon(
		model,
		"PadRing",
		Vector3.new(6.02, 0.06, 6.02),
		cf * CFrame.new(0, 0.32, 0),
		LIFT_ACCENT
	)
	Build.part(model, "Back", Vector3.new(6, 9, 0.6), cf * CFrame.new(0, 4.5, 2.7), C.hull)
	for _, x in { -2.8, 2.8 } do
		Build.part(model, "Post", Vector3.new(0.5, 9, 0.5), cf * CFrame.new(x, 4.5, -2.7), C.hull)
		Build.neon(
			model,
			"PostLight",
			Vector3.new(0.12, 8, 0.12),
			cf * CFrame.new(x, 4.5, -2.95),
			LIFT_ACCENT
		)
	end
	Build.part(model, "Roof", Vector3.new(6.4, 0.6, 6.4), cf * CFrame.new(0, 9.3, 0), C.hull)
	local beam = Build.part(
		model,
		"Beam",
		Vector3.new(4.6, 8.6, 4.6),
		cf * CFrame.new(0, 4.6, 0),
		LIFT_ACCENT,
		Enum.Material.ForceField
	)
	beam.Transparency = 0.6
	Build.ghost(beam)
	beam.CastShadow = false
	local panel =
		Build.part(model, "Panel", Vector3.new(2, 2.6, 0.3), cf * CFrame.new(2.1, 4, 2.3), C.screen)
	Build.screen(panel, "text", "QUARTERS", LIFT_ACCENT)
	Build.sign(model, (cf * CFrame.new(0, 11.5, 0)).Position, "CREW QUARTERS", LIFT_ACCENT, 90)
	prompt(panel, Kiosks.QUARTERS_PROMPT, "Quarters", "Crew lift")
	model.Parent = servicesModel()
end

-- Where someone coming back from the quarters stands: in front of the lift.
function Kiosks.liftExit(): CFrame
	local cf = facing(Config.Quarters.LIFT_POSITION)
	return cf * CFrame.new(0, 3, -5)
end

return Kiosks
