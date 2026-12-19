"""Große, kachelbare Flächen fürs Gelände (1024 x 1024 = 256 Zellen) und die Waldkulissen am Horizont.
Licht kommt von oben links und ist schon eingerechnet. R = Helligkeit (0.5 = unverändert), G = Akzent, B = Fuge (dunkel).
fels ist seit 19.12.2026 nur noch die alte Fassung: welt_fels*.png kommen aus fels_scan.py.
erde liefert nur noch die Kiesel: danach immer fels_scan.py -- ORDNER erde laufen lassen.
blender -b -P welt.py -- [erde platten horizont fels]"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np, bpy
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "grafik")
T = 1024
yy, xx = np.mgrid[0:T, 0:T].astype(np.float32)
sm = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))

def fbm(beta=2.0, lo=1, seed=0, hi=9999, sx=1.0, sy=1.0):
    r = np.random.default_rng(seed); f = np.fft.fftfreq(T) * T; kx, ky = np.meshgrid(f * sx, f * sy); k = np.hypot(kx, ky); k[0, 0] = 1
    a = (k ** -beta) * (k >= lo) * (k <= hi); n = np.real(np.fft.ifft2(a * np.exp(2j * np.pi * r.random((T, T)))))
    return ((n - n.mean()) / (n.std() + 1e-9)).astype(np.float32)

def steine(nx, ny, seed, warp=9.0, jit=.85, ax=1.0, ay=1.0, wf=3):
    """verzerrtes Voronoi: Abstand zur Fuge, Nummer des Steins, Lage im Stein"""
    r = np.random.default_rng(seed); gx, gy = T / nx, T / ny
    X = xx + fbm(1.6, wf, seed + 1, 40) * warp; Y = yy + fbm(1.6, wf, seed + 2, 40) * warp
    d1 = np.full((T, T), 1e9, np.float32); d2 = d1.copy(); idx = np.zeros((T, T), np.int32); ox = np.zeros((T, T), np.float32); oy = ox.copy()
    R = int(max(gx, gy) * 2.1 + warp * 4)
    for j in range(ny):
        for i in range(nx):
            px = (i + .5 + (j % 2) * .5 + (r.random() - .5) * jit) * gx; py = (j + .5 + (r.random() - .5) * jit) * gy
            x0 = np.arange(int(px) - R, int(px) + R) % T; y0 = np.arange(int(py) - R, int(py) + R) % T; w = np.ix_(y0, x0)
            dx = (X[w] - px + T / 2) % T - T / 2; dy = (Y[w] - py + T / 2) % T - T / 2; d = np.hypot(dx * ax, dy * ay)
            a, b = d1[w], d2[w]; m = d < a
            d2[w] = np.where(m, a, np.minimum(b, d)); d1[w] = np.where(m, d, a)
            idx[w] = np.where(m, j * nx + i, idx[w]); ox[w] = np.where(m, dx, ox[w]); oy[w] = np.where(m, dy, oy[w])
    return d2 - d1, idx, ox, oy

def zufall(idx, seed): return np.random.default_rng(seed).random(idx.max() + 1).astype(np.float32)[idx]
def licht(h, k=1.0):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * .5; gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * .5
    return np.clip((gx * .75 + gy * 1.0) * k, -1, 1)           # Anstieg nach rechts unten = der Lichtseite zugewandt
def weich(a, n=1):
    for _ in range(n): a = (a * 4 + np.roll(a, 1, 0) + np.roll(a, -1, 0) + np.roll(a, 1, 1) + np.roll(a, -1, 1)) / 8
    return a
def sichern(name, R, G, B, A=None, w=T, h=T):
    o = np.ones((h, w, 4), np.float32)
    for i, c in enumerate((R, G, B) + (() if A is None else (A,))): o[..., i] = np.clip(c, 0, 1)
    im = bpy.data.images.new(name, w, h, alpha=True); im.colorspace_settings.name = "Non-Color"; im.alpha_mode = "CHANNEL_PACKED"
    im.pixels = o[::-1].ravel(); im.filepath_raw = os.path.join(OUT, name + ".png"); im.file_format = "PNG"; im.save(); print("GRAFIK", name)

def gestein(seed, nx, ny, warp, fuge, rund, ay):
    """gerundete Steine in zwei Größen: ein Teil der großen ist in kleinere zerfallen"""
    e, idx, ox, oy = steine(nx, ny, seed, warp, .9, .8, ay)
    e2, i2, ox2, oy2 = steine(int(nx * 2.2), int(ny * 2.2), seed + 50, warp * .6, .9, .85, ay)
    klein = zufall(idx, seed + 7) > .72
    f = np.where(klein, np.minimum(e, e2 * 1.3), e); n = np.where(klein, i2 + 9999, idx)
    qx, qy = np.where(klein, ox2 * 1.6, ox), np.where(klein, oy2 * 1.6, oy)
    tx = zufall(n, seed + 8) - .5; ty = zufall(n, seed + 9) - .5; ton = zufall(n, seed + 10) - .5
    h = sm(0, rund, f) * rund * .55 + (qx * tx + qy * ty) * .10 + fbm(1.7, 10, seed + 11, 160) * .55
    return weich(h), f, ton, n

def fels():
    h, f, ton, n = gestein(3, 13, 16, 11, 2.2, 13, 1.15)
    band = np.sin((yy + fbm(2.2, 1, 5) * 26) * 2 * np.pi / 256) * .5 + np.sin((yy + fbm(2.2, 1, 6) * 20) * 2 * np.pi / 102.4) * .3
    R = .5 + licht(h, .30) * .55 + ton * .10 + band * .028 + fbm(1.3, 24, 12, 400) * .016 + fbm(2.2, 1, 13, 8) * .03
    spr = np.abs(fbm(1.5, 5, 14, 60)); riss = sm(.05, .0, spr) * sm(.2, 1.0, fbm(2, 2, 15, 12)) * .5
    B = np.maximum(sm(3.2, .4, f) * .95, riss * .7)
    funk = (np.random.default_rng(4).random((T, T)) > .9994) * 1.0; G = np.clip(weich(funk, 2) * 5, 0, 1) * .6
    sichern("welt_fels", R - B * .10, G, B)

def erde():
    h, f, ton, n = gestein(23, 20, 24, 12, 1.5, 15, 1.0)
    k = fbm(1.5, 8, 24, 120)
    R = .5 + licht(h, .22) * .30 + ton * .05 + k * .022 + fbm(2.3, 1, 25, 10) * .035
    B = sm(2.6, .2, f) * .42 * sm(-.4, .8, fbm(2, 3, 26, 14))
    # eingestreute Kiesel
    r = np.random.default_rng(9); hk = np.zeros((T, T), np.float32)
    for _ in range(150):
        cx, cy, a = r.integers(0, T), r.integers(0, T), r.uniform(3.5, 9) * (1 if r.random() < .8 else 1.5); q = int(a * 1.6)
        w = np.ix_(np.arange(cy - q, cy + q) % T, np.arange(cx - q, cx + q) % T); gy, gx = np.mgrid[-q:q, -q:q]; ro = r.uniform(-.5, .5)
        d = np.hypot(gx * np.cos(ro) + gy * np.sin(ro), (gy * np.cos(ro) - gx * np.sin(ro)) * 1.35) / a
        hk[w] = np.maximum(hk[w], np.sqrt(np.clip(1 - d * d, 0, 1)) * a)
    G = sm(0, 1.2, hk); saum = sm(0, 1, weich(G, 6) * 2) - G
    R = np.where(G > .02, R * (1 - G) + (.56 + licht(hk, .5) * .34) * G, R) - np.clip(saum, 0, 1) * .05
    sichern("welt_erde", R, G * .8, B)

def platten():
    """Panzerfels und Runenfels: kantige, schwere Platten mit Fase. G = Runen"""
    e, idx, ox, oy = steine(11, 15, 41, 3.0, .8, .62, 1.25, 2)
    tx, ty, ton = zufall(idx, 42) - .5, zufall(idx, 43) - .5, zufall(idx, 44) - .5
    h = np.minimum(e, 9) * 1.0 + (ox * tx + oy * ty) * .16 + fbm(1.5, 14, 45, 200) * .35
    R = .5 + licht(weich(h), .34) * .62 + ton * .14 + fbm(1.2, 30, 46, 400) * .02 + np.abs(np.sin((xx + yy * .5 + fbm(2, 1, 47) * 20) * .10)) ** 30 * .03
    B = sm(3.4, .8, e)
    r = np.random.default_rng(48); G = np.zeros((T, T), np.float32)
    def strich(x0, y0, x1, y1, d=2.0):
        n = int(max(abs(x1 - x0), abs(y1 - y0), 1) * 2)
        for t in np.linspace(0, 1, n):
            px, py = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t; q = 6
            ys, xs = np.arange(int(py) - q, int(py) + q + 1), np.arange(int(px) - q, int(px) + q + 1); w = np.ix_(ys % T, xs % T)
            dd = np.hypot(xs[None, :] - px, ys[:, None] - py); G[w] = np.maximum(G[w], np.maximum(sm(d + .7, d - .7, dd), sm(6, 1, dd) * .22))
    Z = [[(0, -1, 0, 1), (0, -1, .7, -.4), (0, -.1, .7, .5)], [(-.6, -1, 0, 0), (0, 0, .6, -1), (0, 0, 0, 1)], [(-.6, 0, 0, -1), (0, -1, .6, 0), (.6, 0, 0, 1), (0, 1, -.6, 0)],
         [(-.5, -1, -.5, 1), (.5, -1, .5, 1), (-.5, -.3, .5, .3)], [(0, -1, 0, 1), (-.6, -.4, 0, -1), (.6, -.4, 0, -1)], [(-.6, -1, .6, -.3), (.6, -.3, -.6, .4), (-.6, .4, .6, 1)]]
    ids = r.permutation(idx.max() + 1)[:46]
    for k in ids:
        m = (idx == k) & (np.hypot(ox, oy) < 1.5)
        if not m.any(): continue
        cy, cx = np.argwhere(m)[0]; s = r.uniform(9, 14)
        for a in Z[r.integers(len(Z))]: strich(cx + a[0] * s, cy + a[1] * s, cx + a[2] * s, cy + a[3] * s)
    sichern("welt_platten", R - B * .12, G, B)

# ---------------------------------------------------------------- Horizont: je Biom ein Streifen 1024 x 160 (R = Licht, A = Deckung)
def horizont():
    HW, HH, B = 1024, 160, 6; ges = np.zeros((HH * B, HW, 4), np.float32)
    Y, X = np.mgrid[0:HH, 0:HW].astype(np.float32); RAU = fbm(1.1, 60, 90, 400)[:HH] * .13; ZACK = fbm(1.6, 8, 91, 200)[:HH] * 2.4; X0 = X
    for b in range(B):
        X = X0 + (ZACK if b == 5 else ZACK * .25); r = np.random.default_rng(70 + b); li = np.zeros((HH, HW), np.float32); al = li.copy()
        def ball(cx, cy, a, c, hell=0.0, hart=1.2):
            dx = (X - cx + HW / 2) % HW - HW / 2; d = np.hypot(dx / a, (Y - cy) / c) * (1 + RAU) ; m = sm(1.0, 1 - hart / max(a, 1.5), d)
            nx, ny = dx / a, (Y - cy) / c; l = np.clip(.5 - nx * .09 - ny * .17 + hell + RAU * .35, .1, 1)
            li[:] = li * (1 - m) + l * m; al[:] = np.maximum(al, m)
        def poly(cx, y0, y1, w0, w1, hell=0.0, bieg=0.0):
            t = np.clip((Y - y0) / max(1, y1 - y0), 0, 1); dx = (X - cx - bieg * (1 - t) ** 2 + HW / 2) % HW - HW / 2; w = w0 + (w1 - w0) * t
            m = sm(w + .7, w - .7, np.abs(dx)) * (Y >= y0) * (Y <= y1); l = np.clip(.5 - dx / np.maximum(w, 1) * .16 + hell, 0, 1)
            li[:] = li * (1 - m) + l * m; al[:] = np.maximum(al, m)
        # zwei Reihen: hinten dunstig und hoch, vorne satt und niedriger
        for reihe in range(2):
            n = [46, 120, 34, 40, 15, 22][b]; base = HH - 26 + reihe * 14; H0 = reihe * .10 - .10
            xs = (np.arange(n) + r.random(n) * .8) * HW / n
            for x in xs:
                if b == 0:      # Tannen
                    h = r.uniform(34, 74) * (1 - reihe * .2)
                    for k in range(5): poly(x, base - h + k * h * .16, base - h + k * h * .16 + h * .36, .5, h * (.10 + k * .035), H0 + .10 - k * .03)
                    poly(x, base - 8, HH, 2, 2, -.2)
                elif b == 1:    # Bambus
                    h = r.uniform(46, 120); bg = r.uniform(-12, 12); poly(x, base - h, HH, 1.3, 2.0, H0 + r.uniform(-.06, .06), bg)
                    for _ in range(4): ball(x + r.uniform(-7, 7) + bg * .8, base - h + r.uniform(0, 26), r.uniform(5, 10), r.uniform(2.5, 4), H0 + .08)
                elif b == 2:    # Urwald: dichte Kronen
                    h = r.uniform(58, 112); poly(x, base - h, HH, 2.4, 5, -.22)
                    for _ in range(9): ball(x + r.normal() * 17, base - h + r.normal() * 8, r.uniform(9, 19), r.uniform(6, 11), H0 + r.uniform(-.04, .06))
                    for _ in range(4): ball(x + r.normal() * 24, base - r.uniform(0, 20), r.uniform(10, 20), r.uniform(9, 15), H0 - .06)
                elif b == 3:    # Laubbäume und Büsche
                    h = r.uniform(26, 60); poly(x, base - h * .7, HH, 1.6, 2.8, -.22)
                    for _ in range(8): ball(x + r.normal() * h * .19, base - h * .75 + r.normal() * h * .15, r.uniform(.17, .30) * h, r.uniform(.16, .26) * h, H0 + r.uniform(-.03, .06))
                    ball(x + r.uniform(-14, 14), base + 4, r.uniform(10, 20), r.uniform(7, 12), H0 - .05)
                elif b == 4:    # Akazien
                    h = r.uniform(40, 78); s = r.uniform(-9, 9); poly(x, base - h, HH, 1.4, 2.6, -.2, s)
                    for _ in range(9): ball(x + s + r.normal() * h * .30, base - h + r.normal() * 2.2, r.uniform(9, 20), r.uniform(2.8, 5), H0 + .05)
                    for _ in range(3): ball(x + r.uniform(-30, 30), base + 8, r.uniform(8, 15), r.uniform(4, 7), H0 - .04)
                else:           # Felsnadeln und Kakteen
                    if r.random() < .4:
                        h = r.uniform(30, 92); w = r.uniform(8, 18)
                        poly(x, base - h, HH, w * .8, w * 1.5, H0 + .02); poly(x, base - h, base - h + 5, w * .95, w * .9, H0 + .14)
                        for q in (.35, .6): poly(x, base - h * q, base - h * q + 3, w * (1.1 + (1 - q) * .25), w * (1.1 + (1 - q) * .25), H0 - .08)
                    else:
                        h = r.uniform(14, 34); poly(x, base - h, HH, 2.4, 2.8, H0); ball(x, base - h, 2.4, 2.4, H0)
                        for sgn in (-1, 1): poly(x + sgn * 6.5, base - h * r.uniform(.6, .9), base - h * .32, 1.7, 1.7, H0); poly(x + sgn * 3.6, base - h * .36, base - h * .36 + 3, 4, 4, H0 - .03)
        boden = sm(HH - 15, HH - 11, Y + 2.5 * np.sin(X * 2 * np.pi / 128) + 1.5 * np.sin(X * 2 * np.pi / 37.9)); li = li * (1 - boden) + (.5 + (HH - Y) * .002) * boden; al = np.maximum(al, boden)
        ges[b * HH:(b + 1) * HH, :, 0] = li; ges[b * HH:(b + 1) * HH, :, 3] = al
    sichern("welt_horizont", ges[..., 0], ges[..., 0], ges[..., 0], ges[..., 3], HW, HH * B)

was = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["erde", "platten", "horizont"]
for w in was: globals()[w]()
