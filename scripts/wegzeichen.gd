extends Control
## Eigene Wegpunkte, das angeheftete Quest-Ziel und der Weg zum nächsten Schritt. Wegpunkte setzt man auf der Karte (Rechtsklick),
## einen davon kann man verfolgen: Dann zeigt ein Pfeil am Bildschirmrand dorthin, samt Entfernung.
## Verfolgt man keinen, zeigt der Pfeil zum nächsten Schritt der Hauptquest.
##
## Alles gilt nur für den eigenen Spieler und liegt in user://wegpunkte.cfg je Welt, Planet und Spieler.

const Style := preload("res://scripts/style.gd")
const FILE := "user://wegpunkte.cfg"
const MAX := 24
const ZELLEN_JE_M := 4.0
const FARBEN := ["#7fd4ff", "#8be07a", "#f0c46c", "#e88ae0", "#ff9f5a"]

var game: Node2D
var punkte: Array = []       # [{x, y, name, farbe}]
var ziel := -1               # verfolgter Punkt (Index), -1 = keiner
var quest := ""              # angeheftete Nebenquest (oben rechts unter der Hauptquest)
var _geladen := ""
var _schritt := {}           # Ort des nächsten Schritts wie ein Wegpunkt, leer = keiner
var _schritt_t := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _schluessel() -> String:
	return ("%s|%d|%s|%s" % [game.save_name, game.seed_value, game.sterne.ort if game.sterne else "", game.local.pname if game.local else ""]).md5_text()


## Bei Weltwechsel (laden, Planet) die passenden Punkte holen
func _pruefe_laden() -> void:
	if not game.initialized or game.local == null:
		return
	var k := _schluessel()
	if k == _geladen:
		return
	_geladen = k
	var c := ConfigFile.new()
	c.load(FILE)
	var d: Dictionary = c.get_value("welt", k, {})
	punkte = Array(d.get("punkte", [])).duplicate(true)
	ziel = int(d.get("ziel", -1))
	quest = str(d.get("quest", ""))
	if ziel >= punkte.size():
		ziel = -1


func speichere() -> void:
	if _geladen == "":
		return
	var c := ConfigFile.new()
	c.load(FILE)
	c.set_value("welt", _geladen, {"punkte": punkte, "ziel": ziel, "quest": quest})
	c.save(FILE)


# ---------------------------------------------------------------- Ändern

func setze(at: Vector2) -> void:
	if punkte.size() >= MAX:
		game.hud.toast("Höchstens %d Wegpunkte. Rechtsklick auf einen alten entfernt ihn." % MAX, 3.0)
		return
	punkte.append({"x": at.x, "y": at.y, "name": _vorschlag(at), "farbe": FARBEN[punkte.size() % FARBEN.size()]})
	speichere()


func entferne(i: int) -> void:
	if i < 0 or i >= punkte.size():
		return
	punkte.remove_at(i)
	if ziel == i:
		ziel = -1
	elif ziel > i:
		ziel -= 1
	speichere()


func folge(i: int) -> void:
	ziel = -1 if ziel == i else i
	speichere()


func hefte(k: String) -> void:
	_pruefe_laden()
	quest = "" if quest == k else k
	speichere()


func umbenennen(i: int, n: String) -> void:
	if i >= 0 and i < punkte.size() and n.strip_edges() != "":
		punkte[i].name = n.strip_edges().substr(0, 24)
		speichere()


## Name nach dem, was dort liegt: nächste Ader, sonst nummeriert
func _vorschlag(at: Vector2) -> String:
	var best := 40.0 * 40.0
	var name := ""
	if game.fabrik.neu():
		for a in game.fabrik.adern:
			var d := Vector2(float(a[0]), float(a[1])).distance_squared_to(at)
			if d < best and Defs.mid(str(a[2])) > 0:
				best = d
				name = "%s-Ader" % Defs.mat_name(Defs.mid(str(a[2])))
	return name if name != "" else "Wegpunkt %d" % (punkte.size() + 1)


func naechster(at: Vector2, r: float) -> int:
	var best := -1
	var bd := r * r
	for i in punkte.size():
		var d := Vector2(punkte[i].x, punkte[i].y).distance_squared_to(at)
		if d <= bd:
			bd = d
			best = i
	return best


# ---------------------------------------------------------------- Pfeil am Rand

func _process(dt: float) -> void:
	if game == null or not game.initialized or game.local == null:
		return
	_pruefe_laden()
	_schritt_t -= dt
	if _schritt_t <= 0.0:
		_schritt_t = 1.0
		_schritt = _suche_schritt()
	queue_redraw()


func ziel_jetzt() -> Dictionary:
	if ziel >= 0 and ziel < punkte.size():
		return punkte[ziel]
	return _schritt


## Wo geht es beim nächsten Schritt der Hauptquest weiter? Leer, wenn es keinen festen Ort gibt.
func _suche_schritt() -> Dictionary:
	var s: Array = game.quests.schritt()
	if s.is_empty() or not game.sterne.daheim():
		return {}
	var z: Dictionary = s[2]
	match str(z.art):
		"futter":
			return _knolle()
		"liefere":
			return _maschine("ziel", "Mutterpotato")
		"stufe":
			return _maschine("ziel", "Mutterpotato")
		"habe":
			return _ader(str(z.mat)) if str(z.mat) != "erde" else {}       # Erde liegt überall
		"truhen":
			return _maschine("truhe", "Truhe")
		"hacke", "waffen":
			return _maschine("werkbank", "Werkbank")
		"bett":
			return _maschine("bett", "Bett")
		"herz":
			return _maschine("erdherz", "Erdherz")
		"planet":
			return _maschine("rakete", "Rakete")
	return {}


func _punkt(x: float, y: float, name_: String) -> Dictionary:
	return {"x": x, "y": y, "name": name_, "farbe": "#ffd27a"}


func _maschine(beh: String, name_: String) -> Dictionary:
	var me: Vector2 = game.local.position / game.CELL
	var best := {}
	var bd := INF
	for m in game.machines.list.values():
		if m.beh != beh or beh == "truhe" and m.cfg.get("open", false):
			continue
		var d := me.distance_squared_to(Vector2(m.x + m.w * 0.5, m.y))
		if d < bd:
			bd = d
			best = m
	return _punkt(best.x + best.w * 0.5, best.y, name_) if not best.is_empty() else {}


func _ader(mat: String) -> Dictionary:
	var me: Vector2 = game.local.position / game.CELL
	var best := {}
	var bd := INF
	for a in game.fabrik.adern:
		var at := Vector2(float(a[0]), float(a[1]))
		if str(a[2]) == mat and me.distance_squared_to(at) < bd:
			bd = me.distance_squared_to(at)
			best = _punkt(at.x, at.y, "%s-Ader" % Defs.mat_name(Defs.mid(mat)))
	return best


## Nächste Wildknolle auf der Oberfläche, von der Figur aus nach beiden Seiten gesucht
func _knolle() -> Dictionary:
	var kn := Defs.mid("knolle")
	var x0 := int(game.local.position.x / game.CELL)
	for d in range(0, 500, 2):
		for x in [x0 + d, x0 - d]:
			if x < 0 or x >= game.surf.size():
				continue
			for y in range(int(game.surf[x]) - 5, int(game.surf[x]) + 2):
				if game.world.get_mat(x, y) == kn:
					return _punkt(x, y, "Wildknollen")
	return {}


func _draw() -> void:
	if game == null or not game.initialized or game.local == null or game.hud.is_paused():
		return
	var z := ziel_jetzt()
	if z.is_empty() or z == _schritt and game.hud.pad_window() != null:
		return
	var welt: Vector2 = Vector2(z.x, z.y) * game.CELL
	var xf: Transform2D = game.get_viewport().get_canvas_transform()
	var p: Vector2 = xf * welt
	var rand := Rect2(Vector2.ZERO, size).grow(-48.0)
	var col := Color(str(z.farbe))
	var m := roundi((game.local.position / game.CELL).distance_to(Vector2(z.x, z.y)) / ZELLEN_JE_M)
	var font := ThemeDB.fallback_font
	var text := "%s · %d m" % [z.name, m]
	if rand.has_point(p):
		# auf dem Bildschirm: Stecknadel über der Stelle
		draw_circle(p + Vector2(0, -14), 7.0, Color(Style.BASALT, 0.9))
		draw_circle(p + Vector2(0, -14), 5.0, col)
		draw_line(p + Vector2(0, -8), p, col, 2.0)
		_schrift(font, p + Vector2(-110, -26), text)
		return
	var mitte := size * 0.5
	var dir := (p - mitte).normalized()
	# Schnitt des Strahls mit dem inneren Rand
	var t := INF
	if dir.x != 0.0:
		t = minf(t, ((rand.end.x if dir.x > 0 else rand.position.x) - mitte.x) / dir.x)
	if dir.y != 0.0:
		t = minf(t, ((rand.end.y if dir.y > 0 else rand.position.y) - mitte.y) / dir.y)
	var at := mitte + dir * t
	var quer := Vector2(-dir.y, dir.x)
	var spitze := at + dir * 16.0
	var pts := PackedVector2Array([spitze, at - dir * 6.0 + quer * 11.0, at - dir * 6.0 - quer * 11.0])
	draw_colored_polygon(pts, Color(Style.BASALT, 0.9))
	var innen := PackedVector2Array([spitze - dir * 3.0, at - dir * 3.5 + quer * 8.0, at - dir * 3.5 - quer * 8.0])
	draw_colored_polygon(innen, col)
	_schrift(font, at - dir * 22.0 + Vector2(-110, 5), text)


func _schrift(font: Font, at: Vector2, s: String) -> void:
	draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_CENTER, 220, 14, 5, Style.BASALT)
	draw_string(font, at, s, HORIZONTAL_ALIGNMENT_CENTER, 220, 14, Color.WHITE)
