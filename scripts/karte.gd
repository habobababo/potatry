extends PanelContainer
## Karte (M): die ganze Welt mit Biomen, Adern, Truhen, Maschinen und Mitspielern. Mausrad vergrößert, Ziehen verschiebt.
## Rechtsklick setzt einen Wegpunkt (auf einem Punkt: entfernt ihn), Linksklick auf einen Punkt verfolgt ihn.

const Style := preload("res://scripts/style.gd")
const WorldGen := preload("res://scripts/worldgen.gd")
const CELL := 2
const ZEILEN := 16            # so viele Bildzeilen je Frame, damit nichts ruckelt
const NAMEN := {"eis": "Eisberg", "bambus": "Bambuswald", "dschungel": "Dschungel", "wiese": "Wiese", "savanne": "Savanne", "wueste": "Wüste"}

var game: Node2D
var hud: CanvasLayer
var _feld: Control
var _info: Label
var _tex: ImageTexture
var _daten := PackedByteArray()
var _farbe := PackedByteArray()
var _himmel := PackedInt32Array()
var _zeile := -1
var _pause := 0.0
var _schritt := 3
var _bw := 0
var _bh := 0
var _zoom := 1.0
var _mitte := Vector2(0.5, 0.5)
var _suche := ""             # diese Adern hervorheben (aus dem Lexikon)
var _druck := Vector2(-1, -1)  # wo die linke Taste gedrückt wurde (Klick oder Ziehen?)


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
	title.text = "Karte"
	Style.titel(title, 30)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.text = "Schließen (M)"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(toggle)
	head.add_child(close)
	v.add_child(head)
	_feld = Control.new()
	_feld.custom_minimum_size = Vector2(1140, 300)          # neue, hohe Karten bekommen in toggle() mehr Platz
	_feld.clip_contents = true
	_feld.draw.connect(_zeichne)
	_feld.gui_input.connect(_bedienen)
	v.add_child(_feld)
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", 14)
	v.add_child(_info)


func toggle() -> void:
	if not visible and game.braucht_arme():
		return
	var on := not visible
	hud.close_windows()
	visible = on
	_suche = ""
	if on:
		var hoch: bool = game.world.H > 1000
		_feld.custom_minimum_size.y = 540 if hoch else 300
		# hohe Karten öffnen dort, wo man steht
		_zoom = 1.02 if hoch else 1.0
		_mitte = game.local.position / CELL / Vector2(game.world.W, game.world.H) if hoch and game.local else Vector2(0.5, 0.5)
		_zeile = 0
		_anfang()


## Karte öffnen und alle Adern eines Materials hervorheben, die Ader bei (Zellen) in der Mitte
func zeige_adern(key: String, bei: Vector2) -> void:
	if not visible:
		toggle()
	if not visible:
		return
	_suche = key
	_zoom = 2.0 if game.world.H < 1000 else 1.3
	_mitte = bei / Vector2(game.world.W, game.world.H)


## Zeigt die Karte diese Stelle (Zellen)? Schichten, für die die eigene Spitzhacke nicht reicht, bleiben verborgen.
func sichtbar(x: float, y: float) -> bool:
	if not game.schichten():
		return true
	for i in WorldGen.GRENZEN.size():
		if y > WorldGen.grenze(i, x) and game.hacke_level(game.my_pick) < Defs.level[Defs.mid(WorldGen.GRENZ_STOFF[i])]:
			return false
	return true


func _input(ev: InputEvent) -> void:
	if not game.initialized or hud.is_paused() or not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	var k := ev as InputEventKey
	if k.ctrl_pressed or k.alt_pressed or k.meta_pressed or get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if ev.is_action("karte") or visible and k.physical_keycode == KEY_ESCAPE:
		toggle()
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- Bild der Welt

func _anfang() -> void:
	var w: Node2D = game.world
	_schritt = maxi(1, ceili(w.W / 1024.0))
	_bw = w.W / _schritt
	_bh = w.H / _schritt
	if _daten.size() != _bw * _bh * 3:
		_daten = PackedByteArray()
		_daten.resize(_bw * _bh * 3)
	_farbe.resize(256 * 3)
	for i in 256:
		var c: Color = Defs.colors[i & 127] if i & 127 < Defs.materials.size() else Color.BLACK
		if (i & 127) == Defs.MACH:
			c = Color("#ffc84a")
		c = c.darkened(0.12)
		_farbe[i * 3] = c.r8
		_farbe[i * 3 + 1] = c.g8
		_farbe[i * 3 + 2] = c.b8
	_himmel.resize(_bw)
	for x in _bw:
		_himmel[x] = WorldGen.surface_at(x * _schritt, game.map_version)


func _process(dt: float) -> void:
	if not visible or not game.initialized:
		return
	if _zeile < 0:
		_pause -= dt
		if _pause <= 0.0:
			_zeile = 0
	else:
		var w: Node2D = game.world
		var cells: PackedByteArray = w.cells
		for n in ZEILEN:
			if _zeile >= _bh:
				break
			var reihe: int = _zeile * _schritt * w.W
			var o := _zeile * _bw * 3
			var y := _zeile * _schritt
			for x in _bw:
				var c := cells[reihe + x * _schritt]
				if c == 0:
					var oben := y < _himmel[x]
					_daten[o] = (30 if w.leicht else 156) if oben else 52
					_daten[o + 1] = (26 if w.leicht else 196) if oben else 44
					_daten[o + 2] = (58 if w.leicht else 240) if oben else 84
				else:
					_daten[o] = _farbe[c * 3]
					_daten[o + 1] = _farbe[c * 3 + 1]
					_daten[o + 2] = _farbe[c * 3 + 2]
				o += 3
			_zeile += 1
		if _zeile >= _bh:
			_zeile = -1
			_pause = 3.0
			var img := Image.create_from_data(_bw, _bh, false, Image.FORMAT_RGB8, _daten)
			if _tex == null or _tex.get_size() != Vector2(_bw, _bh):
				_tex = ImageTexture.create_from_image(img)
			else:
				_tex.update(img)
	_feld.queue_redraw()


# ---------------------------------------------------------------- Ansicht

## Ausschnitt der Welt (Zellen), den das Feld zeigt
func _ausschnitt() -> Rect2:
	var w: Node2D = game.world
	var feld := _feld.size
	var mass := maxf(feld.x / w.W, feld.y / w.H) if _zoom > 1.01 else minf(feld.x / w.W, feld.y / w.H)
	var sicht := feld / (mass * maxf(1.0, _zoom))
	var p := _mitte * Vector2(w.W, w.H) - sicht * 0.5
	for a in 2:
		var ganz := float(w.W if a == 0 else w.H)
		p[a] = (ganz - sicht[a]) * 0.5 if sicht[a] >= ganz else clampf(p[a], 0.0, ganz - sicht[a])
	return Rect2(p, sicht)


func _bedienen(ev: InputEvent) -> void:
	var w: Node2D = game.world
	if ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var r := _ausschnitt()
		var unter: Vector2 = r.position + ev.position / _feld.size * r.size
		_zoom = clampf(_zoom * (1.3 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.3), 1.0, 8.0)
		var q := _ausschnitt()
		_mitte = (unter + q.size * 0.5 - ev.position / _feld.size * q.size) / Vector2(w.W, w.H)
		_feld.accept_event()
	elif ev is InputEventMouseMotion and ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var r := _ausschnitt()
		_mitte = (r.get_center() - ev.relative / _feld.size * r.size) / Vector2(w.W, w.H)
	elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			_druck = ev.position
		elif _druck.distance_to(ev.position) < 5.0:
			_klick(ev.position)
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
		var wz: Control = hud.wegzeichen
		var at := _zelle(ev.position)
		var i: int = wz.naechster(at, _greif())
		if i >= 0:
			hud.toast("Wegpunkt „%s“ entfernt." % wz.punkte[i].name, 2.0)
			wz.entferne(i)
		else:
			wz.setze(at)
		_feld.accept_event()


## Feldposition → Zelle
func _zelle(pos: Vector2) -> Vector2:
	var r := _ausschnitt()
	return r.position + pos / _feld.size * r.size


## Greifweite in Zellen (etwa 10 Bildpunkte auf der Karte)
func _greif() -> float:
	return 10.0 * _ausschnitt().size.x / maxf(1.0, _feld.size.x)


func _klick(pos: Vector2) -> void:
	var wz: Control = hud.wegzeichen
	var at := _zelle(pos)
	if wz.tod.x >= 0.0 and at.distance_to(wz.tod) <= _greif():
		wz.folge_tod()
		return
	var i: int = wz.naechster(at, _greif())
	if i >= 0:
		wz.folge(i)
		hud.toast("Verfolgt: %s" % wz.punkte[i].name if wz.ziel == i else "Nicht mehr verfolgt.", 2.0)


func _zeichne() -> void:
	var w: Node2D = game.world
	_feld.draw_rect(Rect2(Vector2.ZERO, _feld.size), Color("#191921"))
	if _tex == null:
		return
	var r := _ausschnitt()
	var f := _feld.size / r.size
	var an := func(x: float, y: float) -> Vector2: return (Vector2(x, y) - r.position) * f
	_feld.draw_texture_rect(_tex, Rect2(an.call(0, 0), Vector2(w.W, w.H) * f), false)
	var font := ThemeDB.fallback_font
	var adern := 0
	if game.fabrik.neu():
		for a in game.fabrik.adern:
			var mat := Defs.mid(str(a[2]))
			if mat > 0:
				adern += 1
				var p: Vector2 = an.call(a[0], a[1])
				if str(a[2]) == _suche:
					_feld.draw_circle(p, 13.0 + 2.0 * sin(Time.get_ticks_msec() * 0.005), Style.GOLD)
				_feld.draw_circle(p, 8.0, Color(Style.BASALT, 0.8))
				_feld.draw_texture_rect(Icons.mat(mat), Rect2(p - Vector2(7, 7), Vector2(14, 14)), false)
	if game.sterne.daheim() and game.bosse.neu():
		for h in game.bosse.hoehlen:
			var bp := Vector2(h.x + h.w * 0.5, h.y + h.h * 0.5)
			var bild: Texture2D = Icons.art("boss_%s_boese" % h.key)
			if bild and not game.bosse.freund(h.key) and sichtbar(bp.x, bp.y):
				_feld.draw_circle(an.call(bp.x, bp.y), 17.0, Color("#b3262a", 0.85))
				_feld.draw_texture_rect(bild, Rect2(an.call(bp.x, bp.y) - Vector2(17.6, 17), Vector2(35.2, 32)), false)
	var truhen := 0
	for m in game.machines.list.values():
		var p: Vector2 = an.call(m.x + m.w * 0.5, m.y + m.h * 0.5)
		if m.beh == "truhe":
			if not m.cfg.get("open", false):
				truhen += 1
				_feld.draw_texture_rect(Icons.sprite("truhe_%d" % clampi(int(m.cfg.get("tier", 0)), 0, 2)), Rect2(p - Vector2(8, 8), Vector2(16, 16)), false)
		elif m.beh == "ziel":
			_feld.draw_texture_rect(Icons.machine("mutterknolle"), Rect2(p - Vector2(12, 12), Vector2(24, 24)), false)
		elif int(m.get("warn", 0)) > 0:
			# Form und Farbe: Dreieck mit Rand
			_feld.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -7), p + Vector2(7, 5), p + Vector2(-7, 5)]), Color("#e23b2e"))
			_feld.draw_string(font, p + Vector2(-2, 4), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)
	_verborgen(an, font)
	_wegpunkte(an, font)
	for q in game.players.values():
		var p: Vector2 = an.call(q.position.x / CELL, q.position.y / CELL - 4)
		_feld.draw_circle(p, 6.0, Color.WHITE)
		_feld.draw_circle(p, 4.5, Style.MANA if q == game.local else Color("#8be07a"))
		_text(font, p + Vector2(-60, -10), "Du" if q == game.local else q.pname, 120, 13)
	if not game.sterne.daheim():
		_text(font, Vector2(_feld.size.x * 0.5 - 150, 24), game.sterne.name_von(game.sterne.ort), 300, 20)
	elif game.map_version in [3, 4]:
		for i in WorldGen.BIOMES.size():
			var x0 := float(WorldGen.BIOMES[i][1])
			var x1 := float(WorldGen.BIOMES[i + 1][1]) if i + 1 < WorldGen.BIOMES.size() else float(w.W)
			_text(font, Vector2(an.call((x0 + x1) * 0.5, 0).x - 80, 20), NAMEN.get(WorldGen.BIOMES[i][0], ""), 160, 16)
	_info.text = "%d volle Truhen%s · Mausrad: vergrößern · ziehen: verschieben · Rechtsklick: Wegpunkt setzen/entfernen · Klick auf Punkt: verfolgen" % [truhen, " · %d Adern" % adern if adern > 0 else ""]


func _wegpunkte(an: Callable, font: Font) -> void:
	var wz: Control = hud.wegzeichen
	for i in wz.punkte.size():
		var q: Dictionary = wz.punkte[i]
		var p: Vector2 = an.call(q.x, q.y)
		var col := Color(str(q.farbe))
		if wz.ziel == i:
			_feld.draw_circle(p, 11.0 + 1.5 * sin(Time.get_ticks_msec() * 0.006), Color(col, 0.45))
		_feld.draw_circle(p + Vector2(0, -8), 6.0, Color(Style.BASALT, 0.95))
		_feld.draw_circle(p + Vector2(0, -8), 4.5, col)
		_feld.draw_line(p + Vector2(0, -3), p, col, 2.0)
		_text(font, p + Vector2(-80, -17), str(q.name), 160, 12)
	if wz.tod.x >= 0.0:
		var p: Vector2 = an.call(wz.tod.x, wz.tod.y)
		if wz.tod_folgen:
			_feld.draw_circle(p, 11.0 + 1.5 * sin(Time.get_ticks_msec() * 0.006), Color("#ff6a5a", 0.45))
		_feld.draw_line(p + Vector2(-5, -5), p + Vector2(5, 5), Color("#ff6a5a"), 3.0)
		_feld.draw_line(p + Vector2(-5, 5), p + Vector2(5, -5), Color("#ff6a5a"), 3.0)
		_text(font, p + Vector2(-80, -12), "Todesort", 160, 12)


## Schichten, für die die eigene Spitzhacke nicht reicht, bleiben auf der Karte dunkel
func _verborgen(an: Callable, font: Font) -> void:
	if not game.schichten():
		return
	for i in WorldGen.GRENZEN.size():
		var hart := Defs.mid(WorldGen.GRENZ_STOFF[i])
		if game.hacke_level(game.my_pick) >= Defs.level[hart]:
			continue
		var pts := PackedVector2Array()
		for x in range(0, game.world.W + 32, 32):
			pts.append(an.call(x, WorldGen.grenze(i, x) + WorldGen.GRENZ_HALB))
		pts.append(an.call(game.world.W + 32, game.world.H))
		pts.append(an.call(0, game.world.H))
		_feld.draw_colored_polygon(pts, Color("#14141c"))
		var hacke: String = game.hacke_fuer(hart)
		_text(font, Vector2(_feld.size.x * 0.5 - 250, an.call(0, (WorldGen.GRENZEN[i] + game.world.H) * 0.5).y), "Unerforscht – unter dem %s, nötig: %s" % [Defs.mat_name(hart), hacke], 500, 16)
		return


func _text(font: Font, at: Vector2, s: String, w: float, px: int) -> void:
	_feld.draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_CENTER, w, px, 5, Style.BASALT)
	_feld.draw_string(font, at, s, HORIZONTAL_ALIGNMENT_CENTER, w, px, Color.WHITE)
