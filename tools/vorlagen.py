#!/usr/bin/env python3
"""Erzeugt data/vorlagen.json: je Fabrik ein kleiner Beispiel-Bauplan für das Fenster „Baupläne“ (N) und das Lexikon (K).

Aufruf:  python3 tools/vorlagen.py

Regeln, nach denen die Anlagen gebaut sind (siehe scripts/machines.gd):
- Ein Bandende gibt direkt an die Maschine daneben ab (Zeilen y-1 bis y+1 am Ende).
- Verarbeiter, Trichter und Sieb geben unten mittig aus, darunter liegt das Ausgabeband.
- Das Rüttelsieb nimmt nur von oben (oberste Zeile), also Trichter darauf statt Band von der Seite.
- Brennstoff und zweite Zutat kommen über einen eigenen Trichter oben drauf. Auf einem gemischten Band
  würde die Maschine sich an einer Zutat satt essen, und die andere stünde dahinter im Stau.
- Rohre füllen jede Maschine, die sie berühren.

Format je Vorlage:
  name, maschine (Lexikon-Eintrag), text, braucht (Materialien, die frei sein müssen),
  plan {w, h, items: [[typ, x, y, w, h, dir, cfg]], walls: []} wie in scripts/bauplan.gd,
  fluss: [{mat, weg: [Index in items, ...]}] für die bewegte Vorschau.
"""
import json
import os

MASCH = json.load(open(os.path.join(os.path.dirname(__file__), "..", "data", "machines.json")))["machines"]


class Plan:
    def __init__(self):
        self.items = []

    def add(self, typ, x, y, w=0, h=0, d=1, cfg=None):
        m = MASCH[typ]
        self.items.append([typ, x, y, w or m["w"], h or m["h"], d, cfg or {}])
        return len(self.items) - 1

    def fertig(self):
        x0 = min(i[1] for i in self.items)
        y0 = min(i[2] for i in self.items)
        for i in self.items:
            i[1] -= x0
            i[2] -= y0
        w = max(i[1] + i[3] for i in self.items)
        h = max(i[2] + i[4] for i in self.items)
        return {"w": w, "h": h, "items": self.items, "walls": []}


def verarbeiter(typ, rein, oben=None, raus=(), antrieb=0, rohr=None, rezept="", filter=None):
    """Trichter → Band → Maschine (+ Trichter oben oder Pumpe mit Rohr) → Band → Lagertruhe. Boden bei y = 0."""
    p = Plan()
    pw, ph = MASCH[typ]["w"], MASCH[typ]["h"]
    ox = 0
    raeder = []
    for k in range(antrieb):
        raeder.append(p.add("windrad", ox, -MASCH["windrad"]["h"]))
        ox += MASCH["windrad"]["w"] + 1
    t1 = p.add("trichter", ox + 2, -8, cfg={"filter": rein if filter is None else filter})
    b1 = p.add("band", ox, -2, 12)
    m = p.add(typ, ox + 12, -2 - ph, cfg={"rezept": rezept} if rezept else {})
    b2 = p.add("band", ox + 12, -2, pw + 4)
    lager = p.add("lager", ox + 12 + pw + 4, -8)
    fluss = [{"mat": rein, "weg": [t1, b1, m]}]
    if oben:
        t2 = p.add("trichter", ox + 12 + (pw - 8) // 2, -2 - ph - 6, cfg={"filter": oben})
        fluss.append({"mat": oben, "weg": [t2, m]})
    if rohr:
        # Rohr oben rechts an der Maschine, die Pumpe am anderen Ende (gehört übers Wasser)
        ry = -2 - ph
        r = p.add("rohr", ox + 12 + pw, ry, 12, 2)
        pu = p.add("pumpe", ox + 12 + pw + 12, ry - 2)
        fluss.append({"mat": rohr, "weg": [pu, r, m]})
    for k in raus:
        fluss.append({"mat": k, "weg": [m, b2, lager]})
    return p.fertig(), fluss


V = {}


def vorlage(key, name, maschine, text, braucht, plan_fluss):
    plan, fluss = plan_fluss
    V[key] = {"name": name, "maschine": maschine, "text": text, "braucht": braucht, "plan": plan, "fluss": fluss}


# ---------------------------------------------------------------- Abbau

p = Plan()
bo = p.add("bohrer", 0, -6)
b = p.add("band", 8, -2, 12)
la = p.add("lager", 20, -8)
vorlage("bohrstation", "Bohrstation", "bohrer",
        "Der Bohrer frisst sich bis 96 Zellen nach unten und gibt alles, was er findet, seitlich aufs Band. "
        "Über einer Erzader bauen, dann füllt sich die Truhe von allein.",
        [], (p.fertig(), [{"mat": "stein", "weg": [bo, b, la]}, {"mat": "eisenerz", "weg": [bo, b, la]}]))

p = Plan()
bo = p.add("basaltbohrer", 0, -8)
b = p.add("band", 10, -2, 12)
la = p.add("lager", 22, -8)
vorlage("tiefbohrer", "Tiefbohrung", "basaltbohrer",
        "Der Basaltbohrer reicht 400 Zellen tief und holt aus Adern doppelt so viel. Am besten direkt über eine Ader setzen, "
        "die die Karte (M) zeigt.",
        [], (p.fertig(), [{"mat": "basalt", "weg": [bo, b, la]}, {"mat": "manakristall", "weg": [bo, b, la]}]))

p = Plan()
s1 = p.add("setzling", 0, -3)
s2 = p.add("setzling", 9, -3)
fa = p.add("faeller", 16, -7)
b = p.add("band", 26, -2, 8)
la = p.add("lager", 34, -8)
vorlage("baumfarm", "Baumfarm", "faeller",
        "Auf Erde setzen: Aus den Setzlingen wachsen Bäume, der Fäller schlägt alles bis 28 Zellen links und rechts "
        "und gibt Holz und Laub aufs Band. Die Bäume wachsen von selbst nach.",
        ["holz"], (p.fertig(), [{"mat": "holz", "weg": [s1, fa, b, la]}, {"mat": "laub", "weg": [s2, fa, b, la]}]))

# ---------------------------------------------------------------- Verarbeiten

# Das Rüttelsieb nimmt nur von oben: Trichter direkt darauf statt Band von der Seite
p = Plan()
sw, sh = MASCH["sieb"]["w"], MASCH["sieb"]["h"]
tw, th = MASCH["trichter"]["w"], MASCH["trichter"]["h"]
si = p.add("sieb", 0, -2 - sh)
t1 = p.add("trichter", (sw - tw) // 2, -2 - sh - th, cfg={"filter": "erde"})
b2 = p.add("band", 0, -2, sw + 4)
la = p.add("lager", sw + 4, -8)
vorlage("siebanlage", "Siebanlage", "sieb",
        "Erde oben in den Trichter schütten (G) – das Sieb nimmt nur von oben. Es rüttelt Knollen, Steine und Kohle "
        "heraus und lässt sie aufs Band fallen, Sand rieselt seitlich daneben.",
        ["erde"], (p.fertig(), [{"mat": "erde", "weg": [t1, si]}] + [{"mat": k, "weg": [si, b2, la]} for k in ["knolle", "kohle", "sand"]]))

vorlage("erzschmelze", "Erzschmelze", "ofen",
        "Erz in den linken Trichter, Kohle in den Trichter auf dem Ofen. Der Ofen schmilzt das Erz zu Barren, "
        "die unten aufs Band fallen und in die Truhe fahren.",
        ["eisenerz", "kohle"], verarbeiter("ofen", "eisenerz", oben="kohle", raus=["eisen"], filter=""))

vorlage("koehlerei", "Köhlerei", "ofen",
        "Aus 3 Holz werden 2 Kohle. Ein wenig Kohle oben hineinwerfen, damit der Ofen anspringt – "
        "danach heizt man am besten mit einem Teil der eigenen Kohle.",
        ["holz", "kohle"], verarbeiter("ofen", "holz", oben="kohle", raus=["kohle"], rezept="kohle"))

vorlage("sandmuehle", "Sandmühle", "stampfer",
        "Der Stampfer zerdrückt Stein zu Sand, Laub zu Erde und Schlacke zu Sand. Hier: Stein hinein, Sand heraus.",
        ["stein"], verarbeiter("stampfer", "stein", raus=["sand"], rezept="sand"))

vorlage("plattenguss", "Plattenguss", "giesserei",
        "Eisen kommt über das Band, Kohle von oben. Die Gießerei macht aus 2 Eisen eine Eisenplatte. "
        "Mit E stellst du um auf Zahnräder (Platte und Kupfer).",
        ["eisen", "kohle"], verarbeiter("giesserei", "eisen", oben="kohle", raus=["platte"], rezept="platte"))

vorlage("hammerwerk", "Hammerwerk", "hammer",
        "Das Windrad treibt den Dampfhammer an, ohne Antrieb steht er still. Er schlägt aus 2 Eisenerz eine Platte und "
        "Schlacke – ganz ohne Kohle. Mehr Windräder machen ihn schneller.",
        ["eisenerz"], verarbeiter("hammer", "eisenerz", raus=["platte", "schlacke"], antrieb=1))

vorlage("spulenwickler", "Spulenwickler", "wickler",
        "Kupfer über das Band, Eisen von oben: 2 Kupfer und 1 Eisen werden zur Spule. "
        "Mit Stärke statt Eisen wickelt er später Batterien.",
        ["kupfer", "eisen"], verarbeiter("wickler", "kupfer", oben="eisen", raus=["spule"], rezept="spule"))

vorlage("lichtbogen", "Lichtbogenschmelze", "eofen",
        "Schmilzt wie der Ofen, aber ohne Kohle und doppelt so schnell – solange genug Antrieb da ist. "
        "Zwei Windräder reichen für den Anfang.",
        ["eisenerz"], verarbeiter("eofen", "eisenerz", raus=["eisen"], antrieb=2))

vorlage("tomatenzucht", "Tomatenzucht", "gewaechshaus",
        "Die Pumpe rechts gehört über einen See: Sie drückt Wasser durchs Rohr ins Gewächshaus. Erde kommt über das Band. "
        "Aus 2 Wasser und 1 Erde wachsen 2 Tomaten.",
        ["erde", "wasser"], verarbeiter("gewaechshaus", "erde", rohr="wasser", raus=["tomate"]))

vorlage("raffinerie", "Treibstoffraffinerie", "raffinerie",
        "Ketchup über das Band, Stärke von oben, das Windrad treibt an. Daraus werden 2 Treibstoff für Rakete und Bahn.",
        ["ketchup", "staerke"], verarbeiter("raffinerie", "ketchup", oben="staerke", raus=["treibstoff"], antrieb=1))

vorlage("linsenschleiferei", "Linsenschleiferei", "schleifer",
        "Glas über das Band, Manakristall von oben, das Windrad treibt an. 2 Glas und 1 Manakristall ergeben eine Manalinse.",
        ["glas", "manakristall"], verarbeiter("schleifer", "glas", oben="manakristall", raus=["manalinse"], antrieb=1))

out = {
    "_info": "Vorlagen fürs Fenster Baupläne (N) und das Lexikon (K): je Fabrik ein kleiner Beispielplan. "
             "Erzeugt von tools/vorlagen.py – dort ändern, nicht hier. Sichtbar ist eine Vorlage erst, wenn alle Maschinen "
             "darin freigeschaltet sind und alles unter \"braucht\" zu bekommen ist. Mods können eigene Vorlagen ergänzen.",
    "vorlagen": V,
}
pfad = os.path.join(os.path.dirname(__file__), "..", "data", "vorlagen.json")
with open(pfad, "w", encoding="utf-8") as f:
    json.dump(out, f, ensure_ascii=False, indent="\t")
    f.write("\n")
print("%d Vorlagen geschrieben" % len(V))
