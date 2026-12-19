"""Gegner, Waffen, Spitzhacken und Rohstoff-Bilder.
blender -b -P dinge.py -- [name ...]"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
import kit
from maschinen import W1, W2, W3, IRON, DARK, BRASS, COPPER, hplanks, rivet, band, aufzug, eimer, wheel

# ---------------------------------------------------------------- Gegner (Körper rund um 0/0, Radius 8, Blick nach rechts)

def blobmesh(R, seed, amp=.07, ribs=0, ribd=.0):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=6, radius=1); o = bpy.context.object
    for v in o.data.vertices:
        d = v.co.normalized(); az = math.atan2(d.y, d.x); r = 1 + amp * noise.noise(d * 1.6 + Vector((seed, 2, 3))) + amp * .5 * noise.noise(d * 4 + Vector((1, seed, 0)))
        if ribs: r -= ribd * abs(math.sin(az * ribs / 2 + .5)) ** 8 * (1 - abs(d.z) ** 4) + .16 * math.exp(-((1 - d.z) / .12) ** 2)
        v.co = Vector((d.x * R[0] * r, d.y * R[1] * r, d.z * R[2] * r))
    for f in o.data.polygons: f.use_smooth = True
    bvh = BVHTree.FromPolygons([v.co.copy() for v in o.data.vertices], [tuple(p.vertices) for p in o.data.polygons])
    def sf(x, z, off=0):
        q = bvh.ray_cast(Vector((x, -40, z)), Vector((0, 1, 0))); return (q[0] + q[1] * off) if q[0] else Vector((x, 0, z))
    return o, sf

def eyes(sf, x0, dx, z, r, white, pupil, brow, ang, gl=None):
    for sx in (-1, 1):
        x = x0 + sx * dx; p = sf(x, z); y = p.y + r * .3; ball((x, y, z), r, white, (1, .7, 1)); fy = y - r * .7
        ball((x + r * .28, fy + .1, z - r * .05), r * .5, pupil, (1, .35, 1.1)); ball((x + r * .12, fy - r * .18, z + r * .22), r * .16, glow("#ffffff", .9))
        curve([(x - r * 1.15, fy, z + r * (.95 + ang * -sx)), (x, fy - r * .2, z + r * 1.12), (x + r * 1.15, fy, z + r * (.95 + ang * sx))], [r * .16, r * .34, r * .16], brow)

def egg_mesh(R, ribs=0, ribd=0.0):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=72, ring_count=44, radius=1); o = bpy.context.object
    for v in o.data.vertices:
        d = v.co.normalized(); az = math.atan2(d.y, d.x); r = 1.0
        if ribs: r -= ribd * abs(math.sin(az * ribs / 2 + .5)) ** 6 * (1 - abs(d.z) ** 4) + .1 * math.exp(-((1 - d.z) / .14) ** 2)
        v.co = Vector((d.x * R[0] * r, d.y * R[1] * r, d.z * R[2] * r))
    for f in o.data.polygons: f.use_smooth = True
    bvh = BVHTree.FromPolygons([v.co.copy() for v in o.data.vertices], [tuple(p.vertices) for p in o.data.polygons])
    def sf(x, z, off=0):
        q = bvh.ray_cast(Vector((x, -40, z)), Vector((0, 1, 0))); return (q[0] + q[1] * off) if q[0] else Vector((x, 0, z))
    return o, sf


def cute_eyes(sf, x0, gap, z, er, eye, brow=None, tilt=.45, blush=None, lid=None):
    """große Glanzaugen; brow = Farbe der Brauen (grimmig nach innen geneigt), lid = Farbe für halb geschlossene Lider"""
    hl = plain("#ffffff", .15, .2)
    for sx in (-1, 1):
        x = x0 + sx * gap; p = sf(x, z)
        ball((p.x, p.y + .25, p.z), er, eye, (1, .42, 1.25))
        ball((p.x - .3 * er, p.y - .22, p.z + .45 * er), .36 * er, hl, (1, .3, 1)); ball((p.x + .32 * er, p.y - .2, p.z - .45 * er), .16 * er, hl, (1, .3, 1))
        if lid: ball((p.x, p.y + .05, p.z + er * .55), er * 1.08, plain(lid, .5), (1.05, .45, .62))
        if brow:
            q = sf(x, z + er * 1.55)
            curve([(q.x - sx * er * .85, q.y - .15, q.z - tilt * er * .7), (q.x + sx * er * .8, q.y - .15, q.z + tilt * er * .5)], [er * .27, er * .22], plain(brow, .5))
        if blush: ball(sf(x + sx * er * 1.25, z - er * 1.2, -.15), er * .62, plain(blush, .7, .2), (1.15, .22, .7))


def tomate(kind):
    c, hi, dk, R, ribs = {"kirschtomate": ("#ff4a3c", "#ff9a7a", "#c8261f", (7.2, 6.8, 7.0), 0), "tomate": ("#f2402f", "#ff8a6a", "#b8221c", (7.8, 7.0, 7.0), 6),
                          "fleischtomate": ("#e2352c", "#ff7a5e", "#a01c1c", (8.2, 7.4, 7.0), 8)}[kind]
    s = N("tomate", .25, .6); X, Y, Z = s.xyz(); k = s.mix(s.mr(Z, -6, 5), dk, c); k = s.mix(s.mr(Z, 2, 7), k, hi)
    s.col(k); s.b.inputs["Coat Weight"].default_value = .7; s.b.inputs["Coat Roughness"].default_value = .15
    o, sf = egg_mesh(R, ribs, .06); o.data.materials.append(s.m)
    g = N("kelch", .45); g.col("#56b84a"); g.b.inputs["Coat Weight"].default_value = .3; g = g.m
    for i in range(5):
        a = i * math.tau / 5 + .3; d = Vector((math.cos(a), math.sin(a), 0)); ball(Vector((0, 0, R[2] - .4)) + d * 1.7, 1.35, g, (1.7, .95, .35), (0, 0, a))
    curve([(0, 0, R[2] - .6), (.2, 0, R[2] + .9), (1.1, 0, R[2] + 1.8)], [.55, .45, .5], g)
    eye = plain("#2a1216", .12, .7); line = plain("#5a1018", .5)
    cute_eyes(sf, 1.4, 2.0, .5, 1.15 if kind != "fleischtomate" else 1.25, eye, "#5a1018", .5 if kind != "kirschtomate" else .3, "#ff8f8f")
    if kind == "kirschtomate":      # freches Grinsen mit einem Zähnchen
        curve([sf(x, z, .04) for x, z in ((.3, -1.5), (1.4, -2.2), (2.6, -1.4))], [.13, .18, .13], line)
        p = sf(1.7, -2.15, -.02); poly([(p.x - .35, p.z), (p.x + .35, p.z), (p.x, p.z - .6)], plain("#ffffff", .4), p.y - .1, .3, .12)
    elif kind == "tomate":          # Schmollmund
        curve([sf(x, z, .04) for x, z in ((.7, -2.3), (1.4, -1.9), (2.1, -2.3))], [.13, .17, .13], line)
    else:                           # Brummer mit Pflaster und zwei runden Hauern
        curve([sf(x, z, .04) for x, z in ((.2, -2.0), (1.4, -2.6), (2.6, -2.0))], [.15, .2, .15], line)
        for x in (.6, 2.2): p = sf(x, -2.35, -.05); ball((p.x, p.y, p.z - .3), .42, plain("#fffaf0", .35), (.8, .5, 1.1))
        p = sf(-3.4, 3.2, -.05); box(p.x - 1.4, p.z - .5, p.x + 1.4, p.z + .5, plain("#ffd9b8", .6), p.y, .3, .2)
        for dx in (-.45, 0, .45): ball((p.x + dx, p.y - .25, p.z), .12, plain("#e8b08f"), (1, .3, 1))


def faul(kind):
    c, hi, dk = {"faulspross": ("#9bae5c", "#c8d885", "#5f7a3c"), "faulspucker": ("#7fb07a", "#b6dca8", "#4f7d52"), "faulbrocken": ("#8a8aa8", "#b9b8d4", "#5c5c7e")}[kind]
    big = kind == "faulbrocken"; R = (8.0, 7.2, 7.4) if big else (7.4, 6.8, 7.4)
    s = N("faul", .45, .4); X, Y, Z = s.xyz(); k = s.mix(s.mr(Z, -6, 5), dk, c); k = s.mix(s.mr(Z, 2, 7), k, hi)
    v = s.voro(.3); spots = s.inv(s.mr(v, .1, .17)); k = s.mix(s.mul(spots, .55), k, "#b48ad6")
    s.col(k); s.b.inputs["Coat Weight"].default_value = .3
    o, sf = egg_mesh(R); o.data.materials.append(s.m)
    ft = plain(shade(dk, -.1), .5)
    for x in (-3.4, 3.4): ball((x * 1.05, -1.4, -R[2] + .3), 1.55, ft, (1.25, 1, .75))
    eye = plain("#1d2a12", .12, .7)
    cute_eyes(sf, 1.3, 2.05, .7, 1.2, eye, None, 0, "#d68fd0", lid=shade(c, -.08))
    line = plain("#2c3a1a", .5)
    if kind == "faulspucker":       # Spuckmund (rundes O) und Blasen
        p = sf(1.4, -2.2); ball((p.x, p.y + .2, p.z), .75, plain("#3a2440", .5), (1, .4, 1.1)); ball((p.x, p.y - .05, p.z - .35), .42, plain("#c6f06a", .4), (1, .3, .6))
        for x, z, r in ((-3.2, 6.6, 1.1), (-1.2, 7.6, .8), (.6, 7.9, .55)): ball((x, -.5, z), r, glass_bubble(), (1, 1, 1))
    else:
        curve([sf(x, z, .04) for x, z in ((.5, -2.2), (1.0, -1.9), (1.5, -2.2), (2.0, -1.9), (2.5, -2.2))], [.12, .14, .14, .14, .12], line)
    if kind == "faulspross":        # welker Spross mit Pilz
        curve([(-1, 0, 6.8), (-1.6, 0, 8.6), (-.4, -.3, 10)], [.55, .42, .3], plain("#7a9a4a", .5)); leaf((-.4, -.3, 9.8), .35, 3.6, 2.1, -.5, leafmat("#7a9a4a", "#b8cf72", "#e6f0b0")); leaf((-.4, -.3, 9.8), 2.9, 3.1, 1.9, -.5, leafmat("#7a9a4a", "#b8cf72", "#e6f0b0"))
        cap = plain("#b08ae0", .45)
        curve([(3.2, -1.4, 6.0), (3.4, -1.4, 7.4)], .4, plain("#f4ecff", .6)); ball((3.4, -1.4, 7.7), 1.3, cap, (1.1, 1, .6)); ball((3.0, -2.6, 7.9), .25, plain("#ffffff"), (1, .4, 1))
    if big:                         # Kieselbuckel auf dem Rücken, zwei Pilze
        st = stone("#9a96b8")
        for x, z, r in ((-5.4, 4.8, 2.3), (-2.0, 7.0, 2.4), (2.6, 6.6, 2.0), (-7.0, .6, 1.8)): ball((x, .8, z), r, st, (1.1, 1, .85))
        cap = plain("#ff8a8a", .45)
        for x, z, q in ((4.6, 5.4, 1.0), (5.6, 4.4, .7)):
            curve([(x, -1.6, z - .5), (x, -1.6, z + .4)], .35 * q, plain("#fff2e8", .6)); ball((x, -1.6, z + .6), 1.1 * q, cap, (1.1, 1, .6))


@memo
def glass_bubble():
    s = N("blase", .05, .8); s.col("#d8ffb0"); s.b.inputs["Transmission Weight"].default_value = .6; s.b.inputs["Coat Weight"].default_value = 1; return s.m


# ---------------------------------------------------------------- Waffen: u = Griff (-20) nach Spitze (+20), v = oben (+) / unten (-); liegt waagrecht, wird um 45 Grad gedreht

def grip(u0, u1, r=1.9, c="#b98a4e"):
    box(u0, -r, u1, r, leather(c), 0, r * 2, .7); n = max(2, int((u1 - u0) / 1.4))
    for i in range(n): u = u0 + (i + .5) * (u1 - u0) / n; curve([(u - .35, -r * 1.02, -r * .9), (u + .35, -r * 1.02, r * .9)], .2, leather(shade(c, -.45)))
def stiel(u0, u1, r, c=W1): curve([(u0, 0, 0), ((u0 + u1) / 2, 0, .15), (u1, 0, 0)], [r * 1.08, r * .92, r], wood(c, (.25, 1, 1.6)))

def waffe(k):
    if k == "spaten":
        stiel(-17, 5, 1.35); grip(-9.5, -4.5, 1.7); box(-20.5, -4.6, -17.6, 4.6, wood(W3, (2, 1, .35)), 0, 2.8, 1.1)
        pts = [(5, -5.6), (12.5, -6.4), (16.5, -4.8), (21.5, 0), (16.5, 4.8), (12.5, 6.4), (5, 5.6)]; poly(pts, metal("#b4bdce", .22), 0, 1.8, .7); poly([(6, -.9), (16, -.45), (17, 0), (16, .45), (6, .9)], metal("#dde4f0", .18), -1, .7, .3)
        curve([(12.6, -1.0, -6.0), (16.4, -1.0, -4.5), (21.0, -1.0, 0), (16.4, -1.0, 4.5), (12.6, -1.0, 6.0)], .32, metal("#f4f8ff", .12)); box(1.5, -2.3, 7, 2.3, metal(DARK), -.5, 2.8, .5); [rivet(u, 0, -2.1, BRASS, .6) for u in (3, 5.6)]
    elif k == "schleuder":
        rb = bark("#a5743f"); curve([(-18, 0, 0), (-8, 0, .5), (0, 0, 0)], [2.2, 1.8, 2.3], rb); grip(-13.5, -6.5, 2.3)
        for s_ in (1, -1): curve([(-2, 0, 0), (3, 0, 4 * s_), (8, 0, 7.5 * s_), (10.5, 0, 10.8 * s_)], [2.1, 1.8, 1.45, 1.2], rb); box(7.6, 8.2 * s_ - 1, 9.6, 8.2 * s_ + 1, leather("#7a5230"), 0, 3.6, .5); curve([(8.6, -1.4, 8.2 * s_), (5.6, -1.8, 4.5 * s_), (3.6, -2, 1.5 * s_)], .55, leather("#ead3a0"))
        rock(3.4, 0, 3.6, stone("#8a5c3c", .6), -2.2, 2, rough=.4); ball((-2.2, -2.2, 0), 1.2, crystal()); curve([(-5, -1.9, 1), (-3, -2.1, .2), (-2.4, -2.2, 0)], .22, glow(MANA, 1.4))
        leaf((9.8, -.5, 10.4), .6, 3.6, 2.0, .3, leafmat())
    elif k == "schrot":
        poly([(-21, -2), (-18.6, -8), (-11, -5.6), (-4, -3.2), (10, -3.2), (10, .3), (-9, 1.2), (-16, .8)], wood(W2, (.3, 1, 2)), 0, 4, .9); curve([(-9, 0, 1.5), (12, 0, 1.6)], 2.5, metal("#5c6377", .28)); curve([(11, 0, 1.6), (16, 0, 1.6), (20.5, 0, 1.6)], [2.6, 3.6, 5.4], metal("#6d7590", .25))
        for u, r_ in ((-3, 2.85), (3, 2.8), (8.5, 2.85)): box(u, 1.6 - r_, u + 1.7, 1.6 + r_, metal(BRASS, .25), 0, r_ * 2, .4)
        bpy.ops.mesh.primitive_torus_add(major_radius=5.2, minor_radius=.7, location=(20.6, 0, 1.6), rotation=(0, math.pi / 2, 0)); bpy.context.object.data.materials.append(metal(BRASS, .25))
        curve([(-8, -1.4, 3.4), (-9.6, -1.4, 6), (-12, -1.4, 7)], [.9, .75, 1.0], metal(DARK, .3)); ball((-6.4, -2.2, 3.4), 1.3, glow("#ff8a2a", 1.0)); curve([(-9.5, -1, -4), (-8, -1, -7.4), (-5, -1, -7), (-4.6, -1, -3.6)], .45, metal(BRASS, .3)); curve([(-7, -1, -3.8), (-7.6, -1, -6)], .5, metal(DARK)); rivet(-14, -3, -2.1, BRASS, .8)
    elif k == "splitter":
        poly([(-20, .6), (-18.4, -6), (-11, -4.2), (14, -2.4), (14, 1.2), (-10, 1.6)], wood(W2, (.3, 1, 2)), 0, 3.6, .8)
        for s_ in (1, -1): curve([(13, 0, 0), (11.6, 0, 5 * s_), (8, 0, 10 * s_), (4.6, 0, 13.2 * s_)], [1.5, 1.35, 1.05, .6], metal("#8f98ac", .25)); curve([(4.8, 0, 13 * s_), (-3, -1.8, .3)], .3, plain("#fbf0d4")); box(11, 3 * s_ - 1, 13.4, 3 * s_ + 1, leather("#7a5230"), 0, 3.4, .4)
        box(-7.4, 1, 4.4, 7.4, metal(COPPER, .28), -.4, 4.4, .7); box(-6, 2.2, 3, 6.2, plain("#33201c"), -2.6, .4, .2); gm = crystal("#c6f2fa", "#8fe0ee", .25)
        for u, a in ((-4.6, .1), (-1.6, -.12), (1.4, .05)): prism(u, 2.6, 8.2, 1.15, a, gm, -2.2, .4)
        e = prism(10, 0, 11.5, 1.5, math.pi / 2, gm, -1.4, .5); curve([(-9, -1, -2.6), (-9.4, -1, -7.4)], [1.2, 1.35], wood(W3)); rivet(-13, -1.6, -1.9, BRASS, .7)
    elif k == "moerser":
        stiel(-21, -4, 1.8); grip(-18, -12, 2.4); m = metal("#59607a", .28); curve([(-7, 0, 0), (-3, 0, 0), (2, 0, 0), (15.5, 0, 0)], [3.2, 6.2, 7.0, 7.2], m)
        for u, w_, c in ((-1, 2.4, BRASS), (6, 2.2, DARK), (12.8, 3.2, BRASS)): box(u, -8, u + w_, 8, metal(c, .26), 0, 15, 1.0)
        for u in (0.2, 14.4): [rivet(u, z, -7.2, "#8a5a1e", .7) for z in (-4.5, 0, 4.5)]
        ball((15.6, 0, 0), 6.2, plain("#180d0c"), (.35, 1, 1)); s = N("heiss", .6); a = s.noise(.5, 5); s.col(s.mix(s.mr(a, .4, .6), "#8a4a1e", "#e09a4a")); s.emit("#ff7a1e", s.mul(s.mr(a, .5, .62), 1.2)); ball((17, -.5, 0), 4.9, s.m, (.8, 1, 1)); curve([(.6, -1, 7.6), (.2, -1, 10), (1.8, -1, 12)], .42, leather("#e0c48c")); ball((1.9, -1, 12.2), 1.3, glow("#ff9a2a", 1.6))

def hacke(k):
    c = {"holz": "#b07a44", "eisen": "#aeb8cb", "stahl": "#5f78b8", "mana": "#22c3d4"}[k]; stiel(-20, 15.5, 1.5, W1 if k != "mana" else "#5d4f78"); grip(-18, -10.5, 2.0, "#b98a4e" if k != "mana" else "#3f7f8c")
    head = [(7.4, -15.6), (11.2, -11.6), (14.2, -6.6), (15.4, 0), (14.2, 6.6), (11.2, 11.6), (7.4, 15.6), (8.3, 9.4), (9.2, 4), (9.2, -4), (8.3, -9.4)]
    poly(head, wood(c, (2, 1, .3)) if k == "holz" else metal(c, .22) if k in ("eisen", "stahl") else crystal("#22b4c8", "#12a0b8", .35), 0, 3.6, 1.15)
    if k == "holz": box(8.2, -2.8, 15, 2.8, wood(W3), -.2, 4.6, .6); [curve([(u, -2.7, -2.6), (u + .7, -2.8, 2.6)], .5, leather("#e0c48c")) for u in (9.4, 11.2, 13)]
    elif k in ("eisen", "stahl"):
        box(8, -3, 15.8, 3, metal(DARK if k == "eisen" else "#e2b548", .3), -.2, 5, .7); [rivet(u, z, -2.8, BRASS, .6) for u, z in ((9.6, -1.6), (9.6, 1.6), (14.2, -1.6), (14.2, 1.6))]
        for s_ in (1, -1): curve([(8.0, -1.6, 14.6 * s_), (11.4, -1.7, 10.8 * s_), (14.0, -1.7, 6 * s_)], [.15, .4, .2], metal("#f4f8ff", .1))
    else:
        box(8, -3, 15.8, 3, metal("#e2b548", .22), -.2, 5, .7); ball((11.9, -2.8, 0), 1.7, glow("#befffa", 1.0), (1, .6, 1))
        for s_ in (1, -1): curve([(8.2, -1.7, 14.2 * s_), (10.8, -1.9, 10 * s_), (12.4, -1.9, 5 * s_), (12, -1.9, 3 * s_)], [.1, .42, .36, .2], glow("#befffa", 1.2)); prism(13.4, 6.6 * s_, 4.4, 1.1, math.pi / 2 - .35 * s_, crystal(), 0)
        curve([(-9, -1.5, .2), (-2, -1.55, -.5), (3, -1.6, .5), (8, -1.6, 0)], [.1, .34, .34, .2], glow(MANA, 1.5))


# ---------------------------------------------------------------- Rohstoffe: Bild 32 x 32, Mitte 0/0

def haufen(ma, n=26, r=(2.2, 4.0), seed=1, flat=False, sub=3, rough=.35, extra=None):
    """Häufchen aus Brocken: hinten groß, vorn klein"""
    random.seed(seed)
    for row, (z, wd, cnt) in enumerate(((-9.5, 11.5, 7), (-6.2, 9.2, 6), (-2.6, 6.8, 5), (1.2, 4.2, 3), (4.4, 1.4, 2))):
        for i in range(cnt):
            u = (i + .5) / cnt * 2 - 1; q = random.uniform(*r) * (1 - row * .04); m = ma[random.randrange(len(ma))] if isinstance(ma, list) else ma
            rock(u * wd + random.uniform(-.8, .8), z + random.uniform(-.8, .8), q, m, 2 + row * .6 - 5 * (1 - abs(u)) + random.uniform(-1, 1), random.random() * 50, (1.1, 1, .9), rough, sub, flat)
def kartoffel(x, z, r, c, y=0, rot=0, seed=0):
    s = N("k", .65); a = s.noise(.4, 5); b = s.noise(1.8, 5); k = s.mix(s.mr(a, .34, .66), shade(c, -.25), c); k = s.mix(s.mul(s.mr(b, .5, .7), .6), k, shade(c, .3)); v = s.voro(.5); k = s.mix(s.mul(s.inv(s.mr(v, .07, .15)), .8), k, shade(c, -.6)); s.col(k); s.bump(s.add(b, s.mul(s.inv(s.mr(v, .07, .2)), -1)), .6, .4)
    o = rock(x, z, r, s.m, y, seed, (1.35, 1, 1), .16, 5); o.rotation_euler = (0, rot, 0); return o
def barren(x, z, ma, y=0, w=10.5, h=5.4):
    V = [(-w / 2, -3.4, 0), (w / 2, -3.4, 0), (w / 2, 3.4, 0), (-w / 2, 3.4, 0), (-w / 2 + 1.5, -2.2, h), (w / 2 - 1.5, -2.2, h), (w / 2 - 1.5, 2.2, h), (-w / 2 + 1.5, 2.2, h)]
    me = bpy.data.meshes.new("b"); me.from_pydata([(a + x, b + y, c + z) for a, b, c in V], [], [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7), (3, 2, 1, 0)]); kit._bevel(link(me, ma, smooth=False), .7)
def tropfen(c, e=0, hi="#ffffff"):
    s = N("tropfen", .06, .9); X, Y, Z = s.xyz(); a = s.noise(.25, 4); k = s.mix(s.mr(Z, -11, 9), shade(c, -.45), shade(c, .25)); k = s.mix(s.mul(s.mr(a, .52, .66), .6), k, hi if e else shade(c, .45)); s.col(k)
    if e: s.emit("#ff8a1e", s.mul(s.mr(a, .48, .66), e))
    bpy.ops.mesh.primitive_uv_sphere_add(segments=64, ring_count=48, radius=1); o = bpy.context.object
    for v in o.data.vertices:
        z = v.co.z; t = (z + 1) / 2; r = math.sin(math.pi * t ** 1.0) ** (1.0) if t < .5 else math.sin(math.pi * .5) * (1 - ((t - .5) / .5) ** 1.35) ** 1.15 if t < 1 else 0; q = math.hypot(v.co.x, v.co.y) or 1; v.co = Vector((v.co.x / q * r * 9, v.co.y / q * r * 8, -12 + t * 26))
    for f in o.data.polygons: f.use_smooth = True
    o.data.materials.append(s.m); curve([(-5.6, -5.4, -5), (-6.0, -5.2, -1.8), (-4.8, -4.6, 1.2)], [.35, .85, .35], glow("#ffffff", .7))

def stoff(k):
    if k == "erde": haufen([stone("#7b5236"), stone("#8d6040"), stone("#68432b")], seed=2); [curve([(x, -8, z), (x + 1.5, -9, z + 1.6), (x + 3.4, -8, z + 1)], [.35, .3, .06], bark("#c79a63")) for x, z in ((-8, -6), (2, -3), (5, -10))]; rock(-4, -9.5, 1.3, stone("#a9a2b4"), -9, 3); rock(7, -5, 1.0, stone("#a9a2b4"), -7, 4)
    elif k == "sand":
        s = N("sand", .9, .1); a = s.noise(.3, 4); b = s.noise(6, 2); d = s.noise(.9, 3, (.5, 1, 2.6)); q = s.mix(s.mr(a, .3, .7), "#c9a857", "#ecd48c"); q = s.mix(s.mul(s.mr(b, .55, .7), .6), q, "#fff0b8"); q = s.mix(s.mul(s.mr(b, .42, .3), .6), q, "#a5823e"); s.col(q); s.bump(s.add(s.mul(b, .4), d), .7, .4)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=6, radius=1); o = bpy.context.object
        for v in o.data.vertices:
            p = v.co.normalized(); rr = math.hypot(p.x, p.y); h = max(0, 1 - rr ** 1.6) if p.z > 0 else 0
            v.co = Vector((p.x * 14.5, p.y * 9, -12 + h * 21 + .5 * noise.noise(p * 3) + (p.z * 1.2 if p.z < 0 else 0)))
        for f in o.data.polygons: f.use_smooth = True
        o.data.materials.append(s.m); random.seed(4)
        for _ in range(9): a_ = random.uniform(-1, 1); rock(a_ * 12, -11.5 + random.random(), random.uniform(.7, 1.3), s.m, -6 - random.random() * 3, random.random() * 9, sub=2)
        box(-20, -22, 20, -12.6, s.m, -20, 1, 0) if False else None
    elif k == "stein": st = [stone("#6d6779"), stone("#7d778b"), stone("#5c5669")]; rock(-1, -2, 11.5, st[0], 2, 4, (1.12, .8, .92), .5, 2, True); rock(8.5, -8.5, 4.8, st[1], -6, 8, rough=.5, sub=2, flat=True); rock(-9.5, -9.6, 3.8, st[2], -6, 9, rough=.5, sub=2, flat=True)
    elif k == "grundgestein": st = stone("#2e2a3c"); [box(x, z, x + 12.4, z + 8.4, st, random.uniform(-.6, .6), 8, 1.2) for x, z in ((-13, -13), (.5, -13), (-13, -4), (.5, -4), (-13, 5), (.5, 5))]
    elif k == "wasser": tropfen("#3f8fe6")
    elif k == "lava": tropfen("#e8481a", 2.2, "#ffe27a")
    elif k == "ketchup": tropfen("#c01a20")
    elif k == "knolle": kartoffel(-4.5, 2.5, 7.0, "#d3a05c", 3, -.5, 1); kartoffel(5.5, -1.5, 6.6, "#c8924c", 0, .35, 2); kartoffel(-3.5, -7.2, 6.4, "#dcae6c", -4, .08, 3)
    elif k == "kohle": haufen([N_kohle("#23232c"), N_kohle("#34343f")], r=(2.8, 4.8), seed=5, flat=True, sub=2, rough=.55)
    elif k in ("kupfererz", "eisenerz", "golderz"):
        c = {"kupfererz": "#3fb594", "eisenerz": "#d08a66", "golderz": "#ffc934"}[k]; st = stone("#67607a"); rock(0, -1, 12, st, 3, 6, (1.1, .75, .95), .5, 2, True); rock(9.5, -9, 4.4, st, -5, 2, rough=.5, sub=2, flat=True); random.seed(7); om = metal(c, .25) if k != "kupfererz" else crystal("#46bf9c", "#2a8a70", .15)
        for x, z, r in ((-6, 4, 2.9), (1, 6.5, 2.2), (5.8, 1.5, 3.2), (-2, -1.5, 3.4), (-8, -5, 2.3), (3.5, -6.5, 2.8), (9.6, -8.8, 2.2)): rock(x, z, r, om, -5.6 if r < 2.5 or x < 9 else -8.4, x + 9, rough=.5, sub=2, flat=True)
    elif k == "glas": gm = crystal("#c6f2fa", "#8fe0ee", .18); [poly(p, gm, y, 1.6, .5) for p, y in (([(-11, -11), (-4.5, -12.5), (-1, 4), (-6.5, 11)], 0), ([(-3, -12.5), (5.5, -11), (4.4, 1), (.6, 7.5)], -3), ([(5, -12.4), (12, -9.5), (9.4, 3.5), (5.6, -2)], 0))]; [curve([(a, -5, b), (c, -5, d)], .4, glow("#ffffff", .9)) for a, b, c, d in ((-8, -6, -5.4, 4), (0, -8, 1.6, 1), (8, -8, 8.4, -2))]
    elif k in ("kupfer", "eisen", "gold"): m = metal({"kupfer": "#e07f44", "eisen": "#c3cbda", "gold": "#ffca38"}[k], .2); barren(-6.2, -11, m, -2, 12); barren(6.2, -11, m, -2, 12); barren(0, -4.4, m, 0, 12); barren(0, -4.4, m, 0, 12); ball((-4.6, -5, 0.6), .7, glow("#ffffff", .9), (1.6, .3, .4))
    elif k == "asche":
        am = stone("#b9b4c4", .9); rock(0, -6, 11, am, 0, 3, (1.1, .8, .55), .2, 5); rock(-1, -1.6, 7, stone("#cdc9d6", .9), -1, 4, (1.1, .8, .6), .2, 5)
        for i in range(7): random.seed(i); rock(random.uniform(-9, 9), random.uniform(-10, 0), 1.1, stone("#6d6779"), -7, i)
    elif k == "schlacke":
        for x, z, r, y in ((-6, -6, 6.4, 0), (5.6, -6.4, 6.8, -1), (0, 2, 6.6, 0), (-1, -9, 4, -6)): rock(x, z, r, stone("#6a5568", .3), y, int(x + 20), (1, .8, .9), .5, 3)
        for x, z in ((-5, -4), (5, -4), (1, 3.6), (-1, -8)): ball((x, -6.6, z), 1.3, glow("#ff8a3a", 1.3), (1.5, .4, .7))
    elif k == "spule":
        for i in range(7): box(-8.4 + i * 2.4, -8, -6.3 + i * 2.4, 8, metal("#f08a5a", .2), 0, 15, 1)
        for x in (-11, 8.6): box(x, -11, x + 2.4, 11, plain("#f4ecd8", .5), 0, 19, .5)
        box(-13, -1.6, 13, 1.6, metal("#aab4c8", .25), 0, 3, .4)
    elif k == "batterie":
        box(-7.6, -12, 7.6, 8, metal("#8d82d6", .35), 0, 12, 1.4); box(-7.9, 3, 7.9, 8.4, metal("#ffc84a", .3), 0, 12.6, 1); box(-3, 8, 3, 11.6, metal("#aab4c8", .25), 0, 5, .6)
        poly([(0, 1), (-4, -4.6), (-.6, -4.6), (-2, -10), (4.4, -3.4), (1, -3.4), (3.2, 1)], glow("#ffe27a", 1.2), -6.6, .7, .1)
    elif k == "manalinse":
        disc(0, 0, 12, metal("#ffc84a", .25), 0, 4, .9); disc(0, 0, 9.6, glow("#7ff0f8", .6), -2, 2.6, 1.2); curve([(-5.4, -4.4, 2), (-2.6, -4.4, 5.4), (1.6, -4.4, 6.4)], .8, plain("#ffffff", .1))
    elif k == "treibstoff":
        box(-8.6, -12, 8.6, 8, metal("#e5484d", .35), 0, 10, 1.6); box(-9, -4.6, 9, -2.4, metal("#ffc84a", .3), 0, 10.8, .4); curve([(-5, 0, 8), (-5, 0, 11.6), (3, 0, 11.6), (3, 0, 8)], .9, metal("#aab4c8", .25)); box(4.6, 7.4, 8, 10.6, metal("#aab4c8", .25), 0, 4, .5)
        poly([(0, 5.6), (-3, .6), (-2.4, -1.4), (0, -2), (2.4, -1.4), (3, .6)], glow("#ffd27a", 1), -5.6, .6, .3)
    elif k == "mondstaub": haufen([stone("#e8dcc0", .9), stone("#d8caa6", .9), stone("#f4ecd8", .9)], r=(2.0, 3.4), seed=11, rough=.2)
    elif k == "mondgestein": rock(-1, -2, 11.5, stone("#cbbb98"), 2, 14, (1.12, .8, .92), .5, 2, True); rock(8.5, -8.5, 4.8, stone("#e0d3b4"), -6, 18, rough=.5, sub=2, flat=True); [disc(x, z, r, plain("#9c8c68", .9), -9.4, .8, .4) for x, z, r in ((-4, 1, 2.6), (3, -5, 1.9))]
    elif k in ("panzerfels", "runenfels"):
        st = [stone("#666d82"), stone("#757c92"), stone("#555b6e")] if k == "panzerfels" else [stone("#454570"), stone("#525384"), stone("#37375c")]
        [box(x, z, x + w, z + h, st[i % 3], random.uniform(-.6, .6), 9, 1.3) for i, (x, z, w, h) in enumerate(((-13, -12.5, 15, 9), (2.6, -12.5, 10.4, 12), (-13, -2.8, 9, 14.6), (-3.4, -2.8, 5.4, 6.8), (-3.4, 4.6, 16.4, 7.2), (2.6, .2, 10.4, 3.8)))]
        if k == "panzerfels": [ball((x, -5.2, z), 1.2, metal("#aab4c6", .3), (1, .5, 1)) for x, z in ((-11, -10.6), (0, -10.6), (4.4, -2.4), (11, -10.6), (-11, 9.8), (11, 9.8))]
        else: [curve(p, [.5] * len(p), glow("#7ff6ff", 1.6)) for p in ([(-10, -5.4, -9), (-6, -5.4, -5), (-8, -5.4, 1), (-9, -5.4, 8)], [(5, -5.4, -10), (9, -5.4, -6), (6, -5.4, -2)], [(0, -5.4, 8), (5, -5.4, 6.4), (10, -5.4, 9)])]
    elif k == "erdblock":
        box(-12, -12, 12, 9, stone("#8d6040"), 0, 12, 1.4); box(-12.6, 7.4, 12.6, 12, leafmat("#3f9a3a", "#8fd65c"), 0, 13, 1.6)
        for x, z, r in ((-6, 1, 1.7), (5, -4, 2.1), (-3, -8, 1.4), (8, 3, 1.3)): rock(x, z, r, stone("#68432b"), -6, int(x + 20))
    elif k == "filterband":
        for x0, x1 in ((-14.5, -4.6), (4.6, 14.5)): box(x0, 0, x1, 5, metal("#3d4560", .35), 0, 10, 1.2); box(x0, 4.2, x1, 6, metal("#1fbecc", .3), 0, 10.6, .5)
        poly([(-5.4, 6), (5.4, 6), (2.6, -1), (-2.6, -1)], metal("#e2b548", .25), -3, 8, .5)
        ball((-9.5, -3, 9), 2.8, plain("#ff9a5a", .3)); ball((10, -3, 9), 2.8, plain("#ff9a5a", .3)); ball((0, -4, -5), 2.8, glow("#7ff0f8", .9))
        poly([(-1.5, -8.4), (1.5, -8.4), (1.5, -10.4), (4, -10.4), (0, -14.6), (-4, -10.4), (-1.5, -10.4)], glow("#7ff0f8", 1), -4, 1.4, .2)
    elif k == "kaelteeis": cm = crystal("#c9f0ff", "#5fb4f4", .5); [prism(*q, cm, y) for q, y in (((0, -12, 22, 4.4, .08), 0), ((-6, -12, 16, 3.6, -.4), -2), ((6, -12, 17, 3.4, .42), -2), ((0, -12, 9, 2.6, -.1), -5))]; [ball((x, -6, z), .9, glow("#ffffff", 1)) for x, z in ((-9, 7), (9, 9), (3, 12))]
    elif k == "platte":
        for i in range(3): box(-12.4 + i * 1.6, -11 + i * 6.6, 9.2 + i * 1.6, -5.4 + i * 6.6, metal(("#aab4c8", "#bcc6d8", "#d3dbe8")[i], .22), -i * 1.4, 12, .7); ball((-10 + i * 1.6, -6.4 - i * 1.4, -8.2 + i * 6.6), .9, metal("#ffc84a", .3)); ball((6.8 + i * 1.6, -6.4 - i * 1.4, -8.2 + i * 6.6), .9, metal("#ffc84a", .3))
    elif k == "zahnrad":
        pts = []
        for i in range(10):
            a_ = i * math.tau / 10
            for da, rr in ((-.33, 9.6), (-.19, 13), (.19, 13), (.33, 9.6)): pts.append((rr * math.cos(a_ + da * .63), rr * math.sin(a_ + da * .63)))
        poly(pts, metal("#e0a04c", .25), 0, 4, .6); disc(0, 0, 7.2, metal("#c98538", .3), -2.4, 1, .3); disc(0, 0, 3.4, plain("#3a2a3a", .9), -3.2, .8, .1)
    elif k == "ofenkartoffel":
        kartoffel(0, -3, 10.2, "#a8642c", 0, -.12, 4); s = N("inn", .7); a = s.noise(1.1, 5); s.col(s.mix(s.mr(a, .35, .65), "#ffe07a", "#fff6cc")); s.bump(a, .9, .6); ball((0, -6.5, 1.0), 5.4, s.m, (1.35, .7, .62), (0, -.12, 0)); box(-2, 1.8, 2.4, 4.8, plain("#ffd23a", .3, .5), -10, 3.4, .7); [curve([(x, 0, 8), (x + 1.4, 0, 10.5), (x - .6, 0, 13.5)], [.2, .5, .08], plain("#efe9f7", .9)) for x in (-5, .5, 5.5)]
    elif k == "staerke": s = cloth("#f1ead8"); o = rock(0, -3.5, 10.5, s, 0, 3, (1, .8, 1.0), .12, 5); ball((0, 0, 8), 4.6, s, (1.2, .9, .6)); curve([(-4.4, -2.4, 6.4), (0, -4.4, 6.0), (4.4, -2.4, 6.4)], .7, leather("#a5743f")); kartoffel(0, -4.4, 3.4, "#d3a05c", -8.2, -.2, 2)
    elif k == "mauer":
        random.seed(3); box(-13, -12.4, 13, 12.4, plain("#b5a48e", .95), 1, 4, .6)
        for r_ in range(4):
            x = -13 - (4.4 if r_ % 2 else 0)
            while x < 12.5: a, b = max(-13.2, x), min(13.2, x + 8.3); b - a > 1 and box(a + .35, -12.4 + r_ * 6.25 + .3, b - .35, -12.4 + r_ * 6.25 + 5.9, stone(random.choice(["#a5634a", "#8f523d", "#b5745a"]), .5), -1 + random.uniform(-.3, .3), 4, .7); x += 8.8
    elif k == "tomate": tomate_frucht()
    elif k == "holz":
        for x, z, y in ((-6.4, -7.5, 0), (6.4, -7.5, 0), (0, 2.6, 0)):
            o = curve([(x - 6, 6, z + 1.5), (x, -5, z)], 5.6, bark("#8d5f36")); s = N("ring", .7); d = s.n("VectorMath", operation="LENGTH"); s.l(s.co, d.inputs[0]); w = s.math("SINE", s.mul(s.add(d.outputs["Value"], s.mul(s.noise(.5, 3), 1.2)), 5.5)); s.col(s.mix(s.mr(w, -.6, .8), "#c08d55", "#e6bf86")); s.bump(w, .3, .1); q = disc(0, 0, 5.2, s.m, 0, .6, .2); q.location = (x, -5.6, z)
    elif k == "laub":
        lm = leafmat("#3f7a30", "#93cf5c"); l2 = leafmat("#4d8a35", "#b3e06c"); curve([(0, 0, -14), (-.8, 0, -4), (.4, 0, 6)], [1.1, .8, .5], plain("#5f9138")); [leaf((x, y, z), a, L, W, .8, m) for x, y, z, a, L, W, m in ((-.5, 0, -9, .5, 12, 7.4, lm), (-.6, 0, -8, 2.7, 12, 7.4, lm), (-.6, -2, -2, .45, 11, 6.6, l2), (-.5, -2, -1, 2.75, 11, 6.6, l2), (.3, -3, 4, .9, 8.5, 5, lm), (.3, -3, 4, 2.3, 8.5, 5, l2))]
        for i in range(5): a = i * math.tau / 5; ball((.4 + math.cos(a) * 2.1, -5, 8 + math.sin(a) * 2.1), 1.7, plain("#f3e8ff"), (1, .3, 1))
        ball((.4, -5.6, 8), 1.1, plain("#ffc93a"))
    elif k == "manakristall": cm = crystal(); [prism(*q, cm, y) for q, y in (((0, -12, 25, 4.6, 0), 0), ((-5, -12, 18, 3.6, -.35), -1), ((5.4, -12, 19, 3.8, .32), -1), ((-8.6, -12, 10, 2.5, -.7), -3), ((9.4, -12, 10, 2.6, .7), -3))]; [rock(x, -12.2, 3.4, stone("#4b4460"), -5, x, rough=.5, sub=2, flat=True) for x in (-9, -3, 3, 9)]
    elif k == "basalt":
        s = stone("#4b4460", .25)
        for x, h, y in ((-10, 15, 1), (-4.4, 23, 3), (1.4, 26, 5), (7, 20, 3), (-7.2, 9, -4), (-1.2, 14, -2), (4.6, 11, -4), (10.6, 12, 0)): bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=3.3, depth=h, location=(x, y, -13 + h / 2), rotation=(0, 0, .3)); o = bpy.context.object; o.data.materials.append(s); b = o.modifiers.new("b", "BEVEL"); b.width = .5; b.segments = 2; bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=2.7, depth=.3, location=(x, y, -13 + h + .1), rotation=(0, 0, .3)); bpy.context.object.data.materials.append(stone("#9486b0", .4))

def stoff2(k):
    """Schnee, Eis und Pflanzenteile (früher nur selbst gezeichnete Symbole)"""
    import deko
    if k == "schnee":
        for x, z, r in ((0, -4, 10), (-7.5, -8, 6.4), (7.6, -8, 6.6), (1, 4, 5.4)): rock(x, z, r, stone("#e4edf8", .5), 0, int(x) + 20, (1.1, .8, .85), .16, 4)
    elif k == "eis":
        m = crystal("#9fd4f4", "#5aa4dc", .25)
        for x, z, s_, a in ((-5.6, -7, 11, .06), (6, -7.4, 10, -.1), (.4, 3, 10.4, .16)):
            o = box(-s_ / 2, -s_ / 2, s_ / 2, s_ / 2, m, 0, 8, 1.5); o.location = (x, 0, z); o.rotation_euler = (0, a, 0)
    elif k == "sandstein":
        for i, (z0, z1, w, c) in enumerate(((-13, -7.4, 13, "#b98c58"), (-7.2, -1.4, 11.6, "#cfa26a"), (-1.2, 4.6, 12.2, "#c0935e"), (4.8, 11, 9.4, "#d8ae78"))): box(-w, z0, w, z1, stone(c, .5), 0, 9, 1.5)
    elif k == "bambus":
        for x, n, h in ((-7, -2, 22), (0, .6, 27), (7, 2.4, 20)):
            curve([(x, 0, -14), (x + n, 0, -14 + h)], [2.2, 2], plain("#a9c252", .35))
            for j in range(1, int(h / 5)): t = j * 5 / h; disc(x + n * t, -14 + h * t, 2.6, plain("#7f9a38", .5), 0, 1.4, .3)
        lm = leafmat("#6f9a34", "#b2d45c"); leaf((.6, -2, 12), .3, 10, 3, -1.4, lm); leaf((-8.6, -2, 7), 2.4, 8, 2.6, 1.2, lm); leaf((9, -2, 5), .7, 7, 2.6, -.8, lm)
    elif k == "kaktus":
        m = deko._kakt(); curve([(0, 0, -14), (0, 0, 11)], [4.4, 4.2], m); ball((0, 0, 11), 4.2, m)
        for s_, z in ((-1, -3), (1, -6)): curve([(0, 0, z), (9.6 * s_, 0, z), (9.8 * s_, 0, z + 4), (9.8 * s_, 0, z + 10)], [2.6, 2.6, 2.6, 2.4], m); ball((9.8 * s_, 0, z + 10), 2.4, m)
        deko.blume_oben(0, 15, 2.4)
    else:
        c = {"urwaldlaub": ("#1f6a3c", "#4fb054"), "akazienlaub": ("#77803a", "#b9c25a")}[k]; random.seed(3); lm = leafmat(*c)
        if k == "urwaldlaub":
            for a, L in ((1.57, 26), (.95, 23), (2.2, 23), (.4, 18), (2.75, 18)): leaf((0, -abs(a - 1.57), -13), a, L, 8, (1.57 - a) * -2.4, lm)
        else:
            curve([(-12, 0, -11), (0, 0, 0), (11, 0, 11)], [.9, .7, .3], bark("#8a6a48"))
            for i in range(9):
                t = i / 8; x, z = -9 + t * 20, -8 + t * 19; L = 11 - 5 * t; leaf((x, -.4, z), .79 + 1.25, L, 3.6, .6, lm); leaf((x, -.4, z), .79 - 1.25, L, 3.6, -.6, lm)
MATS2 = ["schnee", "eis", "sandstein", "bambus", "kaktus", "urwaldlaub", "akazienlaub"]


def zeichen(k):
    """Zeichen für Leiste und Menüs (Icons.ui): Raster, Abriss, Schere ..."""
    papier = plain("#f0e4c8", .7, .2); strich = plain("#8d7a5a", .7)
    if k == "raster":
        box(-12, -12, 12, 12, metal("#3a4152", .4), 2, 2, 1.6)
        for q in (-12, -4, 4, 12): box(q - .9, -13, q + .9, 13, metal(IRON), -.4, 2, .5); box(-13, q - .9, 13, q + .9, metal(IRON), -.6, 2, .5)
        box(-3, -3, 3, 3, glow("#4fe6f0", .8), -.2, 2, .6)
    elif k == "abriss":
        curve([(-12, 0, -12), (3, 0, 3)], 1.9, wood(W2)); poly([(-3, 9), (4, 15), (15, 4), (9, -3)], metal("#bb5140", .3), -1, 6, 1.4); poly([(-5.4, 7), (-2, 10.4), (10.4, -2), (7, -5.4)], metal(IRON), -1, 6.6, .9)
    elif k == "ausschneiden":
        for s_ in (1, -1):
            poly([(-5.4 * s_, 14), (-3 * s_, 14.4), (4.6 * s_, -4), (2 * s_, -5)], metal("#c3ccdb", .2), -s_ * .6, 1.2, .4)
            curve([(5.6 * s_ + 4 * math.cos(t * math.tau / 24), -1, -9 + 4 * math.sin(t * math.tau / 24)) for t in range(25)], 1.5, plain("#c9503e", .35))
        ball((0, -2, 1), 1.5, metal(BRASS))
    elif k == "wurzel":
        rb = bark("#a5743f")
        for pts, r in (([(0, 0, -14), (0, 0, -4), (-3, 0, 3), (-8, 0, 12)], [3, 2.6, 1.8, .9]), ([(0, 0, -6), (3, 0, 2), (8, 0, 12)], [2.6, 1.8, .9]), ([(0, 0, -9), (-6, 0, -4), (-13, 0, 1)], [2, 1.4, .8]), ([(0, 0, -9), (6, 0, -4), (13, 0, 1)], [2, 1.4, .8])): curve(pts, r, rb)
        for x, z in ((-8, 12.6), (8, 12.6), (-13.4, 1.4), (13.4, 1.4)): ball((x, -.6, z), 1.8, glow("#4fe6f0", .8))
    elif k in ("kopieren", "einfuegen"):
        if k == "kopieren":
            box(-12, -6, 4, 14, plain("#8f97ab", .6), 2, 1.4, 1.2); box(-5, -14, 12, 7, papier, -1, 1.6, 1.2)
            for z in (2, -2.6, -7.2): box(-1.6, z, 8.6, z + 1.5, strich, -2, .4, .2)
        else:
            box(-12, -14, 12, 11, wood(W2), 1, 3, 1.6); box(-9, -11.6, 9, 7.6, papier, -1, 1, .6); box(-4.6, 7.4, 4.6, 13, metal(IRON), -1.6, 3, 1.2)
            poly([(-1.7, 5), (1.7, 5), (1.7, -2), (5.6, -2), (0, -9), (-5.6, -2), (-1.7, -2)], plain("#22a6b4", .4), -2, 1, .5)
    else:
        s_ = 1 if k == "vor" else -1; m = metal(BRASS); curve([(-9 * s_, 0, -10), (3 * s_, 0, -10), (9 * s_, 0, -5), (9 * s_, 0, 0), (4 * s_, 0, 5), (-2 * s_, 0, 5)] if False else [(-10 * s_, 0, -9), (-11 * s_, 0, 0), (-6 * s_, 0, 5), (3 * s_, 0, 5)], [2.4, 2.4, 2.4, 2.4], m)
        poly([(2 * s_, 12.4), (13.6 * s_, 5), (2 * s_, -2.4)], m, 0, 4.6, 1.1)
ZEICHEN = ["raster", "abriss", "ausschneiden", "wurzel", "kopieren", "einfuegen", "zurueck", "vor"]

def N_kohle(c): s = N("kohle", .22, .8); a = s.noise(.6, 4); s.col(s.mix(s.mr(a, .35, .65), shade(c, -.3), shade(c, .15))); s.bump(a, .4, .4); return s.m
def tomate_frucht():
    global eyes; e, eyes = eyes, lambda *a, **k: None; real = kit.curve
    s = N("t", .14, .7); a = s.noise(.25, 4); X, Y, Z = s.xyz(); k = s.mix(s.mr(Z, -9, 6), "#9c1714", "#e8382a"); k = s.mix(s.mul(s.mr(a, .5, .7), .4), k, "#ff8a5a"); s.col(k); o, sf = blobmesh((12, 10.5, 10.4), 4, .05, 6, .07); o.data.materials.append(s.m); o.location.z = -2.5; eyes = e
    g = N("kelch", .6); q = g.noise(1.3, 5); g.col(g.mix(g.mr(q, .3, .7), "#2f6a2a", "#6fb04a")); g = g.m
    for i in range(6): a_ = i * math.tau / 6 + .25; d = Vector((math.cos(a_), math.sin(a_), 0)); ribbon([tuple(d * 9 * t + Vector((0, 0, 7 + 1.6 * math.sin(t * 2.4) - 4.2 * t * t))) for t in [j / 7 for j in range(8)]], [.5 + 2 * math.sin(math.pi * (j / 7) ** .6) * (1 - j / 7) ** .35 for j in range(8)], [(-d.y, d.x, 0)] * 8, g, g, .4)
    curve([(0, 0, 6.5), (.2, 0, 10), (2, -.2, 12.5)], [1.4, 1.1, 1.3], g)

MATS = "erde sand stein grundgestein wasser lava knolle kohle kupfererz glas kupfer ofenkartoffel staerke mauer tomate ketchup holz laub eisenerz eisen golderz gold manakristall basalt platte zahnrad asche schlacke spule batterie manalinse mondstaub mondgestein kaelteeis treibstoff panzerfels runenfels erdblock filterband".split()


def main(only):
    want = lambda n: not only or n in only
    for k in ("kirschtomate", "tomate", "fleischtomate", "faulspross", "faulspucker", "faulbrocken"):
        if want(k): reset(); (tomate if "tomate" in k else faul)(k); lights(24, (0, 1)); save(outline(grade(shot(-12, -10, 12, 14, 12, 48)), 3.4), "gegner_" + k)
    def diag(f, name):
        reset(); f(); e = bpy.data.objects.new("e", None); sc = kit.sc; sc.collection.objects.link(e)
        for o in list(sc.objects):
            if o is not e and o.parent is None: o.parent = e
        e.rotation_euler = (0, -math.pi / 4, 0); e.scale = (.84, .84, .84); lights(34); save(outline(grade(shot(-16, -16, 16, 16, 8, 48)), 2.6), name)
    for k in ("spaten", "schleuder", "schrot", "splitter", "moerser"):
        if want(k): diag(lambda: waffe(k), "waffe_" + k)
    for k in ("holz", "eisen", "stahl", "mana"):
        if want("hacke_" + k): diag(lambda: hacke(k), "werkzeug_" + k)
    for k in MATS:
        if want("stoff_" + k): reset(); random.seed(1); stoff(k); lights(32, (0, 0)); save(outline(grade(shot(-16, -16, 16, 16, 4, 64)), 1.7), "material_" + k)
    for k in MATS2:
        if want("stoff_" + k): reset(); stoff2(k); lights(32, (0, 0)); save(outline(grade(shot(-16, -16, 16, 16, 4, 64)), 1.7), "material_" + k)
    for k in ZEICHEN:
        if want("zeichen"): reset(); zeichen(k); lights(32, (0, 0)); save(outline(grade(shot(-16, -16, 16, 16, 4, 64)), 1.7), "zeichen_" + k)
    for i in range(4):   # Band- und Aufzug-Symbole
        if want("symbole"):
            reset(); box(-30, -30, -12, 30, plain("#000000"), 999, 1) if False else None
            band(i, 8, range(-1, 3)); lights(20, (8, 2)); a = shot(0, -6, 16, 10, 8, 48); save(outline(grade(a), 1.7), "symbol_band_%d" % i)
    if want("symbole"): reset(); aufzug(0); lights(30, (3, 8)); a = shot(-11, -5, 17, 23, 128 / 28, 48); n = a.shape[0]; a[int(n * .96):] = 0; a[:int(n * .04)] = 0; save(outline(grade(a), 1.7), "symbol_aufzug")

def _crop(a, span, keep):
    n = a.shape[1]; f = lambda x: int((x - span[0]) / (span[1] - span[0]) * n); a[:, :f(keep[0])] = 0; a[:, f(keep[1]):] = 0; return a

if __name__ == "__main__": main(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
