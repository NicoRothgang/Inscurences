--[[
	Zombie-Café – Installer Teil 8 von 17
	Erzeugt von tools/build_installer.py – nicht von Hand bearbeiten.

	So geht's:
	  1. Roblox Studio: Reiter "Ansicht" (View) -> "Befehlsleiste" (Command Bar) einblenden
	  2. Den GESAMTEN Inhalt dieser Datei in die Befehlsleiste einfügen und Enter drücken
	  3. Im Output erscheint "[Installer] Teil 8/17 fertig"
	  4. Mit dem nächsten Teil weitermachen (Reihenfolge ist egal, aber alle Teile ausführen)

	Bestehende Skripte gleichen Namens werden ÜBERSCHRIEBEN.
	Enthaltene Skripte: SimDecor
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")
local _, recording = pcall(function()
	return ChangeHistoryService:TryBeginRecording("ZombieCafe Installer Teil 8")
end)
local installed = 0
local failed = 0

local function ensureFolder(parent, name)
	local child = parent:FindFirstChild(name)
	if not child then
		child = Instance.new("Folder")
		child.Name = name
		child.Parent = parent
	end
	return child
end

local function install(serviceName, folders, name, className, source)
	local parent = game:GetService(serviceName)
	for _, folderName in ipairs(folders) do
		parent = ensureFolder(parent, folderName)
	end
	local scriptObject = parent:FindFirstChild(name)
	if scriptObject and scriptObject.ClassName ~= className then
		scriptObject:Destroy()
		scriptObject = nil
	end
	if not scriptObject then
		scriptObject = Instance.new(className)
		scriptObject.Name = name
		scriptObject.Parent = parent
	end
	local ok = pcall(function()
		scriptObject.Source = source
	end)
	if not ok then
		-- Bei aktivem "Collaborative Editing" muss der Quelltext so gesetzt werden
		ok = pcall(function()
			ScriptEditorService:UpdateSourceAsync(scriptObject, function()
				return source
			end)
		end)
	end
	if ok then
		installed += 1
	else
		failed += 1
		warn("[Installer] Konnte " .. scriptObject:GetFullName() .. " nicht schreiben")
	end
end

install("ServerScriptService", {"Services"}, "SimDecor", "ModuleScript", [=[
--!strict
--[[
	SimDecor  (ModuleScript)
	Pfad: ServerScriptService/Services/SimDecor

	Bausteine für die Sammelwelt (alles eckig, Low-Poly) und die Themen der Gebiete:
	  Themes[gebiet] = { border = Art des Rands, front = Dinge vor dem Rand, decor = Deko im Gebiet }
	Rand-Arten: mountain, earthwall, stonewall, corn, forest, reeds, houses, cliff, ice, crater,
	            pipes, crystalwall, clouds
	Wird nur von SimWorldService benutzt (kein eigener Service).
	Eigenes Aussehen für ein Gebiet: Eintrag in THEMES ändern, z. B. border = "ice".
]]

local SimDecor = {}

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	if props.Shape then
		p.Shape = props.Shape
	end
	local parent = props.Parent
	for key, value in props do
		if key ~= "Parent" and key ~= "Shape" then
			(p :: any)[key] = value
		end
	end
	if parent then
		p.Parent = parent
	end
	return p
end

-- Low-Poly: leicht gedrehte Blöcke wirken wie facettierte Felsen
local function lowPolyAngles(random: Random, tilt: number): CFrame
	return CFrame.Angles(math.rad(random:NextNumber(-tilt, tilt)), math.rad(random:NextNumber(0, 90)), math.rad(random:NextNumber(-tilt, tilt)))
end

local function rock(parent: Instance, position: Vector3, size: number, color: Color3, random: Random)
	part({
		Name = "Rock",
		Size = Vector3.new(size, size * 0.75, size * random:NextNumber(0.8, 1.1)),
		CFrame = CFrame.new(position + Vector3.new(0, size * 0.2, 0)) * lowPolyAngles(random, 20),
		Color = color,
		Parent = parent,
	})
end

-- Berg aus drei gedrehten Blöcken: breiter Fuß, schmalerer Mittelteil, spitze helle Kuppe
local function mountain(parent: Instance, base: Vector3, height: number, width: number, color: Color3, cap: Color3, random: Random)
	part({
		Name = "Mountain",
		Size = Vector3.new(width, height * 0.6, width * random:NextNumber(0.8, 1)),
		CFrame = CFrame.new(base + Vector3.new(0, height * 0.25, 0)) * lowPolyAngles(random, 6),
		Color = color,
		Parent = parent,
	})
	part({
		Name = "Mountain",
		Size = Vector3.new(width * 0.62, height * 0.45, width * 0.62),
		CFrame = CFrame.new(base + Vector3.new(random:NextNumber(-1.5, 1.5), height * 0.6, random:NextNumber(-1.5, 1.5))) * lowPolyAngles(random, 8),
		Color = color:Lerp(cap, 0.25),
		Parent = parent,
	})
	local peak = width * 0.42
	part({
		Name = "Peak",
		Size = Vector3.new(peak, peak, peak),
		CFrame = CFrame.new(base + Vector3.new(random:NextNumber(-1.5, 1.5), height * 0.82, random:NextNumber(-1.5, 1.5)))
			* CFrame.Angles(math.rad(45), math.rad(random:NextNumber(0, 90)), math.rad(35)),
		Color = cap,
		Parent = parent,
	})
end

local BARK = Color3.fromRGB(58, 48, 46)

-- Kahler, knorriger Baum: eckiger Stamm, eckige Äste
local function deadTree(parent: Instance, position: Vector3, size: number, random: Random)
	local height = size * 0.9
	local base = CFrame.new(position) * CFrame.Angles(math.rad(random:NextNumber(-6, 6)), math.rad(random:NextNumber(0, 360)), math.rad(random:NextNumber(-6, 6)))
	part({
		Name = "Trunk",
		Size = Vector3.new(size * 0.16, height, size * 0.16),
		CFrame = base * CFrame.new(0, height / 2, 0),
		Color = BARK,
		Parent = parent,
	})
	for i = 1, 3 do
		local length = size * (0.35 + (i % 2) * 0.12)
		part({
			Name = "Branch",
			Size = Vector3.new(size * 0.08, length, size * 0.08),
			CFrame = base
				* CFrame.new(0, height * (0.5 + i * 0.12), 0)
				* CFrame.Angles(0, math.rad(i * 120 + random:NextNumber(-20, 20)), 0)
				* CFrame.Angles(0, 0, math.rad(48))
				* CFrame.new(0, length / 2, 0),
			Color = BARK,
			Parent = parent,
		})
	end
end

-- Dunkle Tanne aus gestuften, gegeneinander gedrehten Blöcken
local function pineTree(parent: Instance, position: Vector3, size: number, color: Color3, random: Random)
	local trunkHeight = size * 0.3
	part({
		Name = "Trunk",
		Size = Vector3.new(size * 0.13, trunkHeight, size * 0.13),
		CFrame = CFrame.new(position + Vector3.new(0, trunkHeight / 2, 0)),
		Color = BARK,
		Parent = parent,
	})
	local y = trunkHeight * 0.8
	local yaw = random:NextNumber(0, 90)
	for tier = 1, 3 do
		local width = size * (0.72 - tier * 0.16)
		local height = size * 0.26
		part({
			Name = "Needles",
			Size = Vector3.new(width, height, width),
			CFrame = CFrame.new(position + Vector3.new(0, y + height / 2, 0)) * CFrame.Angles(0, math.rad(yaw + tier * 30), 0),
			Color = color:Lerp(Color3.new(1, 1, 1), (tier - 1) * 0.06),
			Parent = parent,
		})
		y += height * 0.72
	end
end

local function tree(parent: Instance, position: Vector3, size: number, color: Color3, random: Random)
	if random:NextNumber() < 0.55 then
		pineTree(parent, position, size, color, random)
	else
		deadTree(parent, position, size * 0.9, random)
	end
end

-- Kleiner eckiger Busch
local function bush(parent: Instance, position: Vector3, color: Color3, random: Random)
	for _ = 1, 2 do
		local size = random:NextNumber(2.2, 3.6)
		part({
			Name = "Bush",
			Size = Vector3.new(size, size * 0.8, size),
			CFrame = CFrame.new(position + Vector3.new(random:NextNumber(-1.2, 1.2), size * 0.3, random:NextNumber(-1.2, 1.2))) * lowPolyAngles(random, 15),
			Color = color:Lerp(Color3.new(0, 0, 0), random:NextNumber(0, 0.2)),
			CanQuery = false,
			Parent = parent,
		})
	end
end

-- Leuchtpilz (eckiger Stiel, eckiger leuchtender Hut)
local function mushroom(parent: Instance, position: Vector3, glow: Color3, random: Random)
	local height = random:NextNumber(1.2, 2.2)
	part({
		Name = "MushroomStem",
		Size = Vector3.new(0.5, height, 0.5),
		CFrame = CFrame.new(position + Vector3.new(0, height / 2, 0)),
		Color = Color3.fromRGB(200, 195, 185),
		CanCollide = false,
		CanQuery = false,
		Parent = parent,
	})
	part({
		Name = "MushroomCap",
		Size = Vector3.new(1.6, 0.6, 1.6),
		CFrame = CFrame.new(position + Vector3.new(0, height + 0.2, 0)) * CFrame.Angles(0, math.rad(random:NextNumber(0, 90)), 0),
		Color = glow,
		Material = Enum.Material.Neon,
		CanCollide = false,
		CanQuery = false,
		Parent = parent,
	})
end

-- Schiefer Grabstein
local function tombstone(parent: Instance, position: Vector3, random: Random)
	local height = random:NextNumber(3, 5)
	part({
		Name = "Tombstone",
		Size = Vector3.new(2.6, height, 0.8),
		CFrame = CFrame.new(position + Vector3.new(0, height / 2 - 0.3, 0))
			* CFrame.Angles(math.rad(random:NextNumber(-12, 12)), math.rad(random:NextNumber(0, 360)), math.rad(random:NextNumber(-10, 10))),
		Color = Color3.fromRGB(120, 120, 130):Lerp(Color3.fromRGB(80, 90, 80), random:NextNumber(0, 0.5)),
		CanQuery = false,
		Parent = parent,
	})
end

-- Laterne mit warmem bzw. giftigem Licht
local function lantern(parent: Instance, position: Vector3, glow: Color3)
	part({
		Name = "LanternPost",
		Size = Vector3.new(0.6, 7, 0.6),
		CFrame = CFrame.new(position + Vector3.new(0, 3.5, 0)),
		Color = Color3.fromRGB(40, 36, 40),
		CanQuery = false,
		Parent = parent,
	})
	local lamp = part({
		Name = "Lamp",
		Size = Vector3.new(1.4, 1.6, 1.4),
		CFrame = CFrame.new(position + Vector3.new(0, 7.6, 0)) * CFrame.Angles(0, math.rad(45), 0),
		Color = glow,
		Material = Enum.Material.Neon,
		CanCollide = false,
		CanQuery = false,
		Parent = parent,
	})
	local light = Instance.new("PointLight")
	light.Color = glow
	light.Range = 22
	light.Brightness = 1.6
	light.Shadows = false
	light.Parent = lamp
end

local function mountainColors(base: Color3): (Color3, Color3)
	return base:Lerp(Color3.fromRGB(30, 28, 34), 0.5), base:Lerp(Color3.fromRGB(150, 145, 160), 0.5)
end


---------------------------------------------------------------------
-- Weitere Bausteine (alles eckig, Low-Poly)
---------------------------------------------------------------------
local function wedge(props: { [string]: any }): WedgePart
	local w = Instance.new("WedgePart")
	w.Anchored = true
	w.Material = Enum.Material.SmoothPlastic
	local parent = props.Parent
	for key, value in props do
		if key ~= "Parent" then
			(w :: any)[key] = value
		end
	end
	w.Parent = parent
	return w
end

-- stehender Zylinder (Fass, Tank, Baumstumpf)
local function cylinder(parent: Instance, position: Vector3, height: number, diameter: number, color: Color3, material: Enum.Material?): Part
	return part({
		Name = "Cylinder",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, diameter, diameter),
		CFrame = CFrame.new(position + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		Parent = parent,
	})
end

local function neon(props: { [string]: any }): Part
	props.Material = Enum.Material.Neon
	props.CanCollide = false
	props.CanQuery = false
	return part(props)
end

local function iceSpike(parent: Instance, position: Vector3, height: number, random: Random)
	local thick = math.max(1.2, height * 0.14)
	part({
		Name = "IceSpike",
		Size = Vector3.new(thick, height, thick),
		CFrame = CFrame.new(position + Vector3.new(0, height * 0.42, 0))
			* CFrame.Angles(math.rad(random:NextNumber(-12, 12)), math.rad(45), math.rad(random:NextNumber(-12, 12))),
		Color = Color3.fromRGB(170, 220, 250):Lerp(Color3.new(1, 1, 1), random:NextNumber(0, 0.3)),
		Transparency = 0.15,
		Parent = parent,
	})
end

local function crystal(parent: Instance, position: Vector3, size: number, color: Color3, random: Random)
	for i = 1, 3 do
		local height = size * (1.2 - i * 0.25)
		part({
			Name = "Crystal",
			Size = Vector3.new(size * 0.3, height, size * 0.3),
			CFrame = CFrame.new(position + Vector3.new(random:NextNumber(-0.8, 0.8) * size * 0.3, height * 0.35, random:NextNumber(-0.8, 0.8) * size * 0.3))
				* CFrame.Angles(math.rad(random:NextNumber(-25, 25)), math.rad(45), math.rad(random:NextNumber(-25, 25))),
			Color = color:Lerp(Color3.new(1, 1, 1), random:NextNumber(0, 0.25)),
			Material = Enum.Material.Glass,
			Transparency = 0.15,
			CanQuery = false,
			Parent = parent,
		})
	end
end

local function cactus(parent: Instance, position: Vector3, random: Random)
	local green = Color3.fromRGB(110, 150, 110):Lerp(Color3.fromRGB(200, 210, 200), random:NextNumber(0, 0.3))
	local height = random:NextNumber(5, 8)
	part({ Name = "Cactus", Size = Vector3.new(1.6, height, 1.6), CFrame = CFrame.new(position + Vector3.new(0, height / 2, 0)), Color = green, Parent = parent })
	for _, side in { -1, 1 } do
		if random:NextNumber() < 0.75 then
			local armY = random:NextNumber(height * 0.35, height * 0.6)
			part({ Name = "CactusArm", Size = Vector3.new(1.4, 1, 1), CFrame = CFrame.new(position + Vector3.new(side * 1.3, armY, 0)), Color = green, Parent = parent })
			part({ Name = "CactusArm", Size = Vector3.new(1, 2.6, 1), CFrame = CFrame.new(position + Vector3.new(side * 2, armY + 1.1, 0)), Color = green, Parent = parent })
		end
	end
end

local function fence(parent: Instance, frame: CFrame, width: number, z: number, color: Color3, height: number)
	local posts = math.max(2, math.floor(width / 4) + 1)
	for i = 0, posts - 1 do
		local x = -width / 2 + i * width / (posts - 1)
		part({ Name = "FencePost", Size = Vector3.new(0.8, height, 0.8), CFrame = frame * CFrame.new(x, height / 2, z), Color = color, Parent = parent })
	end
	for _, y in { height * 0.4, height * 0.8 } do
		part({ Name = "FenceRail", Size = Vector3.new(width, 0.5, 0.3), CFrame = frame * CFrame.new(0, y, z), Color = color, CanQuery = false, Parent = parent })
	end
end

---------------------------------------------------------------------
-- Rand-Stücke. frame = Mitte des Stücks am Boden, LookVector zeigt ins Gebiet hinein,
-- lokales X läuft am Rand entlang, lokales +Z ist "draußen".
---------------------------------------------------------------------
export type Palette = { ground: Color3, accent: Color3, glow: Color3, dark: Color3, light: Color3 }

local BORDERS: { [string]: (Instance, CFrame, number, Palette, Random, boolean) -> () } = {}

BORDERS.mountain = function(parent, frame, width, palette, random, compact)
	local offset = if compact then 0 else random:NextNumber(6, 10)
	local height = if compact then random:NextNumber(32, 48) else random:NextNumber(38, 60)
	mountain(parent, (frame * CFrame.new(0, 0, offset)).Position, height, width, palette.dark, palette.light, random)
end

-- Erdwall mit Knochenzaun davor
BORDERS.earthwall = function(parent, frame, width, palette, random, compact)
	local earth = palette.ground:Lerp(Color3.fromRGB(70, 52, 40), 0.5)
	part({ Name = "EarthWall", Size = Vector3.new(width + 2, 12, 12), CFrame = frame * CFrame.new(0, 5, 3) * lowPolyAngles(random, 4), Color = earth, Parent = parent })
	part({ Name = "EarthWall", Size = Vector3.new(width * 0.7, 9, 8), CFrame = frame * CFrame.new(random:NextNumber(-2, 2), 12, 5) * lowPolyAngles(random, 6), Color = earth:Lerp(palette.light, 0.15), Parent = parent })
	if not compact then
		mountain(parent, (frame * CFrame.new(0, 0, 14)).Position, random:NextNumber(24, 34), width * 1.3, palette.dark, palette.light, random)
	end
	fence(parent, frame, width, -4, Color3.fromRGB(235, 228, 210), 5)
end

-- Steinmauer mit Pfeilern (Gruft, Spukvilla, Ruine)
BORDERS.stonewall = function(parent, frame, width, palette, random, compact)
	local stone = palette.dark:Lerp(Color3.fromRGB(120, 115, 125), 0.35)
	local height = random:NextNumber(17, 21)
	part({ Name = "StoneWall", Size = Vector3.new(width, height, 4), CFrame = frame * CFrame.new(0, height / 2, 0), Color = stone, Parent = parent })
	part({ Name = "WallTop", Size = Vector3.new(width, 1.2, 5), CFrame = frame * CFrame.new(0, height + 0.6, 0), Color = stone:Lerp(Color3.new(1, 1, 1), 0.1), Parent = parent })
	part({ Name = "Pillar", Size = Vector3.new(4, height + 4, 5.5), CFrame = frame * CFrame.new(-width / 2, (height + 4) / 2, 0), Color = stone:Lerp(Color3.new(0, 0, 0), 0.1), Parent = parent })
	part({ Name = "PillarCap", Size = Vector3.new(5.5, 1.5, 7), CFrame = frame * CFrame.new(-width / 2, height + 4.75, 0), Color = stone:Lerp(Color3.new(1, 1, 1), 0.15), Parent = parent })
	-- zugemauerter Bogen auf der Innenseite
	part({ Name = "SealedArch", Size = Vector3.new(width * 0.45, height * 0.5, 0.4), CFrame = frame * CFrame.new(width * 0.05, height * 0.25, -2.2), Color = stone:Lerp(Color3.new(0, 0, 0), 0.35), CanQuery = false, Parent = parent })
	-- Efeu
	for _ = 1, random:NextInteger(0, 3) do
		local size = random:NextNumber(2, 4)
		part({
			Name = "Ivy",
			Size = Vector3.new(size, size * 1.5, 0.6),
			CFrame = frame * CFrame.new(random:NextNumber(-width / 2, width / 2), random:NextNumber(2, height - 2), -2.2),
			Color = Color3.fromRGB(50, 80, 55),
			CanQuery = false,
			Parent = parent,
		})
	end
	if not compact then
		mountain(parent, (frame * CFrame.new(0, 0, 13)).Position, random:NextNumber(28, 40), width * 1.4, palette.dark, palette.light, random)
	end
end

-- Maisfeld hinter einem Holzzaun
BORDERS.corn = function(parent, frame, width, palette, random, compact)
	fence(parent, frame, width, -6, Color3.fromRGB(110, 80, 50), 4)
	for row = 0, 2 do
		for i = 0, 2 do
			local height = random:NextNumber(9, 14)
			local x = -width / 2 + (i + 0.5) * width / 3 + random:NextNumber(-0.8, 0.8)
			local z = -2 + row * 3.5 + random:NextNumber(-0.6, 0.6)
			part({
				Name = "CornStalk",
				Size = Vector3.new(1, height, 1),
				CFrame = frame * CFrame.new(x, height / 2, z) * CFrame.Angles(math.rad(random:NextNumber(-4, 4)), 0, math.rad(random:NextNumber(-4, 4))),
				Color = Color3.fromRGB(150, 160, 70):Lerp(Color3.fromRGB(190, 170, 90), random:NextNumber(0, 0.6)),
				Parent = parent,
			})
			part({
				Name = "CornLeaf",
				Size = Vector3.new(0.3, 3, 2.4),
				CFrame = frame * CFrame.new(x, height * random:NextNumber(0.5, 0.8), z) * CFrame.Angles(math.rad(35), math.rad(random:NextNumber(0, 360)), 0),
				Color = Color3.fromRGB(120, 140, 60),
				CanCollide = false,
				CanQuery = false,
				Parent = parent,
			})
		end
	end
end

-- dichter Tannenwald (zwei Reihen)
BORDERS.forest = function(parent, frame, width, palette, random, compact)
	local needles = palette.ground:Lerp(Color3.fromRGB(20, 40, 36), 0.45)
	pineTree(parent, (frame * CFrame.new(random:NextNumber(-2, 2), 0, -1)).Position, random:NextNumber(22, 30), needles, random)
	if not compact then
		pineTree(parent, (frame * CFrame.new(width / 2, 0, 6)).Position, random:NextNumber(28, 36), needles:Lerp(Color3.new(0, 0, 0), 0.15), random)
		mountain(parent, (frame * CFrame.new(0, 0, 15)).Position, random:NextNumber(26, 36), width * 2, palette.dark, palette.light, random)
	end
end

-- Sumpf: trübes Wasser mit Schilf, Schlammufer und toten Bäumen
BORDERS.reeds = function(parent, frame, width, palette, random, compact)
	part({
		Name = "SwampWater",
		Size = Vector3.new(width + 1, 0.4, 8),
		CFrame = frame * CFrame.new(0, 0.15, -3),
		Color = palette.ground:Lerp(Color3.fromRGB(60, 110, 60), 0.5),
		Transparency = 0.25,
		CanCollide = false,
		CanQuery = false,
		Parent = parent,
	})
	part({ Name = "MudBank", Size = Vector3.new(width + 2, 8, 7), CFrame = frame * CFrame.new(0, 3, 4) * lowPolyAngles(random, 4), Color = palette.ground:Lerp(Color3.fromRGB(50, 42, 34), 0.5), Parent = parent })
	for _ = 1, 5 do
		local height = random:NextNumber(4, 7)
		local position = frame * CFrame.new(random:NextNumber(-width / 2, width / 2), 0, random:NextNumber(-6, -1))
		part({ Name = "Reed", Size = Vector3.new(0.3, height, 0.3), CFrame = position * CFrame.new(0, height / 2, 0), Color = Color3.fromRGB(110, 120, 70), CanQuery = false, Parent = parent })
		part({ Name = "Cattail", Size = Vector3.new(0.6, 1.3, 0.6), CFrame = position * CFrame.new(0, height - 0.4, 0), Color = Color3.fromRGB(90, 60, 40), CanQuery = false, Parent = parent })
	end
	if random:NextNumber() < 0.6 then
		deadTree(parent, (frame * CFrame.new(random:NextNumber(-3, 3), 6, 4)).Position, random:NextNumber(18, 26), random)
	end
	if not compact then
		mountain(parent, (frame * CFrame.new(0, 0, 14)).Position, random:NextNumber(26, 38), width * 1.5, palette.dark, palette.light, random)
	end
end

-- schiefe Häuserfassaden (Geisterstadt)
BORDERS.houses = function(parent, frame, width, palette, random, compact)
	local height = random:NextNumber(14, 22)
	local depth = 10
	local wall = Color3.fromRGB(90, 84, 100):Lerp(palette.accent, random:NextNumber(0, 0.25)):Lerp(Color3.fromRGB(150, 140, 130), random:NextNumber(0, 0.3))
	local house = frame * CFrame.new(0, 0, 3) * CFrame.Angles(0, 0, math.rad(random:NextNumber(-3, 3)))
	part({ Name = "House", Size = Vector3.new(width, height, depth), CFrame = house * CFrame.new(0, height / 2, 0), Color = wall, Parent = parent })
	local roof = wall:Lerp(Color3.fromRGB(40, 30, 40), 0.6)
	local roofHeight = width * 0.35
	wedge({ Name = "Roof", Size = Vector3.new(width + 1, roofHeight, depth / 2 + 0.5), CFrame = house * CFrame.new(0, height + roofHeight / 2, -depth / 4), Color = roof, Parent = parent })
	wedge({ Name = "Roof", Size = Vector3.new(width + 1, roofHeight, depth / 2 + 0.5), CFrame = house * CFrame.new(0, height + roofHeight / 2, depth / 4) * CFrame.Angles(0, math.rad(180), 0), Color = roof, Parent = parent })
	part({ Name = "Chimney", Size = Vector3.new(1.6, 4, 1.6), CFrame = house * CFrame.new(width * 0.25, height + roofHeight * 0.7, 1), Color = roof, Parent = parent })
	-- Tür und Fenster auf der Innenseite (manche leuchten)
	part({ Name = "Door", Size = Vector3.new(2.6, 4.4, 0.3), CFrame = house * CFrame.new(random:NextNumber(-width / 4, width / 4), 2.2, -depth / 2 - 0.1), Color = Color3.fromRGB(50, 36, 30), CanQuery = false, Parent = parent })
	for row = 1, math.floor(height / 6) do
		for column = -1, 1, 2 do
			local lit = random:NextNumber() < 0.45
			local props = {
				Name = "Window",
				Size = Vector3.new(1.8, 2.2, 0.3),
				CFrame = house * CFrame.new(column * width * 0.25, row * 5.5, -depth / 2 - 0.1),
				Color = if lit then palette.glow:Lerp(Color3.fromRGB(255, 220, 120), 0.5) else Color3.fromRGB(30, 28, 40),
				CanQuery = false,
				Parent = parent,
			}
			if lit then
				neon(props)
			else
				part(props)
			end
		end
	end
end

-- geschichtete Klippe (Wüste, Schlucht, Vulkan, Unterwelt). Mit lava = true leuchtende Risse
BORDERS.cliff = function(parent, frame, width, palette, random, compact)
	local bandA = palette.ground:Lerp(palette.light, 0.25)
	local bandB = palette.ground:Lerp(palette.dark, 0.4)
	local y = 0
	for layer = 0, if compact then 2 else 3 do
		local height = random:NextNumber(7, 10)
		part({
			Name = "Cliff",
			Size = Vector3.new(width * (1 - layer * 0.06), height, 12 - layer * 1.5),
			CFrame = frame * CFrame.new(random:NextNumber(-1, 1), y + height / 2, 2 + layer * 1.6) * CFrame.Angles(0, math.rad(random:NextNumber(-4, 4)), 0),
			Color = if layer % 2 == 0 then bandA else bandB,
			Parent = parent,
		})
		y += height * 0.92
	end
	if (palette :: any).lava then
		for _ = 1, 2 do
			neon({
				Name = "LavaCrack",
				Size = Vector3.new(random:NextNumber(3, width * 0.6), 0.5, 0.3),
				CFrame = frame * CFrame.new(random:NextNumber(-width / 4, width / 4), random:NextNumber(2, y - 2), -4.1) * CFrame.Angles(0, 0, math.rad(random:NextNumber(-20, 20))),
				Color = palette.glow,
				Parent = parent,
			})
		end
	end
end

-- Eiswand mit Eiszacken
BORDERS.ice = function(parent, frame, width, palette, random, compact)
	part({ Name = "SnowBank", Size = Vector3.new(width + 2, 6, 12), CFrame = frame * CFrame.new(0, 2.5, 3) * lowPolyAngles(random, 4), Color = Color3.fromRGB(225, 235, 245), Parent = parent })
	for _ = 1, 4 do
		iceSpike(parent, (frame * CFrame.new(random:NextNumber(-width / 2, width / 2), 3, random:NextNumber(-2, 6))).Position, random:NextNumber(12, 28), random)
	end
	if not compact then
		mountain(parent, (frame * CFrame.new(0, 0, 14)).Position, random:NextNumber(30, 44), width * 1.6, palette.dark, Color3.fromRGB(240, 245, 255), random)
	end
end

-- Kraterwall mit Felsnadeln (Mond)
BORDERS.crater = function(parent, frame, width, palette, random, compact)
	local rockColor = palette.ground:Lerp(Color3.fromRGB(150, 155, 175), 0.3)
	part({ Name = "CraterRim", Size = Vector3.new(width + 3, 9, 13), CFrame = frame * CFrame.new(0, 3, 3) * lowPolyAngles(random, 8), Color = rockColor, Parent = parent })
	for _ = 1, 2 do
		local height = random:NextNumber(14, 26)
		part({
			Name = "Spire",
			Size = Vector3.new(3, height, 3),
			CFrame = frame * CFrame.new(random:NextNumber(-width / 2, width / 2), height / 2, random:NextNumber(2, 7)) * lowPolyAngles(random, 10),
			Color = rockColor:Lerp(palette.dark, 0.3),
			Parent = parent,
		})
	end
end

-- Metallwand mit Rohren und Tanks (Labor)
BORDERS.pipes = function(parent, frame, width, palette, random, compact)
	local metal = Color3.fromRGB(110, 115, 125)
	part({ Name = "MetalWall", Size = Vector3.new(width, 18, 1), CFrame = frame * CFrame.new(0, 9, 0), Color = metal, Parent = parent })
	part({ Name = "Post", Size = Vector3.new(1.4, 19, 1.4), CFrame = frame * CFrame.new(-width / 2, 9.5, 0), Color = metal:Lerp(Color3.new(0, 0, 0), 0.3), Parent = parent })
	for _, y in { 4, 12 } do
		part({
			Name = "Pipe",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(width, 1.6, 1.6),
			CFrame = frame * CFrame.new(0, y, -1.4),
			Color = if y == 4 then Color3.fromRGB(180, 110, 60) else Color3.fromRGB(90, 140, 100),
			CanQuery = false,
			Parent = parent,
		})
	end
	if random:NextNumber() < 0.5 then
		local tank = (frame * CFrame.new(random:NextNumber(-2, 2), 0, -4.5)).Position
		cylinder(parent, tank, 13, 6, metal:Lerp(Color3.new(1, 1, 1), 0.15))
		neon({ Name = "TankGlow", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 6.2, 6.2), CFrame = CFrame.new(tank + Vector3.new(0, 7, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = palette.glow, Parent = parent })
	end
end

-- dunkle Höhlenwand mit leuchtenden Kristallen
BORDERS.crystalwall = function(parent, frame, width, palette, random, compact)
	local offset = if compact then 0 else random:NextNumber(4, 8)
	mountain(parent, (frame * CFrame.new(0, 0, offset)).Position, random:NextNumber(34, 52), width, palette.dark, palette.dark:Lerp(palette.accent, 0.4), random)
	local spot = (frame * CFrame.new(random:NextNumber(-width / 3, width / 3), 0, -4)).Position
	crystal(parent, spot, random:NextNumber(5, 9), palette.accent, random)
	if random:NextNumber() < 0.4 then
		local light = Instance.new("PointLight")
		light.Color = palette.glow
		light.Range = 16
		light.Brightness = 1.2
		light.Shadows = false
		local holder = part({ Name = "CrystalLight", Size = Vector3.new(1, 1, 1), CFrame = CFrame.new(spot + Vector3.new(0, 4, 0)), Transparency = 1, CanCollide = false, CanQuery = false, Parent = parent })
		light.Parent = holder
	end
end

-- Wolkenbank mit goldenen Säulen (Geisterhimmel)
BORDERS.clouds = function(parent, frame, width, palette, random, compact)
	for i = 1, 5 do
		local size = random:NextNumber(8, 14)
		part({
			Name = "Cloud",
			Size = Vector3.new(size, size * 0.7, size),
			CFrame = frame * CFrame.new(random:NextNumber(-width / 2, width / 2), 2 + (i - 1) * 3.5, random:NextNumber(0, 8)) * lowPolyAngles(random, 15),
			Color = Color3.fromRGB(240, 242, 255):Lerp(palette.accent, random:NextNumber(0, 0.15)),
			Parent = parent,
		})
	end
	if random:NextNumber() < 0.5 then
		local gold = Color3.fromRGB(240, 205, 110)
		part({ Name = "GoldPillar", Size = Vector3.new(2.6, 16, 2.6), CFrame = frame * CFrame.new(0, 8, -5), Color = gold, Parent = parent })
		part({ Name = "GoldCap", Size = Vector3.new(4, 1.2, 4), CFrame = frame * CFrame.new(0, 16.6, -5), Color = gold:Lerp(Color3.new(1, 1, 1), 0.3), Parent = parent })
	end
end

local PIECE_WIDTH: { [string]: { number } } = { -- { min, max, Schritt-Faktor }
	mountain = { 18, 26, 0.6 },
	earthwall = { 12, 16, 0.95 },
	stonewall = { 14, 14, 1 },
	corn = { 9, 9, 1 },
	forest = { 8, 11, 0.95 },
	reeds = { 11, 13, 0.95 },
	houses = { 11, 15, 1.05 },
	cliff = { 14, 20, 0.9 },
	ice = { 10, 12, 0.95 },
	crater = { 12, 15, 0.9 },
	pipes = { 12, 12, 1 },
	crystalwall = { 18, 24, 0.6 },
	clouds = { 10, 12, 0.9 },
}

-- Breite und Abstand zum nächsten Stück. compact = schmalere Querwände zwischen zwei Gebieten
local function pieceWidth(kind: string, random: Random, compact: boolean?): (number, number)
	local info = PIECE_WIDTH[kind] or PIECE_WIDTH.mountain
	local width = random:NextNumber(info[1], info[2])
	if compact and (kind == "mountain" or kind == "crystalwall") then
		width = random:NextNumber(12, 16)
	end
	return width, width * info[3]
end

local function borderPiece(kind: string, parent: Instance, frame: CFrame, width: number, palette: Palette, random: Random, compact: boolean?)
	local builder = BORDERS[kind] or BORDERS.mountain
	builder(parent, frame, width, palette, random, compact == true)
end

---------------------------------------------------------------------
-- Vordere Reihe (vor dem Rand) und verstreute Deko im Gebiet
---------------------------------------------------------------------
local function front(kind: string, parent: Instance, position: Vector3, palette: Palette, random: Random)
	if kind == "pine" or kind == "dead" then
		local crown = palette.ground:Lerp(Color3.fromRGB(20, 26, 24), 0.45)
		if kind == "pine" then
			pineTree(parent, position, random:NextNumber(12, 18), crown, random)
		else
			deadTree(parent, position, random:NextNumber(11, 16), random)
		end
		if random:NextNumber() < 0.5 then
			rock(parent, position + Vector3.new(random:NextNumber(-4, 4), 0, random:NextNumber(-3, 3)), random:NextNumber(3, 6), palette.dark:Lerp(palette.light, 0.3), random)
		end
	elseif kind == "cactus" then
		cactus(parent, position, random)
	elseif kind == "icespike" then
		iceSpike(parent, position, random:NextNumber(6, 12), random)
		iceSpike(parent, position + Vector3.new(random:NextNumber(-2, 2), 0, random:NextNumber(-2, 2)), random:NextNumber(4, 8), random)
	elseif kind == "crystal" then
		crystal(parent, position, random:NextNumber(3, 6), palette.accent, random)
	elseif kind == "rock" then
		rock(parent, position, random:NextNumber(4, 7), palette.dark:Lerp(palette.light, 0.25), random)
	end
end

local DECOR: { [string]: (Instance, Vector3, Palette, Random) -> () } = {}

DECOR.tombstone = function(parent, position, _palette, random)
	tombstone(parent, position, random)
end
DECOR.bush = function(parent, position, palette, random)
	bush(parent, position, palette.ground:Lerp(Color3.fromRGB(20, 30, 24), 0.4), random)
end
DECOR.mushroom = function(parent, position, palette, random)
	mushroom(parent, position, palette.glow, random)
end
DECOR.rock = function(parent, position, palette, random)
	rock(parent, position, random:NextNumber(2.5, 5), palette.dark:Lerp(palette.light, 0.3), random)
end
DECOR.dead = function(parent, position, _palette, random)
	deadTree(parent, position, random:NextNumber(9, 14), random)
end
DECOR.cactus = function(parent, position, _palette, random)
	cactus(parent, position, random)
end
DECOR.icespike = function(parent, position, _palette, random)
	iceSpike(parent, position, random:NextNumber(4, 9), random)
end
DECOR.crystal = function(parent, position, palette, random)
	crystal(parent, position, random:NextNumber(2.5, 5), palette.accent, random)
end
DECOR.pumpkin = function(parent, position, _palette, random)
	local size = random:NextNumber(2, 3.4)
	part({ Name = "Pumpkin", Size = Vector3.new(size * 1.2, size * 0.85, size * 1.2), CFrame = CFrame.new(position + Vector3.new(0, size * 0.42, 0)) * CFrame.Angles(0, math.rad(random:NextNumber(0, 90)), 0), Color = Color3.fromRGB(230, 120, 30), Parent = parent })
	part({ Name = "PumpkinStem", Size = Vector3.new(0.4, 0.8, 0.4), CFrame = CFrame.new(position + Vector3.new(0, size * 0.85 + 0.3, 0)), Color = Color3.fromRGB(80, 110, 50), CanQuery = false, Parent = parent })
end
DECOR.haybale = function(parent, position, _palette, random)
	part({ Name = "HayBale", Size = Vector3.new(3.4, 2.2, 2.2), CFrame = CFrame.new(position + Vector3.new(0, 1.1, 0)) * CFrame.Angles(0, math.rad(random:NextNumber(0, 180)), 0), Color = Color3.fromRGB(215, 185, 100), Parent = parent })
end
DECOR.scarecrow = function(parent, position, _palette, random)
	local yaw = CFrame.new(position) * CFrame.Angles(0, math.rad(random:NextNumber(0, 360)), 0)
	local wood = Color3.fromRGB(110, 80, 50)
	part({ Name = "Post", Size = Vector3.new(0.5, 6, 0.5), CFrame = yaw * CFrame.new(0, 3, 0), Color = wood, Parent = parent })
	part({ Name = "Arms", Size = Vector3.new(4, 0.5, 0.5), CFrame = yaw * CFrame.new(0, 4.4, 0), Color = wood, CanQuery = false, Parent = parent })
	part({ Name = "Shirt", Size = Vector3.new(2, 2.2, 1), CFrame = yaw * CFrame.new(0, 3.8, 0), Color = Color3.fromRGB(120, 60, 60), CanQuery = false, Parent = parent })
	part({ Name = "Head", Size = Vector3.new(1.4, 1.4, 1.4), CFrame = yaw * CFrame.new(0, 5.6, 0), Color = Color3.fromRGB(230, 120, 30), CanQuery = false, Parent = parent })
	part({ Name = "Hat", Size = Vector3.new(2.2, 0.3, 2.2), CFrame = yaw * CFrame.new(0, 6.4, 0), Color = Color3.fromRGB(200, 170, 90), CanQuery = false, Parent = parent })
end
DECOR.coffin = function(parent, position, _palette, random)
	part({ Name = "Coffin", Size = Vector3.new(2.2, 1.2, 5), CFrame = CFrame.new(position + Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, math.rad(random:NextNumber(0, 180)), math.rad(random:NextNumber(-5, 5))), Color = Color3.fromRGB(70, 48, 40), Parent = parent })
end
DECOR.candles = function(parent, position, _palette, random)
	for i = 1, 3 do
		local height = random:NextNumber(0.8, 2)
		local spot = position + Vector3.new(random:NextNumber(-0.8, 0.8), 0, random:NextNumber(-0.8, 0.8))
		part({ Name = "Candle", Size = Vector3.new(0.4, height, 0.4), CFrame = CFrame.new(spot + Vector3.new(0, height / 2, 0)), Color = Color3.fromRGB(235, 225, 190), CanCollide = false, CanQuery = false, Parent = parent })
		local flame = neon({ Name = "Flame", Size = Vector3.new(0.25, 0.4, 0.25), CFrame = CFrame.new(spot + Vector3.new(0, height + 0.25, 0)), Color = Color3.fromRGB(255, 190, 80), Parent = parent })
		if i == 1 then
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 180, 90)
			light.Range = 8
			light.Brightness = 1
			light.Shadows = false
			light.Parent = flame
		end
	end
end
DECOR.stump = function(parent, position, _palette, random)
	cylinder(parent, position, random:NextNumber(1, 2), random:NextNumber(1.6, 2.6), BARK)
end
DECOR.puddle = function(parent, position, palette, random)
	part({
		Name = "Puddle",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, random:NextNumber(4, 7), random:NextNumber(4, 7)),
		CFrame = CFrame.new(position + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = palette.ground:Lerp(Color3.fromRGB(70, 130, 70), 0.6),
		Transparency = 0.2,
		CanCollide = false,
		CanQuery = false,
		Parent = parent,
	})
end
DECOR.reeds = function(parent, position, _palette, random)
	for _ = 1, 4 do
		local height = random:NextNumber(3, 5)
		part({ Name = "Reed", Size = Vector3.new(0.3, height, 0.3), CFrame = CFrame.new(position + Vector3.new(random:NextNumber(-1, 1), height / 2, random:NextNumber(-1, 1))), Color = Color3.fromRGB(110, 120, 70), CanCollide = false, CanQuery = false, Parent = parent })
	end
end
DECOR.streetlamp = function(parent, position, palette, _random)
	lantern(parent, position, palette.glow:Lerp(Color3.fromRGB(255, 200, 120), 0.5))
end
DECOR.crate = function(parent, position, _palette, random)
	local size = random:NextNumber(2.4, 3.4)
	part({ Name = "Crate", Size = Vector3.new(size, size, size), CFrame = CFrame.new(position + Vector3.new(0, size / 2, 0)) * CFrame.Angles(0, math.rad(random:NextNumber(0, 90)), 0), Color = Color3.fromRGB(140, 100, 60), Parent = parent })
end
DECOR.barrel = function(parent, position, _palette, random)
	cylinder(parent, position, random:NextNumber(2.4, 3), 2.2, Color3.fromRGB(110, 75, 50))
end
DECOR.snowpile = function(parent, position, _palette, random)
	for _ = 1, 2 do
		local size = random:NextNumber(2.5, 4.5)
		part({ Name = "Snow", Size = Vector3.new(size, size * 0.5, size), CFrame = CFrame.new(position + Vector3.new(random:NextNumber(-1, 1), size * 0.15, random:NextNumber(-1, 1))) * lowPolyAngles(random, 10), Color = Color3.fromRGB(235, 242, 250), CanQuery = false, Parent = parent })
	end
end
DECOR.statue = function(parent, position, _palette, random)
	local stone = Color3.fromRGB(150, 145, 155)
	local yaw = CFrame.new(position) * CFrame.Angles(0, math.rad(random:NextNumber(0, 360)), 0)
	part({ Name = "Pedestal", Size = Vector3.new(3, 2, 3), CFrame = yaw * CFrame.new(0, 1, 0), Color = stone, Parent = parent })
	part({ Name = "StatueBody", Size = Vector3.new(1.6, 3, 1.2), CFrame = yaw * CFrame.new(0, 3.5, 0), Color = stone:Lerp(Color3.new(1, 1, 1), 0.15), Parent = parent })
	part({ Name = "StatueHead", Size = Vector3.new(1.2, 1.2, 1.2), CFrame = yaw * CFrame.new(0, 5.6, 0) * CFrame.Angles(0, math.rad(45), 0), Color = stone:Lerp(Color3.new(1, 1, 1), 0.15), CanQuery = false, Parent = parent })
end
DECOR.crater = function(parent, position, palette, random)
	local size = random:NextNumber(5, 9)
	part({
		Name = "Crater",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, size, size),
		CFrame = CFrame.new(position + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = palette.ground:Lerp(Color3.new(0, 0, 0), 0.35),
		CanCollide = false,
		CanQuery = false,
		Parent = parent,
	})
	for i = 1, 6 do
		local angle = i / 6 * math.pi * 2
		part({
			Name = "CraterRim",
			Size = Vector3.new(size * 0.4, 0.8, 1.2),
			CFrame = CFrame.new(position + Vector3.new(math.cos(angle) * size / 2, 0.3, math.sin(angle) * size / 2)) * CFrame.Angles(0, -angle + math.pi / 2, 0),
			Color = palette.ground:Lerp(palette.light, 0.3),
			CanQuery = false,
			Parent = parent,
		})
	end
end
DECOR.tank = function(parent, position, palette, _random)
	cylinder(parent, position, 6, 3.4, Color3.fromRGB(130, 135, 145))
	neon({ Name = "TankGlow", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 3.6, 3.6), CFrame = CFrame.new(position + Vector3.new(0, 3.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = palette.glow, Parent = parent })
end
DECOR.lavapool = function(parent, position, palette, random)
	local size = random:NextNumber(4, 7)
	part({
		Name = "LavaRim",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, size + 1.2, size + 1.2),
		CFrame = CFrame.new(position + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = palette.dark,
		CanCollide = false,
		CanQuery = false,
		Parent = parent,
	})
	neon({
		Name = "Lava",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.45, size, size),
		CFrame = CFrame.new(position + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = palette.glow,
		Parent = parent,
	})
end
DECOR.firebowl = function(parent, position, palette, _random)
	part({ Name = "Bowl", Size = Vector3.new(2.6, 1.2, 2.6), CFrame = CFrame.new(position + Vector3.new(0, 2.6, 0)), Color = palette.dark, Parent = parent })
	part({ Name = "BowlStand", Size = Vector3.new(0.8, 2, 0.8), CFrame = CFrame.new(position + Vector3.new(0, 1, 0)), Color = palette.dark, Parent = parent })
	local flame = neon({ Name = "Flame", Size = Vector3.new(1.4, 1.8, 1.4), CFrame = CFrame.new(position + Vector3.new(0, 4, 0)) * CFrame.Angles(0, math.rad(45), 0), Color = palette.glow, Parent = parent })
	local light = Instance.new("PointLight")
	light.Color = palette.glow
	light.Range = 14
	light.Brightness = 1.4
	light.Shadows = false
	light.Parent = flame
end
DECOR.cloudpuff = function(parent, position, palette, random)
	for _ = 1, 3 do
		local size = random:NextNumber(2, 3.5)
		part({ Name = "CloudPuff", Size = Vector3.new(size, size * 0.7, size), CFrame = CFrame.new(position + Vector3.new(random:NextNumber(-1.2, 1.2), size * 0.3, random:NextNumber(-1.2, 1.2))) * lowPolyAngles(random, 15), Color = Color3.fromRGB(245, 245, 255):Lerp(palette.accent, 0.08), CanQuery = false, Parent = parent })
	end
end
DECOR.pillar = function(parent, position, _palette, random)
	local height = random:NextNumber(3, 7)
	part({ Name = "BrokenPillar", Size = Vector3.new(2, height, 2), CFrame = CFrame.new(position + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, math.rad(random:NextNumber(0, 90)), math.rad(random:NextNumber(-6, 6))), Color = Color3.fromRGB(245, 235, 210), Parent = parent })
end

local function decor(kind: string, parent: Instance, position: Vector3, palette: Palette, random: Random)
	local builder = DECOR[kind]
	if builder then
		builder(parent, position, palette, random)
	end
end

---------------------------------------------------------------------
-- Themen der Gebiete (Schlüssel = Gebiet aus Configs/Ingredients)
---------------------------------------------------------------------
export type Theme = { border: string, front: { string }, decor: { string }, lava: boolean? }

local DEFAULT_THEME: Theme = { border = "mountain", front = { "pine", "dead" }, decor = { "tombstone", "bush", "mushroom" } }

local THEMES: { [string]: Theme } = {
	garden = DEFAULT_THEME,
	bones = { border = "earthwall", front = { "dead" }, decor = { "tombstone", "scarecrow", "bush" } },
	crypt = { border = "stonewall", front = { "none" }, decor = { "coffin", "candles", "tombstone" } },
	pumpkin = { border = "corn", front = { "none" }, decor = { "pumpkin", "haybale", "scarecrow", "pumpkin" } },
	ghostwood = { border = "forest", front = { "pine" }, decor = { "mushroom", "stump", "bush" } },
	swamp = { border = "reeds", front = { "dead" }, decor = { "puddle", "reeds", "mushroom" } },
	ghosttown = { border = "houses", front = { "none" }, decor = { "streetlamp", "crate", "barrel" } },
	desert = { border = "cliff", front = { "cactus" }, decor = { "cactus", "rock", "crate" } },
	frost = { border = "ice", front = { "icespike" }, decor = { "snowpile", "icespike", "rock" } },
	mansion = { border = "stonewall", front = { "none" }, decor = { "statue", "bush", "streetlamp" } },
	moon = { border = "crater", front = { "none" }, decor = { "crater", "rock", "crystal" } },
	lab = { border = "pipes", front = { "none" }, decor = { "tank", "crate", "barrel" } },
	abyss = { border = "cliff", front = { "crystal" }, decor = { "rock", "crystal", "puddle" } },
	cave = { border = "crystalwall", front = { "crystal" }, decor = { "crystal", "rock", "mushroom" } },
	volcano = { border = "cliff", front = { "rock" }, decor = { "lavapool", "rock", "dead" }, lava = true },
	underworld = { border = "cliff", front = { "dead" }, decor = { "lavapool", "firebowl", "rock" }, lava = true },
	heaven = { border = "clouds", front = { "none" }, decor = { "cloudpuff", "pillar", "statue" } },
	boss = { border = "stonewall", front = { "none" }, decor = {} },
}

function SimDecor.ThemeFor(areaId: string?): Theme
	return THEMES[areaId or ""] or DEFAULT_THEME
end

-- Farben eines Gebiets (area braucht ground, accent, glow)
function SimDecor.Palette(area: any, theme: Theme?): Palette
	local dark, light = mountainColors(area.ground)
	local palette = { ground = area.ground, accent = area.accent, glow = area.glow, dark = dark, light = light } :: any
	palette.lava = theme ~= nil and theme.lava == true
	return palette
end

SimDecor.Part = part
SimDecor.LowPolyAngles = lowPolyAngles
SimDecor.Rock = rock
SimDecor.Mountain = mountain
SimDecor.DeadTree = deadTree
SimDecor.PineTree = pineTree
SimDecor.Tree = tree
SimDecor.Bush = bush
SimDecor.Mushroom = mushroom
SimDecor.Tombstone = tombstone
SimDecor.Lantern = lantern
SimDecor.MountainColors = mountainColors
SimDecor.PieceWidth = pieceWidth
SimDecor.BorderPiece = borderPiece
SimDecor.Front = front
SimDecor.Decor = decor

return SimDecor
]=])

if type(recording) == "string" then
	pcall(function()
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end)
end
print(("[Installer] Teil 8/17 fertig: %d Skripte installiert, %d Fehler"):format(installed, failed))
