--!strict
--[[
	ModelFactory  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Models/ModelFactory

	Erzeugt die Modelle aller Objekte aus Configs/Furniture.
	Reihenfolge: 1. ReplicatedStorage/Assets/Furniture/<itemId>     (nur dieses Objekt, z. B. "stove_iron")
	             2. ReplicatedStorage/Assets/Furniture/<item.model> (alle derselben Bauart, z. B. "Stove_Basic")
	             3. eingebauter Platzhalter (unten)

	Einheitliche Modell-Struktur (gilt auch für eigene Assets!):
	  - Model mit PrimaryPart "Base": flache Grundplatte über die ganze Grundfläche
	    (sizeX * 4 - 0.2) x 0.2 x (sizeZ * 4 - 0.2) Studs, Unterseite = Boden, Mitte = Modell-Mitte
	  - Vorderseite zeigt in Richtung LookVector der Base (-Z)
	  - Attachment "InteractionPoint" in der Base: dort stehen Zombies/Gäste zum Benutzen
	    (wird automatisch ergänzt, falls es fehlt: ein Feld vor der Vorderseite)
	  - Stühle: zusätzlich Attachment "SeatPoint" (Sitzhöhe)
	  - Alle Parts verankert (Anchored)
]]

local Furniture = require(script.Parent.Parent.Configs.Furniture)
local GameConfig = require(script.Parent.Parent.Configs.GameConfig)
local GridUtil = require(script.Parent.Parent.Util.GridUtil)
local AssetLoader = require(script.Parent.Parent.Util.AssetLoader)

local CELL = GameConfig.Grid.CellSize
local BASE_HEIGHT = 0.2

local ModelFactory = {}

---------------------------------------------------------------------
-- Bau-Helfer
---------------------------------------------------------------------
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function part(
	model: Model,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	props: { [string]: any }?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	p.Color = color
	if props then
		for key, value in props do
			(p :: any)[key] = value
		end
	end
	-- Form vor der Größe setzen (Kugeln erzwingen sonst gleiche Seitenlängen)
	p.Size = size
	p.CFrame = cframe
	p.Parent = model
	return p
end

-- Senkrechter Zylinder (Roblox-Zylinder liegen standardmäßig entlang X)
local function cylinderY(model: Model, name: string, height: number, diameter: number, position: Vector3, color: Color3, props: { [string]: any }?): Part
	local merged: { [string]: any } = { Shape = Enum.PartType.Cylinder }
	if props then
		for key, value in props do
			merged[key] = value
		end
	end
	return part(model, name, Vector3.new(height, diameter, diameter), CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)), color, merged)
end

-- Zylinder entlang Z (nach vorne zeigend)
local function cylinderZ(model: Model, name: string, length: number, diameter: number, position: Vector3, color: Color3, props: { [string]: any }?): Part
	local merged: { [string]: any } = { Shape = Enum.PartType.Cylinder }
	if props then
		for key, value in props do
			merged[key] = value
		end
	end
	return part(model, name, Vector3.new(length, diameter, diameter), CFrame.new(position) * CFrame.Angles(0, math.rad(90), 0), color, merged)
end

local function ball(model: Model, name: string, diameter: number, position: Vector3, color: Color3, props: { [string]: any }?): Part
	local merged: { [string]: any } = { Shape = Enum.PartType.Ball }
	if props then
		for key, value in props do
			merged[key] = value
		end
	end
	return part(model, name, Vector3.new(diameter, diameter, diameter), CFrame.new(position), color, merged)
end

local function light(parent: Instance, color: Color3, brightness: number, range: number)
	local pointLight = Instance.new("PointLight")
	pointLight.Color = color
	pointLight.Brightness = brightness
	pointLight.Range = range
	pointLight.Shadows = true
	pointLight.Parent = parent
end

local DECOR_ONLY = { CanCollide = false }

local function newObjectModel(item: Furniture.Item): (Model, Part)
	local model = Instance.new("Model")
	model.Name = item.model
	local base = part(
		model,
		"Base",
		Vector3.new(item.sizeX * CELL - 0.2, BASE_HEIGHT, item.sizeZ * CELL - 0.2),
		CFrame.new(0, BASE_HEIGHT / 2, 0),
		Color3.new(1, 1, 1),
		{ Transparency = 1, CanCollide = false }
	)
	model.PrimaryPart = base
	return model, base
end

---------------------------------------------------------------------
-- Herde
---------------------------------------------------------------------
local function buildStoveBasic(item: Furniture.Item): Model
	local model = newObjectModel(item)
	local body = rgb(196, 96, 72)
	local dark = rgb(62, 56, 58)
	part(model, "Body", Vector3.new(3.4, 2.9, 3.4), CFrame.new(0, 1.45, 0), body)
	part(model, "Top", Vector3.new(3.5, 0.3, 3.5), CFrame.new(0, 3.05, 0), dark)
	for _, x in { -0.85, 0.85 } do
		cylinderY(model, "Burner", 0.15, 1.15, Vector3.new(x, 3.275, 0.35), rgb(40, 40, 40), DECOR_ONLY)
		cylinderY(model, "Glow", 0.17, 0.6, Vector3.new(x, 3.28, 0.35), rgb(255, 110, 40), { CanCollide = false, Material = Enum.Material.Neon })
	end
	part(model, "OvenDoor", Vector3.new(2.6, 1.5, 0.15), CFrame.new(0, 1.2, -1.775), rgb(228, 128, 100), DECOR_ONLY)
	part(model, "Window", Vector3.new(1.6, 0.7, 0.05), CFrame.new(0, 1.3, -1.875), rgb(36, 32, 44), DECOR_ONLY)
	part(model, "Handle", Vector3.new(2.0, 0.18, 0.18), CFrame.new(0, 2.15, -1.95), rgb(200, 200, 205), { CanCollide = false, Material = Enum.Material.Metal })
	for _, x in { -1, 0, 1 } do
		cylinderZ(model, "Knob", 0.2, 0.35, Vector3.new(x, 2.6, -1.8), rgb(40, 40, 40), DECOR_ONLY)
	end
	return model
end

local function buildStoveGrill(item: Furniture.Item): Model
	local model = newObjectModel(item)
	local width = item.sizeX * CELL - 0.6
	local dark = rgb(70, 52, 50)
	part(model, "Body", Vector3.new(width, 2.6, 3.2), CFrame.new(0, 1.3, 0), rgb(150, 60, 50))
	part(model, "Coals", Vector3.new(width - 0.6, 0.2, 2.6), CFrame.new(0, 2.7, 0), rgb(255, 96, 32), { CanCollide = false, Material = Enum.Material.Neon })
	-- Rand
	part(model, "RimFront", Vector3.new(width, 0.5, 0.2), CFrame.new(0, 2.85, -1.5), dark)
	part(model, "RimBack", Vector3.new(width, 0.5, 0.2), CFrame.new(0, 2.85, 1.5), dark)
	part(model, "RimLeft", Vector3.new(0.2, 0.5, 2.8), CFrame.new(-width / 2 + 0.1, 2.85, 0), dark)
	part(model, "RimRight", Vector3.new(0.2, 0.5, 2.8), CFrame.new(width / 2 - 0.1, 2.85, 0), dark)
	-- Rost
	local bars = 9
	for i = 1, bars do
		local x = -width / 2 + 0.4 + (i - 1) * (width - 0.8) / (bars - 1)
		part(model, "Bar", Vector3.new(0.15, 0.15, 2.8), CFrame.new(x, 3.0, 0), rgb(46, 46, 50), DECOR_ONLY)
	end
	-- Knochen-Griffe an den Seiten
	for _, side in { -1, 1 } do
		local x = side * (width / 2 + 0.25)
		cylinderZ(model, "Bone", 1.6, 0.3, Vector3.new(x, 2.2, 0), rgb(245, 240, 225), DECOR_ONLY)
		ball(model, "BoneEnd", 0.45, Vector3.new(x, 2.2, -0.85), rgb(245, 240, 225), DECOR_ONLY)
		ball(model, "BoneEnd", 0.45, Vector3.new(x, 2.2, 0.85), rgb(245, 240, 225), DECOR_ONLY)
	end
	part(model, "FrontPlate", Vector3.new(width * 0.6, 1.2, 0.1), CFrame.new(0, 1.3, -1.65), rgb(110, 44, 40), DECOR_ONLY)
	return model
end

local function buildStoveFryer(item: Furniture.Item): Model
	local model = newObjectModel(item)
	local steel = rgb(184, 190, 196)
	part(model, "Body", Vector3.new(3.4, 3.0, 3.4), CFrame.new(0, 1.5, 0), steel, { Material = Enum.Material.Metal })
	part(model, "Oil", Vector3.new(2.8, 0.12, 2.6), CFrame.new(0, 3.06, 0.2), rgb(232, 176, 60), DECOR_ONLY)
	for i, offset in { Vector3.new(-0.7, 0, 0.6), Vector3.new(0.5, 0, -0.1), Vector3.new(0.9, 0, 0.9) } do
		ball(model, "Bubble" .. i, 0.35, Vector3.new(offset.X, 3.15, offset.Z), rgb(250, 214, 120), DECOR_ONLY)
	end
	part(model, "Basket", Vector3.new(1.8, 0.6, 1.4), CFrame.new(0, 3.4, 0.4), rgb(150, 150, 156), { CanCollide = false, Transparency = 0.35 })
	part(model, "BasketHandle", Vector3.new(0.2, 0.2, 1.8), CFrame.new(0, 3.65, -1.0), rgb(40, 40, 40), DECOR_ONLY)
	part(model, "Stripe", Vector3.new(3.42, 0.5, 0.1), CFrame.new(0, 2.2, -1.73), rgb(255, 150, 60), DECOR_ONLY)
	part(model, "Panel", Vector3.new(2.4, 1.2, 0.08), CFrame.new(0, 1.0, -1.73), rgb(150, 156, 162), DECOR_ONLY)
	return model
end

local function buildStoveOven(item: Furniture.Item): Model
	local model = newObjectModel(item)
	part(model, "Body", Vector3.new(3.4, 4.6, 3.4), CFrame.new(0, 2.3, 0), rgb(172, 96, 76), { Material = Enum.Material.Brick })
	part(model, "Top", Vector3.new(3.6, 0.3, 3.6), CFrame.new(0, 4.75, 0), rgb(90, 70, 64))
	part(model, "Chimney", Vector3.new(0.8, 1.4, 0.8), CFrame.new(0.9, 5.6, 0.9), rgb(70, 60, 58))
	part(model, "FireGlow", Vector3.new(2.0, 1.4, 0.1), CFrame.new(0, 1.9, -1.75), rgb(255, 120, 40), { CanCollide = false, Material = Enum.Material.Neon })
	part(model, "Glass", Vector3.new(2.4, 1.8, 0.1), CFrame.new(0, 1.9, -1.85), rgb(60, 40, 40), { CanCollide = false, Transparency = 0.5, Material = Enum.Material.Glass })
	part(model, "Frame", Vector3.new(2.8, 0.25, 0.2), CFrame.new(0, 3.0, -1.85), rgb(60, 50, 50), DECOR_ONLY)
	part(model, "Handle", Vector3.new(1.6, 0.2, 0.2), CFrame.new(0, 3.35, -1.95), rgb(200, 200, 205), { CanCollide = false, Material = Enum.Material.Metal })
	return model
end

local function buildStoveCauldron(item: Furniture.Item): Model
	local model = newObjectModel(item)
	local iron = rgb(46, 46, 54)
	for i = 0, 2 do
		local angle = math.rad(i * 120 + 30)
		part(model, "Leg", Vector3.new(0.35, 1.0, 0.35), CFrame.new(math.cos(angle) * 1.1, 0.5, math.sin(angle) * 1.1), iron)
	end
	local fire = part(model, "Fire", Vector3.new(1.4, 0.3, 1.4), CFrame.new(0, 0.35, 0), rgb(255, 120, 40), { CanCollide = false, Material = Enum.Material.Neon })
	local flames = Instance.new("Fire")
	flames.Size = 3
	flames.Heat = 2
	flames.Color = rgb(255, 140, 40)
	flames.SecondaryColor = rgb(255, 60, 20)
	flames.Parent = fire
	cylinderY(model, "Pot", 2.2, 3.2, Vector3.new(0, 2.1, 0), iron, { Material = Enum.Material.Metal })
	cylinderY(model, "Rim", 0.3, 3.5, Vector3.new(0, 3.25, 0), rgb(34, 34, 40), { Material = Enum.Material.Metal })
	cylinderY(model, "Soup", 0.1, 2.9, Vector3.new(0, 3.42, 0), rgb(120, 255, 90), { CanCollide = false, Material = Enum.Material.Neon })
	for i, offset in { Vector3.new(-0.6, 0, 0.3), Vector3.new(0.5, 0, -0.4), Vector3.new(0.2, 0, 0.8) } do
		ball(model, "Bubble" .. i, 0.45, Vector3.new(offset.X, 3.55, offset.Z), rgb(160, 255, 120), { CanCollide = false, Material = Enum.Material.Neon })
	end
	light(model:FindFirstChild("Soup") :: Instance, rgb(140, 255, 110), 1, 10)
	return model
end

-- Wok-Station: Gasbrenner mit großer Pfanne und Flammenring
local function buildStoveWok(item: Furniture.Item): Model
	local model = newObjectModel(item)
	local steel = rgb(60, 60, 64)
	part(model, "Body", Vector3.new(3.4, 2.6, 3.4), CFrame.new(0, 1.3, 0), steel, { Material = Enum.Material.Metal })
	part(model, "Top", Vector3.new(3.5, 0.25, 3.5), CFrame.new(0, 2.725, 0), rgb(40, 40, 44))
	cylinderY(model, "FlameRing", 0.2, 1.8, Vector3.new(0, 2.95, 0), rgb(255, 120, 40), { CanCollide = false, Material = Enum.Material.Neon })
	-- Pfanne: flache Schale aus zwei Zylindern
	cylinderY(model, "Pan", 0.35, 2.6, Vector3.new(0, 3.25, 0), rgb(30, 30, 34), { Material = Enum.Material.Metal })
	cylinderY(model, "PanInner", 0.1, 2.2, Vector3.new(0, 3.43, 0), rgb(200, 140, 70), DECOR_ONLY)
	part(model, "PanHandle", Vector3.new(0.25, 0.25, 1.6), CFrame.new(0, 3.35, -1.9), rgb(90, 60, 40), DECOR_ONLY)
	for i, offset in { Vector3.new(-0.5, 0, 0.3), Vector3.new(0.4, 0, -0.2), Vector3.new(0.1, 0, 0.6) } do
		ball(model, "Noodle" .. i, 0.4, Vector3.new(offset.X, 3.6, offset.Z), rgb(245, 220, 150), DECOR_ONLY)
	end
	part(model, "Stripe", Vector3.new(3.42, 0.4, 0.1), CFrame.new(0, 2.0, -1.73), rgb(255, 120, 40), { CanCollide = false, Material = Enum.Material.Neon })
	return model
end

-- Räucherkammer: hoher Holzschrank mit Schornstein und Rauch
local function buildStoveSmoker(item: Furniture.Item): Model
	local model = newObjectModel(item)
	part(model, "Body", Vector3.new(3.2, 5.0, 3.2), CFrame.new(0, 2.5, 0), rgb(110, 80, 60), { Material = Enum.Material.WoodPlanks })
	part(model, "Roof", Vector3.new(3.6, 0.4, 3.6), CFrame.new(0, 5.2, 0), rgb(60, 44, 36))
	local chimney = part(model, "Chimney", Vector3.new(0.7, 1.6, 0.7), CFrame.new(0.8, 6.2, 0.8), rgb(70, 64, 60))
	local smoke = Instance.new("Smoke")
	smoke.Color = rgb(200, 200, 200)
	smoke.Opacity = 0.15
	smoke.RiseVelocity = 3
	smoke.Size = 1.5
	smoke.Parent = chimney
	part(model, "Door", Vector3.new(2.4, 3.6, 0.15), CFrame.new(0, 2.3, -1.65), rgb(80, 56, 44), DECOR_ONLY)
	part(model, "Glow", Vector3.new(1.6, 0.4, 0.05), CFrame.new(0, 1.0, -1.75), rgb(255, 140, 60), { CanCollide = false, Material = Enum.Material.Neon })
	part(model, "Handle", Vector3.new(0.2, 0.8, 0.2), CFrame.new(0.9, 2.4, -1.8), rgb(200, 200, 205), { CanCollide = false, Material = Enum.Material.Metal })
	return model
end

-- Eis-Sarg: liegender Sarg mit Eisblöcken und kaltem Leuchten
local function buildStoveIce(item: Furniture.Item): Model
	local model = newObjectModel(item)
	local width = item.sizeX * CELL - 0.6
	part(model, "Body", Vector3.new(width, 2.6, 3.0), CFrame.new(0, 1.3, 0), rgb(200, 230, 255), { Material = Enum.Material.Ice })
	part(model, "Lid", Vector3.new(width + 0.2, 0.3, 3.2), CFrame.new(0, 2.75, 0.6) * CFrame.Angles(math.rad(-12), 0, 0), rgb(160, 200, 240), { Material = Enum.Material.Glass, Transparency = 0.3 })
	for i = 1, 4 do
		local x = -width / 2 + 0.8 + (i - 1) * (width - 1.6) / 3
		part(model, "IceCube", Vector3.new(0.8, 0.8, 0.8), CFrame.new(x, 3.0, -0.3) * CFrame.Angles(0, math.rad(i * 25), 0), rgb(220, 245, 255), { CanCollide = false, Material = Enum.Material.Glass, Transparency = 0.2 })
	end
	part(model, "Glow", Vector3.new(width - 0.4, 0.3, 0.1), CFrame.new(0, 0.6, -1.55), rgb(140, 220, 255), { CanCollide = false, Material = Enum.Material.Neon })
	part(model, "Cross", Vector3.new(0.3, 1.4, 0.05), CFrame.new(0, 1.5, -1.55), rgb(120, 160, 200), DECOR_ONLY)
	part(model, "CrossBar", Vector3.new(0.9, 0.3, 0.05), CFrame.new(0, 1.8, -1.55), rgb(120, 160, 200), DECOR_ONLY)
	return model
end

-- Labor: Tisch mit Reagenzgläsern, Kolben und Blitzkugel
local function buildStoveLab(item: Furniture.Item): Model
	local model = newObjectModel(item)
	local width = item.sizeX * CELL - 0.6
	part(model, "Body", Vector3.new(width, 2.8, 3.0), CFrame.new(0, 1.4, 0), rgb(180, 190, 200), { Material = Enum.Material.Metal })
	part(model, "Top", Vector3.new(width + 0.2, 0.25, 3.2), CFrame.new(0, 2.925, 0), rgb(40, 44, 50))
	local colors = { rgb(80, 255, 120), rgb(255, 80, 200), rgb(80, 200, 255) }
	for i, color in colors do
		local x = -width / 2 + 0.9 + (i - 1) * 0.7
		cylinderY(model, "Tube" .. i, 1.2, 0.35, Vector3.new(x, 3.65, 0.6), color, { CanCollide = false, Material = Enum.Material.Neon, Transparency = 0.2 })
	end
	ball(model, "Flask", 1.2, Vector3.new(0.6, 3.6, 0.2), rgb(80, 255, 120), { CanCollide = false, Material = Enum.Material.Neon, Transparency = 0.25 })
	cylinderY(model, "FlaskNeck", 0.8, 0.35, Vector3.new(0.6, 4.4, 0.2), rgb(200, 230, 230), { CanCollide = false, Material = Enum.Material.Glass, Transparency = 0.4 })
	local orb = ball(model, "Orb", 0.9, Vector3.new(width / 2 - 0.8, 4.2, 0.6), rgb(150, 220, 255), { CanCollide = false, Material = Enum.Material.Neon })
	cylinderY(model, "OrbStand", 1.0, 0.25, Vector3.new(width / 2 - 0.8, 3.5, 0.6), rgb(60, 60, 70), DECOR_ONLY)
	light(orb, rgb(150, 220, 255), 1, 10)
	part(model, "Panel", Vector3.new(width * 0.6, 1.2, 0.08), CFrame.new(0, 1.4, -1.53), rgb(60, 70, 80), DECOR_ONLY)
	part(model, "Stripe", Vector3.new(width, 0.3, 0.1), CFrame.new(0, 2.4, -1.55), rgb(80, 255, 120), { CanCollide = false, Material = Enum.Material.Neon })
	return model
end

---------------------------------------------------------------------
-- Theken & Kühlschrank
---------------------------------------------------------------------
local function buildCounter(item: Furniture.Item, marble: boolean): Model
	local model = newObjectModel(item)
	local width = item.sizeX * CELL - 0.6
	local bodyColor = if marble then rgb(64, 62, 76) else rgb(172, 112, 72)
	local topColor = if marble then rgb(240, 240, 246) else rgb(250, 236, 210)
	local panelColor = if marble then rgb(214, 176, 80) else rgb(200, 140, 96)
	part(model, "Body", Vector3.new(width, 3.0, 3.2), CFrame.new(0, 1.5, 0), bodyColor, if marble then nil else { Material = Enum.Material.Wood })
	part(model, "Top", Vector3.new(width + 0.2, 0.3, 3.4), CFrame.new(0, 3.15, 0), topColor, if marble then { Material = Enum.Material.Marble } else nil)
	local panels = item.sizeX * 2
	local panelWidth = (width - 0.4) / panels - 0.2
	for i = 1, panels do
		local x = -width / 2 + 0.2 + (i - 0.5) * (width - 0.4) / panels
		part(model, "Panel", Vector3.new(panelWidth, 2.0, 0.1), CFrame.new(x, 1.5, -1.65), panelColor, DECOR_ONLY)
	end
	return model
end

local function buildFridge(item: Furniture.Item): Model
	local model = newObjectModel(item)
	local white = rgb(222, 236, 236)
	part(model, "Body", Vector3.new(3.2, 6.6, 3.0), CFrame.new(0, 3.3, 0), white)
	part(model, "Seam", Vector3.new(3.22, 0.1, 0.1), CFrame.new(0, 4.6, -1.52), rgb(120, 140, 140), DECOR_ONLY)
	part(model, "HandleTop", Vector3.new(0.2, 1.0, 0.25), CFrame.new(1.2, 5.5, -1.65), rgb(140, 150, 156), DECOR_ONLY)
	part(model, "HandleBottom", Vector3.new(0.2, 1.6, 0.25), CFrame.new(1.2, 3.3, -1.65), rgb(140, 150, 156), DECOR_ONLY)
	-- Flicken und grüner Schleim
	part(model, "Patch", Vector3.new(0.9, 0.7, 0.05), CFrame.new(-0.7, 2.4, -1.53) * CFrame.Angles(0, 0, math.rad(12)), rgb(150, 200, 110), DECOR_ONLY)
	part(model, "Stitch", Vector3.new(1.1, 0.08, 0.06), CFrame.new(-0.7, 2.4, -1.57) * CFrame.Angles(0, 0, math.rad(-20)), rgb(60, 60, 60), DECOR_ONLY)
	part(model, "Slime", Vector3.new(1.4, 0.15, 1.0), CFrame.new(-0.6, 6.675, -0.6), rgb(130, 230, 80), { CanCollide = false, Material = Enum.Material.Neon })
	part(model, "Drip", Vector3.new(0.25, 0.6, 0.1), CFrame.new(-0.9, 6.3, -1.55), rgb(130, 230, 80), { CanCollide = false, Material = Enum.Material.Neon })
	return model
end

---------------------------------------------------------------------
-- Tische
---------------------------------------------------------------------
local WOOD = rgb(178, 118, 74)
local WOOD_DARK = rgb(120, 78, 50)

local function buildTableSmall(item: Furniture.Item): Model
	local model = newObjectModel(item)
	part(model, "Foot", Vector3.new(1.6, 0.15, 1.6), CFrame.new(0, 0.075, 0), WOOD_DARK)
	part(model, "Leg", Vector3.new(0.4, 2.55, 0.4), CFrame.new(0, 1.425, 0), WOOD_DARK)
	part(model, "Top", Vector3.new(3.0, 0.25, 3.0), CFrame.new(0, 2.825, 0), WOOD, { Material = Enum.Material.Wood })
	cylinderY(model, "Plate", 0.06, 1.0, Vector3.new(0, 2.98, 0), rgb(250, 250, 250), DECOR_ONLY)
	return model
end

local function buildTableLong(item: Furniture.Item): Model
	local model = newObjectModel(item)
	local width = item.sizeX * CELL - 1.0
	for _, x in { -width / 2 + 0.6, width / 2 - 0.6 } do
		part(model, "Foot", Vector3.new(0.8, 0.15, 2.2), CFrame.new(x, 0.075, 0), WOOD_DARK)
		part(model, "Leg", Vector3.new(0.4, 2.55, 0.4), CFrame.new(x, 1.425, 0), WOOD_DARK)
	end
	part(model, "Top", Vector3.new(width, 0.25, 3.0), CFrame.new(0, 2.825, 0), WOOD, { Material = Enum.Material.Wood })
	part(model, "Runner", Vector3.new(width - 0.6, 0.04, 1.0), CFrame.new(0, 2.97, 0), rgb(200, 70, 70), DECOR_ONLY)
	return model
end

local function buildTableRound(item: Furniture.Item): Model
	local model = newObjectModel(item)
	cylinderY(model, "Foot", 0.15, 1.8, Vector3.new(0, 0.075, 0), WOOD_DARK)
	cylinderY(model, "Leg", 2.55, 0.45, Vector3.new(0, 1.425, 0), WOOD_DARK)
	cylinderY(model, "Top", 0.25, 3.3, Vector3.new(0, 2.825, 0), rgb(150, 90, 60), { Material = Enum.Material.Wood })
	cylinderY(model, "Doily", 0.05, 2.2, Vector3.new(0, 2.975, 0), rgb(255, 252, 245), DECOR_ONLY)
	cylinderY(model, "Candle", 0.6, 0.25, Vector3.new(0, 3.3, 0), rgb(250, 240, 220), DECOR_ONLY)
	local flame = ball(model, "Flame", 0.25, Vector3.new(0, 3.72, 0), rgb(255, 190, 80), { CanCollide = false, Material = Enum.Material.Neon })
	light(flame, rgb(255, 190, 120), 0.8, 8)
	return model
end

---------------------------------------------------------------------
-- Stühle (Rückenlehne hinten = +Z, Sitzrichtung = Vorderseite -Z)
---------------------------------------------------------------------
local function addSeatPoint(base: Part, height: number)
	local attachment = Instance.new("Attachment")
	attachment.Name = "SeatPoint"
	attachment.Position = Vector3.new(0, height - BASE_HEIGHT / 2, 0)
	attachment.Parent = base
end

local function buildChair(item: Furniture.Item, cushion: boolean): Model
	local model, base = newObjectModel(item)
	local wood = if cushion then rgb(140, 90, 60) else WOOD
	for _, x in { -0.85, 0.85 } do
		for _, z in { -0.85, 0.85 } do
			part(model, "Leg", Vector3.new(0.3, 1.6, 0.3), CFrame.new(x, 0.8, z), wood)
		end
	end
	part(model, "Seat", Vector3.new(2.2, 0.3, 2.2), CFrame.new(0, 1.75, 0), wood, { Material = Enum.Material.Wood })
	part(model, "Back", Vector3.new(2.2, 2.0, 0.3), CFrame.new(0, 2.9, 0.95), wood, { Material = Enum.Material.Wood })
	if cushion then
		part(model, "Cushion", Vector3.new(2.0, 0.25, 2.0), CFrame.new(0, 2.025, -0.05), rgb(214, 70, 80), { Material = Enum.Material.Fabric })
		part(model, "BackCushion", Vector3.new(1.8, 1.5, 0.2), CFrame.new(0, 3.0, 0.7), rgb(214, 70, 80), { Material = Enum.Material.Fabric, CanCollide = false })
	end
	addSeatPoint(base, if cushion then 2.15 else 1.9)
	return model
end

local function buildChairCoffin(item: Furniture.Item): Model
	local model, base = newObjectModel(item)
	local coffin = rgb(78, 54, 66)
	part(model, "Box", Vector3.new(2.4, 1.6, 2.4), CFrame.new(0, 0.8, 0), coffin, { Material = Enum.Material.WoodPlanks })
	part(model, "Cushion", Vector3.new(2.2, 0.3, 2.0), CFrame.new(0, 1.75, -0.1), rgb(170, 30, 50), { Material = Enum.Material.Fabric })
	part(model, "Back", Vector3.new(2.4, 3.4, 0.5), CFrame.new(0, 3.3, 0.95), coffin, { Material = Enum.Material.WoodPlanks })
	part(model, "Lining", Vector3.new(2.0, 3.0, 0.1), CFrame.new(0, 3.3, 0.65), rgb(170, 30, 50), { Material = Enum.Material.Fabric, CanCollide = false })
	part(model, "CrossV", Vector3.new(0.3, 1.4, 0.1), CFrame.new(0, 3.9, 0.55), rgb(230, 190, 80), { Material = Enum.Material.Metal, CanCollide = false })
	part(model, "CrossH", Vector3.new(1.0, 0.3, 0.1), CFrame.new(0, 4.2, 0.55), rgb(230, 190, 80), { Material = Enum.Material.Metal, CanCollide = false })
	addSeatPoint(base, 1.9)
	return model
end

---------------------------------------------------------------------
-- Deko
---------------------------------------------------------------------
local function buildPlant(item: Furniture.Item): Model
	local model = newObjectModel(item)
	part(model, "Pot", Vector3.new(1.8, 1.4, 1.8), CFrame.new(0, 0.7, 0), rgb(204, 112, 72))
	part(model, "Soil", Vector3.new(1.6, 0.1, 1.6), CFrame.new(0, 1.45, 0), rgb(90, 60, 40), DECOR_ONLY)
	part(model, "Stem", Vector3.new(0.35, 1.4, 0.35), CFrame.new(0, 2.2, 0), rgb(70, 130, 60), DECOR_ONLY)
	part(model, "LeafLeft", Vector3.new(1.4, 0.1, 0.6), CFrame.new(-0.6, 2.0, 0) * CFrame.Angles(0, 0, math.rad(25)), rgb(90, 170, 70), DECOR_ONLY)
	part(model, "LeafRight", Vector3.new(1.4, 0.1, 0.6), CFrame.new(0.6, 2.2, 0) * CFrame.Angles(0, 0, math.rad(-25)), rgb(90, 170, 70), DECOR_ONLY)
	ball(model, "Head", 2.0, Vector3.new(0, 3.6, 0), rgb(116, 194, 84))
	part(model, "Lips", Vector3.new(1.4, 0.35, 0.3), CFrame.new(0, 3.45, -0.85), rgb(220, 50, 70), DECOR_ONLY)
	for _, x in { -0.4, 0, 0.4 } do
		part(model, "Tooth", Vector3.new(0.22, 0.25, 0.1), CFrame.new(x, 3.72, -0.98), rgb(255, 255, 250), DECOR_ONLY)
	end
	return model
end

local function buildLamp(item: Furniture.Item): Model
	local model = newObjectModel(item)
	part(model, "Foot", Vector3.new(1.4, 0.2, 1.4), CFrame.new(0, 0.1, 0), rgb(60, 50, 50))
	part(model, "Pole", Vector3.new(0.25, 4.8, 0.25), CFrame.new(0, 2.6, 0), rgb(60, 50, 50))
	local shade = part(model, "Shade", Vector3.new(1.8, 1.2, 1.8), CFrame.new(0, 5.6, 0), rgb(255, 214, 150), { Material = Enum.Material.Neon, Transparency = 0.15 })
	light(shade, rgb(255, 210, 150), 1.4, 16)
	return model
end

local function buildPumpkin(item: Furniture.Item): Model
	local model = newObjectModel(item)
	local body = ball(model, "Pumpkin", 2.4, Vector3.new(0, 1.2, 0), rgb(240, 132, 36))
	part(model, "Stem", Vector3.new(0.3, 0.6, 0.3), CFrame.new(0, 2.65, 0), rgb(80, 120, 50), DECOR_ONLY)
	local glow = { CanCollide = false, Material = Enum.Material.Neon }
	part(model, "EyeLeft", Vector3.new(0.45, 0.45, 0.1), CFrame.new(-0.45, 1.5, -1.07), rgb(255, 230, 90), glow)
	part(model, "EyeRight", Vector3.new(0.45, 0.45, 0.1), CFrame.new(0.45, 1.5, -1.07), rgb(255, 230, 90), glow)
	part(model, "Mouth", Vector3.new(1.1, 0.25, 0.1), CFrame.new(0, 0.9, -1.1), rgb(255, 230, 90), glow)
	light(body, rgb(255, 160, 60), 1, 10)
	return model
end

local function buildTombstone(item: Furniture.Item): Model
	local model = newObjectModel(item)
	local stone = rgb(150, 150, 160)
	part(model, "Plinth", Vector3.new(2.6, 0.4, 1.4), CFrame.new(0, 0.2, 0), rgb(110, 110, 120), { Material = Enum.Material.Slate })
	local slab = part(model, "Stone", Vector3.new(2.2, 2.4, 0.6), CFrame.new(0, 1.6, 0), stone, { Material = Enum.Material.Slate })
	cylinderZ(model, "Top", 0.6, 2.2, Vector3.new(0, 2.8, 0), stone, { Material = Enum.Material.Slate })
	part(model, "Grass", Vector3.new(1.0, 0.3, 0.4), CFrame.new(-0.6, 0.55, -0.6), rgb(90, 170, 70), DECOR_ONLY)

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = slab
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 0.6)
	label.Position = UDim2.fromScale(0, 0.2)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.Text = "R.I.P."
	label.TextColor3 = rgb(70, 70, 80)
	label.Parent = gui
	return model
end

local function buildBookshelf(item: Furniture.Item): Model
	local model = newObjectModel(item)
	local wood = rgb(96, 64, 50)
	part(model, "Back", Vector3.new(3.2, 5.0, 0.2), CFrame.new(0, 2.5, 0.6), wood, { Material = Enum.Material.Wood })
	part(model, "SideLeft", Vector3.new(0.2, 5.0, 1.2), CFrame.new(-1.5, 2.5, -0.1), wood, { Material = Enum.Material.Wood })
	part(model, "SideRight", Vector3.new(0.2, 5.0, 1.2), CFrame.new(1.5, 2.5, -0.1), wood, { Material = Enum.Material.Wood })
	local bookColors = {
		rgb(200, 70, 70),
		rgb(70, 120, 200),
		rgb(110, 180, 90),
		rgb(230, 190, 70),
		rgb(150, 90, 180),
		rgb(240, 140, 60),
	}
	local shelfHeights = { 0.1, 1.7, 3.3, 4.9 }
	for shelfIndex, y in shelfHeights do
		part(model, "Shelf", Vector3.new(2.8, 0.2, 1.2), CFrame.new(0, y, -0.1), wood, { Material = Enum.Material.Wood })
		if shelfIndex < #shelfHeights then
			local x = -1.2
			for bookIndex = 1, 6 do
				local height = 0.9 + ((bookIndex * 7 + shelfIndex * 3) % 4) * 0.12
				local color = bookColors[(bookIndex + shelfIndex) % #bookColors + 1]
				part(model, "Book", Vector3.new(0.34, height, 0.9), CFrame.new(x + 0.17, y + 0.1 + height / 2, -0.15), color, DECOR_ONLY)
				x += 0.4
			end
		end
	end
	return model
end

---------------------------------------------------------------------
-- Zombie-Lounge (Attachments "RestPoint" mit Attribut Pose = "Lie" | "Sit")
---------------------------------------------------------------------
local function addRestPoint(base: Part, position: Vector3, pose: string)
	local attachment = Instance.new("Attachment")
	attachment.Name = "RestPoint"
	attachment.Position = position - Vector3.new(0, BASE_HEIGHT / 2, 0)
	attachment:SetAttribute("Pose", pose)
	attachment.Parent = base
end

local function buildLoungeCoffin(item: Furniture.Item): Model
	local model, base = newObjectModel(item)
	local depth = item.sizeZ * CELL - 0.8
	local wood = rgb(84, 58, 70)
	part(model, "Box", Vector3.new(3.2, 1.4, depth), CFrame.new(0, 0.7, 0), wood, { Material = Enum.Material.WoodPlanks })
	part(model, "Lining", Vector3.new(2.8, 0.2, depth - 0.4), CFrame.new(0, 1.5, 0), rgb(170, 30, 50), { Material = Enum.Material.Fabric, CanCollide = false })
	part(model, "Pillow", Vector3.new(2.0, 0.4, 1.0), CFrame.new(0, 1.8, depth / 2 - 0.9), rgb(250, 240, 230), { Material = Enum.Material.Fabric, CanCollide = false })
	-- Aufgeklappter Deckel hinten
	part(model, "Lid", Vector3.new(3.2, 2.6, 0.3), CFrame.new(0, 2.7, depth / 2 + 0.05), wood, { Material = Enum.Material.WoodPlanks })
	part(model, "Cross", Vector3.new(0.3, 1.4, 0.1), CFrame.new(0, 2.9, depth / 2 - 0.15), rgb(230, 190, 80), DECOR_ONLY)
	addRestPoint(base, Vector3.new(0, 1.7, 0), "Lie")
	return model
end

local function buildLoungeSofa(item: Furniture.Item): Model
	local model, base = newObjectModel(item)
	local width = item.sizeX * CELL - 0.6
	local velvet = rgb(110, 40, 90)
	part(model, "Seat", Vector3.new(width, 1.6, 3.0), CFrame.new(0, 0.8, -0.1), velvet, { Material = Enum.Material.Fabric })
	part(model, "Back", Vector3.new(width, 2.4, 0.7), CFrame.new(0, 2.8, 1.05), velvet, { Material = Enum.Material.Fabric })
	for _, side in { -1, 1 } do
		part(model, "Arm", Vector3.new(0.6, 1.0, 3.0), CFrame.new(side * (width / 2 - 0.3), 2.1, -0.1), rgb(80, 30, 66), { Material = Enum.Material.Fabric })
	end
	addRestPoint(base, Vector3.new(-width / 4, 1.6, -0.2), "Sit")
	addRestPoint(base, Vector3.new(width / 4, 1.6, -0.2), "Sit")
	return model
end

---------------------------------------------------------------------
-- Grabsteine
---------------------------------------------------------------------
local function buildGrave(item: Furniture.Item, stoneColor: Color3, text: string, extra: ((Model) -> ())?): Model
	local model = newObjectModel(item)
	part(model, "Mound", Vector3.new(3.0, 0.5, 3.0), CFrame.new(0, 0.25, 0), rgb(110, 84, 60), { Material = Enum.Material.Ground })
	local slab = part(model, "Stone", Vector3.new(2.4, 2.6, 0.7), CFrame.new(0, 0.5 + 1.3, 0.8), stoneColor, { Material = Enum.Material.Slate })
	cylinderZ(model, "Top", 0.7, 2.4, Vector3.new(0, 3.1, 0.8), stoneColor, { Material = Enum.Material.Slate })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = slab
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 0.7)
	label.Position = UDim2.fromScale(0, 0.15)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = rgb(40, 40, 50)
	label.Parent = gui
	if extra then
		extra(model)
	end
	return model
end

local function buildGraveRest(item: Furniture.Item): Model
	return buildGrave(item, rgb(150, 170, 200), "Zzz", function(model)
		local glow = ball(model, "Glow", 0.6, Vector3.new(0, 4.0, 0.8), rgb(140, 190, 255), { CanCollide = false, Material = Enum.Material.Neon })
		light(glow, rgb(140, 190, 255), 0.8, 8)
	end)
end

local function buildGravePower(item: Furniture.Item): Model
	return buildGrave(item, rgb(170, 110, 100), "STARK", function(model)
		for _, x in { -1.2, 1.2 } do
			part(model, "Torch", Vector3.new(0.25, 2.0, 0.25), CFrame.new(x, 1.5, -0.8), rgb(90, 60, 40), DECOR_ONLY)
			local flame = ball(model, "Flame", 0.5, Vector3.new(x, 2.7, -0.8), rgb(255, 120, 40), { CanCollide = false, Material = Enum.Material.Neon })
			light(flame, rgb(255, 140, 60), 0.7, 8)
		end
	end)
end

local function buildGraveFrost(item: Furniture.Item): Model
	return buildGrave(item, rgb(190, 225, 245), "BRRR", function(model)
		local ice = { CanCollide = false, Material = Enum.Material.Ice, Transparency = 0.2 }
		part(model, "Crystal1", Vector3.new(0.5, 1.6, 0.5), CFrame.new(-1.1, 1.2, -0.7) * CFrame.Angles(0, 0, math.rad(15)), rgb(170, 220, 255), ice)
		part(model, "Crystal2", Vector3.new(0.4, 1.1, 0.4), CFrame.new(1.1, 1.0, -0.6) * CFrame.Angles(0, 0, math.rad(-20)), rgb(170, 220, 255), ice)
		part(model, "Snow", Vector3.new(2.6, 0.2, 1.0), CFrame.new(0, 3.55, 0.8), rgb(250, 252, 255), DECOR_ONLY)
	end)
end

---------------------------------------------------------------------
-- Technik & Haustiere
---------------------------------------------------------------------
local function buildGenerator(item: Furniture.Item): Model
	local model = newObjectModel(item)
	local metal = rgb(110, 116, 124)
	part(model, "Housing", Vector3.new(3.2, 1.0, 3.2), CFrame.new(0, 0.5, 0), metal, { Material = Enum.Material.DiamondPlate })
	cylinderY(model, "Tank", 3.0, 2.2, Vector3.new(0, 2.5, 0.2), rgb(180, 240, 160), { Material = Enum.Material.Glass, Transparency = 0.5 })
	local liquid = cylinderY(model, "Liquid", 2.0, 1.9, Vector3.new(0, 2.0, 0.2), rgb(120, 255, 90), { CanCollide = false, Material = Enum.Material.Neon })
	cylinderY(model, "Lid", 0.4, 2.4, Vector3.new(0, 4.2, 0.2), metal, { Material = Enum.Material.Metal })
	part(model, "Pipe", Vector3.new(0.3, 2.6, 0.3), CFrame.new(1.3, 2.3, 1.2), rgb(150, 100, 60), { CanCollide = false, Material = Enum.Material.Metal })
	part(model, "PipeTop", Vector3.new(1.3, 0.3, 0.3), CFrame.new(0.8, 3.75, 1.2), rgb(150, 100, 60), { CanCollide = false, Material = Enum.Material.Metal })
	part(model, "Gauge", Vector3.new(0.8, 0.8, 0.1), CFrame.new(-0.8, 0.6, -1.65), rgb(250, 250, 240), DECOR_ONLY)
	light(liquid, rgb(130, 255, 100), 1, 10)
	return model
end

local function buildPetCat(item: Furniture.Item): Model
	local model = newObjectModel(item)
	local fur = rgb(130, 150, 120)
	part(model, "Cushion", Vector3.new(2.6, 0.4, 2.6), CFrame.new(0, 0.2, 0), rgb(200, 70, 80), { Material = Enum.Material.Fabric })
	part(model, "Body", Vector3.new(1.2, 1.0, 1.8), CFrame.new(0, 0.9, 0.2), fur)
	part(model, "Head", Vector3.new(1.1, 0.9, 0.9), CFrame.new(0, 1.6, -0.6), fur)
	for _, x in { -0.35, 0.35 } do
		part(model, "Ear", Vector3.new(0.3, 0.4, 0.2), CFrame.new(x, 2.2, -0.6), fur, DECOR_ONLY)
		part(model, "Eye", Vector3.new(0.2, 0.2, 0.05), CFrame.new(x * 0.8, 1.7, -1.07), rgb(255, 230, 60), { CanCollide = false, Material = Enum.Material.Neon })
	end
	part(model, "Tail", Vector3.new(0.25, 0.25, 1.2), CFrame.new(0.4, 1.2, 1.5) * CFrame.Angles(math.rad(30), 0, 0), fur, DECOR_ONLY)
	part(model, "Stitches", Vector3.new(0.05, 0.6, 0.08), CFrame.new(0.61, 0.9, 0.2), rgb(40, 40, 40), DECOR_ONLY)
	model:SetAttribute("Bob", true)
	return model
end

local function buildPetBat(item: Furniture.Item): Model
	local model = newObjectModel(item)
	local wood = rgb(90, 60, 45)
	part(model, "Foot", Vector3.new(1.6, 0.2, 1.6), CFrame.new(0, 0.1, 0), wood)
	part(model, "Pole", Vector3.new(0.3, 4.6, 0.3), CFrame.new(0, 2.5, 0), wood)
	part(model, "Bar", Vector3.new(2.0, 0.25, 0.25), CFrame.new(0, 4.8, 0), wood)
	local dark = rgb(60, 50, 70)
	ball(model, "Body", 0.9, Vector3.new(0.6, 4.1, 0), dark, DECOR_ONLY)
	for _, side in { -1, 1 } do
		part(model, "Wing", Vector3.new(0.7, 0.9, 0.08), CFrame.new(0.6 + side * 0.5, 4.1, 0) * CFrame.Angles(0, 0, math.rad(side * 25)), dark, DECOR_ONLY)
	end
	part(model, "Eyes", Vector3.new(0.4, 0.12, 0.05), CFrame.new(0.6, 3.95, -0.45), rgb(255, 60, 60), { CanCollide = false, Material = Enum.Material.Neon })
	model:SetAttribute("Bob", true)
	return model
end

---------------------------------------------------------------------
-- Zuordnung Modellname -> Builder
---------------------------------------------------------------------
local BUILDERS: { [string]: (Furniture.Item) -> Model } = {
	Stove_Basic = buildStoveBasic,
	Stove_Grill = buildStoveGrill,
	Stove_Fryer = buildStoveFryer,
	Stove_Oven = buildStoveOven,
	Stove_Cauldron = buildStoveCauldron,
	Stove_Wok = buildStoveWok,
	Stove_Smoker = buildStoveSmoker,
	Stove_Ice = buildStoveIce,
	Stove_Lab = buildStoveLab,
	Counter_Basic = function(item)
		return buildCounter(item, false)
	end,
	Counter_Marble = function(item)
		return buildCounter(item, true)
	end,
	Fridge_Basic = buildFridge,
	Table_Small = buildTableSmall,
	Table_Long = buildTableLong,
	Table_Round = buildTableRound,
	Chair_Wood = function(item)
		return buildChair(item, false)
	end,
	Chair_Cushion = function(item)
		return buildChair(item, true)
	end,
	Chair_Coffin = buildChairCoffin,
	Deco_Plant = buildPlant,
	Deco_Lamp = buildLamp,
	Deco_Pumpkin = buildPumpkin,
	Deco_Tombstone = buildTombstone,
	Deco_Bookshelf = buildBookshelf,
	Lounge_Coffin = buildLoungeCoffin,
	Lounge_Sofa = buildLoungeSofa,
	Grave_Rest = buildGraveRest,
	Grave_Power = buildGravePower,
	Grave_Frost = buildGraveFrost,
	Util_Generator = buildGenerator,
	Pet_Cat = buildPetCat,
	Pet_Bat = buildPetBat,
}

-- Notfall-Platzhalter: bunter Block, falls ein Builder fehlt
local function buildFallback(item: Furniture.Item): Model
	local model = newObjectModel(item)
	part(model, "Block", Vector3.new(item.sizeX * CELL - 0.8, 2.5, item.sizeZ * CELL - 0.8), CFrame.new(0, 1.25, 0), rgb(255, 0, 200))
	return model
end

-- Farbvariante (item.tint): Teile in der Farbe des größten sichtbaren Teils bekommen die Hauptfarbe,
-- Leuchtteile (Neon) die Leuchtfarbe. So sehen Herde/Tische/Deko derselben Bauart verschieden aus.
local function applyTint(model: Model, item: Furniture.Item)
	local tint = item.tint
	if not tint then
		return
	end
	local largest: BasePart? = nil
	local largestVolume = 0
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Transparency < 1 and descendant.Material ~= Enum.Material.Neon then
			local volume = descendant.Size.X * descendant.Size.Y * descendant.Size.Z
			if volume > largestVolume then
				largest = descendant
				largestVolume = volume
			end
		end
	end
	local mainColor = if largest then largest.Color else nil
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Transparency < 1 then
			if descendant.Material == Enum.Material.Neon then
				if tint[2] then
					descendant.Color = tint[2]
				end
			elseif mainColor and descendant.Color == mainColor then
				descendant.Color = tint[1]
			end
		elseif descendant:IsA("PointLight") and tint[2] then
			descendant.Color = tint[2]
		end
	end
end

-- Maximale Höhe eigener Modelle (Figuren sind ca. 5 Studs hoch)
local MAX_HEIGHT: { [string]: number } = {
	Stove = 4.5,
	Counter = 3.6,
	Fridge = 7,
	Table = 3.2,
	Chair = 4.5,
	Decor = 7,
}

-- Einheitliche Arbeitshöhe: Herde und Theken, die nach dem Einpassen niedriger sind (z. B. ein flacher
-- Grill aus Meshy), bekommen einen Unterschrank – so ist die Kochfläche überall gleich hoch.
local WORK_HEIGHT: { [string]: number } = {
	Stove = 3.6,
	Counter = 3.2,
}

-- Exakte Endhöhe: Herde werden nach dem Einpassen senkrecht auf genau diese Höhe gezogen
-- (nur ein paar Prozent, man sieht keine Verzerrung) – so stehen alle Herde bündig nebeneinander.
local EXACT_HEIGHT: { [string]: number } = {
	Stove = 4.2,
}

-- Modell nur in der Höhe strecken/stauchen (Unterkante bleibt, wo sie ist)
local function stretchHeight(model: Model, bottomY: number, factor: number)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			local cf, size = descendant.CFrame, descendant.Size
			-- welche eigene Achse des Teils zeigt nach oben?
			local x, y, z = math.abs(cf.RightVector.Y), math.abs(cf.UpVector.Y), math.abs(cf.LookVector.Y)
			if y >= x and y >= z then
				size = Vector3.new(size.X, size.Y * factor, size.Z)
			elseif x >= z then
				size = Vector3.new(size.X * factor, size.Y, size.Z)
			else
				size = Vector3.new(size.X, size.Y, size.Z * factor)
			end
			local position = cf.Position
			local newPosition = Vector3.new(position.X, bottomY + (position.Y - bottomY) * factor, position.Z)
			descendant.Size = size
			descendant.CFrame = cf.Rotation + newPosition
		end
	end
end

-- Hauptfarbe eines Modells (größtes sichtbares Teil)
local function mainColorOf(model: Model): Color3
	local best: BasePart? = nil
	local bestVolume = 0
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Transparency < 1 then
			local volume = descendant.Size.X * descendant.Size.Y * descendant.Size.Z
			if volume > bestVolume then
				best, bestVolume = descendant, volume
			end
		end
	end
	return if best then best.Color else Color3.fromRGB(90, 90, 100)
end

-- Unterschrank unter ein zu niedriges Modell bauen. bottomY = Bodenhöhe, height = Schrankhöhe
local function addCabinet(model: Model, center: Vector3, width: number, depth: number, bottomY: number, height: number)
	local color = mainColorOf(model):Lerp(Color3.fromRGB(30, 28, 34), 0.35)
	local cabinet = Instance.new("Model")
	cabinet.Name = "Cabinet"
	local function piece(name: string, size: Vector3, offset: Vector3, partColor: Color3, material: Enum.Material?)
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.CFrame = CFrame.new(center.X + offset.X, bottomY + offset.Y, center.Z + offset.Z)
		part.Color = partColor
		part.Material = material or Enum.Material.SmoothPlastic
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Anchored = true
		part.Parent = cabinet
		return part
	end
	-- Korpus, Sockel und Deckplatte
	piece("Body", Vector3.new(width, height, depth), Vector3.new(0, height / 2, 0), color)
	piece("Plinth", Vector3.new(width - 0.2, 0.3, depth - 0.2), Vector3.new(0, 0.15, -0.05), color:Lerp(Color3.new(0, 0, 0), 0.4))
	piece("Top", Vector3.new(width + 0.15, 0.2, depth + 0.15), Vector3.new(0, height - 0.1, 0), color:Lerp(Color3.new(1, 1, 1), 0.15))
	-- Tür vorne (-Z) mit Griff
	if height > 1 then
		local doorHeight = height - 0.9
		piece("Door", Vector3.new(width - 0.6, doorHeight, 0.12), Vector3.new(0, 0.45 + doorHeight / 2, -depth / 2 - 0.05), color:Lerp(Color3.new(1, 1, 1), 0.08))
		piece("Handle", Vector3.new(math.min(1.2, width * 0.4), 0.18, 0.18), Vector3.new(0, 0.45 + doorHeight - 0.35, -depth / 2 - 0.18), Color3.fromRGB(200, 170, 90), Enum.Material.Metal)
	end
	cabinet.Parent = model
end

-- Eigenes Modell ohne Grundplatte (z. B. direkt aus Meshy/Blender importiert) spielfertig machen:
-- aufrecht ausrichten wie im Workspace, auf die Grundfläche verkleinern, unsichtbare "Base" darunter legen
local function normalizeCustomModel(model: Model, item: Furniture.Item): Part?
	if not model:FindFirstChildWhichIsA("BasePart", true) then
		return nil
	end
	-- Drehpunkt an den Welt-Achsen ausrichten (das Mesh selbst ist oft um 90° verdreht gespeichert)
	model.WorldPivot = CFrame.new(model:GetPivot().Position)
	local _, size = model:GetBoundingBox()
	local maxWidth = item.sizeX * CELL - 0.4
	local maxDepth = item.sizeZ * CELL - 0.4
	local maxHeight = MAX_HEIGHT[item.objectType] or 5
	local factor = math.min(maxWidth / math.max(size.X, 0.01), maxDepth / math.max(size.Z, 0.01), maxHeight / math.max(size.Y, 0.01))
	if math.abs(factor - 1) > 0.001 then
		model:ScaleTo(model:GetScale() * factor)
	end
	local boxCFrame, boxSize = model:GetBoundingBox()
	-- zu niedrig für die Arbeitshöhe? Anheben und Unterschrank darunter
	local workHeight = WORK_HEIGHT[item.objectType]
	if workHeight and boxSize.Y < workHeight - 0.3 then
		local lift = workHeight - boxSize.Y
		model:PivotTo(model:GetPivot() + Vector3.new(0, lift, 0))
		local bottomY = boxCFrame.Position.Y - boxSize.Y / 2
		addCabinet(
			model,
			boxCFrame.Position,
			math.clamp(boxSize.X * 0.92, maxWidth * 0.6, maxWidth),
			math.clamp(boxSize.Z * 0.92, maxDepth * 0.6, maxDepth),
			bottomY,
			lift
		)
		boxCFrame, boxSize = model:GetBoundingBox()
	end
	-- alle Herde exakt gleich hoch
	local exact = EXACT_HEIGHT[item.objectType]
	if exact and boxSize.Y > 0.5 and math.abs(boxSize.Y - exact) > 0.01 then
		local factor = math.clamp(exact / boxSize.Y, 0.75, 1.35)
		stretchHeight(model, boxCFrame.Position.Y - boxSize.Y / 2, factor)
		boxCFrame, boxSize = model:GetBoundingBox()
	end
	local base = Instance.new("Part")
	base.Name = "Base"
	base.Size = Vector3.new(item.sizeX * CELL - 0.2, BASE_HEIGHT, item.sizeZ * CELL - 0.2)
	base.CFrame = CFrame.new(boxCFrame.Position.X, boxCFrame.Position.Y - boxSize.Y / 2 + BASE_HEIGHT / 2, boxCFrame.Position.Z)
	base.Transparency = 1
	base.CanCollide = false
	base.Anchored = true
	base.Parent = model
	model.PrimaryPart = base
	return base
end

-- Ergänzt fehlende Struktur (wichtig für ausgetauschte Assets)
local function ensureStructure(model: Model, item: Furniture.Item)
	local base = model.PrimaryPart
	-- Nur eine Grundplatte namens "Base" zählt. Ein importiertes Mesh als PrimaryPart wird ignoriert,
	-- sonst steht das Modell riesig und verdreht im Café.
	if base and base.Name ~= "Base" then
		model.PrimaryPart = nil
		base = nil
	end
	if not base then
		local named = model:FindFirstChild("Base")
		if named and named:IsA("BasePart") then
			base = named
			model.PrimaryPart = named
		else
			base = normalizeCustomModel(model, item)
		end
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
		end
	end
	if base and not base:FindFirstChild("InteractionPoint") then
		local attachment = Instance.new("Attachment")
		attachment.Name = "InteractionPoint"
		attachment.Position = Vector3.new(0, -base.Size.Y / 2, -(item.sizeZ * CELL / 2 + CELL / 2))
		attachment.Parent = base
	end
end

---------------------------------------------------------------------
-- Öffentliche API
---------------------------------------------------------------------

-- Neues Modell für eine Item-Id (ungeparentet, noch nicht positioniert)
function ModelFactory.Create(itemId: string): Model?
	local item = Furniture.Items[itemId]
	if not item then
		warn("[ModelFactory] Unbekannte Item-Id: " .. tostring(itemId))
		return nil
	end
	-- Eigenes Modell: zuerst genau für dieses Objekt (Assets/Furniture/<itemId>, z. B. "stove_iron"),
	-- dann für alle Objekte derselben Bauart (Assets/Furniture/<item.model>, z. B. "Stove_Basic")
	local assetName = if AssetLoader.Find("Furniture", itemId) then itemId else item.model
	local model = AssetLoader.CloneOr("Furniture", assetName, function()
		local builder = BUILDERS[item.model] or buildFallback
		local built = builder(item)
		applyTint(built, item)
		return built
	end)
	ensureStructure(model, item)
	model:SetAttribute("ItemId", itemId)
	model:SetAttribute("ObjectType", item.objectType)
	if item.stoveType then
		model:SetAttribute("StoveType", item.stoveType)
	end
	return model
end

-- CFrame der Grundflächen-Mitte (auf Bodenhöhe) inkl. Drehung
function ModelFactory.GetTargetCFrame(origin: CFrame, itemId: string, x: number, z: number, rot: number): CFrame
	local item = Furniture.Items[itemId]
	local sizeX = if item then item.sizeX else 1
	local sizeZ = if item then item.sizeZ else 1
	local footprintX, footprintZ = GridUtil.RotatedSize(sizeX, sizeZ, rot)
	return GridUtil.CellCenter(origin, x, z, footprintX, footprintZ) * GridUtil.RotationCFrame(rot)
end

-- Stellt ein Modell auf seine Grid-Position
function ModelFactory.PlaceAt(model: Model, origin: CFrame, itemId: string, x: number, z: number, rot: number)
	local base = model.PrimaryPart
	local offset = if base then base.Size.Y / 2 else 0
	model:PivotTo(ModelFactory.GetTargetCFrame(origin, itemId, x, z, rot) * CFrame.new(0, offset, 0))
end

return ModelFactory
