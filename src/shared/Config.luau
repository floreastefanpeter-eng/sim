--!strict
-- Tunable gameplay values. NOTE: replicated to clients, so nothing secret
-- goes here, and the server never trusts a value a client reports back.

return table.freeze({
	AUTOSAVE_INTERVAL = 60,
	STARTING_RANK = "Cadet",

	-- Life support. Oxygen is a number from 0 to MaxOxygen, owned by the
	-- server. Rates are per second.
	Oxygen = table.freeze({
		DEFAULT_MAX = 100,
		-- Outside a pressurised area. 2/s empties a full tank in 50 s.
		DRAIN_PER_SECOND = 2,
		-- Inside a pressurised area.
		REFILL_PER_SECOND = 25,
		-- At or below this fraction of MaxOxygen the HUD shows a warning.
		WARNING_FRACTION = 0.25,
		-- Health lost per second while the tank is empty.
		SUFFOCATION_DAMAGE_PER_SECOND = 15,
		-- How often the server updates oxygen (seconds). Lower is smoother
		-- but sends more network updates.
		TICK_SECONDS = 0.25,
		-- CollectionService tags. Tag an invisible part that covers a room
		-- with PRESSURISED_TAG to make that room safe. Tag a part with
		-- REFILL_STATION_TAG to give it a "Refill oxygen" prompt.
		PRESSURISED_TAG = "Pressurised",
		REFILL_STATION_TAG = "OxygenStation",
		-- How close (studs) a player must be to use a refill station.
		REFILL_STATION_RANGE = 12,
	}),

	-- Builds a small test station when you play in Studio on a place that
	-- has no Pressurised parts yet. Never runs in a live server.
	BUILD_TEST_AREA_IN_STUDIO = true,
})
