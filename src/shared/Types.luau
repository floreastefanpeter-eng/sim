--!strict
-- Shared type definitions. Types that cross the client/server boundary
-- (remote payloads, profile schema) live here so both sides agree.

export type Rank = "Cadet" | "Astronaut" | "Commander"

export type PlayerProfile = {
	version: number,
	rank: Rank,
	credits: number,
	trainingXp: number,
}

return nil
