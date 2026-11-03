# Gemini-Prompts für alle 50 Herde

So geht's: Prompt kopieren → in Gemini (am besten mit einem deiner fertigen Herde als Stil-Referenz: „in exactly the same art style as the attached image“) → Bild in Meshy → in Studio importieren → **genau** wie in der Überschrift benennen → nach `ReplicatedStorage → Assets → Furniture`.

Tipp: Für den Anfang reicht **ein Modell pro Art** (die ersten Herde jeder Art: `stove_basic`, `stove_grill`, `stove_fryer`, `stove_oven`, `stove_cauldron`, `stove_fire_wok`, `stove_smoker`, `stove_ice_coffin`, `stove_lab`). Willst du, dass ein Modell für **alle** Herde der Art gilt, benenne es stattdessen `Stove_Basic`, `Stove_Grill`, `Stove_Fryer`, `Stove_Oven`, `Stove_Cauldron`, `Stove_Wok`, `Stove_Smoker`, `Stove_Ice`, `Stove_Lab`.

## Wichtig: einheitliche Höhe

Das Spiel setzt **zu niedrige Herde automatisch auf einen passenden Unterschrank** (in der Farbe des Herdes, mit Tür und Griff). So ist die Kochfläche bei allen Herden gleich hoch, auch wenn Meshy nur die „obere Hälfte“ baut. Deine schon fertigen Modelle musst du also nicht neu machen.

Für **neue** Modelle bekommst du schönere Ergebnisse, wenn du **hinten an jeden Prompt** diesen Satz hängst:
```
The appliance is complete from the floor to the top: it stands directly on the floor on a solid box-shaped cabinet base (no thin legs, no empty space underneath), the cooking surface is on top at waist height, the whole object is about as tall as it is deep. Do not show only the top part.
```
Bei Meshy zusätzlich darauf achten, dass das **Vorschaubild den ganzen Herd bis zum Boden** zeigt. Ist im Bild nur die Kochplatte zu sehen, baut Meshy auch nur die Platte.

## Level 1 · Rostiger Herd · `stove_basic`
_Alt, verbeult, aber er wird heiß. Für einfache Gerichte._

```
A single kitchen stove with two round burners on top and an oven door with a glowing window on the front, about waist height, 1:1 square footprint. Theme: "Rostiger Herd" – Alt, verbeult, aber er wird heiß. Für einfache Gerichte. Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 2 · Gusseisen-Herd · `stove_iron`
_Schwer, schwarz und zuverlässig._

```
A single kitchen stove with two round burners on top and an oven door with a glowing window on the front, about waist height, 1:1 square footprint. Theme: "Gusseisen-Herd" – Schwer, schwarz und zuverlässig. Main color RGB(70,70,80), glowing accents in RGB(255,140,60). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 3 · Knochengrill · `stove_grill`
_Ein breiter Grill mit glühenden Kohlen. Für Gegrilltes._

```
A single standing barbecue grill on four tall legs, cooking grate at waist height over glowing coals, about twice as wide as deep (2:1 footprint). Theme: "Knochengrill" – Ein breiter Grill mit glühenden Kohlen. Für Gegrilltes. Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 4 · Doppelflammen-Herd · `stove_twinflame`
_Zwei Flammen, doppelter Spaß._

```
A single kitchen stove with two round burners on top and an oven door with a glowing window on the front, about waist height, 1:1 square footprint. Theme: "Doppelflammen-Herd" – Zwei Flammen, doppelter Spaß. Main color RGB(80,120,190), glowing accents in RGB(120,200,255). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 5 · Blubber-Fritteuse · `stove_fryer`
_Das Fett blubbert verdächtig. Für Frittiertes._

```
A single deep fryer cabinet with a basin of bubbling golden oil and a frying basket on top, about waist height, 1:1 square footprint. Theme: "Blubber-Fritteuse" – Das Fett blubbert verdächtig. Für Frittiertes. Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 6 · Lava-Grill · `stove_lava_grill`
_Mit echter Lava. Fast echter._

```
A single standing barbecue grill on four tall legs, cooking grate at waist height over glowing coals, about twice as wide as deep (2:1 footprint). Theme: "Lava-Grill" – Mit echter Lava. Fast echter. Main color RGB(90,40,30), glowing accents in RGB(255,90,20). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 7 · Profi-Gasherd · `stove_gas`
_Wie in einer echten Großküche._

```
A single kitchen stove with two round burners on top and an oven door with a glowing window on the front, about waist height, 1:1 square footprint. Theme: "Profi-Gasherd" – Wie in einer echten Großküche. Main color RGB(190,190,200), glowing accents in RGB(80,160,255). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 8 · Moder-Ofen · `stove_oven`
_Backt langsam, aber mit Liebe. Für Aufläufe und Kuchen._

```
A single tall baking oven with a chimney and a large glowing oven window, about chest height, 1:1 square footprint. Theme: "Moder-Ofen" – Backt langsam, aber mit Liebe. Für Aufläufe und Kuchen. Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 9 · Doppel-Fritteuse · `stove_double_fryer`
_Zwei Körbe, doppelt so viel Fett._

```
A single deep fryer cabinet with a basin of bubbling golden oil and a frying basket on top, about waist height, 1:1 square footprint. Theme: "Doppel-Fritteuse" – Zwei Körbe, doppelt so viel Fett. Main color RGB(200,170,90), glowing accents in RGB(255,210,80). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 10 · Gruft-Grill · `stove_crypt_grill`
_Glüht lila. Niemand weiß, warum._

```
A single standing barbecue grill on four tall legs, cooking grate at waist height over glowing coals, about twice as wide as deep (2:1 footprint). Theme: "Gruft-Grill" – Glüht lila. Niemand weiß, warum. Main color RGB(70,70,90), glowing accents in RGB(160,120,255). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 11 · Steinofen · `stove_stone_oven`
_Uralter Steinofen aus einer Ruine._

```
A single tall baking oven with a chimney and a large glowing oven window, about chest height, 1:1 square footprint. Theme: "Steinofen" – Uralter Steinofen aus einer Ruine. Main color RGB(140,130,120), glowing accents in RGB(255,150,60). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 12 · Hexenkessel · `stove_cauldron`
_Grünes Blubbern, seltsamer Duft. Für Suppen und Toxin-Rezepte._

```
A single big round witch cauldron on three short legs over a small fire, bubbling glowing soup, about waist height, 1:1 square footprint. Theme: "Hexenkessel" – Grünes Blubbern, seltsamer Duft. Für Suppen und Toxin-Rezepte. Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 13 · Chrom-Herd · `stove_chrome`
_Glänzt so sehr, dass Zombies sich spiegeln._

```
A single kitchen stove with two round burners on top and an oven door with a glowing window on the front, about waist height, 1:1 square footprint. Theme: "Chrom-Herd" – Glänzt so sehr, dass Zombies sich spiegeln. Main color RGB(210,214,222), glowing accents in RGB(255,255,255). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 14 · Turbo-Fritteuse · `stove_turbo_fryer`
_Frittiert in Rekordzeit._

```
A single deep fryer cabinet with a basin of bubbling golden oil and a frying basket on top, about waist height, 1:1 square footprint. Theme: "Turbo-Fritteuse" – Frittiert in Rekordzeit. Main color RGB(220,80,60), glowing accents in RGB(255,230,90). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 15 · Vulkan-Grill · `stove_volcano_grill`
_Brodelt bedrohlich._

```
A single standing barbecue grill on four tall legs, cooking grate at waist height over glowing coals, about twice as wide as deep (2:1 footprint). Theme: "Vulkan-Grill" – Brodelt bedrohlich. Main color RGB(60,40,40), glowing accents in RGB(255,60,20). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 16 · Feuer-Wok · `stove_fire_wok`
_Hohe Flammen, schnelles Brutzeln. Für Nudeln und Reis._

```
A single wok cooking station: a cabinet with a ring of tall flames on top and a big wok pan full of noodles, about waist height, 1:1 square footprint. Theme: "Feuer-Wok" – Hohe Flammen, schnelles Brutzeln. Für Nudeln und Reis. Main color RGB(60,60,64), glowing accents in RGB(255,120,40). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 17 · Kupferkessel · `stove_copper_cauldron`
_Glänzendes Kupfer, grüne Brühe._

```
A single big round witch cauldron on three short legs over a small fire, bubbling glowing soup, about waist height, 1:1 square footprint. Theme: "Kupferkessel" – Glänzendes Kupfer, grüne Brühe. Main color RGB(190,110,60), glowing accents in RGB(120,255,120). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 18 · Backstuben-Ofen · `stove_bakery_oven`
_Duftet nach frischem Moder-Brot._

```
A single tall baking oven with a chimney and a large glowing oven window, about chest height, 1:1 square footprint. Theme: "Backstuben-Ofen" – Duftet nach frischem Moder-Brot. Main color RGB(240,220,190), glowing accents in RGB(255,170,80). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 19 · Neon-Herd · `stove_neon`
_Leuchtet die ganze Nacht._

```
A single kitchen stove with two round burners on top and an oven door with a glowing window on the front, about waist height, 1:1 square footprint. Theme: "Neon-Herd" – Leuchtet die ganze Nacht. Main color RGB(40,30,60), glowing accents in RGB(255,60,220). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 20 · Drachen-Wok · `stove_dragon_wok`
_Ein Drache hat hier mal reingeniest._

```
A single wok cooking station: a cabinet with a ring of tall flames on top and a big wok pan full of noodles, about waist height, 1:1 square footprint. Theme: "Drachen-Wok" – Ein Drache hat hier mal reingeniest. Main color RGB(150,30,30), glowing accents in RGB(255,200,40). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 21 · Gift-Fritteuse · `stove_poison_fryer`
_Das Öl ist grün. Das ist normal. Glaub uns._

```
A single deep fryer cabinet with a basin of bubbling golden oil and a frying basket on top, about waist height, 1:1 square footprint. Theme: "Gift-Fritteuse" – Das Öl ist grün. Das ist normal. Glaub uns. Main color RGB(90,140,60), glowing accents in RGB(150,255,60). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 22 · Räucherkammer · `stove_smoker`
_Räuchert langsam und gründlich. Gerichte bleiben lange gut._

```
A single tall wooden smokehouse cabinet with a small chimney puffing smoke and a door on the front, about head height, 1:1 square footprint. Theme: "Räucherkammer" – Räuchert langsam und gründlich. Gerichte bleiben lange gut. Main color RGB(110,80,60), glowing accents in RGB(200,200,200). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 23 · Höllen-Grill · `stove_hell_grill`
_Heißer geht nicht._

```
A single standing barbecue grill on four tall legs, cooking grate at waist height over glowing coals, about twice as wide as deep (2:1 footprint). Theme: "Höllen-Grill" – Heißer geht nicht. Main color RGB(120,20,20), glowing accents in RGB(255,40,0). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 24 · Krypta-Ofen · `stove_crypt_oven`
_Aus alten Grabplatten gemauert._

```
A single tall baking oven with a chimney and a large glowing oven window, about chest height, 1:1 square footprint. Theme: "Krypta-Ofen" – Aus alten Grabplatten gemauert. Main color RGB(80,80,100), glowing accents in RGB(140,200,255). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 25 · Brodelkessel · `stove_bubble_cauldron`
_Blubbert ohne Pause._

```
A single big round witch cauldron on three short legs over a small fire, bubbling glowing soup, about waist height, 1:1 square footprint. Theme: "Brodelkessel" – Blubbert ohne Pause. Main color RGB(50,60,50), glowing accents in RGB(200,255,80). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 26 · Blitz-Wok · `stove_lightning_wok`
_Elektrisch geladen. Haare stehen zu Berge._

```
A single wok cooking station: a cabinet with a ring of tall flames on top and a big wok pan full of noodles, about waist height, 1:1 square footprint. Theme: "Blitz-Wok" – Elektrisch geladen. Haare stehen zu Berge. Main color RGB(40,50,90), glowing accents in RGB(120,220,255). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 27 · Moor-Räucherei · `stove_bog_smoker`
_Räuchert mit echtem Moortorf._

```
A single tall wooden smokehouse cabinet with a small chimney puffing smoke and a door on the front, about head height, 1:1 square footprint. Theme: "Moor-Räucherei" – Räuchert mit echtem Moortorf. Main color RGB(70,90,60), glowing accents in RGB(160,220,120). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 28 · Eis-Sarg · `stove_ice_coffin`
_Ein Sarg voller Eis. Für eiskalte Desserts._

```
A single lying coffin-shaped ice cream freezer with a glass lid and frosty ice cubes inside, about waist height, about twice as wide as deep (2:1 footprint). Theme: "Eis-Sarg" – Ein Sarg voller Eis. Für eiskalte Desserts. Main color RGB(200,230,255), glowing accents in RGB(140,220,255). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 29 · Atom-Herd · `stove_atom`
_Kocht mit Strahlkraft._

```
A single kitchen stove with two round burners on top and an oven door with a glowing window on the front, about waist height, 1:1 square footprint. Theme: "Atom-Herd" – Kocht mit Strahlkraft. Main color RGB(230,230,80), glowing accents in RGB(120,255,80). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 30 · Plasma-Fritteuse · `stove_plasma_fryer`
_Frittiert mit reinem Plasma._

```
A single deep fryer cabinet with a basin of bubbling golden oil and a frying basket on top, about waist height, 1:1 square footprint. Theme: "Plasma-Fritteuse" – Frittiert mit reinem Plasma. Main color RGB(60,40,110), glowing accents in RGB(200,120,255). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 31 · Dunkelofen · `stove_dark_oven`
_Backt im Dunkeln. Riecht nach Abenteuer._

```
A single tall baking oven with a chimney and a large glowing oven window, about chest height, 1:1 square footprint. Theme: "Dunkelofen" – Backt im Dunkeln. Riecht nach Abenteuer. Main color RGB(30,30,36), glowing accents in RGB(170,80,255). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 32 · Geisterkessel · `stove_ghost_cauldron`
_Halb durchsichtig. Kocht trotzdem._

```
A single big round witch cauldron on three short legs over a small fire, bubbling glowing soup, about waist height, 1:1 square footprint. Theme: "Geisterkessel" – Halb durchsichtig. Kocht trotzdem. Main color RGB(200,210,230), glowing accents in RGB(180,240,255). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 33 · Frost-Sarg · `stove_frost_coffin`
_Noch kälter. Noch sargiger._

```
A single lying coffin-shaped ice cream freezer with a glass lid and frosty ice cubes inside, about waist height, about twice as wide as deep (2:1 footprint). Theme: "Frost-Sarg" – Noch kälter. Noch sargiger. Main color RGB(150,200,240), glowing accents in RGB(220,250,255). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 34 · Sturm-Wok · `stove_storm_wok`
_Wirbelt Nudeln durch die Luft._

```
A single wok cooking station: a cabinet with a ring of tall flames on top and a big wok pan full of noodles, about waist height, 1:1 square footprint. Theme: "Sturm-Wok" – Wirbelt Nudeln durch die Luft. Main color RGB(90,100,120), glowing accents in RGB(200,230,255). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 35 · Knochen-Räucherei · `stove_bone_smoker`
_Aus Knochen gebaut. Sehr stabil._

```
A single tall wooden smokehouse cabinet with a small chimney puffing smoke and a door on the front, about head height, 1:1 square footprint. Theme: "Knochen-Räucherei" – Aus Knochen gebaut. Sehr stabil. Main color RGB(230,220,200), glowing accents in RGB(255,180,90). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 36 · Mad-Science-Labor · `stove_lab`
_Reagenzgläser, Blitze, Formeln: Hier entstehen verrückte Gerichte._

```
A single mad science lab table with glowing test tubes, a bubbling flask and a small tesla orb, about waist height, about twice as wide as deep (2:1 footprint). Theme: "Mad-Science-Labor" – Reagenzgläser, Blitze, Formeln: Hier entstehen verrückte Gerichte. Main color RGB(180,190,200), glowing accents in RGB(80,255,120). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 37 · Meteor-Grill · `stove_meteor_grill`
_Aus einem echten Meteoriten._

```
A single standing barbecue grill on four tall legs, cooking grate at waist height over glowing coals, about twice as wide as deep (2:1 footprint). Theme: "Meteor-Grill" – Aus einem echten Meteoriten. Main color RGB(80,60,70), glowing accents in RGB(255,150,60). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 38 · Schatten-Fritteuse · `stove_shadow_fryer`
_Man sieht das Fett nicht. Man hört es nur._

```
A single deep fryer cabinet with a basin of bubbling golden oil and a frying basket on top, about waist height, 1:1 square footprint. Theme: "Schatten-Fritteuse" – Man sieht das Fett nicht. Man hört es nur. Main color RGB(20,20,26), glowing accents in RGB(120,120,255). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 39 · Gletscher-Sarg · `stove_glacier_coffin`
_Ewiges Eis für ewige Desserts._

```
A single lying coffin-shaped ice cream freezer with a glass lid and frosty ice cubes inside, about waist height, about twice as wide as deep (2:1 footprint). Theme: "Gletscher-Sarg" – Ewiges Eis für ewige Desserts. Main color RGB(120,180,230), glowing accents in RGB(255,255,255). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 40 · Quanten-Herd · `stove_quantum`
_Kocht gleichzeitig hier und woanders._

```
A single kitchen stove with two round burners on top and an oven door with a glowing window on the front, about waist height, 1:1 square footprint. Theme: "Quanten-Herd" – Kocht gleichzeitig hier und woanders. Main color RGB(30,60,90), glowing accents in RGB(0,255,255). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 41 · Mondofen · `stove_moon_oven`
_Backt nur bei Vollmond. Also immer._

```
A single tall baking oven with a chimney and a large glowing oven window, about chest height, 1:1 square footprint. Theme: "Mondofen" – Backt nur bei Vollmond. Also immer. Main color RGB(200,200,220), glowing accents in RGB(255,255,200). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 42 · Gen-Labor · `stove_gene_lab`
_Experimentiert mit neuen Geschmäckern._

```
A single mad science lab table with glowing test tubes, a bubbling flask and a small tesla orb, about waist height, about twice as wide as deep (2:1 footprint). Theme: "Gen-Labor" – Experimentiert mit neuen Geschmäckern. Main color RGB(120,200,160), glowing accents in RGB(255,80,200). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 43 · Seelenkessel · `stove_soul_cauldron`
_Kocht mit Seele. Wortwörtlich._

```
A single big round witch cauldron on three short legs over a small fire, bubbling glowing soup, about waist height, 1:1 square footprint. Theme: "Seelenkessel" – Kocht mit Seele. Wortwörtlich. Main color RGB(60,40,80), glowing accents in RGB(140,255,255). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 44 · Phantom-Wok · `stove_phantom_wok`
_Taucht manchmal kurz unter._

```
A single wok cooking station: a cabinet with a ring of tall flames on top and a big wok pan full of noodles, about waist height, 1:1 square footprint. Theme: "Phantom-Wok" – Taucht manchmal kurz unter. Main color RGB(230,230,240), glowing accents in RGB(150,255,230). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 45 · Gewitter-Räucherei · `stove_thunder_smoker`
_Blitze räuchern schneller._

```
A single tall wooden smokehouse cabinet with a small chimney puffing smoke and a door on the front, about head height, 1:1 square footprint. Theme: "Gewitter-Räucherei" – Blitze räuchern schneller. Main color RGB(60,60,80), glowing accents in RGB(255,255,120). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 46 · Polarnacht-Sarg · `stove_polar_coffin`
_Kalt wie eine Polarnacht._

```
A single lying coffin-shaped ice cream freezer with a glass lid and frosty ice cubes inside, about waist height, about twice as wide as deep (2:1 footprint). Theme: "Polarnacht-Sarg" – Kalt wie eine Polarnacht. Main color RGB(30,40,80), glowing accents in RGB(120,200,255). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 47 · Zeitmaschinen-Labor · `stove_time_lab`
_Kocht gestern schon, was du morgen bestellst._

```
A single mad science lab table with glowing test tubes, a bubbling flask and a small tesla orb, about waist height, about twice as wide as deep (2:1 footprint). Theme: "Zeitmaschinen-Labor" – Kocht gestern schon, was du morgen bestellst. Main color RGB(160,120,60), glowing accents in RGB(255,200,60). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 48 · Sternen-Grill · `stove_star_grill`
_Glüht wie ein kleiner Stern._

```
A single standing barbecue grill on four tall legs, cooking grate at waist height over glowing coals, about twice as wide as deep (2:1 footprint). Theme: "Sternen-Grill" – Glüht wie ein kleiner Stern. Main color RGB(30,30,60), glowing accents in RGB(255,230,120). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 49 · Ewiger Ofen · `stove_eternal_oven`
_Hört nie auf zu backen._

```
A single tall baking oven with a chimney and a large glowing oven window, about chest height, 1:1 square footprint. Theme: "Ewiger Ofen" – Hört nie auf zu backen. Main color RGB(120,20,60), glowing accents in RGB(255,120,200). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

## Level 50 · Königsküche · `stove_royal`
_Die Küche des Zombie-Königs. Kocht jedes Rezept._

```
A single royal golden kitchen stove fit for a zombie king, crown ornament on top, two burners and an oven door with glowing window, about waist height, 1:1 square footprint. Theme: "Königsküche" – Die Küche des Zombie-Königs. Kocht jedes Rezept. Main color RGB(250,200,60), glowing accents in RGB(255,255,200). Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, copper rivets, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

---

## 👑 VIP · VIP-Goldgrill · `stove_vip`
_Nur mit dem VIP-Gamepass. Ab Level 1 kaufbar (max. 2), kocht die Grund-Rezepte so gut wie ein Herd von Level 11._

```
A single luxurious VIP kitchen stove-grill combo, 1:1 square footprint, standing directly on the floor on a solid box-shaped cabinet base, cooking surface at waist height, about as tall as it is deep. On top: a shiny golden grill grate over softly glowing coals and two small round burners. Front: an oven door with a round glowing window and a golden handle, a row of four golden control knobs above the door, a small golden crown emblem on the front. Main colors: polished gold and deep royal purple with dark purple velvet panels, small purple gem studs at the corners. Stylized cartoon game asset for a cute-spooky zombie café game, chunky slightly rounded shapes, hand-painted look, a tiny green slime drip somewhere, cute and spooky, not scary, no blood, no text. The appliance is complete from the floor to the top, no thin legs, no empty space underneath. Isometric 3/4 front view, the front side faces the viewer, single object, centered, plain dark background, soft lighting.
```

**Teile in Blender:** `Door` (Klappe) bzw. `Door_Links`, `Door_Window` (rundes Fenster, gleiche Seite wie die Tür), `Glut` (Kohlen unter dem Rost), `Platte_1`, `Platte_2`, `Knopf_1` … `Knopf_4`, Rest `Body`. Modell **`stove_vip`** nennen → `Assets/Furniture`.

### Shop-Bild · `store_vip`
```
A shiny golden royal crown with purple velvet and small purple gems, a tiny cute green slime drip on one point of the crown. Game shop icon for a cute-spooky Roblox zombie café game. Bold chunky cartoon shapes, thick dark outline, soft simple shading, bright saturated colors, single object centered, fills most of the image, readable even when very small, no text, no letters, no numbers, no skulls, no blood, no border, no frame, no drop shadow. Square 1:1 image on a plain pure white background.
```
