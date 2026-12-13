--!strict
-- Crew quarters: every astronaut has a room to decorate and show friends.
--
-- * Rooms are built high above the base (Config.Quarters.ORIGIN) the first
--   time someone goes in, and removed when their owner leaves the server.
-- * The quarters lift in the base opens the quarters panel on the client:
--   go home, or visit someone in the server whose door is open to you.
-- * Owners choose who may visit: "Everyone", "Friends" or "Private". The
--   server checks this on every visit, and sends visitors back to the base
--   if the owner closes the door on them.
-- * Decorating: the owner, standing in their own room, places, moves and
--   removes furniture they own. The server checks every placement with
--   Shared/RoomLayout.luau and saves the layout in the player's data.
--
-- QuartersRequest (RemoteFunction) takes (action, ...) and returns
-- (ok, message):
--   "home"                      go to your own room
--   "visit", userId             go to someone's room
--   "leave"                     back to the base
--   "access", mode              who may visit
--   "theme", themeId            repaint your room (an owned theme)
--   "place", itemId, x, z, r    add furniture
--   "move", placementId, x, z, r
--   "remove", placementId

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Cosmetics = require(Shared:WaitForChild("Cosmetics"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log")) :: any
local RoomLayout = require(Shared:WaitForChild("RoomLayout"))

local CosmeticsFolder = script.Parent.Parent:WaitForChild("Cosmetics")
local DataBridge = require(CosmeticsFolder:WaitForChild("DataBridge"))
local Furniture = require(CosmeticsFolder:WaitForChild("Furniture"))
local Kiosks = require(CosmeticsFolder:WaitForChild("Kiosks"))
local Room = require(CosmeticsFolder:WaitForChild("Room"))

type Placement = RoomLayout.Placement
type Item = Cosmetics.Item

local QConfig = Config.Quarters
local ACCESS_MODES = { Everyone = true, Friends = true, Private = true }
local FOLDER_NAME = "CrewQuarters"
local PLACEMENT_ATTRIBUTE = "PlacementId"
local ITEM_ATTRIBUTE = "ItemId"
local OWNER_ATTRIBUTE = "OwnerUserId"
local MAX_SLOTS = 200

local QuartersSystem = {}

local folder: Folder
local rooms: { [number]: Model } = {}
local slots: { [number]: number } = {}
local slotTaken: { [number]: boolean } = {}
local location: { [Player]: number } = {}
local lastRequest: { [Player]: number } = {}
local friendCache: { [string]: boolean } = {}

-- Helpers ------------------------------------------------------------------------

local function themeFor(owner: Player): Item
	local quarters = DataBridge.quarters(owner)
	local id = if quarters and quarters.theme ~= ""
		then quarters.theme
		else Cosmetics.DEFAULTS.Theme
	local theme = Cosmetics.get(id)
	if not theme or theme.category ~= "Theme" or not DataBridge.owns(owner, id) then
		theme = Cosmetics.get(Cosmetics.DEFAULTS.Theme)
	end
	return theme :: Item
end

local function ownerName(owner: Player): string
	return owner.DisplayName
end

local function roomOrigin(slot: number): CFrame
	return CFrame.new(QConfig.ORIGIN + Vector3.new(slot * QConfig.SPACING, 0, 0))
end

local function buildPlacement(room: Model, placement: Placement)
	local anchor = room.PrimaryPart
	local items = room:FindFirstChild("Items")
	if not anchor or not items then
		return
	end
	local cf = RoomLayout.toWorld(anchor.CFrame, placement.x, placement.z, placement.r)
	local model = Furniture.build(placement.item, items, cf)
	if model then
		model:SetAttribute(PLACEMENT_ATTRIBUTE, placement.id)
		model:SetAttribute(ITEM_ATTRIBUTE, placement.item)
		-- So the client's placement preview knows what is where.
		model:SetAttribute("PlacementX", placement.x)
		model:SetAttribute("PlacementZ", placement.z)
		model:SetAttribute("PlacementR", placement.r)
	end
end

local function findPlacementModel(room: Model, placementId: string): Model?
	local items = room:FindFirstChild("Items")
	if not items then
		return nil
	end
	for _, child in items:GetChildren() do
		if child:IsA("Model") and child:GetAttribute(PLACEMENT_ATTRIBUTE) == placementId then
			return child
		end
	end
	return nil
end

-- Drops anything in a saved layout that no longer fits or is no longer
-- owned (e.g. the catalogue changed), so a bad save can't break the room.
local function cleanLayout(owner: Player, items: { Placement }): { Placement }
	local kept: { Placement } = {}
	local copies: { [string]: number } = {}
	for _, p in items do
		if
			typeof(p) == "table"
			and typeof(p.id) == "string"
			and typeof(p.item) == "string"
			and typeof(p.x) == "number"
			and typeof(p.z) == "number"
			and typeof(p.r) == "number"
			and #kept < QConfig.MAX_ITEMS
			and Furniture.has(p.item)
			and DataBridge.owns(owner, p.item)
			and (copies[p.item] or 0) < QConfig.MAX_COPIES
			and RoomLayout.check(kept, p.item, p.x, p.z, p.r) == nil
		then
			copies[p.item] = (copies[p.item] or 0) + 1
			table.insert(kept, { id = p.id, item = p.item, x = p.x, z = p.z, r = p.r })
		end
	end
	return kept
end

local function freeSlot(): number?
	for i = 0, MAX_SLOTS - 1 do
		if not slotTaken[i] then
			return i
		end
	end
	return nil
end

local function ensureRoom(owner: Player): Model?
	local existing = rooms[owner.UserId]
	if existing and existing.Parent then
		return existing
	end
	local quarters = DataBridge.quarters(owner)
	if not quarters then
		return nil
	end
	local slotIndex = slots[owner.UserId] or freeSlot()
	if not slotIndex then
		return nil
	end
	slotTaken[slotIndex] = true
	slots[owner.UserId] = slotIndex
	local room = Room.build(
		folder,
		`Quarters_{owner.UserId}`,
		roomOrigin(slotIndex),
		themeFor(owner),
		ownerName(owner)
	)
	room:SetAttribute(OWNER_ATTRIBUTE, owner.UserId)
	quarters.items = cleanLayout(owner, quarters.items)
	for _, placement in quarters.items do
		buildPlacement(room, placement)
	end
	rooms[owner.UserId] = room
	return room
end

local function isFriend(a: Player, b: Player): boolean
	local key = if a.UserId < b.UserId then `{a.UserId}:{b.UserId}` else `{b.UserId}:{a.UserId}`
	local cached = friendCache[key]
	if cached ~= nil then
		return cached
	end
	local ok, result = pcall(function()
		return a:IsFriendsWithAsync(b.UserId)
	end)
	local friends = ok and result == true
	if ok then
		friendCache[key] = friends
	end
	return friends
end

local function mayVisit(visitor: Player, owner: Player): boolean
	if visitor == owner then
		return true
	end
	local quarters = DataBridge.quarters(owner)
	local access = if quarters then quarters.access else "Private"
	if access == "Everyone" then
		return true
	elseif access == "Friends" then
		return isFriend(visitor, owner)
	end
	return false
end

local function setLocation(player: Player, ownerId: number)
	if ownerId == 0 then
		location[player] = nil
	else
		location[player] = ownerId
	end
	player:SetAttribute(Cosmetics.LOCATION_ATTRIBUTE, ownerId)
end

local function teleport(player: Player, cf: CFrame): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return false
	end
	-- With streaming on, the far-away room may not be on the player's
	-- device yet; ask for it first so they don't fall through.
	pcall(function()
		player:RequestStreamAroundAsync(cf.Position, 5)
	end)
	if player.Character ~= character then
		return false
	end
	if humanoid.SeatPart then
		humanoid.Sit = false
	end
	character:PivotTo(cf)
	return true
end

local function sendToBase(player: Player)
	if location[player] then
		teleport(player, Kiosks.liftExit())
	end
	setLocation(player, 0)
end

local function goTo(visitor: Player, owner: Player): (boolean, string)
	if not mayVisit(visitor, owner) then
		return false, `{owner.DisplayName}'s door is closed`
	end
	local room = ensureRoom(owner)
	local entry = room and Room.entry(room)
	if not entry then
		return false, "That room isn't ready yet"
	end
	if not teleport(visitor, entry) then
		return false, "You can't travel right now"
	end
	setLocation(visitor, owner.UserId)
	return true, if visitor == owner then "Welcome home" else `Visiting {owner.DisplayName}`
end

-- Sends visitors who may no longer be there back to the base.
local function checkVisitors(owner: Player)
	for player, ownerId in location do
		if ownerId == owner.UserId and player ~= owner and not mayVisit(player, owner) then
			sendToBase(player)
		end
	end
end

local function removeRoom(ownerId: number)
	for player, id in location do
		if id == ownerId then
			sendToBase(player)
		end
	end
	local room = rooms[ownerId]
	if room then
		room:Destroy()
	end
	rooms[ownerId] = nil
	local slot = slots[ownerId]
	if slot then
		slotTaken[slot] = nil
	end
	slots[ownerId] = nil
end

-- Decorating ------------------------------------------------------------------------

local function decorating(owner: Player): (Model?, string?)
	if location[owner] ~= owner.UserId then
		return nil, "Go to your quarters to decorate"
	end
	local room = rooms[owner.UserId]
	if not room or not DataBridge.quarters(owner) then
		return nil, "Your room isn't ready yet"
	end
	return room, nil
end

local function readPosition(x: unknown, z: unknown, r: unknown): (number?, number?, number?)
	if typeof(x) ~= "number" or typeof(z) ~= "number" or typeof(r) ~= "number" then
		return nil, nil, nil
	end
	return x, z, r
end

local function place(
	owner: Player,
	itemId: unknown,
	x: unknown,
	z: unknown,
	r: unknown
): (boolean, string)
	local room, why = decorating(owner)
	local quarters = DataBridge.quarters(owner)
	if not room or not quarters then
		return false, why or "Not ready"
	end
	local px, pz, pr = readPosition(x, z, r)
	if typeof(itemId) ~= "string" or not px or not pz or not pr then
		return false, "Bad request"
	end
	if not Furniture.has(itemId) or not DataBridge.owns(owner, itemId) then
		return false, "You don't have that yet"
	end
	if #quarters.items >= QConfig.MAX_ITEMS then
		return false, "Your room is full"
	end
	local copies = 0
	for _, p in quarters.items do
		if p.item == itemId then
			copies += 1
		end
	end
	if copies >= QConfig.MAX_COPIES then
		return false, `You can place up to {QConfig.MAX_COPIES} of these`
	end
	local problem = RoomLayout.check(quarters.items, itemId, px, pz, pr)
	if problem then
		return false, problem
	end
	local placement: Placement =
		{ id = tostring(quarters.nextId), item = itemId, x = px, z = pz, r = pr }
	quarters.nextId += 1
	table.insert(quarters.items, placement)
	buildPlacement(room, placement)
	DataBridge.markDirty(owner)
	return true, "Placed"
end

local function indexOf(items: { Placement }, placementId: unknown): number?
	if typeof(placementId) ~= "string" then
		return nil
	end
	for i, p in items do
		if p.id == placementId then
			return i
		end
	end
	return nil
end

local function move(
	owner: Player,
	placementId: unknown,
	x: unknown,
	z: unknown,
	r: unknown
): (boolean, string)
	local room, why = decorating(owner)
	local quarters = DataBridge.quarters(owner)
	if not room or not quarters then
		return false, why or "Not ready"
	end
	local index = indexOf(quarters.items, placementId)
	local px, pz, pr = readPosition(x, z, r)
	if not index or not px or not pz or not pr then
		return false, "Bad request"
	end
	local placement = quarters.items[index]
	local problem = RoomLayout.check(quarters.items, placement.item, px, pz, pr, placement.id)
	if problem then
		return false, problem
	end
	placement.x, placement.z, placement.r = px, pz, pr
	local model = findPlacementModel(room, placement.id)
	if model then
		model:Destroy()
	end
	buildPlacement(room, placement)
	DataBridge.markDirty(owner)
	return true, "Moved"
end

local function remove(owner: Player, placementId: unknown): (boolean, string)
	local room, why = decorating(owner)
	local quarters = DataBridge.quarters(owner)
	if not room or not quarters then
		return false, why or "Not ready"
	end
	local index = indexOf(quarters.items, placementId)
	if not index then
		return false, "Bad request"
	end
	local placement = table.remove(quarters.items, index) :: Placement
	local model = findPlacementModel(room, placement.id)
	if model then
		model:Destroy()
	end
	DataBridge.markDirty(owner)
	return true, "Put away"
end

-- Requests ----------------------------------------------------------------------------

local function onRequest(
	player: Player,
	action: unknown,
	a: unknown,
	b: unknown,
	c: unknown,
	d: unknown
): (boolean, string)
	local now = os.clock()
	if now - (lastRequest[player] or 0) < Config.Shop.REQUEST_COOLDOWN then
		return false, "Slow down"
	end
	lastRequest[player] = now
	if typeof(action) ~= "string" then
		return false, "Bad request"
	end
	local quarters = DataBridge.quarters(player)
	if not quarters then
		return false, "Your data is still loading"
	end

	if action == "home" then
		return goTo(player, player)
	elseif action == "visit" then
		if typeof(a) ~= "number" then
			return false, "Bad request"
		end
		local owner = Players:GetPlayerByUserId(a)
		if not owner then
			return false, "They left the server"
		end
		if DataBridge.quarters(owner) == nil then
			return false, "That room isn't ready yet"
		end
		return goTo(player, owner)
	elseif action == "leave" then
		if not location[player] then
			return false, "You're already in the base"
		end
		sendToBase(player)
		return true, "Back at the base"
	elseif action == "access" then
		if typeof(a) ~= "string" or not ACCESS_MODES[a] then
			return false, "Bad request"
		end
		quarters.access = a
		DataBridge.markDirty(player)
		DataBridge.publish(player)
		checkVisitors(player)
		return true, `Visitors: {a}`
	elseif action == "theme" then
		if typeof(a) ~= "string" then
			return false, "Bad request"
		end
		local theme = Cosmetics.get(a)
		if not theme or theme.category ~= "Theme" then
			return false, "Unknown theme"
		end
		if not DataBridge.owns(player, a) then
			return false, "You don't have that theme yet"
		end
		quarters.theme = a
		DataBridge.markDirty(player)
		DataBridge.publish(player)
		local room = rooms[player.UserId]
		if room then
			Room.retheme(room, theme, ownerName(player))
		end
		return true, `Room theme: {theme.name}`
	elseif action == "place" then
		return place(player, a, b, c, d)
	elseif action == "move" then
		return move(player, a, b, c, d)
	elseif action == "remove" then
		return remove(player, a)
	end
	return false, "Bad request"
end

local function getRemotesFolder(): Folder
	local existing = ReplicatedStorage:FindFirstChild(Cosmetics.REMOTES_FOLDER)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = Cosmetics.REMOTES_FOLDER
	f.Parent = ReplicatedStorage
	return f
end

function QuartersSystem.init()
	folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = workspace

	local remote = Instance.new("RemoteFunction")
	remote.Name = Cosmetics.QUARTERS_REMOTE
	remote.OnServerInvoke = function(
		player: Player,
		action: unknown,
		a: unknown,
		b: unknown,
		c: unknown,
		d: unknown
	)
		return onRequest(player, action, a, b, c, d)
	end
	remote.Parent = getRemotesFolder()
end

function QuartersSystem.start()
	Kiosks.buildShop()
	Kiosks.buildLift()

	-- The door inside every room leads back to the base.
	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		if prompt.Name == Room.EXIT_PROMPT_NAME and prompt:IsDescendantOf(folder) then
			sendToBase(player)
		end
	end)

	local function onPlayerAdded(player: Player)
		setLocation(player, 0)
		-- A new body always appears in the base.
		player.CharacterAdded:Connect(function()
			setLocation(player, 0)
		end)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		location[player] = nil
		lastRequest[player] = nil
		removeRoom(player.UserId)
	end)
	Log.info("QuartersSystem", "crew quarters ready")
end

return QuartersSystem
