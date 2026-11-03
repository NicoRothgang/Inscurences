--!strict
--[[
	ShopService  (ModuleScript)
	Pfad: ServerScriptService/Services/ShopService

	Kauf-Logik:
	  - Möbel/Herde: Prüfung (Level, maximale Anzahl, Café voll) + Bezahlen.
	    Das eigentliche Platzieren macht BuildService (Kauf und Platzierung sind ein Schritt).
	  - Boden-/Wand-Stile kaufen bzw. bereits gekaufte kostenlos wieder anwenden  (Remote "BuyStyle")
	  - Café-Erweiterung kaufen                                                    (Remote "BuyExpansion")
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Furniture = require(Shared.Configs.Furniture)
local Economy = require(Shared.Configs.Economy)
local Upgrades = require(Shared.Configs.Upgrades)
local GameConfig = require(Shared.Configs.GameConfig)
local PlacementUtil = require(Shared.Util.PlacementUtil)
local NumberFormat = require(Shared.Util.NumberFormat)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local CurrencyService = require(script.Parent.CurrencyService)

local ShopService = {}

-- Sperrgrund für ein Objekt (nil = darf gekauft werden, Geld wird separat geprüft)
function ShopService:GetItemLockReason(player: Player, itemId: string): string?
	local data = DataService:GetData(player)
	if not data then
		return "Daten nicht geladen"
	end
	return PlacementUtil.GetItemLockReason(data.plot, data.level, itemId, function(key: string): boolean
		-- Attribut setzt der Server selbst (MonetizationService), daher vertrauenswürdig
		return player:GetAttribute("Pass_" .. key) == true
	end)
end

-- Prüft und bezahlt ein Objekt. Rückgabe: (ok, Fehlertext, bezahlter Preis)
function ShopService:PurchaseItem(player: Player, itemId: string): (boolean, string?, number)
	local item = Furniture.Items[itemId]
	if not item then
		return false, "Unbekanntes Objekt", 0
	end
	local reason = self:GetItemLockReason(player, itemId)
	if reason then
		return false, reason, 0
	end
	-- Geschenk (Kürbis-Pass): eins aus dem Lager nehmen, kostet nichts
	if item.giftOnly then
		DataService:Update(player, "plot", function(plot)
			plot.gifts = plot.gifts or {}
			plot.gifts[itemId] = math.max(0, (plot.gifts[itemId] or 0) - 1)
			return plot
		end)
		return true, nil, 0
	end
	local cost = { cash = item.price, toxin = item.toxinPrice or 0 }
	if not CurrencyService:Spend(player, cost, "buy:" .. itemId) then
		return false, if (item.toxinPrice or 0) > 0 then "Nicht genug Toxin oder Cash" else "Nicht genug Cash", 0
	end
	-- Erstattet wird beim Verkauf nur der Cash-Anteil
	return true, nil, item.price
end

-- Boden- oder Wand-Stil kaufen/anwenden. kind: "floor" | "wall"
local function buyStyle(player: Player, kind: any, styleId: any): (boolean, string?)
	if (kind ~= "floor" and kind ~= "wall") or type(styleId) ~= "string" then
		return false, "Ungültige Anfrage"
	end
	local style = Furniture.GetStyle(kind, styleId)
	if not style then
		return false, "Unbekannter Stil"
	end
	local data = DataService:GetData(player)
	if not data then
		return false, "Daten nicht geladen"
	end

	local plot = data.plot
	local field = if kind == "floor" then "floorStyle" else "wallStyle"
	if (plot :: any)[field] == styleId then
		return false, "Dieser Stil ist schon aktiv"
	end

	local owned = plot.ownedStyles[styleId] == true
	if not owned then
		if data.level < style.level then
			return false, ("Ab Level %d"):format(style.level)
		end
		if style.price > 0 and not CurrencyService:SpendCash(player, style.price, "style:" .. styleId) then
			return false, "Nicht genug Cash"
		end
	end

	DataService:Update(player, "plot", function(current)
		current.ownedStyles[styleId] = true
		current[field] = styleId
		return current
	end)
	return true, if owned then ("%s angewendet"):format(style.name) else ("%s gekauft!"):format(style.name)
end

local function buyExpansion(player: Player): (boolean, string?)
	local data = DataService:GetData(player)
	if not data then
		return false, "Daten nicht geladen"
	end
	local plot = data.plot
	local expansion = Economy.GetNextExpansion(plot.sizeX, plot.sizeZ)
	if not expansion then
		return false, "Dein Café hat schon die maximale Größe"
	end
	if expansion.sizeX > GameConfig.Plot.MaxCafeSize.X or expansion.sizeZ > GameConfig.Plot.MaxCafeSize.Y then
		warn("[ShopService] Erweiterung größer als GameConfig.Plot.MaxCafeSize – bitte Configs prüfen")
		return false, "Erweiterung nicht möglich"
	end
	if data.level < expansion.level then
		return false, ("Ab Level %d"):format(expansion.level)
	end
	if not CurrencyService:SpendCash(player, expansion.cost, "expansion") then
		return false, "Nicht genug Cash"
	end

	DataService:Update(player, "plot", function(current)
		current.sizeX = expansion.sizeX
		current.sizeZ = expansion.sizeZ
		return current
	end)
	DataService:SaveNow(player)
	return true, ("Café erweitert auf %d×%d Felder! (−%s Cash)"):format(expansion.sizeX, expansion.sizeZ, NumberFormat.Compact(expansion.cost))
end

-- Café-Verbesserung eine Stufe hochsetzen
local function buyUpgrade(player: Player, upgradeId: any): (boolean, string?)
	local data = DataService:GetData(player)
	if not data or type(upgradeId) ~= "string" then
		return false, "Ungültige Anfrage"
	end
	local upgrade = Upgrades.List[upgradeId]
	if not upgrade then
		return false, "Unbekannte Verbesserung"
	end
	local current = Upgrades.GetLevel(data.upgrades, upgradeId)
	local cost, requiredLevel = Upgrades.GetNext(upgrade, current)
	if not cost or not requiredLevel then
		return false, "Schon auf Höchststufe"
	end
	if data.level < requiredLevel then
		return false, ("Ab Level %d"):format(requiredLevel)
	end
	if not CurrencyService:SpendCash(player, cost, "upgrade:" .. upgradeId) then
		return false, "Nicht genug Cash"
	end
	DataService:Update(player, "upgrades", function(upgrades)
		upgrades[upgradeId] = current + 1
		return upgrades
	end)
	return true, ("%s %s: Stufe %d!"):format(upgrade.icon, upgrade.name, current + 1)
end

-- Wiedergeburt: ab Economy.RebirthLevel zurück auf Level 1 – dafür dauerhaft mehr Einnahmen.
-- Café, Möbel, Zombies, gekaufte Rezepte, Hüte und Erfolge bleiben erhalten.
local function rebirth(player: Player): (boolean, string?)
	local data = DataService:GetData(player)
	if not data then
		return false, "Daten nicht geladen"
	end
	if data.level < Economy.RebirthLevel then
		return false, ("Wiedergeburt ab Level %d"):format(Economy.RebirthLevel)
	end
	local count = (data.rebirths or 0) + 1
	DataService:Set(player, "rebirths", count)
	DataService:Set(player, "level", 1)
	DataService:Set(player, "xp", 0)
	DataService:Set(player, "cash", Economy.StartCash)
	DataService:Set(player, "recipeLevels", {})
	DataService:Set(player, "upgrades", {})
	CurrencyService:AddToxin(player, Economy.RebirthToxin, "rebirth")
	DataService:SaveNow(player)
	return true, ("♻️ Wiedergeburt Nr. %d! Ab jetzt +%d %% Einnahmen und +%d Toxin geschenkt."):format(
		count,
		math.floor(count * Economy.RebirthIncomeBonus * 100 + 0.5),
		Economy.RebirthToxin
	)
end

function ShopService:Init()
	Net.OnServerInvoke("BuyStyle", buyStyle, { rate = 2, burst = 4 })
	Net.OnServerInvoke("BuyExpansion", function(player: Player)
		return buyExpansion(player)
	end, { rate = 1, burst = 2 })
	Net.OnServerInvoke("BuyUpgrade", buyUpgrade, { rate = 2, burst = 4 })
	Net.OnServerInvoke("Rebirth", rebirth, { rate = 1, burst = 1 })
end

function ShopService:Start() end

return ShopService
