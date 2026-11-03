--!strict
--[[
	UIIcons  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/UIIcons

	Eigene Bilder für Knöpfe und Anzeigen statt Emojis.
	So kommt ein Bild ins Spiel (wird von Installern NIE überschrieben):
	  1. Bild hochladen (Studio: Ansicht -> Asset-Manager -> Bilder importieren) und die
	     Bild-ID kopieren (rechte Maustaste -> "Copy Asset ID").
	  2. In ReplicatedStorage -> Assets -> UIIcons einen "StringValue" einfügen.
	  3. Den StringValue genau wie den key unten benennen (z. B. "shop") und bei Value
	     die ID eintragen, z. B. rbxassetid://1234567890 (die Zahl allein geht auch).
	Gibt es zu einem key kein Bild, bleibt das Emoji.
	Ein Emoji kann an mehreren Stellen vorkommen – das Bild ersetzt es dann überall.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

export type Icon = { key: string, emoji: string, name: string, where: string }

local UIIcons = {}

UIIcons.List = {
	-- Untere Leiste (Café)
	{ key = "shop", emoji = "🛒", name = "Shop", where = "Untere Leiste, Bau-Modus" },
	{ key = "build", emoji = "🔨", name = "Bauen", where = "Untere Leiste" },
	{ key = "zombies", emoji = "🧟", name = "Zombies", where = "Untere Leiste" },
	{ key = "cookbook", emoji = "📖", name = "Kochbuch", where = "Untere Leiste" },
	{ key = "map", emoji = "🗺️", name = "Raids / Gebiete", where = "Untere Leiste, Sammelwelt" },
	-- Knöpfe oben links
	{ key = "quests", emoji = "📜", name = "Aufträge", where = "Oben links" },
	{ key = "leaderboard", emoji = "🏆", name = "Rangliste", where = "Oben links" },
	{ key = "store", emoji = "💎", name = "Robux-Shop", where = "Oben links" },
	{ key = "boosts", emoji = "🚀", name = "Server-Boosts", where = "Oben links" },
	{ key = "musicOn", emoji = "🔊", name = "Musik an", where = "Oben links" },
	{ key = "musicOff", emoji = "🔇", name = "Musik aus", where = "Oben links" },
	{ key = "world", emoji = "🌍", name = "Sammelwelt", where = "Oben links" },
	{ key = "bag", emoji = "🎒", name = "Zutaten", where = "Oben links, Sammelwelt" },
	-- Sammelwelt
	{ key = "cafe", emoji = "🏠", name = "Zurück ins Café", where = "Sammelwelt unten" },
	{ key = "pets", emoji = "🐾", name = "Pets", where = "Sammelwelt unten" },
	-- Anzeigen oben
	{ key = "cash", emoji = "💰", name = "Cash", where = "Obere Leiste, Verkaufen" },
	{ key = "toxin", emoji = "🧪", name = "Toxin", where = "Obere Leiste" },
	{ key = "rating", emoji = "⭐", name = "Sterne", where = "Obere Leiste" },
	-- Kamera und Bauen
	{ key = "rotateLeft", emoji = "↺", name = "Nach links drehen", where = "Kamera" },
	{ key = "rotateRight", emoji = "↻", name = "Nach rechts drehen", where = "Kamera, Bauen" },
	{ key = "zoomIn", emoji = "+", name = "Reinzoomen", where = "Kamera" },
	{ key = "zoomOut", emoji = "−", name = "Rauszoomen", where = "Kamera" },
	{ key = "move", emoji = "✋", name = "Bewegen", where = "Bauen" },
	{ key = "confirm", emoji = "✔", name = "Bestätigen", where = "Bauen" },
	{ key = "cancel", emoji = "✕", name = "Abbrechen / Zurück", where = "Bauen" },
} :: { Icon }

-- Texturen für Fenster-Effekte (keine Emojis, nur über den key): StringValue mit diesem
-- Namen in Assets/UIIcons anlegen
UIIcons.Textures = {
	{ key = "uiPattern", name = "Hintergrund-Muster (nahtlos, kachelbar)" },
	{ key = "uiGlow", name = "Weicher Leuchtfleck (rund, weiß, durchsichtiger Rand)" },
	{ key = "uiRays", name = "Strahlen-Kranz (weiß, durchsichtiger Hintergrund)" },
	{ key = "uiLoading", name = "Ladebildschirm-Bild (16:9, ohne Text)" },
	-- Kochbuch-Reiter: book_<id> aus Configs/Recipes.Books
	{ key = "book_Basics", name = "Kochbuch: Grundkochbuch" },
	{ key = "book_Grill", name = "Kochbuch: Grillmeister" },
	{ key = "book_Fried", name = "Kochbuch: Frittier-Fibel" },
	{ key = "book_Bakery", name = "Kochbuch: Moder-Bäckerei" },
	{ key = "book_Witch", name = "Kochbuch: Hexenküche" },
	{ key = "book_Wok", name = "Kochbuch: Wok-Wahnsinn" },
	{ key = "book_Smoker", name = "Kochbuch: Räucher-Rezepte" },
	{ key = "book_Ice", name = "Kochbuch: Eiskalte Desserts" },
	{ key = "book_Lab", name = "Kochbuch: Labor-Formeln" },
	{ key = "book_Event", name = "Kochbuch: Event" },
	{ key = "book_Loot", name = "Kochbuch: Beute" },
}

local byEmoji: { [string]: Icon } = {}
for _, icon in UIIcons.List do
	byEmoji[icon.emoji] = icon
end

-- Bild-ID für einen key aus Assets/UIIcons (nil = nicht hinterlegt)
function UIIcons.ImageForKey(key: string): string?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("UIIcons")
	local entry = folder and folder:FindFirstChild(key)
	if not entry then
		return nil
	end
	local value: string? = nil
	if entry:IsA("StringValue") then
		value = entry.Value
	elseif entry:IsA("Decal") then
		value = entry.Texture
	elseif entry:IsA("ImageLabel") or entry:IsA("ImageButton") then
		value = entry.Image
	end
	if not value or value == "" then
		return nil
	end
	-- nur die Zahl eingetragen? Dann Präfix ergänzen
	if string.match(value, "^%d+$") then
		value = "rbxassetid://" .. value
	end
	return value
end

-- Bild-ID für ein Emoji (nil = kein eigenes Bild, Emoji bleibt)
function UIIcons.ImageFor(emoji: string): string?
	local icon = byEmoji[emoji]
	return if icon then UIIcons.ImageForKey(icon.key) else nil
end

return UIIcons
