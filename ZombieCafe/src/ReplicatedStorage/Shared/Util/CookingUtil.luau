--!strict
--[[
	CookingUtil  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Util/CookingUtil

	Berechnet den Zustand eines Herds aus Zeitstempeln (gleich auf Server und Client).
	Herd-Daten (data.stoves[uid]):
	  { recipeId?, recipeLevel?, startedAt?, pausedAt?, pausedTotal, upgrade }
	  recipeLevel = Rezept-Stufe beim Kochstart (spätere Upgrades ändern laufende Gerichte nicht)
	  speedMul/freshMul = Café-Verbesserungen beim Kochstart
	Zeiten in Sekunden (os.time() auf dem Server, workspace:GetServerTimeNow() auf dem Client).

	Zustände: "Idle" | "Cooking" | "Paused" | "Ready" | "Burnt"
]]

local Recipes = require(script.Parent.Parent.Configs.Recipes)
local Stoves = require(script.Parent.Parent.Configs.Stoves)
local Furniture = require(script.Parent.Parent.Configs.Furniture)

export type Params = { cookTime: number, portions: number, freshTime: number }

export type Status = {
	state: string,
	recipe: any,
	params: Params?,
	progress: number, -- 0..1 Kochfortschritt
	remaining: number, -- Sekunden bis fertig
	freshRemaining: number, -- Sekunden bis verbrannt (nur Ready)
}

local CookingUtil = {}

-- Kochzeit, Portionen und Frische-Dauer für Herd + Rezept + Herd-Upgrade + Rezept-Stufe
-- speedMul/freshMul = Café-Verbesserungen (Upgrades), beim Kochstart am Herd gespeichert
-- portionMul = Koch-Fähigkeit des Zombies (Lv 5/10), beim Kochstart am Herd gespeichert
function CookingUtil.GetParams(
	stoveItemId: string,
	recipeId: string,
	upgrade: number?,
	recipeLevel: number?,
	speedMul: number?,
	freshMul: number?,
	portionMul: number?
): Params?
	local item = Furniture.Items[stoveItemId]
	local recipe = Recipes.List[recipeId]
	if not item or not recipe then
		return nil
	end
	local stoveType = Stoves.Types[item.stoveType or "Basic"] or Stoves.Types.Basic
	local upgradeData = Stoves.Upgrades[upgrade or 0]
	local speed = stoveType.speedMultiplier * (if upgradeData then upgradeData.speedMultiplier else 1) * (speedMul or 1)
	local bonus = if upgradeData then upgradeData.bonusPortions else 0
	local freshUpgrade = if upgradeData then upgradeData.freshMultiplier else 1

	-- Bessere (höherstufige) Herde kochen schneller, mehr und halten länger frisch
	local levelSpeed, levelPortions, levelFresh = Furniture.StoveStats(item.statLevel or item.level)
	speed *= levelSpeed
	-- verbesserte Rezepte (Stufe 2–5) kochen schneller
	speed *= Recipes.GetTimeMultiplier(recipeLevel)
	local cookTime = math.max(1, math.floor(recipe.cookTime * speed + 0.5))
	local baseFresh = math.clamp(recipe.cookTime * Recipes.FreshRatio, Recipes.MinFreshTime, Recipes.MaxFreshTime)
	return {
		cookTime = cookTime,
		portions = math.floor(Recipes.GetPortions(recipe, recipeLevel) * levelPortions * (portionMul or 1) + 0.5) + bonus,
		freshTime = math.floor(baseFresh * stoveType.freshMultiplier * freshUpgrade * levelFresh * (freshMul or 1)),
	}
end

-- Darf dieser Herd das Rezept kochen?
function CookingUtil.CanCook(stoveItemId: string, recipe: any): boolean
	local item = Furniture.Items[stoveItemId]
	return item ~= nil and (item.anyRecipe == true or item.stoveType == recipe.stoveType)
end

function CookingUtil.GetStatus(stove: any, stoveItemId: string, now: number): Status
	local idle: Status = { state = "Idle", recipe = nil, params = nil, progress = 0, remaining = 0, freshRemaining = 0 }
	if type(stove) ~= "table" or not stove.recipeId or not stove.startedAt then
		return idle
	end
	local recipe = Recipes.List[stove.recipeId]
	local params = CookingUtil.GetParams(stoveItemId, stove.recipeId, stove.upgrade, stove.recipeLevel, stove.speedMul, stove.freshMul, stove.portionMul)
	if not recipe or not params then
		return idle
	end

	local reference = stove.pausedAt or now
	local elapsed = reference - stove.startedAt - (stove.pausedTotal or 0)
	if elapsed < params.cookTime then
		return {
			state = if stove.pausedAt then "Paused" else "Cooking",
			recipe = recipe,
			params = params,
			progress = math.clamp(elapsed / params.cookTime, 0, 1),
			remaining = params.cookTime - elapsed,
			freshRemaining = params.freshTime,
		}
	end

	local readyAt = stove.startedAt + (stove.pausedTotal or 0) + params.cookTime
	local freshRemaining = readyAt + params.freshTime - now
	return {
		state = if freshRemaining > 0 then "Ready" else "Burnt",
		recipe = recipe,
		params = params,
		progress = 1,
		remaining = 0,
		freshRemaining = math.max(0, freshRemaining),
	}
end

return CookingUtil
