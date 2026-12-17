extends Node2D
## Maschinen: Logik (nur Host) und Zeichnen (alle).
## Jede Maschine ist ein Dictionary – so lässt sie sich direkt speichern und übers Netz schicken.

const CELL := 2
const SIDES := ["links", "unten", "rechts"]
const BAND_GAP := 0.5     # Mindestabstand der Teile auf dem Band (Zellen) → 2 Teile je Zelle

var world: Node2D
var game: Node2D
var list := {}          # id -> Dictionary
var next_id := 1
var hover_id := 0
var ghost := {}         # Bauvorschau {type, x, y, dir, angle, ok}
var select := Rect2i()  # Auswahlrahmen (Abriss, Kopieren) in Zellen
var dig_mark := {}      # Trefferkreis der Spitzhacke {x, y, r, ok}
var select_color := Color.WHITE
var select_ids: Array = []
var _font: Font


func _ready() -> void:
	z_index = 2
	_font = ThemeDB.fallback_font


# ---------------------------------------------------------------- Aufbau

func default_cfg(beh: String) -> Dictionary:
	match beh:
		"trichter":
			return {"filter": "", "interval": 2}
		"verteiler":
			# je Ausgang [Filter, Gewicht]; Filter "" = alles, "*rest" = was sonst nirgends hin darf
			return {"mode": "reihum", "outs": [["", 1], ["", 1], ["", 1]]}
		"werfer":
			return {"angle": 45, "power": 8, "interval": 3, "spread": 1}
	return {}


## Trägt Teilchen auf sich (Band, Aufzug)?
func carries(m: Dictionary) -> bool:
	return m.beh == "band" or m.beh == "aufzug"


## Länge in Förderrichtung (Zellen)
func length(m: Dictionary) -> int:
	return int(m.h) if m.beh == "aufzug" else int(m.w)


func can_place(type: String, x: int, y: int, w: int = 0, hh: int = 0) -> bool:
	var d: Dictionary = Defs.machines.get(type, {})
	if d.is_empty():
		return false
	if w <= 0:
		w = int(d.w)
	var h := hh if hh > 0 else int(d.h)
	if x < 2 or y < 1 or x + w >= world.W - 2 or y + h >= world.H - 2:
		return false
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			if world.cells[yy * world.W + xx] != 0:
				return false
	return true


func create(type: String, x: int, y: int, dir: int, angle: int, w: int = 0, h: int = 0) -> Dictionary:
	var d: Dictionary = Defs.machines[type]
	var m := {
		"id": next_id, "type": type, "beh": str(d.behavior), "x": x, "y": y,
		"w": w if w > 0 else int(d.w), "h": h if h > 0 else int(d.h), "dir": 1 if dir >= 0 else -1,
		"cfg": default_cfg(str(d.behavior)), "buf": {}, "n": 0, "out": {}, "on": 0,
		"prog": 0, "rec": -1, "fuel": 0, "timer": 0, "sent": [0, 0, 0], "rr": 0,
	}
	if m.beh == "werfer":
		m.cfg.angle = posmod(angle, 360)
	next_id += 1
	add_existing(m)
	return m


func add_existing(m: Dictionary) -> void:
	if list.has(m.id):
		_clear_cells(list[m.id])
	if carries(m):
		# Inhalt des Bands: Position (Zellen ab Bandanfang in Laufrichtung) + Material, vorderstes zuerst
		if not m.has("ip"):
			m.ip = PackedFloat32Array()
			m.im = PackedByteArray()
		m.ip = PackedFloat32Array(m.ip)
		m.im = PackedByteArray(m.im)
	list[m.id] = m
	next_id = maxi(next_id, int(m.id) + 1)
	for yy in range(m.y, m.y + m.h):
		for xx in range(m.x, m.x + m.w):
			var i: int = yy * world.W + xx
			world.cells[i] = Defs.MACH
			world.owner_map[i] = m.id
			world._touch(i)
	queue_redraw()


func remove(id: int) -> Dictionary:
	if not list.has(id):
		return {}
	var m: Dictionary = list[id]
	_clear_cells(m)
	list.erase(id)
	queue_redraw()
	return m


func _clear_cells(m: Dictionary) -> void:
	for yy in range(m.y, m.y + m.h):
		for xx in range(m.x, m.x + m.w):
			var i: int = yy * world.W + xx
			if world.owner_map[i] == m.id:
				world.cells[i] = 0
				world.owner_map[i] = 0
				world._touch(i)


func at_cell(x: int, y: int) -> Dictionary:
	if not world.inside(x, y):
		return {}
	var o: int = world.owner_map[y * world.W + x]
	return list.get(o, {})


## Für den Client: Maschine von Host übernehmen (neu oder Update)
func apply_remote(m: Dictionary) -> void:
	if list.has(m.id):
		var old: Dictionary = list[m.id]
		if old.x == m.x and old.y == m.y and old.w == m.w and old.h == m.h:
			list[m.id] = m
			queue_redraw()
			return
	add_existing(m)


func apply_states(states: Array) -> void:
	for s in states:
		if list.has(s[0]):
			var m: Dictionary = list[s[0]]
			m.buf = s[1]; m.n = s[2]; m.out = s[3]; m.on = s[4]; m.prog = s[5]; m.fuel = s[6]; m.rec = s[7]
	queue_redraw()


func get_states() -> Array:
	var out: Array = []
	for m in list.values():
		if m.beh in ["band", "aufzug", "ziel", "tuer", "bett", "truhe"]:
			continue
		out.append([m.id, m.buf, m.n, m.out, m.on, m.prog, m.fuel, m.rec])
	return out


## Bandinhalte, die sich seit dem letzten Mal geändert haben (Host → Clients)
func get_band_states() -> Array:
	var out: Array = []
	for m in list.values():
		if carries(m) and m.get("bd", false):
			m.bd = false
			out.append([m.id, m.ip, m.im])
	return out


func apply_band_states(states: Array) -> void:
	for s in states:
		var m: Dictionary = list.get(s[0], {})
		if not m.is_empty() and carries(m):
			m.ip = PackedFloat32Array(s[1])
			m.im = PackedByteArray(s[2])


# ---------------------------------------------------------------- Logik

func band_dir(id: int) -> int:
	var m = list.get(id)
	if m == null or m.beh != "band":
		return 0
	return m.dir


func band_speed(m: Dictionary) -> float:
	return float(Defs.machines[m.type].get("speed", 0.5))


func is_door(id: int) -> bool:
	var m = list.get(id)
	return m != null and m.beh == "tuer"


## Material an Maschine id geben; x, y = Zelle, an der es ankommt (für Bänder und Aufzüge), -1 = egal
func absorb_id(id: int, mat: int, x: int = -1, y: int = -1) -> bool:
	var m = list.get(id)
	if m == null:
		return false
	return absorb(m, mat, x, y)


func absorb(m: Dictionary, mat: int, x: int = -1, y: int = -1) -> bool:
	var d: Dictionary = Defs.machines[m.type]
	match m.beh:
		"band":
			return _band_put(m, mat, _band_pos(m, x))
		"aufzug":
			# von oben fällt nichts hinein – sonst käme die eigene Ausgabe zurück
			if y >= 0 and y <= m.y + 1:
				return false
			return _band_put(m, mat, clampf(m.y + m.h - y - 0.5, 0.5, m.h - 1.5) if y >= 0 else 0.5)
		"trichter":
			var f: String = m.cfg.get("filter", "")
			if f != "" and Defs.mid(f) != mat:
				return false
			if m.n >= int(d.get("buffer", 200)):
				return false
		"verteiler", "werfer", "sieb":
			if m.n >= int(d.get("buffer", 100)):
				return false
		"prozessor":
			if not Defs.accepts.get(m.type, {}).has(mat):
				return false
			if int(m.buf.get(mat, 0)) >= 40:
				return false
		"ziel":
			game.deliver(mat)
			return true
		_:
			return false
	m.buf[mat] = int(m.buf.get(mat, 0)) + 1
	m.n += 1
	return true


func _take(m: Dictionary, mat: int) -> void:
	var c: int = int(m.buf.get(mat, 0)) - 1
	if c <= 0:
		m.buf.erase(mat)
	else:
		m.buf[mat] = c
	m.n = maxi(0, m.n - 1)
	# oben liegendes Material darf wieder nachrutschen
	world.wake(m.x, m.y - 1)
	world.wake(m.x + m.w - 1, m.y - 1)


func _first(dict: Dictionary) -> int:
	for k in dict:
		if int(dict[k]) > 0:
			return k
	return -1


func tick_all() -> void:
	for m in list.values():
		match m.beh:
			"band":
				_tick_band(m)
			"aufzug":
				if m.ip.size() < m.h * 2 and world.tick % 2 == 0:
					_scoop(m)
				_tick_band(m)
			"sieb":
				_tick_sieb(m)
			"trichter":
				_tick_trichter(m)
			"verteiler":
				_tick_verteiler(m)
			"werfer":
				_tick_werfer(m)
			"prozessor":
				_tick_prozessor(m)
			"bohrer":
				_tick_bohrer(m)


# ---------------------------------------------------------------- Förderband

## Position auf dem Band für Zelle x (Mitte der Zelle, in Laufrichtung gezählt)
func _band_pos(m: Dictionary, x: int) -> float:
	if x < 0:
		return 0.5
	var p: float = (x - m.x + 0.5) if m.dir > 0 else (m.x + m.w - 1 - x + 0.5)
	return clampf(p, 0.5, m.w - 0.5)


## Zelle (x) eines Bandteilchens
func band_item_x(m: Dictionary, p: float) -> float:
	return m.x + p if m.dir > 0 else m.x + m.w - p


func _band_put(m: Dictionary, mat: int, p: float) -> bool:
	var ip: PackedFloat32Array = m.ip
	var im: PackedByteArray = m.im
	# Reihenfolge: vorderstes (größte Position) zuerst; Abstand mindestens BAND_GAP
	var at := ip.size()
	for i in ip.size():
		if absf(ip[i] - p) < BAND_GAP - 0.01:
			return false
		if ip[i] < p:
			at = i
			break
	ip.insert(at, p)
	im.insert(at, mat)
	m.ip = ip
	m.im = im
	m.bd = true
	return true


func _tick_band(m: Dictionary) -> void:
	var ip: PackedFloat32Array = m.ip
	if ip.is_empty():
		return
	var im: PackedByteArray = m.im
	var L := float(length(m)) - 0.5
	var sp := band_speed(m)
	var limit := L
	var i := 0
	var moved := false
	while i < ip.size():
		var np := minf(ip[i] + sp, limit)
		if i == 0 and np >= L - 0.001 and _band_hand_off(m, im[0]):
			ip.remove_at(0)
			im.remove_at(0)
			moved = true
			continue
		if np > ip[i]:
			ip[i] = np
			moved = true
		limit = ip[i] - BAND_GAP
		i += 1
	m.ip = ip
	m.im = im
	if moved:
		m.bd = true


## Vorderstes Teilchen am Bandende abgeben: an Maschine daneben, sonst fällt es herunter
func _band_hand_off(m: Dictionary, mat: int) -> bool:
	if m.beh == "aufzug":
		var ax: int = m.x + m.w if m.dir > 0 else m.x - 1
		for yy in [m.y, m.y + 1, m.y + 2]:
			if world.inside(ax, yy) and world.owner_map[yy * world.W + ax] != 0 and world.cells[yy * world.W + ax] == Defs.MACH:
				return absorb_id(world.owner_map[yy * world.W + ax], mat, ax, yy)
		return world.try_output(ax, m.y, mat, m.id)
	var ex: int = m.x + m.w if m.dir > 0 else m.x - 1
	for yy in [m.y - 1, m.y, m.y + 1]:
		if not world.inside(ex, yy):
			continue
		var o: int = world.owner_map[yy * world.W + ex]
		if o != 0 and o != m.id and world.cells[yy * world.W + ex] == Defs.MACH:
			return absorb_id(o, mat, ex, yy)
	return world.try_output(ex, m.y - 1, mat, m.id) or world.try_output(ex, m.y, mat, m.id)


## Aufzug: loses Material links und rechts am Fuß aufschaufeln
func _scoop(m: Dictionary) -> void:
	for side in [m.x - 1, m.x + m.w]:
		for yy in [m.y + m.h - 1, m.y + m.h - 2, m.y + m.h - 3]:
			if yy <= m.y + 2 or not world.inside(side, yy):
				continue
			var i: int = yy * world.W + side
			var c: int = world.cells[i]
			if c == 0 or c >= world.FIXED or c == Defs.MACH or Defs.kind[c] == Defs.STATIC or Defs.hardness[c] == 0:
				continue
			if _band_put(m, c, 0.5):
				world.cells[i] = 0
				world._touch(i)
			return


## Clients bewegen Bandinhalte selbst weiter (nur Anzeige, der Host bleibt maßgeblich)
func tick_bands_visual() -> void:
	for m in list.values():
		if not carries(m) or m.ip.is_empty():
			continue
		var ip: PackedFloat32Array = m.ip
		var limit := float(length(m)) - 0.5
		var sp := band_speed(m)
		for i in ip.size():
			ip[i] = maxf(ip[i], minf(ip[i] + sp, limit))
			limit = ip[i] - BAND_GAP
		m.ip = ip


# ---------------------------------------------------------------- Linien bauen (Band, Mauer)

## Plant eine gerade Linie von (x0,y0) nach (x1,y1).
## Band: waagrecht, bricht am ersten Hindernis ab. Mauer: waagrecht oder senkrecht,
## füllt nur freie Zellen. Ergebnis: {x, y, w, h, dir, len, cells, ok, why}
func line_plan(type: String, x0: int, y0: int, x1: int, y1: int, dir: int) -> Dictionary:
	var d: Dictionary = Defs.machines.get(type, {})
	var beh := str(d.get("behavior", ""))
	var maxlen := int(d.get("max_len", 200))
	var th := int(d.get("h", 2))
	var plan := {"x": x0, "y": y0, "w": 0, "h": th, "dir": dir, "len": 0, "cells": [], "ok": false, "why": ""}
	if beh == "band":
		var dx := x1 - x0
		# step = in welche Richtung die Linie gezogen wird, dir = Laufrichtung des Bands
		var step := (1 if dx > 0 else -1) if dx != 0 else (1 if dir >= 0 else -1)
		var want := absi(dx) + 1
		if want < 3:
			want = int(d.get("w", 12))
		want = mini(want, maxlen)
		var n := 0
		for k in want:
			var x := x0 + k * step
			if not _free_col(x, y0, th):
				break
			n += 1
		plan.dir = 1 if dir >= 0 else -1
		plan.len = n
		plan.w = n
		plan.x = x0 if step > 0 else x0 - n + 1
		if n < 2:
			plan.why = "Kein Platz"
			return plan
		plan.ok = n >= 2
		if n < want:
			plan.why = "gekürzt (Hindernis)"
		return plan
	if beh == "aufzug":
		# senkrecht; gezogen wird in beliebige Richtung, gefördert immer nach oben
		var w := int(d.get("w", 3))
		var up := -1 if y1 <= y0 else 1
		var want := absi(y1 - y0) + 1
		if want < 4:
			want = int(d.get("h", 12))
		want = mini(want, maxlen)
		var n := 0
		for k in want:
			if not _free_row(x0, y0 + k * up, w):
				break
			n += 1
		plan.dir = 1 if dir >= 0 else -1
		plan.len = n
		plan.w = w
		plan.h = maxi(n, 1)
		plan.y = y0 - n + 1 if up < 0 else y0
		plan.ok = n >= 4
		if n < 4:
			plan.why = "Kein Platz"
		elif n < want:
			plan.why = "gekürzt (Hindernis)"
		return plan
	# Mauer
	var vertical := absi(y1 - y0) > absi(x1 - x0)
	var length := mini((absi(y1 - y0) if vertical else absi(x1 - x0)) + 1, maxlen)
	var cells: Array = []
	for k in length:
		for t in th:
			var x: int
			var y: int
			if vertical:
				x = x0 + t
				y = y0 + k * (1 if y1 >= y0 else -1)
			else:
				x = x0 + k * (1 if x1 >= x0 else -1)
				y = y0 + t
			if x < 2 or y < 1 or x >= world.W - 2 or y >= world.H - 2:
				continue
			if world.cells[y * world.W + x] == 0 or world.is_liquid(x, y):
				cells.append(Vector2i(x, y))
	plan.cells = cells
	plan.len = cells.size()
	plan.vertical = vertical
	plan.x = mini(x0, x1) if not vertical else x0
	plan.y = mini(y0, y1) if vertical else y0
	plan.w = length if not vertical else th
	plan.h = th if not vertical else length
	plan.ok = cells.size() > 0
	if not plan.ok:
		plan.why = "Alles schon belegt"
	return plan


func _free_col(x: int, y: int, h: int) -> bool:
	if x < 2 or y < 1 or x >= world.W - 2 or y + h >= world.H - 2:
		return false
	for yy in range(y, y + h):
		if world.cells[yy * world.W + x] != 0:
			return false
	return true


func _free_row(x: int, y: int, w: int) -> bool:
	if x < 2 or y < 1 or x + w >= world.W - 2 or y >= world.H - 2:
		return false
	for xx in range(x, x + w):
		if world.cells[y * world.W + xx] != 0:
			return false
	return true


## Klick in den Boden setzt den Fuß eines Aufzugs auf den Boden
func lift_ground(p: Vector2i, w: int) -> Vector2i:
	for k in 14:
		if _free_row(p.x, p.y - k, w):
			return Vector2i(p.x, p.y - k)
	return p


const SNAP_R := 12.0      # Fangradius in Zellen


## Einrasten beim Bandbau. a = wo die Maustaste gedrückt wurde, b = wo die Maus jetzt ist.
## Anfang und Ende rasten an freien Bandenden ein (an dem Ende, das zur Zugrichtung passt);
## das neue Band übernimmt dann die Laufrichtung des alten, so entsteht eine durchgehende Strecke.
## Ohne Band in der Nähe: Klick in den Boden setzt das Band auf den Boden.
## Ergebnis {start, end, dir (0 = frei), joints: [Vector2i]}
func band_snap(a: Vector2i, b: Vector2i, dragging: bool) -> Dictionary:
	var drag := 0
	if dragging and absi(b.x - a.x) >= 2:
		drag = 1 if b.x > a.x else -1
	var ends: Array = []          # [Zelle, Seite nach außen, Band]
	for m in list.values():
		if m.beh != "band":
			continue
		ends.append([Vector2i(m.x + m.w, m.y), 1, m])
		ends.append([Vector2i(m.x - 1, m.y), -1, m])
	var res := {"start": a, "end": b if dragging else a, "dir": 0, "joints": []}
	# Anfang
	var sc := _nearest_end(ends, a, drag, -1)
	if not sc.is_empty():
		res.start = sc[0]
		res.dir = sc[2].dir
		res.joints.append(sc[0])
	else:
		res.start = _ground(a)
	if not dragging:
		res.end = res.start
		return res
	# Ende: ein Bandende, das der gezogenen Linie entgegenschaut
	var ec := _nearest_end(ends, b, -drag if drag != 0 else 0, res.start.y if not sc.is_empty() else -1)
	if not ec.is_empty() and ec[0] != res.start:
		res.end = ec[0]
		res.joints.append(ec[0])
		if sc.is_empty():
			res.start.y = ec[0].y
			res.dir = ec[2].dir
	else:
		res.end = Vector2i(b.x, res.start.y)
	res.end.y = res.start.y
	return res


## Nächstes freies Bandende bei p. side != 0: nur Enden mit dieser Außenseite. row >= 0: nur in dieser Zeile.
func _nearest_end(ends: Array, p: Vector2i, side: int, row: int) -> Array:
	var best: Array = []
	var bd := SNAP_R
	for e in ends:
		var c: Vector2i = e[0]
		if side != 0 and e[1] != side:
			continue
		if row >= 0 and c.y != row:
			continue
		# Höhe zählt doppelt: lieber an das Band in der Zeile, auf die man zeigt
		var d := Vector2(c.x - p.x, (c.y - p.y) * 1.5).length()
		if d < bd and _free_col(c.x, c.y, int(e[2].h)):
			bd = d
			best = e
	return best


func _ground(p: Vector2i) -> Vector2i:
	var yy := p.y
	for k in 14:
		if _free_col(p.x, yy, 2):
			return Vector2i(p.x, yy)
		yy -= 1
	return p


## Rüttelsieb: Funde fallen unten heraus, der Rest rutscht zur Seite oder zerbröselt
func _tick_sieb(m: Dictionary) -> void:
	var d: Dictionary = Defs.machines[m.type]
	m.timer += 1
	# erst ausgeben, was schon gesiebt ist
	if not m.out.is_empty():
		for k in 2:
			var o := _first(m.out)
			if o >= 0 and world.try_output(m.x + 2 + randi() % maxi(1, m.w - 4), m.y + m.h, o, m.id):
				_dec(m.out, o)
	if m.n <= 0:
		m.prog = maxi(0, m.prog - 1)
		return
	m.prog = 20
	if m.timer < int(d.get("interval", 2)) or _count(m.out) >= 12:
		return
	m.timer = 0
	var mat := _first(m.buf)
	if mat < 0:
		return
	var key := Defs.mat_key(mat)
	var finds: Dictionary = d.get("sieve", {}).get(key, {})
	if finds.is_empty():
		m.out[mat] = int(m.out.get(mat, 0)) + 1
		_take(m, mat)
		return
	_take(m, mat)
	var r := randf()
	for k in finds:
		r -= float(finds[k])
		if r < 0.0:
			var id := Defs.mid(k)
			if id > 0:
				m.out[id] = int(m.out.get(id, 0)) + 1
			return
	var side: Dictionary = d.get("side", {}).get(key, {})
	for k in side:
		if randf() < float(side[k]):
			# ist die Seite zu, zerbröselt der Rest – das Sieb bleibt nie stehen
			world.try_output(m.x + m.w if m.dir > 0 else m.x - 1, m.y + 1, Defs.mid(k), m.id)


func _count(dict: Dictionary) -> int:
	var n := 0
	for k in dict:
		n += int(dict[k])
	return n


func _dec(dict: Dictionary, k: int) -> void:
	dict[k] = int(dict[k]) - 1
	if dict[k] <= 0:
		dict.erase(k)


func _tick_trichter(m: Dictionary) -> void:
	m.timer += 1
	if m.timer < int(m.cfg.get("interval", 2)):
		return
	m.timer = 0
	if m.n <= 0:
		return
	var mat := _first(m.buf)
	if mat >= 0 and world.try_output(m.x + m.w / 2, m.y + m.h, mat, m.id):
		_take(m, mat)


func out_cell(m: Dictionary, o: int) -> Vector2i:
	match o:
		0:
			return Vector2i(m.x - 1, m.y + m.h - 1)
		1:
			return Vector2i(m.x + m.w / 2, m.y + m.h)
		_:
			return Vector2i(m.x + m.w, m.y + m.h - 1)


func _tick_verteiler(m: Dictionary) -> void:
	if m.n <= 0:
		return
	var outs: Array = m.cfg.get("outs", [["", 1], ["", 1], ["", 1]])
	var explicit := {}
	for o in outs:
		var f: String = o[0]
		if int(o[1]) > 0 and f != "" and f != "*rest":
			explicit[Defs.mid(f)] = true
	var keys: Array = m.buf.keys()
	if keys.is_empty():
		return
	var start: int = m.rr % keys.size()
	m.rr += 1
	for k in keys.size():
		var mat: int = keys[(start + k) % keys.size()]
		var cand: Array = []
		for o in 3:
			var w := int(outs[o][1])
			if w <= 0:
				continue
			var f: String = outs[o][0]
			if f == "" or Defs.mid(f) == mat or (f == "*rest" and not explicit.has(mat)):
				cand.append(o)
		if cand.is_empty():
			continue
		if m.cfg.get("mode", "reihum") == "ueberlauf":
			# Höchstes Gewicht zuerst, bei Stau weiter zum nächsten
			cand.sort_custom(func(a, b): return int(outs[a][1]) > int(outs[b][1]) or (int(outs[a][1]) == int(outs[b][1]) and a < b))
		else:
			# Reihum nach Gewicht: wer im Verhältnis am wenigsten bekommen hat, ist dran
			cand.sort_custom(func(a, b): return float(m.sent[a]) / float(outs[a][1]) < float(m.sent[b]) / float(outs[b][1]))
		for o in cand:
			var p := out_cell(m, o)
			if world.try_output(p.x, p.y, mat, m.id):
				m.sent[o] += 1
				if m.sent[o] > 100000:
					m.sent = [0, 0, 0]
				_take(m, mat)
				return


func werfer_muzzle(m: Dictionary) -> Array:
	var a := deg_to_rad(float(m.cfg.get("angle", 45)))
	var dir := Vector2(cos(a), -sin(a))
	var c := Vector2(m.x + m.w * 0.5, m.y + m.h * 0.5)
	var pos := c + dir * (maxf(m.w, m.h) * 0.5 + 1.5)
	var speed := float(m.cfg.get("power", 8)) * 0.35
	return [pos, dir * speed]


func _tick_werfer(m: Dictionary) -> void:
	m.timer += 1
	if m.timer < int(m.cfg.get("interval", 3)):
		return
	m.timer = 0
	if m.n <= 0:
		return
	var mat := _first(m.buf)
	if mat < 0:
		return
	var mv := werfer_muzzle(m)
	var v: Vector2 = mv[1]
	var spread := float(m.cfg.get("spread", 1)) * 0.012
	v = v.rotated(randf_range(-spread, spread)) * randf_range(1.0 - spread, 1.0 + spread)
	world.spawn_flying(mv[0].x, mv[0].y, v.x, v.y, mat)
	_take(m, mat)


func _tick_prozessor(m: Dictionary) -> void:
	var d: Dictionary = Defs.machines[m.type]
	# Ausgabe
	m.timer += 1
	if m.on > 0 and m.timer % 2 == 0:
		var mat := _first(m.out)
		if mat >= 0 and world.try_output(m.x + m.w / 2, m.y + m.h, mat, m.id):
			var c: int = int(m.out[mat]) - 1
			if c <= 0:
				m.out.erase(mat)
			else:
				m.out[mat] = c
			m.on -= 1
	if m.prog > 0:
		m.prog -= 1
		if m.prog == 0 and m.rec >= 0 and m.rec < Defs.recipes.size():
			var r: Dictionary = Defs.recipes[m.rec]
			for k in r.out:
				m.out[k] = int(m.out.get(k, 0)) + int(r.out[k])
				m.on += int(r.out[k])
			m.rec = -1
		return
	if m.on >= 40:
		return
	var fuel_id := Defs.mid(str(d.get("fuel", "")))
	for ri in Defs.recipes.size():
		var r: Dictionary = Defs.recipes[ri]
		if r.machine != m.type:
			continue
		var ok := true
		for k in r.in:
			if int(m.buf.get(k, 0)) < int(r.in[k]):
				ok = false
				break
		if not ok:
			continue
		if fuel_id >= 0:
			if m.fuel <= 0:
				if int(m.buf.get(fuel_id, 0)) <= 0:
					return
				_take(m, fuel_id)
				m.fuel += int(d.get("fuel_ops", 6))
			m.fuel -= 1
		for k in r.in:
			for n in int(r.in[k]):
				_take(m, k)
		m.rec = ri
		m.prog = int(r.time)
		return


func _tick_bohrer(m: Dictionary) -> void:
	var d: Dictionary = Defs.machines[m.type]
	m.timer += 1
	# Ausgabe zur Seite
	if m.n > 0 and m.timer % 2 == 0:
		var mat := _first(m.buf)
		var ox: int = m.x + m.w if m.dir > 0 else m.x - 1
		if mat >= 0 and world.try_output(ox, m.y + m.h - 1, mat, m.id):
			_take(m, mat)
	if m.timer % 5 != 0 or m.n >= int(d.get("buffer", 60)):
		return
	var depth := int(d.get("depth", 96))
	var W: int = world.W
	for dy in depth:
		var y: int = m.y + m.h + dy
		if y >= world.H - 1:
			return
		for dx in m.w:
			var i: int = y * W + m.x + dx
			var c: int = world.cells[i]
			if c == 0:
				continue
			var mat := c & 127
			if mat == Defs.MACH or Defs.hardness[mat] == 0:
				continue
			var got: int = world.take(m.x + dx, y, int(d.get("level", 1)))
			if got == -2:
				continue
			if got >= 0:
				m.buf[got] = int(m.buf.get(got, 0)) + 1
				m.n += 1
			return


# ---------------------------------------------------------------- Zeichnen

func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for m in list.values():
		_draw_machine(m, t)
	if not ghost.is_empty():
		if ghost.type == "*teile":
			_draw_clip_ghost()
		else:
			_draw_ghost()
	if not dig_mark.is_empty():
		var dc := Vector2(dig_mark.x + 0.5, dig_mark.y + 0.5) * CELL
		draw_arc(dc, (dig_mark.r + 0.5) * CELL, 0, TAU, 24, Color(0.75, 1.0, 0.98, 0.55) if dig_mark.ok else Color(1.0, 0.35, 0.3, 0.75), 1.0)
	if select.size != Vector2i.ZERO:
		var sr := Rect2(select.position * CELL, select.size * CELL)
		draw_rect(sr, Color(select_color, 0.16))
		draw_rect(sr, Color(select_color, 0.95), false, 1.0)
		for m in list.values():
			if m.id in select_ids:
				draw_rect(_r(m).grow(1), Color(select_color, 0.9), false, 1.5)
	var hm: Dictionary = list.get(hover_id, {})
	if not hm.is_empty():
		draw_rect(Rect2(hm.x * CELL - 1, hm.y * CELL - 1, hm.w * CELL + 2, hm.h * CELL + 2), Color(1, 1, 1, 0.8), false, 1.0)
		if hm.beh == "werfer":
			draw_trajectory(hm)


func _r(m: Dictionary) -> Rect2:
	return Rect2(m.x * CELL, m.y * CELL, m.w * CELL, m.h * CELL)


func _mat_color(key: String) -> Color:
	if key == "":
		return Color(0.85, 0.85, 0.85)
	if key == "*rest":
		return Color(0.95, 0.45, 0.9)
	var id := Defs.mid(key)
	return Defs.colors[id] if id >= 0 else Color.MAGENTA


func _draw_machine(m: Dictionary, t: float) -> void:
	var r := _r(m)
	match m.beh:
		"band":
			draw_rect(r, Color("#2b2636"))
			draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), Color("#8d5f36"))
			var sp := band_speed(m) * 60.0 * CELL
			var off := fmod(t * sp * m.dir, 8.0)
			var x := r.position.x + posmod(int(off), 8)
			while x < r.end.x - 2:
				draw_line(Vector2(x, r.position.y + 1.5), Vector2(x + m.dir * 2, r.position.y + 2.5), Color("#e0b440"), 1.0)
				draw_line(Vector2(x + m.dir * 2, r.position.y + 2.5), Vector2(x, r.position.y + 3.5), Color("#e0b440"), 1.0)
				x += 8
			draw_circle(Vector2(r.position.x + 2, r.get_center().y), 1.5, Color("#6a7080"))
			draw_circle(Vector2(r.end.x - 2, r.get_center().y), 1.5, Color("#6a7080"))
			var ip: PackedFloat32Array = m.ip
			var im: PackedByteArray = m.im
			for i in ip.size():
				var ix := band_item_x(m, ip[i])
				draw_rect(Rect2((ix - 0.5) * CELL, (m.y - 1) * CELL, CELL, CELL), Defs.colors[im[i]])
		"aufzug":
			draw_rect(r, Color("#241f2e"))
			draw_rect(Rect2(r.position, Vector2(1, r.size.y)), Color("#8d5f36"))
			draw_rect(Rect2(r.end.x - 1, r.position.y, 1, r.size.y), Color("#8d5f36"))
			var aoff := fmod(t * band_speed(m) * 60.0 * CELL, 8.0)
			var yy := r.end.y - aoff
			while yy > r.position.y + 1:
				draw_rect(Rect2(r.position.x + 1, yy - 1, r.size.x - 2, 1), Color("#1fbecc", 0.7))
				yy -= 8
			var aip: PackedFloat32Array = m.ip
			for i in aip.size():
				draw_rect(Rect2((m.x + 0.5 + (i % 2)) * CELL, (m.y + m.h - aip[i] - 0.5) * CELL, CELL, CELL), Defs.colors[m.im[i]])
			var ox: float = r.end.x if m.dir > 0 else r.position.x
			draw_colored_polygon(PackedVector2Array([Vector2(ox, r.position.y), Vector2(ox + m.dir * 3, r.position.y + 2), Vector2(ox, r.position.y + 4)]), Color("#e7b862"))
		"sieb":
			var sh := sin(t * 55.0) * 0.8 if m.prog > 0 else 0.0
			var q := Rect2(r.position + Vector2(sh, 0), r.size)
			draw_rect(Rect2(r.position.x + 1, r.end.y - 3, 2, 3), Color("#4c4558"))
			draw_rect(Rect2(r.end.x - 3, r.end.y - 3, 2, 3), Color("#4c4558"))
			draw_rect(Rect2(q.position, Vector2(q.size.x, 7)), Color("#6b4526"))
			draw_rect(Rect2(q.position + Vector2(2, 1), Vector2(q.size.x - 4, 4)), Color("#2a2033"))
			var fill := clampf(float(m.n) / 40.0, 0.0, 1.0) * 4.0
			var fm := _first(m.buf)
			if fm >= 0:
				draw_rect(Rect2(q.position.x + 2, q.position.y + 5 - fill, q.size.x - 4, fill), Defs.colors[fm])
			for k in 6:
				draw_rect(Rect2(q.position.x + 3 + k * 3, q.position.y + 6, 1.5, 1), Color("#1fbecc"))
			var sx: float = r.end.x if m.dir > 0 else r.position.x
			draw_colored_polygon(PackedVector2Array([Vector2(sx, r.position.y), Vector2(sx + m.dir * 3, r.position.y + 2), Vector2(sx, r.position.y + 4)]), Color("#d9c27a"))
		"truhe":
			var open: bool = m.cfg.get("open", false)
			var tex: Texture2D = Icons.sprite("truhe_offen" if open else "truhe_%d" % int(m.cfg.get("tier", 0)))
			draw_texture_rect(tex, Rect2(r.position.x, r.end.y - 16, 16, 16), false)
			if not open and m.cfg.get("guards", []).is_empty():
				draw_arc(r.get_center(), 11.0 + sin(t * 3.0), 0, TAU, 20, Color("#1fbecc", 0.6), 1.0)
		"tuer":
			var open := _door_open(m)
			if open:
				draw_rect(Rect2(r.position, Vector2(1, r.size.y)), Color("#6e4522"))
				draw_rect(Rect2(r.end.x - 1, r.position.y, 1, r.size.y), Color("#6e4522"))
				draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), Color("#6e4522"))
			else:
				draw_rect(r, Color("#8a5a2e"))
				draw_rect(r, Color("#5a3a1e"), false, 1.0)
				draw_rect(Rect2(r.end.x - 2, r.get_center().y, 1, 2), Color("#e0b440"))
		"bett":
			draw_rect(Rect2(r.position.x, r.position.y + 2, r.size.x, r.size.y - 2), Color("#8a5a2e"))
			draw_rect(Rect2(r.position.x, r.position.y - 2, 2, r.size.y + 2), Color("#6e4522"))
			draw_rect(Rect2(r.end.x - 2, r.position.y, 2, r.size.y), Color("#6e4522"))
			draw_rect(Rect2(r.position.x + 2, r.position.y, 5, 2), Color("#f0ece0"))
			draw_rect(Rect2(r.position.x + 6, r.position.y, r.size.x - 8, 3), Color("#4f7ec9"))
		"trichter":
			var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y),
				Vector2(r.end.x - r.size.x * 0.35, r.end.y), Vector2(r.position.x + r.size.x * 0.35, r.end.y)])
			draw_colored_polygon(pts, Color("#59606e"))
			draw_polyline(pts + PackedVector2Array([pts[0]]), Color("#8a93a5"), 1.0)
			var f: String = m.cfg.get("filter", "")
			if f != "":
				draw_rect(Rect2(r.get_center() - Vector2(2, 3), Vector2(4, 4)), _mat_color(f))
			_fill_bar(m, r, int(Defs.machines[m.type].get("buffer", 200)))
		"verteiler":
			draw_rect(r, Color("#3d4a5c"))
			draw_rect(r, Color("#7f93ad"), false, 1.0)
			var outs: Array = m.cfg.get("outs", [])
			for o in 3:
				if o >= outs.size():
					continue
				var w := int(outs[o][1])
				var col := _mat_color(outs[o][0])
				if w <= 0:
					col = Color(0.3, 0.3, 0.3)
				var c := r.get_center()
				var tip: Vector2 = [Vector2(r.position.x - 1, r.end.y - 1), Vector2(c.x, r.end.y + 1), Vector2(r.end.x + 1, r.end.y - 1)][o]
				draw_line(c, tip, col, 2.0)
				draw_circle(tip, 1.6, col)
			draw_string(_font, r.position + Vector2(1, 6), "R" if m.cfg.get("mode", "reihum") == "reihum" else "Ü", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color.WHITE)
		"werfer":
			draw_rect(r, Color("#5a4a3a"))
			var mv := werfer_muzzle(m)
			var c := r.get_center()
			draw_line(c, Vector2(mv[0]) * CELL, Color("#c9c9c9"), 3.0)
			draw_circle(c, 3.0, Color("#8c7a5a"))
			_fill_bar(m, r, int(Defs.machines[m.type].get("buffer", 100)))
		"prozessor":
			draw_rect(r, Color("#4a3b36") if m.type == "ofen" else Color("#3b4a3a"))
			draw_rect(r, Color("#99806a"), false, 1.0)
			if m.prog > 0:
				var glow := 0.5 + 0.5 * sin(t * 10.0)
				draw_rect(Rect2(r.position + Vector2(3, r.size.y - 6), Vector2(r.size.x - 6, 3)), Color(1.0, 0.45 + 0.2 * glow, 0.1))
			var title: String = Defs.machines[m.type].get("name", "?")
			draw_string(_font, r.position + Vector2(1, 7), title.substr(0, 4), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color.WHITE)
			if m.fuel > 0:
				draw_circle(r.position + Vector2(r.size.x - 3, 3), 1.5, Color.ORANGE)
		"bohrer":
			draw_rect(r, Color("#4c4f2e"))
			var c := Vector2(r.get_center().x, r.end.y)
			var wob := sin(t * 30.0) * 0.6
			draw_colored_polygon(PackedVector2Array([c + Vector2(-4 + wob, -4), c + Vector2(4 + wob, -4), c + Vector2(wob, 0)]), Color("#d0d0d0"))
			var ax: float = r.end.x + 1 if m.dir > 0 else r.position.x - 1
			draw_line(Vector2(r.get_center().x, r.end.y - 2), Vector2(ax, r.end.y - 2), Color("#e0b440"), 1.0)
			_fill_bar(m, r, int(Defs.machines[m.type].get("buffer", 60)))
		"ziel":
			_draw_mutterknolle(r, t)
		_:
			draw_rect(r, Color("#555"))


func _fill_bar(m: Dictionary, r: Rect2, cap: int) -> void:
	if cap <= 0:
		return
	var f := clampf(float(m.n) / cap, 0.0, 1.0)
	draw_rect(Rect2(r.position.x, r.position.y - 2, r.size.x, 1), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(r.position.x, r.position.y - 2, r.size.x * f, 1), Color("#7fd16b") if f < 0.95 else Color("#e05a4a"))


## Mutterpotato: riesige Manaknolle zwischen Basaltsäulen, je Stufe mehr Adern und Triebe
func _draw_mutterknolle(r: Rect2, t: float) -> void:
	var tier: int = game.tier if game else 0
	var c := r.get_center() + Vector2(0, 3)
	var rx := r.size.x * 0.5
	var ry := r.size.y * 0.46
	for p in [[-0.95, 0.2, 7], [-0.78, 0.5, 6], [0.76, 0.42, 6], [0.95, 0.1, 7]]:
		var bx: float = c.x + p[0] * rx
		var by: float = r.position.y + p[1] * r.size.y
		draw_rect(Rect2(bx - p[2] * 0.5, by, p[2], r.end.y - by), Color("#3a3546"))
		draw_rect(Rect2(bx - p[2] * 0.5, by, p[2], 1), Color("#8d7fa6"))
		draw_rect(Rect2(bx - p[2] * 0.5, by, 1, r.end.y - by), Color("#574f68"))
	var body := PackedVector2Array()
	for k in 40:
		var a := TAU * k / 40.0
		var rr := 1.0 + 0.05 * sin(a * 3.0 + 1.0) + 0.012 * sin(t * 2.0)
		body.append(Vector2(cos(a) * rr, sin(a) * rr))
	for l in [[1.0, Color("#96683a")], [0.92, Color("#186888")], [0.86, Color("#7f9a7c")], [0.8, Color("#fde080")]]:
		draw_set_transform(c, 0.0, Vector2(rx * l[0], ry * l[0]))
		draw_colored_polygon(body, l[1])
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var beat := 0.6 + 0.4 * sin(t * 2.4)
	var vein := Color("#1fbecc").lerp(Color("#befffa"), beat * (0.25 + 0.18 * tier))
	for v in VEINS.slice(0, 4 + tier * 2):
		var pts := PackedVector2Array()
		for q in v:
			pts.append(c + Vector2(cos(deg_to_rad(q[0])) * rx, sin(deg_to_rad(q[0])) * ry) * q[1])
		draw_polyline(pts, vein, 2.0)
	var blink := fmod(t, 4.0) < 0.12
	for ex in [-8.0, 8.0]:
		var e := c + Vector2(ex, -3)
		if blink or tier == 0 and game and game.delivered.is_empty():
			draw_line(e - Vector2(3, 0), e + Vector2(3, 0), Color("#4a301c"), 1.2)
		else:
			draw_circle(e, 3.5, Color("#faf4e6"))
			draw_circle(e + Vector2(0.8, 0.5), 1.8, Color("#221810"))
		draw_line(e + Vector2(-3.5, -5), e + Vector2(3.5, -5), Color("#4a301c"), 1.2)
	draw_arc(c + Vector2(0, 4), 5.0, 0.3, PI - 0.3, 10, Color("#5a2e1c"), 1.2)
	for k in tier + 1:
		var sx := c.x - 10 + k * 7
		var top := r.position.y - 5 - k * 3 + sin(t * 2.0 + k) * 1.0
		draw_line(Vector2(sx, r.position.y + 5), Vector2(sx + 2, top), Color("#608c3c"), 2.0)
		draw_circle(Vector2(sx, top), 2.4, Color("#8abe56"))
		draw_circle(Vector2(sx + 4, top - 1), 2.4, Color("#8abe56") if tier < 4 else Color("#befffa"))


const VEINS := [
	[[148, 1.0], [155, 0.86], [166, 0.78], [172, 0.62]], [[28, 1.0], [24, 0.85], [12, 0.78], [8, 0.62]],
	[[100, 1.0], [94, 0.86], [102, 0.74], [96, 0.62]], [[155, 0.86], [143, 0.72], [146, 0.6]],
	[[24, 0.85], [37, 0.73], [35, 0.6]], [[94, 0.86], [80, 0.78], [74, 0.66]], [[212, 1.0], [216, 0.85], [209, 0.72]],
	[[318, 1.0], [325, 0.85], [334, 0.72]], [[166, 0.78], [180, 0.8], [188, 0.7]], [[12, 0.78], [-2, 0.82], [-10, 0.72]],
	[[102, 0.74], [114, 0.7]], [[250, 1.0], [246, 0.86], [254, 0.74]],
]


## Vorschau einer eingefügten Anlage
func _draw_clip_ghost() -> void:
	for it in ghost.items:
		var col := Color(0.35, 1.0, 0.85, 0.4) if it.ok else Color(1.0, 0.3, 0.3, 0.4)
		var r := Rect2(it.x * CELL, it.y * CELL, it.w * CELL, it.h * CELL)
		draw_rect(r, col)
		draw_rect(r, Color(col, 0.95), false, 1.0)
		if it.beh in ["band", "aufzug", "bohrer", "sieb"]:
			var c := r.get_center()
			var v := Vector2(0, -1) if it.beh == "aufzug" else Vector2(it.dir, 0)
			draw_line(c - v * 3, c + v * 3, Color.WHITE, 1.0)
			draw_circle(c + v * 3, 1.2, Color.WHITE)
		else:
			draw_texture_rect(Icons.machine(it.type), Rect2(r.get_center() - Vector2(5, 5), Vector2(10, 10)), false, Color(1, 1, 1, 0.8))
	for c in ghost.walls:
		draw_rect(Rect2(c.x * CELL, c.y * CELL, CELL, CELL), Color(0.35, 1.0, 0.85, 0.5) if ghost.ok else Color(1.0, 0.3, 0.3, 0.5))


func _door_open(m: Dictionary) -> bool:
	if game == null:
		return false
	var r := Rect2((m.x - 3) * CELL, (m.y) * CELL, (m.w + 6) * CELL, m.h * CELL)
	for p in game.players.values():
		if r.has_point(p.position - Vector2(0, 4)):
			return true
	return false


func _draw_ghost() -> void:
	var d: Dictionary = Defs.machines.get(ghost.type, {})
	if d.is_empty():
		return
	if ghost.has("plan"):
		_draw_line_ghost(d)
		return
	var r := Rect2(ghost.x * CELL, ghost.y * CELL, int(d.w) * CELL, int(d.h) * CELL)
	var col := Color(0.4, 1.0, 0.4, 0.35) if ghost.ok else Color(1.0, 0.3, 0.3, 0.35)
	draw_rect(r, col)
	draw_rect(r, Color(col, 0.9), false, 1.0)
	var beh: String = d.behavior
	if beh in ["band", "bohrer", "sieb"]:
		var c := r.get_center()
		draw_line(c, c + Vector2(ghost.dir * 8, 0), Color.WHITE, 1.5)
		draw_line(c + Vector2(ghost.dir * 8, 0), c + Vector2(ghost.dir * 5, -2), Color.WHITE, 1.5)
		draw_line(c + Vector2(ghost.dir * 8, 0), c + Vector2(ghost.dir * 5, 2), Color.WHITE, 1.5)
	elif beh == "werfer":
		var fake := {"x": ghost.x, "y": ghost.y, "w": int(d.w), "h": int(d.h), "cfg": {"angle": ghost.angle, "power": 8}}
		draw_trajectory(fake)


func _draw_line_ghost(d: Dictionary) -> void:
	var plan: Dictionary = ghost.plan
	var good := Color(0.4, 1.0, 0.4, 0.45) if ghost.ok else Color(1.0, 0.3, 0.3, 0.45)
	if str(d.behavior) == "band":
		var r := Rect2(plan.x * CELL, plan.y * CELL, maxi(1, int(plan.w)) * CELL, int(plan.h) * CELL)
		draw_rect(r, good)
		draw_rect(r, Color(good, 0.95), false, 1.0)
		var tip := Vector2(r.end.x if plan.dir > 0 else r.position.x, r.get_center().y)
		draw_line(tip - Vector2(plan.dir * 6, 0), tip + Vector2(plan.dir * 3, 0), Color.WHITE, 1.5)
		draw_line(tip + Vector2(plan.dir * 3, 0), tip + Vector2(-plan.dir, -3), Color.WHITE, 1.5)
		draw_line(tip + Vector2(plan.dir * 3, 0), tip + Vector2(-plan.dir, 3), Color.WHITE, 1.5)
		for j in ghost.get("joints", []):
			var jr := Rect2((j.x - 1.5) * CELL, (j.y - 1.5) * CELL, 4 * CELL, (plan.h + 3) * CELL)
			draw_rect(jr, Color(0.45, 1.0, 0.45, 0.9), false, 1.5)
		if ghost.has("want_end"):
			var we: Vector2i = ghost.want_end
			if plan.w > 0 and (we.x > plan.x + plan.w - 1 or we.x < plan.x):
				# abgeschnittener Teil rot
				var a := float(plan.x + plan.w) if plan.dir > 0 else float(we.x)
				var b := float(we.x + 1) if plan.dir > 0 else float(plan.x)
				draw_rect(Rect2(a * CELL, plan.y * CELL, (b - a) * CELL, plan.h * CELL), Color(1, 0.3, 0.3, 0.25))
	elif str(d.behavior) == "aufzug":
		var r := Rect2(plan.x * CELL, plan.y * CELL, int(plan.w) * CELL, int(plan.h) * CELL)
		draw_rect(r, good)
		draw_rect(r, Color(good, 0.95), false, 1.0)
		var c := Vector2(r.get_center().x, r.position.y)
		draw_line(c + Vector2(0, 10), c, Color.WHITE, 1.5)
		draw_line(c, c + Vector2(plan.dir * 8, 0), Color.WHITE, 1.5)
		draw_line(c + Vector2(plan.dir * 8, 0), c + Vector2(plan.dir * 5, -3), Color.WHITE, 1.5)
		draw_line(c + Vector2(plan.dir * 8, 0), c + Vector2(plan.dir * 5, 3), Color.WHITE, 1.5)
	else:
		var r := Rect2(plan.x * CELL, plan.y * CELL, int(plan.w) * CELL, int(plan.h) * CELL)
		draw_rect(r, Color(1, 1, 1, 0.08))
		draw_rect(r, Color(good, 0.8), false, 1.0)
		for c in plan.cells:
			draw_rect(Rect2(c.x * CELL, c.y * CELL, CELL, CELL), good)


## Flugbahn eines Werfers vorausberechnen (gleiche Physik wie world.step_flying)
func draw_trajectory(m: Dictionary) -> void:
	var mv := werfer_muzzle(m)
	var p: Vector2 = mv[0]
	var v: Vector2 = mv[1]
	for s in 900:
		v.y = clampf(v.y + world.GRAV, -12.0, 8.0)
		p += v
		v.x *= 0.995
		var cx := int(floor(p.x))
		var cy := int(floor(p.y))
		if cx < 1 or cx >= world.W - 1 or cy >= world.H - 1:
			break
		if cy >= 0 and world.cells[cy * world.W + cx] != 0:
			draw_circle(p * CELL, 2.5, Color(1, 0.9, 0.3, 0.9))
			break
		if s % 3 == 0:
			draw_circle(p * CELL, 0.9, Color(1, 1, 1, 0.6))
