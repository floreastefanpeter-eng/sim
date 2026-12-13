--!strict
-- A small driving panel while you sit in a rover: speed, whether the cabin
-- has air, and the controls. The rover itself is driven by the server
-- (RoverSystem) from the seat's input.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

local RoverController = {}

local panel: Frame
local speedLabel: TextLabel
local hintLabel: TextLabel

local function currentRoverSeat(): Seat?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if seat and seat.Parent and seat.Parent.Name:sub(1, 5) == "Rover" then
		return seat :: any
	end
	return nil
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "RoverHud"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -100)
	panel.Size = UDim2.fromOffset(360, 58)
	panel.BackgroundColor3 = Color3.fromRGB(12, 16, 26)
	panel.BackgroundTransparency = 0.2
	panel.Visible = false
	panel.Parent = gui
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = panel

	speedLabel = Instance.new("TextLabel")
	speedLabel.BackgroundTransparency = 1
	speedLabel.Position = UDim2.fromOffset(14, 6)
	speedLabel.Size = UDim2.new(1, -28, 0, 24)
	speedLabel.Font = Enum.Font.GothamBlack
	speedLabel.TextSize = 20
	speedLabel.TextColor3 = Color3.fromRGB(255, 170, 80)
	speedLabel.TextXAlignment = Enum.TextXAlignment.Left
	speedLabel.Parent = panel

	hintLabel = Instance.new("TextLabel")
	hintLabel.BackgroundTransparency = 1
	hintLabel.Position = UDim2.fromOffset(14, 32)
	hintLabel.Size = UDim2.new(1, -28, 0, 20)
	hintLabel.Font = Enum.Font.Gotham
	hintLabel.TextSize = 14
	hintLabel.TextColor3 = Color3.fromRGB(210, 218, 230)
	hintLabel.TextXAlignment = Enum.TextXAlignment.Left
	hintLabel.Parent = panel
end

function RoverController.init() end

function RoverController.start()
	build()
	RunService.Heartbeat:Connect(function()
		local seat = currentRoverSeat()
		panel.Visible = seat ~= nil
		if not seat then
			return
		end
		local speed = seat.AssemblyLinearVelocity.Magnitude
		local air = if player:GetAttribute("InPressurisedArea") == true
			then "cabin air OK"
			else "no air"
		speedLabel.Text = `ROVER  {math.floor(speed + 0.5)} m/s  ·  {air}`
		hintLabel.Text = if seat:IsA("VehicleSeat")
			then "W/S drive  ·  A/D steer  ·  Space to get out"
			else "Riding along  ·  Space to get out"
	end)
end

return RoverController
