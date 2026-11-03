# Übergabe: Zombie-Café (Roblox) – Stand 2. November 2026

> **An den nächsten Claude:** Diese Datei fasst das ganze Projekt und die Zusammenarbeit zusammen.
> Lies sie komplett, entpacke dann `ZombieCafe_Projekt.zip` und arbeite direkt weiter.
> Der Nutzer heißt Nico (Test-Account in Roblox: **NicoNickTest**). **Antworte immer auf Deutsch.**

---

## 1. Was ist das Projekt?

Ein Roblox-Spiel im Stil des alten Spiels „Zombie Café“, aber mit **eigenen** Namen, Rezepten, Figuren und Grafiken.

**Spielablauf:**
- Man baut ein Café im iso-Blick (Grid, Bau-Modus) und kocht an Herden.
- Fertige Gerichte kommen auf Theken. Gäste setzen sich, bestellen und zahlen.
- Gäste kann man **infizieren**. Sie werden dann zu Zombie-Mitarbeitern: Koch oder Kellner, mit Energie, Berufen und Fähigkeiten.
- Dazu kommen ein Simulator-Teil (Zutaten-Welt mit Pets, Eiern und Boss), Überfälle (Raids), Aufträge, Erfolge, Crews, Handel, Freunde besuchen und ein Robux-Shop.
- **Neu:** Event-System mit eigenem Event-Raum und Battle Pass (🎃 Kürbis-Fest).

### Harte Regeln des Nutzers
1. **Keine Original-Assets und -Namen** von Zombie Café. Alles sind eigene Kreationen im gleichen Stil.
2. **Keine Free Models aus der Toolbox mit Skripten** (Sicherheitsrisiko).
3. **Konto-Sicherheit bei Bildern:** Sein Hauptaccount wurde wegen gore-ähnlicher Gerichte-Bilder gesperrt.
   - In Bild-Prompts immer: *no blood, no wounds, no bones, no eyes in food, no gore, cute and spooky, not scary*.
   - Immer raten: Bilder vor dem Hochladen anschauen und in **kleinen Gruppen** hochladen.
4. Er mag **weiße, fette Schrift mit Kontur** auf Karten (`C.bold`) und eine **übersichtliche UI ohne Emoji-Wust**.
5. Viele Emojis zeigt Roblox nicht an (z. B. 🪙 bleibt leer). Lieber Wörter benutzen oder Emojis, die sicher funktionieren.

---

## 2. Arbeitsweise (sehr wichtig)

Der Nutzer hat **kein Rojo**. Code kommt über **Installer-Skripte** ins Spiel, die er in die **Studio-Befehlsleiste (Command Bar)** kopiert.

- Quellcode: `src/` (Rojo-Struktur: `ReplicatedStorage/Shared/...`, `ServerScriptService/...`, `StarterPlayer/StarterPlayerScripts/...`)
  - `Name.luau` = ModuleScript, `Name.server.luau` = Script, `Name.client.luau` = LocalScript
- **Installer bauen:** `python3 tools/build_installer.py` erzeugt `installer/Installer_Teil_1.lua … Teil_17.lua`.
  - Je ca. 90 KB pro Teil. Die Zuordnung der Skripte zu den Teilen verschiebt sich bei jedem Build.
  - Herausfinden, welcher Teil eine Änderung enthält: `grep -l "<eindeutiger Text>" installer/Installer_Teil_*.lua`
- **Syntax-Check** (eigener kleiner Checker, kein echtes Luau): `python3 tools/luacheck.py $(find src -name "*.luau")`, Ziel: `files with problems: 0`.
- **Dem Nutzer schicken:**
  - Nur die geänderten Teile, mit dem Hinweis „nur Teil X und Y ausführen“.
  - Wenn viele Teile betroffen sind: `installer/Alle_Installer.zip` mit allen Teilen, gebaut mit Pythons `zipfile`.
- Er testet in Studio und im privat veröffentlichten Spiel. Danach schickt er Screenshots, auch mit Output-Fehlern.
- **Ehrlich sein:** Immer dazusagen, dass nur der Checker lief und nicht im Spiel getestet wurde.
- Hilfs-Skripte für die Command Bar liegen ebenfalls in `installer/` (siehe Abschnitt 7).
- Assets legt der Nutzer selbst in `ReplicatedStorage/Assets/<Kategorie>/<Name>` an. Der Installer überschreibt `Assets` nie. Kategorien:
  - `Furniture` (Möbel)
  - `Characters` (`Guest_<beruf>` / `Zombie_<beruf>`)
  - `Dishes` (StringValue mit `rbxassetid://…`)
  - `Breakables` (Zutatenhaufen)
  - `Pets`, `Eggs`, `UIIcons`, `Plot`
- Seine Bild-Pipeline:
  1. Gemini erzeugt das Bild.
  2. Bei 2D-Bildern macht Claude den Hintergrund durchsichtig (Python, PIL). Ein Skript für weißen Hintergrund liegt in `tools/cutout_white.py`.
  3. Bei 3D: Meshy (Image→3D, Low Poly) → Blender (Teile trennen und benennen) → Studio.

### Test-Befehle (nur in Studio, im Chat)
| Befehle | Wirkung |
|---|---|
| `/cash n` `/toxin n` `/xp n` `/level n` `/rating n` | Werte setzen |
| `/energy` `/finishcooking` `/questdone` | Zombies voll, Kochen fertig, Aufträge erfüllt |
| `/zutaten n` `/areas` | Zutaten (auch Event-Zutaten) bzw. alle Gebiete |
| `/boss` `/pet <id> [gold]` `/daily [tag]` `/resetdata` | Boss, Pet, Stammgast-Bonus, Spielstand zurücksetzen |
| `/vip` `/eipass` | Gamepass-Attribute zum Testen |
| `/kerne n` | n Kerne + 10·n Taler |
| `/eventpremium` `/eventplus` `/eventfertig` | Pass-Reihen freischalten, Event-Herde sofort fertig |

---

## 3. Architektur (Kurzfassung)

**Server** (`ServerScriptService/Services/*.luau`):
- Services mit `Init()` und `Start()`. Die Reihenfolge steht in `Main.server.luau`, dort sind auch die Dev-Befehle.
- **DataService:**
  - Spielstand mit Session-Lock.
  - `DataService:GetData(player)`, `:Replicate(player, key)` (schickt `DataChanged` an den Client), `.Changed`, `:SaveNow`, `:OnBeforeSave`.
  - Neue Felder kommen in `Data/DataTemplate.luau`. `TableUtil.Reconcile` ergänzt alte Spielstände.
- **Remotes:** Namen in `ReplicatedStorage/Shared/Net.luau` → `Net.Definitions` eintragen.
  - Server: `Net.OnServerInvoke(name, fn, {rate, burst})`, Rückgabe `(ok, text)`.
  - `Net.Notify(player, text, kind)` zeigt einen Toast, `Net.Effect(player, kind, data)` löst Effekte aus.
- Wichtige Services:
  - `PlotService` (Grundstücke, Café-Modelle), `BuildService` und `ShopService` (Kaufen und Platzieren)
  - `CookingService` (Herde, Theken; der Koch trägt Essen zur Theke)
  - `CustomerService` (Gäste, Sterne-Rating, besondere Gäste)
  - `ZombieService` (Zombie-Gehirne, Friedhof, Perks)
  - `NPCService` (Figuren-Pool, Laufen, Posen)
  - `SimWorldService` (Zutaten-Welt, Pets, Eier, Boss, Kürbis-Hof)
  - `RaidService`, `QuestService`, `SocialService`, `MultiplayerService` (Boosts, Geschenke), `TradeService`, `CrewService`, `MonetizationService`
  - **`EventService`** (Event-Raum und Pass)

**Client** (`StarterPlayer/StarterPlayerScripts/Controllers/*.luau`):
- Werden von `ClientMain.client.luau` in fester Reihenfolge geladen. `Init`/`Start` laufen mit `pcall`, Fehler erscheinen als `[ClientMain] Fehler in X`.
- UI-Bausteine in `Controllers/UI/`:
  - `Components.luau`, kurz `C`: `C.panel`, `C.bold`, `C.label`, `C.button`, `C.card`, `C.dish`, `C.modelIcon`, `C.autoGrid`, `C.bar`
  - `Window.luau` (Popup-Fenster), `Theme.luau`, `Request.luau` (`Request.Toast(remote, ...)`)
- `CameraController` (iso-Kamera; `SetOverride(focus, halfSize, dist)` / `ClearOverride`)
- `SelectionController:RegisterTapHandler(fn, first)` für Taps auf Modelle mit Tag `Selectable`
- `UIController`: Leisten, Toasts, `Confirm`, `AddSideButton`, `SetCashOverride`
- **Configs** in `ReplicatedStorage/Shared/Configs/`: Recipes, Furniture, Ingredients (Gebiete und Zutaten), Pets, ZombieStats (20 Berufe mit Perks), Customers, Upgrades, Monetization, EventPass, …
- `Shared/Models/ModelFactory` baut Möbelmodelle: eigenes Modell aus `Assets/Furniture`, sonst Platzhalter. `RigBuilder` baut die Figuren.

---

## 4. Das Kürbis-Fest (zuletzt gebaut)

Config: `Configs/EventPass.luau`, Server: `EventService.luau`, Client: `EventController.luau`. Zeitraum 25.10.–6.12.2026, in Studio immer aktiv.

- **Zugang:**
  - Kürbis-Portal am eigenen Café, unten rechts beim Café-Schild auf einer extra Wiese. Antippen bringt einen hin.
  - 🎃-Seitenknopf öffnet den Pass.
  - Im Raum: unten die Leiste mit Stufe und 🌰 Kernen, rechts unten „📜 Pass“ und „🏠 Café“.
  - Oben zeigt das Cash-Feld im Raum die **Kürbistaler**.
- **Eigener Raum pro Spieler**, weit weg in der Welt:
  - Je 5 Herde, Theken und Tische mit 2 Stühlen.
  - Gesperrte Plätze sind halb durchsichtig. Freischalten mit **🎃 Kürbistalern**.
  - Herde lassen sich mit Talern auf Stufe 1–5 verbessern.
- **8 Event-Gerichte** (`ev_*` in Recipes):
  - Gericht 1 eines Herds kommt mit dem Herd, Gericht 2 wird mit Talern freigeschaltet. Grill und Eismaschine haben bisher nur 1 Gericht. Der Nutzer wurde gefragt, ob es je ein zweites geben soll (Burger, Milchshake), und hat noch nicht geantwortet.
  - Die Gerichte brauchen **Event-Zutaten** (Festkürbis, Herbstapfel, Ahornsirup). Die gibt es im **Kürbis-Hof**, einem Feld in der Zutaten-Welt mit Portal am Start-Platz.
  - Start-Paket beim ersten Mal. Nach dem Event werden Reste in Toxin getauscht.
- **Im Raum:**
  - Nur Kürbis-Gäste (10 Typen).
  - **3 eigene Zombies arbeiten mit:** 1 Koch steht am laufenden Herd, 2 Kellner bringen das Essen.
  - Gäste zahlen **keine Cash**, sondern **Taler + 🌰 Kerne**. Kerne sind nur der Pass-Fortschritt.
  - Nicht im Raum oder offline verkauft der Raum langsam die Theken leer.
- **Pass:** 30 Stufen × 3 Reihen (kostenlos, 👑 Premium für 199 R$, 💎 Premium+ für 449 R$; Premium+ enthält Premium).
  - **Cash gibt es nur im Pass:** `EventPass.CashReward(stunden, level)` entspricht etwa N Stunden Café-Einnahmen plus 25 %.
  - Jede Reihe hat einen dauerhaften **Café-Gast**: Bauer, Königin, Graf Kürbisbart. Sie zahlen mehr und lassen Zutaten bzw. Toxin da (`Customers.Special`).
  - Kostenlose Reihe Stufe 30: Anfänger-Herd (Kürbis-Ofen, kocht Grund-Rezepte).
  - Premium+ Stufe 30: **Kürbis-Königsgrill**, der alle Rezepte kocht.
  - Kürbis-Möbel landen als Geschenk im Shop (`plot.gifts`, `giftOnly`, „🎁 n× im Lager“). Beim Verkaufen gehen sie zurück ins Lager.
  - Dauerhafte Rezepte (`unlockedRecipes`) kochen im Café mit **normalen** Zutaten.
- Premium-Produkte in `Configs/Monetization` (`eventPremium`, `eventPremiumPlus`) haben noch `id = 0`. Der Nutzer muss sie im Creator Hub anlegen.
- **Zuletzt behoben:**
  - Abgeholte Pass-Stufen waren nach Rejoin wieder abholbar. Vermutlich wurde nicht gespeichert, wenn man innerhalb von 2 Minuten ging.
  - Jetzt wird nach dem Abholen sofort gespeichert (`saveSoon` in EventService).
  - **Der Nutzer muss das noch bestätigen.**

## 5. Weitere zuletzt gebaute Dinge
- **Gamepässe im Pet-Simulator-Stil:**
  - `tripleHatch`: 3 Eier auf einmal, mit Animation für 3 Eier
  - `lucky`: Glück beim Öffnen, stapelt sich mit dem Glücks-Boost
  - `petSlots`: +2 Pets
  - Der Nutzer will **keine** Pässe wie „zweiter Koch“ oder „Zeit überspringen“, sondern echte Vorteile wie diese.
- **Kochbuch:**
  - Zeilen ohne Emojis, darunter Zutaten-Kästchen mit 3D-Bild aus `Assets/Breakables`; fehlende Zutaten sind rot.
  - Lager-Banner („Leer – jetzt kochen!“, „Auf Lager: 12 · Zutaten für 5×“).
  - Die Karten sind höher (Seitenverhältnis 0.6).
- **Shop:**
  - 3D-Vorschau jedes Möbelstücks (`itemPreview` in ShopController). Es zählen nur sichtbare Teile, der Drehpunkt liegt in der Mitte, Hover dreht das Modell.
  - Der Nutzer hat mehrfach um **größer und tiefer** gebeten. Letzter Stand: Viewport 100 % × 56 % der Karte, hinter dem Namen, Distanzfaktor 0.92. Sein letztes Feedback war „schon besser, noch größer“ – danach ist diese Version entstanden, eine Rückmeldung dazu steht noch aus.
- **Boss** gibt Zutaten für die 4 neuesten kochbaren Gerichte (`SimWorldService.neededIngredients`).
- **Herd-Animationen** über Teil-Namen (siehe `Herde_Teile_Benennen.md`). Sie funktionieren auch im Event-Raum (`CookingController:SetStoveAnimState`).

## 6. Offene Punkte / Ideen
- Rückmeldungen ausstehend zu:
  - Pass-Speicher-Fix
  - Shop-Vorschau-Größe
  - Kürbis-Portal-Position
  - Kellner- und Koch-Zombies im Event-Raum
- Optional: Grill und Eismaschine je ein 2. Gericht (dann 10 Gerichte, die Prompts müssten mit).
- Freunde besuchen: Er hatte früher „funktioniert nicht“ gemeldet. Die Details fehlen noch.
- Er macht gerade die Bilder und Modelle aus `Kuerbis_Event_Prompts.md`. Die 8 Gerichte-Bilder hat Claude schon freigestellt. Für die StringValues gibt es `installer/Kuerbis_Gerichte_Eintraege.lua`.
- Er hat das Roblox-Studio-MCP entdeckt (`%LOCALAPPDATA%\Roblox\mcp.bat`). Das geht nur mit einem lokalen Claude (Desktop-App/Claude Code auf Windows), nicht aus einer Cloud-Sitzung.

## 7. Wichtige Dateien im Paket
- `src/` – kompletter Quellcode
- `tools/build_installer.py`, `tools/luacheck.py`, `tools/cutout_white.py`
- `installer/Installer_Teil_*.lua` (aktueller Build) und Hilfs-Skripte:
  - `Kuerbis_Gerichte_Eintraege.lua`, `Gerichte_Eintraege_Anlegen.lua`, `Fehlende_Modelle.lua`
  - `Herd_Teile_Pruefen.lua`, `Licht_Suchen.lua`, `Kochbuch_Reiter_Anlegen.lua`, `Shop_Karte_Eintraege_Anlegen.lua`, `Modell_Einbauen.lua`, `Pets_Austauschen.lua`
- Prompt-Sammlungen:
  - `Kuerbis_Event_Prompts.md`, `Herde_Prompts.md`, `Herde_Teile_Benennen.md`
  - `Gerichte_Prompts.md`, `Gaeste_Zombies_Prompts.md` (20 Berufe mit Perks)
  - `Breakables_Prompts.md`, `Pets_Prompts.md`, `Eier_Prompts.md`, `Buttons_Prompts.md`, `Bilder_Ideen_Prompts.md`
- `ANLEITUNG.md` – Installation und Test für den Nutzer

## 8. Typische Stolperfallen (schon passiert)
- **Luau:**
  - Lokale Funktionen und Variablen müssen **vor** ihrer Verwendung deklariert sein, sonst sind sie ein nil-Global.
  - `until` ist ein Keyword.
  - `string.gsub` gibt 2 Werte zurück, in `format(...)` deshalb klammern.
- **BillboardGuis unter PlayerGui** brauchen `ResetOnSpawn = false`. Sonst sind sie nach einem Ausflug in die Zutaten-Welt (Respawn) weg.
- **Wenn der Nutzer „das fehlt“ meldet:** Oft wurde ein Installer-Teil nicht ausgeführt. Daran denken, aber erst den Code prüfen.
- **`StudsOffsetWorldSpace`** liegt in den Achsen der Adornee.
- **DataStore:** In Studio geht beim schnellen Stoppen manchmal der letzte Stand verloren. Wichtige Aktionen deshalb mit `DataService:SaveNow` sichern.
