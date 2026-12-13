--!strict
-- Keeps the camera in first person: you see the base through your
-- astronaut's eyes and cannot zoom out to third person. The project file
-- also sets StarterPlayer.CameraMode; this covers places where it was not
-- synced. Scripted cameras (title screen, character creator) still work,
-- because they switch the camera type while they run.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any

local player = Players.LocalPlayer

local CameraController = {}

local function lock()
	if player.CameraMode ~= Enum.CameraMode.LockFirstPerson then
		player.CameraMode = Enum.CameraMode.LockFirstPerson
	end
end

function CameraController.init() end

function CameraController.start()
	if not Config.Camera.FIRST_PERSON_ONLY then
		return
	end
	lock()
	player:GetPropertyChangedSignal("CameraMode"):Connect(lock)
	player.CharacterAdded:Connect(lock)
end

return CameraController
