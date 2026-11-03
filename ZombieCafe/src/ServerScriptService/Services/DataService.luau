--!strict
--[[
	DataService  (ModuleScript)
	Pfad: ServerScriptService/Services/DataService

	Laden & Speichern der Spielstände.
	- Session-Locking: Beim Laden wird ein Lock (SessionId + Zeit) in den Datensatz geschrieben.
	  Ein anderer Server wartet, bis das Lock frei oder verwaist ist. Beim Speichern wird geprüft,
	  ob das Lock noch uns gehört – sonst wird NICHT überschrieben (verhindert Item-Duplikation).
	- Autosave alle GameConfig.Data.AutosaveInterval Sekunden, Speichern bei PlayerRemoving
	  und game:BindToClose.
	- Retry mit exponentiellem Backoff bei DataStore-Fehlern.
	- Versionsnummer + Migrationen (ServerScriptService/Data/Migrations).
	- Offline-Fortschritt: ProfileLoaded liefert die Sekunden seit dem letzten Online-Sein.
	- In Studio ohne API-Zugriff wird automatisch ein Speicher-Ersatz im RAM benutzt.

	Andere Services verändern Daten NUR über Set/Update/Replicate, damit der Client informiert wird.
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Configs.GameConfig)
local Economy = require(Shared.Configs.Economy)
local Pets = require(Shared.Configs.Pets)
local Signal = require(Shared.Util.Signal)
local TableUtil = require(Shared.Util.TableUtil)
local Types = require(Shared.Util.Types)
local Net = require(Shared.Net)

local DataTemplate = require(ServerScriptService.Data.DataTemplate)
local Migrations = require(ServerScriptService.Data.Migrations)

type PlayerData = Types.PlayerData

type Profile = {
	player: Player,
	key: string,
	data: PlayerData,
	lastPlaytimeTick: number,
	saving: boolean,
	released: boolean,
	lockLost: boolean,
}

-- Gemeinsame Schnittstelle für echten DataStore und RAM-Ersatz
type Store = {
	UpdateAsync: (self: any, key: string, transform: (any) -> any) -> any,
}

local CFG = GameConfig.Data

-- Eindeutige Id dieser Server-Sitzung (game.JobId ist in Studio leer)
local SESSION_ID = HttpService:GenerateGUID(false)

local DataService = {}

-- (player: Player, data: PlayerData, offlineSeconds: number)
DataService.ProfileLoaded = Signal.new()
-- (player: Player) – nachdem der Spielstand final gespeichert wurde
DataService.ProfileReleased = Signal.new()
-- (player: Player, key: string, value: any)
DataService.Changed = Signal.new()

local store: Store
local usingMockStore = false
local profiles: { [Player]: Profile } = {}
local loading: { [Player]: boolean } = {}
local releasingUserIds: { [number]: boolean } = {}
local beforeSaveCallbacks: { (Player, PlayerData) -> () } = {}
local shuttingDown = false
local dataChangedRemote: RemoteEvent

---------------------------------------------------------------------
-- RAM-Speicher für Studio ohne API-Zugriff (Daten gehen beim Stoppen verloren)
---------------------------------------------------------------------
local MockStore = {}
MockStore.__index = MockStore

function MockStore.new(): Store
	return (setmetatable({ _records = {} }, MockStore) :: any) :: Store
end

function MockStore.UpdateAsync(self: any, key: string, transform: (any) -> any): any
	task.wait(0.05) -- simuliert Netzwerk-Latenz
	local old = TableUtil.DeepCopy(self._records[key])
	local new = transform(old)
	if new == nil then
		return nil
	end
	self._records[key] = TableUtil.DeepCopy(new)
	return TableUtil.DeepCopy(new)
end

---------------------------------------------------------------------
-- Hilfsfunktionen
---------------------------------------------------------------------
local function keyFor(userId: number): string
	return CFG.KeyPrefix .. tostring(userId)
end

local function backoff(attempt: number)
	task.wait(CFG.RetryBaseDelay * 2 ^ (attempt - 1))
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- Korrigiert kaputte Zahlenwerte (Schutz gegen beschädigte Datensätze)
local function sanitize(data: any)
	local defaults = {
		cash = Economy.StartCash,
		toxin = Economy.StartToxin,
		xp = 0,
		level = 1,
		cafeRating = Economy.StartRating,
	}
	for key, default in defaults do
		if not isFiniteNumber(data[key]) or data[key] < 0 then
			warn(("[DataService] Ungültiger Wert für '%s' – auf %s gesetzt"):format(key, tostring(default)))
			data[key] = default
		end
	end
	data.level = math.max(1, math.floor(data.level))
end

local function prepareData(raw: any): PlayerData
	local data: any
	if type(raw) == "table" then
		data = Migrations.Run(raw, DataTemplate.Version)
	else
		-- Neuer Spieler: Vorlage + Start-Einrichtung
		data = DataTemplate.Create()
		DataTemplate.ApplyStarterLayout(data)
		DataTemplate.ApplyStarterZombies(data)
		DataTemplate.ApplyStarterSim(data)
	end
	TableUtil.Reconcile(data, DataTemplate.Create() :: any)
	sanitize(data)
	-- entfernte Pets gegen ihren Ersatz tauschen (auch im Pet-Index)
	local replaced: { [string]: string } = (Pets :: any).Replaced or {}
	for _, owned in data.pets.list do
		if type(owned) == "table" and replaced[owned.id] then
			owned.id = replaced[owned.id]
		end
	end
	for oldId, newId in replaced do
		for _, golden in { false, true } do
			if data.petIndex[Pets.IndexKey(oldId, golden)] then
				data.petIndex[Pets.IndexKey(oldId, golden)] = nil
				data.petIndex[Pets.IndexKey(newId, golden)] = true
			end
		end
	end
	return data :: PlayerData
end

local function updatePlaytime(profile: Profile)
	local now = os.time()
	profile.data.stats.totalPlaySeconds += math.max(0, now - profile.lastPlaytimeTick)
	profile.lastPlaytimeTick = now
end

local function runBeforeSave(profile: Profile)
	for _, callback in beforeSaveCallbacks do
		local ok, err = pcall(callback, profile.player, profile.data)
		if not ok then
			warn("[DataService] Fehler in OnBeforeSave: " .. tostring(err))
		end
	end
end

---------------------------------------------------------------------
-- Laden mit Session-Lock
-- Rückgabe: (erfolgreich, Rohdaten oder nil bei neuem Spieler, Fehlertext)
---------------------------------------------------------------------
local function loadRecord(userId: number): (boolean, any, string?)
	local key = keyFor(userId)
	local lockWaits = 0
	local errorCount = 0

	while true do
		local lockedByOther = false
		local loadedData: any = nil

		local ok, err = pcall(function()
			store:UpdateAsync(key, function(old: any)
				local record = if type(old) == "table" then old else {}
				local lock = record.lock
				local now = os.time()

				if
					type(lock) == "table"
					and lock.sessionId ~= SESSION_ID
					and now - (tonumber(lock.time) or 0) < CFG.LockTimeout
					and lockWaits < CFG.LockWaitAttempts
				then
					-- Ein anderer Server hält den Spielstand noch: nichts schreiben, später erneut versuchen
					lockedByOther = true
					return nil
				end

				if type(lock) == "table" and lock.sessionId ~= SESSION_ID then
					warn(("[DataService] Übernehme Lock für %s (alte Sitzung reagiert nicht)"):format(key))
				end

				lockedByOther = false
				record.lock = { sessionId = SESSION_ID, time = now }
				loadedData = record.data
				return record
			end)
		end)

		if not ok then
			errorCount += 1
			warn(("[DataService] Laden fehlgeschlagen (%d/%d) für %s: %s"):format(errorCount, CFG.MaxRetries, key, tostring(err)))
			if errorCount >= CFG.MaxRetries then
				return false, nil, tostring(err)
			end
			backoff(errorCount)
		elseif lockedByOther then
			lockWaits += 1
			task.wait(CFG.LockWaitDelay)
		else
			return true, loadedData, nil
		end
	end
end

-- Nur Lock freigeben, ohne Daten zu verändern (Spieler hat während des Ladens verlassen)
local function releaseLockOnly(userId: number)
	local key = keyFor(userId)
	for attempt = 1, CFG.MaxRetries do
		local ok = pcall(function()
			store:UpdateAsync(key, function(old: any)
				if type(old) ~= "table" or type(old.lock) ~= "table" or old.lock.sessionId ~= SESSION_ID then
					return nil
				end
				old.lock = nil
				return old
			end)
		end)
		if ok then
			return
		end
		backoff(attempt)
	end
end

---------------------------------------------------------------------
-- Speichern
---------------------------------------------------------------------
local function saveProfile(profile: Profile, release: boolean): boolean
	-- Nie zwei Speichervorgänge gleichzeitig für denselben Spieler
	while profile.saving do
		task.wait()
	end
	if profile.lockLost then
		return false
	end
	profile.saving = true

	runBeforeSave(profile)
	updatePlaytime(profile)
	profile.data.stats.lastOnline = os.time()
	local snapshot = TableUtil.DeepCopy(profile.data)

	local success = false
	local lockLost = false

	for attempt = 1, CFG.MaxRetries do
		local ok, err = pcall(function()
			store:UpdateAsync(profile.key, function(old: any)
				local record = if type(old) == "table" then old else {}
				local lock = record.lock
				if type(lock) == "table" and lock.sessionId ~= SESSION_ID then
					-- Eine andere Sitzung besitzt den Spielstand -> nicht überschreiben
					lockLost = true
					return nil
				end
				lockLost = false
				record.data = snapshot
				record.savedAt = os.time()
				record.lock = if release then nil else { sessionId = SESSION_ID, time = os.time() }
				return record
			end)
		end)

		if ok then
			success = not lockLost
			break
		end
		warn(("[DataService] Speichern fehlgeschlagen (%d/%d) für %s: %s"):format(attempt, CFG.MaxRetries, profile.key, tostring(err)))
		if attempt < CFG.MaxRetries then
			backoff(attempt)
		end
	end

	profile.saving = false

	if lockLost then
		profile.lockLost = true
		warn(("[DataService] Lock für %s verloren – Spielstand wird in dieser Sitzung nicht mehr gespeichert"):format(profile.key))
		if not release and profile.player.Parent == Players then
			profile.player:Kick("Dein Spielstand wurde in einer anderen Sitzung geöffnet.")
		end
	end

	return success
end

local function releaseProfile(player: Player)
	local profile = profiles[player]
	if not profile or profile.released then
		return
	end
	profile.released = true
	releasingUserIds[player.UserId] = true

	saveProfile(profile, true)

	profiles[player] = nil
	releasingUserIds[player.UserId] = nil
	DataService.ProfileReleased:Fire(player)
end

---------------------------------------------------------------------
-- Spieler betritt / verlässt
---------------------------------------------------------------------
local function onPlayerAdded(player: Player)
	if shuttingDown or loading[player] or profiles[player] then
		return
	end
	loading[player] = true

	-- Schneller Rejoin auf denselben Server: warten, bis der alte Spielstand gespeichert ist
	while releasingUserIds[player.UserId] do
		task.wait(0.1)
	end

	local ok, raw, err = loadRecord(player.UserId)
	loading[player] = nil

	if not ok then
		warn(("[DataService] Spielstand von %s konnte nicht geladen werden: %s"):format(player.Name, tostring(err)))
		player:Kick("Dein Spielstand konnte nicht geladen werden. Bitte versuche es gleich noch einmal.")
		return
	end

	if player.Parent ~= Players then
		-- Spieler ist während des Ladens gegangen
		task.spawn(releaseLockOnly, player.UserId)
		return
	end

	local data = prepareData(raw)
	local now = os.time()
	local offlineSeconds = if data.stats.lastOnline > 0 then math.max(0, now - data.stats.lastOnline) else 0
	-- In Studio keine Offline-Belohnungen (Testen soll nicht durch Pausen zwischen den Tests verfälscht werden)
	if RunService:IsStudio() and not workspace:GetAttribute("TestOffline") then
		offlineSeconds = 0
	end

	if data.stats.firstJoin == 0 then
		data.stats.firstJoin = now
	end
	data.stats.sessions += 1
	data.stats.lastOnline = now

	local profile: Profile = {
		player = player,
		key = keyFor(player.UserId),
		data = data,
		lastPlaytimeTick = now,
		saving = false,
		released = false,
		lockLost = false,
	}
	profiles[player] = profile
	player:SetAttribute("DataLoaded", true)

	print(("[DataService] %s geladen (offline: %d s, Speicher: %s)"):format(
		player.Name,
		offlineSeconds,
		if usingMockStore then "RAM/Studio" else "DataStore"
	))
	DataService.ProfileLoaded:Fire(player, data, offlineSeconds)
end

local function onPlayerRemoving(player: Player)
	releaseProfile(player)
end

---------------------------------------------------------------------
-- Öffentliche API
---------------------------------------------------------------------

-- Live-Datentabelle (nur lesen! Ändern über Set/Update/Replicate)
function DataService:GetData(player: Player): PlayerData?
	local profile = profiles[player]
	return if profile and not profile.released then profile.data else nil
end

function DataService:IsLoaded(player: Player): boolean
	return self:GetData(player) ~= nil
end

-- Wartet, bis der Spielstand geladen ist (oder Timeout / Spieler weg)
function DataService:WaitForData(player: Player, timeout: number?): PlayerData?
	local deadline = os.clock() + (timeout or CFG.ClientWaitTimeout)
	while os.clock() < deadline and player.Parent == Players do
		local data = self:GetData(player)
		if data then
			return data
		end
		task.wait(0.1)
	end
	return self:GetData(player)
end

-- Setzt einen Top-Level-Wert und schickt ihn an den Client
function DataService:Set(player: Player, key: string, value: any): boolean
	local profile = profiles[player]
	if not profile or profile.released then
		return false
	end
	(profile.data :: any)[key] = value
	dataChangedRemote:FireClient(player, key, value)
	DataService.Changed:Fire(player, key, value)
	return true
end

-- Ändert einen Top-Level-Wert über eine Funktion (darf die Tabelle auch direkt verändern)
function DataService:Update(player: Player, key: string, updater: (any) -> any): boolean
	local profile = profiles[player]
	if not profile or profile.released then
		return false
	end
	local old = (profile.data :: any)[key]
	local new = updater(old)
	if new == nil then
		new = old
	end
	return self:Set(player, key, new)
end

-- Erneut an den Client senden (nach direkter Änderung verschachtelter Tabellen)
function DataService:Replicate(player: Player, key: string)
	local data = self:GetData(player)
	if data then
		self:Set(player, key, (data :: any)[key])
	end
end

-- Callback, der vor JEDEM Speichern synchron aufgerufen wird
-- (z. B. damit CookingService laufende Timer in die Daten schreibt)
function DataService:OnBeforeSave(callback: (Player, PlayerData) -> ())
	table.insert(beforeSaveCallbacks, callback)
end

-- Sofort speichern (z. B. nach einem wichtigen Kauf)
function DataService:SaveNow(player: Player): boolean
	local profile = profiles[player]
	if not profile or profile.released then
		return false
	end
	return saveProfile(profile, false)
end

-- Nur für Tests in Studio: Spielstand auf Vorlage zurücksetzen
function DataService:ResetData(player: Player)
	local profile = profiles[player]
	if not profile then
		return
	end
	local fresh = DataTemplate.Create()
	DataTemplate.ApplyStarterLayout(fresh)
	DataTemplate.ApplyStarterZombies(fresh)
	DataTemplate.ApplyStarterSim(fresh)
	fresh.stats.firstJoin = os.time()
	profile.data = fresh
	player:Kick("Spielstand zurückgesetzt. Bitte erneut beitreten.")
end

function DataService:IsUsingMockStore(): boolean
	return usingMockStore
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function DataService:Init()
	dataChangedRemote = Net.Event("DataChanged")

	-- DataStore verfügbar? (In Studio nur mit "Enable Studio Access to API Services")
	local ok, err = pcall(function()
		local dataStore = DataStoreService:GetDataStore(CFG.StoreName)
		dataStore:GetAsync("__connection_test")
		store = dataStore :: any
	end)
	if not ok then
		if RunService:IsStudio() then
			usingMockStore = true
			store = MockStore.new()
			warn("[DataService] Kein DataStore-Zugriff in Studio – nutze RAM-Speicher (Daten gehen beim Stoppen verloren).")
			warn("[DataService] Grund: " .. tostring(err))
		else
			-- Live-Server: echten Store trotzdem nutzen, die Retries fangen kurze Ausfälle ab
			warn("[DataService] DataStore-Test fehlgeschlagen: " .. tostring(err))
			store = DataStoreService:GetDataStore(CFG.StoreName) :: any
		end
	end

	Net.OnServerInvoke("GetPlayerData", function(player: Player)
		return self:WaitForData(player, CFG.ClientWaitTimeout)
	end, { rate = 1, burst = 3 })
end

function DataService:Start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	-- Autosave
	task.spawn(function()
		while true do
			task.wait(CFG.AutosaveInterval)
			local list: { Profile } = {}
			for _, profile in profiles do
				table.insert(list, profile)
			end
			for _, profile in list do
				if not profile.released then
					task.spawn(saveProfile, profile, false)
					task.wait(0.5) -- Speichervorgänge etwas verteilen
				end
			end
		end
	end)

	-- Server fährt herunter: alle speichern und Locks freigeben
	game:BindToClose(function()
		shuttingDown = true
		local pending = 0
		for player in profiles do
			pending += 1
			task.spawn(function()
				releaseProfile(player)
				pending -= 1
			end)
		end
		local started = os.clock()
		while pending > 0 and os.clock() - started < CFG.ShutdownTimeout do
			task.wait(0.1)
		end
	end)
end

return DataService
