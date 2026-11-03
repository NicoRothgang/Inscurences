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
