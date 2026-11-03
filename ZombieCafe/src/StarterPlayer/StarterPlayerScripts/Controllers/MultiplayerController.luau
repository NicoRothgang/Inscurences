--!strict
--[[
	MultiplayerController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/MultiplayerController

	Zusammenspielen auf dem Client:
	  - Ansagen an alle (seltene Pets, Boss, Boosts) als Hinweis + Sound
	  - 🚀-Fenster: Server-Boosts mit Toxin kaufen, Freunde-Bonus anzeigen
	  - Leiste oben rechts mit laufenden Boosts (Restzeit)
	  - 🎁 Geschenk-Fenster: Zutaten an einen Spieler verschenken
	  - 🔄 Tausch: Anfrage annehmen, Tauschfenster mit beiden Angeboten
	Geöffnet werden Geschenk und Tausch aus der Rangliste (SocialController).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local Social = require(Configs:WaitForChild("Social") :: ModuleScript)
local Pets = require(Configs:WaitForChild("Pets") :: ModuleScript)
local Ingredients = require(Configs:WaitForChild("Ingredients") :: ModuleScript)
local Quests = require(Configs:WaitForChild("Quests") :: ModuleScript)
local NumberFormat = require(Shared:WaitForChild("Util"):WaitForChild("NumberFormat") :: ModuleScript)
local Net = require(Shared:WaitForChild("Net") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local Window = require(UIFolder:WaitForChild("Window") :: ModuleScript)
local Request = require(UIFolder:WaitForChild("Request") :: ModuleScript)
local DataController = require(script.Parent:WaitForChild("DataController") :: ModuleScript)
local UIController = require(script.Parent:WaitForChild("UIController") :: ModuleScript)
local EffectsController = require(script.Parent:WaitForChild("EffectsController") :: ModuleScript)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

local MultiplayerController = {}

local BOOST_COLOR = Color3.fromRGB(255, 120, 60)
local TRADE_COLOR = Color3.fromRGB(70, 160, 230)
local GIFT_COLOR = Color3.fromRGB(230, 90, 140)

local function formatTime(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return ("%d:%02d"):format(seconds // 60, seconds % 60)
end

local function boostRemaining(id: string): number
	local ends = Workspace:GetAttribute("Boost_" .. id)
	return if type(ends) == "number" then ends - os.time() else 0
end

---------------------------------------------------------------------
-- Boosts
---------------------------------------------------------------------
local boostWindow: any
local boostList: ScrollingFrame
local boostHeader: TextLabel
local boostBar: Frame

local function refreshBoostWindow()
	if not boostWindow or not boostWindow:IsOpen() then
		return
	end
	C.clear(boostList)
	local friendBonus = tonumber(player:GetAttribute("FriendBonus")) or 0
	boostHeader.Text = ("Boosts gelten für ALLE auf diesem Server.   👥 Dein Freunde-Bonus: +%d %%"):format(friendBonus)
	for order, boost in Social.SortedBoosts() do
		local remaining = boostRemaining(boost.id)
		local by = Workspace:GetAttribute("BoostBy_" .. boost.id)
		C.card({
			icon = boost.icon,
			title = boost.name,
			lines = {
				boost.description,
				if remaining > 0 then ("⏱ noch %s (von %s)"):format(formatTime(remaining), tostring(by or "?")) else ("%d Minuten"):format(boost.minutes),
			},
			priceText = ("🧪 %d"):format(boost.toxin),
			priceColor = Theme.Colors.Toxin,
			highlight = remaining > 0,
			layoutOrder = order,
			onClick = function()
				UIController:Confirm(
					("%s „%s“ für %d Toxin aktivieren?\nAlle Spieler auf dem Server bekommen %d Minuten lang den Bonus."):format(boost.icon, boost.name, boost.toxin, boost.minutes),
					function()
						Request.Toast("BuyServerBoost", boost.id)
					end,
					"Aktivieren"
				)
			end,
		}, boostList)
	end
end

local function buildBoosts()
	boostWindow = Window.new("Boosts", "🚀 Server-Boosts", { color = BOOST_COLOR })
	boostHeader = C.label({
		Text = "",
		Font = Theme.BodyFont,
		TextWrapped = true,
		Size = UDim2.fromScale(1, 0.1),
		Parent = boostWindow.content,
	}, { maxTextSize = 18 })
	local holder = C.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0, 0.12),
		Size = UDim2.fromScale(1, 0.88),
		Parent = boostWindow.content,
	})
	boostList = C.autoGrid(holder, 170, 0.78)

	-- Leiste mit laufenden Boosts (oben rechts, unter dem Event-Banner)
	local gui = C.new("ScreenGui", {
		Name = "BoostBar",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 2,
		Parent = playerGui,
	})
	boostBar = C.new("Frame", {
		Name = "Bar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0.21, 8),
		Size = UDim2.fromScale(0.3, 0.06),
		Parent = gui,
	}, {
		C.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
end

local function refreshBoostBar()
	for _, child in boostBar:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	for order, boost in Social.SortedBoosts() do
		local remaining = boostRemaining(boost.id)
		if remaining > 0 then
			local pill = C.panel({
				Name = boost.id,
				LayoutOrder = order,
				BackgroundColor3 = BOOST_COLOR,
				Size = UDim2.new(0, 110, 1, 0),
				Parent = boostBar,
			}, 0.5)
			C.label({
				Text = ("%s %s"):format(boost.icon, formatTime(remaining)),
				TextColor3 = Theme.Colors.TextOnColor,
				Size = UDim2.fromScale(0.9, 0.8),
				Position = UDim2.fromScale(0.05, 0.1),
				Parent = pill,
			}, { maxTextSize = 20, outline = true })
		end
	end
end

---------------------------------------------------------------------
-- Geschenke
---------------------------------------------------------------------
local giftWindow: any
local giftList: ScrollingFrame
local giftHeader: TextLabel
local giftTarget: { userId: number, name: string }? = nil

local function giftsSentToday(): number
	local social = DataController:Get("social") or {}
	if social.giftDay ~= Quests.DayNumber(os.time()) then
		return 0
	end
	return tonumber(social.giftsSent) or 0
end

local function refreshGifts()
	local target = giftTarget
	if not giftWindow or not giftWindow:IsOpen() or not target then
		return
	end
	C.clear(giftList)
	giftHeader.Text = ("🎁 an %s  ·  Antippen = %d Stück verschenken  ·  heute %d / %d"):format(
		target.name,
		Social.GiftAmount,
		giftsSentToday(),
		Social.GiftsPerDay
	)
	local owned = DataController:Get("ingredients") or {}
	local entries = {}
	for id, amount in owned do
		local ingredient = Ingredients.List[id]
		if ingredient and amount > 0 then
			table.insert(entries, { id = id, ingredient = ingredient, amount = amount })
		end
	end
	table.sort(entries, function(a, b)
		return a.amount > b.amount
	end)
	for order, entry in entries do
		C.card({
			icon = entry.ingredient.icon,
			model = { folder = "Breakables", id = entry.id },
			title = entry.ingredient.name,
			lines = { ("Du hast %s"):format(NumberFormat.Compact(entry.amount)) },
			priceText = ("🎁 %d"):format(math.min(entry.amount, Social.GiftAmount)),
			layoutOrder = order,
			onClick = function()
				Request.Toast("SendGift", target.userId, entry.id)
			end,
		}, giftList)
	end
	if #entries == 0 then
		C.label({ Text = "Du hast noch keine Zutaten zum Verschenken.", Font = Theme.BodyFont, Size = UDim2.new(1, 0, 0, 40), Parent = giftList }, { maxTextSize = 18 })
	end
end

function MultiplayerController:OpenGift(userId: number, name: string)
	giftTarget = { userId = userId, name = name }
	giftWindow:SetTitle(("🎁 Geschenk für %s"):format(name))
	giftWindow:Open()
	refreshGifts()
end

local function buildGifts()
	giftWindow = Window.new("Gift", "🎁 Geschenk", { color = GIFT_COLOR })
	giftHeader = C.label({ Text = "", Font = Theme.BodyFont, TextWrapped = true, Size = UDim2.fromScale(1, 0.1), Parent = giftWindow.content }, { maxTextSize = 18 })
	local holder = C.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromScale(0, 0.12), Size = UDim2.fromScale(1, 0.88), Parent = giftWindow.content })
	giftList = C.autoGrid(holder, 130, 0.85)
end

---------------------------------------------------------------------
-- Tausch
---------------------------------------------------------------------
local tradeWindow: any
local mineList: ScrollingFrame
local theirsList: ScrollingFrame
local inventoryList: ScrollingFrame
local theirsTitle: TextLabel
local statusLabel: TextLabel
local readyButton: TextButton
local tradeState: any = nil

local function petCard(entry: any, order: number, parent: Instance, onClick: (() -> ())?, highlight: boolean?)
	local pet = Pets.List[entry.id]
	if not pet then
		return
	end
	C.card({
		icon = pet.icon,
		model = { folder = "Pets", id = entry.id },
		title = (if entry.golden then "✨ " else "") .. pet.name,
		lines = { ("⚔️ %s"):format(NumberFormat.Compact(Pets.PowerOf(entry))) },
		highlight = highlight,
		badge = string.rep("★", Pets.RarityOrder[pet.rarity] or 1),
		layoutOrder = order,
		onClick = onClick,
	}, parent)
end

local function offerUids(): { string }
	local uids = {}
	for _, entry in (tradeState and tradeState.mine) or {} do
		table.insert(uids, entry.uid)
	end
	return uids
end

local function setReadyLabel(text: string)
	local label = readyButton:FindFirstChild("Label")
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

local function refreshTrade()
	local state = tradeState
	if not state or not tradeWindow:IsOpen() then
		return
	end
	tradeWindow:SetTitle(("🔄 Tausch mit %s"):format(state.partner))
	theirsTitle.Text = ("Angebot von %s %s"):format(state.partner, if state.theirReady then "✔ bereit" else "")
	C.clear(mineList)
	C.clear(theirsList)
	C.clear(inventoryList)
	local offered: { [string]: boolean } = {}
	for order, entry in state.mine do
		offered[entry.uid] = true
		petCard(entry, order, mineList, function()
			local uids = offerUids()
			local index = table.find(uids, entry.uid)
			if index then
				table.remove(uids, index)
			end
			Request.Toast("TradeSetOffer", uids)
		end, true)
	end
	for order, entry in state.theirs do
		petCard(entry, order, theirsList, nil, true)
	end
	-- eigenes Inventar (noch nicht angeboten)
	local pets = DataController:Get("pets") or {}
	local entries = {}
	for uid, owned in pets.list or {} do
		if not offered[uid] and Pets.List[owned.id] then
			table.insert(entries, { uid = uid, id = owned.id, golden = owned.golden == true })
		end
	end
	table.sort(entries, function(a, b)
		return Pets.PowerOf(a) > Pets.PowerOf(b)
	end)
	for order, entry in entries do
		petCard(entry, order, inventoryList, function()
			local uids = offerUids()
			if #uids >= Social.TradeMaxPets then
				UIController:ShowToast(("Höchstens %d Pets pro Tausch"):format(Social.TradeMaxPets), "warning")
				return
			end
			table.insert(uids, entry.uid)
			Request.Toast("TradeSetOffer", uids)
		end)
	end
	setReadyLabel(if state.myReady then "✖ Doch nicht" else "✔ Bereit")
	readyButton.BackgroundColor3 = if state.myReady then Theme.Colors.Neutral else Theme.Colors.Positive
	if state.countdownEnds then
		statusLabel.Text = ("⏳ Tausch in %d …"):format(math.max(0, state.countdownEnds - os.time()))
	elseif state.myReady then
		statusLabel.Text = "Warte auf den anderen Spieler …"
	else
		statusLabel.Text = "Tippe Pets unten an, um sie anzubieten. Dann „Bereit“."
	end
end

local function buildTrade()
	tradeWindow = Window.new("Trade", "🔄 Tausch", { color = TRADE_COLOR })
	local content = tradeWindow.content
	local function column(x: number, title: string): (TextLabel, ScrollingFrame)
		local label = C.label({ Text = title, Size = UDim2.fromScale(0.48, 0.06), Position = UDim2.fromScale(x, 0), Parent = content }, { maxTextSize = 20 })
		local holder = C.panel({ BackgroundColor3 = Theme.Colors.PanelDark, Size = UDim2.fromScale(0.48, 0.34), Position = UDim2.fromScale(x, 0.07), Parent = content }, 0.05)
		local list = C.autoGrid(holder, 90, 0.78)
		return label, list
	end
	_, mineList = column(0, "Dein Angebot (antippen = zurück)")
	theirsTitle, theirsList = column(0.52, "Angebot")
	C.label({ Text = "Deine Pets", Size = UDim2.fromScale(1, 0.05), Position = UDim2.fromScale(0, 0.42), Parent = content }, { maxTextSize = 18 })
	local holder = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0.38), Position = UDim2.fromScale(0, 0.47), Parent = content })
	inventoryList = C.autoGrid(holder, 90, 0.78)
	statusLabel = C.label({
		Text = "",
		Font = Theme.BodyFont,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.5, 0.1),
		Position = UDim2.fromScale(0, 0.88),
		Parent = content,
	}, { maxTextSize = 18 })
	readyButton = C.button({
		Text = "✔ Bereit",
		Color = Theme.Colors.Positive,
		Size = UDim2.fromScale(0.22, 0.1),
		Position = UDim2.fromScale(0.52, 0.88),
		Parent = content,
		OnClick = function()
			if tradeState then
				Request.Call("TradeSetReady", not tradeState.myReady)
			end
		end,
	})
	C.button({
		Text = "✖ Abbrechen",
		Color = Theme.Colors.Danger,
		Size = UDim2.fromScale(0.22, 0.1),
		Position = UDim2.fromScale(0.77, 0.88),
		Parent = content,
		OnClick = function()
			tradeWindow:Close()
		end,
	})
	-- Fenster zu = Tausch abbrechen
	tradeWindow.Closed:Connect(function()
		if tradeState then
			tradeState = nil
			Request.Call("TradeCancel")
		end
	end)
end

function MultiplayerController:RequestTrade(userId: number)
	Request.Toast("TradeRequest", userId)
end

local function onTradeUpdate(state: any)
	if state == nil then
		tradeState = nil
		if tradeWindow:IsOpen() then
			tradeWindow:Close()
		end
		return
	end
	if state.kind == "request" then
		UIController:Confirm(("🔄 %s möchte mit dir Pets tauschen."):format(tostring(state.from)), function()
			Request.Toast("TradeRespond", state.fromUserId, true)
		end, "Tauschen")
		return
	end
	tradeState = state
	if not tradeWindow:IsOpen() then
		tradeWindow:Open()
	end
	refreshTrade()
end

---------------------------------------------------------------------
-- Ansagen
---------------------------------------------------------------------
local function onAnnounce(message: string, kind: string)
	UIController:ShowToast(message, if kind == "boss" then "error" else "levelup")
	if kind == "pet" or kind == "boss" then
		EffectsController:PlaySound("LevelUp")
	end
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function MultiplayerController:Init()
	buildBoosts()
	buildGifts()
	buildTrade()
end

function MultiplayerController:Start()
	UIController:AddSideButton("Boosts", "🚀", BOOST_COLOR, 3, function()
		boostWindow:Open()
		refreshBoostWindow()
	end)
	Net.Event("Announce").OnClientEvent:Connect(onAnnounce)
	Net.Event("TradeUpdate").OnClientEvent:Connect(onTradeUpdate)
	DataController.Changed:Connect(function(key: string)
		if key == "ingredients" or key == "social" then
			refreshGifts()
		elseif key == "pets" then
			refreshTrade()
		end
	end)
	player:GetAttributeChangedSignal("FriendBonus"):Connect(refreshBoostWindow)
	-- Fenster nur bei Änderungen neu aufbauen (sonst gehen Klicks verloren)
	Workspace.AttributeChanged:Connect(function(name: string)
		if string.sub(name, 1, 5) == "Boost" then
			refreshBoostWindow()
		end
	end)
	-- Restzeiten jede Sekunde aktualisieren (nur Leiste und Countdown-Text)
	task.spawn(function()
		while true do
			refreshBoostBar()
			local state = tradeState
			if state and state.countdownEnds and statusLabel then
				statusLabel.Text = ("⏳ Tausch in %d …"):format(math.max(0, state.countdownEnds - os.time()))
			end
			task.wait(1)
		end
	end)
end

return MultiplayerController
