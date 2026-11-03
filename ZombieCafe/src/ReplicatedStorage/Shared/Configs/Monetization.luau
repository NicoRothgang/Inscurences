--!strict
--[[
	Monetization  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Monetization

	Robux-Angebote. Die IDs bekommst du im Creator Dashboard:
	  Spiel -> Monetarisierung -> Gamepässe bzw. Entwicklerprodukte -> erstellen -> ID kopieren.
	id = 0 bedeutet: noch nicht eingerichtet (wird im Shop als "Bald verfügbar" angezeigt).

	Gamepässe (einmal kaufen, für immer):
	  doubleCash  Gäste zahlen das Doppelte
	  extraSlots  +ExtraZombieSlots Zombie-Plätze
	  vipZombie   exklusiver Vampir-Zombie (ZombieStats.Specials.Vampire)
	  fastCook    alle Herde kochen schneller (FastCookMultiplier)
	  vip         VIP-Goldgrill
	  tripleHatch 3 Eier auf einmal öffnen
	  lucky       dauerhaft Ei-Glück (ein zusätzlicher Wurf, der beste zählt)
	  petSlots    +PetSlotsBonus ausgerüstete Pets

	Entwicklerprodukte (beliebig oft kaufbar): toxin = Toxin-Menge, cashLevels = Cash wie
	so viele Auftrags-Belohnungen (wächst mit dem Level, siehe Quests.LevelCash)

	Fair bleiben: nichts davon ist nötig, um weiterzukommen.
]]

export type Pass = { key: string, id: number, name: string, icon: string, description: string, robux: number, order: number }
export type Product = { key: string, id: number, name: string, icon: string, description: string, robux: number, order: number, toxin: number?, cashLevels: number?, boost: string?, eventPremium: boolean?, eventPlus: boolean?, storeHidden: boolean? }

local Monetization = {}

Monetization.ExtraZombieSlots = 3
Monetization.FastCookMultiplier = 0.8
Monetization.PetSlotsBonus = 2
Monetization.TripleHatchCount = 3

Monetization.GamePasses = {
	doubleCash = { id = 0, name = "Doppeltes Cash", icon = "💰", description = "Alle Gäste zahlen für immer das Doppelte.", robux = 299, order = 1 },
	fastCook = { id = 0, name = "Turbo-Küche", icon = "⚡", description = "Alle Herde kochen 20 % schneller.", robux = 199, order = 2 },
	extraSlots = { id = 0, name = "Zombie-Hotel", icon = "🏨", description = "+3 Plätze für Zombie-Mitarbeiter.", robux = 149, order = 3 },
	vipZombie = { id = 0, name = "Graf Knoblauch", icon = "🧛", description = "Exklusiver Vampir-Zombie mit Top-Werten.", robux = 99, order = 4 },
	vip = { id = 0, name = "VIP", icon = "👑", description = "Schaltet den VIP-Goldgrill frei: ab Level 1, so stark wie ein Herd von Level 11.", robux = 249, order = 0 },
	-- Ei-Pässe (wie bei Pet-Simulator)
	tripleHatch = { id = 0, name = "3× Öffnen", icon = "🥚", description = "Öffne immer 3 Eier auf einmal (kostet 3× den Ei-Preis).", robux = 199, order = 5 },
	lucky = { id = 0, name = "Glückspilz", icon = "🍀", description = "Für immer mehr Glück beim Ei-Öffnen – stapelt sich mit dem Glücks-Boost.", robux = 249, order = 6 },
	petSlots = { id = 0, name = "Pet-Rudel", icon = "🐾", description = "+2 Pets gleichzeitig ausrüsten (sammeln mehr Zutaten).", robux = 149, order = 7 },
} :: { [string]: any }

Monetization.Products = {
	toxinSmall = { id = 0, name = "Toxin-Fläschchen", icon = "🧪", description = "25 Toxin", robux = 25, toxin = 25, order = 1 },
	toxinMedium = { id = 0, name = "Toxin-Kanister", icon = "🛢️", description = "150 Toxin", robux = 99, toxin = 150, order = 2 },
	toxinLarge = { id = 0, name = "Toxin-Fass", icon = "☢️", description = "500 Toxin", robux = 249, toxin = 500, order = 3 },
	cashCase = { id = 0, name = "Geldkoffer", icon = "💼", description = "Cash für 20 Aufträge (wächst mit deinem Level)", robux = 49, cashLevels = 20, order = 4 },
	-- Server-Boosts (Configs/Social): gelten 15 Minuten für ALLE Spieler auf dem Server
	boostIngredients = { id = 0, name = "Zutaten-Boost für alle", icon = "🧺", description = "15 Min. doppelte Zutaten für den ganzen Server", robux = 49, boost = "ingredients", order = 5 },
	boostCash = { id = 0, name = "Cash-Boost für alle", icon = "💰", description = "15 Min. doppeltes Cash für den ganzen Server", robux = 79, boost = "cash", order = 6 },
	boostLuck = { id = 0, name = "Glücks-Boost für alle", icon = "🍀", description = "15 Min. Ei-Glück für den ganzen Server", robux = 49, boost = "luck", order = 7 },
	-- Event-Pass (Configs/EventPass): Premium-Spur des aktuellen Events. Wird nur im 🎃-Fenster angeboten.
	eventPremium = { id = 0, name = "Kürbis-Pass Premium", icon = "👑", description = "Premium-Reihe im Kürbis-Pass + mehr Kürbiskerne", robux = 199, eventPremium = true, storeHidden = true, order = 20 },
	eventPremiumPlus = { id = 0, name = "Kürbis-Pass Premium+", icon = "💎", description = "Premium- UND Premium+-Reihe (bester Herd, 3. Café-Gast) + noch mehr Kürbiskerne", robux = 449, eventPremium = true, eventPlus = true, storeHidden = true, order = 21 },
} :: { [string]: any }

for key, pass in Monetization.GamePasses do
	pass.key = key
end
for key, product in Monetization.Products do
	product.key = key
end

local function sorted(source: { [string]: any }): { any }
	local list = {}
	for _, entry in source do
		table.insert(list, entry)
	end
	table.sort(list, function(a, b)
		return a.order < b.order
	end)
	return list
end

function Monetization.SortedPasses(): { Pass }
	return sorted(Monetization.GamePasses)
end

function Monetization.SortedProducts(): { Product }
	return sorted(Monetization.Products)
end

function Monetization.ProductById(id: number): Product?
	for _, product in Monetization.Products do
		if product.id ~= 0 and product.id == id then
			return product
		end
	end
	return nil
end

function Monetization.PassById(id: number): Pass?
	for _, pass in Monetization.GamePasses do
		if pass.id ~= 0 and pass.id == id then
			return pass
		end
	end
	return nil
end

return Monetization
