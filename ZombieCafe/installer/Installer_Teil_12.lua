--[[
	Zombie-Café – Installer Teil 12 von 17
	Erzeugt von tools/build_installer.py – nicht von Hand bearbeiten.

	So geht's:
	  1. Roblox Studio: Reiter "Ansicht" (View) -> "Befehlsleiste" (Command Bar) einblenden
	  2. Den GESAMTEN Inhalt dieser Datei in die Befehlsleiste einfügen und Enter drücken
	  3. Im Output erscheint "[Installer] Teil 12/17 fertig"
	  4. Mit dem nächsten Teil weitermachen (Reihenfolge ist egal, aber alle Teile ausführen)

	Bestehende Skripte gleichen Namens werden ÜBERSCHRIEBEN.
	Enthaltene Skripte: EffectsController, EggController, EventController, ExtrasController, InputController
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")
local _, recording = pcall(function()
	return ChangeHistoryService:TryBeginRecording("ZombieCafe Installer Teil 12")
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

install("StarterPlayer", {"StarterPlayerScripts", "Controllers"}, "EffectsController", "ModuleScript", [=[
--!strict
--[[
	EffectsController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/EffectsController

	"Juicy"-Effekte und Feinschliff:
	  - Effekte vom Server (Remote "Effect"): +Cash / +XP / +Toxin-Popups, Glitzern, Rauch,
	    Infektions-Wolke, Treffer, Sounds
	  - Sounds (Configs/Sounds) über SoundService
	  - Wände zwischen Kamera und Café werden durchsichtig (wenn die Kamera gedreht ist)
	  - Haustiere (Attribut "Bob") hüpfen leicht

	Öffentlich nutzbar (z. B. Raid-Szene):
	  EffectsController:Popup(position, text, color)
	  EffectsController:Burst(position, kind)        kind = "Sparkle" | "Smoke" | "Infect"
	  EffectsController:PlaySound(name)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Sounds = require(Shared:WaitForChild("Configs"):WaitForChild("Sounds") :: ModuleScript)
local NumberFormat = require(Shared:WaitForChild("Util"):WaitForChild("NumberFormat") :: ModuleScript)
local Net = require(Shared:WaitForChild("Net") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local CameraController = require(script.Parent:WaitForChild("CameraController") :: ModuleScript)

local EffectsController = {}

local effectsFolder: Folder
local soundCache: { [string]: Sound } = {}

---------------------------------------------------------------------
-- Sounds
---------------------------------------------------------------------
function EffectsController:PlaySound(name: string)
	local config = Sounds[name]
	if not config then
		return
	end
	local sound = soundCache[name]
	if not sound then
		local newSound = Instance.new("Sound")
		newSound.Name = "SFX_" .. name
		newSound.SoundId = config.id
		newSound.Volume = config.volume
		newSound.PlaybackSpeed = config.pitch or 1
		newSound.Parent = SoundService
		soundCache[name] = newSound
		sound = newSound
	end
	pcall(function()
		SoundService:PlayLocalSound(sound :: Sound)
	end)
end

---------------------------------------------------------------------
-- Popups & Partikel
---------------------------------------------------------------------
local function anchorPart(position: Vector3): Part
	local part = Instance.new("Part")
	part.Name = "FX"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Position = position
	part.Parent = effectsFolder
	return part
end

function EffectsController:Popup(position: Vector3, text: string, color: Color3?)
	local part = anchorPart(position)
	local gui: BillboardGui = C.new("BillboardGui", {
		Size = UDim2.new(5, 0, 1.4, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		StudsOffsetWorldSpace = Vector3.zero,
		Adornee = part,
		Parent = part,
	})
	local label = C.label({
		Text = text,
		TextColor3 = color or Theme.Colors.Cash,
		Size = UDim2.fromScale(1, 1),
		Parent = gui,
	}, { maxTextSize = 40, outline = true })
	C.bump(label, 0.4)
	local info = TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(gui, info, { StudsOffsetWorldSpace = Vector3.new(0, 3.5, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.8), { TextTransparency = 1 }):Play()
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke then
		TweenService:Create(stroke, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.8), { Transparency = 1 }):Play()
	end
	task.delay(1.4, function()
		part:Destroy()
	end)
end

function EffectsController:Burst(position: Vector3, kind: string)
	local part = anchorPart(position)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Rate = 0
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Lifetime = NumberRange.new(0.6, 1.2)
	emitter.Speed = NumberRange.new(4, 8)
	emitter.Drag = 3
	if kind == "Sparkle" then
		emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		emitter.Color = ColorSequence.new(Color3.fromRGB(255, 240, 120))
		emitter.Size = NumberSequence.new(0.8)
		emitter.LightEmission = 1
	elseif kind == "Infect" then
		emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
		emitter.Color = ColorSequence.new(Color3.fromRGB(120, 230, 80))
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 4) })
		emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		emitter.LightEmission = 0.5
		emitter.Lifetime = NumberRange.new(1, 1.6)
	else
		emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
		emitter.Color = ColorSequence.new(Color3.fromRGB(60, 55, 55))
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 3) })
		emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	end
	emitter.Parent = part
	emitter:Emit(if kind == "Infect" then 30 else 18)
	task.delay(2.5, function()
		part:Destroy()
	end)
end

local function onEffect(kind: string, data: any)
	if type(data) ~= "table" then
		data = {}
	end
	local position = if typeof(data.position) == "Vector3" then data.position else nil
	if kind == "cash" and position then
		local amount = tonumber(data.amount) or 0
		local tip = tonumber(data.tip) or 0
		EffectsController:Popup(position, ("+💰%s"):format(NumberFormat.Compact(amount)), Theme.Colors.Cash)
		if tip > 0 then
			task.delay(0.3, function()
				EffectsController:Popup(position + Vector3.new(0, 1.2, 0), ("Trinkgeld +%d"):format(tip), Theme.Colors.Positive)
			end)
		end
		EffectsController:PlaySound("Cash")
	elseif kind == "xp" and position then
		EffectsController:Popup(position + Vector3.new(0, 1, 0), ("+%d XP"):format(tonumber(data.amount) or 0), Theme.Colors.XPFill)
	elseif kind == "toxin" and position then
		EffectsController:Popup(position, ("+🧪%d"):format(tonumber(data.amount) or 0), Theme.Colors.Toxin)
		EffectsController:PlaySound("Collect")
	elseif kind == "sparkle" and position then
		EffectsController:Burst(position, "Sparkle")
		EffectsController:PlaySound("Collect")
	elseif kind == "smoke" and position then
		EffectsController:Burst(position, "Smoke")
		EffectsController:PlaySound("Burnt")
	elseif kind == "infect" and position then
		EffectsController:Burst(position, "Infect")
		EffectsController:Popup(position + Vector3.new(0, 2, 0), "🧟", Theme.Colors.Toxin)
		EffectsController:PlaySound("Infect")
		EffectsController:PlaySound("Groan")
	elseif kind == "hit" and position then
		EffectsController:Popup(position, "💥", Theme.Colors.Danger)
		EffectsController:PlaySound("Hit")
	elseif kind == "sound" and type(data.name) == "string" then
		EffectsController:PlaySound(data.name)
	end
end

---------------------------------------------------------------------
-- Wände ausblenden
---------------------------------------------------------------------
local fadedParts: { [BasePart]: boolean } = {}

local function updateWalls()
	local plot = CameraController:GetPlot()
	local camera = Workspace.CurrentCamera
	if not plot or not camera then
		return
	end
	local cafe = plot:FindFirstChild("Cafe")
	local structure = cafe and cafe:FindFirstChild("Structure")
	local walls = structure and structure:FindFirstChild("Walls")
	local origin = plot:GetAttribute("CafeOrigin")
	if not walls or typeof(origin) ~= "CFrame" then
		return
	end
	-- Blickrichtung der Kamera im Café-Raum
	local offset = origin:VectorToObjectSpace(camera.CFrame.Position - camera.Focus.Position)
	local hideBack = offset.Z < 0
	local hideLeft = offset.X < 0
	for _, part in walls:GetChildren() do
		if part:IsA("BasePart") then
			local side = part:GetAttribute("WallSide")
			local hide = (side == "Back" and hideBack) or (side == "Left" and hideLeft)
			if hide ~= (fadedParts[part] == true) then
				part.LocalTransparencyModifier = if hide then 0.8 else 0
				fadedParts[part] = if hide then true else nil
			end
		end
	end
	for part in fadedParts do
		if not part.Parent then
			fadedParts[part] = nil
		end
	end
end

---------------------------------------------------------------------
-- Haustiere
---------------------------------------------------------------------
type Pet = { model: Model, base: CFrame, key: string }
local pets: { [Model]: Pet } = {}

local function petKey(model: Model): string
	return ("%s|%s|%s"):format(tostring(model:GetAttribute("GridX")), tostring(model:GetAttribute("GridZ")), tostring(model:GetAttribute("Rot")))
end

local function updatePets(time: number)
	local plot = CameraController:GetPlot()
	local cafe = plot and plot:FindFirstChild("Cafe")
	local objects = cafe and cafe:FindFirstChild("Objects")
	if not objects then
		return
	end
	for _, model in objects:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("Bob") then
			local pet = pets[model]
			local key = petKey(model)
			if not pet or pet.key ~= key then
				-- Neu oder vom Server verschoben: aktuelle Position ist die neue Basis
				pet = { model = model, base = model:GetPivot(), key = key }
				pets[model] = pet
			end
			local hop = math.abs(math.sin(time * 2.2)) * 0.25
			model:PivotTo((pet :: Pet).base * CFrame.new(0, hop, 0) * CFrame.Angles(0, math.sin(time * 0.7) * 0.25, 0))
		end
	end
	for model in pets do
		if not model.Parent then
			pets[model] = nil
		end
	end
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function EffectsController:Init()
	effectsFolder = Instance.new("Folder")
	effectsFolder.Name = "LocalEffects"
	effectsFolder.Parent = Workspace
end

function EffectsController:Start()
	Net.Event("Effect").OnClientEvent:Connect(onEffect)
	Net.Event("Notify").OnClientEvent:Connect(function(_message: any, kind: any)
		if kind == "levelup" then
			EffectsController:PlaySound("LevelUp")
		elseif kind == "error" then
			EffectsController:PlaySound("Error")
		end
	end)

	local accumulator = 0
	RunService.RenderStepped:Connect(function(dt: number)
		accumulator += dt
		if accumulator >= 0.15 then
			accumulator = 0
			updateWalls()
		end
		updatePets(os.clock())
	end)
end

return EffectsController
]=])

install("StarterPlayer", {"StarterPlayerScripts", "Controllers"}, "EggController", "ModuleScript", [=[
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
]=])

install("StarterPlayer", {"StarterPlayerScripts", "Controllers"}, "EventController", "ModuleScript", [=[
--!strict
--[[
	EventController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/EventController

	Client-Seite des Event-Raums (Configs/EventPass, Server: EventService):
	  - 🎃-Knopf an der Seite: öffnet den Kürbis-Pass (Stufen, Belohnungen, Premium)
	  - Wechsel in den Event-Raum: Kamera auf den Raum, eigene Leiste oben (Stufe, Kerne, Zurück)
	  - Antippen im Raum: Herd -> Kochmenü, gesperrter Platz -> mit Kernen freischalten
	  - Anzeigen über Herden (Gericht + Restzeit) und Theken (Gericht + Anzahl)
	  - Herd-Animationen kommen vom CookingController (gleiche Teil-Namen wie im Café)
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local EventPass = require(Configs:WaitForChild("EventPass") :: ModuleScript)
local Recipes = require(Configs:WaitForChild("Recipes") :: ModuleScript)
local Ingredients = require(Configs:WaitForChild("Ingredients") :: ModuleScript)
local Furniture = require(Configs:WaitForChild("Furniture") :: ModuleScript)
local Monetization = require(Configs:WaitForChild("Monetization") :: ModuleScript)
local NumberFormat = require(Shared:WaitForChild("Util"):WaitForChild("NumberFormat") :: ModuleScript)
local Net = require(Shared:WaitForChild("Net") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local Window = require(UIFolder:WaitForChild("Window") :: ModuleScript)
local Request = require(UIFolder:WaitForChild("Request") :: ModuleScript)
local DataController = require(script.Parent:WaitForChild("DataController") :: ModuleScript)
local UIController = require(script.Parent:WaitForChild("UIController") :: ModuleScript)
local CameraController = require(script.Parent:WaitForChild("CameraController") :: ModuleScript)
local SelectionController = require(script.Parent:WaitForChild("SelectionController") :: ModuleScript)
local CookingController = require(script.Parent:WaitForChild("CookingController") :: ModuleScript)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

local EventController = {}

local EVENT = EventPass.Current
local COLOR = EVENT.color
local PURPLE = EVENT.accent
local PLUS = EVENT.plusColor
local SEED = EVENT.seedIcon
local COIN = EVENT.coinIcon
local ROOM_HALF = Vector3.new(EventPass.Room.SizeX * 2 + 6, 0, EventPass.Room.SizeZ * 2 + 6)
local TIER_WIDTH = 132

local passWindow: any
local cookWindow: any
local cookList: ScrollingFrame
local cookSlot: string? = nil
local cookItem: string? = nil
local hud: ScreenGui
local hudTier: TextLabel
local hudSeeds: TextLabel
local hudSetBar: (number) -> ()
local passHeader: { [string]: any } = {}
local tierStrip: ScrollingFrame

type Overlay = {
	model: Model,
	gui: BillboardGui,
	panel: Frame,
	icon: Frame,
	text: TextLabel,
	bar: Frame,
	setBar: (number) -> (),
	recipeId: string?,
	animState: string?,
	warned: boolean?,
}
local overlays: { [Model]: Overlay } = {}

---------------------------------------------------------------------
-- Daten
---------------------------------------------------------------------
local function eventData(): any
	local ev = DataController:Get("event")
	if type(ev) ~= "table" or ev.id ~= EVENT.id then
		return { earned = 0, coins = 0, premium = false, plus = false, claimed = {}, slots = {}, stoves = {}, counters = {}, dishes = {}, levels = {} }
	end
	return ev
end

local function inEvent(): boolean
	return player:GetAttribute("InEvent") == true
end

local function tierInfo(ev: any): (number, number, number)
	local tier = EventPass.TierFor(ev.earned or 0)
	local from = EventPass.TierThreshold(tier)
	local to = EventPass.TierThreshold(math.min(tier + 1, #EventPass.Tiers))
	return tier, from, to
end

local function claimableCount(ev: any): number
	local tier = EventPass.TierFor(ev.earned or 0)
	local count = 0
	for index = 1, tier do
		for _, track in EventPass.Tracks do
			if EventPass.HasTrack(ev, track) and not ev.claimed[(EventPass.TrackKeys :: any)[track] .. index] then
				count += 1
			end
		end
	end
	return count
end

local function timeLeftText(): string
	local seconds = EventPass.SecondsLeft()
	local days = seconds // 86400
	local hours = (seconds % 86400) // 3600
	if days > 0 then
		return ("Noch %d T %d Std"):format(days, hours)
	end
	return ("Noch %d Std %d Min"):format(hours, (seconds % 3600) // 60)
end

local function now(): number
	return Workspace:GetServerTimeNow()
end

---------------------------------------------------------------------
-- Pass-Fenster
---------------------------------------------------------------------
local TRACK_COLORS = { free = COLOR, premium = PURPLE, plus = PLUS }
local TRACK_BADGES = { free = "", premium = "👑", plus = "💎" }

local function rewardBox(parent: Instance, reward: any, track: string, tier: number, ev: any, reached: number, order: number)
	local key = (EventPass.TrackKeys :: any)[track] .. tier
	local claimed = ev.claimed[key] == true
	local owned = EventPass.HasTrack(ev, track)
	local available = tier <= reached and not claimed and owned
	local emoji, text = EventPass.RewardText(reward, Recipes, Furniture)
	if reward.kind == "cash" then
		text = ("%s Cash\n(≈ %d Std. Café)"):format(NumberFormat.Compact(EventPass.CashReward(reward.amount, DataController:Get("level") or 1)), reward.amount)
	end
	local special = reward.kind == "guest" or (reward.kind == "item" and Furniture.Items[reward.id] and Furniture.Items[reward.id].objectType == "Stove")
	local base = (TRACK_COLORS :: any)[track]
	local box = C.panel({
		Name = key,
		LayoutOrder = order,
		BackgroundColor3 = if claimed then Theme.Colors.Positive:Lerp(Color3.new(1, 1, 1), 0.35)
			elseif available then base:Lerp(Color3.new(1, 1, 1), 0.15)
			elseif tier <= reached then base:Lerp(Theme.Colors.Neutral, 0.6)
			else base:Lerp(Color3.fromRGB(60, 50, 60), 0.6),
		Size = UDim2.fromScale(1, 0.28),
		Parent = parent,
	}, 0.14)
	if available then
		C.stroke(Color3.fromRGB(255, 240, 120), 3).Parent = box
	elseif special then
		C.stroke(Color3.fromRGB(255, 210, 80), 2).Parent = box
	end
	C.icon(emoji, { Size = UDim2.fromScale(0.9, 0.42), Position = UDim2.fromScale(0.05, 0.03), Parent = box }, { maxTextSize = 40 })
	C.bold({ Text = text, TextWrapped = true, Size = UDim2.fromScale(0.94, 0.34), Position = UDim2.fromScale(0.03, 0.45), Parent = box }, 14, 1.6)
	local status = if claimed then "✔"
		elseif available then "Abholen!"
		elseif not owned then (TRACK_BADGES :: any)[track]
		else "🔒"
	C.bold({ Text = status, Size = UDim2.fromScale(0.94, 0.18), Position = UDim2.fromScale(0.03, 0.8), Parent = box }, 14, 1.6)
	local badge = (TRACK_BADGES :: any)[track]
	if badge ~= "" then
		C.label({ Text = badge, Size = UDim2.fromScale(0.26, 0.22), Position = UDim2.fromScale(0.74, -0.04), Parent = box }, { maxTextSize = 20 })
	end
	local button = C.new("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = box })
	button.Activated:Connect(function()
		if available then
			Request.Toast("EventClaim", track, tier)
		elseif claimed then
			UIController:ShowToast("Schon abgeholt", "info")
		elseif tier > reached then
			UIController:ShowToast(("Ab Stufe %d – sammle %s Kürbiskerne im Event-Raum"):format(tier, SEED), "info")
		else
			UIController:ShowToast(("Nur mit dem Kürbis-Pass %s"):format((EventPass.TrackNames :: any)[track]), "info")
		end
	end)
end

local function refreshPass()
	if not passWindow or not passWindow:IsOpen() then
		return
	end
	local ev = eventData()
	local tier, from, to = tierInfo(ev)
	local maxed = tier >= #EventPass.Tiers
	passHeader.tier.Text = ("Stufe %d / %d"):format(tier, #EventPass.Tiers)
	passHeader.progress.Text = if maxed then "Alle Stufen geschafft! 🎉" else ("%d / %d %s bis Stufe %d"):format(ev.earned - from, to - from, SEED, tier + 1)
	passHeader.setBar(if maxed then 1 else (ev.earned - from) / math.max(1, to - from))
	passHeader.seeds.Text = ("%s %d Taler  ·  %s %d Kerne"):format(COIN, ev.coins or 0, SEED, ev.earned or 0)
	passHeader.time.Text = "⏳ " .. timeLeftText()
	local travelLabel = passHeader.travel:FindFirstChildWhichIsA("TextLabel", true)
	if travelLabel then
		travelLabel.Text = if inEvent() then "🏠 Zurück ins Café" else "🚪 Zum Kürbis-Fest"
	end
	local premiumLabel = passHeader.premium:FindFirstChildWhichIsA("TextLabel", true)
	if premiumLabel then
		local product = Monetization.Products.eventPremium
		premiumLabel.Text = if EventPass.HasTrack(ev, "premium") then "👑 Premium ✔" else ("👑 Premium R$ %d"):format(product and product.robux or 0)
	end
	local plusLabel = passHeader.plus:FindFirstChildWhichIsA("TextLabel", true)
	if plusLabel then
		local product = Monetization.Products.eventPremiumPlus
		plusLabel.Text = if ev.plus then "💎 Premium+ ✔" else ("💎 Premium+ R$ %d"):format(product and product.robux or 0)
	end

	C.clear(tierStrip)
	for index, entry in EventPass.Tiers do
		local column = C.new("Frame", {
			Name = "Tier" .. index,
			BackgroundTransparency = 1,
			LayoutOrder = index,
			Size = UDim2.new(0, TIER_WIDTH, 1, -14),
			Parent = tierStrip,
		})
		C.new("UIListLayout", { Padding = UDim.new(0.02, 0), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center, Parent = column })
		local reachedTier = index <= tier
		local head = C.panel({
			LayoutOrder = 0,
			BackgroundColor3 = if reachedTier then COLOR else Theme.Colors.Neutral,
			Size = UDim2.fromScale(0.7, 0.1),
			Parent = column,
		}, 0.4)
		C.bold({ Text = (if reachedTier then "✔ " else "") .. tostring(index), Size = UDim2.fromScale(0.9, 0.86), Position = UDim2.fromScale(0.05, 0.07), Parent = head }, 22)
		for order, track in EventPass.Tracks do
			rewardBox(column, (entry :: any)[track], track, index, ev, tier, order)
		end
	end
	tierStrip.CanvasSize = UDim2.fromOffset(#EventPass.Tiers * (TIER_WIDTH + 8) + 20, 0)
	-- zur ersten offenen Stufe scrollen
	local target = math.max(0, tier - 1)
	tierStrip.CanvasPosition = Vector2.new(target * (TIER_WIDTH + 8), 0)
end

local function buildPassWindow()
	passWindow = Window.new("EventPass", ("%s %s-Pass"):format(EVENT.icon, "Kürbis"), { color = COLOR, size = Vector2.new(0.92, 0.88) })
	local content = passWindow.content
	local top = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0.27), Parent = content })
	passHeader.tier = C.bold({ Text = "Stufe 0", TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.fromScale(0.3, 0.3), Parent = top }, 32)
	passHeader.time = C.label({ Text = "", TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Theme.Colors.TextMuted, Size = UDim2.fromScale(0.34, 0.24), Position = UDim2.fromScale(0.66, 0.02), Parent = top }, { maxTextSize = 20 })
	passHeader.seeds = C.label({ Text = "", Size = UDim2.fromScale(0.34, 0.24), Position = UDim2.fromScale(0.32, 0.02), Parent = top }, { maxTextSize = 22 })
	local bar, setBar = C.bar({ Size = UDim2.fromScale(1, 0.2), Position = UDim2.fromScale(0, 0.33), Parent = top }, COLOR)
	passHeader.setBar = setBar
	passHeader.progress = C.bold({ Text = "", Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = bar }, 18, 1.6)
	passHeader.travel = C.button({
		Text = "🚪 Zum Kürbis-Fest",
		Color = COLOR,
		Size = UDim2.fromScale(0.235, 0.36),
		Position = UDim2.fromScale(0, 0.6),
		Parent = top,
		OnClick = function()
			passWindow:Close()
			EventController:Travel(not inEvent())
		end,
	})
	C.button({
		Text = "🎁 Alle abholen",
		Color = Theme.Colors.Positive,
		Size = UDim2.fromScale(0.235, 0.36),
		Position = UDim2.fromScale(0.255, 0.6),
		Parent = top,
		OnClick = function()
			Request.Toast("EventClaimAll")
		end,
	})
	local function buy(productKey: string, owned: boolean)
		if owned then
			UIController:ShowToast("Hast du schon – danke! 💚", "info")
			return
		end
		local product = Monetization.Products[productKey]
		if not product or product.id == 0 then
			UIController:ShowToast("Noch nicht eingerichtet (Entwicklerprodukt-ID in Configs/Monetization eintragen). Test in Studio: /eventpremium bzw. /eventplus", "info")
			return
		end
		local ok = pcall(function()
			MarketplaceService:PromptProductPurchase(player, product.id)
		end)
		if not ok then
			UIController:ShowToast("Kauf gerade nicht möglich", "error")
		end
	end
	passHeader.premium = C.button({
		Text = "👑 Premium",
		Color = PURPLE,
		Size = UDim2.fromScale(0.235, 0.36),
		Position = UDim2.fromScale(0.51, 0.6),
		Parent = top,
		OnClick = function()
			buy("eventPremium", EventPass.HasTrack(eventData(), "premium"))
		end,
	})
	passHeader.plus = C.button({
		Text = "💎 Premium+",
		Color = PLUS,
		Size = UDim2.fromScale(0.235, 0.36),
		Position = UDim2.fromScale(0.765, 0.6),
		Parent = top,
		OnClick = function()
			buy("eventPremiumPlus", eventData().plus == true)
		end,
	})
	local labels = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0.05), Position = UDim2.fromScale(0, 0.28), Parent = content })
	C.label({ Text = "Oben: kostenlos  ·  Mitte: 👑 Premium (+25 % Extra-Kerne)  ·  Unten: 💎 Premium+ (enthält Premium, +50 % Extra-Kerne)", TextColor3 = Theme.Colors.TextMuted, Parent = labels }, { maxTextSize = 16 })
	tierStrip = C.new("ScrollingFrame", {
		Name = "Tiers",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0, 0.34),
		Size = UDim2.fromScale(1, 0.66),
		ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Colors.Outline,
		CanvasSize = UDim2.new(),
		Parent = content,
	})
	C.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = tierStrip,
	})
	C.new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 10), Parent = tierStrip })
end

function EventController:OpenPass()
	if not EventPass.IsActive() then
		UIController:ShowToast("Gerade läuft kein Event", "info")
		return
	end
	passWindow:Open()
	refreshPass()
end

---------------------------------------------------------------------
-- Kochmenü
---------------------------------------------------------------------
local cookUpgrade: TextButton
local function refreshCook()
	if not cookWindow or not cookWindow:IsOpen() or not cookItem or not cookSlot then
		return
	end
	C.clear(cookList)
	local ev = eventData()
	local slot = cookSlot :: string
	local level = ev.levels[slot] or 1
	local upgradeCost = EventPass.StoveUpgradeCost(slot, level)
	local upgradeLabel = cookUpgrade:FindFirstChildWhichIsA("TextLabel", true)
	if upgradeLabel then
		upgradeLabel.Text = if upgradeCost
			then ("⬆️ Herd Stufe %d → %d  ·  %d %s"):format(level, level + 1, upgradeCost, COIN)
			else ("⭐ Herd Stufe %d (maximal)"):format(level)
	end
	for order, dish in EventPass.DishesForStove(cookItem) do
		local recipe = Recipes.List[dish.id]
		if recipe then
			local locked = not ev.dishes[dish.id]
			local cookTime, portions = EventPass.CookParams(dish, recipe.cookTime, level)
			local card = C.panel({ Name = dish.id, LayoutOrder = order, Parent = cookList }, 0.1)
			C.styleTile(card, if locked then Theme.Colors.Neutral else COLOR, false)
			C.dish(recipe, { Size = UDim2.fromScale(0.5, 0.36), Position = UDim2.fromScale(0.25, 0.03), ZIndex = 2, Parent = card })
			C.bold({ Text = recipe.name, Size = UDim2.fromScale(0.94, 0.12), Position = UDim2.fromScale(0.03, 0.41), ZIndex = 2, Parent = card }, 20)
			local needs = (EventPass.DishIngredients :: any)[dish.id] or {}
			local enough = Ingredients.HasEnough(DataController:Get("ingredients") or {}, needs)
			C.label({
				ZIndex = 2,
				Text = ("%s · %d Portionen\nPro Portion: %d Taler + %d %s"):format(NumberFormat.Duration(cookTime), portions, dish.coins, dish.seeds, if dish.seeds == 1 then "Kern" else "Kerne"),
				Font = Theme.BodyFont,
				TextColor3 = C.NAVY,
				TextWrapped = true,
				Size = UDim2.fromScale(0.94, 0.14),
				Position = UDim2.fromScale(0.03, 0.53),
				Parent = card,
			}, { maxTextSize = 15 })
			C.label({
				ZIndex = 2,
				Text = Ingredients.FormatNames(needs, DataController:Get("ingredients") or {}),
				RichText = true,
				TextColor3 = if enough then Theme.Colors.Positive else C.NAVY,
				Size = UDim2.fromScale(0.94, 0.1),
				Position = UDim2.fromScale(0.03, 0.68),
				Parent = card,
			}, { maxTextSize = 16 })
			C.button({
				Text = if locked then ("🔓 %d %s"):format(dish.cost, COIN) else "🍳 Kochen",
				Color = if locked then PURPLE else Theme.Colors.Positive,
				Size = UDim2.fromScale(0.86, 0.16),
				Position = UDim2.fromScale(0.07, 0.8),
				Parent = card,
				OnClick = function()
					if locked then
						if (ev.coins or 0) < dish.cost then
							UIController:ShowToast(("Du brauchst %d %s (du hast %d)"):format(dish.cost, COIN, ev.coins or 0), "warning")
							return
						end
						UIController:Confirm(("%s für %d %s freischalten?"):format(recipe.name, dish.cost, COIN), function()
							Request.Toast("EventUnlockDish", dish.id)
						end, "Freischalten")
						return
					end
					local ok = Request.Toast("EventCook", slot, dish.id)
					if ok then
						cookWindow:Close()
					end
				end,
			})
		end
	end
end

local function buildCookWindow()
	cookWindow = Window.new("EventCook", "🎃 Was soll gekocht werden?", { color = COLOR })
	C.label({
		Text = "Event-Zutaten 🟠🍎🍁 sammelst du im 🎃 Kürbis-Hof der Zutaten-Welt. Fertiges kommt von selbst auf eine Theke.",
		Font = Theme.BodyFont,
		TextColor3 = Theme.Colors.TextMuted,
		TextWrapped = true,
		Size = UDim2.fromScale(0.6, 0.12),
		Parent = cookWindow.content,
	}, { maxTextSize = 17 })
	cookUpgrade = C.button({
		Text = "⬆️ Herd verbessern",
		Color = PURPLE,
		Size = UDim2.fromScale(0.38, 0.11),
		Position = UDim2.fromScale(0.62, 0),
		Parent = cookWindow.content,
		OnClick = function()
			local slot = cookSlot
			if not slot then
				return
			end
			local ev = eventData()
			local level = ev.levels[slot] or 1
			local cost = EventPass.StoveUpgradeCost(slot, level)
			if not cost then
				UIController:ShowToast("Dieser Herd ist schon voll verbessert", "info")
			elseif (ev.coins or 0) < cost then
				UIController:ShowToast(("Du brauchst %d %s (du hast %d)"):format(cost, COIN, ev.coins or 0), "warning")
			else
				UIController:Confirm(("Herd auf Stufe %d verbessern (-10 %% Kochzeit, +25 %% Portionen) für %d %s?"):format(level + 1, cost, COIN), function()
					Request.Toast("EventUpgradeStove", slot)
				end, "Verbessern")
			end
		end,
	})
	local holder = C.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromScale(0, 0.13), Size = UDim2.fromScale(1, 0.87), Parent = cookWindow.content })
	cookList = C.autoGrid(holder, 180, 0.78)
end

---------------------------------------------------------------------
-- Antippen im Raum
---------------------------------------------------------------------
local function onTap(model: Model): boolean
	if model:GetAttribute("EventOwner") == nil then
		return false
	end
	if model:GetAttribute("EventOwner") ~= player.UserId then
		return true -- fremder Raum: nichts tun
	end
	if model:GetAttribute("EventPortal") == true then
		EventController:Travel(true)
		return true
	end
	local slot = model:GetAttribute("EventSlot")
	if type(slot) ~= "string" then
		return true
	end
	local entry, kind = EventPass.SlotInfo(slot)
	if not entry then
		return true
	end
	if model:GetAttribute("Locked") == true then
		local item = Furniture.Items[entry.item]
		local name = if kind == "table" then "Tisch mit 2 Stühlen" elseif item then item.name else "Platz"
		local ev = eventData()
		if (ev.coins or 0) < entry.cost then
			UIController:ShowToast(("🔒 %s: %d %s nötig (du hast %d)"):format(name, entry.cost, COIN, ev.coins or 0), "warning")
			return true
		end
		UIController:Confirm(("%s für %d %s freischalten?"):format(name, entry.cost, COIN), function()
			Request.Toast("EventBuySlot", slot)
		end, "Freischalten")
		return true
	end
	if kind == "stove" then
		local recipeId = model:GetAttribute("Recipe")
		if type(recipeId) == "string" then
			local recipe = Recipes.List[recipeId]
			local endsAt = model:GetAttribute("EndsAt")
			local remaining = if type(endsAt) == "number" then math.max(0, endsAt - now()) else 0
			if remaining > 0 then
				UIController:ShowToast(("%s %s – fertig in %s"):format(recipe and recipe.icon or "🍳", recipe and recipe.name or "", NumberFormat.Duration(math.ceil(remaining))), "info")
			else
				UIController:ShowToast("✔ Fertig – wartet auf einen freien Platz an einer Theke", "warning")
			end
			return true
		end
		cookSlot = slot
		cookItem = entry.item
		cookWindow:Open()
		refreshCook()
	elseif kind == "counter" then
		local recipeId = model:GetAttribute("Recipe")
		local recipe = type(recipeId) == "string" and Recipes.List[recipeId]
		if recipe then
			UIController:ShowToast(("%s %s × %d auf der Theke"):format(recipe.icon, recipe.name, model:GetAttribute("Count") or 0), "info")
		else
			UIController:ShowToast(("Leere Theke (bis %d Portionen)"):format(EventPass.Room.CounterCapacity), "info")
		end
	else
		UIController:ShowToast("Tisch für 2 Kürbis-Gäste", "info")
	end
	return true
end

---------------------------------------------------------------------
-- Anzeigen über Herden und Theken
---------------------------------------------------------------------
local function createOverlay(model: Model): Overlay?
	local base = model.PrimaryPart
	if not base then
		return nil
	end
	local gui: BillboardGui = C.new("BillboardGui", {
		Name = "EventOverlay",
		ResetOnSpawn = false, -- sonst nach einem Ausflug in die Zutaten-Welt gelöscht
		Size = UDim2.new(4.5, 0, 1.4, 0),
		StudsOffsetWorldSpace = Vector3.new(0, 6, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		MaxDistance = 400,
		Adornee = base,
		Parent = playerGui,
	})
	local panel = C.panel({ Size = UDim2.fromScale(1, 1), Parent = gui }, 0.45)
	local icon = C.new("Frame", { Name = "Icon", BackgroundTransparency = 1, Size = UDim2.fromScale(0.28, 0.9), Position = UDim2.fromScale(0.02, 0.05), Parent = panel })
	local text = C.label({ Name = "Text", Text = "", Size = UDim2.fromScale(0.66, 0.45), Position = UDim2.fromScale(0.31, 0.06), Parent = panel }, { maxTextSize = 22 })
	local bar, setBar = C.bar({ Size = UDim2.fromScale(0.62, 0.3), Position = UDim2.fromScale(0.32, 0.58), Parent = panel }, COLOR)
	return { model = model, gui = gui, panel = panel, icon = icon, text = text, bar = bar, setBar = setBar, recipeId = nil, animState = nil }
end

local function setIcon(overlay: Overlay, key: string, recipe: any?, emoji: string?)
	if overlay.recipeId == key then
		return
	end
	overlay.recipeId = key
	C.clear(overlay.icon)
	if recipe then
		C.dish(recipe, { Size = UDim2.fromScale(1, 1), Parent = overlay.icon })
	elseif emoji then
		C.label({ Text = emoji, Parent = overlay.icon }, { maxTextSize = 40 })
	end
end

local function setAnim(overlay: Overlay, state: string)
	if overlay.animState ~= state then
		overlay.animState = state
		CookingController:SetStoveAnimState(overlay.model, state)
	end
end

local function updateOverlay(overlay: Overlay, serverNow: number)
	local model = overlay.model
	local kind = model:GetAttribute("EventKind")
	local visible = inEvent()
	overlay.gui.Enabled = visible
	if not visible then
		return
	end
	if model:GetAttribute("Locked") == true then
		setIcon(overlay, "locked", nil, "🔒")
		overlay.text.Text = ("%d %s"):format(model:GetAttribute("Cost") or 0, COIN)
		overlay.text.TextColor3 = Theme.Colors.Text
		overlay.bar.Visible = false
		overlay.panel.BackgroundColor3 = Theme.Colors.PanelDark
		overlay.gui.Size = UDim2.new(3.6, 0, 1.2, 0)
		if kind == "stove" then
			setAnim(overlay, "Idle")
		end
		return
	end
	overlay.panel.BackgroundColor3 = Theme.Colors.Panel
	overlay.gui.Size = UDim2.new(4.5, 0, 1.4, 0)
	local recipeId = model:GetAttribute("Recipe")
	local recipe = if type(recipeId) == "string" then Recipes.List[recipeId] else nil
	if kind == "stove" then
		if not recipe then
			setIcon(overlay, "idle", nil, "🍳")
			overlay.text.Text = "Kochen!"
			overlay.text.TextColor3 = Theme.Colors.Positive
			overlay.bar.Visible = false
			setAnim(overlay, "Idle")
			return
		end
		setIcon(overlay, recipe.id, recipe, nil)
		local endsAt = model:GetAttribute("EndsAt")
		local remaining = if type(endsAt) == "number" then endsAt - serverNow else 0
		if remaining > 0 then
			overlay.text.Text = NumberFormat.Duration(math.ceil(remaining))
			overlay.text.TextColor3 = Theme.Colors.Text
			overlay.bar.Visible = true
			overlay.setBar(1 - remaining / math.max(1, recipe.cookTime))
			setAnim(overlay, "Cooking")
		else
			overlay.text.Text = "Theke voll!"
			overlay.text.TextColor3 = Theme.Colors.Danger
			overlay.bar.Visible = false
			setAnim(overlay, "Ready")
		end
	else
		-- Theke
		local count = model:GetAttribute("Count") or 0
		if not recipe or count <= 0 then
			overlay.gui.Enabled = false
			return
		end
		setIcon(overlay, recipe.id, recipe, nil)
		overlay.text.Text = ("× %d"):format(count)
		overlay.text.TextColor3 = Theme.Colors.Text
		overlay.bar.Visible = true
		overlay.setBar(count / EventPass.Room.CounterCapacity)
	end
end

local function trackModel(model: Instance)
	if not model:IsA("Model") or overlays[model] then
		return
	end
	if model:GetAttribute("EventOwner") ~= player.UserId then
		return
	end
	local slot = model:GetAttribute("EventSlot")
	local kind = model:GetAttribute("EventKind")
	-- nur das Hauptmodell eines Platzes (Stühle haben "<slot>_L/_R" als Namen)
	if type(slot) ~= "string" or model.Name ~= slot or (kind ~= "stove" and kind ~= "counter" and model:GetAttribute("Locked") ~= true) then
		return
	end
	local overlay = createOverlay(model)
	if overlay then
		overlays[model] = overlay
	end
end

local function stepOverlays()
	local serverNow = now()
	for model, overlay in overlays do
		if not overlay.gui.Parent then
			-- Anzeige ging verloren: neu anlegen
			overlays[model] = nil
			trackModel(model)
		elseif not model:IsDescendantOf(Workspace) then
			overlay.gui:Destroy()
			if overlay.animState then
				CookingController:SetStoveAnimState(model, "Idle")
			end
			overlays[model] = nil
		else
			local ok, err = pcall(updateOverlay, overlay, serverNow)
			if not ok and not overlay.warned then
				overlay.warned = true
				warn("[EventController] Anzeige: " .. tostring(err))
			end
		end
	end
end

---------------------------------------------------------------------
-- Leiste im Raum + Moduswechsel
---------------------------------------------------------------------
local function refreshHud()
	local ev = eventData()
	local tier, from, to = tierInfo(ev)
	local maxed = tier >= #EventPass.Tiers
	hudTier.Text = ("%s Stufe %d"):format(EVENT.icon, tier)
	hudSeeds.Text = ("%s %d Kerne"):format(SEED, ev.earned or 0)
	hudSetBar(if maxed then 1 else (ev.earned - from) / math.max(1, to - from))
	UIController:SetSideBadge("Event", claimableCount(ev))
end

local function buildHud()
	hud = C.new("ScreenGui", {
		Name = "EventHud",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 3,
		Enabled = false,
		Parent = playerGui,
	})
	-- unten (die untere Café-Leiste ist im Raum ausgeblendet), damit oben Level/Cash/Sterne frei bleiben
	local panel = C.panel({
		BackgroundColor3 = PURPLE,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.fromScale(0.5, 0.09),
		Parent = hud,
	}, 0.35)
	C.sizeLimit(Vector2.new(560, 64)).Parent = panel
	hudTier = C.bold({ Text = "", TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.fromScale(0.3, 0.8), Position = UDim2.fromScale(0.04, 0.1), Parent = panel }, 26)
	local _bar, setBar = C.bar({ Size = UDim2.fromScale(0.36, 0.36), Position = UDim2.fromScale(0.34, 0.32), Parent = panel }, COLOR)
	hudSetBar = setBar
	hudSeeds = C.bold({ Text = "", Size = UDim2.fromScale(0.24, 0.8), Position = UDim2.fromScale(0.72, 0.1), Parent = panel }, 26)

	C.button({
		Text = "📜 Pass",
		Color = COLOR,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -8, 0.91, -14),
		Size = UDim2.fromScale(0.14, 0.08),
		Parent = hud,
		OnClick = function()
			EventController:OpenPass()
		end,
	})
	C.button({
		Text = "🏠 Café",
		Color = Theme.Colors.Positive,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -8, 1, -10),
		Size = UDim2.fromScale(0.14, 0.08),
		Parent = hud,
		OnClick = function()
			EventController:Travel(false)
		end,
	})
	C.label({
		Name = "Hint",
		Text = "Tippe auf einen Kürbis-Herd zum Kochen · 🔒-Plätze schaltest du mit Kürbistalern frei · Kerne 🌰 füllen den Pass",
		TextColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0.9, -16),
		Size = UDim2.fromScale(0.6, 0.045),
		Parent = hud,
	}, { maxTextSize = 20, outline = true })
end

local function applyMode()
	local active = inEvent()
	hud.Enabled = active
	if active then
		local center = player:GetAttribute("EventRoomCenter")
		if typeof(center) == "Vector3" then
			CameraController:SetOverride(center, ROOM_HALF, 200)
		end
		SelectionController:Clear()
		UIController:SetBottomBarVisible(false)
		UIController:SetSideBarVisible(false)
		-- oben statt Cash die Kürbistaler zeigen
		UIController:SetCashOverride(function(): number
			return eventData().coins or 0
		end, COIN, COLOR)
		refreshHud()
	else
		CameraController:ClearOverride()
		UIController:SetBottomBarVisible(true)
		UIController:SetSideBarVisible(true)
		UIController:SetCashOverride(nil)
	end
	refreshPass()
end

function EventController:Travel(enter: boolean)
	if enter and player:GetAttribute("InSim") == true then
		UIController:ShowToast("Geh erst zurück ins Café", "warning")
		return
	end
	Request.Toast("EventTravel", enter)
end

---------------------------------------------------------------------
-- Effekte: +Kerne über dem Gast
---------------------------------------------------------------------
local function showSeeds(position: Vector3, amount: number, coins: number)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = position
	anchor.Parent = Workspace
	local gui: BillboardGui = C.new("BillboardGui", { Size = UDim2.fromOffset(210, 40), AlwaysOnTop = true, LightInfluence = 0, Adornee = anchor, Parent = anchor })
	local label = C.bold({ Text = ("+%d Taler  +%d %s"):format(coins, amount, if amount == 1 then "Kern" else "Kerne"), TextColor3 = Color3.fromRGB(255, 200, 90), Parent = gui }, 30)
	TweenService:Create(anchor, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = position + Vector3.new(0, 4, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1 }):Play()
	task.delay(1.5, function()
		anchor:Destroy()
	end)
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function EventController:Init()
	buildPassWindow()
	buildCookWindow()
	buildHud()
end

function EventController:Start()
	if not EventPass.IsActive() then
		return
	end
	UIController:AddSideButton("Event", EVENT.icon, COLOR, 2, function()
		EventController:OpenPass()
	end)
	SelectionController:RegisterTapHandler(onTap, true)
	player:GetAttributeChangedSignal("InEvent"):Connect(applyMode)
	DataController:OnLoaded(function()
		refreshHud()
	end)
	DataController.Changed:Connect(function(key: string)
		if key == "event" then
			refreshHud()
			if inEvent() then
				UIController:RefreshCashOverride()
			end
			refreshPass()
			refreshCook()
		elseif key == "level" or key == "ingredients" then
			refreshCook()
		end
	end)
	Net.Event("Effect").OnClientEvent:Connect(function(kind: string, data: any)
		if kind == "eventSeeds" and type(data) == "table" and typeof(data.position) == "Vector3" and type(data.amount) == "number" and inEvent() then
			showSeeds(data.position, data.amount, tonumber(data.coins) or 0)
		end
	end)
	-- Modelle der Event-Räume erfassen
	local roomsFolder = Workspace:WaitForChild("EventRooms", 30)
	if roomsFolder then
		for _, descendant in roomsFolder:GetDescendants() do
			trackModel(descendant)
		end
		roomsFolder.DescendantAdded:Connect(function(descendant)
			if descendant:IsA("Model") then
				task.defer(trackModel, descendant)
			end
		end)
		-- Attribute kommen nach dem Modell an: gelegentlich nachholen
		task.spawn(function()
			while true do
				task.wait(3)
				for _, descendant in roomsFolder:GetDescendants() do
					if descendant:IsA("Model") and not overlays[descendant] then
						trackModel(descendant)
					end
				end
			end
		end)
	end
	local accumulator = 0
	RunService.RenderStepped:Connect(function(dt: number)
		accumulator += dt
		if accumulator >= 0.2 then
			accumulator = 0
			stepOverlays()
		end
	end)
	-- Seiten-Knopf: Abhol-Zähler nach dem Laden
	task.defer(refreshHud)
end

return EventController
]=])

install("StarterPlayer", {"StarterPlayerScripts", "Controllers"}, "ExtrasController", "ModuleScript", [=[
--!strict
--[[
	ExtrasController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/ExtrasController

	Kleinere Extras:
	  - 💎 Robux-Shop (Knopf oben links): Gamepässe und Entwicklerprodukte aus Configs/Monetization
	  - Event-Banner unter der oberen Leiste, solange ein Saison-Event läuft (Configs/Events)
	  - Hintergrundmusik (Configs/Music) mit 🔊/🔇-Knopf (gespeichert in data.settings.music)
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local Monetization = require(Configs:WaitForChild("Monetization") :: ModuleScript)
local Events = require(Configs:WaitForChild("Events") :: ModuleScript)
local Music = require(Configs:WaitForChild("Music") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local Window = require(UIFolder:WaitForChild("Window") :: ModuleScript)
local Request = require(UIFolder:WaitForChild("Request") :: ModuleScript)
local DataController = require(script.Parent:WaitForChild("DataController") :: ModuleScript)
local UIController = require(script.Parent:WaitForChild("UIController") :: ModuleScript)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

local ExtrasController = {}

local ROBUX_COLOR = Color3.fromRGB(80, 200, 120)

local storeWindow: any
local storeList: ScrollingFrame

---------------------------------------------------------------------
-- Robux-Shop
---------------------------------------------------------------------
local function storeCard(order: number, entry: any, isPass: boolean)
	local owned = isPass and player:GetAttribute("Pass_" .. entry.key) == true
	local available = entry.id ~= 0
	local card = C.panel({ Name = "Card", LayoutOrder = order, Parent = storeList }, 0.1)
	C.styleTile(card, if owned then Theme.Colors.Zombie else ROBUX_COLOR, owned)
	local icon = C.icon(entry.icon, { Size = UDim2.fromScale(0.74, 0.32), Position = UDim2.fromScale(0.13, 0.03), ZIndex = 2, Parent = card }, { maxTextSize = 60, imageScale = 1.1, imageKey = "store_" .. tostring(entry.key) })
	C.hoverWiggle(card, icon)
	C.bold({ Text = entry.name, Size = UDim2.fromScale(0.92, 0.13), Position = UDim2.fromScale(0.04, 0.36), ZIndex = 2, Parent = card }, 22)
	C.label({
		ZIndex = 2,
		Text = entry.description,
		Font = Theme.BodyFont,
		TextColor3 = C.NAVY:Lerp(Color3.new(1, 1, 1), 0.2),
		TextWrapped = true,
		Size = UDim2.fromScale(0.92, 0.26),
		Position = UDim2.fromScale(0.04, 0.5),
		Parent = card,
	}, { maxTextSize = 15 })
	C.button({
		Text = if owned then "✔ Gekauft" elseif not available then "Bald verfügbar" else ("R$ %d"):format(entry.robux),
		Color = if owned or not available then Theme.Colors.Neutral else ROBUX_COLOR,
		Size = UDim2.fromScale(0.86, 0.15),
		Position = UDim2.fromScale(0.07, 0.8),
		Parent = card,
		OnClick = function()
			if owned then
				return
			end
			if not available then
				UIController:ShowToast("Dieses Angebot ist noch nicht eingerichtet", "info")
				return
			end
			local ok = pcall(function()
				if isPass then
					MarketplaceService:PromptGamePassPurchase(player, entry.id)
				else
					MarketplaceService:PromptProductPurchase(player, entry.id)
				end
			end)
			if not ok then
				UIController:ShowToast("Kauf gerade nicht möglich", "error")
			end
		end,
	})
end

local function refreshStore()
	if not storeWindow or not storeWindow:IsOpen() then
		return
	end
	C.clear(storeList)
	local order = 0
	for _, pass in Monetization.SortedPasses() do
		order += 1
		storeCard(order, pass, true)
	end
	for _, product in Monetization.SortedProducts() do
		if not product.storeHidden then
			order += 1
			storeCard(order, product, false)
		end
	end
end

local function buildStore()
	storeWindow = Window.new("RobuxStore", "💎 Robux-Shop", { color = ROBUX_COLOR })
	C.label({
		Text = "Alles hier ist freiwillig – das Spiel ist auch ohne komplett spielbar. Danke für deine Unterstützung! 💚",
		Font = Theme.BodyFont,
		TextColor3 = Theme.Colors.TextMuted,
		TextWrapped = true,
		Size = UDim2.fromScale(1, 0.1),
		Parent = storeWindow.content,
	}, { maxTextSize = 18 })
	local holder = C.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0, 0.12),
		Size = UDim2.fromScale(1, 0.88),
		Parent = storeWindow.content,
	})
	storeList = C.autoGrid(holder, 160, 0.8)
end

---------------------------------------------------------------------
-- Event-Banner
---------------------------------------------------------------------
local function buildEventBanner()
	local event = Events.GetActive(os.time())
	if not event then
		return
	end
	local gui = C.new("ScreenGui", {
		Name = "EventBanner",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 2,
		Parent = playerGui,
	})
	local banner = C.panel({
		Name = "Banner",
		BackgroundColor3 = event.color,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0.12, 8),
		Size = UDim2.fromScale(0.34, 0.075),
		Parent = gui,
	}, 0.4)
	C.sizeLimit(Vector2.new(360, 48)).Parent = banner
	C.label({
		Text = ("%s %s läuft! Tippen für Infos"):format(event.icon, event.name),
		TextColor3 = Theme.Colors.TextOnColor,
		Size = UDim2.fromScale(0.94, 0.8),
		Position = UDim2.fromScale(0.03, 0.1),
		Parent = banner,
	}, { maxTextSize = 20, outline = true })
	local button = C.new("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = banner })
	button.Activated:Connect(function()
		UIController:ShowToast(("%s %s – %s Event-Rezepte findest du im Kochbuch unter 🎉 Event."):format(event.icon, event.name, event.description), "info")
	end)
	-- nach ein paar Sekunden ausblenden (Infos gibt es im Kochbuch unter 🎉 Event)
	task.delay(8, function()
		if gui.Parent then
			C.fadeOutAndDestroy(banner)
		end
	end)
end

---------------------------------------------------------------------
-- Musik
---------------------------------------------------------------------
local musicSound: Sound? = nil
local trackIndex = 0

local function musicEnabled(): boolean
	local settings = DataController:Get("settings")
	return not (type(settings) == "table" and settings.music == false)
end

local function playNext()
	local sound = musicSound
	if not sound or #Music.Tracks == 0 then
		return
	end
	trackIndex = trackIndex % #Music.Tracks + 1
	sound.SoundId = Music.Tracks[trackIndex]
	if musicEnabled() then
		sound:Play()
	end
end

local function applyMusicSetting()
	local enabled = musicEnabled()
	UIController:SetSideEmoji("Music", if enabled then "🔊" else "🔇")
	local sound = musicSound
	if not sound then
		return
	end
	if enabled and not sound.IsPlaying then
		if sound.SoundId == "" then
			playNext()
		else
			sound:Resume()
		end
	elseif not enabled and sound.IsPlaying then
		sound:Pause()
	end
end

local function setupMusic()
	if #Music.Tracks > 0 then
		local sound = Instance.new("Sound")
		sound.Name = "BackgroundMusic"
		sound.Volume = Music.Volume
		sound.Looped = #Music.Tracks == 1
		sound.Parent = SoundService
		sound.Ended:Connect(playNext)
		musicSound = sound
	end
	UIController:AddSideButton("Music", "🔊", Theme.Colors.Neutral, 9, function()
		Request.Toast("SetSetting", "music", not musicEnabled())
	end)
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function ExtrasController:Init()
	buildStore()
end

function ExtrasController:Start()
	UIController:AddSideButton("Store", "💎", ROBUX_COLOR, 3, function()
		storeWindow:Open()
		refreshStore()
	end)
	setupMusic()
	buildEventBanner()
	-- Café öffnen/schließen (Pause): 🔓 = offen, 🔒 = geschlossen
	local function cafeClosed(): boolean
		local settings = DataController:Get("settings")
		return type(settings) == "table" and settings.cafeClosed == true
	end
	local function applyCafeButton()
		UIController:SetSideEmoji("CafeOpen", if cafeClosed() then "🔒" else "🔓")
	end
	UIController:AddSideButton("CafeOpen", "🔓", Color3.fromRGB(200, 120, 70), 8, function()
		if cafeClosed() then
			Request.Toast("SetSetting", "cafeClosed", false)
		else
			UIController:Confirm(
				"Café schließen?\nEs kommen keine neuen Gäste, wartende Gäste gehen (ohne Stern-Abzug) und alle Zombies ruhen sich aus.\nKochen geht trotzdem: dein Koch wird dafür kurz geweckt.",
				function()
					Request.Toast("SetSetting", "cafeClosed", true)
				end,
				"Schließen"
			)
		end
	end)
	DataController:OnLoaded(function()
		applyMusicSetting()
		applyCafeButton()
	end)
	DataController.Changed:Connect(function(key: string)
		if key == "settings" then
			applyMusicSetting()
			applyCafeButton()
		end
	end)
	-- Gekaufte Gamepässe sofort im Shop anzeigen
	player.AttributeChanged:Connect(function(name: string)
		if string.sub(name, 1, 5) == "Pass_" then
			refreshStore()
		end
	end)
end

return ExtrasController
]=])

install("StarterPlayer", {"StarterPlayerScripts", "Controllers"}, "InputController", "ModuleScript", [=[
--!strict
--[[
	InputController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/InputController

	Vereinheitlicht Maus, Touch und Tastatur zu einfachen Signalen:
	  Tap(screenPos)          kurzer Klick / Tipp ohne Bewegung
	  DragBegan(screenPos)    Ziehen beginnt (Startposition)
	  DragMoved(screenPos)    Ziehen läuft
	  DragEnded(screenPos)    Ziehen endet
	  Zoom(factor)            < 1 = reinzoomen, > 1 = rauszoomen (Mausrad, Pinch, +/-)
	  Rotate(direction)       -1 / 1 (Q / E)

	Eingaben, die auf der UI beginnen (gameProcessed), werden ignoriert.
	Bildschirmpositionen sind GUI-Koordinaten (wie InputObject.Position).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Configs"):WaitForChild("GameConfig") :: ModuleScript)
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal") :: ModuleScript)

local DRAG_THRESHOLD: number = GameConfig.Input.DragThreshold
local WHEEL_STEP: number = GameConfig.Camera.WheelZoomStep
local KEY_ZOOM_STEP: number = GameConfig.Camera.ButtonZoomStep

local InputController = {}

InputController.Tap = Signal.new()
InputController.DragBegan = Signal.new()
InputController.DragMoved = Signal.new()
InputController.DragEnded = Signal.new()
InputController.Zoom = Signal.new()
InputController.Rotate = Signal.new()

type Pointer = {
	inputType: Enum.UserInputType,
	touch: InputObject?,
	start: Vector2,
	position: Vector2,
	dragging: boolean,
	allowTap: boolean,
}

local enabled = true
local pointer: Pointer? = nil
local touches: { [InputObject]: Vector2 } = {}
local touchCount = 0
local pinchActive = false
local lastPinchDistance = 0
local keysDown: { [Enum.KeyCode]: boolean } = {}

local PAN_KEYS: { [Enum.KeyCode]: Vector2 } = {
	[Enum.KeyCode.W] = Vector2.new(0, 1),
	[Enum.KeyCode.Up] = Vector2.new(0, 1),
	[Enum.KeyCode.S] = Vector2.new(0, -1),
	[Enum.KeyCode.Down] = Vector2.new(0, -1),
	[Enum.KeyCode.A] = Vector2.new(-1, 0),
	[Enum.KeyCode.Left] = Vector2.new(-1, 0),
	[Enum.KeyCode.D] = Vector2.new(1, 0),
	[Enum.KeyCode.Right] = Vector2.new(1, 0),
}

local function toVector2(input: InputObject): Vector2
	return Vector2.new(input.Position.X, input.Position.Y)
end

---------------------------------------------------------------------
-- Ein-Zeiger-Logik (Maus oder ein Finger)
---------------------------------------------------------------------
local function beginPointer(position: Vector2, inputType: Enum.UserInputType, touch: InputObject?, allowTap: boolean)
	pointer = {
		inputType = inputType,
		touch = touch,
		start = position,
		position = position,
		dragging = false,
		allowTap = allowTap,
	}
end

local function movePointer(position: Vector2)
	local current = pointer
	if not current then
		return
	end
	current.position = position
	if not current.dragging and (position - current.start).Magnitude >= DRAG_THRESHOLD then
		current.dragging = true
		InputController.DragBegan:Fire(current.start)
	end
	if current.dragging then
		InputController.DragMoved:Fire(position)
	end
end

-- cancelled = true: kein Tap auslösen (z. B. zweiter Finger kam dazu)
local function endPointer(position: Vector2?, cancelled: boolean)
	local current = pointer
	if not current then
		return
	end
	pointer = nil
	local finalPosition = position or current.position
	if current.dragging then
		InputController.DragEnded:Fire(finalPosition)
	elseif not cancelled and current.allowTap then
		InputController.Tap:Fire(finalPosition)
	end
end

---------------------------------------------------------------------
-- Touch / Pinch
---------------------------------------------------------------------
local function getTwoTouches(): (Vector2?, Vector2?)
	local first: Vector2? = nil
	local second: Vector2? = nil
	for _, position in touches do
		if not first then
			first = position
		elseif not second then
			second = position
			break
		end
	end
	return first, second
end

local function updatePinch()
	local a, b = getTwoTouches()
	if not a or not b then
		return
	end
	local distance = (a - b).Magnitude
	if lastPinchDistance > 0 and distance > 0 then
		InputController.Zoom:Fire(lastPinchDistance / distance)
	end
	lastPinchDistance = distance
end

---------------------------------------------------------------------
-- Event-Handler
---------------------------------------------------------------------
local function onInputBegan(input: InputObject, gameProcessed: boolean)
	local inputType = input.UserInputType

	if inputType == Enum.UserInputType.Keyboard then
		if gameProcessed or not enabled then
			return
		end
		local key = input.KeyCode
		if PAN_KEYS[key] then
			keysDown[key] = true
		elseif key == Enum.KeyCode.Q then
			InputController.Rotate:Fire(-1)
		elseif key == Enum.KeyCode.E then
			InputController.Rotate:Fire(1)
		elseif key == Enum.KeyCode.Equals or key == Enum.KeyCode.KeypadPlus then
			InputController.Zoom:Fire(KEY_ZOOM_STEP)
		elseif key == Enum.KeyCode.Minus or key == Enum.KeyCode.KeypadMinus then
			InputController.Zoom:Fire(1 / KEY_ZOOM_STEP)
		end
		return
	end

	if gameProcessed or not enabled then
		return
	end

	if inputType == Enum.UserInputType.MouseButton1 or inputType == Enum.UserInputType.MouseButton2 then
		if pointer then
			return
		end
		-- Rechte Maustaste: nur ziehen, nie auswählen
		beginPointer(toVector2(input), inputType, nil, inputType == Enum.UserInputType.MouseButton1)
	elseif inputType == Enum.UserInputType.Touch then
		touches[input] = toVector2(input)
		touchCount += 1
		if touchCount == 1 and not pinchActive then
			beginPointer(toVector2(input), inputType, input, true)
		elseif touchCount >= 2 then
			-- Zweiter Finger: Ziehen/Tippen abbrechen, Pinch-Zoom starten
			endPointer(nil, true)
			pinchActive = true
			lastPinchDistance = 0
			updatePinch()
		end
	end
end

local function onInputChanged(input: InputObject, gameProcessed: boolean)
	local inputType = input.UserInputType

	if inputType == Enum.UserInputType.MouseMovement then
		local current = pointer
		if current and current.inputType ~= Enum.UserInputType.Touch then
			movePointer(toVector2(input))
		end
	elseif inputType == Enum.UserInputType.MouseWheel then
		if gameProcessed or not enabled then
			return
		end
		local direction = input.Position.Z
		if direction ~= 0 then
			InputController.Zoom:Fire(WHEEL_STEP ^ direction)
		end
	elseif inputType == Enum.UserInputType.Touch then
		if not touches[input] then
			return
		end
		touches[input] = toVector2(input)
		if pinchActive then
			updatePinch()
		else
			local current = pointer
			if current and current.touch == input then
				movePointer(toVector2(input))
			end
		end
	end
end

local function onInputEnded(input: InputObject, _gameProcessed: boolean)
	local inputType = input.UserInputType

	if inputType == Enum.UserInputType.Keyboard then
		keysDown[input.KeyCode] = nil
	elseif inputType == Enum.UserInputType.MouseButton1 or inputType == Enum.UserInputType.MouseButton2 then
		local current = pointer
		if current and current.inputType == inputType then
			endPointer(toVector2(input), false)
		end
	elseif inputType == Enum.UserInputType.Touch then
		if not touches[input] then
			return
		end
		touches[input] = nil
		touchCount = math.max(0, touchCount - 1)
		local current = pointer
		if current and current.touch == input then
			endPointer(toVector2(input), false)
		end
		if touchCount < 2 then
			lastPinchDistance = 0
		end
		if touchCount == 0 then
			-- Erst wenn alle Finger weg sind, wieder normales Ziehen erlauben (verhindert Sprünge)
			pinchActive = false
		end
	end
end

---------------------------------------------------------------------
-- Öffentliche API
---------------------------------------------------------------------

-- Gedrückte Pfeil-/WASD-Tasten als Richtung (x = rechts, y = vorwärts)
function InputController:GetKeyboardPan(): Vector2
	if not enabled or UserInputService:GetFocusedTextBox() then
		return Vector2.zero
	end
	local direction = Vector2.zero
	for key in keysDown do
		local vector = PAN_KEYS[key]
		if vector then
			direction += vector
		end
	end
	return direction
end

function InputController:IsDragging(): boolean
	local current = pointer
	return current ~= nil and current.dragging
end

-- Alle Welt-Eingaben an/aus (z. B. während ein Vollbild-Menü offen ist)
local menuEnabled = true
local worldEnabled = true

local function applyEnabled()
	enabled = menuEnabled and worldEnabled
	if not enabled then
		endPointer(nil, true)
		table.clear(keysDown)
	end
end

function InputController:SetEnabled(value: boolean)
	menuEnabled = value
	applyEnabled()
end

-- Café-Steuerung aus, solange man in der Zutaten-Welt mit dem Avatar unterwegs ist
function InputController:SetWorldEnabled(value: boolean)
	worldEnabled = value
	applyEnabled()
end

function InputController:IsEnabled(): boolean
	return enabled
end

function InputController:Start()
	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.InputChanged:Connect(onInputChanged)
	UserInputService.InputEnded:Connect(onInputEnded)
	UserInputService.WindowFocusReleased:Connect(function()
		endPointer(nil, true)
		table.clear(keysDown)
		table.clear(touches)
		touchCount = 0
		pinchActive = false
	end)
end

return InputController
]=])

if type(recording) == "string" then
	pcall(function()
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end)
end
print(("[Installer] Teil 12/17 fertig: %d Skripte installiert, %d Fehler"):format(installed, failed))
