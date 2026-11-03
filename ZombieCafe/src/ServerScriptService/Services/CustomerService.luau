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
