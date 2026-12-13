--!strict
-- Starts XP, ranks and credits (src/server/Data/Progression.luau): publishes
-- each player's numbers once their save loads and creates the toast remote.

local Progression = require(script.Parent.Parent:WaitForChild("Data"):WaitForChild("Progression"))

local ProgressionSystem = {}

function ProgressionSystem.init() end

function ProgressionSystem.start()
	Progression.start()
end

return ProgressionSystem
