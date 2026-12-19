extends RefCounted
## Kartenaufbau. Seit 0.8 (Kartenversion 3) ist die Welt dreimal so breit und hat sechs Biome,
## von links nach rechts: Eisberg (mit Eismeer), Bambuswald, Dschungel, Wiese (Start), Savanne, Wüste.
## Darunter liegt überall massiver Fels mit einem großen Höhlensystem.
## Die Karte ist FEST (Oberfläche, Biome, Hallen, Gänge, Truhen-Plätze sind in jeder Welt gleich).
## Nur Vorkommen und Truheninhalt hängen am Seed.
## Welten bis 0.7 (Kartenversion 1 und 2, 1024 x 512) laden weiter aus dem Spielstand.

const MAP_VERSION := 4       # 4 = fünf Schichten auf 3200 Zellen Tiefe, Produktreviere, Bossnester
const MOND := 10             # fremde Planeten (sterne.gd)
const FROST := 11
const PLANET_W := 2048
const KRATER := [[180, 46, 22], [420, 70, 30], [655, 34, 16], [820, 52, 24], [1240, 60, 28], [1430, 30, 14], [1610, 84, 36], [1850, 44, 20]]
const F := 128
const BASE := 150            # Bodenhöhe am Start
const SPAWN_X := 1536
const SEA_END := 170         # Eismeer ganz links
const SEA_LEVEL := 172

## Harte Grenzen teilen die Tiefe in Schichten. Dazwischen liegt lückenlos Gestein, das erst eine bessere Spitzhacke
## bricht. Werte: Mitte der Grenze in Zellen. Karten der Version 3 (1.0 bis 1.2) haben zwei Grenzen, neue vier.
const GRENZEN_ALT := [322, 452]
const GRENZEN_NEU := [600, 1250, 1900, 2550]
const STOFF_ALT := ["panzerfels", "runenfels"]
const STOFF_NEU := ["panzerfels", "runenfels", "glutkruste", "herzschale"]
const SCHICHTEN := ["Krume", "Steinreich", "Kristallreich", "Glutreich", "Herzgrund"]
static var GRENZEN: Array = GRENZEN_NEU
static var GRENZ_STOFF: Array = STOFF_NEU
const GRENZ_HALB := 7


static func setze_version(v: int) -> void:
	if v == 3 or v == 4:
		GRENZEN = GRENZEN_ALT if v == 3 else GRENZEN_NEU
		GRENZ_STOFF = STOFF_ALT if v == 3 else STOFF_NEU


static func grenze(i: int, x: float) -> int:
	return int(GRENZEN[i]) + int(3.0 * sin(x * 0.021 + i * 2.0) + 1.5 * sin(x * 0.09))


## 0 = oben, dann je harter Grenze eine Schicht tiefer
static func schicht(x: float, y: float) -> int:
	var n := 0
	for i in GRENZEN.size():
		if y >= grenze(i, x):
			n = i + 1
	return n


## Begrüßung beim ersten Schritt in eine tiefere Schicht
static func schicht_text(L: int, version: int) -> String:
	if version == 3:
		return ["", "Mittlere Tiefe: Faulige streifen hier umher und sind stärker.", "Tiefste Schicht: Hier hausen die stärksten Faulige."][L]
	return ["", "Steinreich: kühl und weit, mit Gold und dem ersten Mana. Faulige streifen hier umher.",
		"Kristallreich: Hier wächst das Mana. Die Fauligen sind noch stärker.",
		"Glutreich: Lava gibt Erdwärme, und die Erze sind reich. Pass auf, wohin du trittst.",
		"Herzgrund: Tiefer geht es nicht. Irgendwo hier schläft das Erdherz."][L]


## Feste Orte der neuen Karte: [Art, Mitte x, Mitte y, halbe Breite, halbe Höhe]. In jeder Schicht etwas Eigenes.
const ORTE := [
	["wurzel", 2150, 440, 130, 46],     # Wurzelhalle in der Krume
	["see", 900, 900, 190, 62],         # Stiller See im Steinreich
	["saal", 2560, 800, 150, 70],       # Säulensaal im Steinreich
	["dom", 1536, 1560, 150, 96],       # Kristalldom unter dem Start
	["dom", 2480, 1640, 100, 64],
	["lava", 760, 2230, 200, 60],       # Lavasee im Glutreich
	["lava", 2150, 2300, 230, 56],
	["herz", 1536, 2960, 170, 92],      # Herzkammer
]
## Bossnester: [Boss, Mitte x, Boden y]. Innen leer, Wand aus dem Stoff der Grenze darunter: Erst mit der Beute bricht man sie.
const NESTER := [["ruebrecht", 1180, 560], ["kuerbrand", 2050, 1200], ["zwiebold", 900, 1850]]
const NEST_W := 170
const NEST_H := 56
const NEST_WAND := 4


## Liegt die Stelle in einem Bossnest oder an einem festen Ort (samt Rand)?
static func belegt(x: float, y: float, rand: float) -> bool:
	for n in NESTER:
		if absf(x - n[1]) < NEST_W / 2 + NEST_WAND + rand and y > n[2] - NEST_H - NEST_WAND - rand and y < n[2] + NEST_WAND + rand:
			return true
	for o in ORTE:
		if absf(x - o[1]) < o[3] + rand and absf(y - o[2]) < o[4] + rand:
			return true
	return false


static func bossraeume() -> Array:
	return NESTER.map(func(n): return {"key": n[0], "x": int(n[1]) - NEST_W / 2, "y": int(n[2]) - NEST_H, "w": NEST_W, "h": NEST_H})


## Größe der Welt, die gerade erzeugt wird (aus world.W / world.H)
static var W := 3072
static var H := 3200

## Biome: Schlüssel, linker Rand (x), Grasart (Blau-Kanal im Relief, siehe gelaende.gdshader), Hügelfarbe hinten
const BIOMES := [
	["eis", 0, 130, Color(0.86, 0.93, 1.0, 0.9)],
	["bambus", 500, 205, Color(0.62, 0.84, 0.42, 0.75)],
	["dschungel", 960, 230, Color(0.2, 0.52, 0.28, 0.85)],
	["wiese", 1340, 255, Color(0.45, 0.74, 0.45, 0.0)],
	["savanne", 1740, 180, Color(0.86, 0.72, 0.4, 0.85)],
	["wueste", 2300, 155, Color(0.97, 0.85, 0.6, 0.9)],
]
const BLEND := 40            # halbe Breite der Übergänge zwischen Biomen


static func biome_at(x: int) -> int:
	for i in range(BIOMES.size() - 1, -1, -1):
		if x >= int(BIOMES[i][1]):
			return i
	return 0


static func biome_key(x: int, version: int = MAP_VERSION) -> String:
	return "wiese" if not version in [3, 4] else str(BIOMES[biome_at(x)][0])


## Aussehen einer Spalte: Grasart und Hügelfarbe im Hintergrund (weich übergeblendet)
static func biome_look(x: int, version: int = MAP_VERSION) -> Dictionary:
	if version == MOND:
		return {"gras": 255, "huegel": Color(0.78, 0.71, 0.56, 1.0)}
	if version == FROST:
		return {"gras": 130, "huegel": Color(0.72, 0.86, 0.97, 1.0)}
	if version < 3:
		return {"gras": 255, "huegel": Color(0, 0, 0, 0)}
	var col: Color = BIOMES[0][3]
	for i in range(1, BIOMES.size()):
		col = col.lerp(BIOMES[i][3], _edge(x, int(BIOMES[i][1])))
	return {"gras": int(BIOMES[biome_at(x)][2]), "huegel": col}


## Fürs Waldbild am Horizont: Biom links und rechts der nächsten Grenze und der Anteil des rechten (breit übergeblendet)
static func biome_mix(x: int, version: int = MAP_VERSION) -> Color:
	if not version in [3, 4]:
		return Color8(3, 3, 0)
	for i in range(1, BIOMES.size()):
		var e := int(BIOMES[i][1])
		if absi(x - e) < 90:
			return Color8(i - 1, i, int((x - e + 90) / 180.0 * 255.0))
	var b := biome_at(x)
	return Color8(b, b, 0)


static func _edge(x: float, e: int) -> float:
	var t := clampf((x - (e - BLEND)) / (2.0 * BLEND), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func surface_at(x: int, version: int = MAP_VERSION) -> int:
	if version == 1:
		return _surface_v1(x)
	if version == 2:
		return _surface_v2(x)
	if version == MOND or version == FROST:
		return _planet_surface(x, version)
	var s := _biome_height(0, x)
	for i in range(1, BIOMES.size()):
		var t := _edge(x, int(BIOMES[i][1]))
		if t > 0.0:
			s = lerpf(s, _biome_height(i, x), t)
	var d := absf(x - (SPAWN_X - 10))
	if d < 170.0:
		var t := clampf((d - 112.0) / 58.0, 0.0, 1.0)
		t = t * t * (3.0 - 2.0 * t)
		s = lerpf(BASE, s, t)
	return int(clampf(s, 30.0, 236.0))


## Seen (Mitte, halbe Breite, Tiefe): Bergsee im Bambuswald, Teiche im Dschungel, Oase in der Wüste
const SEEN := [[690, 34, 16], [1060, 16, 8], [1190, 22, 10], [1290, 12, 6], [2560, 22, 9]]


const UFER := 40             # so weit reicht die schräge Böschung am höheren Ufer


static func bed_s(cx: int) -> int:
	return Defs.mid("sand") if cx == 2560 else Defs.mid("erde")


## Bis zu dieser Zeile ist hinter dem Gelände Himmel, darunter Höhlenwand. Über Seen reicht er bis zum Grund.
static func himmel_bis(x: int, version: int = MAP_VERSION) -> int:
	var s := surface_at(x, version)
	if not version in [3, 4]:
		return s
	for lk in SEEN:
		var hw: int = lk[1]
		if absi(x - int(lk[0])) < hw + UFER:
			var wl := maxi(surface_at(int(lk[0]) - hw, version), surface_at(int(lk[0]) + hw, version)) + 2
			if absi(x - int(lk[0])) > hw:
				return maxi(s, int(wl - (absi(x - int(lk[0])) - hw) * 0.8))
			return maxi(s, wl + int(int(lk[2]) * sin(PI * float(x - int(lk[0]) + hw) / (2.0 * hw))))
	return s


static func _plateau(x: float, c: float, half: float) -> float:
	var t := clampf((half + 10.0 - absf(x - c)) / 10.0, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _biome_height(b: int, x: float) -> float:
	match b:
		0:  # Eisberg: Gletscher mit zackigen Gipfeln, links das Eismeer
			var s := 150.0 + 4.0 * sin(x * 0.07)
			s -= 92.0 * exp(-pow((x - 320.0) / 72.0, 2.0)) + 44.0 * exp(-pow((x - 438.0) / 34.0, 2.0))
			s += 6.0 * absf(sin(x * 0.19)) + 3.0 * sin(x * 0.53)
			var sea := 214.0 + 9.0 * sin(x * 0.045)
			var t := clampf((x - (SEA_END - 50)) / 70.0, 0.0, 1.0)
			return lerpf(sea, s, t * t * (3.0 - 2.0 * t))
		1:  # Bambuswald: sanfte Hügel
			return 146.0 + 12.0 * sin(x * 0.021 + 1.0) + 6.0 * sin(x * 0.057)
		2:  # Dschungel: tiefer und feucht
			return 160.0 + 7.0 * sin(x * 0.027) + 4.0 * sin(x * 0.083)
		3:  # Wiese
			var s := 142.0 + 10.0 * sin(x * 0.011 + 0.7) + 6.0 * sin(x * 0.031 + 2.1)
			return s - 26.0 * exp(-pow((x - 1700.0) / 34.0, 2.0))
		4:  # Savanne: weit und flach, zwei Tafelberge
			var s := 152.0 + 4.0 * sin(x * 0.013) + 3.0 * sin(x * 0.041)
			return s - 30.0 * _plateau(x, 1930.0, 26.0) - 22.0 * _plateau(x, 2170.0, 18.0)
		_:  # Wüste: Dünen, eine Oase, ein Sandsteinfelsen
			var s := 150.0 + 13.0 * sin(x * 0.017 + 0.5) + 6.0 * sin(x * 0.043) + 3.0 * sin(x * 0.11)
			s += 12.0 * exp(-pow((x - 2560.0) / 34.0, 2.0))
			return s - 44.0 * _plateau(x, 2800.0, 34.0)


## Karte bis 0.3
static func _surface_v1(x: int) -> int:
	var s := 118.0 + 14.0 * sin(x * 0.009 + 0.7) + 7.0 * sin(x * 0.027 + 2.1) + 3.0 * sin(x * 0.083)
	var d := absf(x - (512 - 30))
	if d < 120.0:
		var t := clampf((d - 80.0) / 40.0, 0.0, 1.0)
		t = t * t * (3.0 - 2.0 * t)
		s = lerpf(120.0, s, t)
	return int(s)


## Karte 0.4 bis 0.7
static func _surface_v2(x: int) -> int:
	var s := 112.0 + 10.0 * sin(x * 0.011 + 0.7) + 6.0 * sin(x * 0.031 + 2.1)
	# zwei Felsmassive links und rechts vom Start
	s -= 58.0 * exp(-pow((x - 262.0) / 62.0, 2.0)) + 66.0 * exp(-pow((x - 846.0) / 78.0, 2.0)) + 24.0 * exp(-pow((x - 716.0) / 34.0, 2.0))
	# Basaltstufen: Säulen unterschiedlicher Höhe
	var col := floorf(x / 7.0)
	s += 5.0 * sin(col * 2.7) + 3.0 * sin(col * 5.9 + 1.0)
	var d := absf(x - (512 - 10))
	if d < 170.0:
		var t := clampf((d - 112.0) / 58.0, 0.0, 1.0)
		t = t * t * (3.0 - 2.0 * t)
		s = lerpf(120.0, s, t)
	return int(clampf(s, 26.0, 150.0))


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


static func generate(world: Node2D, seed_value: int) -> Dictionary:
	W = world.W
	H = world.H
	setze_version(MAP_VERSION)
	var cells: PackedByteArray = world.cells
	var E := Defs.mid("erde")
	var SA := Defs.mid("sand")
	var ST := Defs.mid("stein")
	var BA := Defs.mid("basalt")
	var BR := Defs.mid("grundgestein")
	var WA := Defs.mid("wasser")
	var LA := Defs.mid("lava")
	var KN := Defs.mid("knolle")
	var MA := Defs.mid("manakristall")
	var HO := Defs.mid("holz")
	var SN := Defs.mid("schnee")
	var IC := Defs.mid("eis")
	var SS := Defs.mid("sandstein")
	var fix := RandomNumberGenerator.new()      # feste Karte: immer gleich
	fix.seed = 4242
	var rough := noise_bytes(7, 0.045, W, H)
	var surf := PackedInt32Array()
	surf.resize(W)
	var bio := PackedByteArray()
	bio.resize(W)
	for x in W:
		surf[x] = surface_at(x)
		# Grenze der Biome im Boden leicht verzahnt
		bio[x] = biome_at(x + int(14.0 * sin(x * 0.13)))

	# --- massiver Fels, oben je Biom bedeckt, im Glutreich und im Herzgrund immer mehr Basalt
	cells.fill(ST | F)
	for x in W:
		var s := surf[x]
		var b := bio[x]
		var slope := absi(surf[mini(W - 1, x + 5)] - surf[maxi(0, x - 5)])
		var c1 := E
		var n1 := clampi(11 + int(4.0 * sin(x * 0.05)) - slope, 0, 14)
		var c2 := ST
		var n2 := 0
		match b:
			0:
				c1 = SA if x < SEA_END else SN
				n1 = 4 if x < SEA_END else clampi(9 + int(3.0 * sin(x * 0.08)) - slope / 3, 3, 12)
				c2 = IC
				n2 = 0 if x < SEA_END else 10 + int(4.0 * sin(x * 0.04))
			1:
				n1 = clampi(13 + int(3.0 * sin(x * 0.06)) - slope, 2, 16)
			2:
				n1 = clampi(17 + int(4.0 * sin(x * 0.05)) - slope, 4, 20)
			4:
				n1 = clampi(8 + int(3.0 * sin(x * 0.07)) - slope * 2, 0, 11)
			5:
				c1 = SA
				n1 = clampi(18 + int(5.0 * sin(x * 0.03)) - slope, 3, 24)
				c2 = SS
				n2 = 24 + int(6.0 * sin(x * 0.021))
		# tiefer Boden am Start, läuft zu den Seiten sanft aus
		var nah := clampf((190.0 - absf(x - (SPAWN_X - 10))) / 70.0, 0.0, 1.0)
		if nah > 0.0:
			n1 = maxi(n1, int(lerpf(n1, 24.0 + 3.0 * sin(x * 0.09), nah * nah * (3.0 - 2.0 * nah))))
		# Unterkante der Deckschicht nicht wie mit dem Lineal
		n1 += int((rough[(s + 30) * W + x] - 128) / 22.0) if n1 > 4 else 0
		# an den Biomgrenzen laufen die Deckschichten dünn aus, statt senkrecht abzubrechen
		for bi in range(1, BIOMES.size()):
			var ab := absf(x + 14.0 * sin(x * 0.13) - float(BIOMES[bi][1]))
			if ab < 46.0:
				n2 = int(n2 * smoothstep(0.0, 46.0, ab))
				n1 = mini(n1, 5 + int(ab * 0.45))
		for y in s:
			cells[y * W + x] = 0
		for y in range(s, s + n1 + n2):
			cells[y * W + x] = (c1 if y < s + n1 else c2) | F
	for y in range(1800, H - 1, 2):          # je 2 x 2 Zellen, die Kante rauht der Shader auf
		var ab := 200 - (y - 1900) / 8
		for x in range(0, W, 2):
			var i := y * W + x
			if rough[i] > ab:
				cells[i] = BA | F
				cells[i + 1] = BA | F
				cells[i + W] = BA | F
				cells[i + W + 1] = BA | F

	# --- Höhlensystem: feste Hallen, in jeder Schicht etwas anders, Gänge dazwischen, Eingänge je Biom
	# Halle: [x, y, halbe Breite, halbe Höhe, Flüssigkeit, Truhe (Schicht) oder -1, Versatz der Truhe, Reihe]
	var halls: Array = [[SPAWN_X + 100, BASE + 56, 44, 20, "", 0, 24, 0]]   # Vorhalle am Start
	# Reihen: Mitte, Streuung. Zwischen den Reihen liegt immer genug Fels für Adern und Werke.
	var reihen := [[236, 24], [385, 22], [515, 20], [720, 45], [885, 40], [1060, 45], [1360, 40], [1535, 45], [1740, 50], [2010, 45], [2190, 40], [2400, 50], [2660, 45], [2850, 45], [3060, 30]]
	for L in reihen.size():
		var sch := 0 if L < 3 else L / 3
		var x := 70 + fix.randi_range(0, 90)
		while x < W - 70:
			var rx: int = fix.randi_range(36, 66) + [0, 8, 4, 14, 10][sch]
			var ry: int = fix.randi_range(17, 25) + [0, 3, 10, 2, 6][sch]
			var y := int(reihen[L][0]) + fix.randi_range(-int(reihen[L][1]), int(reihen[L][1]))
			y = maxi(y, surf[x] + ry + (34 if L == 0 else 0))
			var frei: bool = not (L == 0 and absi(x - int(halls[0][0])) < 120) and y + ry < H - 30 and not belegt(x, y, rx + 12)
			if L > 2 and fix.randf() < 0.22:
				frei = false                     # Lücken: dort ist massiver Fels
			if frei:
				var liq := ""
				var r := fix.randf()
				match sch:
					0:
						liq = "wasser" if r < 0.12 else ""
					1:
						liq = "wasser" if r < 0.22 else ""
					2:
						liq = "wasser" if r < 0.1 else ("lava" if r < 0.16 else "")
					3:
						liq = "lava" if r < 0.5 else ""
					4:
						liq = "lava" if r < 0.25 else ""
				var truhe: bool = liq == "" and fix.randf() < [0.6, 0.4, 0.35, 0.35, 0.4][sch]
				halls.append([x, y, rx, ry, liq, sch if truhe else -1, 0 if liq != "" else fix.randi_range(-rx / 2, rx / 2), L])
			x += fix.randi_range(130, 205) + [0, 25, 20, 10, 40][sch]
	for o in ORTE:
		var reihe := 0
		for L in reihen.size():
			if absi(int(reihen[L][0]) - int(o[2])) < absi(int(reihen[reihe][0]) - int(o[2])):
				reihe = L
		halls.append([o[1], o[2], o[3], o[4], {"see": "wasser", "lava": "lava"}.get(o[0], ""), -1, 0, reihe])
	for h in halls:
		_hall(cells, rough, h[0], h[1], h[2], h[3])
	# Gänge: Nachbarn in derselben Schicht, dazu je Halle eine Verbindung nach unten
	for i in halls.size():
		var a: Array = halls[i]
		var right := -1
		var down := -1
		for j in halls.size():
			if j == i:
				continue
			var b: Array = halls[j]
			if b[7] == a[7] and b[0] > a[0] and (right < 0 or b[0] < halls[right][0]):
				right = j
			if b[7] == a[7] + 1 and (down < 0 or absi(b[0] - a[0]) < absi(halls[down][0] - a[0])):
				down = j
		for j in [right, down if a[4] == "" else -1]:      # ein See liefe durch einen Gang nach unten aus
			if j >= 0 and absi(halls[j][0] - a[0]) < 300 and schicht(a[0], a[1]) == schicht(halls[j][0], halls[j][1]):
				_worm(cells, Vector2(a[0], a[1]), Vector2(halls[j][0], halls[j][1]), float(fix.randi_range(7, 9)), fix)
	var mouths := [SPAWN_X + 80, 262, 420, 640, 860, 1080, 1250, 1880, 2060, 2420, 2650, 2960]
	for mx in mouths:
		var best := 0
		for j in halls.size():
			if halls[j][7] == 0 and absi(halls[j][0] - mx) < absi(halls[best][0] - mx):
				best = j
		if mx == mouths[0]:
			best = 0
		_worm(cells, Vector2(mx, surf[mx] - 8), Vector2(halls[best][0], halls[best][1]), float(fix.randi_range(8, 10)), fix)

	# --- Bossnester: erst ein Gang von der nächsten trockenen Halle, dann Wand und leerer Raum darüber
	for q in NESTER.size():
		var cx := int(NESTER[q][1])
		var boden := int(NESTER[q][2])
		var halb := NEST_W / 2 + NEST_WAND
		var best: Array = []
		for h in halls:
			if h[4] != "" or absi(h[0] - cx) < halb + 24 or schicht(h[0], h[1]) != q:
				continue
			if best.is_empty() or Vector2(h[0] - cx, (h[1] - boden) * 2).length() < Vector2(best[0] - cx, (best[1] - boden) * 2).length():
				best = h
		var seite := 1 if best.is_empty() or best[0] > cx else -1
		var tuer := cx + seite * (halb + 16)
		if not best.is_empty():
			_worm(cells, Vector2(best[0], best[1]), Vector2(tuer, boden - 11), 9.0, fix)
		var wand := Defs.mid(GRENZ_STOFF[q]) | F
		for y in range(boden - NEST_H - NEST_WAND, boden + NEST_WAND):
			for x in range(cx - halb, cx + halb):
				var innen := absi(x - cx) < NEST_W / 2 or x == cx - NEST_W / 2
				cells[y * W + x] = 0 if innen and y >= boden - NEST_H and y < boden else wand
		# Eingang auf Bodenhöhe
		for y in range(boden - 20, boden):
			for k in range(NEST_W / 2 - 2, halb + 18):
				cells[y * W + cx + seite * k] = 0
		for k in range(halb, halb + 18):
			for y in range(boden, boden + 3):
				cells[y * W + cx + seite * k] = wand

	# --- Eismeer links: Wasser bis zum Meeresspiegel, Eisberge und Schollen
	for x in range(0, SEA_END + 60):
		for y in range(SEA_LEVEL, surf[x]):
			if cells[y * W + x] == 0:
				cells[y * W + x] = WA
	for b in [[34, 16, 12], [92, 20, 15], [146, 12, 9]]:
		var bx: int = b[0]
		var rx: int = b[1]
		var ry: int = b[2]
		var top := SEA_LEVEL - ry / 2 - 4
		for dy in range(-ry, ry + 1):
			for dx in range(-rx, rx + 1):
				var q := Vector2(float(dx) / rx, float(dy) / ry).length()
				var x := bx + dx
				var y := SEA_LEVEL + 2 + dy
				if x < 2 or q > 0.9 + 0.12 * sin(dx * 0.9 + dy * 0.4):
					continue
				if y < top and dy < 0 and absi(dx) > rx * (0.4 + 0.5 * float(y - (SEA_LEVEL + 2 - ry)) / ry):
					continue
				cells[y * W + x] = (SN if y < top - ry / 3 + 2 else IC) | F
	for x in range(2, SEA_END - 10):
		if cells[SEA_LEVEL * W + x] == WA and sin(x * 0.21) + 0.6 * sin(x * 0.57) > 0.6:
			cells[SEA_LEVEL * W + x] = IC | F

	# --- Seen: Bergsee im Bambuswald, Teiche im Dschungel, Oase in der Wüste
	for lk in SEEN:
		var cx: int = lk[0]
		var hw: int = lk[1]
		var depth: int = lk[2]
		var wl := maxi(surf[cx - hw], surf[cx + hw]) + 2
		for x in range(cx - hw, cx + hw + 1):
			var basin := int(depth * sin(PI * float(x - cx + hw) / (2.0 * hw)))
			for y in range(0, wl):
				cells[y * W + x] = 0
			for y in range(wl, wl + basin):
				cells[y * W + x] = WA
			var bed := SA if cx == 2560 else E
			for y in range(wl + basin, wl + basin + 4):
				cells[y * W + x] = bed | F
			surf[x] = wl
		# Das höhere Ufer fällt schräg zum Wasser ab
		for seite in [-1, 1]:
			for k in range(1, UFER):
				var x := cx + int(seite) * (hw + k)
				var ab := int(wl - k * 0.8)
				if ab <= surf[x]:
					break
				for y in range(surf[x], ab):
					cells[y * W + x] = 0
				for y in range(ab, ab + 4):
					if cells[y * W + x] != 0:
						cells[y * W + x] = bed_s(cx) | F
				surf[x] = ab

	# --- Vorkommen (Seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var replace := {E: true, ST: true, SA: true, BA: true, SS: true, SN: true, IC: true}
	var side := 1 if rng.randi() % 2 == 0 else -1
	# garantiert in Startnähe: Knollen in der Erde
	_blob(cells, SPAWN_X + side * rng.randi_range(25, 70), BASE + rng.randi_range(9, 15), 8, KN, replace, rng)
	_blob(cells, SPAWN_X - side * rng.randi_range(30, 60), BASE + rng.randi_range(9, 15), 6, KN, replace, rng)
	# Erze liegen nur noch rund um echte Adern (fabrik.gd, _spuren): Wer Brocken sieht, ist nah dran.
	# Anzahl, Tiefe von/bis unter der Oberfläche, Größe von/bis; die letzte Spalte bevorzugt ein Biom
	var spec := [
		[E, 100, 25, 430, 7, 14, -1],
		[SA, 30, 20, 400, 6, 12, 5],
		[KN, 30, 10, 90, 5, 8, 2],
		[WA, 15, 60, 400, 4, 8, -1],
		[WA, 24, 500, 1050, 5, 9, -1],
	]
	for sp in spec:
		for n in int(sp[1]):
			var x := rng.randi_range(20, W - 20)
			# ein Drittel landet im bevorzugten Biom
			if int(sp[6]) >= 0 and n % 3 == 0:
				var bi := int(sp[6])
				var x0 := int(BIOMES[bi][1])
				var x1 := W - 20 if bi == BIOMES.size() - 1 else int(BIOMES[bi + 1][1])
				x = rng.randi_range(maxi(20, x0), x1)
			var y := mini(surf[x] + rng.randi_range(int(sp[2]), int(sp[3])), H - 24)
			_blob(cells, x, y, rng.randi_range(int(sp[4]), int(sp[5])), int(sp[0]), replace, rng)

	# --- Höhlenböden mit Erde, hängende Wurzeln (im Eis Eiszapfen), Kristalle in der Tiefe
	var zi := cells.find(0, 60 * W)
	while zi >= 0 and zi < (H - 14) * W:
		var x := zi % W
		var y := zi / W
		if x >= 4 and x < W - 4 and y >= surf[x] + 8:
			var i := zi
			var b := bio[x]
			var tief := y >= grenze(0, x)
			var hang := IC if b == 0 and not tief else HO
			var hang_n := 26 if hang == IC else (900 if tief else 150)
			var below := cells[i + W]
			if below == (ST | F) or below == (BA | F):
				# oben flache Polster aus Erde, an den Rändern dünn; tiefer bleibt der Fels blank
				var dick := (rough[(y % 64) * W + x] - 104) / 14 if not tief else 0
				if dick > 0:
					var floor_m := SN if b == 0 and y < surf[x] + 120 else (SA if b == 5 and y < surf[x] + 120 else E)
					for k in range(1, mini(dick, 6) + 1):
						if cells[i + k * W] == (ST | F) or cells[i + k * W] == (BA | F):
							cells[i + k * W] = floor_m | F
				elif y > GRENZEN[1] and y < GRENZEN[2] and fix.randi() % 60 == 0:
					_crystal(cells, x, y, fix.randi_range(3, 8), MA)
			var above := cells[i - W]
			if (above == (ST | F) or above == (E | F) or above == (IC | F)) and fix.randi() % hang_n == 0:
				var l := fix.randi_range(4, 17) if hang == HO else fix.randi_range(3, 9)
				var rx := x
				for k in l:
					var ri := (y + k) * W + rx
					if cells[ri] != 0:
						break
					cells[ri] = hang | F
					if hang == HO and k < l / 2 and cells[ri + 1] == 0:
						cells[ri + 1] = HO | F
					if hang == IC and k < l / 3 and cells[ri + 1] == 0:
						cells[ri + 1] = IC | F
					if hang == HO and fix.randi() % 4 == 0:
						rx = clampi(rx + fix.randi_range(-1, 1), 4, W - 5)
		zi = cells.find(0, zi + 1)

	# --- Flüssigkeiten in den Hallen: ein Becken in den Boden, dann bis knapp darüber auffüllen
	for h in halls:
		if h[4] == "":
			continue
		var liq := WA if h[4] == "wasser" else LA
		var cx: int = h[0]
		var fy: int = h[1]
		while fy < H - 20 and cells[fy * W + cx] == 0:
			fy += 1
		var pw := int(h[2] * 0.7)
		var pd := int(h[3] * 0.55) + 4
		for dx in range(-pw, pw + 1):
			var d := int(pd * sqrt(maxf(0.0, 1.0 - pow(float(dx) / pw, 2.0))))
			for y in range(fy - 1, mini(H - 14, fy + d)):
				cells[y * W + cx + dx] = liq
		for y in range(fy - 3, fy - 1):
			for x in range(maxi(4, cx - h[2]), mini(W - 4, cx + h[2])):
				if cells[y * W + x] == 0:
					cells[y * W + x] = liq

	# --- Tropfsteine an den Decken der Hallen
	for h in halls:
		for n in fix.randi_range(3, 7):
			_zapfen(cells, h[0] + fix.randi_range(-h[2], h[2]), h[1], fix.randi_range(5, 13), fix.randi_range(2, 4))

	# --- Truhen: auf Sockeln in den Hallen, dazu verschlossene Basaltkammern
	var chests: Array = []
	for h in halls:
		if int(h[5]) >= 0:
			chests.append(_chest_place(cells, h[0] + h[6], h[1], int(h[5]), ST | F))
	for k in 24:
		var vx := 130 + (k % 12) * 250 + fix.randi_range(-40, 40)
		var vy := fix.randi_range(2000, 2480) if k < 12 else fix.randi_range(2620, H - 60)
		if belegt(vx, vy, 36):
			continue
		for dy in range(-17, 18):
			for dx in range(-24, 25):
				var q := Vector2(dx / 24.0, dy / 17.0).length()
				if q <= 1.0:
					cells[(vy + dy) * W + vx + dx] = 0 if q < 0.66 else BA | F
		chests.append(_chest_place(cells, vx, vy, 3 + k / 12, BA | F))

	_schmuecke(cells, fix)

	# --- Pflanzen je Biom
	var tx := 8
	while tx < W - 30:
		var b := biome_at(tx)
		var step: int = [26, 5, 24, 28, 64, 34][b]
		tx += fix.randi_range(step * 2 / 3, step * 4 / 3)
		if tx >= W - 20 or absi(tx - (SPAWN_X - 25)) < 106 or absi(tx - mouths[0]) < 16:
			continue
		var gy := 1
		while gy < H - 20 and cells[gy * W + tx] == 0:
			gy += 1
		var g := cells[gy * W + tx]
		if gy > surf[tx] + 6:
			continue                      # Höhleneingang: hier wächst nichts
		match biome_at(tx):
			0:
				if tx > SEA_END + 10 and g == (SN | F) and fix.randf() < 0.55:
					_conifer(cells, tx, gy, fix)
			1:
				if g == (E | F):
					if fix.randf() < 0.07:
						_tree(cells, tx, gy, fix)
					else:
						_bamboo(cells, tx, gy, fix)
			2:
				if g == (E | F):
					if fix.randf() < 0.35:
						_ellipse(cells, tx, gy - 3, fix.randi_range(5, 9), fix.randi_range(3, 5), Defs.mid("urwaldlaub"), fix)
					else:
						_jungle_tree(cells, tx, gy, fix)
			3:
				if g == (E | F):
					_tree(cells, tx, gy, fix)
			4:
				if g == (E | F):
					_acacia(cells, tx, gy, fix)
			5:
				if g == (SA | F):
					if absi(tx - 2560) < 40:
						_palm(cells, tx, gy, fix)
					else:
						_cactus(cells, tx, gy, fix)
	for px in [2526, 2548, 2584, 2598]:
		var gy := 1
		while gy < H - 20 and cells[gy * W + px] == 0:
			gy += 1
		if cells[gy * W + px] == (SA | F):
			_palm(cells, px, gy, fix)

	# --- harte Grenzen zwischen den Schichten, sie verschließen auch Gänge und Spalten
	for i in GRENZEN.size():
		var hart := Defs.mid(GRENZ_STOFF[i]) | F
		for x in range(2, W - 2):
			var my := grenze(i, x)
			for y in range(my - GRENZ_HALB, my + GRENZ_HALB + 1):
				cells[y * W + x] = hart
			# Zacken über und unter dem Band, nur im Gestein
			var zu := clampi((rough[(60 + i * 90) * W + x] - 96) / 12, 0, 7)
			var zo := clampi((rough[(20 + i * 90) * W + x] - 96) / 12, 0, 7)
			for k in range(1, zu + 1):
				if cells[(my + GRENZ_HALB + k) * W + x] >= F:
					cells[(my + GRENZ_HALB + k) * W + x] = hart
			for k in range(1, zo + 1):
				if cells[(my - GRENZ_HALB - k) * W + x] >= F:
					cells[(my - GRENZ_HALB - k) * W + x] = hart
		# keine Truhe in der Grenze: Abgebaut ließe sie ein Loch. Sie rückt darüber.
		for c in chests:
			var cw := int(Defs.machines["truhe"].w)
			var ch := int(Defs.machines["truhe"].h)
			var dach := H
			for x in range(c.x, c.x + cw):
				dach = mini(dach, grenze(i, x) - GRENZ_HALB)
			if c.y + ch <= dach or c.y > dach + GRENZ_HALB * 2 + 8:
				continue
			c.y = dach - ch
			for x in range(c.x - 4, c.x + cw + 4):
				for y in range(c.y - 5, grenze(i, x) - GRENZ_HALB):
					cells[y * W + x] = hart if y >= dach else 0

	# --- Ränder aus Grundgestein
	for y in H:
		for x in [0, 1, W - 2, W - 1]:
			cells[y * W + x] = BR | F
	for x in W:
		var bh := 3 + int(2.0 * sin(x * 0.13))
		for y in range(H - bh, H):
			cells[y * W + x] = BR | F

	_settle_liquids(cells)
	for n in bossraeume():
		for y in range(n.y, n.y + n.h):
			for x in range(n.x, n.x + n.w):
				cells[y * W + x] = 0

	# Startplatz freiräumen
	for x in range(SPAWN_X - 110, SPAWN_X + 60):
		for y in range(0, BASE):
			cells[y * W + x] = 0
	return {
		"spawn": Vector2i(SPAWN_X, BASE),
		"ziel": Vector2i(SPAWN_X - 92, BASE - int(Defs.machines["mutterknolle"]["h"])),
		"chests": chests,
		"bossraeume": bossraeume(),
		"herz": Vector2i(1536, _boden(cells, 1536, 2960)),
	}


static func _boden(cells: PackedByteArray, x: int, y: int) -> int:
	while y < H - 14 and cells[y * W + x] == 0:
		y += 1
	return y


## Feste Orte ausschmücken: Wurzeln, Säulen, große Kristalle, Sockel für das Erdherz
static func _schmuecke(cells: PackedByteArray, fix: RandomNumberGenerator) -> void:
	var HO := Defs.mid("holz")
	var ST := Defs.mid("stein")
	var MA := Defs.mid("manakristall")
	for o in ORTE:
		var cx: int = o[1]
		var cy: int = o[2]
		var rx: int = o[3]
		match str(o[0]):
			"wurzel":
				for k in 16:
					var x := cx + fix.randi_range(-rx + 14, rx - 14)
					var y := cy
					while y > 4 and cells[y * W + x] == 0:
						y -= 1
					for l in fix.randi_range(18, 46):
						var dick := 2 if l < 14 else 1
						for dx in range(-dick, dick + 1):
							var i := (y + l) * W + clampi(x + dx + int(3.0 * sin(l * 0.17 + k)), 4, W - 5)
							if cells[i] == 0:
								cells[i] = HO | F
			"saal":
				for k in 5:
					var x := cx - rx + 50 + k * 50
					for y in range(cy - int(o[4]) - 8, cy + int(o[4]) + 8):
						var t := absf(y - cy) / float(o[4])
						for dx in range(-5 - int(9.0 * t * t), 6 + int(9.0 * t * t)):
							if cells[y * W + x + dx] == 0:
								cells[y * W + x + dx] = ST | F
			"dom":
				for k in 15:
					var x := cx + fix.randi_range(-rx + 16, rx - 16)
					var oben := k % 3 == 0
					var y := cy
					while y > 4 and y < H - 14 and cells[y * W + x] == 0:
						y += -1 if oben else 1
					var lang := fix.randi_range(12, 34)
					var neig := fix.randf_range(-0.35, 0.35)
					for l in range(-3, lang):
						var hw := int(4.5 * (1.0 - float(maxi(l, 0)) / lang)) + 1
						for dx in range(-hw, hw + 1):
							var i := (y + (l if oben else -l)) * W + x + dx + int(neig * l)
							if cells[i] == 0 or l < 0:
								cells[i] = MA | F
			"herz":
				var b := _boden(cells, cx, cy)
				for y in range(b, b + 8):
					for x in range(cx - 40, cx + 40):
						cells[y * W + x] = Defs.mid("herzschale") | F


## Flüssigkeit, die zur Seite oder nach unten ins Leere laufen würde, gleich entfernen.
## So liegt jeder See schon beim Start ruhig, und die Simulation muss nichts nachfließen lassen.
## Lässt an (x, gy) eine Pflanze wachsen, wie sie in diesem Biom vorkommt (für nachwachsende Bäume)
static func plant(cells: PackedByteArray, x: int, gy: int, fix: RandomNumberGenerator, version: int = MAP_VERSION) -> void:
	if version < 3:
		_tree(cells, x, gy, fix)
		return
	if version == FROST or version == MOND:
		_conifer(cells, x, gy, fix)
		return
	match biome_at(x):
		0:
			_conifer(cells, x, gy, fix)
		1:
			if fix.randf() < 0.07:
				_tree(cells, x, gy, fix)
			else:
				_bamboo(cells, x, gy, fix)
		2:
			_jungle_tree(cells, x, gy, fix)
		3:
			_tree(cells, x, gy, fix)
		4:
			_acacia(cells, x, gy, fix)
		5:
			if absi(x - 2560) < 40:
				_palm(cells, x, gy, fix)
			else:
				_cactus(cells, x, gy, fix)


static func _settle_liquids(cells: PackedByteArray) -> void:
	var kind: PackedByteArray = Defs.kind
	var q := PackedInt32Array()
	for i in range(W, W * (H - 1)):
		var c := cells[i]
		if c != 0 and c < F and kind[c] == Defs.LIQUID:
			if cells[i + W] == 0 or cells[i - 1] == 0 or cells[i + 1] == 0:
				q.append(i)
	var head := 0
	while head < q.size():
		var i := q[head]
		head += 1
		if cells[i] == 0:
			continue
		cells[i] = 0
		for n in [i - 1, i + 1, i - W]:
			if n < W or n >= W * (H - 1):
				continue
			var c := cells[n]
			if c != 0 and c < F and kind[c] == Defs.LIQUID:
				q.append(n)


## Zelle setzen, wenn frei und in der Welt
static func _put(cells: PackedByteArray, x: int, y: int, m: int) -> void:
	if x < 3 or x > W - 4 or y < 1 or y >= H - 6:
		return
	if cells[y * W + x] == 0:
		cells[y * W + x] = m | F


## Weiche Ellipse aus einem Material (nur in freie Zellen)
static func _ellipse(cells: PackedByteArray, cx: int, cy: int, rx: int, ry: int, m: int, fix: RandomNumberGenerator) -> void:
	for dy in range(-ry, ry + 1):
		for dx in range(-rx, rx + 1):
			var q := Vector2(float(dx) / maxi(1, rx), float(dy) / maxi(1, ry)).length()
			if q <= 0.82 + fix.randf() * 0.22:
				_put(cells, cx + dx, cy + dy, m)


## Tanne im Schnee
static func _conifer(cells: PackedByteArray, x: int, gy: int, fix: RandomNumberGenerator) -> void:
	var HO := Defs.mid("holz")
	var LB := Defs.mid("laub")
	var SN := Defs.mid("schnee")
	var h := mini(fix.randi_range(16, 30), gy - 6)
	if h < 10:
		return
	for k in range(4, h + 2):
		var w := int((h - k) * 0.42) + 1
		if (h - k) % 6 > 3:
			w -= 2
		for dx in range(-w, w + 1):
			_put(cells, x + dx, gy - k, LB)
		if (h - k) % 6 == 0:
			for dx in range(-w, w + 1, 2):
				_put(cells, x + dx, gy - k - 1, SN)
	for k in range(-2, h - 3):
		for dx in [0, 1]:
			cells[(gy - k - 1) * W + x + dx] = HO | F


## Bambushalm: dünn, hoch, mit Knoten und kleinen Blattbüscheln
static func _bamboo(cells: PackedByteArray, x: int, gy: int, fix: RandomNumberGenerator) -> void:
	var BB := Defs.mid("bambus")
	var LB := Defs.mid("laub")
	var h := mini(fix.randi_range(24, 62), gy - 6)
	if h < 12:
		return
	var w := 2 if fix.randf() < 0.45 else 1
	var lean := fix.randf_range(-0.06, 0.06)
	for k in range(-2, h):
		var xx := x + int(lean * k)
		for dx in w:
			var i := (gy - k - 1) * W + xx + dx
			if k < 0 or cells[i] == 0:
				cells[i] = BB | F
		if k > h * 0.45 and k % 7 == 3:
			var dir := 1 if (k / 7) % 2 == 0 else -1
			for t in fix.randi_range(3, 6):
				_put(cells, xx + (w if dir > 0 else -1) + dir * t, gy - k - 1 - t / 2, LB)
				_put(cells, xx + (w if dir > 0 else -1) + dir * t, gy - k - t / 2, LB)


## Urwaldriese: breiter Stamm mit Brettwurzeln, Kronen in zwei Etagen, Lianen
static func _jungle_tree(cells: PackedByteArray, x: int, gy: int, fix: RandomNumberGenerator) -> void:
	var HO := Defs.mid("holz")
	var UL := Defs.mid("urwaldlaub")
	var h := mini(fix.randi_range(40, 74), gy - 14)
	if h < 18:
		if h >= 8:
			_ellipse(cells, x, gy - 4, 6, 4, UL, fix)     # Busch
		return
	var top := gy - h
	# Kronen
	for c in [[0, 0, 21, 10], [-17, 5, 13, 8], [17, 4, 14, 8], [4, -8, 14, 8], [-9, -5, 11, 7], [0, 8, 10, 5]]:
		_ellipse(cells, x + c[0], top + c[1], c[2], c[3], UL, fix)
	var mid := gy - h * 55 / 100
	var ms := 1 if fix.randf() < 0.5 else -1
	_ellipse(cells, x + ms * 11, mid, 11, 6, UL, fix)
	_ellipse(cells, x + ms * 15, mid - 3, 7, 5, UL, fix)
	# Lianen
	for n in fix.randi_range(2, 5):
		var lx := x + fix.randi_range(-15, 15)
		var ly := top + fix.randi_range(4, 7)
		for k in fix.randi_range(8, maxi(9, h - 14)):
			var i := (ly + k) * W + lx
			if ly + k >= gy - 2 or (cells[i] != 0 and cells[i] != (UL | F)):
				break
			cells[i] = UL | F
	# Stamm
	for k in range(-3, h - 2):
		var w := 4 if k < h - 8 else 3
		if k < 5:
			w = 4 + (5 - k)
		for dx in range(-(w / 2), w - w / 2):
			cells[(gy - k - 1) * W + x + dx] = HO | F
	# Ast zur mittleren Krone
	for t in 9:
		cells[(mid + 2 - t / 3) * W + x + ms * (2 + t)] = HO | F


## Akazie: dünner, schiefer Stamm, flache breite Krone
static func _acacia(cells: PackedByteArray, x: int, gy: int, fix: RandomNumberGenerator) -> void:
	var HO := Defs.mid("holz")
	var AL := Defs.mid("akazienlaub")
	var h := mini(fix.randi_range(14, 26), gy - 8)
	if h < 8:
		return
	var lean := fix.randf_range(-0.35, 0.35)
	var tx := x + int(lean * h)
	var top := gy - h
	var rx := fix.randi_range(13, 19)
	for dy in range(-3, 3):
		var ww := rx - absi(dy + 1) * 3
		for dx in range(-ww, ww + 1):
			if fix.randf() < 0.92:
				_put(cells, tx + dx, top + dy, AL)
	for k in range(-2, h):
		var xx := x + int(lean * k)
		for dx in [0, 1]:
			cells[(gy - k - 1) * W + xx + dx] = HO | F
	# zwei Äste in die Krone
	for s in [-1, 1]:
		for t in 6:
			cells[(top + 4 - t / 2) * W + tx + s * t] = HO | F


## Kaktus mit ein bis zwei Armen
static func _cactus(cells: PackedByteArray, x: int, gy: int, fix: RandomNumberGenerator) -> void:
	var KA := Defs.mid("kaktus")
	var h := mini(fix.randi_range(7, 17), gy - 6)
	if h < 5:
		return
	for k in range(-1, h):
		for dx in [0, 1]:
			_put(cells, x + dx, gy - k - 1, KA)
	for s in ([-1, 1] if h > 11 else [1 if fix.randf() < 0.5 else -1]):
		var ay := gy - fix.randi_range(4, maxi(5, h - 4))
		var ax := x + (2 if s > 0 else -1)
		for t in 3:
			_put(cells, ax + s * t, ay, KA)
		var up := fix.randi_range(3, 6)
		for t in up:
			_put(cells, ax + s * 2, ay - t, KA)
			_put(cells, ax + s * 2 + s, ay - t, KA)


## Palme an der Oase
static func _palm(cells: PackedByteArray, x: int, gy: int, fix: RandomNumberGenerator) -> void:
	var HO := Defs.mid("holz")
	var LB := Defs.mid("laub")
	var h := mini(fix.randi_range(18, 28), gy - 8)
	if h < 10:
		return
	var bend := fix.randf_range(-7.0, 7.0)
	var tx := x
	for k in range(-2, h):
		var f := float(maxi(k, 0)) / h
		tx = x + int(bend * f * f)
		for dx in [0, 1]:
			cells[(gy - k - 1) * W + tx + dx] = HO | F
	var top := gy - h
	for a in [-2.6, -2.1, -1.4, -0.6, -0.1, 0.4]:
		var d := Vector2(sin(a), -cos(a) * 0.5)
		for t in 12:
			var droop := t * t * 0.045
			_put(cells, tx + int(d.x * t * 1.4), top + int(d.y * t + droop), LB)
			_put(cells, tx + int(d.x * t * 1.4), top + int(d.y * t + droop) + 1, LB)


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


## Tropfstein: von (x, y) zur Decke suchen und einen Kegel nach unten hängen, wenn darunter genug Platz bleibt
static func _zapfen(cells: PackedByteArray, x: int, y: int, l: int, hw: int) -> void:
	if x < 12 or x > W - 12 or cells[y * W + x] != 0:
		return
	var o := y
	while o > 4 and cells[o * W + x] == 0:
		o -= 1
	var stoff := cells[o * W + x]
	if stoff < F or o < y - 60 or Defs.passable[stoff & 127]:
		return
	var u := y
	while u < H - 14 and cells[u * W + x] == 0:
		u += 1
	l = mini(l, u - o - 20)
	if l < 4:
		return
	for dx in range(-hw - 2, hw + 3):
		var t := 1.0 - absf(dx) / (hw + 2.5)
		var len := int(l * t * t * (1.6 - 0.6 * t))
		var yy := o
		while yy > 4 and cells[yy * W + x + dx] == 0 and yy > o - 8:
			yy -= 1
		for k in range(yy + 1, o + 1 + len):
			if cells[k * W + x + dx] == 0:
				cells[k * W + x + dx] = stoff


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
	var g := fix.randf_range(0.95, 1.3)
	for c in [[0, 0, 11, 8], [-9, 4, 7, 6], [9, 3, 8, 6], [2, -7, 8, 6], [-5, -5, 6, 5], [4, 7, 7, 4]]:
		for q in [2, 3]:
			c[q] = int(c[q] * g)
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
	# Nest wie eine Ader: schräg gestreckt, am Rand unregelmäßig
	var ph := rng.randf() * TAU
	var ph2 := rng.randf() * TAU
	var dreh := rng.randf_range(-0.7, 0.7)
	var zug := rng.randf_range(1.15, 1.75)
	var ca := cos(dreh)
	var sa := sin(dreh)
	var fixed := mat | F
	if Defs.kind[mat] == Defs.LIQUID:
		fixed = mat
	for dy in range(-r, r + 1):
		for dx in range(-r * 2, r * 2 + 1):
			var x := cx + dx
			var y := cy + dy
			if x < 3 or x >= W - 3 or y < 1 or y >= H - 6:
				continue
			var u := (dx * ca + dy * sa) / zug
			var v := (dy * ca - dx * sa) * zug / 1.5
			var ang := atan2(v, u)
			var rr := float(r) * (0.74 + 0.1 * sin(ang + ph) + 0.12 * sin(ang * 2.0 + ph2) + 0.07 * sin(ang * 5.0 + ph * 3.0))
			if u * u + v * v > rr * rr:
				continue
			var i := y * W + x
			var c := cells[i]
			if c >= F and replace.has(c & 127):
				cells[i] = fixed


# ---------------------------------------------------------------- Fremde Planeten

static func _planet_surface(x: int, version: int) -> int:
	var s := 150.0
	if version == MOND:
		s += 8.0 * sin(x * 0.013 + 1.0) + 4.0 * sin(x * 0.037)
		for k in KRATER:
			var d: float = absf(x - k[0]) / k[1]
			if d < 1.0:
				s += k[2] * (1.0 - d * d) - k[2] * 0.3 * smoothstep(0.7, 1.0, d)
			elif d < 1.35:
				s -= k[2] * 0.3 * (1.35 - d) / 0.35
	else:
		s += 12.0 * sin(x * 0.009 + 2.0) + 6.0 * sin(x * 0.031) - 34.0 * pow(absf(sin(x * 0.0061)), 9.0)
		# Eisnadeln
		var z := fmod(x * 1.0, 97.0)
		if z < 16.0 and int(x / 97) % 3 != 0:
			s -= (8.0 - absf(z - 8.0)) * (2.0 + int(x / 97) % 4)
	var m := absf(x - PLANET_W / 2)
	if m < 130.0:
		var t := clampf((m - 70.0) / 60.0, 0.0, 1.0)
		s = lerpf(BASE, s, t * t * (3.0 - 2.0 * t))
	return int(clampf(s, 70.0, 200.0))


## Schälmond oder Frostling: Oberfläche, Höhlen, Vorkommen, Truhen
static func planet(world: Node2D, version: int, seed_value: int) -> Dictionary:
	W = world.W
	H = world.H
	var cells: PackedByteArray = world.cells
	var mond := version == MOND
	var ST := Defs.mid("stein")
	var BA := Defs.mid("basalt")
	var BR := Defs.mid("grundgestein")
	var MS := Defs.mid("mondstaub")
	var MG := Defs.mid("mondgestein")
	var SN := Defs.mid("schnee")
	var IC := Defs.mid("eis")
	var KE := Defs.mid("kaelteeis")
	var fix := RandomNumberGenerator.new()
	fix.seed = 4242 + version
	var rough := noise_bytes(7 + version, 0.045, W, H)
	var ridge := noise_bytes(21 + version, 0.013, W, H, func(n):
		n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		n.fractal_octaves = 2)
	var surf := PackedInt32Array()
	surf.resize(W)
	for x in W:
		surf[x] = _planet_surface(x, version)
	for x in W:
		var s := surf[x]
		var n1 := (14 if mond else 9) + int(4.0 * sin(x * 0.05))
		var n2 := 0 if mond else 22 + int(8.0 * sin(x * 0.021))
		for y in range(s, H):
			var i := y * W + x
			if y < s + n1:
				cells[i] = (MS if mond else SN) | F
			elif y < s + n1 + n2:
				cells[i] = IC | F
			elif rough[i] + (y - 360) / 2 > 205 + absi(ridge[i] - 128) / 8:
				cells[i] = BA | F
			else:
				cells[i] = (MG if mond else ST) | F
	var halls: Array = []
	for L in 2:
		var x := 90 + fix.randi_range(0, 60)
		while x < W - 80:
			var ry := fix.randi_range(16, 24)
			var y: int = maxi([250, 385][L] + fix.randi_range(-20, 24), surf[x] + ry + 40)
			if y + ry < H - 30:
				halls.append([x, y, fix.randi_range(36, 60), ry, L])
			x += fix.randi_range(180, 270)
	for h in halls:
		_hall(cells, rough, h[0], h[1], h[2], h[3])
	for i in halls.size():
		for j in range(i + 1, halls.size()):
			if halls[j][4] == halls[i][4] and j == i + 1 or halls[j][4] != halls[i][4] and absi(halls[j][0] - halls[i][0]) < 110:
				_worm(cells, Vector2(halls[i][0], halls[i][1]), Vector2(halls[j][0], halls[j][1]), 7.0, fix)
	for mx in [300, 760, 1330, 1760]:
		var best := 0
		for j in halls.size():
			if halls[j][4] == 0 and absi(halls[j][0] - mx) < absi(halls[best][0] - mx):
				best = j
		_worm(cells, Vector2(mx, surf[mx] - 8), Vector2(halls[best][0], halls[best][1]), 8.0, fix)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var replace := {ST: true, BA: true, MS: true, MG: true, SN: true, IC: true}
	var spec := [["golderz", 34, 60, 330, 4, 8], ["eisenerz", 40, 40, 330, 5, 10], ["manakristall", 24, 150, 330, 4, 7], ["kupfererz", 20, 60, 330, 5, 9]] if mond \
		else [["kaelteeis", 44, 30, 330, 4, 8], ["kohle", 36, 40, 330, 6, 11], ["kupfererz", 34, 50, 330, 5, 10], ["manakristall", 28, 120, 330, 4, 7]]
	for sp in spec:
		for n in int(sp[1]):
			var x := rng.randi_range(20, W - 20)
			_blob(cells, x, mini(surf[x] + rng.randi_range(int(sp[2]), int(sp[3])), H - 24), rng.randi_range(int(sp[4]), int(sp[5])), Defs.mid(sp[0]), replace, rng)
	# Kristalle auf den Höhlenböden
	for x in range(6, W - 6):
		for y in range(surf[x] + 30, H - 14):
			if cells[y * W + x] == 0 and cells[(y + 1) * W + x] >= F and fix.randi() % 60 == 0:
				_crystal(cells, x, y, fix.randi_range(3, 8), Defs.mid("manakristall") if mond else KE)
	var chests: Array = []
	for k in halls.size():
		if k % 2 == 0:
			chests.append(_chest_place(cells, halls[k][0], halls[k][1], 1 + halls[k][4], (MG if mond else ST) | F))
	for y in H:
		for x in [0, 1, W - 2, W - 1]:
			cells[y * W + x] = BR | F
	for x in W:
		for y in range(H - 4, H):
			cells[y * W + x] = BR | F
	var sx := W / 2
	for x in range(sx - 66, sx + 66):
		for y in BASE:
			cells[y * W + x] = 0
	world.cells = cells
	return {"spawn": Vector2i(sx, BASE), "chests": chests}
