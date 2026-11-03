--!strict
--[[
	RaidController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/RaidController

	  - Weltkarte (Menü-Button "Raids") mit NPC-Cafés (Configs/Raids): Level, Abklingzeit, Belohnung
	  - Team-Auswahl (begrenzte Plätze, erschöpfte Zombies gesperrt)
	  - Der Server berechnet den Kampf; hier wird er als Szene in derselben Iso-Ansicht abgespielt:
	    lokale Arena weit weg vom Café, Figuren laufen zum Gegner, Schadenszahlen, K.o.
	  - Ergebnis-Fenster mit Beute
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local Raids = require(Configs:WaitForChild("Raids") :: ModuleScript)
local UIIcons = require(Configs:WaitForChild("UIIcons") :: ModuleScript)
local Recipes = require(Configs:WaitForChild("Recipes") :: ModuleScript)
local ZombieStats = require(Configs:WaitForChild("ZombieStats") :: ModuleScript)
local NumberFormat = require(Shared:WaitForChild("Util"):WaitForChild("NumberFormat") :: ModuleScript)
local RigBuilder = require(Shared:WaitForChild("Models"):WaitForChild("RigBuilder") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local Window = require(UIFolder:WaitForChild("Window") :: ModuleScript)
local Request = require(UIFolder:WaitForChild("Request") :: ModuleScript)
local DataController = require(script.Parent:WaitForChild("DataController") :: ModuleScript)
local CameraController = require(script.Parent:WaitForChild("CameraController") :: ModuleScript)
local UIController = require(script.Parent:WaitForChild("UIController") :: ModuleScript)
local SelectionController = require(script.Parent:WaitForChild("SelectionController") :: ModuleScript)
local EffectsController = require(script.Parent:WaitForChild("EffectsController") :: ModuleScript)

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

local ARENA_CENTER = Vector3.new(0, 0, 4000)
local EVENT_DELAY = 0.45

local RaidController = {}

local mapWindow: any
local mapFrame: Frame
local teamWindow: any
local teamInfo: TextLabel
local teamList: ScrollingFrame
local teamStartButton: TextButton
local resultWindow: any
local resultText: TextLabel

local selectedRaid: any = nil
local selectedTeam: { [string]: boolean } = {}
local battleRunning = false
local skipRequested = false

---------------------------------------------------------------------
-- Hilfsfunktionen
---------------------------------------------------------------------
local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

local function cooldownRemaining(raid: any): number
	local raids = DataController:Get("raids") or {}
	local record = raids[raid.id]
	if not record then
		return 0
	end
	return math.max(0, record.cooldownUntil - serverNow())
end

local function countSelected(): number
	local count = 0
	for _, value in selectedTeam do
		if value then
			count += 1
		end
	end
	return count
end

---------------------------------------------------------------------
-- Weltkarte
---------------------------------------------------------------------
local refreshMap: () -> ()
local openTeam: (any) -> ()

refreshMap = function()
	if not mapWindow or not mapWindow:IsOpen() then
		return
	end
	C.clear(mapFrame)
	local level = DataController:Get("level") or 1
	-- Weg zwischen den Cafés
	for index = 1, #Raids.List - 1 do
		local a, b = Raids.List[index].map, Raids.List[index + 1].map
		local steps = 8
		for step = 1, steps - 1 do
			local t = step / steps
			C.new("Frame", {
				BackgroundColor3 = Color3.fromRGB(245, 225, 170),
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(a.X + (b.X - a.X) * t, a.Y + (b.Y - a.Y) * t),
				Size = UDim2.fromScale(0.016, 0.016),
				SizeConstraint = Enum.SizeConstraint.RelativeXX,
				Parent = mapFrame,
			}, { C.corner(0.5), C.new("UIStroke", { Color = Color3.fromRGB(120, 95, 60), Thickness = 1.5 }) })
		end
	end
	for _, raid in Raids.List do
		local locked = level < raid.level
		local cooldown = cooldownRemaining(raid)
		local node = C.button({
			Name = raid.id,
			Emoji = raid.icon,
			IconKey = "raid_" .. raid.id, -- eigenes Bild: Assets/UIIcons/raid_<id>
			Color = if locked then Theme.Colors.Neutral elseif cooldown > 0 then Theme.Colors.PanelDark else Theme.MenuColors.Raids,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(raid.map.X, raid.map.Y),
			Size = UDim2.fromScale(0.11, 0.17),
			AspectRatio = 1,
			Parent = mapFrame,
			OnClick = function()
				if locked then
					UIController:ShowToast(("%s: ab Level %d"):format(raid.name, raid.level), "warning")
				else
					openTeam(raid)
				end
			end,
		})
		local status = if locked then ("🔒 Level %d"):format(raid.level) elseif cooldown > 0 then "⏳ " .. NumberFormat.Duration(cooldown) else "⚔ Bereit!"
		C.bold({
			Text = raid.name,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 1.04),
			Size = UDim2.fromScale(2.6, 0.32),
			ZIndex = 4,
			Parent = node,
		}, 20, 3)
		C.bold({
			Text = status,
			TextColor3 = if locked then Color3.fromRGB(255, 210, 120) elseif cooldown > 0 then Color3.fromRGB(200, 220, 255) else Color3.fromRGB(140, 255, 120),
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 1.36),
			Size = UDim2.fromScale(2.4, 0.26),
			ZIndex = 4,
			Parent = node,
		}, 17, 2.5)
		-- bereite Überfälle leuchten
		local glow = if not locked and cooldown <= 0 then UIIcons.ImageForKey("uiGlow") else nil
		if glow then
			C.new("ImageLabel", {
				Name = "Glow",
				BackgroundTransparency = 1,
				Image = glow,
				ImageColor3 = Color3.fromRGB(255, 240, 150),
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(raid.map.X, raid.map.Y),
				Size = UDim2.fromScale(0.22, 0.22),
				SizeConstraint = Enum.SizeConstraint.RelativeXX,
				ZIndex = 0,
				Parent = mapFrame,
			})
		end
	end
end

function RaidController:OpenMap()
	if battleRunning then
		return
	end
	mapWindow:Open()
	refreshMap()
end

---------------------------------------------------------------------
-- Team-Auswahl
---------------------------------------------------------------------
local function refreshTeam()
	if not teamWindow or not teamWindow:IsOpen() or not selectedRaid then
		return
	end
	local raid = selectedRaid
	local cooldown = cooldownRemaining(raid)
	local lootNames = {}
	for _, entry in raid.loot do
		local recipe = Recipes.List[entry.recipe]
		if recipe then
			table.insert(lootNames, recipe.icon)
		end
	end
	teamInfo.Text = ("%s\nBoss: %s (❤ %s, 💪 %d) · %d× %s (❤ %d)\nBeute: 💰%s 🧪%d %s · Plätze: %d/%d%s"):format(
		raid.description,
		raid.boss.name,
		NumberFormat.Compact(raid.boss.hp),
		raid.boss.attack,
		raid.defender.count,
		raid.defender.name,
		raid.defender.hp,
		NumberFormat.Compact(raid.rewards.cash),
		raid.rewards.toxin,
		table.concat(lootNames, ""),
		countSelected(),
		raid.slots,
		if cooldown > 0 then ("\n⏳ Noch %s Abklingzeit"):format(NumberFormat.Duration(cooldown)) else ""
	)
	C.clear(teamList)
	local zombies = DataController:Get("zombies") or {}
	local order = 0
	for zid, zombie in zombies do
		order += 1
		local exhausted = zombie.energy <= 0
		local chosen = selectedTeam[zid] == true
		local special = zombie.special and ZombieStats.Specials[zombie.special]
		local profession = ZombieStats.GetProfession(zombie.profession)
		C.card({
			icon = if special then special.icon else (if profession then profession.icon else "🧟"),
			title = zombie.name,
			lines = { ("💪 %d  ⚡ %d"):format(zombie.attack, math.floor(zombie.energy)) },
			priceText = if chosen then "✔ Im Team" else "Auswählen",
			priceColor = if chosen then Theme.Colors.Positive else Theme.Colors.Text,
			highlight = chosen,
			locked = if exhausted then "Erschöpft" else nil,
			layoutOrder = order,
			onClick = function()
				if exhausted then
					return
				end
				if chosen then
					selectedTeam[zid] = nil
				elseif countSelected() >= raid.slots then
					UIController:ShowToast(("Maximal %d Zombies"):format(raid.slots), "warning")
					return
				else
					selectedTeam[zid] = true
				end
				refreshTeam()
			end,
		}, teamList)
	end
	teamStartButton.BackgroundColor3 = if countSelected() > 0 and cooldown <= 0 then Theme.Colors.Danger else Theme.Colors.Neutral
end

openTeam = function(raid: any)
	selectedRaid = raid
	selectedTeam = {}
	-- Vorauswahl: die stärksten fitten Zombies
	local candidates = {}
	for zid, zombie in DataController:Get("zombies") or {} do
		if zombie.energy > 0 then
			table.insert(candidates, { id = zid, attack = zombie.attack })
		end
	end
	table.sort(candidates, function(a, b)
		return a.attack > b.attack
	end)
	for index = 1, math.min(raid.slots, #candidates) do
		selectedTeam[candidates[index].id] = true
	end
	mapWindow:Close()
	teamWindow:SetTitle(raid.icon .. " " .. raid.name)
	teamWindow:Open()
	refreshTeam()
end

---------------------------------------------------------------------
-- Kampf-Szene
---------------------------------------------------------------------
type Fighter = {
	id: string,
	model: Model,
	home: CFrame,
	hp: number,
	maxHp: number,
	bar: (number) -> (),
}

local function buildArena(raid: any): Model
	local arena = Instance.new("Model")
	arena.Name = "RaidArena"
	local function part(name: string, size: Vector3, position: Vector3, color: Color3, material: Enum.Material?)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Size = size
		p.Position = ARENA_CENTER + position
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.Parent = arena
		return p
	end
	part("Ground", Vector3.new(120, 1, 120), Vector3.new(0, -0.5, 0), Color3.fromRGB(100, 160, 80), Enum.Material.Grass)
	part("Floor", Vector3.new(48, 0.4, 48), Vector3.new(0, 0.2, 0), raid.floor)
	part("BackWall", Vector3.new(49, 10, 1), Vector3.new(-0.5, 5, -24.5), raid.wall)
	part("LeftWall", Vector3.new(1, 10, 48), Vector3.new(-24.5, 5, 0), raid.wall)
	for _, offset in { Vector3.new(-12, 0, -14), Vector3.new(12, 0, -14), Vector3.new(0, 0, -18) } do
		part("Table", Vector3.new(3, 0.3, 3), offset + Vector3.new(0, 3, 0), Color3.fromRGB(170, 110, 70), Enum.Material.Wood)
		part("Leg", Vector3.new(0.4, 2.6, 0.4), offset + Vector3.new(0, 1.7, 0), Color3.fromRGB(110, 70, 50))
	end
	local signBoard = part("Sign", Vector3.new(14, 3, 0.4), Vector3.new(0, 11.5, -24.2), Color3.fromRGB(255, 240, 210))
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.Parent = signBoard
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Theme.Font
	label.TextScaled = true
	label.Text = raid.name
	label.TextColor3 = raid.wall
	label.Parent = gui
	arena.Parent = Workspace
	return arena
end

local function spawnFighter(arena: Model, id: string, appearance: any, position: Vector3, lookAt: Vector3, isZombie: boolean, maxHp: number, hp: number): Fighter
	local model = RigBuilder.Build()
	RigBuilder.Apply(model, appearance)
	model.Name = id
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = descendant.Name == "HumanoidRootPart"
			descendant.CanCollide = false
		end
	end
	local scale = model:GetScale()
	local cframe = CFrame.lookAt(ARENA_CENTER + position + Vector3.new(0, 3 * scale + 0.4, 0), ARENA_CENTER + lookAt + Vector3.new(0, 3 * scale + 0.4, 0))
	model:PivotTo(cframe)
	model:SetAttribute("Kind", if isZombie then "Zombie" else "Customer")
	model:SetAttribute("Pose", "Idle")
	model.Parent = arena
	CollectionService:AddTag(model, "CafeNPC")

	local head = model:FindFirstChild("Head") :: BasePart
	local gui: BillboardGui = C.new("BillboardGui", {
		Size = UDim2.new(3.5, 0, 0.9, 0),
		StudsOffsetWorldSpace = Vector3.new(0, 2.4 * scale, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		Adornee = head,
		Parent = head,
	})
	local _, setBar = C.bar({ Size = UDim2.fromScale(1, 0.4), Position = UDim2.fromScale(0, 0.55), Parent = gui }, if isZombie then Theme.Colors.Toxin else Theme.Colors.Danger)
	setBar(hp / math.max(1, maxHp))
	return { id = id, model = model, home = cframe, hp = hp, maxHp = maxHp, bar = setBar }
end

local function moveFighter(fighter: Fighter, target: CFrame, duration: number)
	local value = Instance.new("CFrameValue")
	value.Value = fighter.model:GetPivot()
	value.Changed:Connect(function(cframe: CFrame)
		if fighter.model.Parent then
			fighter.model:PivotTo(cframe)
		end
	end)
	local tween = TweenService:Create(value, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = target })
	tween:Play()
	tween.Completed:Once(function()
		value:Destroy()
	end)
end

local function showResult(result: any, raid: any)
	local loot = result.loot
	local lines = {}
	if result.win then
		table.insert(lines, "🏆 SIEG!")
		table.insert(lines, ("💰 +%s   🧪 +%d"):format(NumberFormat.Compact(loot.cash), loot.toxin))
		for _, recipeId in loot.dishes do
			local recipe = Recipes.List[recipeId]
			if recipe then
				table.insert(lines, ("%s %s -> Kühlschrank"):format(recipe.icon, recipe.name))
			end
		end
		if loot.unlocked then
			local recipe = Recipes.List[loot.unlocked]
			if recipe then
				table.insert(lines, ("✨ Neues Rezept gestohlen: %s %s!"):format(recipe.icon, recipe.name))
			end
		end
	else
		table.insert(lines, "💀 NIEDERLAGE")
		table.insert(lines, ("Die Verteidiger von %s waren zu stark."):format(raid.name))
		table.insert(lines, "Tipp: Zombies mit mehr Stärke und Energy mitnehmen.")
	end
	table.insert(lines, "Deine Zombies haben Energy verloren – lass sie ausruhen!")
	resultText.Text = table.concat(lines, "\n")
	resultWindow:SetTitle(if result.win then "🏆 Überfall geglückt" else "💀 Überfall gescheitert")
	resultWindow:Open()
end

local function playBattle(result: any, raid: any)
	battleRunning = true
	skipRequested = false
	SelectionController:Clear()
	UIController:SetBottomBarVisible(false)
	local arena = buildArena(raid)
	CameraController:SetOverride(ARENA_CENTER, Vector3.new(18, 0, 18), 230)

	local fighters: { [string]: Fighter } = {}
	for index, member in result.team do
		local z = -12 + (index - 0.5) * (24 / #result.team)
		fighters[member.id] = spawnFighter(arena, member.id, member.appearance, Vector3.new(-10, 0, z), Vector3.new(10, 0, z), true, member.maxEnergy, member.energy)
	end
	local defenders = 0
	for _, enemy in result.enemies do
		if not enemy.boss then
			defenders += 1
		end
	end
	local defenderIndex = 0
	for _, enemy in result.enemies do
		local position: Vector3
		if enemy.boss then
			position = Vector3.new(14, 0, 0)
		else
			defenderIndex += 1
			position = Vector3.new(7, 0, -12 + (defenderIndex - 0.5) * (24 / math.max(1, defenders)))
		end
		fighters[enemy.id] = spawnFighter(arena, enemy.id, enemy.appearance, position, position - Vector3.new(10, 0, 0), false, enemy.hp, enemy.hp)
	end

	-- Überspringen-Button
	local skipGui = C.new("ScreenGui", { Name = "RaidHUD", ResetOnSpawn = false, DisplayOrder = 3, Parent = playerGui })
	C.button({
		Text = "⏩ Überspringen",
		Color = Theme.Colors.Neutral,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.fromScale(0.22, 0.09),
		Parent = skipGui,
		OnClick = function()
			skipRequested = true
		end,
	})

	task.wait(0.8)
	for _, event in result.events do
		local attacker = fighters[event.attacker]
		local target = fighters[event.target]
		if attacker and target then
			target.hp = math.max(0, target.hp - event.damage)
			if not skipRequested then
				local toward = attacker.home:Lerp(target.home, 0.6)
				local facing = CFrame.lookAt(toward.Position, Vector3.new(target.home.X, toward.Y, target.home.Z))
				attacker.model:SetAttribute("Pose", "Walk")
				moveFighter(attacker, facing, EVENT_DELAY * 0.4)
				task.wait(EVENT_DELAY * 0.4)
				attacker.model:SetAttribute("Pose", "Attack")
				target.model:SetAttribute("Pose", "Hit")
				local head = target.model:FindFirstChild("Head") :: BasePart?
				if head then
					EffectsController:Popup(head.Position + Vector3.new(0, 1, 0), "-" .. event.damage, Theme.Colors.Danger)
				end
				EffectsController:PlaySound("Hit")
				target.bar(target.hp / math.max(1, target.maxHp))
				task.wait(EVENT_DELAY * 0.4)
				moveFighter(attacker, attacker.home, EVENT_DELAY * 0.3)
				attacker.model:SetAttribute("Pose", "Idle")
				task.wait(EVENT_DELAY * 0.3)
			else
				target.bar(target.hp / math.max(1, target.maxHp))
			end
			target.model:SetAttribute("Pose", if event.ko then "KO" else "Idle")
			if event.ko and not skipRequested then
				EffectsController:Burst(target.home.Position, "Smoke")
			end
		end
	end
	task.wait(if skipRequested then 0.3 else 1)

	skipGui:Destroy()
	showResult(result, raid)
	resultWindow.Closed:Once(function()
		for _, fighter in fighters do
			CollectionService:RemoveTag(fighter.model, "CafeNPC")
		end
		arena:Destroy()
		CameraController:ClearOverride()
		UIController:SetBottomBarVisible(true)
		battleRunning = false
	end)
end

local function startRaid()
	local raid = selectedRaid
	if not raid or battleRunning then
		return
	end
	if cooldownRemaining(raid) > 0 then
		UIController:ShowToast("Das Café erholt sich noch", "warning")
		return
	end
	local team = {}
	for zid, value in selectedTeam do
		if value then
			table.insert(team, zid)
		end
	end
	if #team == 0 then
		UIController:ShowToast("Wähle mindestens einen Zombie aus", "warning")
		return
	end
	local ok, message, result = Request.Call("StartRaid", raid.id, team)
	if not ok or type(result) ~= "table" then
		UIController:ShowToast(message or "Überfall nicht möglich", "error")
		return
	end
	teamWindow:Close()
	task.spawn(playBattle, result, raid)
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function RaidController:Init()
	mapWindow = Window.new("WorldMap", "🗺️ Weltkarte – wen überfallen wir heute?", { color = Theme.MenuColors.Raids })
	-- Hintergrund: Wiese mit Verlauf, Muster und ein paar Bäumen/Gräbern (bleibt beim Neuzeichnen)
	local mapBack = C.panel({
		Name = "MapBack",
		BackgroundColor3 = Color3.fromRGB(130, 200, 110),
		ClipsDescendants = true,
		Size = UDim2.fromScale(1, 1),
		Parent = mapWindow.content,
	}, 0.04)
	local backGradient = mapBack:FindFirstChildOfClass("UIGradient")
	if backGradient then
		backGradient.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(190, 215, 175))
	end
	-- eigenes Kartenbild (Assets/UIIcons/mapBackground) statt Wiese mit Bäumen
	local mapImage = UIIcons.ImageForKey("mapBackground")
	if mapImage then
		C.new("ImageLabel", {
			Name = "MapImage",
			BackgroundTransparency = 1,
			Image = mapImage,
			ScaleType = Enum.ScaleType.Crop,
			Size = UDim2.fromScale(1, 1),
			Parent = mapBack,
		}, { C.corner(0.04) })
	else
		C.pattern(mapBack, Color3.fromRGB(90, 160, 80), 0.75)
	end
	local random = Random.new(7)
	local decor = { "🌲", "🌳", "🪦", "🌲", "🍄", "🌳", "🪨", "🌲" }
	for index = 1, 22 do
		local position = Vector2.new(random:NextNumber(0.03, 0.97), random:NextNumber(0.05, 0.95))
		-- nicht direkt auf ein Café legen
		local free = true
		for _, raid in Raids.List do
			if (position - Vector2.new(raid.map.X, raid.map.Y)).Magnitude < 0.13 then
				free = false
			end
		end
		if free and not mapImage then
			C.label({
				Text = decor[(index % #decor) + 1],
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(position.X, position.Y),
				Size = UDim2.fromScale(0.06, 0.09),
				TextTransparency = 0.15,
				Rotation = random:NextNumber(-8, 8),
				Parent = mapBack,
			}, { maxTextSize = 40 })
		end
	end
	mapFrame = C.new("Frame", {
		Name = "Map",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = mapBack,
	})

	teamWindow = Window.new("RaidTeam", "Überfall", { color = Theme.MenuColors.Raids })
	teamInfo = C.label({
		Name = "Info",
		Text = "",
		Font = Theme.BodyFont,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		Size = UDim2.fromScale(1, 0.25),
		Parent = teamWindow.content,
	}, { maxTextSize = 18 })
	local holder = C.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0, 0.27),
		Size = UDim2.fromScale(1, 0.58),
		Parent = teamWindow.content,
	})
	teamList = C.autoGrid(holder, 130, 0.85)
	teamStartButton = C.button({
		Text = "⚔ Angreifen!",
		Color = Theme.Colors.Danger,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromScale(0.35, 0.12),
		Parent = teamWindow.content,
		OnClick = startRaid,
	})

	resultWindow = Window.new("RaidResult", "Ergebnis", { size = Vector2.new(0.6, 0.6), maxSize = Vector2.new(560, 400), displayOrder = 7 })
	resultText = C.label({
		Text = "",
		TextWrapped = true,
		Size = UDim2.fromScale(1, 0.75),
		Parent = resultWindow.content,
	}, { maxTextSize = 26 })
	C.button({
		Text = "Zurück ins Café",
		Color = Theme.Colors.Zombie,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromScale(0.5, 0.18),
		Parent = resultWindow.content,
		OnClick = function()
			resultWindow:Close()
		end,
	})
end

function RaidController:Start()
	UIController:RegisterMenuHandler("Raids", function()
		RaidController:OpenMap()
	end)
	DataController.Changed:Connect(function(key: string)
		if key == "raids" or key == "level" then
			refreshMap()
		end
		if key == "zombies" or key == "raids" then
			refreshTeam()
		end
	end)
	-- Abklingzeiten auf der Karte aktuell halten
	task.spawn(function()
		while true do
			task.wait(5)
			refreshMap()
		end
	end)
end

return RaidController
