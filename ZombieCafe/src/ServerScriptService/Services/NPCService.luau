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
