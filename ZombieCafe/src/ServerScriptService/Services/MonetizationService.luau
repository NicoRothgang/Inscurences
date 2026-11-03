--!strict
--[[
	MonetizationService  (ModuleScript)
	Pfad: ServerScriptService/Services/MonetizationService

	Gamepässe und Entwicklerprodukte (Configs/Monetization).
	- Gamepass-Besitz wird beim Laden geprüft, gecacht und als Spieler-Attribut "Pass_<key>"
	  gesetzt (damit der Client ihn anzeigen kann).
	- Käufe im Spiel: PromptGamePassPurchaseFinished schaltet den Pass sofort frei.
	- Entwicklerprodukte: ProcessReceipt schreibt die Belohnung gut. Jede Quittung wird
	  im Spielstand gemerkt, damit nichts doppelt gutgeschrieben wird.
	In Roblox Studio sind Testkäufe kostenlos.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Monetization = require(Shared.Configs.Monetization)
local Furniture = require(Shared.Configs.Furniture)
local Quests = require(Shared.Configs.Quests)
local NumberFormat = require(Shared.Util.NumberFormat)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local CurrencyService = require(script.Parent.CurrencyService)
local MultiplayerService = require(script.Parent.MultiplayerService)

-- Spätes Laden (ZombieService braucht diesen Service selbst)
local function ZombieService(): any
	return require(script.Parent.ZombieService)
end

local MAX_RECEIPTS = 100

local MonetizationService = {}

local owned: { [Player]: { [string]: boolean } } = {}

local function setOwned(player: Player, key: string, value: boolean)
	local passes = owned[player]
	if not passes then
		passes = {}
		owned[player] = passes
	end
	passes[key] = value
	player:SetAttribute("Pass_" .. key, value)
end

-- Besitzt der Spieler den Gamepass? (gecacht, Fehler zählen als "nein")
function MonetizationService:HasPass(player: Player, key: string): boolean
	local passes = owned[player]
	if passes and passes[key] ~= nil then
		return passes[key]
	end
	local pass = Monetization.GamePasses[key]
	if not pass or pass.id == 0 then
		return false
	end
	local ok, result = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.id)
	end)
	local has = ok and result == true
	setOwned(player, key, has)
	return has
end

-- Einmalige Belohnungen von Gamepässen
local function applyPassRewards(player: Player)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	if MonetizationService:HasPass(player, "vipZombie") and not data.purchases.vipZombieGranted then
		local ok = ZombieService():AddSpecialZombie(player, "Vampire", "Graf Knoblauch", "Waiter")
		if ok then
			data.purchases.vipZombieGranted = true
			Net.Notify(player, "🧛 Graf Knoblauch ist in dein Café eingezogen!", "success")
		end
	end
	if MonetizationService:HasPass(player, "extraSlots") then
		DataService:Replicate(player, "zombies") -- Client rechnet die Plätze neu
	end
	-- Objekte, die einen Gamepass brauchen (z. B. VIP-Goldgrill), ohne den Pass: entfernen und
	-- den Kaufpreis voll zurückgeben (konnten früher durch eine ältere Version gekauft werden)
	local removed: { [string]: any } = {}
	local refund = 0
	for uid, object in data.plot.objects do
		local item = Furniture.Items[object.id]
		-- (in Studio nicht: dort wird VIP mit /vip getestet, ohne echten Pass)
		if item and item.pass and not game:GetService("RunService"):IsStudio() and not MonetizationService:HasPass(player, item.pass) then
			removed[uid] = object
			refund += tonumber(object.paid) or 0
		end
	end
	if next(removed) then
		DataService:Update(player, "plot", function(plot)
			for uid in removed do
				plot.objects[uid] = nil
			end
			return plot
		end)
		local BuildService = require(script.Parent.BuildService) :: any
		for uid, object in removed do
			BuildService.ObjectRemoved:Fire(player, uid, object)
		end
		if refund > 0 then
			CurrencyService:AddCash(player, refund, "passRefund")
		end
		Net.Notify(player, ("👑 VIP-Objekte brauchen den VIP-Pass – entfernt, %s Cash zurück."):format(NumberFormat.Compact(refund)), "info")
	end
end

local function loadPasses(player: Player)
	for key in Monetization.GamePasses do
		MonetizationService:HasPass(player, key)
	end
	applyPassRewards(player)
end

---------------------------------------------------------------------
-- Entwicklerprodukte
---------------------------------------------------------------------
local function grantProduct(player: Player, product: any): boolean
	local data = DataService:GetData(player)
	if not data then
		return false
	end
	if product.eventPremium then
		local EventService = require(script.Parent.EventService) :: any
		return EventService:GrantPremium(player, product.eventPlus == true)
	end
	if product.boost then
		-- Server-Boost: gilt für alle, die Ansage kommt vom MultiplayerService
		return MultiplayerService:ActivateBoost(product.boost, player)
	end
	local parts = {}
	if product.toxin then
		CurrencyService:AddToxin(player, product.toxin, "robux")
		table.insert(parts, ("+%d Toxin"):format(product.toxin))
	end
	if product.cashLevels then
		local cash = Quests.LevelCash(data.level) * product.cashLevels
		CurrencyService:AddCash(player, cash, "robux")
		table.insert(parts, ("+%s Cash"):format(NumberFormat.Compact(cash)))
	end
	Net.Notify(player, ("%s %s: %s – danke!"):format(product.icon, product.name, table.concat(parts, ", ")), "success")
	Net.Effect(player, "sound", { name = "LevelUp" })
	return true
end

local function processReceipt(receipt: any): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local data = DataService:GetData(player)
	if not data then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local receiptId = tostring(receipt.PurchaseId)
	if data.purchases.receipts[receiptId] then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	local product = Monetization.ProductById(receipt.ProductId)
	if not product then
		warn(("[Monetization] Unbekanntes Produkt %s – bitte Configs/Monetization prüfen"):format(tostring(receipt.ProductId)))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if not grantProduct(player, product) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	-- Quittung merken (älteste entfernen, damit die Liste klein bleibt)
	local receipts = data.purchases.receipts
	receipts[receiptId] = os.time()
	local count = 0
	local oldestId, oldestTime = nil, math.huge
	for id, time in receipts do
		count += 1
		if time < oldestTime then
			oldestId, oldestTime = id, time
		end
	end
	if count > MAX_RECEIPTS and oldestId then
		receipts[oldestId] = nil
	end
	-- sofort speichern, damit der Kauf nicht verloren geht
	if not DataService:SaveNow(player) then
		-- Speichern fehlgeschlagen: Roblox fragt später erneut nach, die Quittung verhindert Doppelungen
		warn("[Monetization] Speichern nach Kauf fehlgeschlagen (wird beim nächsten Speichern nachgeholt)")
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function MonetizationService:Init()
	MarketplaceService.ProcessReceipt = processReceipt
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
		if not purchased then
			return
		end
		local pass = Monetization.PassById(passId)
		if pass then
			setOwned(player, pass.key, true)
			Net.Notify(player, ("%s %s freigeschaltet – danke!"):format(pass.icon, pass.name), "success")
			applyPassRewards(player)
		end
	end)
	DataService.ProfileLoaded:Connect(function(player: Player)
		task.spawn(loadPasses, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		owned[player] = nil
	end)
end

function MonetizationService:Start() end

return MonetizationService
