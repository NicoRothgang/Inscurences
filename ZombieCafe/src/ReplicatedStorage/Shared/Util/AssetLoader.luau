--!strict
--[[
	AssetLoader  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Util/AssetLoader

	Holt Modelle aus ReplicatedStorage/Assets/<Kategorie>/<Name>.
	Gibt es dort kein Modell, wird der Platzhalter-Builder benutzt.
	-> Du kannst jedes Platzhalter-Modell später austauschen, indem du ein gleichnamiges
	   Model in den passenden Assets-Unterordner legst. Code muss nicht geändert werden.

	Sicherheit: Skripte in geklonten Assets werden entfernt (Schutz vor versteckten Skripten).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AssetLoader = {}

AssetLoader.Categories = { "Plot", "Furniture", "Stoves", "Characters", "Effects", "Decor", "Dishes", "Pets", "Breakables", "UIIcons", "Eggs" }

function AssetLoader.Find(category: string, name: string): Instance?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild(category)
	return folder and folder:FindFirstChild(name) or nil
end

local function stripScripts(root: Instance)
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BaseScript") or descendant:IsA("ModuleScript") then
			warn(("[AssetLoader] Skript '%s' aus Asset '%s' entfernt"):format(descendant:GetFullName(), root.Name))
			descendant:Destroy()
		end
	end
end

-- Klont das Asset oder baut den Platzhalter
function AssetLoader.CloneOr(category: string, name: string, builder: () -> Model): Model
	local template = AssetLoader.Find(category, name)
	if template and template:IsA("Model") then
		local clone = template:Clone()
		stripScripts(clone)
		-- Fehlt der PrimaryPart, richtet ModelFactory das Modell automatisch ein
		return clone
	end
	return builder()
end

return AssetLoader
