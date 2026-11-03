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
