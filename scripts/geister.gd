extends Node2D
## Geisterbau: Teile eines Bauplans oder einer Vorlage, für die beim Einfügen das Material fehlte, bleiben als
## durchsichtige Platzhalter stehen. Ist ihr Besitzer in der Nähe und hat das Material (Tasche + Truhen in der
## Nähe), baut der Host sie von selbst. Abriss-Werkzeug oder Strg+Z nach dem Einfügen räumen sie weg.
##
## Host hält die Liste und schickt sie bei Änderungen an alle. Gespeichert wird sie mit der Welt (welt_stand).

const BAU_ALLE := 30          # Ticks zwischen zwei Bauversuchen (½ s)
const JE_DURCHGANG := 24      # höchstens so viele Teile je Durchgang
const MAX_TEILE := 4000       # Obergrenze, damit der Spielstand nicht ausufert
const MAX_WAENDE := 40000

var game: Node2D
var liste: Array = []          # [{id, p: Spielername, type, x, y, w, h, dir, cfg}]
var waende := {}               # Zellindex -> Spielername
var art := {}                  # Zellindex -> Mauerart ("wand" | "erdblock")
var _next := 1
var _dirty := false
var _peers := 0
var _sende_ab := 0


func _ready() -> void:
	z_index = 3


func leer() -> bool:
	return liste.is_empty() and waende.is_empty()


# ---------------------------------------------------------------- Host

## Neuen Geist für ein Teil anlegen; Ergebnis: seine Nummer (0 = nicht angelegt)
func neu(pname: String, t: Dictionary) -> int:
	if liste.size() >= MAX_TEILE:
		return 0
	var g := {"id": _next, "p": pname, "type": str(t.type), "x": int(t.x), "y": int(t.y), "w": int(t.w), "h": int(t.h), "dir": int(t.dir), "cfg": t.get("cfg", {})}
	_next += 1
	liste.append(g)
	_dirty = true
	return g.id


func neue_waende(pname: String, cells: PackedInt32Array, mauer: String = "wand") -> void:
	for i in cells:
		if waende.size() >= MAX_WAENDE:
			break
		waende[i] = pname
		art[i] = mauer
		_dirty = true


func weg(id: int) -> void:
	for k in liste.size():
		if int(liste[k].id) == id:
			liste.remove_at(k)
			_dirty = true
			return


## Alles im Rahmen entfernen (Abriss-Werkzeug); Ergebnis: Anzahl
func weg_im(rect: Rect2i) -> int:
	var n := 0
	for k in range(liste.size() - 1, -1, -1):
		var g: Dictionary = liste[k]
		if rect.intersects(Rect2i(g.x, g.y, g.w, g.h)) or rect.has_point(Vector2i(g.x, g.y)):
			liste.remove_at(k)
			n += 1
	var W: int = game.world.W
	for i in waende.keys():
		if rect.has_point(Vector2i(int(i) % W, int(i) / W)):
			waende.erase(i)
			art.erase(i)
			n += 1
	if n > 0:
		_dirty = true
	return n


func tick() -> void:
	if not game.is_host:
		return
	if game.ready_peers.size() != _peers:
		_peers = game.ready_peers.size()
		_dirty = true
	if game._frame % BAU_ALLE == 0 and not leer():
		_baue()
	if _dirty and game._frame >= _sende_ab:
		_dirty = false
		_sende_ab = game._frame + 30
		_sende()


func _baue() -> void:
	var wer := {}                     # Spielername -> peer_id
	for pid in game.players:
		wer[game.players[pid].pname] = pid
	var reich: float = (game.DIG_RANGE + 40.0) * game.CELL
	var gebaut := 0
	var beutel := {}                  # peer_id -> Beutel (einmal je Durchgang)
	var aenderung := {}               # Spielername -> {add, addw, adde}
	for k in range(liste.size() - 1, -1, -1):
		if gebaut >= JE_DURCHGANG:
			break
		var g: Dictionary = liste[k]
		if not wer.has(g.p):
			continue
		var pid: int = wer[g.p]
		var p: Node2D = game.players[pid]
		if p.position.distance_to(Vector2(g.x + g.w * 0.5, g.y + g.h * 0.5) * game.CELL) > reich:
			continue
		if not beutel.has(pid):
			beutel[pid] = game._beutel(pid)
		var bt: Dictionary = beutel[pid]
		if bt.is_empty():
			continue
		var res: Array = game.builder.place_machine(bt.pool, g)
		if res[0] > 0:
			liste.remove_at(k)
			gebaut += 1
			_dirty = true
			if not aenderung.has(g.p):
				aenderung[g.p] = {"add": []}
			aenderung[g.p].add.append(game.builder.copy_of(res[0]))
		elif res[1] == "gesperrt" or res[1] == "platz" and not game.machines.at_cell(g.x, g.y).is_empty():
			liste.remove_at(k)          # dort steht inzwischen etwas anderes
			_dirty = true
	# Mauern: je Spieler die nahen Zellen
	if not waende.is_empty() and gebaut < JE_DURCHGANG:
		var W: int = game.world.W
		var je := {}                     # Spielername -> {art -> PackedInt32Array}
		for i in waende:
			var pn: String = waende[i]
			if not wer.has(pn):
				continue
			var p: Node2D = game.players[wer[pn]]
			if p.position.distance_to(Vector2(int(i) % W, int(i) / W) * game.CELL) > reich:
				continue
			var a: String = art.get(i, "wand")
			if not je.has(pn):
				je[pn] = {}
			if not je[pn].has(a):
				je[pn][a] = PackedInt32Array()
			if je[pn][a].size() < 400:
				je[pn][a].append(int(i))
		for pn in je:
			var pid: int = wer[pn]
			if not beutel.has(pid):
				beutel[pid] = game._beutel(pid)
			var bt: Dictionary = beutel[pid]
			if bt.is_empty():
				continue
			for a in je[pn]:
				var cells: PackedInt32Array = je[pn][a]
				var done: PackedInt32Array = game.builder._place_walls(bt.pool, cells, a)
				for i in done:
					waende.erase(i)
					art.erase(i)
				# besetzte Zellen (nicht leer, nicht lose, nicht flüssig) sind erledigt
				for i in cells:
					if waende.has(i) and not game.world.bau_frei(i) and not game.world.is_liquid(i % W, i / W):
						waende.erase(i)
						art.erase(i)
				if not done.is_empty():
					_dirty = true
					if not aenderung.has(pn):
						aenderung[pn] = {"add": []}
					aenderung[pn]["adde" if a == "erdblock" else "addw"] = done
	for pid in beutel:
		if not beutel[pid].is_empty():
			game._abrechnen(beutel[pid])
	for pn in aenderung:
		game.builder.record(pn, aenderung[pn])


func _sende() -> void:
	var data := bild()
	queue_redraw()
	for peer in game.ready_peers:
		game.rpc_id(peer, "rx_geister", data)


func bild() -> Array:
	var l: Array = []
	for g in liste:
		l.append([g.id, g.p, g.type, g.x, g.y, g.w, g.h, g.dir])
	return [l, PackedInt32Array(waende.keys())]


## Client: Stand vom Host übernehmen
func empfange(d: Array) -> void:
	liste.clear()
	for e in d[0]:
		liste.append({"id": e[0], "p": e[1], "type": e[2], "x": e[3], "y": e[4], "w": e[5], "h": e[6], "dir": e[7], "cfg": {}})
	waende.clear()
	for i in d[1]:
		waende[i] = ""
	queue_redraw()


# ---------------------------------------------------------------- Speichern (mit der Welt)

func stand() -> Dictionary:
	var w := {}
	for i in waende:
		w[i] = [waende[i], art.get(i, "wand")]
	return {"liste": liste.duplicate(true), "waende": w, "next": _next}


func lade(d: Dictionary) -> void:
	liste = Array(d.get("liste", [])).duplicate(true)
	waende.clear()
	art.clear()
	var w: Dictionary = d.get("waende", {})
	for i in w:
		waende[int(i)] = str(w[i][0])
		art[int(i)] = str(w[i][1])
	_next = int(d.get("next", liste.size() + 1))
	_dirty = true
	queue_redraw()


# ---------------------------------------------------------------- Zeichnen

var _blink := 0.0


func _process(dt: float) -> void:
	if leer():
		return
	_blink += dt
	if int(_blink * 4.0) != int((_blink - dt) * 4.0):
		queue_redraw()


func _draw() -> void:
	if leer() or game == null:
		return
	var C: int = game.CELL
	var sicht := get_viewport_rect()
	var inv := get_canvas_transform().affine_inverse()
	var welt := Rect2(inv * sicht.position, inv.basis_xform(sicht.size)).grow(40)
	var a := 0.28 + 0.1 * sin(_blink * 3.0)
	var col := Color(0.55, 0.85, 1.0, a)
	for g in liste:
		var r := Rect2(g.x * C, g.y * C, g.w * C, g.h * C)
		if not welt.intersects(r):
			continue
		draw_rect(r, col)
		_strich(r, Color(0.7, 0.92, 1.0, 0.85))
		if g.w >= 5 and g.h >= 5:
			var s := minf(10.0, minf(r.size.x, r.size.y) - 2.0)
			draw_texture_rect(Icons.machine(g.type), Rect2(r.get_center() - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(1, 1, 1, 0.55))
	var W: int = game.world.W
	for i in waende:
		var p := Vector2(int(i) % W * C, int(i) / W * C)
		if welt.has_point(p):
			draw_rect(Rect2(p, Vector2(C, C)), col)


## gestrichelter Rahmen: sieht nach „noch nicht da“ aus
func _strich(r: Rect2, c: Color) -> void:
	for seite in [[r.position, Vector2(r.end.x, r.position.y)], [Vector2(r.end.x, r.position.y), r.end], [r.end, Vector2(r.position.x, r.end.y)], [Vector2(r.position.x, r.end.y), r.position]]:
		var a: Vector2 = seite[0]
		var b: Vector2 = seite[1]
		var lang := a.distance_to(b)
		var n := maxi(1, int(lang / 3.0))
		for k in range(0, n, 2):
			draw_line(a.lerp(b, float(k) / n), a.lerp(b, minf(1.0, float(k + 1) / n)), c, 0.6)
