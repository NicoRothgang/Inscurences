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
