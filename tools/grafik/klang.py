"""Musik und Klänge der Oberfläche, komplett gerechnet (keine fremden Aufnahmen).
/opt/blender*/4.2/python/bin/python3.11 klang.py   braucht numpy und ffmpeg -> klang/*.ogg"""
import numpy as np, subprocess, os, sys
SR = 44100; OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "klang"); os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7); F = lambda m: 440 * 2 ** ((m - 69) / 12)

def speichern(a, name, q=4):
    a = np.asarray(a, np.float32); a = a if a.ndim == 2 else np.stack([a, a], 1); p = subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", str(q), os.path.join(OUT, name + ".ogg")], input=a.tobytes(), check=True); print("KLANG", name, round(len(a) / SR, 2), "s", round(float(np.abs(a).max()), 2))
def huelle(n, an, ab): t = np.arange(n) / SR; return np.minimum(1, t / an) * np.exp(-t / ab)
def ein(buf, at, s, pan=0.0, g=1.0, rund=True):
    """bei Sekunde at einmischen; Überstand läuft am Schleifenanfang weiter (nahtlos)"""
    i = int(at * SR) ; n = len(buf); s = s if s.ndim == 2 else np.stack([s * np.cos((pan + 1) * np.pi / 4), s * np.sin((pan + 1) * np.pi / 4)], 1) * 1.2; ix = np.arange(i, i + len(s))
    if rund: np.add.at(buf, ix % n, s * g)
    else: m = ix < n; buf[ix[m]] += s[m] * g
def kalimba(m, v=1.0, d=1.6): n = int(d * 2.2 * SR); t = np.arange(n) / SR; f = F(m); return v * (np.sin(2 * np.pi * f * t) * huelle(n, .002, d * .55) + .22 * np.sin(2 * np.pi * f * 2.01 * t) * huelle(n, .001, d * .22) + .14 * np.sin(2 * np.pi * f * 5.4 * t) * huelle(n, .001, .06) + .05 * rng.normal(size=n) * huelle(n, .0005, .008))
def harfe(m, v=1.0, d=2.4):
    f = F(m); p = int(SR / f); n = int(d * SR); x = rng.uniform(-1, 1, p); x = (x + np.roll(x, 1) + np.roll(x, 2)) / 3; y = np.empty(n); 
    for i in range(0, n, p): k = min(p, n - i); y[i:i + k] = x[:k]; x = .5 * (x + np.roll(x, 1)) * .998
    t = np.arange(n) / SR; return v * y * np.exp(-t / (d * .5)) * np.minimum(1, (n - np.arange(n)) / 2000)
def glocke(m, v=1.0, d=3.5): n = int(d * 1.6 * SR); t = np.arange(n) / SR; f = F(m); return v * sum(a * np.sin(2 * np.pi * f * r * t) * np.exp(-t / (d * q)) for r, a, q in ((1, .6, .6), (2.0, .3, .4), (2.76, .25, .25), (5.4, .12, .12), (.5, .25, .7))) * np.minimum(1, t / .003)
def flaeche(noten, d, v=1.0, hell=.5):
    n = int((d + 2.5) * SR); t = np.arange(n) / SR; o = np.zeros((n, 2)); e = np.clip(t / 1.8, 0, 1) ** 1.5 * np.clip((d + 2.5 - t) / 2.5, 0, 1) ** 1.5
    for m in noten:
        for k in range(5):
            f = F(m) * 2 ** (rng.uniform(-7, 7) / 1200); ph = rng.uniform(0, 6.28); w = sum(np.sin(2 * np.pi * f * h * t + ph * h) * hell ** (h - 1) / h for h in range(1, 7)); p = rng.uniform(-.8, .8); o[:, 0] += w * np.cos((p + 1) * np.pi / 4); o[:, 1] += w * np.sin((p + 1) * np.pi / 4)
    return o * (e * (1 + .06 * np.sin(2 * np.pi * .23 * t)))[:, None] * v / (len(noten) * 5)
def floete(m, d, v=1.0): n = int((d + .25) * SR); t = np.arange(n) / SR; vib = 1 + .0045 * np.sin(2 * np.pi * 5.1 * t) * np.clip((t - .25) / .5, 0, 1); ph = 2 * np.pi * np.cumsum(F(m) * vib) / SR; e = np.clip(t / .09, 0, 1) * np.clip((d + .25 - t) / .28, 0, 1); ha = np.convolve(rng.normal(size=n), np.ones(12) / 12, "same"); return v * e * (np.sin(ph) + .28 * np.sin(2 * ph) + .08 * np.sin(3 * ph) + .10 * ha)
def chor(noten, d, v=1.0):
    n = int((d + 2) * SR); t = np.arange(n) / SR; o = np.zeros((n, 2)); e = np.clip(t / 1.4, 0, 1) * np.clip((d + 2 - t) / 2, 0, 1)
    for m in noten:
        for k in range(6):
            f0 = F(m) * 2 ** (rng.uniform(-9, 9) / 1200); ph = 2 * np.pi * np.cumsum(f0 * (1 + .006 * np.sin(2 * np.pi * rng.uniform(4.4, 5.6) * t + rng.uniform(0, 6)))) / SR; w = np.zeros(n)
            for h in range(1, 16): fr = F(m) * h; a = (np.exp(-((fr - 620) / 170) ** 2) + .6 * np.exp(-((fr - 1050) / 190) ** 2) + .22 * np.exp(-((fr - 2700) / 350) ** 2) + .05) / h ** .4; w += a * np.sin(h * ph)
            p = rng.uniform(-.9, .9); o[:, 0] += w * np.cos((p + 1) * np.pi / 4); o[:, 1] += w * np.sin((p + 1) * np.pi / 4)
    return o * e[:, None] * v / (len(noten) * 6)
def hall(a, sek=2.6, misch=.3, rund=True):
    n = int(sek * SR); t = np.arange(n) / SR; ir = rng.normal(size=(n, 2)) * np.exp(-t / (sek * .28))[:, None]; ir = (ir + np.roll(ir, 1, 0) + np.roll(ir, 2, 0) + np.roll(ir, 3, 0)) / 4; ir[:int(.012 * SR)] = 0; ir /= np.sqrt((ir ** 2).sum(0)); N = len(a) if rund else len(a) + n; b = a if rund else np.pad(a, ((0, n), (0, 0)))
    ir = np.pad(ir, ((0, N - n), (0, 0))) if N > n else ir[:N]; w = np.fft.irfft(np.fft.rfft(b, axis=0) * np.fft.rfft(ir, axis=0), n=N, axis=0); return b * (1 - misch * .4) + w * misch
def fertig(a, spitze): a = a / np.abs(a).max(); return np.tanh(a * 1.25) / np.tanh(1.25) * spitze

# ---------------- Menümusik: 24 Takte 3/4, warm und verträumt; zweite Spur (Mana) mit Glocken und Chor für die späten Zeitalter
B = 60 / 84; TK = 3 * B; N = int(24 * TK * SR); a = np.zeros((N, 2)); m = np.zeros((N, 2))
AK = [(50, 57, 62, 66), (47, 54, 62, 66), (43, 55, 59, 62), (45, 57, 61, 64), (50, 57, 62, 66), (54, 57, 61, 66), (43, 55, 59, 66), (45, 57, 62, 64)] * 2 + [(43, 55, 59, 62), (45, 57, 61, 64), (54, 57, 61, 66), (47, 54, 62, 66), (43, 55, 59, 62), (40, 55, 59, 64), (45, 57, 62, 64), (45, 57, 61, 64)]
MEL = [(0, 78, 2), (2, 76, 1), (3, 74, 2), (5, 71, 1), (6, 74, 2), (8, 76, 1), (9, 73, 3), (12, 78, 1.5), (13.5, 81, 1.5), (15, 80, 2), (17, 78, 1), (18, 74, 2), (20, 78, 1), (21, 76, 3)]
MEL2 = [(48, 79, 2), (50, 78, 1), (51, 76, 2), (53, 73, 1), (54, 78, 2), (56, 81, 1), (57, 78, 3), (60, 79, 1.5), (61.5, 78, 1.5), (63, 76, 2), (65, 71, 1), (66, 74, 3), (69, 73, 3)]
for i, ak in enumerate(AK):
    t0 = i * TK; ein(a, t0, flaeche(ak[1:], TK, 1.0, .42), g=.50); ein(a, t0, flaeche((ak[0] - 12 if ak[0] > 45 else ak[0], ak[0]), TK, 1.0, .25), g=.36); to = list(ak[1:]) + [ak[1] + 12, ak[2] + 12]
    for j, q in enumerate((0, 2, 3, 4, 3, 1)): ein(a, t0 + j * B / 2 + rng.uniform(0, .012), harfe(to[q] + (0 if i < 8 else 12 if j % 3 == 2 else 0), .8 if j == 0 else .5), np.sin(j * 1.3) * .5, .26)
    ein(a, t0, harfe(ak[0], 1, 3.2), -.1, .34)
    for j in range(3): n_ = int(.05 * SR); i > 7 and ein(a, t0 + j * B, rng.normal(size=n_) * huelle(n_, .004, .012), .4, .03 if j else .012)
    ein(m, t0, chor((ak[1] + 12, ak[2] + 12, ak[3] + 12), TK), g=1.0)
    for j in range(6): ein(m, t0 + j * B / 2 + B / 4, glocke(to[int(rng.integers(0, 5))] + 24, .5), rng.uniform(-.9, .9), .10 * (j % 2 + .5))
    ein(m, t0, glocke(ak[2] + 24, 1), .3, .16)
for s, n_, d in MEL: ein(a, s * B, kalimba(n_, 1, 1.7), .15, .42); ein(a, s * B + 24 * B, floete(n_, d * B * .95), -.15, .17); ein(a, s * B + 24 * B, kalimba(n_, .6), .2, .25); ein(m, s * B + 24 * B, glocke(n_ + 12, .7), .4, .12)
for s, n_, d in MEL2: ein(a, s * B, floete(n_, d * B * .95), -.1, .19); ein(a, s * B, kalimba(n_ - 12, .7), .25, .22); ein(m, s * B, glocke(n_ + 12, .7), -.3, .12)
speichern(fertig(hall(a, 2.8, .34), .80), "musik", 4); speichern(fertig(hall(m, 4.0, .55), .55), "musik_mana", 3)

# ---------------- Klänge der Oberfläche in drei Materialien: Holz (0, 1), Metall (2, 3), Kristall (4, 5)
def ton(d, teile, rau=0.0, rt=.01): n = int(d * SR); t = np.arange(n) / SR; o = sum(g * np.sin(2 * np.pi * f * t * (1 + gl * np.exp(-t / .02))) * np.exp(-t / ab) for f, g, ab, gl in teile) + rau * np.convolve(rng.normal(size=n), np.ones(5) / 5, "same") * np.exp(-t / rt); return o * np.minimum(1, t / .0012) * np.minimum(1, (n - np.arange(n)) / 300)
st = lambda x: np.stack([x, x], 1)
def klein(x, name, g, ha=(.5, .12)): speichern(fertig(hall(st(x), *ha, rund=False), g), name, 4)
klein(ton(.10, [(620, .5, .018, .2), (1180, .2, .010, 0)], .25, .006), "hover_0", .16); klein(ton(.12, [(2100, .5, .03, 0), (3340, .3, .02, 0)], .06, .004), "hover_1", .12); klein(ton(.3, [(1568, .5, .07, 0), (3136, .25, .05, 0), (4710, .1, .03, 0)]), "hover_2", .12, (1.0, .3))
klein(ton(.22, [(240, 1, .045, .5), (430, .6, .03, .2), (960, .25, .014, 0)], .5, .008), "klick_0", .5); klein(ton(.35, [(310, .7, .05, .3), (1240, .5, .09, 0), (2130, .3, .06, 0), (3380, .15, .04, 0)], .3, .006), "klick_1", .42); klein(ton(.8, [(1047, .6, .16, 0), (1568, .5, .20, 0), (2093, .35, .13, 0), (4186, .12, .07, 0), (260, .5, .03, .4)], .1, .004), "klick_2", .42, (1.4, .35))
def wisch(d, f0, f1, g):
    n = int(d * SR); X = np.fft.rfft(rng.normal(size=n)); t = np.linspace(0, 1, n); o = np.zeros(n); fr = np.fft.rfftfreq(n, 1 / SR)
    for i in range(12): c = f0 * (f1 / f0) ** (i / 11); o += np.fft.irfft(X * np.exp(-((np.log2(np.maximum(fr, 1) / c)) / .5) ** 2), n=n) * np.exp(-((t - i / 11) / .10) ** 2)
    return o / np.abs(o).max() * np.sin(np.pi * t) ** .7 * g
klein(wisch(.30, 350, 1500, 1), "auf", .24, (.8, .2)); klein(wisch(.26, 1400, 320, 1), "zu", .20, (.6, .15))
# Aufstieg in ein neues Zeitalter: Anlauf, Schlag, Glockenlauf, Chor
n = int(6.0 * SR); z = np.zeros((n, 2)); ein(z, 0, wisch(1.3, 160, 3800, 1), 0, .5, False); sc = ton(2.4, [(55, 1, .7, .6), (82, .6, .5, .3), (110, .4, .4, 0)], .4, .05); ein(z, 1.2, sc, 0, .9, False)
for i, q in enumerate((62, 66, 69, 74, 78, 81, 86, 90)): ein(z, 1.2 + i * .085, glocke(q, 1, 2.6), np.sin(i) * .7, .26, False); ein(z, 1.2 + i * .085, harfe(q, 1, 2.5), -np.sin(i) * .7, .3, False)
ein(z, 1.15, chor((62, 66, 69, 74), 2.6), 0, 1.5, False); ein(z, 1.15, flaeche((50, 57, 62, 66), 2.4, 1, .5), 0, .9, False); speichern(fertig(hall(z, 2.6, .35, rund=False)[:int(6.6 * SR)] * np.clip((6.6 - np.arange(int(6.6 * SR)) / SR) / 1.2, 0, 1)[:, None], .75), "aufstieg", 4)
