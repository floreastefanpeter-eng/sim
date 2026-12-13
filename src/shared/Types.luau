--!strict
-- Shared type definitions. Types that cross the client/server boundary
-- (remote payloads, the save file) live here so both sides agree.

-- One player's save file (src/server/Data/PlayerData.luau). Bump
-- SAVE_VERSION in PlayerData and add a migration step when the shape
-- changes in a way old saves can't just be filled in.
export type SaveData = {
	version: number,
	-- Chosen in the character creator. nil until the player has made one.
	firstName: string?,
	lastName: string?,
	looks: { skinTone: number, hairStyle: number, hairColor: number, face: number }?,
	-- Total XP ever earned; the rank comes from it (Shared/Ranks.luau).
	xp: number,
	credits: number,
	-- Today's daily tasks, so leaving and coming back keeps progress.
	tasks: { day: number, tasks: { { id: string, done: number } } }?,
	-- Daily login reward: streak length and the day number of the last claim.
	daily: { streak: number, lastClaimDay: number },
	stats: { tasksCompleted: number, joins: number, firstJoin: number },
	-- Saved data owned by other systems (shop, room, missions), each under
	-- its own name. See PlayerData.defineSection.
	sections: { [string]: any },
}

-- What the server sends with the RewardToast remote.
export type RewardToast = {
	xp: number,
	credits: number,
	reason: string,
	-- Set when the reward took the player to a new rank.
	newRank: string?,
}

return {}
