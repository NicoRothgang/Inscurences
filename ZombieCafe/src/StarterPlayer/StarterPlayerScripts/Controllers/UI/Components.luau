--!strict
--[[
	Components  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/UI/Components

	Wiederverwendbare UI-Bausteine im Cartoon-Stil:
	  new, corner, stroke, padding, aspect, sizeLimit, label, panel, button,
	  popIn, popOut, bump, fadeOutAndDestroy, animatedNumber
	Alle Größen in Scale, damit die UI auf Handy, Tablet und PC gleich aussieht.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent:WaitForChild("Theme") :: ModuleScript)
local UIIcons = require(
	game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Configs"):WaitForChild("UIIcons") :: ModuleScript
)

local C = {}

-- dunkles Blau für dicke Konturen (Pet-Simulator-Look)
C.NAVY = Color3.fromRGB(28, 32, 58)

-- Erzeugt eine Instanz mit Eigenschaften und Kindern. Parent wird zuletzt gesetzt.
function C.new(className: string, props: { [string]: any }?, children: { Instance }?): any
	local instance = Instance.new(className :: any)
	local parent: Instance? = nil
	if props then
		for key, value in props do
			if key == "Parent" then
				parent = value
			else
				(instance :: any)[key] = value
			end
		end
	end
	if children then
		for _, child in children do
			child.Parent = instance
		end
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

-- Senkrechter Verlauf, der die Grundfarbe nach unten abdunkelt.
-- bands = { {Position 0..1, Helligkeit 0..1}, ... }
function C.gradient(bands: { { number } }?): UIGradient
	local points = {}
	for _, band in bands or { { 0, 1 }, { 1, 0.9 } } do
		local value = band[2]
		table.insert(points, ColorSequenceKeypoint.new(band[1], Color3.new(value, value, value)))
	end
	return C.new("UIGradient", { Color = ColorSequence.new(points), Rotation = 90 })
end

-- Hellere Variante einer Farbe
function C.lighten(color: Color3, amount: number): Color3
	return color:Lerp(Color3.new(1, 1, 1), amount)
end

function C.corner(scale: number?): UICorner
	return C.new("UICorner", { CornerRadius = UDim.new(scale or 0.25, 0) })
end

function C.stroke(color: Color3?, thickness: number?, forText: boolean?): UIStroke
	return C.new("UIStroke", {
		Color = color or Theme.Colors.Outline,
		Thickness = thickness or Theme.StrokeThickness,
		ApplyStrokeMode = if forText then Enum.ApplyStrokeMode.Contextual else Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round,
	})
end

function C.padding(scale: number): UIPadding
	local value = UDim.new(scale, 0)
	return C.new("UIPadding", {
		PaddingLeft = value,
		PaddingRight = value,
		PaddingTop = value,
		PaddingBottom = value,
	})
end

function C.aspect(ratio: number, dominantAxis: Enum.DominantAxis?): UIAspectRatioConstraint
	return C.new("UIAspectRatioConstraint", {
		AspectRatio = ratio,
		DominantAxis = dominantAxis or Enum.DominantAxis.Width,
	})
end

function C.sizeLimit(maxSize: Vector2, minSize: Vector2?): UISizeConstraint
	return C.new("UISizeConstraint", {
		MaxSize = maxSize,
		MinSize = minSize or Vector2.zero,
	})
end

export type LabelOptions = {
	maxTextSize: number?,
	outline: boolean?, -- dunkle Kontur (für weiße Schrift auf Farbe)
	imageScale: number?, -- nur C.icon mit eigenem Bild: Vergrößerung gegenüber dem Emoji
	imageRaise: number?, -- nur C.icon mit eigenem Bild: 0 = nach unten wachsen, 0.5 = mittig
	imageKey: string?, -- nur C.icon: eigenes Bild über diesen key statt über das Emoji suchen
}

-- Emoji oder – falls in Assets/UIIcons hinterlegt – eigenes Bild (Configs/UIIcons)
-- Eigene Bilder (Assets/UIIcons) im Vergleich zum Emoji:
local ICON_IMAGE_SCALE = 1.7 -- große Knöpfe mit Schrift (untere Leiste)
local ICON_IMAGE_RAISE = 0.35 -- dort eher nach unten wachsen (Schrift darf überlappen)
local ICON_LABEL_Y = 0.71 -- Höhe der Knopf-Schrift bei eigenem Bild (größer = tiefer)
local ICON_SMALL_SCALE = 1.2 -- Knöpfe nur mit Bild (oben links, Kamera) – mittig
function C.icon(emoji: string, props: { [string]: any }, options: LabelOptions?): GuiObject
	local key = options and options.imageKey
	local image = (if key then UIIcons.ImageForKey(key) else nil) or UIIcons.ImageFor(emoji)
	if not image then
		local labelProps = table.clone(props)
		labelProps.Text = emoji
		return C.label(labelProps, options)
	end
	local merged: { [string]: any } = {
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		Image = image,
		Size = UDim2.fromScale(1, 1),
	}
	for key, value in props do
		if key ~= "TextColor3" and key ~= "Text" and key ~= "Font" then
			merged[key] = value
		end
	end
	-- eigene Bilder etwas größer als das Emoji (sie haben keinen Rand wie Schriftzeichen)
	local size: UDim2 = merged.Size
	local position: UDim2 = merged.Position or UDim2.new()
	local opts = options or {}
	local grow = opts.imageScale or ICON_SMALL_SCALE
	local raise = opts.imageRaise or 0.5
	merged.Size = UDim2.new(size.X.Scale * grow, size.X.Offset, size.Y.Scale * grow, size.Y.Offset)
	merged.Position = UDim2.new(
		position.X.Scale - size.X.Scale * (grow - 1) / 2,
		position.X.Offset,
		position.Y.Scale - size.Y.Scale * (grow - 1) * raise,
		position.Y.Offset
	)
	local parent = merged.Parent
	merged.Parent = nil
	local imageLabel: ImageLabel = C.new("ImageLabel", merged)
	imageLabel.Parent = parent
	return imageLabel
end

-- Kleines 3D-Bild eines Modells aus ReplicatedStorage/Assets/<folder>/<id> (z. B. Zutaten aus
-- "Breakables"). Gibt es kein Modell, wird fallback (Emoji) als Text gezeigt.
function C.modelIcon(folder: string, id: string, fallback: string, props: { [string]: any }, options: LabelOptions?): GuiObject
	local assets = game:GetService("ReplicatedStorage"):FindFirstChild("Assets")
	local source = assets and assets:FindFirstChild(folder)
	local template = source and source:FindFirstChild(id)
	if not template or not (template:IsA("Model") or template:IsA("BasePart")) then
		local labelProps = table.clone(props)
		labelProps.Text = fallback
		return C.label(labelProps, options)
	end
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
	local merged: { [string]: any } = {
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(200, 200, 210),
		LightColor = Color3.fromRGB(255, 250, 240),
		LightDirection = Vector3.new(-0.6, -1, -0.8),
	}
	for key, value in props do
		merged[key] = value
	end
	local parent = merged.Parent
	merged.Parent = nil
	local viewport: ViewportFrame = C.new("ViewportFrame", merged)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	model.PrimaryPart = nil
	local box, size = model:GetBoundingBox()
	model.WorldPivot = CFrame.new(box.Position)
	model:PivotTo(CFrame.Angles(0, math.rad(30), 0))
	local radius = math.max(size.X, size.Y, size.Z) * 0.5
	local distance = radius / math.tan(math.rad(camera.FieldOfView / 2)) * 1.2
	-- leicht von oben, damit man Haufen und Brocken gut erkennt
	camera.CFrame = CFrame.lookAt(Vector3.new(0, distance * 0.45, -distance), Vector3.zero)
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	model.Parent = world
	viewport.Parent = parent
	return viewport
end

-- Textlabel mit automatischer Skalierung und optionaler Kontur
function C.label(props: { [string]: any }, options: LabelOptions?): TextLabel
	local opts = options or {}
	local merged: { [string]: any } = {
		BackgroundTransparency = 1,
		Font = Theme.Font,
		TextColor3 = Theme.Colors.Text,
		TextScaled = true,
		Text = "",
		Size = UDim2.fromScale(1, 1),
	}
	for key, value in props do
		merged[key] = value
	end
	local parent = merged.Parent
	merged.Parent = nil

	local label: TextLabel = C.new("TextLabel", merged)
	C.new("UITextSizeConstraint", { MaxTextSize = opts.maxTextSize or 36, MinTextSize = 6, Parent = label })
	if opts.outline then
		C.stroke(Theme.Colors.Outline, 2, true).Parent = label
	end
	if parent then
		label.Parent = parent
	end
	return label
end

-- Dicke weiße Schrift mit dunkler Kontur (für Titel, Zahlen, Namen auf Karten)
function C.bold(props: { [string]: any }, maxSize: number, strokeThickness: number?): TextLabel
	local merged = table.clone(props)
	if merged.TextColor3 == nil then
		merged.TextColor3 = Color3.new(1, 1, 1)
	end
	local parent = merged.Parent
	merged.Parent = nil
	local label = C.label(merged, { maxTextSize = maxSize })
	C.new("UIStroke", {
		Color = C.NAVY,
		Thickness = strokeThickness or 2.5,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		LineJoinMode = Enum.LineJoinMode.Round,
		Parent = label,
	})
	label.Parent = parent
	return label
end

-- Farbe des Fensters, in dem gui liegt (von Window gesetzt), sonst nil
function C.accentOf(gui: Instance?): Color3?
	local screen = gui and (if gui:IsA("ScreenGui") then gui else gui:FindFirstAncestorWhichIsA("ScreenGui"))
	local value = screen and screen:GetAttribute("Accent")
	return if typeof(value) == "Color3" then value else nil
end

-- Kachel-Muster (Textur "uiPattern" in Assets/UIIcons) als Hintergrund, eingefärbt
function C.pattern(parent: GuiObject, tint: Color3?, transparency: number?): ImageLabel?
	local image = UIIcons.ImageForKey("uiPattern")
	if not image then
		return nil
	end
	return C.new("ImageLabel", {
		Name = "Pattern",
		BackgroundTransparency = 1,
		Image = image,
		ImageColor3 = if tint then tint:Lerp(Color3.new(1, 1, 1), 0.35) else Color3.new(1, 1, 1),
		ImageTransparency = transparency or 0.55,
		ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.fromOffset(160, 160),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 0,
		Parent = parent,
	})
end

-- Abgerundetes Panel mit Kontur
function C.panel(props: { [string]: any }, cornerScale: number?): Frame
	local merged: { [string]: any } = {
		BackgroundColor3 = Theme.Colors.Panel,
		BorderSizePixel = 0,
	}
	for key, value in props do
		merged[key] = value
	end
	local parent = merged.Parent
	merged.Parent = nil

	local accent = if props.BackgroundColor3 == nil then C.accentOf(parent) else nil
	if accent then
		merged.BackgroundColor3 = Color3.new(1, 1, 1)
	end
	local frame: Frame = C.new("Frame", merged)
	C.corner(cornerScale or 0.2).Parent = frame
	if accent then
		C.stroke(accent:Lerp(C.NAVY, 0.55), 3).Parent = frame
		C.new("UIGradient", {
			Color = ColorSequence.new(Color3.new(1, 1, 1), accent:Lerp(Color3.new(1, 1, 1), 0.72)),
			Rotation = 90,
			Parent = frame,
		})
	else
		C.stroke().Parent = frame
		C.gradient({ { 0, 1 }, { 1, 0.93 } }).Parent = frame
	end
	if parent then
		frame.Parent = parent
	end
	return frame
end

-- UIScale für Animationen (eine pro GuiObject, mehrere würden sich stören)
local function getScale(gui: GuiObject): UIScale
	local existing = gui:FindFirstChild("PopScale")
	if existing and existing:IsA("UIScale") then
		return existing
	end
	return C.new("UIScale", { Name = "PopScale", Parent = gui })
end

export type ButtonProps = {
	Name: string?,
	Text: string?,
	Emoji: string?,
	IconKey: string?, -- eigenes Bild aus Assets/UIIcons/<IconKey> statt des Emojis (falls vorhanden)
	Color: Color3?,
	TextColor: Color3?,
	Size: UDim2?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
	AspectRatio: number?,
	Parent: Instance?,
	OnClick: (() -> ())?,
}

-- Cartoon-Button mit Glanzkante, Kontur, Druck- und Hover-Animation
function C.button(props: ButtonProps): TextButton
	local color = C.lighten(props.Color or Theme.Colors.Primary, 0.12)
	local button: TextButton = C.new("TextButton", {
		Name = props.Name or "Button",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Size = props.Size or UDim2.fromScale(1, 1),
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		LayoutOrder = props.LayoutOrder or 0,
	})
	C.corner(0.25).Parent = button
	C.stroke().Parent = button
	-- Verlauf mit dunkler Unterkante: wirkt wie ein dicker, drückbarer Cartoon-Button
	C.gradient({ { 0, 1 }, { 0.6, 0.92 }, { 0.84, 0.86 }, { 0.86, 0.68 }, { 1, 0.68 } }).Parent = button
	local scale = getScale(button)
	if props.AspectRatio then
		C.aspect(props.AspectRatio).Parent = button
	end

	-- Glanzkante oben
	C.new("Frame", {
		Name = "Shine",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.72,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0.84, 0.16),
		Position = UDim2.fromScale(0.08, 0.07),
		ZIndex = 2,
		Parent = button,
	}, { C.corner(0.5) })

	local textColor = props.TextColor or Theme.Colors.TextOnColor
	if props.Emoji and props.Text then
		local icon = C.icon(props.Emoji, {
			Name = "Emoji",
			Size = UDim2.fromScale(1, 0.58),
			Position = UDim2.fromScale(0, 0.06),
			ZIndex = 3,
			Parent = button,
		}, { maxTextSize = 60, imageScale = ICON_IMAGE_SCALE, imageRaise = ICON_IMAGE_RAISE, imageKey = props.IconKey })
		C.label({
			Name = "Label",
			Text = props.Text,
			TextColor3 = textColor,
			Size = UDim2.fromScale(0.92, 0.28),
			-- bei eigenem Bild sitzt die Schrift tiefer, ganz unten im Knopf
			Position = UDim2.fromScale(0.04, if icon:IsA("ImageLabel") then ICON_LABEL_Y else 0.64),
			ZIndex = 3,
			Parent = button,
		}, { maxTextSize = 24, outline = true })
	elseif props.Emoji then
		C.icon(props.Emoji, {
			Name = "Emoji",
			TextColor3 = textColor,
			Size = UDim2.fromScale(0.8, 0.8),
			Position = UDim2.fromScale(0.1, 0.1),
			ZIndex = 3,
			Parent = button,
		}, { maxTextSize = 60, outline = true })
	elseif props.Text then
		C.label({
			Name = "Label",
			Text = props.Text,
			TextColor3 = textColor,
			Size = UDim2.fromScale(0.88, 0.7),
			Position = UDim2.fromScale(0.06, 0.15),
			ZIndex = 3,
			Parent = button,
		}, { maxTextSize = 28, outline = true })
	end

	-- Animationen
	local hoverColor = color:Lerp(Color3.new(1, 1, 1), 0.15)
	button.MouseEnter:Connect(function()
		TweenService:Create(button, Theme.Tween.Fast, { BackgroundColor3 = hoverColor }):Play()
	end)
	button.MouseLeave:Connect(function()
		TweenService:Create(button, Theme.Tween.Fast, { BackgroundColor3 = color }):Play()
		TweenService:Create(scale, Theme.Tween.Fast, { Scale = 1 }):Play()
	end)
	button.MouseButton1Down:Connect(function()
		TweenService:Create(scale, Theme.Tween.Fast, { Scale = 0.9 }):Play()
	end)
	button.MouseButton1Up:Connect(function()
		TweenService:Create(scale, Theme.Tween.Pop, { Scale = 1 }):Play()
	end)
	button.Activated:Connect(function()
		local onClick = props.OnClick
		if onClick then
			onClick()
		end
	end)

	if props.Parent then
		button.Parent = props.Parent
	end
	return button
end

-- Aufploppen (sichtbar machen + federnd vergrößern)
function C.popIn(gui: GuiObject)
	local scale = getScale(gui)
	scale.Scale = 0.5
	gui.Visible = true
	TweenService:Create(scale, Theme.Tween.Pop, { Scale = 1 }):Play()
end

-- Zusammenschrumpfen und ausblenden
function C.popOut(gui: GuiObject, onDone: (() -> ())?)
	local scale = getScale(gui)
	local tween = TweenService:Create(scale, Theme.Tween.Close, { Scale = 0.5 })
	tween.Completed:Once(function(state: Enum.PlaybackState)
		if state == Enum.PlaybackState.Completed then
			gui.Visible = false
			scale.Scale = 1
		end
		if onDone then
			onDone()
		end
	end)
	tween:Play()
end

-- Kurzer "Hüpfer" (z. B. wenn sich ein Wert ändert)
function C.bump(gui: GuiObject, strength: number?)
	local scale = getScale(gui)
	scale.Scale = 1 + (strength or 0.12)
	TweenService:Create(scale, Theme.Tween.Pop, { Scale = 1 }):Play()
end

-- Alle sichtbaren Teile ausblenden und danach zerstören
function C.fadeOutAndDestroy(root: GuiObject, tweenInfo: TweenInfo?)
	local info = tweenInfo or Theme.Tween.Fade
	local function fade(instance: Instance)
		if instance:IsA("Frame") or instance:IsA("TextButton") or instance:IsA("ImageLabel") then
			TweenService:Create(instance, info, { BackgroundTransparency = 1 }):Play()
		end
		if instance:IsA("TextLabel") or instance:IsA("TextButton") then
			TweenService:Create(instance, info, { TextTransparency = 1 }):Play()
		end
		if instance:IsA("UIStroke") then
			TweenService:Create(instance, info, { Transparency = 1 }):Play()
		end
	end
	fade(root)
	for _, descendant in root:GetDescendants() do
		fade(descendant)
	end
	task.delay(info.Time + 0.05, function()
		root:Destroy()
	end)
end

-- Senkrechte Scroll-Liste mit Raster, dessen Spaltenzahl sich der Breite anpasst.
-- minCellWidth in Pixeln, aspect = Breite / Höhe einer Zelle
function C.autoGrid(parent: Instance, minCellWidth: number, aspect: number, props: { [string]: any }?): (ScrollingFrame, UIGridLayout)
	local merged: { [string]: any } = {
		Name = "List",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Colors.Outline,
	}
	if props then
		for key, value in props do
			merged[key] = value
		end
	end
	merged.Parent = parent
	local scroll: ScrollingFrame = C.new("ScrollingFrame", merged)
	local padding = 8
	local grid: UIGridLayout = C.new("UIGridLayout", {
		CellPadding = UDim2.fromOffset(padding, padding),
		CellSize = UDim2.fromOffset(minCellWidth, minCellWidth / aspect),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = scroll,
	})
	C.new("UIPadding", {
		PaddingTop = UDim.new(0, 4),
		PaddingLeft = UDim.new(0, 4),
		PaddingBottom = UDim.new(0, 8),
		Parent = scroll,
	})
	local function update()
		local width = scroll.AbsoluteSize.X - 16
		if width <= 0 then
			return
		end
		local columns = math.max(1, math.floor((width + padding) / (minCellWidth + padding)))
		local cellWidth = math.floor((width - padding * (columns - 1)) / columns)
		grid.CellSize = UDim2.fromOffset(cellWidth, math.floor(cellWidth / aspect))
	end
	scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	task.defer(update)
	return scroll, grid
end

-- Eigenes Gericht-Bild suchen:
--   1. ReplicatedStorage/Assets/Dishes/<RezeptId> (StringValue mit "rbxassetid://...", Decal oder ImageLabel)
--   2. Feld image im Rezept (Configs/Recipes)
-- Der Assets-Ordner wird vom Installer nie überschrieben.
local function findDishImage(recipe: any): string?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Dishes")
	local entry = folder and folder:FindFirstChild(recipe.id)
	if entry then
		local value: string? = nil
		if entry:IsA("StringValue") then
			value = entry.Value
		elseif entry:IsA("Decal") or entry:IsA("Texture") then
			value = entry.Texture
		elseif entry:IsA("ImageLabel") or entry:IsA("ImageButton") then
			value = entry.Image
		end
		if value then
			-- Leerzeichen weg; nur die Zahl eingetragen? Dann Präfix ergänzen
			value = string.gsub(value, "%s", "")
			local digits = string.match(value, "^%d+$") or string.match(value, "[?&]id=(%d+)")
			if digits then
				value = "rbxassetid://" .. digits
			end
			if value ~= "" then
				return value
			end
		end
	end
	return recipe.image
end

-- Gericht als flaches Bild: eigenes Bild oder Grund-Essen + Zombie-Zutat oben drauf.
-- recipe = Eintrag aus Configs/Recipes. Rückgabe ist ein Frame, Größe/Position über props.
function C.dish(recipe: any, props: { [string]: any }?): Frame
	local merged: { [string]: any } = {
		Name = "Dish",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}
	if props then
		for key, value in props do
			merged[key] = value
		end
	end
	local parent = merged.Parent
	merged.Parent = nil
	local frame: Frame = C.new("Frame", merged)
	C.aspect(1).Parent = frame
	local image = findDishImage(recipe)
	if image then
		C.new("ImageLabel", {
			Name = "Image",
			BackgroundTransparency = 1,
			Image = image,
			ScaleType = Enum.ScaleType.Fit,
			Size = UDim2.fromScale(1, 1),
			Parent = frame,
		})
	else
		local dish = recipe.dish or { base = recipe.icon }
		C.label({ Name = "Base", Text = dish.base, Size = UDim2.fromScale(0.9, 0.9), Position = UDim2.fromScale(0.05, 0.1), Parent = frame }, { maxTextSize = 200 })
		if dish.top then
			C.label({
				Name = "Top",
				Text = dish.top,
				Size = UDim2.fromScale(0.5, 0.5),
				Position = UDim2.fromScale(0.42, -0.02),
				Rotation = 12,
				ZIndex = 2,
				Parent = frame,
			}, { maxTextSize = 120 })
		end
	end
	if parent then
		frame.Parent = parent
	end
	return frame
end

export type CardInfo = {
	recipe: any?, -- statt icon: Gericht-Darstellung
	model: { folder: string, id: string }?, -- statt icon: 3D-Modell aus Assets/<folder>/<id> (sonst icon)
	icon: string,
	title: string,
	lines: { string }?,
	priceText: string?,
	priceColor: Color3?,
	locked: string?,
	highlight: boolean?,
	layoutOrder: number?,
	onClick: (() -> ())?,
	badge: string?, -- kleiner Text oben links (z. B. Stufen-Sterne)
	actionText: string?, -- kleiner Zusatz-Button oben rechts (z. B. Upgrade)
	actionColor: Color3?,
	onAction: (() -> ())?,
	banner: { text: string, color: Color3 }?, -- farbiges Band unter dem Bild (z. B. "Auf Lager: 12")
	richLines: boolean?, -- Zeilen mit RichText (<font color=...>)
	-- Zutaten als Bilder-Reihe (Modelle aus Assets/Breakables). Karte sollte dann höher sein
	-- (Seitenverhältnis ~0.6), alles rückt etwas zusammen.
	ingredients: { { id: string, name: string, icon: string, amount: number, missing: boolean } }?,
}

-- Grundlook einer Kachel: weiß mit Verlauf in der Akzentfarbe, dicker Rand, Schein hinter dem Bild
-- (Textur "uiGlow", sonst ein heller Teller). glowY = Mitte des Scheins (Anteil der Höhe)
function C.styleTile(tile: GuiObject, accent: Color3, highlight: boolean?, glowY: number?)
	tile.BackgroundColor3 = Color3.new(1, 1, 1)
	tile.ClipsDescendants = true
	for _, child in tile:GetChildren() do
		if child:IsA("UIStroke") or child:IsA("UIGradient") or child:IsA("UICorner") then
			child:Destroy()
		end
	end
	C.corner(0.12).Parent = tile
	C.new("UIStroke", {
		Color = if highlight then Color3.fromRGB(60, 190, 80) else accent:Lerp(C.NAVY, 0.5),
		Thickness = if highlight then 4 else 3,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = tile,
	})
	C.new("UIGradient", {
		Color = ColorSequence.new(accent:Lerp(Color3.new(1, 1, 1), 0.85), accent:Lerp(Color3.new(1, 1, 1), 0.4)),
		Rotation = 90,
		Parent = tile,
	})
	local glow = UIIcons.ImageForKey("uiGlow")
	if glow then
		C.new("ImageLabel", {
			Name = "Glow",
			BackgroundTransparency = 1,
			Image = glow,
			ImageTransparency = 0.1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, glowY or 0.2),
			Size = UDim2.fromScale(0.95, 0.5),
			ZIndex = 1,
			Parent = tile,
		}, { C.aspect(1) })
	else
		C.new("Frame", {
			Name = "Plate",
			ZIndex = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.3,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(0.62, 0.3),
			Position = UDim2.fromScale(0.5, glowY or 0.2),
			Parent = tile,
		}, { C.corner(0.5), C.aspect(1.6) })
	end
end

-- Maus drüber: Bild kippt leicht und wird etwas größer
function C.hoverWiggle(tile: GuiObject, icon: GuiObject)
	local baseSize = icon.Size
	local hoverInfo = TweenInfo.new(0.15, Enum.EasingStyle.Quad)
	tile.MouseEnter:Connect(function()
		TweenService:Create(icon, hoverInfo, {
			Rotation = -7,
			Size = UDim2.new(baseSize.X.Scale * 1.08, baseSize.X.Offset, baseSize.Y.Scale * 1.08, baseSize.Y.Offset),
		}):Play()
	end)
	tile.MouseLeave:Connect(function()
		TweenService:Create(icon, hoverInfo, { Rotation = 0, Size = baseSize }):Play()
	end)
end

-- Karte für Raster (Kochbuch, Kühlschrank, Hüte, ...) im Pet-Simulator-Look:
-- weiße Karte mit Verlauf in der Fensterfarbe, Schein hinter dem Bild, dicke Schrift
function C.card(info: CardInfo, parent: Instance): TextButton
	local accent = if info.highlight then Theme.Colors.Zombie else (C.accentOf(parent) or Theme.Colors.Primary)
	local card: TextButton = C.new("TextButton", {
		Name = "Card",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		ClipsDescendants = true,
		LayoutOrder = info.layoutOrder or 0,
	})
	C.styleTile(card, accent, info.highlight, if info.ingredients then 0.16 else nil)
	-- hohe Karte mit Zutaten-Bildern: alles etwas enger
	local tall = info.ingredients ~= nil
	local titleY = if tall then 0.3 else 0.36
	local titleH = if tall then 0.095 else 0.13
	local lineY = if tall then 0.4 else 0.5
	local lineStep = if tall then 0.07 else 0.09
	local lineH = if tall then 0.065 else 0.085
	local icon: GuiObject
	if info.recipe then
		icon = C.dish(info.recipe, { AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromScale(0.74, if tall then 0.25 else 0.33), Position = UDim2.fromScale(0.5, 0.03), ZIndex = 2, Parent = card })
	elseif info.model then
		icon = C.modelIcon(info.model.folder, info.model.id, info.icon, { Name = "Icon", Size = UDim2.fromScale(0.74, 0.32), Position = UDim2.fromScale(0.13, 0.03), ZIndex = 2, Parent = card }, { maxTextSize = 60 })
	else
		icon = C.icon(info.icon, { Name = "Icon", Size = UDim2.fromScale(0.74, 0.31), Position = UDim2.fromScale(0.13, 0.04), ZIndex = 2, Parent = card }, { maxTextSize = 60, imageScale = 1.1 })
	end
	C.bold({ Name = "Title", Text = info.title, Size = UDim2.fromScale(0.92, titleH), Position = UDim2.fromScale(0.04, titleY), ZIndex = 2, Parent = card }, 24)
	local lines = info.lines or {}
	for index, line in lines do
		C.label({
			Name = "Line" .. index,
			Text = line,
			Font = Theme.BodyFont,
			TextColor3 = C.NAVY:Lerp(Color3.new(1, 1, 1), 0.2),
			RichText = info.richLines == true,
			Size = UDim2.fromScale(0.92, lineH),
			Position = UDim2.fromScale(0.04, lineY + (index - 1) * lineStep),
			ZIndex = 2,
			Parent = card,
		}, { maxTextSize = 16 })
	end
	if info.banner then
		local band = C.new("Frame", {
			Name = "Banner",
			BackgroundColor3 = info.banner.color,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(0.92, if tall then 0.06 else 0.08),
			Position = UDim2.fromScale(0.04, if tall then 0.235 else 0.275),
			ZIndex = 3,
			Parent = card,
		}, {
			C.corner(0.5),
			C.new("UIStroke", { Color = C.NAVY, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }),
			C.gradient({ { 0, 1 }, { 0.5, 0.92 }, { 1, 0.8 } }),
		})
		C.bold({ Name = "BannerText", Text = info.banner.text, Size = UDim2.fromScale(0.94, 0.84), Position = UDim2.fromScale(0.03, 0.08), ZIndex = 4, Parent = band }, 17, 1.8)
	end
	-- Zutaten-Reihe: Bild + Name + Menge (fehlende rot umrandet)
	if info.ingredients then
		local count = math.max(1, #info.ingredients)
		local rowY = lineY + #lines * lineStep + 0.01
		local gap = 0.02
		local width = (0.92 - gap * (count - 1)) / count
		for index, entry in info.ingredients do
			local chip = C.new("Frame", {
				Name = "Ingredient_" .. entry.id,
				BackgroundColor3 = if entry.missing then Color3.fromRGB(255, 225, 220) else Color3.fromRGB(245, 240, 230),
				BorderSizePixel = 0,
				Size = UDim2.fromScale(width, 0.81 - rowY - 0.02),
				Position = UDim2.fromScale(0.04 + (index - 1) * (width + gap), rowY),
				ZIndex = 2,
				Parent = card,
			}, {
				C.corner(0.18),
				C.new("UIStroke", { Color = if entry.missing then Theme.Colors.Danger else C.NAVY:Lerp(Color3.new(1, 1, 1), 0.55), Thickness = if entry.missing then 2.5 else 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }),
			})
			local picture = C.modelIcon("Breakables", entry.id, entry.icon, {
				AnchorPoint = Vector2.new(0.5, 0),
				Size = UDim2.fromScale(0.62, 0.6),
				Position = UDim2.fromScale(0.5, 0.03),
				ZIndex = 3,
				Parent = chip,
			}, { maxTextSize = 34 })
			C.aspect(1).Parent = picture
			C.label({
				Text = entry.name,
				Font = Theme.BodyFont,
				TextColor3 = C.NAVY,
				Size = UDim2.fromScale(0.94, 0.2),
				Position = UDim2.fromScale(0.03, 0.6),
				ZIndex = 3,
				Parent = chip,
			}, { maxTextSize = 13 })
			C.bold({
				Text = "×" .. tostring(entry.amount),
				TextColor3 = if entry.missing then Color3.fromRGB(255, 120, 110) else Color3.new(1, 1, 1),
				Size = UDim2.fromScale(0.9, 0.2),
				Position = UDim2.fromScale(0.05, 0.79),
				ZIndex = 3,
				Parent = chip,
			}, 16, 1.8)
		end
	end
	if info.priceText then
		local bar = C.new("Frame", {
			Name = "PriceBar",
			BackgroundColor3 = accent:Lerp(C.NAVY, 0.25),
			BorderSizePixel = 0,
			Size = UDim2.fromScale(0.88, if tall then 0.12 else 0.15),
			Position = UDim2.fromScale(0.06, if tall then 0.84 else 0.81),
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
			-- dunkle Preisfarben wären auf der Pille nicht lesbar -> dann weiß
			TextColor3 = if info.priceColor == Theme.Colors.Danger then Color3.fromRGB(255, 165, 155)
				elseif info.priceColor == Theme.Colors.Positive then Color3.fromRGB(160, 255, 140)
				else Color3.new(1, 1, 1),
			Size = UDim2.fromScale(0.9, 0.78),
			Position = UDim2.fromScale(0.05, 0.11),
			ZIndex = 3,
			Parent = bar,
		}, 22, 2)
	end
	C.hoverWiggle(card, icon)
	if info.badge then
		C.bold({
			Name = "Badge",
			Text = info.badge,
			TextColor3 = Theme.Colors.Star,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.fromScale(0.42, 0.08),
			Position = UDim2.fromScale(0.05, 0.035),
			ZIndex = 3,
			Parent = card,
		}, 18, 2)
	end
	if info.actionText and not info.locked then
		C.button({
			Name = "Action",
			Text = info.actionText,
			Color = info.actionColor or Theme.Colors.Positive,
			Size = UDim2.fromScale(0.36, 0.12),
			Position = UDim2.fromScale(0.6, 0.03),
			Parent = card,
			OnClick = info.onAction,
		}).ZIndex = 4
	end
	if info.locked then
		local overlay = C.new("Frame", {
			Name = "Locked",
			BackgroundColor3 = Color3.fromRGB(40, 30, 30),
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 5,
			Parent = card,
		}, { C.corner(0.1) })
		C.label({
			Name = "Reason",
			Text = "🔒\n" .. info.locked,
			TextColor3 = Theme.Colors.TextOnColor,
			Size = UDim2.fromScale(0.9, 0.5),
			Position = UDim2.fromScale(0.05, 0.25),
			ZIndex = 6,
			Parent = overlay,
		}, { maxTextSize = 22, outline = true })
	end
	card.Activated:Connect(function()
		C.bump(card, 0.06)
		local onClick = info.onClick
		if onClick then
			onClick()
		end
	end)
	card.Parent = parent
	return card
end

-- Entfernt alle GuiObjects (nicht die Layouts) aus einem Container
function C.clear(container: Instance)
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

-- Fortschrittsbalken. Gibt (Frame, Setter(0..1)) zurück
function C.bar(props: { [string]: any }, fillColor: Color3): (Frame, (number) -> ())
	local merged: { [string]: any } = { BackgroundColor3 = Theme.Colors.XPBack, ClipsDescendants = true }
	for key, value in props do
		merged[key] = value
	end
	local frame = C.panel(merged, 0.5)
	local fill: Frame = C.new("Frame", {
		Name = "Fill",
		BackgroundColor3 = fillColor,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
		Parent = frame,
	}, { C.corner(0.5), C.gradient({ { 0, 1 }, { 0.45, 0.95 }, { 0.55, 0.82 }, { 1, 0.78 } }) })
	return frame, function(ratio: number)
		fill.Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1)
	end
end

-- Zahl, die beim Ändern sanft hoch-/runterzählt. Gibt eine Setter-Funktion zurück.
function C.animatedNumber(label: TextLabel, format: (number) -> string): (number, boolean?) -> ()
	local value: NumberValue = C.new("NumberValue", { Name = "AnimatedValue", Parent = label })
	local tween: Tween? = nil
	value.Changed:Connect(function(newValue: number)
		label.Text = format(math.floor(newValue + 0.5))
	end)
	return function(target: number, instant: boolean?)
		if tween then
			tween:Cancel()
			tween = nil
		end
		if instant then
			value.Value = target
			label.Text = format(target)
			return
		end
		local newTween = TweenService:Create(value, Theme.Tween.Number, { Value = target })
		tween = newTween
		newTween:Play()
	end
end

return C
