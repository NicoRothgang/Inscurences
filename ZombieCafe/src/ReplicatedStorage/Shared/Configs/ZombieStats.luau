--!strict
--[[
	ZombieStats  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/ZombieStats

	Gäste-Berufe, Werte, Infektionskosten, Energy-Regeln, Hüte und Spezial-Zombies.

	Werte jedes Gastes/Zombies:
	  energy  50..1250  (Arbeitskraft; Kochen/Servieren verbraucht Energy)
	  tip     1..12     (Trinkgeld beim Servieren)
	  speed   1..12     (Laufgeschwindigkeit)
	  attack  1..12     (Stärke bei Überfällen)
]]

export type Stats = { energy: number, tip: number, speed: number, attack: number }

export type Profession = {
	id: string,
	name: string,
	icon: string,
	rarity: string, -- "Common" | "Uncommon" | "Rare"
	minLevel: number, -- ab diesem Café-Level kommen solche Gäste
	weight: number, -- Häufigkeit innerhalb der Seltenheit
	shirt: Color3,
	pants: Color3,
	hat: string, -- Hut-Modell (siehe RigBuilder)
	bias: { [string]: number }, -- Bonus auf einzelne Werte
	perk: Perk?, -- besondere Fähigkeit des Berufs (wirkt beim Zombie)
}

-- Fähigkeiten der Berufe. kind:
--   cookSpeed     Koch: kocht um value schneller (0.15 = 15 %)
--   cookPortions  Koch: +value Portionen (Anteil)
--   cookFresh     Koch: Gericht bleibt value länger frisch
--   ingredientSave Koch: Chance value, dass keine Zutaten verbraucht werden
--   tipBonus      Kellner: +value Trinkgeld
--   payBonus      Kellner: Gast zahlt +value mehr für das Gericht
--   starHeal      Kellner: bediente Gäste machen value-mal mehr Stern-Abzug gut
--   toxinChance   Kellner: Chance value auf +1 Toxin pro Gast
--   walkSpeed     läuft value schneller
--   energySaver   verbraucht value weniger Energie
--   regen         erholt sich value schneller
--   zombieXP      sammelt value mehr Zombie-Erfahrung
--   raidAttack    +value Stärke bei Überfällen
export type Perk = { kind: string, value: number, text: string }

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local ZombieStats = {}

ZombieStats.StatMin = 1
ZombieStats.StatMax = 12
ZombieStats.EnergyMin = 50
ZombieStats.EnergyMax = 1250

-- Wahrscheinlichkeit der Seltenheiten (Rare erst ab Level der jeweiligen Berufe)
ZombieStats.RarityWeights = { Common = 65, Uncommon = 28, Rare = 7 }

-- Wertebereiche je Seltenheit
ZombieStats.RarityRanges = {
	Common = { stat = { 1, 5 }, energy = { 50, 400 } },
	Uncommon = { stat = { 3, 8 }, energy = { 250, 750 } },
	Rare = { stat = { 6, 12 }, energy = { 600, 1250 } },
}

ZombieStats.Professions = {
	{ id = "student", name = "Student", icon = "🎒", rarity = "Common", minLevel = 1, weight = 10, shirt = rgb(90, 140, 220), pants = rgb(60, 70, 110), hat = "Cap", bias = { speed = 1 },
		perk = { kind = "zombieXP", value = 0.5, text = "📚 Lernt schnell: +50 % Zombie-Erfahrung" } },
	{ id = "postman", name = "Postbote", icon = "📮", rarity = "Common", minLevel = 1, weight = 8, shirt = rgb(250, 210, 60), pants = rgb(50, 60, 120), hat = "Cap", bias = { energy = 100 },
		perk = { kind = "walkSpeed", value = 0.2, text = "📮 Kennt jeden Weg: läuft 20 % schneller" } },
	{ id = "grandpa", name = "Opa", icon = "👴", rarity = "Common", minLevel = 1, weight = 6, shirt = rgb(150, 120, 90), pants = rgb(100, 90, 80), hat = "Beanie", bias = { tip = 1 },
		perk = { kind = "tipBonus", value = 0.25, text = "👴 Charmeur: +25 % Trinkgeld beim Servieren" } },
	{ id = "tourist", name = "Touristin", icon = "📷", rarity = "Common", minLevel = 1, weight = 8, shirt = rgb(240, 120, 160), pants = rgb(240, 230, 200), hat = "SunHat", bias = { tip = 2 },
		perk = { kind = "payBonus", value = 0.1, text = "📷 Weltgewandt: Gäste zahlen 10 % mehr" } },
	{ id = "chef", name = "Köchin", icon = "🧑‍🍳", rarity = "Uncommon", minLevel = 2, weight = 8, shirt = rgb(245, 245, 245), pants = rgb(60, 60, 60), hat = "ChefHat", bias = { tip = 1, energy = 100 },
		perk = { kind = "cookSpeed", value = 0.15, text = "🧑‍🍳 Profiköchin: kocht 15 % schneller" } },
	{ id = "builder", name = "Bauarbeiter", icon = "👷", rarity = "Uncommon", minLevel = 3, weight = 8, shirt = rgb(255, 140, 40), pants = rgb(70, 90, 140), hat = "HardHat", bias = { energy = 150, attack = 1 },
		perk = { kind = "energySaver", value = 0.3, text = "👷 Zäh: braucht 30 % weniger Energie" } },
	{ id = "police", name = "Polizist", icon = "👮", rarity = "Uncommon", minLevel = 4, weight = 6, shirt = rgb(60, 90, 170), pants = rgb(30, 40, 80), hat = "PoliceCap", bias = { attack = 2 },
		perk = { kind = "raidAttack", value = 0.3, text = "👮 Einsatzkraft: +30 % Stärke bei Überfällen" } },
	{ id = "doctor", name = "Ärztin", icon = "🩺", rarity = "Uncommon", minLevel = 5, weight = 6, shirt = rgb(220, 240, 240), pants = rgb(120, 190, 190), hat = "None", bias = { energy = 200 },
		perk = { kind = "regen", value = 0.5, text = "🩺 Kennt sich aus: erholt sich 50 % schneller" } },
	{ id = "athlete", name = "Sportlerin", icon = "🏃", rarity = "Uncommon", minLevel = 6, weight = 6, shirt = rgb(230, 60, 60), pants = rgb(40, 40, 40), hat = "Headband", bias = { speed = 3 },
		perk = { kind = "walkSpeed", value = 0.35, text = "🏃 Sprinterin: läuft 35 % schneller" } },
	{ id = "rockstar", name = "Rockstar", icon = "🎸", rarity = "Rare", minLevel = 7, weight = 5, shirt = rgb(30, 30, 30), pants = rgb(80, 30, 100), hat = "Mohawk", bias = { tip = 3 },
		perk = { kind = "tipBonus", value = 0.5, text = "🎸 Star-Bonus: +50 % Trinkgeld beim Servieren" } },
	{ id = "ninja", name = "Ninja", icon = "🥷", rarity = "Rare", minLevel = 10, weight = 4, shirt = rgb(35, 35, 45), pants = rgb(35, 35, 45), hat = "Mask", bias = { speed = 2, attack = 2 },
		perk = { kind = "raidAttack", value = 0.5, text = "🥷 Schattenkämpfer: +50 % Stärke bei Überfällen" } },
	{ id = "skater", name = "Skaterin", icon = "🛹", rarity = "Uncommon", minLevel = 12, weight = 6, shirt = rgb(255, 150, 50), pants = rgb(90, 120, 70), hat = "Cap", bias = { speed = 3 },
		perk = { kind = "walkSpeed", value = 0.5, text = "🛹 Rollt durchs Café: läuft 50 % schneller" } },
	{ id = "astronaut", name = "Astronautin", icon = "🚀", rarity = "Rare", minLevel = 14, weight = 3, shirt = rgb(235, 235, 240), pants = rgb(200, 200, 210), hat = "Helmet", bias = { energy = 200, attack = 1, speed = 1, tip = 1 },
		perk = { kind = "energySaver", value = 0.5, text = "🚀 Schwerelos: braucht 50 % weniger Energie" } },
	{ id = "firefighter", name = "Feuerwehrmann", icon = "🧑‍🚒", rarity = "Uncommon", minLevel = 16, weight = 6, shirt = rgb(200, 40, 40), pants = rgb(170, 30, 30), hat = "HardHat", bias = { energy = 200, attack = 1 },
		perk = { kind = "cookFresh", value = 0.5, text = "🧑‍🚒 Brandschutz: Gerichte bleiben 50 % länger frisch" } },
	{ id = "gardener", name = "Gärtnerin", icon = "🌻", rarity = "Uncommon", minLevel = 18, weight = 6, shirt = rgb(90, 160, 80), pants = rgb(70, 120, 60), hat = "SunHat", bias = { energy = 150 },
		perk = { kind = "ingredientSave", value = 0.25, text = "🌻 Eigener Garten: 25 % Chance, keine Zutaten zu verbrauchen" } },
	{ id = "clown", name = "Clown", icon = "🤡", rarity = "Uncommon", minLevel = 20, weight = 5, shirt = rgb(240, 80, 160), pants = rgb(80, 160, 240), hat = "Party", bias = { tip = 2 },
		perk = { kind = "starHeal", value = 2, text = "🤡 Gute Laune: bediente Gäste heben die Sterne 3× so stark" } },
	{ id = "detective", name = "Detektiv", icon = "🕵️", rarity = "Uncommon", minLevel = 23, weight = 5, shirt = rgb(200, 170, 120), pants = rgb(120, 90, 60), hat = "Top", bias = { tip = 1, speed = 1 },
		perk = { kind = "toxinChance", value = 0.08, text = "🕵️ Spürnase: 8 % Chance auf +1 🧪 pro Gast" } },
	{ id = "pirate", name = "Pirat", icon = "🏴‍☠️", rarity = "Rare", minLevel = 26, weight = 4, shirt = rgb(240, 240, 230), pants = rgb(40, 40, 40), hat = "Top", bias = { attack = 2, tip = 2 },
		perk = { kind = "payBonus", value = 0.2, text = "🏴‍☠️ Beutezug: Gäste zahlen 20 % mehr" } },
	{ id = "scientist", name = "Wissenschaftlerin", icon = "🔬", rarity = "Rare", minLevel = 30, weight = 4, shirt = rgb(245, 245, 250), pants = rgb(90, 60, 130), hat = "None", bias = { energy = 250 },
		perk = { kind = "cookPortions", value = 0.2, text = "🔬 Formel verfeinert: +20 % Portionen beim Kochen" } },
	{ id = "wizard", name = "Zauberer", icon = "🧙", rarity = "Rare", minLevel = 35, weight = 3, shirt = rgb(40, 50, 140), pants = rgb(40, 50, 140), hat = "Top", bias = { energy = 200, tip = 2 },
		perk = { kind = "cookSpeed", value = 0.3, text = "🧙 Kochzauber: kocht 30 % schneller" } },
} :: { Profession }

-- Fähigkeit eines Zombies (aus seinem früheren Beruf; Spezial-Zombies haben keine)
function ZombieStats.PerkOf(zombie: any): Perk?
	if type(zombie) ~= "table" or zombie.special then
		return nil
	end
	for _, profession in ZombieStats.Professions do
		if profession.id == zombie.profession then
			return profession.perk
		end
	end
	return nil
end

-- Wert einer Fähigkeit (0 = hat sie nicht)
function ZombieStats.PerkValue(zombie: any, kind: string): number
	local perk = ZombieStats.PerkOf(zombie)
	return if perk and perk.kind == kind then perk.value else 0
end

ZombieStats.SkinColors = { rgb(255, 214, 180), rgb(234, 184, 146), rgb(198, 140, 100), rgb(140, 96, 64), rgb(250, 226, 200) }
ZombieStats.HairColors = { rgb(60, 40, 30), rgb(200, 160, 80), rgb(30, 30, 30), rgb(180, 80, 40), rgb(200, 200, 200) }
ZombieStats.ZombieSkin = rgb(150, 200, 120)

-- Energy-Regeln
ZombieStats.EnergyCostCook = 15 -- pro gestartetem Kochvorgang
ZombieStats.EnergyCostServe = 5 -- pro serviertem Gericht
ZombieStats.RestRegenPerMinute = 0.25 -- Anteil der Max-Energy pro Minute in Ruhe (ohne Lounge): leer -> voll in 4 Min.
ZombieStats.LoungeRegenMultiplier = 2 -- im Sargbett/Sofa: leer -> voll in 2 Min.
ZombieStats.GraveRegenMultiplier = 1.5 -- im eigenen Grab auf dem Friedhof neben dem Café
-- Offline schlafen alle Zombies auf dem Friedhof. Arbeitende Zombies erholen sich dabei langsam
-- (sonst wäre kurz aus- und wieder einloggen ein Trick zum Gratis-Auffüllen):
ZombieStats.OfflineRegenPerMinute = 1 / 45 -- leer -> voll in 45 Min.
ZombieStats.OfflineRegenDelay = 300 -- die ersten 5 Min. offline bringen nichts
ZombieStats.OfflineSleepMin = 60 -- ab so vielen Sekunden offline liegen die Zombies beim Einloggen im Grab
ZombieStats.OverworkAttackChance = 0.3 -- erschöpfter Zombie greift statt zu arbeiten einen Gast an
ZombieStats.ToxinPerRefillEnergy = 150 -- 1 Toxin je so viel fehlender Energy (mindestens 1)

-- Zombie-Plätze: Basis + pro 3 Level einer + Lounge-Kapazität
ZombieStats.BaseSlots = 3 -- 2 Start-Zombies + 1 Platz fürs Tutorial-Infizieren
ZombieStats.MaxSlots = 30
ZombieStats.LevelsPerLoungeSlot = 4 -- Lounge-Plätze zählen nur bis Level/4 (Level 8 = max. 2, Level 20 = max. 5)

-- Mögliche Rollen
ZombieStats.Roles = {
	{ id = "Cook", name = "Koch", icon = "🍳" },
	{ id = "Waiter", name = "Kellner", icon = "🍽️" },
	{ id = "Rest", name = "Ruhe", icon = "💤" },
}

-- Namen für neue Zombies (Spieler kann umbenennen)
ZombieStats.Names = {
	"Schlurfi", "Matschbert", "Gruselinde", "Moderich", "Zombert", "Glibberta", "Hirnhilde", "Knochen-Kurt",
	"Fauli", "Stöhn-Steffi", "Wankelbert", "Rumpel", "Modergard", "Ächz-Achim", "Bröselinde", "Zottel",
}

-- Hüte für Zombies (Outfit). price = Cash, toxinPrice = Toxin. Einmal kaufen, beliebig oft tragen.
ZombieStats.Hats = {
	{ id = "None", name = "Kein Hut", icon = "🚫", price = 0 },
	{ id = "ChefHat", name = "Kochmütze", icon = "🧑‍🍳", price = 500 },
	{ id = "Party", name = "Partyhut", icon = "🎉", price = 1_000 },
	{ id = "Top", name = "Zylinder", icon = "🎩", toxinPrice = 5 },
	{ id = "Pumpkin", name = "Kürbiskopf", icon = "🎃", toxinPrice = 10 },
	{ id = "Crown", name = "Krone", icon = "👑", toxinPrice = 20 },
} :: { any }

-- Spezial-Zombies (über Grabsteine beschworen)
ZombieStats.Specials = {
	Snow = {
		name = "Schnee-Zombie",
		icon = "❄️",
		scale = 1.5,
		skin = rgb(220, 240, 255),
		shirt = rgb(170, 210, 240),
		pants = rgb(120, 160, 200),
		hat = "Beanie",
		stats = { energy = 1250, tip = 8, speed = 6, attack = 12 },
		max = 3,
	},
	-- Aus einem Promi-Gast infiziert (Configs/Customers.Special.Celebrity)
	Star = {
		name = "Star-Zombie",
		icon = "🌟",
		scale = 1.15,
		skin = rgb(250, 220, 160),
		shirt = rgb(255, 210, 60),
		pants = rgb(60, 50, 90),
		hat = "Top",
		stats = { energy = 1100, tip = 12, speed = 9, attack = 6 },
		max = 99,
	},
	-- Gamepass "Graf Knoblauch" (Configs/Monetization)
	Vampire = {
		name = "Graf Knoblauch",
		icon = "🧛",
		scale = 1.2,
		skin = rgb(220, 220, 240),
		shirt = rgb(30, 20, 40),
		pants = rgb(20, 16, 26),
		hat = "Top",
		stats = { energy = 1250, tip = 11, speed = 11, attack = 11 },
		max = 1,
	},
} :: { [string]: any }

---------------------------------------------------------------------
-- Zombie-Level: Zombies sammeln Erfahrung (Kochen/Servieren) und steigen bis MaxLevel auf.
-- Jeder Aufstieg: +1 auf einen zufälligen Wert (max. StatMax) und +5 % Max-Energy.
-- Fähigkeiten: ab Level 5 "Profi" (+10 %), ab Level 10 "Legende" (+25 %):
--   Koch    -> mehr Portionen bei Gerichten, die er kocht
--   Kellner -> mehr Trinkgeld bei Gästen, die er bedient
---------------------------------------------------------------------
ZombieStats.MaxLevel = 10
ZombieStats.XPPerCook = 4
ZombieStats.XPPerServe = 1

function ZombieStats.XPForNextLevel(level: number): number
	return math.floor(15 * level ^ 1.6 + 0.5)
end

function ZombieStats.SkillBonus(level: number?): number
	local value = level or 1
	if value >= 10 then
		return 0.25
	elseif value >= 5 then
		return 0.1
	end
	return 0
end

function ZombieStats.SkillName(level: number?): string?
	local value = level or 1
	if value >= 10 then
		return "Legende"
	elseif value >= 5 then
		return "Profi"
	end
	return nil
end

---------------------------------------------------------------------
-- Funktionen
---------------------------------------------------------------------
function ZombieStats.GetProfession(id: string): Profession?
	for _, profession in ZombieStats.Professions do
		if profession.id == id then
			return profession
		end
	end
	return nil
end

function ZombieStats.GetHat(id: string): any
	for _, hat in ZombieStats.Hats do
		if hat.id == id then
			return hat
		end
	end
	return nil
end

-- Toxin-Kosten für das Infizieren (1..80, teurer bei besseren Werten)
function ZombieStats.GetInfectCost(stats: Stats): number
	local statSum = stats.tip + stats.speed + stats.attack -- 3..36
	local statPart = (statSum - 3) / 33 * 55
	local energyPart = (stats.energy - ZombieStats.EnergyMin) / (ZombieStats.EnergyMax - ZombieStats.EnergyMin) * 24
	return math.clamp(math.floor(1 + statPart + energyPart + 0.5), 1, 80)
end

-- Toxin-Kosten für sofortiges Auffüllen
function ZombieStats.GetRefillCost(missingEnergy: number): number
	if missingEnergy <= 0 then
		return 0
	end
	return math.max(1, math.ceil(missingEnergy / ZombieStats.ToxinPerRefillEnergy))
end

-- Maximale Anzahl Zombies
function ZombieStats.GetMaxZombies(level: number, loungeCapacity: number): number
	-- Lounge-Möbel (Sofa) bringen höchstens 1 Extra-Platz pro 4 Café-Level (sonst unbegrenzt kaufbar)
	local loungeBonus = math.min(loungeCapacity, level // ZombieStats.LevelsPerLoungeSlot)
	return math.min(ZombieStats.MaxSlots, ZombieStats.BaseSlots + level // 3 + loungeBonus)
end

-- Lauftempo (Studs/s) aus dem Speed-Wert
function ZombieStats.WalkSpeed(speed: number, isZombie: boolean): number
	local base = if isZombie then 6 else 8
	return base + speed * 0.6
end

return ZombieStats
