extends PanelContainer
## Baupläne (N): Anlagen benennen, speichern, wieder einfügen, mit Mitspielern teilen oder als Text weitergeben.
## Gespeichert wird je Rechner, nicht je Welt (user://bauplaene.json).
## Reiter „Vorlagen“: je Fabrik ein Beispielplan aus data/vorlagen.json mit bewegter Vorschau, sichtbar erst,
## wenn die Maschinen darin frei sind und man an die Zutaten herankommt.

const Style := preload("res://scripts/style.gd")
const VorlagenBild := preload("res://scripts/vorlagenbild.gd")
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
var _reiter: Array = []           # [Meine, Vorlagen]
var _eigene: VBoxContainer
var _vorl: HBoxContainer
var _vliste: VBoxContainer
var _vleer: Label
var _vtitel: Label
var _vbild: SubViewportContainer
var _vtext: Label
var _vrezept: HBoxContainer
var _vkosten: Label
var _vbauen: Button
var _vwahl := ""
var _tab := 0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_theme_stylebox_override("panel", Style.panel(0.96))
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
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
	title.text = "Baupläne"
	Style.titel(title, 30)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(_knopf("Schließen (N)", toggle))
	v.add_child(head)
	var tabs := HBoxContainer.new()
	var gruppe := ButtonGroup.new()
	for i in 2:
		var b := _knopf(["Meine Baupläne", "Vorlagen"][i], func(): _setze_tab(i))
		b.toggle_mode = true
		b.button_group = gruppe
		tabs.add_child(b)
		_reiter.append(b)
	v.add_child(tabs)
	_eigene = VBoxContainer.new()
	_eigene.add_theme_constant_override("separation", 8)
	v.add_child(_eigene)
	_baue_vorlagen(v)
	v = _eigene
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
		_setze_tab(_tab)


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
	if _tab == 1 and _vliste.get_child_count() > 0:
		return _vliste.get_child(0)
	return _sichern


func _setze_tab(i: int) -> void:
	_tab = i
	_reiter[i].set_pressed_no_signal(true)
	_reiter[1 - i].set_pressed_no_signal(false)
	_eigene.visible = i == 0
	_vorl.visible = i == 1
	var n := vorlagen_frei().size()
	_reiter[1].text = "Vorlagen (%d)" % n if n > 0 else "Vorlagen"
	if i == 0:
		_zeige()
	else:
		_zeige_vorlagen()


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


# ---------------------------------------------------------------- Vorlagen

func _baue_vorlagen(v: VBoxContainer) -> void:
	_vorl = HBoxContainer.new()
	_vorl.add_theme_constant_override("separation", 14)
	_vorl.visible = false
	v.add_child(_vorl)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(240, 430)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_vliste = VBoxContainer.new()
	_vliste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vliste.add_theme_constant_override("separation", 4)
	sc.add_child(_vliste)
	_vorl.add_child(sc)
	var rechts := VBoxContainer.new()
	rechts.add_theme_constant_override("separation", 8)
	rechts.custom_minimum_size.x = 600
	_vorl.add_child(rechts)
	_vleer = Label.new()
	_vleer.text = "Noch keine Vorlagen. Sie erscheinen, sobald du die Maschinen dafür freigeschaltet hast und an die Zutaten kommst."
	_vleer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vleer.custom_minimum_size.x = 600
	rechts.add_child(_vleer)
	_vtitel = Label.new()
	Style.titel(_vtitel, 22)
	rechts.add_child(_vtitel)
	_vbild = VorlagenBild.new(game, Vector2(600, 250))
	rechts.add_child(_vbild)
	_vrezept = HBoxContainer.new()
	_vrezept.add_theme_constant_override("separation", 4)
	rechts.add_child(_vrezept)
	_vtext = Label.new()
	_vtext.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vtext.custom_minimum_size.x = 600
	rechts.add_child(_vtext)
	_vkosten = Label.new()
	_vkosten.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vkosten.custom_minimum_size.x = 600
	_vkosten.add_theme_color_override("font_color", Color("#b9b0c8"))
	rechts.add_child(_vkosten)
	var knoepfe := HBoxContainer.new()
	_vbauen = _knopf("Bauen", func(): nimm_vorlage(_vwahl))
	knoepfe.add_child(_vbauen)
	knoepfe.add_child(_knopf("In meine Baupläne", func():
		var d: Dictionary = Defs.vorlagen.get(_vwahl, {})
		var clip := lies(d.get("plan"))
		if clip.is_empty():
			return
		plaene.push_front({"name": str(d.name), "plan": schreib(clip), "von": "Vorlage"})
		_sichere_datei()
		hud.toast("„%s“ liegt jetzt unter Meine Baupläne." % d.name, 2.5)))
	rechts.add_child(knoepfe)


## Vorlagen, die man schon sehen darf: alle Maschinen darin frei, alle Zutaten zu bekommen
func vorlagen_frei() -> Array:
	var bau: Array = game.build_list()
	var da: Dictionary = {}
	var out: Array = []
	for key in Defs.vorlagen:
		var v: Dictionary = Defs.vorlagen[key]
		var plan = v.get("plan")
		if not plan is Dictionary or not plan.get("items") is Array or plan.items.is_empty():
			continue
		if not plan.items.all(func(it): return it is Array and not it.is_empty() and game.unlocked.has(str(it[0])) and str(it[0]) in bau):
			continue
		if da.is_empty():
			da = hud.lexikon.freie_materialien()
		if not v.get("braucht", []).all(func(k): return da.has(Defs.mid(str(k)))):
			continue
		out.append(key)
	return out


## Erste freie Vorlage zu einer Maschine ("" = keine)
func vorlage_fuer(maschine: String) -> String:
	for key in vorlagen_frei():
		if str(Defs.vorlagen[key].get("maschine", "")) == maschine:
			return key
	return ""


func nimm_vorlage(key: String) -> void:
	var clip := lies(Defs.vorlagen.get(key, {}).get("plan"))
	if clip.is_empty():
		return
	game.builder.clip = clip
	hud.close_windows()
	game.set_tool("*einfuegen")


func _zeige_vorlagen() -> void:
	for c in _vliste.get_children():
		_vliste.remove_child(c)
		c.queue_free()
	var frei := vorlagen_frei()
	_vleer.visible = frei.is_empty()
	for c in [_vtitel, _vbild, _vrezept, _vtext, _vkosten, _vbauen.get_parent()]:
		c.visible = not frei.is_empty()
	if frei.is_empty():
		return
	if not _vwahl in frei:
		_vwahl = frei[0]
	for key in frei:
		var d: Dictionary = Defs.vorlagen[key]
		var b := _knopf(str(d.name), Callable())
		b.icon = Icons.machine(str(d.get("maschine", ""))) if Defs.machines.has(str(d.get("maschine", ""))) else null
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 26)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.button_pressed = key == _vwahl
		b.focus_mode = Control.FOCUS_ALL
		b.pressed.connect(func(): _waehle(key))
		b.set_meta("vorlage", key)
		_vliste.add_child(b)
	_waehle(_vwahl)


func _waehle(key: String) -> void:
	_vwahl = key
	for b in _vliste.get_children():
		b.set_pressed_no_signal(b.get_meta("vorlage", "") == key)
	var d: Dictionary = Defs.vorlagen[key]
	_vtitel.text = str(d.name)
	_vtext.text = str(d.get("text", ""))
	_vbild.zeige(d)
	zutaten(_vrezept, d)
	var clip := lies(d.get("plan"))
	_vkosten.text = "%d Maschinen, %d × %d Zellen · Kosten: %s" % [clip.get("items", []).size(), clip.get("w", 0), clip.get("h", 0), Defs.ids_text(game.builder.clip_cost(clip))] if not clip.is_empty() else ""


## Zutaten → Ergebnis der Hauptmaschine als Symbole (auch fürs Lexikon)
func zutaten(box: HBoxContainer, d: Dictionary) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	var items: Array = d.get("plan", {}).get("items", [])
	var haupt := -1
	for i in items.size():
		if items[i] is Array and str(items[i][0]) == str(d.get("maschine", "")):
			haupt = i
			break
	var rein: Array = []
	var raus: Array = []
	for f in d.get("fluss", []):
		var weg: Array = f.get("weg", [])
		var mat := str(f.get("mat", ""))
		if weg.is_empty() or Defs.mid(mat) <= 0:
			continue
		var ziel := rein if int(weg[weg.size() - 1]) == haupt else raus
		if not mat in ziel:
			ziel.append(mat)
	var teile: Array = rein + ["→"] + raus if not rein.is_empty() else raus
	if raus.is_empty():
		teile = rein
	for k in teile:
		if k == "→":
			var l := Label.new()
			l.text = "  →  "
			box.add_child(l)
			continue
		var t := TextureRect.new()
		t.texture = Icons.mat(Defs.mid(k))
		t.custom_minimum_size = Vector2(28, 28)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.tooltip_text = Defs.mat_name(Defs.mid(k))
		t.mouse_filter = Control.MOUSE_FILTER_PASS
		box.add_child(t)
		var l := Label.new()
		l.text = Defs.mat_name(Defs.mid(k)) + "  "
		box.add_child(l)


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
