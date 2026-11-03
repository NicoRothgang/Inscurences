--[[
	Zombie-Café – Installer Teil 16 von 17
	Erzeugt von tools/build_installer.py – nicht von Hand bearbeiten.

	So geht's:
	  1. Roblox Studio: Reiter "Ansicht" (View) -> "Befehlsleiste" (Command Bar) einblenden
	  2. Den GESAMTEN Inhalt dieser Datei in die Befehlsleiste einfügen und Enter drücken
	  3. Im Output erscheint "[Installer] Teil 16/17 fertig"
	  4. Mit dem nächsten Teil weitermachen (Reihenfolge ist egal, aber alle Teile ausführen)

	Bestehende Skripte gleichen Namens werden ÜBERSCHRIEBEN.
	Enthaltene Skripte: Components, Request, Theme, Window, UIController
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")
local _, recording = pcall(function()
	return ChangeHistoryService:TryBeginRecording("ZombieCafe Installer Teil 16")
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

install("StarterPlayer", {"StarterPlayerScripts", "Controllers", "UI"}, "Components", "ModuleScript", [=[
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
]=])

install("StarterPlayer", {"StarterPlayerScripts", "Controllers", "UI"}, "Request", "ModuleScript", [=[
--!strict
--[[
	Request  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/UI/Request

	Ruft eine RemoteFunction auf (Antwortformat ok, text, extra) und zeigt auf Wunsch
	den Text als Hinweis an. Verhindert Doppelklicks pro Remote.

	local ok, text, extra = Request.Call("StartCooking", uid, recipeId)
	Request.Toast("CollectDish", uid)   -- zeigt Erfolg/Fehler automatisch
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net") :: ModuleScript)
local UIController = require(script.Parent.Parent:WaitForChild("UIController") :: ModuleScript)

local Request = {}

local busy: { [string]: boolean } = {}

function Request.Call(remoteName: string, ...: any): (boolean, string?, any)
	if busy[remoteName] then
		return false, nil, nil
	end
	busy[remoteName] = true
	local args = table.pack(...)
	local ok, success, message, extra = pcall(function()
		return Net.Function(remoteName):InvokeServer(table.unpack(args, 1, args.n))
	end)
	busy[remoteName] = nil
	if not ok then
		return false, "Verbindungsfehler – bitte erneut versuchen", nil
	end
	return success == true, if type(message) == "string" then message else nil, extra
end

function Request.Toast(remoteName: string, ...: any): (boolean, any)
	local ok, message, extra = Request.Call(remoteName, ...)
	if message then
		UIController:ShowToast(message, if ok then "success" else "error")
	end
	return ok, extra
end

return Request
]=])

install("StarterPlayer", {"StarterPlayerScripts", "Controllers", "UI"}, "Theme", "ModuleScript", [=[
--!strict
--[[
	Theme  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/UI/Theme

	Einheitliche Farben, Schriften und Animationen für die gesamte UI.
]]

local Theme = {}

Theme.Font = Enum.Font.FredokaOne -- rund, cartoonig
Theme.BodyFont = Enum.Font.FredokaOne -- auch Fließtext im Cartoon-Stil statt Roblox-Standardschrift

Theme.Colors = {
	Panel = Color3.fromRGB(255, 245, 225),
	PanelDark = Color3.fromRGB(236, 216, 182),
	Outline = Color3.fromRGB(86, 54, 36),
	Text = Color3.fromRGB(78, 48, 32),
	TextOnColor = Color3.fromRGB(255, 255, 255),
	TextMuted = Color3.fromRGB(140, 110, 88),

	Cash = Color3.fromRGB(255, 196, 46),
	Toxin = Color3.fromRGB(132, 214, 58),
	Level = Color3.fromRGB(86, 164, 236),
	XPFill = Color3.fromRGB(110, 204, 255),
	XPBack = Color3.fromRGB(214, 196, 168),
	Star = Color3.fromRGB(255, 200, 40),
	StarEmpty = Color3.fromRGB(200, 182, 156),

	Primary = Color3.fromRGB(255, 150, 60),
	Zombie = Color3.fromRGB(120, 196, 90),
	Danger = Color3.fromRGB(228, 82, 70),
	Positive = Color3.fromRGB(64, 168, 64),
	Neutral = Color3.fromRGB(150, 120, 96),

	Inset = Color3.fromRGB(246, 230, 200), -- vertiefte Fläche in Fenstern
	Plate = Color3.fromRGB(255, 255, 255), -- Teller hinter Gerichten
	Header = Color3.fromRGB(122, 84, 160), -- Standard-Farbe der Fenster-Kopfleiste (Zombie-Lila)

	LoadingBackground = Color3.fromRGB(46, 70, 46),
	Highlight = Color3.fromRGB(255, 226, 90),
}

-- Farben der unteren Menü-Buttons
Theme.MenuColors = {
	Shop = Color3.fromRGB(255, 166, 64),
	Build = Color3.fromRGB(96, 170, 236),
	Zombies = Color3.fromRGB(120, 196, 90),
	Cookbook = Color3.fromRGB(232, 104, 96),
	Raids = Color3.fromRGB(170, 112, 220),
}

-- Farben der Hinweis-Popups
Theme.ToastColors = {
	info = Color3.fromRGB(255, 245, 225),
	success = Color3.fromRGB(120, 196, 90),
	warning = Color3.fromRGB(255, 166, 64),
	error = Color3.fromRGB(228, 82, 70),
	levelup = Color3.fromRGB(86, 164, 236),
}

Theme.StrokeThickness = 2.5

Theme.Tween = {
	Fast = TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Pop = TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	Close = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
	Number = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Bar = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Fade = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Flash = TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
}

return Theme
]=])

install("StarterPlayer", {"StarterPlayerScripts", "Controllers", "UI"}, "Window", "ModuleScript", [=[
--!strict
--[[
	Window  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/UI/Window

	Einheitliches Popup-Fenster (abgedunkelter Hintergrund, Panel, Titel, Schließen-Button).
	Solange mindestens ein Fenster offen ist, sind Kamera und Welt-Eingaben gesperrt.

	local window = Window.new("Zombies", "🧟 Zombies", { size = Vector2.new(0.9, 0.85) })
	window.content   -- Frame für eigenen Inhalt
	window:Open() / window:Close() / window:IsOpen() / window:SetTitle(text)
	window.Closed:Connect(...)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Util"):WaitForChild("Signal") :: ModuleScript)
local Theme = require(script.Parent:WaitForChild("Theme") :: ModuleScript)
local C = require(script.Parent:WaitForChild("Components") :: ModuleScript)
local InputController = require(script.Parent.Parent:WaitForChild("InputController") :: ModuleScript)

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

export type Options = {
	size: Vector2?, -- Anteil am Bildschirm
	maxSize: Vector2?, -- Pixel
	displayOrder: number?,
	closeOnBackground: boolean?,
	color: Color3?, -- Farbe der Kopfleiste
}

local Window = {}
Window.__index = Window

local openCount = 0

local function setOpenCount(delta: number)
	openCount = math.max(0, openCount + delta)
	InputController:SetEnabled(openCount == 0)
end

-- Für eigene Vollbild-Fenster (z. B. Shop): Welt-Eingaben sperren/freigeben
function Window.PushInputLock()
	setOpenCount(1)
end

function Window.PopInputLock()
	setOpenCount(-1)
end

function Window.new(name: string, title: string, options: Options?): any
	local opts = options or {}
	local self = setmetatable({}, Window) :: any
	self.isOpen = false
	self.Opened = Signal.new()
	self.Closed = Signal.new()

	local gui = C.new("ScreenGui", {
		Name = name .. "Window",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = opts.displayOrder or 6,
		Parent = playerGui,
	})
	local dim: TextButton = C.new("TextButton", {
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
	if opts.closeOnBackground ~= false then
		dim.Activated:Connect(function()
			self:Close()
		end)
	end
	local accent = opts.color or Theme.Colors.Header
	-- Karten und Panels in diesem Fenster färben sich passend ein (C.accentOf)
	gui:SetAttribute("Accent", accent)
	local size = opts.size or Vector2.new(0.88, 0.82)
	local panel = C.panel({
		Name = "Panel",
		Active = true,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromScale(size.X, size.Y),
		Parent = dim,
	}, 0.05)
	C.sizeLimit(opts.maxSize or Vector2.new(920, 600)).Parent = panel
	-- Pet-Simulator-Look: kräftiger dunkler Rand, Fläche leicht in der Fensterfarbe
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

	-- Farbige Kopfleiste mit weißem, umrandetem Titel
	local header = C.new("Frame", {
		Name = "Header",
		BackgroundColor3 = opts.color or Theme.Colors.Header,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.012, 0.015),
		Size = UDim2.fromScale(0.976, 0.105),
		Parent = panel,
	}, {
		C.corner(0.35),
		C.stroke(),
		C.gradient({ { 0, 1 }, { 0.5, 0.9 }, { 1, 0.75 } }),
	})
	C.new("Frame", {
		Name = "Shine",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.75,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0.9, 0.16),
		Position = UDim2.fromScale(0.02, 0.1),
		Parent = header,
	}, { C.corner(0.5) })
	self.titleLabel = C.bold({
		Name = "Title",
		Text = title,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.8, 0.8),
		Position = UDim2.fromScale(0.025, 0.1),
		Parent = header,
	}, 38, 3.5)
	local headerStroke = header:FindFirstChildOfClass("UIStroke")
	if headerStroke then
		headerStroke.Color = C.NAVY
		headerStroke.Thickness = 3
	end

	-- Fläche hinter dem Inhalt: Fensterfarbe ganz hell, mit Muster (Textur "uiPattern")
	local inset = C.new("Frame", {
		Name = "Inset",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Position = UDim2.fromScale(0.015, 0.135),
		Size = UDim2.fromScale(0.97, 0.85),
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
			self:Close()
		end,
	})

	self.content = C.new("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.025, 0.145),
		Size = UDim2.fromScale(0.95, 0.83),
		Parent = panel,
	})
	self.gui = gui
	self.dim = dim
	self.panel = panel
	return self
end

function Window:SetTitle(text: string)
	self.titleLabel.Text = text
end

function Window:IsOpen(): boolean
	return self.isOpen
end

function Window:Open()
	if self.isOpen then
		return
	end
	self.isOpen = true
	setOpenCount(1)
	self.dim.Visible = true
	C.popIn(self.panel)
	self.Opened:Fire()
end

function Window:Close()
	if not self.isOpen then
		return
	end
	self.isOpen = false
	setOpenCount(-1)
	C.popOut(self.panel, function()
		if not self.isOpen then
			self.dim.Visible = false
		end
	end)
	self.Closed:Fire()
end

return Window
]=])

install("StarterPlayer", {"StarterPlayerScripts", "Controllers"}, "UIController", "ModuleScript", [=[
--!strict
--[[
	UIController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/UIController

	Baut die komplette Oberfläche per Code:
	  - Ladebildschirm (bis Daten + Grundstück bereit sind)
	  - Obere Leiste: Level + XP-Balken, Cash, Toxin, Café-Rating
	  - Untere Leiste: Shop, Bauen, Zombies, Kochbuch, Raids
	  - Kamera-Buttons rechts: Drehen, Zoomen
	  - Kontext-Menü für ausgewählte Objekte
	  - Hinweis-Popups (Toasts), auch vom Server über das Remote "Notify"

	Hinweis: Weil CharacterAutoLoads = false ist, kopiert Roblox StarterGui NICHT automatisch
	in die PlayerGui. Dieser Controller übernimmt das für selbst gebaute ScreenGuis in StarterGui.

	Spätere Phasen hängen sich an mit:
	  UIController:RegisterMenuHandler("Shop", function() ... end)
	  UIController:ShowContextMenu({ title = ..., description = ..., actions = {...} })
	  UIController:ShowToast("Text", "success")
	  UIController:Confirm("Wirklich?", function() ... end)
	  UIController:SetBottomBarVisible(false)
]]

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local Util = Shared:WaitForChild("Util")
local Levels = require(Configs:WaitForChild("Levels") :: ModuleScript)
local Economy = require(Configs:WaitForChild("Economy") :: ModuleScript)
local UIIcons = require(Configs:WaitForChild("UIIcons") :: ModuleScript)
local NumberFormat = require(Util:WaitForChild("NumberFormat") :: ModuleScript)
local Signal = require(Util:WaitForChild("Signal") :: ModuleScript)
local Net = require(Shared:WaitForChild("Net") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local DataController = require(script.Parent:WaitForChild("DataController") :: ModuleScript)
local CameraController = require(script.Parent:WaitForChild("CameraController") :: ModuleScript)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

export type MenuAction = {
	label: string,
	color: Color3?,
	callback: () -> (),
}

export type ContextInfo = {
	title: string,
	description: string?,
	actions: { MenuAction }?,
	onClosed: (() -> ())?,
}

local UIController = {}

-- (id: string) – wird bei jedem Druck auf einen unteren Menü-Button gefeuert
UIController.MenuButtonPressed = Signal.new()

local MENU_BUTTONS = {
	{ id = "Shop", emoji = "🛒", text = "Shop", phase = 2 },
	{ id = "Build", emoji = "🔨", text = "Bauen", phase = 2 },
	{ id = "Zombies", emoji = "🧟", text = "Zombies", phase = 5 },
	{ id = "Cookbook", emoji = "📖", text = "Kochbuch", phase = 3 },
	{ id = "Raids", emoji = "🗺️", text = "Raids", phase = 7 },
}

local MAX_TOASTS = 4
local TOAST_DURATION = 2.6

local menuHandlers: { [string]: () -> () } = {}
local ui: { [string]: any } = {}
local contextOnClosed: (() -> ())? = nil
local toasts: { Frame } = {}
local toastCounter = 0

local setCash: (number, boolean?) -> () = function() end
local setToxin: (number, boolean?) -> () = function() end
local lastCash: number? = nil
local lastToxin: number? = nil
local lastLevel: number? = nil

---------------------------------------------------------------------
-- Hilfsfunktionen
---------------------------------------------------------------------
local function flashText(label: TextLabel, positive: boolean)
	label.TextColor3 = if positive then Theme.Colors.Positive else Theme.Colors.Danger
	TweenService:Create(label, Theme.Tween.Flash, { TextColor3 = Theme.Colors.Text }):Play()
end

-- Sterne mit Zwischenstufen: volle Sterne gold, der angebrochene Stern teilweise gold
-- (z. B. 3,75 -> drei goldene, ein fast goldener, ein leerer), dahinter die Zahl
local function starsRichText(rating: number): string
	local maxStars = Economy.MaxRating
	local value = math.clamp(rating, 0, maxStars)
	local full = math.floor(value)
	local fraction = value - full
	local parts = {}
	table.insert(parts, ('<font color="#%s">%s</font>'):format(Theme.Colors.Star:ToHex(), string.rep("★", full)))
	local rest = maxStars - full
	if rest > 0 and fraction > 0.05 then
		local partial = Theme.Colors.StarEmpty:Lerp(Theme.Colors.Star, 0.25 + fraction * 0.6)
		table.insert(parts, ('<font color="#%s">★</font>'):format(partial:ToHex()))
		rest -= 1
	end
	table.insert(parts, ('<font color="#%s">%s</font>'):format(Theme.Colors.StarEmpty:ToHex(), string.rep("★", rest)))
	local number = (string.gsub(("%.1f"):format(value), "%.", ","))
	table.insert(parts, " " .. number)
	return table.concat(parts)
end

-- Kopiert ScreenGuis aus StarterGui (passiert ohne Character nicht automatisch)
local function cloneStarterGuis()
	for _, gui in StarterGui:GetChildren() do
		if gui:IsA("ScreenGui") and not playerGui:FindFirstChild(gui.Name) then
			gui:Clone().Parent = playerGui
		end
	end
end

---------------------------------------------------------------------
-- Obere Leiste
---------------------------------------------------------------------

-- Kapsel mit rundem Icon links und Wert rechts
local function buildPill(parent: Instance, name: string, emoji: string, iconColor: Color3, widthScale: number, order: number): (Frame, TextLabel)
	local pill = C.panel({
		Name = name,
		Size = UDim2.fromScale(widthScale, 0.82),
		LayoutOrder = order,
		Parent = parent,
	}, 0.5)
	C.aspect(3.4).Parent = pill

	local icon = C.panel({
		Name = "Icon",
		BackgroundColor3 = iconColor,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(-0.06, 0.5),
		Size = UDim2.fromScale(0.36, 1.2),
		ZIndex = 2,
		Parent = pill,
	}, 0.5)
	C.aspect(1, Enum.DominantAxis.Height).Parent = icon
	local symbol = C.icon(emoji, {
		Name = "Emoji",
		Size = UDim2.fromScale(0.72, 0.72),
		Position = UDim2.fromScale(0.14, 0.14),
		ZIndex = 3,
		Parent = icon,
	}, { maxTextSize = 40, imageScale = 1.45 })
	-- mit eigenem Bild: farbigen Kreis weglassen, das Bild steht frei (wie bei Pet Simulator)
	if symbol:IsA("ImageLabel") then
		icon.BackgroundTransparency = 1
		for _, child in icon:GetChildren() do
			if child:IsA("UIStroke") or child:IsA("UIGradient") then
				child.Enabled = false
			end
		end
	end

	local value = C.label({
		Name = "Value",
		Text = "0",
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(0.62, 0.7),
		Position = UDim2.fromScale(0.33, 0.15),
		Parent = pill,
	}, { maxTextSize = 30 })

	return pill, value
end

local function buildTopBar(parent: Instance)
	local bar = C.new("Frame", {
		Name = "TopBar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 6),
		Size = UDim2.fromScale(0.94, 0.1),
		Parent = parent,
	}, {
		C.sizeLimit(Vector2.new(980, 66)),
		C.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0.025, 0),
		}),
	})

	-- Level-Abzeichen + XP-Balken
	local levelBox = C.new("Frame", {
		Name = "LevelBox",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(0.27, 1),
		LayoutOrder = 1,
		Parent = bar,
	}, { C.aspect(3.6) })

	local xpBar = C.panel({
		Name = "XPBar",
		BackgroundColor3 = Theme.Colors.XPBack,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0.18, 0.5),
		Size = UDim2.fromScale(0.8, 0.52),
		ClipsDescendants = true,
		Parent = levelBox,
	}, 0.5)
	local xpFill = C.new("Frame", {
		Name = "Fill",
		BackgroundColor3 = Theme.Colors.XPFill,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
		Parent = xpBar,
	}, { C.corner(0.5) })
	local xpLabel = C.label({
		Name = "XPText",
		Text = "0 / 0 XP",
		TextColor3 = Theme.Colors.TextOnColor,
		Size = UDim2.new(0.8, 0, 0.8, 0),
		Position = UDim2.fromScale(0.16, 0.1),
		ZIndex = 2,
		Parent = xpBar,
	}, { maxTextSize = 22, outline = true })

	local badge = C.panel({
		Name = "LevelBadge",
		BackgroundColor3 = Theme.Colors.Level,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromScale(0.3, 1),
		ZIndex = 3,
		Parent = levelBox,
	}, 0.5)
	C.aspect(1, Enum.DominantAxis.Height).Parent = badge
	local levelLabel = C.label({
		Name = "Level",
		Text = "1",
		TextColor3 = Theme.Colors.TextOnColor,
		Size = UDim2.fromScale(0.7, 0.62),
		Position = UDim2.fromScale(0.15, 0.24),
		ZIndex = 4,
		Parent = badge,
	}, { maxTextSize = 34, outline = true })
	C.label({
		Name = "Caption",
		Text = "LEVEL",
		TextColor3 = Theme.Colors.TextOnColor,
		Size = UDim2.fromScale(0.7, 0.2),
		Position = UDim2.fromScale(0.15, 0.06),
		ZIndex = 4,
		Parent = badge,
	}, { maxTextSize = 12 })

	local cashPill, cashLabel = buildPill(bar, "Cash", "💰", Theme.Colors.Cash, 0.22, 2)
	local toxinPill, toxinLabel = buildPill(bar, "Toxin", "🧪", Theme.Colors.Toxin, 0.18, 3)
	local ratingPill, ratingLabel = buildPill(bar, "Rating", "⭐", Theme.Colors.Star, 0.22, 4)
	ratingLabel.RichText = true

	ui.levelBadge = badge
	ui.levelLabel = levelLabel
	ui.xpFill = xpFill
	ui.xpLabel = xpLabel
	ui.cashPill = cashPill
	ui.cashLabel = cashLabel
	ui.toxinPill = toxinPill
	ui.toxinLabel = toxinLabel
	ui.ratingPill = ratingPill
	ui.ratingLabel = ratingLabel

	setCash = C.animatedNumber(cashLabel, NumberFormat.Compact)
	setToxin = C.animatedNumber(toxinLabel, NumberFormat.Compact)
end

---------------------------------------------------------------------
-- Untere Leiste
---------------------------------------------------------------------
local function buildBottomBar(parent: Instance)
	local bar = C.new("Frame", {
		Name = "BottomBar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -6),
		Size = UDim2.fromScale(0.7, 0.17),
		Parent = parent,
	}, {
		C.sizeLimit(Vector2.new(620, 104)),
		C.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Bottom,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0.025, 0),
		}),
	})

	for order, info in MENU_BUTTONS do
		C.button({
			Name = info.id,
			Emoji = info.emoji,
			Text = info.text,
			Color = (Theme.MenuColors :: any)[info.id],
			Size = UDim2.fromScale(0.18, 1),
			AspectRatio = 1,
			LayoutOrder = order,
			Parent = bar,
			OnClick = function()
				UIController.MenuButtonPressed:Fire(info.id)
				local handler = menuHandlers[info.id]
				if handler then
					handler()
				else
					UIController:ShowToast(("%s kommt in Phase %d."):format(info.text, info.phase), "info")
				end
			end,
		})
	end
	ui.bottomBar = bar
end

---------------------------------------------------------------------
-- Seiten-Buttons (oben links unter der Leiste: Aufträge, Rangliste, Robux …)
---------------------------------------------------------------------
local sideButtons: { [string]: TextButton } = {}

local function buildSideButtons(parent: Instance)
	ui.sideBar = C.new("Frame", {
		Name = "SideButtons",
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 8, 0.12, 8),
		Size = UDim2.fromScale(0.5, 0.1),
		Parent = parent,
	}, {
		C.sizeLimit(Vector2.new(420, 64)),
		C.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Left,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
	})
end

---------------------------------------------------------------------
-- Kamera-Buttons (rechts)
---------------------------------------------------------------------
local function buildCameraButtons(parent: Instance)
	local column = C.new("Frame", {
		Name = "CameraButtons",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromScale(0.07, 0.44),
		Parent = parent,
	}, {
		C.sizeLimit(Vector2.new(60, 270)),
		C.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Vertical,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0.03, 0),
		}),
	})

	local buttons = {
		{ name = "RotateLeft", text = "↺", action = function()
			CameraController:Rotate(-1)
		end },
		{ name = "RotateRight", text = "↻", action = function()
			CameraController:Rotate(1)
		end },
		{ name = "ZoomIn", text = "+", action = function()
			CameraController:ZoomBy(0.8)
		end },
		{ name = "ZoomOut", text = "−", action = function()
			CameraController:ZoomBy(1.25)
		end },
	}
	for order, info in buttons do
		C.button({
			Name = info.name,
			Emoji = info.text,
			Color = Theme.Colors.Neutral,
			Size = UDim2.fromScale(1, 0.23),
			AspectRatio = 1,
			LayoutOrder = order,
			Parent = column,
			OnClick = info.action,
		})
	end
end

---------------------------------------------------------------------
-- Kontext-Menü
---------------------------------------------------------------------
local function buildContextMenu(parent: Instance)
	local menu = C.panel({
		Name = "ContextMenu",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.79),
		Size = UDim2.fromScale(0.5, 0.24),
		Visible = false,
		Parent = parent,
	}, 0.12)
	C.sizeLimit(Vector2.new(520, 180), Vector2.new(240, 100)).Parent = menu

	local title = C.label({
		Name = "Title",
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.78, 0.26),
		Position = UDim2.fromScale(0.05, 0.07),
		Parent = menu,
	}, { maxTextSize = 30 })

	C.button({
		Name = "Close",
		Text = "✕",
		Color = Theme.Colors.Danger,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(0.97, 0.07),
		Size = UDim2.fromScale(0.2, 0.26),
		AspectRatio = 1,
		Parent = menu,
		OnClick = function()
			local callback = contextOnClosed
			UIController:HideContextMenu()
			if callback then
				callback()
			end
		end,
	})

	local description = C.label({
		Name = "Description",
		Text = "",
		Font = Theme.BodyFont,
		TextColor3 = Theme.Colors.TextMuted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		Size = UDim2.fromScale(0.9, 0.26),
		Position = UDim2.fromScale(0.05, 0.36),
		Parent = menu,
	}, { maxTextSize = 20 })

	local actions = C.new("Frame", {
		Name = "Actions",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(0.9, 0.28),
		Position = UDim2.fromScale(0.05, 0.66),
		Parent = menu,
	}, {
		C.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Left,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0.03, 0),
		}),
	})

	ui.contextMenu = menu
	ui.contextTitle = title
	ui.contextDescription = description
	ui.contextActions = actions
end

---------------------------------------------------------------------
-- Toasts
---------------------------------------------------------------------
local function buildToastContainer(parent: Instance)
	ui.toastContainer = C.new("Frame", {
		Name = "Toasts",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.13),
		Size = UDim2.fromScale(0.5, 0.3),
		Parent = parent,
	}, {
		C.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Vertical,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0.03, 0),
		}),
	})
end

---------------------------------------------------------------------
-- Bestätigungs-Dialog
---------------------------------------------------------------------
local function buildConfirmDialog(parent: Instance)
	local dim = C.new("TextButton", {
		Name = "ConfirmDim",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = parent,
	})
	local panel = C.panel({
		Name = "Dialog",
		Active = true, -- Klicks auf das Panel schließen den Dialog nicht
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.5, 0.36),
		Parent = dim,
	}, 0.12)
	C.sizeLimit(Vector2.new(460, 230), Vector2.new(240, 140)).Parent = panel

	local message = C.label({
		Name = "Message",
		Text = "",
		TextWrapped = true,
		Size = UDim2.fromScale(0.9, 0.5),
		Position = UDim2.fromScale(0.05, 0.08),
		Parent = panel,
	}, { maxTextSize = 28 })

	local yesButton = C.button({
		Name = "Yes",
		Text = "Ja",
		Color = Theme.Colors.Zombie,
		Size = UDim2.fromScale(0.4, 0.28),
		Position = UDim2.fromScale(0.06, 0.64),
		Parent = panel,
	})
	local noButton = C.button({
		Name = "No",
		Text = "Abbrechen",
		Color = Theme.Colors.Danger,
		Size = UDim2.fromScale(0.4, 0.28),
		Position = UDim2.fromScale(0.54, 0.64),
		Parent = panel,
	})

	ui.confirmDim = dim
	ui.confirmPanel = panel
	ui.confirmMessage = message
	ui.confirmYesLabel = yesButton:FindFirstChild("Label")

	local function close()
		ui.confirmCallback = nil
		C.popOut(panel, function()
			dim.Visible = false
		end)
	end
	yesButton.Activated:Connect(function()
		local callback = ui.confirmCallback
		close()
		if callback then
			callback()
		end
	end)
	noButton.Activated:Connect(close)
	dim.Activated:Connect(close)
end

---------------------------------------------------------------------
-- Ladebildschirm
---------------------------------------------------------------------
local LOADING_TIPS = {
	"Tipp: Zombies erholen sich im Zombie-Menü mit „Ausruhen“.",
	"Tipp: Gäste zahlen mehr, wenn sie ihr Wunschgericht bekommen.",
	"Tipp: In der Sammelwelt bauen deine Pets Zutaten ab.",
	"Tipp: 3 gleiche Pets verschmelzen zu einem goldenen.",
	"Tipp: Hilf Freunden in ihrem Café – das gibt Trinkgeld!",
	"Tipp: Alle 15 Minuten erscheint ein Boss in der Boss-Ruine.",
}

local function buildLoadingScreen()
	local gui = C.new("ScreenGui", {
		Name = "LoadingScreen",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 100,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	local background = C.new("Frame", {
		Name = "Background",
		BackgroundColor3 = Theme.Colors.LoadingBackground,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Parent = gui,
	})
	-- Eigenes Bild (Assets/UIIcons/uiLoading), sonst der wippende Zombie
	local image = UIIcons.ImageForKey("uiLoading")
	local zombie: TextLabel? = nil
	if image then
		C.new("ImageLabel", {
			Name = "Picture",
			BackgroundTransparency = 1,
			Image = image,
			ScaleType = Enum.ScaleType.Crop,
			Size = UDim2.fromScale(1, 1),
			Parent = background,
		})
		-- dunkler Verlauf unten, damit Balken und Text gut lesbar sind
		C.new("Frame", {
			Name = "Shade",
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.fromScale(1, 0.35),
			Parent = background,
		}, { C.new("UIGradient", { Transparency = NumberSequence.new(1, 0.25), Rotation = 90 }) })
	else
		zombie = C.label({
			Name = "Mascot",
			Text = "🧟",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.36),
			Size = UDim2.fromScale(0.3, 0.2),
			Parent = background,
		}, { maxTextSize = 100 })
	end
	C.label({
		Name = "Title",
		Text = "Zombie-Café",
		TextColor3 = Theme.Colors.Toxin,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, if image then 0.12 else 0.55),
		Size = UDim2.fromScale(0.7, 0.13),
		Parent = background,
	}, { maxTextSize = 90, outline = true })

	-- Ladebalken
	local barBack = C.new("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.84),
		Size = UDim2.fromScale(0.6, 0.045),
		BackgroundColor3 = Color3.fromRGB(30, 30, 40),
		BorderSizePixel = 0,
		Parent = background,
	}, {
		C.corner(0.5),
		C.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 3 }),
		C.sizeLimit(Vector2.new(700, 34)),
	})
	local fill = C.new("Frame", {
		Name = "Fill",
		BackgroundColor3 = Theme.Colors.Toxin,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
		Parent = barBack,
	}, {
		C.corner(0.5),
		C.new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(190, 255, 120), Color3.fromRGB(90, 200, 60)), Rotation = 90 }),
	})
	local percent = C.label({
		Name = "Percent",
		Text = "0 %",
		TextColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromScale(1, 0.9),
		Position = UDim2.fromScale(0, 0.05),
		ZIndex = 3,
		Parent = barBack,
	}, { maxTextSize = 22, outline = true })
	local subtitle = C.label({
		Name = "Subtitle",
		Text = "Café wird aufgeschlossen",
		TextColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.77),
		Size = UDim2.fromScale(0.6, 0.05),
		Parent = background,
	}, { maxTextSize = 28, outline = true })
	local tip = C.label({
		Name = "Tip",
		Text = LOADING_TIPS[math.random(1, #LOADING_TIPS)],
		Font = Theme.BodyFont,
		TextColor3 = Color3.fromRGB(230, 230, 230),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.92),
		Size = UDim2.fromScale(0.8, 0.04),
		Parent = background,
	}, { maxTextSize = 20, outline = true })

	gui.Parent = playerGui
	ui.loadingGui = gui
	ui.loadingBackground = background
	ui.loadingTarget = 0.1 -- Ziel des Balkens (0..1), wird von UIController:Start erhöht

	-- Balken läuft weich zum Ziel und kriecht langsam weiter, Punkte, Tipps, wippender Zombie
	local baseText = "Café wird aufgeschlossen"
	local startedAt = os.clock()
	local shown = 0
	task.spawn(function()
		local dots, ticks = 0, 0
		while gui.Parent do
			ticks += 1
			local target = ui.loadingTarget or 1
			-- nie ganz ans nächste Ziel heran, solange noch geladen wird
			local creep = math.min(target + 0.08, 0.97)
			shown += (creep - shown) * (if shown < target then 0.25 else 0.02)
			fill.Size = UDim2.fromScale(math.clamp(shown, 0, 1), 1)
			percent.Text = ("%d %%"):format(math.floor(math.clamp(shown, 0, 1) * 100))
			if ticks % 4 == 0 then
				dots = dots % 3 + 1
				if os.clock() - startedAt > 30 then
					baseText = "Das dauert länger als sonst"
				end
				subtitle.Text = baseText .. string.rep(".", dots)
				local mascot = zombie
				if mascot then
					mascot.Rotation = if dots % 2 == 0 then -8 else 8
				end
			end
			if ticks % 40 == 0 then
				tip.Text = LOADING_TIPS[math.random(1, #LOADING_TIPS)]
			end
			task.wait(0.1)
		end
	end)
end

local function hideLoadingScreen()
	local background = ui.loadingBackground
	local gui = ui.loadingGui
	if not background or not gui then
		return
	end
	-- Balken noch kurz voll zeigen
	ui.loadingTarget = 1
	local bar = background:FindFirstChild("Bar")
	local fill = bar and bar:FindFirstChild("Fill")
	if fill and fill:IsA("GuiObject") then
		fill.Size = UDim2.fromScale(1, 1)
	end
	local percent = bar and bar:FindFirstChild("Percent")
	if percent and percent:IsA("TextLabel") then
		percent.Text = "100 %"
	end
	ui.loadingBackground = nil
	ui.loadingGui = nil
	task.delay(0.35, function()
		C.fadeOutAndDestroy(background)
		task.delay(Theme.Tween.Fade.Time + 0.1, function()
			gui:Destroy()
		end)
	end)
end

---------------------------------------------------------------------
-- Daten -> Anzeige
---------------------------------------------------------------------
local function updateLevel(animate: boolean)
	local level = DataController:Get("level") or 1
	local xp = DataController:Get("xp") or 0

	ui.levelLabel.Text = tostring(level)
	if lastLevel and level > lastLevel then
		C.bump(ui.levelBadge, 0.3)
	end
	lastLevel = level

	local ratio: number
	if level >= Levels.MaxLevel then
		ratio = 1
		ui.xpLabel.Text = "MAX"
	else
		local needed = Levels.GetXPForNextLevel(level)
		ratio = math.clamp(xp / needed, 0, 1)
		ui.xpLabel.Text = ("%s / %s XP"):format(NumberFormat.Compact(xp), NumberFormat.Compact(needed))
	end

	local goal = { Size = UDim2.fromScale(ratio, 1) }
	if animate then
		TweenService:Create(ui.xpFill, Theme.Tween.Bar, goal):Play()
	else
		ui.xpFill.Size = goal.Size
	end
end

local function updateRating(rating: number)
	ui.ratingLabel.Text = starsRichText(rating)
end

-- Ersatz-Anzeige im Cash-Feld (z. B. Kürbistaler im Event-Raum). nil = normales Cash
local cashOverride: (() -> number)? = nil

local function updateCash(value: number, instant: boolean)
	if cashOverride then
		return
	end
	setCash(value, instant)
	if not instant and lastCash and value ~= lastCash then
		flashText(ui.cashLabel, value > lastCash)
		C.bump(ui.cashPill)
	end
	lastCash = value
end

local function updateToxin(value: number, instant: boolean)
	setToxin(value, instant)
	if not instant and lastToxin and value ~= lastToxin then
		flashText(ui.toxinLabel, value > lastToxin)
		C.bump(ui.toxinPill)
	end
	lastToxin = value
end

local function refreshAll(data: { [string]: any })
	updateCash(data.cash or 0, true)
	updateToxin(data.toxin or 0, true)
	updateLevel(false)
	updateRating(data.cafeRating or 0)
end

local function onDataChanged(key: string, value: any)
	if key == "cash" and type(value) == "number" then
		updateCash(value, false)
	elseif key == "toxin" and type(value) == "number" then
		updateToxin(value, false)
	elseif key == "xp" or key == "level" then
		updateLevel(true)
	elseif key == "cafeRating" and type(value) == "number" then
		updateRating(value)
		C.bump(ui.ratingPill)
	end
end

---------------------------------------------------------------------
-- Öffentliche API
---------------------------------------------------------------------

-- Ersetzt den Standard-Hinweis "kommt in Phase X" durch eine echte Aktion
function UIController:RegisterMenuHandler(id: string, handler: () -> ())
	menuHandlers[id] = handler
end

-- Öffnet ein Menü so, als wäre der Button gedrückt worden (z. B. Shop aus dem Bau-Modus)
function UIController:OpenMenu(id: string)
	local handler = menuHandlers[id]
	if handler then
		handler()
	end
end

-- Kleiner runder Knopf oben links (Aufträge, Rangliste, Robux-Shop, Musik …)
function UIController:AddSideButton(id: string, emoji: string, color: Color3, order: number, onClick: () -> ()): TextButton
	local button = C.button({
		Name = id,
		Emoji = emoji,
		Color = color,
		Size = UDim2.fromScale(1, 1),
		AspectRatio = 1,
		LayoutOrder = order,
		Parent = ui.sideBar,
		OnClick = onClick,
	})
	sideButtons[id] = button
	return button
end

-- Roter Zähler am Seiten-Knopf (0 = ausblenden)
function UIController:SetSideBadge(id: string, count: number)
	local button = sideButtons[id]
	if not button then
		return
	end
	local badge = button:FindFirstChild("Badge") :: Frame?
	if count <= 0 then
		if badge then
			badge.Visible = false
		end
		return
	end
	if not badge then
		local created = C.panel({
			Name = "Badge",
			BackgroundColor3 = Theme.Colors.Danger,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.88, 0.12),
			Size = UDim2.fromScale(0.45, 0.45),
			ZIndex = 6,
			Parent = button,
		}, 0.5)
		C.label({ Name = "Count", Text = "", TextColor3 = Theme.Colors.TextOnColor, ZIndex = 7, Parent = created }, { maxTextSize = 18 })
		badge = created
	end
	local frame = badge :: Frame
	frame.Visible = true
	local label = frame:FindFirstChild("Count") :: TextLabel?
	if label then
		label.Text = if count > 9 then "9+" else tostring(count)
	end
end

-- Emoji eines Seiten-Knopfs ändern (z. B. 🔊/🔇)
-- Cash-Feld zeigt stattdessen eine andere Währung (getter liefert den Wert), z. B. im Event-Raum
function UIController:SetCashOverride(getter: (() -> number)?, emoji: string?, color: Color3?)
	cashOverride = getter
	local pill = ui.cashPill
	local icon = pill and pill:FindFirstChild("Icon")
	if icon and icon:IsA("Frame") then
		local normal = icon:FindFirstChild("Emoji")
		local alt = icon:FindFirstChild("AltEmoji") :: TextLabel?
		if getter then
			if not alt then
				alt = C.label({ Name = "AltEmoji", Text = "", Size = UDim2.fromScale(0.72, 0.72), Position = UDim2.fromScale(0.14, 0.14), ZIndex = 3, Parent = icon }, { maxTextSize = 40 })
			end
			local altLabel = alt :: TextLabel
			altLabel.Text = emoji or "?"
			altLabel.Visible = true
			if normal and normal:IsA("GuiObject") then
				normal.Visible = false
			end
			icon.BackgroundColor3 = color or Theme.Colors.Cash
		else
			if alt then
				alt.Visible = false
			end
			if normal and normal:IsA("GuiObject") then
				normal.Visible = true
			end
			icon.BackgroundColor3 = Theme.Colors.Cash
		end
	end
	lastCash = nil
	if getter then
		setCash(getter(), true)
	else
		setCash(DataController:Get("cash") or 0, true)
		lastCash = DataController:Get("cash") or 0
	end
end

-- Ersatz-Wert neu anzeigen (mit kleinem Hüpfer, wenn er sich ändert)
function UIController:RefreshCashOverride()
	local getter = cashOverride
	if not getter then
		return
	end
	local value = getter()
	setCash(value, false)
	if lastCash and value ~= lastCash then
		flashText(ui.cashLabel, value > lastCash)
		C.bump(ui.cashPill)
	end
	lastCash = value
end

function UIController:SetSideEmoji(id: string, emoji: string)
	local button = sideButtons[id]
	local label = button and button:FindFirstChild("Emoji")
	if label and label:IsA("TextLabel") then
		label.Text = emoji
	elseif label and label:IsA("ImageLabel") then
		label.Image = UIIcons.ImageFor(emoji) or label.Image
	end
end

-- Seiten-Knöpfe ein-/ausblenden (z. B. beim Besuchen)
function UIController:SetSideBarVisible(visible: boolean)
	if ui.sideBar then
		ui.sideBar.Visible = visible
	end
end

-- Untere Menüleiste ein-/ausblenden (z. B. im Bau-Modus)
function UIController:SetBottomBarVisible(visible: boolean)
	local bar = ui.bottomBar
	if not bar then
		return
	end
	if visible then
		C.popIn(bar)
	else
		bar.Visible = false
	end
end

-- Ja/Nein-Abfrage. onConfirm wird nur bei "Ja" aufgerufen.
function UIController:Confirm(message: string, onConfirm: () -> (), confirmLabel: string?)
	ui.confirmMessage.Text = message
	if ui.confirmYesLabel then
		ui.confirmYesLabel.Text = confirmLabel or "Ja"
	end
	ui.confirmCallback = onConfirm
	ui.confirmDim.Visible = true
	C.popIn(ui.confirmPanel)
end

function UIController:ShowContextMenu(info: ContextInfo)
	local menu: Frame = ui.contextMenu
	ui.contextTitle.Text = info.title
	ui.contextDescription.Text = info.description or ""

	local actionsFrame: Frame = ui.contextActions
	for _, child in actionsFrame:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end
	local actions = info.actions or {}
	for index, action in actions do
		C.button({
			Name = "Action" .. index,
			Text = action.label,
			Color = action.color or Theme.Colors.Primary,
			Size = UDim2.fromScale(0.31, 1),
			LayoutOrder = index,
			Parent = actionsFrame,
			OnClick = action.callback,
		})
	end
	actionsFrame.Visible = #actions > 0

	contextOnClosed = info.onClosed
	C.popIn(menu)
end

function UIController:HideContextMenu()
	contextOnClosed = nil
	local menu: Frame = ui.contextMenu
	if menu and menu.Visible then
		C.popOut(menu)
	end
end

function UIController:IsContextMenuOpen(): boolean
	return ui.contextMenu ~= nil and ui.contextMenu.Visible
end

-- kind: "info" | "success" | "warning" | "error" | "levelup"
function UIController:ShowToast(message: string, kind: string?)
	local container = ui.toastContainer
	if not container then
		return
	end
	local toastKind = kind or "info"
	local color = (Theme.ToastColors :: any)[toastKind] or Theme.Colors.Panel
	local isLight = toastKind == "info"

	-- Zu viele Toasts: ältesten sofort entfernen
	if #toasts >= MAX_TOASTS then
		local oldest = table.remove(toasts, 1)
		if oldest then
			oldest:Destroy()
		end
	end

	toastCounter += 1
	local toast = C.panel({
		Name = "Toast",
		BackgroundColor3 = color,
		Size = UDim2.fromScale(1, 0.22),
		LayoutOrder = toastCounter,
		Parent = container,
	}, 0.4)
	C.sizeLimit(Vector2.new(480, 46)).Parent = toast
	C.label({
		Name = "Message",
		Text = message,
		TextColor3 = if isLight then Theme.Colors.Text else Theme.Colors.TextOnColor,
		Size = UDim2.fromScale(0.92, 0.7),
		Position = UDim2.fromScale(0.04, 0.15),
		Parent = toast,
	}, { maxTextSize = 24, outline = not isLight })

	table.insert(toasts, toast)
	C.popIn(toast)

	task.delay(TOAST_DURATION, function()
		local index = table.find(toasts, toast)
		if index then
			table.remove(toasts, index)
		end
		if toast.Parent then
			C.fadeOutAndDestroy(toast)
		end
	end)
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function UIController:Init()
	cloneStarterGuis()
	buildLoadingScreen()

	local hud = C.new("ScreenGui", {
		Name = "HUD",
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 1,
	})
	buildTopBar(hud)
	buildBottomBar(hud)
	buildSideButtons(hud)
	buildCameraButtons(hud)
	buildContextMenu(hud)
	hud.Parent = playerGui
	ui.hud = hud

	-- Dialoge und Hinweise liegen über allen anderen Fenstern (Shop usw.)
	local dialogs = C.new("ScreenGui", {
		Name = "Dialogs",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 30,
	})
	buildConfirmDialog(dialogs)
	dialogs.Parent = playerGui

	local overlay = C.new("ScreenGui", {
		Name = "Overlay",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 40,
	})
	buildToastContainer(overlay)
	overlay.Parent = playerGui
end

function UIController:Start()
	local dataReady = false
	local plotReady = false
	local contentReady = false
	local function checkReady()
		ui.loadingTarget = (if dataReady then 0.35 else 0.1) + (if plotReady then 0.35 else 0) + (if contentReady then 0.3 else 0)
		if dataReady and plotReady and contentReady then
			hideLoadingScreen()
		end
	end

	DataController:OnLoaded(function(data)
		refreshAll(data)
		dataReady = true
		checkReady()
	end)
	DataController.Changed:Connect(onDataChanged)

	CameraController:OnPlotReady(function()
		plotReady = true
		checkReady()
		-- Modelle und Bilder des eigenen Cafés vorladen, damit es fertig dasteht (max. 15 s)
		task.spawn(function()
			local plots = workspace:FindFirstChild("Plots")
			local own: Instance? = nil
			for _, plot in (if plots then plots:GetChildren() else {}) do
				if plot:GetAttribute("OwnerUserId") == Players.LocalPlayer.UserId then
					own = plot
				end
			end
			local done = false
			task.delay(15, function()
				if not done then
					done = true
					contentReady = true
					checkReady()
				end
			end)
			if own then
				pcall(function()
					ContentProvider:PreloadAsync({ own })
				end)
			end
			if not done then
				done = true
				contentReady = true
				checkReady()
			end
		end)
	end)

	Net.Event("Notify").OnClientEvent:Connect(function(message: any, kind: any)
		if type(message) == "string" then
			UIController:ShowToast(message, if type(kind) == "string" then kind else nil)
		end
	end)
end

return UIController
]=])

if type(recording) == "string" then
	pcall(function()
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end)
end
print(("[Installer] Teil 16/17 fertig: %d Skripte installiert, %d Fehler"):format(installed, failed))
