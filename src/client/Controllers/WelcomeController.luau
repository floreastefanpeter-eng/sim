--!strict
-- Placeholder controller: prints your rank once the server assigns it.
-- Replace with the real HUD later.

local Players = game:GetService("Players")

local WelcomeController = {}

local function showRank(rank: unknown)
	if typeof(rank) == "string" then
		print(`[AstronautSim] Welcome aboard, {rank}!`)
	end
end

function WelcomeController.init() end

function WelcomeController.start()
	local player = Players.LocalPlayer
	showRank(player:GetAttribute("Rank"))
	player:GetAttributeChangedSignal("Rank"):Connect(function()
		showRank(player:GetAttribute("Rank"))
	end)
end

return WelcomeController
