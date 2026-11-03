--[[
	Zombie-Café – Installer Teil 2 von 17
	Erzeugt von tools/build_installer.py – nicht von Hand bearbeiten.

	So geht's:
	  1. Roblox Studio: Reiter "Ansicht" (View) -> "Befehlsleiste" (Command Bar) einblenden
	  2. Den GESAMTEN Inhalt dieser Datei in die Befehlsleiste einfügen und Enter drücken
	  3. Im Output erscheint "[Installer] Teil 2/17 fertig"
	  4. Mit dem nächsten Teil weitermachen (Reihenfolge ist egal, aber alle Teile ausführen)

	Bestehende Skripte gleichen Namens werden ÜBERSCHRIEBEN.
	Enthaltene Skripte: Levels, Monetization, Music, Pets, Quests, Raids, Recipes, Social, Sounds, Stoves, Tutorial, UIIcons, Upgrades
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")
local _, recording = pcall(function()
	return ChangeHistoryService:TryBeginRecording("ZombieCafe Installer Teil 2")
end)
local installed = 0
local failed = 0

local function ensureFolder(parent, name)
	local child = parent:FindFirstChild(name)
	if not child then
		child = Instance.new("Folder")
		child.Name = name
		child.Parent = parent
	end
	return child
end

local function install(serviceName, folders, name, className, source)
	local parent = game:GetService(serviceName)
	for _, folderName in ipairs(folders) do
		parent = ensureFolder(parent, folderName)
	end
	local scriptObject = parent:FindFirstChild(name)
	if scriptObject and scriptObject.ClassName ~= className then
		scriptObject:Destroy()
		scriptObject = nil
	end
	if not scriptObject then
		scriptObject = Instance.new(className)
		scriptObject.Name = name
		scriptObject.Parent = parent
	end
	local ok = pcall(function()
		scriptObject.Source = source
	end)
	if not ok then
		-- Bei aktivem "Collaborative Editing" muss der Quelltext so gesetzt werden
		ok = pcall(function()
			ScriptEditorService:UpdateSourceAsync(scriptObject, function()
				return source
			end)
		end)
	end
	if ok then
		installed += 1
	else
		failed += 1
		warn("[Installer] Konnte " .. scriptObject:GetFullName() .. " nicht schreiben")
	end
end

install("ReplicatedStorage", {"Shared", "Configs"}, "Levels", "ModuleScript", [=[
--!strict
--[[
	Levels  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Levels

	XP-Kurve und Level-Belohnungen. "xp" in den Spielerdaten ist der Fortschritt
	innerhalb des aktuellen Levels (wird beim Aufstieg zurückgesetzt).
	Freischaltungen (Rezepte, Herde, Erweiterungen) kommen in Phase 6 dazu.
]]

export type Reward = { cash: number, toxin: number }

local Levels = {}

Levels.MaxLevel = 60
Levels.BaseXP = 70 -- XP für Level 1 -> 2 (nach Test gesenkt: schneller leveln)
Levels.Exponent = 1.38 -- Steilheit der Kurve (vorher 1.45)
Levels.FastLevels = 10 -- bis zu diesem Level gibt es den Einsteiger-Bonus
Levels.FastStart = 0.4 -- Level 1 braucht nur 40 % der normalen XP

-- Standard-Belohnung pro Aufstieg
Levels.DefaultReward = { cash = 250, toxin = 2 } :: Reward

-- Abweichende Belohnungen für besondere Level
Levels.Rewards = {
	[5] = { cash = 1000, toxin = 5 },
	[10] = { cash = 2500, toxin = 10 },
	[20] = { cash = 7500, toxin = 15 },
	[30] = { cash = 15000, toxin = 20 },
	[40] = { cash = 30000, toxin = 25 },
	[50] = { cash = 60000, toxin = 30 },
	[60] = { cash = 100000, toxin = 50 },
} :: { [number]: Reward }

-- XP, die man braucht, um von `level` auf `level + 1` zu kommen (auf 10er gerundet)
function Levels.GetXPForNextLevel(level: number): number
	if level >= Levels.MaxLevel then
		return math.huge
	end
	-- Einstieg: die ersten 10 Level gehen deutlich schneller (Level 1 nur 40 % der XP,
	-- dann langsam steigend bis 100 % ab Level 10) – damit neue Spieler schnell Neues freischalten
	local early = if level < Levels.FastLevels then Levels.FastStart + (1 - Levels.FastStart) * (level - 1) / (Levels.FastLevels - 1) else 1
	return math.max(10, math.floor(Levels.BaseXP * level ^ Levels.Exponent * early / 10 + 0.5) * 10)
end

-- Belohnung beim Erreichen von `level`
function Levels.GetReward(level: number): Reward
	return Levels.Rewards[level] or Levels.DefaultReward
end

return Levels
]=])

install("ReplicatedStorage", {"Shared", "Configs"}, "Monetization", "ModuleScript", [=[
--!strict
--[[
	Monetization  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Monetization

	Robux-Angebote. Die IDs bekommst du im Creator Dashboard:
	  Spiel -> Monetarisierung -> Gamepässe bzw. Entwicklerprodukte -> erstellen -> ID kopieren.
	id = 0 bedeutet: noch nicht eingerichtet (wird im Shop als "Bald verfügbar" angezeigt).

	Gamepässe (einmal kaufen, für immer):
	  doubleCash  Gäste zahlen das Doppelte
	  extraSlots  +ExtraZombieSlots Zombie-Plätze
	  vipZombie   exklusiver Vampir-Zombie (ZombieStats.Specials.Vampire)
	  fastCook    alle Herde kochen schneller (FastCookMultiplier)
	  vip         VIP-Goldgrill
	  tripleHatch 3 Eier auf einmal öffnen
	  lucky       dauerhaft Ei-Glück (ein zusätzlicher Wurf, der beste zählt)
	  petSlots    +PetSlotsBonus ausgerüstete Pets

	Entwicklerprodukte (beliebig oft kaufbar): toxin = Toxin-Menge, cashLevels = Cash wie
	so viele Auftrags-Belohnungen (wächst mit dem Level, siehe Quests.LevelCash)

	Fair bleiben: nichts davon ist nötig, um weiterzukommen.
]]

export type Pass = { key: string, id: number, name: string, icon: string, description: string, robux: number, order: number }
export type Product = { key: string, id: number, name: string, icon: string, description: string, robux: number, order: number, toxin: number?, cashLevels: number?, boost: string?, eventPremium: boolean?, eventPlus: boolean?, storeHidden: boolean? }

local Monetization = {}

Monetization.ExtraZombieSlots = 3
Monetization.FastCookMultiplier = 0.8
Monetization.PetSlotsBonus = 2
Monetization.TripleHatchCount = 3

Monetization.GamePasses = {
	doubleCash = { id = 0, name = "Doppeltes Cash", icon = "💰", description = "Alle Gäste zahlen für immer das Doppelte.", robux = 299, order = 1 },
	fastCook = { id = 0, name = "Turbo-Küche", icon = "⚡", description = "Alle Herde kochen 20 % schneller.", robux = 199, order = 2 },
	extraSlots = { id = 0, name = "Zombie-Hotel", icon = "🏨", description = "+3 Plätze für Zombie-Mitarbeiter.", robux = 149, order = 3 },
	vipZombie = { id = 0, name = "Graf Knoblauch", icon = "🧛", description = "Exklusiver Vampir-Zombie mit Top-Werten.", robux = 99, order = 4 },
	vip = { id = 0, name = "VIP", icon = "👑", description = "Schaltet den VIP-Goldgrill frei: ab Level 1, so stark wie ein Herd von Level 11.", robux = 249, order = 0 },
	-- Ei-Pässe (wie bei Pet-Simulator)
	tripleHatch = { id = 0, name = "3× Öffnen", icon = "🥚", description = "Öffne immer 3 Eier auf einmal (kostet 3× den Ei-Preis).", robux = 199, order = 5 },
	lucky = { id = 0, name = "Glückspilz", icon = "🍀", description = "Für immer mehr Glück beim Ei-Öffnen – stapelt sich mit dem Glücks-Boost.", robux = 249, order = 6 },
	petSlots = { id = 0, name = "Pet-Rudel", icon = "🐾", description = "+2 Pets gleichzeitig ausrüsten (sammeln mehr Zutaten).", robux = 149, order = 7 },
} :: { [string]: any }

Monetization.Products = {
	toxinSmall = { id = 0, name = "Toxin-Fläschchen", icon = "🧪", description = "25 Toxin", robux = 25, toxin = 25, order = 1 },
	toxinMedium = { id = 0, name = "Toxin-Kanister", icon = "🛢️", description = "150 Toxin", robux = 99, toxin = 150, order = 2 },
	toxinLarge = { id = 0, name = "Toxin-Fass", icon = "☢️", description = "500 Toxin", robux = 249, toxin = 500, order = 3 },
	cashCase = { id = 0, name = "Geldkoffer", icon = "💼", description = "Cash für 20 Aufträge (wächst mit deinem Level)", robux = 49, cashLevels = 20, order = 4 },
	-- Server-Boosts (Configs/Social): gelten 15 Minuten für ALLE Spieler auf dem Server
	boostIngredients = { id = 0, name = "Zutaten-Boost für alle", icon = "🧺", description = "15 Min. doppelte Zutaten für den ganzen Server", robux = 49, boost = "ingredients", order = 5 },
	boostCash = { id = 0, name = "Cash-Boost für alle", icon = "💰", description = "15 Min. doppeltes Cash für den ganzen Server", robux = 79, boost = "cash", order = 6 },
	boostLuck = { id = 0, name = "Glücks-Boost für alle", icon = "🍀", description = "15 Min. Ei-Glück für den ganzen Server", robux = 49, boost = "luck", order = 7 },
	-- Event-Pass (Configs/EventPass): Premium-Spur des aktuellen Events. Wird nur im 🎃-Fenster angeboten.
	eventPremium = { id = 0, name = "Kürbis-Pass Premium", icon = "👑", description = "Premium-Reihe im Kürbis-Pass + mehr Kürbiskerne", robux = 199, eventPremium = true, storeHidden = true, order = 20 },
	eventPremiumPlus = { id = 0, name = "Kürbis-Pass Premium+", icon = "💎", description = "Premium- UND Premium+-Reihe (bester Herd, 3. Café-Gast) + noch mehr Kürbiskerne", robux = 449, eventPremium = true, eventPlus = true, storeHidden = true, order = 21 },
} :: { [string]: any }

for key, pass in Monetization.GamePasses do
	pass.key = key
end
for key, product in Monetization.Products do
	product.key = key
end

local function sorted(source: { [string]: any }): { any }
	local list = {}
	for _, entry in source do
		table.insert(list, entry)
	end
	table.sort(list, function(a, b)
		return a.order < b.order
	end)
	return list
end

function Monetization.SortedPasses(): { Pass }
	return sorted(Monetization.GamePasses)
end

function Monetization.SortedProducts(): { Product }
	return sorted(Monetization.Products)
end

function Monetization.ProductById(id: number): Product?
	for _, product in Monetization.Products do
		if product.id ~= 0 and product.id == id then
			return product
		end
	end
	return nil
end

function Monetization.PassById(id: number): Pass?
	for _, pass in Monetization.GamePasses do
		if pass.id ~= 0 and pass.id == id then
			return pass
		end
	end
	return nil
end

return Monetization
]=])

install("ReplicatedStorage", {"Shared", "Configs"}, "Music", "ModuleScript", [=[
--!strict
--[[
	Music  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Music

	Hintergrundmusik. Tracks als "rbxassetid://<Id>" eintragen – z. B. lizenzfreie Musik aus dem
	Creator Store (Toolbox -> Audio -> Musik, die von Roblox selbst hochgeladen wurde, darf jedes
	Spiel benutzen). Leer = keine Musik. Die Tracks laufen nacheinander in Schleife.
	Spieler können die Musik oben links mit 🔊/🔇 ausschalten.
]]

local Music = {}

Music.Tracks = {
	-- "rbxassetid://1234567890",
} :: { string }

Music.Volume = 0.25

return Music
]=])

install("ReplicatedStorage", {"Shared", "Configs"}, "Pets", "ModuleScript", [=[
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
]=])

install("ReplicatedStorage", {"Shared", "Configs"}, "Quests", "ModuleScript", [=[
--!strict
--[[
	Quests  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Quests

	Tägliche und wöchentliche Aufträge. Jeden Tag (UTC) gibt es DailyCount neue Tagesaufträge,
	jeden Montag WeeklyCount neue Wochenaufträge. Ziel und Belohnung wachsen mit dem Café-Level.

	Vorlage:
	  event       Spiel-Ereignis, das zählt (siehe GameEvents auf dem Server):
	              "cook" (Gericht abgeholt), "serve" (Gast bedient), "earn" (Cash verdient),
	              "infect", "raidWin", "wish" (Wunschgericht erfüllt), "vip" (VIP bedient),
	              "buyItem" (Möbel gekauft), "upgradeRecipe", "gather" (Zutaten), "hatch" (Ei)
	  text        Anzeige, %s = Ziel
	  daily/weekly { min, max } Ziel (fehlt = nicht in dieser Liste)
	  minLevel    ab welchem Café-Level die Vorlage vorkommt
	  scaleGoal   Ziel wächst mit dem Level (für "earn")
]]

export type Template = {
	id: string,
	event: string,
	text: string,
	icon: string,
	daily: { number }?,
	weekly: { number }?,
	minLevel: number,
	scaleGoal: boolean?,
}

local Quests = {}

Quests.DailyCount = 3
Quests.WeeklyCount = 3

Quests.Templates = {
	{ id = "cook", event = "cook", text = "Hole %s Gerichte vom Herd", icon = "🍳", daily = { 8, 20 }, weekly = { 80, 150 }, minLevel = 1 },
	{ id = "serve", event = "serve", text = "Bediene %s Gäste", icon = "🍽️", daily = { 20, 50 }, weekly = { 200, 400 }, minLevel = 1 },
	{ id = "earn", event = "earn", text = "Verdiene %s Cash", icon = "💰", daily = { 4, 8 }, weekly = { 40, 70 }, minLevel = 1, scaleGoal = true },
	{ id = "gather", event = "gather", text = "Sammle %s Zutaten in der Zutaten-Welt", icon = "🧺", daily = { 60, 150 }, weekly = { 600, 1200 }, minLevel = 1 },
	{ id = "hatch", event = "hatch", text = "Öffne %s Eier", icon = "🥚", daily = { 1, 3 }, weekly = { 8, 15 }, minLevel = 1 },
	{ id = "buy", event = "buyItem", text = "Kaufe %s Einrichtungsgegenstände", icon = "🛒", daily = { 1, 3 }, weekly = { 5, 10 }, minLevel = 1 },
	{ id = "infect", event = "infect", text = "Infiziere %s Gäste", icon = "🧪", daily = { 1, 2 }, weekly = { 5, 10 }, minLevel = 3 },
	{ id = "vip", event = "vip", text = "Bediene %s VIP-Gäste", icon = "⭐", daily = { 1, 3 }, weekly = { 8, 15 }, minLevel = 3 },
	{ id = "raid", event = "raidWin", text = "Gewinne %s Überfälle", icon = "🗺️", daily = { 1, 3 }, weekly = { 8, 15 }, minLevel = 2 },
	{ id = "recipeUp", event = "upgradeRecipe", text = "Verbessere %s Rezepte", icon = "⬆️", weekly = { 2, 5 }, minLevel = 2 },
} :: { Template }

-- Belohnungs-Grundwert für ein Level (Cash)
function Quests.LevelCash(level: number): number
	return math.floor(200 * 1.12 ^ (math.max(1, level) - 1) / 10 + 0.5) * 10
end

-- Belohnung eines Auftrags
function Quests.Reward(kind: string, level: number): { cash: number, toxin: number }
	if kind == "weekly" then
		return { cash = Quests.LevelCash(level) * 8, toxin = 10 }
	end
	return { cash = Quests.LevelCash(level), toxin = 2 }
end

function Quests.GetTemplate(id: string): Template?
	for _, template in Quests.Templates do
		if template.id == id then
			return template
		end
	end
	return nil
end

-- Tages- und Wochennummer (UTC, Wochen beginnen montags)
function Quests.DayNumber(timestamp: number): number
	return timestamp // 86400
end

function Quests.WeekNumber(timestamp: number): number
	return (timestamp // 86400 + 3) // 7
end

-- Sekunden bis zum nächsten Tages-/Wochenwechsel
function Quests.SecondsUntilReset(kind: string, timestamp: number): number
	if kind == "weekly" then
		local nextWeek = Quests.WeekNumber(timestamp) + 1
		return (nextWeek * 7 - 3) * 86400 - timestamp
	end
	return (Quests.DayNumber(timestamp) + 1) * 86400 - timestamp
end

return Quests
]=])

install("ReplicatedStorage", {"Shared", "Configs"}, "Raids", "ModuleScript", [=[
--!strict
--[[
	Raids  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Raids

	NPC-Cafés auf der Weltkarte. Kampf (automatisch, serverseitig berechnet):
	  - Jede Runde greift jeder Zombie den ersten lebenden Verteidiger an, danach den Boss.
	  - Schaden = attack * DamagePerAttack * Zufall(0.8 .. 1.2)
	  - Verteidiger und Boss schlagen zurück: Schaden geht von der Energy des Zombies ab.
	  - Zombies mit 0 Energy fallen um. Sieg = Boss besiegt. Nach MaxRounds: Niederlage.

	Beute bei Sieg: rewards (Cash/Toxin), loot (gestohlene Gerichte -> Kühlschrank),
	mit unlockChance wird unlockRecipe dauerhaft freigeschaltet (sonst landet es als Gericht im Kühlschrank).
	map = Position auf der Weltkarte (0..1).
]]

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local Raids = {}

Raids.DamagePerAttack = 6
Raids.MaxRounds = 40
Raids.LossCooldownFactor = 0.25 -- nach Niederlage nur ein Viertel der Abklingzeit

local H = 3600

Raids.List = {
	{
		id = "fries",
		name = "Pommes-Pauls Imbiss",
		icon = "🍟",
		description = "Eine kleine Imbissbude. Perfekt für den ersten Überfall.",
		level = 2,
		slots = 3,
		cooldown = 2 * H,
		floor = rgb(240, 210, 120),
		wall = rgb(230, 90, 60),
		defender = { name = "Frittenjunge", hp = 60, attack = 2, count = 3, shirt = rgb(240, 200, 60), pants = rgb(200, 60, 40), hat = "Cap" },
		boss = { name = "Pommes-Paul", hp = 260, attack = 4, shirt = rgb(250, 250, 250), pants = rgb(200, 60, 40), hat = "ChefHat" },
		rewards = { cash = 800, toxin = 2 },
		loot = { { recipe = "worm_soup", chance = 0.7 }, { recipe = "mud_bun", chance = 0.5 } },
		unlockRecipe = "candy_eyes",
		unlockChance = 0.35,
		map = Vector2.new(0.14, 0.72),
	},
	{
		id = "cakes",
		name = "Café Kreischkuchen",
		icon = "🍰",
		description = "Tante Kreisch verteidigt ihre Torten mit dem Nudelholz.",
		level = 5,
		slots = 3,
		cooldown = 3 * H,
		floor = rgb(250, 220, 230),
		wall = rgb(230, 140, 180),
		defender = { name = "Konditor-Azubi", hp = 110, attack = 3, count = 3, shirt = rgb(250, 240, 245), pants = rgb(230, 140, 180), hat = "ChefHat" },
		boss = { name = "Tante Kreisch", hp = 600, attack = 6, shirt = rgb(200, 80, 140), pants = rgb(120, 60, 100), hat = "SunHat" },
		rewards = { cash = 2_000, toxin = 3 },
		loot = { { recipe = "brain_toast", chance = 0.7 }, { recipe = "eye_omelette", chance = 0.4 } },
		unlockRecipe = "candy_eyes",
		unlockChance = 0.5,
		map = Vector2.new(0.33, 0.45),
	},
	{
		id = "sushi",
		name = "Sushi-Samurai",
		icon = "🍣",
		description = "Schnelle Köche mit noch schnelleren Messern.",
		level = 8,
		slots = 4,
		cooldown = 4 * H,
		floor = rgb(220, 200, 160),
		wall = rgb(170, 40, 40),
		defender = { name = "Sushi-Lehrling", hp = 180, attack = 5, count = 4, shirt = rgb(240, 240, 240), pants = rgb(40, 40, 60), hat = "Headband" },
		boss = { name = "Meister Wasabi", hp = 1_200, attack = 9, shirt = rgb(60, 120, 60), pants = rgb(30, 30, 30), hat = "Headband" },
		rewards = { cash = 5_000, toxin = 5 },
		loot = { { recipe = "fried_fingers", chance = 0.6 }, { recipe = "stolen_sushi", chance = 0.5 } },
		unlockRecipe = "stolen_sushi",
		unlockChance = 0.3,
		map = Vector2.new(0.55, 0.7),
	},
	{
		id = "ranch",
		name = "Grill-Ranch Big Bob",
		icon = "🤠",
		description = "Big Bob grillt alles, was nicht schnell genug wegläuft.",
		level = 11,
		slots = 4,
		cooldown = 6 * H,
		floor = rgb(180, 130, 90),
		wall = rgb(120, 80, 50),
		defender = { name = "Cowboy-Koch", hp = 280, attack = 7, count = 4, shirt = rgb(200, 60, 50), pants = rgb(70, 90, 140), hat = "Cap" },
		boss = { name = "Big Bob", hp = 2_200, attack = 12, scale = 1.4, shirt = rgb(220, 200, 160), pants = rgb(70, 90, 140), hat = "Cap" },
		rewards = { cash = 10_000, toxin = 8 },
		loot = { { recipe = "rib_platter", chance = 0.6 }, { recipe = "ghost_chili", chance = 0.4 } },
		unlockRecipe = "ghost_chili",
		unlockChance = 0.3,
		map = Vector2.new(0.75, 0.42),
	},
	{
		id = "gourmet",
		name = "Le Gourmet Grauenhaft",
		icon = "🍷",
		description = "Feine Küche, feine Gäste, sehr feine Bodyguards.",
		level = 15,
		slots = 5,
		cooldown = 8 * H,
		floor = rgb(60, 50, 70),
		wall = rgb(140, 120, 70),
		defender = { name = "Oberkellner", hp = 400, attack = 9, count = 5, shirt = rgb(30, 30, 30), pants = rgb(30, 30, 30), hat = "Top" },
		boss = { name = "Chef Grauenhaft", hp = 3_800, attack = 15, shirt = rgb(250, 250, 250), pants = rgb(30, 30, 30), hat = "ChefHat" },
		rewards = { cash = 20_000, toxin = 12 },
		loot = { { recipe = "crypt_casserole", chance = 0.6 }, { recipe = "royal_brain", chance = 0.2 } },
		unlockRecipe = "royal_brain",
		unlockChance = 0.08,
		map = Vector2.new(0.86, 0.18),
	},
	{
		id = "castle",
		name = "Draculas Burg-Bistro",
		icon = "🦇",
		description = "Der Endgegner. Er mag kein Knoblauchbrot.",
		level = 20,
		slots = 6,
		cooldown = 12 * H,
		floor = rgb(80, 30, 40),
		wall = rgb(50, 40, 60),
		defender = { name = "Vampir-Diener", hp = 600, attack = 12, count = 5, shirt = rgb(80, 20, 30), pants = rgb(20, 20, 20), hat = "None" },
		boss = { name = "Graf Dracula", hp = 7_000, attack = 20, scale = 1.3, shirt = rgb(20, 20, 20), pants = rgb(20, 20, 20), hat = "Top" },
		rewards = { cash = 50_000, toxin = 25 },
		loot = { { recipe = "wedding_cake", chance = 0.5 }, { recipe = "royal_brain", chance = 0.5 } },
		unlockRecipe = "royal_brain",
		unlockChance = 0.2,
		map = Vector2.new(0.5, 0.15),
	},
} :: { any }

function Raids.Get(id: string): any
	for _, raid in Raids.List do
		if raid.id == id then
			return raid
		end
	end
	return nil
end

return Raids
]=])

install("ReplicatedStorage", {"Shared", "Configs"}, "Recipes", "ModuleScript", [=[
--!strict
--[[
	Recipes  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Recipes

	Alle Rezepte. Felder:
	  name, icon, book (Kochbuch-Reiter), stoveType (Configs/Stoves)
	  cost        Cash pro Kochvorgang
	  portions    Portionen pro Kochvorgang (+ Herd-Upgrade-Bonus)
	  sellPrice   Preis, den ein Gast pro Portion zahlt (ohne Trinkgeld)
	  cookTime    Sekunden
	  xp          XP beim Abholen
	  level       benötigtes Café-Level
	  source      "Level" (ab Level frei) | "Shop" (einmalig kaufen, unlockPrice)
	              | "Raid" / "Rare" (nur als Beute aus Überfällen)
	  toxinReward optional: Toxin beim Abholen (Toxin-Rezepte)
	  image       optional: eigenes Gericht-Bild ("rbxassetid://123"), ersetzt die Emoji-Darstellung.
	              Besser: StringValue in ReplicatedStorage/Assets/Dishes/<RezeptId> – den überschreibt
	              der Installer nie (z. B. Assets/Dishes/fried_fingers für die Kürbis-Pommes).

	Aussehen (Recipes.Dishes): Grund-Essen + Zombie-Zutat, die oben drauf liegt.
	Wird als flaches Bild auf Theke, Tablett und Tisch gezeigt (wie im Original).

	Balancing: Werte werden aus Level und Kochzeit berechnet (Recipes.Economy, siehe unten).
	Gewinn = portions * sellPrice - cost.

	Verbrennen: Nach dem Fertigwerden bleibt ein Gericht FreshTime Sekunden frisch:
	  FreshTime = clamp(cookTime * FreshRatio, MinFreshTime, MaxFreshTime)
	              * Herd-Typ.freshMultiplier * Upgrade.freshMultiplier
]]

export type Recipe = {
	id: string,
	name: string,
	icon: string,
	book: string,
	stoveType: string,
	cost: number,
	portions: number,
	sellPrice: number,
	cookTime: number,
	xp: number,
	level: number,
	source: string,
	unlockPrice: number?,
	toxinReward: number?,
	dish: { base: string, top: string? }, -- Aussehen: Grund-Essen + Zombie-Zutat
	image: string?, -- optional: eigenes Bild (rbxassetid://...) statt der Emojis
	event: string?, -- nur Event-Rezepte: Id aus Configs/Events
	eventRoom: boolean?, -- Event-Raum-Gericht (Configs/EventPass): im Café erst nach Freischaltung im Pass
	ingredients: { [string]: number }, -- Zutaten pro Kochvorgang (Configs/Ingredients)
}

local Events = require(script.Parent.Events)
local Ingredients = require(script.Parent.Ingredients)

local Recipes = {}

Recipes.FreshRatio = 0.75

-- Rezept-Stufen: Jedes Rezept lässt sich mit Cash von Stufe 1 bis MaxRecipeLevel verbessern.
-- Jede Stufe bringt +LevelPortionBonus Portionen (mindestens +1) – also mehr Einnahmen pro Kochvorgang.
Recipes.MaxRecipeLevel = 5
Recipes.LevelPortionBonus = 0.2
Recipes.LevelPriceBonus = 0.15 -- jede Stufe: Gäste zahlen +15 % pro Portion (Stufe 5 = +60 %)
Recipes.LevelTimeBonus = 0.08 -- jede Stufe: 8 % kürzere Kochzeit (Stufe 5 = −32 %)
-- Upgrade-Kosten = Kochkosten * Faktor (Index = aktuelle Stufe: 1->2, 2->3, 3->4, 4->5)
Recipes.UpgradeCostFactor = { 15, 40, 100, 250 }

-- Größe der Gericht-Bilder in Studs (ein Grid-Feld ist 4 Studs breit)
Recipes.SpriteSizes = {
	Counter = 2.2, -- auf der Theke
	Tray = 1.8, -- auf dem Tablett des Kellners
	Table = 2.0, -- auf dem Tisch vor dem Gast
}
Recipes.MinFreshTime = 120
Recipes.MaxFreshTime = 6 * 3600

Recipes.Books = {
	{ id = "Basics", name = "Grundkochbuch", icon = "📗", stoveType = "Basic" },
	{ id = "Grill", name = "Grillmeister", icon = "📕", stoveType = "Grill" },
	{ id = "Fried", name = "Frittier-Fibel", icon = "📙", stoveType = "Fryer" },
	{ id = "Bakery", name = "Moder-Bäckerei", icon = "📘", stoveType = "Oven" },
	{ id = "Witch", name = "Hexenküche", icon = "📓", stoveType = "Cauldron" },
	{ id = "Wok", name = "Wok-Wahnsinn", icon = "🥡", stoveType = "Wok" },
	{ id = "Smoker", name = "Räucher-Rezepte", icon = "💨", stoveType = "Smoker" },
	{ id = "Ice", name = "Eiskalte Desserts", icon = "🍦", stoveType = "IceCream" },
	{ id = "Lab", name = "Labor-Formeln", icon = "🧪", stoveType = "Lab" },
	{ id = "Event", name = "Event", icon = "🎉" },
	{ id = "Loot", name = "Beute", icon = "🎁" },
}

---------------------------------------------------------------------
-- Rezeptliste. Werte werden aus Level und Kochzeit berechnet (siehe Recipes.Economy),
-- damit alle Rezepte zueinander passen:
--   Preis pro Portion  = BasePrice * (1 + LinearGrowth*(Level-1)) * PriceGrowth^(Level-1) * (1 + TimeBonus * ln(1 + Zeit/60))
--   Portionen          = BasePortions + PortionCurve * ln(1 + Zeit/30)
--   Kochkosten         = CostShare des Verkaufswerts
--   XP                 = Zeit/20 * (1 + 0.1 * (Level-1))
-- Kurze Rezepte sind für aktives Spielen, lange (30 min+) für Pausen und offline.
---------------------------------------------------------------------
Recipes.Economy = {
	BasePrice = 5,
	LinearGrowth = 0.5, -- +50 % Grundpreis pro Level (spürbarer Sprung schon am Anfang)
	PriceGrowth = 1.09, -- dazu leicht exponentiell
	TimeBonus = 0.4, -- vorher 0.25: längere Gerichte lohnen sich pro Portion mehr
	-- Portionen nach Test um ein Drittel gesenkt (18 -> 12, also -33 %): 10 -> 6,7 und 8 -> 5,3
	BasePortions = 10 * 2 / 3, -- Portionen eines ganz kurzen Rezepts
	PortionCurve = 8 * 2 / 3, -- + so viel * ln(1 + Zeit/30)
	CostShare = 0.4,
}

-- { id, Name, Kochbuch, Level, Kochzeit (s), Grund-Essen, Zombie-Zutat, Extras }
-- Extras: source ("Shop"/"Raid"/"Rare"), unlockPrice, toxinReward, valueLevel (Preis-Level für Beute)
local S = 1
local M = 60
local H = 3600
local LIST: { { any } } = {
	-- Grundkochbuch (Herd)
	{ "mud_bun", "Matschbrötchen", "Basics", 1, 15 * S, "🍔", "🐛" },
	{ "worm_soup", "Wurmsuppe", "Basics", 1, 30 * S, "🍜", "🐛" },
	{ "brain_toast", "Glibber-Toast", "Basics", 2, 45 * S, "🍞", "💚" },
	{ "eye_omelette", "Mondschein-Omelett", "Basics", 4, 60 * S, "🍳", "🌙" },
	{ "grave_stew", "Friedhofs-Eintopf", "Basics", 6, 2 * M, "🍲", "🕯️" },
	{ "slow_roast", "Moder-Braten", "Basics", 10, 8 * M, "🍖", "🕷️" },
	{ "night_goulash", "Nachtschicht-Gulasch", "Basics", 14, 20 * M, "🥘", "🦇" },
	{ "pumpkin_pancakes", "Kürbis-Pfannkuchen", "Basics", 20, 6 * M, "🥞", "🎃" },
	{ "swamp_risotto", "Sumpf-Risotto", "Basics", 26, 12 * M, "🍚", "🐸" },
	{ "midnight_pasta", "Mitternachts-Pasta", "Basics", 33, 10 * M, "🍝", "🌙" },
	{ "graveyard_feast", "Friedhofs-Festmahl", "Basics", 44, 45 * M, "🍱", "🎃" },

	-- Grillmeister (Grill)
	{ "bone_skewer", "Knochenspieß", "Grill", 3, 30 * S, "🍢", "🦴" },
	{ "finger_sausage", "Grusel-Würstchen", "Grill", 5, 1 * M, "🌭", "🦇" },
	{ "spider_burger", "Spinnen-Burger", "Grill", 8, 2 * M, "🍔", "🕷️" },
	{ "rib_platter", "Rippchen-Platte", "Grill", 11, 4 * M, "🍖", "🦴" },
	{ "swamp_steak", "Sumpf-Steak", "Grill", 19, 5 * M, "🥩", "🐸" },
	{ "volcano_ribs", "Vulkan-Rippchen", "Grill", 27, 10 * M, "🍖", "🌋" },
	{ "dragon_kebab", "Drachen-Spieß", "Grill", 37, 15 * M, "🍢", "🐉" },
	{ "star_bbq", "Sternen-Grillteller", "Grill", 48, 30 * M, "🍖", "⭐" },

	-- Frittier-Fibel (Fritteuse)
	{ "fried_fingers", "Kürbis-Pommes", "Fried", 5, 45 * S, "🍟", "🎃" },
	{ "ghost_nuggets", "Gespenster-Nuggets", "Fried", 7, 90 * S, "🍗", "👻" },
	{ "ear_donuts", "Fledermaus-Donuts", "Fried", 9, 150 * S, "🍩", "🦇" },
	{ "bat_wings", "Fledermaus-Flügel", "Fried", 13, 5 * M, "🍗", "🦇" },
	{ "slime_rings", "Schleim-Ringe", "Fried", 21, 4 * M, "🍩", "🦠" },
	{ "toad_fries", "Kröten-Pommes", "Fried", 30, 8 * M, "🍟", "🐸" },
	{ "shadow_tempura", "Schatten-Tempura", "Fried", 38, 15 * M, "🍤", "🌑" },

	-- Moder-Bäckerei (Ofen)
	{ "maggot_pie", "Gummiwurm-Kuchen", "Bakery", 8, 2 * M, "🥧", "🐛" },
	{ "crypt_casserole", "Gruft-Auflauf", "Bakery", 11, 5 * M, "🍛", "🕯️" },
	{ "moss_pizza", "Moos-Pizza", "Bakery", 16, 4 * M, "🍕", "🍄" },
	{ "wedding_cake", "Zombie-Hochzeitstorte", "Bakery", 18, 1 * H, "🎂", "💍" },
	{ "coffin_bread", "Sargbrot", "Bakery", 24, 8 * M, "🥖", "⚰️" },
	{ "cobweb_pie", "Spinnweben-Torte", "Bakery", 31, 20 * M, "🥧", "🕸️" },
	{ "moon_cake", "Mondkuchen", "Bakery", 41, 40 * M, "🎂", "🌙" },
	{ "eternal_lasagna", "Ewige Lasagne", "Bakery", 49, 2 * H, "🥘", "🔥" },

	-- Hexenküche (Kessel) – teils mit Toxin
	{ "slime_soup", "Grüne Glibbersuppe", "Witch", 12, 3 * M, "🥣", "🦠", { toxinReward = 1 } },
	{ "toxic_brew", "Toxischer Sud", "Witch", 15, 30 * M, "🧪", "💚", { toxinReward = 5 } },
	{ "frog_soup", "Froschsuppe", "Witch", 17, 5 * M, "🍲", "🐸" },
	{ "witch_tea", "Hexentee", "Witch", 25, 6 * M, "🍵", "🧹", { toxinReward = 1 } },
	{ "ghost_broth", "Geisterbrühe", "Witch", 32, 15 * M, "🥣", "👻" },
	{ "soul_stew", "Seelen-Eintopf", "Witch", 43, 1 * H, "🍲", "✨", { toxinReward = 8 } },

	-- Wok-Wahnsinn (Wok)
	{ "noodle_worms", "Wurm-Nudeln", "Wok", 16, 1 * M, "🍜", "🐛" },
	{ "bat_chowmein", "Fledermaus-Chow-Mein", "Wok", 20, 3 * M, "🍝", "🦇" },
	{ "fire_rice", "Feuerreis", "Wok", 26, 7 * M, "🍚", "🔥" },
	{ "dragon_noodles", "Drachen-Nudeln", "Wok", 34, 12 * M, "🍜", "🐉" },
	{ "phantom_dumplings", "Phantom-Teigtaschen", "Wok", 44, 25 * M, "🥟", "👻" },

	-- Räucher-Rezepte (Räucherkammer)
	{ "smoked_bones", "Räucher-Keulen", "Smoker", 22, 6 * M, "🍗", "💨" },
	{ "bog_ham", "Moor-Schinken", "Smoker", 27, 10 * M, "🥓", "🐸" },
	{ "crypt_jerky", "Gruft-Jerky", "Smoker", 35, 20 * M, "🥩", "🕯️" },
	{ "thunder_brisket", "Gewitter-Brisket", "Smoker", 45, 45 * M, "🥩", "⚡" },

	-- Eiskalte Desserts (Eis-Sarg)
	{ "brain_freeze", "Gänsehaut-Eis", "Ice", 28, 2 * M, "🍦", "❄️" },
	{ "slime_sorbet", "Schleim-Sorbet", "Ice", 33, 6 * M, "🍧", "🦠" },
	{ "eyeball_sundae", "Sternen-Becher", "Ice", 39, 12 * M, "🍨", "⭐" },
	{ "polar_night_cake", "Polarnacht-Torte", "Ice", 46, 40 * M, "🎂", "❄️" },

	-- Labor-Formeln (Labor)
	{ "glow_jelly", "Leucht-Wackelpudding", "Lab", 36, 5 * M, "🍮", "⚡", { toxinReward = 2 } },
	{ "clone_cupcakes", "Klon-Cupcakes", "Lab", 42, 15 * M, "🧁", "🧪" },
	{ "zombie_elixir", "Zombie-Elixier", "Lab", 50, 30 * M, "🧪", "👑", { toxinReward = 15 } },
	{ "time_soup", "Zeitreise-Suppe", "Lab", 47, 1 * H, "🥣", "⏳", { toxinReward = 10 } },

	-- Erweiterung: mehr Gerichte in jedem Kochbuch
	{ "moss_porridge", "Moos-Porridge", "Basics", 3, 1 * M, "🥣", "🌿" },
	{ "spider_spaghetti", "Spinnen-Spaghetti", "Basics", 8, 4 * M, "🍝", "🕷️" },
	{ "grave_quiche", "Grab-Quiche", "Basics", 17, 8 * M, "🥧", "🕯️" },
	{ "zombie_burrito", "Zombie-Burrito", "Basics", 23, 6 * M, "🌯", "🧟" },
	{ "witching_stew", "Geisterstunden-Eintopf", "Basics", 38, 25 * M, "🍲", "🌙" },

	{ "smoky_corn", "Rauch-Maiskolben", "Grill", 7, 90 * S, "🌽", "💨" },
	{ "bat_burger", "Fledermaus-Burger", "Grill", 15, 4 * M, "🍔", "🦇" },
	{ "lava_sausage", "Lava-Würstchen", "Grill", 31, 8 * M, "🌭", "🔥" },
	{ "skull_steak", "Grusel-Steak", "Grill", 42, 20 * M, "🥩", "🦇" },

	{ "eyeball_croquettes", "Kürbis-Kroketten", "Fried", 10, 2 * M, "🍤", "🎃" },
	{ "worm_churros", "Wurm-Churros", "Fried", 17, 4 * M, "🥖", "🐛" },
	{ "ghost_fries", "Geister-Pommes", "Fried", 26, 6 * M, "🍟", "👻" },
	{ "dragon_donuts", "Drachen-Donuts", "Fried", 45, 20 * M, "🍩", "🐉" },

	{ "mummy_rolls", "Mumien-Hörnchen", "Bakery", 9, 3 * M, "🥐", "🕸️" },
	{ "pumpkin_pie", "Gruselkürbis-Kuchen", "Bakery", 14, 6 * M, "🥧", "🎃" },
	{ "tombstone_cookies", "Grabstein-Kekse", "Bakery", 28, 10 * M, "🍪", "⚰️" },
	{ "dark_forest_cake", "Finsterwald-Torte", "Bakery", 36, 30 * M, "🍰", "🦇" },

	{ "bubble_broth", "Blubber-Brühe", "Witch", 13, 2 * M, "🥣", "💧" },
	{ "toad_tea", "Kröten-Tee", "Witch", 19, 4 * M, "🍵", "🐸" },
	{ "witch_cocoa", "Hexen-Kakao", "Witch", 29, 8 * M, "☕", "🧹" },
	{ "nightshade_soup", "Nachtschatten-Suppe", "Witch", 37, 20 * M, "🍲", "🌙", { toxinReward = 2 } },
	{ "potion_of_ages", "Trank der Ewigkeit", "Witch", 47, 90 * M, "🧪", "✨", { toxinReward = 12 } },

	{ "bat_fried_noodles", "Fledermaus-Bratnudeln", "Wok", 18, 2 * M, "🍜", "🦇" },
	{ "slime_dumplings", "Schleim-Teigtaschen", "Wok", 24, 5 * M, "🥟", "🦠" },
	{ "spooky_ramen", "Grusel-Ramen", "Wok", 30, 9 * M, "🍜", "👻" },
	{ "thunder_wok", "Donner-Wok", "Wok", 40, 18 * M, "🍛", "⚡" },

	{ "smoked_mushrooms", "Räucher-Pilze", "Smoker", 23, 3 * M, "🍄", "💨" },
	{ "smoked_eel", "Räucher-Aal", "Smoker", 25, 7 * M, "🐟", "💨" },
	{ "bone_bacon", "Grusel-Speck", "Smoker", 30, 12 * M, "🥓", "🦇" },
	{ "midnight_ribs", "Mitternachts-Rippchen", "Smoker", 40, 30 * M, "🍖", "🌙" },
	{ "ancient_jerky", "Uralt-Jerky", "Smoker", 49, 90 * M, "🥩", "⏳" },

	{ "frozen_eyeballs", "Gefrorene Glibberkugeln", "Ice", 29, 3 * M, "🍧", "💚" },
	{ "snowman_shake", "Schneemann-Shake", "Ice", 31, 5 * M, "🥤", "⛄" },
	{ "frost_parfait", "Frost-Parfait", "Ice", 35, 9 * M, "🍨", "❄️" },
	{ "ghost_gelato", "Geister-Gelato", "Ice", 42, 15 * M, "🍦", "👻" },
	{ "eternal_ice_cake", "Ewige Eistorte", "Ice", 50, 2 * H, "🎂", "🧊" },

	{ "bubbling_flask", "Blubber-Flasche", "Lab", 37, 4 * M, "🧪", "💧", { toxinReward = 1 } },
	{ "atomic_burger", "Atom-Burger", "Lab", 39, 8 * M, "🍔", "☢️" },
	{ "robot_cookies", "Roboter-Kekse", "Lab", 41, 12 * M, "🍪", "🤖" },
	{ "brain_jelly", "Wackel-Gelee", "Lab", 44, 20 * M, "🍮", "💚" },
	{ "mutant_pizza", "Mutanten-Pizza", "Lab", 48, 40 * M, "🍕", "☣️" },

	-- Event-Rezepte (nur während des Events kochbar, auf jedem normalen Herd)
	{ "pumpkin_soup", "Kürbis-Grusel-Suppe", "Event", 1, 1 * M, "🍲", "🎃", { source = "Event", event = "halloween", stoveType = "Basic", valueLevel = 10 } },
	{ "candy_cake", "Süßes-oder-Saures-Torte", "Event", 1, 5 * M, "🎂", "🍬", { source = "Event", event = "halloween", stoveType = "Basic", valueLevel = 16 } },
	{ "gingerbread_zombie", "Lebkuchen-Zombie", "Event", 1, 1 * M, "🍪", "🧟", { source = "Event", event = "christmas", stoveType = "Basic", valueLevel = 10 } },
	{ "frost_punch", "Frost-Punsch", "Event", 1, 5 * M, "🍹", "❄️", { source = "Event", event = "christmas", stoveType = "Basic", valueLevel = 16 } },
	{ "blossom_salad", "Blüten-Salat", "Event", 1, 1 * M, "🥗", "🌸", { source = "Event", event = "spring", stoveType = "Basic", valueLevel = 10 } },
	{ "surprise_egg", "Überraschungs-Ei", "Event", 1, 5 * M, "🥚", "🐛", { source = "Event", event = "spring", stoveType = "Basic", valueLevel = 16 } },
	{ "lava_icecream", "Lava-Eis", "Event", 1, 1 * M, "🍦", "🔥", { source = "Event", event = "summer", stoveType = "Basic", valueLevel = 10 } },
	{ "beach_burger", "Strand-Burger", "Event", 1, 5 * M, "🍔", "🦀", { source = "Event", event = "summer", stoveType = "Basic", valueLevel = 16 } },

	-- 🎃 Kürbis-Fest (Configs/EventPass): im Event-Raum kochbar, im Kürbis-Pass dauerhaft fürs Café
	-- freischaltbar. Stehen im Kochbuch des passenden Herds (gesperrt, bis freigeschaltet).
	{ "ev_muffins", "Kürbis-Muffins", "Basics", 3, 30 * S, "🧁", "🎃", { source = "Event", event = "pumpkin", eventRoom = true, valueLevel = 12 } },
	{ "ev_bread", "Kürbis-Gruselbrot", "Basics", 6, 5 * M, "🍞", "🎃", { source = "Event", event = "pumpkin", eventRoom = true, valueLevel = 16 } },
	{ "ev_fries", "Kürbis-Pommes", "Fried", 10, 1 * M, "🍟", "🎃", { source = "Event", event = "pumpkin", eventRoom = true, valueLevel = 12 } },
	{ "ev_donuts", "Kürbis-Krapfen", "Fried", 17, 10 * M, "🍩", "🎃", { source = "Event", event = "pumpkin", eventRoom = true, valueLevel = 18 } },
	{ "ev_soup", "Kürbis-Cremesuppe", "Witch", 13, 2 * M, "🍲", "🎃", { source = "Event", event = "pumpkin", eventRoom = true, valueLevel = 14 } },
	{ "ev_potion", "Kürbis-Hexentrank", "Witch", 29, 20 * M, "🧪", "🎃", { source = "Event", event = "pumpkin", eventRoom = true, valueLevel = 24, toxinReward = 2 } },
	{ "ev_skewers", "Kürbis-Spieße", "Grill", 15, 8 * M, "🍢", "🎃", { source = "Event", event = "pumpkin", eventRoom = true, valueLevel = 16 } },
	{ "ev_sundae", "Kürbis-Eisbecher", "Ice", 35, 45 * M, "🍨", "🎃", { source = "Event", event = "pumpkin", eventRoom = true, valueLevel = 30 } },

	-- Beute (nur über Überfälle; Herd-Typ steht in stoveType)
	{ "candy_eyes", "Grusel-Bonbons", "Loot", 1, 2 * M, "🍬", "👻", { source = "Raid", stoveType = "Basic", valueLevel = 8 } },
	{ "stolen_sushi", "Tentakel-Sushi", "Loot", 1, 5 * M, "🍣", "🦑", { source = "Raid", stoveType = "Basic", valueLevel = 12 } },
	{ "ghost_chili", "Geister-Chili", "Loot", 1, 10 * M, "🌶️", "👻", { source = "Raid", stoveType = "Grill", valueLevel = 16 } },
	{ "royal_brain", "Königlicher Wackelpudding", "Loot", 1, 20 * M, "🍮", "👑", { source = "Rare", stoveType = "Oven", valueLevel = 22 } },
}

local BOOK_STOVES: { [string]: string } = {}
for _, book in Recipes.Books do
	if book.stoveType then
		BOOK_STOVES[book.id] = book.stoveType
	end
end

local function round(value: number): number
	return math.floor(value + 0.5)
end

Recipes.List = {} :: { [string]: any }
Recipes.Dishes = {} :: { [string]: { string } }

for _, entry in LIST do
	local id, name, book, level, cookTime, base, top, extra = table.unpack(entry)
	local options = extra or {}
	local economy = Recipes.Economy
	local valueLevel = options.valueLevel or level
	local price = economy.BasePrice
		* (1 + economy.LinearGrowth * (valueLevel - 1))
		* economy.PriceGrowth ^ (valueLevel - 1)
		* (1 + economy.TimeBonus * math.log(1 + cookTime / 60))
	local portions = round(economy.BasePortions + economy.PortionCurve * math.log(1 + cookTime / 30))
	local sellPrice = math.max(1, round(price))
	local cost = math.max(5, round(sellPrice * portions * economy.CostShare))
	local source = options.source or "Level"
	Recipes.List[id] = {
		name = name,
		icon = base,
		book = book,
		stoveType = options.stoveType or BOOK_STOVES[book] or "Basic",
		cost = cost,
		portions = portions,
		sellPrice = sellPrice,
		cookTime = cookTime,
		xp = math.max(1, round(cookTime / 20 * (1 + 0.1 * (valueLevel - 1)))),
		level = level,
		source = source,
		unlockPrice = if source == "Shop" then options.unlockPrice or math.floor(sellPrice * portions * 25 / 50 + 0.5) * 50 else nil,
		toxinReward = options.toxinReward,
		event = options.event,
		eventRoom = options.eventRoom,
	}
	Recipes.Dishes[id] = { base, top }

	-- Zutaten: 2 Sorten aus dem passenden Gebiet (Ingredients.AreaForRecipe, pro Rezept fest gewählt),
	-- Menge wächst mit der Kochzeit.
	local area = Ingredients.AreaForRecipe(book, level)
	local hash = 0
	for index = 1, #id do
		hash += string.byte(id, index) * index
	end
	local first = area.ingredients[hash % 3 + 1]
	local second = area.ingredients[(hash + 1) % 3 + 1]
	local amount = math.clamp(round(1 + cookTime / 60 * 0.6), 1, 15)
	local needs: { [string]: number } = { [first] = amount, [second] = math.max(1, round(amount / 2)) }
	Recipes.List[id].ingredients = needs
end

for id, recipe in Recipes.List do
	recipe.id = id
	local dish = Recipes.Dishes[id]
	recipe.dish = { base = if dish then dish[1] else recipe.icon, top = if dish then dish[2] else nil }
end

-- Portionen eines Rezepts auf einer Stufe (ohne Herd-Bonus)
function Recipes.GetPortions(recipe: Recipe, level: number?): number
	local steps = math.clamp(math.floor(level or 1), 1, Recipes.MaxRecipeLevel) - 1
	local scaled = math.floor(recipe.portions * (1 + Recipes.LevelPortionBonus * steps) + 0.5)
	return math.max(recipe.portions + steps, scaled)
end

-- Kochzeit-Faktor einer Stufe (verbesserte Gerichte sind schneller fertig)
function Recipes.GetTimeMultiplier(level: number?): number
	local steps = math.clamp(math.floor(level or 1), 1, Recipes.MaxRecipeLevel) - 1
	return 1 - Recipes.LevelTimeBonus * steps
end

-- Verkaufspreis pro Portion auf einer Stufe (verbesserte Gerichte bringen mehr Geld)
function Recipes.GetSellPrice(recipe: Recipe, level: number?): number
	local steps = math.clamp(math.floor(level or 1), 1, Recipes.MaxRecipeLevel) - 1
	return math.floor(recipe.sellPrice * (1 + Recipes.LevelPriceBonus * steps) + 0.5)
end

-- Cash-Kosten für die nächste Stufe; nil = schon Höchststufe
function Recipes.GetUpgradeCost(recipe: Recipe, level: number?): number?
	local factor = Recipes.UpgradeCostFactor[math.floor(level or 1)]
	if not factor then
		return nil
	end
	return math.max(50, math.floor(recipe.cost * factor / 10 + 0.5) * 10)
end

function Recipes.Get(id: string): Recipe?
	return Recipes.List[id]
end

function Recipes.GetInBook(book: string): { Recipe }
	local list = {}
	for _, recipe in Recipes.List do
		if recipe.book == book then
			table.insert(list, recipe)
		end
	end
	table.sort(list, function(a, b)
		if a.level ~= b.level then
			return a.level < b.level
		end
		return a.cookTime < b.cookTime
	end)
	return list
end

-- Ist das Rezept für den Spieler freigeschaltet? Rückgabe: (frei, Grund)
function Recipes.GetLockReason(recipe: Recipe, level: number, unlocked: { [string]: boolean }): string?
	if recipe.source == "Event" then
		-- im Kürbis-Pass (o. Ä.) dauerhaft freigeschaltet
		if unlocked[recipe.id] then
			return nil
		end
		if recipe.eventRoom then
			return "🎃 Im Kürbis-Pass freischalten"
		end
		if Events.IsIdActive(recipe.event) then
			return nil
		end
		local event = recipe.event and Events.Get(recipe.event)
		return ("Nur im Event %s"):format(if event then event.name else "")
	end
	if level < recipe.level then
		return ("Ab Level %d"):format(recipe.level)
	end
	if recipe.source == "Level" then
		return nil
	end
	if unlocked[recipe.id] then
		return nil
	end
	if recipe.source == "Shop" then
		return "Rezept kaufen"
	elseif recipe.source == "Rare" then
		return "Seltene Raid-Beute"
	end
	return "Beute aus Überfällen"
end

return Recipes
]=])

install("ReplicatedStorage", {"Shared", "Configs"}, "Social", "ModuleScript", [=[
--!strict
--[[
	Social  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Social

	Einstellungen für das Zusammenspielen:
	  Boosts      gelten für ALLE Spieler auf dem Server (kaufen mit Toxin oder Robux).
	              Läuft schon einer, verlängert ein neuer Kauf die Zeit.
	  Freunde     Bonus auf Cash und Zutaten pro Freund auf demselben Server.
	  Geschenke   Zutaten an andere Spieler verschenken (Tageslimit).
	  Tausch      Pets zwischen zwei Spielern tauschen (beide bestätigen, dann Countdown).
	  Boss        Riesen-Haufen in der Boss-Ruine, den alle zusammen abbauen.
	  Ansagen     Seltene Pets werden dem ganzen Server gemeldet.
]]

export type Boost = { id: string, name: string, icon: string, description: string, toxin: number, minutes: number, order: number }

local Social = {}

Social.Boosts = {
	ingredients = { name = "Doppelte Zutaten", icon = "🧺", description = "Alle sammeln doppelt so viele Zutaten.", toxin = 30, minutes = 15, order = 1 },
	cash = { name = "Doppeltes Cash", icon = "💰", description = "Alle Gäste zahlen das Doppelte.", toxin = 40, minutes = 15, order = 2 },
	luck = { name = "Ei-Glück", icon = "🍀", description = "Seltene Pets schlüpfen viel öfter.", toxin = 25, minutes = 15, order = 3 },
} :: { [string]: any }

for id, boost in Social.Boosts do
	boost.id = id
end

function Social.SortedBoosts(): { Boost }
	local list = {}
	for _, boost in Social.Boosts do
		table.insert(list, boost)
	end
	table.sort(list, function(a, b)
		return a.order < b.order
	end)
	return list
end

Social.MaxBoostMinutes = 120 -- länger kann ein Boost nicht aufgestockt werden

Social.FriendBonusPerFriend = 0.1
Social.FriendBonusMax = 0.3

Social.GiftsPerDay = 10
Social.GiftAmount = 10 -- Stück pro Geschenk

Social.TradeMaxPets = 8
Social.TradeCountdown = 5 -- Sekunden nach beidseitigem "Bereit"

-- Mithelfen im Café eines anderen Spielers (beim Besuchen wartende Gäste antippen)
Social.HelpPatience = 20 -- Sekunden mehr Geduld für den Gast
Social.HelpRewardsPerDay = 30 -- so oft gibt es am Tag Trinkgeld für den Helfer
Social.HelpCashFactor = 0.05 -- Trinkgeld = Auftrags-Cash (Quests.LevelCash) * Faktor

Social.AnnounceRarity = 4 -- ab Legendär (Pets.RarityOrder) wird der ganze Server informiert

-- Crews (Clans): bleiben über alle Server hinweg bestehen (DataStore).
-- Punkte sammeln alle Mitglieder gemeinsam pro Woche; jedes Mitglied holt sich die
-- Belohnungen der erreichten Wochenziele selbst ab (cash = so viele Auftrags-Belohnungen).
Social.Crew = {
	createToxin = 50, -- Gründen kostet Toxin
	maxMembers = 20,
	nameMin = 3,
	nameMax = 20,
	icons = { "🧟", "💀", "🎃", "👻", "🦇", "🕷️", "🔥", "🌙", "⚡", "💎", "🍄", "🐉" },
	-- Punkte pro Ereignis (GameEvents); "gather" zählt pro 10 Zutaten
	points = { serve = 1, cook = 1, gather = 0.1, hatch = 3, raidWin = 10, help = 2, boss = 40, wish = 2, vip = 5 },
	goals = {
		{ points = 2_000, toxin = 5, cashLevels = 3 },
		{ points = 10_000, toxin = 10, cashLevels = 6 },
		{ points = 30_000, toxin = 20, cashLevels = 12 },
		{ points = 75_000, toxin = 35, cashLevels = 20 },
		{ points = 150_000, toxin = 60, cashLevels = 35 },
	},
}

Social.Boss = {
	name = "Riesen-Haufen",
	icon = "👹",
	interval = 15 * 60, -- Sekunden zwischen zwei Bossen
	firstDelay = 120, -- erster Boss nach Serverstart
	duration = 5 * 60, -- so lange bleibt er, sonst verschwindet er
	healthPerPower = 45, -- Leben = Summe der Pet-Stärke aller Spieler * diesem Wert
	minHealth = 600,
	toxinBase = 3,
	toxinShare = 25, -- + Anteil am Schaden * diesem Wert
	ingredientBase = 10, -- Stück je Zutat ...
	ingredientShare = 60, -- ... + Anteil am Schaden * diesem Wert
	ingredientKinds = 6, -- so viele verschiedene Zutaten (die, die deine Rezepte brauchen – knappste zuerst)
	eggChance = 0.15, -- Chance auf ein Gratis-Ei (der beste Spieler bekommt immer eins)
}

return Social
]=])

install("ReplicatedStorage", {"Shared", "Configs"}, "Sounds", "ModuleScript", [=[
--!strict
--[[
	Sounds  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Sounds

	Alle Sound-Effekte an einer Stelle. Voreingestellt sind Sounds, die in jedem Roblox-Client
	mitgeliefert werden (rbxasset://). Eigene Sounds: einfach durch "rbxassetid://<Id>" ersetzen.
	Fehlt ein Sound, passiert nichts (kein Fehler).
]]

local Sounds = {
	Click = { id = "rbxasset://sounds/button.wav", volume = 0.4 },
	Cash = { id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.35 },
	Collect = { id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.5, pitch = 1.3 },
	Cook = { id = "rbxasset://sounds/swoosh.wav", volume = 0.5 },
	Burnt = { id = "rbxasset://sounds/uuhhh.mp3", volume = 0.3, pitch = 0.7 },
	Infect = { id = "rbxasset://sounds/swoosh.wav", volume = 0.7, pitch = 0.6 },
	Groan = { id = "rbxasset://sounds/uuhhh.mp3", volume = 0.4, pitch = 0.55 },
	Hit = { id = "rbxasset://sounds/clickfast.wav", volume = 0.6 },
	LevelUp = { id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.6, pitch = 0.8 },
	Error = { id = "rbxasset://sounds/clickfast.wav", volume = 0.4, pitch = 0.6 },
} :: { [string]: { id: string, volume: number, pitch: number? } }

return Sounds
]=])

install("ReplicatedStorage", {"Shared", "Configs"}, "Stoves", "ModuleScript", [=[
--!strict
--[[
	Stoves  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Stoves

	Herd-Typen. Rezepte verweisen über Recipe.stoveType hierher, die kaufbaren
	Herd-Modelle über Furniture-Item.stoveType.

	speedMultiplier  < 1 = kocht schneller
	freshMultiplier  wie lange fertige Gerichte frisch bleiben, bevor sie verbrennen
	                 (< 1 = verbrennt schneller, > 1 = bleibt länger frisch)

	Upgrades kosten Toxin und gelten nur für den einzelnen Herd.
]]

export type StoveType = {
	name: string,
	description: string,
	speedMultiplier: number,
	freshMultiplier: number,
}

export type Upgrade = {
	toxin: number,
	speedMultiplier: number,
	bonusPortions: number,
	freshMultiplier: number,
}

local Stoves = {}

Stoves.Types = {
	Basic = { name = "Herd", description = "Für einfache Gerichte.", speedMultiplier = 1, freshMultiplier = 1 },
	Grill = { name = "Grill", description = "Heiß! Gerichte verbrennen hier schnell.", speedMultiplier = 1, freshMultiplier = 0.6 },
	Fryer = { name = "Fritteuse", description = "Frittiertes wird schnell matschig.", speedMultiplier = 1, freshMultiplier = 0.7 },
	Oven = { name = "Ofen", description = "Hält Gerichte lange warm.", speedMultiplier = 1, freshMultiplier = 1.4 },
	Cauldron = { name = "Kessel", description = "Suppen bleiben ewig frisch.", speedMultiplier = 1, freshMultiplier = 1.8 },
	Wok = { name = "Wok", description = "Schnell gebrutzelt, schnell kalt.", speedMultiplier = 1, freshMultiplier = 0.8 },
	Smoker = { name = "Räucherkammer", description = "Geräuchertes hält sich lange.", speedMultiplier = 1, freshMultiplier = 1.6 },
	IceCream = { name = "Eis-Sarg", description = "Eiskalte Desserts schmelzen kaum.", speedMultiplier = 1, freshMultiplier = 2 },
	Lab = { name = "Labor", description = "Verrückte Wissenschaft. Teuer, aber lohnend.", speedMultiplier = 1, freshMultiplier = 1.2 },
} :: { [string]: StoveType }

-- Upgrade-Stufen (gleich für alle Herd-Typen). Stufe 0 = nicht aufgewertet.
Stoves.Upgrades = {
	[1] = { toxin = 3, speedMultiplier = 0.9, bonusPortions = 1, freshMultiplier = 1.2 },
	[2] = { toxin = 8, speedMultiplier = 0.8, bonusPortions = 2, freshMultiplier = 1.4 },
	[3] = { toxin = 15, speedMultiplier = 0.7, bonusPortions = 4, freshMultiplier = 1.7 },
} :: { [number]: Upgrade }

Stoves.MaxUpgradeLevel = 3

return Stoves
]=])

install("ReplicatedStorage", {"Shared", "Configs"}, "Tutorial", "ModuleScript", [=[
--!strict
--[[
	Tutorial  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Tutorial

	Schritte der Einführung beim ersten Start.
	condition (vom Client geprüft, Server prüft beim Abschluss nur die Reihenfolge):
	  "button"      Spieler drückt "Weiter"
	  "cooking"     irgendein Herd kocht
	  "counter"     irgendeine Theke hat ein Gericht
	  "served"      mindestens ein Gast wurde bedient (seit Tutorial-Start)
	  "infected"    mehr Zombies als zu Beginn
]]

local Tutorial = {}

Tutorial.Steps = {
	{ text = "Willkommen in deinem Zombie-Café! Deine Mitarbeiter sind... etwas speziell. Lass uns loslegen!", condition = "button" },
	{ text = "Tippe auf einen Herd und koche ein Matschbrötchen. Dein Koch-Zombie macht den Rest.", condition = "cooking" },
	{ text = "Warte, bis das Gericht fertig ist, und tippe dann auf den Herd. Es landet auf der Theke. Aber Vorsicht: Bleibt es zu lange liegen, verbrennt es!", condition = "counter" },
	{ text = "Gäste setzen sich an freie Tische. Dein Kellner-Zombie bringt ihnen das Essen. Warte, bis der erste Gast bedient wurde.", condition = "served" },
	{ text = "Tippe auf einen Gast und infiziere ihn. Das erste Mal geht aufs Haus, danach kostet es Toxin. Schon hast du einen neuen Mitarbeiter!", condition = "infected" },
	{ text = "Im Zombie-Menü (🧟) verteilst du Aufgaben. Erschöpfte Zombies brauchen Ruhe, sonst werden sie unberechenbar...", condition = "button" },
	{ text = "Mit Bauen (🔨) und Shop (🛒) richtest du dein Café ein. Über Raids (🗺️) überfällst du andere Cafés. Viel Spaß!", condition = "button" },
}

Tutorial.Reward = { cash = 500, toxin = 10 }

return Tutorial
]=])

install("ReplicatedStorage", {"Shared", "Configs"}, "UIIcons", "ModuleScript", [=[
--!strict
--[[
	UIIcons  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/UIIcons

	Eigene Bilder für Knöpfe und Anzeigen statt Emojis.
	So kommt ein Bild ins Spiel (wird von Installern NIE überschrieben):
	  1. Bild hochladen (Studio: Ansicht -> Asset-Manager -> Bilder importieren) und die
	     Bild-ID kopieren (rechte Maustaste -> "Copy Asset ID").
	  2. In ReplicatedStorage -> Assets -> UIIcons einen "StringValue" einfügen.
	  3. Den StringValue genau wie den key unten benennen (z. B. "shop") und bei Value
	     die ID eintragen, z. B. rbxassetid://1234567890 (die Zahl allein geht auch).
	Gibt es zu einem key kein Bild, bleibt das Emoji.
	Ein Emoji kann an mehreren Stellen vorkommen – das Bild ersetzt es dann überall.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

export type Icon = { key: string, emoji: string, name: string, where: string }

local UIIcons = {}

UIIcons.List = {
	-- Untere Leiste (Café)
	{ key = "shop", emoji = "🛒", name = "Shop", where = "Untere Leiste, Bau-Modus" },
	{ key = "build", emoji = "🔨", name = "Bauen", where = "Untere Leiste" },
	{ key = "zombies", emoji = "🧟", name = "Zombies", where = "Untere Leiste" },
	{ key = "cookbook", emoji = "📖", name = "Kochbuch", where = "Untere Leiste" },
	{ key = "map", emoji = "🗺️", name = "Raids / Gebiete", where = "Untere Leiste, Sammelwelt" },
	-- Knöpfe oben links
	{ key = "quests", emoji = "📜", name = "Aufträge", where = "Oben links" },
	{ key = "leaderboard", emoji = "🏆", name = "Rangliste", where = "Oben links" },
	{ key = "store", emoji = "💎", name = "Robux-Shop", where = "Oben links" },
	{ key = "boosts", emoji = "🚀", name = "Server-Boosts", where = "Oben links" },
	{ key = "musicOn", emoji = "🔊", name = "Musik an", where = "Oben links" },
	{ key = "musicOff", emoji = "🔇", name = "Musik aus", where = "Oben links" },
	{ key = "world", emoji = "🌍", name = "Sammelwelt", where = "Oben links" },
	{ key = "bag", emoji = "🎒", name = "Zutaten", where = "Oben links, Sammelwelt" },
	-- Sammelwelt
	{ key = "cafe", emoji = "🏠", name = "Zurück ins Café", where = "Sammelwelt unten" },
	{ key = "pets", emoji = "🐾", name = "Pets", where = "Sammelwelt unten" },
	-- Anzeigen oben
	{ key = "cash", emoji = "💰", name = "Cash", where = "Obere Leiste, Verkaufen" },
	{ key = "toxin", emoji = "🧪", name = "Toxin", where = "Obere Leiste" },
	{ key = "rating", emoji = "⭐", name = "Sterne", where = "Obere Leiste" },
	-- Kamera und Bauen
	{ key = "rotateLeft", emoji = "↺", name = "Nach links drehen", where = "Kamera" },
	{ key = "rotateRight", emoji = "↻", name = "Nach rechts drehen", where = "Kamera, Bauen" },
	{ key = "zoomIn", emoji = "+", name = "Reinzoomen", where = "Kamera" },
	{ key = "zoomOut", emoji = "−", name = "Rauszoomen", where = "Kamera" },
	{ key = "move", emoji = "✋", name = "Bewegen", where = "Bauen" },
	{ key = "confirm", emoji = "✔", name = "Bestätigen", where = "Bauen" },
	{ key = "cancel", emoji = "✕", name = "Abbrechen / Zurück", where = "Bauen" },
} :: { Icon }

-- Texturen für Fenster-Effekte (keine Emojis, nur über den key): StringValue mit diesem
-- Namen in Assets/UIIcons anlegen
UIIcons.Textures = {
	{ key = "uiPattern", name = "Hintergrund-Muster (nahtlos, kachelbar)" },
	{ key = "uiGlow", name = "Weicher Leuchtfleck (rund, weiß, durchsichtiger Rand)" },
	{ key = "uiRays", name = "Strahlen-Kranz (weiß, durchsichtiger Hintergrund)" },
	{ key = "uiLoading", name = "Ladebildschirm-Bild (16:9, ohne Text)" },
	-- Kochbuch-Reiter: book_<id> aus Configs/Recipes.Books
	{ key = "book_Basics", name = "Kochbuch: Grundkochbuch" },
	{ key = "book_Grill", name = "Kochbuch: Grillmeister" },
	{ key = "book_Fried", name = "Kochbuch: Frittier-Fibel" },
	{ key = "book_Bakery", name = "Kochbuch: Moder-Bäckerei" },
	{ key = "book_Witch", name = "Kochbuch: Hexenküche" },
	{ key = "book_Wok", name = "Kochbuch: Wok-Wahnsinn" },
	{ key = "book_Smoker", name = "Kochbuch: Räucher-Rezepte" },
	{ key = "book_Ice", name = "Kochbuch: Eiskalte Desserts" },
	{ key = "book_Lab", name = "Kochbuch: Labor-Formeln" },
	{ key = "book_Event", name = "Kochbuch: Event" },
	{ key = "book_Loot", name = "Kochbuch: Beute" },
}

local byEmoji: { [string]: Icon } = {}
for _, icon in UIIcons.List do
	byEmoji[icon.emoji] = icon
end

-- Bild-ID für einen key aus Assets/UIIcons (nil = nicht hinterlegt)
function UIIcons.ImageForKey(key: string): string?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("UIIcons")
	local entry = folder and folder:FindFirstChild(key)
	if not entry then
		return nil
	end
	local value: string? = nil
	if entry:IsA("StringValue") then
		value = entry.Value
	elseif entry:IsA("Decal") then
		value = entry.Texture
	elseif entry:IsA("ImageLabel") or entry:IsA("ImageButton") then
		value = entry.Image
	end
	if not value or value == "" then
		return nil
	end
	-- nur die Zahl eingetragen? Dann Präfix ergänzen
	if string.match(value, "^%d+$") then
		value = "rbxassetid://" .. value
	end
	return value
end

-- Bild-ID für ein Emoji (nil = kein eigenes Bild, Emoji bleibt)
function UIIcons.ImageFor(emoji: string): string?
	local icon = byEmoji[emoji]
	return if icon then UIIcons.ImageForKey(icon.key) else nil
end

return UIIcons
]=])

install("ReplicatedStorage", {"Shared", "Configs"}, "Upgrades", "ModuleScript", [=[
--!strict
--[[
	Upgrades  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Upgrades

	Café-Verbesserungen: dauerhafte Spieler-Upgrades, die man im Shop (Reiter "Verbesserungen")
	mit Cash kauft. Jede Stufe braucht ein bestimmtes Café-Level und wird teurer.
	Gespeichert in data.upgrades[id] = Stufe (fehlt = 0).

	Felder:
	  name, icon, description (Text pro Stufe)
	  maxLevel     höchste Stufe
	  baseCost     Preis der 1. Stufe, danach * costGrowth pro Stufe
	  level        Café-Level für Stufe 1, danach + levelStep pro Stufe
	  perLevel     Wirkung pro Stufe (Bedeutung siehe Kommentar)
]]

export type Upgrade = {
	id: string,
	name: string,
	icon: string,
	description: string,
	maxLevel: number,
	baseCost: number,
	costGrowth: number,
	level: number,
	levelStep: number,
	perLevel: number,
	order: number,
}

local Upgrades = {}

-- Portionen, die ohne Upgrade auf einen Theken-Platz passen
Upgrades.BaseCounterCapacity = 100 -- (vorher 20) große Stapel wie im Original

Upgrades.List = {
	counterCapacity = {
		name = "Größere Theken",
		icon = "🧁",
		description = "+%d Portionen pro Theken-Platz",
		maxLevel = 10,
		baseCost = 300,
		costGrowth = 1.9,
		level = 1,
		levelStep = 3,
		perLevel = 25, -- Portionen
		order = 1,
	},
	guests = {
		name = "Lockende Leuchtreklame",
		icon = "👥",
		description = "+%d gleichzeitiger Gast, Gäste kommen öfter",
		maxLevel = 8,
		baseCost = 600,
		costGrowth = 2.1,
		level = 2,
		levelStep = 4,
		perLevel = 1, -- Gäste (und je Stufe 6 % kürzerer Abstand)
		order = 2,
	},
	income = {
		name = "Gruselige Speisekarte",
		icon = "💰",
		description = "+%d %% Einnahmen pro verkauftem Gericht",
		maxLevel = 10,
		baseCost = 800,
		costGrowth = 2.0,
		level = 3,
		levelStep = 4,
		perLevel = 5, -- Prozent
		order = 3,
	},
	patience = {
		name = "Bequeme Wartezone",
		icon = "🛋️",
		description = "Gäste warten %d Sekunden länger",
		maxLevel = 6,
		baseCost = 400,
		costGrowth = 2.0,
		level = 2,
		levelStep = 5,
		perLevel = 10, -- Sekunden
		order = 4,
	},
	freshness = {
		name = "Wärmelampen",
		icon = "💡",
		description = "Gerichte bleiben %d %% länger frisch",
		maxLevel = 8,
		baseCost = 500,
		costGrowth = 2.0,
		level = 4,
		levelStep = 4,
		perLevel = 15, -- Prozent
		order = 5,
	},
	petSlots = {
		name = "Pet-Leinen",
		icon = "🐾",
		description = "+%d ausrüstbares Pet in der Sammelwelt",
		maxLevel = 3,
		baseCost = 5_000,
		costGrowth = 5,
		level = 4,
		levelStep = 10,
		perLevel = 1, -- Pets
		order = 7,
	},
	cookSpeed = {
		name = "Rostige Turbo-Messer",
		icon = "🔪",
		description = "Kochen geht %d %% schneller",
		maxLevel = 8,
		baseCost = 1_000,
		costGrowth = 2.2,
		level = 5,
		levelStep = 5,
		perLevel = 4, -- Prozent
		order = 6,
	},
} :: { [string]: any }

for id, upgrade in Upgrades.List do
	upgrade.id = id
end

function Upgrades.Sorted(): { Upgrade }
	local list = {}
	for _, upgrade in Upgrades.List do
		table.insert(list, upgrade)
	end
	table.sort(list, function(a, b)
		return a.order < b.order
	end)
	return list
end

-- Aktuelle Stufe aus den Spielerdaten (data.upgrades)
function Upgrades.GetLevel(upgrades: { [string]: number }?, id: string): number
	return if upgrades then (upgrades[id] or 0) else 0
end

-- Preis und benötigtes Café-Level für die nächste Stufe; nil = Maximum erreicht
function Upgrades.GetNext(upgrade: Upgrade, currentLevel: number): (number?, number?)
	if currentLevel >= upgrade.maxLevel then
		return nil, nil
	end
	local cost = upgrade.baseCost * upgrade.costGrowth ^ currentLevel
	local rounded = math.floor(cost / 50 + 0.5) * 50
	return rounded, upgrade.level + currentLevel * upgrade.levelStep
end

-- Wirkungen (alle nehmen data.upgrades entgegen)
function Upgrades.CounterCapacity(upgrades: { [string]: number }?): number
	return Upgrades.BaseCounterCapacity + Upgrades.GetLevel(upgrades, "counterCapacity") * Upgrades.List.counterCapacity.perLevel
end

function Upgrades.ExtraGuests(upgrades: { [string]: number }?): number
	return Upgrades.GetLevel(upgrades, "guests") * Upgrades.List.guests.perLevel
end

function Upgrades.SpawnIntervalMultiplier(upgrades: { [string]: number }?): number
	return math.max(0.4, 1 - 0.06 * Upgrades.GetLevel(upgrades, "guests"))
end

function Upgrades.IncomeMultiplier(upgrades: { [string]: number }?): number
	return 1 + Upgrades.GetLevel(upgrades, "income") * Upgrades.List.income.perLevel / 100
end

function Upgrades.ExtraPatience(upgrades: { [string]: number }?): number
	return Upgrades.GetLevel(upgrades, "patience") * Upgrades.List.patience.perLevel
end

function Upgrades.FreshMultiplier(upgrades: { [string]: number }?): number
	return 1 + Upgrades.GetLevel(upgrades, "freshness") * Upgrades.List.freshness.perLevel / 100
end

function Upgrades.PetSlots(upgrades: { [string]: number }?): number
	return Upgrades.GetLevel(upgrades, "petSlots") * Upgrades.List.petSlots.perLevel
end

function Upgrades.CookSpeedMultiplier(upgrades: { [string]: number }?): number
	return math.max(0.5, 1 - Upgrades.GetLevel(upgrades, "cookSpeed") * Upgrades.List.cookSpeed.perLevel / 100)
end

return Upgrades
]=])

if type(recording) == "string" then
	pcall(function()
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end)
end
print(("[Installer] Teil 2/17 fertig: %d Skripte installiert, %d Fehler"):format(installed, failed))
