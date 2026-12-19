extends Control
## Schwebende Teilchen um offene Fenster und über ganze Bilder (Menü, Ladebildschirm), passend zum Zeitalter:
## Pollen, Holzstaub, Dampf und Glut, Stromfunken, Mana, Sterne. Alles wird aus der Zeit gerechnet, nichts gespeichert.
const Style := preload("res://scripts/style.gd")

var ziele: Callable            # -> Array[Rect2]: um diese Kästen; leer = ganze Fläche
var dichte := 1.0
var _punkt: Texture2D
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = m
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.18, 0.45, 1.0])
	g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.2), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	_punkt = t


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	_t += dt
	queue_redraw()


static func _z(i: int, k: int) -> float:
	return fposmod(sin(i * 127.1 + k * 311.7) * 43758.5453, 1.0)


func _draw() -> void:
	if ziele.is_valid():
		for r in ziele.call():
			_um(r)
	else:
		_flaeche(int(80 * dichte))


func _p(p: Vector2, r: float, c: Color) -> void:
	draw_texture_rect(_punkt, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, c)


func _stern(p: Vector2, r: float, c: Color) -> void:
	_p(p, r, c)
	draw_texture_rect(_punkt, Rect2(p - Vector2(r * 2.6, r * 0.28), Vector2(r * 5.2, r * 0.56)), false, c)
	draw_texture_rect(_punkt, Rect2(p - Vector2(r * 0.28, r * 2.6), Vector2(r * 0.56, r * 5.2)), false, c)


## Teilchen lösen sich vom Rand eines Fensters
func _um(r: Rect2) -> void:
	var l := Style.look
	var c := Style.funke()
	var n := int(clampf((r.size.x + r.size.y) / 60.0, 6, 34) * [0.5, 0.4, 0.7, 0.6, 1.3, 1.2][l])
	var um := 2.0 * (r.size.x + r.size.y)
	for i in n:
		var d := 2.2 + 2.6 * _z(i, 1)
		var lauf := _t / d + _z(i, 2)
		var runde := int(lauf)
		var u := lauf - runde
		var s := _z(i + runde * 37, 3) * um
		var p := r.position
		var aus := Vector2.UP
		if s < r.size.x:
			p += Vector2(s, 0)
		elif s < r.size.x + r.size.y:
			p += Vector2(r.size.x, s - r.size.x); aus = Vector2.RIGHT
		elif s < 2.0 * r.size.x + r.size.y:
			p += Vector2(s - r.size.x - r.size.y, r.size.y); aus = Vector2.DOWN
		else:
			p += Vector2(0, s - 2.0 * r.size.x - r.size.y); aus = Vector2.LEFT
		var a := sin(PI * u)
		var wack := Vector2(sin(_t * 1.3 + i), cos(_t * 1.1 + i * 2.0)) * 6.0
		match l:
			0, 1:
				_p(p + aus * u * 18.0 + wack + Vector2(0, u * 14.0), 2.5 + 2.0 * _z(i, 5), Color(c, a * 0.55))
			2:
				_p(p + Vector2(wack.x, -u * 46.0), 3.0 + u * 10.0, Color(c, a * 0.16))
				_p(p + Vector2(wack.x * 1.6, -u * 60.0), 2.4, Color(c, a * 0.9))
			3:
				if u < 0.16:
					var q := p
					for k in 4:
						var w := q + aus.rotated((_z(i + runde, 10 + k) - 0.5) * 2.4) * 7.0
						draw_line(q, w, Color(c, 0.9 - u * 5.0), 1.6)
						q = w
					_p(p, 8.0, Color(c, 0.7))
			4:
				_p(p + aus * u * 10.0 + wack + Vector2(0, -u * 54.0), 3.0 + 3.0 * _z(i, 5), Color(c, a * 0.85))
			5:
				_stern(p + aus * 8.0 * u + wack * 0.4, 3.0 + 4.0 * _z(i, 5) * a, Color(c, a))


## Teilchen über ein ganzes Bild
func _flaeche(n: int) -> void:
	var l := Style.look
	var c := Style.funke()
	var k := size.y / 900.0
	for i in n:
		var tief := 0.35 + 0.65 * _z(i, 4)
		var v := (8.0 + 22.0 * _z(i, 1)) * tief
		var x := fposmod(_z(i, 2) * size.x + sin(_t * 0.35 + i) * 50.0 * k + _t * (12.0 if l <= 1 else 4.0) * tief, size.x)
		var y := _z(i, 3) * size.y
		var hoch := l >= 2
		y = fposmod(y + _t * v * (-1.0 if hoch else 0.35) * k, size.y)
		var a := sin(PI * y / size.y) * (0.35 + 0.65 * (0.5 + 0.5 * sin(_t * (0.8 + _z(i, 6)) + i * 3.0)))
		var r := (2.0 + 5.0 * _z(i, 5) * tief) * k
		if l == 5 and i % 3 == 0:
			_stern(Vector2(x, y * 0.6), r, Color(c, a))
		elif l == 3 and i % 2 == 0:
			_p(Vector2(x, size.y * (0.45 + 0.5 * _z(i, 3)) + sin(_t * 0.9 + i) * 20.0), r, Color("#d8ff8a", a))     # Glühwürmchen
		else:
			_p(Vector2(x, y), r, Color(c, a * (0.8 if l >= 2 else 0.6)))
	if l == 5:        # ab und zu eine Sternschnuppe
		var runde := int(_t / 5.0)
		var u := (_t - runde * 5.0) / 0.9
		if u < 1.0:
			var p0 := Vector2(size.x * (0.35 + 0.6 * _z(runde, 7)), size.y * 0.3 * _z(runde, 8))
			var p := p0 + Vector2(-380, 170) * u * k
			for q in 14:
				_p(p + Vector2(380, -170).normalized() * q * 9.0 * k, (5.0 - q * 0.3) * k, Color(c, sin(PI * u) * (1.0 - q / 14.0)))
