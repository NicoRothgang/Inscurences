-- Licht_Suchen.lua
-- Findet alle Lichter und leuchtenden Teile im Spiel und zeigt, wo sie hängen.
-- WICHTIG: nur während "Play" sinnvoll (die meisten Lichter entstehen erst beim Spielen).
-- 1. Play starten   2. Reiter "Test" -> Knopf "Client/Server" so, dass "Client" aktiv ist
-- 3. Skript in die Command Bar, Enter   4. Ausgabe an Claude schicken

local count = 0
for _, item in workspace:GetDescendants() do
	if item:IsA("PointLight") or item:IsA("SurfaceLight") or item:IsA("SpotLight") then
		local holder = item.Parent
		local position = if holder and holder:IsA("Attachment") then holder.WorldPosition
			elseif holder and holder:IsA("BasePart") then holder.Position
			else nil
		if item.Enabled and item.Brightness > 0 then
			count += 1
			print(("[Licht] %s  |  Helligkeit %.1f  Reichweite %.0f  |  Position %s"):format(
				item:GetFullName(),
				item.Brightness,
				item.Range,
				if position then ("%.0f, %.0f, %.0f"):format(position.X, position.Y, position.Z) else "?"
			))
		end
	elseif (item:IsA("ParticleEmitter") and item.Enabled) or item:IsA("Sparkles") or item:IsA("Fire") or (item:IsA("Beam") and item.Enabled) then
		count += 1
		local holder = item.Parent
		local position = if holder and holder:IsA("Attachment") then holder.WorldPosition
			elseif holder and holder:IsA("BasePart") then holder.Position
			else nil
		print(("[Effekt] %s (%s)  |  Position %s"):format(
			item:GetFullName(),
			item.ClassName,
			if position then ("%.0f, %.0f, %.0f"):format(position.X, position.Y, position.Z) else "?"
		))
	elseif item:IsA("BasePart") and item.Material == Enum.Material.Neon and item.Transparency < 1 then
		count += 1
		print(("[Neon] %s  |  Position %.0f, %.0f, %.0f"):format(item:GetFullName(), item.Position.X, item.Position.Y, item.Position.Z))
	end
end
print(("[Licht] %d Lichter/leuchtende Teile gefunden"):format(count))
