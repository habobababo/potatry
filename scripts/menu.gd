extends Control
## Hauptmenü mit Unterseiten: Einzelspieler, Mehrspieler (hosten / beitreten), Mods, Optionen.

const GameScript := preload("res://scripts/game.gd")
const Style := preload("res://scripts/style.gd")
const Welten := preload("res://scripts/welten.gd")
const Buehne := preload("res://scripts/buehne.gd")

# Auswahl bleibt beim Blättern zwischen den Seiten erhalten
var _cfg := ConfigFile.new()
var _page := ""
var _back := ""                # Seite für Zurück/Esc ("" = keine)
var _use_save := false
var _world_name := ""
var _seed_text := ""
var _gemuetlich := false
var _save := ""
var _via := "steam"            # Hosten über "steam" oder "enet"
var _code := ""

var _content: VBoxContainer
var _status: Label
var _friends: VBoxContainer
var _refresh := 0.0
var _upd_box: PanelContainer
var _upd_label: Label
var _upd_bar: ProgressBar
var _upd_buttons: HBoxContainer


func _ready() -> void:
	set_process(false)        # bei Direktstart (--host, --load …) wird das Menü gar nicht erst gebaut
	Updater.mark_good()
	for a in OS.get_cmdline_user_args():
		if a == "--version":
			print("Potatry v%s (Update-Paket: %s, Engine %s, Mauer heißt: %s)" % [Defs.VERSION, Updater.pack_version if Updater.pack_version != "" else "keins", Updater.engine_version(), Defs.mat_name(Defs.mid("mauer"))])
			get_tree().quit.call_deferred()
			return
		if a.begins_with("--export-icons"):
			# -- --export-icons=ORDNER  schreibt alle erzeugten Icons als PNG
			var dir := a.get_slice("=", 1) if "=" in a else "icons"
			if not dir.begins_with("res://") and not dir.begins_with("user://") and not dir.is_absolute_path():
				dir = ProjectSettings.globalize_path("res://").path_join(dir)
			print("Icons exportiert: %d nach %s" % [Icons.export_all(dir), dir])
			get_tree().quit.call_deferred()
			return
		# Kommandozeile: -- --host  bzw.  -- --join=IP:PORT  (z. B. für Tests oder einen Dauer-Host)
		if a == "--host" or a.begins_with("--join="):
			Net.session = {"mode": "offline", "seed": 4242, "save": "", "name": "CLI%d" % (randi() % 1000), "save_name": "cli"}
			if a == "--host":
				Net.host_enet.call_deferred(Net.DEFAULT_PORT, false)
			else:
				Net.join_enet.call_deferred(a.substr(7))
			return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--load="):
			# -- --load=NAME  lädt einen Spielstand direkt (Einzelspieler)
			Net.session = {"mode": "offline", "seed": 0, "save": a.substr(7), "name": Net.player_name(), "save_name": a.substr(7)}
			Net.start_offline.call_deferred()
			return
	if "--featuretest" in OS.get_cmdline_user_args():
		Net.session = {"mode": "offline", "seed": 4242, "save": "", "name": "Test", "save_name": "featuretest"}
		Net.start_offline.call_deferred()
		return
	if "--smoke" in OS.get_cmdline_user_args():
		# Schnellstart für den Rauchtest (tools/smoke.sh)
		Net.session = {"mode": "offline", "seed": 4242, "save": "", "name": "Smoke", "save_name": "smoke"}
		Net.start_offline.call_deferred()
		return
	_cfg.load(Net.SETTINGS)
	_apply_fullscreen()
	Net.lade.weg()
	Style.setze(_test_look() if _test_look() >= 0 else Welten.hoechster())
	theme = Style.theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_skaliere()
	get_window().size_changed.connect(_skaliere)
	Net.klang.musik(true)
	_baue_rahmen()
	set_process(true)
	_build_update_box()
	Updater.state_changed.connect(_update_box)
	if "--update-test" in OS.get_cmdline_user_args():
		# Test: Update sofort installieren und beenden (tools/updatetest.sh)
		Updater.state_changed.connect(func():
			print("UPDATETEST ", Updater.state, " ", Updater.message)
			if Updater.state == Updater.AVAILABLE:
				Updater.download.call_deferred()
			elif Updater.state in [Updater.READY, Updater.ERROR, Updater.UP_TO_DATE, Updater.NEEDS_FULL]:
				get_tree().quit())
		Updater.check(true)
	elif bool(_cfg.get_value("update", "auto_check", true)):
		Updater.check()
	_update_box()

	Net.status.connect(_on_status)
	Net.invited.connect(_on_invited)
	Net.friends_changed.connect(_fill_friends)
	Defs.pad.host = self
	Defs.pad.cross = Vector2(-1, -1)
	show_page("start")
	_auftritt()
	# Test: --menufoto=SEITE:PFAD speichert ein Bild der Menüseite und beendet
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--menufoto="):
			var spec := arg.substr(11)
			show_page(spec.get_slice(":", 0))
			for k in 90:
				await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png(spec.substr(spec.find(":") + 1))
			get_tree().quit()


## Gamepad: das ganze Menü ist ein Fenster
func pad_window() -> Control:
	return self


func pad_first() -> Control:
	# auf den Unterseiten gleich auf den großen Knopf (Spielen, Hosten …) statt auf den ersten Reiter
	for c in _content.get_children():
		if c is Button and not c.disabled:
			return c
	return null


func pad_back() -> void:
	if _back != "":
		Net.leave()
		show_page(_back)


func _test_look() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--look="):
			return int(a.substr(7))
	return -1


## Das Menü ist für 900 Zeilen gebaut und wächst mit dem Fenster (4K, Steam Deck). Das Spiel selbst rechnet mit Faktor 1.
func _skaliere() -> void:
	var s := Vector2(get_window().size)
	get_window().content_scale_factor = clampf(minf(s.x / 1600.0, s.y / 900.0), 0.7, 3.0) * Defs.ui_f


func _exit_tree() -> void:
	if get_window().size_changed.is_connected(_skaliere):
		get_window().size_changed.disconnect(_skaliere)


var _logo: TextureRect
var _fenster: PanelContainer        # Rahmen der Unterseiten
var _start: VBoxContainer           # große Einträge der Startseite
var _rollen: ScrollContainer
var _eintraege: Array = []          # [Knopf, Kasten, Glanz 0..1]
var _schleier: ColorRect
var _t := 0.0


func _baue_rahmen() -> void:
	add_child(Buehne.new())
	# dunkler Verlauf links, damit die Schrift auf jedem Bild steht
	var v := TextureRect.new()
	var g := Gradient.new()
	var d := Style.BASALT.darkened(0.45)
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([Color(d, 0.86), Color(d, 0.5), Color(d, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	v.texture = gt
	v.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	v.offset_right = 760
	add_child(v)

	_logo = TextureRect.new()
	_logo.texture = load("res://grafik/logo.png")
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo.size = Vector2(560, 204)
	_logo.position = Vector2(48, 34)
	var m := ShaderMaterial.new()
	m.shader = load("res://grafik/logo.gdshader")
	m.set_shader_parameter("glut", load("res://grafik/logo_glut.png"))
	_logo.material = m
	add_child(_logo)

	_start = VBoxContainer.new()
	_start.add_theme_constant_override("separation", 2)
	_start.position = Vector2(84, 262)
	_start.custom_minimum_size.x = 480
	_start.draw.connect(_zeichne_glanz)
	add_child(_start)

	_fenster = PanelContainer.new()
	_fenster.add_theme_stylebox_override("panel", Style.kasten("fenster"))
	_fenster.material = Style.stoff("fenster")
	_fenster.position = Vector2(84, 258)
	_fenster.custom_minimum_size = Vector2(620, 0)
	add_child(_fenster)
	var rand := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		rand.add_theme_constant_override("margin_" + side, 14)
	_fenster.add_child(rand)
	_rollen = ScrollContainer.new()
	_rollen.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rand.add_child(_rollen)
	_inhalt = VBoxContainer.new()
	_inhalt.add_theme_constant_override("separation", 10)
	_inhalt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rollen.add_child(_inhalt)
	var fk := preload("res://scripts/funken.gd").new()
	fk.ziele = func(): return [Rect2(_fenster.position, _fenster.size)] if _fenster.visible else []
	add_child(fk)

	var unten := VBoxContainer.new()
	unten.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	unten.grow_vertical = Control.GROW_DIRECTION_BEGIN
	unten.offset_left = 92
	unten.offset_bottom = -26
	unten.custom_minimum_size.x = 620
	unten.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(unten)
	_status = _label(unten, Net.last_error, 16, Color("#ffb36b"))
	_status.add_theme_constant_override("outline_size", 5)
	_status.add_theme_color_override("font_outline_color", Color.BLACK)
	_label(unten, "Version %s" % Defs.VERSION, 13, Color(Style.TEXT, 0.5))

	var z: Dictionary = Style.ZEITALTER[Style.look]
	_zeit = VBoxContainer.new()
	_zeit.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_zeit.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_zeit.offset_right = -44
	_zeit.offset_top = 30
	_zeit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_zeit)
	for q in [[str(z.name), 30, Style.GOLD], [str(z.text), 17, Style.TEXT]]:
		var l := Label.new()
		l.text = q[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		Style.titel(l, q[1], q[2])
		l.add_theme_constant_override("outline_size", 6)
		l.add_theme_color_override("font_outline_color", Color(Style.BASALT.darkened(0.5), 0.7))
		_zeit.add_child(l)

	_schleier = ColorRect.new()
	_schleier.color = Color.BLACK
	_schleier.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_schleier.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_schleier)


var _inhalt: VBoxContainer
var _zeit: VBoxContainer


## Auftritt: aufblenden, der Schriftzug wächst herein, die Einträge folgen nacheinander
func _auftritt() -> void:
	_logo.pivot_offset = Vector2(60, _logo.size.y)
	_logo.modulate.a = 0.0
	_logo.scale = Vector2.ONE * 0.86
	_zeit.modulate.a = 0.0
	var tw := create_tween().set_parallel()
	tw.tween_property(_schleier, "color:a", 0.0, 0.9)
	tw.tween_property(_logo, "modulate:a", 1.0, 0.5).set_delay(0.25)
	tw.tween_property(_logo, "scale", Vector2.ONE, 0.9).set_delay(0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_zeit, "modulate:a", 1.0, 0.8).set_delay(0.8)
	var i := 0
	for e in _eintraege:
		e[0].modulate.a = 0.0
		tw.tween_property(e[0], "modulate:a", 1.0, 0.35).set_delay(0.45 + 0.07 * i)
		i += 1


## Glanz hinter dem gewählten Eintrag der Startseite
func _zeichne_glanz() -> void:
	for e in _eintraege:
		if e[2] < 0.01 or not is_instance_valid(e[0]):
			continue
		var r := Rect2(e[0].position, e[0].size)
		var c := Color(Style.MANA, 0.42 * e[2])
		var o := Color(Style.MANA, 0.0)
		var br: float = 470.0 * (0.6 + 0.4 * e[2])
		_start.draw_polygon(PackedVector2Array([r.position, r.position + Vector2(br, 0), r.position + Vector2(br, r.size.y), r.position + Vector2(0, r.size.y)]), PackedColorArray([c, o, o, c]))
		_start.draw_rect(Rect2(r.position, Vector2(4, r.size.y)), Color(Style.funke(), e[2]))


func _glanz(dt: float) -> void:
	for e in _eintraege:
		var b: Button = e[0]
		if not is_instance_valid(b):
			continue
		var an: bool = b.is_hovered() or b.has_focus() and not _maus_drauf()
		if Defs.pad.active:
			an = Defs.pad._nav == b
		e[2] = move_toward(e[2], 1.0 if an else 0.0, dt * 6.0)
		e[1].content_margin_left = 16.0 + 18.0 * smoothstep(0.0, 1.0, e[2])
	_start.queue_redraw()


func _maus_drauf() -> bool:
	return _eintraege.any(func(e): return is_instance_valid(e[0]) and e[0].is_hovered())


## Höhe des Fensters nach dem Inhalt richten, bei langen Seiten wird gescrollt
func _passe_fenster() -> void:
	if _fenster.visible:
		var platz := get_viewport_rect().size.y - _fenster.position.y - 130.0
		_rollen.custom_minimum_size.y = minf(_inhalt.get_combined_minimum_size().y, platz)
		_fenster.size = Vector2.ZERO


func _process(dt: float) -> void:
	_t += dt
	_glanz(dt)
	_passe_fenster()
	if _page != "beitreten" or not Net.steam_available():
		return
	_refresh -= dt
	if _refresh <= 0.0:
		_refresh = 5.0
		_fill_friends()


func _unhandled_key_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("ui_cancel") and _back != "":
		Net.leave()  # laufenden Verbindungsversuch abbrechen
		show_page(_back)
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- Seiten

func show_page(p: String) -> void:
	_warte_taste = ""
	if _page != "":
		_status.text = ""
	_page = p
	Defs.pad.reset()
	_friends = null
	for k in [_start, _inhalt]:
		for c in k.get_children():
			k.remove_child(c)
			c.queue_free()
	_eintraege = []
	var vorn := p == "start"
	_content = _start if vorn else _inhalt
	_start.visible = vorn
	_fenster.visible = not vorn
	_fenster.custom_minimum_size.x = 940 if p == "figur" else 620
	_rollen.scroll_vertical = 0
	if not vorn:
		_fenster.modulate.a = 0.0
		_fenster.position.x = 60
		var tw := create_tween().set_parallel()
		tw.tween_property(_fenster, "modulate:a", 1.0, 0.18)
		tw.tween_property(_fenster, "position:x", 84.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if not Net.last_invite.is_empty():
		_invite_banner()
	match p:
		"start":
			_page_start()
		"einzel":
			_page_single()
		"mehr":
			_page_multi()
		"hosten":
			_page_host()
		"beitreten":
			_page_join()
		"mods":
			_page_mods()
		"optionen":
			_page_options()
		"figur":
			_page_figur()


func _page_start() -> void:
	_back = ""
	var l := Welten.alle()
	var erster: Button
	if not l.is_empty():
		var i: Dictionary = l[0]
		erster = _gross("Weiterspielen", func():
			_use_save = true
			_save = str(i.name)
			_los("offline"))
		var u := _label(_start, "%s  ·  %s" % [i.name, Welten.beschreibung(i)], 15, Color(Style.TEXT, 0.75))
		var r := MarginContainer.new()
		_start.remove_child(u)
		r.add_theme_constant_override("margin_left", 18)
		r.add_theme_constant_override("margin_bottom", 10)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_child(u)
		_start.add_child(r)
	var e := _gross("Einzelspieler", func(): show_page("einzel"))
	(erster if erster else e).grab_focus()
	_gross("Mehrspieler", func(): show_page("mehr"))
	var fk := Defs.figur(str(_cfg.get_value("spieler", "figur", "")))
	_gross("Figur: %s" % Defs.charaktere.get(fk, {}).get("name", fk), func(): show_page("figur"))
	_gross("Mods", func(): show_page("mods"))
	_gross("Optionen", func(): show_page("optionen"))
	_gross("Beenden", func(): get_tree().quit())


## Eintrag der Startseite: große Zierschrift, rückt beim Anwählen ein und leuchtet
func _gross(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var k := StyleBoxEmpty.new()
	k.content_margin_left = 16
	k.content_margin_top = 3
	k.content_margin_bottom = 5
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, k)
	b.add_theme_font_override("font", Style.schrift(1, true))
	b.add_theme_font_size_override("font_size", 38)
	b.add_theme_color_override("font_outline_color", Color(Style.BASALT.darkened(0.6), 0.8))
	b.add_theme_constant_override("outline_size", 7)
	b.pressed.connect(cb)
	_start.add_child(b)
	_eintraege.append([b, k, 0.0])
	return b


## Spielbare Figur wählen (gilt für alle Welten, auch im Mehrspieler)
func _page_figur() -> void:
	_heading("Figur wählen", "start")
	_label(_content, "Jede Knolle hat eine eigene Stärke im Kampf. Wechseln geht auch später im Pausenmenü.", 14, Color(1, 1, 1, 0.7)).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var w = preload("res://scripts/figurwahl.gd").new(str(_cfg.get_value("spieler", "figur", "")))
	w.gewaehlt.connect(func(key: String):
		_cfg.set_value("spieler", "figur", key)
		_cfg.save(Net.SETTINGS))
	_content.add_child(w)
	_back_button()


func _page_single() -> void:
	_heading("Einzelspieler", "start")
	_world_picker()
	_big("Spielen", func(): _los("offline"))
	_back_button()


func _page_multi() -> void:
	_heading("Mehrspieler", "start")
	_big("Spiel hosten", func(): show_page("hosten")).grab_focus()
	_big("Spiel beitreten", func(): show_page("beitreten"))
	_back_button()


func _page_host() -> void:
	_heading("Spiel hosten", "mehr")
	_world_picker()
	_label(_content, "Mitspieler verbinden sich über", 14, Color(0.75, 0.75, 0.75))
	_tabs(["Steam", "IP-Adresse"], 0 if _via == "steam" else 1, func(i):
		_via = "steam" if i == 0 else "enet"
		show_page("hosten"))
	var can := true
	if _via == "steam":
		can = Net.steam_available()
		_steam_state()
		if can:
			_label(_content, "Im Spiel mit Esc Freunde einladen. Es ist keine Portfreigabe nötig.", 13, Color(0.7, 0.7, 0.7))
	else:
		var row := HBoxContainer.new()
		_content.add_child(row)
		var pl := Label.new()
		pl.text = "Port"
		row.add_child(pl)
		var port := SpinBox.new()
		port.min_value = 1024
		port.max_value = 65535
		port.value = _port()
		port.value_changed.connect(func(x): _store("netz", "port", int(x)))
		row.add_child(port)
		var upnp := CheckBox.new()
		upnp.text = "Am Router freigeben (UPnP)"
		upnp.button_pressed = _upnp()
		upnp.toggled.connect(func(on): _store("netz", "upnp", on))
		row.add_child(upnp)
	_big("Hosten", func(): _los(_via)).disabled = not can
	_back_button()


func _page_join() -> void:
	_heading("Spiel beitreten", "mehr")
	_label(_content, "Über Steam", 18, Style.GOLD)
	_steam_state()
	if Net.steam_available():
		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(0, 130)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_content.add_child(sc)
		_friends = VBoxContainer.new()
		_friends.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(_friends)
		Net.forget_lobby_cache()
		_fill_friends()
		var row := HBoxContainer.new()
		_content.add_child(row)
		var code := _edit(row, "Lobby-Code vom Host", _code, func(t): _code = t)
		var go := func():
			if _code.strip_edges().is_valid_int():
				Net.join_steam(int(_code))
			else:
				_status.text = "Der Lobby-Code besteht nur aus Ziffern."
		code.text_submitted.connect(func(_t): go.call())
		_small(row, "Beitreten", go)
	_label(_content, "Über IP-Adresse", 18, Style.GOLD)
	var ir := HBoxContainer.new()
	_content.add_child(ir)
	var addr := _edit(ir, "IP oder IP:Port", str(_cfg.get_value("netz", "adresse", "")), func(t): _store("netz", "adresse", t.strip_edges()))
	var join_ip := func(): _join_ip(addr.text)
	addr.text_submitted.connect(func(_t): join_ip.call())
	_small(ir, "Beitreten", join_ip)
	_back_button()


func _page_mods() -> void:
	_heading("Mods", "start")
	if Defs.mods.is_empty():
		_label(_content, "Keine Mods geladen. Lege einen Mod-Ordner hinein und starte das Spiel neu.", 15, Color.WHITE)
	for m in Defs.mods:
		_label(_content, "%s  (Version %s)" % [m.name, m.version], 16, Color.WHITE)
	_big("Mod-Ordner öffnen", _open_mods)
	_back_button()


func _page_options() -> void:
	_heading("Optionen", "start")
	_label(_content, "Spielername", 14, Color(0.75, 0.75, 0.75))
	var n := _edit(_content, Net.player_name(), str(_cfg.get_value("spieler", "name", "")), func(t): _store("spieler", "name", t.strip_edges()))
	n.max_length = 20
	var fs := CheckBox.new()
	fs.text = "Vollbild"
	fs.button_pressed = bool(_cfg.get_value("anzeige", "vollbild", Defs.pad.on_deck()))
	fs.toggled.connect(func(on):
		_store("anzeige", "vollbild", on)
		_apply_fullscreen())
	_content.add_child(fs)
	for q in [["Musik", "musik", "laut_musik"], ["Klänge", "klang", "laut_klang"]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		_content.add_child(row)
		var l := Label.new()
		l.text = q[0]
		l.custom_minimum_size.x = 90
		row.add_child(l)
		var sl := HSlider.new()
		sl.max_value = 100
		sl.step = 5
		sl.value = float(Net.klang.get(q[2])) * 100.0
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sl.custom_minimum_size.y = 28
		row.add_child(sl)
		var zahl := Label.new()
		zahl.text = "%d %%" % int(sl.value)
		zahl.custom_minimum_size.x = 56
		zahl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(zahl)
		sl.value_changed.connect(func(x):
			zahl.text = "%d %%" % int(x)
			Net.klang.set(q[2], x / 100.0)
			_store("ton", q[1], x / 100.0)
			if q[1] == "klang":
				Net.klang.spiele("klick"))
	# UI-Größe: wirkt sofort im Menü und im Spiel
	var ur := HBoxContainer.new()
	ur.add_theme_constant_override("separation", 14)
	_content.add_child(ur)
	var ul := Label.new()
	ul.text = "UI-Größe"
	ul.custom_minimum_size.x = 90
	ur.add_child(ul)
	var us := HSlider.new()
	us.min_value = 60
	us.max_value = 200
	us.step = 10
	us.value = Defs.ui_f * 100.0
	us.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	us.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	us.custom_minimum_size.y = 28
	ur.add_child(us)
	var uz := Label.new()
	uz.text = "%d %%" % int(us.value)
	uz.custom_minimum_size.x = 56
	uz.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ur.add_child(uz)
	us.value_changed.connect(func(x): uz.text = "%d %%" % int(x))
	us.drag_ended.connect(func(_c):
		_store("anzeige", "ui_groesse", us.value / 100.0)
		Defs.lade_anzeige()
		_skaliere())
	# Automatisch speichern
	var ar := HBoxContainer.new()
	ar.add_theme_constant_override("separation", 14)
	_content.add_child(ar)
	var al := Label.new()
	al.text = "Automatisch speichern"
	ar.add_child(al)
	var ao := OptionButton.new()
	var stufen := [[0.0, "aus"], [60.0, "jede Minute"], [120.0, "alle 2 Minuten"], [300.0, "alle 5 Minuten"], [600.0, "alle 10 Minuten"]]
	for i in stufen.size():
		ao.add_item(stufen[i][1], i)
		if is_equal_approx(float(stufen[i][0]), Defs.autosave):
			ao.select(i)
	ao.item_selected.connect(func(i):
		_store("spiel", "autosave", stufen[i][0])
		Defs.lade_anzeige())
	ar.add_child(ao)
	var sa := CheckBox.new()
	sa.text = "Loses Material neben der Figur von selbst aufsammeln"
	sa.tooltip_text = "Nur mit der Spitzhacke in der Hand. Was an Maschinen liegt, bleibt liegen. E halten geht weiterhin."
	sa.button_pressed = Defs.auto_sammeln
	sa.toggled.connect(func(on):
		_store("spiel", "auto_sammeln", on)
		Defs.lade_anzeige())
	_content.add_child(sa)
	var au := CheckBox.new()
	au.text = "Beim Start nach Updates suchen"
	au.button_pressed = bool(_cfg.get_value("update", "auto_check", true))
	au.toggled.connect(func(on): _store("update", "auto_check", on))
	_content.add_child(au)
	_big("Jetzt nach Updates suchen", func(): Updater.check(true))
	_tasten_liste()
	_back_button()


# ---------------------------------------------------------------- Tasten belegen

var _warte_taste := ""           # Aktion, die gerade auf eine neue Taste wartet
var _tasten_knoepfe := {}        # Aktion -> Button


func _tasten_liste() -> void:
	_label(_content, "Tasten  ·  auf eine Taste klicken, dann die neue drücken (Esc bricht ab). Liegt sie schon woanders, tauschen die beiden.", 14, Color(0.75, 0.75, 0.75))
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 4)
	_content.add_child(g)
	_tasten_knoepfe.clear()
	for t in Defs.TASTEN:
		var l := Label.new()
		l.text = t[1]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(l)
		var b := Button.new()
		b.custom_minimum_size.x = 120
		b.text = Defs.taste_text(t[0])
		var action: String = t[0]
		b.pressed.connect(func():
			_warte_taste = action
			_tasten_text()
			b.text = "Taste drücken …")
		g.add_child(b)
		_tasten_knoepfe[action] = b
	_small(_content, "Alle Tasten zurücksetzen", func():
		Defs.tasten_zuruecksetzen()
		_warte_taste = ""
		_tasten_text())


func _tasten_text() -> void:
	for a in _tasten_knoepfe:
		if is_instance_valid(_tasten_knoepfe[a]):
			_tasten_knoepfe[a].text = Defs.taste_text(a)


func _input(ev: InputEvent) -> void:
	if _warte_taste == "" or not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	get_viewport().set_input_as_handled()
	var k := ev as InputEventKey
	if k.physical_keycode != KEY_ESCAPE:
		var getauscht: String = Defs.setze_taste(_warte_taste, int(k.physical_keycode))
		if getauscht != "":
			for t in Defs.TASTEN:
				if t[0] == getauscht:
					_on_status("Getauscht: „%s“ liegt jetzt auf %s." % [t[1], Defs.taste_text(getauscht)])
	_warte_taste = ""
	_tasten_text()


# ---------------------------------------------------------------- Update-Hinweis (unten rechts)

func _build_update_box() -> void:
	_upd_box = PanelContainer.new()
	_upd_box.add_theme_stylebox_override("panel", Style.kasten("leiste"))
	_upd_box.material = Style.stoff("leiste")
	_upd_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_upd_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_upd_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_upd_box.position = Vector2(-30, -30)
	_upd_box.custom_minimum_size = Vector2(320, 0)
	var v := VBoxContainer.new()
	_upd_label = Label.new()
	_upd_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_upd_label.custom_minimum_size.x = 300
	v.add_child(_upd_label)
	_upd_bar = ProgressBar.new()
	_upd_bar.max_value = 1.0
	_upd_bar.custom_minimum_size.y = 10
	_upd_bar.show_percentage = false
	v.add_child(_upd_bar)
	_upd_buttons = HBoxContainer.new()
	v.add_child(_upd_buttons)
	_upd_box.add_child(v)
	add_child(_upd_box)


func _update_box() -> void:
	if _upd_box == null:
		return
	var st: int = Updater.state
	_upd_box.visible = st in [Updater.AVAILABLE, Updater.NEEDS_FULL, Updater.DOWNLOADING, Updater.READY, Updater.ERROR]
	_upd_bar.visible = st == Updater.DOWNLOADING
	_upd_bar.value = Updater.progress
	var t: String = Updater.message
	var notes := str(Updater.remote.get("notes", "")).strip_edges()
	if st in [Updater.AVAILABLE, Updater.NEEDS_FULL] and notes != "":
		t += "\n\n" + notes.substr(0, 400)
	_upd_label.text = t
	var sig := str(st)
	if _upd_buttons.get_meta("sig", "") == sig:
		return
	_upd_buttons.set_meta("sig", sig)
	for c in _upd_buttons.get_children():
		c.queue_free()
	match st:
		Updater.AVAILABLE:
			_small_btn("Installieren", func(): Updater.download())
			_small_btn("Später", func(): _upd_box.visible = false)
		Updater.NEEDS_FULL:
			_small_btn("Download-Seite öffnen", func(): OS.shell_open(Updater.release_page()))
			_small_btn("Später", func(): _upd_box.visible = false)
		Updater.READY:
			_small_btn("Jetzt neu starten", func(): Updater.restart())
		Updater.ERROR:
			_small_btn("Nochmal", func(): Updater.check(true))
			_small_btn("Schließen", func(): _upd_box.visible = false)


func _small_btn(text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	_upd_buttons.add_child(b)


# ---------------------------------------------------------------- Teile

func _heading(text: String, back: String) -> void:
	_back = back
	Style.titel(_label(_content, text, 26, Color.WHITE), 38)
	_content.add_child(HSeparator.new())


func _back_button() -> void:
	var to := _back
	var b := _big("Zurück", func():
		Net.leave()
		show_page(to))
	b.theme_type_variation = "Leise"


## Neue oder gespeicherte Welt wählen
func _world_picker() -> void:
	var saves: Array = GameScript.list_saves()
	if saves.is_empty():
		_use_save = false
	else:
		_tabs(["Neue Welt", "Gespeicherte Welt"], 1 if _use_save else 0, func(i):
			_use_save = i == 1
			show_page(_page))
	if _use_save:
		var l := Welten.alle()
		if not saves.has(_save):
			_save = str(l[0].name)
		var grp := ButtonGroup.new()
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.custom_minimum_size.y = minf(l.size() * 114.0, 320.0)
		_content.add_child(sc)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(v)
		for i in l:
			v.add_child(_weltkarte(i, grp))
	else:
		_edit(_content, "Weltname (optional)", _world_name, func(t): _world_name = t)
		_edit(_content, "Seed (leer = zufällig)", _seed_text, func(t): _seed_text = t)
		var g := CheckBox.new()
		g.text = "Gemütlich: nachts keine Tomaten, halbe Mengen"
		g.tooltip_text = "Für alle, die in Ruhe bauen wollen. Truhen werden trotzdem bewacht. Im Pausenmenü jederzeit umschaltbar."
		g.button_pressed = _gemuetlich
		g.toggled.connect(func(an): _gemuetlich = an)
		_content.add_child(g)


## Karte einer gespeicherten Welt: Vorschaubild, Name, Zeitalter, Tag und Spielzeit
func _weltkarte(i: Dictionary, grp: ButtonGroup) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = grp
	b.button_pressed = str(i.name) == _save
	b.custom_minimum_size.y = 108
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func(): _save = str(i.name))
	b.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.double_click and _page == "einzel":
			_save = str(i.name)
			_los("offline"))
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	row.add_theme_constant_override("separation", 14)
	b.add_child(row)
	var bild := TextureRect.new()
	var t := Welten.bild(str(i.name))
	bild.texture = t if t else load("res://grafik/laden_%d.webp" % Welten.look(i))
	bild.custom_minimum_size = Vector2(156, 88)
	bild.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bild.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bild.clip_contents = true
	row.add_child(bild)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 1)
	row.add_child(v)
	var n := Style.titel(_label(v, str(i.name), 24, Color.WHITE), 25, Color.WHITE)
	n.autowrap_mode = TextServer.AUTOWRAP_OFF
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_label(v, Welten.beschreibung(i), 14, Style.TEXT)
	var am := str(i.get("gespeichert", ""))
	if am.length() >= 16:
		_label(v, "zuletzt %s.%s.%s, %s Uhr" % [am.substr(8, 2), am.substr(5, 2), am.substr(0, 4), am.substr(11, 5)], 13, Color(Style.TEXT, 0.6))
	for c in b.find_children("*", "Control", true, false):
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


func _steam_state() -> void:
	var ok := Net.steam_available()
	_label(_content, Net.steam_message, 14, Color("#8fd47c") if ok else Color("#ffb36b"))
	if not ok:
		_big("Steam erneut prüfen", func():
			Net.init_steam()
			show_page(_page))


func _fill_friends() -> void:
	if _friends == null:
		return
	for c in _friends.get_children():
		c.queue_free()
	var n := 0
	for f in Net.steam_friends():
		if f.lobby == 0:
			continue
		n += 1
		var b := Button.new()
		b.text = "Bei %s mitspielen" % f.name
		b.pressed.connect(func(): Net.join_steam(f.lobby))
		_friends.add_child(b)
	if n == 0:
		_label(_friends, "Gerade hostet keiner deiner Steam-Freunde. Die Liste aktualisiert sich von selbst.", 14, Color(0.75, 0.75, 0.75))


func _invite_banner() -> void:
	var inv: Dictionary = Net.last_invite
	_label(_content, "%s lädt dich ein" % inv.name, 18, Color("#8fd47c")).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	_content.add_child(row)
	var yes := _small(row, "Annehmen", func(): Net.join_steam(inv.lobby))
	yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var no := _small(row, "Ablehnen", func():
		Net.last_invite = {}
		show_page(_page))
	no.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _label(parent: Control, text: String, size_px: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l


func _edit(parent: Control, ph: String, val: String, changed: Callable) -> LineEdit:
	var l := LineEdit.new()
	l.placeholder_text = ph
	l.text = val
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.text_changed.connect(changed)
	parent.add_child(l)
	return l


func _small(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _big(text: String, cb: Callable) -> Button:
	var b := _small(_content, text, cb)
	b.custom_minimum_size.y = 52
	b.add_theme_font_size_override("font_size", 24)
	b.add_theme_font_override("font", Style.schrift(1, true))
	return b


func _tabs(names: Array, current: int, cb: Callable) -> void:
	var row := HBoxContainer.new()
	_content.add_child(row)
	var grp := ButtonGroup.new()
	for i in names.size():
		var b := Button.new()
		b.text = names[i]
		b.toggle_mode = true
		b.button_group = grp
		b.button_pressed = i == current
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): cb.call(i))
		row.add_child(b)


# ---------------------------------------------------------------- Aktionen

func _on_status(msg: String) -> void:
	_status.text = msg


func _on_invited(_from: String, _lobby: int) -> void:
	show_page(_page)


func _store(section: String, key: String, val) -> void:
	_cfg.set_value(section, key, val)
	_cfg.save(Net.SETTINGS)


func _port() -> int:
	return int(_cfg.get_value("netz", "port", Net.DEFAULT_PORT))


func _upnp() -> bool:
	return bool(_cfg.get_value("netz", "upnp", true))


func _apply_fullscreen() -> void:
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if bool(_cfg.get_value("anzeige", "vollbild", Defs.pad.on_deck())) else DisplayServer.WINDOW_MODE_WINDOWED
	var now := DisplayServer.window_get_mode()
	if (now == DisplayServer.WINDOW_MODE_FULLSCREEN) != (want == DisplayServer.WINDOW_MODE_FULLSCREEN):
		DisplayServer.window_set_mode(want)


func _los(how: String) -> void:
	Net.session = {"mode": "offline", "seed": 0, "save": "", "name": Net.player_name(), "save_name": ""}
	if _use_save:
		Net.session.save = _save
	else:
		var s := _seed_text.strip_edges()
		if s != "":
			Net.session.seed = int(s) if s.is_valid_int() else absi(s.hash()) % 999999 + 1
		Net.session.gemuetlich = _gemuetlich
		Net.session.save_name = _world_name.strip_edges().validate_filename()
	match how:
		"offline":
			Net.start_offline()
		"enet":
			if Net.host_enet(_port(), _upnp()) != OK:
				_status.text = Net.last_error
		"steam":
			Net.host_steam()


func _join_ip(address: String) -> void:
	if address.strip_edges() == "":
		_status.text = "Bitte die IP-Adresse des Hosts eintragen."
		return
	Net.session = {"mode": "client", "seed": 0, "save": "", "name": Net.player_name(), "save_name": ""}
	if Net.join_enet(address) != OK:
		_status.text = Net.last_error


func _open_mods() -> void:
	DirAccess.make_dir_recursive_absolute("user://mods")
	OS.shell_open(ProjectSettings.globalize_path("user://mods"))
