"""Kachelbare Detailmuster fürs Gelände: 4 x 4 Kacheln zu je 128 x 128 (= 32 x 32 Zellen).
R = Helligkeit (0.5 = unverändert), G = Akzent (Erz, Kiesel, Glanz), B = Höhe (für Licht von oben links).
blender -b -P muster.py"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from kit import OUT
import bpy
T = 128; rng = np.random.default_rng(7)
yy, xx = np.mgrid[0:T, 0:T].astype(np.float32)

def fbm(beta=2.0, lo=1, seed=0):
    """periodisches Rauschen über das Spektrum"""
    r = np.random.default_rng(seed); f = np.fft.fftfreq(T) * T; k = np.hypot(*np.meshgrid(f, f)); k[0, 0] = 1
    a = (k ** -beta) * (k >= lo); n = np.real(np.fft.ifft2(a * np.exp(2j * np.pi * r.random((T, T)))))
    return (n - n.mean()) / (n.std() + 1e-9)
def worley(n, seed, jit=1.0, f2=False):
    r = np.random.default_rng(seed); g = T / n; pts = []
    for j in range(n):
        for i in range(n): pts.append(((i + .5 + (r.random() - .5) * jit) * g, (j + .5 + (r.random() - .5) * jit) * g))
    d1 = np.full((T, T), 1e9, np.float32); d2 = d1.copy(); idx = np.zeros((T, T), np.int32)
    for k, (px, py) in enumerate(pts):
        for ox in (-T, 0, T):
            for oy in (-T, 0, T):
                d = np.hypot(xx - px - ox, yy - py - oy); m = d < d1; d2 = np.where(m, d1, np.minimum(d2, d)); idx = np.where(m, k, idx); d1 = np.minimum(d1, d)
    return d1, d2, idx
def sm(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def blob_layer(n, rmin, rmax, seed, squash=1.0):
    """weiche Klümpchen (periodisch): Höhe 0..1"""
    r = np.random.default_rng(seed); h = np.zeros((T, T), np.float32)
    for _ in range(n):
        cx, cy, rr = r.random() * T, r.random() * T, r.uniform(rmin, rmax)
        for ox in (-T, 0, T):
            for oy in (-T, 0, T):
                d = np.hypot((xx - cx - ox), (yy - cy - oy) * squash) / rr; h = np.maximum(h, np.clip(1 - d * d, 0, 1))
    return h

def pack(L, A=None, H=None): 
    A = np.zeros((T, T)) if A is None else A; H = L if H is None else H
    return np.stack([np.clip(.5 + L, 0, 1), np.clip(A, 0, 1), np.clip(.5 + H * .5, 0, 1)], -1)

P = []
def dome(h): return np.sqrt(np.clip(h, 0, 1))
def soft_cells(n, seed, jit=.8, gap=2.2):
    """weiche Kissen (abgerundete Zellen) statt Platten mit Rissen"""
    d1, d2, idx = worley(n, seed, jit); e = sm(0, gap, d2 - d1); return e, idx, d1
# Stil „weich und hell“: ruhige Flächen, runde Formen, kaum Kontrast. R = Helligkeit, G = Akzent, B = Höhe
# 0 Erde: weich gewölkt, ein paar runde Kieselchen
n = fbm(1.9, 1, 1) * .05; peb = blob_layer(14, 1.8, 2.8, 3, 1.25)
P.append(pack(n + .05 * dome(peb), sm(.05, .4, peb) * .75, n * .6 + dome(peb) * .9))
# 1 Sand: sehr fein, sanfte Dünenwellen, wenig Glitzer
rip = np.sin((xx + 4 * fbm(2.2, 1, 5)) * 2 * np.pi / 32 + yy * 2 * np.pi / 128) * .03; sp = (rng.random((T, T)) > .996) * 1.0
P.append(pack(fbm(1.4, 4, 4) * .025 + rip, sp * .8, rip * 2))
# 2 Stein: ruhige Fläche, große weiche Flecken, ein paar runde eingebettete Kiesel
big = fbm(2.4, 1, 6); stp = blob_layer(9, 3.0, 5.0, 26, 1.2); sd = dome(stp)
P.append(pack(.045 * big + .06 * sd, sm(.3, 1, sd) * .25, big * .4 + sd * .5))
# 3 Erz: Stein + runde, glänzende Nuggets
nug = blob_layer(10, 3.2, 5.5, 8, 1.1); nd = dome(nug)
P.append(pack(.045 * big + .04 * nd, sm(.0, .15, nug), np.maximum(big * .5, nd * 1.6 - .4)))
# 4 Holz: breite, weiche Bretter mit sanfter Maserung
wv = fbm(2.4, 1, 10) * 3; fib = np.sin((xx + wv) * 2 * np.pi / 10.67) * .5 + .5; board = ((xx // 32) % 2) * .03
P.append(pack(-.04 * fib ** 2 + board - .1 * sm(.9, 1, np.abs(((xx % 32) - 16) / 16)), None, fib * .4))
# 5 Laub: runde Blätterbällchen mit Lichtpunkt
lf = blob_layer(46, 3.0, 5.5, 13, .9); hl = np.roll(np.roll(lf, 2, 0), 2, 1)
P.append(pack(.12 * dome(lf) - .1 * (lf <= 0), sm(.55, 1, lf - hl * .5) * .7, dome(lf) * 1.3 - .3))
# 6 Kristall: große, glatte Facetten mit einem Glanzstreifen
d1, d2, idx = worley(3, 15, 1.0); ang = ((idx * 53) % 5) / 5; ln = (np.abs(((xx + yy * .6 + idx * 21) % 48) - 24) < 1.5) * 1.0
P.append(pack(.1 * (ang - .5) - .12 * (1 - sm(0, 2.5, d2 - d1)), np.clip(ln * .9 + sm(.8, 1, ang) * .5, 0, 1), ang - .5))
# 7 Kohle: glänzende runde Brocken
co = blob_layer(18, 4, 6.5, 16, 1.0); cd = dome(co)
P.append(pack(.1 * cd - .08 * (co <= 0), sm(.75, 1, cd - np.roll(np.roll(cd, 2, 0), 2, 1) * .3) * .8, cd * 1.4 - .4))
# 8 Mauer: gerundete Ziegel 16 x 8 Texel, helle Fugen
row = (yy // 8).astype(int); off = (row % 2) * 8; bx = ((xx + off) // 16).astype(int); fx = (xx + off) % 16; fy = yy % 8
ex = np.minimum(fx, 15 - fx) / 2.0; ey = np.minimum(fy, 7 - fy) / 2.0; br = sm(0, 1, np.minimum(ex, ey)); brick = ((bx * 31 + row * 17) % 5) / 5 - .5
P.append(pack(.035 * brick + .05 * br - .06 * (1 - br), (1 - br) * .6, br * 1.2 - .5))
# 9 Basalt: weiche, runde Säulenköpfe (dunkler Zierstein)
col = (xx // 16).astype(int); cf = (xx % 16) / 15.0; seg = ((yy + col * 11) % 32) / 31.0; cyl = np.sin(cf * np.pi); cap = sm(0, .08, seg) * sm(1, .92, seg)
P.append(pack(.06 * cyl * cap - .06 * (1 - cap) + .02 * (((col * 13) % 3) - 1), sm(.85, 1, cyl) * cap * .4, cyl * cap - .4))
# 10 Grundgestein: ruhig, große dunkle Wolken
g10 = fbm(2.6, 1, 19); P.append(pack(.05 * g10, None, g10 * .6))
# 11 Knollen in der Erde: eingebettete runde Kartoffeln
kn = blob_layer(8, 6, 9, 20, 1.35); kd = dome(kn)
P.append(pack(P[0][..., 0] - .5 + .06 * kd, sm(.0, .12, kn), np.maximum(P[0][..., 2] * 2 - 1, kd * 1.5 - .3)))
# 12 Metall: weiche Barrenrillen mit Glanz
P.append(pack(.04 * np.sin(yy * 2 * np.pi / 16) + .02 * fbm(.8, 6, 21), sm(.8, 1, np.sin(yy * 2 * np.pi / 16)) * .5, np.sin(yy * 2 * np.pi / 16)))
# 13 Flüssigkeit: ruhige Wellen (wird im Shader verschoben)
P.append(pack(.06 * fbm(2.2, 1, 22) + .02 * fbm(1.2, 4, 23), sm(1.2, 1.9, fbm(2.0, 2, 24)), fbm(2.2, 1, 22)))
# 14 Gras/Moos
P.append(pack(.04 * fbm(1.2, 4, 25), None))
# 15 glatt
P.append(pack(np.zeros((T, T))))

atlas = np.zeros((T * 4, T * 4, 4), np.float32); atlas[..., 3] = 1
for i, p in enumerate(P): atlas[(i // 4) * T:(i // 4 + 1) * T, (i % 4) * T:(i % 4 + 1) * T, :3] = p
im = bpy.data.images.new("m", T * 4, T * 4, alpha=True); im.colorspace_settings.name = "Non-Color"; im.pixels = atlas[::-1].ravel(); im.filepath_raw = os.path.join(OUT, "gelaende_muster.png"); im.file_format = "PNG"; im.save(); print("GRAFIK gelaende_muster")
