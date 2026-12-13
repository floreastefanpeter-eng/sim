--!strict
-- The daily login reward. Once per day a player can claim credits and XP
-- (Config.DailyReward.REWARDS). Claiming on the day after the last claim
-- raises the streak; missing a day starts it again at day 1.
--
-- * ClaimDailyReward (RemoteFunction): the client sends nothing. The server
--   decides whether a reward is due and how big it is. Returns (ok, message).
-- * Player attributes for the reward panel:
--     DailyRewardReady  true when today's reward hasn't been claimed
--     DailyStreak       the streak, counting today's claim (or the claim
--                       that is waiting)
--     DailyRewardDay    which box of the reward cycle that is (1 = first)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local DailyTasks = require(Shared:WaitForChild("DailyTasks"))
local Types = require(Shared:WaitForChild("Types"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log")) :: any

local Data = script.Parent.Parent:WaitForChild("Data")
local PlayerData = require(Data:WaitForChild("PlayerData"))
local Progression = require(Data:WaitForChild("Progression"))

type SaveData = Types.SaveData

local REMOTES_FOLDER = "Remotes"
local CLAIM_REMOTE = "ClaimDailyReward"
local READY_ATTRIBUTE = "DailyRewardReady"
local STREAK_ATTRIBUTE = "DailyStreak"
local DAY_ATTRIBUTE = "DailyRewardDay"
local CLAIM_MIN_INTERVAL = 1

local RewardConfig = Config.DailyReward

local DailyRewardSystem = {}

local lastClaim: { [Player]: number } = {}
local claimRemote: RemoteFunction

local function today(): number
	return DailyTasks.dayNumber(os.time(), Config.Tasks.DAY_LENGTH_SECONDS)
end

-- The streak a claim made today would give.
local function streakIfClaimedToday(data: SaveData): number
	if data.daily.lastClaimDay == today() - 1 then
		return data.daily.streak + 1
	end
	return 1
end

local function cycleDay(streak: number): number
	return ((math.max(streak, 1) - 1) % #RewardConfig.REWARDS) + 1
end

local function publish(player: Player)
	local data = PlayerData.get(player)
	if not data then
		return
	end
	local ready = data.daily.lastClaimDay ~= today()
	local streak = if ready then streakIfClaimedToday(data) else data.daily.streak
	player:SetAttribute(READY_ATTRIBUTE, ready and RewardConfig.ENABLED)
	player:SetAttribute(STREAK_ATTRIBUTE, streak)
	player:SetAttribute(DAY_ATTRIBUTE, cycleDay(streak))
end

local function onClaim(player: Player): (boolean, string)
	if not RewardConfig.ENABLED then
		return false, "Daily rewards are switched off."
	end
	local now = os.clock()
	if now - (lastClaim[player] or 0) < CLAIM_MIN_INTERVAL then
		return false, "Just a second..."
	end
	lastClaim[player] = now

	local data = PlayerData.get(player)
	if not data then
		return false, "Your save is still loading. Try again in a moment."
	end
	local day = today()
	if data.daily.lastClaimDay == day then
		return false, "Already claimed today. Come back tomorrow!"
	end

	local streak = streakIfClaimedToday(data)
	local reward = RewardConfig.REWARDS[cycleDay(streak)]
	data.daily.streak = streak
	data.daily.lastClaimDay = day
	PlayerData.markDirty(player)
	Progression.award(player, {
		xp = reward.xp,
		credits = reward.credits,
		reason = `Daily reward, day {streak}`,
	})
	publish(player)
	Log.info("DailyRewardSystem", `{player.Name} claimed day {streak}`)
	return true, `Day {streak} claimed!`
end

function DailyRewardSystem.init()
	local folder = ReplicatedStorage:FindFirstChild(REMOTES_FOLDER)
	if not folder then
		local newFolder = Instance.new("Folder")
		newFolder.Name = REMOTES_FOLDER
		newFolder.Parent = ReplicatedStorage
		folder = newFolder
	end
	local remote = Instance.new("RemoteFunction")
	remote.Name = CLAIM_REMOTE
	remote.Parent = folder
	claimRemote = remote
end

function DailyRewardSystem.start()
	claimRemote.OnServerInvoke = onClaim
	PlayerData.onLoaded(function(player: Player, _data: SaveData)
		publish(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastClaim[player] = nil
	end)

	-- A new day makes the reward ready again for everyone in the server.
	local shownDay = today()
	while true do
		task.wait(10)
		local day = today()
		if day ~= shownDay then
			shownDay = day
			for _, player in Players:GetPlayers() do
				publish(player)
			end
		end
	end
end

return DailyRewardSystem
