--!strict
--[[
	NPCController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/NPCController

	1. Prozedurale Animationen für alle Figuren mit dem Tag "CafeNPC" (Gäste, Zombies,
	   lokale Raid-Figuren). Es werden keine Animations-Assets benötigt: Die Gelenke (Motor6D)
	   werden jedes Frame über .Transform bewegt.
	   Posen (Attribut "Pose"): Idle, Walk, Sit, Eat, Cook, Attack, Tired, Rest, Lie, Hit, KO
	   Zombies laufen schlurfend mit ausgestreckten Armen. Attribut "CarryIcon" = trägt ein Tablett.

	2. Gerichte als flache Bilder in der Welt (wie im Original):
	   Kellner tragen das Gericht vor sich her (Attribut "CarryRecipe"),
	   essende Gäste haben es vor sich auf dem Tisch (Attribut "OrderRecipe", State = "Eating").

	3. Anzeigen über Figuren im eigenen Café:
	   Gäste:   Bestellung/Status + Geduldsbalken
	   Zombies: Name, Energy-Balken, 💤 / 😵 / Tablett-Symbol
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Recipes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Configs"):WaitForChild("Recipes") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)

local player = Players.LocalPlayer
local NPC_TAG = "CafeNPC"
local ANIMATION_DISTANCE = 300

type Rig = {
	model: Model,
	root: BasePart,
	rightShoulder: Motor6D?,
	leftShoulder: Motor6D?,
	rightHip: Motor6D?,
	leftHip: Motor6D?,
	neck: Motor6D?,
	rootJoint: Motor6D?,
	phase: number,
	overlay: any,
	dishGui: BillboardGui?,
	dishRecipe: string?,
	dishParts: { BasePart },
	torso: BasePart?,
	trayFollow: (() -> ())?, -- Tablett des Kellners: jedes Frame an den Oberkörper setzen
}

local NPCController = {}

local rigs: { [Model]: Rig } = {}

---------------------------------------------------------------------
-- Rigs erfassen
---------------------------------------------------------------------
local function findMotor(parent: Instance?, name: string): Motor6D?
	if not parent then
		return nil
	end
	local motor = parent:FindFirstChild(name)
	return if motor and motor:IsA("Motor6D") then motor else nil
end

local createOverlay: (Rig) -> ()

-- lokale 3D-Teile für Gerichte (Teller, Tablett) – nur auf diesem Client
local dishFolder = Instance.new("Folder")
dishFolder.Name = "LocalDishes"
dishFolder.Parent = Workspace

local function clearDish(rig: Rig)
	if rig.dishGui then
		rig.dishGui:Destroy()
		rig.dishGui = nil
	end
	for _, part in rig.dishParts do
		part:Destroy()
	end
	table.clear(rig.dishParts)
	rig.trayFollow = nil
end

local function addRig(instance: Instance)
	if not instance:IsA("Model") or rigs[instance] then
		return
	end
	local root = instance:WaitForChild("HumanoidRootPart", 5)
	local torso = instance:WaitForChild("Torso", 5)
	if not root or not torso or not root:IsA("BasePart") then
		return
	end
	local rig: Rig = {
		model = instance,
		root = root,
		rightShoulder = findMotor(torso, "Right Shoulder"),
		leftShoulder = findMotor(torso, "Left Shoulder"),
		rightHip = findMotor(torso, "Right Hip"),
		leftHip = findMotor(torso, "Left Hip"),
		neck = findMotor(torso, "Neck"),
		rootJoint = findMotor(root, "RootJoint"),
		phase = math.random() * 10,
		overlay = nil,
		dishGui = nil,
		dishRecipe = nil,
		dishParts = {},
		torso = if torso:IsA("BasePart") then torso else nil,
		trayFollow = nil,
	}
	rigs[instance] = rig
	createOverlay(rig)
end

local function removeRig(instance: Instance)
	local rig = rigs[instance :: Model]
	if rig then
		if rig.overlay then
			rig.overlay.gui:Destroy()
		end
		clearDish(rig)
		for _, motor in { rig.rightShoulder, rig.leftShoulder, rig.rightHip, rig.leftHip, rig.neck, rig.rootJoint } do
			if motor then
				motor.Transform = CFrame.identity
			end
		end
		rigs[instance :: Model] = nil
	end
end

---------------------------------------------------------------------
-- Animation
---------------------------------------------------------------------
local function z(angle: number): CFrame
	return CFrame.Angles(0, 0, angle)
end

local function animate(rig: Rig, time: number)
	local model = rig.model
	local pose = model:GetAttribute("Pose") or "Idle"
	local isZombie = model:GetAttribute("Kind") == "Zombie"
	local carrying = model:GetAttribute("CarryIcon") ~= nil
	local velocity = rig.root.AssemblyLinearVelocity
	-- Verankerte Figuren (sitzen, essen, liegen) behalten intern ihre letzte Geschwindigkeit -> ignorieren
	local seated = pose == "Sit" or pose == "Eat" or pose == "Lie" or pose == "Rest"
	local moving = pose == "Walk" or (not seated and not rig.root.Anchored and Vector3.new(velocity.X, 0, velocity.Z).Magnitude > 0.5)
	local t = time + rig.phase

	local rs, ls, rh, lh = 0, 0, 0, 0
	local neck = CFrame.identity
	local rootOffset = CFrame.identity

	if moving and pose ~= "Sit" and pose ~= "Lie" then
		local speed = if isZombie then 5 else 8
		local swing = math.sin(t * speed) * (if isZombie then 0.35 else 0.7)
		rh, lh = -swing, -swing
		rs, ls = swing, swing
		if isZombie then
			-- Schlurfen: Kopf schief, leichtes Wanken
			neck = CFrame.Angles(0, 0, math.rad(15))
			rootOffset = CFrame.Angles(0, math.sin(t * speed) * 0.08, 0)
		end
	elseif pose == "Sit" or pose == "Eat" then
		rh, lh = math.pi / 2, -math.pi / 2
		if pose == "Eat" then
			rs = 1.6 + math.sin(t * 7) * 0.5
		end
	elseif pose == "Cook" then
		rs = 1.3 + math.sin(t * 9) * 0.35
		ls = -1.3 - math.sin(t * 9 + 1) * 0.35
	elseif pose == "Attack" then
		local lunge = math.abs(math.sin(t * 12))
		rs, ls = 2.4 * lunge + 0.5, -(2.4 * lunge + 0.5)
		rootOffset = CFrame.Angles(-0.3 * lunge, 0, 0)
	elseif pose == "Hit" then
		rootOffset = CFrame.Angles(0.25 + math.sin(t * 30) * 0.1, 0, 0)
		rs, ls = -0.5, 0.5
	elseif pose == "KO" then
		rootOffset = CFrame.Angles(1.4, 0, 0)
		rs, ls = 2.8, -2.8
	elseif pose == "Tired" or pose == "Rest" then
		neck = CFrame.Angles(0, 0, math.rad(25)) * CFrame.Angles(math.rad(-15), 0, 0)
		rs, ls = -0.1, 0.1
		rootOffset = CFrame.Angles(0.15 + math.sin(t * 1.5) * 0.03, 0, 0)
	elseif pose == "Lie" then
		neck = CFrame.Angles(0, 0, math.sin(t * 0.8) * 0.1)
	else
		-- Idle: leichtes Atmen
		rs = math.sin(t * 2) * 0.05
		ls = -rs
		if isZombie then
			neck = CFrame.Angles(0, 0, math.rad(12) + math.sin(t * 1.3) * 0.08)
		end
	end

	-- Zombie-Arme nach vorne (außer bei Posen mit eigener Armhaltung)
	local ownArms = pose == "Cook" or pose == "Attack" or pose == "Eat" or pose == "KO" or pose == "Tired" or pose == "Rest" or pose == "Lie"
	if (isZombie or carrying) and not ownArms then
		local sway = math.sin(t * 2.5) * 0.12
		rs = 1.45 + sway
		ls = -1.45 + sway
		if carrying then
			rs, ls = 1.3, -1.3
		end
	end

	if rig.rightShoulder then
		rig.rightShoulder.Transform = z(rs)
	end
	if rig.leftShoulder then
		rig.leftShoulder.Transform = z(ls)
	end
	if rig.rightHip then
		rig.rightHip.Transform = z(rh)
	end
	if rig.leftHip then
		rig.leftHip.Transform = z(lh)
	end
	if rig.neck then
		rig.neck.Transform = neck
	end
	if rig.rootJoint then
		rig.rootJoint.Transform = rootOffset
	end
end

---------------------------------------------------------------------
-- Anzeigen
---------------------------------------------------------------------
local SPECIAL_SHORT = { VIP = "VIP", Critic = "Kritiker", Celebrity = "Promi", PumpkinFarmer = "Kürbis-Bauer", PumpkinQueen = "Königin", PumpkinCount = "Graf" }

createOverlay = function(rig: Rig)
	local model = rig.model
	if model:GetAttribute("OwnerUserId") ~= player.UserId then
		return
	end
	local head = model:FindFirstChild("Head") :: BasePart?
	if not head then
		return
	end
	local gui: BillboardGui = C.new("BillboardGui", {
		Name = "NPCOverlay",
		Size = UDim2.new(3.4, 0, 3, 0),
		StudsOffsetWorldSpace = Vector3.new(0, 3.5, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		MaxDistance = 250,
		Adornee = head,
		Parent = head,
	})
	-- oben groß: das bestellte Gericht (Bild ohne Kasten) bzw. ein Emoji für andere Zustände
	local icon = C.label({ Name = "Icon", Text = "", Size = UDim2.fromScale(1, 0.4), Position = UDim2.fromScale(0, 0.2), Parent = gui }, { maxTextSize = 36 })
	local nameLabel = C.label({
		Name = "Name",
		Text = "",
		TextColor3 = Theme.Colors.TextOnColor,
		Size = UDim2.fromScale(1, 0.12),
		Position = UDim2.fromScale(0, 0.66),
		Parent = gui,
	}, { maxTextSize = 16, outline = true })
	local bar, setBar = C.bar({ Size = UDim2.fromScale(0.8, 0.08), Position = UDim2.fromScale(0.1, 0.84), Parent = gui }, Theme.Colors.Zombie)
	local wish = C.new("Frame", {
		Name = "Wish",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromScale(0.85, 0.66),
		Visible = false,
		Parent = gui,
	})
	rig.overlay = {
		gui = gui,
		icon = icon,
		name = nameLabel,
		bar = bar,
		setBar = setBar,
		fill = bar:FindFirstChild("Fill"),
		wish = wish,
		wishRecipe = nil,
	}
end

local function updateOverlay(rig: Rig, serverNow: number)
	local overlay = rig.overlay
	if not overlay then
		return
	end
	local model = rig.model
	local kind = model:GetAttribute("Kind")
	if kind == "Customer" then
		local state = model:GetAttribute("State")
		-- Besondere Gäste: Abzeichen über dem Kopf
		local special = model:GetAttribute("Special")
		local specialIcon = model:GetAttribute("SpecialIcon")
		overlay.name.Text = if specialIcon then ("%s %s"):format(specialIcon, (SPECIAL_SHORT :: any)[special] or "") else ""
		local patienceEnd = model:GetAttribute("PatienceEnd")
		local total = model:GetAttribute("PatienceTotal") or 60
		-- Bestelltes Gericht (oder Wunschgericht) groß über dem Kopf
		local orderId = model:GetAttribute("OrderRecipe")
		local wishId = if type(orderId) == "string" then orderId else model:GetAttribute("WishRecipe")
		local showWish = state == "Waiting" and type(wishId) == "string" and Recipes.List[wishId] ~= nil
		overlay.wish.Visible = showWish
		if showWish and overlay.wishRecipe ~= wishId then
			overlay.wishRecipe = wishId
			C.clear(overlay.wish)
			local recipe = Recipes.List[wishId]
			if recipe then
				C.dish(recipe, { Size = UDim2.fromScale(1, 1), Parent = overlay.wish })
			end
		end
		if state == "Waiting" and type(patienceEnd) == "number" then
			local ratio = math.clamp((patienceEnd - serverNow) / total, 0, 1)
			overlay.icon.Text = if showWish then "" else (model:GetAttribute("OrderIcon") or "❓")
			overlay.bar.Visible = true
			overlay.setBar(ratio)
			overlay.fill.BackgroundColor3 = Theme.Colors.Zombie:Lerp(Theme.Colors.Danger, 1 - ratio)
		elseif state == "Eating" then
			overlay.icon.Text = "😋" -- Gericht steht als Bild auf dem Tisch
			overlay.bar.Visible = false
		elseif state == "Angry" then
			overlay.icon.Text = "💢"
			overlay.bar.Visible = false
		elseif state == "Scared" then
			overlay.icon.Text = "😱"
			overlay.bar.Visible = false
		else
			overlay.icon.Text = ""
			overlay.bar.Visible = false
		end
	elseif kind == "Zombie" then
		local energy = model:GetAttribute("Energy01") or 1
		local name = model:GetAttribute("DisplayName") or ""
		local level = model:GetAttribute("ZombieLevel")
		overlay.name.Text = if type(level) == "number" and level > 1 then ("%s · Lv %d"):format(name, level) else name
		overlay.bar.Visible = true
		overlay.setBar(energy)
		overlay.fill.BackgroundColor3 = Theme.Colors.Danger:Lerp(Theme.Colors.Toxin, energy)
		local carry = model:GetAttribute("CarryIcon")
		local pose = model:GetAttribute("Pose")
		if carry then
			overlay.icon.Text = "" -- Gericht ist als Bild auf dem Tablett zu sehen
		elseif energy <= 0 then
			overlay.icon.Text = "😵"
		elseif pose == "Lie" or pose == "Rest" or (pose == "Sit" and model:GetAttribute("Role") == "Rest") then
			overlay.icon.Text = "💤"
		elseif pose == "Cook" then
			overlay.icon.Text = "🍳"
		else
			overlay.icon.Text = ""
		end
	end
end

---------------------------------------------------------------------
-- Gerichte auf Tablett / Tisch
---------------------------------------------------------------------
local function updateDish(rig: Rig)
	local model = rig.model
	local recipeId: any = nil
	local onTable = false
	if model:GetAttribute("Kind") == "Zombie" then
		recipeId = model:GetAttribute("CarryRecipe")
	elseif model:GetAttribute("State") == "Eating" then
		recipeId = model:GetAttribute("OrderRecipe")
		onTable = true
	end
	if recipeId == rig.dishRecipe then
		return
	end
	rig.dishRecipe = recipeId
	clearDish(rig)
	local recipe = type(recipeId) == "string" and Recipes.List[recipeId]
	if not recipe then
		return
	end
	local scale = model:GetScale()
	local function localPart(name: string, size: Vector3, color: Color3, shape: Enum.PartType?): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Shape = shape or Enum.PartType.Block
		part.Size = size
		part.Color = color
		part.Material = Enum.Material.SmoothPlastic
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Parent = dishFolder
		table.insert(rig.dishParts, part)
		return part
	end

	-- Teller (flacher Zylinder) – Gericht steht darauf
	local plateSize = (if onTable then 1.7 else 1.4) * scale
	local plate = localPart("Plate", Vector3.new(0.14 * scale, plateSize, plateSize), Color3.fromRGB(250, 250, 248), Enum.PartType.Cylinder)
	local plateRim = localPart("PlateRim", Vector3.new(0.1 * scale, plateSize * 0.72, plateSize * 0.72), Color3.fromRGB(225, 228, 232), Enum.PartType.Cylinder)
	local flat = CFrame.Angles(0, 0, math.pi / 2) -- Zylinder liegt flach

	if onTable then
		-- Tischplatte vor dem Gast suchen (nach unten tasten) und den Teller genau darauf stellen
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local ignore: { Instance } = { dishFolder }
		for _, other in CollectionService:GetTagged(NPC_TAG) do
			table.insert(ignore, other)
		end
		params.FilterDescendantsInstances = ignore
		local look = rig.root.CFrame.LookVector * Vector3.new(1, 0, 1)
		look = if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
		local floorHit = Workspace:Raycast(rig.root.Position, Vector3.new(0, -12, 0), params)
		local floorY = if floorHit then floorHit.Position.Y else rig.root.Position.Y - 3
		local spot: Vector3? = nil
		-- 1. Der Server sagt, an welchem Tisch der Gast sitzt (TableUid): Teller auf die Tischplatte,
		--    auf die Seite des Gastes, ein Stück vom Rand weg
		local tableUid = model:GetAttribute("TableUid")
		local tableModel: Model? = nil
		if type(tableUid) == "string" then
			local bestDistance = math.huge
			for _, candidate in Workspace:GetDescendants() do
				if candidate:IsA("Model") and candidate:GetAttribute("Uid") == tableUid then
					local distance = (candidate:GetPivot().Position - rig.root.Position).Magnitude
					if distance < bestDistance and distance < 15 then
						tableModel, bestDistance = candidate, distance
					end
				end
			end
		end
		if tableModel then
			local box, boxSize = tableModel:GetBoundingBox()
			local here = box:PointToObjectSpace(rig.root.Position)
			-- zwischen Tischmitte und Rand (ein Viertel der Tischgröße zum Gast hin)
			local x = math.clamp(here.X, -boxSize.X / 4, boxSize.X / 4)
			local zPos = math.clamp(here.Z, -boxSize.Z / 4, boxSize.Z / 4)
			local above = box:PointToWorldSpace(Vector3.new(x, boxSize.Y / 2 + 1, zPos))
			local only = RaycastParams.new()
			only.FilterType = Enum.RaycastFilterType.Include
			only.FilterDescendantsInstances = { tableModel }
			local hit = Workspace:Raycast(above, Vector3.new(0, -boxSize.Y - 2, 0), only)
			spot = if hit then hit.Position else box:PointToWorldSpace(Vector3.new(x, boxSize.Y / 2, zPos))
		end
		-- 2. sonst: vor dem Gast nach unten tasten
		for _, distance in if spot then {} else { 2.2, 1.8, 2.7, 1.4, 3.2 } do
			local origin = rig.root.Position + look * distance * scale + Vector3.new(0, 4, 0)
			local hit = Workspace:Raycast(origin, Vector3.new(0, -10, 0), params)
			if hit and hit.Position.Y > floorY + 1.2 then
				spot = hit.Position
				break
			end
		end
		if not spot then
			-- kein Tisch gefunden (z. B. Gast steht noch/sitzt falsch): kein Teller auf dem Boden
			clearDish(rig)
			rig.dishRecipe = nil -- später noch einmal versuchen
			return
		end
		local top = spot
		plate.CFrame = CFrame.new(top + Vector3.new(0, 0.07 * scale, 0)) * flat
		plateRim.CFrame = plate.CFrame * CFrame.new(0.03 * scale, 0, 0)
	else
		-- Tablett vor dem Bauch, auf den ausgestreckten Händen
		local tray = localPart("Tray", Vector3.new(2.9 * scale, 0.16 * scale, 1.7 * scale), Color3.fromRGB(150, 105, 70))
		tray.Material = Enum.Material.Wood
		local rim = localPart("TrayRim", Vector3.new(3.1 * scale, 0.1 * scale, 1.9 * scale), Color3.fromRGB(110, 75, 50))
		local rightArm = model:FindFirstChild("Right Arm")
		local leftArm = model:FindFirstChild("Left Arm")
		local function handOf(arm: Instance?): Vector3?
			if arm and arm:IsA("BasePart") then
				return (arm.CFrame * CFrame.new(0, -arm.Size.Y / 2, 0)).Position
			end
			return nil
		end
		local function follow()
			-- nur um die Hochachse drehen, damit das Tablett waagerecht bleibt
			local _, yaw = rig.root.CFrame:ToEulerAnglesYXZ()
			local right, left = handOf(rightArm), handOf(leftArm)
			local center: Vector3
			if right and left then
				-- Tablett liegt auf beiden Händen
				center = (right + left) / 2 + Vector3.new(0, 0.18 * scale, 0)
			else
				local torso = rig.torso or rig.root
				center = (torso.CFrame * CFrame.new(0, 0.6 * scale, -1.8 * scale)).Position
			end
			local level = CFrame.new(center) * CFrame.Angles(0, yaw, 0)
			tray.CFrame = level
			rim.CFrame = level * CFrame.new(0, -0.08 * scale, 0)
			plate.CFrame = level * CFrame.new(0, 0.12 * scale, 0) * flat
			plateRim.CFrame = plate.CFrame * CFrame.new(0.03 * scale, 0, 0)
		end
		follow()
		rig.trayFollow = follow
	end

	local size = (if onTable then Recipes.SpriteSizes.Table else Recipes.SpriteSizes.Tray) * scale
	local gui: BillboardGui = C.new("BillboardGui", {
		Name = "DishSprite",
		Size = UDim2.new(size, 0, size, 0),
		-- Unterkante des Bildes sitzt auf dem Teller
		-- StudsOffsetWorldSpace zählt in den Achsen des Tellers – der liegt gekippt (Zylinder),
		-- deshalb "nach oben" in Teller-Achsen umrechnen. Etwas höher, weil die Kamera schräg
		-- von oben schaut und der Teller sonst die Unterkante verdeckt.
		StudsOffsetWorldSpace = plate.CFrame:VectorToObjectSpace(Vector3.yAxis) * size * 0.5,
		AlwaysOnTop = false,
		LightInfluence = 0.3,
		MaxDistance = 300,
		Adornee = plate,
		Parent = plate,
	})
	C.dish(recipe, { Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = gui })
	rig.dishGui = gui
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function NPCController:Start()
	CollectionService:GetInstanceAddedSignal(NPC_TAG):Connect(function(instance)
		task.spawn(addRig, instance)
	end)
	CollectionService:GetInstanceRemovedSignal(NPC_TAG):Connect(removeRig)
	for _, instance in CollectionService:GetTagged(NPC_TAG) do
		task.spawn(addRig, instance)
	end

	RunService.Stepped:Connect(function(time: number)
		local camera = Workspace.CurrentCamera
		local cameraPosition = if camera then camera.Focus.Position else Vector3.zero
		for model, rig in rigs do
			if model.Parent and (rig.root.Position - cameraPosition).Magnitude < ANIMATION_DISTANCE then
				animate(rig, time)
			end
			local follow = rig.trayFollow
			if follow then
				follow()
			end
		end
	end)

	task.spawn(function()
		while true do
			task.wait(0.2)
			local serverNow = Workspace:GetServerTimeNow()
			for _, rig in rigs do
				if rig.overlay == nil and rig.model:GetAttribute("OwnerUserId") == player.UserId then
					createOverlay(rig)
				end
				updateOverlay(rig, serverNow)
				updateDish(rig)
			end
		end
	end)
end

return NPCController
