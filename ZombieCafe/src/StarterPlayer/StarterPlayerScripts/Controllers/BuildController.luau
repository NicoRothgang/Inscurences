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
