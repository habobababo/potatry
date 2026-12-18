extends PanelContainer
## Baupläne (N): Anlagen benennen, speichern, wieder einfügen, mit Mitspielern teilen oder als Text weitergeben.
## Gespeichert wird je Rechner, nicht je Welt (user://bauplaene.json).

const Style := preload("res://scripts/style.gd")
const DATEI := "user://bauplaene.json"
const KENNUNG := "POTATRY1:"
const MAX_CODE := 60000
const MAX_MAUERN := 8000

var game: Node2D
var hud: CanvasLayer
var plaene: Array = []            # {name, plan (reine JSON-Daten), von}
var _name: LineEdit
var _sichern: Button
var _liste: VBoxContainer
var _leer: Label


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_theme_stylebox_override("panel", Style.panel(0.96))
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	visible = false
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 10)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	m.add_child(v)
	var head := HBoxContainer.new()
	var title := Label.new()
	title.text = "Baupläne"
	title.add_theme_font_size_override("font_size", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(_knopf("Schließen (N)", toggle))
	v.add_child(head)
	var neu := HBoxContainer.new()
	_name = LineEdit.new()
	_name.placeholder_text = "Name, zum Beispiel: Eisenwerk"
	_name.max_length = 40
	_name.focus_mode = Control.FOCUS_CLICK
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.text_submitted.connect(func(_t): _speichere_clip())
	_name.gui_input.connect(func(ev):
		if ev is InputEventKey and ev.pressed and ev.physical_keycode in [KEY_ESCAPE, KEY_TAB]:
			_name.release_focus()
			_name.accept_event())
	neu.add_child(_name)
	_sichern = _knopf("Kopiertes speichern", _speichere_clip)
	neu.add_child(_sichern)
	neu.add_child(_knopf("Text einfügen", func(): _aus_text(DisplayServer.clipboard_get(), "")))
	v.add_child(neu)
	v.add_child(HSeparator.new())
	_leer = Label.new()
	_leer.text = "Noch keine Baupläne. Kopiere eine Anlage (Strg+C, Rahmen ziehen) und speichere sie hier."
	v.add_child(_leer)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(860, 380)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_liste = VBoxContainer.new()
	_liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_liste.add_theme_constant_override("separation", 6)
	scroll.add_child(_liste)
	v.add_child(scroll)
	_lade()


func _knopf(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


func toggle() -> void:
	if not visible and game.braucht_arme():
		return
	var on := not visible
	hud.close_windows()
	visible = on
	_name.release_focus()
	if on:
		_zeige()


func _input(ev: InputEvent) -> void:
	if not game.initialized or hud.is_paused() or not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	var k := ev as InputEventKey
	if k.ctrl_pressed or k.alt_pressed or k.meta_pressed or get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if ev.is_action("bauplaene") or visible and k.physical_keycode == KEY_ESCAPE:
		toggle()
		get_viewport().set_input_as_handled()


## Startpunkt fürs Gamepad
func first() -> Control:
	return _sichern


# ---------------------------------------------------------------- Liste

func _zeige() -> void:
	_sichern.disabled = game.builder.clip.is_empty()
	_sichern.tooltip_text = "Erst etwas kopieren (Strg+C)" if _sichern.disabled else ""
	_leer.visible = plaene.is_empty()
	for c in _liste.get_children():
		c.queue_free()
	for p in plaene:
		var clip := lies(p.plan)
		if clip.is_empty():
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		# bis zu fünf Symbole zeigen, was drin steckt
		var arten := {}
		for it in clip.items:
			arten[it.type] = int(arten.get(it.type, 0)) + 1
		var keys: Array = arten.keys()
		keys.sort_custom(func(a, b): return arten[a] > arten[b])
		var bilder := HBoxContainer.new()
		bilder.custom_minimum_size.x = 150
		for k in keys.slice(0, 5):
			var t := TextureRect.new()
			t.texture = Icons.machine(k)
			t.custom_minimum_size = Vector2(26, 26)
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			t.tooltip_text = "%d × %s" % [arten[k], Defs.machines[k].name]
			bilder.add_child(t)
		row.add_child(bilder)
		var l := Label.new()
		l.text = "%s\n%d Maschinen, %d × %d Zellen%s" % [p.name, clip.items.size(), clip.w, clip.h, " · von %s" % p.von if str(p.get("von", "")) != "" else ""]
		l.tooltip_text = "Kosten: " + Defs.ids_text(game.builder.clip_cost(clip))
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		l.clip_text = true
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		row.add_child(_knopf("Bauen", func(): _nimm(p)))
		if game.players.size() > 1:
			row.add_child(_knopf("Teilen", func():
				game._send("req_bauplan", [code(p)])
				hud.toast("„%s“ an alle Mitspieler geschickt." % p.name, 2.5)))
		row.add_child(_knopf("Als Text", func():
			DisplayServer.clipboard_set(code(p))
			hud.toast("Bauplan liegt als Text in der Zwischenablage.", 2.5)))
		var weg := _knopf("Löschen", Callable())
		weg.pressed.connect(func():
			if weg.text == "Löschen":
				weg.text = "Wirklich?"
				return
			plaene.erase(p)
			_sichere_datei()
			_zeige())
		row.add_child(weg)
		_liste.add_child(row)


func _speichere_clip() -> void:
	if game.builder.clip.is_empty():
		hud.toast("Erst eine Anlage kopieren (Strg+C).", 2.5)
		return
	var n := _name.text.strip_edges()
	if n == "":
		n = "Bauplan %d" % (plaene.size() + 1)
	plaene.push_front({"name": n, "plan": schreib(game.builder.clip), "von": ""})
	_name.text = ""
	_name.release_focus()
	_sichere_datei()
	_zeige()
	hud.toast("„%s“ gespeichert." % n, 2.0)


func _nimm(p: Dictionary) -> void:
	game.builder.clip = lies(p.plan)
	hud.close_windows()
	game.set_tool("*einfuegen")


# ---------------------------------------------------------------- Umwandeln

## Zwischenablage -> reine JSON-Daten
func schreib(clip: Dictionary) -> Dictionary:
	var items: Array = []
	for it in clip.items:
		items.append([it.type, it.x, it.y, it.w, it.h, it.dir, it.cfg])
	var walls: Array = []
	for c in clip.walls:
		walls.append_array([c.x, c.y])
	return {"w": clip.w, "h": clip.h, "items": items, "walls": walls}


func _zahl(v, lo: int, hi: int) -> int:
	return clampi(int(v), lo, hi) if v is int or v is float else lo


## JSON-Daten -> Zwischenablage. Pläne kommen auch von anderen: Alles Unbekannte fliegt raus.
func lies(d) -> Dictionary:
	if not d is Dictionary or not d.get("items") is Array:
		return {}
	var out := {"w": _zahl(d.get("w"), 1, 400), "h": _zahl(d.get("h"), 1, 300), "items": [], "walls": []}
	for q in d.items.slice(0, game.builder.MAX_ITEMS):
		if not q is Array or q.size() < 7 or not q[0] is String or not Defs.machines.has(q[0]):
			continue
		var md: Dictionary = Defs.machines[q[0]]
		if not md.get("buildable", true):
			continue
		out.items.append({"type": q[0], "beh": str(md.behavior), "x": _zahl(q[1], 0, 400), "y": _zahl(q[2], 0, 300),
			"w": _zahl(q[3], 1, 400), "h": _zahl(q[4], 1, 300), "dir": 1 if _zahl(q[5], -1, 1) >= 0 else -1,
			"cfg": _cfg(str(md.behavior), q[6])})
	var walls = d.get("walls")
	if walls is Array:
		for k in range(0, mini(walls.size() - 1, MAX_MAUERN * 2), 2):
			out.walls.append(Vector2i(_zahl(walls[k], 0, 400), _zahl(walls[k + 1], 0, 300)))
	return out if not out.items.is_empty() or not out.walls.is_empty() else {}


## Nur bekannte Einstellungen mit passendem Typ
func _cfg(beh: String, c) -> Dictionary:
	var out: Dictionary = game.machines.default_cfg(beh)
	if not c is Dictionary:
		return out
	if beh in game.strom.HOERT and c.has("sig"):
		out.sig = _zahl(c.sig, -6, 6)
	for k in game.CFG_KEYS.get(beh, []):
		if not c.has(k):
			continue
		var v = c[k]
		if k in ["angle", "power", "interval", "spread"]:
			out[k] = _zahl(v, 0, 360)
		elif k == "ab":
			out[k] = _zahl(v, 0, 100000)
		elif k == "kanal":
			out[k] = _zahl(v, 1, 6)
		elif k in ["ziel", "mehr", "an", "auf", "auto"]:
			out[k] = v is bool and v
		elif k == "outs":
			if v is Array and v.size() == 3 and v.all(func(o): return o is Array and o.size() == 2):
				out[k] = v.map(func(o): return [str(o[0]), _zahl(o[1], 0, 9)])
		elif v is String:
			out[k] = v.left(40)
	return out


func code(p: Dictionary) -> String:
	var roh := JSON.stringify({"name": p.name, "plan": p.plan}).to_utf8_buffer()
	return KENNUNG + Marshalls.raw_to_base64(roh.compress(FileAccess.COMPRESSION_GZIP))


func _aus_text(text: String, von: String) -> bool:
	text = text.strip_edges()
	var ok := false
	if text.begins_with(KENNUNG) and text.length() <= MAX_CODE:
		var roh := Marshalls.base64_to_raw(text.substr(KENNUNG.length()))
		if roh.size() > 18:
			var d = JSON.parse_string(roh.decompress_dynamic(1 << 20, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
			if d is Dictionary and not lies(d.get("plan")).is_empty():
				plaene.push_front({"name": str(d.get("name", "Bauplan")).left(40), "plan": schreib(lies(d.plan)), "von": von.left(24)})
				ok = true
	if ok:
		_sichere_datei()
		if visible:
			_zeige()
	elif von == "":
		hud.toast("In der Zwischenablage liegt kein Bauplan.", 2.5)
	return ok


## Ein Mitspieler hat einen Plan geteilt
func empfange(text: String, von: String) -> void:
	if _aus_text(text, von):
		hud.toast("%s teilt den Bauplan „%s“. Er liegt unter N." % [von, plaene[0].name], 4.0)


func _lade() -> void:
	if not FileAccess.file_exists(DATEI):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(DATEI))
	if d is Array:
		plaene = d.filter(func(p): return p is Dictionary and p.has("name") and p.has("plan"))


func _sichere_datei() -> void:
	var f := FileAccess.open(DATEI, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(plaene))
