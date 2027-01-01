# Factorio Gamble Mod

Factorio-Mod mit Space Age, derselbe Code für 2.0 und 2.1 (seit 0.26.0). Der Spieler wechselt Items in Coins (Konto pro Spieler, seit 0.26.0), setzt Coins auf ein Zielitem plus Menge, und ein Glücksrad-Fenster entscheidet ob er gewinnt. Kommunikation mit dem User auf Deutsch, locker und kurz. Er reagiert lieber auf Zwischenstände als alles vorher festzulegen.

## Spielregeln (entschieden)

- **Seit 0.26.0:** Einsatz sind Coins (Casino-Chips) von einem Konto pro Spieler (`data.coins`, kein Item). Items wechselt man zum Wechselkurs ein, **zurücktauschen geht nicht** (User-Entscheidung, kein Shop). Die Regeln unten galten bis 0.25.0 für Items und gelten jetzt sinngemäß für Coins (1 Coin = 1 Werteinheit am Tisch)
- Einsatz: beliebiges Item, maximal 1 Stack
- Ziel: beliebiges Item + frei wählbare Menge, **maximal 1 Stack** (Stackgröße des Zielitems)
- **Der Einsatz ist immer weg**, egal ob Gewinn oder Niete. Bei Gewinn gibt es das Ziel.
- Tausch von höherwertig zu niedrigerwertig ist **nicht möglich** (z.B. Stack Inserter → Landfill gesperrt)
- Chance sinkt je größer der Wertunterschied ist, Mengen mit eingerechnet

## Chance

```
r = (Wert Ziel × Menge Ziel) / (Wert Einsatz × Menge Einsatz)

r < 1          → gesperrt
Chance = MAX / r
```

- MAX Standard 0,75, MIN Standard 1/100.000
- Beide sind **Mod-Einstellungen** (runtime-global), der User will sie später anpassen können
- Weil der Einsatz immer weg ist, verliert man mit `MAX / r` im Schnitt immer gleich viel (bei 0,75 also 25 % vom Einsatzwert). Das ist gewollt.
- Optional: Hausvorteil als eigene Einstellung statt über MAX

## Itemwerte

Factorio hat keine Itemwerte, die Mod berechnet sie selbst beim Laden (on_init / on_configuration_changed) und speichert sie in `storage`. Muss auch mit Items aus anderen Mods klappen.

1. Rohstoffe bekommen Grundwerte: Erze, Kohle, Stein, Holz, Fisch, Wasser, Rohöl, Space Age: Asteroidenbrocken, Gleba-Früchte usw. Grundwerte in einer gut editierbaren Tabelle, die werden im Spiel noch nachjustiert.
2. Iterativ über alle Rezepte: Wert Produkt = (Summe Zutatenwerte + Aufschlag für Craftzeit) / Ausgabemenge (Wahrscheinlichkeiten bei Produkten berücksichtigen). Wiederholen bis stabil.
   **Fortschritt (vom User gewünscht):** Spätere Items sind automatisch mehr wert. Zeit zum Freischalten zählt mit: Endwert = Materialwert × (1 + Gewicht × log10(1 + Forschungszeit / 1000 s)). Forschungszeit = Laborsekunden aller Technologien bis zum Rezept, inkl. Vorgänger, inkl. der Forschung für das benötigte Gebäude und die Zutaten (Maximum). Gewicht ist Mod-Einstellung (Standard 1,5). Weitergereicht wird nur der Materialwert, damit sich der Faktor nicht über Ketten aufmultipliziert.
3. Mehrere Rezepte für ein Item → billigstes nehmen (nach Endwert, also inkl. Fortschritt: Gießerei-Rezepte verlieren dadurch gegen die Nauvis-Rezepte)
4. Ignorieren: Recycling-Rezepte (inkl. Schrott-Recycling), Fässer leeren, versteckte Rezepte, Rezepte ohne Zutaten, alles was Schleifen erzeugt. Fässer **füllen** zählt (sonst hätten gefüllte Fässer keinen Wert, Schleife entsteht erst durchs Leeren)
5. Items ohne berechenbaren Wert sind nicht wählbar
6. **Qualität:** Multiplikator pro Stufe
7. **Frische (Spoilage):** linear. 100 % frisch = 100 % Wert, 25 % frisch = 25 % Wert. Ein Stack hat einen gemeinsamen Frischewert.
8. Debug-Befehl, der alle Werte ausgibt (Konsole oder Datei), damit der User prüfen kann ob die Werte sich richtig anfühlen

Grobes Gefühl: 1 rote Wissenschaft → 100 Promethium-Wissenschaft soll ungefähr bei der Minimalchance landen.

## Fenster

Eigenes GUI-Fenster:
- Slot für den Einsatz
- Zielitem-Auswahl + Mengenfeld
- Live-Anzeige der Chance (oder rot "Nicht möglich")
- Knopf "Drehen"
- Darunter die Glücksanimation

**Animation im Fenster, keine Kamera** (User mag die Kamera-Lösung nicht). Factorio-GUIs können keine Bilder drehen. Zur Wahl:
- **Walze** (Empfehlung): Reihe von Feldern rauscht seitlich durch wie beim Case Opening, Gewinnfelder zeigen das Zielitem, Nieten sind grau/leer, bremst ab
- **Balken:** grüner Bereich auf einem Balken, Zeiger rauscht drüber und bleibt stehen

Ergebnis wird **vor** der Animation festgelegt, die Animation ist nur Show. Zustand in `storage`, damit Speichern mitten im Dreh und Multiplayer nicht kaputt gehen. Zufall über `game.create_random_generator()`.

## Noch offen

- ~~Walze oder Balken?~~ → **Walze** (User: "weiter mit Schritt 4, der Walze")
- ~~Unter der Minimalchance~~ → **gesperrt** (User: "weiter" auf Empfehlung, 2026-10-07)
- Zugang: vorerst Shortcut-Leiste + Hotkey ALT+G. Eigenes Gebäude ("Glücksautomat") kann später dazukommen.

## Technik

- Factorio 2.1 API (`factorio_version` 2.1), `info.json` mit Abhängigkeit auf `space-age`. 2.1 hat u.a. `recipe.category` → `recipe.categories` (Liste), `product.probability` → `independent_probability` × (`shared_probability.max` − `.min`), `is_parameter` → `parameter` umgestellt; Breaking Changes stehen in `data/changelog.txt` der Installation
- 2.0 nutzt das globale `prototypes` (nicht mehr `game.item_prototypes`) und `storage` (nicht mehr `global`)
- API vor Benutzung gegen https://lua-api.factorio.com/latest/ prüfen, nicht aus dem Gedächtnis raten
- Mod-Ordner unter Windows: `%APPDATA%\Factorio\mods\`
- **Versionierung (User-Wunsch):** Jeder Stand, den der User testet, bekommt eine neue Version in `info.json`, einen Eintrag in `changelog.txt` (englisch, Factorio-Format wie bei kamikaze-robot) und einen Git-Commit „Version x.y.z“ mit Tag `vx.y.z`. Nie eine Versionsnummer wiederverwenden
- Installiert ist die Mod per Junction `%APPDATA%\Factorio\mods\item-gamble` → dieser Ordner
- Claude Code kann das Spiel nicht spielen, aber headless testen (eigene config.ini mit eigenem write-data, `--create` + `--benchmark`): Wertberechnung und Bericht laufen so ohne Spieler. GUI und Chat-Befehle testet der User im Spiel und schickt Fehler bzw. `factorio-current.log` zurück.

## Reihenfolge

1. Mod-Grundgerüst (info.json, control.lua, settings.lua)
2. Wertberechnung + Debug-Ausgabe, User prüft die Werte im Spiel
3. Fenster mit Einsatz, Ziel, Chance-Anzeige
4. Animation
5. Feintuning der Grundwerte und Chancen

## Stand (2026-10-07)

Schritt 1 + 2 fertig. 0.1.0 im Spiel getestet (läuft, auch mit Textplates/RateCalculator/MPP). 0.2.0 mit Fortschrittsfaktor headless getestet.

- `scripts/base-values.lua`: Grundwerte + Zeitaufschlag (0,1 pro Sekunde) + ignorierte Kategorien/Untergruppen
- `scripts/values.lua`: Berechnung (Bellman-Ford, billigstes Rezept), Nettomengen bei Katalysatoren (Kovarex, Pentapod-Ei), Nebenprodukte mit festem Grundwert und zurückgegebene Katalysatoren (heißes Fluoroketon beim Quantenprozessor) werden gutgeschrieben, sonst teilen sich Produkte die Kosten zu gleichen Teilen. Abfrage-API für Schritt 3: `unit`, `stack` (Qualität + Frische), `is_selectable`, `chance`
- Qualität: Wert × Einstellung^level (legendär = level 5), Standard 2
- Fortschritt: Faktoren bei Gewicht 1,5: Nauvis-Grundkram ×1, grün ×1,2, blau ×3,1, Planeten-Wissenschaft ×4,6, Kryo ×5,35, Promethium ×5,6. Ändert man das Gewicht im Spiel, wird automatisch neu gerechnet
- Henne-Ei bei Gebäuden: Pentapod-Ei hat Grundwert (Biokammer braucht Eier, Eier brauchen Biokammer), Biter-Ei ebenfalls (Rezept ohne Zutaten)
- Biter-Ei und Promethium-Brocken (je 165) sind so gewählt, dass 1 rot → 100 Promethium ≈ Minimalchance
- Rohstoffe aus anderen Mods ohne Rezept bekommen automatisch `auto_item`/`auto_fluid`
- `/gamble-values [suche]` schreibt `script-output/item-gamble/values.txt`, `/gamble-recalc` (Admin) rechnet neu
- Bekannte Kandidaten fürs Feintuning: Samen (≈ 126, weil 2 % Ausbeute die halben Kosten tragen), Kryo-Wissenschaft (≈ 38, billiger als Militär), Weltraum-Wissenschaft (≈ 4,9, kaum über rot), Fusion-Ausrüstung/Spidertron sehr teuer

### Schritt 3 (0.4.0): Fenster

User-Feedback zu 0.3.0: zwei Fenster (eigenes + Inventar) sind eins zu viel, und ein Stack musste komplett rein. **Keine Slider**, Bedienung wie im restlichen Spiel.

- Ein Fenster: links das eigene Inventar als Slot-Raster, rechts Einsatz, Ziel, Chance, Drehen. Ist `player.opened`, E/Esc schließen es
- Inventar-Slot: Linksklick = ganzen Stack einsetzen, Rechtsklick = ein Item. Einsatz-Slot: Linksklick = alles zurück, Rechtsklick = eins zurück. Andere Sorte/Qualität ersetzt den Einsatz
- Items bleiben bis zum Drehen im Inventar, das Raster zeigt die Restmenge und hebt beteiligte Slots hervor. Beim Drehen wird zuerst aus den angeklickten Slots genommen; die Frische ist der Durchschnitt genau dieser Items
- Items ohne Wert / Rüstung mit Ausrüstung sind im Raster ausgegraut (Tooltip nennt den Grund)
- Ziel: `choose-elem-button` mit Qualität + Zahlenfeld (max 1 Stack)
- `scripts/gamble.lua` ohne GUI: `add_stake`, `remove_stake`, `reserved`, `evaluate`, `spin` (Ergebnis in `data.last` bevor angezeigt wird, Grundlage für Schritt 4). Migration räumt das Einsatz-Inventar aus 0.3.0 ab und gibt Items zurück
- Drehen zeigt das Ergebnis vorerst sofort als Text, die Walze kommt in Schritt 4
- Headless getestet mit nachgebautem Spieler (Klicklogik, Stack-Grenze, Qualität, Frische, Abzug beim Drehen). GUI nur statisch geprüft

### Schritt 4 (0.5.0): Walze

- `scripts/reel.lua`: Planung (Symbole, Stopp-Feld, Weg) und Position pro Tick, kubisches Abbremsen über 270 Ticks, 50–64 Felder Weg. Gewinnfelder-Dichte nur Optik (8–45 %), bei Niete oft ein Gewinnfeld direkt daneben
- Pixelweises Laufen: Scroll-Pane ohne Scrollbalken schneidet ab, das erste Slot-Feld bekommt einen negativen `left_margin` (Vanilla nutzt negative Ränder selbst)
- `gamble.spin` zieht den Einsatz ab und würfelt, `gamble.finish` zahlt aus, wenn die Walze steht (`gui.tick` über `storage.spins`). Schließen mitten im Dreh zahlt sofort aus und meldet im Chat
- Nach einem Mod-Update werden offene Fenster neu aufgebaut (`gui.reopen_all`)
- Headless getestet: 2000 simulierte Drehs landen immer auf dem Ergebnisfeld, Dreh/Auszahlung mit nachgebautem Spieler. Ob das Abschneiden im Scroll-Pane wirklich so aussieht, zeigt erst der Test im Spiel

### 0.6.0: Bedienung wie Kiste, Zielwahl wie Kombinator

User-Feedback zu 0.5.0: Walze soll ganzzahlig bzw. in die nächste Feldmitte fallen; das Möchtegern-Inventar ist Mist, es soll wie eine Kiste/ein Gebäude eine Erweiterung des Inventars sein; Zielwahl wie beim Konstanten Kombinator mit Menge in der Auswahl; im Editor mit angehaltener Zeit friert alles ein; Gewinnfelder sollen gleichmäßigen Abstand haben.

- Einsatz = `game.create_inventory(1, titel)` pro Spieler, geöffnet über `player.opened`. Factorio zeigt das eigene Inventar daneben, Vanilla-Bedienung komplett. Das Panel hängt als `player.gui.relative` mit Anker `script_inventory_gui` rechts daran. Schließen (E/Esc/ALT+G) gibt den Einsatz zurück
- Refresh über `on_player_main_inventory_changed` + `on_player_cursor_stack_changed` (jede Vanilla-Bewegung ändert eins davon)
- Zielauswahl: eigenes Fenster mit Gruppen-Tabs (`image_tab_slot`), Item-Raster je Untergruppe (`filter_slot_table`), Qualitätsknöpfe, Mengenfeld, Übernehmen (auch Doppelklick/Enter). Keine Suche: ein Mod kann nur interne Namen durchsuchen, deutsche Begriffe würden nichts finden
- Walze: Gewinnfelder im festen Takt (`period` 2–5 je nach Chance, `phase`), Stopp exakt mittig, vorher bis 0,4 Felder daneben, dann 24 Frames Einrasten. Eigener Frame-Zähler statt Spieltick
- `game.tick_paused`: Dreh wird sofort aufgelöst (ohne Ticks keine Animation möglich)

### 0.6.1: Vanilla recyceln statt nachbauen

User: kein Gebäude zum Gamblen (zumindest noch nicht), aber so viel Vanilla wiederverwenden wie möglich; die eigene Zielauswahl sah trotz Kombinator-Optik selbstgemacht aus.

- Zielwahl wieder über `choose-elem-button` (`item-with-quality`): das ist der echte Vanilla-Auswähler, inkl. Suche über übersetzte Namen. Menge im Textfeld direkt daneben
- Menge im selben Dialog wie beim Kombinator gibt es nur für Entitäten (Anforderungs-/Kombinator-Slots); ohne Gebäude nicht möglich. Falls später doch ein „Glücksautomat“ kommt: `logistic-container` (requester) mit `inventory_size = 1`, `max_logistic_slots = 1` liefert Einsatz-Slot und Kombinator-Dialog komplett Vanilla, Anforderungen per `LuaLogisticPoint.enabled = false` abschalten

### 0.7.0: Spannung

User: spannender, aber nicht überladen; Near Misses, zufällige Spin-Zeiten; lange Spins sollen sich nach Gewinn anfühlen, kurze nach Niete.

- `reel.plan` wählt Art und Länge: Gewinn → 65 % lang / 35 % normal; Niete → 35 % „fast drauf“ (Gewinnfeld direkt dahinter), 20 % „gerade abgerutscht“ (Gewinnfeld direkt davor), 45 % klare Niete (75 % kurz)
- Stufen: kurz ~3,3 s, normal ~4,5 s, lang ~6,6 s (Auslaufen mit Potenz 4 = langes Kriechen)
- Knappe Fälle stehen 0,42–0,47 Felder daneben, hängen dort (lang 40, normal 12 Frames) und rasten dann ein. Unter 0,5 bleibt das Ergebnisfeld immer das nächstgelegene
- Gemessen (gemischte Chancen): lange Drehs ~58 % Gewinne. Bei kleinen Chancen sind lange Drehs fast immer Beinahe-Treffer (das klassische Necken)
- Keine zusätzlichen Effekte, nur Tempo, Pausen und die vorhandenen Klicks

### 0.8.0: Zielwahl nach „Signal auswählen“

User will genau den Vanilla-Dialog „Signal auswählen“ des Konstanten Kombinators (Screenshot) und fragte, ob man ihn nicht kopieren kann. Antwort: nein, der Dialog ist Engine-GUI und öffnet sich nur für Slots echter Gebäude (Kombinator, Anforderungen). Mods können nur seine Bausteine nutzen.

- Nachbau mit den Original-Styles: `editor_mode_selection_table` + `filter_group_button_tab_slightly_larger` (Gruppen-Tabs, `toggled` = ausgewählt), `deep_slots_scroll_pane` + `slot_table` (eine Zeile pro Untergruppe, Kachelhintergrund), Qualitätsknöpfe (nur erforschte, `force.is_quality_unlocked`), `slider` + `slider_value_textfield` + `item_and_count_select_confirm` mit `utility/check_mark_white`, Suche über Titelleisten-Lupe (`search_popup_textfield`)
- 6 Tabs à 75 px → Raster 11 Spalten breit statt 10 wie im Original
- Suche über übersetzte Namen: `scripts/translate.lua` (`request_translations`, `on_string_translated`, neu bei Sprachwechsel)
- Ziel im Panel ist ein Slot: links Dialog, rechts leeren
- Klick-Sound: genau beim Feldwechsel, still solange Felder schneller als alle 3 Frames wechseln (User: „nicht in sync“)

### 0.8.1: Absturz-Fix

- `horizontal_spacing` auf einem Rahmen → Absturz beim Öffnen der Zielauswahl. Abstände gibt es nur bei Flows/Tabellen
- `tools/check_mod.py` prüft jetzt Style-Eigenschaften gegen den Element-Typ (Quelle: *StyleSpecification in prototype-api.json)
- User fragte, ob man „Signal auswählen“ nicht einfach triggern kann: nein, die API kennt dafür keinen Aufruf (nur `open_factoriopedia_gui`, `open_technology_gui`, `opened`)

### 0.9.0: Slots im Panel, Gewinn-Slot

User-Feedback zu 0.8.1: Near Misses zu forced; kein Ton in den ersten Sekunden; Einsatzfeld soll im neuen Panel sein, nicht im Inventarfenster; größerer Abstand zwischen Items; Output-Feld für Gewinne; beim Schließen nicht abgeholter Gewinn ins Inventar, bei vollem Inventar auf den Boden.

- Geöffnet wird `game.create_inventory(0, titel)`: Factorio zeigt nur das Spielerinventar (linke Kistenhälfte). Einsatz und Gewinn sind eigene 1-Slot-Inventare, angezeigt als Slots im Panel, Bedienung in `gamble.click_slot` nach Vanilla (links/rechts/shift). Shift-Klick aus dem Spielerinventar in den Einsatz geht damit nicht (kein Ziel-Inventar offen)
- Gewinn-Slot: `finish` legt den Gewinn hinein; belegt mit anderem Item oder zu voll → `output-blocked`, Dreh gesperrt
- Walze: 6 px Lücke (`reel.PITCH`), Takt 3–6, Beinahe-Treffer ~19 % der Drehs, Drift 0,25–0,45 statt immer an der Kante, Hängen nur ab 0,4 (≈6 %)
- Klick-Sound: bei jedem Feldwechsel, höchstens jeden 2. Frame

### 0.10.0: Spielfigur-Fenster, Vorrat, schneller weiterdrehen

User-Feedback zu 0.9.0: Qualität vom Ziel nicht einstellbar; unförmiger Kasten zwischen Inventar und Panel („bei einem Assembler ist da auch kein extra Slot, also weg damit“); Abstände nicht gleich, nur regelmäßig; leichter respinnen; Gewinn-Slot soll nur bei vollem Stack blockieren; Einsatz braucht Mengenslider wie das Ziel, Ziel-Menge raus aus der Auswahl neben den Ziel-Slot.

- Geöffnet wird `player.opened = defines.gui_type.controller` (Spielfigur-Fenster), Panel per `relative_gui_type.controller_gui` rechts daran. Ein Script-Inventar zeichnet immer einen Inventarkasten, auch mit 0 Slots
- Einsatz-Slot = Vorrat, `data.stake_count` = Menge pro Dreh (neue Sorte → ganzer Stack, `gamble.track_stake`). Ziel-Menge `data.count` daneben, beide mit `slider` + `slider_value_textfield`
- Zielauswahl: alle nicht versteckten Qualitäten, Klick auf Item übernimmt sofort, keine Mengenzeile mehr
- Gewinn-Slot sperrt nur bei anderem Item oder vollem Stack; Überlauf beim Gewinn → Inventar, dann Boden
- Walze: Gewinnfelder `plan.wins`, Abstand = Takt ±1 (mind. 2). Alte Pläne (period/phase) bleiben lesbar

### 0.11.0: Eigenes Fenster

User zu 0.10.0: Spielfigur-Fenster + Panel „viel zu breit, das muss sein eigenes Fenster werden … streng dich an“.

- Eigenes Fenster (`screen`, `player.opened`), ~900 px wie ein Kistenfenster: links Inventar-Raster (`slot_button_deep_frame` + `slot_table`, `inventory_slot`), rechts Glücksrad, unten Drehen. Position wird gemerkt (`data.window_location`)
- Inventar-Raster bewegt echte Items (`gamble.click_inventory`): links aufnehmen + `player.hand_location` setzen (Hand-Symbol `utility/hand`, Q legt zurück), ablegen, tauschen; rechts halb/eins; Shift → Einsatz (Shift+Rechts halb); Strg → alle Items dieser Sorte in den Einsatz. Anders als 0.4.0 (dort nur Auswahl/Reservierung)
- Zielauswahl ist beim Öffnen `player.opened` (Esc schließt erst sie), danach zurück ans Fenster (`data.switching` gegen das falsche on_gui_closed)
- Zugangswege, die verworfen wurden: Script-Inventar (zeichnet immer einen Inventarkasten), Spielfigur-Fenster (zu breit), versteckte Entität (Entity-GUIs schließen außer Reichweite, nicht getestet)

### 0.11.1 / 0.11.2: Feinschliff der Werte

- Erste vollständige `values.txt` vom User ausgewertet. Samen waren ~126 (2 % Ausbeute trug die halben Kosten): `yumako-seed`/`jellynut-seed` jetzt Grundwert 10
- Neu in `base-values.lua`: `min_value` (Schlüssel `item/name`, Endwert inkl. Fortschritt). Greift in `values.lua` (`relax`), hebt auch das Material mit an. Weltraum-Paket 250 (5 Pakete aus 2 Eisen, 1 Kohlenstoff, 1 Eis, vorher 4,9), Agrar 200, Kryo 700. Reihenfolge jetzt Chemie 105 < Agrar < Weltraum < Metallurgie 307 < Elektromagnetik 393 < Produktion/Nutzen ~470 < Kryo < Promethium ~3290
- Bei gleichem Mindestwert gewinnt der früher erreichbare Weg (sonst zeigte das Weltraum-Paket die Aquilo-Eis-Route)
- Noch offen im Feintuning: Quantenprozessor (650, nur ~2× Verarbeitungseinheit), Fusionszelle (130)

### 0.12.0: Trostpreise

- Einstellung `item-gamble-consolation-chance` (Standard 0,35): Anteil der Nieten-Felder mit Trostpreis. Preis ≈ 1/10 oder 1/100 des Einsatzwerts (`values.prize_picker`, Item mit Wert ≤ Budget, bevorzugt höchstens 20 Stück), sonst leeres Feld
- Beim Dreh wird pro Niete gewürfelt (Dichte), die Walze stoppt dann auf dem passenden Feld (`plan.fill[plan.stop]`). Kosten im Schnitt ~2 % des Einsatzwerts

### 0.13.0 - 0.13.2: Gewinn-Bereich, mehrere Drehs

- Gewinn-Bereich: `gamble.OUTPUT_SLOTS` = 10 Slots (2 × 5), Migration vom Ein-Slot-Inventar in `gamble.get`. Gesperrt nur, wenn `can_insert` für das Ziel scheitert
- Zeile „Drehs“ (`data.multi`, Slider + Feld, bis `gamble.MAX_SPINS` = 100, soweit der Vorrat reicht). Jeder Dreh würfelt einzeln, Ergebnis `wins`, `spins`, `prizes` (zusammengefasst). Walze zeigt Gewinn, wenn mindestens einer gewann, sonst Trostpreis oder leer. Auszahlung in `gamble.finish` (Gewinn-Bereich, dann Inventar, dann Boden)
- **Lehren aus Abstürzen:** Factorio-Lua ist 5.2, kein `//` (0.13.1 ließ das Fenster nicht öffnen). GUI-Elemente unter demselben Elternteil brauchen eindeutige Namen: mehrere gleiche Knöpfe über `tags` unterscheiden, nicht über `name` (0.13.2)

### 0.15.0: Weniger Text, Multiplikator-Knopf

User: UI gefällt noch nicht ganz, v.a. die Knöpfe; neben Drehen ein grüner Knopf mit dem Multiplikator (x5, x20 …), Klick schaltet durch; zu viel Text, vieles ist selbsterklärend.

- Multiplikator-Zeile (Slider) raus, stattdessen `green_button` (Höhe 32, Schrift `default-dialog-button`) links neben Drehen. Stufen 1/5/10/20/50/100, Rechtsklick zurück, Stufen über dem Vorrat werden übersprungen. `data.multi` bleibt die gewählte Stufe (wird nicht mehr auf den Vorrat geklemmt); reicht der Vorrat nicht, zeigt der Knopf die tatsächliche Zahl
- Keine Beschriftungen mehr (Einsatz/Ziel/Gewinn/Spielfigur/Gewinnchance), keine Hinweise bei leerem Einsatz/Ziel. Tooltips nur noch Namen. Werte stehen im Tooltip der Chance, Probleme ersetzen die Chance rot über der Walze
- Gewinn-Bereich: eine Reihe mit 10 Slots unter der Walze; Ergebnistext kurz, Trostpreise bei mehreren Drehs nur als Symbole
- Zuerst lokal als 0.14.0 gebaut, kollidierte mit der Release-Vorbereitung 0.14.0 aus der Cloud (Thumbnail, README, `tools/pack_mod.py`); auf 0.15.0 umnummeriert. Installiert ist jetzt eine Zip aus `pack_mod.py`, kein Junction mehr. Autor in info.json: Maxilo

### 0.16.0: Multiplikator vervielfacht, Gewinn-Bereich wächst

User zu 0.15.0: jetzt zu wenig Text, Einsatz- und Zielfeld unklar; der Multiplikator soll Einsatz und Gewinn vervielfachen, **nicht** mehrfach drehen; Gewinn-Slots sollen mitwachsen, nach unten darf es weitergehen.

- Ein Dreh, ein Wurf: Einsatz = Menge × Multiplikator, Gewinn = Zielmenge × Multiplikator (auch Trostpreis). Chance unverändert. `state.multi`/`max_multi`, `gamble.MAX_MULTI`; `data.spin.count` ist schon vervielfacht, `data.spin.multi` dient der Walze (Trostpreis-Felder tragen einfache Mengen)
- Beschriftungen Einsatz/Ziel zurück, Spalte mit „× 5 = 500“, Hinweise bei leerem Einsatz/Ziel (normal statt rot) über der Walze, Tooltips erklären wieder kurz
- `gamble.fit_output`: Gewinn-Inventar per `resize` auf belegte Slots + Gewinn-Stacks + 1, auf Reihen à 10 gerundet, max. 200. Schrumpft nur über leere Slots am Ende (resize löscht Items dahinter), nicht während eines Drehs. GUI baut die Gewinn-Slots neu, wenn sich die Größe ändert; ab 8 Reihen Scroll

### 0.17.0: Gewinn-Bereich ohne Luft

User: Gewinn-Slots sollen mit den tatsächlichen Gewinnen wachsen, bei Niete nichts erweitern, nie Luft.

- `gamble.fit_output(data)`: Lücken rücken nach vorne (`swap_stack`, Reihenfolge bleibt), Größe = belegte Reihen, mindestens eine. `grow_output` in `finish` hängt vor dem Auszahlen genau die fehlenden Reihen an (`get_insertable_count`), bis 200; `output-blocked` nur noch bei 200 voll
### 0.18.0: Einsatz zählt halb

User: „20 Promethium für 600 Brennelemente zu über 70 %?! Das muss seltener werden“, Idee: Wert Einsatz ≠ Wert Ziel fürs gleiche Item.

- Einstellung `item-gamble-stake-value-factor` (Standard 0,5): `chance = max × faktor / r`. „lower“ prüft weiter mit dem vollen Wert, gespielt wird also immer um mehr als den Einsatz. Höchstchance effektiv 37,5 %, Rückfluss im Schnitt 37,5 % (+ Trostpreise ~2 %)
- Nebenwirkung: Der Kalibrierpunkt 1 rot → 100 Promethium liegt jetzt bei halber Chance, also unter der Minimalchance (gesperrt). Falls gewünscht: Minimalchance auf 0,000005 senken

### 0.19.0: Alles abholen, Portal-Release

User: „push und mach die Mod fertig fürs Mod-Portal“, dazu: viele Gewinn-Slots müssen sich leicht leeren lassen.

- `gamble.take_output(player, data, like)`: Knopf „Alles abholen“ links in der unteren Leiste (`dialog_button`, aus wenn der Bereich leer ist), Strg-Klick auf einen Gewinn holt diese Sorte
- Portal-Check: Changelog-Format geprüft (99 Striche, Kategorien, keine Doppelversionen), Headless-Ladetest mit der Release-Zip (frische Karte, Space Age, on_init + Wertberechnung ohne Fehler), keine Chat-Ausgaben beim Start, README als Portal-Beschreibung aktualisiert
- Hochladen macht der User selbst (Portal-Login); Zip aus `tools/pack_mod.py` in `dist/`

### 0.20.0: 1:1 = 50 %, MIT

User: MIT-Lizenz anlegen; ein 1:1-Gamble (gleiches Item, gleiche Menge) soll bei 50 % starten.

- `item-gamble-max-chance` Standard 1 (statt 0,75): `chance = 1 × 0,5 / r`, also 50 % bei r = 1, Rückfluss im Schnitt 50 %
- `LICENSE` (MIT, Copyright Maxilo), wird von `tools/pack_mod.py` mitgepackt. Auf dem Portal beim Upload ebenfalls MIT wählen
- Commit-Nachrichten mit Anführungszeichen über `git commit -F <datei>`, in PowerShell zerlegt `-m @'…'@` sonst die Argumente (0.19.0: Tag landete kurz auf dem falschen Commit)

### 0.21.0: Freispins

User: Niete kann zu 5 % ein Freispin sein, bei Multiplikator mehr Freispins, korrekt balancen, darf nicht ausnutzbar sein.

- Einstellung `item-gamble-freespin-chance` (Standard 0,05, max. 0,25). Bei Niete N-mal würfeln (N = Multiplikator), jeder Freispin = ×1-Wette
- Freispin spielt die **festgehaltene Wette** (`data.freespins`: Einsatz, Einsatzwert, Ziel, Menge, Chance, `left`), nie die aktuelle Einstellung. Gleiche Wetten werden zusammengefasst, max. 100 offen. Gutgeschrieben erst in `finish` (sonst verrät der Knopf das Ergebnis). Anstehende Freispins spielt der Drehen-Knopf zuerst („Freispin (N)“), Multiplikator dann aus
- Walze: grüne Felder (`green_slot`, `utility/refresh`), Stoppfeld `{freespin = n}`
- Im Spiel gemessen (Testkopie mit angehängter Simulation, `--benchmark`): Rückfluss 52–56 % inkl. Trostpreisen, Missbrauch (billig erspielen, teuer umstellen) greift nicht

### 0.22.0: Freispins mit Multiplikator

User: „Multiplier sollen auf Freispin anwendbar sein“ → nachgefragt, gewählt: wie beim Auslöser (Spielautomat).

- Freispin-Wette merkt sich `multi`; eine Niete würfelt nur noch **einmal** (vorher N-mal mit ×1-Freispins). Gleicher Wert pro Einsatz bei jedem Multiplikator
- Verworfene Alternative: Multiplikator beim Freispin frei wählbar, Rest aus dem Einsatz bezahlt
- Gemessen: Rückfluss unverändert 52–57 %, ×1-Freispin bleibt ×1 nach Umstellen auf ×100

### 0.23.0: Statistik, Freispins automatisch

User wählte aus meiner Vorschlagsliste: Statistik (eingesetzt, gewonnen, bester Treffer) und Freispins automatisch abspielen. Schickte dazu eine frische `values.txt`.

- `data.stats` (`gamble.stats`, `reset_stats`), erfasst in `finish` (zählt also auch beim Schließen mitten im Dreh): eingesetzt nur bezahlte Drehs (Einsatzwert × Multiplikator), zurück = Gewinne + Trostpreise zum aktuellen Itemwert, bester Treffer nach Wert. Zeile unten im Glücksrad-Bereich, Reset-Knopf (`tool_button`, `utility/reset`)
- Auto-Freispins: nach einem Dreh mit offenen Freispins `storage.autospins[spieler] = 60` Frames, `gui.tick` startet dann den nächsten (eigene Tabelle, weil `storage.spins` während der Schleife nicht wachsen darf). Nur bei offenem Fenster; eigener Klick startet sofort
- Simulation: Statistik deckt sich mit der unabhängigen Messung (52–54 %). Auto-Freispins headless nicht testbar (brauchen Spieler + Fenster)

### 0.24.0: Wertedurchgang

User: „balance alles“ (nach Sichtung seiner `values.txt`).

- Biter-Ei 165 → 15, Promethium-Brocken 165 → 30. Beide stammten aus der alten Kalibrierung (1 rot → 100 Promethium ≈ Minimalchance) und blähten Überwucherungs-Boden (8780), Biolab, Spawner und Promethium auf
- Mindestwerte: Promethium-Paket 1500 (≈ 2 × Kryo), Quantenprozessor 1000 (≈ 3,3 × Verarbeitungseinheit)
- Bewusst gelassen: Fusions-Reaktor-Ausrüstung > Spidertron (250 Quantenprozessoren + Spaltreaktor gegen 2 Spaltreaktoren)
- Kalibrierung bleibt erfüllt: 1 rot → 100 Promethium = 1:66.519, knapp über der Minimalchance
- Vorgehen: neue Werte per Testkopie mit `commands_debug.write_report(nil)` im Headless-Lauf erzeugt und mit der `values.txt` des Users verglichen (Skript im Scratchpad). Klippensprengstoff weicht nur ab, weil eine Mod des Users die Forschung vorverlegt (6,4 h statt 73 h)

### 0.26.0 / 0.26.1: Coins

User: „noch ein wenig zu op“, will eine eigene Zwischenwährung wie Casino-Chips, die vorhandenen Coins (Vanilla-Item `coin`, versteckt), aber als Konto pro Spieler statt als Item. Nachgefragt und entschieden: Coins nur zum Spielen (kein Rücktausch, kein Shop), Rückfluss ~25 % (vorher ~52–56 %).

- Ablauf: Wechsel-Slot (früher Einsatz-Slot, `data.exchange_inventory`, Migration aus `stake_inventory`) → Knopf „Einwechseln: +N [coin]“ → `data.coins`. Knopf statt Sofort-Umtausch, weil es kein Zurück gibt. Bruchteile bleiben auf dem Konto, gesetzt werden ganze Coins (`gamble.balance`)
- Einsatz-Zeile: Coins pro Dreh (`data.stake_coins`, nil = höchstmöglich), höchstens Zielwert und Konto. Neues Ziel setzt nil, also wieder 50 %. Der eingestellte Wert wird nicht auf das Konto geklemmt gespeichert
- Chance unverändert `max × faktor × einsatz / zielwert` (Standard höchstens 50 %), neue Einstellung `item-gamble-exchange-rate` 0,45. Gemessen (3 × 40.000 Drehs, gemischte Ziele, Freispins + Trostpreise): 24–25 %. Bei 0,5 waren es 26–29 %
- Trostpreise sind Coins (1/10 oder 1/100 des Einsatzes, abgerundet, unter 1 Coin kein Preis, sonst brächten Ein-Coin-Einsätze zu viel zurück), gehen aufs Konto. Walze zeigt sie als Coin-Feld
- Statistik in Coins, Gewinne zum Einwechselwert (so zeigt das Verhältnis den ganzen Hausvorteil, ~25 %). Alte Statistik und `data.last` werden bei der Migration verworfen, offene Freispins werden Coin-Wetten (`coins` = alter Einsatzwert)
- Minimalchance-Standard 0,000005 (1 rot als Coins → 100 Promethium ≈ 1:150.000). **Factorio speichert alle Einstellungswerte in mod-settings.dat, auch Standardwerte** – geänderte Standards erreichen bestehende Installationen nicht, nur neue Einstellungen
- **2.0 und 2.1 aus einem Code:** `values.lua` unterscheidet per `helpers.compare_versions(script.active_mods.base, "2.1.0")` (`category`/`categories`, `is_parameter`/`parameter`, Produkt-Wahrscheinlichkeiten). Unbekannte Felder an Prototypen abzufragen wirft Fehler. Repo-`info.json` ist 2.1 (x.y.0), `python tools/pack_mod.py --factorio 2.0 --version x.y.1` packt die 2.0-Zip (wie bei Uranium-Artillery-Shell). Headless getestet nur 2.0 (installiert ist 2.0.77)

### 0.27.0 / 0.27.1: Autospin

User: „füge dann ein autospin hinzu“ (nach dem Push von 0.26).

- Knopf „Auto“ links neben dem Multiplikator (`data.autospin`), läuft er: `red_button` „Stopp“. Nutzt die Freispin-Automatik (`storage.autospins`, 60 Frames Pause), Freispins gehen weiterhin vor
- Stoppt selbst, wenn `gamble.evaluate(data).ok` nicht mehr gilt (Konto leer, Gewinn-Bereich voll, unter Minimum), und beim Schließen. Stoppen lässt den laufenden Dreh zu Ende laufen. Bei einem Gewinn läuft er bewusst weiter (sonst stoppt er bei 50 %-Wetten ständig)
- `start_spin` in gui.lua bündelt Drehen-Knopf und Autospin-Start (inkl. angehaltener Zeit)

### 0.28.0 / 0.28.1: Rückgängig

User: Rückgängig-Knopf neben Einwechseln „für alle Fälle“: letzte Items zurück, Coins wieder ab, Konto darf ins Minus.

- `gamble.exchange` legt den eingewechselten Stack unverändert in `data.undo_inventory` (1 Slot, `swap_stack`), merkt `data.undo_coins`. Nächstes Einwechseln ersetzt ihn, nur das letzte ist rückgängig. Frische läuft dort weiter, zurück kommt genau dieser Stack
- `gamble.undo_exchange`: Stack in den Wechsel-Slot (belegt → Inventar → Boden), Coins abziehen, `stats.exchanged` mindern. Konto rot im Minus, Hinweis `hint-debt`, Drehen gesperrt (`no-coins`). Kein Gewinn möglich: Rückgängig nach dem Verspielen ist ein Kredit, den man durch Einwechseln zurückzahlt
- Ausnutzbar? Rückgängig gibt nur zurück, was man eingewechselt hat, und nimmt die vollen Coins; Gewinne aus verspielten Coins stehen einer gleich großen Schuld gegenüber

### 0.29.0 / 0.29.1: Forschung, Glück, Zuletzt, Stopp bei Gewinn

User wählte aus dem Brainstorming 1 (Forschung), 6 (zuletzt gespielte Ziele), 7 (Stopp bei Gewinn), danach Jackpot. Forschung „nur das Feature mit grüner Wissenschaft“ plus unendliche Forschung, die die Chancen „miniminimal“ verbessert. Nachgeschoben: „mach die max chance für etwas 50%“ → keine Wette wird besser als 50 %.

- Technologie `item-gamble` (rot+grün, 100 × 15 s, nach logistic-science-pack), Shortcut mit `technology_to_unlock` + `unavailable_until_unlocked`, `gui.open` prüft `gamble.unlocked(force)` (Flying Text + cannot_build). `gamble.grant_existing()` in on_configuration_changed schenkt die Forschung Forces, deren Spieler schon gespielt haben
- `item-gamble-luck`: max_level infinite, `500*2^(L-1)` × rot bis gelb + Weltraum, 60 s. Erforschte Stufen = `tech.level - 1`. `values.chance(..., luck)`: `min(max × faktor, max × faktor / r × luck)`, Glück +1 % der Chance je Stufe. Erwartungswert pro Coin steigt höchstens um den Faktor luck (10 Stufen ≈ 27,5 % statt 25 %)
- `data.recent` (max 5, neueste vorne, gleiches Ziel+Menge nur einmal), gespeichert bei bezahlten Drehs mit `data.stake_coins` (nil = beste Chance). Zeile „Zuletzt“ im Slot-Raster, Spalte 3, nur sichtbar wenn belegt
- Checkbox „Stopp bei Gewinn“ (`data.autospin_stop_on_win`) links neben Auto; gilt bei `result.wins > 0`
- Technologie-Icons per `tools/make_tech_icons.py` (PIL, Coin + Würfel, Luck mit gelbem Plus)

### 0.30.0 / 0.30.1: Jackpot, Zuletzt raus

User (mit Screenshot von 0.29): „Zuletzt“ ist „nicht so toll“ → entfernt (`data.recent` wird bei der Migration gelöscht). Jackpot wie im Brainstorming.

- `storage.jackpot = {amount, last}`, gemeinsam für alle Spieler. Bezahlte Drehs zahlen `Einsatz × Multi × Anteil` ein (Einstellung `item-gamble-jackpot-share`, 0,01, max 0,05) und würfeln mit `min(1 %, bezahlt × 2e-7)`. Treffer leert den Topf sofort (Grundstock 10.000), Auszahlung aufs Konto in `finish`. Freispins spielen nicht mit
- Erwartungswert pro Coin = Topf × 2e-7; ein riesiger Topf (500k) bringt +10 %, bleibt weit unter Pari. Gemessen 3 × 60.000 Drehs: Rückfluss 24,8–25,2 %, ~104 Jackpots pro Runde (große Einsätze)
- GUI: Zeile „Jackpot“ (gold, `font_color`) an der Stelle von „Zuletzt“, Tooltip mit Anteil, eigener Chance pro Dreh, letztem Gewinner; `gui.tick` frischt den Betrag alle 30 Ticks in offenen Fenstern auf. `celebrate()` bündelt Gewinn-Sounds und die Jackpot-Ansage an alle (`game.print` in Gold)
- Screenshot zeigte: „Bester Treffer 34 × [icon]“ brach um → jetzt `[item]×34` ohne Leerzeichen

### 0.31.0 / 0.31.1: Wechsel-Slot ohne Obergrenze

User: Einwechseln großer Mengen dauert zu lange (bisher ein Stack pro Einwechseln).

- `data.exchange_inventory` wächst per `resize` (`exchange_put`), fasst eine Sorte in beliebiger Menge. Das Fenster zeigt es als einen Slot mit der Summe (`gamble.exchange_content`). Strg-Klick im Inventar legt alle dieser Sorte hinein
- `gamble.click_exchange`: Ablegen kommt dazu, Aufnehmen nimmt den letzten Stack, Shift räumt alles ins Inventar, Tauschen nur bei genau einem Stack
- Einwechseln tauscht die Inventare: das Wechsel-Inventar wird `data.undo_inventory`, ein neues leeres kommt an seine Stelle. Rückgängig tauscht zurück (oder gibt ins Inventar, wenn der Slot belegt ist)
- Headless getestet gegen 2.1.23: 5000 Platten (50 Stacks), andere Sorte abgewiesen, Angebot = Summe, Rückgängig, Teilmengen, Verderb

### 0.32.0: Kosten auf dem Drehen-Knopf

User: sieht nicht, wie viel ein Spin kostet. Knopf zeigt jetzt „Drehen: −N [coin]“ (Einsatz × Multiplikator, `spin-cost`), wie „Einwechseln: +N“. Ab hier keine 2.0-Zips mehr (User 2026-10-25)

### 0.33.0: Aufträge (Wirtschaft, Stufe 1)

User: „kleine Economy … Kapitalismus nach Factorio … Quests für Coins“. Vorgeschlagen: 1 Aufträge, 2 Markt mit Nachfrage (Kurse fallen beim Dumpen), 3 Laden (würde „kein Rücktausch“ aus 0.26 kippen). User: Lieferkiste, erst nur Aufträge.

- `scripts/contracts.lua`: `storage.contracts[force] = {list, next_id}`, 3 offene Aufträge je Force. Kandidaten: Produkte aktiver, nicht versteckter Rezepte der Force (ohne Recycling) mit Wert. Budget `(1000 + 100 × erforschte Techs) × 0,6–1,4` Werteinheiten, Menge auf zwei geltende Stellen gerundet, Lohn = Menge × Wert × `item-gamble-contract-rate` (0,8)
- Auftragskiste `item-gamble-contract-chest`: Stahlkiste gold getönt + Coin-Icon, Rezept Stahlkiste + 5 grüne Schaltkreise, freigeschaltet mit `item-gamble` (`contracts.unlock_existing` für alte Spielstände). `on_nth_tick(60)` holt normale Qualität ab, zahlt anteilig an `last_user` (sonst ersten Spieler der Force), erfüllt → Chat + Ersatz. Nicht Gefragtes bleibt liegen
- Fenster: `relative`-Panel an `container_gui` (Anker-Name = Kiste), Zeilen nur neu gebaut, wenn sich die Auftrags-IDs ändern, sonst nur Balken/Text. Ablehnen (`utility/refresh`) ersetzt sofort. Klicks laufen über `contracts.on_click` am Anfang von `on_click` in gui.lua
- Ausnutzbar? Coins → Items nur übers Glücksrad (~0,5 Wert pro Coin), Liefern bringt 0,8 Coins pro Wert, also kein Kreislauf
- Headless getestet: Rezept, Registrierung, Lieferung + Bezahlung exakt, Ersatz, Teillieferung, Größen früh/spät. **Achtung beim Testen:** in Tick 0 feuern alle `on_nth_tick`-Handler. GUI nur statisch geprüft
- 0.33.1 (Screenshot vom User): Ablehnen-Knöpfe abgeschnitten → Panel ohne feste Breite, Balken 220 px. Keine Aufträge für Items mit `spoil_to_trigger_result` (Fünfbein-Ei schlüpft als Gegner)
- Noch offen für später: Sonderaufträge (Nester, Rakete), Laden (Stufe 3)

### 0.34.0: Markt (Wirtschaft, Stufe 2), Grafik, ohne Space Age

User: „gib item gamble das update was es verdient und gib dem eine schönere seite im mod portal“, Inhalt frei gewählt.

- `scripts/market.lua`: `storage.market[force] = {supply, demand, until_tick}`. Preisfaktor `floor + (1 - floor) × e^(-level)`, bezahlt wird das Integral (Aufteilen bringt nichts), Markttiefe `4 × (1000 + 100 × Techs)` Werteinheiten, Halbwertszeit 10 min. Einstellungen `item-gamble-market-floor` (0,5) und `item-gamble-demand-bonus` (0,5, höchstens 1, damit Weiterverkauf von Gewinnen nie lohnt)
- Nachfrage: 5 Items je Force für 15 min, davon möglichst 3, die schon produziert wurden. Zeile „Gefragt“ im Fenster, Klick legt alle davon in den Wechsel-Slot (`gamble.exchange_all`). Rückgängig nimmt auch den Preisdruck zurück (`data.undo_sale`)
- Gemessen: 50.000 Eisenplatten auf einmal bei voller Forschung → Preis danach 77 %, im Schnitt 87 %. Gewinne zum gefragten Kurs weiterverkaufen: 0,36 Coins pro Coin
- Aufträge und Nachfrage nur noch für hergestellte Waren (`raw` in contracts.lua, kein Grundwert)
- Gewinnfeld blinkt (`storage.flashes`), Jackpot-Meldung golden, feste Breite für Einwechseln-Knopf und Preis
- Grafik: `tools/graphics/coins.py` (Blender, auf dem Render-PC) + `tools/make_icons.py <Ordner>` (PIL) → Technologie, Auftragskiste, Ecksymbol Glück, Vorschaubild
- `space-age` nur noch optional (`?`), headless mit und ohne getestet, dazu Update von einem 0.33.1-Stand und alle Fensterzustände auf Deutsch und Englisch im grafischen Client
- Portalseite (Text + 5 Bilder): `../release-2.1/portal-item-gamble/`. Auf dem Portal lag bis dahin 0.30.0 ohne Text und Bilder

### Arbeitsweise Cloud vs. lokal

- In der Cloud gibt es kein Factorio. Der Push erreicht den lokalen Mod-Ordner (Junction) nur nach `git pull`, danach Factorio komplett neu starten (neue Einstellungen!) und `/gamble-recalc`
- Tags lassen sich aus der Cloud nicht pushen (Proxy): `v0.11.1` liegt auf GitHub, `v0.11.2` bis `v0.13.2` nur lokal in der Cloud. Lokal nachziehen: `git tag v0.11.2 3f3776e`, `v0.12.0 67f411a`, `v0.13.0 2d90df2`, `v0.13.1 7bce615`, `v0.13.2 db826a5`, dann `git push --tags`
- Weitere Wünsche des Users zuletzt: Gewinn-Bereich größer, mehrere Drehs auf einmal (erledigt); Feedback zum 0.11.0-Fensterlayout steht weiter aus
