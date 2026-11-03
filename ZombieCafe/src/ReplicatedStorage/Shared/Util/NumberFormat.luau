--!strict
--[[
	NumberFormat  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Util/NumberFormat

	Deutsche Zahlenformatierung für die UI:
	  1234      -> "1.234"
	  2500000   -> "2,5 Mio."
	  3200000000 -> "3,2 Mrd."
]]

local NumberFormat = {}

-- Ganze Zahl mit Tausenderpunkten
function NumberFormat.WithSeparators(n: number): string
	local digits = tostring(math.floor(math.abs(n)))
	local formatted = digits:reverse():gsub("(%d%d%d)", "%1."):reverse()
	if formatted:sub(1, 1) == "." then
		formatted = formatted:sub(2)
	end
	return (if n < 0 then "-" else "") .. formatted
end

local UNITS = {
	{ value = 1e12, suffix = " Bio." },
	{ value = 1e9, suffix = " Mrd." },
	{ value = 1e6, suffix = " Mio." },
}

-- Kompakt: bis 999.999 voll ausgeschrieben, darüber mit Einheit
function NumberFormat.Compact(n: number): string
	if n ~= n or n == math.huge or n == -math.huge then
		return "∞"
	end
	local absolute = math.abs(n)
	for _, unit in UNITS do
		if absolute >= unit.value then
			local text = string.format("%.2f", n / unit.value)
			text = text:gsub("0+$", ""):gsub("%.$", "")
			text = text:gsub("%.", ",")
			return text .. unit.suffix
		end
	end
	return NumberFormat.WithSeparators(n)
end

-- Sekunden als "1 Std. 05 Min." / "4:30" (für Timer in späteren Phasen)
function NumberFormat.Duration(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	local hours = seconds // 3600
	local minutes = (seconds % 3600) // 60
	local secs = seconds % 60
	if hours > 0 then
		return string.format("%d Std. %02d Min.", hours, minutes)
	end
	return string.format("%d:%02d", minutes, secs)
end

return NumberFormat
