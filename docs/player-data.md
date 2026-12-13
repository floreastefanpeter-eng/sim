# Player data, XP and credits (for code)

Server-only. Everything a player keeps between visits lives in one save per
player, in the DataStore named by `Config.Data.STORE_NAME`.

## Modules

| Module | Path in Studio | Use it for |
| --- | --- | --- |
| `src/server/Data/PlayerData.luau` | `ServerScriptService.Server.Data.PlayerData` | Loading, saving, your system's own saved table |
| `src/server/Data/Progression.luau` | `ServerScriptService.Server.Data.Progression` | XP, ranks, credits |
| `src/shared/Ranks.luau` | `ReplicatedStorage.Shared.Ranks` | Rank list and XP maths (client and server) |

`Systems/DataSystem` and `Systems/ProgressionSystem` only start these.

## Giving rewards and taking payment

```lua
local Data = game:GetService("ServerScriptService").Server.Data
local Progression = require(Data.Progression)

-- Shows the player a "+50 XP +20 credits" toast, and a banner on rank-up.
Progression.award(player, { xp = 50, credits = 20, reason = "Repaired the antenna" })

-- Every purchase: true only if the player had enough, and then it is paid.
if Progression.trySpend(player, item.price, `Bought {item.id}`) then
	-- give the item
end
```

Never take a price or an amount from the client: look it up on the server.
`Progression.getCredits`, `getXp`, `getRankIndex` read the numbers, and
`Progression.onRankChanged(function(player, newIndex, oldIndex) end)` runs on
every rank change. The client sees `XP`, `Rank`, `RankIndex` and `Credits`
as player attributes.

## Saving your own system's data

```lua
local PlayerData = require(Data.PlayerData)

-- Once, when your module loads. The function makes a new player's table.
PlayerData.defineSection("room", function()
	return { furniture = {} }
end)

PlayerData.onLoaded(function(player, data)
	local room = PlayerData.getSection(player, "room")
	-- build the player's room from it
end)

-- After any change:
table.insert(PlayerData.getSection(player, "room").furniture, { id = "lamp", x = 2, z = 4 })
PlayerData.markDirty(player)
```

Rules for a section: only strings, numbers, booleans and tables of those,
with string keys or plain lists (no Instances, Vector3, Color3: store
numbers). Keep it small. `getSection` returns nil until the save is loaded;
`PlayerData.waitFor(player)` yields until then.

For a Robux purchase (`MarketplaceService.ProcessReceipt`), grant the item,
then return `PurchaseGranted` only if `PlayerData.saveNow(player)` returns
true; otherwise return `NotProcessedYet` so Roblox retries.

## How it stays safe

- **Session lock**: the save records which server has it open. Another
  server waits (up to `LOCK_WAIT_SECONDS`) for it to be let go, so switching
  servers quickly can't load old data over new. A lock not refreshed for
  `LOCK_EXPIRE_SECONDS` belongs to a crashed server and is taken over.
- **UpdateAsync only**, with retries and growing waits.
- **Saves** every `AUTOSAVE_SECONDS` when something changed, on leave, and
  on server shutdown (`BindToClose`).
- **A failed load is never saved over.** Live, the player is asked to
  rejoin. In Studio without API access they play without saving.
- **Schema**: the save's shape is `Types.SaveData`. Every load runs it
  through `sanitize` in PlayerData, which fills in missing fields; when the
  shape changes in a way that can't just be filled in, bump `SAVE_VERSION`
  and upgrade old saves there.
