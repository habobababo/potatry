"""Felsflächen je Tiefe aus CC0-Scans von ambientCG.com (Rock026, Rock051, Rock058, für die Erde Ground104, je 1K-JPG, schon nahtlos).
Licht von oben links aus der Normalenkarte. R = Helligkeit (0.5 = unverändert), G = Akzent, B = Fuge (dunkel), wie in welt.py.
blender -b -P fels_scan.py -- ORDNER_MIT_SCANS     (darin Rock026/Rock026_1K-JPG_Color.jpg usw.)"""
import sys, os, glob
import numpy as np, bpy
T = 1024; Q = sys.argv[sys.argv.index("--") + 1]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "grafik")
#        Datei          Scan       feinste Details, Anteil Farbe, Kontrast, Helligkeit
PLAN = [("welt_fels", "Rock026", 330, .60, .145, .0), ("welt_fels2", "Rock051", 260, .45, .135, .0), ("welt_fels3", "Rock058", 300, .60, .165, -.05)]
def laden(p):
    im = bpy.data.images.load(p); im.colorspace_settings.name = "Non-Color"; w, h = im.size
    return np.array(im.pixels[:], np.float32).reshape(h, w, 4)[::-1, :, :3]
def sm(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
K = np.hypot(*np.meshgrid(np.fft.fftfreq(T) * T, np.fft.fftfreq(T) * T))
def band(a, lo, hi):      # grobe Flecken (Wiederholung sichtbar) und feinstes Rauschen weg
    return np.real(np.fft.ifft2(np.fft.fft2(a) * sm(lo * .5, lo * 1.5, K) * np.exp(-(K / hi) ** 2))).astype(np.float32)
n1 = lambda a: a / (a.std() + 1e-9)
def nahtlos(a):           # die Scans haben am Rand teils eine feine Linie: dort auf das halb verschobene Bild blenden
    for ax in (1, 0):
        w = 1 - sm(.84, .985, np.abs((np.arange(T) + .5) / T * 2 - 1)); w = w[None, :] if ax == 1 else w[:, None]
        a = (a * w + np.roll(a, T // 2, ax) * (1 - w)) / np.sqrt(w * w + (1 - w) ** 2)
    return a
def sichern(datei, R, G, B):
    o = np.ones((T, T, 4), np.float32)
    for i, c in enumerate((R, G, B)): o[..., i] = np.clip(c, 0, 1)
    im = bpy.data.images.new(datei, T, T, alpha=True); im.colorspace_settings.name = "Non-Color"; im.alpha_mode = "CHANNEL_PACKED"
    im.pixels = o[::-1].ravel(); im.filepath_raw = os.path.join(OUT, datei + ".png"); im.file_format = "PNG"; im.save(); print("GRAFIK", datei, "%.3f" % R.std())
def scan(n, hi, anteil, lo=3):
    g = lambda a: laden(glob.glob("%s/%s/*_%s.jpg" % (Q, n, a))[0])
    N = g("NormalGL") * 2 - 1; far = g("Color") @ np.array([.3, .59, .11], np.float32)
    return nahtlos(n1(n1(band(-N[..., 0] * .6 + N[..., 1] * .8, lo, hi)) + anteil * n1(band(far, lo + 1, hi))))

def erde(n, datei="welt_erde", hi=230, anteil=.9, kontrast=.075):
    """Erde: Untergrund aus dem Scan, die Kiesel (G und ihre Helligkeit) bleiben aus der vorhandenen welt_erde.png (welt.py -- erde)"""
    alt = laden(os.path.join(OUT, "welt_erde.png")); m = np.clip(alt[..., 1] / .8, 0, 1)
    h = scan(n, hi, anteil); R = .5 + np.tanh(h / 2.0) * 2.0 * kontrast
    sichern(datei, R * (1 - m) + alt[..., 0] * m, alt[..., 1], sm(-1.7, -3.6, h) * .4 * (1 - m))

if "erde" in sys.argv:      # nur Erde: ... -- ORDNER erde [Scan=Datei ...]
    for a in sys.argv[sys.argv.index("erde") + 1:] or ["Ground104=welt_erde"]: erde(*a.split("="))
    PLAN = []
for datei, n, hi, anteil, kontrast, hell in PLAN:
    g = lambda a: laden(glob.glob("%s/%s/*_%s.jpg" % (Q, n, a))[0])
    N = g("NormalGL") * 2 - 1; far = g("Color") @ np.array([.3, .59, .11], np.float32); ao = g("AmbientOcclusion")[..., 0]
    h = nahtlos(n1(n1(band(-N[..., 0] * .6 + N[..., 1] * .8, 3, hi)) + anteil * n1(band(far, 4, hi))))
    R = .5 + hell + np.tanh(h / 2.4) * 2.4 * kontrast; B = sm(-1.4, -3.4, nahtlos(n1(band(ao, 2, 200)))) * .7
    o = np.ones((T, T, 4), np.float32); o[..., 0] = np.clip(R, 0, 1); o[..., 1] = 0; o[..., 2] = B
    im = bpy.data.images.new(datei, T, T, alpha=True); im.colorspace_settings.name = "Non-Color"; im.alpha_mode = "CHANNEL_PACKED"
    im.pixels = o[::-1].ravel(); im.filepath_raw = os.path.join(OUT, datei + ".png"); im.file_format = "PNG"; im.save(); print("GRAFIK", datei, n, "%.3f" % R.std())
