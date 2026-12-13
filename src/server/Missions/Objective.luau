--!strict
-- One thing the crew has to fix: a fire, a hull crack, a breaker panel or a
-- broken part at an outdoor site. Each is a small model with a hold-E prompt
-- and a floating marker that shows through walls, so players can find it in
-- first person.
--
-- The server checks the player is really close before counting the fix, and
-- only the first player to finish counts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log")) :: any

local Spots = require(script.Parent:WaitForChild("Spots"))

export type Kind = "fire" | "leak" | "breaker" | "repair"

export type Spec = {
	parent: Instance,
	kind: Kind,
	-- Where it stands. For "leak" the CFrame's LookVector points out of
	-- the wall into the room.
	cframe: CFrame,
	action: string,
	objectText: string,
	hold: number,
	marker: string,
	color: Color3,
	onDone: (player: Player) -> (),
}

export type Objective = {
	model: Model,
	core: BasePart,
	done: boolean,
	destroy: (self: Objective) -> (),
}

local USE_RANGE = 10

local Objective = {}

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function ghost(p: BasePart)
	p.CanCollide = false
	p.CanTouch = false
	p.CastShadow = false
end

local function emitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = parent
	return e
end

-- The look of each kind. Returns the part the prompt goes on.
local function buildFire(model: Model, cf: CFrame): BasePart
	local core = part(
		model,
		"Fire",
		Vector3.new(3, 0.4, 3),
		cf * CFrame.new(0, 0.2, 0),
		Color3.fromRGB(40, 20, 10),
		Enum.Material.Slate
	)
	core.CanCollide = false
	core.CastShadow = false
	local fire = Instance.new("Fire")
	fire.Size = 7
	fire.Heat = 12
	fire.Color = Color3.fromRGB(255, 120, 40)
	fire.SecondaryColor = Color3.fromRGB(255, 220, 90)
	fire.Parent = core
	local smoke = Instance.new("Smoke")
	smoke.Color = Color3.fromRGB(60, 56, 64)
	smoke.Opacity = 0.18
	smoke.RiseVelocity = 4
	smoke.Size = 4
	smoke.Parent = core
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 140, 60)
	light.Brightness = 2.2
	light.Range = 16
	light.Parent = core
	return core
end

local function buildLeak(model: Model, cf: CFrame): BasePart
	-- A dark crack on the wall with air rushing out of it.
	local core = part(
		model,
		"Crack",
		Vector3.new(2.4, 1.6, 0.2),
		cf,
		Color3.fromRGB(20, 20, 26),
		Enum.Material.Slate
	)
	ghost(core)
	local nozzle = Instance.new("Attachment")
	nozzle.CFrame = CFrame.new(0, 0, -0.2)
	nozzle.Parent = core
	emitter(nozzle, {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(230, 236, 245)),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.4),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.4),
			NumberSequenceKeypoint.new(1, 2.5),
		}),
		Lifetime = NumberRange.new(0.5, 0.9),
		Rate = 60,
		Speed = NumberRange.new(10, 16),
		SpreadAngle = Vector2.new(12, 12),
		EmissionDirection = Enum.NormalId.Front,
		LightEmission = 0.2,
	})
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxasset://sounds/Rocket whoosh 01.wav"
	sound.Looped = true
	sound.Volume = 0.25
	sound.PlaybackSpeed = 2.2
	sound.RollOffMaxDistance = 40
	sound.Parent = core
	sound:Play()
	return core
end

local function buildBreaker(model: Model, cf: CFrame): BasePart
	local core = part(
		model,
		"BreakerPanel",
		Vector3.new(2.6, 4.2, 1.2),
		cf * CFrame.new(0, 2.1, 0),
		Color3.fromRGB(58, 62, 74)
	)
	part(
		model,
		"Stripe",
		Vector3.new(2.62, 0.4, 1.22),
		cf * CFrame.new(0, 3.6, 0),
		Color3.fromRGB(255, 196, 40)
	)
	local lamp = part(
		model,
		"Lamp",
		Vector3.new(0.6, 0.6, 0.2),
		cf * CFrame.new(0, 2.8, -0.65),
		Color3.fromRGB(255, 60, 50),
		Enum.Material.Neon
	)
	ghost(lamp)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 60, 50)
	light.Brightness = 1.5
	light.Range = 12
	light.Parent = lamp
	part(
		model,
		"Lever",
		Vector3.new(0.3, 1.2, 0.3),
		cf * CFrame.new(0, 1.6, -0.75) * CFrame.Angles(math.rad(-35), 0, 0),
		Color3.fromRGB(30, 30, 36)
	)
	return core
end

local function buildRepair(model: Model, cf: CFrame): BasePart
	-- A scorched equipment box giving off sparks.
	local core = part(
		model,
		"BrokenUnit",
		Vector3.new(3, 2.4, 2.4),
		cf * CFrame.new(0, 1.2, 0) * CFrame.Angles(0, math.rad(15), math.rad(8)),
		Color3.fromRGB(120, 124, 136),
		Enum.Material.DiamondPlate
	)
	part(
		model,
		"Scorch",
		Vector3.new(1.6, 0.1, 1.4),
		cf * CFrame.new(0.3, 2.45, 0),
		Color3.fromRGB(26, 22, 22),
		Enum.Material.Slate
	).CanCollide =
		false
	local sparks = Instance.new("Attachment")
	sparks.Position = Vector3.new(0, 1.3, 0)
	sparks.Parent = core
	emitter(sparks, {
		Color = ColorSequence.new(Color3.fromRGB(255, 220, 120)),
		LightEmission = 1,
		Size = NumberSequence.new(0.18),
		Lifetime = NumberRange.new(0.3, 0.7),
		Rate = 0,
		Speed = NumberRange.new(8, 16),
		SpreadAngle = Vector2.new(70, 70),
		Acceleration = Vector3.new(0, -40, 0),
		Drag = 2,
		EmissionDirection = Enum.NormalId.Top,
	})
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 200, 120)
	light.Brightness = 0
	light.Range = 14
	light.Parent = core
	-- Bursts of sparks and a flicker now and then.
	task.spawn(function()
		local rng = Random.new()
		while core.Parent do
			local e = sparks:FindFirstChildOfClass("ParticleEmitter")
			if e then
				e:Emit(rng:NextInteger(8, 20))
			end
			light.Brightness = 3
			task.wait(0.08)
			light.Brightness = 0
			task.wait(rng:NextNumber(0.6, 1.8))
		end
	end)
	return core
end

local function addMarker(core: BasePart, text: string, color: Color3)
	local gui = Instance.new("BillboardGui")
	gui.Name = "ObjectiveMarker"
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Size = UDim2.fromOffset(150, 46)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 4.5, 0)
	gui.MaxDistance = 600
	gui.ResetOnSpawn = false
	gui.Parent = core

	local diamond = Instance.new("Frame")
	diamond.AnchorPoint = Vector2.new(0.5, 1)
	diamond.Position = UDim2.fromScale(0.5, 1)
	diamond.Size = UDim2.fromOffset(14, 14)
	diamond.Rotation = 45
	diamond.BackgroundColor3 = color
	diamond.BorderSizePixel = 0
	diamond.Parent = gui

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, 24)
	label.Font = Enum.Font.GothamBold
	label.Text = text
	label.TextColor3 = color
	label.TextSize = 15
	label.TextStrokeTransparency = 0.4
	label.Parent = gui
end

function Objective.create(spec: Spec): Objective
	local model = Instance.new("Model")
	model.Name = `Objective_{spec.kind}`

	local core: BasePart
	if spec.kind == "fire" then
		core = buildFire(model, spec.cframe)
	elseif spec.kind == "leak" then
		core = buildLeak(model, spec.cframe)
	elseif spec.kind == "breaker" then
		core = buildBreaker(model, spec.cframe)
	else
		core = buildRepair(model, spec.cframe)
	end
	addMarker(core, spec.marker, spec.color)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ObjectivePrompt"
	prompt.ActionText = spec.action
	prompt.ObjectText = spec.objectText
	prompt.HoldDuration = spec.hold
	prompt.MaxActivationDistance = USE_RANGE
	prompt.RequiresLineOfSight = false
	prompt.Parent = core

	local self: Objective = {
		model = model,
		core = core,
		done = false,
		destroy = function(this: Objective)
			this.done = true
			this.model:Destroy()
		end,
	}

	prompt.Triggered:Connect(function(player: Player)
		if self.done or not Spots.isNear(player, core.Position, USE_RANGE + 5) then
			return
		end
		self.done = true
		prompt.Enabled = false
		local ok, err = pcall(spec.onDone, player)
		if not ok then
			Log.warn("Objective", `onDone failed: {err}`)
		end
		model:Destroy()
	end)

	model.Parent = spec.parent
	return self
end

return Objective
