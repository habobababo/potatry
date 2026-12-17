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
# 0 Erde: Körnung, kleine Kiesel (Akzent), Wurzelfasern
n = fbm(1.6, 2, 1) * .09 + fbm(.8, 8, 2) * .05; peb = blob_layer(40, 1.6, 3.0, 3, 1.3); peb2 = blob_layer(160, .8, 1.5, 33)
L = n + (peb - .35) * .14 * (peb > 0) - .1 * (peb2 > .2) * (peb < .1)
P.append(pack(L, (peb > .05) * (.55 + peb * .45), n + peb * .8))
# 1 Sand: feines Korn, Wellen, Glitzer
g = fbm(.3, 20, 4) * .055; rip = np.sin((xx + 6 * fbm(2, 1, 5) * 3) * 2 * np.pi / 16 + yy * 2 * np.pi / 64) * .035; sp = (rng.random((T, T)) > .985) * 1.0
P.append(pack(g + rip, sp, g + rip * 2))
# 2 Fels: Platten (Worley-Kanten), Risse, Mineralpunkte
d1, d2, idx = worley(5, 6, .9); edge = sm(0, 3.5, d2 - d1); tone = ((idx * 37) % 11) / 11 - .5; nn = fbm(1.4, 3, 7)
L = .07 * tone + .045 * nn - .2 * (1 - edge) + .06 * sm(.75, 1, edge) * (yy % 2 == 0) * 0; facet = .06 * np.clip(-(np.gradient(d1)[0] + np.gradient(d1)[1]) * 3, -1, 1)
P.append(pack(L + facet, (rng.random((T, T)) > .992) * 1.0, nn * .4 + edge * .9 - .4))
# 3 Erz: Fels + große Erzklumpen (Akzent mit Glanzkante)
ore = blob_layer(46, 3.5, 7.5, 8, 1.2) * (fbm(1, 2, 9) > -.9); P.append(pack(L + facet - .05 * ore, sm(.05, .3, ore), edge * .7 + ore * 1.2 - .4))
# 4 Holz: senkrechte Fasern, Astlöcher
wv = fbm(2.2, 1, 10) * 6; fib = np.sin((xx + wv) * 2 * np.pi / 5.3) * .5 + .5; fib2 = fbm(.4, 6, 11); knot = blob_layer(5, 3, 4.5, 12, .6)
P.append(pack(-.1 * fib ** 3 + .05 * fib2 * np.sign(fib2) * .5 - .2 * sm(.4, .9, knot) + .08 * (knot > 0) * (knot < .4), knot * 0, fib * .8 + knot))
# 5 Laub: Blätterbüschel mit Lichtkante
lf = blob_layer(110, 2.0, 4.0, 13, .8); lf2 = blob_layer(80, 1.5, 3, 14, .8); hl = np.roll(np.roll(lf, 1, 0), 1, 1)
P.append(pack(.18 * lf - .14 * (lf < .08) + .08 * (lf2 - .3), sm(.6, 1, lf - hl * .6) * .8 + (rng.random((T, T)) > .997), lf * 1.3))
# 6 Kristall: Facetten, Glanzlinien
d1, d2, idx = worley(4, 15, 1.0); ang = ((idx * 53) % 7) / 7; fac = ang - .5 + .25 * np.sin((xx - yy) * .5) * 0; ln = (np.abs(((xx + yy * .5 + idx * 9) % 17) - 8.5) < .6) * 1.0
P.append(pack(.16 * fac - .3 * (1 - sm(0, 2, d2 - d1)), np.clip(ln + sm(.8, 1, ang), 0, 1), fac))
# 7 Kohle: Bruchkanten mit Glanz
d1, d2, idx = worley(7, 16, 1.0); e = sm(0, 2, d2 - d1); t = ((idx * 29) % 5) / 5
P.append(pack(.12 * t - .18 * (1 - e), (sm(.9, 1, e) * (t > .6)) + (rng.random((T, T)) > .99), t + e))
# 8 Mauer: Ziegel 8 x 4 Bildpunkte im Verband, Fugen
row = (yy // 4).astype(int); off = (row % 2) * 4; bx = ((xx + off) // 8).astype(int); fx = (xx + off) % 8; fy = yy % 4; joint = (fx == 0) | (fy == 3)
brick = ((bx * 31 + row * 17) % 7) / 7 - .5; P.append(pack(np.where(joint, -.25, .1 * brick + .04 * fbm(.5, 8, 17) + .06 * (fy == 0)), joint * 1.0, np.where(joint, -1, .4 + .3 * (fy == 0))))
# 9 Basalt: Säulen mit Querfugen
col = (xx // 6).astype(int); cf = xx % 6; seg = ((yy + col * 7) % 22) < 1; ct = ((col * 13) % 5) / 5 - .5
P.append(pack(.08 * ct + .07 * (cf == 1) - .14 * (cf == 5) - .22 * seg + .03 * fbm(.6, 6, 18), (cf == 1) * .5, np.where(seg, -1, .3 - .2 * (cf == 5))))
# 10 Grundgestein: dunkle Schraffur
P.append(pack(-.1 * (((xx + yy) % 6) < 1) + .05 * fbm(1.2, 3, 19), None, fbm(1.2, 3, 19)))
# 11 Knollen in der Erde: eingebettete Kartoffeln
kn = blob_layer(14, 5, 8, 20, 1.5); P.append(pack(.1 * kn - .12 * (kn > 0) * (kn < .18) + P[0][..., 0] - .5, sm(.12, .3, kn), kn * 1.5))
# 12 Metall (lose Barren-/Kupferkörner)
P.append(pack(.06 * fbm(.4, 10, 21) + .08 * np.sin(yy * 2 * np.pi / 4), (rng.random((T, T)) > .97) * 1.0, np.sin(yy * 2 * np.pi / 4)))
# 13 Flüssigkeit: Wellen (wird im Shader verschoben)
P.append(pack(.08 * fbm(1.8, 2, 22) + .04 * fbm(.8, 6, 23), sm(1.1, 1.8, fbm(1.6, 3, 24)), fbm(1.8, 2, 22)))
# 14 Gras/Moos (Kante oben)
P.append(pack(.08 * fbm(.5, 8, 25), (rng.random((T, T)) > .5) * 1.0))
# 15 glatt
P.append(pack(np.zeros((T, T))))

atlas = np.zeros((T * 4, T * 4, 4), np.float32); atlas[..., 3] = 1
for i, p in enumerate(P): atlas[(i // 4) * T:(i // 4 + 1) * T, (i % 4) * T:(i % 4 + 1) * T, :3] = p
im = bpy.data.images.new("m", T * 4, T * 4, alpha=True); im.colorspace_settings.name = "Non-Color"; im.pixels = atlas[::-1].ravel(); im.filepath_raw = os.path.join(OUT, "gelaende_muster.png"); im.file_format = "PNG"; im.save(); print("GRAFIK gelaende_muster")
