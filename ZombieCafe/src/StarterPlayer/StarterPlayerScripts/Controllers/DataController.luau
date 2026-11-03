--!strict
--[[
	DataController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/DataController

	Lokale, schreibgeschützte Kopie der Spielerdaten.
	Holt beim Start einen Snapshot (GetPlayerData) und hält ihn über DataChanged aktuell.
	Der Client ändert hier NIE selbst Werte – alles kommt vom Server.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net") :: ModuleScript)
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal") :: ModuleScript)

local DataController = {}

-- (key: string, value: any)
DataController.Changed = Signal.new()
-- (data: table)
DataController.Loaded = Signal.new()

local data: { [string]: any }? = nil
local buffered: { { key: string, value: any } } = {}

function DataController:IsLoaded(): boolean
	return data ~= nil
end

function DataController:Get(key: string): any
	return if data then data[key] else nil
end

function DataController:GetAll(): { [string]: any }?
	return data
end

-- Ruft callback sofort auf, falls Daten schon da sind, sonst sobald sie geladen sind
function DataController:OnLoaded(callback: ({ [string]: any }) -> ())
	if data then
		task.spawn(callback, data)
	else
		DataController.Loaded:Once(callback)
	end
end

function DataController:Start()
	Net.Event("DataChanged").OnClientEvent:Connect(function(key: string, value: any)
		if type(key) ~= "string" then
			return
		end
		local current = data
		if current then
			current[key] = value
			DataController.Changed:Fire(key, value)
		else
			table.insert(buffered, { key = key, value = value })
		end
	end)

	local remote = Net.Function("GetPlayerData")
	local result: any = nil
	for _ = 1, 10 do
		local ok, response = pcall(function()
			return remote:InvokeServer()
		end)
		if ok and type(response) == "table" then
			result = response
			break
		end
		task.wait(2)
	end

	if not result then
		warn("[DataController] Keine Spielerdaten vom Server erhalten")
		return
	end

	-- Änderungen, die vor dem Snapshot ankamen, nachträglich anwenden
	for _, change in buffered do
		result[change.key] = change.value
	end
	buffered = {}

	data = result
	DataController.Loaded:Fire(result)
end

return DataController
