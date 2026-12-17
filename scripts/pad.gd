extends CanvasLayer
## Gamepad und Steam Deck: Zielen mit dem rechten Stick und Bedienen aller Fenster ohne Maus.
## Hängt an Defs (Defs.pad) statt als eigener Autoload: Autoloads stehen in der project.godot der
## installierten Fassung, ein nachgeladenes Update könnte keinen neuen anmelden.
##
## host = Oberfläche der Szene (Menü oder HUD) mit pad_window() -> Control oder null, pad_back(),
## wahlweise pad_button(knopf) -> bool, pad_accept(control) -> bool, pad_first() -> Control.

const REPEAT_FIRST := 0.36
const REPEAT := 0.11

var active := false          # zuletzt kam die Eingabe vom Gamepad (für Hinweise)
var stick_aim := false       # gezielt wird mit dem Stick, nicht mit Maus oder Trackpad
var aim_at := Vector2(60, 0) # Ziel relativ zur Hand der Figur (Pixel)
var host: Object = null
var cross := Vector2(-1, -1) # Fadenkreuz auf dem Bildschirm, negativ = aus
var _nav: Control = null
var _nav_pos := Vector2(-1, -1)
var _win: Control = null
var _hold := Vector2i.ZERO
var _hold_t := 0.0
var _tap := Vector2i.ZERO    # kurzer Druck aufs Steuerkreuz, der zwischen zwei Bildern liegen kann
var _mark: Panel
var _draw_node: Control


func _ready() -> void:
	layer = 90
	_mark = Panel.new()
	var st := StyleBoxFlat.new()
	st.draw_center = false
	st.border_color = Color("#ffd27a")
	st.set_border_width_all(3)
	st.set_corner_radius_all(7)
	_mark.add_theme_stylebox_override("panel", st)
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.visible = false
	add_child(_mark)
	_draw_node = Control.new()
	_draw_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw_node.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw_node.draw.connect(_draw_cross)
	add_child(_draw_node)
	if on_deck():
		active = true
		stick_aim = true


func on_deck() -> bool:
	return OS.get_environment("SteamDeck") == "1"


# ---------------------------------------------------------------- Abfragen

func stick(right: bool) -> Vector2:
	var best := Vector2.ZERO
	for d in Input.get_connected_joypads():
		var v := Vector2(Input.get_joy_axis(d, JOY_AXIS_RIGHT_X if right else JOY_AXIS_LEFT_X), Input.get_joy_axis(d, JOY_AXIS_RIGHT_Y if right else JOY_AXIS_LEFT_Y))
		if v.length() > best.length():
			best = v
	return best.limit_length(1.0) if best.length() > 0.22 else Vector2.ZERO


func trigger(right: bool) -> bool:
	for d in Input.get_connected_joypads():
		if Input.get_joy_axis(d, JOY_AXIS_TRIGGER_RIGHT if right else JOY_AXIS_TRIGGER_LEFT) > 0.4:
			return true
	return false


func _held(b: JoyButton) -> bool:
	for d in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(d, b):
			return true
	return false


## Offenes Fenster, das gerade mit dem Gamepad bedient wird
func window() -> Control:
	if not is_instance_valid(host):
		return null
	return host.pad_window()


## Figur und Werkzeug stehen still, solange ein Fenster mit dem Gamepad bedient wird
func blocks() -> bool:
	return active and window() != null


## precise = Baumodus: Das Ziel wandert. Sonst zeigt der Stick direkt die Richtung.
func move_aim(dt: float, precise: bool, reach: float, limit: Vector2) -> void:
	var v := stick(true)
	if v == Vector2.ZERO:
		return
	stick_aim = true
	if precise:
		aim_at += v * v.length() * 300.0 * dt
	else:
		aim_at = v.normalized() * reach * (0.35 + 0.65 * v.length())
	aim_at = aim_at.clamp(-limit, limit)


# ---------------------------------------------------------------- Eingaben

func _input(ev: InputEvent) -> void:
	if ev is InputEventKey or ev is InputEventMouseButton:
		active = false
		stick_aim = false
		return
	if ev is InputEventMouseMotion:
		if ev.relative.length() > 2.0:
			stick_aim = false        # Trackpad: Zielen mit dem Zeiger, Knöpfe bleiben beim Gamepad
		return
	if ev is InputEventJoypadMotion:
		if absf(ev.axis_value) > 0.5:
			active = true
		if window() != null:
			get_viewport().set_input_as_handled()
		return
	if not (ev is InputEventJoypadButton):
		return
	active = true
	if window() == null:
		return
	get_viewport().set_input_as_handled()
	if not ev.pressed:
		return
	var edit := get_viewport().gui_get_focus_owner()
	var taps := {JOY_BUTTON_DPAD_UP: Vector2i.UP, JOY_BUTTON_DPAD_DOWN: Vector2i.DOWN, JOY_BUTTON_DPAD_LEFT: Vector2i.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2i.RIGHT}
	if taps.has(ev.button_index):
		_tap = taps[ev.button_index]
		return
	match ev.button_index:
		JOY_BUTTON_A:
			_accept()
		JOY_BUTTON_B:
			if edit is LineEdit:
				edit.release_focus()
			else:
				host.pad_back()
		_:
			if host.has_method("pad_button"):
				host.pad_button(ev.button_index)


func _accept() -> void:
	if not is_instance_valid(_nav):
		return
	if host.has_method("pad_accept") and host.pad_accept(_nav):
		return
	if _nav is LineEdit:
		_nav.grab_focus()
		_nav.caret_column = _nav.text.length()
		# Bildschirmtastatur von Steam, falls vorhanden (sonst Steam + X)
		var r := _nav.get_global_rect()
		if Net._steam != null and Net._steam.has_method("showFloatingGamepadTextInput"):
			Net._steam.call("showFloatingGamepadTextInput", 0, int(r.position.x), int(r.position.y), int(r.size.x), int(r.size.y))
	elif _nav is BaseButton and not _nav.disabled:
		if _nav is OptionButton:
			_nav.grab_focus()
			_nav.show_popup()
			return
		if _nav.toggle_mode:
			_nav.button_pressed = not _nav.button_pressed
		_nav.pressed.emit()


## Neue Seite: Auswahl wieder auf den ersten Eintrag
func reset() -> void:
	_tap = Vector2i.ZERO
	_set_nav(null)
	_nav_pos = Vector2(-1, -1)


# ---------------------------------------------------------------- Fenster bedienen

func _process(dt: float) -> void:
	var w := window()
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if active and (stick_aim or w != null) else Input.MOUSE_MODE_VISIBLE
	if w != null:
		cross = Vector2(-1, -1)
	_draw_node.queue_redraw()
	if w != _win:
		_win = w
		reset()
	if w == null or not active or _popup_open():
		_mark.visible = false
		return
	var list: Array = []
	_collect(w, list)
	if list.is_empty():
		_mark.visible = false
		return
	if not is_instance_valid(_nav) or not list.has(_nav):
		_set_nav(_fallback(list))
	var dir := _nav_dir()
	if _tap != Vector2i.ZERO:
		_step(_tap, list)
		_hold = _tap
		_hold_t = REPEAT_FIRST
		_tap = Vector2i.ZERO
	elif dir != _hold:
		_hold = dir
		_hold_t = REPEAT_FIRST
		if dir != Vector2i.ZERO:
			_step(dir, list)
	elif dir != Vector2i.ZERO:
		_hold_t -= dt
		if _hold_t <= 0.0:
			_hold_t = REPEAT
			_step(dir, list)
	if not is_instance_valid(_nav):
		return
	var r := _nav.get_global_rect().grow(4)
	_mark.visible = true
	_mark.position = r.position
	_mark.size = r.size
	_mark.modulate.a = 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.006)
	_nav_pos = r.get_center()


func _popup_open() -> bool:
	return is_instance_valid(_nav) and _nav is OptionButton and _nav.get_popup().visible


func _nav_dir() -> Vector2i:
	var s := stick(false)
	if _held(JOY_BUTTON_DPAD_UP) or s.y < -0.6:
		return Vector2i.UP
	if _held(JOY_BUTTON_DPAD_DOWN) or s.y > 0.6:
		return Vector2i.DOWN
	if _held(JOY_BUTTON_DPAD_LEFT) or s.x < -0.6:
		return Vector2i.LEFT
	if _held(JOY_BUTTON_DPAD_RIGHT) or s.x > 0.6:
		return Vector2i.RIGHT
	return Vector2i.ZERO


func _collect(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Control and not c.visible:
			continue
		if c is BaseButton or c is LineEdit or c is Slider or c is SpinBox:
			out.append(c)
		else:
			_collect(c, out)


func _fallback(list: Array) -> Control:
	if _nav_pos.x >= 0.0:
		# Liste wurde neu aufgebaut: beim nächstgelegenen Eintrag bleiben
		var best: Control = list[0]
		for c in list:
			if c.get_global_rect().get_center().distance_to(_nav_pos) < best.get_global_rect().get_center().distance_to(_nav_pos):
				best = c
		return best
	var first = host.pad_first() if host.has_method("pad_first") else null
	return first if first != null and list.has(first) else list[0]


func _step(dir: Vector2i, list: Array) -> void:
	if _nav is Range and dir.x != 0:
		var by := maxf(_nav.step, 5.0 if _nav.max_value - _nav.min_value > 100.0 else 1.0)
		_nav.value += dir.x * by
		return
	var from := _nav.get_global_rect()
	var best: Control = null
	var bd := INF
	for c in list:
		if c == _nav:
			continue
		var r: Rect2 = c.get_global_rect()
		var v := r.get_center() - from.get_center()
		var along := v.x * dir.x + v.y * dir.y
		if along < 4.0:
			continue
		# quer: 0, wenn sich die Kästen überlappen, sonst der Abstand der Kanten
		var across: float
		if dir.x != 0:
			across = maxf(0.0, maxf(r.position.y - from.end.y, from.position.y - r.end.y) + 1.0)
		else:
			across = maxf(0.0, maxf(r.position.x - from.end.x, from.position.x - r.end.x) + 1.0)
		var skew := absf(v.y if dir.x != 0 else v.x)
		var d := along + across * 4.0 + skew * 0.2
		if d < bd:
			bd = d
			best = c
	if best != null:
		_set_nav(best)


func _set_nav(c: Control) -> void:
	if is_instance_valid(_nav) and _nav != c:
		if _nav is LineEdit:
			_nav.release_focus()
		_nav.mouse_exited.emit()
	_nav = c
	if c == null:
		return
	c.mouse_entered.emit()       # Fenster zeigen dazu dieselbe Beschreibung wie bei der Maus
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			p.ensure_control_visible(c)
		p = p.get_parent()


func _draw_cross() -> void:
	if not active or not stick_aim or cross.x < 0.0:
		return
	for q in [[Color(0, 0, 0, 0.7), 4.0], [Color("#befffa"), 2.0]]:
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			_draw_node.draw_line(cross + d * 5.0, cross + d * 12.0, q[0], q[1])
	_draw_node.draw_circle(cross, 2.0, Color("#befffa"))
