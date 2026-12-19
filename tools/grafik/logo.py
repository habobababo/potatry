"""Schriftzug POTATRY für das Hauptmenü: Buchstaben aus goldener Schale mit Manaadern, das O ist eine schlafende Knolle.
blender -b -P logo.py      ENTWURF=1 klein -> grafik/logo.png + logo_glut.png"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit, figuren as FI
from kit import *
E = bool(os.environ.get("ENTWURF")); PPU = 8 if E else 18
BX = (-66, -13, 66, 35)
FONT = os.path.join(kit.OUT, "schrift", "Grenze.ttf")

def gold():
    s = N("logo", .34, .6); X, Y, Z = s.xyz(); a = s.noise(.16, 6); b = s.noise(1.1, 5)
    k = s.mix(s.mr(s.add(Y, s.mul(a, 8)), -2, 24), "#b5642a", "#f6c65c"); k = s.mix(s.mul(s.mr(b, .52, .72), .45), k, "#8a4a1e"); k = s.mix(s.mr(s.add(Y, s.mul(a, 5)), 18, 25), k, "#fff0b8")
    v = s.voro(.105, "DISTANCE_TO_EDGE"); m = s.mul(s.mul(s.inv(s.mr(v, .012, .05)), s.inv(s.mr(s.add(Y, s.mul(a, 14)), 11, 20))), 1.0); r = s.inv(s.mr(v, .02, .12)); k = s.mix(s.mul(s.mul(r, s.inv(s.mr(s.add(Y, s.mul(a, 14)), 12, 21))), .75), k, "#4a240e")
    s.col(s.mix(m, k, "#7ff4f8")); s.emit("#35dfe8", s.mul(m, 1.5)); s.b.inputs["Metallic"].default_value = .25; s.b.inputs["Coat Weight"].default_value = .8; s.b.inputs["Coat Roughness"].default_value = .15; s.bump(s.add(b, s.mul(m, -1.0)), .35, .25); return s.m

def buchstabe(c, x, z, h, ma, seite, kipp=0):
    cu = bpy.data.curves.new("t", "FONT"); cu.body = c; cu.font = bpy.data.fonts.load(FONT, check_existing=True); cu.size = h / .64; cu.align_x = "CENTER"; cu.extrude = 2.2; cu.bevel_depth = .55; cu.bevel_resolution = 4; cu.offset = .42; cu.resolution_u = 16
    o = bpy.data.objects.new("t", cu); kit.sc.collection.objects.link(o); o.location = (x, 0, z); o.rotation_euler = (math.pi / 2, kipp, 0); cu.materials.append(ma); bpy.context.view_layer.update()
    h2 = bpy.data.objects.new("r", cu.copy()); h2.data.offset = 1.25; h2.data.extrude = 1.2; h2.data.bevel_depth = .7; h2.data.materials.clear(); h2.data.materials.append(seite); h2.location = (x, 2.6, z); h2.rotation_euler = o.rotation_euler; kit.sc.collection.objects.link(h2); return o

reset(); ma = gold(); dk = bark("#5a3319"); L = [("P", -50, 1.5, 24, .05), ("O", -31.5, 0, 0, 0), ("T", -14, 0, 22, -.02), ("A", 2.5, 0, 22, 0), ("T", 18.5, 0, 22, .02), ("R", 34.5, 0, 22, -.02), ("Y", 51.5, 1.5, 24, -.05)]
for c, x, z, h, k in L:
    if c != "O": buchstabe(c, x, z, h, ma, dk, k)
# O = schlafende Knolle
P = FI.F["goldi"]; FI.MOOD = "normal"; B = FI.Body((10.4, 6, 11.6), lambda u: 1 - .08 * u + .04 * math.sin(u * 3), lambda u: .5 * u * u, 4, .05, [((-.75, -.35, .5), .16, .06), ((.8, -.4, -.45), .17, .07)], at=(-31.5, -1.5, 11.2), nu=220, nv=140)
x0, z0 = -31.5, 11.2; ch = [B.f(x0 - 5.4, z0 - 2.4), B.f(x0 + 5.4, z0 - 2.4)]; B.mat(FI.skin(P, 1.7, ch)); br = plain("#5a331a", .7)
for s in (-1, 1): curve([B.f(x0 + s * 4.0 - 1.9, z0 + .3, .1), B.f(x0 + s * 4.0, z0 - .8, .16), B.f(x0 + s * 4.0 + 1.9, z0 + .3, .1)], [.2, .42, .2], br)
curve([B.f(x0 - 1.8, z0 - 3.4, .08), B.f(x0, z0 - 4.5, .1), B.f(x0 + 1.8, z0 - 3.4, .08)], [.16, .36, .16], br)
g, dunkel = FI.glowm(1.3), plain("#5a3216", .8)
for az, z, d, Le, sd, w in ((-.95, z0 + 7, -1.9, 8, 4, .3), (1.0, z0 - 3, 1.3, 7, 5, .28), (.9, z0 + 8, -1.2, 5, 8, .24)): FI.crack(B, az, z, d, Le, sd, w, 2, g, dunkel, 1.7)
FI.sprout((x0 + .5, -1.5, z0 + 10.6), ((26, 8.2, 5.2), (156, 7, 4.6), (84, 5, 3)), h=3.4, r=.75)
# Wurzeln unter und zwischen den Buchstaben
w1, w2 = bark("#8a5a30"), bark("#6b4224"); r = random.Random(4)
curve([(-61 + i * 4.07, -2.2 + math.sin(i * 1.1) * .9, -2.6 + 1.1 * math.sin(i * .9) + (abs(i - 15) / 15) ** 2 * 2.0) for i in range(31)], [.25] + [1.25 + .35 * math.sin(i * 1.7) for i in range(29)] + [.2], w1)
curve([(-57 + i * 3.8, -2.4 + math.cos(i * 1.1) * .9, -3.0 - 1.1 * math.sin(i * .9) + (abs(i - 15) / 15) ** 2 * 2.0) for i in range(31)], [.2] + [.8 + .25 * math.sin(i * 2.1) for i in range(29)] + [.15], w2)
for x, z, d in ((-44, -2, 1), (-22, -3, -1), (-6, -3, 1), (10, -3, -1), (27, -3, 1), (44, -2, -1)):
    curve([(x, -2.5, z), (x + d * 1.5, -3.6, z + 4), (x - d * .6, -3.8, z + 7.5), (x + d * 1.6, -3.2, z + 10.5)], [.85, .6, .42, .1], w2); curve([(x, -2.2, z), (x - d * 1.6, -2.6, z - 3), (x - d * .4, -2.4, z - 6.2)], [.8, .5, .08], w1)
lm = leafmat("#3f7d2c", "#9ad255", "#dcf2a8")
for x, z, an, Le in ((-59, 0, 150, 7), (-60, 1, 200, 5.5), (-57, -2, 235, 5), (59, 0, 30, 7), (60, 1, -20, 5.5), (57, -2, -55, 5), (-14, 21, 60, 5), (-17, 21.5, 120, 4.4), (36, 21, 55, 4.6), (33, 21.5, 115, 4), (8, -4, -60, 4.4), (-30, -4.5, -115, 4.4)): leaf((x, -3.6, z), math.radians(an), Le, Le * .58, .5, lm)
for x, z, c in ((-56, -1.5, "#fbf6ff"), (57, -1, "#ffd9ec"), (20, -3.4, "#fbf6ff")): FI.blossom((x, -5.4, z), 1.35, c)
FI.shroom((47.5, -4.4, -1.8), 1.9); FI.shroom((44.6, -4.6, -2.4), 1.15, "#c98a3c"); FI.shroom((-43, -4.6, -2.2), 1.3)
km = crystal("#4fe0ea", "#22c4d6", 1.0)
for x, z, Le, rr, an in ((2.4, -2.6, 6.5, 1.2, 0), (-.4, -2.8, 4.4, .9, -.5), (5.2, -2.8, 4.8, .95, .5)): prism(x, z, Le, rr, an, km, -4.6)
lights(84, (0, 12)); kit.sc.world.node_tree.nodes["Background"].inputs[1].default_value = .6
save(outline(grade(shot(*BX, PPU, 20 if E else 60), 1.12, 1.10, 1.02), 6 * PPU / 18, dark=.22), "logo")
for m in bpy.data.materials:
    if m.name.startswith(("glow", "plain")): m.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 0
dark_world(); g = shot(*BX, PPU / 2, 24); o = np.ones_like(g); o[..., :3] = np.clip(g[..., :3] * g[..., 3:], 0, 1); save(o, "logo_glut")
