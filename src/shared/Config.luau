--!strict
-- Tunable gameplay values. NOTE: replicated to clients, so nothing secret
-- goes here, and the server never trusts a value a client reports back.

return table.freeze({
	-- PLACEHOLDER NAME: the game has no final name yet. Change these two
	-- lines and the title screen updates everywhere.
	GAME_NAME = "Astronaut Sim",
	GAME_TAGLINE = "Life on the purple planet",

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

	-- Daily tasks shown on the crew tablet. The task list itself is in
	-- Shared/DailyTasks.luau.
	Tasks = table.freeze({
		-- How many tasks each astronaut gets per day, picked from the catalogue.
		DAILY_COUNT = 6,
		-- Length of a "day" in seconds. Tasks reset when a new day starts
		-- (midnight UTC with the default). Set to e.g. 120 to test resets.
		DAY_LENGTH_SECONDS = 86400,
		-- Tag a part with STATION_TAG and give it a StationId attribute (one of
		-- the station ids in DailyTasks.luau) to make it a task console.
		STATION_TAG = "TaskStation",
		STATION_ID_ATTRIBUTE = "StationId",
		-- How close (studs) a player must be to work on a console.
		USE_RANGE = 10,
		-- Player attributes the server publishes and the tablet reads.
		STATE_ATTRIBUTE = "DailyTasks",
	}),

	-- First person only: players see through their astronaut's eyes and
	-- cannot zoom out. Set to false to allow the normal third-person camera.
	Camera = table.freeze({
		FIRST_PERSON_ONLY = true,
	}),

	-- The crew tablet every astronaut holds.
	Tablet = table.freeze({
		-- Where the tablet sits in the hand. If it looks wrong in your game,
		-- change these two numbers: tilt (degrees) and how far forward it sits.
		TILT_DEGREES = 55,
		FORWARD_OFFSET = 0.45,
		-- Key that opens and closes the big tablet view.
		TOGGLE_KEY = Enum.KeyCode.Q,
	}),

	-- The planet and the base. Built from code when the server starts (see
	-- src/server/World). Set BUILD_PLANET_BASE to false to build your own map
	-- in Studio instead; the base is also skipped if the place already has a
	-- model called "PlanetBase" in Workspace.
	World = table.freeze({
		BUILD_PLANET_BASE = true,
		-- Change the seed for a different landscape.
		SEED = 4242,
		-- The map is a square this many studs from the centre to each edge.
		MAP_HALF_SIZE = 640,
		-- The ground is flat within this distance of the base's centre.
		FLAT_RADIUS = 240,
		-- Roblox default is 196.2. Lower gravity sells "another planet".
		GRAVITY = 120,
		-- Where the outdoor work sites stand (X, Z).
		SITES = table.freeze({
			SolarField = Vector2.new(0, 175),
			CommsMast = Vector2.new(-150, -150),
			DrillSite = Vector2.new(160, 140),
		}),
		-- The sky: dark, full of stars, with one hard white sun. Roblox only
		-- draws stars at night, so the scene is set at night and the moon is
		-- given the sun's picture. Raise OUTDOOR_AMBIENT or EXPOSURE if the
		-- surface looks too dark on your screen.
		CLOCK_TIME = 0.3,
		SUN_SIZE = 16,
		STAR_COUNT = 5000,
		LIGHT_BRIGHTNESS = 3,
		EXPOSURE = 0.1,
		OUTDOOR_AMBIENT = Color3.fromRGB(116, 104, 144),
		-- Dark trails on the ground between the base and the sites.
		PATHS = table.freeze({
			{ Vector2.new(0, 84), Vector2.new(0, 145) },
			{ Vector2.new(0, 112), Vector2.new(150, 132) },
			{ Vector2.new(0, 112), Vector2.new(-150, 112) },
			{ Vector2.new(-150, 112), Vector2.new(-150, -138) },
		}),
	}),

	-- Sliding doors on every doorway of the base. Press E (or tap the
	-- prompt) to open one; it closes by itself once nobody is near it.
	Doors = table.freeze({
		TAG = "SlidingDoor",
		-- Seconds the slide takes.
		OPEN_SECONDS = 0.7,
		-- An open door closes after this many seconds with nobody near it.
		AUTO_CLOSE_SECONDS = 4,
		-- How close (studs) someone must be to keep a door open.
		HOLD_OPEN_RANGE = 9,
		-- Optional sounds: paste a sound id from the Creator Store, such as
		-- "rbxassetid://1234567890". Empty means silent.
		OPEN_SOUND = "",
		CLOSE_SOUND = "",
	}),

	-- The laser range in the equipment dome: a rack of training rifles that
	-- fire blue laser bolts, and pop-up targets. Lasers never hurt players.
	LaserRange = table.freeze({
		RIFLE_NAME = "LaserRifle",
		TARGET_TAG = "LaserTarget",
		RACK_TAG = "LaserRifleRack",
		AREA_TAG = "LaserRangeArea",
		SCOREBOARD_TAG = "LaserScoreboard",
		REMOTES_FOLDER = "Remotes",
		FIRE_REMOTE = "FireLaser",
		FIRED_REMOTE = "LaserFired",
		BEAM_COLOR = Color3.fromRGB(70, 170, 255),
		-- Seconds between shots. The server refuses faster shots.
		FIRE_COOLDOWN = 0.22,
		-- Longest shot in studs.
		MAX_RANGE = 220,
		-- Seconds a target stays down after a hit.
		TARGET_RESET_SECONDS = 2.5,
		-- Player attribute that counts hits this session.
		HITS_ATTRIBUTE = "RangeHits",
		-- How the rifle sits in the hand. GRIP_OFFSET is the point on the rifle
		-- the hand holds (studs from the rifle's middle). If the rifle points
		-- the wrong way in your game, change GRIP_TURN_DEGREES (try 90 or 180).
		GRIP_TURN_DEGREES = 0,
		GRIP_OFFSET = Vector3.new(0, -0.6, 0.35),
		-- Optional shot sound id from the Creator Store. Empty means silent.
		SHOT_SOUND = "",
	}),

	-- The screen players see when they first join. Their character does not
	-- spawn until they press the button.
	TitleScreen = table.freeze({
		-- Set to false to skip the title screen and spawn straight away.
		ENABLED = true,
		JOIN_BUTTON_TEXT = "Join the crew",
	}),

	-- The panel where a new astronaut picks a name and a look. The options
	-- themselves (colours, hair styles) are in Shared/CharacterOptions.luau.
	CharacterCreator = table.freeze({
		ENABLED = true,
		-- Take off the player's own Roblox hats and hair so the chosen hair
		-- shows. Clothing is kept.
		REMOVE_AVATAR_ACCESSORIES = true,
	}),

	-- The crew uniform every astronaut wears (src/server/Appearance/Uniform.luau)
	-- and the helmet that goes on outside (client HelmetController).
	Uniform = table.freeze({
		ENABLED = true,
		-- Names of the helmet + backpack model on the character and of the
		-- helmet glass inside it. The server builds them, clients animate them.
		EVA_KIT_NAME = "EvaKit",
		HELMET_GLASS_NAME = "HelmetGlass",
		-- How long the helmet takes to go on and come off (seconds).
		HELMET_ON_SECONDS = 0.55,
		HELMET_OFF_SECONDS = 0.4,
		-- The helmet waits this long after a respawn before following the
		-- air, so it doesn't flash on while the server checks where you are.
		SPAWN_GRACE_SECONDS = 0.75,
	}),

	-- The cosmetic shop (catalogue and prices in Shared/Cosmetics.luau).
	-- Open it with SHOP_KEY, the Shop button, or the shop kiosk in the base.
	Shop = table.freeze({
		SHOP_KEY = Enum.KeyCode.B,
		-- Where the shop kiosk stands (floor point, facing the dome centre).
		KIOSK_POSITION = Vector3.new(14, 1, 12),
		-- Until saved credits exist, every astronaut gets this many credits
		-- to try the shop with (session only). Set to 0 to turn it off.
		STUB_STARTING_CREDITS = 500,
		-- Seconds between two shop requests from one player.
		REQUEST_COOLDOWN = 0.15,
	}),

	-- Crew quarters: a room each astronaut decorates and can show friends.
	-- Rooms are built high above the base when first needed and removed when
	-- their owner leaves the server. The room's shape is in
	-- Shared/RoomLayout.luau.
	Quarters = table.freeze({
		QUARTERS_KEY = Enum.KeyCode.H,
		-- Where the quarters lift stands in the base.
		LIFT_POSITION = Vector3.new(-14, 1, 12),
		-- Where the first room is built, and the gap between rooms.
		ORIGIN = Vector3.new(0, 700, 2000),
		SPACING = 60,
		-- How many pieces of furniture fit in one room, and how many copies of
		-- one piece you may place.
		MAX_ITEMS = 40,
		MAX_COPIES = 4,
		-- Who may visit when nobody has chosen yet: "Everyone", "Friends" or
		-- "Private".
		DEFAULT_ACCESS = "Friends",
	}),

	-- Builds a small test station when you play in Studio on a place that
	-- has no Pressurised parts yet and the planet base is turned off
	-- (World.BUILD_PLANET_BASE = false). Never runs in a live server.
	BUILD_TEST_AREA_IN_STUDIO = true,
})
