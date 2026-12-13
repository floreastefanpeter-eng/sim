--!strict
-- The daily task catalogue and the pure rules around it: which tasks an
-- astronaut gets today, and which console each step happens at. No Roblox
-- services here, so both the server (which owns progress) and the client
-- tablet (which only shows it) can use it.
--
-- Every step happens at a console: a part tagged "TaskStation" whose
-- StationId attribute matches the step's `station`. Each station id is used
-- by exactly one step, so a console always knows which job it is for.

export type Step = {
	-- StationId of the console where this step is done.
	station: string,
	-- Text on the console's prompt, e.g. "Swap cartridge".
	action: string,
	-- Seconds the player holds the prompt.
	hold: number,
	-- Only when this step is somewhere else than the task's room.
	room: string?,
	outside: boolean?,
}

export type TaskDef = {
	id: string,
	name: string,
	-- Where on the base the task is, shown on the tablet.
	room: string,
	-- True when the task is somewhere without air (oxygen drains).
	outside: boolean,
	steps: { Step },
}

-- How far a player has got with one task today.
export type Progress = {
	id: string,
	-- Number of steps finished. The task is done when this equals #steps.
	done: number,
}

export type DailyState = {
	day: number,
	tasks: { Progress },
}

local DailyTasks = {}

local CATALOG: { TaskDef } = {
	{
		id = "scrubber",
		name = "Swap the CO2 scrubber cartridge",
		room = "Bio Dome",
		outside = false,
		steps = { { station = "LS_Scrubber", action = "Swap cartridge", hold = 3 } },
	},
	{
		id = "o2filter",
		name = "Clear the O2 generator filter",
		room = "Bio Dome",
		outside = false,
		steps = { { station = "LS_O2Filter", action = "Clear filter", hold = 4 } },
	},
	{
		id = "conduits",
		name = "Reroute the power conduits",
		room = "Equipment Dome",
		outside = false,
		steps = { { station = "PW_Conduits", action = "Reroute power", hold = 4 } },
	},
	{
		id = "coolant",
		name = "Bleed the reactor coolant loop",
		room = "Equipment Dome",
		outside = false,
		steps = { { station = "PW_Coolant", action = "Bleed coolant", hold = 3 } },
	},
	{
		id = "fuelcell",
		name = "Charge the rover fuel cell",
		room = "Rover Bay (no air)",
		outside = true,
		steps = {
			{ station = "RB_Charger", action = "Charge fuel cell", hold = 4 },
			{ station = "RB_Rover", action = "Fit fuel cell", hold = 2 },
		},
	},
	{
		id = "report",
		name = "Send the daily report to Earth",
		room = "Research Dome",
		outside = false,
		steps = {
			{ station = "CM_Report", action = "Compile report", hold = 3 },
			{ station = "CM_Uplink", action = "Transmit", hold = 4 },
		},
	},
	{
		id = "medbay",
		name = "Restock the med bay",
		room = "Recreation Dome",
		outside = false,
		steps = { { station = "ML_Cabinet", action = "Restock supplies", hold = 3 } },
	},
	{
		id = "seals",
		name = "Pressure-test the airlock seals",
		room = "Airlock (no air)",
		outside = true,
		steps = { { station = "AL_Seals", action = "Test seals", hold = 3 } },
	},
	{
		id = "recycler",
		name = "Empty the water recycler",
		room = "Recreation Dome",
		outside = false,
		steps = { { station = "HB_Recycler", action = "Empty recycler", hold = 3 } },
	},
	{
		id = "dish",
		name = "Realign the comms dish",
		room = "Comms Ridge (outside)",
		outside = true,
		steps = { { station = "EX_CommsDish", action = "Realign dish", hold = 5 } },
	},
	{
		id = "solar",
		name = "Brush dust off the solar array",
		room = "Solar Field (outside)",
		outside = true,
		steps = { { station = "EX_Solar", action = "Brush panels", hold = 4 } },
	},
	{
		id = "core",
		name = "Drill and analyse a rock core",
		room = "Drill Site (outside)",
		outside = true,
		steps = {
			{ station = "EX_Drill", action = "Drill core", hold = 5 },
			{
				station = "ML_Analyser",
				action = "Analyse core",
				hold = 3,
				room = "Research Dome",
				outside = false,
			},
		},
	},
}

local byId: { [string]: TaskDef } = {}
local byStation: { [string]: { task: TaskDef, step: number } } = {}
local order: { [string]: number } = {}
for index, task in CATALOG do
	byId[task.id] = task
	order[task.id] = index
	for stepIndex, step in task.steps do
		assert(not byStation[step.station], `Station {step.station} is used twice`)
		byStation[step.station] = { task = task, step = stepIndex }
	end
end

DailyTasks.CATALOG = CATALOG

function DailyTasks.get(id: string): TaskDef?
	return byId[id]
end

-- Which task and step a console is for, or nil if the id is unknown.
function DailyTasks.forStation(stationId: string): (TaskDef?, number?)
	local entry = byStation[stationId]
	if not entry then
		return nil, nil
	end
	return entry.task, entry.step
end

-- All station ids, in catalogue order. Useful for building consoles.
function DailyTasks.allStations(): { string }
	local list = {}
	for _, task in CATALOG do
		for _, step in task.steps do
			table.insert(list, step.station)
		end
	end
	return list
end

function DailyTasks.dayNumber(now: number, dayLength: number): number
	return now // dayLength
end

function DailyTasks.secondsUntilReset(now: number, dayLength: number): number
	return dayLength - (now % dayLength)
end

-- Today's tasks for one player. The same player gets the same tasks all day
-- (even after rejoining), and a fresh mix the next day.
function DailyTasks.pick(day: number, userId: number, count: number): { Progress }
	local ids = {}
	for _, task in CATALOG do
		table.insert(ids, task.id)
	end
	local rng = Random.new(day * 7919 + userId)
	for i = #ids, 2, -1 do
		local j = rng:NextInteger(1, i)
		ids[i], ids[j] = ids[j], ids[i]
	end
	local chosen = {}
	for i = 1, math.min(count, #ids) do
		table.insert(chosen, ids[i])
	end
	table.sort(chosen, function(a, b)
		return order[a] < order[b]
	end)
	local progress: { Progress } = {}
	for _, id in chosen do
		table.insert(progress, { id = id, done = 0 })
	end
	return progress
end

function DailyTasks.isDone(progress: Progress): boolean
	local task = byId[progress.id]
	return task ~= nil and progress.done >= #task.steps
end

-- The step this player should do next for a task, or nil when it is done.
function DailyTasks.nextStep(progress: Progress): Step?
	local task = byId[progress.id]
	if not task then
		return nil
	end
	return task.steps[progress.done + 1]
end

function DailyTasks.countDone(state: DailyState): number
	local count = 0
	for _, progress in state.tasks do
		if DailyTasks.isDone(progress) then
			count += 1
		end
	end
	return count
end

-- Checks a state decoded from JSON (the client reads it from an attribute).
function DailyTasks.parse(value: unknown): DailyState?
	if typeof(value) ~= "table" then
		return nil
	end
	local raw = value :: any
	if typeof(raw.day) ~= "number" or typeof(raw.tasks) ~= "table" then
		return nil
	end
	local tasks: { Progress } = {}
	for _, entry in raw.tasks do
		if
			typeof(entry) == "table"
			and typeof(entry.id) == "string"
			and typeof(entry.done) == "number"
			and byId[entry.id]
		then
			table.insert(tasks, { id = entry.id, done = entry.done })
		end
	end
	return { day = raw.day, tasks = tasks }
end

return DailyTasks
