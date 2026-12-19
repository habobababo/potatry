"""Szenenbilder für Hauptmenü und Ladebildschirme (Cycles, perspektivisch, 1920x1080).
menue_0..5: dasselbe Tal der Mutterpotato in sechs Zeitaltern. laden_0..5: je Zeitalter ein eigener Ort.
Dazu je Menübild menue_N_tiefe: R = Nähe (für die Parallaxe), G = Leuchten (pulsiert im Spiel).
blender -b -P szenen.py -- [menue_0 ...]    ENTWURF=1 klein und schnell, NUR_POST=1 nimmt die Rohdaten aus export/roh_szenen"""
import sys, os, math, random; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, numpy as np
import kit, figuren as FI, maschinen as MA, deko as DE, dinge as DI
from kit import *
E = bool(os.environ.get("ENTWURF")); W, H = (640, 360) if E else (1920, 1080)
ROH = os.path.join(kit.OUT, "..", "export", "roh_szenen"); os.makedirs(ROH, exist_ok=True)
FI.POSE = True
V3 = Vector


# ---------------------------------------------------------------- Bausteine

def setze(f, x, y, z, s=1.0, dreh=0.0, kipp=0.0):
    """f() baut um den Ursprung; alles Neue hängt danach an einem Punkt in der Szene"""
    alt = WARTE[:]; WARTE.clear(); vor = set(kit.sc.objects); f(); kopien_anlegen(); WARTE[:] = alt; neu = [o for o in kit.sc.objects if o not in vor and o.parent is None]
    e = bpy.data.objects.new("e", None); kit.sc.collection.objects.link(e)
    for o in neu: o.parent = e
    e.location = (x, y, z); e.scale = (s, s, s); e.rotation_euler = (0, kipp, dreh); return e

def figur(key, x, y, z, s=1.0, dreh=0.0, mood="normal"):
    def f(): FI.MOOD = mood; FI.SPROSS = True; getattr(FI, key)(FI.F[key])
    return setze(f, x, y, z + 8.7 * s, s, dreh)

def gitter(x0, x1, y0, y1, nx, ny, h, ma):
    X = np.linspace(x0, x1, nx); Y = np.linspace(y0, y1, ny); V = [(x, y, h(x, y)) for y in Y for x in X]
    F = [(j * nx + i, j * nx + i + 1, (j + 1) * nx + i + 1, (j + 1) * nx + i) for j in range(ny - 1) for i in range(nx - 1)]
    me = bpy.data.meshes.new("g"); me.from_pydata(V, [], F); me.update(); return link(me, ma)

def netz(V, F, ma, UV=None):
    me = bpy.data.meshes.new("n"); me.from_pydata(V, [], F); me.update()
    if UV is not None:
        uv = me.uv_layers.new(); idx = np.empty(len(me.loops), np.int32); me.loops.foreach_get("vertex_index", idx); uv.data.foreach_set("uv", np.asarray(UV, np.float32)[idx].ravel())
    me.materials.append(ma)
    for p in me.polygons: p.use_smooth = True
    return me

WARTE = []
def kopie(me, x, y, z, s=1.0, r=0.0, k=(1, 1, 1)):
    """Kopien erst vor dem Rendern anlegen: viele Objekte bremsen jeden bpy.ops-Aufruf"""
    WARTE.append((me, x, y, z, s, r, k))
def kopien_anlegen():
    for me, x, y, z, s, r, k in WARTE: o = bpy.data.objects.new("k", me); o.location = (x, y, z); o.rotation_euler = (0, 0, r); o.scale = (s * k[0], s * k[1], s * k[2]); kit.sc.collection.objects.link(o)
    WARTE.clear()

def grasmat(a, b, gl=0):
    s = N("gras", .6, .2); s.co = s.n("TexCoord").outputs["UV"]; U, V_, _ = s.xyz(); oi = s.n("ObjectInfo").outputs["Random"]
    s.col(s.mix(V_, shade(a, -.25), s.mix(oi, a, b))); s.b.inputs["Subsurface Weight"].default_value = .0
    if gl: s.emit(MANA, s.mul(s.mr(V_, .6, 1), gl))
    return s.m

def bueschel(ma, seed, n=16, h=3.6, b=2.6):
    r = random.Random(seed); V, F, UV = [], [], []
    for _ in range(n):
        a = r.uniform(0, math.tau); d = b * math.sqrt(r.random()) * .5; x, y = d * math.cos(a), d * math.sin(a); hh = h * r.uniform(.5, 1.1); be = r.uniform(.1, .55) * hh; w = r.uniform(.14, .26); s = r.uniform(0, math.tau); i0 = len(V)
        for k in range(5):
            t = k / 4; q = w * (1 - t) ** .7; cx, cy, cz = x + math.cos(a) * be * t * t, y + math.sin(a) * be * t * t, hh * t - .2
            V += [(cx - math.cos(s) * q, cy - math.sin(s) * q, cz), (cx + math.cos(s) * q, cy + math.sin(s) * q, cz)]; UV += [(0, t), (1, t)]
        for k in range(4): F.append((i0 + 2 * k, i0 + 2 * k + 1, i0 + 2 * k + 3, i0 + 2 * k + 2))
    return netz(V, F, ma, UV)

def baum_netze(laub, rinde, seed, hoehe=60, blaetter=5200, r_bl=2.0):
    """Stamm und Krone als zwei Netze, die oft kopiert werden"""
    r = random.Random(seed); ba = []
    for i in range(9): a = i * 2.4 + r.random(); d = hoehe * .22 * math.sqrt(i / 9); ba.append((d * math.cos(a), d * math.sin(a), hoehe * r.uniform(.62, .95) - d * .3, hoehe * r.uniform(.13, .2)))
    V, F, UV = [], [], []
    for i in range(blaetter):
        bx, by, bz, br = ba[i % 9]; n = V3((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 1) + .25)).normalized(); p = V3((bx, by, bz)) + n * br * r.uniform(.72, 1.08)
        t = n.cross(V3((r.random() - .5, r.random() - .5, 1))).normalized(); q = (n * .55 + t * r.uniform(-1, 1) + V3((0, 0, -.35))).normalized(); u = q.cross(n).normalized(); L = r_bl * r.uniform(.7, 1.3); w = L * .34; k = len(V); hell = min(1, max(0, (p.z / hoehe - .5) * 1.6 + r.uniform(-.15, .15)))
        V += [p, p + q * L * .5 + u * w, p + q * L + n * -.2, p + q * L * .5 - u * w]; F += [(k, k + 1, k + 2, k + 3)]; UV += [(0, hell)] * 4
    krone = netz(V, F, laub, UV); vor = set(kit.sc.objects)
    curve([(0, 0, -3), (hoehe * .02, 0, hoehe * .2), (-hoehe * .015, 0, hoehe * .45), (0, 0, hoehe * .72)], [hoehe * .05, hoehe * .034, hoehe * .028, hoehe * .012], rinde)
    for i in range(5): b = ba[i + 2]; curve([(0, 0, hoehe * (.3 + .05 * i)), (b[0] * .5, b[1] * .5, hoehe * .52), b[:3]], [hoehe * .018, hoehe * .012, hoehe * .005], rinde, 4)
    for i in range(5): a = i * 1.3; curve([(0, 0, hoehe * .05), (math.cos(a) * hoehe * .06, math.sin(a) * hoehe * .06, hoehe * .015), (math.cos(a) * hoehe * .12, math.sin(a) * hoehe * .12, -2)], [hoehe * .03, hoehe * .02, hoehe * .006], rinde, 4)
    neu = [o for o in kit.sc.objects if o not in vor]; dg = bpy.context.evaluated_depsgraph_get(); st = []
    for o in neu: st.append(bpy.data.meshes.new_from_object(o.evaluated_get(dg))); bpy.data.objects.remove(o)
    return [krone] + st

def baum(nz, x, y, z, s=1.0, r=0.0):
    for me in nz: kopie(me, x, y, z, s, r)

def laubmat(c0, c1, gl=0):
    s = N("laub", .55, .3); s.co = s.n("TexCoord").outputs["UV"]; U, V_, _ = s.xyz(); oi = s.n("ObjectInfo").outputs["Random"]; k = s.mix(V_, c0, c1); s.col(s.mix(s.mul(oi, .35), k, shade(c1, .12)))
    if gl: s.emit(MANA, s.mul(V_, gl))
    tr = s.n("BsdfTranslucent"); tr.inputs[0].default_value = lin(shade(c1, .1)); mi = s.n("MixShader"); mi.inputs[0].default_value = .35; out = s.t.nodes["Material Output"]; s.l(s.b.outputs[0], mi.inputs[1]); s.l(tr.outputs[0], mi.inputs[2]); s.l(mi.outputs[0], out.inputs[0]); return s.m

def wiesemat(g0, g1, erde="#6b4527"):
    s = N("wiese", .95, .1); a = s.noise(.05, 6, None, .65); b = s.noise(.6, 4); k = s.mix(s.mr(a, .35, .65), g0, g1); ge = s.n("NewGeometry"); x = s.n("SeparateXYZ"); s.l(ge.outputs["Normal"], x.inputs[0]); st = s.inv(s.mr(x.outputs[2], .68, .86))
    s.col(s.mix(st, k, s.mix(b, shade(erde, -.3), shade(erde, .15)))); s.bump(b, .6, .6); return s.m

def felsmat(c, rauh=.9, gl=0, sc_=.06, moos=None):
    s = N("fels", rauh, .3); a = s.noise(sc_, 8, (1, 1, 2.4), .62); b = s.noise(sc_ * 6, 6); r = s.voro(sc_ * 2.2, "DISTANCE_TO_EDGE"); ri = s.inv(s.mr(r, .0, .05))
    k = s.mix(s.mr(a, .3, .7), shade(c, -.42), shade(c, .22)); k = s.mix(s.mul(ri, .6), k, shade(c, -.65))
    if moos: ge = s.n("NewGeometry"); x = s.n("SeparateXYZ"); s.l(ge.outputs["Normal"], x.inputs[0]); k = s.mix(s.mul(s.mr(x.outputs[2], .45, .8), s.mr(a, .3, .55)), k, moos)
    s.col(k); s.bump(s.add(s.mul(a, 1.5), s.mul(b, .5)), .9, 3.0)
    if gl: v = s.voro(sc_ * 1.1, "DISTANCE_TO_EDGE"); s.emit(CY, s.mul(s.mul(s.inv(s.mr(v, .0, .035)), s.mr(a, .42, .6)), gl))
    return s.m

CY = "#35dfe8"
def kristallmat(c="#5fe6ee", e=CY, f=.9):
    s = N("kr", .08, .7); lw = s.n("LayerWeight"); lw.inputs[0].default_value = .4; s.col(s.mix(lw.outputs[1], shade(c, -.3), shade(c, .45))); X, Y, Z = s.xyz(); a = s.noise(.25, 3)
    s.emit(s.mix(lw.outputs[1], e, shade(e, .5)), s.mul(s.mr(a, .2, .8, .35, 1.2), f)); s.b.inputs["Coat Weight"].default_value = 1; return s.m

def druse(x, y, z, s, ma, seed=0, n=9):
    r = random.Random(seed)
    for i in range(n):
        a = r.uniform(0, math.tau); k = i / n; L = s * (1 - .62 * k) * r.uniform(.85, 1.1); nei = (.1 + .75 * k) * r.uniform(.7, 1)
        for r1, r2, dep, at in ((L * .13, L * .105, L * .72, L * .36), (L * .105, 0, L * .28, L * .86)):
            bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=r1, radius2=r2, depth=dep, location=(0, 0, 0)); o = bpy.context.object; o.data.materials.append(ma); d = V3((math.sin(nei) * math.cos(a), math.sin(nei) * math.sin(a), math.cos(nei))); o.rotation_euler = d.to_track_quat("Z", "Y").to_euler(); o.location = V3((x, y, z - s * .05)) + d * at

def fbm(x, y, o=5, s=0.0):
    v, a = 0.0, .5
    for i in range(o): v += a * noise.noise(V3((x, y, s + i * 7.1))); x *= 2.03; y *= 2.03; a *= .5
    return v

def berge(y0, tiefe, hoehe, schnee=.45, seed=0, c="#5d6a86", nx=420, ny=110, breit=2600):
    def h(x, y):
        t = (y - y0) / tiefe; v, a, g, u, w = 0, .55, 1, x / 300 + .25 * noise.noise(V3((x / 200, y / 200, 5 + seed))), y / 300
        for i in range(6): q = 1 - abs(noise.noise(V3((u, w, seed + i * 3.3)))) * 1.9; q = max(0, q); v += q * a * g; g = min(1, q * 1.2); a *= .46; u *= 2.03; w *= 2.03
        return -20 + hoehe * max(0, v - .12) * min(1, t * 1.8 + .08)
    s = N("berg", .9, .2); ge = s.n("NewGeometry"); x = s.n("SeparateXYZ"); s.l(ge.outputs["Normal"], x.inputs[0]); X, Y, Z = s.xyz(); a = s.noise(.02, 6); m = s.mul(s.mr(s.add(Z, s.mul(a, hoehe * .3)), hoehe * (schnee + .05), hoehe * (schnee + .22)), s.mr(x.outputs[2], .38, .62)); s.col(s.mix(m, s.mix(s.mr(a, .35, .65), shade(c, -.25), shade(c, .12)), "#f4f7ff")); s.bump(s.noise(.06, 6), .8, 6)
    gitter(-breit / 2, breit / 2, y0, y0 + tiefe, nx, ny, h, s.m)


# ---------------------------------------------------------------- Licht, Kamera, Rendern

def sonne(richtung, kraft, farbe, weich=2.5):
    l = bpy.data.lights.new("s", "SUN"); l.energy = kraft; l.color = lin(farbe)[:3]; l.angle = math.radians(weich); o = bpy.data.objects.new("s", l); o.rotation_euler = (-V3(richtung)).to_track_quat("-Z", "Y").to_euler(); kit.sc.collection.objects.link(o)
def punkt(x, y, z, kraft, farbe, r=3):
    l = bpy.data.lights.new("p", "POINT"); l.energy = kraft; l.color = lin(farbe)[:3]; l.shadow_soft_size = r; o = bpy.data.objects.new("p", l); o.location = (x, y, z); kit.sc.collection.objects.link(o)
def flaeche(loc, ziel, kraft, farbe, gr):
    l = bpy.data.lights.new("f", "AREA"); l.energy = kraft; l.color = lin(farbe)[:3]; l.size = gr; o = bpy.data.objects.new("f", l); o.location = loc; o.rotation_euler = (V3(ziel) - V3(loc)).to_track_quat("-Z", "Y").to_euler(); kit.sc.collection.objects.link(o)
def umwelt(oben, unten, kraft):
    w = bpy.data.worlds.new("w"); kit.sc.world = w; w.use_nodes = True; t = w.node_tree; bg = t.nodes["Background"]; g = t.nodes.new("ShaderNodeTexCoord"); x = t.nodes.new("ShaderNodeSeparateXYZ"); m = t.nodes.new("ShaderNodeMapRange"); m.inputs[1].default_value = -.15; m.inputs[2].default_value = .7; mi = t.nodes.new("ShaderNodeMix"); mi.data_type = "RGBA"
    t.links.new(g.outputs["Generated"], x.inputs[0]); t.links.new(x.outputs[2], m.inputs[0]); t.links.new(m.outputs[0], mi.inputs[0]); mi.inputs[6].default_value = lin(unten); mi.inputs[7].default_value = lin(oben); t.links.new(mi.outputs[2], bg.inputs[0]); bg.inputs[1].default_value = kraft
def kamera(loc, ziel, fov, blende=0.0, fokus=None):
    c = bpy.data.cameras.new("c"); c.angle = math.radians(fov); c.clip_end = 20000; c.clip_start = 1; o = bpy.data.objects.new("c", c); o.location = loc; o.rotation_euler = (V3(ziel) - V3(loc)).to_track_quat("-Z", "Y").to_euler(); kit.sc.collection.objects.link(o); kit.sc.camera = o
    if blende: c.dof.use_dof = True; c.dof.focus_distance = (V3(fokus or ziel) - V3(loc)).length; c.dof.aperture_fstop = 1; c.sensor_width = 36; c.lens_unit = "FOV"; c.dof.aperture_fstop = c.lens / 1000.0 / (2 * blende)

def rendern(name, spp):
    kopien_anlegen(); sc = kit.sc; sc.render.engine = "CYCLES"; cy = sc.cycles; cy.samples = 14 if E else spp; cy.use_adaptive_sampling = True; cy.adaptive_threshold = .04; cy.use_denoising = True; cy.denoising_input_passes = "RGB_ALBEDO_NORMAL"; cy.max_bounces = 5; cy.diffuse_bounces = 3; cy.sample_clamp_indirect = 4; cy.caustics_reflective = cy.caustics_refractive = False
    sc.render.film_transparent = True; sc.view_settings.view_transform = "Standard"; sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = W, H, 100
    vl = sc.view_layers[0]; vl.use_pass_mist = True; sc.world.mist_settings.start = 0; sc.world.mist_settings.depth = 3000; sc.world.mist_settings.falloff = "LINEAR"; vl.use_pass_emit = True; sc.use_nodes = True; t = sc.node_tree; t.nodes.clear(); rl = t.nodes.new("CompositorNodeRLayers"); of = t.nodes.new("CompositorNodeOutputFile"); of.base_path = bpy.app.tempdir; of.format.file_format = "OPEN_EXR"; of.format.color_depth = "32"; of.format.color_mode = "RGBA"; of.file_slots.clear()
    for s, q in (("bild", "Image"), ("tiefe", "Mist"), ("glut", "Emit")): of.file_slots.new(s); t.links.new(rl.outputs[q], of.inputs[s])
    cn = t.nodes.new("CompositorNodeComposite"); t.links.new(rl.outputs["Image"], cn.inputs[0]); bpy.ops.render.render()
    def lies(n): im = bpy.data.images.load(os.path.join(bpy.app.tempdir, n + "0001.exr")); im.colorspace_settings.name = "Non-Color"; a = np.array(im.pixels[:], np.float32).reshape(H, W, 4)[::-1].copy(); bpy.data.images.remove(im); return a
    np.savez(os.path.join(ROH, name + ("_e" if E else "") + ".npz"), bild=lies("bild").astype(np.float16), tiefe=lies("tiefe")[..., 0].astype(np.float32), glut=lies("glut")[..., :3].astype(np.float16))


# ---------------------------------------------------------------- Nachbearbeitung (numpy): Himmel, Dunst, Strahlen, Glühen

def gauss(a, r):
    r *= W / 1920; ph = int(min(H, r * 3)) + 1; pw = int(min(W, r * 3)) + 1; b = np.pad(a, ((ph, ph), (pw, pw)) + ((0, 0),) * (a.ndim - 2), mode="edge")
    fy = np.fft.fftfreq(b.shape[0])[:, None]; fx = np.fft.rfftfreq(b.shape[1])[None]; g = np.exp(-2 * (math.pi * r) ** 2 * (fx * fx + fy * fy)); g = g[..., None] if a.ndim == 3 else g
    return np.fft.irfft2(np.fft.rfft2(b, axes=(0, 1)) * g, s=b.shape[:2], axes=(0, 1))[ph:-ph, pw:-pw].astype(np.float32)
def sm(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def rausch(u, v, seed):
    g = np.random.default_rng(seed).random((256, 256)).astype(np.float32); i, j = np.floor(u).astype(int), np.floor(v).astype(int); fx, fy = u - i, v - j; fx = fx ** 3 * (fx * (fx * 6 - 15) + 10); fy = fy ** 3 * (fy * (fy * 6 - 15) + 10); q = lambda a, b: g[(j + b) % 256, (i + a) % 256]
    return (q(0, 0) * (1 - fx) + q(1, 0) * fx) * (1 - fy) + (q(0, 1) * (1 - fx) + q(1, 1) * fx) * fy
def wolken(u, v, seed, o=7):
    s, a = 0, .5
    for i in range(o): s = s + a * rausch(u * 2.03 ** i + i * 11.3, v * 2.03 ** i + i * 5.7, seed + i); a *= .52
    return s
def L3(h): return np.array(lin(h)[:3], np.float32)

def himmel(p):
    y, x = np.mgrid[0:H, 0:W].astype(np.float32); x = x / H; y = y / H; asp = W / H; hz = p["horizont"]; t = np.clip(y / hz, 0, 1.2)[..., None]; c = L3(p["oben"]) * (1 - sm(0, .62, t)) + L3(p["mitte"]) * (sm(0, .62, t) - sm(.55, 1.0, t)) + L3(p["unten"]) * sm(.55, 1.0, t)
    sx, sy = p["sonne"][0] * asp, p["sonne"][1]; d = np.hypot(x - sx, y - sy)
    if p.get("sterne"):
        r = np.random.default_rng(4); n = np.zeros((H, W), np.float32); k = int(1500 * p["sterne"]); yy, xx = r.integers(0, H, k), r.integers(0, W, k); n[yy, xx] = r.random(k) ** 5 * 5 + .25; st = n + gauss(n, 1.1) * 5 + gauss(n ** 1.5, 6) * 26
        c = c + (st * sm(hz * 1.1, hz * .35, y))[..., None] * L3("#dfeaff") * (.16 if E else .55)
    if p.get("nebel"):
        a = wolken(x * 1.6 + 3, y * 2.2 + x * 1.1, 21); b = wolken(x * 2.2 + 8, y * 3 + x * 1.5, 31); q = sm(.46, .72, a) * sm(.28, .0, np.abs(y + x * .36 - .62 * 1)) ; c = c + (q * p["nebel"])[..., None] * (L3("#6b4be0") * .5 + (sm(.4, .7, b))[..., None] * L3("#36d0dc") * .55)
    if p.get("aurora"):
        for i, (f, ho, fa) in enumerate(((1.3, .30, "#2ee6c8"), (1.9, .22, "#38b6ff"), (1.1, .38, "#8a6bff"))):
            w = ho + .07 * np.sin(x * f * 2.4 + i * 2) + .05 * np.sin(x * f * 5.1 + i) + .03 * (rausch(x * 5, x * 0 + i, 51) - .5); u = w - y; s = np.where(u > 0, np.exp(-np.maximum(u, 0) * 7), np.exp(np.minimum(u, 0) * 60)); st = .45 + .55 * rausch(x * 34 + i * 9, y * 1.2, 60 + i); c = c + (s * st * p["aurora"])[..., None] * L3(fa)
    for m in p.get("monde", ()):
        mx, my, mr, fa, fb = m[0] * asp, m[1], m[2], m[3], m[4]; u, v = (x - mx) / mr, (y - my) / mr; q = u * u + v * v; z = np.sqrt(np.clip(1 - q, 0, 1)); li = np.clip(-u * .62 - v * .5 + z * .55, 0, 1); n = wolken(u * 2.2 + z * 1.1 + 5, v * 3.6 + 9, int(mr * 1000)); rim = sm(0, 1, 1 - z) ** 2
        k = L3(fa) * (1 - sm(.4, .6, n)[..., None]) + L3(fb) * sm(.4, .6, n)[..., None]; k = k * (li * 1.15 + .03)[..., None] + (rim * li)[..., None] * L3("#bfe6ff") * .6; ma = sm(1.0, .985, np.sqrt(q))[..., None]; c = c * (1 - ma) + k * ma; c = c + (np.exp(-np.maximum(np.sqrt(q) - 1, 0) * 5) * (1 - ma[..., 0]) * .16)[..., None] * L3(fb)
    if p.get("wolken"):
        def dichte(dx, dy): yy = (y + dy) ; q = np.maximum(.06, hz * 1.06 - yy); u = (x + dx - asp / 2) / q * .30 + 4; v = .5 / q; return sm(.50, .70, wolken(u * 1.9, v * 2.3, p.get("wseed", 70)) + .03)
        d0 = dichte(0, 0); hin = np.maximum(d, .05); l = np.clip((d0 - dichte((sx - x) / hin * .03, (sy - y) / hin * .03)) * 1.1 + .55, 0, 1.25); w = d0 * p["wolken"] * sm(1.03, .80, t[..., 0]); c = c * (1 - w[..., None]) + w[..., None] * (L3(p["wdunkel"]) * (1 - l[..., None]) + L3(p["whell"]) * l[..., None])
    s = p.get("skraft", 1.0); c = c + (np.exp(-d * 2.6) * .55 * s + np.exp(-d * 9) * .9 * s)[..., None] * L3(p["sfarbe"])
    if p.get("scheibe"): c = c + (sm(p["scheibe"], p["scheibe"] * .8, d) * 5 * s)[..., None] * L3(p["sfarbe"])
    return c

def fertig(name, p):
    z = np.load(os.path.join(ROH, name + ("_e" if E else "") + ".npz")); b = z["bild"].astype(np.float32); ti = z["tiefe"]; gl = np.clip(z["glut"].astype(np.float32), 0, 12); al = np.clip(b[..., 3:], 0, 1); c = b[..., :3]; ti = np.clip((ti - (1 - al[..., 0])) / np.maximum(al[..., 0], .02), 0, 1) * 3000
    y, x = np.mgrid[0:H, 0:W].astype(np.float32)
    if "oben" in p: hi = himmel(p)
    else: hi = np.zeros_like(c) + L3(p["wand"])
    # Dunst nach Entfernung, in Sonnennähe heller
    q = (1 - np.exp(-np.maximum(ti - p.get("dab", 200), 0) / p["dunst"]))[..., None] * p.get("dmax", .92); sx, sy = p["sonne"][0] * W, p["sonne"][1] * H; nah = np.exp(-np.hypot(x - sx, y - sy) / H * 2.2)[..., None]; df = L3(p["dfarbe"]) * (1 - nah) + L3(p["sfarbe"]) * nah * p.get("dsonne", 1.0)
    vord = c / np.maximum(al, 1e-3) * (1 - q) + df * q; c = hi * (1 - al) + vord * al
    # Lichtstrahlen: radialer Schleier des hellen Himmels
    if p.get("strahlen"):
        k = 4; m = (np.minimum(hi, 3).mean(-1) * (1 - al[..., 0]))[::k, ::k] if "oben" in p else gauss((np.clip(c.mean(-1) - .5, 0, 2)), 2)[::k, ::k]; hh, ww = m.shape; yy, xx = np.mgrid[0:hh, 0:ww].astype(np.float32); s = np.zeros_like(m); g = 1.0; gs = 0; px, py = sx / k, sy / k
        for i in range(70): f = 1 - i / 70 * .85; u = np.clip(px + (xx - px) * f, 0, ww - 1.01); v = np.clip(py + (yy - py) * f, 0, hh - 1.01); i0, j0 = u.astype(int), v.astype(int); s += m[j0, i0] * g; gs += g; g *= .965
        s = np.repeat(np.repeat(s / gs, k, 0), k, 1)[:H, :W]; c = c + (gauss(s, 8))[..., None] * L3(p["sfarbe"]) * p["strahlen"]
    if p.get("bodennebel"): f = sm(p["nebelhoehe"], p["nebelhoehe"] + .10, y / H) * sm(p["nebelhoehe"] + .34, p["nebelhoehe"] + .12, y / H) * sm(190, 460, ti) * (.35 + .9 * wolken(x / H * 2.2, y / H * 8, 91)); f = np.clip(f * p["bodennebel"], 0, .85)[..., None]; c = c * (1 - f) + df * 1.05 * f
    # Glühen
    hel = np.clip(c - .85, 0, 4) + gl * .5 * al; c = c + gauss(hel, 6) * .30 + gauss(hel, 24) * .26 + gauss(hel, 90) * .20 * p.get("gluehen", 1)
    # Tonwert, Farbe, Rand
    c = c * p.get("belichtung", 1.0); c = c * (1 + c * .12) / (1 + c * .42) * 1.22; c = np.clip(c, 0, 1); c = np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055); g = c.mean(-1, keepdims=True); c = g + (c - g) * p.get("satt", 1.16); c = c + (c - .5) * .10 * (1 - np.abs(c - .5) * 1.4)
    r = np.hypot((x / W - .5) * 1.06, (y / H - .5)); c = c * (1 - .38 * sm(.36, .78, r))[..., None]; c = np.clip(c + np.random.default_rng(1).normal(0, .0035, (H, W, 1)), 0, 1).astype(np.float32)
    def sichern(a, n, qual, w=W, h=H):
        im = bpy.data.images.new("o", w, h, alpha=False); v = np.ones((h, w, 4), np.float32); v[..., :3] = a; im.colorspace_settings.name = "Non-Color"; im.pixels = v[::-1].ravel(); s = bpy.context.scene; s.render.image_settings.file_format = "WEBP"; s.render.image_settings.color_mode = "RGB"; s.render.image_settings.quality = qual; s.view_settings.view_transform = "Raw"
        pf = os.path.join(ROH if E else kit.OUT, n + (".png" if E else ".webp")); im.filepath_raw = pf; im.file_format = "PNG" if E else "WEBP"; im.save(quality=qual) if not E else im.save(); bpy.data.images.remove(im); print("SZENE", pf, flush=True)
    sichern(c, name, 90)
    if name.startswith("menue"):
        n = np.where(al[..., 0] > .3, 1 / np.maximum(ti, 60), 0) * 75; n = np.clip(n, 0, 1) ** .7; R = max(1, int(5 * W / 1920))
        for _ in range(2):
            for ax in (0, 1): n = np.maximum.reduce([np.roll(n, d, ax) for d in range(-R, R + 1)])
        n = gauss(n, 7); g = np.clip(gauss(gl.max(-1) * al[..., 0], 2) * 1.2, 0, 1); o = np.stack([n, g, np.zeros_like(n)], -1); f = W // 960 or 1; o = o[::f, ::f]; sichern(np.clip(o, 0, 1), name + "_tiefe", 92, o.shape[1], o.shape[0])


# ---------------------------------------------------------------- Das Tal (Menü)

def tal_h(x, y):
    v = fbm(x / 130, y / 130, 5, 3) * 26 * min(1, max(0, (y + 60) / 200)) + fbm(x / 30, y / 30, 3, 8) * 2.2
    v += 15 * math.exp(-((x - 34) / 46) ** 2 - ((y - 22) / 40) ** 2)            # Hügel der Mutterpotato
    v -= 20 * math.exp(-((x + 20 - y * .16) / 22) ** 2) * min(1, max(0, (y - 24) / 60))   # Flusstal
    v += 10 * max(0, (-x - 62) / 40) if y < 60 else 0
    return v + max(0, (y - 260) / 10) * .6

def tal(st):
    reset(); r = random.Random(5); g = [("#4f8f34", "#8fbf4a"), ("#4a8a30", "#93b848"), ("#6a8634", "#b0a848"), ("#3f7040", "#6f9a58"), ("#2f6a5c", "#4fa08c"), ("#2f5a6c", "#5a9aa8")][st]; nacht = st >= 4
    gitter(-420, 420, -150, 620, 330, 300, tal_h, wiesemat(*g)); bu = [bueschel(grasmat(shade(g[0], .05), shade(g[1], .1), .5 if nacht else 0), i) for i in range(5)]
    for i in range(2600 if E else 7500):
        y = -128 + 330 * r.random() ** 1.7; x = r.uniform(-1, 1) * (60 + (y + 150) * .75); kopie(bu[i % 5], x, y, tal_h(x, y) - .1, r.uniform(.6, 1.25), r.uniform(0, 6.3))
    # Fluss
    s = N("wasser", .06, .6); s.col("#2f7f9f" if not nacht else "#1f9fb0"); s.bump(s.noise(.25, 3, (1, .4, 1)), .25, .5); nacht and s.emit(CY, .35); gitter(-260, 260, 10, 560, 2, 2, lambda x, y: -11.5, s.m)
    li = laubmat(*[("#2f7a2c", "#8fcf4a"), ("#3a7a2c", "#a4cc4a"), ("#7a6a24", "#e0a83c"), ("#2c5c3c", "#6aa060"), ("#1f6a6a", "#4fd0c0"), ("#2c4a78", "#7fb0f0")][st], .35 if nacht else 0); ri = bark("#7a5232"); nz = [baum_netze(li, ri, 10 + i) for i in range(4)]
    for i in range(150 if E else 420):
        y = r.uniform(110, 600); x = r.uniform(-1, 1) * (70 + y * .75)
        if abs(x + 20 - y * .16) < 24 or (abs(x - 40) < 46 and y < 170): continue
        baum(nz[i % 4], x, y, tal_h(x, y) - 1, r.uniform(.45, .85), r.uniform(0, 6.3))
    berge(900, 1000, 330, .30, 2, "#62708e"); berge(640, 260, 95, 2, 9, ["#4f7a5a", "#567a50", "#80704a", "#3a5c60", "#2a5a70", "#34507a"][st], 300, 60, 1800)
    # Rahmen links: alter Baum, unter dem das Menü steht
    gross = baum_netze(li, bark("#6a4429"), 41, 150, 9000, 3.2); baum(gross, -86, -8, tal_h(-86, -8) - 2, 1, 1.2); baum(gross, 138, 66, 0, .8, 4)
    setze(lambda: FI.mutter(["schlaf", "wach", "wach", "wach", "mana", "mana"][st]), 36, 18, tal_h(36, 18) - .5, .92, -.12)
    # Blumen und Pilze vorn
    for i in range(26):
        x, y = r.uniform(-70, 92), r.uniform(-118, -20)
        if i % 4 == 3: setze(lambda: DE.pilz(0, 3.4, 2.0, "#48e0e8" if nacht else r.choice(("#d9482f", "#c98a3c")), punkte=None if nacht else "#fff4e0", gl=1.3 if nacht else None), x, y, tal_h(x, y), r.uniform(.6, 1.1), r.uniform(-1, 1))
        else: f = r.choice(("#fbf6ff", "#b48af0", "#ffb84a", "#f28ab0")); setze(lambda: DE.blume(0, r.uniform(4, 6.4), f, nei=r.uniform(-1, 1)), x, y, tal_h(x, y), r.uniform(.6, .9), r.uniform(-.5, .5))
    fm = felsmat("#7d7a86", moos="#5f8a3c", sc_=.12)
    for x, y, q in ((-50, -70, 9), (-64, -58, 13), (84, -52, 10), (95, -40, 15), (6, -8, 5), (74, 8, 7)): rock(x, tal_h(x, y) + q * .1, q, fm, y, int(x), (1.2, 1, .75), .5, 4)
    P = lambda k, x, y, **a: figur(k, x, y, tal_h(x, y), **a)
    M = lambda f, x, y, s=1.0, d=0.0, dz=0.0: setze(f, x, y, tal_h(x, y) + dz, s, d)
    def feuer(x, y, z, k=9000, f="#ff9a3c"): punkt(x, y, z, k, f, 2)
    if st == 0: P("rissling", 4, -42, s=.86, dreh=.25)
    if st >= 1:
        P("rissling", -4, -44, s=.84, dreh=.25); P("wurzelbert", 54, -34, s=.84, dreh=-.35)
        def wind(): MA.windrad(); setze(MA.windrad_fluegel, 8, -5, 36, 1, 0, .35)
        M(wind, -34, 66, 1.15, .25, -1); M(wind, 92, 96, 1.2, -.2, -1)
        def holz(): [curve([(-7, i * 2.2 - 2, z * 2.1 + 1.2), (7, i * 2.2 - 2, z * 2.1 + 1.2)], 1.15, bark("#a9774a")) for z in range(3) for i in range(3 - z)]
        M(holz, 70, -8, 1.0, -.3)
    if st in (1, 2):
        def of(): MA.ofen(); MA.ofen_glut()
        M(of, 66, -2, 1.0, -.25); feuer(74, -16, tal_h(74, -16) + 6, 7000); 0
    if st in (2, 3):
        def ke(): MA.kessel(); MA.kessel_glut()
        M(ke, -20, 2, 1.1, .2); feuer(-8, -12, tal_h(-8, -12) + 5, 7000); M(MA.hammer, 78, 30, 1.2, -.2)
        for i in range(4): M(MA.rohr, 2 + i * 18, 52, .78, 0, 8)
    if st >= 1: P("goldi", 22, -48, s=.8, dreh=-.05)
    if st >= 2: P("schaelbert", 39, -56, s=.74, dreh=-.3)
    if st >= 3:
        M(MA.generator, 82, -14, .95, -.25); masten = ((-30, 22), (-8, 62), (82, 64), (112, 24))
        for x, y in masten: M(MA.mast, x, y, 1.25, .2)
        for a, b in ((0, 1), (1, 2), (2, 3)):
            (xa, ya), (xb, yb) = masten[a], masten[b]; za, zb = tal_h(xa, ya) + 37, tal_h(xb, yb) + 37
            for d in (-3, 8): curve([(xa + d + (xb - xa) * t, ya + (yb - ya) * t, za + (zb - za) * t - 9 * 4 * t * (1 - t) * .5) for t in [i / 10 for i in range(11)]], .22, plain("#2a2a34", .5))
        for x, y in masten: ball((x + 2.5, y - 3, tal_h(x, y) + 34), 1.3, glow("#ffd890", 6)); punkt(x + 2.5, y - 6, tal_h(x, y) + 33, 9000, "#ffc070", 1.5)
        punkt(10, -80, 26, 16000, "#ffcf94", 8)
    if st >= 4:
        km = kristallmat(); kv = kristallmat("#a88cff", "#7a5cff", .8)
        for i, (x, y, q) in enumerate(((-66, -44, 22), (98, -26, 30), (-28, 30, 24), (76, 22, 34), (2, 70, 26), (120, 60, 46), (-52, 90, 44), (10, -20, 8), (60, -60, 7), (-24, -80, 9))): druse(x, y, tal_h(x, y), q, kv if i % 3 == 2 else km, i); punkt(x, y - q * .5, tal_h(x, y) + q * .6, 420 * q * q * .25, "#8a6bff" if i % 3 == 2 else CY, q * .2)
        def insel(q, seed):
            f = felsmat("#6a6478", gl=1.6, sc_=.1); rock(0, -q * .55, q, f, 0, seed, (1.2, 1, .95), .6, 5); rock(0, q * .02, q * 1.16, wiesemat(*g), 0, seed + 1, (1.1, 1, .16), .2, 4); baum(nz[seed % 4], q * .2, 0, q * .12, q / 34, seed); druse(-q * .5, -q * .3, q * .1, q * .5, km, seed); druse(0, 0, -q * 1.25, q * .4, km, seed + 3)
        for x, y, z, q, sd in ((-24, 190, 86, 22, 3), (96, 250, 118, 30, 6), (30, 420, 150, 26, 8), (-120, 330, 130, 34, 12)): setze(lambda: insel(q, sd), x, y, z)
        P("basalt", 9, -58, s=.74, dreh=.15)
    if st >= 5:
        M(MA.rakete, -32, 60, 1.1, .12, 3)
        setze(MA.schiff, -4, 56, tal_h(-4, 60) + 14, 1.12, .1); punkt(-4, 30, 40, 60000, "#ffd8a0", 10); punkt(-30, 44, 14, 20000, "#ffb060", 5)
    cam = ((6, -204, 36), (6, 40, 27), 41)
    kamera(*cam, blende=.9, fokus=(20, -50, 10))
    so, kr, fa, ob, un, uk = [((-.35, .75, .34), 5.2, "#ffd9a0", "#9fc4f0", "#ffe2c0", .75), ((-.65, -.2, .75), 4.6, "#fff0d4", "#8fc0ff", "#e8f0ff", .85), ((-.35, .8, .22), 6.0, "#ffac5c", "#b09ad0", "#ffb488", .7), ((-.4, .8, .25), 1.0, "#ffb0a0", "#3f5cb0", "#7a80b8", .62), ((.5, .5, .7), 1.5, "#a8c8ff", "#2c4a90", "#2a7a94", .5), ((.5, .3, .7), 1.6, "#c0d0ff", "#2a3680", "#4a5aa8", .5)][st]
    sonne(so, kr, fa); umwelt(ob, un, uk)
    flaeche((-60, -190, 70), (20, -20, 14), [70000, 40000, 150000, 130000, 110000, 130000][st], ["#ffeeda", "#ffffff", "#ffd0a8", "#ffc8a8", "#bfe8ff", "#d0dcff"][st], 60)   # weiches Vorderlicht auf die Figuren
    rendern("menue_%d" % st, 56)

TALPOST = [
    dict(oben="#4a86d0", mitte="#9cc8ea", unten="#ffe0b0", horizont=.47, sonne=(.30, .34), sfarbe="#ffd692", skraft=.9, scheibe=.030, wolken=.85, whell="#fff2dc", wdunkel="#a9a4c4", dfarbe="#c4d6e4", dunst=950, strahlen=.42, bodennebel=.8, nebelhoehe=.40, belichtung=1.0),
    dict(oben="#2f7ad8", mitte="#74b6f2", unten="#d8ecfa", horizont=.47, sonne=(.14, .05), sfarbe="#fff0c8", skraft=.6, wolken=.95, whell="#ffffff", wdunkel="#93a9cc", dfarbe="#b4d2ee", dunst=1300, strahlen=.22, belichtung=1.0, wseed=77),
    dict(oben="#5a4a90", mitte="#e08a6a", unten="#ffc47a", horizont=.47, sonne=(.33, .37), sfarbe="#ffa550", skraft=1.1, scheibe=.036, wolken=.9, whell="#ffbe84", wdunkel="#7a5580", dfarbe="#d89a90", dunst=1500, strahlen=.40, bodennebel=.6, nebelhoehe=.40, belichtung=.98, wseed=83),
    dict(oben="#0e1a4c", mitte="#33509c", unten="#d99a98", horizont=.48, sonne=(.30, .46), sfarbe="#ff9a70", skraft=.22, sterne=.5, wolken=.75, whell="#a88cc0", wdunkel="#26305f", dfarbe="#46599a", dunst=1100, strahlen=.2, bodennebel=.7, nebelhoehe=.40, belichtung=1.15, gluehen=1.4, wseed=88),
    dict(oben="#060a26", mitte="#10305c", unten="#1f7a8a", horizont=.50, sonne=(.80, .14), sfarbe="#bcd8ff", skraft=.22, sterne=1, nebel=.5, aurora=.55, monde=((.83, .15, .052, "#e8f0ff", "#b8ccf0"),), dfarbe="#1c5a78", dunst=900, bodennebel=.9, nebelhoehe=.40, belichtung=1.25, gluehen=1.7, satt=1.12),
    dict(oben="#05061c", mitte="#1a1a52", unten="#5a4a9a", horizont=.50, sonne=(.70, .16), sfarbe="#cfd0ff", skraft=.25, sterne=1.6, nebel=1.2, monde=((.78, .20, .17, "#5a8ad8", "#e0c8a0"), (.565, .115, .035, "#d8f0ff", "#7ab8e8")), dfarbe="#39408a", dunst=1000, bodennebel=.8, nebelhoehe=.40, belichtung=1.2, gluehen=1.6, satt=1.12)]


# ---------------------------------------------------------------- Ladebilder: eigene Orte

def hoehle(c, gl=0, seed=1, off=True, moos=None):
    """Höhlengang: Boden, Decke und Wände als verformte Röhre; hinten offen"""
    n, k = (110, 110); V, F = [], []; R = random.Random(seed)
    for i in range(n):
        y = -230 + i * 5.2
        for j in range(k):
            a = j / k * math.tau; d = V3((math.cos(a), y / 70, math.sin(a))); q = 1 + .42 * noise.noise(d * 1.5 + V3((seed, 0, 0))) + .22 * noise.noise(d * 3.7 + V3((0, seed, 0))) + .09 * noise.noise(d * 9)
            x, z = math.cos(a) * 92 * q, math.sin(a) * 62 * q; z = max(z, -22 + 5 * noise.noise(V3((x / 26, y / 26, seed))) + 1.2 * noise.noise(V3((x / 6, y / 6, seed)))); V.append((x, y, z + 22))
    for i in range(n - 1):
        for j in range(k): F.append((i * k + j, (i + 1) * k + j, (i + 1) * k + (j + 1) % k, i * k + (j + 1) % k))
    fm = felsmat(c, gl=gl, sc_=.05, moos=moos); me = netz(V, F, fm); kopie(me, 0, 0, 0)
    for i in range(34):
        x = R.uniform(-80, 80); y = R.uniform(-90, 260); L = R.uniform(10, 34); t = abs(x) / 92; top = 22 + 62 * math.sqrt(max(0, 1 - t * t)) * .92; w = L * .13
        rad = [w * (1 - q) ** 1.2 * (1 + .12 * math.sin(q * 22 + i)) + .1 for q in [j / 12 for j in range(13)]]; curve([(x + .6 * math.sin(q * .5 + i), y, top + 5 - L * q / 12 * 1.1) for q in range(13)], rad, fm, 4)
        if i % 2: x2 = x * 1.05 + 6; b = boden(x2, y, seed); curve([(x2, y, b - 2 + L * .5 * q / 8) for q in range(9)], [w * .9 * (1 - q / 8.4) ** 1.1 + .1 for q in range(9)], fm, 4)
    for i in range(40): x = R.choice((-1, 1)) * R.uniform(26, 78); y = R.uniform(-110, 160); q = R.uniform(1.5, 8); rock(x, boden(x, y, seed) + q * .2, q, fm, y, i, (1.2, 1, .8), .5, 3)
def boden(x, y, seed): return 5 * noise.noise(V3((x / 26, y / 26, seed))) + 1.2 * noise.noise(V3((x / 6, y / 6, seed)))

def laden_0():   # Rissling findet die erste Ader
    reset(); hoehle("#8a7f88", seed=1, moos="#5c8a3a"); B = lambda x, y: boden(x, y, 1); figur("rissling", -6, -40, B(-6, -40), 1.3, .35)
    setze(lambda: MA.truhe_offen(), 34, -18, B(40, -18), 1.15, -.35); punkt(43, -26, 16, 14000, "#ffc860", 3); er = glow("#ffcf5a", 1.2)
    for x, y, q, m in ((-52, 20, 10, "#d98a50"), (-60, -14, 8, "#d98a50"), (58, 44, 11, "#e8c04a"), (20, 70, 9, "#e8c04a")):
        rr = random.Random(int(x))
        for _ in range(7): ball((x + rr.uniform(-q, q), y - rr.uniform(0, 6), B(x, y) + rr.uniform(4, 22)), rr.uniform(1.4, 3.2), metal(m, .25), (1, .8, .9))
    km = kristallmat(); druse(-40, -46, B(-40, -46), 13, km, 3); punkt(-40, -54, 12, 9000, CY, 3); druse(16, 40, B(16, 40), 12, km, 5)
    for i in range(12): x, y = random.Random(i).uniform(-50, 60), random.Random(i + 50).uniform(-80, 10); setze(lambda: DE.pilz(0, 4, 2.4, "#c98a3c" if i % 2 else "#d9482f", punkte="#fff4e0"), x, y, B(x, y), .8)
    flaeche((10, 150, 130), (-4, -30, 8), 550000, "#ffe6b8", 34); flaeche((-40, -150, 60), (0, -30, 12), 60000, "#cfe0ff", 60); umwelt("#8fb0e0", "#5a4a60", .16); kamera((6, -150, 30), (6, 0, 6), 42, .9, (-6, -42, 12)); rendern("laden_0", 64)
def laden_1():   # Wurzelbert im alten Wald
    reset(); r = random.Random(3); h = lambda x, y: fbm(x / 60, y / 60, 4, 2) * 14 + max(0, abs(x) - 50) * .12; gitter(-320, 320, -170, 520, 240, 240, h, wiesemat("#3f7a2c", "#7fae40")); bu = [bueschel(grasmat("#4a8a30", "#9aca50"), i) for i in range(5)]
    for i in range(6500 if not E else 2500): y = -135 + 330 * r.random() ** 1.6; x = r.uniform(-1, 1) * (60 + (y + 150) * .7); kopie(bu[i % 5], x, y, h(x, y), r.uniform(.6, 1.4), r.uniform(0, 6.3))
    li = laubmat("#2f6f28", "#a0d04c"); ri = bark("#6f4a2c"); nz = [baum_netze(li, ri, 60 + i, 150, 8000, 3.0) for i in range(3)]
    for x, y, q, i in ((-78, -20, 1, 0), (-46, 60, 1.1, 1), (72, 10, 1.15, 2), (108, -50, .9, 0), (28, 120, 1.1, 1), (-110, 90, 1.2, 2), (-12, 210, 1.2, 0), (90, 170, 1.2, 1), (-70, 260, 1.3, 2), (50, 300, 1.3, 0), (150, 260, 1.3, 2), (-160, 220, 1.3, 1)): baum(nz[i], x, y, h(x, y) - 2, q, x)
    figur("wurzelbert", -4, -52, h(-4, -52), 1.25, .25)
    def fa(): MA.faeller(); setze(MA.faeller_blatt, 21.5, -3.6, 6, 1)
    setze(fa, 26, -20, h(30, -20), 1.3, -.3); [curve([(-46 + 0, -40 + i * 5, h(-46, -40) + 3 + j * 5), (-18, -34 + i * 5, h(-20, -34) + 3 + j * 5)], 2.6, bark("#a9774a")) for j in range(2) for i in range(2 - j)]
    for i in range(22): x, y = r.uniform(-70, 80), r.uniform(-120, -10); setze((lambda: DE.pilz(0, 5, 2.8, r.choice(("#d9482f", "#c98a3c")), punkte="#fff4e0")) if i % 2 else (lambda: DE.farn(11, "#3c7a2c", "#86bf4a", seed=i)), x, y, h(x, y), r.uniform(.6, 1.2), r.uniform(-.5, .5))
    sonne((-.5, .62, .52), 7, "#ffe2a8"); umwelt("#a8d0a0", "#d8e8a0", .5); flaeche((30, -170, 50), (0, -40, 10), 60000, "#fff2dc", 60); kamera((6, -158, 24), (6, 0, 8), 42, 1.0, (-4, -54, 10)); rendern("laden_1", 64)
def laden_2():   # Goldi in der Kesselschmiede
    reset(); hoehle("#7a5f58", seed=4); B = lambda x, y: boden(x, y, 4); figur("goldi", -8, -54, B(-8, -54), 1.25, .3)
    def ke(): MA.kessel(); MA.kessel_glut()
    def gi(): MA.giesserei(); MA.giesserei_glut()
    def of(): MA.ofen(); MA.ofen_glut()
    for f, x, y, s, d in ((ke, 24, 0, 1.9, -.2), (gi, -62, 10, 1.8, .25), (of, -24, 54, 2.0, 0), (MA.hammer, 52, 64, 1.9, -.1), (of, 74, 10, 1.5, -.5)): setze(f, x, y, B(x + 12, y), s, d)
    for x, y, z, k in ((40, -20, 14, 40000), (-40, -14, 16, 40000), (0, 36, 16, 50000), (70, 46, 20, 24000), (88, -10, 10, 16000)): punkt(x, y, z, k, "#ff8a38", 3)
    for j in range(3):
        for i in range(8): setze(MA.rohr, -100 + i * 24 * 1.05, 88 - j * 14, 64 + j * 9, 1.05)
    for x in (-70, -10, 60): curve([(x, 80, 66), (x, 80, 20)], 2.0, metal(MA.COPPER, .3))
    for i in range(9): MA.zahnkranz
    for x, y, z, q, n in ((-84, 60, 48, 15, 14), (-62, 62, 66, 9, 10), (96, 70, 54, 17, 16)): setze(lambda: (MA.zahnkranz(0, 0, q, n, metal(MA.BRASS, .3), 0, 3), disc(0, 0, q * .35, metal(MA.DARK), -2, 1.5)), x, y, z, 1, 0)
    DI.haufen and setze(lambda: DI.haufen(DI.N_kohle("#2c2a34"), 30), -34, -44, B(-34, -44) + 2, 1.0); flaeche((-20, -160, 60), (0, -40, 14), 70000, "#ffd8b8", 50); flaeche((0, 180, 100), (0, 0, 20), 220000, "#ffb878", 60); umwelt("#50506a", "#6a4030", .22); kamera((6, -152, 28), (6, 0, 4), 42, .9, (-8, -56, 12)); rendern("laden_2", 64)
def laden_3():   # Schälbert hält in der Nacht die Stellung
    reset(); r = random.Random(8); h = lambda x, y: fbm(x / 80, y / 80, 4, 6) * 14; gitter(-420, 420, -170, 600, 240, 240, h, wiesemat("#3a5a4a", "#5a7a58")); bu = [bueschel(grasmat("#3f6a50", "#6f9a70"), i) for i in range(5)]
    for i in range(6000 if not E else 2500): y = -135 + 330 * r.random() ** 1.6; x = r.uniform(-1, 1) * (60 + (y + 150) * .7); kopie(bu[i % 5], x, y, h(x, y), r.uniform(.6, 1.3), r.uniform(0, 6.3))
    figur("schaelbert", -22, -58, h(-22, -58), 1.2, .75)
    for k, x, y, s, d in (("faulspross", 22, -44, 1.0, -.7), ("faulspucker", 46, -30, 1.0, -.8), ("faulbrocken", 66, 4, 1.5, -.7), ("faulspross", 34, 10, 1, -.5), ("faulspross", 88, -34, 1, -.9)): setze(lambda: DI.faul(k), x, y, h(x, y) + 7.4 * s, s, d); punkt(x - 4, y - 12, h(x, y) + 10, 1800, "#b070ff", 2)
    li = laubmat("#24443c", "#4f7a60"); nz = [baum_netze(li, bark("#4a3428"), 80 + i, 100, 6000, 2.6) for i in range(2)]
    for i in range(90): y = r.uniform(70, 520); x = r.uniform(-1, 1) * (80 + y * .7); (abs(x - 10) > 20 or y > 200) and baum(nz[i % 2], x, y, h(x, y) - 2, r.uniform(.6, 1.1), r.uniform(0, 6))
    baum(nz[0], -92, -30, 0, 1.4)
    ms = ((-64, -10), (-30, 60), (50, 90)); 
    for x, y in ms: setze(MA.mast, x, y, h(x, y), 1.7, .2); ball((x + 3.4, y - 4, h(x, y) + 50), 2, glow("#ffd890", 7)); punkt(x + 3, y - 8, h(x, y) + 46, 60000, "#ffc070", 2)
    setze(MA.werfer, -58, 10, h(-50, 10), 1.5, .2); sonne((.45, .6, .55), 2.4, "#a8c0ff"); umwelt("#2c3c80", "#4a4a80", .55); flaeche((-50, -170, 60), (0, -40, 12), 90000, "#ffd8b0", 50); berge(700, 700, 420, .4, 4, "#4a5684"); kamera((8, -160, 25), (8, 0, 10), 42, .9, (-14, -58, 12)); rendern("laden_3", 64)
def laden_4():   # Basalt in der Kristallhalle
    reset(); hoehle("#4c4668", 1.6, 7); B = lambda x, y: boden(x, y, 7); figur("basalt", -8, -50, B(-8, -50), 1.3, .3); km, kv = kristallmat(), kristallmat("#b094ff", "#7a5cff", .85); r = random.Random(2)
    for i, (x, y, q) in enumerate(((44, -14, 40), (70, 30, 58), (-66, 0, 46), (-40, 60, 54), (14, 90, 70), (-78, -50, 24), (34, -62, 13), (-34, -70, 10), (80, -50, 26), (50, 130, 80), (-60, 150, 80))): druse(x, y, B(x, y), q, kv if i % 3 == 1 else km, i, 11); punkt(x * .86, y - q * .7, q * .6 + 4, 260 * q * q * .5, "#8a6bff" if i % 3 == 1 else CY, q * .2)
    for i in range(9): x, y = r.uniform(-70, 70), r.uniform(-20, 160); setze(lambda: druse(0, 0, 0, r.uniform(16, 34), km if i % 2 else kv, 30 + i, 8), x, y, 22 + 60 * math.sqrt(1 - (x / 92) ** 2), 1, 0, math.pi)
    for i in range(22): x, y = r.uniform(-60, 70), r.uniform(-100, 0); setze(lambda: DE.pilz(0, 4.4, 2.4, "#48e0e8", gl=1.6), x, y, B(x, y), r.uniform(.5, 1.2))
    flaeche((-30, -160, 60), (0, -40, 14), 70000, "#d8e4ff", 50); flaeche((10, 220, 90), (0, 0, 20), 180000, "#7fe8ff", 50); umwelt("#2c3a80", "#2a5a80", .3); kamera((6, -152, 28), (6, 0, 5), 42, .9, (-8, -52, 12)); rendern("laden_4", 64)
def laden_5():   # Landung auf dem Schälmond
    reset(); r = random.Random(6); kr = [(r.uniform(-260, 260), r.uniform(-60, 460), r.uniform(10, 46)) for _ in range(34)] + [(52, -70, 20), (-70, -40, 24)]
    def h(x, y):
        v = fbm(x / 110, y / 110, 5, 4) * 20
        for a, b, q in kr:
            d = math.hypot(x - a, y - b) / q
            if d < 1.6: v += q * (-.28 * max(0, 1 - d * d) + .16 * math.exp(-((d - 1) / .18) ** 2))
        return v
    s = N("mond", .95, .15); a = s.noise(.04, 8); b = s.noise(.5, 6); s.col(s.mix(s.mr(a, .3, .7), "#a89a84", "#ddd0b4")); s.bump(s.add(a, s.mul(b, .5)), .8, 2.0); gitter(-460, 460, -170, 900, 460, 460, h, s.m); st = felsmat("#b8aa90", sc_=.12)
    for i in range(90): x, y, q = r.uniform(-140, 140), r.uniform(-120, 260), r.uniform(.6, 6) ; rock(x, h(x, y) + q * .2, q, st, y, i, (1.2, 1, .8), .5, 3)
    setze(MA.schiff, 38, 40, h(38, 40) + 2, 1.15, -.1); punkt(38, 14, 10, 40000, "#ffb060", 6); figur("rissling", -26, -60, h(-26, -60), 1.15, .4); figur("goldi", 2, -48, h(2, -48), 1.05, .05)
    km = kristallmat(); [druse(x, y, h(x, y), q, km, i) or punkt(x, y - q * .6, h(x, y) + q * .5, 150 * q * q, CY, 3) for i, (x, y, q) in enumerate(((-66, -10, 24), (84, 0, 20), (-100, 80, 40), (110, 130, 44)))]
    sonne((-.6, -.25, .5), 5.5, "#fff0d8", .6); umwelt("#1c2050", "#3a3a70", .3); flaeche((40, -170, 50), (0, -50, 10), 40000, "#a8c8ff", 50); berge(760, 500, 260, 9, 6, "#a89a88"); kamera((6, -160, 26), (6, 0, 21), 42, .9, (-14, -56, 12)); rendern("laden_5", 64)

LADEPOST = [
    dict(wand="#6a5a4c", sonne=(.54, .22), sfarbe="#ffe0a8", dfarbe="#5a5068", dunst=520, dab=150, dmax=.6, dsonne=.6, strahlen=.35, belichtung=.95, gluehen=1.0),
    dict(oben="#9cc87a", mitte="#c4dc90", unten="#e8e0a0", horizont=.5, sonne=(.28, .08), sfarbe="#ffe6a0", skraft=.45, dfarbe="#7fa860", dunst=560, dab=150, dmax=.75, strahlen=.3, belichtung=.85, bodennebel=.3, nebelhoehe=.45),
    dict(wand="#8a4a2a", sonne=(.5, .26), sfarbe="#ff9a50", dfarbe="#5a3430", dunst=520, dab=150, dmax=.55, dsonne=.5, strahlen=.2, belichtung=.98, gluehen=1.2),
    dict(oben="#080e2c", mitte="#1c2c66", unten="#6a6aa8", horizont=.50, sonne=(.70, .17), sfarbe="#cfe0ff", skraft=.35, sterne=1, wolken=.55, whell="#8f9ad0", wdunkel="#1c2450", monde=((.70, .17, .085, "#f4f2ff", "#c0c8ec"),), dfarbe="#36447e", dunst=520, strahlen=.22, bodennebel=1, nebelhoehe=.42, belichtung=1.25, gluehen=1.5),
    dict(wand="#1c5a80", sonne=(.5, .26), sfarbe="#6ae4f4", dfarbe="#1e2a64", dunst=520, dab=150, dmax=.6, dsonne=.45, strahlen=.18, belichtung=.92, gluehen=1.1),
    dict(oben="#03040f", mitte="#0a0e2c", unten="#1c2052", horizont=.55, sonne=(.22, .26), sfarbe="#bfd4ff", skraft=.12, sterne=1.8, nebel=1.3, monde=((.22, .26, .20, "#3f7fd0", "#7fc070"), (.90, .13, .05, "#d8f0ff", "#8ac0ea")), dfarbe="#3a3c70", dunst=1500, dmax=.6, belichtung=1.1, gluehen=1.1)]

if __name__ == "__main__":
    for n in (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []) or ["menue_%d" % i for i in range(6)] + ["laden_%d" % i for i in range(6)]:
        a, i = n.split("_"); i = int(i)
        if not os.environ.get("NUR_POST"): tal(i) if a == "menue" else globals()[n]()
        fertig(n, (TALPOST if a == "menue" else LADEPOST)[i])
