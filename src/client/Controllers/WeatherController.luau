--!strict
-- Draws the planet's weather for this player. The server decides when it
-- happens and where meteors land (WeatherSystem); this only shows it.
--
-- * Dust storm: dust blowing past your visor while you are outside, and a
--   violet tint.
-- * Meteors: a red ring where each one will land, the burning rock falling
--   from the sky, then a flash, a puff of dust and a shake if you're close.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MissionConfig = require(Shared:WaitForChild("MissionConfig"))

local player = Players.LocalPlayer

local WeatherController = {}

local effects: Folder
local dustPart: Part
local dustEmitter: ParticleEmitter
local tint: ColorCorrectionEffect
local stormOn = false
local shakeUntil = 0
local shakeStrength = 0

local function now(): number
	return workspace:GetServerTimeNow()
end

-- Dust storm ---------------------------------------------------------------------

local function buildDust()
	dustPart = Instance.new("Part")
	dustPart.Name = "DustAroundCamera"
	dustPart.Anchored = true
	dustPart.CanCollide = false
	dustPart.CanQuery = false
	dustPart.CanTouch = false
	dustPart.Transparency = 1
	dustPart.Size = Vector3.new(60, 30, 60)
	dustPart.Parent = effects

	dustEmitter = Instance.new("ParticleEmitter")
	dustEmitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dustEmitter.Color =
		ColorSequence.new(Color3.fromRGB(150, 110, 160), Color3.fromRGB(110, 80, 120))
	dustEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	dustEmitter.Size = NumberSequence.new(4, 9)
	dustEmitter.Lifetime = NumberRange.new(2, 3.5)
	dustEmitter.Rate = 0
	dustEmitter.Speed = NumberRange.new(0)
	dustEmitter.Acceleration = Vector3.new(34, -2, 12)
	dustEmitter.Rotation = NumberRange.new(0, 360)
	dustEmitter.RotSpeed = NumberRange.new(-40, 40)
	dustEmitter.LightInfluence = 0.6
	dustEmitter.Shape = Enum.ParticleEmitterShape.Box
	dustEmitter.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	dustEmitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	dustEmitter.Parent = dustPart

	tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "DustStormTint"
	tint.Enabled = true
	tint.TintColor = Color3.new(1, 1, 1)
	tint.Parent = Lighting
end

local function updateStorm()
	local outside = player:GetAttribute("InPressurisedArea") == false
	local showDust = stormOn and outside
	dustEmitter.Rate = if showDust then 90 else 0
	TweenService:Create(tint, TweenInfo.new(2), {
		TintColor = if stormOn
			then (if outside then Color3.fromRGB(236, 206, 230) else Color3.fromRGB(246, 232, 244))
			else Color3.new(1, 1, 1),
		Saturation = if showDust then -0.15 else 0,
	}):Play()
end

local function readWeather()
	local folder = ReplicatedStorage:FindFirstChild(MissionConfig.STATE_FOLDER)
	local raw = folder and folder:GetAttribute(MissionConfig.WEATHER_ATTRIBUTE)
	local state: any = nil
	if typeof(raw) == "string" then
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
		state = if ok then decoded else nil
	end
	stormOn = state ~= nil and state.phase == "active" and state.kind == "storm"
	updateStorm()
end

-- Meteors ------------------------------------------------------------------------------

local function shake(strength: number, seconds: number)
	shakeStrength = math.max(shakeStrength, strength)
	shakeUntil = math.max(shakeUntil, os.clock() + seconds)
end

local function onMeteor(payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	local x, y, z = tonumber(payload.x), tonumber(payload.y), tonumber(payload.z)
	local impactAt, fall, radius =
		tonumber(payload.impactAt), tonumber(payload.fall), tonumber(payload.radius)
	if not x or not y or not z or not impactAt or not fall or not radius then
		return
	end
	local target = Vector3.new(x, y, z)

	-- Warning ring on the ground.
	local ring = Instance.new("Part")
	ring.Name = "MeteorWarning"
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.2, radius * 2, radius * 2)
	ring.CFrame = CFrame.new(target + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Color = Color3.fromRGB(255, 50, 40)
	ring.Material = Enum.Material.Neon
	ring.Transparency = 0.75
	ring.Parent = effects
	local pulse = TweenService:Create(
		ring,
		TweenInfo.new(0.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Transparency = 0.45 }
	)
	pulse:Play()

	-- The rock, coming in at an angle.
	local from = target + Vector3.new(70, 220, 40)
	local rock = Instance.new("Part")
	rock.Name = "Meteor"
	rock.Anchored = true
	rock.CanCollide = false
	rock.CanQuery = false
	rock.CanTouch = false
	rock.Shape = Enum.PartType.Ball
	rock.Size = Vector3.new(3, 3, 3)
	rock.Color = Color3.fromRGB(255, 130, 60)
	rock.Material = Enum.Material.Neon
	rock.Position = from
	local fire = Instance.new("Fire")
	fire.Size = 8
	fire.Heat = 0
	fire.Color = Color3.fromRGB(255, 140, 50)
	fire.SecondaryColor = Color3.fromRGB(255, 230, 120)
	fire.Parent = rock
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 1.2, 0)
	a0.Parent = rock
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -1.2, 0)
	a1.Parent = rock
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.5
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 200, 120), Color3.fromRGB(255, 80, 40))
	trail.Transparency = NumberSequence.new(0, 1)
	trail.LightEmission = 1
	trail.Parent = rock

	task.spawn(function()
		local startAt = impactAt - fall
		local wait = startAt - now()
		if wait > 0 then
			task.wait(wait)
		end
		rock.Parent = effects
		while true do
			local t = math.clamp(1 - (impactAt - now()) / fall, 0, 1)
			rock.Position = from:Lerp(target, t)
			if t >= 1 then
				break
			end
			RunService.RenderStepped:Wait()
		end
		pulse:Cancel()
		ring:Destroy()
		rock:Destroy()

		-- Impact.
		local blast = Instance.new("Explosion")
		blast.Position = target
		blast.BlastRadius = 0
		blast.BlastPressure = 0
		blast.DestroyJointRadiusPercent = 0
		blast.Visible = true
		blast.Parent = effects

		local puff = Instance.new("Part")
		puff.Anchored = true
		puff.CanCollide = false
		puff.CanQuery = false
		puff.Transparency = 1
		puff.Size = Vector3.new(1, 1, 1)
		puff.Position = target
		puff.Parent = effects
		local dust = Instance.new("ParticleEmitter")
		dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
		dust.Color = ColorSequence.new(Color3.fromRGB(90, 60, 110))
		dust.Size = NumberSequence.new(3, 10)
		dust.Transparency = NumberSequence.new(0.3, 1)
		dust.Lifetime = NumberRange.new(1.5, 2.5)
		dust.Speed = NumberRange.new(12, 22)
		dust.SpreadAngle = Vector2.new(80, 80)
		dust.Acceleration = Vector3.new(0, -6, 0)
		dust.Drag = 2
		dust.Rate = 0
		dust.Parent = puff
		dust:Emit(30)
		task.delay(3, puff.Destroy, puff)

		local camera = workspace.CurrentCamera
		if camera then
			local distance = (camera.CFrame.Position - target).Magnitude
			if distance < 80 then
				shake(1 - distance / 80, 0.5)
			end
		end
	end)
end

-- Lifecycle ------------------------------------------------------------------------------

function WeatherController.init()
	effects = Instance.new("Folder")
	effects.Name = "LocalWeather"
	effects.Parent = workspace
	buildDust()
end

function WeatherController.start()
	local remotes = ReplicatedStorage:WaitForChild(MissionConfig.REMOTES_FOLDER)
	local meteorRemote = remotes:WaitForChild(MissionConfig.METEOR_REMOTE) :: RemoteEvent
	meteorRemote.OnClientEvent:Connect(onMeteor)

	local folder = ReplicatedStorage:WaitForChild(MissionConfig.STATE_FOLDER)
	folder:GetAttributeChangedSignal(MissionConfig.WEATHER_ATTRIBUTE):Connect(readWeather)
	player:GetAttributeChangedSignal("InPressurisedArea"):Connect(updateStorm)
	readWeather()

	local rng = Random.new()
	RunService:BindToRenderStep("WeatherEffects", Enum.RenderPriority.Camera.Value + 1, function()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		-- Keep the dust box around the camera.
		dustPart.CFrame = CFrame.new(camera.CFrame.Position)
		if os.clock() < shakeUntil then
			local s = shakeStrength * 0.04
			camera.CFrame = camera.CFrame
				* CFrame.Angles(rng:NextNumber(-s, s), rng:NextNumber(-s, s), 0)
		else
			shakeStrength = 0
		end
	end)
end

return WeatherController
