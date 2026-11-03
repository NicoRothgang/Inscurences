-- Gerichte_Eintraege_Anlegen.lua
-- In die Studio-Command-Bar kopieren und Enter drücken (nicht im Play-Modus).
-- Legt in ReplicatedStorage/Assets/Dishes für jedes Gericht einen leeren StringValue
-- mit dem richtigen Namen (id) an. Danach bei "Value" nur noch die Bild-ID eintragen.
-- Leere Einträge stören nicht: Das Gericht zeigt dann weiter seine Emojis.

local Recipes = require(game.ReplicatedStorage.Shared.Configs.Recipes)
local assets = game.ReplicatedStorage.Assets
local folder = assets:FindFirstChild("Dishes") or Instance.new("Folder")
folder.Name = "Dishes"
folder.Parent = assets
local created = 0
for id in Recipes.List do
	if not folder:FindFirstChild(id) then
		local value = Instance.new("StringValue")
		value.Name = id
		value.Parent = folder
		created += 1
	end
end
print(("[Gerichte] %d Einträge angelegt (Assets/Dishes)"):format(created))
