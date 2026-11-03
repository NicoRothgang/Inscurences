--!strict
--[[
	PetController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/PetController

	- Zeigt die Pets aller Spieler in der Zutaten-Welt (nur auf dem Client, Spieler-Attribute
	  "EquippedPets" und "PetTarget" vom Server). Pets schweben hinter ihrem Besitzer her und
	  hüpfen um die Quelle herum, die sie gerade abbauen.
	- 🐾 Pet-Fenster: alle Pets, Ausrüsten per Antippen, "Beste ausrüsten", Freilassen
	- Pet-Modelle für Ei-Anzeige und Schlüpf-Animation (EggController)
	Eigene Pet-Modelle: ReplicatedStorage/Assets/Pets/<petId> (Model, wird skaliert); sonst Platzhalter.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local Pets = require(Configs:WaitForChild("Pets") :: ModuleScript)
local Upgrades = require(Configs:WaitForChild("Upgrades") :: ModuleScript)
local UIIcons = require(Configs:WaitForChild("UIIcons") :: ModuleScript)
local NumberFormat = require(Shared:WaitForChild("Util"):WaitForChild("NumberFormat") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local Window = require(UIFolder:WaitForChild("Window") :: ModuleScript)
local Request = require(UIFolder:WaitForChild("Request") :: ModuleScript)
local DataController = require(script.Parent:WaitForChild("DataController") :: ModuleScript)
local UIController = require(script.Parent:WaitForChild("UIController") :: ModuleScript)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

local PetController = {}

local PET_SIZE = 2.1
local PATTERN_TRANSPARENCY = 0.35 -- Hintergrund-Muster im Inventar (0 = voll sichtbar, 1 = unsichtbar)
local FLYING_SCALE = 1.2 -- schwebende Pets (Flügel, Geister …) etwas größer
local PET_FILL_LIGHT = 0.9 -- Helligkeit des Aufhell-Lichts an eigenen Pet-Modellen (0 = aus)
local FOLLOW_SPEED = 8

type PetVisual = { model: Model, offset: number, position: Vector3, hop: boolean, lift: number }

local petFolder: Folder
local visuals: { [Player]: { key: string, pets: { PetVisual } } } = {}
local window: any
local list: ScrollingFrame
local headerLabel: TextLabel

---------------------------------------------------------------------
-- Modelle
---------------------------------------------------------------------
local function ball(parent: Model, name: string, size: number, offset: Vector3, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(size, size, size)
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CastShadow = false
	p.CFrame = CFrame.new(offset)
	p.Parent = parent
	return p
end

local function buildPetModel(petId: string, golden: boolean?): Model
	local pet = Pets.List[petId]
	local custom = ReplicatedStorage:FindFirstChild("Assets")
	local folder = custom and custom:FindFirstChild("Pets")
	local template = folder and folder:FindFirstChild(petId)
	if template and (template:IsA("Model") or template:IsA("BasePart")) then
		local clone: Model
		if template:IsA("Model") then
			clone = template:Clone()
		else
			clone = Instance.new("Model")
			template:Clone().Parent = clone
		end
		local gold = Color3.fromRGB(255, 200, 50)
		local firstPart: BasePart? = nil
		for _, descendant in clone:GetDescendants() do
			if descendant:IsA("BaseScript") or descendant:IsA("ModuleScript") then
				descendant:Destroy()
			elseif descendant:IsA("BasePart") then
				descendant.Anchored = true
				descendant.CanCollide = false
				descendant.CanQuery = false
				descendant.CastShadow = false
				firstPart = firstPart or descendant
				-- noch grau (frisch importiert, ohne Textur): Farbe des Pets übernehmen
				local textured = descendant:FindFirstChildOfClass("SurfaceAppearance") ~= nil
					or (descendant:IsA("MeshPart") and descendant.TextureID ~= "")
				local r, g, b = descendant.Color.R * 255, descendant.Color.G * 255, descendant.Color.B * 255
				if not textured and math.abs(r - 163) < 3 and math.abs(g - 162) < 3 and math.abs(b - 165) < 3 and pet then
					descendant.Color = pet.color
					descendant.Material = Enum.Material.SmoothPlastic
				end
				-- goldene Version: alles golden einfärben
				if golden then
					descendant.Color = descendant.Color:Lerp(gold, 0.75)
					descendant.Material = Enum.Material.Foil
				end
			end
		end
		if not firstPart then
			clone:Destroy()
		else
			clone.WorldPivot = CFrame.new(clone:GetPivot().Position)
			local _, size = clone:GetBoundingBox()
			local sizeFactor = if pet and pet.movement == "float" then FLYING_SCALE else 1
			clone:ScaleTo(clone:GetScale() * (PET_SIZE * 1.4 * sizeFactor) / math.max(size.X, size.Y, size.Z, 0.1))
			if golden then
				local sparkles = Instance.new("Sparkles")
				sparkles.SparkleColor = Color3.fromRGB(255, 230, 120)
				sparkles.Parent = firstPart
			end
			-- sanftes Aufhell-Licht vorne unten, damit die Unterseite nicht so dunkel wirkt
			local box, boxSize = clone:GetBoundingBox()
			local fill = Instance.new("Attachment")
			fill.Name = "FillLight"
			fill.Parent = firstPart
			fill.WorldPosition = box.Position + Vector3.new(0, -boxSize.Y * 0.45, 0) - box.LookVector * boxSize.Z * 0.9
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 245, 230)
			light.Brightness = PET_FILL_LIGHT
			light.Range = math.max(boxSize.X, boxSize.Y, boxSize.Z) * 1.6
			light.Shadows = false
			light.Parent = fill
			return clone
		end
	end

	local model = Instance.new("Model")
	model.Name = petId
	local color = if golden then Color3.fromRGB(255, 200, 50) elseif pet then pet.color else Color3.new(1, 1, 1)
	local shape = if pet then pet.shape else "blob"
	local body = ball(model, "Body", PET_SIZE, Vector3.zero, color)
	model.PrimaryPart = body
	-- Augen
	for _, side in { -1, 1 } do
		ball(model, "Eye", PET_SIZE * 0.3, Vector3.new(side * PET_SIZE * 0.22, PET_SIZE * 0.12, -PET_SIZE * 0.4), Color3.new(1, 1, 1))
		ball(model, "Pupil", PET_SIZE * 0.14, Vector3.new(side * PET_SIZE * 0.22, PET_SIZE * 0.12, -PET_SIZE * 0.52), Color3.new(0.1, 0.1, 0.1))
	end
	if shape == "bat" or shape == "dragon" then
		for _, side in { -1, 1 } do
			local wing = Instance.new("WedgePart")
			wing.Name = "Wing"
			wing.Size = Vector3.new(0.2, PET_SIZE * 0.6, PET_SIZE * 0.9)
			wing.Color = color:Lerp(Color3.new(0, 0, 0), 0.3)
			wing.Anchored = true
			wing.CanCollide = false
			wing.CanQuery = false
			wing.CFrame = CFrame.new(side * PET_SIZE * 0.65, PET_SIZE * 0.1, 0) * CFrame.Angles(0, 0, side * math.rad(60))
			wing.Parent = model
		end
	elseif shape == "cat" then
		for _, side in { -1, 1 } do
			ball(model, "Ear", PET_SIZE * 0.35, Vector3.new(side * PET_SIZE * 0.3, PET_SIZE * 0.45, 0), color)
		end
	elseif shape == "ghost" then
		body.Transparency = 0.25
		body.Material = Enum.Material.Neon
	elseif shape == "skull" then
		ball(model, "Crown", PET_SIZE * 0.4, Vector3.new(0, PET_SIZE * 0.55, 0), Color3.fromRGB(255, 210, 60), Enum.Material.Neon)
	end
	if shape == "dragon" then
		ball(model, "Horn", PET_SIZE * 0.25, Vector3.new(0, PET_SIZE * 0.5, -PET_SIZE * 0.1), Color3.fromRGB(255, 240, 200))
	end
	-- Goldene Pets glitzern
	if golden then
		body.Material = Enum.Material.Foil
		local sparkles = Instance.new("Sparkles")
		sparkles.SparkleColor = Color3.fromRGB(255, 230, 120)
		sparkles.Parent = body
	end
	-- Seltene Pets leuchten
	if pet and (Pets.RarityOrder[pet.rarity] or 1) >= 3 then
		local light = Instance.new("PointLight")
		light.Color = Pets.Rarities[pet.rarity].color
		light.Range = 6
		light.Brightness = 1
		light.Parent = body
	end
	return model
end

---------------------------------------------------------------------
-- Darstellung (alle Spieler)
---------------------------------------------------------------------
local function clearVisuals(owner: Player)
	local entry = visuals[owner]
	if entry then
		for _, visual in entry.pets do
			visual.model:Destroy()
		end
		visuals[owner] = nil
	end
end

local function syncVisuals(owner: Player)
	local inSim = owner:GetAttribute("InSim") == true
	local key = if inSim then tostring(owner:GetAttribute("EquippedPets") or "") else ""
	local entry = visuals[owner]
	if entry and entry.key == key then
		return
	end
	clearVisuals(owner)
	if key == "" then
		return
	end
	local pets = {}
	local ids = string.split(key, ",")
	for index, rawId in ids do
		if rawId ~= "" then
			local golden = string.sub(rawId, -1) == "*"
			local petId = if golden then string.sub(rawId, 1, -2) else rawId
			local model = buildPetModel(petId, golden)
			model.Parent = petFolder
			-- Abstand Drehpunkt -> Unterkante (damit Hüpfer genau auf dem Boden landen)
			local box, boxSize = model:GetBoundingBox()
			local lift = model:GetPivot().Position.Y - (box.Position.Y - boxSize.Y / 2)
			local pet = Pets.List[petId]
			table.insert(pets, {
				model = model,
				offset = (index - 1) / #ids * math.pi * 2,
				position = Vector3.zero,
				hop = pet ~= nil and pet.movement == "hop",
				lift = lift,
			})
		end
	end
	visuals[owner] = { key = key, pets = pets }
end

local function updateVisuals(dt: number, time: number)
	for owner, entry in visuals do
		local character = owner.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			continue
		end
		local targetName = owner:GetAttribute("PetTarget")
		local target: BasePart? = nil
		if type(targetName) == "string" then
			local world = Workspace:FindFirstChild("SimWorld")
			local found = world and world:FindFirstChild(targetName, true)
			if found and found:IsA("BasePart") and found:GetAttribute("Broken") ~= true then
				target = found
			end
		end
		-- Bodenhöhe unter dem Spieler bzw. unter der Quelle (für hüpfende Pets)
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local playerGround = root.Position.Y - root.Size.Y / 2 - (if humanoid then humanoid.HipHeight else 2)
		for index, visual in entry.pets do
			local goal: Vector3
			local bob: number
			if target then
				-- um die Quelle kreisen und "zuschlagen"
				local angle = visual.offset + time * 1.5
				local radius = target.Size.X / 2 + 1.6
				goal = target.Position + Vector3.new(math.cos(angle) * radius, -target.Size.Y / 2 + 1.2, math.sin(angle) * radius)
				bob = math.abs(math.sin(time * 8 + index)) * 1.2
			else
				-- hinter dem Spieler im Halbkreis
				local back = -root.CFrame.LookVector
				local side = root.CFrame.RightVector
				local spread = (index - (#entry.pets + 1) / 2) * 2.6
				goal = root.Position + back * 4.5 + side * spread - Vector3.new(0, 1.6, 0)
				bob = math.sin(time * 3 + index) * 0.35 + 0.4
			end
			if visual.hop then
				-- Erdtiere: auf dem Boden, beim Laufen und Abbauen in kleinen Hopsern
				local ground = if target then target.Position.Y - target.Size.Y / 2 else playerGround
				goal = Vector3.new(goal.X, ground + visual.lift, goal.Z)
				local offset = goal - visual.position
				local moving = target ~= nil or Vector3.new(offset.X, 0, offset.Z).Magnitude > 0.6
				bob = if moving
					then math.abs(math.sin(time * (if target then 10 else 9) + index * 0.7)) * 1.3
					else math.abs(math.sin(time * 2.5 + index)) * 0.2
			end
			if visual.position == Vector3.zero then
				visual.position = goal
			end
			visual.position = visual.position:Lerp(goal, math.clamp(dt * FOLLOW_SPEED, 0, 1))
			local lookAt = if target then target.Position else root.Position
			local position = visual.position + Vector3.new(0, bob, 0)
			local flat = Vector3.new(lookAt.X, position.Y, lookAt.Z)
			local cframe = if (flat - position).Magnitude > 0.1 then CFrame.lookAt(position, flat) else CFrame.new(position)
			visual.model:PivotTo(cframe)
		end
	end
end

local function watchPlayer(owner: Player)
	for _, attribute in { "InSim", "EquippedPets" } do
		owner:GetAttributeChangedSignal(attribute):Connect(function()
			syncVisuals(owner)
		end)
	end
	syncVisuals(owner)
end

---------------------------------------------------------------------
-- Pet-Fenster
---------------------------------------------------------------------
local function maxEquipped(): number
	-- Gamepass "Pet-Rudel": +2 (Configs/Monetization.PetSlotsBonus)
	local bonus = if Players.LocalPlayer:GetAttribute("Pass_petSlots") == true then 2 else 0
	return Pets.MaxEquipped + Upgrades.PetSlots(DataController:Get("upgrades")) + bonus
end

local currentTab = "pets"
local tabButtons: { [string]: TextButton } = {}
local fuseButton: TextButton
local searchBox: TextBox
local detail: Frame
local detailContent: Frame
local selectedKey: string? = nil
local titleLabel: TextLabel

local function fuseLabel(text: string)
	local label = fuseButton:FindFirstChild("Label")
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

local function hasCustomModel(petId: string): boolean
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Pets")
	return folder ~= nil and folder:FindFirstChild(petId) ~= nil
end

-- 3D-Pet im ViewportFrame (eigenes Modell) bzw. Emoji als Ersatz. dark = Silhouette
local function petPicture(parent: Instance, petId: string, golden: boolean, dark: boolean, props: { [string]: any }): Model?
	local pet = Pets.List[petId]
	if not hasCustomModel(petId) then
		local merged = table.clone(props)
		merged.Text = if dark then "❓" elseif pet then pet.icon else "?"
		merged.Parent = parent
		C.label(merged, { maxTextSize = 70 })
		return nil
	end
	local merged: { [string]: any } = {
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(200, 200, 210),
		LightColor = Color3.fromRGB(255, 250, 240),
		LightDirection = Vector3.new(-0.6, -1, -0.8),
		ImageColor3 = if dark then Color3.fromRGB(20, 16, 28) else Color3.new(1, 1, 1),
	}
	for key, value in props do
		merged[key] = value
	end
	merged.Parent = parent
	local viewport: ViewportFrame = C.new("ViewportFrame", merged)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	local model = buildPetModel(petId, golden and not dark)
	model.PrimaryPart = nil
	local box, size = model:GetBoundingBox()
	model.WorldPivot = CFrame.new(box.Position)
	-- Vorderseite (-Z) zur Kamera, leicht schräg (wie bei Pet Simulator)
	model:PivotTo(CFrame.Angles(0, math.rad(20), 0))
	local radius = math.max(size.X, size.Y, size.Z) * 0.5
	local distance = radius / math.tan(math.rad(camera.FieldOfView / 2)) * 1.15
	camera.CFrame = CFrame.lookAt(Vector3.new(0, radius * 0.35, -distance), Vector3.zero)
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	model.Parent = world
	return model
end

-- Animationen im offenen Fenster: Glanz über die Karten, drehende Strahlen hinter seltenen
-- Pets, das Pet unter der Maus und das im Detail-Feld drehen sich
local shineGradients: { UIGradient } = {}
local rayHolders: { GuiObject } = {}
local hoveredModel: Model? = nil
local detailModel: Model? = nil
local spinAngle = 0

-- dicke, knallige Schrift wie bei Pet Simulator (weiß mit dunkler Kontur)
local NAVY = Color3.fromRGB(28, 32, 58)
local function bold(props: { [string]: any }, maxSize: number, strokeThickness: number?): TextLabel
	local label = C.label(props, { maxTextSize = maxSize })
	C.new("UIStroke", {
		Color = NAVY,
		Thickness = strokeThickness or 2.5,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		LineJoinMode = Enum.LineJoinMode.Round,
		Parent = label,
	})
	return label
end

local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 90)),
	ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 210, 80)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(110, 230, 120)),
	ColorSequenceKeypoint.new(0.75, Color3.fromRGB(90, 170, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(220, 110, 255)),
})

-- Kachel im Stil von Pet Simulator: weiße Karte, farbiger Schein hinter dem Pet, großes Bild,
-- Sterne oben links, Anzahl oben rechts, dicke Stärke-Zahl unten
type Tile = { petId: string, golden: boolean, count: number, power: number?, equipped: boolean?, dark: boolean?, bottom: string?, onClick: (() -> ())? }

local function tile(info: Tile, order: number)
	local pet = Pets.List[info.petId]
	local rarity = pet and Pets.Rarities[pet.rarity]
	-- Gewöhnliche Pets in hellem Blau statt Grau, damit auch sie leuchten
	local glowColor = if info.dark
		then Color3.fromRGB(150, 150, 170)
		elseif pet and pet.rarity == "Common" then Color3.fromRGB(120, 190, 255)
		elseif rarity then rarity.color
		else Theme.Colors.Neutral
	local button: TextButton = C.new("TextButton", {
		Name = info.petId,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = order,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = list,
	}, {
		C.corner(0.16),
		C.new("UIStroke", {
			Color = if info.equipped then Color3.fromRGB(70, 210, 90) else glowColor:Lerp(NAVY, 0.35),
			Thickness = if info.equipped then 4 else 3,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		-- Karte in der Seltenheits-Farbe: oben hell, unten kräftig
		C.new("UIGradient", {
			Color = if info.golden and not info.dark
				then ColorSequence.new(Color3.fromRGB(255, 250, 200), Color3.fromRGB(255, 190, 40))
				elseif pet and pet.rarity == "Mythic" and not info.dark then ColorSequence.new({
					ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 220, 240)),
					ColorSequenceKeypoint.new(0.5, Color3.fromRGB(220, 200, 255)),
					ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 230, 255)),
				})
				else ColorSequence.new(glowColor:Lerp(Color3.new(1, 1, 1), 0.82), glowColor:Lerp(Color3.new(1, 1, 1), 0.35)),
			Rotation = 90,
		}),
	})
	-- drehender Strahlenkranz hinter legendären und mythischen Pets
	local rank = if pet then Pets.RarityOrder[pet.rarity] or 1 else 1
	if rank >= 4 and not info.dark then
		local raysImage = UIIcons.ImageForKey("uiRays")
		local rays: GuiObject
		if raysImage then
			rays = C.new("ImageLabel", {
				Name = "Rays",
				BackgroundTransparency = 1,
				Image = raysImage,
				ImageColor3 = glowColor,
				ImageTransparency = 0.25,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.42),
				Size = UDim2.fromScale(1.5, 1.5),
				ZIndex = 1,
				Parent = button,
			})
		else
			rays = C.new("Frame", {
				Name = "Rays",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.42),
				Size = UDim2.fromScale(1, 1),
				ZIndex = 1,
				Parent = button,
			})
			for i = 1, 6 do
				C.new("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromScale(0.12, 1.6),
					BackgroundColor3 = if pet and pet.rarity == "Mythic" then Color3.fromHSV(i / 6, 0.5, 1) else glowColor:Lerp(Color3.new(1, 1, 1), 0.3),
					BorderSizePixel = 0,
					Rotation = i * 30,
					ZIndex = 1,
					Parent = rays,
				}, {
					C.new("UIGradient", {
						Transparency = NumberSequence.new({
							NumberSequenceKeypoint.new(0, 1),
							NumberSequenceKeypoint.new(0.5, 0.3),
							NumberSequenceKeypoint.new(1, 1),
						}),
						Rotation = 90,
					}),
				})
			end
		end
		table.insert(rayHolders, rays)
	end
	-- Glanzstreifen, der regelmäßig über die Karte huscht
	local shine = C.new("Frame", {
		Name = "Shine",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 7,
		Parent = button,
	}, { C.corner(0.16) })
	local shineGradient = C.new("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.42, 1),
			NumberSequenceKeypoint.new(0.5, 0.55),
			NumberSequenceKeypoint.new(0.58, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Rotation = 25,
		Offset = Vector2.new(-1, 0),
		Parent = shine,
	})
	table.insert(shineGradients, shineGradient)
	local scale = Instance.new("UIScale")
	scale.Scale = 0.7
	scale.Parent = button
	-- Schein hinter dem Pet (Seltenheits-Farbe, mythisch = Regenbogen)
	local glowImage = UIIcons.ImageForKey("uiGlow")
	if glowImage then
		C.new("ImageLabel", {
			Name = "GlowImage",
			BackgroundTransparency = 1,
			Image = glowImage,
			ImageColor3 = glowColor,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.44),
			Size = UDim2.fromScale(1.1, 1.1),
			ZIndex = 1,
			Parent = button,
		})
	end
	local glow = C.new("Frame", {
		Name = "Glow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.44),
		Size = UDim2.fromScale(0.86, 0.86),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		ZIndex = 1,
		Parent = button,
	}, {
		C.corner(0.5),
		C.new("UIGradient", {
			Color = if pet and pet.rarity == "Mythic" and not info.dark then RAINBOW else ColorSequence.new(glowColor),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.25),
				NumberSequenceKeypoint.new(0.7, 0.6),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Rotation = 90,
		}),
	})
	if info.golden and not info.dark then
		C.new("UIGradient", {
			Color = ColorSequence.new(Color3.fromRGB(255, 250, 200), Color3.fromRGB(255, 200, 60)),
			Rotation = 45,
			Parent = button,
		})
	end
	local model = petPicture(button, info.petId, info.golden, info.dark == true, {
		Size = UDim2.fromScale(1.02, 0.84),
		Position = UDim2.fromScale(-0.01, -0.02),
		ZIndex = 3,
	})
	if pet then
		bold({
			Text = string.rep("★", Pets.RarityOrder[pet.rarity] or 1),
			TextColor3 = Color3.fromRGB(255, 214, 60),
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.fromScale(0.62, 0.17),
			Position = UDim2.fromScale(0.06, 0.04),
			ZIndex = 4,
			Parent = button,
		}, 22, 2)
	end
	if info.count > 1 then
		bold({
			Text = ("x%d"):format(info.count),
			TextColor3 = Color3.new(1, 1, 1),
			TextXAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.fromScale(0.42, 0.15),
			Position = UDim2.fromScale(0.53, 0.05),
			ZIndex = 4,
			Parent = button,
		}, 20, 2)
	end
	bold({
		Text = info.bottom or (if info.power then NumberFormat.Compact(info.power) else ""),
		TextColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromScale(0.96, 0.26),
		Position = UDim2.fromScale(0.02, 0.72),
		ZIndex = 4,
		Parent = button,
	}, 40, 3)
	if info.equipped then
		C.new("Frame", {
			Name = "Equipped",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.9, 0.9),
			Size = UDim2.fromScale(0.26, 0.26),
			BackgroundColor3 = Color3.fromRGB(70, 210, 90),
			ZIndex = 5,
			Parent = button,
		}, {
			C.corner(0.5),
			C.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2.5 }),
		})
		bold({
			Text = "✔",
			TextColor3 = Color3.new(1, 1, 1),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.9, 0.9),
			Size = UDim2.fromScale(0.2, 0.2),
			ZIndex = 6,
			Parent = button,
		}, 24, 1.5)
	end
	-- Aufploppen beim Öffnen, Wackeln beim Drüberfahren, Drücken beim Antippen
	task.delay(math.min(order * 0.012, 0.35), function()
		TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end)
	button.MouseEnter:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1.07 }):Play()
		hoveredModel = model
	end)
	button.MouseLeave:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1 }):Play()
		if hoveredModel == model then
			if model then
				model:PivotTo(CFrame.Angles(0, math.rad(20), 0))
			end
			hoveredModel = nil
		end
	end)
	button.Activated:Connect(function()
		scale.Scale = 0.9
		TweenService:Create(scale, TweenInfo.new(0.2, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		local onClick = info.onClick
		if onClick then
			onClick()
		end
	end)
end

local function matchesSearch(pet: any): boolean
	local query = string.lower(searchBox and searchBox.Text or "")
	return query == "" or string.find(string.lower(pet.name), query, 1, true) ~= nil
end

-- Detail-Feld für eine Gruppe gleicher Pets
local function showDetail(group: any)
	C.clear(detailContent)
	local pet = Pets.List[group.petId]
	if not pet then
		detail.Visible = false
		return
	end
	local rarity = Pets.Rarities[pet.rarity]
	detail.Visible = true
	C.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.2),
		Size = UDim2.fromScale(0.9, 0.36),
		BackgroundColor3 = rarity.color,
		BorderSizePixel = 0,
		Parent = detailContent,
	}, {
		C.corner(0.5),
		C.new("UIGradient", {
			Color = if pet.rarity == "Mythic" then RAINBOW else ColorSequence.new(rarity.color),
			Transparency = NumberSequence.new(0.35, 1),
			Rotation = 90,
		}),
	})
	detailModel = petPicture(detailContent, group.petId, group.golden, false, { Size = UDim2.fromScale(1, 0.4), ZIndex = 2 })
	bold({
		Text = (if group.golden then "✨ " else "") .. pet.name,
		TextColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromScale(1, 0.1),
		Position = UDim2.fromScale(0, 0.4),
		Parent = detailContent,
	}, 30, 3)
	bold({
		Text = ("%s%s"):format(if group.golden then "Golden · " else "", rarity.name),
		TextColor3 = rarity.color,
		Size = UDim2.fromScale(1, 0.06),
		Position = UDim2.fromScale(0, 0.5),
		Parent = detailContent,
	}, 22, 2)
	bold({
		Text = ("⚔️ %s   ·   %d×"):format(NumberFormat.Compact(group.power), #group.uids),
		TextColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromScale(1, 0.07),
		Position = UDim2.fromScale(0, 0.57),
		Parent = detailContent,
	}, 24, 2)
	local uid = group.uids[1]
	C.button({
		Text = if group.equipped then "Ablegen" else "Ausrüsten",
		Color = if group.equipped then Theme.Colors.Neutral else Color3.fromRGB(70, 200, 90),
		Size = UDim2.fromScale(1, 0.12),
		Position = UDim2.fromScale(0, 0.66),
		Parent = detailContent,
		OnClick = function()
			Request.Toast("SetPetEquipped", uid, not group.equipped)
		end,
	})
	C.button({
		Text = "Freilassen",
		Color = Theme.Colors.Danger,
		Size = UDim2.fromScale(0.48, 0.1),
		Position = UDim2.fromScale(0, 0.8),
		Parent = detailContent,
		OnClick = function()
			UIController:Confirm(("%s freilassen? Das kann man nicht rückgängig machen."):format(pet.name), function()
				Request.Toast("ReleasePet", uid)
			end, "Freilassen")
		end,
	})
	C.button({
		Text = "Schließen",
		Color = Color3.fromRGB(90, 150, 230),
		Size = UDim2.fromScale(0.48, 0.1),
		Position = UDim2.fromScale(0.52, 0.8),
		Parent = detailContent,
		OnClick = function()
			selectedKey = nil
			detail.Visible = false
		end,
	})
end

-- Reiter "Meine Pets": gleiche Pets (gleiche Art, golden, ausgerüstet) werden gestapelt
local function showPets(data: any)
	local groups: { [string]: any } = {}
	local ordered = {}
	local totalPets = 0
	for uid, owned in data.list or {} do
		local pet = Pets.List[owned.id]
		if pet then
			totalPets += 1
			local golden = owned.golden == true
			local equipped = table.find(data.equipped or {}, uid) ~= nil
			local key = ("%s|%s|%s"):format(owned.id, tostring(golden), tostring(equipped))
			local group = groups[key]
			if not group then
				group = { key = key, petId = owned.id, golden = golden, equipped = equipped, power = Pets.PowerOf(owned), uids = {} }
				groups[key] = group
				table.insert(ordered, group)
			end
			table.insert(group.uids, uid)
		end
	end
	table.sort(ordered, function(a, b)
		if a.equipped ~= b.equipped then
			return a.equipped
		end
		if a.power ~= b.power then
			return a.power > b.power
		end
		return a.key < b.key
	end)
	headerLabel.Text = ("⚔️ %s     🐾 %d/%d     🎒 %d/%d"):format(
		NumberFormat.Compact(Pets.EquippedPower(data)),
		#(data.equipped or {}),
		maxEquipped(),
		totalPets,
		Pets.MaxInventory
	)
	local fusions = 0
	for _, times in Pets.FusionOptions(data) do
		fusions += times
	end
	fuseLabel(if fusions > 0 then ("✨ Fusion (%d)"):format(fusions) else "✨ Fusion")
	local order = 0
	local selected = nil
	for _, group in ordered do
		local pet = Pets.List[group.petId]
		if matchesSearch(pet) then
			order += 1
			if group.key == selectedKey then
				selected = group
			end
			tile({
				petId = group.petId,
				golden = group.golden,
				count = #group.uids,
				power = group.power,
				equipped = group.equipped,
				onClick = function()
					selectedKey = group.key
					showDetail(group)
				end,
			}, order)
		end
	end
	if selected then
		showDetail(selected)
	else
		detail.Visible = false
	end
end

-- Reiter "Index": alle Pets je Ei, unbekannte als dunkle Silhouette mit "??"
local function showIndex()
	detail.Visible = false
	local index = DataController:Get("petIndex") or {}
	local found, total = 0, 0
	local order = 0
	for _, eggId in Pets.EggOrder do
		local egg = Pets.Eggs[eggId]
		for _, entry in egg.pets do
			local pet = Pets.List[entry.id]
			local known = index[pet.id] == true
			local golden = index[Pets.IndexKey(pet.id, true)] == true
			total += 1
			if known then
				found += 1
			end
			if not known or matchesSearch(pet) then
				order += 1
				local chance = Pets.Chance(eggId, pet.id)
				tile({
					petId = pet.id,
					golden = golden,
					count = 1,
					dark = not known,
					bottom = if known then (if chance >= 1 then ("%d %%"):format(math.floor(chance + 0.5)) else ("%.2f %%"):format(chance)) else "??",
				}, order)
			end
		end
	end
	headerLabel.Text = ("📖 %d / %d entdeckt"):format(found, total)
	fuseLabel("✨ Fusion")
end

local function refresh()
	if not window or not window:IsOpen() then
		return
	end
	for id, button in tabButtons do
		button.BackgroundColor3 = if id == currentTab then Theme.Colors.Primary else Theme.Colors.Neutral
	end
	C.clear(list)
	table.clear(shineGradients)
	table.clear(rayHolders)
	hoveredModel = nil
	local data = DataController:Get("pets")
	if type(data) ~= "table" then
		return
	end
	if currentTab == "index" then
		showIndex()
	else
		showPets(data)
	end
end

function PetController:Open()
	window:Open()
	refresh()
end

local function build()
	window = Window.new("Pets", "", { color = Color3.fromRGB(80, 160, 255), maxSize = Vector2.new(980, 640) })
	-- Fenster im Pet-Simulator-Look: helle Fläche, Titel-Plakette oben links, Reiter links
	local panel = window.panel
	panel.BackgroundColor3 = Color3.fromRGB(236, 242, 255)
	for _, name in { "Header", "Inset" } do
		local part = panel:FindFirstChild(name)
		if part and part:IsA("GuiObject") then
			part.Visible = false
		end
	end
	local stroke = panel:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = Color3.new(1, 1, 1)
		stroke.Thickness = 5
	end
	C.new("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(210, 226, 255)),
		Rotation = 90,
		Parent = panel,
	})
	-- Hintergrund-Muster (Textur "uiPattern" in Assets/UIIcons, falls vorhanden)
	local pattern = UIIcons.ImageForKey("uiPattern")
	if pattern then
		C.new("ImageLabel", {
			Name = "Pattern",
			BackgroundTransparency = 1,
			Image = pattern,
			ImageTransparency = PATTERN_TRANSPARENCY,
			ScaleType = Enum.ScaleType.Tile,
			TileSize = UDim2.fromOffset(180, 180),
			Size = UDim2.fromScale(1, 1),
			ZIndex = 0,
			Parent = panel,
		}, { C.corner(0.05) })
	end
	-- Schließen-Knopf: gut sichtbares X
	local close = panel:FindFirstChild("Close")
	local closeLabel = close and close:FindFirstChild("Label")
	if closeLabel and closeLabel:IsA("TextLabel") then
		closeLabel.Text = "X"
	end
	local badge = C.new("Frame", {
		Name = "TitleIcon",
		Position = UDim2.fromScale(0.012, -0.05),
		Size = UDim2.fromScale(0.1, 0.15),
		BackgroundColor3 = Color3.fromRGB(90, 170, 255),
		ZIndex = 10,
		Parent = panel,
	}, {
		C.corner(0.25),
		C.aspect(1),
		C.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 4 }),
		C.new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(140, 210, 255), Color3.fromRGB(70, 130, 240)), Rotation = 90 }),
	})
	C.label({ Text = "🐾", Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.1), ZIndex = 11, Parent = badge }, { maxTextSize = 60 })
	titleLabel = bold({
		Text = "Pets!",
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromScale(0.12, -0.03),
		Size = UDim2.fromScale(0.4, 0.12),
		Rotation = -2,
		ZIndex = 10,
		Parent = panel,
	}, 56, 5)

	-- Inhalt neu aufteilen: Reiter-Spalte links, oben Leiste, darunter das Raster
	local content = window.content
	content.Position = UDim2.fromScale(0.02, 0.1)
	content.Size = UDim2.fromScale(0.96, 0.87)
	local side = C.new("Frame", {
		Name = "SideTabs",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromScale(0.085, 1),
		Parent = content,
	}, {
		C.corner(0.2),
		C.new("UIStroke", { Color = Color3.fromRGB(196, 206, 228), Thickness = 2.5 }),
		C.new("UIListLayout", { Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }),
		C.new("UIPadding", { PaddingTop = UDim.new(0, 8) }),
	})
	for order, tab in { { "pets", "🐾" }, { "index", "📖" } } do
		tabButtons[tab[1]] = C.button({
			Emoji = tab[2],
			Color = Theme.Colors.Neutral,
			Size = UDim2.new(0.8, 0, 0.8, 0),
			AspectRatio = 1,
			LayoutOrder = order,
			Parent = side,
			OnClick = function()
				currentTab = tab[1]
				selectedKey = nil
				titleLabel.Text = if tab[1] == "index" then "Index!" else "Pets!"
				refresh()
			end,
		})
	end
	headerLabel = bold({
		Text = "",
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromScale(0.1, 0.005),
		Size = UDim2.fromScale(0.42, 0.075),
		Parent = content,
	}, 22, 2.5)
	searchBox = C.new("TextBox", {
		Name = "Search",
		Text = "",
		PlaceholderText = "🔍 Suchen",
		ClearTextOnFocus = false,
		Font = Theme.Font,
		TextScaled = true,
		TextColor3 = NAVY,
		PlaceholderColor3 = Color3.fromRGB(150, 160, 190),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Position = UDim2.fromScale(0.53, 0.005),
		Size = UDim2.fromScale(0.2, 0.075),
		Parent = content,
	}, {
		C.corner(0.5),
		C.new("UIStroke", { Color = Color3.fromRGB(196, 206, 228), Thickness = 2.5 }),
		C.new("UIPadding", { PaddingLeft = UDim.new(0.08, 0), PaddingRight = UDim.new(0.08, 0) }),
		C.new("UITextSizeConstraint", { MaxTextSize = 20 }),
	})
	searchBox:GetPropertyChangedSignal("Text"):Connect(refresh)
	fuseButton = C.button({
		Text = "✨ Fusion",
		Color = Color3.fromRGB(255, 190, 40),
		Position = UDim2.fromScale(0.745, 0),
		Size = UDim2.fromScale(0.12, 0.085),
		Parent = content,
		OnClick = function()
			UIController:Confirm(
				("Je %d gleiche Pets zu einem goldenen verschmelzen (%sx Stärke)?"):format(Pets.FuseCount, tostring(Pets.GoldenMultiplier)),
				function()
					Request.Toast("FusePets")
				end,
				"Verschmelzen"
			)
		end,
	})
	C.button({
		Text = "⭐ Beste",
		Color = Color3.fromRGB(70, 200, 90),
		Position = UDim2.fromScale(0.875, 0),
		Size = UDim2.fromScale(0.125, 0.085),
		Parent = content,
		OnClick = function()
			Request.Toast("EquipBestPets")
		end,
	})
	local holder = C.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.1, 0.1),
		Size = UDim2.fromScale(0.9, 0.9),
		Parent = content,
	})
	list = C.autoGrid(holder, 118, 1)
	-- Detail-Feld rechts (erscheint beim Antippen einer Kachel)
	detail = C.new("Frame", {
		Name = "Detail",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0.1),
		Size = UDim2.fromScale(0.3, 0.9),
		BackgroundColor3 = Color3.fromRGB(250, 251, 255),
		Visible = false,
		ZIndex = 5,
		Parent = content,
	}, {
		C.corner(0.08),
		C.new("UIStroke", { Color = Color3.fromRGB(196, 206, 228), Thickness = 3 }),
	})
	detailContent = C.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.06, 0.03),
		Size = UDim2.fromScale(0.88, 0.94),
		ZIndex = 5,
		Parent = detail,
	})
end

-- Für andere Controller (Ei-Anzeige, Schlüpf-Animation): Pet-Modell bauen
function PetController.BuildPetModel(petId: string, golden: boolean?): Model
	return buildPetModel(petId, golden)
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function PetController:Init()
	petFolder = Instance.new("Folder")
	petFolder.Name = "ClientPets"
	petFolder.Parent = Workspace
	build()
end

function PetController:Start()
	for _, owner in Players:GetPlayers() do
		watchPlayer(owner)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(clearVisuals)

	RunService.RenderStepped:Connect(function(dt: number)
		updateVisuals(dt, os.clock())
		-- Fenster-Animationen nur, solange das Inventar offen ist
		if window and window:IsOpen() then
			spinAngle += dt * 1.8
			for _, rays in rayHolders do
				rays.Rotation = (rays.Rotation + dt * 30) % 360
			end
			local hovered = hoveredModel
			if hovered and hovered.Parent then
				hovered:PivotTo(CFrame.Angles(0, math.rad(20) + spinAngle, 0))
			end
			local shown = detailModel
			if shown and shown.Parent and detail.Visible then
				shown:PivotTo(CFrame.Angles(0, math.rad(20) + math.sin(spinAngle * 0.7) * 0.6, 0))
			end
		end
	end)
	-- alle paar Sekunden huscht ein Glanzstreifen schräg über alle Karten
	task.spawn(function()
		while true do
			task.wait(2.6)
			if window and window:IsOpen() then
				for index, gradient in shineGradients do
					if gradient.Parent then
						gradient.Offset = Vector2.new(-1, 0)
						TweenService:Create(gradient, TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.Out, 0, false, (index % 8) * 0.04), {
							Offset = Vector2.new(1, 0),
						}):Play()
					end
				end
			end
		end
	end)

	DataController.Changed:Connect(function(key: string)
		if key == "pets" or key == "upgrades" or key == "petIndex" then
			refresh()
		end
	end)

end

return PetController
