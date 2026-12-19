extends Control
## Eigene Wegpunkte, der Todesort und das angeheftete Quest-Ziel. Wegpunkte setzt man auf der Karte (Rechtsklick),
## einen davon kann man verfolgen: Dann zeigt ein Pfeil am Bildschirmrand dorthin, samt Entfernung.
## Nach dem Tod wird der Todesort von selbst verfolgt, bis man ihn erreicht.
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
var tod := Vector2(-1, -1)   # Todesort in Zellen, (-1,-1) = keiner
var tod_folgen := false
var quest := ""              # angeheftete Nebenquest (oben rechts unter der Hauptquest)
var _geladen := ""
var _tod_ab := 0.0           # erst nach kurzer Zeit „erreicht“ prüfen (man wacht ja woanders auf)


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
	var t: Array = d.get("tod", [-1, -1])
	tod = Vector2(float(t[0]), float(t[1]))
	tod_folgen = bool(d.get("tod_folgen", false))
	quest = str(d.get("quest", ""))
	if ziel >= punkte.size():
		ziel = -1


func speichere() -> void:
	if _geladen == "":
		return
	var c := ConfigFile.new()
	c.load(FILE)
	c.set_value("welt", _geladen, {"punkte": punkte, "ziel": ziel, "tod": [tod.x, tod.y], "tod_folgen": tod_folgen, "quest": quest})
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
	if ziel >= 0:
		tod_folgen = false
	speichere()


func folge_tod() -> void:
	tod_folgen = not tod_folgen
	if tod_folgen:
		ziel = -1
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


## Host meldet: hier bist du gestorben
func gestorben(at: Vector2) -> void:
	_pruefe_laden()
	tod = at
	tod_folgen = true
	ziel = -1
	_tod_ab = 2.0
	speichere()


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
	if _tod_ab > 0.0:
		_tod_ab -= dt
	elif tod.x >= 0.0 and (game.local.position / game.CELL).distance_to(tod) < 14.0:
		tod = Vector2(-1, -1)
		tod_folgen = false
		speichere()
		game.hud.toast("Todesort erreicht. Sammle mit E auf, was liegen geblieben ist.", 3.0)
	queue_redraw()


func ziel_jetzt() -> Dictionary:
	if tod_folgen and tod.x >= 0.0:
		return {"x": tod.x, "y": tod.y, "name": "Todesort", "farbe": "#ff6a5a"}
	if ziel >= 0 and ziel < punkte.size():
		return punkte[ziel]
	return {}


func _draw() -> void:
	if game == null or not game.initialized or game.local == null or game.hud.is_paused():
		return
	var z := ziel_jetzt()
	if z.is_empty():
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
