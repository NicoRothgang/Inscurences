-- Fehlende_Modelle.lua
-- In die Studio-Command-Bar kopieren und Enter drücken (geht auch im Play-Modus).
-- Zeigt, welche Zutaten-Modelle (Assets/Breakables), Pets (Assets/Pets) und Eier (Assets/Eggs)
-- noch fehlen – sortiert nach Gebiet. Liegt ein Modell mit fast richtigem Namen da
-- (andere Groß-/Kleinschreibung, Leerzeichen, deutscher Name), steht dabei, wie es umbenannt werden muss.

local Configs = game.ReplicatedStorage.Shared.Configs
local Ingredients = require(Configs.Ingredients)
local Pets = require(Configs.Pets)
local assets = game.ReplicatedStorage:FindFirstChild("Assets")

local function folderOf(name: string): Instance?
	return assets and assets:FindFirstChild(name)
end

local function simplify(text: string): string
	return (string.gsub(string.lower(text), "[%s_%-]", ""))
end

-- sucht ein Modell mit ähnlichem Namen (falsch geschrieben / deutscher Name)
local function lookalike(folder: Instance?, id: string, germanName: string?): string?
	if not folder then
		return nil
	end
	for _, child in folder:GetChildren() do
		local simple = simplify(child.Name)
		if child.Name ~= id and (simple == simplify(id) or (germanName and simple == simplify(germanName))) then
			return child.Name
		end
	end
	return nil
end

local total = 0
local function report(folderName: string, id: string, germanName: string, where: string)
	local folder = folderOf(folderName)
	if folder and folder:FindFirstChild(id) then
		return
	end
	total += 1
	local hint = lookalike(folder, id, germanName)
	if hint then
		warn(("[%s] %s (%s) – liegt als '%s' da -> umbenennen in '%s'"):format(where, id, germanName, hint, id))
	else
		print(("[%s] FEHLT: %s  (%s)  -> Assets/%s/%s"):format(where, germanName, id, folderName, id))
	end
end

print("===== Zutaten (Assets/Breakables) =====")
local byArea: { [string]: { string } } = {}
for id, info in Ingredients.List do
	local area = info.area or "?"
	byArea[area] = byArea[area] or {}
	table.insert(byArea[area], id)
end
for area, ids in byArea do
	table.sort(ids)
	for _, id in ids do
		report("Breakables", id, Ingredients.List[id].name, "Zutat " .. area)
	end
end

print("===== Pets (Assets/Pets) =====")
local petIds = {}
for id in Pets.List do
	table.insert(petIds, id)
end
table.sort(petIds)
for _, id in petIds do
	local pet = Pets.List[id]
	report("Pets", id, pet.name, "Pet " .. tostring(pet.rarity))
end

if Pets.Eggs then
	print("===== Eier (Assets/Eggs) =====")
	for id, egg in Pets.Eggs do
		report("Eggs", id, egg.name or id, "Ei")
	end
end

print(("===== Fertig: %d Modelle fehlen (große Haufen '<id>_big' sind freiwillig) ====="):format(total))
