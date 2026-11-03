--!strict
--[[
	Events  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/Events

	Saison-Events. Läuft ein Event (nach UTC-Datum), gibt es
	  - Event-Rezepte (Kochbuch-Reiter "Event", Recipes mit source = "Event")
	  - Event-Deko im Shop (Furniture-Items mit event = "<id>")
	  - einen Einnahmen-Bonus (incomeBonus) und ein Banner oben im Spiel
	Außerhalb des Zeitraums sind Event-Rezepte und -Deko gesperrt (Gekauftes bleibt stehen).

	start/finish = { Monat, Tag } (einschließlich). Darf über den Jahreswechsel gehen.
]]

export type Event = {
	id: string,
	name: string,
	icon: string,
	description: string,
	start: { number },
	finish: { number },
	incomeBonus: number,
	color: Color3,
}

local Events = {}

-- Hauptschalter: false = keine Events (kein Banner, keine Event-Rezepte/-Deko, kein Bonus).
-- Wird wieder eingeschaltet, sobald es das eigene Event-Café gibt (geplant: Weihnachten).
Events.Enabled = false

Events.List = {
	{
		id = "halloween",
		name = "Halloween-Spuknacht",
		icon = "🎃",
		description = "Gruselige Event-Rezepte, Kürbis-Deko und +10 % Einnahmen!",
		start = { 10, 15 },
		finish = { 11, 5 },
		incomeBonus = 0.1,
		color = Color3.fromRGB(255, 130, 30),
	},
	{
		id = "christmas",
		name = "Zombie-Weihnacht",
		icon = "🎄",
		description = "Frostige Event-Rezepte, Weihnachts-Deko und +10 % Einnahmen!",
		start = { 12, 10 },
		finish = { 1, 6 },
		incomeBonus = 0.1,
		color = Color3.fromRGB(80, 180, 110),
	},
	{
		id = "spring",
		name = "Frühlings-Moder",
		icon = "🌸",
		description = "Blühende Event-Rezepte, Blumen-Deko und +10 % Einnahmen!",
		start = { 3, 20 },
		finish = { 4, 20 },
		incomeBonus = 0.1,
		color = Color3.fromRGB(240, 140, 200),
	},
	{
		id = "summer",
		name = "Sommer-Grusel",
		icon = "🏖️",
		description = "Heiße Event-Rezepte, Strand-Deko und +10 % Einnahmen!",
		start = { 7, 1 },
		finish = { 8, 31 },
		incomeBonus = 0.1,
		color = Color3.fromRGB(80, 190, 240),
	},
} :: { Event }

local function dayOfYear(month: number, day: number): number
	return month * 100 + day
end

-- Läuft das Event zu diesem Zeitpunkt (UTC)?
function Events.IsActive(event: Event, timestamp: number?): boolean
	if not Events.Enabled then
		return false
	end
	local date = os.date("!*t", timestamp or os.time()) :: any
	local today = dayOfYear(date.month, date.day)
	local from = dayOfYear(event.start[1], event.start[2])
	local to = dayOfYear(event.finish[1], event.finish[2])
	if from <= to then
		return today >= from and today <= to
	end
	-- über den Jahreswechsel (z. B. 10.12. bis 6.1.)
	return today >= from or today <= to
end

function Events.Get(id: string): Event?
	for _, event in Events.List do
		if event.id == id then
			return event
		end
	end
	return nil
end

function Events.IsIdActive(id: string?, timestamp: number?): boolean
	if not id then
		return false
	end
	local event = Events.Get(id)
	return event ~= nil and Events.IsActive(event, timestamp)
end

-- Aktuell laufendes Event (oder nil)
function Events.GetActive(timestamp: number?): Event?
	for _, event in Events.List do
		if Events.IsActive(event, timestamp) then
			return event
		end
	end
	return nil
end

return Events
