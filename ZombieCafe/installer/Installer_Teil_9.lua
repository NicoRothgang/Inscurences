--[[
	Zombie-Café – Installer Teil 9 von 17
	Erzeugt von tools/build_installer.py – nicht von Hand bearbeiten.

	So geht's:
	  1. Roblox Studio: Reiter "Ansicht" (View) -> "Befehlsleiste" (Command Bar) einblenden
	  2. Den GESAMTEN Inhalt dieser Datei in die Befehlsleiste einfügen und Enter drücken
	  3. Im Output erscheint "[Installer] Teil 9/17 fertig"
	  4. Mit dem nächsten Teil weitermachen (Reihenfolge ist egal, aber alle Teile ausführen)

	Bestehende Skripte gleichen Namens werden ÜBERSCHRIEBEN.
	Enthaltene Skripte: SimWorldService, SocialService, TradeService
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")
local _, recording = pcall(function()
	return ChangeHistoryService:TryBeginRecording("ZombieCafe Installer Teil 9")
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

install("ServerScriptService", {"Services"}, "SimWorldService", "ModuleScript", [=[
--!strict
--[[
	SimWorldService  (ModuleScript)
	Pfad: ServerScriptService/Services/SimWorldService

	Die Sammelwelt (Simulator-Teil): Hier läuft man mit dem eigenen Avatar herum, die Pets
	bauen Zutatenquellen ab und man öffnet Eier. Die Zutaten braucht das Café zum Kochen.

	Aufbau (Workspace/SimWorld, weit weg von den Cafés):
	  Hub (Start, Portal zurück ins Café) und 7 Areas hintereinander (Configs/Ingredients.Areas),
	  jede mit hohen Seitenwänden, Sammelfeld in der Mitte und Ei-Automat am Rand.
	  Zwischen den Areas stehen Tore (ProximityPrompt "Freischalten"). Freigeschaltete Tore
	  macht der Client für sich durchlässig (Kollision des eigenen Avatars rechnet der Client).
	  Pro Area: Zutatenquellen (Tag "IngredientNode") und ein Ei-Automat (ProximityPrompt).

	Pets: Spieler-Attribut "EquippedPets" (Pet-Ids, kommagetrennt) und "PetTarget" (Name der Quelle).
	      Die Darstellung macht der Client (PetController).
	Abbauen: Alle 0,5 s machen die Pets Schaden = Gesamtstärke * 0,5 an ihrer Quelle.
	         Ziel: angetippte Quelle (Remote SetPetTarget) oder automatisch die nächste in der Nähe.
	         Zerbricht eine Quelle, bekommen alle Beteiligten Zutaten; sie wächst nach RespawnTime nach.
	Offline: Beim Einloggen sammeln die Pets nachträglich im zuletzt besuchten Gebiet
	         (Ingredients.OfflineRate, höchstens OfflineMaxSeconds).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Ingredients = require(Shared.Configs.Ingredients)
local Pets = require(Shared.Configs.Pets)
local Social = require(Shared.Configs.Social)
local Upgrades = require(Shared.Configs.Upgrades)
local NumberFormat = require(Shared.Util.NumberFormat)
local AssetLoader = require(Shared.Util.AssetLoader)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local CurrencyService = require(script.Parent.CurrencyService)
local PlotService = require(script.Parent.PlotService)
local GameEvents = require(script.Parent.GameEvents)
local MultiplayerService = require(script.Parent.MultiplayerService)
local SimDecor = require(script.Parent.SimDecor)

-- Bausteine aus SimDecor (Low-Poly-Deko)
local lowPolyAngles = SimDecor.LowPolyAngles
local tombstone = SimDecor.Tombstone
local lantern = SimDecor.Lantern

local SimWorldService = {}

local ORIGIN = Vector3.new(0, 0, -3000)
local AREA_SIZE = 140 -- Kantenlänge eines Gebiets
local HUB_SIZE = 70 -- Tiefe des Start-Platzes
local BARRIER_HEIGHT = 150 -- unsichtbare Sperre hinter den Bergen
local WALL_DEPTH = 14
local GATE_WIDTH = 18
local GATE_HEIGHT = 16
local FIELD_SIZE = 70 -- Sammelfeld in der Mitte
local NODES_PER_AREA = 18
local RESPAWN_TIME = 8
local TICK = 0.5
local AUTO_TARGET_RANGE = 34
local NODE_TAG = "IngredientNode"
local BOSS_CENTER = ORIGIN + Vector3.new(0, 0, 360) -- Boss-Ruine liegt abseits, nur per Portal/Teleport
local FEST_CENTER = ORIGIN + Vector3.new(0, 0, -360) -- Event-Hof (Configs/Ingredients.EventField), nur während des Events
local FEST_NODES = 16

local world: Folder
local nodes: { [string]: BasePart } = {}
local contributors: { [BasePart]: { [Player]: boolean } } = {}
local inSim: { [Player]: boolean } = {}
local dirty: { [Player]: { [string]: boolean } } = {}
local areaCenters: { [string]: Vector3 } = {}
local looks: { [BasePart]: Model } = {} -- eigene Modelle der Zutatenhaufen
local bossNode: Part? = nil
local bossDamage: { [Player]: number } = {}
local bossEndsAt = 0
local nextBossAt = 0
local bossSpawn: CFrame
local festSpawn: CFrame? = nil
local EventPass = require(Shared.Configs.EventPass)

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function markDirty(player: Player, key: string)
	local keys = dirty[player]
	if not keys then
		keys = {}
		dirty[player] = keys
	end
	keys[key] = true
end

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	if props.Shape then
		p.Shape = props.Shape
	end
	local parent = props.Parent
	for key, value in props do
		if key ~= "Parent" and key ~= "Shape" then
			(p :: any)[key] = value
		end
	end
	if parent then
		p.Parent = parent
	end
	return p
end

local function sign(parent: Instance, text: string, position: Vector3, color: Color3, yaw: number?)
	local board = part({
		Name = "Sign",
		Size = Vector3.new(16, 5, 0.6),
		CFrame = CFrame.new(position) * CFrame.Angles(0, math.rad(yaw or 0), 0),
		Color = color,
		Parent = parent,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Text = text
	label.Parent = gui
	local back = gui:Clone()
	back.Face = Enum.NormalId.Back
	back.Parent = board
end

local function prompt(parent: BasePart, action: string, object: string, name: string): ProximityPrompt
	local proximity = Instance.new("ProximityPrompt")
	proximity.Name = name
	proximity.ActionText = action
	proximity.ObjectText = object
	proximity.HoldDuration = 0
	proximity.MaxActivationDistance = 14
	proximity.RequiresLineOfSight = false
	proximity.Parent = parent
	return proximity
end

---------------------------------------------------------------------
-- Welt bauen (Aufbau wie bei Pet-Simulatoren)
--
--   Jedes Gebiet ist ein Quadrat. Links und rechts (Nord/Süd) stehen hohe Wände mit großen
--   Cartoon-Bäumen und Felsen – da kommt niemand durch. Vorne (Westen) ist ein Tor zum
--   vorigen Gebiet, hinten (Osten) geht es durch das Tor des nächsten Gebiets weiter.
--   In der Mitte liegt das abgegrenzte Sammelfeld (gestrichelter Rand) mit vielen kleinen
--   Zutatenhaufen, drumherum ein Pfad aus Trittsteinen. Der Ei-Automat steht seitlich
--   auf einem eigenen, ebenfalls umrandeten Platz.
---------------------------------------------------------------------
local hubSpawn: CFrame

local function areaCenter(index: number): Vector3
	return ORIGIN + Vector3.new(HUB_SIZE / 2 + AREA_SIZE / 2 + (index - 1) * AREA_SIZE, 0, 0)
end

-- Gestrichelter Rand (kleine helle Platten) um ein Rechteck
local function dashedBorder(parent: Instance, center: Vector3, sizeX: number, sizeZ: number, color: Color3)
	local step = 5
	local function tile(position: Vector3, alongX: boolean)
		part({
			Name = "Dash",
			Size = if alongX then Vector3.new(2.6, 0.3, 0.7) else Vector3.new(0.7, 0.3, 2.6),
			CFrame = CFrame.new(position + Vector3.new(0, 0.15, 0)),
			Color = color,
			CanCollide = false,
			CanQuery = false,
			Parent = parent,
		})
	end
	for x = -sizeX / 2, sizeX / 2, step do
		tile(center + Vector3.new(x, 0, -sizeZ / 2), true)
		tile(center + Vector3.new(x, 0, sizeZ / 2), true)
	end
	for z = -sizeZ / 2 + step, sizeZ / 2 - step, step do
		tile(center + Vector3.new(-sizeX / 2, 0, z), false)
		tile(center + Vector3.new(sizeX / 2, 0, z), false)
	end
end

-- Unsichtbare Sperre (falls doch jemand über die Berge klettert). size.Y wird ignoriert
local function invisibleWall(parent: Instance, position: Vector3, size: Vector3, bottom: number?)
	local from = bottom or 0
	part({
		Name = "InvisibleWall",
		Size = Vector3.new(size.X, BARRIER_HEIGHT - from, size.Z),
		CFrame = CFrame.new(position + Vector3.new(0, from + (BARRIER_HEIGHT - from) / 2, 0)),
		Transparency = 1,
		CanQuery = false,
		CastShadow = false,
		Parent = parent,
	})
end

-- Rand entlang X (side = -1 Süden, 1 Norden) im Stil des Gebiets (SimDecor-Themen),
-- davor eine Reihe passender Deko. skipX: hier nichts davor (Ei-Platz)
local function sideWall(parent: Instance, center: Vector3, length: number, side: number, area: any, random: Random, skipX: number?)
	local theme = SimDecor.ThemeFor(area.id)
	local palette = SimDecor.Palette(area, theme)
	local beltZ = center.Z + side * (AREA_SIZE / 2 - WALL_DEPTH / 2)
	invisibleWall(parent, Vector3.new(center.X, center.Y, beltZ), Vector3.new(length, 0, WALL_DEPTH))
	local inward = Vector3.new(0, 0, -side)
	local x = center.X - length / 2 + 5
	while x < center.X + length / 2 - 3 do
		local width, step = SimDecor.PieceWidth(theme.border, random)
		local position = Vector3.new(x, center.Y, beltZ)
		SimDecor.BorderPiece(theme.border, parent, CFrame.lookAt(position, position + inward), width, palette, random)
		x += step
	end
	local innerZ = center.Z + side * (AREA_SIZE / 2 - WALL_DEPTH)
	x = center.X - length / 2 + 6
	while x < center.X + length / 2 - 4 do
		if not skipX or math.abs(x - skipX) > 15 then
			local kind = theme.front[random:NextInteger(1, #theme.front)]
			SimDecor.Front(kind, parent, Vector3.new(x, center.Y, innerZ + side * random:NextNumber(0, 3)), palette, random)
			if theme.border == "mountain" and random:NextNumber() < 0.35 then
				tombstone(parent, Vector3.new(x + random:NextNumber(-4, 4), center.Y, innerZ - side * random:NextNumber(6, 10)), random)
			end
		end
		x += random:NextNumber(9, 14)
	end
end

-- Rand quer (entlang Z) bei x, optional mit Tor in der Mitte. Zeigt ins Gebiet östlich davon.
local function crossWall(parent: Instance, x: number, center: Vector3, area: any?, withOpening: boolean, random: Random)
	local theme = SimDecor.ThemeFor(if area then area.id else nil)
	local palette = SimDecor.Palette(area or { ground = rgb(70, 66, 76), accent = rgb(255, 170, 60), glow = rgb(255, 160, 70) }, theme)
	if withOpening then
		local segment = (AREA_SIZE - GATE_WIDTH) / 2
		for _, s in { -1, 1 } do
			invisibleWall(parent, Vector3.new(x, center.Y, center.Z + s * (GATE_WIDTH / 2 + segment / 2)), Vector3.new(4, 0, segment))
		end
		-- auch über dem Tor gesperrt
		invisibleWall(parent, Vector3.new(x, center.Y, center.Z), Vector3.new(4, 0, GATE_WIDTH), GATE_HEIGHT)
	else
		invisibleWall(parent, Vector3.new(x, center.Y, center.Z), Vector3.new(4, 0, AREA_SIZE))
	end
	local inward = Vector3.new(1, 0, 0)
	local function place(z: number, width: number)
		local position = Vector3.new(x, center.Y, z)
		SimDecor.BorderPiece(theme.border, parent, CFrame.lookAt(position, position + inward), width, palette, random, true)
	end
	if withOpening then
		-- von beiden Torpfeilern aus nach außen bauen, damit neben dem Tor keine Lücke bleibt
		local pillarEdge = GATE_WIDTH / 2 + 4
		for _, s in { -1, 1 } do
			local width, step = SimDecor.PieceWidth(theme.border, random, true)
			local offset = pillarEdge + width / 2 - 1
			while offset - width / 2 < AREA_SIZE / 2 - 2 do
				place(center.Z + s * offset, width)
				local nextWidth, nextStep = SimDecor.PieceWidth(theme.border, random, true)
				-- Abstand wie bisher (step), aber für unterschiedlich breite Stücke ausgeglichen
				offset += step / 2 + nextStep / 2
				width, step = nextWidth, nextStep
			end
		end
	else
		local z = center.Z - AREA_SIZE / 2 + 4
		while z < center.Z + AREA_SIZE / 2 - 2 do
			local width, step = SimDecor.PieceWidth(theme.border, random, true)
			place(z, width)
			z += step
		end
	end
	if withOpening then
		-- Torbogen: zwei Pfeiler und ein Balken
		local archColor = (if area then area.accent else rgb(255, 170, 60)):Lerp(Color3.fromRGB(30, 28, 34), 0.45)
		for _, s in { -1, 1 } do
			part({
				Name = "Pillar",
				Size = Vector3.new(5, GATE_HEIGHT + 6, 5),
				CFrame = CFrame.new(Vector3.new(x, center.Y + (GATE_HEIGHT + 6) / 2, center.Z + s * (GATE_WIDTH / 2 + 2.5))),
				Color = archColor:Lerp(Color3.fromRGB(40, 38, 46), 0.4),
				Parent = parent,
			})
		end
		part({
			Name = "Arch",
			Size = Vector3.new(6, 4, GATE_WIDTH + 12),
			CFrame = CFrame.new(Vector3.new(x, center.Y + GATE_HEIGHT + 2, center.Z)),
			Color = archColor,
			Parent = parent,
		})
	end
end

local function pickNodeSize(random: Random): Ingredients.NodeSize
	local total = 0
	for _, entry in Ingredients.NodeSizes do
		total += entry.weight
	end
	local roll = random:NextNumber(0, total)
	for _, entry in Ingredients.NodeSizes do
		roll -= entry.weight
		if roll <= 0 then
			return entry
		end
	end
	return Ingredients.NodeSizes[1]
end

-- Studio-Grau eines frisch importierten Meshes (ohne Textur)
local function isDefaultGrey(color: Color3): boolean
	local r, g, b = color.R * 255, color.G * 255, color.B * 255
	return math.abs(r - 163) < 3 and math.abs(g - 162) < 3 and math.abs(b - 165) < 3
end

-- Eigenes Modell aus ReplicatedStorage/Assets/Breakables/<Zutat> (große Haufen: <Zutat>_big).
-- Wird auf die Haufengröße skaliert, auf den Boden gestellt und hängt am (dann unsichtbaren) Haufen.
local function attachLook(node: Part, ingredientId: string, sizeInfo: Ingredients.NodeSize, ground: Vector3, random: Random)
	local template = (sizeInfo.id == "big" and AssetLoader.Find("Breakables", ingredientId .. "_big")) or AssetLoader.Find("Breakables", ingredientId)
	if not template then
		return
	end
	local model: Model
	if template:IsA("Model") then
		model = template:Clone()
	elseif template:IsA("BasePart") then
		model = Instance.new("Model")
		template:Clone().Parent = model
	else
		return
	end
	if not model:FindFirstChildWhichIsA("BasePart", true) then
		model:Destroy()
		return
	end
	model.Name = "Look"
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BaseScript") or descendant:IsA("ModuleScript") then
			descendant:Destroy()
		elseif descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			-- noch ungefärbt (grau, ohne Textur): Farbe des Haufens übernehmen
			local textured = descendant:FindFirstChildOfClass("SurfaceAppearance") ~= nil
				or (descendant:IsA("MeshPart") and descendant.TextureID ~= "")
			if not textured and isDefaultGrey(descendant.Color) then
				descendant.Color = node.Color
				descendant.Material = Enum.Material.SmoothPlastic
			end
		end
	end
	-- auf Haufengröße bringen, zufällig drehen, unten auf den Boden stellen
	model.WorldPivot = CFrame.new(model:GetPivot().Position)
	local _, size = model:GetBoundingBox()
	local factor = sizeInfo.size * 1.15 / math.max(size.X, size.Z, size.Y * 0.8, 0.01)
	model:ScaleTo(model:GetScale() * factor)
	model:PivotTo(CFrame.new(model:GetPivot().Position) * CFrame.Angles(0, math.rad(random:NextNumber(0, 360)), 0))
	local box, boxSize = model:GetBoundingBox()
	model:PivotTo(model:GetPivot() + (ground + Vector3.new(0, boxSize.Y / 2, 0) - box.Position))
	box, boxSize = model:GetBoundingBox()
	-- der Haufen selbst wird zur unsichtbaren Trefferbox in Modellgröße
	node.Size = Vector3.new(math.max(boxSize.X, 1.5), math.max(boxSize.Y, 1.5), math.max(boxSize.Z, 1.5))
	node.CFrame = box
	node.Transparency = 1
	model.Parent = node
	looks[node] = model
end

-- Zutatenhaufen: eckiger Low-Poly-Brocken in einer von drei Größen
local function buildNode(folder: Folder, area: Ingredients.Area, index: number, position: Vector3, random: Random)
	local ingredientId = area.ingredients[(index - 1) % #area.ingredients + 1]
	local sizeInfo = pickNodeSize(random)
	local size = sizeInfo.size
	local health = math.floor(area.nodeHealth * sizeInfo.health + 0.5)
	local node = part({
		Name = ("Node_%s_%d"):format(area.id, index),
		Size = Vector3.new(size, size * 0.8, size),
		CFrame = CFrame.new(position + Vector3.new(0, size * 0.35, 0)) * lowPolyAngles(random, 14),
		Color = area.accent:Lerp(Color3.new(1, 1, 1), (index % 4) * 0.12),
		Parent = folder,
	})
	attachLook(node, ingredientId, sizeInfo, position, random)
	node:SetAttribute("Area", area.id)
	node:SetAttribute("Ingredient", ingredientId)
	node:SetAttribute("DropMultiplier", sizeInfo.drop)
	node:SetAttribute("MaxHealth", health)
	node:SetAttribute("Health", health)
	node:SetAttribute("Broken", false)
	CollectionService:AddTag(node, NODE_TAG)
	nodes[node.Name] = node
end

local function buildArea(area: Ingredients.Area)
	local center = areaCenter(area.index)
	areaCenters[area.id] = center
	local random = Random.new(area.index * 1000)
	local folder = Instance.new("Folder")
	folder.Name = "Area_" .. area.id
	folder.Parent = world

	-- Boden
	part({
		Name = "Ground",
		Size = Vector3.new(AREA_SIZE, 4, AREA_SIZE),
		CFrame = CFrame.new(center - Vector3.new(0, 2, 0)),
		Color = area.ground,
		Parent = folder,
	})
	-- Deko passend zum Gebiet (SimDecor-Themen) außerhalb des Feldes
	local theme = SimDecor.ThemeFor(area.id)
	local palette = SimDecor.Palette(area, theme)
	for i = 1, 22 do
		local position = center + Vector3.new(random:NextNumber(-58, 58), 0, random:NextNumber(-48, 48))
		local inField = math.abs(position.X - center.X - 6) < FIELD_SIZE / 2 + 14 and math.abs(position.Z - center.Z + 6) < FIELD_SIZE / 2 + 14
		local nearGate = position.X < center.X - AREA_SIZE / 2 + 14 and math.abs(position.Z - center.Z) < GATE_WIDTH
		if not inField and not nearGate then
			if #theme.decor > 0 then
				SimDecor.Decor(theme.decor[(i - 1) % #theme.decor + 1], folder, position, palette, random)
			end
		end
	end

	-- Hohe Seitenwände (Norden/Süden) und Tor-Wand vorne (Westen)
	local eggX = center.X - AREA_SIZE / 2 + 22
	for _, side in { -1, 1 } do
		sideWall(folder, center, AREA_SIZE, side, area, random, if side == 1 then eggX else nil)
	end
	local frontX = center.X - AREA_SIZE / 2 + 3
	crossWall(folder, frontX, center, area, true, random)
	if area.index == #Ingredients.Areas then
		crossWall(folder, center.X + AREA_SIZE / 2 - 3, center, area, false, random)
	end
	sign(folder, ("%s %s"):format(area.icon, area.name), Vector3.new(frontX + 3.6, center.Y + GATE_HEIGHT + 7, center.Z), area.accent:Lerp(Color3.new(0, 0, 0), 0.3), 90)

	-- Tor (Startgebiet hat keins)
	if area.cost > 0 or area.level > 1 then
		local gate = part({
			Name = "Gate_" .. area.id,
			Size = Vector3.new(2, GATE_HEIGHT, GATE_WIDTH),
			CFrame = CFrame.new(Vector3.new(frontX, center.Y + GATE_HEIGHT / 2, center.Z)),
			Color = area.accent,
			Material = Enum.Material.Neon,
			Transparency = 0.55,
			Parent = folder,
		})
		gate:SetAttribute("Area", area.id)
		CollectionService:AddTag(gate, "AreaGate")
		local proximity = prompt(gate, ("Freischalten: 💰 %s"):format(NumberFormat.Compact(area.cost)), ("%s %s (ab Lv %d)"):format(area.icon, area.name, area.level), "UnlockPrompt")
		proximity:SetAttribute("Area", area.id)
	end

	-- Sammelfeld in der Mitte (leicht helleres Feld mit gestricheltem Rand)
	local fieldCenter = center + Vector3.new(6, 0, -6)
	part({
		Name = "Field",
		Size = Vector3.new(FIELD_SIZE, 0.2, FIELD_SIZE),
		CFrame = CFrame.new(fieldCenter + Vector3.new(0, 0.1, 0)),
		Color = area.ground:Lerp(Color3.fromRGB(110, 100, 90), 0.25),
		CanQuery = false,
		Parent = folder,
	})
	dashedBorder(folder, fieldCenter, FIELD_SIZE, FIELD_SIZE, Color3.fromRGB(200, 192, 170))
	-- Laternen an den Feldecken und am Tor
	for _, corner in { Vector3.new(-1, 0, -1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, 1) } do
		lantern(folder, fieldCenter + corner * (FIELD_SIZE / 2 + 4), area.glow)
	end
	for _, side in { -1, 1 } do
		lantern(folder, Vector3.new(center.X - AREA_SIZE / 2 + 9, center.Y, center.Z + side * (GATE_WIDTH / 2 + 3)), area.glow)
	end

	-- Platz für den Ei-Automaten (seitlich an der Nordwand, vorne beim Tor)
	local eggCenter = Vector3.new(eggX, center.Y, center.Z + AREA_SIZE / 2 - WALL_DEPTH - 16)

	-- Trittstein-Pfad rund um das Feld (nicht über den Ei-Platz)
	for i = 1, 70 do
		local angle = i / 70 * math.pi * 2 + random:NextNumber(-0.03, 0.03)
		local radius = FIELD_SIZE / 2 + random:NextNumber(7, 13)
		local x = math.cos(angle) * radius
		local z = math.sin(angle) * radius
		-- eckiger Pfad: auf das Quadrat drücken
		local scale = (FIELD_SIZE / 2 + 10) / math.max(math.abs(x), math.abs(z))
		local position = fieldCenter + Vector3.new(x * scale, 0, z * scale)
		local onEggPlot = math.abs(position.X - eggCenter.X) < 14 and math.abs(position.Z - eggCenter.Z) < 14
		if math.abs(position.Z - center.Z) < AREA_SIZE / 2 - WALL_DEPTH - 3 and not onEggPlot then
			local size = random:NextNumber(1.8, 3)
			part({
				Name = "Stone",
				Size = Vector3.new(size, 0.35, size),
				CFrame = CFrame.new(position + Vector3.new(0, 0.18, 0)) * CFrame.Angles(0, math.rad(random:NextNumber(0, 90)), 0),
				Color = Color3.fromRGB(105, 102, 112),
				CanCollide = false,
				CanQuery = false,
				Parent = folder,
			})
		end
	end

	-- Zutatenhaufen locker im Feld verteilt
	local nodeFolder = Instance.new("Folder")
	nodeFolder.Name = "Nodes"
	nodeFolder.Parent = folder
	local index = 0
	local cells = 5
	local cellSize = (FIELD_SIZE - 10) / cells
	for gx = 1, cells do
		for gz = 1, cells do
			if index < NODES_PER_AREA and random:NextNumber() < 0.85 then
				index += 1
				local offset = Vector3.new(
					-FIELD_SIZE / 2 + 5 + (gx - 0.5) * cellSize + random:NextNumber(-3, 3),
					0,
					-FIELD_SIZE / 2 + 5 + (gz - 0.5) * cellSize + random:NextNumber(-3, 3)
				)
				buildNode(nodeFolder, area, index, fieldCenter + offset, random)
			end
		end
	end

	-- Ei-Automat seitlich auf eigenem Platz (Richtung Nordwand)
	local eggId = area.id .. "_egg"
	local egg = Pets.Eggs[eggId]
	if egg then
		dashedBorder(folder, eggCenter, 22, 22, Color3.fromRGB(200, 192, 170))
		lantern(folder, eggCenter + Vector3.new(12, 0, -12), area.glow)
		local pedestal = part({
			Name = "EggPedestal",
			Size = Vector3.new(10, 2.5, 10),
			CFrame = CFrame.new(eggCenter + Vector3.new(0, 1.25, 0)),
			Color = Color3.fromRGB(70, 66, 78),
			Parent = folder,
		})
		local eggPart = part({
			Name = "Egg",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(7, 7, 7),
			CFrame = CFrame.new(eggCenter + Vector3.new(0, 6.5, 0)),
			Color = area.accent,
			Material = Enum.Material.SmoothPlastic,
			Parent = folder,
		})
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Scale = Vector3.new(1, 1.3, 1)
		mesh.Parent = eggPart
		-- Eigenes Ei-Modell aus ReplicatedStorage/Assets/Eggs/<eggId> (z. B. "garden_egg")
		local template = AssetLoader.Find("Eggs", eggId)
		if template and (template:IsA("Model") or template:IsA("BasePart")) then
			local look: Model
			if template:IsA("Model") then
				look = template:Clone()
			else
				look = Instance.new("Model")
				template:Clone().Parent = look
			end
			if look:FindFirstChildWhichIsA("BasePart", true) then
				for _, descendant in look:GetDescendants() do
					if descendant:IsA("BaseScript") or descendant:IsA("ModuleScript") then
						descendant:Destroy()
					elseif descendant:IsA("BasePart") then
						descendant.Anchored = true
						descendant.CanCollide = false
						descendant.CanQuery = false
					end
				end
				look.Name = "EggLook"
				look.WorldPivot = CFrame.new(look:GetPivot().Position)
				local _, size = look:GetBoundingBox()
				look:ScaleTo(look:GetScale() * 9 / math.max(size.Y, size.X * 1.2, size.Z * 1.2, 0.01))
				local box, boxSize = look:GetBoundingBox()
				look:PivotTo(look:GetPivot() + (eggCenter + Vector3.new(0, 2.5 + boxSize.Y / 2, 0) - box.Position))
				look.Parent = folder
				eggPart.Transparency = 1
			else
				look:Destroy()
			end
		end
		sign(folder, ("%s %s"):format(egg.icon, egg.name), eggCenter + Vector3.new(0, 13, 0), area.accent:Lerp(Color3.new(0, 0, 0), 0.35))
		local proximity = prompt(pedestal, ("Öffnen: 💰 %s"):format(NumberFormat.Compact(egg.price)), ("%s %s"):format(egg.icon, egg.name), "EggPrompt")
		proximity:SetAttribute("Egg", eggId)
		eggPart:SetAttribute("Egg", eggId)
		CollectionService:AddTag(eggPart, "EggMachine")
	end
end

-- Boss-Ruine: eigenes, abgeschlossenes Gebiet mit Altar in der Mitte (nur per Portal/Teleport)
local function buildBossArena()
	local folder = Instance.new("Folder")
	folder.Name = "BossRuin"
	folder.Parent = world
	local random = Random.new(666)
	local theme = { id = "boss", ground = rgb(62, 54, 72), accent = rgb(170, 70, 220), glow = rgb(190, 90, 255) } :: any
	part({
		Name = "Ground",
		Size = Vector3.new(AREA_SIZE, 4, AREA_SIZE),
		CFrame = CFrame.new(BOSS_CENTER - Vector3.new(0, 2, 0)),
		Color = theme.ground,
		Parent = folder,
	})
	for _, side in { -1, 1 } do
		sideWall(folder, BOSS_CENTER, AREA_SIZE, side, theme, random)
	end
	crossWall(folder, BOSS_CENTER.X - AREA_SIZE / 2 + 3, BOSS_CENTER, theme, false, random)
	crossWall(folder, BOSS_CENTER.X + AREA_SIZE / 2 - 3, BOSS_CENTER, theme, false, random)

	-- zerbrochene Steinplatten rund um den Altar
	for i = 1, 28 do
		local angle = i / 28 * math.pi * 2
		local radius = random:NextNumber(18, 34)
		local size = random:NextNumber(4, 7)
		part({
			Name = "Slab",
			Size = Vector3.new(size, 0.5, size * random:NextNumber(0.7, 1)),
			CFrame = CFrame.new(BOSS_CENTER + Vector3.new(math.cos(angle) * radius, 0.25, math.sin(angle) * radius))
				* CFrame.Angles(math.rad(random:NextNumber(-3, 3)), math.rad(random:NextNumber(0, 90)), math.rad(random:NextNumber(-3, 3))),
			Color = rgb(96, 90, 104):Lerp(theme.ground, random:NextNumber(0, 0.4)),
			CanQuery = false,
			Parent = folder,
		})
	end
	-- Altar in drei Stufen
	for step, size in { 30, 22, 15 } do
		part({
			Name = "Altar",
			Size = Vector3.new(size, 1, size),
			CFrame = CFrame.new(BOSS_CENTER + Vector3.new(0, step - 0.5, 0)) * CFrame.Angles(0, math.rad(45 * (step - 1)), 0),
			Color = rgb(84, 76, 96):Lerp(rgb(130, 120, 140), (step - 1) * 0.25),
			Parent = folder,
		})
	end
	-- Ring aus kaputten Säulen (manche umgekippt)
	for i = 1, 10 do
		local angle = i / 10 * math.pi * 2 + 0.2
		local position = BOSS_CENTER + Vector3.new(math.cos(angle) * 44, 0, math.sin(angle) * 44)
		local height = random:NextNumber(8, 20)
		local stone = rgb(120, 112, 130):Lerp(theme.ground, random:NextNumber(0, 0.3))
		if i % 4 == 0 then
			part({
				Name = "FallenPillar",
				Size = Vector3.new(3.4, height, 3.4),
				CFrame = CFrame.new(position + Vector3.new(0, 1.7, 0)) * CFrame.Angles(0, angle, math.rad(88)),
				Color = stone,
				Parent = folder,
			})
		else
			part({
				Name = "Pillar",
				Size = Vector3.new(3.4, height, 3.4),
				CFrame = CFrame.new(position + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, math.rad(random:NextNumber(0, 90)), math.rad(random:NextNumber(-4, 4))),
				Color = stone,
				Parent = folder,
			})
			part({
				Name = "Capital",
				Size = Vector3.new(5, 1.2, 5),
				CFrame = CFrame.new(position + Vector3.new(0, height + 0.4, 0)) * CFrame.Angles(math.rad(random:NextNumber(-8, 8)), math.rad(random:NextNumber(0, 90)), 0),
				Color = stone:Lerp(Color3.new(1, 1, 1), 0.1),
				Parent = folder,
			})
			lantern(folder, position + Vector3.new(math.cos(angle) * -5, 0, math.sin(angle) * -5), theme.glow)
		end
	end
	sign(folder, "👹 Boss-Ruine", BOSS_CENTER + Vector3.new(-AREA_SIZE / 2 + 9, 10, 0), rgb(110, 50, 150), 90)

	local portal = part({
		Name = "HubPortal",
		Size = Vector3.new(10, 12, 2),
		CFrame = CFrame.new(BOSS_CENTER + Vector3.new(-AREA_SIZE / 2 + 14, 6, 0)) * CFrame.Angles(0, math.rad(90), 0),
		Color = rgb(255, 170, 60),
		Material = Enum.Material.Neon,
		Transparency = 0.3,
		CanCollide = false,
		Parent = folder,
	})
	prompt(portal, "Zurück zum Start-Platz", "🏠 Portal", "HubPrompt")
	bossSpawn = CFrame.new(BOSS_CENTER + Vector3.new(-AREA_SIZE / 2 + 24, 4, 0)) * CFrame.Angles(0, math.rad(-90), 0)
end

-- Event-Hof: kleines Feld mit Event-Zutaten (nur während des Events gebaut, ohne Tor)
local function buildFestFarm()
	local field = Ingredients.EventField
	local folder = Instance.new("Folder")
	folder.Name = "EventFarm"
	folder.Parent = world
	local random = Random.new(1031)
	local center = FEST_CENTER
	part({
		Name = "Ground",
		Size = Vector3.new(AREA_SIZE, 4, AREA_SIZE),
		CFrame = CFrame.new(center - Vector3.new(0, 2, 0)),
		Color = field.ground,
		Parent = folder,
	})
	for _, side in { -1, 1 } do
		sideWall(folder, center, AREA_SIZE, side, field, random)
	end
	crossWall(folder, center.X - AREA_SIZE / 2 + 3, center, field, false, random)
	crossWall(folder, center.X + AREA_SIZE / 2 - 3, center, field, false, random)
	-- Deko wie im Kürbisacker (Kürbisse, Heuballen, Vogelscheuchen) außerhalb des Feldes
	local theme = SimDecor.ThemeFor("pumpkin")
	local palette = SimDecor.Palette(field, theme)
	for i = 1, 26 do
		local position = center + Vector3.new(random:NextNumber(-56, 56), 0, random:NextNumber(-46, 46))
		local inField = math.abs(position.X - center.X) < FIELD_SIZE / 2 + 10 and math.abs(position.Z - center.Z) < FIELD_SIZE / 2 + 10
		local nearPortal = position.X < center.X - AREA_SIZE / 2 + 26 and math.abs(position.Z - center.Z) < 16
		if not inField and not nearPortal and #theme.decor > 0 then
			SimDecor.Decor(theme.decor[(i - 1) % #theme.decor + 1], folder, position, palette, random)
		end
	end
	-- Feld mit gestricheltem Rand und Laternen
	part({
		Name = "Field",
		Size = Vector3.new(FIELD_SIZE, 0.2, FIELD_SIZE),
		CFrame = CFrame.new(center + Vector3.new(0, 0.1, 0)),
		Color = field.ground:Lerp(Color3.fromRGB(150, 110, 60), 0.3),
		CanQuery = false,
		Parent = folder,
	})
	dashedBorder(folder, center, FIELD_SIZE, FIELD_SIZE, Color3.fromRGB(255, 190, 110))
	for _, corner in { Vector3.new(-1, 0, -1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, 1) } do
		lantern(folder, center + corner * (FIELD_SIZE / 2 + 4), field.glow)
	end
	-- Haufen mit Event-Zutaten (4 x 4 Raster, leicht verschoben)
	local columns = 4
	for index = 1, FEST_NODES do
		local col = (index - 1) % columns
		local row = (index - 1) // columns
		local spacing = FIELD_SIZE / columns
		local position = center
			+ Vector3.new((col - (columns - 1) / 2) * spacing + random:NextNumber(-3, 3), 0, (row - (columns - 1) / 2) * spacing + random:NextNumber(-3, 3))
		buildNode(folder, field, index, position, random)
		local node = nodes[("Node_%s_%d"):format(field.id, index)]
		if node then
			node:SetAttribute("EventField", true)
		end
	end
	sign(folder, ("%s %s"):format(field.icon, field.name), center + Vector3.new(-AREA_SIZE / 2 + 9, 10, 0), rgb(200, 100, 30), 90)
	local portal = part({
		Name = "HubPortal",
		Size = Vector3.new(10, 12, 2),
		CFrame = CFrame.new(center + Vector3.new(-AREA_SIZE / 2 + 14, 6, 0)) * CFrame.Angles(0, math.rad(90), 0),
		Color = rgb(255, 170, 60),
		Material = Enum.Material.Neon,
		Transparency = 0.3,
		CanCollide = false,
		Parent = folder,
	})
	prompt(portal, "Zurück zum Start-Platz", "🏠 Portal", "HubPrompt")
	festSpawn = CFrame.new(center + Vector3.new(-AREA_SIZE / 2 + 24, 4, 0)) * CFrame.Angles(0, math.rad(-90), 0)
end

local function buildWorld()
	world = Instance.new("Folder")
	world.Name = "SimWorld"
	world.Parent = Workspace
	local random = Random.new(7)

	-- Hub: Platz mit Portal zurück ins Café, Wände rundherum, Ausgang nach Osten ins erste Gebiet
	local hub = Instance.new("Folder")
	hub.Name = "Hub"
	hub.Parent = world
	local hubArea = Ingredients.Areas[1]
	part({
		Name = "Ground",
		Size = Vector3.new(HUB_SIZE, 4, AREA_SIZE),
		CFrame = CFrame.new(ORIGIN - Vector3.new(0, 2, 0)),
		Color = Color3.fromRGB(78, 74, 84),
		Parent = hub,
	})
	for _, side in { -1, 1 } do
		sideWall(hub, ORIGIN, HUB_SIZE, side, hubArea, random)
	end
	crossWall(hub, ORIGIN.X - HUB_SIZE / 2 + 3, ORIGIN, nil, false, random)
	sign(hub, "🧟 Zutaten-Welt", ORIGIN + Vector3.new(-HUB_SIZE / 2 + 9, 10, 0), rgb(110, 80, 150), 90)

	local portal = part({
		Name = "CafePortal",
		Size = Vector3.new(10, 12, 2),
		CFrame = CFrame.new(ORIGIN + Vector3.new(-HUB_SIZE / 2 + 14, 6, 0)) * CFrame.Angles(0, math.rad(90), 0),
		Color = rgb(255, 170, 60),
		Material = Enum.Material.Neon,
		Transparency = 0.3,
		CanCollide = false,
		Parent = hub,
	})
	prompt(portal, "Zurück ins Café", "🏠 Portal", "CafePrompt")

	hubSpawn = CFrame.new(ORIGIN + Vector3.new(0, 4, 0)) * CFrame.Angles(0, math.rad(-90), 0)
	for _, side in { -1, 1 } do
		lantern(hub, ORIGIN + Vector3.new(-HUB_SIZE / 2 + 14, 0, side * 9), Color3.fromRGB(255, 160, 70))
		lantern(hub, ORIGIN + Vector3.new(HUB_SIZE / 2 - 6, 0, side * 14), Color3.fromRGB(255, 160, 70))
	end

	-- Portal zur Boss-Ruine (Nordseite des Start-Platzes)
	local bossPortal = part({
		Name = "BossPortal",
		Size = Vector3.new(10, 12, 2),
		CFrame = CFrame.new(ORIGIN + Vector3.new(8, 6, 40)),
		Color = rgb(170, 70, 220),
		Material = Enum.Material.Neon,
		Transparency = 0.3,
		CanCollide = false,
		Parent = hub,
	})
	prompt(bossPortal, "Zur Boss-Ruine", "👹 Portal", "BossPrompt")
	sign(hub, "👹 Boss-Ruine", ORIGIN + Vector3.new(8, 14, 40), rgb(110, 50, 150))

	for _, area in Ingredients.Areas do
		buildArea(area)
	end
	buildBossArena()

	-- Portal zum Event-Hof (Südseite des Start-Platzes), nur während des Events
	if EventPass.IsActive() then
		local festPortal = part({
			Name = "FestPortal",
			Size = Vector3.new(10, 12, 2),
			CFrame = CFrame.new(ORIGIN + Vector3.new(8, 6, -40)),
			Color = rgb(255, 130, 30),
			Material = Enum.Material.Neon,
			Transparency = 0.3,
			CanCollide = false,
			Parent = hub,
		})
		prompt(festPortal, "Zum Kürbis-Hof", "🎃 Portal", "FestPrompt")
		sign(hub, "🎃 Kürbis-Hof (Event)", ORIGIN + Vector3.new(8, 14, -40), rgb(200, 100, 30))
		buildFestFarm()
	end
end

---------------------------------------------------------------------
-- Pets & Zutaten
---------------------------------------------------------------------
local function MonetizationService(): any
	return require(script.Parent.MonetizationService)
end

local function hasPass(player: Player?, key: string): boolean
	return player ~= nil and (MonetizationService():HasPass(player, key) or player:GetAttribute("Pass_" .. key) == true)
end

-- Zusatzwürfe beim Ei-Öffnen: Glücks-Boost (Server) + Glückspilz-Pass
local function luckRolls(player: Player): number
	return (if MultiplayerService:HasLuck() then 1 else 0) + (if hasPass(player, "lucky") then 1 else 0)
end

local function maxEquipped(data: any, player: Player?): number
	local Monetization = require(Shared.Configs.Monetization)
	return Pets.MaxEquipped + Upgrades.PetSlots(data.upgrades) + (if hasPass(player, "petSlots") then Monetization.PetSlotsBonus else 0)
end

local function updatePetAttributes(player: Player)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	-- Pet-Ids für die Darstellung, goldene mit "*" am Ende
	local ids = {}
	for _, uid in data.pets.equipped do
		local owned = data.pets.list[uid]
		if owned then
			table.insert(ids, owned.id .. (if owned.golden then "*" else ""))
		end
	end
	player:SetAttribute("EquippedPets", table.concat(ids, ","))
	player:SetAttribute("PetPower", Pets.EquippedPower(data.pets))
end

local function addIngredient(player: Player, id: string, amount: number)
	local data = DataService:GetData(player)
	if not data or amount <= 0 then
		return
	end
	data.ingredients[id] = math.min(Ingredients.MaxStack, (data.ingredients[id] or 0) + amount)
	markDirty(player, "ingredients")
	GameEvents.Fire(player, "gather", amount, { ingredient = id })
end

-- Pet-Index: neu entdeckt -> merken und Toxin schenken
local function discover(player: Player, data: any, petId: string, golden: boolean?)
	local key = Pets.IndexKey(petId, golden)
	if data.petIndex[key] then
		return
	end
	data.petIndex[key] = true
	DataService:Replicate(player, "petIndex")
	CurrencyService:AddToxin(player, Pets.IndexReward * (if golden then 3 else 1), "petIndex")
end

local function addPet(player: Player, petId: string, golden: boolean?): string?
	local data = DataService:GetData(player)
	if not data then
		return nil
	end
	local uid = "p" .. data.pets.nextUid
	data.pets.nextUid += 1
	data.pets.list[uid] = { id = petId, golden = if golden then true else nil }
	discover(player, data, petId, golden)
	if #data.pets.equipped < maxEquipped(data, player) then
		table.insert(data.pets.equipped, uid)
	end
	DataService:Replicate(player, "pets")
	updatePetAttributes(player)
	return uid
end

-- Seltene Pets dem ganzen Server melden
local function announcePet(player: Player, petId: string, golden: boolean?)
	local pet = Pets.List[petId]
	if pet and (Pets.RarityOrder[pet.rarity] or 0) >= Social.AnnounceRarity then
		MultiplayerService:Announce(
			("🎉 %s hat %s%s (%s) bekommen!"):format(player.DisplayName, if golden then "✨ " else "", pet.name, Pets.Rarities[pet.rarity].name),
			"pet"
		)
	end
end

local function countPets(data: any): number
	local count = 0
	for _ in data.pets.list do
		count += 1
	end
	return count
end

---------------------------------------------------------------------
-- Remotes / Prompts
---------------------------------------------------------------------
local function unlockArea(player: Player, areaId: any): (boolean, string?)
	local data = DataService:GetData(player)
	local area = type(areaId) == "string" and Ingredients.GetArea(areaId)
	if not data or not area then
		return false, "Unbekanntes Gebiet"
	end
	if data.sim.unlocked[area.id] then
		return false, "Schon freigeschaltet"
	end
	local previous = Ingredients.Areas[area.index - 1]
	if previous and not data.sim.unlocked[previous.id] then
		return false, ("Erst %s %s freischalten"):format(previous.icon, previous.name)
	end
	if data.level < area.level then
		return false, ("%s %s ab Café-Level %d"):format(area.icon, area.name, area.level)
	end
	if area.cost > 0 and not CurrencyService:SpendCash(player, area.cost, "area:" .. area.id) then
		return false, ("Nicht genug Cash (%s nötig)"):format(NumberFormat.Compact(area.cost))
	end
	data.sim.unlocked[area.id] = true
	DataService:Replicate(player, "sim")
	Net.Effect(player, "sound", { name = "LevelUp" })
	return true, ("%s %s freigeschaltet!"):format(area.icon, area.name)
end

local function hatchEgg(player: Player, eggId: any): (boolean, string?, any)
	local data = DataService:GetData(player)
	local egg = type(eggId) == "string" and Pets.Eggs[eggId]
	if not data or not egg then
		return false, "Unbekanntes Ei", nil
	end
	if not data.sim.unlocked[egg.area] then
		return false, "Erst das Gebiet freischalten", nil
	end
	if countPets(data) >= Pets.MaxInventory then
		return false, ("Pet-Inventar voll (%d). Lass im 🐾-Menü Pets frei."):format(Pets.MaxInventory), nil
	end
	-- Pass "3× Öffnen": bis zu 3 Eier auf einmal (so viele, wie Geld und Platz reichen)
	local Monetization = require(Shared.Configs.Monetization)
	local count = 1
	if hasPass(player, "tripleHatch") then
		local space = Pets.MaxInventory - countPets(data)
		local affordable = if egg.price > 0 then math.floor((data.cash or 0) / egg.price) else Monetization.TripleHatchCount
		count = math.clamp(math.min(space, affordable), 1, Monetization.TripleHatchCount)
	end
	if not CurrencyService:SpendCash(player, egg.price * count, "egg:" .. egg.id) then
		return false, ("Nicht genug Cash (%s nötig)"):format(NumberFormat.Compact(egg.price)), nil
	end
	local luck = luckRolls(player)
	local list = {}
	for _ = 1, count do
		local petId = Pets.Roll(egg.id, luck)
		if petId then
			local isNew = not data.petIndex[petId]
			addPet(player, petId)
			announcePet(player, petId, false)
			GameEvents.Fire(player, "hatch", 1, { petId = petId })
			table.insert(list, { petId = petId, new = isNew })
		end
	end
	if #list == 0 then
		return false, "Fehler beim Öffnen", nil
	end
	local first = Pets.List[list[1].petId]
	local text = if #list == 1
		then ("%s geschlüpft! (%s)"):format(first.name, Pets.Rarities[first.rarity].name)
		else ("%d Pets geschlüpft!"):format(#list)
	return true, text, { petId = list[1].petId, egg = egg.id, new = list[1].new, list = list }
end

local function setEquipped(player: Player, uid: any, equip: any): (boolean, string?)
	local data = DataService:GetData(player)
	if not data or type(uid) ~= "string" or type(equip) ~= "boolean" or not data.pets.list[uid] then
		return false, "Ungültiges Pet"
	end
	local index = table.find(data.pets.equipped, uid)
	if equip then
		if index then
			return true, nil
		end
		if #data.pets.equipped >= maxEquipped(data, player) then
			return false, ("Maximal %d Pets ausgerüstet (mehr über 🐾 Pet-Leinen im Shop)"):format(maxEquipped(data, player))
		end
		table.insert(data.pets.equipped, uid)
	elseif index then
		table.remove(data.pets.equipped, index)
	end
	DataService:Replicate(player, "pets")
	updatePetAttributes(player)
	return true, nil
end

-- Die stärksten Pets automatisch ausrüsten
local function equipBest(player: Player): (boolean, string?)
	local data = DataService:GetData(player)
	if not data then
		return false, nil
	end
	local list = {}
	for uid, owned in data.pets.list do
		if Pets.List[owned.id] then
			table.insert(list, { uid = uid, power = Pets.PowerOf(owned) })
		end
	end
	table.sort(list, function(a, b)
		return a.power > b.power
	end)
	data.pets.equipped = {}
	for i = 1, math.min(#list, maxEquipped(data, player)) do
		table.insert(data.pets.equipped, list[i].uid)
	end
	DataService:Replicate(player, "pets")
	updatePetAttributes(player)
	return true, "Die stärksten Pets sind ausgerüstet"
end

local function releasePet(player: Player, uid: any): (boolean, string?)
	local data = DataService:GetData(player)
	if not data or type(uid) ~= "string" or not data.pets.list[uid] then
		return false, "Ungültiges Pet"
	end
	if countPets(data) <= 1 then
		return false, "Dein letztes Pet bleibt bei dir"
	end
	local index = table.find(data.pets.equipped, uid)
	if index then
		table.remove(data.pets.equipped, index)
	end
	data.pets.list[uid] = nil
	DataService:Replicate(player, "pets")
	updatePetAttributes(player)
	return true, "Pet freigelassen"
end

-- Alle möglichen Dreiergruppen gleicher Pets zu goldenen verschmelzen
local function fusePets(player: Player): (boolean, string?)
	local data = DataService:GetData(player)
	if not data then
		return false, nil
	end
	local options = Pets.FusionOptions(data.pets)
	local made = {}
	for petId, times in options do
		for _ = 1, times do
			-- 3 nicht-goldene Pets dieser Art entfernen (nicht ausgerüstete zuerst)
			local removed = 0
			for _, preferEquipped in { false, true } do
				for uid, owned in data.pets.list do
					if removed < Pets.FuseCount and owned.id == petId and not owned.golden then
						local equippedIndex = table.find(data.pets.equipped, uid)
						if (equippedIndex ~= nil) == preferEquipped then
							if equippedIndex then
								table.remove(data.pets.equipped, equippedIndex)
							end
							data.pets.list[uid] = nil
							removed += 1
						end
					end
				end
			end
			addPet(player, petId, true)
			announcePet(player, petId, true)
			table.insert(made, Pets.List[petId].name)
		end
	end
	if #made == 0 then
		return false, ("Du brauchst %d gleiche Pets zum Verschmelzen"):format(Pets.FuseCount)
	end
	DataService:Replicate(player, "pets")
	updatePetAttributes(player)
	Net.Effect(player, "sound", { name = "LevelUp" })
	return true, ("✨ %d goldene Pets entstanden: %s"):format(#made, table.concat(made, ", "))
end

-- Direkt in ein freigeschaltetes Gebiet (oder den Hub) springen
local function teleportTo(player: Player, areaId: any): (boolean, string?)
	local data = DataService:GetData(player)
	local character = player.Character
	if not data or not character or not inSim[player] then
		return false, "Nur in der Zutaten-Welt möglich"
	end
	if areaId == "hub" then
		character:PivotTo(hubSpawn)
		return true, nil
	end
	if areaId == "boss" then
		character:PivotTo(bossSpawn)
		return true, "👹 Boss-Ruine"
	end
	if areaId == "festfarm" then
		if not festSpawn or not EventPass.IsActive() then
			return false, "Der Kürbis-Hof ist nur während des Kürbis-Fests offen"
		end
		character:PivotTo(festSpawn :: CFrame)
		return true, "🎃 Kürbis-Hof"
	end
	local area = type(areaId) == "string" and Ingredients.GetArea(areaId)
	if not area or not data.sim.unlocked[area.id] then
		return false, "Dieses Gebiet ist noch gesperrt"
	end
	local center = areaCenters[area.id]
	if not center then
		return false, nil
	end
	character:PivotTo(CFrame.new(center + Vector3.new(-AREA_SIZE / 2 + 16, 4, 0)) * CFrame.Angles(0, math.rad(-90), 0))
	data.sim.lastArea = area.id
	return true, ("%s %s"):format(area.icon, area.name)
end

local function setPetTarget(player: Player, nodeName: any): (boolean, string?)
	if not inSim[player] or type(nodeName) ~= "string" then
		return false, nil
	end
	local node = nodes[nodeName]
	local data = DataService:GetData(player)
	if not node or not data then
		return false, nil
	end
	if not data.sim.unlocked[node:GetAttribute("Area")] and not node:GetAttribute("Boss") and not node:GetAttribute("EventField") then
		return false, "Dieses Gebiet ist noch gesperrt"
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and (node.Position - root.Position).Magnitude > AUTO_TARGET_RANGE * 2 then
		return false, "Zu weit weg – geh etwas näher ran"
	end
	if node:GetAttribute("Broken") == true then
		return false, nil
	end
	player:SetAttribute("PetTarget", nodeName)
	return true, nil
end

-- Für den Tausch: Index, Anzeige und Replikation nach Änderungen an data.pets
function SimWorldService:RefreshPets(player: Player)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	for _, owned in data.pets.list do
		discover(player, data, owned.id, owned.golden)
	end
	DataService:Replicate(player, "pets")
	updatePetAttributes(player)
end

-- Studio-Befehl /pet: Pet direkt geben (ohne Ei, ohne Kosten)
function SimWorldService:GivePet(player: Player, petId: string, golden: boolean?): boolean
	if not Pets.List[petId] then
		return false
	end
	return addPet(player, petId, golden) ~= nil
end

function SimWorldService:AnnouncePet(player: Player, petId: string, golden: boolean?)
	announcePet(player, petId, golden)
end

---------------------------------------------------------------------
-- Reisen
---------------------------------------------------------------------
local function leaveSim(player: Player)
	inSim[player] = nil
	player:SetAttribute("InSim", false)
	player:SetAttribute("PetTarget", nil)
	if player.Character then
		player.Character:Destroy()
		player.Character = nil
	end
	local plot = PlotService:GetPlot(player)
	if plot and plot.PrimaryPart then
		player.ReplicationFocus = plot.PrimaryPart
	end
end

local function spawnInSim(player: Player)
	player:LoadCharacter()
	local character = player.Character or player.CharacterAdded:Wait()
	if not character then
		return
	end
	character:PivotTo(hubSpawn)
	player.ReplicationFocus = nil
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Died:Connect(function()
			task.wait(3)
			if inSim[player] and player.Parent == Players then
				spawnInSim(player)
			end
		end)
	end
end

local function travelToSim(player: Player): (boolean, string?)
	if inSim[player] then
		return true, nil
	end
	if not DataService:GetData(player) then
		return false, "Daten nicht geladen"
	end
	inSim[player] = true
	player:SetAttribute("InSim", true)
	updatePetAttributes(player)
	task.spawn(spawnInSim, player)
	return true, nil
end

local function travelToCafe(player: Player): (boolean, string?)
	if not inSim[player] then
		return true, nil
	end
	leaveSim(player)
	return true, nil
end

---------------------------------------------------------------------
-- Ansagen und Boss
---------------------------------------------------------------------
local function bestArea(data: any): Ingredients.Area
	local best = Ingredients.Areas[1]
	for _, area in Ingredients.Areas do
		if data.sim.unlocked[area.id] and area.index > best.index then
			best = area
		end
	end
	return best
end

-- Zutaten für die (bis zu) 4 neuesten freigeschalteten Gerichte, die man auch kochen kann
local BOSS_RECIPE_COUNT = 4
local function neededIngredients(data: any): { string }
	local Recipes = require(Shared.Configs.Recipes)
	local Furniture = require(Shared.Configs.Furniture)
	local CookingUtil = require(Shared.Util.CookingUtil)
	local stoves = {}
	for _, object in (data.plot and data.plot.objects) or {} do
		local item = Furniture.Items[object.id]
		if item and item.objectType == "Stove" then
			table.insert(stoves, object.id)
		end
	end
	local candidates = {}
	for _, recipe in Recipes.List do
		if recipe.source ~= "Event" and not Recipes.GetLockReason(recipe, data.level, data.unlockedRecipes) then
			local cookable = #stoves == 0
			for _, stoveId in stoves do
				if CookingUtil.CanCook(stoveId, recipe) then
					cookable = true
					break
				end
			end
			if cookable then
				table.insert(candidates, recipe)
			end
		end
	end
	table.sort(candidates, function(a, b)
		return (a.level or 1) > (b.level or 1)
	end)
	local need: { [string]: boolean } = {}
	for index = 1, math.min(BOSS_RECIPE_COUNT, #candidates) do
		for id in candidates[index].ingredients or {} do
			need[id] = true
		end
	end
	local list = {}
	for id in need do
		if Ingredients.List[id] then table.insert(list, id) end
	end
	table.sort(list, function(a, b) return (data.ingredients[a] or 0) < (data.ingredients[b] or 0) end)
	return list
end

local function rewardBoss(damage: { [Player]: number })
	local total = 0
	local topPlayer, topDamage = nil, 0
	for player, dealt in damage do
		total += dealt
		if dealt > topDamage then
			topPlayer, topDamage = player, dealt
		end
	end
	if total <= 0 then
		return
	end
	local boss = Social.Boss
	for player, dealt in damage do
		local data = DataService:GetData(player)
		if player.Parent == Players and data and dealt > 0 then
			local share = dealt / total
			local area = bestArea(data)
			local multiplier = MultiplayerService:IngredientMultiplier(player)
			local parts = {}
			-- Zutaten für die eigenen freigeschalteten Rezepte (bis zu 6 Sorten, die knappsten zuerst);
			-- ohne Rezepte mit Zutaten: wie früher die Zutaten des besten Gebiets
			local rewardIds = neededIngredients(data)
			while #rewardIds > Social.Boss.ingredientKinds do
				table.remove(rewardIds)
			end
			if #rewardIds == 0 then
				rewardIds = area.ingredients
			end
			for _, ingredientId in rewardIds do
				local amount = math.floor((boss.ingredientBase + boss.ingredientShare * share) * multiplier + 0.5)
				addIngredient(player, ingredientId, amount)
				local ingredient = Ingredients.List[ingredientId]
				table.insert(parts, ("%d× %s"):format(amount, ingredient and ingredient.icon or "?"))
			end
			local toxin = boss.toxinBase + math.floor(boss.toxinShare * share + 0.5)
			CurrencyService:AddToxin(player, toxin, "boss")
			GameEvents.Fire(player, "boss", 1, { share = share })
			local eggText = ""
			if player == topPlayer or math.random() < boss.eggChance then
				local eggId = area.id .. "_egg"
				if Pets.Eggs[eggId] and countPets(data) < Pets.MaxInventory then
					local petId = Pets.Roll(eggId, luckRolls(player))
					if petId then
						addPet(player, petId)
						local pet = Pets.List[petId]
						eggText = ("  ·  🥚 Gratis-Ei: %s"):format(pet.name)
						announcePet(player, petId, false)
					end
				end
			end
			Net.Notify(
				player,
				("👹 Boss besiegt! Dein Anteil: %d %%  ·  +%d 🧪  ·  %s%s"):format(math.floor(share * 100 + 0.5), toxin, table.concat(parts, "  "), eggText),
				"levelup"
			)
			Net.Effect(player, "sound", { name = "LevelUp" })
		end
	end
end

local function endBoss(defeated: boolean)
	local node = bossNode
	if not node then
		return
	end
	bossNode = nil
	local damage = bossDamage
	bossDamage = {}
	nodes[node.Name] = nil
	contributors[node] = nil
	looks[node] = nil
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("PetTarget") == node.Name then
			player:SetAttribute("PetTarget", nil)
		end
	end
	node:Destroy()
	nextBossAt = os.time() + Social.Boss.interval
	Workspace:SetAttribute("BossActive", false)
	Workspace:SetAttribute("BossNextAt", nextBossAt)
	if defeated then
		MultiplayerService:Announce(("%s Der %s wurde besiegt! Belohnungen sind verteilt."):format(Social.Boss.icon, Social.Boss.name), "boss")
		rewardBoss(damage)
	else
		MultiplayerService:Announce(("%s Der %s ist entkommen … beim nächsten Mal!"):format(Social.Boss.icon, Social.Boss.name), "boss")
	end
end

-- Boss erscheinen lassen (auch per Studio-Befehl /boss)
function SimWorldService:SpawnBoss()
	if bossNode then
		return
	end
	local totalPower = 0
	for _, player in Players:GetPlayers() do
		local data = DataService:GetData(player)
		if data then
			totalPower += Pets.EquippedPower(data.pets)
		end
	end
	local health = math.max(Social.Boss.minHealth, math.floor(totalPower * Social.Boss.healthPerPower))
	local size = 14
	local ground = BOSS_CENTER + Vector3.new(0, 3, 0) -- oberste Altarstufe
	local node = part({
		Name = "Node_boss",
		Size = Vector3.new(size, size * 0.8, size),
		CFrame = CFrame.new(ground + Vector3.new(0, size * 0.35, 0)) * CFrame.Angles(math.rad(12), math.rad(30), math.rad(-8)),
		Color = rgb(150, 60, 200),
		Parent = world:FindFirstChild("BossRuin") or world,
	})
	local sizeInfo = { id = "boss", name = "Boss", size = size, health = 1, drop = 1, weight = 0 } :: Ingredients.NodeSize
	attachLook(node, "boss", sizeInfo, ground, Random.new())
	node:SetAttribute("Area", "boss")
	node:SetAttribute("Boss", true)
	node:SetAttribute("Label", ("%s %s"):format(Social.Boss.icon, Social.Boss.name))
	node:SetAttribute("MaxHealth", health)
	node:SetAttribute("Health", health)
	node:SetAttribute("Broken", false)
	CollectionService:AddTag(node, NODE_TAG)
	nodes[node.Name] = node
	bossNode = node
	bossDamage = {}
	bossEndsAt = os.time() + Social.Boss.duration
	Workspace:SetAttribute("BossActive", true)
	Workspace:SetAttribute("BossEndsAt", bossEndsAt)
	MultiplayerService:Announce(
		("%s Ein %s ist in der Boss-Ruine erschienen! Hin: 🗺️ Gebiete → Boss-Ruine"):format(Social.Boss.icon, Social.Boss.name),
		"boss"
	)
end

---------------------------------------------------------------------
-- Abbauen
---------------------------------------------------------------------
local function nodeAlive(node: BasePart): boolean
	return node:GetAttribute("Broken") ~= true
end

local function breakNode(node: BasePart)
	if node:GetAttribute("Boss") then
		endBoss(true)
		return
	end
	node:SetAttribute("Broken", true)
	node.Transparency = 1
	node.CanCollide = false
	local look = looks[node]
	if look then
		look.Parent = nil
	end
	local area = Ingredients.GetArea(node:GetAttribute("Area")) or (if node:GetAttribute("EventField") then Ingredients.EventField else nil)
	local ingredientId = node:GetAttribute("Ingredient")
	local helpers = contributors[node] or {}
	contributors[node] = nil
	if area and type(ingredientId) == "string" then
		for helper in helpers do
			if helper.Parent == Players and inSim[helper] then
				local amount = math.floor(
					math.random(area.drop[1], area.drop[2])
						* (tonumber(node:GetAttribute("DropMultiplier")) or 1)
						* MultiplayerService:IngredientMultiplier(helper)
						+ 0.5
				)
				addIngredient(helper, ingredientId, amount)
				local ingredient = Ingredients.List[ingredientId]
				Net.Effect(helper, "gather", { position = node.Position + Vector3.new(0, 3, 0), amount = amount, icon = ingredient and ingredient.icon or "?", ingredient = ingredientId })
			end
		end
	end
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("PetTarget") == node.Name then
			player:SetAttribute("PetTarget", nil)
		end
	end
	task.delay(RESPAWN_TIME, function()
		node:SetAttribute("Health", node:GetAttribute("MaxHealth"))
		node:SetAttribute("Broken", false)
		local look = looks[node]
		node.Transparency = if look then 1 else 0
		node.CanCollide = true
		if look then
			look.Parent = node
		end
	end)
end

-- In welchem Gebiet steht der Spieler gerade?
local function areaAt(position: Vector3): Ingredients.Area?
	for _, area in Ingredients.Areas do
		local center = areaCenters[area.id]
		if center and math.abs(position.X - center.X) <= AREA_SIZE / 2 and math.abs(position.Z - center.Z) <= AREA_SIZE / 2 then
			return area
		end
	end
	return nil
end

local function tickPlayer(player: Player)
	local data = DataService:GetData(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not data or not root then
		return
	end
	local currentArea = areaAt(root.Position)
	if currentArea and data.sim.unlocked[currentArea.id] then
		data.sim.lastArea = currentArea.id
	end

	local target = nodes[player:GetAttribute("PetTarget") or ""]
	if target and (not nodeAlive(target) or (target.Position - root.Position).Magnitude > AUTO_TARGET_RANGE * 2) then
		target = nil
		player:SetAttribute("PetTarget", nil)
	end
	if not target then
		-- automatisch die nächste Quelle in einem freigeschalteten Gebiet
		local best, bestDistance = nil, AUTO_TARGET_RANGE
		for _, node in nodes do
			if nodeAlive(node) and (data.sim.unlocked[node:GetAttribute("Area")] or node:GetAttribute("Boss") or node:GetAttribute("EventField")) then
				local distance = (node.Position - root.Position).Magnitude
				if distance < bestDistance then
					best, bestDistance = node, distance
				end
			end
		end
		if best then
			target = best
			player:SetAttribute("PetTarget", best.Name)
		end
	end
	if not target then
		return
	end
	local power = Pets.EquippedPower(data.pets)
	if power <= 0 then
		return
	end
	local helpers = contributors[target]
	if not helpers then
		helpers = {}
		contributors[target] = helpers
	end
	helpers[player] = true
	if target == bossNode then
		bossDamage[player] = (bossDamage[player] or 0) + power * TICK
	end
	local health = (target:GetAttribute("Health") or 0) - power * TICK
	if health <= 0 then
		breakNode(target)
	else
		target:SetAttribute("Health", health)
	end
end

---------------------------------------------------------------------
-- Offline-Sammeln
---------------------------------------------------------------------
local function offlineGather(player: Player, data: any, offlineSeconds: number)
	local seconds = math.min(offlineSeconds, Ingredients.OfflineMaxSeconds)
	local area = Ingredients.GetArea(data.sim.lastArea or "garden") or Ingredients.Areas[1]
	local power = Pets.EquippedPower(data.pets)
	if seconds < 60 or power <= 0 or not data.sim.unlocked[area.id] then
		return
	end
	local breaks = math.floor(power * seconds * Ingredients.OfflineRate / area.nodeHealth)
	if breaks <= 0 then
		return
	end
	local average = (area.drop[1] + area.drop[2]) / 2
	local total = math.floor(breaks * average)
	local parts = {}
	for index, ingredientId in area.ingredients do
		local share = math.floor(total / #area.ingredients + (if index == 1 then total % #area.ingredients else 0))
		if share > 0 then
			data.ingredients[ingredientId] = math.min(Ingredients.MaxStack, (data.ingredients[ingredientId] or 0) + share)
			local ingredient = Ingredients.List[ingredientId]
			table.insert(parts, ("%s %d"):format(ingredient.icon, share))
		end
	end
	DataService:Replicate(player, "ingredients")
	task.delay(4, function()
		if player.Parent == Players then
			Net.Notify(player, ("🐾 Deine Pets haben offline im %s gesammelt: %s"):format(area.name, table.concat(parts, "  ")), "success")
		end
	end)
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
-- Zutaten für die neuesten freigeschalteten, kochbaren Gerichte (knappste zuerst) – auch für Event-Belohnungen
function SimWorldService:NeededIngredients(data: any): { string }
	return neededIngredients(data)
end

function SimWorldService:Init()
	buildWorld()

	Net.OnServerInvoke("TravelToSim", travelToSim, { rate = 1, burst = 2 })
	Net.OnServerInvoke("TravelToCafe", travelToCafe, { rate = 1, burst = 2 })
	Net.OnServerInvoke("UnlockArea", unlockArea, { rate = 2, burst = 4 })
	Net.OnServerInvoke("HatchEgg", hatchEgg, { rate = 2, burst = 3 })
	Net.OnServerInvoke("SetPetEquipped", setEquipped, { rate = 6, burst = 10 })
	Net.OnServerInvoke("EquipBestPets", equipBest, { rate = 1, burst = 2 })
	Net.OnServerInvoke("ReleasePet", releasePet, { rate = 3, burst = 6 })
	Net.OnServerInvoke("SetPetTarget", setPetTarget, { rate = 6, burst = 10 })
	Net.OnServerInvoke("FusePets", fusePets, { rate = 1, burst = 2 })
	Net.OnServerInvoke("TeleportToArea", teleportTo, { rate = 1, burst = 2 })

	-- ProximityPrompts in der Welt
	for _, descendant in world:GetDescendants() do
		if descendant:IsA("ProximityPrompt") then
			descendant.Triggered:Connect(function(player: Player)
				if descendant.Name == "UnlockPrompt" then
					local ok, message = unlockArea(player, descendant:GetAttribute("Area"))
					if message then
						Net.Notify(player, message, if ok then "success" else "warning")
					end
				elseif descendant.Name == "EggPrompt" then
					local ok, message, result = hatchEgg(player, descendant:GetAttribute("Egg"))
					if ok and result then
						Net.Effect(player, "hatch", result)
					elseif message then
						Net.Notify(player, message, "warning")
					end
				elseif descendant.Name == "CafePrompt" then
					travelToCafe(player)
				elseif descendant.Name == "BossPrompt" then
					teleportTo(player, "boss")
				elseif descendant.Name == "FestPrompt" then
					local ok, message = teleportTo(player, "festfarm")
					if not ok and message then
						Net.Notify(player, message, "warning")
					end
				elseif descendant.Name == "HubPrompt" then
					teleportTo(player, "hub")
				end
			end)
		end
	end

	DataService.ProfileLoaded:Connect(function(player: Player, data: any, offlineSeconds: number)
		-- Index mit vorhandenen Pets füllen (ältere Spielstände)
		for _, owned in data.pets.list do
			data.petIndex[Pets.IndexKey(owned.id, owned.golden)] = true
		end
		DataService:Replicate(player, "petIndex")
		updatePetAttributes(player)
		offlineGather(player, data, offlineSeconds or 0)
	end)
	DataService.Changed:Connect(function(player: Player, key: string)
		if key == "upgrades" then
			updatePetAttributes(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		inSim[player] = nil
		dirty[player] = nil
		for _, helpers in contributors do
			helpers[player] = nil
		end
		bossDamage[player] = nil
	end)
end

function SimWorldService:Start()
	-- Boss-Zeitplan
	nextBossAt = os.time() + Social.Boss.firstDelay
	Workspace:SetAttribute("BossNextAt", nextBossAt)
	task.spawn(function()
		while true do
			task.wait(1)
			local now = os.time()
			if bossNode and now >= bossEndsAt then
				endBoss(false)
			elseif not bossNode and now >= nextBossAt and #Players:GetPlayers() > 0 then
				SimWorldService:SpawnBoss()
			end
		end
	end)
	task.spawn(function()
		local sinceFlush = 0
		while true do
			task.wait(TICK)
			for player in inSim do
				if player.Parent == Players then
					local ok, err = pcall(tickPlayer, player)
					if not ok then
						warn("[SimWorldService] " .. tostring(err))
					end
				else
					inSim[player] = nil
				end
			end
			sinceFlush += TICK
			if sinceFlush >= 1 then
				sinceFlush = 0
				for player, keys in dirty do
					dirty[player] = nil
					if player.Parent == Players then
						for key in keys do
							DataService:Replicate(player, key)
						end
					end
				end
			end
		end
	end)
end

return SimWorldService
]=])

install("ServerScriptService", {"Services"}, "SocialService", "ModuleScript", [=[
--!strict
--[[
	SocialService  (ModuleScript)
	Pfad: ServerScriptService/Services/SocialService

	- leaderstats (Spielerliste): Level und Sterne
	- Likes: Beim Besuch eines anderen Cafés kann man einmal pro Tag ein ❤️ dalassen.
	         Der Besucher bekommt dafür etwas Toxin (max. LikeRewardsPerDay pro Tag).
	- Rangliste: Server-Liste (alle Spieler hier) und globale Bestenliste über einen
	  OrderedDataStore (Wert = Wiedergeburten * 100 + Level). In Studio ohne Veröffentlichung
	  gibt es keine globale Liste (DataStores sind dann gesperrt).

	Besuchen selbst passiert nur auf dem Client (Kamera fliegt zum anderen Café).
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Quests = require(Shared.Configs.Quests)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local CurrencyService = require(script.Parent.CurrencyService)

local BOARD_NAME = "ZombieCafe_Rangliste_v1"
local BOARD_SIZE = 50
local BOARD_REFRESH = 300 -- Sekunden zwischen Abrufen der globalen Liste
local SUBMIT_INTERVAL = 300 -- Sekunden zwischen Einträgen pro Spieler
local LIKE_TOXIN = 1
local LIKE_REWARDS_PER_DAY = 5

local SocialService = {}

local board: OrderedDataStore? = nil
local globalCache: { any } = {}
local globalFetchedAt = -math.huge
local globalError: string? = nil
local nameCache: { [number]: string } = {}

---------------------------------------------------------------------
-- leaderstats
---------------------------------------------------------------------
local function ensureLeaderstats(player: Player)
	local folder = player:FindFirstChild("leaderstats")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "leaderstats"
		folder.Parent = player
	end
	assert(folder)
	local function value(name: string): IntValue
		local existing = folder:FindFirstChild(name)
		if existing and existing:IsA("IntValue") then
			return existing
		end
		local created = Instance.new("IntValue")
		created.Name = name
		created.Parent = folder
		return created
	end
	local data = DataService:GetData(player)
	if data then
		value("Level").Value = data.level
		value("Sterne").Value = math.floor(data.cafeRating + 0.5)
		value("Likes").Value = data.social.likesReceived
	end
end

---------------------------------------------------------------------
-- Likes
---------------------------------------------------------------------
local function likeCafe(player: Player, targetUserId: any): (boolean, string?)
	if type(targetUserId) ~= "number" or targetUserId == player.UserId then
		return false, "Ungültiges Café"
	end
	local target = Players:GetPlayerByUserId(targetUserId)
	local data = DataService:GetData(player)
	local targetData = target and DataService:GetData(target)
	if not target or not data or not targetData then
		return false, "Dieses Café ist nicht mehr da"
	end
	local today = Quests.DayNumber(os.time())
	if data.social.likeDay ~= today then
		data.social.likeDay = today
		data.social.likedToday = {}
	end
	local key = tostring(targetUserId)
	if data.social.likedToday[key] then
		return false, "Du hast dieses Café heute schon geliked"
	end
	local likesGiven = 0
	for _ in data.social.likedToday do
		likesGiven += 1
	end
	data.social.likedToday[key] = true
	DataService:Replicate(player, "social")

	targetData.social.likesReceived += 1
	DataService:Replicate(target, "social")
	ensureLeaderstats(target)
	Net.Notify(target, ("❤️ %s mag dein Café!"):format(player.DisplayName), "success")

	if likesGiven < LIKE_REWARDS_PER_DAY then
		CurrencyService:AddToxin(player, LIKE_TOXIN, "like")
		return true, ("❤️ Like vergeben! +%d Toxin"):format(LIKE_TOXIN)
	end
	return true, "❤️ Like vergeben!"
end

---------------------------------------------------------------------
-- Rangliste
---------------------------------------------------------------------
local function getName(userId: number): string
	local cached = nameCache[userId]
	if cached then
		return cached
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local result = if ok and type(name) == "string" then name else ("Spieler %d"):format(userId)
	nameCache[userId] = result
	return result
end

local function submitScore(player: Player)
	local data = DataService:GetData(player)
	local store = board
	if not data or not store or DataService:IsUsingMockStore() then
		return
	end
	local score = (data.rebirths or 0) * 100 + data.level
	pcall(function()
		store:SetAsync(tostring(player.UserId), score)
	end)
end

local function refreshGlobal()
	local store = board
	if not store or DataService:IsUsingMockStore() then
		return
	end
	local ok, result = pcall(function()
		local pages = store:GetSortedAsync(false, BOARD_SIZE)
		return pages:GetCurrentPage()
	end)
	if not ok then
		globalError = "Globale Rangliste gerade nicht erreichbar"
		return
	end
	local list = {}
	for rank, entry in result do
		local userId = tonumber(entry.key) or 0
		local score = tonumber(entry.value) or 0
		table.insert(list, {
			rank = rank,
			name = getName(userId),
			level = score % 100,
			rebirths = score // 100,
		})
	end
	globalCache = list
	globalError = nil
	globalFetchedAt = os.clock()
end

-- Auf den Server eines Freundes wechseln (gleiches Spiel, anderer Server)
local function joinFriend(player: Player, friendUserId: any, jobId: any): (boolean, string?)
	if type(friendUserId) ~= "number" or type(jobId) ~= "string" or #jobId < 8 or #jobId > 64 then
		return false, "Ungültige Anfrage"
	end
	if game:GetService("RunService"):IsStudio() then
		return false, "Server wechseln geht nur im veröffentlichten Spiel"
	end
	if jobId == game.JobId then
		return false, "Ihr seid schon auf demselben Server"
	end
	local okFriend, isFriend = pcall(function()
		return player:IsFriendsWith(friendUserId)
	end)
	if not okFriend or not isFriend then
		return false, "Ihr seid keine Freunde"
	end
	DataService:SaveNow(player)
	local ok, err = pcall(function()
		game:GetService("TeleportService"):TeleportToPlaceInstance(game.PlaceId, jobId, player)
	end)
	if not ok then
		return false, "Reise fehlgeschlagen: " .. tostring(err)
	end
	return true, "🚀 Du reist zu deinem Freund …"
end

local function getLeaderboard(_player: Player): (boolean, string?, any)
	local server = {}
	for _, other in Players:GetPlayers() do
		local data = DataService:GetData(other)
		if data then
			table.insert(server, {
				userId = other.UserId,
				name = other.DisplayName,
				level = data.level,
				rebirths = data.rebirths or 0,
				rating = data.cafeRating,
				likes = data.social.likesReceived,
				crew = other:GetAttribute("Crew"),
			})
		end
	end
	table.sort(server, function(a, b)
		if a.rebirths ~= b.rebirths then
			return a.rebirths > b.rebirths
		end
		return a.level > b.level
	end)
	if os.clock() - globalFetchedAt > BOARD_REFRESH then
		task.spawn(refreshGlobal)
	end
	return true, nil, {
		server = server,
		global = globalCache,
		globalError = if board and not DataService:IsUsingMockStore() then globalError else "Globale Rangliste erst im veröffentlichten Spiel",
	}
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function SocialService:Init()
	local ok, store = pcall(function()
		return DataStoreService:GetOrderedDataStore(BOARD_NAME)
	end)
	board = if ok then store else nil

	Net.OnServerInvoke("LikeCafe", likeCafe, { rate = 2, burst = 4 })
	Net.OnServerInvoke("GetLeaderboard", getLeaderboard, { rate = 1, burst = 3 })
	Net.OnServerInvoke("JoinFriend", joinFriend, { rate = 1, burst = 2 })
	-- Einstellungen (Musik/Soundeffekte an/aus)
	Net.OnServerInvoke("SetSetting", function(player: Player, key: any, value: any): (boolean, string?)
		local data = DataService:GetData(player)
		if not data or (key ~= "music" and key ~= "sfx" and key ~= "cafeClosed") or type(value) ~= "boolean" then
			return false, "Ungültige Einstellung"
		end
		data.settings[key] = value
		DataService:Replicate(player, "settings")
		if key == "cafeClosed" then
			return true,
				if value
					then "🔒 Café geschlossen: keine neuen Gäste, deine Zombies ruhen sich aus."
					else "🔓 Café geöffnet: die Gäste kommen wieder!"
		end
		return true, nil
	end, { rate = 3, burst = 6 })

	DataService.ProfileLoaded:Connect(function(player: Player)
		ensureLeaderstats(player)
		task.delay(10, submitScore, player)
	end)
	DataService.Changed:Connect(function(player: Player, key: string)
		if key == "level" or key == "cafeRating" or key == "social" then
			ensureLeaderstats(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		submitScore(player)
	end)
end

function SocialService:Start()
	task.spawn(function()
		refreshGlobal()
		while true do
			task.wait(SUBMIT_INTERVAL)
			for _, player in Players:GetPlayers() do
				submitScore(player)
				task.wait(1)
			end
		end
	end)
end

return SocialService
]=])

install("ServerScriptService", {"Services"}, "TradeService", "ModuleScript", [=[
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
]=])

if type(recording) == "string" then
	pcall(function()
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end)
end
print(("[Installer] Teil 9/17 fertig: %d Skripte installiert, %d Fehler"):format(installed, failed))
