--!strict
-- Studio-only shortcut to start events without waiting for them. While
-- playing in Studio, set the Workspace attribute "MissionTest" (in the
-- Properties window, or from the server command bar) to one of:
--
--   fire, leak, power   -- a base emergency
--   storm, shower       -- weather
--   eva                 -- a new EVA job
--
-- Never runs in a live server.

local RunService = game:GetService("RunService")

local MissionTestSystem = {}

local ATTRIBUTE = "MissionTest"

local function system(name: string): any
	return require(script.Parent:WaitForChild(name) :: ModuleScript) :: any
end

local function run(value: string)
	if value == "fire" or value == "leak" or value == "power" then
		system("EmergencySystem").trigger(value)
	elseif value == "storm" or value == "shower" then
		system("WeatherSystem").trigger(value)
	elseif value == "eva" then
		system("EvaMissionSystem").spawnJob(nil)
	end
end

function MissionTestSystem.init() end

function MissionTestSystem.start()
	if not RunService:IsStudio() then
		return
	end
	workspace:SetAttribute(ATTRIBUTE, "")
	workspace:GetAttributeChangedSignal(ATTRIBUTE):Connect(function()
		local value = workspace:GetAttribute(ATTRIBUTE)
		if typeof(value) == "string" and value ~= "" then
			run(value)
			workspace:SetAttribute(ATTRIBUTE, "")
		end
	end)
end

return MissionTestSystem
