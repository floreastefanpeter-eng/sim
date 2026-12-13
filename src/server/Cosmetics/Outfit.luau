--!strict
-- Puts the equipped uniform colours and helmet style on a character, after
-- Appearance/Uniform.luau has built the standard suit.
--
-- The first time it sees a suit it remembers which pieces are "suit" and
-- which are "trim" (by their standard colours) in the attribute
-- CosmeticRole, so it can repaint them again and again. Helmet extras go in
-- the EVA kit with a ShownTransparency attribute, so the client's
-- HelmetController fades them in and out with the rest of the helmet.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Cosmetics = require(Shared:WaitForChild("Cosmetics"))

type Item = Cosmetics.Item

local ROLE_ATTRIBUTE = "CosmeticRole"
local SHOWN_ATTRIBUTE = "ShownTransparency"
local ADDON_NAME = "CosmeticAddon"
local UNIFORM_MODEL_NAME = "AstronautUniform"

local standardUniform = Cosmetics.get(Cosmetics.DEFAULTS.Uniform) :: Item
local STANDARD_SUIT = standardUniform.suit :: Color3
local STANDARD_TRIM = standardUniform.trim :: Color3

local BODY_PARTS = {
	"UpperTorso",
	"LowerTorso",
	"LeftUpperArm",
	"LeftLowerArm",
	"RightUpperArm",
	"RightLowerArm",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
	"Torso",
	"Left Arm",
	"Right Arm",
	"Left Leg",
	"Right Leg",
}

local Outfit = {}

local function near(a: Color3, b: Color3): boolean
	return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < 0.02
end

local function tagRoles(container: Instance)
	for _, part in container:GetDescendants() do
		if part:IsA("BasePart") and part:GetAttribute(ROLE_ATTRIBUTE) == nil then
			if near(part.Color, STANDARD_SUIT) then
				part:SetAttribute(ROLE_ATTRIBUTE, "suit")
			elseif near(part.Color, STANDARD_TRIM) then
				part:SetAttribute(ROLE_ATTRIBUTE, "trim")
			else
				part:SetAttribute(ROLE_ATTRIBUTE, "none")
			end
		end
	end
end

local function paint(container: Instance, suit: Color3, trim: Color3)
	for _, part in container:GetDescendants() do
		if part:IsA("BasePart") then
			local role = part:GetAttribute(ROLE_ATTRIBUTE)
			if role == "suit" then
				part.Color = suit
			elseif role == "trim" then
				part.Color = trim
			end
		end
	end
end

local function paintBody(character: Model, suit: Color3)
	for _, name in BODY_PARTS do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			if part:GetAttribute(ROLE_ATTRIBUTE) == nil then
				part:SetAttribute(
					ROLE_ATTRIBUTE,
					if near(part.Color, STANDARD_SUIT) then "suit" else "none"
				)
			end
			if part:GetAttribute(ROLE_ATTRIBUTE) == "suit" then
				part.Color = suit
			end
		end
	end
end

-- A piece welded to the head, hidden until the helmet goes on.
local function addon(
	kit: Instance,
	head: BasePart,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material,
	shown: boolean,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	part.Name = ADDON_NAME
	part.Size = size
	part.Color = color
	part.Material = material
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		part.Shape = shape
	end
	part:SetAttribute(SHOWN_ATTRIBUTE, 0)
	part.Transparency = if shown then 0 else 1
	part.CFrame = head.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = head
	weld.Part1 = part
	weld.Parent = part
	part.Parent = kit
	return part
end

local function buildHelmetExtras(kit: Instance, head: BasePart, helmet: Item, shown: boolean)
	local s = math.min(head.Size.X, head.Size.Y, head.Size.Z)
	local accent = helmet.accent or Color3.new(1, 1, 1)
	local style = helmet.style or "None"
	if style == "Antenna" then
		addon(
			kit,
			head,
			Vector3.new(0.08, 1.1, 0.08) * s,
			CFrame.new(0.55 * s, 1.35 * s, 0.35 * s),
			Color3.fromRGB(165, 170, 182),
			Enum.Material.Metal,
			shown
		)
		local tip = addon(
			kit,
			head,
			Vector3.one * 0.22 * s,
			CFrame.new(0.55 * s, 1.92 * s, 0.35 * s),
			accent,
			Enum.Material.Neon,
			shown,
			Enum.PartType.Ball
		)
		tip:SetAttribute("Blink", true)
	elseif style == "Crest" then
		addon(
			kit,
			head,
			Vector3.new(0.12, 0.32, 1.5) * s,
			CFrame.new(0, 1.16 * s, 0.2 * s),
			accent,
			Enum.Material.SmoothPlastic,
			shown
		)
		addon(
			kit,
			head,
			Vector3.new(0.13, 0.05, 1.4) * s,
			CFrame.new(0, 1.33 * s, 0.22 * s),
			Color3.fromRGB(235, 245, 255),
			Enum.Material.Neon,
			shown
		)
	elseif style == "Halo" then
		local count = 14
		local radius = 0.62 * s
		for i = 1, count do
			local angle = i * math.pi * 2 / count
			addon(
				kit,
				head,
				Vector3.new(0.3, 0.07, 0.1) * s,
				CFrame.new(0, 1.55 * s, 0.1 * s)
					* CFrame.Angles(0, angle, 0)
					* CFrame.new(0, 0, -radius),
				accent,
				Enum.Material.Neon,
				shown
			)
		end
	elseif style == "Visor" then
		-- A thin gold rim around the bubble's face opening.
		addon(
			kit,
			head,
			Vector3.new(1.5, 0.08, 0.08) * s,
			CFrame.new(0, 0.62 * s, -0.78 * s),
			accent,
			Enum.Material.Metal,
			shown
		)
	end
end

-- Paints the suit and dresses the helmet. Safe to call again at any time.
function Outfit.apply(character: Model, uniform: Item?, helmet: Item?)
	local suitModel = character:FindFirstChild(UNIFORM_MODEL_NAME)
	local kit = character:FindFirstChild(Config.Uniform.EVA_KIT_NAME)
	local u = uniform or standardUniform
	local suit = u.suit or STANDARD_SUIT
	local trim = u.trim or STANDARD_TRIM

	if suitModel then
		tagRoles(suitModel)
		paint(suitModel, suit, trim)
	end
	paintBody(character, suit)

	if not kit then
		return
	end
	tagRoles(kit)
	paint(kit, suit, trim)

	for _, child in kit:GetChildren() do
		if child.Name == ADDON_NAME then
			child:Destroy()
		end
	end
	local glass = kit:FindFirstChild(Config.Uniform.HELMET_GLASS_NAME)
	local shown = false
	if glass and glass:IsA("BasePart") then
		shown = glass.Transparency < 0.99
		local h = helmet or Cosmetics.get(Cosmetics.DEFAULTS.Helmet)
		if h and h.glass then
			glass.Color = h.glass
			local target = h.glassTransparency or 0.78
			glass:SetAttribute(SHOWN_ATTRIBUTE, target)
			if shown then
				glass.Transparency = target
			end
		end
	end
	local head = character:FindFirstChild("Head")
	if helmet and head and head:IsA("BasePart") then
		buildHelmetExtras(kit, head, helmet, shown)
	end
end

return Outfit
