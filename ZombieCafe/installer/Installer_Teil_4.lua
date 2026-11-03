--[[
	Zombie-Café – Installer Teil 4 von 17
	Erzeugt von tools/build_installer.py – nicht von Hand bearbeiten.

	So geht's:
	  1. Roblox Studio: Reiter "Ansicht" (View) -> "Befehlsleiste" (Command Bar) einblenden
	  2. Den GESAMTEN Inhalt dieser Datei in die Befehlsleiste einfügen und Enter drücken
	  3. Im Output erscheint "[Installer] Teil 4/17 fertig"
	  4. Mit dem nächsten Teil weitermachen (Reihenfolge ist egal, aber alle Teile ausführen)

	Bestehende Skripte gleichen Namens werden ÜBERSCHRIEBEN.
	Enthaltene Skripte: Net, AssetLoader, CookingUtil, CounterUtil, GridPath, GridUtil, NumberFormat, PlacementUtil, RateLimiter, Signal, TableUtil, Types, DataTemplate, Migrations, Main, BuildService
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")
local _, recording = pcall(function()
	return ChangeHistoryService:TryBeginRecording("ZombieCafe Installer Teil 4")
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

install("ReplicatedStorage", {"Shared"}, "Net", "ModuleScript", [=[
--!strict
--[[
	Net  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Net

	Zentrale Verwaltung aller RemoteEvents/RemoteFunctions.
	- Der Server erzeugt beim Start den Ordner ReplicatedStorage/Remotes (Net.SetupServer).
	- Neue Remotes in späteren Phasen: nur den Namen unten in Definitions eintragen.
	- Server-Handler laufen immer über Rate-Limit + pcall (Net.OnServerEvent / Net.OnServerInvoke).
	  Die Argument-Validierung (Typen, Besitz, Kosten) macht der jeweilige Service.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(script.Parent.Configs.GameConfig)
local RateLimiter = require(script.Parent.Util.RateLimiter)

local FOLDER_NAME = "Remotes"

local Net = {}

Net.Definitions = {
	Events = {
		"DataChanged", -- Server -> Client: (key: string, value: any)
		"Notify", -- Server -> Client: (message: string, kind: string)
		"Effect", -- Server -> Client: (kind: string, data: table) – Popups, Partikel, Sounds
		"Announce", -- Server -> alle Clients: (message: string, kind: string) – seltene Pets, Boss, Boosts
		"TradeUpdate", -- Server -> Client: (state: table?) – Tausch-Anfrage bzw. aktueller Tausch (nil = beendet)
		"CrewInvitation", -- Server -> Client: ({ crewId, name, icon, from }) – Einladung in eine Crew
	},
	Functions = {
		"GetPlayerData", -- Client -> Server: () -> PlayerData
		-- Phase 2: Bauen & Shop. Alle geben (ok: boolean, text: string?) zurück.
		"PlaceObject", -- (itemId, x, z, rot) -> ok, uid/Fehler
		"MoveObject", -- (uid, x, z, rot)
		"SellObject", -- (uid)
		"BuyStyle", -- (kind: "floor"|"wall", styleId)
		"BuyExpansion", -- ()
		"BuyUpgrade", -- (upgradeId) – Café-Verbesserung kaufen (Configs/Upgrades)
		-- Phase 3: Kochen
		"StartCooking", -- (stoveUid, recipeId)
		"PauseCooking", -- (stoveUid)
		"ResumeCooking", -- (stoveUid)
		"CancelCooking", -- (stoveUid)
		"CollectDish", -- (stoveUid) – fertig: auf Theke, verbrannt: entsorgen
		"UpgradeStove", -- (stoveUid)
		"DiscardCounter", -- (counterUid)
		"FridgeToCounter", -- (recipeId)
		"FridgeLearn", -- (recipeId)
		"UnlockRecipe", -- (recipeId) – Shop-Rezepte kaufen
		"UpgradeRecipe", -- (recipeId) – Rezept-Stufe +1 (mehr Portionen)
		-- Phase 5: Zombies
		"InfectCustomer", -- (customerId)
		"SetZombieRole", -- (zombieId, role)
		"RefillZombie", -- (zombieId)
		"RenameZombie", -- (zombieId, name)
		"SetZombieHat", -- (zombieId, hatId)
		"DismissZombie", -- (zombieId)
		"UseGrave", -- (graveUid, zombieId?)
		-- Phase 6: Fortschritt
		"CollectGenerator", -- (generatorUid)
		"ClaimDaily", -- ()
		"AdvanceTutorial", -- (step)
		-- Phase 7: Raids
		"StartRaid", -- (raidId, { zombieId }) -> ok, text, result
		-- Langzeit-Motivation
		"ClaimQuest", -- ("daily"|"weekly", index)
		"ClaimAchievement", -- (achievementId)
		"LikeCafe", -- (targetUserId)
		"GetLeaderboard", -- () -> { server, global, globalError }
		"JoinFriend", -- (friendUserId, jobId) – auf den Server eines Freundes wechseln
		"Rebirth", -- ()
		"SetSetting", -- ("music"|"sfx", boolean)
		-- Sammelwelt
		"TravelToSim", -- ()
		"TravelToCafe", -- ()
		"UnlockArea", -- (areaId)
		"HatchEgg", -- (eggId) -> ok, text, { petId }
		"SetPetEquipped", -- (petUid, boolean)
		"EquipBestPets", -- ()
		"ReleasePet", -- (petUid)
		"SetPetTarget", -- (nodeName)
		"FusePets", -- () – alle möglichen 3er-Gruppen zu goldenen Pets
		"TeleportToArea", -- (areaId | "hub" | "boss")
		-- Zusammenspielen
		"BuyServerBoost", -- (boostId) – Boost für den ganzen Server mit Toxin
		"SendGift", -- (targetUserId, ingredientId)
		"TradeRequest", -- (targetUserId)
		"TradeRespond", -- (fromUserId, accept: boolean)
		"TradeSetOffer", -- ({ petUid })
		"TradeSetReady", -- (ready: boolean)
		"TradeCancel", -- ()
		"HelpCustomer", -- (ownerUserId, customerId) – beim Besuchen einem wartenden Gast helfen
		-- Crews
		"CrewCreate", -- (name, icon)
		"CrewInvite", -- (targetUserId)
		"CrewRespond", -- (crewId, accept: boolean)
		"CrewLeave", -- ()
		"CrewKick", -- (userId)
		"CrewClaim", -- () – erreichte Wochenziele einsammeln
		"GetCrew", -- () -> { crew?, invitable, board, createToxin }
		-- Event-Raum mit Pass (Configs/EventPass)
		"EventTravel", -- (enter: boolean) – in den Event-Raum / zurück ins Café
		"EventCook", -- (slot, recipeId)
		"EventBuySlot", -- (slot) – Herd/Theke/Tisch mit Kürbistalern freischalten
		"EventClaim", -- ("free"|"premium"|"plus", tier)
		"EventClaimAll", -- ()
		"EventUnlockDish", -- (dishId) – Event-Gericht mit Kürbistalern freischalten
		"EventUpgradeStove", -- (slot) – Event-Herd mit Kürbistalern verbessern
	},
}

export type HandlerOptions = {
	rate: number?,
	burst: number?,
}

local limiters: { RateLimiter.RateLimiter } = {}

-- Nur Server: legt alle Remotes an
function Net.SetupServer()
	assert(RunService:IsServer(), "Net.SetupServer darf nur auf dem Server laufen")

	local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
	end
	assert(folder)

	for _, name in Net.Definitions.Events do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
	end
	for _, name in Net.Definitions.Functions do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("RemoteFunction")
			remote.Name = name
			remote.Parent = folder
		end
	end
	folder.Parent = ReplicatedStorage

	-- Rate-Limit-Daten verlassender Spieler aufräumen
	Players.PlayerRemoving:Connect(function(player)
		for _, limiter in limiters do
			limiter:Remove(player.UserId)
		end
	end)
end

local function getRemote(name: string): Instance?
	if RunService:IsServer() then
		local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		return folder and folder:FindFirstChild(name)
	end
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	return folder:WaitForChild(name, 30)
end

function Net.Event(name: string): RemoteEvent
	local remote = getRemote(name)
	assert(remote and remote:IsA("RemoteEvent"), "Unbekanntes RemoteEvent: " .. name)
	return remote
end

function Net.Function(name: string): RemoteFunction
	local remote = getRemote(name)
	assert(remote and remote:IsA("RemoteFunction"), "Unbekannte RemoteFunction: " .. name)
	return remote
end

local function newLimiter(options: HandlerOptions?): RateLimiter.RateLimiter
	local opts = options or {}
	local limiter = RateLimiter.new(opts.rate or GameConfig.Net.DefaultRate, opts.burst or GameConfig.Net.DefaultBurst)
	table.insert(limiters, limiter)
	return limiter
end

-- Server: abgesicherter Handler für ein RemoteEvent
function Net.OnServerEvent(name: string, handler: (Player, ...any) -> (), options: HandlerOptions?)
	local limiter = newLimiter(options)
	Net.Event(name).OnServerEvent:Connect(function(player: Player, ...: any)
		if not limiter:Check(player.UserId) then
			return
		end
		local ok, err = pcall(handler, player, ...)
		if not ok then
			warn(("[Net] Fehler in %s (%s): %s"):format(name, player.Name, tostring(err)))
		end
	end)
end

-- Server: abgesicherter Handler für eine RemoteFunction
function Net.OnServerInvoke(name: string, handler: (Player, ...any) -> ...any, options: HandlerOptions?)
	local limiter = newLimiter(options)
	Net.Function(name).OnServerInvoke = function(player: Player, ...: any)
		if not limiter:Check(player.UserId) then
			return nil
		end
		local results = table.pack(pcall(handler, player, ...))
		if not results[1] then
			warn(("[Net] Fehler in %s (%s): %s"):format(name, player.Name, tostring(results[2])))
			return nil
		end
		return table.unpack(results, 2, results.n)
	end
end

-- Server: Hinweis-Popup (Toast) beim Spieler anzeigen
-- kind: "info" | "success" | "warning" | "error" | "levelup"
function Net.Notify(player: Player, message: string, kind: string?)
	Net.Event("Notify"):FireClient(player, message, kind or "info")
end

-- Server: Effekt beim Spieler auslösen
-- kind: "cash" | "xp" | "toxin" | "sparkle" | "smoke" | "infect" | "hit" | "sound"
function Net.Effect(player: Player, kind: string, data: { [string]: any })
	Net.Event("Effect"):FireClient(player, kind, data)
end

return Net
]=])

install("ReplicatedStorage", {"Shared", "Util"}, "AssetLoader", "ModuleScript", [=[
--!strict
--[[
	AssetLoader  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Util/AssetLoader

	Holt Modelle aus ReplicatedStorage/Assets/<Kategorie>/<Name>.
	Gibt es dort kein Modell, wird der Platzhalter-Builder benutzt.
	-> Du kannst jedes Platzhalter-Modell später austauschen, indem du ein gleichnamiges
	   Model in den passenden Assets-Unterordner legst. Code muss nicht geändert werden.

	Sicherheit: Skripte in geklonten Assets werden entfernt (Schutz vor versteckten Skripten).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AssetLoader = {}

AssetLoader.Categories = { "Plot", "Furniture", "Stoves", "Characters", "Effects", "Decor", "Dishes", "Pets", "Breakables", "UIIcons", "Eggs" }

function AssetLoader.Find(category: string, name: string): Instance?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild(category)
	return folder and folder:FindFirstChild(name) or nil
end

local function stripScripts(root: Instance)
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BaseScript") or descendant:IsA("ModuleScript") then
			warn(("[AssetLoader] Skript '%s' aus Asset '%s' entfernt"):format(descendant:GetFullName(), root.Name))
			descendant:Destroy()
		end
	end
end

-- Klont das Asset oder baut den Platzhalter
function AssetLoader.CloneOr(category: string, name: string, builder: () -> Model): Model
	local template = AssetLoader.Find(category, name)
	if template and template:IsA("Model") then
		local clone = template:Clone()
		stripScripts(clone)
		-- Fehlt der PrimaryPart, richtet ModelFactory das Modell automatisch ein
		return clone
	end
	return builder()
end

return AssetLoader
]=])

install("ReplicatedStorage", {"Shared", "Util"}, "CookingUtil", "ModuleScript", [=[
--!strict
--[[
	CookingUtil  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Util/CookingUtil

	Berechnet den Zustand eines Herds aus Zeitstempeln (gleich auf Server und Client).
	Herd-Daten (data.stoves[uid]):
	  { recipeId?, recipeLevel?, startedAt?, pausedAt?, pausedTotal, upgrade }
	  recipeLevel = Rezept-Stufe beim Kochstart (spätere Upgrades ändern laufende Gerichte nicht)
	  speedMul/freshMul = Café-Verbesserungen beim Kochstart
	Zeiten in Sekunden (os.time() auf dem Server, workspace:GetServerTimeNow() auf dem Client).

	Zustände: "Idle" | "Cooking" | "Paused" | "Ready" | "Burnt"
]]

local Recipes = require(script.Parent.Parent.Configs.Recipes)
local Stoves = require(script.Parent.Parent.Configs.Stoves)
local Furniture = require(script.Parent.Parent.Configs.Furniture)

export type Params = { cookTime: number, portions: number, freshTime: number }

export type Status = {
	state: string,
	recipe: any,
	params: Params?,
	progress: number, -- 0..1 Kochfortschritt
	remaining: number, -- Sekunden bis fertig
	freshRemaining: number, -- Sekunden bis verbrannt (nur Ready)
}

local CookingUtil = {}

-- Kochzeit, Portionen und Frische-Dauer für Herd + Rezept + Herd-Upgrade + Rezept-Stufe
-- speedMul/freshMul = Café-Verbesserungen (Upgrades), beim Kochstart am Herd gespeichert
-- portionMul = Koch-Fähigkeit des Zombies (Lv 5/10), beim Kochstart am Herd gespeichert
function CookingUtil.GetParams(
	stoveItemId: string,
	recipeId: string,
	upgrade: number?,
	recipeLevel: number?,
	speedMul: number?,
	freshMul: number?,
	portionMul: number?
): Params?
	local item = Furniture.Items[stoveItemId]
	local recipe = Recipes.List[recipeId]
	if not item or not recipe then
		return nil
	end
	local stoveType = Stoves.Types[item.stoveType or "Basic"] or Stoves.Types.Basic
	local upgradeData = Stoves.Upgrades[upgrade or 0]
	local speed = stoveType.speedMultiplier * (if upgradeData then upgradeData.speedMultiplier else 1) * (speedMul or 1)
	local bonus = if upgradeData then upgradeData.bonusPortions else 0
	local freshUpgrade = if upgradeData then upgradeData.freshMultiplier else 1

	-- Bessere (höherstufige) Herde kochen schneller, mehr und halten länger frisch
	local levelSpeed, levelPortions, levelFresh = Furniture.StoveStats(item.statLevel or item.level)
	speed *= levelSpeed
	-- verbesserte Rezepte (Stufe 2–5) kochen schneller
	speed *= Recipes.GetTimeMultiplier(recipeLevel)
	local cookTime = math.max(1, math.floor(recipe.cookTime * speed + 0.5))
	local baseFresh = math.clamp(recipe.cookTime * Recipes.FreshRatio, Recipes.MinFreshTime, Recipes.MaxFreshTime)
	return {
		cookTime = cookTime,
		portions = math.floor(Recipes.GetPortions(recipe, recipeLevel) * levelPortions * (portionMul or 1) + 0.5) + bonus,
		freshTime = math.floor(baseFresh * stoveType.freshMultiplier * freshUpgrade * levelFresh * (freshMul or 1)),
	}
end

-- Darf dieser Herd das Rezept kochen?
function CookingUtil.CanCook(stoveItemId: string, recipe: any): boolean
	local item = Furniture.Items[stoveItemId]
	return item ~= nil and (item.anyRecipe == true or item.stoveType == recipe.stoveType)
end

function CookingUtil.GetStatus(stove: any, stoveItemId: string, now: number): Status
	local idle: Status = { state = "Idle", recipe = nil, params = nil, progress = 0, remaining = 0, freshRemaining = 0 }
	if type(stove) ~= "table" or not stove.recipeId or not stove.startedAt then
		return idle
	end
	local recipe = Recipes.List[stove.recipeId]
	local params = CookingUtil.GetParams(stoveItemId, stove.recipeId, stove.upgrade, stove.recipeLevel, stove.speedMul, stove.freshMul, stove.portionMul)
	if not recipe or not params then
		return idle
	end

	local reference = stove.pausedAt or now
	local elapsed = reference - stove.startedAt - (stove.pausedTotal or 0)
	if elapsed < params.cookTime then
		return {
			state = if stove.pausedAt then "Paused" else "Cooking",
			recipe = recipe,
			params = params,
			progress = math.clamp(elapsed / params.cookTime, 0, 1),
			remaining = params.cookTime - elapsed,
			freshRemaining = params.freshTime,
		}
	end

	local readyAt = stove.startedAt + (stove.pausedTotal or 0) + params.cookTime
	local freshRemaining = readyAt + params.freshTime - now
	return {
		state = if freshRemaining > 0 then "Ready" else "Burnt",
		recipe = recipe,
		params = params,
		progress = 1,
		remaining = 0,
		freshRemaining = math.max(0, freshRemaining),
	}
end

return CookingUtil
]=])

install("ReplicatedStorage", {"Shared", "Util"}, "CounterUtil", "ModuleScript", [=[
--!strict
--[[
	CounterUtil  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Util/CounterUtil

	Theken haben mehrere Plätze (eine 2 Felder breite Theke = 2 Plätze, links und rechts).
	Auf jedem Platz liegt höchstens EIN Gericht, gleiche Gerichte werden bis zur Kapazität gestapelt.

	data.counters[uid] = { slots = { ["1"] = { recipeId, portions }, ["2"] = ... } }
	Leere Plätze fehlen; eine Theke ohne Gerichte hat keinen Eintrag.
	Kapazität pro Platz = Upgrades.CounterCapacity + counterBonus der Theke.
]]

local Furniture = require(script.Parent.Parent.Configs.Furniture)
local Upgrades = require(script.Parent.Parent.Configs.Upgrades)

export type Slot = { recipeId: string, portions: number }
export type Placement = { uid: string, slot: string, add: number }

local CounterUtil = {}

function CounterUtil.SlotCount(itemId: string): number
	local item = Furniture.Items[itemId]
	if not item then
		return 0
	end
	return item.counterSlots or math.max(item.sizeX, item.sizeZ)
end

function CounterUtil.Capacity(itemId: string, upgrades: { [string]: number }?): number
	local item = Furniture.Items[itemId]
	return Upgrades.CounterCapacity(upgrades) + (if item and item.counterBonus then item.counterBonus else 0)
end

function CounterUtil.GetSlot(counter: any, slot: string): Slot?
	if type(counter) ~= "table" or type(counter.slots) ~= "table" then
		return nil
	end
	local entry = counter.slots[slot]
	if type(entry) == "table" and (entry.portions or 0) > 0 then
		return entry
	end
	return nil
end

-- Alle Theken-Uids, sortiert (gleiche Reihenfolge auf Server und Client)
function CounterUtil.CounterUids(data: any): { string }
	local list = {}
	for uid, object in data.plot.objects do
		local item = Furniture.Items[object.id]
		if item and item.objectType == "Counter" then
			table.insert(list, uid)
		end
	end
	table.sort(list)
	return list
end

-- Wohin passen `portions` Portionen eines Rezepts? Erst auf gleiche Gerichte stapeln,
-- dann leere Plätze. Rückgabe nil, wenn nicht alles Platz hat.
function CounterUtil.PlanPlacement(data: any, recipeId: string, portions: number): { Placement }?
	local remaining = portions
	local plan: { Placement } = {}
	local uids = CounterUtil.CounterUids(data)
	for pass = 1, 2 do
		for _, uid in uids do
			local object = data.plot.objects[uid]
			local capacity = CounterUtil.Capacity(object.id, data.upgrades)
			for index = 1, CounterUtil.SlotCount(object.id) do
				if remaining <= 0 then
					break
				end
				local slot = tostring(index)
				local entry = CounterUtil.GetSlot(data.counters[uid], slot)
				local fits = 0
				if pass == 1 and entry and entry.recipeId == recipeId then
					fits = capacity - entry.portions
				elseif pass == 2 and not entry then
					fits = capacity
				end
				if fits > 0 then
					local add = math.min(fits, remaining)
					table.insert(plan, { uid = uid, slot = slot, add = add })
					remaining -= add
				end
			end
		end
	end
	if remaining > 0 then
		return nil
	end
	return plan
end

function CounterUtil.ApplyPlacement(data: any, recipeId: string, plan: { Placement })
	for _, placement in plan do
		local counter = data.counters[placement.uid]
		if not counter then
			counter = { slots = {} }
			data.counters[placement.uid] = counter
		end
		local entry = counter.slots[placement.slot]
		if entry and entry.portions > 0 then
			entry.portions += placement.add
		else
			counter.slots[placement.slot] = { recipeId = recipeId, portions = placement.add }
		end
	end
end

-- Entfernt leere Plätze und leere Theken-Einträge
function CounterUtil.Cleanup(data: any, uid: string)
	local counter = data.counters[uid]
	if not counter then
		return
	end
	for slot, entry in counter.slots do
		if type(entry) ~= "table" or (entry.portions or 0) <= 0 then
			counter.slots[slot] = nil
		end
	end
	if next(counter.slots) == nil then
		data.counters[uid] = nil
	end
end

-- Portionen eines Gerichts auf allen Theken
function CounterUtil.PortionsOf(counters: any, recipeId: string): number
	local total = 0
	for _, counter in counters or {} do
		if type(counter) == "table" and type(counter.slots) == "table" then
			for _, entry in counter.slots do
				if type(entry) == "table" and entry.recipeId == recipeId then
					total += entry.portions or 0
				end
			end
		end
	end
	return total
end

function CounterUtil.TotalPortions(counters: any): number
	local total = 0
	for _, counter in counters or {} do
		if type(counter) == "table" and type(counter.slots) == "table" then
			for _, entry in counter.slots do
				total += entry.portions or 0
			end
		end
	end
	return total
end

return CounterUtil
]=])

install("ReplicatedStorage", {"Shared", "Util"}, "GridPath", "ModuleScript", [=[
--!strict
--[[
	GridPath  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Util/GridPath

	A*-Wegsuche auf dem Café-Grid (4 Richtungen). Felder mit Objekten sind blockiert.
	Ergebnisse werden pro "Version" der Belegung gecacht – ändert sich das Café,
	wird eine neue Version verwendet und der Cache verworfen.
]]

export type Cell = { x: number, z: number }

local GridPath = {}

local function key(x: number, z: number): number
	return x * 1000 + z
end

local DIRECTIONS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

-- blocked: { [key] = true }, start/goal sind immer erlaubt (auch wenn blockiert)
function GridPath.Find(sizeX: number, sizeZ: number, blocked: { [number]: any }, start: Cell, goal: Cell): { Cell }?
	if start.x == goal.x and start.z == goal.z then
		return { start }
	end
	local startKey = key(start.x, start.z)
	local goalKey = key(goal.x, goal.z)

	local open: { number } = { startKey }
	local inOpen: { [number]: boolean } = { [startKey] = true }
	local cameFrom: { [number]: number } = {}
	local gScore: { [number]: number } = { [startKey] = 0 }
	local fScore: { [number]: number } = { [startKey] = math.abs(start.x - goal.x) + math.abs(start.z - goal.z) }

	while #open > 0 do
		-- Knoten mit kleinstem f (Grids sind klein, lineare Suche genügt)
		local bestIndex = 1
		for i = 2, #open do
			if fScore[open[i]] < fScore[open[bestIndex]] then
				bestIndex = i
			end
		end
		local current = table.remove(open, bestIndex) :: number
		inOpen[current] = nil

		if current == goalKey then
			local path: { Cell } = {}
			local node: number? = current
			while node do
				table.insert(path, 1, { x = node // 1000, z = node % 1000 })
				node = cameFrom[node]
			end
			return path
		end

		local cx, cz = current // 1000, current % 1000
		for _, direction in DIRECTIONS do
			local nx, nz = cx + direction[1], cz + direction[2]
			local neighbor = key(nx, nz)
			if nx >= 1 and nz >= 1 and nx <= sizeX and nz <= sizeZ and (not blocked[neighbor] or neighbor == goalKey) then
				local tentative = gScore[current] + 1
				if tentative < (gScore[neighbor] or math.huge) then
					cameFrom[neighbor] = current
					gScore[neighbor] = tentative
					fScore[neighbor] = tentative + math.abs(nx - goal.x) + math.abs(nz - goal.z)
					if not inOpen[neighbor] then
						inOpen[neighbor] = true
						table.insert(open, neighbor)
					end
				end
			end
		end
	end
	return nil
end

-- Entfernt Zwischenpunkte auf geraden Strecken (weniger Stopps beim Laufen)
function GridPath.Simplify(path: { Cell }): { Cell }
	if #path <= 2 then
		return path
	end
	local result = { path[1] }
	for i = 2, #path - 1 do
		local previous, current, nextCell = path[i - 1], path[i], path[i + 1]
		local dx1, dz1 = current.x - previous.x, current.z - previous.z
		local dx2, dz2 = nextCell.x - current.x, nextCell.z - current.z
		if dx1 ~= dx2 or dz1 ~= dz2 then
			table.insert(result, current)
		end
	end
	table.insert(result, path[#path])
	return result
end

-- Cache-Objekt
function GridPath.NewCache(): any
	return { version = -1, entries = {} }
end

function GridPath.FindCached(cache: any, version: number, sizeX: number, sizeZ: number, blocked: { [number]: any }, start: Cell, goal: Cell): { Cell }?
	if cache.version ~= version then
		cache.version = version
		cache.entries = {}
	end
	local cacheKey = ("%d,%d>%d,%d"):format(start.x, start.z, goal.x, goal.z)
	local cached = cache.entries[cacheKey]
	if cached ~= nil then
		return if cached == false then nil else cached
	end
	local path = GridPath.Find(sizeX, sizeZ, blocked, start, goal)
	local simplified = if path then GridPath.Simplify(path) else nil
	cache.entries[cacheKey] = simplified or false
	return simplified
end

return GridPath
]=])

install("ReplicatedStorage", {"Shared", "Util"}, "GridUtil", "ModuleScript", [=[
--!strict
--[[
	GridUtil  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Util/GridUtil

	Umrechnung zwischen Grid-Feldern und Welt-Koordinaten.

	Konvention:
	  - origin = CFrame der hinteren linken Café-Ecke auf Höhe der Bodenoberfläche
	  - Felder sind 1-basiert: x läuft entlang +X, z entlang +Z
	  - Feld (1,1) liegt direkt an der Ecke, an der später die zwei Wände zusammentreffen
	  - rot = 0..3 (Vielfache von 90°)
]]

local GameConfig = require(script.Parent.Parent.Configs.GameConfig)

local CELL = GameConfig.Grid.CellSize

local GridUtil = {}
GridUtil.CellSize = CELL

-- Mittelpunkt einer (ggf. mehrfeldrigen) Fläche, deren linke hintere Zelle (x, z) ist
function GridUtil.CellCenter(origin: CFrame, x: number, z: number, sizeX: number?, sizeZ: number?): CFrame
	local sx = sizeX or 1
	local sz = sizeZ or 1
	return origin * CFrame.new((x - 1 + sx / 2) * CELL, 0, (z - 1 + sz / 2) * CELL)
end

-- Welche Zelle liegt unter einem Weltpunkt?
function GridUtil.WorldToCell(origin: CFrame, worldPosition: Vector3): (number, number)
	local localPosition = origin:PointToObjectSpace(worldPosition)
	return math.floor(localPosition.X / CELL) + 1, math.floor(localPosition.Z / CELL) + 1
end

-- Liegt die Fläche vollständig im Grid?
function GridUtil.IsInside(x: number, z: number, sizeX: number, sizeZ: number, gridX: number, gridZ: number): boolean
	return x >= 1 and z >= 1 and x + sizeX - 1 <= gridX and z + sizeZ - 1 <= gridZ
end

-- Größe nach Drehung (bei 90°/270° werden X und Z getauscht)
function GridUtil.RotatedSize(sizeX: number, sizeZ: number, rot: number): (number, number)
	if rot % 2 == 1 then
		return sizeZ, sizeX
	end
	return sizeX, sizeZ
end

-- Rotation als CFrame.
-- Modelle sind so gebaut, dass ihre Vorderseite in Richtung LookVector (-Z) zeigt.
-- rot 0 dreht sie um 180°, damit die Vorderseite in den Raum (+Z, zur Kamera) zeigt.
-- rot 1 -> Vorderseite nach -X, rot 2 -> nach -Z, rot 3 -> nach +X
function GridUtil.RotationCFrame(rot: number): CFrame
	return CFrame.Angles(0, math.rad(180 - 90 * (rot % 4)), 0)
end

return GridUtil
]=])

install("ReplicatedStorage", {"Shared", "Util"}, "NumberFormat", "ModuleScript", [=[
--!strict
--[[
	NumberFormat  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Util/NumberFormat

	Deutsche Zahlenformatierung für die UI:
	  1234      -> "1.234"
	  2500000   -> "2,5 Mio."
	  3200000000 -> "3,2 Mrd."
]]

local NumberFormat = {}

-- Ganze Zahl mit Tausenderpunkten
function NumberFormat.WithSeparators(n: number): string
	local digits = tostring(math.floor(math.abs(n)))
	local formatted = digits:reverse():gsub("(%d%d%d)", "%1."):reverse()
	if formatted:sub(1, 1) == "." then
		formatted = formatted:sub(2)
	end
	return (if n < 0 then "-" else "") .. formatted
end

local UNITS = {
	{ value = 1e12, suffix = " Bio." },
	{ value = 1e9, suffix = " Mrd." },
	{ value = 1e6, suffix = " Mio." },
}

-- Kompakt: bis 999.999 voll ausgeschrieben, darüber mit Einheit
function NumberFormat.Compact(n: number): string
	if n ~= n or n == math.huge or n == -math.huge then
		return "∞"
	end
	local absolute = math.abs(n)
	for _, unit in UNITS do
		if absolute >= unit.value then
			local text = string.format("%.2f", n / unit.value)
			text = text:gsub("0+$", ""):gsub("%.$", "")
			text = text:gsub("%.", ",")
			return text .. unit.suffix
		end
	end
	return NumberFormat.WithSeparators(n)
end

-- Sekunden als "1 Std. 05 Min." / "4:30" (für Timer in späteren Phasen)
function NumberFormat.Duration(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	local hours = seconds // 3600
	local minutes = (seconds % 3600) // 60
	local secs = seconds % 60
	if hours > 0 then
		return string.format("%d Std. %02d Min.", hours, minutes)
	end
	return string.format("%d:%02d", minutes, secs)
end

return NumberFormat
]=])

install("ReplicatedStorage", {"Shared", "Util"}, "PlacementUtil", "ModuleScript", [=[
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
]=])

install("ReplicatedStorage", {"Shared", "Util"}, "RateLimiter", "ModuleScript", [=[
--!strict
--[[
	RateLimiter  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Util/RateLimiter

	Token-Bucket pro Schlüssel (z. B. UserId). Schützt Remotes vor Spam.
	rate  = nachgefüllte Tokens pro Sekunde
	burst = maximale Tokens (kurzzeitige Spitzen)
]]

local RateLimiter = {}
RateLimiter.__index = RateLimiter

type Bucket = { tokens: number, last: number }

export type RateLimiter = typeof(setmetatable(
	{} :: {
		rate: number,
		burst: number,
		buckets: { [any]: Bucket },
	},
	RateLimiter
))

function RateLimiter.new(rate: number, burst: number?): RateLimiter
	return setmetatable({
		rate = rate,
		burst = burst or rate,
		buckets = {},
	}, RateLimiter)
end

-- true = Anfrage erlaubt (verbraucht ein Token), false = zu viele Anfragen
function RateLimiter.Check(self: RateLimiter, key: any): boolean
	local now = os.clock()
	local bucket = self.buckets[key]
	if not bucket then
		bucket = { tokens = self.burst, last = now }
		self.buckets[key] = bucket
	end

	bucket.tokens = math.min(self.burst, bucket.tokens + (now - bucket.last) * self.rate)
	bucket.last = now

	if bucket.tokens >= 1 then
		bucket.tokens -= 1
		return true
	end
	return false
end

function RateLimiter.Remove(self: RateLimiter, key: any)
	self.buckets[key] = nil
end

return RateLimiter
]=])

install("ReplicatedStorage", {"Shared", "Util"}, "Signal", "ModuleScript", [=[
--!strict
--[[
	Signal  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Util/Signal

	Leichtgewichtiges Event-Objekt für Kommunikation zwischen Services/Controllern.
	Handler laufen per task.spawn (ein Fehler in einem Handler stoppt die anderen nicht).
]]

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
}

export type Signal = {
	Connect: (self: Signal, handler: (...any) -> ()) -> Connection,
	Once: (self: Signal, handler: (...any) -> ()) -> Connection,
	Wait: (self: Signal) -> ...any,
	Fire: (self: Signal, ...any) -> (),
	DisconnectAll: (self: Signal) -> (),
}

local Connection = {}
Connection.__index = Connection

function Connection.Disconnect(self: any)
	if not self.Connected then
		return
	end
	self.Connected = false
	local handlers = self._signal._handlers
	local index = table.find(handlers, self)
	if index then
		table.remove(handlers, index)
	end
end

local Signal = {}
Signal.__index = Signal

function Signal.new(): Signal
	return (setmetatable({ _handlers = {} }, Signal) :: any) :: Signal
end

function Signal.Connect(self: any, handler: (...any) -> ()): Connection
	local connection = setmetatable({
		Connected = true,
		_signal = self,
		_handler = handler,
	}, Connection)
	table.insert(self._handlers, connection)
	return (connection :: any) :: Connection
end

function Signal.Once(self: any, handler: (...any) -> ()): Connection
	local connection: any
	connection = self:Connect(function(...)
		connection:Disconnect()
		handler(...)
	end)
	return connection
end

function Signal.Fire(self: any, ...: any)
	-- Kopie, damit Connect/Disconnect während Fire sicher ist
	local snapshot = table.clone(self._handlers)
	for _, connection in snapshot do
		if connection.Connected then
			task.spawn(connection._handler, ...)
		end
	end
end

function Signal.Wait(self: any): ...any
	local thread = coroutine.running()
	self:Once(function(...)
		task.spawn(thread, ...)
	end)
	return coroutine.yield()
end

function Signal.DisconnectAll(self: any)
	for _, connection in self._handlers do
		connection.Connected = false
	end
	self._handlers = {}
end

return Signal
]=])

install("ReplicatedStorage", {"Shared", "Util"}, "TableUtil", "ModuleScript", [=[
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
]=])

install("ReplicatedStorage", {"Shared", "Util"}, "Types", "ModuleScript", [=[
--!strict
--[[
	Types  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Util/Types

	Gemeinsame Typdefinitionen für das Datenformat (Version 3).
]]

-- Ein platziertes Objekt auf dem Café-Grid
export type PlacedObject = {
	id: string, -- Id aus Configs/Furniture
	x: number,
	z: number,
	rot: number, -- 0..3
	paid: number, -- tatsächlich bezahlter Cash-Preis (Basis für die Verkaufs-Erstattung)
}

-- Herd-Zustand (Schlüssel = Objekt-Uid des Herds)
export type StoveData = {
	recipeId: string?,
	recipeLevel: number?, -- Rezept-Stufe beim Kochstart
	speedMul: number?, -- Café-Verbesserungen beim Kochstart
	freshMul: number?,
	portionMul: number?, -- Koch-Fähigkeit des Zombies
	startedAt: number?,
	pausedAt: number?,
	pausedTotal: number,
	upgrade: number,
}

-- Gerichte auf einer Theke (Schlüssel = Objekt-Uid der Theke, Plätze "1", "2", ...)
export type CounterSlot = {
	recipeId: string,
	portions: number,
}

export type CounterData = {
	slots: { [string]: CounterSlot },
}

export type QuestEntry = {
	id: string, -- Vorlage aus Configs/Quests
	goal: number,
	progress: number,
	claimed: boolean,
}

export type ZombieData = {
	name: string,
	profession: string, -- Id aus ZombieStats.Professions
	special: string?, -- Schlüssel aus ZombieStats.Specials
	energy: number,
	maxEnergy: number,
	tip: number,
	speed: number,
	attack: number,
	role: string, -- "Cook" | "Waiter" | "Rest"
	hat: string, -- Hut-Id oder "Profession" (= Berufshut)
	skin: number, -- Index in ZombieStats.SkinColors (vor der Infektion)
	createdAt: number,
	level: number?, -- Zombie-Level (fehlt = 1)
	xp: number?, -- Erfahrung im aktuellen Level
	grave: number?, -- Platz auf dem Friedhof neben dem Café (wird automatisch vergeben)
}

export type PlayerData = {
	version: number,

	-- Währungen & Fortschritt
	cash: number,
	toxin: number,
	xp: number, -- Fortschritt innerhalb des aktuellen Levels
	level: number,
	cafeRating: number, -- 0..5 Sterne

	-- Café
	plot: {
		sizeX: number,
		sizeZ: number,
		objects: { [string]: PlacedObject },
		nextUid: number,
		floorStyle: string,
		wallStyle: string,
		ownedStyles: { [string]: boolean },
		gifts: { [string]: number }?,
	},

	stoves: { [string]: StoveData },
	counters: { [string]: CounterData },
	fridge: { [string]: number }, -- Rezept-Id -> Anzahl gelagerter Gerichte
	unlockedRecipes: { [string]: boolean },
	recipeLevels: { [string]: number },
	upgrades: { [string]: number },

	zombies: { [string]: ZombieData },
	nextZombieId: number,
	ownedHats: { [string]: boolean },

	generators: { [string]: { lastCollect: number } },
	graves: { [string]: { lastUsed: number, used: boolean } },
	raids: { [string]: { cooldownUntil: number, wins: number } },

	daily: { lastClaimDay: number, streak: number },
	tutorial: { completed: boolean, step: number, freeInfectUsed: boolean? },

	quests: { day: number, week: number, daily: { QuestEntry }, weekly: { QuestEntry } },
	achievements: { [string]: number },
	collection: { recipes: { [string]: boolean }, professions: { [string]: boolean } },
	social: { likesReceived: number, likeDay: number, likedToday: { [string]: boolean }, giftDay: number, giftsSent: number, helpDay: number, helpsToday: number },
	rebirths: number,
	crew: { id: string, week: number, claimed: number },
	purchases: { receipts: { [string]: number }, vipZombieGranted: boolean },

	ingredients: { [string]: number },
	pets: { list: { [string]: { id: string, golden: boolean? } }, equipped: { string }, nextUid: number },
	petIndex: { [string]: boolean },
	sim: { unlocked: { [string]: boolean }, lastArea: string },

	stats: {
		firstJoin: number,
		lastOnline: number,
		totalPlaySeconds: number,
		sessions: number,
		customersServed: number,
		customersAngry: number,
		dishesCooked: number,
		raidsWon: number,
		infected: number,
		cashEarned: number,
		vipServed: number,
		wishesFulfilled: number,
		satisfaction: number, -- gleitender Durchschnitt 0..5
		starPenalties: { any }?, -- Ablaufzeiten (os.time) von Stern-Abzügen durch unbediente Gäste
	},

	event: any?, -- Event-Raum (Configs/EventPass)
	eventGuests: { [string]: boolean }?,
	settings: { music: boolean, sfx: boolean, cafeClosed: boolean? },
}

return {}
]=])

install("ServerScriptService", {"Data"}, "DataTemplate", "ModuleScript", [=[
--!strict
--[[
	DataTemplate  (ModuleScript)
	Pfad: ServerScriptService/Data/DataTemplate

	Vorlage für neue Spielstände. Neue Felder hier eintragen – alte Spielstände
	bekommen sie beim Laden automatisch (TableUtil.Reconcile).
	Bei inkompatiblen Formatänderungen: Version erhöhen + Schritt in Migrations ergänzen.

	Wichtig: Sammlungen (plot.objects, zombies, stoves, ...) bleiben in der Vorlage LEER,
	sonst würde Reconcile ihre Einträge in jeden alten Spielstand kopieren.
	Start-Einrichtung und Start-Zombies kommen über ApplyStarterLayout / ApplyStarterZombies.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Configs.Economy)
local GameConfig = require(Shared.Configs.GameConfig)
local Furniture = require(Shared.Configs.Furniture)
local Ingredients = require(Shared.Configs.Ingredients)
local Pets = require(Shared.Configs.Pets)
local Types = require(Shared.Util.Types)

local DataTemplate = {}

DataTemplate.Version = 5

function DataTemplate.Create(): Types.PlayerData
	return {
		version = DataTemplate.Version,

		cash = Economy.StartCash,
		toxin = Economy.StartToxin,
		xp = 0,
		level = 1,
		cafeRating = Economy.StartRating,

		plot = {
			sizeX = GameConfig.Plot.StartCafeSize.X,
			sizeZ = GameConfig.Plot.StartCafeSize.Y,
			objects = {},
			nextUid = 1,
			floorStyle = Furniture.DefaultFloorStyle,
			wallStyle = Furniture.DefaultWallStyle,
			ownedStyles = {
				[Furniture.DefaultFloorStyle] = true,
				[Furniture.DefaultWallStyle] = true,
			},
			gifts = {}, -- Geschenk-Möbel im Lager (Kürbis-Pass): [itemId] = Anzahl
		},

		stoves = {},
		counters = {},
		fridge = {},
		unlockedRecipes = {},
		recipeLevels = {}, -- [recipeId] = Stufe 2..5 (fehlt = Stufe 1)
		upgrades = {}, -- Café-Verbesserungen: [upgradeId] = Stufe (fehlt = 0)

		zombies = {},
		nextZombieId = 1,
		ownedHats = { None = true },

		generators = {},
		graves = {},
		raids = {},

		daily = { lastClaimDay = 0, streak = 0 },
		tutorial = { completed = false, step = 1 },

		-- Aufträge: Listen-Einträge { id, goal, progress, claimed }
		quests = { day = 0, week = 0, daily = {}, weekly = {} },
		achievements = {}, -- [achievementId] = eingesammelte Stufe
		collection = { recipes = {}, professions = {} }, -- Sammelbuch
		social = { likesReceived = 0, likeDay = 0, likedToday = {}, giftDay = 0, giftsSent = 0, helpDay = 0, helpsToday = 0 },
		rebirths = 0,
		-- Crew (Configs/Social.Crew): id "" = in keiner Crew. week/claimed = eingesammelte Wochenziele
		crew = { id = "", week = 0, claimed = 0 },
		purchases = { receipts = {}, vipZombieGranted = false },

		-- Sammelwelt (Start-Zutaten und Start-Pet kommen über ApplyStarterSim)
		ingredients = {}, -- [ingredientId] = Anzahl (0 bleibt stehen, nie nil setzen)
		pets = { list = {}, equipped = {}, nextUid = 1 },
		petIndex = {}, -- [petId] / [petId_gold] = true, sobald einmal besessen
		sim = { unlocked = { garden = true }, lastArea = "garden" },

		stats = {
			firstJoin = 0,
			lastOnline = 0,
			totalPlaySeconds = 0,
			sessions = 0,
			customersServed = 0,
			customersAngry = 0,
			dishesCooked = 0,
			raidsWon = 0,
			infected = 0,
			cashEarned = 0,
			vipServed = 0,
			wishesFulfilled = 0,
			helped = 0, -- in fremden Cafés geholfen
			satisfaction = 3, -- Zufriedenheit der Gäste 0..5 (gleitender Durchschnitt)
			starPenalties = {}, -- je unbedient gegangenem Gast ein Eintrag mit Ablaufzeit (os.time)
		},

		-- Event-Raum mit Pass (Configs/EventPass). id = Event, für das die Werte gelten (neues Event = neu anfangen)
		event = {
			id = "",
			earned = 0, -- 🌰 verdiente Kürbiskerne (Pass-Fortschritt, werden nie ausgegeben)
			coins = 0, -- 🪙 Kürbistaler (zum Freischalten/Verbessern im Raum)
			premium = false,
			plus = false, -- Premium+ (enthält Premium)
			claimed = {}, -- ["f<Stufe>"] / ["p<Stufe>"] / ["x<Stufe>"] = true
			dishes = {}, -- freigeschaltete Event-Gerichte: [rezeptId] = true
			levels = {}, -- Herd-Stufen im Raum: [slot] = 2..5
			slots = {}, -- freigeschaltete Plätze im Raum: [slot] = true
			stoves = {}, -- [slot] = { recipe, endsAt, portions }
			counters = {}, -- [slot] = { recipe, count }
			lastTick = 0,
			served = 0,
			starter = false, -- Start-Paket Event-Zutaten schon bekommen
		},
		eventGuests = {}, -- dauerhaft freigeschaltete Event-Gäste fürs Café: [gastId] = true

		settings = { music = true, sfx = true, cafeClosed = false }, -- cafeClosed: Pause – keine Gäste, Zombies ruhen
	}
end

-- Stellt die Start-Einrichtung (Furniture.StarterLayout) ins Café. Startobjekte gelten als
-- geschenkt (paid = 0) und bringen beim Verkaufen kein Geld.
function DataTemplate.ApplyStarterLayout(data: any)
	local plot = data.plot
	plot.objects = plot.objects or {}
	plot.nextUid = tonumber(plot.nextUid) or 1
	data.stoves = data.stoves or {}
	for _, entry in Furniture.StarterLayout do
		local item = Furniture.Items[entry.id]
		if item then
			local uid = "o" .. plot.nextUid
			plot.nextUid += 1
			plot.objects[uid] = {
				id = entry.id,
				x = entry.x,
				z = entry.z,
				rot = entry.rot,
				paid = 0,
			}
			if item.objectType == "Stove" then
				data.stoves[uid] = { pausedTotal = 0, upgrade = 0 }
			end
		end
	end
end

-- Sammelwelt: Start-Zutaten und ein Start-Pet (ausgerüstet)
function DataTemplate.ApplyStarterSim(data: any)
	data.ingredients = if type(data.ingredients) == "table" then data.ingredients else {}
	for id, amount in Ingredients.Starter do
		data.ingredients[id] = (data.ingredients[id] or 0) + amount
	end
	data.pets = if type(data.pets) == "table" then data.pets else { list = {}, equipped = {}, nextUid = 1 }
	data.pets.list = data.pets.list or {}
	data.pets.equipped = data.pets.equipped or {}
	data.pets.nextUid = tonumber(data.pets.nextUid) or 1
	local uid = "p" .. data.pets.nextUid
	data.pets.nextUid += 1
	data.pets.list[uid] = { id = Pets.StarterPet }
	table.insert(data.pets.equipped, uid)
end

-- Zwei Start-Zombies: ein Koch und ein Kellner
function DataTemplate.ApplyStarterZombies(data: any)
	data.zombies = data.zombies or {}
	data.nextZombieId = tonumber(data.nextZombieId) or 1
	local starters = {
		{ name = "Schlurfi", profession = "chef", role = "Cook", energy = 300, tip = 3, speed = 3, attack = 3 },
		{ name = "Matschbert", profession = "postman", role = "Waiter", energy = 300, tip = 4, speed = 4, attack = 2 },
	}
	for index, starter in starters do
		local zid = "z" .. data.nextZombieId
		data.nextZombieId += 1
		data.zombies[zid] = {
			name = starter.name,
			profession = starter.profession,
			special = nil,
			energy = starter.energy,
			maxEnergy = starter.energy,
			tip = starter.tip,
			speed = starter.speed,
			attack = starter.attack,
			role = starter.role,
			hat = "Profession",
			skin = index,
			createdAt = os.time(),
		}
	end
end

return DataTemplate
]=])

install("ServerScriptService", {"Data"}, "Migrations", "ModuleScript", [=[
--!strict
--[[
	Migrations  (ModuleScript)
	Pfad: ServerScriptService/Data/Migrations

	Hebt alte Spielstände schrittweise auf die aktuelle Version.
	Steps[n] migriert einen Spielstand von Version n auf n + 1.
	Fehlende einfache Felder ergänzt danach automatisch TableUtil.Reconcile –
	hier stehen nur Änderungen, die mehr brauchen als einen Standardwert.
]]

local ServerScriptService = game:GetService("ServerScriptService")

local DataTemplate = require(ServerScriptService.Data.DataTemplate)

local Migrations = {}

local Steps: { [number]: (any) -> any } = {
	-- Version 0 = Spielstand ohne Versionsnummer (z. B. aus frühen Tests)
	[0] = function(data)
		return data
	end,

	-- Version 1 -> 2: Bausystem. Leeren Cafés die Start-Einrichtung geben.
	[1] = function(data)
		if type(data.plot) ~= "table" then
			data.plot = {}
		end
		local objects = data.plot.objects
		if type(objects) ~= "table" or next(objects) == nil then
			data.plot.objects = {}
			DataTemplate.ApplyStarterLayout(data)
		end
		return data
	end,

	-- Version 2 -> 3: Kochen, Gäste, Zombies. Herd-Einträge anlegen, Start-Zombies geben.
	[2] = function(data)
		data.stoves = if type(data.stoves) == "table" then data.stoves else {}
		data.zombies = if type(data.zombies) == "table" then data.zombies else {}
		data.fridge = if type(data.fridge) == "table" then data.fridge else {}
		for uid, object in data.plot.objects do
			if type(object) == "table" and type(object.id) == "string" and object.id:sub(1, 6) == "stove_" and not data.stoves[uid] then
				data.stoves[uid] = { pausedTotal = 0, upgrade = 0 }
			end
		end
		if next(data.zombies) == nil then
			DataTemplate.ApplyStarterZombies(data)
		end
		if type(data.tutorial) == "table" and (tonumber(data.tutorial.step) or 0) < 1 then
			data.tutorial.step = 1
		end
		return data
	end,

	-- v3 -> v4: Theken haben Plätze (links/rechts) statt eines einzelnen Gerichts
	[3] = function(data)
		local counters = if type(data.counters) == "table" then data.counters else {}
		local converted = {}
		for uid, counter in counters do
			if type(counter) == "table" then
				if type(counter.slots) == "table" then
					converted[uid] = counter
				elseif type(counter.recipeId) == "string" and (tonumber(counter.portions) or 0) > 0 then
					converted[uid] = { slots = { ["1"] = { recipeId = counter.recipeId, portions = counter.portions } } }
				end
			end
		end
		data.counters = converted
		return data
	end,

	-- v4 -> v5: Sammelwelt – bestehende Spieler bekommen Start-Zutaten und ein Start-Pet
	[4] = function(data)
		DataTemplate.ApplyStarterSim(data)
		return data
	end,
}

function Migrations.Run(data: any, targetVersion: number): any
	local version = tonumber(data.version) or 0

	if version > targetVersion then
		-- Spielstand stammt von einer neueren Spielversion (z. B. nach Rollback) – nicht herabstufen
		warn(("[Migrations] Spielstand-Version %d ist neuer als Server-Version %d"):format(version, targetVersion))
		return data
	end

	while version < targetVersion do
		local step = Steps[version]
		if step then
			data = step(data)
		end
		version += 1
		data.version = version
	end
	return data
end

return Migrations
]=])

install("ServerScriptService", {}, "Main", "Script", [=[
--!strict
--[[
	Main  (Script)
	Pfad: ServerScriptService/Main

	Startpunkt des Servers:
	  1. Kein Avatar (CharacterAutoLoads = false)
	  2. Ordner ReplicatedStorage/Assets anlegen (für austauschbare Modelle)
	  3. Remotes anlegen
	  4. Beleuchtung einstellen
	  5. Services initialisieren (Init) und starten (Start)
	  6. In Studio: Test-Chatbefehle (/cash, /toxin, /xp, /rating, /resetdata)
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

-- 1. Kein steuerbarer Avatar – der Spieler ist "Besitzer"
Players.CharacterAutoLoads = false
for _, player in Players:GetPlayers() do
	if player.Character then
		player.Character:Destroy()
	end
end

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local AssetLoader = require(Shared.Util.AssetLoader)

-- 2. Assets-Ordner
local assets = ReplicatedStorage:FindFirstChild("Assets")
if not assets then
	assets = Instance.new("Folder")
	assets.Name = "Assets"
	assets.Parent = ReplicatedStorage
end
assert(assets)
for _, category in AssetLoader.Categories do
	if not assets:FindFirstChild(category) then
		local folder = Instance.new("Folder")
		folder.Name = category
		folder.Parent = assets
	end
end

-- 3. Remotes
Net.SetupServer()

-- 4. Beleuchtung (Lighting.Technology = Future bitte manuell im Properties-Fenster setzen,
--    die Eigenschaft ist per Skript nicht änderbar)
local function ensureEffect(className: string, name: string): Instance
	local effect = Lighting:FindFirstChild(name)
	if not effect then
		effect = Instance.new(className)
		effect.Name = name
		effect.Parent = Lighting
	end
	assert(effect)
	return effect
end

local function setupLighting()
	Lighting.ClockTime = 14.5
	Lighting.GeographicLatitude = 35
	Lighting.Brightness = 2.4
	Lighting.Ambient = Color3.fromRGB(112, 98, 88)
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 136, 122)
	Lighting.EnvironmentDiffuseScale = 0.5
	Lighting.EnvironmentSpecularScale = 0.1 -- weniger Spiegelungen (sonst grelle Flecken auf dem Boden)
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.35
	Lighting.FogStart = 0
	Lighting.FogEnd = 100000

	-- Sehr leichte Atmosphäre: kein sichtbarer Nebel bei Kameradistanz ~300 Studs
	local atmosphere = ensureEffect("Atmosphere", "CafeAtmosphere") :: Atmosphere
	atmosphere.Density = 0.06
	atmosphere.Offset = 0
	atmosphere.Haze = 0.4
	atmosphere.Glare = 0
	atmosphere.Color = Color3.fromRGB(255, 236, 214)
	atmosphere.Decay = Color3.fromRGB(150, 170, 200)

	local correction = ensureEffect("ColorCorrectionEffect", "CafeColor") :: ColorCorrectionEffect
	correction.Saturation = 0.15
	correction.Contrast = 0.05
	correction.Brightness = 0.02
	correction.TintColor = Color3.fromRGB(255, 248, 238)

	local bloom = ensureEffect("BloomEffect", "CafeBloom") :: BloomEffect
	bloom.Intensity = 0.25
	bloom.Size = 20
	bloom.Threshold = 2.4 -- nur wirklich Leuchtendes (Neon) glüht, keine Sonnen-Reflexe
end
setupLighting()

-- Tag-Nacht-Wechsel: alle DAY_LENGTH Sekunden ein Tag (Morgen -> Mittag -> Abend, nie stockdunkel)
local DAY_LENGTH = 20 * 60
task.spawn(function()
	local start = os.clock()
	while true do
		local phase = ((os.clock() - start) % DAY_LENGTH) / DAY_LENGTH * math.pi * 2
		local daylight = (math.sin(phase) + 1) / 2 -- 0 = Abend, 1 = Mittag
		-- Abend nicht ganz bis zum Sonnenuntergang (tiefe Sonne blendet über den Boden)
		Lighting.ClockTime = 16.9 - daylight * 3.4
		Lighting.Brightness = 1.6 + daylight * 0.9
		Lighting.OutdoorAmbient = Color3.fromRGB(110, 100, 120):Lerp(Color3.fromRGB(150, 136, 122), daylight)
		task.wait(2)
	end
end)

-- 5. Services (Reihenfolge = Abhängigkeiten)
local Services = script.Parent:WaitForChild("Services")
local DataService = require(Services:WaitForChild("DataService") :: ModuleScript)
local CurrencyService = require(Services:WaitForChild("CurrencyService") :: ModuleScript)
local ProgressionService = require(Services:WaitForChild("ProgressionService") :: ModuleScript)
local PlotService = require(Services:WaitForChild("PlotService") :: ModuleScript)
local ShopService = require(Services:WaitForChild("ShopService") :: ModuleScript)
local BuildService = require(Services:WaitForChild("BuildService") :: ModuleScript)
local NPCService = require(Services:WaitForChild("NPCService") :: ModuleScript)
local CookingService = require(Services:WaitForChild("CookingService") :: ModuleScript)
local CustomerService = require(Services:WaitForChild("CustomerService") :: ModuleScript)
local ZombieService = require(Services:WaitForChild("ZombieService") :: ModuleScript)
local RaidService = require(Services:WaitForChild("RaidService") :: ModuleScript)
local MonetizationService = require(Services:WaitForChild("MonetizationService") :: ModuleScript)
local QuestService = require(Services:WaitForChild("QuestService") :: ModuleScript)
local SocialService = require(Services:WaitForChild("SocialService") :: ModuleScript)
local SimWorldService = require(Services:WaitForChild("SimWorldService") :: ModuleScript)
local MultiplayerService = require(Services:WaitForChild("MultiplayerService") :: ModuleScript)
local TradeService = require(Services:WaitForChild("TradeService") :: ModuleScript)
local CrewService = require(Services:WaitForChild("CrewService") :: ModuleScript)
local EventService = require(Services:WaitForChild("EventService") :: ModuleScript)

local serviceOrder: { any } = {
	DataService,
	CurrencyService,
	ProgressionService,
	MultiplayerService,
	MonetizationService,
	QuestService,
	PlotService,
	ShopService,
	BuildService,
	NPCService,
	CookingService,
	CustomerService,
	ZombieService,
	RaidService,
	SocialService,
	SimWorldService,
	TradeService,
	CrewService,
	EventService,
}

for _, service in serviceOrder do
	service:Init()
end
for _, service in serviceOrder do
	task.spawn(function()
		service:Start()
	end)
end

-- 6. Test-Befehle nur in Studio
local function setupDevCommands()
	if not RunService:IsStudio() then
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = "DevCommands"
	folder.Parent = TextChatService

	local function addCommand(alias: string, handler: (Player, number?) -> ())
		local command = Instance.new("TextChatCommand")
		command.Name = "Dev_" .. alias
		command.PrimaryAlias = "/" .. alias
		command.Parent = folder
		command.Triggered:Connect(function(source: TextSource, text: string)
			local player = Players:GetPlayerByUserId(source.UserId)
			if not player then
				return
			end
			local argument = tonumber(string.match(text, "^%S+%s+(%-?[%d%.]+)") or "")
			handler(player, argument)
		end)
	end

	addCommand("cash", function(player, amount)
		CurrencyService:AddCash(player, math.floor(amount or 1000), "dev")
	end)
	addCommand("toxin", function(player, amount)
		CurrencyService:AddToxin(player, math.floor(amount or 10), "dev")
	end)
	addCommand("xp", function(player, amount)
		ProgressionService:AddXP(player, math.floor(amount or 100), "dev")
	end)
	addCommand("rating", function(player, amount)
		ProgressionService:SetRating(player, amount or 5)
	end)
	addCommand("level", function(player, level)
		if level then
			DataService:Set(player, "level", math.clamp(math.floor(level), 1, 60))
			DataService:Set(player, "xp", 0)
		end
	end)
	-- /daily [tag]: Stammgast-Bonus wieder bereit machen (optional ab Tag 1–7), Fenster öffnet sich
	addCommand("daily", function(player, day)
		local Daily = require(Shared.Configs.Daily)
		local today = Daily.DayNumber(os.time())
		local nextDay = math.clamp(math.floor(day or 1), 1, #Daily.Rewards)
		DataService:Set(player, "daily", { lastClaimDay = today - 1, streak = nextDay - 1 })
	end)
	-- /vip: VIP-Pass zum Testen (nur Anzeige/Shop, bis zum Verlassen)
	addCommand("vip", function(player)
		player:SetAttribute("Pass_vip", true)
	end)
	-- /eipass: Ei-Pässe zum Testen (3× Öffnen, Glückspilz, Pet-Rudel), bis zum Verlassen
	addCommand("eipass", function(player)
		player:SetAttribute("Pass_tripleHatch", true)
		player:SetAttribute("Pass_lucky", true)
		player:SetAttribute("Pass_petSlots", true)
	end)
	addCommand("energy", function(player)
		local data = DataService:GetData(player)
		if data then
			for _, zombie in data.zombies do
				zombie.energy = zombie.maxEnergy
			end
			DataService:Replicate(player, "zombies")
		end
	end)
	addCommand("finishcooking", function(player)
		local data = DataService:GetData(player)
		if data then
			-- Alle laufenden Kochvorgänge sofort fertig (frisch) machen
			local CookingUtil = require(Shared.Util.CookingUtil)
			for uid, stove in data.stoves do
				local object = data.plot.objects[uid]
				if stove.startedAt and stove.recipeId and object then
					local params = CookingUtil.GetParams(object.id, stove.recipeId, stove.upgrade, stove.recipeLevel, stove.speedMul, stove.freshMul, stove.portionMul)
					if params then
						stove.pausedAt = nil
						stove.pausedTotal = 0
						stove.startedAt = os.time() - params.cookTime
					end
				end
			end
			DataService:Replicate(player, "stoves")
		end
	end)
	addCommand("questdone", function(player)
		local data = DataService:GetData(player)
		if data then
			for _, kind in { "daily", "weekly" } do
				for _, entry in (data.quests :: any)[kind] do
					entry.progress = entry.goal
				end
			end
			DataService:Replicate(player, "quests")
		end
	end)
	addCommand("zutaten", function(player, amount)
		local data = DataService:GetData(player)
		if data then
			local Ingredients = require(Shared.Configs.Ingredients)
			for id in Ingredients.List do
				data.ingredients[id] = (data.ingredients[id] or 0) + math.floor(amount or 200)
			end
			DataService:Replicate(player, "ingredients")
		end
	end)
	addCommand("areas", function(player)
		local data = DataService:GetData(player)
		if data then
			local Ingredients = require(Shared.Configs.Ingredients)
			for _, area in Ingredients.Areas do
				data.sim.unlocked[area.id] = true
			end
			DataService:Replicate(player, "sim")
		end
	end)
	-- /pet <petId> [gold]   z. B. /pet mud_blob   oder   /pet phoenix gold
	-- /pet zufall           ein zufälliges Pet
	local petCommand = Instance.new("TextChatCommand")
	petCommand.Name = "Dev_pet"
	petCommand.PrimaryAlias = "/pet"
	petCommand.Parent = folder
	petCommand.Triggered:Connect(function(source: TextSource, text: string)
		local player = Players:GetPlayerByUserId(source.UserId)
		if not player then
			return
		end
		local Pets = require(Shared.Configs.Pets)
		local petId = string.lower(string.match(text, "^%S+%s+(%S+)") or "")
		local golden = string.find(string.lower(text), "gold") ~= nil and petId ~= "gold"
		if petId == "zufall" or petId == "random" then
			local ids = {}
			for id in Pets.List do
				table.insert(ids, id)
			end
			petId = ids[math.random(1, #ids)]
		end
		if SimWorldService:GivePet(player, petId, golden) then
			print(("[Main] %s bekommt %s%s"):format(player.Name, petId, if golden then " (golden)" else ""))
		else
			warn(("[Main] Unbekanntes Pet '%s' – Beispiel: /pet mud_blob"):format(petId))
		end
	end)
	-- Kürbis-Fest: /kerne [n] (n Kerne für den Pass + 10·n Taler), /eventpremium, /eventplus, /eventfertig
	addCommand("kerne", function(player, amount)
		EventService:AddSeeds(player, math.floor(amount or 100))
	end)
	addCommand("eventpremium", function(player)
		EventService:GrantPremium(player)
	end)
	addCommand("eventplus", function(player)
		EventService:GrantPremium(player, true)
	end)
	addCommand("eventfertig", function(player)
		EventService:FinishAll(player)
	end)
	addCommand("boss", function()
		SimWorldService:SpawnBoss()
	end)
	addCommand("resetdata", function(player)
		DataService:ResetData(player)
	end)

	print("[Main] Studio-Befehle aktiv: /cash [n]  /toxin [n]  /xp [n]  /level [n]  /rating [0-5]  /energy  /finishcooking  /questdone  /zutaten [n]  /areas  /boss  /pet <id> [gold]  /eipass  /kerne [n]  /eventpremium  /eventplus  /eventfertig  /resetdata")
end
setupDevCommands()

print("[Main] Zombie-Café-Server gestartet")
]=])

install("ServerScriptService", {"Services"}, "BuildService", "ModuleScript", [=[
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
]=])

if type(recording) == "string" then
	pcall(function()
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end)
end
print(("[Installer] Teil 4/17 fertig: %d Skripte installiert, %d Fehler"):format(installed, failed))
