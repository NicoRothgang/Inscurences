--!strict
--[[
	Furniture  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Furniture

	Katalog aller platzierbaren Objekte (Herde, Theken, Kühlschrank, Tische, Stühle, Deko)
	sowie Boden- und Wand-Stile.

	Felder eines Objekts:
	  name, description, icon (Emoji für den Shop)
	  category    Shop-Reiter (siehe ShopCategories)
	  objectType  "Stove" | "Counter" | "Fridge" | "Table" | "Chair" | "Decor"
	              | "Lounge" | "Grave" | "Generator"
	  toxinPrice  optional: zusätzlicher Preis in Toxin
	  sizeX/sizeZ Größe in Grid-Feldern (vor dem Drehen)
	  price       Cash
	  level       benötigtes Café-Level
	  maxCount    optional: maximale Anzahl pro Café
	  model       Name des Modells – erst wird ReplicatedStorage/Assets/Furniture/<model>
	              gesucht, sonst baut ModelFactory einen Platzhalter
	  stoveType   nur Herde: Schlüssel aus Configs/Stoves
	  decorValue  nur Deko: Beitrag zum Café-Rating (ab Phase 4)
]]

export type Item = {
	id: string,
	name: string,
	description: string,
	icon: string,
	category: string,
	objectType: string,
	sizeX: number,
	sizeZ: number,
	price: number,
	level: number,
	maxCount: number?,
	shopHidden: boolean?, -- nicht mehr im Shop (schon platzierte bleiben)
	model: string,
	stoveType: string?,
	decorValue: number?,
	toxinPrice: number?,
	loungeCapacity: number?,
	graveType: string?,
	cooldown: number?,
	generatorInterval: number?,
	generatorStorage: number?,
	counterSlots: number?, -- nur Theken: Anzahl Plätze (Standard = Breite in Feldern)
	counterBonus: number?, -- nur Theken: zusätzliche Portionen pro Platz
	anyRecipe: boolean?, -- nur Herde: kann jedes Rezept kochen
	statLevel: number?, -- nur Herde: Werte wie ein Herd dieses Levels (sonst = level)
	pass: string?, -- nur mit diesem Gamepass kaufbar (Schlüssel aus Configs/Monetization)
	tint: { Color3 }?, -- Farbvariante des Modells: { Hauptfarbe, Leuchtfarbe? }
	shopHint: string?, -- Kurzinfo auf der Shop-Karte
	tableIncome: number?, -- nur Tische: +% Einnahmen
	tablePatience: number?, -- nur Tische: +Sekunden Geduld
	tableEatSpeed: number?, -- nur Tische: Faktor für die Esszeit
	tableXP: number?, -- nur Tische: +% XP
	event: string?, -- nur während dieses Events kaufbar (Id aus Configs/Events)
	giftOnly: boolean?, -- nur als Geschenk (z. B. Kürbis-Pass): liegt in plot.gifts, kostet nichts
}

export type FloorStyle = {
	id: string,
	name: string,
	icon: string,
	price: number,
	level: number,
	colorA: Color3,
	colorB: Color3,
	material: Enum.Material,
}

export type WallStyle = {
	id: string,
	name: string,
	icon: string,
	price: number,
	level: number,
	color: Color3,
	trim: Color3,
	material: Enum.Material,
}

export type Category = { id: string, name: string, icon: string }

export type StarterObject = { id: string, x: number, z: number, rot: number }

local Events = require(script.Parent.Events)

local Furniture = {}

Furniture.ShopCategories = {
	{ id = "Stoves", name = "Herde", icon = "🔥" },
	{ id = "Counters", name = "Theken", icon = "🧁" },
	{ id = "Storage", name = "Kühlschrank", icon = "🧊" },
	{ id = "Tables", name = "Tische", icon = "🍽️" },
	{ id = "Chairs", name = "Stühle", icon = "🪑" },
	{ id = "Decor", name = "Deko", icon = "🎃" },
	{ id = "Zombies", name = "Zombies", icon = "🧟" },
	{ id = "Utilities", name = "Technik", icon = "⚗️" },
	{ id = "Pets", name = "Tiere", icon = "🐾" },
	{ id = "Floors", name = "Böden", icon = "🟫" },
	{ id = "Walls", name = "Wände", icon = "🧱" },
	{ id = "Expansion", name = "Erweitern", icon = "📐" },
	{ id = "Upgrades", name = "Verbessern", icon = "⬆️" }, -- Café-Verbesserungen (Configs/Upgrades)
} :: { Category }

Furniture.Items = {
	-- Herde
	stove_basic = {
		name = "Rostiger Herd",
		description = "Alt, verbeult, aber er wird heiß. Für einfache Gerichte.",
		icon = "🍳",
		category = "Stoves",
		objectType = "Stove",
		stoveType = "Basic",
		sizeX = 1,
		sizeZ = 1,
		price = 500,
		level = 1,
		model = "Stove_Basic",
	},
	stove_grill = {
		name = "Knochengrill",
		description = "Ein breiter Grill mit glühenden Kohlen. Für Gegrilltes.",
		icon = "🍖",
		category = "Stoves",
		objectType = "Stove",
		stoveType = "Grill",
		sizeX = 2,
		sizeZ = 1,
		price = 2_500,
		level = 3,
		model = "Stove_Grill",
	},
	stove_fryer = {
		name = "Blubber-Fritteuse",
		description = "Das Fett blubbert verdächtig. Für Frittiertes.",
		icon = "🍟",
		category = "Stoves",
		objectType = "Stove",
		stoveType = "Fryer",
		sizeX = 1,
		sizeZ = 1,
		price = 4_000,
		level = 5,
		model = "Stove_Fryer",
	},
	stove_oven = {
		name = "Moder-Ofen",
		description = "Backt langsam, aber mit Liebe. Für Aufläufe und Kuchen.",
		icon = "🥧",
		category = "Stoves",
		objectType = "Stove",
		stoveType = "Oven",
		sizeX = 1,
		sizeZ = 1,
		price = 8_000,
		level = 8,
		model = "Stove_Oven",
	},
	stove_cauldron = {
		name = "Hexenkessel",
		description = "Grünes Blubbern, seltsamer Duft. Für Suppen und Toxin-Rezepte.",
		icon = "🥘",
		category = "Stoves",
		objectType = "Stove",
		stoveType = "Cauldron",
		sizeX = 1,
		sizeZ = 1,
		price = 15_000,
		level = 12,
		model = "Stove_Cauldron",
	},

	-- Theken
	counter_basic = {
		name = "Serviertheke",
		description = "Hier stellen die Zombies fertige Gerichte für die Gäste ab.",
		icon = "🧁",
		category = "Counters",
		objectType = "Counter",
		sizeX = 2,
		sizeZ = 1,
		price = 400,
		level = 1,
		model = "Counter_Basic",
	},
	counter_marble = {
		name = "Marmortheke",
		description = "Edel und kühl. Sieht aus wie aus einer Gruft. +10 Portionen pro Platz.",
		icon = "💎",
		category = "Counters",
		objectType = "Counter",
		sizeX = 2,
		sizeZ = 1,
		counterBonus = 50,
		price = 3_000,
		level = 6,
		model = "Counter_Marble",
	},

	-- Kühlschrank
	fridge_basic = {
		name = "Gruselkühlschrank",
		description = "Lagert Beute aus Überfällen. Bitte nicht reinschauen.",
		icon = "🧊",
		category = "Storage",
		objectType = "Fridge",
		sizeX = 1,
		sizeZ = 1,
		price = 1_500,
		level = 1,
		maxCount = 1,
		model = "Fridge_Basic",
	},

	-- Tische
	table_small = {
		name = "Bistrotisch",
		description = "Klein, wackelig, gemütlich.",
		icon = "🍽️",
		category = "Tables",
		objectType = "Table",
		sizeX = 1,
		sizeZ = 1,
		price = 150,
		level = 1,
		model = "Table_Small",
	},
	table_long = {
		name = "Langer Tisch",
		description = "Platz für Gruppen. Und für Gruppen von Zombies.",
		icon = "🍽️",
		category = "Tables",
		objectType = "Table",
		sizeX = 2,
		sizeZ = 1,
		price = 450,
		level = 4,
		model = "Table_Long",
	},
	table_round = {
		name = "Runder Tisch",
		description = "Mit Spitzendeckchen. Sehr vornehm.",
		icon = "🍽️",
		category = "Tables",
		objectType = "Table",
		sizeX = 1,
		sizeZ = 1,
		price = 600,
		level = 7,
		model = "Table_Round",
	},

	-- Stühle
	chair_wood = {
		name = "Holzstuhl",
		description = "Ein einfacher Stuhl. Quietscht ein bisschen.",
		icon = "🪑",
		category = "Chairs",
		objectType = "Chair",
		sizeX = 1,
		sizeZ = 1,
		price = 80,
		level = 1,
		model = "Chair_Wood",
	},
	chair_cushion = {
		name = "Polsterstuhl",
		description = "Mit weichem Kissen. Gäste bleiben gern sitzen.",
		icon = "🪑",
		category = "Chairs",
		objectType = "Chair",
		sizeX = 1,
		sizeZ = 1,
		price = 250,
		level = 3,
		model = "Chair_Cushion",
	},
	chair_coffin = {
		name = "Sarg-Sessel",
		description = "Erstaunlich bequem. Riecht leicht nach Erde.",
		icon = "⚰️",
		category = "Chairs",
		objectType = "Chair",
		sizeX = 1,
		sizeZ = 1,
		price = 900,
		level = 10,
		model = "Chair_Coffin",
	},

	-- Deko
	deco_plant = {
		name = "Bissige Pflanze",
		description = "Bitte nicht füttern. Sie macht das selbst.",
		icon = "🌿",
		category = "Decor",
		objectType = "Decor",
		sizeX = 1,
		sizeZ = 1,
		price = 200,
		level = 1,
		decorValue = 1,
		model = "Deco_Plant",
	},
	deco_lamp = {
		name = "Funzel-Stehlampe",
		description = "Warmes Licht für gemütliche Grusel-Stimmung.",
		icon = "💡",
		category = "Decor",
		objectType = "Decor",
		sizeX = 1,
		sizeZ = 1,
		price = 350,
		level = 2,
		decorValue = 2,
		model = "Deco_Lamp",
	},
	deco_pumpkin = {
		name = "Kürbis-Laterne",
		description = "Grinst den ganzen Tag. Auch nachts.",
		icon = "🎃",
		category = "Decor",
		objectType = "Decor",
		sizeX = 1,
		sizeZ = 1,
		price = 300,
		level = 3,
		decorValue = 2,
		model = "Deco_Pumpkin",
	},
	deco_tombstone = {
		name = "Deko-Grabstein",
		description = "Nur Deko. Wirklich. Ganz sicher.",
		icon = "💀",
		category = "Decor",
		objectType = "Decor",
		sizeX = 1,
		sizeZ = 1,
		price = 500,
		level = 4,
		decorValue = 3,
		model = "Deco_Tombstone",
	},
	deco_bookshelf = {
		name = "Spuk-Bücherregal",
		description = "Die Bücher sortieren sich nachts selbst um.",
		icon = "📚",
		category = "Decor",
		objectType = "Decor",
		sizeX = 1,
		sizeZ = 1,
		price = 1_200,
		level = 9,
		decorValue = 5,
		model = "Deco_Bookshelf",
	},

	-- Zombie-Lounge: mehr Zombie-Plätze + schnellere Erholung (loungeCapacity = Liegeplätze)
	lounge_coffin = {
		shopHidden = true, -- Betten gibt es jetzt automatisch auf dem Friedhof (bereits gekaufte bleiben)
		name = "Sargbett",
		description = "Ein gemütlicher Sarg zum Ausruhen. +1 Zombie-Platz.",
		icon = "⚰️",
		category = "Zombies",
		objectType = "Lounge",
		sizeX = 1,
		sizeZ = 2,
		price = 1_500,
		level = 2,
		loungeCapacity = 1,
		model = "Lounge_Coffin",
	},
	lounge_sofa = {
		name = "Gruft-Sofa",
		description = "Platz für zwei müde Zombies. +2 Zombie-Plätze (insgesamt max. 1 Platz je 4 Café-Level).",
		icon = "🛋️",
		category = "Zombies",
		objectType = "Lounge",
		sizeX = 2,
		sizeZ = 1,
		price = 4_000,
		level = 6,
		maxCount = 3,
		loungeCapacity = 2,
		model = "Lounge_Sofa",
	},

	-- Grabsteine (kosten Toxin). graveType: Rest | Power | Frost, cooldown in Sekunden
	grave_rest = {
		name = "Ruhestein",
		description = "Gibt allen Zombies die Hälfte ihrer Energy zurück. Alle 4 Stunden.",
		icon = "💤",
		category = "Zombies",
		objectType = "Grave",
		graveType = "Rest",
		cooldown = 4 * 3600,
		sizeX = 1,
		sizeZ = 1,
		price = 0,
		toxinPrice = 15,
		level = 3,
		maxCount = 1,
		model = "Grave_Rest",
	},
	grave_power = {
		name = "Kraftgrab",
		description = "Verbessert den schwächsten Wert eines Zombies um 1. Alle 12 Stunden.",
		icon = "💪",
		category = "Zombies",
		objectType = "Grave",
		graveType = "Power",
		cooldown = 12 * 3600,
		sizeX = 1,
		sizeZ = 1,
		price = 0,
		toxinPrice = 30,
		level = 6,
		maxCount = 1,
		model = "Grave_Power",
	},
	grave_frost = {
		name = "Frostgrab",
		description = "Beschwört einmalig einen mächtigen Schnee-Zombie (max. 3).",
		icon = "❄️",
		category = "Zombies",
		objectType = "Grave",
		graveType = "Frost",
		sizeX = 1,
		sizeZ = 1,
		price = 0,
		toxinPrice = 60,
		level = 10,
		maxCount = 3,
		model = "Grave_Frost",
	},

	-- Technik
	util_generator = {
		name = "Toxin-Destille",
		description = "Brodelt vor sich hin und erzeugt langsam Toxin – auch wenn du offline bist.",
		icon = "⚗️",
		category = "Utilities",
		objectType = "Generator",
		generatorInterval = 2 * 3600, -- Sekunden pro Toxin
		generatorStorage = 6, -- maximal gespeichertes Toxin
		sizeX = 1,
		sizeZ = 1,
		price = 20_000,
		level = 6,
		maxCount = 2,
		model = "Util_Generator",
	},

	-- Haustiere (Deko mit Bewegung)
	pet_cat = {
		name = "Zombie-Katze",
		description = "Hat noch sieben Leben. Oder null. Schwer zu sagen.",
		icon = "🐈",
		category = "Pets",
		objectType = "Decor",
		sizeX = 1,
		sizeZ = 1,
		price = 2_500,
		level = 5,
		decorValue = 4,
		model = "Pet_Cat",
	},
	pet_bat = {
		name = "Haus-Fledermaus",
		description = "Hängt meistens nur rum.",
		icon = "🦇",
		category = "Pets",
		objectType = "Decor",
		sizeX = 1,
		sizeZ = 1,
		price = 3_500,
		level = 8,
		decorValue = 5,
		model = "Pet_Bat",
	},
} :: { [string]: any }

Furniture.FloorStyles = {
	floor_checker = {
		name = "Schachbrett",
		icon = "🏁",
		price = 0,
		level = 1,
		colorA = Color3.fromRGB(248, 230, 196),
		colorB = Color3.fromRGB(216, 164, 116),
		material = Enum.Material.SmoothPlastic,
	},
	floor_wood = {
		name = "Dielenboden",
		icon = "🪵",
		price = 1_000,
		level = 2,
		colorA = Color3.fromRGB(196, 140, 92),
		colorB = Color3.fromRGB(176, 122, 78),
		material = Enum.Material.WoodPlanks,
	},
	floor_slime = {
		name = "Schleim-Fliesen",
		icon = "🟩",
		price = 2_500,
		level = 5,
		colorA = Color3.fromRGB(176, 226, 140),
		colorB = Color3.fromRGB(122, 190, 98),
		material = Enum.Material.SmoothPlastic,
	},
	floor_crypt = {
		name = "Lila Gruft",
		icon = "🟪",
		price = 5_000,
		level = 10,
		colorA = Color3.fromRGB(150, 120, 190),
		colorB = Color3.fromRGB(112, 86, 150),
		material = Enum.Material.Slate,
	},
} :: { [string]: any }

Furniture.WallStyles = {
	wall_cream = {
		name = "Vanille",
		icon = "🍦",
		price = 0,
		level = 1,
		color = Color3.fromRGB(255, 236, 206),
		trim = Color3.fromRGB(168, 108, 70),
		material = Enum.Material.SmoothPlastic,
	},
	wall_mint = {
		name = "Minzgrün",
		icon = "🌿",
		price = 1_000,
		level = 2,
		color = Color3.fromRGB(188, 232, 204),
		trim = Color3.fromRGB(86, 140, 110),
		material = Enum.Material.SmoothPlastic,
	},
	wall_brick = {
		name = "Backstein",
		icon = "🧱",
		price = 2_500,
		level = 4,
		color = Color3.fromRGB(196, 110, 86),
		trim = Color3.fromRGB(110, 70, 56),
		material = Enum.Material.Brick,
	},
	wall_haunted = {
		name = "Spukvilla",
		icon = "👻",
		price = 5_000,
		level = 9,
		color = Color3.fromRGB(120, 104, 140),
		trim = Color3.fromRGB(60, 50, 76),
		material = Enum.Material.WoodPlanks,
	},
} :: { [string]: any }

Furniture.DefaultFloorStyle = "floor_checker"
Furniture.DefaultWallStyle = "wall_cream"

-- Einrichtung für neue Spieler (Café 10x10, Tür links bei z = 3)
-- rot: 0 = Vorderseite zeigt nach +Z (in den Raum), 1 = nach -X, 2 = nach -Z, 3 = nach +X
Furniture.StarterLayout = {
	{ id = "stove_basic", x = 3, z = 1, rot = 0 },
	{ id = "stove_basic", x = 4, z = 1, rot = 0 },
	{ id = "counter_basic", x = 6, z = 1, rot = 0 },
	{ id = "fridge_basic", x = 10, z = 1, rot = 0 },
	{ id = "table_small", x = 4, z = 7, rot = 0 },
	{ id = "chair_wood", x = 3, z = 7, rot = 3 },
	{ id = "chair_wood", x = 5, z = 7, rot = 1 },
	{ id = "table_small", x = 8, z = 7, rot = 0 },
	{ id = "chair_wood", x = 7, z = 7, rot = 3 },
	{ id = "chair_wood", x = 9, z = 7, rot = 1 },
} :: { StarterObject }

---------------------------------------------------------------------
-- Inhalte bis Level 50 (aus kompakten Tabellen erzeugt)
---------------------------------------------------------------------
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Preis für Objekte, die mit dem Level teurer werden (auf 50 gerundet)
-- (1.06^Level: wächst im späteren Spiel mit den höheren Gericht-Preisen mit)
local function levelPrice(level: number, factor: number): number
	return math.floor((250 * level ^ 1.8 * 1.06 ^ (level - 1) + 250) * factor / 50 + 0.5) * 50
end

-- Herd-Werte steigen mit dem Level: je höher, desto besser (gilt auch für die Start-Herde)
--   cookSpeed  Kochzeit-Faktor  (Level 1: 1.0  ...  Level 50: 0.51)
--   portionMul Portionen-Faktor (Level 1: 1.0  ...  Level 50: 1.98)
--   freshMul   Frische-Faktor   (Level 1: 1.0  ...  Level 50: 1.98)
function Furniture.StoveStats(level: number): (number, number, number)
	local step = math.max(0, level - 1)
	return 1 - 0.01 * step, 1 + 0.02 * step, 1 + 0.02 * step
end

local STOVE_MODELS: { [string]: { model: string, sizeX: number } } = {
	Basic = { model = "Stove_Basic", sizeX = 1 },
	Grill = { model = "Stove_Grill", sizeX = 2 },
	Fryer = { model = "Stove_Fryer", sizeX = 1 },
	Oven = { model = "Stove_Oven", sizeX = 1 },
	Cauldron = { model = "Stove_Cauldron", sizeX = 1 },
	Wok = { model = "Stove_Wok", sizeX = 1 },
	Smoker = { model = "Stove_Smoker", sizeX = 1 },
	IceCream = { model = "Stove_Ice", sizeX = 2 },
	Lab = { model = "Stove_Lab", sizeX = 2 },
}

local STOVE_ICONS: { [string]: string } = {
	Basic = "🍳",
	Grill = "🍖",
	Fryer = "🍟",
	Oven = "🥧",
	Cauldron = "🥘",
	Wok = "🥡",
	Smoker = "💨",
	IceCream = "🍦",
	Lab = "🧪",
}

-- Jedes Level ein neuer Herd: { id, Level, Name, Herd-Typ, Korpusfarbe, Leuchtstreifen, Beschreibung }
-- (Level 1, 3, 5, 8, 12 sind die Herde oben in Furniture.Items)
local STOVE_LINE: { { any } } = {
	{ "stove_iron", 2, "Gusseisen-Herd", "Basic", rgb(70, 70, 80), rgb(255, 140, 60), "Schwer, schwarz und zuverlässig." },
	{ "stove_twinflame", 4, "Doppelflammen-Herd", "Basic", rgb(80, 120, 190), rgb(120, 200, 255), "Zwei Flammen, doppelter Spaß." },
	{ "stove_lava_grill", 6, "Lava-Grill", "Grill", rgb(90, 40, 30), rgb(255, 90, 20), "Mit echter Lava. Fast echter." },
	{ "stove_gas", 7, "Profi-Gasherd", "Basic", rgb(190, 190, 200), rgb(80, 160, 255), "Wie in einer echten Großküche." },
	{ "stove_double_fryer", 9, "Doppel-Fritteuse", "Fryer", rgb(200, 170, 90), rgb(255, 210, 80), "Zwei Körbe, doppelt so viel Fett." },
	{ "stove_crypt_grill", 10, "Gruft-Grill", "Grill", rgb(70, 70, 90), rgb(160, 120, 255), "Glüht lila. Niemand weiß, warum." },
	{ "stove_stone_oven", 11, "Steinofen", "Oven", rgb(140, 130, 120), rgb(255, 150, 60), "Uralter Steinofen aus einer Ruine." },
	{ "stove_chrome", 13, "Chrom-Herd", "Basic", rgb(210, 214, 222), rgb(255, 255, 255), "Glänzt so sehr, dass Zombies sich spiegeln." },
	{ "stove_turbo_fryer", 14, "Turbo-Fritteuse", "Fryer", rgb(220, 80, 60), rgb(255, 230, 90), "Frittiert in Rekordzeit." },
	{ "stove_volcano_grill", 15, "Vulkan-Grill", "Grill", rgb(60, 40, 40), rgb(255, 60, 20), "Brodelt bedrohlich." },
	{ "stove_fire_wok", 16, "Feuer-Wok", "Wok", rgb(60, 60, 64), rgb(255, 120, 40), "Hohe Flammen, schnelles Brutzeln. Für Nudeln und Reis." },
	{ "stove_copper_cauldron", 17, "Kupferkessel", "Cauldron", rgb(190, 110, 60), rgb(120, 255, 120), "Glänzendes Kupfer, grüne Brühe." },
	{ "stove_bakery_oven", 18, "Backstuben-Ofen", "Oven", rgb(240, 220, 190), rgb(255, 170, 80), "Duftet nach frischem Moder-Brot." },
	{ "stove_neon", 19, "Neon-Herd", "Basic", rgb(40, 30, 60), rgb(255, 60, 220), "Leuchtet die ganze Nacht." },
	{ "stove_dragon_wok", 20, "Drachen-Wok", "Wok", rgb(150, 30, 30), rgb(255, 200, 40), "Ein Drache hat hier mal reingeniest." },
	{ "stove_poison_fryer", 21, "Gift-Fritteuse", "Fryer", rgb(90, 140, 60), rgb(150, 255, 60), "Das Öl ist grün. Das ist normal. Glaub uns." },
	{ "stove_smoker", 22, "Räucherkammer", "Smoker", rgb(110, 80, 60), rgb(200, 200, 200), "Räuchert langsam und gründlich. Gerichte bleiben lange gut." },
	{ "stove_hell_grill", 23, "Höllen-Grill", "Grill", rgb(120, 20, 20), rgb(255, 40, 0), "Heißer geht nicht." },
	{ "stove_crypt_oven", 24, "Krypta-Ofen", "Oven", rgb(80, 80, 100), rgb(140, 200, 255), "Aus alten Grabplatten gemauert." },
	{ "stove_bubble_cauldron", 25, "Brodelkessel", "Cauldron", rgb(50, 60, 50), rgb(200, 255, 80), "Blubbert ohne Pause." },
	{ "stove_lightning_wok", 26, "Blitz-Wok", "Wok", rgb(40, 50, 90), rgb(120, 220, 255), "Elektrisch geladen. Haare stehen zu Berge." },
	{ "stove_bog_smoker", 27, "Moor-Räucherei", "Smoker", rgb(70, 90, 60), rgb(160, 220, 120), "Räuchert mit echtem Moortorf." },
	{ "stove_ice_coffin", 28, "Eis-Sarg", "IceCream", rgb(200, 230, 255), rgb(140, 220, 255), "Ein Sarg voller Eis. Für eiskalte Desserts." },
	{ "stove_atom", 29, "Atom-Herd", "Basic", rgb(230, 230, 80), rgb(120, 255, 80), "Kocht mit Strahlkraft." },
	{ "stove_plasma_fryer", 30, "Plasma-Fritteuse", "Fryer", rgb(60, 40, 110), rgb(200, 120, 255), "Frittiert mit reinem Plasma." },
	{ "stove_dark_oven", 31, "Dunkelofen", "Oven", rgb(30, 30, 36), rgb(170, 80, 255), "Backt im Dunkeln. Riecht nach Abenteuer." },
	{ "stove_ghost_cauldron", 32, "Geisterkessel", "Cauldron", rgb(200, 210, 230), rgb(180, 240, 255), "Halb durchsichtig. Kocht trotzdem." },
	{ "stove_frost_coffin", 33, "Frost-Sarg", "IceCream", rgb(150, 200, 240), rgb(220, 250, 255), "Noch kälter. Noch sargiger." },
	{ "stove_storm_wok", 34, "Sturm-Wok", "Wok", rgb(90, 100, 120), rgb(200, 230, 255), "Wirbelt Nudeln durch die Luft." },
	{ "stove_bone_smoker", 35, "Knochen-Räucherei", "Smoker", rgb(230, 220, 200), rgb(255, 180, 90), "Aus Knochen gebaut. Sehr stabil." },
	{ "stove_lab", 36, "Mad-Science-Labor", "Lab", rgb(180, 190, 200), rgb(80, 255, 120), "Reagenzgläser, Blitze, Formeln: Hier entstehen verrückte Gerichte." },
	{ "stove_meteor_grill", 37, "Meteor-Grill", "Grill", rgb(80, 60, 70), rgb(255, 150, 60), "Aus einem echten Meteoriten." },
	{ "stove_shadow_fryer", 38, "Schatten-Fritteuse", "Fryer", rgb(20, 20, 26), rgb(120, 120, 255), "Man sieht das Fett nicht. Man hört es nur." },
	{ "stove_glacier_coffin", 39, "Gletscher-Sarg", "IceCream", rgb(120, 180, 230), rgb(255, 255, 255), "Ewiges Eis für ewige Desserts." },
	{ "stove_quantum", 40, "Quanten-Herd", "Basic", rgb(30, 60, 90), rgb(0, 255, 255), "Kocht gleichzeitig hier und woanders." },
	{ "stove_moon_oven", 41, "Mondofen", "Oven", rgb(200, 200, 220), rgb(255, 255, 200), "Backt nur bei Vollmond. Also immer." },
	{ "stove_gene_lab", 42, "Gen-Labor", "Lab", rgb(120, 200, 160), rgb(255, 80, 200), "Experimentiert mit neuen Geschmäckern." },
	{ "stove_soul_cauldron", 43, "Seelenkessel", "Cauldron", rgb(60, 40, 80), rgb(140, 255, 255), "Kocht mit Seele. Wortwörtlich." },
	{ "stove_phantom_wok", 44, "Phantom-Wok", "Wok", rgb(230, 230, 240), rgb(150, 255, 230), "Taucht manchmal kurz unter." },
	{ "stove_thunder_smoker", 45, "Gewitter-Räucherei", "Smoker", rgb(60, 60, 80), rgb(255, 255, 120), "Blitze räuchern schneller." },
	{ "stove_polar_coffin", 46, "Polarnacht-Sarg", "IceCream", rgb(30, 40, 80), rgb(120, 200, 255), "Kalt wie eine Polarnacht." },
	{ "stove_time_lab", 47, "Zeitmaschinen-Labor", "Lab", rgb(160, 120, 60), rgb(255, 200, 60), "Kocht gestern schon, was du morgen bestellst." },
	{ "stove_star_grill", 48, "Sternen-Grill", "Grill", rgb(30, 30, 60), rgb(255, 230, 120), "Glüht wie ein kleiner Stern." },
	{ "stove_eternal_oven", 49, "Ewiger Ofen", "Oven", rgb(120, 20, 60), rgb(255, 120, 200), "Hört nie auf zu backen." },
}

-- Einzelne Herde mit anderer Breite als ihre Art (z. B. weil das eigene Modell schmaler ist)
local STOVE_WIDTH: { [string]: number } = {
	stove_lava_grill = 1,
}

for _, entry in STOVE_LINE do
	local id, level, name, stoveType, color, glow, description = table.unpack(entry)
	local shape = STOVE_MODELS[stoveType]
	Furniture.Items[id] = {
		name = name,
		description = description,
		icon = STOVE_ICONS[stoveType],
		category = "Stoves",
		objectType = "Stove",
		stoveType = stoveType,
		sizeX = STOVE_WIDTH[id] or shape.sizeX,
		sizeZ = 1,
		price = levelPrice(level, 1),
		level = level,
		model = shape.model,
		tint = { color, glow },
	}
end

-- Krönung auf Level 50: kocht ALLE Rezepte
Furniture.Items.stove_royal = {
	name = "Königsküche",
	description = "Die Küche des Zombie-Königs. Kocht jedes Rezept aus jedem Kochbuch!",
	icon = "👑",
	category = "Stoves",
	objectType = "Stove",
	stoveType = "Basic",
	anyRecipe = true,
	sizeX = 1,
	sizeZ = 1,
	price = levelPrice(50, 2),
	level = 50,
	model = "Stove_Basic",
	tint = { rgb(250, 200, 60), rgb(255, 255, 200) },
}

-- VIP-Herd (Gamepass "vip"): ab Level 1, kocht die Grund-Rezepte mit den Werten eines
-- Level-11-Herdes (ca. 10 % schneller, 20 % mehr Portionen, 20 % länger frisch). Max. 2 Stück.
Furniture.Items.stove_vip = {
	name = "VIP-Goldgrill",
	description = "Nur für VIPs: kocht alle Grund-Rezepte wie ein Herd von Level 11.",
	icon = "👑",
	category = "Stoves",
	objectType = "Stove",
	stoveType = "Basic",
	sizeX = 1,
	sizeZ = 1,
	price = 100,
	level = 1,
	statLevel = 11,
	pass = "vip",
	maxCount = 2,
	model = "Stove_Basic",
	tint = { rgb(240, 190, 60), rgb(200, 120, 255) },
}

-- Spezial-Tische: Gäste an diesem Tisch bekommen einen Bonus
--   tableIncome  +% Einnahmen   tablePatience +Sekunden Geduld
--   tableEatSpeed Faktor Esszeit (< 1 = schneller fertig)   tableXP +% XP
local TABLE_LINE: { { any } } = {
	{ "table_picnic", 5, "Picknicktisch", "Table_Long", 2, rgb(140, 190, 110), "Für Gruppenausflüge.", { decorValue = 1 } },
	{ "table_coffin", 9, "Sargtisch", "Table_Long", 2, rgb(70, 50, 60), "+10 % Einnahmen an diesem Tisch.", { decorValue = 3, tableIncome = 10 } },
	{ "table_candle", 13, "Kerzen-Tafel", "Table_Round", 1, rgb(120, 60, 50), "Gäste warten hier 15 s länger.", { decorValue = 4, tablePatience = 15 } },
	{ "table_slime", 18, "Schleim-Tisch", "Table_Small", 1, rgb(120, 230, 90), "Gäste essen hier 30 % schneller.", { decorValue = 4, tableEatSpeed = 0.7 } },
	{ "table_mushroom", 22, "Pilz-Tisch", "Table_Round", 1, rgb(220, 70, 60), "+15 % XP an diesem Tisch.", { decorValue = 5, tableXP = 15 } },
	{ "table_throne", 27, "Thron-Tafel", "Table_Long", 2, rgb(150, 30, 60), "+20 % Einnahmen an diesem Tisch.", { decorValue = 8, tableIncome = 20 } },
	{ "table_ice", 33, "Eis-Tisch", "Table_Small", 1, rgb(170, 220, 255), "Gäste warten 25 s länger und essen 20 % schneller.", { decorValue = 8, tablePatience = 25, tableEatSpeed = 0.8 } },
	{ "table_crystal", 39, "Kristall-Tisch", "Table_Round", 1, rgb(200, 120, 255), "+25 % XP und +10 % Einnahmen.", { decorValue = 10, tableXP = 25, tableIncome = 10 } },
	{ "table_gold", 45, "Goldene Tafel", "Table_Long", 2, rgb(240, 190, 60), "+30 % Einnahmen an diesem Tisch.", { decorValue = 14, tableIncome = 30 } },
	{ "table_royal", 50, "Königstafel", "Table_Long", 2, rgb(120, 30, 120), "+40 % Einnahmen, +20 s Geduld, +20 % XP.", { decorValue = 20, tableIncome = 40, tablePatience = 20, tableXP = 20 } },
}

for _, entry in TABLE_LINE do
	local id, level, name, builder, sizeX, color, description, extra = table.unpack(entry)
	local item: { [string]: any } = {
		name = name,
		description = description,
		icon = "🍽️",
		category = "Tables",
		objectType = "Table",
		sizeX = sizeX,
		sizeZ = 1,
		price = levelPrice(level, 0.25),
		level = level,
		model = builder,
		tint = { color },
		shopHint = description,
	}
	for key, value in extra do
		item[key] = value
	end
	Furniture.Items[id] = item
end

-- Mehr Deko für höhere Sterne (Deko-Punkte zählen fürs Rating)
local DECOR_LINE: { { any } } = {
	{ "deco_skull_lamp", 8, "Totenkopf-Lampe", "Deco_Lamp", "💀", 4, rgb(240, 235, 220), "Grinst freundlich. Meistens." },
	{ "deco_spider_plant", 12, "Spinnen-Pflanze", "Deco_Plant", "🕷️", 5, rgb(90, 40, 110), "Hat acht Blätter. Und Augen." },
	{ "deco_ghost_pumpkin", 16, "Geister-Kürbis", "Deco_Pumpkin", "👻", 6, rgb(220, 230, 255), "Ein Kürbis, der schon gestorben ist." },
	{ "deco_angel_tomb", 20, "Engels-Grabmal", "Deco_Tombstone", "🗿", 8, rgb(230, 230, 236), "Sehr feierlich. Sehr steinern." },
	{ "deco_spell_shelf", 25, "Zauberbuch-Regal", "Deco_Bookshelf", "📕", 10, rgb(90, 40, 60), "Die Bücher flüstern Rezepte." },
	{ "deco_neon_lamp", 30, "Neon-Totenkopf", "Deco_Lamp", "🔮", 12, rgb(255, 60, 220), "Leuchtet in allen Farben der Nacht." },
	{ "deco_crystal_plant", 35, "Kristall-Gewächs", "Deco_Plant", "💎", 14, rgb(140, 220, 255), "Wächst aus purem Kristall." },
	{ "deco_lava_pumpkin", 40, "Lava-Kürbis", "Deco_Pumpkin", "🔥", 16, rgb(255, 90, 30), "Heiß, heißer, Lava-Kürbis." },
	{ "deco_golden_tomb", 45, "Goldenes Mausoleum", "Deco_Tombstone", "🏆", 20, rgb(240, 190, 60), "Für ganz besondere Gäste." },
	{ "deco_royal_shelf", 50, "Königliche Bibliothek", "Deco_Bookshelf", "👑", 25, rgb(120, 30, 120), "Alle Rezepte der Zombie-Könige." },
}

for _, entry in DECOR_LINE do
	local id, level, name, builder, icon, value, color, description = table.unpack(entry)
	Furniture.Items[id] = {
		name = name,
		description = description,
		icon = icon,
		category = "Decor",
		objectType = "Decor",
		sizeX = 1,
		sizeZ = 1,
		price = levelPrice(level, 0.2),
		level = level,
		decorValue = value,
		model = builder,
		tint = { color },
	}
end

-- Event-Deko: nur während des Events kaufbar, bleibt danach stehen
local EVENT_DECOR: { { any } } = {
	{ "deco_event_pumpkin_king", "halloween", "Kürbiskönig", "Deco_Pumpkin", "🎃", rgb(255, 120, 20), "Der größte Kürbis der Spuknacht." },
	{ "deco_event_spooky_tree", "christmas", "Gruselbaum", "Deco_Plant", "🎄", rgb(40, 110, 60), "Ein Weihnachtsbaum mit Spinnweben-Lametta." },
	{ "deco_event_blossom", "spring", "Moder-Blütenbeet", "Deco_Plant", "🌸", rgb(240, 140, 200), "Blüht prächtig. Riecht leicht nach Gruft." },
	{ "deco_event_beach_tomb", "summer", "Strand-Grabstein", "Deco_Tombstone", "🏖️", rgb(240, 210, 150), "Hier ruht der Sommer. Mit Sonnenbrille." },
}

for _, entry in EVENT_DECOR do
	local id, event, name, builder, icon, color, description = table.unpack(entry)
	Furniture.Items[id] = {
		name = name,
		description = description .. " (Event-Deko)",
		icon = icon,
		category = "Decor",
		objectType = "Decor",
		sizeX = 1,
		sizeZ = 1,
		price = 1_500,
		level = 1,
		decorValue = 10,
		model = builder,
		tint = { color },
		event = event,
		shopHint = "🎉 Event · ✨ 10 Deko-Punkte",
	}
end

-- 🎃 Kürbis-Fest (Configs/EventPass): stehen im Event-Raum und kommen als Belohnung aus dem
-- Kürbis-Pass ins Café (giftOnly: nur als Geschenk, liegen in plot.gifts und kosten nichts).
-- Eigene Modelle: Assets/Furniture/<Id>, z. B. "pumpkin_grill" (sonst Platzhalter in Kürbisfarben).
local PUMPKIN_ORANGE = rgb(255, 130, 30)
local PUMPKIN_PURPLE = rgb(150, 70, 200)
local PUMPKIN_LINE: { { any } } = {
	{ "pumpkin_oven", "Kürbis-Ofen", "🎃", "Stoves", "Stove", "Stove_Oven", 1, { stoveType = "Basic", statLevel = 15 }, "Der Anfänger-Herd: kocht alle Grund-Rezepte wie ein Herd von Level 15 – und Kürbis-Muffins." },
	{ "pumpkin_fryer", "Kürbis-Fritteuse", "🎃", "Stoves", "Stove", "Stove_Fryer", 1, { stoveType = "Fryer", statLevel = 15 }, "Frittiert wie ein Herd von Level 15 – auch Kürbis-Pommes." },
	{ "pumpkin_cauldron", "Kürbis-Hexenkessel", "🎃", "Stoves", "Stove", "Stove_Cauldron", 1, { stoveType = "Cauldron", statLevel = 18 }, "Ein ausgehöhlter Riesenkürbis als Kessel. Werte wie Level 18." },
	{ "pumpkin_grill", "Kürbis-Königsgrill", "🎃", "Stoves", "Stove", "Stove_Grill", 2, { stoveType = "Grill", anyRecipe = true, statLevel = 35 }, "Der beste Event-Herd: kocht JEDES Rezept aus jedem Kochbuch, mit Werten wie Level 35." },
	{ "pumpkin_ice", "Kürbis-Eismaschine", "🎃", "Stoves", "Stove", "Stove_Ice", 1, { stoveType = "IceCream", statLevel = 30 }, "Eis mit Kürbisgeschmack. Werte wie ein Herd von Level 30." },
	{ "pumpkin_counter", "Kürbis-Theke", "🎃", "Counters", "Counter", "Counter_Basic", 2, { counterBonus = 60 }, "Theke aus Kürbisholz. +60 Portionen pro Platz." },
	{ "pumpkin_table", "Kürbis-Tisch", "🎃", "Tables", "Table", "Table_Small", 1, { tableIncome = 15, decorValue = 4 }, "Ein Tisch aus einem Riesenkürbis. +15 % Einnahmen." },
	{ "pumpkin_chair", "Kürbis-Stuhl", "🎃", "Chairs", "Chair", "Chair_Wood", 1, { decorValue = 2 }, "Gemütlich, rund und orange." },
	{ "pumpkin_lantern", "Kürbis-Laterne", "🏮", "Decor", "Decor", "Deco_Lamp", 1, { decorValue = 12 }, "Flackert gruselig-gemütlich." },
	{ "pumpkin_scarecrow", "Vogelscheuche", "🌾", "Decor", "Decor", "Deco_Plant", 1, { decorValue = 15 }, "Bewacht dein Café. Zwinkert manchmal." },
}

for _, entry in PUMPKIN_LINE do
	local id, name, icon, category, objectType, builder, sizeX, extra, description = table.unpack(entry)
	local item: { [string]: any } = {
		name = name,
		description = description .. " (Kürbis-Fest)",
		icon = icon,
		category = category,
		objectType = objectType,
		sizeX = sizeX,
		sizeZ = 1,
		price = 0,
		level = 1,
		model = builder,
		tint = { PUMPKIN_ORANGE, PUMPKIN_PURPLE },
		giftOnly = true,
	}
	for key, value in extra do
		item[key] = value
	end
	if objectType == "Decor" then
		item.shopHint = ("🎃 Kürbis-Pass · ✨ %d Deko-Punkte"):format(extra.decorValue or 0)
	elseif objectType == "Table" or objectType == "Counter" then
		item.shopHint = "🎃 Kürbis-Pass · " .. description
	end
	Furniture.Items[id] = item
end

-- Kurzinfo für die Shop-Karte (Herde: Werte aus dem Level, Deko: Sterne-Punkte)
for _, item in Furniture.Items do
	if item.objectType == "Stove" and not item.shopHint then
		local speed, portions = Furniture.StoveStats(item.statLevel or item.level)
		item.shopHint = if (item.statLevel or item.level) <= 1
			then "Standard-Herd"
			else ("⚡ %d %% schneller · 🍽 +%d %%"):format(math.floor((1 - speed) * 100 + 0.5), math.floor((portions - 1) * 100 + 0.5))
	elseif item.objectType == "Decor" and item.decorValue and not item.shopHint then
		item.shopHint = ("✨ %d Deko-Punkte"):format(item.decorValue)
	end
end


-- Ids in die Einträge schreiben
for id, item in Furniture.Items do
	item.id = id
end
for id, style in Furniture.FloorStyles do
	style.id = id
end
for id, style in Furniture.WallStyles do
	style.id = id
end

local function byLevelThenPrice(a: any, b: any): boolean
	if a.level ~= b.level then
		return a.level < b.level
	end
	if a.price ~= b.price then
		return a.price < b.price
	end
	return a.id < b.id
end

function Furniture.GetItem(id: string): Item?
	return Furniture.Items[id]
end

function Furniture.GetItemsInCategory(category: string): { Item }
	local list = {}
	for _, item in Furniture.Items do
		-- Event-Deko nur zeigen, solange ihr Event läuft (bereits gekaufte bleibt im Café)
		if item.category == category and not item.shopHidden and (not item.event or Events.IsIdActive(item.event)) then
			table.insert(list, item)
		end
	end
	table.sort(list, byLevelThenPrice)
	return list
end

-- kind: "floor" | "wall"
function Furniture.GetStyle(kind: string, id: string): any
	if kind == "floor" then
		return Furniture.FloorStyles[id]
	elseif kind == "wall" then
		return Furniture.WallStyles[id]
	end
	return nil
end

function Furniture.GetStylesSorted(kind: string): { any }
	local source = if kind == "floor" then Furniture.FloorStyles else Furniture.WallStyles
	local list = {}
	for _, style in source do
		table.insert(list, style)
	end
	table.sort(list, byLevelThenPrice)
	return list
end

return Furniture
