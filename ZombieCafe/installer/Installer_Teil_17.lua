--[[
	Zombie-Café – Installer Teil 17 von 17
	Erzeugt von tools/build_installer.py – nicht von Hand bearbeiten.

	So geht's:
	  1. Roblox Studio: Reiter "Ansicht" (View) -> "Befehlsleiste" (Command Bar) einblenden
	  2. Den GESAMTEN Inhalt dieser Datei in die Befehlsleiste einfügen und Enter drücken
	  3. Im Output erscheint "[Installer] Teil 17/17 fertig"
	  4. Mit dem nächsten Teil weitermachen (Reihenfolge ist egal, aber alle Teile ausführen)

	Bestehende Skripte gleichen Namens werden ÜBERSCHRIEBEN.
	Enthaltene Skripte: ZombieController
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")
local _, recording = pcall(function()
	return ChangeHistoryService:TryBeginRecording("ZombieCafe Installer Teil 17")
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

install("StarterPlayer", {"StarterPlayerScripts", "Controllers"}, "ZombieController", "ModuleScript", [=[
--!strict
--[[
	ZombieController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/ZombieController

	  - Zombie-Übersicht (Menü-Button "Zombies"): Werte, Energy, Rolle (Koch/Kellner/Ruhe),
	    mit Toxin auffüllen, umbenennen, Hut wählen/kaufen, entlassen
	  - Gast antippen -> "Infizieren" (Toxin-Kosten je nach Werten)
	  - Zombie antippen -> Rolle schnell wechseln, auffüllen
	  - Grabsteine antippen -> benutzen (Kraftgrab: Zombie auswählen)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local ZombieStats = require(Configs:WaitForChild("ZombieStats") :: ModuleScript)
local Monetization = require(Configs:WaitForChild("Monetization") :: ModuleScript)
local Furniture = require(Configs:WaitForChild("Furniture") :: ModuleScript)
local NumberFormat = require(Shared:WaitForChild("Util"):WaitForChild("NumberFormat") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local Window = require(UIFolder:WaitForChild("Window") :: ModuleScript)
local Request = require(UIFolder:WaitForChild("Request") :: ModuleScript)
local DataController = require(script.Parent:WaitForChild("DataController") :: ModuleScript)
local UIController = require(script.Parent:WaitForChild("UIController") :: ModuleScript)
local SelectionController = require(script.Parent:WaitForChild("SelectionController") :: ModuleScript)

local player = Players.LocalPlayer

local ZombieController = {}

local overview: any
local overviewHeader: TextLabel
local overviewList: ScrollingFrame
local hatWindow: any
local hatList: ScrollingFrame
local hatTarget: string? = nil
local renameWindow: any
local renameBox: TextBox
local renameTarget: string? = nil
local pickerWindow: any
local pickerList: ScrollingFrame
local pickerCallback: ((string) -> ())? = nil

local ROLE_COLORS = {
	Cook = Theme.MenuColors.Cookbook,
	Waiter = Theme.MenuColors.Build,
	Rest = Theme.MenuColors.Raids,
}

---------------------------------------------------------------------
-- Hilfsfunktionen
---------------------------------------------------------------------
local function zombieIcon(zombie: any): string
	local special = zombie.special and ZombieStats.Specials[zombie.special]
	if special then
		return special.icon
	end
	local profession = ZombieStats.GetProfession(zombie.profession)
	return if profession then profession.icon else "🧟"
end

local function loungeCapacity(): number
	local plot = DataController:Get("plot")
	local capacity = 0
	if plot then
		for _, object in plot.objects do
			local item = Furniture.Items[object.id]
			if item and item.loungeCapacity then
				capacity += item.loungeCapacity
			end
		end
	end
	return capacity
end

local function maxZombies(): number
	local passSlots = if player:GetAttribute("Pass_extraSlots") == true then Monetization.ExtraZombieSlots else 0
	return ZombieStats.GetMaxZombies(DataController:Get("level") or 1, loungeCapacity()) + passSlots
end

local function sortedZombies(): { { id: string, data: any } }
	local list = {}
	for zid, zombie in DataController:Get("zombies") or {} do
		table.insert(list, { id = zid, data = zombie })
	end
	table.sort(list, function(a, b)
		return (tonumber(a.id:sub(2)) or 0) < (tonumber(b.id:sub(2)) or 0)
	end)
	return list
end

local function isOwn(model: Model): boolean
	return model:GetAttribute("OwnerUserId") == player.UserId
end

local function confirmRefill(zid: string, zombie: any)
	local cost = ZombieStats.GetRefillCost(zombie.maxEnergy - zombie.energy)
	if cost <= 0 then
		UIController:ShowToast(zombie.name .. " ist schon fit", "info")
		return
	end
	UIController:Confirm(("%s für %d Toxin wieder voll auffüllen?"):format(zombie.name, cost), function()
		Request.Toast("RefillZombie", zid)
	end, "Auffüllen")
end

---------------------------------------------------------------------
-- Übersicht
---------------------------------------------------------------------
local refreshOverview: () -> ()
-- Energie ändert sich ständig (Arbeit/Ruhe). Dafür werden nur Balken und Texte aktualisiert,
-- statt die Karten neu zu bauen – sonst verschwinden Buttons mitten im Klick.
local energyUpdaters: { [string]: (any) -> () } = {}
local overviewSignature = ""

-- 3D-Bild des Zombies: Kopie seines Modells aus dem Café (sonst Emoji)
local function zombiePortrait(zid: string, fallback: string, props: { [string]: any }): GuiObject
	local source: Model? = nil
	for _, model in CollectionService:GetTagged("CafeNPC") do
		if model:IsA("Model") and model:GetAttribute("ZombieId") == zid and model:GetAttribute("OwnerUserId") == player.UserId then
			source = model
			break
		end
	end
	if not source then
		local labelProps = table.clone(props)
		labelProps.Text = fallback
		return C.label(labelProps, { maxTextSize = 60 })
	end
	local wasArchivable = source.Archivable
	source.Archivable = true
	local model = source:Clone()
	source.Archivable = wasArchivable
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BaseScript") or descendant:IsA("ModuleScript") or descendant:IsA("BillboardGui") or descendant:IsA("Sound") then
			descendant:Destroy()
		elseif descendant:IsA("BasePart") then
			descendant.Anchored = true
		end
	end
	local merged: { [string]: any } = {
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(210, 210, 215),
		LightColor = Color3.fromRGB(255, 250, 240),
		LightDirection = Vector3.new(-0.5, -1, 0.6),
	}
	for key, value in props do
		merged[key] = value
	end
	local parent = merged.Parent
	merged.Parent = nil
	local viewport: ViewportFrame = C.new("ViewportFrame", merged)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 28
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	model.PrimaryPart = nil
	local box, size = model:GetBoundingBox()
	model.WorldPivot = box
	-- Vorderseite (-Z) leicht schräg zur Kamera
	model:PivotTo(CFrame.Angles(0, math.rad(20), 0))
	local radius = math.max(size.Y * 0.5, size.X * 0.6)
	local distance = radius / math.tan(math.rad(camera.FieldOfView / 2)) * 1.08
	camera.CFrame = CFrame.lookAt(Vector3.new(0, size.Y * 0.08, -distance), Vector3.new(0, size.Y * 0.04, 0))
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	model.Parent = world
	viewport.Parent = parent
	return viewport
end

-- kleine Werte-Plakette: Symbol + dicke Zahl
local function statChip(parent: Instance, order: number, icon: string, value: number, color: Color3)
	local chip = C.new("Frame", {
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		LayoutOrder = order,
		Size = UDim2.fromScale(0.31, 1),
		Parent = parent,
	}, {
		C.corner(0.5),
		C.new("UIStroke", { Color = C.NAVY, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }),
		C.gradient({ { 0, 1 }, { 1, 0.8 } }),
	})
	C.icon(icon, { Size = UDim2.fromScale(0.36, 0.8), Position = UDim2.fromScale(0.06, 0.1), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = chip }, { maxTextSize = 20 })
	C.bold({ Text = tostring(value), TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.fromScale(0.55, 0.8), Position = UDim2.fromScale(0.4, 0.1), Parent = chip }, 20, 2)
end

local function zombieCard(zid: string, zombie: any, order: number)
	local roleColor: Color3 = (ROLE_COLORS :: any)[zombie.role] or Theme.Colors.Neutral
	local card = C.panel({ Name = zid, LayoutOrder = order, Parent = overviewList }, 0.08)

	-- Porträt links: Kachel in der Farbe der Rolle, 3D-Zombie, Level oben, Hut-Knopf unten
	local portrait = C.new("Frame", {
		Name = "Portrait",
		Position = UDim2.fromScale(0.03, 0.05),
		Size = UDim2.fromScale(0.3, 0.58),
		Parent = card,
	})
	C.styleTile(portrait, roleColor, false, 0.5)
	zombiePortrait(zid, zombieIcon(zombie), { Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = portrait })
	C.bold({
		Text = "Lv " .. (zombie.level or 1),
		TextColor3 = Theme.Colors.Star,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.6, 0.18),
		Position = UDim2.fromScale(0.07, 0.04),
		ZIndex = 3,
		Parent = portrait,
	}, 20, 2.5)
	C.button({
		Name = "Hat",
		Text = "🎩",
		Color = Theme.Colors.Primary,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(0.97, 0.97),
		Size = UDim2.fromScale(0.34, 0.34),
		AspectRatio = 1,
		Parent = portrait,
		OnClick = function()
			ZombieController:OpenHats(zid)
		end,
	}).ZIndex = 4

	-- rechts: Name, Beruf, Energie, Werte
	local level = zombie.level or 1
	local skill = ZombieStats.SkillName(level)
	C.bold({
		Name = "Name",
		Text = zombie.name,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.44, 0.15),
		Position = UDim2.fromScale(0.36, 0.05),
		Parent = card,
	}, 30, 3)
	C.button({
		Name = "Rename",
		Text = "✏",
		Color = Theme.Colors.Neutral,
		Position = UDim2.fromScale(0.8, 0.05),
		Size = UDim2.fromScale(0.08, 0.13),
		AspectRatio = 1,
		Parent = card,
		OnClick = function()
			renameTarget = zid
			renameBox.Text = zombie.name
			renameWindow:Open()
		end,
	})
	C.button({
		Name = "Dismiss",
		Text = "X",
		Color = Theme.Colors.Danger,
		Position = UDim2.fromScale(0.89, 0.05),
		Size = UDim2.fromScale(0.08, 0.13),
		AspectRatio = 1,
		Parent = card,
		OnClick = function()
			UIController:Confirm(("%s wirklich entlassen? Das kann nicht rückgängig gemacht werden."):format(zombie.name), function()
				Request.Toast("DismissZombie", zid)
			end, "Entlassen")
		end,
	})
	local profession = ZombieStats.GetProfession(zombie.profession)
	local special = zombie.special and ZombieStats.Specials[zombie.special]
	C.label({
		Name = "Profession",
		Text = (if special then special.name else ("Ex-" .. (if profession then profession.name else "Gast"))) .. (if skill then "  ·  " .. skill else ""),
		TextColor3 = C.NAVY:Lerp(Color3.new(1, 1, 1), 0.25),
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.6, 0.075),
		Position = UDim2.fromScale(0.36, 0.19),
		Parent = card,
	}, { maxTextSize = 17 })
	-- Berufs-Fähigkeit (z. B. "🧑‍🍳 Profiköchin: kocht 15 % schneller")
	local perk = ZombieStats.PerkOf(zombie)
	if perk then
		C.label({
			Name = "Perk",
			Text = perk.text,
			TextColor3 = Color3.fromRGB(150, 70, 190),
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.fromScale(0.61, 0.065),
			Position = UDim2.fromScale(0.36, 0.268),
			Parent = card,
		}, { maxTextSize = 15 })
	end

	local ratio = zombie.energy / math.max(1, zombie.maxEnergy)
	local bar, setBar = C.bar({ Size = UDim2.fromScale(0.43, 0.12), Position = UDim2.fromScale(0.36, 0.34), Parent = card }, Theme.Colors.Danger:Lerp(Theme.Colors.Toxin, ratio))
	setBar(ratio)
	local energyLabel = C.bold({
		Text = ("⚡ %d / %d"):format(math.floor(zombie.energy), zombie.maxEnergy),
		Size = UDim2.fromScale(1, 0.85),
		Position = UDim2.fromScale(0, 0.07),
		ZIndex = 3,
		Parent = bar,
	}, 18, 2)
	local refillCost = ZombieStats.GetRefillCost(zombie.maxEnergy - zombie.energy)
	local refillButton = C.button({
		Text = if refillCost > 0 then ("🧪%d"):format(refillCost) else "Voll",
		Color = if refillCost > 0 then Theme.Colors.Toxin else Theme.Colors.Neutral,
		Position = UDim2.fromScale(0.8, 0.325),
		Size = UDim2.fromScale(0.17, 0.14),
		Parent = card,
		OnClick = function()
			local current = (DataController:Get("zombies") or {})[zid]
			if current then
				confirmRefill(zid, current)
			end
		end,
	})

	local stats = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(0.61, 0.12),
		Position = UDim2.fromScale(0.36, 0.51),
		Parent = card,
	}, {
		C.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0.035, 0), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	statChip(stats, 1, "💰", zombie.tip, Theme.Colors.Cash)
	statChip(stats, 2, "👟", zombie.speed, Color3.fromRGB(110, 180, 255))
	statChip(stats, 3, "💪", zombie.attack, Color3.fromRGB(255, 120, 100))

	-- unten: Rolle wählen (aktive Rolle leuchtet in ihrer Farbe)
	local roles = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(0.94, 0.25),
		Position = UDim2.fromScale(0.03, 0.7),
		Parent = card,
	}, {
		C.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0.02, 0) }),
	})
	for _, role in ZombieStats.Roles do
		local activeRole = zombie.role == role.id
		C.button({
			Text = role.icon .. " " .. role.name,
			Color = if activeRole then (ROLE_COLORS :: any)[role.id] else Color3.fromRGB(205, 205, 215),
			Size = UDim2.fromScale(0.32, 1),
			Parent = roles,
			OnClick = function()
				if not activeRole then
					Request.Toast("SetZombieRole", zid, role.id)
				end
			end,
		})
	end

	energyUpdaters[zid] = function(current: any)
		local currentRatio = current.energy / math.max(1, current.maxEnergy)
		setBar(currentRatio)
		local fill = bar:FindFirstChild("Fill")
		if fill and fill:IsA("Frame") then
			fill.BackgroundColor3 = Theme.Colors.Danger:Lerp(Theme.Colors.Toxin, currentRatio)
		end
		energyLabel.Text = ("⚡ %d / %d"):format(math.floor(current.energy), current.maxEnergy)
		local cost = ZombieStats.GetRefillCost(current.maxEnergy - current.energy)
		local label = refillButton:FindFirstChild("Label")
		if label and label:IsA("TextLabel") then
			label.Text = if cost > 0 then ("🧪%d"):format(cost) else "Voll"
		end
	end
end

refreshOverview = function()
	if not overview or not overview:IsOpen() then
		return
	end
	local list = sortedZombies()
	-- Alles außer der Energie: ändert sich davon etwas, werden die Karten neu gebaut
	local parts = { tostring(maxZombies()) }
	for _, entry in list do
		local z = entry.data
		table.insert(parts, table.concat({ entry.id, z.role, z.name, tostring(z.hat), z.tip, z.speed, z.attack, z.maxEnergy, tostring(z.special), tostring(z.level) }, ":"))
	end
	local signature = table.concat(parts, "|")
	if signature == overviewSignature and next(energyUpdaters) ~= nil then
		for _, entry in list do
			local update = energyUpdaters[entry.id]
			if update then
				update(entry.data)
			end
		end
		return
	end
	overviewSignature = signature
	table.clear(energyUpdaters)
	C.clear(overviewList)
	overviewHeader.Text = ("Mitarbeiter: %d / %d   ·   Tipp: Erschöpfte Zombies auf 💤 Ruhe setzen!"):format(#list, maxZombies())
	for order, entry in list do
		zombieCard(entry.id, entry.data, order)
	end
end

function ZombieController:OpenOverview()
	overview:Open()
	overviewSignature = ""
	refreshOverview()
end

---------------------------------------------------------------------
-- Hüte
---------------------------------------------------------------------
local hatSignature = ""

local function refreshHats(force: boolean?)
	if not hatWindow or not hatWindow:IsOpen() or not hatTarget then
		return
	end
	local zombies = DataController:Get("zombies") or {}
	local zombie = zombies[hatTarget]
	if not zombie then
		hatWindow:Close()
		return
	end
	local owned = DataController:Get("ownedHats") or {}
	-- Nur neu bauen, wenn sich Hut/Besitz ändert (nicht bei jeder Energie-Änderung)
	local ownedList = {}
	for hatId in owned do
		table.insert(ownedList, hatId)
	end
	table.sort(ownedList)
	local signature = hatTarget .. ":" .. tostring(zombie.hat) .. ":" .. table.concat(ownedList, ",")
	if not force and signature == hatSignature then
		return
	end
	hatSignature = signature
	C.clear(hatList)
	local entries = { { id = "Profession", name = "Berufshut", icon = "🧢", price = 0 } }
	for _, hat in ZombieStats.Hats do
		table.insert(entries, hat)
	end
	for order, hat in entries do
		local isOwned = hat.id == "Profession" or owned[hat.id] or ((hat.price or 0) == 0 and (hat.toxinPrice or 0) == 0)
		local wearing = zombie.hat == hat.id
		local priceText = if wearing
			then "✔ Trägt"
			elseif isOwned then "Aufsetzen"
			elseif hat.toxinPrice then "🧪 " .. hat.toxinPrice
			else "💰 " .. NumberFormat.Compact(hat.price or 0)
		C.card({
			icon = hat.icon,
			title = hat.name,
			priceText = priceText,
			highlight = wearing,
			layoutOrder = order,
			onClick = function()
				if wearing then
					return
				end
				local target = hatTarget
				if not target then
					return
				end
				if isOwned then
					Request.Toast("SetZombieHat", target, hat.id)
				else
					UIController:Confirm(("%s kaufen? (Gilt danach für alle Zombies)"):format(hat.name), function()
						Request.Toast("SetZombieHat", target, hat.id)
					end, "Kaufen")
				end
			end,
		}, hatList)
	end
end

function ZombieController:OpenHats(zid: string)
	hatTarget = zid
	hatWindow:Open()
	refreshHats(true)
end

---------------------------------------------------------------------
-- Zombie-Auswahl (Kraftgrab)
---------------------------------------------------------------------
local function openPicker(title: string, callback: (string) -> ())
	pickerCallback = callback
	pickerWindow:SetTitle(title)
	pickerWindow:Open()
	C.clear(pickerList)
	for order, entry in sortedZombies() do
		local zombie = entry.data
		C.card({
			icon = zombieIcon(zombie),
			title = zombie.name,
			lines = { ("💰%d 👟%d 💪%d"):format(zombie.tip, zombie.speed, zombie.attack) },
			layoutOrder = order,
			onClick = function()
				pickerWindow:Close()
				local cb = pickerCallback
				if cb then
					cb(entry.id)
				end
			end,
		}, pickerList)
	end
end

---------------------------------------------------------------------
-- Auswahl im Café
---------------------------------------------------------------------
-- Erste Infektion im Tutorial ist gratis (muss zu ZombieService passen)
local function infectCost(model: Model): number
	local tutorial = DataController:Get("tutorial")
	if type(tutorial) == "table" and not tutorial.completed and not tutorial.freeInfectUsed then
		return 0
	end
	return model:GetAttribute("InfectCost") or 0
end

local function actionsFor(model: Model): { any }?
	if not isOwn(model) then
		return nil
	end
	local kind = model:GetAttribute("Kind")
	if kind == "Customer" then
		local customerId = model:GetAttribute("CustomerId")
		local cost = infectCost(model)
		if type(customerId) ~= "string" then
			return nil
		end
		return {
			{ label = if cost == 0 then "🧪 Infizieren (gratis)" else ("🧪 Infizieren (%d)"):format(cost), color = Theme.Colors.Toxin, callback = function()
				SelectionController:Clear()
				Request.Toast("InfectCustomer", customerId)
			end },
		}
	elseif kind == "Zombie" then
		local zid = model:GetAttribute("ZombieId")
		local zombies = DataController:Get("zombies") or {}
		local zombie = type(zid) == "string" and zombies[zid]
		if not zombie then
			return nil
		end
		local actions = {}
		for _, role in ZombieStats.Roles do
			if role.id ~= zombie.role then
				table.insert(actions, { label = role.icon .. " " .. role.name, color = (ROLE_COLORS :: any)[role.id], callback = function()
					Request.Toast("SetZombieRole", zid, role.id)
				end })
			end
		end
		table.insert(actions, { label = "⚡ Auffüllen", color = Theme.Colors.Toxin, callback = function()
			confirmRefill(zid, zombie)
		end })
		return actions
	end

	-- Grabsteine
	local itemId = model:GetAttribute("ItemId")
	local item = type(itemId) == "string" and Furniture.Items[itemId]
	if item and item.objectType == "Grave" then
		local uid = model.Name
		return {
			{ label = "✨ Benutzen", color = Theme.MenuColors.Raids, callback = function()
				SelectionController:Clear()
				if item.graveType == "Power" then
					openPicker("💪 Welchen Zombie stärken?", function(zid)
						Request.Toast("UseGrave", uid, zid)
					end)
				else
					Request.Toast("UseGrave", uid)
				end
			end },
		}
	end
	return nil
end

local function infoFor(model: Model): string?
	if not isOwn(model) then
		return nil
	end
	if model:GetAttribute("Kind") == "Customer" then
		local cost = infectCost(model)
		return ("Infizieren kostet %s. Zombie-Plätze: %d / %d"):format(
			if cost == 0 then "nichts (Tutorial-Geschenk)" else ("%d Toxin"):format(cost),
			#sortedZombies(),
			maxZombies()
		)
	end
	local itemId = model:GetAttribute("ItemId")
	local item = type(itemId) == "string" and Furniture.Items[itemId]
	if item and item.objectType == "Grave" then
		local graves = DataController:Get("graves") or {}
		local grave = graves[model.Name]
		if item.graveType == "Frost" and grave and grave.used then
			return "Dieses Frostgrab wurde schon benutzt."
		end
		if item.cooldown and grave then
			local remaining = item.cooldown - (Workspace:GetServerTimeNow() - grave.lastUsed)
			if remaining > 0 then
				return "Bereit in " .. NumberFormat.Duration(remaining)
			end
		end
		return "Bereit!"
	end
	return nil
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function ZombieController:Init()
	overview = Window.new("Zombies", "🧟 Zombie-Mitarbeiter", { color = Theme.MenuColors.Zombies })
	overviewHeader = C.bold({
		Name = "Header",
		Text = "",
		Size = UDim2.fromScale(1, 0.07),
		Parent = overview.content,
	}, 22, 2.5)
	local holder = C.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0, 0.09),
		Size = UDim2.fromScale(1, 0.91),
		Parent = overview.content,
	})
	overviewList = C.autoGrid(holder, 300, 1.5)

	hatWindow = Window.new("Hats", "🎩 Hut wählen", { size = Vector2.new(0.75, 0.7), maxSize = Vector2.new(700, 480), displayOrder = 8 })
	hatList = C.autoGrid(hatWindow.content, 130, 0.85)

	pickerWindow = Window.new("ZombiePicker", "Zombie wählen", { size = Vector2.new(0.75, 0.7), maxSize = Vector2.new(700, 480), displayOrder = 8 })
	pickerList = C.autoGrid(pickerWindow.content, 140, 0.9)

	renameWindow = Window.new("Rename", "✏ Umbenennen", { size = Vector2.new(0.5, 0.4), maxSize = Vector2.new(440, 240), displayOrder = 9 })
	renameBox = C.new("TextBox", {
		Name = "NameBox",
		Text = "",
		PlaceholderText = "Neuer Name",
		ClearTextOnFocus = false,
		Font = Theme.Font,
		TextScaled = true,
		TextColor3 = Theme.Colors.Text,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromScale(0.9, 0.35),
		Position = UDim2.fromScale(0.05, 0.05),
		Parent = renameWindow.content,
	}, { C.corner(0.25), C.stroke() })
	C.button({
		Text = "Speichern",
		Color = Theme.Colors.Zombie,
		Size = UDim2.fromScale(0.5, 0.35),
		Position = UDim2.fromScale(0.25, 0.55),
		Parent = renameWindow.content,
		OnClick = function()
			local target = renameTarget
			if target then
				local ok = Request.Toast("RenameZombie", target, renameBox.Text)
				if ok then
					renameWindow:Close()
				end
			end
		end,
	})
end

function ZombieController:Start()
	UIController:RegisterMenuHandler("Zombies", function()
		ZombieController:OpenOverview()
	end)
	SelectionController:RegisterActionProvider(actionsFor)
	SelectionController:RegisterInfoProvider(infoFor)

	-- Gamepass "Zombie-Hotel" gekauft: Plätze neu anzeigen
	player:GetAttributeChangedSignal("Pass_extraSlots"):Connect(function()
		refreshOverview()
	end)
	DataController.Changed:Connect(function(key: string)
		if key == "zombies" or key == "level" or key == "plot" or key == "toxin" then
			refreshOverview()
		end
		if key == "zombies" or key == "ownedHats" then
			refreshHats()
		end
		if key == "zombies" or key == "graves" then
			local selected = SelectionController:GetSelected()
			if selected and isOwn(selected) then
				SelectionController:Refresh()
			end
		end
	end)
end

return ZombieController
]=])

if type(recording) == "string" then
	pcall(function()
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end)
end
print(("[Installer] Teil 17/17 fertig: %d Skripte installiert, %d Fehler"):format(installed, failed))
print("[Installer] Alle Teile ausgeführt? Dann: Play drücken (Lighting: LightingStyle = Soft + PrioritizeLightingQuality an, bzw. in älteren Studios Technology = Future).")
