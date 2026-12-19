"""Pflanzen, Pilze, Steine und Tropfsteine für scripts/deko.gd, alle in einem Bild (grafik/deko.png).
blender -b -P deko.py -- [--nur 3,7]   Feld = 128 px = 24 Einheiten (12 Zellen), 8 Felder je Zeile.
Zeile 0-2 stehen auf dem Boden und wiegen im Wind, Zeile 3 steht still, Zeile 4 hängt von der Decke (Ansatz oben)."""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
import kit
G = 128

def halme(n, h, b, c0, c1, seed=0, spitz=.05, dick=.55):
    random.seed(seed)
    for i in range(n):
        x = (i / max(1, n - 1) - .5) * b + random.uniform(-.5, .5); nei = (x / b) * h * .9 + random.uniform(-1.2, 1.2); hh = h * random.uniform(.6, 1) * (1 - abs(x / b) * .5)
        m = plain(c0 if i % 3 else c1, .6, .25); curve([(x * .5, random.uniform(-1, 1), -1), (x * .5 + nei * .25, 0, hh * .55), (x * .5 + nei, 0, hh)], [dick, dick * .8, spitz], m)
def blume(x, h, c, mitte="#ffd24a", r=1.5, n=6, nei=0):
    curve([(x, 0, -1), (x + nei * .4, 0, h * .6), (x + nei, 0, h)], [.35, .3, .28], plain("#4f8a38", .6))
    leaf((x, -.3, 1.4), .9, 3.2, 1.5, .5, leafmat("#3f7a30", "#79b548")); leaf((x, -.3, 2.2), 2.3, 2.8, 1.4, .5, leafmat("#3f7a30", "#79b548"))
    for i in range(n): a = i * math.tau / n + .2; ball((x + nei + math.cos(a) * r * .72, -1, h + math.sin(a) * r * .72), r * .5, plain(c, .6, .2), (1.15, .4, 1.15))
    ball((x + nei, -1.6, h), r * .42, plain(mitte, .5), (1, .5, 1))
def laubkugel(teile, c0, c1, seed):
    s = N("laubk", .65, .25); a = s.noise(.9, 5); X, Y, Z = s.xyz(); s.col(s.mix(s.mr(a, .35, .65), c0, c1)); s.bump(a, .8, .8)
    for i, (x, z, r) in enumerate(teile): rock(x, z, r, s.m, random.uniform(-1, 1), seed + i, (1.1, .8, .9), .3, 4)
    random.seed(seed); lm = leafmat(c0, c1, shade(c1, .3))
    for i in range(34):
        x, z, r = teile[i % len(teile)]; w = random.uniform(-.4, math.pi + .4); leaf((x + math.cos(w) * r * .8, -r * .7 * random.random() - .6, z + math.sin(w) * r * .72), w + random.uniform(-.5, .5), random.uniform(1.4, 2.2), .9, .3, lm)
def farn(h, c0, c1, n=7, seed=1):
    random.seed(seed); lm = leafmat(c0, c1)
    for i in range(n):
        t = i / (n - 1) * 2 - 1; pts = [(t * u * h * .75, -abs(t) * .2 + (i % 3) * .3, (u * 1.5 - u * u * .85 * (.55 + abs(t))) * h) for u in [j / 10 for j in range(11)]]
        curve(pts, [.3] * 8 + [.15, .1, .05], plain(c0, .6))
        for j in range(2, 11):
            x, y, z = pts[j]; dx, dz = x - pts[j - 1][0], z - pts[j - 1][2]; a = math.atan2(dz, dx); L = h * .26 * (1.1 - j / 11)
            leaf((x, y - .1, z), a + 1.1, L, L * .45, .1, lm); leaf((x, y - .1, z), a - 1.1, L, L * .45, .1, lm)
def blattpflanze(h, c0, c1, n=6, w=3.4, seed=2):
    random.seed(seed); lm = leafmat(c0, c1)
    for i in range(n):
        t = i / (n - 1) * 2 - 1; a = math.pi / 2 - t * 1.05; L = h * (1 - abs(t) * .25) * random.uniform(.85, 1); leaf((t * .8, -(i % 2) * .8, 0), a, L, w, -t * 2.6, lm)
def pilz(x, h, r, hut, stiel="#e9dcc4", punkte=None, gl=None, nei=0):
    curve([(x, 0, -1), (x + nei * .5, 0, h * .5), (x + nei, 0, h)], [r * .34, r * .26, r * .3], plain(stiel, .7, .2) if not gl else glow(stiel, .25))
    bpy.ops.mesh.primitive_uv_sphere_add(segments=40, ring_count=24, radius=1, location=(x + nei, 0, h)); o = bpy.context.object
    for v in o.data.vertices:
        v.co.x *= r; v.co.y *= r * .8; v.co.z *= r * (.78 if v.co.z > 0 else .16)
    for f in o.data.polygons: f.use_smooth = True
    o.data.materials.append(glow(hut, gl) if gl else plain(hut, .35, .5))
    if punkte:
        for px, pz, pr in ((-.45, .42, .15), (.1, .58, .18), (.5, .3, .13), (-.1, .22, .12)): ball((x + nei + px * r, -r * .8 * math.sqrt(max(0, 1 - px * px - pz * pz * 1.5)) - .1, h + pz * r), pr * r, plain(punkte, .5), (1, .4, 1))
def steine(L, c, seed, flat=False):
    for i, (x, z, r) in enumerate(L): rock(x, z, r, stone(c, .5), (i % 2) * 1.5, seed + i, (1.25, 1, .85), .45, 3 if not flat else 2, flat)
def zapfen(x, L, r, c, seed, runter=True):
    """Tropfstein mit Ringen, Ansatz bei z = 0"""
    s = N("tropf", .55, .4); X, Y, Z = s.xyz(); a = s.noise(.35, 4, (1, 1, 2.5)); s.col(s.mix(s.mr(a, .3, .7), shade(c, -.22), shade(c, .2))); s.bump(s.noise(.6, 3, (.4, .4, 3)), .5, .6)
    n = 26; pts, rad = [], []
    for i in range(n):
        t = i / (n - 1); pts.append((x + .5 * math.sin(t * 4 + seed), 0, (-1 if runter else 1) * (t * L - 1.0))); rad.append(max(.06, r * ((1 - t) ** 1.25 * (1 + .12 * math.sin(t * 24 + seed)) + .35 * math.exp(-t * 9))))
    curve(pts, rad, s.m)
def ranke(x, L, c0, c1, seed, blatt=1.7):
    random.seed(seed); pts = [(x + math.sin(t * 5 + seed) * 1.1, 0, 1 - t * L) for t in [i / 12 for i in range(13)]]; curve(pts, .32, plain(shade(c0, -.2), .6)); lm = leafmat(c0, c1)
    for i in range(1, 13): p = pts[i]; leaf((p[0], -.4, p[2]), (-.5 if i % 2 else math.pi + .5) - .3, blatt * random.uniform(.8, 1.3), .9, .3, lm)
def drusen(c, e, f, seed, h=9):
    random.seed(seed); m = crystal(c, e, f)
    for x, k, an in ((0, 1, 0), (-2.6, .68, -.38), (2.7, .74, .36), (-4.6, .4, -.7), (4.6, .42, .7), (-1.2, .5, -.15), (1.3, .46, .2)): prism(x, -.6, h * k, 1.35 * (.6 + .5 * k), an, m, -1.2 if k < .55 else 0)
    steine([(-3.6, .3, 1.5), (3.4, .2, 1.7), (.2, 0, 1.9)], "#6d6779", seed)

F = {0: lambda: halme(13, 8, 9, "#5fa83c", "#8ecb52", 1), 1: lambda: (halme(7, 5, 7, "#5fa83c", "#8ecb52", 2), blume(-2.2, 7, "#fbf7ee", nei=-.6), blume(1.8, 9, "#fbf7ee", nei=.8)),
     2: lambda: (halme(7, 5, 7, "#5fa83c", "#8ecb52", 3), blume(-1.6, 8.6, "#ffc93c", "#c9772c", 1.6, nei=-.5), blume(2.4, 6.4, "#ffc93c", "#c9772c", 1.4, nei=.5)),
     3: lambda: (halme(7, 5, 7, "#5fa83c", "#8ecb52", 4), blume(-2.4, 6.4, "#b28ae0", nei=-.6, r=1.4), blume(.2, 9.6, "#9d78d8", r=1.5), blume(2.7, 7, "#b28ae0", nei=.6, r=1.4)),
     4: lambda: laubkugel([(-4, 2.6, 3.6), (3.6, 2.8, 4), (0, 4.6, 4.2)], "#3f8a34", "#79be4a", 5), 5: lambda: farn(11, "#2f7a3c", "#68b556"),
     6: lambda: (halme(6, 4, 9, "#5fa83c", "#8ecb52", 6), pilz(-1, 5, 3.1, "#d8443a", punkte="#fff4e4"), pilz(3.2, 2.8, 1.8, "#d8443a", punkte="#fff4e4")), 7: lambda: halme(15, 13, 8, "#c9a24c", "#e8cb74", 7),
     8: lambda: (halme(9, 9, 9, "#b28c42", "#d9b660", 8), curve([(-1, 0, -1), (0, 0, 6), (3, 0, 10)], [.5, .35, .1], bark("#7a5a3c")), curve([(0, 0, 4), (-3, 0, 8.4)], [.35, .1], bark("#7a5a3c"))),
     9: lambda: (curve([(0, 0, -1), (.4, 0, 4), (-1, 0, 8.4)], [.6, .45, .1], bark("#8a6a48")), curve([(.3, 0, 3), (3, 0, 6), (4, 0, 9)], [.4, .28, .08], bark("#8a6a48")), curve([(.2, 0, 2.2), (-3.4, 0, 4.6), (-4.6, 0, 7)], [.4, .26, .08], bark("#8a6a48")), curve([(2.6, 0, 5.4), (5.4, 0, 6)], [.22, .06], bark("#8a6a48"))),
     10: lambda: (ball((0, 0, 3), 3.4, _kakt(), (1, .9, 1.05)), ball((3.4, -.6, 1.6), 1.9, _kakt(), (1, .9, 1)), blume_oben(0, 6.6), blume_oben(3.4, 3.5, .8)),
     11: lambda: blattpflanze(12, "#1f6a3c", "#4fb054"), 12: lambda: farn(13, "#1d6b44", "#46a862", 9, 3), 13: lambda: (blattpflanze(8, "#2a7a44", "#63b957", 5, 2.4, 5), blume(0, 10, "#ef6a8a", "#ffd24a", 2, 5)),
     14: lambda: [(curve([(x, 0, -1), (x + n, 0, h)], [.6, .5], plain("#a5bf4e", .4)), [disc(x + n * z / h, z, .72, plain("#7f9a38", .5), 0, .5, .1) for z in range(2, int(h), 3)], leaf((x + n, -.3, h), 1.1, 3.6, 1, -.6, leafmat("#6f9a34", "#b2d45c")), leaf((x + n * .8, -.3, h * .8), 2.3, 3.4, 1, .6, leafmat("#6f9a34", "#b2d45c"))) for x, n, h in ((-2.6, -.6, 8), (.6, .3, 12), (3, .9, 6))],
     15: lambda: (halme(9, 7, 9, "#b9d4e4", "#eaf6ff", 9, .1, .5), curve([(0, 0, -1), (.6, 0, 8)], [.3, .1], plain("#9ac0d8"))),
     16: lambda: (pilz(-1.4, 6, 2.6, "#a8744c"), pilz(2.2, 3.8, 2, "#b98556", nei=.5), pilz(-4, 2.4, 1.3, "#a8744c", nei=-.3)),
     17: lambda: (pilz(-1.2, 7.6, 2.5, "#3fd8dc", "#8fdfe0", "#d8ffff", .55, -.4), pilz(2.4, 4.8, 1.9, "#3fd8dc", "#8fdfe0", None, .55, .5), pilz(-4, 3, 1.2, "#3fd8dc", "#8fdfe0", None, .55, -.4)),
     18: lambda: (pilz(0, 9, 2.4, "#c07af0", "#b79adf", "#f4dcff", .55, .5), pilz(-3, 5.4, 1.8, "#c07af0", "#b79adf", None, .55, -.5), pilz(3.4, 3.6, 1.3, "#c07af0", "#b79adf", None, .55, .5)),
     19: lambda: farn(8, "#2c7a72", "#58b8a0", 7, 4), 20: lambda: (halme(9, 5, 11, "#4f8f4a", "#86b860", 10)), 21: lambda: halme(11, 15, 5, "#6a9a3c", "#93bc52", 11), 22: lambda: (halme(9, 6, 9, "#7a4f9a", "#b27fd0", 12), blume(1, 8, "#d8a0f4", "#fff0ff", 1.3)),
     23: lambda: laubkugel([(-3, 2.4, 3), (3, 2.2, 3.2), (0, 3.6, 3.6)], "#1f6a3a", "#3f9a4c", 9),
     24: lambda: steine([(-1.5, 1.2, 3), (3, .6, 1.9)], "#8a8596", 1), 25: lambda: steine([(-4, .6, 2), (0, 1.6, 3.4), (4, .4, 1.7), (2, 3.8, 1.5)], "#8a8596", 5), 26: lambda: (zapfen(-.6, 13, 2.8, "#8a8496", 1, False), zapfen(3.4, 6.5, 1.8, "#8a8496", 4, False), zapfen(-4.2, 4.4, 1.5, "#8a8496", 6, False)),
     27: lambda: drusen("#2bc4d6", "#12a0b8", .9, 1), 28: lambda: drusen("#a56be8", "#7a3cc8", .8, 3, 8), 29: lambda: drusen("#bfe6fb", "#6ab4e4", .35, 4, 10), 30: lambda: steine([(-3, .8, 2.4), (2, 1.4, 3.2), (5, .2, 1.2)], "#c2b08e", 8), 31: lambda: steine([(-2, 1, 2.7), (3, .8, 2.2)], "#c99c66", 12),
     32: lambda: (zapfen(0, 15, 2.7, "#8a8496", 2), zapfen(-3.6, 8, 1.8, "#8a8496", 5)), 33: lambda: (zapfen(-1, 9, 2, "#8a8496", 3), zapfen(2.4, 13, 2.2, "#8a8496", 8), zapfen(5, 5, 1.3, "#8a8496", 6), zapfen(-4.4, 5.4, 1.5, "#8a8496", 9)),
     34: lambda: (ranke(-2.6, 13, "#3a7a3a", "#78b44e", 1), ranke(1.2, 19, "#3a7a3a", "#78b44e", 2), ranke(4.2, 9, "#3a7a3a", "#78b44e", 3)), 35: lambda: [curve([(x, 0, 1), (x + n * .4, 0, -L * .5), (x + n, 0, -L)], [.7, .45, .08], bark("#7a5638")) for x, n, L in ((-2.4, -1.2, 10), (0, .8, 15), (2.2, 1.6, 9), (3.8, -.4, 6))],
     36: lambda: (ranke(-1.6, 15, "#23786e", "#55c0ae", 4, 1.4), ranke(2.2, 11, "#23786e", "#55c0ae", 5, 1.4), [ball((x, -.8, z), .75, glow("#6ff0f0", .9)) for x, z in ((-1.6, -14.6), (2.4, -10.8), (-.9, -7))]),
     37: lambda: [prism2(x, L, r) for x, L, r in ((-3.4, 7, 1.1), (0, 13, 1.6), (3, 9, 1.2), (5.2, 4.4, .8), (-5.4, 4, .8))], 38: lambda: (ranke(-1.8, 12, "#6a3f8c", "#b07ad0", 6, 1.4), ranke(2, 16, "#6a3f8c", "#b07ad0", 7, 1.4), [ball((x, -.8, z), .75, glow("#d8a0ff", .9)) for x, z in ((-1.4, -11.6), (2.2, -15.6), (1.2, -8))])}
def _kakt():
    s = N("kakt", .5, .3); X, Y, Z = s.xyz(); s.col(s.mix(s.mr(s.math("ABSOLUTE", s.math("SINE", s.mul(X, 3))), .2, .9), "#2f7448", "#5aa868")); return s.m
def blume_oben(x, z, r=1.1):
    for i in range(6): a = i * math.tau / 6; ball((x + math.cos(a) * r * .7, -1, z + math.sin(a) * r * .5), r * .5, plain("#f07a9a", .6), (1, .5, 1))
    ball((x, -1.5, z), r * .4, plain("#ffd24a"))
def prism2(x, L, r): curve([(x, 0, 1), (x, 0, -L * .5), (x + .2, 0, -L)], [r, r * .62, .05], crystal("#bfe6fb", "#6ab4e4", .25))

def main():
    av = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []; p = os.path.join(OUT, "deko.png"); ges = np.zeros((G * 5, G * 8, 4), np.float32); nur = None
    if av: nur = [int(i) for i in av[-1].split(",")]; im = bpy.data.images.load(p); im.colorspace_settings.name = "Non-Color"; ges = np.array(im.pixels[:], dtype=np.float32).reshape(G * 5, G * 8, 4)[::-1].copy()
    for n, f in F.items():
        if nur and n not in nur: continue
        reset(); random.seed(n); f(); haengt = n >= 32; z0 = -22 if haengt else -2
        lights(24, (0, z0 + 12)); a = outline(grade(shot(-12, z0, 12, z0 + 24, G / 24, 40)), 1.5, None, .9, .4)
        # am Ansatz weich auslaufen, damit nichts unter der Bodenkante klebt
        ges[n // 8 * G:(n // 8 + 1) * G, n % 8 * G:(n % 8 + 1) * G] = a; print("DEKO", n, flush=True)
    save(ges, "deko")

if __name__ == "__main__": main()
