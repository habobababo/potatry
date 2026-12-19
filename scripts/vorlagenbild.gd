extends SubViewportContainer
## Bewegte Vorschau einer Vorlage (data/vorlagen.json): Die Maschinen zeichnet eine eigene Instanz von machines.gd,
## also genau so wie im Spiel. Darüber wandern Krümel den Weg des Materials entlang ("fluss" der Vorlage).
## Nichts davon gehört zur Welt: Es wird nur gezeichnet, nie getickt.

const MachinesScript := preload("res://scripts/machines.gd")
const CELL := 2
const TEMPO := 8.0          # Zellen je Sekunde
const ABSTAND := 5.0        # Zellen zwischen zwei Krümeln eines Stroms
const RAND := 5.0           # Luft rund um die Anlage (Zellen)
const BODEN := 7.0          # so viel Erde unter der Anlage (Zellen)
const UNTEN := 3.5          # davon im Bild

var game: Node2D
var _vp: SubViewport
var _bau: Node2D
var _cam: Camera2D
var _bild: Node2D
var _plan := {}
var _wege: Array = []       # {mat: ID, pts: Array[Vector2] in Zellen, len: Gesamtlänge}
var _verdeckt: Array = []   # Rechtecke (Zellen), in denen Krümel nicht zu sehen sind: im Inneren der Maschinen


func _init(g: Node2D, groesse: Vector2) -> void:
	game = g
	stretch = true
	custom_minimum_size = groesse
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.size = groesse
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_vp)
	_bild = Node2D.new()
	_bild.draw.connect(_zeichne_grund)
	_vp.add_child(_bild)
	_bau = MachinesScript.new()
	_bau.game = game
	_bau.world = game.world
	_vp.add_child(_bau)
	var oben := Node2D.new()
	oben.z_index = 5
	oben.draw.connect(_zeichne_fluss.bind(oben))
	_vp.add_child(oben)
	_bild.set_meta("oben", oben)
	_cam = Camera2D.new()
	_vp.add_child(_cam)


## Vorlage zeigen (Eintrag aus Defs.vorlagen)
func zeige(v: Dictionary) -> void:
	_plan = v.get("plan", {})
	var list := {}
	_verdeckt = []
	var items: Array = _plan.get("items", [])
	for i in items.size():
		var it: Array = items[i]
		if not Defs.machines.has(it[0]):
			continue
		list[i + 1] = _maschine(it, i + 1)
		if not str(Defs.machines[it[0]].behavior) in ["band", "aufzug", "rohr"]:
			_verdeckt.append(Rect2(it[1], it[2], it[3], it[4]))
	# Inhalt passend zum Strom: die Truhe zeigt, was ankommt, der Ofen glüht mit dem, was hineingeht
	for f in v.get("fluss", []):
		var mat := Defs.mid(str(f.get("mat", "")))
		for idx in f.get("weg", []):
			var m: Dictionary = list.get(int(idx) + 1, {})
			if mat > 0 and not m.is_empty() and not m.beh in ["band", "aufzug", "rohr", "pumpe"]:
				m.buf[mat] = 20 if m.beh != "lager" else 60 - m.buf.size() * 10
	_bau.list = list
	_wege = []
	for f in v.get("fluss", []):
		var w := _weg(f.get("weg", []), items)
		if w.size() >= 2:
			var l := 0.0
			for k in range(1, w.size()):
				l += w[k - 1].distance_to(w[k])
			_wege.append({"mat": Defs.mid(str(f.get("mat", ""))), "pts": w, "len": l})
	_kamera()


## Maschine nur zum Zeichnen: läuft, ist halb gefüllt, hat Antrieb
func _maschine(it: Array, id: int) -> Dictionary:
	var d: Dictionary = Defs.machines[it[0]]
	var beh := str(d.behavior)
	var cfg: Dictionary = game.machines.default_cfg(beh)
	if it[6] is Dictionary:
		cfg.merge(it[6], true)
	var m := {
		"id": id, "type": it[0], "beh": beh, "x": int(it[1]), "y": int(it[2]), "w": int(it[3]), "h": int(it[4]),
		"dir": 1 if int(it[5]) >= 0 else -1, "cfg": cfg, "buf": {}, "n": 20, "out": {}, "on": 0, "prog": 1, "rec": -1,
		"fuel": 3, "timer": 0, "sent": [0, 0, 0], "rr": 0, "kraft": 1.0, "kb": 0.0,
		"ip": PackedFloat32Array(), "im": PackedByteArray(),
	}
	if beh in ["rohr", "pumpe"]:
		var wasser := Defs.mid("wasser")
		m.rec = wasser
		m.prog = 70
		m.buf = {wasser: 20}
	return m


## Punkte eines Stroms (in Zellen): fällt in Trichter, fährt Bänder entlang, verschwindet in Maschinen
func _weg(weg: Array, items: Array) -> Array:
	var pts: Array = []
	for k in weg.size():
		var idx := int(weg[k])
		if idx < 0 or idx >= items.size():
			return []
		var it: Array = items[idx]
		var r := Rect2(it[1], it[2], it[3], it[4])
		var beh := str(Defs.machines.get(it[0], {}).get("behavior", ""))
		var dir := 1 if int(it[5]) >= 0 else -1
		var mitte := r.get_center()
		var naechst := Vector2.ZERO
		if k + 1 < weg.size() and int(weg[k + 1]) < items.size():
			var n: Array = items[int(weg[k + 1])]
			naechst = Rect2(n[1], n[2], n[3], n[4]).get_center()
		if beh == "band":
			var y := r.position.y - 0.5
			var ein := r.position.x + 0.5 if dir > 0 else r.end.x - 0.5
			if not pts.is_empty():
				ein = clampf(pts[-1].x, r.position.x + 0.5, r.end.x - 0.5)
			pts.append(Vector2(ein, y))
			pts.append(Vector2(r.end.x if dir > 0 else r.position.x, y))
		elif beh == "rohr":
			var von: Vector2 = pts[-1] if not pts.is_empty() else mitte
			if r.size.x >= r.size.y:
				pts.append(Vector2(clampf(von.x, r.position.x, r.end.x), mitte.y))
				pts.append(Vector2(clampf(naechst.x, r.position.x, r.end.x), mitte.y))
			else:
				pts.append(Vector2(mitte.x, clampf(von.y, r.position.y, r.end.y)))
				pts.append(Vector2(mitte.x, clampf(naechst.y, r.position.y, r.end.y)))
		else:
			if k == 0:
				# woher es kommt: von oben hineingeschüttet, aus dem Boden gebohrt, vom Baum
				match beh:
					"trichter":
						pts.append(Vector2(mitte.x, r.position.y - 9.0))
					"bohrer", "pumpe":
						pts.append(Vector2(mitte.x, float(_plan.h) + UNTEN))
					"setzling":
						pts.append(Vector2(mitte.x, r.position.y - 9.0))
			pts.append(mitte)
			if k + 1 < weg.size():
				# hinaus: unten mittig (Verarbeiter, Trichter, Sieb) oder zur Seite (Bohrer, Fäller)
				if beh in ["bohrer", "faeller"]:
					pts.append(Vector2(r.end.x if dir > 0 else r.position.x, r.end.y - 1.0))
				elif beh != "setzling" and naechst.y > r.end.y:
					pts.append(Vector2(mitte.x, r.end.y))
	return pts


func _kamera() -> void:
	if _plan.is_empty():
		return
	# oben Platz für das, was in die Trichter fällt, unten ein Streifen Erde
	var w := float(_plan.w) + RAND * 2.0
	var h := float(_plan.h) + 10.0 + UNTEN
	var groesse := Vector2(_vp.size)
	var z := minf(groesse.x / (w * CELL), groesse.y / (h * CELL))
	_cam.zoom = Vector2(z, z)
	var sicht := groesse.y / z / CELL
	_cam.position = Vector2(float(_plan.w) * 0.5, float(_plan.h) + UNTEN - sicht * 0.5) * CELL


var _groesse := Vector2i.ZERO


func _process(_dt: float) -> void:
	if not is_visible_in_tree():
		return
	if _vp.size != _groesse:
		_groesse = _vp.size
		_kamera()
	_bild.queue_redraw()
	_bild.get_meta("oben").queue_redraw()


# ---------------------------------------------------------------- Zeichnen

func _zeichne_grund() -> void:
	if _plan.is_empty():
		return
	var pw := float(_plan.w) * CELL
	var boden := float(_plan.h) * CELL
	var weit := Rect2(-400, -400, pw + 800, boden + 800)
	# Himmel, Erde, Grasnarbe
	_bild.draw_rect(weit, Color("#26203a"))
	_bild.draw_rect(Rect2(-400, boden, pw + 800, 400), Color("#4a3426"))
	_bild.draw_rect(Rect2(-400, boden, pw + 800, 1.2), Color("#6b9a3c"))
	var t := Time.get_ticks_msec() / 1000.0
	for it in _plan.get("items", []):
		match str(it[0]):
			"bohrer", "basaltbohrer":
				# Bohrloch mit Erzbrocken darunter
				var x := (float(it[1]) + float(it[3]) * 0.5) * CELL
				_bild.draw_rect(Rect2(x - 1.5, boden, 3.0, BODEN * CELL), Color("#2a1d16"))
				for k in 6:
					var p := Vector2(x + sin(k * 2.3) * 7.0, boden + 3.0 + k * 2.0)
					_bild.draw_circle(p, 0.9, Color("#a8a39b") if k % 2 == 0 else Color("#c9824f"))
			"pumpe":
				var px := float(it[1]) * CELL
				_bild.draw_rect(Rect2(px - 6, boden + 1.2, float(it[3]) * CELL + 12, BODEN * CELL - 4), Color(0.25, 0.5, 0.9, 0.85))
				_bild.draw_line(Vector2(px + float(it[3]), float(it[2] + it[4]) * CELL), Vector2(px + float(it[3]), boden + 6), Color("#3c3c48"), 1.0)
			"setzling":
				# Baum, der wächst und wieder gefällt wird
				var cx := (float(it[1]) + float(it[3]) * 0.5) * CELL
				var g := clampf(fmod(t + float(it[1]) * 0.37, 6.0) / 4.0, 0.15, 1.0)
				var fuss := float(it[2]) * CELL
				_bild.draw_rect(Rect2(cx - 1.0, fuss - 16.0 * g, 2.0, 16.0 * g), Color("#6b4a2e"))
				_bild.draw_circle(Vector2(cx, fuss - 17.0 * g), 6.0 * g, Color("#3f7d3a"))
				_bild.draw_circle(Vector2(cx - 2.0, fuss - 19.0 * g), 3.5 * g, Color("#5c9a46"))


func _zeichne_fluss(ci: Node2D) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for w in _wege:
		if w.mat <= 0 or w.len <= 0.1:
			continue
		var c: Color = Defs.colors[w.mat]
		var n := maxi(1, int(w.len / ABSTAND))
		for k in n:
			var s := fmod(t * TEMPO + k * ABSTAND, n * ABSTAND)
			if s > w.len:
				continue
			var p := _punkt(w.pts, s)
			if _verdeckt.any(func(r: Rect2): return r.grow(-0.3).has_point(p)):
				continue
			var a := clampf(minf(s, w.len - s) / 2.0, 0.0, 1.0)
			var q := p * CELL
			ci.draw_circle(q, 1.25, Color(c.darkened(0.45), a))
			ci.draw_circle(q, 0.95, Color(c, a))
			ci.draw_circle(q + Vector2(-0.3, -0.3), 0.35, Color(c.lightened(0.35), a))


func _punkt(pts: Array, s: float) -> Vector2:
	for k in range(1, pts.size()):
		var l: float = pts[k - 1].distance_to(pts[k])
		if s <= l:
			return pts[k - 1].lerp(pts[k], s / maxf(l, 0.001))
		s -= l
	return pts[-1]
