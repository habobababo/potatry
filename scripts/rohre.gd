extends Node
## Dampfzeit: Pumpen, Rohre, Dampfkessel (Regelwerk 4).
## Alles, was sich berührt (Rohre und Pumpen), ist ein Netz mit einer Flüssigkeit. Der Inhalt liegt in der ersten
## Maschine des Netzes (buf), damit er gespeichert und beim Abreißen zurückgegeben wird.

const PUMPE := 10.0          # Teile pro Sekunde ohne Antrieb
const TIEF := 40             # so tief (Zellen) reicht der Saugschlauch
const SEE := 150             # ab so vielen Zellen wird ein Gewässer nie leer
const BRENNT := 120          # Ticks je Kohle bei voller Last
const WASSER_JE := 2         # Wasser je Brennstoff

var game: Node2D
var netze: Array = []        # {glieder: [IDs], ziele: [IDs], mat, n, voll}
var _t := 0
var _zahl := -1


func tick() -> void:
	if game.evo.regeln < 4:
		return
	_t += 1
	# nach jedem Bauen oder Abreißen sofort neu, sonst bliebe der Inhalt eines abgerissenen Rohrs im Netz
	if _t % 30 == 1 or game.machines.list.size() != _zahl:
		_zahl = game.machines.list.size()
		_baue_netze()
	for netz in netze:
		_tick_netz(netz)


func _baue_netze() -> void:
	var list: Dictionary = game.machines.list
	var offen := {}
	for m in list.values():
		if m.beh in ["rohr", "pumpe"]:
			offen[m.id] = true
	netze = []
	while not offen.is_empty():
		var start: int = offen.keys()[0]
		offen.erase(start)
		var glieder: Array = [start]
		var ziele := {}
		var k := 0
		while k < glieder.size():
			for id in nachbarn(list[glieder[k]]):
				if offen.has(id):
					offen.erase(id)
					glieder.append(id)
				elif list.has(id) and list[id].beh in ["prozessor", "kessel", "trichter", "lager"]:
					ziele[id] = true
			k += 1
		glieder.sort()
		# Inhalt aller Glieder zusammenlegen; treffen zwei Flüssigkeiten aufeinander, gewinnt die größere Menge
		var sum := {}
		var voll := 0
		for id in glieder:
			var m: Dictionary = list[id]
			voll += 10 + maxi(m.w, m.h)
			for q in m.buf:
				sum[q] = int(sum.get(q, 0)) + int(m.buf[q])
			m.buf = {}
			m.n = 0
		var mat := 0
		for q in sum:
			if mat == 0 or sum[q] > sum[mat]:
				mat = q
		netze.append({"glieder": glieder, "ziele": ziele.keys(), "mat": mat, "n": mini(voll, int(sum.get(mat, 0))), "voll": voll, "r": 0})
		if game.world.frost:
			netze[-1].kalt = not glieder.all(func(id): return game.sterne.warm(list[id]))
			for id in glieder:
				list[id].kalt = netze[-1].kalt
		_ablegen(netze[-1])


## IDs der Maschinen, die m an einer Kante berühren
func nachbarn(m: Dictionary) -> Array:
	var w: Node2D = game.world
	var out := {}
	for x in range(m.x, m.x + m.w):
		out[w.owner_map[(m.y - 1) * w.W + x]] = true
		out[w.owner_map[(m.y + m.h) * w.W + x]] = true
	for y in range(m.y, m.y + m.h):
		out[w.owner_map[y * w.W + m.x - 1]] = true
		out[w.owner_map[y * w.W + m.x + m.w]] = true
	out.erase(0)
	out.erase(m.id)
	return out.keys()


func _ablegen(netz: Dictionary) -> void:
	var list: Dictionary = game.machines.list
	var erst := true
	for id in netz.glieder:
		if not list.has(id):
			continue
		var m: Dictionary = list[id]
		m.buf = {netz.mat: netz.n} if erst and netz.n > 0 else {}
		m.n = netz.n if erst else 0
		m.rec = netz.mat if netz.n > 0 else -1       # Anzeige: Farbe und Füllstand in jedem Rohr
		m.prog = netz.n * 100 / maxi(1, netz.voll)
		erst = false


func _tick_netz(netz: Dictionary) -> void:
	var list: Dictionary = game.machines.list
	var vorher: int = netz.n
	if netz.get("kalt", false):
		return                    # eingefroren
	for id in netz.glieder:
		var m: Dictionary = list.get(id, {})
		if m.is_empty() or m.beh != "pumpe" or int(m.get("sg", 0)) > 0 or not game.strom.darf(m):
			continue
		m.ak = minf(2.0, float(m.get("ak", 0.0)) + PUMPE / 60.0 * (1.0 + float(m.get("kraft", 0.0))))
		if m.ak < 1.0 or netz.n >= netz.voll:
			continue
		m.ak -= 1.0
		var mat := _saugen(m, netz.mat if netz.n > 0 else 0)
		if mat > 0:
			netz.mat = mat
			netz.n += 1
			m.mv = game.world.tick
			game.fabrik.raus(m)
	# reihum an alle Abnehmer
	if netz.n > 0 and not netz.ziele.is_empty():
		for k in mini(4, netz.ziele.size()):
			netz.r = (netz.r + 1) % netz.ziele.size()
			var z: Dictionary = list.get(netz.ziele[netz.r], {})
			game.machines.von = netz.glieder[0]
			if netz.n > 0 and not z.is_empty() and game.machines.absorb(z, netz.mat):
				netz.n -= 1
			game.machines.von = 0
	if netz.n != vorher or _t % 30 == 0:
		_ablegen(netz)


# ---------------------------------------------------------------- Pumpe

## Erste Flüssigkeitszelle unter der Pumpe, sonst (-1, -1)
func quelle(x: int, y: int, w: int) -> Vector2i:
	var welt: Node2D = game.world
	var cx := x + w / 2
	for k in TIEF:
		if y + k >= welt.H - 2:
			break
		var c: int = welt.cells[(y + k) * welt.W + cx]
		if c == 0:
			continue
		if welt.is_liquid(cx, y + k) and Defs.hardness[c & 127] > 0:
			return Vector2i(cx, y + k)
		break
	return Vector2i(-1, -1)


func _saugen(m: Dictionary, nur: int) -> int:
	var w: Node2D = game.world
	if _t >= int(m.get("qt", -1)):
		# alle zwei Sekunden nachsehen, wie groß das Gewässer ist
		m.qt = _t + 120
		var q := quelle(m.x, m.y + m.h, m.w)
		m.see = q.x >= 0 and _gross(q)
	var q := quelle(m.x, m.y + m.h, m.w)
	m.leer = q.x < 0
	if m.leer:
		return 0
	var mat: int = w.get_mat(q.x, q.y)
	if nur > 0 and mat != nur:
		return 0
	if not m.see:
		w.set_cell(q.x, q.y, 0)
	return mat


func _gross(q: Vector2i) -> bool:
	var w: Node2D = game.world
	var mat: int = w.get_mat(q.x, q.y)
	var stapel: Array = [q]
	var seen := {q: true}
	while not stapel.is_empty() and seen.size() < SEE:
		var p: Vector2i = stapel.pop_back()
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.UP]:
			var n: Vector2i = p + d
			if not seen.has(n) and w.is_liquid(n.x, n.y) and w.get_mat(n.x, n.y) == mat:
				seen[n] = true
				stapel.append(n)
	return seen.size() >= SEE


# ---------------------------------------------------------------- Kessel

func _brennstoff(m: Dictionary) -> int:
	for k in ["treibstoff", "ketchup", "kohle"]:
		if int(m.buf.get(Defs.mid(k), 0)) > 0:
			return Defs.mid(k)
	return 0


func kessel_nimmt(m: Dictionary, mat: int) -> bool:
	return mat in [Defs.mid("wasser"), Defs.mid("kohle"), Defs.mid("ketchup"), Defs.mid("treibstoff")] and int(m.buf.get(mat, 0)) < 40


## Steht Dampf bereit? Dann bietet er seine Kraft an; gebrannt wird nur, wenn sie jemand nutzt.
func kessel_bereit(m: Dictionary) -> bool:
	return game.strom.darf(m) and m.on < 40 and (m.prog > 0 or _brennstoff(m) > 0 and int(m.buf.get(Defs.mid("wasser"), 0)) >= WASSER_JE)


func tick_kessel(m: Dictionary) -> void:
	m.timer += 1
	if m.on > 0 and m.timer % 4 == 0:
		var mat: int = game.machines._first(m.out)
		if mat >= 0 and game.world.try_output(m.x + m.w / 2, m.y + m.h, mat, m.id):
			game.machines._dec(m.out, mat)
			m.on -= 1
			game.fabrik.raus(m)
	# so schnell, wie Kraft genutzt wird
	m.kb = float(m.get("kb", 0.0)) + float(m.get("last", 0.0)) / float(Defs.machines[m.type].liefert)
	if m.kb < 1.0:
		return
	m.kb -= 1.0
	if m.prog > 0:
		m.prog -= 1
		return
	if not kessel_bereit(m):
		return
	var f := _brennstoff(m)
	game.machines._take(m, f)
	game.fabrik.verbraucht(f, 1)
	for k in WASSER_JE:
		game.machines._take(m, Defs.mid("wasser"))
	game.fabrik.verbraucht(Defs.mid("wasser"), WASSER_JE)
	m.prog = BRENNT
	# aus vier Kohlen bleibt eine Asche; Ketchup verbrennt sauber und hält doppelt
	if f != Defs.mid("kohle"):
		m.prog = BRENNT * (2 if f == Defs.mid("ketchup") else 6)
		return
	m.fuel = int(m.fuel) + 1
	if m.fuel >= 4:
		m.fuel = 0
		var a := Defs.mid("asche")
		m.out[a] = int(m.out.get(a, 0)) + 1
		m.on += 1
		game.fabrik.gemacht(a, 1)


func kessel_warn(m: Dictionary) -> int:
	if m.on >= 40:
		return 2
	if m.prog > 0:
		return 0
	if int(m.buf.get(Defs.mid("wasser"), 0)) < WASSER_JE:
		return 6
	return 1 if _brennstoff(m) == 0 else 0
