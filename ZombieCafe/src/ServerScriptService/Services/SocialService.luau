--!strict
--[[
	SocialService  (ModuleScript)
	Pfad: ServerScriptService/Services/SocialService

	- leaderstats (Spielerliste): Level und Sterne
	- Likes: Beim Besuch eines anderen Cafés kann man einmal pro Tag ein ❤️ dalassen.
	         Der Besucher bekommt dafür etwas Toxin (max. LikeRewardsPerDay pro Tag).
	- Rangliste: Server-Liste (alle Spieler hier) und globale Bestenliste über einen
	  OrderedDataStore (Wert = Wiedergeburten * 100 + Level). In Studio ohne Veröffentlichung
	  gibt es keine globale Liste (DataStores sind dann gesperrt).

	Besuchen selbst passiert nur auf dem Client (Kamera fliegt zum anderen Café).
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Quests = require(Shared.Configs.Quests)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local CurrencyService = require(script.Parent.CurrencyService)

local BOARD_NAME = "ZombieCafe_Rangliste_v1"
local BOARD_SIZE = 50
local BOARD_REFRESH = 300 -- Sekunden zwischen Abrufen der globalen Liste
local SUBMIT_INTERVAL = 300 -- Sekunden zwischen Einträgen pro Spieler
local LIKE_TOXIN = 1
local LIKE_REWARDS_PER_DAY = 5

local SocialService = {}

local board: OrderedDataStore? = nil
local globalCache: { any } = {}
local globalFetchedAt = -math.huge
local globalError: string? = nil
local nameCache: { [number]: string } = {}

---------------------------------------------------------------------
-- leaderstats
---------------------------------------------------------------------
local function ensureLeaderstats(player: Player)
	local folder = player:FindFirstChild("leaderstats")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "leaderstats"
		folder.Parent = player
	end
	assert(folder)
	local function value(name: string): IntValue
		local existing = folder:FindFirstChild(name)
		if existing and existing:IsA("IntValue") then
			return existing
		end
		local created = Instance.new("IntValue")
		created.Name = name
		created.Parent = folder
		return created
	end
	local data = DataService:GetData(player)
	if data then
		value("Level").Value = data.level
		value("Sterne").Value = math.floor(data.cafeRating + 0.5)
		value("Likes").Value = data.social.likesReceived
	end
end

---------------------------------------------------------------------
-- Likes
---------------------------------------------------------------------
local function likeCafe(player: Player, targetUserId: any): (boolean, string?)
	if type(targetUserId) ~= "number" or targetUserId == player.UserId then
		return false, "Ungültiges Café"
	end
	local target = Players:GetPlayerByUserId(targetUserId)
	local data = DataService:GetData(player)
	local targetData = target and DataService:GetData(target)
	if not target or not data or not targetData then
		return false, "Dieses Café ist nicht mehr da"
	end
	local today = Quests.DayNumber(os.time())
	if data.social.likeDay ~= today then
		data.social.likeDay = today
		data.social.likedToday = {}
	end
	local key = tostring(targetUserId)
	if data.social.likedToday[key] then
		return false, "Du hast dieses Café heute schon geliked"
	end
	local likesGiven = 0
	for _ in data.social.likedToday do
		likesGiven += 1
	end
	data.social.likedToday[key] = true
	DataService:Replicate(player, "social")

	targetData.social.likesReceived += 1
	DataService:Replicate(target, "social")
	ensureLeaderstats(target)
	Net.Notify(target, ("❤️ %s mag dein Café!"):format(player.DisplayName), "success")

	if likesGiven < LIKE_REWARDS_PER_DAY then
		CurrencyService:AddToxin(player, LIKE_TOXIN, "like")
		return true, ("❤️ Like vergeben! +%d Toxin"):format(LIKE_TOXIN)
	end
	return true, "❤️ Like vergeben!"
end

---------------------------------------------------------------------
-- Rangliste
---------------------------------------------------------------------
local function getName(userId: number): string
	local cached = nameCache[userId]
	if cached then
		return cached
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local result = if ok and type(name) == "string" then name else ("Spieler %d"):format(userId)
	nameCache[userId] = result
	return result
end

local function submitScore(player: Player)
	local data = DataService:GetData(player)
	local store = board
	if not data or not store or DataService:IsUsingMockStore() then
		return
	end
	local score = (data.rebirths or 0) * 100 + data.level
	pcall(function()
		store:SetAsync(tostring(player.UserId), score)
	end)
end

local function refreshGlobal()
	local store = board
	if not store or DataService:IsUsingMockStore() then
		return
	end
	local ok, result = pcall(function()
		local pages = store:GetSortedAsync(false, BOARD_SIZE)
		return pages:GetCurrentPage()
	end)
	if not ok then
		globalError = "Globale Rangliste gerade nicht erreichbar"
		return
	end
	local list = {}
	for rank, entry in result do
		local userId = tonumber(entry.key) or 0
		local score = tonumber(entry.value) or 0
		table.insert(list, {
			rank = rank,
			name = getName(userId),
			level = score % 100,
			rebirths = score // 100,
		})
	end
	globalCache = list
	globalError = nil
	globalFetchedAt = os.clock()
end

-- Auf den Server eines Freundes wechseln (gleiches Spiel, anderer Server)
local function joinFriend(player: Player, friendUserId: any, jobId: any): (boolean, string?)
	if type(friendUserId) ~= "number" or type(jobId) ~= "string" or #jobId < 8 or #jobId > 64 then
		return false, "Ungültige Anfrage"
	end
	if game:GetService("RunService"):IsStudio() then
		return false, "Server wechseln geht nur im veröffentlichten Spiel"
	end
	if jobId == game.JobId then
		return false, "Ihr seid schon auf demselben Server"
	end
	local okFriend, isFriend = pcall(function()
		return player:IsFriendsWith(friendUserId)
	end)
	if not okFriend or not isFriend then
		return false, "Ihr seid keine Freunde"
	end
	DataService:SaveNow(player)
	local ok, err = pcall(function()
		game:GetService("TeleportService"):TeleportToPlaceInstance(game.PlaceId, jobId, player)
	end)
	if not ok then
		return false, "Reise fehlgeschlagen: " .. tostring(err)
	end
	return true, "🚀 Du reist zu deinem Freund …"
end

local function getLeaderboard(_player: Player): (boolean, string?, any)
	local server = {}
	for _, other in Players:GetPlayers() do
		local data = DataService:GetData(other)
		if data then
			table.insert(server, {
				userId = other.UserId,
				name = other.DisplayName,
				level = data.level,
				rebirths = data.rebirths or 0,
				rating = data.cafeRating,
				likes = data.social.likesReceived,
				crew = other:GetAttribute("Crew"),
			})
		end
	end
	table.sort(server, function(a, b)
		if a.rebirths ~= b.rebirths then
			return a.rebirths > b.rebirths
		end
		return a.level > b.level
	end)
	if os.clock() - globalFetchedAt > BOARD_REFRESH then
		task.spawn(refreshGlobal)
	end
	return true, nil, {
		server = server,
		global = globalCache,
		globalError = if board and not DataService:IsUsingMockStore() then globalError else "Globale Rangliste erst im veröffentlichten Spiel",
	}
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function SocialService:Init()
	local ok, store = pcall(function()
		return DataStoreService:GetOrderedDataStore(BOARD_NAME)
	end)
	board = if ok then store else nil

	Net.OnServerInvoke("LikeCafe", likeCafe, { rate = 2, burst = 4 })
	Net.OnServerInvoke("GetLeaderboard", getLeaderboard, { rate = 1, burst = 3 })
	Net.OnServerInvoke("JoinFriend", joinFriend, { rate = 1, burst = 2 })
	-- Einstellungen (Musik/Soundeffekte an/aus)
	Net.OnServerInvoke("SetSetting", function(player: Player, key: any, value: any): (boolean, string?)
		local data = DataService:GetData(player)
		if not data or (key ~= "music" and key ~= "sfx" and key ~= "cafeClosed") or type(value) ~= "boolean" then
			return false, "Ungültige Einstellung"
		end
		data.settings[key] = value
		DataService:Replicate(player, "settings")
		if key == "cafeClosed" then
			return true,
				if value
					then "🔒 Café geschlossen: keine neuen Gäste, deine Zombies ruhen sich aus."
					else "🔓 Café geöffnet: die Gäste kommen wieder!"
		end
		return true, nil
	end, { rate = 3, burst = 6 })

	DataService.ProfileLoaded:Connect(function(player: Player)
		ensureLeaderstats(player)
		task.delay(10, submitScore, player)
	end)
	DataService.Changed:Connect(function(player: Player, key: string)
		if key == "level" or key == "cafeRating" or key == "social" then
			ensureLeaderstats(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		submitScore(player)
	end)
end

function SocialService:Start()
	task.spawn(function()
		refreshGlobal()
		while true do
			task.wait(SUBMIT_INTERVAL)
			for _, player in Players:GetPlayers() do
				submitScore(player)
				task.wait(1)
			end
		end
	end)
end

return SocialService
