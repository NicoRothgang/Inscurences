--!strict
--[[
	ClientMain  (LocalScript)
	Pfad: StarterPlayer/StarterPlayerScripts/ClientMain

	Startpunkt des Clients. Lädt alle Controller in fester Reihenfolge,
	ruft zuerst Init() (falls vorhanden) und dann Start() auf.
]]

local StarterGui = game:GetService("StarterGui")

if not game:IsLoaded() then
	game.Loaded:Wait()
end

-- Nicht benötigte Standard-Oberflächen ausblenden (kein Avatar)
local function disableCoreGui()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.EmotesMenu, false)
end
local ok, err = pcall(disableCoreGui)
if not ok then
	warn("[ClientMain] CoreGui konnte nicht angepasst werden: " .. tostring(err))
end

local Controllers = script.Parent:WaitForChild("Controllers")

-- Reihenfolge = Abhängigkeiten
local ORDER = {
	"DataController",
	"InputController",
	"CameraController",
	"UIController",
	"SelectionController",
	"BuildController",
	"ShopController",
	"NPCController",
	"EffectsController",
	"CookingController",
	"ZombieController",
	"RaidController",
	"ProgressionController",
	"QuestController",
	"SocialController",
	"ExtrasController",
	"SimController",
	"PetController",
	"EggController",
	"MultiplayerController",
	"CrewController",
	"EventController",
}

local loaded: { [string]: any } = {}
for _, name in ORDER do
	loaded[name] = require(Controllers:WaitForChild(name) :: ModuleScript)
end

for _, name in ORDER do
	local controller = loaded[name]
	if controller.Init then
		-- ein fehlerhafter Controller darf die anderen nicht mitreißen
		local ok, err = pcall(controller.Init, controller)
		if not ok then
			warn(("[ClientMain] Fehler in %s:Init – %s"):format(name, tostring(err)))
		end
	end
end

for _, name in ORDER do
	local controller = loaded[name]
	if controller.Start then
		task.spawn(function()
			local ok, err = pcall(controller.Start, controller)
			if not ok then
				warn(("[ClientMain] Fehler in %s:Start – %s"):format(name, tostring(err)))
			end
		end)
	end
end
