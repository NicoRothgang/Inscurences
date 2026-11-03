# Gemini-Prompts für die UI-Knöpfe

Jedes Bild ersetzt im Spiel ein Emoji. **Nur das Symbol** wird ersetzt, der farbige Knopf drumherum bleibt, also kein Knopf-Rahmen ins Bild!

## So geht's

1. Prompt in Gemini einfügen.
2. **Hintergrund entfernen** (Gemini kann keinen echten durchsichtigen Hintergrund): z. B. mit einem kostenlosen Online-Hintergrund-Entferner oder in Photopea (Zauberstab → Weiß löschen). Als **PNG** speichern, am besten 512 × 512.
3. In Studio hochladen: **Ansicht → Asset-Manager → Bilder importieren**. Danach Rechtsklick auf das Bild → **Copy Asset ID**.
4. Im Explorer: **ReplicatedStorage → Assets → UIIcons** → **+** → **StringValue** einfügen.
5. Den StringValue **genau wie den Namen in der Überschrift** benennen (z. B. `shop`) und bei **Value** die kopierte ID eintragen.
6. Spiel starten: Das Bild ist jetzt überall, wo vorher das Emoji war.

Die StringValues überschreibt kein Installer: Deine Bilder bleiben also auch nach Updates drin.

**Tipps:**
- Wenn das erste Symbol gut aussieht, hängst du es bei den nächsten Prompts an und schreibst vorne dazu: *„in exactly the same art style as the attached image“*. Dann passen alle zusammen.
- **Wegen deiner Sperre:** Bilder einzeln hochladen und vorher anschauen. Der Zombie-Kopf muss klar niedlich sein (keine Wunden, kein Blut).
- Nicht alles auf einmal nötig: Fang mit den 5 Knöpfen der unteren Leiste und den 3 Anzeigen oben an (Cash, Toxin, Sterne).

## Untere Leiste

### `shop` · Shop (ersetzt 🛒)
```
A small wooden shopping cart filled with a pumpkin and a jar of green potion. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

### `build` · Bauen (ersetzt 🔨)
```
A chunky cartoon hammer crossed with a wooden plank, with a tiny green slime drip. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

### `zombies` · Zombies (ersetzt 🧟)
```
A friendly cute cartoon zombie head with green skin, messy hair and a happy goofy smile, no wounds. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

### `cookbook` · Kochbuch (ersetzt 📖)
```
An open old cookbook with a purple cover, a wooden spoon lying on it and a little steam swirl. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

### `map` · Raids / Gebiete (ersetzt 🗺️)
```
A rolled-open treasure map with a red dotted path and an X mark. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

## Oben links

### `quests` · Aufträge (ersetzt 📜)
```
A parchment scroll with a red wax seal and a checkmark. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

### `leaderboard` · Rangliste (ersetzt 🏆)
```
A golden trophy cup with a small purple ribbon. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

### `store` · Robux-Shop (ersetzt 💎)
```
A big shiny green gemstone with sparkles. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

### `boosts` · Server-Boosts (ersetzt 🚀)
```
A small cartoon rocket with orange flames and a green toxic stripe. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

### `musicOn` · Musik an (ersetzt 🔊)
```
A cartoon speaker with three sound waves coming out. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

### `musicOff` · Musik aus (ersetzt 🔇)
```
A cartoon speaker with a red X next to it. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

### `world` · Sammelwelt (ersetzt 🌍)
```
A small round planet with a spooky purple forest and a tiny moon. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

### `bag` · Zutaten (ersetzt 🎒)
```
A brown leather backpack overflowing with a mushroom, a carrot and a green herb. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

## Sammelwelt

### `cafe` · Zurück ins Café (ersetzt 🏠)
```
A cozy little spooky café building with a glowing window and a coffee cup sign. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

### `pets` · Pets (ersetzt 🐾)
```
A purple paw print with a tiny heart. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

## Anzeigen oben

### `cash` · Cash (ersetzt 💰)
```
A money bag with gold coins spilling out. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

### `toxin` · Toxin (ersetzt 🧪)
```
A round glass flask filled with bubbling bright green toxic liquid. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

### `rating` · Sterne (ersetzt ⭐)
```
A plump golden star with a soft shine. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

## Kamera und Bauen

### `rotateLeft` · Nach links drehen (ersetzt ↺)
```
A thick curved arrow turning counter-clockwise. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

### `rotateRight` · Nach rechts drehen (ersetzt ↻)
```
A thick curved arrow turning clockwise. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

### `zoomIn` · Reinzoomen (ersetzt +)
```
A magnifying glass with a plus sign inside the lens. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

### `zoomOut` · Rauszoomen (ersetzt −)
```
A magnifying glass with a minus sign inside the lens. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

### `move` · Bewegen (ersetzt ✋)
```
A cartoon hand with four arrows pointing outward (move symbol). Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

### `confirm` · Bestätigen (ersetzt ✔)
```
A thick green checkmark. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```

### `cancel` · Abbrechen / Zurück (ersetzt ✕)
```
A thick red X. Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no labels, no stickers, no tiny details, no skulls, no bones, no blood, no border, no frame, no background shapes, no drop shadow, no ground shadow, no reflection. Square 1:1 image, the object floats on a plain pure white background.
```
