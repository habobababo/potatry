extends Node2D
## Welt: Zellraster mit Fallsand-Simulation (läuft nur beim Host), Chunk-Rendering
## und fliegende Teilchen (Werfer, Sprühen).
##
## Zelle = 1 Byte: Bits 0–6 Material-ID, Bit 7 (FIXED) = fest im Gelände.
## Gelände bleibt stehen, bis man es abbaut; loses Material fällt.

## Größe je Welt: neue Welten 3072 x 3200, Welten bis 1.2 behalten 3072 x 640, bis 0.7 1024 x 512 (set_size)
const WorldGen := preload("res://scripts/worldgen.gd")
const NEW_W := 3072
const NEW_H := 3200
const CS := 32            # Chunkgröße in Zellen
var W := NEW_W
var H := NEW_H
var CW := W / CS
var CH := H / CS
const CELL := 2           # Pixel je Zelle
const LAGE := 128         # die Geländetextur liegt in Lagen von so vielen Zeilen, nur geänderte gehen an die Grafikkarte
const RELIEF_H := 512     # so tief reicht das Relief (Gras an der Oberfläche), darunter wiederholt sich nur die Körnung
const FIXED := 128
const MAX_FLY := 6000
const GRAV := 0.12        # Zellen / Tick²
var grav := GRAV
var schwere := 1.0        # Anteil der Schwerkraft für Figuren und Gegner
var leicht := false       # Schälmond: Loses fällt nur jeden vierten Tick
var frost := false        # Frostling: Wasser gefriert, wo nichts wärmt
var waerme: Array = []    # [x, y, Radius] der Wärmequellen (sterne.gd)

var cells := PackedByteArray()
var stamp := PackedByteArray()
var owner_map := PackedInt32Array()   # Maschinen-ID je Zelle (0 = keine)
var shade := PackedByteArray()      # loses Material: Körnung 0–3
var active := PackedByteArray()
var next_active := PackedByteArray()
var dirty := PackedByteArray()
var net_dirty := PackedByteArray()
var tick := 0
var machines: Node2D
var deko: Node2D           # Bewuchs (deko.gd), nur Zierde

# fliegende Teilchen (Position/Geschwindigkeit in Zellen)
var fx := PackedFloat32Array()
var fy := PackedFloat32Array()
var fvx := PackedFloat32Array()
var fvy := PackedFloat32Array()
var fm := PackedByteArray()

var _kind := PackedByteArray()
var _dens := PackedByteArray()
var _MACH := 0
var _WATER := -1
var _LAVA := -1
var _STONE := -1
var _ICE := -1
var _SNOW := -1
var _r := 1234567
var _cell_tex: Texture2DArray
var _relief: Image
var _relief_tex: ImageTexture
var _ground: Sprite2D
var _fly_node: Node2D


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## Andere Weltgröße (alter Spielstand, Beitritt): alles neu anlegen
func set_size(w: int, h: int) -> void:
	if w == W and h == H and cells.size() == W * H:
		return
	W = w
	H = h
	CW = W / CS
	CH = H / CS
	init_empty()


func init_empty() -> void:
	cells.resize(W * H); cells.fill(0)
	stamp.resize(W * H); stamp.fill(0)
	owner_map.resize(W * H); owner_map.fill(0)
	# Körnung: zufällige Zeilen, versetzt wiederholt (schneller als jede Zelle einzeln)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var pool: Array = []
	for k in 61:
		var row := PackedByteArray()
		row.resize(W)
		for x in W:
			row[x] = rng.randi() & 3
		pool.append(row)
	shade = PackedByteArray()
	for y in H:
		shade.append_array(pool[(y * 17) % 61])
	active.resize(CW * CH); active.fill(1)
	next_active.resize(CW * CH); next_active.fill(1)
	dirty.resize(CW * CH); dirty.fill(1)
	net_dirty.resize(CW * CH); net_dirty.fill(0)
	_kind = Defs.kind
	_dens = Defs.density
	_MACH = Defs.MACH
	_WATER = Defs.mid("wasser")
	_LAVA = Defs.mid("lava")
	_STONE = Defs.mid("stein")
	_ICE = Defs.mid("eis")
	_SNOW = Defs.mid("schnee")
	_build_sprites()


func _build_sprites() -> void:
	for c in get_children():
		c.queue_free()
	# Das ganze Gelände ist eine Textur aus Lagen (1 Byte je Zelle); der Shader macht daraus 4 x 4 Bildpunkte je Zelle
	var lagen: Array[Image] = []
	for l in ceili(float(H) / LAGE):
		lagen.append(_lage(l))
	_cell_tex = Texture2DArray.new()
	_cell_tex.create_from_images(lagen)
	var rh := mini(H, RELIEF_H)
	_relief = Image.create_from_data(W, rh, false, Image.FORMAT_L8, shade.slice(0, W * rh))
	_relief.convert(Image.FORMAT_RGB8)
	_relief_tex = ImageTexture.create_from_image(_relief)
	var sp := Sprite2D.new()
	sp.centered = false
	sp.texture = ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_L8))
	sp.scale = Vector2(W * CELL, H * CELL)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://grafik/gelaende.gdshader")
	mat.set_shader_parameter("zellen", _cell_tex)
	mat.set_shader_parameter("relief", _relief_tex)
	mat.set_shader_parameter("farben", ImageTexture.create_from_image(Defs.lut))
	mat.set_shader_parameter("muster", preload("res://grafik/gelaende_muster.png"))
	for k in ["fels", "fels2", "fels3", "erde", "platten", "laub"]:
		mat.set_shader_parameter("w_" + k, load("res://grafik/welt_%s.png" % k))
	_build_licht(mat)
	mat.set_shader_parameter("W", W)
	mat.set_shader_parameter("H", H)
	sp.material = mat
	add_child(sp)
	_ground = sp
	_fly_node = Node2D.new()
	_fly_node.z_index = 5
	add_child(_fly_node)
	_fly_node.draw.connect(_draw_fly)


## Lichtkarte: drei kleine Bilder nacheinander (sammeln, waagrecht und senkrecht weichzeichnen), gerechnet auf der Grafikkarte.
## Sie laufen nur, wenn sich das Gelände geändert hat.
var licht: ViewportTexture
var licht0: ViewportTexture
var _licht_vp: Array = []
var _licht_neu := 0


func _build_licht(gelaende: ShaderMaterial) -> void:
	_licht_vp.clear()
	var vorher: Texture2D = null
	for gang in 3:
		var vp := SubViewport.new()
		vp.size = Vector2i(W / 4, H / 4)
		vp.disable_3d = true
		vp.transparent_bg = true
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var r := ColorRect.new()
		r.size = vp.size
		var m := ShaderMaterial.new()
		m.shader = preload("res://grafik/lichtkarte.gdshader")
		m.set_shader_parameter("gang", gang)
		if gang == 0:
			m.set_shader_parameter("zellen", _cell_tex)
			m.set_shader_parameter("gr", Vector2i(W, H))
			m.set_shader_parameter("farben", ImageTexture.create_from_image(Defs.lut))
		else:
			m.set_shader_parameter("vorher", vorher)
		r.material = m
		vp.add_child(r)
		add_child(vp)
		_licht_vp.append(vp)
		vorher = vp.get_texture()
		if gang == 0:
			licht0 = vorher
			gelaende.set_shader_parameter("licht0", vorher)
	licht = vorher
	gelaende.set_shader_parameter("licht", licht)
	_licht_neu = 4


func _licht_tick() -> void:
	if _licht_neu <= 0:
		return
	_licht_neu -= 1
	for vp in _licht_vp:
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## Fünf Schichten (Kartenversion 4): eigener Fels und eigene Farbe je Schicht
func setze_tief(an: bool) -> void:
	if _ground:
		_ground.material.set_shader_parameter("tief", int(an))


## Spalten der Oberfläche: dort wächst Gras statt Moos
## gras: je Spalte die Grasart (Blau-Kanal ab 128, siehe gelaende.gdshader), leer = Wiese
func set_surface(surf: PackedInt32Array, gras: PackedByteArray = PackedByteArray()) -> void:
	for x in mini(W, surf.size()):
		var g := 255 if x >= gras.size() else gras[x]
		for y in range(maxi(0, surf[x] - 70), mini(_relief.get_height(), surf[x] + 10)):
			_relief.set_pixel(x, y, Color8(shade[y * W + x], 0, g))
	_relief_tex.update(_relief)


## Regeln des Planeten, auf dem die Karte liegt (10 = Schälmond, 11 = Frostling, sonst Heimat)
func setze_planet(karte: int) -> void:
	leicht = karte == 10
	frost = karte == 11
	schwere = 0.35 if leicht else 1.0
	grav = GRAV * (0.25 if leicht else 1.0)
	waerme = []
	if _ground:
		_ground.material.set_shader_parameter("planet", 1 if leicht else 2 if frost else 0)


func ist_warm(x: int, y: int) -> bool:
	if not frost:
		return true
	for q in waerme:
		var dx: float = x - q[0]
		var dy: float = y - q[1]
		if dx * dx + dy * dy <= q[2] * q[2]:
			return true
	return false


## Licht der Umgebung (CanvasModulate), damit Lava und Kristalle trotzdem leuchten
func set_ambient(c: Color) -> void:
	if _ground:
		_ground.material.set_shader_parameter("umgebung", Vector3(c.r, c.g, c.b))


func mark_all_dirty() -> void:
	dirty.fill(1)
	active.fill(1)
	next_active.fill(1)


# ---------------------------------------------------------------- Zugriff

func idx(x: int, y: int) -> int:
	return y * W + x


func inside(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < W and y < H


func get_mat(x: int, y: int) -> int:
	if not inside(x, y):
		return 0
	return cells[y * W + x] & 127


func is_solid(x: int, y: int) -> bool:
	if x < 0 or x >= W or y >= H:
		return true
	if y < 0:
		return false
	var c := cells[y * W + x]
	return c != 0 and _kind[c & 127] != Defs.LIQUID


## Für Spieler: Türen sind offen, einzelne Krümel aus 1–2 Zellen und fallendes Material halten niemanden auf
func is_solid_player(x: int, y: int) -> bool:
	if not _psolid(x, y):
		return false
	if x < 0 or x >= W or y < 0 or y >= H:
		return true
	var c := cells[y * W + x]
	if c == _MACH or _kind[c & 127] == Defs.STATIC:
		return true
	return not _is_speck(x, y) and not rieselt(x, y)


func _psolid(x: int, y: int) -> bool:
	if not is_solid(x, y):
		return false
	if x < 0 or x >= W or y >= H:
		return true
	var i := y * W + x
	if cells[i] >= FIXED and Defs.passable[cells[i] & 127] == 1:
		return false
	return not (cells[i] == _MACH and owner_map[i] != 0 and machines.walk_through(owner_map[i]))


const _N8 := [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]

## Gehört die Zelle zu einem Krümel aus höchstens 2 Zellen (übrig gebliebenes Pixel beim Abbauen)?
func _is_speck(x: int, y: int) -> bool:
	var other := Vector2i(-99999, 0)
	for d in _N8:
		if _psolid(x + d.x, y + d.y):
			if other.x != -99999:
				return false
			other = Vector2i(x + d.x, y + d.y)
	if other.x == -99999:
		return true
	for d in _N8:
		var q: Vector2i = other + d
		if (q.x != x or q.y != y) and _psolid(q.x, q.y):
			return false
	return true


## Für Gegner und Haus-Prüfung: gewachsene Bäume und Wurzeln sind kein Hindernis
func is_wall(x: int, y: int) -> bool:
	if not is_solid(x, y):
		return false
	if x < 0 or x >= W or y < 0 or y >= H:
		return true
	var c := cells[y * W + x]
	return not (c >= FIXED and Defs.passable[c & 127] == 1)


## Hält hier eine Wurzel? 1 = ja, 0 = leer/flüssig, -1 = zu locker
func grip(x: int, y: int) -> int:
	if not is_solid(x, y):
		return 0
	if not inside(x, y):
		return -1
	var c := cells[y * W + x]
	return 1 if c >= FIXED or _kind[c] == Defs.STATIC else -1


func is_liquid(x: int, y: int) -> bool:
	if not inside(x, y):
		return false
	var c := cells[y * W + x]
	return c != 0 and _kind[c & 127] == Defs.LIQUID


func set_cell(x: int, y: int, c: int) -> void:
	if not inside(x, y):
		return
	var i := y * W + x
	cells[i] = c
	_touch(i)


## Baut eine Zelle ab. tool_level = härtestes gewachsenes Material, power = Härte, die sicher bricht.
## Gibt Material-ID zurück, -1 = nichts, -2 = zu hart für das Werkzeug
func take(x: int, y: int, tool_level: int = 9, power: float = 1.0) -> int:
	if x < 1 or y < 0 or x >= W - 1 or y >= H - 1:
		return -1
	var i := y * W + x
	var c := cells[i]
	if c == 0:
		return -1
	var m := c & 127
	if m == _MACH:
		return -1
	var h := Defs.hardness[m]
	if h == 0:
		return -1 if _kind[m] == Defs.LIQUID else -2
	if c >= FIXED:
		if Defs.level[m] > tool_level:
			return -2
		if h > power and (_rand() % 1000) * h > power * 1000.0:
			return -1
	cells[i] = 0
	_touch(i)
	return m


## Liegt hier loses Material (Pulver, das nicht mehr festgewachsen ist)?
func is_loose(x: int, y: int) -> bool:
	if not inside(x, y):
		return false
	var c := cells[y * W + x]
	return c != 0 and c < FIXED and c != _MACH and _kind[c] == Defs.POWDER


## Platz zum Bauen? Loses Material zählt nicht, es wird beim Bauen zur Seite geschoben (raeume, lege_ab)
func bau_frei(i: int) -> bool:
	var c := cells[i]
	return c == 0 or c < FIXED and c != _MACH and _kind[c] == Defs.POWDER


## Fällt oder rutscht das lose Material an dieser Stelle gerade? Nur aus den Zellen abgeleitet (gleiche Regeln
## wie _powder), damit es auch bei Mitspielern stimmt, die keine Simulation rechnen.
func rieselt(x: int, y: int) -> bool:
	if x < 2 or x >= W - 2:
		return false
	for yy in range(y, mini(y + 48, H - 1)):
		var i := yy * W + x
		if not is_loose(x, yy):
			# unter der losen Säule: Luft oder leichtere Flüssigkeit
			var c := cells[i]
			return c == 0 or c < FIXED and _kind[c] == Defs.LIQUID and _dens[cells[i - W]] > _dens[c]
		var b := i + W
		if cells[b] == 0 or cells[b + 1] == 0 and cells[i + 1] == 0 or cells[b - 1] == 0 and cells[i - 1] == 0:
			return true
	return false


## Nimmt loses Material aus einem Rechteck und gibt es zurück (danach mit lege_ab daneben ablegen)
func raeume(x: int, y: int, w: int, h: int) -> PackedByteArray:
	var out := PackedByteArray()
	for yy in range(maxi(y, 0), mini(y + h, H)):
		for xx in range(maxi(x, 0), mini(x + w, W)):
			if is_loose(xx, yy):
				out.append(cells[yy * W + xx])
				set_cell(xx, yy, 0)
	return out


## Legt Material in die nächsten freien Zellen rund um die verbauten Zellen. Es wandert dabei nur durch Luft,
## Loses und Flüssigkeit, nie durch Fels oder Maschinen.
func lege_ab(mats: PackedByteArray, verbaut: PackedInt32Array) -> void:
	if mats.is_empty() or verbaut.is_empty():
		return
	var body: Array = machines.game.koerper()
	var todo := verbaut.duplicate()
	var seen := {}
	for i in verbaut:
		seen[i] = true
	var n := 0
	var head := 0
	while head < todo.size() and head < 40000 and n < mats.size():
		var i := todo[head]
		if head >= verbaut.size() and cells[i] == 0 and not machines.game._in_body(body, Vector2i(i % W, i / W)):
			set_cell(i % W, i / W, mats[n])
			n += 1
		head += 1
		for q in [i - W, i - 1, i + 1, i + W]:
			if seen.has(q):
				continue
			seen[q] = true
			var x: int = q % W
			var y: int = q / W
			if x >= 2 and x < W - 2 and y >= 1 and y < H - 2 and (bau_frei(q) or is_liquid(x, y)):
				todo.append(q)
	# ringsum alles dicht: senkrecht darüber in die nächste Luft, damit nichts verloren geht
	var o := verbaut[0] - W
	while n < mats.size() and o >= W:
		if cells[o] == 0:
			set_cell(o % W, o / W, mats[n])
			n += 1
		o -= W


## Gewachsener Baum (Holz, Laub, Bambus, Kaktus …) an dieser Stelle?
func is_tree(x: int, y: int) -> bool:
	if not inside(x, y):
		return false
	var c := cells[y * W + x]
	return c >= FIXED and c != _MACH and Defs.passable[c & 127] == 1


## Fällt den ganzen Baum, zu dem (x, y) gehört: alle zusammenhängenden gewachsenen Baumzellen verschwinden auf
## einmal (kein loser Schutt). Unten bleibt ein Stumpf aus Holz stehen, aus dem der Baum nachwächst –
## außer keep_stump ist aus (dann geht auch der Stumpf mit).
## Rückgabe: {"mats": {id: anzahl}, "cells": [Indizes], "stump": Vector2i(x, Boden) oder (-1, -1)}
func fell_tree(x: int, y: int, keep_stump: bool = true) -> Dictionary:
	var out := {"mats": {}, "cells": [], "stump": Vector2i(-1, -1)}
	if not is_tree(x, y):
		return out
	var s0 := y * W + x
	var part: Array[int] = [s0]
	var seen := {s0: true}
	var head := 0
	while head < part.size() and part.size() < 12000:
		var i: int = part[head]
		head += 1
		var ix := i % W
		for d in [1, -1, W, -W, W + 1, W - 1, -W + 1, -W - 1]:
			var n: int = i + d
			if n < 0 or n >= W * H or seen.has(n) or absi(n % W - ix) > 1:
				continue
			seen[n] = true
			var c := cells[n]
			if c >= FIXED and c != _MACH and Defs.passable[c & 127] == 1:
				part.append(n)
	# Stamm: unterste Holzzelle; Boden = wo der Stamm aus der Erde kommt
	var stump_rows := {}
	if keep_stump:
		var by := -1
		var bx := -1
		for i in part:
			var m := cells[i] & 127
			if Defs.tree_wood[m] == 1 and i / W > by:
				by = i / W
				bx = i % W
		if bx >= 0:
			var gy := by
			# hochgehen, solange der Stamm links oder rechts von Boden umgeben ist
			while gy > 1:
				var l := bx
				while l > 1 and is_tree(l - 1, gy):
					l -= 1
				var r := bx
				while r < W - 2 and is_tree(r + 1, gy):
					r += 1
				if not (is_solid(l - 1, gy) and not is_tree(l - 1, gy)) and not (is_solid(r + 1, gy) and not is_tree(r + 1, gy)):
					break
				gy -= 1
			# gy = erste Zeile über dem Boden; Stumpf = die zwei Zeilen darüber und alles darunter
			for i in part:
				var cx := i % W
				if i / W >= gy - 1 and absi(cx - bx) <= 5 and Defs.tree_wood[cells[i] & 127] == 1:
					stump_rows[i] = true
			if not stump_rows.is_empty():
				out.stump = Vector2i(bx, gy + 1)
	var mats: Dictionary = out.mats
	for i in part:
		if stump_rows.has(i):
			continue
		var m := cells[i] & 127
		mats[m] = int(mats.get(m, 0)) + 1
		cells[i] = 0
		_touch(i)
		out.cells.append(i)
	return out


## Lässt einen Baum aus einem Stumpf wieder wachsen. Er wächst nur in freie Zellen (Gebäude, Erde und Spieler-
## bauten bleiben unberührt). false = gerade kein Platz.
func regrow(bx: int, gy: int, map_version: int, rng: RandomNumberGenerator) -> bool:
	if not inside(bx, gy) or bx < 40 or bx > W - 40 or gy < 100:
		return false
	# über dem Stumpf muss es frei sein
	for k in range(3, 14):
		var c := cells[(gy - k) * W + bx]
		if c != 0 and not is_tree(bx, gy - k):
			return false
	var scratch := PackedByteArray()
	scratch.resize(W * H)
	WorldGen.W = W
	WorldGen.H = H
	# Boden für die Pflanzfunktionen nachbilden: alles unterhalb von gy gilt als gewachsener Boden
	var x0 := bx - 36
	var x1 := bx + 36
	var y0 := maxi(1, gy - 96)
	for yy in range(gy, mini(H - 1, gy + 4)):
		for xx in range(x0, x1 + 1):
			scratch[yy * W + xx] = cells[yy * W + xx] | FIXED if cells[yy * W + xx] != 0 else 0
	var before := scratch.slice(0)
	WorldGen.plant(scratch, bx, gy, rng, map_version)
	var grew := 0
	for yy in range(y0, mini(H - 1, gy + 4)):
		for xx in range(x0, x1 + 1):
			var i := yy * W + xx
			var t := scratch[i]
			if t == before[i] or t < FIXED or Defs.passable[t & 127] == 0:
				continue
			var c := cells[i]
			if c == 0 or (c >= FIXED and Defs.passable[c & 127] == 1):
				if c != t:
					cells[i] = t
					_touch(i)
					grew += 1
			elif yy >= gy and c >= FIXED and c != _MACH and _kind[c & 127] != Defs.LIQUID:
				# Wurzeln dürfen ins Erdreich
				cells[i] = t
				_touch(i)
	return grew > 0


## Lose Baumreste (Holz, Laub … nicht gewachsen) verrotten langsam, damit die Karte nicht zumüllt.
## Wird jeden Tick für eine Zeile aufgerufen. Was auf oder direkt über einer Maschine liegt, bleibt.
var _rot_row := 0
func rot_step(chance: int) -> void:
	# hohe Welten: weiter eine Zeile je Tick (kostet gleich viel), dafür höhere Chance je Besuch,
	# damit Loses im Schnitt gleich schnell verrottet wie auf der flachen Karte
	_rot_zeile(maxi(1, chance * 640 / H))


func _rot_zeile(chance: int) -> void:
	_rot_row = (_rot_row + 1) % H
	var y := _rot_row
	if y < 1 or y >= H - 1:
		return
	var row := y * W
	for x in range(1, W - 1):
		var c := cells[row + x]
		if c == 0 or c >= FIXED or Defs.passable[c] == 0:
			continue
		if _rand() % chance != 0:
			continue
		var held := false
		for k in range(1, 6):
			if y + k < H and owner_map[row + k * W + x] != 0:
				held = true
				break
		if held or owner_map[row + x] != 0:
			continue
		cells[row + x] = 0
		_touch(row + x)


## Legt Material in eine Zelle oder gibt es an eine Maschine weiter.
func try_output(x: int, y: int, mat: int, from_id: int) -> bool:
	if x < 0 or y < 0 or x >= W or y >= H:
		return false
	var i := y * W + x
	var c := cells[i]
	if c == 0:
		cells[i] = mat
		_touch(i)
		if machines.game.siegel.misst:
			machines.game.siegel.fluss(from_id, 0, x, y, mat)
		return true
	if c == _MACH:
		var o := owner_map[i]
		if o != 0 and o != from_id:
			machines.von = from_id
			var ok: bool = machines.absorb_id(o, mat, x, y)
			machines.von = 0
			return ok
	return false


func wake(x: int, y: int) -> void:
	if not inside(x, y):
		return
	next_active[(y / CS) * CW + (x / CS)] = 1


func _touch(i: int) -> void:
	var x := i % W
	var y := i / W
	var cx := x / CS
	var cy := y / CS
	var ci := cy * CW + cx
	next_active[ci] = 1
	dirty[ci] = 1
	net_dirty[ci] = 1
	var lx := x - cx * CS
	var ly := y - cy * CS
	if lx == 0 and cx > 0:
		next_active[ci - 1] = 1
	elif lx == CS - 1 and cx < CW - 1:
		next_active[ci + 1] = 1
	if ly == 0 and cy > 0:
		next_active[ci - CW] = 1
		dirty[ci - CW] = 1
	elif ly == CS - 1 and cy < CH - 1:
		next_active[ci + CW] = 1
		dirty[ci + CW] = 1


func _rand() -> int:
	_r = (_r * 1103515245 + 12345) & 0x7fffffff
	return _r >> 8


# ---------------------------------------------------------------- Simulation

func step() -> void:
	tick += 1
	var t := tick & 255
	if t == 0:
		tick += 1
		t = 1
	if leicht and tick & 3 != 0:
		return            # geweckte Chunks bleiben bis zum nächsten Schritt vorgemerkt
	# aktive Chunks dieses Ticks = im letzten Tick geweckte
	active = next_active.duplicate()
	next_active.fill(0)
	var lr := (tick >> 2 if leicht else tick) & 1 == 0
	var c_cells := cells
	var c_stamp := stamp
	var kind := _kind
	# nur geweckte Chunks besuchen, von unten nach oben: Ruhende Tiefe kostet nichts
	var wach := PackedInt32Array()
	var a := active.find(1)
	while a >= 0:
		wach.append(a)
		a = active.find(1, a + 1)
	var ende := wach.size()
	while ende > 0:
		var cy := wach[ende - 1] / CW
		var anfang := ende - 1
		while anfang > 0 and wach[anfang - 1] / CW == cy:
			anfang -= 1
		var zahl := ende - anfang
		ende = anfang
		for j in zahl:
			var cx := wach[anfang + (j if lr else zahl - 1 - j)] % CW
			var x0 := cx * CS
			var y0 := cy * CS
			for y in range(y0 + CS - 1, y0 - 1, -1):
				if y >= H - 1:
					continue
				var row := y * W
				for xx in CS:
					var x := x0 + (xx if lr else CS - 1 - xx)
					var i := row + x
					var c := c_cells[i]
					if c == 0 or c >= FIXED:
						continue
					var k := kind[c]
					if k == Defs.STATIC or c_stamp[i] == t:
						continue
					if k == Defs.POWDER:
						_powder(i, x, c, t)
					else:
						_liquid(i, x, c, t)


func _move(a: int, b: int, c: int, t: int) -> void:
	cells[b] = c
	cells[a] = 0
	stamp[b] = t
	_touch(a)
	_touch(b)


func _swap(a: int, b: int, t: int) -> void:
	var ca := cells[a]
	cells[a] = cells[b]
	cells[b] = ca
	stamp[a] = t
	stamp[b] = t
	_touch(a)
	_touch(b)


func _powder(i: int, x: int, c: int, t: int) -> void:
	var b := i + W
	var bc := cells[b]
	if bc == 0:
		_move(i, b, c, t)
		return
	if bc < FIXED and _kind[bc] == Defs.LIQUID and _dens[c] > _dens[bc]:
		_swap(i, b, t)
		return
	if bc == _MACH:
		var mid := owner_map[b]
		if mid != 0:
			if machines.absorb_id(mid, c, x, b / W):
				cells[i] = 0
				_touch(i)
				return
			if machines.band_dir(mid) != 0:
				# Band ist an dieser Stelle voll: liegen bleiben und gleich wieder versuchen
				next_active[(i / W / CS) * CW + x / CS] = 1
				return
	var dd := 1 if (_rand() & 1) == 0 else -1
	if x + dd > 0 and x + dd < W - 1 and cells[b + dd] == 0 and cells[i + dd] == 0:
		_move(i, b + dd, c, t)
		return
	if x - dd > 0 and x - dd < W - 1 and cells[b - dd] == 0 and cells[i - dd] == 0:
		_move(i, b - dd, c, t)
		return
	# in Flüssigkeit schräg absinken
	if x + dd > 0 and x + dd < W - 1:
		var sc := cells[b + dd]
		if sc != 0 and sc < FIXED and _kind[sc] == Defs.LIQUID and _dens[c] > _dens[sc]:
			_swap(i, b + dd, t)


func _liquid(i: int, x: int, c: int, t: int) -> void:
	if frost and c == _WATER and not ist_warm(x, i / W):
		if _rand() % 90 == 0:
			cells[i] = _ICE
			_touch(i)
			return
		next_active[(i / W / CS) * CW + x / CS] = 1
	# Lava + Wasser -> Stein
	if c == _LAVA or c == _WATER:
		var other := _WATER if c == _LAVA else _LAVA
		var n := -1
		if cells[i - 1] == other:
			n = i - 1
		elif cells[i + 1] == other:
			n = i + 1
		elif cells[i + W] == other:
			n = i + W
		elif i >= W and cells[i - W] == other:
			n = i - W
		if n >= 0:
			if c == _LAVA:
				cells[i] = _STONE
				cells[n] = 0
			else:
				cells[i] = 0
				cells[n] = _STONE
			_touch(i)
			_touch(n)
			return
		if c == _LAVA and (_rand() & 3) != 0:
			# Lava fließt zäh: nur wach bleiben, wenn sie sich bewegen könnte
			if cells[i + W] == 0 or cells[i - 1] == 0 or cells[i + 1] == 0:
				next_active[(i / W / CS) * CW + x / CS] = 1
			return
	var b := i + W
	var bc := cells[b]
	if bc == 0:
		_move(i, b, c, t)
		return
	if bc == _MACH:
		var mid := owner_map[b]
		if mid != 0 and machines.absorb_id(mid, c, x, b / W):
			cells[i] = 0
			_touch(i)
			return
		if mid != 0 and machines.band_dir(mid) != 0:
			next_active[(i / W / CS) * CW + x / CS] = 1
	var dd := 1 if (_rand() & 1) == 0 else -1
	if x + dd > 0 and x + dd < W - 1 and cells[b + dd] == 0:
		_move(i, b + dd, c, t)
		return
	if x - dd > 0 and x - dd < W - 1 and cells[b - dd] == 0:
		_move(i, b - dd, c, t)
		return
	for s in [dd, -dd]:
		var j := i
		var steps := 0
		var xx := x
		while steps < 4 and xx + s > 0 and xx + s < W - 1 and cells[j + s] == 0:
			j += s
			xx += s
			steps += 1
		if steps > 0:
			_move(i, j, c, t)
			return


# ---------------------------------------------------------------- fliegende Teilchen

func spawn_flying(x: float, y: float, vx: float, vy: float, m: int) -> void:
	if fm.size() >= MAX_FLY:
		return
	fx.append(x); fy.append(y); fvx.append(vx); fvy.append(vy); fm.append(m)


func step_flying() -> void:
	var i := 0
	while i < fm.size():
		var x := fx[i]
		var y := fy[i]
		var vx := fvx[i]
		var vy := fvy[i] + grav
		vy = clampf(vy, -12.0, 8.0)
		var steps := int(ceil(maxf(absf(vx), absf(vy))))
		steps = maxi(steps, 1)
		var px := x
		var py := y
		var hit := false
		var gone := false
		for s in steps:
			var qx := x + vx * float(s + 1) / steps
			var qy := y + vy * float(s + 1) / steps
			var cx := int(floor(qx))
			var cy := int(floor(qy))
			if cx < 1 or cx >= W - 1 or cy >= H - 1:
				gone = true
				break
			if cy < 0:
				px = qx; py = qy
				continue
			var ci := cy * W + cx
			var c := cells[ci]
			if c != 0:
				if c == _MACH and owner_map[ci] != 0 and machines.absorb_id(owner_map[ci], fm[i], cx, cy):
					gone = true
				else:
					hit = true
				break
			px = qx; py = qy
		if hit:
			_land(int(floor(px)), int(floor(py)), fm[i])
			gone = true
		if gone:
			var last := fm.size() - 1
			fx[i] = fx[last]; fy[i] = fy[last]; fvx[i] = fvx[last]; fvy[i] = fvy[last]; fm[i] = fm[last]
			fx.resize(last); fy.resize(last); fvx.resize(last); fvy.resize(last); fm.resize(last)
			continue
		fx[i] = px if hit else x + vx
		fy[i] = py if hit else y + vy
		fvx[i] = vx * 0.995
		fvy[i] = vy
		i += 1
	if _fly_node:
		_fly_node.queue_redraw()


func _land(x: int, y: int, m: int) -> void:
	for k in 5:
		var yy := y - k
		if not inside(x, yy) or yy < 0:
			return
		if cells[yy * W + x] == 0:
			set_cell(x, yy, m)
			return


func _draw_fly() -> void:
	var cols: Array = Defs.colors
	for i in fm.size():
		var r := Rect2(floor(fx[i]) * CELL, floor(fy[i]) * CELL, CELL, CELL)
		var c: Color = cols[fm[i]]
		_fly_node.draw_rect(r, c.darkened(0.25))
		_fly_node.draw_rect(Rect2(r.position, Vector2(1.5, 1.5)), c.lightened(0.12))


# ---------------------------------------------------------------- Rendering

func render_dirty() -> void:
	_licht_tick()
	if dirty.find(1) < 0:
		return
	if deko:
		deko.geaendert(dirty)
	var je := CW * (LAGE / CS)           # Chunks je Lage
	var d := dirty.find(1)
	while d >= 0:
		var l := d / je
		_cell_tex.update_layer(_lage(l), l)
		d = dirty.find(1, (l + 1) * je)
	dirty.fill(0)
	_licht_neu = 4


func _lage(l: int) -> Image:
	var b := cells.slice(l * LAGE * W, mini(H, (l + 1) * LAGE) * W)
	b.resize(LAGE * W)
	return Image.create_from_data(W, LAGE, false, Image.FORMAT_R8, b)


# ---------------------------------------------------------------- Netzwerk

## Geänderte Chunks: je Chunk 2 Byte Index + CS*CS Byte Zellen
func encode_dirty() -> PackedByteArray:
	var out := PackedByteArray()
	var ci := net_dirty.find(1)
	while ci >= 0:
		net_dirty[ci] = 0
		out.append(ci & 255)
		out.append(ci >> 8)
		var x0 := (ci % CW) * CS
		var y0 := (ci / CW) * CS
		for ly in CS:
			var row := (y0 + ly) * W + x0
			out.append_array(cells.slice(row, row + CS))
		ci = net_dirty.find(1, ci + 1)
	return out


func apply_chunks(data: PackedByteArray) -> void:
	var p := 0
	var block := 2 + CS * CS
	while p + block <= data.size():
		var ci := data[p] | (data[p + 1] << 8)
		p += 2
		if ci >= CW * CH:
			return
		var x0 := (ci % CW) * CS
		var y0 := (ci / CW) * CS
		for ly in CS:
			var row := (y0 + ly) * W + x0
			for lx in CS:
				cells[row + lx] = data[p]
				p += 1
		dirty[ci] = 1


## Fliegende Teilchen kompakt: x u16, y i16, mat u8 (in Zellen)
func encode_flying(limit: int = 2500) -> PackedByteArray:
	var n := mini(fm.size(), limit)
	var out := PackedByteArray()
	out.resize(n * 5)
	for i in n:
		var x := clampi(int(fx[i]), 0, 65535)
		var y := clampi(int(fy[i]), -32768, 32767) & 0xffff
		out[i * 5] = x & 255
		out[i * 5 + 1] = x >> 8
		out[i * 5 + 2] = y & 255
		out[i * 5 + 3] = y >> 8
		out[i * 5 + 4] = fm[i]
	return out


func apply_flying(data: PackedByteArray) -> void:
	var n := data.size() / 5
	fx.resize(n); fy.resize(n); fvx.resize(n); fvy.resize(n); fm.resize(n)
	for i in n:
		var y := data[i * 5 + 2] | (data[i * 5 + 3] << 8)
		if y >= 32768:
			y -= 65536
		fx[i] = data[i * 5] | (data[i * 5 + 1] << 8)
		fy[i] = y
		fm[i] = data[i * 5 + 4]
	_fly_node.queue_redraw()
