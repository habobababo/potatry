extends PanelContainer
## Questbuch (J): Hauptquest nach Kapiteln und Nebenquests, mit Zielen, Erklärung und Belohnung.

const Style := preload("res://scripts/style.gd")

var game: Node2D
var hud: CanvasLayer
var _haupt: VBoxContainer
var _neben: VBoxContainer
var _sig := ""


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
	var title := Label.new()
	title.text = "Quests"
	Style.titel(title, 30)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.text = "Schließen (J)"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(toggle)
	head.add_child(close)
	v.add_child(head)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	v.add_child(cols)
	_haupt = _spalte(cols, "Hauptquest: Die Mutterpotato")
	cols.add_child(VSeparator.new())
	_neben = _spalte(cols, "Nebenquests")


func _spalte(parent: Control, text: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	parent.add_child(v)
	var l := Label.new()
	l.text = text
	Style.akzent(l)
	v.add_child(l)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(480, 460)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	sc.add_child(box)
	return box


func toggle() -> void:
	if not visible and not game.quests.neu():
		hud.toast("Quests gibt es nur in neuen Welten.", 2.5)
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
	if ev.is_action("quests") or visible and k.physical_keycode == KEY_ESCAPE:
		toggle()
		get_viewport().set_input_as_handled()


func refresh() -> void:
	if not visible:
		return
	var sig := str(game.quests.bild())
	if sig == _sig:
		return
	_sig = sig
	for b in [_haupt, _neben]:
		for c in b.get_children():
			b.remove_child(c)
			c.queue_free()
	var kapitel := ""
	for k in Defs.quests:
		var q: Dictionary = Defs.quests[k]
		var haupt: bool = q.get("haupt", false)
		var fertig: bool = game.quests.fertig.has(k)
		var offen: bool = game.quests.offen(k)
		var box := _haupt if haupt else _neben
		if haupt and str(q.get("kapitel", "")) != kapitel:
			if not fertig and not offen:
				continue         # spätere Kapitel bleiben eine Überraschung
			kapitel = str(q.kapitel)
			var l := Label.new()
			l.text = kapitel
			l.add_theme_font_size_override("font_size", 17)
			box.add_child(l)
		if fertig or offen:
			var karte := _karte(k, q, fertig)
			box.add_child(karte)
			if not haupt and offen:
				box.move_child(karte, _neben.get_children().filter(func(c): return c.has_meta("offen")).size())
				karte.set_meta("offen", true)
	if _neben.get_child_count() == 0:
		var l := Label.new()
		l.text = "Kommen mit der Hauptquest."
		_neben.add_child(l)


func _karte(k: String, q: Dictionary, fertig: bool) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Style.box(Color(Style.STONE, 0.25 if fertig else 0.6), Style.EDGE if fertig else Style.MANA, 1, 8, 8))
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.mouse_filter = Control.MOUSE_FILTER_PASS
	r.add_theme_font_size_override("normal_font_size", 14)
	r.text = "[color=#7fd16b]✓ %s[/color]" % q.name if fertig else text(k)
	if fertig or q.get("haupt", false):
		p.add_child(r)
		return p
	# offene Nebenquest: anheften, dann steht sie oben rechts unter der Hauptquest
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	v.add_child(r)
	var an: bool = hud.wegzeichen.quest == k
	var b := Button.new()
	b.text = "Lösen" if an else "Anheften"
	b.tooltip_text = "Oben rechts nicht mehr zeigen" if an else "Oben rechts unter der Hauptquest zeigen"
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.focus_mode = Control.FOCUS_ALL if Defs.pad.active else Control.FOCUS_NONE
	b.pressed.connect(func():
		hud.wegzeichen.hefte(k)
		_sig = ""
		refresh())
	v.add_child(b)
	p.add_child(v)
	return p


func erklaerung(k: String) -> String:
	var q: Dictionary = Defs.quests[k]
	return str(q.get("text_gemuetlich", q.get("text", "")) if game.evo.gemuetlich else q.get("text", ""))


## Ganze Quest als Text
func text(k: String) -> String:
	var q: Dictionary = Defs.quests[k]
	var t := "[b]%s[/b]\n" % q.name
	var ziele: Array = q.get("ziele", [])
	for i in ziele.size():
		var ist: int = game.quests.wert(k, i)
		var n: int = game.quests.soll(ziele[i])
		t += "[color=%s]%s %s%s[/color]\n" % ["#7fd16b" if ist >= n else "#ffffff", "✓" if ist >= n else "•", game.quests.ziel_text(ziele[i]), "  %d / %d" % [ist, n] if game.quests.mit_zahl(ziele[i]) and ist < n else ""]
	t += "[color=#c8c6cc]%s[/color]" % erklaerung(k)
	if game.quests.schaltet() and q.has("frei"):
		t += "\n[color=#9fd8ff]Neu zum Bauen: %s[/color]" % ", ".join(q.frei.map(func(m): return str(Defs.machines.get(m, {}).get("name", m))))
	if q.has("lohn"):
		t += "\n[color=#%s]Belohnung: %s[/color]" % [Style.GOLD.to_html(false), Defs.ids_text(Defs._ids(q.lohn, 1))]
	return t
