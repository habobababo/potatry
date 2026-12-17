# Changelog

## 0.2.0 – 17.12.2026

* Steam-Mehrspieler: Das GodotSteam-Plugin (4.24) wird jetzt mitgeliefert – vorher fehlte es, Steam war deshalb immer „nicht aktiv“.
* Freunde im Pausenmenü einladen, Einladungen im Hauptmenü annehmen, hostende Freunde in der Beitreten-Liste, Lobby-Code.
* Verständliche Meldung, wenn Steam nicht läuft, und „Steam erneut prüfen“ ohne Neustart.
* Verbindungsversuche brechen nach 20 Sekunden mit einer Meldung ab.
* Neues Startmenü: Einzelspieler, Mehrspieler (hosten / beitreten), Mods, Optionen (Name, Vollbild).
* Zielanzeige sitzt wieder am rechten Rand.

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
