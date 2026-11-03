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
