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
