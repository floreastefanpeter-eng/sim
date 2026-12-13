--!strict
-- Gives every astronaut a crew tablet they always hold.
--
-- The tablet is a Tool that is equipped on spawn, cannot be dropped, and is
-- put straight back in the hand if it is ever unequipped. The client hides
-- the backpack bar so there is nothing to swap it with. What the screen shows
-- is drawn by the client (TabletController), from the player's own tasks.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any

local TabletConfig = Config.Tablet
local TOOL_NAME = "CrewTablet"

local TabletSystem = {}

local function makeTablet(): Tool
	local tool = Instance.new("Tool")
	tool.Name = TOOL_NAME
	tool.ToolTip = "Crew tablet"
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	-- Where the tablet sits in the hand: pushed forward and tilted so the
	-- screen faces the astronaut.
	tool.Grip = (CFrame.new(0, 0.1, TabletConfig.FORWARD_OFFSET) * CFrame.Angles(
		math.rad(-TabletConfig.TILT_DEGREES),
		0,
		0
	)):Inverse()

	-- The tablet body. The screen is its top face.
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(1.5, 0.12, 1.05)
	handle.Color = Color3.fromRGB(32, 34, 42)
	handle.Material = Enum.Material.SmoothPlastic
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool

	-- A thin glowing edge so other players can see the tablet is on.
	local glow = Instance.new("Part")
	glow.Name = "ScreenGlow"
	glow.Size = Vector3.new(1.36, 0.02, 0.92)
	glow.Color = Color3.fromRGB(70, 120, 200)
	glow.Material = Enum.Material.Neon
	glow.Transparency = 0.4
	glow.CanCollide = false
	glow.CanQuery = false
	glow.CanTouch = false
	glow.Massless = true
	glow.CFrame = handle.CFrame * CFrame.new(0, 0.065, 0)
	glow.Parent = tool

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = glow
	weld.Parent = handle

	return tool
end

local function onCharacterAdded(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end

	local tool = makeTablet()
	tool.Parent = character -- parenting a Tool to the character equips it

	local function holdingOtherTool(): boolean
		for _, child in character:GetChildren() do
			if child:IsA("Tool") and child ~= tool then
				return true
			end
		end
		return false
	end

	local function reequip()
		task.defer(function()
			if
				tool.Parent
				and tool.Parent ~= character
				and not holdingOtherTool()
				and humanoid.Health > 0
				and character.Parent ~= nil
				and player.Parent ~= nil
			then
				humanoid:EquipTool(tool)
			end
		end)
	end

	-- If anything unequips it (a key press, a script), equip it again,
	-- unless the astronaut has picked up something else to hold, such as a
	-- training rifle. When that is put away the tablet comes back.
	tool.Unequipped:Connect(reequip)
	character.ChildRemoved:Connect(function(child)
		if child:IsA("Tool") and child ~= tool then
			reequip()
		end
	end)
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
end

function TabletSystem.init() end

function TabletSystem.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return TabletSystem
