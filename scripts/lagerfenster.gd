extends PanelContainer
## Lagertruhe oder Mutterpotato (E): links der Inhalt, rechts die eigene Tasche. Material hinüberziehen verschiebt den ganzen Stapel,
## ein Klick 100 Teile, Umschalt+Klick alles von diesem Material. Gerechnet wird beim Host (game.req_store).

const Style := preload("res://scripts/style.gd")
const CELL := 2
const STAPEL := 100

var game: Node2D
var hud: CanvasLayer
var id := 0
var _titel: Array = []        # [Truhe, Tasche]
var _raster: Array = []       # [Truhe, Tasche]
var _zahlen: Array = [{}, {}] # je Seite: Material -> Label
var _sig := ["", ""]
var _tip: Label
var _einst: Button
var _info_bild: TextureRect
var _info: Label
var _zeigt := 0               # Material unter der Maus, 0 = keins


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_theme_stylebox_override("panel", Style.panel(0.96))
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_top = -52
	offset_bottom = -52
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
	# Kopfzeile: was liegt unter der Maus?
	var kopf := HBoxContainer.new()
	kopf.custom_minimum_size.y = 34
	v.add_child(kopf)
	_info_bild = TextureRect.new()
	_info_bild.custom_minimum_size = Vector2(32, 32)
	_info_bild.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_info_bild.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	kopf.add_child(_info_bild)
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", 18)
	kopf.add_child(_info)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 14)
	v.add_child(cols)
	for s in 2:
		var feld := PanelContainer.new()
		feld.add_theme_stylebox_override("panel", Style.box(Color(Style.STONE, 0.35), Style.EDGE, 1, 8, 8))
		_ziel(feld, s)
		cols.add_child(feld)
		var b := VBoxContainer.new()
		feld.add_child(b)
		var l := Label.new()
		Style.akzent(l)
		b.add_child(l)
		_titel.append(l)
		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(6 * 58 + 10, 330)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		b.add_child(sc)
		var g := GridContainer.new()
		g.columns = 6
		g.add_theme_constant_override("h_separation", 6)
		g.add_theme_constant_override("v_separation", 6)
		sc.add_child(g)
		_raster.append(g)
		var kn := HBoxContainer.new()
		b.add_child(kn)
		for q in ([["Alles nehmen", "raus_alles"]] if s == 0 else [["Alles einlagern", "alles"], ["Gleiches einlagern", "gleiches"]]):
			kn.add_child(_knopf(q[0], func(): game._send("req_store", [id, q[1], 0, 0])))
	var fuss := HBoxContainer.new()
	v.add_child(fuss)
	var tip := Label.new()
	_tip = tip
	tip.add_theme_font_size_override("font_size", 13)
	tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fuss.add_child(tip)
	_einst = _knopf("Ein- und Ausgabe", func():
		var m_id := id
		hud.close_windows()
		hud.open_config(m_id))
	fuss.add_child(_einst)
	fuss.add_child(_knopf("Schließen (E)", zu))


func _knopf(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


func auf(m_id: int) -> void:
	hud.close_windows()
	id = m_id
	_sig = ["", ""]
	_zeigt = 0
	var beh: String = game.machines.list.get(id, {}).get("beh", "")
	var mutter := beh == "ziel"
	_einst.text = "Einstellungen" if mutter else "Ein- und Ausgabe"
	_einst.visible = beh != "truhe"
	_tip.text = "Ziehen oder Umschalt+Klick: alles von einem Material · Klick: %d Teile" % STAPEL
	if mutter:
		_tip.text += "\nVon Hand Eingelagertes zählt nicht als Lieferung, nur was hineinfließt."
	visible = true
	refresh()


func zu() -> void:
	visible = false
	id = 0


func _input(ev: InputEvent) -> void:
	if not visible or hud.is_paused() or not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	if ev.physical_keycode == KEY_ESCAPE or ev.is_action("benutzen"):
		zu()
		get_viewport().set_input_as_handled()


func first() -> Control:
	for g in _raster:
		if g.get_child_count() > 0:
			return g.get_child(0)
	return null


func refresh() -> void:
	if not visible:
		return
	var m: Dictionary = game.machines.list.get(id, {})
	if m.is_empty() or game.local.position.distance_to(Vector2(m.x + m.w * 0.5, m.y + m.h) * CELL) > game.STORE_RANGE * CELL:
		zu()
		return
	_titel[0].text = "%s   %d / %d" % [Defs.machines[m.type].name, int(m.n), game.machines.buffer(m, 3000)]
	_titel[1].text = "Deine Tasche   %d / %d" % [game._inv_total(game.my_inv), game.inv_cap()]
	for s in 2:
		var d: Dictionary = m.buf if s == 0 else game.my_inv
		var keys: Array = d.keys().filter(func(k): return int(d[k]) > 0)
		keys.sort()
		if str(keys) != _sig[s]:
			_sig[s] = str(keys)
			_zahlen[s].clear()
			for c in _raster[s].get_children():
				_raster[s].remove_child(c)
				c.queue_free()
			for k in keys:
				_raster[s].add_child(_platz(s, k))
		for k in _zahlen[s]:
			_zahlen[s][k].text = str(int(d.get(k, 0)))
	_zeige_info(m)


func _zeige_info(m: Dictionary) -> void:
	var drin := int(m.buf.get(_zeigt, 0))
	var tasche := int(game.my_inv.get(_zeigt, 0))
	if _zeigt > 0 and drin + tasche > 0:
		_info_bild.texture = Icons.mat(_zeigt)
		_info.text = "%s   %s: %d · Deine Tasche: %d" % [Defs.mat_name(_zeigt), Defs.machines[m.type].name, drin, tasche]
		_info.modulate = Color.WHITE
	else:
		_info_bild.texture = null
		_info.text = "Fahr über ein Material, um zu sehen, was es ist."
		_info.modulate = Color(1, 1, 1, 0.5)


func _maus(mat: int) -> void:
	_zeigt = mat
	var m: Dictionary = game.machines.list.get(id, {})
	if not m.is_empty():
		_zeige_info(m)


func _platz(s: int, mat: int) -> Button:
	var b: Button = hud._hot_button("", Icons.mat(mat), Defs.mat_name(mat), false, func():
		_schiebe(s, mat, 0 if Input.is_key_pressed(KEY_SHIFT) or Defs.pad.active else STAPEL))
	b.toggle_mode = false
	b.mouse_entered.connect(_maus.bind(mat))
	b.mouse_exited.connect(func():
		if _zeigt == mat:
			_maus(0))
	b.custom_minimum_size = Vector2(52, 52)
	_zahlen[s][mat] = hud.inventory._count_label(b)
	b.set_drag_forwarding(
		func(_p):
			var t := TextureRect.new()
			t.texture = Icons.mat(mat)
			t.custom_minimum_size = Vector2(40, 40)
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			b.set_drag_preview(t)
			return {"lager_mat": mat, "von": s},
		func(_p, data): return data is Dictionary and data.get("von", s) != s,
		func(_p, data): _schiebe(data.von, data.lager_mat, 0))
	return b


func _ziel(c: Control, s: int) -> void:
	c.set_drag_forwarding(Callable(),
		func(_p, data): return data is Dictionary and data.get("von", s) != s,
		func(_p, data): _schiebe(data.von, data.lager_mat, 0))


## von = Seite, n = 0 heißt alles
func _schiebe(von: int, mat: int, n: int) -> void:
	game._send("req_store", [id, "raus" if von == 0 else "rein", mat, n])
