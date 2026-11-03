--!strict
--[[
	GameEvents  (ModuleScript)
	Pfad: ServerScriptService/Services/GameEvents

	Kleiner Ereignis-Verteiler für Aufträge, Erfolge und Sammelbuch.
	Andere Services melden hier, was passiert ist – sie müssen QuestService nicht kennen.

	GameEvents.Fire(player, event, amount?, info?)
	  event: "cook" (info.recipeId) | "serve" | "wish" | "vip" | "infect" (info.profession)
	         | "raidWin" | "buyItem" (info.itemId) | "upgradeRecipe" | "earn" (amount = Cash)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Shared.Util.Signal)

local GameEvents = {}

-- (player, event, amount, info)
GameEvents.Fired = Signal.new()

function GameEvents.Fire(player: Player, event: string, amount: number?, info: { [string]: any }?)
	GameEvents.Fired:Fire(player, event, amount or 1, info or {})
end

return GameEvents
