extends Node
## Icons – erzeugt Pixel-Icons (16×16, doppelt skaliert) für Materialien, Maschinen und Waffen.
## Nichts davon liegt als Bild im Spiel: Alles wird beim Start gezeichnet, darum bekommen auch
## Mod-Materialien automatisch ein passendes Icon (nach Art und Farbe). Eigene Bilder: "icon" im
## Eintrag (Pfad relativ zum Mod-Ordner oder res://...).
##
## Export als PNG:  godot --headless --path . -- --export-icons=icons

const N := 16
const SCALE := 2

var _cache := {}      # "m:key" / "k:key" / "w:key" -> Texture2D
var _img: Image


func mat(id: int) -> Texture2D:
	return _tex("m:" + Defs.mat_key(id))


func machine(key: String) -> Texture2D:
	return _tex("k:" + key)


func weapon(key: String) -> Texture2D:
	return _tex("w:" + key)


func tool(key: String) -> Texture2D:
	return _tex("t:" + key)


## Spielgrafiken, die keine Bau- oder Material-Icons sind (Truhen)
func sprite(key: String) -> Texture2D:
	return _tex("s:" + key)


## Zeichen für die Leiste: abriss, kopieren, einfuegen, zurueck, vor
func ui(key: String) -> Texture2D:
	return _tex("u:" + key)


const SPRITES := ["truhe_0", "truhe_1", "truhe_2", "truhe_offen"]
const UI := ["abriss", "kopieren", "einfuegen", "zurueck", "vor"]


func clear() -> void:
	_cache.clear()


func _tex(ck: String) -> Texture2D:
	if _cache.has(ck):
		return _cache[ck]
	var img := image_for(ck)
	var tex := ImageTexture.create_from_image(img)
	_cache[ck] = tex
	return tex


## Bild in Endgröße (32×32)
func image_for(ck: String) -> Image:
	var kind := ck.substr(0, 1)
	var key := ck.substr(2)
	var custom := _custom_icon(kind, key)
	if custom:
		return custom
	_img = Image.create(N, N, false, Image.FORMAT_RGBA8)
	match kind:
		"m":
			_draw_material(key)
		"k":
			_draw_machine(key)
		"w":
			_draw_weapon(key)
		"t":
			_draw_tool(key)
		"s":
			_draw_chest(key)
		"u":
			_draw_ui(key)
	_finish()
	var out: Image = _img.duplicate()
	out.resize(N * SCALE, N * SCALE, Image.INTERPOLATE_NEAREST)
	return out


func _custom_icon(kind: String, key: String) -> Image:
	var def: Dictionary = {}
	match kind:
		"m":
			var id := Defs.mid(key)
			if id >= 0:
				def = Defs.materials[id]
		"k":
			def = Defs.machines.get(key, {})
		"w":
			def = Defs.weapons.get(key, {})
		"t":
			def = Defs.tools.get(key, {})
	var p := str(def.get("icon", ""))
	if p == "":
		return null
	if not p.begins_with("res://") and not p.begins_with("user://"):
		for m in Defs.mods:
			if FileAccess.file_exists(m.path + "/" + p):
				p = m.path + "/" + p
				break
	var img := Image.load_from_file(p) if FileAccess.file_exists(p) else null
	if img == null:
		return null
	img.resize(N * SCALE, N * SCALE, Image.INTERPOLATE_NEAREST)
	return img


## Alle Icons als PNG speichern (für Shop-Seiten, Wiki, Mods als Vorlage)
func export_all(dir: String) -> int:
	DirAccess.make_dir_recursive_absolute(dir)
	var n := 0
	for id in range(1, Defs.materials.size()):
		if id == Defs.MACH:
			continue
		image_for("m:" + Defs.mat_key(id)).save_png(dir.path_join("material_%s.png" % Defs.mat_key(id)))
		n += 1
	for k in Defs.machine_order:
		image_for("k:" + k).save_png(dir.path_join("maschine_%s.png" % k))
		n += 1
	for k in Defs.weapon_order:
		image_for("w:" + k).save_png(dir.path_join("waffe_%s.png" % k))
		n += 1
	for k in Defs.tool_order:
		image_for("t:" + k).save_png(dir.path_join("werkzeug_%s.png" % k))
		n += 1
	for k in SPRITES:
		image_for("s:" + k).save_png(dir.path_join("objekt_%s.png" % k))
		n += 1
	for k in UI:
		image_for("u:" + k).save_png(dir.path_join("ui_%s.png" % k))
		n += 1
	# Übersicht: alles auf einem Bild
	var all: Array = []
	for id in range(1, Defs.materials.size()):
		if id != Defs.MACH:
			all.append("m:" + Defs.mat_key(id))
	for k in Defs.machine_order:
		all.append("k:" + k)
	for k in Defs.weapon_order:
		all.append("w:" + k)
	for k in Defs.tool_order:
		all.append("t:" + k)
	for k in SPRITES:
		all.append("s:" + k)
	for k in UI:
		all.append("u:" + k)
	var cols := 8
	var cell := N * SCALE + 8
	var sheet := Image.create(cols * cell, int(ceil(all.size() / float(cols))) * cell, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("#1b2130"))
	for i in all.size():
		var im := image_for(all[i])
		sheet.blend_rect(im, Rect2i(0, 0, im.get_width(), im.get_height()), Vector2i((i % cols) * cell + 4, (i / cols) * cell + 4))
	sheet.save_png(dir.path_join("_uebersicht.png"))
	return n


# ---------------------------------------------------------------- Zeichenhilfen

func _p(x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < N and y < N:
		_img.set_pixel(x, y, c)


func _rect(x: int, y: int, w: int, h: int, c: Color) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			_p(xx, yy, c)


func _ellipse(cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	for y in N:
		for x in N:
			var dx := (x + 0.5 - cx) / rx
			var dy := (y + 0.5 - cy) / ry
			if dx * dx + dy * dy <= 1.0:
				_p(x, y, c)


func _line(x0: int, y0: int, x1: int, y1: int, c: Color) -> void:
	var n := maxi(absi(x1 - x0), absi(y1 - y0))
	for i in n + 1:
		var t := float(i) / maxf(1.0, n)
		_p(roundi(lerpf(x0, x1, t)), roundi(lerpf(y0, y1, t)), c)


func _poly(pts: Array, c: Color) -> void:
	var pv := PackedVector2Array()
	for p in pts:
		pv.append(Vector2(p[0], p[1]))
	for y in N:
		for x in N:
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), pv):
				_p(x, y, c)


## Körnung: ein paar Pixel heller/dunkler (fester Zufall, damit Icons gleich bleiben)
func _speckle(c: Color, amount: float, seed_v: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	for y in N:
		for x in N:
			var p := _img.get_pixel(x, y)
			if p.a < 0.5 or rng.randf() > amount:
				continue
			_img.set_pixel(x, y, c if rng.randf() < 0.5 else p.lightened(0.18))


## Licht von oben links, Schatten unten rechts, dunkle Umrandung
func _finish() -> void:
	var src: Image = _img.duplicate()
	for y in N:
		for x in N:
			var c := src.get_pixel(x, y)
			if c.a < 0.5:
				continue
			var up_free := y == 0 or src.get_pixel(x, y - 1).a < 0.5
			var left_free := x == 0 or src.get_pixel(x - 1, y).a < 0.5
			var down_free := y == N - 1 or src.get_pixel(x, y + 1).a < 0.5
			var right_free := x == N - 1 or src.get_pixel(x + 1, y).a < 0.5
			if up_free or left_free:
				_img.set_pixel(x, y, Color(c.lightened(0.22), c.a))
			elif down_free or right_free:
				_img.set_pixel(x, y, Color(c.darkened(0.22), c.a))
	var shaded: Image = _img.duplicate()
	for y in N:
		for x in N:
			if shaded.get_pixel(x, y).a >= 0.5:
				continue
			var nb := Color(0, 0, 0, 0)
			for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x < 0 or q.y < 0 or q.x >= N or q.y >= N:
					continue
				var qc := src.get_pixel(q.x, q.y)
				if qc.a >= 0.5:
					nb = qc
					break
			if nb.a > 0.0:
				_img.set_pixel(x, y, Color(nb.darkened(0.62), 1.0))


# ---------------------------------------------------------------- Materialien

func _draw_material(key: String) -> void:
	var id := Defs.mid(key)
	var col: Color = Defs.colors[id] if id >= 0 else Color.MAGENTA
	col.a = 1.0
	match key:
		"erde":
			_mound(col)
			_speckle(col.darkened(0.3), 0.18, 11)
		"sand":
			_mound(col)
			_speckle(col.lightened(0.25), 0.2, 12)
		"stein":
			_poly([[2, 11], [4, 5], [8, 3], [12, 4], [14, 9], [13, 13], [6, 14]], col)
			_line(7, 6, 9, 9, col.darkened(0.35))
			_line(9, 9, 11, 10, col.darkened(0.35))
		"grundgestein":
			_rect(1, 2, 14, 12, col.lightened(0.15))
			_speckle(col.darkened(0.3), 0.25, 3)
		"kohle":
			_poly([[3, 12], [3, 7], [6, 3], [11, 4], [14, 8], [12, 13], [7, 14]], Color("#2c2c33"))
			_p(6, 6, Color("#6b6b78")); _p(7, 5, Color("#6b6b78")); _p(10, 8, Color("#55555f"))
		"holz":
			for l in [[3, 10], [8, 10], [5, 5]]:
				_rect(l[0] - 2, l[1], 10, 4, col)
				_line(l[0], l[1] + 2, l[0] + 6, l[1] + 2, col.darkened(0.25))
				_ellipse(l[0] + 7.5, l[1] + 2, 1.8, 2.0, col.lightened(0.35))
				_p(l[0] + 7, l[1] + 2, col.darkened(0.2))
		"laub":
			_line(8, 15, 8, 5, Color("#608c3c"))
			_ellipse(4.5, 9.5, 3.6, 2.2, col)
			_ellipse(11.5, 8.5, 3.6, 2.2, col)
			_ellipse(8, 4, 2.6, 3.2, col.lightened(0.12))
			_p(8, 1, Color("#e9dcff")); _p(7, 2, Color("#c9a8f0")); _p(9, 2, Color("#c9a8f0"))
		"eisen", "gold":
			_poly([[0, 14], [2, 10], [7, 10], [9, 14]], col)
			_poly([[7, 14], [9, 10], [14, 10], [16, 14]], col)
			_poly([[4, 9], [6, 5], [10, 5], [12, 9]], col.lightened(0.1))
			_line(6, 6, 9, 6, Color.WHITE)
		"manakristall":
			_poly([[8, 0], [11, 5], [10, 15], [6, 15], [5, 5]], col)
			_poly([[3, 6], [5, 9], [5, 15], [2, 15], [1, 9]], col.darkened(0.15))
			_poly([[13, 5], [15, 9], [14, 15], [11, 15], [11, 9]], col.darkened(0.1))
			_line(8, 2, 8, 13, Color("#befffa")); _line(3, 8, 3, 13, Color("#8ff0f0"))
		"basalt":
			for q in [[1, 5], [6, 1], [11, 4]]:
				_rect(q[0], q[1], 4, 15 - q[1], col.lightened(0.08))
				_rect(q[0], q[1], 4, 1, Color("#8d7fa6"))
				_line(q[0] + 3, q[1] + 2, q[0] + 3, 14, col.darkened(0.3))
		"kupfererz", "eisenerz", "golderz":
			_poly([[2, 11], [4, 5], [8, 3], [12, 4], [14, 9], [13, 13], [6, 14]], Color("#5f5a6b"))
			for p in [[4, 7], [8, 4], [9, 8], [5, 11], [11, 11]]:
				_rect(p[0], p[1], 3, 2, col)
				_p(p[0], p[1], col.lightened(0.4))
		"glas":
			_rect(3, 2, 10, 12, Color(col, 1.0))
			_line(5, 11, 10, 4, Color.WHITE)
			_line(6, 12, 8, 9, Color(1, 1, 1, 1))
		"kupfer":
			_poly([[1, 13], [4, 7], [12, 7], [15, 13]], col)
			_line(5, 8, 11, 8, col.lightened(0.35))
		"knolle":
			_potato(col)
		"ofenkartoffel":
			_potato(col)
			_line(6, 6, 10, 10, Color("#f2d66b"))
			_line(10, 6, 6, 10, Color("#f2d66b"))
			_p(8, 8, Color("#fff2a8"))
			_line(5, 2, 5, 0, Color(1, 1, 1, 0.8)); _line(9, 2, 10, 0, Color(1, 1, 1, 0.8))
		"staerke":
			_poly([[4, 14], [3, 8], [5, 5], [11, 5], [13, 8], [12, 14]], col)
			_rect(6, 3, 4, 2, col.darkened(0.25))
			_rect(7, 1, 2, 2, col.darkened(0.1))
			_line(6, 9, 10, 9, Color("#c9bfa2"))
		"tomate":
			_tomato(col, 8.0, 9.0, 6.0, 5.2)
		"mauer":
			_bricks(col)
		"maschine":
			_rect(2, 2, 12, 12, Color("#59606e"))
		_:
			var k: int = Defs.kind[id] if id >= 0 else Defs.POWDER
			if k == Defs.LIQUID:
				_drop(col)
			elif k == Defs.STATIC:
				_rect(2, 2, 12, 12, col)
				_speckle(col.darkened(0.25), 0.15, 5)
			else:
				_mound(col)
				_speckle(col.darkened(0.25), 0.18, id)


func _mound(c: Color) -> void:
	_poly([[1, 14], [3, 9], [6, 6], [10, 5], [13, 8], [15, 14]], c)
	_ellipse(7, 7, 2.5, 2.0, c)


func _drop(c: Color) -> void:
	_poly([[8, 1], [12, 8], [4, 8]], c)
	_ellipse(8, 10, 4.5, 4.5, c)
	_p(6, 9, c.lightened(0.5)); _p(6, 10, c.lightened(0.4))


func _potato(c: Color) -> void:
	_ellipse(8, 8.5, 6.5, 5.0, c)
	_ellipse(6, 7, 3, 2.5, c.lightened(0.06))
	for p in [[5, 8], [10, 7], [9, 11]]:
		_p(p[0], p[1], c.darkened(0.35))


func _tomato(c: Color, cx: float, cy: float, rx: float, ry: float) -> void:
	_ellipse(cx, cy, rx, ry, c)
	var g := Color("#3f8f3a")
	var top := int(cy - ry)
	_rect(int(cx) - 1, top - 1, 2, 2, g)
	_line(int(cx) - 3, top + 1, int(cx) + 3, top + 1, g)
	_p(int(cx) - 4, top + 2, g); _p(int(cx) + 3, top + 2, g)
	_p(int(cx - rx * 0.5), int(cy - ry * 0.3), c.lightened(0.45))


func _bricks(c: Color) -> void:
	_rect(1, 2, 14, 12, c)
	var m := Color("#cdbfa8")
	for y in [5, 9, 13]:
		_line(1, y, 14, y, m)
	for row in 3:
		var y0 := 2 + row * 4
		var off := 0 if row % 2 == 0 else 3
		for x in range(off + 4, 15, 6):
			_line(x, y0, x, y0 + 2, m)


# ---------------------------------------------------------------- Maschinen

func _draw_machine(key: String) -> void:
	var beh := str(Defs.machines.get(key, {}).get("behavior", ""))
	match beh:
		"band":
			_rect(1, 8, 14, 4, Color("#2c2f38"))
			for x in [3, 8, 13]:
				_ellipse(x, 10, 1.6, 1.6, Color("#6a7080"))
			_rect(3, 5, 3, 3, Color("#d9c27a"))
			_rect(8, 5, 3, 3, Color("#7c7f86"))
			_line(11, 3, 14, 3, Color("#e0b440")); _p(13, 2, Color("#e0b440")); _p(13, 4, Color("#e0b440"))
		"aufzug":
			_rect(5, 1, 6, 14, Color("#2b2636"))
			_line(5, 1, 5, 14, Color("#8d5f36")); _line(10, 1, 10, 14, Color("#8d5f36"))
			for y in [4, 8, 12]:
				_rect(6, y, 4, 1, Color("#1fbecc"))
				_rect(6, y - 2, 2, 2, Color("#c8964f"))
			_line(13, 12, 13, 5, Color("#e7b862")); _p(12, 6, Color("#e7b862")); _p(14, 6, Color("#e7b862"))
		"sieb":
			_rect(1, 4, 14, 5, Color("#6b4526"))
			_rect(3, 4, 10, 3, Color("#7b5236"))
			for x in [3, 6, 9, 12]:
				_p(x, 8, Color("#1fbecc"))
			_rect(2, 9, 2, 5, Color("#4c4558")); _rect(12, 9, 2, 5, Color("#4c4558"))
			_ellipse(6.5, 11.5, 1.5, 1.3, Color("#e2b25c")); _ellipse(9.5, 13.5, 1.5, 1.3, Color("#c8964f"))
		"truhe":
			_draw_chest("truhe_0")
		"wand":
			_bricks(Color("#9a5b3f"))
		"tuer":
			_rect(4, 1, 8, 14, Color("#8a5a2e"))
			_line(8, 2, 8, 14, Color("#6e4522"))
			_rect(10, 8, 1, 2, Color("#e0b440"))
		"bett":
			_rect(1, 9, 14, 3, Color("#8a5a2e"))
			_rect(1, 6, 2, 8, Color("#6e4522"))
			_rect(13, 8, 2, 6, Color("#6e4522"))
			_rect(3, 7, 4, 2, Color("#f0ece0"))
			_rect(6, 7, 7, 3, Color("#4f7ec9"))
		"trichter":
			_poly([[1, 3], [15, 3], [10, 11], [6, 11]], Color("#59606e"))
			_rect(6, 11, 4, 3, Color("#59606e"))
			_rect(3, 4, 10, 2, Color("#d9c27a"))
		"verteiler":
			_rect(3, 2, 10, 9, Color("#3d4a5c"))
			_line(3, 12, 0, 14, Color("#7fd16b")); _line(8, 11, 8, 15, Color("#7fd16b")); _line(12, 12, 15, 14, Color("#7fd16b"))
		"werfer":
			_rect(2, 9, 9, 6, Color("#5a4a3a"))
			_line(6, 10, 14, 2, Color("#c9c9c9"))
			_line(7, 10, 15, 2, Color("#c9c9c9"))
			_ellipse(6, 11, 2.5, 2.5, Color("#8c7a5a"))
		"bohrer":
			_rect(2, 2, 12, 7, Color("#4c4f2e"))
			_poly([[4, 9], [12, 9], [8, 15]], Color("#d0d0d0"))
			_line(5, 11, 10, 10, Color("#9a9a9a"))
		"prozessor":
			if key == "ofen" or Defs.machines[key].has("fuel"):
				_rect(2, 2, 12, 13, Color("#4a3b36"))
				_rect(5, 8, 6, 5, Color("#1a1210"))
				_poly([[6, 13], [7, 9], [8, 11], [9, 8], [10, 13]], Color("#ff8a2a"))
				_rect(10, 0, 2, 3, Color("#4a3b36"))
			else:
				_rect(2, 9, 12, 6, Color("#3b4a3a"))
				_rect(7, 2, 2, 7, Color("#9aa3b2"))
				_rect(4, 6, 8, 3, Color("#6a7080"))
		"ziel":
			_potato(Color("#c8964f"))
			_p(6, 7, Color.BLACK); _p(10, 7, Color.BLACK)
			_line(4, 2, 6, 4, Color("#5fae4b"))
		_:
			_rect(2, 2, 12, 12, Color("#555b66"))


# ---------------------------------------------------------------- Waffen

func _draw_weapon(key: String) -> void:
	var d: Dictionary = Defs.weapons.get(key, {})
	var col := Color.from_string(str(d.get("color", "#9aa3b2")), Color("#9aa3b2"))
	var wood := Color("#8a5a2e")
	match key:
		"spaten":
			_line(3, 13, 10, 6, wood)
			_line(4, 13, 11, 6, wood)
			_rect(2, 13, 3, 2, wood.darkened(0.2))
			_poly([[9, 5], [13, 1], [16, 0], [15, 3], [11, 7]], col)
		"schleuder":
			_line(7, 15, 7, 9, wood); _line(8, 15, 8, 9, wood)
			_line(7, 9, 3, 3, wood); _line(8, 9, 12, 3, wood)
			_line(3, 3, 8, 7, Color("#c9a46a")); _line(12, 3, 8, 7, Color("#c9a46a"))
			_ellipse(8, 6, 1.6, 1.6, col.lightened(0.2))
		"schrot":
			_rect(1, 9, 5, 4, wood)
			_rect(5, 7, 10, 2, Color("#3a3a44"))
			_rect(5, 9, 9, 1, Color("#2a2a30"))
			_rect(6, 10, 2, 3, Color("#3a3a44"))
			_ellipse(14, 12, 1.5, 1.5, col.lightened(0.3))
		"splitter":
			_rect(2, 8, 9, 4, Color("#d9783b"))
			_rect(3, 12, 3, 3, Color("#a85a2a"))
			_poly([[10, 6], [15, 9], [10, 12]], col)
			_poly([[11, 2], [13, 4], [11, 6]], col)
		"moerser":
			_poly([[3, 14], [13, 14], [11, 10], [5, 10]], Color("#5a4a3a"))
			_poly([[5, 10], [9, 10], [14, 3], [11, 1]], Color("#6a7080"))
			_ellipse(13, 2, 2, 1.6, col)
		_:
			if str(d.get("kind", "")) == "nah":
				_line(3, 13, 12, 4, col)
				_line(4, 13, 13, 4, col)
				_rect(2, 12, 3, 3, wood)
			else:
				_rect(2, 8, 11, 3, col)
				_rect(3, 11, 3, 3, wood)


# ---------------------------------------------------------------- Werkzeuge, Truhen, Leiste

## Spitzhacken: Holzstiel nach unten links, Kopf oben rechts. Mods: Farbe aus "color"
func _draw_tool(key: String) -> void:
	var d: Dictionary = Defs.tools.get(key, {})
	var col := Color.from_string(str(d.get("color", "#9aa3b2")), Color("#9aa3b2"))
	var wood := Color("#7a4d28")
	_line(2, 14, 11, 5, wood)
	_line(3, 14, 12, 5, wood)
	# Kopf: Bogen quer zum Stiel
	for q in [[5, 1], [6, 1], [7, 1], [8, 2], [9, 2], [10, 3], [11, 3], [12, 4], [12, 5], [13, 6], [13, 7], [14, 8], [14, 9], [14, 10],
			[7, 2], [8, 3], [9, 3], [10, 4], [11, 4], [11, 5], [12, 6], [12, 7], [13, 8]]:
		_p(q[0], q[1], col)
	if key == "holz":
		_rect(10, 3, 3, 3, Color("#5e3f24"))      # Bindung
	elif int(d.get("level", 0)) >= 2:
		_p(6, 1, Color.WHITE); _p(9, 2, Color("#befffa")); _p(14, 9, Color.WHITE); _p(12, 4, Color("#befffa"))
		_p(6, 10, Color("#1fd0de")); _p(8, 8, Color("#1fd0de"))


func _draw_chest(key: String) -> void:
	var tier := 2 if key == "truhe_2" else (1 if key == "truhe_1" else 0)
	var wood: Color = [Color("#8d5f36"), Color("#5a4f6c"), Color("#3f384d")][tier]
	var band: Color = [Color("#b9794a"), Color("#f0c65a"), Color("#1fd0de")][tier]
	if key == "truhe_offen":
		wood = Color("#6f5038")
		band = Color("#8a7a6a")
		_rect(1, 3, 14, 4, wood.darkened(0.15))
		_rect(1, 3, 14, 1, band)
		_rect(2, 7, 12, 2, Color("#1a1420"))
		_rect(1, 9, 14, 7, wood)
		_rect(3, 9, 1, 7, band); _rect(12, 9, 1, 7, band)
		return
	_poly([[1, 9], [1, 6], [4, 3], [12, 3], [15, 6], [15, 9]], wood.lightened(0.08))
	_rect(1, 9, 14, 7, wood)
	_rect(1, 9, 14, 1, wood.darkened(0.45))
	_rect(3, 4, 1, 12, band); _rect(12, 4, 1, 12, band)
	_rect(7, 8, 2, 4, band.lightened(0.2))
	_p(7, 10, Color("#1a1420"))
	if tier == 2:
		_poly([[7, 3], [8, 0], [9, 0], [10, 3]], Color("#befffa"))
		_line(5, 12, 6, 14, Color("#1fd0de")); _line(10, 13, 11, 11, Color("#1fd0de"))


func _draw_ui(key: String) -> void:
	var hi := Color("#e7b862")
	match key:
		"abriss":
			_line(2, 14, 9, 7, Color("#8d5f36")); _line(3, 14, 10, 7, Color("#8d5f36"))
			_poly([[6, 3], [10, 0], [15, 5], [12, 9]], Color("#d05a48"))
		"kopieren":
			_rect(2, 2, 8, 10, Color("#6a5f80"))
			_rect(5, 5, 9, 10, Color("#f0e6cc"))
			for y in [7, 9, 11]:
				_line(7, y, 11, y, Color("#8a7a5a"))
		"einfuegen":
			_rect(2, 3, 12, 12, Color("#8d5f36"))
			_rect(6, 1, 4, 3, Color("#b9a9cf"))
			_rect(4, 5, 8, 9, Color("#f0e6cc"))
			_line(8, 6, 8, 11, Color("#1f9aa6")); _line(6, 9, 8, 11, Color("#1f9aa6")); _line(10, 9, 8, 11, Color("#1f9aa6"))
		"zurueck", "vor":
			var pts := [[5, 3], [1, 7], [5, 11]]
			if key == "vor":
				pts = [[10, 3], [14, 7], [10, 11]]
			_poly(pts, hi)
			var a := 4 if key == "zurueck" else 3
			_rect(a, 6, 9, 2, hi)
			var e := 12 if key == "zurueck" else 2
			_rect(e, 6, 2, 7, hi)
			_rect(6 if key == "zurueck" else 2, 12, 8, 2, hi)
