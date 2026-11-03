-- Kuerbis_Gerichte_Eintraege.lua
-- In die Studio-Command-Bar kopieren und Enter drücken (nicht im Play-Modus).
-- Legt in ReplicatedStorage/Assets/Dishes die StringValues für die 8 Kürbis-Gerichte an.
--
-- So geht's:
--   1. Die 8 PNGs hochladen (Toolbox -> Meine Bilder/Decals oder Asset Manager -> Bilder).
--   2. Unten bei jedem Gericht die Zahl der Bild-ID zwischen die Anführungszeichen schreiben,
--      z. B. ev_muffins = "1234567890",
--      (nur die Zahl reicht – "rbxassetid://" wird automatisch davor gesetzt).
--   3. Skript in die Command Bar, Enter.
-- Leer gelassene Einträge werden trotzdem angelegt (ohne Bild), dann kannst du die ID
-- später direkt beim StringValue unter "Value" eintragen.

local IDS = {
	ev_muffins = "", -- Kürbis-Muffins
	ev_bread = "", -- Kürbis-Gruselbrot
	ev_fries = "", -- Kürbis-Pommes
	ev_donuts = "", -- Kürbis-Krapfen
	ev_soup = "", -- Kürbis-Cremesuppe
	ev_potion = "", -- Kürbis-Hexentrank
	ev_skewers = "", -- Kürbis-Spieße
	ev_sundae = "", -- Kürbis-Eisbecher
}

local assets = game.ReplicatedStorage:FindFirstChild("Assets") or Instance.new("Folder")
assets.Name = "Assets"
assets.Parent = game.ReplicatedStorage
local folder = assets:FindFirstChild("Dishes") or Instance.new("Folder")
folder.Name = "Dishes"
folder.Parent = assets

local filled, empty = 0, 0
for id, raw in IDS do
	local value = folder:FindFirstChild(id)
	if value and not value:IsA("StringValue") then
		value:Destroy()
		value = nil
	end
	if not value then
		value = Instance.new("StringValue")
		value.Name = id
		value.Parent = folder
	end
	local number = string.match(raw, "%d+")
	if number then
		value.Value = "rbxassetid://" .. number
		filled += 1
	elseif value.Value == "" then
		empty += 1
	end
end
print(("[Kürbis-Gerichte] fertig: %d mit Bild, %d noch ohne Bild-ID (Assets/Dishes)"):format(filled, empty))
