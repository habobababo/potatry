"""Baukasten für die Spielgrafik: Materialien, Formen, Licht und Rendern in Blender (4.2).
Einheit = 1 Spielpixel (halbe Zelle), x nach rechts, z nach oben, Blick entlang +y."""
import bpy, math, os, random
import numpy as np
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "grafik")
MANA, DEEP, LIGHT = "#1fbecc", "#186888", "#befffa"
sc = None


def lin(h):
    h = h.lstrip("#")
    f = lambda v: v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4
    return tuple(f(int(h[i:i + 2], 16) / 255) for i in (0, 2, 4)) + (1,)


def reset():
    global sc
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    _cache.clear()


_cache = {}


class N:
    """Kurzschreibweise für Shader-Knoten"""
    def __init__(s, name, rough=.7, spec=.35):
        s.m = bpy.data.materials.new(name); s.m.use_nodes = True
        s.t = s.m.node_tree; s.b = s.t.nodes["Principled BSDF"]
        s.b.inputs["Roughness"].default_value = rough
        s.b.inputs["Specular IOR Level"].default_value = spec
        s.co = s.n("TexCoord").outputs["Object"]
    def n(s, ty, **k):
        x = s.t.nodes.new("ShaderNode" + ty)
        for q, v in k.items(): setattr(x, q, v)
        return x
    def l(s, o, i): s.t.links.new(o, i)
    def put(s, v, i):
        if hasattr(v, "links"): s.l(v, i)
        else: i.default_value = v
    def math(s, op, x, y=0):
        m = s.n("Math", operation=op); s.put(x, m.inputs[0]); s.put(y, m.inputs[1]); return m.outputs[0]
    def mul(s, x, y): return s.math("MULTIPLY", x, y)
    def add(s, x, y): return s.math("ADD", x, y)
    def inv(s, x): return s.math("SUBTRACT", 1, x)
    def mr(s, v, a0, a1, b0=0, b1=1):
        m = s.n("MapRange", interpolation_type="SMOOTHSTEP"); s.l(v, m.inputs[0])
        for i, q in zip((1, 2, 3, 4), (a0, a1, b0, b1)): m.inputs[i].default_value = q
        return m.outputs[0]
    def mix(s, f, x, y):
        m = s.n("Mix", data_type="RGBA"); s.put(f, m.inputs[0])
        for i, v in ((6, x), (7, y)): s.put(lin(v) if isinstance(v, str) else v, m.inputs[i])
        return m.outputs[2]
    def noise(s, scale, det=4, st=None, rough=.55):
        t = s.n("TexNoise"); t.inputs["Scale"].default_value = scale; t.inputs["Detail"].default_value = det; t.inputs["Roughness"].default_value = rough
        co = s.co
        if st:
            mp = s.n("Mapping"); mp.inputs["Scale"].default_value = st; s.l(co, mp.inputs[0]); co = mp.outputs[0]
        s.l(co, t.inputs["Vector"]); return t.outputs["Fac"]
    def voro(s, scale, feature="F1", co=None, st=None):
        t = s.n("TexVoronoi", feature=feature); t.inputs["Scale"].default_value = scale
        co = co or s.co
        if st:
            mp = s.n("Mapping"); mp.inputs["Scale"].default_value = st; s.l(co, mp.inputs[0]); co = mp.outputs[0]
        s.l(co, t.inputs["Vector"]); return t.outputs["Distance"]
    def xyz(s):
        x = s.n("SeparateXYZ"); s.l(s.co, x.inputs[0]); return x.outputs
    def col(s, c): s.put(lin(c) if isinstance(c, str) else c, s.b.inputs["Base Color"])
    def emit(s, c, f): s.put(lin(c) if isinstance(c, str) else c, s.b.inputs["Emission Color"]); s.put(f, s.b.inputs["Emission Strength"])
    def mana(s, f):
        """leuchtende Ader: im Grundbild dunkel, in der Leucht-Ebene weiß (Farbe gibt das Spiel)"""
        m = s.n("Math", operation="MULTIPLY"); m.name = "manakraft"; s.put(f, m.inputs[0]); m.inputs[1].default_value = 0.0; s.m["mana"] = 1; s.emit("#ffffff", m.outputs[0])
    def bump(s, h, strength=.7, dist=.3):
        b = s.n("Bump"); b.inputs["Strength"].default_value = strength; b.inputs["Distance"].default_value = dist
        s.l(h, b.inputs["Height"]); s.l(b.outputs[0], s.b.inputs["Normal"])


def shade(h, f):
    """f < 0 dunkler, f > 0 heller"""
    h = h.lstrip("#"); v = [int(h[i:i + 2], 16) for i in (0, 2, 4)]
    v = [int(c * (1 + f)) if f < 0 else int(c + (255 - c) * f) for c in v]
    return "#%02x%02x%02x" % tuple(max(0, min(255, c)) for c in v)


def memo(f):
    def g(*a, **k):
        key = (f.__name__, a, tuple(sorted(k.items())))
        if key not in _cache: _cache[key] = f(*a, **k)
        return _cache[key]
    return g


@memo
def plain(c, rough=.6, spec=.4):
    s = N("plain", min(rough, .55), spec); s.col(c); s.b.inputs["Coat Weight"].default_value = .25; return s.m

@memo
def glow(c, f=1.5):
    s = N("glow", .3); s.col(c); s.emit(c, f); return s.m

# Stil „weich“ (18.12.): glatte, leicht glänzende Oberflächen wie Spielzeug, helle Farben, keine Maserung/Rost/Risse

def _soft(s, c, lo=-.16, hi=.14, sc_=.25):
    """sanfter Verlauf von unten (dunkler) nach oben (heller) plus ganz leichtes Wolkenmuster"""
    X, Y, Z = s.xyz(); a = s.noise(sc_, 2)
    k = s.mix(s.mr(a, .3, .7), shade(c, lo * .5), shade(c, hi * .5))
    return k

@memo
def wood(c="#9a6a3a", st=(.35, 1, 2.2), sc_=.55):
    """lackiertes Holz: glatt, nur feine helle Streifen in Faserrichtung"""
    c = shade(c, .18); s = N("holz", .42, .45); b = s.noise(sc_ * 1.4, 2, st, .4)
    k = s.mix(s.mul(s.mr(b, .45, .62), .22), _soft(s, c), shade(c, .2)); s.col(k)
    s.b.inputs["Coat Weight"].default_value = .35; s.b.inputs["Coat Roughness"].default_value = .3; return s.m

@memo
def metal(c="#8c94a6", rough=.38, rust=0.0):
    c = shade(c, .12); s = N("metall", .28, .6); s.b.inputs["Metallic"].default_value = .25
    s.col(_soft(s, c, -.2, .2)); s.b.inputs["Coat Weight"].default_value = .5; s.b.inputs["Coat Roughness"].default_value = .2; return s.m

@memo
def stone(c="#6d6779", sc_=.45):
    c = shade(c, .2); s = N("stein", .62, .3); s.col(_soft(s, c, -.25, .2, sc_ * .6)); s.b.inputs["Coat Weight"].default_value = .15; return s.m

@memo
def leather(c="#b98a4e"):
    c = shade(c, .15); s = N("leder", .5, .35); s.col(_soft(s, c)); s.b.inputs["Coat Weight"].default_value = .25; return s.m

@memo
def cloth(c):
    s = N("stoff", .8, .15); s.col(_soft(s, shade(c, .08), -.12, .1)); s.b.inputs["Sheen Weight"].default_value = .5; return s.m

@memo
def bark(c="#a97a48", dark=None):
    c = shade(c, .15); s = N("rinde", .55, .3); s.col(_soft(s, c, -.25, .15, .5)); s.b.inputs["Coat Weight"].default_value = .2; return s.m

@memo
def crystal(c="#2bc4d6", e="#12a0b8", f=.7):
    s = N("kristall", .1, .7); s.col(shade(c, .35)); s.emit(e, f * .7); s.b.inputs["Coat Weight"].default_value = .8
    s.b.inputs["Transmission Weight"].default_value = .25; return s.m

@memo
def leafmat(c0="#4d8a35", c1="#9ccf57", v="#d3ee93", gl=0.0):
    s = N("blatt", .42, .5); s.co = s.n("TexCoord").outputs["UV"]; U, V, _ = s.xyz()
    av = s.math("ABSOLUTE", s.math("SUBTRACT", V, .5)); rib = s.inv(s.mr(av, .015, .05))
    side = s.math("FRACT", s.math("SUBTRACT", s.mul(U, 6), s.mul(av, 4))); sr = s.inv(s.mr(s.math("ABSOLUTE", s.math("SUBTRACT", side, .5)), .04, .12))
    vein = s.math("MAXIMUM", rib, s.mul(sr, .55)); s.col(s.mix(vein, s.mix(U, c0, c1), v))
    if gl: s.emit(MANA, s.mul(vein, gl))
    return s.m


# ---------------------------------------------------------------- Formen

def link(me, ma, name="o", smooth=True):
    o = bpy.data.objects.new(name, me); sc.collection.objects.link(o)
    if ma: me.materials.append(ma)
    if smooth and hasattr(me, "polygons"):
        for f in me.polygons: f.use_smooth = True
    return o

def _bevel(o, w, seg=3):
    if w:
        b = o.modifiers.new("b", "BEVEL"); b.width = w; b.segments = seg; b.limit_method = "ANGLE"; b.angle_limit = math.radians(35)
        for f in o.data.polygons: f.use_smooth = True
        n = o.modifiers.new("n", "WEIGHTED_NORMAL"); n.keep_sharp = False
    return o

def poly(pts, ma, y=0, d=2, bev=.35):
    """ausgezogenes Vieleck, Vorderseite bei y - d/2"""
    ar = sum(pts[i][0] * pts[(i + 1) % len(pts)][1] - pts[(i + 1) % len(pts)][0] * pts[i][1] for i in range(len(pts)))
    if ar < 0: pts = pts[::-1]
    n = len(pts); V = [(p[0], y - d / 2, p[1]) for p in pts] + [(p[0], y + d / 2, p[1]) for p in pts]
    F = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]
    me = bpy.data.meshes.new("p"); me.from_pydata(V, [], F); me.update()
    return _bevel(link(me, ma, smooth=False), bev)

def box(x0, z0, x1, z1, ma, y=0, d=4, bev=.35):
    return poly([(x0, z0), (x1, z0), (x1, z1), (x0, z1)], ma, y, d, bev)

def disc(x, z, r, ma, y=0, d=2, bev=.3, n=32):
    return poly([(x + r * math.cos(i * math.tau / n), z + r * math.sin(i * math.tau / n)) for i in range(n)], ma, y, d, bev)

def ball(p, r, ma, s=(1, 1, 1), rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=40, ring_count=24, radius=r, location=p); o = bpy.context.object
    o.scale = s; o.rotation_euler = rot
    for f in o.data.polygons: f.use_smooth = True
    o.data.materials.append(ma); return o

def curve(pts, rad, ma, res=8):
    if not isinstance(rad, (list, tuple)): rad = [rad] * len(pts)
    pts = [p if len(p) == 3 else (p[0], 0, p[1]) for p in pts]
    c = bpy.data.curves.new("c", "CURVE"); c.dimensions = "3D"; c.bevel_depth = 1; c.bevel_resolution = 5; c.use_fill_caps = True
    sp = c.splines.new("NURBS"); sp.points.add(len(pts) - 1); sp.use_endpoint_u = True; sp.order_u = min(3, len(pts)); sp.resolution_u = res
    for i, p in enumerate(pts): sp.points[i].co = (*p, 1); sp.points[i].radius = rad[i]
    c.materials.append(ma); o = bpy.data.objects.new("c", c); sc.collection.objects.link(o); return o

def rock(x, z, r, ma, y=0, seed=0, s=(1, 1, 1), rough=.35, sub=3, flat=False):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub, radius=1, location=(x, y, z)); o = bpy.context.object
    for v in o.data.vertices:
        d = v.co.normalized(); k = 1 + rough * noise.noise(d * 1.4 + Vector((seed * 7.3, seed, 0))) + rough * .4 * noise.noise(d * 3.5 + Vector((seed, 4, 2)))
        v.co = Vector((d.x * r * k * s[0], d.y * r * k * s[1], d.z * r * k * s[2]))
    for f in o.data.polygons: f.use_smooth = not flat
    o.data.materials.append(ma); return o

def prism(x, z, L, r, an, ma, y=0, tip=.28):
    e = bpy.data.objects.new("e", None); sc.collection.objects.link(e)
    for r1, r2, dep, at in ((r, r * .78, L * (1 - tip), L * (1 - tip) / 2), (r * .78, 0, L * tip, L * (1 - tip / 2))):
        bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=r1, radius2=r2, depth=dep, location=(0, 0, at)); o = bpy.context.object; o.data.materials.append(ma); o.parent = e
    e.location = (x, y, z); e.rotation_euler = (math.radians(12), an, .4); return e

def leaf(base, ang, L, W, bend, ma):
    n, k = 24, 12; V, F, UV = [], [], []; base = Vector(base)
    for i in range(n + 1):
        u = i / n; w = W * math.sin(math.pi * u ** .72) ** .85 if 0 < u < 1 else 0; l = u * L; h = math.sin(u * 1.9) * bend
        for j in range(k + 1):
            v = j / k * 2 - 1; oz = v * w * .5
            V.append(base + Vector((l * math.cos(ang) - (h + abs(v) * w * .12 + oz * .75) * math.sin(ang), -.2 + oz * .65, l * math.sin(ang) + (h + oz * .75) * abs(math.cos(ang)) + abs(v) * w * .1))); UV.append((u, j / k))
    for i in range(n):
        for j in range(k): q = i * (k + 1) + j; F.append((q, q + 1, q + k + 2, q + k + 1))
    me = bpy.data.meshes.new("b"); me.from_pydata(V, [], F); uv = me.uv_layers.new()
    for p in me.polygons:
        for li in p.loop_indices: uv.data[li].uv = UV[me.loops[li].vertex_index]
    o = link(me, ma); so = o.modifiers.new("s", "SOLIDIFY"); so.thickness = .12; return o


def ribbon(pts, wid, side, outer, inner, th=.16):
    """flaches Band entlang pts; side = Breitenrichtung je Punkt, außen Schale, innen Fleisch"""
    n = len(pts); V, F = [], []; K = 6
    for i, p in enumerate(pts):
        p = Vector(p); s = Vector(side[i]).normalized(); t = (Vector(pts[min(i + 1, n - 1)]) - Vector(pts[max(i - 1, 0)])).normalized(); no = t.cross(s).normalized()
        for j in range(K + 1):
            v = j / K * 2 - 1; V.append(p + s * v * wid[i] - no * (v * v) * wid[i] * .28)
    for i in range(n - 1):
        for j in range(K): q = i * (K + 1) + j; F.append((q, q + 1, q + K + 2, q + K + 1))
    me = bpy.data.meshes.new("r"); me.from_pydata([tuple(v) for v in V], [], F); me.update(); o = link(me, outer); me.materials.append(inner)
    so = o.modifiers.new("s", "SOLIDIFY"); so.thickness = th; so.offset = 0; so.material_offset = 1; so.material_offset_rim = 1
    u = o.modifiers.new("u", "SUBSURF"); u.levels = u.render_levels = 2; return o


# ---------------------------------------------------------------- Licht, Rendern, Nachbearbeitung

def lights(size, at=(0, 0), k=1.0):
    """weiches, helles Licht passend zur Bildgröße (in Einheiten)"""
    f = size / 22.0; c = Vector((at[0], 0, at[1]))
    def area(loc, en, col, sz):
        l = bpy.data.lights.new("l", "AREA"); l.energy = en * f * f * k; l.color = lin(col)[:3]; l.size = sz * f
        o = bpy.data.objects.new("l", l); o.location = c + Vector(loc) * f; o.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler(); sc.collection.objects.link(o)
    area((-10, -18, 16), 6200, "#fff6e8", 16); area((14, -8, 2), 1400, "#cfe8ff", 14); area((4, 14, 14), 3000, "#ffe1c8", 10)
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = lin("#d8d0f0"); w.node_tree.nodes["Background"].inputs[1].default_value = .7

def shot(x0, z0, x1, z1, ppu, spp=40):
    """Ausschnitt in Einheiten rendern -> numpy RGBA (oben zuerst), nicht vormultipliziert"""
    W, H = round((x1 - x0) * ppu), round((z1 - z0) * ppu)
    cd = bpy.data.cameras.new("c"); cd.type = "ORTHO"; cd.ortho_scale = max(x1 - x0, z1 - z0); cd.clip_end = 2000
    o = bpy.data.objects.new("c", cd); o.location = ((x0 + x1) / 2, -300, (z0 + z1) / 2); o.rotation_euler = (math.pi / 2, 0, 0); sc.collection.objects.link(o); sc.camera = o
    sc.render.engine = "CYCLES"; sc.cycles.samples = spp; sc.cycles.use_denoising = True; sc.cycles.max_bounces = 5
    sc.render.film_transparent = True; sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x, sc.render.resolution_y = W, H; sc.render.resolution_percentage = 100
    p = os.path.join(bpy.app.tempdir, "r.png"); sc.render.filepath = p; bpy.ops.render.render(write_still=True)
    im = bpy.data.images.load(p); im.colorspace_settings.name = "Non-Color"; a = np.array(im.pixels[:], dtype=np.float32).reshape(H, W, 4)[::-1].copy(); bpy.data.images.remove(im)
    return a

def grade(a, sat=1.08, con=1.04, gain=1.02):
    c = a[..., :3]; g = c.mean(-1, keepdims=True); c = g + (c - g) * sat; c = (c - .42) * con + .42
    a = a.copy(); a[..., :3] = np.clip(c * gain, 0, 1); return a

def outline(a, r, col=None, strength=1.0, dark=.45):
    """Umriss unter das Bild legen: ohne col in einer dunkleren Fassung der angrenzenden Farbe"""
    r = r * .85; R = int(math.ceil(r)); H0, W0 = a.shape[:2]; a = np.pad(a, ((R, R), (R, R), (0, 0))); al = a[..., 3]
    m = np.zeros_like(al); cc = np.zeros(a.shape[:2] + (3,), np.float32)
    for dy in range(-R, R + 1):
        for dx in range(-R, R + 1):
            w = np.clip(r + .5 - math.hypot(dx, dy), 0, 1)
            if w <= 0: continue
            sh = np.roll(np.roll(a, dy, 0), dx, 1); v = sh[..., 3] * w; better = v > m
            m = np.where(better, v, m); cc = np.where(better[..., None], sh[..., :3], cc)
    m *= strength
    c = np.array([int(col[i:i + 2], 16) / 255 for i in (1, 3, 5)]) if col else cc * dark
    out = np.zeros_like(a); A = al + m * (1 - al); out[..., 3] = A
    out[..., :3] = (a[..., :3] * al[..., None] + c * (m * (1 - al))[..., None]) / np.maximum(A, 1e-4)[..., None]
    return out[R:R + H0, R:R + W0]

def save(a, name):
    H, W = a.shape[:2]; a = a.copy(); a[a[..., 3] < .004] = 0
    im = bpy.data.images.new("o", W, H, alpha=True); im.pixels = np.clip(a, 0, 1)[::-1].astype(np.float32).ravel(); im.filepath_raw = os.path.join(OUT, name + ".png"); im.file_format = "PNG"; im.save(); bpy.data.images.remove(im)
    print("GRAFIK", name, W, H, flush=True)

def mana_light(f):
    """Leuchten der Adern ein- oder ausschalten (Materialien mit m["mana"])"""
    for m in bpy.data.materials:
        if m.get("mana"):
            for n in m.node_tree.nodes:
                if n.name == "manakraft": n.inputs[1].default_value = f


def dark_world():
    """nur noch Leuchtendes ist zu sehen (für die Leucht-Ebene)"""
    for o in list(sc.objects):
        if o.type == "LIGHT": bpy.data.objects.remove(o)
    sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0
