--!strict
-- Puts a chosen look on a character: a classic Roblox face and skin colour
-- (through a HumanoidDescription), and hair made from simple parts. Runs on
-- the server, so every player sees the same thing.
--
-- Every astronaut gets the same plain body (classic head, standard arms and
-- legs, no avatar hats or clothes) so the uniform and the helmet fit
-- everyone the same way. The player's Roblox avatar is not changed outside
-- this game.
--
-- Hair is built from code instead of catalog items, so it works in any place.
-- Sizes are relative to the head, so they fit both R15 and R6 characters. To
-- tweak a style, change the numbers in HAIR_BUILDERS (x = sideways, y = up,
-- z = backwards, in head sizes).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CharacterOptions = require(Shared:WaitForChild("CharacterOptions"))

type Looks = CharacterOptions.Looks

local HAIR_MODEL_NAME = "AstronautHair"
-- Remembered on the Humanoid so the description is only re-applied when the
-- face or skin really changed (applying one takes a moment).
local APPLIED_FACE_ATTRIBUTE = "AppliedFace"
local APPLIED_SKIN_ATTRIBUTE = "AppliedSkin"

local Look = {}

-- Helpers -------------------------------------------------------------------

-- Roughly how big the head looks. An R6 head is a 2x1x1 box drawn smaller by
-- a mesh, so use its smallest side.
local function headScale(head: BasePart): number
	return math.min(head.Size.X, head.Size.Y, head.Size.Z)
end

-- One rounded hair piece: a part with a sphere mesh, welded to the head.
local function blob(
	parent: Instance,
	head: BasePart,
	color: Color3,
	size: Vector3,
	offset: Vector3,
	tilt: number?
)
	local s = headScale(head)
	local part = Instance.new("Part")
	part.Name = "Hair"
	part.Size = size * s
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = true
	part.CFrame = head.CFrame * CFrame.new(offset * s) * CFrame.Angles(math.rad(tilt or 0), 0, 0)

	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = head
	weld.Part1 = part
	weld.Parent = part

	part.Parent = parent
end

-- The base every style except Bald starts from: a cap over the top and back
-- of the head that stays clear of the face.
local function cap(parent: Instance, head: BasePart, color: Color3, thickness: number)
	blob(parent, head, color, Vector3.new(1.08, 0.8, 1.1) * thickness, Vector3.new(0, 0.24, 0.07))
end

local HAIR_BUILDERS: { [string]: (Instance, BasePart, Color3) -> () } = {
	Short = function(parent, head, color)
		cap(parent, head, color, 1.04)
	end,
	Buzz = function(parent, head, color)
		cap(parent, head, color, 0.98)
	end,
	Long = function(parent, head, color)
		cap(parent, head, color, 1.06)
		-- Hair falling down the back to the shoulders.
		blob(parent, head, color, Vector3.new(1.06, 1.35, 0.5), Vector3.new(0, -0.18, 0.32))
	end,
	Ponytail = function(parent, head, color)
		cap(parent, head, color, 1.04)
		blob(parent, head, color, Vector3.new(0.32, 0.32, 0.32), Vector3.new(0, 0.18, 0.6))
		blob(parent, head, color, Vector3.new(0.3, 0.85, 0.3), Vector3.new(0, -0.22, 0.7), -12)
	end,
	Bun = function(parent, head, color)
		cap(parent, head, color, 1.04)
		blob(parent, head, color, Vector3.new(0.5, 0.45, 0.5), Vector3.new(0, 0.62, 0.22))
	end,
	Curly = function(parent, head, color)
		blob(parent, head, color, Vector3.new(1.45, 1.15, 1.35), Vector3.new(0, 0.3, 0.18))
	end,
	Bald = function() end,
}

-- Body and face ------------------------------------------------------------

-- A blank description is the plain Roblox body: classic head, standard
-- limbs, no accessories, no clothes, default animations.
local function makeDescription(face: number, skin: Color3, suit: Color3): HumanoidDescription
	local description = Instance.new("HumanoidDescription")
	description.Face = face
	description.HeadColor = skin
	description.TorsoColor = suit
	description.LeftArmColor = suit
	description.RightArmColor = suit
	description.LeftLegColor = suit
	description.RightLegColor = suit
	-- Classic proportions, so the uniform pieces line up on every body.
	description.BodyTypeScale = 0
	description.ProportionScale = 0
	description.HeightScale = 1
	description.WidthScale = 1
	description.DepthScale = 1
	description.HeadScale = 1
	return description
end

-- Applies face, skin and the plain body. Yields while Roblox loads the face.
-- Returns false if it could not be applied (the character left, or Roblox
-- refused); the old look then stays.
function Look.applyBody(character: Model, looks: Looks, suitColor: Color3): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or not character:IsDescendantOf(workspace) then
		return false
	end
	local face = CharacterOptions.FACES[looks.face].assetId
	local skinIndex = looks.skinTone
	if
		humanoid:GetAttribute(APPLIED_FACE_ATTRIBUTE) == face
		and humanoid:GetAttribute(APPLIED_SKIN_ATTRIBUTE) == skinIndex
	then
		return true
	end
	local skin = CharacterOptions.SKIN_TONES[skinIndex].color
	local description = makeDescription(face, skin, suitColor)
	local ok, err = pcall(function()
		humanoid:ApplyDescriptionAsync(description)
	end)
	description:Destroy()
	if not ok then
		warn(`[Look] Could not apply the look: {err}`)
		return false
	end
	humanoid:SetAttribute(APPLIED_FACE_ATTRIBUTE, face)
	humanoid:SetAttribute(APPLIED_SKIN_ATTRIBUTE, skinIndex)
	return true
end

-- Makes the next applyBody run in full, e.g. after Roblox put the player's
-- own avatar back on.
function Look.forget(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:SetAttribute(APPLIED_FACE_ATTRIBUTE, nil)
		humanoid:SetAttribute(APPLIED_SKIN_ATTRIBUTE, nil)
	end
end

-- Public ----------------------------------------------------------------------

-- Takes off avatar items that would cover the uniform or the chosen hair.
function Look.isAvatarClutter(instance: Instance): boolean
	return instance:IsA("Accessory")
		or instance:IsA("Shirt")
		or instance:IsA("Pants")
		or instance:IsA("ShirtGraphic")
end

function Look.removeAvatarAccessories(character: Model)
	for _, child in character:GetChildren() do
		if Look.isAvatarClutter(child) then
			child:Destroy()
		end
	end
end

-- (Re)builds the hair. Call after applyBody, which can replace the head.
function Look.applyHair(character: Model, looks: Looks)
	local head = character:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end
	local hairColor = CharacterOptions.HAIR_COLORS[looks.hairColor].color
	local style = CharacterOptions.HAIR_STYLES[looks.hairStyle].id

	local oldHair = character:FindFirstChild(HAIR_MODEL_NAME)
	if oldHair then
		oldHair:Destroy()
	end
	local hair = Instance.new("Model")
	hair.Name = HAIR_MODEL_NAME
	local build = HAIR_BUILDERS[style]
	if build then
		build(hair, head, hairColor)
	end
	hair.Parent = character
end

return Look
