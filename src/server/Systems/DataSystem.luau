--!strict
-- Starts player saving (src/server/Data/PlayerData.luau). The saving code
-- lives in Data/ so any system can require it; this only switches it on.

local PlayerData = require(script.Parent.Parent:WaitForChild("Data"):WaitForChild("PlayerData"))

local DataSystem = {}

function DataSystem.init() end

function DataSystem.start()
	PlayerData.start()
end

return DataSystem
