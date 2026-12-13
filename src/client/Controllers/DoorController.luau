--!strict
-- Plays the sliding-door animation on this player's screen. The server only
-- flips each door's "Open" attribute (see DoorSystem); here the two leaves
-- slide apart with a soft ease, the light strips flash white and turn mint
-- while the door is open, and an optional sound plays.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any

local DoorConfig = Config.Doors

local CLOSED_LIGHT = Color3.fromRGB(90, 220, 255)
local OPEN_LIGHT = Color3.fromRGB(120, 255, 190)
local FLASH_LIGHT = Color3.fromRGB(255, 255, 255)

type Leaf = {
	part: BasePart,
	closed: CFrame,
	open: CFrame,
}

type DoorView = {
	model: Model,
	leaves: { Leaf },
	lights: { BasePart },
	closedLight: Color3,
	tweens: { Tween },
	sensor: BasePart?,
	connection: RBXScriptConnection?,
}

local DoorController = {}

local views: { [Model]: DoorView } = {}

local function playSound(view: DoorView, id: string)
	if id == "" or not view.sensor then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = 0.5
	sound.RollOffMaxDistance = 60
	sound.Parent = view.sensor
	sound:Play()
	sound.Ended:Once(function()
		sound:Destroy()
	end)
end

local function animate(view: DoorView, open: boolean, instant: boolean)
	for _, tween in view.tweens do
		tween:Cancel()
	end
	table.clear(view.tweens)

	local seconds = if instant then 0 else DoorConfig.OPEN_SECONDS
	local info = TweenInfo.new(
		seconds,
		if open then Enum.EasingStyle.Quint else Enum.EasingStyle.Cubic,
		if open then Enum.EasingDirection.Out else Enum.EasingDirection.InOut
	)
	-- A short pause on opening, as if the lock releases first.
	local delay = if open and not instant then 0.08 else 0
	for _, leaf in view.leaves do
		local tween = TweenService:Create(
			leaf.part,
			TweenInfo.new(info.Time, info.EasingStyle, info.EasingDirection, 0, false, delay),
			{ CFrame = if open then leaf.open else leaf.closed }
		)
		table.insert(view.tweens, tween)
		tween:Play()
	end

	local target = if open then OPEN_LIGHT else view.closedLight
	for _, light in view.lights do
		if instant then
			light.Color = target
		else
			light.Color = FLASH_LIGHT
			local tween = TweenService:Create(light, TweenInfo.new(0.35), { Color = target })
			table.insert(view.tweens, tween)
			tween:Play()
		end
	end
	if not instant then
		playSound(view, if open then DoorConfig.OPEN_SOUND else DoorConfig.CLOSE_SOUND)
	end
end

local function addDoor(instance: Instance)
	if not instance:IsA("Model") or views[instance] then
		return
	end
	local model = instance
	-- The door can stream in a moment after the tag shows up.
	local left = model:WaitForChild("PanelL", 10)
	local right = model:WaitForChild("PanelR", 10)
	if
		not left
		or not right
		or not left:IsA("BasePart")
		or not right:IsA("BasePart")
		or not model.Parent
	then
		return
	end

	local view: DoorView = {
		model = model,
		leaves = {},
		lights = {},
		closedLight = CLOSED_LIGHT,
		tweens = {},
		sensor = nil,
		connection = nil,
	}
	for _, part in { left, right } do
		local slide = part:GetAttribute("SlideX")
		local distance = if typeof(slide) == "number" then slide else 0
		-- The server never moves the leaves, so this is the closed position.
		local closed = part.CFrame
		table.insert(
			view.leaves,
			{ part = part, closed = closed, open = closed * CFrame.new(distance, 0, 0) }
		)
	end
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child.Name:sub(1, 11) == "StatusLight" then
			table.insert(view.lights, child)
			view.closedLight = child.Color
		end
	end
	local sensor = model:FindFirstChild("Sensor")
	if sensor and sensor:IsA("BasePart") then
		view.sensor = sensor
	end

	views[model] = view
	animate(view, model:GetAttribute("Open") == true, true)
	view.connection = model:GetAttributeChangedSignal("Open"):Connect(function()
		animate(view, model:GetAttribute("Open") == true, false)
	end)
end

local function removeDoor(instance: Instance)
	if not instance:IsA("Model") then
		return
	end
	local view = views[instance]
	if view then
		for _, tween in view.tweens do
			tween:Cancel()
		end
		if view.connection then
			view.connection:Disconnect()
		end
		views[instance] = nil
	end
end

function DoorController.init() end

function DoorController.start()
	CollectionService:GetInstanceAddedSignal(DoorConfig.TAG):Connect(function(door)
		task.spawn(addDoor, door)
	end)
	CollectionService:GetInstanceRemovedSignal(DoorConfig.TAG):Connect(removeDoor)
	for _, door in CollectionService:GetTagged(DoorConfig.TAG) do
		task.spawn(addDoor, door)
	end
end

return DoorController
