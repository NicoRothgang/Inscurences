--!strict
--[[
	EggController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/EggController

	1. Über jedem Ei-Automaten schwebt eine Tafel mit allen Pets des Eis und ihrer Chance in
	   Prozent. Pets mit eigenem Modell (Assets/Pets) schweben als echtes 3D-Modell vor ihrem
	   Feld (ViewportFrames werden in BillboardGuis nicht zuverlässig gezeigt), alle anderen
	   zeigen ihr Emoji. Noch nicht entdeckte Pets: dunkle Silhouette bzw. ❓ und "???".
	2. Schlüpf-Animation (Remote "Effect", kind "hatch"): Bildschirm wird dunkel, das Ei
	   wackelt immer stärker, weißer Blitz, dann dreht sich das Pet vor Strahlen in der Farbe
	   seiner Seltenheit. Legendär/Mythisch mit Wackel-Effekt und Funken. Antippen = weiter.
	   Mehrere Eier hintereinander werden nacheinander gezeigt.
	Eigene Ei-Modelle: ReplicatedStorage/Assets/Eggs/<eggId> (z. B. "garden_egg").
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local Pets = require(Configs:WaitForChild("Pets") :: ModuleScript)
local Ingredients = require(Configs:WaitForChild("Ingredients") :: ModuleScript)
local NumberFormat = require(Shared:WaitForChild("Util"):WaitForChild("NumberFormat") :: ModuleScript)
local Net = require(Shared:WaitForChild("Net") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local DataController = require(script.Parent:WaitForChild("DataController") :: ModuleScript)
local PetController = require(script.Parent:WaitForChild("PetController") :: ModuleScript)
local EffectsController = require(script.Parent:WaitForChild("EffectsController") :: ModuleScript)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

local EggController = {}

local EGG_TAG = "EggMachine"

---------------------------------------------------------------------
-- Modelle in ViewportFrames
---------------------------------------------------------------------
-- Stellt ein Modell mittig vor eine Kamera im ViewportFrame. Gibt die Kamera-Entfernung zurück.
local function showInViewport(viewport: ViewportFrame, model: Model, yaw: number?): number
	local camera = viewport.CurrentCamera
	if not camera then
		local newCamera = Instance.new("Camera")
		newCamera.FieldOfView = 30
		newCamera.Parent = viewport
		viewport.CurrentCamera = newCamera
		camera = newCamera
	end
	assert(camera)
	model.WorldPivot = CFrame.new(model:GetPivot().Position)
	-- Vorderseite (-Z) zur Kamera, leicht schräg
	model:PivotTo(CFrame.Angles(0, math.rad(yaw or 20), 0))
	local box, size = model:GetBoundingBox()
	model:PivotTo(model:GetPivot() - box.Position)
	local radius = math.max(size.X, size.Y, size.Z) * 0.5
	local distance = radius / math.tan(math.rad(camera.FieldOfView / 2)) * 1.25
	camera.CFrame = CFrame.lookAt(Vector3.new(0, radius * 0.25, -distance), Vector3.zero)
	-- Modelle in einem WorldModel rendern zuverlässiger
	local world = viewport:FindFirstChildOfClass("WorldModel")
	if not world then
		world = Instance.new("WorldModel")
		world.Parent = viewport
	end
	model.Parent = world
	return distance
end

local function newViewport(props: { [string]: any }): ViewportFrame
	local merged: { [string]: any } = {
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(190, 190, 200),
		LightColor = Color3.fromRGB(255, 250, 240),
		LightDirection = Vector3.new(-1, -1, 1),
	}
	for key, value in props do
		merged[key] = value
	end
	return C.new("ViewportFrame", merged)
end

-- Ei-Modell: eigenes Modell aus Assets/Eggs oder ein einfaches Ei in der Gebietsfarbe
local function buildEggModel(eggId: string): Model
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Eggs")
	local template = folder and folder:FindFirstChild(eggId)
	if template and (template:IsA("Model") or template:IsA("BasePart")) then
		local model: Model
		if template:IsA("Model") then
			model = template:Clone()
		else
			model = Instance.new("Model")
			template:Clone().Parent = model
		end
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("BaseScript") or descendant:IsA("ModuleScript") then
				descendant:Destroy()
			end
		end
		if model:FindFirstChildWhichIsA("BasePart", true) then
			return model
		end
		model:Destroy()
	end
	local egg = Pets.Eggs[eggId]
	local area = egg and Ingredients.GetArea(egg.area)
	local model = Instance.new("Model")
	local shell = Instance.new("Part")
	shell.Shape = Enum.PartType.Ball
	shell.Size = Vector3.new(4, 4, 4)
	shell.Color = if area then area.accent else Color3.fromRGB(240, 230, 210)
	shell.Material = Enum.Material.SmoothPlastic
	shell.Anchored = true
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = Vector3.new(1, 1.3, 1)
	mesh.Parent = shell
	shell.Parent = model
	-- helle Flecken
	for i = 1, 4 do
		local spot = Instance.new("Part")
		spot.Shape = Enum.PartType.Ball
		spot.Size = Vector3.new(0.9, 0.9, 0.9)
		spot.Color = shell.Color:Lerp(Color3.new(1, 1, 1), 0.5)
		spot.Anchored = true
		local angle = i / 4 * math.pi * 2
		spot.CFrame = CFrame.new(math.cos(angle) * 1.75, (i % 2) * 1.2 - 0.4, math.sin(angle) * 1.75)
		spot.Parent = model
	end
	model.PrimaryPart = shell
	return model
end

---------------------------------------------------------------------
-- Tafel über den Eiern
---------------------------------------------------------------------
-- Maße der Tafel in Studs (BillboardGui mit Größe in Studs, damit die 3D-Pets genau
-- über ihren Feldern schweben)
local CELL_W = 4.2
local CELL_H = 4.6
local HEADER_H = 1.6
local SHOW_DISTANCE = 75
local SILHOUETTE = Color3.fromRGB(15, 12, 22)

type Slot = { petId: string, column: number, row: number, emoji: TextLabel?, name: TextLabel, model: Model? }
type Board = { part: BasePart, slots: { Slot }, columns: number, rows: number, folder: Folder }
local boards: { [BasePart]: Board } = {}
local displayRoot: Folder

-- Gibt es schon ein eigenes 3D-Modell für dieses Pet? (sonst Emoji statt Platzhalter-Kugel)
local function hasCustomModel(petId: string): boolean
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Pets")
	return folder ~= nil and folder:FindFirstChild(petId) ~= nil
end

-- 3D-Pet für die Tafel: mittig, ca. 2,6 Studs groß; unbekannt = dunkle Silhouette
local function buildDisplayModel(petId: string, known: boolean): Model
	local model = PetController.BuildPetModel(petId, false)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.CastShadow = false
			if not known then
				descendant.Color = SILHOUETTE
				descendant.Material = Enum.Material.SmoothPlastic
				descendant.Transparency = 0
				if descendant:IsA("MeshPart") then
					pcall(function()
						descendant.TextureID = ""
					end)
				end
			end
		elseif not known and (descendant:IsA("SurfaceAppearance") or descendant:IsA("Decal") or descendant:IsA("Light") or descendant:IsA("Sparkles")) then
			descendant:Destroy()
		end
	end
	model.PrimaryPart = nil
	local _, size = model:GetBoundingBox()
	model:ScaleTo(model:GetScale() * 2.6 / math.max(size.X, size.Y, size.Z, 0.1))
	local box = model:GetBoundingBox()
	model.WorldPivot = CFrame.new(box.Position)
	return model
end

local function rebuildModels(board: Board)
	local index = DataController:Get("petIndex") or {}
	for _, slot in board.slots do
		local known = index[slot.petId] == true
		local pet = Pets.List[slot.petId]
		local old = slot.model
		if old then
			old:Destroy()
			slot.model = nil
		end
		if hasCustomModel(slot.petId) then
			local model = buildDisplayModel(slot.petId, known)
			model.Parent = board.folder
			slot.model = model
		end
		local emoji = slot.emoji
		if emoji then
			emoji.Text = if known and pet then pet.icon else "❓"
		end
		slot.name.Text = if known and pet then pet.name else "???"
	end
end

local function updateSilhouettes()
	for _, board in boards do
		rebuildModels(board)
	end
end

-- jedes Bild: Pets vor ihren Feldern ausrichten (Tafel dreht sich immer zur Kamera)
local function updateBoards()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local cameraPosition = camera.CFrame.Position
	local right, up, back = camera.CFrame.RightVector, camera.CFrame.UpVector, -camera.CFrame.LookVector
	local wobble = math.sin(os.clock() * 1.4) * 0.45
	for part, board in boards do
		local near = part:IsDescendantOf(workspace) and (part.Position - cameraPosition).Magnitude < SHOW_DISTANCE
		board.folder.Parent = if near then displayRoot else nil
		if near then
			local height = board.rows * CELL_H + HEADER_H
			local center = part.Position + Vector3.new(0, 14 + board.rows * 2.3, 0)
			for _, slot in board.slots do
				local model = slot.model
				if model then
					local x = (slot.column - (board.columns + 1) / 2) * CELL_W
					local y = height / 2 - HEADER_H - (slot.row - 1) * CELL_H - CELL_H * 0.33
					local position = center + right * x + up * y + back * 0.9
					model:PivotTo(CFrame.lookAt(position, position + back) * CFrame.Angles(0, wobble, 0))
				end
			end
		end
	end
end

local function setupEgg(instance: Instance)
	if not instance:IsA("BasePart") or boards[instance] then
		return
	end
	local eggId = instance:GetAttribute("Egg")
	local egg = type(eggId) == "string" and Pets.Eggs[eggId]
	if not egg then
		return
	end
	local count = #egg.pets
	local columns = math.min(count, 4)
	local rows = math.ceil(count / columns)
	local height = rows * CELL_H + HEADER_H
	local gui: BillboardGui = C.new("BillboardGui", {
		Name = "EggBoard",
		Adornee = instance,
		Size = UDim2.new(columns * CELL_W, 0, height, 0),
		StudsOffsetWorldSpace = Vector3.new(0, 14 + rows * 2.3, 0),
		MaxDistance = SHOW_DISTANCE,
		LightInfluence = 0,
		Parent = instance,
	})
	C.label({
		Text = ("%s %s  ·  💰 %s"):format(egg.icon, egg.name, NumberFormat.Compact(egg.price)),
		TextColor3 = Theme.Colors.TextOnColor,
		Size = UDim2.fromScale(1, HEADER_H / height),
		Parent = gui,
	}, { maxTextSize = 40, outline = true })
	local grid = C.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0, HEADER_H / height),
		Size = UDim2.fromScale(1, 1 - HEADER_H / height),
		Parent = gui,
	}, {
		C.new("UIGridLayout", {
			CellSize = UDim2.new(1 / columns, -6, 1 / rows, -6),
			CellPadding = UDim2.fromOffset(6, 6),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local slots = {}
	-- seltenste zuletzt
	local entries = table.clone(egg.pets)
	table.sort(entries, function(a, b)
		return a.weight > b.weight
	end)
	for order, entry in entries do
		local pet = Pets.List[entry.id]
		local rarity = pet and Pets.Rarities[pet.rarity]
		local slot = C.panel({
			Name = entry.id,
			LayoutOrder = order,
			BackgroundColor3 = if rarity then rarity.color:Lerp(Color3.new(0, 0, 0), 0.45) else Theme.Colors.PanelDark,
			BackgroundTransparency = 0.15,
			Parent = grid,
		}, 0.15)
		C.stroke(if rarity then rarity.color else Theme.Colors.Outline, 3).Parent = slot
		-- Pets mit eigenem 3D-Modell schweben als echtes Modell vor dem Feld (updateBoards),
		-- alle anderen zeigen ihr Emoji
		local emoji: TextLabel? = nil
		if not hasCustomModel(entry.id) then
			emoji = C.label({ Text = "❓", Size = UDim2.fromScale(0.8, 0.56), Position = UDim2.fromScale(0.1, 0.05), ZIndex = 2, Parent = slot }, { maxTextSize = 80 })
		end
		local name = C.label({
			Text = "???",
			TextColor3 = Theme.Colors.TextOnColor,
			Size = UDim2.fromScale(0.94, 0.17),
			Position = UDim2.fromScale(0.03, 0.62),
			Parent = slot,
		}, { maxTextSize = 22, outline = true })
		local chance = Pets.Chance(egg.id, entry.id)
		C.label({
			Text = if chance >= 1 then ("%d %%"):format(math.floor(chance + 0.5)) else ("%.2f %%"):format(chance),
			TextColor3 = if rarity then rarity.color:Lerp(Color3.new(1, 1, 1), 0.35) else Theme.Colors.TextOnColor,
			Size = UDim2.fromScale(0.94, 0.19),
			Position = UDim2.fromScale(0.03, 0.8),
			Parent = slot,
		}, { maxTextSize = 26, outline = true })
		table.insert(slots, {
			petId = entry.id,
			column = (order - 1) % columns + 1,
			row = (order - 1) // columns + 1,
			emoji = emoji,
			name = name,
		})
	end
	local folder = Instance.new("Folder")
	folder.Name = egg.id
	local board: Board = { part = instance, slots = slots, columns = columns, rows = rows, folder = folder }
	boards[instance] = board
	instance.AncestryChanged:Connect(function()
		if not instance:IsDescendantOf(game) then
			boards[instance] = nil
			folder:Destroy()
		end
	end)
	rebuildModels(board)
end

---------------------------------------------------------------------
-- Schlüpf-Animation
---------------------------------------------------------------------
local queue: { any } = {}
local playing = false

local function tween(instance: Instance, seconds: number, goal: { [string]: any }, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): Tween
	local t = TweenService:Create(instance, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
	t:Play()
	return t
end

local function playHatch(result: any)
	-- Ein Ei oder mehrere (Pass "3× Öffnen": result.list)
	local entries: { { pet: any, new: boolean } } = {}
	local rawList = if type(result.list) == "table" and #result.list > 0 then result.list else { { petId = result.petId, new = result.new } }
	for _, raw in rawList do
		local pet = Pets.List[raw.petId]
		if pet then
			table.insert(entries, { pet = pet, new = raw.new == true })
		end
	end
	if #entries == 0 then
		return
	end
	local count = #entries
	-- Strahlen in der Farbe des seltensten Pets
	local best = entries[1].pet
	for _, entry in entries do
		if (Pets.RarityOrder[entry.pet.rarity] or 1) > (Pets.RarityOrder[best.rarity] or 1) then
			best = entry.pet
		end
	end
	local rarity = Pets.Rarities[best.rarity]
	local rank = Pets.RarityOrder[best.rarity] or 1
	local skipped = false

	local gui = C.new("ScreenGui", { Name = "Hatch", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 35, Parent = playerGui })
	local dim = C.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = gui,
	})
	dim.Activated:Connect(function()
		skipped = true
	end)
	tween(dim, 0.25, { BackgroundTransparency = 0.35 })

	-- Strahlen (Balken durch die Mitte, drehen sich langsam)
	local rays = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = dim })
	local rayBars = {}
	for i = 1, 8 do
		local bar = C.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.45),
			Size = UDim2.fromScale(0.07, 1.6),
			BackgroundColor3 = rarity.color,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Rotation = i * 22.5,
			Parent = rays,
		}, {
			C.new("UIGradient", {
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.5, 0.35),
					NumberSequenceKeypoint.new(1, 1),
				}),
				Rotation = 90,
			}),
		})
		table.insert(rayBars, bar)
	end

	-- Eier nebeneinander
	local stageSize = if count == 1 then 0.42 else 0.3
	local stages = {}
	for index = 1, count do
		local x = if count == 1 then 0.5 else 0.5 + (index - (count + 1) / 2) * 0.3
		local stage = newViewport({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x, 0.45),
			Size = UDim2.fromScale(stageSize, stageSize),
			Parent = dim,
		})
		C.aspect(1).Parent = stage
		local eggModel = buildEggModel(tostring(result.egg or ""))
		showInViewport(stage, eggModel, 0)
		local stageScale = Instance.new("UIScale")
		stageScale.Scale = 0
		stageScale.Parent = stage
		tween(stageScale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
		table.insert(stages, { x = x, stage = stage, egg = eggModel, eggBase = eggModel:GetPivot(), scale = stageScale, pet = nil :: Model?, petBase = CFrame.new() })
	end
	task.wait(0.4)

	-- Wackeln: dreimal, jedes Mal stärker und schneller (alle Eier gleichzeitig)
	for round = 1, 3 do
		if skipped then
			break
		end
		local strength = 8 + round * 7
		local steps = 4 + round
		for step = 1, steps do
			local angle = (if step % 2 == 0 then 1 else -1) * strength
			for index, info in stages do
				local own = if index % 2 == 0 then -angle else angle
				info.egg:PivotTo(info.eggBase * CFrame.Angles(0, 0, math.rad(own)))
			end
			task.wait(0.07 - round * 0.012)
		end
		for _, info in stages do
			info.egg:PivotTo(info.eggBase)
		end
		EffectsController:PlaySound("Hit")
		task.wait(0.22)
	end

	-- Blitz: Eier werden zu Pets
	local flash = C.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0, Size = UDim2.fromScale(1, 1), ZIndex = 20, Parent = gui })
	for index, info in stages do
		info.egg:Destroy()
		local petModel = PetController.BuildPetModel(entries[index].pet.id, false)
		showInViewport(info.stage, petModel, 0)
		info.pet = petModel
		info.petBase = petModel:GetPivot()
		info.scale.Scale = 0.6
		tween(info.scale, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
	end
	tween(flash, 0.5, { BackgroundTransparency = 1 })
	for _, bar in rayBars do
		tween(bar, 0.4, { BackgroundTransparency = if rank >= 4 then 0.15 else 0.45 })
	end
	EffectsController:PlaySound(if rank >= 4 then "LevelUp" else "Collect")

	-- Texte (pro Pet)
	local texts = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = dim })
	local rarityLabels: { { label: TextLabel, pet: any } } = {}
	for index, info in stages do
		local pet = entries[index].pet
		local petRarity = Pets.Rarities[pet.rarity]
		local width = if count == 1 then 0.7 else 0.28
		if entries[index].new then
			local badge = C.label({
				Text = "✨ NEU! ✨",
				TextColor3 = Color3.fromRGB(255, 230, 90),
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(info.x, if count == 1 then 0.12 else 0.22),
				Size = UDim2.fromScale(if count == 1 then 0.4 else 0.26, if count == 1 then 0.07 else 0.055),
				Parent = texts,
			}, { maxTextSize = if count == 1 then 44 else 30, outline = true })
			C.popIn(badge)
		end
		local nameLabel = C.label({
			Text = pet.name,
			TextColor3 = Color3.new(1, 1, 1),
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(info.x, if count == 1 then 0.68 else 0.62),
			Size = UDim2.fromScale(width, if count == 1 then 0.09 else 0.065),
			Parent = texts,
		}, { maxTextSize = if count == 1 then 56 else 34, outline = true })
		local rarityLabel = C.label({
			Text = ("%s  ·  ⚔️ %s"):format(petRarity.name, NumberFormat.Compact(pet.power)),
			TextColor3 = petRarity.color,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(info.x, if count == 1 then 0.77 else 0.69),
			Size = UDim2.fromScale(if count == 1 then 0.6 else 0.28, if count == 1 then 0.065 else 0.05),
			Parent = texts,
		}, { maxTextSize = if count == 1 then 40 else 26, outline = true })
		table.insert(rarityLabels, { label = rarityLabel, pet = pet })
		C.popIn(nameLabel)
	end
	C.label({
		Text = "Antippen zum Weitermachen",
		Font = Theme.BodyFont,
		TextColor3 = Color3.fromRGB(220, 220, 220),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.97),
		Size = UDim2.fromScale(0.5, 0.04),
		Parent = texts,
	}, { maxTextSize = 22, outline = true })

	-- Funken bei Legendär und Mythisch
	if rank >= 4 then
		for _ = 1, 24 do
			local spark = C.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.45),
				Size = UDim2.fromScale(0.012, 0.012),
				BackgroundColor3 = rarity.color:Lerp(Color3.new(1, 1, 1), math.random() * 0.6),
				BorderSizePixel = 0,
				Rotation = 45,
				Parent = rays,
			}, { C.aspect(1) })
			local angle = math.random() * math.pi * 2
			local distance = 0.25 + math.random() * 0.3
			tween(spark, 0.9 + math.random() * 0.5, {
				Position = UDim2.fromScale(0.5 + math.cos(angle) * distance, 0.45 + math.sin(angle) * distance),
				BackgroundTransparency = 1,
				Rotation = 45 + math.random(-180, 180),
			})
		end
	end

	-- Drehen, Strahlen kreisen, bei Mythisch Regenbogen-Schrift, bei Legendär+ kurzes Wackeln
	skipped = false
	local started = os.clock()
	local connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - started
		for _, info in stages do
			if info.pet then
				info.pet:PivotTo(info.petBase * CFrame.Angles(0, t * 1.6, 0))
			end
		end
		for i, bar in rayBars do
			bar.Rotation = i * 22.5 + t * 25
		end
		for _, entry in rarityLabels do
			if entry.pet.rarity == "Mythic" then
				entry.label.TextColor3 = Color3.fromHSV((t * 0.5) % 1, 0.7, 1)
			end
		end
		if rank >= 4 and t < 0.5 then
			dim.Position = UDim2.fromOffset(math.random(-6, 6), math.random(-6, 6))
		else
			dim.Position = UDim2.new()
		end
	end)
	local waited = 0
	while waited < (if count == 1 then 3.2 else 4) and not skipped do
		waited += task.wait()
	end
	connection:Disconnect()
	tween(dim, 0.25, { BackgroundTransparency = 1 })
	for _, info in stages do
		tween(info.scale, 0.25, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	end
	texts.Visible = false
	rays.Visible = false
	task.wait(0.27)
	gui:Destroy()
end

local function enqueue(result: any)
	table.insert(queue, result)
	if playing then
		return
	end
	playing = true
	task.spawn(function()
		while #queue > 0 do
			local nextResult = table.remove(queue, 1)
			local ok, err = pcall(playHatch, nextResult)
			if not ok then
				warn("[EggController] " .. tostring(err))
				local leftover = playerGui:FindFirstChild("Hatch")
				if leftover then
					leftover:Destroy()
				end
			end
		end
		playing = false
	end)
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function EggController:Start()
	displayRoot = Instance.new("Folder")
	displayRoot.Name = "EggDisplays"
	displayRoot.Parent = workspace
	RunService.RenderStepped:Connect(updateBoards)
	for _, egg in CollectionService:GetTagged(EGG_TAG) do
		task.spawn(setupEgg, egg)
	end
	CollectionService:GetInstanceAddedSignal(EGG_TAG):Connect(setupEgg)
	DataController.Changed:Connect(function(key: string)
		if key == "petIndex" then
			updateSilhouettes()
		end
	end)
	Net.Event("Effect").OnClientEvent:Connect(function(kind: string, data: any)
		if kind == "hatch" and type(data) == "table" and type(data.petId) == "string" then
			enqueue(data)
		end
	end)
end

return EggController
