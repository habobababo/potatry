"""Rahmen der Oberfläche, je Zeitalter ein Satz (0 Wurzel, 1 Holz, 2 Kupfer, 3 Strom, 4 Mana, 5 Sterne). Wird von scripts/style.gd als
StyleBoxTexture benutzt: Ecke + wiederholbares Stück + Ecke, außen Luft für überstehenden Schmuck. *_glut = leuchtender Teil (Shader ui_zauber).
blender -b -P oberflaeche.py -- [0 1 ...]"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit
from kit import *
import deko as DE
from maschinen import zahnkranz, rivet, BRASS, COPPER, IRON, DARK, W1, W2, W3
from figuren import shroom, blossom
PX = 6                       # Bildpunkte je Einheit
FEN = (11, 16, 5)            # Ecke, Wiederholstück, Luft außen (Einheiten)
LEI = (5, 16, 2)
CY = "#45e6ee"


# ---------------------------------------------------------------- Rahmen aus echten Formen

def linie(pts, r, ma): return curve(pts, r, ma, 6)

def seiten(S, rand, f):
    """f(u0, u1, abbildung) für oben, unten, links, rechts; abbildung(u, v, y): u entlang der Seite, v nach außen"""
    f(0, S, lambda u, v, y=0: (u, y, S - rand + v)); f(0, S, lambda u, v, y=0: (u, y, rand - v)); f(0, S, lambda u, v, y=0: (rand - v, y, u)); f(0, S, lambda u, v, y=0: (S - rand + v, y, u))

def ecken(S, rand, f):
    for sx in (-1, 1):
        for sz in (-1, 1): f(rand if sx < 0 else S - rand, rand if sz < 0 else S - rand, sx, sz)

def stern(x, z, r, ma, y=-2, d=.8, n=5, inn=.42, dreh=math.pi / 2):
    poly([(x + r * (1 if i % 2 == 0 else inn) * math.cos(dreh + i * math.pi / n), z + r * (1 if i % 2 == 0 else inn) * math.sin(dreh + i * math.pi / n)) for i in range(2 * n)], ma, y, d, .12)

def rahmen(k, S, gr):
    """gr = True: großes Fenster mit Schmuck, sonst schmale Leiste"""
    q = 1.0 if gr else .5; rand = 1.5 * q + .3
    if k == 0:
        a, b = bark("#8a5c34"), bark("#6b4426"); w = math.tau / 8
        def f(u0, u1, m):
            n = int((u1 - u0) * 2); linie([m(u0 + i / 2, .55 * q * math.sin(w * i / 2), -.5 * math.cos(w * i / 2)) for i in range(n + 1)], .82 * q, a); linie([m(u0 + i / 2, -.6 * q * math.sin(w * i / 2), .5 * math.cos(w * i / 2)) for i in range(n + 1)], .6 * q, b)
        seiten(S, rand, f); lm = leafmat("#3f7d2c", "#9ad255", "#dcf2a8")
        def e(x, z, sx, sz):
            ball((x, -.4, z), 1.35 * q, a)
            if gr:
                for an, L, W in ((20, 5.2, 3.0), (75, 4.6, 2.7), (-30, 4.0, 2.4), (115, 3.8, 2.2)): g = math.radians(an); leaf((x, -1.6, z), math.atan2(math.sin(g) * sz, math.cos(g) * sx), L, W, .5 * sx * sz, lm)
                if sz > 0: blossom((x + .4 * sx, -3.2, z + .3), 1.05, "#fbf6ff" if sx < 0 else "#ffd9ec")
                else: shroom((x - 1.2 * sx, -3.4, z + .2), 1.35, "#d9553f" if sx < 0 else "#c98a3c"); shroom((x + 1.5 * sx, -3.0, z - .4), .85)
            elif sx * sz < 0:
                for an in (25, 80): g = math.radians(an); leaf((x, -1.2, z), math.atan2(math.sin(g) * sz, math.cos(g) * sx), 2.3, 1.3, .2, lm)
        ecken(S, rand, e)
    elif k == 1:
        hb = 1.25 * q; h1, h2 = wood("#a86f40", (.35, 1, 2.2)), wood("#a86f40", (2.2, 1, .35))
        for z in (rand, S - rand): box(0, z - hb, S, z + hb, h1, 0, 2.4, .3)
        for x in (rand, S - rand): box(x - hb, 0, x + hb, S, h2, -.1, 2.4, .3)
        dk = plain("#4a2c18", .8)
        for z in (rand, S - rand): box(0, z - .06, S, z + .06, dk, -1.2, .2, 0)
        for x in (rand, S - rand): box(x - .06, 0, x + .06, S, dk, -1.3, .2, 0)
        me = metal("#77839a", .35)
        def e(x, z, sx, sz):
            L = 5.2 if gr else 2.6; b = hb + .25; xi, zi = x - sx * L, z - sz * L; X0, X1 = sorted((x + sx * b, xi)); Z0, Z1 = sorted((z + sz * b, zi)); box(X0, z - b, X1, z + b, me, -.8, 2.2, .25); box(x - b, Z0, x + b, Z1, me, -.85, 2.2, .25)
            for u, v in ((0, 0), (-sx * (L - .9 * q), 0), (0, -sz * (L - .9 * q))): ball((x + u, -2.0, z + v), .62 * q, metal("#d8b066", .3), (1, .6, 1))
            if gr and sz > 0: leaf((x + sx * .6, -2.2, z + 1.0), math.pi / 2 - sx * .5, 3.8, 2.2, .4, leafmat("#3f7d2c", "#9ad255")); leaf((x + sx * .6, -2.2, z + 1.0), math.pi / 2 + sx * .7, 3.0, 1.8, .4, leafmat("#3f7d2c", "#9ad255"))
        ecken(S, rand, e)
        if gr:
            for u in (S / 2,):
                for p in ((u, rand), (u, S - rand), (rand, u), (S - rand, u)): ball((p[0], -1.3, p[1]), .5, metal("#8d97aa", .35), (1, .6, 1))
    elif k == 2:
        ku, me = metal(COPPER, .28), metal(BRASS, .25)
        def f(u0, u1, m):
            linie([m(u0, 0), m((u0 + u1) / 2, 0), m(u1, 0)], 1.02 * q, ku)
            if gr: linie([m(u0, -1.5, .4), m((u0 + u1) / 2, -1.5, .4), m(u1, -1.5, .4)], .34, me)
            c = S / 2
            for d, r in ((-.55, 1.3), (.55, 1.3)): linie([m(c + d * q - .3 * q, 0), m(c + d * q + .3 * q, 0)], r * q, me)
        seiten(S, rand, f)
        def e(x, z, sx, sz):
            ball((x, 0, z), 1.35 * q, me)
            for L in ((4.6, 5.0) if gr else (2.2,)): linie([(x - sx * (L - .35), 0, z), (x - sx * (L + .05), 0, z)], 1.4 * q, me); linie([(x, 0, z - sz * (L - .35)), (x, 0, z - sz * (L + .05))], 1.4 * q, me)
            if gr: zahnkranz(x + sx * .5, z + sz * .5, 3.7, 12, me, -1.7, .9); disc(x + sx * .5, z + sz * .5, 2.0, ku, -2.2, .7, .2); disc(x + sx * .5, z + sz * .5, 1.15, glow("#ff9a3c", 1.6), -2.7, .5, .2); zahnkranz(x - sx * 3.0, z + sz * 2.2, 1.9, 9, ku, -1.2, .7); disc(x - sx * 3.0, z + sz * 2.2, .6, me, -1.8, .5, .1)
            else: disc(x, z, 1.15, me, -1.2, .6, .15); disc(x, z, .55, glow("#ff9a3c", 1.4), -1.6, .4, .1)
        ecken(S, rand, e)
    elif k == 3:
        st, hl = metal("#4d5874", .35), metal("#8a96b4", .3); li = glow("#ffd668", 2.2); hb = 1.15 * q; cu = metal(COPPER, .28)
        for z in (rand, S - rand): box(0, z - hb, S, z + hb, st, 0, 2, .35); box(0, z - .2 * q, S, z + .2 * q, li, -1.0, .4, 0)
        for x in (rand, S - rand): box(x - hb, 0, x + hb, S, st, -.05, 2, .35); box(x - .2 * q, 0, x + .2 * q, S, li, -1.05, .4, 0)
        def f(u0, u1, m):
            c = S / 2
            for i in range(-3, 4): linie([m(c + i * .62 * q - .05, -1.25 * q, -.6), m(c + i * .62 * q, 0, -1.5), m(c + i * .62 * q + .05, 1.25 * q, -.6)], .3 * q, cu)
        seiten(S, rand, f)
        def e(x, z, sx, sz):
            r = 2.7 if gr else 1.45; poly([(x + r * math.cos(math.pi / 8 + i * math.pi / 4), z + r * math.sin(math.pi / 8 + i * math.pi / 4)) for i in range(8)], hl, -.6, 2.2, .4); poly([(x + r * .74 * math.cos(math.pi / 8 + i * math.pi / 4), z + r * .74 * math.sin(math.pi / 8 + i * math.pi / 4)) for i in range(8)], st, -1.5, .8, .2)
            if gr:
                ball((x, -2.0, z), 1.25, glow("#ffe08a", 2.6)); linie([(x - 1.5, -2.4, z), (x - .2, -3.4, z + .1), (x + 1.5, -2.4, z)], .2, hl)
                for a in (0, 1): d = (sx, 0) if a else (0, sz); [disc(x + d[0] * (2.6 + i * .8), z + d[1] * (2.6 + i * .8), (1.0, .72, .5)[i], plain("#e8f1f4", .3), -.6, 1.4, .2) for i in range(3)]; ball((x + d[0] * 4.7, -.6, z + d[1] * 4.7), .5, li)
            else: ball((x, -1.9, z), .62, glow("#ffe08a", 2.4))
        ecken(S, rand, e)
    elif k == 4:
        s = N("basalt", .55, .45); a = s.noise(.5, 6); s.col(s.mix(s.mr(a, .3, .7), "#2c2740", "#5a5478")); s.bump(a, .9, .8); ba = s.m; gl = glow(CY, 2.0); kr = kit._cache.get("kr") or crystal("#4fe0ea", "#22c4d6", 1.1)
        def f(u0, u1, m):
            r = random.Random(3); L = [r.uniform(.75, 1.2) for _ in range(8)]
            for i in range(int(u0 / 2) - 1, int(u1 / 2) + 1):
                c = i * 2 + 1; w = L[i % 8]; p = [m(c - 1.02, -w * q), m(c + 1.02, -L[(i + 1) % 8] * q), m(c + 1.02, L[(i + 3) % 8] * q), m(c - 1.02, L[(i + 2) % 8] * q)]; poly([(v[0], v[2]) for v in p], ba, (.15 if i % 2 else -.1), 2.0, .28)
            z = [.32, -.28, .12, -.36, .3, -.1, .36, -.3]; linie([m(u0 + i, z[i % 8] * q * 1.1, -1.15) for i in range(int(u1 - u0) + 1)], .2 * q, gl)
        seiten(S, rand, f)
        def e(x, z, sx, sz):
            rock(x, z, 1.9 * q + .3, ba, -.3, int(x + z * 3), (1, 1, 1), .4, 3)
            if gr:
                for an, L, r in ((45, 6.4, 1.15), (8, 4.6, .85), (82, 4.8, .9), (-28, 3.0, .6), (118, 3.2, .62)): g = math.radians(an); dx, dz = math.cos(g) * sx, math.sin(g) * sz; prism(x - dx * .8, z - dz * .8, L, r, math.atan2(dx, dz), kr, -1.6)
            else: [prism(x - sx * .2, z - sz * .2, L, .42, math.atan2(sx * u, sz * v), kr, -.9) for L, u, v in ((2.5, 1, 1), (1.8, 1, .15), (1.8, .15, 1))]
        ecken(S, rand, e)
    else:
        go = metal("#f2cf7a", .22); s = N("email", .25, .6); a = s.noise(.4, 5); s.col(s.mix(s.mr(a, .3, .7), "#1b1850", "#4a3a9c")); s.b.inputs["Coat Weight"].default_value = 1; em = s.m; li = glow("#cfe6ff", 2.4)
        hb = .95 * q
        for z in (rand, S - rand): box(0, z - hb, S, z + hb, em, .3, 1.4, .2)
        for x in (rand, S - rand): box(x - hb, 0, x + hb, S, em, .25, 1.4, .2)
        def f(u0, u1, m):
            for v in (-1.0, 1.0): linie([m(u0, v * q, -.2), m((u0 + u1) / 2, v * q, -.2), m(u1, v * q, -.2)], .27 * q + .05, go)
            c = S / 2
            for o in (-8, 0, 8): p = m(c + o, 0); stern(p[0], p[2], (.8 if o == 0 else .55) * q + .1, li if o == 0 else go, -.8, .4, 4, .34)
            if gr: 
                for sg in (-1, 1): linie([m(c + sg * 1.2, 1.1, -.4), m(c + sg * 2.6, 2.3, -.4), m(c + sg * 4.2, 1.1, -.4)], .2, go)
        seiten(S, rand, f)
        def e(x, z, sx, sz):
            if gr:
                disc(x, z, 3.2, go, -.8, 1.0, .25); disc(x, z, 2.7, em, -1.3, .7, .15); stern(x, z, 2.3, go, -1.9, .7); stern(x, z, 1.1, li, -2.4, .5)
                for a, r in ((45, 5.6), (12, 4.8), (78, 4.8)): g = math.radians(a); stern(x + math.cos(g) * r * sx, z + math.sin(g) * r * sz, .95 if a == 45 else .6, li if a == 45 else go, -1, .5, 4, .3)
                linie([(x + 4.3 * sx * math.cos(t), -.9, z + 4.3 * sz * math.sin(t)) for t in [math.radians(-12 + i * 11.4) for i in range(11)]], [.05, .12, .2, .26, .3, .32, .3, .26, .2, .12, .05], go)
            else: disc(x, z, 1.35, go, -.6, .8, .2); stern(x, z, 1.15, li, -1.2, .5, 4, .36)
        ecken(S, rand, e)


# ---------------------------------------------------------------- Flächen und Knöpfe (numpy)

FARBE = [  # Grund dunkel, hell, Kante, Akzent (gedrückt), Leuchten
    ("#21160f", "#36261a", "#7d5a36", "#6f9a3c", "#d6f08a"), ("#241810", "#3c2818", "#a06c3e", "#b9803a", "#ffdc90"), ("#1d1614", "#33241f", "#c8794c", "#b5532a", "#ffb070"),
    ("#12161f", "#232b3c", "#7484a8", "#8a6a1e", "#ffdf80"), ("#100f1d", "#221f38", "#4a7f98", "#137f90", "#6ff2f8"), ("#0c0b24", "#1c1946", "#c9a962", "#5a45b8", "#cfe0ff")]
def rgb(h): return np.array([int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)], np.float32)
def sm(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def per(T, beta, seed, sx=1.0, sy=1.0):
    """wiederholbares Rauschen T x T, 0..1"""
    r = np.random.default_rng(seed); f = np.fft.fft2(r.normal(size=(T, T))); ky = np.fft.fftfreq(T)[:, None] * T * sy; kx = np.fft.fftfreq(T)[None] * T * sx; k = np.hypot(kx, ky); k[0, 0] = 1; a = np.fft.ifft2(f / k ** beta).real; a = (a - a.mean()) / a.std(); return np.clip(.5 + a * .22, 0, 1).astype(np.float32)
def weich(a, r):
    b = np.pad(a, ((40, 40), (40, 40)), mode="edge"); fy = np.fft.fftfreq(b.shape[0])[:, None]; fx = np.fft.rfftfreq(b.shape[1])[None]; return np.fft.irfft2(np.fft.rfft2(b) * np.exp(-2 * (math.pi * r) ** 2 * (fx * fx + fy * fy)), s=b.shape)[40:-40, 40:-40].astype(np.float32)

def grund(k, n, phase):
    """Füllung n x n, wiederholt sich alle 96 Bildpunkte; phase = Beginn des Wiederholstücks. -> rgb, Leuchten"""
    T = 96; y, x = np.mgrid[0:n, 0:n]; u, v = (x - phase) % T, (y - phase) % T; d, h = rgb(FARBE[k][0]), rgb(FARBE[k][1]); g = np.zeros((n, n), np.float32)
    P = lambda *w: per(T, *w)[v, u]
    if k == 0: t = P(1.3, 1) * .7 + P(.6, 2) * .3
    elif k == 1: t = P(1.2, 3, .18, 1.6) * .8 + .1; w = v % 32; t = t - .5 * np.exp(-(np.minimum(w, 32 - w) / 1.1) ** 2) + .10 * np.exp(-((w - 2.4) / 1.0) ** 2) + np.array([.05, -.06, .02], np.float32)[v // 32]
    elif k == 2: a, b = (u % 16) - 8, ((v + (u // 16 % 2) * 8) % 16) - 8; r = np.hypot(a, b) / 8; t = P(1.4, 5) * .5 + .28 + .16 * np.clip(1 - r, 0, 1) * (-(a + b) / 8)
    elif k == 3: w = np.minimum(u % 24, v % 24); t = P(.9, 7, .08, 2.0) * .5 + .22 + .14 * (w == 0) - .08 * (w == 1)
    elif k == 4: t = P(1.5, 9) * .8; a = np.abs(P(1.7, 12) - .5); g = (np.exp(-(a / .012) ** 2) * sm(.5, .66, P(1.8, 14)) * .30).astype(np.float32)
    else:
        t = P(1.8, 15) * .8; r = np.random.default_rng(8); q = np.zeros((T, T), np.float32); q[r.integers(2, T - 2, 16), r.integers(2, T - 2, 16)] = r.uniform(.25, 1, 16)
        q = q + .35 * (np.roll(q, 1, 0) + np.roll(q, -1, 0) + np.roll(q, 1, 1) + np.roll(q, -1, 1)); g = np.clip(q, 0, 1)[v, u] * .8
    return d + (h - d) * np.clip(t, 0, 1.3)[..., None], g

def legen(unten, a): return np.concatenate([(a[..., :3] * a[..., 3:] + unten[..., :3] * unten[..., 3:] * (1 - a[..., 3:])) / np.maximum(a[..., 3:] + unten[..., 3:] * (1 - a[..., 3:]), 1e-4), a[..., 3:] + unten[..., 3:] * (1 - a[..., 3:])], -1)
def halb(a): a = a.copy(); a[..., :3] *= a[..., 3:]; a = (a[::2, ::2] + a[1::2, ::2] + a[::2, 1::2] + a[1::2, 1::2]) / 4; a[..., :3] /= np.maximum(a[..., 3:], 1e-4); return a

def nahtlos(a, e0, T):
    """Das Ende des Wiederholstücks blendet in das über, was vor seinem Anfang liegt (für Schattierung, die sich nicht wiederholt)"""
    ov = 10
    for ax in (0, 1):
        b = np.moveaxis(a, ax, 0)
        for i in range(ov): t = (i + 1) / (ov + 1); b[e0 + T - ov + i] = b[e0 + T - ov + i] * (1 - t) + b[e0 - ov + i] * t
    return a

def satz(k):
    for name, (E, T, A), gr, deck in (("fenster", FEN, True, .975), ("leiste", LEI, False, .84)):
        S = 2 * E + T; bx = (-A, -A, S + A, S + A); n = (S + 2 * A) * PX; e0 = (A + E) * PX
        reset(); rahmen(k, S, gr); lights(26 if gr else 18, (S / 2 - 4, S / 2 + 6), 1.0)
        kit.sc.world.node_tree.nodes["Background"].inputs[1].default_value = .55
        # gleichmäßiges Licht über die ganze Fläche statt einer Fleckbeleuchtung
        for o in list(kit.sc.objects):
            if o.type == "LIGHT": bpy.data.objects.remove(o)
        for ri, en, co in (((-.5, -1, .9), 3.1, "#fff2dc"), ((.8, -.8, -.3), .7, "#c8dcff"), ((.2, .5, 1), 1.2, "#ffe1c8")):
            l = bpy.data.lights.new("s", "SUN"); l.energy = en; l.color = lin(co)[:3]; l.angle = .5; o = bpy.data.objects.new("s", l); o.rotation_euler = (-Vector(ri)).to_track_quat("-Z", "Y").to_euler(); kit.sc.collection.objects.link(o)
        a = halb(outline(grade(shot(*bx, PX * 2, 36), 1.08, 1.06), 3.2, dark=.28)); 
        for m in bpy.data.materials:
            if m.name.startswith("kristall"): m.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value *= .55
        dark_world(); g = halb(shot(*bx, PX * 2, 12)); a = nahtlos(a, e0, T * PX); g = nahtlos(g, e0, T * PX)
        # Füllung bis zur Mitte des Rahmens, darauf der Schatten des Rahmens
        y, x = np.mgrid[0:n, 0:n].astype(np.float32); r0 = (A + (1.8 if gr else 1.0)) * PX; d = np.maximum(np.abs(x - (n - 1) / 2), np.abs(y - (n - 1) / 2)) - (n / 2 - r0); fl = np.zeros((n, n, 4), np.float32); c, gg = grund(k, n, e0)
        sh = weich(a[..., 3], 7 if gr else 4); sh2 = weich(a[..., 3], 18 if gr else 8); c = c * (1 - .55 * np.clip(sh * 1.1, 0, 1) * (1 - 0)[..., None] if False else (1 - .55 * np.clip(sh, 0, 1)[..., None])) * (1 - .25 * np.clip(sh2, 0, 1))[..., None]
        gf = rgb(FARBE[k][4]); gm = np.clip(g[..., :3].max(-1) * g[..., 3], 0, 1); sch = np.clip(weich(gm, 9 if gr else 5) * 1.5, 0, 1); c = c + (sch[..., None] * gf * .30)
        fl[..., :3] = np.clip(c, 0, 1); fl[..., 3] = (d < 0) * deck
        # weicher Schlagschatten nach außen
        sa = np.zeros((n, n, 4), np.float32); sa[..., 3] = np.clip(weich(np.roll(np.maximum(a[..., 3], fl[..., 3]), 3, 0), 5) * .5, 0, 1); sa[..., 3] *= sm(0, 8, np.minimum(np.minimum(x, y), np.minimum(n - 1 - x, n - 1 - y)))
        save(legen(legen(sa, fl), a), "ui_%d_%s" % (k, name))
        L = np.zeros((n, n, 4), np.float32); L[..., :3] = np.clip(g[..., :3] * g[..., 3:] + (sch * .35 + gg * (d < 0) * (1 - a[..., 3]))[..., None] * gf, 0, 1); L[..., 3] = 1; save(L, "ui_%d_%s_glut" % (k, name))
    knoepfe(k); haken(k)

def knopfbild(k, n, rad, zustand, platz=False):
    """Knopf 60 x 60 (Ecke 14) mit Fase, Material und Rand, doppelt gerechnet"""
    q = 3; m = n * q; y, x = (np.mgrid[0:m, 0:m].astype(np.float32) + .5) / q; A = 6.0; h = n / 2 - A; R = rad
    sdf = lambda h_, r_: np.hypot(np.maximum(np.abs(x - n / 2) - h_ + r_, 0), np.maximum(np.abs(y - n / 2) - h_ + r_, 0)) + np.minimum(np.maximum(np.abs(x - n / 2), np.abs(y - n / 2)) - h_ + r_, 0) - r_
    if k in (3, 4): # Achteck
        ax, ay = np.abs(x - n / 2), np.abs(y - n / 2); sd0 = lambda h_, r_: np.maximum(np.maximum(ax, ay) - h_, (ax + ay - 2 * h_ + r_ * .75) * .7071); sdf = sd0
    d = sdf(h, R); gd, gh, gk, ga, gl = [rgb(c) for c in FARBE[k]]; aus = np.zeros((m, m, 4), np.float32); on = zustand in ("an", "hover_an")
    ko = gd * .7 if platz else gh * 1.35 + gk * .10
    t = per(m if m % 2 == 0 else m + 1, 1.2, 40 + k, *((.3, 2) if k == 1 else (.15, 2) if k == 3 else (1, 1)))[:m, :m]; yy = (y - A) / (2 * h); f = np.zeros((m, m, 3), np.float32) + ko; f = f * (1 + (t - .5)[..., None] * .35)
    if on: f = f * .35 + ga * .75 * (1 + (t - .5)[..., None] * .3)
    if zustand in ("hover", "hover_an"): f = f * 1.22 + gl * .05
    f = f * ((1.14 - .34 * yy) if not platz else (.82 + .34 * yy))[..., None]
    rb = 2.2; ri = sm(-rb - .5, -rb + .5, d); dir_ = (.62 - yy * .9) * (-1 if platz else 1); kante = (gl if zustand != "normal" else gk); kr = kante * (.80 + .42 * dir_)[..., None]
    if zustand == "aus": kr = gk * .45
    f = f * (1 - ri[..., None]) + kr * ri[..., None]; inn = np.exp(-((d + rb + 1.1) / .8) ** 2) * (np.where(yy < .5, 1, -.8) if not platz else np.where(yy < .5, -1.2, .6)); f = f * (1 + inn[..., None] * .28)
    if k in (1, 2) and not platz:      # Niete in den Ecken
        for sx in (-1, 1):
            for sy in (-1, 1): e = np.hypot(x - n / 2 - sx * (h - 6.2), y - n / 2 - sy * (h - 6.2)); z = sm(1.9, 1.3, e)[..., None]; f = f * (1 - z) + (rgb("#d8b066") if k == 2 else rgb("#9aa4b4")) * (1.0 - .35 * (y - n / 2 - sy * (h - 6.2)) / 1.9)[..., None] * z * (.5 if zustand == "aus" else 1)
    al = sm(.5, -.5, d); S = np.clip(np.exp(-np.maximum(sdf(h, R) - 0, 0) / 2.2) * .42, 0, 1) * (y > A); gz = {"normal": .0, "hover": .55, "an": .65, "hover_an": .85, "aus": 0}[zustand]; gg = np.exp(-np.maximum(d, 0) / 2.6) * gz
    if k >= 4 and zustand == "normal": gg = np.exp(-np.maximum(d, 0) / 1.8) * .22
    ra = np.zeros((m, m, 4), np.float32); ra[..., 3] = np.clip(S + gg, 0, 1) * sm(0, 4, np.minimum(np.minimum(x, y), np.minimum(n - x, n - y))); ra[..., :3] = gl * (gg / np.maximum(S + gg, 1e-3))[..., None]
    aus[..., :3] = np.clip(f, 0, 1); aus[..., 3] = al * (.5 if zustand == "aus" else .92 if platz else 1); o = legen(ra, aus); o[..., :3] *= o[..., 3:]; o = o.reshape(n, q, n, q, 4).mean((1, 3)); o[..., :3] /= np.maximum(o[..., 3:], 1e-4); return o

def knoepfe(k):
    for z in ("normal", "hover", "an", "hover_an", "aus"): save(knopfbild(k, 72, (12, 6, 8, 12, 12, 14)[k], z), "ui_%d_knopf_%s" % (k, z))
    for z in ("normal", "hover", "an"): save(knopfbild(k, 72, (10, 6, 8, 10, 10, 10)[k], z, True), "ui_%d_platz_%s" % (k, z))
    # Balken: Fassung und Füllung (Farbe kommt im Spiel)
    n, hh = 48, 24; y, x = np.mgrid[0:hh, 0:n].astype(np.float32) + .5; gd, gh, gk, ga, gl = [rgb(c) for c in FARBE[k]]
    def rr(h_, w_, r): return np.hypot(np.maximum(np.abs(x - n / 2) - w_ + r, 0), np.maximum(np.abs(y - hh / 2) - h_ + r, 0)) - r
    d = rr(11, 23, 9); o = np.zeros((hh, n, 4), np.float32); ri = sm(-3.4, -2.4, d)[..., None]; v = (y / hh)[..., None]; o[..., :3] = gd * .55 * (1 - ri) + (gk * (1.25 - .7 * v)) * ri; o[..., 3] = sm(.5, -.5, d) * (.75 + .25 * ri[..., 0]); save(o, "ui_%d_balken" % k)

def haken(k):
    """Kästchen 26 x 26, leer und mit leuchtendem Kern (auch Griff der Schieberegler)"""
    a = knopfbild(k, 72, 12, "normal", True); i = np.linspace(4, 67, 26).round().astype(int); a = a[np.ix_(i, i)]; y, x = np.mgrid[0:26, 0:26].astype(np.float32) - 12.5; save(a, "ui_%d_haken_aus" % k); gl = rgb(FARBE[k][4])
    d = np.abs(x) + np.abs(y) if k >= 3 else np.hypot(x, y) * 1.15; z = np.zeros((26, 26, 4), np.float32); ker = sm(7.2, 5.8, d); gg = np.exp(-np.maximum(d - 6, 0) / 3) * .5; z[..., 3] = np.maximum(ker, gg); z[..., :3] = np.clip(gl * (1.05 - .02 * (x + y))[..., None], 0, 1); save(legen(a, z), "ui_%d_haken_an" % k)

def main():
    av = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for k in [int(a) for a in av] or range(6): satz(k)
    if not av or "0" in av:
        n, hh = 32, 16; y, x = np.mgrid[0:hh, 0:n].astype(np.float32) + .5; d = np.hypot(np.maximum(np.abs(x - n / 2) - 16 + 6, 0), np.maximum(np.abs(y - hh / 2) - 8 + 6, 0)) - 6; v = y / hh; o = np.ones((hh, n, 4), np.float32); o[..., :3] = np.clip(.98 - .42 * v + .22 * np.exp(-((v - .24) / .12) ** 2), 0, 1.0)[..., None]; o[..., 3] = sm(.5, -.5, d); save(o, "ui_fuellung")
main()
