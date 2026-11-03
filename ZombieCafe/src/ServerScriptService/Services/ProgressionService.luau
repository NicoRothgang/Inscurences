--!strict
--[[
	ProgressionService  (ModuleScript)
	Pfad: ServerScriptService/Services/ProgressionService

	  - XP vergeben, Level-Aufstiege mit Belohnung (Configs/Levels)
	  - Café-Rating setzen (berechnet vom CustomerService)
	  - Tägliche Belohnung "Stammgast-Bonus" (Configs/Daily)       Remote ClaimDaily
	  - Tutorial-Fortschritt (Configs/Tutorial)                     Remote AdvanceTutorial
	  - Toxin-Destille: erzeugt Toxin über Zeitstempel (auch offline) Remote CollectGenerator
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Levels = require(Shared.Configs.Levels)
local Economy = require(Shared.Configs.Economy)
local Daily = require(Shared.Configs.Daily)
local Tutorial = require(Shared.Configs.Tutorial)
local Furniture = require(Shared.Configs.Furniture)
local NumberFormat = require(Shared.Util.NumberFormat)
local Signal = require(Shared.Util.Signal)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local CurrencyService = require(script.Parent.CurrencyService)

-- Späte Auflösung (BuildService wird nach diesem Modul geladen)
local function BuildService(): any
	return require(script.Parent.BuildService) :: any
end
local function PlotService(): any
	return require(script.Parent.PlotService) :: any
end

local ProgressionService = {}

-- (player, newLevel)
ProgressionService.LevelUp = Signal.new()

---------------------------------------------------------------------
-- XP & Rating
---------------------------------------------------------------------
function ProgressionService:AddXP(player: Player, amount: number, reason: string?): boolean
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 or amount == math.huge then
		warn(("[ProgressionService] Ungültige XP: %s (%s)"):format(tostring(amount), tostring(reason)))
		return false
	end
	local data = DataService:GetData(player)
	if not data then
		return false
	end

	local level = data.level
	local xp = data.xp + math.floor(amount)
	local startLevel = level

	while level < Levels.MaxLevel do
		local needed = Levels.GetXPForNextLevel(level)
		if xp < needed then
			break
		end
		xp -= needed
		level += 1

		local reward = Levels.GetReward(level)
		if reward.cash > 0 then
			CurrencyService:AddCash(player, reward.cash, "levelup")
		end
		if reward.toxin > 0 then
			CurrencyService:AddToxin(player, reward.toxin, "levelup")
		end
		Net.Notify(player, ("Level %d erreicht! +%d Cash, +%d Toxin"):format(level, reward.cash, reward.toxin), "levelup")
		Net.Effect(player, "sound", { name = "LevelUp" })
		ProgressionService.LevelUp:Fire(player, level)
	end

	if level >= Levels.MaxLevel then
		xp = 0
	end

	if level ~= startLevel then
		DataService:Set(player, "level", level)
	end
	DataService:Set(player, "xp", xp)
	return true
end

-- Café-Rating (0..MaxRating, eine Nachkommastelle)
function ProgressionService:SetRating(player: Player, rating: number)
	if type(rating) ~= "number" or rating ~= rating then
		return
	end
	local clamped = math.clamp(math.floor(rating * 10 + 0.5) / 10, 0, Economy.MaxRating)
	local data = DataService:GetData(player)
	if data and data.cafeRating ~= clamped then
		DataService:Set(player, "cafeRating", clamped)
	end
end

---------------------------------------------------------------------
-- Tägliche Belohnung
---------------------------------------------------------------------
local function claimDaily(player: Player): (boolean, string?)
	local data = DataService:GetData(player)
	if not data then
		return false, "Daten nicht geladen"
	end
	local today = Daily.DayNumber(os.time())
	local daily = data.daily
	if daily.lastClaimDay >= today then
		return false, "Heute schon abgeholt – komm morgen wieder!"
	end
	local streak = if daily.lastClaimDay == today - 1 then (daily.streak % #Daily.Rewards) + 1 else 1
	local reward = Daily.Rewards[streak]
	if reward.cash > 0 then
		CurrencyService:AddCash(player, reward.cash, "daily")
	end
	if reward.toxin > 0 then
		CurrencyService:AddToxin(player, reward.toxin, "daily")
	end
	DataService:Set(player, "daily", { lastClaimDay = today, streak = streak })
	local parts = {}
	if reward.cash > 0 then
		table.insert(parts, NumberFormat.Compact(reward.cash) .. " Cash")
	end
	if reward.toxin > 0 then
		table.insert(parts, reward.toxin .. " Toxin")
	end
	return true, ("Stammgast-Bonus Tag %d: +%s"):format(streak, table.concat(parts, ", +"))
end

---------------------------------------------------------------------
-- Tutorial
---------------------------------------------------------------------
-- step = Nummer des Schritts, der gerade abgeschlossen wurde; -1 = Tutorial überspringen
local function advanceTutorial(player: Player, step: any): (boolean, string?)
	local data = DataService:GetData(player)
	if not data or type(step) ~= "number" then
		return false, "Ungültige Anfrage"
	end
	local tutorial = data.tutorial
	if tutorial.completed then
		return true, nil
	end
	if step == -1 then
		DataService:Set(player, "tutorial", { completed = true, step = #Tutorial.Steps + 1 })
		return true, "Tutorial übersprungen"
	end
	if step ~= tutorial.step then
		return false, "Falscher Schritt"
	end
	if step >= #Tutorial.Steps then
		DataService:Set(player, "tutorial", { completed = true, step = step + 1 })
		CurrencyService:AddCash(player, Tutorial.Reward.cash, "tutorial")
		CurrencyService:AddToxin(player, Tutorial.Reward.toxin, "tutorial")
		return true, ("Tutorial geschafft! +%s Cash, +%d Toxin"):format(NumberFormat.Compact(Tutorial.Reward.cash), Tutorial.Reward.toxin)
	end
	DataService:Set(player, "tutorial", { completed = false, step = step + 1, freeInfectUsed = tutorial.freeInfectUsed })
	return true, nil
end

---------------------------------------------------------------------
-- Toxin-Destille
---------------------------------------------------------------------
local function syncGenerators(player: Player)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local changed = false
	for uid, object in data.plot.objects do
		local item = Furniture.Items[object.id]
		if item and item.objectType == "Generator" and not data.generators[uid] then
			data.generators[uid] = { lastCollect = os.time() }
			changed = true
		end
	end
	for uid in data.generators do
		if not data.plot.objects[uid] then
			data.generators[uid] = nil
			changed = true
		end
	end
	if changed then
		DataService:Replicate(player, "generators")
	end
end

local function collectGenerator(player: Player, uid: any): (boolean, string?)
	local data = DataService:GetData(player)
	if not data or type(uid) ~= "string" then
		return false, "Ungültige Anfrage"
	end
	local object = data.plot.objects[uid]
	local item = object and Furniture.Items[object.id]
	local generator = data.generators[uid]
	if not item or item.objectType ~= "Generator" or not generator then
		return false, "Destille nicht gefunden"
	end
	local interval = item.generatorInterval or 7200
	local storage = item.generatorStorage or 6
	local now = os.time()
	local produced = (now - generator.lastCollect) // interval
	if produced < 1 then
		return false, ("Noch nichts da – nächstes Toxin in %s"):format(NumberFormat.Duration(interval - (now - generator.lastCollect)))
	end
	local amount = math.min(produced, storage)
	if produced >= storage then
		generator.lastCollect = now
	else
		generator.lastCollect += amount * interval
	end
	DataService:Replicate(player, "generators")
	CurrencyService:AddToxin(player, amount, "generator")
	local model = PlotService():GetObjectModel(player, uid)
	if model then
		Net.Effect(player, "toxin", { position = model:GetPivot().Position + Vector3.new(0, 5, 0), amount = amount })
	end
	return true, ("+%d Toxin eingesammelt"):format(amount)
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function ProgressionService:Init()
	Net.OnServerInvoke("ClaimDaily", claimDaily, { rate = 1, burst = 2 })
	Net.OnServerInvoke("AdvanceTutorial", advanceTutorial, { rate = 2, burst = 4 })
	Net.OnServerInvoke("CollectGenerator", collectGenerator, { rate = 2, burst = 4 })
	DataService.ProfileLoaded:Connect(function(player: Player)
		syncGenerators(player)
	end)
end

function ProgressionService:Start()
	BuildService().ObjectPlaced:Connect(function(player: Player)
		syncGenerators(player)
	end)
	BuildService().ObjectRemoved:Connect(function(player: Player)
		syncGenerators(player)
	end)
end

return ProgressionService
