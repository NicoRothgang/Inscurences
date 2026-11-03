--!strict
--[[
	PlacementUtil  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Util/PlacementUtil

	Platzierungsregeln – identisch auf Server (verbindlich) und Client (Vorschau grün/rot):
	  - Objekt liegt vollständig im Café
	  - kein Feld ist bereits belegt
	  - die Felder hinter der Tür (Eingang) bleiben frei
	Außerdem: Sperrgründe für den Kauf (Level, maximale Anzahl, Café voll).
]]

local Furniture = require(script.Parent.Parent.Configs.Furniture)
local Events = require(script.Parent.Parent.Configs.Events)
local GameConfig = require(script.Parent.Parent.Configs.GameConfig)
local GridUtil = require(script.Parent.GridUtil)

export type PlotData = {
	sizeX: number,
	sizeZ: number,
	objects: { [string]: any },
}

local BUILD = GameConfig.Build

local PlacementUtil = {}

local function cellKey(x: number, z: number): number
	return x * 1000 + z
end

local function isInteger(value: any): boolean
	return type(value) == "number" and value == value and math.floor(value) == value
end

-- Größe nach Drehung
function PlacementUtil.GetFootprint(itemId: string, rot: number): (number, number)
	local item = Furniture.Items[itemId]
	if not item then
		return 1, 1
	end
	return GridUtil.RotatedSize(item.sizeX, item.sizeZ, rot)
end

-- Eingang: die ersten Felder hinter der Tür (linke Wand, Zeile DoorCellZ)
function PlacementUtil.IsReservedCell(x: number, z: number): boolean
	return z == BUILD.DoorCellZ and x >= 1 and x <= BUILD.DoorReservedDepth
end

-- Welche Felder sind belegt? (excludeUid = Objekt, das gerade verschoben wird)
function PlacementUtil.BuildOccupancy(plot: PlotData, excludeUid: string?): { [number]: string }
	local occupied: { [number]: string } = {}
	for uid, object in plot.objects do
		if uid ~= excludeUid then
			local sx, sz = PlacementUtil.GetFootprint(object.id, object.rot)
			for cx = object.x, object.x + sx - 1 do
				for cz = object.z, object.z + sz - 1 do
					occupied[cellKey(cx, cz)] = uid
				end
			end
		end
	end
	return occupied
end

-- Prüft eine Platzierung. Rückgabe: (gültig, Grund falls ungültig)
function PlacementUtil.Check(
	plot: PlotData,
	itemId: string,
	x: number,
	z: number,
	rot: number,
	excludeUid: string?,
	occupancy: { [number]: string }?
): (boolean, string?)
	if not Furniture.Items[itemId] then
		return false, "Unbekanntes Objekt"
	end
	if not isInteger(x) or not isInteger(z) or not isInteger(rot) or rot < 0 or rot > 3 then
		return false, "Ungültige Position"
	end

	local sx, sz = PlacementUtil.GetFootprint(itemId, rot)
	if not GridUtil.IsInside(x, z, sx, sz, plot.sizeX, plot.sizeZ) then
		return false, "Passt nicht ins Café"
	end

	local occupied = occupancy or PlacementUtil.BuildOccupancy(plot, excludeUid)
	for cx = x, x + sx - 1 do
		for cz = z, z + sz - 1 do
			if PlacementUtil.IsReservedCell(cx, cz) then
				return false, "Der Eingang muss frei bleiben"
			end
			local owner = occupied[cellKey(cx, cz)]
			if owner and owner ~= excludeUid then
				return false, "Hier steht schon etwas"
			end
		end
	end
	return true, nil
end

-- Sucht den freien Platz, der (preferX, preferZ) am nächsten liegt
function PlacementUtil.FindFreeSpot(
	plot: PlotData,
	itemId: string,
	rot: number,
	preferX: number,
	preferZ: number,
	excludeUid: string?
): (number?, number?)
	local occupied = PlacementUtil.BuildOccupancy(plot, excludeUid)
	local bestX: number? = nil
	local bestZ: number? = nil
	local bestDistance = math.huge
	for x = 1, plot.sizeX do
		for z = 1, plot.sizeZ do
			local distance = (x - preferX) ^ 2 + (z - preferZ) ^ 2
			if distance < bestDistance and PlacementUtil.Check(plot, itemId, x, z, rot, excludeUid, occupied) then
				bestX, bestZ, bestDistance = x, z, distance
			end
		end
	end
	return bestX, bestZ
end

-- Anzahl platzierter Objekte mit dieser Id
function PlacementUtil.CountItem(plot: PlotData, itemId: string): number
	local count = 0
	for _, object in plot.objects do
		if object.id == itemId then
			count += 1
		end
	end
	return count
end

function PlacementUtil.CountAll(plot: PlotData): number
	local count = 0
	for _ in plot.objects do
		count += 1
	end
	return count
end

-- Wie oft liegt dieses Geschenk-Objekt noch im Lager? (plot.gifts)
function PlacementUtil.GiftCount(plot: PlotData, itemId: string): number
	local gifts = (plot :: any).gifts
	return if type(gifts) == "table" then tonumber(gifts[itemId]) or 0 else 0
end

-- Warum kann der Spieler dieses Objekt (noch) nicht kaufen? nil = kaufbar (Geld ausgenommen)
-- hasPass(key): besitzt der Spieler diesen Gamepass? (für VIP-Objekte)
function PlacementUtil.GetItemLockReason(plot: PlotData, level: number, itemId: string, hasPass: ((string) -> boolean)?): string?
	local item = Furniture.Items[itemId]
	if not item then
		return "Unbekanntes Objekt"
	end
	if item.shopHidden then
		return "Nicht mehr erhältlich"
	end
	if item.pass and not (hasPass and hasPass(item.pass)) then
		return "Nur mit VIP-Pass 👑"
	end
	-- Geschenke (Kürbis-Pass): nur, wenn noch eins im Lager liegt
	if item.giftOnly and PlacementUtil.GiftCount(plot, itemId) <= 0 then
		return "🎃 Belohnung aus dem Kürbis-Pass"
	end
	if level < item.level and not item.giftOnly then
		return ("Ab Level %d"):format(item.level)
	end
	if item.event and not Events.IsIdActive(item.event) then
		local event = Events.Get(item.event)
		return ("Nur im Event %s"):format(if event then event.name else item.event)
	end
	if item.maxCount and PlacementUtil.CountItem(plot, itemId) >= item.maxCount then
		return ("Maximal %d pro Café"):format(item.maxCount)
	end
	if PlacementUtil.CountAll(plot) >= BUILD.MaxObjects then
		return "Dein Café ist voll"
	end
	return nil
end

return PlacementUtil
