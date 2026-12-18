extends Node2D
## Schwebebahn (Regelwerk 4): Bahnhöfe und Stützen verbinden sich von selbst mit einer Schiene. Jeder Bahnhof zum Beladen
## hat einen Wagen, der zu passenden Bahnhöfen zum Entladen pendelt. Spieler fahren in einer eigenen Kabine mit.
## Ladung des Wagens: m.out / m.on des Beladebahnhofs. m.zug = {st, weg: [IDs], s, zu, seit}
## st: 0 beladen, 1 hin, 2 entladen, 3 zurück

const CELL := 2
const SPANNE := 150.0          # Zellen von Stütze zu Stütze
const PLATZ := 300             # Ladung je Wagen
const LAGER := 600             # Puffer je Bahnhof
const WARTEN := 900            # Ticks, dann fährt auch ein halb voller Wagen
const FAHRT := 1.3             # Zellen je Tick für Fahrgäste

var game: Node2D
var gleise: Array = []         # [ID, ID]
var kanten := {}               # ID -> [IDs]
var drohnen: Array = []        # Pollen-Drohnen: [von, nach, Zeit]
var fahrt := {}                # eigener Spieler: {weg, s}
var _sig := []
var _t := 0


func _ready() -> void:
	z_index = 4
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func haken(m: Dictionary) -> Vector2:
	return Vector2(m.x + m.w * 0.5, m.y + 0.5 if m.beh == "stuetze" else m.y - 1.0)


## Freie Sicht zwischen zwei Aufhängungen? Bäume und Maschinen stören nicht.
func _frei(a: Vector2, b: Vector2) -> bool:
	var w: Node2D = game.world
	var n := int(a.distance_to(b) / 2.0)
	for k in range(2, n - 1):
		var p := a.lerp(b, k / float(n))
		for tief in [0, 4]:
			var x := int(p.x)
			var y := int(p.y) + int(tief)
			if not w.inside(x, y):
				return false
			var c: int = w.cells[y * w.W + x]
			if c != 0 and c != Defs.MACH and not w.is_tree(x, y) and not w.is_liquid(x, y):
				return false
	return true


func _baue(zwang: bool = false) -> void:
	var sig := [game.machines.list.size(), game.machines.next_id]
	if sig == _sig and not zwang:
		return
	_sig = sig
	var k: Array = []
	for m in game.machines.list.values():
		if m.beh in ["stuetze", "bahnhof"]:
			k.append(m)
	k.sort_custom(func(a, b): return a.x < b.x or a.x == b.x and a.id < b.id)
	gleise = []
	kanten = {}
	for i in k.size():
		kanten[k[i].id] = []
	# jede Aufhängung verbindet sich mit der nächsten rechts von ihr, die frei erreichbar ist
	for i in k.size():
		var best := -1
		var weit := SPANNE
		for j in range(i + 1, k.size()):
			if k[j].x - k[i].x > SPANNE:
				break
			var d := haken(k[i]).distance_to(haken(k[j]))
			if d < weit and k[j].x > k[i].x and _frei(haken(k[i]), haken(k[j])):
				weit = d
				best = j
		if best >= 0:
			gleise.append([k[i].id, k[best].id])
			kanten[k[i].id].append(k[best].id)
			kanten[k[best].id].append(k[i].id)
	if not fahrt.is_empty() and not _heil(fahrt.weg):
		fahrt = {}


func weg(von: int, nach: int) -> Array:
	if not kanten.has(von) or not kanten.has(nach):
		return []
	var her := {von: von}
	var offen: Array = [von]
	while not offen.is_empty() and not her.has(nach):
		var a: int = offen.pop_front()
		for b in kanten[a]:
			if not her.has(b):
				her[b] = a
				offen.append(b)
	if not her.has(nach):
		return []
	var out: Array = [nach]
	while out[0] != von:
		out.push_front(her[out[0]])
	return out


func _heil(w: Array) -> bool:
	for i in w.size() - 1:
		if not kanten.has(w[i]) or not w[i + 1] in kanten[w[i]]:
			return false
	return w.size() > 1


func laenge(w: Array) -> float:
	var l := 0.0
	for i in w.size() - 1:
		l += haken(game.machines.list[w[i]]).distance_to(haken(game.machines.list[w[i + 1]]))
	return l


## Punkt auf der Strecke, s Zellen vom Anfang (in Zellen)
func punkt(w: Array, s: float) -> Vector2:
	var list: Dictionary = game.machines.list
	for i in w.size() - 1:
		if not list.has(w[i]) or not list.has(w[i + 1]):
			break
		var a := haken(list[w[i]])
		var b := haken(list[w[i + 1]])
		var d := a.distance_to(b)
		if s <= d or i == w.size() - 2:
			return a.lerp(b, clampf(s / maxf(0.01, d), 0.0, 1.0))
		s -= d
	return haken(list[w[0]]) if not w.is_empty() and list.has(w[0]) else Vector2.ZERO


## Mit Strom fährt der Wagen mehr als doppelt so schnell
func tempo(m: Dictionary) -> float:
	return 0.5 + 0.7 * float(m.get("kraft", 0.0))


func nimmt(m: Dictionary, mat: int) -> bool:
	var f := str(m.cfg.get("filter", ""))
	return f == "" or Defs.mid(f) == mat


# ---------------------------------------------------------------- Host

func tick() -> void:
	if game.evo.regeln < 4:
		return
	_t += 1
	_baue(_t % 600 == 0)
	for id in kanten:
		var m: Dictionary = game.machines.list.get(id, {})
		if m.is_empty() or m.beh != "bahnhof":
			continue
		if m.cfg.get("auf", true):
			_wagen(m)
		else:
			if m.n > 0:
				var mat: int = game.machines._first(m.buf)
				if mat >= 0 and game.world.try_output(m.x + m.w / 2, m.y + m.h, mat, m.id):
					game.machines._take(m, mat)
					game.fabrik.raus(m)
	if _t % 30 == 0 and not game.ready_peers.is_empty():
		var z := {}
		for id in kanten:
			var m: Dictionary = game.machines.list.get(id, {})
			if m.has("zug"):
				z[id] = m.zug
		for peer in game.ready_peers:
			game.rpc_id(peer, "rx_zug", z)


func _wagen(m: Dictionary) -> void:
	if not m.has("zug"):
		m.zug = {"st": 0, "weg": [], "s": 0.0, "zu": 0, "seit": 0}
	var z: Dictionary = m.zug
	var list: Dictionary = game.machines.list
	if z.st > 0 and not _heil(z.weg):
		# Strecke geändert: neuer Weg, sonst zurück auf Anfang (die Ladung bleibt im Wagen)
		z.weg = weg(m.id, z.zu)
		if z.weg.is_empty():
			z.st = 0
			z.s = 0.0
			z.seit = 0
		else:
			z.s = minf(z.s, laenge(z.weg))
	match int(z.st):
		0:
			z.seit += 1
			for k in 4:
				if m.n <= 0 or m.on >= PLATZ:
					break
				var mat: int = game.machines._first(m.buf)
				if mat < 0:
					break
				game.machines._take(m, mat)
				m.out[mat] = int(m.out.get(mat, 0)) + 1
				m.on += 1
			if (m.on >= PLATZ or m.on > 0 and z.seit > WARTEN) and z.seit % 30 == 0 and game.strom.darf(m):
				var zu := _ziel(m)
				m.kein_ziel = zu == 0
				if zu != 0:
					z.zu = zu
					z.weg = weg(m.id, zu)
					z.s = 0.0
					z.st = 1
					z.seit = 0
		1:
			z.s += tempo(m)
			m.mv = game.world.tick
			if z.s >= laenge(z.weg):
				z.s = laenge(z.weg)
				z.st = 2
				z.seit = 0
		2:
			z.seit += 1
			var q: Dictionary = list.get(z.zu, {})
			if not q.is_empty():
				for k in 4:
					if q.n >= LAGER:
						break
					for mat in m.out:
						if nimmt(q, mat):
							game.machines._dec(m.out, mat)
							m.on -= 1
							q.buf[mat] = int(q.buf.get(mat, 0)) + 1
							q.n += 1
							game.fabrik.raus(m)
							break
			# fertig, oder der Bahnhof ist voll: nach einer Weile trotzdem zurück
			if q.is_empty() or not m.out.keys().any(func(a): return nimmt(q, a)) or z.seit > 1800:
				z.st = 3
		3:
			z.s -= tempo(m)
			m.mv = game.world.tick
			if z.s <= 0.0:
				z.s = 0.0
				z.st = 0
				z.seit = 0


## Nächster Bahnhof, der etwas von der Ladung nimmt und Platz hat (reihum)
func _ziel(m: Dictionary) -> int:
	var passt: Array = []
	for id in kanten:
		var q: Dictionary = game.machines.list.get(id, {})
		if q.is_empty() or q.beh != "bahnhof" or q.cfg.get("auf", true) or q.n > LAGER / 2:
			continue
		if m.out.keys().any(func(a): return nimmt(q, a)) and not weg(m.id, id).is_empty():
			passt.append(id)
	if passt.is_empty():
		return 0
	m.rr = int(m.rr) + 1
	return passt[m.rr % passt.size()]


func empfange(z: Dictionary) -> void:
	for id in z:
		if game.machines.list.has(id):
			game.machines.list[id].zug = z[id]


# ---------------------------------------------------------------- Mitfahren

func name_von(m: Dictionary) -> String:
	var n := str(m.cfg.get("name", ""))
	return n if n != "" else "Bahnhof %d" % int(m.id)


## Erreichbare Bahnhöfe: [ID, Text]
func ziele(id: int) -> Array:
	var out: Array = []
	for q in kanten:
		var m: Dictionary = game.machines.list.get(q, {})
		if q == id or m.is_empty() or m.beh != "bahnhof":
			continue
		var w := weg(id, q)
		if not w.is_empty():
			out.append([laenge(w), q, "%s %s" % ["◀" if m.x < game.machines.list[id].x else "▶", name_von(m)]])
	out.sort()
	return out.slice(0, 8).map(func(a): return [a[1], a[2]])


func steig_ein(von: int, nach: int) -> void:
	var m: Dictionary = game.machines.list.get(von, {})
	if m.is_empty() or game.local.position.distance_to(haken(m) * CELL) > 80.0 * CELL:
		game.hud.toast("Geh näher an den Bahnhof.", 2.0)
		return
	var w := weg(von, nach)
	if w.is_empty():
		return
	game.local.release_roots()
	fahrt = {"weg": w, "s": 0.0}
	game.hud.toast("Springen steigt aus.", 2.5)


## Bewegt den eigenen Spieler in der Kabine. false = fährt gerade nicht
func faehrt(p: Node2D, raus: bool) -> bool:
	if fahrt.is_empty():
		p.flags &= ~256
		return false
	fahrt.s += FAHRT
	p.position = punkt(fahrt.weg, fahrt.s) * CELL + Vector2(0, 25)
	p.vel = Vector2.ZERO
	p.flags |= 256
	if raus or fahrt.s >= laenge(fahrt.weg) or p.sleeping_bed != 0:
		fahrt = {}
		p.flags &= ~256
	return true


func lade() -> void:
	_sig = []
	gleise = []
	kanten = {}
	fahrt = {}
	drohnen = []


# ---------------------------------------------------------------- Pollen-Drohnen

func schwarm(ziel: Vector2) -> void:
	for k in 7:
		drohnen.append([game.local.position + Vector2(randf_range(-8, 8), -18), ziel + Vector2(randf_range(-40, 40), randf_range(-24, 24)), -k * 0.07])


# ---------------------------------------------------------------- Zeichnen

func _physics_process(_dt: float) -> void:
	if game.is_host or not game.initialized:
		return
	for id in kanten:
		var m: Dictionary = game.machines.list.get(id, {})
		if m.has("zug") and int(m.zug.st) in [1, 3]:
			m.zug.s = clampf(m.zug.s + tempo(m) * (1.0 if int(m.zug.st) == 1 else -1.0), 0.0, 1e6)


func _process(dt: float) -> void:
	if game.local == null or game.evo.regeln < 4:
		return
	if not game.is_host:
		_baue()
	for d in drohnen:
		d[2] += dt
	drohnen = drohnen.filter(func(d): return d[2] < 1.6)
	queue_redraw()


func _draw() -> void:
	if game.local == null or game.evo.regeln < 4:
		return
	var list: Dictionary = game.machines.list
	var me: Vector2 = game.local.position
	for g in gleise:
		if not list.has(g[0]) or not list.has(g[1]):
			continue
		var a := haken(list[g[0]]) * CELL
		var b := haken(list[g[1]]) * CELL
		if minf(a.x, b.x) > me.x + 1100.0 or maxf(a.x, b.x) < me.x - 1100.0:
			continue
		draw_line(a, b, Color("#2a2238"), 3.0)
		draw_line(a, b, Color("#b9c2dc"), 1.4)
	var tex: Texture2D = Icons.art("bau_wagen")
	for id in kanten:
		var m: Dictionary = list.get(id, {})
		if m.is_empty() or m.beh != "bahnhof" or not m.cfg.get("auf", true):
			continue
		var z: Dictionary = m.get("zug", {})
		var p := (punkt(z.weg, z.s) if not z.is_empty() and int(z.st) > 0 else haken(m)) * CELL
		if tex and p.distance_to(me) < 1200.0:
			draw_texture_rect(tex, Rect2(p + Vector2(-13, -4), Vector2(26, 19)), false)
			if m.on > 0:
				var mat: int = game.machines._first(m.out)
				draw_texture_rect(Icons.mat(mat), Rect2(p + Vector2(-3.5, 6), Vector2(7, 7)), false)
				draw_rect(Rect2(p + Vector2(-8, 13.4), Vector2(16.0 * minf(1.0, float(m.on) / PLATZ), 1.0)), Color("#ffd84a"))
	for p in game.players.values():
		if p.flags & 256:
			var o: Vector2 = p.position + Vector2(0, -25)
			draw_line(o, o + Vector2(0, 6), Color("#2a2238"), 1.5)
			draw_arc(o + Vector2(0, 17), 12.0, 0, TAU, 28, Color("#ffc84a"), 1.6)
			draw_circle(o + Vector2(0, 17), 11.2, Color("#9fe8ff", 0.16))
	for d in drohnen:
		if d[2] < 0.0:
			continue
		var f: float = smoothstep(0.0, 1.0, minf(1.0, d[2] / 1.2))
		var q: Vector2 = d[0].lerp(d[1], f) + Vector2(0, -sin(f * PI) * 40.0)
		draw_circle(q, 2.4, Color("#ffe27a", 1.0 - maxf(0.0, d[2] - 1.2) / 0.4))
		var fl := absf(sin(d[2] * 40.0)) * 2.5
		draw_line(q, q + Vector2(-3.5, -fl), Color(1, 1, 1, 0.7), 1.0)
		draw_line(q, q + Vector2(3.5, -fl), Color(1, 1, 1, 0.7), 1.0)
	var gh: Dictionary = game.machines.ghost
	if gh.has("x") and str(Defs.machines.get(gh.get("type", ""), {}).get("behavior", "")) in ["stuetze", "bahnhof"]:
		var d: Dictionary = Defs.machines[gh.type]
		var hier := haken({"x": gh.x, "y": gh.y, "w": int(d.w), "h": int(d.h), "beh": str(d.behavior)})
		for seite in [-1, 1]:
			var nah := {}
			var weit := SPANNE
			for id in kanten:
				var m: Dictionary = list.get(id, {})
				if not m.is_empty() and signf(haken(m).x - hier.x) == seite and haken(m).distance_to(hier) < weit:
					weit = haken(m).distance_to(hier)
					nah = m
			if not nah.is_empty():
				draw_line(hier * CELL, haken(nah) * CELL, Color("#7fe08a", 0.8) if _frei(hier, haken(nah)) or _frei(haken(nah), hier) else Color("#ff6a55", 0.8), 1.5)
