"""Maschinen, Truhen und Mutterpotato. Ursprung = unten links, Einheiten = Spielpixel.
blender -b -P maschinen.py -- [name ...]"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
RAND = 4      # so viel Luft ist rundherum im Bild (Einheiten)
PPU = 10
W1, W2, W3 = "#f2ad66", "#e48e55", "#cc7650"   # lackiertes Holz (Aprikose)
IRON, DARK, BRASS, COPPER = "#8fb6ea", "#6f80c4", "#ffc84a", "#ff8f6a"   # Himmelblau, Flieder, Gold, Koralle


def rivet(x, z, y, c=BRASS, r=.38): ball((x, y, z), r, metal(c, .3), (1, .6, 1))
def hplanks(x0, z0, x1, z1, n, y=0, d=4, c=W1):
    h = (z1 - z0) / n
    for i in range(n): box(x0, z0 + i * h + .07, x1, z0 + (i + 1) * h - .07, wood(shade(c, [-.08, .06, -.02, .1][i % 4])), y, d, .28)
def vplanks(x0, z0, x1, z1, n, y=0, d=4, c=W1):
    h = (x1 - x0) / n
    for i in range(n): box(x0 + i * h + .07, z0, x0 + (i + 1) * h - .07, z1, wood(shade(c, [-.08, .06, -.02, .1][i % 4]), (2.2, 1, .35)), y, d, .28)
def bolt_band(x0, z0, x1, z1, y, d, c=IRON, horiz=False):
    box(x0, z0, x1, z1, metal(c), y, d, .2)
    if horiz:
        for x in (x0 + .9, x1 - .9): rivet(x, (z0 + z1) / 2, y - d / 2, c, .32)
    else:
        for z in (z0 + 1.1, z1 - 1.1): rivet((x0 + x1) / 2, z, y - d / 2, c, .32)
def wheel(x, z, r, y=-2, c=W2):
    disc(x, z, r, wood(shade(c, -.25)), y, 1.6, .25); disc(x, z, r * .72, wood(shade(c, .1)), y - .5, 1.2, .2)
    for i in range(3):
        a = i * math.pi / 3 + .3; curve([(x - math.cos(a) * r * .7, y - 1.15, z - math.sin(a) * r * .7), (x + math.cos(a) * r * .7, y - 1.15, z + math.sin(a) * r * .7)], r * .12, wood(shade(c, -.4)))
    disc(x, z, r * .3, metal(BRASS, .3), y - 1.2, .8, .15)


BAND = [dict(rail="#8d5f36", belt="#6a5140", roll="#6b4a2c", kind="holz"), dict(rail="#aeb7c8", belt="#565168", roll="#7d8598", kind="metall"),
        dict(rail="#e08a4a", belt="#664640", roll="#b5622e", kind="metall"), dict(rail="#3a6f80", belt="#28516a", roll="#1fa6b6", kind="mana")]
def band(i, period=8, spans=range(-2, 5)):
    b = BAND[i]; rail = wood(b["rail"], (.25, 1, 2)) if b["kind"] == "holz" else metal(b["rail"], .35)
    box(-20, 0, 40, 1.15, rail, -.6, 3, .12); box(-20, 2.95, 40, 4.05, plain(b["belt"], .8), 0, 4.4, .2); box(-20, 1.0, 40, 3.1, plain("#2a2a44", .9), 1.2, 1, 0)
    for k in spans:
        x = k * period + period / 2; disc(x, 2.0, 1.28, metal(b["roll"], .35) if i else wood(b["roll"]), -.9, 1.6, .25); disc(x, 2.0, .42, metal(BRASS, .3) if i < 3 else glow("#befffa", 1.2), -1.8, .5, .1)
        rivet(k * period, .58, -2.1, {"holz": "#3f2a1a", "metall": "#e6ebf4", "mana": "#befffa"}[b["kind"]], .26)
        box(k * period - .18, 3.55, k * period + .18, 4.15, plain(shade(b["belt"], .3)), -.2, 4.4, .05)
        if b["kind"] == "mana": box(k * period + 1.2, .4, k * period + period - 1.2, .72, glow(MANA, 1.6), -2.1, .3, .05)
def aufzug(i):
    b = BAND[i]; rail = wood(b["rail"], (2, 1, .25)) if b["kind"] == "holz" else metal(b["rail"], .35)
    box(.5, -20, 5.5, 40, plain("#2a2a44", .9), 1.6, .6, 0)
    for x in (0, 4.9): box(x, -20, x + 1.1, 40, rail, -.5, 3, .18)
    for k in range(-2, 5):
        for x in (.55, 5.45): rivet(x, k * 8 + 4, -2.0, {"holz": "#3f2a1a", "metall": "#e6ebf4", "mana": "#befffa"}[b["kind"]], .28)
        box(1.1, k * 8 + 3.7, 4.9, k * 8 + 4.3, plain(shade(b["belt"], .12)), 1.1, .5, .1)
def eimer(i):
    b = BAND[i]; m = wood(b["rail"]) if i == 0 else metal(b["rail"], .35); poly([(.9, 1.6), (5.1, 1.6), (4.7, 0), (1.3, 0)], m, -.6, 1.8, .25); box(.8, 1.35, 5.2, 1.8, metal(BRASS if i < 3 else "#7ff0f0", .3), -.7, 2, .12)

def sieb():
    for x in (2.2, 21.8):
        for k in range(5): curve([(x - .9, -1 + (k % 2) * .4, .5 + k * .75), (x + .9, -1 - (k % 2) * .4, .9 + k * .75)], .28, metal("#9aa3b8", .3))
        box(x - 1.3, 0, x + 1.3, .8, metal(DARK), -.8, 4, .2)
    hplanks(0, 3.6, 24, 9.8, 2, -1, 4.6); box(-.1, 9.1, 24.1, 10.1, wood(shade(W1, .18)), -1, 5.2, .3)
    for x in (.9, 11.2, 21.4): bolt_band(x, 3.3, x + 1.6, 10, -1.1, 5.4)
    for k in range(9): x = 3.1 + k * 2.2; box(x, 2.6, x + 1.3, 3.5, glow("#1fbecc", .9) if k % 2 else metal(BRASS, .3), -1, 4, .15)
def sieb_rutsche(): poly([(24, 10), (27, 8.2), (27, 6.9), (24, 7.4)], metal(BRASS, .35), -1, 4, .2)
def trichter():
    m = metal(IRON); poly([(.8, 11), (15.2, 11), (10.9, 3.4), (5.1, 3.4)], m, -.5, 6, .45); poly([(5.1, 3.6), (10.9, 3.6), (10.6, 0), (5.4, 0)], metal(DARK), -.5, 5, .35)
    poly([(2.6, 9.9), (13.4, 9.9), (10.0, 4.4), (6.0, 4.4)], metal(shade(IRON, -.14), .45), -3.4, .7, .2)
    box(-.2, 10.2, 16.2, 12, metal(BRASS, .32), -.6, 7, .35); box(4.7, 2.7, 11.3, 3.9, metal(BRASS, .32), -.6, 6.4, .25)
    for x in (1.2, 5.7, 10.3, 14.8): rivet(x, 11.1, -4.1, "#8a6420", .4)
    for x in (6, 10): rivet(x, 3.3, -3.8, "#8a6420", .32)
def verteiler():
    box(.6, 2.6, 15.4, 16, metal("#7a8fe0"), 0, 6, .7); box(2, 5.2, 14, 14.6, plain("#2a3466", .25, .8), -3, .8, .5)
    for x, z in ((1.6, 15), (14.4, 15), (1.6, 3.7), (14.4, 3.7)): rivet(x, z, -3.1, "#c3cad6", .42)
    box(1.6, 14.3, 14.4, 15.0, metal("#b0c4f6", .3), -3.1, .6, .15); disc(8, 10, 2.5, metal(BRASS, .3), -3.5, .7, .2); disc(8, 10, 1.75, plain("#22313f", .2, .9), -3.9, .4, .1)
    for p in ([(.6, 4.4), (3.6, 4.4), (1.4, 0), (-1.4, 0)], [(6.2, 3.2), (9.8, 3.2), (9.4, -.4), (6.6, -.4)], [(15.4, 4.4), (12.4, 4.4), (14.6, 0), (17.4, 0)]): poly(p, metal(DARK), -1, 5, .3)
def werfer():
    a = wood(W2, (2, 1, .35))
    for x0, x1 in ((1.6, 5.0), (10.4, 7.0)): curve([(x0, -1.6, 3), (x1, -1.6, 8.6)], [.85, .65], a); curve([(x0, 1.6, 3), (x1, 1.6, 8.6)], [.85, .65], wood(W3))
    box(-.6, 2.3, 12.6, 4.3, wood(W1), -.8, 4.6, .35); curve([(3.0, -2.2, 5.1), (9.0, -2.2, 5.1)], .42, wood(W3))
    for x in (1.2, 10.8): bolt_band(x - .6, 2.1, x + .6, 4.5, -.9, 5)
    wheel(2.4, 2.2, 2.35, -3.2); wheel(9.6, 2.2, 2.35, -3.2)
def werfer_arm():   # Drehpunkt bei 0/0, Arm nach rechts
    curve([(-4.6, 0, 0), (3, 0, .25), (10.4, 0, 0)], [.95, .8, .55], wood(W1, (.3, 1, 2)))
    for x in (-1.6, 4.2, 5.0): disc(x, .1, 1.0, leather("#d9bd86"), 0, 1.9, .1) if False else curve([(x, -1, -.6), (x, -1.1, .9)], .32, leather("#e0c48c"))
    rock(-4.8, -.6, 2.0, stone("#5f5a70"), -.3, 3, (1.05, 1, 1.0), .3); box(-5.9, -.9, -3.7, -.3, metal(IRON), -1.6, 1, .15)
    ball((10.9, 0, 0), 1.9, wood(W3), (1.1, .8, .62)); ball((10.9, -.9, .25), 1.5, plain("#5a3a2a"), (1, .5, .45)); ball((0, -1.2, .1), 1.05, metal(BRASS, .28), (1, .5, 1))
def tuer():
    box(0, 0, 4, 18, wood(W3, (2, 1, .35)), 1, 2, .2); vplanks(.3, .2, 3.7, 17.8, 2, -.4, 1.6)
    for z in (2.6, 14): bolt_band(.1, z, 3.9, z + 1.3, -.8, 1.5, DARK, True)
    ball((3.0, -1.6, 8.6), .55, metal(BRASS, .25)); box(.9, 10.3, 3.1, 12.6, glow("#ffcf7a", .5), -1.1, .4, .2); box(1.85, 10.2, 2.15, 12.7, metal(DARK), -1.3, .3, .05)
def tuer_offen():
    for x in (0, 3.1): box(x, 0, x + .9, 18, wood(W3, (2, 1, .35)), 0, 4, .2)
    box(0, 17.1, 4, 18, wood(W2), 0, 4.4, .2); box(-.1, 4, .5, 5.2, metal(DARK), -1.6, 1, .1); box(-.1, 13, .5, 14.2, metal(DARK), -1.6, 1, .1)
def bett():
    for x in (0, 18.2): box(x, 0, x + 1.8, 8 if x == 0 else 5.4, wood(W2, (2, 1, .35)), 0, 6, .35); ball((x + .9, 0, 8.3 if x == 0 else 5.7), 1.0, metal(BRASS, .3))
    box(1, 1.3, 19, 3.1, wood(W1), 0, 5.6, .3); box(1.6, 2.9, 18.4, 4.6, cloth("#efe7d6"), 0, 5.4, .7); ball((4.4, -.4, 5.2), 2.4, cloth("#fbf6ea"), (1.1, 1, .5))
    poly([(7.2, 5.5), (12, 5.9), (18.2, 5.0), (18.4, 2.2), (14, 1.9), (10, 2.3), (7.2, 2.1)], cloth("#4476c4"), -.5, 6, .6); box(7, 4.4, 8.6, 5.8, cloth("#e9dfc8"), -.7, 6.2, .4)
    for x, z in ((11, 4.1), (14.5, 3.6), (12.8, 2.9), (16.8, 3.8)): disc(x, z, .5, cloth("#f2cf6a"), -3.6, .3, .1)
def ofen():
    box(.4, 0, 19.6, 15.4, plain("#c9705e", .95, .1), .6, 5, .4); random.seed(4); rows = 6; h = 15.2 / rows
    for r_ in range(rows):
        x = .1 - (1.7 if r_ % 2 else 0)
        while x < 19.8:
            w = random.uniform(3.1, 4.6); a, b = max(.1, x), min(19.9, x + w - .25); z0 = r_ * h + .12; cx = (a + b) / 2
            if b - a > .7 and not (5.6 < cx < 14.4 and z0 < 7.4): box(a, z0, b, z0 + h - .24, stone(random.choice(["#f2a088", "#e89a80", "#f7b394", "#e08a78"]), .6), -1.2 + random.uniform(-.25, .25), 5.2, .5)
            x += w
    n = 9; inner = [(10 + 4.1 * math.cos(math.pi * i / n), 3.6 + 4.1 * math.sin(math.pi * i / n)) for i in range(n + 1)]
    for i in range(n):   # Bogen aus Keilsteinen
        a0, a1 = math.pi * (i + .06) / n, math.pi * (i + .94) / n; R0, R1 = 3.9, 5.9
        poly([(10 + R * math.cos(a), 3.4 + R * math.sin(a)) for R, a in ((R0, a0), (R1, a0), (R1, a1), (R0, a1))], stone("#ffd2a8", .6), -2, 5.4, .3)
    poly([(5.9, .3), (14.1, .3)] + inner, plain("#140b0c", 1, 0), -3.4, .6, 0); box(5.2, 0, 14.8, 1.1, metal(DARK), -3.2, 3.6, .25)
    for x in (7.4, 9.1, 10.9, 12.6): curve([(x, -4.4, .8), (x, -4.4, 6.0 if 8 < x < 12 else 4.8)], .27, metal("#3a3d4a", .5))
    box(-.4, 14.6, 20.4, 16.4, stone("#d98a74"), -.6, 7, .5); box(12.4, 16, 17.6, 19.6, stone("#e89a80"), 0, 4.4, .4); box(11.9, 18.9, 18.1, 20.1, stone("#c47a68"), 0, 5, .35)
    for x in (2.2, 17.8): bolt_band(x - .7, 1, x + .7, 14.8, -3.5, 1.2, DARK)
def ofen_glut():
    random.seed(2)
    for i in range(11): x = 6.6 + i * .68; rock(x, 1.6 + random.random() * .5, .75, glow("#ff6a1e", 2.2), -3.9, i)
    for x, hh, c in ((7.6, 4.2, "#ff7a1e"), (9.2, 5.6, "#ff9a2a"), (10.8, 6.0, "#ffb52e"), (12.3, 4.4, "#ff7a1e"), (10.0, 4.0, "#fff0a0")): curve([(x, -4.1, 1.2), (x + .5, -4.1, hh * .5), (x - .2, -4.1, hh + .9)], [1.0, .85, .04], glow(c, 1.7))
def stampfer():
    hplanks(.2, 0, 19.8, 5.4, 2, -.6, 6.4, W2); box(-.3, 4.8, 20.3, 6.4, metal("#5fc79a", .4), -.6, 7.2, .35); poly([(4, 6.2), (16, 6.2), (14.6, 8), (5.4, 8)], metal(DARK), -.6, 6, .3)
    for x in (.8, 17.0): box(x, 6, x + 2.2, 15.2, metal("#5fc79a", .4), 0, 4.4, .35); rivet(x + 1.1, 8, -2.3); rivet(x + 1.1, 12.6, -2.3)
    box(0, 13.4, 20, 16, metal("#7fdcb0", .36), 0, 5.4, .5); box(7.4, 12.4, 12.6, 16.4, metal(BRASS, .3), -.6, 5.4, .4)
    for x in (2.4, 6, 14, 17.6): rivet(x, 14.7, -2.8, "#dfe6c8", .4)
    wheel(17.6, 3.2, 2.2, -4.2, "#8a7a4a")
def stampfer_kolben():   # oben Mitte bei 0/0, hängt nach unten
    curve([(0, 0, 1), (0, 0, -3)], .95, metal("#c9d1de", .22)); box(-4.6, -5.4, 4.6, -2.8, metal("#a6afbf", .3), 0, 5, .4); box(-4.9, -3.6, 4.9, -2.7, metal(BRASS, .3), 0, 5.4, .2)
    for i in range(5): poly([(-4.4 + i * 1.8, -5.3), (-2.8 + i * 1.8, -5.3), (-3.6 + i * 1.8, -6.5)], metal("#8b93a5", .3), -.4, 4, .15)
def bohrer():
    box(.3, 3.6, 15.7, 11.6, metal("#8fd16a", .45, .5), 0, 6, .7); box(1.6, 5, 14.4, 10.4, metal("#a8e07c", .4), -2.9, .7, .3); box(-.2, 3, 16.2, 4.6, metal(DARK), -.4, 6.8, .35)
    for x, z in ((1.3, 10.6), (14.7, 10.6), (1.3, 5.6), (14.7, 5.6)): rivet(x, z, -3.2, "#d9dcae", .42)
    disc(5, 7.8, 2.1, metal(BRASS, .3), -3.4, .8, .2); disc(5, 7.8, 1.5, plain("#f4ecd8"), -3.9, .4, .1); curve([(5, -4.2, 7.8), (6, -4.2, 8.7)], .16, plain("#c0392b"))
    for k in range(4): box(9, 6 + k * 1.1, 13.4, 6.5 + k * 1.1, plain("#2c2e1c"), -3.3, .3, .1)
    curve([(12.6, .8, 11), (12.6, .8, 13.2), (13.4, .8, 14)], .7, metal("#5a5d66"))
def bohrer_spitze():   # oben Mitte bei 0/0
    bpy.ops.mesh.primitive_cone_add(vertices=40, radius1=3.6, radius2=0, depth=6, location=(0, 0, -3), rotation=(math.pi, 0, 0)); o = bpy.context.object; o.data.materials.append(metal("#b9c2d0", .25))
    for f in o.data.polygons: f.use_smooth = True
    curve([(math.cos(a) * r, -abs(math.sin(a)) * r if math.sin(a) < 0 else math.sin(a) * r, z) for a, r, z in [(t * .55, 3.75 * (1 - t / 34), -t / 34 * 5.8) for t in range(33)]], .42, metal("#6b7386", .3)); box(-4, -.4, 4, .7, metal(DARK), 0, 6, .3)
def pfeil_rutsche(): poly([(0, 2.6), (3.4, 1.2), (3.4, -.4), (0, .2)], metal(BRASS, .35), -1, 3.4, .25)

def lager():
    hplanks(.4, 0, 19.6, 11.2, 4, 0, 6); hplanks(0, 11.4, 20, 16, 2, 0, 6.6, shade(W1, .08)); box(0, 11, 20, 11.6, plain("#5a3a2a"), -.2, 6.5, .1)
    for x in (2, 15.6): bolt_band(x, 0, x + 2.4, 16, -.3, 7)
    box(0, 0, 20, 1.2, metal(DARK), -.3, 7, .25); box(5, 1.9, 15, 10.6, metal(BRASS, .32), -3.4, .9, .5); box(5.9, 2.7, 14.1, 9.8, plain("#231d2e", .8), -3.8, .5, .3)
def truhe(tier):
    c = [W1, "#6f6088", "#4a4160"][tier]; b = ["#c98a52", "#f0c65a", "#2bc4d6"][tier]; bm = metal(b, .3) if tier < 2 else crystal()
    hplanks(.6, 0, 15.4, 7.6, 2, 0, 6, c)
    for i, (z0, z1, d) in enumerate(((7.9, 10, 6.4), (9.9, 11.8, 5.6), (11.6, 12.9, 3.6))): box(.2 + i * .45, z0, 15.8 - i * .45, z1, wood(shade(c, .08 + i * .07)), 0, d, .5)
    for x in (2.1, 11.9): box(x, -.1, x + 2, 8, bm, -.3, 6.6, .25); poly([(x, 7.9), (x + 2, 7.9), (x + 2, 13.2), (x, 13.2)], bm, .6, 6.2, .3); rivet(x + 1, 1.4, -3.7, shade(b, .3)); rivet(x + 1, 6.2, -3.7, shade(b, .3)); rivet(x + 1, 9.6, -2.6, shade(b, .3))
    box(0, 7.2, 16, 8.3, metal(shade(b, -.2), .35), -.1, 6.8, .25); box(6.2, 5.2, 9.8, 9.6, metal(shade(b, .15), .25), -3.4, .9, .5); disc(8, 7.7, .62, plain("#3a2a4a"), -4.0, .3, .05); box(7.7, 6.1, 8.3, 7.6, plain("#3a2a4a"), -4.0, .3, .05)
    if tier == 1: ball((8, -3.2, 11.4), 1.0, glow("#d05a8a", .3), (1, .5, 1))
    if tier == 2:
        for q in ((8, 12.4, 3.6, .95, 0), (6.6, 12.3, 2.3, .6, -.5), (9.5, 12.3, 2.4, .65, .55)): prism(*q, bm, 0)
        for p in (((4.9, 5.8), (5.7, 4.2), (5.2, 2.6)), ((10.9, 2.2), (10.2, 3.8), (11, 5.4))): curve([(x, -3.1, z) for x, z in p], [.1, .22, .08], glow(MANA, 1.8))
def truhe_offen():
    c = "#7c5a3e"; hplanks(.6, 0, 15.4, 7.6, 2, 0, 6, c); box(1.2, 7, 14.8, 8.4, plain("#3a2a4a", 1, 0), -.6, 4.6, .1)
    hplanks(.8, 8.4, 15.2, 14, 2, 3, 2, shade(c, -.2)); box(.3, 13.4, 15.7, 14.5, metal("#8a7a6a"), 2.6, 3, .25)
    for x in (2.1, 11.9): box(x, -.1, x + 2, 8, metal("#8a7a6a"), -.3, 6.6, .25); box(x, 8.4, x + 2, 14, metal("#7a6a5c"), 2, 2, .2)
    box(0, 7.2, 16, 8.1, metal("#6f6256"), -2.6, 1.6, .2)


def mutter(face):
    """Mutterpotato im Stil der Figuren: große goldene Knolle mit Manawirbeln, Maße 56 x 44"""
    s = N("mhaut", .45, .45); X, Y, Z = s.xyz()
    col = s.mix(s.mr(Z, 2, 26), "#e8a043", "#ffcc5c"); col = s.mix(s.mr(Z, 22, 38), col, "#ffe79a")
    n = s.noise(.15, 3); col = s.mix(s.mul(s.mr(n, .4, .7), .2), col, "#ffe79a"); v = s.voro(.45); col = s.mix(s.mul(s.inv(s.mr(v, .05, .1)), .45), col, "#f0aa48")
    s.col(col); s.b.inputs["Coat Weight"].default_value = .3; me_m = s.m
    bpy.ops.mesh.primitive_uv_sphere_add(segments=96, ring_count=56, radius=1); o = bpy.context.object; C = Vector((28, 0, 19.5))
    for v in o.data.vertices:
        d = v.co.copy(); v.co = Vector((d.x * 25.5, d.y * 12, d.z * 19)) + C
    for f in o.data.polygons: f.use_smooth = True
    o.data.materials.append(me_m)
    bvh = BVHTree.FromPolygons([v.co.copy() for v in o.data.vertices], [tuple(p.vertices) for p in o.data.polygons])
    def sf(x, z, off=0): q = bvh.ray_cast(Vector((x, -60, z)), Vector((0, 1, 0))); return q[0] + q[1] * off
    eye = plain("#2a1b2c", .12, .7); hl = plain("#ffffff", .15, .2); er = 3.6
    for sx in (-1, 1):
        x = 28 + sx * 6.2; z = 21.0; p = sf(x, z)
        if face == "wach":
            ball((p.x, p.y + .6, p.z), er, eye, (1, .42, 1.25)); ball((p.x - .32 * er, p.y - .6, p.z + .45 * er), .36 * er, hl, (1, .3, 1)); ball((p.x + .32 * er, p.y - .5, p.z - .45 * er), .16 * er, hl, (1, .3, 1))
        else:
            curve([sf(x - 2.8, z - .8, .1), sf(x, z + 1.4, .1), sf(x + 2.8, z - .8, .1)], [.45, .62, .45], eye)
        ball(sf(x + sx * 5.6, z - 4.6, -.5), 2.4, plain("#ff9a8a", .7, .2), (1.15, .22, .7))
    lm = plain("#6a3a1e", .5)
    curve([sf(x, z, .1) for x, z in ((24.6, 14.8), (28, 13.2), (31.4, 14.8))], [.4, .55, .4], lm)
    sm = N("wirbel", .3); sm.col("#7feaf2"); sm.mana(1.0); sm = sm.m
    for cx, cz, dirn in ((13.5, 26, 1), (43, 12, -1), (16, 9.5, -1)):
        sw = [(cx + dirn * math.cos(t) * (.6 + t * .55), cz + math.sin(t) * (.6 + t * .55)) for t in [i * .35 for i in range(22)]]
        curve([sf(x, z, .05) for x, z in sw], [.3 + .25 * min(1, i / 6) for i in range(22)], sm)
    for x, z, r in ((40, 30, .7), (42.5, 28, .45), (10, 16, .55)): ball(sf(x, z, .2), r, sm, (1, .4, 1))
    st = plain("#c87a3a", .5)   # kleine Wurzelfüße
    for x0, dx in ((12, -3), (44, 3)): ball((x0 + dx, -2, 1.6), 2.6, st, (1.4, 1, .7))
def basaltsaeulen():
    """weicher Grashügel mit runden Kieseln statt Basaltsäulen"""
    g = N("huegel", .7, .2); X, Y, Z = g.xyz(); g.col(g.mix(g.mr(Z, -2, 6), "#5fb04a", "#9be06a")); g.b.inputs["Sheen Weight"].default_value = .6
    for x, w, h in ((1, 9, 8), (55, 9, 9), (7, 6, 4.5), (49, 6, 5)): ball((x, 3, 0), w, g.m, (1, .6, h / w))
    for x, z, r, c in ((3, 6.5, 2.6, "#c9c2e8"), (54, 7.5, 3.0, "#b9d8f0"), (8.5, 3.2, 1.6, "#f0c8d8"), (48, 3.6, 1.8, "#c9c2e8")):
        ball((x, -1.5, z), r, stone(c), (1.2, 1, .85))
    fl = plain("#ffffff", .6); fc = plain("#ffd84a", .5)
    for x, z in ((5.5, 7.6), (51, 8.2), (10.5, 4.2)):
        for i in range(5): a = i * math.tau / 5; ball((x + math.cos(a) * .55, -4.5, z + math.sin(a) * .55), .45, fl, (1, .3, 1))
        ball((x, -4.8, z), .3, fc)
def trieb(i):
    """Spross der Mutterpotato, Fuß bei 0/0"""
    if i == 2: lm = leafmat("#2f8a8a", "#7fe0d0", "#e6fffb", .8); st = plain("#3f8f86", .5)
    else: lm = leafmat(); st = plain("#5f9138", .5)
    curve([(0, 0, -1), (-.8, 0, 4), (.6, -.5, 9)], [1.1, .8, .5], st); leaf((.6, -.5, 8.8), .45, 7.5, 4.6, .9, lm); leaf((.6, -.5, 8.8), 2.65, 6.6, 4.2, .9, lm)
    if i: leaf((-.5, -.4, 5), .1, 5, 3, .6, lm)
    if i == 2: ball((.6, -1, 10), 1.3, glow("#befffa", .8))


S = {"sieb": (24, 10, sieb), "sieb_rutsche": (24, 10, sieb_rutsche), "trichter": (16, 12, trichter), "verteiler": (16, 16, verteiler), "werfer": (12, 12, werfer), "tuer": (4, 18, tuer), "tuer_offen": (4, 18, tuer_offen),
     "bett": (20, 6, bett), "ofen": (20, 20, ofen), "ofen_glut": (20, 20, ofen_glut), "stampfer": (20, 16, stampfer), "bohrer": (16, 12, bohrer), "lager": (20, 16, lager),
     "truhe_0": (16, 12, lambda: truhe(0)), "truhe_1": (16, 12, lambda: truhe(1)), "truhe_2": (16, 12, lambda: truhe(2)), "truhe_offen": (16, 12, truhe_offen)}
# Teile mit eigenem Drehpunkt: Ausschnitt (x0, z0, x1, z1)
T = {"werfer_arm": ((-8, -4, 14, 4), werfer_arm), "stampfer_kolben": ((-7, -8, 7, 2), stampfer_kolben), "bohrer_spitze": ((-6, -7, 6, 2), bohrer_spitze), "rutsche": ((-1, -2, 5, 4), pfeil_rutsche),
     "trieb_0": ((-10, -3, 10, 17), lambda: trieb(0)), "trieb_1": ((-10, -3, 10, 17), lambda: trieb(1)), "trieb_2": ((-10, -3, 10, 17), lambda: trieb(2))}


def main(only):
    want = lambda n: not only or any(n.startswith(o) for o in only)
    for n, (w, h, f) in S.items():
        if want(n):
            reset(); f(); q = max(w, h) + 2 * RAND; lights(q, (w / 2, h / 2)); a = shot(-RAND, -RAND, w + RAND, h + RAND, PPU, 48); save(outline(grade(a), 3.0) if n != "ofen_glut" else grade(a), "bau_" + n)
    for n, (b, f) in T.items():
        if want(n): reset(); f(); lights(max(b[2] - b[0], b[3] - b[1]), ((b[0] + b[2]) / 2, (b[1] + b[3]) / 2)); save(outline(grade(shot(*b, PPU, 48)), 3.0), "bau_" + n)
    for i in range(4):
        if want("band"): reset(); band(i); lights(22, (4, 2)); save(grade(shot(0, 0, 8, 4, 16, 64)), "bau_band_%d" % i)
        if want("aufzug"):
            reset(); aufzug(i); lights(22, (3, 4)); save(grade(shot(0, 0, 6, 8, 16, 64)), "bau_aufzug_%d" % i)
            reset(); eimer(i); lights(22, (3, 1)); save(outline(grade(shot(0, -1, 6, 3, 16, 48)), 2), "bau_eimer_%d" % i)
    if want("mutter"):
        B = (-6, -2, 62, 46)
        for face in ("schlaf", "wach"):
            reset(); mutter(face); basaltsaeulen(); lights(60, (28, 20)); save(outline(grade(shot(*B, 8, 48)), 4), "bau_mutter_" + face)
        dark_world(); mana_light(1.0); g = shot(*B, 8, 16); out = np.ones_like(g); out[..., 3] = np.clip(g[..., :3].max(-1) * 1.5, 0, 1) * (g[..., 3] > .5); save(out, "bau_mutter_glanz")


if __name__ == "__main__": main(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
