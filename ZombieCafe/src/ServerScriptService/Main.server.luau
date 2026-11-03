--!strict
--[[
	Main  (Script)
	Pfad: ServerScriptService/Main

	Startpunkt des Servers:
	  1. Kein Avatar (CharacterAutoLoads = false)
	  2. Ordner ReplicatedStorage/Assets anlegen (für austauschbare Modelle)
	  3. Remotes anlegen
	  4. Beleuchtung einstellen
	  5. Services initialisieren (Init) und starten (Start)
	  6. In Studio: Test-Chatbefehle (/cash, /toxin, /xp, /rating, /resetdata)
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

-- 1. Kein steuerbarer Avatar – der Spieler ist "Besitzer"
Players.CharacterAutoLoads = false
for _, player in Players:GetPlayers() do
	if player.Character then
		player.Character:Destroy()
	end
end

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local AssetLoader = require(Shared.Util.AssetLoader)

-- 2. Assets-Ordner
local assets = ReplicatedStorage:FindFirstChild("Assets")
if not assets then
	assets = Instance.new("Folder")
	assets.Name = "Assets"
	assets.Parent = ReplicatedStorage
end
assert(assets)
for _, category in AssetLoader.Categories do
	if not assets:FindFirstChild(category) then
		local folder = Instance.new("Folder")
		folder.Name = category
		folder.Parent = assets
	end
end

-- 3. Remotes
Net.SetupServer()

-- 4. Beleuchtung (Lighting.Technology = Future bitte manuell im Properties-Fenster setzen,
--    die Eigenschaft ist per Skript nicht änderbar)
local function ensureEffect(className: string, name: string): Instance
	local effect = Lighting:FindFirstChild(name)
	if not effect then
		effect = Instance.new(className)
		effect.Name = name
		effect.Parent = Lighting
	end
	assert(effect)
	return effect
end

local function setupLighting()
	Lighting.ClockTime = 14.5
	Lighting.GeographicLatitude = 35
	Lighting.Brightness = 2.4
	Lighting.Ambient = Color3.fromRGB(112, 98, 88)
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 136, 122)
	Lighting.EnvironmentDiffuseScale = 0.5
	Lighting.EnvironmentSpecularScale = 0.1 -- weniger Spiegelungen (sonst grelle Flecken auf dem Boden)
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.35
	Lighting.FogStart = 0
	Lighting.FogEnd = 100000

	-- Sehr leichte Atmosphäre: kein sichtbarer Nebel bei Kameradistanz ~300 Studs
	local atmosphere = ensureEffect("Atmosphere", "CafeAtmosphere") :: Atmosphere
	atmosphere.Density = 0.06
	atmosphere.Offset = 0
	atmosphere.Haze = 0.4
	atmosphere.Glare = 0
	atmosphere.Color = Color3.fromRGB(255, 236, 214)
	atmosphere.Decay = Color3.fromRGB(150, 170, 200)

	local correction = ensureEffect("ColorCorrectionEffect", "CafeColor") :: ColorCorrectionEffect
	correction.Saturation = 0.15
	correction.Contrast = 0.05
	correction.Brightness = 0.02
	correction.TintColor = Color3.fromRGB(255, 248, 238)

	local bloom = ensureEffect("BloomEffect", "CafeBloom") :: BloomEffect
	bloom.Intensity = 0.25
	bloom.Size = 20
	bloom.Threshold = 2.4 -- nur wirklich Leuchtendes (Neon) glüht, keine Sonnen-Reflexe
end
setupLighting()

-- Tag-Nacht-Wechsel: alle DAY_LENGTH Sekunden ein Tag (Morgen -> Mittag -> Abend, nie stockdunkel)
local DAY_LENGTH = 20 * 60
task.spawn(function()
	local start = os.clock()
	while true do
		local phase = ((os.clock() - start) % DAY_LENGTH) / DAY_LENGTH * math.pi * 2
		local daylight = (math.sin(phase) + 1) / 2 -- 0 = Abend, 1 = Mittag
		-- Abend nicht ganz bis zum Sonnenuntergang (tiefe Sonne blendet über den Boden)
		Lighting.ClockTime = 16.9 - daylight * 3.4
		Lighting.Brightness = 1.6 + daylight * 0.9
		Lighting.OutdoorAmbient = Color3.fromRGB(110, 100, 120):Lerp(Color3.fromRGB(150, 136, 122), daylight)
		task.wait(2)
	end
end)

-- 5. Services (Reihenfolge = Abhängigkeiten)
local Services = script.Parent:WaitForChild("Services")
local DataService = require(Services:WaitForChild("DataService") :: ModuleScript)
local CurrencyService = require(Services:WaitForChild("CurrencyService") :: ModuleScript)
local ProgressionService = require(Services:WaitForChild("ProgressionService") :: ModuleScript)
local PlotService = require(Services:WaitForChild("PlotService") :: ModuleScript)
local ShopService = require(Services:WaitForChild("ShopService") :: ModuleScript)
local BuildService = require(Services:WaitForChild("BuildService") :: ModuleScript)
local NPCService = require(Services:WaitForChild("NPCService") :: ModuleScript)
local CookingService = require(Services:WaitForChild("CookingService") :: ModuleScript)
local CustomerService = require(Services:WaitForChild("CustomerService") :: ModuleScript)
local ZombieService = require(Services:WaitForChild("ZombieService") :: ModuleScript)
local RaidService = require(Services:WaitForChild("RaidService") :: ModuleScript)
local MonetizationService = require(Services:WaitForChild("MonetizationService") :: ModuleScript)
local QuestService = require(Services:WaitForChild("QuestService") :: ModuleScript)
local SocialService = require(Services:WaitForChild("SocialService") :: ModuleScript)
local SimWorldService = require(Services:WaitForChild("SimWorldService") :: ModuleScript)
local MultiplayerService = require(Services:WaitForChild("MultiplayerService") :: ModuleScript)
local TradeService = require(Services:WaitForChild("TradeService") :: ModuleScript)
local CrewService = require(Services:WaitForChild("CrewService") :: ModuleScript)
local EventService = require(Services:WaitForChild("EventService") :: ModuleScript)

local serviceOrder: { any } = {
	DataService,
	CurrencyService,
	ProgressionService,
	MultiplayerService,
	MonetizationService,
	QuestService,
	PlotService,
	ShopService,
	BuildService,
	NPCService,
	CookingService,
	CustomerService,
	ZombieService,
	RaidService,
	SocialService,
	SimWorldService,
	TradeService,
	CrewService,
	EventService,
}

for _, service in serviceOrder do
	service:Init()
end
for _, service in serviceOrder do
	task.spawn(function()
		service:Start()
	end)
end

-- 6. Test-Befehle nur in Studio
local function setupDevCommands()
	if not RunService:IsStudio() then
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = "DevCommands"
	folder.Parent = TextChatService

	local function addCommand(alias: string, handler: (Player, number?) -> ())
		local command = Instance.new("TextChatCommand")
		command.Name = "Dev_" .. alias
		command.PrimaryAlias = "/" .. alias
		command.Parent = folder
		command.Triggered:Connect(function(source: TextSource, text: string)
			local player = Players:GetPlayerByUserId(source.UserId)
			if not player then
				return
			end
			local argument = tonumber(string.match(text, "^%S+%s+(%-?[%d%.]+)") or "")
			handler(player, argument)
		end)
	end

	addCommand("cash", function(player, amount)
		CurrencyService:AddCash(player, math.floor(amount or 1000), "dev")
	end)
	addCommand("toxin", function(player, amount)
		CurrencyService:AddToxin(player, math.floor(amount or 10), "dev")
	end)
	addCommand("xp", function(player, amount)
		ProgressionService:AddXP(player, math.floor(amount or 100), "dev")
	end)
	addCommand("rating", function(player, amount)
		ProgressionService:SetRating(player, amount or 5)
	end)
	addCommand("level", function(player, level)
		if level then
			DataService:Set(player, "level", math.clamp(math.floor(level), 1, 60))
			DataService:Set(player, "xp", 0)
		end
	end)
	-- /daily [tag]: Stammgast-Bonus wieder bereit machen (optional ab Tag 1–7), Fenster öffnet sich
	addCommand("daily", function(player, day)
		local Daily = require(Shared.Configs.Daily)
		local today = Daily.DayNumber(os.time())
		local nextDay = math.clamp(math.floor(day or 1), 1, #Daily.Rewards)
		DataService:Set(player, "daily", { lastClaimDay = today - 1, streak = nextDay - 1 })
	end)
	-- /vip: VIP-Pass zum Testen (nur Anzeige/Shop, bis zum Verlassen)
	addCommand("vip", function(player)
		player:SetAttribute("Pass_vip", true)
	end)
	-- /eipass: Ei-Pässe zum Testen (3× Öffnen, Glückspilz, Pet-Rudel), bis zum Verlassen
	addCommand("eipass", function(player)
		player:SetAttribute("Pass_tripleHatch", true)
		player:SetAttribute("Pass_lucky", true)
		player:SetAttribute("Pass_petSlots", true)
	end)
	addCommand("energy", function(player)
		local data = DataService:GetData(player)
		if data then
			for _, zombie in data.zombies do
				zombie.energy = zombie.maxEnergy
			end
			DataService:Replicate(player, "zombies")
		end
	end)
	addCommand("finishcooking", function(player)
		local data = DataService:GetData(player)
		if data then
			-- Alle laufenden Kochvorgänge sofort fertig (frisch) machen
			local CookingUtil = require(Shared.Util.CookingUtil)
			for uid, stove in data.stoves do
				local object = data.plot.objects[uid]
				if stove.startedAt and stove.recipeId and object then
					local params = CookingUtil.GetParams(object.id, stove.recipeId, stove.upgrade, stove.recipeLevel, stove.speedMul, stove.freshMul, stove.portionMul)
					if params then
						stove.pausedAt = nil
						stove.pausedTotal = 0
						stove.startedAt = os.time() - params.cookTime
					end
				end
			end
			DataService:Replicate(player, "stoves")
		end
	end)
	addCommand("questdone", function(player)
		local data = DataService:GetData(player)
		if data then
			for _, kind in { "daily", "weekly" } do
				for _, entry in (data.quests :: any)[kind] do
					entry.progress = entry.goal
				end
			end
			DataService:Replicate(player, "quests")
		end
	end)
	addCommand("zutaten", function(player, amount)
		local data = DataService:GetData(player)
		if data then
			local Ingredients = require(Shared.Configs.Ingredients)
			for id in Ingredients.List do
				data.ingredients[id] = (data.ingredients[id] or 0) + math.floor(amount or 200)
			end
			DataService:Replicate(player, "ingredients")
		end
	end)
	addCommand("areas", function(player)
		local data = DataService:GetData(player)
		if data then
			local Ingredients = require(Shared.Configs.Ingredients)
			for _, area in Ingredients.Areas do
				data.sim.unlocked[area.id] = true
			end
			DataService:Replicate(player, "sim")
		end
	end)
	-- /pet <petId> [gold]   z. B. /pet mud_blob   oder   /pet phoenix gold
	-- /pet zufall           ein zufälliges Pet
	local petCommand = Instance.new("TextChatCommand")
	petCommand.Name = "Dev_pet"
	petCommand.PrimaryAlias = "/pet"
	petCommand.Parent = folder
	petCommand.Triggered:Connect(function(source: TextSource, text: string)
		local player = Players:GetPlayerByUserId(source.UserId)
		if not player then
			return
		end
		local Pets = require(Shared.Configs.Pets)
		local petId = string.lower(string.match(text, "^%S+%s+(%S+)") or "")
		local golden = string.find(string.lower(text), "gold") ~= nil and petId ~= "gold"
		if petId == "zufall" or petId == "random" then
			local ids = {}
			for id in Pets.List do
				table.insert(ids, id)
			end
			petId = ids[math.random(1, #ids)]
		end
		if SimWorldService:GivePet(player, petId, golden) then
			print(("[Main] %s bekommt %s%s"):format(player.Name, petId, if golden then " (golden)" else ""))
		else
			warn(("[Main] Unbekanntes Pet '%s' – Beispiel: /pet mud_blob"):format(petId))
		end
	end)
	-- Kürbis-Fest: /kerne [n] (n Kerne für den Pass + 10·n Taler), /eventpremium, /eventplus, /eventfertig
	addCommand("kerne", function(player, amount)
		EventService:AddSeeds(player, math.floor(amount or 100))
	end)
	addCommand("eventpremium", function(player)
		EventService:GrantPremium(player)
	end)
	addCommand("eventplus", function(player)
		EventService:GrantPremium(player, true)
	end)
	addCommand("eventfertig", function(player)
		EventService:FinishAll(player)
	end)
	addCommand("boss", function()
		SimWorldService:SpawnBoss()
	end)
	addCommand("resetdata", function(player)
		DataService:ResetData(player)
	end)

	print("[Main] Studio-Befehle aktiv: /cash [n]  /toxin [n]  /xp [n]  /level [n]  /rating [0-5]  /energy  /finishcooking  /questdone  /zutaten [n]  /areas  /boss  /pet <id> [gold]  /eipass  /kerne [n]  /eventpremium  /eventplus  /eventfertig  /resetdata")
end
setupDevCommands()

print("[Main] Zombie-Café-Server gestartet")
