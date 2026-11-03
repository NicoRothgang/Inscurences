--!strict
--[[
	Migrations  (ModuleScript)
	Pfad: ServerScriptService/Data/Migrations

	Hebt alte Spielstände schrittweise auf die aktuelle Version.
	Steps[n] migriert einen Spielstand von Version n auf n + 1.
	Fehlende einfache Felder ergänzt danach automatisch TableUtil.Reconcile –
	hier stehen nur Änderungen, die mehr brauchen als einen Standardwert.
]]

local ServerScriptService = game:GetService("ServerScriptService")

local DataTemplate = require(ServerScriptService.Data.DataTemplate)

local Migrations = {}

local Steps: { [number]: (any) -> any } = {
	-- Version 0 = Spielstand ohne Versionsnummer (z. B. aus frühen Tests)
	[0] = function(data)
		return data
	end,

	-- Version 1 -> 2: Bausystem. Leeren Cafés die Start-Einrichtung geben.
	[1] = function(data)
		if type(data.plot) ~= "table" then
			data.plot = {}
		end
		local objects = data.plot.objects
		if type(objects) ~= "table" or next(objects) == nil then
			data.plot.objects = {}
			DataTemplate.ApplyStarterLayout(data)
		end
		return data
	end,

	-- Version 2 -> 3: Kochen, Gäste, Zombies. Herd-Einträge anlegen, Start-Zombies geben.
	[2] = function(data)
		data.stoves = if type(data.stoves) == "table" then data.stoves else {}
		data.zombies = if type(data.zombies) == "table" then data.zombies else {}
		data.fridge = if type(data.fridge) == "table" then data.fridge else {}
		for uid, object in data.plot.objects do
			if type(object) == "table" and type(object.id) == "string" and object.id:sub(1, 6) == "stove_" and not data.stoves[uid] then
				data.stoves[uid] = { pausedTotal = 0, upgrade = 0 }
			end
		end
		if next(data.zombies) == nil then
			DataTemplate.ApplyStarterZombies(data)
		end
		if type(data.tutorial) == "table" and (tonumber(data.tutorial.step) or 0) < 1 then
			data.tutorial.step = 1
		end
		return data
	end,

	-- v3 -> v4: Theken haben Plätze (links/rechts) statt eines einzelnen Gerichts
	[3] = function(data)
		local counters = if type(data.counters) == "table" then data.counters else {}
		local converted = {}
		for uid, counter in counters do
			if type(counter) == "table" then
				if type(counter.slots) == "table" then
					converted[uid] = counter
				elseif type(counter.recipeId) == "string" and (tonumber(counter.portions) or 0) > 0 then
					converted[uid] = { slots = { ["1"] = { recipeId = counter.recipeId, portions = counter.portions } } }
				end
			end
		end
		data.counters = converted
		return data
	end,

	-- v4 -> v5: Sammelwelt – bestehende Spieler bekommen Start-Zutaten und ein Start-Pet
	[4] = function(data)
		DataTemplate.ApplyStarterSim(data)
		return data
	end,
}

function Migrations.Run(data: any, targetVersion: number): any
	local version = tonumber(data.version) or 0

	if version > targetVersion then
		-- Spielstand stammt von einer neueren Spielversion (z. B. nach Rollback) – nicht herabstufen
		warn(("[Migrations] Spielstand-Version %d ist neuer als Server-Version %d"):format(version, targetVersion))
		return data
	end

	while version < targetVersion do
		local step = Steps[version]
		if step then
			data = step(data)
		end
		version += 1
		data.version = version
	end
	return data
end

return Migrations
