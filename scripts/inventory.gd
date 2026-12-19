extends PanelContainer
## Inventarfenster (Tab) und die frei belegbare Leiste unten.
## Plätze enthalten: Maschinen-Key, "w:<Waffe>", "mat:<Material>", "s:<Fähigkeit>" oder eine Aktion ("*hacke", "*bearbeiten").
## Die Leiste hat neun Reiter mit je neun Plätzen (Strg+1–9, ^ blättert).
## Die Belegung ist je Welt und Spieler lokal gespeichert, sie braucht also kein Netzwerk.

const Style := preload("res://scripts/style.gd")
const SLOTS := 9
const SEITEN := 9
const FILE := "user://leiste.cfg"
const ACTIONS := {
	"*hacke": ["Spitzhacke", "0 / Esc", "", "Abbauen."],
	"*raster": ["Bauraster", "L", "raster", "Blendet ein Raster ein. Solange es an ist, rastet beim Bauen alles ein, und die Anzeigen machen Platz."],
	"*bearbeiten": ["Bearbeiten", "X", "ausschneiden", "Menü zum Ausschneiden, Kopieren, Einfügen und Abreißen."],
}

var game: Node2D
var hud: CanvasLayer
var bar: HBoxContainer          # Leiste unten, liegt im HUD
var bar_hint: Label
var reiter: HBoxContainer       # Reiter der Leiste, liegt darüber
var seiten: Array = []          # je Reiter neun Plätze
var seite := 0
var slots: Array = []           # Plätze des gewählten Reiters (zeigt in seiten)
var sel := 0                    # markierter Platz (LB/RB, zuletzt benutzte Taste)
var _loaded := false
var _frei_stand := 0             # Prüfwert der freigeschalteten Maschinen beim letzten Mal
var _marked := ""               # angeklickt, wartet auf einen Platz
var _hover := ""                # unter der Maus
var _bar_sig := ""
var _sig := ""
var _cells := {}                # Eintrag -> Button im Fenster
var _counts: Array = []         # [Label, Material-ID]
var _bar_counts: Array = []
var _title: Label
var _mat_grid: GridContainer
var _mat_empty: Label
var _build_grids := {}           # Gruppe -> Raster
var _suche: LineEdit
var _weapon_grid: GridContainer
var _skill_grid: GridContainer
var _action_grid: GridContainer
var _info: Label


var _catcher: Control            # fängt Einträge ab, die aus dem Fenster in die Welt gezogen werden


func _ready() -> void:
	for n in SEITEN:
		var s: Array = []
		s.resize(SLOTS)
		s.fill("")
		seiten.append(s)
	slots = seiten[0]
	_catcher = Control.new()
	_catcher.name = "Ablegen"
	_catcher.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_catcher.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_catcher.set_drag_forwarding(Callable(),
		func(_p, data): return data is Dictionary and data.has("potatry_item"),
		func(_p, data): _drop_out(data))
	_add_catcher.call_deferred()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_theme_stylebox_override("panel", Style.panel(0.95))
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_top = -52          # Platz für die Leiste darunter
	offset_bottom = -52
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
	_title = Label.new()
	Style.titel(_title, 30)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	for d in [["Schließen (Tab)", toggle]]:
		var b := Button.new()
		b.text = d[0]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(d[1])
		head.add_child(b)
	v.add_child(head)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	v.add_child(cols)
	var left := VBoxContainer.new()
	cols.add_child(left)
	_mat_grid = _section(left, "Material", 6)
	_mat_grid.custom_minimum_size = Vector2(6 * 54 - 4, 0)
	_mat_empty = Label.new()
	_mat_empty.text = "Noch nichts gesammelt."
	left.add_child(_mat_empty)
	_weapon_grid = _section(left, "Waffen", 6)
	_skill_grid = _section(left, "Fähigkeiten (C)", 6)
	_action_grid = _section(left, "Werkzeuge", 6)
	cols.add_child(VSeparator.new())
	var right := VBoxContainer.new()
	cols.add_child(right)
	_suche = LineEdit.new()
	_suche.placeholder_text = "Suchen: Maschine oder Material"
	_suche.focus_mode = Control.FOCUS_CLICK
	_suche.clear_button_enabled = true
	_suche.text_changed.connect(func(_t): refresh())
	_suche.text_submitted.connect(func(_t): _suche.release_focus())
	_suche.gui_input.connect(func(ev):
		if ev is InputEventKey and ev.pressed and ev.physical_keycode in [KEY_ESCAPE, KEY_TAB]:
			_suche.release_focus()
			_suche.accept_event())
	right.add_child(_suche)
	# zwei Spalten, sonst wird das Fenster höher als der Bildschirm
	var spalten: Array = [VBoxContainer.new(), VBoxContainer.new()]
	var beide := HBoxContainer.new()
	beide.add_theme_constant_override("separation", 18)
	right.add_child(beide)
	for sp in spalten:
		beide.add_child(sp)
	for g in _gruppen():
		_build_grids[g] = _section(spalten[0 if g in ["Fördern", "Verarbeiten", "Abbau"] else 1], g, 5)
	v.add_child(HSeparator.new())
	_info = Label.new()
	_info.custom_minimum_size = Vector2(720, 76)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.add_theme_font_size_override("font_size", 13)
	v.add_child(_info)


func _gruppen() -> Array:
	var out: Array = []
	for k in Defs.machine_order:      # alle, auch die fremder Regelwerke: Welches gilt, steht hier noch nicht fest
		var g := str(Defs.machines[k].get("gruppe", "Weitere"))
		if Defs.machines[k].get("buildable", true) and not out.has(g):
			out.append(g)
	return out


func _passt(e: String) -> bool:
	var such := _suche.text.strip_edges().to_lower()
	var name_ := Defs.mat_name(Defs.mid(e.substr(4))) if e.begins_with("mat:") else _text(e)
	return such == "" or name_.to_lower().contains(such)


func _section(parent: Control, text: String, columns: int) -> GridContainer:
	var l := Label.new()
	l.text = text
	Style.akzent(l)
	parent.add_child(l)
	var g := GridContainer.new()
	g.columns = columns
	g.set_meta("titel", l)
	g.add_theme_constant_override("h_separation", 4)
	g.add_theme_constant_override("v_separation", 4)
	parent.add_child(g)
	return g


func toggle() -> void:
	if not visible and game.braucht_arme():
		return
	var on := not visible
	hud.close_windows()
	visible = on
	_suche.release_focus()
	_suche.text = ""
	_marked = ""
	_hover = ""
	_sig = ""
	_bar_sig = ""
	if not on and Defs.pad.active:
		use_sel()              # gerade Belegtes liegt sofort in der Hand
	refresh()


# ---------------------------------------------------------------- Eingaben

## Vor der Oberfläche, weil Tab sonst nur den Fokus zwischen Knöpfen weiterschiebt
func _input(ev: InputEvent) -> void:
	if not game.initialized or hud.is_paused():
		return
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	var k := ev as InputEventKey
	if k.ctrl_pressed or k.alt_pressed or k.meta_pressed:
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if ev.is_action("inventar") and not visible and hud.buch_offen():
		hud.close_windows()          # Tab schlägt das Buch auch von einer anderen Seite aus zu
		get_viewport().set_input_as_handled()
	elif ev.is_action("inventar") or visible and k.physical_keycode == KEY_ESCAPE:
		toggle()
		get_viewport().set_input_as_handled()
	elif visible and k.physical_keycode >= KEY_1 and k.physical_keycode < KEY_1 + SLOTS:
		var e := _hover if _hover != "" else _marked
		if e == "":
			hud.toast("Erst etwas anklicken oder die Maus darüber halten.", 2.0)
		else:
			sel = k.physical_keycode - KEY_1
			assign(sel, e)
		get_viewport().set_input_as_handled()


## Platz n benutzen (Taste 1–9 oder Klick in die Leiste)
func use_slot(n: int) -> void:
	if n < 0 or n >= SLOTS:
		return
	sel = n
	if slots[n] == "":
		hud.toast("Platz %d ist leer. Tab öffnet das Inventar." % (n + 1), 2.0)
		return
	use(slots[n])


func use(e: String) -> void:
	if e.begins_with("w:"):
		game.use_weapon(e.substr(2))
	elif e.begins_with("s:"):
		game.held.wirke_lokal(e.substr(2))
	elif e.begins_with("mat:"):
		var id := Defs.mid(e.substr(4))
		if int(game.my_inv.get(id, 0)) <= 0:
			hud.toast("Du hast kein Material „%s“." % Defs.mat_name(id), 2.0)
		elif game.held.ist_trank(id):
			game._send("req_trinke", [id])
		else:
			game.spray_mat = id
			if Defs.pad.active:
				game.set_tool("")
				game.pour_mode = true
			hud.toast("%s gewählt · %s halten = ausschütten" % [Defs.mat_name(id), "RT" if Defs.pad.active else "G"], 2.0)
	elif e == "*hacke":
		game.set_tool("")
	elif e == "*raster":
		game.raster.schalte()
	elif e == "*bearbeiten":
		if not (Defs.pad.active and game.is_edit_tool(game.tool)):
			game.toggle_edit()
	else:
		game.set_tool(e)
	_bar_sig = ""


# ---------------------------------------------------------------- Gamepad

## LB/RB: Markierung verschieben. Bei offenem Baumenü nur markieren, sonst den Platz gleich benutzen.
func move_sel(d: int) -> void:
	if sel + d < 0 or sel + d >= SLOTS:
		_blaettern(d, visible)         # über den Rand hinaus: nächster Reiter
	sel = posmod(sel + d, SLOTS)
	if not visible:
		use_sel()
	_bar_sig = ""
	refresh()


func zeige_seite(n: int) -> void:
	seite = clampi(n, 0, SEITEN - 1)
	slots = seiten[seite]
	_bar_sig = ""
	refresh()


## ^ blättert durch die belegten Reiter
func naechste_seite(d: int) -> void:
	if not _blaettern(d, visible):
		hud.toast("Nur dieser Reiter ist belegt. Strg+1–9 öffnet einen anderen.", 2.5)


func _blaettern(d: int, auch_leere: bool) -> bool:
	for k in range(1, SEITEN):
		var n := posmod(seite + d * k, SEITEN)
		if auch_leere or not _leer(n):
			zeige_seite(n)
			return true
	return false


func _leer(n: int) -> bool:
	return seiten[n].all(func(e): return e == "")


## Noch gar nichts belegt, auf keinem Reiter?
func leer() -> bool:
	return range(SEITEN).all(_leer)


func use_sel() -> void:
	if slots[sel] == "":
		game.set_tool("")
	else:
		use(slots[sel])


func first() -> Control:
	for g in _build_grids.values():
		if g.get_child_count() > 0:
			return g.get_child(0)
	return null


## A im Baumenü: Eintrag ersetzt, was auf dem markierten Platz liegt
func pad_accept(c: Control) -> bool:
	for e in _cells:
		if _cells[e] == c:
			if _usable(e):
				assign(sel, e)
				hud.toast("%s liegt auf Platz %d." % [_text(e).get_slice("\n", 0), sel + 1], 1.5)
			else:
				hud.toast("Noch gesperrt.", 1.5)
			return true
	return false


# ---------------------------------------------------------------- Belegung

## Legt einen Eintrag auf Platz n. Lag er schon woanders, zieht er um; from >= 0 tauscht zwei Plätze.
func assign(n: int, e: String, from: int = -1) -> void:
	if from >= 0:
		slots[from] = slots[n]
	else:
		var old := slots.find(e)
		if old >= 0:
			slots[old] = ""
	slots[n] = e
	_marked = ""
	_changed()


func clear_slot(n: int) -> void:
	slots[n] = ""
	_changed()


func _changed() -> void:
	_bar_sig = ""
	_save()
	refresh.call_deferred()


func _section_key() -> String:
	return ("%s|%d|%s" % [game.save_name, game.seed_value, game.local.pname]).md5_text()


func _load() -> void:
	_loaded = true
	var c := ConfigFile.new()
	c.load(FILE)
	var saved: Array = c.get_value("leiste", _section_key(), [])
	for i in mini(SLOTS * SEITEN, saved.size()):      # bis 0.11 waren es nur neun Plätze, sie landen auf Reiter 1
		seiten[i / SLOTS][i % SLOTS] = str(saved[i]) if _valid(str(saved[i])) else ""


func _save() -> void:
	var c := ConfigFile.new()
	c.load(FILE)
	var alle: Array = []
	for s in seiten:
		alle.append_array(s)
	c.set_value("leiste", _section_key(), alle)
	c.save(FILE)


## Gibt es den Eintrag noch? (Mods können wegfallen)
func _valid(e: String) -> bool:
	if e.begins_with("w:"):
		return Defs.weapons.has(e.substr(2))
	if e.begins_with("s:"):
		return not game.held.skill_def(e.substr(2)).is_empty()
	if e.begins_with("mat:"):
		return Defs.mid(e.substr(4)) > 0
	return ACTIONS.has(e) or Defs.machines.has(e)


## Neu freigeschaltete Bauteile landen von selbst auf dem ersten freien Platz. Was man wieder herunternimmt, bleibt unten.
## Gemerkt wird je Welt und Spieler, welche schon bekannt sind.
func _neue_teile() -> void:
	if not game.evo.arme() or game.unlocked.hash() == _frei_stand:
		return
	_frei_stand = game.unlocked.hash()
	var c := ConfigFile.new()
	c.load(FILE)
	var alle: Array = game.build_list().filter(func(k): return game.unlocked.has(k))
	# Welten von früher: Was schon frei war, gilt als bekannt, damit die eigene Belegung bleibt
	var bekannt: Array = c.get_value("bekannt", _section_key(), [] if game.quests.schaltet() else alle)
	var neu: Array = alle.filter(func(k): return not bekannt.has(k))
	c.set_value("bekannt", _section_key(), bekannt + neu)
	c.save(FILE)
	for k in neu:
		if seiten.any(func(s): return s.has(k)):
			continue
		for s in seiten:
			var n: int = s.find("")
			if n >= 0:
				s[n] = k
				break
	if neu.is_empty():
		return
	_bar_sig = ""
	_save()
	if neu.size() <= 4:
		hud.toast_danach("Neu zum Bauen: %s" % ", ".join(neu.map(func(k): return str(Defs.machines[k].name))))


# ---------------------------------------------------------------- Einträge beschreiben

func _icon(e: String) -> Texture2D:
	if e.begins_with("w:"):
		return Icons.weapon(e.substr(2))
	if e.begins_with("s:"):
		return Icons.skill(e.substr(2))
	if e.begins_with("mat:"):
		return Icons.mat(Defs.mid(e.substr(4)))
	if e == "*hacke":
		return Icons.tool(game.my_pick)
	if ACTIONS.has(e):
		return Icons.ui(ACTIONS[e][2])
	return Icons.machine(e)


## Woher ein Material kommt, wozu man es braucht und was die eigene Fabrik damit macht
func _mat_text(id: int) -> String:
	var her: Array = []
	var hin: Array = []
	for r in Defs.recipes:
		var wo: String = Defs.machines[r.machine].name
		if r.out.has(id):
			her.append("%s (aus %s)" % [wo, Defs.ids_text(r.in)])
		if r.in.has(id):
			for k in r.out:
				hin.append(Defs.mat_name(k))
	if id == Defs.mid("holz") and game.antrieb.neu():
		her.append("Fäller (aus Bäumen)")
	for k in game.build_list():
		if Defs.grundkosten(k).has(id):
			hin.append(str(Defs.machines[k].name))
	var s := "%s · mit G ausschütten" % Defs.mat_name(id)
	if not her.is_empty():
		s += "\nEntsteht im: " + ", ".join(her)
	if not hin.is_empty():
		s += "\nGebraucht für: " + ", ".join(hin)
	var b: Array = game.fabrik.bilanz.get(id, [])
	if not b.is_empty():
		s += "\nDeine Fabrik: +%d und −%d pro Minute" % [roundi(b[0]), roundi(b[1])]
	return s


func _text(e: String) -> String:
	if e.begins_with("w:"):
		var w: Dictionary = Defs.weapons[e.substr(2)]
		return "%s\n%s" % [game.held.waffen_name(e.substr(2)), w.get("desc", "")]
	if e.begins_with("s:"):
		var sd: Dictionary = game.held.skill_def(e.substr(2))
		var st := "%s (Rang %d)\n%s" % [sd.get("name", ""), game.held.mein_rang(e.substr(2)), sd.get("text", "")]
		if str(sd.get("typ", "")) == "aktiv":
			st += "\n%d Mana · %s s Abklingzeit" % [int(sd.get("mana", 0)), String.num(float(sd.get("abkling", 0)), 1).trim_suffix(".0")]
		return st
	if e.begins_with("mat:") and game.held.ist_trank(Defs.mid(e.substr(4))):
		var tid := Defs.mid(e.substr(4))
		return "%s · Klick oder Taste: trinken\n%s" % [Defs.mat_name(tid), Defs.materials[tid].get("info", "")]
	if e.begins_with("mat:"):
		return _mat_text(Defs.mid(e.substr(4)))
	if e == "*hacke":
		var t: Dictionary = Defs.tools[game.my_pick]
		return "%s (0 / Esc)\n%s" % [t.name, t.get("desc", "")]
	if ACTIONS.has(e):
		return "%s (%s)\n%s" % [ACTIONS[e][0], ACTIONS[e][1], ACTIONS[e][3]]
	var d: Dictionary = Defs.machines[e]
	var s := "%s\n%s\nKosten: %s" % [d.name, d.get("desc", ""), Defs.cost_text(e)]
	if str(d.get("line", "")) != "":
		s += " je %d Zellen" % int(d.get("cost_cells", 1))
	var l: String = game.fabrik.leistung(e)
	if l != "":
		s += " · " + l
	if not game.unlocked.has(e):
		var quest := str(game.quests.gesperrt_von().get(e, ""))
		s += "\n(noch gesperrt%s)" % (", kommt mit der Quest „%s“" % Defs.quests[quest].name if quest != "" else "")
	return s


## Materialien auf der Leiste (bleiben beim Einräumen in der Tasche)
func leisten_material() -> Array:
	var out: Array = []
	for s in seiten:
		for e in s:
			if str(e).begins_with("mat:"):
				out.append(Defs.mid(str(e).substr(4)))
	return out


func _usable(e: String) -> bool:
	if e.begins_with("w:"):
		return game.my_weapons.has(e.substr(2))
	if e.begins_with("s:"):
		return game.held.mein_bereit(e.substr(2))
	if e.begins_with("mat:"):
		return int(game.my_inv.get(Defs.mid(e.substr(4)), 0)) > 0
	return ACTIONS.has(e) or game.unlocked.has(e)


func _active(e: String) -> bool:
	if e == "":
		return false
	if e.begins_with("w:"):
		return game.tool == "*waffe" and game.weapon == e.substr(2)
	if e.begins_with("s:"):
		return false
	if e.begins_with("mat:"):
		return game.spray_mat == Defs.mid(e.substr(4))
	if e == "*hacke":
		return game.tool == ""
	if e == "*raster":
		return game.raster.an
	if e == "*bearbeiten":
		return game.is_edit_tool(game.tool)
	return game.tool == e


# ---------------------------------------------------------------- Anzeige

## Läuft mit dem HUD-Takt. Knöpfe werden nur neu gebaut, wenn sich ihre Auswahl ändert,
## damit Klicken und Ziehen nicht unterbrochen wird; Mengen ändern sich an Ort und Stelle.
func refresh() -> void:
	if not game.initialized or game.local == null:
		return
	if not _loaded:
		_load()
	_neue_teile()
	_update_bar()
	if visible:
		_update_window()


func _update_bar() -> void:
	var dran: String = game.quests.schritt_maschine()
	var sig := "%s|%s|%s|%s|%s|%d|%s|%d|%s" % [dran, hud.schlank, str(slots), visible, game.my_pick, sel, Defs.pad.active, seite, range(SEITEN).map(_leer)]
	for e in slots:
		sig += "|%s%s" % [_active(e), e == "" or _usable(e)]
	if sig != _bar_sig:
		_bar_sig = sig
		_bar_counts.clear()
		_update_reiter(dran)
		for c in bar.get_children():
			bar.remove_child(c)
			c.queue_free()
		if Defs.pad.active:
			bar.add_child(_shoulder("LB"))
		for i in SLOTS:
			bar.add_child(_slot_button(i, dran))
		if Defs.pad.active:
			bar.add_child(_shoulder("RB"))
	_update_counts(_bar_counts)
	reiter.visible = not hud.schlank
	bar_hint.visible = not hud.schlank and (visible or slots.all(func(e): return e == ""))
	if Defs.pad.active:
		bar_hint.text = "LB/RB Platz wählen · A belegen · X leeren · B schließen" if visible else "Dieser Reiter ist leer – Y öffnet das Baumenü zum Belegen"
		return
	bar_hint.text = "Auf einen Platz ziehen oder anklicken und 1–9 drücken · Rechtsklick leert einen Platz" if visible else "Dieser Reiter ist leer – Tab öffnet das Inventar zum Belegen"


func _update_reiter(dran: String) -> void:
	for c in reiter.get_children():
		reiter.remove_child(c)
		c.queue_free()
	for n in SEITEN:
		var b := Button.new()
		b.text = str(n + 1)
		b.toggle_mode = true
		b.button_pressed = n == seite
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(34, 0)
		b.add_theme_font_size_override("font_size", 12)
		for st in ["normal", "hover", "pressed"]:
			var on: bool = st == "pressed"
			b.add_theme_stylebox_override(st, Style.box(Color(Style.MANA, 0.85) if on else Color(Style.STONE, 0.9 if st == "hover" else 0.6), Style.STONE, 0, 5, 1))
		if dran != "" and n != seite and seiten[n].has(dran) and not slots.has(dran):
			b.add_theme_color_override("font_color", Style.GOLD)       # hier liegt, was der nächste Schritt braucht
			b.add_theme_stylebox_override("normal", Style.box(Color(Style.STONE, 0.9), Style.GOLD, 2, 5, 1))
		if _leer(n) and n != seite:
			b.modulate = Color(1, 1, 1, 0.5)
		b.tooltip_text = "Reiter %d%s (Strg+%d)\n^ blättert durch die belegten Reiter" % [n + 1, " – leer" if _leer(n) else "", n + 1]
		b.pressed.connect(func(): zeige_seite(n))
		b.set_drag_forwarding(Callable(),
			func(_p, data): return data is Dictionary and data.has("potatry_item"),
			func(_p, data): _auf_reiter(n, data))
		reiter.add_child(b)


## Auf einen Reiter gezogen: erster freier Platz dort
func _auf_reiter(n: int, data: Dictionary) -> void:
	var e: String = data.potatry_item
	if n == seite and int(data.get("from", -1)) >= 0 or seiten[n].has(e):
		return
	var frei: int = seiten[n].find("")
	if frei < 0:
		hud.toast("Reiter %d ist voll." % (n + 1), 2.0)
		return
	seiten[n][frei] = e
	if int(data.get("from", -1)) >= 0:
		slots[int(data.from)] = ""
	_changed()


func _slot_button(i: int, dran: String) -> Button:
	var e: String = slots[i]
	var tip := "Platz %d – leer\nTab: Inventar öffnen und belegen" % (i + 1)
	if e != "":
		tip = _text(e)
	var b: Button = hud._hot_button(str(i + 1), _icon(e) if e != "" else null, tip, _active(e), func(): _slot_clicked(i))
	if hud.schlank:
		b.custom_minimum_size = Vector2(32, 32)
		b.add_theme_constant_override("icon_max_width", 24)
	if e.begins_with("mat:"):
		_bar_counts.append([_count_label(b), Defs.mid(e.substr(4))])
	if i == sel:
		var mark := Panel.new()
		var st := Style.box(Color.TRANSPARENT, Style.GOLD, 2, 5, 0)
		st.draw_center = false
		mark.add_theme_stylebox_override("panel", st)
		mark.set_anchors_preset(Control.PRESET_FULL_RECT)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(mark)
	if e != "" and e == dran and not _active(e):
		# verlangt der nächste Schritt: pulsiert
		var schein := Panel.new()
		schein.add_theme_stylebox_override("panel", Style.box(Color(Style.GOLD, 0.35), Style.GOLD, 2, 6, 0))
		schein.set_anchors_preset(Control.PRESET_FULL_RECT)
		schein.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(schein)
		var tw := schein.create_tween().set_loops()
		tw.tween_property(schein, "modulate:a", 0.15, 0.6)
		tw.tween_property(schein, "modulate:a", 1.0, 0.6)
	if e != "" and not _usable(e):
		b.add_theme_color_override("icon_normal_color", Color(1, 1, 1, 0.35))
	b.gui_input.connect(func(ev: InputEvent):
		if visible and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT and slots[i] != "":
			clear_slot(i))
	b.set_drag_forwarding(
		func(_p): return _drag(slots[i], i, b) if visible and slots[i] != "" else null,
		func(_p, data): return data is Dictionary and data.has("potatry_item"),
		func(_p, data): assign(i, data.potatry_item, data.from))
	return b


func _shoulder(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_FILL
	Style.akzent(l)
	return l


func _slot_clicked(i: int) -> void:
	sel = i
	_bar_sig = ""          # Knopfzustand danach wieder richtig setzen
	if visible:
		if _marked != "":
			assign(i, _marked)
	elif slots[i] == "":
		toggle()
	else:
		use_slot(i)


func _add_catcher() -> void:
	get_parent().add_child(_catcher)
	get_parent().move_child(_catcher, 0)      # unter allen anderen Fenstern und der Leiste


## Nur während des Ziehens fängt die Fläche die Maus, sonst bleibt die Welt bedienbar
func _notification(what: int) -> void:
	if not _catcher:
		return
	if what == NOTIFICATION_DRAG_BEGIN:
		_catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	elif what == NOTIFICATION_DRAG_END:
		_catcher.mouse_filter = Control.MOUSE_FILTER_IGNORE


## Aus dem Fenster in die Welt gezogen: Material ablegen (Umschalt = nur 100). Aus der Leiste gezogen: Platz leeren.
func _drop_out(data: Dictionary) -> void:
	var e: String = data.potatry_item
	if int(data.get("from", -1)) >= 0:
		clear_slot(int(data.from))
		return
	if not e.begins_with("mat:"):
		return
	var id := Defs.mid(e.substr(4))
	var have := int(game.my_inv.get(id, 0))
	if have <= 0:
		return
	var n := mini(have, 100) if Input.is_key_pressed(KEY_SHIFT) else mini(have, 2000)
	game._send("req_drop", [id, n, game.get_global_mouse_position()])


func _drag(e: String, from: int, b: Button) -> Dictionary:
	var t := TextureRect.new()
	t.texture = _icon(e)
	t.custom_minimum_size = Vector2(36, 36)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	b.set_drag_preview(t)
	return {"potatry_item": e, "from": from}


func _update_window() -> void:
	var mats: Array = []
	for id in Defs.item_ids():
		if int(game.my_inv.get(id, 0)) > 0:
			mats.append("mat:" + Defs.mat_key(id))
	mats = mats.filter(_passt)
	var skills: Array = game.held.mein.get("raenge", {}).keys().filter(func(k): return str(game.held.skill_def(k).get("typ", "")) == "aktiv").map(func(k): return "s:" + str(k))
	var sig := _suche.text + "%s|%s|%s|%s|%s|%s" % [mats, game.unlocked.keys(), game.my_weapons, game.my_pick, skills, game.held.mein_frei()]
	if sig != _sig:
		_sig = sig
		_cells.clear()
		_counts.clear()
		_hover = ""
		_fill(_mat_grid, mats)
		_mat_empty.visible = mats.is_empty()
		for g in _build_grids:
			var l: Array = game.build_list().filter(func(k): return str(Defs.machines[k].get("gruppe", "Weitere")) == g and _passt(k) and (game.unlocked.has(k) or _suche.text.strip_edges() != ""))
			_fill(_build_grids[g], l)
			_build_grids[g].visible = not l.is_empty()
			_build_grids[g].get_meta("titel").visible = not l.is_empty()
		_fill(_weapon_grid, game.my_weapons.map(func(w): return "w:" + str(w)))
		_fill(_skill_grid, skills)
		_skill_grid.visible = not skills.is_empty()
		_skill_grid.get_meta("titel").visible = not skills.is_empty()
		_fill(_action_grid, ACTIONS.keys())
		if _marked != "" and not _cells.has(_marked):
			_marked = ""
	_update_counts(_counts)
	_title.text = "Inventar   %d / %d" % [game._inv_total(game.my_inv), game.inv_cap()]
	_update_marks()


func _fill(grid: GridContainer, entries: Array) -> void:
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	for e in entries:
		grid.add_child(_cell(e))


func _cell(e: String) -> Button:
	var b: Button = hud._hot_button("", _icon(e), "", false, func():
		_marked = "" if _marked == e else e
		_update_marks())
	b.custom_minimum_size = Vector2(50, 50)
	b.mouse_entered.connect(func(): _hover = e; _update_marks())
	b.mouse_exited.connect(func():
		if _hover == e:
			_hover = ""
			_update_marks())
	if _usable(e) or e.begins_with("s:"):
		b.set_drag_forwarding(func(_p): return _drag(e, -1, b), func(_p, _d): return false, func(_p, _d): pass)
	else:
		b.disabled = true
		b.modulate = Color(1, 1, 1, 0.4)
	if e.begins_with("mat:"):
		_counts.append([_count_label(b), Defs.mid(e.substr(4))])
	_cells[e] = b
	return b


func _update_marks() -> void:
	for e in _cells:
		_cells[e].set_pressed_no_signal(e == _marked)
	var shown := _hover if _hover != "" else _marked
	if shown != "":
		_info.text = _text(shown)
	else:
		_info.text = "LB/RB wählt den Platz, A legt den markierten Eintrag dorthin und ersetzt, was da liegt." if Defs.pad.active else "Leiste belegen: etwas nach unten auf einen Platz ziehen, oder anklicken und 1–9 drücken.\nMaterial in die Welt ziehen = ablegen (bis 2000, mit Umschalt 100). Rechtsklick leert einen Platz." + ("\nWeitere Bauteile kommen mit den Quests." if game.quests.schaltet() else "")


func _count_label(b: Button) -> Label:
	var l := Label.new()
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.offset_right = -3
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)
	return l


func _update_counts(list: Array) -> void:
	for c in list:
		c[0].text = str(int(game.my_inv.get(c[1], 0)))
