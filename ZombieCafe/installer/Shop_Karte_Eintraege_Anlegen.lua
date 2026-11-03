-- Shop_Karte_Eintraege_Anlegen.lua
-- In die Studio-Command-Bar kopieren und Enter drücken (NICHT im Play-Modus).
-- Legt in ReplicatedStorage/Assets/UIIcons leere StringValues für die Robux-Shop-Bilder,
-- die Konkurrenz-Lokale und den Kartenhintergrund an. Danach bei "Value" nur noch die Bild-ID eintragen.
-- Leere Einträge stören nicht: dann bleibt das Emoji bzw. die gemalte Wiese.

local KEYS = {
	"store_doubleCash", "store_fastCook", "store_extraSlots", "store_vipZombie",
	"store_toxinSmall", "store_toxinMedium", "store_toxinLarge", "store_cashCase",
	"store_boostIngredients", "store_boostCash", "store_boostLuck",
	"raid_fries", "raid_cakes", "raid_sushi", "raid_ranch", "raid_gourmet", "raid_castle",
	"mapBackground",
}

local rs = game:GetService("ReplicatedStorage")
local assets = rs:FindFirstChild("Assets") or Instance.new("Folder")
assets.Name = "Assets"
assets.Parent = rs
local folder = assets:FindFirstChild("UIIcons") or Instance.new("Folder")
folder.Name = "UIIcons"
folder.Parent = assets

local created = 0
for _, key in KEYS do
	if not folder:FindFirstChild(key) then
		local value = Instance.new("StringValue")
		value.Name = key
		value.Parent = folder
		created += 1
	end
end
print(("[Bilder] %d Einträge angelegt in Assets/UIIcons – jetzt die Bild-IDs eintragen"):format(created))
