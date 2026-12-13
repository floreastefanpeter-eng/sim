--!strict
-- The crew ranks, from Cadet to Commander, and the XP each one needs. Pure
-- rules with no Roblox services, so the server (which owns XP) and the
-- client HUD (which only shows it) agree.
--
-- To change how fast players climb, change the xp numbers. They must go up
-- from one rank to the next, and the first must be 0.
--
-- Each rank also says how it looks on the uniform: the colour of the
-- shoulder boards and how many stripes are on them (see
-- src/server/Appearance/Uniform.luau, Uniform.setRank).

export type Rank = {
	-- Shown on the HUD and in messages.
	name: string,
	-- Short form shown before the name above the head, e.g. "CDT Ana Pop".
	short: string,
	-- Total XP needed to reach this rank.
	xp: number,
	-- Shoulder boards: stripe colour and number of stripes (0 to 3).
	stripeColor: Color3,
	stripes: number,
	-- A gold edge around the boards for the top rank.
	goldEdge: boolean,
}

local SILVER = Color3.fromRGB(205, 212, 224)
local GOLD = Color3.fromRGB(255, 196, 60)

local LIST: { Rank } = {
	{ name = "Cadet", short = "CDT", xp = 0, stripeColor = SILVER, stripes = 0, goldEdge = false },
	{
		name = "Specialist",
		short = "SPC",
		xp = 150,
		stripeColor = SILVER,
		stripes = 1,
		goldEdge = false,
	},
	{
		name = "Astronaut",
		short = "AST",
		xp = 450,
		stripeColor = SILVER,
		stripes = 2,
		goldEdge = false,
	},
	{
		name = "Senior Astronaut",
		short = "SNR",
		xp = 1000,
		stripeColor = SILVER,
		stripes = 3,
		goldEdge = false,
	},
	{
		name = "Lieutenant",
		short = "LT",
		xp = 2000,
		stripeColor = GOLD,
		stripes = 1,
		goldEdge = false,
	},
	{
		name = "Lieutenant Commander",
		short = "LCDR",
		xp = 3500,
		stripeColor = GOLD,
		stripes = 2,
		goldEdge = false,
	},
	{
		name = "Commander",
		short = "CDR",
		xp = 6000,
		stripeColor = GOLD,
		stripes = 3,
		goldEdge = true,
	},
}

local Ranks = {}

Ranks.LIST = LIST
Ranks.COUNT = #LIST

-- Player attributes the server publishes (the client reads them).
Ranks.XP_ATTRIBUTE = "XP"
Ranks.RANK_ATTRIBUTE = "Rank"
Ranks.RANK_INDEX_ATTRIBUTE = "RankIndex"
Ranks.CREDITS_ATTRIBUTE = "Credits"

-- The rank number (1 = Cadet) for a total XP.
function Ranks.indexForXp(xp: number): number
	local index = 1
	for i, rank in LIST do
		if xp >= rank.xp then
			index = i
		end
	end
	return index
end

function Ranks.get(index: number): Rank
	return LIST[math.clamp(index, 1, #LIST)]
end

-- How far through the current rank a player is: XP gained since reaching
-- it, XP needed for the next one (0 at the top rank), and a 0-1 fraction.
function Ranks.progress(xp: number): (number, number, number)
	local index = Ranks.indexForXp(xp)
	local here = LIST[index]
	local nextRank = LIST[index + 1]
	if not nextRank then
		return xp - here.xp, 0, 1
	end
	local span = nextRank.xp - here.xp
	local into = xp - here.xp
	return into, span, math.clamp(into / span, 0, 1)
end

return table.freeze(Ranks)
