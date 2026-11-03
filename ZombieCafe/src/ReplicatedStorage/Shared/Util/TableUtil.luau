--!strict
--[[
	TableUtil  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Util/TableUtil

	Tabellen-Helfer: tiefe Kopie und Abgleich mit einer Vorlage.
]]

local TableUtil = {}

-- Tiefe Kopie (ohne Metatables). Nicht-Tabellen werden unverändert zurückgegeben.
function TableUtil.DeepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, inner in value do
		copy[TableUtil.DeepCopy(key)] = TableUtil.DeepCopy(inner)
	end
	return copy
end

-- Ergänzt fehlende Schlüssel in `target` aus `template` (rekursiv), überschreibt nichts.
-- Wird beim Laden alter Spielstände genutzt, damit neue Felder automatisch existieren.
function TableUtil.Reconcile(target: { [any]: any }, template: { [any]: any })
	for key, templateValue in template do
		local current = target[key]
		if current == nil then
			target[key] = TableUtil.DeepCopy(templateValue)
		elseif type(templateValue) == "table" and type(current) == "table" then
			TableUtil.Reconcile(current, templateValue)
		end
	end
end

-- Anzahl der Einträge (auch für Dictionaries)
function TableUtil.Count(t: { [any]: any }): number
	local count = 0
	for _ in t do
		count += 1
	end
	return count
end

return TableUtil
