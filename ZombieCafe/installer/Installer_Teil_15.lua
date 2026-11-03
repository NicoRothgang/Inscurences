--[[
	Zombie-Café – Installer Teil 15 von 17
	Erzeugt von tools/build_installer.py – nicht von Hand bearbeiten.

	So geht's:
	  1. Roblox Studio: Reiter "Ansicht" (View) -> "Befehlsleiste" (Command Bar) einblenden
	  2. Den GESAMTEN Inhalt dieser Datei in die Befehlsleiste einfügen und Enter drücken
	  3. Im Output erscheint "[Installer] Teil 15/17 fertig"
	  4. Mit dem nächsten Teil weitermachen (Reihenfolge ist egal, aber alle Teile ausführen)

	Bestehende Skripte gleichen Namens werden ÜBERSCHRIEBEN.
	Enthaltene Skripte: ShopController, SimController, SocialController
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")
local _, recording = pcall(function()
	return ChangeHistoryService:TryBeginRecording("ZombieCafe Installer Teil 15")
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

install("StarterPlayer", {"StarterPlayerScripts", "Controllers"}, "ShopController", "ModuleScript", [=[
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
]=])

install("StarterPlayer", {"StarterPlayerScripts", "Controllers"}, "SimController", "ModuleScript", [=[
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
]=])

install("StarterPlayer", {"StarterPlayerScripts", "Controllers"}, "SocialController", "ModuleScript", [=[
--!strict
--[[
	SocialController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/SocialController

	Fenster "🏆 Rangliste" (Knopf oben links):
	  Dieser Server – alle Spieler hier, mit "Besuchen"
	  Weltweit      – globale Bestenliste (nur im veröffentlichten Spiel)
	Besuchen: Die Kamera fliegt zum Café des anderen Spielers. Unten erscheint eine Leiste
	mit ❤️ Like und 🏠 Zurück. Im fremden Café kann man nichts verändern, aber helfen:
	Wartende Gäste antippen = mehr Geduld für den Gast, Trinkgeld für den Helfer (HelpCustomer).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local NumberFormat = require(Shared:WaitForChild("Util"):WaitForChild("NumberFormat") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local Window = require(UIFolder:WaitForChild("Window") :: ModuleScript)
local Request = require(UIFolder:WaitForChild("Request") :: ModuleScript)
local CameraController = require(script.Parent:WaitForChild("CameraController") :: ModuleScript)
local UIController = require(script.Parent:WaitForChild("UIController") :: ModuleScript)
local SelectionController = require(script.Parent:WaitForChild("SelectionController") :: ModuleScript)
local MultiplayerController = require(script.Parent:WaitForChild("MultiplayerController") :: ModuleScript)
local EffectsController = require(script.Parent:WaitForChild("EffectsController") :: ModuleScript)
local CrewController = require(script.Parent:WaitForChild("CrewController") :: ModuleScript)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

local SocialController = {}

local BOARD_COLOR = Color3.fromRGB(240, 180, 40)

local window: any
local list: ScrollingFrame
local tabButtons: { [string]: TextButton } = {}
local currentTab = "friends" -- Freunde zuerst: von dort aus besucht man am häufigsten
local lastBoard: any = nil

local visitBar: Frame
local visitTitle: TextLabel
local visitingUserId: number? = nil

---------------------------------------------------------------------
-- Besuchen
---------------------------------------------------------------------
local function findPlot(userId: number): Model?
	local plots = Workspace:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	for _, plot in plots:GetChildren() do
		if plot:IsA("Model") and plot:GetAttribute("OwnerUserId") == userId then
			return plot
		end
	end
	return nil
end

function SocialController:StopVisit()
	if not visitingUserId then
		return
	end
	visitingUserId = nil
	visitBar.Visible = false
	CameraController:ClearOverride()
	UIController:SetBottomBarVisible(true)
	UIController:SetSideBarVisible(true)
end

function SocialController:Visit(userId: number, name: string)
	local plot = findPlot(userId)
	if not plot then
		UIController:ShowToast("Dieses Café ist gerade nicht erreichbar", "warning")
		return
	end
	local minBounds = plot:GetAttribute("CameraBoundsMin")
	local maxBounds = plot:GetAttribute("CameraBoundsMax")
	local focus = plot:GetAttribute("CameraFocus")
	if typeof(minBounds) ~= "Vector3" or typeof(maxBounds) ~= "Vector3" or typeof(focus) ~= "Vector3" then
		return
	end
	window:Close()
	SelectionController:Clear()
	visitingUserId = userId
	CameraController:SetOverride(focus, (maxBounds - minBounds) / 2, nil)
	UIController:SetBottomBarVisible(false)
	UIController:SetSideBarVisible(false)
	visitTitle.Text = ("🏠 Café von %s\n🤝 Wartende Gäste antippen = helfen"):format(name)
	visitBar.Visible = true
	C.popIn(visitBar)
end

local function buildVisitBar()
	local gui = C.new("ScreenGui", {
		Name = "VisitBar",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 5,
		Parent = playerGui,
	})
	visitBar = C.panel({
		Name = "Bar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.fromScale(0.62, 0.13),
		Visible = false,
		Parent = gui,
	}, 0.3)
	C.sizeLimit(Vector2.new(620, 86)).Parent = visitBar
	visitTitle = C.label({
		Name = "Title",
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.5, 0.6),
		Position = UDim2.fromScale(0.04, 0.2),
		Parent = visitBar,
	}, { maxTextSize = 26 })
	C.button({
		Name = "Like",
		Text = "❤️ Like",
		Color = Theme.Colors.Danger,
		Size = UDim2.fromScale(0.2, 0.7),
		Position = UDim2.fromScale(0.55, 0.15),
		Parent = visitBar,
		OnClick = function()
			local target = visitingUserId
			if target then
				Request.Toast("LikeCafe", target)
			end
		end,
	})
	C.button({
		Name = "Back",
		Text = "🏠 Zurück",
		Color = Theme.Colors.Positive,
		Size = UDim2.fromScale(0.2, 0.7),
		Position = UDim2.fromScale(0.77, 0.15),
		Parent = visitBar,
		OnClick = function()
			SocialController:StopVisit()
		end,
	})
end

---------------------------------------------------------------------
-- Rangliste
---------------------------------------------------------------------
local function boardRow(order: number, entry: any, canVisit: boolean)
	local isMe = entry.userId == player.UserId
	local panel = C.panel({
		Name = "Row",
		LayoutOrder = order,
		BackgroundColor3 = if isMe then Color3.fromRGB(255, 236, 170) else Theme.Colors.Panel,
		Size = UDim2.new(1, -12, 0, 56),
		Parent = list,
	}, 0.2)
	local medal = if order == 1 then "🥇" elseif order == 2 then "🥈" elseif order == 3 then "🥉" else ("#%d"):format(order)
	C.label({ Text = medal, Size = UDim2.fromScale(0.1, 0.8), Position = UDim2.fromScale(0.01, 0.1), Parent = panel }, { maxTextSize = 26 })
	C.label({
		Text = entry.name .. (if isMe then " (du)" else "") .. (if entry.crew then ("\n%s"):format(tostring(entry.crew)) else ""),
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.29, 0.7),
		Position = UDim2.fromScale(0.12, 0.15),
		Parent = panel,
	}, { maxTextSize = 22 })
	local parts = { ("⭐ Lv %d"):format(entry.level) }
	if (entry.rebirths or 0) > 0 then
		table.insert(parts, ("♻️ %d"):format(entry.rebirths))
	end
	if entry.likes then
		table.insert(parts, ("❤️ %s"):format(NumberFormat.Compact(entry.likes)))
	end
	C.label({
		Text = table.concat(parts, "   "),
		Font = Theme.BodyFont,
		TextColor3 = Theme.Colors.TextMuted,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.22, 0.6),
		Position = UDim2.fromScale(0.42, 0.2),
		Parent = panel,
	}, { maxTextSize = 18 })
	if canVisit and not isMe then
		-- Geschenk und Tausch (nur Spieler auf diesem Server)
		C.button({
			Text = "🎁",
			Color = Color3.fromRGB(230, 90, 140),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(0.715, 0.5),
			Size = UDim2.fromScale(0.08, 0.75),
			Parent = panel,
			OnClick = function()
				window:Close()
				MultiplayerController:OpenGift(entry.userId, entry.name)
			end,
		})
		C.button({
			Text = "🔄",
			Color = Color3.fromRGB(70, 160, 230),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(0.805, 0.5),
			Size = UDim2.fromScale(0.08, 0.75),
			Parent = panel,
			OnClick = function()
				MultiplayerController:RequestTrade(entry.userId)
			end,
		})
		C.button({
			Text = "👀 Besuchen",
			Color = Theme.MenuColors.Build,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(0.985, 0.5),
			Size = UDim2.fromScale(0.17, 0.75),
			Parent = panel,
			OnClick = function()
				SocialController:Visit(entry.userId, entry.name)
			end,
		})
	end
end

local function info(order: number, text: string)
	C.label({
		Text = text,
		Font = Theme.BodyFont,
		TextColor3 = Theme.Colors.TextMuted,
		TextWrapped = true,
		LayoutOrder = order,
		Size = UDim2.new(1, -12, 0, 44),
		Parent = list,
	}, { maxTextSize = 18 })
end

-- Freunde: online in diesem Spiel (dieser oder anderer Server) – besuchen bzw. hinreisen
local friendsCache: { any }? = nil
local friendsError: string? = nil
local function fetchFriends(onDone: () -> ())
	task.spawn(function()
		local ok, result = pcall(function()
			return player:GetFriendsOnline(100)
		end)
		if ok and type(result) == "table" then
			friendsCache = result
			friendsError = nil
		else
			friendsCache = {}
			friendsError = "Freundesliste konnte nicht geladen werden (in Studio normal)."
		end
		onDone()
	end)
end

local function friendRow(order: number, friend: any)
	local userId = friend.VisitorId
	local name = friend.DisplayName or friend.UserName or "?"
	local here = Players:GetPlayerByUserId(userId)
	local inGame = friend.PlaceId == game.PlaceId and type(friend.GameId) == "string"
	local panel = C.panel({ Name = "Friend", LayoutOrder = order, Size = UDim2.new(1, -12, 0, 56), Parent = list }, 0.2)
	C.bold({
		Text = name,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.45, 0.5),
		Position = UDim2.fromScale(0.03, 0.08),
		Parent = panel,
	}, 22, 2.5)
	C.label({
		Text = if here then "🟢 Auf deinem Server" elseif inGame then "🟡 Spielt Zombie-Café (anderer Server)" else "⚪ Online, in einem anderen Spiel",
		TextColor3 = C.NAVY:Lerp(Color3.new(1, 1, 1), 0.25),
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.55, 0.36),
		Position = UDim2.fromScale(0.03, 0.56),
		Parent = panel,
	}, { maxTextSize = 16 })
	if here then
		C.button({
			Text = "👀 Besuchen",
			Color = Theme.MenuColors.Build,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(0.985, 0.5),
			Size = UDim2.fromScale(0.3, 0.75),
			Parent = panel,
			OnClick = function()
				SocialController:Visit(userId, name)
			end,
		})
	elseif inGame then
		C.button({
			Text = "🚀 Hinreisen",
			Color = Theme.Colors.Positive,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(0.985, 0.5),
			Size = UDim2.fromScale(0.3, 0.75),
			Parent = panel,
			OnClick = function()
				UIController:Confirm(("Auf den Server von %s wechseln? Dein Spielstand wird vorher gespeichert."):format(name), function()
					Request.Toast("JoinFriend", userId, friend.GameId)
				end, "Hinreisen")
			end,
		})
	end
end

local function renderFriends()
	local friends = friendsCache
	if not friends then
		info(1, "Lade Freunde …")
		return
	end
	-- zuerst auf diesem Server, dann in diesem Spiel, dann der Rest
	local sorted = table.clone(friends)
	local function rank(friend: any): number
		if Players:GetPlayerByUserId(friend.VisitorId) then
			return 0
		elseif friend.PlaceId == game.PlaceId then
			return 1
		end
		return 2
	end
	table.sort(sorted, function(a, b)
		return rank(a) < rank(b)
	end)
	for order, friend in sorted do
		friendRow(order, friend)
	end
	if #sorted == 0 then
		info(999, friendsError or "Gerade ist keiner deiner Roblox-Freunde online.")
	elseif friendsError then
		info(999, friendsError)
	end
	info(1000, "Tipp: Über „Hinreisen“ kommst du auf den Server deines Freundes. Auf demselben Server kannst du sein Café direkt besuchen und Gästen helfen.")
end

local function render()
	for id, button in tabButtons do
		button.BackgroundColor3 = if id == currentTab then Theme.Colors.Primary else Theme.Colors.Neutral
	end
	C.clear(list)
	if currentTab == "friends" then
		renderFriends()
		return
	end
	local board = lastBoard
	if not board then
		info(1, "Lade Rangliste …")
		return
	end
	if currentTab == "server" then
		for order, entry in board.server or {} do
			boardRow(order, entry, true)
		end
		if #(board.server or {}) <= 1 then
			info(99, "Gerade ist niemand sonst auf diesem Server. Lade Freunde ein, dann könnt ihr euch gegenseitig besuchen!")
		end
	else
		for order, entry in board.global or {} do
			boardRow(order, entry, false)
		end
		if board.globalError then
			info(999, board.globalError)
		end
	end
end

local function fetch()
	task.spawn(function()
		local ok, _, board = Request.Call("GetLeaderboard")
		if ok and type(board) == "table" then
			lastBoard = board
			if window:IsOpen() then
				render()
			end
		end
	end)
end

local function build()
	window = Window.new("Leaderboard", "🏆 Freunde & Rangliste", { color = BOARD_COLOR })
	local tabBar = C.new("Frame", {
		Name = "Tabs",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0.12),
		Parent = window.content,
	}, {
		C.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0.015, 0),
		}),
	})
	for order, tab in { { "friends", "🤝 Freunde" }, { "server", "👥 Server" }, { "global", "🌍 Weltweit" } } do
		tabButtons[tab[1]] = C.button({
			Name = tab[1],
			Text = tab[2],
			Color = Theme.Colors.Neutral,
			Size = UDim2.fromScale(0.235, 1),
			LayoutOrder = order,
			Parent = tabBar,
			OnClick = function()
				currentTab = tab[1]
				render()
				if tab[1] == "friends" then
					fetchFriends(function()
						if window:IsOpen() and currentTab == "friends" then
							render()
						end
					end)
				end
			end,
		})
	end
	-- Crews haben ein eigenes Fenster
	C.button({
		Name = "crew",
		Text = "🏴 Crew",
		Color = Color3.fromRGB(150, 90, 200),
		Size = UDim2.fromScale(0.235, 1),
		LayoutOrder = 4,
		Parent = tabBar,
		OnClick = function()
			window:Close()
			CrewController:Open()
		end,
	})
	list = C.new("ScrollingFrame", {
		Name = "List",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0, 0.15),
		Size = UDim2.fromScale(1, 0.85),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Colors.Outline,
		Parent = window.content,
	}, {
		C.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }),
		C.new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4) }),
	})
end

function SocialController:Open()
	window:Open()
	render()
	fetch()
	if currentTab == "friends" then
		fetchFriends(function()
			if window:IsOpen() and currentTab == "friends" then
				render()
			end
		end)
	end
end

function SocialController:Init()
	build()
	buildVisitBar()
end

-- Beim Besuchen: Tipps im fremden Café abfangen. Wartende Gäste -> helfen, alles andere ignorieren.
local function onVisitTap(model: Model): boolean
	local owner = visitingUserId
	if not owner then
		return false
	end
	if model:GetAttribute("Kind") == "Customer" and model:GetAttribute("OwnerUserId") == owner then
		if model:GetAttribute("State") ~= "Waiting" then
			UIController:ShowToast("Nur wartenden Gästen kann man helfen", "info")
		elseif model:GetAttribute("Helped") == true then
			UIController:ShowToast("Diesem Gast wurde schon geholfen", "info")
		else
			local customerId = model:GetAttribute("CustomerId")
			task.spawn(function()
				local ok, message, extra = Request.Call("HelpCustomer", owner, customerId)
				if message then
					UIController:ShowToast(message, if ok then "success" else "warning")
				end
				if ok and type(extra) == "table" and typeof(extra.position) == "Vector3" then
					EffectsController:Popup(extra.position + Vector3.new(0, 4, 0), "🤝", Theme.Colors.Positive)
				end
			end)
		end
	end
	return true
end

function SocialController:Start()
	SelectionController:RegisterTapHandler(onVisitTap, true)
	UIController:AddSideButton("Leaderboard", "🏆", BOARD_COLOR, 2, function()
		SocialController:Open()
	end)
	-- Besuchtes Café verschwindet (Spieler verlässt das Spiel): zurück nach Hause
	Players.PlayerRemoving:Connect(function(other)
		if visitingUserId == other.UserId then
			SocialController:StopVisit()
			UIController:ShowToast("Der Besitzer hat das Spiel verlassen", "info")
		end
	end)
end

return SocialController
]=])

if type(recording) == "string" then
	pcall(function()
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end)
end
print(("[Installer] Teil 15/17 fertig: %d Skripte installiert, %d Fehler"):format(installed, failed))
