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
