-- Kochbuch_Reiter_Anlegen.lua
-- In die Studio-Command-Bar kopieren und Enter drücken – NICHT im Play-Modus (sonst ist danach alles weg).
--
-- 1. Sucht im ganzen Spiel nach allem, was "book" im Namen hat (StringValue, Decal, ImageLabel …),
--    und schreibt auf, wo es liegt und welche Bild-ID drinsteht.
-- 2. Legt in ReplicatedStorage/Assets/UIIcons die 11 StringValues book_Basics … book_Loot an
--    (falls noch nicht da) und übernimmt eine gefundene Bild-ID automatisch.
-- 3. Zeigt am Ende, welche Einträge noch KEINE Bild-ID haben -> dort bei "Value" die ID eintragen.

local KEYS = { "Basics", "Grill", "Fried", "Bakery", "Witch", "Wok", "Smoker", "Ice", "Lab", "Event", "Loot" }

local rs = game:GetService("ReplicatedStorage")
local assets = rs:FindFirstChild("Assets") or Instance.new("Folder")
assets.Name = "Assets"
assets.Parent = rs
local folder = assets:FindFirstChild("UIIcons") or Instance.new("Folder")
folder.Name = "UIIcons"
folder.Parent = assets

local function imageOf(obj: Instance): string?
	if obj:IsA("StringValue") then
		return obj.Value
	elseif obj:IsA("Decal") then
		return obj.Texture
	elseif obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
		return obj.Image
	end
	return nil
end

-- 1. alles mit "book" im Namen finden
local found: { [string]: string } = {}
local roots = { workspace, rs, game:GetService("ServerStorage"), game:GetService("StarterGui"),
	game:GetService("StarterPlayer"), game:GetService("ReplicatedFirst"), game:GetService("Lighting") }
for _, root in roots do
	for _, obj in root:GetDescendants() do
		local lower = string.lower(obj.Name)
		if string.find(lower, "book", 1, true) then
			local image = imageOf(obj)
			print(("[Kochbuch] Gefunden: %s (%s) = '%s'"):format(obj:GetFullName(), obj.ClassName, tostring(image)))
			if image and image ~= "" then
				for _, key in KEYS do
					if string.find(lower, string.lower(key), 1, true) then
						found[key] = image
					end
				end
			end
		end
	end
end

-- 2. Einträge anlegen / ergänzen
local missing = {}
for _, key in KEYS do
	local name = "book_" .. key
	local entry = folder:FindFirstChild(name)
	if entry and not entry:IsA("StringValue") then
		entry = nil
	end
	if not entry then
		local value = Instance.new("StringValue")
		value.Name = name
		value.Parent = folder
		entry = value
	end
	local stringValue = entry :: StringValue
	if stringValue.Value == "" and found[key] then
		stringValue.Value = found[key]
	end
	if stringValue.Value == "" then
		table.insert(missing, name)
	else
		print(("[Kochbuch] OK: %s = %s"):format(name, stringValue.Value))
	end
end

-- 3. Ergebnis
if #missing == 0 then
	print("[Kochbuch] Fertig – alle 11 Reiter haben ein Bild.")
else
	warn(("[Kochbuch] %d Einträge angelegt, aber noch ohne Bild-ID: %s"):format(#missing, table.concat(missing, ", ")))
	warn("[Kochbuch] -> ReplicatedStorage/Assets/UIIcons öffnen, Eintrag anklicken, bei 'Value' die Bild-ID (nur Zahl reicht) eintragen.")
end
