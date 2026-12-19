"""Bilder für Stufen und Fähigkeiten: Truhenwaffen, Tränke, Schriftrolle und die Fähigkeits-Symbole (data/held.json).
blender -b -P held.py -- [name ...]      Namen: waffe_<key>, material_<key>, faehigkeit_<key>, oder waffen | traenke | faehigkeiten"""
import sys, os, json; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
import kit
from dinge import grip, stiel
from maschinen import IRON, DARK, BRASS

HIER = os.path.dirname(os.path.abspath(__file__))
DATEN = json.load(open(os.path.join(HIER, "..", "..", "data", "held.json")))
FARBE = {"rissling": "#4fe6f0", "goldi": "#ffd75a", "wurzelbert": "#9ad05a", "schaelbert": "#b48cff", "basalt": "#d0a878"}


def heiss(c="#ff7a1e", f=1.6):
    s = N("glut", .35, .5); a = s.noise(.5, 4); s.col(s.mix(s.mr(a, .35, .65), shade(c, -.35), shade(c, .3))); s.emit(c, s.mul(s.mr(a, .4, .7), f)); return s.m


def glas():
    s = N("glas", .04, .9); s.col("#eef8ff"); s.b.inputs["Transmission Weight"].default_value = .9; s.b.inputs["Coat Weight"].default_value = 1; return s.m


# ---------------------------------------------------------------- Waffen (u = Griff -20 bis Spitze +20, v = oben/unten), wie in dinge.py

def waffe(k):
    if k == "dornenpeitsche":
        stiel(-20, -9, 1.6, "#7a5230"); grip(-18, -11, 2.0); box(-9.5, -2.6, -7.5, 2.6, metal(BRASS, .25), 0, 4, .5)
        rk = plain("#4f8a2e", .45); pts = [(-8, 0, 0), (-2, 0, 3.4), (4, 0, -2.4), (10, 0, 3.0), (15, 0, -1.4), (20, 0, 2.2)]
        curve(pts, [1.5, 1.3, 1.1, .95, .75, .5], rk)
        for i, (x, z) in enumerate([(-4.6, 2.6), (.4, 1.4), (6.6, -.6), (12, 2.0), (16.8, .4)]):
            prism(x, z + (1.2 if i % 2 == 0 else -1.2), 2.4, .55, 0 if i % 2 == 0 else math.pi, plain("#efe6bc", .4), -.4)
        leaf((20, -.6, 2.2), .4, 5.5, 2.6, .5, leafmat()); ball((-9, -2.4, 0), 1.1, crystal())
    elif k == "frostschleuder":
        eisig = crystal("#a8dcff", "#5ab0f0", .5); stiel(-18, 0, 2.0, "#8fb4d0"); grip(-13.5, -6.5, 2.3, "#5d7fa0")
        for s_ in (1, -1):
            curve([(-2, 0, 0), (3, 0, 4 * s_), (8, 0, 7.5 * s_), (10.5, 0, 10.8 * s_)], [2.0, 1.7, 1.4, 1.1], eisig)
            prism(10.6, 11 * s_, 3.6, .9, -.4 * s_, eisig, -.4)
        curve([(10, -1.4, 10), (4.6, -1.8, 0), (10, -1.4, -10)], .4, plain("#e8f4ff", .4))
        prism(4, 0, 8, 1.6, math.pi / 2, crystal("#e0f6ff", "#8fd8ff", .6), -2.2); ball((-2.2, -2.2, 0), 1.2, glow("#8fd8ff", 1.2))
    elif k == "glutklinge":
        grip(-19, -10, 2.0, "#5a3a30"); ball((-20.4, 0, 0), 2.2, metal(BRASS, .25))
        box(-10, -6.5, -7.6, 6.5, metal(BRASS, .25), 0, 4, .8); ball((-8.8, -2.2, 0), 1.3, glow("#ffb02e", 1.6))
        poly([(-7.6, -2.6), (14, -2.4), (20.5, 0), (14, 2.4), (-7.6, 2.6)], metal("#4a3230", .35), 0, 1.8, .5)
        poly([(-6, -1.4), (14, -1.2), (19, 0), (14, 1.2), (-6, 1.4)], heiss(), -.9, .5, .2)
        for u in (-2, 4, 10): ball((u, -1.4, 0), .9, glow("#ffe08a", 2.0))
    elif k == "manastab":
        curve([(-20, 0, 0), (-6, 0, .5), (8, 0, 0)], [1.7, 1.5, 1.6], wood("#5d4f78", (.25, 1, 1.6))); grip(-16, -10, 2.0, "#3f7f8c")
        for u in (-4, 6): box(u, -2.3, u + 1.6, 2.3, metal(BRASS, .25), 0, 4, .4)
        for s_ in (1, -1): curve([(7, 0, 0), (10, 0, 4 * s_), (14, 0, 5 * s_), (16.5, 0, 2.5 * s_)], [1.2, 1.0, .9, .6], metal(BRASS, .25))
        ball((13.4, -.4, 0), 4.6, crystal("#4fe6f0", "#1fbecc", .9)); ball((12.4, -3.2, 1.4), 1.2, glow("#ffffff", .8))
    elif k == "runenbogen":
        bw = wood("#4a3a5e", (.25, 1, 1.6)); curve([(4, 0, -16), (9, 0, -8), (11, 0, 0), (9, 0, 8), (4, 0, 16)], [.9, 1.5, 1.9, 1.5, .9], bw)
        box(8.6, -2.4, 12.6, 2.4, leather("#7a5230"), 0, 4, .6)
        curve([(4, -.6, -16), (-2, -.6, 0), (4, -.6, 16)], .3, plain("#f0e6cc", .4))
        for z in (-10, -5, 5, 10): ball((9.4 + (1 - abs(z) / 16) * 1.2, -1.8, z), .8, glow("#a86af0", 2.0))
        curve([(-20, -1, 0), (17, -1, 0)], .45, wood("#c9a06a")); poly([(16, -2), (21, 0), (16, 2)], metal("#c3cad6", .2), -1, 1, .3)
        for s_ in (1, -1): poly([(-20, 0), (-16, 0), (-18, 3 * s_)], plain("#a86af0", .5), -1, .6, .2)
    elif k == "sternensichel":
        stiel(-20, 6, 1.6, "#4a3a5e"); grip(-18, -10, 2.0, "#3f3a6a"); box(3, -2.6, 7, 2.6, metal(BRASS, .25), 0, 4, .6)
        aussen = [(5, -1), (10, 1.5), (14.5, 5), (17.5, 9.5), (19, 14.5), (18.6, 18)]
        innen = [(17.2, 14.2), (15.2, 10.4), (12.2, 7.2), (8.6, 4.8), (5, 3.6)]
        poly(aussen + innen, metal("#e2b548", .2), 0, 1.8, .5)
        curve([(6, -1.2, 0), (11, -1.2, 2.2), (15.6, -1.2, 6), (18.4, -1.2, 11.5), (18.8, -1.2, 17)], .35, metal("#fff6d8", .1))
        for x, z in ((10, 3.2), (14, 6.8), (16.6, 11.2)): ball((x, -1.6, z), .85, glow("#fff3b0", 2.2))
        ball((5, -2.6, 0), 1.3, glow("#a86af0", 1.6))


# ---------------------------------------------------------------- Tränke und Schriftrolle (32 x 32, Mitte 0/0)

TRAENKE = {"heiltrank": "#ff5a6e", "manatrank": "#4f9cff", "krafttrank": "#ff9a2e", "flinktrank": "#7ff07a", "steintrank": "#a8a0b8", "erfahrungstrank": "#ffe45a"}


def trank(k):
    if k == "schriftrolle":
        pap = plain("#efe0b8", .7, .2); box(-10, -10, 10, 4, pap, 0, 1, .4)
        for z in (4, -10):
            curve([(-12, 0, z), (12, 0, z)], 3.0, pap)
            for x in (-12.6, 12.6): ball((x, 0, z), 1.6, wood("#8a5a2e"))
        for z in (0, -3, -6): box(-7, z, 6 - (z == -6) * 4, z + .9, plain("#8d7a5a", .7), -1, .3, .1)
        disc(5.5, -5.5, 3.0, plain("#c9503e", .45), -1.2, 1.4, .5); ball((5.5, -2, -5.5), 1.2, glow("#ffd75a", .8))
        return
    c = TRAENKE[k]; g = glas()
    s = N("trank", .15, .6); s.col(c); s.emit(c, .55); s.b.inputs["Coat Weight"].default_value = .8
    ball((0, 0, -4.5), 9.6, g, (1, 1, .95)); ball((0, 0, -5.4), 8.6, s.m, (1, 1, .8))
    curve([(0, 0, 3.5), (0, 0, 10.5)], [3.4, 2.8], g); curve([(0, 0, 10), (0, 0, 13.8)], [2.6, 3.0], wood("#b07a44"))
    curve([(0, 0, 9.4), (0, 0, 10.4)], 3.4, plain("#e8d6a8", .6))
    curve([(-6.2, -7.4, -2), (-6.6, -7.8, -6), (-5, -7.6, -9.4)], [.4, .9, .4], glow("#ffffff", .9))
    for i in range(5): ball((random.uniform(-4, 4), -5.6, random.uniform(-9, -3)), random.uniform(.5, 1.0), glow(shade(c, .5), 1.0))


# ---------------------------------------------------------------- Fähigkeiten: Medaillon (aktiv, rund) oder Plakette (passiv, eckig), Zeichen in der Farbe der Figur

def zeichen(art, c, w):
    lm = glow(shade(c, .25), 1.6); hell = glow("#ffffff", 1.2); y = -2.6
    if art == "nova":
        for r_, d_ in ((7.6, .9), (4.6, .7)):
            bpy.ops.mesh.primitive_torus_add(major_radius=r_, minor_radius=d_, location=(0, y, 0), rotation=(math.pi / 2, 0, 0)); bpy.context.object.data.materials.append(lm)
        ball((0, y, 0), 2.2, hell)
        for i in range(8): a = i * math.tau / 8; prism(math.cos(a) * 9.8, math.sin(a) * 9.8, 2.4, .5, math.pi / 2 - a, lm, y)
    elif art == "geschoss":
        curve([(-9, y, -9), (-4, y, -4), (2, y, 2)], [.3, 1.2, 2.0], lm); ball((4, y, 4), 3.6, hell); ball((4, y - .5, 4), 2.6, lm)
    elif art == "heilen":
        box(-2.2, -8, 2.2, 8, lm, y, 2, .8); box(-8, -2.2, 8, 2.2, lm, y, 2, .8); ball((0, y - 1, 0), 1.6, hell)
    elif art == "fessel":
        rb = bark("#a5743f")
        for x, b in ((-6, 2), (0, 0), (6, -2)): curve([(x, y, -10), (x + b, y, -2), (x - b * .5, y, 4), (x + b * .5, y, 9)], [1.6, 1.3, .9, .4], rb); ball((x + b * .5, y - .6, 9.4), 1.1, lm)
    elif art == "schild":
        poly([(-7, 8), (7, 8), (7, 1), (0, -9), (-7, 1)], crystal(c, c, .8), y, 2.2, .9); poly([(-4, 5.5), (4, 5.5), (4, 1), (0, -5), (-4, 1)], hell, y - 1.2, .4, .3)
    elif art == "rausch":
        poly([(2, 10), (-6, 0), (-.5, 0), (-3, -10), (6, 2), (.5, 2)], lm, y, 2, .5); ball((2, y - 1.2, 9), .9, hell)
    elif art == "sprung":
        curve([(-7, y, -8), (-3, y, 0), (4, y, 5)], [1.4, 1.6, 1.8], lm); poly([(1, 9.5), (9, 6), (3.5, 1)], hell, y, 2, .4)
        for x in (-8, -4, 0): ball((x, y, -9.5), 1.0, lm)
    else:   # passiv: Zeichen nach der Wirkung
        k = list(w.keys())[0] if w else "schaden"
        if k in ("leben",):
            for s_ in (1, -1): ball((3.4 * s_, y, 2.6), 4.2, lm)
            poly([(-7.4, 2), (7.4, 2), (0, -8.5)], lm, y, 3.6, 1.0)
        elif k in ("mana", "manaregen"):
            ball((0, y, -2.6), 5.6, lm); poly([(-4.8, -.6), (4.8, -.6), (0, 9)], lm, y, 3.6, .8)
            if k == "manaregen":
                for s_ in (1, -1): curve([(8 * s_, y, -6), (9.5 * s_, y, 0), (7 * s_, y, 6)], .7, hell)
        elif k == "schutz":
            poly([(-7, 8), (7, 8), (7, 1), (0, -9), (-7, 1)], metal("#aab3c6", .25), y, 2.2, .9); ball((0, y - 1.2, 2), 2, lm)
        elif k in ("tempo", "angriffstempo"):
            for o in ((-4, 0), (3, 0)) if k == "angriffstempo" else ((0, 0),):
                poly([(o[0] - 5, 7), (o[0] + 3, 0), (o[0] - 5, -7), (o[0] - 2, 0)], lm, y, 2, .5)
        elif k in ("heilung",):
            box(-2, -7, 2, 7, lm, y, 2, .7); box(-7, -2, 7, 2, lm, y, 2, .7)
            for a in (0, 2.1, 4.2): ball((math.cos(a) * 9, y, math.sin(a) * 9), 1.1, hell)
        elif k == "xp":
            pts = [(math.cos(math.pi / 2 + i * math.pi / 5) * (9 if i % 2 == 0 else 4), math.sin(math.pi / 2 + i * math.pi / 5) * (9 if i % 2 == 0 else 4)) for i in range(10)]
            poly(pts, glow("#ffd75a", 1.6), y, 2.4, .6)
        elif k == "munition":
            for x in (-4, 0, 4): curve([(x, y, -7), (x, y, 3)], 1.5, metal(BRASS, .25)); ball((x, y, 4), 1.5, lm)
        elif k == "perk":
            prism(0, -6, 14, 4.4, 0, crystal(c, c, .9), y, .35)
        elif k == "fernkampf":
            curve([(-9, y, -9), (7, y, 7)], .7, wood("#c9a06a")); poly([(5, 9.5), (9.5, 9.5), (9.5, 5)], lm, y, 2, .3); poly([(-9, -9), (-9, -5), (-6, -7.5)], lm, y, 1, .2)
        else:   # schaden, nahkampf: Klinge
            poly([(-2, -9), (2, -9), (2, 5), (0, 10), (-2, 5)], metal("#d8e0ee", .2), y, 1.6, .4); box(-6, -6, 6, -4, lm, y, 2.4, .6); ball((0, y, -10.4), 1.6, lm)


def faehigkeit(key, figur, d):
    c = FARBE.get(figur, "#7ff6ff"); aktiv = d.get("typ") == "aktiv"
    if aktiv:
        disc(0, 0, 14.6, metal("#e2b548", .22), 0, 3.2, .9, 48); disc(0, 0, 12.6, plain(shade(c, -.55), .5), -1.4, 1.2, .4, 48)
    else:
        box(-14, -14, 14, 14, metal("#9aa3b2", .25), 0, 3.2, 1.6); box(-12.2, -12.2, 12.2, 12.2, plain(shade(c, -.6), .5), -1.4, 1.2, .8)
    zeichen(d.get("art", "") if aktiv else "", c, d.get("wirkung", {}))
    if int(d.get("reihe", 0)) >= 3:
        # Krönung der letzten Reihe: leuchtender Ring und Sterne am Rand
        bpy.ops.mesh.primitive_torus_add(major_radius=13.6, minor_radius=.7, location=(0, -1.9, 0), rotation=(math.pi / 2, 0, 0)); bpy.context.object.data.materials.append(glow(shade(c, .3), 1.4))
        for i in range(6):
            a = math.pi / 2 + i * math.tau / 6
            ball((math.cos(a) * 13.6, -2.6, math.sin(a) * 13.6), 1.5, glow("#fff3b0", 2.0))


def main(only):
    want = lambda n, grp: not only or n in only or grp in only
    def diag(f, name):
        reset(); f(); e = bpy.data.objects.new("e", None); sc_ = kit.sc; sc_.collection.objects.link(e)
        for o in list(sc_.objects):
            if o is not e and o.parent is None: o.parent = e
        e.rotation_euler = (0, -math.pi / 4, 0); e.scale = (.84, .84, .84); lights(34); save(outline(grade(shot(-16, -16, 16, 16, 8, 48)), 2.6), name)
    for k in ("dornenpeitsche", "frostschleuder", "glutklinge", "manastab", "runenbogen", "sternensichel"):
        if want("waffe_" + k, "waffen"): diag(lambda: waffe(k), "waffe_" + k)
    for k in list(TRAENKE) + ["schriftrolle"]:
        if want("material_" + k, "traenke"): reset(); random.seed(2); trank(k); lights(32, (0, 0)); save(outline(grade(shot(-16, -16, 16, 16, 4, 64)), 1.7), "material_" + k)
    for f, b in DATEN["skills"].items():
        for k, d in b.items():
            if want("faehigkeit_" + k, "faehigkeiten"): reset(); faehigkeit(k, f, d); lights(32, (0, 0)); save(outline(grade(shot(-16, -16, 16, 16, 4, 48)), 1.7), "faehigkeit_" + k)

if __name__ == "__main__": main(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
