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
