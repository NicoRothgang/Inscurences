--!strict
--[[
	RaidService  (ModuleScript)
	Pfad: ServerScriptService/Services/RaidService

	Überfälle auf NPC-Cafés (Configs/Raids). Der Kampf wird komplett auf dem Server berechnet;
	der Client bekommt das Ergebnis samt Ereignisliste und spielt es nur als Szene ab.

	StartRaid(raidId, { zombieId, ... }) -> (ok, text, result)
	result = {
	  win, raidId,
	  team    = { { id, name, energy, maxEnergy, energyEnd, attack, appearance } },
	  enemies = { { id, name, hp, attack, boss, appearance } },
	  events  = { { round, attacker, target, damage, ko } },
	  loot    = { cash, toxin, dishes = { recipeId, ... }, unlocked = recipeId? }
	}
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Raids = require(Shared.Configs.Raids)
local Recipes = require(Shared.Configs.Recipes)
local ZombieStats = require(Shared.Configs.ZombieStats)
local NumberFormat = require(Shared.Util.NumberFormat)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local GameEvents = require(script.Parent.GameEvents)
local CurrencyService = require(script.Parent.CurrencyService)
local ProgressionService = require(script.Parent.ProgressionService)
local CookingService = require(script.Parent.CookingService)
local ZombieService = require(script.Parent.ZombieService)

local RaidService = {}

local function roll(attack: number): number
	return math.max(1, math.floor(attack * Raids.DamagePerAttack * (0.8 + math.random() * 0.4)))
end

local function simulate(team: { any }, enemies: { any }): (boolean, { any })
	local events = {}
	for round = 1, Raids.MaxRounds do
		-- Zombies greifen an
		for _, member in team do
			if member.energyEnd > 0 then
				local target = nil
				for _, enemy in enemies do
					if enemy.hpLeft > 0 and not enemy.boss then
						target = enemy
						break
					end
				end
				if not target then
					for _, enemy in enemies do
						if enemy.hpLeft > 0 then
							target = enemy
							break
						end
					end
				end
				if not target then
					return true, events
				end
				local damage = roll(member.attack)
				target.hpLeft = math.max(0, target.hpLeft - damage)
				table.insert(events, { round = round, attacker = member.id, target = target.id, damage = damage, ko = target.hpLeft <= 0 })
			end
		end
		local bossAlive = false
		for _, enemy in enemies do
			if enemy.boss and enemy.hpLeft > 0 then
				bossAlive = true
			end
		end
		if not bossAlive then
			return true, events
		end
		-- Gegner schlagen zurück
		for _, enemy in enemies do
			if enemy.hpLeft > 0 then
				local alive = {}
				for _, member in team do
					if member.energyEnd > 0 then
						table.insert(alive, member)
					end
				end
				if #alive == 0 then
					return false, events
				end
				local target = alive[math.random(1, #alive)]
				local damage = roll(enemy.attack)
				target.energyEnd = math.max(0, target.energyEnd - damage)
				table.insert(events, { round = round, attacker = enemy.id, target = target.id, damage = damage, ko = target.energyEnd <= 0 })
			end
		end
	end
	return false, events
end

local function startRaid(player: Player, raidId: any, zids: any): (boolean, string?, any)
	if type(raidId) ~= "string" or type(zids) ~= "table" then
		return false, "Ungültige Anfrage", nil
	end
	local raid = Raids.Get(raidId)
	local data = DataService:GetData(player)
	if not raid or not data then
		return false, "Unbekanntes Café", nil
	end
	if data.level < raid.level then
		return false, ("Ab Level %d"):format(raid.level), nil
	end
	local now = os.time()
	local record = data.raids[raidId] or { cooldownUntil = 0, wins = 0 }
	if record.cooldownUntil > now then
		return false, ("Das Café erholt sich noch: %s"):format(NumberFormat.Duration(record.cooldownUntil - now)), nil
	end
	if #zids < 1 or #zids > raid.slots then
		return false, ("Wähle 1 bis %d Zombies"):format(raid.slots), nil
	end

	local team = {}
	local seen = {}
	for _, zid in zids do
		if type(zid) ~= "string" or seen[zid] then
			return false, "Ungültiges Team", nil
		end
		seen[zid] = true
		local zombie = data.zombies[zid]
		if not zombie then
			return false, "Zombie nicht gefunden", nil
		end
		if zombie.energy <= 0 then
			return false, ("%s ist erschöpft"):format(zombie.name), nil
		end
		table.insert(team, {
			id = zid,
			name = zombie.name,
			energy = math.floor(zombie.energy),
			energyEnd = math.floor(zombie.energy),
			maxEnergy = zombie.maxEnergy,
			-- Berufs-Fähigkeit: stärker bei Überfällen (Polizist, Ninja)
			attack = math.floor(zombie.attack * (1 + ZombieStats.PerkValue(zombie, "raidAttack")) + 0.5),
			appearance = ZombieService:GetAppearance(zombie),
		})
	end

	local enemies = {}
	for index = 1, raid.defender.count do
		table.insert(enemies, {
			id = "e" .. index,
			name = raid.defender.name,
			hp = raid.defender.hp,
			hpLeft = raid.defender.hp,
			attack = raid.defender.attack,
			boss = false,
			appearance = {
				skin = ZombieStats.SkinColors[(index % #ZombieStats.SkinColors) + 1],
				shirt = raid.defender.shirt,
				pants = raid.defender.pants,
				hat = raid.defender.hat,
				zombie = false,
			},
		})
	end
	table.insert(enemies, {
		id = "boss",
		name = raid.boss.name,
		hp = raid.boss.hp,
		hpLeft = raid.boss.hp,
		attack = raid.boss.attack,
		boss = true,
		appearance = {
			skin = ZombieStats.SkinColors[2],
			shirt = raid.boss.shirt,
			pants = raid.boss.pants,
			hat = raid.boss.hat,
			zombie = false,
			scale = raid.boss.scale or 1.25,
		},
	})

	local win, events = simulate(team, enemies)

	-- Energy übernehmen
	for _, member in team do
		local zombie = data.zombies[member.id]
		if zombie then
			zombie.energy = member.energyEnd
		end
	end
	DataService:Replicate(player, "zombies")
	for _, member in team do
		ZombieService:RefreshZombie(player, member.id)
	end

	local loot = { cash = 0, toxin = 0, dishes = {}, unlocked = nil :: string? }
	if win then
		loot.cash = raid.rewards.cash
		loot.toxin = raid.rewards.toxin
		CurrencyService:AddCash(player, loot.cash, "raid")
		CurrencyService:AddToxin(player, loot.toxin, "raid")
		for _, entry in raid.loot do
			if Recipes.List[entry.recipe] and math.random() < entry.chance then
				table.insert(loot.dishes, entry.recipe)
				CookingService:AddToFridge(player, entry.recipe, 1)
			end
		end
		local recipe = raid.unlockRecipe and Recipes.List[raid.unlockRecipe]
		if recipe and not data.unlockedRecipes[recipe.id] and math.random() < raid.unlockChance then
			DataService:Update(player, "unlockedRecipes", function(unlocked)
				unlocked[recipe.id] = true
				return unlocked
			end)
			loot.unlocked = recipe.id
		end
		ProgressionService:AddXP(player, 20 + raid.level * 5, "raid")
		DataService:Update(player, "stats", function(stats)
			stats.raidsWon += 1
			return stats
		end)
		GameEvents.Fire(player, "raidWin", 1, { raidId = raid.id })
		record.wins += 1
		record.cooldownUntil = now + raid.cooldown
	else
		record.cooldownUntil = now + math.floor(raid.cooldown * Raids.LossCooldownFactor)
	end
	DataService:Update(player, "raids", function(raids)
		raids[raidId] = record
		return raids
	end)

	for _, enemy in enemies do
		enemy.hpLeft = nil
	end
	local result = {
		win = win,
		raidId = raidId,
		team = team,
		enemies = enemies,
		events = events,
		loot = loot,
	}
	local message = if win
		then ("Überfall auf %s geglückt!"):format(raid.name)
		else ("Deine Zombies wurden aus %s geworfen..."):format(raid.name)
	return true, message, result
end

function RaidService:Init()
	Net.OnServerInvoke("StartRaid", startRaid, { rate = 1, burst = 2 })
end

function RaidService:Start() end

return RaidService
