--!strict
--[[
	CurrencyService  (ModuleScript)
	Pfad: ServerScriptService/Services/CurrencyService

	Einzige Stelle, die Cash und Toxin verändert.
	Alle Beträge werden geprüft (positiv, ganzzahlig, endlich) und auf Maximalwerte begrenzt.
	Spend() ist atomar: Es wird alles oder nichts abgezogen.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Configs.Economy)
local Signal = require(Shared.Util.Signal)
local DataService = require(script.Parent.DataService)

export type Currency = "cash" | "toxin"
export type Cost = { cash: number?, toxin: number? }

local MAX: { [string]: number } = {
	cash = Economy.MaxCash,
	toxin = Economy.MaxToxin,
}

local CurrencyService = {}

-- (player, currency, newValue, delta, reason)
CurrencyService.Changed = Signal.new()

local function isValidAmount(amount: any): boolean
	return type(amount) == "number"
		and amount == amount
		and amount > 0
		and amount < math.huge
		and math.floor(amount) == amount
end

local function isCurrency(currency: any): boolean
	return currency == "cash" or currency == "toxin"
end

function CurrencyService:Get(player: Player, currency: Currency): number
	local data = DataService:GetData(player)
	if not data then
		return 0
	end
	return (data :: any)[currency] or 0
end

function CurrencyService:Add(player: Player, currency: Currency, amount: number, reason: string?): boolean
	if not isCurrency(currency) or not isValidAmount(amount) then
		warn(("[CurrencyService] Ungültige Gutschrift: %s %s"):format(tostring(currency), tostring(amount)))
		return false
	end
	local data = DataService:GetData(player)
	if not data then
		return false
	end
	local current = (data :: any)[currency] :: number
	local newValue = math.min(current + amount, MAX[currency])
	DataService:Set(player, currency, newValue)
	CurrencyService.Changed:Fire(player, currency, newValue, newValue - current, reason)
	return true
end

function CurrencyService:CanAfford(player: Player, cost: Cost): boolean
	local data = DataService:GetData(player)
	if not data then
		return false
	end
	local cash = cost.cash or 0
	local toxin = cost.toxin or 0
	if cash < 0 or toxin < 0 then
		return false
	end
	return data.cash >= cash and data.toxin >= toxin
end

-- Zieht Kosten ab. Gibt false zurück, wenn zu wenig Geld da ist (dann wird nichts abgezogen).
-- Zwischen Prüfung und Abzug gibt es keinen yield -> keine Race-Condition.
function CurrencyService:Spend(player: Player, cost: Cost, reason: string?): boolean
	local cash = cost.cash or 0
	local toxin = cost.toxin or 0
	if (cash ~= 0 and not isValidAmount(cash)) or (toxin ~= 0 and not isValidAmount(toxin)) then
		warn(("[CurrencyService] Ungültige Kosten: cash=%s toxin=%s"):format(tostring(cash), tostring(toxin)))
		return false
	end
	if not self:CanAfford(player, cost) then
		return false
	end
	local data = DataService:GetData(player)
	if not data then
		return false
	end
	if cash > 0 then
		local newCash = data.cash - cash
		DataService:Set(player, "cash", newCash)
		CurrencyService.Changed:Fire(player, "cash", newCash, -cash, reason)
	end
	if toxin > 0 then
		local newToxin = data.toxin - toxin
		DataService:Set(player, "toxin", newToxin)
		CurrencyService.Changed:Fire(player, "toxin", newToxin, -toxin, reason)
	end
	return true
end

-- Kurzformen
function CurrencyService:AddCash(player: Player, amount: number, reason: string?): boolean
	return self:Add(player, "cash", amount, reason)
end

function CurrencyService:AddToxin(player: Player, amount: number, reason: string?): boolean
	return self:Add(player, "toxin", amount, reason)
end

function CurrencyService:SpendCash(player: Player, amount: number, reason: string?): boolean
	return self:Spend(player, { cash = amount }, reason)
end

function CurrencyService:SpendToxin(player: Player, amount: number, reason: string?): boolean
	return self:Spend(player, { toxin = amount }, reason)
end

function CurrencyService:Init() end

function CurrencyService:Start() end

return CurrencyService
