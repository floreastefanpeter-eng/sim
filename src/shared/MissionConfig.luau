--!strict
-- Tunable values for the outdoor and crew gameplay: EVA repair jobs, the
-- rovers, caves and minerals, planet weather (dust storms and meteor
-- showers) and base emergencies (fire, air leak, power cut).
--
-- NOTE: replicated to clients, so nothing secret goes here, and the server
-- never trusts a value a client reports back. Times are in seconds and
-- distances in studs.

return table.freeze({
	-- Names shared by the server and the client. -----------------------------
	-- Everything lives under ReplicatedStorage.Remotes (events) and
	-- ReplicatedStorage.MissionState (attributes the HUD reads).
	REMOTES_FOLDER = "Remotes",
	STATE_FOLDER = "MissionState",
	ALERT_REMOTE = "MissionAlert",
	REWARD_REMOTE = "MissionReward",
	METEOR_REMOTE = "MeteorIncoming",
	-- MissionState attributes, each a JSON string.
	EMERGENCY_ATTRIBUTE = "Emergency",
	JOBS_ATTRIBUTE = "EvaJobs",
	WEATHER_ATTRIBUTE = "Weather",
	-- Player attribute: JSON list of the samples the player carries.
	SAMPLES_ATTRIBUTE = "CarriedSamples",
	-- Workspace attribute WorldSystem sets once the terrain is built.
	TERRAIN_READY_ATTRIBUTE = "PlanetTerrainReady",

	-- EVA repair jobs at the outdoor work sites. ------------------------------
	Eva = table.freeze({
		ENABLED = true,
		-- At most this many jobs at once (one per site at most).
		MAX_JOBS = 2,
		-- A new job appears every MIN..MAX seconds while there is room.
		SPAWN_MIN_SECONDS = 70,
		SPAWN_MAX_SECONDS = 140,
		-- The first job appears this soon after the server starts.
		FIRST_JOB_SECONDS = 25,
		-- Time the crew has to finish a job.
		TIME_LIMIT = 300,
		-- Broken parts per job, and how far from the site's centre they lie.
		FAULTS_PER_JOB = 3,
		FAULT_SPREAD = 16,
		-- Seconds to hold E on each broken part.
		REPAIR_HOLD = 3,
		-- While a site has a job, its oxygen station is offline, so the
		-- crew has to plan the walk out on the air in their tanks.
		DISABLE_SITE_OXYGEN = true,
		-- Rewards: for each part you fix, and a bonus for everyone who
		-- helped when the whole job is done in time.
		FIX_XP = 10,
		FIX_CREDITS = 5,
		COMPLETE_XP = 50,
		COMPLETE_CREDITS = 30,
	}),

	-- The rovers in the rover bay. --------------------------------------------
	Rover = table.freeze({
		ENABLED = true,
		COUNT = 2,
		-- Top speed (studs per second) and how quickly it gets there.
		MAX_SPEED = 42,
		REVERSE_SPEED = 16,
		ACCELERATION = 26,
		-- Wheel motor torque. Raise it if the rover struggles up hills.
		MOTOR_TORQUE = 40000,
		-- Torque that holds the wheels when nobody presses W or S.
		BRAKE_TORQUE = 9000,
		-- Front-wheel turn in degrees.
		STEER_DEGREES = 30,
		-- If the rover drives backwards when you press W in your game, set
		-- this to -1.
		DRIVE_DIRECTION = 1,
		-- The cabin has air, so you can drive far without a tank.
		PRESSURISED_CABIN = true,
		-- A rover left empty this far from the bay for this long is towed
		-- home automatically.
		ABANDONED_DISTANCE = 80,
		ABANDONED_SECONDS = 240,
		-- Seconds a rover may lie on its side before it is turned upright.
		FLIPPED_SECONDS = 3,
	}),

	-- Caves in the mountains and the minerals you can mine. -------------------
	Exploration = table.freeze({
		ENABLED = true,
		-- Directions (degrees, 0 = east, 90 = south) in which caves are dug
		-- into the mountain ring.
		CAVE_ANGLES = { 150, 285, 20 },
		CAVE_LENGTH = 90,
		TUNNEL_RADIUS = 9,
		CHAMBER_RADIUS = 20,
		-- Mineral deposits on the open plain.
		SURFACE_DEPOSITS = 14,
		-- Seconds to hold E to mine a deposit.
		MINE_HOLD = 2.5,
		-- A mined deposit grows back after this long.
		RESPAWN_SECONDS = 240,
		-- Most samples a player can carry at once.
		CARRY_LIMIT = 6,
		-- Samples are handed in at the analyser in the rover bay.
		ANALYSER_TAG = "SampleAnalyser",
		DEPOSIT_TAG = "MineralDeposit",
	}),

	-- Planet weather. ----------------------------------------------------------
	Weather = table.freeze({
		ENABLED = true,
		-- Seconds between weather events (picked at random in this range).
		MIN_GAP = 360,
		MAX_GAP = 600,
		-- Warning before an event starts.
		WARNING_SECONDS = 25,
		-- Dust storm: thick violet dust, poor visibility, suits use more air.
		STORM_SECONDS = 100,
		STORM_OXYGEN_DRAIN_MULTIPLIER = 1.8,
		-- Meteor shower: rocks fall near anyone outside.
		SHOWER_SECONDS = 70,
		METEOR_EVERY_MIN = 1.6,
		METEOR_EVERY_MAX = 3.2,
		-- Seconds between the red warning ring on the ground and the impact.
		METEOR_WARNING = 2.8,
		METEOR_FALL = 1.4,
		METEOR_RADIUS = 9,
		METEOR_DAMAGE = 40,
		-- How far from a player a meteor may land.
		METEOR_SPREAD = 45,
		-- Chance an impact leaves a meteorite fragment you can collect.
		FRAGMENT_CHANCE = 0.45,
		FRAGMENT_LIFETIME = 240,
	}),

	-- Base emergencies the crew solves together. -------------------------------
	Emergencies = table.freeze({
		ENABLED = true,
		MIN_GAP = 300,
		MAX_GAP = 540,
		FIRST_SECONDS = 150,
		-- Fire: flames spread until put out, and burn anyone standing in them.
		FIRE_START_SPOTS = 3,
		FIRE_MAX_SPOTS = 6,
		FIRE_SPREAD_SECONDS = 25,
		FIRE_DAMAGE_PER_SECOND = 8,
		FIRE_DAMAGE_RANGE = 4.5,
		FIRE_TIME_LIMIT = 150,
		EXTINGUISH_HOLD = 2,
		-- Air leak: a corridor loses its air until the cracks are patched.
		LEAK_SPOTS = 2,
		LEAK_TIME_LIMIT = 180,
		PATCH_HOLD = 3,
		-- Power cut: the lights go out until the breakers are reset.
		BREAKERS = 2,
		POWER_TIME_LIMIT = 180,
		BREAKER_HOLD = 3,
		-- Rewards: per fixed spot, and a bonus for everyone who helped.
		SPOT_XP = 10,
		SPOT_CREDITS = 5,
		SOLVED_XP = 40,
		SOLVED_CREDITS = 25,
		-- Optional alarm sound id from the Creator Store, such as
		-- "rbxassetid://1234567890". Empty uses a soft built-in beep.
		ALARM_SOUND = "",
	}),
})
