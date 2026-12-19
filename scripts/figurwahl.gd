extends HBoxContainer
## Auswahl der spielbaren Figur: eine Karte je Figur mit Bild, Name und Perk (data/charaktere.json).
## Benutzt im Hauptmenü und im Pausenmenü. gewaehlt(key) meldet die Wahl.
const Style := preload("res://scripts/style.gd")

signal gewaehlt(key: String)

var aktuell := ""
var _karten := {}       # key -> Button


func _init(start: String = "") -> void:
	aktuell = Defs.figur(start)
	add_theme_constant_override("separation", 8)
	alignment = BoxContainer.ALIGNMENT_CENTER
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _ready() -> void:
	var group := ButtonGroup.new()
	for key in Defs.charakter_order:
		var d: Dictionary = Defs.charaktere[key]
		var pk: Dictionary = d.get("perk", {})
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(150, 0)
		b.button_pressed = key == aktuell
		b.tooltip_text = str(d.get("text", ""))
		b.add_theme_stylebox_override("pressed", Style.box(Style.MANA.darkened(0.55), Style.GOLD, 2, 8, 6))
		b.add_theme_stylebox_override("hover_pressed", Style.box(Style.MANA.darkened(0.45), Style.GOLD, 2, 8, 6))
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
		v.add_theme_constant_override("separation", 2)
		b.add_child(v)
		var bild := TextureRect.new()
		bild.texture = Icons.portrait(str(d.get("bild", key)))
		bild.custom_minimum_size = Vector2(0, 104)
		bild.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bild.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		bild.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(bild)
		_text(v, str(d.get("name", key)), 18, Color.WHITE)
		_text(v, str(pk.get("name", "")), 14, Style.GOLD)
		_text(v, str(pk.get("text", "")), 11, Color(Style.TEXT, 0.85))
		b.toggled.connect(func(on: bool):
			if on and key != aktuell:
				aktuell = key
				gewaehlt.emit(key))
		add_child(b)
		_karten[key] = b
	# Höhe der Karten nach dem Inhalt richten
	await get_tree().process_frame
	var h := 0.0
	for b in _karten.values():
		h = maxf(h, b.get_child(0).get_combined_minimum_size().y + 12)
	for b in _karten.values():
		b.custom_minimum_size.y = h


func _text(parent: Control, t: String, size_px: int, col: Color) -> void:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size.x = 138
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
