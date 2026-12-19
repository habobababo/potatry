extends Control
## Szenenbild mit Tiefe für das Hauptmenü: dasselbe Tal in sechs Zeitaltern. Maus oder rechter Stick bewegen den Blick.
const Style := preload("res://scripts/style.gd")
const Funken := preload("res://scripts/funken.gd")

var _bild: ColorRect
var _blick := Vector2.ZERO
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bild = ColorRect.new()
	_bild.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bild.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://grafik/buehne.gdshader")
	_bild.material = m
	add_child(_bild)
	add_child(Funken.new())
	zeige(Style.look)


func zeige(n: int) -> void:
	_bild.material.set_shader_parameter("bild", load("res://grafik/menue_%d.webp" % n))
	_bild.material.set_shader_parameter("tiefe", load("res://grafik/menue_%d_tiefe.webp" % n))


func _process(dt: float) -> void:
	_t += dt
	var v := get_viewport().get_visible_rect().size
	var ziel := ((get_local_mouse_position() / v) - Vector2(0.5, 0.5)).clamp(Vector2(-0.5, -0.5), Vector2(0.5, 0.5))
	if Defs.pad.active:
		ziel = Defs.pad.stick(true) * 0.5
	ziel += Vector2(sin(_t * 0.17), cos(_t * 0.13)) * 0.22
	_blick = _blick.lerp(ziel, 1.0 - exp(-dt * 2.5))
	_bild.material.set_shader_parameter("blick", _blick * Vector2(0.034, 0.022))
	_bild.material.set_shader_parameter("groesse", size)
	_bild.material.set_shader_parameter("zoom", 1.06 + 0.012 * sin(_t * 0.11))
