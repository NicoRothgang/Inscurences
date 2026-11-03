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
