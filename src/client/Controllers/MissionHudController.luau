--!strict
-- The mission HUD:
--
-- * Banners at the top for crew alerts (new EVA job, emergency, weather).
-- * A tracker on the right listing what's going on now: the emergency, the
--   weather, open EVA jobs with their time left, and the samples you carry.
-- * A red pulse around the screen edge while an emergency is on.
-- * "+XP / +credits" toasts, only while the player-data system isn't in the
--   place (it shows its own).
--
-- Read-only: everything comes from the server (ReplicatedStorage.MissionState
-- attributes, the CarriedSamples player attribute and the alert remotes).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Minerals = require(Shared:WaitForChild("Minerals"))
local MissionConfig = require(Shared:WaitForChild("MissionConfig"))

local player = Players.LocalPlayer

local TEXT = Color3.fromRGB(235, 240, 245)
local DIM = Color3.fromRGB(150, 160, 180)
local PANEL = Color3.fromRGB(12, 16, 26)
local KIND_COLORS: { [string]: Color3 } = {
	info = Color3.fromRGB(90, 200, 255),
	warning = Color3.fromRGB(255, 190, 70),
	danger = Color3.fromRGB(255, 80, 70),
	success = Color3.fromRGB(110, 235, 150),
}
local EMERGENCY_NAMES: { [string]: string } = {
	fire = "put out",
	leak = "patched",
	power = "reset",
}

type Alert = { kind: string, title: string, body: string }

local MissionHudController = {}

local gui: ScreenGui
local bannerQueue: { Alert } = {}
local bannerBusy = false
local banner: CanvasGroup
local bannerStripe: Frame
local bannerTitle: TextLabel
local bannerBody: TextLabel
local tracker: Frame
local trackerList: Frame
local vignette: Frame
local toastHolder: Frame
local stateFolder: Instance

local emergency: any = nil
local weather: any = nil
local jobs: { any } = {}
local samples: { string } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function formatTime(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function decode(value: any): any
	if typeof(value) ~= "string" then
		return nil
	end
	local ok, result = pcall(HttpService.JSONDecode, HttpService, value)
	return if ok then result else nil
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function label(
	parent: Instance,
	name: string,
	size: number,
	font: Enum.Font,
	color: Color3
): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Font = font
	l.TextSize = size
	l.TextColor3 = color
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextWrapped = true
	l.Parent = parent
	return l
end

-- Sounds ------------------------------------------------------------------------

local function beep(kind: string)
	local sound = Instance.new("Sound")
	if kind == "danger" and MissionConfig.Emergencies.ALARM_SOUND ~= "" then
		sound.SoundId = MissionConfig.Emergencies.ALARM_SOUND
	else
		sound.SoundId = "rbxasset://sounds/electronicpingshort.wav"
		sound.PlaybackSpeed = if kind == "danger" then 0.7 elseif kind == "success" then 1.3 else 1
	end
	sound.Volume = if kind == "danger" then 0.7 else 0.4
	SoundService:PlayLocalSound(sound)
	sound:Destroy()
end

-- Banners -------------------------------------------------------------------------

local function showNextBanner()
	if bannerBusy then
		return
	end
	local alert = table.remove(bannerQueue, 1)
	if not alert then
		return
	end
	bannerBusy = true
	local color = KIND_COLORS[alert.kind] or KIND_COLORS.info
	bannerStripe.BackgroundColor3 = color
	bannerTitle.TextColor3 = color
	bannerTitle.Text = alert.title
	bannerBody.Text = alert.body
	beep(alert.kind)
	if alert.kind == "danger" then
		task.delay(0.35, beep, "danger")
	end

	banner.Visible = true
	banner.Position = UDim2.new(0.5, 0, 0, 60)
	banner.GroupTransparency = 1
	TweenService:Create(banner, TweenInfo.new(0.25), {
		Position = UDim2.new(0.5, 0, 0, 84),
		GroupTransparency = 0,
	}):Play()
	task.delay(if alert.kind == "danger" then 6 else 4.5, function()
		local out = TweenService:Create(banner, TweenInfo.new(0.3), { GroupTransparency = 1 })
		out:Play()
		out.Completed:Wait()
		banner.Visible = false
		bannerBusy = false
		showNextBanner()
	end)
end

local function onAlert(payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	table.insert(bannerQueue, {
		kind = tostring(payload.kind),
		title = tostring(payload.title),
		body = tostring(payload.body),
	})
	showNextBanner()
end

-- Reward toasts -----------------------------------------------------------------------

local function onReward(payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	local xp = tonumber(payload.xp) or 0
	local credits = tonumber(payload.credits) or 0
	local toast = Instance.new("CanvasGroup")
	toast.BackgroundColor3 = PANEL
	toast.BackgroundTransparency = 0.15
	toast.Size = UDim2.fromOffset(240, 46)
	toast.Parent = toastHolder
	corner(toast, 8)
	local top = label(toast, "Amount", 17, Enum.Font.GothamBlack, KIND_COLORS.success)
	top.Position = UDim2.fromOffset(12, 4)
	top.Size = UDim2.new(1, -24, 0, 20)
	top.Text = `+{xp} XP   +{credits} credits`
	local why = label(toast, "Reason", 13, Enum.Font.Gotham, DIM)
	why.Position = UDim2.fromOffset(12, 24)
	why.Size = UDim2.new(1, -24, 0, 18)
	why.Text = tostring(payload.reason)
	task.delay(3.5, function()
		local out = TweenService:Create(toast, TweenInfo.new(0.4), { GroupTransparency = 1 })
		out:Play()
		out.Completed:Wait()
		toast:Destroy()
	end)
end

-- Tracker -------------------------------------------------------------------------------

local function row(order: number, color: Color3, title: string, detail: string)
	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = PANEL
	frame.BackgroundTransparency = 0.2
	frame.Size = UDim2.new(1, 0, 0, 52)
	frame.LayoutOrder = order
	frame.Parent = trackerList
	corner(frame, 8)
	local stripe = Instance.new("Frame")
	stripe.BackgroundColor3 = color
	stripe.BorderSizePixel = 0
	stripe.Size = UDim2.new(0, 4, 1, -12)
	stripe.Position = UDim2.fromOffset(6, 6)
	stripe.Parent = frame
	local t = label(frame, "Title", 15, Enum.Font.GothamBold, color)
	t.Position = UDim2.fromOffset(18, 6)
	t.Size = UDim2.new(1, -26, 0, 18)
	t.TextTruncate = Enum.TextTruncate.AtEnd
	t.Text = title
	local d = label(frame, "Detail", 13, Enum.Font.Gotham, TEXT)
	d.Position = UDim2.fromOffset(18, 26)
	d.Size = UDim2.new(1, -26, 0, 20)
	d.TextTruncate = Enum.TextTruncate.AtEnd
	d.Text = detail
end

local function redraw()
	for _, child in trackerList:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local t = now()
	local order = 0

	if emergency and emergency.active then
		order += 1
		local done = tonumber(emergency.fixed) or 0
		local left = tonumber(emergency.left) or 0
		row(
			order,
			KIND_COLORS.danger,
			`EMERGENCY: {emergency.title}`,
			`{emergency.where} · {done}/{done + left} {EMERGENCY_NAMES[emergency.kind] or "fixed"} · {formatTime(
				(tonumber(emergency.deadline) or t) - t
			)}`
		)
	end

	if weather and weather.phase ~= "clear" and weather.kind then
		order += 1
		local name = if weather.kind == "storm" then "Dust storm" else "Meteor shower"
		local when = formatTime((tonumber(weather.endsAt) or t) - t)
		row(
			order,
			KIND_COLORS.warning,
			if weather.phase == "warning" then `{name} incoming` else name,
			if weather.phase == "warning"
				then `Starts in {when}. Get under cover.`
				else `Ends in {when}. Stay inside or in a rover.`
		)
	end

	for _, job in jobs do
		order += 1
		local total = tonumber(job.total) or 0
		local left = tonumber(job.left) or 0
		local distance = ""
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") and tonumber(job.x) and tonumber(job.z) then
			local d = (Vector3.new(job.x, root.Position.Y, job.z) - root.Position).Magnitude
			distance = ` · {math.floor(d)} m`
		end
		row(
			order,
			Color3.fromRGB(255, 200, 90),
			`EVA: {job.site}`,
			`{job.title} · {total - left}/{total}{distance} · {formatTime(
				(tonumber(job.deadline) or t) - t
			)}`
		)
	end

	if #samples > 0 then
		order += 1
		local counts: { [string]: number } = {}
		for _, id in samples do
			counts[id] = (counts[id] or 0) + 1
		end
		local parts = {}
		for _, mineral in Minerals.LIST do
			local count = counts[mineral.id]
			if count then
				table.insert(parts, `{count} {mineral.name}`)
			end
		end
		row(
			order,
			Color3.fromRGB(176, 140, 255),
			`Samples {#samples}/{MissionConfig.Exploration.CARRY_LIMIT}`,
			`{table.concat(parts, ", ")} · hand in at the rover bay`
		)
	end

	tracker.Visible = order > 0
end

local function readState()
	emergency = decode(stateFolder:GetAttribute(MissionConfig.EMERGENCY_ATTRIBUTE))
	weather = decode(stateFolder:GetAttribute(MissionConfig.WEATHER_ATTRIBUTE))
	jobs = decode(stateFolder:GetAttribute(MissionConfig.JOBS_ATTRIBUTE)) or {}
	samples = decode(player:GetAttribute(MissionConfig.SAMPLES_ATTRIBUTE)) or {}
	redraw()
end

-- Building the GUI ------------------------------------------------------------------------

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "MissionHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	vignette = Instance.new("Frame")
	vignette.Name = "EmergencyVignette"
	vignette.BackgroundTransparency = 1
	vignette.Size = UDim2.fromScale(1, 1)
	vignette.Visible = false
	vignette.Parent = gui
	-- A soft red frame around the screen edge.
	for _, side in { "Top", "Bottom", "Left", "Right" } do
		local edge = Instance.new("Frame")
		edge.Name = side
		edge.BorderSizePixel = 0
		edge.BackgroundColor3 = Color3.fromRGB(255, 30, 20)
		local gradient = Instance.new("UIGradient")
		gradient.Transparency = NumberSequence.new(0.2, 1)
		if side == "Top" then
			edge.Size = UDim2.new(1, 0, 0, 90)
			gradient.Rotation = 90
		elseif side == "Bottom" then
			edge.Size = UDim2.new(1, 0, 0, 90)
			edge.Position = UDim2.new(0, 0, 1, -90)
			gradient.Rotation = -90
		elseif side == "Left" then
			edge.Size = UDim2.new(0, 90, 1, 0)
		else
			edge.Size = UDim2.new(0, 90, 1, 0)
			edge.Position = UDim2.new(1, -90, 0, 0)
			gradient.Rotation = 180
		end
		gradient.Parent = edge
		edge.Parent = vignette
	end

	local bannerGroup = Instance.new("CanvasGroup")
	bannerGroup.Name = "Banner"
	bannerGroup.AnchorPoint = Vector2.new(0.5, 0)
	bannerGroup.Size = UDim2.fromOffset(460, 78)
	bannerGroup.BackgroundColor3 = PANEL
	bannerGroup.BackgroundTransparency = 0.1
	bannerGroup.Visible = false
	bannerGroup.Parent = gui
	corner(bannerGroup, 10)
	banner = bannerGroup
	bannerStripe = Instance.new("Frame")
	bannerStripe.BorderSizePixel = 0
	bannerStripe.Size = UDim2.new(0, 6, 1, 0)
	bannerStripe.Parent = bannerGroup
	bannerTitle = label(bannerGroup, "Title", 20, Enum.Font.GothamBlack, TEXT)
	bannerTitle.Position = UDim2.fromOffset(20, 10)
	bannerTitle.Size = UDim2.new(1, -32, 0, 24)
	bannerBody = label(bannerGroup, "Body", 15, Enum.Font.Gotham, TEXT)
	bannerBody.Position = UDim2.fromOffset(20, 36)
	bannerBody.Size = UDim2.new(1, -32, 0, 36)
	bannerBody.TextYAlignment = Enum.TextYAlignment.Top

	tracker = Instance.new("Frame")
	tracker.Name = "Tracker"
	tracker.AnchorPoint = Vector2.new(1, 0.5)
	tracker.Position = UDim2.new(1, -16, 0.45, 0)
	tracker.Size = UDim2.fromOffset(300, 300)
	tracker.BackgroundTransparency = 1
	tracker.Visible = false
	tracker.Parent = gui
	trackerList = Instance.new("Frame")
	trackerList.BackgroundTransparency = 1
	trackerList.Size = UDim2.fromScale(1, 1)
	trackerList.Parent = tracker
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Parent = trackerList

	toastHolder = Instance.new("Frame")
	toastHolder.Name = "Toasts"
	toastHolder.AnchorPoint = Vector2.new(1, 1)
	toastHolder.Position = UDim2.new(1, -16, 1, -110)
	toastHolder.Size = UDim2.fromOffset(240, 200)
	toastHolder.BackgroundTransparency = 1
	toastHolder.Parent = gui
	local toastLayout = Instance.new("UIListLayout")
	toastLayout.Padding = UDim.new(0, 6)
	toastLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	toastLayout.Parent = toastHolder
end

function MissionHudController.init() end

function MissionHudController.start()
	build()
	local remotes = ReplicatedStorage:WaitForChild(MissionConfig.REMOTES_FOLDER)
	local alertRemote = remotes:WaitForChild(MissionConfig.ALERT_REMOTE) :: RemoteEvent
	local rewardRemote = remotes:WaitForChild(MissionConfig.REWARD_REMOTE) :: RemoteEvent
	alertRemote.OnClientEvent:Connect(onAlert)
	rewardRemote.OnClientEvent:Connect(onReward)

	stateFolder = ReplicatedStorage:WaitForChild(MissionConfig.STATE_FOLDER)
	stateFolder.AttributeChanged:Connect(readState)
	player:GetAttributeChangedSignal(MissionConfig.SAMPLES_ATTRIBUTE):Connect(readState)
	readState()

	-- Countdowns tick every second; the emergency glow pulses.
	local pulse = 0
	while true do
		task.wait(0.1)
		pulse += 0.1
		if pulse >= 1 then
			pulse = 0
			redraw()
		end
		local on = emergency ~= nil and emergency.active == true
		vignette.Visible = on
		if on then
			local strength = 0.5 + 0.5 * math.sin(os.clock() * 3)
			for _, edge in vignette:GetChildren() do
				if edge:IsA("Frame") then
					edge.BackgroundTransparency = 0.55 + 0.4 * strength
				end
			end
		end
	end
end

return MissionHudController
