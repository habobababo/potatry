# Potatry modden

Alle Spielinhalte sind Daten. Ein Mod ist ein Ordner mit einer `mod.json`:

```
user://mods/
  mein_mod/
    mod.json
    (optional) weitere .json-Dateien, inhalt.pck
```

`user://` ist unter Windows `%APPDATA%\Godot\app_userdata\Potatry\`, unter Linux
`~/.local/share/godot/app_userdata/Potatry/`. Im Hauptmenü öffnet „Mod-Ordner öffnen“ den Ordner.
Mods im Spielordner `res://mods/` werden ebenfalls geladen (Beispiel: `mods/beispiel_mod`).

## mod.json

```json
{
  "id": "mein_mod",
  "name": "Mein Mod",
  "version": "1",
  "enabled": true,
  "files": ["mehr_rezepte.json"],
  "pack": "inhalt.pck",
  "materials": [ ... ],
  "machines": { ... },
  "recipes": [ ... ],
  "weapons": { ... },
  "mobs": { ... },
  "extra_unlocks": ["meine_maschine"]
}
```

* **materials** – `key`, `name`, `kind` (`pulver`, `fluessig`, `fest`), `color` (Hex, mit Alpha möglich),
  `density` (schwerere Pulver sinken in leichteren Flüssigkeiten), `hardness` (0 = unabbaubar,
  höher = langsamer abzubauen), `level` (nötige Spitzhacke: 0 Holz, 1 Eisen, 2 Stahl oder Mana, 3 nur Mana),
  `pass` (gewachsen durchlaufbar wie Bäume), `rock` (Felsmuster). Gleicher `key` wie ein vorhandenes Material = überschreiben.
  Höchstens 127 Materialien insgesamt.
* **machines** – neuer Key = neue Maschine, vorhandener Key = Werte überschreiben.
  `behavior` muss eines der eingebauten Verhalten sein: `band`, `aufzug`, `sieb` (mit `sieve` und `side`), `trichter`, `verteiler`, `werfer`,
  `prozessor`, `bohrer`, `lager`, `ziel`. Dazu `w`/`h` (Zellen), `cost`, optional `buffer`, `fuel`, `fuel_ops`, `depth`, `desc`.
* **materials** zusätzlich: `food` (heilt so viel beim Essen), `icon` (eigenes Bild, Pfad im Mod-Ordner).
* **machines** zusätzlich: `line` (`"h"` = als waagrechte Linie ziehen, `"hv"` = auch senkrecht), dann gelten
  `cost` je `cost_cells` Zellen und `max_len`; Bänder haben `speed` (Zellen/Tick, Grundtempo vor der Forschung), Mauern `material`.
  Verhalten außerdem: `wand`, `tuer`, `bett`, `werkbank`.
* **weapons** – `name`, `kind` (`nah` oder `schuss`), `damage`, `cooldown` (s), `tier` (ab welcher Stufe
  herstellbar), `cost`, `color`, `icon`, `desc`. Nahkampf: `range`. Schuss: `ammo` (Material), `speed`, `pellets`,
  `spread` (Grad), `gravity`, `blast` (Explosionsradius).
* **mobs** – Gegner für die Nacht: `name`, `hp`, `size`, `speed`, `jump`, `damage`, `color`, `drop`
  (Material → Anzahl), `weight` (Häufigkeit), `from_night`.
* **day** – `{"length_sec": 600, "night_from": 0.62, "night_to": 0.96, "start": 0.04}` (0 = 6 Uhr morgens).
* **start_weapons** – Waffen, die jeder Spieler am Anfang hat.
* **recipes** – `machine`, `in`, `out`, `time` (Ticks, 60 = 1 s). Prozessor-Maschinen nehmen
  automatisch alles an, was in einem ihrer Rezepte (oder als Brennstoff) vorkommt.
* **tech** – Forschungen: `name`, `desc`, `branch` (Spalte), `tier` (nötige Mutterpotato-Stufe), `need` (Forschungen davor),
  `cost`, `icon` (`k:`Maschine, `w:`Waffe, `m:`Material, `t:`Spitzhacke), `unlock` (Maschinen), `effect`. Wirkungen mit `mal_` werden
  multipliziert, mit `plus_` addiert, z. B. `mal_band`, `mal_tempo_<maschine>`, `frei_<maschine>` (ohne Brennstoff), `plus_leben`.
  Spalten: **tech_branches** (`name`, `color`).
* **weapons** zusätzlich: `fx` (`feuer`, `glanz`, `staub`) und `kick` (Rückstoß).
* **charaktere** – spielbare Figuren: `name`, `text`, `bild` (Grafik `grafik/figur_<bild>_normal|zu|au|glanz.png`),
  `wurzel` (Farbe der Wurzelbeine), `perk` mit `art` (eingebaut: `entladung`, `naehrend`, `wurzelgriff`, `schaelschuss`,
  `panzer`) und den Zahlen dazu (siehe `data/charaktere.json`). Gleicher Key = Werte überschreiben. **start_figur** = Vorgabe.
* **materials** fürs Aussehen: `tex` (Muster: `erde`, `sand`, `fels`, `erz`, `holz`, `laub`, `kristall`, `kohle`, `mauer`,
  `basalt`, `grundgestein`, `knolle`, `metall`, `fluessig`, `gras`, `glatt`), `grund` (Grundfarbe des Gesteins, `color` wird
  dann zur Farbe der Einschlüsse, z. B. bei Erzen), `glow` (0–1, leuchtet im Dunkeln),
  `runen` (`true`: leuchtende Zeichen im Gestein, nur mit `tex` `basalt`).
* **fundorte** – fürs Lexikon: Material-Key → Liste von Sätzen, wo man es findet (siehe `data/fundorte.json`). Rezepte, Siebfunde und
  Baukosten zeigt das Lexikon von selbst.
* **quests** – Haupt- und Nebenquests (Welten ab 1.0), Aufbau und alle Zielarten stehen oben in `data/quests.json`. Neuer Key = neue
  Quest, vorhandener Key = ersetzen. Bei der Mutterpotato zählen Lieferungen nur, wenn eine offene Quest (`liefere`, `stufe`)
  oder die Forschung sie verlangt oder die laufende Stufe sie noch braucht, alles andere kommt nur in ihren Vorrat. `frei` = Maschinen, die in
  Welten ab Regelwerk 7 erst mit dieser Quest baubar werden, `text_gemuetlich` = Text in gemütlichen Welten.
* **extra_unlocks** – Maschinen, die von Anfang an baubar sind.
* **tools** – Spitzhacken (siehe `data/tools.json`), `regeln` = erst ab diesem Regelwerk, `cost6` = billigere Wahl mit Beute vom Boss (ab Regelwerk 6). **Bosse** stehen in `data/mobs.json` (`boss`), ihre Angriffe in `scripts/bosse.gd`. **chests** – Inhalt und Wächter der Truhen je Tiefe, **start_range** – Wurzellänge am Anfang.
* **evolution** – Stufen der Kartoffel: `name`, `need` (gefressene Wildknollen insgesamt), `kann`, `text` (Meldung). Feste Reihenfolge: Knolle, Füßchen, Wurzelarme.
* **Stufen, Mana, Fähigkeiten, Truhenbeute und Tränke** stehen in `data/held.json` (Aufbau oben in der Datei). Sie lassen sich
  noch nicht per Mod ändern. Tränke sind Materialien mit `trank` in `data/materials.json`, Truhenwaffen haben `truhe` in `data/weapons.json`.
* **start_inventory**, **start_unlocked**, **tiers** – ersetzen den Fortschritt komplett (wie `data/progress.json`).
  Eine Stufe hat `goal` (Summen, Welten bis 0.9) sowie `menge` (Summen je Stufe, fehlt sie, zählen die Zahlen aus `appetit`) und `appetit` (Teile pro Minute fürs Weiterfüttern) für Welten ab 0.10. `ab11` überschreibt
  einzelne Werte für Welten ab 0.11, dort auch `gleiten`. **start_unlocked_ab11** – zusätzliche Maschinen von Anfang an.
* **machines** zusätzlich: `gruppe` – Abschnitt im Inventar (`Fördern`, `Verarbeiten`, `Abbau`, `Haus`, `Antrieb`), `regeln` (erst ab diesem
  Regelwerk, 4 = Welten ab 0.11, 5 = ab 1.0), `kraft` (so viel Antrieb nutzt sie), `liefert` und `reichweite` (Räder, Kessel),
  `braucht` (läuft nur mit Antrieb),
  `tiefste` (Bohrer nimmt die tiefste statt der ersten Ader), `mal_ader` (Vielfaches der Aderleistung),
  `strom` (so viel Strom macht ein Generator bei vollem Antrieb). Stufen der Mutterpotato können `regeln`, `fernbau` und `siegel` haben.
  `filter` macht aus einem Band ein Filterband, `gewachsen` aus einer Mauer gewachsenen Boden (Erdblock).
  Neue Arten: `setzling`, `faeller`, `windrad`, `wasserrad`.
* **pack** – eine Godot-`.pck`, die per `ProjectSettings.load_resource_pack` geladen wird
  (für eigene Grafiken/Klänge/Skripte).

Mods werden alphabetisch nach Ordnername geladen; spätere überschreiben frühere.

## Mehrspieler

Beim Beitritt wird die Mod-Liste (`id@version`) verglichen. Unterschiede → der Beitritt wird abgelehnt.
Spielstände speichern Materialien per Key, darum überleben sie das Hinzufügen/Entfernen von Mods
(unbekannte Materialien werden zu Leere).

## Steam Workshop (geplant)

Der Ordneraufbau entspricht schon dem, was ein Workshop-Eintrag später liefert: ein Ordner pro Mod
mit `mod.json`. Geplant ist, abonnierte Workshop-Ordner zusätzlich zu `user://mods/` einzulesen
und eine Hochlade-Funktion im Menü. Bis dahin: Ordner per Hand kopieren.
