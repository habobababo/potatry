extends Node2D
## Gegner (Tomaten nachts, Faulige als Truhenwächter), Geschosse und kleine Effekte.
## Der Host simuliert, Clients bekommen 20× pro Sekunde den Zustand und zeichnen nur.
## Einheiten: Zellen und Ticks (60 Ticks = 1 s), Position = Mitte unten (Füße).

const CELL := 2
const GRAV := 0.12
const MAX_MOBS := 36
const HIT_COOLDOWN := 45
const SIGHT := 320.0          # Zellen: so weit sehen Tomaten Spieler
const DESPAWN := 420.0
const GUARD_SPAWN := 135.0    # so nah muss jemand an eine Truhe, damit die Wächter erscheinen
const GUARD_GONE := 300.0
const GUARD_SIGHT := 85.0
const GUARD_LEASH := 110.0    # weiter laufen sie nicht von der Truhe weg
const TIEF_WEG := 230.0       # so weit weg verschwinden umherstreifende Faulige wieder
const TIEF_RUHE := 45.0       # näher an Maschinen erscheinen sie nicht
# je Schicht von oben nach unten (alte Karten haben drei, neue fünf)
const MAL_LEBEN := [1.0, 1.8, 3.0, 4.2, 5.5]
const MAL_SCHADEN := [1.0, 1.5, 2.2, 2.8, 3.4]
const MAL_BEUTE := [1.0, 1.5, 2.0, 2.5, 3.0]
const TIEF_TON := [Color.WHITE, Color(1.0, 0.78, 0.72), Color(0.78, 0.7, 1.0), Color(1.0, 0.62, 0.45), Color(0.8, 0.5, 0.95)]

var world: Node2D
var game: Node2D
var list: Array = []          # {id, type, x, y, vx, vy, hp, cd, jt, ground, face}
var shots: Array = []         # {x, y, vx, vy, g, dmg, mat, blast, life}
var fx: Array = []            # {k, x, y, t, c, ...} – nur Anzeige
var markers: Array = []       # {x, y, t, text}
var next_id := 1
var _spawn_t := 120
var _guard_t := 60
var _events: Array = []       # Effekte für die Clients seit dem letzten Senden
var _font: Font


func _ready() -> void:
	z_index = 4
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_font = ThemeDB.fallback_font


func def(m: Dictionary) -> Dictionary:
	return Defs.mobs.get(m.type, {})


# ---------------------------------------------------------------- Host: Ablauf

func tick() -> void:
	if game.is_night() and game.sterne.daheim() and not game.evo.gemuetlich:
		_spawn_t -= 1
		if _spawn_t <= 0:
			var n: int = maxi(1, game.players.size())
			_spawn_t = randi_range(110, 220) / n + 40
			if list.filter(func(q): return not q.has("home") and not q.has("tief") and not q.has("boss")).size() < mini(MAX_MOBS, 6 + 3 * n + 2 * game.nights):
				_try_spawn()
	_guard_t -= 1
	if _guard_t <= 0:
		_guard_t = 30
		_tick_guards()
		_tick_tiefe()
	var i := 0
	while i < list.size():
		var m: Dictionary = list[i]
		_step_mob(m)
		if m.hp <= 0 and m.has("boss"):
			game.on_kill(m)
			game.bosse.besiegt(m)
		elif m.hp <= 0:
			game.on_kill(m)
			_kill(m, true)
			list.remove_at(i)
			continue
		if m.get("gone", false):
			list.remove_at(i)
			continue
		i += 1
	_step_shots()


## Wächter gehören zur Truhe (cfg.guards): Sie erscheinen, wenn jemand näher kommt, und
## verschwinden, wenn alle weit weg sind. Besiegte kommen nicht wieder.
func _tick_guards() -> void:
	for c in game.machines.list.values():
		if c.beh != "truhe" or c.cfg.get("open", false) or c.cfg.get("guards", []).is_empty():
			continue
		var home := Vector2(c.x + c.w * 0.5, c.y + c.h)
		var d := 1e9
		for p in game.players.values():
			d = minf(d, home.distance_to(p.position / CELL))
		var mine: Array = list.filter(func(q): return q.get("home", 0) == c.id)
		if d > GUARD_GONE:
			for q in mine:
				list.erase(q)
		elif mine.is_empty() and d < GUARD_SPAWN:
			for type in c.cfg.guards:
				if Defs.mobs.has(type):
					_spawn_guard(type, c.id, home)


## Gegner stärker machen, je tiefer sie hausen
func _staerke(m: Dictionary) -> void:
	m.st = game.schicht(Vector2(m.x, m.y))
	m.hp = float(def(m).get("hp", 10)) * float(MAL_LEBEN[m.st])
	m.mh = m.hp


func _schaden(m: Dictionary, n: float) -> float:
	return n * float(MAL_SCHADEN[int(m.get("st", 0))])


## Unterhalb der ersten Grenze streifen Faulige auch ohne Truhe umher (Welten ab 1.0)
func _tick_tiefe() -> void:
	if not game.schichten():
		return
	for p in game.players.values():
		var pc: Vector2 = p.position / CELL
		var L: int = game.schicht(pc)
		if L == 0 or p.sleeping_bed != 0 or randf() > 0.05:
			continue
		if list.filter(func(q): return q.has("tief") and pc.distance_to(Vector2(q.x, q.y)) < TIEF_WEG).size() >= mini(4, 1 + L):
			continue
		_spawn_tief(pc, L)


func _spawn_tief(pc: Vector2, L: int) -> void:
	var type: String = ["faulspross", "faulspross", "faulspucker", "faulbrocken"][randi() % mini(4, 2 + L)]
	if not Defs.mobs.has(type):
		return
	var s := float(Defs.mobs[type].get("size", 6))
	for versuch in 12:
		var x := pc.x + (1.0 if randf() < 0.5 else -1.0) * randf_range(60, 125)
		var y := pc.y + randf_range(-50, 50)
		if x < 12 or x > world.W - 12 or y > world.H - 12 or _box_blocked(x, y, s):
			continue
		for k in 60:
			if _box_blocked(x, y + 1.0, s):
				break
			y += 1.0
		if game.schicht(Vector2(x, y)) != L or world.is_liquid(int(x), int(y) - 1):
			continue
		for q in game.machines.list.values():
			if q.beh != "truhe" and Vector2(clampf(x, q.x, q.x + q.w), clampf(y, q.y, q.y + q.h)).distance_to(Vector2(x, y)) < TIEF_RUHE:
				return
		var m := {"id": next_id, "type": type, "x": x, "y": y, "vx": 0.0, "vy": 0.0, "hp": 1.0, "cd": 0, "jt": randi_range(10, 60),
			"ground": false, "face": 1, "tief": true, "spit": randi_range(60, 150)}
		_staerke(m)
		next_id += 1
		list.append(m)
		return


func _spawn_guard(type: String, chest_id: int, home: Vector2) -> void:
	var s := float(Defs.mobs[type].get("size", 6))
	var m := {"id": next_id, "type": type, "x": home.x, "y": home.y - 7.0, "vx": 0.0, "vy": 0.0,
		"hp": float(Defs.mobs[type].get("hp", 10)), "cd": 0, "jt": randi_range(10, 60), "ground": false, "face": 1,
		"home": chest_id, "hx": home.x, "hy": home.y, "spit": randi_range(40, 120)}
	for attempt in 14:
		var x := home.x + randf_range(-26, 26)
		var y := home.y - randf_range(0, 12)
		if not _box_blocked(x, y, s):
			m.x = x
			m.y = y
			break
	_staerke(m)
	next_id += 1
	list.append(m)


func _try_spawn() -> void:
	var ps: Array = game.players.values()
	if ps.is_empty():
		return
	var p: Node2D = ps[randi() % ps.size()]
	var pc := Vector2(p.position.x / CELL, p.position.y / CELL)
	for attempt in 6:
		var x := int(pc.x + (1 if randf() < 0.5 else -1) * randf_range(120, 210))
		if x < 12 or x > world.W - 12:
			continue
		# Oberfläche suchen: erste belegte Zelle von oben; in Seen wird nichts gespawnt
		var y := 1
		while y < world.H - 2 and world.cells[y * world.W + x] == 0:
			y += 1
		if world.is_liquid(x, y) or y >= world.H - 10 or not world.is_wall(x, y):
			continue
		var type := _pick_type()
		if type == "":
			return
		var s := float(Defs.mobs[type].get("size", 6))
		var m := {"id": next_id, "type": type, "x": float(x), "y": float(y) - 1.0, "vx": 0.0, "vy": 0.0,
			"hp": float(Defs.mobs[type].get("hp", 10)), "cd": 0, "jt": randi_range(10, 40), "ground": false, "face": 1}
		if _box_blocked(m.x, m.y, s):
			continue
		next_id += 1
		list.append(m)
		return


func _pick_type() -> String:
	var total := 0.0
	var opts: Array = []
	for k in Defs.mobs:
		var d: Dictionary = Defs.mobs[k]
		if d.get("cave", false):
			continue
		if int(d.get("from_night", 1)) <= game.nights:
			total += float(d.get("weight", 1))
			opts.append(k)
	var r := randf() * total
	for k in opts:
		r -= float(Defs.mobs[k].get("weight", 1))
		if r <= 0.0:
			return k
	return opts[0] if not opts.is_empty() else ""


func _box_blocked(x: float, y: float, s: float) -> bool:
	var x0 := int(floor(x - s * 0.5))
	var x1 := int(floor(x + s * 0.5 - 0.01))
	var y0 := int(floor(y - s))
	var y1 := int(floor(y - 0.01))
	for yy in range(y0, y1 + 1):
		for xx in range(x0, x1 + 1):
			if world.is_wall(xx, yy):
				return true
	return false


func _nearest_player(m: Dictionary) -> Node2D:
	var best: Node2D = null
	var guard := m.has("home")
	var bd := GUARD_SIGHT if guard or m.has("tief") else SIGHT
	for p in game.players.values():
		if guard and Vector2(m.hx, m.hy).distance_to(p.position / CELL) > GUARD_LEASH:
			continue
		var d := Vector2(m.x, m.y).distance_to(p.position / CELL)
		if d < bd:
			bd = d
			best = p
	return best


func _step_mob(m: Dictionary) -> void:
	if m.has("boss"):
		game.bosse.schritt(m)
		return
	var d := def(m)
	var s := float(d.get("size", 6))
	var target := _nearest_player(m)
	var guard := m.has("home")
	var tief := m.has("tief")
	if target == null and tief:
		if game.players.values().all(func(p): return Vector2(m.x, m.y).distance_to(p.position / CELL) > TIEF_WEG):
			m.gone = true
			return
	elif target == null and not guard:
		# niemand in der Nähe: tagsüber verschwinden, nachts herumhüpfen
		var far := true
		for p in game.players.values():
			if Vector2(m.x, m.y).distance_to(p.position / CELL) < DESPAWN:
				far = false
		if far and not game.is_night():
			m.gone = true
			return
	var rooted := int(m.get("root", 0)) > 0
	if rooted:
		m.root -= 1
	var in_liq: bool = world.is_liquid(int(m.x), int(m.y - s * 0.5))
	m.vy = clampf(m.vy + GRAV * world.schwere * (0.3 if in_liq else 1.0), -6.0, 5.0)
	if in_liq:
		m.vy -= 0.08
	if m.ground:
		m.vx *= 0.7
		m.jt -= 1
		if rooted:
			m.vx = 0.0
		elif m.jt <= 0:
			var dir := float(m.face)
			if target:
				dir = signf(target.position.x / CELL - m.x)
				if dir == 0.0:
					dir = 1.0
			elif guard and absf(m.hx - m.x) > 18.0:
				dir = signf(m.hx - m.x)       # zurück zur Truhe
			elif randf() < 0.3:
				dir = -dir
			m.face = int(dir)
			m.vx = dir * float(d.get("speed", 0.5)) * randf_range(1.6, 2.4)
			m.vy = -float(d.get("jump", 1.8)) * randf_range(0.85, 1.05)
			m.jt = randi_range(18, 42) if target or not guard else randi_range(60, 140)
			m.ground = false
	# waagrecht
	var dx: float = m.vx
	var steps := int(ceil(absf(dx) / 0.5))
	for k in steps:
		var nx: float = m.x + dx / steps
		if _box_blocked(nx, m.y, s):
			# kleine Stufen hochrutschen
			if m.ground and not _box_blocked(nx, m.y - 1.5, s):
				m.x = nx
				m.y -= 1.5
				continue
			m.vx = -m.vx * 0.3
			break
		m.x = nx
	# senkrecht
	var dy: float = m.vy
	steps = int(ceil(absf(dy) / 0.5))
	m.ground = false
	for k in steps:
		var ny: float = m.y + dy / steps
		if _box_blocked(m.x, ny, s):
			if m.vy > 0:
				m.ground = true
			m.vy = 0.0
			break
		m.y = ny
	if not m.ground and m.vy >= 0 and _box_blocked(m.x, m.y + 0.5, s):
		m.ground = true
	# verschüttet: nach oben schieben
	if _box_blocked(m.x, m.y, s):
		for k in 20:
			m.y -= 1.0
			if not _box_blocked(m.x, m.y, s):
				break
	m.x = clampf(m.x, 4.0, world.W - 4.0)
	if m.y > world.H:
		m.gone = true
	# Lava
	if world.get_mat(int(m.x), int(m.y)) == Defs.mid("lava"):
		m.hp -= 2.0
	# Sonne: tagsüber faulen Tomaten weg
	if guard or tief:
		_spit(m, d, s, target)
	elif not game.is_night():
		m.hp -= 0.25
		if randi() % 20 == 0:
			_event(["rauch", m.x, m.y - s])
	# Kontakt mit Spielern
	if m.cd > 0:
		m.cd -= 1
		return
	for pid in game.players:
		var p: Node2D = game.players[pid]
		if p.sleeping_bed != 0:
			continue
		var pc: Vector2 = p.position / CELL
		if absf(pc.x - m.x) < s * 0.5 + 2.0 and pc.y > m.y - s - 1.0 and pc.y - 7.5 < m.y:
			game.damage_player(pid, _schaden(m, float(d.get("damage", 8))), m.x)
			m.cd = HIT_COOLDOWN
			m.vx = -signf(pc.x - m.x) * 1.2
			m.vy = -0.8
			break


## Faulspucker: spuckt im Bogen auf den nächsten Spieler
func _spit(m: Dictionary, d: Dictionary, s: float, target: Node2D) -> void:
	if not d.has("spit") or target == null:
		return
	m.spit -= 1
	if m.spit > 0:
		return
	m.spit = randi_range(90, 150)
	var from := Vector2(m.x, m.y - s * 0.8)
	var to := target.position / CELL - Vector2(0, 4)
	var ticks := clampf(from.distance_to(to) / 1.6, 14.0, 60.0)
	var g := 0.05
	var v := (to - from) / ticks - Vector2(0, 0.5 * g * ticks)
	shots.append({"x": from.x, "y": from.y, "vx": v.x, "vy": v.y, "g": g, "dmg": _schaden(m, float(d.spit)), "mat": -2, "blast": 0.0, "life": 200, "foe": true})


func hurt(m: Dictionary, dmg: float, kx: float, by: int = 0) -> void:
	if m.has("boss"):
		game.bosse.treffer(m, dmg, by)
		return
	if int(m.get("root", 0)) > 0:
		dmg *= 1.0 + float(m.get("root_bonus", 0.0))
		kx *= 0.2
	m.hp -= dmg
	if by != 0:
		m.by = by
	m.vx += kx
	m.vy = minf(m.vy, -0.6)
	_event(["treffer", m.x, m.y - float(def(m).get("size", 6)) * 0.5])


func _kill(m: Dictionary, drop: bool) -> void:
	var d := def(m)
	var s := float(d.get("size", 6))
	_event(["platsch", m.x, m.y - s * 0.5, s, str(d.get("color", "#d8322a"))])
	if m.has("home"):
		var c: Dictionary = game.machines.list.get(m.home, {})
		if not c.is_empty():
			c.cfg.guards.erase(m.type)
			game.guard_down(c)
	if not drop:
		return
	if (d.get("cave", false) or m.has("tief")) and randf() < float(game.held.D.get("gegner_trank", 0.0)):
		var tr := Defs.mid("heiltrank")
		if tr > 0:
			world.spawn_flying(m.x, m.y - s * 0.6, randf_range(-0.5, 0.5), -1.4, tr)
	var dr: Dictionary = d.get("drop", {})
	for k in dr:
		var id := Defs.mid(k)
		if id < 0:
			continue
		for n in roundi(int(dr[k]) * float(MAL_BEUTE[int(m.get("st", 0))])):
			world.spawn_flying(m.x + randf_range(-s, s) * 0.4, m.y - s * 0.6, randf_range(-0.8, 0.8), randf_range(-1.6, -0.4), id)


## Morgens: alle Tomaten zerplatzen (ohne Beute). Wächter bleiben bei ihren Truhen.
func clear_all() -> void:
	for m in list:
		if not m.has("home") and not m.has("tief") and not m.has("boss"):
			_kill(m, false)
	list = list.filter(func(m): return m.has("home") or m.has("tief") or m.has("boss"))
	shots.clear()


# ---------------------------------------------------------------- Waffen

## Liegt zwischen a und b nichts Festes? Offene Türen zählen als frei.
func _sicht(a: Vector2, b: Vector2) -> bool:
	var n := ceili(a.distance_to(b) / 0.5)
	for k in range(1, n + 1):
		var p := a.lerp(b, float(k) / n)
		var x := floori(p.x)
		var y := floori(p.y)
		if world.is_wall(x, y):
			var t: Dictionary = game.machines.at_cell(x, y)
			if t.is_empty() or t.beh != "tuer" or not game.machines._door_open(t):
				return false
	return true


## Nahkampf: trifft alle Tomaten im Kegel vor dem Spieler
func melee(origin: Vector2, aim: Vector2, w: Dictionary, by: int = 0) -> int:
	var pk: Dictionary = game.perk_of(by)
	var dir := (aim - origin).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	var rng := float(w.get("range", 14))
	var hits := 0
	for m in list:
		var s := float(def(m).get("size", 6))
		var c := Vector2(m.x, m.y - s * 0.5)
		var v := c - origin
		if v.length() > rng + s * 0.5:
			continue
		if v.length() > 3.0 and dir.dot(v.normalized()) < 0.35:
			continue
		if not (_sicht(origin, c) or _sicht(origin, c - Vector2(0, s * 0.35)) or _sicht(origin, c + Vector2(0, s * 0.35))):
			continue               # Wand dazwischen
		if str(pk.get("art", "")) == "wurzelgriff" and not m.has("boss"):
			var t := int(float(pk.get("dauer", 1.5)) * 60.0 * (0.5 if s >= 12.0 else 1.0))
			if int(m.get("root", 0)) < t:
				m.root = t
				m.root_bonus = float(pk.get("bonus", 0.25))
				_event(["fessel", m.x, m.y, s])
		hurt(m, float(w.get("damage", 4)), dir.x * 1.6, by)
		_event(["klirr", c.x, c.y])
		hits += 1
	return hits


func shoot(origin: Vector2, aim: Vector2, w: Dictionary, mat: int, by: int = 0) -> void:
	var pk: Dictionary = game.perk_of(by)
	var pierce := (int(pk.get("durchschlag", 1)) if str(pk.get("art", "")) == "schaelschuss" else 0) + int(w.get("durchschlag", 0))
	var dir := (aim - origin).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	var spd := float(w.get("speed", 4))
	var spread := deg_to_rad(float(w.get("spread", 2)))
	for k in int(w.get("pellets", 1)):
		var v := dir.rotated(randf_range(-spread, spread) * 0.5) * spd * randf_range(0.92, 1.05)
		shots.append({"x": origin.x + dir.x * 3.0, "y": origin.y + dir.y * 3.0, "vx": v.x, "vy": v.y,
			"g": float(w.get("gravity", 0.06)), "dmg": float(w.get("damage", 3)), "mat": mat,
			"blast": float(w.get("blast", 0)), "life": 240, "by": by, "pierce": pierce, "hits": []})


func _step_shots() -> void:
	var i := 0
	while i < shots.size():
		var s: Dictionary = shots[i]
		s.vy += s.g
		s.life -= 1
		var steps := int(ceil(maxf(absf(s.vx), absf(s.vy)) / 0.7))
		var done := false
		for k in steps:
			var nx: float = s.x + s.vx / steps
			var ny: float = s.y + s.vy / steps
			if s.get("foe", false):
				var pid := _player_at(nx, ny)
				if pid != 0:
					game.damage_player(pid, s.dmg, s.x)
					_event(["treffer", nx, ny])
					done = true
					break
			var hit: Dictionary = {} if s.get("foe", false) else _mob_at(nx, ny, s.get("hits", []))
			if not hit.is_empty():
				if s.blast > 0:
					_explode(s, nx, ny)
				else:
					hurt(hit, s.dmg, signf(s.vx) * 0.6, int(s.get("by", 0)))
					if int(s.get("pierce", 0)) > 0:
						# Schälschuss: fliegt durch und trifft den nächsten
						s.pierce -= 1
						s.hits.append(hit.id)
						_event(["klirr", nx, ny])
						s.x = nx
						s.y = ny
						continue
				done = true
				break
			if world.is_wall(int(floor(nx)), int(floor(ny))):
				if s.blast > 0:
					_explode(s, s.x, s.y)
				elif s.mat >= 0 and not s.get("zauber", false) and randf() < 0.5:
					# Munition bleibt liegen und kann wieder aufgesaugt werden
					world._land(int(floor(s.x)), int(floor(s.y)), s.mat)
				done = true
				break
			s.x = nx
			s.y = ny
		if done or s.life <= 0 or s.y > world.H or s.x < 0 or s.x > world.W:
			shots.remove_at(i)
			continue
		i += 1


func _mob_at(x: float, y: float, skip: Array = []) -> Dictionary:
	for m in list:
		if not skip.is_empty() and skip.has(m.id):
			continue
		var s := float(def(m).get("size", 6))
		if absf(x - m.x) <= s * 0.5 + 0.5 and y <= m.y + 0.5 and y >= m.y - s - 0.5:
			return m
	return {}


func _player_at(x: float, y: float) -> int:
	for pid in game.players:
		var p: Node2D = game.players[pid]
		var c: Vector2 = p.position / CELL
		if p.sleeping_bed == 0 and absf(x - c.x) < 3.0 and y < c.y + 0.5 and y > c.y - 8.5:
			return pid
	return 0


func _explode(s: Dictionary, x: float, y: float) -> void:
	var r: float = s.blast
	for m in list:
		var sz := float(def(m).get("size", 6))
		var d := Vector2(m.x, m.y - sz * 0.5).distance_to(Vector2(x, y))
		if d < r + sz * 0.5:
			hurt(m, s.dmg * clampf(1.2 - d / (r + sz * 0.5), 0.3, 1.0), signf(m.x - x) * 1.5, int(s.get("by", 0)))
	# Gelände lockern: festes Material im halben Radius fällt herunter
	var rr := int(r * 0.5)
	for dy in range(-rr, rr + 1):
		for dx in range(-rr, rr + 1):
			if dx * dx + dy * dy > rr * rr:
				continue
			var cx := int(x) + dx
			var cy := int(y) + dy
			if not world.inside(cx, cy):
				continue
			var c: int = world.cells[cy * world.W + cx]
			if c >= world.FIXED and Defs.hardness[c & 127] > 0 and Defs.kind[c & 127] == Defs.POWDER and Defs.level[c & 127] < 2:
				world.set_cell(cx, cy, c & 127)
	_event(["knall", x, y, r])


## Manaentladung (Rissling): Stoßwelle um einen Punkt
func burst(c: Vector2, r: float, dmg: float, push: float, by: int) -> void:
	for m in list:
		var sz := float(def(m).get("size", 6))
		var d := Vector2(m.x, m.y - sz * 0.5).distance_to(c)
		if d < r + sz * 0.5:
			hurt(m, dmg, signf(m.x - c.x) * push * (1.0 if sz < 12.0 else 0.5), by)
			if not m.has("boss"):
				m.vy = minf(m.vy, -1.4)
	_event(["entladung", c.x, c.y, r])


# ---------------------------------------------------------------- Markierung (z. B. Loch im Haus)

func mark(x: float, y: float, text: String) -> void:
	markers.append({"x": x, "y": y, "t": 7.0, "text": text})


# ---------------------------------------------------------------- Netz

func _event(e: Array) -> void:
	_events.append(e)
	_play(e)


func encode() -> Array:
	var ms := PackedFloat32Array()
	var types: Array = []
	for m in list:
		var d := def(m)
		ms.append_array([m.x, m.y, clampf(m.hp / float(m.get("mh", d.get("hp", 10))), 0.0, 1.0), m.vy, m.face, m.id, int(m.get("root", 0)), int(m.get("st", 0)), int(m.get("an", 0)) + (10 if m.get("spiel", false) else 0)])
		types.append(m.type)
	var ss := PackedFloat32Array()
	for s in shots:
		ss.append_array([s.x, s.y, s.mat, s.vx, s.vy])
	var ev := _events
	_events = []
	return [ms, types, ss, ev]


func apply(data: Array) -> void:
	var ms: PackedFloat32Array = data[0]
	var types: Array = data[1]
	var old := {}
	for m in list:
		old[m.id] = m
	list = []
	for i in types.size():
		var o := i * 9
		var id := int(ms[o + 5])
		var m: Dictionary = old.get(id, {"x": ms[o], "y": ms[o + 1]})
		m.id = id
		m.type = types[i]
		m.tx = ms[o]
		m.ty = ms[o + 1]
		m.hpf = ms[o + 2]
		m.vy = ms[o + 3]
		m.face = int(ms[o + 4])
		m.root = int(ms[o + 6])
		m.st = int(ms[o + 7])
		m.an = int(ms[o + 8]) % 10
		m.spiel = ms[o + 8] >= 10.0
		list.append(m)
	shots = []
	var ss: PackedFloat32Array = data[2]
	for i in range(0, ss.size(), 5):
		shots.append({"x": ss[i], "y": ss[i + 1], "mat": int(ss[i + 2]), "vx": ss[i + 3], "vy": ss[i + 4]})
	for e in data[3]:
		_play(e)


# ---------------------------------------------------------------- Anzeige

func _play(e: Array) -> void:
	match e[0]:
		"platsch":
			for k in 14:
				fx.append({"k": "tropfen", "x": e[1], "y": e[2], "vx": randf_range(-1.2, 1.2), "vy": randf_range(-1.8, 0.2), "t": 0.6, "c": Color.from_string(str(e[4]) if e.size() > 4 else "#d8322a", Color.RED)})
		"treffer":
			for k in 4:
				fx.append({"k": "tropfen", "x": e[1], "y": e[2], "vx": randf_range(-0.8, 0.8), "vy": randf_range(-1.2, 0.0), "t": 0.3, "c": Color("#ff6a5a")})
		"brocken":
			# Abbau: Krümel in der Farbe des Materials
			for k in 5:
				fx.append({"k": "tropfen", "x": e[1] + randf_range(-2, 2), "y": e[2] + randf_range(-2, 2), "vx": randf_range(-0.9, 0.9), "vy": randf_range(-1.4, 0.0), "t": 0.4, "c": Defs.colors[int(e[3])]})
		"klirr":
			for k in 4:
				fx.append({"k": "tropfen", "x": e[1], "y": e[2], "vx": randf_range(-1.4, 1.4), "vy": randf_range(-1.4, 0.2), "t": 0.22, "c": Color("#ffe9a8")})
		"mana":
			for k in 26:
				var a := randf() * TAU
				fx.append({"k": "rauch", "x": e[1], "y": e[2], "vx": cos(a) * randf_range(0.2, 0.9), "vy": sin(a) * 0.7 - 0.3, "t": randf_range(0.5, 1.1), "c": Color("#1fd0de")})
		"mana_klein":
			for k in 8:
				var a := TAU * k / 8.0
				fx.append({"k": "rauch", "x": e[1], "y": e[2], "vx": cos(a) * 0.5, "vy": sin(a) * 0.5, "t": 0.4, "c": Color("#befffa")})
		"rauch":
			fx.append({"k": "rauch", "x": e[1], "y": e[2], "vx": 0.0, "vy": -0.3, "t": 0.8, "c": Color(0.6, 0.6, 0.6, 0.6)})
		"ausholen":
			for k in 10:
				var a := TAU * k / 10.0
				fx.append({"k": "funke", "x": e[1], "y": e[2], "vx": cos(a) * 1.3, "vy": sin(a) * 1.3, "t": 0.35, "c": Color("#ff6a4a")})
		"beben":
			# Stampfer: Staub läuft am Boden nach beiden Seiten
			for k in 24:
				var dir := 1.0 if k % 2 else -1.0
				fx.append({"k": "rauch", "x": e[1] + dir * randf_range(2, 8), "y": e[2] - randf_range(0, 2), "vx": dir * randf_range(0.2, 1.0) * e[3] / 14.0, "vy": randf_range(-0.35, 0.0), "t": randf_range(0.4, 0.9), "c": Color(0.62, 0.55, 0.5, 0.8)})
				fx.append({"k": "tropfen", "x": e[1] + dir * randf_range(0, e[3] * 0.7), "y": e[2] - 1.0, "vx": dir * 0.4, "vy": randf_range(-2.0, -0.6), "t": 0.5, "c": Color("#7a6c62")})
		"entladung":
			fx.append({"k": "welle", "x": e[1], "y": e[2], "r": e[3], "t": 0.45, "c": Color("#7ff6ff")})
			for k in 22:
				var a := randf() * TAU
				var sp := randf_range(0.8, 2.2)
				fx.append({"k": "funke", "x": e[1], "y": e[2], "vx": cos(a) * sp, "vy": sin(a) * sp, "t": randf_range(0.25, 0.5), "c": Color("#befffa") if k % 3 else Color("#1fbecc")})
		"heilung":
			for k in 10:
				fx.append({"k": "funke", "x": e[1] + randf_range(-3, 3), "y": e[2] + randf_range(-2, 3), "vx": randf_range(-0.15, 0.15), "vy": randf_range(-0.9, -0.4), "t": randf_range(0.5, 0.9), "c": [Color("#ffd75a"), Color("#c6f07a"), Color("#fff3b0")][k % 3]})
		"schild":
			fx.append({"k": "welle", "x": e[1], "y": e[2], "r": 7.0, "t": 0.3, "c": Color("#7fe6ee")})
			for k in 12:
				var a := TAU * k / 12.0
				fx.append({"k": "tropfen", "x": e[1] + cos(a) * 5.0, "y": e[2] + sin(a) * 5.0, "vx": cos(a) * 1.1, "vy": sin(a) * 1.1 - 0.4, "t": 0.45, "c": Color("#9ff0f4")})
		"zauber":
			# Fähigkeit oder Trank: Welle in der Farbe der Figur
			var zc := Color.from_string(str(e[4]) if e.size() > 4 else "#7ff6ff", Color("#7ff6ff"))
			fx.append({"k": "welle", "x": e[1], "y": e[2], "r": e[3], "t": 0.45, "c": zc})
			for k in mini(30, 10 + int(e[3])):
				var a := randf() * TAU
				var sp := randf_range(0.5, 1.6) * clampf(float(e[3]) / 20.0, 0.6, 2.5)
				fx.append({"k": "funke", "x": e[1], "y": e[2], "vx": cos(a) * sp, "vy": sin(a) * sp, "t": randf_range(0.25, 0.55), "c": zc.lightened(0.4) if k % 3 else zc})
		"stufe":
			# Stufenaufstieg: goldener Ring und aufsteigende Funken
			fx.append({"k": "welle", "x": e[1], "y": e[2], "r": 16.0, "t": 0.45, "c": Color("#ffd75a")})
			for k in 30:
				fx.append({"k": "funke", "x": e[1] + randf_range(-5, 5), "y": e[2] + randf_range(-2, 6), "vx": randf_range(-0.2, 0.2), "vy": randf_range(-1.6, -0.5), "t": randf_range(0.6, 1.2), "c": [Color("#ffd75a"), Color("#fff3b0"), Color("#7ff6ff")][k % 3]})
		"xp":
			fx.append({"k": "text", "x": e[1], "y": e[2], "vx": 0.0, "vy": -0.25, "t": 1.1, "c": Color("#ffe45a"), "text": "+%d XP" % int(e[3])})
		"fessel":
			for k in 8:
				fx.append({"k": "tropfen", "x": e[1] + randf_range(-e[3], e[3]) * 0.5, "y": e[2], "vx": randf_range(-0.4, 0.4), "vy": randf_range(-1.2, -0.4), "t": 0.35, "c": Color("#8a6238") if k % 2 else Color("#c9a06a")})
		"angriff":
			# der eigene Angriff läuft schon, seit geklickt wurde
			var p = game.players.get(int(e[1]))
			if p != null and not p.is_local:
				p.play_attack(str(e[2]))
		"knall":
			fx.append({"k": "knall", "x": e[1], "y": e[2], "r": e[3], "t": 0.35})
			for k in 18:
				var a := randf() * TAU
				fx.append({"k": "tropfen", "x": e[1], "y": e[2], "vx": cos(a) * randf_range(0.6, 2.2), "vy": sin(a) * randf_range(0.6, 2.0) - 0.5, "t": randf_range(0.3, 0.6), "c": [Color("#ffcf6a"), Color("#ff8a2a"), Color("#a8642c")][k % 3]})
			for k in 8:
				fx.append({"k": "rauch", "x": e[1] + randf_range(-4, 4), "y": e[2] + randf_range(-3, 3), "vx": randf_range(-0.3, 0.3), "vy": randf_range(-0.6, -0.2), "t": randf_range(0.5, 1.0), "c": Color(0.45, 0.4, 0.42, 0.6)})


## Rauch, Staub oder Splitter beim Abschuss (nur Anzeige)
func muzzle(at: Vector2, dir: Vector2, kind: String) -> void:
	var cols: Array = {"feuer": [Color(0.75, 0.72, 0.7, 0.7), Color(0.5, 0.47, 0.48, 0.7)], "glanz": [Color("#befffa"), Color("#bfe9f2")]}.get(kind, [Color("#a98662"), Color("#7b5236")])
	for k in {"feuer": 8, "glanz": 2}.get(kind, 4):
		var v := dir.rotated(randf_range(-0.5, 0.5)) * randf_range(0.2, 0.9)
		fx.append({"k": "rauch" if kind == "feuer" else "tropfen", "x": at.x, "y": at.y, "vx": v.x, "vy": v.y - (0.15 if kind == "feuer" else 0.0), "t": randf_range(0.25, 0.7), "c": cols[k % cols.size()]})


func _process(dt: float) -> void:
	if not game or not game.is_host:
		var f := clampf(dt * 14.0, 0.0, 1.0)
		for m in list:
			if m.has("tx"):
				m.x = lerpf(m.x, m.tx, f)
				m.y = lerpf(m.y, m.ty, f)
	var i := 0
	while i < fx.size():
		var e: Dictionary = fx[i]
		e.t -= dt
		if e.t <= 0.0:
			fx.remove_at(i)
			continue
		if e.has("vx"):
			e.x += e.vx * dt * 30.0
			e.y += e.vy * dt * 30.0
			if e.k == "tropfen":
				e.vy += 4.0 * dt
			elif e.k == "funke":
				e.vx *= 1.0 - dt * 3.0
				e.vy *= 1.0 - dt * 3.0
		i += 1
	i = 0
	while i < markers.size():
		markers[i].t -= dt
		if markers[i].t <= 0.0:
			markers.remove_at(i)
			continue
		i += 1
	queue_redraw()


func _draw() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for m in list:
		if def(m).get("boss", false):
			game.bosse.zeichne(self, m, t)
			continue
		var tex := Icons.art("gegner_" + str(m.type))
		if tex:
			_draw_sprite(m, t, tex)
		elif str(def(m).get("look", "")) == "faul":
			_draw_rot(m, t)
		else:
			_draw_tomato(m, t)
	for s in shots:
		if int(s.mat) == -2:
			draw_circle(Vector2(s.x, s.y) * CELL, 2.4, Color("#5f7a1e"))
			draw_circle(Vector2(s.x - 0.2, s.y - 0.2) * CELL, 1.3, Color("#b9dc4a"))
			continue
		if int(s.mat) < -2:
			_draw_wurf(s, t)
			continue
		var c: Color = Defs.colors[int(s.mat)] if int(s.mat) >= 0 else Color.WHITE
		_draw_shot(s, c, t)
	for e in fx:
		match e.k:
			"tropfen", "rauch":
				draw_rect(Rect2(e.x * CELL, e.y * CELL, CELL, CELL), Color(e.c, clampf(e.t * 2.0, 0.0, 1.0) * e.c.a))
			"text":
				var tp := Vector2(e.x, e.y) * CELL
				draw_string_outline(_font, tp + Vector2(-40, 0), e.text, HORIZONTAL_ALIGNMENT_CENTER, 80, 8, 3, Color(0, 0, 0, clampf(e.t * 2.0, 0.0, 0.8)))
				draw_string(_font, tp + Vector2(-40, 0), e.text, HORIZONTAL_ALIGNMENT_CENTER, 80, 8, Color(e.c, clampf(e.t * 2.0, 0.0, 1.0)))
			"funke":
				var fp := Vector2(e.x, e.y) * CELL
				draw_line(fp, fp - Vector2(e.vx, e.vy) * 2.2, Color(e.c, clampf(e.t * 3.0, 0.0, 1.0)), 1.0)
			"welle":
				var k: float = 1.0 - e.t / 0.45
				draw_arc(Vector2(e.x, e.y) * CELL, maxf(1.0, e.r * CELL * sqrt(k)), 0, TAU, 40, Color(e.c, 1.0 - k), 2.5 * (1.0 - k) + 0.5)
				draw_circle(Vector2(e.x, e.y) * CELL, e.r * CELL * sqrt(k), Color(e.c, 0.18 * (1.0 - k)))
			"knall":
				var k: float = 1.0 - e.t / 0.35
				var kp := Vector2(e.x, e.y) * CELL
				draw_circle(kp, e.r * CELL * sqrt(k), Color(1.0, 0.5, 0.15, 0.45 * (1.0 - k)))
				draw_circle(kp, e.r * CELL * 0.55 * (1.0 - k), Color(1.0, 0.92, 0.65, 0.9 * (1.0 - k)))
				draw_arc(kp, maxf(1.0, e.r * CELL * sqrt(k)), 0, TAU, 28, Color(1.0, 0.85, 0.5, 1.0 - k), 2.0)
	for mk in markers:
		var p := Vector2(mk.x, mk.y) * CELL
		var pulse := 6.0 + 3.0 * sin(t * 8.0)
		draw_arc(p, pulse, 0, TAU, 16, Color(1, 0.25, 0.2, 0.9), 2.0)
		draw_line(p + Vector2(-pulse, -pulse), p + Vector2(pulse, pulse), Color(1, 0.25, 0.2, 0.9), 1.5)
		draw_line(p + Vector2(-pulse, pulse), p + Vector2(pulse, -pulse), Color(1, 0.25, 0.2, 0.9), 1.5)
		draw_string(_font, p + Vector2(-60, -pulse - 4), mk.text, HORIZONTAL_ALIGNMENT_CENTER, 120, 7, Color(1, 0.9, 0.85))


## Geschosse der Bosse: -3 = Glut, -4 = Manakugel, -5 = Felsbrocken
func _draw_wurf(s: Dictionary, t: float) -> void:
	var p := Vector2(s.x, s.y) * CELL
	var v := Vector2(float(s.get("vx", 0.0)), float(s.get("vy", 0.0)))
	match int(s.mat):
		-3:
			for k in 3:
				draw_circle(p - v * (k + 1) * 1.6, 3.0 - k * 0.8, Color(1.0, 0.45 - k * 0.1, 0.1, 0.5 - k * 0.13))
			draw_circle(p, 3.8, Color("#c8321a"))
			draw_circle(p, 2.9, Color("#ff8a1e"))
			draw_circle(p - Vector2(0.5, 0.6), 1.5, Color("#ffe98a"))
		-4:
			draw_circle(p, 5.0 + sin(t * 12.0 + s.x) * 0.8, Color(0.6, 0.35, 1.0, 0.35))
			draw_circle(p, 3.0, Color("#7a3ad0"))
			draw_circle(p, 2.1, Color("#5ff0f6"))
			draw_circle(p - Vector2(0.4, 0.5), 0.9, Color.WHITE)
		_:
			var a: float = t * 5.0 + float(s.x)
			var ecken := PackedVector2Array()
			for k in 7:
				ecken.append(p + Vector2.from_angle(a + TAU * k / 7.0) * (4.6 if k % 2 else 3.7))
			draw_colored_polygon(ecken, Color("#4a4654"))
			draw_circle(p - Vector2(0.7, 0.9), 2.4, Color("#8b8798"))


## Geschosse: Spur in Flugrichtung, Form nach Munition
func _draw_shot(s: Dictionary, c: Color, t: float) -> void:
	var p := Vector2(s.x, s.y) * CELL
	var v := Vector2(float(s.get("vx", 1.0)), float(s.get("vy", 0.0)))
	var d := v.normalized()
	var side := d.orthogonal()
	var key := Defs.mat_key(int(s.mat))
	var trail: Color = {"kohle": Color("#ff8a2a"), "ofenkartoffel": Color("#ffb52e"), "glas": Color("#befffa")}.get(key, c)
	var wd := 2.6 if key == "ofenkartoffel" else 1.2
	draw_colored_polygon(PackedVector2Array([p + side * wd, p - side * wd, p - d * (5.0 + v.length() * 1.6)]), Color(trail, 0.45))
	match key:
		"glas":
			draw_colored_polygon(PackedVector2Array([p + d * 4.0, p + side * 1.4, p - d * 2.5, p - side * 1.4]), c)
			draw_line(p - d * 1.5, p + d * 3.5, Color.WHITE, 0.7)
		"kohle":
			draw_circle(p, 1.7, Color("#ff6a1e"))
			draw_circle(p, 1.0, Color("#ffe08a"))
		"ofenkartoffel":
			var a := t * 14.0
			draw_set_transform(p, a, Vector2(1.35, 1.0))
			draw_circle(Vector2.ZERO, 3.4, c.darkened(0.45))
			draw_circle(Vector2.ZERO, 2.7, c)
			draw_circle(Vector2(0.8, -0.6), 1.2, Color("#ffcf6a"))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_:
			draw_circle(p, 2.0, c.darkened(0.35))
			draw_circle(p - Vector2(0.3, 0.4), 1.3, c.lightened(0.12))


## Faulige: verdorbene Kartoffel mit Schimmelflecken und glühend grünen Augen (wie „the Rot“ in POTATUM)
func _draw_rot(m: Dictionary, t: float) -> void:
	var d := def(m)
	var s := float(d.get("size", 6)) * CELL
	var col := Color.from_string(str(d.get("color", "#7c6a4a")), Color.BROWN)
	var squash := clampf(1.0 + float(m.get("vy", 0.0)) * 0.1, 0.82, 1.2)
	var rx := s * 0.52 / sqrt(squash)
	var ry := s * 0.5 * squash
	var c := Vector2(m.x * CELL, m.y * CELL - ry)
	var f := float(m.get("face", 1))
	var rot := Color("#9fd63c")
	for k in [-0.6, -0.2, 0.25, 0.6]:
		var a := c + Vector2(k * rx, ry * 0.7)
		draw_line(a, a + Vector2(sin(t * 6.0 + k * 9.0) * s * 0.05 + k * 2.0, ry * 0.42), col.darkened(0.45), maxf(1.0, s * 0.07))
	var pts := PackedVector2Array()
	for k in 18:
		var a := TAU * k / 18.0
		var w := 1.0 + 0.09 * sin(a * 3.0 + float(int(m.id) % 7)) + 0.05 * sin(a * 5.0)
		pts.append(c + Vector2(cos(a) * rx * w, sin(a) * ry * w))
	draw_colored_polygon(pts, col)
	draw_polyline(pts + PackedVector2Array([pts[0]]), col.darkened(0.55), maxf(1.0, s * 0.06))
	for q in [[-0.5, -0.35, 0.2], [0.45, 0.4, 0.24], [-0.2, 0.5, 0.15], [0.35, -0.55, 0.13]]:
		draw_circle(c + Vector2(q[0] * rx, q[1] * ry), q[2] * rx, Color("#3f5a2a"))
		draw_circle(c + Vector2(q[0] * rx, q[1] * ry), q[2] * rx * 0.55, Color("#86a83c"))
	for e in [-0.32, 0.32]:
		var p := c + Vector2((e + 0.14 * f) * rx, -ry * 0.12)
		var er := maxf(0.9, s * 0.1)
		draw_circle(p, er * 1.7, Color(rot, 0.25))
		draw_circle(p, er, rot)
		draw_circle(p + Vector2(f * er * 0.35, 0), er * 0.45, Color("#16210a"))
		draw_line(p + Vector2(-er * 1.4, -er * (1.1 + 0.6 * signf(e))), p + Vector2(er * 1.4, -er * (1.1 - 0.6 * signf(e))), Color("#1e160e"), maxf(0.8, s * 0.05))
	var mw := rx * 0.42
	draw_rect(Rect2(c.x - mw + f * rx * 0.14, c.y + ry * 0.28, mw * 2.0, ry * 0.2), Color("#1e160e"))
	for k in 3:
		draw_rect(Rect2(c.x - mw + f * rx * 0.14 + mw * (0.25 + 0.6 * k), c.y + ry * 0.28, maxf(0.7, mw * 0.2), ry * 0.1), Color("#e6dcae"))
	_life_bar(m, d, c.x, c.y - ry - 6, s)


## Gerenderter Gegner (grafik/gegner_*): Bild x -12..12, Höhe -10..14 Einheiten, Körper rund 16 Einheiten breit
func _draw_sprite(m: Dictionary, t: float, tex: Texture2D) -> void:
	var d := def(m)
	var s := float(d.get("size", 6)) * CELL
	var k := s / 15.5
	var faul := str(d.get("look", "")) == "faul"
	var bot := 8.4 if faul else 7.2          # so weit reicht der Körper unter die Mitte
	var squash := clampf(1.0 + float(m.get("vy", 0.0)) * 0.1, 0.84, 1.18)
	var f := float(m.get("face", 1))
	var feet := Vector2(m.x * CELL, m.y * CELL + k * 0.6)
	var rooted := int(m.get("root", 0)) > 0
	var sway := 0.0 if rooted else sin(t * 3.0 + float(int(m.id) % 9)) * 0.05
	draw_set_transform(feet, sway, Vector2(f / sqrt(squash), squash))
	var st := clampi(int(m.get("st", 0)), 0, 2)
	if st > 0:
		# stärkere Gegner aus der Tiefe glühen
		draw_circle(Vector2(0, -8.0 * k), 11.0 * k, Color([Color("#ff6a4a"), Color("#9a6aff")][st - 1], 0.16 + 0.06 * sin(t * 4.0)))
	draw_texture_rect(tex, Rect2(-12.0 * k, -(14.0 + bot) * k, 24.0 * k, 24.0 * k), false, TIEF_TON[st])
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if rooted:
		# Wurzelgriff: Wurzeln halten die Füße fest
		var rc := Color("#8a6238")
		for q in 5:
			var x0 := (q - 2.0) * s * 0.18
			var h := s * (0.32 + 0.12 * sin(q * 2.1))
			var pts := PackedVector2Array([feet + Vector2(x0 * 1.3, 1), feet + Vector2(x0 * 0.9 + sin(t * 4.0 + q) * 0.6, -h * 0.55), feet + Vector2(x0 * 0.4, -h)])
			draw_polyline(pts, Color("#4d3420"), maxf(1.2, s * 0.08))
			draw_polyline(pts, rc, maxf(0.6, s * 0.04))
	_life_bar(m, d, feet.x, feet.y - (bot + 8.5) * k * squash - 4.0, s)


func _life_bar(m: Dictionary, d: Dictionary, x: float, y: float, s: float) -> void:
	var hpf := float(m.get("hpf", 1.0))
	if game and game.is_host:
		hpf = clampf(float(m.hp) / float(m.get("mh", d.get("hp", 10))), 0.0, 1.0)
	if hpf < 0.999:
		var w := maxf(8.0, s)
		draw_rect(Rect2(x - w * 0.5, y, w, 1.5), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(x - w * 0.5, y, w * hpf, 1.5), Color("#e24838"))


func _draw_tomato(m: Dictionary, t: float) -> void:
	var d := def(m)
	var s := float(d.get("size", 6)) * CELL
	var col := Color.from_string(str(d.get("color", "#d8322a")), Color.RED)
	var squash := clampf(1.0 + float(m.get("vy", 0.0)) * 0.12, 0.8, 1.25)
	var rx := s * 0.5 / sqrt(squash)
	var ry := s * 0.5 * squash
	var c := Vector2(m.x * CELL, m.y * CELL - ry)
	var pts := PackedVector2Array()
	for k in 20:
		var a := TAU * k / 20.0
		var wob := 1.0 + 0.06 * sin(a * 5.0 + t * 3.0)
		pts.append(c + Vector2(cos(a) * rx * wob, sin(a) * ry * wob))
	draw_colored_polygon(pts, col)
	draw_polyline(pts + PackedVector2Array([pts[0]]), col.darkened(0.45), 1.0)
	draw_circle(c + Vector2(-rx * 0.4, -ry * 0.4), maxf(1.0, s * 0.09), col.lightened(0.45))
	# Strunk
	var top := c + Vector2(0, -ry)
	var g := Color("#3f8f3a")
	for a in [-2.4, -1.57, -0.7]:
		draw_line(top, top + Vector2(cos(a), sin(a) * 0.4 + 0.5) * s * 0.28, g, maxf(1.0, s * 0.08))
	draw_line(top, top + Vector2(0, -s * 0.12), g, maxf(1.0, s * 0.07))
	# böse Augen
	var f := float(m.get("face", 1))
	var ey := c.y - ry * 0.1
	var er := maxf(0.8, s * 0.09)
	for ex in [-0.28, 0.28]:
		var e := Vector2(c.x + (ex + 0.12 * f) * rx * 2.0 * 0.5, ey)
		draw_circle(e, er, Color.WHITE)
		draw_circle(e + Vector2(f * er * 0.4, 0), er * 0.55, Color.BLACK)
		draw_line(e + Vector2(-er * 1.3 * signf(ex), -er * 1.6), e + Vector2(er * 1.1 * signf(ex), -er * 0.9), Color.BLACK, 1.0)
	_life_bar(m, d, c.x, c.y - ry - 6, s)
