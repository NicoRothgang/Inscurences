--[[
	Zombie-Café – Installer Teil 1 von 17
	Erzeugt von tools/build_installer.py – nicht von Hand bearbeiten.

	So geht's:
	  1. Roblox Studio: Reiter "Ansicht" (View) -> "Befehlsleiste" (Command Bar) einblenden
	  2. Den GESAMTEN Inhalt dieser Datei in die Befehlsleiste einfügen und Enter drücken
	  3. Im Output erscheint "[Installer] Teil 1/17 fertig"
	  4. Mit dem nächsten Teil weitermachen (Reihenfolge ist egal, aber alle Teile ausführen)

	Bestehende Skripte gleichen Namens werden ÜBERSCHRIEBEN.
	Enthaltene Skripte: Achievements, Customers, Daily, Economy, EventPass, Events, Furniture, GameConfig, Ingredients
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")
local _, recording = pcall(function()
	return ChangeHistoryService:TryBeginRecording("ZombieCafe Installer Teil 1")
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

-- Grundeinstellungen (nur Teil 1)
game:GetService("Players").CharacterAutoLoads = false
-- Ohne Avatar ist Streaming unpraktisch (Café/NPCs könnten fehlen)
pcall(function()
	workspace.StreamingEnabled = false
end)
do
	local assets = ensureFolder(game:GetService("ReplicatedStorage"), "Assets")
	for _, category in ipairs({"Plot", "Furniture", "Stoves", "Characters", "Effects", "Decor", "Dishes", "Pets", "Breakables", "UIIcons", "Eggs"}) do
		ensureFolder(assets, category)
	end
end

install("ReplicatedStorage", {"Shared", "Configs"}, "Achievements", "ModuleScript", [=[
--!strict
--[[
	Achievements  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Achievements

	Erfolge mit 5 Stufen (Bronze bis Diamant). Der Fortschritt wird aus den Spielerdaten
	berechnet (gleich auf Server und Client), eingesammelt wird per Knopf.
	Gespeichert: data.achievements[id] = höchste eingesammelte Stufe (fehlt = 0).

	Sammelbuch: data.collection.recipes[recipeId] = true (mindestens einmal gekocht),
	            data.collection.professions[professionId] = true (mindestens einmal infiziert).
]]

local Recipes = require(script.Parent.Recipes)
local ZombieStats = require(script.Parent.ZombieStats)
local Pets = require(script.Parent.Pets)

export type Achievement = {
	id: string,
	name: string,
	icon: string,
	text: string, -- %s = Ziel
	tiers: { number },
	value: (data: any) -> number,
}

local Achievements = {}

Achievements.TierNames = { "Bronze", "Silber", "Gold", "Platin", "Diamant" }
Achievements.TierIcons = { "🥉", "🥈", "🥇", "💠", "💎" }
Achievements.TierRewards = {
	{ cash = 500, toxin = 5 },
	{ cash = 3_000, toxin = 10 },
	{ cash = 15_000, toxin = 20 },
	{ cash = 75_000, toxin = 40 },
	{ cash = 300_000, toxin = 80 },
}

local function count(t: any): number
	local n = 0
	for _, value in t or {} do
		if value then
			n += 1
		end
	end
	return n
end

local function stat(name: string): (any) -> number
	return function(data: any): number
		return tonumber(data.stats and data.stats[name]) or 0
	end
end

local recipeTotal = 0
for _, recipe in Recipes.List do
	if recipe.source ~= "Event" then
		recipeTotal += 1
	end
end
local professionTotal = #ZombieStats.Professions
local hatTotal = #ZombieStats.Hats - 1 -- ohne "Kein Hut"

Achievements.List = {
	{ id = "served", name = "Gastgeber", icon = "🍽️", text = "Bediene %s Gäste", tiers = { 50, 500, 2_000, 10_000, 50_000 }, value = stat("customersServed") },
	{ id = "cooked", name = "Küchenchef", icon = "🍳", text = "Hole %s Gerichte vom Herd", tiers = { 25, 250, 1_000, 5_000, 20_000 }, value = stat("dishesCooked") },
	{ id = "earned", name = "Geldregen", icon = "💰", text = "Verdiene insgesamt %s Cash", tiers = { 10_000, 100_000, 1_000_000, 10_000_000, 100_000_000 }, value = stat("cashEarned") },
	{ id = "level", name = "Aufsteiger", icon = "⭐", text = "Erreiche Level %s", tiers = { 5, 10, 20, 35, 50 }, value = function(data: any): number
		return data.level or 1
	end },
	{ id = "infected", name = "Seuchenherd", icon = "🧪", text = "Infiziere %s Gäste", tiers = { 1, 10, 50, 200, 500 }, value = stat("infected") },
	{ id = "raids", name = "Plünderer", icon = "🗺️", text = "Gewinne %s Überfälle", tiers = { 1, 10, 50, 200, 1_000 }, value = stat("raidsWon") },
	{ id = "vip", name = "VIP-Service", icon = "🌟", text = "Bediene %s VIP-Gäste", tiers = { 1, 10, 50, 200, 1_000 }, value = stat("vipServed") },
	{ id = "wishes", name = "Gedankenleser", icon = "💭", text = "Erfülle %s Wunschgerichte", tiers = { 10, 100, 500, 2_000, 10_000 }, value = stat("wishesFulfilled") },
	{ id = "recipes", name = "Rezeptsammler", icon = "📖", text = "Koche %s verschiedene Rezepte", tiers = { 5, 15, 30, 45, recipeTotal }, value = function(data: any): number
		return count(data.collection and data.collection.recipes)
	end },
	{ id = "professions", name = "Zombie-Sammler", icon = "🧟", text = "Infiziere %s verschiedene Berufe", tiers = { 3, 6, 10, math.max(11, professionTotal - 2), professionTotal }, value = function(data: any): number
		return count(data.collection and data.collection.professions)
	end },
	{ id = "hats", name = "Hutmacher", icon = "🎩", text = "Besitze %s Hüte", tiers = { 1, 2, 3, 4, math.max(5, hatTotal) }, value = function(data: any): number
		local owned = 0
		for hatId, value in data.ownedHats or {} do
			if value and hatId ~= "None" then
				owned += 1
			end
		end
		return owned
	end },
	{ id = "likes", name = "Beliebt", icon = "❤️", text = "Bekomme %s Likes für dein Café", tiers = { 1, 10, 50, 250, 1_000 }, value = function(data: any): number
		return tonumber(data.social and data.social.likesReceived) or 0
	end },
	{ id = "petIndex", name = "Pet-Sammler", icon = "🐾", text = "Entdecke %s Pets im Index", tiers = { 5, 20, 50, 100, 200 }, value = function(data: any): number
		return count(data.petIndex)
	end },
	{ id = "goldenPets", name = "Goldschmied", icon = "✨", text = "Entdecke %s goldene Pets", tiers = { 1, 5, 15, 40, 100 }, value = function(data: any): number
		local golden = 0
		for key in data.petIndex or {} do
			if string.sub(key, -5) == "_gold" then
				golden += 1
			end
		end
		return golden
	end },
	{ id = "helper", name = "Helfende Hand", icon = "🤝", text = "Hilf %s Gästen in fremden Cafés", tiers = { 5, 50, 200, 1_000, 5_000 }, value = stat("helped") },
	{ id = "rebirth", name = "Wiedergeboren", icon = "♻️", text = "Werde %s-mal wiedergeboren", tiers = { 1, 2, 3, 5, 10 }, value = function(data: any): number
		return tonumber(data.rebirths) or 0
	end },
} :: { Achievement }

function Achievements.Get(id: string): Achievement?
	for _, achievement in Achievements.List do
		if achievement.id == id then
			return achievement
		end
	end
	return nil
end

-- (eingesammelte Stufe, erreichte Stufe, aktueller Wert, nächstes Ziel?)
function Achievements.Status(achievement: Achievement, data: any): (number, number, number, number?)
	local claimed = tonumber(data.achievements and data.achievements[achievement.id]) or 0
	local value = achievement.value(data)
	local reached = 0
	for tier, goal in achievement.tiers do
		if value >= goal then
			reached = tier
		end
	end
	local nextGoal = achievement.tiers[claimed + 1]
	return claimed, reached, value, nextGoal
end

-- Anzahl der Erfolge, deren nächste Stufe eingesammelt werden kann
function Achievements.ClaimableCount(data: any): number
	local total = 0
	for _, achievement in Achievements.List do
		local claimed, reached = Achievements.Status(achievement, data)
		if reached > claimed then
			total += 1
		end
	end
	return total
end

return Achievements
]=])

install("ReplicatedStorage", {"Shared", "Configs"}, "Customers", "ModuleScript", [=[
--!strict
--[[
	Customers  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Customers

	Gäste-Ablauf, Zufriedenheit und Café-Rating.

	Gäste: Jeder freie Sitzplatz wird schnell belegt (unabhängig von den Sternen).

	Rating (0..5) = Einrichtungs-Sterne + Speisekarten-Sterne:
	  Einrichtung = Deko-Punkte / DecorPerStar (max. DecorStars)
	  Speisekarte = angebotene Gerichte (freigeschaltet + passender Herd) / DishesPerStar (max. MenuStars)
	Mehr Sterne = Gäste zahlen mehr (StarPayBonus pro Stern).
	Zufriedenheit pro Gast: bedient -> 5 minus Wartezeit-Abzug (bis 2), Trinkgeld-Bonus bis +0.5;
	                        verärgert gegangen oder angegriffen -> 0
]]

local Customers = {}

Customers.MaxPerPlot = 40 -- Sicherheitsgrenze (eigentlich begrenzen die Sitzplätze)
Customers.SeatFillInterval = 3 -- Sekunden zwischen zwei neuen Gästen, solange Plätze frei sind
Customers.BaseSpawnInterval = 3 -- (alt, wird nur noch für den Start-Abstand genutzt)
Customers.MinSpawnInterval = 3
Customers.Patience = 75 -- Sekunden, die ein Gast auf Essen wartet
Customers.EatTime = 8 -- Sekunden Essen
Customers.TipFactor = 0.6 -- Trinkgeld = Preis * (Tip-Wert / 12) * TipFactor
Customers.XPPerServe = 2 -- XP pro serviertem Gericht (+ Preis / 50)
Customers.SatisfactionSmoothing = 0.08 -- wie stark ein einzelner Gast den Durchschnitt bewegt
Customers.MenuStars = 2 -- maximal so viele Sterne durch eine große Speisekarte
Customers.DishesPerStar = 3 -- so viele angebotene Gerichte ergeben +1 Stern (6 = volle 2 Sterne)
Customers.DecorStars = 3 -- maximal so viele Sterne durch Deko/Ausstattung
Customers.DecorPerStar = 15 -- so viele Einrichtungs-Punkte ergeben +1 Stern
Customers.FurniturePoints = 0.5 -- jedes Möbelstück ohne eigenen Deko-Wert (Tisch, Stuhl, Herd …) zählt so viel
Customers.StarPayBonus = 0.05 -- +5 % Einnahmen pro Stern (5 Sterne = +25 %)
-- Unbediente Gäste: jeder verärgert gegangene Gast kostet für eine Weile Sterne (stapelt sich)
Customers.AngryStarPenalty = 0.1 -- Stern-Abzug pro verärgertem Gast
Customers.CriticStarPenalty = 0.3 -- ... beim Restaurantkritiker
Customers.StarPenaltyMinutes = 30 -- so lange gilt ein Abzug
Customers.MaxStarPenalty = 1 -- mehr als so viele Sterne kann man dadurch nicht verlieren
Customers.ServedHeal = 0.05 -- jeder bediente Gast macht so viel vom Abzug wieder gut

-- Bestellungen: Jeder Gast bestellt beim Hinsetzen ein Gericht aus den freigeschalteten Rezepten
-- (für die ein passender Herd im Café steht) und zeigt es in einer Sprechblase.
-- Der Kellner bringt nur genau dieses Gericht – liegt es nicht auf der Theke, wartet der Gast.
Customers.WishChance = 1 -- Anteil der Gäste mit Bestellung (1 = alle)
Customers.WishBonus = 0 -- Aufpreis für das bestellte Gericht (0 = normaler Preis)
Customers.OrderFromCounterChance = 0.5 -- so oft wird etwas bestellt, das schon auf der Theke liegt
-- Was bestellt wird: Gerichte bis OrderNearLevels unter dem eigenen Level sind am beliebtesten
Customers.OrderNearLevels = 3
Customers.OrderWeightNear = 6 -- z. B. Level 9: Gerichte von Level 6–9
Customers.OrderWeightMid = 2.5 -- Level 3–5
Customers.OrderWeightOld = 1 -- ältere (Matschbrötchen & Co.) nur ab und zu

-- Besondere Gäste (chance = Wahrscheinlichkeit pro neuem Gast, ab minLevel)
--   VIP        wünscht sich immer etwas; mit Wunsch bedient zahlt er payMultiplier
--   Critic     schnell bedient (unter fastTime Sekunden) -> großer Zufriedenheits-Schub, sonst Abzug
--   Celebrity  zahlt payMultiplier; infiziert wird er zum seltenen Star-Zombie
Customers.Special = {
	VIP = { name = "VIP-Gast", icon = "⭐", chance = 0.08, minLevel = 3, payMultiplier = 3 },
	Critic = { name = "Restaurantkritiker", icon = "📝", chance = 0.04, minLevel = 5, fastTime = 30, boost = 0.4 },
	Celebrity = { name = "Promi", icon = "🌟", chance = 0.012, minLevel = 8, payMultiplier = 5 },
	-- Dauerhafte Event-Gäste (im Kürbis-Pass freischalten, Configs/EventPass.CafeGuests):
	-- zahlen immer mehr (alwaysPay) und lassen Zutaten (für deine neuesten Gerichte) bzw. Toxin da
	PumpkinFarmer = { name = "Kürbis-Bauer", icon = "🧑‍🌾", chance = 0.06, minLevel = 1, payMultiplier = 1.5, alwaysPay = true, eventGuest = "pumpkin_farmer", ingredients = 6, model = "pumpkin_farmer" },
	PumpkinQueen = { name = "Kürbis-Königin", icon = "👸", chance = 0.05, minLevel = 1, payMultiplier = 2, alwaysPay = true, eventGuest = "pumpkin_queen", ingredients = 8, model = "pumpkin_queen" },
	PumpkinCount = { name = "Graf Kürbisbart", icon = "🎩", chance = 0.05, minLevel = 1, payMultiplier = 3, alwaysPay = true, eventGuest = "pumpkin_count", ingredients = 10, toxin = 2, model = "pumpkin_count" },
} :: { [string]: any }

-- Spawn-Abstand für ein Rating (0..5)
function Customers.GetSpawnInterval(rating: number): number
	local t = math.clamp(rating / 5, 0, 1)
	return Customers.BaseSpawnInterval + (Customers.MinSpawnInterval - Customers.BaseSpawnInterval) * t
end

return Customers
]=])

install("ReplicatedStorage", {"Shared", "Configs"}, "Daily", "ModuleScript", [=[
--!strict
--[[
	Daily  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Daily

	"Stammgast-Bonus": tägliche Belohnung. Wer an aufeinanderfolgenden Tagen (UTC) einsammelt,
	steigt eine Stufe auf. Nach Tag 7 beginnt es wieder bei Tag 1. Ein verpasster Tag setzt zurück.
]]

local Daily = {}

Daily.Rewards = {
	{ cash = 100, toxin = 0 },
	{ cash = 200, toxin = 0 },
	{ cash = 0, toxin = 2 },
	{ cash = 400, toxin = 0 },
	{ cash = 0, toxin = 3 },
	{ cash = 800, toxin = 0 },
	{ cash = 1_000, toxin = 8 },
}

-- Tagesnummer (UTC) für einen Zeitstempel
function Daily.DayNumber(timestamp: number): number
	return timestamp // 86400
end

return Daily
]=])

install("ReplicatedStorage", {"Shared", "Configs"}, "Economy", "ModuleScript", [=[
--!strict
--[[
	Economy  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Economy

	Zentrale Wirtschaftswerte. Preise einzelner Möbel/Herde stehen in Furniture.
]]

export type Expansion = {
	sizeX: number, -- Café-Größe in Feldern nach dem Kauf
	sizeZ: number,
	cost: number, -- Cash
	level: number, -- benötigtes Café-Level
}

local Economy = {}

-- Startwerte für neue Spieler
Economy.StartCash = 500
Economy.StartToxin = 10
Economy.StartRating = 1 -- Café-Sterne (0 bis MaxRating), wird ab dem ersten Gast neu berechnet

-- Obergrenzen (Schutz gegen Überlauf / Fehler)
Economy.MaxCash = 999_999_999_999
Economy.MaxToxin = 9_999_999
Economy.MaxRating = 5

-- Wiedergeburt (ab RebirthLevel): Level, Cash, Rezept-Stufen und Café-Verbesserungen werden
-- zurückgesetzt, Café und Zombies bleiben. Jede Wiedergeburt: +RebirthIncomeBonus Einnahmen (dauerhaft)
-- und RebirthToxin Toxin als Geschenk.
Economy.RebirthLevel = 50
Economy.RebirthIncomeBonus = 0.1
Economy.RebirthToxin = 50

-- Verkaufen: Anteil des tatsächlich bezahlten Preises, der zurückerstattet wird
Economy.SellRatio = 0.5

-- Café-Erweiterungen in fester Reihenfolge (Größe wächst nach vorne/rechts)
-- Die letzte Stufe darf GameConfig.Plot.MaxCafeSize nicht überschreiten.
Economy.Expansions = {
	{ sizeX = 12, sizeZ = 12, cost = 5_000, level = 3 },
	{ sizeX = 14, sizeZ = 14, cost = 15_000, level = 6 },
	{ sizeX = 16, sizeZ = 16, cost = 40_000, level = 10 },
	{ sizeX = 18, sizeZ = 18, cost = 90_000, level = 15 },
	{ sizeX = 20, sizeZ = 20, cost = 200_000, level = 20 },
} :: { Expansion }

-- Nächste kaufbare Erweiterung für eine Café-Größe (nil = Maximum erreicht)
function Economy.GetNextExpansion(sizeX: number, sizeZ: number): (Expansion?, number?)
	for index, expansion in Economy.Expansions do
		if expansion.sizeX > sizeX or expansion.sizeZ > sizeZ then
			return expansion, index
		end
	end
	return nil, nil
end

return Economy
]=])

install("ReplicatedStorage", {"Shared", "Configs"}, "EventPass", "ModuleScript", [=[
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
]=])

install("ReplicatedStorage", {"Shared", "Configs"}, "Events", "ModuleScript", [=[
--!strict
--[[
	Events  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Events

	Saison-Events. Läuft ein Event (nach UTC-Datum), gibt es
	  - Event-Rezepte (Kochbuch-Reiter "Event", Recipes mit source = "Event")
	  - Event-Deko im Shop (Furniture-Items mit event = "<id>")
	  - einen Einnahmen-Bonus (incomeBonus) und ein Banner oben im Spiel
	Außerhalb des Zeitraums sind Event-Rezepte und -Deko gesperrt (Gekauftes bleibt stehen).

	start/finish = { Monat, Tag } (einschließlich). Darf über den Jahreswechsel gehen.
]]

export type Event = {
	id: string,
	name: string,
	icon: string,
	description: string,
	start: { number },
	finish: { number },
	incomeBonus: number,
	color: Color3,
}

local Events = {}

-- Hauptschalter: false = keine Events (kein Banner, keine Event-Rezepte/-Deko, kein Bonus).
-- Wird wieder eingeschaltet, sobald es das eigene Event-Café gibt (geplant: Weihnachten).
Events.Enabled = false

Events.List = {
	{
		id = "halloween",
		name = "Halloween-Spuknacht",
		icon = "🎃",
		description = "Gruselige Event-Rezepte, Kürbis-Deko und +10 % Einnahmen!",
		start = { 10, 15 },
		finish = { 11, 5 },
		incomeBonus = 0.1,
		color = Color3.fromRGB(255, 130, 30),
	},
	{
		id = "christmas",
		name = "Zombie-Weihnacht",
		icon = "🎄",
		description = "Frostige Event-Rezepte, Weihnachts-Deko und +10 % Einnahmen!",
		start = { 12, 10 },
		finish = { 1, 6 },
		incomeBonus = 0.1,
		color = Color3.fromRGB(80, 180, 110),
	},
	{
		id = "spring",
		name = "Frühlings-Moder",
		icon = "🌸",
		description = "Blühende Event-Rezepte, Blumen-Deko und +10 % Einnahmen!",
		start = { 3, 20 },
		finish = { 4, 20 },
		incomeBonus = 0.1,
		color = Color3.fromRGB(240, 140, 200),
	},
	{
		id = "summer",
		name = "Sommer-Grusel",
		icon = "🏖️",
		description = "Heiße Event-Rezepte, Strand-Deko und +10 % Einnahmen!",
		start = { 7, 1 },
		finish = { 8, 31 },
		incomeBonus = 0.1,
		color = Color3.fromRGB(80, 190, 240),
	},
} :: { Event }

local function dayOfYear(month: number, day: number): number
	return month * 100 + day
end

-- Läuft das Event zu diesem Zeitpunkt (UTC)?
function Events.IsActive(event: Event, timestamp: number?): boolean
	if not Events.Enabled then
		return false
	end
	local date = os.date("!*t", timestamp or os.time()) :: any
	local today = dayOfYear(date.month, date.day)
	local from = dayOfYear(event.start[1], event.start[2])
	local to = dayOfYear(event.finish[1], event.finish[2])
	if from <= to then
		return today >= from and today <= to
	end
	-- über den Jahreswechsel (z. B. 10.12. bis 6.1.)
	return today >= from or today <= to
end

function Events.Get(id: string): Event?
	for _, event in Events.List do
		if event.id == id then
			return event
		end
	end
	return nil
end

function Events.IsIdActive(id: string?, timestamp: number?): boolean
	if not id then
		return false
	end
	local event = Events.Get(id)
	return event ~= nil and Events.IsActive(event, timestamp)
end

-- Aktuell laufendes Event (oder nil)
function Events.GetActive(timestamp: number?): Event?
	for _, event in Events.List do
		if Events.IsActive(event, timestamp) then
			return event
		end
	end
	return nil
end

return Events
]=])

install("ReplicatedStorage", {"Shared", "Configs"}, "Furniture", "ModuleScript", [=[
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
]=])

install("ReplicatedStorage", {"Shared", "Configs"}, "GameConfig", "ModuleScript", [=[
--!strict
--[[
	GameConfig  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/GameConfig

	Technische Grundeinstellungen: Grid, Grundstücke, Kamera, Eingabe, Speichern, Netzwerk.
	Spielwerte (Preise, Startgeld, XP) liegen in Economy / Levels.
]]

local GameConfig = {}

GameConfig.Grid = {
	CellSize = 4, -- Studs pro Grid-Feld
}

GameConfig.Plot = {
	MaxPlots = 6, -- muss >= maximale Spielerzahl pro Server sein (Game Settings > Places > Max Players)
	Columns = 3, -- Grundstücke pro Reihe
	GroundCells = 30, -- Kantenlänge eines Grundstücks in Feldern (30 * 4 = 120 Studs)
	Spacing = 40, -- Abstand zwischen zwei Grundstücken in Studs
	GroundY = 0, -- Höhe der Gras-Oberfläche
	FloorHeight = 0.4, -- Dicke der Café-Bodenfliesen
	StartCafeSize = Vector2.new(10, 10), -- Startgröße des Cafés in Feldern (X, Z)
	MaxCafeSize = Vector2.new(20, 20), -- maximale Café-Größe nach allen Erweiterungen
	GraveyardWidth = 32, -- Wiese links neben dem Grundstück für den Zombie-Friedhof (gegenüber der Tür)
	CameraBoundsPadding = 12, -- Kamera-Fokus bleibt mind. so viele Studs innerhalb des Grundstücks
}

GameConfig.Build = {
	DoorCellZ = 3, -- Tür in der linken Wand, auf Höhe dieser Feld-Zeile (z)
	DoorReservedDepth = 2, -- so viele Felder hinter der Tür müssen frei bleiben (Eingang)
	MaxObjects = 150, -- maximale Anzahl platzierter Objekte pro Café (Performance)
	WallHeight = 10,
	WallThickness = 1,
	WindowEvery = 3, -- jedes n-te Wandfeld bekommt ein Fenster
	PathLength = 8, -- Weg von der Tür nach links (Studs), dann nach vorne zum Gehweg
}

GameConfig.Camera = {
	FieldOfView = 14, -- klein = fast orthografischer Look
	Pitch = 38, -- Neigung nach unten in Grad
	StartYaw = 45, -- horizontale Drehung in Grad (45 = klassische Iso-Ansicht)
	RotateStep = 90, -- Drehschritt der Dreh-Buttons
	MinDistance = 110, -- nah (reingezoomt)
	MaxDistance = 400, -- weit (rausgezoomt) – weiter verschwindet das Café aus der Sicht
	DefaultDistance = 310,
	PanSmoothing = 14, -- je höher, desto direkter folgt die Kamera
	DragSmoothing = 28, -- Glättung während Finger/Maus zieht
	ZoomSmoothing = 10,
	RotateSmoothing = 8,
	InertiaDamping = 5, -- Abbremsen nach dem Loslassen
	MaxInertiaSpeed = 250, -- Studs/s
	KeyboardPanSpeed = 70, -- Studs/s bei Standard-Zoom (WASD / Pfeiltasten)
	WheelZoomStep = 0.88, -- Faktor pro Mausrad-Raster
	ButtonZoomStep = 0.8, -- Faktor pro Zoom-Button-Druck
}

GameConfig.Input = {
	DragThreshold = 10, -- Pixel, ab denen aus einem Tap ein Drag wird
}

GameConfig.Data = {
	StoreName = "ZombieCafe_PlayerData_v1",
	KeyPrefix = "Player_",
	AutosaveInterval = 120, -- Sekunden
	LockTimeout = 360, -- Sekunden: älteres fremdes Session-Lock gilt als verwaist (muss > 2x AutosaveInterval sein)
	LockWaitAttempts = 5, -- so oft wird auf ein fremdes Lock gewartet, danach wird es übernommen
	LockWaitDelay = 6, -- Sekunden zwischen zwei Lock-Versuchen
	MaxRetries = 5, -- Wiederholungen bei DataStore-Fehlern
	RetryBaseDelay = 1, -- Sekunden, verdoppelt sich pro Versuch
	ShutdownTimeout = 25, -- maximale Wartezeit in BindToClose
	ClientWaitTimeout = 60, -- so lange wartet GetPlayerData auf geladene Daten
}

GameConfig.Net = {
	DefaultRate = 8, -- erlaubte Anfragen pro Sekunde und Remote
	DefaultBurst = 16, -- kurzzeitiger Puffer
}

return GameConfig
]=])

install("ReplicatedStorage", {"Shared", "Configs"}, "Ingredients", "ModuleScript", [=[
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
]=])

if type(recording) == "string" then
	pcall(function()
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end)
end
print(("[Installer] Teil 1/17 fertig: %d Skripte installiert, %d Fehler"):format(installed, failed))
