--!strict
--[[
	EventPass  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/EventPass

	Event-Raum mit Battle Pass (erstes Event: 🎃 Kürbis-Fest).

	Zwei Event-Währungen (beide nur für dieses Event):
	  🎃 Kürbistaler  bezahlen die Kürbis-Gäste im Event-Raum. Damit schaltest du im Raum Herde,
	                 Theken, Tische und Gerichte frei und verbesserst die Herde.
	  🌰 Kürbiskerne  bekommst du zusätzlich pro Gast. Sie werden nie ausgegeben, sondern füllen
	                 den Kürbis-Pass (Stufe 1–30).
	Im Event-Raum gibt es KEIN Cash. Cash gibt es nur im Pass: jede Cash-Belohnung entspricht
	CashHours Stunden normaler Café-Einnahmen auf deinem Level (+ CashBonus).

	Pass: 3 Reihen pro Stufe
	  free     kostenlos         – am Ende (Stufe 30) der Anfänger-Herd fürs Café, 1 Café-Gast
	  premium  👑 Premium         – 1 Café-Gast, 2 Kürbis-Herde
	  plus     💎 Premium+        – 1 Café-Gast, am Ende der beste Herd (kocht alles)
	  (Robux-Produkte "eventPremium" und "eventPremiumPlus" in Configs/Monetization;
	   Premium+ enthält Premium.)

	Modelle: Herde/Theke/Tische/Stühle sind normale Möbel (Configs/Furniture, Ids "pumpkin_…").
	Eigene Modelle wie immer in ReplicatedStorage/Assets/Furniture/<Id> (z. B. pumpkin_grill).
	Gäste: Assets/Characters/Guest_<Gast-Id> (z. B. Guest_pumpkin_witch).
]]

local EventPass = {}

-- Aktuelles Event. start/finish = { Jahr, Monat, Tag } (UTC, einschließlich)
EventPass.Current = {
	id = "pumpkin",
	name = "Kürbis-Fest",
	icon = "🎃",
	coin = "Kürbistaler",
	coinIcon = "🎃", -- 🪙 kann Roblox nicht anzeigen (bleibt leer)
	seed = "Kürbiskerne",
	seedIcon = "🌰",
	description = "Koche Kürbis-Gerichte, bediene Kürbis-Gäste und schalte im Kürbis-Pass Herde, Rezepte und Gäste fürs Café frei!",
	start = { 2026, 10, 25 },
	finish = { 2026, 12, 6 },
	color = Color3.fromRGB(255, 130, 30),
	accent = Color3.fromRGB(120, 60, 160),
	plusColor = Color3.fromRGB(40, 170, 200),
}

-- In Roblox Studio ist das Event immer aktiv (zum Testen)
EventPass.ActiveInStudio = true

---------------------------------------------------------------------
-- Cash-Belohnungen im Pass
---------------------------------------------------------------------
-- Eine Cash-Belohnung "amount = 2" = 2 Stunden normale Café-Einnahmen deines Levels * CashBonus
EventPass.CashBonus = 1.25
EventPass.CafeGuestsPerHour = 360 -- grob: ein bedienter Gast alle 10 Sekunden
EventPass.CafeTipFactor = 1.2

-- Geschätzte Café-Einnahmen pro Stunde auf einem Level (Gerichte mit ~5 Minuten Kochzeit)
function EventPass.HourlyCash(level: number): number
	local l = math.max(1, level)
	local price = 5 * (1 + 0.5 * (l - 1)) * 1.09 ^ (l - 1) * (1 + 0.4 * math.log(1 + 300 / 60))
	return price * EventPass.CafeGuestsPerHour * EventPass.CafeTipFactor
end

function EventPass.CashReward(hours: number, level: number): number
	local cash = EventPass.HourlyCash(level) * hours * EventPass.CashBonus
	return math.max(100, math.floor(cash / 100 + 0.5) * 100)
end

---------------------------------------------------------------------
-- Raum
---------------------------------------------------------------------
EventPass.Room = {
	SizeX = 12, -- Felder
	SizeZ = 10,
	DoorZ = 8, -- Tür in der linken Wand auf dieser Feld-Zeile
	CounterCapacity = 30, -- Portionen pro Theke
	SpawnInterval = 7, -- Sekunden zwischen zwei neuen Gästen
	Patience = 90, -- so lange wartet ein Gast auf sein Gericht
	EatTime = 6,
	AwaySellInterval = 15, -- nicht im Raum: alle x Sekunden (geteilt durch Tische) wird 1 Portion verkauft
	OfflineMaxSeconds = 4 * 3600,
}

-- Feste Plätze im Raum: x/z = Feld. cost = Kürbistaler zum Freischalten (0 = von Anfang an da)
EventPass.Stoves = {
	{ slot = "stove1", item = "pumpkin_oven", x = 2, z = 1, cost = 0 },
	{ slot = "stove2", item = "pumpkin_fryer", x = 4, z = 1, cost = 150 },
	{ slot = "stove3", item = "pumpkin_cauldron", x = 6, z = 1, cost = 600 },
	{ slot = "stove4", item = "pumpkin_grill", x = 8, z = 1, cost = 1500 },
	{ slot = "stove5", item = "pumpkin_ice", x = 10, z = 1, cost = 3500 },
}

EventPass.Counters = {
	{ slot = "counter1", item = "pumpkin_counter", x = 2, z = 3, cost = 0 },
	{ slot = "counter2", item = "pumpkin_counter", x = 4, z = 3, cost = 80 },
	{ slot = "counter3", item = "pumpkin_counter", x = 6, z = 3, cost = 300 },
	{ slot = "counter4", item = "pumpkin_counter", x = 8, z = 3, cost = 800 },
	{ slot = "counter5", item = "pumpkin_counter", x = 10, z = 3, cost = 2000 },
}

-- Tische: Tisch auf (x, z), Stühle links (x-1) und rechts (x+1)
EventPass.Tables = {
	{ slot = "table1", item = "pumpkin_table", chair = "pumpkin_chair", x = 4, z = 6, cost = 0 },
	{ slot = "table2", item = "pumpkin_table", chair = "pumpkin_chair", x = 8, z = 6, cost = 50 },
	{ slot = "table3", item = "pumpkin_table", chair = "pumpkin_chair", x = 4, z = 9, cost = 200 },
	{ slot = "table4", item = "pumpkin_table", chair = "pumpkin_chair", x = 8, z = 9, cost = 600 },
	{ slot = "table5", item = "pumpkin_table", chair = "pumpkin_chair", x = 11, z = 6, cost = 1500 },
}

-- Herd-Verbesserung im Raum (mit Kürbistalern): Stufe 1–5.
-- Jede Stufe: -10 % Kochzeit, +25 % Portionen. Kosten = Basis * (1 + 0,5 * (Herd-Nummer - 1))
EventPass.StoveMaxLevel = 5
EventPass.StoveUpgradeCosts = { 200, 600, 1500, 4000 } -- Index = aktuelle Stufe (1->2, 2->3, …)
EventPass.StoveSpeedPerLevel = 0.1
EventPass.StovePortionsPerLevel = 0.25

-- Deko im Raum (immer da)
EventPass.Decor = {
	{ item = "pumpkin_lantern", x = 1, z = 1, rot = 0 },
	{ item = "pumpkin_lantern", x = 12, z = 1, rot = 0 },
	{ item = "pumpkin_scarecrow", x = 12, z = 3, rot = 1 },
	{ item = "deco_pumpkin", x = 1, z = 4, rot = 0 },
	{ item = "deco_pumpkin", x = 12, z = 9, rot = 0 },
	{ item = "pumpkin_lantern", x = 12, z = 10, rot = 0 },
	{ item = "pumpkin_lantern", x = 1, z = 10, rot = 0 },
}

---------------------------------------------------------------------
-- Event-Gerichte (Rezepte in Configs/Recipes mit event = "pumpkin", eventRoom = true)
--   stove    Herd-Item, auf dem es im Raum gekocht wird
--   cost     Kürbistaler zum Freischalten (0 = kommt mit dem Herd)
--   coins    Kürbistaler pro verkaufter Portion
--   seeds    Kürbiskerne (Pass) pro verkaufter Portion
--   portions Portionen pro Kochvorgang (Herd-Stufe 1)
---------------------------------------------------------------------
EventPass.Dishes = {
	{ id = "ev_muffins", stove = "pumpkin_oven", cost = 0, coins = 3, seeds = 1, portions = 4 },
	{ id = "ev_bread", stove = "pumpkin_oven", cost = 250, coins = 8, seeds = 2, portions = 10 },
	{ id = "ev_fries", stove = "pumpkin_fryer", cost = 0, coins = 4, seeds = 1, portions = 5 },
	{ id = "ev_donuts", stove = "pumpkin_fryer", cost = 800, coins = 12, seeds = 2, portions = 12 },
	{ id = "ev_soup", stove = "pumpkin_cauldron", cost = 0, coins = 6, seeds = 2, portions = 6 },
	{ id = "ev_potion", stove = "pumpkin_cauldron", cost = 2000, coins = 20, seeds = 3, portions = 14 },
	{ id = "ev_skewers", stove = "pumpkin_grill", cost = 0, coins = 10, seeds = 2, portions = 8 },
	{ id = "ev_sundae", stove = "pumpkin_ice", cost = 0, coins = 30, seeds = 4, portions = 18 },
}

-- Event-Zutaten pro Kochvorgang (Configs/Ingredients, im 🎃 Kürbis-Hof der Zutaten-Welt).
-- Nur im Event-Raum. Im Café kochen freigeschaltete Event-Rezepte mit normalen Zutaten
-- (Recipes.List[id].ingredients) – auch nach dem Event.
EventPass.DishIngredients = {
	ev_muffins = { fest_pumpkin = 2 },
	ev_bread = { fest_pumpkin = 3, fest_apple = 2 },
	ev_fries = { fest_pumpkin = 2, fest_maple = 1 },
	ev_donuts = { fest_maple = 3, fest_apple = 3 },
	ev_soup = { fest_pumpkin = 3, fest_apple = 1 },
	ev_potion = { fest_pumpkin = 4, fest_apple = 4, fest_maple = 5 },
	ev_skewers = { fest_pumpkin = 4, fest_maple = 2 },
	ev_sundae = { fest_pumpkin = 8, fest_apple = 6, fest_maple = 6 },
}
-- Beim ersten Betreten des Events: so viele Event-Zutaten zum Start
EventPass.StarterIngredients = { fest_pumpkin = 30, fest_apple = 15, fest_maple = 15 }
-- Nach dem Event: übrige Event-Zutaten werden in Toxin getauscht (1 Toxin pro so viele)
EventPass.LeftoverPerToxin = 20

---------------------------------------------------------------------
-- Gäste
---------------------------------------------------------------------
-- Gäste im Event-Raum (nur Kürbis-Gäste, zufällig). Eigene Figur: Assets/Characters/Guest_<id>
EventPass.RoomGuests = {
	{ id = "pumpkin_head", name = "Kürbiskopf", shirt = Color3.fromRGB(60, 120, 60), pants = Color3.fromRGB(70, 50, 40) },
	{ id = "pumpkin_witch", name = "Kürbis-Hexe", shirt = Color3.fromRGB(110, 50, 150), pants = Color3.fromRGB(40, 30, 60) },
	{ id = "pumpkin_scarecrow", name = "Vogelscheuche", shirt = Color3.fromRGB(200, 160, 80), pants = Color3.fromRGB(80, 90, 140) },
	{ id = "pumpkin_ghost", name = "Kürbisgeist", shirt = Color3.fromRGB(230, 230, 245), pants = Color3.fromRGB(200, 200, 220) },
	{ id = "pumpkin_bat", name = "Fledermaus-Kind", shirt = Color3.fromRGB(50, 40, 60), pants = Color3.fromRGB(30, 25, 40) },
	{ id = "pumpkin_cat", name = "Kürbis-Katze", shirt = Color3.fromRGB(40, 40, 50), pants = Color3.fromRGB(255, 140, 40) },
	{ id = "pumpkin_knight", name = "Kürbis-Ritter", shirt = Color3.fromRGB(170, 170, 185), pants = Color3.fromRGB(230, 120, 30) },
	{ id = "pumpkin_baker", name = "Kürbis-Bäckerin", shirt = Color3.fromRGB(250, 240, 225), pants = Color3.fromRGB(230, 130, 50) },
	{ id = "pumpkin_mummy", name = "Mumien-Kind", shirt = Color3.fromRGB(235, 225, 200), pants = Color3.fromRGB(215, 205, 180) },
	{ id = "pumpkin_wizard", name = "Kürbis-Zauberer", shirt = Color3.fromRGB(60, 50, 140), pants = Color3.fromRGB(40, 35, 90) },
}

-- Dauerhafte Event-Gäste fürs Hauptcafé (je Pass-Reihe einer). Kommen danach ab und zu als
-- besondere Gäste (Configs/Customers.Special) und bringen Extras. Figur: Guest_<id>
EventPass.CafeGuests = {
	pumpkin_farmer = { special = "PumpkinFarmer", name = "Kürbis-Bauer", icon = "🧑‍🌾", track = "free" },
	pumpkin_queen = { special = "PumpkinQueen", name = "Kürbis-Königin", icon = "👸", track = "premium" },
	pumpkin_count = { special = "PumpkinCount", name = "Graf Kürbisbart", icon = "🎩", track = "plus" },
}

---------------------------------------------------------------------
-- Pass: 30 Stufen, je Stufe 3 Belohnungen { free, premium, plus }.
-- Belohnung: { kind, amount?, id? }
--   cash (amount = Stunden Café-Einnahmen) | toxin | coins (Kürbistaler) | ingredients
--   item (Kürbis-Möbel fürs Café, im Shop unter 🎁) | recipe (dauerhaft fürs Café-Kochbuch)
--   guest (dauerhafter Café-Gast)
---------------------------------------------------------------------
local function cash(hours: number): any
	return { kind = "cash", amount = hours }
end
local function toxin(amount: number): any
	return { kind = "toxin", amount = amount }
end
local function coins(amount: number): any
	return { kind = "coins", amount = amount }
end
local function food(amount: number): any
	return { kind = "ingredients", amount = amount }
end
local function item(id: string): any
	return { kind = "item", id = id }
end
local function recipe(id: string): any
	return { kind = "recipe", id = id }
end
local function guest(id: string): any
	return { kind = "guest", id = id }
end

EventPass.Tiers = {
	{ free = coins(100), premium = toxin(10), plus = coins(300) }, -- 1
	{ free = food(20), premium = cash(2), plus = toxin(20) },
	{ free = cash(2), premium = item("pumpkin_lantern"), plus = food(60) },
	{ free = toxin(5), premium = coins(250), plus = cash(3) },
	{ free = item("pumpkin_chair"), premium = item("pumpkin_table"), plus = item("pumpkin_scarecrow") }, -- 5
	{ free = coins(200), premium = food(40), plus = toxin(30) },
	{ free = food(30), premium = toxin(15), plus = coins(600) },
	{ free = recipe("ev_fries"), premium = cash(2), plus = recipe("ev_muffins") },
	{ free = toxin(8), premium = coins(400), plus = cash(3) },
	{ free = item("pumpkin_counter"), premium = item("pumpkin_fryer"), plus = food(100) }, -- 10
	{ free = cash(2), premium = toxin(20), plus = coins(800) },
	{ free = coins(300), premium = food(60), plus = item("pumpkin_lantern") },
	{ free = food(40), premium = cash(3), plus = toxin(40) },
	{ free = toxin(10), premium = coins(600), plus = cash(4) },
	{ free = guest("pumpkin_farmer"), premium = item("pumpkin_table"), plus = item("pumpkin_ice") }, -- 15
	{ free = coins(400), premium = recipe("ev_bread"), plus = recipe("ev_donuts") },
	{ free = cash(2), premium = food(80), plus = coins(1200) },
	{ free = recipe("ev_soup"), premium = toxin(25), plus = food(120) },
	{ free = food(50), premium = coins(800), plus = cash(4) },
	{ free = item("pumpkin_table"), premium = guest("pumpkin_queen"), plus = item("pumpkin_counter") }, -- 20
	{ free = toxin(12), premium = cash(3), plus = toxin(60) },
	{ free = coins(500), premium = item("pumpkin_chair"), plus = coins(1500) },
	{ free = cash(3), premium = food(100), plus = recipe("ev_potion") },
	{ free = food(60), premium = toxin(30), plus = cash(5) },
	{ free = recipe("ev_skewers"), premium = coins(1000), plus = guest("pumpkin_count") }, -- 25
	{ free = item("pumpkin_lantern"), premium = cash(3), plus = food(150) },
	{ free = toxin(15), premium = food(120), plus = toxin(80) },
	{ free = cash(3), premium = item("pumpkin_scarecrow"), plus = cash(6) },
	{ free = food(80), premium = recipe("ev_sundae"), plus = item("pumpkin_chair") },
	-- Stufe 30: kostenlos = Anfänger-Herd, Premium = Hexenkessel, Premium+ = der beste Herd
	{ free = item("pumpkin_oven"), premium = item("pumpkin_cauldron"), plus = item("pumpkin_grill") }, -- 30
} :: { { free: any, premium: any, plus: any } }

EventPass.Tracks = { "free", "premium", "plus" }
EventPass.TrackKeys = { free = "f", premium = "p", plus = "x" }
EventPass.TrackNames = { free = "Kostenlos", premium = "👑 Premium", plus = "💎 Premium+" }

-- Kerne (verdient), die für Stufe n insgesamt nötig sind: 25, 60, 105, … (jede Stufe +10 mehr)
function EventPass.TierThreshold(tier: number): number
	if tier <= 0 then
		return 0
	end
	return tier * 25 + 5 * tier * (tier - 1)
end

-- Erreichte Stufe für so viele verdiente Kerne
function EventPass.TierFor(earned: number): number
	local tier = 0
	while tier < #EventPass.Tiers and earned >= EventPass.TierThreshold(tier + 1) do
		tier += 1
	end
	return tier
end

-- Darf der Spieler diese Reihe abholen? (Premium+ enthält Premium)
function EventPass.HasTrack(ev: any, track: string): boolean
	if track == "free" then
		return true
	elseif track == "premium" then
		return ev.premium == true or ev.plus == true
	elseif track == "plus" then
		return ev.plus == true
	end
	return false
end

---------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------
local function dateNumber(year: number, month: number, day: number): number
	return year * 10000 + month * 100 + day
end

function EventPass.IsActive(timestamp: number?): boolean
	local ok, isStudio = pcall(function()
		return game:GetService("RunService"):IsStudio()
	end)
	if EventPass.ActiveInStudio and ok and isStudio then
		return true
	end
	local date = os.date("!*t", timestamp or os.time()) :: any
	local today = dateNumber(date.year, date.month, date.day)
	local current = EventPass.Current
	return today >= dateNumber(current.start[1], current.start[2], current.start[3])
		and today <= dateNumber(current.finish[1], current.finish[2], current.finish[3])
end

-- Tage seit 1.1.1970 für ein Datum (unabhängig von Zeitzonen)
local function daysFromCivil(year: number, month: number, day: number): number
	local y = if month <= 2 then year - 1 else year
	local era = y // 400
	local yoe = y - era * 400
	local mp = (month + 9) % 12
	local doy = (153 * mp + 2) // 5 + day - 1
	local doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
	return era * 146097 + doe - 719468
end

-- Sekunden bis Event-Ende (UTC-Mitternacht nach dem letzten Tag)
function EventPass.SecondsLeft(timestamp: number?): number
	local finish = EventPass.Current.finish
	local endTime = (daysFromCivil(finish[1], finish[2], finish[3]) + 1) * 86400
	return math.max(0, endTime - (timestamp or os.time()))
end

function EventPass.Dish(id: string): any
	for _, dish in EventPass.Dishes do
		if dish.id == id then
			return dish
		end
	end
	return nil
end

function EventPass.DishesForStove(itemId: string): { any }
	local list = {}
	for _, dish in EventPass.Dishes do
		if dish.stove == itemId then
			table.insert(list, dish)
		end
	end
	return list
end

-- Index eines Herds im Raum (1–5)
function EventPass.StoveIndex(slot: string): number
	for index, entry in EventPass.Stoves do
		if entry.slot == slot then
			return index
		end
	end
	return 1
end

-- Kosten für die nächste Herd-Stufe (nil = schon Höchststufe)
function EventPass.StoveUpgradeCost(slot: string, level: number): number?
	local base = EventPass.StoveUpgradeCosts[level]
	if not base then
		return nil
	end
	return math.floor(base * (1 + 0.5 * (EventPass.StoveIndex(slot) - 1)) / 10 + 0.5) * 10
end

-- Kochzeit und Portionen eines Gerichts auf einer Herd-Stufe
function EventPass.CookParams(dish: any, cookTime: number, level: number): (number, number)
	local steps = math.clamp(math.floor(level or 1), 1, EventPass.StoveMaxLevel) - 1
	local time = math.max(1, math.floor(cookTime * (1 - EventPass.StoveSpeedPerLevel * steps) + 0.5))
	local portions = math.max(dish.portions + steps, math.floor(dish.portions * (1 + EventPass.StovePortionsPerLevel * steps) + 0.5))
	return time, portions
end

function EventPass.SlotInfo(slot: string): (any, string?)
	for _, entry in EventPass.Stoves do
		if entry.slot == slot then
			return entry, "stove"
		end
	end
	for _, entry in EventPass.Counters do
		if entry.slot == slot then
			return entry, "counter"
		end
	end
	for _, entry in EventPass.Tables do
		if entry.slot == slot then
			return entry, "table"
		end
	end
	return nil, nil
end

-- Kurzer Text für eine Belohnung (Recipes/Furniture werden vom Aufrufer übergeben, um Zyklen zu vermeiden)
function EventPass.RewardText(reward: any, recipes: any, furniture: any, level: number?): (string, string)
	local kind = reward.kind
	if kind == "cash" then
		if level then
			return "💰", ("%s Cash (≈ %d Std.)"):format(tostring(EventPass.CashReward(reward.amount, level)), reward.amount)
		end
		return "💰", ("Cash ≈ %d Std. Café"):format(reward.amount)
	elseif kind == "toxin" then
		return "🧪", ("%d Toxin"):format(reward.amount)
	elseif kind == "coins" then
		return EventPass.Current.coinIcon, ("%d Taler"):format(reward.amount)
	elseif kind == "ingredients" then
		return "🧺", ("%d Zutaten"):format(reward.amount)
	elseif kind == "item" then
		local entry = furniture and furniture.Items[reward.id]
		return if entry then entry.icon else "🎁", if entry then entry.name else reward.id
	elseif kind == "recipe" then
		local entry = recipes and recipes.List[reward.id]
		return if entry then entry.icon else "📜", ("Rezept: %s"):format(if entry then entry.name else reward.id)
	elseif kind == "guest" then
		local entry = EventPass.CafeGuests[reward.id]
		return if entry then entry.icon else "🧑", ("Café-Gast: %s"):format(if entry then entry.name else reward.id)
	end
	return "🎁", "Belohnung"
end

return EventPass
