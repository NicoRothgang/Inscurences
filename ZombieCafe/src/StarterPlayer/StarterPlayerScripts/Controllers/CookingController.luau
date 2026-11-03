--!strict
--[[
	CookingController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/CookingController

	Client-Seite des Kochens:
	  - Kochbuch (Menü-Button oder Herd antippen): Reiter je Kochbuch, gesperrte Rezepte mit Grund,
	    Shop-Rezepte kaufbar. Aus einem Herd geöffnet startet ein Tipp das Kochen.
	  - Herd antippen: leer -> Kochbuch, fertig -> abholen (auf Theke), verbrannt -> entsorgen.
	    Sonst Kontext-Menü (Pause, Weiter, Abbrechen, Aufwerten).
	  - Anzeigen über Herden (Timer/Fortschritt/Frische) und Theken (Gericht + Portionen)
	  - Dampf beim Kochen, Glitzern wenn fertig, Rauch wenn verbrannt
	  - Kühlschrank: Raid-Beute auf die Theke stellen oder Rezept lernen
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local Util = Shared:WaitForChild("Util")
local Recipes = require(Configs:WaitForChild("Recipes") :: ModuleScript)
local Events = require(Configs:WaitForChild("Events") :: ModuleScript)
local Upgrades = require(Configs:WaitForChild("Upgrades") :: ModuleScript)
local Ingredients = require(Configs:WaitForChild("Ingredients") :: ModuleScript)
local CounterUtil = require(Util:WaitForChild("CounterUtil") :: ModuleScript)
local Stoves = require(Configs:WaitForChild("Stoves") :: ModuleScript)
local Furniture = require(Configs:WaitForChild("Furniture") :: ModuleScript)
local CookingUtil = require(Util:WaitForChild("CookingUtil") :: ModuleScript)
local NumberFormat = require(Util:WaitForChild("NumberFormat") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local Window = require(UIFolder:WaitForChild("Window") :: ModuleScript)
local Request = require(UIFolder:WaitForChild("Request") :: ModuleScript)
local DataController = require(script.Parent:WaitForChild("DataController") :: ModuleScript)
local CameraController = require(script.Parent:WaitForChild("CameraController") :: ModuleScript)
local UIController = require(script.Parent:WaitForChild("UIController") :: ModuleScript)
local SelectionController = require(script.Parent:WaitForChild("SelectionController") :: ModuleScript)

local CookingController = {}

local cookbook: any
local cookbookTabs: Frame
local cookbookList: ScrollingFrame
local cookbookStove: string? = nil
local currentBook = Recipes.Books[1].id
local fridgeWindow: any
local fridgeList: ScrollingFrame

type Overlay = {
	model: Model,
	gui: BillboardGui,
	icon: Frame, -- Platz für das Gericht-Bild
	recipeId: string?,
	countLabel: TextLabel?,
	text: TextLabel,
	setBar: (number) -> (),
	bar: Frame,
	fill: Frame,
	emitter: ParticleEmitter?,
	lastState: string?,
	slots: { CounterSlotSprite }?, -- nur Theken: ein Bild je Platz
}

type CounterSlotSprite = {
	gui: BillboardGui,
	icon: Frame,
	recipeId: string?,
	countLabel: TextLabel,
	attachment: Attachment,
}
local overlays: { [Model]: Overlay } = {}

---------------------------------------------------------------------
-- Hilfsfunktionen
---------------------------------------------------------------------
local function now(): number
	return Workspace:GetServerTimeNow()
end

local function getObjectsFolder(): Instance?
	local plot = CameraController:GetPlot()
	local cafe = plot and plot:FindFirstChild("Cafe")
	return cafe and cafe:FindFirstChild("Objects")
end

local function isOwnObject(model: Model): boolean
	local objects = getObjectsFolder()
	return objects ~= nil and model.Parent == objects
end

local function objectInfo(model: Model): (string?, any)
	local itemId = model:GetAttribute("ItemId")
	if type(itemId) ~= "string" then
		return nil, nil
	end
	return itemId, Furniture.Items[itemId]
end

local function stoveStatus(model: Model): CookingUtil.Status?
	local itemId = objectInfo(model)
	local stoves = DataController:Get("stoves")
	if not itemId or not stoves then
		return nil
	end
	return CookingUtil.GetStatus(stoves[model.Name], itemId, now())
end

---------------------------------------------------------------------
-- Kochbuch
---------------------------------------------------------------------
local refreshCookbook: () -> ()

local function recipeCard(recipe: any, order: number)
	local level = DataController:Get("level") or 1
	local unlocked = DataController:Get("unlockedRecipes") or {}
	local cash = DataController:Get("cash") or 0
	local lockReason = Recipes.GetLockReason(recipe, level, unlocked)

	-- Kontext: geöffnet aus einem Herd?
	local stoveItemId: string? = nil
	local stoveData: any = nil
	if cookbookStove then
		local plotData = DataController:Get("plot")
		local object = plotData and plotData.objects[cookbookStove]
		stoveItemId = object and object.id
		stoveData = (DataController:Get("stoves") or {})[cookbookStove]
	end
	local recipeLevel = (DataController:Get("recipeLevels") or {})[recipe.id] or 1
	local params = if stoveItemId then CookingUtil.GetParams(
			stoveItemId,
			recipe.id,
			stoveData and stoveData.upgrade,
			recipeLevel,
			Upgrades.CookSpeedMultiplier(DataController:Get("upgrades")),
			Upgrades.FreshMultiplier(DataController:Get("upgrades"))
		) else nil
	local cookTime = if params then params.cookTime else recipe.cookTime
	local portions = if params then params.portions else Recipes.GetPortions(recipe, recipeLevel)
	local upgradeCost = Recipes.GetUpgradeCost(recipe, recipeLevel)
	local stars = string.rep("★", recipeLevel) .. string.rep("☆", Recipes.MaxRecipeLevel - recipeLevel)

	local wrongStove: string? = nil
	if stoveItemId then
		if not CookingUtil.CanCook(stoveItemId, recipe) then
			local stoveType = Stoves.Types[recipe.stoveType]
			wrongStove = "Braucht: " .. (if stoveType then stoveType.name else recipe.stoveType)
		end
	end

	local shopLocked = lockReason == "Rezept kaufen"
	local priceText = "Kosten 💰 " .. NumberFormat.Compact(recipe.cost)
	local priceColor = if cash >= recipe.cost then Theme.Colors.Text else Theme.Colors.Danger
	if shopLocked then
		priceText = "🔓 Kaufen 💰 " .. NumberFormat.Compact(recipe.unlockPrice or 0)
		priceColor = if cash >= (recipe.unlockPrice or 0) then Theme.Colors.Positive else Theme.Colors.Danger
	end
	-- Zeilen ohne Emojis (übersichtlicher), fehlende Zutaten rot
	local stock = DataController:Get("ingredients") or {}
	local lines = {
		("%s · %d Portionen"):format(NumberFormat.Duration(cookTime), portions),
		("%s Cash pro Portion · %d XP"):format(NumberFormat.Compact(Recipes.GetSellPrice(recipe, recipeLevel)), recipe.xp),
	}
	if recipe.toxinReward then
		lines[2] = ("%s Cash pro Portion · +%d Toxin"):format(NumberFormat.Compact(Recipes.GetSellPrice(recipe, recipeLevel)), recipe.toxinReward)
	end
	-- Zutaten als Bilder-Reihe (sortiert nach Name)
	local ingredientChips = {}
	for id, amount in recipe.ingredients or {} do
		local ingredient = Ingredients.List[id]
		table.insert(ingredientChips, {
			id = id,
			name = if ingredient then ingredient.name else id,
			icon = if ingredient then ingredient.icon else "?",
			amount = amount,
			missing = (stock[id] or 0) < amount,
		})
	end
	table.sort(ingredientChips, function(a, b)
		return a.name < b.name
	end)

	-- Banner: wie viel liegt schon fertig bereit (Theken + Kühlschrank) und wie oft reichen die Zutaten?
	local banner: { text: string, color: Color3 }? = nil
	if not lockReason then
		local ready = CounterUtil.PortionsOf(DataController:Get("counters"), recipe.id) + ((DataController:Get("fridge") or {})[recipe.id] or 0)
		local times = Ingredients.TimesAvailable(stock, recipe.ingredients)
		local timesText = if times == math.huge then ""
			elseif times <= 0 then "  ·  Zutaten fehlen"
			elseif times >= 100 then "  ·  Zutaten für 99+×"
			else ("  ·  Zutaten für %d×"):format(times)
		banner = {
			text = (if ready <= 0 then "Leer – jetzt kochen!" else ("Auf Lager: %d"):format(ready)) .. timesText,
			color = if ready <= 0 and times > 0 then Color3.fromRGB(230, 90, 70)
				elseif ready < portions then Color3.fromRGB(240, 160, 50)
				else Color3.fromRGB(90, 180, 90),
		}
	end

	C.card({
		recipe = recipe,
		icon = recipe.icon,
		title = recipe.name,
		lines = lines,
		priceText = priceText,
		priceColor = priceColor,
		locked = if shopLocked then nil else (lockReason or wrongStove),
		layoutOrder = order,
		badge = if lockReason then nil else stars,
		banner = banner,
		ingredients = ingredientChips,
		actionText = if lockReason or not upgradeCost then nil else "⬆ " .. NumberFormat.Compact(upgradeCost :: number),
		actionColor = if upgradeCost and cash >= upgradeCost then Theme.Colors.Positive else Theme.Colors.Neutral,
		onAction = function()
			if not upgradeCost then
				return
			end
			UIController:Confirm(
				("%s auf Stufe %d verbessern?\n🍽 %d → %d Portionen pro Kochen\n💰 %d → %d Cash pro Portion\n⏱ %s → %s Kochzeit\nKosten: 💰 %s"):format(
					recipe.name,
					recipeLevel + 1,
					Recipes.GetPortions(recipe, recipeLevel),
					Recipes.GetPortions(recipe, recipeLevel + 1),
					Recipes.GetSellPrice(recipe, recipeLevel),
					Recipes.GetSellPrice(recipe, recipeLevel + 1),
					NumberFormat.Duration(math.floor(recipe.cookTime * Recipes.GetTimeMultiplier(recipeLevel) + 0.5)),
					NumberFormat.Duration(math.floor(recipe.cookTime * Recipes.GetTimeMultiplier(recipeLevel + 1) + 0.5)),
					NumberFormat.Compact(upgradeCost)
				),
				function()
					Request.Toast("UpgradeRecipe", recipe.id)
				end,
				"Verbessern"
			)
		end,
		onClick = function()
			if shopLocked then
				UIController:Confirm(
					("Rezept \"%s\" für %s Cash kaufen?"):format(recipe.name, NumberFormat.Compact(recipe.unlockPrice or 0)),
					function()
						Request.Toast("UnlockRecipe", recipe.id)
					end,
					"Kaufen"
				)
				return
			end
			if lockReason or wrongStove then
				UIController:ShowToast(lockReason or wrongStove or "", "warning")
				return
			end
			if not cookbookStove then
				UIController:ShowToast("Tippe auf einen passenden Herd, um zu kochen.", "info")
				return
			end
			local ok = Request.Toast("StartCooking", cookbookStove, recipe.id)
			if ok then
				cookbook:Close()
			end
		end,
	}, cookbookList)
end

refreshCookbook = function()
	if not cookbook or not cookbook:IsOpen() then
		return
	end
	C.clear(cookbookList)
	for _, button in cookbookTabs:GetChildren() do
		if button:IsA("GuiButton") then
			button.BackgroundColor3 = if button.Name == currentBook then Theme.Colors.Primary else Theme.Colors.Neutral
		end
	end
	for order, recipe in Recipes.GetInBook(currentBook) do
		recipeCard(recipe, order)
	end
end

function CookingController:OpenCookbook(stoveUid: string?)
	cookbookStove = stoveUid
	if stoveUid then
		-- passenden Reiter vorwählen
		local plotData = DataController:Get("plot")
		local object = plotData and plotData.objects[stoveUid]
		local item = object and Furniture.Items[object.id]
		for _, recipe in Recipes.List do
			if item and recipe.stoveType == item.stoveType and recipe.book ~= "Loot" and recipe.book ~= "Event" then
				currentBook = recipe.book
				break
			end
		end
		cookbook:SetTitle("📖 Was soll gekocht werden?")
	else
		cookbook:SetTitle("📖 Kochbuch")
	end
	cookbook:Open()
	refreshCookbook()
end

local function buildCookbook()
	cookbook = Window.new("Cookbook", "📖 Kochbuch", { color = Theme.MenuColors.Cookbook })
	cookbookTabs = C.new("Frame", {
		Name = "Tabs",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0.24),
		Parent = cookbook.content,
	})
	-- Reiter in zwei Zeilen, damit sie auch auf dem Handy groß genug sind.
	-- Den Event-Reiter gibt es nur, solange ein Event läuft.
	local books = {}
	for _, book in Recipes.Books do
		if book.id ~= "Event" or Events.GetActive() then
			table.insert(books, book)
		end
	end
	local columns = math.ceil(#books / 2)
	C.new("UIGridLayout", {
		CellSize = UDim2.fromScale((1 - 0.01 * (columns - 1)) / columns, 0.47),
		CellPadding = UDim2.fromScale(0.01, 0.06),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = cookbookTabs,
	})
	for order, book in books do
		C.button({
			Name = book.id,
			Emoji = book.icon,
			IconKey = "book_" .. book.id, -- eigenes Bild: Assets/UIIcons/book_<id>
			Text = book.name,
			Color = Theme.Colors.Neutral,
			LayoutOrder = order,
			Parent = cookbookTabs,
			OnClick = function()
				currentBook = book.id
				refreshCookbook()
			end,
		})
	end
	local holder = C.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0, 0.26),
		Size = UDim2.fromScale(1, 0.74),
		Parent = cookbook.content,
	})
	cookbookList = C.autoGrid(holder, 150, 0.6) -- höher als andere Karten: Platz für die Zutaten-Bilder
end

---------------------------------------------------------------------
-- Kühlschrank
---------------------------------------------------------------------
local function refreshFridge()
	if not fridgeWindow or not fridgeWindow:IsOpen() then
		return
	end
	C.clear(fridgeList)
	local fridge = DataController:Get("fridge") or {}
	local unlocked = DataController:Get("unlockedRecipes") or {}
	local order = 0
	for recipeId, count in fridge do
		local recipe = Recipes.List[recipeId]
		if recipe and count > 0 then
			order += 1
			local canLearn = recipe.source ~= "Level" and not unlocked[recipeId]
			local card = C.card({
				recipe = recipe,
				icon = recipe.icon,
				title = ("%s ×%d"):format(recipe.name, count),
				lines = { ("🍽 %d Portionen"):format(recipe.portions), if canLearn then "Rezept noch unbekannt!" else "" },
				layoutOrder = order,
			}, fridgeList)
			local buttons = C.new("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(0.92, 0.16),
				Position = UDim2.fromScale(0.04, 0.8),
				ZIndex = 3,
				Parent = card,
			}, {
				C.new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					Padding = UDim.new(0.04, 0),
				}),
			})
			C.button({
				Text = "Auf Theke",
				Color = Theme.Colors.Zombie,
				Size = UDim2.fromScale(if canLearn then 0.48 else 0.9, 1),
				Parent = buttons,
				OnClick = function()
					Request.Toast("FridgeToCounter", recipeId)
				end,
			})
			if canLearn then
				C.button({
					Text = "Lernen",
					Color = Theme.MenuColors.Build,
					Size = UDim2.fromScale(0.48, 1),
					Parent = buttons,
					OnClick = function()
						UIController:Confirm(("Ein %s opfern, um das Rezept dauerhaft zu lernen?"):format(recipe.name), function()
							Request.Toast("FridgeLearn", recipeId)
						end, "Lernen")
					end,
				})
			end
		end
	end
	if order == 0 then
		C.label({
			Text = "Der Kühlschrank ist leer.\nÜberfalle andere Cafés (🗺️), um Gerichte zu erbeuten!",
			TextColor3 = Theme.Colors.TextMuted,
			LayoutOrder = 1,
			Parent = fridgeList,
		}, { maxTextSize = 22 })
	end
end

function CookingController:OpenFridge()
	fridgeWindow:Open()
	refreshFridge()
end

local function buildFridge()
	fridgeWindow = Window.new("Fridge", "🧊 Kühlschrank", { color = Theme.Colors.Level, size = Vector2.new(0.8, 0.75), maxSize = Vector2.new(760, 520) })
	fridgeList = C.autoGrid(fridgeWindow.content, 170, 0.8)
end

---------------------------------------------------------------------
-- Anzeigen über Herden & Theken
---------------------------------------------------------------------
local function makeEmitter(parent: Instance, kind: string): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "CookingFX"
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.LightEmission = 0.3
	if kind == "Steam" then
		emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
		emitter.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
		emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 2.5) })
		emitter.Rate = 5
		emitter.Lifetime = NumberRange.new(1.2, 1.8)
		emitter.Speed = NumberRange.new(3, 4)
	elseif kind == "Smoke" then
		emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
		emitter.Color = ColorSequence.new(Color3.fromRGB(50, 45, 45))
		emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 3.5) })
		emitter.Rate = 8
		emitter.Lifetime = NumberRange.new(1.5, 2.5)
		emitter.Speed = NumberRange.new(2, 4)
		emitter.LightEmission = 0
	else
		emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		emitter.Color = ColorSequence.new(Color3.fromRGB(255, 240, 120))
		emitter.Size = NumberSequence.new(0.6)
		emitter.Rate = 6
		emitter.Lifetime = NumberRange.new(0.8, 1.2)
		emitter.Speed = NumberRange.new(1, 2)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.LightEmission = 1
	end
	emitter.Parent = parent
	return emitter
end

local function createOverlay(model: Model): Overlay?
	local base = model.PrimaryPart
	if not base then
		return nil
	end
	local gui: BillboardGui = C.new("BillboardGui", {
		Name = "CookingOverlay",
		Size = UDim2.new(4.5, 0, 1.4, 0),
		StudsOffsetWorldSpace = Vector3.new(0, 6, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		MaxDistance = 400,
		Enabled = false,
		Adornee = base,
		Parent = base,
	})
	local panel = C.panel({ Size = UDim2.fromScale(1, 1), Parent = gui }, 0.45)
	local icon = C.new("Frame", { Name = "Icon", BackgroundTransparency = 1, Size = UDim2.fromScale(0.28, 0.9), Position = UDim2.fromScale(0.02, 0.05), Parent = panel })
	local text = C.label({ Name = "Text", Text = "", Size = UDim2.fromScale(0.66, 0.45), Position = UDim2.fromScale(0.31, 0.06), Parent = panel }, { maxTextSize = 22 })
	local bar, setBar = C.bar({ Size = UDim2.fromScale(0.62, 0.3), Position = UDim2.fromScale(0.32, 0.58), Parent = panel }, Theme.Colors.Primary)
	return {
		model = model,
		gui = gui,
		icon = icon,
		recipeId = nil,
		countLabel = nil,
		text = text,
		setBar = setBar,
		bar = bar,
		fill = bar:FindFirstChild("Fill") :: Frame,
		emitter = nil,
		lastState = nil,
	}
end

-- Gericht-Bild im Platzhalter austauschen (nur wenn sich das Rezept ändert)
local function setDish(overlay: Overlay, recipe: any)
	local id = if recipe then recipe.id else nil
	if overlay.recipeId == id then
		return
	end
	overlay.recipeId = id
	C.clear(overlay.icon)
	if recipe then
		C.dish(recipe, { Parent = overlay.icon })
	end
end

-- Theke: Gerichte stehen als flache Bilder AUF der Theke (ein Bild je Platz, z. B. links und rechts),
-- die Portionen darüber (wie im Original)
local function createCounterSprite(model: Model): Overlay?
	local base = model.PrimaryPart
	local itemId = model:GetAttribute("ItemId")
	if not base or type(itemId) ~= "string" then
		return nil
	end
	local boxCFrame, boxSize = model:GetBoundingBox()
	local topHeight = (boxCFrame.Position.Y + boxSize.Y / 2) - base.Position.Y
	local spriteSize = Recipes.SpriteSizes.Counter
	local slotCount = math.max(1, CounterUtil.SlotCount(itemId))
	-- Plätze entlang der längeren Seite der Theke verteilen
	local alongX = base.Size.X >= base.Size.Z
	local length = if alongX then base.Size.X else base.Size.Z
	local slots: { CounterSlotSprite } = {}
	for index = 1, slotCount do
		local offset = (index - 0.5) / slotCount * length - length / 2
		local attachment = Instance.new("Attachment")
		attachment.Name = "DishSlot" .. index
		attachment.Position = if alongX then Vector3.new(offset, 0, 0) else Vector3.new(0, 0, offset)
		attachment.Parent = base
		local gui: BillboardGui = C.new("BillboardGui", {
			Name = "CounterDish" .. index,
			Size = UDim2.new(spriteSize, 0, spriteSize + 1, 0),
			StudsOffsetWorldSpace = Vector3.new(0, topHeight + (spriteSize + 1) / 2 - 0.3, 0),
			AlwaysOnTop = false,
			LightInfluence = 0.4,
			MaxDistance = 400,
			Enabled = false,
			Adornee = attachment,
			Parent = attachment,
		})
		local icon = C.new("Frame", {
			Name = "Icon",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.fromScale(1, spriteSize / (spriteSize + 1)),
			Parent = gui,
		})
		local badge = C.panel({
			Name = "Count",
			BackgroundColor3 = Theme.Colors.Cash,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromScale(0.62, 0.22),
			Parent = gui,
		}, 0.5)
		local countLabel = C.label({ Text = "", Size = UDim2.fromScale(0.9, 0.85), Position = UDim2.fromScale(0.05, 0.08), Parent = badge }, { maxTextSize = 40 })
		table.insert(slots, { gui = gui, icon = icon, recipeId = nil, countLabel = countLabel, attachment = attachment })
	end
	local dummyBar = C.new("Frame", { Visible = false })
	return {
		model = model,
		gui = slots[1].gui,
		icon = slots[1].icon,
		recipeId = nil,
		countLabel = slots[1].countLabel,
		text = slots[1].countLabel,
		setBar = function() end,
		bar = dummyBar,
		fill = dummyBar,
		emitter = nil,
		lastState = nil,
		slots = slots,
	}
end

local function setEmitter(overlay: Overlay, kind: string?)
	if overlay.emitter then
		overlay.emitter:Destroy()
		overlay.emitter = nil
	end
	local base = overlay.model.PrimaryPart
	if kind and base then
		overlay.emitter = makeEmitter(base, kind)
	end
end


---------------------------------------------------------------------
-- Herd-Animation (nur auf diesem Client): beim Kochen wackelt der Herd, innen geht ein
-- flackerndes Licht an, Leucht-Teile pulsieren und eine Klappe (Teil "Door"/"OvenDoor"/
-- "Klappe") springt auf und zu. Fenster-Teile ("Window"/"Fenster") glühen orange.
-- Fertig: sanftes Hüpfen. Verbrannt: Licht aus, dunkler Rauch (siehe Emitter).
---------------------------------------------------------------------
type PartState = { part: BasePart, cframe: CFrame, color: Color3, material: Enum.Material }
type DoorGroup = {
	hinge: Vector3,
	axis: Vector3,
	max: number,
	burst: { ParticleEmitter },
	open: boolean,
	turn: CFrame?,
}
type StoveAnim = {
	model: Model,
	base: BasePart,
	baseCFrame: CFrame,
	parts: { PartState },
	doors: { [PartState]: number }, -- Tür-Teile -> Seite (1 = Scharnier links, -1 = rechts, 0 = Klappe unten)
	doorGroups: { DoorGroup }, -- jede Tür einzeln (z. B. Doppeltür links + rechts)
	doorOf: { [PartState]: DoorGroup },
	windows: { PartState },
	glows: { PartState },
	burners: { PartState }, -- Herdplatten ("Burner"/"Platte"/"Flamme"): glühen + kleine Flammen
	flames: { ParticleEmitter },
	oils: { PartState }, -- Fritteuse: Öl ("Oel"/"Öl"/"Oil"/"Fett") blubbert und schimmert
	baskets: { PartState }, -- Frittierkorb ("Korb"/"Basket"): taucht ein und wird wieder hochgezogen
	liquids: { PartState }, -- Kessel: Suppe/Trank ("Suppe"/"Trank"/"Schleim"…) blubbert in der eigenen Farbe
	pans: { PartState }, -- Wok/Pfanne ("Pfanne"/"Wok"): wird hochgeworfen, Essen fliegt mit
	chimneys: { PartState }, -- Räucherofen: Schornstein ("Schornstein"/"Kamin"/"Rohr") qualmt
	smokes: { ParticleEmitter },
	fire: Color3, -- Glut-/Lichtfarbe je nach Herd-Art (Eis = kalt-blau, Labor = grün)
	bubbles: { ParticleEmitter },
	basketDip: number, -- aktuelle Eintauchtiefe (0 = oben)
	basketWasDown: boolean,
	light: PointLight?,
	state: string,
	phase: number,
	knobs: { [PartState]: Vector3 }, -- Drehknöpfe ("Knob"/"Knopf"/"Regler") -> Drehachse
	knobAngle: number,
	knobSpin: { [PartState]: { angle: number, direction: number, phase: number } },
	lastTime: number?,
}
local stoveAnims: { [Model]: StoveAnim } = {}

-- Prüft den Namen des Teils – und die Namen seiner Eltern-Modelle bis zum Herd selbst.
-- (Beim Import aus Blender landet der Objektname manchmal am umschließenden Model, das
-- MeshPart heißt dann z. B. "Cube.003".)
local function nameHas(part: Instance, words: { string }): boolean
	local current: Instance? = part
	local depth = 0
	while current and depth < 4 do
		if current ~= part and current:GetAttribute("ItemId") ~= nil then
			break -- beim Herd-Modell selbst aufhören
		end
		local lower = string.lower(current.Name)
		for _, word in words do
			if string.find(lower, word, 1, true) then
				return true
			end
		end
		current = current.Parent
		depth += 1
		if current and not current:IsA("Model") and not current:IsA("Folder") then
			break
		end
	end
	return false
end

local function captureAnim(model: Model, base: BasePart, state: string): StoveAnim
	local anim: StoveAnim = {
		model = model,
		base = base,
		baseCFrame = base.CFrame,
		parts = {},
		doors = {},
		doorGroups = {},
		doorOf = {},
		windows = {},
		glows = {},
		burners = {},
		flames = {},
		oils = {},
		baskets = {},
		bubbles = {},
		basketDip = 0,
		liquids = {},
		pans = {},
		chimneys = {},
		smokes = {},
		fire = Color3.fromRGB(255, 140, 50),
		basketWasDown = false,
		light = nil,
		state = state,
		phase = math.random() * 10,
		knobs = {},
		knobAngle = 0,
		knobSpin = {},
		lastTime = nil,
	}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant ~= base then
			local entry: PartState = { part = descendant, cframe = descendant.CFrame, color = descendant.Color, material = descendant.Material }
			table.insert(anim.parts, entry)
			local isDoor = nameHas(descendant, { "door", "klappe", "tuer", "tür", "Tür" })
			if isDoor then
				anim.doors[entry] = if nameHas(descendant, { "links", "left" }) then 1
					elseif nameHas(descendant, { "rechts", "right" }) then -1
					else 0
			end
			if nameHas(descendant, { "korb", "basket" }) then
				table.insert(anim.baskets, entry)
			elseif nameHas(descendant, { "pfanne", "wok" }) then
				table.insert(anim.pans, entry)
			elseif nameHas(descendant, { "suppe", "trank", "brühe", "bruehe", "schleim", "liquid", "sauce", "soße", "sosse" }) then
				table.insert(anim.liquids, entry)
			elseif nameHas(descendant, { "schornstein", "kamin", "chimney", "rohr" }) then
				table.insert(anim.chimneys, entry)
			elseif nameHas(descendant, { "oel", "öl", "Öl", "oil", "fett" }) then
				table.insert(anim.oils, entry)
			elseif nameHas(descendant, { "knob", "knopf", "regler", "dial", "drehknopf" }) then
				anim.knobs[entry] = Vector3.zero -- Achse wird unten bestimmt
			elseif nameHas(descendant, { "window", "fenster", "glut", "kohle", "coals" }) then
				table.insert(anim.windows, entry)
			elseif nameHas(descendant, { "burner", "platte", "flamme", "flame", "kochfeld" })
				or (descendant:IsA("Part") and descendant.Shape == Enum.PartType.Cylinder and descendant.Material == Enum.Material.Neon and descendant.Name == "Glow")
			then
				table.insert(anim.burners, entry)
			elseif not isDoor and descendant.Material == Enum.Material.Neon then
				table.insert(anim.glows, entry)
			end
		end
	end
	-- Scharnier: alle Klappen-Teile zusammen (Tür + Griff + Glas drehen um denselben Punkt).
	-- Name mit "links"/"left" bzw. "rechts"/"right" = Seitentür (Scharnier an dieser Seite,
	-- von vorne gesehen), sonst Klappe mit Scharnier unten.
	for _, side in { 1, -1, 0 } do
		local entries: { PartState } = {}
		for entry, entrySide in anim.doors do
			if entrySide == side then
				table.insert(entries, entry)
			end
		end
		if #entries == 0 then
			continue
		end
		local up = base.CFrame.UpVector
		-- Mitte der Tür (alle Tür-Teile zusammen)
		local center = Vector3.zero
		local count = 0
		for _, entry in entries do
			center += entry.part.CFrame.Position
			count += 1
		end
		center /= count
		-- "Außen": von der Herd-Mitte zur Tür, auf die nächste Seite des Herdes gerundet.
		-- So stimmt die Richtung, egal wie das Modell gedreht ist oder auf welcher Seite die Tür sitzt.
		local bodyCenter = model:GetBoundingBox().Position
		local toDoor = center - bodyCenter
		local out = base.CFrame.LookVector
		local bestDot = -math.huge
		for _, axis in { base.CFrame.LookVector, -base.CFrame.LookVector, base.CFrame.RightVector, -base.CFrame.RightVector } do
			local dot = toDoor:Dot(axis)
			if dot > bestDot then
				out, bestDot = axis, dot
			end
		end
		-- von vorne (außen) gesehen: links = out × up
		local lateral = out:Cross(up)
		local minL, maxL, minU = math.huge, -math.huge, math.huge
		local front = -math.huge
		for _, entry in entries do
			local cf, size = entry.part.CFrame, entry.part.Size
			local function extent(direction: Vector3): number
				return math.abs(cf.RightVector:Dot(direction)) * size.X / 2
					+ math.abs(cf.UpVector:Dot(direction)) * size.Y / 2
					+ math.abs(cf.LookVector:Dot(direction)) * size.Z / 2
			end
			local p = cf.Position
			minL = math.min(minL, p:Dot(lateral) - extent(lateral))
			maxL = math.max(maxL, p:Dot(lateral) + extent(lateral))
			minU = math.min(minU, p:Dot(up) - extent(up))
			front = math.max(front, p:Dot(out) + extent(out))
		end
		-- Drehpunkt an der Außenkante der Tür, Drehrichtung so, dass sie nach außen aufgeht
		local function axisToward(candidate: Vector3, arm: Vector3): Vector3
			-- Drehung um +candidate bewegt arm Richtung out? Sonst andersrum.
			local axis = if candidate:Cross(arm):Dot(out) > 0 then candidate else -candidate
			return -axis -- im Animations-Schritt wird mit -Winkel gedreht
		end
		local group: DoorGroup
		if side == 0 then
			-- Klappe: Scharnier unten, Oberkante kippt nach außen
			group = { hinge = lateral * ((minL + maxL) / 2) + up * minU + out * front, axis = axisToward(lateral, up), max = math.rad(35), burst = {}, open = false, turn = nil }
		else
			-- Seitentür: Scharnier links/rechts (von außen gesehen), freie Kante schwingt nach außen
			local edge = if side == 1 then maxL else minL
			local arm = lateral * (if side == 1 then -1 else 1)
			group = { hinge = lateral * edge + up * center:Dot(up) + out * front, axis = axisToward(up, arm), max = math.rad(65), burst = {}, open = false, turn = nil }
		end
		table.insert(anim.doorGroups, group)
		for _, entry in entries do
			anim.doorOf[entry] = group
		end
		-- Feuer an der offenen Tür vorbei: Seitentür -> zur freien Seite, Klappe -> schräg nach oben
		local burstDirection = if side == 0
			then (out + up * 0.7).Unit
			else (out + lateral * (if side == 1 then -0.6 else 0.6)).Unit
		local look = out
		-- Feuerstoß: sitzt mitten in der Türöffnung und spuckt nach vorne
		local point = Instance.new("Attachment")
		point.Name = "DoorBurst"
		point.Parent = base
		point.WorldCFrame = CFrame.lookAt(center - look * 0.3, center - look * 0.3 + burstDirection)
		local fire = Instance.new("ParticleEmitter")
		fire.Name = "FireBurst"
		fire.Texture = "rbxasset://textures/particles/fire_main.dds"
		fire.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 230, 120)),
			ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 130, 40)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 50, 20)),
		})
		fire.LightEmission = 1
		fire.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.7, 0.5), NumberSequenceKeypoint.new(1, 1) })
		fire.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(0.5, 1.3), NumberSequenceKeypoint.new(1, 0.4) })
		fire.Lifetime = NumberRange.new(0.35, 0.6)
		fire.Speed = NumberRange.new(6, 10)
		fire.Drag = 4
		fire.Acceleration = Vector3.new(0, 6, 0) -- Flammen steigen nach oben
		fire.SpreadAngle = Vector2.new(22, 22)
		fire.RotSpeed = NumberRange.new(-180, 180)
		fire.EmissionDirection = Enum.NormalId.Front
		fire.Rate = 0
		fire.Parent = point
		local smoke = Instance.new("ParticleEmitter")
		smoke.Name = "SmokePuff"
		smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
		smoke.Color = ColorSequence.new(Color3.fromRGB(70, 65, 65))
		smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
		smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 2.4) })
		smoke.Lifetime = NumberRange.new(0.8, 1.2)
		smoke.Speed = NumberRange.new(3, 5)
		smoke.Drag = 3
		smoke.Acceleration = Vector3.new(0, 4, 0)
		smoke.SpreadAngle = Vector2.new(30, 30)
		smoke.EmissionDirection = Enum.NormalId.Front
		smoke.Rate = 0
		smoke.Parent = point
		group.burst = { fire, smoke }
	end
	-- Drehknöpfe drehen sich um die Achse, die von der Herd-Mitte zu ihnen zeigt
	-- (auf die nächste Seite gerundet: vorne, hinten, links, rechts oder oben)
	if next(anim.knobs) then
		-- Drehachse: alle Knöpfe zusammen betrachten (eine Knopfreihe sitzt auf einer Seite des Herdes).
		-- Einzeln würde ein Knopf weit links/rechts fälschlich als "seitlich" erkannt.
		-- Der Mittelpunkt aller Knöpfe von der Herd-Mitte aus, auf die nächste Seite gerundet;
		-- "oben" nur, wenn es klar oben ist. Per Name erzwingbar: "oben"/"top", "vorne"/"front".
		local boxCFrame, boxSize = model:GetBoundingBox()
		local bodyCenter = boxCFrame.Position
		local knobCenter = Vector3.zero
		local count = 0
		for entry in anim.knobs do
			knobCenter += entry.cframe.Position
			count += 1
		end
		knobCenter /= count
		local look, right, up = base.CFrame.LookVector, base.CFrame.RightVector, base.CFrame.UpVector
		-- Abstand relativ zur halben Herdgröße in der jeweiligen Richtung (sonst gewinnt bei breiten Herden immer "seitlich")
		local offset = knobCenter - bodyCenter
		local function relative(axis: Vector3, half: number): number
			return offset:Dot(axis) / math.max(half, 0.1)
		end
		local halfDepth = math.abs(look.X) * boxSize.X / 2 + math.abs(look.Z) * boxSize.Z / 2
		local halfWidth = math.abs(right.X) * boxSize.X / 2 + math.abs(right.Z) * boxSize.Z / 2
		local candidates = {
			{ look, relative(look, halfDepth) },
			{ -look, relative(-look, halfDepth) },
			{ right, relative(right, halfWidth) },
			{ -right, relative(-right, halfWidth) },
			{ up, relative(up, boxSize.Y / 2) * 0.8 },
		}
		local groupAxis, bestScore = look, -math.huge
		for _, candidate in candidates do
			if candidate[2] > bestScore then
				groupAxis, bestScore = candidate[1], candidate[2]
			end
		end
		for entry in anim.knobs do
			local axis = groupAxis
			if nameHas(entry.part, { "oben", "top" }) then
				axis = up
			elseif nameHas(entry.part, { "vorne", "front" }) then
				axis = look
			end
			anim.knobs[entry] = axis
			-- jeder Knopf dreht etwas anders (Richtung, Tempo), damit es chaotisch wirkt
			anim.knobSpin[entry] = { angle = 0, direction = if math.random() < 0.5 then 1 else -1, phase = math.random() * 10 }
		end
	end
	-- Licht in der Mitte des Herdes
	local boxCFrame = model:GetBoundingBox()
	local attachment = Instance.new("Attachment")
	attachment.Name = "CookLight"
	attachment.WorldPosition = boxCFrame.Position
	attachment.Parent = base
	local light = Instance.new("PointLight")
	local stoveType = model:GetAttribute("StoveType")
	anim.fire = if stoveType == "IceCream" then Color3.fromRGB(120, 210, 255)
		elseif stoveType == "Lab" then Color3.fromRGB(110, 255, 140)
		else Color3.fromRGB(255, 140, 50)
	light.Color = anim.fire
	light.Range = 10
	light.Brightness = 0
	light.Shadows = false
	light.Parent = attachment
	anim.light = light
	-- Kessel: Blasen in der Farbe der Suppe/des Tranks
	for _, entry in anim.liquids do
		local bubbles = Instance.new("ParticleEmitter")
		bubbles.Name = "LiquidBubbles"
		bubbles.Texture = "rbxasset://textures/particles/smoke_main.dds"
		bubbles.Color = ColorSequence.new(entry.color:Lerp(Color3.new(1, 1, 1), 0.35))
		bubbles.LightEmission = 0.5
		bubbles.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
		bubbles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.7, 0.55), NumberSequenceKeypoint.new(1, 0.1) })
		bubbles.Lifetime = NumberRange.new(0.4, 0.8)
		bubbles.Speed = NumberRange.new(0.4, 1.2)
		bubbles.SpreadAngle = Vector2.new(15, 15)
		bubbles.Rate = 18
		bubbles.Shape = Enum.ParticleEmitterShape.Box
		bubbles.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		bubbles.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
		bubbles.EmissionDirection = Enum.NormalId.Top
		bubbles.Enabled = false
		bubbles.Parent = entry.part
		table.insert(anim.bubbles, bubbles)
	end
	-- Räucherofen: dicker Qualm aus dem Schornstein
	for _, entry in anim.chimneys do
		local cf, size = entry.part.CFrame, entry.part.Size
		local height = math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.LookVector.Y) * size.Z
		local point = Instance.new("Attachment")
		point.Name = "ChimneyTop"
		point.Parent = entry.part
		point.WorldCFrame = CFrame.new(cf.Position + Vector3.new(0, height / 2, 0))
		local smoke = Instance.new("ParticleEmitter")
		smoke.Name = "ChimneySmoke"
		smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
		smoke.Color = ColorSequence.new(Color3.fromRGB(150, 140, 135), Color3.fromRGB(90, 85, 85))
		smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
		smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 3) })
		smoke.Lifetime = NumberRange.new(1.5, 2.5)
		smoke.Speed = NumberRange.new(2, 3.5)
		smoke.SpreadAngle = Vector2.new(12, 12)
		smoke.RotSpeed = NumberRange.new(-40, 40)
		smoke.Rate = 6
		smoke.EmissionDirection = Enum.NormalId.Top
		smoke.Enabled = false
		smoke.Parent = point
		table.insert(anim.smokes, smoke)
	end
	-- Fritteuse: Blasen und Spritzer auf der Öl-Oberfläche
	for _, entry in anim.oils do
		local bubbles = Instance.new("ParticleEmitter")
		bubbles.Name = "OilBubbles"
		bubbles.Texture = "rbxasset://textures/particles/smoke_main.dds"
		bubbles.Color = ColorSequence.new(Color3.fromRGB(255, 236, 160))
		bubbles.LightEmission = 0.4
		bubbles.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		bubbles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.12), NumberSequenceKeypoint.new(0.6, 0.35), NumberSequenceKeypoint.new(1, 0.05) })
		bubbles.Lifetime = NumberRange.new(0.25, 0.5)
		bubbles.Speed = NumberRange.new(0.5, 1.5)
		bubbles.SpreadAngle = Vector2.new(20, 20)
		bubbles.Rate = 40
		-- aus der ganzen Oberseite des Öl-Teils
		bubbles.Shape = Enum.ParticleEmitterShape.Box
		bubbles.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		bubbles.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
		bubbles.EmissionDirection = Enum.NormalId.Top
		bubbles.Enabled = false
		bubbles.Parent = entry.part
		table.insert(anim.bubbles, bubbles)
		local spatter = Instance.new("ParticleEmitter")
		spatter.Name = "OilSpatter"
		spatter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		spatter.Color = ColorSequence.new(Color3.fromRGB(255, 210, 90))
		spatter.LightEmission = 0.8
		spatter.Size = NumberSequence.new(0.18)
		spatter.Lifetime = NumberRange.new(0.3, 0.6)
		spatter.Speed = NumberRange.new(3, 5)
		spatter.Acceleration = Vector3.new(0, -18, 0)
		spatter.SpreadAngle = Vector2.new(50, 50)
		spatter.Rate = 6
		spatter.Shape = Enum.ParticleEmitterShape.Box
		spatter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		spatter.EmissionDirection = Enum.NormalId.Top
		spatter.Enabled = false
		spatter.Parent = entry.part
		table.insert(anim.bubbles, spatter)
	end
	-- kleine Flammen auf jeder Herdplatte (nur beim Kochen sichtbar)
	for _, entry in anim.burners do
		local cf, size = entry.part.CFrame, entry.part.Size
		local up = Vector3.yAxis
		local height = math.abs(cf.RightVector:Dot(up)) * size.X + math.abs(cf.UpVector:Dot(up)) * size.Y + math.abs(cf.LookVector:Dot(up)) * size.Z
		local width = math.min(size.X, size.Y, size.Z) + math.max(size.X, size.Y, size.Z)
		local point = Instance.new("Attachment")
		point.Name = "FlamePoint"
		point.Parent = entry.part
		point.WorldCFrame = CFrame.new(cf.Position + Vector3.new(0, height / 2, 0))
		local flame = Instance.new("ParticleEmitter")
		flame.Name = "CookFlame"
		flame.Texture = "rbxasset://textures/particles/fire_main.dds"
		flame.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(120, 200, 255)),
			ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 200, 80)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 80, 30)),
		})
		flame.LightEmission = 1
		flame.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
		local flameSize = math.clamp(width * 0.18, 0.25, 0.7)
		flame.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, flameSize), NumberSequenceKeypoint.new(1, flameSize * 0.3) })
		flame.Lifetime = NumberRange.new(0.25, 0.45)
		flame.Speed = NumberRange.new(1.5, 2.5)
		flame.SpreadAngle = Vector2.new(25, 25)
		flame.Rate = 30
		flame.EmissionDirection = Enum.NormalId.Top
		flame.Enabled = false
		flame.Parent = point
		table.insert(anim.flames, flame)
	end
	return anim
end

-- alles zurück in den Ausgangszustand (keepPositions: Lage nicht zurücksetzen, weil der Server
-- den Herd gerade verschoben hat)
local function resetAnim(anim: StoveAnim, keepPositions: boolean?)
	for _, entry in anim.parts do
		if entry.part.Parent then
			if not keepPositions then
				entry.part.CFrame = entry.cframe
			end
			entry.part.Color = entry.color
			entry.part.Material = entry.material
		end
	end
	for _, flame in anim.flames do
		local point = flame.Parent
		flame:Destroy()
		if point then
			point:Destroy()
		end
	end
	table.clear(anim.flames)
	for _, emitter in anim.bubbles do
		emitter:Destroy()
	end
	table.clear(anim.bubbles)
	for _, smoke in anim.smokes do
		local point = smoke.Parent
		smoke:Destroy()
		if point then
			point:Destroy()
		end
	end
	table.clear(anim.smokes)
	for _, group in anim.doorGroups do
		for _, emitter in group.burst do
			local point = emitter.Parent
			emitter:Destroy()
			if point and point.Parent then
				point:Destroy()
			end
		end
	end
	table.clear(anim.doorGroups)
	table.clear(anim.doorOf)
	if anim.light then
		local attachment = anim.light.Parent
		anim.light:Destroy()
		if attachment then
			attachment:Destroy()
		end
		anim.light = nil
	end
end

local function setStoveAnimState(model: Model, state: string)
	local base = model.PrimaryPart
	local anim = stoveAnims[model]
	local animated = state == "Cooking" or state == "Ready"
	if anim and (not animated or not base) then
		resetAnim(anim)
		stoveAnims[model] = nil
		return
	end
	if not animated or not base then
		return
	end
	if anim then
		anim.state = state
	else
		stoveAnims[model] = captureAnim(model, base, state)
	end
end

local WHITE = Color3.new(1, 1, 1)

local function stepStoveAnims(time: number)
	for model, anim in stoveAnims do
		if not model.Parent or not anim.base.Parent then
			stoveAnims[model] = nil
			continue
		end
		-- vom Server verschoben (Bauen)? Ausgangslage neu merken
		if anim.base.CFrame ~= anim.baseCFrame then
			resetAnim(anim, true)
			stoveAnims[model] = captureAnim(model, anim.base, anim.state)
			continue
		end
		local t = time + anim.phase
		local cooking = anim.state == "Cooking"
		-- Wackeln (kochen) bzw. sanftes Hüpfen (fertig), um die Grundfläche herum
		local pivot = anim.base.CFrame
		local shake: CFrame
		if cooking then
			shake = CFrame.new(0, math.abs(math.sin(t * 9)) * 0.06, 0)
				* CFrame.Angles(math.sin(t * 23) * 0.012, 0, math.sin(t * 19 + 1) * 0.015)
		else
			local hop = math.max(0, math.sin(t * 4)) ^ 3
			shake = CFrame.new(0, hop * 0.18, 0)
		end
		local wobble = pivot * shake * pivot:Inverse()
		-- Klappe: springt immer wieder kurz auf (Scharnier an der Unterkante, öffnet nach vorne)
		-- jede Tür für sich (Doppeltüren leicht versetzt); beim Aufspringen Feuerstoß + Lichtblitz
		local anyOpen = false
		for index, group in anim.doorGroups do
			local wave = math.max(0, math.sin(t * 3.2 - (index - 1) * 0.5))
			local doorAngle = if cooking then (wave ^ 6) * group.max else 0
			local opening = doorAngle > group.max * 0.55
			if opening and not group.open and #group.burst > 0 then
				group.burst[1]:Emit(14)
				if group.burst[2] then
					group.burst[2]:Emit(4)
				end
			end
			group.open = opening
			anyOpen = anyOpen or opening
			if doorAngle > 0 then
				local hingeCFrame = CFrame.new(group.hinge)
				group.turn = hingeCFrame * CFrame.fromAxisAngle(group.axis, -doorAngle) * hingeCFrame:Inverse()
			else
				group.turn = nil
			end
		end
		-- Knöpfe: beim Kochen auf "an" drehen (mit leichtem Zittern), sonst zurück auf "aus"
		local dt = if anim.lastTime then math.clamp(time - anim.lastTime, 0, 0.1) else 0
		anim.lastTime = time
		-- Knöpfe drehen beim Kochen wild durch (jeder in seinem Tempo, ab und zu Richtungswechsel),
		-- danach drehen sie sich auf dem kürzesten Weg zurück auf "aus"
		for _, spin in anim.knobSpin do
			if cooking then
				local speed = 6 + 4 * math.sin(t * 1.7 + spin.phase)
				-- alle paar Sekunden Richtungswechsel
				local flip = if math.sin(t * 0.55 + spin.phase * 2) >= 0 then 1 else -1
				spin.angle = (spin.angle + spin.direction * flip * speed * dt) % (math.pi * 2)
			else
				local back = if spin.angle > math.pi then spin.angle - math.pi * 2 else spin.angle
				spin.angle = (back - back * math.min(1, dt * 5)) % (math.pi * 2)
			end
		end
		-- Frittierkorb: alle ~3 s eintauchen, kurz drinbleiben, wieder hochziehen und abtropfen lassen
		local dipTarget = 0
		if cooking then
			local cycle = (t * 0.33) % 1
			dipTarget = if cycle < 0.55 then 1 else 0
		end
		anim.basketDip += (dipTarget - anim.basketDip) * math.min(1, dt * 6)
		local basketDown = anim.basketDip > 0.5
		if anim.basketWasDown and not basketDown then
			-- beim Rausziehen spritzt es
			for _, emitter in anim.bubbles do
				if emitter.Name == "OilSpatter" then
					emitter:Emit(12)
				end
			end
		end
		anim.basketWasDown = basketDown
		local basketShake = if basketDown then 0 else math.sin(t * 30) * 0.03 * (1 - anim.basketDip)
		local basketOffset = Vector3.new(0, -0.7 * anim.basketDip + basketShake, 0)
		local oilBob = if cooking then math.sin(t * 11) * 0.03 + math.sin(t * 7.3) * 0.02 else 0
		-- Wok/Pfanne: alle ~1,7 s hochwerfen und kippen (Essen in der Pfanne fliegt etwas höher)
		local tossLift, tossTilt = 0, 0
		if cooking then
			local cycle = (t * 0.6) % 1
			if cycle < 0.3 then
				local k = math.sin(cycle / 0.3 * math.pi)
				tossLift = k * 0.45
				tossTilt = k * math.rad(14)
			end
		end
		local tossAxis = pivot.RightVector
		for _, entry in anim.parts do
			local target = entry.cframe
			if table.find(anim.baskets, entry) then
				target = target + basketOffset
			elseif oilBob ~= 0 and (table.find(anim.oils, entry) or table.find(anim.liquids, entry)) then
				target = target + Vector3.new(0, oilBob, 0)
			elseif tossLift > 0 and table.find(anim.pans, entry) then
				local isFood = nameHas(entry.part, { "essen", "food" })
				local center = target.Position
				target = CFrame.new(center) * CFrame.fromAxisAngle(tossAxis, tossTilt) * CFrame.new(-center) * target
				target = target + Vector3.new(0, tossLift * (if isFood then 1.8 else 1), 0)
			end
			local group = anim.doorOf[entry]
			if group and group.turn then
				target = group.turn * target
			end
			local knobAxis = anim.knobs[entry]
			local spin = anim.knobSpin[entry]
			local knobTurn = if spin then spin.angle else 0
			if knobAxis and math.abs(knobTurn) > 0.001 then
				-- im Uhrzeigersinn, wenn man von außen auf den Knopf schaut
				target = CFrame.new(target.Position) * CFrame.fromAxisAngle(knobAxis, -knobTurn) * CFrame.new(-target.Position) * target
			end
			entry.part.CFrame = wobble * target
		end
		-- Licht und Glühen
		local flicker = 0.75 + 0.25 * math.sin(t * 13) * math.sin(t * 7.3 + 2)
		if anim.light then
			anim.light.Brightness = if cooking then 2.2 * flicker + (if anyOpen then 2.5 else 0) else 0.6
			anim.light.Color = if cooking then anim.fire else anim.fire:Lerp(WHITE, 0.6)
		end
		for _, entry in anim.windows do
			entry.part.Material = if cooking then Enum.Material.Neon else entry.material
			entry.part.Color = if cooking then anim.fire:Lerp(WHITE, (flicker - 0.5) * 0.6) else entry.color
		end
		for _, entry in anim.glows do
			entry.part.Color = if cooking then entry.color:Lerp(WHITE, (flicker - 0.5) * 0.5) else entry.color
		end
		-- Herdplatten: rot-orange glühen und Flammen beim Kochen
		for _, entry in anim.burners do
			entry.part.Material = if cooking then Enum.Material.Neon else entry.material
			entry.part.Color = if cooking then Color3.fromRGB(255, 70, 30):Lerp(Color3.fromRGB(255, 170, 60), flicker - 0.5) else entry.color
		end
		for _, flame in anim.flames do
			flame.Enabled = cooking
		end
		-- Öl: blubbert und schimmert golden
		for _, emitter in anim.bubbles do
			emitter.Enabled = cooking
		end
		for _, entry in anim.oils do
			entry.part.Color = if cooking then entry.color:Lerp(Color3.fromRGB(255, 220, 120), 0.25 + (flicker - 0.5) * 0.3) else entry.color
		end
		for _, smoke in anim.smokes do
			smoke.Enabled = cooking
		end
	end
end

local function updateStoveOverlay(overlay: Overlay)
	local status = stoveStatus(overlay.model)
	if not status then
		return
	end
	local state = status.state
	-- trägt der Koch das Essen gerade zur Theke, verschwindet die Anzeige über dem Herd
	overlay.gui.Enabled = state ~= "Idle" and overlay.model:GetAttribute("Carrying") ~= true
	if state ~= overlay.lastState then
		overlay.lastState = state
		setStoveAnimState(overlay.model, state)
		setEmitter(overlay, if state == "Cooking" then "Steam" elseif state == "Ready" then "Sparkle" elseif state == "Burnt" then "Smoke" else nil)
		-- Fertig: Anzeige wird grün und größer, damit man es auch von weitem sieht
		local panel = overlay.gui:FindFirstChildWhichIsA("Frame")
		if panel then
			panel.BackgroundColor3 = if state == "Ready" then Color3.fromRGB(190, 245, 170)
				elseif state == "Burnt" then Color3.fromRGB(255, 200, 190)
				else Theme.Colors.Panel
		end
		overlay.gui.Size = if state == "Ready" then UDim2.new(5.6, 0, 1.75, 0) else UDim2.new(4.5, 0, 1.4, 0)
		if state == "Ready" and panel then
			C.bump(panel, 0.3)
		end
	end
	if state == "Idle" then
		return
	end
	local recipe = status.recipe
	setDish(overlay, recipe)
	overlay.bar.Visible = state ~= "Burnt"
	if state == "Cooking" then
		overlay.text.Text = NumberFormat.Duration(status.remaining)
		overlay.text.TextColor3 = Theme.Colors.Text
		overlay.fill.BackgroundColor3 = Theme.Colors.Primary
		overlay.setBar(status.progress)
	elseif state == "Paused" then
		overlay.text.Text = "⏸ " .. NumberFormat.Duration(status.remaining)
		overlay.text.TextColor3 = Theme.Colors.TextMuted
		overlay.fill.BackgroundColor3 = Theme.Colors.Neutral
		overlay.setBar(status.progress)
	elseif state == "Ready" then
		-- alle 2 Sekunden kurz hüpfen, solange das Essen wartet
		local panel = overlay.gui:FindFirstChildWhichIsA("Frame")
		if panel and math.floor(os.clock() * 4) % 8 == 0 then
			C.bump(panel, 0.15)
		end
		local params = status.params :: CookingUtil.Params
		local ratio = status.freshRemaining / math.max(1, params.freshTime)
		overlay.text.Text = "✔ Fertig!"
		overlay.text.TextColor3 = Theme.Colors.Positive
		overlay.fill.BackgroundColor3 = Theme.Colors.Zombie:Lerp(Theme.Colors.Danger, 1 - ratio)
		overlay.setBar(ratio)
	else
		overlay.text.Text = "🔥 Verbrannt"
		overlay.text.TextColor3 = Theme.Colors.Danger
	end
end

local function updateCounterOverlay(overlay: Overlay)
	local counters = DataController:Get("counters") or {}
	local counter = counters[overlay.model.Name]
	for index, sprite in overlay.slots or {} do
		local entry = CounterUtil.GetSlot(counter, tostring(index))
		local recipe = entry and Recipes.List[entry.recipeId]
		sprite.gui.Enabled = recipe ~= nil
		local id = if recipe then recipe.id else nil
		if sprite.recipeId ~= id then
			sprite.recipeId = id
			C.clear(sprite.icon)
			if recipe then
				C.dish(recipe, { Parent = sprite.icon })
			end
		end
		if recipe and entry then
			local text = ("×%d"):format(entry.portions)
			if sprite.countLabel.Text ~= text then
				sprite.countLabel.Text = text
				C.bump(sprite.countLabel.Parent :: GuiObject, 0.2)
			end
		end
	end
end

local pendingTrack: { [Instance]: boolean } = {}
local function trackObject(model: Instance)
	if not model:IsA("Model") or overlays[model] then
		return
	end
	local _, item = objectInfo(model)
	if not item or (item.objectType ~= "Stove" and item.objectType ~= "Counter") then
		return
	end
	-- Große eigene Modelle kommen beim Client manchmal in Teilen an: erst warten,
	-- bis die Grundplatte (PrimaryPart) da ist, sonst fehlen Anzeige und Effekte dauerhaft
	if not model.PrimaryPart then
		if pendingTrack[model] then
			return
		end
		pendingTrack[model] = true
		task.spawn(function()
			local started = os.clock()
			while model.Parent and not model.PrimaryPart and os.clock() - started < 30 do
				task.wait(0.25)
			end
			pendingTrack[model] = nil
			if model.Parent and model.PrimaryPart then
				trackObject(model)
			end
		end)
		return
	end
	local overlay = if item.objectType == "Counter" then createCounterSprite(model) else createOverlay(model)
	if overlay then
		overlays[model] = overlay
		model.AncestryChanged:Connect(function()
			if not model:IsDescendantOf(Workspace) then
				overlay.gui:Destroy()
				for _, sprite in overlay.slots or {} do
					sprite.attachment:Destroy()
				end
				if overlay.emitter then
					overlay.emitter:Destroy()
				end
				overlays[model] = nil
			end
		end)
	end
end

-- Der Server baut das Café bei Erweiterungen/Boden-/Wandwechsel komplett neu (neuer
-- "Objects"-Ordner). Deshalb regelmäßig prüfen, ob sich der Ordner geändert hat, und dann
-- alle Herde/Theken neu erfassen – sonst fehlen danach Zeitbalken und "Fertig"-Anzeige.
local watchedFolder: Instance? = nil
local watchConnection: RBXScriptConnection? = nil
local function watchObjects()
	local objects = getObjectsFolder()
	if objects == watchedFolder then
		if objects then
			-- verpasste Objekte nachholen (z. B. spät gestreamt)
			for _, child in objects:GetChildren() do
				if not overlays[child :: any] then
					trackObject(child)
				end
			end
		end
		return
	end
	watchedFolder = objects
	if watchConnection then
		watchConnection:Disconnect()
		watchConnection = nil
	end
	if not objects then
		return
	end
	for _, child in objects:GetChildren() do
		trackObject(child)
	end
	watchConnection = objects.ChildAdded:Connect(function(child)
		task.defer(trackObject, child)
	end)
end

---------------------------------------------------------------------
-- Auswahl: Tippen, Aktionen, Infos
---------------------------------------------------------------------
local function onTap(model: Model): boolean
	if not isOwnObject(model) then
		return false
	end
	local _, item = objectInfo(model)
	if not item then
		return false
	end
	if item.objectType == "Stove" then
		local status = stoveStatus(model)
		if not status then
			return false
		end
		if status.state == "Idle" then
			CookingController:OpenCookbook(model.Name)
			return true
		elseif status.state == "Ready" or status.state == "Burnt" then
			Request.Toast("CollectDish", model.Name)
			return true
		end
	elseif item.objectType == "Fridge" then
		CookingController:OpenFridge()
		return true
	end
	return false
end

local function actionsFor(model: Model): { any }?
	if not isOwnObject(model) then
		return nil
	end
	local _, item = objectInfo(model)
	if not item then
		return nil
	end
	local uid = model.Name
	if item.objectType == "Stove" then
		local status = stoveStatus(model)
		if not status then
			return nil
		end
		local actions = {}
		if status.state == "Idle" then
			table.insert(actions, { label = "🍳 Kochen", color = Theme.Colors.Zombie, callback = function()
				SelectionController:Clear()
				CookingController:OpenCookbook(uid)
			end })
			local stove = (DataController:Get("stoves") or {})[uid]
			local nextUpgrade = Stoves.Upgrades[((stove and stove.upgrade) or 0) + 1]
			if nextUpgrade then
				table.insert(actions, { label = ("⬆ Upgrade 🧪%d"):format(nextUpgrade.toxin), color = Theme.MenuColors.Raids, callback = function()
					UIController:Confirm(
						("Herd für %d Toxin aufwerten?\nSchneller, +%d Portionen, Gerichte bleiben länger frisch."):format(nextUpgrade.toxin, nextUpgrade.bonusPortions),
						function()
							Request.Toast("UpgradeStove", uid)
						end,
						"Aufwerten"
					)
				end })
			end
		elseif status.state == "Cooking" then
			table.insert(actions, { label = "⏸ Pause", color = Theme.Colors.Neutral, callback = function()
				Request.Toast("PauseCooking", uid)
			end })
		elseif status.state == "Paused" then
			table.insert(actions, { label = "▶ Weiter", color = Theme.Colors.Zombie, callback = function()
				Request.Toast("ResumeCooking", uid)
			end })
		elseif status.state == "Ready" then
			table.insert(actions, { label = "✔ Abholen", color = Theme.Colors.Zombie, callback = function()
				Request.Toast("CollectDish", uid)
			end })
		elseif status.state == "Burnt" then
			table.insert(actions, { label = "🗑 Entsorgen", color = Theme.Colors.Danger, callback = function()
				Request.Toast("CollectDish", uid)
			end })
		end
		if status.state == "Cooking" or status.state == "Paused" then
			table.insert(actions, { label = "✖ Abbrechen", color = Theme.Colors.Danger, callback = function()
				UIController:Confirm("Kochen abbrechen? Die Zutaten sind dann weg.", function()
					Request.Toast("CancelCooking", uid)
				end, "Abbrechen")
			end })
		end
		return actions
	elseif item.objectType == "Counter" then
		local counter = (DataController:Get("counters") or {})[uid]
		local itemId = model:GetAttribute("ItemId") or ""
		local slotCount = CounterUtil.SlotCount(itemId)
		local slotNames = if slotCount == 2 then { "links", "rechts" } else {}
		local actions = {}
		for index = 1, slotCount do
			local slot = tostring(index)
			local entry = CounterUtil.GetSlot(counter, slot)
			local recipe = entry and Recipes.List[entry.recipeId]
			if recipe then
				local where = slotNames[index] or ("Platz " .. slot)
				table.insert(actions, { label = ("🗑 %s %s"):format(recipe.icon, where), color = Theme.Colors.Danger, callback = function()
					UIController:Confirm(("%s (%s) von der Theke wegwerfen?"):format(recipe.name, where), function()
						Request.Toast("DiscardCounter", uid, slot)
					end, "Wegwerfen")
				end })
			end
		end
		if #actions > 0 then
			return actions
		end
	elseif item.objectType == "Fridge" then
		return { { label = "🧊 Öffnen", color = Theme.MenuColors.Build, callback = function()
			SelectionController:Clear()
			CookingController:OpenFridge()
		end } }
	end
	return nil
end

local function infoFor(model: Model): string?
	if not isOwnObject(model) then
		return nil
	end
	local _, item = objectInfo(model)
	if not item then
		return nil
	end
	if item.objectType == "Stove" then
		local status = stoveStatus(model)
		local stove = (DataController:Get("stoves") or {})[model.Name]
		local upgrade = if stove then stove.upgrade or 0 else 0
		local stoveType = Stoves.Types[item.stoveType or "Basic"]
		local prefix = ("%s · Stufe %d/%d"):format(if stoveType then stoveType.name else "Herd", upgrade, Stoves.MaxUpgradeLevel)
		if not status or status.state == "Idle" then
			return prefix .. " · Bereit zum Kochen"
		elseif status.state == "Cooking" then
			return ("%s · Kocht %s, noch %s"):format(prefix, status.recipe.name, NumberFormat.Duration(status.remaining))
		elseif status.state == "Paused" then
			return ("%s · %s pausiert"):format(prefix, status.recipe.name)
		elseif status.state == "Ready" then
			return ("%s · Fertig! Verbrennt in %s"):format(prefix, NumberFormat.Duration(status.freshRemaining))
		end
		return prefix .. " · Verbrannt!"
	elseif item.objectType == "Counter" then
		local counter = (DataController:Get("counters") or {})[model.Name]
		local itemId = model:GetAttribute("ItemId") or ""
		local capacity = CounterUtil.Capacity(itemId, DataController:Get("upgrades"))
		local parts = {}
		for index = 1, CounterUtil.SlotCount(itemId) do
			local entry = CounterUtil.GetSlot(counter, tostring(index))
			local recipe = entry and Recipes.List[entry.recipeId]
			if recipe and entry then
				table.insert(parts, ("%s %s %d/%d"):format(recipe.icon, recipe.name, entry.portions, capacity))
			else
				table.insert(parts, "frei")
			end
		end
		return ("Theke (max. %d pro Platz): %s"):format(capacity, table.concat(parts, " · "))
	elseif item.objectType == "Fridge" then
		local count = 0
		for _, amount in DataController:Get("fridge") or {} do
			count += amount
		end
		return ("%d Gerichte gelagert"):format(count)
	end
	return nil
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
-- Herd-Animation (Wackeln, Türen, Flammen …) für Herde außerhalb des Cafés, z. B. im Event-Raum.
-- state: "Cooking" | "Ready" | "Idle"
function CookingController:SetStoveAnimState(model: Model, state: string)
	setStoveAnimState(model, state)
end

function CookingController:Init()
	buildCookbook()
	buildFridge()
end

function CookingController:Start()
	UIController:RegisterMenuHandler("Cookbook", function()
		CookingController:OpenCookbook(nil)
	end)
	SelectionController:RegisterTapHandler(onTap)
	SelectionController:RegisterActionProvider(actionsFor)
	SelectionController:RegisterInfoProvider(infoFor)

	DataController.Changed:Connect(function(key: string)
		if key == "stoves" or key == "counters" or key == "fridge" or key == "unlockedRecipes" or key == "recipeLevels" or key == "upgrades" or key == "level" or key == "ingredients" then
			-- Kochbuch nicht bei jeder Cash-/Theken-Änderung neu bauen (sonst gehen Klicks verloren)
			if key == "unlockedRecipes" or key == "recipeLevels" or key == "upgrades" or key == "level" or key == "ingredients" then
				refreshCookbook()
			end
			if key == "fridge" then
				refreshFridge()
			end
			local selected = SelectionController:GetSelected()
			if selected and (key == "stoves" or key == "counters" or key == "fridge") and isOwnObject(selected) then
				SelectionController:Refresh()
			end
		end
	end)

	CameraController:OnPlotReady(function()
		watchObjects()
	end)
	RunService.RenderStepped:Connect(function()
		local ok, err = pcall(stepStoveAnims, os.clock())
		if not ok then
			-- einmal melden und Animationen zurücksetzen (sonst kommt der Fehler jedes Bild)
			warn("[Kochen] Herd-Animation: " .. tostring(err))
			for _, anim in stoveAnims do
				pcall(resetAnim, anim)
			end
			table.clear(stoveAnims)
		end
	end)

	-- Anzeigen aktualisieren
	task.spawn(function()
		local sinceWatch = 0
		while true do
			task.wait(0.25)
			sinceWatch += 1
			if sinceWatch >= 4 then
				sinceWatch = 0
				watchObjects()
			end
			for _, overlay in overlays do
				local _, item = objectInfo(overlay.model)
				-- Fehler bei einem Objekt (z. B. ungewöhnliches Modell) dürfen die anderen nicht stoppen
				local ok, err = pcall(function()
					if item and item.objectType == "Stove" then
						updateStoveOverlay(overlay)
					elseif item then
						updateCounterOverlay(overlay)
					end
				end)
				if not ok then
					warn(("[Kochen] Anzeige für %s: %s"):format(overlay.model.Name, tostring(err)))
				end
			end
		end
	end)
end

return CookingController
