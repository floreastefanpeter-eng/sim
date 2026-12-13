--!strict
-- EVA repair jobs: equipment at the outdoor work sites breaks down and the
-- crew has to suit up, walk (or drive) out and fix it before time runs out.
--
-- * A job has a few broken parts near one site. Hold E on each to repair it.
-- * While a site has a job, its oxygen station is offline, so the trip runs
--   on the air in your tank (or in the rover's cabin).
-- * Every player who repairs a part gets XP and credits, and everyone who
--   helped gets a bonus when the whole job is done in time.
-- * Jobs are listed on the mission board in the airlock and on the HUD
--   (ReplicatedStorage.MissionState, attribute "EvaJobs").
--
-- Other systems can call EvaMissionSystem.spawnJob() (dust storms do).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local MissionConfig = require(Shared:WaitForChild("MissionConfig"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log")) :: any

local Missions = script.Parent.Parent:WaitForChild("Missions")
local Net = require(Missions:WaitForChild("Net"))
local Objective = require(Missions:WaitForChild("Objective"))
local Spots = require(Missions:WaitForChild("Spots"))

type Objective = Objective.Objective

type Site = {
	id: string,
	name: string,
	center: Vector3,
	jobs: { string },
}

type Job = {
	site: Site,
	title: string,
	deadline: number,
	objectives: { Objective },
	helpers: { [Player]: true },
	finished: boolean,
	station: BasePart?,
}

local Eva = MissionConfig.Eva

local SITE_INFO: { [string]: { name: string, jobs: { string } } } = {
	SolarField = {
		name = "Solar Field",
		jobs = {
			"Replace burnt-out inverters",
			"Fix the panel trackers",
			"Rewire the power junctions",
		},
	},
	CommsMast = {
		name = "Comms Mast",
		jobs = { "Repair the antenna relays", "Replace the signal boosters" },
	},
	DrillSite = {
		name = "Drill Site",
		jobs = { "Unjam the drill's cooling pumps", "Fix the core sample feeder" },
	},
}

local EvaMissionSystem = {}

local rng = Random.new()
local sites: { Site } = {}
local jobs: { [Site]: Job } = {}
local boardLines: { TextLabel } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function left(job: Job): number
	local count = 0
	for _, objective in job.objectives do
		if not objective.done then
			count += 1
		end
	end
	return count
end

local function formatTime(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function publish()
	local list: { any } = {}
	for _, job in jobs do
		table.insert(list, {
			site = job.site.name,
			title = job.title,
			deadline = job.deadline,
			left = left(job),
			total = #job.objectives,
			x = job.site.center.X,
			z = job.site.center.Z,
		})
	end
	table.sort(list, function(a: any, b: any)
		return a.deadline < b.deadline
	end)
	Net.setState(MissionConfig.JOBS_ATTRIBUTE, list)
end

local function refreshBoard()
	if #boardLines == 0 then
		return
	end
	local list: { Job } = {}
	for _, job in jobs do
		table.insert(list, job)
	end
	table.sort(list, function(a: Job, b: Job)
		return a.deadline < b.deadline
	end)
	for i, label in boardLines do
		local job = list[i]
		if job then
			label.Text =
				`{job.site.name:upper()}  ·  {job.title}  ·  {#job.objectives - left(job)}/{#job.objectives}  ·  {formatTime(
					job.deadline - now()
				)}`
			label.TextColor3 = Color3.fromRGB(255, 210, 120)
		elseif i == 1 then
			label.Text = "No jobs right now. Stand by."
			label.TextColor3 = Color3.fromRGB(150, 160, 180)
		else
			label.Text = ""
		end
	end
end

-- The site's oxygen station ------------------------------------------------

local function stationNear(center: Vector3): BasePart?
	local best: BasePart? = nil
	local bestDistance = 70
	for _, tagged in CollectionService:GetTagged(Config.Oxygen.REFILL_STATION_TAG) do
		if tagged:IsA("BasePart") then
			local d = (tagged.Position - Vector3.new(center.X, tagged.Position.Y, center.Z)).Magnitude
			if d < bestDistance then
				best, bestDistance = tagged, d
			end
		end
	end
	return best
end

local function setStationOnline(station: BasePart, online: boolean)
	local prompt = station:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.Enabled = online
	end
	local model = station.Parent
	local light = model and model:FindFirstChild("Light")
	if light and light:IsA("BasePart") then
		light.Color = if online then Color3.fromRGB(60, 220, 140) else Color3.fromRGB(255, 70, 60)
	end
end

-- Jobs ------------------------------------------------------------------------

local function finish(job: Job, solved: boolean)
	if job.finished then
		return
	end
	job.finished = true
	for _, objective in job.objectives do
		if not objective.done then
			objective:destroy()
		end
	end
	if job.station then
		setStationOnline(job.station, true)
	end
	jobs[job.site] = nil
	if solved then
		Net.alertAll(
			"success",
			"EVA job done",
			`{job.site.name}: {job.title}. Nice work out there!`
		)
		for helper in job.helpers do
			Net.reward(helper, Eva.COMPLETE_XP, Eva.COMPLETE_CREDITS, `EVA job: {job.title}`)
		end
	else
		Net.alertAll("warning", "EVA job failed", `{job.site.name}: the crew ran out of time.`)
	end
	publish()
	refreshBoard()
end

local function faultSpot(center: Vector3, used: { Vector3 }): Vector3
	for _ = 1, 10 do
		local spot = Spots.groundSpot(center, 5, Eva.FAULT_SPREAD)
		if spot then
			local clear = true
			for _, other in used do
				if (other - spot).Magnitude < 6 then
					clear = false
					break
				end
			end
			if clear then
				return spot
			end
		end
	end
	-- No terrain (custom map): drop it on whatever is there.
	local probe = center + Vector3.new(rng:NextNumber(-10, 10), 40, rng:NextNumber(-10, 10))
	local hit = Spots.groundBelow(probe, 120)
	return if hit then hit.Position else center
end

-- Starts a job at a free site. reason "storm" words it as storm damage.
-- Returns false when every site already has a job.
function EvaMissionSystem.spawnJob(reason: string?): boolean
	local free: { Site } = {}
	for _, site in sites do
		if not jobs[site] then
			table.insert(free, site)
		end
	end
	if #free == 0 then
		return false
	end
	local site = free[rng:NextInteger(1, #free)]
	local title = if reason == "storm"
		then "Fix the storm damage"
		else site.jobs[rng:NextInteger(1, #site.jobs)]

	local folder = Instance.new("Folder")
	folder.Name = `EvaJob_{site.id}`
	folder.Parent = workspace

	local job: Job = {
		site = site,
		title = title,
		deadline = now() + Eva.TIME_LIMIT,
		objectives = {},
		helpers = {},
		finished = false,
		station = nil,
	}
	local used: { Vector3 } = {}
	for _ = 1, Eva.FAULTS_PER_JOB do
		local spot = faultSpot(site.center, used)
		table.insert(used, spot)
		local cf = CFrame.new(spot) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
		local objective = Objective.create({
			parent = folder,
			kind = "repair",
			cframe = cf,
			action = "Repair",
			objectText = `{site.name} equipment`,
			hold = Eva.REPAIR_HOLD,
			marker = "REPAIR",
			color = Color3.fromRGB(255, 190, 70),
			onDone = function(player: Player)
				if job.finished then
					return
				end
				job.helpers[player] = true
				Net.reward(player, Eva.FIX_XP, Eva.FIX_CREDITS, "EVA repair")
				if left(job) == 0 then
					finish(job, true)
				else
					publish()
					refreshBoard()
				end
			end,
		})
		table.insert(job.objectives, objective)
	end

	if Eva.DISABLE_SITE_OXYGEN then
		local station = stationNear(site.center)
		if station then
			job.station = station
			setStationOnline(station, false)
		end
	end

	-- Clear up the folder once the job is over.
	task.spawn(function()
		while not job.finished do
			task.wait(1)
		end
		folder:Destroy()
	end)

	jobs[site] = job
	local air = if job.station then " Its oxygen station is offline: watch your tank." else ""
	Net.alertAll("warning", `New EVA job: {site.name}`, `{title}. Suit up at the airlock.{air}`)
	publish()
	refreshBoard()
	Log.info("EvaMissionSystem", `Job at {site.name}: {title}`)
	return true
end

-- The mission board in the airlock -------------------------------------------------

local function buildBoard()
	local base = workspace:FindFirstChild("PlanetBase")
	local airlock = base and base:FindFirstChild("Airlock")
	local floor = airlock and airlock:FindFirstChild("Floor")
	if not floor or not floor:IsA("BasePart") then
		return
	end
	-- On the inside of the west wall, facing east.
	local position = floor.Position
		+ Vector3.new(-floor.Size.X / 2 + 1.05, floor.Size.Y / 2 + 6.2, 0)
	local board = Instance.new("Part")
	board.Name = "EvaMissionBoard"
	board.Anchored = true
	board.CanCollide = false
	board.Size = Vector3.new(7, 3.6, 0.15)
	board.CFrame = CFrame.lookAt(position, position + Vector3.new(1, 0, 0))
	board.Color = Color3.fromRGB(10, 16, 28)
	board.Material = Enum.Material.SmoothPlastic
	board.Parent = airlock

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(700, 360)
	gui.LightInfluence = 0
	gui.Brightness = 1.4
	gui.Parent = board

	local title = Instance.new("TextLabel")
	title.BackgroundColor3 = Color3.fromRGB(255, 96, 96)
	title.BorderSizePixel = 0
	title.Size = UDim2.new(1, 0, 0, 64)
	title.Font = Enum.Font.GothamBlack
	title.Text = "EVA JOBS"
	title.TextColor3 = Color3.fromRGB(20, 10, 14)
	title.TextSize = 40
	title.Parent = gui

	for i = 1, 3 do
		local line = Instance.new("TextLabel")
		line.BackgroundTransparency = 1
		line.Position = UDim2.fromOffset(24, 80 + (i - 1) * 74)
		line.Size = UDim2.new(1, -48, 0, 64)
		line.Font = Enum.Font.GothamBold
		line.TextSize = 26
		line.TextWrapped = true
		line.TextXAlignment = Enum.TextXAlignment.Left
		line.TextColor3 = Color3.fromRGB(255, 210, 120)
		line.Text = ""
		line.Parent = gui
		table.insert(boardLines, line)
	end
	refreshBoard()
end

-- Lifecycle ------------------------------------------------------------------------

function EvaMissionSystem.init()
	local configured = Config.World.SITES
	for id, info in SITE_INFO do
		local position = configured[id]
		if typeof(position) == "Vector2" then
			table.insert(sites, {
				id = id,
				name = info.name,
				center = Vector3.new(position.X, 0, position.Y),
				jobs = info.jobs,
			})
		end
	end
	table.sort(sites, function(a: Site, b: Site)
		return a.id < b.id
	end)
end

function EvaMissionSystem.start()
	publish()
	if not Eva.ENABLED or #sites == 0 then
		return
	end
	-- Wait for the base (built in WorldSystem.init) and the terrain.
	local waited = 0
	while not workspace:GetAttribute(MissionConfig.TERRAIN_READY_ATTRIBUTE) and waited < 60 do
		waited += task.wait(1)
	end
	buildBoard()

	local nextAt = os.clock() + Eva.FIRST_JOB_SECONDS
	while true do
		task.wait(1)
		for _, job in jobs do
			if now() >= job.deadline then
				finish(job, false)
			end
		end
		local count = 0
		for _ in jobs do
			count += 1
		end
		if os.clock() >= nextAt then
			if count < Eva.MAX_JOBS and #Players:GetPlayers() > 0 then
				EvaMissionSystem.spawnJob(nil)
			end
			nextAt = os.clock() + rng:NextNumber(Eva.SPAWN_MIN_SECONDS, Eva.SPAWN_MAX_SECONDS)
		end
		refreshBoard()
	end
end

return EvaMissionSystem
