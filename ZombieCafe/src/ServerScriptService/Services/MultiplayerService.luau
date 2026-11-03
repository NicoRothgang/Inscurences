--!strict
--[[
	MultiplayerService  (ModuleScript)
	Pfad: ServerScriptService/Services/MultiplayerService

	Zusammenspielen (Werte in Configs/Social):
	  - Server-Boosts: gelten für alle Spieler auf dem Server. Laufzeit steht als Attribut
	    "Boost_<id>" (Ende, os.time()) und "BoostBy_<id>" (wer ihn gekauft hat) am Workspace,
	    damit jeder Client den Timer anzeigen kann.
	  - Freunde-Bonus: +10 % Cash und Zutaten pro Freund auf diesem Server (max. +30 %).
	    Spieler-Attribut "FriendBonus" = Prozent.
	  - Ansagen an alle (seltene Pets, Boss) über das Remote "Announce".
	  - Geschenke: Zutaten an andere Spieler verschicken (Tageslimit).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Social = require(Shared.Configs.Social)
local Ingredients = require(Shared.Configs.Ingredients)
local Quests = require(Shared.Configs.Quests)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local CurrencyService = require(script.Parent.CurrencyService)

local MultiplayerService = {}

local friendCounts: { [Player]: number } = {}

---------------------------------------------------------------------
-- Ansagen
---------------------------------------------------------------------
-- kind: "pet" | "boss" | "boost" | "info"
function MultiplayerService:Announce(message: string, kind: string?)
	Net.Event("Announce"):FireAllClients(message, kind or "info")
end

---------------------------------------------------------------------
-- Boosts
---------------------------------------------------------------------
function MultiplayerService:IsBoostActive(id: string): boolean
	local ends = Workspace:GetAttribute("Boost_" .. id)
	return type(ends) == "number" and ends > os.time()
end

-- Startet oder verlängert einen Boost (by = wer ihn gekauft hat)
function MultiplayerService:ActivateBoost(id: string, by: Player): boolean
	local boost = Social.Boosts[id]
	if not boost then
		return false
	end
	local now = os.time()
	local current = Workspace:GetAttribute("Boost_" .. id)
	local start = if type(current) == "number" and current > now then current else now
	local ends = math.min(start + boost.minutes * 60, now + Social.MaxBoostMinutes * 60)
	Workspace:SetAttribute("Boost_" .. id, ends)
	Workspace:SetAttribute("BoostBy_" .. id, by.DisplayName)
	MultiplayerService:Announce(("%s %s hat „%s“ für alle aktiviert!"):format(boost.icon, by.DisplayName, boost.name), "boost")
	return true
end

local function buyBoost(player: Player, id: any): (boolean, string?)
	local boost = type(id) == "string" and Social.Boosts[id]
	if not boost then
		return false, "Unbekannter Boost"
	end
	local current = Workspace:GetAttribute("Boost_" .. boost.id)
	if type(current) == "number" and current - os.time() > (Social.MaxBoostMinutes - boost.minutes) * 60 then
		return false, "Der Boost läuft schon so lange wie möglich"
	end
	if not CurrencyService:SpendToxin(player, boost.toxin, "boost:" .. boost.id) then
		return false, ("Nicht genug Toxin (%d nötig)"):format(boost.toxin)
	end
	MultiplayerService:ActivateBoost(boost.id, player)
	return true, nil
end

---------------------------------------------------------------------
-- Freunde-Bonus
---------------------------------------------------------------------
local function friendBonus(player: Player): number
	return math.min((friendCounts[player] or 0) * Social.FriendBonusPerFriend, Social.FriendBonusMax)
end

local function setFriendCount(player: Player, count: number)
	friendCounts[player] = count
	player:SetAttribute("FriendBonus", math.floor(friendBonus(player) * 100 + 0.5))
end

local function isFriend(a: Player, b: Player): boolean
	local ok, result = pcall(function()
		return a:IsFriendsWith(b.UserId)
	end)
	return ok and result == true
end

local function recountFriends()
	local players = Players:GetPlayers()
	local counts: { [Player]: number } = {}
	for i, a in players do
		counts[a] = counts[a] or 0
		for j = i + 1, #players do
			local b = players[j]
			if isFriend(a, b) then
				counts[a] = (counts[a] or 0) + 1
				counts[b] = (counts[b] or 0) + 1
			end
		end
	end
	for player, count in counts do
		if player.Parent == Players then
			setFriendCount(player, count)
		end
	end
end

-- Multiplikatoren für andere Services
function MultiplayerService:CashMultiplier(player: Player): number
	return (1 + friendBonus(player)) * (if MultiplayerService:IsBoostActive("cash") then 2 else 1)
end

function MultiplayerService:IngredientMultiplier(player: Player): number
	return (1 + friendBonus(player)) * (if MultiplayerService:IsBoostActive("ingredients") then 2 else 1)
end

function MultiplayerService:HasLuck(): boolean
	return MultiplayerService:IsBoostActive("luck")
end

---------------------------------------------------------------------
-- Geschenke
---------------------------------------------------------------------
local function sendGift(player: Player, targetUserId: any, ingredientId: any): (boolean, string?)
	if type(targetUserId) ~= "number" or targetUserId == player.UserId then
		return false, "Ungültiger Spieler"
	end
	local ingredient = type(ingredientId) == "string" and Ingredients.List[ingredientId]
	if not ingredient then
		return false, "Unbekannte Zutat"
	end
	local target = Players:GetPlayerByUserId(targetUserId)
	local data = DataService:GetData(player)
	local targetData = target and DataService:GetData(target)
	if not target or not data or not targetData then
		return false, "Dieser Spieler ist nicht mehr da"
	end
	local today = Quests.DayNumber(os.time())
	if data.social.giftDay ~= today then
		data.social.giftDay = today
		data.social.giftsSent = 0
	end
	if data.social.giftsSent >= Social.GiftsPerDay then
		return false, ("Du hast heute schon %d Geschenke verschickt"):format(Social.GiftsPerDay)
	end
	local have = data.ingredients[ingredientId] or 0
	local amount = math.min(have, Social.GiftAmount)
	if amount <= 0 then
		return false, ("Du hast keine %s"):format(ingredient.name)
	end
	data.ingredients[ingredientId] = have - amount
	targetData.ingredients[ingredientId] = (targetData.ingredients[ingredientId] or 0) + amount
	data.social.giftsSent += 1
	DataService:Replicate(player, "ingredients")
	DataService:Replicate(player, "social")
	DataService:Replicate(target, "ingredients")
	Net.Notify(target, ("🎁 %s schenkt dir %d× %s %s!"):format(player.DisplayName, amount, ingredient.icon, ingredient.name), "success")
	Net.Effect(target, "sound", { name = "LevelUp" })
	return true, ("🎁 %d× %s %s an %s verschenkt (%d/%d heute)"):format(
		amount,
		ingredient.icon,
		ingredient.name,
		target.DisplayName,
		data.social.giftsSent,
		Social.GiftsPerDay
	)
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function MultiplayerService:Init()
	Net.OnServerInvoke("BuyServerBoost", buyBoost, { rate = 1, burst = 2 })
	Net.OnServerInvoke("SendGift", sendGift, { rate = 2, burst = 4 })

	Players.PlayerAdded:Connect(function()
		task.delay(2, recountFriends)
	end)
	Players.PlayerRemoving:Connect(function(player)
		friendCounts[player] = nil
		task.defer(recountFriends)
	end)
end

function MultiplayerService:Start()
	task.spawn(recountFriends)
	-- abgelaufene Boosts aufräumen
	task.spawn(function()
		while true do
			task.wait(5)
			local now = os.time()
			for id in Social.Boosts do
				local ends = Workspace:GetAttribute("Boost_" .. id)
				if type(ends) == "number" and ends <= now then
					Workspace:SetAttribute("Boost_" .. id, nil)
					Workspace:SetAttribute("BoostBy_" .. id, nil)
				end
			end
		end
	end)
end

return MultiplayerService
