extends PanelContainer
## Hilfe im richtigen Moment: ein kurzer Hinweis über der Figur statt einer Wand aus Tasten.
## Jeder Hinweis verschwindet für immer, wenn man ihn dreimal befolgt hat (user://tipps.cfg). F1 zeigt weiter alles.

const PFAD := "user://tipps.cfg"
const GENUG := 3

var game: Node2D
var hud: CanvasLayer
var _label: RichTextLabel
var _done := {}
var _jetzt := ""
var _seit := 0.0
var _pruef := 0.0
var _aktiv := false          # Handlung läuft gerade (zählt erst beim nächsten Mal wieder)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.scroll_active = false
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("normal_font_size", 16)
	_label.add_theme_font_size_override("bold_font_size", 16)
	add_child(_label)
	var c := ConfigFile.new()
	if c.load(PFAD) == OK:
		for k in c.get_section_keys("tipps") if c.has_section("tipps") else []:
			_done[k] = int(c.get_value("tipps", k, 0))


## [Kennung, Text Tastatur, Text Gamepad, wird gerade befolgt?]; leer = nichts zu sagen
func _wahl() -> Array:
	var p: Node2D = game.local
	var evo: Node = game.evo
	var neu: bool = evo.regeln >= 2
	var out: Array = []
	if not evo.arme():
		var tiefe: int = int(p.position.y / CELL_PX) - game.surf[clampi(int(p.position.x / CELL_PX), 0, game.surf.size() - 1)]
		if tiefe > 30:
			return ["heim", "[b]E[/b] ruft die Mutterpotato: Sie holt dich nach oben", "[b]X[/b] ruft die Mutterpotato: Sie holt dich nach oben", false]
		if evo.stufe == 0:
			out.append(["rollen", "[b]A[/b] und [b]D[/b] halten: rollen und Schwung holen", "[b]Linker Stick[/b]: rollen und Schwung holen", absf(p.vel.x) > 120.0])
			if evo.futter == 0:
				out.append(["fressen", "Roll über die gelben Wildknollen. Fressen lässt dich wachsen!", "Roll über die gelben Wildknollen. Fressen lässt dich wachsen!", false])
		else:
			out.append(["springen", "[b]Leertaste[/b]: springen", "[b]A[/b]: springen", p.vel.y < -200.0])
			out.append(["sprint", "[b]Umschalt[/b] halten: einrollen und losflitzen", "[b]B[/b] halten: einrollen und losflitzen", p.flags & 64 and absf(p.vel.x) > 120.0])
		if p.druckt > 0.15:
			out.push_front(["wuehlen", "Gegen Erde drücken gräbt einen Gang, mit [b]S[/b] nach unten", "Gegen Erde drücken gräbt einen Gang, Stick runter gräbt tiefer", p.druckt > 0.4])
	elif game.tool != "" or hud.pad_window() != null:
		return []
	else:
		var c: Vector2i = game._mouse_cell()
		var m: Dictionary = game.machines.at_cell(c.x, c.y)
		if not m.is_empty() and p.position.distance_to(Vector2(c) * CELL_PX) < 180.0:
			if m.beh == "truhe" and not m.cfg.get("open", false):
				out.append(["truhe", "Erst die Wächter besiegen, dann [b]E[/b]", "Erst die Wächter besiegen, dann [b]X[/b]", Input.is_action_pressed("benutzen")])
			elif m.beh == "ziel":
				out.append(["vorrat", "[b]E[/b]: Vorrat der Mutterpotato öffnen", "[b]X[/b]: Vorrat der Mutterpotato öffnen", Input.is_action_pressed("benutzen")])
			elif m.beh == "werkbank":
				out.append(["werkbank", "[b]Rechtsklick[/b]: Werkbank öffnen", "[b]X[/b]: Werkbank öffnen", hud.craft_offen()])
			elif m.beh == "bossraum":
				out.append(["bossraum", "[b]E[/b]: Bossraum öffnen, füttern oder zum Übungskampf fordern", "[b]X[/b]: Bossraum öffnen, füttern oder zum Übungskampf fordern", Input.is_action_pressed("benutzen")])
			elif m.beh == "bett":
				out.append(["bett", "[b]E[/b]: schlafen", "[b]X[/b]: schlafen", Input.is_action_pressed("benutzen")])
			elif m.beh in ["verteiler", "werfer", "trichter", "lager", "sieb", "prozessor", "faeller"]:
				out.append(["einstellen", "[b]E[/b]: einstellen", "[b]X[/b]: einstellen", Input.is_action_pressed("benutzen")])
		if p.hp < p.max_hp * 0.5:
			out.append(["essen", "[b]H[/b]: essen und heilen", "[b]Steuerkreuz rechts[/b]: essen und heilen", Input.is_action_pressed("essen")])
		out.append(["graben", "[b]Linksklick[/b] gräbt, was unter der Maus liegt", "[b]RT[/b] gräbt, der rechte Stick zielt", bool(p.flags & 1)])
		out.append(["aufsammeln", "Abgebautes bleibt liegen: [b]E[/b] halten sammelt es auf", "Abgebautes bleibt liegen: [b]X[/b] halten sammelt es auf", game.sammelt])
		out.append(["wurzel", "[b]Rechtsklick[/b] auf Wand oder Decke: Wurzel schießen und schwingen", "[b]LT[/b]: Wurzel an Wand oder Decke schießen", not p.roots.is_empty()])
		if hud.inventory.leer():
			out.append(["leiste", "[b]Tab[/b] öffnet das Inventar. Zieh Maschinen auf die Leiste", "[b]Y[/b] öffnet das Baumenü", false])
		if game.fabrik.raten.size() >= 4:
			out.append(["fabrik", "[b]Alt[/b] halten: Durchsatz und Engpässe sehen", "[b]Steuerkreuz links[/b]: Durchsatz und Engpässe sehen", hud.fabrikansicht.visible])
		if neu:
			out.append(["sprint", "[b]Umschalt[/b] halten: einrollen und losflitzen", "[b]B[/b] halten: einrollen und losflitzen", p.flags & 64 and absf(p.vel.x) > 120.0])
	for t in out:
		if int(_done.get(t[0], 0)) < GENUG and (t[2] if Defs.pad.active else t[1]) != "":
			return t
	return []


const CELL_PX := 2.0


func _process(dt: float) -> void:
	if game == null or not game.initialized or game.local == null:
		return
	_pruef -= dt
	if _pruef <= 0.0:
		_pruef = 0.1
		var t := _wahl() if not hud.is_paused() and game.local.sleeping_bed == 0 else []
		if t.is_empty():
			_jetzt = ""
			visible = false
		else:
			if t[0] != _jetzt:
				_jetzt = t[0]
				_seit = 0.0
				_aktiv = bool(t[3])
			_label.text = t[2] if Defs.pad.active else t[1]
			if bool(t[3]) and not _aktiv:
				_done[_jetzt] = int(_done.get(_jetzt, 0)) + 1
				_merke()
			_aktiv = bool(t[3])
	if _jetzt == "":
		return
	_seit += dt
	visible = _seit > 0.6 and not hud.schlank and not game.hud.fabrikansicht.visible   # läge sonst über den Schildern
	modulate.a = clampf((_seit - 0.6) * 4.0, 0.0, 1.0)
	reset_size()
	var at: Vector2 = game.local.get_global_transform_with_canvas() * Vector2(0, -32)
	var view := get_viewport_rect().size
	position = Vector2(clampf(at.x - size.x * 0.5, 8.0, view.x - size.x - 8.0), clampf(at.y - size.y, 130.0, view.y - 160.0))


func _merke() -> void:
	var c := ConfigFile.new()
	for k in _done:
		c.set_value("tipps", k, _done[k])
	c.save(PFAD)
