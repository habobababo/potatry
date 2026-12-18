"""Die fünf spielbaren Kartoffeln im Stil „weich“: rund, glatt, große Glanzaugen, rosa Wangen.
Bilder: figur_<key>_normal / _zu (blinzelt, glücklich) / _au (getroffen) und _glanz (Leucht-Ebene, Farbe gibt das Spiel).
blender -b -P figuren.py -- [figur ...]"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
import kit
BOX = (-11, -9.0, 11, 13.0); PPU = 16

F = {
 "rissling":   dict(r=(5.6, 5.0, 6.6), hi="#f9d79c", mid="#e8ad68", lo="#bf7c43", fr="#cf8f55", blush="#ff8fa3", line="#4a2a1e"),
 "goldi":      dict(r=(6.0, 5.2, 6.4), hi="#ffe995", mid="#ffc94d", lo="#e6992f", fr="#f0b347", blush="#ff8c7a", line="#5a3214"),
 "wurzelbert": dict(r=(5.5, 5.0, 6.9), hi="#ffb9a3", mid="#ea7f68", lo="#b9534a", fr="#d96a58", blush="#ff7f96", line="#4a1e22"),
 "schaelbert": dict(r=(5.6, 5.0, 6.6), hi="#ddcbf6", mid="#ac8ee0", lo="#7a5fb3", fr="#9c80d4", blush="#ff9ccf", line="#2f2050"),
 "basalt":     dict(r=(6.1, 5.3, 6.6), hi="#b4abd9", mid="#857bb0", lo="#5a5185", fr="#9d93c8", blush="#ff9ec4", line="#262040"),
}


def egg(R, taper=.06, lean=0.0):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=72, ring_count=44, radius=1); o = bpy.context.object
    for v in o.data.vertices:
        d = v.co.copy(); p = Vector((d.x * R[0], d.y * R[1], d.z * R[2])); p.x *= 1 - taper * (p.z / R[2]); p.x += lean * (p.z / R[2]) ** 2; v.co = p
    for f in o.data.polygons: f.use_smooth = True
    return o


def surf_fn(o):
    bvh = BVHTree.FromPolygons([o.matrix_world @ v.co for v in o.data.vertices], [tuple(p.vertices) for p in o.data.polygons])
    def sf(x, z, off=0):
        h = bvh.ray_cast(Vector((x, -40, z)), Vector((0, 1, 0)))
        return (h[0] + h[1] * off) if h[0] else Vector((x, 0, z))
    return sf


def skin(P):
    s = N("haut", .46, .45); X, Y, Z = s.xyz()
    col = s.mix(s.mr(Z, -6, 5), P["lo"], P["mid"]); col = s.mix(s.mr(Z, 1, 7), col, P["hi"])
    n = s.noise(.4, 3); col = s.mix(s.mul(s.mr(n, .4, .7), .22), col, P["hi"])
    v = s.voro(1.1); dots = s.inv(s.mr(v, .05, .11)); col = s.mix(s.mul(dots, .5), col, P["fr"])
    s.col(col); s.b.inputs["Coat Weight"].default_value = .28; s.b.inputs["Coat Roughness"].default_value = .35
    s.bump(n, .08, .2); return s.m


def face(sf, P, mood, x0=.7, z0=.4, er=1.28, gap=1.95):
    eye = plain("#2a1b2c", .12, .7); hl = plain("#ffffff", .15, .2); lm = plain(P["line"], .5)
    for sx in (-1, 1):
        x = x0 + sx * gap; p = sf(x, z0)
        if mood == "normal":
            ball((p.x, p.y + .25, p.z), er, eye, (1, .42, 1.3))
            ball((p.x - .34 * er, p.y - .22, p.z + .48 * er), .38 * er, hl, (1, .3, 1))
            ball((p.x + .3 * er, p.y - .2, p.z - .5 * er), .17 * er, hl, (1, .3, 1))
        elif mood == "zu":       # glücklich geschlossen: Bogen nach oben
            curve([sf(x - .95, z0 - .25, .05), sf(x, z0 + .55, .05), sf(x + .95, z0 - .25, .05)], [.16, .22, .16], eye)
        else:                    # getroffen: zugekniffen > <
            curve([sf(x - sx * .9, z0 + .75, .05), sf(x + sx * .55, z0, .05), sf(x - sx * .9, z0 - .75, .05)], [.16, .22, .16], eye)
        b = sf(x + sx * 1.7, z0 - 1.45, -.18)
        ball(b, .82 if mood != "au" else 1.0, plain(P["blush"], .7, .2), (1.15, .22, .7))
    if mood == "au":
        p = sf(x0, z0 - 2.0); ball((p.x, p.y + .15, p.z), .62, plain("#5a1e2a", .5), (1, .35, 1.15)); ball((p.x, p.y - .05, p.z - .25), .36, plain("#ff8a9a", .5), (1, .3, .7))
    else:
        curve([sf(x0 - .75, z0 - 1.65, .04), sf(x0, z0 - 2.15, .04), sf(x0 + .75, z0 - 1.65, .04)], [.13, .17, .13], lm)


def sprout(top, leaves=((25, 3.2, 2.4), (155, 3.0, 2.2)), c0="#5fae3c", c1="#9be36a", v="#e8ffc8"):
    t1 = Vector(top) + Vector((0, 0, 1.9)); curve([Vector(top) - Vector((0, 0, .6)), Vector(top) + Vector((-.3, 0, .9)), t1], [.42, .32, .26], plain("#5fa63c", .5))
    lm = leafmat(c0, c1, v)
    for an, L, W in leaves: leaf(t1 - Vector((0, 0, .1)), math.radians(an), L, W, .35, lm)
    return t1


def mana_mat(c="#7feaf2"):
    g = N("mana", .3); g.col(c); g.mana(1.0); return g.m


def build(key, mood):
    P = F[key]; reset(); R = P["r"]
    o = egg(R, .07 if key != "wurzelbert" else .12); o.data.materials.append(skin(P)); sf = surf_fn(o)
    face(sf, P, mood)
    if key == "rissling":            # Mana-Wirbel auf der Stirn, ein paar Funken
        sm = mana_mat()
        sw = [(-2.6 + math.cos(t) * (.25 + t * .23), 3.7 + math.sin(t) * (.25 + t * .23)) for t in [i * .35 for i in range(20)]]
        curve([sf(x, z, .02) for x, z in sw], [.12 + .1 * min(1, i / 6) for i in range(20)], sm)
        for x, z, r in ((3.9, -3.2, .32), (4.5, -2.2, .2), (-3.8, -3.6, .24)): ball(sf(x, z, .05), r, sm, (1, .4, 1))
        sprout((-.3, -.6, R[2] - .3))
    elif key == "goldi":             # Blüte im Spross
        t = sprout((-.3, -.6, R[2] - .3)); c = t + Vector((0, -.9, .8)); pm = plain("#ffffff", .6)
        for i in range(5): a = i * math.tau / 5 + .3; ball(c + Vector((math.cos(a) * 1.0, 0, math.sin(a) * 1.0)), .85, pm, (1, .3, 1))
        ball(c + Vector((0, -.3, 0)), .55, plain("#ffcf3a", .5))
    elif key == "wurzelbert":        # Moosmütze mit Pilzchen und ein kleiner Wurzel-Schnurrbart
        mo = N("moos", .8, .2); a = mo.noise(1.6, 3); mo.col(mo.mix(mo.mr(a, .35, .65), "#6fbf4a", "#a6e070")); mo.b.inputs["Sheen Weight"].default_value = .6
        for x, z, q in ((-2.6, 5.7, 1.5), (-.6, 6.5, 1.7), (1.6, 6.3, 1.5), (3.2, 5.3, 1.2)): p = sf(x, z); ball((p.x, p.y + .6, p.z), q, mo.m, (1.25, .8, .62), (0, -x * .12, 0))
        cap = plain("#ff6f61", .45); dot = plain("#fff4e8", .5); stem = plain("#fff0dc", .6)
        for x, z, s in ((2.4, 7.0, 1.0), (3.4, 6.4, .7)):
            curve([(x, -1.6, z - .6), (x, -1.6, z + .2)], .32 * s, stem); ball((x, -1.6, z + .35), .9 * s, cap, (1.1, 1, .62))
            ball((x - .35 * s, -2.4, z + .5), .2 * s, dot, (1, .4, 1)); ball((x + .4 * s, -2.3, z + .3), .15 * s, dot, (1, .4, 1))
        bm = bark("#c4925a")
        for sx in (-1, 1):
            p0 = sf(.7 + sx * .3, -1.15, .02)
            curve([p0, p0 + Vector((sx * .9, -.15, -.25)), p0 + Vector((sx * 1.6, -.2, .25)), p0 + Vector((sx * 1.5, -.25, .8))], [.3, .26, .18, .08], bm)
        sprout((-.8, -.6, R[2] + .2), ((40, 2.6, 1.9), (140, 2.6, 1.9), (90, 2.4, 1.7)))
    elif key == "schaelbert":        # Tüftlerbrille auf der Stirn, Schalen-Locke
        band = plain("#6a4fa0", .5); rim = metal("#ffcf5a", .3); lens = N("glas", .05, .8); lens.col("#9ff0ff"); lens.mana(.35); lens.b.inputs["Coat Weight"].default_value = 1
        curve([sf(x, z, .1) for x, z in ((-5.2, 3.6), (-3, 4.5), (0, 4.9), (3, 4.5), (5.3, 3.6))], .34, band)
        for x in (-1.15, 2.55):
            p = sf(x, 4.7); disc(p.x, p.z, 1.45, rim, p.y - .3, 1.0, .35); ball((p.x, p.y - .75, p.z), 1.08, lens.m, (1, .3, 1)); ball((p.x - .4, p.y - 1.05, p.z + .4), .28, glow("#ffffff", 1), (1.3, .3, .8))
        pm = N("schale", .45); pm.col("#b79be6"); pm.b.inputs["Coat Weight"].default_value = .3
        pts = [(math.cos(t) * (1.6 - t * .2) + .6, -.4, R[2] + .2 + t * .55 + math.sin(t) * .6) for t in [i * .4 for i in range(12)]]
        ribbon(pts, [.55 - i * .025 for i in range(12)], [(0, 0, 1)] * 12, pm.m, plain("#f2e6ff", .5))
        sprout((-.6, -.6, R[2] - .3), ((30, 2.8, 2.0),))
    elif key == "basalt":            # Kristalle wie Bonbons, leuchten
        cm = N("kristall", .15, .6); cm.col("#9ff3f8"); cm.mana(.9); cm.b.inputs["Transmission Weight"].default_value = .3; cm.b.inputs["Coat Weight"].default_value = .8
        for x, z, s, an in ((3.4, 4.6, 1.0, -.45), (4.6, 3.3, .75, -.85), (-4.2, 3.9, .8, .6), (-4.9, -2.4, .55, 1.9)):
            p = sf(x, z, .3); ball(p, s * 1.2, cm.m, (.75, .75, 1.8), (0, an, 0))
        sprout((-.3, -.6, R[2] - .3), c0="#3fae9c", c1="#8fe8d4", v="#e0fff8")


def main(keys):
    for k in keys:
        for mood in ("normal", "zu", "au"):
            build(k, mood); lights(22, (0, 2.0)); a = shot(*BOX, PPU); save(outline(grade(a), 3.6), "figur_%s_%s" % (k, mood))
            if mood == "normal":
                mana_light(1.0); dark_world(); g = shot(*BOX, PPU, 16)
                L = np.clip(g[..., :3].max(-1) * 1.4, 0, 1) ** 1.6 * (g[..., 3] > .5); out = np.ones_like(g); out[..., 3] = L; save(out, "figur_%s_glanz" % k)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    main(a or list(F))
