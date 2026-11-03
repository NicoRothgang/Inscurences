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
