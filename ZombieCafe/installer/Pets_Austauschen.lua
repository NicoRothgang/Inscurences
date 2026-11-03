-- Pets_Austauschen.lua
-- In die Studio-Command-Bar kopieren und Enter drücken.
--
-- Vorher: die neuen (verkleinerten) Pets mit "Import 3D" importieren. Sie liegen dann im
-- Workspace und heißen wie ihre Datei (z. B. "mud_blob").
--
-- Das Skript sucht für jedes Model im Workspace das gleichnamige alte Pet in
-- ReplicatedStorage/Assets/Pets, überträgt Farbe, Material und Texturen Teil für Teil
-- (gleiche Teil-Namen), schiebt das alte Pet als Sicherung nach ServerStorage/AltePets
-- und legt das neue an seine Stelle.

local assets = game:GetService("ReplicatedStorage"):WaitForChild("Assets"):WaitForChild("Pets")
local storage = game:GetService("ServerStorage")
local backup = storage:FindFirstChild("AltePets") or Instance.new("Folder")
backup.Name = "AltePets"
backup.Parent = storage

local replaced, missingParts = 0, 0
for _, new in workspace:GetChildren() do
	local old = assets:FindFirstChild(new.Name)
	if new:IsA("Model") and old then
		local oldParts = {}
		for _, part in old:GetDescendants() do
			if part:IsA("BasePart") then
				oldParts[part.Name] = part
			end
		end
		for _, part in new:GetDescendants() do
			if part:IsA("BasePart") then
				local source = oldParts[part.Name]
				if source then
					part.Color = source.Color
					part.Material = source.Material
					part.Transparency = source.Transparency
					part.Reflectance = source.Reflectance
					for _, child in source:GetChildren() do
						if child:IsA("SurfaceAppearance") and not part:FindFirstChildOfClass("SurfaceAppearance") then
							child:Clone().Parent = part
						end
					end
				else
					missingParts += 1
					warn(("[Pets] %s: Teil '%s' gibt es im alten Modell nicht – bitte von Hand einfärben"):format(new.Name, part.Name))
				end
				if part:IsA("MeshPart") then
					part.RenderFidelity = Enum.RenderFidelity.Precise
				end
			end
		end
		local oldBackup = backup:FindFirstChild(old.Name)
		if oldBackup then
			oldBackup:Destroy()
		end
		old.Parent = backup
		new.Parent = assets
		replaced += 1
	end
end
print(("[Pets] %d Pets ausgetauscht, %d Teile ohne passende Farbe (siehe Warnungen)."):format(replaced, missingParts))
