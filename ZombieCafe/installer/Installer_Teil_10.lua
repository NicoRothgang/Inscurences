--[[
	Zombie-Café – Installer Teil 10 von 17
	Erzeugt von tools/build_installer.py – nicht von Hand bearbeiten.

	So geht's:
	  1. Roblox Studio: Reiter "Ansicht" (View) -> "Befehlsleiste" (Command Bar) einblenden
	  2. Den GESAMTEN Inhalt dieser Datei in die Befehlsleiste einfügen und Enter drücken
	  3. Im Output erscheint "[Installer] Teil 10/17 fertig"
	  4. Mit dem nächsten Teil weitermachen (Reihenfolge ist egal, aber alle Teile ausführen)

	Bestehende Skripte gleichen Namens werden ÜBERSCHRIEBEN.
	Enthaltene Skripte: ZombieService, ClientMain, BuildController
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")
local _, recording = pcall(function()
	return ChangeHistoryService:TryBeginRecording("ZombieCafe Installer Teil 10")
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

install("ServerScriptService", {"Services"}, "ZombieService", "ModuleScript", [=[
--!strict
--[[
	ZombieService  (ModuleScript)
	Pfad: ServerScriptService/Services/ZombieService

	Zombie-Mitarbeiter:
	  - Daten: data.zombies[zid] (Werte, Energy, Rolle, Hut)
	  - Figuren im Café mit einfachem Verhalten ("Brain") je Rolle:
	      Koch     läuft zum Herd, wenn ein Kochvorgang startet (Energy -EnergyCostCook)
	      Kellner  holt Portionen von der Theke und bringt sie Gästen (Energy -EnergyCostServe)
	      Ruhe     legt sich in die Lounge (Sargbett/Sofa) und erholt sich (auch offline)
	  - Erschöpft (Energy 0) arbeiten Zombies weiter, greifen aber mit OverworkAttackChance Gäste an.
	  - Infizieren (Gast -> Zombie, kostet Toxin), Auffüllen mit Toxin, Umbenennen (gefiltert),
	    Hüte, Entlassen, Grabsteine (Ruhestein, Kraftgrab, Frostgrab)

	Zombie-Attribute am Modell: Kind = "Zombie", ZombieId, DisplayName, Description, Role,
	Energy01 (0..1), CarryIcon, CarryRecipe, Pose, Tag "Selectable"
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage.Shared
local ZombieStats = require(Shared.Configs.ZombieStats)
local Furniture = require(Shared.Configs.Furniture)
local Recipes = require(Shared.Configs.Recipes)
local NumberFormat = require(Shared.Util.NumberFormat)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local CurrencyService = require(script.Parent.CurrencyService)
local PlotService = require(script.Parent.PlotService)
local NPCService = require(script.Parent.NPCService)
local CustomerService = require(script.Parent.CustomerService)
local GameEvents = require(script.Parent.GameEvents)
local GameConfig = require(Shared.Configs.GameConfig)
local MonetizationService = require(script.Parent.MonetizationService)
local Monetization = require(Shared.Configs.Monetization)

type NPC = NPCService.NPC
type Cell = { x: number, z: number }

type ZState = {
	zid: string,
	player: Player,
	npc: NPC?,
	generation: number,
	busy: boolean,
	atIdle: boolean,
	cookQueue: { string },
	carryQueue: { string }, -- Herde, deren fertiges Essen der Koch zur Theke tragen soll
	idleStove: string?, -- Koch ohne Aufgabe wartet vor diesem Herd
	restSpot: string?,
	onLounge: boolean,
	nextWander: number,
	inGrave: boolean, -- liegt gerade im Grab (für die Erholung)
	wakeAt: number?, -- nach dem Einloggen: bis dahin im Grab weiterschlafen (os.clock)
	graveSlot: number?, -- liegt im Grab (oder ist auf dem Weg dorthin) -> erst zurück zum Café laufen
}

type PState = {
	zombies: { [string]: ZState },
	reservedRest: { [string]: string },
	running: boolean,
	graveSignature: string?,
}

local ZombieService = {}

local states: { [Player]: PState } = {}
local offlineFor: { [Player]: number } = {} -- Sekunden offline beim letzten Einloggen (für die Schlaf-Ankunft)
local startBrain: (PState, ZState) -> ()

local ROLE_NAMES = { Cook = "Koch", Waiter = "Kellner", Rest = "Ruhe" }

---------------------------------------------------------------------
-- Daten-Hilfen
---------------------------------------------------------------------
local function getZombie(player: Player, zid: any): any
	if type(zid) ~= "string" then
		return nil
	end
	local data = DataService:GetData(player)
	return data and data.zombies[zid]
end

local function countZombies(data: any): number
	local count = 0
	for _ in data.zombies do
		count += 1
	end
	return count
end

local function loungeCapacity(data: any): number
	local capacity = 0
	for _, object in data.plot.objects do
		local item = Furniture.Items[object.id]
		if item and item.loungeCapacity then
			capacity += item.loungeCapacity
		end
	end
	return capacity
end

function ZombieService:GetMaxZombies(player: Player): number
	local data = DataService:GetData(player)
	if not data then
		return 0
	end
	local passSlots = if MonetizationService:HasPass(player, "extraSlots") then Monetization.ExtraZombieSlots else 0
	return ZombieStats.GetMaxZombies(data.level, loungeCapacity(data)) + passSlots
end

local function appearanceFor(zombie: any): any
	local profession = ZombieStats.GetProfession(zombie.profession) or ZombieStats.Professions[1]
	local special = zombie.special and ZombieStats.Specials[zombie.special]
	if special then
		return {
			skin = special.skin,
			shirt = special.shirt,
			pants = special.pants,
			hat = if zombie.hat == "Profession" then special.hat else zombie.hat,
			zombie = true,
			scale = special.scale,
		}
	end
	local humanSkin = ZombieStats.SkinColors[zombie.skin or 1] or ZombieStats.SkinColors[1]
	local grey = Color3.fromRGB(120, 120, 110)
	return {
		skin = ZombieStats.ZombieSkin:Lerp(humanSkin, 0.2),
		shirt = profession.shirt:Lerp(grey, 0.3),
		pants = profession.pants:Lerp(grey, 0.3),
		hair = Color3.fromRGB(70, 80, 60),
		hat = if zombie.hat == "Profession" then profession.hat else zombie.hat,
		zombie = true,
		profession = profession.id,
		professionHat = zombie.hat == "Profession",
	}
end

local function describe(zombie: any): string
	local level = zombie.level or 1
	local skill = ZombieStats.SkillName(level)
	return ("Lv %d%s · %s · ⚡ %d/%d · 💰 %d · 👟 %d · 💪 %d"):format(
		level,
		if skill then " " .. skill else "",
		(ROLE_NAMES :: any)[zombie.role] or zombie.role,
		math.floor(zombie.energy),
		zombie.maxEnergy,
		zombie.tip,
		zombie.speed,
		zombie.attack
	)
end

local function updateAttributes(zs: ZState)
	local npc = zs.npc
	local zombie = getZombie(zs.player, zs.zid)
	if not npc or not npc.alive or not zombie then
		return
	end
	local model = npc.model
	local special = zombie.special and ZombieStats.Specials[zombie.special]
	model:SetAttribute("ZombieId", zs.zid)
	model:SetAttribute("DisplayName", (if special then special.icon .. " " else "🧟 ") .. zombie.name)
	model:SetAttribute("Description", describe(zombie))
	model:SetAttribute("Role", zombie.role)
	model:SetAttribute("Energy01", math.clamp(zombie.energy / math.max(1, zombie.maxEnergy), 0, 1))
	model:SetAttribute("ZombieLevel", zombie.level or 1)
end

-- Erfahrung für einen Zombie. Aufstieg: +1 auf einen Wert, +5 % Max-Energy, ab Lv 5/10 Fähigkeit.
-- Repliziert nur bei einem Aufstieg (Energie-Änderungen replizieren ohnehin kurz danach).
local function addZombieXP(player: Player, zid: string, amount: number)
	local zombie = getZombie(player, zid)
	if not zombie then
		return
	end
	local level = zombie.level or 1
	if level >= ZombieStats.MaxLevel then
		return
	end
	-- Berufs-Fähigkeit: lernt schneller (Student)
	zombie.xp = (zombie.xp or 0) + amount * (1 + ZombieStats.PerkValue(zombie, "zombieXP"))
	local leveled = false
	while level < ZombieStats.MaxLevel and zombie.xp >= ZombieStats.XPForNextLevel(level) do
		zombie.xp -= ZombieStats.XPForNextLevel(level)
		level += 1
		leveled = true
		local options = {}
		for _, stat in { "tip", "speed", "attack" } do
			if zombie[stat] < ZombieStats.StatMax then
				table.insert(options, stat)
			end
		end
		if #options > 0 then
			local stat = options[math.random(1, #options)]
			zombie[stat] += 1
		end
		zombie.maxEnergy = math.min(ZombieStats.EnergyMax, math.floor(zombie.maxEnergy * 1.05 + 0.5))
		local skill = ZombieStats.SkillName(level)
		if skill and (level == 5 or level == ZombieStats.MaxLevel) then
			Net.Notify(player, ("🎓 %s ist jetzt Level %d: %s! (+%d %% %s)"):format(
				zombie.name,
				level,
				skill,
				math.floor(ZombieStats.SkillBonus(level) * 100 + 0.5),
				if zombie.role == "Cook" then "Portionen beim Kochen" else "Trinkgeld beim Servieren"
			), "levelup")
		else
			Net.Notify(player, ("⬆️ %s ist jetzt Level %d!"):format(zombie.name, level), "success")
		end
	end
	zombie.level = level
	if level >= ZombieStats.MaxLevel then
		zombie.xp = 0
	end
	if leveled then
		DataService:Replicate(player, "zombies")
		local pstate = states[player]
		local zs = pstate and pstate.zombies[zid]
		if zs then
			updateAttributes(zs)
		end
	end
end

-- Energy verbrauchen. Rückgabe: true, wenn der Zombie schon vorher erschöpft war
local function spendEnergy(player: Player, zid: string, amount: number): boolean
	local zombie = getZombie(player, zid)
	if not zombie then
		return false
	end
	local wasExhausted = zombie.energy <= 0
	-- Berufs-Fähigkeit: weniger Energie (Bauarbeiter, Astronautin)
	amount *= 1 - ZombieStats.PerkValue(zombie, "energySaver")
	zombie.energy = math.max(0, zombie.energy - amount)
	DataService:Replicate(player, "zombies")
	local pstate = states[player]
	local zs = pstate and pstate.zombies[zid]
	if zs then
		updateAttributes(zs)
	end
	return wasExhausted
end

---------------------------------------------------------------------
-- Figuren
---------------------------------------------------------------------
local function releaseRest(pstate: PState, zs: ZState)
	if zs.restSpot and pstate.reservedRest[zs.restSpot] == zs.zid then
		pstate.reservedRest[zs.restSpot] = nil
	end
	zs.restSpot = nil
	zs.onLounge = false
	zs.inGrave = false
end

local function despawnZombie(pstate: PState, zs: ZState)
	zs.generation += 1
	releaseRest(pstate, zs)
	if zs.npc then
		NPCService:Despawn(zs.npc)
		zs.npc = nil
	end
	pstate.zombies[zs.zid] = nil
end

local function spawnZombie(player: Player, pstate: PState, zid: string, cframe: CFrame?): ZState?
	local zombie = getZombie(player, zid)
	if not zombie then
		return nil
	end
	local spawnCFrame = cframe
	if not spawnCFrame then
		local cell = NPCService:RandomFreeCell(player) or NPCService:DoorCell()
		local position = NPCService:CellToWorld(player, cell.x, cell.z)
		spawnCFrame = CFrame.new(position + Vector3.new(0, 3, 0))
	end
	local npc = NPCService:Spawn(player, "Z_" .. zid, "Zombie", appearanceFor(zombie), spawnCFrame :: CFrame)
	if not npc then
		return nil
	end
	local zs: ZState = {
		zid = zid,
		player = player,
		npc = npc,
		generation = 0,
		busy = false,
		atIdle = false,
		cookQueue = {},
		carryQueue = {},
		idleStove = nil,
		restSpot = nil,
		onLounge = false,
		nextWander = 0,
		inGrave = false,
		graveSlot = nil,
		wakeAt = nil,
	}
	pstate.zombies[zid] = zs
	CollectionService:AddTag(npc.model, "Selectable")
	updateAttributes(zs)
	startBrain(pstate, zs)
	return zs
end

-- Aussehen neu anwenden (z. B. neuer Hut)
local function refreshAppearance(player: Player, zid: string)
	local pstate = states[player]
	local zs = pstate and pstate.zombies[zid]
	local zombie = getZombie(player, zid)
	if not zs or not zs.npc or not zombie then
		return
	end
	local npc = zs.npc :: NPC
	local anchored = npc.root.Anchored
	npc.root.Anchored = true
	local pivot = npc.model:GetPivot()
	require(Shared.Models.RigBuilder).Apply(npc.model, appearanceFor(zombie))
	for _, descendant in npc.model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CollisionGroup = "NPC"
		end
	end
	npc.model:PivotTo(pivot)
	npc.root.Anchored = anchored
	updateAttributes(zs)
end

---------------------------------------------------------------------
-- Verhalten
---------------------------------------------------------------------
-- Café geschlossen (Pause)? Dann ruhen alle Zombies, egal welche Rolle sie haben
local function cafeClosed(player: Player): boolean
	local data = DataService:GetData(player)
	return data ~= nil and data.settings ~= nil and data.settings.cafeClosed == true
end

-- Rolle, nach der sich der Zombie gerade verhält
local function activeRole(player: Player, zombie: any): string
	return if cafeClosed(player) then "Rest" else zombie.role
end

local function walkSpeedFor(zombie: any): number
	-- Berufs-Fähigkeit: schneller laufen (Postbote, Sportlerin, Skaterin)
	local speed = ZombieStats.WalkSpeed(zombie.speed, true) * (1 + ZombieStats.PerkValue(zombie, "walkSpeed"))
	return if zombie.energy <= 0 then speed * 0.6 else speed
end

local function goIdle(zs: ZState, pose: string?)
	local npc = zs.npc
	local zombie = getZombie(zs.player, zs.zid)
	if not npc or not zombie then
		return
	end
	local pstate = states[zs.player]
	if zs.onLounge and pstate then
		releaseRest(pstate, zs)
	end
	-- Ohne Aufgabe ab und zu durch den Raum schlurfen (nicht beim Dösen oder ohne Energie)
	local wander = pose == nil and zombie.energy > 0 and os.clock() >= zs.nextWander
	if zs.atIdle and not wander then
		local wanted = pose or (if zombie.energy <= 0 then "Tired" else "Idle")
		if npc.model:GetAttribute("Pose") ~= wanted then
			NPCService:SetPose(npc, wanted)
		end
		return
	end
	local cell = NPCService:RandomFreeCell(zs.player)
	if cell then
		local speed = walkSpeedFor(zombie)
		NPCService:WalkToCell(npc, cell, if zs.atIdle then speed * 0.6 else speed)
	end
	zs.nextWander = os.clock() + 5 + math.random() * 7
	if npc.alive then
		-- In den Raum schauen statt auf die Wand
		local _, sizeX, sizeZ = NPCService:GetGrid(zs.player)
		local center = NPCService:CellToWorld(zs.player, math.max(1, sizeX // 2), math.max(1, sizeZ // 2))
		NPCService:StandAt(npc, npc.root.Position - Vector3.new(0, 3 * npc.model:GetScale(), 0), center)
		NPCService:SetPose(npc, pose or (if zombie.energy <= 0 then "Tired" else "Idle"))
	end
	zs.atIdle = true
end

local function faceObject(npc: NPC, player: Player, uid: string)
	local model = PlotService:GetObjectModel(player, uid)
	if model then
		local floor = npc.root.Position - Vector3.new(0, 3 * npc.model:GetScale(), 0)
		NPCService:StandAt(npc, floor, model:GetPivot().Position)
	end
end

local function doCook(zs: ZState, stoveUid: string)
	local npc = zs.npc
	local zombie = getZombie(zs.player, zs.zid)
	if not npc or not zombie then
		return
	end
	zs.atIdle = false
	local pstate = states[zs.player]
	if pstate then
		releaseRest(pstate, zs)
	end
	local cell = NPCService:FindApproachCell(zs.player, stoveUid, nil)
	if cell then
		NPCService:WalkToCell(npc, cell, walkSpeedFor(zombie))
		if npc.alive then
			faceObject(npc, zs.player, stoveUid)
			NPCService:SetPose(npc, "Cook")
			task.wait(3)
		end
	end
	if npc.alive then
		NPCService:SetPose(npc, "Idle")
	end
	-- danach vor diesem Herd warten, bis das Essen fertig ist
	zs.idleStove = stoveUid
	zs.atIdle = true
end

-- Koch ohne Aufgabe: wartet vor einem Herd (jeder Koch an einem anderen, solange es reicht)
local function goCookIdle(zs: ZState)
	local npc = zs.npc
	local zombie = getZombie(zs.player, zs.zid)
	local data = DataService:GetData(zs.player)
	local pstate = states[zs.player]
	if not npc or not zombie or not data or not pstate then
		return
	end
	-- Herde, auf denen gerade etwas kocht (oder fertig wartet), das am frühesten fertige zuerst
	local CookingUtil = require(Shared.Util.CookingUtil)
	local now = os.time()
	local active: { { uid: string, remaining: number } } = {}
	for uid, stove in data.stoves do
		local object = data.plot.objects[uid]
		if object and stove.recipeId then
			local status = CookingUtil.GetStatus(stove, object.id, now)
			if status.state == "Cooking" or status.state == "Paused" or status.state == "Ready" then
				table.insert(active, { uid = uid, remaining = status.remaining })
			end
		end
	end
	-- nichts zu tun: ganz normal durchs Café schlurfen
	if #active == 0 then
		zs.idleStove = nil
		goIdle(zs, nil)
		return
	end
	table.sort(active, function(a, b)
		if a.remaining ~= b.remaining then
			return a.remaining < b.remaining
		end
		return a.uid < b.uid
	end)
	-- mehrere Köche verteilen sich auf die laufenden Herde (Reihenfolge nach Zombie-Id)
	local cooks = {}
	for zid, other in data.zombies do
		if other.role == "Cook" then
			table.insert(cooks, zid)
		end
	end
	table.sort(cooks)
	local index = table.find(cooks, zs.zid) or 1
	-- bleibt an "seinem" Herd, solange der noch läuft; sonst nimmt er den nächsten laufenden
	local stoveUid = active[((index - 1) % #active) + 1].uid
	for _, entry in active do
		if entry.uid == zs.idleStove then
			stoveUid = entry.uid
			break
		end
	end
	if zs.atIdle and zs.idleStove == stoveUid then
		local wanted = if zombie.energy <= 0 then "Tired" else "Idle"
		if npc.model:GetAttribute("Pose") ~= wanted then
			NPCService:SetPose(npc, wanted)
		end
		return
	end
	if zs.onLounge then
		releaseRest(pstate, zs)
	end
	local cell = NPCService:FindApproachCell(zs.player, stoveUid, nil)
	if cell then
		NPCService:WalkToCell(npc, cell, walkSpeedFor(zombie))
	end
	if npc.alive then
		faceObject(npc, zs.player, stoveUid)
		NPCService:SetPose(npc, if zombie.energy <= 0 then "Tired" else "Idle")
	end
	zs.idleStove = stoveUid
	zs.atIdle = true
end

-- Spätes Laden (CookingService braucht ZombieService selbst)
local function CookingService(): any
	return require(script.Parent.CookingService)
end

-- Koch holt fertiges Essen vom Herd und trägt es zur Theke (wie ein Kellner mit Tablett)
local function doCarry(zs: ZState, stoveUid: string)
	local npc = zs.npc
	local zombie = getZombie(zs.player, zs.zid)
	local player = zs.player
	if not npc or not zombie then
		CookingService():FinishCarry(player, stoveUid)
		return
	end
	zs.atIdle = false
	zs.busy = true
	local pstate = states[player]
	if pstate then
		releaseRest(pstate, zs)
	end
	local speed = walkSpeedFor(zombie)
	-- 1. zum Herd
	local stoveCell = NPCService:FindApproachCell(player, stoveUid, nil)
	if stoveCell then
		NPCService:WalkToCell(npc, stoveCell, speed)
		if npc.alive then
			faceObject(npc, player, stoveUid)
			task.wait(0.4)
		end
	end
	-- 2. Essen aufnehmen
	local recipeId = CookingService():GetStoveRecipe(player, stoveUid)
	local recipe = recipeId and Recipes.List[recipeId]
	local stoveModel = PlotService:GetObjectModel(player, stoveUid)
	if npc.alive and recipe then
		npc.model:SetAttribute("CarryIcon", recipe.icon)
		npc.model:SetAttribute("CarryRecipe", recipeId)
		-- Herd-Anzeige "Fertig" ausblenden, der Koch hat es ja schon in der Hand
		if stoveModel then
			stoveModel:SetAttribute("Carrying", true)
		end
		-- 3. zur Theke mit Platz (sonst zur nächsten Theke)
		local counterUid = CookingService():CounterFor(player, stoveUid)
		local counterCell = counterUid and NPCService:FindApproachCell(player, counterUid, nil)
		if counterCell then
			NPCService:WalkToCell(npc, counterCell, speed)
			if npc.alive and counterUid then
				faceObject(npc, player, counterUid)
			end
		end
	end
	-- 4. abstellen (auch wenn der Weg gescheitert ist – das Essen geht nicht verloren)
	local ok, err = pcall(function()
		CookingService():FinishCarry(player, stoveUid)
	end)
	if not ok then
		warn("[ZombieService] Abstellen: " .. tostring(err))
	end
	if stoveModel then
		stoveModel:SetAttribute("Carrying", nil)
	end
	if npc.alive then
		npc.model:SetAttribute("CarryIcon", nil)
		npc.model:SetAttribute("CarryRecipe", nil)
	end
	zs.idleStove = stoveUid
	zs.busy = false
end

-- Vom CookingService: fertiges Essen soll zur Theke. Nimmt einen Koch (am wenigsten zu tun).
-- Rückgabe false = kein Koch da (dann stellt der CookingService es sofort ab)
function ZombieService:AssignCarry(player: Player, stoveUid: string): boolean
	local data = DataService:GetData(player)
	local pstate = states[player]
	if not data or not pstate then
		return false
	end
	local best: ZState? = nil
	local bestLoad = math.huge
	for zid, zombie in data.zombies do
		local zs = pstate.zombies[zid]
		if zombie.role == "Cook" and zs and zs.npc and (zs.npc :: NPC).alive then
			local load = #zs.cookQueue + #zs.carryQueue + (if zs.busy then 1 else 0)
			if load < bestLoad then
				best, bestLoad = zs, load
			end
		end
	end
	if not best then
		return false
	end
	local chosen = best :: ZState
	table.insert(chosen.carryQueue, stoveUid)
	chosen.atIdle = false
	if chosen.npc and not chosen.busy then
		NPCService:Stop(chosen.npc :: NPC)
	end
	return true
end

local function doServe(zs: ZState, customer: any, counterUid: string, recipeId: string)
	local npc = zs.npc
	local zombie = getZombie(zs.player, zs.zid)
	if not npc or not zombie then
		return
	end
	zs.atIdle = false
	zs.busy = true
	local player = zs.player
	local exhausted = zombie.energy <= 0
	local speed = walkSpeedFor(zombie)

	local counterCell = NPCService:FindApproachCell(player, counterUid, nil)
	if counterCell then
		NPCService:WalkToCell(npc, counterCell, speed)
	end
	local recipe = Recipes.List[recipeId]
	if npc.alive then
		npc.model:SetAttribute("CarryIcon", if recipe then recipe.icon else "🍽️")
		npc.model:SetAttribute("CarryRecipe", recipeId)
	end

	local current = CustomerService:GetCustomer(player, customer.id)
	if npc.alive and current and current.state == "Waiting" and current.approachCell then
		NPCService:WalkToCell(npc, current.approachCell, speed)
		current = CustomerService:GetCustomer(player, customer.id)
		if npc.alive and current and current.state == "Waiting" then
			if exhausted and math.random() < ZombieStats.OverworkAttackChance then
				NPCService:StandAt(npc, npc.root.Position - Vector3.new(0, 3 * npc.model:GetScale(), 0), current.npc.root.Position)
				NPCService:SetPose(npc, "Attack")
				task.wait(0.8)
				CustomerService:Attack(player, customer.id)
			else
				CustomerService:Deliver(player, customer.id, recipeId, zombie.tip, ZombieStats.SkillBonus(zombie.level), ZombieStats.PerkOf(zombie))
				addZombieXP(player, zs.zid, ZombieStats.XPPerServe)
			end
		end
	end
	if npc.alive then
		npc.model:SetAttribute("CarryIcon", nil)
		npc.model:SetAttribute("CarryRecipe", nil)
	end
	spendEnergy(player, zs.zid, ZombieStats.EnergyCostServe)
	zs.busy = false
end

---------------------------------------------------------------------
-- Friedhof gegenüber der Eingangstür: links neben dem Grundstück wird die Wiese verlängert
-- (GameConfig.Plot.GraveyardWidth), dort kommt nie eine Café-Erweiterung hin.
-- Ein offener Sarg pro Zombie; ruhende Zombies ohne freie Lounge legen sich hinein.
---------------------------------------------------------------------
local CELL = GameConfig.Grid.CellSize
local MAX_HALF_X = GameConfig.Plot.MaxCafeSize.X * CELL / 2
local MAX_HALF_Z = GameConfig.Plot.MaxCafeSize.Y * CELL / 2
local GROUND_HALF = GameConfig.Plot.GroundCells * CELL / 2
local GROUND_Y = GameConfig.Plot.GroundY
local YARD_WIDTH = GameConfig.Plot.GraveyardWidth or 32
-- alles relativ zur Grundstücks-Mitte
local YARD_MAX_X = -GROUND_HALF + 2 -- Zaun zum Café hin (mit Tor gegenüber der Tür)
local YARD_MIN_X = -GROUND_HALF - YARD_WIDTH + 2
local AISLE_X = (YARD_MIN_X + YARD_MAX_X) / 2 -- Mittelgang
local DOOR_Z = -MAX_HALF_Z + (GameConfig.Build.DoorCellZ - 0.5) * CELL
local YARD_FRONT_Z = 40
local YARD_BACK_Z = -GROUND_HALF + 2.5
local ROW_STEP = 5.2
local COFFIN_LENGTH = 6.4
local COFFIN_WIDTH = 4.4 -- breit genug für die Arme
local COLUMN_OFFSET = 5.8 -- Sargmitte neben dem Mittelgang

type GraveSpot = { bed: Vector3, head: Vector3, aisle: Vector3 }

-- alle Grabplätze (relativ), sortiert nach Nähe zum Tor – Platz 1 liegt direkt am Eingang
local SPOTS: { { x: number, z: number, head: number } } = {}
do
	local z = YARD_FRONT_Z - 2.6
	while z > YARD_BACK_Z + 2.4 do
		for _, side in { -1, 1 } do
			-- den Querweg vom Tor zum Mittelgang frei lassen
			if not (side == 1 and math.abs(z - DOOR_Z) < 3.6) then
				table.insert(SPOTS, { x = AISLE_X + side * COLUMN_OFFSET, z = z, head = side })
			end
		end
		z -= ROW_STEP
	end
	table.sort(SPOTS, function(a, b)
		local da = math.abs(a.z - DOOR_Z) + (if a.head == 1 then 0 else 0.5)
		local db = math.abs(b.z - DOOR_Z) + (if b.head == 1 then 0 else 0.5)
		return da < db
	end)
end

local function plotCenter(player: Player): Vector3?
	local info = PlotService:GetPlotInfo(player)
	return if info then info.center else nil
end

local function graveSpot(center: Vector3, slot: number): GraveSpot?
	local spot = SPOTS[slot]
	if not spot then
		return nil
	end
	return {
		bed = Vector3.new(center.X + spot.x, GROUND_Y, center.Z + spot.z),
		-- Kopf zeigt vom Mittelgang weg (Grabstein außen)
		head = Vector3.new(spot.head, 0, 0),
		aisle = Vector3.new(center.X + AISLE_X, GROUND_Y, center.Z + spot.z),
	}
end

-- Jeder Zombie bekommt einen festen Platz (kleinster freier)
local function assignGraves(data: any): boolean
	local used: { [number]: boolean } = {}
	local changed = false
	for _, zombie in data.zombies do
		if type(zombie.grave) == "number" then
			if used[zombie.grave] or not SPOTS[zombie.grave] then
				zombie.grave = nil
			else
				used[zombie.grave] = true
			end
		end
	end
	local ids = {}
	for zid in data.zombies do
		table.insert(ids, zid)
	end
	table.sort(ids, function(a, b)
		return (tonumber(a:sub(2)) or 0) < (tonumber(b:sub(2)) or 0)
	end)
	for _, zid in ids do
		local zombie = data.zombies[zid]
		if type(zombie.grave) ~= "number" then
			local slot = 1
			while used[slot] do
				slot += 1
			end
			zombie.grave = slot
			used[slot] = true
			changed = true
		end
	end
	return changed
end

local function decor(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(part :: any)[key] = value
	end
	return part
end

local function signText(part: BasePart, face: Enum.NormalId, text: string, color: Color3, pixels: number)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = pixels
	gui.LightInfluence = 0.6
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(0.9, 0.8)
	label.Position = UDim2.fromScale(0.05, 0.12)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextWrapped = true
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
end

local WOOD = Color3.fromRGB(70, 52, 44)

local function fenceLine(folder: Instance, from: Vector3, to: Vector3, gapCenter: Vector3?)
	local y = GROUND_Y
	local length = (to - from).Magnitude
	local direction = (to - from).Unit
	local count = math.max(1, math.floor(length / 3))
	for index = 0, count do
		local position = from + direction * (length * index / count)
		if not gapCenter or (position - gapCenter).Magnitude > 2.4 then
			decor({ Name = "FencePost", Size = Vector3.new(0.5, 2.6, 0.5), CFrame = CFrame.new(position + Vector3.new(0, y + 1.3, 0)), Color = WOOD, Material = Enum.Material.Wood, Parent = folder })
		end
	end
	for _, height in { 0.9, 2.0 } do
		local pieces: { { Vector3 } } = {}
		if gapCenter then
			table.insert(pieces, { from, gapCenter - direction * 2.4 })
			table.insert(pieces, { gapCenter + direction * 2.4, to })
		else
			table.insert(pieces, { from, to })
		end
		for _, piece in pieces do
			local a, b = piece[1], piece[2]
			decor({ Name = "FenceRail", Size = Vector3.new(0.25, 0.3, (b - a).Magnitude), CFrame = CFrame.lookAt((a + b) / 2, b) + Vector3.new(0, y + height, 0), Color = WOOD, Material = Enum.Material.Wood, Parent = folder })
		end
	end
end

local function buildYard(folder: Folder, center: Vector3)
	local y = GROUND_Y
	local x0, x1 = center.X + YARD_MIN_X, center.X + YARD_MAX_X
	local zFront, zBack = center.Z + YARD_FRONT_Z, center.Z + YARD_BACK_Z
	local doorZ = center.Z + DOOR_Z
	local gate = Vector3.new(x1, 0, doorZ)
	fenceLine(folder, Vector3.new(x0, 0, zFront), Vector3.new(x1, 0, zFront), nil)
	fenceLine(folder, Vector3.new(x0, 0, zBack), Vector3.new(x1, 0, zBack), nil)
	fenceLine(folder, Vector3.new(x0, 0, zBack), Vector3.new(x0, 0, zFront), nil)
	fenceLine(folder, Vector3.new(x1, 0, zBack), Vector3.new(x1, 0, zFront), gate)
	-- Torbogen mit Schild, gegenüber der Café-Tür
	for _, side in { -1, 1 } do
		decor({ Name = "GatePost", Size = Vector3.new(0.8, 6, 0.8), CFrame = CFrame.new(gate + Vector3.new(0, y + 3, side * 2.4)), Color = WOOD, Material = Enum.Material.Wood, Parent = folder })
	end
	local board = decor({ Name = "GateSign", Size = Vector3.new(0.3, 1.6, 6), CFrame = CFrame.new(gate + Vector3.new(0, y + 5.6, 0)), Color = Color3.fromRGB(110, 84, 60), Material = Enum.Material.Wood, Parent = folder })
	signText(board, Enum.NormalId.Right, "Ruhestätte", Color3.fromRGB(235, 225, 200), 40)
	-- Wege: von der Café-Tür zum Tor, dann der Mittelgang
	local pathColor = Color3.fromRGB(206, 178, 140)
	local doorPathStart = center.X - MAX_HALF_X - GameConfig.Build.WallThickness - GameConfig.Build.PathLength
	decor({
		Name = "GravePath",
		Size = Vector3.new(doorPathStart - x1 + 1, 0.2, CELL),
		CFrame = CFrame.new((doorPathStart + x1) / 2, y + 0.1, doorZ),
		Color = pathColor,
		Material = Enum.Material.Cobblestone,
		Parent = folder,
	})
	decor({
		Name = "GateCross",
		Size = Vector3.new(x1 - (center.X + AISLE_X), 0.2, 3),
		CFrame = CFrame.new((x1 + center.X + AISLE_X) / 2, y + 0.1, doorZ),
		Color = Color3.fromRGB(150, 140, 125),
		Material = Enum.Material.Cobblestone,
		Parent = folder,
	})
	decor({
		Name = "YardPath",
		Size = Vector3.new(3, 0.2, zFront - zBack - 1),
		CFrame = CFrame.new(center.X + AISLE_X, y + 0.1, (zFront + zBack) / 2),
		Color = Color3.fromRGB(150, 140, 125),
		Material = Enum.Material.Cobblestone,
		Parent = folder,
	})
	-- ein paar tote Bäume und Laternen am Rand
	for index, offset in { Vector3.new(YARD_MIN_X + 2, 0, YARD_FRONT_Z - 2), Vector3.new(YARD_MIN_X + 2, 0, YARD_BACK_Z + 3), Vector3.new(YARD_MAX_X - 2, 0, YARD_BACK_Z + 3) } do
		local base = center + offset
		decor({ Name = "LampPost", Size = Vector3.new(0.4, 6, 0.4), CFrame = CFrame.new(base + Vector3.new(0, y + 3, 0)), Color = Color3.fromRGB(40, 40, 46), Material = Enum.Material.Metal, Parent = folder })
		local lamp = decor({ Name = "Lamp", Size = Vector3.new(1, 1.2, 1), CFrame = CFrame.new(base + Vector3.new(0, y + 6.4, 0)), Color = Color3.fromRGB(255, 200, 120), Material = Enum.Material.Neon, Parent = folder })
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 190, 110)
		light.Range = 14
		light.Brightness = 1.2
		light.Parent = lamp
		lamp.Name = "Lamp_" .. index
	end
end

-- offener Sarg auf einem Erdfleck, Grabstein am Kopfende
local function buildGrave(folder: Folder, spot: GraveSpot, name: string, slot: number)
	local grave = Instance.new("Model")
	grave.Name = "Grave_" .. slot
	local y = GROUND_Y
	local frame = CFrame.lookAt(spot.bed, spot.bed + spot.head) -- -Z = Richtung Kopf
	local coffinWood = Color3.fromRGB(96, 60, 42)
	decor({ Name = "Dirt", Size = Vector3.new(COFFIN_WIDTH + 1, 0.16, COFFIN_LENGTH + 1), CFrame = frame + Vector3.new(0, y + 0.08, 0), Color = Color3.fromRGB(84, 60, 42), Material = Enum.Material.Ground, Parent = grave })
	decor({ Name = "CoffinFloor", Size = Vector3.new(COFFIN_WIDTH - 0.4, 0.3, COFFIN_LENGTH - 0.4), CFrame = frame + Vector3.new(0, y + 0.3, 0), Color = Color3.fromRGB(150, 40, 50), Material = Enum.Material.Fabric, Parent = grave })
	local wallHeight = 1.3
	for _, side in { -1, 1 } do
		decor({ Name = "CoffinSide", Size = Vector3.new(0.3, wallHeight, COFFIN_LENGTH), CFrame = frame * CFrame.new(side * (COFFIN_WIDTH / 2 - 0.15), 0, 0) + Vector3.new(0, y + 0.15 + wallHeight / 2, 0), Color = coffinWood, Material = Enum.Material.Wood, Parent = grave })
		decor({ Name = "CoffinEnd", Size = Vector3.new(COFFIN_WIDTH, wallHeight, 0.3), CFrame = frame * CFrame.new(0, 0, side * (COFFIN_LENGTH / 2 - 0.15)) + Vector3.new(0, y + 0.15 + wallHeight / 2, 0), Color = coffinWood, Material = Enum.Material.Wood, Parent = grave })
	end
	-- Kissen am Kopfende
	decor({ Name = "Pillow", Size = Vector3.new(COFFIN_WIDTH - 1.2, 0.4, 1.1), CFrame = frame * CFrame.new(0, 0, -(COFFIN_LENGTH / 2 - 0.9)) + Vector3.new(0, y + 0.6, 0), Color = Color3.fromRGB(235, 225, 215), Material = Enum.Material.Fabric, Parent = grave })
	-- Grabstein hinter dem Kopfende, Inschrift zum Mittelgang
	local stonePosition = spot.bed + spot.head * (COFFIN_LENGTH / 2 + 0.8) + Vector3.new(0, y + 1.4, 0)
	local stone = decor({
		Name = "Headstone",
		Size = Vector3.new(2.4, 2.8, 0.55),
		CFrame = CFrame.lookAt(stonePosition, stonePosition - spot.head),
		Color = Color3.fromRGB(150, 150, 160),
		Material = Enum.Material.Slate,
		Parent = grave,
	})
	decor({
		Name = "HeadstoneTop",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.55, 2.4, 2.4),
		CFrame = stone.CFrame * CFrame.new(0, 1.4, 0) * CFrame.Angles(0, math.rad(90), 0),
		Color = Color3.fromRGB(150, 150, 160),
		Material = Enum.Material.Slate,
		Parent = grave,
	})
	signText(stone, Enum.NormalId.Front, "RIP\n" .. name, Color3.fromRGB(60, 58, 66), 30)
	grave.Parent = folder
end

-- Friedhof bauen/aktualisieren (nur wenn sich Zombies, Namen oder Plätze geändert haben)
local function syncGraveyard(player: Player)
	local pstate = states[player]
	local data = DataService:GetData(player)
	local plot = PlotService:GetPlot(player)
	local center = plotCenter(player)
	if not pstate or not data or not plot or not center then
		return
	end
	if assignGraves(data) then
		DataService:Replicate(player, "zombies")
	end
	local parts = { "v2" }
	for zid, zombie in data.zombies do
		table.insert(parts, ("%s=%s:%s"):format(zid, tostring(zombie.grave), zombie.name))
	end
	table.sort(parts)
	local signature = table.concat(parts, "|")
	local folder = plot:FindFirstChild("Graveyard")
	if folder and pstate.graveSignature == signature then
		return
	end
	pstate.graveSignature = signature
	if folder then
		folder:Destroy()
	end
	local yard = Instance.new("Folder")
	yard.Name = "Graveyard"
	buildYard(yard, center)
	for _, zombie in data.zombies do
		local spot = type(zombie.grave) == "number" and graveSpot(center, zombie.grave)
		if spot then
			buildGrave(yard, spot, zombie.name, zombie.grave)
		end
	end
	yard.Parent = plot
end

local function inYard(center: Vector3, position: Vector3): boolean
	return position.X < center.X + YARD_MAX_X + 0.5
end

-- Weg vom Grab zurück vor die Café-Tür (danach läuft der Zombie normal hinein)
local function walkBackFromGrave(zs: ZState)
	local npc = zs.npc
	local zombie = getZombie(zs.player, zs.zid)
	local center = plotCenter(zs.player)
	local slot = zs.graveSlot
	zs.graveSlot = nil
	zs.inGrave = false
	if not npc or not zombie or not center or not slot then
		return
	end
	local spot = graveSpot(center, slot)
	if not spot or not inYard(center, npc.root.Position) then
		return
	end
	-- aufstehen neben dem Sarg
	NPCService:StandAt(npc, spot.aisle, spot.aisle + Vector3.new(0, 0, center.Z + DOOR_Z - spot.aisle.Z))
	local doorZ = center.Z + DOOR_Z
	local points = {
		Vector3.new(center.X + AISLE_X, GROUND_Y + 0.2, doorZ),
		Vector3.new(center.X + YARD_MAX_X + 3, GROUND_Y + 0.2, doorZ),
	}
	NPCService:WalkPoints(npc, points, walkSpeedFor(zombie))
end

-- in den Sarg legen: Kopf aufs Kissen, Gesicht nach oben
local function layInGrave(zs: ZState, spot: GraveSpot)
	local npc = zs.npc
	if not npc then
		return
	end
	local scale = npc.model:GetScale()
	local down = Vector3.new(0, -1, 0)
	local right = spot.head:Cross(down)
	local position = spot.bed + spot.head * 0.6 * scale + Vector3.new(0, 0.45 + 0.5 * scale, 0)
	NPCService:PlaceAt(npc, CFrame.fromMatrix(position, right, spot.head, down), true)
	NPCService:SetPose(npc, "Lie")
	zs.inGrave = true
end

-- Zum eigenen Grab laufen und in den Sarg legen
local function goToGrave(zs: ZState): boolean
	local npc = zs.npc
	local zombie = getZombie(zs.player, zs.zid)
	local center = plotCenter(zs.player)
	if not npc or not zombie or not center then
		return false
	end
	local slot = zombie.grave
	local spot = type(slot) == "number" and graveSpot(center, slot)
	if not spot then
		return false
	end
	zs.atIdle = false
	zs.graveSlot = slot
	local doorZ = center.Z + DOOR_Z
	local points: { Vector3 } = {}
	local current = NPCService:WorldToCell(zs.player, npc.root.Position)
	if current then
		-- raus durch die Tür, geradeaus über den Weg zum Tor gegenüber
		local path = NPCService:FindPath(zs.player, current, NPCService:DoorCell())
		if path then
			for index, cell in path do
				if index > 1 then
					table.insert(points, NPCService:CellToWorld(zs.player, cell.x, cell.z))
				end
			end
		end
		local entrance = NPCService:GetEntrancePoints(zs.player)
		if entrance[3] then
			table.insert(points, entrance[3])
		end
	end
	if not inYard(center, npc.root.Position) then
		table.insert(points, Vector3.new(center.X + YARD_MAX_X + 3, GROUND_Y + 0.2, doorZ))
		table.insert(points, Vector3.new(center.X + AISLE_X, GROUND_Y + 0.2, doorZ))
	end
	table.insert(points, spot.aisle + Vector3.new(0, 0.2, 0))
	if not NPCService:WalkPoints(npc, points, walkSpeedFor(zombie)) then
		return true -- unterbrochen (z. B. neue Rolle) – graveSlot bleibt, damit er zurückläuft
	end
	layInGrave(zs, spot)
	return true
end

-- Freien Lounge-Platz suchen und hinlegen/hinsetzen
local function goRest(zs: ZState)
	local npc = zs.npc
	local zombie = getZombie(zs.player, zs.zid)
	local pstate = states[zs.player]
	local data = DataService:GetData(zs.player)
	if not npc or not zombie or not pstate or not data or zs.onLounge or zs.inGrave then
		return
	end
	-- liegt (noch) beim Grab: erst zurück, falls doch eine Lounge frei ist? Nein – einfach liegen bleiben
	if zs.graveSlot then
		goToGrave(zs)
		return
	end
	for uid, object in data.plot.objects do
		local item = Furniture.Items[object.id]
		local model = item and item.objectType == "Lounge" and PlotService:GetObjectModel(zs.player, uid)
		if model and model.PrimaryPart then
			local base = model.PrimaryPart :: BasePart
			local index = 0
			for _, child in base:GetChildren() do
				if child:IsA("Attachment") and child.Name == "RestPoint" then
					index += 1
					local key = uid .. "#" .. index
					if not pstate.reservedRest[key] then
						pstate.reservedRest[key] = zs.zid
						zs.restSpot = key
						zs.atIdle = false
						local cell = NPCService:FindApproachCell(zs.player, uid, nil)
						if cell then
							NPCService:WalkToCell(npc, cell, walkSpeedFor(zombie))
						end
						if not npc.alive or zs.restSpot ~= key then
							return
						end
						local position = child.WorldPosition
						local pose = child:GetAttribute("Pose") or "Lie"
						if pose == "Lie" then
							local headDirection = -base.CFrame.LookVector
							local down = Vector3.new(0, -1, 0)
							local right = headDirection:Cross(down)
							NPCService:PlaceAt(npc, CFrame.fromMatrix(position + Vector3.new(0, 0.5, 0), right, headDirection, down), true)
							NPCService:SetPose(npc, "Lie")
						else
							local root = position + Vector3.new(0, npc.model:GetScale(), 0)
							NPCService:PlaceAt(npc, CFrame.lookAt(root, root + base.CFrame.LookVector), true)
							NPCService:SetPose(npc, "Sit")
						end
						zs.onLounge = true
						return
					end
				end
			end
		end
	end
	-- Keine Lounge frei: ins eigene Grab auf dem Friedhof (sonst im Stehen dösen)
	if not goToGrave(zs) then
		goIdle(zs, "Rest")
	end
end

startBrain = function(pstate: PState, zs: ZState)
	zs.generation += 1
	local generation = zs.generation
	local player = zs.player
	task.spawn(function()
		task.wait(math.random() * 1.5)
		while pstate.running and zs.generation == generation and zs.npc and (zs.npc :: NPC).alive do
			local zombie = getZombie(player, zs.zid)
			if not zombie then
				break
			end
			local ok, err = pcall(function()
				-- war im Grab, hat jetzt eine andere Aufgabe: erst zurück zum Café
				local role = activeRole(player, zombie)
				if zs.graveSlot and (role ~= "Rest" or #zs.cookQueue > 0 or #zs.carryQueue > 0) then
					-- nach dem Einloggen erst noch kurz ausschlafen (gestaffelt), dann zum Café schlurfen
					local wakeAt = zs.wakeAt
					if wakeAt and os.clock() < wakeAt then
						task.wait(wakeAt - os.clock())
					end
					zs.wakeAt = nil
					walkBackFromGrave(zs)
				end
				if #zs.cookQueue > 0 then
					doCook(zs, table.remove(zs.cookQueue, 1) :: string)
				elseif #zs.carryQueue > 0 then
					doCarry(zs, table.remove(zs.carryQueue, 1) :: string)
				elseif role == "Waiter" then
					local customer, counterUid, recipeId = CustomerService:GetJob(player)
					if customer and counterUid and recipeId then
						doServe(zs, customer, counterUid, recipeId)
					else
						goIdle(zs, nil)
						task.wait(1.5)
					end
				elseif role == "Cook" then
					-- wartet vor "seinem" Herd statt herumzulaufen
					goCookIdle(zs)
					task.wait(1)
				else
					goRest(zs)
					task.wait(2)
				end
			end)
			if not ok then
				warn("[ZombieService] " .. tostring(err))
				task.wait(2)
			end
		end
	end)
end

local function restartBrain(player: Player, zid: string)
	local pstate = states[player]
	local zs = pstate and pstate.zombies[zid]
	if not pstate or not zs then
		return
	end
	releaseRest(pstate, zs)
	zs.atIdle = false
	zs.busy = false
	if zs.npc then
		NPCService:Stop(zs.npc :: NPC)
		NPCService:SetPose(zs.npc :: NPC, "Idle")
	end
	startBrain(pstate, zs)
end

---------------------------------------------------------------------
-- Energy-Regeneration (Ruhe)
---------------------------------------------------------------------
local function regenTick(player: Player, pstate: PState, seconds: number)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local changed = false
	for zid, zombie in data.zombies do
		if activeRole(player, zombie) == "Rest" and zombie.energy < zombie.maxEnergy then
			local zs = pstate.zombies[zid]
			local multiplier = if zs and zs.onLounge then ZombieStats.LoungeRegenMultiplier
				elseif zs and zs.inGrave then ZombieStats.GraveRegenMultiplier
				else 1
			-- Berufs-Fähigkeit: schnellere Erholung (Ärztin)
			multiplier *= 1 + ZombieStats.PerkValue(zombie, "regen")
			local gain = zombie.maxEnergy * ZombieStats.RestRegenPerMinute * (seconds / 60) * multiplier
			zombie.energy = math.min(zombie.maxEnergy, zombie.energy + gain)
			changed = true
			if zs then
				updateAttributes(zs)
			end
		end
	end
	if changed then
		DataService:Replicate(player, "zombies")
	end
end

---------------------------------------------------------------------
-- API für Kochen
---------------------------------------------------------------------
-- Rückgabe: (ok, Fehler, Portionen-Bonus der Koch-Fähigkeit)
-- Rückgabe: (ok, Fehler, Portionen-Bonus, Berufs-Fähigkeit des Kochs)
function ZombieService:AssignCook(player: Player, stoveUid: string): (boolean, string?, number, any)
	local data = DataService:GetData(player)
	if not data then
		return false, "Daten nicht geladen", 0
	end
	-- Auch bei geschlossenem Café darf gekocht werden (z. B. vorkochen): der Koch wird geweckt,
	-- kocht und legt sich danach wieder hin (der Brain-Loop arbeitet die Koch-Liste zuerst ab)
	local pstate = states[player]
	local best: string? = nil
	local bestScore = -math.huge
	for zid, zombie in data.zombies do
		if zombie.role == "Cook" then
			local zs = pstate and pstate.zombies[zid]
			local queue = if zs then #zs.cookQueue else 0
			local score = (if zombie.energy > 0 then 1000 else 0) - queue * 10 + zombie.energy / 100
			if score > bestScore then
				bestScore = score
				best = zid
			end
		end
	end
	if not best then
		return false, "Kein Koch-Zombie! Weise im Zombie-Menü einem Zombie die Rolle Koch zu.", 0
	end
	local cookBonus = ZombieStats.SkillBonus(data.zombies[best].level)
	addZombieXP(player, best, ZombieStats.XPPerCook)
	local exhausted = spendEnergy(player, best, ZombieStats.EnergyCostCook)
	local zs = pstate and pstate.zombies[best]
	if zs then
		table.insert(zs.cookQueue, stoveUid)
		zs.atIdle = false
		if zs.npc and not zs.busy then
			NPCService:Stop(zs.npc :: NPC)
		end
	end
	if exhausted and math.random() < ZombieStats.OverworkAttackChance then
		task.delay(2, function()
			CustomerService:AttackRandom(player)
		end)
	end
	-- Berufs-Fähigkeit: mehr Portionen (Wissenschaftlerin) – Rest wertet der CookingService aus
	local cookZombie = data.zombies[best]
	cookBonus += ZombieStats.PerkValue(cookZombie, "cookPortions")
	return true, nil, cookBonus, ZombieStats.PerkOf(cookZombie)
end

-- Spezial-Zombie hinzufügen (Promi-Infektion, Gamepass). Ignoriert das Platz-Limit.
function ZombieService:AddSpecialZombie(player: Player, specialKey: string, name: string, role: string): boolean
	local data = DataService:GetData(player)
	local special = ZombieStats.Specials[specialKey]
	if not data or not special then
		return false
	end
	local zid = "z" .. data.nextZombieId
	DataService:Set(player, "nextZombieId", data.nextZombieId + 1)
	data.zombies[zid] = {
		name = name,
		profession = "student",
		special = specialKey,
		energy = special.stats.energy,
		maxEnergy = special.stats.energy,
		tip = special.stats.tip,
		speed = special.stats.speed,
		attack = special.stats.attack,
		role = role,
		hat = "Profession",
		skin = 1,
		createdAt = os.time(),
		level = 1,
		xp = 0,
	}
	DataService:Replicate(player, "zombies")
	local pstate = states[player]
	if pstate then
		spawnZombie(player, pstate, zid, nil)
	end
	return true
end

-- Aussehen eines Zombies (auch für die Raid-Szene im Client)
function ZombieService:GetAppearance(zombie: any): any
	return appearanceFor(zombie)
end

function ZombieService:RefreshZombie(player: Player, zid: string)
	local pstate = states[player]
	local zs = pstate and pstate.zombies[zid]
	if zs then
		updateAttributes(zs)
	end
end

---------------------------------------------------------------------
-- Remote-Handler
---------------------------------------------------------------------
local function infectCustomer(player: Player, customerId: any): (boolean, string?)
	if type(customerId) ~= "string" then
		return false, "Ungültige Anfrage"
	end
	local data = DataService:GetData(player)
	local pstate = states[player]
	if not data or not pstate then
		return false, "Café nicht bereit"
	end
	local customer = CustomerService:GetCustomer(player, customerId)
	if not customer then
		return false, "Dieser Gast ist nicht mehr da"
	end
	local max = ZombieService:GetMaxZombies(player)
	if countZombies(data) >= max then
		return false, ("Kein Platz! Maximal %d Zombies – stell Lounge-Möbel auf oder steig im Level auf."):format(max)
	end
	local cost = ZombieStats.GetInfectCost(customer.stats)
	-- Tutorial: die erste Infektion ist gratis (Start-Toxin reicht sonst evtl. nicht)
	local tutorial = data.tutorial
	local tutorialFree = type(tutorial) == "table" and not tutorial.completed and not tutorial.freeInfectUsed
	if tutorialFree then
		cost = 0
	end
	if cost > 0 and not CurrencyService:CanAfford(player, { toxin = cost }) then
		return false, ("Nicht genug Toxin (%d benötigt)"):format(cost)
	end
	local removed = CustomerService:RemoveForInfection(player, customerId)
	if not removed then
		return false, "Dieser Gast geht gerade"
	end
	if tutorialFree then
		DataService:Update(player, "tutorial", function(value)
			value.freeInfectUsed = true
			return value
		end)
	else
		CurrencyService:SpendToxin(player, cost, "infect")
	end

	local position = removed.npc.root.Position
	GameEvents.Fire(player, "infect", 1, { profession = removed.profession.id })
	if removed.special == "Celebrity" then
		-- Promis werden zu seltenen Star-Zombies
		local starName = ("Star-%s"):format(ZombieStats.Names[math.random(1, #ZombieStats.Names)])
		ZombieService:AddSpecialZombie(player, "Star", starName, "Waiter")
		Net.Effect(player, "infect", { position = position })
		return true, ("🌟 Der Promi ist jetzt ein Star-Zombie: %s! (−%d Toxin)"):format(starName, cost)
	end
	local zid = "z" .. data.nextZombieId
	DataService:Set(player, "nextZombieId", data.nextZombieId + 1)
	local name = ZombieStats.Names[math.random(1, #ZombieStats.Names)]
	DataService:Update(player, "zombies", function(zombies)
		zombies[zid] = {
			name = name,
			profession = removed.profession.id,
			special = nil,
			energy = removed.stats.energy,
			maxEnergy = removed.stats.energy,
			tip = removed.stats.tip,
			speed = removed.stats.speed,
			attack = removed.stats.attack,
			role = "Waiter",
			hat = "Profession",
			skin = removed.skin,
			createdAt = os.time(),
			level = 1,
			xp = 0,
		}
		return zombies
	end)
	Net.Effect(player, "infect", { position = position })
	local floor = Vector3.new(position.X, position.Y, position.Z)
	spawnZombie(player, pstate, zid, CFrame.new(floor))
	syncGraveyard(player) -- neues Grab auf dem Friedhof
	return true, ("%s ist jetzt ein Zombie: %s! (−%d Toxin)"):format(removed.profession.name, name, cost)
end

local function setRole(player: Player, zid: any, role: any): (boolean, string?)
	local zombie = getZombie(player, zid)
	if not zombie then
		return false, "Zombie nicht gefunden"
	end
	if role ~= "Cook" and role ~= "Waiter" and role ~= "Rest" then
		return false, "Ungültige Rolle"
	end
	if zombie.role == role then
		return true, nil
	end
	zombie.role = role
	DataService:Replicate(player, "zombies")
	ZombieService:RefreshZombie(player, zid)
	restartBrain(player, zid)
	return true, ("%s ist jetzt %s"):format(zombie.name, (ROLE_NAMES :: any)[role])
end

local function refill(player: Player, zid: any): (boolean, string?)
	local zombie = getZombie(player, zid)
	if not zombie then
		return false, "Zombie nicht gefunden"
	end
	local missing = zombie.maxEnergy - zombie.energy
	local cost = ZombieStats.GetRefillCost(missing)
	if cost <= 0 then
		return false, "Schon voller Energy"
	end
	if not CurrencyService:SpendToxin(player, cost, "refill") then
		return false, ("Nicht genug Toxin (%d benötigt)"):format(cost)
	end
	zombie.energy = zombie.maxEnergy
	DataService:Replicate(player, "zombies")
	ZombieService:RefreshZombie(player, zid)
	return true, ("%s ist wieder fit! (−%d Toxin)"):format(zombie.name, cost)
end

local function rename(player: Player, zid: any, name: any): (boolean, string?)
	local zombie = getZombie(player, zid)
	if not zombie or type(name) ~= "string" then
		return false, "Ungültige Anfrage"
	end
	local trimmed = name:gsub("^%s+", ""):gsub("%s+$", "")
	if #trimmed < 1 or utf8.len(trimmed) == nil or (utf8.len(trimmed) :: number) > 20 then
		return false, "Name muss 1 bis 20 Zeichen haben"
	end
	local ok, filtered = pcall(function()
		local result = TextService:FilterStringAsync(trimmed, player.UserId, Enum.TextFilterContext.PublicChat)
		return result:GetNonChatStringForBroadcastAsync()
	end)
	if not ok or type(filtered) ~= "string" then
		return false, "Name konnte nicht geprüft werden – bitte später erneut"
	end
	zombie.name = filtered
	DataService:Replicate(player, "zombies")
	ZombieService:RefreshZombie(player, zid)
	return true, ("Umbenannt in %s"):format(filtered)
end

local function setHat(player: Player, zid: any, hatId: any): (boolean, string?)
	local zombie = getZombie(player, zid)
	local data = DataService:GetData(player)
	if not zombie or not data or type(hatId) ~= "string" then
		return false, "Ungültige Anfrage"
	end
	local hat = ZombieStats.GetHat(hatId)
	if hatId ~= "Profession" and not hat then
		return false, "Unbekannter Hut"
	end
	local message = "Hut gewechselt"
	if hat and not data.ownedHats[hatId] then
		local cost = { cash = hat.price or 0, toxin = hat.toxinPrice or 0 }
		if (cost.cash > 0 or cost.toxin > 0) and not CurrencyService:Spend(player, cost, "hat:" .. hatId) then
			return false, "Nicht genug Geld für diesen Hut"
		end
		DataService:Update(player, "ownedHats", function(owned)
			owned[hatId] = true
			return owned
		end)
		message = ("%s gekauft!"):format(hat.name)
	end
	zombie.hat = hatId
	DataService:Replicate(player, "zombies")
	refreshAppearance(player, zid)
	return true, message
end

local function dismiss(player: Player, zid: any): (boolean, string?)
	local zombie = getZombie(player, zid)
	if not zombie then
		return false, "Zombie nicht gefunden"
	end
	local pstate = states[player]
	local zs = pstate and pstate.zombies[zid]
	if pstate and zs then
		despawnZombie(pstate, zs)
	end
	DataService:Update(player, "zombies", function(zombies)
		zombies[zid] = nil
		return zombies
	end)
	syncGraveyard(player)
	return true, ("%s wurde entlassen. Er schlurft davon..."):format(zombie.name)
end

local function useGrave(player: Player, graveUid: any, zid: any): (boolean, string?)
	local data = DataService:GetData(player)
	if not data or type(graveUid) ~= "string" then
		return false, "Ungültige Anfrage"
	end
	local object = data.plot.objects[graveUid]
	local item = object and Furniture.Items[object.id]
	if not item or item.objectType ~= "Grave" then
		return false, "Grabstein nicht gefunden"
	end
	local grave = data.graves[graveUid] or { lastUsed = 0, used = false }
	local now = os.time()
	if item.cooldown and now - grave.lastUsed < item.cooldown then
		return false, ("Noch %s Abklingzeit"):format(NumberFormat.Duration(item.cooldown - (now - grave.lastUsed)))
	end

	local message: string
	if item.graveType == "Rest" then
		for _, zombie in data.zombies do
			zombie.energy = math.min(zombie.maxEnergy, zombie.energy + zombie.maxEnergy * 0.5)
		end
		DataService:Replicate(player, "zombies")
		message = "Alle Zombies haben neue Energy!"
	elseif item.graveType == "Power" then
		local zombie = getZombie(player, zid)
		if not zombie then
			return false, "Wähle einen Zombie aus"
		end
		local lowest, lowestValue = "tip", math.huge
		for _, stat in { "tip", "speed", "attack" } do
			if zombie[stat] < lowestValue then
				lowest, lowestValue = stat, zombie[stat]
			end
		end
		if lowestValue >= ZombieStats.StatMax then
			zombie.maxEnergy = math.min(ZombieStats.EnergyMax, zombie.maxEnergy + 100)
			message = ("%s: +100 maximale Energy!"):format(zombie.name)
		else
			zombie[lowest] += 1
			local statNames = { tip = "Trinkgeld", speed = "Tempo", attack = "Stärke" }
			message = ("%s: %s +1!"):format(zombie.name, (statNames :: any)[lowest])
		end
		DataService:Replicate(player, "zombies")
		ZombieService:RefreshZombie(player, zid)
	elseif item.graveType == "Frost" then
		if grave.used then
			return false, "Dieser Grabstein wurde schon benutzt"
		end
		local special = ZombieStats.Specials.Snow
		local snowCount = 0
		for _, zombie in data.zombies do
			if zombie.special == "Snow" then
				snowCount += 1
			end
		end
		if snowCount >= special.max then
			return false, ("Du hast schon %d Schnee-Zombies"):format(special.max)
		end
		if countZombies(data) >= ZombieService:GetMaxZombies(player) then
			return false, "Kein freier Zombie-Platz"
		end
		local newId = "z" .. data.nextZombieId
		DataService:Set(player, "nextZombieId", data.nextZombieId + 1)
		data.zombies[newId] = {
			name = "Frostbert",
			profession = "student",
			special = "Snow",
			energy = special.stats.energy,
			maxEnergy = special.stats.energy,
			tip = special.stats.tip,
			speed = special.stats.speed,
			attack = special.stats.attack,
			role = "Waiter",
			hat = "Profession",
			skin = 1,
			createdAt = now,
		}
		DataService:Replicate(player, "zombies")
		grave.used = true
		local pstate = states[player]
		local model = PlotService:GetObjectModel(player, graveUid)
		if pstate then
			local cell = NPCService:FindApproachCell(player, graveUid, nil)
			local position = if cell then NPCService:CellToWorld(player, cell.x, cell.z) else nil
			spawnZombie(player, pstate, newId, if position then CFrame.new(position + Vector3.new(0, 4.5, 0)) else nil)
		end
		if model then
			Net.Effect(player, "infect", { position = model:GetPivot().Position + Vector3.new(0, 3, 0) })
		end
		message = "Ein Schnee-Zombie erhebt sich aus dem Frostgrab!"
	else
		return false, "Unbekannter Grabstein"
	end

	grave.lastUsed = now
	data.graves[graveUid] = grave
	DataService:Replicate(player, "graves")
	return true, message
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
-- Alle Zombies liegen im Grab und stehen dann nacheinander auf (nach längerer Offline-Zeit)
local function sleepAll(player: Player)
	local pstate = states[player]
	local data = DataService:GetData(player)
	local center = plotCenter(player)
	if not pstate or not data or not center then
		return
	end
	syncGraveyard(player)
	local order = 0
	for zid, zs in pstate.zombies do
		local zombie = data.zombies[zid]
		local spot = zombie and type(zombie.grave) == "number" and graveSpot(center, zombie.grave)
		local npc = zs.npc
		if spot and npc then
			releaseRest(pstate, zs)
			NPCService:Stop(npc)
			layInGrave(zs, spot)
			zs.graveSlot = zombie.grave
			order += 1
			zs.wakeAt = os.clock() + 3 + order * 1.2
			zs.atIdle = false
			zs.busy = false
			startBrain(pstate, zs)
		end
	end
end

local function startPlayer(player: Player)
	if states[player] then
		return
	end
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local pstate: PState = { zombies = {}, reservedRest = {}, running = true }
	states[player] = pstate
	syncGraveyard(player) -- Gräber zuerst (Plätze vergeben)
	-- war der Spieler länger weg, schlafen alle Zombies noch im Grab und kommen dann zurück
	local asleep = (offlineFor[player] or 0) >= ZombieStats.OfflineSleepMin
	offlineFor[player] = nil
	local center = plotCenter(player)
	local order = 0
	for zid, zombie in data.zombies do
		local spot = asleep and center and type(zombie.grave) == "number" and graveSpot(center, zombie.grave)
		if spot then
			local zs = spawnZombie(player, pstate, zid, CFrame.new(spot.aisle + Vector3.new(0, 3, 0)))
			if zs then
				layInGrave(zs, spot)
				zs.graveSlot = zombie.grave
				order += 1
				zs.wakeAt = os.clock() + 3 + order * 1.2
			end
		else
			spawnZombie(player, pstate, zid, nil)
		end
	end
	task.spawn(function()
		while pstate.running and player.Parent == Players do
			task.wait(5)
			-- Friedhof aktuell halten (Umbenennen, neue Zombies aus Frostgrab usw.)
			pcall(syncGraveyard, player)
			local ok, err = pcall(regenTick, player, pstate, 5)
			if not ok then
				warn("[ZombieService] " .. tostring(err))
			end
		end
	end)
end

local function stopPlayer(player: Player)
	offlineFor[player] = nil
	local pstate = states[player]
	if not pstate then
		return
	end
	pstate.running = false
	for _, zs in pstate.zombies do
		zs.generation += 1
	end
	local plot = PlotService:GetPlot(player)
	local yard = plot and plot:FindFirstChild("Graveyard")
	if yard then
		yard:Destroy()
	end
	states[player] = nil
end

function ZombieService:Init()
	Net.OnServerInvoke("InfectCustomer", infectCustomer, { rate = 2, burst = 4 })
	Net.OnServerInvoke("SetZombieRole", setRole, { rate = 4, burst = 8 })
	Net.OnServerInvoke("RefillZombie", refill, { rate = 2, burst = 4 })
	Net.OnServerInvoke("RenameZombie", rename, { rate = 1, burst = 2 })
	Net.OnServerInvoke("SetZombieHat", setHat, { rate = 2, burst = 4 })
	Net.OnServerInvoke("DismissZombie", dismiss, { rate = 1, burst = 2 })
	Net.OnServerInvoke("UseGrave", useGrave, { rate = 2, burst = 4 })

	-- Offline-Erholung für ruhende Zombies
	DataService.ProfileLoaded:Connect(function(player: Player, data: any, offlineSeconds: number)
		if offlineSeconds <= 0 then
			return
		end
		offlineFor[player] = offlineSeconds
		-- Zombies wurden evtl. schon gespawnt (Grundstück kam vor diesem Signal): jetzt ins Grab legen
		if states[player] and offlineSeconds >= ZombieStats.OfflineSleepMin then
			offlineFor[player] = nil
			task.defer(sleepAll, player)
		end
		for _, zombie in data.zombies do
			local gain
			if zombie.role == "Rest" then
				-- ruhende Zombies: wie online im Ruhe-Modus
				gain = zombie.maxEnergy * ZombieStats.RestRegenPerMinute * (offlineSeconds / 60) * (1 + ZombieStats.PerkValue(zombie, "regen"))
			else
				-- arbeitende Zombies schlafen offline im Grab: langsam und erst nach einer Weile
				local counted = math.max(0, offlineSeconds - ZombieStats.OfflineRegenDelay)
				gain = zombie.maxEnergy * ZombieStats.OfflineRegenPerMinute * (counted / 60)
			end
			zombie.energy = math.min(zombie.maxEnergy, zombie.energy + gain)
		end
		DataService:Replicate(player, "zombies")
	end)

	PlotService.PlotAssigned:Connect(startPlayer)
	PlotService.PlotReleased:Connect(stopPlayer)
	Players.PlayerRemoving:Connect(stopPlayer)

	-- Café geöffnet/geschlossen: alle Zombies sofort neu entscheiden lassen
	local lastClosed: { [Player]: boolean } = {}
	DataService.Changed:Connect(function(player: Player, key: string)
		if key ~= "settings" then
			return
		end
		local closed = cafeClosed(player)
		if (lastClosed[player] or false) == closed then
			return
		end
		lastClosed[player] = closed
		local pstate = states[player]
		if pstate then
			for zid in pstate.zombies do
				restartBrain(player, zid)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastClosed[player] = nil
	end)

	-- Lounge verkauft/verschoben -> liegende Zombies stehen auf
	DataService.Changed:Connect(function(player: Player, key: string)
		if key ~= "plot" then
			return
		end
		local pstate = states[player]
		if not pstate then
			return
		end
		for zid, zs in pstate.zombies do
			-- Lounge evtl. verschoben oder verkauft: neu hinlegen
			if zs.restSpot then
				restartBrain(player, zid)
			end
		end
	end)
end

function ZombieService:Start() end

return ZombieService
]=])

install("StarterPlayer", {"StarterPlayerScripts"}, "ClientMain", "LocalScript", [=[
--!strict
--[[
	ClientMain  (LocalScript)
	Pfad: StarterPlayer/StarterPlayerScripts/ClientMain

	Startpunkt des Clients. Lädt alle Controller in fester Reihenfolge,
	ruft zuerst Init() (falls vorhanden) und dann Start() auf.
]]

local StarterGui = game:GetService("StarterGui")

if not game:IsLoaded() then
	game.Loaded:Wait()
end

-- Nicht benötigte Standard-Oberflächen ausblenden (kein Avatar)
local function disableCoreGui()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.EmotesMenu, false)
end
local ok, err = pcall(disableCoreGui)
if not ok then
	warn("[ClientMain] CoreGui konnte nicht angepasst werden: " .. tostring(err))
end

local Controllers = script.Parent:WaitForChild("Controllers")

-- Reihenfolge = Abhängigkeiten
local ORDER = {
	"DataController",
	"InputController",
	"CameraController",
	"UIController",
	"SelectionController",
	"BuildController",
	"ShopController",
	"NPCController",
	"EffectsController",
	"CookingController",
	"ZombieController",
	"RaidController",
	"ProgressionController",
	"QuestController",
	"SocialController",
	"ExtrasController",
	"SimController",
	"PetController",
	"EggController",
	"MultiplayerController",
	"CrewController",
	"EventController",
}

local loaded: { [string]: any } = {}
for _, name in ORDER do
	loaded[name] = require(Controllers:WaitForChild(name) :: ModuleScript)
end

for _, name in ORDER do
	local controller = loaded[name]
	if controller.Init then
		-- ein fehlerhafter Controller darf die anderen nicht mitreißen
		local ok, err = pcall(controller.Init, controller)
		if not ok then
			warn(("[ClientMain] Fehler in %s:Init – %s"):format(name, tostring(err)))
		end
	end
end

for _, name in ORDER do
	local controller = loaded[name]
	if controller.Start then
		task.spawn(function()
			local ok, err = pcall(controller.Start, controller)
			if not ok then
				warn(("[ClientMain] Fehler in %s:Start – %s"):format(name, tostring(err)))
			end
		end)
	end
end
]=])

install("StarterPlayer", {"StarterPlayerScripts", "Controllers"}, "BuildController", "ModuleScript", [=[
--!strict
--[[
	BuildController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/BuildController

	Bau-Modus auf dem Client:
	  - Start über den Button "Bauen", über "Bearbeiten" im Kontext-Menü eines eigenen Objekts
	    oder über den Shop (neues Objekt kaufen)
	  - Raster-Overlay auf dem Café-Boden, Eingang rot markiert
	  - Eigenes Objekt antippen -> Verschieben / Drehen / Verkaufen
	  - Platzieren: halbtransparente Vorschau (grün = gültig, rot = ungültig).
	    Vorschau ziehen (Finger/Maus) oder auf ein Feld tippen, um sie zu bewegen.
	    Ziehen außerhalb der Vorschau bewegt weiterhin die Kamera.
	  - Tastatur: R = drehen, Enter = bestätigen, Esc = abbrechen

	Der Client prüft nur zur Anzeige (PlacementUtil). Verbindlich entscheidet der Server (BuildService).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local Util = Shared:WaitForChild("Util")
local GameConfig = require(Configs:WaitForChild("GameConfig") :: ModuleScript)
local Furniture = require(Configs:WaitForChild("Furniture") :: ModuleScript)
local Economy = require(Configs:WaitForChild("Economy") :: ModuleScript)
local GridUtil = require(Util:WaitForChild("GridUtil") :: ModuleScript)
local PlacementUtil = require(Util:WaitForChild("PlacementUtil") :: ModuleScript)
local NumberFormat = require(Util:WaitForChild("NumberFormat") :: ModuleScript)
local Signal = require(Util:WaitForChild("Signal") :: ModuleScript)
local ModelFactory = require(Shared:WaitForChild("Models"):WaitForChild("ModelFactory") :: ModuleScript)
local Net = require(Shared:WaitForChild("Net") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local DataController = require(script.Parent:WaitForChild("DataController") :: ModuleScript)
local InputController = require(script.Parent:WaitForChild("InputController") :: ModuleScript)
local CameraController = require(script.Parent:WaitForChild("CameraController") :: ModuleScript)
local UIController = require(script.Parent:WaitForChild("UIController") :: ModuleScript)
local SelectionController = require(script.Parent:WaitForChild("SelectionController") :: ModuleScript)

local CELL: number = GameConfig.Grid.CellSize
local BUILD = GameConfig.Build
local COLOR_VALID = Color3.fromRGB(90, 230, 110)
local COLOR_INVALID = Color3.fromRGB(240, 70, 70)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

type Placing = {
	itemId: string,
	uid: string?, -- gesetzt = vorhandenes Objekt wird verschoben
	x: number,
	z: number,
	rot: number,
	ghost: Model,
	highlight: Highlight,
	footprint: Part,
	valid: boolean,
	reason: string?,
}

type ToolButton = {
	emoji: string,
	text: string,
	color: Color3,
	onClick: () -> (),
}

local BuildController = {}

-- (active: boolean)
BuildController.ModeChanged = Signal.new()

local active = false
local busy = false
local placing: Placing? = nil
local ghostDragging = false
local selectedModel: Model? = nil
local selectedConnection: RBXScriptConnection? = nil
local movingOriginal: Model? = nil
local gridModel: Model? = nil
local previewFolder: Folder
local selectionHighlight: Highlight

local gui: ScreenGui
local header: Frame
local headerLabel: TextLabel
local toolbar: Frame

---------------------------------------------------------------------
-- Hilfsfunktionen
---------------------------------------------------------------------
local function getPlot(): Model?
	return CameraController:GetPlot()
end

local function getOrigin(): CFrame?
	local plot = getPlot()
	local origin = plot and plot:GetAttribute("CafeOrigin")
	return if typeof(origin) == "CFrame" then origin else nil
end

local function getPlotData(): any
	return DataController:Get("plot")
end

local function getObjectsFolder(): Instance?
	local plot = getPlot()
	local cafe = plot and plot:FindFirstChild("Cafe")
	return cafe and cafe:FindFirstChild("Objects")
end

local function invoke(remoteName: string, ...: any): (boolean, string?)
	local args = table.pack(...)
	local ok, success, message = pcall(function()
		return Net.Function(remoteName):InvokeServer(table.unpack(args, 1, args.n))
	end)
	if not ok then
		return false, "Verbindungsfehler – bitte erneut versuchen"
	end
	return success == true, if type(message) == "string" then message else nil
end

local function setLocalTransparency(model: Model, value: number)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.LocalTransparencyModifier = value
		end
	end
end

---------------------------------------------------------------------
-- Raster-Overlay
---------------------------------------------------------------------
local function destroyGrid()
	if gridModel then
		gridModel:Destroy()
		gridModel = nil
	end
end

local function overlayPart(parent: Instance, size: Vector3, cframe: CFrame, color: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	part.Transparency = transparency
	part.Size = size
	part.CFrame = cframe
	part.Parent = parent
	return part
end

local function buildGrid()
	destroyGrid()
	local origin = getOrigin()
	local data = getPlotData()
	if not origin or not data then
		return
	end
	local model = Instance.new("Model")
	model.Name = "GridOverlay"
	local sizeX: number = data.sizeX
	local sizeZ: number = data.sizeZ
	local white = Color3.new(1, 1, 1)
	for i = 0, sizeX do
		overlayPart(model, Vector3.new(0.12, 0.04, sizeZ * CELL), origin * CFrame.new(i * CELL, 0.03, sizeZ * CELL / 2), white, 0.5)
	end
	for j = 0, sizeZ do
		overlayPart(model, Vector3.new(sizeX * CELL, 0.04, 0.12), origin * CFrame.new(sizeX * CELL / 2, 0.03, j * CELL), white, 0.5)
	end
	-- Eingang markieren (muss frei bleiben)
	for x = 1, BUILD.DoorReservedDepth do
		overlayPart(
			model,
			Vector3.new(CELL - 0.4, 0.04, CELL - 0.4),
			GridUtil.CellCenter(origin, x, BUILD.DoorCellZ) * CFrame.new(0, 0.04, 0),
			COLOR_INVALID,
			0.6
		)
	end
	model.Parent = previewFolder
	gridModel = model
end

---------------------------------------------------------------------
-- Werkzeugleiste
---------------------------------------------------------------------
local refreshToolbar: () -> ()

local function setButtons(buttons: { ToolButton })
	for _, child in toolbar:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end
	for index, info in buttons do
		C.button({
			Name = "Tool" .. index,
			Emoji = info.emoji,
			Text = info.text,
			Color = info.color,
			Size = UDim2.fromScale(0.2, 1),
			AspectRatio = 1,
			LayoutOrder = index,
			Parent = toolbar,
			OnClick = info.onClick,
		})
	end
end

local function setHeader(text: string, warning: boolean?)
	headerLabel.Text = text
	headerLabel.TextColor3 = if warning then Theme.Colors.Danger else Theme.Colors.Text
end

---------------------------------------------------------------------
-- Auswahl im Bau-Modus
---------------------------------------------------------------------
local function deselect()
	selectedModel = nil
	if selectedConnection then
		selectedConnection:Disconnect()
		selectedConnection = nil
	end
	selectionHighlight.Adornee = nil
	selectionHighlight.Enabled = false
	if active then
		refreshToolbar()
	end
end

local function selectObject(model: Model)
	deselect()
	selectedModel = model
	selectionHighlight.Adornee = model
	selectionHighlight.Enabled = true
	selectedConnection = model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(Workspace) and selectedModel == model then
			deselect()
		end
	end)
	refreshToolbar()
end

local function findOwnObject(screenPosition: Vector2): Model?
	local camera = Workspace.CurrentCamera
	local objects = getObjectsFolder()
	if not camera or not objects then
		return nil
	end
	local ray = camera:ScreenPointToRay(screenPosition.X, screenPosition.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { previewFolder }
	local result = Workspace:Raycast(ray.Origin, ray.Direction * 5000, params)
	local current: Instance? = if result then result.Instance else nil
	while current and current ~= Workspace do
		if current.Parent == objects and current:IsA("Model") then
			return current
		end
		current = current.Parent
	end
	return nil
end

---------------------------------------------------------------------
-- Platzieren (Vorschau)
---------------------------------------------------------------------
local function clampToCafe(x: number, z: number, sizeX: number, sizeZ: number): (number, number)
	local data = getPlotData()
	if not data then
		return x, z
	end
	return math.clamp(x, 1, math.max(1, data.sizeX - sizeX + 1)), math.clamp(z, 1, math.max(1, data.sizeZ - sizeZ + 1))
end

-- Feld, auf dem die Vorschau landet, wenn ihre Mitte unter dem Finger liegt
local function screenToCell(screenPosition: Vector2, sizeX: number, sizeZ: number): (number?, number?)
	local origin = getOrigin()
	local ground = CameraController:ScreenToGround(screenPosition)
	if not origin or not ground then
		return nil, nil
	end
	local localPosition = origin:PointToObjectSpace(ground)
	local x = math.floor(localPosition.X / CELL - sizeX / 2 + 0.5) + 1
	local z = math.floor(localPosition.Z / CELL - sizeZ / 2 + 0.5) + 1
	return x, z
end

local function isOverGhost(screenPosition: Vector2): boolean
	local current = placing
	if not active or not current then
		return false
	end
	local origin = getOrigin()
	local ground = CameraController:ScreenToGround(screenPosition)
	if not origin or not ground then
		return false
	end
	local localPosition = origin:PointToObjectSpace(ground)
	local cellX = localPosition.X / CELL
	local cellZ = localPosition.Z / CELL
	local sizeX, sizeZ = PlacementUtil.GetFootprint(current.itemId, current.rot)
	local tolerance = 0.5
	return cellX >= current.x - 1 - tolerance
		and cellX <= current.x - 1 + sizeX + tolerance
		and cellZ >= current.z - 1 - tolerance
		and cellZ <= current.z - 1 + sizeZ + tolerance
end

local function updateGhost()
	local current = placing
	if not current then
		return
	end
	local origin = getOrigin()
	local data = getPlotData()
	if not origin or not data then
		return
	end
	ModelFactory.PlaceAt(current.ghost, origin, current.itemId, current.x, current.z, current.rot)

	local sizeX, sizeZ = PlacementUtil.GetFootprint(current.itemId, current.rot)
	current.footprint.Size = Vector3.new(sizeX * CELL - 0.3, 0.06, sizeZ * CELL - 0.3)
	current.footprint.CFrame = GridUtil.CellCenter(origin, current.x, current.z, sizeX, sizeZ) * CFrame.new(0, 0.06, 0)

	local valid, reason = PlacementUtil.Check(data, current.itemId, current.x, current.z, current.rot, current.uid)
	current.valid = valid
	current.reason = reason
	local color = if valid then COLOR_VALID else COLOR_INVALID
	current.highlight.FillColor = color
	current.highlight.OutlineColor = color
	current.footprint.Color = color
	refreshToolbar()
end

local function moveGhostTo(screenPosition: Vector2)
	local current = placing
	if not current then
		return
	end
	local sizeX, sizeZ = PlacementUtil.GetFootprint(current.itemId, current.rot)
	local x, z = screenToCell(screenPosition, sizeX, sizeZ)
	if not x or not z then
		return
	end
	x, z = clampToCafe(x, z, sizeX, sizeZ)
	if x ~= current.x or z ~= current.z then
		current.x = x
		current.z = z
		updateGhost()
	end
end

local function stopPlacing()
	local current = placing
	placing = nil
	ghostDragging = false
	if current then
		current.ghost:Destroy()
		current.footprint:Destroy()
	end
	if movingOriginal then
		setLocalTransparency(movingOriginal, 0)
		movingOriginal = nil
	end
	if active then
		refreshToolbar()
	end
end

local function beginPlacing(itemId: string, uid: string?, x: number, z: number, rot: number)
	stopPlacing()
	local ghost = ModelFactory.Create(itemId)
	if not ghost then
		return
	end
	ghost.Name = "Ghost"
	for _, descendant in ghost:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.CastShadow = false
			if descendant.Transparency < 1 then
				descendant.Transparency = math.max(descendant.Transparency, 0.3)
			end
		elseif descendant:IsA("Light") or descendant:IsA("Fire") then
			descendant.Enabled = false
		end
	end
	local highlight = Instance.new("Highlight")
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.FillTransparency = 0.65
	highlight.OutlineTransparency = 0
	highlight.Parent = ghost

	local footprint = overlayPart(previewFolder, Vector3.new(CELL, 0.06, CELL), CFrame.new(), COLOR_VALID, 0.45)
	footprint.Name = "Footprint"
	footprint.Material = Enum.Material.Neon
	ghost.Parent = previewFolder

	placing = {
		itemId = itemId,
		uid = uid,
		x = x,
		z = z,
		rot = rot,
		ghost = ghost,
		highlight = highlight,
		footprint = footprint,
		valid = false,
		reason = nil,
	}
	updateGhost()
end

local function rotatePlacing()
	local current = placing
	if not current then
		return
	end
	current.rot = (current.rot + 1) % 4
	local sizeX, sizeZ = PlacementUtil.GetFootprint(current.itemId, current.rot)
	current.x, current.z = clampToCafe(current.x, current.z, sizeX, sizeZ)
	updateGhost()
end

-- Bau-Modus wurde nur für eine Aktion geöffnet (Shop-Kauf oder "Bearbeiten"): danach
-- automatisch zurück ins Café, statt dass man erst "Fertig" finden muss
local autoExit = false
local function finishAction()
	if autoExit and active then
		autoExit = false
		BuildController:Exit()
	end
end

local function confirmPlacing()
	local current = placing
	if not current or busy then
		return
	end
	if not current.valid then
		UIController:ShowToast(current.reason or "Hier geht das nicht", "warning")
		return
	end
	busy = true
	local ok: boolean
	local message: string?
	if current.uid then
		ok, message = invoke("MoveObject", current.uid, current.x, current.z, current.rot)
	else
		ok, message = invoke("PlaceObject", current.itemId, current.x, current.z, current.rot)
	end
	busy = false

	if ok then
		if not current.uid then
			local item = Furniture.Items[current.itemId]
			UIController:ShowToast(("%s gekauft!"):format(if item then item.name else current.itemId), "success")
		end
		if placing == current then
			stopPlacing()
		end
		finishAction()
	else
		UIController:ShowToast(message or "Das hat nicht geklappt", "error")
	end
end

---------------------------------------------------------------------
-- Aktionen für ausgewählte Objekte
---------------------------------------------------------------------
local function getSelectedObject(): (string?, any)
	local model = selectedModel
	local data = getPlotData()
	if not model or not data then
		return nil, nil
	end
	local uid = model.Name
	return uid, data.objects[uid]
end

local function startMovingSelected()
	local uid, object = getSelectedObject()
	local model = selectedModel
	if not uid or not object or not model then
		return
	end
	deselect()
	movingOriginal = model
	setLocalTransparency(model, 0.75)
	beginPlacing(object.id, uid, object.x, object.z, object.rot)
end

local function rotateSelected()
	local uid, object = getSelectedObject()
	if not uid or not object or busy then
		return
	end
	busy = true
	local ok, message = invoke("MoveObject", uid, object.x, object.z, (object.rot + 1) % 4)
	busy = false
	if not ok then
		UIController:ShowToast((message or "Drehen nicht möglich") .. " – verschiebe das Objekt zuerst.", "warning")
	end
end

local function sellSelected()
	local uid, object = getSelectedObject()
	if not uid or not object then
		return
	end
	local item = Furniture.Items[object.id]
	local name = if item then item.name else object.id
	local refund = math.floor((tonumber(object.paid) or 0) * Economy.SellRatio)
	local message = if refund > 0
		then ("%s verkaufen?\nDu bekommst %s Cash zurück."):format(name, NumberFormat.Compact(refund))
		else ("%s entfernen?\n(Geschenk – keine Erstattung)"):format(name)
	UIController:Confirm(message, function()
		if busy then
			return
		end
		busy = true
		local ok, result = invoke("SellObject", uid)
		busy = false
		UIController:ShowToast(result or (if ok then "Verkauft" else "Verkaufen fehlgeschlagen"), if ok then "success" else "error")
		if ok then
			finishAction()
		end
	end, "Verkaufen")
end

---------------------------------------------------------------------
-- Werkzeugleiste je nach Zustand
---------------------------------------------------------------------
refreshToolbar = function()
	if not active then
		return
	end
	local current = placing
	if current then
		local item = Furniture.Items[current.itemId]
		local name = if item then item.name else current.itemId
		if not current.valid then
			setHeader("⚠ " .. (current.reason or "Hier geht das nicht"), true)
		elseif current.uid then
			setHeader(("%s – ziehe es an den neuen Platz"):format(name))
		else
			setHeader(("%s – 💰 %s"):format(name, NumberFormat.Compact(if item then item.price else 0)))
		end
		setButtons({
			{ emoji = "↻", text = "Drehen", color = Theme.Colors.Neutral, onClick = rotatePlacing },
			{
				emoji = "✔",
				text = if current.uid then "Abstellen" else "Kaufen",
				color = if current.valid then Theme.Colors.Zombie else Theme.Colors.Neutral,
				onClick = confirmPlacing,
			},
			{
				emoji = "✕",
				text = "Abbrechen",
				color = Theme.Colors.Danger,
				onClick = function()
					stopPlacing()
					finishAction()
				end,
			},
		})
		return
	end

	local model = selectedModel
	if model then
		local name = model:GetAttribute("DisplayName")
		setHeader(if type(name) == "string" then name else model.Name)
		setButtons({
			{ emoji = "✋", text = "Bewegen", color = Theme.MenuColors.Build, onClick = startMovingSelected },
			{ emoji = "↻", text = "Drehen", color = Theme.Colors.Neutral, onClick = rotateSelected },
			{ emoji = "💰", text = "Verkaufen", color = Theme.Colors.Primary, onClick = sellSelected },
			{
				emoji = "✕",
				text = "Zurück",
				color = Theme.Colors.Neutral,
				onClick = function()
					deselect()
					finishAction()
				end,
			},
		})
		return
	end

	setHeader("🔨 Bau-Modus: Objekt antippen oder im Shop kaufen · ✔ Fertig = zurück ins Café")
	setButtons({
		{
			emoji = "🛒",
			text = "Shop",
			color = Theme.MenuColors.Shop,
			onClick = function()
				UIController:OpenMenu("Shop")
			end,
		},
		{
			emoji = "✔",
			text = "Fertig!",
			color = Theme.Colors.Positive,
			onClick = function()
				BuildController:Exit()
			end,
		},
	})
end

---------------------------------------------------------------------
-- Eingaben
---------------------------------------------------------------------
local function onTap(screenPosition: Vector2)
	if not active or busy then
		return
	end
	if placing then
		moveGhostTo(screenPosition)
		return
	end
	local model = findOwnObject(screenPosition)
	if model then
		selectObject(model)
	else
		deselect()
	end
end

local function onKey(input: InputObject, gameProcessed: boolean)
	if gameProcessed or not active or input.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end
	if not InputController:IsEnabled() then
		return
	end
	local key = input.KeyCode
	if key == Enum.KeyCode.R then
		if placing then
			rotatePlacing()
		elseif selectedModel then
			rotateSelected()
		end
	elseif key == Enum.KeyCode.Return or key == Enum.KeyCode.KeypadEnter then
		confirmPlacing()
	elseif key == Enum.KeyCode.Escape or key == Enum.KeyCode.Backspace then
		if placing then
			stopPlacing()
			finishAction()
		elseif selectedModel then
			deselect()
			finishAction()
		else
			BuildController:Exit()
		end
	end
end

---------------------------------------------------------------------
-- UI
---------------------------------------------------------------------
local function buildGui()
	gui = C.new("ScreenGui", {
		Name = "BuildGui",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 2,
		Enabled = false,
	})

	header = C.panel({
		Name = "Header",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.13),
		Size = UDim2.fromScale(0.56, 0.08),
		Parent = gui,
	}, 0.4)
	C.sizeLimit(Vector2.new(520, 46)).Parent = header
	headerLabel = C.label({
		Name = "Text",
		Text = "",
		Size = UDim2.fromScale(0.92, 0.7),
		Position = UDim2.fromScale(0.04, 0.15),
		Parent = header,
	}, { maxTextSize = 24 })

	toolbar = C.new("Frame", {
		Name = "Toolbar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -6),
		Size = UDim2.fromScale(0.6, 0.17),
		Parent = gui,
	}, {
		C.sizeLimit(Vector2.new(520, 104)),
		C.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Bottom,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0.03, 0),
		}),
	})

	gui.Parent = playerGui
end

---------------------------------------------------------------------
-- Öffentliche API
---------------------------------------------------------------------
function BuildController:IsActive(): boolean
	return active
end

function BuildController:Enter()
	if active or not getPlot() or not DataController:IsLoaded() then
		return
	end
	active = true
	SelectionController:SetEnabled(false)
	UIController:HideContextMenu()
	UIController:SetBottomBarVisible(false)
	CameraController:SetDragBlocker(isOverGhost)
	buildGrid()
	gui.Enabled = true
	C.popIn(header)
	refreshToolbar()
	BuildController.ModeChanged:Fire(true)
end

function BuildController:Exit()
	if not active then
		return
	end
	autoExit = false
	stopPlacing()
	deselect()
	active = false
	destroyGrid()
	gui.Enabled = false
	CameraController:SetDragBlocker(nil)
	SelectionController:SetEnabled(true)
	UIController:SetBottomBarVisible(true)
	BuildController.ModeChanged:Fire(false)
end

-- Startet das Platzieren eines neuen Objekts (vom Shop aufgerufen)
function BuildController:StartPlacing(itemId: string)
	if not Furniture.Items[itemId] then
		return
	end
	if not active then
		self:Enter()
		-- nur zum Kaufen geöffnet: nach dem Abstellen (oder Abbrechen) automatisch zurück
		autoExit = active
	end
	if not active then
		return
	end
	deselect()
	local data = getPlotData()
	local origin = getOrigin()
	if not data or not origin then
		return
	end
	local centerX = math.ceil(data.sizeX / 2)
	local centerZ = math.ceil(data.sizeZ / 2)
	local x, z = PlacementUtil.FindFreeSpot(data, itemId, 0, centerX, centerZ)
	local sizeX, sizeZ = PlacementUtil.GetFootprint(itemId, 0)
	local startX, startZ = clampToCafe(x or centerX, z or centerZ, sizeX, sizeZ)
	beginPlacing(itemId, nil, startX, startZ, 0)
	CameraController:FocusOn(GridUtil.CellCenter(origin, startX, startZ, sizeX, sizeZ).Position)
	if not x then
		UIController:ShowToast("Kein freier Platz – verkaufe etwas oder erweitere dein Café.", "warning")
	end
end

function BuildController:Init()
	local existing = Workspace:FindFirstChild("BuildPreview")
	if existing then
		existing:Destroy()
	end
	previewFolder = Instance.new("Folder")
	previewFolder.Name = "BuildPreview" -- nur lokal, wird nicht repliziert
	previewFolder.Parent = Workspace

	selectionHighlight = Instance.new("Highlight")
	selectionHighlight.Name = "BuildSelection"
	selectionHighlight.FillColor = Theme.Colors.Highlight
	selectionHighlight.OutlineColor = Theme.Colors.Highlight
	selectionHighlight.FillTransparency = 0.7
	selectionHighlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	selectionHighlight.Enabled = false
	selectionHighlight.Parent = previewFolder

	buildGui()
end

function BuildController:Start()
	UIController:RegisterMenuHandler("Build", function()
		if active then
			BuildController:Exit()
		else
			BuildController:Enter()
		end
	end)

	-- Im normalen Modus: "Bearbeiten" im Kontext-Menü eigener Objekte
	SelectionController:RegisterActionProvider(function(model: Model)
		local objects = getObjectsFolder()
		if not objects or model.Parent ~= objects then
			return nil
		end
		return {
			{
				label = "🔨 Bearbeiten",
				color = Theme.MenuColors.Build,
				callback = function()
					local wasActive = active
					BuildController:Enter()
					autoExit = active and not wasActive
					if active and model:IsDescendantOf(Workspace) then
						selectObject(model)
					end
				end,
			},
		}
	end)

	InputController.Tap:Connect(onTap)
	InputController.DragBegan:Connect(function(screenPosition: Vector2)
		if active and placing and isOverGhost(screenPosition) then
			ghostDragging = true
		end
	end)
	InputController.DragMoved:Connect(function(screenPosition: Vector2)
		if ghostDragging then
			moveGhostTo(screenPosition)
		end
	end)
	InputController.DragEnded:Connect(function()
		ghostDragging = false
	end)
	UserInputService.InputBegan:Connect(onKey)

	-- Café hat sich geändert (Kauf, Erweiterung, ...): Raster und Vorschau aktualisieren
	DataController.Changed:Connect(function(key: string)
		if not active then
			return
		end
		if key == "plot" then
			buildGrid()
			updateGhost()
			refreshToolbar()
		end
	end)
end

return BuildController
]=])

if type(recording) == "string" then
	pcall(function()
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end)
end
print(("[Installer] Teil 10/17 fertig: %d Skripte installiert, %d Fehler"):format(installed, failed))
