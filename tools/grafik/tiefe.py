"""Maschinen der Tiefe (seit 19.12.2026): Förderkorb, Erdwärmewerk, Erdherz.   blender -b -P tiefe.py"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
from maschinen import RAND, PPU, BRASS, DARK, IRON, COPPER

def schacht():
    """14 breit, Kachel 16 hoch"""
    box(1, -20, 13, 40, plain("#1d1a2a", .9), 2.2, .6, 0)
    for x in (0, 12): box(x, -20, x + 2, 40, wood("#8d5f36", (2, 1, .25)), -.6, 3.4, .25)
    for x in (4.2, 9.2): box(x, -20, x + .6, 40, metal("#aeb8cb", .3), .6, .7, .1)
    for k in range(-1, 4):
        box(0, k * 16 + 7, 14, k * 16 + 9, wood("#7a4f2c"), .9, 1.2, .25)
        for x in (1, 13): ball((x, -2.5, k * 16 + 8), .5, metal(BRASS, .3))

def kopf():
    """Antrieb oben: 18 breit, 12 hoch"""
    poly([(1, 2.5), (17, 2.5), (14.5, 9), (3.5, 9)], metal("#5f6c8c", .4), 0, 5, .6); box(0, 1, 18, 3.4, metal(BRASS, .3), -.2, 6, .4)
    for x in (5.6, 12.4): disc(x, 6.2, 2.6, metal(BRASS, .25), -3, .9, .3); disc(x, 6.2, 1.1, metal(DARK), -3.6, .6, .2)
    disc(9, 10, 1.1, glow(MANA, 1.3), -1.5, .8, .2)

def korb():
    box(2.4, 2, 11.6, 3.6, metal(DARK), -3, 6, .3); box(2.4, 13, 11.6, 14.4, metal(BRASS, .3), -3, 6, .4)
    for x in (2.6, 10.4): box(x, 3, x + 1, 13.4, metal(BRASS, .3), -3.4, 1, .2)
    for x, z, r, c in ((5, 5, 1.6, "#e0926a"), (8.6, 5.1, 1.8, "#c08850"), (6.9, 7.3, 1.5, "#4fe6f0")): ball((x, -3, z), r, plain(c, .4))
    curve([(7, -2, 14), (7, -2, 18)], .5, metal("#aeb8cb", .3))

def erdwaerme():
    box(0, 0, 28, 3, metal(DARK), 0, 8, .5)
    for x in (2.5, 11.5, 20.5): box(x, -1, x + 5, 4, stone("#4a3a44", .5), -1, 7, .6)
    box(2, 3, 26, 10, metal("#7a3f34", .4), 0, 7, 1.2); box(1, 9.2, 27, 11, metal(BRASS, .3), 0, 7.6, .4)
    for x in (6, 14, 22): disc(x, 6.3, 2.5, metal(BRASS, .3), -3.4, .9, .3); disc(x, 6.3, 1.8, glow("#ff7a1e", 1.5), -4, .5, .2)
    for x, h in ((6, 18.4), (14, 20), (22, 18.4)): box(x - 2, 10.4, x + 2, h - 1, metal("#5f6c8c", .4), .4, 4, .8); box(x - 2.6, h - 1.8, x + 2.6, h, metal(COPPER, .28), .2, 5, .5)
    curve([(8, -1.5, 14), (10, -2, 15.4), (12, -1.5, 14)], .7, metal(COPPER, .28)); curve([(16, -1.5, 14), (18, -2, 15.4), (20, -1.5, 14)], .7, metal(COPPER, .28))

def erdherz():
    """48 breit, 44 hoch: ein steinernes Herz mit Glut in den Adern, von Wurzeln gehalten"""
    n = 64; pts = []
    for i in range(n):
        t = i / n * math.tau; x = 16 * math.sin(t) ** 3; z = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((24 + x * 1.06, 25 + z * 1.02))
    poly(pts, stone("#7a3f55", .35), 0, 13, 5.5)
    g = glow("#ff6a3c", 1.7)
    for c in ([(24, 34), (23, 28), (25, 21), (23.6, 12)], [(23, 28), (17, 31), (13, 35)], [(24.6, 23), (31, 27), (36, 33)], [(24.6, 20), (18, 21), (12.5, 26)], [(24.4, 17), (30, 19), (33.5, 23)]):
        curve([(x, -8.2 + abs(x - 24) * .1, z) for x, z in c], [1.0, .85, .7, .25][:len(c)] if len(c) == 4 else [.8, .6, .15], g, 6)
    w = bark("#8a6248"); w2 = bark("#6a4938")
    for s in (-1, 1):
        curve([(24 + s * 23, 0, 0), (24 + s * 21, -2, 9), (24 + s * 17, -4, 18), (24 + s * 18, -2, 29)], [3.4, 2.6, 1.8, .5], w, 8)
        curve([(24 + s * 12, -2, 0), (24 + s * 11, -6, 6), (24 + s * 6, -8.5, 11), (24 + s * 1, -8.4, 13)], [2.8, 2.1, 1.4, .4], w2, 8)
        curve([(24 + s * 19, 3, 0), (24 + s * 16, 3, 24), (24 + s * 10, 1, 40)], [2.4, 1.6, .5], w2, 8)
    for x, r in ((3, 2.6), (9, 2), (39, 2.2), (45, 2.8), (24, 2.2)): rock(x, r * .6, r, stone("#54455f"), -5, int(x))

def main(only):
    want = lambda n: not only or n in only
    if want("foerderkorb_schacht"): reset(); schacht(); lights(22, (7, 8)); save(grade(shot(0, 0, 14, 16, 12, 48)), "bau_foerderkorb_schacht")
    if want("foerderkorb"): reset(); kopf(); lights(22, (9, 6)); save(outline(grade(shot(0, 0, 18, 12, 12, 48)), 2.4), "bau_foerderkorb")
    if want("symbol"): reset(); schacht_kurz(); lights(26, (7, 9)); save(outline(grade(shot(-4, -2, 18, 20, 128 / 22, 48)), 1.7), "symbol_foerderkorb")
    for n, w, h, f in (("erdwaerme", 28, 20, erdwaerme), ("erdherz", 48, 44, erdherz)):
        if want(n): reset(); random.seed(3); f(); q = max(w, h) + 2 * RAND; lights(q, (w / 2, h / 2)); save(outline(grade(shot(-RAND, -RAND, w + RAND, h + RAND, PPU, 48)), 3.0), "bau_" + n)

def schacht_kurz():
    for x in (0, 12): box(x, 0, x + 2, 19, wood("#8d5f36", (2, 1, .25)), -.6, 3.4, .25)
    box(0, 17, 14, 19, metal(BRASS, .3), -.8, 4, .4); box(1, 0, 13, 18, plain("#1d1a2a", .9), 2.2, .6, 0); korb()

if __name__ == "__main__": main(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
