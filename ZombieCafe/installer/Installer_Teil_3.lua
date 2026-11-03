--[[
	Zombie-Café – Installer Teil 3 von 17
	Erzeugt von tools/build_installer.py – nicht von Hand bearbeiten.

	So geht's:
	  1. Roblox Studio: Reiter "Ansicht" (View) -> "Befehlsleiste" (Command Bar) einblenden
	  2. Den GESAMTEN Inhalt dieser Datei in die Befehlsleiste einfügen und Enter drücken
	  3. Im Output erscheint "[Installer] Teil 3/17 fertig"
	  4. Mit dem nächsten Teil weitermachen (Reihenfolge ist egal, aber alle Teile ausführen)

	Bestehende Skripte gleichen Namens werden ÜBERSCHRIEBEN.
	Enthaltene Skripte: ZombieStats, ModelFactory, RigBuilder
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")
local _, recording = pcall(function()
	return ChangeHistoryService:TryBeginRecording("ZombieCafe Installer Teil 3")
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

install("ReplicatedStorage", {"Shared", "Configs"}, "ZombieStats", "ModuleScript", [=[
--!strict
--[[
	ZombieStats  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/ZombieStats

	Gäste-Berufe, Werte, Infektionskosten, Energy-Regeln, Hüte und Spezial-Zombies.

	Werte jedes Gastes/Zombies:
	  energy  50..1250  (Arbeitskraft; Kochen/Servieren verbraucht Energy)
	  tip     1..12     (Trinkgeld beim Servieren)
	  speed   1..12     (Laufgeschwindigkeit)
	  attack  1..12     (Stärke bei Überfällen)
]]

export type Stats = { energy: number, tip: number, speed: number, attack: number }

export type Profession = {
	id: string,
	name: string,
	icon: string,
	rarity: string, -- "Common" | "Uncommon" | "Rare"
	minLevel: number, -- ab diesem Café-Level kommen solche Gäste
	weight: number, -- Häufigkeit innerhalb der Seltenheit
	shirt: Color3,
	pants: Color3,
	hat: string, -- Hut-Modell (siehe RigBuilder)
	bias: { [string]: number }, -- Bonus auf einzelne Werte
	perk: Perk?, -- besondere Fähigkeit des Berufs (wirkt beim Zombie)
}

-- Fähigkeiten der Berufe. kind:
--   cookSpeed     Koch: kocht um value schneller (0.15 = 15 %)
--   cookPortions  Koch: +value Portionen (Anteil)
--   cookFresh     Koch: Gericht bleibt value länger frisch
--   ingredientSave Koch: Chance value, dass keine Zutaten verbraucht werden
--   tipBonus      Kellner: +value Trinkgeld
--   payBonus      Kellner: Gast zahlt +value mehr für das Gericht
--   starHeal      Kellner: bediente Gäste machen value-mal mehr Stern-Abzug gut
--   toxinChance   Kellner: Chance value auf +1 Toxin pro Gast
--   walkSpeed     läuft value schneller
--   energySaver   verbraucht value weniger Energie
--   regen         erholt sich value schneller
--   zombieXP      sammelt value mehr Zombie-Erfahrung
--   raidAttack    +value Stärke bei Überfällen
export type Perk = { kind: string, value: number, text: string }

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local ZombieStats = {}

ZombieStats.StatMin = 1
ZombieStats.StatMax = 12
ZombieStats.EnergyMin = 50
ZombieStats.EnergyMax = 1250

-- Wahrscheinlichkeit der Seltenheiten (Rare erst ab Level der jeweiligen Berufe)
ZombieStats.RarityWeights = { Common = 65, Uncommon = 28, Rare = 7 }

-- Wertebereiche je Seltenheit
ZombieStats.RarityRanges = {
	Common = { stat = { 1, 5 }, energy = { 50, 400 } },
	Uncommon = { stat = { 3, 8 }, energy = { 250, 750 } },
	Rare = { stat = { 6, 12 }, energy = { 600, 1250 } },
}

ZombieStats.Professions = {
	{ id = "student", name = "Student", icon = "🎒", rarity = "Common", minLevel = 1, weight = 10, shirt = rgb(90, 140, 220), pants = rgb(60, 70, 110), hat = "Cap", bias = { speed = 1 },
		perk = { kind = "zombieXP", value = 0.5, text = "📚 Lernt schnell: +50 % Zombie-Erfahrung" } },
	{ id = "postman", name = "Postbote", icon = "📮", rarity = "Common", minLevel = 1, weight = 8, shirt = rgb(250, 210, 60), pants = rgb(50, 60, 120), hat = "Cap", bias = { energy = 100 },
		perk = { kind = "walkSpeed", value = 0.2, text = "📮 Kennt jeden Weg: läuft 20 % schneller" } },
	{ id = "grandpa", name = "Opa", icon = "👴", rarity = "Common", minLevel = 1, weight = 6, shirt = rgb(150, 120, 90), pants = rgb(100, 90, 80), hat = "Beanie", bias = { tip = 1 },
		perk = { kind = "tipBonus", value = 0.25, text = "👴 Charmeur: +25 % Trinkgeld beim Servieren" } },
	{ id = "tourist", name = "Touristin", icon = "📷", rarity = "Common", minLevel = 1, weight = 8, shirt = rgb(240, 120, 160), pants = rgb(240, 230, 200), hat = "SunHat", bias = { tip = 2 },
		perk = { kind = "payBonus", value = 0.1, text = "📷 Weltgewandt: Gäste zahlen 10 % mehr" } },
	{ id = "chef", name = "Köchin", icon = "🧑‍🍳", rarity = "Uncommon", minLevel = 2, weight = 8, shirt = rgb(245, 245, 245), pants = rgb(60, 60, 60), hat = "ChefHat", bias = { tip = 1, energy = 100 },
		perk = { kind = "cookSpeed", value = 0.15, text = "🧑‍🍳 Profiköchin: kocht 15 % schneller" } },
	{ id = "builder", name = "Bauarbeiter", icon = "👷", rarity = "Uncommon", minLevel = 3, weight = 8, shirt = rgb(255, 140, 40), pants = rgb(70, 90, 140), hat = "HardHat", bias = { energy = 150, attack = 1 },
		perk = { kind = "energySaver", value = 0.3, text = "👷 Zäh: braucht 30 % weniger Energie" } },
	{ id = "police", name = "Polizist", icon = "👮", rarity = "Uncommon", minLevel = 4, weight = 6, shirt = rgb(60, 90, 170), pants = rgb(30, 40, 80), hat = "PoliceCap", bias = { attack = 2 },
		perk = { kind = "raidAttack", value = 0.3, text = "👮 Einsatzkraft: +30 % Stärke bei Überfällen" } },
	{ id = "doctor", name = "Ärztin", icon = "🩺", rarity = "Uncommon", minLevel = 5, weight = 6, shirt = rgb(220, 240, 240), pants = rgb(120, 190, 190), hat = "None", bias = { energy = 200 },
		perk = { kind = "regen", value = 0.5, text = "🩺 Kennt sich aus: erholt sich 50 % schneller" } },
	{ id = "athlete", name = "Sportlerin", icon = "🏃", rarity = "Uncommon", minLevel = 6, weight = 6, shirt = rgb(230, 60, 60), pants = rgb(40, 40, 40), hat = "Headband", bias = { speed = 3 },
		perk = { kind = "walkSpeed", value = 0.35, text = "🏃 Sprinterin: läuft 35 % schneller" } },
	{ id = "rockstar", name = "Rockstar", icon = "🎸", rarity = "Rare", minLevel = 7, weight = 5, shirt = rgb(30, 30, 30), pants = rgb(80, 30, 100), hat = "Mohawk", bias = { tip = 3 },
		perk = { kind = "tipBonus", value = 0.5, text = "🎸 Star-Bonus: +50 % Trinkgeld beim Servieren" } },
	{ id = "ninja", name = "Ninja", icon = "🥷", rarity = "Rare", minLevel = 10, weight = 4, shirt = rgb(35, 35, 45), pants = rgb(35, 35, 45), hat = "Mask", bias = { speed = 2, attack = 2 },
		perk = { kind = "raidAttack", value = 0.5, text = "🥷 Schattenkämpfer: +50 % Stärke bei Überfällen" } },
	{ id = "skater", name = "Skaterin", icon = "🛹", rarity = "Uncommon", minLevel = 12, weight = 6, shirt = rgb(255, 150, 50), pants = rgb(90, 120, 70), hat = "Cap", bias = { speed = 3 },
		perk = { kind = "walkSpeed", value = 0.5, text = "🛹 Rollt durchs Café: läuft 50 % schneller" } },
	{ id = "astronaut", name = "Astronautin", icon = "🚀", rarity = "Rare", minLevel = 14, weight = 3, shirt = rgb(235, 235, 240), pants = rgb(200, 200, 210), hat = "Helmet", bias = { energy = 200, attack = 1, speed = 1, tip = 1 },
		perk = { kind = "energySaver", value = 0.5, text = "🚀 Schwerelos: braucht 50 % weniger Energie" } },
	{ id = "firefighter", name = "Feuerwehrmann", icon = "🧑‍🚒", rarity = "Uncommon", minLevel = 16, weight = 6, shirt = rgb(200, 40, 40), pants = rgb(170, 30, 30), hat = "HardHat", bias = { energy = 200, attack = 1 },
		perk = { kind = "cookFresh", value = 0.5, text = "🧑‍🚒 Brandschutz: Gerichte bleiben 50 % länger frisch" } },
	{ id = "gardener", name = "Gärtnerin", icon = "🌻", rarity = "Uncommon", minLevel = 18, weight = 6, shirt = rgb(90, 160, 80), pants = rgb(70, 120, 60), hat = "SunHat", bias = { energy = 150 },
		perk = { kind = "ingredientSave", value = 0.25, text = "🌻 Eigener Garten: 25 % Chance, keine Zutaten zu verbrauchen" } },
	{ id = "clown", name = "Clown", icon = "🤡", rarity = "Uncommon", minLevel = 20, weight = 5, shirt = rgb(240, 80, 160), pants = rgb(80, 160, 240), hat = "Party", bias = { tip = 2 },
		perk = { kind = "starHeal", value = 2, text = "🤡 Gute Laune: bediente Gäste heben die Sterne 3× so stark" } },
	{ id = "detective", name = "Detektiv", icon = "🕵️", rarity = "Uncommon", minLevel = 23, weight = 5, shirt = rgb(200, 170, 120), pants = rgb(120, 90, 60), hat = "Top", bias = { tip = 1, speed = 1 },
		perk = { kind = "toxinChance", value = 0.08, text = "🕵️ Spürnase: 8 % Chance auf +1 🧪 pro Gast" } },
	{ id = "pirate", name = "Pirat", icon = "🏴‍☠️", rarity = "Rare", minLevel = 26, weight = 4, shirt = rgb(240, 240, 230), pants = rgb(40, 40, 40), hat = "Top", bias = { attack = 2, tip = 2 },
		perk = { kind = "payBonus", value = 0.2, text = "🏴‍☠️ Beutezug: Gäste zahlen 20 % mehr" } },
	{ id = "scientist", name = "Wissenschaftlerin", icon = "🔬", rarity = "Rare", minLevel = 30, weight = 4, shirt = rgb(245, 245, 250), pants = rgb(90, 60, 130), hat = "None", bias = { energy = 250 },
		perk = { kind = "cookPortions", value = 0.2, text = "🔬 Formel verfeinert: +20 % Portionen beim Kochen" } },
	{ id = "wizard", name = "Zauberer", icon = "🧙", rarity = "Rare", minLevel = 35, weight = 3, shirt = rgb(40, 50, 140), pants = rgb(40, 50, 140), hat = "Top", bias = { energy = 200, tip = 2 },
		perk = { kind = "cookSpeed", value = 0.3, text = "🧙 Kochzauber: kocht 30 % schneller" } },
} :: { Profession }

-- Fähigkeit eines Zombies (aus seinem früheren Beruf; Spezial-Zombies haben keine)
function ZombieStats.PerkOf(zombie: any): Perk?
	if type(zombie) ~= "table" or zombie.special then
		return nil
	end
	for _, profession in ZombieStats.Professions do
		if profession.id == zombie.profession then
			return profession.perk
		end
	end
	return nil
end

-- Wert einer Fähigkeit (0 = hat sie nicht)
function ZombieStats.PerkValue(zombie: any, kind: string): number
	local perk = ZombieStats.PerkOf(zombie)
	return if perk and perk.kind == kind then perk.value else 0
end

ZombieStats.SkinColors = { rgb(255, 214, 180), rgb(234, 184, 146), rgb(198, 140, 100), rgb(140, 96, 64), rgb(250, 226, 200) }
ZombieStats.HairColors = { rgb(60, 40, 30), rgb(200, 160, 80), rgb(30, 30, 30), rgb(180, 80, 40), rgb(200, 200, 200) }
ZombieStats.ZombieSkin = rgb(150, 200, 120)

-- Energy-Regeln
ZombieStats.EnergyCostCook = 15 -- pro gestartetem Kochvorgang
ZombieStats.EnergyCostServe = 5 -- pro serviertem Gericht
ZombieStats.RestRegenPerMinute = 0.25 -- Anteil der Max-Energy pro Minute in Ruhe (ohne Lounge): leer -> voll in 4 Min.
ZombieStats.LoungeRegenMultiplier = 2 -- im Sargbett/Sofa: leer -> voll in 2 Min.
ZombieStats.GraveRegenMultiplier = 1.5 -- im eigenen Grab auf dem Friedhof neben dem Café
-- Offline schlafen alle Zombies auf dem Friedhof. Arbeitende Zombies erholen sich dabei langsam
-- (sonst wäre kurz aus- und wieder einloggen ein Trick zum Gratis-Auffüllen):
ZombieStats.OfflineRegenPerMinute = 1 / 45 -- leer -> voll in 45 Min.
ZombieStats.OfflineRegenDelay = 300 -- die ersten 5 Min. offline bringen nichts
ZombieStats.OfflineSleepMin = 60 -- ab so vielen Sekunden offline liegen die Zombies beim Einloggen im Grab
ZombieStats.OverworkAttackChance = 0.3 -- erschöpfter Zombie greift statt zu arbeiten einen Gast an
ZombieStats.ToxinPerRefillEnergy = 150 -- 1 Toxin je so viel fehlender Energy (mindestens 1)

-- Zombie-Plätze: Basis + pro 3 Level einer + Lounge-Kapazität
ZombieStats.BaseSlots = 3 -- 2 Start-Zombies + 1 Platz fürs Tutorial-Infizieren
ZombieStats.MaxSlots = 30
ZombieStats.LevelsPerLoungeSlot = 4 -- Lounge-Plätze zählen nur bis Level/4 (Level 8 = max. 2, Level 20 = max. 5)

-- Mögliche Rollen
ZombieStats.Roles = {
	{ id = "Cook", name = "Koch", icon = "🍳" },
	{ id = "Waiter", name = "Kellner", icon = "🍽️" },
	{ id = "Rest", name = "Ruhe", icon = "💤" },
}

-- Namen für neue Zombies (Spieler kann umbenennen)
ZombieStats.Names = {
	"Schlurfi", "Matschbert", "Gruselinde", "Moderich", "Zombert", "Glibberta", "Hirnhilde", "Knochen-Kurt",
	"Fauli", "Stöhn-Steffi", "Wankelbert", "Rumpel", "Modergard", "Ächz-Achim", "Bröselinde", "Zottel",
}

-- Hüte für Zombies (Outfit). price = Cash, toxinPrice = Toxin. Einmal kaufen, beliebig oft tragen.
ZombieStats.Hats = {
	{ id = "None", name = "Kein Hut", icon = "🚫", price = 0 },
	{ id = "ChefHat", name = "Kochmütze", icon = "🧑‍🍳", price = 500 },
	{ id = "Party", name = "Partyhut", icon = "🎉", price = 1_000 },
	{ id = "Top", name = "Zylinder", icon = "🎩", toxinPrice = 5 },
	{ id = "Pumpkin", name = "Kürbiskopf", icon = "🎃", toxinPrice = 10 },
	{ id = "Crown", name = "Krone", icon = "👑", toxinPrice = 20 },
} :: { any }

-- Spezial-Zombies (über Grabsteine beschworen)
ZombieStats.Specials = {
	Snow = {
		name = "Schnee-Zombie",
		icon = "❄️",
		scale = 1.5,
		skin = rgb(220, 240, 255),
		shirt = rgb(170, 210, 240),
		pants = rgb(120, 160, 200),
		hat = "Beanie",
		stats = { energy = 1250, tip = 8, speed = 6, attack = 12 },
		max = 3,
	},
	-- Aus einem Promi-Gast infiziert (Configs/Customers.Special.Celebrity)
	Star = {
		name = "Star-Zombie",
		icon = "🌟",
		scale = 1.15,
		skin = rgb(250, 220, 160),
		shirt = rgb(255, 210, 60),
		pants = rgb(60, 50, 90),
		hat = "Top",
		stats = { energy = 1100, tip = 12, speed = 9, attack = 6 },
		max = 99,
	},
	-- Gamepass "Graf Knoblauch" (Configs/Monetization)
	Vampire = {
		name = "Graf Knoblauch",
		icon = "🧛",
		scale = 1.2,
		skin = rgb(220, 220, 240),
		shirt = rgb(30, 20, 40),
		pants = rgb(20, 16, 26),
		hat = "Top",
		stats = { energy = 1250, tip = 11, speed = 11, attack = 11 },
		max = 1,
	},
} :: { [string]: any }

---------------------------------------------------------------------
-- Zombie-Level: Zombies sammeln Erfahrung (Kochen/Servieren) und steigen bis MaxLevel auf.
-- Jeder Aufstieg: +1 auf einen zufälligen Wert (max. StatMax) und +5 % Max-Energy.
-- Fähigkeiten: ab Level 5 "Profi" (+10 %), ab Level 10 "Legende" (+25 %):
--   Koch    -> mehr Portionen bei Gerichten, die er kocht
--   Kellner -> mehr Trinkgeld bei Gästen, die er bedient
---------------------------------------------------------------------
ZombieStats.MaxLevel = 10
ZombieStats.XPPerCook = 4
ZombieStats.XPPerServe = 1

function ZombieStats.XPForNextLevel(level: number): number
	return math.floor(15 * level ^ 1.6 + 0.5)
end

function ZombieStats.SkillBonus(level: number?): number
	local value = level or 1
	if value >= 10 then
		return 0.25
	elseif value >= 5 then
		return 0.1
	end
	return 0
end

function ZombieStats.SkillName(level: number?): string?
	local value = level or 1
	if value >= 10 then
		return "Legende"
	elseif value >= 5 then
		return "Profi"
	end
	return nil
end

---------------------------------------------------------------------
-- Funktionen
---------------------------------------------------------------------
function ZombieStats.GetProfession(id: string): Profession?
	for _, profession in ZombieStats.Professions do
		if profession.id == id then
			return profession
		end
	end
	return nil
end

function ZombieStats.GetHat(id: string): any
	for _, hat in ZombieStats.Hats do
		if hat.id == id then
			return hat
		end
	end
	return nil
end

-- Toxin-Kosten für das Infizieren (1..80, teurer bei besseren Werten)
function ZombieStats.GetInfectCost(stats: Stats): number
	local statSum = stats.tip + stats.speed + stats.attack -- 3..36
	local statPart = (statSum - 3) / 33 * 55
	local energyPart = (stats.energy - ZombieStats.EnergyMin) / (ZombieStats.EnergyMax - ZombieStats.EnergyMin) * 24
	return math.clamp(math.floor(1 + statPart + energyPart + 0.5), 1, 80)
end

-- Toxin-Kosten für sofortiges Auffüllen
function ZombieStats.GetRefillCost(missingEnergy: number): number
	if missingEnergy <= 0 then
		return 0
	end
	return math.max(1, math.ceil(missingEnergy / ZombieStats.ToxinPerRefillEnergy))
end

-- Maximale Anzahl Zombies
function ZombieStats.GetMaxZombies(level: number, loungeCapacity: number): number
	-- Lounge-Möbel (Sofa) bringen höchstens 1 Extra-Platz pro 4 Café-Level (sonst unbegrenzt kaufbar)
	local loungeBonus = math.min(loungeCapacity, level // ZombieStats.LevelsPerLoungeSlot)
	return math.min(ZombieStats.MaxSlots, ZombieStats.BaseSlots + level // 3 + loungeBonus)
end

-- Lauftempo (Studs/s) aus dem Speed-Wert
function ZombieStats.WalkSpeed(speed: number, isZombie: boolean): number
	local base = if isZombie then 6 else 8
	return base + speed * 0.6
end

return ZombieStats
]=])

install("ReplicatedStorage", {"Shared", "Models"}, "ModelFactory", "ModuleScript", [=[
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
]=])

install("ReplicatedStorage", {"Shared", "Models"}, "RigBuilder", "ModuleScript", [=[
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
]=])

if type(recording) == "string" then
	pcall(function()
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end)
end
print(("[Installer] Teil 3/17 fertig: %d Skripte installiert, %d Fehler"):format(installed, failed))
