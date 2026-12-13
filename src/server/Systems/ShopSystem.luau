--!strict
-- The cosmetic shop: buying with credits or Robux, wearing uniforms and
-- helmets, and playing emotes. Cosmetic only: nothing bought here changes
-- how the game plays.
--
-- * ShopRequest (RemoteFunction) takes (action, itemId):
--     "buy"   pay credits for an item
--     "equip" wear an owned uniform or helmet
--     "emote" play an owned emote
--   and returns (ok, message). The server checks every price and ownership
--   itself from Shared/Cosmetics.luau; the client only says what it wants.
-- * Robux: the client opens Roblox's purchase prompt for the item's
--   developer product. Roblox then calls ProcessReceipt here, which grants
--   the item and only reports PurchaseGranted once the grant is saved.
-- * What a player owns and wears is published in the player attribute
--   CosmeticState (JSON) for the shop UI.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Cosmetics = require(Shared:WaitForChild("Cosmetics"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log")) :: any

local CosmeticsFolder = script.Parent.Parent:WaitForChild("Cosmetics")
local DataBridge = require(CosmeticsFolder:WaitForChild("DataBridge"))
local Outfit = require(CosmeticsFolder:WaitForChild("Outfit"))

type Item = Cosmetics.Item

-- Purchase ids remembered per player to spot a receipt sent twice.
local MAX_RECEIPTS = 100

local ShopSystem = {}

local lastRequest: { [Player]: number } = {}
local emoteTracks: { [Player]: AnimationTrack } = {}

local function dress(player: Player)
	local character = player.Character
	if not character or DataBridge.cosmetics(player) == nil then
		return
	end
	local uniform = Cosmetics.get(DataBridge.equipped(player, "Uniform"))
	local helmet = Cosmetics.get(DataBridge.equipped(player, "Helmet"))
	Outfit.apply(character, uniform, helmet)
end

local function stopEmote(player: Player)
	local track = emoteTracks[player]
	if track then
		emoteTracks[player] = nil
		track:Stop(0.2)
		track:Destroy()
	end
end

local function playEmote(player: Player, item: Item): (boolean, string)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or not item.animation then
		return false, "You can't do that right now"
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return false, "You can't do that right now"
	end
	stopEmote(player)
	local animation = Instance.new("Animation")
	animation.AnimationId = item.animation
	local ok, track = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	animation:Destroy()
	if not ok or not track then
		return false, "That emote didn't load"
	end
	track.Priority = Enum.AnimationPriority.Action
	track:Play(0.2)
	emoteTracks[player] = track
	-- Walking stops the emote, like Roblox's own emotes.
	local moved: RBXScriptConnection? = nil
	moved = humanoid.Running:Connect(function(speed)
		if speed > 1 and emoteTracks[player] == track then
			stopEmote(player)
		end
		if emoteTracks[player] ~= track and moved then
			moved:Disconnect()
		end
	end)
	return true, item.name
end

local function buy(player: Player, item: Item): (boolean, string)
	local section = DataBridge.cosmetics(player)
	if not section then
		return false, "Your data is still loading"
	end
	if DataBridge.owns(player, item.id) then
		return false, "You already have it"
	end
	if item.price <= 0 then
		return false, "This one is only sold for Robux"
	end
	if not DataBridge.trySpend(player, item.price, `shop:{item.id}`) then
		return false, "Not enough credits"
	end
	section.owned[item.id] = true
	DataBridge.markDirty(player)
	DataBridge.publish(player)
	Log.info("ShopSystem", `{player.Name} bought {item.id} for {item.price} credits`)
	return true, `Bought {item.name}`
end

local function equip(player: Player, item: Item): (boolean, string)
	local section = DataBridge.cosmetics(player)
	if not section then
		return false, "Your data is still loading"
	end
	if item.category ~= "Uniform" and item.category ~= "Helmet" then
		return false, "That can't be worn"
	end
	if not DataBridge.owns(player, item.id) then
		return false, "You don't have it yet"
	end
	section.equipped[item.category] = item.id
	DataBridge.markDirty(player)
	DataBridge.publish(player)
	dress(player)
	return true, `Wearing {item.name}`
end

local function onRequest(player: Player, action: unknown, itemId: unknown): (boolean, string)
	local now = os.clock()
	if now - (lastRequest[player] or 0) < Config.Shop.REQUEST_COOLDOWN then
		return false, "Slow down"
	end
	lastRequest[player] = now
	if typeof(action) ~= "string" or typeof(itemId) ~= "string" or #itemId > 64 then
		return false, "Bad request"
	end
	local item = Cosmetics.get(itemId)
	if not item then
		return false, "Unknown item"
	end
	if action == "buy" then
		return buy(player, item)
	elseif action == "equip" then
		return equip(player, item)
	elseif action == "emote" then
		if item.category ~= "Emote" then
			return false, "Not an emote"
		end
		if not DataBridge.owns(player, item.id) then
			return false, "You don't have it yet"
		end
		return playEmote(player, item)
	end
	return false, "Bad request"
end

-- Robux --------------------------------------------------------------------------

local function processReceipt(receipt: any): Enum.ProductPurchaseDecision
	local item = Cosmetics.forProduct(receipt.ProductId)
	if not item then
		Log.warn("ShopSystem", `receipt for unknown product {receipt.ProductId}`)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	-- The grant goes into the player's saved data, which is only open while
	-- they are in this server. If they left, Roblox sends the receipt again
	-- the next time they join a server.
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local section = player and DataBridge.cosmetics(player)
	if not player or not section then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local purchaseId = tostring(receipt.PurchaseId)
	if table.find(section.receipts, purchaseId) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	section.owned[item.id] = true
	table.insert(section.receipts, purchaseId)
	while #section.receipts > MAX_RECEIPTS do
		table.remove(section.receipts, 1)
	end
	DataBridge.markDirty(player)
	DataBridge.publish(player)
	if not DataBridge.saveNow(player) then
		-- Kept in the session; Roblox will ask again and the receipt id above
		-- stops a double grant.
		Log.warn("ShopSystem", `could not save Robux grant {purchaseId}; will retry`)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	Log.info("ShopSystem", `{player.Name} bought {item.id} with Robux ({purchaseId})`)
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

-- Characters ------------------------------------------------------------------------

local function watchCharacter(player: Player, character: Model)
	stopEmote(player)
	-- The uniform and helmet are rebuilt on every respawn and whenever the
	-- character creator saves; the EVA kit is the last piece added.
	character.ChildAdded:Connect(function(child)
		if child.Name == Config.Uniform.EVA_KIT_NAME then
			task.defer(dress, player)
		end
	end)
	if character:FindFirstChild(Config.Uniform.EVA_KIT_NAME) then
		task.defer(dress, player)
	end
end

local function getRemotesFolder(): Folder
	local existing = ReplicatedStorage:FindFirstChild(Cosmetics.REMOTES_FOLDER)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = Cosmetics.REMOTES_FOLDER
	folder.Parent = ReplicatedStorage
	return folder
end

function ShopSystem.init()
	local remote = Instance.new("RemoteFunction")
	remote.Name = Cosmetics.SHOP_REMOTE
	remote.OnServerInvoke = function(player: Player, action: unknown, itemId: unknown)
		return onRequest(player, action, itemId)
	end
	remote.Parent = getRemotesFolder()
	MarketplaceService.ProcessReceipt = processReceipt
end

function ShopSystem.start()
	local function onPlayerAdded(player: Player)
		player.CharacterAdded:Connect(function(character)
			watchCharacter(player, character)
		end)
		if player.Character then
			watchCharacter(player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
		stopEmote(player)
	end)
	DataBridge.onLoaded(function(player)
		DataBridge.publish(player)
		dress(player)
	end)
end

return ShopSystem
