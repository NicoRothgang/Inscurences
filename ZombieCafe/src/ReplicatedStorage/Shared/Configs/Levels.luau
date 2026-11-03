--!strict
--[[
	Levels  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Levels

	XP-Kurve und Level-Belohnungen. "xp" in den Spielerdaten ist der Fortschritt
	innerhalb des aktuellen Levels (wird beim Aufstieg zurückgesetzt).
	Freischaltungen (Rezepte, Herde, Erweiterungen) kommen in Phase 6 dazu.
]]

export type Reward = { cash: number, toxin: number }

local Levels = {}

Levels.MaxLevel = 60
Levels.BaseXP = 70 -- XP für Level 1 -> 2 (nach Test gesenkt: schneller leveln)
Levels.Exponent = 1.38 -- Steilheit der Kurve (vorher 1.45)
Levels.FastLevels = 10 -- bis zu diesem Level gibt es den Einsteiger-Bonus
Levels.FastStart = 0.4 -- Level 1 braucht nur 40 % der normalen XP

-- Standard-Belohnung pro Aufstieg
Levels.DefaultReward = { cash = 250, toxin = 2 } :: Reward

-- Abweichende Belohnungen für besondere Level
Levels.Rewards = {
	[5] = { cash = 1000, toxin = 5 },
	[10] = { cash = 2500, toxin = 10 },
	[20] = { cash = 7500, toxin = 15 },
	[30] = { cash = 15000, toxin = 20 },
	[40] = { cash = 30000, toxin = 25 },
	[50] = { cash = 60000, toxin = 30 },
	[60] = { cash = 100000, toxin = 50 },
} :: { [number]: Reward }

-- XP, die man braucht, um von `level` auf `level + 1` zu kommen (auf 10er gerundet)
function Levels.GetXPForNextLevel(level: number): number
	if level >= Levels.MaxLevel then
		return math.huge
	end
	-- Einstieg: die ersten 10 Level gehen deutlich schneller (Level 1 nur 40 % der XP,
	-- dann langsam steigend bis 100 % ab Level 10) – damit neue Spieler schnell Neues freischalten
	local early = if level < Levels.FastLevels then Levels.FastStart + (1 - Levels.FastStart) * (level - 1) / (Levels.FastLevels - 1) else 1
	return math.max(10, math.floor(Levels.BaseXP * level ^ Levels.Exponent * early / 10 + 0.5) * 10)
end

-- Belohnung beim Erreichen von `level`
function Levels.GetReward(level: number): Reward
	return Levels.Rewards[level] or Levels.DefaultReward
end

return Levels
