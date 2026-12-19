extends Node
## Icons – erzeugt Pixel-Icons (16×16 doppelt skaliert, Waffen und Werkzeuge fein in 32×32) für Materialien, Maschinen und Waffen.
## Nichts davon liegt als Bild im Spiel: Alles wird beim Start gezeichnet, darum bekommen auch
## Mod-Materialien automatisch ein passendes Icon (nach Art und Farbe). Eigene Bilder: "icon" im
## Eintrag (Pfad relativ zum Mod-Ordner oder res://...).
##
## Export als PNG:  godot --headless --path . -- --export-icons=icons

const SIZE := 32

var _n := 16          # Raster des gerade gezeichneten Bilds: 16 (doppelt skaliert) oder 32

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


## Fähigkeit aus data/held.json (Bild grafik/faehigkeit_<key>.png, sonst ein Zeichen in der Farbe der Figur)
func skill(key: String) -> Texture2D:
	return _tex("f:" + key)


## Spielgrafiken, die keine Bau- oder Material-Icons sind (Truhen)
func sprite(key: String) -> Texture2D:
	return _tex("s:" + key)


## Zeichen für die Leiste: abriss, kopieren, einfuegen, zurueck, vor
func ui(key: String) -> Texture2D:
	return _tex("u:" + key)


## Beliebiges Icon mit Vorsatz: m: k: w: t: s: u: oder b:0–3 (Bandstufe)
func any(ck: String) -> Texture2D:
	return _tex(ck)


const SPRITES := ["truhe_0", "truhe_1", "truhe_2", "truhe_offen"]
const UI := ["raster", "abriss", "ausschneiden", "wurzel", "kopieren", "einfuegen", "zurueck", "vor", "pfeil_rechts", "pfeil_links", "durchlassen", "blockieren", "leer"]


func clear() -> void:
	_cache.clear()


func _tex(ck: String) -> Texture2D:
	if _cache.has(ck):
		return _cache[ck]
	var tex: Texture2D = _art_icon(ck)
	if tex == null:
		tex = ImageTexture.create_from_image(image_for(ck))
	_cache[ck] = tex
	return tex


# ---------------------------------------------------------------- gerenderte Grafiken (res://grafik)

var _art := {}

## Gerenderte Spielgrafik aus res://grafik (null, wenn es sie nicht gibt)
func art(name: String) -> Texture2D:
	if _art.has(name):
		return _art[name]
	var p := "res://grafik/%s.png" % name
	var t: Texture2D = load(p) if ResourceLoader.exists(p) else null
	_art[name] = t
	return t


## Figur mit eingesetzten Pupillen (Blick leicht nach vorn) für Menü und HUD
func portrait(bild: String, face: String = "normal") -> Texture2D:
	# Stil „weich“: die Augen sind schon in die Figur gerendert
	return art("figur_%s_%s" % [bild, face])


## Name der gerenderten Grafik für ein Icon ("" = selbst zeichnen)
func _art_name(ck: String) -> String:
	var kind := ck.substr(0, 1)
	var key := ck.substr(2)
	var def: Dictionary = {}
	match kind:
		"m":
			var id := Defs.mid(key)
			def = Defs.materials[id] if id >= 0 else {}
			return "" if def.has("icon") else "material_" + key
		"w":
			return "" if Defs.weapons.get(key, {}).has("icon") else "waffe_" + key
		"t":
			return "" if Defs.tools.get(key, {}).has("icon") else "werkzeug_" + key
		"s":
			return "bau_" + key
		"u":
			return "zeichen_" + key
		"f":
			return "faehigkeit_" + key
		"b":
			return "symbol_band_" + key
		"k":
			if Defs.machines.get(key, {}).has("icon"):
				return ""
			match key:
				"band":
					return "symbol_band_0"
				"aufzug":
					return "symbol_aufzug"
				"mutterknolle":
					return "bau_mutter_wach"
				"foerderkorb":
					return "symbol_foerderkorb"
				"rakete":
					return "bau_schiff"
				"rampe":
					return "bau_sonde"
				"erdblock", "filterband":
					return "material_" + key
			return "bau_" + key
	return ""


## Icon aus der gerenderten Grafik: quadratisch, 128 px mit Mipmaps, meldet sich als 32×32
## Symbole mit drehendem Teil: Bild, Nabe (x, z) über der linken unteren Ecke, liegt es hinter dem Gestell?
const DREHTEILE := {"k:windrad": ["bau_windrad_fluegel", 8.0, 37.0, false], "k:wasserrad": ["bau_wasserrad_rad", 14.0, 12.0, false], "k:faeller": ["bau_faeller_blatt", 10.0, 14.5, true], "k:wickler": ["bau_wickler_rolle", 12.0, 10.6, true], "k:schalter": ["bau_schalter_hebel", 4.0, 8.4, true], "k:schleifer": ["bau_schleifer_linse", 10.0, 11.0, true]}


func _art_icon(ck: String) -> Texture2D:
	var n := _art_name(ck)
	if n == "":
		return null
	var t := art(n)
	if t == null:
		return null
	var img := t.get_image()
	if img == null:
		return null
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	if ck == "k:werfer":
		var arm := art("bau_werfer_arm")
		if arm:
			var ai := arm.get_image().duplicate()
			ai.clear_mipmaps()
			ai.convert(Image.FORMAT_RGBA8)
			# Drehpunkt (6 | 8.6) über der linken unteren Ecke, 4 Einheiten Rand, 10 px je Einheit
			var big := Image.create(img.get_width() + 100, img.get_height() + 100, false, Image.FORMAT_RGBA8)
			big.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(50, 50))
			var piv := Vector2i(50 + 100, 50 + img.get_height() - 126)
			big.blend_rect(ai, Rect2i(Vector2i.ZERO, ai.get_size()), piv - Vector2i(80, 40))
			img = big
	if DREHTEILE.has(ck):
		var teil := art(DREHTEILE[ck][0])
		if teil:
			var ti := teil.get_image().duplicate()
			ti.clear_mipmaps()
			ti.convert(Image.FORMAT_RGBA8)
			var big := Image.create(img.get_width() + 400, img.get_height() + 400, false, Image.FORMAT_RGBA8)
			var nabe := Vector2i(240 + int(DREHTEILE[ck][1] * 10.0), 200 + img.get_height() - 40 - int(DREHTEILE[ck][2] * 10.0))
			var ecke: Vector2i = nabe - ti.get_size() / 2
			if DREHTEILE[ck][3]:
				big.blend_rect(ti, Rect2i(Vector2i.ZERO, ti.get_size()), ecke)
			big.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(200, 200))
			if not DREHTEILE[ck][3]:
				big.blend_rect(ti, Rect2i(Vector2i.ZERO, ti.get_size()), ecke)
			img = big
	# auf den sichtbaren Teil zuschneiden, quadratisch auffüllen
	var used := img.get_used_rect()
	if used.size.x <= 0:
		return null
	img = img.get_region(used)
	var side := maxi(used.size.x, used.size.y)
	var sq := Image.create(side, side, false, Image.FORMAT_RGBA8)
	sq.blend_rect(img, Rect2i(Vector2i.ZERO, used.size), Vector2i((side - used.size.x) / 2, (side - used.size.y) / 2))
	sq.resize(128, 128, Image.INTERPOLATE_LANCZOS)
	sq.generate_mipmaps()
	var tex := ImageTexture.create_from_image(sq)
	tex.set_size_override(Vector2i(SIZE, SIZE))
	return tex


## Bild in Endgröße (32×32)
func image_for(ck: String) -> Image:
	var kind := ck.substr(0, 1)
	var key := ck.substr(2)
	var custom := _custom_icon(kind, key)
	if custom:
		return custom
	_n = 32 if kind in ["w", "t"] or ck == "k:werfer" else 16
	_img = Image.create(_n, _n, false, Image.FORMAT_RGBA8)
	match kind:
		"m":
			_draw_material(key)
		"k":
			if key == "werfer":
				_draw_catapult()
			else:
				_draw_machine(key)
		"b":
			_draw_band(BAND_COLORS[clampi(int(key), 0, BAND_COLORS.size() - 1)])
		"w":
			_draw_weapon(key)
		"t":
			_draw_tool(key)
		"s":
			_draw_chest(key)
		"u":
			_draw_ui(key)
		"f":
			_draw_skill(key)
	_finish()
	var out: Image = _img.duplicate()
	out.resize(SIZE, SIZE, Image.INTERPOLATE_NEAREST)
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
	img.resize(SIZE, SIZE, Image.INTERPOLATE_NEAREST)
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
	for k in BAND_COLORS.size():
		all.append("b:%d" % k)
	for k in SPRITES:
		all.append("s:" + k)
	for k in UI:
		all.append("u:" + k)
	var cols := 8
	var cell := SIZE + 8
	var sheet := Image.create(cols * cell, int(ceil(all.size() / float(cols))) * cell, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("#1b2130"))
	for i in all.size():
		var im := image_for(all[i])
		sheet.blend_rect(im, Rect2i(0, 0, im.get_width(), im.get_height()), Vector2i((i % cols) * cell + 4, (i / cols) * cell + 4))
	sheet.save_png(dir.path_join("_uebersicht.png"))
	return n


# ---------------------------------------------------------------- Zeichenhilfen

func _p(x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < _n and y < _n:
		_img.set_pixel(x, y, c)


func _rect(x: int, y: int, w: int, h: int, c: Color) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			_p(xx, yy, c)


func _ellipse(cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	for y in _n:
		for x in _n:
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
	for y in _n:
		for x in _n:
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), pv):
				_p(x, y, c)


## Körnung: ein paar Pixel heller/dunkler (fester Zufall, damit Icons gleich bleiben)
func _speckle(c: Color, amount: float, seed_v: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	for y in _n:
		for x in _n:
			var p := _img.get_pixel(x, y)
			if p.a < 0.5 or rng.randf() > amount:
				continue
			_img.set_pixel(x, y, c if rng.randf() < 0.5 else p.lightened(0.18))


## Licht von oben links, Schatten unten rechts, dunkle Umrandung
func _finish() -> void:
	var src: Image = _img.duplicate()
	for y in _n:
		for x in _n:
			var c := src.get_pixel(x, y)
			if c.a < 0.5:
				continue
			var up_free := y == 0 or src.get_pixel(x, y - 1).a < 0.5
			var left_free := x == 0 or src.get_pixel(x - 1, y).a < 0.5
			var down_free := y == _n - 1 or src.get_pixel(x, y + 1).a < 0.5
			var right_free := x == _n - 1 or src.get_pixel(x + 1, y).a < 0.5
			if up_free or left_free:
				_img.set_pixel(x, y, Color(c.lightened(0.22), c.a))
			elif down_free or right_free:
				_img.set_pixel(x, y, Color(c.darkened(0.22), c.a))
	var shaded: Image = _img.duplicate()
	for y in _n:
		for x in _n:
			if shaded.get_pixel(x, y).a >= 0.5:
				continue
			var nb := Color(0, 0, 0, 0)
			for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x < 0 or q.y < 0 or q.x >= _n or q.y >= _n:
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
	if id > 0 and Defs.materials[id].has("trank"):
		_draw_flasche(key, col)
		return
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

## [Kante, Pfeile, Rollen] je Bandstufe: Wurzel, Eisen, Kupfer, Mana
const BAND_COLORS := [
	[Color("#8d5f36"), Color("#c9a46a"), Color("#6b4a2c")],
	[Color("#c3cad6"), Color("#e7b862"), Color("#7d8598")],
	[Color("#e08a4a"), Color("#ffd9a0"), Color("#a85a2a")],
	[Color("#1fd0de"), Color("#befffa"), Color("#186888")],
]


func _draw_band(c: Array) -> void:
	_rect(1, 8, 14, 4, Color("#2b2636"))
	_rect(1, 8, 14, 1, c[0])
	for x in [3, 8, 13]:
		_ellipse(x, 10.5, 1.6, 1.6, c[2])
	_rect(3, 5, 3, 3, Color("#d9c27a"))
	_rect(8, 5, 3, 3, Color("#7c7f86"))
	_line(11, 3, 14, 3, c[1]); _p(13, 2, c[1]); _p(13, 4, c[1])


func _draw_machine(key: String) -> void:
	var beh := str(Defs.machines.get(key, {}).get("behavior", ""))
	match beh:
		"band":
			_draw_band(BAND_COLORS[0])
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
		"lager":
			_rect(1, 4, 14, 11, Color("#8d5f36"))
			_rect(1, 4, 14, 3, Color("#a87446"))
			_line(1, 7, 14, 7, Color("#5e3b1e")); _line(1, 11, 14, 11, Color("#5e3b1e"))
			_rect(3, 4, 1, 11, Color("#7d8598")); _rect(12, 4, 1, 11, Color("#7d8598"))
			_rect(6, 8, 4, 5, Color("#241f2e")); _rect(7, 9, 2, 3, Color("#e7b862"))
		"wand":
			_bricks(Color("#9a5b3f"))
		"tuer":
			_rect(4, 1, 8, 14, Color("#8a5a2e"))
			_line(8, 2, 8, 14, Color("#6e4522"))
			_rect(10, 8, 1, 2, Color("#e0b440"))
		"werkbank":
			_rect(1, 7, 14, 3, Color("#a87446"))
			_rect(2, 10, 3, 5, Color("#6e4522")); _rect(11, 10, 3, 5, Color("#6e4522"))
			_rect(4, 3, 5, 2, Color("#9aa3b2")); _rect(6, 5, 1, 2, Color("#8a5a2e"))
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


# ---------------------------------------------------------------- Waffen und Werkzeuge (32×32)

## Waffen liegen schräg im Bild: u läuft vom Griff (−20, unten links) zur Spitze (+20, oben rechts),
## v quer dazu (negativ = Oberseite, positiv = Unterseite). So passen Icon und Haltung in der Hand zusammen.
func _uv(u: float, v: float) -> Array:
	return [16.0 + (u + v) * 0.70711, 16.0 + (v - u) * 0.70711]


func _upoly(pts: Array, c: Color) -> void:
	_poly(pts.map(func(p): return _uv(p[0], p[1])), c)


## Balken mit Licht oben und Schatten unten; v0b/v1b = Breite am vorderen Ende (Verjüngung)
func _ubar(u0: float, u1: float, v0: float, v1: float, c: Color, v0b: float = INF, v1b: float = INF) -> void:
	if v0b == INF:
		v0b = v0
		v1b = v1
	_upoly([[u0, v0], [u1, v0b], [u1, v1b], [u0, v1]], c)
	_upoly([[u0, v0], [u1, v0b], [u1, lerpf(v0b, v1b, 0.34)], [u0, lerpf(v0, v1, 0.34)]], c.lightened(0.2))
	_upoly([[u0, lerpf(v0, v1, 0.72)], [u1, lerpf(v0b, v1b, 0.72)], [u1, v1b], [u0, v1]], c.darkened(0.28))


func _udot(u: float, v: float, r: float, c: Color) -> void:
	var p := _uv(u, v)
	_ellipse(p[0], p[1], r, r, c)


const WOOD := Color("#8a5a2e")
const WOOD_DARK := Color("#5e3b1e")
const IRON := Color("#5b5f70")
const STEEL := Color("#aab3c6")
const BRASS := Color("#e0a83e")
const LEATHER := Color("#b98a4e")


func _draw_weapon(key: String) -> void:
	var d: Dictionary = Defs.weapons.get(key, {})
	var col := Color.from_string(str(d.get("color", "#9aa3b2")), Color("#9aa3b2"))
	match key:
		"spaten":
			_ubar(-17, 5, -1.5, 1.5, WOOD)
			_ubar(-20, -17, -4.5, 4.5, WOOD_DARK)
			_ubar(-9, -5, -1.9, 1.9, LEATHER)
			# Blatt mit Grat und geschliffener Kante
			_upoly([[5, -6], [13, -6.5], [17, -4.5], [21, 0], [17, 4.5], [13, 6.5], [5, 6]], STEEL)
			_upoly([[5, 0.5], [21, 0.5], [17, 4.5], [13, 6.5], [5, 6]], STEEL.darkened(0.3))
			_upoly([[6, -0.8], [16, -0.6], [16, 0.8], [6, 1]], STEEL.lightened(0.35))
			_upoly([[16, -4.2], [21, 0], [16.5, 4.4], [17.5, 0]], Color("#eef4ff"))
			_ubar(2, 6.5, -2.6, 2.6, IRON)
			_udot(4.4, -0.4, 0.9, BRASS)
		"schleuder":
			# gegabelte Wurzel, Lederband, Erdklumpen
			_ubar(-18, 0, -2.2, 2.2, WOOD)
			_upoly([[-3, -2], [0, 2], [11, -7], [12, -11], [8, -10]], WOOD)
			_upoly([[-3, 2], [0, -2], [11, 7], [12, 11], [8, 10]], WOOD.darkened(0.2))
			_ubar(-13, -7, -2.7, 2.7, LEATHER)
			_ubar(-11.5, -10.7, -2.7, 2.7, LEATHER.darkened(0.4))
			_ubar(-9.2, -8.4, -2.7, 2.7, LEATHER.darkened(0.4))
			_upoly([[10, -10], [10.8, -8.6], [5, 0.5], [3.4, 0]], Color("#e6cf9a"))
			_upoly([[10, 10], [10.8, 8.6], [5, -0.5], [3.4, 0]], Color("#cdb27a"))
			_udot(5, 0, 3.4, col)
			_udot(4.6, -1, 1.4, col.lightened(0.28))
			_udot(-2, 0, 1.5, Color("#1fbecc"))
		"schrot":
			# Donnerbüchse: Holzschaft, Eisenlauf mit Trichtermündung, Messingringe
			_upoly([[-21, 1], [-19, 8], [-11, 6], [-4, 3.5], [10, 3.5], [10, 0], [-10, -1]], WOOD)
			_upoly([[-20, 4.5], [-19, 8], [-11, 6], [-4, 3.5], [10, 3.5], [10, 2.2], [-5, 2.2]], WOOD_DARK)
			_ubar(-9, 12, -4, 1, IRON)
			_ubar(12, 20, -4, 1, IRON.lightened(0.08), -7, 4)
			_upoly([[19, -6.4], [21, -6.8], [21, 3.8], [19, 3.4]], BRASS)
			_ubar(-4, -2.2, -4.6, 1.6, BRASS)
			_ubar(6, 7.8, -4.6, 1.6, BRASS)
			_upoly([[-9, -4], [-6, -4], [-8, -8], [-11, -7]], IRON.darkened(0.2))
			_udot(-6, -4.5, 1.5, Color("#ff8a2a"))
			_upoly([[-8, 4], [-5, 4], [-6, 8], [-9, 8]], BRASS.darkened(0.15))
		"splitter":
			# Armbrust mit kupfernem Magazin voller Glas
			_upoly([[-20, 0], [-18, 6], [-10, 4], [14, 2.5], [14, -1.5], [-10, -1.5]], WOOD)
			_upoly([[-19, 3.5], [-18, 6], [-10, 4], [14, 2.5], [14, 1.2], [-10, 2]], WOOD_DARK)
			_upoly([[12, 0], [15, 0], [12, -7], [6, -13], [5, -11.5], [9.5, -6.5]], IRON.lightened(0.15))
			_upoly([[12, 0], [15, 0], [12, 7], [6, 13], [5, 11.5], [9.5, 6.5]], IRON.darkened(0.1))
			_upoly([[5, -12.5], [6, -12], [-2.2, 0], [-3.4, 0]], Color("#f0e6cc"))
			_upoly([[5, 12.5], [6, 12], [-2.2, 0], [-3.4, 0]], Color("#d8cba8"))
			_ubar(-7, 4, -7.5, -1.5, Color("#d9783b"))
			_ubar(-5, -3.6, -7.5, -1.5, Color("#8a4520"))
			_ubar(0.8, 2.2, -7.5, -1.5, Color("#8a4520"))
			_upoly([[-5, -7.5], [-3.5, -11], [-1.5, -7.5], [0.5, -10.5], [2.5, -7.5]], col)
			_upoly([[10, -2], [20, 0], [10, 2]], col)
			_upoly([[11, -1], [19, 0], [11, 0]], Color.WHITE)
			_upoly([[-9, 4], [-6, 3.6], [-7.5, 8.5], [-10, 8]], WOOD_DARK)
		"moerser":
			# Handbombarde: dickes Eisenrohr an einer Holzstange, glühende Ofenkartoffel in der Mündung
			_ubar(-21, -4, -2, 2, WOOD)
			_ubar(-17, -12, -2.6, 2.6, LEATHER)
			_ubar(-6, -1, -4, 4, IRON.darkened(0.15), -7, 7)
			_ubar(-1, 15, -7, 7, IRON)
			_ubar(-1, 1.5, -8, 8, BRASS.darkened(0.1))
			_ubar(6, 8.5, -8, 8, IRON.darkened(0.25))
			_ubar(13, 16.5, -8.5, 8.5, BRASS.darkened(0.1))
			_udot(17, 0, 5.6, Color("#2a1a16"))
			_udot(17.3, 0, 4.4, col)
			_udot(16.6, -1.2, 1.9, Color("#ffcf6a"))
			_upoly([[0, -8], [2, -8], [1.6, -12], [-0.4, -11.5]], LEATHER)
			_udot(0.7, -12, 1.6, Color("#ff8a2a"))
		_:
			if str(d.get("kind", "")) == "nah":
				_ubar(-19, -8, -1.6, 1.6, WOOD)
				_ubar(-8, -5.5, -6, 6, BRASS)
				_upoly([[-5.5, -3], [15, -2.6], [21, 0], [15, 2.6], [-5.5, 3]], col)
				_upoly([[-5.5, 0.4], [21, 0.4], [15, 2.6], [-5.5, 3]], col.darkened(0.3))
			else:
				_upoly([[-20, 1], [-18, 7], [-9, 5], [4, 3], [4, 0], [-10, -1]], WOOD)
				_ubar(-8, 18, -4, 1.5, col)
				_ubar(15, 19, -5, 2.5, col.darkened(0.2))
				_ubar(0, 2, -4.6, 2.1, BRASS)


## Spitzhacken: Stiel und geschwungener Kopf quer dazu. Mods: Farbe aus "color"
func _draw_tool(key: String) -> void:
	var d: Dictionary = Defs.tools.get(key, {})
	var col := Color.from_string(str(d.get("color", "#9aa3b2")), Color("#9aa3b2"))
	_ubar(-20, 14, -1.6, 1.6, WOOD.darkened(0.08))
	_ubar(-17, -11, -2.1, 2.1, LEATHER)
	_upoly([[7, -15], [12, -10], [15, -4], [15.5, 0], [15, 4], [12, 10], [7, 15], [8.6, 8.5], [10, 3], [10, -3], [8.6, -8.5]], col)
	_upoly([[10, 0], [15.5, 0], [15, 4], [12, 10], [7, 15], [8.6, 8.5], [10, 3]], col.darkened(0.22))
	_upoly([[12.4, -9.4], [15, -4], [15.5, 0], [14.2, 0], [13.6, -4]], col.lightened(0.4))
	_ubar(9, 14.5, -2.6, 2.6, WOOD_DARK if key == "holz" else IRON.darkened(0.25))
	if int(d.get("level", 0)) >= 2:
		for q in [[13, -7], [13, 7], [12, 0]]:
			_udot(q[0], q[1], 1.1, Color.WHITE)
		for q in [[4, 0], [-1, 0], [-6, 0]]:
			_udot(q[0], q[1], 1.2, Color("#1fd0de"))


## Katapult auf Rädern (Werfer)
func _draw_catapult() -> void:
	_line(8, 23, 15, 8, WOOD); _line(9, 23, 16, 8, WOOD)
	_line(23, 23, 16, 8, WOOD_DARK); _line(22, 23, 15, 8, WOOD_DARK)
	_rect(3, 21, 26, 4, WOOD)
	_rect(3, 24, 26, 1, WOOD_DARK)
	# Wurfarm mit Löffel und Last
	for k in 2:
		_line(4, 14 + k, 27, 4 + k, WOOD.lightened(0.12))
	_poly([[1, 10], [8, 8], [9, 12], [6, 16], [2, 15]], LEATHER)
	_ellipse(4.6, 9.2, 3.4, 3.2, Color("#8b8499"))
	_rect(24, 4, 5, 6, IRON)
	_ellipse(16, 9, 2.2, 2.2, BRASS)
	for x in [8.0, 24.0]:
		_ellipse(x, 26, 4.6, 4.6, WOOD_DARK)
		_ellipse(x, 26, 3.1, 3.1, WOOD.lightened(0.1))
		_ellipse(x, 26, 1.2, 1.2, IRON)


# ---------------------------------------------------------------- Truhen, Leiste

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
		"raster":
			_rect(1, 1, 14, 14, Color("#2b2350"))
			_rect(6, 6, 4, 4, Color("#1fbecc"))
			for q in [1, 5, 10, 14]:
				_line(q, 1, q, 14, Color("#cfc6ea")); _line(1, q, 14, q, Color("#cfc6ea"))
		"abriss":
			_line(2, 14, 9, 7, Color("#8d5f36")); _line(3, 14, 10, 7, Color("#8d5f36"))
			_poly([[6, 3], [10, 0], [15, 5], [12, 9]], Color("#d05a48"))
		"ausschneiden":
			_line(4, 1, 10, 10, Color("#c3cad6")); _line(5, 1, 11, 10, Color("#c3cad6"))
			_line(12, 1, 6, 10, Color("#e6ebf4")); _line(11, 1, 5, 10, Color("#e6ebf4"))
			_ellipse(4, 12, 2.6, 2.6, Color("#d05a48")); _ellipse(12, 12, 2.6, 2.6, Color("#d05a48"))
			_p(4, 12, Color("#3a1a16")); _p(12, 12, Color("#3a1a16"))
		"wurzel":
			_line(8, 15, 8, 7, Color("#b5854f")); _line(7, 15, 7, 8, Color("#8d5f36"))
			_line(8, 8, 3, 1, Color("#b5854f")); _line(8, 8, 13, 1, Color("#b5854f"))
			_line(7, 10, 1, 6, Color("#8d5f36")); _line(8, 10, 14, 6, Color("#8d5f36"))
			_p(3, 1, Color("#1fd0de")); _p(13, 1, Color("#1fd0de")); _p(1, 6, Color("#1fd0de")); _p(14, 6, Color("#1fd0de"))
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
		"pfeil_rechts", "pfeil_links":
			# Laufrichtung eines Bands: Band unten, Pfeil darüber
			_rect(1, 12, 14, 3, Color("#4a4060")); _rect(1, 12, 14, 1, Color("#7a6e94"))
			var r := key == "pfeil_rechts"
			_rect(2 if r else 6, 5, 8, 3, hi)
			_poly([[9, 1], [15, 6], [9, 11]] if r else [[6, 1], [0, 6], [6, 11]], hi)
		"durchlassen", "blockieren":
			# Band mit Klappe in der Mitte: offen und Pfeil nach unten durch, oder zu und Pfeil prallt ab
			var band := Color("#4a4060")
			var auf := key == "durchlassen"
			var farbe := Color("#5fd36a") if auf else Color("#e0574a")
			_rect(0, 8, 5, 3, band); _rect(11, 8, 5, 3, band)
			if not auf:
				_rect(5, 8, 6, 3, Color("#8a7aa8"))
			_rect(7, 0, 2, 5 if not auf else 11, farbe)
			if auf:
				_poly([[4, 10], [12, 10], [8, 15]], farbe)
			else:
				_poly([[4, 3], [12, 3], [8, 7]], farbe)
				_line(3, 12, 12, 15, farbe); _line(12, 12, 3, 15, farbe)
		"leer":
			for q in range(2, 14, 2):
				_p(q, 2, Color("#8a7aa8")); _p(q, 13, Color("#8a7aa8")); _p(2, q, Color("#8a7aa8")); _p(13, q, Color("#8a7aa8"))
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


# ---------------------------------------------------------------- Tränke und Fähigkeiten (Ersatz, falls kein Bild da ist)

func _draw_flasche(key: String, col: Color) -> void:
	if key == "schriftrolle":
		_rect(3, 4, 10, 8, col)
		_ellipse(3, 8, 1.6, 4.2, col.darkened(0.2))
		_ellipse(13, 8, 1.6, 4.2, col.darkened(0.2))
		for y in [6, 8, 10]:
			_line(5, y, 11, y, Color("#8d7a5a"))
		_p(8, 12, Color("#c9503e"))
		return
	var glas := Color("#d8f0ff")
	_rect(6, 2, 4, 2, Color("#8a5a2e"))
	_rect(7, 4, 2, 3, glas)
	_ellipse(8, 10.5, 5.2, 4.6, glas)
	_ellipse(8, 11, 4.2, 3.4, col)
	_p(6, 9, col.lightened(0.6))
	_p(5, 10, Color.WHITE)


func _draw_skill(key: String) -> void:
	var d: Dictionary = {}
	var figur := ""
	var held: Dictionary = Defs._read_json("res://data/held.json").get("skills", {})
	for f in held:
		if held[f].has(key):
			figur = f
			d = held[f][key]
	var col := Color(_skill_farben.get(figur, "#7ff6ff"))
	var aktiv := str(d.get("typ", "")) == "aktiv"
	if aktiv:
		_ellipse(8, 8, 7.2, 7.2, col.darkened(0.55))
		_ellipse(8, 8, 6.0, 6.0, col.darkened(0.15))
	else:
		_rect(1, 1, 14, 14, col.darkened(0.55))
		_rect(2, 2, 12, 12, col.darkened(0.25))
	match str(d.get("art", "")):
		"nova":
			_ellipse(8, 8, 4.4, 4.4, Color.WHITE)
			_ellipse(8, 8, 3.0, 3.0, col.darkened(0.15))
			_ellipse(8, 8, 1.4, 1.4, Color.WHITE)
		"geschoss":
			_line(3, 12, 11, 4, Color.WHITE)
			_poly([[9, 3], [13, 3], [13, 7]], Color.WHITE)
		"heilen":
			_rect(7, 4, 2, 8, Color.WHITE)
			_rect(4, 7, 8, 2, Color.WHITE)
		"fessel":
			for x in [4, 8, 12]:
				_line(x, 13, x + (1 if x < 8 else -1), 4, Color("#e8c890"))
		"schild":
			_poly([[4, 4], [12, 4], [12, 9], [8, 13], [4, 9]], Color.WHITE)
		"rausch":
			_poly([[9, 2], [4, 9], [8, 9], [7, 14], [12, 6], [8, 6]], Color.WHITE)
		"sprung":
			_poly([[3, 9], [8, 3], [13, 9], [10, 9], [10, 13], [6, 13], [6, 9]], Color.WHITE)
		_:
			# passiv: Stern
			_poly([[8, 3], [9, 7], [13, 8], [9, 9], [8, 13], [7, 9], [3, 8], [7, 7]], Color.WHITE)


const _skill_farben := {"rissling": "#4fe6f0", "goldi": "#ffd75a", "wurzelbert": "#9ad05a", "schaelbert": "#b48cff", "basalt": "#d0a878"}
