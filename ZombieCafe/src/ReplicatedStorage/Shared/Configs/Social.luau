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
