--!strict
--[[
	CrewService  (ModuleScript)
	Pfad: ServerScriptService/Services/CrewService

	Crews (Clans), Werte in Configs/Social.Crew:
	  - Gründen kostet Toxin, Name wird durch den Roblox-Textfilter geprüft.
	  - Einladen nur von Spielern auf demselben Server; die Crew selbst gilt auf allen Servern
	    (DataStore "ZombieCafe_Crews_v1", Schlüssel = Crew-Id).
	  - Alle Mitglieder sammeln gemeinsam Wochenpunkte (über GameEvents). Punkte werden
	    gesammelt und alle 30 Sekunden gespeichert. Jedes Mitglied holt sich die
	    Belohnungen erreichter Wochenziele selbst ab (data.crew.claimed).
	  - Wochen-Rangliste der Crews über einen OrderedDataStore pro Woche.
	In Studio ohne API-Zugriff läuft alles im Arbeitsspeicher (geht beim Stoppen verloren).

	Gespeicherte Crew: { id, name, icon, owner = userId, members = { [userIdString] = Name },
	                     week, points }
	Spieler-Attribut "Crew" = "<icon> <Name>" (für Rangliste und Anzeige).
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage.Shared
local Social = require(Shared.Configs.Social)
local Quests = require(Shared.Configs.Quests)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local CurrencyService = require(script.Parent.CurrencyService)
local GameEvents = require(script.Parent.GameEvents)

local STORE_NAME = "ZombieCafe_Crews_v1"
local BOARD_PREFIX = "ZombieCafe_CrewWeek_"
local FLUSH_INTERVAL = 30
local REFRESH_INTERVAL = 60
local BOARD_CACHE = 120
local INVITE_TIMEOUT = 60

local CrewService = {}

local store: DataStore? = nil
local memory: { [string]: any } = {} -- Ersatz in Studio
local crews: { [string]: any } = {} -- zuletzt bekannter Stand
local crewOf: { [Player]: string } = {}
local pending: { [string]: number } = {} -- noch nicht gespeicherte Punkte
local invites: { [Player]: { [string]: number } } = {}
local boardCache: { any } = {}
local boardFetchedAt = -math.huge
local boardWeek = -1

local function currentWeek(): number
	return Quests.WeekNumber(os.time())
end

local function useMemory(): boolean
	return store == nil or DataService:IsUsingMockStore()
end

local function normalizeWeek(record: any)
	local week = currentWeek()
	if record.week ~= week then
		record.week = week
		record.points = 0
	end
end

---------------------------------------------------------------------
-- Speichern / Laden
---------------------------------------------------------------------
local function readCrew(id: string): any?
	if useMemory() then
		return memory[id]
	end
	local ok, result = pcall(function()
		return (store :: DataStore):GetAsync(id)
	end)
	if not ok then
		warn("[CrewService] Laden fehlgeschlagen: " .. tostring(result))
		return nil
	end
	return result
end

-- transform bekommt den alten Stand und gibt den neuen zurück (nil = nichts ändern)
local function updateCrew(id: string, transform: (any?) -> any?): any?
	if useMemory() then
		local result = transform(memory[id])
		if result ~= nil then
			memory[id] = result
		end
		return result
	end
	local ok, result = pcall(function()
		return (store :: DataStore):UpdateAsync(id, function(old)
			return transform(old)
		end)
	end)
	if not ok then
		warn("[CrewService] Speichern fehlgeschlagen: " .. tostring(result))
		return nil
	end
	return result
end

local function removeCrew(id: string)
	crews[id] = nil
	if useMemory() then
		memory[id] = nil
		return
	end
	local dataStore = store :: DataStore
	pcall(function()
		dataStore:RemoveAsync(id)
	end)
	pcall(function()
		DataStoreService:GetOrderedDataStore(BOARD_PREFIX .. currentWeek()):RemoveAsync(id)
	end)
end

local function memberCount(record: any): number
	local count = 0
	for _ in record.members do
		count += 1
	end
	return count
end

---------------------------------------------------------------------
-- Spieler <-> Crew
---------------------------------------------------------------------
local function setPlayerCrew(player: Player, record: any?)
	local data = DataService:GetData(player)
	if record then
		crewOf[player] = record.id
		crews[record.id] = record
		player:SetAttribute("Crew", ("%s %s"):format(record.icon, record.name))
		if data then
			data.crew.id = record.id
		end
	else
		crewOf[player] = nil
		player:SetAttribute("Crew", nil)
		if data then
			data.crew.id = ""
		end
	end
	if data then
		DataService:Replicate(player, "crew")
	end
end

local function loadPlayerCrew(player: Player)
	local data = DataService:GetData(player)
	if not data or data.crew.id == "" then
		return
	end
	local record = readCrew(data.crew.id)
	if player.Parent ~= Players then
		return
	end
	if record and record.members[tostring(player.UserId)] then
		normalizeWeek(record)
		setPlayerCrew(player, record)
	else
		-- Crew aufgelöst oder rausgeworfen, während man offline war
		setPlayerCrew(player, nil)
		Net.Notify(player, "Du bist in keiner Crew mehr.", "info")
	end
end

local function notifyMembers(id: string, message: string, except: Player?)
	for player, crewId in crewOf do
		if crewId == id and player ~= except then
			Net.Notify(player, message, "info")
		end
	end
end

---------------------------------------------------------------------
-- Punkte
---------------------------------------------------------------------
local function onGameEvent(player: Player, event: string, amount: number)
	local id = crewOf[player]
	local perEvent = Social.Crew.points[event]
	if not id or not perEvent then
		return
	end
	pending[id] = (pending[id] or 0) + perEvent * amount
end

local function flushPoints()
	local list = pending
	pending = {}
	for id, points in list do
		local record = updateCrew(id, function(old)
			if not old then
				return nil
			end
			normalizeWeek(old)
			old.points += points
			return old
		end)
		if record then
			crews[id] = record
			if not useMemory() then
				pcall(function()
					DataStoreService:GetOrderedDataStore(BOARD_PREFIX .. record.week):SetAsync(id, math.floor(record.points))
				end)
			end
		end
	end
end

local function refreshCrews()
	local seen: { [string]: boolean } = {}
	for _, id in crewOf do
		if not seen[id] then
			seen[id] = true
			local record = readCrew(id)
			if record then
				normalizeWeek(record)
				crews[id] = record
			end
		end
	end
end

local function weeklyBoard(): { any }
	local week = currentWeek()
	if useMemory() then
		local list = {}
		for _, record in memory do
			normalizeWeek(record)
			table.insert(list, { name = record.name, icon = record.icon, points = math.floor(record.points) })
		end
		table.sort(list, function(a, b)
			return a.points > b.points
		end)
		return list
	end
	if week == boardWeek and os.clock() - boardFetchedAt < BOARD_CACHE then
		return boardCache
	end
	boardWeek = week
	boardFetchedAt = os.clock()
	local ok, page = pcall(function()
		return DataStoreService:GetOrderedDataStore(BOARD_PREFIX .. week):GetSortedAsync(false, 10):GetCurrentPage()
	end)
	if not ok then
		return boardCache
	end
	local list = {}
	for _, entry in page do
		local record = crews[entry.key] or readCrew(entry.key)
		if record then
			crews[entry.key] = record
			table.insert(list, { name = record.name, icon = record.icon, points = tonumber(entry.value) or 0 })
		end
	end
	boardCache = list
	return list
end

---------------------------------------------------------------------
-- Remotes
---------------------------------------------------------------------
local function filterName(player: Player, name: string): string?
	local ok, result = pcall(function()
		local filtered = TextService:FilterStringAsync(name, player.UserId, Enum.TextFilterContext.PublicChat)
		return filtered:GetNonChatStringForBroadcastAsync()
	end)
	if not ok then
		-- In Studio ist der Filter manchmal nicht erreichbar: dort trotzdem erlauben
		return if RunService:IsStudio() then name else nil
	end
	if type(result) ~= "string" or result ~= name then
		return nil
	end
	return result
end

local function create(player: Player, rawName: any, icon: any): (boolean, string?)
	local data = DataService:GetData(player)
	if not data then
		return false, nil
	end
	if crewOf[player] or data.crew.id ~= "" then
		return false, "Du bist schon in einer Crew"
	end
	if type(rawName) ~= "string" or type(icon) ~= "string" or not table.find(Social.Crew.icons, icon) then
		return false, "Ungültige Eingabe"
	end
	local name = string.gsub(string.gsub(rawName, "^%s+", ""), "%s+$", "")
	local length = utf8.len(name) or 0
	if length < Social.Crew.nameMin or length > Social.Crew.nameMax then
		return false, ("Der Name muss %d bis %d Zeichen lang sein"):format(Social.Crew.nameMin, Social.Crew.nameMax)
	end
	if not filterName(player, name) then
		return false, "Dieser Name ist nicht erlaubt"
	end
	if not CurrencyService:SpendToxin(player, Social.Crew.createToxin, "crew") then
		return false, ("Nicht genug Toxin (%d nötig)"):format(Social.Crew.createToxin)
	end
	local id = HttpService:GenerateGUID(false)
	local record = {
		id = id,
		name = name,
		icon = icon,
		owner = player.UserId,
		members = { [tostring(player.UserId)] = player.DisplayName },
		week = currentWeek(),
		points = 0,
	}
	local saved = updateCrew(id, function(old)
		if old then
			return nil
		end
		return record
	end)
	if not saved then
		CurrencyService:AddToxin(player, Social.Crew.createToxin, "crewRefund")
		return false, "Crew konnte nicht gespeichert werden – bitte später nochmal"
	end
	setPlayerCrew(player, saved)
	return true, ("%s Crew „%s“ gegründet!"):format(icon, name)
end

local function invite(player: Player, targetUserId: any): (boolean, string?)
	local id = crewOf[player]
	local record = id and crews[id]
	local target = type(targetUserId) == "number" and Players:GetPlayerByUserId(targetUserId)
	if not id or not record then
		return false, "Du bist in keiner Crew"
	end
	if not target or target == player then
		return false, "Dieser Spieler ist nicht da"
	end
	if crewOf[target] then
		return false, ("%s ist schon in einer Crew"):format(target.DisplayName)
	end
	if memberCount(record) >= Social.Crew.maxMembers then
		return false, ("Die Crew ist voll (%d)"):format(Social.Crew.maxMembers)
	end
	local list = invites[target]
	if not list then
		list = {}
		invites[target] = list
	end
	list[id] = os.clock()
	Net.Event("CrewInvitation"):FireClient(target, {
		crewId = id,
		name = record.name,
		icon = record.icon,
		from = player.DisplayName,
	})
	return true, ("📨 Einladung an %s geschickt"):format(target.DisplayName)
end

local function respond(player: Player, crewId: any, accept: any): (boolean, string?)
	local list = invites[player]
	local sentAt = type(crewId) == "string" and list and list[crewId]
	if not sentAt or os.clock() - sentAt > INVITE_TIMEOUT then
		return false, "Die Einladung ist abgelaufen"
	end
	if list then
		list[crewId] = nil
	end
	if accept ~= true then
		return true, nil
	end
	if crewOf[player] then
		return false, "Du bist schon in einer Crew"
	end
	local full = false
	local record = updateCrew(crewId, function(old)
		if not old then
			return nil
		end
		if memberCount(old) >= Social.Crew.maxMembers then
			full = true
			return nil
		end
		old.members[tostring(player.UserId)] = player.DisplayName
		normalizeWeek(old)
		return old
	end)
	if full then
		return false, "Die Crew ist inzwischen voll"
	end
	if not record then
		return false, "Diese Crew gibt es nicht mehr"
	end
	setPlayerCrew(player, record)
	notifyMembers(crewId, ("👋 %s ist der Crew beigetreten!"):format(player.DisplayName), player)
	return true, ("%s Willkommen in der Crew „%s“!"):format(record.icon, record.name)
end

-- Mitglied entfernen (Verlassen oder Rauswurf). Gibt den neuen Stand zurück (nil = aufgelöst)
local function removeMember(id: string, userId: number): any?
	local record = updateCrew(id, function(old)
		if not old then
			return nil
		end
		old.members[tostring(userId)] = nil
		if old.owner == userId then
			local nextOwner = next(old.members)
			old.owner = if nextOwner then tonumber(nextOwner) else 0
		end
		return old
	end)
	if record and memberCount(record) == 0 then
		removeCrew(id)
		return nil
	end
	if record then
		crews[id] = record
	end
	return record
end

local function leave(player: Player): (boolean, string?)
	local id = crewOf[player]
	if not id then
		return false, "Du bist in keiner Crew"
	end
	local record = removeMember(id, player.UserId)
	setPlayerCrew(player, nil)
	if record then
		notifyMembers(id, ("%s hat die Crew verlassen."):format(player.DisplayName), nil)
	end
	return true, "Du hast die Crew verlassen"
end

local function kick(player: Player, targetUserId: any): (boolean, string?)
	local id = crewOf[player]
	local record = id and crews[id]
	if not id or not record or record.owner ~= player.UserId then
		return false, "Nur der Crew-Chef kann Mitglieder entfernen"
	end
	if type(targetUserId) ~= "number" or targetUserId == player.UserId or not record.members[tostring(targetUserId)] then
		return false, "Ungültiges Mitglied"
	end
	local name = record.members[tostring(targetUserId)]
	removeMember(id, targetUserId)
	local target = Players:GetPlayerByUserId(targetUserId)
	if target then
		setPlayerCrew(target, nil)
		Net.Notify(target, "Du wurdest aus der Crew entfernt.", "warning")
	end
	return true, ("%s wurde aus der Crew entfernt"):format(tostring(name))
end

local function claim(player: Player): (boolean, string?)
	local data = DataService:GetData(player)
	local id = crewOf[player]
	local record = id and crews[id]
	if not data or not record then
		return false, "Du bist in keiner Crew"
	end
	normalizeWeek(record)
	local week = currentWeek()
	if data.crew.week ~= week then
		data.crew.week = week
		data.crew.claimed = 0
	end
	local cash, toxin, count = 0, 0, 0
	for tier, goal in Social.Crew.goals do
		if tier > data.crew.claimed and record.points + (pending[id] or 0) >= goal.points then
			data.crew.claimed = tier
			cash += Quests.LevelCash(data.level) * goal.cashLevels
			toxin += goal.toxin
			count += 1
		end
	end
	if count == 0 then
		return false, "Noch kein neues Wochenziel erreicht"
	end
	CurrencyService:AddCash(player, cash, "crew")
	CurrencyService:AddToxin(player, toxin, "crew")
	DataService:Replicate(player, "crew")
	return true, ("🏆 %d Wochenziel(e) eingesammelt: +%d Cash, +%d Toxin"):format(count, cash, toxin)
end

local function getCrew(player: Player): (boolean, string?, any)
	local data = DataService:GetData(player)
	if not data then
		return false, nil, nil
	end
	local id = crewOf[player]
	local record = id and crews[id]
	local result: { [string]: any } = { createToxin = Social.Crew.createToxin, board = weeklyBoard() }
	if record and id then
		normalizeWeek(record)
		local members = {}
		for userId, name in record.members do
			local numeric = tonumber(userId) or 0
			table.insert(members, {
				userId = numeric,
				name = name,
				online = Players:GetPlayerByUserId(numeric) ~= nil,
				isOwner = numeric == record.owner,
			})
		end
		table.sort(members, function(a, b)
			if a.online ~= b.online then
				return a.online
			end
			return a.name < b.name
		end)
		result.crew = {
			id = id,
			name = record.name,
			icon = record.icon,
			points = math.floor(record.points + (pending[id] or 0)),
			isOwner = record.owner == player.UserId,
			members = members,
			claimed = if data.crew.week == currentWeek() then data.crew.claimed else 0,
		}
	end
	-- Spieler auf diesem Server ohne Crew (zum Einladen)
	local invitable = {}
	for _, other in Players:GetPlayers() do
		if other ~= player and not crewOf[other] then
			table.insert(invitable, { userId = other.UserId, name = other.DisplayName })
		end
	end
	result.invitable = invitable
	return true, nil, result
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function CrewService:Init()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	store = if ok then result else nil

	Net.OnServerInvoke("CrewCreate", create, { rate = 1, burst = 2 })
	Net.OnServerInvoke("CrewInvite", invite, { rate = 1, burst = 3 })
	Net.OnServerInvoke("CrewRespond", respond, { rate = 1, burst = 3 })
	Net.OnServerInvoke("CrewLeave", leave, { rate = 1, burst = 2 })
	Net.OnServerInvoke("CrewKick", kick, { rate = 1, burst = 3 })
	Net.OnServerInvoke("CrewClaim", claim, { rate = 1, burst = 2 })
	Net.OnServerInvoke("GetCrew", getCrew, { rate = 1, burst = 3 })

	GameEvents.Fired:Connect(onGameEvent)
	DataService.ProfileLoaded:Connect(function(player: Player)
		task.spawn(loadPlayerCrew, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		crewOf[player] = nil
		invites[player] = nil
	end)
end

function CrewService:Start()
	task.spawn(function()
		local sinceRefresh = 0
		while true do
			task.wait(FLUSH_INTERVAL)
			flushPoints()
			sinceRefresh += FLUSH_INTERVAL
			if sinceRefresh >= REFRESH_INTERVAL then
				sinceRefresh = 0
				refreshCrews()
			end
		end
	end)
end

game:BindToClose(function()
	flushPoints()
end)

return CrewService
