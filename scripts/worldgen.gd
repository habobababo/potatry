extends RefCounted
## Kartenaufbau: ein einziger massiver Fels mit großem Höhlensystem.
## Die Karte ist FEST (Oberfläche, Hallen, Gänge, Seen, Truhen-Plätze sind in jeder Welt gleich).
## Nur Vorkommen und Truheninhalt hängen am Seed – Anzahl und Größe sind fest.

const W := 1024
const H := 512
const F := 128
const BASE := 120            # Bodenhöhe am Start
const SPAWN_X := 512
const MAP_VERSION := 2       # 1 = Karte bis Version 0.3

## Hallen: x, y, Halbbreite, Halbhöhe, Inhalt ("", "wasser", "lava"), Truhen-Stufe (-1 = keine), Truhe dx
const HALLS := [
	[612, 176, 44, 20, "", 0, 24],        # 0 Vorhalle (Eingang am Start)
	[478, 192, 44, 18, "", 0, -22],       # 1
	[724, 206, 52, 24, "", 0, 26],        # 2
	[352, 214, 58, 26, "", 0, -30],       # 3
	[560, 262, 88, 34, "", 1, 40],        # 4 große Halle
	[836, 236, 50, 24, "", 1, 28],        # 5
	[226, 248, 46, 22, "wasser", 0, 0],   # 6
	[930, 304, 42, 24, "", 1, 14],        # 7
	[712, 320, 60, 28, "", 1, -30],       # 8
	[420, 318, 66, 28, "wasser", 1, 34],  # 9
	[276, 344, 54, 25, "", 1, 20],        # 10
	[130, 318, 46, 26, "", 1, -14],       # 11
	[566, 384, 74, 28, "", 2, 0],         # 12
	[806, 396, 58, 28, "lava", 2, 0],     # 13
	[372, 426, 60, 24, "", 2, -24],       # 14
	[176, 428, 60, 28, "lava", 2, 0],     # 15
	[936, 432, 46, 28, "", 2, 12],        # 16
	[668, 456, 60, 20, "lava", -1, 0],    # 17
	[488, 462, 46, 18, "wasser", -1, 0],  # 18
	[84, 206, 40, 20, "", 0, 0],          # 19
]
## Gänge zwischen den Hallen [a, b, Radius]
const TUNNELS := [
	[0, 1, 8], [0, 2, 9], [1, 3, 8], [1, 4, 8], [0, 4, 9], [2, 5, 8], [2, 8, 8], [3, 6, 8], [3, 9, 8],
	[4, 8, 9], [4, 9, 9], [5, 7, 8], [7, 8, 7], [6, 10, 8], [6, 11, 8], [9, 10, 8], [8, 12, 8], [9, 12, 8],
	[10, 14, 8], [11, 15, 8], [8, 13, 8], [7, 16, 8], [12, 17, 8], [12, 18, 7], [13, 17, 8], [13, 16, 8],
	[14, 18, 7], [14, 15, 8], [6, 19, 7], [10, 15, 7],
]
## Eingänge von der Oberfläche: x, Halle, Radius
const MOUTHS := [[616, 0, 10], [318, 3, 9], [800, 2, 9], [96, 19, 8], [958, 5, 8]]
## Kammern aus Basalt ohne Zugang (Manaspitzhacke nötig): x, y
const VAULTS := [[52, 408], [640, 330], [872, 474], [300, 470], [980, 226]]


static func surface_at(x: int, version: int = MAP_VERSION) -> int:
	if version == 1:
		return _surface_v1(x)
	var s := 112.0 + 10.0 * sin(x * 0.011 + 0.7) + 6.0 * sin(x * 0.031 + 2.1)
	# zwei Felsmassive links und rechts vom Start
	s -= 58.0 * exp(-pow((x - 262.0) / 62.0, 2.0)) + 66.0 * exp(-pow((x - 846.0) / 78.0, 2.0)) + 24.0 * exp(-pow((x - 716.0) / 34.0, 2.0))
	# Basaltstufen: Säulen unterschiedlicher Höhe
	var col := floorf(x / 7.0)
	s += 5.0 * sin(col * 2.7) + 3.0 * sin(col * 5.9 + 1.0)
	var d := absf(x - (SPAWN_X - 10))
	if d < 170.0:
		var t := clampf((d - 112.0) / 58.0, 0.0, 1.0)
		t = t * t * (3.0 - 2.0 * t)
		s = lerpf(BASE, s, t)
	return int(clampf(s, 26.0, 150.0))


static func _surface_v1(x: int) -> int:
	var s := 118.0 + 14.0 * sin(x * 0.009 + 0.7) + 7.0 * sin(x * 0.027 + 2.1) + 3.0 * sin(x * 0.083)
	var d := absf(x - (SPAWN_X - 30))
	if d < 120.0:
		var t := clampf((d - 80.0) / 40.0, 0.0, 1.0)
		t = t * t * (3.0 - 2.0 * t)
		s = lerpf(BASE, s, t)
	return int(s)


## Rauschbild als Bytes (ein Wert je Zelle). Wird von der Engine berechnet, darum schnell.
static func noise_bytes(seed_v: int, freq: float, w: int, h: int, setup: Callable = Callable()) -> PackedByteArray:
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.frequency = freq
	if setup.is_valid():
		setup.call(n)
	var img := n.get_image(w, h)
	img.convert(Image.FORMAT_L8)
	return img.get_data()


## Felsplatten: 0 = Riss, 1–6 = Plattenton, 7 = Glanzkante. Nur für die Anzeige.
static func rock_texture(w: int, h: int) -> PackedByteArray:
	var warp := func(n: FastNoiseLite) -> void:
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.cellular_jitter = 0.95
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
		n.domain_warp_enabled = true
		n.domain_warp_amplitude = 14.0
		n.domain_warp_frequency = 0.018
	var edge := noise_bytes(311, 0.032, w, h, func(n): warp.call(n); n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB)
	var tone := noise_bytes(311, 0.032, w, h, func(n): warp.call(n); n.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE)
	var grain := noise_bytes(99, 0.09, w, h)
	var out := PackedByteArray()
	out.resize(w * h)
	for i in w * h:
		var e := edge[i]
		if e < 13:
			out[i] = 0
		elif e < 22 and i >= w and edge[i - w] < 13:
			out[i] = 7
		else:
			out[i] = clampi(1 + (tone[i] * 3 + grain[i] * 2) / 220, 1, 6)
	return out


static func generate(world: Node2D, seed_value: int) -> Dictionary:
	var cells: PackedByteArray = world.cells
	var E := Defs.mid("erde")
	var SA := Defs.mid("sand")
	var ST := Defs.mid("stein")
	var BA := Defs.mid("basalt")
	var BR := Defs.mid("grundgestein")
	var WA := Defs.mid("wasser")
	var LA := Defs.mid("lava")
	var KN := Defs.mid("knolle")
	var KO := Defs.mid("kohle")
	var KU := Defs.mid("kupfererz")
	var EI := Defs.mid("eisenerz")
	var GO := Defs.mid("golderz")
	var MA := Defs.mid("manakristall")
	var HO := Defs.mid("holz")
	var fix := RandomNumberGenerator.new()      # feste Karte: immer gleich
	fix.seed = 4242
	var rough := noise_bytes(7, 0.045, W, H)
	var ridge := noise_bytes(21, 0.011, W, H, func(n):
		n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		n.fractal_octaves = 2)
	var surf := PackedInt32Array()
	surf.resize(W)
	for x in W:
		surf[x] = surface_at(x)

	# --- massiver Fels, dünn mit Erde bedeckt, nach unten immer mehr Basalt, dazu schmale Spalten
	for x in W:
		var s := surf[x]
		var slope := absi(surf[mini(W - 1, x + 5)] - surf[maxi(0, x - 5)])
		var cover := clampi(11 + int(4.0 * sin(x * 0.05)) - slope, 0, 14)
		if absi(x - (SPAWN_X - 10)) < 135:
			cover = maxi(cover, 24 + int(3.0 * sin(x * 0.09)))
		var cm := SA if x > 880 else E
		for y in range(s, H):
			var i := y * W + x
			if y < s + cover:
				cells[i] = cm | F
			elif y > s + 40 and ridge[i] > 236:
				cells[i] = 0
			elif rough[i] + (y - 330) / 2 > 205:
				cells[i] = BA | F
			else:
				cells[i] = ST | F

	# --- Höhlensystem
	for h in HALLS:
		_hall(cells, rough, h[0], h[1], h[2], h[3])
	for t in TUNNELS:
		var a: Array = HALLS[t[0]]
		var b: Array = HALLS[t[1]]
		_worm(cells, Vector2(a[0], a[1]), Vector2(b[0], b[1]), float(t[2]), fix)
	for m in MOUTHS:
		var h: Array = HALLS[m[1]]
		_worm(cells, Vector2(m[0], surf[m[0]] - 8), Vector2(h[0], h[1]), float(m[2]), fix)

	# --- Bergsee links oben
	var wl := maxi(surf[152], surf[206]) + 2
	for x in range(152, 207):
		var basin := int(20.0 * sin(PI * float(x - 152) / 54.0))
		for y in range(0, wl):
			cells[y * W + x] = 0
		for y in range(wl, wl + basin):
			cells[y * W + x] = WA
		for y in range(wl + basin, wl + basin + 4):
			cells[y * W + x] = ST | F
		surf[x] = wl

	# --- Vorkommen (Seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var replace := {E: true, ST: true, SA: true, BA: true}
	var side := 1 if rng.randi() % 2 == 0 else -1
	# garantiert in Startnähe: Knollen in der Erde
	_blob(cells, SPAWN_X + side * rng.randi_range(25, 70), BASE + rng.randi_range(9, 15), 8, KN, replace, rng)
	_blob(cells, SPAWN_X - side * rng.randi_range(30, 60), BASE + rng.randi_range(9, 15), 6, KN, replace, rng)
	var spec := [
		[E, 34, 25, 370, 7, 14],
		[SA, 12, 20, 300, 6, 12],
		[KN, 20, 10, 320, 5, 9],
		[KO, 24, 40, 330, 6, 12],
		[EI, 26, 50, 370, 5, 10],
		[KU, 20, 70, 370, 5, 10],
		[GO, 14, 190, 380, 4, 7],
		[MA, 14, 220, 380, 4, 7],
		[WA, 5, 60, 260, 4, 8],
	]
	for sp in spec:
		for n in int(sp[1]):
			var x := rng.randi_range(20, W - 20)
			var y := mini(surf[x] + rng.randi_range(int(sp[2]), int(sp[3])), H - 24)
			_blob(cells, x, y, rng.randi_range(int(sp[4]), int(sp[5])), int(sp[0]), replace, rng)

	# --- Höhlenböden mit Erde, hängende Wurzeln, Kristalle in der Tiefe
	for x in range(4, W - 4):
		for y in range(surf[x] + 8, H - 14):
			var i := y * W + x
			if cells[i] != 0:
				continue
			var below := cells[i + W]
			if below == (ST | F) or below == (BA | F):
				if rough[(y % 64) * W + x] > 112:
					for k in range(1, 3 + rough[i] / 48):
						if cells[i + k * W] == (ST | F) or cells[i + k * W] == (BA | F):
							cells[i + k * W] = E | F
				elif y > 290 and fix.randi() % 46 == 0:
					_crystal(cells, x, y, fix.randi_range(3, 8), MA)
			var above := cells[i - W]
			if (above == (ST | F) or above == (E | F)) and fix.randi() % 15 == 0:
				var l := fix.randi_range(4, 17)
				var rx := x
				for k in l:
					var ri := (y + k) * W + rx
					if cells[ri] != 0:
						break
					cells[ri] = HO | F
					if k < l / 2 and cells[ri + 1] == 0:
						cells[ri + 1] = HO | F
					if fix.randi() % 4 == 0:
						rx = clampi(rx + fix.randi_range(-1, 1), 4, W - 5)

	# --- Flüssigkeiten in den Hallen
	for h in HALLS:
		if h[4] == "":
			continue
		var liq := WA if h[4] == "wasser" else LA
		var top: int = h[1] + int(h[3] * 0.35)
		for y in range(top, h[1] + h[3] + 6):
			for x in range(h[0] - h[2], h[0] + h[2]):
				if cells[y * W + x] == 0:
					cells[y * W + x] = liq

	# --- Truhen: auf Sockeln in den Hallen, dazu verschlossene Basaltkammern
	var chests: Array = []
	for h in HALLS:
		if int(h[5]) >= 0:
			chests.append(_chest_place(cells, h[0] + h[6], h[1], int(h[5]), ST | F))
	for v in VAULTS:
		for dy in range(-17, 18):
			for dx in range(-24, 25):
				var q := Vector2(dx / 24.0, dy / 17.0).length()
				if q <= 1.0:
					cells[(v[1] + dy) * W + v[0] + dx] = 0 if q < 0.66 else BA | F
		chests.append(_chest_place(cells, v[0], v[1], 2, BA | F))

	# --- Bäume (Kartoffelkraut, mannshoch bis riesig)
	var tx := 30
	while tx < W - 30:
		tx += fix.randi_range(17, 40)
		if absi(tx - (SPAWN_X - 25)) < 106 or tx >= W - 20 or absi(tx - int(MOUTHS[0][0])) < 16:
			continue
		var gy := 1
		while gy < H - 20 and cells[gy * W + tx] == 0:
			gy += 1
		if cells[gy * W + tx] == (E | F):
			_tree(cells, tx, gy, fix)

	# --- Ränder aus Grundgestein
	for y in H:
		for x in [0, 1, W - 2, W - 1]:
			cells[y * W + x] = BR | F
	for x in W:
		var bh := 3 + int(2.0 * sin(x * 0.13))
		for y in range(H - bh, H):
			cells[y * W + x] = BR | F

	# Startplatz freiräumen
	for x in range(SPAWN_X - 110, SPAWN_X + 60):
		for y in range(0, BASE):
			cells[y * W + x] = 0
	return {
		"spawn": Vector2i(SPAWN_X, BASE),
		"ziel": Vector2i(SPAWN_X - 92, BASE - int(Defs.machines["mutterknolle"]["h"])),
		"chests": chests,
	}


## Halle: Ellipse mit rauem Rand und flacherem Boden
static func _hall(cells: PackedByteArray, rough: PackedByteArray, cx: int, cy: int, rx: int, ry: int) -> void:
	for dy in range(-ry - 8, ry + 5):
		var y := cy + dy
		if y < 2 or y > H - 12:
			continue
		var fy := float(dy) / ry
		if dy > 0:
			fy = pow(fy, 2.2)
		for dx in range(-rx - 14, rx + 15):
			var x := cx + dx
			if x < 4 or x > W - 5:
				continue
			var fx := float(dx) / rx
			if fx * fx + fy * fy < 0.62 + rough[y * W + x] / 340.0:
				cells[y * W + x] = 0


## Gang: gewundener Schlauch von a nach b
static func _worm(cells: PackedByteArray, a: Vector2, b: Vector2, r: float, fix: RandomNumberGenerator) -> void:
	var n := (b - a).orthogonal().normalized()
	var bend := fix.randf_range(-0.22, 0.22) * a.distance_to(b)
	var ph := fix.randf() * TAU
	var steps := int(a.distance_to(b) / 3.0) + 2
	for s in steps + 1:
		var t := float(s) / steps
		var p := a.lerp(b, t) + n * (bend * sin(PI * t) + 7.0 * sin(t * 11.0 + ph) * sin(PI * t))
		var rr := r * (0.85 + 0.3 * sin(t * 17.0 + ph * 2.0))
		var ir := int(ceil(rr))
		for dy in range(-ir, ir + 1):
			var y := int(p.y) + dy
			if y < 1 or y > H - 12:
				continue
			var hw := int(sqrt(maxf(0.0, rr * rr - dy * dy)))
			for x in range(maxi(4, int(p.x) - hw), mini(W - 4, int(p.x) + hw + 1)):
				cells[y * W + x] = 0


static func _crystal(cells: PackedByteArray, x: int, y: int, h: int, mat: int) -> void:
	for k in h:
		var hw := 1 if k < h / 2 else 0
		for dx in range(-hw, hw + 1):
			var i := (y - k) * W + x + dx
			if cells[i] == 0:
				cells[i] = mat | F


static func _tree(cells: PackedByteArray, x: int, gy: int, fix: RandomNumberGenerator) -> void:
	var HO := Defs.mid("holz")
	var LB := Defs.mid("laub")
	var h := mini(fix.randi_range(18, 34), gy - 16)
	if h < 10:
		return
	var lean := fix.randf_range(-0.12, 0.12)
	for c in [[0, 0, 9, 7], [-7, 5, 6, 5], [7, 4, 7, 5], [1, -6, 6, 5]]:
		var cx: int = x + int(lean * h) + c[0]
		var cy: int = gy - h + c[1]
		for dy in range(-c[3], c[3] + 1):
			for dx in range(-c[2], c[2] + 1):
				var q := Vector2(float(dx) / c[2], float(dy) / c[3]).length()
				var px := cx + dx
				var py := cy + dy
				if px < 3 or px > W - 4 or py < 1 or q > 0.8 + fix.randf() * 0.25:
					continue
				if cells[py * W + px] == 0:
					cells[py * W + px] = LB | F
	for k in range(-3, h):
		var w := 2 if k < h * 0.6 else 1
		if k < 2:
			w = 3
		for dx in range(-(w / 2), w - w / 2 + 1):
			var i := (gy - k - 1) * W + x + int(lean * k) + dx
			cells[i] = HO | F


## Platz für eine Truhe: Boden suchen (auch unter Flüssigkeit bleibt sie trocken), Sockel bauen
static func _chest_place(cells: PackedByteArray, cx: int, cy: int, tier: int, floor_c: int) -> Dictionary:
	var d: Dictionary = Defs.machines["truhe"]
	var w := int(d.w)
	var h := int(d.h)
	var y := cy
	while y < H - 14 and cells[y * W + cx] == 0:
		y += 1
	var deep := y
	while deep < H - 10 and cells[deep * W + cx] < F:
		deep += 1
	for x in range(cx - w / 2 - 4, cx + w / 2 + 4):
		for yy in range(y - h - 5, y):
			cells[yy * W + x] = 0
		for yy in range(y, maxi(y + 3, deep + 2)):
			cells[yy * W + x] = floor_c
	return {"x": cx - w / 2, "y": y - h, "tier": tier}


static func _blob(cells: PackedByteArray, cx: int, cy: int, r: int, mat: int, replace: Dictionary, rng: RandomNumberGenerator) -> void:
	var ph := rng.randf() * TAU
	var lobes := rng.randi_range(2, 4)
	var fixed := mat | F
	if Defs.kind[mat] == Defs.LIQUID:
		fixed = mat
	for dy in range(-r, r + 1):
		for dx in range(-r * 3 / 2, r * 3 / 2 + 1):
			var x := cx + dx
			var y := cy + dy
			if x < 3 or x >= W - 3 or y < 1 or y >= H - 6:
				continue
			var ang := atan2(float(dy), float(dx) / 1.5)
			var rr := float(r) * (0.72 + 0.28 * sin(ang * lobes + ph))
			if Vector2(dx / 1.5, dy).length() > rr:
				continue
			var i := y * W + x
			var c := cells[i]
			if c >= F and replace.has(c & 127):
				cells[i] = fixed
