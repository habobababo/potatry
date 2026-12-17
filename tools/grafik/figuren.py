"""Die fünf spielbaren Kartoffeln: Körper (normal, Augen zu, getroffen), Leucht-Ebene und Pupille.
blender -b -P figuren.py -- [figur ...]"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
import kit
BOX = (-11, -9.0, 11, 13.0); PPU = 16

F = {
 "rissling": dict(r=(5.7, 5, 7), hi="#e9bd82", mid="#cd955a", lo="#a06c3c", sp="#6b4325", lid="#b98350", crack=1, leaf=((22, 4.0, 2.5), (157, 3.5, 2.2)), brow=.12),
 "goldi":    dict(r=(6.2, 5.2, 6.7), hi="#cf9558", mid="#a96f3e", lo="#7c4d2b", sp="#4a2d18", lid="#f5c458", cut=1, leaf=((10, 3.4, 2.3), (170, 3.4, 2.3)), brow=-.18),
 "wurzelbert": dict(r=(5.3, 5, 7.5), hi="#d98a72", mid="#b25c4c", lo="#7e3a36", sp="#4d2024", lid="#a3523f", leaf=((35, 2.6, 1.7), (140, 2.8, 1.8), (80, 2.6, 1.6)), brow=.3),
 "schaelbert": dict(r=(5.6, 5, 7.0), hi="#9a7bb4", mid="#6f4f8e", lo="#472f64", sp="#2c1b42", lid="#e2c9ee", cut=2, leaf=((28, 3.2, 1.6),), brow=.22),
 "basalt":   dict(r=(6.2, 5.2, 6.9), hi="#6d5a78", mid="#453a56", lo="#241e33", sp="#161222", lid="#4a3f5c", crack=2, leaf=((22, 3.2, 2.0), (157, 2.9, 1.8)), brow=.34),
}
DENTS = [(-3.6, 3.6, .9), (4.1, -2.6, .8), (-3.2, -4.4, .7), (2.6, 5.2, .65), (.3, -5.6, .8)]


def cut_e(p, ang, P):
    k = (4.9, 5.75) if P["cut"] == 1 else (4.5, 5.2)
    z0 = -.15 if P["cut"] == 1 else -.75
    e = math.hypot((p.x - .45) / k[0], (p.z - z0) / k[1])
    if P["cut"] == 1: return e + .05 * noise.noise(Vector((math.cos(ang) * 2.2, math.sin(ang) * 2.2, 5))) * 1.6
    return e + .06 * math.sin(ang * 9) * (.5 + .5 * noise.noise(Vector((math.cos(ang) * 2, math.sin(ang) * 2, 1))))


def build(key, face):
    P = dict(cut=0, crack=0); P.update(F[key]); reset(); R = P["r"]
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=7, radius=1); body = bpy.context.object; me = body.data
    for v in me.vertices:
        d = v.co.normalized(); ang = math.atan2(d.z, d.x)
        r = 1 + .04 * math.sin(ang * 2 + .9) + .02 * math.sin(ang * 3) + .05 * noise.noise(d * 1.3 + Vector((3, 1, 2))) + .022 * noise.noise(d * 3.1)
        p = Vector((d.x * R[0] * r, d.y * R[1] * r, d.z * R[2] * r))
        if key == "wurzelbert": p.x *= 1 - .12 * (p.z / 7)
        elif key == "goldi": p.x *= 1 - .07 * (p.z / 7)
        else: p.x *= 1 - .05 * (p.z / 7)
        for x, z, s in DENTS:
            q = math.hypot(p.x - x, (p.z - z) * 1.5)
            if p.y < 0: p -= d * (.42 * math.exp(-(q / s) ** 2) - .16 * math.exp(-((q - s * 1.5) / (s * .5)) ** 2))
        if key == "basalt":   # kantige Platten
            p += d * .55 * (abs(noise.noise(d * 2.1)) - .2)
        if P["cut"] and p.y < 0: p.y += .42 * (1 - min(1, max(0, (cut_e(p, ang, P) - .93) / .05)))
        v.co = p
    for f in me.polygons: f.use_smooth = True
    bvh = BVHTree.FromPolygons([v.co.copy() for v in me.vertices], [tuple(p.vertices) for p in me.polygons])
    def surf(x, z, off=0):
        h = bvh.ray_cast(Vector((x, -20, z)), Vector((0, 1, 0)))
        return (h[0] + h[1] * off) if h[0] else Vector((x, 0, z))
    # --- Haut
    s = N("haut", .72 if key != "schaelbert" else .45); co = s.co
    n1 = s.noise(.35, 5); n2 = s.noise(1.6, 6, None, .65); fib = s.noise(2.2, 5, (.35, .35, 1.5))
    col = s.mix(s.mr(n1, .35, .65), P["lo"], P["mid"]); col = s.mix(s.mul(s.mr(n2, .42, .68), .85), col, P["hi"]); col = s.mix(s.mul(s.mr(fib, .55, .7), .45), col, P["lo"])
    vd = s.voro(.95); spk = s.inv(s.mr(vd, .08, .17)); halo = s.inv(s.mr(vd, .16, .3))
    col = s.mix(s.mul(halo, .45), col, P["hi"]); col = s.mix(s.mul(spk, .85), col, P["sp"])
    X, Y, Z = s.xyz(); dirt = s.mul(s.mr(Z, -2.5, -6.5), s.mr(s.noise(.9, 6), .4, .6)); col = s.mix(s.mul(dirt, .5), col, "#33231a")
    h = s.add(s.add(s.mul(n2, .5), s.mul(spk, -.35)), s.mul(fib, .3))
    if P["crack"]:
        warp = s.n("TexNoise"); warp.inputs["Scale"].default_value = .8; warp.inputs["Detail"].default_value = 3; s.l(co, warp.inputs["Vector"])
        va = s.n("VectorMath", operation="MULTIPLY_ADD"); s.l(warp.outputs["Color"], va.inputs[0]); va.inputs[1].default_value = (1.8,) * 3; s.l(co, va.inputs[2])
        two = P["crack"] == 2; dist = s.voro(.24 if two else .2, "DISTANCE_TO_EDGE", va.outputs[0])
        u = s.math("DIVIDE", s.math("SUBTRACT", X, .6), 3.6); w_ = s.math("DIVIDE", s.add(Z, .2), 3.7); el = s.math("SQRT", s.add(s.mul(u, u), s.mul(w_, w_)))
        msk = s.mr(el, .85, 1.2)
        if not two: msk = s.mul(msk, s.mr(s.noise(.22, 2), .36, .48))
        w = .06; cr = s.mul(s.inv(s.mr(dist, w * .5, w)), msk); core = s.mul(s.inv(s.mr(dist, 0, w * .55)), msk); gl = s.mul(s.inv(s.mr(dist, 0, w * 5)), msk)
        col = s.mix(s.mul(gl, .5), col, DEEP); col = s.mix(cr, col, "#0f5566")
        s.mana(s.add(s.mul(core, .55), s.add(s.mul(cr, .4), s.mul(gl, .05)))); h = s.add(h, s.mul(gl, -.9))
    if P["cut"]:
        at = me.attributes.new("cut", "FLOAT", "POINT")
        for v in me.vertices: at.data[v.index].value = cut_e(v.co, math.atan2(v.co.z, v.co.x), P) if v.co.y < 0 else 2
        e = s.n("Attribute", attribute_name="cut").outputs["Fac"]
        a, b, c_, d_ = ("#ffd257", "#ffec9a", "#e0a83f", "#eeb04a") if P["cut"] == 1 else ("#dcb8ee", "#f6e6fb", "#a774c9", "#b98ad6")
        fl = s.mix(s.mr(s.noise(.6, 5), .35, .7), a, b); fl = s.mix(s.mul(s.mr(s.noise(2.6, 4, (1.6, 1, .35)), .56, .7), .35), fl, c_); fl = s.mix(s.mul(s.mr(e, .42, .86), .55), fl, d_)
        st = s.mr(s.add(e, s.mul(s.noise(.9, 5), .34)), 1.0, 1.13); fl = s.mix(s.mul(st, .9), fl, "#2a97a0" if P["cut"] == 1 else "#5a3f9a")
        ins = s.inv(s.mr(e, .955, .975)); ring = s.mul(s.mr(e, .885, .92), s.inv(s.mr(e, .945, .965))); fl = s.mix(ring, fl, "#0f5566"); col = s.mix(ins, col, fl)
        s.mana(s.mul(ring, .75)); h = s.mul(h, s.mr(e, .9, .98, .16, 1))
    s.col(col); s.bump(h, .75, .45); me.materials.append(s.m)
    # --- Gesicht: Augäpfel (Pupille kommt im Spiel dazu), Lider, Brauen, Mund
    white = plain("#f6efe0", .18, .6); line = plain("#2b1811" if key != "basalt" else "#120d1c", .6); browm = line if key != "basalt" else stone("#9a88ad", 1.2); lid = plain(P["lid"], .7)
    for sx, rr in ((-1, 1.5), (1, 1.58)):
        x = .75 + sx * 1.82; z = 1.15; y = surf(x, z).y + .35
        ball((x, y + .12, z), rr * 1.13, lid, (1, .75, 1.05)); ball((x, y - .12, z), rr, white, (1, .78, 1.06)); fy = y - .12 - rr * .78
        if face == "zu":
            ball((x, y - .3, z), rr * 1.06, lid, (1, .8, 1.06)); curve([(x - 1.2, fy - .25, z - .15), (x, fy - .45, z - .75), (x + 1.2, fy - .25, z - .15)], [.1, .2, .1], line)
        k = P["brow"] * sx; up = .55 if face == "au" else 0; yb = fy + .25
        if face == "au": k = -.45 * sx
        curve([(x - 1.3, yb + .2, z + 2.05 + up - k), (x, yb - .1, z + 2.5 + up), (x + 1.3, yb + .2, z + 2.05 + up + k)], [.17, .37, .18] if key != "basalt" else [.3, .52, .32], browm)
    def on(pts, rad, ma, off=.05): return curve([surf(x, z, off) for x, z in pts], rad, ma)
    if face == "au":
        p = surf(.8, -2.2); ball((p.x, p.y + .1, p.z), 1.0, line, (1.05, .3, 1.15)); ball((p.x, p.y - .15, p.z - .6), .6, plain("#c8483c"), (1.1, .2, .6))
    else:
        on([(-.85, -1.5), (-.25, -2.2), (.75, -2.45), (1.8, -2.2), (2.45, -1.4)], [.1, .22, .26, .22, .1], line)
        if key == "basalt":
            g = N("mund", .3); g.col("#2bc4d6"); g.emit("#1fbecc", .5); on([(-.6, -1.62), (-.15, -2.12), (.75, -2.36), (1.7, -2.12), (2.2, -1.5)], [.05, .12, .15, .12, .05], g.m, .28)
    if key == "goldi":
        for x in (-2.2, 3.6): p = surf(x, -1.0, -.12); ball(p, .85, plain("#f4a05e", .8, .1), (1, .25, .62))
    # --- Spross
    t1 = Vector((-.4, -.9, R[2] + 2.0)); curve([(-.6, -.4, R[2] - .7), (-.95, -.6, R[2] + .6), t1], [.5, .34, .26], plain("#5f9138", .5))
    lm = leafmat(gl=1.0 if key == "basalt" else 0.0, v=LIGHT if key == "basalt" else "#d3ee93") if key != "schaelbert" else leafmat("#4a6a52", "#8fb58a", "#cfe6c4")
    for an, L, W in P["leaf"]: leaf(t1 - Vector((0, 0, .1)), math.radians(an), L, W, .5, lm)
    if key == "goldi":        # Kartoffelblüte
        c = t1 + Vector((0, -.9, .9)); pm = plain("#f7f0ff", .6)
        for i in range(5): a = i * math.tau / 5 + .3; ball(c + Vector((math.cos(a) * 1.0, 0, math.sin(a) * 1.0)), .85, pm, (1, .25, 1))
        for i in range(5): a = i * math.tau / 5 + .3; ball(c + Vector((math.cos(a) * .7, -.16, math.sin(a) * .7)), .3, plain("#c9a8f0"), (1, .3, 1))
        ball(c + Vector((0, -.3, 0)), .5, plain("#ffc93a", .5))
    elif key == "wurzelbert": # Wurzelbart und Moos
        random.seed(11)
        for lay, (cnt, c, L0) in enumerate(((20, "#8a6238", 3.6), (17, "#b78a52", 3.0), (13, "#d3ac72", 2.2))):
            bm = bark(c)
            for i in range(cnt):
                u = (i + random.uniform(-.3, .3)) / (cnt - 1) * 2 - 1; x = .75 + u * (3.3 - lay * .45); z0 = -2.75 + .95 * u * u - lay * .12; p = surf(x, z0, -.05)
                L = L0 * (1 - .62 * abs(u) ** 1.5) * random.uniform(.8, 1.15); cx = -u * 1.1 * L * .3; sw = random.uniform(-.35, .35); y = -.35 - lay * .28
                curve([p + Vector((0, .25, .25)), p + Vector((sw + cx * .2, y, -L * .3)), p + Vector((-sw + cx * .6, y * 1.1, -L * .68)), p + Vector((cx + sw * .6, y * .6, -L))], [.2, .27, .2, .03], bm)
        mo = N("moos", .95, .1); a = mo.noise(2.5, 4); mo.col(mo.mix(mo.mr(a, .35, .65), "#4d7a34", "#9cc25a")); mo.bump(a, 1, .5)
        for x, z, q in ((-3.1, 5.4, 1.3), (-1.8, 6.5, 1.5), (.8, 6.9, 1.3), (2.4, 6.1, 1.2)): p = surf(x, z); ball((p.x, p.y + .4, p.z), q, mo.m, (1.2, .7, .5), (0, -x * .13, 0))
    elif key == "schaelbert": # Schalenstreifen und Schutzbrille
        pm = N("streifen", .6); a = pm.noise(1.3, 5); pm.col(pm.mix(pm.mr(a, .35, .65), P["lo"], P["hi"])); pm = pm.m
        inn = N("fleischband", .6); q = inn.noise(1.2, 4); inn.col(inn.mix(inn.mr(q, .3, .7), "#c79be0", "#f2e0fa")); inn = inn.m
        for x0, z0, an, L, curl in ((-3.3, 3.2, 2.75, 3.3, 1), (4.6, 2.7, .42, 3.0, -1), (-3.3, -4.0, 3.75, 2.7, -1), (4.2, -4.2, -.62, 2.8, 1), (.4, -6.0, -1.75, 1.9, 1)):
            pts, sd, wd = [], [], []; p = surf(x0, z0, .05); p.y -= .25; a = an; st = L / 11; d0 = Vector((-math.sin(an), 0, math.cos(an)))
            for i in range(16):
                t = i / 15; pts.append(tuple(p)); sd.append((d0.x, -.35 - .5 * t, d0.z)); wd.append(1.0 * (1 - t * .55) * min(1, .75 + t * 2))
                a += curl * (.04 + .62 * t * t); p = p + Vector((math.cos(a) * st, -.16 + .2 * t, math.sin(a) * st))
            ribbon(pts, wd, sd, pm, inn)
        strap = leather("#7a5230"); brass = metal("#d9a441", .3)
        on([(-5.0, 3.6), (-3, 4.5), (0, 4.9), (3, 4.5), (5.2, 3.6)], .42, strap, .12)
        for x in (-1.15, 2.4):
            p = surf(x, 4.75); o = disc(p.x, p.z, 1.5, brass, p.y - .35, 1.1, .3); disc(p.x, p.z, 1.08, plain("#143c46", .1, .9), p.y - .85, .3, .1); ball((p.x, p.y - .9, p.z), 1.02, crystal("#3fd0de", "#1fbecc", .25), (1, .25, 1)); ball((p.x - .35, p.y - 1.15, p.z + .4), .26, glow("#ffffff", .8), (1.3, .3, .8))
    elif key == "basalt":
        cm = crystal()
        for q in ((3.2, 4.4, 4.6, .9, .55), (4.4, 3.2, 3.4, .7, 1.0), (2.0, 5.4, 3.2, .6, .2), (-4.0, 3.6, 3.2, .75, -.85), (-4.8, 2.3, 2.3, .55, -1.25), (-4.4, -3.6, 1.9, .5, -2.1), (4.6, -3.9, 1.8, .45, 2.1)): prism(*q, cm, 1)


def main(keys):
    for k in keys:
        for face in ("normal", "zu", "au"):
            build(k, face); lights(22, (0, 2.0)); a = shot(*BOX, PPU); save(outline(grade(a), 4.0), "figur_%s_%s" % (k, face))
            if face == "normal":
                dark_world(); mana_light(1.0); g = shot(*BOX, PPU, 16); L = np.clip(g[..., :3].max(-1) * 1.5, 0, 1) ** 2.4 * (g[..., 3] > .5); out = np.ones_like(g); out[..., 3] = L; save(out, "figur_%s_glanz" % k)
    # Pupille (eigene Ebene: schaut zum Mauszeiger, Irisfarbe = Manafarbe) und Wurzelstreifen für Arme und Beine
    n = 48; y, x = np.mgrid[0:n, 0:n]; q = (np.hypot(x - n / 2 + .5, y - n / 2 + .5)) / (n / 2)
    iris = np.ones((n, n, 4), np.float32); v = .62 + .38 * np.clip((y / n - .2) * 1.3, 0, 1); iris[..., :3] = v[..., None]; iris[..., 3] = np.clip((.97 - q) * 14, 0, 1); save(iris, "auge_iris")
    pu = np.zeros((n, n, 4), np.float32); pu[..., :3] = (.07, .04, .05); pu[..., 3] = np.clip((.62 - q) * 16, 0, 1)
    for cx, cy, r in ((.36, .33, .17), (.66, .66, .075)):
        w = np.clip((r - np.hypot(x / n - cx, y / n - cy)) * 22, 0, 1)[..., None]; pu[..., :3] = pu[..., :3] * (1 - w) + w; pu[..., 3] = np.maximum(pu[..., 3], w[..., 0])
    save(pu, "auge_pupille")


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    main(a or list(F))
