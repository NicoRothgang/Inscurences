--[[
	Zombie-Café – eigenes Modell einbauen (Befehlsleiste)

	Macht aus einem importierten Modell (z. B. von Meshy) ein spielfertiges Objekt:
	  - richtige Größe (passt aufs Grid-Feld, Höhe begrenzt)
	  - unsichtbare Grundplatte "Base" als PrimaryPart (wie es das Spiel braucht)
	  - alles verankert, Skripte entfernt
	  - Kopie landet in ReplicatedStorage/Assets/Furniture/<NAME>

	So geht's:
	  1. Modell in den Workspace importieren (z. B. "Herd1")
	  2. Unten die Einstellungen anpassen
	  3. GESAMTEN Inhalt in die Befehlsleiste einfügen, Enter
	  4. Play drücken und den Herd im Spiel ansehen
	  Zeigt die Vorderseite in die falsche Richtung: DREHEN ändern (90, 180 oder 270) und nochmal ausführen.
	  Das Original im Workspace bleibt unverändert – zum Schluss im Workspace löschen.
]]

-------------------------------------------------------------------- Einstellungen
local QUELLE = "Herd1" -- Name des importierten Modells im Workspace
local NAME = "stove_basic" -- "stove_basic" = nur der Rostige Herd, "Stove_Basic" = alle normalen Herde
local FELDER_X = 1 -- Breite in Feldern (Grill, Eis-Sarg, Labor: 2)
local FELDER_Z = 1 -- Tiefe in Feldern
local MAX_HOEHE = 4.5 -- maximale Höhe in Studs (Figuren sind ca. 5 hoch)
local DREHEN = 0 -- 0, 90, 180 oder 270: falls die Vorderseite falsch herum steht
--------------------------------------------------------------------

local CELL = 4
local source = workspace:FindFirstChild(QUELLE)
assert(source and source:IsA("Model"), ("[Modell] '%s' nicht im Workspace gefunden (muss ein Model sein)"):format(QUELLE))

local model = source:Clone()
model.Name = NAME

-- Skripte entfernen, alles verankern
for _, descendant in model:GetDescendants() do
	if descendant:IsA("BaseScript") or descendant:IsA("ModuleScript") then
		descendant:Destroy()
	elseif descendant:IsA("BasePart") then
		descendant.Anchored = true
	end
end
-- alte Grundplatte (bei erneutem Ausführen) entfernen
local oldBase = model:FindFirstChild("Base")
if oldBase and oldBase:IsA("BasePart") and oldBase.Transparency >= 1 then
	oldBase:Destroy()
end
model.PrimaryPart = nil

-- Drehpunkt an Welt-Achsen ausrichten, dann drehen
model.WorldPivot = CFrame.new(model:GetPivot().Position)
model:PivotTo(model:GetPivot() * CFrame.Angles(0, math.rad(DREHEN), 0))
model.WorldPivot = CFrame.new(model:GetPivot().Position)

-- Skalieren: passt in die Grundfläche (mit etwas Rand) und ist nicht zu hoch
local _, size = model:GetBoundingBox()
local maxWidth = FELDER_X * CELL - 0.4
local maxDepth = FELDER_Z * CELL - 0.4
local factor = math.min(maxWidth / size.X, maxDepth / size.Z, MAX_HOEHE / size.Y)
model:ScaleTo(model:GetScale() * factor)

-- Grundplatte unter die Mitte des Modells legen
local boxCFrame, boxSize = model:GetBoundingBox()
local bottom = boxCFrame.Position.Y - boxSize.Y / 2
local base = Instance.new("Part")
base.Name = "Base"
base.Size = Vector3.new(FELDER_X * CELL - 0.2, 0.2, FELDER_Z * CELL - 0.2)
base.CFrame = CFrame.new(boxCFrame.Position.X, bottom + 0.1, boxCFrame.Position.Z)
base.Transparency = 1
base.CanCollide = false
base.Anchored = true
base.Parent = model
model.PrimaryPart = base

-- In den Assets-Ordner legen (vorherige Version ersetzen)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local assets = ReplicatedStorage:FindFirstChild("Assets") or Instance.new("Folder")
assets.Name = "Assets"
assets.Parent = ReplicatedStorage
local folder = assets:FindFirstChild("Furniture") or Instance.new("Folder")
folder.Name = "Furniture"
folder.Parent = assets
local old = folder:FindFirstChild(NAME)
if old then
	old:Destroy()
end
model:PivotTo(CFrame.new(0, 0.1, 0))
model.Parent = folder

local _, finalSize = model:GetBoundingBox()
print(("[Modell] '%s' eingebaut: %.1f breit × %.1f hoch × %.1f tief (Faktor %.3f). Jetzt Play drücken!"):format(
	NAME,
	finalSize.X,
	finalSize.Y,
	finalSize.Z,
	factor
))
