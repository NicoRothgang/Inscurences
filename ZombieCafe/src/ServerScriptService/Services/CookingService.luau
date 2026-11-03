--!strict
--[[
	CookingService  (ModuleScript)
	Pfad: ServerScriptService/Services/CookingService

	Kochen läuft nur über Zeitstempel (os.time()) und damit auch offline weiter:
	  data.stoves[uid]   = { recipeId?, startedAt?, pausedAt?, pausedTotal, upgrade }
	  data.counters[uid] = { slots = { ["1"] = { recipeId, portions }, ... } }  (siehe CounterUtil)
	  data.fridge[recipeId] = Anzahl gelagerter Gerichte   (Raid-Beute)

	Ablauf: Herd antippen -> Rezept wählen (Cash wird bezahlt, ein Koch-Zombie läuft hin)
	        -> Timer -> fertig -> antippen -> Gericht landet auf einer freien Theke.
	        Bleibt es zu lange liegen (Frische-Zeit, abhängig vom Herd), verbrennt es.

	Kellner holen über ReservePortion() Portionen von den Theken.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Furniture = require(Shared.Configs.Furniture)
local Recipes = require(Shared.Configs.Recipes)
local Stoves = require(Shared.Configs.Stoves)
local CookingUtil = require(Shared.Util.CookingUtil)
local CounterUtil = require(Shared.Util.CounterUtil)
local Upgrades = require(Shared.Configs.Upgrades)
local Ingredients = require(Shared.Configs.Ingredients)
local Monetization = require(Shared.Configs.Monetization)
local GameEvents = require(script.Parent.GameEvents)
local MonetizationService = require(script.Parent.MonetizationService)
local NumberFormat = require(Shared.Util.NumberFormat)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local CurrencyService = require(script.Parent.CurrencyService)
local ProgressionService = require(script.Parent.ProgressionService)
local BuildService = require(script.Parent.BuildService)
local PlotService = require(script.Parent.PlotService)

-- Späte Auflösung (gegenseitige Abhängigkeit mit ZombieService)
local function ZombieService(): any
	return require(script.Parent.ZombieService) :: any
end

local CookingService = {}

---------------------------------------------------------------------
-- Hilfsfunktionen
---------------------------------------------------------------------
local function objectPosition(player: Player, uid: string): Vector3?
	local model = PlotService:GetObjectModel(player, uid)
	return if model then model:GetPivot().Position + Vector3.new(0, 4, 0) else nil
end

local function getStove(player: Player, uid: any): (any, any, any)
	if type(uid) ~= "string" then
		return nil, nil, nil
	end
	local data = DataService:GetData(player)
	if not data then
		return nil, nil, nil
	end
	local object = data.plot.objects[uid]
	local item = object and Furniture.Items[object.id]
	if not item or item.objectType ~= "Stove" then
		return nil, nil, nil
	end
	if not data.stoves[uid] then
		data.stoves[uid] = { pausedTotal = 0, upgrade = 0 }
	end
	return data, object, data.stoves[uid]
end

local function resetStove(stove: any)
	stove.recipeId = nil
	stove.recipeLevel = nil
	stove.speedMul = nil
	stove.freshMul = nil
	stove.portionMul = nil
	stove.startedAt = nil
	stove.pausedAt = nil
	stove.pausedTotal = 0
end

local COUNTER_FULL = "Theken voll! Stell eine weitere Theke auf oder vergrößere sie im Shop unter Verbesserungen."

-- Portionen auf die Theken verteilen. Rückgabe: Uid der ersten benutzten Theke oder nil (alles voll)
local function placeOnCounters(data: any, recipeId: string, portions: number): string?
	if #CounterUtil.CounterUids(data) == 0 then
		return nil
	end
	local plan = CounterUtil.PlanPlacement(data, recipeId, portions)
	if not plan or #plan == 0 then
		return nil
	end
	CounterUtil.ApplyPlacement(data, recipeId, plan)
	return plan[1].uid
end

local function hasFridge(data: any): boolean
	for _, object in data.plot.objects do
		local item = Furniture.Items[object.id]
		if item and item.objectType == "Fridge" then
			return true
		end
	end
	return false
end

-- Herd- und Theken-Einträge mit den platzierten Objekten abgleichen
local function syncEntries(player: Player)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local changedStoves, changedCounters = false, false
	for uid, object in data.plot.objects do
		local item = Furniture.Items[object.id]
		if item and item.objectType == "Stove" and not data.stoves[uid] then
			data.stoves[uid] = { pausedTotal = 0, upgrade = 0 }
			changedStoves = true
		end
	end
	for uid in data.stoves do
		if not data.plot.objects[uid] then
			data.stoves[uid] = nil
			changedStoves = true
		end
	end
	for uid in data.counters do
		if not data.plot.objects[uid] then
			data.counters[uid] = nil
			changedCounters = true
		end
	end
	if changedStoves then
		DataService:Replicate(player, "stoves")
	end
	if changedCounters then
		DataService:Replicate(player, "counters")
	end
end

---------------------------------------------------------------------
-- Kochen
---------------------------------------------------------------------
local function startCooking(player: Player, uid: any, recipeId: any): (boolean, string?)
	local data, object, stove = getStove(player, uid)
	if not data then
		return false, "Herd nicht gefunden"
	end
	if type(recipeId) ~= "string" then
		return false, "Ungültiges Rezept"
	end
	local recipe = Recipes.List[recipeId]
	if not recipe then
		return false, "Unbekanntes Rezept"
	end
	if not CookingUtil.CanCook(object.id, recipe) then
		local stoveType = Stoves.Types[recipe.stoveType]
		return false, ("Dafür brauchst du: %s"):format(if stoveType then stoveType.name else recipe.stoveType)
	end
	local lockReason = Recipes.GetLockReason(recipe, data.level, data.unlockedRecipes)
	if lockReason then
		return false, lockReason
	end
	if stove.recipeId then
		return false, "Auf dem Herd steht schon etwas"
	end
	if not CurrencyService:CanAfford(player, { cash = recipe.cost }) then
		return false, "Nicht genug Cash"
	end
	local enough, missing = Ingredients.HasEnough(data.ingredients, recipe.ingredients)
	if not enough then
		return false, ("Zutaten fehlen: %s – sammle sie in der 🌍 Zutaten-Welt!"):format(missing or "")
	end

	-- Ein Koch-Zombie muss es zubereiten
	local cookOk, cookError, cookBonus, cookPerk = ZombieService():AssignCook(player, uid)
	if not cookOk then
		return false, cookError
	end
	if not CurrencyService:SpendCash(player, recipe.cost, "cook:" .. recipeId) then
		return false, "Nicht genug Cash"
	end
	-- Berufs-Fähigkeit des Kochs (Gärtnerin): manchmal keine Zutaten verbrauchen
	local perkKind = if type(cookPerk) == "table" then cookPerk.kind else nil
	local perkValue = if type(cookPerk) == "table" then tonumber(cookPerk.value) or 0 else 0
	local savedIngredients = perkKind == "ingredientSave" and math.random() < perkValue
	if not savedIngredients then
		for ingredientId, amount in recipe.ingredients or {} do
			data.ingredients[ingredientId] = math.max(0, (data.ingredients[ingredientId] or 0) - amount)
		end
		DataService:Replicate(player, "ingredients")
	end

	stove.recipeId = recipeId
	stove.recipeLevel = data.recipeLevels[recipeId] or 1
	stove.speedMul = Upgrades.CookSpeedMultiplier(data.upgrades)
		* (if MonetizationService:HasPass(player, "fastCook") then Monetization.FastCookMultiplier else 1)
	stove.freshMul = Upgrades.FreshMultiplier(data.upgrades)
	-- Berufs-Fähigkeiten des Kochs: schneller kochen (Köchin, Zauberer), länger frisch (Feuerwehrmann)
	if perkKind == "cookSpeed" then
		stove.speedMul *= 1 - perkValue
	elseif perkKind == "cookFresh" then
		stove.freshMul *= 1 + perkValue
	end
	stove.portionMul = 1 + (cookBonus or 0)
	stove.startedAt = os.time()
	stove.pausedAt = nil
	stove.pausedTotal = 0
	DataService:Replicate(player, "stoves")

	local position = objectPosition(player, uid)
	if position then
		Net.Effect(player, "sound", { name = "Cook", position = position })
	end
	if savedIngredients then
		return true, ("%s wird gekocht! 🌻 Keine Zutaten verbraucht."):format(recipe.name)
	end
	return true, ("%s wird gekocht!"):format(recipe.name)
end

local function pauseCooking(player: Player, uid: any): (boolean, string?)
	local data, object, stove = getStove(player, uid)
	if not data then
		return false, "Herd nicht gefunden"
	end
	local status = CookingUtil.GetStatus(stove, object.id, os.time())
	if status.state ~= "Cooking" then
		return false, "Hier wird gerade nicht gekocht"
	end
	stove.pausedAt = os.time()
	DataService:Replicate(player, "stoves")
	return true, "Pausiert"
end

local function resumeCooking(player: Player, uid: any): (boolean, string?)
	local data, object, stove = getStove(player, uid)
	if not data then
		return false, "Herd nicht gefunden"
	end
	local status = CookingUtil.GetStatus(stove, object.id, os.time())
	if status.state ~= "Paused" then
		return false, "Der Herd ist nicht pausiert"
	end
	stove.pausedTotal = (stove.pausedTotal or 0) + (os.time() - stove.pausedAt)
	stove.pausedAt = nil
	DataService:Replicate(player, "stoves")
	return true, "Weiter geht's"
end

local function cancelCooking(player: Player, uid: any): (boolean, string?)
	local data, object, stove = getStove(player, uid)
	if not data then
		return false, "Herd nicht gefunden"
	end
	local status = CookingUtil.GetStatus(stove, object.id, os.time())
	if status.state ~= "Cooking" and status.state ~= "Paused" then
		return false, "Hier wird gerade nicht gekocht"
	end
	resetStove(stove)
	DataService:Replicate(player, "stoves")
	return true, "Kochen abgebrochen"
end

-- Herde, deren Essen gerade ein Koch holt: [player][stoveUid] = Startzeit (os.clock)
local carrying: { [Player]: { [string]: number } } = {}
local CARRY_TIMEOUT = 40 -- kommt der Koch nicht an (z. B. hängt fest), wird sofort abgestellt
local fullWarned: { [Player]: { [string]: boolean } } = {} -- "Theken voll" nur einmal pro Herd melden

-- autoCarry = der Koch hat es automatisch zur Theke gebracht (auch offline):
-- dann zählt ein inzwischen "verbranntes" Gericht als rechtzeitig abgeholt
local function doCollect(player: Player, uid: any, autoCarry: boolean): (boolean, string?)
	local data, object, stove = getStove(player, uid)
	if not data then
		return false, "Herd nicht gefunden"
	end
	local status = CookingUtil.GetStatus(stove, object.id, os.time())
	local position = objectPosition(player, uid)
	if autoCarry and status.state == "Burnt" then
		status.state = "Ready"
	end

	if status.state == "Burnt" then
		resetStove(stove)
		DataService:Replicate(player, "stoves")
		if position then
			Net.Effect(player, "smoke", { position = position })
		end
		return true, ("%s ist verbrannt und wurde entsorgt."):format(status.recipe.name)
	end
	if status.state ~= "Ready" then
		return false, "Noch nicht fertig"
	end

	local recipe = status.recipe
	local params = status.params :: CookingUtil.Params
	if #CounterUtil.CounterUids(data) == 0 then
		return false, "Du hast keine Theke! Stell eine im Shop auf."
	end
	local counterUid = placeOnCounters(data, recipe.id, params.portions)
	if not counterUid then
		return false, COUNTER_FULL
	end
	resetStove(stove)
	DataService:Replicate(player, "counters")
	DataService:Replicate(player, "stoves")

	DataService:Update(player, "stats", function(stats)
		stats.dishesCooked += 1
		return stats
	end)
	ProgressionService:AddXP(player, recipe.xp, "cook")
	GameEvents.Fire(player, "cook", 1, { recipeId = recipe.id })
	if recipe.toxinReward and recipe.toxinReward > 0 then
		CurrencyService:AddToxin(player, recipe.toxinReward, "recipe")
	end
	if position then
		Net.Effect(player, "sparkle", { position = position })
		Net.Effect(player, "xp", { position = position, amount = recipe.xp })
	end
	local counterPosition = objectPosition(player, counterUid)
	if counterPosition then
		Net.Effect(player, "sparkle", { position = counterPosition })
	end
	return true, ("%s: %d Portionen auf der Theke"):format(recipe.name, params.portions)
end

-- Für den Koch-Zombie: welches Gericht steht auf dem Herd?
function CookingService:GetStoveRecipe(player: Player, stoveUid: string): string?
	local data = DataService:GetData(player)
	local stove = data and data.stoves[stoveUid]
	return if stove then stove.recipeId else nil
end

-- Für den Koch-Zombie: zu welcher Theke trägt er es? (die, auf die es passt, sonst die erste)
function CookingService:CounterFor(player: Player, stoveUid: string): string?
	local data, object, stove = getStove(player, stoveUid)
	if not data then
		return nil
	end
	local status = CookingUtil.GetStatus(stove, object.id, os.time())
	local params = status.params
	if status.recipe and params then
		local plan = CounterUtil.PlanPlacement(data, status.recipe.id, params.portions)
		if plan and plan[1] then
			return plan[1].uid
		end
	end
	return CounterUtil.CounterUids(data)[1]
end

-- Für den Koch-Zombie: angekommen – Essen abstellen (zählt als rechtzeitig abgeholt)
function CookingService:FinishCarry(player: Player, stoveUid: string)
	local pending = carrying[player]
	if pending then
		pending[stoveUid] = nil
	end
	doCollect(player, stoveUid, true)
end

-- Remote: Spieler holt selbst ab (verbranntes bleibt verbrannt)
local function collectDish(player: Player, uid: any): (boolean, string?)
	return doCollect(player, uid, false)
end

-- Gibt es einen Koch-Zombie? Nur dann bringt jemand das Essen automatisch zur Theke
local function hasCook(data: any): boolean
	for _, zombie in data.zombies do
		if zombie.role == "Cook" then
			return true
		end
	end
	return false
end


-- Koch bringt fertige Gerichte zur Theke: online läuft er sichtbar hin (ZombieService),
-- offline wird beim Einloggen sofort abgestellt
local function autoCarry(player: Player, includeBurnt: boolean)
	local data = DataService:GetData(player)
	if not data or not hasCook(data) then
		return
	end
	local pending = carrying[player]
	if not pending then
		pending = {}
		carrying[player] = pending
	end
	local carried = 0
	for uid, stove in data.stoves do
		local object = data.plot.objects[uid]
		if object and stove.recipeId then
			local status = CookingUtil.GetStatus(stove, object.id, os.time())
			if status.state == "Ready" or (includeBurnt and status.state == "Burnt") then
				local started = pending[uid]
				if includeBurnt then
					-- offline: sofort
					if doCollect(player, uid, true) then
						carried += 1
					end
				elseif not started then
					-- passt das Essen überhaupt auf die Theken? Sonst nicht losschicken
					-- (der Koch würde es sonst endlos hin- und hertragen)
					local params = status.params
					local fits = params ~= nil and CounterUtil.PlanPlacement(data, status.recipe.id, params.portions) ~= nil
					if not fits then
						local warned = fullWarned[player]
						if not warned then
							warned = {}
							fullWarned[player] = warned
						end
						if not warned[uid] then
							warned[uid] = true
							Net.Notify(player, ("🍽️ Theken voll – %s bleibt auf dem Herd. Stell eine Theke dazu oder lass die Kellner erst servieren."):format(status.recipe.name), "warning")
						end
						continue
					end
					if fullWarned[player] then
						fullWarned[player][uid] = nil
					end
					if ZombieService():AssignCarry(player, uid) then
						pending[uid] = os.clock()
					else
						doCollect(player, uid, false)
					end
				elseif os.clock() - started > CARRY_TIMEOUT then
					pending[uid] = nil
					doCollect(player, uid, true)
				end
			end
		end
	end
	if includeBurnt and carried > 0 then
		task.delay(5, function()
			if player.Parent then
				Net.Notify(player, ("👨‍🍳 Dein Koch hat %d fertige Gerichte zur Theke gebracht, während du weg warst."):format(carried), "success")
			end
		end)
	end
end

local function upgradeStove(player: Player, uid: any): (boolean, string?)
	local data, _, stove = getStove(player, uid)
	if not data then
		return false, "Herd nicht gefunden"
	end
	if stove.recipeId then
		return false, "Nur leere Herde können aufgewertet werden"
	end
	local nextLevel = (stove.upgrade or 0) + 1
	local upgrade = Stoves.Upgrades[nextLevel]
	if not upgrade then
		return false, "Dieser Herd ist schon voll aufgewertet"
	end
	if not CurrencyService:SpendToxin(player, upgrade.toxin, "stove_upgrade") then
		return false, "Nicht genug Toxin"
	end
	stove.upgrade = nextLevel
	DataService:Replicate(player, "stoves")
	return true, ("Herd auf Stufe %d aufgewertet!"):format(nextLevel)
end

---------------------------------------------------------------------
-- Theken & Kühlschrank
---------------------------------------------------------------------
-- slot = "1"/"2"/... (nil = alle Plätze der Theke)
local function discardCounter(player: Player, uid: any, slot: any): (boolean, string?)
	local data = DataService:GetData(player)
	if not data or type(uid) ~= "string" or not data.counters[uid] then
		return false, "Die Theke ist leer"
	end
	if slot ~= nil then
		if type(slot) ~= "string" or not CounterUtil.GetSlot(data.counters[uid], slot) then
			return false, "Dieser Platz ist leer"
		end
		data.counters[uid].slots[slot] = nil
		CounterUtil.Cleanup(data, uid)
	else
		data.counters[uid] = nil
	end
	DataService:Replicate(player, "counters")
	return true, "Gericht weggeworfen"
end

local function fridgeToCounter(player: Player, recipeId: any): (boolean, string?)
	local data = DataService:GetData(player)
	if not data or type(recipeId) ~= "string" then
		return false, "Ungültige Anfrage"
	end
	local recipe = Recipes.List[recipeId]
	if not recipe or (data.fridge[recipeId] or 0) < 1 then
		return false, "Nicht im Kühlschrank"
	end
	if not hasFridge(data) then
		return false, "Du brauchst einen Kühlschrank"
	end
	if not placeOnCounters(data, recipeId, recipe.portions) then
		return false, COUNTER_FULL
	end
	data.fridge[recipeId] -= 1
	if data.fridge[recipeId] <= 0 then
		data.fridge[recipeId] = nil
	end
	DataService:Replicate(player, "fridge")
	DataService:Replicate(player, "counters")
	return true, ("%s steht auf der Theke"):format(recipe.name)
end

local function fridgeLearn(player: Player, recipeId: any): (boolean, string?)
	local data = DataService:GetData(player)
	if not data or type(recipeId) ~= "string" then
		return false, "Ungültige Anfrage"
	end
	local recipe = Recipes.List[recipeId]
	if not recipe or (data.fridge[recipeId] or 0) < 1 then
		return false, "Nicht im Kühlschrank"
	end
	if not hasFridge(data) then
		return false, "Du brauchst einen Kühlschrank"
	end
	if recipe.source == "Level" or data.unlockedRecipes[recipeId] then
		return false, "Dieses Rezept kennst du schon"
	end
	data.fridge[recipeId] -= 1
	if data.fridge[recipeId] <= 0 then
		data.fridge[recipeId] = nil
	end
	data.unlockedRecipes[recipeId] = true
	DataService:Replicate(player, "fridge")
	DataService:Replicate(player, "unlockedRecipes")
	return true, ("Rezept gelernt: %s!"):format(recipe.name)
end

local function unlockRecipe(player: Player, recipeId: any): (boolean, string?)
	local data = DataService:GetData(player)
	if not data or type(recipeId) ~= "string" then
		return false, "Ungültige Anfrage"
	end
	local recipe = Recipes.List[recipeId]
	if not recipe or recipe.source ~= "Shop" or not recipe.unlockPrice then
		return false, "Dieses Rezept kann man nicht kaufen"
	end
	if data.unlockedRecipes[recipeId] then
		return false, "Schon freigeschaltet"
	end
	if data.level < recipe.level then
		return false, ("Ab Level %d"):format(recipe.level)
	end
	if not CurrencyService:SpendCash(player, recipe.unlockPrice, "recipe:" .. recipeId) then
		return false, "Nicht genug Cash"
	end
	data.unlockedRecipes[recipeId] = true
	DataService:Replicate(player, "unlockedRecipes")
	return true, ("Rezept gekauft: %s (−%s Cash)"):format(recipe.name, NumberFormat.Compact(recipe.unlockPrice))
end

-- Rezept eine Stufe verbessern (mehr Portionen)
local function upgradeRecipe(player: Player, recipeId: any): (boolean, string?)
	local data = DataService:GetData(player)
	if not data or type(recipeId) ~= "string" then
		return false, "Ungültige Anfrage"
	end
	local recipe = Recipes.List[recipeId]
	if not recipe then
		return false, "Unbekanntes Rezept"
	end
	local lockReason = Recipes.GetLockReason(recipe, data.level, data.unlockedRecipes)
	if lockReason then
		return false, lockReason
	end
	local level = data.recipeLevels[recipeId] or 1
	local cost = Recipes.GetUpgradeCost(recipe, level)
	if not cost then
		return false, "Schon auf Höchststufe"
	end
	if not CurrencyService:SpendCash(player, cost, "recipeUpgrade:" .. recipeId) then
		return false, "Nicht genug Cash"
	end
	data.recipeLevels[recipeId] = level + 1
	DataService:Replicate(player, "recipeLevels")
	GameEvents.Fire(player, "upgradeRecipe", 1, { recipeId = recipeId })
	return true, ("%s ist jetzt Stufe %d: %d Portionen!"):format(recipe.name, level + 1, Recipes.GetPortions(recipe, level + 1))
end

---------------------------------------------------------------------
-- API für Kellner / Raids
---------------------------------------------------------------------

-- Nimmt eine Portion von einer Theke. preferred = Bestellung des Gastes (dann NUR dieses Gericht).
-- Rückgabe: (Theken-Uid, Rezept-Id) oder nil
function CookingService:ReservePortion(player: Player, preferred: string?): (string?, string?)
	local data = DataService:GetData(player)
	if not data then
		return nil, nil
	end
	local candidates = {}
	for uid, counter in data.counters do
		if data.plot.objects[uid] and type(counter.slots) == "table" then
			for slot in counter.slots do
				if CounterUtil.GetSlot(counter, slot) then
					table.insert(candidates, { uid = uid, slot = slot })
				end
			end
		end
	end
	if #candidates == 0 then
		return nil, nil
	end
	local pick = candidates[math.random(1, #candidates)]
	if preferred then
		-- Bestellung: nur genau dieses Gericht
		local found = nil
		for _, candidate in candidates do
			if data.counters[candidate.uid].slots[candidate.slot].recipeId == preferred then
				found = candidate
				break
			end
		end
		if not found then
			return nil, nil
		end
		pick = found
	end
	local entry = data.counters[pick.uid].slots[pick.slot]
	local recipeId = entry.recipeId
	entry.portions -= 1
	CounterUtil.Cleanup(data, pick.uid)
	DataService:Replicate(player, "counters")
	return pick.uid, recipeId
end

-- Rezepte, die gerade auf den Theken liegen
function CookingService:GetCounterRecipes(player: Player): { string }
	local data = DataService:GetData(player)
	local list = {}
	if not data then
		return list
	end
	local seen = {}
	for _, counter in data.counters do
		for slot, entry in counter.slots or {} do
			if CounterUtil.GetSlot(counter, slot) and not seen[entry.recipeId] then
				seen[entry.recipeId] = true
				table.insert(list, entry.recipeId)
			end
		end
	end
	return list
end

function CookingService:HasFood(player: Player): boolean
	local data = DataService:GetData(player)
	if not data then
		return false
	end
	return CounterUtil.TotalPortions(data.counters) > 0
end

-- Gericht in den Kühlschrank (Raid-Beute)
function CookingService:AddToFridge(player: Player, recipeId: string, count: number)
	DataService:Update(player, "fridge", function(fridge)
		fridge[recipeId] = (fridge[recipeId] or 0) + count
		return fridge
	end)
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function CookingService:Init()
	Net.OnServerInvoke("StartCooking", startCooking, { rate = 3, burst = 6 })
	Net.OnServerInvoke("PauseCooking", pauseCooking, { rate = 3, burst = 6 })
	Net.OnServerInvoke("ResumeCooking", resumeCooking, { rate = 3, burst = 6 })
	Net.OnServerInvoke("CancelCooking", cancelCooking, { rate = 3, burst = 6 })
	Net.OnServerInvoke("CollectDish", collectDish, { rate = 4, burst = 8 })
	Net.OnServerInvoke("UpgradeStove", upgradeStove, { rate = 2, burst = 4 })
	Net.OnServerInvoke("DiscardCounter", discardCounter, { rate = 3, burst = 6 })
	Net.OnServerInvoke("FridgeToCounter", fridgeToCounter, { rate = 3, burst = 6 })
	Net.OnServerInvoke("FridgeLearn", fridgeLearn, { rate = 2, burst = 4 })
	Net.OnServerInvoke("UnlockRecipe", unlockRecipe, { rate = 2, burst = 4 })
	Net.OnServerInvoke("UpgradeRecipe", upgradeRecipe, { rate = 2, burst = 4 })

	DataService.ProfileLoaded:Connect(function(player: Player)
		syncEntries(player)
		-- offline fertig gewordenes Essen: der Koch hat es rechtzeitig zur Theke gebracht
		task.defer(function()
			pcall(autoCarry, player, true)
		end)
	end)
	game:GetService("Players").PlayerRemoving:Connect(function(player: Player)
		carrying[player] = nil
		fullWarned[player] = nil
	end)
	-- online: fertiges Essen alle 2 Sekunden automatisch zur Theke (verbrennt nicht mehr, solange Platz ist)
	task.spawn(function()
		while true do
			task.wait(2)
			for _, player in game:GetService("Players"):GetPlayers() do
				local ok, err = pcall(autoCarry, player, false)
				if not ok then
					warn("[CookingService] Auto-Theke: " .. tostring(err))
				end
			end
		end
	end)
	BuildService.ObjectPlaced:Connect(function(player: Player)
		syncEntries(player)
	end)
	BuildService.ObjectRemoved:Connect(function(player: Player)
		syncEntries(player)
	end)

	-- Volle Herde/Theken dürfen nicht verkauft werden (Verschieben ist erlaubt)
	BuildService:RegisterRemoveGuard(function(player: Player, uid: string, object: any, action: string)
		if action ~= "sell" then
			return true, nil
		end
		local data = DataService:GetData(player)
		local item = Furniture.Items[object.id]
		if not data or not item then
			return true, nil
		end
		if item.objectType == "Stove" and data.stoves[uid] and data.stoves[uid].recipeId then
			return false, "Auf dem Herd steht noch etwas"
		end
		if item.objectType == "Counter" and data.counters[uid] then
			return false, "Die Theke ist nicht leer"
		end
		return true, nil
	end)
end

function CookingService:Start() end

return CookingService
