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
