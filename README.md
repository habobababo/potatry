# Potatry

2D-Fabrikspiel im Fallsand: Du bist eine Kartoffel, die durch Mana erwacht ist. Mit Wurzeln als Armen hangelst
du dich durch einen riesigen, hohlen Fels, baust Rohstoffe ab und fütterst mit Förderanlagen die **Mutterpotato**.
Truhen in den Höhlen werden von Fauligen bewacht, nachts kommen die Tomaten. Mit Freunden im Mehrspieler.

Engine: **Godot 4.8** (GDScript, Compatibility-Renderer).

## Steuerung

| Taste | Aktion |
|---|---|
| Umschalt + A / D | einrollen und losrollen (neue Welten) |
| A / D | laufen, am Seil schwingen |
| Leertaste | springen · an Wurzeln hängend: loslassen mit Schwung · ab Stufe 3 in der Luft halten = schweben |
| Linksklick | mit der Spitzhacke abbauen; das Material bleibt lose liegen (gefällte Bäume kommen ins Inventar) |
| E halten | loses Material an der Maus aufsammeln |
| Rechtsklick | Wurzel an Wand oder Decke schießen (bis zu 3) · auf einen Griff klicken löst ihn |
| W / S | an den Wurzeln hochziehen / nachlassen · S auf einem Förderband = durchfallen |
| G halten | ausgewähltes Material ausschütten |
| Q / Shift + Mausrad | Material wechseln |
| Tab | Buch auf und zu, beginnt mit Bauen: Material, Maschinen, Waffen und Werkzeuge auf die Leiste ziehen (oder anklicken und 1–9 drücken) · Rechtsklick leert einen Platz |
| 1–9 | Platz der Leiste benutzen (neue Bauteile landen von selbst darauf) · 0 / Esc = zurück zur Spitzhacke |
| Strg + 1–9 / ^ | Reiter der Leiste wählen / zum nächsten belegten Reiter |
| L | Bauraster ein und aus, dabei schrumpft das HUD |
| Klicken und ziehen | **Förderband**, **Aufzug** und **Mauer** als Linie bauen |
| Mittelklick | Pipette: Maschine unter der Maus samt Einstellungen zum Bauen wählen |
| V / B | Einstellungen einer Maschine merken / auf gleiche übertragen (B halten und darüberfahren) |
| R | drehen (Richtung, Werfer-Winkel ±45°), beim Einfügen spiegeln · Strg + Rad = Werfer ±5° |
| X | Bearbeiten: Ausschneiden, Kopieren, Einfügen, Abreißen (1–4 schaltet um; anklicken oder Rahmen ziehen) · Entf = Abriss |
| Strg + Z / Strg + Y | rückgängig / wiederholen |
| Strg + X / C / V | ausschneiden / kopieren / einfügen |
| J | Quests (Welten ab 1.0) |
| T | Forschung (Tech-Tree) |
| K | Lexikon: Fundorte, Rezepte und Verwendung · im Inventar über einem Eintrag gleich dessen Seite |
| M | Karte · Mausrad vergrößert, Ziehen verschiebt |
| E | Maschine unter der Maus einstellen · Truhe öffnen · am Bett: schlafen |
| F | Waffe ziehen, nochmal F = nächste Waffe · Linksklick = angreifen |
| Rechtsklick auf eine Werkbank | öffnet sie: Spitzhacken und Waffen bauen (E geht auch) |
| H | essen (Ofenkartoffel +25, Tomate +10 Leben) |
| Mausrad | zoomen |
| F5 | speichern (Host) · Autosave alle 2 Minuten und beim Beenden |
| Alt halten | Fabrikansicht: Durchsatz, Auslastung, Bilanz und Engpass |
| P halten | Spielerliste · F1 Hilfe · Esc Pause |

### Gamepad / Steam Deck

| Knopf | Aktion |
|---|---|
| linker Stick · A | laufen, an Wurzeln hoch und runter · springen, loslassen, schweben |
| rechter Stick (oder Trackpad) | zielen; beim Bauen wandert das Fadenkreuz |
| RT / LT | abbauen, bauen, angreifen, ausschütten / Wurzel schießen |
| LB / RB | Leiste durchblättern |
| Y | Baumenü: LB/RB Platz wählen, A belegen (ersetzt), X leeren, B schließen |
| X | halten: loses Material aufsammeln · benutzen: Truhe, Werkbank, Bett, Maschine einstellen · beim Bearbeiten: nächster Modus |
| B | Spitzhacke / Fenster schließen · halten = einrollen und losrollen |
| Steuerkreuz | links drehen, ohne Werkzeug Fabrikansicht · rechts essen · hoch/runter zoomen |
| L3 / R3 | rückgängig / Maschine nachbauen |
| Ansicht / Menü | Buch öffnen und blättern / Pause |

In Steam als Controller-Layout die Vorlage „Gamepad“ wählen.

## Maschinen

* **Förderband** – wird als Linie gezogen (bis 240 Zellen, 1 Holz je 4 Zellen). Alles, was draufliegt oder
  draufgeworfen wird, fährt bis ans Ende (30 Teile/s, erforscht bis 120) und geht dort direkt in die nächste Maschine oder das
  nächste Band; ohne Abnehmer fällt es herunter. Anfang und Ende eines neuen Bands rasten an Bandenden in der
  Nähe ein (grüner Rahmen) und übernehmen deren Laufrichtung. Frei gezogen läuft es in Zugrichtung, R kehrt um.
  Ein Klick in den Boden setzt es auf den Boden. Spieler werden nicht
  befördert: Von oben steht man darauf, von unten springt man hindurch, mit S fällt man durch.
* **Filterband** – Förderband mit Klappe in der Mitte: bis zu drei Materialien fallen durch, der Rest fährt weiter (oder umgekehrt, E).
* **Aufzug** – senkrechtes Band nach oben. Nimmt an, was seitlich ankommt, schaufelt loses Material am Fuß selbst auf
  und gibt oben zur Seite ab (R wechselt die Seite).
* **Rüttelsieb** – Erde → Wildknollen, Stein, Kohle (unten) und Sand (seitlich). Auch Sand und Stein lassen sich sieben.
  Die Ausbeute steht im Einstellfenster (E) und in `data/machines.json`.
* **Mauer, Erdblock** – als Linie gezogen, waagrecht oder senkrecht, in Blöcken von 4 × 4 Zellen; füllt nur freie Zellen.
* **Tür** – Spieler gehen durch, Tomaten und Sand nicht.
* **Bett** – muss in einem geschlossenen Raum stehen (siehe unten).
* **Trichter** – sammelt von oben, gibt unten dosiert ab – auch direkt auf ein Band darunter. Optionaler Filter.
* **Verteiler** – 3 Ausgänge (links / unten / rechts), je Ausgang:
  * Filter: *Alles*, ein bestimmtes Material oder *Rest* (alles, was keinen eigenen Ausgang hat)
  * Gewicht 0–9 (0 = aus)
  * Modus **Reihum** (Aufteilung nach Gewicht, z. B. 2:1:1) oder **Überlauf** (höchstes Gewicht zuerst, bei Stau zum nächsten)
* **Werfer** – schießt Material frei im Winkel 0–359° mit Kraft 1–24, Takt und Streuung einstellbar.
  Die Flugbahn wird beim Zielen und beim Darüberfahren angezeigt.
* **Lagertruhe** – fasst 3000 Teile, nimmt Material von oben und von Bändern an. E: Truhe und Tasche nebeneinander, Ziehen
  oder Umschalt + Klick = alles von einem Material, Klick = 100. „Ein- und Ausgabe“: was
  hineindarf (alles, ein Material oder nichts) und was seitlich herauskommt. Pfeile an der Truhe zeigen die Eingänge.
* **Schmelzofen** (Stufe 2) – braucht Kohle: Erze → Metall, Sand → Glas, Wildknolle → Ofenkartoffel, Holz → Kohle.
* **Bohrer** (Stufe 2) – bohrt selbstständig nach unten, gibt seitlich aus. Über einer tiefen Ader liefert er ohne Ende
  150 Teile pro Minute (Welten ab 0.10).
* **Setzling, Fäller** (ab 0.11) – Baumfarm: Der Fäller erntet Bäume bis 28 Zellen zu jeder Seite, sie wachsen nach.
* **Windrad, Wasserrad** (ab 0.11) – Antrieb: versorgte Maschinen (`kraft`) laufen bis doppelt so schnell.
* **Gießerei** (Stufe 3, ab 0.11) – 2 Eisen → Eisenplatte, Eisenplatte + Kupfer → Zahnrad. Braucht Kohle.
* **Pumpe, Rohr** (Stufe 3, ab 0.11) – Flüssigkeit von unten in alles, was die Rohre berühren. Ab 150 Zellen endlos.
* **Dampfkessel** (Stufe 4, ab 0.11) – 2 Wasser + Kohle oder Ketchup → starker Antrieb, aus 4 Kohle bleibt 1 Asche.
* **Dampfhammer** (Stufe 4, ab 0.11) – 2 Eisenerz → Eisenplatte + Schlacke, 3 Eisen → 2 Platten. Nur mit Antrieb.
* **Müllgrube** (ab 0.11) – vernichtet alles, was hineinkommt.
* **Generator, Strommast, Stromspeicher** (Stufe 5, ab 0.11) – 12 Antrieb → 12 Strom; ein Mast versorgt 48 Zellen
  ringsum und verbindet sich bis 95 Zellen weit.
* **Wickelmaschine, Lichtbogenofen** (Stufe 5, ab 0.11) – Spulen und Batterien; Schmelzen ohne Kohle, nur mit Antrieb.
* **Sensor, Schalter** (Stufe 5, ab 0.11) – schalten Funkfarben, auf die Maschinen hören.
* **Bahnhof, Bahnstütze** (Stufe 5, ab 0.11) – Schwebebahn, 300 Teile je Wagen, Stützen bis 150 Zellen auseinander.
* **Manaherd** (Stufe 6, ab 0.11) – 60 Antrieb ohne Brennstoff, steht über einer Manakristall-Ader bis 400 Zellen tief.
* **Basaltbohrer** (Stufe 6, ab 0.11) – 400 Zellen tief, zapft die tiefste Ader an, 600 pro Minute.
* **Teleport-Trichter** (Stufe 6, ab 0.11) – Sender und Empfänger derselben Farbe, nur der Sender braucht Antrieb.
* **Gewächshaus** (Stufe 6, ab 0.11) – 2 Wasser + Erde → 2 Tomaten, mit Asche → 4.
* **Raffinerie, Linsenschleifer** (Stufe 6, ab 0.11) – Ketchup + Stärke → 2 Treibstoff; 2 Glas + Manakristall →
  Manalinse. Nur mit Antrieb.
* **Startrampe** (letzte Stufe, ab 0.11) – baut eine Sonde, die Manakristalle und Gold holt. Braucht freien Himmel.
* **Rakete** (Stufe 7, ab 1.0) – bringt alle Spieler gemeinsam zu einem anderen Planeten, siehe unten.
* **Frachtrampe** (Stufe 7, ab 1.0) – schickt Material in eine andere Welt oder empfängt es dort. Braucht freien Himmel.
* **Heizung** (Stufe 7, ab 1.0) – hält auf Frostling 40 Zellen ringsum warm. Nur mit Antrieb.
* **Knollenstampfer** (Stufe 3) – 2 Wildknollen + 1 Wasser → Stärke, Stein → Sand, 2 Tomaten → Ketchup.

## Evolution

Neue Welten beginnen als Knolle, die nur rollt. Wildknollen fressen lässt alle gemeinsam wachsen: Füßchen (laufen,
springen) ab 400, Wurzelarme (graben, bauen) ab 1000 gefressenen Zellen. Werte in `data/progress.json` → `evolution`, Code in
`scripts/evolution.gd`. Welten bis 0.8 laden mit Regelwerk 1 (`evo` fehlt im Spielstand) und bleiben unverändert.
Zum Testen: `-- --host --stufe=0|1|2` (neue Welt beginnt auf dieser Stufe).

## Spitzhacken und Rohstoffe

| Spitzhacke | bricht | Kosten |
|---|---|---|
| Holz (von Anfang an) | Erde, Sand, Holz, Wildknollen, alles Lose | – |
| Eisen | Stein, Kohle, alle Erze, Manakristall | 8 Eisen, 20 Holz |
| Stahl (Welten ab 1.0) | Basalt, Panzerfels | 30 Eisenplatten, 12 Zahnräder, 30 Holz (oder 6 Hartwurz, 10 Platten) |
| Mana | Basalt, Runenfels, größere Stücke | 25 Manakristall, 10 Gold, 20 Eisen |

In Welten ab 1.0 trennen Panzerfels (etwa Zelle 322) und Runenfels (etwa 452) drei Schichten. Unterhalb haben Faulige mehr
Leben und Schaden und streifen auch ohne Truhe umher (`MAL_*` in `scripts/mobs.gd`, `GRENZEN` in `scripts/worldgen.gd`).

Bis zur Eisenspitzhacke kommt Eisen aus den Truhen in den Höhlen. Jede Truhe wird bewacht; erst wenn alle Wächter
besiegt sind, öffnet E sie. Besiegte Wächter kommen nicht wieder.

## Mutterpotato

| Stufe | schaltet frei |
|---|---|
| 1 Keimling | Schmelzofen, Bohrer, Wurzeln 60 Zellen |
| 2 Sprössling | Knollenstampfer, Wurzeln 78 Zellen |
| 3 Blüte | Schweben, Wurzeln 95 Zellen |
| 4 Mana-Erwachen | längeres Schweben, Wurzeln 125 Zellen |

Am Anfang reichen die Wurzeln 45 Zellen.

In Welten ab 0.10 (Regelwerk 3) zählt je Stufe eine **Menge** (`menge` in `data/progress.json`): So viel muss insgesamt auf
Bändern ankommen, das Tempo ist egal und der Fortschritt sinkt nie. Wer unter „Mehr“ die letzte Stufe weiterfüttert (`appetit` in
Teilen pro Minute), bekommt 25 % schnellere Maschinen. Ältere Welten sammeln wie bisher die Summen aus `goal`.
Welten ab 0.11 (Regelwerk 4) nehmen die Werte aus `ab11` der jeweiligen Stufe.

In Welten ab Regelwerk 7 schalten die Quests die Maschinen frei (`frei` in `data/quests.json`), nicht mehr die Stufen.

**Gemütlich** (beim Erstellen oder im Pausenmenü): nachts keine Tomaten, halbe Mengen bei Mutterpotato und Quests.

**Vorrat:** Alles, was hineinfließt, landet in ihrem Vorrat (10000 Teile, `buffer` in `data/machines.json`). E öffnet ihn wie
eine Lagertruhe, der Balken über ihr zeigt den Füllstand. Ist er voll, wird Weiteres vernichtet, damit die Bänder nicht stocken.

In Welten ab 1.0 (Regelwerk 5) zählt als Lieferung nur, was die laufende Stufe, eine offene Quest oder die laufende Forschung
braucht, und höchstens diese Menge (`will` in `scripts/fabrik.gd`), auch bei vollem Vorrat. Von Hand Eingelagertes zählt nicht.

## Quests

Welten ab 1.0: `data/quests.json`, geprüft vom Host in `scripts/quests.gd`. Der Stand gehört der ganzen Welt, Belohnungen
bekommen alle Spieler, die gerade da sind. Erreichtes zählt weiter, auch wenn man es wieder abreißt oder ausgibt.

## Planeten

In Welten ab 1.0 (Regelwerk 5) folgen nach der Startrampe die Stufen Sternenzeit und Sternenfracht. Die Rakete braucht
einmal 200 Platten, 60 Manalinsen und 40 Batterien, dazu je Reise 200 Treibstoff (der Rückflug ist frei).

| Planet | Besonderheit | Rohstoff |
|---|---|---|
| Schälmond | kaum Schwerkraft, kein Wind | Mondstaub: 3 + Manakristall → 3 Manalinsen |
| Frostling | Wasser gefriert, auch in Pumpen und Rohren; Heizung, Öfen, Kessel und Manaherd wärmen | Kälteeis: 1 + 3 Kupfer → 4 Spulen |

Es läuft immer nur die Welt, in der die Spieler sind. Versiegelte Werke ohne Zufuhr von außen liefern währenddessen weiter in
Truhen und Frachtrampen. Je Strecke und Material warten höchstens 4000 Teile.

## Tag, Nacht und Tomaten

Ein Tag dauert 10 Minuten (06:00 bis 06:00), davon gut 3 Minuten Nacht. Nachts kommen Tomaten an der Oberfläche
und hüpfen auf die Spieler zu: **Kirschtomaten** (klein, schnell), **Tomaten** und ab der 2. Nacht
**Fleischtomaten** (groß, zäh). Bei Sonnenaufgang faulen sie weg. Geplatzte Tomaten lassen Tomaten (essbar) und
Ketchup fallen.

* **Leben:** 100. Nach 6 Sekunden ohne Treffer kommt es langsam zurück, Essen (H) heilt sofort.
  Wer stirbt, wacht am eigenen Bett (sonst am Start) wieder auf und behält die ganze Tasche.
* **Haus + Bett:** Das Bett muss in einem geschlossenen Raum stehen – Wände, Dach und Boden aus irgendetwas Festem
  (Mauer, Gelände, Maschinen, Türen), Innenraum bis etwa 7000 Zellen. Eine Höhle zählt auch. Ist der Raum offen,
  zeigt ein rotes Kreuz, wo das Loch ist. Tomaten springen gut 13 Zellen hoch – höhere Wände halten sie draußen.
* **Schlafen:** E am Bett setzt den Startpunkt. Ab der Dämmerung kann man schlafen; schlafen **alle** Spieler,
  ist die Nacht vorbei, die Tomaten sind weg und alle haben volles Leben. A/D/W = aufstehen.
* **Waffen** (an der Werkbank): Spaten (Nahkampf, hat jeder), Erdschleuder (Munition Erde), Kohleflinte (Stufe 2,
  6 Kohlebrocken), Glassplitterwerfer (Stufe 2, Schnellfeuer), Ofenkartoffel-Mörser (Stufe 3, platzt und lockert
  Gelände). Verschossene Munition bleibt teils liegen und lässt sich wieder aufheben.

## Icons

Icons kommen aus den gerenderten Grafiken (`grafik/`). Für Mod-Inhalte ohne eigenes Bild zeichnet `scripts/icons.gd` eine Pixelgrafik. Als PNG exportieren: `godot --headless --path . -- --export-icons=icons`
(liegt schon in `icons/`, `_uebersicht.png` zeigt alle auf einen Blick).

## Die Karte

Die Karte ist **fest** und 3072 × 640 Zellen groß. Von links nach rechts liegen sechs Biome nebeneinander:
**Eisberg** (Eismeer mit Eisbergen, Gletscher, Tannen), **Bambuswald** (mit Bergsee), **Dschungel** (Urwaldriesen,
Lianen, Teiche), **Wiese** mit dem Start in der Mitte, **Savanne** (Akazien, Tafelberge) und **Wüste** (Dünen,
Sandstein, Kakteen, Oase). Darunter liegt überall massiver Fels mit Hallen in drei Schichten, Gängen, Eingängen
in jedem Biom, Wasser- und Lavabecken, Truhen und geschlossenen Basaltkammern. Das alles sieht in jeder Welt gleich aus.
Der **Seed** bestimmt, **wo** die Vorkommen liegen und was in den Truhen ist. Knollen liegen garantiert in Startnähe,
und jedes Biom hat ein Erz, das dort häufiger vorkommt. Welten aus 0.7 und älter behalten ihre alte, kleinere Karte.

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

## Figuren

Fünf Knollen stehen zur Wahl (Hauptmenü „Figur“ oder im Pausenmenü „Figur wechseln“, nicht mitten im Kampf).
Jede hat einen eigenen Vorteil gegen Tomaten und Faulige:

| Figur | Perk | Wirkung |
|---|---|---|
| Rissling | Manaentladung | Wirst du getroffen, stößt eine Manawelle Gegner in der Nähe weg und verletzt sie (alle 4 s). |
| Goldi | Nahrhaft | Jeder besiegte Gegner heilt dich und alle Mitspieler in der Nähe. |
| Wurzelbert | Wurzelgriff | Nahkampftreffer fesseln Gegner; gefesselte nehmen von allen 25 % mehr Schaden. |
| Schälbert | Schälschuss | Schüsse durchschlagen einen Gegner, jeder dritte Schuss kostet keine Munition. |
| Basalt | Basaltpanzer | 20 % weniger Schaden, nach 10 s ohne Treffer fängt ein Kristallschild einen Treffer ganz ab. |

Die Werte stehen in `data/charaktere.json` und lassen sich per Mod ändern.

## Entwicklung

```
godot --path .                        # Editor/Spiel
tools/smoke.sh                        # Rauchtest headless: baut Anlage, misst Simulationszeit
tools/featuretest.sh                  # Funktionstest: Bandkette, Haus, Nacht, Tomaten, Waffen, Schlafen, Speichern
tools/foto.sh BILD.png [ZOOM] [X,Y]   # Bildschirmfoto aus dem Spiel; dazu z. B. --figuren, --schau, --figur=basalt
godot --path . -- --menufoto=figur:BILD.png   # Bild einer Menüseite
```

Grafiken: Alle Figuren, Gegner, Maschinen, Waffen, Werkzeuge und Material-Icons sind 3D-Modelle, die Blender
in `tools/grafik/` rendert und in `grafik/` ablegt (Blender 4.2, headless):

```
blender -b -P tools/grafik/figuren.py -- [figur …]     # die fünf Knollen (normal, Augen zu, getroffen, Leucht-Ebene)
blender -b -P tools/grafik/maschinen.py -- [name …]    # Maschinen, Truhen, Bänder, Mutterpotato
blender -b -P tools/grafik/dinge.py -- [name …]        # Gegner, Waffen, Werkzeuge, Materialien, Symbole
blender -b -P tools/grafik/muster.py                   # Feinmuster einzelner Materialien (grafik/gelaende_muster.png)
blender -b -P tools/grafik/welt.py -- [fels erde platten horizont]   # große Gesteinsflächen und Wälder am Horizont
blender -b -P tools/grafik/deko.py -- [--nur 3,7]      # Pflanzen, Pilze, Steine, Tropfsteine (grafik/deko.png)
godot --headless --path . -- --host   # Host ohne Fenster (Port 24570)
godot --path . -- --join=IP:PORT      # direkt beitreten
```

Aufbau:

| Datei | Inhalt |
|---|---|
| `scripts/updater.gd` | Auto-Update über GitHub Releases (erstes Autoload) |
| `scripts/defs.gd` | lädt `data/*.json` + Mods, Tastenbelegung |
| `scripts/world.gd` | Zellraster (neue Welten 3072×640, alte 1024×512), Fallsand-Simulation (aktive Chunks), Rendering, fliegende Teilchen |
| `scripts/deko.gd` | Bewuchs und Steine je Biom und Schicht, reine Zierde, nicht im Spielstand |
| `scripts/worldgen.gd` | feste Karte mit Biomen + Vorkommen nach Seed |
| `scripts/machines.gd` | Maschinenlogik (Bänder, Linienbau) + Zeichnen |
| `scripts/player.gd` | Figur, Bewegung, Wurzelarme |
| `scripts/builder.gd` | Abriss, Kopieren/Einfügen, Rückgängig |
| `scripts/evolution.gd` | Stufen der Kartoffel, Regelwerk der Welt, Fressen, Erde wegdrücken |
| `scripts/tipps.gd` | Hinweise über der Figur |
| `scripts/fabrik.gd` | tiefe Adern, Durchsatzmessung, Mengen und Appetit der Mutterpotato |
| `scripts/klartext.gd` | Schilder wie „Kohle fehlt“ an stehenden Maschinen |
| `scripts/wegzeichen.gd` | Wegpunkte und Pfeil zum nächsten Schritt |
| `scripts/fabrikansicht.gd` | Fabrikansicht (Alt) |
| `scripts/antrieb.gd` | Wind- und Wasserrad, Baumfarm, zielende Werfer, Blattkrone |
| `scripts/karte.gd` | Karte (M) |
| `scripts/rohre.gd` | Pumpen, Rohrnetze, Dampfkessel |
| `scripts/strom.gd` | Stromnetz, Sensoren, Schalter, Funkfarben |
| `scripts/zug.gd` | Schwebebahn, Pollen-Drohnen |
| `scripts/siegel.gd` | Werke messen und versiegeln |
| `scripts/mana.gd` | Teleport-Trichter, Startrampe und Sonde |
| `scripts/sterne.gd` | Planeten, Rakete, Frachtrampe, Wärme auf Frostling |
| `scripts/quests.gd`, `scripts/questbuch.gd` | Quests: Fortschritt beim Host, Fenster (J) |
| `scripts/lagerfenster.gd` | Inhalt der Lagertruhe (E) |
| `scripts/raster.gd` | Bauraster (L), Einrasten |
| `scripts/bauplan.gd` | Baupläne (N), gespeichert in `user://bauplaene.json` |
| `scripts/mobs.gd` | Tomaten, Truhenwächter, Geschosse, Effekte |
| `scripts/icons.gd` | lädt die gerenderten Grafiken (`grafik/`), zeichnet Icons für Mod-Inhalte selbst |
| `grafik/gelaende.gdshader`, `grafik/hintergrund.gdshader` | Gelände mit Gestein, Gras, Kanten und Flüssigkeiten; Himmel, Berge, Wälder, Höhlenwand |
| `grafik/lichtkarte.gdshader` | kleine Lichtkarte: wie tief im Fels ein Punkt liegt und was in der Nähe leuchtet |
| `scripts/figurwahl.gd` | Figurenauswahl (Menü und Pause), Daten in `data/charaktere.json` |
| `scripts/game.gd` | Spielablauf, Tag/Nacht, Leben, Haus-Prüfung, Netz-RPCs, Speichern/Laden |
| `scripts/net.gd` | ENet/UPnP/Steam-Verbindungsaufbau |
| `scripts/hud.gd`, `scripts/menu.gd`, `scripts/style.gd` | Oberfläche und ihr Aussehen |
| `scripts/inventory.gd` | Inventarfenster (Tab) und Belegung der Leiste |
| `scripts/pad.gd` | Gamepad: Zielen, Fensterbedienung |
| `scripts/techtree.gd` | Forschungsfenster (T), Daten in `data/tech.json` |

Spielstände liegen unter `user://saves/` (Windows: `%APPDATA%\Godot\app_userdata\Potatry\saves`).
