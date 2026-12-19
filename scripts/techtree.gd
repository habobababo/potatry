extends PanelContainer
## Forschungsfenster (T): Spalten = Zweige, Zeilen = Mutterpotato-Stufen (data/tech.json).
## Ein Klick wählt die Forschung fürs ganze Team; geliefert wird an die Mutterpotato.

const Style := preload("res://scripts/style.gd")
const COL_W := 186
const ROW_H := 88
const NODE := Vector2(172, 70)
const LEFT := 92
const TOP := 30

var game: Node2D
var hud: CanvasLayer
var _canvas: Control
var _nodes := {}          # Forschung -> {b, status, bar}
var _pos := {}            # Forschung -> Mitte auf der Fläche
var _info: RichTextLabel
var _hover := ""


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_theme_stylebox_override("panel", Style.panel(0.96))
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_top = -40          # die Leiste darunter bleibt sichtbar
	offset_bottom = -40
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	visible = false
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 2)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	m.add_child(v)
	var head := HBoxContainer.new()
	var title := Label.new()
	title.text = "Forschung"
	Style.titel(title, 30)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.text = "Schließen (T)"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(toggle)
	head.add_child(close)
	v.add_child(head)
	var scroll := ScrollContainer.new()
	v.add_child(scroll)
	_canvas = Control.new()
	_canvas.draw.connect(_draw_lines)
	scroll.add_child(_canvas)
	_build()
	scroll.custom_minimum_size = Vector2(minf(_canvas.custom_minimum_size.x, 1180), minf(_canvas.custom_minimum_size.y, 430) + 4)
	v.add_child(HSeparator.new())
	_info = RichTextLabel.new()
	_info.bbcode_enabled = true
	_info.scroll_active = false
	_info.custom_minimum_size = Vector2(0, 88)
	_info.add_theme_font_size_override("normal_font_size", 14)
	_info.add_theme_font_size_override("bold_font_size", 16)
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_info)


func _build() -> void:
	var cols: Array = Defs.tech_branches.keys()
	for k in Defs.tech_order:
		if not cols.has(str(Defs.tech[k].get("branch", ""))):
			cols.append(str(Defs.tech[k].get("branch", "")))
	# je Feld (Spalte, Stufe) können mehrere Forschungen liegen – dann bekommt die Stufe mehr Zeilen
	var rows := {}
	var top_tier := 0
	for k in Defs.tech_order:
		var d: Dictionary = Defs.tech[k]
		var f := [int(d.get("tier", 0)), cols.find(str(d.get("branch", "")))]
		rows[f] = rows.get(f, []) + [k]
		top_tier = maxi(top_tier, f[0])
	for c in cols.size():
		var b: Dictionary = Defs.tech_branches.get(cols[c], {})
		_label(str(b.get("name", cols[c])), Vector2(LEFT + c * COL_W, 2), NODE.x, _color(cols[c]), 16, true)
	var y := TOP
	for t in top_tier + 1:
		var deep := 1
		for c in cols.size():
			deep = maxi(deep, rows.get([t, c], []).size())
		_label("Start" if t == 0 else "Stufe %d" % t, Vector2(0, y + 22), LEFT - 12, Style.TEXT, 14, false)
		for c in cols.size():
			var list: Array = rows.get([t, c], [])
			for i in list.size():
				_node(list[i], Vector2(LEFT + c * COL_W, y + i * ROW_H))
		y += deep * ROW_H
	_canvas.custom_minimum_size = Vector2(LEFT + cols.size() * COL_W, y)


func _label(text: String, at: Vector2, w: float, col: Color, size_px: int, center: bool) -> void:
	var l := Label.new()
	l.text = text
	l.position = at
	l.custom_minimum_size.x = w
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	_canvas.add_child(l)


func _color(branch: String) -> Color:
	return Color.from_string(str(Defs.tech_branches.get(branch, {}).get("color", "#e7b862")), Style.GOLD)


func _node(k: String, at: Vector2) -> void:
	var d: Dictionary = Defs.tech[k]
	var b := Button.new()
	b.position = at
	b.size = NODE
	b.custom_minimum_size = NODE
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func(): game._send("req_research", [k]))
	# Rechtsklick: vormerken – kommt dran, sobald die laufende Forschung fertig ist
	b.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT and not game.tech_done.has(k):
			game._send("req_forschung_merken", [k])
			b.accept_event())
	b.mouse_entered.connect(func(): _hover = k; _update_info())
	b.mouse_exited.connect(func():
		if _hover == k:
			_hover = ""
			_update_info())
	_canvas.add_child(b)
	var ic := TextureRect.new()
	ic.texture = Icons.any(str(d.get("icon", "u:wurzel")))
	ic.position = Vector2(8, 14)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ic)
	var l := Label.new()
	l.text = str(d.get("name", k))
	l.position = Vector2(48, 9)
	l.add_theme_font_size_override("font_size", 14)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)
	var s := Label.new()
	s.position = Vector2(48, 31)
	s.add_theme_font_size_override("font_size", 12)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(s)
	var bar := ColorRect.new()
	bar.position = Vector2(4, NODE.y - 8)
	bar.size = Vector2(0, 4)
	bar.color = _color(str(d.get("branch", "")))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(bar)
	_nodes[k] = {"b": b, "status": s, "bar": bar}
	_pos[k] = at + NODE * 0.5


func _draw_lines() -> void:
	for k in _pos:
		for n in Defs.tech[k].get("need", []):
			if _pos.has(n):
				var col: Color = _color(str(Defs.tech[k].get("branch", ""))) if game.tech_done.has(n) else Style.EDGE
				var a: Vector2 = _pos[n]
				var b: Vector2 = _pos[k]
				var y0 := a.y + NODE.y * 0.5
				var y1 := b.y - NODE.y * 0.5
				var gap := (ROW_H - NODE.y) * 0.5
				var pts := PackedVector2Array([Vector2(a.x, y0), Vector2(a.x, y0 + gap)])
				if y1 - y0 > ROW_H * 0.5:
					# überspringt eine Zeile: rechts an den Kästen vorbei
					var sx := a.x + NODE.x * 0.5 + 7.0
					pts.append_array([Vector2(sx, y0 + gap), Vector2(sx, y1 - gap)])
				pts.append_array([Vector2(b.x, y1 - gap), Vector2(b.x, y1)])
				_canvas.draw_polyline(pts, col, 3.0)


## Startpunkt fürs Gamepad: laufende Forschung, sonst die erste oben links
func first() -> Control:
	var k := str(game.tech_active)
	if not _nodes.has(k) and not _nodes.is_empty():
		k = _nodes.keys()[0]
	return _nodes[k].b if _nodes.has(k) else null


func toggle() -> void:
	if not visible and game.braucht_arme():
		return
	var on := not visible
	hud.close_windows()
	visible = on
	_hover = ""
	refresh()


func _input(ev: InputEvent) -> void:
	if not game.initialized or hud.is_paused() or not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	var k := ev as InputEventKey
	if k.ctrl_pressed or k.alt_pressed or k.meta_pressed or get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if ev.is_action("forschung") or visible and k.physical_keycode == KEY_ESCAPE:
		toggle()
		get_viewport().set_input_as_handled()


## Fortschritt 0..1
func progress(k: String) -> float:
	var need := 0
	var have := 0
	var cost := Defs.tech_cost_ids(k)
	var got: Dictionary = game.tech_prog.get(k, {})
	for id in cost:
		need += int(cost[id])
		have += mini(int(got.get(id, 0)), int(cost[id]))
	return float(have) / maxf(1.0, need)


func refresh() -> void:
	if not visible or not game.initialized:
		return
	for k in _nodes:
		var n: Dictionary = _nodes[k]
		var done: bool = game.tech_done.has(k)
		var active: bool = game.tech_active == k
		var locked: bool = not done and game.tech_locked(k) != ""
		var f := progress(k)
		n.b.disabled = done or locked or active
		n.b.modulate = Color(1, 1, 1, 0.45) if locked else Color.WHITE
		var col := _color(str(Defs.tech[k].get("branch", "")))
		var st := Style.box(Style.STONE, Style.EDGE, 1, 5, 7)
		if done:
			st = Style.box(col.darkened(0.68), col, 2, 5, 7)
		elif active:
			st = Style.box(Style.MANA.darkened(0.5), Style.MANA_LIGHT, 2, 5, 7)
		n.b.add_theme_stylebox_override("disabled", st)
		var platz: int = game.tech_queue.find(k)
		n.status.text = "✓ erforscht" if done else ("läuft · %d %%" % int(f * 100.0) if active else ("als %d. vorgemerkt" % (platz + 1) if platz >= 0 else ("gesperrt" if locked else ("wählen" if f <= 0.0 else "pausiert · %d %%" % int(f * 100.0)))))
		if platz >= 0 and not active:
			n.b.add_theme_stylebox_override("normal", Style.box(Style.STONE, Style.MANA_LIGHT, 2, 5, 7))
			n.b.modulate = Color.WHITE
		else:
			n.b.remove_theme_stylebox_override("normal")
		n.bar.size = Vector2((NODE.x - 8) * (0.0 if done else f), 4)
	_canvas.queue_redraw()
	_update_info()


func _update_info() -> void:
	var k := _hover if _hover != "" else str(game.tech_active)
	if k == "":
		_info.text = "Wähle eine Forschung und liefere das Material an die Mutterpotato. Jede Lieferung zählt zugleich für ihre nächste Stufe.\n[color=#b9b0c8]Ein Wechsel ist jederzeit möglich, der Fortschritt bleibt erhalten. Rechtsklick merkt bis zu %d Forschungen vor, die danach von selbst drankommen. Es gilt immer fürs ganze Team.[/color]" % game.TECH_QUEUE_MAX
		return
	var d: Dictionary = Defs.tech[k]
	var t := "[b]%s[/b]   %s\n" % [d.get("name", k), d.get("desc", "")]
	if game.tech_done.has(k):
		_info.text = t + "[color=#8abe56]Erforscht[/color]"
		return
	var parts: Array = []
	var cost := Defs.tech_cost_ids(k)
	for id in cost:
		var have := mini(int(game.tech_prog.get(k, {}).get(id, 0)), int(cost[id]))
		parts.append("[color=%s]%s %d / %d[/color]" % ["#8abe56" if have >= int(cost[id]) else "#f4ecd8", Defs.mat_name(id), have, cost[id]])
	t += "Liefern: " + "   ".join(parts)
	var why: String = game.tech_locked(k)
	if why != "":
		t += "\n[color=#ff8a7a]Gesperrt: %s[/color]" % why
	elif game.tech_active != k:
		t += "\n[color=#b9b0c8]Klicken zum Forschen · Rechtsklick: vormerken[/color]"
	if game.tech_queue.has(k):
		t += "\n[color=#9fd8ff]Vorgemerkt als %d. – Rechtsklick nimmt sie wieder heraus[/color]" % (game.tech_queue.find(k) + 1)
	_info.text = t
