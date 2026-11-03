--[[
	Zombie-Café – Installer Teil 7 von 17
	Erzeugt von tools/build_installer.py – nicht von Hand bearbeiten.

	So geht's:
	  1. Roblox Studio: Reiter "Ansicht" (View) -> "Befehlsleiste" (Command Bar) einblenden
	  2. Den GESAMTEN Inhalt dieser Datei in die Befehlsleiste einfügen und Enter drücken
	  3. Im Output erscheint "[Installer] Teil 7/17 fertig"
	  4. Mit dem nächsten Teil weitermachen (Reihenfolge ist egal, aber alle Teile ausführen)

	Bestehende Skripte gleichen Namens werden ÜBERSCHRIEBEN.
	Enthaltene Skripte: MultiplayerService, NPCService, PlotService, ProgressionService, QuestService, RaidService, ShopService
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")
local _, recording = pcall(function()
	return ChangeHistoryService:TryBeginRecording("ZombieCafe Installer Teil 7")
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

install("ServerScriptService", {"Services"}, "MultiplayerService", "ModuleScript", [=[
--!strict
--[[
	MultiplayerService  (ModuleScript)
	Pfad: ServerScriptService/Services/MultiplayerService

	Zusammenspielen (Werte in Configs/Social):
	  - Server-Boosts: gelten für alle Spieler auf dem Server. Laufzeit steht als Attribut
	    "Boost_<id>" (Ende, os.time()) und "BoostBy_<id>" (wer ihn gekauft hat) am Workspace,
	    damit jeder Client den Timer anzeigen kann.
	  - Freunde-Bonus: +10 % Cash und Zutaten pro Freund auf diesem Server (max. +30 %).
	    Spieler-Attribut "FriendBonus" = Prozent.
	  - Ansagen an alle (seltene Pets, Boss) über das Remote "Announce".
	  - Geschenke: Zutaten an andere Spieler verschicken (Tageslimit).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Social = require(Shared.Configs.Social)
local Ingredients = require(Shared.Configs.Ingredients)
local Quests = require(Shared.Configs.Quests)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local CurrencyService = require(script.Parent.CurrencyService)

local MultiplayerService = {}

local friendCounts: { [Player]: number } = {}

---------------------------------------------------------------------
-- Ansagen
---------------------------------------------------------------------
-- kind: "pet" | "boss" | "boost" | "info"
function MultiplayerService:Announce(message: string, kind: string?)
	Net.Event("Announce"):FireAllClients(message, kind or "info")
end

---------------------------------------------------------------------
-- Boosts
---------------------------------------------------------------------
function MultiplayerService:IsBoostActive(id: string): boolean
	local ends = Workspace:GetAttribute("Boost_" .. id)
	return type(ends) == "number" and ends > os.time()
end

-- Startet oder verlängert einen Boost (by = wer ihn gekauft hat)
function MultiplayerService:ActivateBoost(id: string, by: Player): boolean
	local boost = Social.Boosts[id]
	if not boost then
		return false
	end
	local now = os.time()
	local current = Workspace:GetAttribute("Boost_" .. id)
	local start = if type(current) == "number" and current > now then current else now
	local ends = math.min(start + boost.minutes * 60, now + Social.MaxBoostMinutes * 60)
	Workspace:SetAttribute("Boost_" .. id, ends)
	Workspace:SetAttribute("BoostBy_" .. id, by.DisplayName)
	MultiplayerService:Announce(("%s %s hat „%s“ für alle aktiviert!"):format(boost.icon, by.DisplayName, boost.name), "boost")
	return true
end

local function buyBoost(player: Player, id: any): (boolean, string?)
	local boost = type(id) == "string" and Social.Boosts[id]
	if not boost then
		return false, "Unbekannter Boost"
	end
	local current = Workspace:GetAttribute("Boost_" .. boost.id)
	if type(current) == "number" and current - os.time() > (Social.MaxBoostMinutes - boost.minutes) * 60 then
		return false, "Der Boost läuft schon so lange wie möglich"
	end
	if not CurrencyService:SpendToxin(player, boost.toxin, "boost:" .. boost.id) then
		return false, ("Nicht genug Toxin (%d nötig)"):format(boost.toxin)
	end
	MultiplayerService:ActivateBoost(boost.id, player)
	return true, nil
end

---------------------------------------------------------------------
-- Freunde-Bonus
---------------------------------------------------------------------
local function friendBonus(player: Player): number
	return math.min((friendCounts[player] or 0) * Social.FriendBonusPerFriend, Social.FriendBonusMax)
end

local function setFriendCount(player: Player, count: number)
	friendCounts[player] = count
	player:SetAttribute("FriendBonus", math.floor(friendBonus(player) * 100 + 0.5))
end

local function isFriend(a: Player, b: Player): boolean
	local ok, result = pcall(function()
		return a:IsFriendsWith(b.UserId)
	end)
	return ok and result == true
end

local function recountFriends()
	local players = Players:GetPlayers()
	local counts: { [Player]: number } = {}
	for i, a in players do
		counts[a] = counts[a] or 0
		for j = i + 1, #players do
			local b = players[j]
			if isFriend(a, b) then
				counts[a] = (counts[a] or 0) + 1
				counts[b] = (counts[b] or 0) + 1
			end
		end
	end
	for player, count in counts do
		if player.Parent == Players then
			setFriendCount(player, count)
		end
	end
end

-- Multiplikatoren für andere Services
function MultiplayerService:CashMultiplier(player: Player): number
	return (1 + friendBonus(player)) * (if MultiplayerService:IsBoostActive("cash") then 2 else 1)
end

function MultiplayerService:IngredientMultiplier(player: Player): number
	return (1 + friendBonus(player)) * (if MultiplayerService:IsBoostActive("ingredients") then 2 else 1)
end

function MultiplayerService:HasLuck(): boolean
	return MultiplayerService:IsBoostActive("luck")
end

---------------------------------------------------------------------
-- Geschenke
---------------------------------------------------------------------
local function sendGift(player: Player, targetUserId: any, ingredientId: any): (boolean, string?)
	if type(targetUserId) ~= "number" or targetUserId == player.UserId then
		return false, "Ungültiger Spieler"
	end
	local ingredient = type(ingredientId) == "string" and Ingredients.List[ingredientId]
	if not ingredient then
		return false, "Unbekannte Zutat"
	end
	local target = Players:GetPlayerByUserId(targetUserId)
	local data = DataService:GetData(player)
	local targetData = target and DataService:GetData(target)
	if not target or not data or not targetData then
		return false, "Dieser Spieler ist nicht mehr da"
	end
	local today = Quests.DayNumber(os.time())
	if data.social.giftDay ~= today then
		data.social.giftDay = today
		data.social.giftsSent = 0
	end
	if data.social.giftsSent >= Social.GiftsPerDay then
		return false, ("Du hast heute schon %d Geschenke verschickt"):format(Social.GiftsPerDay)
	end
	local have = data.ingredients[ingredientId] or 0
	local amount = math.min(have, Social.GiftAmount)
	if amount <= 0 then
		return false, ("Du hast keine %s"):format(ingredient.name)
	end
	data.ingredients[ingredientId] = have - amount
	targetData.ingredients[ingredientId] = (targetData.ingredients[ingredientId] or 0) + amount
	data.social.giftsSent += 1
	DataService:Replicate(player, "ingredients")
	DataService:Replicate(player, "social")
	DataService:Replicate(target, "ingredients")
	Net.Notify(target, ("🎁 %s schenkt dir %d× %s %s!"):format(player.DisplayName, amount, ingredient.icon, ingredient.name), "success")
	Net.Effect(target, "sound", { name = "LevelUp" })
	return true, ("🎁 %d× %s %s an %s verschenkt (%d/%d heute)"):format(
		amount,
		ingredient.icon,
		ingredient.name,
		target.DisplayName,
		data.social.giftsSent,
		Social.GiftsPerDay
	)
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function MultiplayerService:Init()
	Net.OnServerInvoke("BuyServerBoost", buyBoost, { rate = 1, burst = 2 })
	Net.OnServerInvoke("SendGift", sendGift, { rate = 2, burst = 4 })

	Players.PlayerAdded:Connect(function()
		task.delay(2, recountFriends)
	end)
	Players.PlayerRemoving:Connect(function(player)
		friendCounts[player] = nil
		task.defer(recountFriends)
	end)
end

function MultiplayerService:Start()
	task.spawn(recountFriends)
	-- abgelaufene Boosts aufräumen
	task.spawn(function()
		while true do
			task.wait(5)
			local now = os.time()
			for id in Social.Boosts do
				local ends = Workspace:GetAttribute("Boost_" .. id)
				if type(ends) == "number" and ends <= now then
					Workspace:SetAttribute("Boost_" .. id, nil)
					Workspace:SetAttribute("BoostBy_" .. id, nil)
				end
			end
		end
	end)
end

return MultiplayerService
]=])

install("ServerScriptService", {"Services"}, "NPCService", "ModuleScript", [=[
--!strict
--[[
	NPCService  (ModuleScript)
	Pfad: ServerScriptService/Services/NPCService

	Gemeinsame Basis für Gäste und Zombies:
	  - Figuren-Pool (Rigs werden wiederverwendet statt ständig neu gebaut)
	  - Grid-Wegsuche (A*, gecacht pro Café-Version) inkl. Weg von der Straße durch die Tür
	  - Laufen (Humanoid:MoveTo von Wegpunkt zu Wegpunkt, mit Anti-Hängenbleiben)
	  - Posen über das Attribut "Pose" (Animation macht der Client: NPCController)

	NPC-Modelle liegen in Workspace/Plots/Plot_<n>/NPCs und tragen den Tag "CafeNPC".
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Configs.GameConfig)
local GridUtil = require(Shared.Util.GridUtil)
local GridPath = require(Shared.Util.GridPath)
local PlacementUtil = require(Shared.Util.PlacementUtil)
local RigBuilder = require(Shared.Models.RigBuilder)
local DataService = require(script.Parent.DataService)
local PlotService = require(script.Parent.PlotService)

local CELL = GameConfig.Grid.CellSize
local BUILD = GameConfig.Build
local NPC_TAG = "CafeNPC"
local MAX_POOL = 40
local ROOT_HEIGHT = 3 -- Abstand Füße -> HumanoidRootPart-Mitte bei R6

export type NPC = {
	id: string,
	player: Player,
	kind: string,
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	walkToken: number,
	alive: boolean,
}

type Cell = GridPath.Cell

type PlotState = {
	version: number,
	cache: any,
	blocked: { [number]: string }?,
	npcs: { [string]: NPC },
}

local NPCService = {}

local pool: { Model } = {}
local poolFolder: Folder
local plotStates: { [Player]: PlotState } = {}

---------------------------------------------------------------------
-- Grid
---------------------------------------------------------------------
local function getState(player: Player): PlotState
	local state = plotStates[player]
	if not state then
		state = { version = 0, cache = GridPath.NewCache(), blocked = nil, npcs = {} }
		plotStates[player] = state
	end
	return state
end

local function cellKey(x: number, z: number): number
	return x * 1000 + z
end

function NPCService:GetGrid(player: Player): (CFrame?, number, number, { [number]: string })
	local origin = PlotService:GetCafeOrigin(player)
	local data = DataService:GetData(player)
	if not origin or not data then
		return nil, 0, 0, {}
	end
	local state = getState(player)
	if not state.blocked then
		state.blocked = PlacementUtil.BuildOccupancy(data.plot, nil)
	end
	return origin, data.plot.sizeX, data.plot.sizeZ, state.blocked :: { [number]: string }
end

function NPCService:CellToWorld(player: Player, x: number, z: number): Vector3
	local origin = PlotService:GetCafeOrigin(player) or CFrame.new()
	return GridUtil.CellCenter(origin, x, z).Position
end

-- Zelle unter einer Weltposition; nil, wenn außerhalb des Cafés
function NPCService:WorldToCell(player: Player, position: Vector3): Cell?
	local origin, sizeX, sizeZ = self:GetGrid(player)
	if not origin then
		return nil
	end
	local x, z = GridUtil.WorldToCell(origin, position)
	if x < 1 or z < 1 or x > sizeX or z > sizeZ then
		return nil
	end
	return { x = x, z = z }
end

function NPCService:IsCellFree(player: Player, x: number, z: number): boolean
	local _, sizeX, sizeZ, blocked = self:GetGrid(player)
	return x >= 1 and z >= 1 and x <= sizeX and z <= sizeZ and blocked[cellKey(x, z)] == nil
end

function NPCService:DoorCell(): Cell
	return { x = 1, z = BUILD.DoorCellZ }
end

-- Weg von der Straße bis direkt hinter die Tür (Weltpunkte)
function NPCService:GetEntrancePoints(player: Player): { Vector3 }
	local plot = PlotService:GetPlot(player)
	if not plot then
		return {}
	end
	local spawn = plot:GetAttribute("SpawnPoint") :: Vector3
	local entrance = plot:GetAttribute("EntrancePoint") :: Vector3
	local door = self:CellToWorld(player, 1, BUILD.DoorCellZ)
	return {
		spawn,
		Vector3.new(spawn.X, spawn.Y, entrance.Z),
		entrance,
		door,
	}
end

function NPCService:GetSpawnCFrame(player: Player): CFrame
	local points = self:GetEntrancePoints(player)
	local spawn = points[1] or Vector3.zero
	return CFrame.lookAt(spawn, spawn + Vector3.new(0, 0, -1)) + Vector3.new(0, ROOT_HEIGHT, 0)
end

function NPCService:FindPath(player: Player, from: Cell, to: Cell): { Cell }?
	local origin, sizeX, sizeZ, blocked = self:GetGrid(player)
	if not origin then
		return nil
	end
	local state = getState(player)
	return GridPath.FindCached(state.cache, state.version, sizeX, sizeZ, blocked, from, to)
end

-- Grundfläche eines platzierten Objekts
function NPCService:GetFootprint(player: Player, uid: string): (number?, number, number, number, number)
	local data = DataService:GetData(player)
	local object = data and data.plot.objects[uid]
	if not object then
		return nil, 0, 0, 0, 0
	end
	local sizeX, sizeZ = PlacementUtil.GetFootprint(object.id, object.rot)
	return object.x, object.z, sizeX, sizeZ, object.rot
end

-- Freie Nachbarzelle eines Objekts (bevorzugt vor der Vorderseite)
function NPCService:FindApproachCell(player: Player, uid: string, avoid: { [number]: boolean }?): Cell?
	local x, z, sizeX, sizeZ, rot = self:GetFootprint(player, uid)
	if not x then
		return nil
	end
	local candidates: { Cell } = {}
	-- Vorderseite zuerst
	local front: { Cell } = {}
	if rot == 0 then
		for cx = x, x + sizeX - 1 do
			table.insert(front, { x = cx, z = z + sizeZ })
		end
	elseif rot == 2 then
		for cx = x, x + sizeX - 1 do
			table.insert(front, { x = cx, z = z - 1 })
		end
	elseif rot == 1 then
		for cz = z, z + sizeZ - 1 do
			table.insert(front, { x = x - 1, z = cz })
		end
	else
		for cz = z, z + sizeZ - 1 do
			table.insert(front, { x = x + sizeX, z = cz })
		end
	end
	for _, cell in front do
		table.insert(candidates, cell)
	end
	for cx = x, x + sizeX - 1 do
		table.insert(candidates, { x = cx, z = z - 1 })
		table.insert(candidates, { x = cx, z = z + sizeZ })
	end
	for cz = z, z + sizeZ - 1 do
		table.insert(candidates, { x = x - 1, z = cz })
		table.insert(candidates, { x = x + sizeX, z = cz })
	end
	local door = self:DoorCell()
	for _, cell in candidates do
		if self:IsCellFree(player, cell.x, cell.z) and not (avoid and avoid[cellKey(cell.x, cell.z)]) then
			if self:FindPath(player, door, cell) then
				return cell
			end
		end
	end
	return nil
end

-- Zufällige freie, erreichbare Zelle (für Leerlauf-Positionen)
function NPCService:RandomFreeCell(player: Player): Cell?
	local origin, sizeX, sizeZ = self:GetGrid(player)
	if not origin then
		return nil
	end
	local door = self:DoorCell()
	for _ = 1, 30 do
		local x = math.random(1, sizeX)
		local z = math.random(1, sizeZ)
		if self:IsCellFree(player, x, z) and not PlacementUtil.IsReservedCell(x, z) and self:FindPath(player, door, { x = x, z = z }) then
			return { x = x, z = z }
		end
	end
	return nil
end

---------------------------------------------------------------------
-- Spawnen / Pool
---------------------------------------------------------------------
local function getNPCFolder(player: Player): Instance?
	local plot = PlotService:GetPlot(player)
	if not plot then
		return nil
	end
	local folder = plot:FindFirstChild("NPCs")
	if not folder then
		folder = Instance.new("Folder")
		assert(folder)
		folder.Name = "NPCs"
		folder.Parent = plot
	end
	return folder
end

function NPCService:Spawn(player: Player, id: string, kind: string, appearance: RigBuilder.Appearance, cframe: CFrame): NPC?
	local folder = getNPCFolder(player)
	if not folder then
		return nil
	end
	local model = table.remove(pool) or RigBuilder.Build()
	RigBuilder.Apply(model, appearance)
	model.Name = id
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CollisionGroup = "NPC"
		end
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model.PrimaryPart :: BasePart
	for _, stateType in {
		Enum.HumanoidStateType.Climbing,
		Enum.HumanoidStateType.Swimming,
		Enum.HumanoidStateType.FallingDown,
		Enum.HumanoidStateType.Ragdoll,
		Enum.HumanoidStateType.Seated,
	} do
		humanoid:SetStateEnabled(stateType, false)
	end
	humanoid.Health = humanoid.MaxHealth
	root.Anchored = true
	model:PivotTo(cframe)
	model:SetAttribute("Kind", kind)
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("Pose", "Idle")
	model.Parent = folder
	root.Anchored = false
	pcall(function()
		root:SetNetworkOwner(nil)
	end)
	CollectionService:AddTag(model, NPC_TAG)

	local npc: NPC = {
		id = id,
		player = player,
		kind = kind,
		model = model,
		humanoid = humanoid,
		root = root,
		walkToken = 0,
		alive = true,
	}
	getState(player).npcs[id] = npc
	return npc
end

function NPCService:Despawn(npc: NPC)
	if not npc.alive then
		return
	end
	npc.alive = false
	npc.walkToken += 1
	local state = plotStates[npc.player]
	if state then
		state.npcs[npc.id] = nil
	end
	local model = npc.model
	for _, tag in CollectionService:GetTags(model) do
		CollectionService:RemoveTag(model, tag)
	end
	for name in model:GetAttributes() do
		model:SetAttribute(name, nil)
	end
	npc.root.Anchored = true
	if #pool < MAX_POOL then
		model.Parent = poolFolder
		table.insert(pool, model)
	else
		model:Destroy()
	end
end

function NPCService:ClearPlayer(player: Player)
	local state = plotStates[player]
	if not state then
		return
	end
	local list = {}
	for _, npc in state.npcs do
		table.insert(list, npc)
	end
	for _, npc in list do
		self:Despawn(npc)
	end
	plotStates[player] = nil
end

---------------------------------------------------------------------
-- Bewegung & Posen
---------------------------------------------------------------------
function NPCService:SetPose(npc: NPC, pose: string)
	if npc.alive then
		npc.model:SetAttribute("Pose", pose)
	end
end

-- Stellt den NPC an eine feste Stelle (verankert, z. B. Sitzen, Liegen, Kochen)
function NPCService:PlaceAt(npc: NPC, cframe: CFrame, anchored: boolean)
	if not npc.alive then
		return
	end
	npc.walkToken += 1
	npc.root.Anchored = true
	npc.root.AssemblyLinearVelocity = Vector3.zero
	npc.root.AssemblyAngularVelocity = Vector3.zero
	npc.model:PivotTo(cframe)
	npc.root.Anchored = anchored
end

-- Steht auf dem Boden an einer Position, Blick zu einem Punkt
function NPCService:StandAt(npc: NPC, position: Vector3, lookAt: Vector3?)
	local target = position + Vector3.new(0, ROOT_HEIGHT * npc.model:GetScale(), 0)
	local look = lookAt or (target + npc.root.CFrame.LookVector)
	local flatLook = Vector3.new(look.X, target.Y, look.Z)
	if (flatLook - target).Magnitude < 0.01 then
		flatLook = target + Vector3.new(0, 0, 1)
	end
	self:PlaceAt(npc, CFrame.lookAt(target, flatLook), true)
end

function NPCService:Stop(npc: NPC)
	npc.walkToken += 1
	if npc.alive and not npc.root.Anchored then
		npc.humanoid:MoveTo(npc.root.Position)
	end
end

-- Läuft eine Liste von Weltpunkten ab. Rückgabe false = unterbrochen.
function NPCService:WalkPoints(npc: NPC, points: { Vector3 }, speed: number): boolean
	if not npc.alive then
		return false
	end
	npc.walkToken += 1
	local token = npc.walkToken
	npc.root.Anchored = false
	npc.humanoid.WalkSpeed = speed
	self:SetPose(npc, "Walk")

	for _, point in points do
		if not npc.alive or npc.walkToken ~= token then
			return false
		end
		local flatTarget = Vector3.new(point.X, 0, point.Z)
		local flatStart = Vector3.new(npc.root.Position.X, 0, npc.root.Position.Z)
		local timeout = (flatTarget - flatStart).Magnitude / math.max(speed, 1) + 2
		local started = os.clock()
		local lastProgress = os.clock()
		local bestDistance = math.huge
		npc.humanoid:MoveTo(point)
		while true do
			task.wait(0.1)
			if not npc.alive or npc.walkToken ~= token then
				return false
			end
			local position = npc.root.Position
			local distance = (Vector3.new(position.X, 0, position.Z) - flatTarget).Magnitude
			if distance < 1.2 then
				break
			end
			-- Kommt nicht näher (z. B. läuft gegen eine Wand): nach kurzer Zeit weitersetzen
			if distance < bestDistance - 0.2 then
				bestDistance = distance
				lastProgress = os.clock()
			end
			if os.clock() - started > timeout or os.clock() - lastProgress > 0.8 then
				-- Hängt fest: an den Wegpunkt setzen
				local direction = flatTarget - Vector3.new(position.X, 0, position.Z)
				local target = point + Vector3.new(0, ROOT_HEIGHT * npc.model:GetScale(), 0)
				local look = if direction.Magnitude > 0.01 then target + direction.Unit else target + npc.root.CFrame.LookVector
				npc.model:PivotTo(CFrame.lookAt(target, Vector3.new(look.X, target.Y, look.Z)))
				break
			end
			-- MoveTo läuft nach 8 s ab: erneuern
			if os.clock() - started > 7 then
				npc.humanoid:MoveTo(point)
			end
		end
	end
	if npc.alive and npc.walkToken == token then
		self:SetPose(npc, "Idle")
	end
	return npc.alive and npc.walkToken == token
end

-- Läuft zu einer Zelle im Café. Startet der NPC draußen, geht er erst durch die Tür.
function NPCService:WalkToCell(npc: NPC, target: Cell, speed: number): boolean
	local player = npc.player
	local points: { Vector3 } = {}
	local current = self:WorldToCell(player, npc.root.Position)
	local start: Cell
	if current then
		start = current
	else
		-- draußen: Eingangsweg ab dem nächstgelegenen Punkt
		local entrance = self:GetEntrancePoints(player)
		local closest = 1
		local bestDistance = math.huge
		for index, point in entrance do
			local distance = (point - npc.root.Position).Magnitude
			if distance < bestDistance then
				bestDistance = distance
				closest = index
			end
		end
		for index = closest, #entrance do
			table.insert(points, entrance[index])
		end
		start = self:DoorCell()
	end
	local path = self:FindPath(player, start, target)
	if not path then
		return false
	end
	for index, cell in path do
		if not (index == 1 and current) then
			table.insert(points, self:CellToWorld(player, cell.x, cell.z))
		end
	end
	return self:WalkPoints(npc, points, speed)
end

-- Verlässt das Café durch die Tür bis zur Straße
function NPCService:WalkOut(npc: NPC, speed: number): boolean
	local player = npc.player
	local points: { Vector3 } = {}
	local current = self:WorldToCell(player, npc.root.Position)
	if current then
		local path = self:FindPath(player, current, self:DoorCell())
		if path then
			for index, cell in path do
				if index > 1 then
					table.insert(points, self:CellToWorld(player, cell.x, cell.z))
				end
			end
		end
	end
	local entrance = self:GetEntrancePoints(player)
	for index = #entrance - 1, 1, -1 do
		table.insert(points, entrance[index])
	end
	return self:WalkPoints(npc, points, speed)
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function NPCService:Init()
	poolFolder = Instance.new("Folder")
	poolFolder.Name = "NPCPool"
	poolFolder.Parent = ServerStorage

	-- Café geändert -> Belegung und Weg-Cache neu
	DataService.Changed:Connect(function(player: Player, key: string)
		if key == "plot" then
			local state = getState(player)
			state.version += 1
			state.blocked = nil
		end
	end)
	PlotService.PlotReleased:Connect(function(player: Player)
		NPCService:ClearPlayer(player)
	end)
end

function NPCService:Start() end

return NPCService
]=])

install("ServerScriptService", {"Services"}, "PlotService", "ModuleScript", [=[
--!strict
--[[
	PlotService  (ModuleScript)
	Pfad: ServerScriptService/Services/PlotService

	- Baut beim Serverstart GameConfig.Plot.MaxPlots Grundstücke in Workspace/Plots.
	- Weist jedem Spieler nach dem Laden ein freies Grundstück zu (Player-Attribut "PlotIndex").
	- Baut das Café aus den Spielerdaten auf und hält es automatisch synchron:
	  Jede Änderung an data.plot (Kaufen, Verschieben, Verkaufen, Erweitern, Stile)
	  wird über DataService.Changed erkannt und nur der geänderte Teil neu gebaut.

	Aufbau eines Grundstücks:
	  Workspace/Plots/Plot_<n>  (Model, PrimaryPart = Static/Ground)
	    Static/          Gras, Gehweg, Weg zur Tür, Bäume, Besitzer-Schild (immer vorhanden)
	    Cafe/            nur mit Besitzer
	      Structure/     Floor (Fliesen) + Walls (Rückwand, linke Wand mit Tür, Fenster)
	      Objects/       platzierte Objekte, Name = Uid (z. B. "o3")
	  Attribute: PlotIndex, OwnerUserId, OwnerName, CafeOrigin (CFrame), CafeSizeX, CafeSizeZ,
	             CellSize, CameraFocus, CameraBoundsMin, CameraBoundsMax,
	             EntrancePoint (vor der Tür), SpawnPoint (am Gehweg) – für Gäste in Phase 4

	Objekt-Attribute: Uid, ItemId, ObjectType, DisplayName, Description, OwnerUserId, GridX, GridZ, Rot
]]

local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Configs.GameConfig)
local Furniture = require(Shared.Configs.Furniture)
local GridUtil = require(Shared.Util.GridUtil)
local AssetLoader = require(Shared.Util.AssetLoader)
local Signal = require(Shared.Util.Signal)
local Types = require(Shared.Util.Types)
local ModelFactory = require(Shared.Models.ModelFactory)
local DataService = require(script.Parent.DataService)

local CELL = GameConfig.Grid.CellSize
local PCFG = GameConfig.Plot
local BUILD = GameConfig.Build
local GROUND_SIZE = PCFG.GroundCells * CELL
local MAX_CAFE_X = PCFG.MaxCafeSize.X * CELL
local MAX_CAFE_Z = PCFG.MaxCafeSize.Y * CELL
local GRAVEYARD_WIDTH = PCFG.GraveyardWidth or 32 -- Wiese für den Friedhof links
local SELECTABLE_TAG = "Selectable"

local COLORS = {
	Grass = Color3.fromRGB(118, 188, 88),
	Sidewalk = Color3.fromRGB(216, 208, 198),
	Path = Color3.fromRGB(206, 178, 140),
	Trunk = Color3.fromRGB(122, 84, 56),
	Leaves = Color3.fromRGB(88, 164, 76),
	SignWood = Color3.fromRGB(152, 100, 62),
	SignRoof = Color3.fromRGB(196, 72, 64),
	SignBoard = Color3.fromRGB(255, 242, 214),
	SignText = Color3.fromRGB(86, 54, 36),
	Glass = Color3.fromRGB(170, 220, 255),
	Mat = Color3.fromRGB(190, 70, 64),
}

type StructureState = {
	sizeX: number,
	sizeZ: number,
	floorStyle: string,
	wallStyle: string,
}

export type PlotInfo = {
	index: number,
	model: Model,
	center: Vector3,
	cafeOrigin: CFrame,
	owner: Player?,
	structure: StructureState?,
}

local PlotService = {}

-- (player, plotModel)
PlotService.PlotAssigned = Signal.new()
-- (player, plotModel)
PlotService.PlotReleased = Signal.new()

local plots: { PlotInfo } = {}
local playerPlots: { [Player]: PlotInfo } = {}
local plotsFolder: Folder

---------------------------------------------------------------------
-- Bau-Helfer
---------------------------------------------------------------------
local function makePart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = Enum.Material.SmoothPlastic
	if props.Shape then
		part.Shape = props.Shape
	end
	local parent = props.Parent
	for key, value in props do
		if key ~= "Parent" and key ~= "Shape" then
			(part :: any)[key] = value
		end
	end
	if parent then
		part.Parent = parent
	end
	return part
end

-- Stellt ein Modell so hin, dass die Unterseite seines PrimaryParts auf `groundCFrame` liegt
local function placeOnGround(model: Model, groundCFrame: CFrame)
	local primary = model.PrimaryPart
	local offset = if primary then primary.Size.Y / 2 else 0
	model:PivotTo(groundCFrame * CFrame.new(0, offset, 0))
end

local function addSurfaceText(part: BasePart, face: Enum.NormalId, text: string, color: Color3): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.3
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0.06, 0)
	padding.PaddingRight = UDim.new(0.06, 0)
	padding.PaddingTop = UDim.new(0.08, 0)
	padding.PaddingBottom = UDim.new(0.08, 0)
	padding.Parent = label
	return label
end

---------------------------------------------------------------------
-- Platzhalter-Modelle (Grundstück)
---------------------------------------------------------------------
local function buildSignPlaceholder(): Model
	local model = Instance.new("Model")
	model.Name = "OwnerSign"

	local base = makePart({
		Name = "Base",
		Size = Vector3.new(7, 0.4, 1.6),
		CFrame = CFrame.new(0, 0.2, 0),
		Color = COLORS.SignWood,
		Material = Enum.Material.Wood,
		Parent = model,
	})
	for _, side in { -1, 1 } do
		makePart({
			Name = "Post",
			Size = Vector3.new(0.6, 2.6, 0.6),
			CFrame = CFrame.new(side * 2.8, 0.4 + 1.3, 0),
			Color = COLORS.SignWood,
			Material = Enum.Material.Wood,
			Parent = model,
		})
	end
	local board = makePart({
		Name = "Board",
		Size = Vector3.new(7, 3.2, 0.5),
		CFrame = CFrame.new(0, 3.0 + 1.6, 0),
		Color = COLORS.SignBoard,
		Parent = model,
	})
	makePart({
		Name = "Roof",
		Size = Vector3.new(7.6, 0.4, 0.9),
		CFrame = CFrame.new(0, 6.2 + 0.2, 0),
		Color = COLORS.SignRoof,
		Parent = model,
	})
	local label = addSurfaceText(board, Enum.NormalId.Front, "Grundstück\nzu vermieten", COLORS.SignText)
	label.Name = "OwnerText"

	model.PrimaryPart = base
	return model
end

local function buildTreePlaceholder(): Model
	local model = Instance.new("Model")
	model.Name = "Tree"
	local trunk = makePart({
		Name = "Trunk",
		Size = Vector3.new(1.4, 5, 1.4),
		CFrame = CFrame.new(0, 2.5, 0),
		Color = COLORS.Trunk,
		Material = Enum.Material.Wood,
		CanQuery = false,
		Parent = model,
	})
	makePart({
		Name = "Leaves",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(7, 7, 7),
		CFrame = CFrame.new(0, 5 + 3.5, 0),
		Color = COLORS.Leaves,
		CanQuery = false,
		Parent = model,
	})
	model.PrimaryPart = trunk
	return model
end

---------------------------------------------------------------------
-- Grundstück bauen (einmalig beim Serverstart)
---------------------------------------------------------------------
local function setSignText(info: PlotInfo, text: string, description: string)
	local static = info.model:FindFirstChild("Static")
	local sign = static and static:FindFirstChild("OwnerSign")
	if not sign then
		return
	end
	sign:SetAttribute("Description", description)
	local label = sign:FindFirstChild("OwnerText", true)
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

-- Mitte der Tür-Zeile (Welt-Z)
local function doorCenterZ(cafeOrigin: CFrame): number
	return cafeOrigin.Z + (BUILD.DoorCellZ - 0.5) * CELL
end

local function buildPath(static: Folder, center: Vector3, cafeOrigin: CFrame): (Vector3, Vector3)
	local pathY = PCFG.GroundY + 0.1
	local doorZ = doorCenterZ(cafeOrigin)
	local wallOuterX = cafeOrigin.X - BUILD.WallThickness
	local turnX = wallOuterX - BUILD.PathLength + CELL / 2 -- Mitte des senkrechten Wegstücks
	local sidewalkStartZ = center.Z + GROUND_SIZE / 2 - 8

	-- Stück 1: von der Tür nach links
	makePart({
		Name = "PathToDoor",
		Size = Vector3.new(BUILD.PathLength, 0.2, CELL),
		CFrame = CFrame.new(wallOuterX - BUILD.PathLength / 2, pathY, doorZ),
		Color = COLORS.Path,
		Material = Enum.Material.Cobblestone,
		Parent = static,
	})
	-- Stück 2: nach vorne bis zum Gehweg
	local startZ = doorZ + CELL / 2
	local length = sidewalkStartZ - startZ
	makePart({
		Name = "PathToStreet",
		Size = Vector3.new(CELL, 0.2, length),
		CFrame = CFrame.new(turnX, pathY, startZ + length / 2),
		Color = COLORS.Path,
		Material = Enum.Material.Cobblestone,
		Parent = static,
	})
	-- Fußmatte vor der Tür
	makePart({
		Name = "DoorMat",
		Size = Vector3.new(2.4, 0.1, 3.0),
		CFrame = CFrame.new(wallOuterX - 1.4, pathY + 0.15, doorZ),
		Color = COLORS.Mat,
		Material = Enum.Material.Fabric,
		CanQuery = false,
		Parent = static,
	})

	local entrance = Vector3.new(wallOuterX - 2, PCFG.GroundY + 0.2, doorZ)
	local spawn = Vector3.new(turnX, PCFG.GroundY + 0.2, sidewalkStartZ + 4)
	return entrance, spawn
end

local function buildPlot(index: number): PlotInfo
	local column = (index - 1) % PCFG.Columns
	local row = (index - 1) // PCFG.Columns
	local stride = GROUND_SIZE + PCFG.Spacing
	local center = Vector3.new((column - (PCFG.Columns - 1) / 2) * stride, PCFG.GroundY, row * stride)

	-- Café-Ursprung: hintere linke Ecke der maximalen Café-Fläche, auf Bodenhöhe
	local cafeOrigin =
		CFrame.new(center.X - MAX_CAFE_X / 2, PCFG.GroundY + PCFG.FloorHeight, center.Z - MAX_CAFE_Z / 2)

	local model = Instance.new("Model")
	model.Name = "Plot_" .. index
	-- Café immer komplett an alle Spieler senden (sonst lädt es bei Streaming nur stückweise)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local static = Instance.new("Folder")
	static.Name = "Static"
	static.Parent = model

	local ground = makePart({
		Name = "Ground",
		Size = Vector3.new(GROUND_SIZE, 2, GROUND_SIZE),
		CFrame = CFrame.new(center - Vector3.new(0, 1, 0)),
		Color = COLORS.Grass,
		Material = Enum.Material.Grass,
		Parent = static,
	})

	-- Verlängerung links: Wiese für den Zombie-Friedhof (ZombieService baut ihn)
	makePart({
		Name = "GraveyardGround",
		Size = Vector3.new(GRAVEYARD_WIDTH, 2, GROUND_SIZE),
		CFrame = CFrame.new(center - Vector3.new(GROUND_SIZE / 2 + GRAVEYARD_WIDTH / 2, 1, 0)),
		Color = COLORS.Grass:Lerp(Color3.fromRGB(70, 90, 60), 0.25),
		Material = Enum.Material.Grass,
		Parent = static,
	})

	-- Gehweg an der Vorderkante (+Z, zur Kamera hin)
	makePart({
		Name = "Sidewalk",
		Size = Vector3.new(GROUND_SIZE + GRAVEYARD_WIDTH, 0.3, 8),
		CFrame = CFrame.new(center.X - GRAVEYARD_WIDTH / 2, PCFG.GroundY + 0.15, center.Z + GROUND_SIZE / 2 - 4),
		Color = COLORS.Sidewalk,
		Material = Enum.Material.Concrete,
		Parent = static,
	})

	local entrance, spawn = buildPath(static, center, cafeOrigin)

	-- Bäume außerhalb von Café-Fläche und Weg
	local edge = GROUND_SIZE / 2
	local treeSpots = {
		Vector3.new(-edge + 8, 0, -edge + 8),
		Vector3.new(edge - 8, 0, -edge + 8),
		Vector3.new(-edge + 5, 0, 30),
	}
	for i, offset in treeSpots do
		local tree = AssetLoader.CloneOr("Plot", "Tree", buildTreePlaceholder)
		tree.Name = "Tree_" .. i
		placeOnGround(tree, CFrame.new(center + offset) * CFrame.Angles(0, math.rad(i * 70), 0))
		tree.Parent = static
	end

	-- Besitzer-Schild vorne rechts, zur Kamera gedreht
	local sign = AssetLoader.CloneOr("Plot", "OwnerSign", buildSignPlaceholder)
	sign.Name = "OwnerSign"
	local signPosition = center + Vector3.new(MAX_CAFE_X / 2 + 6, 0, MAX_CAFE_Z / 2 + 4)
	placeOnGround(sign, CFrame.lookAt(signPosition, signPosition + Vector3.new(1, 0, 1)))
	sign:SetAttribute("DisplayName", "Café-Schild")
	sign:SetAttribute("Description", "Dieses Grundstück ist noch frei.")
	sign:SetAttribute("ObjectType", "Sign")
	CollectionService:AddTag(sign, SELECTABLE_TAG)
	sign.Parent = static

	model.PrimaryPart = ground
	model:SetAttribute("PlotIndex", index)
	model:SetAttribute("OwnerUserId", 0)
	model:SetAttribute("OwnerName", "")
	model:SetAttribute("CellSize", CELL)
	model:SetAttribute("CafeOrigin", cafeOrigin)
	model:SetAttribute("EntrancePoint", entrance)
	model:SetAttribute("SpawnPoint", spawn)

	local half = GROUND_SIZE / 2 - PCFG.CameraBoundsPadding
	model:SetAttribute("CameraBoundsMin", Vector3.new(center.X - half - GRAVEYARD_WIDTH, cafeOrigin.Y, center.Z - half))
	model:SetAttribute("CameraBoundsMax", Vector3.new(center.X + half, cafeOrigin.Y, center.Z + half))
	model:SetAttribute("CameraFocus", Vector3.new(center.X, cafeOrigin.Y, center.Z))

	model.Parent = plotsFolder

	return {
		index = index,
		model = model,
		center = center,
		cafeOrigin = cafeOrigin,
		owner = nil,
		structure = nil,
	}
end

---------------------------------------------------------------------
-- Café-Struktur: Boden und Wände
---------------------------------------------------------------------
local function buildFloor(origin: CFrame, sizeX: number, sizeZ: number, style: any): Model
	local floor = Instance.new("Model")
	floor.Name = "Floor"
	local height = PCFG.FloorHeight
	for x = 1, sizeX do
		for z = 1, sizeZ do
			local tile = makePart({
				Name = ("Tile_%d_%d"):format(x, z),
				Size = Vector3.new(CELL, height, CELL),
				CFrame = GridUtil.CellCenter(origin, x, z) * CFrame.new(0, -height / 2, 0),
				Color = if (x + z) % 2 == 0 then style.colorA else style.colorB,
				-- glatter Kunststoff spiegelt die tiefe Abendsonne grell in die Kamera -> matt
				Material = if style.material == Enum.Material.SmoothPlastic then Enum.Material.Plastic else style.material,
				CastShadow = false,
				Parent = floor,
			})
			tile:SetAttribute("CellX", x)
			tile:SetAttribute("CellZ", z)
		end
	end
	return floor
end

local function buildWalls(origin: CFrame, sizeX: number, sizeZ: number, style: any): Model
	local walls = Instance.new("Model")
	walls.Name = "Walls"

	local height = BUILD.WallHeight
	local thickness = BUILD.WallThickness
	local windowBottom = 3.5
	local windowTop = 7
	local doorTop = 7.5

	-- Wände sind für Klicks durchlässig (CanQuery = false), damit sie keine Objekte verdecken
	local function wallPart(name: string, size: Vector3, localCFrame: CFrame, color: Color3?, extra: { [string]: any }?): Part
		local props: { [string]: any } = {
			Name = name,
			Size = size,
			CFrame = origin * localCFrame,
			Color = color or style.color,
			Material = style.material,
			CanQuery = false,
			Parent = walls,
		}
		if extra then
			for key, value in extra do
				props[key] = value
			end
		end
		return makePart(props)
	end

	-- Ein Wandstück von yBottom bis yTop in Feld `cellIndex`
	local function segment(alongX: boolean, cellIndex: number, yBottom: number, yTop: number, name: string, color: Color3?, extra: { [string]: any }?, depth: number?)
		local along = (cellIndex - 0.5) * CELL
		local segmentHeight = yTop - yBottom
		local d = depth or thickness
		if alongX then
			return wallPart(name, Vector3.new(CELL, segmentHeight, d), CFrame.new(along, yBottom + segmentHeight / 2, -thickness / 2), color, extra)
		end
		return wallPart(name, Vector3.new(d, segmentHeight, CELL), CFrame.new(-thickness / 2, yBottom + segmentHeight / 2, along), color, extra)
	end

	local function windowSegment(alongX: boolean, cellIndex: number)
		segment(alongX, cellIndex, 0, windowBottom - 0.25, "WallLow")
		segment(alongX, cellIndex, windowBottom, windowTop, "Window", COLORS.Glass, {
			Material = Enum.Material.Glass,
			Transparency = 0.55,
		}, thickness * 0.4)
		segment(alongX, cellIndex, windowTop, height, "WallHigh")
		segment(alongX, cellIndex, windowBottom - 0.25, windowBottom, "Sill", style.trim, nil, thickness + 0.4)
	end

	-- Eckpfosten
	wallPart("Corner", Vector3.new(thickness, height, thickness), CFrame.new(-thickness / 2, height / 2, -thickness / 2))

	-- Rückwand (entlang X)
	for i = 1, sizeX do
		if i % BUILD.WindowEvery == 2 and i < sizeX then
			windowSegment(true, i)
		else
			segment(true, i, 0, height, "Wall")
		end
	end

	-- Linke Wand (entlang Z) mit Tür
	for j = 1, sizeZ do
		if j == BUILD.DoorCellZ then
			local along = (j - 0.5) * CELL
			segment(false, j, doorTop, height, "DoorLintel")
			-- Türrahmen
			for _, side in { -1, 1 } do
				wallPart(
					"DoorFrame",
					Vector3.new(thickness + 0.2, doorTop, 0.4),
					CFrame.new(-thickness / 2, doorTop / 2, along + side * (CELL / 2 - 0.2)),
					style.trim
				)
			end
			-- Schwelle (schließt die Lücke zwischen Boden und Weg)
			wallPart(
				"Threshold",
				Vector3.new(thickness, PCFG.FloorHeight, CELL - 0.8),
				CFrame.new(-thickness / 2, -PCFG.FloorHeight / 2, along),
				style.trim
			)
			-- Offene Tür nach außen geklappt
			wallPart(
				"DoorLeaf",
				Vector3.new(3.0, doorTop - 0.4, 0.25),
				CFrame.new(-thickness - 1.6, (doorTop - 0.4) / 2, along - CELL / 2 + 0.55),
				style.trim,
				{ CanCollide = false, Material = Enum.Material.Wood }
			)
			-- Schild über der Tür (außen)
			local sign = wallPart(
				"DoorSign",
				Vector3.new(0.2, 1.2, 3.2),
				CFrame.new(-thickness - 0.1, doorTop + 1.0, along),
				COLORS.SignBoard,
				{ CanCollide = false, Material = Enum.Material.SmoothPlastic }
			)
			addSurfaceText(sign, Enum.NormalId.Left, "OFFEN", COLORS.SignRoof)
		elseif j % BUILD.WindowEvery == 0 and j < sizeZ then
			windowSegment(false, j)
		else
			segment(false, j, 0, height, "Wall")
		end
	end

	-- Abschlussleisten oben
	wallPart(
		"TrimBack",
		Vector3.new(sizeX * CELL + thickness, 0.4, thickness + 0.4),
		CFrame.new(sizeX * CELL / 2 - thickness / 2, height + 0.2, -thickness / 2),
		style.trim
	)
	wallPart(
		"TrimLeft",
		Vector3.new(thickness + 0.4, 0.4, sizeZ * CELL),
		CFrame.new(-thickness / 2, height + 0.2, sizeZ * CELL / 2),
		style.trim
	)
	-- Fußleisten innen
	wallPart("BaseboardBack", Vector3.new(sizeX * CELL, 0.6, 0.15), CFrame.new(sizeX * CELL / 2, 0.3, 0.075), style.trim, { CanCollide = false })
	local doorStart = (BUILD.DoorCellZ - 1) * CELL
	local doorEnd = BUILD.DoorCellZ * CELL
	if doorStart > 0 then
		wallPart("BaseboardLeftA", Vector3.new(0.15, 0.6, doorStart), CFrame.new(0.075, 0.3, doorStart / 2), style.trim, { CanCollide = false })
	end
	local restLength = sizeZ * CELL - doorEnd
	if restLength > 0 then
		wallPart("BaseboardLeftB", Vector3.new(0.15, 0.6, restLength), CFrame.new(0.075, 0.3, doorEnd + restLength / 2), style.trim, { CanCollide = false })
	end

	-- Seite merken: der Client blendet Wände aus, die zwischen Kamera und Café stehen
	for _, child in walls:GetChildren() do
		if child:IsA("BasePart") then
			local localPosition = origin:PointToObjectSpace(child.Position)
			child:SetAttribute("WallSide", if localPosition.X < 0.2 and localPosition.Z > 0.2 then "Left" else "Back")
		end
	end

	return walls
end

---------------------------------------------------------------------
-- Objekte
---------------------------------------------------------------------
local function createObjectModel(info: PlotInfo, uid: string, object: Types.PlacedObject): Model?
	local item = Furniture.Items[object.id]
	if not item then
		warn(("[PlotService] Unbekanntes Objekt '%s' (%s) wird übersprungen"):format(tostring(object.id), uid))
		return nil
	end
	local model = ModelFactory.Create(object.id)
	if not model then
		return nil
	end
	model.Name = uid
	model:SetAttribute("Uid", uid)
	model:SetAttribute("DisplayName", item.name)
	model:SetAttribute("Description", item.description)
	model:SetAttribute("OwnerUserId", if info.owner then info.owner.UserId else 0)
	model:SetAttribute("GridX", object.x)
	model:SetAttribute("GridZ", object.z)
	model:SetAttribute("Rot", object.rot)
	ModelFactory.PlaceAt(model, info.cafeOrigin, object.id, object.x, object.z, object.rot)
	-- NPCs laufen durch Möbel nicht hindurch-kollidierend (sie folgen dem Grid-Pfad)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CollisionGroup = "Furniture"
		end
	end
	CollectionService:AddTag(model, SELECTABLE_TAG)
	return model
end

local function syncObjects(info: PlotInfo, objectsFolder: Instance, objects: { [string]: Types.PlacedObject })
	-- Entfernte oder geänderte Objekte
	for _, child in objectsFolder:GetChildren() do
		local object = objects[child.Name]
		if not object or child:GetAttribute("ItemId") ~= object.id then
			child:Destroy()
		end
	end
	-- Neue oder verschobene Objekte
	for uid, object in objects do
		local model = objectsFolder:FindFirstChild(uid)
		if model and model:IsA("Model") then
			if model:GetAttribute("GridX") ~= object.x or model:GetAttribute("GridZ") ~= object.z or model:GetAttribute("Rot") ~= object.rot then
				model:SetAttribute("GridX", object.x)
				model:SetAttribute("GridZ", object.z)
				model:SetAttribute("Rot", object.rot)
				ModelFactory.PlaceAt(model, info.cafeOrigin, object.id, object.x, object.z, object.rot)
			end
		else
			local newModel = createObjectModel(info, uid, object)
			if newModel then
				newModel.Parent = objectsFolder
			end
		end
	end
end

---------------------------------------------------------------------
-- Café synchronisieren
---------------------------------------------------------------------
local function clearCafe(info: PlotInfo)
	local cafe = info.model:FindFirstChild("Cafe")
	if cafe then
		cafe:Destroy()
	end
	info.structure = nil
end

local function syncCafe(info: PlotInfo, data: Types.PlayerData)
	local plotData = data.plot
	local sizeX = math.clamp(math.floor(plotData.sizeX), 1, PCFG.MaxCafeSize.X)
	local sizeZ = math.clamp(math.floor(plotData.sizeZ), 1, PCFG.MaxCafeSize.Y)
	local floorStyleId = if Furniture.FloorStyles[plotData.floorStyle] then plotData.floorStyle else Furniture.DefaultFloorStyle
	local wallStyleId = if Furniture.WallStyles[plotData.wallStyle] then plotData.wallStyle else Furniture.DefaultWallStyle

	local model = info.model
	local cafe = model:FindFirstChild("Cafe")
	if not cafe then
		cafe = Instance.new("Model")
		assert(cafe)
		cafe.Name = "Cafe"
		local structureFolder = Instance.new("Folder")
		structureFolder.Name = "Structure"
		structureFolder.Parent = cafe
		local objectsFolder = Instance.new("Folder")
		objectsFolder.Name = "Objects"
		objectsFolder.Parent = cafe
		cafe.Parent = model
		info.structure = nil
	end
	assert(cafe)

	-- Boden/Wände nur neu bauen, wenn sich Größe oder Stil geändert hat
	local state = info.structure
	if not state or state.sizeX ~= sizeX or state.sizeZ ~= sizeZ or state.floorStyle ~= floorStyleId or state.wallStyle ~= wallStyleId then
		local structure = cafe:FindFirstChild("Structure") :: Instance
		structure:ClearAllChildren()
		buildFloor(info.cafeOrigin, sizeX, sizeZ, Furniture.FloorStyles[floorStyleId]).Parent = structure
		buildWalls(info.cafeOrigin, sizeX, sizeZ, Furniture.WallStyles[wallStyleId]).Parent = structure
		info.structure = { sizeX = sizeX, sizeZ = sizeZ, floorStyle = floorStyleId, wallStyle = wallStyleId }

		model:SetAttribute("CafeSizeX", sizeX)
		model:SetAttribute("CafeSizeZ", sizeZ)
		local focus = (info.cafeOrigin * CFrame.new(sizeX * CELL / 2, 0, sizeZ * CELL / 2)).Position
		model:SetAttribute("CameraFocus", focus)
	end

	syncObjects(info, cafe:FindFirstChild("Objects") :: Instance, plotData.objects)
end

---------------------------------------------------------------------
-- Zuweisen / Freigeben
---------------------------------------------------------------------
local function assignPlot(player: Player, data: Types.PlayerData)
	if playerPlots[player] or player.Parent ~= Players then
		return
	end

	local info: PlotInfo? = nil
	for _, candidate in plots do
		if candidate.owner == nil then
			info = candidate
			break
		end
	end
	if not info then
		warn("[PlotService] Kein freies Grundstück für " .. player.Name)
		player:Kick("Dieser Server ist voll. Bitte tritt einem anderen Server bei.")
		return
	end

	info.owner = player
	playerPlots[player] = info

	local model = info.model
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("OwnerName", player.DisplayName)
	setSignText(info, "Café von\n" .. player.DisplayName, ("Dieses Café gehört %s."):format(player.DisplayName))

	syncCafe(info, data)

	-- Ohne Avatar: Streaming soll sich am eigenen Grundstück orientieren
	player.ReplicationFocus = model.PrimaryPart

	-- Erst jetzt setzen: Der Client wartet darauf und liest dann die Kamera-Attribute
	player:SetAttribute("PlotIndex", info.index)
	PlotService.PlotAssigned:Fire(player, model)
end

local function releasePlot(player: Player)
	local info = playerPlots[player]
	if not info then
		return
	end
	playerPlots[player] = nil

	clearCafe(info)
	info.owner = nil

	local model = info.model
	model:SetAttribute("OwnerUserId", 0)
	model:SetAttribute("OwnerName", "")
	model:SetAttribute("CameraFocus", Vector3.new(info.center.X, info.cafeOrigin.Y, info.center.Z))
	setSignText(info, "Grundstück\nzu vermieten", "Dieses Grundstück ist noch frei.")

	PlotService.PlotReleased:Fire(player, model)
end

---------------------------------------------------------------------
-- Öffentliche API
---------------------------------------------------------------------
function PlotService:GetPlotInfo(player: Player): PlotInfo?
	return playerPlots[player]
end

function PlotService:GetPlot(player: Player): Model?
	local info = playerPlots[player]
	return if info then info.model else nil
end

function PlotService:GetCafeOrigin(player: Player): CFrame?
	local info = playerPlots[player]
	return if info then info.cafeOrigin else nil
end

-- Modell eines platzierten Objekts (z. B. für Kochen/Servieren in späteren Phasen)
function PlotService:GetObjectModel(player: Player, uid: string): Model?
	local info = playerPlots[player]
	local cafe = info and info.model:FindFirstChild("Cafe")
	local objects = cafe and cafe:FindFirstChild("Objects")
	local model = objects and objects:FindFirstChild(uid)
	return if model and model:IsA("Model") then model else nil
end

-- Café sofort mit den Daten abgleichen (passiert sonst automatisch bei Änderungen an data.plot)
function PlotService:RebuildCafe(player: Player)
	local info = playerPlots[player]
	local data = DataService:GetData(player)
	if info and data then
		syncCafe(info, data)
	end
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function PlotService:Init()
	-- Kollisionsgruppen: NPCs kollidieren weder miteinander noch mit Möbeln
	for _, group in { "Furniture", "NPC" } do
		pcall(function()
			PhysicsService:RegisterCollisionGroup(group)
		end)
	end
	PhysicsService:CollisionGroupSetCollidable("NPC", "NPC", false)
	PhysicsService:CollisionGroupSetCollidable("NPC", "Furniture", false)

	local existing = Workspace:FindFirstChild("Plots")
	if existing then
		existing:Destroy()
	end
	plotsFolder = Instance.new("Folder")
	plotsFolder.Name = "Plots"
	plotsFolder.Parent = Workspace

	for index = 1, PCFG.MaxPlots do
		table.insert(plots, buildPlot(index))
	end

	DataService.ProfileLoaded:Connect(function(player: Player, data: Types.PlayerData)
		assignPlot(player, data)
	end)
	DataService.Changed:Connect(function(player: Player, key: string)
		if key ~= "plot" then
			return
		end
		local info = playerPlots[player]
		local data = DataService:GetData(player)
		if info and data then
			syncCafe(info, data)
		end
	end)
	Players.PlayerRemoving:Connect(releasePlot)
end

function PlotService:Start() end

return PlotService
]=])

install("ServerScriptService", {"Services"}, "ProgressionService", "ModuleScript", [=[
--!strict
--[[
	ProgressionService  (ModuleScript)
	Pfad: ServerScriptService/Services/ProgressionService

	  - XP vergeben, Level-Aufstiege mit Belohnung (Configs/Levels)
	  - Café-Rating setzen (berechnet vom CustomerService)
	  - Tägliche Belohnung "Stammgast-Bonus" (Configs/Daily)       Remote ClaimDaily
	  - Tutorial-Fortschritt (Configs/Tutorial)                     Remote AdvanceTutorial
	  - Toxin-Destille: erzeugt Toxin über Zeitstempel (auch offline) Remote CollectGenerator
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Levels = require(Shared.Configs.Levels)
local Economy = require(Shared.Configs.Economy)
local Daily = require(Shared.Configs.Daily)
local Tutorial = require(Shared.Configs.Tutorial)
local Furniture = require(Shared.Configs.Furniture)
local NumberFormat = require(Shared.Util.NumberFormat)
local Signal = require(Shared.Util.Signal)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local CurrencyService = require(script.Parent.CurrencyService)

-- Späte Auflösung (BuildService wird nach diesem Modul geladen)
local function BuildService(): any
	return require(script.Parent.BuildService) :: any
end
local function PlotService(): any
	return require(script.Parent.PlotService) :: any
end

local ProgressionService = {}

-- (player, newLevel)
ProgressionService.LevelUp = Signal.new()

---------------------------------------------------------------------
-- XP & Rating
---------------------------------------------------------------------
function ProgressionService:AddXP(player: Player, amount: number, reason: string?): boolean
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 or amount == math.huge then
		warn(("[ProgressionService] Ungültige XP: %s (%s)"):format(tostring(amount), tostring(reason)))
		return false
	end
	local data = DataService:GetData(player)
	if not data then
		return false
	end

	local level = data.level
	local xp = data.xp + math.floor(amount)
	local startLevel = level

	while level < Levels.MaxLevel do
		local needed = Levels.GetXPForNextLevel(level)
		if xp < needed then
			break
		end
		xp -= needed
		level += 1

		local reward = Levels.GetReward(level)
		if reward.cash > 0 then
			CurrencyService:AddCash(player, reward.cash, "levelup")
		end
		if reward.toxin > 0 then
			CurrencyService:AddToxin(player, reward.toxin, "levelup")
		end
		Net.Notify(player, ("Level %d erreicht! +%d Cash, +%d Toxin"):format(level, reward.cash, reward.toxin), "levelup")
		Net.Effect(player, "sound", { name = "LevelUp" })
		ProgressionService.LevelUp:Fire(player, level)
	end

	if level >= Levels.MaxLevel then
		xp = 0
	end

	if level ~= startLevel then
		DataService:Set(player, "level", level)
	end
	DataService:Set(player, "xp", xp)
	return true
end

-- Café-Rating (0..MaxRating, eine Nachkommastelle)
function ProgressionService:SetRating(player: Player, rating: number)
	if type(rating) ~= "number" or rating ~= rating then
		return
	end
	local clamped = math.clamp(math.floor(rating * 10 + 0.5) / 10, 0, Economy.MaxRating)
	local data = DataService:GetData(player)
	if data and data.cafeRating ~= clamped then
		DataService:Set(player, "cafeRating", clamped)
	end
end

---------------------------------------------------------------------
-- Tägliche Belohnung
---------------------------------------------------------------------
local function claimDaily(player: Player): (boolean, string?)
	local data = DataService:GetData(player)
	if not data then
		return false, "Daten nicht geladen"
	end
	local today = Daily.DayNumber(os.time())
	local daily = data.daily
	if daily.lastClaimDay >= today then
		return false, "Heute schon abgeholt – komm morgen wieder!"
	end
	local streak = if daily.lastClaimDay == today - 1 then (daily.streak % #Daily.Rewards) + 1 else 1
	local reward = Daily.Rewards[streak]
	if reward.cash > 0 then
		CurrencyService:AddCash(player, reward.cash, "daily")
	end
	if reward.toxin > 0 then
		CurrencyService:AddToxin(player, reward.toxin, "daily")
	end
	DataService:Set(player, "daily", { lastClaimDay = today, streak = streak })
	local parts = {}
	if reward.cash > 0 then
		table.insert(parts, NumberFormat.Compact(reward.cash) .. " Cash")
	end
	if reward.toxin > 0 then
		table.insert(parts, reward.toxin .. " Toxin")
	end
	return true, ("Stammgast-Bonus Tag %d: +%s"):format(streak, table.concat(parts, ", +"))
end

---------------------------------------------------------------------
-- Tutorial
---------------------------------------------------------------------
-- step = Nummer des Schritts, der gerade abgeschlossen wurde; -1 = Tutorial überspringen
local function advanceTutorial(player: Player, step: any): (boolean, string?)
	local data = DataService:GetData(player)
	if not data or type(step) ~= "number" then
		return false, "Ungültige Anfrage"
	end
	local tutorial = data.tutorial
	if tutorial.completed then
		return true, nil
	end
	if step == -1 then
		DataService:Set(player, "tutorial", { completed = true, step = #Tutorial.Steps + 1 })
		return true, "Tutorial übersprungen"
	end
	if step ~= tutorial.step then
		return false, "Falscher Schritt"
	end
	if step >= #Tutorial.Steps then
		DataService:Set(player, "tutorial", { completed = true, step = step + 1 })
		CurrencyService:AddCash(player, Tutorial.Reward.cash, "tutorial")
		CurrencyService:AddToxin(player, Tutorial.Reward.toxin, "tutorial")
		return true, ("Tutorial geschafft! +%s Cash, +%d Toxin"):format(NumberFormat.Compact(Tutorial.Reward.cash), Tutorial.Reward.toxin)
	end
	DataService:Set(player, "tutorial", { completed = false, step = step + 1, freeInfectUsed = tutorial.freeInfectUsed })
	return true, nil
end

---------------------------------------------------------------------
-- Toxin-Destille
---------------------------------------------------------------------
local function syncGenerators(player: Player)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local changed = false
	for uid, object in data.plot.objects do
		local item = Furniture.Items[object.id]
		if item and item.objectType == "Generator" and not data.generators[uid] then
			data.generators[uid] = { lastCollect = os.time() }
			changed = true
		end
	end
	for uid in data.generators do
		if not data.plot.objects[uid] then
			data.generators[uid] = nil
			changed = true
		end
	end
	if changed then
		DataService:Replicate(player, "generators")
	end
end

local function collectGenerator(player: Player, uid: any): (boolean, string?)
	local data = DataService:GetData(player)
	if not data or type(uid) ~= "string" then
		return false, "Ungültige Anfrage"
	end
	local object = data.plot.objects[uid]
	local item = object and Furniture.Items[object.id]
	local generator = data.generators[uid]
	if not item or item.objectType ~= "Generator" or not generator then
		return false, "Destille nicht gefunden"
	end
	local interval = item.generatorInterval or 7200
	local storage = item.generatorStorage or 6
	local now = os.time()
	local produced = (now - generator.lastCollect) // interval
	if produced < 1 then
		return false, ("Noch nichts da – nächstes Toxin in %s"):format(NumberFormat.Duration(interval - (now - generator.lastCollect)))
	end
	local amount = math.min(produced, storage)
	if produced >= storage then
		generator.lastCollect = now
	else
		generator.lastCollect += amount * interval
	end
	DataService:Replicate(player, "generators")
	CurrencyService:AddToxin(player, amount, "generator")
	local model = PlotService():GetObjectModel(player, uid)
	if model then
		Net.Effect(player, "toxin", { position = model:GetPivot().Position + Vector3.new(0, 5, 0), amount = amount })
	end
	return true, ("+%d Toxin eingesammelt"):format(amount)
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function ProgressionService:Init()
	Net.OnServerInvoke("ClaimDaily", claimDaily, { rate = 1, burst = 2 })
	Net.OnServerInvoke("AdvanceTutorial", advanceTutorial, { rate = 2, burst = 4 })
	Net.OnServerInvoke("CollectGenerator", collectGenerator, { rate = 2, burst = 4 })
	DataService.ProfileLoaded:Connect(function(player: Player)
		syncGenerators(player)
	end)
end

function ProgressionService:Start()
	BuildService().ObjectPlaced:Connect(function(player: Player)
		syncGenerators(player)
	end)
	BuildService().ObjectRemoved:Connect(function(player: Player)
		syncGenerators(player)
	end)
end

return ProgressionService
]=])

install("ServerScriptService", {"Services"}, "QuestService", "ModuleScript", [=[
--!strict
--[[
	QuestService  (ModuleScript)
	Pfad: ServerScriptService/Services/QuestService

	- Tägliche und wöchentliche Aufträge (Configs/Quests): erzeugen, Fortschritt zählen, einsammeln
	- Erfolge (Configs/Achievements): Stufen einsammeln
	- Sammelbuch: gekochte Rezepte und infizierte Berufe merken
	- Statistik: verdientes Cash, infizierte Gäste

	Zählt über GameEvents (andere Services melden Ereignisse) und CurrencyService.Changed (Cash).
	Änderungen werden gesammelt und höchstens einmal pro Sekunde an den Client geschickt.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Quests = require(Shared.Configs.Quests)
local Achievements = require(Shared.Configs.Achievements)
local NumberFormat = require(Shared.Util.NumberFormat)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local CurrencyService = require(script.Parent.CurrencyService)
local GameEvents = require(script.Parent.GameEvents)

-- Cash aus diesen Quellen zählt als "verdient" (Aufträge, Erfolge, Statistik)
local EARN_REASONS: { [string]: boolean } = { serve = true, raid = true }

local QuestService = {}

local dirty: { [Player]: { [string]: boolean } } = {}

local function markDirty(player: Player, key: string)
	local keys = dirty[player]
	if not keys then
		keys = {}
		dirty[player] = keys
	end
	keys[key] = true
end

---------------------------------------------------------------------
-- Aufträge erzeugen
---------------------------------------------------------------------
local function rollList(kind: string, level: number, count: number): { any }
	local pool = {}
	for _, template in Quests.Templates do
		local range = if kind == "weekly" then template.weekly else template.daily
		if range and level >= template.minLevel then
			table.insert(pool, template)
		end
	end
	local list = {}
	while #list < count and #pool > 0 do
		local template = table.remove(pool, math.random(1, #pool))
		local range = (if kind == "weekly" then template.weekly else template.daily) :: { number }
		local goal = math.random(range[1], range[2])
		if template.scaleGoal then
			-- "Verdiene X Cash": Ziel = Vielfaches der Auftrags-Belohnung
			goal = math.floor(goal * Quests.LevelCash(level) / 10 + 0.5) * 10
		end
		table.insert(list, { id = template.id, goal = goal, progress = 0, claimed = false })
	end
	return list
end

-- Neue Aufträge, wenn ein neuer Tag / eine neue Woche begonnen hat
local function refreshQuests(player: Player)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local now = os.time()
	local quests = data.quests
	local changed = false
	local today = Quests.DayNumber(now)
	if quests.day ~= today then
		quests.day = today
		quests.daily = rollList("daily", data.level, Quests.DailyCount)
		changed = true
	end
	local week = Quests.WeekNumber(now)
	if quests.week ~= week then
		quests.week = week
		quests.weekly = rollList("weekly", data.level, Quests.WeeklyCount)
		changed = true
	end
	if changed then
		markDirty(player, "quests")
	end
end

---------------------------------------------------------------------
-- Fortschritt
---------------------------------------------------------------------
local function addProgress(player: Player, event: string, amount: number)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	refreshQuests(player)
	local completedNow = {}
	for _, kind in { "daily", "weekly" } do
		for _, entry in (data.quests :: any)[kind] do
			local template = Quests.GetTemplate(entry.id)
			if template and template.event == event and not entry.claimed and entry.progress < entry.goal then
				entry.progress = math.min(entry.goal, entry.progress + amount)
				markDirty(player, "quests")
				if entry.progress >= entry.goal then
					table.insert(completedNow, template.text:format(NumberFormat.Compact(entry.goal)))
				end
			end
		end
	end
	for _, text in completedNow do
		Net.Notify(player, ("📜 Auftrag erfüllt: %s – jetzt einsammeln!"):format(text), "success")
	end
end

local function onGameEvent(player: Player, event: string, amount: number, info: { [string]: any })
	local data = DataService:GetData(player)
	if not data then
		return
	end
	if event == "cook" and type(info.recipeId) == "string" and not data.collection.recipes[info.recipeId] then
		data.collection.recipes[info.recipeId] = true
		markDirty(player, "collection")
	elseif event == "infect" then
		data.stats.infected += 1
		markDirty(player, "stats")
		if type(info.profession) == "string" and not data.collection.professions[info.profession] then
			data.collection.professions[info.profession] = true
			markDirty(player, "collection")
		end
	elseif event == "vip" then
		data.stats.vipServed += 1
		markDirty(player, "stats")
	elseif event == "wish" then
		data.stats.wishesFulfilled += 1
		markDirty(player, "stats")
	end
	addProgress(player, event, amount)
end

---------------------------------------------------------------------
-- Einsammeln
---------------------------------------------------------------------
local function claimQuest(player: Player, kind: any, index: any): (boolean, string?)
	local data = DataService:GetData(player)
	if not data or (kind ~= "daily" and kind ~= "weekly") or type(index) ~= "number" then
		return false, "Ungültige Anfrage"
	end
	refreshQuests(player)
	local entry = (data.quests :: any)[kind][index]
	if not entry then
		return false, "Auftrag nicht gefunden"
	end
	if entry.claimed then
		return false, "Schon eingesammelt"
	end
	if entry.progress < entry.goal then
		return false, "Noch nicht erfüllt"
	end
	entry.claimed = true
	local reward = Quests.Reward(kind, data.level)
	CurrencyService:AddCash(player, reward.cash, "quest")
	CurrencyService:AddToxin(player, reward.toxin, "quest")
	DataService:Replicate(player, "quests")
	return true, ("Auftrag erledigt! +%s Cash, +%d Toxin"):format(NumberFormat.Compact(reward.cash), reward.toxin)
end

local function claimAchievement(player: Player, id: any): (boolean, string?)
	local data = DataService:GetData(player)
	if not data or type(id) ~= "string" then
		return false, "Ungültige Anfrage"
	end
	local achievement = Achievements.Get(id)
	if not achievement then
		return false, "Unbekannter Erfolg"
	end
	local claimed, reached = Achievements.Status(achievement, data)
	if reached <= claimed then
		return false, "Noch nicht erreicht"
	end
	local tier = claimed + 1
	local reward = Achievements.TierRewards[tier]
	data.achievements[id] = tier
	DataService:Replicate(player, "achievements")
	CurrencyService:AddCash(player, reward.cash, "achievement")
	CurrencyService:AddToxin(player, reward.toxin, "achievement")
	Net.Effect(player, "sound", { name = "LevelUp" })
	return true, ("%s %s – %s! +%s Cash, +%d Toxin"):format(
		Achievements.TierIcons[tier],
		achievement.name,
		Achievements.TierNames[tier],
		NumberFormat.Compact(reward.cash),
		reward.toxin
	)
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function QuestService:Init()
	Net.OnServerInvoke("ClaimQuest", claimQuest, { rate = 3, burst = 6 })
	Net.OnServerInvoke("ClaimAchievement", claimAchievement, { rate = 3, burst = 6 })

	GameEvents.Fired:Connect(onGameEvent)

	CurrencyService.Changed:Connect(function(player: Player, currency: string, _newValue: number, delta: number, reason: string?)
		if currency ~= "cash" or delta <= 0 or not reason or not EARN_REASONS[reason] then
			return
		end
		local data = DataService:GetData(player)
		if not data then
			return
		end
		data.stats.cashEarned += delta
		markDirty(player, "stats")
		addProgress(player, "earn", delta)
	end)

	DataService.ProfileLoaded:Connect(function(player: Player)
		refreshQuests(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		dirty[player] = nil
	end)
end

function QuestService:Start()
	-- Gesammelte Änderungen senden + Tageswechsel prüfen
	task.spawn(function()
		local sinceRefresh = 0
		while true do
			task.wait(1)
			sinceRefresh += 1
			if sinceRefresh >= 30 then
				sinceRefresh = 0
				for _, player in Players:GetPlayers() do
					refreshQuests(player)
				end
			end
			for player, keys in dirty do
				dirty[player] = nil
				if player.Parent == Players then
					for key in keys do
						DataService:Replicate(player, key)
					end
				end
			end
		end
	end)
end

return QuestService
]=])

install("ServerScriptService", {"Services"}, "RaidService", "ModuleScript", [=[
--!strict
--[[
	RaidService  (ModuleScript)
	Pfad: ServerScriptService/Services/RaidService

	Überfälle auf NPC-Cafés (Configs/Raids). Der Kampf wird komplett auf dem Server berechnet;
	der Client bekommt das Ergebnis samt Ereignisliste und spielt es nur als Szene ab.

	StartRaid(raidId, { zombieId, ... }) -> (ok, text, result)
	result = {
	  win, raidId,
	  team    = { { id, name, energy, maxEnergy, energyEnd, attack, appearance } },
	  enemies = { { id, name, hp, attack, boss, appearance } },
	  events  = { { round, attacker, target, damage, ko } },
	  loot    = { cash, toxin, dishes = { recipeId, ... }, unlocked = recipeId? }
	}
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Raids = require(Shared.Configs.Raids)
local Recipes = require(Shared.Configs.Recipes)
local ZombieStats = require(Shared.Configs.ZombieStats)
local NumberFormat = require(Shared.Util.NumberFormat)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local GameEvents = require(script.Parent.GameEvents)
local CurrencyService = require(script.Parent.CurrencyService)
local ProgressionService = require(script.Parent.ProgressionService)
local CookingService = require(script.Parent.CookingService)
local ZombieService = require(script.Parent.ZombieService)

local RaidService = {}

local function roll(attack: number): number
	return math.max(1, math.floor(attack * Raids.DamagePerAttack * (0.8 + math.random() * 0.4)))
end

local function simulate(team: { any }, enemies: { any }): (boolean, { any })
	local events = {}
	for round = 1, Raids.MaxRounds do
		-- Zombies greifen an
		for _, member in team do
			if member.energyEnd > 0 then
				local target = nil
				for _, enemy in enemies do
					if enemy.hpLeft > 0 and not enemy.boss then
						target = enemy
						break
					end
				end
				if not target then
					for _, enemy in enemies do
						if enemy.hpLeft > 0 then
							target = enemy
							break
						end
					end
				end
				if not target then
					return true, events
				end
				local damage = roll(member.attack)
				target.hpLeft = math.max(0, target.hpLeft - damage)
				table.insert(events, { round = round, attacker = member.id, target = target.id, damage = damage, ko = target.hpLeft <= 0 })
			end
		end
		local bossAlive = false
		for _, enemy in enemies do
			if enemy.boss and enemy.hpLeft > 0 then
				bossAlive = true
			end
		end
		if not bossAlive then
			return true, events
		end
		-- Gegner schlagen zurück
		for _, enemy in enemies do
			if enemy.hpLeft > 0 then
				local alive = {}
				for _, member in team do
					if member.energyEnd > 0 then
						table.insert(alive, member)
					end
				end
				if #alive == 0 then
					return false, events
				end
				local target = alive[math.random(1, #alive)]
				local damage = roll(enemy.attack)
				target.energyEnd = math.max(0, target.energyEnd - damage)
				table.insert(events, { round = round, attacker = enemy.id, target = target.id, damage = damage, ko = target.energyEnd <= 0 })
			end
		end
	end
	return false, events
end

local function startRaid(player: Player, raidId: any, zids: any): (boolean, string?, any)
	if type(raidId) ~= "string" or type(zids) ~= "table" then
		return false, "Ungültige Anfrage", nil
	end
	local raid = Raids.Get(raidId)
	local data = DataService:GetData(player)
	if not raid or not data then
		return false, "Unbekanntes Café", nil
	end
	if data.level < raid.level then
		return false, ("Ab Level %d"):format(raid.level), nil
	end
	local now = os.time()
	local record = data.raids[raidId] or { cooldownUntil = 0, wins = 0 }
	if record.cooldownUntil > now then
		return false, ("Das Café erholt sich noch: %s"):format(NumberFormat.Duration(record.cooldownUntil - now)), nil
	end
	if #zids < 1 or #zids > raid.slots then
		return false, ("Wähle 1 bis %d Zombies"):format(raid.slots), nil
	end

	local team = {}
	local seen = {}
	for _, zid in zids do
		if type(zid) ~= "string" or seen[zid] then
			return false, "Ungültiges Team", nil
		end
		seen[zid] = true
		local zombie = data.zombies[zid]
		if not zombie then
			return false, "Zombie nicht gefunden", nil
		end
		if zombie.energy <= 0 then
			return false, ("%s ist erschöpft"):format(zombie.name), nil
		end
		table.insert(team, {
			id = zid,
			name = zombie.name,
			energy = math.floor(zombie.energy),
			energyEnd = math.floor(zombie.energy),
			maxEnergy = zombie.maxEnergy,
			-- Berufs-Fähigkeit: stärker bei Überfällen (Polizist, Ninja)
			attack = math.floor(zombie.attack * (1 + ZombieStats.PerkValue(zombie, "raidAttack")) + 0.5),
			appearance = ZombieService:GetAppearance(zombie),
		})
	end

	local enemies = {}
	for index = 1, raid.defender.count do
		table.insert(enemies, {
			id = "e" .. index,
			name = raid.defender.name,
			hp = raid.defender.hp,
			hpLeft = raid.defender.hp,
			attack = raid.defender.attack,
			boss = false,
			appearance = {
				skin = ZombieStats.SkinColors[(index % #ZombieStats.SkinColors) + 1],
				shirt = raid.defender.shirt,
				pants = raid.defender.pants,
				hat = raid.defender.hat,
				zombie = false,
			},
		})
	end
	table.insert(enemies, {
		id = "boss",
		name = raid.boss.name,
		hp = raid.boss.hp,
		hpLeft = raid.boss.hp,
		attack = raid.boss.attack,
		boss = true,
		appearance = {
			skin = ZombieStats.SkinColors[2],
			shirt = raid.boss.shirt,
			pants = raid.boss.pants,
			hat = raid.boss.hat,
			zombie = false,
			scale = raid.boss.scale or 1.25,
		},
	})

	local win, events = simulate(team, enemies)

	-- Energy übernehmen
	for _, member in team do
		local zombie = data.zombies[member.id]
		if zombie then
			zombie.energy = member.energyEnd
		end
	end
	DataService:Replicate(player, "zombies")
	for _, member in team do
		ZombieService:RefreshZombie(player, member.id)
	end

	local loot = { cash = 0, toxin = 0, dishes = {}, unlocked = nil :: string? }
	if win then
		loot.cash = raid.rewards.cash
		loot.toxin = raid.rewards.toxin
		CurrencyService:AddCash(player, loot.cash, "raid")
		CurrencyService:AddToxin(player, loot.toxin, "raid")
		for _, entry in raid.loot do
			if Recipes.List[entry.recipe] and math.random() < entry.chance then
				table.insert(loot.dishes, entry.recipe)
				CookingService:AddToFridge(player, entry.recipe, 1)
			end
		end
		local recipe = raid.unlockRecipe and Recipes.List[raid.unlockRecipe]
		if recipe and not data.unlockedRecipes[recipe.id] and math.random() < raid.unlockChance then
			DataService:Update(player, "unlockedRecipes", function(unlocked)
				unlocked[recipe.id] = true
				return unlocked
			end)
			loot.unlocked = recipe.id
		end
		ProgressionService:AddXP(player, 20 + raid.level * 5, "raid")
		DataService:Update(player, "stats", function(stats)
			stats.raidsWon += 1
			return stats
		end)
		GameEvents.Fire(player, "raidWin", 1, { raidId = raid.id })
		record.wins += 1
		record.cooldownUntil = now + raid.cooldown
	else
		record.cooldownUntil = now + math.floor(raid.cooldown * Raids.LossCooldownFactor)
	end
	DataService:Update(player, "raids", function(raids)
		raids[raidId] = record
		return raids
	end)

	for _, enemy in enemies do
		enemy.hpLeft = nil
	end
	local result = {
		win = win,
		raidId = raidId,
		team = team,
		enemies = enemies,
		events = events,
		loot = loot,
	}
	local message = if win
		then ("Überfall auf %s geglückt!"):format(raid.name)
		else ("Deine Zombies wurden aus %s geworfen..."):format(raid.name)
	return true, message, result
end

function RaidService:Init()
	Net.OnServerInvoke("StartRaid", startRaid, { rate = 1, burst = 2 })
end

function RaidService:Start() end

return RaidService
]=])

install("ServerScriptService", {"Services"}, "ShopService", "ModuleScript", [=[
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
]=])

if type(recording) == "string" then
	pcall(function()
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end)
end
print(("[Installer] Teil 7/17 fertig: %d Skripte installiert, %d Fehler"):format(installed, failed))
