--!strict
-- The cosmetic shop's catalogue: uniform colours, helmet styles, emotes,
-- furniture for the crew quarters and room themes. Everything here is
-- cosmetic only: nothing changes oxygen, speed, tasks or the laser range.
--
-- Prices:
-- * price is in credits (earned in game). 0 means every astronaut has it.
-- * productId is a Roblox developer product for buying it with Robux. 0
--   means it can't be bought with Robux. To sell an item for Robux, create a
--   developer product in the Creator Dashboard (your game > Monetization >
--   Developer Products), set its price there, and paste its id here. The
--   robux number is only what the shop shows; keep it the same as the
--   dashboard price.
--
-- Shared with clients, so nothing secret goes here, and the server never
-- trusts anything a client says about prices or ownership.

export type Category = "Uniform" | "Helmet" | "Emote" | "Furniture" | "Theme"

export type HelmetStyle = "None" | "Antenna" | "Crest" | "Halo" | "Visor"

export type Item = {
	id: string,
	category: Category,
	name: string,
	description: string,
	price: number,
	productId: number,
	robux: number,
	-- Uniform: suit and trim colours.
	suit: Color3?,
	trim: Color3?,
	-- Helmet: tint of the glass bubble, extra piece, and its colour.
	glass: Color3?,
	glassTransparency: number?,
	style: HelmetStyle?,
	accent: Color3?,
	-- Emote: animation id.
	animation: string?,
	-- Furniture: footprint on the floor in studs (X wide, Y deep) before turning.
	footprint: Vector2?,
	-- Theme: floor tile colours, wall and trim colours, floor material.
	floorA: Color3?,
	floorB: Color3?,
	wall: Color3?,
	material: Enum.Material?,
}

local Cosmetics = {}

local categories: { Category } = { "Uniform", "Helmet", "Emote", "Furniture", "Theme" }
Cosmetics.CATEGORIES = table.freeze(categories)

Cosmetics.CATEGORY_LABELS = table.freeze({
	Uniform = "Uniforms",
	Helmet = "Helmets",
	Emote = "Emotes",
	Furniture = "Furniture",
	Theme = "Room themes",
}) :: { [Category]: string }

-- What every astronaut wears and has before buying anything.
Cosmetics.DEFAULTS = table.freeze({
	Uniform = "uniform_standard",
	Helmet = "helmet_standard",
	Theme = "theme_standard",
})

-- Remote and attribute names.
Cosmetics.REMOTES_FOLDER = "Remotes"
Cosmetics.SHOP_REMOTE = "ShopRequest"
Cosmetics.QUARTERS_REMOTE = "QuartersRequest"
-- Player attribute (JSON) with what the player owns and wears. Read-only for
-- clients: the server writes it.
Cosmetics.STATE_ATTRIBUTE = "CosmeticState"
-- Player attribute: the UserId of the quarters the player is in, or 0.
Cosmetics.LOCATION_ATTRIBUTE = "InQuartersOf"

local items: { Item } = {}
local byId: { [string]: Item } = {}
local byProduct: { [number]: Item } = {}

local function add(item: Item)
	assert(byId[item.id] == nil, `duplicate cosmetic id {item.id}`)
	table.insert(items, item)
	byId[item.id] = item
	if item.productId > 0 then
		assert(byProduct[item.productId] == nil, `product {item.productId} used twice`)
		byProduct[item.productId] = item
	end
end

local function uniform(
	id: string,
	name: string,
	description: string,
	price: number,
	suit: Color3,
	trim: Color3,
	productId: number?,
	robux: number?
)
	add({
		id = id,
		category = "Uniform",
		name = name,
		description = description,
		price = price,
		productId = productId or 0,
		robux = robux or 0,
		suit = suit,
		trim = trim,
	})
end

local function helmet(
	id: string,
	name: string,
	description: string,
	price: number,
	style: HelmetStyle,
	glass: Color3,
	glassTransparency: number,
	accent: Color3,
	productId: number?,
	robux: number?
)
	add({
		id = id,
		category = "Helmet",
		name = name,
		description = description,
		price = price,
		productId = productId or 0,
		robux = robux or 0,
		style = style,
		glass = glass,
		glassTransparency = glassTransparency,
		accent = accent,
	})
end

local function emote(
	id: string,
	name: string,
	description: string,
	price: number,
	animation: string
)
	add({
		id = id,
		category = "Emote",
		name = name,
		description = description,
		price = price,
		productId = 0,
		robux = 0,
		animation = animation,
	})
end

local function furniture(
	id: string,
	name: string,
	description: string,
	price: number,
	footprint: Vector2,
	productId: number?,
	robux: number?
)
	add({
		id = id,
		category = "Furniture",
		name = name,
		description = description,
		price = price,
		productId = productId or 0,
		robux = robux or 0,
		footprint = footprint,
	})
end

local function theme(
	id: string,
	name: string,
	description: string,
	price: number,
	floorA: Color3,
	floorB: Color3,
	wall: Color3,
	accent: Color3,
	material: Enum.Material,
	productId: number?,
	robux: number?
)
	add({
		id = id,
		category = "Theme",
		name = name,
		description = description,
		price = price,
		productId = productId or 0,
		robux = robux or 0,
		floorA = floorA,
		floorB = floorB,
		wall = wall,
		accent = accent,
		material = material,
	})
end

-- Uniforms ------------------------------------------------------------------------
-- The standard suit's colours match Appearance/Uniform.luau.
uniform(
	"uniform_standard",
	"Crew White",
	"The standard issue suit.",
	0,
	Color3.fromRGB(226, 229, 236),
	Color3.fromRGB(255, 128, 40)
)
uniform(
	"uniform_navy",
	"Midnight Navy",
	"Deep blue with silver trim.",
	150,
	Color3.fromRGB(44, 58, 96),
	Color3.fromRGB(200, 210, 225)
)
uniform(
	"uniform_ember",
	"Ember Red",
	"For crews who like to be seen.",
	150,
	Color3.fromRGB(170, 52, 46),
	Color3.fromRGB(255, 196, 80)
)
uniform(
	"uniform_nebula",
	"Nebula Purple",
	"The colour of the planet's sky.",
	250,
	Color3.fromRGB(92, 58, 150),
	Color3.fromRGB(120, 255, 210)
)
uniform(
	"uniform_mint",
	"Arctic Mint",
	"Soft mint with white trim.",
	250,
	Color3.fromRGB(150, 210, 186),
	Color3.fromRGB(245, 248, 250)
)
uniform(
	"uniform_stealth",
	"Stealth Black",
	"Matte black with a cyan glow line.",
	400,
	Color3.fromRGB(36, 38, 44),
	Color3.fromRGB(90, 220, 255)
)
uniform(
	"uniform_gold",
	"Commander Gold",
	"Gold trim for the ones in charge.",
	800,
	Color3.fromRGB(240, 236, 226),
	Color3.fromRGB(230, 182, 60)
)

-- Helmets ---------------------------------------------------------------------------
helmet(
	"helmet_standard",
	"Clear Bubble",
	"The standard helmet.",
	0,
	"None",
	Color3.fromRGB(205, 225, 255),
	0.78,
	Color3.fromRGB(236, 238, 242)
)
helmet(
	"helmet_gold_visor",
	"Gold Visor",
	"A mirrored gold visor, like the old moon crews.",
	300,
	"Visor",
	Color3.fromRGB(255, 200, 90),
	0.35,
	Color3.fromRGB(230, 182, 60)
)
helmet(
	"helmet_antenna",
	"Comms Antenna",
	"A tall antenna with a blinking tip.",
	200,
	"Antenna",
	Color3.fromRGB(205, 225, 255),
	0.72,
	Color3.fromRGB(255, 80, 80)
)
helmet(
	"helmet_crest",
	"Pilot Crest",
	"A swept fin on top of the helmet.",
	350,
	"Crest",
	Color3.fromRGB(190, 210, 255),
	0.68,
	Color3.fromRGB(90, 140, 255)
)
helmet(
	"helmet_halo",
	"Neon Halo",
	"A glowing ring floating over your helmet.",
	600,
	"Halo",
	Color3.fromRGB(200, 255, 235),
	0.7,
	Color3.fromRGB(120, 255, 200)
)

-- Emotes ----------------------------------------------------------------------------
-- Roblox's own R15 emote animations, which every game can play.
emote("emote_wave", "Wave", "Say hi to the crew.", 0, "rbxassetid://507770239")
emote("emote_point", "Point", "Look over there!", 50, "rbxassetid://507770453")
emote("emote_cheer", "Cheer", "Mission complete!", 100, "rbxassetid://507770677")
emote("emote_laugh", "Laugh", "Ha ha ha.", 100, "rbxassetid://507770818")
emote("emote_dance", "Zero-G Dance", "A dance for the rec dome.", 200, "rbxassetid://507771019")
emote("emote_dance2", "Orbit Shuffle", "Another dance.", 250, "rbxassetid://507776043")
emote("emote_dance3", "Comet Groove", "And one more.", 300, "rbxassetid://507777268")

-- Furniture ---------------------------------------------------------------------------
-- Owning one lets you place up to Config.Quarters.MAX_COPIES of it.
furniture("bed", "Bunk Bed", "A cosy bunk with a reading light.", 0, Vector2.new(5, 8))
furniture("desk", "Work Desk", "A desk with a small screen.", 0, Vector2.new(6, 3))
furniture("chair", "Desk Chair", "Swivel chair.", 0, Vector2.new(2, 2))
furniture("lamp", "Floor Lamp", "Warm light for the evening.", 40, Vector2.new(2, 2))
furniture("plant", "Potted Plant", "Grown in the bio dome.", 40, Vector2.new(2, 2))
furniture("rug", "Round Rug", "Soft under the feet.", 60, Vector2.new(8, 8))
furniture("beanbag", "Beanbag", "Sink in after a long shift.", 90, Vector2.new(3, 3))
furniture("coffee_table", "Coffee Table", "Glass top, glowing rim.", 80, Vector2.new(5, 5))
furniture("bookshelf", "Bookshelf", "Paper books, very rare out here.", 120, Vector2.new(6, 2))
furniture("sofa", "Lounge Sofa", "Seats three astronauts.", 200, Vector2.new(9, 3))
furniture("plush", "Alien Plush", "A friendly purple alien.", 150, Vector2.new(2, 2))
furniture("aquarium", "Aquarium", "Fish that have never seen Earth.", 300, Vector2.new(6, 3))
furniture("telescope", "Telescope", "Point it at home.", 350, Vector2.new(3, 3))
furniture("globe", "Holo Planet", "A spinning hologram of the planet.", 400, Vector2.new(3, 3))
furniture("arcade", "Arcade Cabinet", "Retro space game, sadly unplugged.", 500, Vector2.new(3, 3))
furniture("trophy", "Trophy Stand", "Show off your best missions.", 250, Vector2.new(3, 2))

-- Room themes -------------------------------------------------------------------------
theme(
	"theme_standard",
	"Crew Standard",
	"Warm grey tiles and soft white walls.",
	0,
	Color3.fromRGB(150, 146, 140),
	Color3.fromRGB(134, 130, 125),
	Color3.fromRGB(214, 210, 204),
	Color3.fromRGB(255, 176, 96),
	Enum.Material.Marble
)
theme(
	"theme_wood",
	"Cabin Wood",
	"Oak floor and cream walls.",
	200,
	Color3.fromRGB(150, 108, 72),
	Color3.fromRGB(134, 94, 62),
	Color3.fromRGB(226, 214, 192),
	Color3.fromRGB(255, 200, 130),
	Enum.Material.WoodPlanks
)
theme(
	"theme_mint",
	"Green Kiss",
	"Mint tiles, like the corridors.",
	250,
	Color3.fromRGB(176, 226, 200),
	Color3.fromRGB(158, 212, 186),
	Color3.fromRGB(226, 236, 230),
	Color3.fromRGB(120, 255, 200),
	Enum.Material.Marble
)
theme(
	"theme_nebula",
	"Nebula Night",
	"Dark purple with neon accents.",
	450,
	Color3.fromRGB(58, 44, 84),
	Color3.fromRGB(46, 34, 70),
	Color3.fromRGB(70, 58, 100),
	Color3.fromRGB(190, 110, 255),
	Enum.Material.Slate
)

Cosmetics.ITEMS = table.freeze(items)

function Cosmetics.get(id: string): Item?
	return byId[id]
end

function Cosmetics.forProduct(productId: number): Item?
	return byProduct[productId]
end

function Cosmetics.inCategory(category: Category): { Item }
	local list = {}
	for _, item in items do
		if item.category == category then
			table.insert(list, item)
		end
	end
	return list
end

-- True if everyone owns it without buying (price 0 and no Robux product).
function Cosmetics.isFree(item: Item): boolean
	return item.price <= 0 and item.productId <= 0
end

-- The state the server publishes in STATE_ATTRIBUTE.
export type PublicState = {
	owned: { string },
	equipped: { [string]: string },
	access: string,
}

return table.freeze(Cosmetics)
