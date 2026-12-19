extends Control
## Hauptmenü mit Unterseiten: Einzelspieler, Mehrspieler (hosten / beitreten), Mods, Optionen.

const GameScript := preload("res://scripts/game.gd")

# Auswahl bleibt beim Blättern zwischen den Seiten erhalten
var _cfg := ConfigFile.new()
var _page := ""
var _back := ""                # Seite für Zurück/Esc ("" = keine)
var _use_save := false
var _world_name := ""
var _seed_text := ""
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
	var bg := ColorRect.new()
	theme = preload("res://scripts/style.gd").theme()
	bg.color = Color("#1b1b24")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var deco := _Deco.new()
	deco.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	deco.set_anchors_preset(Control.PRESET_FULL_RECT)
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(deco)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.custom_minimum_size = Vector2(460, 0)
	center.add_child(v)

	var title := _label(v, "POTATRY", 64, Color("#e7b862"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_outline_color", Color("#3a2410"))
	title.add_theme_constant_override("outline_size", 12)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 10)
	v.add_child(_content)
	_status = _label(v, Net.last_error, 15, Color("#ffb36b"))
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var ver := Label.new()
	ver.text = "v" + Defs.VERSION
	ver.position = Vector2(12, 8)
	ver.add_theme_color_override("font_color", Color(1, 1, 1, 0.4))
	add_child(ver)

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
	# Test: --menufoto=SEITE:PFAD speichert ein Bild der Menüseite und beendet
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--menufoto="):
			var spec := arg.substr(11)
			show_page(spec.get_slice(":", 0))
			for k in 40:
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


func _process(dt: float) -> void:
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
	if _page != "":
		_status.text = ""
	_page = p
	Defs.pad.reset()
	_friends = null
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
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
	_big("Einzelspieler", func(): show_page("einzel")).grab_focus()
	_big("Mehrspieler", func(): show_page("mehr"))
	var fk := Defs.figur(str(_cfg.get_value("spieler", "figur", "")))
	_big("Figur: %s" % Defs.charaktere.get(fk, {}).get("name", fk), func(): show_page("figur"))
	_big("Mods", func(): show_page("mods"))
	_big("Optionen", func(): show_page("optionen"))
	_big("Beenden", func(): get_tree().quit())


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
	_big("Spielen", func(): _start("offline"))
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
	_big("Hosten", func(): _start(_via)).disabled = not can
	_back_button()


func _page_join() -> void:
	_heading("Spiel beitreten", "mehr")
	_label(_content, "Über Steam", 18, Color("#e7b862"))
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
	_label(_content, "Über IP-Adresse", 18, Color("#e7b862"))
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
	var au := CheckBox.new()
	au.text = "Beim Start nach Updates suchen"
	au.button_pressed = bool(_cfg.get_value("update", "auto_check", true))
	au.toggled.connect(func(on): _store("update", "auto_check", on))
	_content.add_child(au)
	_big("Jetzt nach Updates suchen", func(): Updater.check(true))
	_back_button()


# ---------------------------------------------------------------- Update-Hinweis (unten rechts)

func _build_update_box() -> void:
	_upd_box = PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.08, 0.1, 0.14, 0.92)
	st.border_color = Color("#e7b862")
	st.set_border_width_all(1)
	st.set_corner_radius_all(6)
	st.set_content_margin_all(10)
	_upd_box.add_theme_stylebox_override("panel", st)
	_upd_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_upd_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_upd_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_upd_box.position = Vector2(-16, -16)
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
	_label(_content, text, 26, Color.WHITE).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _back_button() -> void:
	var to := _back
	var b := _big("Zurück", func():
		Net.leave()
		show_page(to))
	b.flat = true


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
		var ob := OptionButton.new()
		for s in saves:
			ob.add_item(s)
		ob.selected = maxi(0, saves.find(_save))
		_save = saves[ob.selected]
		ob.item_selected.connect(func(i): _save = saves[i])
		_content.add_child(ob)
	else:
		_edit(_content, "Weltname (optional)", _world_name, func(t): _world_name = t)
		_edit(_content, "Seed (leer = zufällig)", _seed_text, func(t): _seed_text = t)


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
	b.custom_minimum_size.y = 46
	b.add_theme_font_size_override("font_size", 20)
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
		b.add_theme_color_override("font_pressed_color", Color("#e7b862"))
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


func _start(how: String) -> void:
	Net.session = {"mode": "offline", "seed": 0, "save": "", "name": Net.player_name(), "save_name": ""}
	if _use_save:
		Net.session.save = _save
	else:
		var s := _seed_text.strip_edges()
		if s != "":
			Net.session.seed = int(s) if s.is_valid_int() else absi(s.hash()) % 999999 + 1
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


## Hintergrund: heller Himmel, Bauschwolken, sanfte Hügel und die schlafende Manaknolle
class _Deco extends Control:
	var t := 0.0
	const DEKO := preload("res://grafik/deko.png")
	const WorldGen := preload("res://scripts/worldgen.gd")
	var _kulisse: TextureRect
	func _ready() -> void:
		# kleine Welt aus lauter Himmel, damit der Hintergrund aussieht wie im Spiel
		var br := 1024
		var ho := 300
		var hinten := Image.create(br, ho, false, Image.FORMAT_RGB8)
		hinten.fill(Color8(0, 0, 255))
		var biom := Image.create(br, 2, false, Image.FORMAT_RGBA8)
		biom.fill(Color8(3, 3, 0))
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://grafik/hintergrund.gdshader")
		mat.set_shader_parameter("hinten", ImageTexture.create_from_image(hinten))
		mat.set_shader_parameter("biom", ImageTexture.create_from_image(biom))
		mat.set_shader_parameter("horizont", preload("res://grafik/welt_horizont.png"))
		mat.set_shader_parameter("w_berge", load("res://grafik/welt_berge.png"))
		mat.set_shader_parameter("tag", 0.2)
		_kulisse = TextureRect.new()
		_kulisse.texture = ImageTexture.create_from_image(hinten)
		_kulisse.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_kulisse.material = mat
		_kulisse.show_behind_parent = true
		_kulisse.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_kulisse)
	static func _boden(sz: Vector2, u: float) -> float:
		var rand := absf(u - 0.5) * 2.0
		return sz.y * (0.9 - 0.05 * rand * rand + 0.008 * sin(u * 19.0))
	func _process(dt: float) -> void:
		t += dt
		# 330 Spielpixel Höhe ausfüllen; die Kamera wandert langsam, dadurch ziehen Berge und Wälder verschieden schnell
		var k := size.y / 330.0
		var weg := 700.0 + 260.0 * sin(t * 0.02)
		_kulisse.size = Vector2(2048, 600) * k
		_kulisse.position = Vector2(size.x * 0.5 - weg * k, 0)
		_kulisse.material.set_shader_parameter("kamera", Vector2(weg, 165))
		queue_redraw()
	func _draw() -> void:
		var sz := size
		# Himmel, Berge und Wald zeichnet das Kind dahinter mit dem Hintergrund-Shader des Spiels; vorn steht ein Grashügel
		var grund := PackedVector2Array()
		for i in 81:
			var u := i / 80.0
			grund.append(Vector2(sz.x * u, _boden(sz, u)))
		for lage in [[0.0, Color("#3c7a34")], [5.0, Color("#6fb544")], [15.0, Color("#4b8a37")], [26.0, Color("#6b4731")], [40.0, Color("#5a3b2b")]]:
			var pts := PackedVector2Array()
			for p in grund:
				var z: float = lage[0] + (sin(p.x * 0.31) + sin(p.x * 0.083 + 2.0)) * (2.0 if lage[0] > 4.0 else 1.0)
				pts.append(p + Vector2(0, z - 4.0))
			pts.append(Vector2(sz.x, sz.y + 60.0)); pts.append(Vector2(0, sz.y + 60.0))
			draw_colored_polygon(pts, lage[1])
		for i in int(sz.x / 26.0):
			var x := (i + 0.5 * sin(i * 7.7)) * 26.0
			var feld: int = [0, 0, 1, 0, 2, 0, 3, 5, 0, 4][i * 7 % 10]
			var g := sz.y * (0.06 + 0.02 * sin(i * 3.1))
			draw_texture_rect_region(DEKO, Rect2(x - g * 0.5, _boden(sz, x / sz.x) - g * 0.9, g, g), Rect2(feld * 128, 0, 128, 128))
		var mt := Icons.art("bau_mutter_wach" if fmod(t, 5.0) > 0.14 else "bau_mutter_schlaf")
		if mt:
			# Mutterpotato schaut hinter dem Hügel hervor
			var mw := minf(sz.x * 0.4, sz.y * 0.75)
			var mh := mw * 48.0 / 68.0
			var mr := Rect2(sz.x * 0.5 - mw * 0.5, sz.y - mh * 0.62 + sin(t * 1.1) * 3.0, mw, mh)
			draw_texture_rect(mt, mr, false)
			var gl := Icons.art("bau_mutter_glanz")
			if gl:
				draw_texture_rect(gl, mr, false, Color(Color("#1fbecc").lerp(Color("#befffa"), 0.5 + 0.5 * sin(t * 1.6)), 0.35))
		else:
			var c := Vector2(sz.x * 0.5, sz.y * 1.12)
			var rx := sz.x * 0.34
			var ry := sz.y * 0.3
			for l in [[1.0, Color("#96683a")], [0.965, Color("#186888")], [0.94, Color("#b98a4c")]]:
				draw_set_transform(c, 0.0, Vector2(rx * l[0], ry * l[0]))
				draw_circle(Vector2.ZERO, 1.0, l[1])
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for i in 46:
			var x := fmod(i * 97.3 + sin(t * 0.4 + i) * 14.0, sz.x)
			var y := sz.y - fmod(i * 53.1 + t * (9.0 + (i % 7) * 4.0), sz.y + 20.0)
			draw_circle(Vector2(x, y), 2.0 + i % 3, Color("#ffffff" if i % 4 else "#ffe08a", 0.6 * y / sz.y))
		# die fünf Knollen stehen vorn und wippen
		var keys: Array = Defs.charakter_order
		var fx := [0.07, 0.18, 0.82, 0.93, 0.29]
		var fs := minf(sz.y * 0.2, 150.0)
		for k in mini(keys.size(), fx.size()):
			var d: Dictionary = Defs.charaktere[keys[k]]
			var tex := Icons.portrait(str(d.get("bild", keys[k])), "zu" if fmod(t + k * 0.9, 4.3) < 0.13 else "normal")
			if tex == null:
				continue
			var bob := absf(sin(t * 2.2 + k * 1.3)) * fs * 0.04
			var p := Vector2(sz.x * fx[k], sz.y - fs * 0.42 - bob)
			var flip := -1.0 if fx[k] > 0.5 else 1.0
			draw_set_transform(p, 0.0, Vector2(flip, 1))
			draw_texture_rect(tex, Rect2(-fs * 0.5, -fs * 0.6, fs, fs), false)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
