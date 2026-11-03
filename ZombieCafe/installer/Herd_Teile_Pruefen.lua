-- Herd_Teile_Pruefen.lua
-- In die Studio-Command-Bar kopieren und Enter drücken.
-- Zeigt für jedes eigene Herd-Modell in ReplicatedStorage/Assets/Furniture, welche Teile das
-- Spiel beim Kochen animiert (und welche nicht). So siehst du sofort, ob ein Name nicht passt –
-- z. B. wenn ein Teil nach dem Import "Cube.003" heißt statt "Korb".

local RULES = {
	{ "Tür (schwingt auf)", { "door", "klappe", "tuer", "tür", "Tür" } },
	{ "Korb (taucht ein)", { "korb", "basket" } },
	{ "Pfanne (wird geworfen)", { "pfanne", "wok" } },
	{ "Suppe (blubbert)", { "suppe", "trank", "brühe", "bruehe", "schleim", "liquid", "sauce", "soße", "sosse" } },
	{ "Schornstein (qualmt)", { "schornstein", "kamin", "chimney", "rohr" } },
	{ "Öl (blubbert)", { "oel", "öl", "Öl", "oil", "fett" } },
	{ "Knopf (dreht)", { "knob", "knopf", "regler", "dial", "drehknopf" } },
	{ "Fenster/Glut (glüht)", { "window", "fenster", "glut", "kohle", "coals" } },
	{ "Platte (glüht + Flamme)", { "burner", "platte", "flamme", "flame", "kochfeld" } },
}

local function namesOf(part: Instance, model: Instance): string
	local names = {}
	local current: Instance? = part
	while current and current ~= model do
		table.insert(names, current.Name)
		current = current.Parent
	end
	return table.concat(names, " < ")
end

local function effectOf(part: Instance, model: Instance): string?
	local current: Instance? = part
	while current and current ~= model do
		local lower = string.lower(current.Name)
		for _, rule in RULES do
			for _, word in rule[2] do
				if string.find(lower, word, 1, true) then
					return rule[1]
				end
			end
		end
		current = current.Parent
	end
	return nil
end

local folder = game.ReplicatedStorage:FindFirstChild("Assets") and game.ReplicatedStorage.Assets:FindFirstChild("Furniture")
if not folder then
	warn("[Herd-Check] ReplicatedStorage/Assets/Furniture fehlt")
	return
end
for _, model in folder:GetChildren() do
	local lowerName = string.lower(model.Name)
	if string.find(lowerName, "stove", 1, true) then
		print(("===== %s ====="):format(model.Name))
		local found = 0
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				local effect = effectOf(part, model)
				if effect then
					found += 1
					print(("  ✔ %-30s -> %s"):format(namesOf(part, model), effect))
				else
					print(("    %-30s (bewegt sich nicht, nur Wackeln)"):format(namesOf(part, model)))
				end
			end
		end
		if found == 0 then
			warn(("  %s: KEIN Teil wird erkannt – Namen prüfen (siehe Herde_Teile_Benennen.md)"):format(model.Name))
		end
	end
end
