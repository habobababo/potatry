extends Node2D
## Stromzeit (Regelwerk 4): Masten tragen Antrieb vom Generator in die Ferne, Sensoren und Schalter lassen Maschinen
## auf sechs Funkfarben reagieren (m.cfg.sig: +k = läuft nur, wenn Farbe k an ist, -k = nur, wenn sie aus ist).

const CELL := 2
const SPANNE := 95.0           # Zellen von Mast zu Mast
const VERSORGT := 48.0         # so weit um einen Mast bekommen Maschinen Strom
const SPEICHER := 3000.0       # Antrieb-Sekunden je Stromspeicher
const FARBEN := [["Rot", Color("#ff5a5a")], ["Gelb", Color("#ffd84a")], ["Grün", Color("#6fdc6a")], ["Blau", Color("#5ab4ff")], ["Lila", Color("#c58aff")], ["Weiß", Color("#ffffff")]]
const HOERT := ["band", "aufzug", "sieb", "trichter", "verteiler", "werfer", "prozessor", "bohrer", "lager", "faeller", "kessel", "pumpe", "generator", "bahnhof", "teleport", "fracht", "heizung"]

var game: Node2D
var netze: Array = []          # {masten, gen, speicher: [IDs], gibt, last, f, voll}
var leitungen: Array = []      # [ID, ID]
var an: Array = [false, false, false, false, false, false, false]     # Index 1–6
var _sig := []
var _t := 0


func _ready() -> void:
	z_index = 3


func tick() -> void:
	if game.evo.regeln < 4:
		return
	_t += 1
	if _t % 15 == 0:
		_signale()
	if _t % 60 == 0:
		for peer in game.ready_peers:
			game.rpc_id(peer, "rx_strom", an, _info())


# ---------------------------------------------------------------- Signale

## Darf die Maschine nach ihrer Funkfarbe gerade laufen?
func darf(m: Dictionary) -> bool:
	var s := int(m.cfg.get("sig", 0))
	return s == 0 or an[absi(s)] == (s > 0)


func _signale() -> void:
	var neu := [false, false, false, false, false, false, false]
	for m in game.machines.list.values():
		if m.beh == "sensor":
			var n := messwert(m)
			var ab := int(m.cfg.get("ab", 500))
			# etwas Spiel, damit nichts flattert
			var viel: bool = n >= (ab * 0.9 if m.get("viel", false) else float(ab)) and (ab == 0 or n > 0)
			m.viel = viel
			m.n = n
			m.prog = 1 if viel == bool(m.cfg.get("mehr", true)) else 0
		elif m.beh == "schalter":
			m.prog = 1 if m.cfg.get("an", false) else 0
		else:
			continue
		if m.prog > 0:
			neu[clampi(int(m.cfg.get("kanal", 1)), 1, 6)] = true
	an = neu


## Was misst der Sensor? Inhalt aller Maschinen, die er berührt, bei Stromspeichern Prozent
func messwert(m: Dictionary) -> int:
	var was := Defs.mid(str(m.cfg.get("was", "")))
	var n := 0
	for id in game.rohre.nachbarn(m):
		var q: Dictionary = game.machines.list.get(id, {})
		if q.is_empty() or q.beh in ["sensor", "schalter"]:
			continue
		if q.beh == "speicher":
			n += int(q.prog)
		elif game.machines.carries(q):
			n += q.im.size() if was <= 0 else q.im.count(was)
		elif was > 0:
			n += int(q.buf.get(was, 0)) + int(q.out.get(was, 0))
		else:
			n += int(q.n) + int(q.on)
	return n


# ---------------------------------------------------------------- Netz

func _mitte(m: Dictionary) -> Vector2:
	return Vector2(m.x + m.w * 0.5, m.y + m.h * 0.5)


## Hier hängt das Kabel
func haken(m: Dictionary) -> Vector2:
	return Vector2(m.x + m.w * 0.5, m.y + 0.8)


func _baue(zwang: bool = false) -> void:
	var sig := [game.machines.list.size(), game.machines.next_id]
	if sig == _sig and not zwang:
		return
	_sig = sig
	var k: Array = []
	for m in game.machines.list.values():
		if m.beh in ["mast", "generator", "speicher"]:
			k.append(m)
	k.sort_custom(func(a, b): return a.id < b.id)
	var paare: Array = []
	for i in k.size():
		for j in range(i + 1, k.size()):
			var beide: bool = k[i].beh == "mast" and k[j].beh == "mast"
			if not beide and k[i].beh != "mast" and k[j].beh != "mast":
				continue
			var d := haken(k[i]).distance_to(haken(k[j]))
			if d <= (SPANNE if beide else VERSORGT):
				paare.append([d, i, j])
	paare.sort()
	# kürzeste Kabel zuerst, keine Schleifen
	var wurzel: Array = range(k.size())
	leitungen = []
	for p in paare:
		var a := _find(wurzel, p[1])
		var b := _find(wurzel, p[2])
		if a != b:
			wurzel[a] = b
			leitungen.append([k[p[1]].id, k[p[2]].id])
	var g := {}
	for i in k.size():
		var w := _find(wurzel, i)
		if not g.has(w):
			g[w] = {"masten": [], "gen": [], "speicher": [], "gibt": 0.0, "last": 0.0, "f": 1.0, "voll": 0.0}
		g[w][{"mast": "masten", "generator": "gen", "speicher": "speicher"}[k[i].beh]].append(k[i].id)
	netze = g.values()


func _find(w: Array, i: int) -> int:
	while w[i] != i:
		i = w[i]
	return i


## Host, jede halbe Sekunde nach den Rädern: offen = ID -> Antrieb, der noch fehlt
func verteile(offen: Dictionary) -> void:
	_baue(_t % 600 < 30)
	var list: Dictionary = game.machines.list
	for netz in netze:
		var gibt := 0.0
		for id in netz.gen:
			if list.has(id) and darf(list[id]):
				gibt += float(list[id].kraft) * float(Defs.machines[list[id].type].strom)
		var nehmer: Array = []
		var last := 0.0
		for id in offen:
			if offen[id] <= 0.001 or list[id].beh == "generator":
				continue
			var p := _mitte(list[id])
			for mid in netz.masten:
				if list.has(mid) and _mitte(list[mid]).distance_to(p) <= VERSORGT:
					nehmer.append(id)
					if game.antrieb._arbeitet(list[id]):
						last += offen[id]
					break
		var ladung := 0.0
		for id in netz.speicher:
			if list.has(id):
				ladung += float(list[id].get("lad", 0.0))
		var platz: float = SPEICHER * netz.speicher.size() - ladung
		var f := 1.0
		var zug := last                 # so viel müssen die Generatoren wirklich leisten
		if gibt >= last:
			var lade := minf((gibt - last) * 0.5, platz)
			ladung += lade
			zug += lade * 2.0
		else:
			var aus := minf((last - gibt) * 0.5, ladung)
			ladung -= aus
			zug = gibt
			f = (gibt + aus * 2.0) / last
		if gibt <= 0.0 and ladung <= 0.0:
			f = 0.0
		for id in netz.speicher:
			if list.has(id):
				list[id].lad = ladung / netz.speicher.size()
				list[id].prog = roundi(list[id].lad * 100.0 / SPEICHER)
		for id in netz.gen:
			if list.has(id):
				list[id].auslast = clampf(zug / gibt, 0.0, 1.0) if gibt > 0.0 else 1.0
				list[id].knapp = f < 0.9 and last > 0.0
		for id in nehmer:
			var m: Dictionary = list[id]
			m.kraft = minf(1.0, float(m.kraft) + offen[id] / float(Defs.machines[m.type].kraft) * f)
			offen[id] *= 1.0 - f
		netz.gibt = gibt
		netz.last = last
		netz.f = f
		netz.voll = ladung / maxf(1.0, SPEICHER * netz.speicher.size())


func _info() -> Array:
	return netze.map(func(n): return [(n.masten + n.gen + n.speicher).min(), n.gibt, n.last, n.f, n.voll])


func empfange(a: Array, info: Array) -> void:
	an = a
	_baue()
	for n in netze:
		for q in info:
			if q[0] == (n.masten + n.gen + n.speicher).min():
				n.gibt = q[1]
				n.last = q[2]
				n.f = q[3]
				n.voll = q[4]


## Text fürs Maschinenfenster
func text(id: int) -> String:
	for n in netze:
		if id in n.masten or id in n.gen or id in n.speicher:
			var t := "Stromnetz: %.1f erzeugt, %.1f gebraucht" % [n.gibt, n.last]
			if n.f < 0.9 and n.last > 0.0:
				t += "\n[color=#ff8a7a]Zu wenig Strom: Alle laufen mit %d %%.[/color]" % roundi(n.f * 100.0)
			if not n.speicher.is_empty():
				t += "\nSpeicher: %d %% voll" % roundi(n.voll * 100.0)
			return t + "\n%d Masten, %d Generatoren" % [n.masten.size(), n.gen.size()]
	return "Hängt an keinem Netz. Ein Mast muss näher als %d Zellen stehen." % int(VERSORGT)


func lade() -> void:
	_sig = []
	netze = []
	leitungen = []
	an = [false, false, false, false, false, false, false]


# ---------------------------------------------------------------- Zeichnen

func _process(_dt: float) -> void:
	if game.local != null and game.evo.regeln >= 4:
		_baue()
		queue_redraw()


func _kabel(p: Vector2, q: Vector2, col: Color, dick: float) -> void:
	var sack := minf(16.0, p.distance_to(q) * 0.09)
	var pts := PackedVector2Array()
	for k in 13:
		var f := k / 12.0
		pts.append(p.lerp(q, f) + Vector2(0, sack * 4.0 * f * (1.0 - f)))
	draw_polyline(pts, col, dick)


func _draw() -> void:
	if game.local == null or game.evo.regeln < 4:
		return
	var list: Dictionary = game.machines.list
	var me: Vector2 = game.local.position
	for l in leitungen:
		if not list.has(l[0]) or not list.has(l[1]):
			continue
		var p := haken(list[l[0]]) * CELL
		var q := haken(list[l[1]]) * CELL
		if p.distance_to(me) < 1200.0 or q.distance_to(me) < 1200.0:
			_kabel(p, q, Color("#2a2238", 0.9), 1.5)
			_kabel(p, q, Color("#7f8ba3", 0.9), 0.6)
	for m in list.values():
		var s := int(m.cfg.get("sig", 0))
		if s != 0:
			var c: Color = FARBEN[absi(s) - 1][1]
			var o := Vector2(m.x * CELL + 2.5, m.y * CELL + 2.5)
			var hell := darf(m)
			draw_circle(o, 2.2, Color("#1b1b24"))
			draw_circle(o, 1.5, c if hell else c.darkened(0.65))
			if s < 0:
				draw_line(o + Vector2(-1.6, 1.6), o + Vector2(1.6, -1.6), Color("#1b1b24"), 0.6)
	var g: Dictionary = game.machines.ghost
	if not g.has("x") or not Defs.machines.has(g.get("type", "")):
		return
	var beh := str(Defs.machines[g.type].behavior)
	if not beh in ["mast", "generator", "speicher"] and not Defs.machines[g.type].has("kraft"):
		return
	var d: Dictionary = Defs.machines[g.type]
	var hier := Vector2(g.x + d.w * 0.5, g.y + 0.8)
	if beh == "mast":
		draw_arc(Vector2(hier.x, g.y + d.h * 0.5) * CELL, VERSORGT * CELL, 0, TAU, 72, Color("#ffd84a", 0.6), 1.2)
	for m in list.values():
		if m.beh in ["mast", "generator", "speicher"] and (m.beh == "mast" or beh == "mast"):
			var weit := haken(m).distance_to(hier)
			if beh in ["mast", "generator", "speicher"]:
				if weit <= (SPANNE if beh == "mast" and m.beh == "mast" else VERSORGT):
					_kabel(haken(m) * CELL, hier * CELL, Color("#ffd84a", 0.55), 1.0)
			elif weit < 130.0:
				draw_arc(_mitte(m) * CELL, VERSORGT * CELL, 0, TAU, 72, Color("#ffd84a", 0.3), 1.0)
