--!strict
--[[
	Music  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Music

	Hintergrundmusik. Tracks als "rbxassetid://<Id>" eintragen – z. B. lizenzfreie Musik aus dem
	Creator Store (Toolbox -> Audio -> Musik, die von Roblox selbst hochgeladen wurde, darf jedes
	Spiel benutzen). Leer = keine Musik. Die Tracks laufen nacheinander in Schleife.
	Spieler können die Musik oben links mit 🔊/🔇 ausschalten.
]]

local Music = {}

Music.Tracks = {
	-- "rbxassetid://1234567890",
} :: { string }

Music.Volume = 0.25

return Music
