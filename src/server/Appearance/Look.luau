--!strict
-- Puts a chosen look on a character: skin colour, hair made from simple
-- parts, and a drawn face with the chosen eye colour. Runs on the server, so
-- every player sees the same thing.
--
-- Hair and face are built from code instead of Roblox catalog items, so they
-- work in any place without asset ids. Sizes are relative to the head, so
-- they fit both R15 and R6 characters. To tweak a style, change the numbers
-- in HAIR_BUILDERS (x = sideways, y = up, z = backwards, in head sizes).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CharacterOptions = require(Shared:WaitForChild("CharacterOptions"))

type Looks = CharacterOptions.Looks

local HAIR_MODEL_NAME = "AstronautHair"
local FACE_GUI_NAME = "AstronautFace"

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

-- Skin ------------------------------------------------------------------------

local function applySkin(character: Model, color: Color3)
	-- Replace whatever body colours the avatar came with.
	for _, child in character:GetChildren() do
		if child:IsA("BodyColors") then
			child:Destroy()
		end
	end
	local colors = Instance.new("BodyColors")
	colors.HeadColor3 = color
	colors.TorsoColor3 = color
	colors.LeftArmColor3 = color
	colors.RightArmColor3 = color
	colors.LeftLegColor3 = color
	colors.RightLegColor3 = color
	colors.Parent = character
end

-- Face ------------------------------------------------------------------------

local function circle(
	parent: Instance,
	name: string,
	color: Color3,
	size: UDim2,
	position: UDim2
): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.Size = size
	frame.Position = position
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = frame
	frame.Parent = parent
	return frame
end

local function eye(parent: Instance, x: number, iris: Color3)
	local white = circle(
		parent,
		"Eye",
		Color3.fromRGB(250, 250, 250),
		UDim2.fromScale(0.17, 0.2),
		UDim2.fromScale(x, 0.43)
	)
	circle(white, "Iris", iris, UDim2.fromScale(0.72, 0.72), UDim2.fromScale(0.5, 0.55))
	local pupil = circle(
		white,
		"Pupil",
		Color3.fromRGB(15, 15, 20),
		UDim2.fromScale(0.34, 0.34),
		UDim2.fromScale(0.5, 0.55)
	)
	pupil.ZIndex = 2
	local shine = circle(
		white,
		"Shine",
		Color3.fromRGB(255, 255, 255),
		UDim2.fromScale(0.2, 0.2),
		UDim2.fromScale(0.62, 0.4)
	)
	shine.ZIndex = 3
end

local function brow(parent: Instance, x: number, color: Color3, angle: number)
	local frame = Instance.new("Frame")
	frame.Name = "Brow"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromScale(0.2, 0.045)
	frame.Position = UDim2.fromScale(x, 0.27)
	frame.Rotation = angle
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = frame
	frame.Parent = parent
end

local function applyFace(head: BasePart, eyeColor: Color3, hairColor: Color3)
	-- Remove the avatar's own face so the drawn one shows.
	for _, child in head:GetChildren() do
		if child:IsA("Decal") and child.Name == "face" then
			child:Destroy()
		end
	end
	local old = head:FindFirstChild(FACE_GUI_NAME)
	if old then
		old:Destroy()
	end

	local face = Instance.new("SurfaceGui")
	face.Name = FACE_GUI_NAME
	face.Face = Enum.NormalId.Front
	face.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	face.CanvasSize = Vector2.new(200, 200)
	face.LightInfluence = 1
	face.Brightness = 1
	face.ClipsDescendants = true

	brow(face, 0.32, hairColor, 6)
	brow(face, 0.68, hairColor, -6)
	eye(face, 0.33, eyeColor)
	eye(face, 0.67, eyeColor)

	-- A small smile: the bottom half of a rounded outline.
	local clip = Instance.new("Frame")
	clip.Name = "Mouth"
	clip.BackgroundTransparency = 1
	clip.ClipsDescendants = true
	clip.AnchorPoint = Vector2.new(0.5, 0)
	clip.Position = UDim2.fromScale(0.5, 0.64)
	clip.Size = UDim2.fromScale(0.3, 0.09)
	local smile = Instance.new("Frame")
	smile.BackgroundTransparency = 1
	smile.AnchorPoint = Vector2.new(0.5, 0.5)
	smile.Position = UDim2.fromScale(0.5, 0)
	smile.Size = UDim2.new(1, -6, 2, -6)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(70, 35, 35)
	stroke.Thickness = 3
	stroke.Parent = smile
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = smile
	smile.Parent = clip
	clip.Parent = face

	face.Parent = head
end

-- Public ----------------------------------------------------------------------

function Look.removeAvatarAccessories(character: Model)
	for _, child in character:GetChildren() do
		if child:IsA("Accessory") then
			child:Destroy()
		end
	end
end

function Look.apply(character: Model, looks: Looks)
	local head = character:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end

	local skin = CharacterOptions.SKIN_TONES[looks.skinTone].color
	local hairColor = CharacterOptions.HAIR_COLORS[looks.hairColor].color
	local eyeColor = CharacterOptions.EYE_COLORS[looks.eyeColor].color
	local style = CharacterOptions.HAIR_STYLES[looks.hairStyle].id

	applySkin(character, skin)
	applyFace(head, eyeColor, hairColor)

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
