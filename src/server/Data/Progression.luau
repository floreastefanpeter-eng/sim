--!strict
-- XP, ranks and credits. The server is the only place they change; clients
-- see them as player attributes (names in Shared/Ranks.luau): XP, Rank (the
-- rank's name), RankIndex (1 = Cadet) and Credits.
--
-- API for other server code (require ServerScriptService.Server.Data.Progression):
--   Progression.award(player, { xp = 25, credits = 10, reason = "Fixed the pump" })
--       Adds XP and/or credits, saves, and shows the player a "+25 XP" toast
--       (and a banner if they reached a new rank). reason is shown on the
--       toast, so write it for players. Returns false if the save isn't
--       loaded yet.
--   Progression.trySpend(player, amount, reason) -> boolean
--       Takes credits only if the player has enough. Use it for every
--       purchase; never trust a price the client sends.
--   Progression.getCredits(player) / getXp(player) / getRankIndex(player)
--   Progression.onRankChanged(fn(player, newIndex, oldIndex))

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Ranks = require(Shared:WaitForChild("Ranks"))
local Types = require(Shared:WaitForChild("Types"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log")) :: any

local PlayerData = require(script.Parent:WaitForChild("PlayerData"))

type SaveData = Types.SaveData

export type Reward = {
	xp: number?,
	credits: number?,
	reason: string,
}

local REMOTES_FOLDER = "Remotes"
local TOAST_REMOTE = "RewardToast"
-- No single reward can be bigger than this (guards against typos).
local MAX_SINGLE_XP = 100000
local MAX_SINGLE_CREDITS = 1000000

local Progression = {}

Progression.TOAST_REMOTE = TOAST_REMOTE

local rankCallbacks: { (Player, number, number) -> () } = {}
local toastRemote: RemoteEvent? = nil

local function getToastRemote(): RemoteEvent
	if toastRemote then
		return toastRemote
	end
	local folder = ReplicatedStorage:FindFirstChild(REMOTES_FOLDER)
	if not folder then
		local newFolder = Instance.new("Folder")
		newFolder.Name = REMOTES_FOLDER
		newFolder.Parent = ReplicatedStorage
		folder = newFolder
	end
	local existing = (folder :: Instance):FindFirstChild(TOAST_REMOTE)
	if existing and existing:IsA("RemoteEvent") then
		toastRemote = existing
		return existing
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = TOAST_REMOTE
	remote.Parent = folder
	toastRemote = remote
	return remote
end

-- A whole, finite, non-negative amount no bigger than limit.
local function cleanAmount(value: number?, limit: number): number
	if typeof(value) ~= "number" or value ~= value then
		return 0
	end
	return math.clamp(math.floor(value), 0, limit)
end

-- Copies the save's numbers onto the player's attributes for the HUD.
function Progression.publish(player: Player)
	local data = PlayerData.get(player)
	if not data then
		return
	end
	local index = Ranks.indexForXp(data.xp)
	player:SetAttribute(Ranks.XP_ATTRIBUTE, data.xp)
	player:SetAttribute(Ranks.CREDITS_ATTRIBUTE, data.credits)
	player:SetAttribute(Ranks.RANK_INDEX_ATTRIBUTE, index)
	player:SetAttribute(Ranks.RANK_ATTRIBUTE, Ranks.get(index).name)
end

function Progression.award(player: Player, reward: Reward): boolean
	local data = PlayerData.get(player)
	if not data then
		Log.warn(
			"Progression",
			`Reward "{reward.reason}" for {player.Name} before their save loaded`
		)
		return false
	end
	local xp = cleanAmount(reward.xp, MAX_SINGLE_XP)
	local credits = cleanAmount(reward.credits, MAX_SINGLE_CREDITS)
	if xp == 0 and credits == 0 then
		return true
	end

	local oldIndex = Ranks.indexForXp(data.xp)
	data.xp += xp
	data.credits = math.min(data.credits + credits, Config.Progression.MAX_CREDITS)
	local newIndex = Ranks.indexForXp(data.xp)
	PlayerData.markDirty(player)
	Progression.publish(player)

	local toast: Types.RewardToast = {
		xp = xp,
		credits = credits,
		reason = string.sub(reward.reason, 1, 80),
		newRank = if newIndex > oldIndex then Ranks.get(newIndex).name else nil,
	}
	getToastRemote():FireClient(player, toast)

	if newIndex ~= oldIndex then
		Log.info("Progression", `{player.Name} is now {Ranks.get(newIndex).name}`)
		for _, callback in rankCallbacks do
			task.spawn(callback, player, newIndex, oldIndex)
		end
	end
	return true
end

function Progression.trySpend(player: Player, amount: number, reason: string): boolean
	local data = PlayerData.get(player)
	if not data then
		return false
	end
	local cost = cleanAmount(amount, Config.Progression.MAX_CREDITS)
	if cost ~= amount or data.credits < cost then
		return false
	end
	data.credits -= cost
	PlayerData.markDirty(player)
	Progression.publish(player)
	Log.info("Progression", `{player.Name} spent {cost} credits: {reason}`)
	return true
end

function Progression.getCredits(player: Player): number
	local data = PlayerData.get(player)
	return if data then data.credits else 0
end

function Progression.getXp(player: Player): number
	local data = PlayerData.get(player)
	return if data then data.xp else 0
end

function Progression.getRankIndex(player: Player): number
	return Ranks.indexForXp(Progression.getXp(player))
end

function Progression.onRankChanged(callback: (Player, number, number) -> ())
	table.insert(rankCallbacks, callback)
end

-- Called once by Systems/ProgressionSystem.
function Progression.start()
	getToastRemote()
	PlayerData.onLoaded(function(player: Player, _data: SaveData)
		if player.Parent == Players then
			Progression.publish(player)
		end
	end)
end

return Progression
