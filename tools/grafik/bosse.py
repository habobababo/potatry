"""Die drei Bosse, ihr Bossraum, ihre Rohstoffe und die Runenspitzhacke (seit 19.12.2026).
boss_<key>_<bild>: boese (verfault, wartet) | wut (Angriff) | benommen | freund | froh | eifer (Übungskampf) | schlaf
Boden bei z = 0, Bild x -44..44, z -4..76, 8 px je Einheit.
blender -b -P bosse.py -- [ruebrecht:boese|kuerbrand|zwiebold:freund|raum|stoffe|hacke ...]   PROBE=1 rendert klein und schnell."""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
import kit, figuren
from figuren import Body, patch, eye, crack, skin, glowm, blossom, shroom, V3
PROBE = bool(os.environ.get("PROBE"))
BOX, PPU, SPP = (-44, -4, 44, 76), 4 if PROBE else 8, 10 if PROBE else 28
BILDER = ["boese", "wut", "benommen", "freund", "froh", "eifer", "schlaf"]
FAUL = ("boese", "wut", "benommen")

def rund(pts, r, ma, res=10): return curve(pts, r, ma, res)

def moder(B, stellen, seed):
    """Fäulnis: fliederfarbene Schimmelpolster wie bei den Fauligen, dazu giftige Sporen"""
    rnd = random.Random(seed); s = N("moder", .6, .3); a = s.noise(.5, 4); s.col(s.mix(s.mr(a, .3, .7), "#6a5f9c", "#a79fd6")); s.b.inputs["Sheen Weight"].default_value = .6; s.bump(a, .5, .5)
    sp = glow("#c8f04a", 1.1)
    for az, z, n, g in stellen:
        for i in range(n):
            p = B.r(az + rnd.uniform(-.28, .28) * g, z + rnd.uniform(-3.4, 3.4) * g, -.2); ball(p, rnd.uniform(1.3, 2.9) * g, s.m, (1, .8, .95))
        for i in range(max(1, n // 3)): ball(B.r(az + rnd.uniform(-.3, .3) * g, z + rnd.uniform(-3.5, 3.5) * g, 2.0 * g), .55, sp)

def braue(B, x, z, w, kipp, ma, d=1.0):
    """kipp > 0: innen tiefer (zornig)"""
    s = -1 if x < 0 else 1; rund([B.f(x - s * w, z - kipp * w, .8), B.f(x, z + .6, 1.5), B.f(x + s * w, z + kipp * w, .8)], [.75 * d, 1.5 * d, .55 * d], ma)

def maul(B, z, w, h, zahn, oben=4, unten=2, zunge="#e0566a"):
    """offenes Maul mit Zähnen"""
    patch(B, 0, z, lambda t: (w * math.cos(t * math.tau), h * math.sin(t * math.tau) * (1 if math.sin(t * math.tau) < 0 else .75)), plain("#3a0f1c", .6), .1)
    patch(B, 0, z - h * .52, lambda t: (w * .55 * math.cos(t * math.tau), h * .34 * math.sin(t * math.tau)), plain(zunge, .4), .3)
    for n, zz, r in ((oben, z + h * .62, -1), (unten, z - h * .82, 1)):
        for i in range(n):
            x = (i + .5) / n * 2 - 1; x *= w * .72; l = h * (.5 if r < 0 else .42) * (1 - .25 * abs(x / w)); q = B.f(x, zz, .5)
            rund([q, q + V3((0, -.5, r * l * .55)), q + V3((0, -.3, r * l))], [w * .085, w * .07, .12], zahn)

def auge(B, x, z, r, lid, bild, iris):
    """Auge passend zum Bild"""
    figuren.MOOD = {"benommen": "au", "froh": "zu"}.get(bild, "normal")
    if bild in ("boese", "wut"): eye(B, x, z, r, lid, .30 if bild == "boese" else .55, -.34, iris, low=.75)
    elif bild == "eifer": eye(B, x, z, r, lid, .5, -.2, iris, low=.9)
    else: eye(B, x, z, r, lid, .86, .12, iris, closed=bild == "schlaf", low=.95)
    figuren.MOOD = "normal"

# ---------------------------------------------------------------- Rübrecht: Rübe mit Steinschultern, rammt und stampft

def ruebrecht(bild):
    faul = bild in FAUL; rnd = random.Random(4)
    P = dict(h=19, hi="#8e3568" if faul else "#c9407e", mid="#8a3460" if faul else "#c24a80", lo="#a8947e" if faul else "#f2d9bd", netz="#6a2850" if faul else "#a53368", punkt="#4d1c3c" if faul else "#7c2450", blush="#e8607a")
    at = V3((0, 0, 27)); B = Body((21, 16, 20), lambda u: (1.06 + .10 * u - .10 * math.cos(u * 2.2)) * (1 if u > -.35 else 1 - .35 * ((-.35 - u) / .65) ** 1.6), lambda u: 0, 4, .055,
        [((-.85, -.35, .35), .16, .05), ((.8, -.5, -.3), .15, .05), ((.2, -.95, .62), .13, .04)], at=at, nu=320, nv=200)
    B.mat(skin(P, 3, [B.f(-12.4, 23), B.f(12.4, 23)])); lid = skin(P, 3); wz = bark("#a8845e" if faul else "#dcb98a"); wd = bark("#7d5e46" if faul else "#b98f62")
    for z, a0, a1 in ((39, -.9, -.2), (36.5, .35, 1.1), (15.5, -.8, .1), (13, .3, .9)):       # Ringfalten der Rübe
        rund([B.r(a0 + (a1 - a0) * i / 10, z + .35 * math.sin(i), -.02) for i in range(11)], [.08] + [.3] * 9 + [.08], plain(P["netz"], .7))
    for s in (-1, 1): auge(B, s * 7.2, 29, 3.7, lid, bild, "#d8264e" if faul else "#7a3fb0")
    br = wd
    if bild != "schlaf":
        for s in (-1, 1): braue(B, s * 7.6, 35.2 if bild != "froh" else 37, 4.6, {"boese": .42, "wut": .55, "eifer": .34, "benommen": -.25}.get(bild, -.08), br, 1.05)
    ball(B.f(0, 24.6, .5), 2.2, lid, (1.25, .85, .9)); zahn = plain("#f6ead0", .35); dl = plain("#4a1430", .7)
    # Mund, darunter zwei Hauer
    if bild == "wut": maul(B, 17.2, 8.2, 5.2, zahn, 4, 2)
    elif bild in ("freund", "froh"):
        patch(B, 0, 20.2, figuren.grin(6.4, 5.2 if bild == "froh" else 3.6), plain("#4a1020", .6), .08); bild == "froh" and patch(B, 0, 16.6, lambda t: (3.2 * math.cos(t * math.tau), 1.2 * math.sin(t * math.tau)), plain("#f07a7e", .5), .25)
    elif bild == "schlaf": patch(B, 0, 18, lambda t: (2.0 * math.cos(t * math.tau), 1.5 * math.sin(t * math.tau)), plain("#4a1020", .6), .08)
    elif bild == "benommen": rund([B.f(x, 18 + (1.1 if i % 2 else -.6), .2) for i, x in enumerate((-6, -3.6, -1.2, 1.2, 3.6, 6))], [.3, .5, .5, .5, .5, .3], dl)
    else: rund([B.f(-6.8, 16.6 if bild == "boese" else 18.6, .2), B.f(-3, 18.8 if bild == "boese" else 17.6, .25), B.f(3, 18.8 if bild == "boese" else 17.6, .25), B.f(6.8, 16.6 if bild == "boese" else 18.6, .2)], [.3, .65, .65, .3], dl)
    if bild != "wut":
        for s in (-1, 1): p = B.f(s * 5.4, 17.4, .3); rund([p, p + V3((s * .7, -1.2, 1.9)), p + V3((s * .4, -1.0, 4.2))], [1.05, .85, .12], zahn)
    # Wurzelbeine, Wurzelschwanz
    for s in (-1, 1):
        rund([(s * 8, -1, 13), (s * 11.5, -2, 8), (s * 12.5, -3.5, 2.4)], [5.2, 4.2, 3.6], wz)
        for dx, dy in ((-4.2, -3.5), (0, -5.5), (4.4, -3)): q = V3((s * 12.5, -3.5, 2.2)); rund([q, q + V3((dx * .7, dy * .7, 0)), q + V3((dx * 1.35, dy * 1.2, -1.4))], [2.3, 1.7, .5], wz)
    rund([(0, 4, 12), (1.5, 6, 6), (6, 8, 2), (13, 9, 1.4), (19, 9, 3)], [4, 3, 2, 1.1, .2], wd)
    # Arme mit Steinfäusten; beim Angriff erhoben
    st = [stone("#6d6779" if faul else "#8b8799", .25), stone("#5c5669" if faul else "#777388", .25)]; hoch = bild == "wut"
    for s in (-1, 1):
        a = B.r(s * 1.35, 33, -1.5); h = V3((s * 32, -5, 49)) if hoch else V3((s * 31, -7, 12)); el = V3((s * 33, -1, 33)) if hoch else V3((s * 32, -1, 25))
        if bild == "froh": el, h = V3((s * 32, -1, 30)), V3((s * 33, -5, 45))
        rund([a, (a + el) / 2 + V3((s * 1.5, 0, 2)), el, h], [3.6, 3.2, 3.0, 3.4], wz); rock(h.x, h.z, 6.6, st[0], h.y, 3 + s, (1.05, 1, .95), .42, 3, True)
        for i, (u, v) in enumerate(((-3.6, 2.2), (0, 3.4), (3.6, 2.0))): rock(h.x + u, h.z + (v if hoch or bild == "froh" else -v), 2.7, st[1], h.y - 4.2, 9 + i + s, (1, 1, .95), .4, 2, True)
        for i, (az, z, r) in enumerate(((1.25, 39, 5.6), (1.5, 43, 4.0), (1.0, 43.5, 3.4))): p = B.r(s * az, z, .8); rock(p.x, p.z, r, st[i % 2], p.y, 20 + i * 3 + s, (1.15, 1, .8), .4, 3, True)   # Steinschultern
        if not faul: p = B.r(s * 1.3, 43.5, 3.4); ball(p, 2.2, plain("#7cae45", .9, .1), (1.6, 1.2, .5))
    # Rübenblätter
    lm = leafmat("#4a4a2c", "#7d7a3e", "#a8506e") if faul else leafmat("#2f6f2c", "#6cb844", "#e0527e"); sc_ = plain("#8a2c58" if faul else "#d84a82", .4)
    for i, (an, L, W) in enumerate(((150, 20, 9.5), (30, 20, 9.5), (122, 25, 11), (58, 25, 11), (92, 27, 11))):
        a = math.radians(an); b = V3((math.cos(a) * 4, -1 + (i % 2) * 2, 44.5)); t = b + V3((math.cos(a) * 5, -.5, math.sin(a) * 4.5)); rund([b, (b + t) / 2 + V3((0, 0, .8)), t], [1.7, 1.3, 1.0], sc_); leaf(t, a - (.2 if faul and i != 2 else .0) * (1 if an < 90 else -1), L * (.82 if faul else 1), W, 2.2 if an < 90 else -2.2, lm)
    if faul: moder(B, ((-.95, 38, 7, 1.15), (.75, 13.5, 6, 1.0), (1.15, 27, 4, .8), (-1.1, 17, 4, .8)), 5)
    else: blossom(B.f(-11.5, 41.5, 1.6) + V3((0, -1.2, 0)), 2.2, "#fff1f7"); shroom(tuple(B.r(1.0, 44, 2.6) + V3((0, 0, 2.0))), 1.9)

# ---------------------------------------------------------------- Kürbrand: Kürbis mit Glut im Bauch

def kuerbrand(bild):
    faul = bild in FAUL
    P = dict(h=18, hi="#c8702c" if faul else "#ffb24a", mid="#a84e22" if faul else "#f58426", lo="#5e2a1c" if faul else "#c2541c", netz="#7c3a1c" if faul else "#d96a1e", punkt="#5a2614" if faul else "#b04a14", blush="#ff6a4a")
    def sec(p, a, u): return 0.0, 2.3 * (1 - abs(u) ** 5) * abs(math.cos(a * 5.5 + .2)) ** 7
    B = Body((26, 20, 19.5), lambda u: 1 + .03 * math.cos(u * 3) - .0 * u, lambda u: 0, 7, .03, [((0, 0, 1), .34, .16)], sec, at=(0, 0, 24), nu=440, nv=200)
    B.mat(skin(P, 3)); lid = skin(P, 3)
    gl = N("glut", .4); a = gl.noise(.16, 3); gl.col("#ff9a2e"); gl.emit(gl.mix(gl.mr(a, .35, .65), "#ff7a1a", "#ffd24a") if not (faul and bild != "wut") else gl.mix(gl.mr(a, .35, .65), "#e0421a", "#ff8a2a"), 1.5 if bild != "schlaf" else .7); gl = gl.m; rand = plain("#7a3312" if not faul else "#33130c", .7)
    def loch(x, z, f, g=1.13, off=.3):      # ausgeschnitzt: dunkler Rand, dahinter Glut
        patch(B, x, z, lambda t: tuple(q * g + .0 for q in f(t)), rand, off, 60); patch(B, x, z, f, gl, off + .28, 60)
    def viel(pts):                          # Vieleck als Randkurve
        n = len(pts); l = [math.dist(pts[i], pts[(i + 1) % n]) for i in range(n)]; ges = sum(l)
        def f(t):
            s = t * ges
            for i in range(n):
                if s <= l[i] or i == n - 1: k = min(1, s / l[i]); p, q = pts[i], pts[(i + 1) % n]; return (p[0] + (q[0] - p[0]) * k, p[1] + (q[1] - p[1]) * k)
                s -= l[i]
        return f
    for s in (-1, 1):
        x = s * 9.2
        if bild in ("boese", "wut", "eifer"): k = 1.15 if bild == "wut" else 1.0; loch(x, 28.5, viel([(-s * 5.2 * k, -1.6 if bild != "eifer" else -.2), (s * 1.2 * k, -3.9), (s * 5.0 * k, -1.4), (s * 5.4 * k, 4.8 * k if bild != "eifer" else 3.6)]))
        elif bild == "benommen":
            dk = gl
            for q in (-1, 1): rund([B.f(x - 3.6, 29 - 3.2 * q, .4), B.f(x, 29, .6), B.f(x + 3.6, 29 + 3.2 * q, .4)], [.5, .95, .5], dk)
        elif bild == "freund":
            loch(x, 29, lambda t: (3.7 * math.cos(t * math.tau), 4.7 * math.sin(t * math.tau))); ball(B.f(x + .4, 28.4, .9), 1.9, plain("#3a160c", .3), (1, .4, 1.25)); ball(B.f(x - .5, 30.2, 1.9), .75, glow("#fffbe0", 1.2), (1, .4, 1))
        elif bild == "froh": rund([B.f(x - 4.4, 27.2, .4), B.f(x, 31.4, .6), B.f(x + 4.4, 27.2, .4)], [.7, 1.35, .7], gl)
        else: rund([B.f(x - 4.2, 28.8, .4), B.f(x, 26.8, .6), B.f(x + 4.2, 28.8, .4)], [.4, .8, .4], gl)
    if bild != "schlaf": loch(0, 23.2, viel([(-1.9, -1.3), (1.9, -1.3), (0, 2.0)]), 1.3)
    w = 13.5
    if bild == "wut": loch(0, 14.6, viel([(-w, 4.4), (-9, 3.0), (-7, 5.0), (-4.5, 3.0), (-2, 5.2), (2, 3.2), (4.5, 5.2), (7, 3.0), (9, 4.8), (w, 4.4), (9.5, -3.2), (6, -5.6), (3.6, -3.4), (0, -6.4), (-3.6, -3.4), (-6, -5.6), (-9.5, -3.2)]), 1.1)
    elif bild in ("boese", "eifer"): loch(0, 14.8, viel([(-12.5, -1.6), (-9, 2.6), (-6.4, .6), (-4, 3.4), (0, 1.2), (4, 3.4), (6.4, .6), (9, 2.6), (12.5, -1.6), (7.4, -1.2), (5, -3.2), (2.4, -1.0), (-2.4, -1.0), (-5, -3.2), (-7.4, -1.2)] if bild == "boese" else [(-12.5, 3.2), (-6, 1.0), (0, .4), (6, 1.0), (12.5, 3.2), (8, -2.4), (4.6, -3.6), (3.2, -1.8), (0, -4), (-3.2, -1.8), (-4.6, -3.6), (-8, -2.4)]), 1.12)
    elif bild in ("freund", "froh"): loch(0, 15.4, viel([(-12, 3.6), (-7.4, 1.2), (-4.2, .4), (-4.2, -1.4), (-1.4, -1.4), (-1.4, 0), (4.6, .4), (7.4, 1.2), (12, 3.6), (9, -2.4), (5, -5), (2.4, -5.4), (2.4, -3.4), (-.4, -3.4), (-.4, -5.6), (-5, -5), (-9, -2.4)]), 1.1)
    elif bild == "benommen": rund([B.f(x, 14 + (1.4 if i % 2 else -1.0), .5) for i, x in enumerate((-9, -6, -3, 0, 3, 6, 9))], [.5, .9, .9, .9, .9, .9, .5], gl)
    else: loch(0, 14, lambda t: (2.4 * math.cos(t * math.tau), 1.7 * math.sin(t * math.tau)), 1.25)
    if bild in ("freund", "froh"):
        for s in (-1, 1): patch(B, s * 16.4, 21.5, lambda t: (2.6 * math.cos(t * math.tau), 1.7 * math.sin(t * math.tau)), plain("#ff7d5a", .6), .05)
    # Stiel mit Flamme, Ranken, Blätter
    sti = bark("#4e5a34" if faul else "#6f9440"); rund([(0, 0, 39), (-.6, 0, 44), (1.6, -.5, 49), (6, -1, 52)], [4.6, 3.0, 2.5, 3.0], sti)
    for i in range(6): an = i * math.tau / 6 + .2; rund([(0, 0, 42.5), (math.cos(an) * 4.5, math.sin(an) * 4, 42), (math.cos(an) * 9.5, math.sin(an) * 8, 40.6)], [2.0, 1.7, .4], sti)
    k = {"wut": 1.55, "schlaf": .45, "froh": 1.2, "benommen": .6}.get(bild, 1.0)
    for r, hh, c, y in ((3.8, 13.5, "#ff6a1e" if not faul else "#d0341c", 0), (2.6, 9.4, "#ffae32" if not faul else "#ff7a24", -1.6), (1.5, 5.6, "#fff0a0" if not faul else "#ffc04a", -2.8)):
        b = V3((7.2, -1 + y, 52.5)); rund([b, b + V3((.9, 0, hh * .28)) * k, b + V3((-.5, 0, hh * .62)) * k, b + V3((.9, 0, hh)) * k], [r * .8 * k, r * k, r * .55 * k, .08], glow(c, 1.5))
    lm = leafmat("#4c5230", "#7f7c3c", "#a8a05a") if faul else leafmat("#3f8030", "#8fca4c", "#d8f09a"); leaf((-3, -5, 43), 2.75, 17, 13, 1.5, lm); leaf((-1, -6, 43), .15, 12, 9, -1.0, lm)
    rk = plain("#56663a" if faul else "#7fb04a", .5)
    for s, x0 in ((-1, -6), (1, 11)): rund([(x0 + s * 7 * (t / 22) + math.cos(t * .95) * 2.3, -7 + math.sin(t * .95) * .8, 43 - t * .2 + math.sin(t * .95) * 2.3) for t in range(23)], [.65 - .5 * t / 22 for t in range(23)], rk, 4)
    # Rankenarme mit Blatthänden, stämmige Füße
    for s in (-1, 1):
        a = B.r(s * 1.45, 24, -1.5); h = {"wut": V3((s * 38, -6, 46)), "froh": V3((s * 37, -5, 43))}.get(bild, V3((s * 35, -8, 12))); el = V3((s * 36, -1, 27 if h.z < 20 else 30))
        rund([a, (a + el) / 2 + V3((0, 0, 2)), el, h], [2.8, 2.5, 2.2, 2.4], sti); d = (h - el).normalized(); ball(h, 3.3, sti)
        for q in (-1, 0, 1): e = V3((d.x * .9 + q * .75, -.5, d.z * .9)).normalized(); rund([h, h + e * 4, h + e * 6.8 + V3((0, -.8, 0))], [1.9, 1.6, .5], sti)
        leaf(h - d * 5, math.atan2(d.z, d.x) + s * 1.2, 8, 5.4, .6, lm)
        rund([(s * 9, -3, 8), (s * 12, -5, 3.4), (s * 13.5, -9, 2.2)], [5, 4.4, 3.4], sti); [rund([(s * 13.5, -9, 2), (s * 13.5 + q * 3.4, -12.4, 1.4)], [2.0, 1.0], sti) for q in (-1, 0, 1)]
    if faul: moder(B, ((-1.15, 33, 6, 1.1), (1.2, 16, 6, 1.1), (.62, 38.5, 5, .9), (-.8, 9, 4, .8)), 8)
    else: blossom((13.5, -13.5, 41), 2.4, "#ffd84a"); blossom((-15, -14.5, 38.5), 1.7, "#ffe68a")

# ---------------------------------------------------------------- Zwiebold: einäugige Runenzwiebel, schwebt

GLYPHEN = [[[(0, -1), (0, 1)], [(0, .9), (.6, .3)], [(0, .2), (.6, -.4)]], [[(-.5, -1), (-.5, 1), (.5, .2), (-.5, -.1)]], [[(-.6, -1), (0, 1), (.6, -1)], [(-.35, -.2), (.35, -.2)]], [[(0, 1), (.6, 0), (0, -1), (-.6, 0), (0, 1)]], [[(-.5, 1), (-.5, -1)], [(.5, 1), (.5, -1)], [(-.5, .4), (.5, -.4)]], [[(0, -1), (0, 1)], [(-.6, .4), (0, 1), (.6, .4)]]]

def zwiebold(bild):
    faul = bild in FAUL; rnd = random.Random(6)
    def schale(c0, c1, c2, n=26):
        s = N("zwiebel", .34, .5); X, Y, Z = s.xyz(); a = s.math("ARCTAN2", X, s.mul(Y, -1)); w = s.math("SINE", s.add(s.mul(a, n), s.mul(s.noise(.12, 3), 5))); w2 = s.math("SINE", s.add(s.mul(a, n * 2.7), s.mul(s.noise(.2, 3), 4)))
        c = s.mix(s.mr(Z, -18, 20), c0, c1); c = s.mix(s.mul(s.mr(w, .55, 1), .55), c, c2); c = s.mix(s.mul(s.mr(w2, .7, 1), .25), c, c0); s.col(c); s.bump(w, .25, .25); s.b.inputs["Coat Weight"].default_value = .5; s.b.inputs["Coat Roughness"].default_value = .25
        s.b.inputs["Subsurface Weight"].default_value = .15; s.b.inputs["Subsurface Radius"].default_value = (2, 1, 2); return s.m
    ha = schale("#3a2a58", "#5d3f80", "#7f62a4") if faul else schale("#8d4fc4", "#b878e6", "#e6c4ff"); hell = schale("#7a6a94", "#9a88b4", "#c0b0d4", 18) if faul else schale("#e8d4f6", "#f8ecff", "#cfa6ec", 18)
    prof = lambda u: 1.0 if u < .25 else max(.05, 1 - .98 * ((u - .25) / .75) ** 1.25 * (1 - .25 * ((u - .25) / .75)))
    B = Body((22, 18, 23), prof, lambda u: 1.6 * max(0, u - .4) ** 2 * 3, 3, .02, [], at=(0, 0, 30), nu=320, nv=220); B.mat(ha)
    # abgeplatzte Schalen: Blätter, die sich unten und oben lösen
    def pelle(az0, z0, z1, br, weg, ma, ma2):
        V, F = [], []; nu, nv = 22, 18
        for j in range(nv + 1):
            t = j / nv; z = z0 + (z1 - z0) * t; b = br * math.sin(math.pi * min(1, .5 + t * .5)) ** .8 + .02
            for i in range(nu + 1): az = az0 + (i / nu * 2 - 1) * b; p = B.r(az, z, .7); o = V3((math.sin(az0), -math.cos(az0), 0)); V.append(p + o * weg * t ** 2 + V3((0, 0, (-.25 if z1 > z0 else .25) * weg * t ** 3)))
        for j in range(nv):
            for i in range(nu): q = j * (nu + 1) + i; F.append((q, q + 1, q + nu + 2, q + nu + 1))
        me = bpy.data.meshes.new("pelle"); me.from_pydata([tuple(v) for v in V], [], F); me.update(); o = link(me, ma); me.materials.append(ma2); so = o.modifiers.new("s", "SOLIDIFY"); so.thickness = .5; so.offset = 1; so.material_offset = 1
    for az, br, weg in ((-1.2, .55, 10), (1.25, .55, 10.5), (2.6, .6, 9), (-2.6, .6, 9)): pelle(az, 22, 43, br, weg, hell, ha)
    for az, br, weg in ((-.95, .42, 5), (1.0, .42, 5.5)): pelle(az, 24, 11.5, br, weg, hell, ha)
    # das eine große Auge
    z0 = 33.5; ir = {"boese": "#e02a6a", "wut": "#ff3a4a"}.get(bild, "#1fb6c8")
    if faul and bild != "benommen": patch(B, 0, z0, lambda t: (10.2 * math.cos(t * math.tau), 8.6 * math.sin(t * math.tau)), plain("#22143a", .7), .12, 60)
    figuren.MOOD = {"benommen": "au", "froh": "zu"}.get(bild, "normal")
    if bild in ("boese", "wut"): eye(B, -.2, z0, 7.0, ha, .42 if bild == "boese" else .85, 0, ir, low=.72)
    elif bild == "eifer": eye(B, -.2, z0, 7.0, ha, .5, 0, ir, low=.95)
    else: eye(B, -.2, z0, 7.0, ha, .95, 0, ir, closed=bild == "schlaf", low=.98)
    figuren.MOOD = "normal"; gold = metal("#8a7440" if faul else "#f0c050", .25)
    if bild not in ("schlaf", "froh", "benommen"):
        k = {"boese": -2.4, "wut": -3.4, "eifer": -1.6}.get(bild, .8); rund([B.f(-9, 41.5 - k * .2, .6), B.f(-4.4, 41.6 + k * .1, 1.5), B.f(0, 41.4 + k, 1.6), B.f(4.4, 41.6 + k * .1, 1.5), B.f(9, 41.5 - k * .2, .6)], [.5, 1.2, 1.35, 1.2, .5], hell)
    dl = plain("#2a1440", .7)
    if bild == "wut": maul(B, 19.5, 6.4, 3.9, plain("#f2e8ff", .35), 5, 3, "#a45ae0")
    elif bild in ("freund", "froh"): patch(B, 0, 21.6, figuren.grin(4.4, 4.0 if bild == "froh" else 2.4), plain("#3a1450", .6), .1)
    elif bild == "schlaf": patch(B, 0, 20.4, lambda t: (1.6 * math.cos(t * math.tau), 1.2 * math.sin(t * math.tau)), dl, .1)
    elif bild == "benommen": rund([B.f(x, 20.5 + (.9 if i % 2 else -.6), .2) for i, x in enumerate((-4, -2, 0, 2, 4))], [.3, .5, .5, .5, .3], dl)
    else: k = 1 if bild == "boese" else -1; rund([B.f(-4.6, 20.4 - k, .2), B.f(0, 20.4 + k * .9, .25), B.f(4.6, 20.4 - k, .2)], [.25, .55, .25], dl)
    # Runen rund um den Bauch
    gm = glowm({"wut": 1.9, "schlaf": .5, "benommen": .4}.get(bild, 1.3), "#ff4a8a" if faul else CYAN); dk = plain("#1c1030", .8)
    for i in range(7):
        az = (i - 3) * .3; m = 14.6 - .8 * math.cos(az * 2); gk = GLYPHEN[i % 6]
        for zug in gk:
            pts = []
            for q in range(len(zug) - 1): pts += [(zug[q][0] + (zug[q + 1][0] - zug[q][0]) * t / 3, zug[q][1] + (zug[q + 1][1] - zug[q][1]) * t / 3) for t in range(4)]
            rund([B.r(az + p[0] * .105, m + p[1] * 2.1, .02) for p in pts], .62, dk, 3); rund([B.r(az + p[0] * .105, m + p[1] * 2.1, .32) for p in pts], .34, gm, 3)
    # Lauch auf dem Kopf, Kristallkrone
    st = leafmat("#3c4a3a", "#6a7a4c", "#98a070") if faul else leafmat("#2f7a4c", "#7ad070", "#e0ffd0"); top = V3((3.4, 0, 50))
    for an, L, W, bd in ((100, 21, 4.6, 3), (70, 19, 4.4, -3.5), (128, 16, 4.0, 4), (48, 15, 4.0, -4)): leaf(top, math.radians(an), L, W, bd, st)
    cm = crystal("#b0305a" if faul else "#2bc4d6", "#d0245a" if faul else "#12a0b8", .9)
    for az, L, r, an in ((-.75, 9, 1.7, -.6), (-.28, 11, 2.0, -.22), (.28, 11, 2.0, .28), (.75, 9, 1.7, .66)): p = B.r(az, 46.2, .2); prism(p.x, p.z - .6, L, r, an, cm, p.y - .4)
    rund([B.r(a / 24 * math.tau, 45.6, .6) for a in range(25)], 1.15, gold)
    # schwebende Kristallhände, Wurzelbart
    for s in (-1, 1):
        h = {"wut": V3((s * 35, -6, 47)), "froh": V3((s * 33, -6, 43))}.get(bild, V3((s * 33, -8, 24 if bild != "schlaf" else 13)))
        auf = h.z > 40; ball(h, 3.5, hell, (1.05, .8, 1.1)); rund([h + V3((math.cos(a / 16 * math.tau) * 3.3, math.sin(a / 16 * math.tau) * 2.8, -3.0 if auf else 3.0)) for a in range(17)], .8, gold)
        for q in (-1.15, -.4, .4, 1.15): prism(h.x + q * 2.2, h.z + (1.8 if auf else -1.8), 7.2 - abs(q) * 1.6, 1.25, q * .42 if auf else math.pi - q * .42, cm, h.y - .6)
    wb = plain("#8d7f98" if faul else "#f4ead8", .7)
    for i in range(34): a = rnd.uniform(0, math.tau); r = rnd.uniform(.5, 6); b = V3((math.cos(a) * r, math.sin(a) * r, 8.4)); L = rnd.uniform(4, 8.4) * (1.1 - r / 14); w = rnd.uniform(-2, 2); rund([b, b + V3((w * .4 + b.x * .2, 0, -L * .5)), b + V3((w + b.x * .5, 0, -L))], [.7, .5, .1], wb, 5)
    if faul: moder(B, ((-1.1, 25, 6, 1.0), (1.05, 34, 6, 1.0), (.55, 15.6, 4, .75), (-.7, 42, 4, .7)), 13)
    else: blossom(B.r(-.95, 43.8, 2.6), 2.0, "#f3e4ff", 6)

CYAN = "#35dfe8"

# ---------------------------------------------------------------- Bossraum: 48 x 5 Zellen Boden, dahinter eine Nische 48 x 32 Zellen

def raum_boden():
    """Unterkante links bei 0/0, 96 breit, 10 hoch"""
    from maschinen import rivet
    ba = [stone("#5a5570", .2), stone("#4d4862", .2), stone("#676280", .2)]; random.seed(5); x = 0
    while x < 96: w = min(96 - x, random.choice((10, 12, 14))); w = 96 - x if 96 - x - w < 6 else w; box(x + .2, .2, x + w - .2, 7.4, random.choice(ba), random.uniform(-.4, .4), 9, 1.0); x += w
    box(0, 7.0, 96, 9.9, wood("#7a4c2a"), -.6, 11, .6); [rivet(x, 8.4, -6.2) for x in range(5, 96, 10)]
    for s, x in ((1, 5), (-1, 91)): rund([(x, -6, 9.4), (x + s * 4, -6.4, 5), (x + s * 11, -6, 3.4), (x + s * 17, -5.4, .8)], [1.7, 1.5, 1.1, .3], bark("#9a6636")); rund([(x + s * 4, -6.4, 5), (x + s * 5, -6.4, 2), (x + s * 8, -6, .5)], [1.1, .8, .2], bark("#9a6636"))
    disc(48, 4.2, 4.4, metal("#e2b548", .25), -5, 2, .5); disc(48, 4.2, 3.3, plain("#2a2440", .5), -6, .8, .2); kit_knolle(48, 4.2, -7, 1.9)

def kit_knolle(x, z, y, r):
    ball((x, y, z - .1 * r), r, plain("#f0bd4c", .5), (.86, .4, 1)); lm = leafmat("#4a8a30", "#9bd65a", "#e2f6b0"); leaf((x, y - .4, z + r * .8), .6, r * .9, r * .6, .1, lm); leaf((x, y - .4, z + r * .8), 2.54, r * .9, r * .6, .1, lm)
    for s in (-1, 1): ball((x + s * r * .3, y - r * .4, z), r * .13, plain("#2a1712", .3), (1, .5, 1.3))

def raum_hinten():
    """Nische mit Wurzelbogen, Laternen und Bannern; 0..96 breit, 0..64 hoch"""
    random.seed(11); y = 8
    dunkel = [stone("#3a3650", .2), stone("#343049", .2), stone("#413c59", .2), stone("#39344d", .2)]
    for r_ in range(9):                                       # Mauer aus großen Quadern, oben rund
        z = r_ * 7; x = -5 if r_ % 2 else 0
        while x < 96:
            w = 10 + (int(x) * 7 + r_ * 3) % 4; a, b = max(3, x), min(93, x + w); dach = 62 - 24 * max(0, abs((a + b) / 2 - 48) / 48 - .35) ** 1.5 * 2.2
            if b - a > 2 and z + 6.6 < dach: box(a + .25, z + .25, b - .25, z + 6.75, random.choice(dunkel), y + random.uniform(-.5, .5), 4, .9)
            x += w
    w1, w2 = bark("#8a5c34"), bark("#6f4827")
    for s in (-1, 1):                                         # Wurzelsäulen, die oben zum Bogen werden
        X = lambda u: 48 + s * u
        for k, (o, r, m) in enumerate(((0, 4.0, w1), (3.2, 2.5, w2), (-3.0, 2.1, w2))):
            rund([(X(44 + o * .5), 1 - k * 1.2, 0), (X(43 + o + math.sin(k) * 1.5), 0 - k * 1.6, 16), (X(42.5 - o * .4), -1 - k, 32), (X(38 + o * .5), 0 - k, 47), (X(26), -k, 56 + o * .5), (X(10), -k * .6, 60 + o * .4), (X(-6), 0, 61 - o * .4)], [r * 1.5, r, r * .95, r * .9, r * .85, r * .7, r * .3], m)
        rund([(X(45), -4, 2), (X(50 - 4), -7, 1.4), (X(40), -9, .6)], [3, 2, .6], w1)
        lam = V3((X(33), -5, 37)); rund([(X(37), -1, 48), (X(34), -4, 47.5), lam + V3((0, 0, 4.4))], [.7, .5, .35], metal("#3b4152", .3)); box(lam.x - 2.4, lam.z - 3, lam.x + 2.4, lam.z + 3, glow("#ffca62", 1.5), lam.y, 4, .8); box(lam.x - 3, lam.z + 2.8, lam.x + 3, lam.z + 4.4, metal("#e2b548", .25), lam.y, 5.4, .5); box(lam.x - 3, lam.z - 4.2, lam.x + 3, lam.z - 2.8, metal("#e2b548", .25), lam.y, 5.4, .5)
        bx = X(20); to = cloth("#b8433a"); V = [(bx - 5, 50), (bx + 5, 50), (bx + 5, 28), (bx, 23), (bx - 5, 28)]; poly(V, to, 4.4, .6, .2); rund([(bx - 6.4, 3.6, 50.4), (bx + 6.4, 3.6, 50.4)], .8, metal("#e2b548", .25)); kit_knolle(bx, 38, 3.4, 3.4)
    lm = leafmat("#3f7d2c", "#8cc94f", "#d6efa0"); mo = plain("#6b9c3e", .9, .1)
    for x, z in ((18, 58), (30, 61.5), (44, 63), (58, 62.6), (70, 60.6), (80, 56)): ball((x, -2, z), 2.8, mo, (1.6, 1, .6)); leaf((x, -4, z), 4.4 if x < 48 else 5.0, 6, 3.4, .4, lm)
    blossom((24, -5, 60), 1.7, "#fbf6ff"); blossom((74, -5, 59.4), 1.9, "#e9d4ff")
    for x, L, an in ((8, 8, -.25), (12, 5.6, .2), (87, 8.4, .25), (83, 5, -.2)): prism(x, 0, L, 1.5, an, crystal(), -8)

# ---------------------------------------------------------------- Rohstoffe und Werkzeug

def stoff(k):
    if k == "hartwurz":
        ma, mb = bark("#b23a72"), bark("#8a2c5a"); me = metal("#aeb8cb", .25)
        for x, kr, m, y in ((-5.4, -3, mb, 1), (5.6, 3, mb, 1), (0, .6, ma, -2)):
            rund([(x, y, 11), (x + kr * .3, y, 3), (x + kr, y - .5, -5), (x + kr * 2.0, y, -13)], [4.4, 4.0, 2.9, .5], m); ball((x, y, 11), 4.4, m, (1, 1, .55)); rund([(x + kr * .7, y - 2, -2), (x + kr * 1.2 + 3, y - 2.5, -5), (x + kr * 1.2 + 5.4, y - 2, -9)], [1.3, .9, .2], m)
        rund([(-9.6, -5.4, 3.0), (-4, -7.2, 2.0), (4, -7.2, 2.0), (9.6, -5.4, 3.0)], [1.2, 1.5, 1.5, 1.2], me); lm = leafmat("#2f6f2c", "#6cb844", "#e0527e"); [leaf((x, -1, 12), a, 5.6, 3.6, .3, lm) for x, a in ((-4, 2.2), (4, .9), (0, 1.57))]
    elif k == "glutkern":
        sch = plain("#5a2c1a", .5)
        for x, z, r, rot, y in ((-5.6, -6, .78, -.5, 1), (6, -6.4, .74, .55, 1), (0, 1.4, 1.1, .08, -4)):
            s = N("kern", .3, .5); X, Y, Z = s.xyz(); a = s.noise(.3, 4); s.col("#ffb84a"); s.emit(s.mix(s.mr(a, .35, .65), "#ff7a1e", "#ffe07a"), 1.25)
            e = bpy.data.objects.new("e", None); kit.sc.collection.objects.link(e)
            for ma, g, yy, dz in ((sch, 1.0, 0, 0), (s.m, .74, -2.2, -.3)):
                pts = [(math.sin(t / 40 * math.tau) * 7.2 * g * (1 - .42 * max(0, math.cos(t / 40 * math.tau))), math.cos(t / 40 * math.tau) * 10.8 * g + dz) for t in range(40)]; o = poly(pts, ma, yy, 4, 1.4); o.parent = e
            e.location = (x, y, z); e.scale = (r, r, r); e.rotation_euler = (0, rot, 0)
        for x, z, r in ((-10, 7, .8), (9.6, 6.4, .9), (-7.4, 11, .55), (7, 11.4, .6)): ball((x, -5, z), r, glow("#ffb03a", 1.8))
    else:
        s = N("sch", .28, .5); X, Y, Z = s.xyz(); w = s.math("SINE", s.mul(X, 2.6)); s.col(s.mix(s.mr(w, .3, 1), "#b878e6", "#ecd2ff")); s.b.inputs["Coat Weight"].default_value = .6; s = s.m
        for x, z, g, rot, y in ((-5, -4, .86, .5, 2), (5.4, -4.4, .84, -.5, 2), (0, 1.6, 1.1, 0, -3)):
            V, F = [], []; nu, nv = 20, 20
            for j in range(nv + 1):
                t = j / nv; b = math.sin(math.pi * t ** .8) ** .8 * 7.4 * g + .05
                for i in range(nu + 1): u = i / nu * 2 - 1; V.append((x + (u * b) * math.cos(rot) - (t - .5) * 22 * g * math.sin(rot) * -1, y - 4.6 * g * (1 - u * u) - 2.4 * g * math.sin(math.pi * t), z + (t - .5) * 22 * g * math.cos(rot) + u * b * -math.sin(rot)))
            for j in range(nv):
                for i in range(nu): q = j * (nu + 1) + i; F.append((q, q + 1, q + nu + 2, q + nu + 1))
            me = bpy.data.meshes.new("s"); me.from_pydata(V, [], F); o = link(me, s); so = o.modifiers.new("s", "SOLIDIFY"); so.thickness = .7
        for zug in GLYPHEN[0] + [[(-.9, -1.5), (.9, -1.5)]]: rund([(p[0] * 3.4 - .6, -11.6, 1.4 + p[1] * 4.2) for p in zug], .7, glow("#35dfe8", 1.7), 3)

def hacke_runen():
    from maschinen import W3
    import dinge
    dinge.stiel(-20, 15.5, 1.6, "#4a3a66"); dinge.grip(-18, -10.5, 2.1, "#b98a4e"); go = metal("#f0c050", .2); ob = metal("#4a2f78", .16); g = glow("#35dfe8", 1.7)
    for s_ in (1, -1):
        poly([(7.6, 1 * s_), (15.8, 1 * s_), (15.4, 6.8 * s_), (12.6, 12.6 * s_), (7.0, 18 * s_), (8.6, 11.4 * s_), (8.4, 7.2 * s_), (9.4, 4 * s_)], ob, 0, 4.2, 1.2)
        curve([(7.4, -2.0, 17 * s_), (12.0, -2.2, 12 * s_), (14.4, -2.2, 6.6 * s_), (14.8, -2.2, 3 * s_)], [.15, .5, .5, .3], metal("#e6d4ff", .1))
        for (u, v, gk) in ((11.6, 6.0, 0), (10.6, 10.6, 3)):
            for zug in GLYPHEN[gk]: curve([(u + p[1] * 1.5, -2.5, v * s_ + p[0] * 1.5) for p in zug], .38, g, 3)
        prism(15.2, 4.6 * s_, 5.4, 1.2, math.pi / 2 - .35 * s_, crystal("#a86af0", "#7a3ad0", .6), 0)
    box(8, -3.4, 16.2, 3.4, go, -.2, 5.4, .8); ball((12, -3.2, 0), 2.1, glow("#fff0b0", 1.1), (1, .6, 1))
    for u in (-6, -1, 4): curve([(u + math.cos(a / 14 * math.tau) * .5, math.sin(a / 14 * math.tau) * 1.9, math.cos(a / 14 * math.tau) * 1.9) for a in range(15)], .5, go, 3)
    curve([(-9, -1.7, .2), (-2, -1.75, -.5), (3, -1.8, .5), (8, -1.8, 0)], [.1, .36, .36, .2], g)

# ---------------------------------------------------------------- Rendern

def sichern(a, name): save(a, ("probe_" if PROBE else "") + name)

def main(only):
    if PROBE: kit.OUT = os.environ["PROBE"]
    f = only or ["ruebrecht", "kuerbrand", "zwiebold", "raum", "stoffe", "hacke"]
    for k in f:
        key, _, b = k.partition(":")
        if key in ("ruebrecht", "kuerbrand", "zwiebold"):
            for bild in ([b] if b else BILDER):
                reset(); random.seed(1); globals()[key](bild); lights(66, (0, 30)); kit.sc.world.node_tree.nodes["Background"].inputs[1].default_value = .5 if bild not in FAUL else .4
                sichern(outline(grade(shot(*BOX, PPU, SPP), 1.08, 1.07, 1.0), 2.2 if PROBE else 4, dark=.28), "boss_%s_%s" % (key, bild))
        elif key == "raum":
            q = 5 if PROBE else 8
            if b in ("", "boden"): reset(); raum_boden(); lights(70, (48, 8)); sichern(outline(grade(shot(-4, -4, 100, 14, q, SPP)), 3), "bau_bossraum")
            if b in ("", "hinten"): reset(); raum_hinten(); lights(84, (48, 34), .62); kit.sc.world.node_tree.nodes["Background"].inputs[1].default_value = .35; sichern(outline(grade(shot(-4, -4, 100, 72, q, SPP)), 3), "bau_bossraum_hinten")
        elif key == "stoffe":
            for m in ("hartwurz", "glutkern", "runenschale"):
                if b in ("", m): reset(); random.seed(1); stoff(m); lights(32, (0, 0)); q = 19 if m == "hartwurz" else 16; dz = 3 if m == "hartwurz" else 0; sichern(outline(grade(shot(-q, dz - q, q, dz + q, 64 / q, 64)), 1.7), "material_" + m)
        elif key == "hacke":
            reset(); hacke_runen(); e = bpy.data.objects.new("e", None); s = kit.sc; s.collection.objects.link(e)
            for o in list(s.objects):
                if o is not e and o.parent is None: o.parent = e
            e.rotation_euler = (0, -math.pi / 4, 0); e.scale = (.84, .84, .84); lights(34); sichern(outline(grade(shot(-16, -16, 16, 16, 8, 48)), 2.6), "werkzeug_runen")

if __name__ == "__main__": main(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
