# Weitere Bilder für das Zombie-Café (Gemini-Prompts)

Sortiert nach Wichtigkeit. **Teil A ist das Wichtigste**, denn danach entscheiden Spieler, ob sie dein Spiel überhaupt anklicken.

**Sicherheit wegen deiner Sperre:** alles niedlich und ohne Wunden, Blut, Gehirne oder Augäpfel. Bilder einzeln hochladen und vorher anschauen.

---

## A · Roblox-Spielseite (Creator Hub → dein Spiel → Grundlegende Infos)

### A1 · Spiel-Icon (quadratisch, 512 × 512)
Kommt im Creator Hub unter **Icon** rein, nicht in Studio. Text ist hier erlaubt.
```
Square game icon for a cute-spooky Roblox game called "Zombie-Café". A friendly cartoon zombie chef with green skin, big round eyes and a white chef hat, grinning and holding up a steaming plate with a colorful burger, in front of a cozy glowing café at night with a big full moon. Bold chunky cartoon style, thick dark outlines, bright saturated colors, purple night sky, warm orange window light. The title "Zombie-Café" in big bubbly green letters with a dark outline at the top. Cute, funny, not scary, no blood, no wounds, no gore. 1:1 square image, everything important in the center.
```

### A2 · Vorschaubilder (16:9, 1920 × 1080), am besten 3 Stück
Kommen im Creator Hub unter **Thumbnails**. Ohne Text: Roblox mag Text in Thumbnails nicht, und es sieht ohne ohnehin besser aus.

**Thumbnail 1, das Café:**
```
Wide 16:9 cartoon illustration for a cute-spooky Roblox restaurant game. Cozy isometric view into a zombie café: a green zombie chef cooks at a stove with a little cloud of steam, a blue zombie waiter in a bow tie carries a tray with a burger, happy cartoon guests sit at wooden tables, checkered floor, pumpkins, candles and fairy lights. Bold chunky cartoon style, thick outlines, bright saturated colors, warm lighting, funny and friendly, not scary, no blood, no wounds, no gore, no text, no letters.
```

**Thumbnail 2, die Sammelwelt mit Pets:**
```
Wide 16:9 cartoon illustration for a cute-spooky Roblox pet collecting game. A small player character runs through a colorful low-poly spooky garden with giant pumpkins, glowing mushrooms and treasure piles, followed by three cute chibi pets: a green slime blob, a little ghost and a tiny bat. Coins and sparkles fly out of a cracked pile of ingredients. Bold chunky cartoon style, thick outlines, bright saturated colors, purple sky, fun and energetic, not scary, no blood, no gore, no text, no letters.
```

**Thumbnail 3, ein Überfall:**
```
Wide 16:9 cartoon illustration for a cute-spooky Roblox game. A funny food fight: a team of cute cartoon zombies in chef hats and aprons storms a rival fast food stand, throwing pies and tomatoes, while a surprised cook with a paper hat ducks behind the counter. Splashes of whipped cream and ketchup-colored sauce (clearly food), flying french fries, comic action lines. Bold chunky cartoon style, thick outlines, bright saturated colors, silly and funny, not scary, no blood, no wounds, no gore, no text, no letters.
```

---

## B · Robux-Shop (Bild ersetzt das Emoji auf der Karte im Spiel)

**Einbauen:** wie bei den Knöpfen: `ReplicatedStorage → Assets → UIIcons` → StringValue mit dem Namen aus der Überschrift (z. B. `store_doubleCash`), Value = Bild-ID. Das Spiel sucht sie schon, also einfach hochladen und eintragen.

**Tipp:** Dieselben Bilder kannst du im Creator Hub auch als Icon für die echten Gamepässe und Produkte nehmen, wenn du die anlegst.

**Gemeinsamer Stil** (bei jedem Prompt hinten anhängen):
```
Game shop icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no skulls, no blood, no border, no frame, no drop shadow. Square 1:1 image on a plain pure white background.
```

| StringValue | Motiv (vorne in den Prompt) |
|---|---|
| `store_doubleCash` | `Two overflowing cartoon money sacks side by side with gold coins spilling out and sparkles.` |
| `store_fastCook` | `A small black cooking pan with a lightning bolt and speed lines, a fried egg flying out of it.` |
| `store_extraSlots` | `A cute little spooky hotel building with three glowing windows and a tiny bat on the roof.` |
| `store_vipZombie` | `A cute chibi vampire zombie with pale green skin, a black cape with red lining, a golden crown and a friendly grin.` |
| `store_toxinSmall` | `One small round glass bottle with glowing green liquid and a cork.` |
| `store_toxinMedium` | `A medium metal canister with a glowing green liquid drip.` |
| `store_toxinLarge` | `A big wooden barrel overflowing with glowing green bubbling liquid.` |
| `store_cashCase` | `An open brown leather briefcase full of gold coins and green banknotes.` |
| `store_boostIngredients` | `A woven basket overflowing with a pumpkin, mushrooms, a carrot and a jar of green jam, with an upward arrow made of sparkles.` |
| `store_boostCash` | `A money sack with a rocket strapped to it, flying upward with gold coins trailing behind.` |
| `store_boostLuck` | `A shiny four-leaf clover next to a cute spotted pet egg, surrounded by sparkles.` |

---

## C · Weltkarte der Überfälle

### C1 · Kartenhintergrund · StringValue `mapBackground`
Ersetzt die grüne Wiese im Fenster „Weltkarte“. Die Cafés werden darübergelegt, also **keine Gebäude** ins Bild!
```
Top-down cartoon treasure map style game background, wide 16:9. A cute spooky countryside seen from above: green meadows, a winding dirt road, small forests, a little river with a wooden bridge, pumpkin fields, a misty graveyard corner and dark hills at the top edge. Plenty of empty open space for icons. Bold chunky cartoon style, soft colors, slightly faded so icons on top stay readable, no buildings, no characters, no text, no letters, no labels, no compass rose.
```

### C2 · Die 6 Konkurrenz-Lokale (ersetzen die Emojis auf der Karte)
Gleicher Stil wie die Knöpfe:
```
Game UI icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no border, no frame, no drop shadow. Square 1:1 image on a plain pure white background.
```

| StringValue | Motiv |
|---|---|
| `raid_fries` (Pommes-Pauls Imbiss) | `A tiny cartoon fast food stand shaped like a box of french fries.` |
| `raid_cakes` (Café Kreischkuchen) | `A tiny cartoon bakery shop with a giant strawberry cake on the roof.` |
| `raid_sushi` (Sushi-Samurai) | `A tiny cartoon sushi restaurant with a curved red roof and a big sushi roll sign.` |
| `raid_ranch` (Grill-Ranch Big Bob) | `A tiny cartoon wooden ranch house with a smoking grill and a cowboy hat on the roof.` |
| `raid_gourmet` (Le Gourmet Grauenhaft) | `A tiny cartoon fancy French restaurant with a striped awning and a golden cloche on the roof.` |
| `raid_castle` (Draculas Burg-Bistro) | `A tiny cute cartoon castle bistro with purple towers and a little bat flag, friendly not scary.` |

---

## D · Später schön zu haben

- **Ei-Symbole pro Gebiet:** haben wir schon als 3D-Modelle, nicht nötig.
- **Erfolgs-Medaillen** (Bronze, Silber, Gold) für das Sammelbuch.
- **Stammgast-Bonus:** Truhe für Tag 7.
- **Crew-Wappen:** 6 Wappen statt der Emojis 💀🎃👻🦇🧪🍔.

Sag Bescheid, wenn du einen davon willst, dann baue ich die Stelle im Spiel ein und schreibe die Prompts.
