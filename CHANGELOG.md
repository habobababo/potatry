# Changelog

## 0.3.0 – 17.12.2026

* **Förderbänder neu:** Bänder tragen ihr Material jetzt selbst und geben es am Ende direkt an die nächste
  Maschine oder das nächste Band weiter (vorher blieb vieles liegen, und Trichter direkt auf einem Band gaben
  gar nichts ab). Doppelter Durchsatz (60 Teile/s), wer draufsteht, fährt mit.
* **Linien bauen:** Band und Mauer klicken und ziehen. Anfang **und** Ende eines neuen Bands rasten an
  Bandenden in der Nähe ein (grüner Rahmen, „rastet ein ✓“) und übernehmen deren Laufrichtung – so entsteht eine
  durchgehende Strecke. Frei gezogen läuft das Band in Zugrichtung, R kehrt sie um. Ein Klick in den Boden setzt
  das Band auf den Boden; die Vorschau zeigt Länge, Kosten und wo ein Hindernis die Linie abschneidet.
* **Bauleiste** nur noch mit Icons (Taste klein in der Ecke, Name und Kosten im Tooltip).
* **Tag/Nacht:** 10-Minuten-Tag mit Dämmerung, Nachtlicht um die Spieler, Uhr oben in der Mitte.
* **Tomaten** greifen nachts an (Kirsch-, normale und Fleischtomaten), faulen bei Sonnenaufgang weg.
* **Leben, Tod und Essen:** 100 Leben, Erholung, Ofenkartoffeln und Tomaten heilen (H).
* **Haus + Bett:** Mauer, Tür und Bett. Das Bett braucht einen geschlossenen Raum; Löcher werden markiert.
  Schlafen alle, ist die Nacht vorbei. Das Bett ist der Startpunkt nach dem Tod.
* **Waffen + Werkbank (C):** Spaten, Steinschleuder, Kohleflinte, Glassplitterwerfer, Ofenkartoffel-Mörser.
* **Icons** für alle Materialien, Maschinen und Waffen – im Inventar, in der Bauleiste, in Filtern und der Werkbank.
  Mods bekommen automatisch passende Icons oder geben mit `"icon"` ein eigenes Bild an.
* Neue Materialien: Mauer, Tomate, Ketchup. Neues Rezept im Stampfer: 2 Tomaten → Ketchup.
* **Auto-Update:** Das Hauptmenü meldet neue Versionen und installiert sie auf Wunsch (aus GitHub Releases,
  mit Prüfsumme und Rückfall auf die alte Version, falls ein Update nicht startet). Ab dieser Version nötig:
  einmal den Komplett-Download, danach kommen Updates von selbst.
* Spielstände aus 0.2 laden weiter (Bänder werden übernommen).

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
