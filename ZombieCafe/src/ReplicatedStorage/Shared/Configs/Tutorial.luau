--!strict
--[[
	Tutorial  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Tutorial

	Schritte der Einführung beim ersten Start.
	condition (vom Client geprüft, Server prüft beim Abschluss nur die Reihenfolge):
	  "button"      Spieler drückt "Weiter"
	  "cooking"     irgendein Herd kocht
	  "counter"     irgendeine Theke hat ein Gericht
	  "served"      mindestens ein Gast wurde bedient (seit Tutorial-Start)
	  "infected"    mehr Zombies als zu Beginn
]]

local Tutorial = {}

Tutorial.Steps = {
	{ text = "Willkommen in deinem Zombie-Café! Deine Mitarbeiter sind... etwas speziell. Lass uns loslegen!", condition = "button" },
	{ text = "Tippe auf einen Herd und koche ein Matschbrötchen. Dein Koch-Zombie macht den Rest.", condition = "cooking" },
	{ text = "Warte, bis das Gericht fertig ist, und tippe dann auf den Herd. Es landet auf der Theke. Aber Vorsicht: Bleibt es zu lange liegen, verbrennt es!", condition = "counter" },
	{ text = "Gäste setzen sich an freie Tische. Dein Kellner-Zombie bringt ihnen das Essen. Warte, bis der erste Gast bedient wurde.", condition = "served" },
	{ text = "Tippe auf einen Gast und infiziere ihn. Das erste Mal geht aufs Haus, danach kostet es Toxin. Schon hast du einen neuen Mitarbeiter!", condition = "infected" },
	{ text = "Im Zombie-Menü (🧟) verteilst du Aufgaben. Erschöpfte Zombies brauchen Ruhe, sonst werden sie unberechenbar...", condition = "button" },
	{ text = "Mit Bauen (🔨) und Shop (🛒) richtest du dein Café ein. Über Raids (🗺️) überfällst du andere Cafés. Viel Spaß!", condition = "button" },
}

Tutorial.Reward = { cash = 500, toxin = 10 }

return Tutorial
