--!strict
-- Daily tasks: every astronaut gets a short list of base-maintenance jobs
-- each day (see Shared/DailyTasks.luau for the catalogue).
--
-- * Jobs are done at consoles: parts tagged "TaskStation" with a StationId
--   attribute. This system gives each console a hold-to-use prompt.
-- * The server owns progress. When a player uses a console, the server checks
--   they are close enough and that it really is their next step, then saves
--   the progress. The client never reports progress itself.
-- * Progress is published as the player attribute "DailyTasks" (JSON), which
--   the client tablet reads.
-- * When a new day starts, everyone gets a fresh list.
--
-- Today's progress is saved (PlayerData, data.tasks), so leaving and coming
-- back the same day keeps it. Each finished task gives XP and credits, and
-- finishing them all gives a bonus (Config.Progression).

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local DailyTasks = require(Shared:WaitForChild("DailyTasks"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log")) :: any

local Data = script.Parent.Parent:WaitForChild("Data")
local PlayerData = require(Data:WaitForChild("PlayerData"))
local Progression = require(Data:WaitForChild("Progression"))

type DailyState = DailyTasks.DailyState

local TaskConfig = Config.Tasks
local PROMPT_NAME = "TaskPrompt"
-- How often (seconds) the server checks whether a new day has started.
local DAY_CHECK_SECONDS = 5

local TaskSystem = {}

local states: { [Player]: DailyState } = {}
local stationConnections: { [Instance]: RBXScriptConnection } = {}

local function currentDay(): number
	return DailyTasks.dayNumber(os.time(), TaskConfig.DAY_LENGTH_SECONDS)
end

local function publish(player: Player, state: DailyState)
	player:SetAttribute(TaskConfig.STATE_ATTRIBUTE, HttpService:JSONEncode(state))
end

-- Today's list: the saved one if it is from today, otherwise a fresh one.
-- The state table is the one in the save, so progress is saved with it.
local function assignToday(player: Player): DailyState
	local day = currentDay()
	local data = PlayerData.get(player)
	local saved = if data then DailyTasks.parse(data.tasks) else nil
	local state: DailyState
	if saved and saved.day == day and #saved.tasks > 0 then
		state = saved
	else
		state = {
			day = day,
			tasks = DailyTasks.pick(day, player.UserId, TaskConfig.DAILY_COUNT),
		}
	end
	if data then
		data.tasks = state
		PlayerData.markDirty(player)
	end
	states[player] = state
	publish(player, state)
	return state
end

local function rewardFinished(player: Player, def: DailyTasks.TaskDef, state: DailyState)
	local Rewards = Config.Progression
	local data = PlayerData.get(player)
	if data then
		data.stats.tasksCompleted += 1
	end
	Progression.award(player, {
		xp = Rewards.TASK_XP,
		credits = Rewards.TASK_CREDITS,
		reason = def.name,
	})
	if DailyTasks.countDone(state) == #state.tasks then
		Progression.award(player, {
			xp = Rewards.ALL_TASKS_XP,
			credits = Rewards.ALL_TASKS_CREDITS,
			reason = "All of today's tasks done!",
		})
	end
end

local function getAliveRoot(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil
	end
	return root
end

-- Public API for other systems (rewards, missions). -----------------------

function TaskSystem.getState(player: Player): DailyState?
	return states[player]
end

function TaskSystem.countDone(player: Player): number
	local state = states[player]
	return if state then DailyTasks.countDone(state) else 0
end

-- Console use --------------------------------------------------------------

local function onStationUsed(player: Player, station: BasePart)
	local root = getAliveRoot(player)
	if not root then
		return
	end
	-- Don't trust the prompt alone: check the player is really close.
	if (root.Position - station.Position).Magnitude > TaskConfig.USE_RANGE + 4 then
		return
	end

	local stationId = station:GetAttribute(TaskConfig.STATION_ID_ATTRIBUTE)
	if typeof(stationId) ~= "string" then
		return
	end
	local def, stepIndex = DailyTasks.forStation(stationId)
	if not def or not stepIndex then
		return
	end

	local state = states[player]
	if not state or state.day ~= currentDay() then
		-- A new day started since the last check; hand out the new list.
		assignToday(player)
		return
	end

	for _, progress in state.tasks do
		if progress.id == def.id then
			-- Only the next step counts, so steps are done in order.
			if progress.done == stepIndex - 1 then
				progress.done = stepIndex
				publish(player, state)
				PlayerData.markDirty(player)
				if DailyTasks.isDone(progress) then
					Log.info("TaskSystem", `{player.Name} finished "{def.name}"`)
					rewardFinished(player, def, state)
				end
			end
			return
		end
	end
end

local function addStation(instance: Instance)
	if not instance:IsA("BasePart") then
		Log.warn("TaskSystem", `{instance:GetFullName()} is tagged TaskStation but is not a part`)
		return
	end
	local station = instance
	if stationConnections[station] then
		return
	end
	local stationId = station:GetAttribute(TaskConfig.STATION_ID_ATTRIBUTE)
	local def, stepIndex =
		DailyTasks.forStation(if typeof(stationId) == "string" then stationId else "")
	if not def or not stepIndex then
		Log.warn(
			"TaskSystem",
			`{station:GetFullName()} has no valid StationId attribute (got {tostring(stationId)})`
		)
		return
	end
	local step = def.steps[stepIndex]

	local prompt = station:FindFirstChild(PROMPT_NAME)
	if not prompt or not prompt:IsA("ProximityPrompt") then
		local newPrompt = Instance.new("ProximityPrompt")
		newPrompt.Name = PROMPT_NAME
		newPrompt.Parent = station
		prompt = newPrompt
	end
	local taskPrompt = prompt :: ProximityPrompt
	taskPrompt.ActionText = step.action
	taskPrompt.ObjectText = def.name
	taskPrompt.HoldDuration = step.hold
	taskPrompt.MaxActivationDistance = TaskConfig.USE_RANGE
	taskPrompt.RequiresLineOfSight = false

	stationConnections[station] = taskPrompt.Triggered:Connect(function(player: Player)
		onStationUsed(player, station)
	end)
end

local function removeStation(instance: Instance)
	local connection = stationConnections[instance]
	if connection then
		connection:Disconnect()
		stationConnections[instance] = nil
	end
end

-- Lifecycle ----------------------------------------------------------------

function TaskSystem.init()
	CollectionService:GetInstanceAddedSignal(TaskConfig.STATION_TAG):Connect(addStation)
	CollectionService:GetInstanceRemovedSignal(TaskConfig.STATION_TAG):Connect(removeStation)
end

function TaskSystem.start()
	for _, station in CollectionService:GetTagged(TaskConfig.STATION_TAG) do
		addStation(station)
	end

	Players.PlayerAdded:Connect(assignToday)
	-- Swap in the saved list once the save has loaded.
	PlayerData.onLoaded(function(player: Player)
		if player.Parent == Players then
			assignToday(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		states[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		if not states[player] then
			assignToday(player)
		end
	end

	while true do
		task.wait(DAY_CHECK_SECONDS)
		local day = currentDay()
		for player, state in states do
			if state.day ~= day then
				assignToday(player)
			end
		end
	end
end

return TaskSystem
