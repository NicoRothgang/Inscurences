--!strict
--[[
	RigBuilder  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Models/RigBuilder

	Baut einfache R6-Block-Figuren für Gäste, Zombies und Raid-Gegner – komplett aus Parts,
	ohne Assets. Animationen laufen prozedural im Client (NPCController setzt Motor6D.Transform).

	Eigene Figur: Model "ZombieBody" (und optional "GuestBody" für Gäste) in
	ReplicatedStorage/Assets/Characters mit den Teilen Head, Torso, Left Arm, Right Arm,
	Left Leg, Right Leg (+ Details "<Teil>_<Name>"). Siehe applyCustomBody.

	Austauschbar: Liegt ein Model "NPCRig" in ReplicatedStorage/Assets/Characters, wird es
	als Grundlage geklont. Es muss ein R6-Rig sein (HumanoidRootPart, Torso, Head,
	"Left Arm", "Right Arm", "Left Leg", "Right Leg", Motor6Ds mit Standardnamen).

	Aussehen (appearance):
	  { skin: Color3, shirt: Color3, pants: Color3, hair: Color3?, hat: string?,
	    zombie: boolean?, scale: number? }
]]

local AssetLoader = require(script.Parent.Parent.Util.AssetLoader)

export type Appearance = {
	skin: Color3,
	shirt: Color3,
	pants: Color3,
	hair: Color3?,
	hat: string?,
	zombie: boolean?,
	scale: number?,
	profession: string?, -- Beruf: eigenes Modell Guest_<id> / Zombie_<id>, falls vorhanden
	professionHat: boolean?, -- trägt den Berufshut (den hat ein eigenes Berufs-Modell schon selbst)
}

local RigBuilder = {}

local HALF_PI = math.pi / 2

local function newPart(name: string, size: Vector3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = Enum.Material.SmoothPlastic
	part.CanCollide = false
	part.CanTouch = false
	part.Parent = parent
	return part
end

local function motor(name: string, part0: BasePart, part1: BasePart, c0: CFrame, c1: CFrame)
	local joint = Instance.new("Motor6D")
	joint.Name = name
	joint.Part0 = part0
	joint.Part1 = part1
	joint.C0 = c0
	joint.C1 = c1
	joint.Parent = part0
end

local function buildBaseRig(): Model
	local model = Instance.new("Model")
	model.Name = "NPC"

	local root = newPart("HumanoidRootPart", Vector3.new(2, 2, 1), model)
	root.Transparency = 1
	local torso = newPart("Torso", Vector3.new(2, 2, 1), model)
	torso.CanCollide = true
	local head = newPart("Head", Vector3.new(2, 1, 1), model)
	head.CanCollide = true
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	mesh.Parent = head
	local face = Instance.new("Decal")
	face.Name = "face"
	face.Face = Enum.NormalId.Front
	face.Texture = "rbxasset://textures/face.png"
	face.Parent = head

	local leftArm = newPart("Left Arm", Vector3.new(1, 2, 1), model)
	local rightArm = newPart("Right Arm", Vector3.new(1, 2, 1), model)
	local leftLeg = newPart("Left Leg", Vector3.new(1, 2, 1), model)
	local rightLeg = newPart("Right Leg", Vector3.new(1, 2, 1), model)

	root.CFrame = CFrame.new(0, 3, 0)
	torso.CFrame = root.CFrame
	head.CFrame = root.CFrame * CFrame.new(0, 1.5, 0)
	leftArm.CFrame = root.CFrame * CFrame.new(-1.5, 0, 0)
	rightArm.CFrame = root.CFrame * CFrame.new(1.5, 0, 0)
	leftLeg.CFrame = root.CFrame * CFrame.new(-0.5, -2, 0)
	rightLeg.CFrame = root.CFrame * CFrame.new(0.5, -2, 0)

	local rootC = CFrame.Angles(-HALF_PI, 0, math.pi)
	motor("RootJoint", root, torso, rootC, rootC)
	motor("Neck", torso, head, CFrame.new(0, 1, 0) * rootC, CFrame.new(0, -0.5, 0) * rootC)
	motor("Right Shoulder", torso, rightArm, CFrame.new(1, 0.5, 0) * CFrame.Angles(0, HALF_PI, 0), CFrame.new(-0.5, 0.5, 0) * CFrame.Angles(0, HALF_PI, 0))
	motor("Left Shoulder", torso, leftArm, CFrame.new(-1, 0.5, 0) * CFrame.Angles(0, -HALF_PI, 0), CFrame.new(0.5, 0.5, 0) * CFrame.Angles(0, -HALF_PI, 0))
	motor("Right Hip", torso, rightLeg, CFrame.new(1, -1, 0) * CFrame.Angles(0, HALF_PI, 0), CFrame.new(0.5, 1, 0) * CFrame.Angles(0, HALF_PI, 0))
	motor("Left Hip", torso, leftLeg, CFrame.new(-1, -1, 0) * CFrame.Angles(0, -HALF_PI, 0), CFrame.new(-0.5, 1, 0) * CFrame.Angles(0, -HALF_PI, 0))

	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R6
	humanoid.HipHeight = 0
	humanoid.WalkSpeed = 8
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	humanoid.Parent = model

	model.PrimaryPart = root
	return model
end

-- Neues, ungestyltes Rig (aus Assets oder selbst gebaut)
function RigBuilder.Build(): Model
	local model = AssetLoader.CloneOr("Characters", "NPCRig", buildBaseRig)
	model.Name = "NPC"
	return model
end

---------------------------------------------------------------------
-- Zubehör (wird an Körperteile geschweißt)
---------------------------------------------------------------------
local function attach(look: Instance, target: BasePart, name: string, size: Vector3, offset: CFrame, color: Color3, props: { [string]: any }?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	if props then
		for key, value in props do
			(part :: any)[key] = value
		end
	end
	part.Size = size
	part.CFrame = target.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = target
	weld.Part1 = part
	weld.Parent = part
	part.Parent = look
	return part
end

local CYLINDER_UP = CFrame.Angles(0, 0, HALF_PI)

-- scale: Hüte auf größere Köpfe (eigene Figur) mitwachsen lassen
local function addHat(look: Instance, head: BasePart, hatId: string, hairColor: Color3, scale: number?)
	local s = scale or 1
	local function put(name: string, size: Vector3, offset: CFrame, color: Color3, props: { [string]: any }?): Part
		return attach(look, head, name, size * s, CFrame.new(offset.Position * s) * offset.Rotation, color, props)
	end
	local function rgb(r: number, g: number, b: number): Color3
		return Color3.fromRGB(r, g, b)
	end
	local cylinder = { Shape = Enum.PartType.Cylinder }
	local ball = { Shape = Enum.PartType.Ball }

	if hatId == "Cap" then
		put("Cap", Vector3.new(0.5, 1.35, 1.35), CFrame.new(0, 0.6, 0) * CYLINDER_UP, hairColor:Lerp(rgb(200, 40, 40), 0.7), cylinder)
		put("Brim", Vector3.new(0.9, 0.12, 0.6), CFrame.new(0, 0.42, -0.75), rgb(160, 30, 30))
	elseif hatId == "Beanie" then
		put("Beanie", Vector3.new(1.45, 1.45, 1.45), CFrame.new(0, 0.45, 0.05), rgb(80, 120, 200), ball)
	elseif hatId == "SunHat" then
		put("Brim", Vector3.new(0.12, 2.6, 2.6), CFrame.new(0, 0.5, 0) * CYLINDER_UP, rgb(240, 220, 160), cylinder)
		put("Top", Vector3.new(0.6, 1.3, 1.3), CFrame.new(0, 0.8, 0) * CYLINDER_UP, rgb(240, 220, 160), cylinder)
	elseif hatId == "ChefHat" then
		put("Band", Vector3.new(0.5, 1.35, 1.35), CFrame.new(0, 0.6, 0) * CYLINDER_UP, rgb(250, 250, 250), cylinder)
		put("Puff", Vector3.new(1.5, 1.5, 1.5), CFrame.new(0, 1.35, 0), rgb(250, 250, 250), ball)
	elseif hatId == "HardHat" then
		put("Shell", Vector3.new(1.5, 1.5, 1.5), CFrame.new(0, 0.45, 0), rgb(255, 210, 40), ball)
		put("Brim", Vector3.new(0.1, 1.8, 1.8), CFrame.new(0, 0.45, 0) * CYLINDER_UP, rgb(255, 210, 40), cylinder)
	elseif hatId == "PoliceCap" then
		put("Cap", Vector3.new(0.5, 1.4, 1.4), CFrame.new(0, 0.65, 0) * CYLINDER_UP, rgb(40, 50, 110), cylinder)
		put("Brim", Vector3.new(1.0, 0.1, 0.5), CFrame.new(0, 0.45, -0.72), rgb(20, 20, 20))
		put("Badge", Vector3.new(0.3, 0.3, 0.05), CFrame.new(0, 0.68, -0.72), rgb(240, 200, 60))
	elseif hatId == "Headband" then
		put("Band", Vector3.new(0.25, 1.3, 1.3), CFrame.new(0, 0.3, 0) * CYLINDER_UP, rgb(220, 40, 40), cylinder)
	elseif hatId == "Mohawk" then
		put("Mohawk", Vector3.new(0.25, 0.8, 1.3), CFrame.new(0, 0.85, 0), rgb(240, 40, 160))
	elseif hatId == "Mask" then
		put("Hood", Vector3.new(1.4, 1.4, 1.4), CFrame.new(0, 0.2, 0.05), rgb(35, 35, 45), ball)
		put("Cloth", Vector3.new(1.3, 0.35, 0.1), CFrame.new(0, -0.25, -0.6), rgb(35, 35, 45))
	elseif hatId == "Helmet" then
		put("Helmet", Vector3.new(1.9, 1.9, 1.9), CFrame.new(0, 0.1, 0), rgb(200, 230, 255), { Shape = Enum.PartType.Ball, Transparency = 0.6, Material = Enum.Material.Glass })
	elseif hatId == "Top" then
		put("Brim", Vector3.new(0.1, 1.9, 1.9), CFrame.new(0, 0.55, 0) * CYLINDER_UP, rgb(25, 25, 30), cylinder)
		put("Top", Vector3.new(1.3, 1.25, 1.25), CFrame.new(0, 1.2, 0) * CYLINDER_UP, rgb(25, 25, 30), cylinder)
		put("Band", Vector3.new(0.2, 1.28, 1.28), CFrame.new(0, 0.7, 0) * CYLINDER_UP, rgb(160, 30, 40), cylinder)
	elseif hatId == "Party" then
		for i = 0, 3 do
			local size = 1.1 - i * 0.25
			put("Party" .. i, Vector3.new(0.35, size, size), CFrame.new(0, 0.65 + i * 0.33, 0) * CYLINDER_UP, if i % 2 == 0 then rgb(240, 80, 160) else rgb(80, 200, 240), cylinder)
		end
		put("Pom", Vector3.new(0.35, 0.35, 0.35), CFrame.new(0, 1.95, 0), rgb(255, 230, 60), ball)
	elseif hatId == "Crown" then
		put("Ring", Vector3.new(0.35, 1.3, 1.3), CFrame.new(0, 0.7, 0) * CYLINDER_UP, rgb(250, 200, 50), { Shape = Enum.PartType.Cylinder, Material = Enum.Material.Metal })
		for i = 0, 4 do
			local angle = i * math.pi * 2 / 5
			put("Spike", Vector3.new(0.2, 0.4, 0.2), CFrame.new(math.cos(angle) * 0.55, 1.0, math.sin(angle) * 0.55), rgb(250, 200, 50), { Material = Enum.Material.Metal })
		end
	elseif hatId == "Pumpkin" then
		put("Pumpkin", Vector3.new(1.8, 1.8, 1.8), CFrame.new(0, 0.1, 0), rgb(240, 132, 36), ball)
		put("Eyes", Vector3.new(0.9, 0.25, 0.1), CFrame.new(0, 0.3, -0.88), rgb(255, 230, 90), { Material = Enum.Material.Neon })
	else
		-- Kein Hut: Haare
		put("Hair", Vector3.new(1.35, 0.5, 1.3), CFrame.new(0, 0.6, 0.05), hairColor)
	end
end

---------------------------------------------------------------------
-- Eigene Figur aus Assets/Characters/ZombieBody (bzw. GuestBody für Gäste)
--
-- Das Modell besteht aus 6 Teilen: "Head", "Torso", "Left Arm", "Right Arm", "Left Leg",
-- "Right Leg" (gerne in T-Pose). Dazu beliebige Details "<Teil>_<Name>", z. B. "Head_Eyes",
-- die am jeweiligen Teil hängen. Farben:
--   Head / Arme / "_Skin" -> Hautfarbe, Torso / "_Shirt" -> Hemdfarbe,
--   Beine / "_Pants" -> Hosenfarbe, alle anderen Details behalten ihre Farbe.
-- Das Rig (unsichtbare Blöcke + Gelenke) wird an die Maße des Modells angepasst, damit die
-- prozeduralen Animationen (NPCController) die Teile an den richtigen Stellen bewegen.
---------------------------------------------------------------------
local BODY_PARTS = { "Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }
local BODY_HEIGHT = 5.2 -- Füße bis Kopf, wie bei der Block-Figur
local ROOT_HEIGHT = 3 -- HumanoidRootPart liegt 3 Studs über den Füßen

local function boundsOf(parts: { BasePart }): (Vector3, Vector3)
	local minV = Vector3.new(math.huge, math.huge, math.huge)
	local maxV = -minV
	for _, p in parts do
		local half = p.Size / 2
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local corner = p.CFrame:PointToWorldSpace(Vector3.new(sx * half.X, sy * half.Y, sz * half.Z))
					minV = minV:Min(corner)
					maxV = maxV:Max(corner)
				end
			end
		end
	end
	return (minV + maxV) / 2, maxV - minV
end

local function rotationBetween(from: Vector3, to: Vector3): CFrame
	local dot = from:Dot(to)
	if dot > 0.9999 then
		return CFrame.identity
	elseif dot < -0.9999 then
		return CFrame.Angles(math.pi, 0, 0)
	end
	return CFrame.fromAxisAngle(from:Cross(to).Unit, math.acos(dot))
end

local function findBody(zombie: boolean?, profession: string?): Instance?
	-- 1. eigene Figur für genau diesen Beruf (z. B. Guest_postman / Zombie_postman)
	if profession then
		local own = AssetLoader.Find("Characters", (if zombie then "Zombie_" else "Guest_") .. profession)
		if own then
			return own
		end
	end
	-- 2. allgemeine Figur
	local preferred = if zombie then "ZombieBody" else "GuestBody"
	return AssetLoader.Find("Characters", preferred) or AssetLoader.Find("Characters", "ZombieBody")
end

-- Baut die eigene Figur auf das Rig. Gibt true zurück, wenn es geklappt hat.
local function applyCustomBody(model: Model, look: Instance, appearance: Appearance): boolean
	local template = findBody(appearance.zombie, appearance.profession)
	if not template then
		return false
	end
	local clone: Model
	if template:IsA("Model") then
		clone = template:Clone()
	else
		return false
	end
	-- Teile einsammeln: Hauptteil + Details "<Teil>_..."
	local groups: { [string]: { BasePart } } = {}
	local all: { BasePart } = {}
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BaseScript") or descendant:IsA("ModuleScript") then
			descendant:Destroy()
		elseif descendant:IsA("BasePart") then
			for _, name in BODY_PARTS do
				if descendant.Name == name or string.sub(descendant.Name, 1, #name + 1) == name .. "_" then
					groups[name] = groups[name] or {}
					table.insert(groups[name], descendant)
					table.insert(all, descendant)
					break
				end
			end
		end
	end
	for _, name in BODY_PARTS do
		if not groups[name] then
			warn(("[RigBuilder] %s: Teil '%s' fehlt – nutze die Block-Figur"):format(template.Name, name))
			clone:Destroy()
			return false
		end
	end

	-- 1. auf Normalgröße bringen
	local _, totalSize = boundsOf(all)
	clone:ScaleTo(clone:GetScale() * BODY_HEIGHT / math.max(totalSize.Y, 0.01))
	local torsoCenter = boundsOf(groups.Torso)

	-- 2. Arme/Beine senkrecht hängen lassen, Gelenk-Ende oben an der alten Ansatzstelle
	local centers: { [string]: Vector3 } = {}
	local sizes: { [string]: Vector3 } = {}
	local joints: { [string]: Vector3 } = {}
	for _, name in { "Left Arm", "Right Arm", "Left Leg", "Right Leg" } do
		local parts = groups[name]
		local center, size = boundsOf(parts)
		local axis = if size.X >= size.Y and size.X >= size.Z
			then Vector3.xAxis
			elseif size.Z >= size.Y then Vector3.zAxis
			else Vector3.yAxis
		local length = size:Dot(axis)
		local towardBody = axis * (if (torsoCenter - center):Dot(axis) >= 0 then 1 else -1)
		local inner = center + towardBody * (length / 2)
		local rotation = rotationBetween(towardBody, Vector3.yAxis)
		for _, p in parts do
			p.CFrame = CFrame.new(center) * rotation * CFrame.new(-center) * p.CFrame
		end
		local _, rotatedSize = boundsOf(parts)
		local thickness = math.min(rotatedSize.X, rotatedSize.Z)
		local top = inner
		if math.abs(towardBody.Y) < 0.5 then
			-- Arm: etwas nach außen, damit er nicht im Körper steckt
			top = inner - Vector3.new(towardBody.X, 0, towardBody.Z) * (thickness / 2)
		end
		local newCenter = top - Vector3.new(0, rotatedSize.Y / 2, 0)
		local nowCenter = boundsOf(parts)
		for _, p in parts do
			p.CFrame = p.CFrame + (newCenter - nowCenter)
		end
		centers[name] = newCenter
		sizes[name] = rotatedSize
		joints[name] = if math.abs(towardBody.Y) < 0.5 then top - Vector3.new(0, thickness * 0.4, 0) else top
	end
	for _, name in { "Head", "Torso" } do
		centers[name], sizes[name] = boundsOf(groups[name])
	end
	joints.Head = Vector3.new(centers.Torso.X, centers.Torso.Y + sizes.Torso.Y / 2, centers.Torso.Z)
	joints.Torso = centers.Torso

	-- 3. Füße auf den Boden: Ursprung = unter der Körpermitte, auf Fußhöhe
	local feetY = math.min(centers["Left Leg"].Y - sizes["Left Leg"].Y / 2, centers["Right Leg"].Y - sizes["Right Leg"].Y / 2)
	local origin = Vector3.new(centers.Torso.X, feetY, centers.Torso.Z)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		clone:Destroy()
		return false
	end
	local feet = root.CFrame * CFrame.new(0, -ROOT_HEIGHT, 0)
	local function toWorld(point: Vector3): Vector3
		return feet:PointToWorldSpace(point - origin)
	end

	-- 4. Rig-Blöcke auf die Maße des Modells bringen (unsichtbar) und Gelenke neu setzen.
	--    Erst die Gelenke passend zu den Ziel-Positionen, dann die Positionen selbst –
	--    so bleibt alles stimmig und der Wurzel-Block bewegt sich nicht.
	local targets: { [string]: CFrame } = { HumanoidRootPart = root.CFrame }
	for _, name in BODY_PARTS do
		targets[name] = feet.Rotation + toWorld(centers[name])
	end
	local function setJoint(parentName: string, jointName: string, childName: string, point: Vector3, rotation: CFrame)
		local part0 = if parentName == "HumanoidRootPart" then root else model:FindFirstChild(parentName) :: BasePart?
		local joint = part0 and part0:FindFirstChild(jointName)
		if joint and joint:IsA("Motor6D") then
			local world = toWorld(point)
			joint.C0 = CFrame.new(targets[parentName]:PointToObjectSpace(world)) * rotation
			joint.C1 = CFrame.new(targets[childName]:PointToObjectSpace(world)) * rotation
		end
	end
	local rootC = CFrame.Angles(-HALF_PI, 0, math.pi)
	setJoint("HumanoidRootPart", "RootJoint", "Torso", joints.Torso, rootC)
	setJoint("Torso", "Neck", "Head", joints.Head, rootC)
	setJoint("Torso", "Right Shoulder", "Right Arm", joints["Right Arm"], CFrame.Angles(0, HALF_PI, 0))
	setJoint("Torso", "Left Shoulder", "Left Arm", joints["Left Arm"], CFrame.Angles(0, -HALF_PI, 0))
	setJoint("Torso", "Right Hip", "Right Leg", joints["Right Leg"], CFrame.Angles(0, HALF_PI, 0))
	setJoint("Torso", "Left Hip", "Left Leg", joints["Left Leg"], CFrame.Angles(0, -HALF_PI, 0))
	for _, name in BODY_PARTS do
		local rigPart = model:FindFirstChild(name) :: BasePart?
		if rigPart then
			rigPart.Size = Vector3.new(math.max(sizes[name].X, 0.2), math.max(sizes[name].Y, 0.2), math.max(sizes[name].Z, 0.2))
			rigPart.CFrame = targets[name]
			rigPart.Transparency = 1
			for _, child in rigPart:GetChildren() do
				if child:IsA("Decal") then
					child.Transparency = 1
				end
			end
		end
	end

	-- 5. Modell-Teile an die Rig-Blöcke schweißen und einfärben
	for name, parts in groups do
		local rigPart = model:FindFirstChild(name) :: BasePart?
		if rigPart then
			for _, p in parts do
				p.CFrame = feet * CFrame.new(-origin) * p.CFrame
				p.Anchored = false
				p.CanCollide = false
				p.CanTouch = false
				p.Massless = true
				local suffix = string.lower(string.sub(p.Name, #name + 2))
				local isMain = p.Name == name
				if suffix == "skin" or (isMain and (name == "Head" or name == "Left Arm" or name == "Right Arm")) then
					p.Color = appearance.skin
				elseif suffix == "shirt" or (isMain and name == "Torso") then
					p.Color = appearance.shirt
				elseif suffix == "pants" or (isMain and (name == "Left Leg" or name == "Right Leg")) then
					p.Color = appearance.pants
				end
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = rigPart
				weld.Part1 = p
				weld.Parent = p
				p.Parent = look
			end
		end
	end
	clone:Destroy()
	return true
end

-- Farben, Kleidung und Hut anwenden (alte Ausstattung wird entfernt)
function RigBuilder.Apply(model: Model, appearance: Appearance)
	-- Zubehör immer in Normalgröße bauen, danach skalieren
	if math.abs(model:GetScale() - 1) > 0.01 then
		model:ScaleTo(1)
	end
	local oldLook = model:FindFirstChild("Look")
	if oldLook then
		oldLook:Destroy()
	end
	local look = Instance.new("Folder")
	look.Name = "Look"
	look.Parent = model

	local skin = appearance.skin
	local torso = model:FindFirstChild("Torso") :: BasePart?
	local head = model:FindFirstChild("Head") :: BasePart?
	if not torso or not head then
		return
	end
	-- Eigene Figur (Assets/Characters/ZombieBody bzw. GuestBody): nur noch den Hut dazu
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if applyCustomBody(model, look, appearance) then
		-- Eigenes Berufs-Modell (Guest_/Zombie_<Beruf>) bringt seinen Hut mit – nur fremde Hüte dazu
		local ownModel = appearance.profession ~= nil
			and AssetLoader.Find("Characters", (if appearance.zombie then "Zombie_" else "Guest_") .. appearance.profession) ~= nil
		if not (ownModel and appearance.professionHat) then
			addHat(look, head, appearance.hat or "None", appearance.hair or Color3.fromRGB(60, 40, 30), head.Size.Y / 1.2)
		end
		local customScale = appearance.scale or 1
		if math.abs(model:GetScale() - customScale) > 0.01 then
			model:ScaleTo(customScale)
		end
		-- Die eigene Figur hat andere Bein-/Körpermaße als R6: Stehhöhe fest vorgeben
		-- (R15-Modus nutzt HipHeight = Abstand Unterkante Root -> Boden)
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		if humanoid and root then
			humanoid.RigType = Enum.HumanoidRigType.R15
			humanoid.HipHeight = ROOT_HEIGHT * customScale - root.Size.Y / 2
		end
		return
	end
	if humanoid then
		humanoid.RigType = Enum.HumanoidRigType.R6
		humanoid.HipHeight = 0
	end
	head.Color = skin
	torso.Color = appearance.shirt
	for _, name in { "Left Arm", "Right Arm" } do
		local arm = model:FindFirstChild(name) :: BasePart?
		if arm then
			arm.Color = skin
			-- Ärmel
			attach(look, arm, "Sleeve", Vector3.new(1.05, 0.9, 1.05), CFrame.new(0, 0.55, 0), appearance.shirt)
		end
	end
	for _, name in { "Left Leg", "Right Leg" } do
		local leg = model:FindFirstChild(name) :: BasePart?
		if leg then
			leg.Color = appearance.pants
			attach(look, leg, "Shoe", Vector3.new(1.05, 0.35, 1.1), CFrame.new(0, -0.85, -0.05), Color3.fromRGB(50, 40, 40))
		end
	end

	if appearance.zombie then
		-- Zerrissene Kleidung und Flicken
		local dark = appearance.shirt:Lerp(Color3.new(0, 0, 0), 0.4)
		attach(look, torso, "Tear", Vector3.new(0.7, 0.5, 0.05), CFrame.new(0.4, -0.4, -0.52) * CFrame.Angles(0, 0, math.rad(20)), skin)
		attach(look, torso, "Patch", Vector3.new(0.5, 0.5, 0.05), CFrame.new(-0.5, 0.3, -0.52), dark)
		attach(look, torso, "Stitch", Vector3.new(0.7, 0.08, 0.06), CFrame.new(-0.5, 0.3, -0.56) * CFrame.Angles(0, 0, math.rad(-30)), Color3.fromRGB(40, 40, 40))
		local leftLeg = model:FindFirstChild("Left Leg") :: BasePart?
		if leftLeg then
			attach(look, leftLeg, "Rip", Vector3.new(0.6, 0.5, 0.05), CFrame.new(0, -0.3, -0.52), skin)
		end
	end

	addHat(look, head, appearance.hat or "None", appearance.hair or Color3.fromRGB(60, 40, 30))

	local scale = appearance.scale or 1
	if math.abs(model:GetScale() - scale) > 0.01 then
		model:ScaleTo(scale)
	end
end

return RigBuilder
