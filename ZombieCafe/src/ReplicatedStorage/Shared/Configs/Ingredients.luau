--!strict
--[[
	Ingredients  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Ingredients

	Zutaten und die Areas der Sammelwelt.
	Jedes Rezept braucht Zutaten (siehe Recipes: recipe.ingredients). Zutaten sammeln die Pets
	in der Sammelwelt: Sie bauen Zutatenquellen ab, die nach einer Weile nachwachsen.

	Area:
	  level/cost   Café-Level und Cash zum Freischalten (Startgebiet gratis)
	  ingredients  die 3 Zutaten, die es hier gibt
	  books        Kochbücher, deren Rezepte Zutaten von hier brauchen (siehe AreaForRecipe)
	  berechnet:   index (Reihenfolge), nodeHealth (Lebenspunkte einer Quelle, x1,9 je Gebiet),
	               drop ({ min, max } Zutaten pro abgebauter Quelle)
	  ground/accent/glow Farben für Boden, Deko und Laternenlicht (düster, gruselig)
]]

export type Ingredient = { id: string, name: string, icon: string, area: string }
export type NodeSize = {
	id: string,
	name: string,
	size: number,
	health: number,
	drop: number,
	weight: number,
}

export type Area = {
	id: string,
	index: number,
	name: string,
	icon: string,
	level: number,
	cost: number,
	ingredients: { string },
	nodeHealth: number,
	drop: { number },
	books: { string },
	ground: Color3,
	accent: Color3,
	glow: Color3, -- Laternenlicht
}

local Ingredients = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Gebiete in Reihenfolge. Lebenspunkte der Quellen, Ausbeute und Index werden unten berechnet.
-- books = Kochbücher, deren Rezepte hier Zutaten holen: ein Rezept nimmt das letzte passende
-- Gebiet, dessen Level nicht über dem Rezept-Level liegt (spätere Rezepte -> spätere Gebiete).
Ingredients.Areas = {
	{ id = "garden", name = "Friedhofsgarten", icon = "🌿", level = 1, cost = 0, ingredients = { "mud", "worm", "herb" }, books = { "Basics", "Event", "Loot" }, ground = rgb(62, 78, 52), accent = rgb(120, 100, 80), glow = rgb(255, 150, 60) },
	{ id = "bones", name = "Knochenacker", icon = "🦴", level = 3, cost = 2_500, ingredients = { "bone", "charcoal", "pepper" }, books = { "Grill", "Smoker" }, ground = rgb(108, 96, 80), accent = rgb(215, 205, 180), glow = rgb(255, 140, 60) },
	{ id = "crypt", name = "Gruftkeller", icon = "🍄", level = 5, cost = 10_000, ingredients = { "mushroom", "cobweb", "flour" }, books = { "Bakery", "Fried" }, ground = rgb(58, 52, 66), accent = rgb(170, 80, 90), glow = rgb(190, 120, 255) },
	{ id = "pumpkin", name = "Kürbisacker", icon = "🎃", level = 8, cost = 25_000, ingredients = { "pumpkin", "wax", "ravenberry" }, books = { "Basics", "Bakery" }, ground = rgb(70, 58, 40), accent = rgb(230, 120, 30), glow = rgb(255, 140, 40) },
	{ id = "ghostwood", name = "Geisterwald", icon = "🌲", level = 10, cost = 50_000, ingredients = { "ectoplasm", "moonmoss", "mistleaf" }, books = { "Grill", "Fried" }, ground = rgb(45, 58, 55), accent = rgb(170, 220, 210), glow = rgb(170, 255, 230) },
	{ id = "swamp", name = "Giftsumpf", icon = "🐸", level = 12, cost = 90_000, ingredients = { "slime", "rice", "frogspawn" }, books = { "Witch", "Wok" }, ground = rgb(48, 64, 42), accent = rgb(120, 200, 70), glow = rgb(150, 255, 80) },
	{ id = "ghosttown", name = "Geisterstadt", icon = "🏚️", level = 16, cost = 160_000, ingredients = { "rustnail", "oldbread", "bell" }, books = { "Basics", "Wok", "Smoker" }, ground = rgb(60, 58, 62), accent = rgb(200, 180, 140), glow = rgb(255, 200, 120) },
	{ id = "desert", name = "Knochenwüste", icon = "🏜️", level = 19, cost = 260_000, ingredients = { "gravesand", "cactus", "desertskull" }, books = { "Grill", "Smoker" }, ground = rgb(120, 100, 70), accent = rgb(230, 200, 150), glow = rgb(255, 170, 80) },
	{ id = "frost", name = "Frostgruft", icon = "❄️", level = 22, cost = 400_000, ingredients = { "ice", "frostberry", "ghostmilk" }, books = { "Ice", "Smoker" }, ground = rgb(118, 132, 152), accent = rgb(150, 200, 235), glow = rgb(140, 220, 255) },
	{ id = "mansion", name = "Spukvilla", icon = "🏰", level = 26, cost = 650_000, ingredients = { "spookdust", "ghosttea", "nightjam" }, books = { "Bakery", "Fried", "Witch" }, ground = rgb(55, 45, 55), accent = rgb(160, 90, 140), glow = rgb(220, 140, 255) },
	{ id = "moon", name = "Mondkrater", icon = "🌑", level = 29, cost = 1_000_000, ingredients = { "moonrock", "stardust", "mooncheese" }, books = { "Ice", "Basics" }, ground = rgb(90, 92, 105), accent = rgb(220, 220, 240), glow = rgb(200, 210, 255) },
	{ id = "lab", name = "Labor-Ruinen", icon = "⚡", level = 32, cost = 1_500_000, ingredients = { "plasma", "crystal", "gear" }, books = { "Lab", "Grill", "Basics" }, ground = rgb(68, 72, 80), accent = rgb(70, 220, 130), glow = rgb(90, 255, 160) },
	{ id = "abyss", name = "Schattenschlucht", icon = "🕳️", level = 36, cost = 2_300_000, ingredients = { "shadow", "voidsalt", "eyeflower" }, books = { "Witch", "Wok", "Fried" }, ground = rgb(35, 30, 45), accent = rgb(120, 80, 200), glow = rgb(150, 90, 255) },
	{ id = "cave", name = "Kristallhöhle", icon = "💎", level = 39, cost = 3_500_000, ingredients = { "amethyst", "glowshroom", "gemshard" }, books = { "Smoker", "Ice", "Lab", "Bakery" }, ground = rgb(50, 48, 70), accent = rgb(140, 220, 255), glow = rgb(120, 230, 255) },
	{ id = "volcano", name = "Drachenvulkan", icon = "🐉", level = 42, cost = 5_000_000, ingredients = { "scale", "lavachili", "feather" }, books = { "Grill", "Fried", "Basics", "Wok", "Ice" }, ground = rgb(52, 34, 32), accent = rgb(230, 95, 30), glow = rgb(255, 110, 40) },
	{ id = "underworld", name = "Unterwelt", icon = "🔱", level = 46, cost = 7_500_000, ingredients = { "soulfire", "hellpepper", "obsidian" }, books = { "Basics", "Witch", "Wok", "Smoker", "Bakery", "Ice", "Lab" }, ground = rgb(40, 20, 25), accent = rgb(200, 40, 60), glow = rgb(255, 60, 60) },
	{ id = "heaven", name = "Geisterhimmel", icon = "☁️", level = 50, cost = 12_000_000, ingredients = { "ghostcloud", "halo", "angeldust" }, books = { "Ice", "Lab" }, ground = rgb(150, 150, 175), accent = rgb(255, 240, 200), glow = rgb(255, 250, 210) },
} :: { Area }

-- Index, Lebenspunkte (x1,9 pro Gebiet) und Ausbeute berechnen
for index, area in Ingredients.Areas do
	area.index = index
	area.nodeHealth = math.floor(20 * 1.9 ^ (index - 1) / 5 + 0.5) * 5
	area.drop = { 2 + index // 5, 4 + index // 4 }
end

Ingredients.List = {
	mud = { name = "Matsch", icon = "🟤", area = "garden" },
	worm = { name = "Gummiwurm", icon = "🐛", area = "garden" },
	herb = { name = "Moorkraut", icon = "🌿", area = "garden" },
	bone = { name = "Knochen", icon = "🦴", area = "bones" },
	charcoal = { name = "Grillkohle", icon = "⚫", area = "bones" },
	pepper = { name = "Grabpfeffer", icon = "🌶️", area = "bones" },
	mushroom = { name = "Gruftpilz", icon = "🍄", area = "crypt" },
	cobweb = { name = "Spinnweben", icon = "🕸️", area = "crypt" },
	flour = { name = "Modermehl", icon = "🌾", area = "crypt" },
	pumpkin = { name = "Gruselkürbis", icon = "🎃", area = "pumpkin" },
	wax = { name = "Kerzenwachs", icon = "🕯️", area = "pumpkin" },
	ravenberry = { name = "Rabenbeere", icon = "🍒", area = "pumpkin" },
	ectoplasm = { name = "Ektoplasma", icon = "💧", area = "ghostwood" },
	moonmoss = { name = "Mondmoos", icon = "🌙", area = "ghostwood" },
	mistleaf = { name = "Nebelblatt", icon = "🍃", area = "ghostwood" },
	slime = { name = "Schleim", icon = "🟢", area = "swamp" },
	rice = { name = "Sumpfreis", icon = "🍚", area = "swamp" },
	frogspawn = { name = "Froschlaich", icon = "🐸", area = "swamp" },
	rustnail = { name = "Rostnagel", icon = "🔩", area = "ghosttown" },
	oldbread = { name = "Uraltbrot", icon = "🍞", area = "ghosttown" },
	bell = { name = "Spukglocke", icon = "🔔", area = "ghosttown" },
	gravesand = { name = "Grabsand", icon = "⏳", area = "desert" },
	cactus = { name = "Geisterkaktus", icon = "🌵", area = "desert" },
	desertskull = { name = "Wüstenschädel", icon = "💀", area = "desert" },
	ice = { name = "Eiskristall", icon = "🧊", area = "frost" },
	frostberry = { name = "Frostbeere", icon = "🍇", area = "frost" },
	ghostmilk = { name = "Geistermilch", icon = "🥛", area = "frost" },
	spookdust = { name = "Spukstaub", icon = "🌫️", area = "mansion" },
	ghosttea = { name = "Geistertee", icon = "🍂", area = "mansion" },
	nightjam = { name = "Nachtmarmelade", icon = "🍯", area = "mansion" },
	moonrock = { name = "Mondgestein", icon = "🌑", area = "moon" },
	stardust = { name = "Sternenstaub", icon = "⭐", area = "moon" },
	mooncheese = { name = "Mondkäse", icon = "🧀", area = "moon" },
	plasma = { name = "Plasma", icon = "⚡", area = "lab" },
	crystal = { name = "Kristall", icon = "💎", area = "lab" },
	gear = { name = "Zahnrad", icon = "⚙️", area = "lab" },
	shadow = { name = "Schattenessenz", icon = "🖤", area = "abyss" },
	voidsalt = { name = "Abgrundsalz", icon = "🧂", area = "abyss" },
	eyeflower = { name = "Augenblume", icon = "👁️", area = "abyss" },
	amethyst = { name = "Amethyst", icon = "🔮", area = "cave" },
	glowshroom = { name = "Leuchtpilz", icon = "🍄", area = "cave" },
	gemshard = { name = "Edelsteinsplitter", icon = "💠", area = "cave" },
	scale = { name = "Drachenschuppe", icon = "🐉", area = "volcano" },
	lavachili = { name = "Lava-Chili", icon = "🔥", area = "volcano" },
	feather = { name = "Phönixfeder", icon = "✨", area = "volcano" },
	soulfire = { name = "Seelenfeuer", icon = "💜", area = "underworld" },
	hellpepper = { name = "Höllenpfeffer", icon = "🌶️", area = "underworld" },
	obsidian = { name = "Obsidian", icon = "⬛", area = "underworld" },
	ghostcloud = { name = "Geisterwolke", icon = "☁️", area = "heaven" },
	halo = { name = "Heiligenschein", icon = "😇", area = "heaven" },
	angeldust = { name = "Engelsstaub", icon = "🌟", area = "heaven" },
	-- Event-Zutaten (nur im Event-Hof, nur für Event-Gerichte im Event-Raum)
	fest_pumpkin = { name = "Festkürbis", icon = "🟠", area = "festfarm", event = "pumpkin" },
	fest_apple = { name = "Herbstapfel", icon = "🍎", area = "festfarm", event = "pumpkin" },
	fest_maple = { name = "Ahornsirup", icon = "🍁", area = "festfarm", event = "pumpkin" },
} :: { [string]: any }

for id, ingredient in Ingredients.List do
	ingredient.id = id
end

-- Event-Hof (Sammelwelt, Portal am Start-Platz): nur während des Events offen, kein Tor.
-- Wird NICHT in Ingredients.Areas geführt (kein Freischalten, kein Offline-Sammeln).
-- Leichte Haufen, damit auch neue Spieler mit schwachen Pets gut sammeln.
Ingredients.EventField = {
	id = "festfarm",
	event = "pumpkin",
	index = 0,
	name = "Kürbis-Hof",
	icon = "🎃",
	level = 1,
	cost = 0,
	ingredients = { "fest_pumpkin", "fest_apple", "fest_maple" },
	nodeHealth = 40,
	drop = { 3, 6 },
	books = {},
	ground = rgb(86, 72, 44),
	accent = rgb(255, 140, 40),
	glow = rgb(255, 160, 60),
} :: any

-- Start-Paket für neue Spieler (damit man sofort kochen kann)
Ingredients.Starter = { mud = 40, worm = 30, herb = 20 }

-- Offline-Sammeln: Pets sammeln im zuletzt besuchten Gebiet weiter – langsamer und begrenzt
-- Größen der Zutatenhaufen im Sammelfeld (wie Münzen bei Pet-Simulatoren):
-- größer = mehr Leben, aber auch mehr Zutaten. weight = Anteil im Feld
Ingredients.NodeSizes = {
	{ id = "small", name = "Klein", size = 3, health = 1, drop = 1, weight = 55 },
	{ id = "medium", name = "Mittel", size = 4.6, health = 1.8, drop = 2, weight = 30 },
	{ id = "big", name = "Groß", size = 6.8, health = 3.4, drop = 4, weight = 15 },
} :: { NodeSize }

Ingredients.OfflineRate = 0.25
Ingredients.OfflineMaxSeconds = 2 * 3600

-- Maximaler Lagerbestand je Zutat
Ingredients.MaxStack = 99_999

function Ingredients.GetArea(id: string): Area?
	for _, area in Ingredients.Areas do
		if area.id == id then
			return area
		end
	end
	return nil
end

-- Gebiet, aus dem ein Rezept seine Zutaten holt: das letzte Gebiet mit diesem Kochbuch,
-- dessen Level nicht über dem Rezept-Level liegt
function Ingredients.AreaForRecipe(book: string, level: number): Area
	local best: Area? = nil
	for _, area in Ingredients.Areas do
		if table.find(area.books, book) and area.level <= level then
			best = area
		end
	end
	if best then
		return best
	end
	for _, area in Ingredients.Areas do
		if table.find(area.books, book) then
			return area
		end
	end
	return Ingredients.Areas[1]
end

-- Kurztext für eine Zutatenliste, z. B. "🟤3 🐛1"
function Ingredients.Format(list: { [string]: number }?): string
	local parts = {}
	local ids = {}
	for id in list or {} do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		local ingredient = Ingredients.List[id]
		table.insert(parts, ("%s%d"):format(if ingredient then ingredient.icon else "?", (list :: any)[id]))
	end
	return table.concat(parts, " ")
end

-- Wie oft reichen die Zutaten für dieses Rezept? (keine Zutaten nötig = math.huge)
function Ingredients.TimesAvailable(stock: { [string]: number }?, list: { [string]: number }?): number
	local times = math.huge
	for id, amount in list or {} do
		if amount > 0 then
			times = math.min(times, math.floor((if stock then stock[id] or 0 else 0) / amount))
		end
	end
	return times
end

-- Zutaten als Text mit Namen statt Emojis, z. B. "Matsch 3 · Gummiwurm 1".
-- stock angegeben: fehlende Zutaten rot (RichText)
function Ingredients.FormatNames(list: { [string]: number }?, stock: { [string]: number }?): string
	local ids = {}
	for id in list or {} do
		table.insert(ids, id)
	end
	table.sort(ids)
	local parts = {}
	for _, id in ids do
		local ingredient = Ingredients.List[id]
		local amount = (list :: any)[id]
		local text = ("%s %d"):format(if ingredient then ingredient.name else id, amount)
		if stock and (stock[id] or 0) < amount then
			text = ('<font color="#E0463C">%s</font>'):format(text)
		end
		table.insert(parts, text)
	end
	return table.concat(parts, " · ")
end

-- Hat der Spieler genug Zutaten? Rückgabe: (ja, fehlender Text?)
function Ingredients.HasEnough(stock: { [string]: number }?, list: { [string]: number }?): (boolean, string?)
	local missing = {}
	for id, amount in list or {} do
		local have = if stock then stock[id] or 0 else 0
		if have < amount then
			local ingredient = Ingredients.List[id]
			table.insert(missing, ("%s %s (%d/%d)"):format(if ingredient then ingredient.icon else "?", if ingredient then ingredient.name else id, have, amount))
		end
	end
	if #missing > 0 then
		return false, table.concat(missing, ", ")
	end
	return true, nil
end

return Ingredients
