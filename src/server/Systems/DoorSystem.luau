--!strict
-- Sliding doors. Every model tagged Config.Doors.TAG (built by
-- World/Doors.luau) gets its "Open" prompt wired up here.
--
-- The server owns whether a door is open (the model's "Open" attribute) and
-- closes it again once nobody has been near it for a few seconds. It never
-- moves the door leaves itself: each client's DoorController plays the slide
-- locally when the attribute changes, so the animation is smooth.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any

local DoorConfig = Config.Doors
local CHECK_SECONDS = 0.5

type DoorState = {
	model: Model,
	sensor: BasePart,
	prompt: ProximityPrompt,
	openedAt: number,
	connection: RBXScriptConnection,
}

local DoorSystem = {}

local doors: { [Model]: DoorState } = {}

local function anyoneNear(position: Vector3, range: number): boolean
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") and (root.Position - position).Magnitude <= range then
			return true
		end
	end
	return false
end

-- Someone standing right in the doorway, where the leaves would close.
local function doorwayBlocked(state: DoorState): boolean
	local frame = state.sensor.CFrame
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local p = frame:PointToObjectSpace(root.Position)
			if math.abs(p.X) < 5 and math.abs(p.Z) < 2 and math.abs(p.Y) < 6 then
				return true
			end
		end
	end
	return false
end

local function setOpen(state: DoorState, open: boolean)
	state.model:SetAttribute("Open", open)
	state.prompt.ActionText = if open then "Close" else "Open"
	if open then
		state.openedAt = os.clock()
	end
end

local function addDoor(instance: Instance)
	if not instance:IsA("Model") or doors[instance] then
		return
	end
	local sensor = instance:FindFirstChild("Sensor")
	local prompt = sensor and sensor:FindFirstChild("DoorPrompt")
	if
		not sensor
		or not sensor:IsA("BasePart")
		or not prompt
		or not prompt:IsA("ProximityPrompt")
	then
		return
	end
	local state: DoorState
	state = {
		model = instance,
		sensor = sensor,
		prompt = prompt,
		openedAt = 0,
		-- The prompt only fires for players within its range, so the
		-- distance is already checked by the engine.
		connection = prompt.Triggered:Connect(function()
			local open = instance:GetAttribute("Open") == true
			if open and doorwayBlocked(state) then
				return
			end
			setOpen(state, not open)
		end),
	}
	doors[instance] = state
	setOpen(state, instance:GetAttribute("Open") == true)
end

local function removeDoor(instance: Instance)
	if instance:IsA("Model") then
		local state = doors[instance]
		if state then
			state.connection:Disconnect()
			doors[instance] = nil
		end
	end
end

local function closeIdleDoors()
	local now = os.clock()
	for _, state in doors do
		if
			state.model:GetAttribute("Open") == true
			and now - state.openedAt >= DoorConfig.AUTO_CLOSE_SECONDS
			and not anyoneNear(state.sensor.Position, DoorConfig.HOLD_OPEN_RANGE)
		then
			setOpen(state, false)
		elseif
			state.model:GetAttribute("Open") == true
			and anyoneNear(state.sensor.Position, DoorConfig.HOLD_OPEN_RANGE)
		then
			-- Keep the timer fresh while people are passing through.
			state.openedAt = now
		end
	end
end

function DoorSystem.init() end

function DoorSystem.start()
	CollectionService:GetInstanceAddedSignal(DoorConfig.TAG):Connect(addDoor)
	CollectionService:GetInstanceRemovedSignal(DoorConfig.TAG):Connect(removeDoor)
	for _, door in CollectionService:GetTagged(DoorConfig.TAG) do
		addDoor(door)
	end
	while true do
		task.wait(CHECK_SECONDS)
		closeIdleDoors()
	end
end

return DoorSystem
