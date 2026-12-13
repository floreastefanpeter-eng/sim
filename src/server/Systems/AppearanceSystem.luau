--!strict
-- The character creator's server side: checks what the client picked and
-- puts it on the character.
--
-- * PreviewLooks (RemoteEvent): the client sends skin/hair/face picks while
--   the player browses, so they see the change on their own character. Only
--   option numbers are accepted, checked against Shared/CharacterOptions.
-- * SaveCharacter (RemoteFunction): first name, last name and looks. Names
--   are checked for shape, then run through Roblox's text filter
--   (TextService), which Roblox requires for any text other players can see.
--   A name the filter changes is refused. Returns (ok, message).
--
-- Every astronaut also wears the crew uniform (Appearance/Uniform.luau), with
-- their last name on the name tape. The chosen look and the uniform are put
-- back on after every respawn. They are kept for this session only; saving
-- them between sessions will come with player data.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local CharacterOptions = require(Shared:WaitForChild("CharacterOptions"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log")) :: any

local Appearance = script.Parent.Parent:WaitForChild("Appearance")
local Look = require(Appearance:WaitForChild("Look"))
local Uniform = require(Appearance:WaitForChild("Uniform"))

type Looks = CharacterOptions.Looks

type Profile = {
	looks: Looks?,
	firstName: string?,
	lastName: string?,
	lastPreview: number,
	lastSave: number,
	saving: boolean,
	-- applyToCharacter runs one at a time per player; a call that comes in
	-- while one is running asks it to go round once more.
	applying: boolean,
	applyAgain: boolean,
}

-- Small limits so a client can't flood the server.
local PREVIEW_MIN_INTERVAL = 0.08
local SAVE_MIN_INTERVAL = 1.5

local AppearanceSystem = {}

local profiles: { [Player]: Profile } = {}
local previewRemote: RemoteEvent
local saveRemote: RemoteFunction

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

local function applyOnce(player: Player)
	local profile = profiles[player]
	local character = player.Character
	if not profile or not character then
		return
	end
	local looks = profile.looks
	if looks then
		if Config.CharacterCreator.REMOVE_AVATAR_ACCESSORIES then
			Look.removeAvatarAccessories(character)
		end
		-- Yields while the face loads; the player may have respawned since.
		Look.applyBody(character, looks, Uniform.SUIT_COLOR)
		if player.Character ~= character then
			return
		end
		Look.applyHair(character, looks)
	end
	if Config.Uniform.ENABLED then
		Uniform.build(character, profile.lastName or player.DisplayName)
	end
	local first, last = profile.firstName, profile.lastName
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and first and last then
		-- The name shown above the head, for everyone.
		humanoid.DisplayName = `{first} {last}`
	end
end

-- Puts the look, hair and uniform on the player's current character.
local function applyToCharacter(player: Player)
	local profile = profiles[player]
	if not profile then
		return
	end
	if profile.applying then
		profile.applyAgain = true
		return
	end
	profile.applying = true
	repeat
		profile.applyAgain = false
		local ok, err = pcall(function()
			applyOnce(player)
		end)
		if not ok then
			Log.warn("AppearanceSystem", `Could not dress {player.Name}: {err}`)
		end
	until not profile.applyAgain or profiles[player] ~= profile
	profile.applying = false
end

-- Returns the name if Roblox's filter leaves it unchanged, nil if the filter
-- changed it, or nil and true if the filter could not be reached.
local function filterName(player: Player, name: string): (string?, boolean)
	local ok, result = pcall(function()
		local filtered =
			TextService:FilterStringAsync(name, player.UserId, Enum.TextFilterContext.PublicChat)
		return filtered:GetNonChatStringForBroadcastAsync()
	end)
	if not ok then
		Log.warn("AppearanceSystem", `Text filter failed: {result}`)
		return nil, true
	end
	if result ~= name then
		return nil, false
	end
	return name, false
end

local function onPreview(player: Player, rawLooks: unknown)
	local profile = profiles[player]
	if not profile then
		return
	end
	local now = os.clock()
	if now - profile.lastPreview < PREVIEW_MIN_INTERVAL then
		return
	end
	profile.lastPreview = now

	local looks = CharacterOptions.sanitizeLooks(rawLooks)
	if not looks then
		return
	end
	profile.looks = looks
	task.spawn(applyToCharacter, player)
end

local function onSave(
	player: Player,
	rawFirst: unknown,
	rawLast: unknown,
	rawLooks: unknown
): (boolean, string)
	local profile = profiles[player]
	if not profile then
		return false, "Please wait a moment and try again."
	end
	local now = os.clock()
	if profile.saving or now - profile.lastSave < SAVE_MIN_INTERVAL then
		return false, "Just a second..."
	end
	profile.lastSave = now

	local looks = CharacterOptions.sanitizeLooks(rawLooks)
	if not looks then
		return false, "Something went wrong with those choices. Try again."
	end
	local first, firstError = CharacterOptions.cleanName(rawFirst, "First name")
	if not first then
		return false, firstError or "Check your first name."
	end
	local last, lastError = CharacterOptions.cleanName(rawLast, "Last name")
	if not last then
		return false, lastError or "Check your last name."
	end

	profile.saving = true
	local cleanFirst, firstFailed = filterName(player, first)
	local cleanLast, lastFailed = filterName(player, last)
	profile.saving = false
	if player.Parent ~= Players then
		return false, ""
	end
	if firstFailed or lastFailed then
		return false, "Couldn't check that name right now. Try again in a moment."
	end
	if not cleanFirst then
		return false, "That first name isn't allowed. Please pick another."
	end
	if not cleanLast then
		return false, "That last name isn't allowed. Please pick another."
	end

	profile.looks = looks
	profile.firstName = cleanFirst
	profile.lastName = cleanLast
	player:SetAttribute(CharacterOptions.FIRST_NAME_ATTRIBUTE, cleanFirst)
	player:SetAttribute(CharacterOptions.LAST_NAME_ATTRIBUTE, cleanLast)
	player:SetAttribute(CharacterOptions.SAVED_ATTRIBUTE, true)
	task.spawn(applyToCharacter, player)
	Log.info("AppearanceSystem", `{player.Name} is now {cleanFirst} {cleanLast}`)
	return true, `Welcome aboard, {cleanFirst}!`
end

local function onCharacterAdded(player: Player, character: Model)
	if not character:WaitForChild("Head", 10) then
		return
	end
	-- Avatar hats, hair and clothes can arrive a moment after the character.
	-- Take them off as they come while a look is chosen, so they don't cover
	-- the uniform.
	if Config.CharacterCreator.REMOVE_AVATAR_ACCESSORIES then
		character.ChildAdded:Connect(function(child)
			local profile = profiles[player]
			if Look.isAvatarClutter(child) and profile and profile.looks then
				task.defer(function()
					child:Destroy()
				end)
			end
		end)
	end
	if not character:IsDescendantOf(workspace) then
		character.AncestryChanged:Wait()
	end
	applyToCharacter(player)
end

local function onPlayerAdded(player: Player)
	if profiles[player] then
		return
	end
	profiles[player] = {
		looks = nil,
		firstName = nil,
		lastName = nil,
		lastPreview = 0,
		lastSave = 0,
		saving = false,
		applying = false,
		applyAgain = false,
	}
	player:SetAttribute(CharacterOptions.SAVED_ATTRIBUTE, not Config.CharacterCreator.ENABLED)
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	player.CharacterAppearanceLoaded:Connect(function(character)
		-- Roblox just put the player's own avatar on: dress them again.
		Look.forget(character)
		applyToCharacter(player)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
end

function AppearanceSystem.init()
	local folder = getRemotesFolder()

	local preview = Instance.new("RemoteEvent")
	preview.Name = CharacterOptions.PREVIEW_REMOTE
	preview.Parent = folder
	previewRemote = preview

	local save = Instance.new("RemoteFunction")
	save.Name = CharacterOptions.SAVE_REMOTE
	save.Parent = folder
	saveRemote = save
end

function AppearanceSystem.start()
	previewRemote.OnServerEvent:Connect(onPreview)
	saveRemote.OnServerInvoke = onSave

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		profiles[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return AppearanceSystem
