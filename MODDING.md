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
  "extra_unlocks": ["meine_maschine"]
}
```

* **materials** – `key`, `name`, `kind` (`pulver`, `fluessig`, `fest`), `color` (Hex, mit Alpha möglich),
  `density` (schwerere Pulver sinken in leichteren Flüssigkeiten), `hardness` (0 = unabbaubar,
  höher = langsamer zu saugen). Gleicher `key` wie ein vorhandenes Material = überschreiben.
  Höchstens 127 Materialien insgesamt.
* **machines** – neuer Key = neue Maschine, vorhandener Key = Werte überschreiben.
  `behavior` muss eines der eingebauten Verhalten sein: `band`, `trichter`, `verteiler`, `werfer`,
  `prozessor`, `bohrer`, `ziel`. Dazu `w`/`h` (Zellen), `cost`, optional `buffer`, `fuel`, `fuel_ops`, `depth`, `desc`.
* **recipes** – `machine`, `in`, `out`, `time` (Ticks, 60 = 1 s). Prozessor-Maschinen nehmen
  automatisch alles an, was in einem ihrer Rezepte (oder als Brennstoff) vorkommt.
* **extra_unlocks** – Maschinen, die von Anfang an baubar sind.
* **start_inventory**, **start_unlocked**, **tiers** – ersetzen den Fortschritt komplett (wie `data/progress.json`).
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
