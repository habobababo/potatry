extends PanelContainer
## Fähigkeiten (C): Stufe, Erfahrung, Mana und der Fähigkeitsbaum der eigenen Figur.
## Klick auf eine Fähigkeit lernt einen Rang, aktive Fähigkeiten zieht man auf die Leiste.

const Style := preload("res://scripts/style.gd")
const SP_W := 150.0           # Abstand der Spalten im Baum
const RE_H := 108.0           # Abstand der Reihen
const KNOPF := 62.0

var game: Node2D
var hud: CanvasLayer
var _titel: Label
var _bild: TextureRect
var _stufe: Label
var _xp: ProgressBar
var _xp_text: Label
var _mana: Label
var _punkte: Label
var _wirkungen: RichTextLabel
var _flaeche: Control          # Baum: Knöpfe und Linien
var _info: RichTextLabel
var _sig := ""
var _hover := ""
var _knoepfe := {}             # Fähigkeit -> Button


func _ready() -> void:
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
	_titel = Label.new()
	Style.titel(_titel, 30)
	_titel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_titel)
	var close := Button.new()
	close.text = "Schließen (C)"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(toggle)
	head.add_child(close)
	v.add_child(head)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	v.add_child(cols)
	# links: Figur, Stufe, Erfahrung, Mana
	var links := VBoxContainer.new()
	links.custom_minimum_size.x = 270
	links.add_theme_constant_override("separation", 6)
	cols.add_child(links)
	_bild = TextureRect.new()
	_bild.custom_minimum_size = Vector2(110, 110)
	_bild.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bild.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	links.add_child(_bild)
	_stufe = Label.new()
	Style.titel(_stufe, 24)
	_stufe.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	links.add_child(_stufe)
	var xb := Control.new()
	xb.custom_minimum_size = Vector2(260, 20)
	_xp = ProgressBar.new()
	_xp.set_anchors_preset(Control.PRESET_FULL_RECT)
	_xp.show_percentage = false
	Style.balken(_xp, Color("#ffd75a"))
	xb.add_child(_xp)
	_xp_text = Label.new()
	_xp_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_xp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_xp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_xp_text.add_theme_font_size_override("font_size", 12)
	_xp_text.add_theme_color_override("font_outline_color", Color.BLACK)
	_xp_text.add_theme_constant_override("outline_size", 3)
	xb.add_child(_xp_text)
	links.add_child(xb)
	_mana = Label.new()
	_mana.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mana.custom_minimum_size.x = 260
	_mana.add_theme_font_size_override("font_size", 13)
	links.add_child(_mana)
	_punkte = Label.new()
	Style.akzent(_punkte)
	links.add_child(_punkte)
	_wirkungen = RichTextLabel.new()
	_wirkungen.bbcode_enabled = true
	_wirkungen.fit_content = true
	_wirkungen.scroll_active = false
	_wirkungen.custom_minimum_size = Vector2(260, 0)
	_wirkungen.add_theme_font_size_override("normal_font_size", 12)
	links.add_child(_wirkungen)
	var reset := Button.new()
	reset.text = "Punkte zurücksetzen"
	reset.tooltip_text = "Alle Punkte dieser Figur werden wieder frei. Kostet nichts."
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(func(): game._send("req_verlerne", []))
	links.add_child(reset)
	cols.add_child(VSeparator.new())
	# rechts: der Baum
	var rechts := VBoxContainer.new()
	cols.add_child(rechts)
	_flaeche = Control.new()
	_flaeche.custom_minimum_size = Vector2(SP_W * 3, RE_H * 4)
	_flaeche.draw.connect(_linien)
	rechts.add_child(_flaeche)
	rechts.add_child(HSeparator.new())
	_info = RichTextLabel.new()
	_info.bbcode_enabled = true
	_info.fit_content = true
	_info.scroll_active = false
	_info.custom_minimum_size = Vector2(SP_W * 3, 80)
	_info.add_theme_font_size_override("normal_font_size", 13)
	rechts.add_child(_info)


func toggle() -> void:
	if not visible and game.braucht_arme():
		return
	var on := not visible
	hud.close_windows()
	visible = on
	_sig = ""
	refresh()


func _input(ev: InputEvent) -> void:
	if not game.initialized or hud.is_paused() or not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	var k := ev as InputEventKey
	if k.ctrl_pressed or k.alt_pressed or k.meta_pressed or get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if ev.is_action("faehigkeiten") or visible and k.physical_keycode == KEY_ESCAPE:
		toggle()
		get_viewport().set_input_as_handled()


func _figur() -> String:
	return game.local.figur if game.local else ""


func refresh() -> void:
	if not visible:
		return
	var h: Node = game.held
	var m: Dictionary = h.mein
	if h.mein_frei():
		_mana.text = "Mana %d / %d" % [int(m.get("mana", 0)), int(m.get("mana_max", 0))]
	_wirkungen.text = _wirkungen_text()
	var sig := "%s|%s|%s|%s|%s|%s|%s" % [m.get("xp", 0), m.get("punkte", 0), m.get("raenge", {}), m.get("frei", false), m.get("wstufe", {}), m.get("mana_max", 0), _figur()]
	if sig == _sig:
		return
	_sig = sig
	var f := _figur()
	var cd: Dictionary = Defs.charaktere.get(f, {})
	_titel.text = "Fähigkeiten · %s" % cd.get("name", f)
	_bild.texture = Icons.portrait(str(cd.get("bild", f)))
	var stufe := int(m.get("stufe", 1))
	_stufe.text = "Stufe %d" % stufe
	if int(m.get("bis", 0)) > 0:
		_xp.max_value = int(m.bis)
		_xp.value = int(m.get("in", 0))
		_xp_text.text = "%d / %d XP" % [int(m.get("in", 0)), int(m.bis)]
	else:
		_xp.max_value = 1
		_xp.value = 1
		_xp_text.text = "Höchste Stufe"
	if h.mein_frei():
		_mana.text = "Mana %d / %d" % [int(m.get("mana", 0)), int(m.get("mana_max", 0))]
		_mana.add_theme_color_override("font_color", Color("#7fc8ff"))
	else:
		_mana.text = "Dein Mana schläft noch. Es erwacht, wenn ihr den ersten Boss besiegt. Bis dahin wirken nur die Fähigkeiten mit Stern."
		_mana.add_theme_color_override("font_color", Color("#c8c6cc"))
	_punkte.text = "Freie Punkte: %d" % int(m.get("punkte", 0))
	_wirkungen.text = _wirkungen_text()
	_baue_baum(f)
	_zeige_info()


func _wirkungen_text() -> String:
	var t := "[color=#c8c6cc]Eine Stufe gibt %d Leben, %d Mana und einen Punkt. Erfahrung gibt es für Gegner, Bosse, Truhen, Quests, Forschung und neue Stufen der Mutterpotato.[/color]" % [int(game.held.st("leben_je_stufe", 3)), int(game.held.st("mana_je_stufe", 4))]
	var bs: Array = game.held.meine_buffs()
	if not bs.is_empty():
		t += "\n[b]Wirkt gerade:[/b]"
		for b in bs:
			t += "\n• %s (%d s)" % [b[0], ceili(b[1])]
	var ws: Dictionary = game.held.mein.get("wstufe", {})
	if not ws.is_empty():
		t += "\n[b]Verstärkte Waffen:[/b]"
		for k in ws:
			t += "\n• " + game.held.waffen_name(k)
	return t


func _pos(d: Dictionary) -> Vector2:
	return Vector2((float(d.get("spalte", 1)) + 0.5) * SP_W, (float(d.get("reihe", 0)) + 0.5) * RE_H)


func _baue_baum(f: String) -> void:
	for c in _flaeche.get_children():
		_flaeche.remove_child(c)
		c.queue_free()
	_knoepfe.clear()
	var b: Dictionary = game.held.baum(f)
	for k in b:
		_flaeche.add_child(_knopf(k, b[k]))
	_flaeche.queue_redraw()


func _zustand(k: String, d: Dictionary) -> String:
	var h: Node = game.held
	var r: int = h.mein_rang(k)
	if r >= int(d.get("max", 1)):
		return "voll"
	if int(h.mein.get("stufe", 1)) < int(d.get("ab", 1)):
		return "gesperrt"
	var vor := str(d.get("braucht", ""))
	if vor != "" and h.mein_rang(vor) <= 0:
		return "gesperrt"
	if int(h.mein.get("punkte", 0)) <= 0:
		return "gelernt" if r > 0 else "wartet"
	return "lernbar"


func _knopf(k: String, d: Dictionary) -> Control:
	var h: Node = game.held
	var r: int = h.mein_rang(k)
	var z := _zustand(k, d)
	var aktiv := str(d.get("typ", "")) == "aktiv"
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.icon = Icons.skill(k)
	b.expand_icon = true
	b.custom_minimum_size = Vector2(KNOPF, KNOPF)
	b.size = Vector2(KNOPF, KNOPF)
	b.position = _pos(d) - Vector2(KNOPF, KNOPF) * 0.5
	var rand: Color = {"voll": Style.GOLD, "lernbar": Color("#7fd16b"), "gelernt": Style.GOLD.darkened(0.2)}.get(z, Style.EDGE)
	var flaeche := Color(Style.STONE, 0.9 if r > 0 else 0.55)
	for stil in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(stil, Style.box(flaeche.lightened(0.15) if stil == "hover" else flaeche, rand, 3 if z == "lernbar" or r > 0 else 1, 32 if aktiv else 8, 4))
	if z == "gesperrt" or r == 0 and z != "lernbar":
		b.modulate = Color(1, 1, 1, 0.45)
	b.pressed.connect(func():
		if z == "lernbar":
			game._send("req_lerne", [k]))
	b.mouse_entered.connect(func(): _hover = k; _zeige_info())
	b.mouse_exited.connect(func():
		if _hover == k:
			_hover = ""
			_zeige_info())
	if aktiv and r > 0:
		b.set_drag_forwarding(func(_p):
			var t := TextureRect.new()
			t.texture = Icons.skill(k)
			t.custom_minimum_size = Vector2(36, 36)
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			b.set_drag_preview(t)
			return {"potatry_item": "s:" + k, "from": -1}, func(_p, _d): return false, func(_p, _d): pass)
	var l := Label.new()
	l.text = "%d/%d" % [r, int(d.get("max", 1))]
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.offset_right = -4
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)
	if not aktiv:
		var s := Label.new()
		s.text = "★"
		s.position = Vector2(4, 1)
		s.add_theme_font_size_override("font_size", 12)
		s.add_theme_color_override("font_color", Style.GOLD)
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(s)
	_knoepfe[k] = b
	return b


## Linien von jeder Fähigkeit zu ihrer Voraussetzung
func _linien() -> void:
	var b: Dictionary = game.held.baum(_figur())
	for k in b:
		var vor := str(b[k].get("braucht", ""))
		if vor == "" or not b.has(vor):
			continue
		var an: bool = game.held.mein_rang(vor) > 0
		var a := _pos(b[vor])
		var e := _pos(b[k])
		var mitte := Vector2(a.x, (a.y + e.y) * 0.5)
		var farbe := Color(Style.GOLD, 0.9) if an else Color(Style.EDGE, 0.6)
		_flaeche.draw_polyline(PackedVector2Array([a, mitte, Vector2(e.x, mitte.y), e]), farbe, 3.0 if an else 2.0, true)
	for r in 4:
		var ab: int = [1, 3, 6, 10][r]
		_flaeche.draw_string(ThemeDB.fallback_font, Vector2(2, r * RE_H + 14), "ab Stufe %d" % ab, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(Style.TEXT, 0.45))


func _zeige_info() -> void:
	var h: Node = game.held
	if _hover == "":
		_info.text = "[color=#c8c6cc]Klick auf eine grün umrandete Fähigkeit lernt einen Rang. Aktive Fähigkeiten (rund) ziehst du auf die Leiste und benutzt sie mit 1–9, sie kosten Mana. Fähigkeiten mit Stern wirken von selbst. Jede Figur hat ihren eigenen Baum, die Punkte gelten für alle.[/color]"
		return
	var d: Dictionary = h.baum(_figur()).get(_hover, {})
	var r: int = h.mein_rang(_hover)
	var t := "[b]%s[/b]  Rang %d / %d\n%s" % [d.get("name", ""), r, int(d.get("max", 1)), d.get("text", "")]
	if str(d.get("typ", "")) == "aktiv":
		var w: Dictionary = h.skill_werte(d, maxi(1, r))
		var teile: Array = ["%d Mana" % int(d.get("mana", 0)), "%s s Abklingzeit" % String.num(float(d.get("abkling", 0)), 1).trim_suffix(".0")]
		for k in ["schaden", "heilung", "radius", "dauer", "anzahl", "durchschlag"]:
			if w.has(k):
				teile.append("%s %s" % [{"schaden": "Schaden", "heilung": "Heilung", "radius": "Umkreis", "dauer": "Dauer (s)", "anzahl": "Geschosse", "durchschlag": "Durchschlag"}[k], String.num(float(w[k]), 1).trim_suffix(".0")])
		t += "\n[color=#7fc8ff]%s[/color]" % " · ".join(teile)
		if d.has("je_rang") and int(d.get("max", 1)) > 1:
			var je: Array = []
			for k in d.je_rang:
				je.append("+%s %s" % [String.num(float(d.je_rang[k]), 1).trim_suffix(".0"), k])
			t += "\n[color=#c8c6cc]Je weiterem Rang: %s[/color]" % ", ".join(je)
	else:
		var wk: Dictionary = d.get("wirkung", {})
		var je: Array = []
		for k in wk:
			var v := float(wk[k])
			je.append(("+%s %s" % [String.num(v, 1).trim_suffix(".0"), _wort(k)]) if k in ["leben", "mana", "heilung"] else ("+%d %% %s" % [roundi(v * 100.0), _wort(k)]))
		t += "\n[color=#7fd16b]Je Rang: %s[/color]" % ", ".join(je)
	match _zustand(_hover, d):
		"gesperrt":
			var gruende: Array = []
			if int(h.mein.get("stufe", 1)) < int(d.get("ab", 1)):
				gruende.append("ab Stufe %d" % int(d.ab))
			var vor := str(d.get("braucht", ""))
			if vor != "" and h.mein_rang(vor) <= 0:
				gruende.append("braucht %s" % h.baum(_figur()).get(vor, {}).get("name", vor))
			t += "\n[color=#ffb36b]Noch gesperrt: %s[/color]" % ", ".join(gruende)
		"lernbar":
			t += "\n[color=#7fd16b]Klicken zum Lernen.[/color]"
		"voll":
			t += "\n[color=#%s]Ganz gelernt.[/color]" % Style.GOLD.to_html(false)
	if str(d.get("typ", "")) == "aktiv" and r > 0:
		t += "\n[color=#c8c6cc]Auf die Leiste ziehen, um sie zu benutzen.[/color]"
	_info.text = t


func _wort(k: String) -> String:
	return {"schaden": "Schaden", "nahkampf": "Nahkampfschaden", "fernkampf": "Schussschaden", "leben": "Leben", "schutz": "Schutz",
		"mana": "Mana", "manaregen": "Manafluss", "tempo": "Lauftempo", "angriffstempo": "Angriffstempo", "heilung": "Heilung je halbe Sekunde",
		"xp": "Erfahrung", "munition": "Chance, Munition zu sparen", "perk": "Stärke deines Perks"}.get(k, k)
