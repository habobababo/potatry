extends RefCounted
## Aussehen der Oberfläche. Sie wächst mit der Mutterpotato mit: sechs Zeitalter, jedes mit eigenen gerenderten Rahmen,
## Knöpfen und Farben (grafik/ui_<n>_*.png aus tools/grafik/oberflaeche.py), ab Mana leuchtet und funkelt sie.
## setze(n) tauscht alles im laufenden Spiel: Die Kästen sind geteilte Objekte und bekommen nur neue Bilder.

const ZEITALTER := [
	{"name": "Wurzelzeit", "text": "Alles beginnt in der Erde.", "gold": "#e3cf8f", "mana": "#7fa83f", "hell": "#dcf2a8", "text_f": "#f6ecd6", "grund": "#2a1d14", "stein": "#493525", "kante": "#7d5a36", "funke": "#d9ef9a"},
	{"name": "Holz- und Eisenzeit", "text": "Balken, Nägel und die ersten Windräder.", "gold": "#f0c46c", "mana": "#b9803a", "hell": "#ffe9b4", "text_f": "#f8ecd6", "grund": "#2b1d13", "stein": "#553a25", "kante": "#a06c3e", "funke": "#ffe0a0"},
	{"name": "Dampfzeit", "text": "Kupfer glüht, Kessel zischen.", "gold": "#ffbd7c", "mana": "#c2613a", "hell": "#ffe0c4", "text_f": "#f9ebdf", "grund": "#241a18", "stein": "#4b3129", "kante": "#c8794c", "funke": "#ffb070"},
	{"name": "Stromzeit", "text": "Die Mutterpotato steht unter Spannung.", "gold": "#ffd96e", "mana": "#3f78b8", "hell": "#fff2bc", "text_f": "#eef2f8", "grund": "#171d29", "stein": "#2f3a50", "kante": "#7484a8", "funke": "#ffe89a"},
	{"name": "Manazeit", "text": "Sie ist erwacht. Magie fließt durch jede Wurzel.", "gold": "#8ff0f4", "mana": "#1fbecc", "hell": "#c8fffb", "text_f": "#eaf6fa", "grund": "#171428", "stein": "#312c4c", "kante": "#4a9fb4", "funke": "#7ff4fa"},
	{"name": "Sternenzeit", "text": "Der Himmel ist erst der Anfang.", "gold": "#ffe2a0", "mana": "#6a55cc", "hell": "#dfe6ff", "text_f": "#f1efff", "grund": "#12102e", "stein": "#2b2660", "kante": "#c9a962", "funke": "#e4ecff"},
]

static var look := 0
static var BASALT := Color("#2a1d14")
static var STONE := Color("#493525")
static var EDGE := Color("#7d5a36")
static var GOLD := Color("#e3cf8f")
static var MANA := Color("#7fa83f")
static var MANA_LIGHT := Color("#dcf2a8")
static var TEXT := Color("#f6ecd6")

static var _kaesten := {}      # Art -> StyleBoxTexture (geteilt)
static var _stoffe := {}       # "fenster"/"leiste" -> ShaderMaterial mit der Leucht-Ebene
static var _themes: Array = []
static var _schrift := {}
static var _akzente: Array = []


## Welcher Look gehört zu diesem Spielstand? (regeln = Regelwerk der Welt, siehe evolution.gd)
static func look_fuer(tier: int, regeln: int) -> int:
	var reihe: Array = [0, 1, 1, 2, 3, 4, 4, 5, 5] if regeln >= 4 else [0, 1, 2, 3, 4]
	return reihe[clampi(tier, 0, reihe.size() - 1)]


static func setze(n: int) -> void:
	look = clampi(n, 0, ZEITALTER.size() - 1)
	var z: Dictionary = ZEITALTER[look]
	BASALT = Color(z.grund)
	STONE = Color(z.stein)
	EDGE = Color(z.kante)
	GOLD = Color(z.gold)
	MANA = Color(z.mana)
	MANA_LIGHT = Color(z.hell)
	TEXT = Color(z.text_f)
	for art in _kaesten:
		_kaesten[art].texture = _bild(art)
	for art in _stoffe:
		_lade_stoff(art)
	_themes = _themes.filter(func(w): return w.get_ref() != null)
	for w in _themes:
		_faerbe(w.get_ref())
	_akzente = _akzente.filter(func(w): return w.get_ref() != null)
	for w in _akzente:
		w.get_ref().add_theme_color_override("font_color", GOLD)


static func funke() -> Color:
	return Color(ZEITALTER[look].funke)


static func _bild(art: String) -> Texture2D:
	return load("res://grafik/ui_%d_%s.png" % [look, art])


# ---------------------------------------------------------------- Kästen

## Arten: fenster, leiste, knopf_*, platz_*, balken
static func kasten(art: String) -> StyleBoxTexture:
	if _kaesten.has(art):
		return _kaesten[art]
	var s := StyleBoxTexture.new()
	var m := 20
	var aus := 6
	var innen := Vector2(12, 6)
	if art == "fenster":
		m = 96; aus = 30; innen = Vector2(22, 20)
	elif art == "leiste":
		m = 42; aus = 12; innen = Vector2(17, 15)
	elif art.begins_with("platz"):
		innen = Vector2(5, 5)
	elif art == "balken":
		m = 11; aus = 0; innen = Vector2(0, 0)
	s.set_texture_margin_all(m)
	s.set_expand_margin_all(aus)
	s.content_margin_left = innen.x
	s.content_margin_right = innen.x
	s.content_margin_top = innen.y
	s.content_margin_bottom = innen.y
	if art in ["fenster", "leiste"]:
		s.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		s.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	s.texture = _bild(art)
	_kaesten[art] = s
	return s


static func panel(alpha: float) -> StyleBox:
	return kasten("fenster" if alpha >= 0.9 else "leiste")


## schlichter Kasten für Einträge in Fenstern
static func box(bg: Color, border: Color, width: int = 1, radius: int = 10, margin: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	return s


## Füllung für Balken (Farbe frei)
static func fuellung(c: Color) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = load("res://grafik/ui_fuellung.png")
	s.set_texture_margin_all(6)
	s.set_expand_margin_all(-3)
	s.modulate_color = c
	return s


static func balken(b: ProgressBar, c: Color) -> void:
	b.add_theme_stylebox_override("background", kasten("balken"))
	b.add_theme_stylebox_override("fill", fuellung(c))


# ---------------------------------------------------------------- Leuchten

static func _lade_stoff(art: String) -> void:
	var m: ShaderMaterial = _stoffe[art]
	m.set_shader_parameter("glut", _bild(art + "_glut"))
	m.set_shader_parameter("kraft", [0.35, 0.35, 0.75, 1.0, 1.25, 1.3][look])
	m.set_shader_parameter("art", look)


static func stoff(art: String) -> ShaderMaterial:
	if not _stoffe.has(art):
		var m := ShaderMaterial.new()
		m.shader = load("res://grafik/ui_zauber.gdshader")
		_stoffe[art] = m
		_lade_stoff(art)
	return _stoffe[art]


## Allen Fenstern und Leisten unterhalb von n die Leucht-Ebene geben
static func beseele(n: Node) -> void:
	if n is Control and (n is PanelContainer or n is Label):
		for art in ["fenster", "leiste"]:
			if n.get_theme_stylebox("panel" if n is PanelContainer else "normal") == _kaesten.get(art) and n is PanelContainer:
				n.material = stoff(art)
	for c in n.get_children():
		beseele(c)


# ---------------------------------------------------------------- Schrift

## fett: 0 normal, 1 halbfett, 2 fett · titel = Zierschrift für Überschriften
static func schrift(fett: int = 0, titel: bool = false) -> Font:
	var k := "%d%s" % [fett, titel]
	if not _schrift.has(k):
		var f := FontVariation.new()
		f.base_font = load("res://grafik/schrift/Grenze.ttf" if titel else "res://grafik/schrift/Nunito.ttf")
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): [620, 720, 820][fett] if not titel else [500, 650, 800][fett]}
		f.fallbacks = [ThemeDB.fallback_font]
		_schrift[k] = f
	return _schrift[k]


## Überschrift in Zierschrift und Akzentfarbe
static func titel(l: Label, px: int = 26, farbe = null) -> Label:
	l.add_theme_font_override("font", schrift(1, true))
	l.add_theme_font_size_override("font_size", px)
	if farbe == null:
		akzent(l)
	else:
		l.add_theme_color_override("font_color", farbe)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_offset_x", 0)
	return l


## Beschriftung in der Akzentfarbe, die beim Wechsel des Zeitalters mitgeht
static func akzent(l: Control) -> void:
	l.add_theme_color_override("font_color", GOLD)
	_akzente.append(weakref(l))


static func linie() -> StyleBoxTexture:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 256
	t.height = 2
	var s := StyleBoxTexture.new()
	s.texture = t
	s.content_margin_top = 1
	s.content_margin_bottom = 1
	return s


# ---------------------------------------------------------------- Theme

static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = schrift()
	for c in ["Button", "OptionButton"]:
		for st in [["normal", "normal"], ["hover", "hover"], ["pressed", "an"], ["hover_pressed", "hover_an"], ["disabled", "aus"]]:
			t.set_stylebox(st[0], c, kasten("knopf_" + st[1]))
		t.set_stylebox("focus", c, StyleBoxEmpty.new())
		t.set_font("font", c, schrift(1))
		t.set_color("font_outline_color", c, Color(0, 0, 0, 0.55))
		t.set_constant("outline_size", c, 3)
	t.set_type_variation("Platz", "Button")          # Felder der Leiste und im Inventar
	for st in [["normal", "normal"], ["hover", "hover"], ["pressed", "an"], ["hover_pressed", "an"], ["disabled", "normal"]]:
		t.set_stylebox(st[0], "Platz", kasten("platz_" + st[1]))
	t.set_type_variation("Leise", "Button")          # Nebensachen: nur Text
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var e := StyleBoxEmpty.new()
		e.set_content_margin_all(6)
		t.set_stylebox(st, "Leise", e)
	for st in ["normal", "focus", "read_only"]:
		t.set_stylebox(st, "LineEdit", kasten("platz_hover" if st == "focus" else "platz_normal"))
	t.set_constant("minimum_character_width", "LineEdit", 6)
	t.set_font("bold_font", "RichTextLabel", schrift(2))
	t.set_font("normal_font", "RichTextLabel", schrift())
	t.set_stylebox("panel", "TooltipPanel", box(BASALT, EDGE, 1, 8, 9))
	t.set_stylebox("panel", "PopupMenu", box(BASALT, EDGE, 1, 8, 8))
	t.set_stylebox("hover", "PopupMenu", box(MANA, MANA, 0, 6, 4))
	t.set_stylebox("separator", "HSeparator", linie())
	t.set_stylebox("background", "ProgressBar", kasten("balken"))
	t.set_stylebox("fill", "ProgressBar", fuellung(MANA))
	for c in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", c, box(Color(0, 0, 0, 0.3), Color.TRANSPARENT, 0, 5, 4))
		t.set_stylebox("scroll_focus", c, box(Color(0, 0, 0, 0.3), Color.TRANSPARENT, 0, 5, 4))
		for g in ["grabber", "grabber_highlight", "grabber_pressed"]:
			t.set_stylebox(g, c, box(EDGE, EDGE, 0, 5, 4))
	t.set_stylebox("slider", "HSlider", box(Color(0, 0, 0, 0.45), Color.TRANSPARENT, 0, 5, 4))
	for g in ["grabber_area", "grabber_area_highlight"]:
		t.set_stylebox(g, "HSlider", box(MANA, MANA, 0, 5, 4))
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		t.set_stylebox(st, "CheckBox", StyleBoxEmpty.new())
	t.set_constant("h_separation", "CheckBox", 8)
	_themes.append(weakref(t))
	_faerbe(t)
	return t


static func _faerbe(t: Theme) -> void:
	for c in ["Button", "OptionButton", "Platz", "Leise", "CheckBox"]:
		t.set_color("font_color", c, TEXT)
		t.set_color("font_hover_color", c, MANA_LIGHT)
		t.set_color("font_pressed_color", c, Color.WHITE)
		t.set_color("font_hover_pressed_color", c, Color.WHITE)
		t.set_color("font_focus_color", c, TEXT)
		t.set_color("font_disabled_color", c, Color(TEXT, 0.4))
	t.set_color("font_color", "Label", TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", Color(TEXT, 0.45))
	t.set_color("caret_color", "LineEdit", GOLD)
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_color", "TooltipLabel", TEXT)
	for k in [["TooltipPanel", "panel", BASALT, EDGE], ["PopupMenu", "panel", BASALT, EDGE], ["PopupMenu", "hover", MANA, MANA]]:
		var s: StyleBoxFlat = t.get_stylebox(k[1], k[0])
		s.bg_color = k[2]
		s.border_color = k[3]
	for c in ["VScrollBar", "HScrollBar"]:
		for g in ["grabber", "grabber_highlight", "grabber_pressed"]:
			(t.get_stylebox(g, c) as StyleBoxFlat).bg_color = EDGE if g == "grabber" else GOLD
	(t.get_stylebox("grabber_area", "HSlider") as StyleBoxFlat).bg_color = MANA
	(t.get_stylebox("grabber_area_highlight", "HSlider") as StyleBoxFlat).bg_color = MANA
	(t.get_stylebox("separator", "HSeparator") as StyleBoxTexture).modulate_color = GOLD
	(t.get_stylebox("fill", "ProgressBar") as StyleBoxTexture).modulate_color = MANA
	var an: Texture2D = _bild("haken_an")
	var aus: Texture2D = _bild("haken_aus")
	for n in ["checked", "checked_disabled", "radio_checked"]:
		t.set_icon(n, "CheckBox", an)
	for n in ["unchecked", "unchecked_disabled", "radio_unchecked"]:
		t.set_icon(n, "CheckBox", aus)
	for n in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(n, "HSlider", an)
