--!strict
--[[
	BuildService  (ModuleScript)
	Pfad: ServerScriptService/Services/BuildService

	Server-Seite des Bausystems. Alle Anfragen werden vollständig geprüft:
	  PlaceObject(itemId, x, z, rot) -> (ok, Text/Uid)   Kaufen + Platzieren in einem Schritt
	  MoveObject(uid, x, z, rot)     -> (ok, Text)       Verschieben und/oder Drehen
	  SellObject(uid)                -> (ok, Text)       Verkaufen (Erstattung: bezahlter Preis * SellRatio)

	Die Daten (data.plot.objects) sind die Wahrheit. PlotService baut die Modelle automatisch nach.
	Spätere Phasen können das Entfernen verbieten (z. B. Herd kocht gerade):
	  BuildService:RegisterRemoveGuard(function(player, uid, object, action) return false, "Kocht noch" end)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Furniture = require(Shared.Configs.Furniture)
local Economy = require(Shared.Configs.Economy)
local PlacementUtil = require(Shared.Util.PlacementUtil)
local NumberFormat = require(Shared.Util.NumberFormat)
local Signal = require(Shared.Util.Signal)
local Types = require(Shared.Util.Types)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local GameEvents = require(script.Parent.GameEvents)
local CurrencyService = require(script.Parent.CurrencyService)
local ShopService = require(script.Parent.ShopService)

-- action: "move" | "sell"
type RemoveGuard = (Player, string, Types.PlacedObject, string) -> (boolean, string?)

local BuildService = {}

-- (player, uid, object)
BuildService.ObjectPlaced = Signal.new()
-- (player, uid, object)
BuildService.ObjectMoved = Signal.new()
-- (player, uid, object)
BuildService.ObjectRemoved = Signal.new()

local removeGuards: { RemoveGuard } = {}

local function isInteger(value: any): boolean
	return type(value) == "number" and value == value and math.floor(value) == value and math.abs(value) < 1000
end

local function checkRemoveGuards(player: Player, uid: string, object: Types.PlacedObject, action: string): (boolean, string?)
	for _, guard in removeGuards do
		local ok, allowed, reason = pcall(guard, player, uid, object, action)
		if not ok then
			warn("[BuildService] Fehler in RemoveGuard: " .. tostring(allowed))
		elseif allowed == false then
			return false, reason or "Das geht gerade nicht"
		end
	end
	return true, nil
end

---------------------------------------------------------------------
-- Anfragen
---------------------------------------------------------------------
local function placeObject(player: Player, itemId: any, x: any, z: any, rot: any): (boolean, string?)
	if type(itemId) ~= "string" or not isInteger(x) or not isInteger(z) or not isInteger(rot) then
		return false, "Ungültige Anfrage"
	end
	local item = Furniture.Items[itemId]
	if not item then
		return false, "Unbekanntes Objekt"
	end
	local data = DataService:GetData(player)
	if not data then
		return false, "Daten nicht geladen"
	end

	-- Erst Platz prüfen, dann bezahlen (kein yield dazwischen -> atomar)
	local valid, reason = PlacementUtil.Check(data.plot, itemId, x, z, rot, nil)
	if not valid then
		return false, reason
	end
	local purchased, purchaseError, paid = ShopService:PurchaseItem(player, itemId)
	if not purchased then
		return false, purchaseError
	end

	local uid = ""
	local placed: Types.PlacedObject = { id = itemId, x = x, z = z, rot = rot, paid = paid }
	DataService:Update(player, "plot", function(plot)
		uid = "o" .. plot.nextUid
		plot.nextUid += 1
		plot.objects[uid] = placed
		return plot
	end)
	BuildService.ObjectPlaced:Fire(player, uid, placed)
	GameEvents.Fire(player, "buyItem", 1, { itemId = itemId })
	return true, uid
end

local function moveObject(player: Player, uid: any, x: any, z: any, rot: any): (boolean, string?)
	if type(uid) ~= "string" or not isInteger(x) or not isInteger(z) or not isInteger(rot) then
		return false, "Ungültige Anfrage"
	end
	local data = DataService:GetData(player)
	if not data then
		return false, "Daten nicht geladen"
	end
	local object = data.plot.objects[uid]
	if not object then
		return false, "Objekt nicht gefunden"
	end
	if object.x == x and object.z == z and object.rot == rot then
		return true, nil
	end
	local allowed, guardReason = checkRemoveGuards(player, uid, object, "move")
	if not allowed then
		return false, guardReason
	end
	local valid, reason = PlacementUtil.Check(data.plot, object.id, x, z, rot, uid)
	if not valid then
		return false, reason
	end

	DataService:Update(player, "plot", function(plot)
		local current = plot.objects[uid]
		current.x = x
		current.z = z
		current.rot = rot
		return plot
	end)
	BuildService.ObjectMoved:Fire(player, uid, object)
	return true, nil
end

local function sellObject(player: Player, uid: any): (boolean, string?)
	if type(uid) ~= "string" then
		return false, "Ungültige Anfrage"
	end
	local data = DataService:GetData(player)
	if not data then
		return false, "Daten nicht geladen"
	end
	local object = data.plot.objects[uid]
	if not object then
		return false, "Objekt nicht gefunden"
	end
	local allowed, guardReason = checkRemoveGuards(player, uid, object, "sell")
	if not allowed then
		return false, guardReason
	end

	local refund = math.floor((tonumber(object.paid) or 0) * Economy.SellRatio)
	local giftItem = Furniture.Items[object.id]
	local isGift = giftItem ~= nil and giftItem.giftOnly == true
	DataService:Update(player, "plot", function(plot)
		plot.objects[uid] = nil
		-- Geschenke gehen zurück ins Lager (nicht verloren)
		if isGift then
			plot.gifts = plot.gifts or {}
			plot.gifts[object.id] = (plot.gifts[object.id] or 0) + 1
		end
		return plot
	end)
	if refund > 0 then
		CurrencyService:AddCash(player, refund, "sell:" .. object.id)
	end
	BuildService.ObjectRemoved:Fire(player, uid, object)

	local item = Furniture.Items[object.id]
	local name = if item then item.name else object.id
	if refund > 0 then
		return true, ("%s verkauft (+%s Cash)"):format(name, NumberFormat.Compact(refund))
	end
	if isGift then
		return true, ("%s zurück ins Geschenk-Lager 🎁"):format(name)
	end
	return true, ("%s entfernt"):format(name)
end

---------------------------------------------------------------------
-- Öffentliche API
---------------------------------------------------------------------
function BuildService:RegisterRemoveGuard(guard: RemoveGuard)
	table.insert(removeGuards, guard)
end

-- Alle Objekte eines Typs (z. B. "Stove") eines Spielers: { [uid] = object }
function BuildService:GetObjectsOfType(player: Player, objectType: string): { [string]: Types.PlacedObject }
	local result = {}
	local data = DataService:GetData(player)
	if not data then
		return result
	end
	for uid, object in data.plot.objects do
		local item = Furniture.Items[object.id]
		if item and item.objectType == objectType then
			result[uid] = object
		end
	end
	return result
end

function BuildService:Init()
	Net.OnServerInvoke("PlaceObject", placeObject, { rate = 3, burst = 6 })
	Net.OnServerInvoke("MoveObject", moveObject, { rate = 4, burst = 8 })
	Net.OnServerInvoke("SellObject", sellObject, { rate = 3, burst = 6 })
end

function BuildService:Start() end

return BuildService
