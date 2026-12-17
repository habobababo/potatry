extends RefCounted
## Aussehen der Oberfläche: Basalt, Gold und Mana (angelehnt an POTATUM)

const BASALT := Color("#1c1827")
const STONE := Color("#2f2940")
const EDGE := Color("#5d5274")
const GOLD := Color("#e7b862")
const MANA := Color("#1fbecc")
const MANA_LIGHT := Color("#befffa")
const TEXT := Color("#f4ecd8")


static func box(bg: Color, border: Color, width: int = 1, radius: int = 5, margin: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	return s


static func panel(alpha: float) -> StyleBoxFlat:
	var s := box(Color(BASALT, alpha), Color(EDGE, minf(1.0, alpha + 0.15)), 1, 6)
	s.border_width_top = 2
	s.shadow_color = Color(0, 0, 0, 0.25 * alpha)
	s.shadow_size = 4
	return s


static func theme() -> Theme:
	var t := Theme.new()
	for c in ["Button", "OptionButton"]:
		t.set_stylebox("normal", c, box(STONE, EDGE, 1, 5, 7))
		t.set_stylebox("hover", c, box(STONE.lightened(0.09), MANA, 1, 5, 7))
		t.set_stylebox("pressed", c, box(Color("#1d4450"), MANA_LIGHT, 2, 5, 7))
		t.set_stylebox("hover_pressed", c, box(Color("#235260"), MANA_LIGHT, 2, 5, 7))
		t.set_stylebox("disabled", c, box(Color(STONE, 0.45), Color(EDGE, 0.4), 1, 5, 7))
		t.set_stylebox("focus", c, StyleBoxEmpty.new())
		t.set_color("font_color", c, TEXT)
		t.set_color("font_hover_color", c, Color.WHITE)
		t.set_color("font_pressed_color", c, MANA_LIGHT)
	t.set_stylebox("normal", "LineEdit", box(Color("#14111d"), EDGE, 1, 5, 7))
	t.set_stylebox("focus", "LineEdit", box(Color("#14111d"), MANA, 1, 5, 7))
	t.set_color("font_color", "Label", TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_stylebox("panel", "TooltipPanel", panel(0.97))
	return t
