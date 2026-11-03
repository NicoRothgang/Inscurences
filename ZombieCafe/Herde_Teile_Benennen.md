# Herd-Teile benennen (Blender → Studio)

Das Spiel erkennt Teile **am Namen** und animiert sie beim Kochen. Es reicht, wenn das Stichwort **irgendwo im Namen** steht. Groß- und Kleinschreibung ist egal. `Knopf_3` und `Grill_Knopf` funktionieren also beide.

**Grundregel:** Jedes bewegliche Teil muss in Blender ein **eigenes Objekt** sein. Teil auswählen (Maus drüber, **L**), dann **P → Auswahl**. Alles, was sich nicht bewegen soll, darf zusammen bleiben (z. B. `Body`).

**Automatisch bei jedem Herd**, ohne besondere Namen:
- Der Herd wackelt beim Kochen und hüpft, wenn das Essen fertig ist.
- Innen geht ein flackerndes Licht an.
- Es steigt Dampf auf.
- Alle Herde stehen exakt gleich hoch (4,2 Studs).
- Zu flache Herde bekommen automatisch einen Unterschrank.

---

## Alle Stichwörter

| Stichwort im Namen | Was passiert beim Kochen | Beispiel-Name |
|---|---|---|
| `Door` (oder `Klappe`, `Tür`) | Klappe mit Scharnier **unten**, kippt nach vorne auf, Feuerstoß | `Door` |
| `Door` + `Links` | Tür mit Scharnier **links** (von vorne gesehen), schwingt auf, Feuerstoß | `Door_Links` |
| `Door` + `Rechts` | Tür mit Scharnier **rechts** | `Door_Rechts` |
| `Window` (oder `Fenster`) | glüht orange flackernd | `Window` |
| `Door` + `Window` + Seite | schwingt mit der Tür **und** glüht (Ofenfenster) | `Door_Window_Links` |
| `Glut` (oder `Kohle`) | glüht orange flackernd, bleibt fest (unter Grillrost) | `Glut` |
| `Platte` (oder `Burner`, `Flamme`, `Kochfeld`) | glüht rot-orange + **kleine Flamme** obendrauf | `Platte_1` |
| `Knopf` (oder `Knob`, `Regler`) | **dreht wild** beim Kochen, danach zurück auf „aus“ | `Knopf_1` |
| `Knopf` + `Vorne` / `Oben` | wie oben, Drehrichtung erzwungen | `Knopf_Vorne_1` |
| `Korb` (oder `Basket`) | taucht ein, wird hochgezogen, spritzt, tropft ab | `Korb` |
| `Korb` + Essen | Essen geht mit dem Korb mit | `Korb_Essen` |
| `Oel` (oder `Öl`, `Oil`, `Fett`) | blubbert golden, Spritzer, wackelt | `Oel` |
| `Suppe` (oder `Trank`, `Schleim`, `Sauce`) | blubbert **in seiner eigenen Farbe**, wackelt | `Suppe` |
| `Pfanne` (oder `Wok`) | wird hochgeworfen und gekippt | `Pfanne` |
| `Pfanne` + `Essen` | fliegt beim Werfen höher als die Pfanne | `Pfanne_Essen` |
| `Schornstein` (oder `Kamin`, `Rohr`) | qualmt oben dicken Rauch | `Schornstein` |
| Material **Neon** (in Studio) | flackert leicht | – |

**Wichtig:**
- **„Door“** im Namen heißt immer: Das Teil **bewegt sich mit der Tür**. Was fest bleiben soll (z. B. Glut unter dem Rost), darf kein „Door“ im Namen haben.
- Bei einer Tür müssen **alle** Tür-Teile **dieselbe Seite** im Namen haben (`…_Links`), sonst drehen sie um verschiedene Punkte.
- **Knöpfe und Platten jeweils einzeln** abtrennen. Mehrere Knöpfe in einem Teil drehen sich wie ein Rad.
- **Scharniere** gehören zum Körper, nicht zur Tür.

---

## Nach Herd-Art

### 🔥 Herd / Ofen (`Stove_Basic`, `Stove_Oven`)
| Teil | Name |
|---|---|
| Ofentür + Griff | `Door_Links` / `Door_Rechts` / `Door` (Klappe) |
| Ofenfenster | `Door_Window_Links` (gleiche Seite wie die Tür) |
| Herdplatten | `Platte_1`, `Platte_2`, … |
| Drehknöpfe | `Knopf_1`, `Knopf_2`, … |
| Rest | `Body` |

### 🍖 Grill (`Stove_Grill`)
| Teil | Name |
|---|---|
| Glut unter dem Rost | `Glut` |
| Schranktüren unten | `Door_Links`, `Door_Rechts` |
| Knöpfe | `Knopf_1`, … |
| Rost + Rest | `Body` |

### 🍟 Fritteuse (`Stove_Fryer`)
| Teil | Name |
|---|---|
| Öl-Oberfläche im Becken | `Oel` |
| Frittierkorb | `Korb` (bei zwei Körben `Korb_1`, `Korb_2`) |
| Pommes im Korb | `Korb_Essen` |
| Knöpfe | `Knopf_1`, … |
| Rest | `Body` |

### 🧪 Kessel (`Stove_Cauldron`)
| Teil | Name |
|---|---|
| Suppe / Trank im Kessel | `Suppe` (blubbert in der Farbe, die du in Studio einstellst) |
| Feuer unter dem Kessel | `Glut` (oder `Flamme`, dann mit kleinen Flammen) |
| Rest | `Body` |

### 🥢 Wok (`Stove_Wok`)
| Teil | Name |
|---|---|
| Wok-Pfanne | `Pfanne` |
| Essen in der Pfanne | `Pfanne_Essen` |
| Flamme / Brenner darunter | `Platte` oder `Flamme` |
| Knöpfe | `Knopf_1`, … |
| Rest | `Body` |

### 💨 Räucherkammer (`Stove_Smoker`)
| Teil | Name |
|---|---|
| Schornstein / Rohr | `Schornstein` |
| Tür | `Door_Links` / `Door_Rechts` |
| Sichtfenster | `Door_Window_Links` |
| Glut innen | `Glut` |
| Rest | `Body` |

### 🍦 Eis-Sarg (`Stove_Ice`)
Licht und Glühen sind hier automatisch **eisblau** statt orange.
| Teil | Name |
|---|---|
| Deckel / Tür | `Door` (Klappe) oder `Door_Links` |
| leuchtende Eis-Fläche / Fenster | `Window` |
| Knöpfe | `Knopf_1`, … |
| Rest | `Body` |

### ⚗️ Labor (`Stove_Lab`)
Licht und Glühen sind hier automatisch **giftgrün**.
| Teil | Name |
|---|---|
| Flüssigkeit in Kolben/Becken | `Trank` (blubbert in der eigenen Farbe) |
| Rohr mit Dampf | `Rohr` |
| leuchtende Anzeigen | `Window` |
| Regler | `Knopf_1`, … |
| Rest | `Body` |

---

## Farben in Studio (Hexcodes)

| Teil | Farbe | Material |
|---|---|---|
| Ofenfenster | `#282430` (oder `#2D201C` bei hellen Herden) | Glass, Reflectance 0.15 |
| Öl | `#E8A63A` | SmoothPlastic |
| Grüne Suppe/Trank | `#7CE04A` | SmoothPlastic |
| Glut | egal, wird beim Kochen orange | – |

## Stream-Deck-Tasten
Hotkey `F2` → Text `Name` mit **Enter**. Für jeden Namen oben eine Taste, z. B. `Door_Links`, `Door_Window_Links`, `Platte_1`, `Knopf_1`, `Glut`, `Oel`, `Korb`, `Korb_Essen`, `Suppe`, `Pfanne`, `Pfanne_Essen`, `Schornstein`, `Body`.
