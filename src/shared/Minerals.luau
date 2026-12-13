--!strict
-- The samples astronauts collect outside: minerals mined from deposits and
-- meteorite fragments left by meteor showers. Hand them in at the sample
-- analyser in the rover bay for XP and credits.

export type MineralId = "violetite" | "lumen" | "starcore" | "meteorite"

export type Mineral = {
	id: MineralId,
	name: string,
	-- Where it is found, shown on the HUD.
	found: string,
	color: Color3,
	xp: number,
	credits: number,
}

local Minerals = {}

Minerals.LIST = table.freeze({
	table.freeze({
		id = "violetite" :: MineralId,
		name = "Violetite",
		found = "the open plain",
		color = Color3.fromRGB(176, 120, 255),
		xp = 6,
		credits = 4,
	}),
	table.freeze({
		id = "lumen" :: MineralId,
		name = "Lumen crystal",
		found = "cave tunnels",
		color = Color3.fromRGB(90, 230, 255),
		xp = 14,
		credits = 10,
	}),
	table.freeze({
		id = "starcore" :: MineralId,
		name = "Starcore",
		found = "deep cave chambers",
		color = Color3.fromRGB(255, 200, 80),
		xp = 32,
		credits = 25,
	}),
	table.freeze({
		id = "meteorite" :: MineralId,
		name = "Meteorite fragment",
		found = "meteor impact sites",
		color = Color3.fromRGB(255, 120, 70),
		xp = 20,
		credits = 15,
	}),
}) :: { Mineral }

local byId: { [string]: Mineral } = {}
for _, mineral in Minerals.LIST do
	byId[mineral.id] = mineral
end

function Minerals.get(id: string): Mineral?
	return byId[id]
end

return Minerals
