--!strict
-- Shared plumbing for the mission systems: the remotes, the MissionState
-- folder the HUD reads, crew alerts and rewards.
--
-- Rewards go through Rewards-style calls to the player-data system
-- (Server/Data/Progression.luau) when it is in the place. Until then they are
-- only shown as a toast, so nothing is saved.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MissionConfig = require(Shared:WaitForChild("MissionConfig"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log")) :: any

export type AlertKind = "info" | "warning" | "danger" | "success"

local Net = {}

local function getFolder(name: string): Folder
	local existing = ReplicatedStorage:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = ReplicatedStorage
	return folder
end

local function getRemote(name: string): RemoteEvent
	local folder = getFolder(MissionConfig.REMOTES_FOLDER)
	local existing = folder:FindFirstChild(name)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = folder
	return remote
end

-- Created when this module is first required, so every remote exists before
-- any system starts.
local alertRemote = getRemote(MissionConfig.ALERT_REMOTE)
local rewardRemote = getRemote(MissionConfig.REWARD_REMOTE)
local stateFolder = getFolder(MissionConfig.STATE_FOLDER)

Net.meteorRemote = getRemote(MissionConfig.METEOR_REMOTE)

-- Publishes a JSON value on ReplicatedStorage.MissionState for the HUD.
function Net.setState(attribute: string, value: any)
	stateFolder:SetAttribute(attribute, HttpService:JSONEncode(value))
end

-- A banner on every player's screen.
function Net.alertAll(kind: AlertKind, title: string, body: string)
	alertRemote:FireAllClients({ kind = kind, title = title, body = body })
end

function Net.alert(player: Player, kind: AlertKind, title: string, body: string)
	alertRemote:FireClient(player, { kind = kind, title = title, body = body })
end

-- Rewards --------------------------------------------------------------------

type Progression = {
	award: (player: Player, reward: { xp: number?, credits: number?, reason: string }) -> (),
}

local progression: Progression? = nil
local lookedUp = false

local function findProgression(): Progression?
	if lookedUp then
		return progression
	end
	lookedUp = true
	local server = script.Parent.Parent
	local data = server:FindFirstChild("Data")
	local module = data and data:FindFirstChild("Progression")
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require, module)
		if ok and typeof(result) == "table" and typeof((result :: any).award) == "function" then
			progression = result :: any
		else
			Log.warn("Missions", `Could not use Data.Progression: {tostring(result)}`)
		end
	end
	return progression
end

-- Gives XP and credits. Uses the player-data system when it exists (it
-- saves them and shows its own toast); otherwise shows a toast only.
function Net.reward(player: Player, xp: number, credits: number, reason: string)
	if player.Parent == nil then
		return
	end
	local p = findProgression()
	if p then
		local ok, err =
			pcall(p.award, player, { xp = xp, credits = credits, reason = reason } :: any)
		if ok then
			return
		end
		Log.warn("Missions", `Progression.award failed: {err}`)
	end
	rewardRemote:FireClient(player, { xp = xp, credits = credits, reason = reason })
end

return Net
