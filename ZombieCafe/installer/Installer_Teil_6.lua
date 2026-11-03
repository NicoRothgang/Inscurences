--[[
	Zombie-Café – Installer Teil 6 von 17
	Erzeugt von tools/build_installer.py – nicht von Hand bearbeiten.

	So geht's:
	  1. Roblox Studio: Reiter "Ansicht" (View) -> "Befehlsleiste" (Command Bar) einblenden
	  2. Den GESAMTEN Inhalt dieser Datei in die Befehlsleiste einfügen und Enter drücken
	  3. Im Output erscheint "[Installer] Teil 6/17 fertig"
	  4. Mit dem nächsten Teil weitermachen (Reihenfolge ist egal, aber alle Teile ausführen)

	Bestehende Skripte gleichen Namens werden ÜBERSCHRIEBEN.
	Enthaltene Skripte: DataService, EventService, GameEvents, MonetizationService
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")
local _, recording = pcall(function()
	return ChangeHistoryService:TryBeginRecording("ZombieCafe Installer Teil 6")
end)
local installed = 0
local failed = 0

local function ensureFolder(parent, name)
	local child = parent:FindFirstChild(name)
	if not child then
		child = Instance.new("Folder")
		child.Name = name
		child.Parent = parent
	end
	return child
end

local function install(serviceName, folders, name, className, source)
	local parent = game:GetService(serviceName)
	for _, folderName in ipairs(folders) do
		parent = ensureFolder(parent, folderName)
	end
	local scriptObject = parent:FindFirstChild(name)
	if scriptObject and scriptObject.ClassName ~= className then
		scriptObject:Destroy()
		scriptObject = nil
	end
	if not scriptObject then
		scriptObject = Instance.new(className)
		scriptObject.Name = name
		scriptObject.Parent = parent
	end
	local ok = pcall(function()
		scriptObject.Source = source
	end)
	if not ok then
		-- Bei aktivem "Collaborative Editing" muss der Quelltext so gesetzt werden
		ok = pcall(function()
			ScriptEditorService:UpdateSourceAsync(scriptObject, function()
				return source
			end)
		end)
	end
	if ok then
		installed += 1
	else
		failed += 1
		warn("[Installer] Konnte " .. scriptObject:GetFullName() .. " nicht schreiben")
	end
end

install("ServerScriptService", {"Services"}, "DataService", "ModuleScript", [=[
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
]=])

install("ServerScriptService", {"Services"}, "EventService", "ModuleScript", [=[
--!strict
--[[
	EventService  (ModuleScript)
	Pfad: ServerScriptService/Services/EventService

	Event-Raum mit Battle Pass (Configs/EventPass, erstes Event: 🎃 Kürbis-Fest).

	Jeder Spieler hat seinen eigenen Raum (Workspace/EventRooms/EventRoom_<Grundstück>), weit weg
	von den Cafés. Fest stehende Plätze: 5 Kürbis-Herde, 5 Theken, 5 Tische mit je 2 Stühlen.
	Gesperrte Plätze sind halb durchsichtig und werden mit Kürbiskernen freigeschaltet.

	Ablauf:
	  - Kochen (Remote EventCook): Gericht startet sofort, ohne Zutaten. Fertig -> kommt von selbst
	    auf eine Theke mit demselben Gericht bzw. eine leere Theke (sonst wartet es am Herd).
	  - Gäste (nur solange der Spieler im Raum ist): kommen durch die Tür, setzen sich, wünschen
	    sich ein Gericht. Liegt es auf einer Theke, wird es serviert -> essen -> zahlen -> gehen.
	  - Nicht im Raum / offline: der Raum verkauft langsam weiter, was auf den Theken liegt.
	  - Bezahlung: KEIN Cash, sondern 🪙 Kürbistaler (zum Freischalten/Verbessern im Raum)
	    und 🌰 Kürbiskerne (Pass-Fortschritt).
	  - Freischalten mit Talern: Plätze (EventBuySlot), Gerichte (EventUnlockDish),
	    Herd-Stufen (EventUpgradeStove).
	  - Pass (EventClaim / EventClaimAll): 3 Reihen (kostenlos, Premium, Premium+). Cash gibt
	    es nur hier (EventPass.CashReward: Stunden Café-Einnahmen deines Levels).

	Darstellung beim Client (EventController): Attribute an den Modellen
	  EventSlot, EventKind ("stove"|"counter"|"table"), EventOwner, Locked, Cost,
	  Herd: Recipe, EndsAt, Waiting   Theke: Recipe, Count
	Spieler-Attribute: InEvent, EventRoomCenter
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local EventPass = require(Shared.Configs.EventPass)
local Recipes = require(Shared.Configs.Recipes)
local Furniture = require(Shared.Configs.Furniture)
local Ingredients = require(Shared.Configs.Ingredients)
local ZombieStats = require(Shared.Configs.ZombieStats)
local GameConfig = require(Shared.Configs.GameConfig)
local ModelFactory = require(Shared.Models.ModelFactory)
local AssetLoader = require(Shared.Util.AssetLoader)
local NumberFormat = require(Shared.Util.NumberFormat)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local CurrencyService = require(script.Parent.CurrencyService)
local PlotService = require(script.Parent.PlotService)
local NPCService = require(script.Parent.NPCService)
local GameEvents = require(script.Parent.GameEvents)

-- Spätes Laden (gegenseitige Abhängigkeiten)
local function SimWorldService(): any
	return require(script.Parent.SimWorldService)
end

local EventService = {}

local CELL = GameConfig.Grid.CellSize
local ROOM = EventPass.Room
local ROOM_BASE = Vector3.new(-700, 0, 2600) -- weit weg von Cafés (z ~ 0) und Sammelwelt (z = -3000)
local ROOM_SPACING = 160
local FLOOR_HEIGHT = 0.4
local WALL_HEIGHT = 10
local WALK_SPEED = 10
local SELECTABLE_TAG = "Selectable"
local PREMIUM_SEED_CHANCE = 0.25 -- Premium: 25 % Chance auf +1 Kern pro Portion
local PLUS_SEED_CHANCE = 0.5 -- Premium+: 50 %

type Guest = {
	id: string,
	npc: any,
	seat: string,
	tableSlot: string,
	chairX: number,
	state: string,
	recipe: string,
	patienceEnd: number,
	assigned: boolean?, -- ein Kellner bringt das Gericht schon
}

type Room = {
	player: Player,
	model: Model,
	origin: CFrame,
	center: Vector3,
	slotModels: { [string]: { Model } },
	chairs: { [string]: Model },
	guests: { [string]: Guest },
	seatTaken: { [string]: string },
	nextId: number,
	lastSpawn: number,
	cook: Staff?,
	waiters: { Staff },
}

-- Zombie-Mitarbeiter im Raum (Aussehen von den eigenen Zombies)
type Staff = {
	npc: any,
	busy: boolean,
	target: string?, -- Koch: Herd-Slot, an dem er gerade steht
	idleX: number,
	idleZ: number,
}

local roomsFolder: Folder
local rooms: { [Player]: Room } = {}
local inEvent: { [Player]: boolean } = {}
local awayTimers: { [Player]: number } = {}
local dirty: { [Player]: boolean } = {}

---------------------------------------------------------------------
-- Spielstand
---------------------------------------------------------------------
local function eventData(data: any): any
	local current = EventPass.Current
	local ev = data.event
	if type(ev) ~= "table" then
		ev = {}
		data.event = ev
	end
	if ev.id ~= current.id then
		-- neues Event: alles von vorne (dauerhafte Belohnungen bleiben natürlich)
		ev.id = current.id
		ev.earned = 0
		ev.coins = 0
		ev.premium = false
		ev.plus = false
		ev.claimed = {}
		ev.slots = {}
		ev.stoves = {}
		ev.counters = {}
		ev.dishes = {}
		ev.levels = {}
		ev.lastTick = 0
		ev.served = 0
		ev.starter = false
	end
	ev.earned = tonumber(ev.earned) or 0
	ev.coins = tonumber(ev.coins) or 0
	ev.seeds = nil -- alte Version (Kerne als Währung)
	ev.served = tonumber(ev.served) or 0
	ev.claimed = if type(ev.claimed) == "table" then ev.claimed else {}
	ev.slots = if type(ev.slots) == "table" then ev.slots else {}
	ev.stoves = if type(ev.stoves) == "table" then ev.stoves else {}
	ev.counters = if type(ev.counters) == "table" then ev.counters else {}
	ev.dishes = if type(ev.dishes) == "table" then ev.dishes else {}
	ev.levels = if type(ev.levels) == "table" then ev.levels else {}
	for _, dish in EventPass.Dishes do
		if dish.cost == 0 then
			ev.dishes[dish.id] = true
		end
	end
	for _, list in { EventPass.Stoves, EventPass.Counters, EventPass.Tables } do
		for _, entry in list :: { any } do
			if entry.cost == 0 then
				ev.slots[entry.slot] = true
			end
		end
	end
	return ev
end

local function replicate(player: Player)
	dirty[player] = nil
	DataService:Replicate(player, "event")
end

---------------------------------------------------------------------
-- Theken & Herde (reine Daten)
---------------------------------------------------------------------
-- Legt Portionen auf Theken: zuerst zu gleichen Gerichten, dann auf leere. Rückgabe: abgelegt
local function storeDish(ev: any, recipeId: string, amount: number): number
	local cap = ROOM.CounterCapacity
	local stored = 0
	for pass = 1, 2 do
		for _, entry in EventPass.Counters do
			local left = amount - stored
			if left <= 0 then
				break
			end
			if ev.slots[entry.slot] then
				local counter = ev.counters[entry.slot]
				if pass == 1 and counter and counter.recipe == recipeId and counter.count < cap then
					local add = math.min(cap - counter.count, left)
					counter.count += add
					stored += add
				elseif pass == 2 and (not counter or (tonumber(counter.count) or 0) <= 0) then
					local add = math.min(cap, left)
					ev.counters[entry.slot] = { recipe = recipeId, count = add }
					stored += add
				end
			end
		end
	end
	return stored
end

-- Fertige Herde auf die Theken räumen. Rückgabe: etwas geändert?
local function finishStoves(ev: any, now: number): boolean
	local changed = false
	for slot, stove in ev.stoves do
		if now >= (tonumber(stove.endsAt) or 0) then
			local stored = storeDish(ev, stove.recipe, tonumber(stove.portions) or 0)
			if stored > 0 then
				changed = true
				stove.portions -= stored
			end
			if (tonumber(stove.portions) or 0) <= 0 then
				ev.stoves[slot] = nil
				changed = true
			end
		end
	end
	return changed
end

local function hasStock(ev: any, recipeId: string): boolean
	for _, counter in ev.counters do
		if counter.recipe == recipeId and (tonumber(counter.count) or 0) > 0 then
			return true
		end
	end
	return false
end

-- Nimmt eine Portion von einer Theke. Rückgabe: Theken-Eintrag (oder nil)
local function takeDish(ev: any, recipeId: string): any
	for _, entry in EventPass.Counters do
		local counter = ev.counters[entry.slot]
		if counter and counter.recipe == recipeId and (tonumber(counter.count) or 0) > 0 then
			counter.count -= 1
			if counter.count <= 0 then
				ev.counters[entry.slot] = nil
			end
			return entry
		end
	end
	return nil
end

local function stockList(ev: any): { string }
	local list = {}
	for _, counter in ev.counters do
		if (tonumber(counter.count) or 0) > 0 and not table.find(list, counter.recipe) then
			table.insert(list, counter.recipe)
		end
	end
	return list
end

local function unlockedTables(ev: any): number
	local count = 0
	for _, entry in EventPass.Tables do
		if ev.slots[entry.slot] then
			count += 1
		end
	end
	return count
end

-- Gerichte, die gerade bestellt werden können (Pass-Stufe erreicht + Herd freigeschaltet)
local function availableDishes(ev: any): { string }
	local list = {}
	for _, dish in EventPass.Dishes do
		if ev.dishes[dish.id] then
			for _, stove in EventPass.Stoves do
				if stove.item == dish.stove and ev.slots[stove.slot] then
					table.insert(list, dish.id)
					break
				end
			end
		end
	end
	return list
end

local function isCooking(ev: any, recipeId: string): boolean
	for _, stove in ev.stoves do
		if stove.recipe == recipeId then
			return true
		end
	end
	return false
end

local function chooseOrder(ev: any): string?
	local list = availableDishes(ev)
	if #list == 0 then
		return nil
	end
	local weights = {}
	local total = 0
	for index, id in list do
		local weight = if hasStock(ev, id) then 5 elseif isCooking(ev, id) then 2 else 0.6
		weights[index] = weight
		total += weight
	end
	local roll = math.random() * total
	for index, id in list do
		roll -= weights[index]
		if roll <= 0 then
			return id
		end
	end
	return list[#list]
end

---------------------------------------------------------------------
-- Bezahlen
---------------------------------------------------------------------
-- Rechnet eine verkaufte Portion ab (nur Event-Daten, kein Cash). Rückgabe: Taler, Kerne
local function sellPortion(ev: any, recipeId: string): (number, number)
	local dish = EventPass.Dish(recipeId)
	if not dish then
		return 0, 0
	end
	local bonusChance = if ev.plus then PLUS_SEED_CHANCE elseif ev.premium then PREMIUM_SEED_CHANCE else 0
	local seeds = dish.seeds + (if math.random() < bonusChance then 1 else 0)
	ev.earned += seeds
	ev.coins += dish.coins
	ev.served += 1
	return dish.coins, seeds
end

local function tierUpNotice(player: Player, before: number, after: number)
	if after > before then
		Net.Notify(player, ("🎃 Kürbis-Pass: Stufe %d erreicht! Hol dir deine Belohnung im 🎃-Menü ab."):format(after), "levelup")
		Net.Effect(player, "sound", { name = "LevelUp" })
	end
end

-- Eine Portion an einen Gast verkaufen (mit Anzeige)
local function serveOne(player: Player, recipeId: string, position: Vector3?)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local ev = eventData(data)
	local before = EventPass.TierFor(ev.earned)
	local coins, seeds = sellPortion(ev, recipeId)
	GameEvents.Fire(player, "serve", 1, { recipeId = recipeId, event = true })
	if position then
		Net.Effect(player, "eventSeeds", { position = position, coins = coins, amount = seeds })
	end
	tierUpNotice(player, before, EventPass.TierFor(ev.earned))
	dirty[player] = true
end

---------------------------------------------------------------------
-- Raum bauen
---------------------------------------------------------------------
local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for key, value in props do
		(p :: any)[key] = value
	end
	return p
end

local function cellWorld(room: Room, x: number, z: number): Vector3
	return (room.origin * CFrame.new((x - 0.5) * CELL, 0, (z - 0.5) * CELL)).Position
end

local function prepareModel(model: Model, room: Room, slot: string?, kind: string?, locked: boolean)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CollisionGroup = "Furniture"
			if locked then
				descendant.Transparency = math.max(descendant.Transparency, 0.7)
				descendant.CastShadow = false
			end
		elseif locked and (descendant:IsA("Light") or descendant:IsA("ParticleEmitter")) then
			descendant:Destroy()
		end
	end
	model:SetAttribute("ObjectType", "EventObject") -- nicht vom Café-Code erfassen lassen
	model:SetAttribute("EventOwner", room.player.UserId)
	if slot then
		model:SetAttribute("EventSlot", slot)
		model:SetAttribute("EventKind", kind)
		model:SetAttribute("Locked", locked)
		CollectionService:AddTag(model, SELECTABLE_TAG)
	end
	model.Parent = room.model
end

local function placeItem(room: Room, itemId: string, x: number, z: number, rot: number): Model?
	local model = ModelFactory.Create(itemId)
	if not model then
		return nil
	end
	ModelFactory.PlaceAt(model, room.origin, itemId, x, z, rot)
	local item = Furniture.Items[itemId]
	model:SetAttribute("DisplayName", if item then item.name else itemId)
	return model
end

local function updateSlotAttributes(room: Room, ev: any)
	local now = os.time()
	for _, entry in EventPass.Stoves do
		local stove = ev.stoves[entry.slot]
		for _, model in room.slotModels[entry.slot] or {} do
			model:SetAttribute("Recipe", if stove then stove.recipe else nil)
			model:SetAttribute("EndsAt", if stove then stove.endsAt else nil)
			model:SetAttribute("Waiting", stove ~= nil and now >= (tonumber(stove.endsAt) or 0))
			model:SetAttribute("Level", ev.levels[entry.slot] or 1)
		end
	end
	for _, entry in EventPass.Counters do
		local counter = ev.counters[entry.slot]
		for _, model in room.slotModels[entry.slot] or {} do
			model:SetAttribute("Recipe", if counter then counter.recipe else nil)
			model:SetAttribute("Count", if counter then counter.count else 0)
		end
	end
end

-- Baut (oder erneuert) die Modelle eines Platzes
local function buildSlot(room: Room, ev: any, entry: any, kind: string)
	for _, old in room.slotModels[entry.slot] or {} do
		old:Destroy()
	end
	local locked = not ev.slots[entry.slot]
	local models: { Model } = {}
	local main = placeItem(room, entry.item, entry.x, entry.z, 0)
	if main then
		if kind == "table" then
			-- für den Teller auf dem Tisch (NPCController sucht das Modell über "Uid")
			main:SetAttribute("Uid", ("ev%d_%s"):format(room.player.UserId, entry.slot))
		end
		main.Name = entry.slot
		prepareModel(main, room, entry.slot, kind, locked)
		main:SetAttribute("Cost", entry.cost)
		table.insert(models, main)
	end
	if kind == "table" then
		for _, side in { "L", "R" } do
			local chairX = if side == "L" then entry.x - 1 else entry.x + 1
			local chair = placeItem(room, entry.chair, chairX, entry.z, if side == "L" then 3 else 1)
			if chair then
				chair.Name = entry.slot .. "_" .. side
				prepareModel(chair, room, entry.slot, kind, locked)
				chair:SetAttribute("Cost", entry.cost)
				table.insert(models, chair)
				room.chairs[entry.slot .. side] = chair
			end
		end
	end
	room.slotModels[entry.slot] = models
end

local function buildShell(room: Room)
	local origin = room.origin
	local sizeX = ROOM.SizeX * CELL
	local sizeZ = ROOM.SizeZ * CELL
	local folder = room.model
	local purple = Color3.fromRGB(78, 46, 102)
	local trim = Color3.fromRGB(255, 140, 40)

	-- Wiese drumherum
	part({
		Name = "Ground",
		Size = Vector3.new(sizeX + 70, 2, sizeZ + 60),
		CFrame = origin * CFrame.new(sizeX / 2 - 12, -FLOOR_HEIGHT - 1, sizeZ / 2 + 6),
		Color = Color3.fromRGB(64, 74, 48),
		Material = Enum.Material.Grass,
		Parent = folder,
	})
	-- Boden (Holzdielen) mit Schachbrett-Akzent
	part({
		Name = "Floor",
		Size = Vector3.new(sizeX, FLOOR_HEIGHT, sizeZ),
		CFrame = origin * CFrame.new(sizeX / 2, -FLOOR_HEIGHT / 2, sizeZ / 2),
		Color = Color3.fromRGB(122, 78, 48),
		Material = Enum.Material.WoodPlanks,
		Parent = folder,
	})
	-- Teppich-Läufer vor den Theken
	part({
		Name = "Rug",
		Size = Vector3.new(sizeX - 6, 0.05, CELL * 0.9),
		CFrame = origin * CFrame.new(sizeX / 2, 0.03, (8 - 0.5) * CELL),
		Color = Color3.fromRGB(150, 60, 40),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		Parent = folder,
	})

	-- Rückwand (hinten, -Z) und linke Wand (-X) mit Tür
	local function wall(name: string, size: Vector3, cframe: CFrame, color: Color3?)
		part({
			Name = name,
			Size = size,
			CFrame = cframe,
			Color = color or purple,
			Material = Enum.Material.Wood,
			CanQuery = false,
			Parent = folder,
		})
	end
	wall("BackWall", Vector3.new(sizeX + 1, WALL_HEIGHT, 1), origin * CFrame.new(sizeX / 2 - 0.5, WALL_HEIGHT / 2, -0.5))
	wall("BackTrim", Vector3.new(sizeX + 1.2, 0.6, 1.2), origin * CFrame.new(sizeX / 2 - 0.5, WALL_HEIGHT, -0.5), trim)
	local doorStart = (ROOM.DoorZ - 1) * CELL
	local doorEnd = ROOM.DoorZ * CELL
	wall("LeftWallA", Vector3.new(1, WALL_HEIGHT, doorStart), origin * CFrame.new(-0.5, WALL_HEIGHT / 2, doorStart / 2))
	wall("LeftWallB", Vector3.new(1, WALL_HEIGHT, sizeZ - doorEnd), origin * CFrame.new(-0.5, WALL_HEIGHT / 2, (doorEnd + sizeZ) / 2))
	wall("LeftLintel", Vector3.new(1, WALL_HEIGHT - 7.5, CELL), origin * CFrame.new(-0.5, 7.5 + (WALL_HEIGHT - 7.5) / 2, (doorStart + doorEnd) / 2))
	wall("LeftTrim", Vector3.new(1.2, 0.6, sizeZ + 1), origin * CFrame.new(-0.5, WALL_HEIGHT, sizeZ / 2 - 0.5), trim)
	-- niedriger Zaun vorne und rechts (damit die Kamera hineinsieht)
	wall("FrontFence", Vector3.new(sizeX + 1, 1.4, 0.6), origin * CFrame.new(sizeX / 2, 0.7, sizeZ + 0.3), Color3.fromRGB(70, 44, 30))
	wall("RightFence", Vector3.new(0.6, 1.4, sizeZ + 1), origin * CFrame.new(sizeX + 0.3, 0.7, sizeZ / 2), Color3.fromRGB(70, 44, 30))

	-- Schild an der Rückwand
	local signPart = part({
		Name = "Sign",
		Size = Vector3.new(22, 4.2, 0.4),
		CFrame = origin * CFrame.new(sizeX / 2, 7.4, 0.25),
		Color = Color3.fromRGB(50, 30, 60),
		CanQuery = false,
		Parent = folder,
	})
	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Back
	surface.PixelsPerStud = 40
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.Parent = signPart
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.Text = ("%s %s %s"):format(EventPass.Current.icon, string.upper(EventPass.Current.name), EventPass.Current.icon)
	label.TextColor3 = Color3.fromRGB(255, 160, 50)
	label.Parent = surface
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.fromRGB(40, 15, 10)
	stroke.Parent = label

	-- Weg zur Tür
	part({
		Name = "Path",
		Size = Vector3.new(14, 0.2, CELL),
		CFrame = origin * CFrame.new(-7.5, -FLOOR_HEIGHT + 0.1, (doorStart + doorEnd) / 2),
		Color = Color3.fromRGB(120, 110, 100),
		Material = Enum.Material.Cobblestone,
		Parent = folder,
	})
	-- warmes Licht im Raum
	for index = 1, 3 do
		local lamp = part({
			Name = "Lamp" .. index,
			Size = Vector3.new(1, 1, 1),
			Shape = Enum.PartType.Ball,
			CFrame = origin * CFrame.new(sizeX * index / 4, WALL_HEIGHT - 1.5, sizeZ * 0.45),
			Color = Color3.fromRGB(255, 170, 70),
			Material = Enum.Material.Neon,
			CanCollide = false,
			CanQuery = false,
			Parent = folder,
		})
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 160, 70)
		light.Brightness = 1.2
		light.Range = 22
		light.Parent = lamp
	end
	-- Deko im Raum und Kürbisse draußen
	for _, entry in EventPass.Decor do
		local model = placeItem(room, entry.item, entry.x, entry.z, entry.rot)
		if model then
			prepareModel(model, room, nil, nil, false)
		end
	end
	for index, offset in { Vector3.new(-6, 0, -4), Vector3.new(-10, 0, 6), Vector3.new(-14, 0, sizeZ - 2), Vector3.new(sizeX + 6, 0, 8), Vector3.new(sizeX + 8, 0, sizeZ - 6) } do
		local pumpkin = ModelFactory.Create("deco_pumpkin")
		if pumpkin then
			pumpkin.Name = "OutsidePumpkin" .. index
			local base = pumpkin.PrimaryPart
			local lift = if base then base.Size.Y / 2 else 0
			pumpkin:PivotTo(origin * CFrame.new(offset.X, -FLOOR_HEIGHT + lift, offset.Z) * CFrame.Angles(0, index * 1.3, 0))
			prepareModel(pumpkin, room, nil, nil, false)
		end
	end
end

local function buildRoom(player: Player, index: number)
	local data = DataService:GetData(player)
	if not data or rooms[player] then
		return
	end
	local ev = eventData(data)
	local base = ROOM_BASE + Vector3.new((index - 1) * ROOM_SPACING, 0, 0)
	local origin = CFrame.new(base.X, base.Y + FLOOR_HEIGHT, base.Z)
	local model = Instance.new("Model")
	model.Name = "EventRoom_" .. index
	local room: Room = {
		player = player,
		model = model,
		origin = origin,
		center = (origin * CFrame.new(ROOM.SizeX * CELL / 2, 0, ROOM.SizeZ * CELL / 2)).Position,
		slotModels = {},
		chairs = {},
		guests = {},
		seatTaken = {},
		nextId = 0,
		lastSpawn = 0,
		cook = nil,
		waiters = {},
	}
	rooms[player] = room
	buildShell(room)
	for _, entry in EventPass.Stoves do
		buildSlot(room, ev, entry, "stove")
	end
	for _, entry in EventPass.Counters do
		buildSlot(room, ev, entry, "counter")
	end
	for _, entry in EventPass.Tables do
		buildSlot(room, ev, entry, "table")
	end
	updateSlotAttributes(room, ev)
	model.Parent = roomsFolder
	player:SetAttribute("EventRoomCenter", room.center)
end

---------------------------------------------------------------------
-- Gäste
---------------------------------------------------------------------
local function freeSeats(room: Room, ev: any): { { key: string, entry: any, chairX: number } }
	local seats = {}
	for _, entry in EventPass.Tables do
		if ev.slots[entry.slot] then
			for _, side in { "L", "R" } do
				local key = entry.slot .. side
				if not room.seatTaken[key] and room.chairs[key] then
					table.insert(seats, { key = key, entry = entry, chairX = if side == "L" then entry.x - 1 else entry.x + 1 })
				end
			end
		end
	end
	return seats
end

local function doorPoints(room: Room, inward: boolean): { Vector3 }
	local outside = cellWorld(room, -2, ROOM.DoorZ)
	local door = cellWorld(room, 0.6, ROOM.DoorZ)
	local inside = cellWorld(room, 1.4, ROOM.DoorZ)
	return if inward then { outside, door, inside } else { inside, door, outside }
end

-- Sitz-Position auf dem Stuhl (Blick zum Tisch)
local function seatCFrame(chair: Model, tableWorld: Vector3, hipOffset: number): CFrame?
	local base = chair.PrimaryPart
	if not base then
		return nil
	end
	local seat = base:FindFirstChild("SeatPoint") :: Attachment?
	local position: Vector3
	if seat then
		position = seat.WorldPosition
	else
		local floorY = base.Position.Y - base.Size.Y / 2
		position = Vector3.new(base.Position.X, floorY + 1.9, base.Position.Z)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { chair }
		local hit = Workspace:Raycast(Vector3.new(base.Position.X, floorY + 8, base.Position.Z), Vector3.new(0, -8, 0), params)
		if hit and hit.Position.Y > floorY + 1 and hit.Position.Y < floorY + 3.2 then
			position = hit.Position
		end
	end
	local look = Vector3.new(tableWorld.X - position.X, 0, tableWorld.Z - position.Z)
	look = if look.Magnitude > 0.1 then look.Unit else base.CFrame.LookVector
	local root = position + look * 0.35 + Vector3.new(0, hipOffset, 0)
	return CFrame.lookAt(root, root + look)
end

local function despawnGuest(room: Room, guest: Guest)
	room.guests[guest.id] = nil
	if room.seatTaken[guest.seat] == guest.id then
		room.seatTaken[guest.seat] = nil
	end
	NPCService:Despawn(guest.npc)
end

local function leaveGuest(room: Room, guest: Guest, angry: boolean)
	if guest.state == "Leaving" then
		return
	end
	guest.state = "Leaving"
	local model = guest.npc.model
	model:SetAttribute("State", if angry then "Angry" else "Leaving")
	model:SetAttribute("PatienceEnd", nil)
	model:SetAttribute("WishRecipe", nil)
	model:SetAttribute("OrderRecipe", nil)
	if room.seatTaken[guest.seat] == guest.id then
		room.seatTaken[guest.seat] = nil
	end
	task.spawn(function()
		if angry then
			task.wait(1.2)
		end
		if not guest.npc.alive then
			return
		end
		local entry = EventPass.SlotInfo(guest.tableSlot)
		local standZ = if entry and entry.z >= ROOM.DoorZ then ROOM.DoorZ else ROOM.DoorZ - 1
		NPCService:StandAt(guest.npc, cellWorld(room, guest.chairX, standZ))
		local points = { cellWorld(room, guest.chairX, ROOM.DoorZ) }
		for _, point in doorPoints(room, false) do
			table.insert(points, point)
		end
		NPCService:WalkPoints(guest.npc, points, WALK_SPEED)
		if room.guests[guest.id] then
			despawnGuest(room, guest)
		end
	end)
end

local function serveGuest(room: Room, guest: Guest)
	guest.state = "Eating"
	local model = guest.npc.model
	NPCService:SetPose(guest.npc, "Eat")
	model:SetAttribute("PatienceEnd", nil)
	model:SetAttribute("WishRecipe", nil)
	model:SetAttribute("OrderRecipe", guest.recipe)
	model:SetAttribute("State", "Eating")
	task.delay(ROOM.EatTime, function()
		if guest.state ~= "Eating" or not guest.npc.alive then
			return
		end
		serveOne(room.player, guest.recipe, guest.npc.root.Position + Vector3.new(0, 4, 0))
		leaveGuest(room, guest, false)
	end)
end

local function spawnGuest(room: Room, ev: any)
	local seats = freeSeats(room, ev)
	if #seats == 0 then
		return
	end
	local order = chooseOrder(ev)
	if not order then
		return
	end
	local seat = seats[math.random(1, #seats)]
	local kind = EventPass.RoomGuests[math.random(1, #EventPass.RoomGuests)]
	room.nextId += 1
	local id = ("ev%d"):format(room.nextId)
	local appearance = {
		skin = ZombieStats.SkinColors[math.random(1, #ZombieStats.SkinColors)],
		shirt = kind.shirt,
		pants = kind.pants,
		hair = ZombieStats.HairColors[math.random(1, #ZombieStats.HairColors)],
		zombie = false,
		-- eigene Figur: Assets/Characters/Guest_<id>
		profession = if AssetLoader.Find("Characters", "Guest_" .. kind.id) then kind.id else nil,
	}
	local outside = doorPoints(room, true)[1]
	local npc = NPCService:Spawn(room.player, id, "Customer", appearance :: any, CFrame.lookAt(outside + Vector3.new(0, 3, 0), outside + Vector3.new(1, 3, 0)))
	if not npc then
		return
	end
	local guest: Guest = {
		id = id,
		npc = npc,
		seat = seat.key,
		tableSlot = seat.entry.slot,
		chairX = seat.chairX,
		state = "Entering",
		recipe = order,
		patienceEnd = 0,
	}
	room.guests[id] = guest
	room.seatTaken[seat.key] = id
	local model = npc.model
	model:SetAttribute("State", "Entering")
	model:SetAttribute("DisplayName", "🎃 " .. kind.name)
	model:SetAttribute("EventGuest", true)

	task.spawn(function()
		local entry = seat.entry
		local standZ = if entry.z >= ROOM.DoorZ then ROOM.DoorZ else ROOM.DoorZ - 1
		local points = doorPoints(room, true)
		table.insert(points, cellWorld(room, seat.chairX, ROOM.DoorZ))
		if standZ ~= ROOM.DoorZ then
			table.insert(points, cellWorld(room, seat.chairX, standZ))
		end
		local arrived = NPCService:WalkPoints(npc, points, WALK_SPEED)
		if not arrived or guest.state ~= "Entering" then
			return
		end
		local chair = room.chairs[seat.key]
		local torso = model:FindFirstChild("Torso")
		local hipOffset = if torso and torso:IsA("BasePart") then (torso.Position.Y - torso.Size.Y / 2) - npc.root.Position.Y else -model:GetScale()
		local cframe = chair and seatCFrame(chair, cellWorld(room, entry.x, entry.z), math.clamp(-hipOffset, 0.5, 3))
		if not cframe then
			leaveGuest(room, guest, false)
			return
		end
		NPCService:PlaceAt(npc, cframe, true)
		NPCService:SetPose(npc, "Sit")
		model:SetAttribute("TableUid", ("ev%d_%s"):format(room.player.UserId, entry.slot))
		guest.state = "Waiting"
		guest.patienceEnd = os.time() + ROOM.Patience
		local recipe = Recipes.List[order]
		model:SetAttribute("PatienceTotal", ROOM.Patience)
		model:SetAttribute("PatienceEnd", guest.patienceEnd)
		model:SetAttribute("WishRecipe", order)
		model:SetAttribute("OrderIcon", if recipe then recipe.icon else "🎃")
		model:SetAttribute("State", "Waiting")
	end)
end

---------------------------------------------------------------------
-- Zombie-Mitarbeiter: 1 Koch (steht am laufenden Herd), bis zu 2 Kellner (bringen das Essen)
---------------------------------------------------------------------
local STAFF_SPEED = 9
local AISLE_X = 6 -- freie Spalte zwischen den Tischen
local SERVICE_Z = 5 -- freie Zeile zwischen Theken und Tischen

local function ZombieService(): any
	return require(script.Parent.ZombieService)
end

local function spawnStaff(room: Room)
	local data = DataService:GetData(room.player)
	if not data or room.cook or #room.waiters > 0 then
		return
	end
	-- eigene Zombies: Koch zuerst einer mit Rolle "Cook", Kellner mit Rolle "Waiter"
	local cooks, waiters, others = {}, {}, {}
	for zid, zombie in data.zombies do
		local entry = { zid = zid, zombie = zombie }
		if zombie.role == "Cook" then
			table.insert(cooks, entry)
		elseif zombie.role == "Waiter" then
			table.insert(waiters, entry)
		else
			table.insert(others, entry)
		end
	end
	local function take(list: { any }): any
		return table.remove(list, 1)
	end
	local function spawnOne(entry: any, role: string, x: number, z: number): Staff?
		local ok, appearance = pcall(function()
			return ZombieService():GetAppearance(entry.zombie)
		end)
		if not ok or not appearance then
			appearance = { skin = Color3.fromRGB(150, 190, 120), shirt = Color3.fromRGB(120, 90, 70), pants = Color3.fromRGB(60, 60, 70), zombie = true }
		end
		room.nextId += 1
		local position = cellWorld(room, x, z)
		local npc = NPCService:Spawn(room.player, ("evz%d"):format(room.nextId), "Zombie", appearance, CFrame.new(position + Vector3.new(0, 3, 0)))
		if not npc then
			return nil
		end
		npc.model:SetAttribute("DisplayName", entry.zombie.name or "Zombie")
		npc.model:SetAttribute("Energy01", 1)
		npc.model:SetAttribute("Role", role)
		npc.model:SetAttribute("EventStaff", true)
		NPCService:StandAt(npc, position, position + Vector3.new(0, 0, 4))
		return { npc = npc, busy = false, target = nil, idleX = x, idleZ = z }
	end
	local cookEntry = take(cooks) or take(others) or take(waiters)
	if cookEntry then
		room.cook = spawnOne(cookEntry, "Cook", 1, 2)
	end
	for index = 1, 2 do
		local entry = take(waiters) or take(others) or take(cooks)
		if entry then
			local staff = spawnOne(entry, "Waiter", if index == 1 then 5 else 7, SERVICE_Z)
			if staff then
				table.insert(room.waiters, staff)
			end
		end
	end
end

local function despawnStaff(room: Room)
	if room.cook then
		NPCService:Despawn(room.cook.npc)
		room.cook = nil
	end
	for _, staff in room.waiters do
		NPCService:Despawn(staff.npc)
	end
	room.waiters = {}
end

-- Koch geht zum Herd, der als Nächstes fertig wird (sonst an seinen Platz)
local function updateCook(room: Room, ev: any)
	local cook = room.cook
	if not cook or cook.busy then
		return
	end
	local bestSlot, bestEnd = nil, math.huge
	for slot, stove in ev.stoves do
		local endsAt = tonumber(stove.endsAt) or 0
		if endsAt > os.time() and endsAt < bestEnd then
			bestSlot, bestEnd = slot, endsAt
		end
	end
	if bestSlot == cook.target then
		return
	end
	cook.target = bestSlot
	cook.busy = true
	task.spawn(function()
		local entry = bestSlot and EventPass.SlotInfo(bestSlot)
		local x = if entry then entry.x else cook.idleX
		local arrived = NPCService:WalkPoints(cook.npc, { cellWorld(room, x, 2) }, STAFF_SPEED)
		if arrived and cook.npc.alive then
			local here = cellWorld(room, x, 2)
			if entry then
				NPCService:StandAt(cook.npc, here, cellWorld(room, x, 1))
				NPCService:SetPose(cook.npc, "Cook")
			else
				NPCService:StandAt(cook.npc, here, here + Vector3.new(0, 0, 4))
			end
		end
		cook.busy = false
	end)
end

local function freeWaiter(room: Room): Staff?
	for _, staff in room.waiters do
		if not staff.busy and staff.npc.alive then
			return staff
		end
	end
	return nil
end

-- Kellner holt das Gericht von der Theke und bringt es an den Tisch
local function deliver(room: Room, staff: Staff, guest: Guest, counter: any)
	staff.busy = true
	guest.assigned = true
	local model = staff.npc.model
	task.spawn(function()
		local cx = counter.x + 0.5 -- Theke ist 2 Felder breit
		local ok = NPCService:WalkPoints(staff.npc, {
			cellWorld(room, AISLE_X, SERVICE_Z),
			cellWorld(room, cx, SERVICE_Z),
			cellWorld(room, cx, 4),
		}, STAFF_SPEED)
		if ok then
			model:SetAttribute("CarryRecipe", guest.recipe)
			local recipe = Recipes.List[guest.recipe]
			model:SetAttribute("CarryIcon", if recipe then recipe.icon else "🍽️")
			local entry = EventPass.SlotInfo(guest.tableSlot)
			local standZ = if entry and entry.z >= ROOM.DoorZ then ROOM.DoorZ else ROOM.DoorZ - 1
			ok = NPCService:WalkPoints(staff.npc, {
				cellWorld(room, cx, SERVICE_Z),
				cellWorld(room, AISLE_X, SERVICE_Z),
				cellWorld(room, AISLE_X, standZ),
				cellWorld(room, guest.chairX, standZ),
			}, STAFF_SPEED)
		end
		model:SetAttribute("CarryRecipe", nil)
		model:SetAttribute("CarryIcon", nil)
		if ok and guest.state == "Waiting" and guest.npc.alive then
			serveGuest(room, guest)
		elseif guest.state ~= "Paid" then
			-- Gast ist weg: Portion zurück auf die Theke
			local data = DataService:GetData(room.player)
			if data then
				storeDish(eventData(data), guest.recipe, 1)
				dirty[room.player] = true
			end
		end
		guest.assigned = false
		if staff.npc.alive then
			NPCService:WalkPoints(staff.npc, { cellWorld(room, AISLE_X, SERVICE_Z), cellWorld(room, staff.idleX, staff.idleZ) }, STAFF_SPEED)
			if staff.npc.alive then
				local here = cellWorld(room, staff.idleX, staff.idleZ)
				NPCService:StandAt(staff.npc, here, here + Vector3.new(0, 0, 4))
			end
		end
		staff.busy = false
	end)
end

-- Alle Gäste weg (Raum verlassen). Wer schon isst, zahlt noch.
local function clearGuests(room: Room)
	local list = {}
	for _, guest in room.guests do
		table.insert(list, guest)
	end
	for _, guest in list do
		if guest.state == "Eating" then
			guest.state = "Paid"
			serveOne(room.player, guest.recipe, nil)
		end
		despawnGuest(room, guest)
	end
	room.seatTaken = {}
	despawnStaff(room)
end

local function destroyRoom(player: Player)
	local room = rooms[player]
	if not room then
		return
	end
	clearGuests(room)
	room.model:Destroy()
	rooms[player] = nil
end

---------------------------------------------------------------------
-- Belohnungen
---------------------------------------------------------------------
local function giveIngredients(player: Player, data: any, amount: number): string
	local list = SimWorldService():NeededIngredients(data)
	if #list == 0 then
		for id in Ingredients.Starter do
			table.insert(list, id)
		end
	end
	local kinds = math.min(4, #list)
	if kinds == 0 then
		return "Keine Zutaten"
	end
	local per = math.max(1, math.floor(amount / kinds + 0.5))
	local names = {}
	for index = 1, kinds do
		local id = list[index]
		data.ingredients[id] = (data.ingredients[id] or 0) + per
		local ingredient = Ingredients.List[id]
		table.insert(names, if ingredient then ingredient.icon else id)
	end
	DataService:Replicate(player, "ingredients")
	return ("+%d Zutaten %s"):format(per * kinds, table.concat(names, ""))
end

local function grantReward(player: Player, data: any, ev: any, reward: any): string
	local kind = reward.kind
	if kind == "cash" then
		-- Stunden normaler Café-Einnahmen auf deinem Level (+ Bonus)
		local cash = EventPass.CashReward(reward.amount or 1, data.level)
		CurrencyService:AddCash(player, cash, "eventPass")
		return ("+%s Cash"):format(NumberFormat.Compact(cash))
	elseif kind == "toxin" then
		CurrencyService:AddToxin(player, reward.amount or 1, "eventPass")
		return ("+%d Toxin"):format(reward.amount or 1)
	elseif kind == "coins" then
		ev.coins += reward.amount or 0
		return ("+%d %s"):format(reward.amount or 0, EventPass.Current.coinIcon)
	elseif kind == "ingredients" then
		return giveIngredients(player, data, reward.amount or 10)
	elseif kind == "item" then
		local item = Furniture.Items[reward.id]
		DataService:Update(player, "plot", function(plot)
			plot.gifts = plot.gifts or {}
			plot.gifts[reward.id] = (plot.gifts[reward.id] or 0) + 1
			return plot
		end)
		return ("%s %s – liegt im Shop unter 🎁 bereit!"):format(if item then item.icon else "🎁", if item then item.name else reward.id)
	elseif kind == "recipe" then
		data.unlockedRecipes[reward.id] = true
		DataService:Replicate(player, "unlockedRecipes")
		local recipe = Recipes.List[reward.id]
		return ("📜 %s jetzt dauerhaft im Café-Kochbuch!"):format(if recipe then recipe.name else reward.id)
	elseif kind == "guest" then
		data.eventGuests = if type(data.eventGuests) == "table" then data.eventGuests else {}
		data.eventGuests[reward.id] = true
		DataService:Replicate(player, "eventGuests")
		local guest = EventPass.CafeGuests[reward.id]
		return ("%s %s besucht ab jetzt dein Café!"):format(if guest then guest.icon else "🧑", if guest then guest.name else reward.id)
	end
	return "Belohnung"
end

-- Nach dem Abholen bald speichern (gebündelt: höchstens alle 7 s, DataStore-Limit pro Schlüssel)
local saveWanted: { [Player]: boolean } = {}
local saveRunning: { [Player]: boolean } = {}
local function saveSoon(player: Player)
	saveWanted[player] = true
	if saveRunning[player] then
		return -- läuft schon, die neue Änderung wird im nächsten Durchgang mitgespeichert
	end
	saveRunning[player] = true
	task.spawn(function()
		task.wait(1)
		while saveWanted[player] and player.Parent do
			saveWanted[player] = nil
			DataService:SaveNow(player)
			task.wait(7)
		end
		saveWanted[player] = nil
		saveRunning[player] = nil
	end)
end

local function claimOne(player: Player, data: any, ev: any, track: string, tier: number): (boolean, string?)
	local entry = EventPass.Tiers[tier]
	if not entry then
		return false, "Unbekannte Stufe"
	end
	if EventPass.TierFor(ev.earned) < tier then
		return false, "Diese Stufe hast du noch nicht erreicht"
	end
	if not EventPass.HasTrack(ev, track) then
		return false, if track == "plus" then "Nur mit Kürbis-Pass Premium+ 💎" else "Nur mit Kürbis-Pass Premium 👑"
	end
	local key = (EventPass.TrackKeys :: any)[track] .. tier
	if ev.claimed[key] then
		return false, "Schon abgeholt"
	end
	ev.claimed[key] = true
	return true, grantReward(player, data, ev, (entry :: any)[track])
end

---------------------------------------------------------------------
-- Anfragen
---------------------------------------------------------------------
local function cook(player: Player, slot: any, recipeId: any): (boolean, string?)
	if type(slot) ~= "string" or type(recipeId) ~= "string" then
		return false, "Ungültige Anfrage"
	end
	if not EventPass.IsActive() then
		return false, "Das Event ist vorbei"
	end
	local data = DataService:GetData(player)
	if not data then
		return false, "Daten nicht geladen"
	end
	local ev = eventData(data)
	local entry, kind = EventPass.SlotInfo(slot)
	if kind ~= "stove" or not entry then
		return false, "Das ist kein Herd"
	end
	if not ev.slots[slot] then
		return false, "Dieser Herd ist noch gesperrt"
	end
	if ev.stoves[slot] then
		return false, "Der Herd kocht schon"
	end
	local dish = EventPass.Dish(recipeId)
	local recipe = Recipes.List[recipeId]
	if not dish or not recipe or dish.stove ~= entry.item then
		return false, "Das kann dieser Herd nicht kochen"
	end
	if not ev.dishes[recipeId] then
		return false, "Dieses Gericht ist noch nicht freigeschaltet"
	end
	-- Event-Zutaten aus dem 🎃 Kürbis-Hof
	local needs = (EventPass.DishIngredients :: any)[recipeId] or {}
	local enough, missing = Ingredients.HasEnough(data.ingredients, needs)
	if not enough then
		return false, ("Es fehlen Event-Zutaten: %s – sammle sie im 🎃 Kürbis-Hof (Zutaten-Welt)"):format(missing or "")
	end
	for id, amount in needs do
		data.ingredients[id] = math.max(0, (data.ingredients[id] or 0) - amount)
	end
	DataService:Replicate(player, "ingredients")
	local cookTime, portions = EventPass.CookParams(dish, recipe.cookTime, ev.levels[slot] or 1)
	ev.stoves[slot] = { recipe = recipeId, endsAt = os.time() + cookTime, portions = portions }
	GameEvents.Fire(player, "cook", 1, { recipeId = recipeId, event = true })
	local room = rooms[player]
	if room then
		updateSlotAttributes(room, ev)
	end
	replicate(player)
	return true, ("%s %s wird gekocht (%s)"):format(recipe.icon, recipe.name, NumberFormat.Duration(cookTime))
end

local function buySlot(player: Player, slot: any): (boolean, string?)
	if type(slot) ~= "string" then
		return false, "Ungültige Anfrage"
	end
	local data = DataService:GetData(player)
	if not data then
		return false, "Daten nicht geladen"
	end
	local ev = eventData(data)
	local entry, kind = EventPass.SlotInfo(slot)
	if not entry or not kind then
		return false, "Unbekannter Platz"
	end
	if ev.slots[slot] then
		return false, "Schon freigeschaltet"
	end
	local list: { any } = if kind == "stove" then EventPass.Stoves elseif kind == "counter" then EventPass.Counters else EventPass.Tables
	for index, other in list do
		if other.slot == slot and index > 1 and not ev.slots[list[index - 1].slot] then
			return false, "Schalte zuerst den Platz davor frei"
		end
	end
	if ev.coins < entry.cost then
		return false, ("Nicht genug Kürbistaler (%d %s nötig)"):format(entry.cost, EventPass.Current.coinIcon)
	end
	ev.coins -= entry.cost
	ev.slots[slot] = true
	local room = rooms[player]
	if room then
		buildSlot(room, ev, entry, kind)
		updateSlotAttributes(room, ev)
	end
	replicate(player)
	Net.Effect(player, "sound", { name = "LevelUp" })
	local item = Furniture.Items[entry.item]
	return true, ("%s %s freigeschaltet!"):format(if item then item.icon else "🎃", if kind == "table" then "Tisch" elseif item then item.name else slot)
end

local function unlockDish(player: Player, dishId: any): (boolean, string?)
	if type(dishId) ~= "string" then
		return false, "Ungültige Anfrage"
	end
	local data = DataService:GetData(player)
	local dish = EventPass.Dish(dishId)
	local recipe = Recipes.List[dishId]
	if not data or not dish or not recipe then
		return false, "Unbekanntes Gericht"
	end
	local ev = eventData(data)
	if ev.dishes[dishId] then
		return false, "Schon freigeschaltet"
	end
	if ev.coins < dish.cost then
		return false, ("Nicht genug Kürbistaler (%d %s nötig)"):format(dish.cost, EventPass.Current.coinIcon)
	end
	ev.coins -= dish.cost
	ev.dishes[dishId] = true
	replicate(player)
	Net.Effect(player, "sound", { name = "LevelUp" })
	return true, ("%s %s freigeschaltet!"):format(recipe.icon, recipe.name)
end

local function upgradeStove(player: Player, slot: any): (boolean, string?)
	if type(slot) ~= "string" then
		return false, "Ungültige Anfrage"
	end
	local data = DataService:GetData(player)
	local entry, kind = EventPass.SlotInfo(slot)
	if not data or kind ~= "stove" or not entry then
		return false, "Das ist kein Herd"
	end
	local ev = eventData(data)
	if not ev.slots[slot] then
		return false, "Dieser Herd ist noch gesperrt"
	end
	local level = ev.levels[slot] or 1
	local cost = EventPass.StoveUpgradeCost(slot, level)
	if not cost then
		return false, "Der Herd ist schon voll verbessert"
	end
	if ev.coins < cost then
		return false, ("Nicht genug Kürbistaler (%d %s nötig)"):format(cost, EventPass.Current.coinIcon)
	end
	ev.coins -= cost
	ev.levels[slot] = level + 1
	local room = rooms[player]
	if room then
		updateSlotAttributes(room, ev)
	end
	replicate(player)
	Net.Effect(player, "sound", { name = "LevelUp" })
	local item = Furniture.Items[entry.item]
	return true, ("⬆️ %s ist jetzt Stufe %d (schneller, mehr Portionen)!"):format(if item then item.name else "Herd", level + 1)
end

local function claim(player: Player, track: any, tier: any): (boolean, string?)
	if (track ~= "free" and track ~= "premium" and track ~= "plus") or type(tier) ~= "number" then
		return false, "Ungültige Anfrage"
	end
	local data = DataService:GetData(player)
	if not data then
		return false, "Daten nicht geladen"
	end
	local ev = eventData(data)
	local ok, text = claimOne(player, data, ev, track, math.floor(tier))
	if ok then
		replicate(player)
		-- sofort speichern, damit eine abgeholte Stufe nie verloren geht (und nicht doppelt abholbar ist)
		saveSoon(player)
		Net.Effect(player, "sound", { name = "Collect" })
	end
	return ok, text
end

local function claimAll(player: Player): (boolean, string?)
	local data = DataService:GetData(player)
	if not data then
		return false, "Daten nicht geladen"
	end
	local ev = eventData(data)
	local reached = EventPass.TierFor(ev.earned)
	local count = 0
	for tier = 1, reached do
		for _, track in EventPass.Tracks do
			local key = (EventPass.TrackKeys :: any)[track] .. tier
			if not ev.claimed[key] and EventPass.HasTrack(ev, track) then
				if claimOne(player, data, ev, track, tier) then
					count += 1
				end
			end
		end
	end
	if count == 0 then
		return false, "Gerade nichts abzuholen"
	end
	replicate(player)
	saveSoon(player)
	Net.Effect(player, "sound", { name = "LevelUp" })
	return true, ("🎃 %d Belohnung%s abgeholt!"):format(count, if count == 1 then "" else "en")
end

local function travel(player: Player, enter: any): (boolean, string?)
	if type(enter) ~= "boolean" then
		return false, "Ungültige Anfrage"
	end
	if enter then
		if not EventPass.IsActive() then
			return false, "Gerade läuft kein Event"
		end
		if player:GetAttribute("InSim") == true then
			return false, "Geh erst zurück ins Café"
		end
		if not rooms[player] then
			local plot = PlotService:GetPlot(player)
			local index = plot and plot:GetAttribute("PlotIndex")
			if type(index) ~= "number" then
				return false, "Dein Café wird noch geladen"
			end
			buildRoom(player, index)
		end
		local room = rooms[player]
		if not room then
			return false, "Der Event-Raum konnte nicht gebaut werden"
		end
		inEvent[player] = true
		room.lastSpawn = os.time() - ROOM.SpawnInterval + 2 -- erster Gast kommt gleich
		spawnStaff(room)
		player:SetAttribute("InEvent", true)
		return true, nil
	end
	inEvent[player] = nil
	player:SetAttribute("InEvent", false)
	local room = rooms[player]
	if room then
		clearGuests(room)
	end
	return true, nil
end

---------------------------------------------------------------------
-- Takt & Offline
---------------------------------------------------------------------
local function tickPlayer(player: Player, now: number, dt: number)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local ev = eventData(data)
	local room = rooms[player]
	if finishStoves(ev, now) then
		dirty[player] = true
	end
	if inEvent[player] and room then
		updateCook(room, ev)
		for _, guest in room.guests do
			if guest.state == "Waiting" and not guest.assigned then
				local waiter = if #room.waiters > 0 then freeWaiter(room) else nil
				if (#room.waiters == 0 or waiter) and hasStock(ev, guest.recipe) then
					local counter = takeDish(ev, guest.recipe)
					if counter then
						dirty[player] = true
						if waiter then
							deliver(room, waiter, guest, counter)
						else
							serveGuest(room, guest) -- keine Zombies: Gäste bedienen sich selbst
						end
					end
				elseif now >= guest.patienceEnd then
					leaveGuest(room, guest, true)
				end
			end
		end
		if now - room.lastSpawn >= ROOM.SpawnInterval then
			room.lastSpawn = now
			spawnGuest(room, ev)
		end
	else
		-- nicht im Raum: langsam weiterverkaufen, was auf den Theken liegt
		local interval = ROOM.AwaySellInterval / math.max(1, unlockedTables(ev))
		local timer = (awayTimers[player] or 0) + dt
		while timer >= interval do
			timer -= interval
			local stock = stockList(ev)
			if #stock == 0 then
				timer = 0
				break
			end
			local recipeId = stock[math.random(1, #stock)]
			if takeDish(ev, recipeId) then
				serveOne(player, recipeId, nil)
			end
		end
		awayTimers[player] = timer
	end
	ev.lastTick = now
	if dirty[player] then
		if room then
			updateSlotAttributes(room, ev)
		end
		replicate(player)
	elseif room then
		-- "Waiting" (fertig, Theke voll) kann sich ohne Datenänderung ergeben
		updateSlotAttributes(room, ev)
	end
end

-- Erstes Mal im Event: Start-Paket Event-Zutaten
local function giveStarter(player: Player, data: any, ev: any)
	if ev.starter then
		return
	end
	ev.starter = true
	for id, amount in EventPass.StarterIngredients do
		data.ingredients[id] = (data.ingredients[id] or 0) + amount
	end
	DataService:Replicate(player, "ingredients")
	Net.Notify(player, ("%s Das %s läuft! Du bekommst ein Start-Paket Event-Zutaten. Mehr gibt es im 🎃 Kürbis-Hof der Zutaten-Welt."):format(EventPass.Current.icon, EventPass.Current.name), "success")
end

-- Nach dem Event: übrige Event-Zutaten in Toxin tauschen
local function convertLeftovers(player: Player)
	local data = DataService:GetData(player)
	if not data or EventPass.IsActive() then
		return
	end
	local total = 0
	for id, ingredient in Ingredients.List do
		if ingredient.event == EventPass.Current.id and (data.ingredients[id] or 0) > 0 then
			total += data.ingredients[id]
			data.ingredients[id] = 0
		end
	end
	if total <= 0 then
		return
	end
	DataService:Replicate(player, "ingredients")
	local toxin = math.max(1, total // EventPass.LeftoverPerToxin)
	CurrencyService:AddToxin(player, toxin, "eventLeftovers")
	Net.Notify(player, ("%s Das %s ist vorbei: %d übrige Event-Zutaten wurden in %d 🧪 Toxin getauscht."):format(EventPass.Current.icon, EventPass.Current.name, total, toxin), "info")
end

-- Nach dem Einloggen: was ist in der Zwischenzeit passiert?
local function catchUp(player: Player)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local ev = eventData(data)
	if EventPass.IsActive() then
		giveStarter(player, data, ev)
	end
	local now = os.time()
	local last = tonumber(ev.lastTick) or 0
	ev.lastTick = now
	if last <= 0 or not EventPass.IsActive() then
		return
	end
	local elapsed = math.min(now - last, ROOM.OfflineMaxSeconds)
	if elapsed < 30 then
		return
	end
	finishStoves(ev, now)
	local interval = ROOM.AwaySellInterval / math.max(1, unlockedTables(ev))
	local count = math.floor(elapsed / interval)
	local before = EventPass.TierFor(ev.earned)
	local sold, coins, seeds = 0, 0, 0
	for _ = 1, count do
		local stock = stockList(ev)
		if #stock == 0 then
			finishStoves(ev, now)
			stock = stockList(ev)
			if #stock == 0 then
				break
			end
		end
		local recipeId = stock[math.random(1, #stock)]
		if takeDish(ev, recipeId) then
			local c, k = sellPortion(ev, recipeId)
			sold += 1
			coins += c
			seeds += k
		end
	end
	finishStoves(ev, now)
	if sold > 0 then
		GameEvents.Fire(player, "serve", sold, { event = true })
		Net.Notify(player, ("🎃 Kürbis-Fest, während du weg warst: %d Portionen verkauft · +%d %s · +%d %s"):format(
			sold, coins, EventPass.Current.coinIcon, seeds, EventPass.Current.seedIcon), "success")
		tierUpNotice(player, before, EventPass.TierFor(ev.earned))
	end
	replicate(player)
end

---------------------------------------------------------------------
-- Portal am eigenen Café (Antippen -> in den Event-Raum, EventController)
---------------------------------------------------------------------
local function buildPortal(player: Player, plot: Model)
	local old = plot:FindFirstChild("EventPortal")
	if old then
		old:Destroy()
	end
	local focus = plot:GetAttribute("CameraFocus")
	if typeof(focus) ~= "Vector3" then
		return
	end
	local groundHalf = GameConfig.Plot.GroundCells * CELL / 2
	local maxHalfX = GameConfig.Plot.MaxCafeSize.X * CELL / 2
	local groundY = GameConfig.Plot.GroundY
	-- unten rechts beim Café-Schild, auf einer eigenen Wiese vor dem Gehweg
	-- (außerhalb des Grundstücks: dort kommt nie eine Café-Erweiterung hin). Vorderseite zur Kamera.
	local lawnCenter = Vector3.new(focus.X + maxHalfX + 6, groundY, focus.Z + groundHalf + 9)
	local base = lawnCenter + Vector3.new(0, 0, -1)
	local facing = CFrame.lookAt(base, base + Vector3.new(1, 0, 1))
	local model = Instance.new("Model")
	model.Name = "EventPortal"
	part({
		Name = "Lawn",
		Size = Vector3.new(22, 2, 18),
		CFrame = CFrame.new(lawnCenter.X, groundY - 1, lawnCenter.Z),
		Color = Color3.fromRGB(118, 188, 88), -- wie die Wiese des Grundstücks
		Material = Enum.Material.Grass,
		Parent = model,
	})
	local pad = part({
		Name = "Base",
		Size = Vector3.new(12, 0.6, 6),
		CFrame = facing * CFrame.new(0, 0.3, 0),
		Color = purple,
		Material = Enum.Material.Slate,
		Parent = model,
	})
	model.PrimaryPart = pad
	for _, side in { -1, 1 } do
		part({
			Name = "Pillar",
			Size = Vector3.new(1.6, 11, 1.6),
			CFrame = facing * CFrame.new(side * 4.6, 6, 0),
			Color = purple,
			Material = Enum.Material.Wood,
			Parent = model,
		})
		local pumpkin = part({
			Name = "Pumpkin",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(2.4, 2, 2.4),
			CFrame = facing * CFrame.new(side * 4.6, 12.3, 0),
			Color = orange,
			Parent = model,
		})
		local glow = Instance.new("PointLight")
		glow.Color = orange
		glow.Brightness = 1.5
		glow.Range = 14
		glow.Parent = pumpkin
	end
	part({
		Name = "Top",
		Size = Vector3.new(11, 1.4, 1.8),
		CFrame = facing * CFrame.new(0, 11.4, 0),
		Color = purple,
		Material = Enum.Material.Wood,
		Parent = model,
	})
	local swirl = part({
		Name = "Swirl",
		Size = Vector3.new(7.6, 10, 0.4),
		CFrame = facing * CFrame.new(0, 5.6, 0),
		Color = orange,
		Material = Enum.Material.Neon,
		Transparency = 0.35,
		CanCollide = false,
		Parent = model,
	})
	local light = Instance.new("PointLight")
	light.Color = orange
	light.Brightness = 2
	light.Range = 18
	light.Parent = swirl
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromScale(12, 3)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 15.5, 0)
	billboard.LightInfluence = 0
	billboard.MaxDistance = 500
	billboard.Adornee = pad
	billboard.Parent = model
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.Text = ("%s %s\nAntippen!"):format(EventPass.Current.icon, EventPass.Current.name)
	label.TextColor3 = Color3.fromRGB(255, 190, 90)
	label.Parent = billboard
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.fromRGB(50, 20, 10)
	stroke.Parent = label
	model:SetAttribute("EventPortal", true)
	model:SetAttribute("EventOwner", player.UserId)
	model:SetAttribute("DisplayName", ("%s %s"):format(EventPass.Current.icon, EventPass.Current.name))
	CollectionService:AddTag(model, SELECTABLE_TAG)
	model.Parent = plot
end

---------------------------------------------------------------------
-- Öffentliche API
---------------------------------------------------------------------
-- Premium (plus = false) bzw. Premium+ (plus = true, enthält Premium) für das laufende Event
-- (Robux-Produkte "eventPremium" / "eventPremiumPlus")
function EventService:GrantPremium(player: Player, plus: boolean?): boolean
	local data = DataService:GetData(player)
	if not data then
		return false
	end
	local ev = eventData(data)
	ev.premium = true
	if plus then
		ev.plus = true
	end
	replicate(player)
	Net.Notify(player, if plus
		then "💎 Kürbis-Pass Premium+ freigeschaltet – alle drei Reihen gehören dir!"
		else "👑 Kürbis-Pass Premium freigeschaltet – hol dir alle Premium-Belohnungen ab!", "success")
	Net.Effect(player, "sound", { name = "LevelUp" })
	return true
end

-- Für Test-Befehle: Kerne (Pass) und Taler gutschreiben
function EventService:AddSeeds(player: Player, amount: number)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local ev = eventData(data)
	local before = EventPass.TierFor(ev.earned)
	ev.earned += amount
	ev.coins += amount * 10
	tierUpNotice(player, before, EventPass.TierFor(ev.earned))
	replicate(player)
end

-- Für Test-Befehle: alle Event-Herde sofort fertig
function EventService:FinishAll(player: Player)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local ev = eventData(data)
	for _, stove in ev.stoves do
		stove.endsAt = os.time()
	end
	dirty[player] = true
end

function EventService:IsInEvent(player: Player): boolean
	return inEvent[player] == true
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function EventService:Init()
	roomsFolder = Instance.new("Folder")
	roomsFolder.Name = "EventRooms"
	roomsFolder.Parent = Workspace

	Net.OnServerInvoke("EventTravel", travel, { rate = 1, burst = 3 })
	Net.OnServerInvoke("EventCook", cook, { rate = 4, burst = 8 })
	Net.OnServerInvoke("EventBuySlot", buySlot, { rate = 2, burst = 4 })
	Net.OnServerInvoke("EventClaim", claim, { rate = 6, burst = 12 })
	Net.OnServerInvoke("EventClaimAll", claimAll, { rate = 1, burst = 2 })
	Net.OnServerInvoke("EventUnlockDish", unlockDish, { rate = 2, burst = 4 })
	Net.OnServerInvoke("EventUpgradeStove", upgradeStove, { rate = 2, burst = 4 })

	PlotService.PlotAssigned:Connect(function(player: Player, plot: Model)
		if not EventPass.IsActive() then
			task.spawn(function()
				if DataService:WaitForData(player, 30) then
					convertLeftovers(player)
				end
			end)
			return
		end
		task.spawn(function()
			if not DataService:WaitForData(player, 30) then
				return
			end
			catchUp(player)
			buildPortal(player, plot)
			local index = plot:GetAttribute("PlotIndex")
			if type(index) == "number" and player.Parent then
				buildRoom(player, index)
			end
		end)
	end)
	PlotService.PlotReleased:Connect(function(player: Player, plot: Model?)
		destroyRoom(player)
		local portal = plot and plot:FindFirstChild("EventPortal")
		if portal then
			portal:Destroy()
		end
	end)
	DataService:OnBeforeSave(function(_player: Player, data: any)
		if type(data.event) == "table" and data.event.id == EventPass.Current.id then
			data.event.lastTick = os.time()
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		destroyRoom(player)
		inEvent[player] = nil
		awayTimers[player] = nil
		dirty[player] = nil
	end)
end

function EventService:Start()
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(1)
			local clock = os.clock()
			local dt = clock - last
			last = clock
			if EventPass.IsActive() then
				local now = os.time()
				for _, player in Players:GetPlayers() do
					local ok, err = pcall(tickPlayer, player, now, dt)
					if not ok then
						warn("[EventService] " .. tostring(err))
					end
				end
			end
		end
	end)
end

return EventService
]=])

install("ServerScriptService", {"Services"}, "GameEvents", "ModuleScript", [=[
--!strict
--[[
	GameEvents  (ModuleScript)
	Pfad: ServerScriptService/Services/GameEvents

	Kleiner Ereignis-Verteiler für Aufträge, Erfolge und Sammelbuch.
	Andere Services melden hier, was passiert ist – sie müssen QuestService nicht kennen.

	GameEvents.Fire(player, event, amount?, info?)
	  event: "cook" (info.recipeId) | "serve" | "wish" | "vip" | "infect" (info.profession)
	         | "raidWin" | "buyItem" (info.itemId) | "upgradeRecipe" | "earn" (amount = Cash)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Shared.Util.Signal)

local GameEvents = {}

-- (player, event, amount, info)
GameEvents.Fired = Signal.new()

function GameEvents.Fire(player: Player, event: string, amount: number?, info: { [string]: any }?)
	GameEvents.Fired:Fire(player, event, amount or 1, info or {})
end

return GameEvents
]=])

install("ServerScriptService", {"Services"}, "MonetizationService", "ModuleScript", [=[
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
]=])

if type(recording) == "string" then
	pcall(function()
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end)
end
print(("[Installer] Teil 6/17 fertig: %d Skripte installiert, %d Fehler"):format(installed, failed))
