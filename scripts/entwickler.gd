extends PanelContainer
## Entwicklerfenster (F9, nur Host): springt in jede Ära und schaltet kostenloses Bauen.
## Ein Sprung stellt den Stand dieser Ära her: Stufe, Maschinen, Forschung, Waffen, Spitzhacke und Hauptquest.
## Gelände, Maschinen und Taschen bleiben. Vor dem ersten Sprung einer Welt wird sie einmal daneben gesichert.

const Style := preload("res://scripts/style.gd")
const ARME := 2
const SICHERUNG := "_vor_sprung"

var game: Node2D
var hud: CanvasLayer
var _liste: GridContainer
var _frei: CheckButton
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
	title.text = "Entwickler: Ära wählen"
	Style.titel(title, 30)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.text = "Schließen (F9)"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(toggle)
	head.add_child(close)
	v.add_child(head)
	_frei = CheckButton.new()
	_frei.text = "Kostenlos bauen (Abreißen gibt dann nichts zurück)"
	_frei.focus_mode = Control.FOCUS_NONE
	_frei.toggled.connect(func(an): setze_frei(an))
	v.add_child(_frei)
	# Stufen und Mana (scripts/held.gd) schnell testen
	var held_reihe := HBoxContainer.new()
	held_reihe.add_theme_constant_override("separation", 8)
	for d in [["+1000 Erfahrung", func(): game.held.gib_xp(1, 1000.0)], ["Mana erwecken", func(): game.held.teste_mana()], ["Je 3 Tränke", func(): game.held.teste_traenke()]]:
		var hb := Button.new()
		hb.text = d[0]
		hb.focus_mode = Control.FOCUS_NONE
		hb.pressed.connect(d[1])
		held_reihe.add_child(hb)
	v.add_child(held_reihe)
	_liste = GridContainer.new()
	_liste.columns = 2
	_liste.add_theme_constant_override("h_separation", 8)
	_liste.add_theme_constant_override("v_separation", 6)
	v.add_child(_liste)
	var l := Label.new()
	l.text = "Der Sprung setzt Stufe, Forschung, Waffen, Spitzhacke und Hauptquest auf diese Ära, auch rückwärts.\nVor dem ersten Sprung wird die Welt als „…%s“ gesichert." % SICHERUNG
	l.add_theme_font_size_override("font_size", 13)
	v.add_child(l)


func toggle() -> void:
	if not visible and not game.is_host:
		hud.toast("Das Entwicklerfenster hat nur der Host.", 2.5)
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
	if ev.is_action("entwickler") or visible and k.physical_keycode == KEY_ESCAPE:
		toggle()
		get_viewport().set_input_as_handled()


## Alle Ären dieser Welt: [Name, Stufe der Kartoffel, Stufe der Mutterpotato]
func aeren() -> Array:
	var out: Array = []
	if game.evo.regeln >= 2:
		for s in ARME:
			out.append([game.evo.stufe_name(s), s, 0])
	out.append(["Anfang", ARME, 0])
	for i in game.stufen():
		out.append(["Stufe %d: %s" % [i + 1, game.stufe_daten(i).get("name", "")], ARME, i + 1])
	return out


func refresh() -> void:
	if not visible:
		return
	var sig := "%s|%s" % [game.evo.stand(), game.tier]
	if sig == _sig:
		return
	_sig = sig
	_frei.set_pressed_no_signal(game.evo.frei)
	for c in _liste.get_children():
		_liste.remove_child(c)
		c.queue_free()
	for a in aeren():
		var hier: bool = game.tier == a[2] and (game.evo.regeln < 2 or game.evo.stufe == a[1])
		var b := Button.new()
		b.text = str(a[0]) + ("  (jetzt)" if hier else "")
		b.tooltip_text = _neu_text(int(a[2])) if int(a[1]) == ARME else ""
		b.custom_minimum_size = Vector2(290, 36)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func(): springe(a[1], a[2]))
		_liste.add_child(b)


func _neu_text(t: int) -> String:
	if t == 0:
		return ""
	var namen: Array = game.stufe_daten(t - 1).get("unlock", []).map(func(k): return str(Defs.machines.get(k, {}).get("name", k)))
	return "Neu: " + ", ".join(namen) if not namen.is_empty() else ""


# ---------------------------------------------------------------- Host

func setze_frei(an: bool) -> void:
	if not game.is_host:
		return
	game.evo.setze_frei(an)
	game._progress_dirty = true


## Genau den Stand einer Ära herstellen (evo = Stufe der Kartoffel, t = Stufe der Mutterpotato)
func springe(evo: int, t: int) -> void:
	if not game.is_host:
		return
	if not _sichere():
		hud.toast("Sicherung fehlgeschlagen, Sprung abgebrochen.")
		return
	if game.evo.regeln >= 2:
		game.evo.stufe = evo
		game.evo.futter = game.evo.need(evo)
	game.evo.setze_frei(true)
	game.tier = clampi(t, 0, game.stufen())
	game.fabrik.gefressen = {}
	# Ziele der alten Regeln zählen Lieferungen: sonst stiege die nächste Lieferung gleich wieder auf
	for i in range(game.tier, game.stufen()):
		if game.fabrik.appetit(i).is_empty():
			for k in Defs.tiers[i].get("goal", {}):
				game.delivered.erase(Defs.mid(k))
	game.tech_active = ""
	game.tech_prog = {}
	game.tech_done = {}
	for k in Defs.tech:
		if int(Defs.tech[k].get("tier", 0)) <= game.tier and evo == ARME:
			game.tech_done[k] = true
	var hacke := ""
	for k in game.tool_list():
		if hacke == "" or int(Defs.tools[k].level) <= game.tier:
			hacke = k
	var waffen: Array = Defs.weapon_order.filter(func(k): return int(Defs.weapons[k].get("tier", 0)) <= game.tier) if evo == ARME else Defs.start_weapons.duplicate()
	for n in game.inventories:
		game.picks[n] = hacke
		game.weapons_owned[n] = waffen.duplicate()
	for pid in game.peer_names:
		game._send_weapons(pid)
	if not game.weapon in waffen:
		game.weapon = ""
	game.quests.springe(game.tier)
	game.set_tool("")
	game._recompute_unlocks()
	game._progress_dirty = true
	_sig = ""
	refresh()
	for a in aeren():
		if a[1] == evo and a[2] == t:
			game._broadcast_toast("Entwickler: %s. Bauen ist kostenlos." % a[0])


## Welt einmal neben dem Spielstand sichern
func _sichere() -> bool:
	var pfad: String = game.SAVE_DIR + game.save_name
	var ziel: String = pfad + SICHERUNG + game.SAVE_EXT
	if game.save_name.ends_with(SICHERUNG) or FileAccess.file_exists(ziel):
		return true
	game.save_game(true)
	return DirAccess.copy_absolute(pfad + game.SAVE_EXT, ziel) == OK
