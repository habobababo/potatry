extends RefCounted
## Kartenaufbau: Die Karte ist FEST (Oberfläche, See, Wüste, Höhlen, Lavakammern sind
## in jeder Welt gleich). Nur die Vorkommen (Wildknollen, Kohle, Kupfererz, Sandtaschen)
## liegen je Seed an zufälligen Stellen – Anzahl und Größe sind fest.

const W := 1024
const H := 512
const F := 128
const BASE := 120            # Bodenhöhe am Start
const SPAWN_X := 512


static func surface_at(x: int) -> int:
	var s := 118.0 + 14.0 * sin(x * 0.009 + 0.7) + 7.0 * sin(x * 0.027 + 2.1) + 3.0 * sin(x * 0.083)
	var d := absf(x - (SPAWN_X - 30))
	if d < 120.0:
		var t := clampf((d - 80.0) / 40.0, 0.0, 1.0)
		t = t * t * (3.0 - 2.0 * t)
		s = lerpf(BASE, s, t)
	return int(s)


static func generate(world: Node2D, seed_value: int) -> Dictionary:
	var cells: PackedByteArray = world.cells
	var E := Defs.mid("erde")
	var SA := Defs.mid("sand")
	var ST := Defs.mid("stein")
	var BR := Defs.mid("grundgestein")
	var WA := Defs.mid("wasser")
	var LA := Defs.mid("lava")
	var KN := Defs.mid("knolle")
	var KO := Defs.mid("kohle")
	var KU := Defs.mid("kupfererz")
	var surf := PackedInt32Array()
	surf.resize(W)
	for x in W:
		surf[x] = surface_at(x)

	# --- Grundschichten
	for x in W:
		var s := surf[x]
		var dirt_d := 34 + int(6.0 * sin(x * 0.05))
		var sand_d := 22 + int(5.0 * sin(x * 0.04))
		for y in range(s, H):
			var m := E if y < s + dirt_d else ST
			if x > 760 and y < s + sand_d:
				m = SA
			cells[y * W + x] = m | F

	# --- See (fest, links)
	var l0 := 110
	var l1 := 250
	var wl := maxi(surf[l0], surf[l1]) + 1
	for x in range(l0, l1 + 1):
		var basin := int(26.0 * sin(PI * float(x - l0) / float(l1 - l0)))
		for y in range(0, wl):
			cells[y * W + x] = 0
		for y in range(wl, wl + basin):
			cells[y * W + x] = WA
		surf[x] = wl

	# --- feste Höhlen
	for x in range(3, W - 3):
		var c1 := 230.0 + 22.0 * sin(x * 0.011) + 8.0 * sin(x * 0.037)
		var h1 := 5.0 + 3.0 * sin(x * 0.05 + 1.0)
		var c2 := 340.0 + 30.0 * sin(x * 0.007 + 2.0)
		var h2 := 7.0 + 4.0 * sin(x * 0.03)
		for y in range(int(c1 - h1), int(c1 + h1)):
			cells[y * W + x] = 0
		for y in range(int(c2 - h2), int(c2 + h2)):
			cells[y * W + x] = 0
	# Lavakammern
	for r in [[150, 330], [600, 820]]:
		var a: int = r[0]
		var b: int = r[1]
		for x in range(a, b):
			var t := float(x - a) / float(b - a)
			var hh := int(14.0 * sin(PI * t)) + 2
			var cy := H - 32
			for y in range(cy - hh, cy + hh):
				cells[y * W + x] = LA if y > cy else 0

	# --- Vorkommen (Seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var replace := {E: true, ST: true, SA: true}
	# garantiert in Startnähe, Position je Seed
	var side := 1 if rng.randi() % 2 == 0 else -1
	_blob(cells, SPAWN_X + side * rng.randi_range(25, 70), BASE + rng.randi_range(10, 22), 9, KN, replace, rng)
	_blob(cells, SPAWN_X - side * rng.randi_range(40, 110), BASE + rng.randi_range(42, 60), 8, KO, replace, rng)
	var spec := [
		[KN, 16, 8, 60, 6, 11],
		[KO, 16, 40, 200, 6, 12],
		[KU, 14, 110, 330, 5, 10],
		[SA, 10, 20, 200, 7, 14],
		[WA, 6, 60, 260, 4, 8],
	]
	for sp in spec:
		for n in int(sp[1]):
			var x := rng.randi_range(20, W - 20)
			var y := mini(surf[x] + rng.randi_range(int(sp[2]), int(sp[3])), H - 40)
			_blob(cells, x, y, rng.randi_range(int(sp[4]), int(sp[5])), int(sp[0]), replace, rng)

	# --- Ränder aus Grundgestein
	for y in H:
		for x in [0, 1, W - 2, W - 1]:
			cells[y * W + x] = BR | F
	for x in W:
		var bh := 3 + int(2.0 * sin(x * 0.13))
		for y in range(H - bh, H):
			cells[y * W + x] = BR | F

	# Startplatz freiräumen
	for x in range(SPAWN_X - 110, SPAWN_X + 50):
		for y in range(0, BASE):
			cells[y * W + x] = 0
	return {
		"spawn": Vector2i(SPAWN_X, BASE),
		"ziel": Vector2i(SPAWN_X - 92, BASE - int(Defs.machines["mutterknolle"]["h"])),
	}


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
