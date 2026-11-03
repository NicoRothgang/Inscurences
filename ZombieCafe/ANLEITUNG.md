# Zombie-Café – Installation & Test (Phasen 1–8)

## Installation
1. Roblox Studio öffnen (leerer Place, am besten "Baseplate" → Baseplate-Part löschen).
2. **Ansicht → Befehlsleiste** einblenden.
3. Nacheinander `installer/Installer_Teil_1.lua` bis `Installer_Teil_10.lua` komplett einfügen + Enter.
   Im Output muss jeweils `[Installer] Teil X/10 fertig: … 0 Fehler` stehen.
4. Lighting prüfen: **LightingStyle = Soft** und **PrioritizeLightingQuality = an** (neues Studio). In älteren Studio-Versionen stattdessen **Technology = Future**.
5. Prüfen: **Workspace → StreamingEnabled = aus** (der Installer versucht das automatisch).
6. Zum Speichern-Testen: Spiel veröffentlichen und unter Game Settings → Security
   **Enable Studio Access to API Services** einschalten.
7. **Play**.

Bei einem Update immer alle Teile erneut ausführen (Skripte werden überschrieben).

## Test-Befehle (nur in Studio, in den Chat tippen)
| Befehl | Wirkung |
|---|---|
| `/cash 100000` | Cash |
| `/toxin 100` | Toxin |
| `/xp 500` | XP |
| `/level 15` | Level direkt setzen (Freischaltungen testen) |
| `/rating 5` | Café-Rating |
| `/energy` | Alle Zombies voll |
| `/finishcooking` | Alle laufenden Gerichte sofort fertig |
| `/questdone` | Alle Aufträge sofort erfüllt (zum Einsammeln testen) |
| `/zutaten 500` | Von jeder Zutat 500 Stück |
| `/areas` | Alle Gebiete der Zutaten-Welt freischalten |
| `/resetdata` | Spielstand zurücksetzen (kickt dich) |

## Robux-Angebote einrichten (optional)
1. Spiel veröffentlichen, dann im **Creator Dashboard → dein Spiel → Monetarisierung**
   Gamepässe und Entwicklerprodukte anlegen.
2. Die IDs in `ReplicatedStorage → Shared → Configs → Monetization` bei `id = 0` eintragen.
3. Solange `id = 0` ist, zeigt der 💎-Shop „Bald verfügbar“. In Studio sind Testkäufe kostenlos.

## Hintergrundmusik (optional)
In `ReplicatedStorage → Shared → Configs → Music` bei `Music.Tracks` Einträge wie
`"rbxassetid://1234567890"` hinzufügen (z. B. lizenzfreie Musik aus dem Creator Store).

## Checkliste
**Phase 3 – Kochen**
- [ ] Herd antippen → Kochbuch öffnet sich, passender Reiter vorgewählt
- [ ] Matschbrötchen kochen → Cash weg, Koch-Zombie läuft zum Herd, Dampf + Timer über dem Herd
- [ ] Herd antippen während des Kochens → Menü: Pause / Abbrechen; Pause hält den Timer an
- [ ] Fertig → Glitzern + "✔ Fertig!", Frische-Balken läuft ab → antippen → Gericht auf der Theke (×Portionen)
- [ ] Liegen lassen bis verbrannt (Basis-Herd: 2 Min.) → Rauch, antippen entsorgt
- [ ] Herd-Upgrade mit Toxin (nur leerer Herd)
- [ ] Spiel stoppen, später neu starten → Timer lief offline weiter

**Phase 4 – Gäste**
- [ ] Gäste kommen von der Straße, gehen durch die Tür links, setzen sich an Stühle neben Tischen
- [ ] Geduldsbalken über dem Kopf; Kellner-Zombie holt Portion (🍽️ über dem Kopf) und bringt sie
- [ ] Gast isst (😋), "+💰"-Popup mit Trinkgeld, XP, geht
- [ ] Ohne Essen → 💢, Rating sinkt; mit Essen und Deko steigt es

**Phase 5 – Zombies**
- [ ] Gast antippen → Werte + "🧪 Infizieren" → grüne Wolke, Gast wird Zombie
- [ ] Zombie-Menü: Rolle Koch/Kellner/Ruhe, Auffüllen, Umbenennen, Hut, Entlassen
- [ ] Ruhe + Sargbett (Shop → Zombies) → Zombie legt sich hin, Energy steigt
- [ ] Energy 0 und weiterarbeiten → 😵, Zombie greift manchmal Gäste an
- [ ] Grabsteine: Ruhestein, Kraftgrab (Zombie wählen), Frostgrab (Schnee-Zombie)

**Phase 6 – Fortschritt**
- [ ] Tutorial-Leiste links führt durch die ersten Schritte
- [ ] Stammgast-Bonus beim Einloggen
- [ ] Level-Up-Fenster listet Freischaltungen
- [ ] Toxin-Destille (Shop → Technik, ab Level 6) sammelt Toxin, antippen zum Einsammeln

**Phase 7 – Raids**
- [ ] Raids-Button → Weltkarte → Café wählen (ab Level 2) → Team → Angreifen
- [ ] Kampfszene mit Schadenszahlen, Überspringen-Button, Ergebnis mit Beute
- [ ] Beute im Kühlschrank: "Auf Theke" oder "Lernen"

**Phase 8 – Polish**
- [ ] Kamera mit Q/E drehen → Wände zwischen Kamera und Café werden durchsichtig
- [ ] Haustiere (Shop → Tiere) hüpfen
- [ ] Sounds bei Cash, Abholen, Infizieren, Level-Up

**Langzeit-Motivation**
- [ ] Oben links: 📜 Aufträge (3 Tages- + 3 Wochenaufträge, Erfolge, Sammelbuch), roter Zähler bei Belohnungen
- [ ] Gäste mit Sprechblase (Wunschgericht) → bedient mit Wunsch: „💭 Wunsch erfüllt!“ und mehr Geld
- [ ] VIP ⭐ (ab Lv 3), Kritiker 📝 (ab Lv 5, schnell bedienen!), Promi 🌟 (ab Lv 8, infizieren → Star-Zombie)
- [ ] Zombies steigen auf (Lv im Namen), ab Lv 5 „Profi“, ab Lv 10 „Legende“
- [ ] 🏆 Rangliste: Server-Liste mit „Besuchen“ (nur mit 2+ Spielern), ❤️ Like im fremden Café
- [ ] Spielerliste (Tab-Taste): Level, Sterne, Likes
- [ ] Event-Banner (z. B. Halloween 15.10.–5.11.), Event-Rezepte im Kochbuch unter 🎉 Event
- [ ] Shop → Verbessern → ♻️ Wiedergeburt (ab Level 50)
- [ ] 💎 Robux-Shop, 🔊 Musik an/aus, Tag-Nacht-Wechsel (alle 20 Minuten)

**Zutaten-Welt**
- [ ] 🌍 oben links → Avatar erscheint im Hub, Kamera folgt dem Avatar
- [ ] Im Friedhofsgarten bauen die Pets automatisch die nächste Quelle ab (Lebensbalken), +Zutaten-Popup
- [ ] Quelle antippen → Pets wechseln dorthin; Ei-Automat (E / antippen) → Schlüpf-Animation
- [ ] Tor zum Knochenacker: Freischalten (Lv 3, 2.500 Cash) → danach durchlaufbar
- [ ] 🐾 Pets: ausrüsten, „Beste ausrüsten“, freilassen · 🎒 Zutaten-Lager
- [ ] 🏠 Café / Portal → zurück, Kamera wieder von oben
- [ ] Kochbuch zeigt Zutaten (❗ = fehlt), Kochen verbraucht sie
- [ ] Jeder Gast bestellt ein Gericht (Sprechblase); der Kellner bringt nur genau das
