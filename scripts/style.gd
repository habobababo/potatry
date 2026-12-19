extends RefCounted
## Aussehen der Oberfläche im Stil „weich“: dunkler Schiefer, Messing und Mana, runde Ecken

const BASALT := Color("#262633")
const STONE := Color("#3e4052")
const EDGE := Color("#767a90")
const GOLD := Color("#e7b862")
const MANA := Color("#1fbecc")
const MANA_LIGHT := Color("#befffa")
const TEXT := Color("#f4ecd8")


static func box(bg: Color, border: Color, width: int = 1, radius: int = 10, margin: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	return s


static func panel(alpha: float) -> StyleBoxFlat:
	var s := box(Color(BASALT, alpha), Color(EDGE, minf(1.0, alpha + 0.15)), 1, 14)
	s.border_width_top = 2
	s.shadow_color = Color(0, 0, 0, 0.25 * alpha)
	s.shadow_size = 4
	return s


## runder Knopf mit weichem Schatten darunter
static func _knopf(bg: Color, border: Color, width: int = 1) -> StyleBoxFlat:
	var s := box(bg, border, width, 14, 7)
	s.border_width_bottom = width + 2
	s.border_color = border
	s.shadow_color = Color(0.04, 0.04, 0.08, 0.3)
	s.shadow_size = 3
	s.shadow_offset = Vector2(0, 2)
	return s


static func theme() -> Theme:
	var t := Theme.new()
	for c in ["Button", "OptionButton"]:
		t.set_stylebox("normal", c, _knopf(STONE, EDGE))
		t.set_stylebox("hover", c, _knopf(STONE.lightened(0.12), MANA))
		t.set_stylebox("pressed", c, _knopf(Color("#2a7480"), MANA_LIGHT, 2))
		t.set_stylebox("hover_pressed", c, _knopf(Color("#348591"), MANA_LIGHT, 2))
		t.set_stylebox("disabled", c, box(Color(STONE, 0.45), Color(EDGE, 0.4), 1, 14, 7))
		t.set_stylebox("focus", c, StyleBoxEmpty.new())
		t.set_color("font_color", c, TEXT)
		t.set_color("font_hover_color", c, Color.WHITE)
		t.set_color("font_pressed_color", c, MANA_LIGHT)
	t.set_stylebox("normal", "LineEdit", box(Color("#1b1b25"), EDGE, 1, 10, 7))
	t.set_stylebox("focus", "LineEdit", box(Color("#1b1b25"), MANA, 1, 10, 7))
	t.set_color("font_color", "Label", TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_stylebox("panel", "TooltipPanel", panel(0.97))
	return t
