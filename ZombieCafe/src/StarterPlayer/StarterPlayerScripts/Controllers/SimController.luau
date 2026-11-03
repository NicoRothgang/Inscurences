--!strict
--[[
	SimController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/SimController

	Client-Seite der Zutaten-Welt:
	  - 🌍-Knopf (oben links) reist hin, unten erscheinen dann 🏠 Café / 🐾 Pets / 🎒 Zutaten
	  - Kamera und Steuerung: im Café die feste Draufsicht, in der Welt die normale Avatar-Kamera
	  - Tore freigeschalteter Gebiete werden für den eigenen Avatar durchlässig
	  - Zutatenquellen: Anzeige mit Zutat und Lebensbalken, Antippen schickt die Pets dorthin
	  - 🎒 Zutaten-Fenster (auch im Café nutzbar), Sammel-Popups
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local Ingredients = require(Configs:WaitForChild("Ingredients") :: ModuleScript)
local EventPass = require(Configs:WaitForChild("EventPass") :: ModuleScript)
local NumberFormat = require(Shared:WaitForChild("Util"):WaitForChild("NumberFormat") :: ModuleScript)
local Net = require(Shared:WaitForChild("Net") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local Window = require(UIFolder:WaitForChild("Window") :: ModuleScript)
local Request = require(UIFolder:WaitForChild("Request") :: ModuleScript)
local DataController = require(script.Parent:WaitForChild("DataController") :: ModuleScript)
local CameraController = require(script.Parent:WaitForChild("CameraController") :: ModuleScript)
local InputController = require(script.Parent:WaitForChild("InputController") :: ModuleScript)
local UIController = require(script.Parent:WaitForChild("UIController") :: ModuleScript)
local SelectionController = require(script.Parent:WaitForChild("SelectionController") :: ModuleScript)
local EffectsController = require(script.Parent:WaitForChild("EffectsController") :: ModuleScript)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

local SimController = {}

local WORLD_COLOR = Color3.fromRGB(90, 170, 120)
local NODE_TAG = "IngredientNode"
local hintToken = 0
local TAP_RADIUS = 6 -- so weit daneben tippen zählt noch als Treffer
local targetMarker: Highlight? = nil

local simHud: ScreenGui
local teleportWindow: any
local teleportList: ScrollingFrame
local ingredientWindow: any
local ingredientList: ScrollingFrame
local travelling = false

---------------------------------------------------------------------
-- Zutaten-Fenster
---------------------------------------------------------------------
local function refreshIngredients()
	if not ingredientWindow or not ingredientWindow:IsOpen() then
		return
	end
	C.clear(ingredientList)
	local stock = DataController:Get("ingredients") or {}
	local sim = DataController:Get("sim") or {}
	local unlocked = sim.unlocked or {}
	local order = 0
	-- Event-Hof zuerst (nur während des Events oder solange noch Event-Zutaten da sind)
	local areas = {}
	local field = Ingredients.EventField
	local hasEventStock = false
	for _, id in field.ingredients do
		if (stock[id] or 0) > 0 then
			hasEventStock = true
		end
	end
	if EventPass.IsActive() or hasEventStock then
		table.insert(areas, field)
	end
	for _, area in Ingredients.Areas do
		table.insert(areas, area)
	end
	for _, area in areas do
		order += 1
		C.bold({
			Text = ("%s %s%s"):format(area.icon, area.name, if area == field then "  (Event)" elseif unlocked[area.id] then "" else ("  🔒 ab Lv %d"):format(area.level)),
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = order,
			Size = UDim2.new(1, -12, 0, 32),
			Parent = ingredientList,
		}, 26, 3)
		order += 1
		local row = C.new("Frame", {
			BackgroundTransparency = 1,
			LayoutOrder = order,
			Size = UDim2.new(1, -12, 0, 64),
			Parent = ingredientList,
		}, {
			C.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
		})
		for index, id in area.ingredients do
			local ingredient = Ingredients.List[id]
			local cell = C.panel({ LayoutOrder = index, Size = UDim2.new(0.31, 0, 1, 0), Parent = row }, 0.2)
			C.modelIcon("Breakables", id, ingredient.icon, { Size = UDim2.fromScale(0.3, 0.8), Position = UDim2.fromScale(0.03, 0.1), Parent = cell }, { maxTextSize = 30 })
			C.label({
				Text = ingredient.name,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = C.NAVY,
				Size = UDim2.fromScale(0.64, 0.36),
				Position = UDim2.fromScale(0.34, 0.1),
				Parent = cell,
			}, { maxTextSize = 18 })
			C.bold({
				Text = "x" .. NumberFormat.Compact(stock[id] or 0),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = if (stock[id] or 0) > 0 then Color3.new(1, 1, 1) else Color3.fromRGB(200, 200, 210),
				Size = UDim2.fromScale(0.64, 0.42),
				Position = UDim2.fromScale(0.34, 0.48),
				Parent = cell,
			}, 24, 2.5)
		end
	end
end

function SimController:OpenIngredients()
	ingredientWindow:Open()
	refreshIngredients()
end

local function buildIngredientWindow()
	ingredientWindow = Window.new("Ingredients", "🎒 Zutaten-Lager", { color = WORLD_COLOR })
	ingredientList = C.new("ScrollingFrame", {
		Name = "List",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Colors.Outline,
		Parent = ingredientWindow.content,
	}, {
		C.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }),
		C.new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4) }),
	})
end

---------------------------------------------------------------------
-- Teleport zu freigeschalteten Gebieten
---------------------------------------------------------------------
local function refreshTeleport()
	if not teleportWindow or not teleportWindow:IsOpen() then
		return
	end
	C.clear(teleportList)
	local sim = DataController:Get("sim") or {}
	local unlocked = sim.unlocked or {}
	local level = DataController:Get("level") or 1
	local entries = { { id = "hub", icon = "🏠", name = "Start-Platz", open = true, info = "Portal ins Café" } }
	-- Boss-Ruine: immer offen, zeigt ob gerade ein Boss da ist
	local bossInfo = if Workspace:GetAttribute("BossActive") == true
		then "👹 Boss ist da!"
		else ("nächster Boss in %d Min."):format(math.max(0, math.ceil(((tonumber(Workspace:GetAttribute("BossNextAt")) or 0) - os.time()) / 60)))
	table.insert(entries, { id = "boss", icon = "👹", name = "Boss-Ruine", open = true, info = bossInfo })
	if EventPass.IsActive() then
		table.insert(entries, { id = "festfarm", icon = "🎃", name = "Kürbis-Hof", open = true, info = "Event-Zutaten fürs Kürbis-Fest" })
	end
	for _, area in Ingredients.Areas do
		local open = unlocked[area.id] == true
		table.insert(entries, {
			id = area.id,
			icon = area.icon,
			name = area.name,
			open = open,
			info = if open then "Freigeschaltet" elseif level < area.level then ("🔒 ab Lv %d"):format(area.level) else ("🔒 Tor: 💰 %s"):format(NumberFormat.Compact(area.cost)),
		})
	end
	for order, entry in entries do
		C.card({
			icon = entry.icon,
			title = entry.name,
			lines = { entry.info },
			priceText = if entry.open then "🌀 Hin" else "Gesperrt",
			priceColor = if entry.open then Theme.Colors.Positive else Theme.Colors.TextMuted,
			highlight = entry.open and entry.id ~= "hub",
			layoutOrder = order,
			onClick = function()
				if not entry.open then
					UIController:ShowToast("Erst am Tor des Gebiets freischalten", "warning")
					return
				end
				teleportWindow:Close()
				Request.Toast("TeleportToArea", entry.id)
			end,
		}, teleportList)
	end
end

local function buildTeleportWindow()
	teleportWindow = Window.new("Teleport", "🗺️ Gebiete", { color = WORLD_COLOR })
	teleportList = C.autoGrid(teleportWindow.content, 130, 0.9)
end

-- Beim Abbauen fliegen kleine 3D-Brocken (Modell aus Assets/Breakables) zum eigenen Avatar,
-- wie die Münzen bei Pet-Simulatoren. Gibt true zurück, wenn es ein Modell gab.
local function flyChunks(from: Vector3, ingredientId: string, amount: number): boolean
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Breakables")
	local template = folder and folder:FindFirstChild(ingredientId)
	if not template or not (template:IsA("Model") or template:IsA("BasePart")) then
		return false
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return true
	end
	for index = 1, math.clamp(amount, 1, 5) do
		local piece: Model
		if template:IsA("Model") then
			piece = template:Clone()
		else
			piece = Instance.new("Model")
			template:Clone().Parent = piece
		end
		for _, descendant in piece:GetDescendants() do
			if descendant:IsA("BaseScript") or descendant:IsA("ModuleScript") then
				descendant:Destroy()
			elseif descendant:IsA("BasePart") then
				descendant.Anchored = true
				descendant.CanCollide = false
				descendant.CanQuery = false
				descendant.CanTouch = false
				descendant.CastShadow = false
			end
		end
		piece.PrimaryPart = nil
		local box, size = piece:GetBoundingBox()
		piece.WorldPivot = CFrame.new(box.Position)
		piece:ScaleTo(piece:GetScale() * 1.1 / math.max(size.X, size.Y, size.Z, 0.1))
		local spread = Vector3.new(math.random(-20, 20) / 10, 0, math.random(-20, 20) / 10)
		local start = from + spread
		local peak = start + Vector3.new(0, 4 + math.random() * 2, 0)
		piece:PivotTo(CFrame.new(start))
		piece.Parent = workspace
		local spin = math.random() * 6
		local delayTime = (index - 1) * 0.06
		local started = os.clock() + delayTime
		local connection: RBXScriptConnection
		connection = RunService.RenderStepped:Connect(function()
			local t = (os.clock() - started) / 0.75
			if t < 0 then
				return
			end
			local target = if root.Parent then root.Position else start
			if t >= 1 then
				connection:Disconnect()
				piece:Destroy()
				return
			end
			-- Bogen: erst hoch springen, dann zum Spieler fliegen und dabei schrumpfen
			local a = start:Lerp(peak, t)
			local b = peak:Lerp(target, t)
			local position = a:Lerp(b, t * t)
			piece:PivotTo(CFrame.new(position) * CFrame.Angles(spin * t, spin * t * 1.3, 0))
		end)
	end
	return true
end

---------------------------------------------------------------------
-- Zutatenquellen: Anzeige + Antippen
---------------------------------------------------------------------
local function setupNode(node: Instance)
	if not node:IsA("BasePart") or node:FindFirstChild("NodeGui") then
		return
	end
	local ingredient = Ingredients.List[node:GetAttribute("Ingredient") or ""]
	local gui: BillboardGui = C.new("BillboardGui", {
		Name = "NodeGui",
		-- der Boss bekommt eine große Lebensanzeige, die man von weitem sieht
		Size = if node:GetAttribute("Boss") then UDim2.new(18, 0, 5, 0) else UDim2.new(5, 0, 2, 0),
		StudsOffsetWorldSpace = Vector3.new(0, node.Size.Y / 2 + (if node:GetAttribute("Boss") then 4 else 1.6), 0),
		AlwaysOnTop = node:GetAttribute("Boss") == true,
		MaxDistance = if node:GetAttribute("Boss") then 250 else 90,
		Adornee = node,
		Parent = node,
	})
	C.label({
		Text = (if node:GetAttribute("Label") then tostring(node:GetAttribute("Label")) elseif ingredient then ("%s %s"):format(ingredient.icon, ingredient.name) else "?")
			.. (if (tonumber(node:GetAttribute("DropMultiplier")) or 1) > 1 then (" ×%d"):format(node:GetAttribute("DropMultiplier")) else ""),
		TextColor3 = Theme.Colors.TextOnColor,
		Size = UDim2.fromScale(1, 0.5),
		Parent = gui,
	}, { maxTextSize = 20, outline = true })
	local _, setBar = C.bar({ Size = UDim2.fromScale(0.8, 0.3), Position = UDim2.fromScale(0.1, 0.6), Parent = gui }, Theme.Colors.Zombie)
	local function update()
		local max = node:GetAttribute("MaxHealth") or 1
		local health = node:GetAttribute("Health") or max
		setBar(health / math.max(1, max))
		gui.Enabled = node:GetAttribute("Broken") ~= true
	end
	node:GetAttributeChangedSignal("Health"):Connect(update)
	node:GetAttributeChangedSignal("Broken"):Connect(update)
	update()
end

local function onWorldTap(position: Vector2)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local ray = camera:ViewportPointToRay(position.X, position.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if player.Character then { player.Character } else {}
	local result = Workspace:Raycast(ray.Origin, ray.Direction * 500, params)
	if not result then
		return
	end
	-- direkt getroffen oder knapp daneben (Boden neben dem Haufen): nächster Haufen in der Nähe
	local chosen: BasePart? = nil
	if result.Instance:HasTag(NODE_TAG) then
		chosen = result.Instance
	else
		local bestDistance = math.huge
		for _, node in CollectionService:GetTagged(NODE_TAG) do
			if node:IsA("BasePart") and node:GetAttribute("Broken") ~= true then
				local offset = node.Position - result.Position
				local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude - node.Size.X / 2
				if distance < TAP_RADIUS and distance < bestDistance then
					chosen, bestDistance = node, distance
				end
			end
		end
	end
	if not chosen or chosen:GetAttribute("Broken") == true then
		return
	end
	local ok, message = Request.Call("SetPetTarget", chosen.Name)
	if not ok and message then
		UIController:ShowToast(message, "warning")
	end
end

-- Markierung um den Haufen, den die eigenen Pets gerade abbauen
local function updateTargetMarker()
	local name = player:GetAttribute("PetTarget")
	local world = Workspace:FindFirstChild("SimWorld")
	local node = if type(name) == "string" and world then world:FindFirstChild(name, true) else nil
	if not targetMarker then
		local highlight = Instance.new("Highlight")
		highlight.Name = "PetTargetMarker"
		highlight.FillTransparency = 0.75
		highlight.FillColor = Color3.fromRGB(255, 230, 120)
		highlight.OutlineColor = Color3.fromRGB(255, 230, 120)
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Parent = playerGui
		targetMarker = highlight
	end
	local marker = targetMarker :: Highlight
	local adornee = if node and node:IsA("BasePart") and player:GetAttribute("InSim") == true then node else nil
	-- bei eigenem Modell das Modell umranden (die Trefferbox ist unsichtbar)
	marker.Adornee = if adornee then adornee:FindFirstChild("Look") or adornee else nil
	marker.Enabled = marker.Adornee ~= nil
end

---------------------------------------------------------------------
-- Tore (für den eigenen Avatar durchlässig machen)
---------------------------------------------------------------------
local function updateGates()
	local sim = DataController:Get("sim") or {}
	local unlocked = sim.unlocked or {}
	for _, gate in CollectionService:GetTagged("AreaGate") do
		if gate:IsA("BasePart") then
			local open = unlocked[gate:GetAttribute("Area")] == true
			gate.CanCollide = not open
			gate.Transparency = if open then 0.85 else 0.2
			local proximity = gate:FindFirstChildOfClass("ProximityPrompt")
			if proximity then
				proximity.Enabled = not open
			end
		end
	end
end

---------------------------------------------------------------------
-- Düstere Stimmung (nur lokal, nur in der Zutaten-Welt)
---------------------------------------------------------------------
local savedAtmosphere: { [string]: any }? = nil
local moodCorrection: ColorCorrectionEffect? = nil

local MOOD_ATMOSPHERE = {
	Density = 0.42,
	Offset = 0.1,
	Haze = 2.2,
	Glare = 0,
	Color = Color3.fromRGB(120, 110, 140),
	Decay = Color3.fromRGB(60, 55, 80),
}

local function setMood(active: boolean)
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if active then
		if atmosphere and not savedAtmosphere then
			local saved = {}
			local target: any = atmosphere
			for key, value in MOOD_ATMOSPHERE do
				saved[key] = target[key]
				target[key] = value
			end
			savedAtmosphere = saved
		end
		if not moodCorrection then
			local correction = Instance.new("ColorCorrectionEffect")
			correction.Name = "SimMood"
			correction.Brightness = -0.06
			correction.Contrast = 0.12
			correction.Saturation = -0.3
			correction.TintColor = Color3.fromRGB(215, 205, 235)
			correction.Parent = Lighting
			moodCorrection = correction
		end
	else
		local saved = savedAtmosphere
		if atmosphere and saved then
			local target: any = atmosphere
			for key, value in saved do
				target[key] = value
			end
		end
		savedAtmosphere = nil
		if moodCorrection then
			moodCorrection:Destroy()
			moodCorrection = nil
		end
	end
end

---------------------------------------------------------------------
-- Reisen
---------------------------------------------------------------------
local function applyMode()
	local inSim = player:GetAttribute("InSim") == true
	CameraController:SetCafeCameraActive(not inSim)
	InputController:SetWorldEnabled(not inSim)
	simHud.Enabled = inSim
	-- Hinweis nur kurz nach dem Betreten zeigen
	local hint = simHud:FindFirstChild("Hint")
	if hint and hint:IsA("TextLabel") then
		hint.Visible = inSim
		hint.TextTransparency = 0
		if inSim then
			hintToken += 1
			local token = hintToken
			task.delay(6, function()
				if token == hintToken and hint.Visible then
					TweenService:Create(hint, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
					task.delay(0.6, function()
						if token == hintToken then
							hint.Visible = false
						end
					end)
				end
			end)
		end
	end
	setMood(inSim)
	if inSim then
		SelectionController:Clear()
		UIController:SetBottomBarVisible(false)
		UIController:SetSideBarVisible(false)
		updateGates()
	else
		UIController:SetBottomBarVisible(true)
		UIController:SetSideBarVisible(true)
	end
end

function SimController:Travel(toSim: boolean)
	if travelling then
		return
	end
	travelling = true
	Request.Toast(if toSim then "TravelToSim" else "TravelToCafe")
	travelling = false
end

local function buildSimHud()
	simHud = C.new("ScreenGui", {
		Name = "SimHUD",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 3,
		Enabled = false,
		Parent = playerGui,
	})
	local bar = C.new("Frame", {
		Name = "Bar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -6),
		Size = UDim2.fromScale(0.6, 0.15),
		Parent = simHud,
	}, {
		C.sizeLimit(Vector2.new(520, 96)),
		C.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Bottom,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0.03, 0),
		}),
	})
	local buttons = {
		{ "Cafe", "🏠", "Café", Theme.Colors.Primary, function()
			SimController:Travel(false)
		end },
		{ "Pets", "🐾", "Pets", Theme.MenuColors.Zombies, function()
			local PetController = require(script.Parent:WaitForChild("PetController") :: ModuleScript) :: any
			PetController:Open()
		end },
		{ "Bag", "🎒", "Zutaten", WORLD_COLOR, function()
			SimController:OpenIngredients()
		end },
		{ "Map", "🗺️", "Gebiete", Theme.MenuColors.Raids, function()
			teleportWindow:Open()
			refreshTeleport()
		end },
	}
	for order, info in buttons do
		C.button({
			Name = info[1],
			Emoji = info[2],
			Text = info[3],
			Color = info[4],
			Size = UDim2.fromScale(0.23, 1),
			AspectRatio = 1,
			LayoutOrder = order,
			Parent = bar,
			OnClick = info[5],
		})
	end
	C.label({
		Name = "Hint",
		Text = "Lauf zu den Zutaten – deine Pets bauen sie ab. Antippen = Ziel wählen.",
		TextColor3 = Theme.Colors.TextOnColor,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.12, 8),
		Size = UDim2.fromScale(0.6, 0.05),
		Parent = simHud,
	}, { maxTextSize = 18, outline = true })
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function SimController:Init()
	buildIngredientWindow()
	buildTeleportWindow()
	buildSimHud()
end

function SimController:Start()
	UIController:AddSideButton("World", "🌍", WORLD_COLOR, 4, function()
		SimController:Travel(true)
	end)
	UIController:AddSideButton("Bag", "🎒", WORLD_COLOR:Lerp(Color3.new(0, 0, 0), 0.15), 5, function()
		SimController:OpenIngredients()
	end)

	player:GetAttributeChangedSignal("InSim"):Connect(applyMode)
	player.CharacterAdded:Connect(function()
		if player:GetAttribute("InSim") == true then
			task.defer(function()
				CameraController:SetCafeCameraActive(false)
			end)
		end
	end)

	for _, node in CollectionService:GetTagged(NODE_TAG) do
		setupNode(node)
	end
	CollectionService:GetInstanceAddedSignal(NODE_TAG):Connect(setupNode)
	CollectionService:GetInstanceAddedSignal("AreaGate"):Connect(function()
		updateGates()
	end)
	updateGates()

	player:GetAttributeChangedSignal("PetTarget"):Connect(updateTargetMarker)
	player:GetAttributeChangedSignal("InSim"):Connect(updateTargetMarker)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or player:GetAttribute("InSim") ~= true then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			onWorldTap(Vector2.new(input.Position.X, input.Position.Y))
		end
	end)

	DataController.Changed:Connect(function(key: string)
		if key == "ingredients" or key == "sim" then
			refreshIngredients()
		end
		if key == "sim" or key == "level" then
			refreshTeleport()
		end
		if key == "sim" then
			updateGates()
		end
	end)

	Net.Event("Effect").OnClientEvent:Connect(function(kind: string, data: any)
		if kind == "gather" and type(data) == "table" and typeof(data.position) == "Vector3" then
			local id = type(data.ingredient) == "string" and data.ingredient or ""
			local amount = tonumber(data.amount) or 0
			local hasModel = flyChunks(data.position, id, amount)
			-- mit eigenem Modell reicht "+3", sonst das Emoji dazu
			EffectsController:Popup(data.position, if hasModel then ("+%d"):format(amount) else ("+%d %s"):format(amount, tostring(data.icon or "")), Theme.Colors.Toxin)
		end
	end)
end

return SimController
