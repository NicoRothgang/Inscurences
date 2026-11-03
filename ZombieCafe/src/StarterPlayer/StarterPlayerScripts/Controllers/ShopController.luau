--!strict
--[[
	ShopController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/ShopController

	Shop-Fenster mit Reitern (Furniture.ShopCategories):
	  - Möbel/Herde: Karte antippen -> Shop schließt, Bau-Vorschau startet (Kauf beim Bestätigen)
	  - Böden/Wände: kaufen (mit Bestätigung) oder bereits gekaufte kostenlos anwenden
	  - Erweitern: nächste Café-Erweiterung kaufen
	Gesperrte Karten zeigen den Grund (Level, Maximalanzahl). Preise in Rot = zu wenig Cash.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local Util = Shared:WaitForChild("Util")
local Furniture = require(Configs:WaitForChild("Furniture") :: ModuleScript)
local Economy = require(Configs:WaitForChild("Economy") :: ModuleScript)
local Upgrades = require(Configs:WaitForChild("Upgrades") :: ModuleScript)
local PlacementUtil = require(Util:WaitForChild("PlacementUtil") :: ModuleScript)
local NumberFormat = require(Util:WaitForChild("NumberFormat") :: ModuleScript)
local Net = require(Shared:WaitForChild("Net") :: ModuleScript)
local ModelFactory = require(Shared:WaitForChild("Models"):WaitForChild("ModelFactory") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local DataController = require(script.Parent:WaitForChild("DataController") :: ModuleScript)
local Window = require(UIFolder:WaitForChild("Window") :: ModuleScript)
local UIController = require(script.Parent:WaitForChild("UIController") :: ModuleScript)
local BuildController = require(script.Parent:WaitForChild("BuildController") :: ModuleScript)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

type CardInfo = {
	icon: string,
	itemId: string?, -- Möbel: 3D-Vorschau des Modells statt Emoji
	title: string,
	subtitle: string,
	priceText: string,
	priceColor: Color3,
	locked: string?,
	highlight: boolean?,
	onClick: () -> (),
}

local ShopController = {}

local isOpen = false
local busy = false
local currentCategory = Furniture.ShopCategories[1].id

local dim: TextButton
local panel: Frame
local cashLabel: TextLabel
local tabBar: Frame
local content: ScrollingFrame
local grid: UIGridLayout
local tabButtons: { [string]: TextButton } = {}

local GRID_PADDING = 10

---------------------------------------------------------------------
-- Hilfsfunktionen
---------------------------------------------------------------------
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

local function priceColor(price: number): Color3
	local cash = DataController:Get("cash") or 0
	return if cash >= price then Theme.Colors.Text else Theme.Colors.Danger
end

-- Zellgröße an die Fensterbreite anpassen (4 Spalten, auf schmalen Bildschirmen 3)
local function updateCellSize()
	local width = content.AbsoluteSize.X - 12 -- Platz für die Scrollleiste
	if width <= 0 then
		return
	end
	local columns = if width > 520 then 4 else 3
	local cellWidth = math.floor((width - GRID_PADDING * (columns - 1)) / columns)
	grid.CellSize = UDim2.fromOffset(cellWidth, math.floor(cellWidth * 1.25))
end

---------------------------------------------------------------------
-- Karten
---------------------------------------------------------------------
local function clearCards()
	for _, child in content:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end
end

-- 3D-Vorschau eines Möbelstücks (dasselbe Modell wie im Café: eigenes aus Assets/Furniture
-- oder der Platzhalter). Leicht von vorne-oben; dreht sich, solange die Maus darüber ist.
local PREVIEW_YAW = math.rad(-30)
local function itemPreview(itemId: string, props: { [string]: any }): (ViewportFrame?, ((boolean) -> ())?)
	local ok, model = pcall(ModelFactory.Create, itemId)
	if not ok or not model then
		return nil, nil
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BaseScript") or descendant:IsA("ModuleScript") or descendant:IsA("ParticleEmitter") or descendant:IsA("Light") or descendant:IsA("BillboardGui") then
			descendant:Destroy()
		end
	end
	local merged: { [string]: any } = {
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(190, 190, 200),
		LightColor = Color3.fromRGB(255, 248, 235),
		LightDirection = Vector3.new(-0.5, -1, 0.7),
	}
	for key, value in props do
		merged[key] = value
	end
	local viewport: ViewportFrame = C.new("ViewportFrame", merged)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 28
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	-- Nur SICHTBARE Teile zählen (unsichtbare Grundplatten/Trefferboxen machten das Bild zu klein
	-- bzw. schoben das Modell aus dem Bild).
	local function visibleBounds(): (Vector3, Vector3)
		local minV = Vector3.new(math.huge, math.huge, math.huge)
		local maxV = -minV
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("BasePart") and descendant.Transparency < 0.95 then
				local half = descendant.Size / 2
				for _, sx in { -1, 1 } do
					for _, sy in { -1, 1 } do
						for _, sz in { -1, 1 } do
							local corner = descendant.CFrame:PointToWorldSpace(Vector3.new(half.X * sx, half.Y * sy, half.Z * sz))
							minV = minV:Min(corner)
							maxV = maxV:Max(corner)
						end
					end
				end
			end
		end
		if minV.X == math.huge then
			local box, boxSize = model:GetBoundingBox()
			return box.Position, boxSize
		end
		return (minV + maxV) / 2, maxV - minV
	end
	local center, size = visibleBounds()
	-- Drehpunkt ausdrücklich auf die Mitte setzen (bei Modellen mit Grundplatte zählt deren PivotOffset)
	local primary = model.PrimaryPart
	if primary then
		primary.PivotOffset = primary.CFrame:ToObjectSpace(CFrame.new(center))
	else
		model.WorldPivot = CFrame.new(center)
	end
	model:PivotTo(CFrame.Angles(0, PREVIEW_YAW, 0))
	-- Kontrolle: sichtbare Mitte muss jetzt im Ursprung liegen, sonst nachschieben
	local check = visibleBounds()
	if check.Magnitude > 0.05 then
		model:TranslateBy(-check)
	end
	-- Kamera leicht von vorne-oben; Abstand so, dass das Modell in Höhe UND Breite ganz hineinpasst
	local elevation = math.rad(18)
	local horizontal = math.sqrt(size.X * size.X + size.Z * size.Z) -- passt auch beim Drehen
	local function fit()
		local absolute = viewport.AbsoluteSize
		local aspect = if absolute.Y > 0 then absolute.X / absolute.Y else 1.6
		local vHalf = math.tan(math.rad(camera.FieldOfView / 2))
		local hHalf = vHalf * aspect
		local needV = (size.Y / 2) * math.cos(elevation) + (horizontal / 2) * math.sin(elevation)
		local needH = horizontal / 2
		-- knapp eingepasst (größer); Blickpunkt etwas über der Mitte -> Modell sitzt tiefer im Bild
		local distance = math.max(needV / vHalf, needH / hHalf) * 0.92 + horizontal * 0.08
		local target = Vector3.zero
		camera.CFrame = CFrame.lookAt(target + Vector3.new(0, math.sin(elevation) * distance, -math.cos(elevation) * distance), target)
	end
	fit()
	viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	model.Parent = world

	local spin: RBXScriptConnection? = nil
	local function setSpinning(active: boolean)
		if active and not spin then
			spin = RunService.RenderStepped:Connect(function(dt: number)
				if not viewport.Parent then
					if spin then
						spin:Disconnect()
						spin = nil
					end
					return
				end
				-- um die senkrechte Achse durch den Ursprung (= sichtbare Mitte) drehen
				model:PivotTo(CFrame.Angles(0, dt * 1.4, 0) * model:GetPivot())
			end)
		elseif not active and spin then
			spin:Disconnect()
			spin = nil
		end
	end
	return viewport, setSpinning
end

local function makeCard(order: number, info: CardInfo)
	local card: TextButton = C.new("TextButton", {
		Name = "Card" .. order,
		Text = "",
		AutoButtonColor = false,
		BorderSizePixel = 0,
		LayoutOrder = order,
	})
	C.styleTile(card, if info.highlight then Theme.Colors.Zombie else Theme.MenuColors.Shop, info.highlight, 0.23)
	local preview, setSpinning = nil, nil
	if info.itemId then
		preview, setSpinning = itemPreview(info.itemId, {
			Name = "Icon",
			-- groß: darf hinter den Namen reichen (Schrift liegt darüber)
			Size = UDim2.fromScale(1.0, 0.56),
			Position = UDim2.fromScale(0, 0.0),
			ZIndex = 1,
			Parent = card,
		})
	end
	if preview and setSpinning then
		card.MouseEnter:Connect(function()
			setSpinning(true)
		end)
		card.MouseLeave:Connect(function()
			setSpinning(false)
		end)
	else
		local icon = C.icon(info.icon, {
			Name = "Icon",
			Size = UDim2.fromScale(0.74, 0.36),
			Position = UDim2.fromScale(0.13, 0.05),
			ZIndex = 2,
			Parent = card,
		}, { maxTextSize = 64, imageScale = 1.1 })
		C.hoverWiggle(card, icon)
	end
	C.bold({
		Name = "Title",
		Text = info.title,
		Size = UDim2.fromScale(0.92, 0.14),
		Position = UDim2.fromScale(0.04, 0.43),
		ZIndex = 2,
		Parent = card,
	}, 24)
	C.label({
		Name = "Subtitle",
		Text = info.subtitle,
		Font = Theme.BodyFont,
		TextColor3 = C.NAVY:Lerp(Color3.new(1, 1, 1), 0.2),
		Size = UDim2.fromScale(0.9, 0.1),
		Position = UDim2.fromScale(0.05, 0.59),
		ZIndex = 2,
		Parent = card,
	}, { maxTextSize = 16 })

	local priceBar = C.new("Frame", {
		Name = "PriceBar",
		BackgroundColor3 = Theme.MenuColors.Shop:Lerp(C.NAVY, 0.25),
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0.86, 0.17),
		Position = UDim2.fromScale(0.07, 0.76),
		ZIndex = 2,
		Parent = card,
	}, {
		C.corner(0.5),
		C.new("UIStroke", { Color = C.NAVY, Thickness = 2.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }),
		C.gradient({ { 0, 1 }, { 0.5, 0.92 }, { 1, 0.75 } }),
	})
	C.bold({
		Name = "Price",
		Text = info.priceText,
		TextColor3 = if info.priceColor == Theme.Colors.Danger then Color3.fromRGB(255, 140, 130) else Color3.new(1, 1, 1),
		Size = UDim2.fromScale(0.9, 0.78),
		Position = UDim2.fromScale(0.05, 0.11),
		ZIndex = 3,
		Parent = priceBar,
	}, 22, 2)

	if info.locked then
		local overlay = C.new("Frame", {
			Name = "Locked",
			BackgroundColor3 = Color3.fromRGB(40, 30, 30),
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 5,
			Parent = card,
		}, { C.corner(0.12) })
		C.label({
			Name = "Reason",
			Text = "🔒\n" .. info.locked,
			TextColor3 = Theme.Colors.TextOnColor,
			Size = UDim2.fromScale(0.9, 0.5),
			Position = UDim2.fromScale(0.05, 0.25),
			ZIndex = 6,
			Parent = overlay,
		}, { maxTextSize = 24, outline = true })
	end

	card.Activated:Connect(function()
		C.bump(card, 0.06)
		info.onClick()
	end)
	card.Parent = content
end

---------------------------------------------------------------------
-- Inhalte je Reiter
---------------------------------------------------------------------
local function showItems(category: string)
	local plot = DataController:Get("plot")
	local level = DataController:Get("level") or 1
	if not plot then
		return
	end
	for order, item in Furniture.GetItemsInCategory(category) do
		local locked = PlacementUtil.GetItemLockReason(plot, level, item.id, function(key: string): boolean
			return Players.LocalPlayer:GetAttribute("Pass_" .. key) == true
		end)
		local sizeText = ("%d×%d Feld%s"):format(item.sizeX, item.sizeZ, if item.sizeX * item.sizeZ > 1 then "er" else "")
		makeCard(order, {
			icon = item.icon,
			itemId = item.id,
			title = item.name,
			subtitle = if item.shopHint then item.shopHint else sizeText,
			priceText = if item.giftOnly
				then ("🎁 %d× im Lager"):format(PlacementUtil.GiftCount(plot, item.id))
				elseif (item.toxinPrice or 0) > 0
				then "🧪 " .. NumberFormat.Compact(item.toxinPrice)
				else "💰 " .. NumberFormat.Compact(item.price),
			priceColor = if item.giftOnly
				then (if PlacementUtil.GiftCount(plot, item.id) > 0 then Theme.Colors.Positive else Theme.Colors.TextMuted)
				elseif (item.toxinPrice or 0) > 0
				then (if (DataController:Get("toxin") or 0) >= item.toxinPrice then Theme.Colors.Text else Theme.Colors.Danger)
				else priceColor(item.price),
			locked = locked,
			onClick = function()
				if locked then
					UIController:ShowToast(locked, "warning")
				elseif (DataController:Get("cash") or 0) < item.price then
					UIController:ShowToast("Nicht genug Cash", "warning")
				elseif (DataController:Get("toxin") or 0) < (item.toxinPrice or 0) then
					UIController:ShowToast("Nicht genug Toxin", "warning")
				else
					ShopController:Close()
					BuildController:StartPlacing(item.id)
				end
			end,
		})
	end
end

local function showStyles(kind: string)
	local plot = DataController:Get("plot")
	local level = DataController:Get("level") or 1
	if not plot then
		return
	end
	local activeId = if kind == "floor" then plot.floorStyle else plot.wallStyle
	for order, style in Furniture.GetStylesSorted(kind) do
		local owned = plot.ownedStyles[style.id] == true
		local isActive = activeId == style.id
		local locked = if not owned and level < style.level then ("Ab Level %d"):format(style.level) else nil
		local priceText: string
		local color: Color3
		if isActive then
			priceText, color = "✔ Aktiv", Theme.Colors.Positive
		elseif owned then
			priceText, color = "Anwenden", Theme.Colors.Text
		else
			priceText, color = "💰 " .. NumberFormat.Compact(style.price), priceColor(style.price)
		end
		makeCard(order, {
			icon = style.icon,
			title = style.name,
			subtitle = if kind == "floor" then "Bodenbelag" else "Wandfarbe",
			priceText = priceText,
			priceColor = color,
			locked = locked,
			highlight = isActive,
			onClick = function()
				if locked then
					UIController:ShowToast(locked, "warning")
					return
				end
				if isActive then
					UIController:ShowToast("Dieser Stil ist schon aktiv", "info")
					return
				end
				local function buy()
					if busy then
						return
					end
					busy = true
					local ok, message = invoke("BuyStyle", kind, style.id)
					busy = false
					UIController:ShowToast(message or (if ok then "Erledigt" else "Fehlgeschlagen"), if ok then "success" else "error")
				end
				if owned then
					buy()
				else
					UIController:Confirm(("%s für %s Cash kaufen?"):format(style.name, NumberFormat.Compact(style.price)), buy, "Kaufen")
				end
			end,
		})
	end
end

local function showExpansions()
	local plot = DataController:Get("plot")
	local level = DataController:Get("level") or 1
	if not plot then
		return
	end
	local _, nextIndex = Economy.GetNextExpansion(plot.sizeX, plot.sizeZ)
	for order, expansion in Economy.Expansions do
		local done = plot.sizeX >= expansion.sizeX and plot.sizeZ >= expansion.sizeZ
		local isNext = order == nextIndex
		local locked: string? = nil
		if not done and not isNext then
			locked = "Erst die vorige\nErweiterung"
		elseif isNext and level < expansion.level then
			locked = ("Ab Level %d"):format(expansion.level)
		end
		makeCard(order, {
			icon = "📐",
			title = ("%d × %d"):format(expansion.sizeX, expansion.sizeZ),
			subtitle = "Café-Größe",
			priceText = if done then "✔ Gekauft" else "💰 " .. NumberFormat.Compact(expansion.cost),
			priceColor = if done then Theme.Colors.Positive else priceColor(expansion.cost),
			locked = locked,
			highlight = done,
			onClick = function()
				if done then
					UIController:ShowToast("Schon gekauft", "info")
				elseif locked then
					UIController:ShowToast((locked:gsub("\n", " ")), "warning")
				else
					UIController:Confirm(
						("Café auf %d×%d Felder erweitern?\nKosten: %s Cash"):format(expansion.sizeX, expansion.sizeZ, NumberFormat.Compact(expansion.cost)),
						function()
							if busy then
								return
							end
							busy = true
							local ok, message = invoke("BuyExpansion")
							busy = false
							UIController:ShowToast(message or (if ok then "Erweitert!" else "Fehlgeschlagen"), if ok then "success" else "error")
						end,
						"Erweitern"
					)
				end
			end,
		})
	end
end

local function showUpgrades()
	local level = DataController:Get("level") or 1
	local owned = DataController:Get("upgrades") or {}
	for order, upgrade in Upgrades.Sorted() do
		local current = Upgrades.GetLevel(owned, upgrade.id)
		local cost, requiredLevel = Upgrades.GetNext(upgrade, current)
		local maxed = cost == nil
		local locked = if not maxed and requiredLevel and level < requiredLevel then ("Ab Level %d"):format(requiredLevel) else nil
		makeCard(order, {
			icon = upgrade.icon,
			title = upgrade.name,
			subtitle = ("Stufe %d/%d · %s"):format(current, upgrade.maxLevel, upgrade.description:format(upgrade.perLevel)),
			priceText = if maxed then "✔ Maximal" else "💰 " .. NumberFormat.Compact(cost :: number),
			priceColor = if maxed then Theme.Colors.Positive else priceColor(cost :: number),
			locked = locked,
			highlight = maxed,
			onClick = function()
				if maxed then
					UIController:ShowToast("Schon auf Höchststufe", "info")
					return
				end
				if locked then
					UIController:ShowToast(locked, "warning")
					return
				end
				UIController:Confirm(
					("%s auf Stufe %d verbessern?\n%s\nKosten: %s Cash"):format(
						upgrade.name,
						current + 1,
						upgrade.description:format(upgrade.perLevel),
						NumberFormat.Compact(cost :: number)
					),
					function()
						if busy then
							return
						end
						busy = true
						local ok, message = invoke("BuyUpgrade", upgrade.id)
						busy = false
						UIController:ShowToast(message or (if ok then "Verbessert!" else "Fehlgeschlagen"), if ok then "success" else "error")
					end,
					"Verbessern"
				)
			end,
		})
	end
	-- Wiedergeburt als letzte Karte
	local rebirths = DataController:Get("rebirths") or 0
	local canRebirth = level >= Economy.RebirthLevel
	makeCard(#Upgrades.Sorted() + 1, {
		icon = "♻️",
		title = "Wiedergeburt",
		subtitle = ("Bisher %d× · jede: +%d %% Einnahmen für immer"):format(rebirths, math.floor(Economy.RebirthIncomeBonus * 100 + 0.5)),
		priceText = if canRebirth then "♻️ Neu anfangen" else ("Ab Level %d"):format(Economy.RebirthLevel),
		priceColor = if canRebirth then Theme.Colors.Positive else Theme.Colors.TextMuted,
		locked = if canRebirth then nil else ("Ab Level %d"):format(Economy.RebirthLevel),
		highlight = canRebirth,
		onClick = function()
			if not canRebirth then
				UIController:ShowToast(("Wiedergeburt ab Level %d"):format(Economy.RebirthLevel), "warning")
				return
			end
			UIController:Confirm(
				("Wiedergeburt?\nLevel, Cash, Rezept-Stufen und Verbesserungen werden zurückgesetzt.\nCafé, Möbel und Zombies bleiben. Dafür: +%d %% Einnahmen für immer und +%d Toxin."):format(
					math.floor(Economy.RebirthIncomeBonus * 100 + 0.5),
					Economy.RebirthToxin
				),
				function()
					if busy then
						return
					end
					busy = true
					local ok, message = invoke("Rebirth")
					busy = false
					UIController:ShowToast(message or (if ok then "Wiedergeboren!" else "Fehlgeschlagen"), if ok then "levelup" else "error")
				end,
				"Wiedergeburt"
			)
		end,
	})
end

local function refresh()
	if not isOpen then
		return
	end
	cashLabel.Text = "💰 " .. NumberFormat.Compact(DataController:Get("cash") or 0)
	for id, button in tabButtons do
		button.BackgroundColor3 = if id == currentCategory then Theme.Colors.Primary else Theme.Colors.Neutral
	end
	clearCards()
	if currentCategory == "Floors" then
		showStyles("floor")
	elseif currentCategory == "Walls" then
		showStyles("wall")
	elseif currentCategory == "Expansion" then
		showExpansions()
	elseif currentCategory == "Upgrades" then
		showUpgrades()
	else
		showItems(currentCategory)
	end
end

---------------------------------------------------------------------
-- Fenster bauen
---------------------------------------------------------------------
local function buildGui()
	local gui = C.new("ScreenGui", {
		Name = "ShopGui",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 5,
	})

	dim = C.new("TextButton", {
		Name = "Dim",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = gui,
	})
	dim.Activated:Connect(function()
		ShopController:Close()
	end)
	local accent = Theme.MenuColors.Shop
	gui:SetAttribute("Accent", accent)

	panel = C.panel({
		Name = "Panel",
		Active = true,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromScale(0.9, 0.82),
		Parent = dim,
	}, 0.05)
	C.sizeLimit(Vector2.new(940, 600)).Parent = panel
	-- gleicher Look wie Window: dunkler Rand, Fläche in der Shop-Farbe
	panel.BackgroundColor3 = Color3.new(1, 1, 1)
	local panelStroke = panel:FindFirstChildOfClass("UIStroke")
	if panelStroke then
		panelStroke.Color = C.NAVY
		panelStroke.Thickness = 4
	end
	local panelGradient = panel:FindFirstChildOfClass("UIGradient")
	if panelGradient then
		panelGradient.Color = ColorSequence.new(Color3.new(1, 1, 1), accent:Lerp(Color3.new(1, 1, 1), 0.7))
	end

	-- Farbige Kopfleiste (wie bei den anderen Fenstern)
	local header = C.new("Frame", {
		Name = "Header",
		BackgroundColor3 = Theme.MenuColors.Shop,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.012, 0.015),
		Size = UDim2.fromScale(0.976, 0.105),
		Parent = panel,
	}, {
		C.corner(0.35),
		C.stroke(C.NAVY, 3),
		C.gradient({ { 0, 1 }, { 0.5, 0.9 }, { 1, 0.75 } }),
	})
	C.bold({
		Name = "Title",
		Text = "🛒 Shop",
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.4, 0.8),
		Position = UDim2.fromScale(0.025, 0.1),
		Parent = header,
	}, 38, 3.5)

	cashLabel = C.bold({
		Name = "Cash",
		Text = "💰 0",
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromScale(0.38, 0.6),
		Position = UDim2.fromScale(0.5, 0.2),
		Parent = header,
	}, 28, 3)

	-- Fläche hinter den Karten mit Muster
	local inset = C.new("Frame", {
		Name = "Inset",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Position = UDim2.fromScale(0.015, 0.33),
		Size = UDim2.fromScale(0.97, 0.655),
		Parent = panel,
	}, {
		C.corner(0.04),
		C.stroke(accent:Lerp(C.NAVY, 0.45), 2.5),
		C.new("UIGradient", {
			Color = ColorSequence.new(accent:Lerp(Color3.new(1, 1, 1), 0.88), accent:Lerp(Color3.new(1, 1, 1), 0.62)),
			Rotation = 90,
		}),
	})
	C.pattern(inset, accent)

	C.button({
		Name = "Close",
		Text = "X",
		Color = Theme.Colors.Danger,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(0.98, 0.022),
		Size = UDim2.fromScale(0.08, 0.09),
		AspectRatio = 1,
		Parent = panel,
		OnClick = function()
			ShopController:Close()
		end,
	})

	tabBar = C.new("Frame", {
		Name = "Tabs",
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.025, 0.13),
		Size = UDim2.fromScale(0.95, 0.19),
		Parent = panel,
	})
	-- Reiter in zwei Zeilen, damit sie auch auf dem Handy groß genug sind
	local tabCount = #Furniture.ShopCategories
	local columns = math.ceil(tabCount / 2)
	C.new("UIGridLayout", {
		CellSize = UDim2.fromScale((1 - 0.008 * (columns - 1)) / columns, 0.47),
		CellPadding = UDim2.fromScale(0.008, 0.06),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = tabBar,
	})
	for order, category in Furniture.ShopCategories do
		tabButtons[category.id] = C.button({
			Name = category.id,
			Emoji = category.icon,
			Text = category.name,
			Color = Theme.Colors.Neutral,
			LayoutOrder = order,
			Parent = tabBar,
			OnClick = function()
				currentCategory = category.id
				content.CanvasPosition = Vector2.zero
				refresh()
			end,
		})
	end

	content = C.new("ScrollingFrame", {
		Name = "Content",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.025, 0.34),
		Size = UDim2.fromScale(0.95, 0.63),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Colors.Outline,
		Parent = panel,
	})
	grid = C.new("UIGridLayout", {
		CellPadding = UDim2.fromOffset(GRID_PADDING, GRID_PADDING),
		CellSize = UDim2.fromOffset(150, 190),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		Parent = content,
	})
	C.new("UIPadding", {
		PaddingTop = UDim.new(0, 6),
		PaddingLeft = UDim.new(0, 4),
		PaddingBottom = UDim.new(0, 6),
		Parent = content,
	})
	content:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateCellSize)

	gui.Parent = playerGui
end

---------------------------------------------------------------------
-- Öffentliche API
---------------------------------------------------------------------
function ShopController:IsOpen(): boolean
	return isOpen
end

function ShopController:Open(category: string?)
	if not DataController:IsLoaded() then
		return
	end
	if category then
		currentCategory = category
	end
	isOpen = true
	UIController:HideContextMenu()
	Window.PushInputLock()
	dim.Visible = true
	C.popIn(panel)
	task.defer(updateCellSize)
	refresh()
end

function ShopController:Close()
	if not isOpen then
		return
	end
	isOpen = false
	Window.PopInputLock()
	C.popOut(panel, function()
		if not isOpen then
			dim.Visible = false
		end
	end)
end

function ShopController:Init()
	buildGui()
end

function ShopController:Start()
	UIController:RegisterMenuHandler("Shop", function()
		if isOpen then
			ShopController:Close()
		else
			ShopController:Open()
		end
	end)
	DataController.Changed:Connect(function(key: string)
		-- Cash/Toxin ändern sich ständig (Gäste zahlen): nur die Anzeige aktualisieren,
		-- sonst würden die Karten neu gebaut und Klicks gingen verloren
		if (key == "cash" or key == "toxin") and isOpen then
			cashLabel.Text = "💰 " .. NumberFormat.Compact(DataController:Get("cash") or 0)
		elseif key == "level" or key == "plot" or key == "upgrades" or key == "rebirths" then
			refresh()
		end
	end)
end

return ShopController
