--!strict
--[[
	EventController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/EventController

	Client-Seite des Event-Raums (Configs/EventPass, Server: EventService):
	  - 🎃-Knopf an der Seite: öffnet den Kürbis-Pass (Stufen, Belohnungen, Premium)
	  - Wechsel in den Event-Raum: Kamera auf den Raum, eigene Leiste oben (Stufe, Kerne, Zurück)
	  - Antippen im Raum: Herd -> Kochmenü, gesperrter Platz -> mit Kernen freischalten
	  - Anzeigen über Herden (Gericht + Restzeit) und Theken (Gericht + Anzahl)
	  - Herd-Animationen kommen vom CookingController (gleiche Teil-Namen wie im Café)
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local EventPass = require(Configs:WaitForChild("EventPass") :: ModuleScript)
local Recipes = require(Configs:WaitForChild("Recipes") :: ModuleScript)
local Ingredients = require(Configs:WaitForChild("Ingredients") :: ModuleScript)
local Furniture = require(Configs:WaitForChild("Furniture") :: ModuleScript)
local Monetization = require(Configs:WaitForChild("Monetization") :: ModuleScript)
local NumberFormat = require(Shared:WaitForChild("Util"):WaitForChild("NumberFormat") :: ModuleScript)
local Net = require(Shared:WaitForChild("Net") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local Window = require(UIFolder:WaitForChild("Window") :: ModuleScript)
local Request = require(UIFolder:WaitForChild("Request") :: ModuleScript)
local DataController = require(script.Parent:WaitForChild("DataController") :: ModuleScript)
local UIController = require(script.Parent:WaitForChild("UIController") :: ModuleScript)
local CameraController = require(script.Parent:WaitForChild("CameraController") :: ModuleScript)
local SelectionController = require(script.Parent:WaitForChild("SelectionController") :: ModuleScript)
local CookingController = require(script.Parent:WaitForChild("CookingController") :: ModuleScript)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

local EventController = {}

local EVENT = EventPass.Current
local COLOR = EVENT.color
local PURPLE = EVENT.accent
local PLUS = EVENT.plusColor
local SEED = EVENT.seedIcon
local COIN = EVENT.coinIcon
local ROOM_HALF = Vector3.new(EventPass.Room.SizeX * 2 + 6, 0, EventPass.Room.SizeZ * 2 + 6)
local TIER_WIDTH = 132

local passWindow: any
local cookWindow: any
local cookList: ScrollingFrame
local cookSlot: string? = nil
local cookItem: string? = nil
local hud: ScreenGui
local hudTier: TextLabel
local hudSeeds: TextLabel
local hudSetBar: (number) -> ()
local passHeader: { [string]: any } = {}
local tierStrip: ScrollingFrame

type Overlay = {
	model: Model,
	gui: BillboardGui,
	panel: Frame,
	icon: Frame,
	text: TextLabel,
	bar: Frame,
	setBar: (number) -> (),
	recipeId: string?,
	animState: string?,
	warned: boolean?,
}
local overlays: { [Model]: Overlay } = {}

---------------------------------------------------------------------
-- Daten
---------------------------------------------------------------------
local function eventData(): any
	local ev = DataController:Get("event")
	if type(ev) ~= "table" or ev.id ~= EVENT.id then
		return { earned = 0, coins = 0, premium = false, plus = false, claimed = {}, slots = {}, stoves = {}, counters = {}, dishes = {}, levels = {} }
	end
	return ev
end

local function inEvent(): boolean
	return player:GetAttribute("InEvent") == true
end

local function tierInfo(ev: any): (number, number, number)
	local tier = EventPass.TierFor(ev.earned or 0)
	local from = EventPass.TierThreshold(tier)
	local to = EventPass.TierThreshold(math.min(tier + 1, #EventPass.Tiers))
	return tier, from, to
end

local function claimableCount(ev: any): number
	local tier = EventPass.TierFor(ev.earned or 0)
	local count = 0
	for index = 1, tier do
		for _, track in EventPass.Tracks do
			if EventPass.HasTrack(ev, track) and not ev.claimed[(EventPass.TrackKeys :: any)[track] .. index] then
				count += 1
			end
		end
	end
	return count
end

local function timeLeftText(): string
	local seconds = EventPass.SecondsLeft()
	local days = seconds // 86400
	local hours = (seconds % 86400) // 3600
	if days > 0 then
		return ("Noch %d T %d Std"):format(days, hours)
	end
	return ("Noch %d Std %d Min"):format(hours, (seconds % 3600) // 60)
end

local function now(): number
	return Workspace:GetServerTimeNow()
end

---------------------------------------------------------------------
-- Pass-Fenster
---------------------------------------------------------------------
local TRACK_COLORS = { free = COLOR, premium = PURPLE, plus = PLUS }
local TRACK_BADGES = { free = "", premium = "👑", plus = "💎" }

local function rewardBox(parent: Instance, reward: any, track: string, tier: number, ev: any, reached: number, order: number)
	local key = (EventPass.TrackKeys :: any)[track] .. tier
	local claimed = ev.claimed[key] == true
	local owned = EventPass.HasTrack(ev, track)
	local available = tier <= reached and not claimed and owned
	local emoji, text = EventPass.RewardText(reward, Recipes, Furniture)
	if reward.kind == "cash" then
		text = ("%s Cash\n(≈ %d Std. Café)"):format(NumberFormat.Compact(EventPass.CashReward(reward.amount, DataController:Get("level") or 1)), reward.amount)
	end
	local special = reward.kind == "guest" or (reward.kind == "item" and Furniture.Items[reward.id] and Furniture.Items[reward.id].objectType == "Stove")
	local base = (TRACK_COLORS :: any)[track]
	local box = C.panel({
		Name = key,
		LayoutOrder = order,
		BackgroundColor3 = if claimed then Theme.Colors.Positive:Lerp(Color3.new(1, 1, 1), 0.35)
			elseif available then base:Lerp(Color3.new(1, 1, 1), 0.15)
			elseif tier <= reached then base:Lerp(Theme.Colors.Neutral, 0.6)
			else base:Lerp(Color3.fromRGB(60, 50, 60), 0.6),
		Size = UDim2.fromScale(1, 0.28),
		Parent = parent,
	}, 0.14)
	if available then
		C.stroke(Color3.fromRGB(255, 240, 120), 3).Parent = box
	elseif special then
		C.stroke(Color3.fromRGB(255, 210, 80), 2).Parent = box
	end
	C.icon(emoji, { Size = UDim2.fromScale(0.9, 0.42), Position = UDim2.fromScale(0.05, 0.03), Parent = box }, { maxTextSize = 40 })
	C.bold({ Text = text, TextWrapped = true, Size = UDim2.fromScale(0.94, 0.34), Position = UDim2.fromScale(0.03, 0.45), Parent = box }, 14, 1.6)
	local status = if claimed then "✔"
		elseif available then "Abholen!"
		elseif not owned then (TRACK_BADGES :: any)[track]
		else "🔒"
	C.bold({ Text = status, Size = UDim2.fromScale(0.94, 0.18), Position = UDim2.fromScale(0.03, 0.8), Parent = box }, 14, 1.6)
	local badge = (TRACK_BADGES :: any)[track]
	if badge ~= "" then
		C.label({ Text = badge, Size = UDim2.fromScale(0.26, 0.22), Position = UDim2.fromScale(0.74, -0.04), Parent = box }, { maxTextSize = 20 })
	end
	local button = C.new("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = box })
	button.Activated:Connect(function()
		if available then
			Request.Toast("EventClaim", track, tier)
		elseif claimed then
			UIController:ShowToast("Schon abgeholt", "info")
		elseif tier > reached then
			UIController:ShowToast(("Ab Stufe %d – sammle %s Kürbiskerne im Event-Raum"):format(tier, SEED), "info")
		else
			UIController:ShowToast(("Nur mit dem Kürbis-Pass %s"):format((EventPass.TrackNames :: any)[track]), "info")
		end
	end)
end

local function refreshPass()
	if not passWindow or not passWindow:IsOpen() then
		return
	end
	local ev = eventData()
	local tier, from, to = tierInfo(ev)
	local maxed = tier >= #EventPass.Tiers
	passHeader.tier.Text = ("Stufe %d / %d"):format(tier, #EventPass.Tiers)
	passHeader.progress.Text = if maxed then "Alle Stufen geschafft! 🎉" else ("%d / %d %s bis Stufe %d"):format(ev.earned - from, to - from, SEED, tier + 1)
	passHeader.setBar(if maxed then 1 else (ev.earned - from) / math.max(1, to - from))
	passHeader.seeds.Text = ("%s %d Taler  ·  %s %d Kerne"):format(COIN, ev.coins or 0, SEED, ev.earned or 0)
	passHeader.time.Text = "⏳ " .. timeLeftText()
	local travelLabel = passHeader.travel:FindFirstChildWhichIsA("TextLabel", true)
	if travelLabel then
		travelLabel.Text = if inEvent() then "🏠 Zurück ins Café" else "🚪 Zum Kürbis-Fest"
	end
	local premiumLabel = passHeader.premium:FindFirstChildWhichIsA("TextLabel", true)
	if premiumLabel then
		local product = Monetization.Products.eventPremium
		premiumLabel.Text = if EventPass.HasTrack(ev, "premium") then "👑 Premium ✔" else ("👑 Premium R$ %d"):format(product and product.robux or 0)
	end
	local plusLabel = passHeader.plus:FindFirstChildWhichIsA("TextLabel", true)
	if plusLabel then
		local product = Monetization.Products.eventPremiumPlus
		plusLabel.Text = if ev.plus then "💎 Premium+ ✔" else ("💎 Premium+ R$ %d"):format(product and product.robux or 0)
	end

	C.clear(tierStrip)
	for index, entry in EventPass.Tiers do
		local column = C.new("Frame", {
			Name = "Tier" .. index,
			BackgroundTransparency = 1,
			LayoutOrder = index,
			Size = UDim2.new(0, TIER_WIDTH, 1, -14),
			Parent = tierStrip,
		})
		C.new("UIListLayout", { Padding = UDim.new(0.02, 0), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center, Parent = column })
		local reachedTier = index <= tier
		local head = C.panel({
			LayoutOrder = 0,
			BackgroundColor3 = if reachedTier then COLOR else Theme.Colors.Neutral,
			Size = UDim2.fromScale(0.7, 0.1),
			Parent = column,
		}, 0.4)
		C.bold({ Text = (if reachedTier then "✔ " else "") .. tostring(index), Size = UDim2.fromScale(0.9, 0.86), Position = UDim2.fromScale(0.05, 0.07), Parent = head }, 22)
		for order, track in EventPass.Tracks do
			rewardBox(column, (entry :: any)[track], track, index, ev, tier, order)
		end
	end
	tierStrip.CanvasSize = UDim2.fromOffset(#EventPass.Tiers * (TIER_WIDTH + 8) + 20, 0)
	-- zur ersten offenen Stufe scrollen
	local target = math.max(0, tier - 1)
	tierStrip.CanvasPosition = Vector2.new(target * (TIER_WIDTH + 8), 0)
end

local function buildPassWindow()
	passWindow = Window.new("EventPass", ("%s %s-Pass"):format(EVENT.icon, "Kürbis"), { color = COLOR, size = Vector2.new(0.92, 0.88) })
	local content = passWindow.content
	local top = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0.27), Parent = content })
	passHeader.tier = C.bold({ Text = "Stufe 0", TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.fromScale(0.3, 0.3), Parent = top }, 32)
	passHeader.time = C.label({ Text = "", TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Theme.Colors.TextMuted, Size = UDim2.fromScale(0.34, 0.24), Position = UDim2.fromScale(0.66, 0.02), Parent = top }, { maxTextSize = 20 })
	passHeader.seeds = C.label({ Text = "", Size = UDim2.fromScale(0.34, 0.24), Position = UDim2.fromScale(0.32, 0.02), Parent = top }, { maxTextSize = 22 })
	local bar, setBar = C.bar({ Size = UDim2.fromScale(1, 0.2), Position = UDim2.fromScale(0, 0.33), Parent = top }, COLOR)
	passHeader.setBar = setBar
	passHeader.progress = C.bold({ Text = "", Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = bar }, 18, 1.6)
	passHeader.travel = C.button({
		Text = "🚪 Zum Kürbis-Fest",
		Color = COLOR,
		Size = UDim2.fromScale(0.235, 0.36),
		Position = UDim2.fromScale(0, 0.6),
		Parent = top,
		OnClick = function()
			passWindow:Close()
			EventController:Travel(not inEvent())
		end,
	})
	C.button({
		Text = "🎁 Alle abholen",
		Color = Theme.Colors.Positive,
		Size = UDim2.fromScale(0.235, 0.36),
		Position = UDim2.fromScale(0.255, 0.6),
		Parent = top,
		OnClick = function()
			Request.Toast("EventClaimAll")
		end,
	})
	local function buy(productKey: string, owned: boolean)
		if owned then
			UIController:ShowToast("Hast du schon – danke! 💚", "info")
			return
		end
		local product = Monetization.Products[productKey]
		if not product or product.id == 0 then
			UIController:ShowToast("Noch nicht eingerichtet (Entwicklerprodukt-ID in Configs/Monetization eintragen). Test in Studio: /eventpremium bzw. /eventplus", "info")
			return
		end
		local ok = pcall(function()
			MarketplaceService:PromptProductPurchase(player, product.id)
		end)
		if not ok then
			UIController:ShowToast("Kauf gerade nicht möglich", "error")
		end
	end
	passHeader.premium = C.button({
		Text = "👑 Premium",
		Color = PURPLE,
		Size = UDim2.fromScale(0.235, 0.36),
		Position = UDim2.fromScale(0.51, 0.6),
		Parent = top,
		OnClick = function()
			buy("eventPremium", EventPass.HasTrack(eventData(), "premium"))
		end,
	})
	passHeader.plus = C.button({
		Text = "💎 Premium+",
		Color = PLUS,
		Size = UDim2.fromScale(0.235, 0.36),
		Position = UDim2.fromScale(0.765, 0.6),
		Parent = top,
		OnClick = function()
			buy("eventPremiumPlus", eventData().plus == true)
		end,
	})
	local labels = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0.05), Position = UDim2.fromScale(0, 0.28), Parent = content })
	C.label({ Text = "Oben: kostenlos  ·  Mitte: 👑 Premium (+25 % Extra-Kerne)  ·  Unten: 💎 Premium+ (enthält Premium, +50 % Extra-Kerne)", TextColor3 = Theme.Colors.TextMuted, Parent = labels }, { maxTextSize = 16 })
	tierStrip = C.new("ScrollingFrame", {
		Name = "Tiers",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0, 0.34),
		Size = UDim2.fromScale(1, 0.66),
		ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Colors.Outline,
		CanvasSize = UDim2.new(),
		Parent = content,
	})
	C.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = tierStrip,
	})
	C.new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 10), Parent = tierStrip })
end

function EventController:OpenPass()
	if not EventPass.IsActive() then
		UIController:ShowToast("Gerade läuft kein Event", "info")
		return
	end
	passWindow:Open()
	refreshPass()
end

---------------------------------------------------------------------
-- Kochmenü
---------------------------------------------------------------------
local cookUpgrade: TextButton
local function refreshCook()
	if not cookWindow or not cookWindow:IsOpen() or not cookItem or not cookSlot then
		return
	end
	C.clear(cookList)
	local ev = eventData()
	local slot = cookSlot :: string
	local level = ev.levels[slot] or 1
	local upgradeCost = EventPass.StoveUpgradeCost(slot, level)
	local upgradeLabel = cookUpgrade:FindFirstChildWhichIsA("TextLabel", true)
	if upgradeLabel then
		upgradeLabel.Text = if upgradeCost
			then ("⬆️ Herd Stufe %d → %d  ·  %d %s"):format(level, level + 1, upgradeCost, COIN)
			else ("⭐ Herd Stufe %d (maximal)"):format(level)
	end
	for order, dish in EventPass.DishesForStove(cookItem) do
		local recipe = Recipes.List[dish.id]
		if recipe then
			local locked = not ev.dishes[dish.id]
			local cookTime, portions = EventPass.CookParams(dish, recipe.cookTime, level)
			local card = C.panel({ Name = dish.id, LayoutOrder = order, Parent = cookList }, 0.1)
			C.styleTile(card, if locked then Theme.Colors.Neutral else COLOR, false)
			C.dish(recipe, { Size = UDim2.fromScale(0.5, 0.36), Position = UDim2.fromScale(0.25, 0.03), ZIndex = 2, Parent = card })
			C.bold({ Text = recipe.name, Size = UDim2.fromScale(0.94, 0.12), Position = UDim2.fromScale(0.03, 0.41), ZIndex = 2, Parent = card }, 20)
			local needs = (EventPass.DishIngredients :: any)[dish.id] or {}
			local enough = Ingredients.HasEnough(DataController:Get("ingredients") or {}, needs)
			C.label({
				ZIndex = 2,
				Text = ("%s · %d Portionen\nPro Portion: %d Taler + %d %s"):format(NumberFormat.Duration(cookTime), portions, dish.coins, dish.seeds, if dish.seeds == 1 then "Kern" else "Kerne"),
				Font = Theme.BodyFont,
				TextColor3 = C.NAVY,
				TextWrapped = true,
				Size = UDim2.fromScale(0.94, 0.14),
				Position = UDim2.fromScale(0.03, 0.53),
				Parent = card,
			}, { maxTextSize = 15 })
			C.label({
				ZIndex = 2,
				Text = Ingredients.FormatNames(needs, DataController:Get("ingredients") or {}),
				RichText = true,
				TextColor3 = if enough then Theme.Colors.Positive else C.NAVY,
				Size = UDim2.fromScale(0.94, 0.1),
				Position = UDim2.fromScale(0.03, 0.68),
				Parent = card,
			}, { maxTextSize = 16 })
			C.button({
				Text = if locked then ("🔓 %d %s"):format(dish.cost, COIN) else "🍳 Kochen",
				Color = if locked then PURPLE else Theme.Colors.Positive,
				Size = UDim2.fromScale(0.86, 0.16),
				Position = UDim2.fromScale(0.07, 0.8),
				Parent = card,
				OnClick = function()
					if locked then
						if (ev.coins or 0) < dish.cost then
							UIController:ShowToast(("Du brauchst %d %s (du hast %d)"):format(dish.cost, COIN, ev.coins or 0), "warning")
							return
						end
						UIController:Confirm(("%s für %d %s freischalten?"):format(recipe.name, dish.cost, COIN), function()
							Request.Toast("EventUnlockDish", dish.id)
						end, "Freischalten")
						return
					end
					local ok = Request.Toast("EventCook", slot, dish.id)
					if ok then
						cookWindow:Close()
					end
				end,
			})
		end
	end
end

local function buildCookWindow()
	cookWindow = Window.new("EventCook", "🎃 Was soll gekocht werden?", { color = COLOR })
	C.label({
		Text = "Event-Zutaten 🟠🍎🍁 sammelst du im 🎃 Kürbis-Hof der Zutaten-Welt. Fertiges kommt von selbst auf eine Theke.",
		Font = Theme.BodyFont,
		TextColor3 = Theme.Colors.TextMuted,
		TextWrapped = true,
		Size = UDim2.fromScale(0.6, 0.12),
		Parent = cookWindow.content,
	}, { maxTextSize = 17 })
	cookUpgrade = C.button({
		Text = "⬆️ Herd verbessern",
		Color = PURPLE,
		Size = UDim2.fromScale(0.38, 0.11),
		Position = UDim2.fromScale(0.62, 0),
		Parent = cookWindow.content,
		OnClick = function()
			local slot = cookSlot
			if not slot then
				return
			end
			local ev = eventData()
			local level = ev.levels[slot] or 1
			local cost = EventPass.StoveUpgradeCost(slot, level)
			if not cost then
				UIController:ShowToast("Dieser Herd ist schon voll verbessert", "info")
			elseif (ev.coins or 0) < cost then
				UIController:ShowToast(("Du brauchst %d %s (du hast %d)"):format(cost, COIN, ev.coins or 0), "warning")
			else
				UIController:Confirm(("Herd auf Stufe %d verbessern (-10 %% Kochzeit, +25 %% Portionen) für %d %s?"):format(level + 1, cost, COIN), function()
					Request.Toast("EventUpgradeStove", slot)
				end, "Verbessern")
			end
		end,
	})
	local holder = C.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromScale(0, 0.13), Size = UDim2.fromScale(1, 0.87), Parent = cookWindow.content })
	cookList = C.autoGrid(holder, 180, 0.78)
end

---------------------------------------------------------------------
-- Antippen im Raum
---------------------------------------------------------------------
local function onTap(model: Model): boolean
	if model:GetAttribute("EventOwner") == nil then
		return false
	end
	if model:GetAttribute("EventOwner") ~= player.UserId then
		return true -- fremder Raum: nichts tun
	end
	if model:GetAttribute("EventPortal") == true then
		EventController:Travel(true)
		return true
	end
	local slot = model:GetAttribute("EventSlot")
	if type(slot) ~= "string" then
		return true
	end
	local entry, kind = EventPass.SlotInfo(slot)
	if not entry then
		return true
	end
	if model:GetAttribute("Locked") == true then
		local item = Furniture.Items[entry.item]
		local name = if kind == "table" then "Tisch mit 2 Stühlen" elseif item then item.name else "Platz"
		local ev = eventData()
		if (ev.coins or 0) < entry.cost then
			UIController:ShowToast(("🔒 %s: %d %s nötig (du hast %d)"):format(name, entry.cost, COIN, ev.coins or 0), "warning")
			return true
		end
		UIController:Confirm(("%s für %d %s freischalten?"):format(name, entry.cost, COIN), function()
			Request.Toast("EventBuySlot", slot)
		end, "Freischalten")
		return true
	end
	if kind == "stove" then
		local recipeId = model:GetAttribute("Recipe")
		if type(recipeId) == "string" then
			local recipe = Recipes.List[recipeId]
			local endsAt = model:GetAttribute("EndsAt")
			local remaining = if type(endsAt) == "number" then math.max(0, endsAt - now()) else 0
			if remaining > 0 then
				UIController:ShowToast(("%s %s – fertig in %s"):format(recipe and recipe.icon or "🍳", recipe and recipe.name or "", NumberFormat.Duration(math.ceil(remaining))), "info")
			else
				UIController:ShowToast("✔ Fertig – wartet auf einen freien Platz an einer Theke", "warning")
			end
			return true
		end
		cookSlot = slot
		cookItem = entry.item
		cookWindow:Open()
		refreshCook()
	elseif kind == "counter" then
		local recipeId = model:GetAttribute("Recipe")
		local recipe = type(recipeId) == "string" and Recipes.List[recipeId]
		if recipe then
			UIController:ShowToast(("%s %s × %d auf der Theke"):format(recipe.icon, recipe.name, model:GetAttribute("Count") or 0), "info")
		else
			UIController:ShowToast(("Leere Theke (bis %d Portionen)"):format(EventPass.Room.CounterCapacity), "info")
		end
	else
		UIController:ShowToast("Tisch für 2 Kürbis-Gäste", "info")
	end
	return true
end

---------------------------------------------------------------------
-- Anzeigen über Herden und Theken
---------------------------------------------------------------------
local function createOverlay(model: Model): Overlay?
	local base = model.PrimaryPart
	if not base then
		return nil
	end
	local gui: BillboardGui = C.new("BillboardGui", {
		Name = "EventOverlay",
		ResetOnSpawn = false, -- sonst nach einem Ausflug in die Zutaten-Welt gelöscht
		Size = UDim2.new(4.5, 0, 1.4, 0),
		StudsOffsetWorldSpace = Vector3.new(0, 6, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		MaxDistance = 400,
		Adornee = base,
		Parent = playerGui,
	})
	local panel = C.panel({ Size = UDim2.fromScale(1, 1), Parent = gui }, 0.45)
	local icon = C.new("Frame", { Name = "Icon", BackgroundTransparency = 1, Size = UDim2.fromScale(0.28, 0.9), Position = UDim2.fromScale(0.02, 0.05), Parent = panel })
	local text = C.label({ Name = "Text", Text = "", Size = UDim2.fromScale(0.66, 0.45), Position = UDim2.fromScale(0.31, 0.06), Parent = panel }, { maxTextSize = 22 })
	local bar, setBar = C.bar({ Size = UDim2.fromScale(0.62, 0.3), Position = UDim2.fromScale(0.32, 0.58), Parent = panel }, COLOR)
	return { model = model, gui = gui, panel = panel, icon = icon, text = text, bar = bar, setBar = setBar, recipeId = nil, animState = nil }
end

local function setIcon(overlay: Overlay, key: string, recipe: any?, emoji: string?)
	if overlay.recipeId == key then
		return
	end
	overlay.recipeId = key
	C.clear(overlay.icon)
	if recipe then
		C.dish(recipe, { Size = UDim2.fromScale(1, 1), Parent = overlay.icon })
	elseif emoji then
		C.label({ Text = emoji, Parent = overlay.icon }, { maxTextSize = 40 })
	end
end

local function setAnim(overlay: Overlay, state: string)
	if overlay.animState ~= state then
		overlay.animState = state
		CookingController:SetStoveAnimState(overlay.model, state)
	end
end

local function updateOverlay(overlay: Overlay, serverNow: number)
	local model = overlay.model
	local kind = model:GetAttribute("EventKind")
	local visible = inEvent()
	overlay.gui.Enabled = visible
	if not visible then
		return
	end
	if model:GetAttribute("Locked") == true then
		setIcon(overlay, "locked", nil, "🔒")
		overlay.text.Text = ("%d %s"):format(model:GetAttribute("Cost") or 0, COIN)
		overlay.text.TextColor3 = Theme.Colors.Text
		overlay.bar.Visible = false
		overlay.panel.BackgroundColor3 = Theme.Colors.PanelDark
		overlay.gui.Size = UDim2.new(3.6, 0, 1.2, 0)
		if kind == "stove" then
			setAnim(overlay, "Idle")
		end
		return
	end
	overlay.panel.BackgroundColor3 = Theme.Colors.Panel
	overlay.gui.Size = UDim2.new(4.5, 0, 1.4, 0)
	local recipeId = model:GetAttribute("Recipe")
	local recipe = if type(recipeId) == "string" then Recipes.List[recipeId] else nil
	if kind == "stove" then
		if not recipe then
			setIcon(overlay, "idle", nil, "🍳")
			overlay.text.Text = "Kochen!"
			overlay.text.TextColor3 = Theme.Colors.Positive
			overlay.bar.Visible = false
			setAnim(overlay, "Idle")
			return
		end
		setIcon(overlay, recipe.id, recipe, nil)
		local endsAt = model:GetAttribute("EndsAt")
		local remaining = if type(endsAt) == "number" then endsAt - serverNow else 0
		if remaining > 0 then
			overlay.text.Text = NumberFormat.Duration(math.ceil(remaining))
			overlay.text.TextColor3 = Theme.Colors.Text
			overlay.bar.Visible = true
			overlay.setBar(1 - remaining / math.max(1, recipe.cookTime))
			setAnim(overlay, "Cooking")
		else
			overlay.text.Text = "Theke voll!"
			overlay.text.TextColor3 = Theme.Colors.Danger
			overlay.bar.Visible = false
			setAnim(overlay, "Ready")
		end
	else
		-- Theke
		local count = model:GetAttribute("Count") or 0
		if not recipe or count <= 0 then
			overlay.gui.Enabled = false
			return
		end
		setIcon(overlay, recipe.id, recipe, nil)
		overlay.text.Text = ("× %d"):format(count)
		overlay.text.TextColor3 = Theme.Colors.Text
		overlay.bar.Visible = true
		overlay.setBar(count / EventPass.Room.CounterCapacity)
	end
end

local function trackModel(model: Instance)
	if not model:IsA("Model") or overlays[model] then
		return
	end
	if model:GetAttribute("EventOwner") ~= player.UserId then
		return
	end
	local slot = model:GetAttribute("EventSlot")
	local kind = model:GetAttribute("EventKind")
	-- nur das Hauptmodell eines Platzes (Stühle haben "<slot>_L/_R" als Namen)
	if type(slot) ~= "string" or model.Name ~= slot or (kind ~= "stove" and kind ~= "counter" and model:GetAttribute("Locked") ~= true) then
		return
	end
	local overlay = createOverlay(model)
	if overlay then
		overlays[model] = overlay
	end
end

local function stepOverlays()
	local serverNow = now()
	for model, overlay in overlays do
		if not overlay.gui.Parent then
			-- Anzeige ging verloren: neu anlegen
			overlays[model] = nil
			trackModel(model)
		elseif not model:IsDescendantOf(Workspace) then
			overlay.gui:Destroy()
			if overlay.animState then
				CookingController:SetStoveAnimState(model, "Idle")
			end
			overlays[model] = nil
		else
			local ok, err = pcall(updateOverlay, overlay, serverNow)
			if not ok and not overlay.warned then
				overlay.warned = true
				warn("[EventController] Anzeige: " .. tostring(err))
			end
		end
	end
end

---------------------------------------------------------------------
-- Leiste im Raum + Moduswechsel
---------------------------------------------------------------------
local function refreshHud()
	local ev = eventData()
	local tier, from, to = tierInfo(ev)
	local maxed = tier >= #EventPass.Tiers
	hudTier.Text = ("%s Stufe %d"):format(EVENT.icon, tier)
	hudSeeds.Text = ("%s %d Kerne"):format(SEED, ev.earned or 0)
	hudSetBar(if maxed then 1 else (ev.earned - from) / math.max(1, to - from))
	UIController:SetSideBadge("Event", claimableCount(ev))
end

local function buildHud()
	hud = C.new("ScreenGui", {
		Name = "EventHud",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 3,
		Enabled = false,
		Parent = playerGui,
	})
	-- unten (die untere Café-Leiste ist im Raum ausgeblendet), damit oben Level/Cash/Sterne frei bleiben
	local panel = C.panel({
		BackgroundColor3 = PURPLE,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.fromScale(0.5, 0.09),
		Parent = hud,
	}, 0.35)
	C.sizeLimit(Vector2.new(560, 64)).Parent = panel
	hudTier = C.bold({ Text = "", TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.fromScale(0.3, 0.8), Position = UDim2.fromScale(0.04, 0.1), Parent = panel }, 26)
	local _bar, setBar = C.bar({ Size = UDim2.fromScale(0.36, 0.36), Position = UDim2.fromScale(0.34, 0.32), Parent = panel }, COLOR)
	hudSetBar = setBar
	hudSeeds = C.bold({ Text = "", Size = UDim2.fromScale(0.24, 0.8), Position = UDim2.fromScale(0.72, 0.1), Parent = panel }, 26)

	C.button({
		Text = "📜 Pass",
		Color = COLOR,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -8, 0.91, -14),
		Size = UDim2.fromScale(0.14, 0.08),
		Parent = hud,
		OnClick = function()
			EventController:OpenPass()
		end,
	})
	C.button({
		Text = "🏠 Café",
		Color = Theme.Colors.Positive,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -8, 1, -10),
		Size = UDim2.fromScale(0.14, 0.08),
		Parent = hud,
		OnClick = function()
			EventController:Travel(false)
		end,
	})
	C.label({
		Name = "Hint",
		Text = "Tippe auf einen Kürbis-Herd zum Kochen · 🔒-Plätze schaltest du mit Kürbistalern frei · Kerne 🌰 füllen den Pass",
		TextColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0.9, -16),
		Size = UDim2.fromScale(0.6, 0.045),
		Parent = hud,
	}, { maxTextSize = 20, outline = true })
end

local function applyMode()
	local active = inEvent()
	hud.Enabled = active
	if active then
		local center = player:GetAttribute("EventRoomCenter")
		if typeof(center) == "Vector3" then
			CameraController:SetOverride(center, ROOM_HALF, 200)
		end
		SelectionController:Clear()
		UIController:SetBottomBarVisible(false)
		UIController:SetSideBarVisible(false)
		-- oben statt Cash die Kürbistaler zeigen
		UIController:SetCashOverride(function(): number
			return eventData().coins or 0
		end, COIN, COLOR)
		refreshHud()
	else
		CameraController:ClearOverride()
		UIController:SetBottomBarVisible(true)
		UIController:SetSideBarVisible(true)
		UIController:SetCashOverride(nil)
	end
	refreshPass()
end

function EventController:Travel(enter: boolean)
	if enter and player:GetAttribute("InSim") == true then
		UIController:ShowToast("Geh erst zurück ins Café", "warning")
		return
	end
	Request.Toast("EventTravel", enter)
end

---------------------------------------------------------------------
-- Effekte: +Kerne über dem Gast
---------------------------------------------------------------------
local function showSeeds(position: Vector3, amount: number, coins: number)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = position
	anchor.Parent = Workspace
	local gui: BillboardGui = C.new("BillboardGui", { Size = UDim2.fromOffset(210, 40), AlwaysOnTop = true, LightInfluence = 0, Adornee = anchor, Parent = anchor })
	local label = C.bold({ Text = ("+%d Taler  +%d %s"):format(coins, amount, if amount == 1 then "Kern" else "Kerne"), TextColor3 = Color3.fromRGB(255, 200, 90), Parent = gui }, 30)
	TweenService:Create(anchor, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = position + Vector3.new(0, 4, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1 }):Play()
	task.delay(1.5, function()
		anchor:Destroy()
	end)
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function EventController:Init()
	buildPassWindow()
	buildCookWindow()
	buildHud()
end

function EventController:Start()
	if not EventPass.IsActive() then
		return
	end
	UIController:AddSideButton("Event", EVENT.icon, COLOR, 2, function()
		EventController:OpenPass()
	end)
	SelectionController:RegisterTapHandler(onTap, true)
	player:GetAttributeChangedSignal("InEvent"):Connect(applyMode)
	DataController:OnLoaded(function()
		refreshHud()
	end)
	DataController.Changed:Connect(function(key: string)
		if key == "event" then
			refreshHud()
			if inEvent() then
				UIController:RefreshCashOverride()
			end
			refreshPass()
			refreshCook()
		elseif key == "level" or key == "ingredients" then
			refreshCook()
		end
	end)
	Net.Event("Effect").OnClientEvent:Connect(function(kind: string, data: any)
		if kind == "eventSeeds" and type(data) == "table" and typeof(data.position) == "Vector3" and type(data.amount) == "number" and inEvent() then
			showSeeds(data.position, data.amount, tonumber(data.coins) or 0)
		end
	end)
	-- Modelle der Event-Räume erfassen
	local roomsFolder = Workspace:WaitForChild("EventRooms", 30)
	if roomsFolder then
		for _, descendant in roomsFolder:GetDescendants() do
			trackModel(descendant)
		end
		roomsFolder.DescendantAdded:Connect(function(descendant)
			if descendant:IsA("Model") then
				task.defer(trackModel, descendant)
			end
		end)
		-- Attribute kommen nach dem Modell an: gelegentlich nachholen
		task.spawn(function()
			while true do
				task.wait(3)
				for _, descendant in roomsFolder:GetDescendants() do
					if descendant:IsA("Model") and not overlays[descendant] then
						trackModel(descendant)
					end
				end
			end
		end)
	end
	local accumulator = 0
	RunService.RenderStepped:Connect(function(dt: number)
		accumulator += dt
		if accumulator >= 0.2 then
			accumulator = 0
			stepOverlays()
		end
	end)
	-- Seiten-Knopf: Abhol-Zähler nach dem Laden
	task.defer(refreshHud)
end

return EventController
