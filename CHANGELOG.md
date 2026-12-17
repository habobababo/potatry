# Changelog

## 0.1.0 – 17.12.2026

Erste spielbare Fassung.

* Fallsand-Welt 1024×512 Zellen: Pulver, Flüssigkeiten, Lava + Wasser → Stein; Simulation nur in aktiven Chunks.
* Feste Karte (See, Wüste, Höhlen, Lavakammern), Vorkommen nach Seed an zufälligen Stellen.
* Spieler-Kartoffel mit Saugrohr, Sprühen, Sprung + Düse, Schwimmen.
* Maschinen: Förderband, Trichter (Filter), Verteiler (3 Ausgänge, Filter/Rest, Gewicht, Reihum/Überlauf),
  Werfer (freier Winkel 0–359°, Kraft, Takt, Streuung, Flugbahnvorschau), Schmelzofen, Bohrer, Knollenstampfer.
* Mutterknolle mit 3 Stufen, die Maschinen freischalten.
* Mehrspieler: Host-Autorität, ENet direkt per IP mit UPnP, Steam über GodotSteam (ungetestet, Plugin nötig).
* Speichern/Laden, Autosave; Mods als JSON (`user://mods`), Mod-Abgleich beim Beitritt.
