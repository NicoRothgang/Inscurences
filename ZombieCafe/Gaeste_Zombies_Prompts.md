# 20 Gäste und ihre Zombie-Version (Gemini → Meshy)

Jeder Gast hat einen **Beruf** (so heißt er auch im Spiel: „Ex-Postbote“ usw.). Alle 20 sind schon im Spiel. Die Nummerierung unten ist die der Prompts, die Tabelle zeigt die Reihenfolge im Spiel.

## Die 20 Berufe und ihre Zombie-Fähigkeiten (schon im Spiel eingebaut)

| # | Beruf | `id` | ab Level | Fähigkeit als Zombie |
|---|---|---|---|---|
| 1 | Student | `student` | 1 | 📚 +50 % Zombie-Erfahrung (levelt schneller) |
| 2 | Postbote | `postman` | 1 | 📮 läuft 20 % schneller |
| 3 | Opa | `grandpa` | 1 | 👴 +25 % Trinkgeld beim Servieren |
| 4 | Touristin | `tourist` | 1 | 📷 Gäste zahlen 10 % mehr |
| 5 | Köchin | `chef` | 2 | 🧑‍🍳 kocht 15 % schneller |
| 6 | Bauarbeiter | `builder` | 3 | 👷 braucht 30 % weniger Energie |
| 7 | Polizist | `police` | 4 | 👮 +30 % Stärke bei Überfällen |
| 8 | Ärztin | `doctor` | 5 | 🩺 erholt sich 50 % schneller |
| 9 | Sportlerin | `athlete` | 6 | 🏃 läuft 35 % schneller |
| 10 | Rockstar | `rockstar` | 7 | 🎸 +50 % Trinkgeld beim Servieren |
| 11 | Ninja | `ninja` | 10 | 🥷 +50 % Stärke bei Überfällen |
| 12 | Skaterin | `skater` | 12 | 🛹 läuft 50 % schneller |
| 13 | Astronautin | `astronaut` | 14 | 🚀 braucht 50 % weniger Energie |
| 14 | Feuerwehrmann | `firefighter` | 16 | 🧑‍🚒 Gerichte bleiben 50 % länger frisch |
| 15 | Gärtnerin | `gardener` | 18 | 🌻 25 % Chance, keine Zutaten zu verbrauchen |
| 16 | Clown | `clown` | 20 | 🤡 bediente Gäste heben die Sterne 3× so stark |
| 17 | Detektiv | `detective` | 23 | 🕵️ 8 % Chance auf +1 🧪 pro Gast |
| 18 | Pirat | `pirate` | 26 | 🏴‍☠️ Gäste zahlen 20 % mehr |
| 19 | Wissenschaftlerin | `scientist` | 30 | 🔬 +20 % Portionen beim Kochen |
| 20 | Zauberer | `wizard` | 35 | 🧙 kocht 30 % schneller |

Koch-Fähigkeiten wirken, wenn der Zombie **Koch** ist, Servier-Fähigkeiten, wenn er **Kellner** ist. Laufen, Energie, Erholung, Erfahrung und Überfälle wirken immer.

## So geht's
1. **Erst den Gast** mit Gemini erstellen.
2. **Dann die Zombie-Version:** Das Gast-Bild **anhängen** und den Zombie-Prompt nehmen. Er beginnt mit „Turn the attached character into…“. So bleiben Kleidung und Gesicht gleich, nur die Haut wird zombiegrün.
3. Beide Bilder in Meshy und in Blender in die 6 Teile trennen, **wie bei deinem ZombieBody**: `Head`, `Torso`, `Left Arm`, `Right Arm`, `Left Leg`, `Right Leg`. Kleinteile wie Hut, Tasche oder Werkzeug als `Head_Hut`, `Torso_Tasche`, `Right Arm_Werkzeug` usw.
4. **Namen in Studio** (das Spiel nimmt sie automatisch, sonst bleibt die normale Figur) (`ReplicatedStorage → Assets → Characters`):
   - Gast: **`Guest_<id>`**, z. B. `Guest_postman`
   - Zombie: **`Zombie_<id>`**, z. B. `Zombie_postman`

**Tipp:** Fang mit 2–3 Berufen an und schick mir einen Screenshot im Spiel, bevor du alle 40 machst.

**Wegen deiner Sperre:** Die Zombies sind niedlich-gruselig, **ohne Wunden, ohne Blut, ohne Knochen, ohne Gehirne**. Lade sie einzeln hoch und schau sie dir vorher an.

---

## Gemeinsamer Stil (steckt in jedem Prompt schon drin)

**Gast:** freundliche Chibi-Figur, großer runder Kopf, kurzer Körper, A-Pose, Arme und Beine klar getrennt.

**Zombie:** dieselbe Figur, aber grünliche Haut, müde Augen mit Augenringen, schiefes Lächeln, zerzauste Haare, Kleidung leicht zerknittert mit ein paar Flicken. **Keine** Wunden, kein Blut.

---

## 1 · Student · `student`
**Gast:**
```
A cheerful cartoon student character: messy brown hair, round glasses, blue hoodie, dark blue jeans, white sneakers, a small backpack, a baseball cap. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, full body, facing the viewer, plain light grey background, soft lighting, no text.
```
**Zombie:**
```
Turn the attached character into a cute cartoon zombie version of the same character: same outfit, pose and proportions, but pale mint-green skin, sleepy half-closed eyes with dark circles, a crooked goofy smile, messy hair, slightly wrinkled clothes with a couple of cute fabric patches and a loose thread. Cute and funny, not scary, no wounds, no blood, no bones, no gore. Stylized low-poly chibi, A-pose, arms and legs clearly separated from the torso, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

## 2 · Postbote · `postman`
**Gast:**
```
A friendly cartoon mail carrier: yellow uniform shirt, dark blue trousers, a blue cap with a tiny envelope badge, a brown leather mail bag across the chest, holding a letter. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, full body, facing the viewer, plain light grey background, soft lighting, no text.
```
**Zombie:** Zombie-Prompt von oben (Nr. 1) nehmen und das Gast-Bild vom Postboten anhängen.

## 3 · Opa · `grandpa`
**Gast:**
```
A sweet cartoon grandpa: white bushy eyebrows and mustache, a brown knitted cardigan, beige trousers, slippers, a grey beanie, holding a wooden walking cane. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

## 4 · Touristin · `tourist`
**Gast:**
```
A happy cartoon tourist woman: pink Hawaiian shirt with flowers, cream shorts, sandals, a wide straw sun hat, sunglasses pushed up on the hat, a camera hanging around the neck. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

## 5 · Köchin · `chef`
**Gast:**
```
A proud cartoon chef woman: white double-breasted chef jacket, black trousers, a red neckerchief, a tall white chef hat, holding a wooden spoon. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

## 6 · Bauarbeiter · `builder`
**Gast:**
```
A strong friendly cartoon construction worker: orange high-visibility vest over a white t-shirt, blue work jeans, brown work boots, a yellow hard hat, holding a small hammer, a tool belt. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

## 7 · Polizist · `police`
**Gast:**
```
A kind cartoon police officer: blue uniform shirt with a golden star badge, dark blue trousers, black shoes, a blue police cap, a whistle on a cord. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

## 8 · Ärztin · `doctor`
**Gast:**
```
A friendly cartoon doctor woman: white lab coat over mint-green scrubs, a stethoscope around the neck, a ponytail, comfortable white shoes, holding a clipboard. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

## 9 · Sportlerin · `athlete`
**Gast:**
```
An energetic cartoon athlete woman: red sports top with a white stripe, black running shorts, colorful running shoes, a sweatband on the head, a water bottle in one hand. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

## 10 · Rockstar · `rockstar`
**Gast:**
```
A cool cartoon rock musician: black leather jacket over a purple band t-shirt with a lightning symbol, ripped dark purple jeans, black boots, a big spiky purple mohawk, an electric guitar on the back. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

## 11 · Ninja · `ninja`
**Gast:**
```
A cute cartoon ninja: dark grey ninja outfit with a dark blue belt, a face mask that leaves only the eyes visible, a red headband with flowing ends, soft ninja shoes, a wooden practice sword on the back. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

## 12 · Astronautin · `astronaut`
**Gast:**
```
A brave cartoon astronaut woman: white space suit with orange and blue patches, a round glass helmet with the visor up so the friendly face is visible, white boots, a small backpack with a little antenna. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

---

## Neue Berufe

## 13 · Feuerwehrmann · `firefighter`
**Gast:**
```
A heroic cartoon firefighter: red fireproof jacket with yellow reflective stripes, red trousers, black boots, a red firefighter helmet, holding a small fire extinguisher. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

## 14 · Gärtnerin · `gardener`
**Gast:**
```
A cheerful cartoon gardener woman: green overalls over a yellow shirt, rubber boots, gardening gloves, a straw hat with a flower, holding a small watering can, a few leaves in the overall pocket. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

## 15 · Clown · `clown`
**Gast:**
```
A funny friendly cartoon clown: colorful polka-dot jumpsuit, big ruffled collar, huge red shoes, a red round nose, curly rainbow hair, a tiny party hat, holding a balloon. Friendly and cute, not creepy. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

## 16 · Detektiv · `detective`
**Gast:**
```
A clever cartoon detective: long beige trench coat, brown checkered trousers, brown shoes, a brown deerstalker hat, holding a big magnifying glass, a small notebook in the coat pocket. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

## 17 · Pirat · `pirate`
**Gast:**
```
A jolly cartoon pirate: white puffy shirt, red sash, striped black and white trousers, black boots, a black tricorn hat with a golden trim, a cute eye patch, a tiny toy parrot on the shoulder. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

## 18 · Wissenschaftlerin · `scientist`
**Gast:**
```
A curious cartoon scientist woman: white lab coat over a purple sweater, dark trousers, safety goggles on the forehead, wild curly hair, holding a bubbling glass flask with green liquid. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

## 19 · Zauberer · `wizard`
**Gast:**
```
A friendly cartoon stage magician: dark blue robe with little golden stars, a tall pointy wizard hat, a long white beard, curled shoes, holding a short magic wand with a sparkle on top. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

## 20 · Skaterin · `skater`
**Gast:**
```
A cool cartoon skater girl: oversized orange t-shirt with a smiley print, baggy green cargo pants, chunky skate shoes, a backwards cap, knee pads, holding a skateboard under one arm. Stylized low-poly chibi character for a cute-spooky Roblox café game: big round head, small body, short arms and legs, A-pose with arms slightly away from the body, arms and legs clearly separated from the torso, simple chunky shapes, flat colors, big friendly eyes, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

---

## Zombie-Prompt für alle 20 (Gast-Bild anhängen!)

Bei **jedem** Beruf denselben Zombie-Prompt nehmen und das passende Gast-Bild anhängen:
```
Turn the attached character into a cute cartoon zombie version of the same character: same outfit, accessories, pose and proportions, but pale mint-green skin, sleepy half-closed eyes with dark circles, a crooked goofy smile, messy hair, slightly wrinkled clothes with a couple of cute fabric patches and a loose thread. Cute and funny, not scary, no wounds, no blood, no bones, no gore. Stylized low-poly chibi, A-pose, arms and legs clearly separated from the torso, full body, facing the viewer, plain light grey background, soft lighting, no text.
```

**Kleine Extras pro Beruf** (optional hinten an den Zombie-Prompt hängen, macht sie lustiger):

| Beruf | Extra |
|---|---|
| Student | `The backpack is overflowing with crumpled homework.` |
| Postbote | `A few letters are sticking out of the mail bag, one envelope stuck on the cap.` |
| Opa | `The cane is a little bent, the beanie has a small hole.` |
| Touristin | `The camera lens is cracked in a funny way, the sun hat is crooked.` |
| Köchin | `The chef hat is tilted and has a small green slime drip.` |
| Bauarbeiter | `The hard hat has a funny dent, a sticker on it.` |
| Polizist | `The badge is upside down, the cap is crooked.` |
| Ärztin | `The stethoscope is tangled, a bandage plaster on the cheek.` |
| Sportlerin | `One shoelace is untied, the headband slipped over one eye.` |
| Rockstar | `One guitar string is broken and curled, the mohawk is droopy.` |
| Ninja | `The headband ends are frayed, the mask has a patch.` |
| Astronautin | `The helmet glass has a crack sticker, the antenna is bent.` |
| Feuerwehrmann | `The helmet is covered in cartoon soot smudges.` |
| Gärtnerin | `A tiny mushroom and some moss grow on the straw hat.` |
| Clown | `The balloon is half deflated, the rainbow hair is droopy.` |
| Detektiv | `The magnifying glass has a crack, the coat is extra wrinkled.` |
| Pirat | `The toy parrot is also a cute zombie, the hat is torn at the edge.` |
| Wissenschaftlerin | `The goggles are foggy, the flask glows bright green.` |
| Zauberer | `The wand sparkle is green, the beard is messy.` |
| Skaterin | `The skateboard has a missing wheel, cap sideways.` |
