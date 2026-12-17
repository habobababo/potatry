# Potatry

2D-Fabrikspiel im Fallsand: Du bist eine kleine Kartoffel mit Saugrohr und Rückendüse,
saugst Erde, Sand, Stein und Erze aus einer Pixelwelt und baust daraus Förderanlagen,
die die **Mutterknolle** füttern. Nachts kommen die Tomaten – bau dir ein Haus mit Bett.
Mit Freunden im Mehrspieler.

Engine: **Godot 4.8** (GDScript, Compatibility-Renderer).

## Steuerung

| Taste | Aktion |
|---|---|
| A / D | laufen |
| W / Leertaste | springen, in der Luft halten = Düse |
| Linksklick | saugen (Material ins Inventar) |
| Rechtsklick | ausgewähltes Material sprühen |
| Q / Shift + Mausrad | Sprühmaterial wechseln |
| 1–9 | Maschine wählen (Bauen), Shift + 1–9 = Nr. 10–18 · 0 / Esc = zurück zum Sauger |
| Klicken und ziehen | **Förderband** und **Mauer** als gerade Linie bauen |
| R | drehen (Band/Bohrer-Richtung, Werfer-Winkel ±45°) · Strg + Rad = Werfer ±5° |
| Rechtsklick im Baumodus / X | Maschine abreißen (volle Rückerstattung) |
| E | Maschine unter der Maus einstellen · am Bett: schlafen |
| F | Waffe ziehen, nochmal F = nächste Waffe · Linksklick = angreifen |
| C | Werkbank (Waffen herstellen) |
| H | essen (Ofenkartoffel +25, Tomate +10 Leben) |
| Mausrad | zoomen |
| F5 | speichern (Host) · Autosave alle 2 Minuten und beim Beenden |
| Tab | Spielerliste · F1 Hilfe · Esc Pause |

## Maschinen

* **Förderband** – wird als Linie gezogen (bis 240 Zellen, 1 Stein je 2 Zellen). Alles, was draufliegt oder
  draufgeworfen wird, fährt bis ans Ende (60 Teile/s) und geht dort direkt in die nächste Maschine oder das
  nächste Band; ohne Abnehmer fällt es herunter. Anfang und Ende eines neuen Bands rasten an Bandenden in der
  Nähe ein (grüner Rahmen) und übernehmen deren Laufrichtung. Frei gezogen läuft es in Zugrichtung, R kehrt um.
  Ein Klick in den Boden setzt es auf den Boden. Wer draufsteht, fährt mit.
* **Mauer** – als Linie gezogen, waagrecht oder senkrecht, 2 Zellen dick; füllt nur freie Zellen.
* **Tür** – Spieler gehen durch, Tomaten und Sand nicht.
* **Bett** – muss in einem geschlossenen Raum stehen (siehe unten).
* **Trichter** – sammelt von oben, gibt unten dosiert ab – auch direkt auf ein Band darunter. Optionaler Filter.
* **Verteiler** – 3 Ausgänge (links / unten / rechts), je Ausgang:
  * Filter: *Alles*, ein bestimmtes Material oder *Rest* (alles, was keinen eigenen Ausgang hat)
  * Gewicht 0–9 (0 = aus)
  * Modus **Reihum** (Aufteilung nach Gewicht, z. B. 2:1:1) oder **Überlauf** (höchstes Gewicht zuerst, bei Stau zum nächsten)
* **Werfer** – schießt Material frei im Winkel 0–359° mit Kraft 1–24, Takt und Streuung einstellbar.
  Die Flugbahn wird beim Zielen und beim Darüberfahren angezeigt.
* **Schmelzofen** (Stufe 2) – braucht Kohle: Sand → Glas, Kupfererz → Kupfer, Wildknolle → Ofenkartoffel.
* **Bohrer** (Stufe 2) – bohrt selbstständig nach unten, gibt seitlich aus.
* **Knollenstampfer** (Stufe 3) – 2 Wildknollen + 1 Wasser → Stärke, Stein → Sand, 2 Tomaten → Ketchup.

## Tag, Nacht und Tomaten

Ein Tag dauert 10 Minuten (06:00 bis 06:00), davon gut 3 Minuten Nacht. Nachts kommen Tomaten an der Oberfläche
und hüpfen auf die Spieler zu: **Kirschtomaten** (klein, schnell), **Tomaten** und ab der 2. Nacht
**Fleischtomaten** (groß, zäh). Bei Sonnenaufgang faulen sie weg. Geplatzte Tomaten lassen Tomaten (essbar) und
Ketchup fallen.

* **Leben:** 100. Nach 6 Sekunden ohne Treffer kommt es langsam zurück, Essen (H) heilt sofort.
  Wer stirbt, wacht am eigenen Bett (sonst am Start) wieder auf; ein Viertel des Inventars bleibt an der Stelle liegen.
* **Haus + Bett:** Das Bett muss in einem geschlossenen Raum stehen – Wände, Dach und Boden aus irgendetwas Festem
  (Mauer, Gelände, Maschinen, Türen), Innenraum bis etwa 7000 Zellen. Eine Höhle zählt auch. Ist der Raum offen,
  zeigt ein rotes Kreuz, wo das Loch ist. Tomaten springen gut 13 Zellen hoch – höhere Wände halten sie draußen.
* **Schlafen:** E am Bett setzt den Startpunkt. Ab der Dämmerung kann man schlafen; schlafen **alle** Spieler,
  ist die Nacht vorbei, die Tomaten sind weg und alle haben volles Leben. A/D/W = aufstehen.
* **Waffen** (Werkbank, C): Spaten (Nahkampf, hat jeder), Steinschleuder (Munition Stein), Kohleflinte (Stufe 2,
  6 Kohlebrocken), Glassplitterwerfer (Stufe 2, Schnellfeuer), Ofenkartoffel-Mörser (Stufe 3, platzt und lockert
  Gelände). Verschossene Steine bleiben teils liegen und lassen sich wieder aufsaugen.

## Icons

Alle Icons (Materialien, Maschinen, Waffen) werden beim Start als Pixelgrafik erzeugt (`scripts/icons.gd`),
auch für Mod-Materialien. Als PNG exportieren: `godot --headless --path . -- --export-icons=icons`
(liegt schon in `icons/`, `_uebersicht.png` zeigt alle auf einen Blick).

## Die Karte

Die Karte ist **fest** – Oberfläche, See (links), Wüste (rechts), Höhlengänge und Lavakammern
sehen in jeder Welt gleich aus. Der **Seed** bestimmt nur, **wo** die Vorkommen liegen
(Wildknollen, Kohle, Kupfererz, Sand- und Wassertaschen). Je ein Knollen- und Kohlevorkommen
liegt garantiert in Startnähe.

## Mehrspieler

Der Host simuliert die Welt, alle anderen schicken nur ihre Eingaben. Bis zu 8 Spieler.

* **IP / P2P (ENet):** „Hosten (IP)“, Port Standard 24570/UDP. Mit „Port per UPnP freigeben“
  versucht das Spiel die Freigabe am Router selbst. Mitspieler tragen `IP:Port` bei „Beitreten“ ein.
* **Steam:** Steam muss laufen, eine Portfreigabe ist nicht nötig. Hosten: „Mehrspieler“ → „Spiel hosten“ → Steam,
  dann im Spiel mit Esc Freunde einladen oder den Lobby-Code kopieren. Beitreten: „Mehrspieler“ → „Spiel beitreten“;
  dort stehen Freunde, die gerade hosten. Alle müssen Potatry schon geöffnet haben.
  Bis es eine eigene Steam-App gibt, läuft das über Valves Test-App 480 – Steam zeigt deshalb „Spacewar“ an.
  Eigene App-ID: `STEAM_APP_ID` in `scripts/net.gd`.
* Beim Weitergeben gehören die DLL-/SO-Dateien neben der Programmdatei dazu, sonst fehlt Steam.
* Host und Mitspieler müssen dieselbe Version und dieselben Mods haben (wird beim Beitritt geprüft).

## Mods

Siehe [MODDING.md](MODDING.md). Kurz: Ordner mit `mod.json` nach `user://mods/` legen
(Menü → „Mod-Ordner öffnen“). Materialien, Maschinen, Rezepte und Stufen sind reine JSON-Daten.
Steam-Workshop-Anbindung ist vorbereitet (gleicher Ordneraufbau), aber noch nicht eingebaut.

## Updates

Das Spiel sucht beim Start im Hauptmenü nach einer neuen Version (abschaltbar unter Optionen) und fragt,
ob es sie installieren soll. Updates kommen aus den GitHub-Releases von `habobababo/potatry`
(`REPO` in `scripts/updater.gd`; das Repo muss öffentlich sein – Code kann privat bleiben, dann ein eigenes
öffentliches Repo nur für Releases eintragen).

* Ein Update ist nur das Inhaltspaket (`.pck`, wenige hundert KB). Es landet in `user://updates/` und wird beim
  Start über die mitgelieferte Version gelegt; die Prüfsumme (SHA-256) wird vorher kontrolliert.
* Startet das Spiel mit einem Update zweimal nicht bis ins Menü, nimmt es wieder die mitgelieferte Version.
  `-- --no-update` startet immer ohne Update.
* Neue Godot-Version (z. B. 4.8 → 4.9) = neuer Komplett-Download; das Spiel zeigt dann den Link zur Release-Seite.

**Release veröffentlichen:**

1. Version in `scripts/defs.gd` (`VERSION`) und `project.godot` (`config/version`) erhöhen.
2. Abschnitt `## <Version> – <Datum>` in `CHANGELOG.md` schreiben (wird der Update-Text im Spiel).
3. Committen und pushen, dann `tools/release.sh` (Probelauf ohne Hochladen: `tools/release.sh --dry-run`).

Das Skript baut Linux + Windows, das Inhaltspaket und `latest.json` und legt mit `gh` das Release `v<Version>` an.
Braucht die Godot-Export-Vorlagen der passenden Version.

## Entwicklung

```
godot --path .                        # Editor/Spiel
tools/smoke.sh                        # Rauchtest headless: baut Anlage, misst Simulationszeit
tools/featuretest.sh                  # Funktionstest: Bandkette, Haus, Nacht, Tomaten, Waffen, Schlafen, Speichern
godot --headless --path . -- --host   # Host ohne Fenster (Port 24570)
godot --path . -- --join=IP:PORT      # direkt beitreten
```

Aufbau:

| Datei | Inhalt |
|---|---|
| `scripts/updater.gd` | Auto-Update über GitHub Releases (erstes Autoload) |
| `scripts/defs.gd` | lädt `data/*.json` + Mods, Tastenbelegung |
| `scripts/world.gd` | Zellraster 1024×512, Fallsand-Simulation (aktive Chunks), Rendering, fliegende Teilchen |
| `scripts/worldgen.gd` | feste Karte + Vorkommen nach Seed |
| `scripts/machines.gd` | Maschinenlogik (Bänder, Linienbau) + Zeichnen |
| `scripts/mobs.gd` | Tomaten, Geschosse, Effekte |
| `scripts/icons.gd` | erzeugt alle Icons |
| `scripts/game.gd` | Spielablauf, Tag/Nacht, Leben, Haus-Prüfung, Netz-RPCs, Speichern/Laden |
| `scripts/net.gd` | ENet/UPnP/Steam-Verbindungsaufbau |
| `scripts/hud.gd`, `scripts/menu.gd` | Oberfläche |

Spielstände liegen unter `user://saves/` (Windows: `%APPDATA%\Godot\app_userdata\Potatry\saves`).
