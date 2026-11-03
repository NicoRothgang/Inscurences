--!strict
--[[
	Request  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/UI/Request

	Ruft eine RemoteFunction auf (Antwortformat ok, text, extra) und zeigt auf Wunsch
	den Text als Hinweis an. Verhindert Doppelklicks pro Remote.

	local ok, text, extra = Request.Call("StartCooking", uid, recipeId)
	Request.Toast("CollectDish", uid)   -- zeigt Erfolg/Fehler automatisch
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net") :: ModuleScript)
local UIController = require(script.Parent.Parent:WaitForChild("UIController") :: ModuleScript)

local Request = {}

local busy: { [string]: boolean } = {}

function Request.Call(remoteName: string, ...: any): (boolean, string?, any)
	if busy[remoteName] then
		return false, nil, nil
	end
	busy[remoteName] = true
	local args = table.pack(...)
	local ok, success, message, extra = pcall(function()
		return Net.Function(remoteName):InvokeServer(table.unpack(args, 1, args.n))
	end)
	busy[remoteName] = nil
	if not ok then
		return false, "Verbindungsfehler – bitte erneut versuchen", nil
	end
	return success == true, if type(message) == "string" then message else nil, extra
end

function Request.Toast(remoteName: string, ...: any): (boolean, any)
	local ok, message, extra = Request.Call(remoteName, ...)
	if message then
		UIController:ShowToast(message, if ok then "success" else "error")
	end
	return ok, extra
end

return Request
