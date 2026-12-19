extends Control
## Fabrik-Ansicht (Alt halten, Gamepad: Steuerkreuz links ohne Werkzeug): Durchsatz und Auslastung an jeder Maschine,
## Bilanz je Material und der Engpass. Zeichnet auf Bildschirmebene, damit die Schrift scharf bleibt.

const Style := preload("res://scripts/style.gd")
const ROT := Color("#a8281e")
const GELB := Color("#8a6410")
const GRUEN := Color("#256b3c")

var game: Node2D
var an := false              # am Gamepad umgeschaltet
var _font: Font
var _belegt: Array[Rect2] = []   # schon gezeichnete Schilder dieses Bildes


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font


func sichtbar() -> bool:
	return game.initialized and game.local != null and game.evo.arme() and (an or Input.is_action_pressed("fabrik") or "--alt" in OS.get_cmdline_user_args())


func _process(_dt: float) -> void:
	visible = sichtbar()
	if visible:
		queue_redraw()


func _draw() -> void:
	var f: Node2D = game.fabrik
	var xf := game.get_viewport().get_canvas_transform()
	var view := Rect2(Vector2.ZERO, size)
	var eng: Array = f.engpass()
	_belegt.clear()
	for m in game.machines.list.values():
		if not f.raten.has(m.id) or game.machines.carries(m) and game.machines.length(m) < 10:
			continue
		var r: Rect2 = xf * Rect2(m.x * 2, m.y * 2, m.w * 2, m.h * 2)
		if not view.grow(40).intersects(r):
			continue
		var rate: float = f.raten[m.id][0]
		var u: float = f.raten[m.id][1]
		var warn := int(m.get("warn", 0))
		var zeilen: Array = ["%d / Min." % roundi(rate)]
		var col := Color(Style.BASALT, 0.92)
		if warn > 0:
			col = ROT if warn != 4 else GELB
			zeilen.append("✕ " + ["", "Kohle fehlt", "staut sich", "Loch leer", "voll", "nichts da", "Wasser fehlt", "Antrieb fehlt", "zu wenig Strom", "kein Ziel", "keine Ader", "kein Himmel", "kein Empfänger"][warn])
		elif u >= 0.0:
			zeilen.append("%d %%" % roundi(u * 100.0))
			if m.beh == "prozessor":
				col = GRUEN if u >= 0.75 else (GELB if rate > 0.0 else col)
		_schild(Vector2(clampf(r.get_center().x, 50.0, size.x - 50.0), r.position.y - 8.0), zeilen, col, not eng.is_empty() and eng[1] == m.id)
	_tafel(f, eng)


func _schild(unten: Vector2, zeilen: Array, col: Color, stark: bool) -> void:
	var w := 0.0
	for z in zeilen:
		w = maxf(w, _font.get_string_size(z, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x)
	var r := Rect2(unten.x - w * 0.5 - 8.0, unten.y - zeilen.size() * 17.0 - 6.0, w + 16.0, zeilen.size() * 17.0 + 6.0)
	for _versuch in 4:   # Nachbarn überdecken sich sonst: nach oben ausweichen
		for b in _belegt:
			if b.intersects(r):
				r.position.y = b.position.y - r.size.y - 3.0
	_belegt.append(r)
	draw_style_box(Style.box(col, Color.WHITE if stark else Color(col.lightened(0.3), 0.9), 2 if stark else 1, 8, 0), r)
	for i in zeilen.size():
		draw_string(_font, Vector2(r.position.x, r.position.y + 16.0 + i * 17.0), zeilen[i], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 14, Color.WHITE)


func _tafel(f: Node2D, eng: Array) -> void:
	var keys: Array = f.bilanz.keys()
	keys.sort_custom(func(a, b): return f.bilanz[a][0] + f.bilanz[a][1] > f.bilanz[b][0] + f.bilanz[b][1])
	keys = keys.slice(0, 9)
	var w := 380.0
	var h := 62.0 + maxi(1, keys.size()) * 22.0 + (44.0 if not eng.is_empty() else 0.0)
	var r := Rect2(12.0, size.y - h - 12.0, w, h)
	draw_style_box(Style.kasten("leiste"), r)
	var y := r.position.y + 24.0
	draw_string(_font, Vector2(r.position.x + 14, y), "Deine Fabrik pro Minute", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Style.GOLD)
	y += 22.0
	if keys.is_empty():
		draw_string(_font, Vector2(r.position.x + 14, y), "Noch läuft nichts. Gemessen wird alle 5 Sekunden.", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Style.TEXT)
		y += 22.0
	for k in keys:
		var b: Array = f.bilanz[k]
		draw_texture_rect(Icons.mat(k), Rect2(r.position.x + 14, y - 15, 18, 18), false)
		draw_string(_font, Vector2(r.position.x + 38, y), Defs.mat_name(k), HORIZONTAL_ALIGNMENT_LEFT, 130, 14, Style.TEXT)
		draw_string(_font, Vector2(r.position.x + 165, y), "+%d" % roundi(b[0]), HORIZONTAL_ALIGNMENT_RIGHT, 60, 14, Color("#8be07a"))
		draw_string(_font, Vector2(r.position.x + 230, y), "−%d" % roundi(b[1]), HORIZONTAL_ALIGNMENT_RIGHT, 60, 14, Color("#ffb08a"))
		draw_string(_font, Vector2(r.position.x + 296, y), ("= %d" % roundi(b[0] - b[1])).replace("-", "−"), HORIZONTAL_ALIGNMENT_RIGHT, 70, 14, Style.TEXT)
		y += 22.0
	if not eng.is_empty():
		draw_multiline_string(_font, Vector2(r.position.x + 14, y + 4), "Engpass: " + str(eng[0]), HORIZONTAL_ALIGNMENT_LEFT, w - 28, 14, 2, Color("#ffb08a"))
