--!strict
-- Saves each player's progress between visits, using a Roblox DataStore.
--
-- How it stays safe:
-- * Session lock. While a server has a player's save open it writes its
--   JobId into the save. Another server (say the player switched servers
--   quickly) waits for the lock to be let go instead of loading old data
--   and overwriting newer progress. A lock that hasn't been refreshed for
--   Config.Data.LOCK_EXPIRE_SECONDS belongs to a crashed server and is taken.
-- * Only UpdateAsync, retried with growing waits when Roblox is busy.
-- * Saves every Config.Data.AUTOSAVE_SECONDS, when a player leaves, and
--   when the server shuts down (BindToClose).
-- * A save that failed to load is never written, so a hiccup can't wipe
--   progress. Live, the player is asked to rejoin; in Studio without API
--   access they play without saving (Config.Data.STUDIO_PLAY_WITHOUT_SAVING).
--
-- API for other server code (require ServerScriptService.Server.Data.PlayerData):
--   PlayerData.get(player) -> SaveData?      the live save, nil until loaded
--   PlayerData.waitFor(player, timeout?)     yields until loaded (or nil)
--   PlayerData.onLoaded(fn(player, data))    runs for every loaded player,
--                                            including ones already loaded
--   PlayerData.markDirty(player)             call after changing the save
--   PlayerData.saveNow(player) -> boolean    write now (e.g. after a Robux
--                                            purchase); true once written
--   PlayerData.defineSection(name, default)  saved data for your own system
--   PlayerData.getSection(player, name)      that system's live table
--   PlayerData.isSaving(player) -> boolean   false when playing unsaved
--
-- XP and credits have their own module, Data/Progression.luau: use that
-- rather than changing data.xp or data.credits here.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Types = require(Shared:WaitForChild("Types"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log")) :: any

export type SaveData = Types.SaveData

-- What is stored under each key: the save plus who has it open.
type Record = {
	data: SaveData?,
	lock: { jobId: string, time: number }?,
}

type Session = {
	data: SaveData,
	-- False when playing without saving (Studio without API access).
	persistent: boolean,
	dirty: boolean,
	saving: boolean,
	lastSave: number,
}

local SAVE_VERSION = 1
local LOAD_ATTEMPTS = 5
local SAVE_ATTEMPTS = 4
local LOG = "PlayerData"
-- Player attribute: true once the save is loaded, false while loading.
local LOADED_ATTRIBUTE = "DataLoaded"
-- Player attribute: false when this session's progress won't be saved.
local SAVING_ATTRIBUTE = "DataSaving"

local DataConfig = Config.Data

local PlayerData = {}

PlayerData.LOADED_ATTRIBUTE = LOADED_ATTRIBUTE
PlayerData.SAVING_ATTRIBUTE = SAVING_ATTRIBUTE

local sessions: { [Player]: Session } = {}
local loading: { [Player]: boolean } = {}
local loadedCallbacks: { (Player, SaveData) -> () } = {}
local sectionDefaults: { [string]: () -> any } = {}
local store: DataStore? = nil
local shuttingDown = false

local function jobId(): string
	-- Empty in Studio; any id works there because only one server runs.
	return if game.JobId ~= "" then game.JobId else "studio"
end

local function keyFor(player: Player): string
	return `player_{player.UserId}`
end

local function getStore(): DataStore?
	if store then
		return store
	end
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(DataConfig.STORE_NAME)
	end)
	if ok then
		store = result
		return result
	end
	Log.warn(LOG, `Could not open the DataStore: {result}`)
	return nil
end

-- Save file shape -----------------------------------------------------------------

local function newSave(): SaveData
	return {
		version = SAVE_VERSION,
		firstName = nil,
		lastName = nil,
		looks = nil,
		xp = 0,
		credits = Config.Progression.STARTING_CREDITS,
		tasks = nil,
		daily = { streak = 0, lastClaimDay = -1 },
		stats = { tasksCompleted = 0, joins = 0, firstJoin = os.time() },
		sections = {},
	}
end

local function number(value: unknown, fallback: number): number
	if typeof(value) == "number" and value == value and math.abs(value) ~= math.huge then
		return value
	end
	return fallback
end

-- Fills in anything missing or broken, so code can rely on the shape. Also
-- where older save versions get upgraded.
local function sanitize(raw: unknown): SaveData
	local data = newSave()
	if typeof(raw) ~= "table" then
		return data
	end
	local t = raw :: any
	if typeof(t.firstName) == "string" and typeof(t.lastName) == "string" then
		data.firstName = t.firstName
		data.lastName = t.lastName
	end
	if typeof(t.looks) == "table" then
		data.looks = t.looks
	end
	data.xp = math.max(0, math.floor(number(t.xp, 0)))
	data.credits =
		math.clamp(math.floor(number(t.credits, data.credits)), 0, Config.Progression.MAX_CREDITS)
	if typeof(t.tasks) == "table" then
		data.tasks = t.tasks
	end
	if typeof(t.daily) == "table" then
		data.daily.streak = math.max(0, math.floor(number(t.daily.streak, 0)))
		data.daily.lastClaimDay = math.floor(number(t.daily.lastClaimDay, -1))
	end
	if typeof(t.stats) == "table" then
		data.stats.tasksCompleted = math.max(0, number(t.stats.tasksCompleted, 0))
		data.stats.joins = math.max(0, number(t.stats.joins, 0))
		data.stats.firstJoin = number(t.stats.firstJoin, os.time())
	end
	if typeof(t.sections) == "table" then
		for name, value in t.sections do
			if typeof(name) == "string" then
				data.sections[name] = value
			end
		end
	end
	-- Future versions: upgrade old shapes here, based on t.version.
	data.version = SAVE_VERSION
	return data
end

local function fillSections(data: SaveData)
	for name, default in sectionDefaults do
		if data.sections[name] == nil then
			data.sections[name] = default()
		end
	end
end

-- DataStore calls -------------------------------------------------------------------

local function isLockFresh(lock: unknown): boolean
	if typeof(lock) ~= "table" then
		return false
	end
	local l = lock :: any
	if typeof(l.jobId) ~= "string" or typeof(l.time) ~= "number" then
		return false
	end
	if l.jobId == jobId() then
		return false
	end
	return os.time() - l.time < DataConfig.LOCK_EXPIRE_SECONDS
end

-- Errors that mean "Studio has no API access", where retrying won't help.
local function isNoAccessError(message: string): boolean
	return string.find(message, "403", 1, true) ~= nil
		or string.find(message, "API Services", 1, true) ~= nil
		or string.find(message, "Studio", 1, true) ~= nil
end

-- Loads and locks a save. Returns the data, or nil and a reason:
-- "locked" (still open on another server) or "error".
local function loadRecord(player: Player): (SaveData?, string?)
	local dataStore = getStore()
	if not dataStore then
		return nil, "error"
	end
	local deadline = os.clock() + DataConfig.LOCK_WAIT_SECONDS
	local errors = 0
	while true do
		local lockedOut = false
		local loaded: unknown = nil
		local ok, err = pcall(function()
			dataStore:UpdateAsync(keyFor(player), function(old: unknown): any
				local record: Record = if typeof(old) == "table" then old :: any else {}
				if isLockFresh(record.lock) then
					lockedOut = true
					return nil -- leave it untouched
				end
				lockedOut = false
				loaded = record.data
				record.lock = { jobId = jobId(), time = os.time() }
				return record
			end)
		end)
		if ok and not lockedOut then
			return sanitize(loaded), nil
		end
		if player.Parent ~= Players then
			return nil, "left"
		end
		if not ok then
			errors += 1
			local message = tostring(err)
			Log.warn(LOG, `Load of {player.Name} failed ({errors}/{LOAD_ATTEMPTS}): {message}`)
			if errors >= LOAD_ATTEMPTS or (RunService:IsStudio() and isNoAccessError(message)) then
				return nil, "error"
			end
			task.wait(2 ^ errors)
		else
			if os.clock() > deadline then
				return nil, "locked"
			end
			Log.info(LOG, `{player.Name}'s save is open on another server, waiting`)
			task.wait(4)
		end
	end
end

-- Writes a save. release=true also lets go of the lock (player left).
local function writeRecord(player: Player, session: Session, release: boolean): boolean
	local dataStore = getStore()
	if not dataStore or not session.persistent then
		return false
	end
	for attempt = 1, SAVE_ATTEMPTS do
		local stolen = false
		local ok, err = pcall(function()
			dataStore:UpdateAsync(keyFor(player), function(old: unknown): any
				local record: Record = if typeof(old) == "table" then old :: any else {}
				if isLockFresh(record.lock) then
					-- Another server took the save over (ours went stale).
					-- Never overwrite its newer progress.
					stolen = true
					return nil
				end
				stolen = false
				record.data = session.data
				record.lock = if release then nil else { jobId = jobId(), time = os.time() }
				return record
			end)
		end)
		if ok then
			if stolen then
				Log.warn(LOG, `{player.Name}'s save is owned by another server; not saving`)
				session.persistent = false
				return false
			end
			return true
		end
		Log.warn(LOG, `Save of {player.Name} failed ({attempt}/{SAVE_ATTEMPTS}): {err}`)
		if attempt < SAVE_ATTEMPTS then
			task.wait(2 ^ attempt)
		end
	end
	return false
end

-- Saves one player, one save at a time. Returns true once written.
local function save(player: Player, release: boolean): boolean
	local session = sessions[player]
	if not session then
		return false
	end
	while session.saving do
		task.wait(0.1)
	end
	if not session.persistent then
		return false
	end
	session.saving = true
	-- Cleared before the write, so changes made while writing count.
	session.dirty = false
	local ok = writeRecord(player, session, release)
	if not ok then
		session.dirty = true
	end
	session.lastSave = os.clock()
	session.saving = false
	return ok
end

-- Player lifecycle ---------------------------------------------------------------------

local function onPlayerAdded(player: Player)
	if sessions[player] or loading[player] then
		return
	end
	loading[player] = true
	player:SetAttribute(LOADED_ATTRIBUTE, false)

	local data, reason = loadRecord(player)
	local persistent = data ~= nil
	if not data then
		if reason == "left" then
			loading[player] = nil
			return
		end
		if RunService:IsStudio() and DataConfig.STUDIO_PLAY_WITHOUT_SAVING then
			Log.warn(
				LOG,
				"Playing WITHOUT saving. To test saving in Studio: Game Settings > Security > "
					.. "Enable Studio Access to API Services (the game must be published)."
			)
			data = newSave()
		else
			loading[player] = nil
			player:Kick(
				if reason == "locked"
					then "Your save is still open on another server. Please rejoin in a minute."
					else "We couldn't load your progress. Please rejoin."
			)
			return
		end
	end
	local loadedData = data :: SaveData
	loadedData.stats.joins += 1
	fillSections(loadedData)

	loading[player] = nil
	local session: Session = {
		data = loadedData,
		persistent = persistent,
		dirty = persistent,
		saving = false,
		lastSave = os.clock(),
	}
	sessions[player] = session

	if player.Parent ~= Players then
		-- Left while loading: let go of the lock straight away.
		save(player, true)
		sessions[player] = nil
		return
	end

	player:SetAttribute(SAVING_ATTRIBUTE, persistent)
	Log.info(LOG, `Loaded {player.Name} (join #{loadedData.stats.joins}, saving: {persistent})`)
	for _, callback in loadedCallbacks do
		task.spawn(callback, player, loadedData)
	end
	player:SetAttribute(LOADED_ATTRIBUTE, true)
end

local function onPlayerRemoving(player: Player)
	-- Wait out a load still in progress; it releases the lock itself.
	if loading[player] then
		return
	end
	if not sessions[player] then
		return
	end
	save(player, true)
	sessions[player] = nil
end

-- Public API -------------------------------------------------------------------------

function PlayerData.get(player: Player): SaveData?
	local session = sessions[player]
	return if session then session.data else nil
end

function PlayerData.waitFor(player: Player, timeout: number?): SaveData?
	local limit = os.clock() + (timeout or 30)
	while not sessions[player] and player.Parent == Players and os.clock() < limit do
		task.wait(0.1)
	end
	return PlayerData.get(player)
end

function PlayerData.onLoaded(callback: (Player, SaveData) -> ())
	table.insert(loadedCallbacks, callback)
	for player, session in sessions do
		task.spawn(callback, player, session.data)
	end
end

function PlayerData.markDirty(player: Player)
	local session = sessions[player]
	if session then
		session.dirty = true
	end
end

function PlayerData.saveNow(player: Player): boolean
	return save(player, false)
end

function PlayerData.isSaving(player: Player): boolean
	local session = sessions[player]
	return session ~= nil and session.persistent
end

-- Gives a system its own saved table, under data.sections[name]. Call once
-- when your module loads; default() makes a fresh table for new players.
-- Keep it JSON-safe: strings, numbers, booleans, and tables of those with
-- string keys or plain lists. No Instances, Vector3s or Color3s.
function PlayerData.defineSection(name: string, default: () -> any)
	sectionDefaults[name] = default
	for _, session in sessions do
		if session.data.sections[name] == nil then
			session.data.sections[name] = default()
		end
	end
end

function PlayerData.getSection(player: Player, name: string): any
	local session = sessions[player]
	if not session then
		return nil
	end
	local sections = session.data.sections
	if sections[name] == nil then
		local default = sectionDefaults[name]
		sections[name] = if default then default() else {}
	end
	return sections[name]
end

-- Called once by Systems/DataSystem. -------------------------------------------------

function PlayerData.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	game:BindToClose(function()
		shuttingDown = true
		local pending = 0
		for player in sessions do
			pending += 1
			task.spawn(function()
				save(player, true)
				pending -= 1
			end)
		end
		local limit = os.clock() + 25
		while pending > 0 and os.clock() < limit do
			task.wait(0.1)
		end
	end)

	-- Autosave, spread out so every player isn't saved in the same second.
	while not shuttingDown do
		task.wait(5)
		local now = os.clock()
		for player, session in sessions do
			if
				not shuttingDown
				and session.dirty
				and not session.saving
				and now - session.lastSave >= DataConfig.AUTOSAVE_SECONDS
			then
				task.spawn(save, player, false)
				-- Also refreshes the lock, so it never goes stale while playing.
			end
		end
		-- Refresh locks of players with nothing new, well before they expire.
		for player, session in sessions do
			if
				not shuttingDown
				and not session.saving
				and session.persistent
				and now - session.lastSave >= DataConfig.LOCK_EXPIRE_SECONDS / 3
			then
				task.spawn(save, player, false)
			end
		end
	end
end

return PlayerData
