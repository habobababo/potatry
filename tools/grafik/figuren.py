"""Die fünf spielbaren Knollen und die Mutterknolle (seit 19.12.2026: echte Knollenformen mit eigener Ausrüstung).
Arme, Beine und Werkzeug zeichnet das Spiel selbst (scripts/player.gd); mit POSE = True sind sie fest am Modell (Werbebilder).
figur_<key>_normal / _zu (glücklich) / _au (getroffen), dazu dieselben als _knolle_* ohne Spross, und _glanz (Leucht-Ebene).
bau_mutter_wach / _schlaf (blinzelt) / _tief (schläft zu Beginn) / _mana / _mana_zu und _glanz / _mana_glanz.
blender -b -P figuren.py -- [rissling|...|mutter:wach|mutter:tief|mutter:mana ...]"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
import kit
V3 = Vector
POSE, SPROSS, MOOD = False, True, "normal"
BOX, PPU = (-11, -9.0, 11, 13.0), 16
MBOX, MPPU = (-34, -2, 34, 46), 16
CY = "#35dfe8"

def glowm(f=1.25, c=CY):
    s = N("mana", .25); s.col(c); s.emit(c, f); return s.m

def smooth(a, b, x):
    t = max(0, min(1, (x - a) / (b - a))); return t * t * (3 - 2 * t)

def skin(P, k=1.0, cheeks=(), second=None):
    """Kartoffelschale: Wolken, Sommersprossen, feines Netz. Attribut m blendet auf die zweite Fläche (Fleisch/Stein)."""
    s = N("schale", .58, .32); X, Y, Z = s.xyz(); h = P["h"]
    c = s.mix(s.mr(Z, -h, h * .55), P["lo"], P["mid"]); c = s.mix(s.mul(s.mr(Z, h * .1, h * 1.1), .8), c, P["hi"])
    n1 = s.noise(.28 / k, 4); c = s.mix(s.mul(s.mr(n1, .45, .72), .45), c, P["hi"]); c = s.mix(s.mul(s.inv(s.mr(n1, .28, .48)), .4), c, P["lo"])
    n2 = s.noise(1.5 / k, 6, None, .68); c = s.mix(s.mul(s.mr(n2, .52, .68), .38), c, P["netz"])
    d = s.voro(.95 / k, co=None); dot = s.inv(s.mr(d, .06, .13)); c = s.mix(s.mul(dot, .75), c, P["punkt"])
    for q in cheeks:
        vm = s.n("VectorMath", operation="DISTANCE"); s.l(s.co, vm.inputs[0]); vm.inputs[1].default_value = q
        c = s.mix(s.mul(s.inv(s.mr(vm.outputs["Value"], .25 * k, 1.75 * k)), .6), c, P["blush"])
    hgt = s.add(s.add(s.mul(n2, .5), s.mul(n1, .6)), s.mul(dot, -.35)); rough = .58
    if second:
        at = s.n("Attribute", attribute_name="m"); m = at.outputs["Fac"]
        if second == "fleisch":
            f = s.mix(s.mr(s.noise(.9, 4), .35, .7), P["fl0"], P["fl1"]); rand = s.mul(s.mr(m, .15, .5), s.inv(s.mr(m, .5, .85)))
            c = s.mix(s.mr(m, .35, .6), c, f); c = s.mix(s.mul(rand, .55), c, P["lo"]); hgt = s.mul(hgt, s.inv(s.mul(s.mr(m, .3, .6), .85)))
        else:
            e = s.voro(.42, "DISTANCE_TO_EDGE"); fug = s.inv(s.mr(e, .015, .075)); g = s.noise(.8, 6, None, .7)
            st = s.mix(s.mr(g, .3, .7), "#34324a", "#6b6a88"); st = s.mix(fug, st, "#191826"); mk = s.mr(m, .4, .56); c = s.mix(mk, c, st)
            glut = s.mul(s.mul(s.inv(s.mr(e, .008, .04)), mk), s.mr(s.noise(.3, 2), .45, .6)); s.emit(CY, s.mul(glut, 1.2))
            hgt = s.add(s.mul(hgt, s.inv(mk)), s.mul(mk, s.add(s.mul(g, .9), s.mul(fug, -1.6))))
    s.col(c); s.bump(hgt, .55, .28 * k); b = s.b.inputs
    b["Subsurface Weight"].default_value = .12; b["Subsurface Radius"].default_value = (1 * k, .45 * k, .2 * k); b["Coat Weight"].default_value = .12; b["Coat Roughness"].default_value = .4
    return s.m

class Body:
    """prof(u) = Breitenfaktor bei Höhe u (-1..1); lean = Biegung; dents = Augen-Dellen; second(p,az,u) -> (m, Einzug)"""
    def __init__(s, R, prof, lean=lambda u: 0, seed=1, lump=.05, dents=(), sec=None, cut=None, at=(0, 0, 0), nu=240, nv=150):
        V, F, M = [], [], []; R = V3(R); s.R = R
        for j in range(nv + 1):
            ph = math.pi * j / nv
            for i in range(nu):
                a = math.tau * i / nu; d = V3((math.sin(ph) * math.cos(a), math.sin(ph) * math.sin(a), math.cos(ph)))
                k = 1 + lump * 1.6 * noise.noise(d * 1.3 + V3((seed * 3.1, 0, seed))) + lump * .7 * noise.noise(d * 3.2 + V3((0, seed * 2.3, 5)))
                for q, w, t in dents:
                    g = (d - V3(q).normalized()).length; k -= t * math.exp(-(g / w) ** 2) - t * .35 * math.exp(-((g - w * 1.5) / (w * .7)) ** 2)
                w = prof(d.z); p = V3((d.x * R.x * w * k + lean(d.z), d.y * R.y * w * k, d.z * R.z * k)); m = 0.0
                if sec:
                    m, e = sec(p, a, d.z); p -= V3((d.x, d.y, d.z)) * e
                if cut:
                    n = V3(cut[0]).normalized(); dd = p.dot(n) - cut[1]
                    if dd > 0: p -= n * dd; m = smooth(0, .3, dd)
                V.append(p + V3(at)); M.append(m)
        for j in range(nv):
            for i in range(nu): q = j * nu + i; r = j * nu + (i + 1) % nu; F.append((q, q + nu, r + nu, r))
        me = bpy.data.meshes.new("k"); me.from_pydata(V, [], F); me.update(); at_ = me.attributes.new("m", "FLOAT", "POINT"); at_.data.foreach_set("value", M)
        s.o = link(me, None); s.b = BVHTree.FromPolygons(V, F); s.at = V3(at)
    def f(s, x, z, off=0):
        h = s.b.ray_cast(V3((x, -200, z)), V3((0, 1, 0))); return h[0] + h[1] * off * (1 if h[1].y < 0 else -1) if h[0] else V3((x, 0, z))
    def r(s, az, z, off=0):
        """az 0 = vorne, + = rechts im Bild"""
        d = V3((math.sin(az), -math.cos(az), 0)); c = V3((s.at.x, s.at.y, z)); h = s.b.ray_cast(c + d * 200, -d)
        if not h[0]: return c
        n = h[1] if h[1].dot(d) > 0 else -h[1]; return h[0] + n * off
    def mat(s, m): s.o.data.materials.append(m)

def patch(B, cx, cz, shape, ma, off=.04, n=40, rings=8):
    """Fläche auf die Haut legen; shape(t) -> (dx,dz)"""
    V = [B.f(cx, cz, off)]; F = []
    for r in range(1, rings + 1):
        for i in range(n): x, z = shape(i / n); V.append(B.f(cx + x * r / rings, cz + z * r / rings, off))
    for i in range(n): F.append((0, 1 + i, 1 + (i + 1) % n))
    for r in range(rings - 1):
        for i in range(n): a = 1 + r * n; F.append((a + i, a + n + i, a + n + (i + 1) % n, a + (i + 1) % n))
    me = bpy.data.meshes.new("pa"); me.from_pydata(V, [], F); me.update(); o = link(me, ma); so = o.modifiers.new("s", "SOLIDIFY"); so.thickness = .06; return o

def grin(w, h): return lambda t: (w * math.cos(t * math.tau), (h if math.sin(t * math.tau) < 0 else .18 * h) * math.sin(t * math.tau))

def eye(B, x, z, r, lidm, cover=.55, tilt=0.0, iris="#6b3f1d", closed=False, low=.0):
    """Glanzauge mit Lid. cover: -1 = offen, 1 = zu; tilt > 0 = außen tiefer"""
    p = B.f(x, z, -.28 * r); s = -1 if x < B.at.x else 1; dk = plain("#2a1712", .5)
    if lidm.name.startswith("st"): dk = plain("#d6d2ee", .5)      # heller Strich auf dunklem Stein
    if MOOD == "zu":
        curve([B.f(x - r * .95, z - .35 * r, .22), B.f(x, z + .75 * r, .26), B.f(x + r * .95, z - .35 * r, .22)], [.15 * r, .22 * r, .15 * r], dk); return
    if MOOD == "au":
        curve([B.f(x + s * r * .9, z + .75 * r, .22), B.f(x - s * r * .6, z, .26), B.f(x + s * r * .9, z - .75 * r, .22)], [.15 * r, .22 * r, .15 * r], dk); return
    if closed:
        curve([B.f(x - r * 1.05, z + .12 * r, .03), B.f(x, z - .5 * r, .05), B.f(x + r * 1.05, z + .12 * r, .03)], [.1 * r, .16 * r, .1 * r], plain("#3a2016", .6)); return
    ball(p, r, plain("#1d1210", .08, .8), (1, .62, 1.16)); s = -1 if x < B.at.x else 1
    q = B.f(x, z, 0); ir = N("iris", .15, .6); ir.col(iris); ir.b.inputs["Coat Weight"].default_value = 1
    ball((p.x, p.y - .36 * r, p.z - .22 * r), .74 * r, ir.m, (1, .36, .95)); ball((p.x, p.y - .46 * r, p.z - .08 * r), .5 * r, plain("#120a0a", .08, .8), (1, .36, 1.1))
    hl = glow("#ffffff", .9); ball((p.x - .3 * r, p.y - .66 * r, p.z + .4 * r), .25 * r, hl, (1, .3, 1.1)); ball((p.x + .34 * r, p.y - .63 * r, p.z - .36 * r), .11 * r, hl, (1, .3, 1))
    def lid(up, cov):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=32, radius=r * 1.13, location=p); o = bpy.context.object; me = o.data
        import bmesh; bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, cov * r), plane_no=(0, 0, -1 if up else 1), clear_outer=True); bm.to_mesh(me); bm.free()
        o.scale = (1.04, .68, 1.16); o.rotation_euler = (0, s * tilt, 0); me.materials.append(lidm)
        for f in me.polygons: f.use_smooth = True
        so = o.modifiers.new("s", "SOLIDIFY"); so.thickness = .12 * r; so.offset = 1
    lid(True, cover)
    if low > -1: lid(False, -low)

def limb(pts, rad, ma, immer=False): return curve(pts, rad, ma, 10) if POSE or immer else None

def foot(p, ma, s=1.0, sx=1):
    if not POSE: return
    for a, l in ((-2.35, 1.5), (-1.57, 1.8), (-.8, 1.5)):
        d = V3((math.cos(a), math.sin(a) * .9, 0)); q = V3(p); limb([q + V3((0, 0, .55 * s)), q + d * l * .55 * s + V3((0, 0, .2 * s)), q + d * l * s + V3((0, 0, -.12 * s))], [.62 * s, .5 * s, .2 * s], ma)

def hand(p, d, ma, s=1.0):
    if not POSE: return
    p = V3(p); d = V3(d).normalized(); side = d.cross(V3((0, 1, 0))).normalized(); ball(p, .62 * s, ma)
    for k in (-1, 0, 1): limb([p, p + (d * .8 + side * k * .55) * s, p + (d * 1.35 + side * k * .5 + V3((0, -.35, 0))) * s], [.38 * s, .32 * s, .16 * s], ma)

def fist(p, ma, s=1.0):
    if not POSE: return
    p = V3(p); ball(p, .85 * s, ma, (1, .9, 1))
    for k in (-.55, 0, .55): limb([p + V3((-.75 * s, -.3 * s, k * s)), p + V3((0, -1.05 * s, k * s)), p + V3((.75 * s, -.35 * s, k * s))], [.26 * s, .3 * s, .22 * s], ma)

def crack(B, az, z, dr, L, seed, w=.2, depth=2, gm=None, dk=None, k=1.0):
    """Manariss auf der Schale: dunkle Kerbe, leuchtender Kern, verzweigt"""
    rnd = random.Random(seed); pts = [(az, z)]; st = .55 * k; a = dr; n = max(3, int(L / st))
    for i in range(n):
        a = dr + rnd.uniform(-.75, .75); R = max(2.0 * k, B.R.x * .9); az += math.cos(a) * st / R; z += math.sin(a) * st; pts.append((az, z))
        if depth and i in (n // 3, 2 * n // 3): crack(B, az, z, dr + rnd.choice((-1, 1)) * rnd.uniform(.7, 1.2), L * .42, rnd.random(), w * .62, depth - 1, gm, dk, k)
    m = len(pts); t = [(1 - i / (m - 1)) ** .7 * min(1, .12 + i * .45) for i in range(m)]
    curve([B.r(*p, -.14 * k) for p in pts], [w * 1.7 * q + .05 * k for q in t], dk); curve([B.r(*p, .06 * k) for p in pts], [w * q + .03 * k for q in t], gm)

def sprout(top, leaves, st="#6f9a3c", lm=None, h=1.9, r=.4):
    top = V3(top); t = top + V3((0, 0, h))
    if not SPROSS: return t
    curve([top - V3((0, 0, .8)), top + V3((-.35, 0, h * .5)), t], [r * 1.25, r * .9, r * .65], plain(st, .5)); lm = lm or leafmat("#3f7d2c", "#8cc94f", "#d6efa0")
    for an, L, W in leaves: leaf(t - V3((0, 0, .1)), math.radians(an), L, W, .35, lm)
    return t

def blossom(c, s=1.0, pc="#fbf6ff", n=5, tilt=0):
    c = V3(c); pm = plain(pc, .6)
    for i in range(n): a = i * math.tau / n + .3; ball(c + V3((math.cos(a) * 1.0, .1, math.sin(a) * 1.0)) * s, .82 * s, pm, (1, .28, .8), (0, -a, 0))
    for i in range(5): a = i * math.tau / 5; ball(c + V3((math.cos(a) * .2, -.35, math.sin(a) * .2)) * s, .28 * s, plain("#ffc22e", .5), (1, 1.5, 1))

def shroom(p, s, cap="#d9553f"):
    x, y, z = p; curve([(x, y, z - .6 * s), (x + .1 * s, y, z + .4 * s), (x, y, z + 1.1 * s)], [.34 * s, .28 * s, .26 * s], plain("#f2e2c4", .6)); ball((x, y, z + 1.15 * s), 1.0 * s, plain(cap, .4), (1.1, 1.1, .62))
    for a, b in ((-.45, .42), (.4, .5), (.05, .2)): ball((x + a * s, y - .8 * s * (1 - abs(a) * .4), z + (1.15 + b * .7) * s), .17 * s, plain("#fff4e0", .5), (1, .6, 1))

def belt(B, z, ma, w=.5, tilt=0, n=48, off=.12, a0=0, a1=math.tau, th=.28):
    pts = [B.r(a0 + (a1 - a0) * i / n, z + tilt * math.sin(a0 + (a1 - a0) * i / n), off) for i in range(n + 1)]; return ribbon(pts, [w] * (n + 1), [(0, 0, 1)] * (n + 1), ma, ma, th)

F = {
 "rissling": dict(h=7, hi="#e2b878", mid="#c08a4e", lo="#7d4d28", netz="#9c6a39", punkt="#6b4022", blush="#d9694f"),
 "goldi": dict(h=6, hi="#ffe69a", mid="#f0bd4c", lo="#b97a26", netz="#d49c3a", punkt="#a8711f", blush="#f27a55", fl0="#fff0b0", fl1="#ffdf80"),
 "wurzelbert": dict(h=6, hi="#cf8a6c", mid="#a2553e", lo="#5f2a22", netz="#813c2e", punkt="#4e221b", blush="#d9584a"),
 "schaelbert": dict(h=7, hi="#a68bd0", mid="#6e4f9e", lo="#3c2860", netz="#573c84", punkt="#2f1e4e", blush="#d96aa6", fl0="#fbeecb", fl1="#f0d795"),
 "basalt": dict(h=7, hi="#cdb594", mid="#a08466", lo="#5f4a3e", netz="#7d6450", punkt="#43332c", blush="#b8604e"),
}

def rissling(P):
    prof = lambda u: 1 - .10 * u + .05 * math.sin(u * 3)
    B = Body((4.9, 4.3, 6.3), prof, lambda u: .55 * u * u, 2, .055, [((-.75, -.35, .5), .16, .07), ((.8, -.4, -.45), .17, .08), ((-.3, .8, .2), .2, .07), ((.4, .7, -.4), .18, .07)])
    ch = [B.f(-2.6, -1.0), B.f(3.1, -1.0)]; B.mat(skin(P, 1, ch)); lm = skin(P); g, dk = glowm(1.25), plain("#4a2814", .8)
    for az, z, d, L, sd, w in ((-.62, 4.6, -1.9, 6.0, 4, .2), (.1, 5.0, -1.1, 2.4, 8, .17), (-.55, -1.6, -1.9, 3.0, 15, .17), (1.0, -2.2, 1.2, 4.6, 5, .19), (2.4, 2.5, -1.5, 6, 6, .22), (-2.3, -1, 1.4, 5, 9, .2), (.25, -3.2, -2.5, 2.6, 12, .14)): crack(B, az, z, d, L, sd, w, 2, g, dk)
    eye(B, -1.45, .75, 1.12, lm, .86, -.16, "#1f8f9c", low=.98); eye(B, 2.05, .75, 1.12, lm, .86, -.16, "#1f8f9c", low=.98)
    br = plain("#5a331a", .7); curve([B.f(-2.6, 2.4, .1), B.f(-1.5, 2.85, .18), B.f(-.5, 2.5, .1)], [.1, .24, .12], br); curve([B.f(1.1, 2.7, .1), B.f(2.1, 3.2, .18), B.f(3.1, 2.7, .1)], [.12, .24, .1], br)
    if MOOD == "au": patch(B, 0.45, -1.9, grin(.6, .75), plain("#4a1a18", .6), .04)
    else: curve([B.f(-.6, -1.55, .03), B.f(.4, -2.1, .03), B.f(1.5, -1.35, .03)], [.1, .17, .09], plain("#4a2112", .7))
    le = leather("#7a4a26"); belt(B, -3.5, le, .42, .25); p = B.r(.95, -3.4, .25); box(p.x - 1.0, p.z - 1.7, p.x + 1.1, p.z + .5, le, p.y - .1, 1.1, .3); box(p.x - 1.1, p.z - .55, p.x + 1.2, p.z + .65, leather("#96602f"), p.y - .35, 1.1, .3); ball((p.x, p.y - 1.0, p.z - .4), .2, metal("#e0b24a"))
    li = bark("#a06c3c")
    for s in (-1, 1): q = V3((s * 2.0 + .2, -.2, -8.5)); limb([(s * 1.7, 0, -5.0), (s * 2.3, -.3, -6.8), q + V3((0, 0, .4))], [.95, .6, .55], li); foot(q, li)
    a = B.r(-1.5, -.4, -.4); hL = V3((-7.3, -1.8, -3.0)); limb([a, (-6.2, -.6, -1.6), hL], [.75, .52, .48], li); hand(hL, (-.35, -.2, -1), li)
    a = B.r(1.5, -.2, -.4); hR = V3((7.0, -2.0, -1.8)); limb([a, (6.4, -.5, -2.2), hR], [.75, .52, .48], li); fist(hR, li)
    if POSE: d = V3((.16, -.05, 1)); w = wood("#8a5a30"); curve([hR - d * 3.6, hR + d * 1, hR + d * 6.4], [.36, .32, .38], w); t = hR + d * 5.7; me = metal("#9fb0bd")
    if POSE: curve([t + V3((-3.6, 0, -1.25)), t + V3((-1.7, 0, .15)), t + V3((0, 0, .5)), t + V3((1.7, 0, .15)), t + V3((3.6, 0, -1.25))], [.06, .46, .66, .46, .06], me); disc(t.x, t.z + .3, .72, metal("#6d7a86"), t.y, 1.5)
    sprout(B.r(0, 6.0) * 0 + V3((.5, -.2, 6.0)), ((28, 3.3, 2.3), (158, 2.7, 1.9)))

def goldi(P):
    B = Body((5.8, 5.0, 5.3), lambda u: 1 - .05 * u + .05 * (1 - u * u), lambda u: 0, 5, .045, [((-.85, -.3, -.2), .16, .06), ((.2, .9, .1), .18, .06)], cut=((.62, -.42, .78), 4.15))
    ch = [B.f(-3.1, -1.1), B.f(3.1, -1.1)]; B.mat(skin(P, 1, ch, "fleisch")); lm = skin(P)
    for x in (-1.85, 1.85): eye(B, x, .35, 1.18, lm, 1.0, .12, "#8a4a14", low=.95)
    br = plain("#a86a1c", .7); curve([B.f(-2.9, 2.15, .12), B.f(-2, 2.6, .18), B.f(-1.0, 2.3, .12)], [.1, .22, .1], br); curve([B.f(1.0, 2.3, .12), B.f(1.9, 2.65, .18), B.f(2.8, 2.2, .12)], [.1, .22, .1], br)
    if MOOD == "au": patch(B, 0, -1.9, grin(.75, .8), plain("#5d1d18", .6), .04)
    else: patch(B, 0, -1.5, grin(1.45, 1.5), plain("#5d1d18", .6), .03); patch(B, 0, -2.45, lambda t: (.8 * math.cos(t * math.tau), .42 * math.sin(t * math.tau)), plain("#f07a6a", .5), .1)
    # Schürze: helles Tuch vorne, Band rundum
    cl = cloth("#e9e2d2"); rd = cloth("#c9493a"); belt(B, -2.95, rd, .3, 0, off=.12); V, Fa = [], []
    for j in range(13):
        for i in range(25): az = (i / 24 * 2 - 1) * (.85 - .28 * (j / 12) ** 2); V.append(B.r(az, -3.0 - j / 12 * 1.75, .2 + .1 * math.sin(i * 1.1) * j / 12))
    for j in range(12):
        for i in range(24): q = j * 25 + i; Fa.append((q, q + 1, q + 26, q + 25))
    me = bpy.data.meshes.new("s"); me.from_pydata(V, [], Fa); o = link(me, cl); so = o.modifiers.new("s", "SOLIDIFY"); so.thickness = .15
    li = bark("#c99642")
    for s in (-1, 1): q = V3((s * 2.3, -.2, -7.2)); limb([(s * 2.0, 0, -4.2), (s * 2.5, -.3, -5.6), q + V3((0, 0, .4))], [1.05, .66, .6], li); foot(q, li)
    a = B.r(-1.5, -.3, -.4); h = V3((-7.6, -1.5, 2.2)); limb([a, (-7.6, -.6, -.9), h], [.78, .56, .5], li); hand(h, (-.35, -.1, 1), li)
    a = B.r(1.5, -.6, -.4); h = V3((7.6, -2.0, -2.0)); limb([a, (7.2, -.4, -1.8), h], [.78, .56, .5], li); fist(h, li)
    if POSE: d = V3((.2, -.05, 1)); w = wood("#a8713c"); curve([h - d * 2.6, h, h + d * 4.6], [.34, .3, .34], w); t = h + d * 5.6; ball(t, 1.45, w, (1, .45, 1.3), (0, .2, 0)); ball(t + V3((0, -.5, 0)), 1.05, wood("#7d4f26"), (1, .25, 1.3), (0, .2, 0))
    lm2 = leafmat("#4a8a30", "#9bd65a", "#e2f6b0"); t = sprout((-1.9, -.3, 4.75), ((165, 2.7, 2.0), (55, 2.2, 1.6)), lm=lm2, h=1.6); SPROSS and blossom(t + V3((.1, -.9, .6)), .95)

def wurzelbert(P):
    B = Body((6.0, 5.0, 5.6), lambda u: 1 - .16 * u + .06 * math.sin(u * 5), lambda u: -.5 * u, 9, .1, [((-.7, -.5, .45), .15, .1), ((.85, -.3, .1), .16, .1), ((.3, .9, .2), .2, .1), ((-.6, .7, -.2), .18, .1), ((.45, -.6, .72), .12, .07)])
    ch = [B.f(-3.4, -.1), B.f(2.9, -.1)]; B.mat(skin(P, 1, ch)); lm = skin(P)
    for x in (-2.0, 1.5): eye(B, x, 1.2, 1.0, lm, .28, .2, "#5a7a2c", low=.72)
    wr = skin({**P, "mid": P["lo"], "hi": P["mid"]})
    for s, x in ((-1, -2.0), (1, 1.5)):
        for q in range(2): curve([B.f(x + s * 1.35, .75 - q * .4, .0), B.f(x + s * 1.9, .55 - q * .55, .03), B.f(x + s * 2.4, .65 - q * .7, 0)], [.05, .1, .04], wr)
    ball(B.f(-.25, .1, .3), .95, lm, (1.15, .9, .85))            # Knollennase
    mo = N("moos", .9, .15); a = mo.noise(1.8, 5); mo.col(mo.mix(mo.mr(a, .35, .65), "#3f6b26", "#8fb84a")); mo.bump(a, .9, .5); mo.b.inputs["Sheen Weight"].default_value = .6; mo = mo.m
    rnd = random.Random(3)
    for x0 in (-2.0, 1.5):                                        # buschige Moosbrauen
        for i in range(6): x = x0 - 1.15 + i * .46; ball(B.f(x, 2.55 + .3 * math.sin(i / 5 * math.pi), .18), .42 + .1 * rnd.random(), mo, (1.2, .9, .85))
    for i in range(46):                                           # Moosmütze
        az = rnd.uniform(0, math.tau); z = 5.75 - 1.6 * rnd.random() ** 1.4; p = B.r(az, min(z, 5.2), 0); ball((p.x, p.y, max(p.z, z - .3)), rnd.uniform(.75, 1.25), mo, (1.2, 1.2, .6))
    for x, y in ((-1.3, 0), (.6, .2), (-.4, -1.4), (1.5, -1.0), (-2.3, -.8)): ball((x, y, 5.15), 1.5, mo, (1.2, 1.2, .55))
    bm = [bark("#b98a58"), bark("#9a6c40"), bark("#d0a874")]
    for i in range(30):                                           # Wurzelbart
        u = i / 29 * 2 - 1; x = -.25 + u * 3.5; z = -.95 - .35 * (1 - abs(u)) + .45 * abs(u); p = B.f(x, z, .05); L = (4.6 - 2.3 * abs(u) ** 1.5) * rnd.uniform(.8, 1.1); w = rnd.uniform(-.5, .5)
        curve([p, p + V3((u * .35 + w * .4, -.75 - .4 * (1 - abs(u)), -L * .35)), p + V3((-u * .3 + w, -.7, -L * .72)), p + V3((-u * .9 + w * 1.6, -.1, -L))], [.2, .32, .2, .04], bm[i % 3])
    for s in (-1, 1):                                             # Schnurrbart
        for q in range(3): p = B.f(-.25 + s * .25, -.75, .2); curve([p, p + V3((s * 1.2, -.45, -.5 + q * .22)), p + V3((s * 2.3, -.1, -.1 + q * .3)), p + V3((s * 2.8, .3, .6 + q * .3))], [.28, .34, .2, .04], bm[q])
    li = bark("#80482f")
    for s in (-1, 1):
        q = V3((s * 2.6, -.2, -7.5)); limb([(s * 2.3, 0, -4.2), (s * 3.1, -.3, -5.9), q + V3((0, 0, .4))], [1.15, .72, .66], li); foot(q, li, 1.1)
    a = B.r(-1.5, -.6, -.4); h = V3((-8.0, -2.0, -2.6)); limb([a, (-7.8, -.4, -1.0), h], [.85, .62, .55], li); hand(h, (-.1, -.3, -1), li, 1.05)
    a = B.r(1.5, -.6, -.4); h = V3((7.9, -2.0, -.6)); limb([a, (7.3, -.4, -2.1), h], [.85, .62, .55], li); fist(h, li, 1.05)
    if POSE: w = bark("#6b4a2c"); d = V3((.02, 0, 1)); b = V3((h.x - .1, h.y, -7.6)); curve([b, b + V3((.5, 0, 3)), h, h + V3((-.3, 0, 3)), h + V3((.5, 0, 5.2))], [.3, .42, .4, .46, .5], w)
    if POSE: top = h + V3((.5, 0, 5.2)); curve([top, top + V3((1.5, 0, 1.0)), top + V3((1.4, 0, 2.8)), top + V3((-.2, 0, 3.0)), top + V3((-.6, 0, 1.9))], [.5, .42, .34, .26, .1], w); ball(top + V3((.45, 0, 1.75)), .62, glowm(.9)); leaf(top + V3((.2, -.2, .2)), 2.7, 1.8, 1.3, .2, leafmat())
    shroom((1.6, -1.6, 5.6), 1.25); shroom((3.0, -1.2, 4.75), .8); shroom((-3.0, -1.0, 5.0), .7, "#c98a3c"); sprout((-.9, .2, 5.6), ((40, 2.3, 1.6), (145, 2.3, 1.6)), h=1.5)

def schaelbert(P):
    def sec(p, a, u):
        """Schälspirale: ab der Mitte rundherum abgezogen"""
        az = (math.atan2(p.x, -p.y)) / math.tau; t = (p.z + 1.4 + az * 2.7) / 2.7; fr = t - math.floor(t); turn = math.floor(t)
        if turn not in (-1, -2): return 0.0, 0.0
        m = smooth(.13, .2, fr) * (1 - smooth(.8, .87, fr)); m *= smooth(-5.9, -5.0, p.z); return m, .3 * m
    B = Body((4.0, 3.7, 6.7), lambda u: 1 - .05 * u + .07 * math.cos(u * 3), lambda u: .9 * u * u - .3, 4, .045, [((.7, -.5, .25), .13, .05), ((-.2, .9, .4), .2, .06)], sec=sec, nu=420, nv=320)
    ch = [B.f(-2.1, -.05), B.f(2.6, -.05)]; B.mat(skin(P, 1, ch, "fleisch")); lm = skin(P)
    eye(B, -1.15, 1.6, 1.02, lm, .62, -.24, "#b5872a", low=.95); eye(B, 1.85, 1.6, 1.02, lm, .95, -.05, "#b5872a", low=.97)
    br = plain("#2c1b48", .7); curve([B.f(-2.2, 3.1, .12), B.f(-1.2, 3.1, .18), B.f(-.3, 2.75, .12)], [.1, .24, .12], br); curve([B.f(1.0, 3.2, .12), B.f(2.0, 3.65, .18), B.f(2.9, 3.2, .1)], [.12, .24, .1], br)
    if MOOD == "au": patch(B, 0.5, -0.6, grin(.6, .75), plain("#4a1a18", .6), .04)
    else: curve([B.f(-.4, -.25, .03), B.f(.5, -.6, .03), B.f(1.45, .1, .03)], [.08, .16, .1], plain("#25123c", .7))
    # Brille auf der Stirn
    le = leather("#6a4020"); belt(B, 4.35, le, .45, -.25, off=.15); ri = metal("#d9a23c"); ri2 = metal("#8f6426"); gl = N("glas", .05, .8); gl.col("#7fe3e2"); gl.emit("#2bb4bd", .35); gl.b.inputs["Coat Weight"].default_value = 1
    for x in (-.75, 2.05):
        p = B.f(x, 4.5); disc(p.x, p.z, 1.38, ri, p.y - .35, 1.5, .25); disc(p.x, p.z, 1.12, ri2, p.y - 1.0, .5, .12); ball((p.x, p.y - 1.15, p.z), .98, gl.m, (1, .35, 1)); ball((p.x - .35, p.y - 1.5, p.z + .35), .22, glow("#ffffff", .9), (1.6, .3, .7), (0, .7, 0))
        for i in range(6): a = i * math.tau / 6; ball((p.x + 1.24 * math.cos(a), p.y - 1.15, p.z + 1.24 * math.sin(a)), .11, ri2)
    # Schale hängt als Band vom Körper und weht nach hinten
    pk = N("sch", .55); pk.col(P["mid"]); fl = plain("#f5e2ae", .6); p0 = B.r(2.2, -4.2, .1); pts = []
    for i in range(26): t = i / 25; a = t * 8.5; pts.append(V3((p0.x + .3 + t * 4.6 + math.sin(a) * .85 * (1 - t * .25) , p0.y + .3 + math.cos(a) * .85, p0.z + .4 - t * 1.5 - .5 * math.sin(a) * .2 + 1.1 * t * t)))
    ribbon(pts, [.8 - .5 * (i / 25) ** 2 for i in range(26)], [(0.15, 0, 1)] * 26, pk.m, fl, .18)
    belt(B, -2.55 + 5.0 * 0, le, .34, .12, off=.14); p = B.f(0.1, -2.5, .2); disc(p.x, p.z, .62, ri, p.y - .1, .5, .15)
    p = B.r(-.95, -2.6, .3); box(p.x - .8, p.z - 1.5, p.x + .8, p.z + .35, le, p.y - .2, 1.0, .25); curve([(p.x - .2, p.y - .2, p.z), (p.x - .3, p.y - .2, p.z + 1.4)], .2, metal("#a9b6c0")); curve([(p.x + .3, p.y - .2, p.z), (p.x + .45, p.y - .2, p.z + 1.2)], .24, plain("#c9493a"))
    li = bark("#5f4588")
    for s in (-1, 1): q = V3((s * 1.8 + .1, -.2, -9.1)); limb([(s * 1.3, 0, -5.6), (s * 2.1, -.5, -7.2), q + V3((0, 0, .4))], [.85, .5, .48], li); foot(q, li, .95)
    a = B.r(-1.5, -.8, -.4); h = V3((-5.6, -2.4, -1.4)); limb([a, (-6.4, -.4, -2.9), h], [.65, .46, .44], li); fist(h, li, .9)
    if POSE: d = V3((-.3, -.05, 1)); me = metal("#b4c2cc"); curve([h - d * 2.4, h, h + d * 3.0], [.4, .34, .42], me); t = h + d * 3.4
    if POSE: poly([(t.x - 1.35, t.z + 2.2), (t.x - 1.6, t.z + .5), (t.x - .9, t.z - .7), (t.x + .4, t.z - .75), (t.x + 1.0, t.z + .3), (t.x + .75, t.z + 1.9), (t.x + .05, t.z + 2.0), (t.x + .1, t.z + .8), (t.x - .6, t.z + .55), (t.x - .75, t.z + 2.2)], me, t.y, .9, .18)
    a = B.r(1.5, -.8, -.4); h = V3((6.0, -2.0, -2.2)); limb([a, (5.6, -.4, -.9), h], [.65, .46, .44], li); hand(h, (.5, -.3, -.7), li, .9)
    sprout((.7, 0, 6.3), ((62, 3.0, 1.7), (128, 1.7, 1.1)), h=1.4, r=.34)

def basalt(P):
    def sec(p, a, u):
        g = p.x * .9 + p.z * .42 + 2.0 * noise.noise(p * .35 + V3((4, 1, 2))) + .5 * noise.noise(p * 1.4); m = smooth(1.7, 2.3, g); return m, -.32 * m
    B = Body((6.5, 5.4, 6.4), lambda u: 1 + .07 * u - .05 * u * u, lambda u: 0, 7, .075, [((-.85, -.3, -.1), .17, .08), ((-.4, .8, .3), .2, .08)], sec=sec, nu=360, nv=240)
    ch = [B.f(-3.4, -.7)]; B.mat(skin(P, 1, ch, "stein")); lm = skin(P); sk = N("st", .8, .25); g = sk.noise(1.2, 6, None, .7); sk.col(sk.mix(sk.mr(g, .3, .7), "#34324a", "#77769a")); sk.bump(g, .6, .3); sk = sk.m
    eye(B, -2.15, .75, 1.02, lm, .4, -.1, "#2a98a3", low=.9); eye(B, 1.75, .75, 1.02, sk, .4, -.1, "#2a98a3", low=.9)
    curve([B.f(-3.7, 2.0, .1), B.f(-2.2, 2.25, .35), B.f(-.7, 1.75, .2)], [.3, .62, .35], lm); curve([B.f(.4, 1.75, .2), B.f(1.8, 2.25, .35), B.f(3.3, 2.1, .1)], [.35, .68, .3], sk)
    if MOOD == "au": patch(B, -0.2, -2.0, grin(.6, .75), plain("#4a1a18", .6), .04)
    else: curve([B.f(-1.5, -1.9, .03), B.f(-.2, -2.05, .04), B.f(1.2, -1.75, .03)], [.1, .18, .1], plain("#231a1c", .7))
    def col6(p, d, L, r):
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=r, depth=L, location=V3(p) + V3(d).normalized() * L * .3); o = bpy.context.object; o.rotation_euler = V3(d).to_track_quat("Z", "Y").to_euler(); o.data.materials.append(sk); _b = o.modifiers.new("b", "BEVEL"); _b.width = .16; _b.segments = 3
    for az, z, L, r in ((1.35, 3.9, 4.6, 1.15), (1.9, 3.3, 3.8, 1.05), (.95, 4.6, 3.6, .95), (1.5, 2.2, 3.0, .95), (2.5, 4.0, 4.2, 1.1), (1.75, 5.0, 4.4, 1.0), (2.9, 2.6, 3.0, 1.0), (.7, 5.5, 2.6, .8)): col6(B.r(az, z, -.6), (math.sin(az) * .75, -math.cos(az) * .35, .95), L, r)
    cm = N("kr", .12, .7); X, Y, Z = cm.xyz(); cm.col("#8ff0f4"); cm.emit(CY, .75); cm.b.inputs["Coat Weight"].default_value = 1; cm = cm.m
    for p, L, r, an in ((B.r(.75, 4.7, -.3), 3.2, .6, .25), (B.r(1.65, 4.2, -.2), 3.9, .66, .75), (B.r(1.15, 1.6, -.3), 2.2, .45, 1.15), (B.r(2.3, 5.0, -.3), 4.4, .7, .4), (B.r(-2.7, 4.6, -.3), 2.2, .5, -.3), (B.r(1.0, -3.4, -.2), 1.6, .4, 1.9)): prism(p.x, p.z, L, r, an, cm, p.y)
    li = bark("#836a54")
    for s, m in ((-1, li), (1, sk)): q = V3((s * 2.9, -.2, -8.3)); limb([(s * 2.5, 0, -4.8), (s * 3.1, -.2, -6.4), q + V3((0, 0, .5))], [1.5, 1.05, 1.0], m); foot(q, m, 1.45)
    a = B.r(-1.5, .0, -.4); h = V3((-8.6, -1.8, -3.4)); limb([a, (-8.4, -.5, -1.0), h], [1.1, .82, .8], li); fist(h, li, 1.35)
    a = B.r(1.5, .4, -.4); h = V3((9.2, -1.9, -3.2)); limb([a, (9.2, -.5, -.6), h], [1.3, 1.1, 1.05], sk)
    if POSE: ball(h, 1.9, sk, (1.05, .95, 1.0))                                       # Steinfaust
    for k in (-.95, 0, .95) if POSE else (): rock(h.x + k, h.z - .55, .78, sk, h.y - 1.45, k + 3, rough=.25)
    if POSE: crk = glowm(1.1); curve([h + V3((-1.2, -1.45, 1.1)), h + V3((-.2, -1.9, .7)), h + V3((.5, -1.75, 1.0)), h + V3((1.4, -1.2, .6))], [.05, .13, .11, .04], crk)
    sprout((-1.9, -.2, 6.0), ((35, 2.6, 1.9), (150, 2.8, 2.0)), st="#4d8a5c", lm=leafmat("#2f7a5c", "#74c79a", "#d2f5e0"), h=1.7)

def mutter(state, zu=False):
    P = dict(h=19, hi="#f3cd80", mid="#d29a4a", lo="#7c4b22", netz="#a97232", punkt="#80501f", blush="#e07a52"); at = V3((0, 0, 17))
    awake = state != "schlaf"; rnd = random.Random(11); K = 3.0
    bumps = [((-.95, -.1, -.35), .42, -.20), ((.95, -.15, -.25), .46, -.22), ((.45, -.1, .95), .4, -.10), ((-.5, .1, .85), .38, -.08)]
    dents = bumps + [((-.8, -.5, .35), .1, .05), ((.75, -.6, .35), .1, .05), ((.35, -.85, -.6), .1, .04), ((-.45, -.8, -.62), .11, .045), ((.97, -.4, -.05), .09, .05), ((.1, -.8, .75), .08, .04)]
    B = Body((22, 14, 17.5), lambda u: 1 - .13 * u + .05 * math.cos(u * 2.5), lambda u: .8 * u * u, 3, .06, dents, at=at, nu=420, nv=260)
    ex, ez = 6.3, 19.0; ch = [B.f(-12, 14.6), B.f(12.4, 14.6)]; sh = skin(P, K, [c for c in ch]); B.mat(sh); lm = skin(P, K)
    for s in (-1, 1): eye(B, s * ex, ez, 3.5, lm, .5 if state == "wach" else .75, .16, "#1f97a4" if state == "mana" else "#8a5220", closed=not awake or zu, low=.88)
    wr = plain("#8d5a28", .8)
    for s in (-1, 1):
        for q in range(3 if awake else 2): x = s * ex; curve([B.f(x + s * 4.4, ez - .8 - q * 1.1, .02), B.f(x + s * 6.0, ez - 1.0 - q * 1.6, .06), B.f(x + s * 7.6, ez - .4 - q * 2.1, .02)], [.08, .24, .06], wr)
        curve([B.f(s * 3.0, ez + 5.3, .15), B.f(s * 6.6, ez + 6.5, .4), B.f(s * 10.2, ez + 4.6, .15)], [.3, .85, .25], bark("#8a5a2c"))
    ball(B.f(0, 15.2, .35), 1.9, lm, (1.2, .8, .85)); dl = plain("#5c2c16", .7); curve([B.f(-4.6, 12.4, .1), B.f(-2.5, 10.9, .1), B.f(0, 10.5, .1), B.f(2.5, 10.9, .1), B.f(4.6, 12.4, .1)], [.2, .42, .5, .42, .2], dl)
    curve([B.f(-1.6, 9.0, 0), B.f(0, 8.6, .05), B.f(1.6, 9.0, 0)], [.08, .22, .08], wr)
    # Mana-Adern: schlafend nur Andeutung, wach am Rand, erwacht überall
    g = glowm({"schlaf": .35, "wach": .95, "mana": 1.4}[state], "#2a9aa2" if state == "schlaf" else CY); dk = plain("#5a3216", .85)
    cr = [(-1.0, 27, -2.0, 13, 21, .5), (1.05, 26, -1.2, 13, 22, .5), (2.5, 24, -1.6, 18, 30, .6), (-2.5, 22, -1.5, 17, 31, .6)]
    if state != "schlaf": cr += [(-.95, 8.5, 1.9, 8, 24, .42), (.95, 7.5, .9, 8, 25, .42)]
    if state == "mana": cr += [(0, 31.5, -1.57, 6, 41, .5), (-.6, 6, -.3, 9, 42, .46), (-1.35, 18, -1.2, 9, 44, .45), (1.4, 19, -1.8, 9, 45, .45)]
    for az, z, d, L, sd, w in cr: crack(B, az, z, d, L, sd, w, 2, g, dk, K * .75)
    # Boden: Erdhügel mit Gras, aus dem sie herausragt
    er = N("erde", .95, .1); a = er.noise(.5, 6, None, .7); er.col(er.mix(er.mr(a, .3, .7), "#4b2a17", "#8a5530")); er.bump(a, .9, 1.0); er = er.m
    rock(0, -4, 1, er, 1, 5, (31, 19, 7), .1, 5)
    gr = [plain(c, .6) for c in ("#3f7d2c", "#5f9f38", "#86bd4a")]
    def grass(p, h, n=5):
        for _ in range(n): q = V3(p) + V3((rnd.uniform(-.7, .7), rnd.uniform(-.6, .6), -.3)); b = rnd.uniform(-1, 1); curve([q, q + V3((b * .3, 0, h * .6)), q + V3((b * .9, -.1, h * rnd.uniform(.8, 1.2)))], [.2, .15, .02], rnd.choice(gr), 4)
    for i in range(80):
        a = rnd.uniform(math.pi, math.tau); r = rnd.uniform(.8, 1.0); x, y = 30 * r * math.cos(a), 1 + 16.5 * r * math.sin(a); z = -4 + 6.8 * math.sqrt(max(0, 1 - (x / 31.5) ** 2 - ((y - 1) / 19) ** 2)); grass((x, y, z), rnd.uniform(1.3, 2.4), 4)
    # große Wurzeln, die aus der Schale in den Boden greifen
    wu = bark("#9a6636"); wu2 = bark("#7d4e29")
    for az, z, ex_, ey, r, sd in ((-1.05, 7, -26, -9, 2.1, 1), (1.05, 6.5, 26.5, -8, 2.2, 2), (-.62, 4.5, -17, -15, 1.5, 3), (.6, 4.2, 16.5, -15.5, 1.5, 4), (-1.75, 8, -27, 8, 1.9, 5), (1.8, 8, 27, 9, 1.9, 6), (2.6, 7, 14, 16, 1.7, 7), (-2.7, 7, -13, 16, 1.7, 8)):
        p = B.r(az, z, -1.2); e = V3((ex_, ey, -1.5)); mi = (p + e) / 2; o = V3((math.sin(az), -math.cos(az), 0)); limb([p, p + o * 3.2 + V3((0, 0, 1.0)), mi + o * 1.8 + V3((0, 0, 1.6)), e + V3((0, 0, 2)), e], [r * 1.25, r, r * .75, r * .5, r * .25], wu if sd % 2 else wu2, True)
        q = mi + o * 1.4 + V3((0, 0, .9)); limb([q, q + V3((math.sin(sd * 2) * 2.5, -2.2, .4)), q + V3((math.sin(sd * 2) * 4.5, -3.4, -3.5))], [r * .5, r * .36, r * .12], wu2, True)
    # Knöllchen an den Wurzeln
    kp = {**P, "h": 2.2}
    for x, y, z, r, c in ((-22.5, -12.5, 2.6, 2.4, 0), (22.0, -13.5, 2.4, 2.1, 1), (25.0, -10.5, 2.0, 1.6, 0), (-18.6, -15.5, 1.6, 1.5, 1)):
        Q = Body((r * 1.12, r, r), lambda u: 1 - .08 * u, lambda u: 0, x, .07, at=(x, y, z), nu=64, nv=40); Q.mat(skin(F["goldi"] if c else F["rissling"], .8)); d = plain("#3a2016", .6)
        for s in (-1, 1): curve([Q.f(x + s * r * .36 - r * .17, z + .05 * r, .03), Q.f(x + s * r * .36, z - .12 * r, .04), Q.f(x + s * r * .36 + r * .17, z + .05 * r, .03)], [.04 * r, .07 * r, .04 * r], d)
        curve([Q.f(x - r * .14, z - .36 * r, .03), Q.f(x, z - .46 * r, .03), Q.f(x + r * .14, z - .36 * r, .03)], .045 * r, d); sprout((x, y, z + r * .95), ((30, r * .7, r * .5), (150, r * .6, r * .45)), h=r * .35, r=.16 * r)
    # Garten auf dem Kopf
    mo = N("moos", .95, .1); a = mo.noise(.7, 6, None, .7); mo.col(mo.mix(mo.mr(a, .3, .7), "#37611f", "#86b344")); mo.bump(a, 1, .9); mo = mo.m
    def top(x, y): h = B.b.ray_cast(V3((x, y, 200)), V3((0, 0, -1))); return h[0]
    for i in range(70):
        a = rnd.uniform(0, math.tau); r = math.sqrt(rnd.random()); x, y = 1 + 11.5 * r * math.cos(a), 7.5 * r * math.sin(a); p = top(x, y); ball(p, rnd.uniform(1.5, 2.6), mo, (1.3, 1.2, .5 + .15 * rnd.random()))
    for x, y, L in ((-9.5, -5.5, 3), (-7, -6.6, 4.5), (9.5, -5.8, 4), (12, -4, 3), (-12, -3, 3)):   # Moosfransen nach vorn
        p = top(x, y); ball(p + V3((0, -.6, -.9)), 1.6, mo, (1, .7, 1.25))
    for i in range(34): a = rnd.uniform(0, math.tau); r = math.sqrt(rnd.random()); p = top(1 + 11 * r * math.cos(a), 6.5 * r * math.sin(a)); grass(p + V3((0, 0, .9)), rnd.uniform(1.6, 3.2), 4)
    lt = leafmat("#2f7a70", "#7fe0c8", "#dffff4", .5) if state == "mana" else leafmat("#3c7a2a", "#8fcc50", "#dcf2a8")
    H = {"schlaf": 5, "wach": 7.5, "mana": 10}[state]; b = top(.5, -.5); st = plain("#5f8a38", .5); t = b + V3((.3, -.3, H)); 0 and curve([b - V3((0, 0, 1)), b + V3((-1.1, 0, H * .5)), t], [1.5, 1.05, .75], st)
    lv = {"schlaf": ((30, 7, 4.6), (152, 6, 4)), "wach": ((24, 9.5, 5.8), (158, 8.5, 5.4), (82, 6, 3.8)), "mana": ((16, 12, 6.6), (164, 11, 6.2), (58, 9.5, 5.2), (122, 9, 5))}[state]
    for an, L, W in (): leaf(t - V3((0, 0, .2)), math.radians(an), L, W, 1.2, lt)
    for x, y, h, c in ((-8.5, -3, 2.6, "#fbf6ff"), (8.5, -3.5, 3.2, "#e9d4ff"), (-4.8, -4.5, 2.0, "#fbf6ff"), (11, -1.5, 2.2, "#fbf6ff")) if awake else ((8.5, -3.5, 2.6, "#fbf6ff"),):
        p = top(x, y); curve([p, p + V3((.3, -.3, h)), p + V3((0, -.6, h + 1.6))], [.3, .24, .2], st); blossom(p + V3((0, -1.0, h + 2.0)), 1.25, c); leaf(p + V3((.1, -.4, h * .6)), .5, 2.6, 1.7, .3, lt)
    p = top(5.2, -4.4); shroom((p.x, p.y, p.z + .7), 1.7); p = top(7.2, -5); shroom((p.x, p.y, p.z + .5), 1.05); p = top(-11.3, -2.4); shroom((p.x, p.y, p.z + .6), 1.4, "#c98a3c")
    if state == "mana":
        cm = N("kr", .12, .7); cm.col("#8ff0f4"); cm.emit(CY, .85); cm.b.inputs["Coat Weight"].default_value = 1; cm = cm.m
        for az, z, L, r, an in ((-1.25, 25, 6.5, 1.15, -.7), (-1.5, 22, 4.6, .9, -1.05), (1.25, 25.5, 7, 1.2, .7), (1.55, 22.5, 4.8, .9, 1.05), (-1.0, 27, 4, .8, -.4), (1.0, 27.5, 4.4, .8, .4)): p = B.r(az, z, -.6); prism(p.x, p.z, L, r, an, cm, p.y)
        for x, y, L, an in ((-25, -11, 5, -.35), (-27, -9.5, 3.5, -.7), (27.5, -8, 5, .5), (12, -16, 3, .2)): prism(x, 0, L, .9, an, cm, y)


def glanz(box, ppu, name):
    """nur das Mana, weiß (Farbe gibt das Spiel); Glanzlichter der Augen aus"""
    for m in bpy.data.materials:
        if m.name.startswith("glow"): m.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 0
    dark_world(); g = shot(*box, ppu, 12); L = np.clip(g[..., :3].max(-1) * 1.3, 0, 1) ** 1.6 * (g[..., 3] > .5); out = np.ones_like(g); out[..., 3] = L; save(out, name)

def figur(key):
    global SPROSS, MOOD
    for SPROSS in (True, False):
        for MOOD in os.environ.get("MOODS", "normal zu au").split():   # MOODS="zu au" rendert nur diese
            reset(); globals()[key](F[key]); lights(22, (0, 2.0)); kit.sc.world.node_tree.nodes["Background"].inputs[1].default_value = .55
            save(outline(grade(shot(*BOX, PPU, 28), 1.06, 1.06, 1.0), 3.4, dark=.3), "figur_%s_%s%s" % (key, "" if SPROSS else "knolle_", MOOD))
            if SPROSS and MOOD == "normal": glanz(BOX, PPU, "figur_%s_glanz" % key)

def mutterbild(state):
    n = {"wach": ("wach", "schlaf", "glanz"), "tief": ("tief", None, None), "mana": ("mana", "mana_zu", "mana_glanz")}[state]
    for zu in (False, True) if n[1] else (False,):
        reset(); mutter("schlaf" if state == "tief" else state, zu); lights(62, (0, 20)); kit.sc.world.node_tree.nodes["Background"].inputs[1].default_value = .55
        save(outline(grade(shot(*MBOX, MPPU, 28), 1.06, 1.06, 1.0), 5, dark=.3), "bau_mutter_" + n[1 if zu else 0])
        if not zu and n[2]: glanz(MBOX, MPPU, "bau_mutter_" + n[2])

if __name__ == "__main__":
    for k in (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []) or list(F) + ["mutter:wach", "mutter:tief", "mutter:mana"]:
        mutterbild(k.split(":")[1]) if ":" in k else figur(k)
