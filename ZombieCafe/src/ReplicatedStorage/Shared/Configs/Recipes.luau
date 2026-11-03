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
