--!strict
-- Where the shop and the crew quarters keep their data, and how they spend
-- credits.
--
-- Uses the game's saved player data (Server/Data/PlayerData and
-- Server/Data/Progression) when those modules exist. Without them (an older
-- build of the game) it falls back to a session-only store and gives each
-- astronaut Config.Shop.STUB_STARTING_CREDITS to try the shop with, so the
-- shop still works in a play test; nothing is saved then.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Cosmetics = require(Shared:WaitForChild("Cosmetics"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log")) :: any
local RoomLayout = require(Shared:WaitForChild("RoomLayout"))

type Placement = RoomLayout.Placement

export type CosmeticSection = {
	owned: { [string]: boolean },
	equipped: { [string]: string },
	-- Robux purchase ids already granted, newest last, so a receipt Roblox
	-- sends twice is only granted once.
	receipts: { string },
}

export type QuartersSection = {
	theme: string,
	access: string,
	items: { Placement },
	nextId: number,
}

local COSMETICS = "cosmetics"
local QUARTERS = "quarters"
local CREDITS_ATTRIBUTE = "Credits"

local DataBridge = {}

local function newCosmetics(): CosmeticSection
	return { owned = {}, equipped = {}, receipts = {} }
end

local function newQuarters(): QuartersSection
	return { theme = "", access = Config.Quarters.DEFAULT_ACCESS, items = {}, nextId = 1 }
end

local dataFolder = script.Parent.Parent:FindFirstChild("Data")
local playerDataModule = dataFolder and dataFolder:FindFirstChild("PlayerData")
local progressionModule = dataFolder and dataFolder:FindFirstChild("Progression")

local PlayerData: any = nil
local Progression: any = nil
if playerDataModule and playerDataModule:IsA("ModuleScript") then
	local ok, result = pcall(require, playerDataModule)
	if ok then
		PlayerData = result
	else
		Log.warn("DataBridge", `PlayerData failed to load: {result}`)
	end
end
if progressionModule and progressionModule:IsA("ModuleScript") then
	local ok, result = pcall(require, progressionModule)
	if ok then
		Progression = result
	else
		Log.warn("DataBridge", `Progression failed to load: {result}`)
	end
end

-- Sections must be defined when the module is first required.
if PlayerData then
	PlayerData.defineSection(COSMETICS, newCosmetics)
	PlayerData.defineSection(QUARTERS, newQuarters)
end

DataBridge.SAVED = PlayerData ~= nil

-- Session-only fallback.
local sessionCosmetics: { [Player]: CosmeticSection } = {}
local sessionQuarters: { [Player]: QuartersSection } = {}
local loadedCallbacks: { (Player) -> () } = {}

-- Fills in anything an older save is missing, so the rest of the code can
-- trust the shape.
local function tidyCosmetics(section: any): CosmeticSection?
	if typeof(section) ~= "table" then
		return nil
	end
	if typeof(section.owned) ~= "table" then
		section.owned = {}
	end
	if typeof(section.equipped) ~= "table" then
		section.equipped = {}
	end
	if typeof(section.receipts) ~= "table" then
		section.receipts = {}
	end
	return section :: CosmeticSection
end

local function tidyQuarters(section: any): QuartersSection?
	if typeof(section) ~= "table" then
		return nil
	end
	if typeof(section.theme) ~= "string" then
		section.theme = ""
	end
	if typeof(section.access) ~= "string" then
		section.access = Config.Quarters.DEFAULT_ACCESS
	end
	if typeof(section.items) ~= "table" then
		section.items = {}
	end
	if typeof(section.nextId) ~= "number" then
		section.nextId = 1
	end
	return section :: QuartersSection
end

-- nil until the player's data has loaded.
function DataBridge.cosmetics(player: Player): CosmeticSection?
	if PlayerData then
		return tidyCosmetics(PlayerData.getSection(player, COSMETICS))
	end
	return sessionCosmetics[player]
end

function DataBridge.quarters(player: Player): QuartersSection?
	if PlayerData then
		return tidyQuarters(PlayerData.getSection(player, QUARTERS))
	end
	return sessionQuarters[player]
end

function DataBridge.markDirty(player: Player)
	if PlayerData then
		PlayerData.markDirty(player)
	end
end

-- Writes now and returns true once it is stored. Used before telling Roblox a
-- Robux purchase was granted.
function DataBridge.saveNow(player: Player): boolean
	if PlayerData then
		local ok, result = pcall(PlayerData.saveNow, player)
		return ok and result == true
	end
	-- Nothing to save to: the grant lives for this session only. Returning
	-- true here would lose a real purchase, so only allow it in Studio.
	return game:GetService("RunService"):IsStudio()
end

function DataBridge.getCredits(player: Player): number
	if Progression then
		return Progression.getCredits(player) or 0
	end
	local credits = player:GetAttribute(CREDITS_ATTRIBUTE)
	return if typeof(credits) == "number" then credits else 0
end

-- Takes the credits if the player has enough. Returns false otherwise.
function DataBridge.trySpend(player: Player, amount: number, reason: string): boolean
	if amount <= 0 then
		return true
	end
	if Progression then
		return Progression.trySpend(player, amount, reason) == true
	end
	local credits = DataBridge.getCredits(player)
	if credits < amount then
		return false
	end
	player:SetAttribute(CREDITS_ATTRIBUTE, credits - amount)
	return true
end

-- Calls fn(player) once the player's data is ready (also for players already
-- loaded).
function DataBridge.onLoaded(fn: (Player) -> ())
	if PlayerData then
		PlayerData.onLoaded(fn)
		for _, player in Players:GetPlayers() do
			if PlayerData.getSection(player, COSMETICS) ~= nil then
				task.spawn(fn, player)
			end
		end
		return
	end
	table.insert(loadedCallbacks, fn)
	for _, player in Players:GetPlayers() do
		if sessionCosmetics[player] then
			task.spawn(fn, player)
		end
	end
end

-- True if the player has the item: free items count for everyone.
function DataBridge.owns(player: Player, itemId: string): boolean
	local item = Cosmetics.get(itemId)
	if not item then
		return false
	end
	if Cosmetics.isFree(item) then
		return true
	end
	local section = DataBridge.cosmetics(player)
	return section ~= nil and section.owned[itemId] == true
end

-- The equipped item of a category, falling back to the default when the
-- saved one is gone from the catalogue or no longer owned.
function DataBridge.equipped(player: Player, category: string): string
	local section = DataBridge.cosmetics(player)
	local id = section and section.equipped[category]
	if id and DataBridge.owns(player, id) then
		return id
	end
	return (Cosmetics.DEFAULTS :: any)[category] or ""
end

-- Publishes what the player owns and wears for their own UI.
function DataBridge.publish(player: Player)
	local section = DataBridge.cosmetics(player)
	local quarters = DataBridge.quarters(player)
	if not section then
		return
	end
	local owned = {}
	for id, has in section.owned do
		if has and Cosmetics.get(id) then
			table.insert(owned, id)
		end
	end
	table.sort(owned)
	local equipped = {}
	for _, category in { "Uniform", "Helmet" } do
		equipped[category] = DataBridge.equipped(player, category)
	end
	local theme = if quarters and quarters.theme ~= ""
		then quarters.theme
		else Cosmetics.DEFAULTS.Theme
	equipped.Theme = if DataBridge.owns(player, theme) then theme else Cosmetics.DEFAULTS.Theme
	local state: Cosmetics.PublicState = {
		owned = owned,
		equipped = equipped,
		access = if quarters then quarters.access else Config.Quarters.DEFAULT_ACCESS,
	}
	player:SetAttribute(Cosmetics.STATE_ATTRIBUTE, HttpService:JSONEncode(state))
end

local function onPlayerAdded(player: Player)
	if sessionCosmetics[player] then
		return
	end
	sessionCosmetics[player] = newCosmetics()
	sessionQuarters[player] = newQuarters()
	local stub = Config.Shop.STUB_STARTING_CREDITS
	if stub > 0 and player:GetAttribute(CREDITS_ATTRIBUTE) == nil then
		player:SetAttribute(CREDITS_ATTRIBUTE, stub)
	end
	for _, fn in loadedCallbacks do
		task.spawn(fn, player)
	end
end

if not PlayerData then
	Log.info("DataBridge", "no saved player data in this build; shop data is session only")
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		sessionCosmetics[player] = nil
		sessionQuarters[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return DataBridge
