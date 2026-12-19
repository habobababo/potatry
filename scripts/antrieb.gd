extends Node2D
## Holz- und Eisenzeit (Regelwerk 4, Welten ab 0.11): Antrieb durch Wind und Wasser, Baumfarm.
## Antrieb macht Maschinen bis doppelt so schnell. Ohne ihn laufen sie wie immer, nie langsamer.
## data/machines.json: "kraft" = so viel Antrieb nutzt eine Maschine, "liefert" + "reichweite" = so viel gibt ein Rad ab.

const CELL := 2
const SUCHE := 28              # so weit (Zellen) reicht ein Fäller zu jeder Seite
const STAU := 500              # so viel liegt höchstens im Fäller, bevor er wartet
const NACHWUCHS := [80.0, 120.0]   # Sekunden, bis ein vom Fäller geschlagener Baum nachwächst
const KEIMEN := [45.0, 75.0]       # Sekunden, bis aus einem Setzling ein Baum wird

var game: Node2D
var riemen: Array = []         # [Rad-ID, Maschinen-ID, Anteil 0..1]
var gepflanzt: Array = []      # [x, Boden-y] von Setzlingen: dort bleibt immer ein Stumpf
var _t := 0


func _ready() -> void:
	z_index = 1


func neu() -> bool:
	return game.evo.regeln >= 4


func tick() -> void:
	_t += 1
	if neu() and _t % 30 == 0:
		_verteile()
		if _t % 60 == 0:
			for peer in game.ready_peers:
				game.rpc_id(peer, "rx_antrieb", _stand_netz())


# ---------------------------------------------------------------- Wind und Wasser

## Antrieb, den ein Rad an dieser Stelle gerade abgibt
func leistung(type: String, x: int, y: int) -> float:
	var d: Dictionary = Defs.machines[type]
	var w: Node2D = game.world
	var voll := float(d.get("liefert", 0))
	if str(d.behavior) == "kessel":
		return voll
	if str(d.behavior) == "erdwaerme":
		# Lava bis 24 Zellen darunter; ab 120 Zellen läuft sie voll
		var lava := Defs.mid("lava")
		var n := 0
		for yy in range(y + int(d.h), mini(w.H - 1, y + int(d.h) + 24)):
			for xx in range(x, x + int(d.w)):
				if w.cells[yy * w.W + xx] == lava:
					n += 1
		return voll * clampf(n / 120.0, 0.0, 1.0) if n >= 20 else 0.0
	if str(d.behavior) == "managlut":
		return voll if game.fabrik.ader_unter(x, y + int(d.h), int(d.w), type) >= 0 else 0.0
	if str(d.behavior) == "wasserrad":
		# nass = Wasser direkt unter oder neben der unteren Hälfte
		var nass := 0
		for dx in int(d.w):
			for dy in 2:
				if w.is_liquid(x + dx, y + int(d.h) + dy) and w.get_mat(x + dx, y + int(d.h) + dy) == Defs.mid("wasser"):
					nass += 1
					break
		for dy in int(d.h) / 2:
			for sx in [x - 1, x + int(d.w)]:
				if w.is_liquid(sx, y + int(d.h) - 1 - dy) and w.get_mat(sx, y + int(d.h) - 1 - dy) == Defs.mid("wasser"):
					nass += 1
		return voll * clampf(nass / 6.0, 0.0, 1.0) if nass >= 2 else 0.0
	if not game.sterne.daheim():
		return 0.0            # auf fremden Planeten weht kein Wind
	# Wind: freier Himmel über der Nabe, oben weht es stärker und mal mehr, mal weniger
	var cx := x + int(d.w) / 2
	for yy in range(y - 1, 0, -1):
		if w.get_mat(cx, yy) > 0 and not w.is_tree(cx, yy):
			return 0.0
	var hoch := clampf(float(game.spawn.y - y - int(d.h)) / 100.0, 0.0, 1.0)
	return voll * (0.8 + 0.2 * sin(_t / 900.0 + x * 0.02)) * (1.0 + hoch * 0.5)


## Jedes Rad versorgt die nächsten Maschinen in Reichweite, bis seine Kraft aufgebraucht ist
func _verteile() -> void:
	var offen := {}
	var raeder: Array = []
	for m in game.machines.list.values():
		var d: Dictionary = Defs.machines[m.type]
		if d.has("liefert"):
			m.kraft = leistung(m.type, m.x, m.y) if m.beh != "kessel" or game.rohre.kessel_bereit(m) else 0.0
			m.belegt = 0.0
			m.last = 0.0
			raeder.append(m)
		elif d.has("kraft"):
			m.kraft = 0.0
			offen[m.id] = float(d.kraft)
	riemen = []
	raeder.sort_custom(func(a, b): return a.beh != "kessel" and b.beh == "kessel")     # Wind und Wasser zuerst, spart Kohle
	for r in raeder:
		var rest: float = r.kraft
		if rest <= 0.0:
			continue
		var nah: Array = []
		for id in offen:
			var m: Dictionary = game.machines.list[id]
			var dist := _mitte(r).distance_to(_mitte(m))
			if dist <= float(Defs.machines[r.type].get("reichweite", 45)):
				nah.append([dist, id])
		nah.sort()
		for q in nah:
			if rest <= 0.001:
				break
			var gibt := minf(rest, offen[q[1]])
			if gibt <= 0.0:
				continue
			var m: Dictionary = game.machines.list[q[1]]
			rest -= gibt
			offen[q[1]] -= gibt
			if _arbeitet(m):
				r.last += gibt * float(m.get("auslast", 1.0))      # Generatoren: so weit, wie das Netz sie braucht
			var teil := gibt / float(Defs.machines[m.type].kraft)
			m.kraft = minf(1.0, m.kraft + teil)
			riemen.append([r.id, m.id, teil])
		r.belegt = r.kraft - rest
	game.strom.verteile(offen)


## Hat die Maschine gerade zu tun? Nur dafür verheizt ein Kessel Kohle.
func _arbeitet(m: Dictionary) -> bool:
	if int(m.get("sg", 0)) > 0 or m.beh == "generator" or m.beh == "heizung":
		return true
	if not game.strom.darf(m):
		return false
	if m.beh == "prozessor":
		return m.on < 40 and (m.prog > 0 or game.machines._has_recipe(m))
	return game.world.tick - int(m.get("mv", -999)) < 180


func _mitte(m: Dictionary) -> Vector2:
	return Vector2(m.x + m.w * 0.5, m.y + m.h * 0.5)


## Wie viele zusätzliche Schritte macht die Maschine in diesem Tick? (0 oder 1)
func extra(m: Dictionary) -> bool:
	var k := float(m.get("kraft", 0.0))
	if k <= 0.0 or m.beh == "pumpe" or Defs.machines[m.type].has("liefert"):
		return false
	m.ks = float(m.get("ks", 0.0)) + k
	if m.ks >= 1.0:
		m.ks -= 1.0
		return true
	return false


func _stand_netz() -> Array:
	var k := {}
	for m in game.machines.list.values():
		if m.has("kraft"):
			k[m.id] = [m.kraft, m.get("belegt", 0.0)]
	return [riemen, k]


func empfange(a: Array) -> void:
	riemen = a[0]
	for id in a[1]:
		if game.machines.list.has(id):
			game.machines.list[id].kraft = a[1][id][0]
			game.machines.list[id].belegt = a[1][id][1]


# ---------------------------------------------------------------- Baumfarm

## Boden, auf dem ein Setzling anwächst: gewachsene Erde, Sand oder Schnee direkt darunter
func pflanzbar(x: int, y: int) -> bool:
	var w: Node2D = game.world
	if w.leicht or x < 42 or x > w.W - 42 or y < 100 or y >= w.H - 4:
		return false
	for dx in 3:
		var c: int = w.cells[y * w.W + x - 1 + dx]
		if c < 128 or (c & 127) == Defs.MACH or Defs.passable[c & 127] == 1 or not Defs.mat_key(c & 127) in ["erde", "sand", "schnee", "gras"]:
			return false
	return true


func pflanze(x: int, y: int) -> void:
	_stumpf(x, y)
	gepflanzt.append([x, y])
	game.stumps.append([x, y, game.play_t + randf_range(KEIMEN[0], KEIMEN[1])])


func _stumpf(x: int, y: int) -> void:
	var h := Defs.mid("holz") | 128
	for dx in 2:
		for dy in 2:
			if game.world.get_mat(x - dx, y - 1 - dy) <= 0 or game.world.is_tree(x - dx, y - 1 - dy):
				game.world.set_cell(x - dx, y - 1 - dy, h)


## Fester Platz eines Farmbaums in der Nähe, sonst (-1, -1)
func _platz(s: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var bd := 6.0
	for g in gepflanzt:
		var q := Vector2i(int(g[0]), int(g[1]))
		var d := Vector2(q).distance_to(Vector2(s))
		if d < bd:
			bd = d
			best = q
	return best


## Bäume wachsen schief, ihr Stumpf säße jedes Mal ein Stück weiter. Farmbäume kommen auf ihren Platz zurück.
func heimholen(s: Vector2i) -> Vector2i:
	var q := _platz(s)
	if q.x < 0 or q == s:
		return s
	var w: Node2D = game.world
	var boden: int = w.cells[(q.y + 1) * w.W + q.x - 5]
	if boden < 128 or boden == Defs.MACH or Defs.passable[boden & 127] == 1:
		boden = Defs.mid("erde") | 128
	var rest: Dictionary = w.fell_tree(s.x, s.y - 1, false)
	for i in rest.cells:
		if i / w.W >= q.y:
			w.set_cell(i % w.W, i / w.W, boden)       # Wurzellöcher schließen
	_stumpf(q.x, q.y)
	return q


## Nach jedem Fällen: Wachsen zwei Kronen ineinander, fallen beide Bäume. Gepflanzte treiben trotzdem wieder aus.
func gefaellt(res: Dictionary, ganz: bool) -> void:
	for k in range(gepflanzt.size() - 1, -1, -1):
		var x := int(gepflanzt[k][0])
		var y := int(gepflanzt[k][1])
		if game.world.is_tree(x, y - 1):
			continue
		if not res.cells.has((y - 1) * game.world.W + x):
			continue
		if ganz:
			gepflanzt.remove_at(k)       # Stumpf mit Absicht abgehackt
			continue
		_stumpf(x, y)
		if not game.stumps.any(func(s): return absi(int(s[0]) - x) <= 2 and absi(int(s[1]) - y) <= 2):
			game.stumps.append([x, y, game.play_t + randf_range(NACHWUCHS[0], NACHWUCHS[1])])


func tick_faeller(m: Dictionary) -> void:
	m.timer += 1
	var w: Node2D = game.world
	# Ein Baum kommt auf einmal, abgegeben wird er gleichmäßig über gut eine halbe Minute und gemischt
	m.ak = minf(1.0, float(m.get("ak", 0.0)) + maxf(m.n, 40.0) / 2400.0) if m.n > 0 else 0.0
	if m.ak >= 1.0:
		var zug := randi() % int(m.n)
		var mat := -1
		for k in m.buf:
			zug -= int(m.buf[k])
			if zug < 0:
				mat = k
				break
		if mat >= 0 and w.try_output(m.x + m.w if m.dir > 0 else m.x - 1, m.y + m.h - 1, mat, m.id):
			m.ak = 0.0
			game.machines._take(m, mat)
			game.fabrik.raus(m)
	m.prog = maxi(0, int(m.prog) - 1)
	if m.prog > 0:
		game.fabrik.arbeitet(m)
	if m.timer % 90 != 0 or m.n > STAU:
		return
	var da := {}
	for dist in range(1, SUCHE + 1):
		for x in [m.x - dist, m.x + m.w - 1 + dist]:
			for y in range(m.y - 6, m.y + m.h - 1):
				if not w.is_tree(x, y) or Defs.tree_wood[w.get_mat(x, y)] == 0 or da.has(y * w.W + x):
					continue
				var res: Dictionary = w.fell_tree(x, y, true)
				if res.cells.size() < 15:
					da[y * w.W + x] = true
					for i in res.cells:
						da[i] = true
					if res.cells.is_empty():
						break              # nur ein Stumpf, der wächst noch
					continue
				_ernte(m, res)
				return


func _ernte(m: Dictionary, res: Dictionary) -> void:
	m.prog = 80
	if res.stump.x >= 0 and _platz(res.stump).x < 0:
		gepflanzt.append([res.stump.x, res.stump.y])      # wilder Baum: gehört ab jetzt zur Farm
	var schnell := 1.0
	if m.fuel >= 10:
		m.fuel -= 10
		schnell = 0.5
	game.merke_stumpf(res, NACHWUCHS[0] * schnell, NACHWUCHS[1] * schnell)
	gefaellt(res, false)
	var nur := str(m.cfg.get("filter", ""))
	for mat in res.mats:
		if nur != "" and Defs.mid(nur) != mat:
			continue
		var n := int(res.mats[mat])
		m.buf[mat] = int(m.buf.get(mat, 0)) + n
		m.n += n
		game.fabrik.gemacht(mat, n)
	for k in 6:
		var i: int = res.cells[randi() % res.cells.size()]
		game.mobs._event(["brocken", i % game.world.W, i / game.world.W, Defs.mid("laub")])


# ---------------------------------------------------------------- Werfer, die selbst zielen

const ZIEL_WEIT := 130.0


func _ziel(at: Vector2) -> Dictionary:
	var best := {}
	var bd := ZIEL_WEIT
	for q in game.mobs.list:
		if int(q.get("an", 0)) >= 4 and q.has("boss"):
			continue                # schlafende Bosse und Freunde in Ruhe lassen
		if q.has("home"):
			continue                # Truhenwächter sind Sache der Spieler
		var d := at.distance_to(Vector2(q.x, q.y))
		if d < bd:
			bd = d
			best = q
	return best


## true = der Werfer bewacht (schießt nur auf Tomaten), false = normaler Betrieb
func bewacht(m: Dictionary) -> bool:
	if not neu() or not m.cfg.get("ziel", false):
		return false
	m.timer += 1
	if m.timer < maxi(20, int(m.cfg.get("interval", 3))) or m.n <= 0:
		return true
	var c := _mitte(m)
	var q := _ziel(c)
	if q.is_empty():
		return true
	m.timer = 0
	var mat: int = game.machines._first(m.buf)
	if mat < 0:
		return true
	var g := 0.05
	var zu := Vector2(q.x, q.y - float(game.mobs.def(q).get("size", 6)) * 0.5)
	var ticks := clampf(c.distance_to(zu) / 4.5, 6.0, 60.0)
	zu.x += float(q.vx) * ticks * 0.7       # ein Stück vorhalten
	var v := (zu - c) / ticks - Vector2(0, 0.5 * g * ticks)
	var dir := v.normalized()
	m.cfg.angle = posmod(roundi(rad_to_deg(-v.angle())), 360)
	game._machine_dirty[m.id] = true
	var from := c + dir * (maxf(m.w, m.h) * 0.5 + 1.5)
	game.mobs.shots.append({"x": from.x, "y": from.y, "vx": v.x, "vy": v.y, "g": g,
		"dmg": schaden(mat) * game.fx("mal_schaden", 1.0), "mat": mat, "blast": 0.0, "life": 200, "by": 0, "pierce": 0, "hits": []})
	game.machines._take(m, mat)
	game.fabrik.raus(m)
	game.fabrik.verbraucht(mat, 1)
	return true


## Schwere Brocken tun mehr weh
func schaden(mat: int) -> float:
	return 3.0 + Defs.density[mat] * 0.06


# ---------------------------------------------------------------- Blattkrone

func gleitet() -> bool:
	return neu() and game.kann("gleiten")


## Steht die Figur in der Sonne? (Tag, nichts über dem Kopf außer Bäumen)
func sonne(p: Node2D) -> bool:
	if game.is_night():
		return false
	var x := int(p.position.x / CELL)
	for y in range(int(p.position.y / CELL) - 11, 0, -2):
		if game.world.get_mat(x, y) > 0 and not game.world.is_tree(x, y):
			return false
	return true


# ---------------------------------------------------------------- Speichern und Zeichnen

func stand() -> Dictionary:
	return {"gepflanzt": gepflanzt}


func lade(d: Dictionary) -> void:
	gepflanzt = Array(d.get("gepflanzt", [])).duplicate(true)
	riemen = []


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	if not neu() or game.local == null:
		return
	var t := Time.get_ticks_msec() / 1000.0
	var me: Vector2 = game.local.position
	for r in riemen:
		var a: Dictionary = game.machines.list.get(r[0], {})
		var b: Dictionary = game.machines.list.get(r[1], {})
		if a.is_empty() or b.is_empty():
			continue
		var p := _mitte(a) * CELL
		var q := _mitte(b) * CELL
		if p.distance_to(me) > 1100.0 and q.distance_to(me) > 1100.0:
			continue
		_riemen(p, q, t, float(r[2]))
	var g: Dictionary = game.machines.ghost
	if g.has("x") and Defs.machines.get(g.get("type", ""), {}).has("liefert"):
		var d: Dictionary = Defs.machines[g.type]
		draw_arc(Vector2(g.x + d.w * 0.5, g.y + d.h * 0.5) * CELL, float(d.reichweite) * CELL, 0, TAU, 72, Color("#ffd84a", 0.5), 1.2)


## Durchhängendes Seil, auf dem helle Punkte zur Maschine wandern
func _riemen(p: Vector2, q: Vector2, t: float, teil: float) -> void:
	var sack := minf(14.0, p.distance_to(q) * 0.1)
	var pts := PackedVector2Array()
	for k in 13:
		var f := k / 12.0
		pts.append(p.lerp(q, f) + Vector2(0, sack * 4.0 * f * (1.0 - f)))
	draw_polyline(pts, Color("#5a3a2a", 0.75), 1.3)
	for k in 3:
		var f := fmod(t * 0.5 + k / 3.0, 1.0)
		draw_circle(p.lerp(q, f) + Vector2(0, sack * 4.0 * f * (1.0 - f)), 0.9, Color("#ffe08a", 0.35 + 0.6 * teil))
