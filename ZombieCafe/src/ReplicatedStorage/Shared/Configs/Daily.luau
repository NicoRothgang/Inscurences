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
