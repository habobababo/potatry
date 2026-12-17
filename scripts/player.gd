extends Node2D
## Spieler: kleine Kartoffel mit Rückentriebwerk. Position = Füße (unten Mitte), in Pixeln.
## Der lokale Spieler bewegt sich selbst; andere Spieler werden zu ihrer gemeldeten Position geglättet.

const CELL := 2
const HALF_W := 4.0
const HEIGHT := 15.0
const SPEED := 120.0
const GRAVITY := 900.0
const JUMP := 270.0
const JET := 1500.0
const JET_MAX := 1.6

var peer_id := 1
var pname := "Knolle"
var is_local := false
var world: Node2D
var game: Node2D
var vel := Vector2.ZERO
var on_ground := false
var jet := JET_MAX
var flags := 0           # 1 = saugt, 2 = sprüht, 4 = Triebwerk, 8 = schaut links, 16 = schläft, 32 = Waffe
var hp := 100.0
var max_hp := 100.0
var sleeping_bed := 0    # Maschinen-ID des Betts, in dem man liegt
var weapon := ""         # gezogene Waffe (Anzeige)
var hurt_t := 0.0
var light: PointLight2D
var aim := Vector2.ZERO  # Weltposition (Pixel)
var spray_color := Color.WHITE
var target := Vector2.ZERO
var body_color := Color("#c8964f")
var _font: Font
var _t := 0.0


func _ready() -> void:
	z_index = 4
	_font = ThemeDB.fallback_font
	var h := float((peer_id * 37) % 100) / 100.0
	body_color = Color("#c8964f") if peer_id == 1 else Color.from_hsv(0.06 + h * 0.08, 0.45 + h * 0.2, 0.62 + h * 0.2)
	target = position
	light = PointLight2D.new()
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	g.width = 128
	g.height = 128
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 0.95, 0.8, 1))
	gr.set_color(1, Color(1, 0.9, 0.7, 0))
	g.gradient = gr
	light.texture = g
	light.texture_scale = 1.6
	light.energy = 0.0
	light.position = Vector2(0, -8)
	light.blend_mode = Light2D.BLEND_MODE_ADD
	add_child(light)


func set_hp(v: float) -> void:
	if v < hp - 0.5:
		hurt_t = 0.35
	hp = v


func _physics_process(dt: float) -> void:
	_t += dt
	hurt_t = maxf(0.0, hurt_t - dt)
	if sleeping_bed != 0:
		flags |= 16
		if is_local and get_viewport().gui_get_focus_owner() == null:
			if Input.is_action_just_pressed("links") or Input.is_action_just_pressed("rechts") or Input.is_action_just_pressed("springen"):
				game.wake_up()
		if not is_local:
			position = position.lerp(target, clampf(dt * 15.0, 0.0, 1.0))
		queue_redraw()
		return
	flags &= ~16
	if not is_local:
		position = position.lerp(target, clampf(dt * 15.0, 0.0, 1.0))
		if position.distance_to(target) > 120.0:
			position = target
		queue_redraw()
		return
	if world == null or world.cells.is_empty():
		return
	var ui_block := get_viewport().gui_get_focus_owner() is LineEdit
	var dir := 0.0
	if not ui_block:
		dir = Input.get_axis("links", "rechts")
	var in_liquid := _in_liquid()
	vel.x = move_toward(vel.x, dir * SPEED * (0.6 if in_liquid else 1.0), 1400.0 * dt)
	if dir < 0:
		flags |= 8
	elif dir > 0:
		flags &= ~8
	var g := GRAVITY * (0.35 if in_liquid else 1.0)
	vel.y += g * dt
	flags &= ~4
	if not ui_block and Input.is_action_pressed("springen"):
		if on_ground and Input.is_action_just_pressed("springen"):
			vel.y = -JUMP
		elif jet > 0.0 and not on_ground:
			vel.y -= JET * dt
			jet -= dt
			flags |= 4
		elif in_liquid:
			vel.y = -110.0
	if on_ground:
		jet = minf(JET_MAX, jet + dt * 2.0)
	vel.y = clampf(vel.y, -320.0, 520.0)
	if in_liquid:
		vel.y = clampf(vel.y, -160.0, 160.0)
	_move(dt)
	_ride_band(dt)
	queue_redraw()


## Auf einem Förderband fährt man mit
func _ride_band(dt: float) -> void:
	if not on_ground:
		return
	var cx := int(floor(position.x / CELL))
	var cy := int(floor((position.y + 1.0) / CELL))
	if not world.inside(cx, cy):
		return
	var o: int = world.owner_map[cy * world.W + cx]
	if o == 0:
		return
	var m: Dictionary = world.machines.list.get(o, {})
	if m.is_empty() or m.beh != "band":
		return
	var np := position + Vector2(m.dir * world.machines.band_speed(m) * 60.0 * CELL * dt, 0)
	if not _blocked(np):
		position = np


func _in_liquid() -> bool:
	var cx := int(floor(position.x / CELL))
	var cy := int(floor((position.y - HEIGHT * 0.5) / CELL))
	return world.is_liquid(cx, cy)


func _blocked(p: Vector2) -> bool:
	var x0 := int(floor((p.x - HALF_W) / CELL))
	var x1 := int(floor((p.x + HALF_W - 0.01) / CELL))
	var y0 := int(floor((p.y - HEIGHT) / CELL))
	var y1 := int(floor((p.y - 0.01) / CELL))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if world.is_solid_player(x, y):
				return true
	return false


func _move(dt: float) -> void:
	# falls im Boden steckend: nach oben schieben
	if _blocked(position):
		for k in 40:
			position.y -= CELL
			if not _blocked(position):
				break
	var dx := vel.x * dt
	var steps := int(ceil(absf(dx) / 1.5))
	for s in steps:
		var sx := dx / steps
		var np := position + Vector2(sx, 0)
		if not _blocked(np):
			position = np
			continue
		var climbed := false
		if on_ground:
			for up in [2.0, 4.0, 6.0]:
				var cp := np - Vector2(0, up)
				if not _blocked(cp):
					position = cp
					climbed = true
					break
		if not climbed:
			vel.x = 0
			break
	var dy := vel.y * dt
	steps = int(ceil(absf(dy) / 1.5))
	on_ground = false
	for s in steps:
		var np := position + Vector2(0, dy / steps)
		if _blocked(np):
			if vel.y > 0:
				on_ground = true
			vel.y = 0
			break
		position = np
	if not on_ground and vel.y >= 0 and _blocked(position + Vector2(0, 1)):
		on_ground = true
	position.x = clampf(position.x, 8.0, world.W * CELL - 8.0)
	position.y = maxf(position.y, -200.0)


func hand_pos() -> Vector2:
	return position + Vector2(0, -HEIGHT * 0.55)


func _draw() -> void:
	var facing := -1.0 if flags & 8 else 1.0
	if flags & 16:
		# schläft: liegt quer, Zzz
		draw_set_transform(Vector2(0, -4), PI * 0.5 * facing, Vector2.ONE)
		_draw_body(Vector2(0, 0), facing, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var z := fmod(_t, 2.0)
		draw_string(_font, Vector2(6 + z * 3, -10 - z * 6), "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 6 + int(z * 2), Color(1, 1, 1, 1.0 - z * 0.5))
		draw_string(_font, Vector2(-30, -HEIGHT + 2), pname, HORIZONTAL_ALIGNMENT_CENTER, 60, 6, Color(1, 1, 1, 0.85))
		return
	var bob := sin(_t * 12.0) * 0.6 if absf(vel.x) > 10 else 0.0
	var c := Vector2(0, -HEIGHT * 0.5 + bob)
	# Strahl
	if flags & 3:
		var hand := Vector2(0, -HEIGHT * 0.55)
		var a := aim - position
		var col := Color(0.5, 0.9, 1.0, 0.5) if flags & 1 else Color(spray_color, 0.7)
		draw_line(hand, a, col, 1.0)
		if flags & 1:
			draw_arc(a, 8.0 + sin(_t * 20.0), 0, TAU, 16, Color(0.6, 0.95, 1.0, 0.6), 1.0)
	# Triebwerksflamme
	if flags & 4:
		var fl := 4.0 + randf() * 4.0
		draw_colored_polygon(PackedVector2Array([Vector2(-3 * facing, -6), Vector2(-1 * facing, -6), Vector2(-2 * facing, -6 + fl)]), Color(1.0, 0.6, 0.15))
	_draw_body(c, facing, false)
	# Waffe in der Hand
	if flags & 32 and weapon != "":
		var hand := Vector2(0, -HEIGHT * 0.55)
		var ad := (aim - (position + hand)).normalized() if aim != Vector2.ZERO else Vector2(facing, 0)
		var tex: Texture2D = Icons.weapon(weapon)
		draw_set_transform(hand + ad * 6.0, ad.angle() + PI * 0.25, Vector2(0.4, 0.4))
		draw_texture(tex, -tex.get_size() * 0.5)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		_draw_tube(facing)
	# Lebensbalken
	if hp < max_hp - 0.5:
		var f := clampf(hp / max_hp, 0.0, 1.0)
		draw_rect(Rect2(-8, -HEIGHT - 10, 16, 2), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(-8, -HEIGHT - 10, 16 * f, 2), Color("#7fd16b") if f > 0.35 else Color("#e05a4a"))
	# Name
	draw_string(_font, Vector2(-30, -HEIGHT - 4), pname, HORIZONTAL_ALIGNMENT_CENTER, 60, 6, Color(1, 1, 1, 0.85))


func _draw_body(c: Vector2, facing: float, eyes_closed: bool) -> void:
	var col := body_color.lerp(Color(1, 0.2, 0.15), hurt_t * 2.0)
	var pts := PackedVector2Array()
	for k in 18:
		var a := TAU * k / 18.0
		var r := 1.0 + 0.07 * sin(a * 2.0 + 0.6)
		pts.append(c + Vector2(cos(a) * 5.5 * r, sin(a) * 7.8 * r))
	draw_colored_polygon(pts, col)
	draw_polyline(pts + PackedVector2Array([pts[0]]), col.darkened(0.35), 1.0)
	draw_circle(c + Vector2(-2.5, 3.5), 0.7, col.darkened(0.3))
	draw_circle(c + Vector2(2.0, 5.0), 0.6, col.darkened(0.3))
	# Augen
	for ex in [-1.5, 2.2]:
		var e := c + Vector2(ex * facing + facing, -2.5)
		if eyes_closed:
			draw_line(e - Vector2(1.3, 0), e + Vector2(1.3, 0), Color.BLACK, 0.8)
		else:
			draw_circle(e, 1.5, Color.WHITE)
			draw_circle(e + Vector2(0.6 * facing, 0.2), 0.75, Color.BLACK)


func _draw_tube(facing: float) -> void:
	var aim_dir := (aim - hand_pos()).normalized() if aim != Vector2.ZERO else Vector2(facing, 0)
	draw_line(Vector2(0, -HEIGHT * 0.55), Vector2(0, -HEIGHT * 0.55) + aim_dir * 6.0, Color("#9aa3b2"), 2.0)
