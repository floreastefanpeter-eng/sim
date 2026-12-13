--!strict
-- The training rifle on this player's side: a crosshair while it is held,
-- firing on click or tap, and the blue laser bolts (yours straight away,
-- everyone else's when the server passes them on). Also tips the range
-- targets over when the server says they were hit.
--
-- The client only asks to fire. The server decides whether the shot happened
-- and what it hit (see LaserRangeSystem).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any

local RangeConfig = Config.LaserRange
local BEAM_COLOR: Color3 = RangeConfig.BEAM_COLOR
local TIP_DEGREES = 80

local player = Players.LocalPlayer

local LaserRifleController = {}

local fireRemote: RemoteEvent? = nil
local effects: Folder? = nil
local crosshair: ScreenGui? = nil
local hitsLabel: TextLabel? = nil
local lastShot = 0
local aimConnection: RBXScriptConnection? = nil

-- Effects ---------------------------------------------------------------------------

local function getEffects(): Folder
	if effects and effects.Parent then
		return effects
	end
	local folder = Instance.new("Folder")
	folder.Name = "LaserEffects"
	folder.Parent = workspace
	effects = folder
	return folder
end

local function fadeAway(part: BasePart, seconds: number, goal: { [string]: any })
	goal.Transparency = 1
	local tween = TweenService:Create(
		part,
		TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		goal
	)
	tween.Completed:Once(function()
		part:Destroy()
	end)
	tween:Play()
end

local function effectPart(name: string, size: Vector3, cframe: CFrame, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = BEAM_COLOR
	p.Size = size
	p.CFrame = cframe
	if shape then
		p.Shape = shape
	end
	p.Parent = getEffects()
	return p
end

local function drawBolt(from: Vector3, to: Vector3)
	local length = (to - from).Magnitude
	if length < 0.1 then
		return
	end
	local along = CFrame.lookAt((from + to) / 2, to)
	-- A bright core inside a soft glow.
	local core = effectPart("LaserCore", Vector3.new(0.12, 0.12, length), along)
	core.Color = Color3.fromRGB(210, 240, 255)
	local glow = effectPart("LaserGlow", Vector3.new(0.4, 0.4, length), along)
	glow.Transparency = 0.45
	fadeAway(core, 0.12, { Size = Vector3.new(0.02, 0.02, length) })
	fadeAway(glow, 0.18, { Size = Vector3.new(0.05, 0.05, length) })

	local spark =
		effectPart("LaserImpact", Vector3.new(0.6, 0.6, 0.6), CFrame.new(to), Enum.PartType.Ball)
	local light = Instance.new("PointLight")
	light.Color = BEAM_COLOR
	light.Range = 8
	light.Brightness = 2
	light.Parent = spark
	fadeAway(spark, 0.25, { Size = Vector3.new(2, 2, 2) })
end

local function flashMuzzle(rifle: Tool)
	local muzzle = rifle:FindFirstChild("Muzzle")
	local flash = muzzle and muzzle:FindFirstChild("Flash")
	if flash and flash:IsA("PointLight") then
		flash.Brightness = 4
		TweenService:Create(flash, TweenInfo.new(0.15), { Brightness = 0 }):Play()
	end
	if RangeConfig.SHOT_SOUND ~= "" and muzzle then
		local sound = Instance.new("Sound")
		sound.SoundId = RangeConfig.SHOT_SOUND
		sound.Volume = 0.4
		sound.Parent = muzzle
		sound:Play()
		sound.Ended:Once(function()
			sound:Destroy()
		end)
	end
end

-- Aiming and firing ------------------------------------------------------------------

local function aimPoint(character: Model): Vector3?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local screen = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(screen.X, screen.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character, getEffects() }
	local distance = RangeConfig.MAX_RANGE + 60
	local result = workspace:Raycast(ray.Origin, ray.Direction * distance, params)
	return if result then result.Position else ray.Origin + ray.Direction * distance
end

local function fire(rifle: Tool)
	local now = os.clock()
	if now - lastShot < RangeConfig.FIRE_COOLDOWN or not fireRemote then
		return
	end
	local character = player.Character
	local muzzle = rifle:FindFirstChild("Muzzle")
	if not character or not muzzle or not muzzle:IsA("BasePart") then
		return
	end
	local aim = aimPoint(character)
	if not aim then
		return
	end
	lastShot = now

	-- Draw the bolt the same way the server will cast it: from the muzzle.
	local from = muzzle.Position
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character, getEffects() }
	local direction = (aim - from).Unit * RangeConfig.MAX_RANGE
	local result = workspace:Raycast(from, direction, params)
	drawBolt(from, if result then result.Position else from + direction)
	flashMuzzle(rifle)

	fireRemote:FireServer(aim)
end

local function buildCrosshair(): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "LaserCrosshair"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.DisplayOrder = 5

	local ring = Instance.new("Frame")
	ring.Name = "Ring"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Size = UDim2.fromOffset(26, 26)
	ring.BackgroundTransparency = 1
	ring.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = ring
	local stroke = Instance.new("UIStroke")
	stroke.Color = BEAM_COLOR
	stroke.Thickness = 2
	stroke.Parent = ring
	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(4, 4)
	dot.BackgroundColor3 = Color3.new(1, 1, 1)
	dot.Parent = ring
	local dotCorner = Instance.new("UICorner")
	dotCorner.CornerRadius = UDim.new(1, 0)
	dotCorner.Parent = dot

	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.new(0.5, 0, 1, -110)
	label.Size = UDim2.fromOffset(320, 30)
	label.BackgroundColor3 = Color3.fromRGB(10, 16, 28)
	label.BackgroundTransparency = 0.3
	label.Font = Enum.Font.GothamBold
	label.TextSize = 18
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = "Click to fire · Hits: 0"
	label.Parent = gui
	local labelCorner = Instance.new("UICorner")
	labelCorner.CornerRadius = UDim.new(0, 8)
	labelCorner.Parent = label
	hitsLabel = label

	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

local function updateHits()
	if hitsLabel then
		local hits = player:GetAttribute(RangeConfig.HITS_ATTRIBUTE)
		hitsLabel.Text = `Click to fire · Hits: {if typeof(hits) == "number" then hits else 0}`
	end
end

local function onRifleEquipped(rifle: Tool)
	local gui = crosshair or buildCrosshair()
	crosshair = gui
	gui.Enabled = true
	updateHits()
	local ring = gui:FindFirstChild("Ring") :: Frame
	if aimConnection then
		aimConnection:Disconnect()
	end
	aimConnection = RunService.RenderStepped:Connect(function()
		local mouse = UserInputService:GetMouseLocation()
		ring.Position = UDim2.fromOffset(mouse.X, mouse.Y)
	end)

	local activated = rifle.Activated:Connect(function()
		fire(rifle)
	end)
	rifle.Unequipped:Once(function()
		activated:Disconnect()
		gui.Enabled = false
		if aimConnection then
			aimConnection:Disconnect()
			aimConnection = nil
		end
	end)
end

local function watchCharacter(character: Model)
	character.ChildAdded:Connect(function(child)
		if child:IsA("Tool") and child.Name == RangeConfig.RIFLE_NAME then
			onRifleEquipped(child)
		end
	end)
end

-- Targets -----------------------------------------------------------------------------

type TargetView = {
	hinge: BasePart,
	faces: { { part: BasePart, offset: CFrame } },
	angle: NumberValue,
}

local targets: { [Model]: TargetView } = {}

local function applyTip(view: TargetView)
	local pivot = view.hinge.CFrame * CFrame.Angles(math.rad(view.angle.Value), 0, 0)
	for _, face in view.faces do
		face.part.CFrame = pivot * face.offset
	end
end

local function addTarget(instance: Instance)
	if not instance:IsA("Model") or targets[instance] then
		return
	end
	local model = instance
	local hinge = model:WaitForChild("Hinge", 10)
	if not hinge or not hinge:IsA("BasePart") then
		return
	end
	local view: TargetView = { hinge = hinge, faces = {}, angle = Instance.new("NumberValue") }
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child.Name:sub(1, 4) == "Face" then
			table.insert(
				view.faces,
				{ part = child, offset = hinge.CFrame:ToObjectSpace(child.CFrame) }
			)
		end
	end
	targets[model] = view
	view.angle.Changed:Connect(function()
		applyTip(view)
	end)
	local function update(instant: boolean)
		local down = model:GetAttribute("Down") == true
		local goal = if down then TIP_DEGREES else 0
		if instant then
			view.angle.Value = goal
		else
			TweenService:Create(
				view.angle,
				TweenInfo.new(
					if down then 0.25 else 0.45,
					if down then Enum.EasingStyle.Quad else Enum.EasingStyle.Back,
					Enum.EasingDirection.Out
				),
				{ Value = goal }
			):Play()
		end
	end
	update(true)
	model:GetAttributeChangedSignal("Down"):Connect(function()
		update(false)
	end)
end

function LaserRifleController.init() end

function LaserRifleController.start()
	task.spawn(function()
		local remotes = ReplicatedStorage:WaitForChild(RangeConfig.REMOTES_FOLDER)
		local fireInstance = remotes:WaitForChild(RangeConfig.FIRE_REMOTE)
		local fired = remotes:WaitForChild(RangeConfig.FIRED_REMOTE)
		if fireInstance:IsA("RemoteEvent") then
			fireRemote = fireInstance
		end
		if fired:IsA("RemoteEvent") then
			fired.OnClientEvent:Connect(function(shooter: unknown, from: unknown, to: unknown)
				if shooter ~= player and typeof(from) == "Vector3" and typeof(to) == "Vector3" then
					drawBolt(from, to)
				end
			end)
		end
	end)

	player:GetAttributeChangedSignal(RangeConfig.HITS_ATTRIBUTE):Connect(updateHits)
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		watchCharacter(player.Character)
	end

	CollectionService:GetInstanceAddedSignal(RangeConfig.TARGET_TAG):Connect(function(target)
		task.spawn(addTarget, target)
	end)
	CollectionService:GetInstanceRemovedSignal(RangeConfig.TARGET_TAG):Connect(function(target)
		if target:IsA("Model") then
			local view = targets[target]
			if view then
				view.angle:Destroy()
				targets[target] = nil
			end
		end
	end)
	for _, target in CollectionService:GetTagged(RangeConfig.TARGET_TAG) do
		task.spawn(addTarget, target)
	end
end

return LaserRifleController
