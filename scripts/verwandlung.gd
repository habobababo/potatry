extends Control
## Aufstieg in ein neues Zeitalter: Eine Lichtwelle läuft über den Schirm und lässt die Oberfläche hinter sich neu wachsen,
## dazu das Banner mit dem Namen. Danach räumt sie sich selbst weg.
const Style := preload("res://scripts/style.gd")

var neu := 0
var _t := 0.0
var _getauscht := false
var _welle: ColorRect
var _banner: PanelContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_welle = ColorRect.new()
	_welle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_welle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://grafik/ui_welle.gdshader")
	m.set_shader_parameter("farbe", Color(Style.ZEITALTER[neu].funke))
	_welle.material = m
	add_child(_welle)
	Net.klang.spiele("aufstieg")


func _process(dt: float) -> void:
	_t += dt
	_welle.material.set_shader_parameter("t", clampf(_t / 2.4, 0.0, 1.0))
	_welle.material.set_shader_parameter("seite", size.x / maxf(size.y, 1.0))
	if _t > 1.15 and not _getauscht:
		_getauscht = true
		Style.setze(neu)
		_baue_banner()
	if _banner:
		var a := smoothstep(1.2, 1.7, _t) * (1.0 - smoothstep(5.6, 6.4, _t))
		_banner.modulate.a = a
		_banner.pivot_offset = _banner.size * 0.5
		_banner.scale = Vector2.ONE * (0.8 + 0.2 * ease(clampf((_t - 1.15) / 0.5, 0.0, 1.0), 0.3))
	if _t > 6.5:
		queue_free()


func _baue_banner() -> void:
	var z: Dictionary = Style.ZEITALTER[neu]
	_banner = PanelContainer.new()
	_banner.add_theme_stylebox_override("panel", Style.kasten("fenster"))
	_banner.material = Style.stoff("fenster")
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.custom_minimum_size = Vector2(560, 170)
	_banner.set_anchors_preset(Control.PRESET_CENTER)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.grow_vertical = Control.GROW_DIRECTION_BOTH
	_banner.position.y = -90
	_banner.modulate.a = 0.0
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner.add_child(v)
	for q in [["Ein neues Zeitalter", 19, Style.TEXT], [str(z.name), 50, Style.GOLD], [str(z.text), 17, Color(Style.TEXT, 0.85)]]:
		var l := Label.new()
		l.text = q[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if q[1] > 18:
			Style.titel(l, q[1], q[2])
		else:
			l.add_theme_font_size_override("font_size", q[1])
			l.add_theme_color_override("font_color", q[2])
		v.add_child(l)
	add_child(_banner)
