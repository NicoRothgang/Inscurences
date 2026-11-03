--!strict
--[[
	ExtrasController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/ExtrasController

	Kleinere Extras:
	  - 💎 Robux-Shop (Knopf oben links): Gamepässe und Entwicklerprodukte aus Configs/Monetization
	  - Event-Banner unter der oberen Leiste, solange ein Saison-Event läuft (Configs/Events)
	  - Hintergrundmusik (Configs/Music) mit 🔊/🔇-Knopf (gespeichert in data.settings.music)
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local Monetization = require(Configs:WaitForChild("Monetization") :: ModuleScript)
local Events = require(Configs:WaitForChild("Events") :: ModuleScript)
local Music = require(Configs:WaitForChild("Music") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local Window = require(UIFolder:WaitForChild("Window") :: ModuleScript)
local Request = require(UIFolder:WaitForChild("Request") :: ModuleScript)
local DataController = require(script.Parent:WaitForChild("DataController") :: ModuleScript)
local UIController = require(script.Parent:WaitForChild("UIController") :: ModuleScript)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

local ExtrasController = {}

local ROBUX_COLOR = Color3.fromRGB(80, 200, 120)

local storeWindow: any
local storeList: ScrollingFrame

---------------------------------------------------------------------
-- Robux-Shop
---------------------------------------------------------------------
local function storeCard(order: number, entry: any, isPass: boolean)
	local owned = isPass and player:GetAttribute("Pass_" .. entry.key) == true
	local available = entry.id ~= 0
	local card = C.panel({ Name = "Card", LayoutOrder = order, Parent = storeList }, 0.1)
	C.styleTile(card, if owned then Theme.Colors.Zombie else ROBUX_COLOR, owned)
	local icon = C.icon(entry.icon, { Size = UDim2.fromScale(0.74, 0.32), Position = UDim2.fromScale(0.13, 0.03), ZIndex = 2, Parent = card }, { maxTextSize = 60, imageScale = 1.1, imageKey = "store_" .. tostring(entry.key) })
	C.hoverWiggle(card, icon)
	C.bold({ Text = entry.name, Size = UDim2.fromScale(0.92, 0.13), Position = UDim2.fromScale(0.04, 0.36), ZIndex = 2, Parent = card }, 22)
	C.label({
		ZIndex = 2,
		Text = entry.description,
		Font = Theme.BodyFont,
		TextColor3 = C.NAVY:Lerp(Color3.new(1, 1, 1), 0.2),
		TextWrapped = true,
		Size = UDim2.fromScale(0.92, 0.26),
		Position = UDim2.fromScale(0.04, 0.5),
		Parent = card,
	}, { maxTextSize = 15 })
	C.button({
		Text = if owned then "✔ Gekauft" elseif not available then "Bald verfügbar" else ("R$ %d"):format(entry.robux),
		Color = if owned or not available then Theme.Colors.Neutral else ROBUX_COLOR,
		Size = UDim2.fromScale(0.86, 0.15),
		Position = UDim2.fromScale(0.07, 0.8),
		Parent = card,
		OnClick = function()
			if owned then
				return
			end
			if not available then
				UIController:ShowToast("Dieses Angebot ist noch nicht eingerichtet", "info")
				return
			end
			local ok = pcall(function()
				if isPass then
					MarketplaceService:PromptGamePassPurchase(player, entry.id)
				else
					MarketplaceService:PromptProductPurchase(player, entry.id)
				end
			end)
			if not ok then
				UIController:ShowToast("Kauf gerade nicht möglich", "error")
			end
		end,
	})
end

local function refreshStore()
	if not storeWindow or not storeWindow:IsOpen() then
		return
	end
	C.clear(storeList)
	local order = 0
	for _, pass in Monetization.SortedPasses() do
		order += 1
		storeCard(order, pass, true)
	end
	for _, product in Monetization.SortedProducts() do
		if not product.storeHidden then
			order += 1
			storeCard(order, product, false)
		end
	end
end

local function buildStore()
	storeWindow = Window.new("RobuxStore", "💎 Robux-Shop", { color = ROBUX_COLOR })
	C.label({
		Text = "Alles hier ist freiwillig – das Spiel ist auch ohne komplett spielbar. Danke für deine Unterstützung! 💚",
		Font = Theme.BodyFont,
		TextColor3 = Theme.Colors.TextMuted,
		TextWrapped = true,
		Size = UDim2.fromScale(1, 0.1),
		Parent = storeWindow.content,
	}, { maxTextSize = 18 })
	local holder = C.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0, 0.12),
		Size = UDim2.fromScale(1, 0.88),
		Parent = storeWindow.content,
	})
	storeList = C.autoGrid(holder, 160, 0.8)
end

---------------------------------------------------------------------
-- Event-Banner
---------------------------------------------------------------------
local function buildEventBanner()
	local event = Events.GetActive(os.time())
	if not event then
		return
	end
	local gui = C.new("ScreenGui", {
		Name = "EventBanner",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 2,
		Parent = playerGui,
	})
	local banner = C.panel({
		Name = "Banner",
		BackgroundColor3 = event.color,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0.12, 8),
		Size = UDim2.fromScale(0.34, 0.075),
		Parent = gui,
	}, 0.4)
	C.sizeLimit(Vector2.new(360, 48)).Parent = banner
	C.label({
		Text = ("%s %s läuft! Tippen für Infos"):format(event.icon, event.name),
		TextColor3 = Theme.Colors.TextOnColor,
		Size = UDim2.fromScale(0.94, 0.8),
		Position = UDim2.fromScale(0.03, 0.1),
		Parent = banner,
	}, { maxTextSize = 20, outline = true })
	local button = C.new("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = banner })
	button.Activated:Connect(function()
		UIController:ShowToast(("%s %s – %s Event-Rezepte findest du im Kochbuch unter 🎉 Event."):format(event.icon, event.name, event.description), "info")
	end)
	-- nach ein paar Sekunden ausblenden (Infos gibt es im Kochbuch unter 🎉 Event)
	task.delay(8, function()
		if gui.Parent then
			C.fadeOutAndDestroy(banner)
		end
	end)
end

---------------------------------------------------------------------
-- Musik
---------------------------------------------------------------------
local musicSound: Sound? = nil
local trackIndex = 0

local function musicEnabled(): boolean
	local settings = DataController:Get("settings")
	return not (type(settings) == "table" and settings.music == false)
end

local function playNext()
	local sound = musicSound
	if not sound or #Music.Tracks == 0 then
		return
	end
	trackIndex = trackIndex % #Music.Tracks + 1
	sound.SoundId = Music.Tracks[trackIndex]
	if musicEnabled() then
		sound:Play()
	end
end

local function applyMusicSetting()
	local enabled = musicEnabled()
	UIController:SetSideEmoji("Music", if enabled then "🔊" else "🔇")
	local sound = musicSound
	if not sound then
		return
	end
	if enabled and not sound.IsPlaying then
		if sound.SoundId == "" then
			playNext()
		else
			sound:Resume()
		end
	elseif not enabled and sound.IsPlaying then
		sound:Pause()
	end
end

local function setupMusic()
	if #Music.Tracks > 0 then
		local sound = Instance.new("Sound")
		sound.Name = "BackgroundMusic"
		sound.Volume = Music.Volume
		sound.Looped = #Music.Tracks == 1
		sound.Parent = SoundService
		sound.Ended:Connect(playNext)
		musicSound = sound
	end
	UIController:AddSideButton("Music", "🔊", Theme.Colors.Neutral, 9, function()
		Request.Toast("SetSetting", "music", not musicEnabled())
	end)
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function ExtrasController:Init()
	buildStore()
end

function ExtrasController:Start()
	UIController:AddSideButton("Store", "💎", ROBUX_COLOR, 3, function()
		storeWindow:Open()
		refreshStore()
	end)
	setupMusic()
	buildEventBanner()
	-- Café öffnen/schließen (Pause): 🔓 = offen, 🔒 = geschlossen
	local function cafeClosed(): boolean
		local settings = DataController:Get("settings")
		return type(settings) == "table" and settings.cafeClosed == true
	end
	local function applyCafeButton()
		UIController:SetSideEmoji("CafeOpen", if cafeClosed() then "🔒" else "🔓")
	end
	UIController:AddSideButton("CafeOpen", "🔓", Color3.fromRGB(200, 120, 70), 8, function()
		if cafeClosed() then
			Request.Toast("SetSetting", "cafeClosed", false)
		else
			UIController:Confirm(
				"Café schließen?\nEs kommen keine neuen Gäste, wartende Gäste gehen (ohne Stern-Abzug) und alle Zombies ruhen sich aus.\nKochen geht trotzdem: dein Koch wird dafür kurz geweckt.",
				function()
					Request.Toast("SetSetting", "cafeClosed", true)
				end,
				"Schließen"
			)
		end
	end)
	DataController:OnLoaded(function()
		applyMusicSetting()
		applyCafeButton()
	end)
	DataController.Changed:Connect(function(key: string)
		if key == "settings" then
			applyMusicSetting()
			applyCafeButton()
		end
	end)
	-- Gekaufte Gamepässe sofort im Shop anzeigen
	player.AttributeChanged:Connect(function(name: string)
		if string.sub(name, 1, 5) == "Pass_" then
			refreshStore()
		end
	end)
end

return ExtrasController
