--!strict
--[[
	QuestService  (ModuleScript)
	Pfad: ServerScriptService/Services/QuestService

	- Tägliche und wöchentliche Aufträge (Configs/Quests): erzeugen, Fortschritt zählen, einsammeln
	- Erfolge (Configs/Achievements): Stufen einsammeln
	- Sammelbuch: gekochte Rezepte und infizierte Berufe merken
	- Statistik: verdientes Cash, infizierte Gäste

	Zählt über GameEvents (andere Services melden Ereignisse) und CurrencyService.Changed (Cash).
	Änderungen werden gesammelt und höchstens einmal pro Sekunde an den Client geschickt.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Quests = require(Shared.Configs.Quests)
local Achievements = require(Shared.Configs.Achievements)
local NumberFormat = require(Shared.Util.NumberFormat)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local CurrencyService = require(script.Parent.CurrencyService)
local GameEvents = require(script.Parent.GameEvents)

-- Cash aus diesen Quellen zählt als "verdient" (Aufträge, Erfolge, Statistik)
local EARN_REASONS: { [string]: boolean } = { serve = true, raid = true }

local QuestService = {}

local dirty: { [Player]: { [string]: boolean } } = {}

local function markDirty(player: Player, key: string)
	local keys = dirty[player]
	if not keys then
		keys = {}
		dirty[player] = keys
	end
	keys[key] = true
end

---------------------------------------------------------------------
-- Aufträge erzeugen
---------------------------------------------------------------------
local function rollList(kind: string, level: number, count: number): { any }
	local pool = {}
	for _, template in Quests.Templates do
		local range = if kind == "weekly" then template.weekly else template.daily
		if range and level >= template.minLevel then
			table.insert(pool, template)
		end
	end
	local list = {}
	while #list < count and #pool > 0 do
		local template = table.remove(pool, math.random(1, #pool))
		local range = (if kind == "weekly" then template.weekly else template.daily) :: { number }
		local goal = math.random(range[1], range[2])
		if template.scaleGoal then
			-- "Verdiene X Cash": Ziel = Vielfaches der Auftrags-Belohnung
			goal = math.floor(goal * Quests.LevelCash(level) / 10 + 0.5) * 10
		end
		table.insert(list, { id = template.id, goal = goal, progress = 0, claimed = false })
	end
	return list
end

-- Neue Aufträge, wenn ein neuer Tag / eine neue Woche begonnen hat
local function refreshQuests(player: Player)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local now = os.time()
	local quests = data.quests
	local changed = false
	local today = Quests.DayNumber(now)
	if quests.day ~= today then
		quests.day = today
		quests.daily = rollList("daily", data.level, Quests.DailyCount)
		changed = true
	end
	local week = Quests.WeekNumber(now)
	if quests.week ~= week then
		quests.week = week
		quests.weekly = rollList("weekly", data.level, Quests.WeeklyCount)
		changed = true
	end
	if changed then
		markDirty(player, "quests")
	end
end

---------------------------------------------------------------------
-- Fortschritt
---------------------------------------------------------------------
local function addProgress(player: Player, event: string, amount: number)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	refreshQuests(player)
	local completedNow = {}
	for _, kind in { "daily", "weekly" } do
		for _, entry in (data.quests :: any)[kind] do
			local template = Quests.GetTemplate(entry.id)
			if template and template.event == event and not entry.claimed and entry.progress < entry.goal then
				entry.progress = math.min(entry.goal, entry.progress + amount)
				markDirty(player, "quests")
				if entry.progress >= entry.goal then
					table.insert(completedNow, template.text:format(NumberFormat.Compact(entry.goal)))
				end
			end
		end
	end
	for _, text in completedNow do
		Net.Notify(player, ("📜 Auftrag erfüllt: %s – jetzt einsammeln!"):format(text), "success")
	end
end

local function onGameEvent(player: Player, event: string, amount: number, info: { [string]: any })
	local data = DataService:GetData(player)
	if not data then
		return
	end
	if event == "cook" and type(info.recipeId) == "string" and not data.collection.recipes[info.recipeId] then
		data.collection.recipes[info.recipeId] = true
		markDirty(player, "collection")
	elseif event == "infect" then
		data.stats.infected += 1
		markDirty(player, "stats")
		if type(info.profession) == "string" and not data.collection.professions[info.profession] then
			data.collection.professions[info.profession] = true
			markDirty(player, "collection")
		end
	elseif event == "vip" then
		data.stats.vipServed += 1
		markDirty(player, "stats")
	elseif event == "wish" then
		data.stats.wishesFulfilled += 1
		markDirty(player, "stats")
	end
	addProgress(player, event, amount)
end

---------------------------------------------------------------------
-- Einsammeln
---------------------------------------------------------------------
local function claimQuest(player: Player, kind: any, index: any): (boolean, string?)
	local data = DataService:GetData(player)
	if not data or (kind ~= "daily" and kind ~= "weekly") or type(index) ~= "number" then
		return false, "Ungültige Anfrage"
	end
	refreshQuests(player)
	local entry = (data.quests :: any)[kind][index]
	if not entry then
		return false, "Auftrag nicht gefunden"
	end
	if entry.claimed then
		return false, "Schon eingesammelt"
	end
	if entry.progress < entry.goal then
		return false, "Noch nicht erfüllt"
	end
	entry.claimed = true
	local reward = Quests.Reward(kind, data.level)
	CurrencyService:AddCash(player, reward.cash, "quest")
	CurrencyService:AddToxin(player, reward.toxin, "quest")
	DataService:Replicate(player, "quests")
	return true, ("Auftrag erledigt! +%s Cash, +%d Toxin"):format(NumberFormat.Compact(reward.cash), reward.toxin)
end

local function claimAchievement(player: Player, id: any): (boolean, string?)
	local data = DataService:GetData(player)
	if not data or type(id) ~= "string" then
		return false, "Ungültige Anfrage"
	end
	local achievement = Achievements.Get(id)
	if not achievement then
		return false, "Unbekannter Erfolg"
	end
	local claimed, reached = Achievements.Status(achievement, data)
	if reached <= claimed then
		return false, "Noch nicht erreicht"
	end
	local tier = claimed + 1
	local reward = Achievements.TierRewards[tier]
	data.achievements[id] = tier
	DataService:Replicate(player, "achievements")
	CurrencyService:AddCash(player, reward.cash, "achievement")
	CurrencyService:AddToxin(player, reward.toxin, "achievement")
	Net.Effect(player, "sound", { name = "LevelUp" })
	return true, ("%s %s – %s! +%s Cash, +%d Toxin"):format(
		Achievements.TierIcons[tier],
		achievement.name,
		Achievements.TierNames[tier],
		NumberFormat.Compact(reward.cash),
		reward.toxin
	)
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function QuestService:Init()
	Net.OnServerInvoke("ClaimQuest", claimQuest, { rate = 3, burst = 6 })
	Net.OnServerInvoke("ClaimAchievement", claimAchievement, { rate = 3, burst = 6 })

	GameEvents.Fired:Connect(onGameEvent)

	CurrencyService.Changed:Connect(function(player: Player, currency: string, _newValue: number, delta: number, reason: string?)
		if currency ~= "cash" or delta <= 0 or not reason or not EARN_REASONS[reason] then
			return
		end
		local data = DataService:GetData(player)
		if not data then
			return
		end
		data.stats.cashEarned += delta
		markDirty(player, "stats")
		addProgress(player, "earn", delta)
	end)

	DataService.ProfileLoaded:Connect(function(player: Player)
		refreshQuests(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		dirty[player] = nil
	end)
end

function QuestService:Start()
	-- Gesammelte Änderungen senden + Tageswechsel prüfen
	task.spawn(function()
		local sinceRefresh = 0
		while true do
			task.wait(1)
			sinceRefresh += 1
			if sinceRefresh >= 30 then
				sinceRefresh = 0
				for _, player in Players:GetPlayers() do
					refreshQuests(player)
				end
			end
			for player, keys in dirty do
				dirty[player] = nil
				if player.Parent == Players then
					for key in keys do
						DataService:Replicate(player, key)
					end
				end
			end
		end
	end)
end

return QuestService
