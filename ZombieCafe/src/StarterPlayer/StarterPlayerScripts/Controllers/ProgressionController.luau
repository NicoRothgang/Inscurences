--!strict
--[[
	ProgressionController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/ProgressionController

	  - Stammgast-Bonus: Fenster beim Einloggen, wenn die tägliche Belohnung bereitliegt
	  - Level-Up-Fenster mit allem, was neu freigeschaltet wurde
	  - Tutorial-Leiste (Configs/Tutorial), prüft die Bedingungen und meldet Fortschritt
	  - Toxin-Destille: Anzeige (Vorrat/Timer), Antippen = einsammeln
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local Daily = require(Configs:WaitForChild("Daily") :: ModuleScript)
local Tutorial = require(Configs:WaitForChild("Tutorial") :: ModuleScript)
local Recipes = require(Configs:WaitForChild("Recipes") :: ModuleScript)
local Furniture = require(Configs:WaitForChild("Furniture") :: ModuleScript)
local Economy = require(Configs:WaitForChild("Economy") :: ModuleScript)
local Raids = require(Configs:WaitForChild("Raids") :: ModuleScript)
local ZombieStats = require(Configs:WaitForChild("ZombieStats") :: ModuleScript)
local NumberFormat = require(Shared:WaitForChild("Util"):WaitForChild("NumberFormat") :: ModuleScript)
local UIIcons = require(Configs:WaitForChild("UIIcons") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local Window = require(UIFolder:WaitForChild("Window") :: ModuleScript)
local Request = require(UIFolder:WaitForChild("Request") :: ModuleScript)
local DataController = require(script.Parent:WaitForChild("DataController") :: ModuleScript)
local CameraController = require(script.Parent:WaitForChild("CameraController") :: ModuleScript)
local UIController = require(script.Parent:WaitForChild("UIController") :: ModuleScript)
local SelectionController = require(script.Parent:WaitForChild("SelectionController") :: ModuleScript)

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

local ProgressionController = {}

local dailyWindow: any
local levelWindow: any
local levelText: TextLabel
local tutorialPanel: Frame
local tutorialText: TextLabel
local tutorialButton: TextButton
local tutorialBaseline = { served = 0, zombies = 0, step = 0 }
local advancing = false
local lastLevel: number? = nil

type GeneratorOverlay = { model: Model, gui: BillboardGui, label: TextLabel }
local generatorOverlays: { [Model]: GeneratorOverlay } = {}

---------------------------------------------------------------------
-- Stammgast-Bonus
---------------------------------------------------------------------
local function today(): number
	return Daily.DayNumber(math.floor(Workspace:GetServerTimeNow()))
end

local function dailyAvailable(): boolean
	local daily = DataController:Get("daily")
	return daily ~= nil and daily.lastClaimDay < today()
end

-- Stil wie die Pet-Kacheln: dicke weiße Schrift mit dunkler Kontur
local NAVY = Color3.fromRGB(28, 32, 58)
local function bold(props: { [string]: any }, maxSize: number, strokeThickness: number?): TextLabel
	if props.TextColor3 == nil then
		props.TextColor3 = Color3.new(1, 1, 1)
	end
	local label = C.label(props, { maxTextSize = maxSize })
	C.new("UIStroke", {
		Color = NAVY,
		Thickness = strokeThickness or 2.5,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		LineJoinMode = Enum.LineJoinMode.Round,
		Parent = label,
	})
	return label
end

local CASH_TINT = Color3.fromRGB(255, 205, 70)
local TOXIN_TINT = Color3.fromRGB(120, 220, 90)
local JACKPOT_TINT = Color3.fromRGB(255, 170, 40)
local CLAIMED_TINT = Color3.fromRGB(150, 150, 165)

-- Animationen, solange das Fenster offen ist
local dailyPulse: GuiObject? = nil -- Kachel von heute (pulsiert)
local dailyRays: { GuiObject } = {} -- drehende Strahlen hinter Tag 7
local dailyTimer: TextLabel? = nil -- Countdown bis zum nächsten Bonus
local dailyClaiming = false

local function secondsToNextDay(): number
	local now = Workspace:GetServerTimeNow()
	return math.max(0, 86400 - (now % 86400))
end

local function clockText(seconds: number): string
	local s = math.floor(seconds)
	return ("%02d:%02d:%02d"):format(s // 3600, (s % 3600) // 60, s % 60)
end

local renderDaily: () -> ()

local function claimDaily()
	if dailyClaiming or not dailyAvailable() then
		return
	end
	dailyClaiming = true
	task.spawn(function()
		local ok = Request.Toast("ClaimDaily")
		dailyClaiming = false
		if ok then
			-- der Haken erscheint über DataController.Changed("daily"); kurz zeigen, dann schließen
			task.wait(1.6)
			dailyWindow:Close()
		end
	end)
end

local function dailyTile(day: number, reward: any, state: string, parent: Instance)
	local jackpot = day == #Daily.Rewards
	local tint = if state == "claimed" then CLAIMED_TINT
		elseif jackpot then JACKPOT_TINT
		elseif reward.toxin > 0 then TOXIN_TINT
		else CASH_TINT
	local tile: TextButton = C.new("TextButton", {
		Name = "Day" .. day,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = day,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Size = UDim2.fromScale(if jackpot then 0.205 else 0.118, 1),
		Parent = parent,
	}, {
		C.corner(0.14),
		C.new("UIStroke", {
			Name = "Border",
			Color = if state == "today" then Color3.fromRGB(70, 220, 90) else tint:Lerp(NAVY, 0.4),
			Thickness = if state == "today" then 5 else 3,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		C.new("UIGradient", {
			Color = ColorSequence.new(tint:Lerp(Color3.new(1, 1, 1), 0.8), tint:Lerp(Color3.new(1, 1, 1), 0.2)),
			Rotation = 90,
		}),
	})
	-- Strahlen hinter dem Jackpot
	if jackpot and state ~= "claimed" then
		local raysImage = UIIcons.ImageForKey("uiRays")
		if raysImage then
			table.insert(dailyRays, C.new("ImageLabel", {
				Name = "Rays",
				BackgroundTransparency = 1,
				Image = raysImage,
				ImageColor3 = Color3.fromRGB(255, 240, 150),
				ImageTransparency = 0.2,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.48),
				Size = UDim2.fromScale(1.6, 1.6),
				SizeConstraint = Enum.SizeConstraint.RelativeXX,
				ZIndex = 1,
				Parent = tile,
			}))
		end
	end
	-- "Tag N" oben
	bold({
		Text = if jackpot then "⭐ Tag " .. day .. ": Jackpot! ⭐" else "Tag " .. day,
		Size = UDim2.fromScale(0.9, 0.16),
		Position = UDim2.fromScale(0.05, 0.04),
		ZIndex = 3,
		Parent = tile,
	}, 22)
	-- Belohnungs-Bild(er) in der Mitte (Tag 7: Geldsack und Trank nebeneinander, größer)
	local icons = {}
	if reward.cash > 0 then
		table.insert(icons, "💰")
	end
	if reward.toxin > 0 then
		table.insert(icons, "🧪")
	end
	for index, emoji in icons do
		local width = 0.84 / #icons
		C.icon(emoji, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.08 + width * (index - 0.5), 0.46),
			Size = UDim2.fromScale(width, if jackpot then 0.46 else 0.4),
			ZIndex = 3,
			Parent = tile,
		}, { maxTextSize = 64, imageScale = 1.15 })
	end
	-- Menge unten: kleines Symbol + dicke Zahl (über dem HEUTE-Band)
	local amountRow = C.new("Frame", {
		Name = "Amount",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, if state == "today" then 0.66 else 0.72),
		Size = UDim2.fromScale(0.94, 0.17),
		ZIndex = 3,
		Parent = tile,
	}, {
		C.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0.03, 0),
		}),
	})
	local amounts = {}
	if reward.cash > 0 then
		table.insert(amounts, { "💰", NumberFormat.Compact(reward.cash) })
	end
	if reward.toxin > 0 then
		table.insert(amounts, { "🧪", tostring(reward.toxin) })
	end
	for index, entry in amounts do
		local holder = C.new("Frame", {
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = index,
			ZIndex = 3,
			Parent = amountRow,
		}, {
			C.new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 2),
			}),
		})
		C.icon(entry[1], {
			Size = UDim2.fromScale(1, 1),
			SizeConstraint = Enum.SizeConstraint.RelativeYY,
			LayoutOrder = 1,
			ZIndex = 3,
			Parent = holder,
		}, { maxTextSize = 22, imageScale = 1 })
		local number = bold({
			Text = entry[2],
			AutomaticSize = Enum.AutomaticSize.X,
			TextScaled = false,
			TextSize = 22,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
			ZIndex = 3,
			Parent = holder,
		}, 22, 2.5)
		number.TextXAlignment = Enum.TextXAlignment.Left
	end
	-- Zustände
	if state == "claimed" then
		C.new("Frame", {
			Name = "Done",
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.55,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 4,
			Parent = tile,
		})
		C.label({
			Text = "✅",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.47),
			Size = UDim2.fromScale(0.7, 0.4),
			ZIndex = 5,
			Parent = tile,
		}, { maxTextSize = 70 })
	elseif state == "today" then
		local ribbon = C.new("Frame", {
			Name = "Today",
			BackgroundColor3 = Color3.fromRGB(70, 200, 80),
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 0.15),
			Position = UDim2.fromScale(0, 0.85),
			ZIndex = 4,
			Parent = tile,
		})
		bold({ Text = "HEUTE!", Size = UDim2.fromScale(1, 0.9), Position = UDim2.fromScale(0, 0.05), ZIndex = 5, Parent = ribbon }, 20, 2)
		dailyPulse = tile
		tile.Activated:Connect(claimDaily)
	end
end

renderDaily = function()
	local daily = DataController:Get("daily")
	if not daily then
		return
	end
	local available = daily.lastClaimDay < today()
	local continuing = daily.lastClaimDay >= today() - 1
	-- schon eingesammelt: Tage 1..streak abgehakt. Sonst: heute = nächster Tag der Serie
	local claimedUpTo = if not available then daily.streak elseif continuing then daily.streak % #Daily.Rewards else 0
	local todayDay = if available then claimedUpTo + 1 else 0

	C.clear(dailyWindow.content)
	dailyPulse = nil
	dailyRays = {}
	dailyTimer = nil
	local content = dailyWindow.content

	bold({
		Text = if available
			then ("🔥 Serie: %d %s – jeden Tag wiederkommen, an Tag 7 wartet der Jackpot!"):format(claimedUpTo, if claimedUpTo == 1 then "Tag" else "Tage")
			else ("🔥 Serie: %d %s – super! Morgen geht es weiter."):format(claimedUpTo, if claimedUpTo == 1 then "Tag" else "Tage"),
		TextColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromScale(1, 0.11),
		Parent = content,
	}, 26)

	local row = C.new("Frame", {
		Name = "Days",
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0, 0.14),
		Size = UDim2.fromScale(1, 0.64),
		Parent = content,
	}, {
		C.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0.012, 0),
		}),
	})
	for day, reward in Daily.Rewards do
		local state = if day <= claimedUpTo then "claimed" elseif day == todayDay then "today" else "locked"
		dailyTile(day, reward, state, row)
	end

	if available then
		C.button({
			Name = "Claim",
			Text = "🎁 Einsammeln!",
			Color = Theme.Colors.Positive,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.fromScale(0.42, 0.17),
			Parent = content,
			OnClick = claimDaily,
		})
	else
		dailyTimer = bold({
			Text = "",
			TextColor3 = Color3.new(1, 1, 1),
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.fromScale(0.8, 0.13),
			Parent = content,
		}, 28)
	end
end

local function openDaily()
	if not DataController:Get("daily") then
		return
	end
	dailyWindow:Open()
	renderDaily()
end

local dailyClock = 0
local function animateDaily(dt: number)
	if not dailyWindow or not dailyWindow:IsOpen() then
		return
	end
	dailyClock += dt
	if dailyPulse then
		local existing = dailyPulse:FindFirstChild("Pulse")
		local scale: UIScale = if existing and existing:IsA("UIScale") then existing else C.new("UIScale", { Name = "Pulse", Parent = dailyPulse })
		scale.Scale = 1 + 0.035 * math.sin(dailyClock * 5)
	end
	for _, rays in dailyRays do
		rays.Rotation = (dailyClock * 25) % 360
	end
	if dailyTimer then
		dailyTimer.Text = "⏰ Nächster Bonus in " .. clockText(secondsToNextDay())
		if dailyAvailable() then
			renderDaily()
		end
	end
end

---------------------------------------------------------------------
-- Level-Up
---------------------------------------------------------------------
local function unlocksFor(level: number): { string }
	local lines = {}
	for _, recipe in Recipes.List do
		if recipe.level == level and (recipe.source == "Level" or recipe.source == "Shop") then
			table.insert(lines, ("%s Rezept: %s"):format(recipe.icon, recipe.name))
		end
	end
	for _, item in Furniture.Items do
		if item.level == level then
			table.insert(lines, ("%s %s"):format(item.icon, item.name))
		end
	end
	for _, expansion in Economy.Expansions do
		if expansion.level == level then
			table.insert(lines, ("📐 Erweiterung auf %d×%d"):format(expansion.sizeX, expansion.sizeZ))
		end
	end
	for _, raid in Raids.List do
		if raid.level == level then
			table.insert(lines, ("%s Überfall: %s"):format(raid.icon, raid.name))
		end
	end
	for _, profession in ZombieStats.Professions do
		if profession.minLevel == level then
			table.insert(lines, ("%s Neue Gäste: %s"):format(profession.icon, profession.name))
		end
	end
	if level % 3 == 0 then
		table.insert(lines, "🧟 +1 Zombie-Platz")
	end
	return lines
end

local function showLevelUp(level: number)
	local lines = unlocksFor(level)
	local text = ("Dein Café ist jetzt Level %d!"):format(level)
	if #lines > 0 then
		text ..= "\n\nNeu freigeschaltet:\n" .. table.concat(lines, "\n")
	end
	levelText.Text = text
	levelWindow:Open()
end

---------------------------------------------------------------------
-- Tutorial
---------------------------------------------------------------------
local function countTable(t: any): number
	local count = 0
	for _ in t or {} do
		count += 1
	end
	return count
end

local function conditionMet(condition: string): boolean
	if condition == "cooking" then
		for _, stove in DataController:Get("stoves") or {} do
			if stove.recipeId then
				return true
			end
		end
		return countTable(DataController:Get("counters")) > 0
	elseif condition == "counter" then
		return countTable(DataController:Get("counters")) > 0 or ((DataController:Get("stats") or {}).customersServed or 0) > tutorialBaseline.served
	elseif condition == "served" then
		return ((DataController:Get("stats") or {}).customersServed or 0) > tutorialBaseline.served
	elseif condition == "infected" then
		return countTable(DataController:Get("zombies")) > tutorialBaseline.zombies
	end
	return false
end

local function advance(step: number)
	if advancing then
		return
	end
	advancing = true
	local ok, message = Request.Call("AdvanceTutorial", step)
	advancing = false
	if ok and message then
		UIController:ShowToast(message, "success")
	end
end

local function updateTutorial()
	local tutorial = DataController:Get("tutorial")
	if not tutorial or tutorial.completed then
		tutorialPanel.Visible = false
		return
	end
	local step = tutorial.step
	local info = Tutorial.Steps[step]
	if not info then
		tutorialPanel.Visible = false
		return
	end
	if tutorialBaseline.step ~= step then
		tutorialBaseline.step = step
		tutorialBaseline.served = (DataController:Get("stats") or {}).customersServed or 0
		tutorialBaseline.zombies = countTable(DataController:Get("zombies"))
		C.popIn(tutorialPanel)
	end
	tutorialPanel.Visible = true
	tutorialText.Text = ("📘 %d/%d  %s"):format(step, #Tutorial.Steps, info.text)
	tutorialButton.Visible = info.condition == "button"
	if info.condition ~= "button" and conditionMet(info.condition) then
		task.spawn(advance, step)
	end
end

local function buildTutorial()
	local gui = C.new("ScreenGui", {
		Name = "TutorialGui",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		DisplayOrder = 4,
		Parent = playerGui,
	})
	tutorialPanel = C.panel({
		Name = "Tutorial",
		BackgroundColor3 = Color3.fromRGB(235, 245, 255),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0.01, 0.42),
		Size = UDim2.fromScale(0.3, 0.32),
		Visible = false,
		Parent = gui,
	}, 0.08)
	C.sizeLimit(Vector2.new(340, 230), Vector2.new(180, 120)).Parent = tutorialPanel
	tutorialText = C.label({
		Name = "Text",
		Text = "",
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.fromScale(0.92, 0.66),
		Position = UDim2.fromScale(0.04, 0.05),
		Parent = tutorialPanel,
	}, { maxTextSize = 20 })
	tutorialButton = C.button({
		Text = "Weiter",
		Color = Theme.Colors.Zombie,
		Size = UDim2.fromScale(0.5, 0.2),
		Position = UDim2.fromScale(0.04, 0.75),
		Parent = tutorialPanel,
		OnClick = function()
			local tutorial = DataController:Get("tutorial")
			if tutorial then
				advance(tutorial.step)
			end
		end,
	})
	C.button({
		Text = "Überspringen",
		Color = Theme.Colors.Neutral,
		Size = UDim2.fromScale(0.38, 0.2),
		Position = UDim2.fromScale(0.58, 0.75),
		Parent = tutorialPanel,
		OnClick = function()
			UIController:Confirm("Tutorial überspringen? (Die Belohnung entfällt)", function()
				advance(-1)
			end, "Überspringen")
		end,
	})
end

---------------------------------------------------------------------
-- Toxin-Destille
---------------------------------------------------------------------
local function generatorState(model: Model): (number, number, number)
	local itemId = model:GetAttribute("ItemId")
	local item = type(itemId) == "string" and Furniture.Items[itemId]
	local generators = DataController:Get("generators") or {}
	local generator = generators[model.Name]
	if not item or not generator then
		return 0, 0, 0
	end
	local interval = item.generatorInterval or 7200
	local storage = item.generatorStorage or 6
	local elapsed = Workspace:GetServerTimeNow() - generator.lastCollect
	local amount = math.min(storage, math.floor(elapsed / interval))
	local nextIn = if amount >= storage then 0 else interval - (elapsed % interval)
	return amount, storage, nextIn
end

local function isGenerator(model: Model): boolean
	local itemId = model:GetAttribute("ItemId")
	local item = type(itemId) == "string" and Furniture.Items[itemId]
	return item ~= nil and item ~= false and item.objectType == "Generator" and model:GetAttribute("OwnerUserId") == Players.LocalPlayer.UserId
end

local function updateGenerators()
	local plot = CameraController:GetPlot()
	local cafe = plot and plot:FindFirstChild("Cafe")
	local objects = cafe and cafe:FindFirstChild("Objects")
	if not objects then
		return
	end
	for _, model in objects:GetChildren() do
		if model:IsA("Model") and isGenerator(model) and not generatorOverlays[model] and model.PrimaryPart then
			local gui: BillboardGui = C.new("BillboardGui", {
				Size = UDim2.new(4, 0, 1.2, 0),
				StudsOffsetWorldSpace = Vector3.new(0, 6, 0),
				AlwaysOnTop = true,
				LightInfluence = 0,
				MaxDistance = 400,
				Adornee = model.PrimaryPart,
				Parent = model.PrimaryPart,
			})
			local panel = C.panel({ Size = UDim2.fromScale(1, 1), Parent = gui }, 0.45)
			local label = C.label({ Text = "", Size = UDim2.fromScale(0.92, 0.8), Position = UDim2.fromScale(0.04, 0.1), Parent = panel }, { maxTextSize = 22 })
			generatorOverlays[model] = { model = model, gui = gui, label = label }
		end
	end
	for model, overlay in generatorOverlays do
		if not model.Parent then
			overlay.gui:Destroy()
			generatorOverlays[model] = nil
		else
			local amount, storage, nextIn = generatorState(model)
			overlay.label.Text = if amount >= storage
				then ("🧪 %d/%d VOLL"):format(amount, storage)
				else ("🧪 %d/%d · %s"):format(amount, storage, NumberFormat.Duration(nextIn))
			overlay.label.TextColor3 = if amount > 0 then Theme.Colors.Positive else Theme.Colors.Text
		end
	end
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function ProgressionController:Init()
	dailyWindow = Window.new("Daily", "🎁 Stammgast-Bonus", { color = Theme.MenuColors.Shop, size = Vector2.new(0.88, 0.72), maxSize = Vector2.new(900, 470), displayOrder = 9 })
	RunService.RenderStepped:Connect(animateDaily)
	levelWindow = Window.new("LevelUp", "⭐ Level aufgestiegen!", { color = Theme.Colors.Level, size = Vector2.new(0.6, 0.7), maxSize = Vector2.new(520, 460), displayOrder = 10 })
	levelText = C.label({
		Text = "",
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.fromScale(1, 0.8),
		Parent = levelWindow.content,
	}, { maxTextSize = 24 })
	C.button({
		Text = "Super!",
		Color = Theme.Colors.Zombie,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromScale(0.4, 0.15),
		Parent = levelWindow.content,
		OnClick = function()
			levelWindow:Close()
		end,
	})
	buildTutorial()
end

function ProgressionController:Start()
	DataController:OnLoaded(function(data)
		lastLevel = data.level
		updateTutorial()
		-- nach dem Ladebildschirm
		task.delay(2.5, function()
			if dailyAvailable() then
				openDaily()
			end
		end)
	end)

	DataController.Changed:Connect(function(key: string, value: any)
		if key == "daily" then
			if dailyWindow:IsOpen() then
				renderDaily()
			elseif dailyAvailable() then
				openDaily() -- z. B. nach /daily in Studio
			end
		end
		if key == "level" and type(value) == "number" then
			if lastLevel and value > lastLevel then
				showLevelUp(value)
			end
			lastLevel = value
		end
		if key == "tutorial" or key == "stoves" or key == "counters" or key == "stats" or key == "zombies" then
			updateTutorial()
		end
	end)

	SelectionController:RegisterTapHandler(function(model: Model): boolean
		if isGenerator(model) then
			local amount = generatorState(model)
			if amount > 0 then
				Request.Toast("CollectGenerator", model.Name)
				return true
			end
		end
		return false
	end)
	SelectionController:RegisterInfoProvider(function(model: Model): string?
		if not isGenerator(model) then
			return nil
		end
		local amount, storage, nextIn = generatorState(model)
		if amount >= storage then
			return ("Voll: %d Toxin bereit!"):format(amount)
		end
		return ("%d/%d Toxin bereit · nächstes in %s"):format(amount, storage, NumberFormat.Duration(nextIn))
	end)

	task.spawn(function()
		while true do
			task.wait(1)
			updateGenerators()
		end
	end)
end

return ProgressionController
