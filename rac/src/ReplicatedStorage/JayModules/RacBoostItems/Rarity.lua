-- ModuleScript: ReplicatedStorage/JayModules/RacBoostItems/Rarity   -- Rarity
-- Chest item rarity tiers and colours (Gabe, Dec 21 2026 9:06 PM PT: "remember all ten rarity's and
-- give them all colors in the chests spinning wheel"). Shared by the chest reel, the hotbar and the inventory.
-- Works whether or not an item id is registered yet: ids are plain strings, nothing is looked up.

local Rarity = {}

Rarity.Tiers = {
	COMMON = { name = "COMMON", Color3 = Color3.fromRGB(176, 176, 176), order = 1 },    -- #B0B0B0 grey
	UNCOMMON = { name = "UNCOMMON", Color3 = Color3.fromRGB(76, 217, 100), order = 2 }, -- #4CD964 green
	RARE = { name = "RARE", Color3 = Color3.fromRGB(58, 141, 255), order = 3 },         -- #3A8DFF blue
	EPIC = { name = "EPIC", Color3 = Color3.fromRGB(166, 77, 255), order = 4 },         -- #A64DFF purple
	LEGENDARY = { name = "LEGENDARY", Color3 = Color3.fromRGB(255, 200, 61), order = 5 }, -- #FFC83D gold
}

Rarity.ItemTier = {
	BradyRuthEnergy = "COMMON",
	ChestGeekBar = "COMMON",
	JaysGeekBar = "COMMON",
	PaulsHelmet = "COMMON",
	CrumbleCookie = "COMMON",
	AlexLillySmellingSalts = "UNCOMMON",
	IndianaShorts = "RARE",
	Frisbee = "RARE",
	Volleyball = "EPIC",
	GrabberHook = "LEGENDARY",
	JacksonDartJersey = "LEGENDARY",
}

-- Aliases other agents might pick for the same items (display/lookup only).
Rarity.Aliases = {
	Pauls_Helmet = "PaulsHelmet",
	Helmet = "PaulsHelmet",
	CrumblCookie = "CrumbleCookie",
	Cookie = "CrumbleCookie",
	Indiana_Shorts = "IndianaShorts",
	VolleyBall = "Volleyball",
	VolleyballBall = "Volleyball",
	Grabber = "GrabberHook",
	Grabberhook = "GrabberHook",
	JacksonDart = "JacksonDartJersey",
	DartJersey = "JacksonDartJersey",
	JacksonJersey = "JacksonDartJersey",
}

-- Older loot tables labelled the salts LEGENDARY; the tier table above wins for known ids.
function Rarity.normalizeTier(tier)
	if type(tier) ~= "string" then
		return nil
	end
	local t = string.upper(tier)
	return Rarity.Tiers[t] and t or nil
end

-- Tier name for an item id ("COMMON" when unknown).
function Rarity.getTier(itemId)
	if type(itemId) ~= "string" or itemId == "" then
		return "COMMON"
	end
	local id = Rarity.Aliases[itemId] or itemId
	return Rarity.ItemTier[id] or "COMMON"
end

-- True when the id is one of the known chest items (used by the hotbar: no border for other items).
function Rarity.isKnown(itemId)
	if type(itemId) ~= "string" then
		return false
	end
	return Rarity.ItemTier[Rarity.Aliases[itemId] or itemId] ~= nil
end

-- Resolve the tier for a chest result: known ids use the table; unknown ids use the loot entry's
-- rarity field (Config.LootChests.Pool) when it names a tier, else the rarity the server sent, else COMMON.
function Rarity.resolve(itemId, serverRarity, pool)
	if Rarity.isKnown(itemId) then
		return Rarity.getTier(itemId)
	end
	if type(pool) == "table" then
		for _, e in ipairs(pool) do
			if type(e) == "table" and e.itemId == itemId then
				local t = Rarity.normalizeTier(e.rarity)
				if t then
					return t
				end
			end
		end
	end
	return Rarity.normalizeTier(serverRarity) or "COMMON"
end

function Rarity.getColor(tier)
	local t = Rarity.Tiers[Rarity.normalizeTier(tier) or "COMMON"]
	return t.Color3
end

-- Hotbar/inventory helper: tier colour for a known chest item, nil otherwise (no border).
function Rarity.borderColor(itemId)
	if not Rarity.isKnown(itemId) then
		return nil
	end
	return Rarity.getColor(Rarity.getTier(itemId)), Rarity.getTier(itemId)
end

return Rarity
