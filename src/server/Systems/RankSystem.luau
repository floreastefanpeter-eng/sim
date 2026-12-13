--!strict
-- Placeholder system: gives every player a starting rank when they join.
-- It shows the system pattern (init/start) and proves Rojo sync works.
-- It will later read the rank from saved player data.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log")) :: any

local RankSystem = {}

local function onPlayerAdded(player: Player)
	player:SetAttribute("Rank", Config.STARTING_RANK)
	Log.info("RankSystem", `{player.Name} joined as {Config.STARTING_RANK}`)
end

function RankSystem.init() end

function RankSystem.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	-- Players who joined before this ran (common in Studio play tests).
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return RankSystem
