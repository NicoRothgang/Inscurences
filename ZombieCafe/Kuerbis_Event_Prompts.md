# 🎃 Kürbis-Fest: Gemini-Prompts für alles Neue

Alles im Event läuft schon **ohne** eigene Modelle (Platzhalter in Kürbis-Orange und Lila). Jedes Bild, das du machst, ersetzt automatisch einen Platzhalter, und zwar **im Event-Raum und im Café** gleichzeitig.

## Ablauf
1. Prompt kopieren, in Gemini einfügen. Für den gleichen Stil am besten ein fertiges Modell als Referenz anhängen und vorne „In exactly the same art style as the attached image:“ schreiben.
2. **Möbel und Figuren:** Bild in Meshy → Blender → Studio. Den **Namen genau wie in der Überschrift** vergeben (z. B. `pumpkin_grill`).
   - Möbel → `ReplicatedStorage → Assets → Furniture`
   - Figuren → `ReplicatedStorage → Assets → Characters`
3. **Gerichte:** Bild als PNG an mich schicken (Hintergrund mache ich durchsichtig), dann Decal hochladen → `StringValue` mit dem Namen der id in `ReplicatedStorage → Assets → Dishes`.
4. **Konto-Sicherheit:** Jedes Bild vor dem Hochladen anschauen: keine Wunden, kein Blut, keine Knochen, keine Augen in Essen. Lade in **kleinen Gruppen** hoch (3–5 Bilder), nicht alles auf einmal.

**Bewegliche Teile** benennst du wie bei den anderen Herden (siehe `Herde_Teile_Benennen.md`): `Door_Links`, `Door_Window_Links`, `Platte_1`, `Knopf_1`, `Glut`, `Oel`, `Korb`, `Korb_Essen`, `Suppe`, `Pfanne`, `Schornstein`, Rest = `Body`. Die Animationen funktionieren im Event-Raum genauso wie im Café.

Für alle Herde hinten anhängen:
```
The appliance is complete from the floor to the top: it stands directly on the floor on a solid box-shaped cabinet base (no thin legs, no empty space underneath), the cooking surface is on top at waist height, the whole object is about as tall as it is deep. Do not show only the top part.
```

---

## 🔥 Die 5 Kürbis-Herde

### Kürbis-Ofen · `pumpkin_oven` (Anfänger-Herd, Ende der kostenlosen Reihe; im Café: alle Grund-Rezepte wie Level 15)
Teile: Ofentür `Door_Links` + Fenster `Door_Window_Links`, oben `Platte_1`, `Platte_2`, `Knopf_1`, `Knopf_2`, Rest `Body`
```
A single cute kitchen oven built into a giant carved orange pumpkin, about waist height, 1:1 square footprint: a round oven door with a glowing amber glass window on the front, two round hot plates on top, two little dial knobs shaped like pumpkin stems, a curly green vine with leaves wrapping around the side, small purple accents. Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, cozy Halloween harvest festival style, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

### Kürbis-Fritteuse · `pumpkin_fryer`
Teile: Öl `Oel`, Korb `Korb`, Pommes `Korb_Essen`, `Knopf_1`, Rest `Body`
```
A single cute deep fryer cabinet shaped like a squat orange pumpkin with the top cut open, about waist height, 1:1 square footprint: a basin of bubbling golden oil inside, a wire frying basket with a pumpkin-shaped handle hanging over it, one dial knob on the front, green vine and leaves on the side, small purple accents. Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, cozy Halloween harvest festival style, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

### Kürbis-Hexenkessel · `pumpkin_cauldron`
Teile: Suppe `Suppe` (in Studio orange einfärben), Feuer `Glut`, Rest `Body`
```
A single cute witch cauldron made from a giant hollowed-out orange pumpkin, standing on a small stone fire pit with glowing embers underneath, about waist height, 1:1 square footprint: thick orange pumpkin soup bubbling inside, a big wooden ladle leaning on the rim, curly green vine and two leaves, a small purple ribbon. Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, cozy Halloween harvest festival style, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

### Kürbis-Königsgrill · `pumpkin_grill` (der beste Herd, Ende von Premium+; im Café: kocht ALLE Rezepte wie Level 35)
**Doppelt so breit** (2 Felder). Teile: Glut `Glut`, Schranktüren `Door_Links` + `Door_Rechts`, `Knopf_1`, `Knopf_2`, Rest `Body`
```
A single wide royal barbecue grill cabinet decorated as a luxurious Halloween harvest grill with a small golden crown ornament on top, about twice as wide as deep (2:1 footprint), waist height: a black iron grate on top over glowing orange coals, the cabinet below painted dark purple with two small doors, little carved pumpkin lanterns on both front corners, two dial knobs, a curly green vine along the edge, a few autumn leaves. Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, cozy Halloween harvest festival style, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

### Kürbis-Eismaschine · `pumpkin_ice`
Teile: Deckel `Door` (Klappe), leuchtendes Eis `Window`, `Knopf_1`, Rest `Body`
```
A single cute soft-serve ice cream machine in the shape of a pale orange pumpkin with frosty white icing dripping from the top like snow, about waist height, 1:1 square footprint: a lid on top, a glowing frosty window on the front showing swirls of pumpkin ice cream, a lever and one dial knob, a little purple bow, a few sparkly ice crystals. Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, cozy Halloween harvest festival style, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

---

## 🪑 Theke, Tisch, Stuhl, Deko

### Kürbis-Theke · `pumpkin_counter`
**2 Felder breit.**
```
A single wide serving counter for a Halloween harvest café, about twice as wide as deep (2:1 footprint), waist height: dark purple wooden counter with a flat warm-orange countertop, a row of small carved pumpkins along the front panel, a green vine garland with leaves hanging along the edge, two tiny lanterns at the ends. Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

### Kürbis-Tisch · `pumpkin_table`
```
A single small round café table made from a big flat orange pumpkin as the tabletop, standing on a short thick green stem as the table leg, a curly vine around the base, a tiny candle in a mini pumpkin in the middle, 1:1 square footprint, normal table height. Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, cute and spooky, not scary, no blood, no text. Isometric 3/4 view, single object, centered, plain dark background, soft lighting.
```

### Kürbis-Stuhl · `pumpkin_chair`
```
A single cute café chair: the seat is a small round orange pumpkin cushion, the backrest is a big green pumpkin leaf, four short wooden legs painted dark purple, a curly vine on the side, 1:1 square footprint, normal chair height. The front of the chair faces the viewer. Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, single object, centered, plain dark background, soft lighting.
```

### Kürbis-Laterne · `pumpkin_lantern`
```
A single tall standing lantern decoration: a dark iron lamp post about as tall as a person, with a glowing carved jack-o'-lantern hanging at the top as the lamp, warm orange light, a green vine winding up the post, a small pile of autumn leaves at the base. Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, friendly smiling pumpkin face, cute and spooky, not scary, no blood, no text. Isometric 3/4 view, single object, centered, plain dark background, soft lighting.
```

### Vogelscheuche · `pumpkin_scarecrow`
```
A single friendly scarecrow decoration standing on a wooden post: a smiling carved pumpkin as the head with a floppy purple witch hat, a patched orange-and-brown plaid shirt stuffed with straw, straw poking out of the sleeves, arms stretched out on a wooden cross bar, a little black crow sitting on one arm, about as tall as a person. Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, cute and funny, not scary, no blood, no text. Isometric 3/4 front view, single object, centered, plain dark background, soft lighting.
```

---

## 🍽️ Die 8 Event-Gerichte

Stil wie in `Gerichte_Prompts.md`: das **Matschbrötchen als Referenz** anhängen.

### Kürbis-Muffins · `ev_muffins` (Kürbis-Ofen, 30 s)
```
In exactly the same art style as the attached image: Three cute orange pumpkin muffins with swirly cream frosting, a little green leaf and a tiny chocolate pumpkin on top of each, in paper cups. Game icon for a cute-spooky Roblox zombie café game, slight 3/4 view from above, served on a small cute plate, bold chunky cartoon shapes, thick dark outline, glossy highlights, small sparkles, bright saturated colors, appetizing like a candy shop icon, cute and spooky, not gross, no body parts, no eyes, no bones, no skulls, no blood, no gore, no text, no letters, no border, no drop shadow. Square 1:1 image, the food floats on a plain pure white background.
```

### Kürbis-Gruselbrot · `ev_bread` (Kürbis-Ofen, 5 min)
```
In exactly the same art style as the attached image: A round golden-orange pumpkin bread loaf shaped like a little pumpkin, with a pretzel stick as the stem and a green leaf, a smiling face scored into the crust, a few pumpkin seeds on top, on a small wooden board. Game icon for a cute-spooky Roblox zombie café game, slight 3/4 view from above, bold chunky cartoon shapes, thick dark outline, glossy highlights, small sparkles, bright saturated colors, appetizing like a candy shop icon, cute and spooky, not gross, no body parts, no eyes, no bones, no skulls, no blood, no gore, no text, no letters, no border, no drop shadow. Square 1:1 image, the food floats on a plain pure white background.
```

### Kürbis-Pommes · `ev_fries` (Kürbis-Fritteuse, 1 min)
```
In exactly the same art style as the attached image: Crispy orange pumpkin fries in a little paper cone decorated with a smiling jack-o'-lantern print, a small dip bowl of creamy sauce next to it. Game icon for a cute-spooky Roblox zombie café game, slight 3/4 view from above, bold chunky cartoon shapes, thick dark outline, glossy highlights, small sparkles, bright saturated colors, appetizing like a candy shop icon, cute and spooky, not gross, no body parts, no eyes, no bones, no skulls, no blood, no gore, no text, no letters, no border, no drop shadow. Square 1:1 image, the food floats on a plain pure white background.
```

### Kürbis-Krapfen · `ev_donuts` (Kürbis-Fritteuse, 10 min)
```
In exactly the same art style as the attached image: Two fluffy round doughnuts dusted with cinnamon sugar and drizzled with orange pumpkin glaze, purple and orange sprinkles, one has a tiny candy pumpkin on top, on a small plate. Game icon for a cute-spooky Roblox zombie café game, slight 3/4 view from above, bold chunky cartoon shapes, thick dark outline, glossy highlights, small sparkles, bright saturated colors, appetizing like a candy shop icon, cute and spooky, not gross, no body parts, no eyes, no bones, no skulls, no blood, no gore, no text, no letters, no border, no drop shadow. Square 1:1 image, the food floats on a plain pure white background.
```

### Kürbis-Cremesuppe · `ev_soup` (Kürbis-Hexenkessel, 2 min)
```
In exactly the same art style as the attached image: A creamy bright orange pumpkin soup served inside a small hollowed-out pumpkin bowl with its lid leaning beside it, a swirl of cream and roasted pumpkin seeds on top, a little puff of steam. Game icon for a cute-spooky Roblox zombie café game, slight 3/4 view from above, bold chunky cartoon shapes, thick dark outline, glossy highlights, small sparkles, bright saturated colors, appetizing like a candy shop icon, cute and spooky, not gross, no body parts, no eyes, no bones, no skulls, no blood, no gore, no text, no letters, no border, no drop shadow. Square 1:1 image, the food floats on a plain pure white background.
```

### Kürbis-Hexentrank · `ev_potion` (Kürbis-Hexenkessel, 20 min)
```
In exactly the same art style as the attached image: A round glass potion bottle filled with glowing orange pumpkin spice drink with tiny swirling sparkles, a cork with a little green leaf, a purple ribbon around the neck, a small stick of cinnamon next to it. Game icon for a cute-spooky Roblox zombie café game, slight 3/4 view from above, bold chunky cartoon shapes, thick dark outline, glossy highlights, small sparkles, bright saturated colors, appetizing like a candy shop icon, cute and spooky, not gross, no body parts, no eyes, no bones, no skulls, no blood, no gore, no text, no letters, no border, no drop shadow. Square 1:1 image, the drink floats on a plain pure white background.
```

### Kürbis-Spieße · `ev_skewers` (Kürbis-Königsgrill, 8 min)
```
In exactly the same art style as the attached image: Two grilled skewers with roasted orange pumpkin cubes, golden corn pieces and green zucchini, nice grill marks, a light glaze shine, lying on a small wooden board with a sprig of herbs. Game icon for a cute-spooky Roblox zombie café game, slight 3/4 view from above, bold chunky cartoon shapes, thick dark outline, glossy highlights, small sparkles, bright saturated colors, appetizing like a candy shop icon, cute and spooky, not gross, no body parts, no eyes, no bones, no skulls, no blood, no gore, no text, no letters, no border, no drop shadow. Square 1:1 image, the food floats on a plain pure white background.
```

### Kürbis-Eisbecher · `ev_sundae` (Kürbis-Eismaschine, 45 min)
```
In exactly the same art style as the attached image: A tall glass sundae cup with layers of orange pumpkin ice cream and vanilla ice cream, whipped cream on top, caramel drizzle, a wafer roll and a tiny candy pumpkin, purple sprinkles. Game icon for a cute-spooky Roblox zombie café game, slight 3/4 view from above, bold chunky cartoon shapes, thick dark outline, glossy highlights, small sparkles, bright saturated colors, appetizing like a candy shop icon, cute and spooky, not gross, no body parts, no eyes, no bones, no skulls, no blood, no gore, no text, no letters, no border, no drop shadow. Square 1:1 image, the dessert floats on a plain pure white background.
```

---

## 🌾 Kürbis-Hof: die 3 Event-Zutaten (Breakables)

Diese Haufen bauen die Pets im **Kürbis-Hof** ab. Den Hof erreichst du über das orange Portal am Start-Platz der Zutaten-Welt oder über 🗺️ → Kürbis-Hof.
- Meshy auf **Low Poly** stellen.
- Name genau wie die id, Ordner `ReplicatedStorage → Assets → Breakables`.
- Für den großen Haufen (optional) heißt das Modell `<id>_big`.

### Festkürbis · `fest_pumpkin`
```
A small heap of three shiny round orange festival pumpkins with curly green stems and a few leaves, one has a little purple ribbon. Low-poly stylized game asset for a cute-spooky Roblox collecting game, flat colors, simple chunky shapes, few large faces, compact roughly cube-shaped silhouette, sits flat on the ground, cute and spooky, not scary, no blood, no gore, no text. Isometric 3/4 view, single object, centered, plain dark background, soft lighting.
```

### Herbstapfel · `fest_apple`
```
A small wooden crate overflowing with glossy red and golden autumn apples, a few orange leaves on top. Low-poly stylized game asset for a cute-spooky Roblox collecting game, flat colors, simple chunky shapes, few large faces, compact roughly cube-shaped silhouette, sits flat on the ground, cute and spooky, not scary, no blood, no gore, no text. Isometric 3/4 view, single object, centered, plain dark background, soft lighting.
```

### Ahornsirup · `fest_maple`
```
A little stack of two cute glass jars of golden maple syrup with cork lids, leaning against a small pile of red and orange maple leaves. Low-poly stylized game asset for a cute-spooky Roblox collecting game, flat colors, simple chunky shapes, few large faces, compact roughly cube-shaped silhouette, sits flat on the ground, cute and spooky, not scary, no blood, no gore, no text. Isometric 3/4 view, single object, centered, plain dark background, soft lighting.
```

---

## 🧑 Gäste

So wie in `Gaeste_Zombies_Prompts.md` gehst du vor:
- In Blender in `Head`, `Torso`, `Left Arm`, `Right Arm`, `Left Leg` und `Right Leg` trennen. Kleinteile heißen `Head_Hut` usw.
- Der Name in Studio ist **`Guest_<id>`**.
- Diese Gäste haben **keine** Zombie-Version.

### Die 10 Kürbis-Gäste im Event-Raum
Im Event-Raum laufen nur diese 10 Gäste herum.

#### 1 · Kürbiskopf · `Guest_pumpkin_head`
```
A cheerful cartoon character with a smiling carved orange pumpkin as the head (friendly triangle eyes and a big happy grin, warm glow inside), a green knitted scarf, a green sweater with a leaf pattern, brown trousers, brown boots. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, cute and funny, not scary, no blood, no gore, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

#### 2 · Kürbis-Hexe · `Guest_pumpkin_witch`
```
A cheerful cartoon young witch character: big purple pointy hat with an orange band and a tiny pumpkin charm, long purple dress with orange stars, striped orange-and-black stockings, little black boots, holding a small broom, rosy cheeks. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, cute and funny, not scary, no blood, no gore, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

#### 3 · Vogelscheuche · `Guest_pumpkin_scarecrow`
```
A cheerful cartoon scarecrow character: burlap sack face with a stitched happy smile and button eyes, floppy straw hat, straw poking out of the collar and sleeves, patched yellow-and-brown plaid shirt, blue patched overalls, brown boots. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, cute and funny, not scary, no blood, no gore, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

#### 4 · Kürbisgeist · `Guest_pumpkin_ghost`
```
A cheerful cartoon kid dressed in a cute white ghost costume (a soft white sheet with two big friendly oval eye holes and a smile), holding a small orange pumpkin candy bucket, light grey sneakers, the costume reaches just below the knees so the legs are visible. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, cute and funny, not scary, no blood, no gore, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

#### 5 · Fledermaus-Kind · `Guest_pumpkin_bat`
```
A cheerful cartoon kid in a cute bat costume: a black hoodie with little bat ears and small felt bat wings on the back, purple shorts, black-and-purple striped socks, black sneakers, holding a lollipop. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, cute and funny, not scary, no blood, no gore, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

#### 6 · Kürbis-Katze · `Guest_pumpkin_cat`
```
A cheerful cartoon kid in a cute black cat costume: a black onesie with cat ears on the hood, a long curly tail, an orange pumpkin-shaped belly patch, whisker face paint, orange mittens, holding a small yarn ball. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, cute and funny, not scary, no blood, no gore, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

#### 7 · Kürbis-Ritter · `Guest_pumpkin_knight`
```
A cheerful cartoon little knight: shiny silver toy armor with an orange pumpkin emblem on the chest, a small round helmet with an orange feather, an orange cape, a wooden toy sword and a round shield painted like a pumpkin. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, cute and funny, not scary, no blood, no gore, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

#### 8 · Kürbis-Bäckerin · `Guest_pumpkin_baker`
```
A cheerful cartoon baker woman: a tall white chef hat with a tiny pumpkin pin, a cream blouse, an orange apron with flour dust and a pumpkin pie print, rolled-up sleeves, holding a fresh pumpkin pie, brown shoes. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, cute and funny, not scary, no blood, no gore, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

#### 9 · Mumien-Kind · `Guest_pumpkin_mummy`
```
A cheerful cartoon kid wearing a cute mummy costume made of clean soft cream-colored fabric bandages wrapped loosely around the body and head (the friendly face is visible), a little orange pumpkin candy bag, small sneakers. Clean and cute fabric costume, no injuries. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, cute and funny, not scary, no blood, no gore, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

#### 10 · Kürbis-Zauberer · `Guest_pumpkin_wizard`
```
A cheerful cartoon young wizard: a tall dark blue wizard hat with orange stars and a pumpkin at the tip, a long dark blue robe with orange moon patterns, a fluffy white beard, round glasses, holding a wooden staff with a glowing mini pumpkin on top. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, cute and funny, not scary, no blood, no gore, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

### Die 3 dauerhaften Café-Gäste (einer pro Pass-Reihe)
Sie kommen nach dem Freischalten ab und zu als besondere Gäste in dein **Café**.

#### Kürbis-Bauer · `Guest_pumpkin_farmer`  (kostenlose Reihe, Stufe 15)
Im Café: zahlt 1,5× und lässt Zutaten für deine neuesten Gerichte da.
```
A cheerful cartoon pumpkin farmer character: wide straw hat with an orange band, bushy friendly beard, orange plaid flannel shirt with rolled-up sleeves, blue denim overalls, brown work boots, carrying a small orange pumpkin under one arm, a green bandana in the back pocket. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, cute and funny, not scary, no blood, no gore, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

#### Kürbis-Königin · `Guest_pumpkin_queen`  (👑 Premium, Stufe 20)
Im Café: zahlt 2× und lässt mehr Zutaten da.
```
A cheerful cartoon pumpkin queen character: a golden crown shaped like a pumpkin stem with green leaves, a puffy orange ball gown with purple ribbons and a pumpkin pattern, a purple velvet cape with golden trim, long orange gloves, holding a little scepter with a golden pumpkin on top, warm friendly smile. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, cute and funny, not scary, no blood, no gore, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

#### Graf Kürbisbart · `Guest_pumpkin_count`  (💎 Premium+, Stufe 25)
Im Café: zahlt 3× und lässt Zutaten und 2 Toxin da.
```
A cheerful cartoon nobleman character called Count Pumpkinbeard: tall black top hat with an orange ribbon and a small golden pumpkin pin, a curly orange beard and a twirly moustache, an elegant dark purple tailcoat with golden buttons, an orange waistcoat, a little monocle, black trousers, shiny shoes, a walking cane with a golden pumpkin handle. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, cute and funny, not scary, no blood, no gore, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

---

## 💎 Shop-Bilder für die neuen Robux-Angebote (optional)

Als `StringValue` in `Assets/UIIcons` mit dem Namen **`store_<key>`** (wie bei den anderen Shop-Bildern):

| Name | Angebot |
|---|---|
| `store_tripleHatch` | 🥚 3× Öffnen |
| `store_lucky` | 🍀 Glückspilz |
| `store_petSlots` | 🐾 Pet-Rudel |

```
Square game shop icon for a cute-spooky Roblox zombie café game: three colorful cartoon eggs bursting open at the same time with sparkles and little stars, a big golden "x3" badge shape without letters, bold chunky cartoon style, thick dark outlines, bright saturated colors, cute, not scary, no text, no letters. 1:1, plain transparent-looking white background.
```
```
Square game shop icon for a cute-spooky Roblox zombie café game: a glowing green four-leaf clover with golden sparkles floating above a cute cartoon egg, rainbow shine, bold chunky cartoon style, thick dark outlines, bright saturated colors, cute, not scary, no text, no letters. 1:1, plain white background.
```
```
Square game shop icon for a cute-spooky Roblox zombie café game: a happy group of five tiny cute cartoon pets (a slime, a bat, a ghost, a pumpkin creature and a little cat) walking together on glowing leashes, bold chunky cartoon style, thick dark outlines, bright saturated colors, cute, not scary, no text, no letters. 1:1, plain white background.
```
