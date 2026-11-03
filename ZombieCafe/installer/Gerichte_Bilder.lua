--[[
	Zombie-Café – Gericht-Bilder eintragen (Befehlsleiste)

	1. Studio: Ansicht -> Asset Manager -> Bilder -> Importieren
	   und alle Gericht-PNGs auf einmal auswählen.
	2. Bei jedem Bild: Rechtsklick -> "Copy ID to Clipboard" und unten hinter den
	   passenden Namen einfügen (nur die Zahl, z. B. 1234567890).
	3. Den GESAMTEN Inhalt dieser Datei in die Befehlsleiste einfügen, Enter.

	Leere Einträge werden übersprungen (das Gericht zeigt dann weiter die Emojis).
	Die Bilder landen in ReplicatedStorage/Assets/Dishes – der Installer überschreibt sie nie.
]]

local ids = {
	mud_bun = "", -- Matschbrötchen
	worm_soup = "", -- Wurmsuppe
	brain_toast = "", -- Glibber-Toast
	eye_omelette = "", -- Mondschein-Omelett
	grave_stew = "", -- Friedhofs-Eintopf
	slow_roast = "", -- Moder-Braten
	night_goulash = "", -- Nachtschicht-Gulasch
	bone_skewer = "", -- Knochenspieß
	finger_sausage = "", -- Grusel-Würstchen
	rib_platter = "", -- Rippchen-Platte
	fried_fingers = "", -- Kürbis-Pommes
	ear_donuts = "", -- Fledermaus-Donuts
	bat_wings = "", -- Fledermaus-Flügel
	maggot_pie = "", -- Gummiwurm-Kuchen
	crypt_casserole = "", -- Gruft-Auflauf
	wedding_cake = "", -- Zombie-Hochzeitstorte
	slime_soup = "", -- Grüne Glibbersuppe
	toxic_brew = "", -- Toxischer Sud
	candy_eyes = "", -- Grusel-Bonbons
	stolen_sushi = "", -- Tentakel-Sushi
	ghost_chili = "", -- Geister-Chili
	royal_brain = "", -- Königlicher Wackelpudding
}

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local assets = ReplicatedStorage:FindFirstChild("Assets")
if not assets then
	assets = Instance.new("Folder")
	assets.Name = "Assets"
	assets.Parent = ReplicatedStorage
end
local dishes = assets:FindFirstChild("Dishes")
if not dishes then
	dishes = Instance.new("Folder")
	dishes.Name = "Dishes"
	dishes.Parent = assets
end

local count = 0
for recipeId, id in pairs(ids) do
	local number = tostring(id):match("%d+")
	if number then
		local value = dishes:FindFirstChild(recipeId)
		if not (value and value:IsA("StringValue")) then
			if value then
				value:Destroy()
			end
			value = Instance.new("StringValue")
			value.Name = recipeId
			value.Parent = dishes
		end
		value.Value = "rbxassetid://" .. number
		count += 1
	end
end
print(("[Gerichte] %d Bilder eingetragen"):format(count))
