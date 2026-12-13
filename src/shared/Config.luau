--!strict
-- Tunable gameplay values. NOTE: replicated to clients, so nothing secret
-- goes here, and the server never trusts a value a client reports back.

return table.freeze({
	AUTOSAVE_INTERVAL = 60,
	STARTING_RANK = "Cadet",
})
