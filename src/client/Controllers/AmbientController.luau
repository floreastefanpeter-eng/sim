--!strict
-- Small bits of life in the base, played on each player's own screen:
-- holograms that turn slowly (parts tagged "BaseSpin" with a SpinSpeed
-- attribute, degrees per second) and status lights that flicker (parts
-- tagged "BaseBlink"). Purely visual.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local SPIN_TAG = "BaseSpin"
local BLINK_TAG = "BaseBlink"
local BLINK_SECONDS = 0.45

local AmbientController = {}

local spinning: { [BasePart]: number } = {}
local blinking: { [BasePart]: true } = {}

local function addSpin(instance: Instance)
	if instance:IsA("BasePart") then
		local speed = instance:GetAttribute("SpinSpeed")
		spinning[instance] = if typeof(speed) == "number" then speed else 10
	end
end

local function addBlink(instance: Instance)
	if instance:IsA("BasePart") then
		blinking[instance] = true
	end
end

function AmbientController.init() end

function AmbientController.start()
	CollectionService:GetInstanceAddedSignal(SPIN_TAG):Connect(addSpin)
	CollectionService:GetInstanceRemovedSignal(SPIN_TAG):Connect(function(instance)
		if instance:IsA("BasePart") then
			spinning[instance] = nil
		end
	end)
	for _, part in CollectionService:GetTagged(SPIN_TAG) do
		addSpin(part)
	end
	CollectionService:GetInstanceAddedSignal(BLINK_TAG):Connect(addBlink)
	CollectionService:GetInstanceRemovedSignal(BLINK_TAG):Connect(function(instance)
		if instance:IsA("BasePart") then
			blinking[instance] = nil
		end
	end)
	for _, part in CollectionService:GetTagged(BLINK_TAG) do
		addBlink(part)
	end

	RunService.RenderStepped:Connect(function(dt)
		for part, speed in spinning do
			local cf = part.CFrame
			part.CFrame = CFrame.Angles(0, math.rad(speed * dt), 0) * (cf - cf.Position)
				+ cf.Position
		end
	end)

	local rng = Random.new()
	while true do
		task.wait(BLINK_SECONDS)
		for part in blinking do
			if rng:NextNumber() < 0.3 then
				part.Transparency = if part.Transparency > 0.5 then 0 else 0.8
			end
		end
	end
end

return AmbientController
