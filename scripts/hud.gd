extends CanvasLayer
## HUD: Inventar, Ziele der Mutterknolle, Bauleiste, Maschinen-Einstellungen, Pausenmenü.

var game: Node2D
var config_id := 0

var _inv_label: RichTextLabel
var _goal_label: RichTextLabel
var _hotbar: HBoxContainer
var _toast: Label
var _toast_t := 0.0
var _help: Label
var _cfg_panel: PanelContainer
var _cfg_box: VBoxContainer
var _cfg_live: RichTextLabel
var _pause: PanelContainer
var _pause_info: Label
var _invite_box: VBoxContainer
var _plist: Label
var _hot_sig := ""
var _clock: Label
var _hp_bar: ProgressBar
var _hp_label: Label
var _craft_panel: PanelContainer
var _craft_box: VBoxContainer
var _craft_sig := ""
var _refresh := 0.0
var _help_t := 45.0


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Inventar oben links
	var inv_panel := _panel(Vector2(10, 10))
	_inv_label = _rich(Vector2(230, 10))
	inv_panel.add_child(_inv_label)
	root.add_child(inv_panel)

	# Ziel oben rechts
	var goal_panel := _panel(Vector2(0, 10))
	goal_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	goal_panel.offset_left = -10
	goal_panel.offset_right = -10
	goal_panel.offset_top = 10
	goal_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_goal_label = _rich(Vector2(260, 10))
	goal_panel.add_child(_goal_label)
	root.add_child(goal_panel)

	# Bauleiste unten
	var hb_panel := PanelContainer.new()
	hb_panel.add_theme_stylebox_override("panel", _style(0.55))
	hb_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hb_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hb_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hb_panel.position.y = -10
	_hotbar = HBoxContainer.new()
	_hotbar.add_theme_constant_override("separation", 4)
	hb_panel.add_child(_hotbar)
	root.add_child(hb_panel)

	# Uhr + Leben oben Mitte
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top.position.y = 8
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	_clock = Label.new()
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock.add_theme_font_size_override("font_size", 16)
	_clock.add_theme_color_override("font_outline_color", Color.BLACK)
	_clock.add_theme_constant_override("outline_size", 5)
	top.add_child(_clock)
	var hp_box := Control.new()
	hp_box.custom_minimum_size = Vector2(220, 16)
	hp_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_bar = ProgressBar.new()
	_hp_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_bar.max_value = 100
	_hp_bar.show_percentage = false
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.55)
	bg.set_corner_radius_all(4)
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color("#d8463a")
	fg.set_corner_radius_all(4)
	_hp_bar.add_theme_stylebox_override("background", bg)
	_hp_bar.add_theme_stylebox_override("fill", fg)
	hp_box.add_child(_hp_bar)
	_hp_label = Label.new()
	_hp_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hp_label.add_theme_font_size_override("font_size", 11)
	_hp_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_hp_label.add_theme_constant_override("outline_size", 3)
	hp_box.add_child(_hp_label)
	top.add_child(hp_box)
	root.add_child(top)

	# Werkbank (C)
	_craft_panel = PanelContainer.new()
	_craft_panel.add_theme_stylebox_override("panel", _style(0.9))
	_craft_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_craft_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_craft_panel.position.x = 20
	_craft_panel.custom_minimum_size = Vector2(380, 0)
	_craft_panel.visible = false
	var cm := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		cm.add_theme_constant_override("margin_" + side, 10)
	_craft_box = VBoxContainer.new()
	_craft_box.add_theme_constant_override("separation", 6)
	cm.add_child(_craft_box)
	_craft_panel.add_child(cm)
	root.add_child(_craft_panel)

	# Meldungen
	_toast = Label.new()
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.position.y = 80
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 20)
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 6)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_toast)

	# Hilfe
	_help = Label.new()
	_help.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_help.position = Vector2(12, -100)
	_help.add_theme_font_size_override("font_size", 13)
	_help.add_theme_color_override("font_outline_color", Color.BLACK)
	_help.add_theme_constant_override("outline_size", 4)
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help.text = "A/D laufen · W/Leertaste springen + Düse\nLinks: saugen · Rechts: sprühen · Q / Shift+Rad: Material\n1–9 bauen (Shift = 10+) · Band/Mauer: klicken und ziehen · 0/Esc Sauger · R drehen · Rechtsklick/X abreißen\nF Waffe ziehen/wechseln · C Werkbank · H essen · E Maschine einstellen / im Bett schlafen\nRad zoomen · F5 speichern · Tab Spieler · F1 Hilfe"
	root.add_child(_help)

	# Spielerliste
	_plist = Label.new()
	_plist.set_anchors_preset(Control.PRESET_CENTER)
	_plist.add_theme_font_size_override("font_size", 16)
	_plist.add_theme_color_override("font_outline_color", Color.BLACK)
	_plist.add_theme_constant_override("outline_size", 5)
	_plist.visible = false
	root.add_child(_plist)

	# Maschinen-Einstellungen rechts
	_cfg_panel = PanelContainer.new()
	_cfg_panel.add_theme_stylebox_override("panel", _style(0.85))
	_cfg_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_cfg_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_cfg_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_cfg_panel.position.x = -20
	_cfg_panel.custom_minimum_size = Vector2(330, 0)
	_cfg_panel.visible = false
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 10)
	_cfg_box = VBoxContainer.new()
	m.add_child(_cfg_box)
	_cfg_panel.add_child(m)
	root.add_child(_cfg_panel)

	# Pausenmenü
	_pause = PanelContainer.new()
	_pause.add_theme_stylebox_override("panel", _style(0.92))
	_pause.set_anchors_preset(Control.PRESET_CENTER)
	_pause.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pause.grow_vertical = Control.GROW_DIRECTION_BOTH
	_pause.visible = false
	var pm := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pm.add_theme_constant_override("margin_" + side, 18)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	pv.custom_minimum_size = Vector2(380, 0)
	var pt := Label.new()
	pt.text = "Pause"
	pt.add_theme_font_size_override("font_size", 24)
	pv.add_child(pt)
	_pause_info = Label.new()
	_pause_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pv.add_child(_pause_info)
	pv.add_child(_button("Weiterspielen", func(): _pause.visible = false))
	var b_save := _button("Speichern (F5)", func(): game.save_game())
	b_save.name = "save"
	pv.add_child(b_save)
	_invite_box = VBoxContainer.new()
	_invite_box.visible = false
	pv.add_child(_invite_box)
	pv.add_child(_button("Zum Hauptmenü", func(): game.quit_to_menu()))
	pm.add_child(pv)
	_pause.add_child(pm)
	root.add_child(_pause)
	Net.invited.connect(_on_invited)


func _on_invited(from_name: String, _lobby: int) -> void:
	toast("%s lädt dich ein – annehmen im Hauptmenü oder im Steam-Chat." % from_name, 8.0)


func _style(alpha: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.08, 0.09, 0.12, alpha)
	s.border_color = Color(0.35, 0.3, 0.22, alpha)
	s.set_border_width_all(1)
	s.set_corner_radius_all(6)
	s.set_content_margin_all(8)
	return s


func _panel(pos: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(0.6))
	p.position = pos
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _rich(minsize: Vector2) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.custom_minimum_size = minsize
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_size_override("normal_font_size", 14)
	r.add_theme_font_size_override("bold_font_size", 15)
	return r


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	return b


func toast(msg: String, dur: float = 4.0) -> void:
	if _toast == null:
		await ready
	_toast.text = msg
	_toast_t = dur


func blocks_mouse() -> bool:
	if _pause.visible:
		return true
	if _craft_panel.visible and _craft_panel.get_global_rect().has_point(get_viewport().get_mouse_position()):
		return true
	var h := get_viewport().gui_get_hovered_control()
	return h != null and h.mouse_filter == Control.MOUSE_FILTER_STOP


# ---------------------------------------------------------------- Laufend

func _process(dt: float) -> void:
	if _toast_t > 0.0:
		_toast_t -= dt
		_toast.modulate.a = clampf(_toast_t, 0.0, 1.0)
	if _help_t > 0.0:
		_help_t -= dt
		if _help_t <= 0.0:
			_help.visible = false
	_plist.visible = Input.is_action_pressed("spielerliste")
	_refresh -= dt
	if _refresh > 0.0:
		return
	_refresh = 0.2
	if not game.initialized:
		return
	_update_inv()
	_update_goal()
	_update_hotbar()
	_update_top()
	if _craft_panel.visible:
		_update_craft()
	if _plist.visible:
		var names: Array = []
		for pid in game.players:
			names.append(game.players[pid].pname + ("  (Host)" if pid == 1 else ""))
		_plist.text = "Spieler (%d)\n%s" % [names.size(), "\n".join(names)]
	if _cfg_panel.visible:
		_update_cfg_live()
	if _pause.visible:
		_pause_info.text = Net.info if Net.info != "" else "Einzelspieler"


func _hex(id: int) -> String:
	return Defs.colors[id].to_html(false)


func _update_inv() -> void:
	var r := _inv_label
	r.clear()
	r.push_bold()
	r.add_text("Inventar")
	r.pop()
	r.newline()
	var total := 0
	for id in Defs.item_ids():
		var n := int(game.my_inv.get(id, 0))
		if n <= 0:
			continue
		total += n
		r.add_text("▶ " if id == game.spray_mat else "   ")
		r.add_image(Icons.mat(id), 18, 18)
		r.add_text(" %s  " % Defs.mat_name(id))
		r.push_bold()
		r.add_text(str(n))
		r.pop()
		r.newline()
	r.push_color(Color(0.6, 0.6, 0.6))
	r.add_text("%d / %d" % [total, game.INV_CAP])
	r.pop()
	if game.tool == "*waffe" and Defs.weapons.has(game.weapon):
		var w: Dictionary = Defs.weapons[game.weapon]
		r.newline()
		r.newline()
		r.add_image(Icons.weapon(game.weapon), 24, 24)
		r.push_bold()
		r.add_text(" " + str(w.name))
		r.pop()
		var ammo := Defs.mid(str(w.get("ammo", "")))
		if ammo >= 0:
			r.newline()
			r.add_text("Munition: ")
			r.add_image(Icons.mat(ammo), 16, 16)
			r.add_text(" %s %d" % [Defs.mat_name(ammo), int(game.my_inv.get(ammo, 0))])
		r.newline()
		r.push_color(Color(0.75, 0.75, 0.75))
		r.add_text("F = nächste Waffe · 0/Esc = Sauger")
		r.pop()
	elif game.tool != "":
		var d: Dictionary = Defs.machines[game.tool]
		r.newline()
		r.newline()
		r.add_image(Icons.machine(game.tool), 24, 24)
		r.push_bold()
		r.add_text(" Bauen: %s" % d.name)
		r.pop()
		r.newline()
		var g: Dictionary = game.machines.ghost
		r.push_color(Color(0.8, 0.8, 0.8))
		if g.has("plan"):
			var unit := "Länge" if str(d.behavior) == "band" else "Zellen"
			r.add_text("%s %d · Kosten: %s" % [unit, int(g.plan.len), Defs.ids_text(g.cost)])
			if not g.get("joints", []).is_empty():
				r.newline()
				r.push_color(Color("#8be07a"))
				r.add_text("rastet ein ✓ (läuft weiter wie das Band daneben)")
				r.pop()
			if str(g.get("why", "")) != "":
				r.newline()
				r.push_color(Color("#ff8a7a"))
				r.add_text(str(g.why))
				r.pop()
			r.newline()
			r.add_text("Klicken und ziehen = Linie" + (" · R dreht" if str(d.behavior) == "band" else ""))
		else:
			r.add_text(Defs.cost_text(game.tool))
		r.pop()
		if d.behavior == "werfer":
			r.newline()
			r.add_text("Winkel %d° (R / Strg+Rad)" % game.build_angle)


func _update_top() -> void:
	var night: bool = game.is_night()
	var icon := "☾" if night else "☀"
	var day_num: int = game.nights + (0 if game.day_t >= float(Defs.day.night_from) else 1)
	var t := "%s  %s  ·  Tag %d" % [icon, game.clock_text(), maxi(1, day_num)]
	if night:
		t += "  ·  Tomaten unterwegs!"
	elif game.can_sleep():
		t += "  ·  Bald wird es dunkel"
	_clock.text = t
	_clock.add_theme_color_override("font_color", Color("#c9d4ff") if night else Color("#fff3c4"))
	if game.local:
		_hp_bar.value = game.local.hp
		_hp_label.text = "%d / %d" % [int(ceil(game.local.hp)), int(game.MAX_HP)]


func _update_goal() -> void:
	var t := ""
	if game.tier < Defs.tiers.size():
		var tr: Dictionary = Defs.tiers[game.tier]
		t = "[b]Mutterknolle – Stufe %d: %s[/b]\n" % [game.tier + 1, tr.get("name", "")]
		var goal: Dictionary = tr.get("goal", {})
		for k in goal:
			var id := Defs.mid(k)
			var have := int(game.delivered.get(id, 0))
			var need := int(goal[k])
			var col := "#7fd16b" if have >= need else "#ffffff"
			t += "[color=#%s]■[/color] [color=%s]%s %d / %d[/color]\n" % [_hex(id), col, Defs.mat_name(id), mini(have, need), need]
		var un: Array = tr.get("unlock", [])
		if not un.is_empty():
			var names: Array = []
			for k in un:
				names.append(Defs.machines[k].name)
			t += "[color=#bbb]Schaltet frei: %s[/color]" % ", ".join(names)
	else:
		t = "[b]Die Mutterknolle blüht![/b]\nAlle Stufen geschafft."
	_goal_label.text = t


func _update_hotbar() -> void:
	var list: Array = game.build_list()
	var sig := "%s|%s|%s|%s" % [game.tool, str(game.unlocked.keys()), str(list), str(game.my_weapons)]
	if sig == _hot_sig:
		return
	_hot_sig = sig
	for c in _hotbar.get_children():
		c.queue_free()
	var b0 := _hot_button("0", Icons.mat(Defs.mid("erde")), "Sauger (0 / Esc)\nLinks saugen, rechts sprühen", game.tool == "", func(): game.set_tool(""))
	_hotbar.add_child(b0)
	var wk: String = game.weapon if game.weapon != "" else (game.my_weapons[0] if not game.my_weapons.is_empty() else "")
	if wk != "":
		var bw := _hot_button("F", Icons.weapon(wk), "Waffe ziehen (F)\nNochmal F = nächste Waffe · C = Werkbank", game.tool == "*waffe", func(): game._cycle_weapon())
		_hotbar.add_child(bw)
	_hotbar.add_child(VSeparator.new())
	for i in list.size():
		var k: String = list[i]
		var d: Dictionary = Defs.machines[k]
		var key := str(i + 1)
		var key_name := key if i < 9 else "Shift+%d" % (i - 8)
		var tip := "%s (%s)\n%s\nKosten: %s" % [d.name, key_name, d.get("desc", ""), Defs.cost_text(k)]
		if str(d.get("line", "")) != "":
			tip += " je %d Zellen" % int(d.get("cost_cells", 1))
		var b := _hot_button(key, Icons.machine(k), tip, game.tool == k, func(): game.set_tool(k))
		if not game.unlocked.has(k):
			b.disabled = true
			b.modulate = Color(1, 1, 1, 0.4)
			b.tooltip_text += "\n(noch gesperrt)"
		_hotbar.add_child(b)


## Bauleisten-Knopf: nur Icon, Taste klein in der Ecke, Name + Beschreibung als Tooltip
func _hot_button(key: String, icon: Texture2D, tip: String, on: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.icon = icon
	b.toggle_mode = true
	b.button_pressed = on
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.expand_icon = true
	b.custom_minimum_size = Vector2(48, 48)
	b.add_theme_constant_override("icon_max_width", 36)
	b.pressed.connect(cb)
	var l := Label.new()
	l.text = key
	l.position = Vector2(3, 0)
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)
	return b


# ---------------------------------------------------------------- Werkbank

func toggle_craft() -> void:
	_craft_panel.visible = not _craft_panel.visible
	_craft_sig = ""
	if _craft_panel.visible:
		_update_craft()


func _update_craft() -> void:
	var sig := "%s|%s|%s|%d" % [str(game.my_weapons), str(game.my_inv), game.tier, game.weapon.length()]
	if sig == _craft_sig:
		return
	_craft_sig = sig
	for c in _craft_box.get_children():
		c.queue_free()
	var title := Label.new()
	title.text = "Werkbank – Waffen (C)"
	title.add_theme_font_size_override("font_size", 20)
	_craft_box.add_child(title)
	for k in Defs.weapon_order:
		var w: Dictionary = Defs.weapons[k]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var ic := TextureRect.new()
		ic.texture = Icons.weapon(k)
		ic.custom_minimum_size = Vector2(32, 32)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		row.add_child(ic)
		var info := Label.new()
		var ammo := Defs.mid(str(w.get("ammo", "")))
		var line2 := "Schaden %s" % str(w.get("damage", 0))
		if int(w.get("pellets", 1)) > 1:
			line2 += " ×%d" % int(w.pellets)
		line2 += " · " + ("Nahkampf" if str(w.get("kind", "")) == "nah" else "Munition: %s" % Defs.mat_name(ammo))
		info.text = "%s\n%s\n%s" % [w.name, line2, w.get("desc", "")]
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.custom_minimum_size.x = 220
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_font_size_override("font_size", 12)
		row.add_child(info)
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		var cost := Defs.weapon_cost_ids(k)
		if game.my_weapons.has(k):
			b.text = "✓ hast du"
			b.disabled = true
		elif game.tier < int(w.get("tier", 0)):
			b.text = "ab Stufe %d" % (int(w.tier) + 1)
			b.disabled = true
		else:
			b.text = "Bauen"
			b.disabled = not game._has(game.my_inv, cost)
			b.pressed.connect(func(): game._send("req_craft", [k]))
		b.tooltip_text = "Kosten: %s" % Defs.ids_text(cost)
		row.add_child(b)
		_craft_box.add_child(row)
		var cl := Label.new()
		cl.text = "      Kosten: %s" % Defs.ids_text(cost)
		cl.add_theme_font_size_override("font_size", 11)
		cl.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
		_craft_box.add_child(cl)
	var hint := Label.new()
	hint.text = "Essen (H): Ofenkartoffel +25, Tomate +10 Leben."
	hint.add_theme_font_size_override("font_size", 12)
	_craft_box.add_child(hint)
	_craft_box.add_child(_button("Schließen (C)", toggle_craft))


# ---------------------------------------------------------------- Eingaben

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.physical_keycode == KEY_ESCAPE:
			if _craft_panel.visible:
				toggle_craft()
				get_viewport().set_input_as_handled()
			elif _cfg_panel.visible:
				close_config()
				get_viewport().set_input_as_handled()
			elif game.tool == "":
				_pause.visible = not _pause.visible
				if _pause.visible:
					_build_invites()
				var sv := _pause.find_child("save", true, false)
				if sv:
					sv.visible = game.is_host
				get_viewport().set_input_as_handled()
		elif ev.is_action("hilfe"):
			_help.visible = not _help.visible
			_help_t = 0.0


## Steam-Freunde direkt im Pausenmenü einladen (geht auch ohne Overlay)
func _build_invites() -> void:
	for c in _invite_box.get_children():
		c.queue_free()
	_invite_box.visible = Net.in_steam_lobby()
	if not _invite_box.visible:
		return
	_invite_box.add_child(_button("Lobby-Code kopieren", func():
		DisplayServer.clipboard_set(Net.lobby_code())
		toast("Code kopiert: %s" % Net.lobby_code())))
	var l := Label.new()
	l.text = "Steam-Freunde einladen:"
	_invite_box.add_child(l)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 170)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	_invite_box.add_child(sc)
	var friends := Net.steam_friends()
	if friends.is_empty():
		l.text = "Gerade ist kein Steam-Freund online."
		sc.visible = false
	for f in friends:
		var b := Button.new()
		b.text = f.name
		b.pressed.connect(func():
			if Net.invite_friend(f.id):
				b.text = "%s – eingeladen" % f.name
				b.disabled = true
			else:
				toast("Einladung an %s fehlgeschlagen." % f.name))
		list.add_child(b)


# ---------------------------------------------------------------- Maschinen-Einstellungen

func close_config() -> void:
	config_id = 0
	_cfg_panel.visible = false


func open_config(id: int) -> void:
	var m: Dictionary = game.machines.list.get(id, {})
	if m.is_empty():
		return
	config_id = id
	for c in _cfg_box.get_children():
		c.queue_free()
	var d: Dictionary = Defs.machines[m.type]
	var title := Label.new()
	title.text = d.name
	title.add_theme_font_size_override("font_size", 20)
	_cfg_box.add_child(title)
	var desc := Label.new()
	desc.text = d.get("desc", "")
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size.x = 310
	desc.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
	_cfg_box.add_child(desc)
	_cfg_box.add_child(HSeparator.new())
	var cfg: Dictionary = m.cfg.duplicate(true)
	match m.beh:
		"band":
			_cfg_box.add_child(_button("Richtung umdrehen (jetzt %s)" % ("→" if m.dir > 0 else "←"), func(): _send_cfg({}, -m.dir); _reopen()))
			var bl := Label.new()
			bl.text = "Länge %d Zellen · %d Teile drauf" % [int(m.w), m.im.size()]
			_cfg_box.add_child(bl)
		"bohrer":
			_cfg_box.add_child(_button("Ausgabe-Seite wechseln (jetzt %s)" % ("rechts" if m.dir > 0 else "links"), func(): _send_cfg({}, -m.dir); _reopen()))
		"trichter":
			_cfg_box.add_child(_row("Nur annehmen:", _filter_option(cfg.get("filter", ""), false, func(v): cfg.filter = v; _send_cfg(cfg, 0))))
			_cfg_box.add_child(_row("Abgabe alle … Ticks:", _spin(1, 30, int(cfg.get("interval", 2)), func(v): cfg.interval = int(v); _send_cfg(cfg, 0))))
		"verteiler":
			var mode := OptionButton.new()
			mode.add_item("Reihum (nach Gewicht)")
			mode.add_item("Überlauf (höchstes Gewicht zuerst)")
			mode.selected = 1 if cfg.get("mode", "reihum") == "ueberlauf" else 0
			mode.item_selected.connect(func(i): cfg.mode = "ueberlauf" if i == 1 else "reihum"; _send_cfg(cfg, 0))
			_cfg_box.add_child(_row("Modus:", mode))
			var hint := Label.new()
			hint.text = "Filter: Alles · ein Material · Rest (alles, was keinen eigenen Ausgang hat).\nGewicht 0 = Ausgang aus. Reihum 2:1 = doppelt so viel."
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			hint.custom_minimum_size.x = 310
			hint.add_theme_font_size_override("font_size", 12)
			hint.add_theme_color_override("font_color", Color(0.75, 0.75, 0.75))
			_cfg_box.add_child(hint)
			var outs: Array = cfg.get("outs", [["", 1], ["", 1], ["", 1]])
			cfg.outs = outs
			for o in 3:
				var hb := HBoxContainer.new()
				var l := Label.new()
				l.text = ["◀ Links", "▼ Unten", "▶ Rechts"][o]
				l.custom_minimum_size.x = 70
				hb.add_child(l)
				hb.add_child(_filter_option(outs[o][0], true, func(v): outs[o][0] = v; _send_cfg(cfg, 0)))
				hb.add_child(_spin(0, 9, int(outs[o][1]), func(v): outs[o][1] = int(v); _send_cfg(cfg, 0)))
				_cfg_box.add_child(hb)
		"werfer":
			var al := Label.new()
			al.text = "Winkel: %d°" % int(cfg.angle)
			_cfg_box.add_child(al)
			_cfg_box.add_child(_slider(0, 359, int(cfg.angle), func(v): cfg.angle = int(v); al.text = "Winkel: %d°" % int(v); _send_cfg(cfg, 0)))
			var quick := HBoxContainer.new()
			for a in [0, 30, 45, 60, 90, 120, 135, 150, 180]:
				var qb := _button("%d°" % a, func(): cfg.angle = a; _send_cfg(cfg, 0); _reopen())
				qb.add_theme_font_size_override("font_size", 11)
				quick.add_child(qb)
			_cfg_box.add_child(quick)
			var pl := Label.new()
			pl.text = "Kraft: %d" % int(cfg.power)
			_cfg_box.add_child(pl)
			_cfg_box.add_child(_slider(1, 24, int(cfg.power), func(v): cfg.power = int(v); pl.text = "Kraft: %d" % int(v); _send_cfg(cfg, 0)))
			_cfg_box.add_child(_row("Schuss alle … Ticks:", _spin(1, 30, int(cfg.get("interval", 3)), func(v): cfg.interval = int(v); _send_cfg(cfg, 0))))
			_cfg_box.add_child(_row("Streuung (0 = exakt):", _spin(0, 10, int(cfg.get("spread", 1)), func(v): cfg.spread = int(v); _send_cfg(cfg, 0))))
		"prozessor":
			var rl := Label.new()
			var lines: Array = []
			for r in Defs.recipes:
				if r.machine != m.type:
					continue
				var ins: Array = []
				for k in r.in:
					ins.append("%d %s" % [r.in[k], Defs.mat_name(k)])
				var outs2: Array = []
				for k in r.out:
					outs2.append("%d %s" % [r.out[k], Defs.mat_name(k)])
				lines.append("%s → %s" % [" + ".join(ins), " + ".join(outs2)])
			if d.has("fuel"):
				lines.append("Brennstoff: %s (reicht für %d Vorgänge)" % [Defs.mat_name(Defs.mid(d.fuel)), int(d.get("fuel_ops", 6))])
			rl.text = "\n".join(lines)
			_cfg_box.add_child(rl)
	_cfg_live = _rich(Vector2(310, 10))
	_cfg_box.add_child(_cfg_live)
	_cfg_box.add_child(_button("Schließen (Esc)", close_config))
	_cfg_panel.visible = true
	_update_cfg_live()


func _reopen() -> void:
	# kurz warten, bis die Änderung zurück ist
	await get_tree().create_timer(0.15).timeout
	if config_id != 0:
		open_config(config_id)


func _send_cfg(cfg: Dictionary, dir: int) -> void:
	game._send("req_config", [config_id, cfg, dir])


func _update_cfg_live() -> void:
	var m: Dictionary = game.machines.list.get(config_id, {})
	if m.is_empty():
		close_config()
		return
	var t := "[b]Inhalt[/b] (%d)\n" % int(m.n)
	for k in m.buf:
		t += "[color=#%s]■[/color] %s %d\n" % [_hex(k), Defs.mat_name(k), int(m.buf[k])]
	if not m.out.is_empty():
		t += "[b]Fertig[/b]\n"
		for k in m.out:
			t += "[color=#%s]■[/color] %s %d\n" % [_hex(k), Defs.mat_name(k), int(m.out[k])]
	if m.beh == "prozessor":
		t += "Arbeitet …" if int(m.prog) > 0 else "wartet auf Material"
		if Defs.machines[m.type].has("fuel"):
			t += " · Glut: %d" % int(m.fuel)
	if m.beh == "ziel":
		t = "Alles, was hineinfällt, zählt (oben rechts)."
	_cfg_live.text = t


func _row(label: String, c: Control) -> HBoxContainer:
	var hb := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 150
	hb.add_child(l)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(c)
	return hb


func _filter_option(current: String, with_rest: bool, cb: Callable) -> OptionButton:
	var ob := OptionButton.new()
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var keys: Array = [""]
	ob.add_item("Alles")
	if with_rest:
		ob.add_item("Rest")
		keys.append("*rest")
	for id in Defs.item_ids():
		ob.add_icon_item(Icons.mat(id), Defs.mat_name(id))
		keys.append(Defs.mat_key(id))
	ob.selected = maxi(0, keys.find(current))
	ob.item_selected.connect(func(i): cb.call(keys[i]))
	return ob


func _spin(lo: int, hi: int, v: int, cb: Callable) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.value = v
	s.value_changed.connect(cb)
	return s


func _slider(lo: int, hi: int, v: int, cb: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 1
	s.value = v
	s.custom_minimum_size.x = 300
	s.value_changed.connect(cb)
	return s
