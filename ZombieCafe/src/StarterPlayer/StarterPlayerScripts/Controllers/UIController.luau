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
