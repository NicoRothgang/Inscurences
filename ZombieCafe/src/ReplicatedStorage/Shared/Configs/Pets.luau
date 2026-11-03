--!strict
--[[
	Pets  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Pets

	Haustiere für die Sammelwelt. Sie folgen dem Spieler und bauen Zutatenquellen ab.
	Jede Area hat einen Ei-Automaten (Eggs) mit eigenen Pets. Bessere Areas = stärkere Pets.

	Pet:
	  power   Schaden pro Sekunde an Zutatenquellen (Area-Stärke * Seltenheits-Faktor)
	  rarity  "Common" | "Uncommon" | "Rare" | "Legendary" | "Mythic"
	  shape   Bauform des Platzhalter-Modells ("blob", "bat", "cat", "ghost", "skull", "dragon")
	  color   Hauptfarbe
	  movement "float" (schwebt: Flügel, Geister, Wolken …) | "hop" (Erdtiere hüpfen über den Boden)

	Gespeichert: data.pets = { list = { [petUid] = { id, ... } }, equipped = { petUid, ... }, nextUid }
]]

export type Pet = { id: string, name: string, icon: string, rarity: string, power: number, shape: string, color: Color3, egg: string, movement: string }
export type Egg = { id: string, area: string, name: string, icon: string, price: number, pets: { { id: string, weight: number } } }

local Ingredients = require(script.Parent.Ingredients)

local Pets = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

Pets.Rarities = {
	Common = { name = "Gewöhnlich", color = rgb(190, 190, 190), multiplier = 1 },
	Uncommon = { name = "Ungewöhnlich", color = rgb(110, 210, 90), multiplier = 1.6 },
	Rare = { name = "Selten", color = rgb(80, 150, 255), multiplier = 2.6 },
	Legendary = { name = "Legendär", color = rgb(255, 190, 40), multiplier = 4.5 },
	Mythic = { name = "Mythisch", color = rgb(230, 70, 200), multiplier = 8 },
} :: { [string]: any }

-- Reihenfolge der Seltenheiten (für Sterne/Sortierung)
Pets.RarityOrder = { Common = 1, Uncommon = 2, Rare = 3, Legendary = 4, Mythic = 5 }

Pets.MaxEquipped = 3 -- Grundwert, mehr über die Café-Verbesserung "Pet-Leinen"
Pets.MaxInventory = 60
Pets.StarterPet = "mud_blob"


-- { id, Name, Icon, Seltenheit, Form, Farbe } je Ei (Schlüssel = Gebiet aus Configs/Ingredients)
-- Stärke und Ei-Preis wachsen mit dem Gebiet (x1,9 je Gebiet, passend zu den Lebenspunkten der Quellen)
local EGG_PETS: { [string]: { { any } } } = {
	garden = {
		{ "mud_blob", "Matschklops", "🟤", "Common", "blob", rgb(130, 95, 60) },
		{ "worm_buddy", "Wurmi", "🐛", "Common", "blob", rgb(240, 150, 180) },
		{ "grave_bat", "Grabfledermaus", "🦇", "Uncommon", "bat", rgb(70, 60, 90) },
		{ "zombie_cat", "Zombiekatze", "🐱", "Rare", "cat", rgb(140, 190, 120) },
		{ "pumpkin_ghost", "Kürbisgeist", "🎃", "Legendary", "ghost", rgb(255, 140, 30) },
		{ "moss_toad", "Moosschildkröte", "🐢", "Common", "blob", rgb(90, 120, 70) },
		{ "lantern_bat", "Laternenmotte", "🦋", "Uncommon", "bat", rgb(255, 150, 60) },
		{ "grave_reaper", "Mini-Sensenmann", "☠️", "Mythic", "ghost", rgb(60, 50, 70) },
	},
	bones = {
		{ "bone_pup", "Knochenwelpe", "🐶", "Common", "cat", rgb(235, 230, 215) },
		{ "coal_blob", "Kohleklops", "⚫", "Common", "blob", rgb(50, 50, 55) },
		{ "skull_bird", "Schädelvogel", "💀", "Uncommon", "bat", rgb(245, 240, 225) },
		{ "fire_rat", "Feuerratte", "🐀", "Rare", "cat", rgb(220, 90, 40) },
		{ "skeleton_king", "Skelettkönig", "👑", "Legendary", "skull", rgb(255, 230, 150) },
		{ "rib_spider", "Knochenmaus", "🐭", "Common", "cat", rgb(220, 210, 190) },
		{ "bone_bat", "Grätenfisch", "🐟", "Uncommon", "ghost", rgb(235, 228, 210) },
		{ "lich", "Mini-Lich", "🧙", "Mythic", "skull", rgb(150, 90, 220) },
	},
	crypt = {
		{ "shroom", "Pilzchen", "🍄", "Common", "blob", rgb(220, 70, 60) },
		{ "spider", "Kellerspinne", "🕷️", "Common", "cat", rgb(60, 50, 60) },
		{ "dust_ghost", "Staubgeist", "👻", "Uncommon", "ghost", rgb(230, 230, 240) },
		{ "crypt_owl", "Gruft-Eule", "🦉", "Rare", "bat", rgb(150, 110, 80) },
		{ "mummy_cat", "Mumienkatze", "🐈", "Legendary", "cat", rgb(240, 225, 190) },
		{ "candle_blob", "Kerzenklops", "🕯️", "Common", "blob", rgb(240, 225, 170) },
		{ "crypt_raven", "Gruftrabe", "🐦", "Rare", "bat", rgb(40, 38, 50) },
		{ "vampire_cat", "Vampirkatze", "🧛", "Mythic", "cat", rgb(150, 30, 50) },
	},
	swamp = {
		{ "slime_blob", "Schleimi", "🟢", "Common", "blob", rgb(120, 230, 80) },
		{ "toad", "Sumpfkröte", "🐸", "Common", "blob", rgb(80, 140, 60) },
		{ "swamp_bat", "Moorlibelle", "🦟", "Uncommon", "bat", rgb(60, 110, 70) },
		{ "croc", "Mini-Krokodil", "🐊", "Rare", "cat", rgb(70, 130, 70) },
		{ "toxic_wisp", "Giftirrlicht", "☣️", "Legendary", "ghost", rgb(160, 255, 60) },
		{ "leech", "Sumpfegel", "🐛", "Common", "blob", rgb(60, 50, 40) },
		{ "witch_cat", "Hexenhase", "🐇", "Rare", "cat", rgb(110, 60, 150) },
		{ "hydra", "Mini-Hydra", "🐍", "Mythic", "dragon", rgb(70, 170, 90) },
	},
	frost = {
		{ "snow_blob", "Schneeklops", "⛄", "Common", "blob", rgb(240, 248, 255) },
		{ "ice_bat", "Eisigel", "🦔", "Common", "blob", rgb(150, 210, 245) },
		{ "penguin", "Zombie-Pinguin", "🐧", "Uncommon", "blob", rgb(40, 40, 50) },
		{ "frost_fox", "Frostfuchs", "🦊", "Rare", "cat", rgb(220, 240, 255) },
		{ "yeti", "Baby-Yeti", "❄️", "Legendary", "skull", rgb(230, 240, 250) },
		{ "ice_spider", "Eisspinne", "🕷️", "Common", "cat", rgb(170, 210, 240) },
		{ "snow_owl", "Schneerobbe", "🌨️", "Uncommon", "blob", rgb(245, 248, 255) },
		{ "frost_wraith", "Frostgespenst", "👻", "Mythic", "ghost", rgb(150, 220, 255) },
	},
	lab = {
		{ "robo_blob", "Robo-Klops", "🤖", "Common", "blob", rgb(170, 175, 185) },
		{ "spark", "Funki", "⚡", "Common", "ghost", rgb(255, 240, 90) },
		{ "drone", "Labor-Drohne", "🛸", "Uncommon", "bat", rgb(120, 130, 150) },
		{ "plasma_cat", "Plasmaqualle", "🔮", "Legendary", "ghost", rgb(180, 100, 255) },
		{ "jelly_mutant", "Glibber-Mutant", "🦠", "Common", "blob", rgb(120, 255, 170) },
		{ "mecha_bat", "Mecha-Krabbe", "🦀", "Rare", "cat", rgb(150, 155, 170) },
		{ "cyber_zombie", "Cyber-Zombie", "🧟", "Mythic", "skull", rgb(80, 255, 200) },
	},
	volcano = {
		{ "lava_blob", "Lavaklops", "🔥", "Common", "blob", rgb(255, 100, 30) },
		{ "imp", "Feuerkobold", "😈", "Common", "ghost", rgb(200, 50, 50) },
		{ "phoenix", "Phönix", "🐦", "Uncommon", "bat", rgb(255, 160, 40) },
		{ "drake", "Mini-Drache", "🐲", "Rare", "dragon", rgb(200, 60, 40) },
		{ "dragon_king", "Drachenkönig", "🐉", "Legendary", "dragon", rgb(255, 210, 60) },
		{ "ember", "Glutfunke", "✨", "Common", "ghost", rgb(255, 180, 60) },
		{ "magma_cat", "Magmasalamander", "🦎", "Uncommon", "cat", rgb(180, 60, 30) },
		{ "inferno_dragon", "Inferno-Drache", "🔥", "Mythic", "dragon", rgb(255, 80, 20) },
	},
	pumpkin = {
		{ "pumpkin_blob", "Kürbisklops", "🎃", "Common", "blob", rgb(230, 120, 30) },
		{ "scare_raven", "Mini-Vogelscheuche", "🌾", "Common", "skull", rgb(50, 45, 50) },
		{ "jack_ghost", "Jack-O-Geist", "👻", "Uncommon", "ghost", rgb(255, 160, 60) },
		{ "harvest_cat", "Ernte-Eichhörnchen", "🐿️", "Rare", "cat", rgb(200, 140, 70) },
		{ "pumpkin_king", "Kürbiskönig", "👑", "Legendary", "skull", rgb(255, 130, 20) },
		{ "headless_rider", "Kopfloser Reiter", "🐴", "Mythic", "ghost", rgb(40, 30, 40) },
	},
	ghostwood = {
		{ "wisp", "Irrlicht", "✨", "Common", "ghost", rgb(170, 255, 230) },
		{ "moss_bear", "Moosbärchen", "🐻", "Common", "blob", rgb(80, 100, 70) },
		{ "tree_spirit", "Baumgeist", "🌳", "Uncommon", "skull", rgb(110, 90, 70) },
		{ "ghost_deer", "Geisterhirsch", "🦌", "Rare", "cat", rgb(200, 240, 235) },
		{ "forest_witch", "Waldhexe", "🧙", "Legendary", "skull", rgb(60, 110, 80) },
		{ "spirit_wolf", "Geisterwolf", "🐺", "Mythic", "cat", rgb(150, 230, 255) },
	},
	ghosttown = {
		{ "ghost_rat", "Gespensterwaschbär", "🦝", "Common", "cat", rgb(170, 170, 180) },
		{ "veil_cat", "Schleierkatze", "🐈", "Common", "cat", rgb(210, 210, 225) },
		{ "bell_bat", "Glockenflatterer", "🔔", "Uncommon", "bat", rgb(200, 170, 90) },
		{ "poltergeist", "Poltergeist", "👻", "Rare", "ghost", rgb(230, 230, 255) },
		{ "ghost_mayor", "Geister-Bürgermeister", "🎩", "Legendary", "skull", rgb(70, 60, 80) },
		{ "phantom_coachman", "Phantomkutscher", "🕰️", "Mythic", "ghost", rgb(120, 110, 160) },
	},
	desert = {
		{ "scarab", "Skarabäus", "🐞", "Common", "blob", rgb(60, 120, 110) },
		{ "dune_snake", "Dünenschlange", "🐍", "Common", "dragon", rgb(200, 170, 110) },
		{ "bone_vulture", "Geiergerippe", "🦅", "Uncommon", "bat", rgb(235, 225, 200) },
		{ "sand_mummy", "Sandmumie", "🧟", "Rare", "skull", rgb(220, 200, 160) },
		{ "pharaoh", "Mini-Pharao", "👑", "Legendary", "skull", rgb(240, 200, 60) },
		{ "sphinx", "Sphinx", "🦁", "Mythic", "cat", rgb(230, 190, 120) },
	},
	mansion = {
		{ "dust_bunny", "Staubhäschen", "🐰", "Common", "blob", rgb(150, 145, 150) },
		{ "portrait_ghost", "Porträtgeist", "🖼️", "Common", "ghost", rgb(200, 180, 210) },
		{ "candle_bat", "Kerzenschnecke", "🐌", "Uncommon", "blob", rgb(220, 190, 120) },
		{ "ghost_butler", "Geister-Butler", "🎩", "Rare", "skull", rgb(40, 40, 50) },
		{ "banshee", "Banshee", "👻", "Legendary", "ghost", rgb(220, 170, 255) },
		{ "mini_count", "Mini-Graf", "🧛", "Mythic", "skull", rgb(120, 20, 40) },
	},
	moon = {
		{ "moon_blob", "Mondklops", "🌕", "Common", "blob", rgb(220, 220, 200) },
		{ "star_bat", "Sternenqualle", "⭐", "Common", "ghost", rgb(255, 240, 150) },
		{ "mini_alien", "Mini-Alien", "👽", "Uncommon", "blob", rgb(140, 230, 120) },
		{ "moon_wolf", "Mond-Axolotl", "🌙", "Rare", "blob", rgb(170, 175, 210) },
		{ "astro_zombie", "Astro-Zombie", "🚀", "Legendary", "skull", rgb(230, 230, 240) },
		{ "moon_dragon", "Mondrache", "🐲", "Mythic", "dragon", rgb(200, 210, 255) },
	},
	abyss = {
		{ "shadow_blob", "Schattenklops", "⚫", "Common", "blob", rgb(40, 35, 55) },
		{ "void_eye", "Leere-Auge", "👁️", "Common", "ghost", rgb(130, 90, 220) },
		{ "tentacle", "Tentakelchen", "🦑", "Uncommon", "blob", rgb(90, 60, 130) },
		{ "nightmare", "Albtraum", "🐎", "Rare", "cat", rgb(30, 25, 40) },
		{ "abyss_bat", "Abgrundrochen", "🌌", "Legendary", "bat", rgb(110, 60, 200) },
		{ "void_dragon", "Leere-Drache", "🐉", "Mythic", "dragon", rgb(70, 40, 140) },
	},
	cave = {
		{ "geode", "Geodenklops", "⛰️", "Common", "blob", rgb(120, 110, 140) },
		{ "crystal_bat", "Kristallfalter", "💎", "Common", "bat", rgb(140, 220, 255) },
		{ "gem_spider", "Juwelen-Gürteltier", "💠", "Uncommon", "blob", rgb(200, 120, 255) },
		{ "prism_ghost", "Prismageist", "🌈", "Rare", "ghost", rgb(255, 200, 240) },
		{ "crystal_golem", "Kristallgolem", "🗿", "Legendary", "skull", rgb(160, 230, 255) },
		{ "diamond_dragon", "Diamantdrache", "💠", "Mythic", "dragon", rgb(210, 245, 255) },
	},
	underworld = {
		{ "hell_imp", "Höllenteufelchen", "😈", "Common", "ghost", rgb(200, 40, 60) },
		{ "hell_pup", "Höllenhündchen", "🐕", "Common", "cat", rgb(90, 30, 30) },
		{ "hell_bat", "Lavaskorpion", "🦂", "Uncommon", "cat", rgb(150, 20, 30) },
		{ "demon_cat", "Dämonenzicklein", "🐐", "Rare", "cat", rgb(60, 10, 20) },
		{ "underworld_lord", "Unterweltfürst", "🔱", "Legendary", "skull", rgb(255, 80, 60) },
		{ "cerberus", "Zerberus", "🐶", "Mythic", "dragon", rgb(120, 20, 30) },
	},
	heaven = {
		{ "cloudlet", "Wölkchen", "☁️", "Common", "blob", rgb(240, 240, 255) },
		{ "angel_bat", "Engelstaube", "🕊️", "Common", "bat", rgb(255, 255, 245) },
		{ "halo_ghost", "Heiligenscheingeist", "😇", "Uncommon", "ghost", rgb(255, 245, 200) },
		{ "ghost_pegasus", "Geisterpegasus", "🦄", "Rare", "cat", rgb(230, 235, 255) },
		{ "archangel_zombie", "Erzengel-Zombie", "👼", "Legendary", "skull", rgb(255, 230, 150) },
		{ "ghost_phoenix", "Geisterphönix", "🌟", "Mythic", "dragon", rgb(255, 240, 180) },
	},
}

local RARITY_WEIGHTS = { Common = 34, Uncommon = 20, Rare = 9, Legendary = 1.5, Mythic = 0.3 }

-- Ei-Preise je Area
local EGG_NAMES: { [string]: string } = {
	garden = "Moder-Ei",
	bones = "Knochen-Ei",
	crypt = "Gruft-Ei",
	pumpkin = "Kürbis-Ei",
	ghostwood = "Geisterwald-Ei",
	swamp = "Sumpf-Ei",
	ghosttown = "Geisterstadt-Ei",
	desert = "Wüsten-Ei",
	frost = "Frost-Ei",
	mansion = "Spukvilla-Ei",
	moon = "Mond-Ei",
	lab = "Labor-Ei",
	abyss = "Schatten-Ei",
	cave = "Kristall-Ei",
	volcano = "Drachen-Ei",
	underworld = "Höllen-Ei",
	heaven = "Himmels-Ei",
}

Pets.List = {} :: { [string]: Pet }
-- Entfernte Pets -> Ersatz (alte Spielstände bekommen beim Laden das Ersatz-Pet)
Pets.Replaced = {
	brain_jar = "mecha_bat",
} :: { [string]: string }
Pets.Eggs = {} :: { [string]: Egg }
Pets.EggOrder = {} :: { string }

-- Bewegung: Fledermaus- und Geisterformen schweben, alles andere hüpft – mit diesen Ausnahmen
local FLOATING = {
	cloudlet = true, moon_blob = true, shadow_blob = true, tentacle = true,
	moon_dragon = true, void_dragon = true, inferno_dragon = true, diamond_dragon = true, dragon_king = true, ghost_phoenix = true,
	ghost_mayor = true, ghost_butler = true, archangel_zombie = true, lich = true, forest_witch = true, astro_zombie = true,
	mini_count = true,
}
local HOPPING = { ember = true, imp = true, hell_imp = true }

local function movementOf(id: string, shape: string): string
	if HOPPING[id] then
		return "hop"
	elseif FLOATING[id] or shape == "bat" or shape == "ghost" then
		return "float"
	end
	return "hop"
end

for _, area in Ingredients.Areas do
	local entries = EGG_PETS[area.id]
	if not entries then
		continue
	end
	local index = area.index
	local basePower = 5 * 1.9 ^ (index - 1)
	local price = math.floor(150 * 1.9 ^ (index - 1) / 50 + 0.5) * 50
	local eggId = area.id .. "_egg"
	local egg: Egg = { id = eggId, area = area.id, name = EGG_NAMES[area.id] or "Ei", icon = "🥚", price = price, pets = {} }
	for _, entry in entries do
		local id, name, icon, rarity, shape, color = table.unpack(entry)
		Pets.List[id] = {
			id = id,
			name = name,
			icon = icon,
			rarity = rarity,
			power = math.floor(basePower * Pets.Rarities[rarity].multiplier + 0.5),
			shape = shape,
			color = color,
			egg = eggId,
			movement = movementOf(id, shape),
		}
		table.insert(egg.pets, { id = id, weight = RARITY_WEIGHTS[rarity] })
	end
	Pets.Eggs[eggId] = egg
	table.insert(Pets.EggOrder, eggId)
end

-- Zufälliges Pet aus einem Ei
-- luck = true (Ei-Glück-Boost): zweimal würfeln, das seltenere Pet zählt
-- luck: true = 1 Zusatzwurf, Zahl = so viele Zusatzwürfe (Glücks-Boost + Glückspilz-Pass); der seltenste zählt
function Pets.Roll(eggId: string, luck: (boolean | number)?): string?
	local extra = if luck == true then 1 elseif type(luck) == "number" then math.floor(luck) else 0
	if extra > 0 then
		local best = Pets.Roll(eggId)
		for _ = 1, extra do
			local other = Pets.Roll(eggId)
			local bestPet, otherPet = best and Pets.List[best], other and Pets.List[other]
			if otherPet and (not bestPet or (Pets.RarityOrder[otherPet.rarity] or 0) > (Pets.RarityOrder[bestPet.rarity] or 0)) then
				best = other
			end
		end
		return best
	end
	local egg = Pets.Eggs[eggId]
	if not egg then
		return nil
	end
	local total = 0
	for _, entry in egg.pets do
		total += entry.weight
	end
	local roll = math.random() * total
	for _, entry in egg.pets do
		roll -= entry.weight
		if roll <= 0 then
			return entry.id
		end
	end
	return egg.pets[#egg.pets].id
end

-- Chance in Prozent (für die Anzeige am Ei)
function Pets.Chance(eggId: string, petId: string): number
	local egg = Pets.Eggs[eggId]
	if not egg then
		return 0
	end
	local total, weight = 0, 0
	for _, entry in egg.pets do
		total += entry.weight
		if entry.id == petId then
			weight = entry.weight
		end
	end
	return if total > 0 then weight / total * 100 else 0
end

-- Gesamtstärke der ausgerüsteten Pets
-- Goldene Pets: 3 gleiche (nicht goldene) Pets verschmelzen zu einem goldenen
Pets.FuseCount = 3
Pets.GoldenMultiplier = 3.5
-- Toxin für jedes neu entdeckte Pet im Index (golden zählt extra)
Pets.IndexReward = 1

-- Stärke eines eigenen Pets (owned = { id, golden? })
function Pets.PowerOf(owned: any): number
	local pet = owned and Pets.List[owned.id]
	if not pet then
		return 0
	end
	return math.floor(pet.power * (if owned.golden then Pets.GoldenMultiplier else 1) + 0.5)
end

-- Schlüssel im Pet-Index (golden extra)
function Pets.IndexKey(petId: string, golden: boolean?): string
	return if golden then petId .. "_gold" else petId
end

-- Gesamtstärke der ausgerüsteten Pets
function Pets.EquippedPower(petsData: any): number
	local power = 0
	if type(petsData) ~= "table" then
		return 0
	end
	for _, uid in petsData.equipped or {} do
		local owned = petsData.list and petsData.list[uid]
		power += Pets.PowerOf(owned)
	end
	return power
end

-- Wie viele goldene Pets lassen sich gerade verschmelzen? (petId -> Anzahl möglicher Verschmelzungen)
function Pets.FusionOptions(petsData: any): { [string]: number }
	local counts: { [string]: number } = {}
	for _, owned in (petsData and petsData.list) or {} do
		if not owned.golden then
			counts[owned.id] = (counts[owned.id] or 0) + 1
		end
	end
	local options = {}
	for petId, count in counts do
		if count >= Pets.FuseCount then
			options[petId] = count // Pets.FuseCount
		end
	end
	return options
end

return Pets
