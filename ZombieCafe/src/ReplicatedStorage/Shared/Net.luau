--!strict
--[[
	Net  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Net

	Zentrale Verwaltung aller RemoteEvents/RemoteFunctions.
	- Der Server erzeugt beim Start den Ordner ReplicatedStorage/Remotes (Net.SetupServer).
	- Neue Remotes in späteren Phasen: nur den Namen unten in Definitions eintragen.
	- Server-Handler laufen immer über Rate-Limit + pcall (Net.OnServerEvent / Net.OnServerInvoke).
	  Die Argument-Validierung (Typen, Besitz, Kosten) macht der jeweilige Service.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(script.Parent.Configs.GameConfig)
local RateLimiter = require(script.Parent.Util.RateLimiter)

local FOLDER_NAME = "Remotes"

local Net = {}

Net.Definitions = {
	Events = {
		"DataChanged", -- Server -> Client: (key: string, value: any)
		"Notify", -- Server -> Client: (message: string, kind: string)
		"Effect", -- Server -> Client: (kind: string, data: table) – Popups, Partikel, Sounds
		"Announce", -- Server -> alle Clients: (message: string, kind: string) – seltene Pets, Boss, Boosts
		"TradeUpdate", -- Server -> Client: (state: table?) – Tausch-Anfrage bzw. aktueller Tausch (nil = beendet)
		"CrewInvitation", -- Server -> Client: ({ crewId, name, icon, from }) – Einladung in eine Crew
	},
	Functions = {
		"GetPlayerData", -- Client -> Server: () -> PlayerData
		-- Phase 2: Bauen & Shop. Alle geben (ok: boolean, text: string?) zurück.
		"PlaceObject", -- (itemId, x, z, rot) -> ok, uid/Fehler
		"MoveObject", -- (uid, x, z, rot)
		"SellObject", -- (uid)
		"BuyStyle", -- (kind: "floor"|"wall", styleId)
		"BuyExpansion", -- ()
		"BuyUpgrade", -- (upgradeId) – Café-Verbesserung kaufen (Configs/Upgrades)
		-- Phase 3: Kochen
		"StartCooking", -- (stoveUid, recipeId)
		"PauseCooking", -- (stoveUid)
		"ResumeCooking", -- (stoveUid)
		"CancelCooking", -- (stoveUid)
		"CollectDish", -- (stoveUid) – fertig: auf Theke, verbrannt: entsorgen
		"UpgradeStove", -- (stoveUid)
		"DiscardCounter", -- (counterUid)
		"FridgeToCounter", -- (recipeId)
		"FridgeLearn", -- (recipeId)
		"UnlockRecipe", -- (recipeId) – Shop-Rezepte kaufen
		"UpgradeRecipe", -- (recipeId) – Rezept-Stufe +1 (mehr Portionen)
		-- Phase 5: Zombies
		"InfectCustomer", -- (customerId)
		"SetZombieRole", -- (zombieId, role)
		"RefillZombie", -- (zombieId)
		"RenameZombie", -- (zombieId, name)
		"SetZombieHat", -- (zombieId, hatId)
		"DismissZombie", -- (zombieId)
		"UseGrave", -- (graveUid, zombieId?)
		-- Phase 6: Fortschritt
		"CollectGenerator", -- (generatorUid)
		"ClaimDaily", -- ()
		"AdvanceTutorial", -- (step)
		-- Phase 7: Raids
		"StartRaid", -- (raidId, { zombieId }) -> ok, text, result
		-- Langzeit-Motivation
		"ClaimQuest", -- ("daily"|"weekly", index)
		"ClaimAchievement", -- (achievementId)
		"LikeCafe", -- (targetUserId)
		"GetLeaderboard", -- () -> { server, global, globalError }
		"JoinFriend", -- (friendUserId, jobId) – auf den Server eines Freundes wechseln
		"Rebirth", -- ()
		"SetSetting", -- ("music"|"sfx", boolean)
		-- Sammelwelt
		"TravelToSim", -- ()
		"TravelToCafe", -- ()
		"UnlockArea", -- (areaId)
		"HatchEgg", -- (eggId) -> ok, text, { petId }
		"SetPetEquipped", -- (petUid, boolean)
		"EquipBestPets", -- ()
		"ReleasePet", -- (petUid)
		"SetPetTarget", -- (nodeName)
		"FusePets", -- () – alle möglichen 3er-Gruppen zu goldenen Pets
		"TeleportToArea", -- (areaId | "hub" | "boss")
		-- Zusammenspielen
		"BuyServerBoost", -- (boostId) – Boost für den ganzen Server mit Toxin
		"SendGift", -- (targetUserId, ingredientId)
		"TradeRequest", -- (targetUserId)
		"TradeRespond", -- (fromUserId, accept: boolean)
		"TradeSetOffer", -- ({ petUid })
		"TradeSetReady", -- (ready: boolean)
		"TradeCancel", -- ()
		"HelpCustomer", -- (ownerUserId, customerId) – beim Besuchen einem wartenden Gast helfen
		-- Crews
		"CrewCreate", -- (name, icon)
		"CrewInvite", -- (targetUserId)
		"CrewRespond", -- (crewId, accept: boolean)
		"CrewLeave", -- ()
		"CrewKick", -- (userId)
		"CrewClaim", -- () – erreichte Wochenziele einsammeln
		"GetCrew", -- () -> { crew?, invitable, board, createToxin }
		-- Event-Raum mit Pass (Configs/EventPass)
		"EventTravel", -- (enter: boolean) – in den Event-Raum / zurück ins Café
		"EventCook", -- (slot, recipeId)
		"EventBuySlot", -- (slot) – Herd/Theke/Tisch mit Kürbistalern freischalten
		"EventClaim", -- ("free"|"premium"|"plus", tier)
		"EventClaimAll", -- ()
		"EventUnlockDish", -- (dishId) – Event-Gericht mit Kürbistalern freischalten
		"EventUpgradeStove", -- (slot) – Event-Herd mit Kürbistalern verbessern
	},
}

export type HandlerOptions = {
	rate: number?,
	burst: number?,
}

local limiters: { RateLimiter.RateLimiter } = {}

-- Nur Server: legt alle Remotes an
function Net.SetupServer()
	assert(RunService:IsServer(), "Net.SetupServer darf nur auf dem Server laufen")

	local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
	end
	assert(folder)

	for _, name in Net.Definitions.Events do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
	end
	for _, name in Net.Definitions.Functions do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("RemoteFunction")
			remote.Name = name
			remote.Parent = folder
		end
	end
	folder.Parent = ReplicatedStorage

	-- Rate-Limit-Daten verlassender Spieler aufräumen
	Players.PlayerRemoving:Connect(function(player)
		for _, limiter in limiters do
			limiter:Remove(player.UserId)
		end
	end)
end

local function getRemote(name: string): Instance?
	if RunService:IsServer() then
		local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		return folder and folder:FindFirstChild(name)
	end
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	return folder:WaitForChild(name, 30)
end

function Net.Event(name: string): RemoteEvent
	local remote = getRemote(name)
	assert(remote and remote:IsA("RemoteEvent"), "Unbekanntes RemoteEvent: " .. name)
	return remote
end

function Net.Function(name: string): RemoteFunction
	local remote = getRemote(name)
	assert(remote and remote:IsA("RemoteFunction"), "Unbekannte RemoteFunction: " .. name)
	return remote
end

local function newLimiter(options: HandlerOptions?): RateLimiter.RateLimiter
	local opts = options or {}
	local limiter = RateLimiter.new(opts.rate or GameConfig.Net.DefaultRate, opts.burst or GameConfig.Net.DefaultBurst)
	table.insert(limiters, limiter)
	return limiter
end

-- Server: abgesicherter Handler für ein RemoteEvent
function Net.OnServerEvent(name: string, handler: (Player, ...any) -> (), options: HandlerOptions?)
	local limiter = newLimiter(options)
	Net.Event(name).OnServerEvent:Connect(function(player: Player, ...: any)
		if not limiter:Check(player.UserId) then
			return
		end
		local ok, err = pcall(handler, player, ...)
		if not ok then
			warn(("[Net] Fehler in %s (%s): %s"):format(name, player.Name, tostring(err)))
		end
	end)
end

-- Server: abgesicherter Handler für eine RemoteFunction
function Net.OnServerInvoke(name: string, handler: (Player, ...any) -> ...any, options: HandlerOptions?)
	local limiter = newLimiter(options)
	Net.Function(name).OnServerInvoke = function(player: Player, ...: any)
		if not limiter:Check(player.UserId) then
			return nil
		end
		local results = table.pack(pcall(handler, player, ...))
		if not results[1] then
			warn(("[Net] Fehler in %s (%s): %s"):format(name, player.Name, tostring(results[2])))
			return nil
		end
		return table.unpack(results, 2, results.n)
	end
end

-- Server: Hinweis-Popup (Toast) beim Spieler anzeigen
-- kind: "info" | "success" | "warning" | "error" | "levelup"
function Net.Notify(player: Player, message: string, kind: string?)
	Net.Event("Notify"):FireClient(player, message, kind or "info")
end

-- Server: Effekt beim Spieler auslösen
-- kind: "cash" | "xp" | "toxin" | "sparkle" | "smoke" | "infect" | "hit" | "sound"
function Net.Effect(player: Player, kind: string, data: { [string]: any })
	Net.Event("Effect"):FireClient(player, kind, data)
end

return Net
