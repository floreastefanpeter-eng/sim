--!strict
-- Everything a player can pick in the character creator, and the rules the
-- server uses to check a choice. Shared so the client draws exactly the
-- options the server accepts.
--
-- To add a colour or a face, add a line to the list. To add a hair style, add
-- it here and teach src/server/Appearance/Look.luau how to build it.

export type Looks = {
	skinTone: number,
	hairStyle: number,
	hairColor: number,
	face: number,
}

export type Swatch = {
	name: string,
	color: Color3,
}

-- A classic Roblox face from the avatar shop. assetId is the number in the
-- item's catalog link (roblox.com/catalog/<assetId>/...). Every player can
-- wear these in this game; they don't need to own them.
export type Face = {
	assetId: number,
	name: string,
}

export type HairStyle = {
	id: string,
	name: string,
}

local CharacterOptions = {}

-- Names ---------------------------------------------------------------------

CharacterOptions.NAME_MIN_LENGTH = 1
CharacterOptions.NAME_MAX_LENGTH = 16

-- Remote names (the server creates them under ReplicatedStorage.Remotes).
CharacterOptions.REMOTES_FOLDER = "Remotes"
CharacterOptions.JOIN_REMOTE = "JoinGame"
CharacterOptions.PREVIEW_REMOTE = "PreviewLooks"
CharacterOptions.SAVE_REMOTE = "SaveCharacter"

-- Player attributes the server sets.
CharacterOptions.JOINED_ATTRIBUTE = "HasJoined"
CharacterOptions.SAVED_ATTRIBUTE = "CharacterSaved"
CharacterOptions.FIRST_NAME_ATTRIBUTE = "AstronautFirstName"
CharacterOptions.LAST_NAME_ATTRIBUTE = "AstronautLastName"

-- Options -------------------------------------------------------------------

CharacterOptions.SKIN_TONES = table.freeze({
	table.freeze({ name = "Porcelain", color = Color3.fromRGB(255, 224, 206) }),
	table.freeze({ name = "Ivory", color = Color3.fromRGB(241, 204, 170) }),
	table.freeze({ name = "Sand", color = Color3.fromRGB(226, 180, 140) }),
	table.freeze({ name = "Honey", color = Color3.fromRGB(205, 150, 105) }),
	table.freeze({ name = "Bronze", color = Color3.fromRGB(170, 115, 75) }),
	table.freeze({ name = "Umber", color = Color3.fromRGB(130, 85, 55) }),
	table.freeze({ name = "Cocoa", color = Color3.fromRGB(96, 62, 42) }),
	table.freeze({ name = "Ebony", color = Color3.fromRGB(64, 42, 30) }),
}) :: { Swatch }

CharacterOptions.HAIR_STYLES = table.freeze({
	table.freeze({ id = "Short", name = "Short" }),
	table.freeze({ id = "Buzz", name = "Buzz cut" }),
	table.freeze({ id = "Long", name = "Long" }),
	table.freeze({ id = "Ponytail", name = "Ponytail" }),
	table.freeze({ id = "Bun", name = "Space bun" }),
	table.freeze({ id = "Curly", name = "Curly" }),
	table.freeze({ id = "Bald", name = "None" }),
}) :: { HairStyle }

CharacterOptions.HAIR_COLORS = table.freeze({
	table.freeze({ name = "Black", color = Color3.fromRGB(28, 24, 24) }),
	table.freeze({ name = "Dark brown", color = Color3.fromRGB(70, 45, 30) }),
	table.freeze({ name = "Brown", color = Color3.fromRGB(120, 80, 50) }),
	table.freeze({ name = "Auburn", color = Color3.fromRGB(150, 60, 35) }),
	table.freeze({ name = "Blonde", color = Color3.fromRGB(225, 190, 120) }),
	table.freeze({ name = "Grey", color = Color3.fromRGB(170, 170, 175) }),
	table.freeze({ name = "Violet", color = Color3.fromRGB(150, 90, 220) }),
	table.freeze({ name = "Teal", color = Color3.fromRGB(50, 170, 170) }),
}) :: { Swatch }

CharacterOptions.FACES = table.freeze({
	table.freeze({ assetId = 144075659, name = "Smile" }),
	table.freeze({ assetId = 86487700, name = "Man Face" }),
	table.freeze({ assetId = 7074764, name = "Chill" }),
	table.freeze({ assetId = 7699174, name = "Silly Fun" }),
	table.freeze({ assetId = 7074786, name = "Check It" }),
	table.freeze({ assetId = 26424808, name = "Know-It-All Grin" }),
	table.freeze({ assetId = 20418658, name = "Err..." }),
	table.freeze({ assetId = 209995366, name = "Joyful Smile" }),
	table.freeze({ assetId = 209994875, name = "Smiling Girl" }),
	table.freeze({ assetId = 616381207, name = "Friendly Smile" }),
	table.freeze({ assetId = 616380929, name = "The Winning Smile" }),
	table.freeze({ assetId = 12145366, name = "Freckles" }),
}) :: { Face }

CharacterOptions.DEFAULT_LOOKS = table.freeze({
	skinTone = 3,
	hairStyle = 1,
	hairColor = 2,
	face = 1,
}) :: Looks

-- Checks --------------------------------------------------------------------

local function isIndex(value: unknown, count: number): boolean
	return typeof(value) == "number"
		and value == math.floor(value)
		and value >= 1
		and value <= count
end

-- Returns a clean copy of the looks, or nil if anything is wrong. The server
-- runs this on everything a client sends.
function CharacterOptions.sanitizeLooks(value: unknown): Looks?
	if typeof(value) ~= "table" then
		return nil
	end
	local t = value :: { [any]: unknown }
	if
		not isIndex(t.skinTone, #CharacterOptions.SKIN_TONES)
		or not isIndex(t.hairStyle, #CharacterOptions.HAIR_STYLES)
		or not isIndex(t.hairColor, #CharacterOptions.HAIR_COLORS)
		or not isIndex(t.face, #CharacterOptions.FACES)
	then
		return nil
	end
	return {
		skinTone = t.skinTone :: number,
		hairStyle = t.hairStyle :: number,
		hairColor = t.hairColor :: number,
		face = t.face :: number,
	}
end

-- Tidies a typed name (trims, collapses spaces) and checks its shape.
-- Returns the tidy name, or nil and a message to show the player. Roblox's
-- text filter is applied on top of this by the server.
function CharacterOptions.cleanName(value: unknown, label: string): (string?, string?)
	if typeof(value) ~= "string" then
		return nil, `{label} is missing.`
	end
	if #value > 64 then
		return nil, `{label} is too long.`
	end
	local name = string.gsub(string.gsub(value, "^%s+", ""), "%s+$", "")
	name = string.gsub(name, "%s+", " ")
	if #name < CharacterOptions.NAME_MIN_LENGTH then
		return nil, `Please type a {string.lower(label)}.`
	end
	if #name > CharacterOptions.NAME_MAX_LENGTH then
		return nil, `{label} can be at most {CharacterOptions.NAME_MAX_LENGTH} letters.`
	end
	-- Letters, spaces, hyphens and apostrophes only, starting with a letter.
	if not string.match(name, "^%a[%a '%-]*$") then
		return nil, `{label} can only use letters, spaces, - and '.`
	end
	return name, nil
end

return table.freeze(CharacterOptions)
