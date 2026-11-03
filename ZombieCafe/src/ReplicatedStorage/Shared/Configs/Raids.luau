--!strict
--[[
	Raids  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Raids

	NPC-Cafés auf der Weltkarte. Kampf (automatisch, serverseitig berechnet):
	  - Jede Runde greift jeder Zombie den ersten lebenden Verteidiger an, danach den Boss.
	  - Schaden = attack * DamagePerAttack * Zufall(0.8 .. 1.2)
	  - Verteidiger und Boss schlagen zurück: Schaden geht von der Energy des Zombies ab.
	  - Zombies mit 0 Energy fallen um. Sieg = Boss besiegt. Nach MaxRounds: Niederlage.

	Beute bei Sieg: rewards (Cash/Toxin), loot (gestohlene Gerichte -> Kühlschrank),
	mit unlockChance wird unlockRecipe dauerhaft freigeschaltet (sonst landet es als Gericht im Kühlschrank).
	map = Position auf der Weltkarte (0..1).
]]

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local Raids = {}

Raids.DamagePerAttack = 6
Raids.MaxRounds = 40
Raids.LossCooldownFactor = 0.25 -- nach Niederlage nur ein Viertel der Abklingzeit

local H = 3600

Raids.List = {
	{
		id = "fries",
		name = "Pommes-Pauls Imbiss",
		icon = "🍟",
		description = "Eine kleine Imbissbude. Perfekt für den ersten Überfall.",
		level = 2,
		slots = 3,
		cooldown = 2 * H,
		floor = rgb(240, 210, 120),
		wall = rgb(230, 90, 60),
		defender = { name = "Frittenjunge", hp = 60, attack = 2, count = 3, shirt = rgb(240, 200, 60), pants = rgb(200, 60, 40), hat = "Cap" },
		boss = { name = "Pommes-Paul", hp = 260, attack = 4, shirt = rgb(250, 250, 250), pants = rgb(200, 60, 40), hat = "ChefHat" },
		rewards = { cash = 800, toxin = 2 },
		loot = { { recipe = "worm_soup", chance = 0.7 }, { recipe = "mud_bun", chance = 0.5 } },
		unlockRecipe = "candy_eyes",
		unlockChance = 0.35,
		map = Vector2.new(0.14, 0.72),
	},
	{
		id = "cakes",
		name = "Café Kreischkuchen",
		icon = "🍰",
		description = "Tante Kreisch verteidigt ihre Torten mit dem Nudelholz.",
		level = 5,
		slots = 3,
		cooldown = 3 * H,
		floor = rgb(250, 220, 230),
		wall = rgb(230, 140, 180),
		defender = { name = "Konditor-Azubi", hp = 110, attack = 3, count = 3, shirt = rgb(250, 240, 245), pants = rgb(230, 140, 180), hat = "ChefHat" },
		boss = { name = "Tante Kreisch", hp = 600, attack = 6, shirt = rgb(200, 80, 140), pants = rgb(120, 60, 100), hat = "SunHat" },
		rewards = { cash = 2_000, toxin = 3 },
		loot = { { recipe = "brain_toast", chance = 0.7 }, { recipe = "eye_omelette", chance = 0.4 } },
		unlockRecipe = "candy_eyes",
		unlockChance = 0.5,
		map = Vector2.new(0.33, 0.45),
	},
	{
		id = "sushi",
		name = "Sushi-Samurai",
		icon = "🍣",
		description = "Schnelle Köche mit noch schnelleren Messern.",
		level = 8,
		slots = 4,
		cooldown = 4 * H,
		floor = rgb(220, 200, 160),
		wall = rgb(170, 40, 40),
		defender = { name = "Sushi-Lehrling", hp = 180, attack = 5, count = 4, shirt = rgb(240, 240, 240), pants = rgb(40, 40, 60), hat = "Headband" },
		boss = { name = "Meister Wasabi", hp = 1_200, attack = 9, shirt = rgb(60, 120, 60), pants = rgb(30, 30, 30), hat = "Headband" },
		rewards = { cash = 5_000, toxin = 5 },
		loot = { { recipe = "fried_fingers", chance = 0.6 }, { recipe = "stolen_sushi", chance = 0.5 } },
		unlockRecipe = "stolen_sushi",
		unlockChance = 0.3,
		map = Vector2.new(0.55, 0.7),
	},
	{
		id = "ranch",
		name = "Grill-Ranch Big Bob",
		icon = "🤠",
		description = "Big Bob grillt alles, was nicht schnell genug wegläuft.",
		level = 11,
		slots = 4,
		cooldown = 6 * H,
		floor = rgb(180, 130, 90),
		wall = rgb(120, 80, 50),
		defender = { name = "Cowboy-Koch", hp = 280, attack = 7, count = 4, shirt = rgb(200, 60, 50), pants = rgb(70, 90, 140), hat = "Cap" },
		boss = { name = "Big Bob", hp = 2_200, attack = 12, scale = 1.4, shirt = rgb(220, 200, 160), pants = rgb(70, 90, 140), hat = "Cap" },
		rewards = { cash = 10_000, toxin = 8 },
		loot = { { recipe = "rib_platter", chance = 0.6 }, { recipe = "ghost_chili", chance = 0.4 } },
		unlockRecipe = "ghost_chili",
		unlockChance = 0.3,
		map = Vector2.new(0.75, 0.42),
	},
	{
		id = "gourmet",
		name = "Le Gourmet Grauenhaft",
		icon = "🍷",
		description = "Feine Küche, feine Gäste, sehr feine Bodyguards.",
		level = 15,
		slots = 5,
		cooldown = 8 * H,
		floor = rgb(60, 50, 70),
		wall = rgb(140, 120, 70),
		defender = { name = "Oberkellner", hp = 400, attack = 9, count = 5, shirt = rgb(30, 30, 30), pants = rgb(30, 30, 30), hat = "Top" },
		boss = { name = "Chef Grauenhaft", hp = 3_800, attack = 15, shirt = rgb(250, 250, 250), pants = rgb(30, 30, 30), hat = "ChefHat" },
		rewards = { cash = 20_000, toxin = 12 },
		loot = { { recipe = "crypt_casserole", chance = 0.6 }, { recipe = "royal_brain", chance = 0.2 } },
		unlockRecipe = "royal_brain",
		unlockChance = 0.08,
		map = Vector2.new(0.86, 0.18),
	},
	{
		id = "castle",
		name = "Draculas Burg-Bistro",
		icon = "🦇",
		description = "Der Endgegner. Er mag kein Knoblauchbrot.",
		level = 20,
		slots = 6,
		cooldown = 12 * H,
		floor = rgb(80, 30, 40),
		wall = rgb(50, 40, 60),
		defender = { name = "Vampir-Diener", hp = 600, attack = 12, count = 5, shirt = rgb(80, 20, 30), pants = rgb(20, 20, 20), hat = "None" },
		boss = { name = "Graf Dracula", hp = 7_000, attack = 20, scale = 1.3, shirt = rgb(20, 20, 20), pants = rgb(20, 20, 20), hat = "Top" },
		rewards = { cash = 50_000, toxin = 25 },
		loot = { { recipe = "wedding_cake", chance = 0.5 }, { recipe = "royal_brain", chance = 0.5 } },
		unlockRecipe = "royal_brain",
		unlockChance = 0.2,
		map = Vector2.new(0.5, 0.15),
	},
} :: { any }

function Raids.Get(id: string): any
	for _, raid in Raids.List do
		if raid.id == id then
			return raid
		end
	end
	return nil
end

return Raids
