--!strict
--[[
	Sounds  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Sounds

	Alle Sound-Effekte an einer Stelle. Voreingestellt sind Sounds, die in jedem Roblox-Client
	mitgeliefert werden (rbxasset://). Eigene Sounds: einfach durch "rbxassetid://<Id>" ersetzen.
	Fehlt ein Sound, passiert nichts (kein Fehler).
]]

local Sounds = {
	Click = { id = "rbxasset://sounds/button.wav", volume = 0.4 },
	Cash = { id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.35 },
	Collect = { id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.5, pitch = 1.3 },
	Cook = { id = "rbxasset://sounds/swoosh.wav", volume = 0.5 },
	Burnt = { id = "rbxasset://sounds/uuhhh.mp3", volume = 0.3, pitch = 0.7 },
	Infect = { id = "rbxasset://sounds/swoosh.wav", volume = 0.7, pitch = 0.6 },
	Groan = { id = "rbxasset://sounds/uuhhh.mp3", volume = 0.4, pitch = 0.55 },
	Hit = { id = "rbxasset://sounds/clickfast.wav", volume = 0.6 },
	LevelUp = { id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.6, pitch = 0.8 },
	Error = { id = "rbxasset://sounds/clickfast.wav", volume = 0.4, pitch = 0.6 },
} :: { [string]: { id: string, volume: number, pitch: number? } }

return Sounds
