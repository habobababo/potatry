extends Control
## Klartext an stehenden Maschinen: ein kurzes Schild wie „Kohle fehlt“, ohne dass man Alt hält. Nur in der Nähe der Figur,
## höchstens ein paar auf einmal. Zeichnet auf Bildschirmebene, damit die Schrift scharf bleibt.

const Style := preload("res://scripts/style.gd")
const MAX := 6
const WEIT := 320.0          # Abstand zur Figur in Bildpunkten der Welt

var game: Node2D


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	if not game.initialized or game.local == null or not game.evo.arme() or game.hud.fabrikansicht.visible or game.hud.pad_window() != null:
		return
	var da: Array = []
	for m in game.machines.list.values():
		if int(m.get("warn", 0)) > 0:
			var d: float = game.local.position.distance_to(Vector2(m.x + m.w * 0.5, m.y + m.h * 0.5) * 2.0)
			if d < WEIT:
				da.append([d, m])
	if da.is_empty():
		return
	da.sort_custom(func(a, b): return a[0] < b[0])
	var xf := game.get_viewport().get_canvas_transform()
	var font := ThemeDB.fallback_font
	var belegt: Array[Rect2] = []
	for q in da:
		var m: Dictionary = q[1]
		var s: String = game.machines.WARN_KURZ[int(m.warn)]
		var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 14.0
		var p: Vector2 = xf * Vector2((m.x + m.w * 0.5) * 2.0, m.y * 2.0 - 18.0)      # über dem Warnzeichen
		var r := Rect2(p.x - w * 0.5, p.y - 24.0, w, 22.0)
		if belegt.any(func(b): return b.intersects(r)):
			continue             # Nachbarn mit demselben Ärger: ein Schild reicht
		belegt.append(r)
		draw_style_box(Style.box(Color(Style.BASALT, 0.88), Color("#ff6a55") if int(m.warn) <= 2 else Color("#e7b862"), 1, 6, 0), r)
		draw_string(font, r.position + Vector2(0, 16), s, HORIZONTAL_ALIGNMENT_CENTER, w, 14, Color.WHITE)
		if belegt.size() >= MAX:
			return
