--!strict
--[[
	Stoves  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Stoves

	Herd-Typen. Rezepte verweisen über Recipe.stoveType hierher, die kaufbaren
	Herd-Modelle über Furniture-Item.stoveType.

	speedMultiplier  < 1 = kocht schneller
	freshMultiplier  wie lange fertige Gerichte frisch bleiben, bevor sie verbrennen
	                 (< 1 = verbrennt schneller, > 1 = bleibt länger frisch)

	Upgrades kosten Toxin und gelten nur für den einzelnen Herd.
]]

export type StoveType = {
	name: string,
	description: string,
	speedMultiplier: number,
	freshMultiplier: number,
}

export type Upgrade = {
	toxin: number,
	speedMultiplier: number,
	bonusPortions: number,
	freshMultiplier: number,
}

local Stoves = {}

Stoves.Types = {
	Basic = { name = "Herd", description = "Für einfache Gerichte.", speedMultiplier = 1, freshMultiplier = 1 },
	Grill = { name = "Grill", description = "Heiß! Gerichte verbrennen hier schnell.", speedMultiplier = 1, freshMultiplier = 0.6 },
	Fryer = { name = "Fritteuse", description = "Frittiertes wird schnell matschig.", speedMultiplier = 1, freshMultiplier = 0.7 },
	Oven = { name = "Ofen", description = "Hält Gerichte lange warm.", speedMultiplier = 1, freshMultiplier = 1.4 },
	Cauldron = { name = "Kessel", description = "Suppen bleiben ewig frisch.", speedMultiplier = 1, freshMultiplier = 1.8 },
	Wok = { name = "Wok", description = "Schnell gebrutzelt, schnell kalt.", speedMultiplier = 1, freshMultiplier = 0.8 },
	Smoker = { name = "Räucherkammer", description = "Geräuchertes hält sich lange.", speedMultiplier = 1, freshMultiplier = 1.6 },
	IceCream = { name = "Eis-Sarg", description = "Eiskalte Desserts schmelzen kaum.", speedMultiplier = 1, freshMultiplier = 2 },
	Lab = { name = "Labor", description = "Verrückte Wissenschaft. Teuer, aber lohnend.", speedMultiplier = 1, freshMultiplier = 1.2 },
} :: { [string]: StoveType }

-- Upgrade-Stufen (gleich für alle Herd-Typen). Stufe 0 = nicht aufgewertet.
Stoves.Upgrades = {
	[1] = { toxin = 3, speedMultiplier = 0.9, bonusPortions = 1, freshMultiplier = 1.2 },
	[2] = { toxin = 8, speedMultiplier = 0.8, bonusPortions = 2, freshMultiplier = 1.4 },
	[3] = { toxin = 15, speedMultiplier = 0.7, bonusPortions = 4, freshMultiplier = 1.7 },
} :: { [number]: Upgrade }

Stoves.MaxUpgradeLevel = 3

return Stoves
