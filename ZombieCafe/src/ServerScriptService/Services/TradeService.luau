--!strict
--[[
	TradeService  (ModuleScript)
	Pfad: ServerScriptService/Services/TradeService

	Pet-Tausch zwischen zwei Spielern auf demselben Server:
	  1. A fragt B an (TradeRequest). B bekommt die Anfrage und nimmt an oder lehnt ab (TradeRespond).
	  2. Beide legen Pets in ihr Angebot (TradeSetOffer, max. Social.TradeMaxPets).
	  3. Beide drücken "Bereit" (TradeSetReady). Dann läuft ein Countdown (Social.TradeCountdown).
	     Jede Änderung am Angebot nimmt "Bereit" bei beiden zurück und stoppt den Countdown.
	  4. Nach dem Countdown prüft der Server alles erneut und tauscht in einem Schritt.
	Der Client bekommt den Stand über das Remote "TradeUpdate" (nil = Tausch beendet).
	Sicherheit: Nur der Server verändert Pets. Angebote werden beim Tausch noch einmal
	gegen den echten Besitz geprüft, danach wird sofort gespeichert.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Social = require(Shared.Configs.Social)
local Pets = require(Shared.Configs.Pets)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local SimWorldService = require(script.Parent.SimWorldService)

local TradeService = {}

type Trade = {
	players: { Player },
	offers: { [Player]: { string } },
	ready: { [Player]: boolean },
	version: number,
	countdownEnds: number?,
}

local REQUEST_TIMEOUT = 30

local trades: { [Player]: Trade } = {}
local requests: { [Player]: { [Player]: number } } = {} -- requests[target][from] = Zeitpunkt

local function partnerOf(trade: Trade, player: Player): Player
	return if trade.players[1] == player then trade.players[2] else trade.players[1]
end

local function petList(player: Player, uids: { string }): { any }
	local data = DataService:GetData(player)
	local list = {}
	if data then
		for _, uid in uids do
			local owned = data.pets.list[uid]
			if owned then
				table.insert(list, { uid = uid, id = owned.id, golden = owned.golden == true })
			end
		end
	end
	return list
end

local function sendState(trade: Trade)
	for _, player in trade.players do
		local partner = partnerOf(trade, player)
		Net.Event("TradeUpdate"):FireClient(player, {
			kind = "trade",
			partner = partner.DisplayName,
			mine = petList(player, trade.offers[player]),
			theirs = petList(partner, trade.offers[partner]),
			myReady = trade.ready[player] == true,
			theirReady = trade.ready[partner] == true,
			countdownEnds = trade.countdownEnds,
		})
	end
end

local function closeTrade(trade: Trade, message: string?)
	for _, player in trade.players do
		if trades[player] == trade then
			trades[player] = nil
		end
		if player.Parent == Players then
			Net.Event("TradeUpdate"):FireClient(player, nil)
			if message then
				Net.Notify(player, message, "info")
			end
		end
	end
end

-- Prüft ein Angebot gegen den echten Besitz
local function validOffer(player: Player, uids: { string }): boolean
	local data = DataService:GetData(player)
	if not data then
		return false
	end
	local seen = {}
	for _, uid in uids do
		if seen[uid] or not data.pets.list[uid] then
			return false
		end
		seen[uid] = true
	end
	return true
end

local function petCount(data: any): number
	local count = 0
	for _ in data.pets.list do
		count += 1
	end
	return count
end

local function execute(trade: Trade)
	local a, b = trade.players[1], trade.players[2]
	local dataA, dataB = DataService:GetData(a), DataService:GetData(b)
	if not dataA or not dataB or not validOffer(a, trade.offers[a]) or not validOffer(b, trade.offers[b]) then
		closeTrade(trade, "❌ Tausch abgebrochen: Angebot hat sich geändert")
		return
	end
	local giveA, giveB = #trade.offers[a], #trade.offers[b]
	if giveA == 0 and giveB == 0 then
		closeTrade(trade, "Tausch ohne Pets beendet")
		return
	end
	if petCount(dataA) - giveA + giveB > Pets.MaxInventory or petCount(dataB) - giveB + giveA > Pets.MaxInventory then
		closeTrade(trade, ("❌ Tausch abgebrochen: Inventar voll (max. %d Pets)"):format(Pets.MaxInventory))
		return
	end
	-- Pets herausnehmen (auch aus "Ausgerüstet")
	local function take(data: any, uids: { string }): { any }
		local taken = {}
		for _, uid in uids do
			local owned = data.pets.list[uid]
			data.pets.list[uid] = nil
			local index = table.find(data.pets.equipped, uid)
			if index then
				table.remove(data.pets.equipped, index)
			end
			table.insert(taken, owned)
		end
		return taken
	end
	local function give(data: any, pets: { any })
		for _, owned in pets do
			local uid = "p" .. data.pets.nextUid
			data.pets.nextUid += 1
			data.pets.list[uid] = { id = owned.id, golden = if owned.golden then true else nil }
		end
	end
	local fromA = take(dataA, trade.offers[a])
	local fromB = take(dataB, trade.offers[b])
	give(dataA, fromB)
	give(dataB, fromA)
	closeTrade(trade, nil)
	for _, entry in { { a, b, fromB }, { b, a, fromA } } do
		local player, partner, received = entry[1], entry[2], entry[3]
		SimWorldService:RefreshPets(player)
		DataService:SaveNow(player)
		local icons = {}
		for _, owned in received do
			local pet = Pets.List[owned.id]
			table.insert(icons, (if owned.golden then "✨ " else "") .. (if pet then pet.name else "?"))
		end
		Net.Notify(player, ("🤝 Tausch mit %s fertig! Erhalten: %s"):format(partner.DisplayName, if #icons > 0 then table.concat(icons, ", ") else "nichts"), "success")
		Net.Effect(player, "sound", { name = "LevelUp" })
	end
end

local function changed(trade: Trade)
	trade.version += 1
	trade.ready = {}
	trade.countdownEnds = nil
	sendState(trade)
end

---------------------------------------------------------------------
-- Remotes
---------------------------------------------------------------------
local function request(player: Player, targetUserId: any): (boolean, string?)
	local target = type(targetUserId) == "number" and Players:GetPlayerByUserId(targetUserId)
	if not target or target == player then
		return false, "Dieser Spieler ist nicht da"
	end
	if trades[player] then
		return false, "Du tauschst gerade schon"
	end
	if trades[target] then
		return false, ("%s tauscht gerade schon"):format(target.DisplayName)
	end
	local list = requests[target]
	if not list then
		list = {}
		requests[target] = list
	end
	list[player] = os.clock()
	Net.Event("TradeUpdate"):FireClient(target, { kind = "request", from = player.DisplayName, fromUserId = player.UserId })
	return true, ("🔄 Tausch-Anfrage an %s geschickt"):format(target.DisplayName)
end

local function respond(player: Player, fromUserId: any, accept: any): (boolean, string?)
	local from = type(fromUserId) == "number" and Players:GetPlayerByUserId(fromUserId)
	local list = requests[player]
	local sentAt = from and list and list[from]
	if not from or not list or not sentAt or os.clock() - sentAt > REQUEST_TIMEOUT then
		return false, "Die Anfrage ist abgelaufen"
	end
	list[from] = nil
	if accept ~= true then
		Net.Notify(from, ("%s möchte gerade nicht tauschen"):format(player.DisplayName), "info")
		return true, nil
	end
	if trades[player] or trades[from] then
		return false, "Einer von euch tauscht gerade schon"
	end
	local trade: Trade = { players = { from, player }, offers = { [from] = {}, [player] = {} }, ready = {}, version = 0 }
	trades[from] = trade
	trades[player] = trade
	sendState(trade)
	return true, nil
end

local function setOffer(player: Player, uids: any): (boolean, string?)
	local trade = trades[player]
	if not trade or type(uids) ~= "table" then
		return false, nil
	end
	local list = {}
	for _, uid in uids do
		if type(uid) == "string" then
			table.insert(list, uid)
		end
	end
	if #list > Social.TradeMaxPets then
		return false, ("Höchstens %d Pets pro Tausch"):format(Social.TradeMaxPets)
	end
	if not validOffer(player, list) then
		return false, "Ungültiges Angebot"
	end
	trade.offers[player] = list
	changed(trade)
	return true, nil
end

local function setReady(player: Player, ready: any): (boolean, string?)
	local trade = trades[player]
	if not trade then
		return false, nil
	end
	trade.ready[player] = ready == true
	trade.countdownEnds = nil
	local a, b = trade.players[1], trade.players[2]
	if trade.ready[a] and trade.ready[b] then
		trade.countdownEnds = os.time() + Social.TradeCountdown
		local version = trade.version
		task.delay(Social.TradeCountdown, function()
			if trades[a] == trade and trade.version == version and trade.ready[a] and trade.ready[b] then
				execute(trade)
			end
		end)
	end
	-- jede Bereit-Änderung zählt als neue Version (stoppt alte Countdowns)
	if not (trade.ready[a] and trade.ready[b]) then
		trade.version += 1
	end
	sendState(trade)
	return true, nil
end

local function cancel(player: Player): (boolean, string?)
	local trade = trades[player]
	if trade then
		closeTrade(trade, ("Tausch abgebrochen von %s"):format(player.DisplayName))
	end
	return true, nil
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function TradeService:Init()
	Net.OnServerInvoke("TradeRequest", request, { rate = 1, burst = 3 })
	Net.OnServerInvoke("TradeRespond", respond, { rate = 2, burst = 4 })
	Net.OnServerInvoke("TradeSetOffer", setOffer, { rate = 6, burst = 10 })
	Net.OnServerInvoke("TradeSetReady", setReady, { rate = 4, burst = 6 })
	Net.OnServerInvoke("TradeCancel", cancel, { rate = 2, burst = 4 })
	Players.PlayerRemoving:Connect(function(player)
		local trade = trades[player]
		if trade then
			closeTrade(trade, ("%s hat das Spiel verlassen"):format(player.DisplayName))
		end
		requests[player] = nil
		for _, list in requests do
			list[player] = nil
		end
	end)
end

function TradeService:Start() end

return TradeService
