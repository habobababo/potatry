"""Gebirgskette am Horizont (welt_berge, 4096 x 320, wiederholt sich waagrecht) und Blätterfläche (welt_laub, 1024 = 128 Zellen).
Berge: R = Licht, G = Schnee, B = Entfernung, A = Deckung. Laub: R = Helligkeit (0.5 = mittel).
blender -b -P fern.py -- [berge laub]"""
import sys, os
import numpy as np, bpy
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "grafik")
def sm(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def sichern(name, o):
    h, w = o.shape[:2]; im = bpy.data.images.new(name, w, h, alpha=True); im.colorspace_settings.name = "Non-Color"; im.alpha_mode = "CHANNEL_PACKED"
    im.pixels = np.clip(o, 0, 1).astype(np.float32)[::-1].ravel(); im.filepath_raw = os.path.join(OUT, name + ".png"); im.file_format = "PNG"; im.save(); print("GRAFIK", name, w, h)

def perlin(X, Z, nx, seed):
    """Gradientenrauschen, waagrecht nach nx Feldern periodisch"""
    r = np.random.default_rng(seed); w = r.random((nx, 64)) * 2 * np.pi; gx, gz = np.cos(w), np.sin(w)
    i, j = np.floor(X).astype(int), np.floor(Z).astype(int); fx, fz = X - i, Z - j
    g = lambda a, b: gx[(i + a) % nx, (j + b) % 64] * (fx - a) + gz[(i + a) % nx, (j + b) % 64] * (fz - b)
    u, v = [t * t * t * (t * (t * 6 - 15) + 10) for t in (fx, fz)]
    return ((g(0, 0) * (1 - u) + g(1, 0) * u) * (1 - v) + (g(0, 1) * (1 - u) + g(1, 1) * u) * v) * 1.5

def berge():
    W, H, NZ, DZ, S = 4096, 320, 1150, .88, 2
    z, x = np.mgrid[0:NZ, 0:W].astype(np.float32); z *= DZ
    warp = perlin(x / 256, z / 256, 16, 1) * 46; warp2 = perlin(x / 256, z / 256 + 9, 16, 2) * 46
    h = np.zeros_like(x); gew = np.ones_like(x); amp, n = 1.0, 9
    for o in range(6):      # Grate: gefaltetes Rauschen, kleine Grate nur auf den großen
        L = W / n; q = 1 - np.sqrt(perlin((x + warp) / L, (z + warp2) / L + o * 7, n, 10 + o) ** 2 + .0016) * 1.7; q = np.clip(q, 0, 1)
        h += q * amp * gew; gew = np.clip(gew * q * 1.35, 0, 1); amp *= .43; n *= 2
    h = (h - h.min()) / (h.max() - h.min()); t = z / (NZ * DZ)
    h = h * (.25 + .75 * sm(.05, .75, t)) * 235
    hx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2; hz = np.gradient(h, DZ, axis=0); nn = np.sqrt(hx * hx + hz * hz + 1)
    li = np.clip((hx * .62 + .50 + hz * .60) / nn, 0, 1) * .85 + .08          # Licht von links oben, etwas von vorn
    flach = 1 / nn; fl = perlin(x / 64, z / 64, 64, 30) * 16 + perlin(x / 21.333, z / 21, 192, 31) * 7
    schnee = sm(112, 136, h + fl) * sm(.30, .52, flach + .10 * sm(150, 210, h))
    aus = np.zeros((H * S, W, 4), np.float32); oben = np.zeros(W); zeile = np.arange(H * S)[:, None]
    for k in range(NZ):     # von vorn nach hinten: nur was über die bisherige Kante ragt, ist zu sehen
        y = (z[k] * .085 + h[k]) * S; m = (zeile >= oben) & (zeile < y)
        r, c = np.nonzero(m); aus[r, c, 0] = li[k, c]; aus[r, c, 1] = schnee[k, c]; aus[r, c, 2] = k / NZ; aus[r, c, 3] = 1; oben = np.maximum(oben, y)
    print("GRAFIK höchster Punkt", oben.max() / S, "von", H); a = aus[..., 3:]; aus[..., :3] *= a
    aus = aus.reshape(H, S, W, 4).mean(1); aus[..., :3] /= np.maximum(aus[..., 3:], 1e-3); sichern("welt_berge", aus[::-1])

def laub():
    T = 1024; r = np.random.default_rng(5); o = np.full((T, T), .22, np.float32)
    n = 13; g = T / n; bue = [((i + .5 + r.uniform(-.45, .45)) * g, (j + .5 + r.uniform(-.45, .45)) * g, r.uniform(44, 66)) for i in range(n) for j in range(n)]
    for b in r.permutation(len(bue)):
        bx, by, ra = bue[b]; m = int(ra * 1.25); w = np.ix_(np.arange(int(by) - m, int(by) + m) % T, np.arange(int(bx) - m, int(bx) + m) % T); v, u = np.mgrid[-m:m, -m:m] / ra
        o[w] *= 1 - .30 * sm(1.2, .55, np.hypot(u, v - .12))                    # Schatten unter dem Büschel
        for q in np.argsort(-r.random(70)):
            wi, ab = r.uniform(0, 2 * np.pi), np.sqrt(r.random()) * .95; lx, ly = np.cos(wi) * ab, np.sin(wi) * ab
            cx, cy = bx + lx * ra, by + ly * ra; a = r.uniform(9, 14); dr = np.arctan2(ly + .5, lx) + r.uniform(-.7, .7); s = int(a) + 2
            yy, xx = np.mgrid[-s:s, -s:s]; U = (xx * np.cos(dr) + yy * np.sin(dr)) / a; Q = (yy * np.cos(dr) - xx * np.sin(dr)) / a
            ma = sm(.06, -.04, np.abs(Q) - .42 * np.clip(1 - U * U, 0, 1)); hell = .52 - lx * .13 - ly * .24 + r.uniform(-.06, .06) + Q * (.16 if np.cos(dr) < 0 else -.16) - .06 * sm(.07, .02, np.abs(Q))
            w = np.ix_(np.arange(int(cy) - s, int(cy) + s) % T, np.arange(int(cx) - s, int(cx) + s) % T); o[w] = o[w] * (1 - ma) + hell * ma
    o = .5 + (o - o.mean()) * (.14 / o.std()); p = np.ones((T, T, 4), np.float32); p[..., 0] = o; p[..., 1] = o; p[..., 2] = o; sichern("welt_laub", p)

for w in (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["berge", "laub"]): globals()[w]()
