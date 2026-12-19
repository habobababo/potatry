extends Node2D
## Bosse (Welten ab Regelwerk 6). Ein Boss schläft in seiner Höhle (WorldGen: info.bossraeume) und wacht auf, wenn jemand
## kommt. Besiegt fällt die Fäulnis von ihm ab: Er wird ein Freund und zieht in einen Bossraum (Maschine) ein. Dort macht er
## aus seinem Lieblingsfutter den Rohstoff für die nächste Spitzhacke, oder man fordert ihn zum Übungskampf um Beute.
## Im Kampf ist ein Boss ein Eintrag in mobs.list (boss = true), bewegt wird er hier. Werte: data/mobs.json.

const CELL := 2
const REGELN := 6
enum { RUHIG, AUSHOLEN, ANGRIFF, BENOMMEN, SCHLAF, FREUND }
const ANGRIFFE := {"ruebrecht": ["ramm", "sprung"], "kuerbrand": ["glut", "sprung"], "zwiebold": ["ring", "blink", "ruf"]}
const WEITER := {"ruebrecht": ["ramm", "sprung", "ramm"], "kuerbrand": ["glut", "sprung", "regen"], "zwiebold": ["ring", "blink", "ruf", "blink"]}   # unter halbem Leben
const KOPF := 34               # so viel Platz (Zellen) braucht ein Bossraum über dem Boden
const HALB := 78.0             # halbe Breite des Kampfplatzes beim Übungskampf
const PAUSE := 90              # Sekunden bis zum nächsten Übungskampf
const FUTTER := 3              # so viele Portionen passen in den Bossraum
const VOLL := 40               # so viel Fertiges liegt höchstens bereit

var game: Node2D
var hoehlen: Array = []        # {key, x, y, w, h}: freier Innenraum in Zellen, Boden bei y + h
var siege := {}                # Boss -> gewonnene Kämpfe
var _t := 0
var _balken: Control
var _font: Font


func _ready() -> void:
	z_index = 3
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_font = ThemeDB.fallback_font
	var l := CanvasLayer.new()
	l.layer = 9
	add_child(l)
	_balken = Control.new()
	_balken.set_anchors_preset(Control.PRESET_FULL_RECT)
	_balken.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_balken.draw.connect(_zeichne_balken)
	l.add_child(_balken)


func neu() -> bool:
	return game.evo.regeln >= REGELN


func freund(key: String) -> bool:
	return int(siege.get(key, 0)) > 0


func freunde() -> Array:
	return ANGRIFFE.keys().filter(func(k): return freund(k) and Defs.mobs.has(k))


# ---------------------------------------------------------------- Stand

func setze_hoehlen(a: Array) -> void:
	hoehlen = a.filter(func(h): return ANGRIFFE.has(str(h.get("key", ""))))
	siege = {}


func stand() -> Dictionary:
	return {"hoehlen": hoehlen, "siege": siege}


func lade(d: Dictionary) -> void:
	hoehlen = d.get("hoehlen", []).duplicate(true)
	siege = d.get("siege", {}).duplicate()


func _sende() -> void:
	game._recompute_unlocks()
	for peer in game.ready_peers:
		game.rpc_id(peer, "rx_bosse", stand())


# ---------------------------------------------------------------- Höhlen (Host)

func tick() -> void:
	if not neu():
		return
	_t += 1
	if _t % 30 == 0 and game.sterne.daheim():
		_hoehlen_pruefen()
		_ordne()


func im_kampf(key: String) -> Dictionary:
	for m in game.mobs.list:
		if m.type == key:
			return m
	return {}


func _abstand(r: Rect2) -> float:
	var best := 1e9
	for p in game.players.values():
		var c: Vector2 = p.position / CELL
		best = minf(best, c.distance_to(c.clamp(r.position, r.end)))
	return best


func _hoehlen_pruefen() -> void:
	for h in hoehlen:
		var key := str(h.key)
		if not Defs.mobs.has(key):
			continue
		var m := im_kampf(key)
		var d := _abstand(Rect2(h.x, h.y, h.w, h.h))
		if m.is_empty():
			if not freund(key) and d < 150.0:
				_erscheine(key, h.x + h.w * 0.5, h.y + h.h - 0.5, Rect2(h.x, h.y, h.w, h.h), 0)
		elif int(m.get("raum", 0)) == 0 and m.an == SCHLAF and d > 220.0:
			m.gone = true


func _erscheine(key: String, x: float, y: float, platz: Rect2, raum: int) -> Dictionary:
	var d: Dictionary = Defs.mobs[key]
	var n: int = maxi(1, game.players.size())
	var leben := float(d.hp) * (1.0 + 0.6 * (n - 1))
	if raum > 0:
		leben *= 1.0 + 0.1 * mini(int(siege.get(key, 1)) - 1, 5)      # er übt auch
	var m := {"id": game.mobs.next_id, "type": key, "boss": true, "x": x, "y": y, "vx": 0.0, "vy": 0.0, "hp": leben, "mh": leben, "cd": 60,
		"jt": 110, "ground": false, "face": -1, "an": RUHIG if raum > 0 else SCHLAF, "at": 0, "weg": 0, "akt": "", "letzter": "",
		"platz": platz, "heim": Vector2(x, y), "raum": raum, "spiel": raum > 0, "wand": false}
	game.mobs.next_id += 1
	game.mobs.list.append(m)
	return m


# ---------------------------------------------------------------- Kampf (Host), ein Tick

func _zustand(m: Dictionary, an: int) -> void:
	m.an = an
	m.at = 0


func _wut(m: Dictionary) -> bool:
	return m.hp < m.mh * 0.5


## Nächster wacher Spieler auf dem Kampfplatz
func _ziel(m: Dictionary) -> Node2D:
	var best: Node2D = null
	var bd := 1e9
	for p in game.players.values():
		var c: Vector2 = p.position / CELL
		var d := c.distance_to(Vector2(m.x, m.y))
		if p.sleeping_bed == 0 and d < bd and m.platz.grow(14.0).has_point(c):
			bd = d
			best = p
	return best


func schritt(m: Dictionary) -> void:
	var d: Dictionary = Defs.mobs[m.type]
	var s := float(d.size)
	m.at += 1
	if m.raum > 0 and not game.machines.list.has(m.raum):
		m.gone = true
		return
	if m.an == FREUND:
		m.vx = 0.0
		_bewege(m, s)
		if m.at > (150 if m.spiel else 330):
			game.mobs._event(["mana", m.x, m.y - s * 0.5])
			m.gone = true
		return
	var z := _ziel(m)
	if m.an == SCHLAF:
		m.vx = 0.0
		_bewege(m, s)
		if z != null and Vector2(m.x, m.y).distance_to(z.position / CELL) < 52.0:
			wecke(m)
		return
	if z == null:
		m.weg += 1
		if m.weg > 420:
			_abbruch(m)
			return
	else:
		m.weg = 0
	match int(m.an):
		RUHIG:
			_gehe(m, d, z)
		AUSHOLEN:
			m.vx = 0.0
			if m.at >= (26 if _wut(m) else 40):
				_zustand(m, ANGRIFF)
				_beginne(m, z)
		ANGRIFF:
			_greife_an(m, s, z)
		BENOMMEN:
			m.vx = 0.0
			if m.at > 110:
				_zustand(m, RUHIG)
				m.jt = 40
	_bewege(m, s)
	_beruehre(m, d, s)


func wecke(m: Dictionary) -> void:
	if m.an != SCHLAF:
		return
	_zustand(m, RUHIG)
	m.jt = 80
	m.weg = 0
	game.mobs._event(["beben", m.x, m.y, 20.0])
	game._broadcast_toast("%s erwacht!" % Defs.mobs[m.type].name)


## Alle weg oder besiegt: Der Boss legt sich wieder hin und ist beim nächsten Mal wieder bei vollen Kräften
func _abbruch(m: Dictionary) -> void:
	_raeume_auf(m)
	if m.raum > 0:
		m.gone = true
		return
	m.hp = m.mh
	m.x = m.heim.x
	m.y = m.heim.y
	m.vx = 0.0
	m.vy = 0.0
	m.weg = 0
	_zustand(m, SCHLAF)


func _raeume_auf(m: Dictionary) -> void:
	game.mobs.shots = game.mobs.shots.filter(func(q): return int(q.get("von", 0)) != m.id)
	for q in game.mobs.list:
		if int(q.get("von", 0)) == m.id:
			q.gone = true


func _gehe(m: Dictionary, d: Dictionary, z: Node2D) -> void:
	m.jt -= 1
	if z == null:
		m.vx = 0.0
		return
	var dx: float = z.position.x / CELL - m.x
	if absf(dx) > 3.0:
		m.face = 1 if dx > 0.0 else -1
	m.vx = signf(dx) * float(d.speed) * (1.35 if _wut(m) else 1.0) if absf(dx) > float(d.size) * 0.4 else 0.0
	if m.jt > 0 or not m.ground:
		return
	var wahl: Array = (WEITER if _wut(m) else ANGRIFFE)[m.type].filter(func(a): return a != m.letzter)
	if m.spiel:
		wahl.erase("ruf")
	m.akt = wahl[randi() % wahl.size()] if not wahl.is_empty() else ANGRIFFE[m.type][0]
	m.letzter = m.akt
	m.vx = 0.0
	_zustand(m, AUSHOLEN)
	game.mobs._event(["ausholen", m.x, m.y - float(d.size) - 3.0])


func _fertig(m: Dictionary, benommen: bool = false) -> void:
	_zustand(m, BENOMMEN if benommen else RUHIG)
	m.jt = randi_range(34, 60) if _wut(m) else randi_range(60, 100)


## Schaden: im Übungskampf nur halb
func _wucht(m: Dictionary, n: float) -> float:
	return n * (0.5 if m.spiel else 1.0)


func _schuss(m: Dictionary, from: Vector2, v: Vector2, g: float, mat: int, dmg: float) -> void:
	game.mobs.shots.append({"x": from.x, "y": from.y, "vx": v.x, "vy": v.y, "g": g, "dmg": _wucht(m, dmg), "mat": mat, "blast": 0.0, "life": 260, "foe": true, "von": m.id})


func _beginne(m: Dictionary, z: Node2D) -> void:
	var d: Dictionary = Defs.mobs[m.type]
	var s := float(d.size)
	var zx: float = z.position.x / CELL if z else m.x + m.face * 30.0
	m.face = 1 if zx > m.x else -1
	m.wand = false
	match str(m.akt):
		"sprung":
			m.vy = -2.7
			m.vx = clampf((zx - m.x) / 42.0, -2.2, 2.2)
			m.ground = false
		"ring":
			_ring(m, s)
			_fertig(m)
		"blink":
			game.mobs._event(["mana", m.x, m.y - s * 0.5])
			var r: Rect2 = m.platz
			for versuch in 12:
				var nx := randf_range(r.position.x + s, r.end.x - s)
				if absf(nx - zx) > 30.0 and absf(nx - m.x) > 25.0 and frei(nx, m.heim.y, s):
					m.x = nx
					m.y = m.heim.y
					m.vy = 0.0
					break
			game.mobs._event(["mana", m.x, m.y - s * 0.5])
		"ruf":
			var da: int = game.mobs.list.filter(func(q): return int(q.get("von", 0)) == m.id).size()
			for k in mini(2, 4 - da):
				var kn := {"id": game.mobs.next_id, "type": "faulspross", "x": m.x + (k * 2 - 1) * (s * 0.5 + 6.0), "y": m.y - 3.0, "vx": 0.0, "vy": 0.0, "hp": 12.0, "mh": 12.0,
					"cd": 0, "jt": 20, "ground": false, "face": 1, "tief": true, "spit": 100, "st": 0, "von": m.id}
				if game.mobs._box_blocked(kn.x, kn.y, 6.0):
					continue
				game.mobs.next_id += 1
				game.mobs.list.append(kn)
				game.mobs._event(["mana_klein", kn.x, kn.y - 3.0])
			_fertig(m)


func _greife_an(m: Dictionary, s: float, z: Node2D) -> void:
	var wut := _wut(m)
	var d: Dictionary = Defs.mobs[m.type]
	match str(m.akt):
		"ramm":
			m.vx = m.face * (2.3 if wut else 1.8)
			if m.at % 4 == 0:
				game.mobs._event(["rauch", m.x - m.face * s * 0.5, m.y - 1.0])
			if m.wand:
				game.mobs._event(["beben", m.x + m.face * s * 0.5, m.y, 14.0])
				if wut and not m.spiel:
					_steinschlag(m)
				m.vx = 0.0
				_fertig(m, true)
			elif m.at > 130:
				_fertig(m)
		"sprung":
			if m.ground and m.at > 6:
				m.vx = 0.0
				var weit := 40.0 if wut else 32.0
				game.mobs._event(["beben", m.x, m.y, weit])
				for pid in game.players:
					var c: Vector2 = game.players[pid].position / CELL
					if absf(c.x - m.x) < weit and absf(c.y - m.y) < 5.0 and game.players[pid].sleeping_bed == 0:
						game.damage_player(pid, _wucht(m, float(d.damage) * 1.2), m.x)
				_fertig(m)
		"glut":
			m.vx = 0.0
			var takt := 6 if wut else 9
			if m.at % takt == 0 and z != null:
				var from := Vector2(m.x + m.face * s * 0.3, m.y - s * 0.45)
				var to: Vector2 = z.position / CELL - Vector2(0, 4) + Vector2(randf_range(-9, 9), 0)
				var t := clampf(from.distance_to(to) / 1.5, 16.0, 70.0)
				_schuss(m, from, (to - from) / t - Vector2(0, 0.5 * 0.05 * t), 0.05, -3, float(d.schuss))
			if m.at >= takt * 6:
				_fertig(m, true)
		"regen":
			m.vx = 0.0
			if m.at % 4 == 0:
				_schuss(m, Vector2(m.x, m.y - s - 4.0), Vector2(randf_range(-1.5, 1.5), randf_range(-1.8, -1.2)), 0.045, -3, float(d.schuss))
			if m.at >= 64:
				_fertig(m, true)
		"blink":
			m.vx = 0.0
			if m.at == 24:
				_ring(m, s)
			if m.at > 40:
				_fertig(m, wut)
		_:
			_fertig(m)


func _ring(m: Dictionary, s: float) -> void:
	var n := 14
	var c := Vector2(m.x, m.y - s * 0.55)
	var a0 := randf() * TAU
	for welle in (2 if _wut(m) else 1):
		for k in n:
			var v := Vector2.from_angle(a0 + TAU * (k + welle * 0.5) / n) * (1.0 + 0.45 * welle)
			_schuss(m, c + v * 7.0, v, 0.0, -4, float(Defs.mobs[m.type].schuss))
	game.mobs._event(["entladung", c.x, c.y, 12.0])


func _steinschlag(m: Dictionary) -> void:
	var r: Rect2 = m.platz
	for k in 7:
		_schuss(m, Vector2(randf_range(r.position.x + 4.0, r.end.x - 4.0), r.position.y + randf_range(3.0, 10.0)), Vector2(0, 0.2), 0.035, -5, float(Defs.mobs[m.type].schuss))


func _beruehre(m: Dictionary, d: Dictionary, s: float) -> void:
	if m.cd > 0:
		m.cd -= 1
	if m.cd > 0 or m.an == BENOMMEN:
		return
	for pid in game.players:
		var p: Node2D = game.players[pid]
		var c: Vector2 = p.position / CELL
		if p.sleeping_bed == 0 and absf(c.x - m.x) < s * 0.42 + 2.0 and c.y > m.y - s * 0.95 and c.y - 7.5 < m.y:
			game.damage_player(pid, _wucht(m, float(d.damage) * (1.6 if m.an == ANGRIFF and m.akt == "ramm" else 1.0)), m.x)
			m.cd = 50


## Ist hier Platz für den ganzen Boss?
func frei(x: float, y: float, s: float) -> bool:
	for yy in range(floori(y - s), ceili(y)):
		for xx in range(floori(x - s * 0.5), ceili(x + s * 0.5)):
			if game.world.is_wall(xx, yy):
				return false
	return true


## Nur die Kante in Laufrichtung prüfen: Ein Boss ist viel größer als andere Gegner. Bis 5 Zellen hohe Stufen und Krümel steigt er hoch.
func _bewege(m: Dictionary, s: float) -> void:
	var w: Node2D = game.world
	var h := s * 0.5
	if m.vx != 0.0:
		var dir := signf(m.vx)
		for k in ceili(absf(m.vx)):
			var nx: float = m.x + dir * minf(1.0, absf(m.vx) - k)
			var kante := floori(nx + dir * h - (0.01 if dir > 0.0 else 0.0))
			var oben := 0
			for dy in range(1, int(s) + 1):
				if w.is_wall(kante, floori(m.y) - dy):
					oben = dy
			var auf: bool = oben > 0 and oben <= 5 and not w.is_wall(floori(nx), floori(m.y - s) - oben)
			if oben > 0 and not auf or nx - h < m.platz.position.x or nx + h > m.platz.end.x:
				m.wand = true
				m.vx = 0.0
				break
			m.x = nx
			if auf:
				m.y -= oben
	m.vy = clampf(m.vy + 0.12 * w.schwere, -6.0, 4.0)
	m.ground = false
	var runter: bool = m.vy > 0.0
	for k in ceili(absf(m.vy)):
		var ny: float = m.y + signf(m.vy) * minf(1.0, absf(m.vy) - k)
		var reihe := floori(ny) if runter else floori(ny - s)
		var zu := false
		for xx in range(floori(m.x - h), ceili(m.x + h)):
			if w.is_wall(xx, reihe):
				zu = true
				break
		if zu:
			if runter:
				m.ground = true
				m.y = float(reihe)
			m.vy = 0.0
			break
		m.y = ny
	# verschüttet oder durch ein Loch gefallen
	if m.y > m.platz.end.y + 25.0 or m.y > w.H - 4:
		m.x = m.heim.x
		m.y = m.heim.y
		m.vy = 0.0


## Treffer durch Spieler (aus mobs.hurt)
func treffer(m: Dictionary, dmg: float, by: int) -> void:
	if m.an == FREUND:
		return
	wecke(m)
	m.hp -= dmg * (1.5 if m.an == BENOMMEN else 1.0)
	if by != 0:
		m.by = by
	game.mobs._event(["treffer", m.x + randf_range(-5, 5), m.y - float(Defs.mobs[m.type].size) * randf_range(0.3, 0.8)])


func besiegt(m: Dictionary) -> void:
	var key: String = m.type
	var d: Dictionary = Defs.mobs[key]
	var s := float(d.size)
	var erstes := not freund(key)
	siege[key] = int(siege.get(key, 0)) + 1
	_raeume_auf(m)
	m.hp = 1.0
	_zustand(m, FREUND)
	game.mobs._event(["mana", m.x, m.y - s * 0.5])
	game.mobs._event(["platsch", m.x, m.y - s * 0.5, s, "#8b80c8" if erstes else str(d.color)])
	var beute: Dictionary = d.get("drop" if erstes else "wieder", {})
	for k in beute:
		var id := Defs.mid(str(k))
		for n in int(beute[k]) if id > 0 else 0:
			game.world.spawn_flying(m.x + randf_range(-s, s) * 0.4, m.y - s * 0.7, randf_range(-1.2, 1.2), randf_range(-2.4, -0.8), id)
	if erstes:
		game._broadcast_toast("Die Fäulnis fällt von %s ab. Ihr seid jetzt Freunde!\nBau ihm einen Bossraum (Baumenü, Reiter Haus), dann zieht er bei dir ein." % d.name)
		game.held.boss_besiegt(true)
	else:
		game._broadcast_toast("%s gibt sich geschlagen und lässt Beute da." % d.name)
		game.held.boss_besiegt(false)
		var r: Dictionary = game.machines.list.get(m.raum, {})
		if not r.is_empty():
			r.fuel = PAUSE
	_sende()


# ---------------------------------------------------------------- Bossraum (Host)

## Wer noch keinen Raum hat, zieht in den ersten leeren
func _ordne() -> void:
	var leer: Array = []
	var weg := freunde()
	for m in game.machines.list.values():
		if m.beh == "bossraum":
			if m.cfg.get("boss", "") in weg:
				weg.erase(m.cfg.boss)
			else:
				leer.append(m)
	for m in leer:
		var key: String = weg.pop_front() if not weg.is_empty() else ""
		if key != m.cfg.get("boss", ""):
			m.cfg.boss = key
			game._machine_dirty[m.id] = true
			if key != "":
				game.mobs._event(["mana", m.x + m.w * 0.5, m.y - 10.0])
				game._broadcast_toast("%s ist eingezogen! Er mag %s." % [Defs.mobs[key].name, Defs.ids_text(futter(key))])


## Boss für diesen Raum wählen. Wohnt er schon woanders, tauschen die beiden.
func waehle(m: Dictionary, key: String, vorher: String) -> void:
	if not freund(key) or not im_kampf(key).is_empty() or not im_kampf(vorher).is_empty() and vorher != "":
		m.cfg.boss = vorher
		return
	for q in game.machines.list.values():
		if q.beh == "bossraum" and q.id != m.id and q.cfg.get("boss", "") == key:
			q.cfg.boss = vorher
			q.prog = 0
			game._machine_dirty[q.id] = true
	m.cfg.boss = key
	if key != vorher:
		m.prog = 0


func futter(key: String) -> Dictionary:
	return Defs._ids(Defs.mobs.get(key, {}).get("futter", {}), 1)


func nimmt(m: Dictionary, mat: int) -> bool:
	var f := futter(m.cfg.get("boss", ""))
	return f.has(mat) and int(m.buf.get(mat, 0)) < int(f[mat]) * FUTTER


func tick_raum(m: Dictionary) -> void:
	if m.fuel > 0 and game.world.tick % 60 == 0:
		m.fuel -= 1
	if m.on > 0 and game.world.tick % 6 == 0:
		var mat: int = game.machines._first(m.out)
		if mat >= 0 and game.world.try_output(m.x + m.w if m.dir > 0 else m.x - 1, m.y + m.h - 2, mat, m.id):
			game.machines._dec(m.out, mat)
			m.on -= 1
			m.mv = game.world.tick
			game.fabrik.raus(m)
	var key: String = m.cfg.get("boss", "")
	if not freund(key) or m.on >= VOLL or not im_kampf(key).is_empty():
		return
	if m.prog > 0:
		m.prog -= 1
		if m.prog == 0:
			var aus := Defs.mid(str(Defs.mobs[key].gibt))
			m.out[aus] = int(m.out.get(aus, 0)) + 1
			m.on += 1
			game.fabrik.gemacht(aus, 1)
			game.mobs._event(["mana_klein", m.x + m.w * 0.5, m.y - 12.0])
		return
	var f := futter(key)
	if f.is_empty() or not game._has(m.buf, f):
		return
	for mat in f:
		for k in int(f[mat]):
			game.machines._take(m, mat)
		game.fabrik.verbraucht(mat, int(f[mat]))
	m.prog = int(Defs.mobs[key].dauer)


func platz_frei(x: int, y: int, w: int) -> bool:
	if not game.sterne.daheim():
		return false
	for yy in range(y - KOPF, y):
		for xx in range(x, x + w):
			if game.world.is_wall(xx, yy) and not game.world.is_loose(xx, yy):
				return false
	return true


func fordere(m: Dictionary, pid: int) -> void:
	var key: String = m.cfg.get("boss", "")
	if not freund(key) or not im_kampf(key).is_empty():
		return
	var p: Node2D = game.players.get(pid)
	var name_: String = Defs.mobs[key].name
	if p == null or p.position.distance_to(Vector2(m.x + m.w * 0.5, m.y) * CELL) > 70.0 * CELL:
		game._toast_to(pid, "Geh näher zu %s." % name_)
	elif m.fuel > 0:
		game._toast_to(pid, "%s ruht sich noch %d Sekunden aus." % [name_, int(m.fuel)])
	elif not frei(m.x + m.w * 0.5, float(m.y), float(Defs.mobs[key].size)):
		game._toast_to(pid, "%s hat hier zu wenig Platz." % name_)
	else:
		var mx: float = m.x + m.w * 0.5
		_erscheine(key, mx, float(m.y), Rect2(mx - HALB, m.y - 70, HALB * 2.0, 90), m.id)
		game._broadcast_toast("%s freut sich auf einen Übungskampf!" % name_)


## Text fürs Maschinenfenster
func raum_text(m: Dictionary) -> String:
	var key: String = m.cfg.get("boss", "")
	if key == "":
		return "Noch leer. Besiege einen Boss in der Tiefe, dann zieht er hier ein."
	var d: Dictionary = Defs.mobs[key]
	var aus := Defs.mid(str(d.gibt))
	var t := "[b]%s[/b] macht aus %s einmal %s in %d Sekunden." % [d.name, Defs.ids_text(futter(key)), Defs.mat_name(aus), roundi(float(d.dauer) / 60.0)]
	for mat in futter(key):
		t += "\nFutter: %d / %d %s" % [int(m.buf.get(mat, 0)), int(futter(key)[mat]) * FUTTER, Defs.mat_name(mat)]
	t += "\nFertig: %d %s" % [int(m.on), Defs.mat_name(aus)]
	if not im_kampf(key).is_empty():
		t += "\n[color=#ffd84a]Übungskampf läuft.[/color]"
	elif int(m.prog) > 0:
		t += "\nArbeitet, noch %d Sekunden." % ceili(m.prog / 60.0)
	elif m.on >= VOLL:
		t += "\n[color=#ff8a7a]Voll: Die Ausgabe ist blockiert.[/color]"
	else:
		t += "\nWartet auf Futter: Band in die Seite führen oder mit G darauf schütten."
	t += "\nÜbungskampf: %s" % ("in %d Sekunden wieder möglich" % int(m.fuel) if m.fuel > 0 else "Beute " + Defs.ids_text(Defs._ids(d.wieder, 1)))
	return t


# ---------------------------------------------------------------- Zeichnen

func _process(_dt: float) -> void:
	if game.local == null or not neu():
		return
	queue_redraw()
	_balken.queue_redraw()


func _bild(key: String, welches: String) -> Texture2D:
	return Icons.art("boss_%s_%s" % [key, welches])


## Freunde, die zu Hause in ihrem Raum sitzen
func _draw() -> void:
	if game.local == null or not neu():
		return
	var t := Time.get_ticks_msec() / 1000.0
	var ich: Vector2 = game.local.position
	for m in game.machines.list.values():
		if m.beh != "bossraum":
			continue
		var key: String = m.cfg.get("boss", "")
		var fuss := Vector2(m.x + m.w * 0.5, m.y) * CELL
		if key == "" or absf(fuss.x - ich.x) > 1200.0 or not im_kampf(key).is_empty():
			continue
		var arbeitet := int(m.prog) > 0
		var welches := "schlaf" if int(m.fuel) > PAUSE / 2 else ("froh" if arbeitet and fmod(t, 3.0) < 1.5 or fmod(t + 1.0, 4.3) < 0.14 else "freund")
		_figur(self, key, welches, fuss, 1.0 + (0.035 * sin(t * 9.0) if arbeitet else 0.015 * sin(t * 2.0)), 0.0, -1.0 if ich.x < fuss.x else 1.0, t)
		if welches == "schlaf":
			_zzz(self, fuss + Vector2(16, -48), t)
		elif ich.distance_to(fuss) < 110.0 and fmod(t, 11.0) < 4.5:
			var worte: Array = Defs.mobs[key].get("worte", [])
			if not worte.is_empty():
				_sprich(self, fuss - Vector2(0, 74), str(worte[int(t / 11.0) % worte.size()]))


func _masstab(key: String) -> float:
	return float(Defs.mobs[key].size) * CELL / 46.0


func _figur(c: CanvasItem, key: String, welches: String, fuss: Vector2, hoch: float, dreh: float, dir: float, t: float, farbe: Color = Color.WHITE, gr: float = 1.0) -> void:
	var tex := _bild(key, welches)
	if tex == null:
		return
	var k := _masstab(key) * gr
	if key == "zwiebold":
		fuss.y -= 4.0 + 1.6 * sin(t * 2.2)
	c.draw_set_transform(fuss, dreh, Vector2(dir * k / sqrt(hoch), k * hoch))
	c.draw_texture_rect(tex, Rect2(-44, -76, 88, 80), false, farbe)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Kämpfender Boss, aufgerufen aus mobs._draw
func zeichne(c: CanvasItem, m: Dictionary, t: float) -> void:
	var key: String = m.type
	var an := int(m.get("an", RUHIG))
	var spiel: bool = m.get("spiel", false)
	var fuss := Vector2(m.x, m.y) * CELL
	var hpf := _anteil(m)
	var hoch := clampf(1.0 - float(m.get("vy", 0.0)) * 0.05, 0.88, 1.14) + 0.02 * sin(t * 4.0)
	var dreh := 0.0
	var farbe := Color.WHITE
	var welches := "eifer" if spiel else "boese"
	match an:
		AUSHOLEN:
			welches = "eifer" if spiel else "wut"
			hoch *= 0.9
			fuss.x += sin(t * 70.0) * 1.2
		ANGRIFF:
			welches = "eifer" if spiel else "wut"
			dreh = float(m.get("face", 1)) * 0.12
		BENOMMEN:
			welches = "schlaf" if spiel else "benommen"
			dreh = sin(t * 5.0) * 0.07
		SCHLAF:
			welches = "benommen"
			hoch = 0.94 + 0.03 * sin(t * 1.5)
			farbe = Color(0.62, 0.6, 0.75)
		FREUND:
			welches = "froh"
			hoch = 1.0 + 0.05 * absf(sin(t * 7.0))
	var gr := 1.0
	if key == "zwiebold" and not spiel and an != FREUND:
		gr = 1.0 if hpf > 0.66 else (0.93 if hpf > 0.33 else 0.86)      # verliert Schale um Schale
	_figur(c, key, welches, fuss, hoch, dreh, float(m.get("face", 1)), t, farbe, gr)
	var kopf := fuss - Vector2(0, 52.0 * _masstab(key))
	match an:
		BENOMMEN:
			for q in 5:
				var a := t * 4.0 + TAU * q / 5.0
				var p := kopf + Vector2(cos(a) * 17.0, sin(a) * 4.5 - 4.0)
				c.draw_circle(p, 2.6, Color("#8a5a10"))
				c.draw_circle(p, 1.9, Color("#ffe27a"))
		SCHLAF:
			_zzz(c, kopf + Vector2(14, 0), t)
		AUSHOLEN:
			c.draw_circle(kopf + Vector2(0, -16), 6.0, Color("#e23b2e"))
			c.draw_rect(Rect2(kopf + Vector2(-1, -20), Vector2(2, 5)), Color.WHITE)
			c.draw_rect(Rect2(kopf + Vector2(-1, -14), Vector2(2, 2)), Color.WHITE)
		FREUND:
			_sprich(c, kopf - Vector2(0, 20), str(Defs.mobs[key].get("gut" if spiel else "danke", "Danke!")))


func _zzz(c: CanvasItem, at: Vector2, t: float) -> void:
	for k in 3:
		var f := fmod(t * 0.4 + k / 3.0, 1.0)
		c.draw_string(_font, at + Vector2(f * 10.0, -f * 20.0), "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 7 + int(f * 5.0), Color(0.9, 0.95, 1.0, sin(f * PI)))


func _sprich(c: CanvasItem, at: Vector2, text: String) -> void:
	var b := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 32) / 4.0
	var r := Rect2(at - Vector2(b.x * 0.5 + 4.0, b.y + 3.0), b + Vector2(8, 4))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#fff8ea")
	sb.border_color = Color("#4a3626")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	c.draw_style_box(sb, r)
	c.draw_colored_polygon(PackedVector2Array([Vector2(at.x - 3, r.end.y - 1.5), Vector2(at.x + 3, r.end.y - 1.5), Vector2(at.x, r.end.y + 4)]), Color("#fff8ea"))
	c.draw_set_transform(Vector2(r.position.x + 4.0, r.end.y - 4.0), 0.0, Vector2(0.25, 0.25))      # groß gesetzt und verkleinert bleibt die Schrift scharf
	c.draw_string(_font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color("#33241a"))
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _anteil(m: Dictionary) -> float:
	return clampf(float(m.hp) / float(m.mh), 0.0, 1.0) if m.has("mh") else float(m.get("hpf", 1.0))


## Lebensbalken oben in der Mitte
func _zeichne_balken() -> void:
	if game.local == null or not neu() or not game.hud.visible or game.hud.pad_window() != null:
		return
	for m in game.mobs.list:
		if not ANGRIFFE.has(m.type) or int(m.get("an", 0)) in [SCHLAF, FREUND] or Vector2(m.x, m.y).distance_to(game.local.position / CELL) > 170.0:
			continue
		var b := 460.0
		var p := Vector2((_balken.size.x - b) * 0.5, _balken.size.y - 178.0)
		var name_: String = Defs.mobs[m.type].name + ("  (Übungskampf)" if m.get("spiel", false) else "")
		_balken.draw_string_outline(_font, p + Vector2(0, -6), name_, HORIZONTAL_ALIGNMENT_CENTER, b, 18, 6, Color("#191921"))
		_balken.draw_string(_font, p + Vector2(0, -6), name_, HORIZONTAL_ALIGNMENT_CENTER, b, 18, Color.WHITE)
		_balken.draw_rect(Rect2(p - Vector2(3, 3), Vector2(b + 6, 18)), Color("#191921"))
		_balken.draw_rect(Rect2(p, Vector2(b * _anteil(m), 12)), Color.from_string(str(Defs.mobs[m.type].color), Color.RED))
		_balken.draw_rect(Rect2(p + Vector2(b * 0.5 - 1, 0), Vector2(2, 12)), Color("#191921"))
		return


# ---------------------------------------------------------------- Probe (--boss=…)

## Für Bildschirmfotos und Prüfungen: leere Höhle mit einem Boss oder drei bewohnte Bossräume. Nur in frischen Testwelten.
func probe(was: String) -> void:
	game.evo.regeln = REGELN
	game.evo.stufe = game.EvoScript.ARME
	var w: Node2D = game.world
	var r := Rect2i(game.spawn.x - 85, game.spawn.y + 80, 170, 56)
	var stein := Defs.mid("stein")
	for y in range(r.position.y - 4, r.end.y + 4):
		for x in range(r.position.x - 4, r.end.x + 4):
			w.cells[y * w.W + x] = 0 if r.has_point(Vector2i(x, y)) else stein | 128
	w.mark_all_dirty()
	game.local.position = Vector2(r.position.x + 45, r.end.y - 0.5) * CELL
	if was != "raum":
		setze_hoehlen([{"key": was, "x": r.position.x, "y": r.position.y, "w": r.size.x, "h": r.size.y}])
		return
	setze_hoehlen([])
	siege = {"ruebrecht": 1, "kuerbrand": 1, "zwiebold": 1}
	for k in 3:
		var m: Dictionary = game.machines.create("bossraum", r.position.x + 6 + k * 54, r.end.y - 5, 1, 0)
		for mat in futter(ANGRIFFE.keys()[k]):
			m.buf[mat] = 40
			m.n = 40
	_ordne()
