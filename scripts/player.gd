extends Node2D
## Spieler: eine Kartoffel, die durch Mana erwacht ist. Wurzeln dienen als Beine und Arme.
## Position = Füße (unten Mitte), in Pixeln. Mit den Armen kann sie sich an mehreren Punkten
## festhalten und schwingen. Der lokale Spieler bewegt sich selbst; andere werden geglättet.

const CELL := 2
const HALF_W := 4.0
const HEIGHT := 15.0
const SPEED := 105.0
const GRAVITY := 900.0
const JUMP := 300.0            # gut drei Körperhöhen (rund 50 Pixel)
const ACC_GROUND := 900.0
const ACC_AIR := 330.0
const ACC_SWING := 430.0
const BRAKE := 1000.0
const ROOT_STIFF := 240.0      # Zugkraft je Pixel Dehnung
const REEL := 115.0            # Einholen in Pixel/s
const ROLL_R := 6.8            # Halbmesser beim Rollen (Pixel)
const ROLL_MAX := 235.0
const ROLL_ACC := 200.0
const ROLL_HANG := 170.0       # Hangabtrieb bei 45 Grad
const ROOT_SPEED := 900.0      # so schnell schießt eine Wurzel heraus
const CLIMB := 120.0           # frei klettern an Wurzeln (Pixel/s)
const CLIMB_ACC := 1100.0

# Farben der Manaknolle (POTATUM)
const SKIN := Color("#96683a")
const SKIN_DARK := Color("#624226")
const FLESH := Color("#fde080")
const MANA := Color("#1fbecc")
const MANA_DEEP := Color("#186888")
const MANA_LIGHT := Color("#befffa")
const ROOT := Color("#b5854f")
const ROOT_DARK := Color("#5e3f24")

var peer_id := 1
var pname := "Knolle"
var is_local := false
var world: Node2D
var game: Node2D
var vel := Vector2.ZERO
var on_ground := false
var hover := 0.0         # verbleibende Schwebezeit (s)
var flags := 0           # 1 = hackt, 2 = schüttet, 4 = schwebt, 8 = schaut links, 16 = schläft, 32 = Waffe
var hp := 100.0
var max_hp := 100.0
var sleeping_bed := 0    # Maschinen-ID des Betts, in dem man liegt
var weapon := ""         # gezogene Waffe (Anzeige)
var pick := "holz"       # Spitzhacke (Anzeige)
var roots: Array = []    # Wurzelarme: {p: Anker (Pixel), len: Länge, t: 0..1 ausgefahren}
var hurt_t := 0.0
var atk_t := 9.0          # Sekunden seit dem letzten Angriff
var atk_key := ""
var atk_side := 1.0      # Hiebe kommen abwechselnd von oben und unten
var light: PointLight2D
var aim := Vector2.ZERO  # Weltposition (Pixel)
var spray_color := Color.WHITE
var target := Vector2.ZERO
var mana_color := MANA
var figur := ""           # Schlüssel aus Defs.charaktere ("" = Startfigur)
var schild := false      # Basaltpanzer: Kristallschild steht (vom Host)
var stufe := 1           # Stufe des Spielers (vom Host, scripts/held.gd)
var root_col := ROOT
var _label: Node2D
var _xf := Transform2D.IDENTITY   # Körper-Transformation (Quetschen, Liegen)
var _label_y := -HEIGHT - 7.0
var root_dark := ROOT_DARK
var _font: Font
var _t := 0.0
var _coyote := 0.0
var _jump_buf := 0.0
var _squash := 0.0
var _walk := 0.0
var _miss := {}          # Fehlschuss: {p, t}
var _last_x := 0.0
var rolling := false      # eingerollt (Knolle immer, später mit Umschalt)
var druckt := 0.0         # so lange (s) drückt man rollend schon gegen ein Hindernis
var _rot := 0.0
var _ram_cd := 0.0
var _gibt_nach := 0.0     # so lange gilt das Hindernis noch als weggedrückt (Antwort des Hosts abwarten)
var _speed_x := 0.0
var _auto_cd := 0.0       # Wartezeit bis zum nächsten selbst gesetzten Griff


func _ready() -> void:
	z_index = 4
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_figur(figur)
	# Schrift bleibt scharf (eigener Knoten ohne Glättung)
	_label = Node2D.new()
	_label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_label.draw.connect(_draw_label)
	add_child(_label)
	_font = ThemeDB.fallback_font
	if peer_id != 1:
		# Mitspieler erkennt man an der Farbe ihres Manas
		mana_color = Color.from_hsv(float((peer_id * 37) % 100) / 100.0, 0.72, 0.95)
	target = position
	light = PointLight2D.new()
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	g.width = 128
	g.height = 128
	var gr := Gradient.new()
	gr.set_color(0, Color(0.95, 1.0, 0.95, 1))
	gr.set_color(1, Color(0.5, 0.95, 1.0, 0))
	gr.add_point(0.45, Color(0.62, 0.85, 0.85, 0.5))
	g.gradient = gr
	light.texture = g
	light.texture_scale = 3.4
	light.energy = 0.0
	light.position = Vector2(0, -8)
	light.blend_mode = Light2D.BLEND_MODE_ADD
	add_child(light)


func set_figur(key: String) -> void:
	figur = Defs.figur(key)
	var c := Color.from_string(str(Defs.charaktere.get(figur, {}).get("wurzel", "")), ROOT)
	root_col = c
	root_dark = c.darkened(0.48)
	queue_redraw()


func set_hp(v: float) -> void:
	if v < hp - 0.5:
		hurt_t = 0.35
	hp = v


func _physics_process(dt: float) -> void:
	_t += dt
	atk_t += dt
	hurt_t = maxf(0.0, hurt_t - dt)
	_squash = move_toward(_squash, 0.0, dt * 2.5)
	_speed_x = lerpf(_speed_x, (position.x - _last_x) / maxf(dt, 0.001), 0.3)
	_last_x = position.x
	_walk += absf(_speed_x) * dt * 0.22
	_rot = fposmod(_rot + _speed_x * dt / ROLL_R, TAU) if flags & 64 else 0.0
	for r in roots:
		r.t = minf(1.0, r.t + dt * ROOT_SPEED / maxf(20.0, r.p.distance_to(hand_pos())))
	if not _miss.is_empty():
		_miss.t -= dt * 3.5
		if _miss.t <= 0.0:
			_miss = {}
	if sleeping_bed != 0:
		flags |= 16
		roots.clear()
		if is_local and get_viewport().gui_get_focus_owner() == null:
			if Input.is_action_just_pressed("links") or Input.is_action_just_pressed("rechts") or Input.is_action_just_pressed("springen") or Input.is_action_just_pressed("hoch"):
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
	var ui_block: bool = get_viewport().gui_get_focus_owner() is LineEdit or Defs.pad.blocks()
	var dir := 0.0 if ui_block else signf(Input.get_axis("links", "rechts"))
	var up := not ui_block and Input.is_action_pressed("hoch")
	var down := not ui_block and Input.is_action_pressed("runter")
	var jump_now := not ui_block and Input.is_action_just_pressed("springen")
	var jump_held := not ui_block and (Input.is_action_pressed("springen") or (up and roots.is_empty()))
	if up and roots.is_empty() and Input.is_action_just_pressed("hoch"):
		jump_now = true
	if not ui_block and not roots.is_empty():
		# linker Stick: nur an Wurzeln hoch und runter, sonst würde Hochdrücken springen
		var sy: float = Defs.pad.stick(false).y
		up = up or sy < -0.5
		down = down or sy > 0.5
	var kugel: bool = game.evo.regeln >= 2 and game.evo.stufe < 1
	if kugel:
		rolling = true
	else:
		# unter niedriger Decke bleibt man nicht stecken: Körper und Kugel sind gleich groß
		rolling = game.evo.regeln >= 2 and roots.is_empty() and not ui_block and (Input.is_action_pressed("rollen") or game.tool == "" and Defs.pad.active and Input.is_joy_button_pressed(0, JOY_BUTTON_B)) and (dir != 0.0 or rolling and absf(vel.x) > 40.0) and not flags & (1 | 2 | 32)
	if rolling:
		flags |= 64
	else:
		flags &= ~64
	if not game.evo.springt():
		jump_now = false
	if Defs.pad.stick(false).y > 0.5 and not ui_block:
		down = true
	if _im_korb(dt, dir, up or jump_held, down):
		queue_redraw()
		return
	if game.zug.faehrt(self, jump_now):
		queue_redraw()
		return
	_step(dt, dir, up, down, jump_now, jump_held)
	queue_redraw()


const KORB_TEMPO := 240.0      # Pixel/s: 120 Zellen je Sekunde

## Im Förderkorb: hoch oder springen fährt hinauf, runter fährt hinab, sonst hält er. Zur Seite steigt man aus.
func _im_korb(dt: float, dir: float, up: bool, down: bool) -> bool:
	var m: Dictionary = world.machines.at_cell(int(floor(position.x / CELL)), int(floor((position.y - 1.0) / CELL)))
	if m.is_empty() or m.type != "foerderkorb" or not game.evo.arme() or sleeping_bed != 0:
		return false
	release_roots()
	flags &= ~(4 | 64 | 128)
	if dir != 0.0:
		flags = flags & ~8 if dir > 0.0 else flags | 8
	vel = Vector2(dir * SPEED * 0.7, (-KORB_TEMPO if up else 0.0) + (KORB_TEMPO if down else 0.0))
	hover = Defs.hover_time(game.tier)
	_runter = down
	_move(dt)
	return true


## Ein Physikschritt des eigenen Spielers
func _step(dt: float, dir: float, up: bool, down: bool, jump_now: bool, jump_held: bool) -> void:
	var in_liquid := _in_liquid()
	var hanging := not roots.is_empty()
	var top: float = SPEED * (0.6 if in_liquid else 1.0) * (1.0 + (game.held.mein_wert("tempo") if game and game.held else 0.0))
	if dir < 0:
		flags |= 8
	elif dir > 0:
		flags &= ~8
	# waagrecht: Trägheit statt Sofortstopp, Schwung bleibt in der Luft erhalten
	_ram_cd -= dt
	_gibt_nach -= dt
	if rolling:
		_roll(dt, dir, down, in_liquid)
	elif hanging and (dir != 0.0 or up or down):
		pass                       # frei klettern: siehe _climb
	elif on_ground:
		if dir != 0.0:
			vel.x = move_toward(vel.x, dir * top, ACC_GROUND * dt)
		else:
			vel.x = move_toward(vel.x, 0.0, BRAKE * dt)
	elif dir != 0.0 and (signf(vel.x) != dir or absf(vel.x) < (top * 2.6 if hanging else top)):
		vel.x += dir * (ACC_SWING if hanging else ACC_AIR) * dt
	vel.y += GRAVITY * world.schwere * (0.35 if in_liquid else 1.0) * dt
	# springen: kurz nach der Kante und kurz vor der Landung zählt der Druck noch
	_coyote = 0.09 if on_ground else maxf(0.0, _coyote - dt)
	_jump_buf = 0.1 if jump_now else maxf(0.0, _jump_buf - dt)
	flags &= ~(4 | 128)
	if _jump_buf > 0.0 and hanging:
		# loslassen: Schwung mitnehmen
		release_roots()
		hanging = false
		vel.y = minf(vel.y, 0.0) - (JUMP if on_ground else JUMP * 0.6)
		_jump_buf = 0.0
		_coyote = 0.0
	elif _jump_buf > 0.0 and _coyote > 0.0:
		vel.y = -JUMP
		_jump_buf = 0.0
		_coyote = 0.0
	elif in_liquid and (jump_held or up):
		vel.y = maxf(vel.y - 1500.0 * dt, -95.0)
	elif jump_held and not on_ground and not hanging and hover > 0.0 and vel.y > -20.0:
		# schweben (schaltet die Mutterpotato frei): hält die Höhe und steigt sacht
		vel.y = move_toward(vel.y, -26.0, 2400.0 * dt)
		if game.sterne.daheim():
			hover -= dt            # Manaschub: auf fremden Planeten geht er nicht aus
		flags |= 4
	elif jump_held and not on_ground and not hanging and vel.y > 0.0 and game.antrieb.gleitet():
		# Blattkrone: langsam sinken und dabei weit kommen
		vel.y = move_toward(vel.y, minf(vel.y, 42.0), 2600.0 * dt)
		flags |= 128
	elif not jump_held and not hanging and vel.y < -70.0 and vel.y > -JUMP:
		vel.y += GRAVITY * world.schwere * 1.1 * dt        # Taste losgelassen: kürzerer Sprung
	if on_ground or hanging:
		hover = Defs.hover_time(game.tier) if game else 0.0
	if hanging:
		_climb(dt, dir, up, down)
		_pull_roots(dt, up, down)
	vel = vel.limit_length(620.0)
	if in_liquid:
		vel.y = clampf(vel.y, -160.0, 130.0)
		vel.x *= 1.0 - 1.5 * dt
	_runter = down
	_move(dt)


## Rollen: Schwung statt Schritt. Hänge beschleunigen, wer gegen lockere Erde rollt, gräbt einen Gang.
func _roll(dt: float, dir: float, down: bool, in_liquid: bool) -> void:
	if on_ground:
		var hang := clampf((_ground_y(position.x + 7.0) - _ground_y(position.x - 7.0)) / 14.0, -1.0, 1.0)
		vel.x += (dir * ROLL_ACC * (1.8 if dir * vel.x < 0.0 else 1.0) + hang * ROLL_HANG) * dt
		vel.x = move_toward(vel.x, 0.0, (22.0 if dir != 0.0 else 55.0) * dt)
	else:
		vel.x += dir * 130.0 * dt
	var top := ROLL_MAX * (0.5 if in_liquid else 1.0)
	vel.x = clampf(vel.x, -top, top)
	var d := signf(dir if dir != 0.0 else vel.x)
	if d == 0.0 or not (_blocked(position + Vector2(d * 2.0, -4.0)) or down and dir != 0.0 and on_ground):
		druckt = 0.0
		return
	druckt = druckt + dt if dir != 0.0 else 0.0
	if _ram_cd <= 0.0 and (absf(vel.x) > 80.0 or druckt > 0.3):
		_ram_cd = 0.11
		if game.evo.ramme(self, int(d), down):
			vel.x = d * maxf(absf(vel.x) * 0.8, 45.0)
			_gibt_nach = 0.3


## Boden unter x, von knapp über der Figur aus gesucht (Pixel)
func _ground_y(x: float) -> float:
	var cx := int(floor(x / CELL))
	var y0 := int(floor(position.y / CELL)) - 5
	for k in 10:
		if world.is_solid_player(cx, y0 + k):
			return (y0 + k) * CELL
	return (y0 + 10) * CELL


# ---------------------------------------------------------------- Wurzelarme

var _runter := false         # S gedrückt: durch Bänder fallen


func root_range() -> float:
	return Defs.root_range(game.tier) * CELL


## Wurzel auf einen Punkt schießen. Ein Griff zu viel löst den ältesten; ein Schuss
## auf einen vorhandenen Griff löst nur diesen. Ergebnis: Meldung für den Spieler oder ""
func shoot_root(at: Vector2) -> String:
	if sleeping_bed != 0:
		return ""
	for r in roots:
		if r.p.distance_to(at) < 9.0:
			roots.erase(r)
			return ""
	var o := hand_pos()
	var d := (at - o).normalized()
	if d == Vector2.ZERO:
		d = Vector2.UP
	var reach := root_range()
	var s := 3.0
	while s < reach:
		var p := o + d * s
		var g: int = world.grip(int(floor(p.x / CELL)), int(floor(p.y / CELL)))
		if g == 1:
			if roots.size() >= int(game.fx("wurzeln", 3.0)):
				roots.pop_front()
			roots.append({"p": p, "len": maxf(10.0, s * 0.94), "t": 0.0})
			return ""
		if g == -1:
			_miss = {"p": p, "t": 1.0}
			return "Zu locker – Wurzeln halten nur an gewachsenem Boden."
		s += 1.0
	_miss = {"p": o + d * reach, "t": 1.0}
	return ""


func release_roots() -> void:
	roots.clear()


func _pull_roots(dt: float, up: bool, down: bool) -> void:
	var c := hand_pos()
	var k := 0
	while k < roots.size():
		var r: Dictionary = roots[k]
		var v: Vector2 = r.p - c
		var dist := v.length()
		# Griff weg (abgebaut) oder überdehnt
		if world.grip(int(floor(r.p.x / CELL)), int(floor(r.p.y / CELL))) != 1 or dist > root_range() * 1.35 + 20.0:
			roots.remove_at(k)
			continue
		k += 1
		if r.t < 1.0:
			continue
		if _klettert:
			# beim Klettern gibt jede Wurzel nach, hält aber höchstens so weit, wie sie reicht
			r.len = minf(dist, root_range())
		elif up:
			r.len = maxf(9.0, maxf(r.len - REEL * dt, dist - 14.0))
		elif down:
			r.len = minf(root_range(), r.len + REEL * 1.2 * dt)
		if dist <= r.len or dist < 0.01:
			continue
		var n := v / dist
		vel += n * (dist - r.len) * ROOT_STIFF * dt
		var out := vel.dot(n)
		if out < 0.0:
			vel -= n * out * minf(1.0, 16.0 * dt)
	# an mehreren Punkten gehalten pendelt man schneller aus
	if not _klettert:
		vel *= 1.0 - [0.0, 0.25, 2.2, 4.0][mini(roots.size(), 3)] * dt


var _klettert := false       # gerade Richtungstaste an den Wurzeln

## Frei an den Wurzeln bewegen: die Richtungstasten steuern direkt (auch gegen die Schwere),
## und die Knolle greift selbst nach neuen Halten in Laufrichtung. Ohne Taste hängt und pendelt man wie bisher.
func _climb(dt: float, dir: float, up: bool, down: bool) -> void:
	var iv := Vector2(dir, (1.0 if down else 0.0) - (1.0 if up else 0.0))
	_klettert = iv != Vector2.ZERO
	_auto_cd -= dt
	if not _klettert:
		return
	iv = iv.normalized()
	# Schwere aufheben (wurde in _step schon draufgerechnet) und zur Wunschgeschwindigkeit hinziehen
	vel.y -= GRAVITY * world.schwere * dt
	vel = vel.move_toward(iv * CLIMB * (0.6 if _in_liquid() else 1.0), CLIMB_ACC * dt)
	if _auto_cd <= 0.0:
		_auto_cd = 0.12
		_auto_root(iv)


## Hat man keinen Halt mehr vor sich, sucht die Knolle in Laufrichtung (eher nach oben) einen neuen Griff.
## Ist sie voll, lässt sie den Griff los, der am weitesten hinten liegt.
func _auto_root(iv: Vector2) -> void:
	var o := hand_pos()
	var reach := root_range()
	for r in roots:
		var v: Vector2 = r.p - o
		if v.length() > reach * 0.35 and v.normalized().dot(iv) > 0.3:
			return                 # vorne ist noch genug Halt
	var best := Vector2.INF
	var best_score := -INF
	for a in [0.0, -0.35, 0.35, -0.7, 0.7, -1.05, 1.05]:
		var d := iv.rotated(a)
		# beim Klettern zur Seite lieber oben greifen als unten
		if iv.y == 0.0:
			d = iv.rotated(-absf(a) * signf(iv.x)) if a != 0.0 else d
		var s := 4.0
		while s < reach:
			var p := o + d * s
			var g: int = world.grip(int(floor(p.x / CELL)), int(floor(p.y / CELL)))
			if g == 1:
				var score := s * d.dot(iv) - d.y * 6.0
				if s > 10.0 and score > best_score:
					best_score = score
					best = p
				break
			if g == -1:
				break
			s += 2.0
	if best == Vector2.INF:
		return
	for r in roots:
		if r.p.distance_to(best) < 9.0:
			return
	if roots.size() >= int(game.fx("wurzeln", 3.0)):
		# den Griff hinter uns loslassen
		var worst := 0
		var worst_dot := INF
		for k in roots.size():
			var dd: float = (roots[k].p - o).normalized().dot(iv)
			if dd < worst_dot:
				worst_dot = dd
				worst = k
		roots.remove_at(worst)
	roots.append({"p": best, "len": o.distance_to(best), "t": 0.0})


## Förderbänder tragen nur, wer von oben kommt. Von unten und von der Seite geht man hindurch, mit S lässt man sich fallen.
func _plattform(p: Vector2) -> bool:
	if _runter:
		return false
	var y := int(floor((p.y - 0.01) / CELL))
	if position.y > y * CELL + 0.01:
		return false               # Füße sind schon tiefer als die Oberkante
	for x in range(int(floor((p.x - HALF_W) / CELL)), int(floor((p.x + HALF_W - 0.01) / CELL)) + 1):
		if world.inside(x, y):
			var m: Dictionary = world.machines.at_cell(x, y)
			if not m.is_empty() and m.beh == "band" and m.y == y:
				return true
	return false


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


const RIESEL := 60.0 * CELL   # so schnell fällt loses Material (1 Zelle je Tick)

## Fällt unter der ganzen Figur gerade loses Material? (Ein schmaler Strahl bremst niemanden.)
func _boden_rieselt() -> bool:
	var y := int(floor((position.y + 1.0) / CELL))
	for x in range(int(floor((position.x - HALF_W) / CELL)), int(floor((position.x + HALF_W - 0.01) / CELL)) + 1):
		if not world.is_loose(x, y) or not world.rieselt(x, y):
			return false
	return true


func _move(dt: float) -> void:
	# falls im Boden steckend: zur nächsten freien Stelle schieben (erst oben, dann seitlich, dann unten),
	# nicht blind nach oben – in Höhlen ginge das sonst durch die Decke
	if _blocked(position):
		for k in range(1, 41):
			var found := false
			for d in [Vector2(0, -k), Vector2(-k, 0), Vector2(k, 0), Vector2(0, k)]:
				var cp: Vector2 = position + d * CELL
				if not _blocked(cp):
					position = cp
					found = true
					break
			if found:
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
		# kleine Stufen hinauf, in der Luft auch über Kanten; mit dem Kopf an einer Kante: leicht nach unten
		var nudges: Array = [-2.0, -4.0, -6.0] if on_ground else [-2.0, -4.0, 2.0, 4.0]
		for up in nudges:
			var cp := np + Vector2(0, up)
			if not _blocked(cp):
				position = cp
				climbed = true
				break
		if not climbed:
			# am Seil prallt man leicht ab, sonst bleibt man stehen
			if rolling:
				# lockere Erde gibt gleich nach, an allem anderen prallt man ab
				if _gibt_nach <= 0.0:
					vel.x = -vel.x * 0.35
			else:
				vel.x = -vel.x * 0.25 if not roots.is_empty() else 0.0
			break
	var riesel := RIESEL * (0.25 if world.leicht else 1.0)
	if vel.y > riesel and _boden_rieselt():
		vel.y = riesel             # rutscht der Boden weg, sinkt man mit ihm statt durch ihn hindurch
	var dy := vel.y * dt
	steps = int(ceil(absf(dy) / 1.5))
	var was_ground := on_ground
	var hops := 0.0
	on_ground = false
	for s in steps:
		var np := position + Vector2(0, dy / steps)
		if _blocked(np) or vel.y > 0.0 and _plattform(np):
			if vel.y > 0:
				on_ground = true
				if not was_ground:
					_squash = clampf(vel.y / 600.0, 0.0, 0.35)
					if rolling and vel.y > 190.0:
						hops = -vel.y * 0.32      # Knollen hüpfen nach
			vel.y = hops
			if hops < 0.0:
				on_ground = false
			break
		position = np
	if not on_ground and vel.y >= 0 and (_blocked(position + Vector2(0, 1)) or _plattform(position + Vector2(0, 1))):
		on_ground = true
	position.x = clampf(position.x, 8.0, world.W * CELL - 8.0)
	position.y = maxf(position.y, -200.0)


func hand_pos() -> Vector2:
	return position + Vector2(0, -HEIGHT * 0.55)


## Ankerpunkte fürs Netz
func root_points() -> PackedVector2Array:
	var out := PackedVector2Array()
	for r in roots:
		out.append(r.p)
	return out


func set_root_points(pts: PackedVector2Array) -> void:
	var old := roots
	roots = []
	for p in pts:
		var e := {"p": p, "len": 0.0, "t": 0.0}
		for o in old:
			if o.p == p:
				e = o
		roots.append(e)


# ---------------------------------------------------------------- Zeichnen

func _draw() -> void:
	var facing := -1.0 if flags & 8 else 1.0
	if flags & 16:
		# schläft: liegt quer, Zzz
		_xf = Transform2D(PI * 0.5 * facing, Vector2.ONE, 0.0, Vector2(0, -4))
		draw_set_transform_matrix(_xf)
		_draw_body(Vector2.ZERO, facing, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var z := fmod(_t, 2.0)
		_label_y = -HEIGHT + 2.0
		_label.queue_redraw()
		return
	if flags & 64:
		# eingerollt: nur der Körper, dreht sich mit dem Weg
		_xf = Transform2D(_rot, Vector2(1.0 + _squash * 0.5, 1.0 - _squash * 0.6), 0.0, Vector2(0, -ROLL_R + _squash * 3.0))
		draw_set_transform_matrix(_xf)
		_draw_body(Vector2.ZERO, 1.0, false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_lebensbalken()
		return
	var arme: bool = game == null or game.evo.arme()
	var moving := absf(_speed_x) > 8.0
	var bob := absf(sin(_walk)) * 0.9 if moving and on_ground else sin(_t * 2.2) * 0.25
	var c := Vector2(0, -HEIGHT * 0.5 - 0.7 - bob)
	var to_aim := (aim - (position + c)).normalized() if aim != Vector2.ZERO else Vector2(facing, 0)
	if flags & (1 | 2 | 32):
		facing = -1.0 if to_aim.x < 0.0 else 1.0

	# Wurzelbeine
	for s in [-1.0, 1.0]:
		var hip := c + Vector2(s * 2.3, 4.6)
		var ph := _walk + (PI if s > 0 else 0.0)
		var foot := Vector2(s * 2.6, 0.0)
		if moving:
			foot = Vector2(s * 1.4 + cos(ph) * 3.2, -maxf(0.0, sin(ph)) * 2.2)
		if not roots.is_empty() or flags & 4:
			foot = Vector2(s * 2.4 - clampf(_speed_x * 0.02, -3, 3), 1.0 + sin(_t * 5.0 + s) * 0.8)
		_glied(hip, (hip + foot) * 0.5 + Vector2(s * 1.3, 0.2), foot + Vector2(0, -0.6), 1.5, 1.0, [Vector2(-1.5, 0.1), Vector2(0.2, 0.3), Vector2(1.7, 0.1)], foot + Vector2(0, -0.5))

	# Mana unter den Füßen beim Schweben
	if flags & 4:
		for k in 5:
			var f := fmod(_t * 3.0 + k * 0.37, 1.0)
			draw_circle(Vector2(sin(k * 2.4 + _t * 6.0) * 4.0 * (0.4 + f), f * 8.0), 1.5 * (1.0 - f), Color(mana_color, 0.8 * (1.0 - f)))
		draw_set_transform(Vector2(0, 1), 0.0, Vector2(1.0, 0.35))
		draw_arc(Vector2.ZERO, 6.0 + sin(_t * 9.0), 0, TAU, 18, Color(mana_color, 0.7), 1.2)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Arm hinten
	var shoulder_b := c + Vector2(-facing * 4.6, 0.8)
	var shoulder_f := c + Vector2(facing * 4.2, 1.2)
	if arme and roots.is_empty() and _miss.is_empty():
		var sway := sin(_walk) * 2.2 if moving else sin(_t * 1.7) * 0.5
		_arm(shoulder_b, c + Vector2(-facing * 7.4 + sway, 5.0))
	for k in roots.size():
		_draw_grapple(shoulder_b if k % 2 == 0 else shoulder_f, to_local(roots[k].p), roots[k].t, k)
	if not _miss.is_empty():
		_draw_grapple(shoulder_b, to_local(_miss.p), clampf(_miss.t * 1.5, 0.0, 1.0), 5, true)

	# Körper mit Quetschen bei der Landung und Strecken im Flug
	var st := clampf(absf(vel.y) / 1600.0, 0.0, 0.14) if is_local and not on_ground else 0.0
	_xf = Transform2D(clampf(_speed_x * 0.0006, -0.12, 0.12), Vector2(1.0 + _squash * 0.7 - st, 1.0 - _squash + st), 0.0, Vector2(0, _squash * 4.0))
	draw_set_transform_matrix(_xf)
	if game != null and game.antrieb.gleitet():
		_blattkrone(c)
		if game.tier >= 3:
			_bluete(c)
	_draw_body(c, facing, false)
	if game != null and not game.sterne.daheim():
		_glashelm(c)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Arm vorn mit Werkzeug
	if not arme:
		pass
	elif flags & 32 and weapon != "":
		_draw_weapon(shoulder_b, shoulder_f, to_aim)
	elif flags & 2:
		_arm(shoulder_f, shoulder_f + to_aim * 6.5)
		draw_circle(shoulder_f + to_aim * 7.5, 1.3, spray_color)
	else:
		var tool_key: String = pick if Defs.tools.has(pick) else (Defs.tool_order[0] if not Defs.tool_order.is_empty() else "")
		if tool_key != "":
			var swing := 0.0
			if flags & 1:
				var cd := float(Defs.tools[tool_key].get("cooldown", 0.25))
				swing = lerpf(-1.1, 0.75, pow(fmod(_t / cd, 1.0), 0.6))
			_hold(Icons.tool(tool_key), shoulder_f, to_aim if flags & 1 else Vector2(facing, 0.25).normalized(), swing)

	_lebensbalken()


func _lebensbalken() -> void:
	if hp < max_hp - 0.5:
		var f := clampf(hp / max_hp, 0.0, 1.0)
		draw_rect(Rect2(-8, -HEIGHT - 12, 16, 2), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(-8, -HEIGHT - 12, 16 * f, 2), FLESH if f > 0.35 else Color("#e24838"))
	_label_y = -HEIGHT - 7.0 - (2.0 if schild else 0.0)
	_label.queue_redraw()


## Sternknolle: Glashelm auf fremden Planeten
func _glashelm(c: Vector2) -> void:
	var o := c + Vector2(0, -2.0)
	draw_circle(o, 9.6, Color(0.7, 0.95, 1.0, 0.14))
	draw_arc(o, 9.6, 0, TAU, 40, Color("#dff8ff", 0.75), 0.7)
	draw_arc(o, 7.8, PI * 1.08, PI * 1.42, 12, Color(1, 1, 1, 0.8), 1.1)
	draw_line(o + Vector2(-7.0, 6.8), o + Vector2(7.0, 6.8), Color("#ffc84a"), 1.6)


## Ab der Blüte (Stufe 4) sitzt eine Kartoffelblüte zwischen den Blättern
func _bluete(c: Vector2) -> void:
	var o := c + Vector2(0, -9.5)
	for k in 5:
		draw_circle(o + Vector2.from_angle(TAU * k / 5.0 + sin(_t * 1.5) * 0.1) * 1.9, 1.5, Color("#f3d9ff"))
	draw_circle(o, 1.2, Color("#ffc84a"))


## Vier Blätter am Scheitel; beim Gleiten klappen sie zu einem Schirm auf
func _blattkrone(c: Vector2) -> void:
	var auf := 1.0 if flags & 128 else 0.0
	for k in 4:
		var s: float = [-1.0, -0.45, 0.45, 1.0][k]
		var a := -PI * 0.5 + s * lerpf(0.75, 1.35, auf) + sin(_t * (9.0 if auf > 0.0 else 2.0) + k) * 0.05
		var d := Vector2.from_angle(a)
		var q := d.orthogonal()
		var l := lerpf(6.5, 10.5, auf)
		var o := c + Vector2(s * 1.2, -5.6)
		draw_colored_polygon(PackedVector2Array([o, o + d * l * 0.45 + q * 2.0, o + d * l, o + d * l * 0.45 - q * 2.0]), Color("#2f7a35"))
		draw_colored_polygon(PackedVector2Array([o, o + d * l * 0.45 + q * 1.3, o + d * l * 0.9, o + d * l * 0.45 - q * 1.3]), Color("#7fce5c"))
		draw_line(o, o + d * l * 0.85, Color("#d3ee93"), 0.4)


func _draw_label() -> void:
	if flags & 16:
		var z := fmod(_t, 2.0)
		_label.draw_string(_font, Vector2(6 + z * 3, -10 - z * 6), "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 6 + int(z * 2), Color(1, 1, 1, 1.0 - z * 0.5))
	_label.draw_string(_font, Vector2(-30, _label_y), pname if stufe <= 1 else "%s · %d" % [pname, stufe], HORIZONTAL_ALIGNMENT_CENTER, 60, 6, Color(1, 1, 1, 0.85))


## Angriff abspielen (eigener sofort, fremde über das Netz)
func play_attack(key: String) -> void:
	atk_key = key
	atk_t = 0.0
	atk_side = -atk_side
	var w: Dictionary = Defs.weapons.get(key, {})
	if str(w.get("kind", "")) == "nah" or game == null:
		return
	# Pulverdampf oder Staub an der Mündung
	var d := (aim - hand_pos()).normalized()
	game.mobs.muzzle((hand_pos() + d * 17.0) / CELL, d, str(w.get("fx", "feuer")))


const HOLD_SCALE := 0.46


## Waffe in der Hand mit Hieb oder Rückstoß
func _draw_weapon(shoulder_b: Vector2, shoulder: Vector2, dir: Vector2) -> void:
	var w: Dictionary = Defs.weapons.get(weapon, {})
	var running := atk_key == weapon
	if str(w.get("kind", "")) == "nah":
		var dur := minf(0.2, float(w.get("cooldown", 0.35)) * 0.6)
		var rest := -0.75
		var swing := rest
		if running and atk_t < dur:
			var p := 1.0 - pow(1.0 - atk_t / dur, 3.0)
			swing = lerpf(-1.9, 0.95, p) * atk_side
			_slash(shoulder, dir, -1.9 * atk_side, swing, float(w.get("range", 16)) * CELL * 0.84, 1.0)
		elif running and atk_t < dur + 0.16:
			var q := (atk_t - dur) / 0.16
			swing = lerpf(0.95 * atk_side, rest, q * q)
			_slash(shoulder, dir, lerpf(-1.9, 0.8, q) * atk_side, 0.95 * atk_side, float(w.get("range", 16)) * CELL * 0.84, 1.0 - q)
		var lunge := 2.5 * maxf(0.0, 1.0 - atk_t / (dur + 0.1)) if running else 0.0
		_hold(Icons.weapon(weapon), shoulder + dir * lunge, dir, swing, -9.0, HOLD_SCALE)
		return
	var kick := float(w.get("kick", 1.0))
	var k := exp(-atk_t * 11.0) * kick if running else 0.0
	var tip := _hold(Icons.weapon(weapon), shoulder, dir, -0.32 * k, -8.0, HOLD_SCALE, 3.2 * k)
	if roots.is_empty():
		# zweite Hand stützt vorn
		_arm(shoulder_b, shoulder + dir * (8.0 - 3.2 * k) + Vector2(0, 1.2))
	if running and atk_t < 0.09:
		_muzzle_flash(tip, dir, str(w.get("fx", "feuer")), 1.0 - atk_t / 0.09, kick)


## Sichelförmige Spur des Hiebs, hinten ausgefranst und durchsichtig
func _slash(c: Vector2, dir: Vector2, from: float, to: float, r: float, strength: float) -> void:
	if absf(to - from) < 0.08 or strength <= 0.02:
		return
	var m := -1.0 if dir.x < 0.0 else 1.0
	var base := dir.angle()
	var n := 14
	for i in n:
		var f0 := float(i) / n
		var f1 := float(i + 1) / n
		var a0 := base + lerpf(from, to, f0) * m
		var a1 := base + lerpf(from, to, f1) * m
		var i0 := r * (1.0 - 0.42 * f0)
		var i1 := r * (1.0 - 0.42 * f1)
		var d0 := Vector2.from_angle(a0)
		var d1 := Vector2.from_angle(a1)
		draw_colored_polygon(PackedVector2Array([c + d0 * (r + 0.1), c + d1 * (r + 0.1), c + d1 * (i1 - 0.1), c + d0 * (i0 - 0.2)]), Color(mana_color.lerp(Color.WHITE, 0.35 + 0.5 * f1), 0.62 * f1 * f1 * strength))
		draw_line(c + d0 * r, c + d1 * r, Color(1, 1, 1, 0.9 * f1 * strength), 1.0)


func _muzzle_flash(at: Vector2, dir: Vector2, kind: String, f: float, size_f: float) -> void:
	if kind == "feuer":
		# gezackter Feuerstoß: lange Flamme in Schussrichtung, kurze zur Seite
		var l := (6.0 + 2.5 * size_f) * (0.55 + 0.45 * f)
		for q in [[1.0, Color("#ff6a1e")], [0.68, Color("#ffb52e")], [0.38, Color("#fff3c4")]]:
			var pts := PackedVector2Array()
			for s in [[-1.5, 0.3], [-1.0, 0.55], [-0.6, 0.25], [-0.32, 0.7], [-0.14, 0.4], [0.0, 1.0], [0.14, 0.4], [0.32, 0.7], [0.6, 0.25], [1.0, 0.55], [1.5, 0.3]]:
				pts.append(at + dir.rotated(s[0]) * l * s[1] * q[0])
			pts.append(at - dir * 1.2)
			draw_colored_polygon(pts, Color(q[1], 0.35 + 0.65 * f))
	elif kind == "glanz":
		for s in [-0.5, 0.0, 0.5]:
			draw_line(at + dir * 1.5, at + dir.rotated(s) * (8.0 if s == 0.0 else 5.0), Color(MANA_LIGHT, f), 0.9)
	else:
		for s in [-0.6, 0.0, 0.6]:
			draw_circle(at + dir.rotated(s) * 3.0 * (1.5 - f), 1.5 * f, Color("#a98662", 0.8 * f))


## Hält ein Werkzeug so, dass die Hand am Griff liegt (grip = Stelle auf der Längsachse des Icons).
## back = Rückstoß in Pixeln. Ergebnis: Lage der Spitze.
func _hold(tex: Texture2D, shoulder: Vector2, dir: Vector2, swing: float, grip: float = -9.0, sc: float = 0.42, back: float = 0.0) -> Vector2:
	var left := dir.x < 0.0
	var a := dir.angle() + (swing if not left else -swing)
	var along := Vector2.from_angle(a)
	var hand := shoulder + along * (5.0 - back)
	# Icons zeigen nach oben rechts; nach links gespiegelt halten
	draw_set_transform(hand, a + (PI * 0.25 if not left else -PI * 0.25), Vector2(sc, sc if not left else -sc))
	draw_texture(tex, -(tex.get_size() * 0.5 + Vector2(grip, -grip) * 0.70711))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_arm(shoulder, hand)
	return hand + along * (20.0 - grip) * sc


## kurzer Wurzelarm mit drei Fingerchen
func _arm(from: Vector2, hand: Vector2) -> void:
	var mid := (from + hand) * 0.5 + Vector2(0, 2.0)
	var d := (hand - mid).normalized()
	_glied(from, mid, hand, 1.35, 0.85, [d.rotated(-0.75) * 1.7, d * 1.9, d.rotated(0.75) * 1.7], hand)


## rundes, zur Spitze dünneres Glied entlang eines Bogens, am Ende drei Zehen oder Finger
func _glied(a: Vector2, m: Vector2, b: Vector2, r0: float, r1: float, enden: Array, an: Vector2) -> void:
	for lage in 3:
		var col: Color = [root_dark, root_col, root_col.lightened(0.22)][lage]
		var dick: float = [0.42, 0.0, -0.62][lage]
		var weg: Vector2 = Vector2(-0.22, -0.28) if lage == 2 else Vector2.ZERO
		if lage < 2:
			for e in enden:
				for k in 3:
					draw_circle(an + e * (k + 1) / 3.0, 0.62 - 0.1 * k + dick, col)
		for k in 11:
			var f := k / 10.0
			draw_circle(a.lerp(m, f).lerp(m.lerp(b, f), f) + weg, maxf(lerpf(r0, r1, f) + dick, 0.2), col)


## ausgefahrene Wurzel bis zum Griff: schlängelt sich heraus und strafft sich, krallt sich mit Trieben fest
func _draw_grapple(from: Vector2, to: Vector2, t: float, n: int, missed: bool = false) -> void:
	var end := from.lerp(to, t)
	var v := end - from
	var l := v.length()
	if l < 1.0:
		return
	var side := v.orthogonal() / l
	var wave := lerpf(5.0, 0.9, t) if not missed else 3.0
	var pts := PackedVector2Array()
	var steps := clampi(int(l / 5.0), 3, 40)
	for k in steps + 1:
		var f := float(k) / steps
		pts.append(from + v * f + side * sin(f * l * 0.11 + n * 2.0 + (0.0 if t >= 1.0 else _t * 30.0)) * wave * sin(PI * f))
	_root_line(pts, 2.3, 1.4)
	# Manafluss in der Wurzel
	if not missed:
		for k in int(l / 22.0) + 1:
			var f := fmod(_t * 1.3 + k * 22.0 / maxf(l, 22.0), 1.0)
			var i := mini(int(f * steps), steps - 1)
			draw_line(pts[i], pts[i + 1], Color(mana_color.lerp(MANA_LIGHT, 0.4), 0.95), 1.1)
	# Seitentriebe
	for k in range(2, steps - 1, 4):
		var d := side * (1.0 if (k / 4) % 2 == 0 else -1.0)
		draw_line(pts[k], pts[k] + (d + v / l * 0.6) * 2.6, root_col, 0.7)
	if t >= 1.0 and not missed:
		for k in 5:
			var a := v.angle() + (k - 2) * 0.62
			draw_line(end, end + Vector2.from_angle(a) * (3.6 if k % 2 == 0 else 5.0), root_col, 1.0)
		draw_circle(end, 1.7, root_dark)
		draw_circle(end, 1.0, mana_color)


func _root_line(pts: PackedVector2Array, w: float, inner: float) -> void:
	draw_polyline(pts, root_dark, w)
	draw_polyline(pts, root_col, inner)
	if pts.size() > 1:
		var hl := PackedVector2Array()
		for q in pts:
			hl.append(q + Vector2(-0.25, -0.3))
		draw_polyline(hl, Color(root_col.lightened(0.35), 0.7), inner * 0.35)


const VEINS := [
	[[148, 1.0], [155, 0.84], [168, 0.76], [172, 0.6]], [[155, 0.84], [141, 0.7]],
	[[28, 1.0], [24, 0.84], [11, 0.76], [7, 0.6]], [[24, 0.84], [38, 0.7]],
	[[100, 1.0], [94, 0.84], [103, 0.7]], [[94, 0.84], [78, 0.74]], [[212, 1.0], [216, 0.82], [208, 0.7]],
]


## Körper aus der gerenderten Figur (grafik/figur_*), Pupillen schauen zum Ziel
func _draw_body(c: Vector2, facing: float, eyes_closed: bool) -> void:
	var bild := str(Defs.charaktere.get(figur, {}).get("bild", figur))
	var hurt := clampf(hurt_t * 2.5, 0.0, 1.0)
	var face := "normal"
	if hurt > 0.3 or not on_ground and vel.y > 260.0 and is_local:
		face = "au"
	elif eyes_closed or fmod(_t + peer_id % 3, 3.7) < 0.12:
		face = "zu"
	var tex := Icons.art("figur_%s_%s" % [bild, face])
	# als Knolle noch ohne Spross: eigenes Bild, bei Mods ohne dieses Bild das obere Stück weglassen
	var ab := 0.0
	if game != null and not game.evo.springt():
		var kn := Icons.art("figur_%s_knolle_%s" % [bild, face])
		if kn:
			tex = kn
		else:
			ab = 0.293
	if tex == null:
		_draw_body_old(c, facing, eyes_closed)
		return
	var beat := 0.65 + 0.35 * sin(_t * 2.4)
	draw_circle(c, 10.0 + sin(_t * 2.4) * 0.6, Color(mana_color, 0.07))
	# Bild: x -11..11, Höhe -9..13 um die Körpermitte (Blender z nach oben)
	# nach links: um die Körpermitte spiegeln
	if facing < 0.0:
		draw_set_transform_matrix(_xf * Transform2D(Vector2(-1, 0), Vector2(0, 1), Vector2(2.0 * c.x, 0)))
	var rect := Rect2(c.x - 11.0, c.y - 13.0, 22.0, 22.0)
	_teil(tex, rect, ab, Color(1.0, 1.0 - 0.45 * hurt, 1.0 - 0.5 * hurt))
	var glanz := Icons.art("figur_%s_glanz" % bild)
	if glanz:
		_teil(glanz, rect, ab, Color(mana_color.lerp(MANA_LIGHT, beat * 0.5), 0.45 + 0.35 * beat))
	draw_set_transform_matrix(_xf)
	if schild:
		var sp := 0.5 + 0.5 * sin(_t * 3.0)
		draw_arc(c, 10.5, 0, TAU, 32, Color(MANA_LIGHT, 0.35 + 0.25 * sp), 1.0)
		for k in 6:
			var a := TAU * k / 6.0 + _t * 0.4
			var q := c + Vector2.from_angle(a) * 10.5
			draw_colored_polygon(PackedVector2Array([q + Vector2.from_angle(a) * 1.6, q + Vector2.from_angle(a + 1.57) * 0.9, q - Vector2.from_angle(a) * 1.2, q - Vector2.from_angle(a + 1.57) * 0.9]), Color("#7fe6ee", 0.8))


func _teil(tex: Texture2D, rect: Rect2, ab: float, col: Color) -> void:
	var s := tex.get_size()
	draw_texture_rect_region(tex, Rect2(rect.position.x, rect.position.y + rect.size.y * ab, rect.size.x, rect.size.y * (1.0 - ab)), Rect2(0, s.y * ab, s.x, s.y * (1.0 - ab)), col)


func _draw_body_old(c: Vector2, facing: float, eyes_closed: bool) -> void:
	var rx := 5.7
	var ry := 7.0
	var hurt := clampf(hurt_t * 2.5, 0.0, 1.0)
	# Schein, Schale, vom Mana verfärbter Rand, goldenes Fleisch
	draw_circle(c, 10.5 + sin(_t * 2.4) * 0.6, Color(mana_color, 0.1))
	_blob(c, rx, ry, SKIN.lerp(Color("#e24838"), hurt))
	_blob(c, rx * 0.88, ry * 0.9, mana_color.darkened(0.42))
	_blob(c, rx * 0.78, ry * 0.82, mana_color.darkened(0.2).lerp(FLESH, 0.55))
	_blob(c, rx * 0.69, ry * 0.75, FLESH.lerp(Color("#f07a5a"), hurt))
	var beat := 0.65 + 0.35 * sin(_t * 2.4)
	for v in VEINS:
		var pts := PackedVector2Array()
		for q in v:
			pts.append(c + Vector2(cos(deg_to_rad(q[0])) * rx, sin(deg_to_rad(q[0])) * ry) * q[1])
		draw_polyline(pts, mana_color, 1.1)
		draw_polyline(pts, mana_color.lerp(MANA_LIGHT, beat), 0.5)
	# Spross
	var top := c + Vector2(-facing * 1.0, -ry)
	var sw := sin(_t * 1.6) * 0.5 - clampf(_speed_x * 0.012, -1.5, 1.5)
	draw_line(top + Vector2(0, 0.6), top + Vector2(sw * 0.5, -2.4), Color("#608c3c"), 0.9)
	_leaf(top + Vector2(sw * 0.5, -2.4), Vector2(-2.6 + sw, -1.4))
	_leaf(top + Vector2(sw * 0.5, -2.4), Vector2(2.8 + sw, -1.8))
	# Gesicht: schaut zum Mauszeiger
	var look := (aim - position - c).limit_length(60.0) / 60.0 if aim != Vector2.ZERO else Vector2(facing, 0)
	for s in [-1.0, 1.0]:
		var e := c + Vector2(s * 1.75 + facing * 0.7, -1.5)
		if eyes_closed or fmod(_t + peer_id % 3, 3.7) < 0.1:
			draw_line(e - Vector2(1.1, 0), e + Vector2(1.1, 0), Color("#4a301c"), 0.7)
		else:
			draw_circle(e, 1.35, Color("#faf4e6"))
			draw_circle(e + look * 0.55, 0.7, Color("#221810"))
		draw_line(e + Vector2(-1.3, -1.9), e + Vector2(1.3, -1.9 + (0.5 if s * facing < 0 else -0.1)), Color("#4a301c"), 0.7)
	var mo := c + Vector2(facing * 0.7, 1.4)
	if hurt > 0.3 or not on_ground and vel.y > 260.0:
		draw_circle(mo + Vector2(0, 0.6), 0.8, Color("#50221a"))
	else:
		draw_arc(mo, 1.3, 0.4, PI - 0.4, 8, Color("#5a2e1c"), 0.6)


func _leaf(p: Vector2, v: Vector2) -> void:
	var n := v.orthogonal() * 0.38
	draw_colored_polygon(PackedVector2Array([p, p + v * 0.5 + n, p + v, p + v * 0.5 - n]), Color("#8abe56"))


func _blob(c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 22:
		var a := TAU * k / 22.0
		var r := 1.0 + 0.045 * sin(a * 2.0 + 0.6) + 0.02 * sin(a * 3.0)
		pts.append(c + Vector2(cos(a) * rx * r, sin(a) * ry * r))
	draw_colored_polygon(pts, col)
