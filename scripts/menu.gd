extends Control
## Hauptmenü: Einzelspieler, Hosten (IP/UPnP oder Steam), Beitreten, Laden, Mods.

const SETTINGS := "user://settings.cfg"
const GameScript := preload("res://scripts/game.gd")

var _name: LineEdit
var _seed: LineEdit
var _wname: LineEdit
var _saves: OptionButton
var _addr: LineEdit
var _port: SpinBox
var _upnp: CheckBox
var _status: Label
var _cfg := ConfigFile.new()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		# Kommandozeile: -- --host  bzw.  -- --join=IP:PORT  (z. B. für Tests oder einen Dauer-Host)
		if a == "--host" or a.begins_with("--join="):
			Net.session = {"mode": "offline", "seed": 4242, "save": "", "name": "CLI%d" % (randi() % 1000), "save_name": "cli"}
			if a == "--host":
				Net.host_enet.call_deferred(Net.DEFAULT_PORT, false)
			else:
				Net.join_enet.call_deferred(a.substr(7))
			return
	if "--smoke" in OS.get_cmdline_user_args():
		# Schnellstart für den Rauchtest (tools/smoke.sh)
		Net.session = {"mode": "offline", "seed": 4242, "save": "", "name": "Smoke", "save_name": "smoke"}
		Net.start_offline.call_deferred()
		return
	_cfg.load(SETTINGS)
	var bg := ColorRect.new()
	bg.color = Color("#1b2130")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var deco := _Deco.new()
	deco.set_anchors_preset(Control.PRESET_FULL_RECT)
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(deco)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.custom_minimum_size = Vector2(560, 0)
	center.add_child(v)

	var title := Label.new()
	title.text = "POTATRY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color("#e7b862"))
	title.add_theme_color_override("font_outline_color", Color("#3a2410"))
	title.add_theme_constant_override("outline_size", 12)
	v.add_child(title)
	var sub := Label.new()
	sub.text = "Kartoffel-Fabrik im Fallsand · v%s" % Defs.VERSION
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
	v.add_child(sub)

	_name = _line(v, "Dein Name", _cfg.get_value("spieler", "name", _default_name()))

	# Neue Welt
	var nw := _section(v, "Neue Welt")
	var hb := HBoxContainer.new()
	_wname = LineEdit.new()
	_wname.placeholder_text = "Weltname (optional)"
	_wname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(_wname)
	_seed = LineEdit.new()
	_seed.placeholder_text = "Seed (leer = zufällig)"
	_seed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(_seed)
	nw.add_child(hb)
	var nb := HBoxContainer.new()
	nb.add_child(_btn("Allein spielen", func(): _start(false, "offline")))
	nb.add_child(_btn("Hosten (IP)", func(): _start(false, "enet")))
	var st := _btn("Hosten (Steam)", func(): _start(false, "steam"))
	st.disabled = not Net.steam_available()
	nb.add_child(st)
	nw.add_child(nb)

	# Laden
	var lw := _section(v, "Gespeicherte Welt")
	_saves = OptionButton.new()
	for s in GameScript.list_saves():
		_saves.add_item(s)
	if _saves.item_count == 0:
		_saves.add_item("(noch keine)")
		_saves.disabled = true
	lw.add_child(_saves)
	var lb := HBoxContainer.new()
	lb.add_child(_btn("Allein laden", func(): _start(true, "offline")))
	lb.add_child(_btn("Laden + hosten (IP)", func(): _start(true, "enet")))
	var st2 := _btn("Laden + hosten (Steam)", func(): _start(true, "steam"))
	st2.disabled = not Net.steam_available()
	lb.add_child(st2)
	lw.add_child(lb)

	# Beitreten
	var jw := _section(v, "Beitreten")
	var jb := HBoxContainer.new()
	_addr = LineEdit.new()
	_addr.text = _cfg.get_value("netz", "adresse", "127.0.0.1:%d" % Net.DEFAULT_PORT)
	_addr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	jb.add_child(_addr)
	jb.add_child(_btn("Beitreten", _join))
	jw.add_child(jb)
	var steam_hint := Label.new()
	steam_hint.text = "Steam: Einladung im Steam-Overlay annehmen – du wirst automatisch verbunden." if Net.steam_available() else "Steam: nicht aktiv (GodotSteam fehlt oder Steam läuft nicht) – IP/P2P geht immer."
	steam_hint.add_theme_font_size_override("font_size", 12)
	steam_hint.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	jw.add_child(steam_hint)

	# Netz-Optionen
	var ob := HBoxContainer.new()
	var pl := Label.new()
	pl.text = "Port:"
	ob.add_child(pl)
	_port = SpinBox.new()
	_port.min_value = 1024
	_port.max_value = 65535
	_port.value = int(_cfg.get_value("netz", "port", Net.DEFAULT_PORT))
	ob.add_child(_port)
	_upnp = CheckBox.new()
	_upnp.text = "Port per UPnP freigeben"
	_upnp.button_pressed = bool(_cfg.get_value("netz", "upnp", true))
	ob.add_child(_upnp)
	v.add_child(ob)

	# Mods
	var mb := HBoxContainer.new()
	var ml := Label.new()
	var names: Array = []
	for m in Defs.mods:
		names.append(m.name)
	ml.text = "Mods: %s" % (", ".join(names) if not names.is_empty() else "keine")
	ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ml.clip_text = true
	mb.add_child(ml)
	mb.add_child(_btn("Mod-Ordner öffnen", _open_mods))
	v.add_child(mb)

	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", Color("#ffb36b"))
	_status.text = Net.last_error
	v.add_child(_status)
	v.add_child(_btn("Beenden", func(): get_tree().quit()))
	Net.status.connect(_on_status)


func _on_status(msg: String) -> void:
	_status.text = msg


func _default_name() -> String:
	var s := Net.steam_name()
	return s if s != "" else "Knolle%d" % (randi() % 900 + 100)


func _line(parent: Control, ph: String, val: String) -> LineEdit:
	var l := LineEdit.new()
	l.placeholder_text = ph
	l.text = val
	l.max_length = 20
	parent.add_child(l)
	return l


func _section(parent: Control, title: String) -> VBoxContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0, 0, 0, 0.3)
	s.set_corner_radius_all(6)
	s.set_content_margin_all(10)
	p.add_theme_stylebox_override("panel", s)
	var v := VBoxContainer.new()
	var l := Label.new()
	l.text = title
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", Color("#e7b862"))
	v.add_child(l)
	p.add_child(v)
	parent.add_child(p)
	return v


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	return b


func _store() -> void:
	_cfg.set_value("spieler", "name", _name.text.strip_edges())
	_cfg.set_value("netz", "adresse", _addr.text.strip_edges())
	_cfg.set_value("netz", "port", int(_port.value))
	_cfg.set_value("netz", "upnp", _upnp.button_pressed)
	_cfg.save(SETTINGS)


func _player_name() -> String:
	var n := _name.text.strip_edges()
	return n if n != "" else _default_name()


func _start(from_save: bool, how: String) -> void:
	_store()
	Net.session = {"mode": "offline", "seed": 0, "save": "", "name": _player_name(), "save_name": ""}
	if from_save:
		if _saves.disabled:
			return
		Net.session.save = _saves.get_item_text(_saves.selected)
	else:
		var s := _seed.text.strip_edges()
		if s != "":
			Net.session.seed = int(s) if s.is_valid_int() else absi(s.hash()) % 999999 + 1
		var wn := _wname.text.strip_edges().validate_filename()
		Net.session.save_name = wn
	match how:
		"offline":
			Net.start_offline()
		"enet":
			if Net.host_enet(int(_port.value), _upnp.button_pressed) != OK:
				_status.text = Net.last_error
		"steam":
			Net.host_steam()


func _join() -> void:
	_store()
	Net.session = {"mode": "client", "seed": 0, "save": "", "name": _player_name(), "save_name": ""}
	if Net.join_enet(_addr.text) != OK:
		_status.text = Net.last_error


func _open_mods() -> void:
	DirAccess.make_dir_recursive_absolute("user://mods")
	OS.shell_open(ProjectSettings.globalize_path("user://mods"))


## Hintergrund: ein paar fallende Kartoffelkrümel
class _Deco extends Control:
	var t := 0.0
	func _process(dt: float) -> void:
		t += dt
		queue_redraw()
	func _draw() -> void:
		var sz := size
		for i in 60:
			var x := fmod(i * 97.3, sz.x)
			var y := fmod(i * 53.1 + t * (20.0 + (i % 7) * 6.0), sz.y + 20.0) - 10.0
			var c := Color("#c8964f") if i % 3 else Color("#d9c27a")
			c.a = 0.25
			draw_rect(Rect2(x, y, 4, 4), c)
