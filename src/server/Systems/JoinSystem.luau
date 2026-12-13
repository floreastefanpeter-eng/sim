--!strict
-- Controls when characters spawn.
--
-- Roblox normally spawns a character the moment a player joins. This game
-- shows a title screen first, so automatic spawning is off
-- (Players.CharacterAutoLoads = false, also set in default.project.json) and
-- this system spawns the character when the player presses the join button,
-- and again a few seconds after every death.
--
-- With Config.TitleScreen.ENABLED = false, players spawn as soon as they
-- join, like a normal Roblox game.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local CharacterOptions = require(Shared:WaitForChild("CharacterOptions"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log")) :: any

local PlayerData = require(script.Parent.Parent:WaitForChild("Data"):WaitForChild("PlayerData"))

-- Set by AppearanceSystem once a saved name and look are back on.
local APPEARANCE_LOADED_ATTRIBUTE = "AppearanceLoaded"
-- Longest a join waits for the save before spawning anyway.
local LOAD_WAIT_SECONDS = 20

local JoinSystem = {}

local joined: { [Player]: boolean } = {}
local spawning: { [Player]: boolean } = {}
local joinRemote: RemoteEvent

local function getRemotesFolder(): Folder
	local existing = ReplicatedStorage:FindFirstChild(CharacterOptions.REMOTES_FOLDER)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = CharacterOptions.REMOTES_FOLDER
	folder.Parent = ReplicatedStorage
	return folder
end

local function spawnCharacter(player: Player)
	if player.Parent ~= Players or spawning[player] then
		return
	end
	spawning[player] = true
	-- LoadCharacterAsync is the new name of LoadCharacter. Not every Studio
	-- version has it yet, so fall back to the old one.
	local ok, err = pcall(function()
		player:LoadCharacterAsync()
	end)
	if not ok then
		Log.warn("JoinSystem", `LoadCharacterAsync failed ({err}), trying LoadCharacter`)
		ok, err = pcall(function()
			(player :: any):LoadCharacter()
		end)
	end
	spawning[player] = nil
	if ok then
		Log.info("JoinSystem", `Spawned {player.Name}`)
	else
		Log.warn("JoinSystem", `Could not spawn {player.Name}: {err}`)
	end
end

local function onCharacterAdded(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	humanoid.Died:Once(function()
		task.wait(Players.RespawnTime)
		-- Only respawn if nothing else has given them a new character already.
		if player.Character == character then
			spawnCharacter(player)
		end
	end)
end

local function join(player: Player)
	if joined[player] then
		-- Pressed again (e.g. "Try again"): spawn if they still have no body.
		if player.Character == nil then
			spawnCharacter(player)
		end
		return
	end
	Log.info("JoinSystem", `{player.Name} pressed join`)
	joined[player] = true
	-- Spawn only once the save is in, so a returning astronaut keeps their
	-- name and look and skips the character creator.
	PlayerData.waitFor(player, LOAD_WAIT_SECONDS)
	local limit = os.clock() + 8
	while
		player.Parent == Players
		and player:GetAttribute(APPEARANCE_LOADED_ATTRIBUTE) ~= true
		and os.clock() < limit
	do
		task.wait(0.1)
	end
	if player.Parent ~= Players then
		return
	end
	player:SetAttribute(CharacterOptions.JOINED_ATTRIBUTE, true)
	spawnCharacter(player)
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)

	-- In Studio a player can arrive before this script runs and get a
	-- character the old way. Take it back until they press the button.
	local existing = player.Character
	if existing then
		if Config.TitleScreen.ENABLED then
			player.Character = nil
			existing:Destroy()
		else
			joined[player] = true
			player:SetAttribute(CharacterOptions.JOINED_ATTRIBUTE, true)
			task.spawn(onCharacterAdded, player, existing)
			return
		end
	end

	player:SetAttribute(CharacterOptions.JOINED_ATTRIBUTE, false)
	if not Config.TitleScreen.ENABLED then
		join(player)
	end
end

function JoinSystem.init()
	Players.CharacterAutoLoads = false

	local remote = Instance.new("RemoteEvent")
	remote.Name = CharacterOptions.JOIN_REMOTE
	remote.Parent = getRemotesFolder()
	joinRemote = remote
end

function JoinSystem.start()
	-- The client sends no data; pressing join twice does nothing.
	joinRemote.OnServerEvent:Connect(join)

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		joined[player] = nil
		spawning[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return JoinSystem
