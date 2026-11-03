--[[
	Zombie-Café – Installer Teil 14 von 17
	Erzeugt von tools/build_installer.py – nicht von Hand bearbeiten.

	So geht's:
	  1. Roblox Studio: Reiter "Ansicht" (View) -> "Befehlsleiste" (Command Bar) einblenden
	  2. Den GESAMTEN Inhalt dieser Datei in die Befehlsleiste einfügen und Enter drücken
	  3. Im Output erscheint "[Installer] Teil 14/17 fertig"
	  4. Mit dem nächsten Teil weitermachen (Reihenfolge ist egal, aber alle Teile ausführen)

	Bestehende Skripte gleichen Namens werden ÜBERSCHRIEBEN.
	Enthaltene Skripte: ProgressionController, QuestController, RaidController, SelectionController
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")
local _, recording = pcall(function()
	return ChangeHistoryService:TryBeginRecording("ZombieCafe Installer Teil 14")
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

install("StarterPlayer", {"StarterPlayerScripts", "Controllers"}, "ProgressionController", "ModuleScript", [=[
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
]=])

install("StarterPlayer", {"StarterPlayerScripts", "Controllers"}, "QuestController", "ModuleScript", [=[
--!strict
--[[
	QuestController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/QuestController

	Fenster "📜 Aufträge" (Knopf oben links) mit drei Reitern:
	  Aufträge   – tägliche und wöchentliche Aufträge mit Fortschritt und Einsammeln
	  Erfolge    – 5 Stufen pro Erfolg, Belohnung einsammeln
	  Sammelbuch – alle Rezepte und Zombie-Berufe (unbekannte als ❓)
	Der rote Zähler am Knopf zeigt, wie viel gerade eingesammelt werden kann.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local Quests = require(Configs:WaitForChild("Quests") :: ModuleScript)
local Achievements = require(Configs:WaitForChild("Achievements") :: ModuleScript)
local Recipes = require(Configs:WaitForChild("Recipes") :: ModuleScript)
local ZombieStats = require(Configs:WaitForChild("ZombieStats") :: ModuleScript)
local NumberFormat = require(Shared:WaitForChild("Util"):WaitForChild("NumberFormat") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local Window = require(UIFolder:WaitForChild("Window") :: ModuleScript)
local Request = require(UIFolder:WaitForChild("Request") :: ModuleScript)
local DataController = require(script.Parent:WaitForChild("DataController") :: ModuleScript)
local UIController = require(script.Parent:WaitForChild("UIController") :: ModuleScript)

local QuestController = {}

local TAB_COLOR = Color3.fromRGB(196, 140, 60)

local window: any
local tabButtons: { [string]: TextButton } = {}
local list: ScrollingFrame
local currentTab = "quests"
local busy = false

---------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------
local function rewardText(cash: number, toxin: number): string
	return ("💰 %s  🧪 %d"):format(NumberFormat.Compact(cash), toxin)
end

local function claim(remote: string, ...: any)
	if busy then
		return
	end
	busy = true
	Request.Toast(remote, ...)
	busy = false
end

local function claimableQuests(): number
	local quests = DataController:Get("quests")
	local count = 0
	if type(quests) == "table" then
		for _, kind in { "daily", "weekly" } do
			for _, entry in quests[kind] or {} do
				if not entry.claimed and entry.progress >= entry.goal then
					count += 1
				end
			end
		end
	end
	return count
end

local function updateBadge()
	local data = DataController:GetAll()
	local achievements = if data then Achievements.ClaimableCount(data) else 0
	UIController:SetSideBadge("Quests", claimableQuests() + achievements)
end

-- Zeile mit Icon, Titel, Fortschrittsbalken, Belohnung und Knopf
local function row(order: number, info: {
	icon: string,
	title: string,
	progress: number,
	goal: number,
	reward: string,
	claimed: boolean,
	buttonText: string?,
	onClaim: (() -> ())?,
}): (number) -> ()
	local panel = C.panel({ Name = "Row", LayoutOrder = order, Size = UDim2.new(1, -12, 0, 74), Parent = list }, 0.18)
	C.icon(info.icon, { Name = "Icon", Size = UDim2.fromScale(0.1, 0.8), Position = UDim2.fromScale(0.015, 0.1), Parent = panel }, { maxTextSize = 34 })
	C.bold({
		Name = "Title",
		Text = info.title,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.58, 0.36),
		Position = UDim2.fromScale(0.13, 0.08),
		Parent = panel,
	}, 22)
	local ratio = if info.goal > 0 then math.clamp(info.progress / info.goal, 0, 1) else 1
	local bar, setBar = C.bar({ Size = UDim2.fromScale(0.42, 0.24), Position = UDim2.fromScale(0.13, 0.56), Parent = panel }, Theme.Colors.Zombie)
	setBar(ratio)
	local progressLabel = C.label({
		Text = ("%s / %s"):format(NumberFormat.Compact(math.min(info.progress, info.goal)), NumberFormat.Compact(info.goal)),
		TextColor3 = Theme.Colors.TextOnColor,
		ZIndex = 3,
		Size = UDim2.fromScale(1, 0.85),
		Position = UDim2.fromScale(0, 0.07),
		Parent = bar,
	}, { maxTextSize = 14, outline = true })
	C.label({
		Name = "Reward",
		Text = info.reward,
		Font = Theme.BodyFont,
		TextColor3 = Theme.Colors.TextMuted,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.2, 0.3),
		Position = UDim2.fromScale(0.57, 0.53),
		Parent = panel,
	}, { maxTextSize = 15 })
	local done = info.progress >= info.goal
	C.button({
		Name = "Claim",
		Text = if info.claimed then "✔" elseif done then (info.buttonText or "Einsammeln") else "…",
		Color = if info.claimed then Theme.Colors.Neutral elseif done then Theme.Colors.Positive else Theme.Colors.Neutral:Lerp(Color3.new(1, 1, 1), 0.3),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(0.985, 0.5),
		Size = UDim2.fromScale(0.2, 0.7),
		Parent = panel,
		OnClick = function()
			if info.claimed then
				return
			end
			if not done then
				UIController:ShowToast("Noch nicht geschafft – weiter so!", "info")
				return
			end
			if info.onClaim then
				info.onClaim()
			end
		end,
	})
	-- Fortschritt aktualisieren, ohne die Zeile neu zu bauen
	return function(progress: number)
		setBar(if info.goal > 0 then math.clamp(progress / info.goal, 0, 1) else 1)
		progressLabel.Text = ("%s / %s"):format(NumberFormat.Compact(math.min(progress, info.goal)), NumberFormat.Compact(info.goal))
	end
end

-- Liste nur neu bauen, wenn sich mehr als der Fortschritt ändert (sonst gehen Klicks verloren)
local updaters: { [string]: (number) -> () } = {}
local listSignature = ""

local function header(order: number, text: string)
	C.bold({
		Name = "Header",
		Text = text,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = order,
		Size = UDim2.new(1, -12, 0, 32),
		Parent = list,
	}, 26, 3)
end

local function formatCountdown(seconds: number): string
	local hours = seconds // 3600
	if hours >= 24 then
		return ("%d T %d Std"):format(hours // 24, hours % 24)
	end
	return ("%d Std %d Min"):format(hours, (seconds % 3600) // 60)
end

---------------------------------------------------------------------
-- Reiter
---------------------------------------------------------------------
local function questSignature(): (string, { [string]: number })
	local quests = DataController:Get("quests")
	local parts = { "quests", tostring(DataController:Get("level")) }
	local values = {}
	if type(quests) == "table" then
		for _, kind in { "daily", "weekly" } do
			for index, entry in quests[kind] or {} do
				local key = kind .. index
				table.insert(parts, ("%s:%s:%d:%s:%s"):format(key, entry.id, entry.goal, tostring(entry.claimed), tostring(entry.progress >= entry.goal)))
				values[key] = entry.progress
			end
		end
	end
	return table.concat(parts, "|"), values
end

local function showQuests()
	local quests = DataController:Get("quests")
	local level = DataController:Get("level") or 1
	if type(quests) ~= "table" then
		return
	end
	local now = os.time()
	local order = 0
	for _, kind in { "daily", "weekly" } do
		order += 1
		local title = if kind == "daily" then "📅 Tagesaufträge" else "🗓️ Wochenaufträge"
		header(order, ("%s  ·  neu in %s"):format(title, formatCountdown(Quests.SecondsUntilReset(kind, now))))
		local reward = Quests.Reward(kind, level)
		for index, entry in quests[kind] or {} do
			local template = Quests.GetTemplate(entry.id)
			if template then
				order += 1
				updaters[kind .. index] = row(order, {
					icon = template.icon,
					title = template.text:format(NumberFormat.Compact(entry.goal)),
					progress = entry.progress,
					goal = entry.goal,
					reward = rewardText(reward.cash, reward.toxin),
					claimed = entry.claimed,
					onClaim = function()
						claim("ClaimQuest", kind, index)
					end,
				})
			end
		end
	end
end

local function showAchievements()
	local data = DataController:GetAll()
	if not data then
		return
	end
	for order, achievement in Achievements.List do
		local claimed, reached, value, nextGoal = Achievements.Status(achievement, data)
		local tier = math.min(claimed + 1, #achievement.tiers)
		local maxed = claimed >= #achievement.tiers
		local reward = Achievements.TierRewards[tier]
		local medals = string.rep("★", claimed) .. string.rep("☆", #achievement.tiers - claimed)
		updaters[achievement.id] = row(order, {
			icon = achievement.icon,
			title = ("%s  %s"):format(achievement.name, medals),
			progress = if maxed then 1 else value,
			goal = if maxed then 1 else (nextGoal or 1),
			reward = if maxed then "Alle Stufen geschafft!" else ("%s %s"):format(Achievements.TierIcons[tier], rewardText(reward.cash, reward.toxin)),
			claimed = maxed,
			buttonText = if reached > claimed then Achievements.TierNames[claimed + 1] else nil,
			onClaim = function()
				claim("ClaimAchievement", achievement.id)
			end,
		})
	end
end

local function achievementSignature(): (string, { [string]: number })
	local data = DataController:GetAll()
	local parts = { "achievements" }
	local values = {}
	if data then
		for _, achievement in Achievements.List do
			local claimed, reached, value = Achievements.Status(achievement, data)
			table.insert(parts, ("%s:%d:%d"):format(achievement.id, claimed, reached))
			values[achievement.id] = if claimed >= #achievement.tiers then 1 else value
		end
	end
	return table.concat(parts, "|"), values
end

-- Abschnitt mit Raster aus kleinen Karten (Sammelbuch)
local function gridSection(order: number, title: string, entries: { { icon: string, name: string, known: boolean, recipe: any? } })
	header(order, title)
	local holder = C.new("Frame", {
		Name = "Grid",
		BackgroundTransparency = 1,
		LayoutOrder = order + 1,
		Size = UDim2.new(1, -12, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = list,
	}, {
		C.new("UIGridLayout", {
			CellSize = UDim2.fromOffset(92, 104),
			CellPadding = UDim2.fromOffset(6, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	for index, entry in entries do
		local card = C.panel({
			Name = "Entry",
			LayoutOrder = index,
			BackgroundColor3 = if entry.known then Theme.Colors.Panel else Theme.Colors.PanelDark,
			Parent = holder,
		}, 0.12)
		if entry.known and entry.recipe then
			C.dish(entry.recipe, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.05), Size = UDim2.fromScale(0.75, 0.6), Parent = card })
		else
			C.label({ Text = if entry.known then entry.icon else "❓", Size = UDim2.fromScale(0.8, 0.55), Position = UDim2.fromScale(0.1, 0.06), Parent = card }, { maxTextSize = 40 })
		end
		C.label({
			Text = if entry.known then entry.name else "???",
			Font = Theme.BodyFont,
			TextWrapped = true,
			Size = UDim2.fromScale(0.92, 0.3),
			Position = UDim2.fromScale(0.04, 0.66),
			Parent = card,
		}, { maxTextSize = 13 })
	end
end

local function showCollection()
	local collection = DataController:Get("collection") or {}
	local recipesKnown = collection.recipes or {}
	local professionsKnown = collection.professions or {}

	local recipeEntries = {}
	local sorted = {}
	for _, recipe in Recipes.List do
		table.insert(sorted, recipe)
	end
	table.sort(sorted, function(a, b)
		if a.level ~= b.level then
			return a.level < b.level
		end
		return a.id < b.id
	end)
	local knownRecipes = 0
	for _, recipe in sorted do
		local known = recipesKnown[recipe.id] == true
		if known then
			knownRecipes += 1
		end
		table.insert(recipeEntries, { icon = recipe.icon, name = recipe.name, known = known, recipe = recipe })
	end

	local professionEntries = {}
	local knownProfessions = 0
	for _, profession in ZombieStats.Professions do
		local known = professionsKnown[profession.id] == true
		if known then
			knownProfessions += 1
		end
		table.insert(professionEntries, { icon = profession.icon, name = profession.name, known = known })
	end

	gridSection(1, ("📖 Rezepte  %d / %d"):format(knownRecipes, #recipeEntries), recipeEntries)
	gridSection(3, ("🧟 Zombie-Berufe  %d / %d"):format(knownProfessions, #professionEntries), professionEntries)
end

local function refresh()
	updateBadge()
	if not window or not window:IsOpen() then
		return
	end
	for id, button in tabButtons do
		button.BackgroundColor3 = if id == currentTab then Theme.Colors.Primary else Theme.Colors.Neutral
	end
	local signature, values = "", {}
	if currentTab == "quests" then
		signature, values = questSignature()
	elseif currentTab == "achievements" then
		signature, values = achievementSignature()
	else
		local collection = DataController:Get("collection") or {}
		local recipeCount, professionCount = 0, 0
		for _ in collection.recipes or {} do
			recipeCount += 1
		end
		for _ in collection.professions or {} do
			professionCount += 1
		end
		signature = ("collection:%d:%d"):format(recipeCount, professionCount)
	end
	if signature == listSignature then
		for key, value in values do
			local update = updaters[key]
			if update then
				update(value)
			end
		end
		return
	end
	listSignature = signature
	table.clear(updaters)
	C.clear(list)
	if currentTab == "quests" then
		showQuests()
	elseif currentTab == "achievements" then
		showAchievements()
	else
		showCollection()
	end
end

---------------------------------------------------------------------
-- Fenster
---------------------------------------------------------------------
local function build()
	window = Window.new("Quests", "📜 Aufträge & Erfolge", { color = TAB_COLOR })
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
	for order, tab in { { "quests", "📜 Aufträge" }, { "achievements", "🏅 Erfolge" }, { "collection", "📚 Sammelbuch" } } do
		tabButtons[tab[1]] = C.button({
			Name = tab[1],
			Text = tab[2],
			Color = Theme.Colors.Neutral,
			Size = UDim2.fromScale(0.32, 1),
			LayoutOrder = order,
			Parent = tabBar,
			OnClick = function()
				currentTab = tab[1]
				listSignature = ""
				list.CanvasPosition = Vector2.zero
				refresh()
			end,
		})
	end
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

function QuestController:Open(tab: string?)
	if tab then
		currentTab = tab
	end
	listSignature = ""
	window:Open()
	refresh()
end

function QuestController:Init()
	build()
end

function QuestController:Start()
	UIController:AddSideButton("Quests", "📜", TAB_COLOR, 1, function()
		QuestController:Open(nil)
	end)
	DataController:OnLoaded(function()
		updateBadge()
	end)
	DataController.Changed:Connect(function(key: string)
		if key == "quests" or key == "achievements" or key == "level" or key == "stats" or key == "social" or key == "ownedHats" or key == "rebirths" or key == "petIndex" then
			refresh()
		elseif key == "collection" then
			updateBadge()
			if window and window:IsOpen() and currentTab == "collection" then
				refresh()
			end
		end
	end)
end

return QuestController
]=])

install("StarterPlayer", {"StarterPlayerScripts", "Controllers"}, "RaidController", "ModuleScript", [=[
--!strict
--[[
	RaidController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/RaidController

	  - Weltkarte (Menü-Button "Raids") mit NPC-Cafés (Configs/Raids): Level, Abklingzeit, Belohnung
	  - Team-Auswahl (begrenzte Plätze, erschöpfte Zombies gesperrt)
	  - Der Server berechnet den Kampf; hier wird er als Szene in derselben Iso-Ansicht abgespielt:
	    lokale Arena weit weg vom Café, Figuren laufen zum Gegner, Schadenszahlen, K.o.
	  - Ergebnis-Fenster mit Beute
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local Raids = require(Configs:WaitForChild("Raids") :: ModuleScript)
local UIIcons = require(Configs:WaitForChild("UIIcons") :: ModuleScript)
local Recipes = require(Configs:WaitForChild("Recipes") :: ModuleScript)
local ZombieStats = require(Configs:WaitForChild("ZombieStats") :: ModuleScript)
local NumberFormat = require(Shared:WaitForChild("Util"):WaitForChild("NumberFormat") :: ModuleScript)
local RigBuilder = require(Shared:WaitForChild("Models"):WaitForChild("RigBuilder") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local Window = require(UIFolder:WaitForChild("Window") :: ModuleScript)
local Request = require(UIFolder:WaitForChild("Request") :: ModuleScript)
local DataController = require(script.Parent:WaitForChild("DataController") :: ModuleScript)
local CameraController = require(script.Parent:WaitForChild("CameraController") :: ModuleScript)
local UIController = require(script.Parent:WaitForChild("UIController") :: ModuleScript)
local SelectionController = require(script.Parent:WaitForChild("SelectionController") :: ModuleScript)
local EffectsController = require(script.Parent:WaitForChild("EffectsController") :: ModuleScript)

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

local ARENA_CENTER = Vector3.new(0, 0, 4000)
local EVENT_DELAY = 0.45

local RaidController = {}

local mapWindow: any
local mapFrame: Frame
local teamWindow: any
local teamInfo: TextLabel
local teamList: ScrollingFrame
local teamStartButton: TextButton
local resultWindow: any
local resultText: TextLabel

local selectedRaid: any = nil
local selectedTeam: { [string]: boolean } = {}
local battleRunning = false
local skipRequested = false

---------------------------------------------------------------------
-- Hilfsfunktionen
---------------------------------------------------------------------
local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

local function cooldownRemaining(raid: any): number
	local raids = DataController:Get("raids") or {}
	local record = raids[raid.id]
	if not record then
		return 0
	end
	return math.max(0, record.cooldownUntil - serverNow())
end

local function countSelected(): number
	local count = 0
	for _, value in selectedTeam do
		if value then
			count += 1
		end
	end
	return count
end

---------------------------------------------------------------------
-- Weltkarte
---------------------------------------------------------------------
local refreshMap: () -> ()
local openTeam: (any) -> ()

refreshMap = function()
	if not mapWindow or not mapWindow:IsOpen() then
		return
	end
	C.clear(mapFrame)
	local level = DataController:Get("level") or 1
	-- Weg zwischen den Cafés
	for index = 1, #Raids.List - 1 do
		local a, b = Raids.List[index].map, Raids.List[index + 1].map
		local steps = 8
		for step = 1, steps - 1 do
			local t = step / steps
			C.new("Frame", {
				BackgroundColor3 = Color3.fromRGB(245, 225, 170),
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(a.X + (b.X - a.X) * t, a.Y + (b.Y - a.Y) * t),
				Size = UDim2.fromScale(0.016, 0.016),
				SizeConstraint = Enum.SizeConstraint.RelativeXX,
				Parent = mapFrame,
			}, { C.corner(0.5), C.new("UIStroke", { Color = Color3.fromRGB(120, 95, 60), Thickness = 1.5 }) })
		end
	end
	for _, raid in Raids.List do
		local locked = level < raid.level
		local cooldown = cooldownRemaining(raid)
		local node = C.button({
			Name = raid.id,
			Emoji = raid.icon,
			IconKey = "raid_" .. raid.id, -- eigenes Bild: Assets/UIIcons/raid_<id>
			Color = if locked then Theme.Colors.Neutral elseif cooldown > 0 then Theme.Colors.PanelDark else Theme.MenuColors.Raids,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(raid.map.X, raid.map.Y),
			Size = UDim2.fromScale(0.11, 0.17),
			AspectRatio = 1,
			Parent = mapFrame,
			OnClick = function()
				if locked then
					UIController:ShowToast(("%s: ab Level %d"):format(raid.name, raid.level), "warning")
				else
					openTeam(raid)
				end
			end,
		})
		local status = if locked then ("🔒 Level %d"):format(raid.level) elseif cooldown > 0 then "⏳ " .. NumberFormat.Duration(cooldown) else "⚔ Bereit!"
		C.bold({
			Text = raid.name,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 1.04),
			Size = UDim2.fromScale(2.6, 0.32),
			ZIndex = 4,
			Parent = node,
		}, 20, 3)
		C.bold({
			Text = status,
			TextColor3 = if locked then Color3.fromRGB(255, 210, 120) elseif cooldown > 0 then Color3.fromRGB(200, 220, 255) else Color3.fromRGB(140, 255, 120),
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 1.36),
			Size = UDim2.fromScale(2.4, 0.26),
			ZIndex = 4,
			Parent = node,
		}, 17, 2.5)
		-- bereite Überfälle leuchten
		local glow = if not locked and cooldown <= 0 then UIIcons.ImageForKey("uiGlow") else nil
		if glow then
			C.new("ImageLabel", {
				Name = "Glow",
				BackgroundTransparency = 1,
				Image = glow,
				ImageColor3 = Color3.fromRGB(255, 240, 150),
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(raid.map.X, raid.map.Y),
				Size = UDim2.fromScale(0.22, 0.22),
				SizeConstraint = Enum.SizeConstraint.RelativeXX,
				ZIndex = 0,
				Parent = mapFrame,
			})
		end
	end
end

function RaidController:OpenMap()
	if battleRunning then
		return
	end
	mapWindow:Open()
	refreshMap()
end

---------------------------------------------------------------------
-- Team-Auswahl
---------------------------------------------------------------------
local function refreshTeam()
	if not teamWindow or not teamWindow:IsOpen() or not selectedRaid then
		return
	end
	local raid = selectedRaid
	local cooldown = cooldownRemaining(raid)
	local lootNames = {}
	for _, entry in raid.loot do
		local recipe = Recipes.List[entry.recipe]
		if recipe then
			table.insert(lootNames, recipe.icon)
		end
	end
	teamInfo.Text = ("%s\nBoss: %s (❤ %s, 💪 %d) · %d× %s (❤ %d)\nBeute: 💰%s 🧪%d %s · Plätze: %d/%d%s"):format(
		raid.description,
		raid.boss.name,
		NumberFormat.Compact(raid.boss.hp),
		raid.boss.attack,
		raid.defender.count,
		raid.defender.name,
		raid.defender.hp,
		NumberFormat.Compact(raid.rewards.cash),
		raid.rewards.toxin,
		table.concat(lootNames, ""),
		countSelected(),
		raid.slots,
		if cooldown > 0 then ("\n⏳ Noch %s Abklingzeit"):format(NumberFormat.Duration(cooldown)) else ""
	)
	C.clear(teamList)
	local zombies = DataController:Get("zombies") or {}
	local order = 0
	for zid, zombie in zombies do
		order += 1
		local exhausted = zombie.energy <= 0
		local chosen = selectedTeam[zid] == true
		local special = zombie.special and ZombieStats.Specials[zombie.special]
		local profession = ZombieStats.GetProfession(zombie.profession)
		C.card({
			icon = if special then special.icon else (if profession then profession.icon else "🧟"),
			title = zombie.name,
			lines = { ("💪 %d  ⚡ %d"):format(zombie.attack, math.floor(zombie.energy)) },
			priceText = if chosen then "✔ Im Team" else "Auswählen",
			priceColor = if chosen then Theme.Colors.Positive else Theme.Colors.Text,
			highlight = chosen,
			locked = if exhausted then "Erschöpft" else nil,
			layoutOrder = order,
			onClick = function()
				if exhausted then
					return
				end
				if chosen then
					selectedTeam[zid] = nil
				elseif countSelected() >= raid.slots then
					UIController:ShowToast(("Maximal %d Zombies"):format(raid.slots), "warning")
					return
				else
					selectedTeam[zid] = true
				end
				refreshTeam()
			end,
		}, teamList)
	end
	teamStartButton.BackgroundColor3 = if countSelected() > 0 and cooldown <= 0 then Theme.Colors.Danger else Theme.Colors.Neutral
end

openTeam = function(raid: any)
	selectedRaid = raid
	selectedTeam = {}
	-- Vorauswahl: die stärksten fitten Zombies
	local candidates = {}
	for zid, zombie in DataController:Get("zombies") or {} do
		if zombie.energy > 0 then
			table.insert(candidates, { id = zid, attack = zombie.attack })
		end
	end
	table.sort(candidates, function(a, b)
		return a.attack > b.attack
	end)
	for index = 1, math.min(raid.slots, #candidates) do
		selectedTeam[candidates[index].id] = true
	end
	mapWindow:Close()
	teamWindow:SetTitle(raid.icon .. " " .. raid.name)
	teamWindow:Open()
	refreshTeam()
end

---------------------------------------------------------------------
-- Kampf-Szene
---------------------------------------------------------------------
type Fighter = {
	id: string,
	model: Model,
	home: CFrame,
	hp: number,
	maxHp: number,
	bar: (number) -> (),
}

local function buildArena(raid: any): Model
	local arena = Instance.new("Model")
	arena.Name = "RaidArena"
	local function part(name: string, size: Vector3, position: Vector3, color: Color3, material: Enum.Material?)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Size = size
		p.Position = ARENA_CENTER + position
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.Parent = arena
		return p
	end
	part("Ground", Vector3.new(120, 1, 120), Vector3.new(0, -0.5, 0), Color3.fromRGB(100, 160, 80), Enum.Material.Grass)
	part("Floor", Vector3.new(48, 0.4, 48), Vector3.new(0, 0.2, 0), raid.floor)
	part("BackWall", Vector3.new(49, 10, 1), Vector3.new(-0.5, 5, -24.5), raid.wall)
	part("LeftWall", Vector3.new(1, 10, 48), Vector3.new(-24.5, 5, 0), raid.wall)
	for _, offset in { Vector3.new(-12, 0, -14), Vector3.new(12, 0, -14), Vector3.new(0, 0, -18) } do
		part("Table", Vector3.new(3, 0.3, 3), offset + Vector3.new(0, 3, 0), Color3.fromRGB(170, 110, 70), Enum.Material.Wood)
		part("Leg", Vector3.new(0.4, 2.6, 0.4), offset + Vector3.new(0, 1.7, 0), Color3.fromRGB(110, 70, 50))
	end
	local signBoard = part("Sign", Vector3.new(14, 3, 0.4), Vector3.new(0, 11.5, -24.2), Color3.fromRGB(255, 240, 210))
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.Parent = signBoard
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Theme.Font
	label.TextScaled = true
	label.Text = raid.name
	label.TextColor3 = raid.wall
	label.Parent = gui
	arena.Parent = Workspace
	return arena
end

local function spawnFighter(arena: Model, id: string, appearance: any, position: Vector3, lookAt: Vector3, isZombie: boolean, maxHp: number, hp: number): Fighter
	local model = RigBuilder.Build()
	RigBuilder.Apply(model, appearance)
	model.Name = id
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = descendant.Name == "HumanoidRootPart"
			descendant.CanCollide = false
		end
	end
	local scale = model:GetScale()
	local cframe = CFrame.lookAt(ARENA_CENTER + position + Vector3.new(0, 3 * scale + 0.4, 0), ARENA_CENTER + lookAt + Vector3.new(0, 3 * scale + 0.4, 0))
	model:PivotTo(cframe)
	model:SetAttribute("Kind", if isZombie then "Zombie" else "Customer")
	model:SetAttribute("Pose", "Idle")
	model.Parent = arena
	CollectionService:AddTag(model, "CafeNPC")

	local head = model:FindFirstChild("Head") :: BasePart
	local gui: BillboardGui = C.new("BillboardGui", {
		Size = UDim2.new(3.5, 0, 0.9, 0),
		StudsOffsetWorldSpace = Vector3.new(0, 2.4 * scale, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		Adornee = head,
		Parent = head,
	})
	local _, setBar = C.bar({ Size = UDim2.fromScale(1, 0.4), Position = UDim2.fromScale(0, 0.55), Parent = gui }, if isZombie then Theme.Colors.Toxin else Theme.Colors.Danger)
	setBar(hp / math.max(1, maxHp))
	return { id = id, model = model, home = cframe, hp = hp, maxHp = maxHp, bar = setBar }
end

local function moveFighter(fighter: Fighter, target: CFrame, duration: number)
	local value = Instance.new("CFrameValue")
	value.Value = fighter.model:GetPivot()
	value.Changed:Connect(function(cframe: CFrame)
		if fighter.model.Parent then
			fighter.model:PivotTo(cframe)
		end
	end)
	local tween = TweenService:Create(value, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = target })
	tween:Play()
	tween.Completed:Once(function()
		value:Destroy()
	end)
end

local function showResult(result: any, raid: any)
	local loot = result.loot
	local lines = {}
	if result.win then
		table.insert(lines, "🏆 SIEG!")
		table.insert(lines, ("💰 +%s   🧪 +%d"):format(NumberFormat.Compact(loot.cash), loot.toxin))
		for _, recipeId in loot.dishes do
			local recipe = Recipes.List[recipeId]
			if recipe then
				table.insert(lines, ("%s %s -> Kühlschrank"):format(recipe.icon, recipe.name))
			end
		end
		if loot.unlocked then
			local recipe = Recipes.List[loot.unlocked]
			if recipe then
				table.insert(lines, ("✨ Neues Rezept gestohlen: %s %s!"):format(recipe.icon, recipe.name))
			end
		end
	else
		table.insert(lines, "💀 NIEDERLAGE")
		table.insert(lines, ("Die Verteidiger von %s waren zu stark."):format(raid.name))
		table.insert(lines, "Tipp: Zombies mit mehr Stärke und Energy mitnehmen.")
	end
	table.insert(lines, "Deine Zombies haben Energy verloren – lass sie ausruhen!")
	resultText.Text = table.concat(lines, "\n")
	resultWindow:SetTitle(if result.win then "🏆 Überfall geglückt" else "💀 Überfall gescheitert")
	resultWindow:Open()
end

local function playBattle(result: any, raid: any)
	battleRunning = true
	skipRequested = false
	SelectionController:Clear()
	UIController:SetBottomBarVisible(false)
	local arena = buildArena(raid)
	CameraController:SetOverride(ARENA_CENTER, Vector3.new(18, 0, 18), 230)

	local fighters: { [string]: Fighter } = {}
	for index, member in result.team do
		local z = -12 + (index - 0.5) * (24 / #result.team)
		fighters[member.id] = spawnFighter(arena, member.id, member.appearance, Vector3.new(-10, 0, z), Vector3.new(10, 0, z), true, member.maxEnergy, member.energy)
	end
	local defenders = 0
	for _, enemy in result.enemies do
		if not enemy.boss then
			defenders += 1
		end
	end
	local defenderIndex = 0
	for _, enemy in result.enemies do
		local position: Vector3
		if enemy.boss then
			position = Vector3.new(14, 0, 0)
		else
			defenderIndex += 1
			position = Vector3.new(7, 0, -12 + (defenderIndex - 0.5) * (24 / math.max(1, defenders)))
		end
		fighters[enemy.id] = spawnFighter(arena, enemy.id, enemy.appearance, position, position - Vector3.new(10, 0, 0), false, enemy.hp, enemy.hp)
	end

	-- Überspringen-Button
	local skipGui = C.new("ScreenGui", { Name = "RaidHUD", ResetOnSpawn = false, DisplayOrder = 3, Parent = playerGui })
	C.button({
		Text = "⏩ Überspringen",
		Color = Theme.Colors.Neutral,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.fromScale(0.22, 0.09),
		Parent = skipGui,
		OnClick = function()
			skipRequested = true
		end,
	})

	task.wait(0.8)
	for _, event in result.events do
		local attacker = fighters[event.attacker]
		local target = fighters[event.target]
		if attacker and target then
			target.hp = math.max(0, target.hp - event.damage)
			if not skipRequested then
				local toward = attacker.home:Lerp(target.home, 0.6)
				local facing = CFrame.lookAt(toward.Position, Vector3.new(target.home.X, toward.Y, target.home.Z))
				attacker.model:SetAttribute("Pose", "Walk")
				moveFighter(attacker, facing, EVENT_DELAY * 0.4)
				task.wait(EVENT_DELAY * 0.4)
				attacker.model:SetAttribute("Pose", "Attack")
				target.model:SetAttribute("Pose", "Hit")
				local head = target.model:FindFirstChild("Head") :: BasePart?
				if head then
					EffectsController:Popup(head.Position + Vector3.new(0, 1, 0), "-" .. event.damage, Theme.Colors.Danger)
				end
				EffectsController:PlaySound("Hit")
				target.bar(target.hp / math.max(1, target.maxHp))
				task.wait(EVENT_DELAY * 0.4)
				moveFighter(attacker, attacker.home, EVENT_DELAY * 0.3)
				attacker.model:SetAttribute("Pose", "Idle")
				task.wait(EVENT_DELAY * 0.3)
			else
				target.bar(target.hp / math.max(1, target.maxHp))
			end
			target.model:SetAttribute("Pose", if event.ko then "KO" else "Idle")
			if event.ko and not skipRequested then
				EffectsController:Burst(target.home.Position, "Smoke")
			end
		end
	end
	task.wait(if skipRequested then 0.3 else 1)

	skipGui:Destroy()
	showResult(result, raid)
	resultWindow.Closed:Once(function()
		for _, fighter in fighters do
			CollectionService:RemoveTag(fighter.model, "CafeNPC")
		end
		arena:Destroy()
		CameraController:ClearOverride()
		UIController:SetBottomBarVisible(true)
		battleRunning = false
	end)
end

local function startRaid()
	local raid = selectedRaid
	if not raid or battleRunning then
		return
	end
	if cooldownRemaining(raid) > 0 then
		UIController:ShowToast("Das Café erholt sich noch", "warning")
		return
	end
	local team = {}
	for zid, value in selectedTeam do
		if value then
			table.insert(team, zid)
		end
	end
	if #team == 0 then
		UIController:ShowToast("Wähle mindestens einen Zombie aus", "warning")
		return
	end
	local ok, message, result = Request.Call("StartRaid", raid.id, team)
	if not ok or type(result) ~= "table" then
		UIController:ShowToast(message or "Überfall nicht möglich", "error")
		return
	end
	teamWindow:Close()
	task.spawn(playBattle, result, raid)
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function RaidController:Init()
	mapWindow = Window.new("WorldMap", "🗺️ Weltkarte – wen überfallen wir heute?", { color = Theme.MenuColors.Raids })
	-- Hintergrund: Wiese mit Verlauf, Muster und ein paar Bäumen/Gräbern (bleibt beim Neuzeichnen)
	local mapBack = C.panel({
		Name = "MapBack",
		BackgroundColor3 = Color3.fromRGB(130, 200, 110),
		ClipsDescendants = true,
		Size = UDim2.fromScale(1, 1),
		Parent = mapWindow.content,
	}, 0.04)
	local backGradient = mapBack:FindFirstChildOfClass("UIGradient")
	if backGradient then
		backGradient.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(190, 215, 175))
	end
	-- eigenes Kartenbild (Assets/UIIcons/mapBackground) statt Wiese mit Bäumen
	local mapImage = UIIcons.ImageForKey("mapBackground")
	if mapImage then
		C.new("ImageLabel", {
			Name = "MapImage",
			BackgroundTransparency = 1,
			Image = mapImage,
			ScaleType = Enum.ScaleType.Crop,
			Size = UDim2.fromScale(1, 1),
			Parent = mapBack,
		}, { C.corner(0.04) })
	else
		C.pattern(mapBack, Color3.fromRGB(90, 160, 80), 0.75)
	end
	local random = Random.new(7)
	local decor = { "🌲", "🌳", "🪦", "🌲", "🍄", "🌳", "🪨", "🌲" }
	for index = 1, 22 do
		local position = Vector2.new(random:NextNumber(0.03, 0.97), random:NextNumber(0.05, 0.95))
		-- nicht direkt auf ein Café legen
		local free = true
		for _, raid in Raids.List do
			if (position - Vector2.new(raid.map.X, raid.map.Y)).Magnitude < 0.13 then
				free = false
			end
		end
		if free and not mapImage then
			C.label({
				Text = decor[(index % #decor) + 1],
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(position.X, position.Y),
				Size = UDim2.fromScale(0.06, 0.09),
				TextTransparency = 0.15,
				Rotation = random:NextNumber(-8, 8),
				Parent = mapBack,
			}, { maxTextSize = 40 })
		end
	end
	mapFrame = C.new("Frame", {
		Name = "Map",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = mapBack,
	})

	teamWindow = Window.new("RaidTeam", "Überfall", { color = Theme.MenuColors.Raids })
	teamInfo = C.label({
		Name = "Info",
		Text = "",
		Font = Theme.BodyFont,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		Size = UDim2.fromScale(1, 0.25),
		Parent = teamWindow.content,
	}, { maxTextSize = 18 })
	local holder = C.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0, 0.27),
		Size = UDim2.fromScale(1, 0.58),
		Parent = teamWindow.content,
	})
	teamList = C.autoGrid(holder, 130, 0.85)
	teamStartButton = C.button({
		Text = "⚔ Angreifen!",
		Color = Theme.Colors.Danger,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromScale(0.35, 0.12),
		Parent = teamWindow.content,
		OnClick = startRaid,
	})

	resultWindow = Window.new("RaidResult", "Ergebnis", { size = Vector2.new(0.6, 0.6), maxSize = Vector2.new(560, 400), displayOrder = 7 })
	resultText = C.label({
		Text = "",
		TextWrapped = true,
		Size = UDim2.fromScale(1, 0.75),
		Parent = resultWindow.content,
	}, { maxTextSize = 26 })
	C.button({
		Text = "Zurück ins Café",
		Color = Theme.Colors.Zombie,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromScale(0.5, 0.18),
		Parent = resultWindow.content,
		OnClick = function()
			resultWindow:Close()
		end,
	})
end

function RaidController:Start()
	UIController:RegisterMenuHandler("Raids", function()
		RaidController:OpenMap()
	end)
	DataController.Changed:Connect(function(key: string)
		if key == "raids" or key == "level" then
			refreshMap()
		end
		if key == "zombies" or key == "raids" then
			refreshTeam()
		end
	end)
	-- Abklingzeiten auf der Karte aktuell halten
	task.spawn(function()
		while true do
			task.wait(5)
			refreshMap()
		end
	end)
end

return RaidController
]=])

install("StarterPlayer", {"StarterPlayerScripts", "Controllers"}, "SelectionController", "ModuleScript", [=[
--!strict
--[[
	SelectionController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/SelectionController

	Auswahl per Klick/Tap:
	  - Raycast von der Kamera durch den Tap-Punkt
	  - Vom getroffenen Part aufwärts bis zum ersten Model mit dem CollectionService-Tag "Selectable"
	  - Hervorhebung per Highlight, Kontext-Menü mit Name (Attribut "DisplayName"),
	    Beschreibung (Attribut "Description") und Aktionen
	  - Tap ins Leere hebt die Auswahl auf

	Spätere Phasen liefern Aktionen über Action-Provider:
	  SelectionController:RegisterActionProvider(function(model)
	      if model:GetAttribute("ObjectType") == "Stove" then
	          return { { label = "Kochen", callback = function() ... end } }
	      end
	      return nil
	  end)
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal") :: ModuleScript)

local InputController = require(script.Parent:WaitForChild("InputController") :: ModuleScript)
local UIController = require(script.Parent:WaitForChild("UIController") :: ModuleScript)
local Theme = require(script.Parent:WaitForChild("UI"):WaitForChild("Theme") :: ModuleScript)

local SELECTABLE_TAG = "Selectable"
local RAY_LENGTH = 5000

-- Gleiche Struktur wie UIController.MenuAction
type MenuAction = {
	label: string,
	color: Color3?,
	callback: () -> (),
}
type ActionProvider = (Model) -> { MenuAction }?
type TapHandler = (Model) -> boolean
type InfoProvider = (Model) -> string?

local SelectionController = {}

-- (model: Model?) – nil = Auswahl aufgehoben
SelectionController.SelectionChanged = Signal.new()

local enabled = true
local selected: Model? = nil
local selectedConnection: RBXScriptConnection? = nil
local providers: { ActionProvider } = {}
local tapHandlers: { TapHandler } = {}
local infoProviders: { InfoProvider } = {}
local highlight: Highlight

local function findSelectable(instance: Instance?): Model?
	local current = instance
	while current and current ~= Workspace do
		if current:IsA("Model") and CollectionService:HasTag(current, SELECTABLE_TAG) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function collectActions(model: Model): { MenuAction }
	local actions: { MenuAction } = {}
	for _, provider in providers do
		local ok, result = pcall(provider, model)
		if ok and type(result) == "table" then
			for _, action in result do
				table.insert(actions, action)
			end
		elseif not ok then
			warn("[SelectionController] Fehler im Action-Provider: " .. tostring(result))
		end
	end
	return actions
end

function SelectionController:GetSelected(): Model?
	return selected
end

function SelectionController:Select(model: Model)
	if selected == model then
		return
	end
	if selectedConnection then
		selectedConnection:Disconnect()
		selectedConnection = nil
	end
	selected = model

	highlight.Adornee = model
	highlight.Enabled = true
	highlight.FillTransparency = 0.35
	TweenService:Create(highlight, Theme.Tween.Fade, { FillTransparency = 0.78 }):Play()

	-- Objekt verschwindet (z. B. verkauft) -> Auswahl aufheben
	selectedConnection = model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(Workspace) then
			SelectionController:Clear()
		end
	end)

	SelectionController:Refresh()
	SelectionController.SelectionChanged:Fire(model)
end

-- Kontext-Menü des ausgewählten Objekts neu aufbauen (z. B. nach Zustandswechsel)
function SelectionController:Refresh()
	local model = selected
	if not model then
		return
	end
	local title = model:GetAttribute("DisplayName")
	local description = model:GetAttribute("Description")
	local lines = {}
	if type(description) == "string" then
		table.insert(lines, description)
	end
	for _, provider in infoProviders do
		local ok, text = pcall(provider, model)
		if ok and type(text) == "string" and text ~= "" then
			table.insert(lines, text)
		end
	end
	UIController:ShowContextMenu({
		title = if type(title) == "string" then title else model.Name,
		description = table.concat(lines, "\n"),
		actions = collectActions(model),
		onClosed = function()
			if selected == model then
				SelectionController:Clear(true)
			end
		end,
	})
end

-- fromMenu = true: Das Menü hat sich selbst geschlossen, nicht erneut schließen
function SelectionController:Clear(fromMenu: boolean?)
	if not selected then
		return
	end
	selected = nil
	if selectedConnection then
		selectedConnection:Disconnect()
		selectedConnection = nil
	end
	highlight.Adornee = nil
	highlight.Enabled = false
	if not fromMenu then
		UIController:HideContextMenu()
	end
	SelectionController.SelectionChanged:Fire(nil)
end

-- Auswahl an/aus (z. B. im Bau-Modus)
function SelectionController:SetEnabled(value: boolean)
	enabled = value
	if not value then
		self:Clear()
	end
end

function SelectionController:RegisterActionProvider(provider: ActionProvider)
	table.insert(providers, provider)
end

-- Direkte Aktion beim Antippen (true = erledigt, kein Kontext-Menü)
-- first = true: dieser Handler wird vor allen anderen gefragt (z. B. beim Besuchen)
function SelectionController:RegisterTapHandler(handler: TapHandler, first: boolean?)
	if first then
		table.insert(tapHandlers, 1, handler)
	else
		table.insert(tapHandlers, handler)
	end
end

-- Zusätzliche Info-Zeile im Kontext-Menü
function SelectionController:RegisterInfoProvider(provider: InfoProvider)
	table.insert(infoProviders, provider)
end

local function onTap(screenPosition: Vector2)
	if not enabled then
		return
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local ray = camera:ScreenPointToRay(screenPosition.X, screenPosition.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {}
	local result = Workspace:Raycast(ray.Origin, ray.Direction * RAY_LENGTH, params)

	local model = if result then findSelectable(result.Instance) else nil
	if model then
		for _, handler in tapHandlers do
			local ok, handled = pcall(handler, model)
			if not ok then
				warn("[SelectionController] Fehler im Tap-Handler: " .. tostring(handled))
			elseif handled then
				SelectionController:Clear()
				return
			end
		end
		SelectionController:Select(model)
	else
		SelectionController:Clear()
	end
end

function SelectionController:Init()
	highlight = Instance.new("Highlight")
	highlight.Name = "SelectionHighlight"
	highlight.FillColor = Theme.Colors.Highlight
	highlight.OutlineColor = Theme.Colors.Highlight
	highlight.FillTransparency = 0.78
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Enabled = false
	highlight.Parent = Workspace.CurrentCamera
end

function SelectionController:Start()
	InputController.Tap:Connect(onTap)
end

return SelectionController
]=])

if type(recording) == "string" then
	pcall(function()
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end)
end
print(("[Installer] Teil 14/17 fertig: %d Skripte installiert, %d Fehler"):format(installed, failed))
