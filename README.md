# Potatry

2D-Fabrikspiel im Fallsand: Du bist eine kleine Kartoffel mit Saugrohr und Rückendüse,
saugst Erde, Sand, Stein und Erze aus einer Pixelwelt und baust daraus Förderanlagen,
die die **Mutterknolle** füttern. Mit Freunden im Mehrspieler.

Engine: **Godot 4.8** (GDScript, Compatibility-Renderer).

## Steuerung

| Taste | Aktion |
|---|---|
| A / D | laufen |
| W / Leertaste | springen, in der Luft halten = Düse |
| Linksklick | saugen (Material ins Inventar) |
| Rechtsklick | ausgewähltes Material sprühen |
| Q / Shift + Mausrad | Sprühmaterial wechseln |
| 1–9 | Maschine wählen (Bauen) · 0 / Esc = zurück zum Sauger |
| R | drehen (Band/Bohrer-Richtung, Werfer-Winkel ±45°) · Strg + Rad = Werfer ±5° |
| Rechtsklick im Baumodus / X | Maschine abreißen (volle Rückerstattung) |
| E | Maschine unter der Maus einstellen |
| Mausrad | zoomen |
| F5 | speichern (Host) · Autosave alle 2 Minuten und beim Beenden |
| Tab | Spielerliste · F1 Hilfe · Esc Pause |

## Maschinen

* **Förderband** – schiebt alles obendrauf nach links/rechts, gibt direkt in angrenzende Maschinen ab.
* **Trichter** – sammelt von oben, gibt unten dosiert ab. Optionaler Filter (nimmt nur ein Material an).
* **Verteiler** – 3 Ausgänge (links / unten / rechts), je Ausgang:
  * Filter: *Alles*, ein bestimmtes Material oder *Rest* (alles, was keinen eigenen Ausgang hat)
  * Gewicht 0–9 (0 = aus)
  * Modus **Reihum** (Aufteilung nach Gewicht, z. B. 2:1:1) oder **Überlauf** (höchstes Gewicht zuerst, bei Stau zum nächsten)
* **Werfer** – schießt Material frei im Winkel 0–359° mit Kraft 1–24, Takt und Streuung einstellbar.
  Die Flugbahn wird beim Zielen und beim Darüberfahren angezeigt.
* **Schmelzofen** (Stufe 2) – braucht Kohle: Sand → Glas, Kupfererz → Kupfer, Wildknolle → Ofenkartoffel.
* **Bohrer** (Stufe 2) – bohrt selbstständig nach unten, gibt seitlich aus.
* **Knollenstampfer** (Stufe 3) – 2 Wildknollen + 1 Wasser → Stärke, Stein → Sand.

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

## Entwicklung

```
godot --path .                        # Editor/Spiel
tools/smoke.sh                        # Rauchtest headless: baut Anlage, misst Simulationszeit
godot --headless --path . -- --host   # Host ohne Fenster (Port 24570)
godot --path . -- --join=IP:PORT      # direkt beitreten
```

Aufbau:

| Datei | Inhalt |
|---|---|
| `scripts/defs.gd` | lädt `data/*.json` + Mods, Tastenbelegung |
| `scripts/world.gd` | Zellraster 1024×512, Fallsand-Simulation (aktive Chunks), Rendering, fliegende Teilchen |
| `scripts/worldgen.gd` | feste Karte + Vorkommen nach Seed |
| `scripts/machines.gd` | Maschinenlogik + Zeichnen |
| `scripts/game.gd` | Spielablauf, Netz-RPCs, Speichern/Laden |
| `scripts/net.gd` | ENet/UPnP/Steam-Verbindungsaufbau |
| `scripts/hud.gd`, `scripts/menu.gd` | Oberfläche |

Spielstände liegen unter `user://saves/` (Windows: `%APPDATA%\Godot\app_userdata\Potatry\saves`).
