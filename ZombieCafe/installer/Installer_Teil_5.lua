--[[
	Zombie-Café – Installer Teil 5 von 17
	Erzeugt von tools/build_installer.py – nicht von Hand bearbeiten.

	So geht's:
	  1. Roblox Studio: Reiter "Ansicht" (View) -> "Befehlsleiste" (Command Bar) einblenden
	  2. Den GESAMTEN Inhalt dieser Datei in die Befehlsleiste einfügen und Enter drücken
	  3. Im Output erscheint "[Installer] Teil 5/17 fertig"
	  4. Mit dem nächsten Teil weitermachen (Reihenfolge ist egal, aber alle Teile ausführen)

	Bestehende Skripte gleichen Namens werden ÜBERSCHRIEBEN.
	Enthaltene Skripte: CookingService, CrewService, CurrencyService, CustomerService
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")
local _, recording = pcall(function()
	return ChangeHistoryService:TryBeginRecording("ZombieCafe Installer Teil 5")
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

install("ServerScriptService", {"Services"}, "CookingService", "ModuleScript", [=[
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
]=])

install("ServerScriptService", {"Services"}, "CrewService", "ModuleScript", [=[
--!strict
--[[
	CrewService  (ModuleScript)
	Pfad: ServerScriptService/Services/CrewService

	Crews (Clans), Werte in Configs/Social.Crew:
	  - Gründen kostet Toxin, Name wird durch den Roblox-Textfilter geprüft.
	  - Einladen nur von Spielern auf demselben Server; die Crew selbst gilt auf allen Servern
	    (DataStore "ZombieCafe_Crews_v1", Schlüssel = Crew-Id).
	  - Alle Mitglieder sammeln gemeinsam Wochenpunkte (über GameEvents). Punkte werden
	    gesammelt und alle 30 Sekunden gespeichert. Jedes Mitglied holt sich die
	    Belohnungen erreichter Wochenziele selbst ab (data.crew.claimed).
	  - Wochen-Rangliste der Crews über einen OrderedDataStore pro Woche.
	In Studio ohne API-Zugriff läuft alles im Arbeitsspeicher (geht beim Stoppen verloren).

	Gespeicherte Crew: { id, name, icon, owner = userId, members = { [userIdString] = Name },
	                     week, points }
	Spieler-Attribut "Crew" = "<icon> <Name>" (für Rangliste und Anzeige).
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage.Shared
local Social = require(Shared.Configs.Social)
local Quests = require(Shared.Configs.Quests)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local CurrencyService = require(script.Parent.CurrencyService)
local GameEvents = require(script.Parent.GameEvents)

local STORE_NAME = "ZombieCafe_Crews_v1"
local BOARD_PREFIX = "ZombieCafe_CrewWeek_"
local FLUSH_INTERVAL = 30
local REFRESH_INTERVAL = 60
local BOARD_CACHE = 120
local INVITE_TIMEOUT = 60

local CrewService = {}

local store: DataStore? = nil
local memory: { [string]: any } = {} -- Ersatz in Studio
local crews: { [string]: any } = {} -- zuletzt bekannter Stand
local crewOf: { [Player]: string } = {}
local pending: { [string]: number } = {} -- noch nicht gespeicherte Punkte
local invites: { [Player]: { [string]: number } } = {}
local boardCache: { any } = {}
local boardFetchedAt = -math.huge
local boardWeek = -1

local function currentWeek(): number
	return Quests.WeekNumber(os.time())
end

local function useMemory(): boolean
	return store == nil or DataService:IsUsingMockStore()
end

local function normalizeWeek(record: any)
	local week = currentWeek()
	if record.week ~= week then
		record.week = week
		record.points = 0
	end
end

---------------------------------------------------------------------
-- Speichern / Laden
---------------------------------------------------------------------
local function readCrew(id: string): any?
	if useMemory() then
		return memory[id]
	end
	local ok, result = pcall(function()
		return (store :: DataStore):GetAsync(id)
	end)
	if not ok then
		warn("[CrewService] Laden fehlgeschlagen: " .. tostring(result))
		return nil
	end
	return result
end

-- transform bekommt den alten Stand und gibt den neuen zurück (nil = nichts ändern)
local function updateCrew(id: string, transform: (any?) -> any?): any?
	if useMemory() then
		local result = transform(memory[id])
		if result ~= nil then
			memory[id] = result
		end
		return result
	end
	local ok, result = pcall(function()
		return (store :: DataStore):UpdateAsync(id, function(old)
			return transform(old)
		end)
	end)
	if not ok then
		warn("[CrewService] Speichern fehlgeschlagen: " .. tostring(result))
		return nil
	end
	return result
end

local function removeCrew(id: string)
	crews[id] = nil
	if useMemory() then
		memory[id] = nil
		return
	end
	local dataStore = store :: DataStore
	pcall(function()
		dataStore:RemoveAsync(id)
	end)
	pcall(function()
		DataStoreService:GetOrderedDataStore(BOARD_PREFIX .. currentWeek()):RemoveAsync(id)
	end)
end

local function memberCount(record: any): number
	local count = 0
	for _ in record.members do
		count += 1
	end
	return count
end

---------------------------------------------------------------------
-- Spieler <-> Crew
---------------------------------------------------------------------
local function setPlayerCrew(player: Player, record: any?)
	local data = DataService:GetData(player)
	if record then
		crewOf[player] = record.id
		crews[record.id] = record
		player:SetAttribute("Crew", ("%s %s"):format(record.icon, record.name))
		if data then
			data.crew.id = record.id
		end
	else
		crewOf[player] = nil
		player:SetAttribute("Crew", nil)
		if data then
			data.crew.id = ""
		end
	end
	if data then
		DataService:Replicate(player, "crew")
	end
end

local function loadPlayerCrew(player: Player)
	local data = DataService:GetData(player)
	if not data or data.crew.id == "" then
		return
	end
	local record = readCrew(data.crew.id)
	if player.Parent ~= Players then
		return
	end
	if record and record.members[tostring(player.UserId)] then
		normalizeWeek(record)
		setPlayerCrew(player, record)
	else
		-- Crew aufgelöst oder rausgeworfen, während man offline war
		setPlayerCrew(player, nil)
		Net.Notify(player, "Du bist in keiner Crew mehr.", "info")
	end
end

local function notifyMembers(id: string, message: string, except: Player?)
	for player, crewId in crewOf do
		if crewId == id and player ~= except then
			Net.Notify(player, message, "info")
		end
	end
end

---------------------------------------------------------------------
-- Punkte
---------------------------------------------------------------------
local function onGameEvent(player: Player, event: string, amount: number)
	local id = crewOf[player]
	local perEvent = Social.Crew.points[event]
	if not id or not perEvent then
		return
	end
	pending[id] = (pending[id] or 0) + perEvent * amount
end

local function flushPoints()
	local list = pending
	pending = {}
	for id, points in list do
		local record = updateCrew(id, function(old)
			if not old then
				return nil
			end
			normalizeWeek(old)
			old.points += points
			return old
		end)
		if record then
			crews[id] = record
			if not useMemory() then
				pcall(function()
					DataStoreService:GetOrderedDataStore(BOARD_PREFIX .. record.week):SetAsync(id, math.floor(record.points))
				end)
			end
		end
	end
end

local function refreshCrews()
	local seen: { [string]: boolean } = {}
	for _, id in crewOf do
		if not seen[id] then
			seen[id] = true
			local record = readCrew(id)
			if record then
				normalizeWeek(record)
				crews[id] = record
			end
		end
	end
end

local function weeklyBoard(): { any }
	local week = currentWeek()
	if useMemory() then
		local list = {}
		for _, record in memory do
			normalizeWeek(record)
			table.insert(list, { name = record.name, icon = record.icon, points = math.floor(record.points) })
		end
		table.sort(list, function(a, b)
			return a.points > b.points
		end)
		return list
	end
	if week == boardWeek and os.clock() - boardFetchedAt < BOARD_CACHE then
		return boardCache
	end
	boardWeek = week
	boardFetchedAt = os.clock()
	local ok, page = pcall(function()
		return DataStoreService:GetOrderedDataStore(BOARD_PREFIX .. week):GetSortedAsync(false, 10):GetCurrentPage()
	end)
	if not ok then
		return boardCache
	end
	local list = {}
	for _, entry in page do
		local record = crews[entry.key] or readCrew(entry.key)
		if record then
			crews[entry.key] = record
			table.insert(list, { name = record.name, icon = record.icon, points = tonumber(entry.value) or 0 })
		end
	end
	boardCache = list
	return list
end

---------------------------------------------------------------------
-- Remotes
---------------------------------------------------------------------
local function filterName(player: Player, name: string): string?
	local ok, result = pcall(function()
		local filtered = TextService:FilterStringAsync(name, player.UserId, Enum.TextFilterContext.PublicChat)
		return filtered:GetNonChatStringForBroadcastAsync()
	end)
	if not ok then
		-- In Studio ist der Filter manchmal nicht erreichbar: dort trotzdem erlauben
		return if RunService:IsStudio() then name else nil
	end
	if type(result) ~= "string" or result ~= name then
		return nil
	end
	return result
end

local function create(player: Player, rawName: any, icon: any): (boolean, string?)
	local data = DataService:GetData(player)
	if not data then
		return false, nil
	end
	if crewOf[player] or data.crew.id ~= "" then
		return false, "Du bist schon in einer Crew"
	end
	if type(rawName) ~= "string" or type(icon) ~= "string" or not table.find(Social.Crew.icons, icon) then
		return false, "Ungültige Eingabe"
	end
	local name = string.gsub(string.gsub(rawName, "^%s+", ""), "%s+$", "")
	local length = utf8.len(name) or 0
	if length < Social.Crew.nameMin or length > Social.Crew.nameMax then
		return false, ("Der Name muss %d bis %d Zeichen lang sein"):format(Social.Crew.nameMin, Social.Crew.nameMax)
	end
	if not filterName(player, name) then
		return false, "Dieser Name ist nicht erlaubt"
	end
	if not CurrencyService:SpendToxin(player, Social.Crew.createToxin, "crew") then
		return false, ("Nicht genug Toxin (%d nötig)"):format(Social.Crew.createToxin)
	end
	local id = HttpService:GenerateGUID(false)
	local record = {
		id = id,
		name = name,
		icon = icon,
		owner = player.UserId,
		members = { [tostring(player.UserId)] = player.DisplayName },
		week = currentWeek(),
		points = 0,
	}
	local saved = updateCrew(id, function(old)
		if old then
			return nil
		end
		return record
	end)
	if not saved then
		CurrencyService:AddToxin(player, Social.Crew.createToxin, "crewRefund")
		return false, "Crew konnte nicht gespeichert werden – bitte später nochmal"
	end
	setPlayerCrew(player, saved)
	return true, ("%s Crew „%s“ gegründet!"):format(icon, name)
end

local function invite(player: Player, targetUserId: any): (boolean, string?)
	local id = crewOf[player]
	local record = id and crews[id]
	local target = type(targetUserId) == "number" and Players:GetPlayerByUserId(targetUserId)
	if not id or not record then
		return false, "Du bist in keiner Crew"
	end
	if not target or target == player then
		return false, "Dieser Spieler ist nicht da"
	end
	if crewOf[target] then
		return false, ("%s ist schon in einer Crew"):format(target.DisplayName)
	end
	if memberCount(record) >= Social.Crew.maxMembers then
		return false, ("Die Crew ist voll (%d)"):format(Social.Crew.maxMembers)
	end
	local list = invites[target]
	if not list then
		list = {}
		invites[target] = list
	end
	list[id] = os.clock()
	Net.Event("CrewInvitation"):FireClient(target, {
		crewId = id,
		name = record.name,
		icon = record.icon,
		from = player.DisplayName,
	})
	return true, ("📨 Einladung an %s geschickt"):format(target.DisplayName)
end

local function respond(player: Player, crewId: any, accept: any): (boolean, string?)
	local list = invites[player]
	local sentAt = type(crewId) == "string" and list and list[crewId]
	if not sentAt or os.clock() - sentAt > INVITE_TIMEOUT then
		return false, "Die Einladung ist abgelaufen"
	end
	if list then
		list[crewId] = nil
	end
	if accept ~= true then
		return true, nil
	end
	if crewOf[player] then
		return false, "Du bist schon in einer Crew"
	end
	local full = false
	local record = updateCrew(crewId, function(old)
		if not old then
			return nil
		end
		if memberCount(old) >= Social.Crew.maxMembers then
			full = true
			return nil
		end
		old.members[tostring(player.UserId)] = player.DisplayName
		normalizeWeek(old)
		return old
	end)
	if full then
		return false, "Die Crew ist inzwischen voll"
	end
	if not record then
		return false, "Diese Crew gibt es nicht mehr"
	end
	setPlayerCrew(player, record)
	notifyMembers(crewId, ("👋 %s ist der Crew beigetreten!"):format(player.DisplayName), player)
	return true, ("%s Willkommen in der Crew „%s“!"):format(record.icon, record.name)
end

-- Mitglied entfernen (Verlassen oder Rauswurf). Gibt den neuen Stand zurück (nil = aufgelöst)
local function removeMember(id: string, userId: number): any?
	local record = updateCrew(id, function(old)
		if not old then
			return nil
		end
		old.members[tostring(userId)] = nil
		if old.owner == userId then
			local nextOwner = next(old.members)
			old.owner = if nextOwner then tonumber(nextOwner) else 0
		end
		return old
	end)
	if record and memberCount(record) == 0 then
		removeCrew(id)
		return nil
	end
	if record then
		crews[id] = record
	end
	return record
end

local function leave(player: Player): (boolean, string?)
	local id = crewOf[player]
	if not id then
		return false, "Du bist in keiner Crew"
	end
	local record = removeMember(id, player.UserId)
	setPlayerCrew(player, nil)
	if record then
		notifyMembers(id, ("%s hat die Crew verlassen."):format(player.DisplayName), nil)
	end
	return true, "Du hast die Crew verlassen"
end

local function kick(player: Player, targetUserId: any): (boolean, string?)
	local id = crewOf[player]
	local record = id and crews[id]
	if not id or not record or record.owner ~= player.UserId then
		return false, "Nur der Crew-Chef kann Mitglieder entfernen"
	end
	if type(targetUserId) ~= "number" or targetUserId == player.UserId or not record.members[tostring(targetUserId)] then
		return false, "Ungültiges Mitglied"
	end
	local name = record.members[tostring(targetUserId)]
	removeMember(id, targetUserId)
	local target = Players:GetPlayerByUserId(targetUserId)
	if target then
		setPlayerCrew(target, nil)
		Net.Notify(target, "Du wurdest aus der Crew entfernt.", "warning")
	end
	return true, ("%s wurde aus der Crew entfernt"):format(tostring(name))
end

local function claim(player: Player): (boolean, string?)
	local data = DataService:GetData(player)
	local id = crewOf[player]
	local record = id and crews[id]
	if not data or not record then
		return false, "Du bist in keiner Crew"
	end
	normalizeWeek(record)
	local week = currentWeek()
	if data.crew.week ~= week then
		data.crew.week = week
		data.crew.claimed = 0
	end
	local cash, toxin, count = 0, 0, 0
	for tier, goal in Social.Crew.goals do
		if tier > data.crew.claimed and record.points + (pending[id] or 0) >= goal.points then
			data.crew.claimed = tier
			cash += Quests.LevelCash(data.level) * goal.cashLevels
			toxin += goal.toxin
			count += 1
		end
	end
	if count == 0 then
		return false, "Noch kein neues Wochenziel erreicht"
	end
	CurrencyService:AddCash(player, cash, "crew")
	CurrencyService:AddToxin(player, toxin, "crew")
	DataService:Replicate(player, "crew")
	return true, ("🏆 %d Wochenziel(e) eingesammelt: +%d Cash, +%d Toxin"):format(count, cash, toxin)
end

local function getCrew(player: Player): (boolean, string?, any)
	local data = DataService:GetData(player)
	if not data then
		return false, nil, nil
	end
	local id = crewOf[player]
	local record = id and crews[id]
	local result: { [string]: any } = { createToxin = Social.Crew.createToxin, board = weeklyBoard() }
	if record and id then
		normalizeWeek(record)
		local members = {}
		for userId, name in record.members do
			local numeric = tonumber(userId) or 0
			table.insert(members, {
				userId = numeric,
				name = name,
				online = Players:GetPlayerByUserId(numeric) ~= nil,
				isOwner = numeric == record.owner,
			})
		end
		table.sort(members, function(a, b)
			if a.online ~= b.online then
				return a.online
			end
			return a.name < b.name
		end)
		result.crew = {
			id = id,
			name = record.name,
			icon = record.icon,
			points = math.floor(record.points + (pending[id] or 0)),
			isOwner = record.owner == player.UserId,
			members = members,
			claimed = if data.crew.week == currentWeek() then data.crew.claimed else 0,
		}
	end
	-- Spieler auf diesem Server ohne Crew (zum Einladen)
	local invitable = {}
	for _, other in Players:GetPlayers() do
		if other ~= player and not crewOf[other] then
			table.insert(invitable, { userId = other.UserId, name = other.DisplayName })
		end
	end
	result.invitable = invitable
	return true, nil, result
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function CrewService:Init()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	store = if ok then result else nil

	Net.OnServerInvoke("CrewCreate", create, { rate = 1, burst = 2 })
	Net.OnServerInvoke("CrewInvite", invite, { rate = 1, burst = 3 })
	Net.OnServerInvoke("CrewRespond", respond, { rate = 1, burst = 3 })
	Net.OnServerInvoke("CrewLeave", leave, { rate = 1, burst = 2 })
	Net.OnServerInvoke("CrewKick", kick, { rate = 1, burst = 3 })
	Net.OnServerInvoke("CrewClaim", claim, { rate = 1, burst = 2 })
	Net.OnServerInvoke("GetCrew", getCrew, { rate = 1, burst = 3 })

	GameEvents.Fired:Connect(onGameEvent)
	DataService.ProfileLoaded:Connect(function(player: Player)
		task.spawn(loadPlayerCrew, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		crewOf[player] = nil
		invites[player] = nil
	end)
end

function CrewService:Start()
	task.spawn(function()
		local sinceRefresh = 0
		while true do
			task.wait(FLUSH_INTERVAL)
			flushPoints()
			sinceRefresh += FLUSH_INTERVAL
			if sinceRefresh >= REFRESH_INTERVAL then
				sinceRefresh = 0
				refreshCrews()
			end
		end
	end)
end

game:BindToClose(function()
	flushPoints()
end)

return CrewService
]=])

install("ServerScriptService", {"Services"}, "CurrencyService", "ModuleScript", [=[
--!strict
--[[
	CurrencyService  (ModuleScript)
	Pfad: ServerScriptService/Services/CurrencyService

	Einzige Stelle, die Cash und Toxin verändert.
	Alle Beträge werden geprüft (positiv, ganzzahlig, endlich) und auf Maximalwerte begrenzt.
	Spend() ist atomar: Es wird alles oder nichts abgezogen.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Configs.Economy)
local Signal = require(Shared.Util.Signal)
local DataService = require(script.Parent.DataService)

export type Currency = "cash" | "toxin"
export type Cost = { cash: number?, toxin: number? }

local MAX: { [string]: number } = {
	cash = Economy.MaxCash,
	toxin = Economy.MaxToxin,
}

local CurrencyService = {}

-- (player, currency, newValue, delta, reason)
CurrencyService.Changed = Signal.new()

local function isValidAmount(amount: any): boolean
	return type(amount) == "number"
		and amount == amount
		and amount > 0
		and amount < math.huge
		and math.floor(amount) == amount
end

local function isCurrency(currency: any): boolean
	return currency == "cash" or currency == "toxin"
end

function CurrencyService:Get(player: Player, currency: Currency): number
	local data = DataService:GetData(player)
	if not data then
		return 0
	end
	return (data :: any)[currency] or 0
end

function CurrencyService:Add(player: Player, currency: Currency, amount: number, reason: string?): boolean
	if not isCurrency(currency) or not isValidAmount(amount) then
		warn(("[CurrencyService] Ungültige Gutschrift: %s %s"):format(tostring(currency), tostring(amount)))
		return false
	end
	local data = DataService:GetData(player)
	if not data then
		return false
	end
	local current = (data :: any)[currency] :: number
	local newValue = math.min(current + amount, MAX[currency])
	DataService:Set(player, currency, newValue)
	CurrencyService.Changed:Fire(player, currency, newValue, newValue - current, reason)
	return true
end

function CurrencyService:CanAfford(player: Player, cost: Cost): boolean
	local data = DataService:GetData(player)
	if not data then
		return false
	end
	local cash = cost.cash or 0
	local toxin = cost.toxin or 0
	if cash < 0 or toxin < 0 then
		return false
	end
	return data.cash >= cash and data.toxin >= toxin
end

-- Zieht Kosten ab. Gibt false zurück, wenn zu wenig Geld da ist (dann wird nichts abgezogen).
-- Zwischen Prüfung und Abzug gibt es keinen yield -> keine Race-Condition.
function CurrencyService:Spend(player: Player, cost: Cost, reason: string?): boolean
	local cash = cost.cash or 0
	local toxin = cost.toxin or 0
	if (cash ~= 0 and not isValidAmount(cash)) or (toxin ~= 0 and not isValidAmount(toxin)) then
		warn(("[CurrencyService] Ungültige Kosten: cash=%s toxin=%s"):format(tostring(cash), tostring(toxin)))
		return false
	end
	if not self:CanAfford(player, cost) then
		return false
	end
	local data = DataService:GetData(player)
	if not data then
		return false
	end
	if cash > 0 then
		local newCash = data.cash - cash
		DataService:Set(player, "cash", newCash)
		CurrencyService.Changed:Fire(player, "cash", newCash, -cash, reason)
	end
	if toxin > 0 then
		local newToxin = data.toxin - toxin
		DataService:Set(player, "toxin", newToxin)
		CurrencyService.Changed:Fire(player, "toxin", newToxin, -toxin, reason)
	end
	return true
end

-- Kurzformen
function CurrencyService:AddCash(player: Player, amount: number, reason: string?): boolean
	return self:Add(player, "cash", amount, reason)
end

function CurrencyService:AddToxin(player: Player, amount: number, reason: string?): boolean
	return self:Add(player, "toxin", amount, reason)
end

function CurrencyService:SpendCash(player: Player, amount: number, reason: string?): boolean
	return self:Spend(player, { cash = amount }, reason)
end

function CurrencyService:SpendToxin(player: Player, amount: number, reason: string?): boolean
	return self:Spend(player, { toxin = amount }, reason)
end

function CurrencyService:Init() end

function CurrencyService:Start() end

return CurrencyService
]=])

install("ServerScriptService", {"Services"}, "CustomerService", "ModuleScript", [=[
--!strict
--[[
	CustomerService  (ModuleScript)
	Pfad: ServerScriptService/Services/CustomerService

	Gäste (nur solange der Besitzer online ist):
	  1. erscheinen an der Straße (Abstand hängt vom Café-Rating ab)
	  2. laufen durch die Tür zu einem freien Stuhl, der an einem Tisch steht
	  3. warten (Geduldsbalken) – ein Kellner-Zombie bringt eine Portion von der Theke
	  4. essen, zahlen Preis + Trinkgeld, geben XP und gehen
	  Ohne Essen nach Ablauf der Geduld: Gast geht verärgert, Zufriedenheit sinkt.

	Gast-Attribute am Modell (für Client-Anzeige und Auswahl):
	  Kind = "Customer", CustomerId, State ("Entering" | "Waiting" | "Eating" | "Leaving" | "Angry" | "Scared"),
	  PatienceEnd, PatienceTotal, OrderIcon, OrderRecipe, DisplayName, Description, InfectCost, Tag "Selectable"
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Customers = require(Shared.Configs.Customers)
local ZombieStats = require(Shared.Configs.ZombieStats)
local Furniture = require(Shared.Configs.Furniture)
local Recipes = require(Shared.Configs.Recipes)
local Ingredients = require(Shared.Configs.Ingredients)
local Economy = require(Shared.Configs.Economy)
local Upgrades = require(Shared.Configs.Upgrades)
local Events = require(Shared.Configs.Events)
local Monetization = require(Shared.Configs.Monetization)
local CookingUtil = require(Shared.Util.CookingUtil)
local PlacementUtil = require(Shared.Util.PlacementUtil)
local Net = require(Shared.Net)
local AssetLoader = require(Shared.Util.AssetLoader)
local DataService = require(script.Parent.DataService)
local CurrencyService = require(script.Parent.CurrencyService)
local ProgressionService = require(script.Parent.ProgressionService)
local PlotService = require(script.Parent.PlotService)
local NPCService = require(script.Parent.NPCService)
local CookingService = require(script.Parent.CookingService)
local GameEvents = require(script.Parent.GameEvents)
local Social = require(Shared.Configs.Social)
local Quests = require(Shared.Configs.Quests)
local MonetizationService = require(script.Parent.MonetizationService)
local MultiplayerService = require(script.Parent.MultiplayerService)

type NPC = NPCService.NPC
type Cell = { x: number, z: number }

export type Customer = {
	id: string,
	player: Player,
	npc: NPC,
	profession: any,
	rarity: string,
	stats: ZombieStats.Stats,
	skin: number,
	appearance: any,
	state: string,
	seatUid: string?,
	seatX: number,
	seatZ: number,
	approachCell: Cell?,
	patienceEnd: number,
	waiterAssigned: boolean,
	seatedAt: number,
	patienceTotal: number?,
	tableItem: any?,
	special: string?, -- "VIP" | "Critic" | "Celebrity" (Configs/Customers.Special)
	wish: string?, -- Wunschgericht (Rezept-Id)
	helped: boolean?, -- ein Besucher hat schon geholfen (mehr Geduld)
}

type PlayerState = {
	customers: { [string]: Customer },
	nextId: number,
	lastSpawn: number,
	reservedSeats: { [string]: string },
	running: boolean,
}

local CustomerService = {}

local states: { [Player]: PlayerState } = {}

---------------------------------------------------------------------
-- Gäste erzeugen
---------------------------------------------------------------------
local function weightedPick(entries: { any }, weightOf: (any) -> number): any
	local total = 0
	for _, entry in entries do
		total += weightOf(entry)
	end
	if total <= 0 then
		return entries[1]
	end
	local roll = math.random() * total
	for _, entry in entries do
		roll -= weightOf(entry)
		if roll <= 0 then
			return entry
		end
	end
	return entries[#entries]
end

local function rollProfession(level: number): any
	local available = {}
	local rarities: { [string]: boolean } = {}
	for _, profession in ZombieStats.Professions do
		if profession.minLevel <= level then
			table.insert(available, profession)
			rarities[profession.rarity] = true
		end
	end
	local rarityList = {}
	for rarity in rarities do
		table.insert(rarityList, rarity)
	end
	local rarity = weightedPick(rarityList, function(name)
		return (ZombieStats.RarityWeights :: any)[name] or 0
	end)
	local candidates = {}
	for _, profession in available do
		if profession.rarity == rarity then
			table.insert(candidates, profession)
		end
	end
	return weightedPick(candidates, function(profession)
		return profession.weight
	end)
end

local function rollStats(profession: any): ZombieStats.Stats
	local range = (ZombieStats.RarityRanges :: any)[profession.rarity]
	local function stat(name: string): number
		local value = math.random(range.stat[1], range.stat[2]) + (profession.bias[name] or 0)
		return math.clamp(value, ZombieStats.StatMin, ZombieStats.StatMax)
	end
	local energy = math.random(range.energy[1], range.energy[2]) + (profession.bias.energy or 0)
	return {
		energy = math.clamp(math.floor(energy / 10) * 10, ZombieStats.EnergyMin, ZombieStats.EnergyMax),
		tip = stat("tip"),
		speed = stat("speed"),
		attack = stat("attack"),
	}
end

local RARITY_NAMES = { Common = "Gewöhnlich", Uncommon = "Selten", Rare = "Sehr selten" }

local function describe(customer: Customer): string
	local stats = customer.stats
	local text = ("%s · ⚡ Energy %d · 💰 Trinkgeld %d · 👟 Tempo %d · 💪 Stärke %d"):format(
		(RARITY_NAMES :: any)[customer.rarity] or customer.rarity,
		stats.energy,
		stats.tip,
		stats.speed,
		stats.attack
	)
	-- Fähigkeit als Zombie (hilft beim Entscheiden, wen man infiziert)
	local profession = (customer :: any).profession
	local perk = if type(profession) == "table" then profession.perk else nil
	if perk then
		text ..= "\nAls Zombie: " .. perk.text
	end
	return text
end

---------------------------------------------------------------------
-- Sitzplätze
---------------------------------------------------------------------
-- Zelle -> Tisch-Item (für Sitzplätze und Tisch-Boni)
local function tableCells(data: any): ({ [number]: any }, { [number]: string })
	local cells = {}
	local uids = {}
	for uid, object in data.plot.objects do
		local item = Furniture.Items[object.id]
		if item and item.objectType == "Table" then
			local sizeX, sizeZ = PlacementUtil.GetFootprint(object.id, object.rot)
			for x = object.x, object.x + sizeX - 1 do
				for z = object.z, object.z + sizeZ - 1 do
					cells[x * 1000 + z] = item
					uids[x * 1000 + z] = uid
				end
			end
		end
	end
	return cells, uids
end

-- Bester Tisch neben einem Stuhl (Spezial-Tische geben Boni)
-- Rückgabe: Tisch-Eintrag (Configs/Furniture), uid des Tisches und das Tisch-Feld neben dem Stuhl
local function tableForSeat(data: any, seatUid: string): (any, string?, { x: number, z: number }?)
	local object = data.plot.objects[seatUid]
	if not object then
		return nil, nil, nil
	end
	local tables, uids = tableCells(data)
	local best, bestUid, bestCell = nil, nil, nil
	local x, z = object.x, object.z
	for _, cell in { { x = x + 1, z = z }, { x = x - 1, z = z }, { x = x, z = z + 1 }, { x = x, z = z - 1 } } do
		local key = cell.x * 1000 + cell.z
		local item = tables[key]
		if item and (not best or item.level > best.level) then
			best, bestUid, bestCell = item, uids[key], cell
		end
	end
	return best, bestUid, bestCell
end

-- Alle Stühle, die direkt an einem Tisch stehen
local function usableSeats(player: Player): { string }
	local data = DataService:GetData(player)
	if not data then
		return {}
	end
	local tables = tableCells(data)
	local seats = {}
	for uid, object in data.plot.objects do
		local item = Furniture.Items[object.id]
		if item and item.objectType == "Chair" then
			local x, z = object.x, object.z
			if tables[(x + 1) * 1000 + z] or tables[(x - 1) * 1000 + z] or tables[x * 1000 + z + 1] or tables[x * 1000 + z - 1] then
				table.insert(seats, uid)
			end
		end
	end
	return seats
end

-- Sitzplatz: Hüfte auf der Sitzfläche, Blick immer zum Tisch (tableWorld), etwas nach vorne gerückt
local function seatCFrame(player: Player, seatUid: string, hipOffset: number, tableWorld: Vector3?): CFrame?
	local model = PlotService:GetObjectModel(player, seatUid)
	if not model or not model.PrimaryPart then
		return nil
	end
	local base = model.PrimaryPart :: BasePart
	local seat = base:FindFirstChild("SeatPoint") :: Attachment?
	local position: Vector3
	if seat then
		position = seat.WorldPosition
	else
		-- eigenes Stuhl-Modell ohne SeatPoint: Sitzfläche von oben ertasten
		local floorY = base.Position.Y - base.Size.Y / 2
		position = Vector3.new(base.Position.X, floorY + 1.9, base.Position.Z)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { model }
		local hit = workspace:Raycast(Vector3.new(base.Position.X, floorY + 8, base.Position.Z), Vector3.new(0, -8, 0), params)
		if hit and hit.Position.Y > floorY + 1 and hit.Position.Y < floorY + 3.2 then
			position = hit.Position
		end
	end
	local look = base.CFrame.LookVector
	if tableWorld then
		local toTable = Vector3.new(tableWorld.X - position.X, 0, tableWorld.Z - position.Z)
		if toTable.Magnitude > 0.1 then
			look = toTable.Unit
		end
	end
	-- R6 sitzend: Hüfte (Rumpf-Unterkante) auf Sitzhöhe, leicht zur Tischkante gerückt
	local rootPosition = position + look * 0.35 + Vector3.new(0, hipOffset, 0)
	return CFrame.lookAt(rootPosition, rootPosition + look)
end

---------------------------------------------------------------------
-- Zufriedenheit & Rating
---------------------------------------------------------------------
function CustomerService:AddSatisfaction(player: Player, score: number, weight: number?)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	DataService:Update(player, "stats", function(stats)
		stats.satisfaction += (score - stats.satisfaction) * (weight or Customers.SatisfactionSmoothing)
		return stats
	end)
	CustomerService:RecomputeRating(player)
end

-- Anzahl angebotener Gerichte: freigeschaltet und ein passender Herd steht im Café
-- (Zutaten zählen nicht mit, sonst würden die Sterne mit dem Vorrat schwanken)
local function offeredDishCount(data: any): number
	local stoveIds = {}
	for _, object in data.plot.objects do
		local item = Furniture.Items[object.id]
		if item and item.objectType == "Stove" then
			stoveIds[object.id] = true
		end
	end
	local count = 0
	for _, recipe in Recipes.List do
		if recipe.source ~= "Event" and not Recipes.GetLockReason(recipe, data.level, data.unlockedRecipes) then
			for stoveId in stoveIds do
				if CookingUtil.CanCook(stoveId, recipe) then
					count += 1
					break
				end
			end
		end
	end
	return count
end

-- Aktueller Stern-Abzug durch unbediente Gäste (abgelaufene Einträge werden entfernt)
local function starPenalty(data: any): number
	local list = data.stats.starPenalties
	if type(list) ~= "table" then
		data.stats.starPenalties = {}
		return 0
	end
	local now = os.time()
	local total = 0
	for index = #list, 1, -1 do
		local entry = list[index]
		if type(entry) ~= "table" or (tonumber(entry.expires) or 0) <= now then
			table.remove(list, index)
		else
			total += tonumber(entry.stars) or 0
		end
	end
	return math.min(total, Customers.MaxStarPenalty)
end

-- Gast ist unbedient gegangen: Sterne für StarPenaltyMinutes abziehen
function CustomerService:AddStarPenalty(player: Player, stars: number)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	if type(data.stats.starPenalties) ~= "table" then
		data.stats.starPenalties = {}
	end
	table.insert(data.stats.starPenalties, { stars = stars, expires = os.time() + Customers.StarPenaltyMinutes * 60 })
	DataService:Replicate(player, "stats")
	CustomerService:RecomputeRating(player)
end

-- Gut bedient: macht einen Teil des Abzugs wieder gut (vom ältesten Abzug)
function CustomerService:HealStarPenalty(player: Player, stars: number)
	local data = DataService:GetData(player)
	local list = data and data.stats.starPenalties
	if type(list) ~= "table" or #list == 0 then
		return
	end
	local left = stars
	while left > 0 and #list > 0 do
		local entry = list[1]
		local value = tonumber(entry.stars) or 0
		if value <= left then
			left -= value
			table.remove(list, 1)
		else
			entry.stars = value - left
			left = 0
		end
	end
	CustomerService:RecomputeRating(player)
end

-- Rating = Einrichtungs-Sterne (Deko) + Speisekarten-Sterne (angebotene Gerichte)
--          − Abzug für unbediente Gäste (jeweils 30 Min.)
function CustomerService:RecomputeRating(player: Player)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	-- Einrichtung: Deko zählt mit ihrem Deko-Wert, alle anderen Möbel (Tische, Stühle, Herde …) ein bisschen
	local decor = 0
	for _, object in data.plot.objects do
		local item = Furniture.Items[object.id]
		if item and item.decorValue then
			decor += item.decorValue
		elseif item then
			decor += Customers.FurniturePoints
		end
	end
	local menu = math.min(Customers.MenuStars, offeredDishCount(data) / Customers.DishesPerStar)
	local decoration = math.min(Customers.DecorStars, decor / Customers.DecorPerStar)
	ProgressionService:SetRating(player, math.clamp(menu + decoration - starPenalty(data), 0, Economy.MaxRating))
end

---------------------------------------------------------------------
-- Ablauf eines Gastes
---------------------------------------------------------------------
local function setState(customer: Customer, state: string)
	customer.state = state
	if customer.npc.alive then
		customer.npc.model:SetAttribute("State", state)
	end
end

local function removeCustomer(customer: Customer)
	local state = states[customer.player]
	if state then
		state.customers[customer.id] = nil
		if customer.seatUid and state.reservedSeats[customer.seatUid] == customer.id then
			state.reservedSeats[customer.seatUid] = nil
		end
	end
	NPCService:Despawn(customer.npc)
end

local function leave(customer: Customer, state: string, speed: number?)
	if customer.state == "Leaving" or customer.state == "Angry" or customer.state == "Scared" then
		return
	end
	setState(customer, state)
	local npc = customer.npc
	npc.model:SetAttribute("PatienceEnd", nil)
	npc.model:SetAttribute("OrderRecipe", nil)
	CollectionService:RemoveTag(npc.model, "Selectable")
	local playerState = states[customer.player]
	if playerState and customer.seatUid and playerState.reservedSeats[customer.seatUid] == customer.id then
		playerState.reservedSeats[customer.seatUid] = nil
	end
	task.spawn(function()
		-- Vom Stuhl aufstehen: auf die Zugangszelle stellen
		if customer.approachCell then
			local cell = customer.approachCell :: Cell
			NPCService:StandAt(npc, NPCService:CellToWorld(customer.player, cell.x, cell.z), nil)
		end
		NPCService:WalkOut(npc, speed or ZombieStats.WalkSpeed(customer.stats.speed, false))
		removeCustomer(customer)
	end)
end

-- Besonderer Gast? (VIP, Kritiker, Promi)
local function rollSpecial(data: any): string?
	local level = data.level
	-- dauerhafte Event-Gäste (nur, wenn im Pass freigeschaltet)
	local eventGuests = if type(data.eventGuests) == "table" then data.eventGuests else {}
	for _, key in { "PumpkinCount", "PumpkinQueen", "PumpkinFarmer" } do
		local special = Customers.Special[key]
		if special and eventGuests[special.eventGuest] and math.random() < special.chance then
			return key
		end
	end
	for _, key in { "Celebrity", "Critic", "VIP" } do
		local special = Customers.Special[key]
		if level >= special.minLevel and math.random() < special.chance then
			return key
		end
	end
	return nil
end

-- Rezepte, die der Spieler gerade kochen kann (freigeschaltet + passender Herd vorhanden)
local function cookableRecipes(data: any): { string }
	local stoveIds = {}
	for _, object in data.plot.objects do
		local item = Furniture.Items[object.id]
		if item and item.objectType == "Stove" then
			stoveIds[object.id] = true
		end
	end
	local list = {}
	local cooked = (data.collection and data.collection.recipes) or {}
	for id, recipe in Recipes.List do
		-- nur, was der Spieler gerade wirklich kochen kann: freigeschaltet, Zutaten für eine
		-- Runde vorhanden; Event-Rezepte erst, wenn er sie selbst schon einmal gekocht hat
		local available = not Recipes.GetLockReason(recipe, data.level, data.unlockedRecipes)
			and (recipe.source ~= "Event" or cooked[id] == true)
			and Ingredients.HasEnough(data.ingredients, recipe.ingredients)
		if available then
			for stoveId in stoveIds do
				if CookingUtil.CanCook(stoveId, recipe) then
					table.insert(list, id)
					break
				end
			end
		end
	end
	return list
end

-- Bestellung: ein Gericht aus den kochbaren Rezepten (teils bevorzugt, was schon auf der Theke liegt)
local function chooseWish(player: Player, data: any, special: string?): string?
	if special ~= "VIP" and math.random() > Customers.WishChance then
		return nil
	end
	local cookable = cookableRecipes(data)
	local cookableSet = {}
	for _, id in cookable do
		cookableSet[id] = true
	end
	local onCounter = {}
	for _, id in CookingService:GetCounterRecipes(player) do
		if cookableSet[id] then
			table.insert(onCounter, id)
		end
	end
	-- Gewichtung: Gerichte nahe am eigenen Level werden viel öfter bestellt, alte nur ab und zu
	-- (sonst bestellt mit Level 20 jeder noch Matschbrötchen und man verdient kaum etwas)
	local function weightOf(id: string): number
		local recipe = Recipes.List[id]
		local behind = data.level - (if recipe then recipe.level else 1)
		if behind <= Customers.OrderNearLevels then
			return Customers.OrderWeightNear
		elseif behind <= Customers.OrderNearLevels * 2 then
			return Customers.OrderWeightMid
		end
		return Customers.OrderWeightOld
	end
	local function pick(list: { string }): string?
		local total = 0
		for _, id in list do
			total += weightOf(id)
		end
		if total <= 0 then
			return nil
		end
		local roll = math.random() * total
		for _, id in list do
			roll -= weightOf(id)
			if roll <= 0 then
				return id
			end
		end
		return list[#list]
	end
	if #onCounter > 0 and math.random() < Customers.OrderFromCounterChance then
		return pick(onCounter)
	end
	if #cookable > 0 then
		return pick(cookable)
	end
	return nil
end

local function spawnCustomer(player: Player, playerState: PlayerState)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	-- freien Sitzplatz suchen
	local seats = usableSeats(player)
	local free = {}
	for _, uid in seats do
		if not playerState.reservedSeats[uid] then
			table.insert(free, uid)
		end
	end
	if #free == 0 then
		return
	end
	local seatUid = free[math.random(1, #free)]
	local approach = NPCService:FindApproachCell(player, seatUid, nil)
	if not approach then
		return
	end

	local profession = rollProfession(data.level)
	local stats = rollStats(profession)
	local skin = math.random(1, #ZombieStats.SkinColors)
	local appearance = {
		skin = ZombieStats.SkinColors[skin],
		shirt = profession.shirt,
		pants = profession.pants,
		hair = ZombieStats.HairColors[math.random(1, #ZombieStats.HairColors)],
		hat = profession.hat,
		zombie = false,
		profession = profession.id,
		professionHat = true,
	}
	-- besonderer Gast? Event-Gäste haben eine eigene Figur (Assets/Characters/Guest_<model>)
	local special = rollSpecial(data)
	local specialModel = special and Customers.Special[special].model
	if specialModel and AssetLoader.Find("Characters", "Guest_" .. specialModel) then
		appearance.profession = specialModel
		appearance.hat = nil
		appearance.professionHat = false
	end
	playerState.nextId += 1
	local id = "c" .. playerState.nextId
	local npc = NPCService:Spawn(player, id, "Customer", appearance, NPCService:GetSpawnCFrame(player))
	if not npc then
		return
	end

	local customer: Customer = {
		id = id,
		player = player,
		npc = npc,
		profession = profession,
		rarity = profession.rarity,
		stats = stats,
		skin = skin,
		appearance = appearance,
		state = "Entering",
		seatUid = seatUid,
		seatX = data.plot.objects[seatUid].x,
		seatZ = data.plot.objects[seatUid].z,
		approachCell = approach,
		patienceEnd = 0,
		waiterAssigned = false,
		seatedAt = 0,
		special = special,
	}
	playerState.customers[id] = customer
	playerState.reservedSeats[seatUid] = id

	local model = npc.model
	model:SetAttribute("CustomerId", id)
	model:SetAttribute("State", "Entering")
	local specialInfo = customer.special and Customers.Special[customer.special]
	model:SetAttribute("DisplayName", if specialInfo
		then ("%s %s (%s)"):format(specialInfo.icon, specialInfo.name, profession.name)
		else ("%s %s"):format(profession.icon, profession.name))
	model:SetAttribute("Special", customer.special)
	model:SetAttribute("SpecialIcon", if specialInfo then specialInfo.icon else nil)
	model:SetAttribute("Description", describe(customer))
	model:SetAttribute("InfectCost", ZombieStats.GetInfectCost(stats))
	model:SetAttribute("Rarity", profession.rarity)
	CollectionService:AddTag(model, "Selectable")

	task.spawn(function()
		local speed = ZombieStats.WalkSpeed(stats.speed, false)
		local arrived = NPCService:WalkToCell(npc, approach, speed)
		if not arrived or customer.state ~= "Entering" then
			if customer.state == "Entering" then
				leave(customer, "Leaving", nil)
			end
			return
		end
		local currentData = DataService:GetData(player)
		local tableItem, tableUid, tableCell = nil, nil, nil
		if currentData then
			tableItem, tableUid, tableCell = tableForSeat(currentData, seatUid)
		end
		local tableWorld = if tableCell then NPCService:CellToWorld(player, tableCell.x, tableCell.z) else nil
		-- Abstand Wurzel -> Rumpf-Unterkante (eigene Körper haben andere Maße als R6)
		local torso = npc.model:FindFirstChild("Torso")
		local hipOffset = if torso and torso:IsA("BasePart")
			then (torso.Position.Y - torso.Size.Y / 2) - npc.root.Position.Y
			else -npc.model:GetScale()
		local cframe = seatCFrame(player, seatUid, math.clamp(-hipOffset, 0.5, 3), tableWorld)
		if not cframe or not PlotService:GetObjectModel(player, seatUid) then
			leave(customer, "Leaving", nil)
			return
		end
		NPCService:PlaceAt(npc, cframe, true)
		NPCService:SetPose(npc, "Sit")
		customer.seatedAt = os.time()
		customer.tableItem = tableItem
		-- damit der Client das Gericht genau auf diesen Tisch stellen kann
		model:SetAttribute("TableUid", tableUid)
		local patience = Customers.Patience + Upgrades.ExtraPatience(currentData and currentData.upgrades) + (if tableItem then tableItem.tablePatience or 0 else 0)
		customer.patienceTotal = patience
		customer.patienceEnd = os.time() + patience
		model:SetAttribute("PatienceTotal", patience)
		model:SetAttribute("PatienceEnd", customer.patienceEnd)
		if currentData then
			customer.wish = chooseWish(player, currentData, customer.special)
			model:SetAttribute("WishRecipe", customer.wish)
		end
		setState(customer, "Waiting")
	end)
end

local lastRatingCheck: { [Player]: number } = {}
local function tick(player: Player, playerState: PlayerState)
	-- abgelaufene Stern-Abzüge regelmäßig herausrechnen
	if os.clock() - (lastRatingCheck[player] or 0) > 20 then
		lastRatingCheck[player] = os.clock()
		CustomerService:RecomputeRating(player)
	end
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local now = os.time()
	-- Café geschlossen: wartende Gäste gehen freundlich (ohne Stern-Abzug), Essende essen auf
	if data.settings and data.settings.cafeClosed then
		for _, customer in playerState.customers do
			if (customer.state == "Waiting" and not customer.waiterAssigned) or customer.state == "Entering" then
				leave(customer, "Leaving", nil)
			end
		end
	end
	-- Geduld abgelaufen?
	for _, customer in playerState.customers do
		if customer.state == "Waiting" and not customer.waiterAssigned and now > customer.patienceEnd then
			DataService:Update(player, "stats", function(stats)
				stats.customersAngry += 1
				return stats
			end)
			if customer.special == "Critic" then
				CustomerService:AddSatisfaction(player, 0, Customers.Special.Critic.boost)
				CustomerService:AddStarPenalty(player, Customers.CriticStarPenalty)
				Net.Notify(player, ("📝 Der Restaurantkritiker ist verärgert gegangen – schlechte Kritik! (−%s ⭐ für %d Min.)"):format((string.gsub(tostring(Customers.CriticStarPenalty), "%.", ",")), Customers.StarPenaltyMinutes), "warning")
			else
				CustomerService:AddSatisfaction(player, 0)
				CustomerService:AddStarPenalty(player, Customers.AngryStarPenalty)
				Net.Notify(player, ("😠 Ein Gast ist unbedient gegangen: −%s ⭐ für %d Min."):format((string.gsub(tostring(Customers.AngryStarPenalty), "%.", ",")), Customers.StarPenaltyMinutes), "warning")
			end
			leave(customer, "Angry", nil)
		elseif (customer.state == "Waiting" or customer.state == "Eating") and not customer.npc.alive then
			removeCustomer(customer)
		end
	end
	-- Neue Gäste
	local count = 0
	for _ in playerState.customers do
		count += 1
	end
	-- geschlossen (Pause): keine neuen Gäste, die anwesenden essen noch auf
	if data.settings and data.settings.cafeClosed then
		return
	end
	-- jeder freie Platz wird belegt (spawnCustomer bricht ab, wenn keiner frei ist)
	local interval = Customers.SeatFillInterval * Upgrades.SpawnIntervalMultiplier(data.upgrades)
	if count < Customers.MaxPerPlot + Upgrades.ExtraGuests(data.upgrades) and os.clock() - playerState.lastSpawn >= interval then
		playerState.lastSpawn = os.clock()
		spawnCustomer(player, playerState)
	end
end

---------------------------------------------------------------------
-- API für Zombies (Kellner)
---------------------------------------------------------------------
function CustomerService:GetCustomer(player: Player, id: string): Customer?
	local playerState = states[player]
	return if playerState then playerState.customers[id] else nil
end

-- Kellner sucht Arbeit: wartender Gast + eine Portion von der Theke (wird sofort reserviert)
function CustomerService:GetJob(player: Player): (Customer?, string?, string?)
	local playerState = states[player]
	if not playerState then
		return nil, nil, nil
	end
	-- Besondere Gäste zuerst, sonst wer am längsten wartet – aber nur, wenn die Bestellung auf der Theke liegt
	local available = {}
	for _, id in CookingService:GetCounterRecipes(player) do
		available[id] = true
	end
	local best: Customer? = nil
	for _, customer in playerState.customers do
		local orderReady = customer.wish == nil or available[customer.wish] == true
		if customer.state == "Waiting" and not customer.waiterAssigned and customer.npc.alive and orderReady then
			local better = false
			if not best then
				better = true
			elseif (customer.special ~= nil) ~= (best.special ~= nil) then
				better = customer.special ~= nil
			else
				better = customer.patienceEnd < best.patienceEnd
			end
			if better then
				best = customer
			end
		end
	end
	if not best then
		return nil, nil, nil
	end
	local counterUid, recipeId = CookingService:ReservePortion(player, best.wish)
	if not counterUid or not recipeId then
		return nil, nil, nil
	end
	best.waiterAssigned = true
	-- Kellner ist unterwegs: etwas mehr Geduld
	best.patienceEnd = math.max(best.patienceEnd, os.time() + 25)
	local recipe = Recipes.List[recipeId]
	best.npc.model:SetAttribute("OrderIcon", if recipe then recipe.icon else "🍽️")
	best.npc.model:SetAttribute("OrderRecipe", recipeId)
	best.npc.model:SetAttribute("PatienceEnd", best.patienceEnd)
	return best, counterUid, recipeId
end

-- Kellner bringt das Essen. waiterSkill = Fähigkeits-Bonus des Kellners (Anteil, z. B. 0.1)
-- waiterPerk = Berufs-Fähigkeit des Kellners (ZombieStats.PerkOf), optional
function CustomerService:Deliver(player: Player, id: string, recipeId: string, waiterTip: number, waiterSkill: number?, waiterPerk: any?)
	local perkKind = if type(waiterPerk) == "table" then waiterPerk.kind else nil
	local perkValue = if type(waiterPerk) == "table" then tonumber(waiterPerk.value) or 0 else 0
	local customer = self:GetCustomer(player, id)
	if not customer or customer.state ~= "Waiting" then
		return
	end
	local recipe = Recipes.List[recipeId]
	if not recipe then
		return
	end
	setState(customer, "Eating")
	NPCService:SetPose(customer.npc, "Eat")
	customer.npc.model:SetAttribute("PatienceEnd", nil)
	customer.npc.model:SetAttribute("WishRecipe", nil)
	customer.npc.model:SetAttribute("OrderIcon", recipe.icon)
	customer.npc.model:SetAttribute("OrderRecipe", recipeId)

	local waited = os.time() - customer.seatedAt
	local tableItem = customer.tableItem
	local eatTime = Customers.EatTime * (if tableItem then tableItem.tableEatSpeed or 1 else 1)
	task.delay(eatTime, function()
		if customer.state ~= "Eating" or not customer.npc.alive then
			return
		end
		local currentData = DataService:GetData(player)
		local upgrades = currentData and currentData.upgrades
		local wished = customer.wish ~= nil and customer.wish == recipeId
		local specialInfo = customer.special and Customers.Special[customer.special]

		-- Preis: Grundpreis * (Verbesserungen + Tisch + Event + Wiedergeburt) * Wunsch * Spezialgast * Gamepass
		local event = Events.GetActive()
		local multiplier = Upgrades.IncomeMultiplier(upgrades)
			+ (if tableItem then (tableItem.tableIncome or 0) / 100 else 0)
			+ (if event then event.incomeBonus else 0)
			+ (if currentData then (currentData.rebirths or 0) * Economy.RebirthIncomeBonus else 0)
		if wished then
			multiplier *= 1 + Customers.WishBonus
		end
		if specialInfo and specialInfo.payMultiplier and (wished or customer.special == "Celebrity" or specialInfo.alwaysPay) then
			multiplier *= specialInfo.payMultiplier
		end
		if MonetizationService:HasPass(player, "doubleCash") then
			multiplier *= 2
		end
		-- Freunde-Bonus und Server-Boost "Doppeltes Cash"
		multiplier *= MultiplayerService:CashMultiplier(player)
		-- Berufs-Fähigkeit: Gast zahlt mehr (Touristin, Pirat)
		if perkKind == "payBonus" then
			multiplier *= 1 + perkValue
		end
		-- Sterne (Einrichtung + Speisekarte): +5 % pro Stern
		multiplier *= 1 + (if currentData then currentData.cafeRating or 0 else 0) * Customers.StarPayBonus
		-- verbesserte Rezepte (Stufe 2–5) bringen mehr pro Portion
		local recipeLevel = if currentData then currentData.recipeLevels[recipe.id] or 1 else 1
		local price = math.floor(Recipes.GetSellPrice(recipe, recipeLevel) * multiplier + 0.5)
		-- Berufs-Fähigkeit: mehr Trinkgeld (Opa, Rockstar)
		local tipPerk = if perkKind == "tipBonus" then 1 + perkValue else 1
		local tip = math.floor(price * (waiterTip / ZombieStats.StatMax) * Customers.TipFactor * (1 + (waiterSkill or 0)) * tipPerk + 0.5)
		CurrencyService:AddCash(player, price + tip, "serve")
		-- Berufs-Fähigkeit: gute Laune hebt die Sterne stärker (Clown)
		CustomerService:HealStarPenalty(player, Customers.ServedHeal * (if perkKind == "starHeal" then 1 + perkValue else 1))
		-- Berufs-Fähigkeit: findet Toxin (Detektiv)
		if perkKind == "toxinChance" and math.random() < perkValue then
			CurrencyService:AddToxin(player, 1, "perk")
		end
		local xpBonus = 1 + (if tableItem then (tableItem.tableXP or 0) / 100 else 0)
		ProgressionService:AddXP(player, math.floor((Customers.XPPerServe + price // 50) * xpBonus + 0.5), "serve")
		DataService:Update(player, "stats", function(stats)
			stats.customersServed += 1
			return stats
		end)
		GameEvents.Fire(player, "serve", 1, { recipeId = recipeId })
		if wished then
			GameEvents.Fire(player, "wish", 1, { recipeId = recipeId })
		end
		if customer.special == "VIP" then
			GameEvents.Fire(player, "vip", 1, nil)
		end
		-- Event-Gäste lassen etwas da, was normale Gäste nicht geben
		if specialInfo and specialInfo.eventGuest and currentData then
			local extras = {}
			if specialInfo.ingredients then
				local SimWorldService = require(script.Parent.SimWorldService) :: any
				local list = SimWorldService:NeededIngredients(currentData)
				local kinds = math.min(3, #list)
				if kinds > 0 then
					local per = math.max(1, math.floor(specialInfo.ingredients / kinds + 0.5))
					local icons = {}
					for index = 1, kinds do
						local ingredientId = list[index]
						currentData.ingredients[ingredientId] = (currentData.ingredients[ingredientId] or 0) + per
						local ingredient = Ingredients.List[ingredientId]
						table.insert(icons, if ingredient then ingredient.icon else "")
					end
					DataService:Replicate(player, "ingredients")
					table.insert(extras, ("%d Zutaten %s"):format(per * kinds, table.concat(icons, "")))
				end
			end
			if specialInfo.toxin then
				CurrencyService:AddToxin(player, specialInfo.toxin, "eventGuest")
				table.insert(extras, ("%d Toxin"):format(specialInfo.toxin))
			end
			if #extras > 0 then
				Net.Notify(player, ("%s %s war zufrieden und lässt %s da!"):format(specialInfo.icon, specialInfo.name, table.concat(extras, " + ")), "success")
			end
		end

		-- Zufriedenheit (Kritiker zählt viel stärker)
		local waitPenalty = math.clamp(waited / (customer.patienceTotal or Customers.Patience), 0, 1) * 2
		local tipBonus = waiterTip / ZombieStats.StatMax * 0.5 + (if wished then 0.5 else 0)
		if customer.special == "Critic" then
			local critic = Customers.Special.Critic
			if waited <= critic.fastTime then
				CustomerService:AddSatisfaction(player, 5, critic.boost)
				Net.Notify(player, "📝 Der Restaurantkritiker ist begeistert! Deine Bewertung steigt.", "success")
			else
				CustomerService:AddSatisfaction(player, 2, critic.boost)
				Net.Notify(player, "📝 Der Kritiker fand den Service zu langsam …", "warning")
			end
		else
			CustomerService:AddSatisfaction(player, math.clamp(5 - waitPenalty + tipBonus, 0, 5))
		end
		Net.Effect(player, "cash", {
			position = customer.npc.root.Position + Vector3.new(0, 4, 0),
			amount = price + tip,
			tip = tip,
			wish = wished,
		})
		leave(customer, "Leaving", nil)
	end)
end

-- Überarbeiteter Zombie greift an: Gast flieht schreiend
function CustomerService:Attack(player: Player, id: string): boolean
	local customer = self:GetCustomer(player, id)
	if not customer or customer.state == "Leaving" or customer.state == "Angry" or customer.state == "Scared" then
		return false
	end
	Net.Effect(player, "hit", { position = customer.npc.root.Position + Vector3.new(0, 3, 0) })
	Net.Effect(player, "sound", { name = "Groan", position = customer.npc.root.Position })
	Net.Notify(player, "Ein erschöpfter Zombie hat einen Gast angefallen! Gönn deinen Zombies Ruhe.", "warning")
	DataService:Update(player, "stats", function(stats)
		stats.customersAngry += 1
		return stats
	end)
	self:AddSatisfaction(player, 0)
	leave(customer, "Scared", 18)
	return true
end

-- Greift irgendeinen sitzenden Gast an (Koch überarbeitet)
function CustomerService:AttackRandom(player: Player): boolean
	local playerState = states[player]
	if not playerState then
		return false
	end
	for id, customer in playerState.customers do
		if customer.state == "Waiting" or customer.state == "Eating" then
			return self:Attack(player, id)
		end
	end
	return false
end

-- Gast wird zum Zombie: entfernt den Gast und gibt seine Daten zurück
function CustomerService:RemoveForInfection(player: Player, id: string): Customer?
	local customer = self:GetCustomer(player, id)
	if not customer or not customer.npc.alive then
		return nil
	end
	if customer.state == "Leaving" or customer.state == "Angry" or customer.state == "Scared" then
		return nil
	end
	customer.state = "Infected"
	local snapshot = customer
	removeCustomer(customer)
	return snapshot
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
local function startPlayer(player: Player)
	if states[player] then
		return
	end
	CustomerService:RecomputeRating(player)
	local playerState: PlayerState = {
		customers = {},
		nextId = 0,
		lastSpawn = os.clock() - Customers.BaseSpawnInterval + 4,
		reservedSeats = {},
		running = true,
	}
	states[player] = playerState
	task.spawn(function()
		while playerState.running and player.Parent == Players do
			local ok, err = pcall(tick, player, playerState)
			if not ok then
				warn("[CustomerService] " .. tostring(err))
			end
			task.wait(1)
		end
	end)
end

local function stopPlayer(player: Player)
	local playerState = states[player]
	if not playerState then
		return
	end
	playerState.running = false
	states[player] = nil
end

-- Besucher hilft im Café eines anderen Spielers: wartender Gast bekommt mehr Geduld,
-- der Helfer ein kleines Trinkgeld (Tageslimit), der Besitzer einen Hinweis.
local lastHelpNotice: { [Player]: number } = {}

local function helpCustomer(helper: Player, ownerUserId: any, customerId: any): (boolean, string?, any)
	local owner = type(ownerUserId) == "number" and Players:GetPlayerByUserId(ownerUserId)
	if not owner or owner == helper or type(customerId) ~= "string" then
		return false, nil, nil
	end
	local playerState = states[owner]
	local customer = playerState and playerState.customers[customerId]
	if not customer or customer.state ~= "Waiting" then
		return false, "Dieser Gast wartet gerade nicht", nil
	end
	if customer.helped then
		return false, "Diesem Gast wurde schon geholfen", nil
	end
	local data = DataService:GetData(helper)
	if not data then
		return false, nil, nil
	end
	customer.helped = true
	customer.patienceEnd += Social.HelpPatience
	customer.npc.model:SetAttribute("PatienceEnd", customer.patienceEnd)
	customer.npc.model:SetAttribute("Helped", true)
	data.stats.helped = (data.stats.helped or 0) + 1
	GameEvents.Fire(helper, "help", 1, { owner = owner.UserId })

	-- Hinweis an den Besitzer höchstens einmal pro Minute
	if os.clock() - (lastHelpNotice[helper] or -math.huge) > 60 then
		lastHelpNotice[helper] = os.clock()
		Net.Notify(owner, ("🤝 %s hilft in deinem Café und beruhigt deine Gäste!"):format(helper.DisplayName), "success")
	end

	local today = Quests.DayNumber(os.time())
	if data.social.helpDay ~= today then
		data.social.helpDay = today
		data.social.helpsToday = 0
	end
	if data.social.helpsToday >= Social.HelpRewardsPerDay then
		return true, ("🤝 Gast beruhigt! (Trinkgeld-Limit für heute erreicht)"), { position = customer.npc.model:GetPivot().Position }
	end
	data.social.helpsToday += 1
	DataService:Replicate(helper, "social")
	local tip = math.max(5, math.floor(Quests.LevelCash(data.level) * Social.HelpCashFactor + 0.5))
	CurrencyService:AddCash(helper, tip, "help")
	return true, ("🤝 Gast beruhigt! +%d Cash Trinkgeld (%d/%d heute)"):format(tip, data.social.helpsToday, Social.HelpRewardsPerDay), {
		position = customer.npc.model:GetPivot().Position,
	}
end

function CustomerService:Init()
	Net.OnServerInvoke("HelpCustomer", helpCustomer, { rate = 3, burst = 5 })
	Players.PlayerRemoving:Connect(function(player)
		lastHelpNotice[player] = nil
	end)
	PlotService.PlotAssigned:Connect(startPlayer)
	PlotService.PlotReleased:Connect(stopPlayer)
	Players.PlayerRemoving:Connect(stopPlayer)

	-- Stuhl verkauft/verschoben: sitzende Gäste stehen auf und gehen
	DataService.Changed:Connect(function(player: Player, key: string)
		-- neues Rezept / neues Level: Speisekarte kann größer geworden sein
		if key == "unlockedRecipes" or key == "level" then
			CustomerService:RecomputeRating(player)
			return
		end
		if key ~= "plot" then
			return
		end
		-- Deko gekauft/verkauft: Sterne sofort neu berechnen
		CustomerService:RecomputeRating(player)
		local playerState = states[player]
		local data = DataService:GetData(player)
		if not playerState or not data then
			return
		end
		for _, customer in playerState.customers do
			local seat = customer.seatUid and data.plot.objects[customer.seatUid]
			if customer.seatUid and (customer.state == "Waiting" or customer.state == "Entering") then
				if not seat or seat.x ~= customer.seatX or seat.z ~= customer.seatZ then
					leave(customer, "Leaving", nil)
				end
			end
		end
	end)
end

function CustomerService:Start() end

return CustomerService
]=])

if type(recording) == "string" then
	pcall(function()
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end)
end
print(("[Installer] Teil 5/17 fertig: %d Skripte installiert, %d Fehler"):format(installed, failed))
