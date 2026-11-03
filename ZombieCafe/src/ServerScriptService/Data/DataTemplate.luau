--!strict
--[[
	DataTemplate  (ModuleScript)
	Pfad: ServerScriptService/Data/DataTemplate

	Vorlage für neue Spielstände. Neue Felder hier eintragen – alte Spielstände
	bekommen sie beim Laden automatisch (TableUtil.Reconcile).
	Bei inkompatiblen Formatänderungen: Version erhöhen + Schritt in Migrations ergänzen.

	Wichtig: Sammlungen (plot.objects, zombies, stoves, ...) bleiben in der Vorlage LEER,
	sonst würde Reconcile ihre Einträge in jeden alten Spielstand kopieren.
	Start-Einrichtung und Start-Zombies kommen über ApplyStarterLayout / ApplyStarterZombies.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Configs.Economy)
local GameConfig = require(Shared.Configs.GameConfig)
local Furniture = require(Shared.Configs.Furniture)
local Ingredients = require(Shared.Configs.Ingredients)
local Pets = require(Shared.Configs.Pets)
local Types = require(Shared.Util.Types)

local DataTemplate = {}

DataTemplate.Version = 5

function DataTemplate.Create(): Types.PlayerData
	return {
		version = DataTemplate.Version,

		cash = Economy.StartCash,
		toxin = Economy.StartToxin,
		xp = 0,
		level = 1,
		cafeRating = Economy.StartRating,

		plot = {
			sizeX = GameConfig.Plot.StartCafeSize.X,
			sizeZ = GameConfig.Plot.StartCafeSize.Y,
			objects = {},
			nextUid = 1,
			floorStyle = Furniture.DefaultFloorStyle,
			wallStyle = Furniture.DefaultWallStyle,
			ownedStyles = {
				[Furniture.DefaultFloorStyle] = true,
				[Furniture.DefaultWallStyle] = true,
			},
			gifts = {}, -- Geschenk-Möbel im Lager (Kürbis-Pass): [itemId] = Anzahl
		},

		stoves = {},
		counters = {},
		fridge = {},
		unlockedRecipes = {},
		recipeLevels = {}, -- [recipeId] = Stufe 2..5 (fehlt = Stufe 1)
		upgrades = {}, -- Café-Verbesserungen: [upgradeId] = Stufe (fehlt = 0)

		zombies = {},
		nextZombieId = 1,
		ownedHats = { None = true },

		generators = {},
		graves = {},
		raids = {},

		daily = { lastClaimDay = 0, streak = 0 },
		tutorial = { completed = false, step = 1 },

		-- Aufträge: Listen-Einträge { id, goal, progress, claimed }
		quests = { day = 0, week = 0, daily = {}, weekly = {} },
		achievements = {}, -- [achievementId] = eingesammelte Stufe
		collection = { recipes = {}, professions = {} }, -- Sammelbuch
		social = { likesReceived = 0, likeDay = 0, likedToday = {}, giftDay = 0, giftsSent = 0, helpDay = 0, helpsToday = 0 },
		rebirths = 0,
		-- Crew (Configs/Social.Crew): id "" = in keiner Crew. week/claimed = eingesammelte Wochenziele
		crew = { id = "", week = 0, claimed = 0 },
		purchases = { receipts = {}, vipZombieGranted = false },

		-- Sammelwelt (Start-Zutaten und Start-Pet kommen über ApplyStarterSim)
		ingredients = {}, -- [ingredientId] = Anzahl (0 bleibt stehen, nie nil setzen)
		pets = { list = {}, equipped = {}, nextUid = 1 },
		petIndex = {}, -- [petId] / [petId_gold] = true, sobald einmal besessen
		sim = { unlocked = { garden = true }, lastArea = "garden" },

		stats = {
			firstJoin = 0,
			lastOnline = 0,
			totalPlaySeconds = 0,
			sessions = 0,
			customersServed = 0,
			customersAngry = 0,
			dishesCooked = 0,
			raidsWon = 0,
			infected = 0,
			cashEarned = 0,
			vipServed = 0,
			wishesFulfilled = 0,
			helped = 0, -- in fremden Cafés geholfen
			satisfaction = 3, -- Zufriedenheit der Gäste 0..5 (gleitender Durchschnitt)
			starPenalties = {}, -- je unbedient gegangenem Gast ein Eintrag mit Ablaufzeit (os.time)
		},

		-- Event-Raum mit Pass (Configs/EventPass). id = Event, für das die Werte gelten (neues Event = neu anfangen)
		event = {
			id = "",
			earned = 0, -- 🌰 verdiente Kürbiskerne (Pass-Fortschritt, werden nie ausgegeben)
			coins = 0, -- 🪙 Kürbistaler (zum Freischalten/Verbessern im Raum)
			premium = false,
			plus = false, -- Premium+ (enthält Premium)
			claimed = {}, -- ["f<Stufe>"] / ["p<Stufe>"] / ["x<Stufe>"] = true
			dishes = {}, -- freigeschaltete Event-Gerichte: [rezeptId] = true
			levels = {}, -- Herd-Stufen im Raum: [slot] = 2..5
			slots = {}, -- freigeschaltete Plätze im Raum: [slot] = true
			stoves = {}, -- [slot] = { recipe, endsAt, portions }
			counters = {}, -- [slot] = { recipe, count }
			lastTick = 0,
			served = 0,
			starter = false, -- Start-Paket Event-Zutaten schon bekommen
		},
		eventGuests = {}, -- dauerhaft freigeschaltete Event-Gäste fürs Café: [gastId] = true

		settings = { music = true, sfx = true, cafeClosed = false }, -- cafeClosed: Pause – keine Gäste, Zombies ruhen
	}
end

-- Stellt die Start-Einrichtung (Furniture.StarterLayout) ins Café. Startobjekte gelten als
-- geschenkt (paid = 0) und bringen beim Verkaufen kein Geld.
function DataTemplate.ApplyStarterLayout(data: any)
	local plot = data.plot
	plot.objects = plot.objects or {}
	plot.nextUid = tonumber(plot.nextUid) or 1
	data.stoves = data.stoves or {}
	for _, entry in Furniture.StarterLayout do
		local item = Furniture.Items[entry.id]
		if item then
			local uid = "o" .. plot.nextUid
			plot.nextUid += 1
			plot.objects[uid] = {
				id = entry.id,
				x = entry.x,
				z = entry.z,
				rot = entry.rot,
				paid = 0,
			}
			if item.objectType == "Stove" then
				data.stoves[uid] = { pausedTotal = 0, upgrade = 0 }
			end
		end
	end
end

-- Sammelwelt: Start-Zutaten und ein Start-Pet (ausgerüstet)
function DataTemplate.ApplyStarterSim(data: any)
	data.ingredients = if type(data.ingredients) == "table" then data.ingredients else {}
	for id, amount in Ingredients.Starter do
		data.ingredients[id] = (data.ingredients[id] or 0) + amount
	end
	data.pets = if type(data.pets) == "table" then data.pets else { list = {}, equipped = {}, nextUid = 1 }
	data.pets.list = data.pets.list or {}
	data.pets.equipped = data.pets.equipped or {}
	data.pets.nextUid = tonumber(data.pets.nextUid) or 1
	local uid = "p" .. data.pets.nextUid
	data.pets.nextUid += 1
	data.pets.list[uid] = { id = Pets.StarterPet }
	table.insert(data.pets.equipped, uid)
end

-- Zwei Start-Zombies: ein Koch und ein Kellner
function DataTemplate.ApplyStarterZombies(data: any)
	data.zombies = data.zombies or {}
	data.nextZombieId = tonumber(data.nextZombieId) or 1
	local starters = {
		{ name = "Schlurfi", profession = "chef", role = "Cook", energy = 300, tip = 3, speed = 3, attack = 3 },
		{ name = "Matschbert", profession = "postman", role = "Waiter", energy = 300, tip = 4, speed = 4, attack = 2 },
	}
	for index, starter in starters do
		local zid = "z" .. data.nextZombieId
		data.nextZombieId += 1
		data.zombies[zid] = {
			name = starter.name,
			profession = starter.profession,
			special = nil,
			energy = starter.energy,
			maxEnergy = starter.energy,
			tip = starter.tip,
			speed = starter.speed,
			attack = starter.attack,
			role = starter.role,
			hat = "Profession",
			skin = index,
			createdAt = os.time(),
		}
	end
end

return DataTemplate
