--!strict
--[[
	CounterUtil  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Util/CounterUtil

	Theken haben mehrere Plätze (eine 2 Felder breite Theke = 2 Plätze, links und rechts).
	Auf jedem Platz liegt höchstens EIN Gericht, gleiche Gerichte werden bis zur Kapazität gestapelt.

	data.counters[uid] = { slots = { ["1"] = { recipeId, portions }, ["2"] = ... } }
	Leere Plätze fehlen; eine Theke ohne Gerichte hat keinen Eintrag.
	Kapazität pro Platz = Upgrades.CounterCapacity + counterBonus der Theke.
]]

local Furniture = require(script.Parent.Parent.Configs.Furniture)
local Upgrades = require(script.Parent.Parent.Configs.Upgrades)

export type Slot = { recipeId: string, portions: number }
export type Placement = { uid: string, slot: string, add: number }

local CounterUtil = {}

function CounterUtil.SlotCount(itemId: string): number
	local item = Furniture.Items[itemId]
	if not item then
		return 0
	end
	return item.counterSlots or math.max(item.sizeX, item.sizeZ)
end

function CounterUtil.Capacity(itemId: string, upgrades: { [string]: number }?): number
	local item = Furniture.Items[itemId]
	return Upgrades.CounterCapacity(upgrades) + (if item and item.counterBonus then item.counterBonus else 0)
end

function CounterUtil.GetSlot(counter: any, slot: string): Slot?
	if type(counter) ~= "table" or type(counter.slots) ~= "table" then
		return nil
	end
	local entry = counter.slots[slot]
	if type(entry) == "table" and (entry.portions or 0) > 0 then
		return entry
	end
	return nil
end

-- Alle Theken-Uids, sortiert (gleiche Reihenfolge auf Server und Client)
function CounterUtil.CounterUids(data: any): { string }
	local list = {}
	for uid, object in data.plot.objects do
		local item = Furniture.Items[object.id]
		if item and item.objectType == "Counter" then
			table.insert(list, uid)
		end
	end
	table.sort(list)
	return list
end

-- Wohin passen `portions` Portionen eines Rezepts? Erst auf gleiche Gerichte stapeln,
-- dann leere Plätze. Rückgabe nil, wenn nicht alles Platz hat.
function CounterUtil.PlanPlacement(data: any, recipeId: string, portions: number): { Placement }?
	local remaining = portions
	local plan: { Placement } = {}
	local uids = CounterUtil.CounterUids(data)
	for pass = 1, 2 do
		for _, uid in uids do
			local object = data.plot.objects[uid]
			local capacity = CounterUtil.Capacity(object.id, data.upgrades)
			for index = 1, CounterUtil.SlotCount(object.id) do
				if remaining <= 0 then
					break
				end
				local slot = tostring(index)
				local entry = CounterUtil.GetSlot(data.counters[uid], slot)
				local fits = 0
				if pass == 1 and entry and entry.recipeId == recipeId then
					fits = capacity - entry.portions
				elseif pass == 2 and not entry then
					fits = capacity
				end
				if fits > 0 then
					local add = math.min(fits, remaining)
					table.insert(plan, { uid = uid, slot = slot, add = add })
					remaining -= add
				end
			end
		end
	end
	if remaining > 0 then
		return nil
	end
	return plan
end

function CounterUtil.ApplyPlacement(data: any, recipeId: string, plan: { Placement })
	for _, placement in plan do
		local counter = data.counters[placement.uid]
		if not counter then
			counter = { slots = {} }
			data.counters[placement.uid] = counter
		end
		local entry = counter.slots[placement.slot]
		if entry and entry.portions > 0 then
			entry.portions += placement.add
		else
			counter.slots[placement.slot] = { recipeId = recipeId, portions = placement.add }
		end
	end
end

-- Entfernt leere Plätze und leere Theken-Einträge
function CounterUtil.Cleanup(data: any, uid: string)
	local counter = data.counters[uid]
	if not counter then
		return
	end
	for slot, entry in counter.slots do
		if type(entry) ~= "table" or (entry.portions or 0) <= 0 then
			counter.slots[slot] = nil
		end
	end
	if next(counter.slots) == nil then
		data.counters[uid] = nil
	end
end

-- Portionen eines Gerichts auf allen Theken
function CounterUtil.PortionsOf(counters: any, recipeId: string): number
	local total = 0
	for _, counter in counters or {} do
		if type(counter) == "table" and type(counter.slots) == "table" then
			for _, entry in counter.slots do
				if type(entry) == "table" and entry.recipeId == recipeId then
					total += entry.portions or 0
				end
			end
		end
	end
	return total
end

function CounterUtil.TotalPortions(counters: any): number
	local total = 0
	for _, counter in counters or {} do
		if type(counter) == "table" and type(counter.slots) == "table" then
			for _, entry in counter.slots do
				total += entry.portions or 0
			end
		end
	end
	return total
end

return CounterUtil
