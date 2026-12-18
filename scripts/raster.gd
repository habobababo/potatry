extends Node2D
## Bauraster (L): Linien im Abstand von einem Block. Ein Block ist 4 × 4 Zellen groß, so groß wie das kleinste Mauerstück.
## Mauern, Erdblöcke und Türen sitzen immer im Raster. Maschinen und Bänder rasten nur ein, solange es sichtbar ist,
## und zwar auf halbe Blöcke, weil viele davon keine ganze Blockzahl breit sind.

const CELL := 2
const B := 4
const OY := 2                  # der ebene Startplatz (y = 150) liegt damit genau auf einer Linie
const FILE := "user://leiste.cfg"

var game: Node2D
var an := false


func _ready() -> void:
	z_index = 3
	var c := ConfigFile.new()
	c.load(FILE)
	an = bool(c.get_value("ansicht", "raster", false))


func schalte() -> void:
	an = not an
	var c := ConfigFile.new()
	c.load(FILE)
	c.set_value("ansicht", "raster", an)
	c.save(FILE)
	game.hud.toast("Bauraster an – alles rastet ein." if an else "Bauraster aus.", 1.5)


## Linke obere Zelle des Blocks, in dem c liegt
static func block(c: Vector2i) -> Vector2i:
	return Vector2i(floori(c.x / float(B)) * B, floori((c.y - OY) / float(B)) * B + OY)


static func halb(v: int) -> int:
	return floori(v / 2.0) * 2


## Einzelne Maschine: Platz der linken oberen Ecke. Die Unterkante rastet ein, damit alles auf einer Höhe steht.
func setze(type: String, x: int, y: int) -> Vector2i:
	var d: Dictionary = Defs.machines[type]
	if str(d.behavior) == "tuer":
		return block(Vector2i(x + B / 2, y + B / 2))
	if not an or str(d.behavior) == "setzling":
		return Vector2i(x, y)
	return Vector2i(halb(x + 1), halb(y + int(d.h) + 1) - int(d.h))


## Band: ganze Blöcke, und kleine Lücken zur nächsten Maschine werden gleich geschlossen. Ergebnis [Anfang, Ende]
func band(a: Vector2i, b: Vector2i, joints: Array, dir: int, hoehe: int) -> Array:
	var fest_a := joints.has(a)
	var fest_b := b != a and joints.has(b)
	var gezogen := b != a
	var step := (1 if b.x > a.x else -1) if gezogen else dir
	if not fest_a:
		if not fest_b:
			a.y = halb(a.y)
		a.x = block(a).x + (0 if step > 0 else B - 1)
		a.x -= step * _luecke(a.x, a.y, -step, hoehe)
	if not gezogen:
		return [a, a]
	b.y = a.y
	if not fest_b:
		b.x = block(b).x + (B - 1 if step > 0 else 0)
		b.x += step * _luecke(b.x, a.y, step, hoehe)
	return [a, b]


## Wie viele freie Zellen liegen hinter x bis zur nächsten Maschine? 0, wenn dort innerhalb eines Blocks keine steht
func _luecke(x: int, y: int, step: int, hoehe: int) -> int:
	for k in range(1, B + 1):
		for yy in range(y, y + hoehe):
			if not game.machines.at_cell(x + k * step, yy).is_empty():
				return k - 1
		if not game.machines._free_col(x + k * step, y, hoehe):
			return 0
	return 0


func _process(_dt: float) -> void:
	visible = game.initialized and game.evo.arme() and (an or game.tool_beh() in ["wand", "tuer"])
	if visible:
		queue_redraw()


func _draw() -> void:
	var sicht: Rect2 = get_viewport().get_canvas_transform().affine_inverse() * get_viewport_rect()
	if not an:
		var m: Vector2 = game.aim_pos()      # nur beim Blocksetzen: ein Ausschnitt rund um die Maus
		sicht = sicht.intersection(Rect2(m - Vector2(64, 64), Vector2(128, 128)))
	if sicht.size.x <= 0.0 or sicht.size.y <= 0.0:
		return
	var s := float(B * CELL)
	var fein := PackedVector2Array()
	var grob := PackedVector2Array()
	for k in range(floori(sicht.position.x / s), ceili(sicht.end.x / s) + 1):
		(grob if k % 4 == 0 else fein).append_array([Vector2(k * s, sicht.position.y), Vector2(k * s, sicht.end.y)])
	var o := float(OY * CELL)
	for k in range(floori((sicht.position.y - o) / s), ceili((sicht.end.y - o) / s) + 1):
		(grob if k % 4 == 0 else fein).append_array([Vector2(sicht.position.x, k * s + o), Vector2(sicht.end.x, k * s + o)])
	# -1 = immer ein Bildpunkt breit, egal wie weit herausgezoomt ist
	if not fein.is_empty() and game.zoom >= 1.5:
		draw_multiline(fein, Color(1, 1, 1, 0.2), -1.0)
	if not grob.is_empty():
		draw_multiline(grob, Color(1, 1, 1, 0.38), -1.0)
	var c: Vector2i = block(game._mouse_cell())
	draw_rect(Rect2(Vector2(c) * CELL, Vector2(s, s)), Color(0.5, 1.0, 1.0, 0.8), false, -1.0)
