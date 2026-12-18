extends Node2D
## Manazeit (Regelwerk 4): Manaherd (Antrieb aus einer Manakristall-Ader), Teleport-Trichter und Startrampe.
## Rampe: m.prog = Ticks, die die Sonde noch unterwegs ist (0 = steht auf der Rampe oder wird gebaut).

const CELL := 2
const FLUG := 5400             # Ticks unterwegs (90 Sekunden)
const STEIGT := 360            # davon sichtbarer Start und sichtbare Landung
const BAU := {"treibstoff": 300, "platte": 100, "manalinse": 20, "batterie": 20}
const BEUTE := {"manakristall": 300, "gold": 150}
const PUFFER := 80             # Teleport-Trichter

var game: Node2D
var fluege := 0                # gelungene Flüge dieser Welt
var _t := 0
var _schau := {}               # Rampe -> geschätzte Restzeit, damit der Flug auch bei Gästen flüssig aussieht


func _ready() -> void:
	z_index = 4
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func tick() -> void:
	if game.evo.regeln < 4:
		return
	_t += 1
	var ziele := {}            # Farbe -> [Empfänger]
	var sender: Array = []
	for m in game.machines.list.values():
		if m.beh == "teleport":
			if m.cfg.get("auf", true):
				sender.append(m)
			else:
				var k := int(m.cfg.get("kanal", 1))
				if not ziele.has(k):
					ziele[k] = []
				ziele[k].append(m)
		elif m.beh == "rampe":
			_rampe(m)
	for m in sender:
		_sende(m, ziele.get(int(m.cfg.get("kanal", 1)), []))
	for k in ziele:
		for m in ziele[k]:
			if m.n > 0 and game.strom.darf(m):
				var mat: int = game.machines._first(m.buf)
				if mat >= 0 and game.world.try_output(m.x + m.w / 2, m.y + m.h, mat, m.id):
					game.machines._take(m, mat)
					game.fabrik.raus(m)


# ---------------------------------------------------------------- Teleport-Trichter

## Ein Teil je Tick bei vollem Antrieb, ohne Antrieb gar nichts. Empfänger derselben Farbe kommen reihum dran.
func _sende(m: Dictionary, ziele: Array) -> void:
	m.kein_ziel = ziele.is_empty()
	m.prog = maxi(0, int(m.prog) - 1)
	if m.n <= 0 or ziele.is_empty() or not game.strom.darf(m):
		return
	m.ak = minf(2.0, float(m.get("ak", 0.0)) + float(m.get("kraft", 0.0)))
	if m.ak < 1.0:
		return
	var mat: int = game.machines._first(m.buf)
	for k in ziele.size():
		m.rr = (int(m.rr) + 1) % ziele.size()
		var z: Dictionary = ziele[m.rr]
		if z.n >= PUFFER:
			continue
		m.ak -= 1.0
		game.machines._take(m, mat)
		z.buf[mat] = int(z.buf.get(mat, 0)) + 1
		z.n += 1
		m.prog = 40
		z.prog = 40
		game.fabrik.raus(m)
		return


# ---------------------------------------------------------------- Startrampe

func rampe_nimmt(m: Dictionary, mat: int) -> bool:
	var k := Defs.mat_key(mat)
	return m.prog <= 0 and BAU.has(k) and int(m.buf.get(mat, 0)) < int(BAU[k])


## Wie weit ist die Sonde gebaut? 0..1
func fertig(m: Dictionary) -> float:
	var f := 0.0
	for k in BAU:
		f += minf(1.0, float(m.buf.get(Defs.mid(k), 0)) / BAU[k])
	return f / BAU.size()


## Nichts als Luft und Bäume über der Rampe?
func himmel(x: int, y: int, w: int) -> bool:
	var welt: Node2D = game.world
	for xx in [x + w / 2 - 5, x + w / 2, x + w / 2 + 5]:
		for yy in range(y - 1, 0, -1):
			if welt.cells[yy * welt.W + xx] != 0 and not welt.is_tree(xx, yy):
				return false
	return true


func _rampe(m: Dictionary) -> void:
	m.timer += 1
	if m.on > 0 and m.timer % 2 == 0:
		var mat: int = game.machines._first(m.out)
		if mat >= 0 and game.world.try_output(m.x + m.w if m.dir > 0 else m.x - 1, m.y + m.h - 1, mat, m.id):
			game.machines._dec(m.out, mat)
			m.on -= 1
			game.fabrik.raus(m)
	if m.prog > 0:
		m.prog -= 1
		if m.prog == 0:
			_gelandet(m)
		return
	if m.timer % 60 == 0:
		m.zu = not himmel(m.x, m.y, m.w)
		if m.cfg.get("auto", false):
			starte(m)


func starte(m: Dictionary) -> void:
	if m.prog > 0 or fertig(m) < 1.0 or m.on > 0 or not himmel(m.x, m.y, m.w):
		return
	for k in BAU:
		game.fabrik.verbraucht(Defs.mid(k), int(BAU[k]))
	m.buf = {}
	m.n = 0
	m.prog = FLUG
	if fluege == 0:
		game._broadcast_toast("Die erste Sonde steigt auf! In anderthalb Minuten ist sie zurück.")


func _gelandet(m: Dictionary) -> void:
	for k in BEUTE:
		var mat := Defs.mid(k)
		m.out[mat] = int(m.out.get(mat, 0)) + int(BEUTE[k])
		m.on += int(BEUTE[k])
		game.fabrik.gemacht(mat, int(BEUTE[k]))
	fluege += 1
	game._broadcast_toast("Die Sonde ist zurück und hat den Schälmond gesehen: Dort oben glitzert es." if fluege == 1 else "Die Sonde ist zurück, beladen mit Manakristallen und Gold.")


## Text fürs Maschinenfenster
func rampe_text(m: Dictionary) -> String:
	if int(m.prog) > 0:
		return "Die Sonde ist unterwegs, noch %d Sekunden." % ceili(m.prog / 60.0)
	var t := "[b]Sonde: %d %% gebaut[/b]" % int(fertig(m) * 100.0)
	for k in BAU:
		var da := int(m.buf.get(Defs.mid(k), 0))
		t += "\n[color=%s]%s %d / %d[/color]" % ["#7fd16b" if da >= BAU[k] else "#ffffff", Defs.mat_name(Defs.mid(k)), da, BAU[k]]
	if m.on > 0:
		t += "\nErst muss die Beute von der Rampe: noch %d Teile." % int(m.on)
	return t


func stand() -> Dictionary:
	return {"fluege": fluege}


func lade(d: Dictionary) -> void:
	fluege = int(d.get("fluege", 0))
	_schau = {}


# ---------------------------------------------------------------- Zeichnen

func _process(dt: float) -> void:
	if game.local == null or game.evo.regeln < 4:
		return
	for id in _schau.keys():
		if not game.machines.list.has(id):
			_schau.erase(id)
	for m in game.machines.list.values():
		if m.beh == "rampe":
			var s: float = maxf(0.0, float(_schau.get(m.id, m.prog)) - dt * 60.0)
			_schau[m.id] = float(m.prog) if absf(s - m.prog) > 40.0 or int(m.prog) == 0 else s
	queue_redraw()


func _draw() -> void:
	if game.local == null or game.evo.regeln < 4:
		return
	var t := Time.get_ticks_msec() / 1000.0
	var me: Vector2 = game.local.position
	var tex: Texture2D = Icons.art("bau_sonde")
	for m in game.machines.list.values():
		if m.beh == "teleport" and int(m.prog) > 0 and absf(m.x * CELL - me.x) < 1000.0:
			var c: Color = game.strom.FARBEN[clampi(int(m.cfg.get("kanal", 1)), 1, 6) - 1][1]
			var o := Vector2(m.x + m.w * 0.5, m.y) * CELL
			for k in 5:
				var f := fmod(t * 1.6 + k * 0.2, 1.0)
				var h := -f * 22.0 if m.cfg.get("auf", true) else -(1.0 - f) * 22.0
				draw_arc(o + Vector2(0, h), 7.0 * (1.0 - f * 0.6), 0, TAU, 20, Color(c, 0.8 * (1.0 - f)), 1.0)
		elif m.beh == "rampe" and tex:
			_sonde(m, tex, t, me)


func _sonde(m: Dictionary, tex: Texture2D, t: float, me: Vector2) -> void:
	var fuss := Vector2(m.x + m.w * 0.5, m.y + 0.4) * CELL
	if absf(fuss.x - me.x) > 1200.0:
		return
	var rest: float = _schau.get(m.id, float(m.prog))
	if rest <= 0.0:
		var f := fertig(m)
		if f <= 0.0:
			return
		# gebaut wird von unten nach oben, darüber steht der Umriss
		var g := tex.get_size()
		draw_texture_rect(tex, Rect2(fuss + Vector2(-13, -46), Vector2(26, 48)), false, Color(0.45, 0.8, 1.0, 0.22))
		draw_texture_rect_region(tex, Rect2(fuss + Vector2(-13, 2.0 - 48.0 * f), Vector2(26, 48.0 * f)), Rect2(0, g.y * (1.0 - f), g.x, g.y * f))
		return
	var weg := FLUG - rest if rest > FLUG / 2.0 else rest
	if weg > STEIGT:
		return
	var p := weg / float(STEIGT)
	var y := p * p * 1500.0
	var o := fuss - Vector2(sin(t * 50.0) * 0.4, y)
	for k in 9:
		var f := fmod(t * 3.0 + k / 9.0, 1.0)
		draw_circle(o + Vector2(sin(k * 2.4 + t * 9.0) * 2.0 * f, f * 26.0), 3.6 * (1.0 - f * 0.6), Color("#ffe27a").lerp(Color("#ff5a2a"), f) * Color(1, 1, 1, 1.0 - f))
	if y < 160.0:
		for k in 12:
			var f := fmod(t * 0.9 + k / 12.0, 1.0)
			draw_circle(fuss + Vector2((-1.0 if k % 2 else 1.0) * f * 46.0, -f * 9.0), 3.0 + f * 8.0, Color(1, 1, 1, 0.5 * (1.0 - f)))
	draw_texture_rect(tex, Rect2(o + Vector2(-13, -46), Vector2(26, 48)), false)
