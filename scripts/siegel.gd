extends Node2D
## Werke versiegeln (Regelwerk 4): Eine Anlage wird fünf Minuten gemessen. Läuft sie gleichmäßig, stehen ihre Maschinen
## danach still, und das Spiel rechnet nur noch, was pro Minute hinein- und herausgeht. Öffnen geht jederzeit.
## m.sg = ID der Gruppe. Jede Änderung an einer versiegelten Maschine bricht das Siegel.

const CELL := 2
const FENSTER := 3600        # Ticks je Messfenster (1 Minute)
const ANZAHL := 5            # so viele Fenster müssen zusammenpassen
const GEDULD := 15           # nach so vielen Fenstern wird aufgegeben
const TEILE := ["band", "aufzug", "sieb", "trichter", "verteiler", "prozessor", "bohrer", "faeller", "lager", "kessel", "pumpe", "rohr", "grube"]

var game: Node2D
var gruppen := {}            # ID -> {ids, rect, rein, raus, lager, konto, kraft, vorrat, f, steht, rest}
var messungen: Array = []    # {ids, set, rect, t, fenster, jetzt, lager}
var misst := false
var wer := 0                 # Maschine, die gerade arbeitet (für die Bilanz)
var _t := 0
var _naechste := 1


func _ready() -> void:
	z_index = 5


func frei() -> bool:
	return game.kann("siegel")


# ---------------------------------------------------------------- Messen (Host)

func _leer() -> Dictionary:
	return {"raus": {}, "rein": {}, "zell": {}, "konto": {}}


## Rahmen gezogen: vorhandenes Siegel öffnen oder eine Messung beginnen. Rückgabe = Meldung
func rahmen(rect: Rect2i) -> String:
	var list: Dictionary = game.machines.list
	var offen := {}
	var ids: Array = []
	for m in list.values():
		if not rect.intersects(Rect2i(m.x, m.y, m.w, m.h)):
			continue
		if int(m.get("sg", 0)) > 0:
			offen[int(m.sg)] = true
		elif m.beh == "werfer":
			return "Werfer lassen sich nicht versiegeln."
		elif m.beh in TEILE:
			ids.append(m.id)
	if not offen.is_empty():
		for g in offen:
			oeffne(g)
		return "Siegel geöffnet."
	for k in range(messungen.size() - 1, -1, -1):
		if messungen[k].rect.intersects(rect):
			messungen.remove_at(k)
			misst = not messungen.is_empty()
			_sende()
			return "Messung abgebrochen."
	# Rohrnetze gehören ganz dazu oder gar nicht
	for netz in game.rohre.netze:
		var drin: Array = netz.glieder.filter(func(i): return i in ids)
		if not drin.is_empty() and drin.size() < netz.glieder.size():
			ids = ids.filter(func(i): return not i in drin)
	for id in ids:
		var m: Dictionary = list[id]
		if m.beh == "bohrer" and int(m.get("ader", -1)) < 0:
			return "Ein Bohrer ohne Ader wird irgendwann leer und lässt sich nicht versiegeln."
		if m.beh == "pumpe" and not m.get("see", false):
			return "Die Pumpe steht an einer Pfütze, die leer wird. Versiegeln geht nur an einem See."
	if ids.size() < 2:
		return "Zieh einen Rahmen um eine ganze Anlage."
	if messungen.size() >= 4:
		return "Es laufen schon vier Messungen."
	var r := Rect2i(list[ids[0]].x, list[ids[0]].y, 1, 1)
	var s := {}
	for id in ids:
		var m: Dictionary = list[id]
		r = r.merge(Rect2i(m.x, m.y, m.w, m.h))
		s[id] = true
	messungen.append({"ids": ids, "set": s, "rect": r, "t": 0, "fenster": [], "jetzt": _leer(), "lager": _lager(ids)})
	misst = true
	_sende()
	return "Messung läuft: Arbeitet die Anlage fünf Minuten gleichmäßig, wird sie versiegelt."


func _lager(ids: Array) -> Dictionary:
	var out := {}
	for id in ids:
		var m: Dictionary = game.machines.list.get(id, {})
		if not m.is_empty() and m.beh == "lager":
			out[id] = m.buf.duplicate()
	return out


## Jedes Teil, das von einer Maschine zur nächsten geht. 0 = freie Zelle
func fluss(von: int, nach: int, x: int, y: int, mat: int) -> void:
	for q in messungen:
		var a: bool = q.set.has(von)
		var b: bool = q.set.has(nach)
		if a == b:
			continue
		if a:
			var key := [von, nach, x, y, mat]
			q.jetzt.raus[key] = int(q.jetzt.raus.get(key, 0)) + 1
		else:
			var art: String = "zell" if von == 0 else "rein"
			q.jetzt[art][mat] = int(q.jetzt[art].get(mat, 0)) + 1


func konto(mat: int, n: int) -> void:
	for q in messungen:
		if q.set.has(wer):
			q.jetzt.konto[mat] = int(q.jetzt.konto.get(mat, 0)) + n


func _messen() -> void:
	for k in range(messungen.size() - 1, -1, -1):
		var q: Dictionary = messungen[k]
		for id in q.ids:
			if not game.machines.list.has(id):
				messungen.remove_at(k)
				game._broadcast_toast("Messung abgebrochen: Die Anlage wurde umgebaut.")
				q = {}
				break
		if q.is_empty():
			continue
		q.t += 1
		if q.t % FENSTER != 0:
			continue
		var lager := _lager(q.ids)
		q.jetzt.lager = {}
		for id in lager:
			var d := {}
			for mat in lager[id]:
				d[mat] = int(lager[id][mat]) - int(q.lager.get(id, {}).get(mat, 0))
			for mat in q.lager.get(id, {}):
				if not lager[id].has(mat):
					d[mat] = -int(q.lager[id][mat])
			q.jetzt.lager[id] = d
		q.lager = lager
		q.fenster.append(q.jetzt)
		q.jetzt = _leer()
		if q.fenster.size() >= ANZAHL and _stabil(q.fenster.slice(-ANZAHL)):
			messungen.remove_at(k)
			_versiegle(q)
		elif q.fenster.size() >= GEDULD:
			messungen.remove_at(k)
			game._broadcast_toast("Nicht versiegelt: Die Anlage läuft zu ungleichmäßig, oder es kommt nichts heraus.")
	misst = not messungen.is_empty()


func _stabil(f: Array) -> bool:
	var lo := 1 << 30
	var hi := 0
	for w in f:
		var n := 0
		for key in w.raus:
			n += w.raus[key]
		for id in w.lager:
			for mat in w.lager[id]:
				n += maxi(0, w.lager[id][mat])
		lo = mini(lo, n)
		hi = maxi(hi, n)
	return hi > 0 and hi - lo <= maxi(6, int(hi * 0.3))


## Fällt ein Teil von hier auf eine Maschine der Anlage?
func _bleibt_drin(x: int, y: int, s: Dictionary) -> bool:
	var w: Node2D = game.world
	for yy in range(y, mini(w.H, y + 200)):
		var c: int = w.cells[yy * w.W + x]
		if c == Defs.MACH:
			return s.has(w.owner_map[yy * w.W + x])
		if c >= w.FIXED or c != 0 and Defs.kind[c & 127] == Defs.STATIC:
			return false
	return false


func _versiegle(q: Dictionary) -> void:
	var f: Array = q.fenster.slice(-ANZAHL)
	var raus := {}
	var rein := {}
	var zell := {}
	var kto := {}
	var lager := {}
	for w in f:
		for key in w.raus:
			raus[key] = int(raus.get(key, 0)) + w.raus[key]
		for mat in w.rein:
			rein[mat] = int(rein.get(mat, 0)) + w.rein[mat]
		for mat in w.zell:
			zell[mat] = int(zell.get(mat, 0)) + w.zell[mat]
		for mat in w.konto:
			kto[mat] = int(kto.get(mat, 0)) + w.konto[mat]
		for id in w.lager:
			if not lager.has(id):
				lager[id] = {}
			for mat in w.lager[id]:
				lager[id][mat] = int(lager[id].get(mat, 0)) + w.lager[id][mat]
	# Teile, die innen von Maschine zu Maschine fallen, heben sich auf
	var frei_mat := {}
	var ports: Array = []
	for key in raus:
		if key[1] == 0:
			if _bleibt_drin(key[2], key[3], q.set):
				zell[key[4]] = int(zell.get(key[4], 0)) - raus[key]
				continue
			frei_mat[key[4]] = int(frei_mat.get(key[4], 0)) + raus[key]
		ports.append([key, float(raus[key])])
	for mat in zell:
		var zu_viel: int = zell[mat]
		if zu_viel > 0 and frei_mat.has(mat):
			# draußen hingefallen und wieder aufgenommen
			var weg := mini(zu_viel, frei_mat[mat])
			for p in ports:
				if p[0][1] == 0 and p[0][4] == mat:
					p[1] *= 1.0 - float(weg) / frei_mat[mat]
			zu_viel -= weg
		if zu_viel > ANZAHL * 2:
			rein[mat] = int(rein.get(mat, 0)) + zu_viel
	var g := {"ids": q.ids, "rect": q.rect, "rein": {}, "raus": [], "lager": {}, "konto": {}, "vorrat": {}, "rest": {}, "kraft": _kraft(q.ids), "f": 0.0, "steht": false}
	for mat in rein:
		g.rein[mat] = rein[mat] / float(ANZAHL)
	for p in ports:
		if p[1] >= 1.0:
			g.raus.append([p[0][0], p[0][1], p[0][2], p[0][3], p[0][4], p[1] / ANZAHL, 0.0])
	for id in lager:
		g.lager[id] = {}
		for mat in lager[id]:
			if absi(lager[id][mat]) >= ANZAHL:
				g.lager[id][mat] = lager[id][mat] / float(ANZAHL)
	for mat in kto:
		g.konto[mat] = kto[mat] / float(ANZAHL)
	var gid := _naechste
	_naechste += 1
	gruppen[gid] = g
	for id in g.ids:
		var m: Dictionary = game.machines.list[id]
		m.sg = gid
		m.warn = 0
	_sende()
	game._broadcast_toast("Werk versiegelt: %s" % beschreibe(g))


func _kraft(ids: Array) -> float:
	var k := 0.0
	for id in ids:
		var m: Dictionary = game.machines.list.get(id, {})
		if not m.is_empty() and Defs.machines[m.type].has("kraft"):
			k += float(m.get("kraft", 0.0))
	return k


# ---------------------------------------------------------------- Betrieb (Host)

func tick() -> void:
	if game.evo.regeln < 4:
		return
	_t += 1
	if misst:
		_messen()
	for gid in gruppen.keys():
		_laufe(gid, gruppen[gid])
	if _t % 120 == 0 and (not gruppen.is_empty() or misst):
		_sende()


func _laufe(gid: int, g: Dictionary) -> void:
	var voll := false
	for p in g.raus:
		if not g.steht:
			p[6] += p[5] / 3600.0 * g.f
		while p[6] >= 1.0 and _gib(p):
			p[6] -= 1.0
		voll = voll or p[6] >= 8.0
	# staut sich ein Ausgang, steht das ganze Werk wie im echten Betrieb
	g.steht = voll
	if _t % 60 != gid % 60 or voll:
		return
	var f := 1.0
	for mat in g.rein:
		f = minf(f, float(g.vorrat.get(mat, 0.0)) / maxf(0.001, g.rein[mat] / 60.0))
	if g.kraft > 0.0:
		f = minf(f, _kraft(g.ids) / g.kraft)
	for id in g.lager:
		var m: Dictionary = game.machines.list[id]
		for mat in g.lager[id]:
			var je: float = g.lager[id][mat] / 60.0
			if je > 0.0 and m.n >= game.machines.buffer(m, 3000):
				f = 0.0
			elif je < 0.0 and int(m.buf.get(mat, 0)) < 2:
				game._broadcast_toast("Siegel gebrochen: In der Lagertruhe ist nichts mehr.")
				oeffne(gid)
				return
	g.f = f
	for mat in g.rein:
		g.vorrat[mat] = maxf(0.0, float(g.vorrat.get(mat, 0.0)) - g.rein[mat] / 60.0 * f)
	for id in g.lager:
		var m: Dictionary = game.machines.list[id]
		for mat in g.lager[id]:
			var n := _ganz(g, [id, mat], g.lager[id][mat] / 60.0 * f)
			if n > 0:
				m.buf[mat] = int(m.buf.get(mat, 0)) + n
				m.n += n
			for k in -n:
				if int(m.buf.get(mat, 0)) > 0:
					game.machines._take(m, mat)
	for mat in g.konto:
		var n := _ganz(g, [0, mat], g.konto[mat] / 60.0 * f)
		if n > 0:
			game.fabrik.gemacht(mat, n)
		elif n < 0:
			game.fabrik.verbraucht(mat, -n)


## Bruchteile ansparen, ganze Teile herausgeben
func _ganz(g: Dictionary, key: Array, n: float) -> int:
	var s: float = float(g.rest.get(key, 0.0)) + n
	g.rest[key] = s - int(s)
	return int(s)


func _gib(p: Array) -> bool:
	var ms: Node2D = game.machines
	if p[1] > 0 and ms.list.has(p[1]):
		ms.von = p[0]
		var ok: bool = ms.absorb_id(p[1], p[4], p[2], p[3])
		ms.von = 0
		return ok
	if p[2] < 0:
		return false
	return game.world.try_output(p[2], p[3], p[4], p[0])


## Versiegelte Maschinen nehmen an, was das Werk gemessen gebraucht hat, mit zwanzig Sekunden Vorrat
func nimm(m: Dictionary, mat: int) -> bool:
	var g: Dictionary = gruppen.get(int(m.sg), {})
	if g.is_empty() or not g.rein.has(mat):
		return false
	var da := float(g.vorrat.get(mat, 0.0))
	if da >= maxf(10.0, g.rein[mat] / 3.0):
		return false
	g.vorrat[mat] = da + 1.0
	return true


func oeffne(gid: int) -> void:
	if not gruppen.has(gid):
		return
	var g: Dictionary = gruppen[gid]
	gruppen.erase(gid)
	for id in g.ids:
		if game.machines.list.has(id):
			game.machines.list[id].erase("sg")
	_sende()


## "120 Eisen, 40 Platten pro Minute"
func beschreibe(g: Dictionary) -> String:
	var sum := {}
	for p in g.raus:
		sum[p[4]] = float(sum.get(p[4], 0.0)) + p[5]
	for id in g.lager:
		for mat in g.lager[id]:
			if g.lager[id][mat] > 0.0:
				sum[mat] = float(sum.get(mat, 0.0)) + g.lager[id][mat]
	var keys: Array = sum.keys()
	keys.sort_custom(func(a, b): return sum[a] > sum[b])
	var t: Array = keys.slice(0, 3).map(func(k): return "%d %s" % [roundi(sum[k]), Defs.mat_name(k)])
	return ", ".join(t) + " pro Minute"


# ---------------------------------------------------------------- Netz, Speichern

func _sende() -> void:
	for peer in game.ready_peers:
		game.rpc_id(peer, "rx_siegel", bild())


## Was Gäste zum Anzeigen brauchen
func bild() -> Array:
	var g := {}
	for id in gruppen:
		g[id] = [gruppen[id].ids, gruppen[id].rect, gruppen[id].f, gruppen[id].get("text", beschreibe(gruppen[id]))]
	return [g, messungen.map(func(q): return [q.rect, q.t])]


func empfange(a: Array) -> void:
	for m in game.machines.list.values():
		m.erase("sg")
	gruppen = {}
	for id in a[0]:
		var q: Array = a[0][id]
		gruppen[id] = {"ids": q[0], "rect": q[1], "f": q[2], "text": q[3]}
		for mid in q[0]:
			if game.machines.list.has(mid):
				game.machines.list[mid].sg = id
	messungen = a[1].map(func(q): return {"rect": q[0], "t": q[1]})


func _um(d: Dictionary, f: Callable) -> Dictionary:
	var out := {}
	for k in d:
		out[f.call(k)] = d[k]
	return out


## Materialien als Namen, damit Mods die Nummern verschieben dürfen
func stand() -> Dictionary:
	var out := {}
	for id in gruppen:
		var g: Dictionary = gruppen[id]
		var lager := {}
		for l in g.lager:
			lager[l] = _um(g.lager[l], Defs.mat_key)
		out[id] = {"ids": g.ids, "rect": g.rect, "kraft": g.kraft, "f": g.f, "lager": lager,
			"rein": _um(g.rein, Defs.mat_key), "vorrat": _um(g.vorrat, Defs.mat_key), "konto": _um(g.konto, Defs.mat_key),
			"raus": g.raus.map(func(p): return [p[0], p[1], p[2], p[3], Defs.mat_key(p[4]), p[5], p[6]])}
	return {"gruppen": out, "naechste": _naechste}


func lade(d: Dictionary) -> void:
	gruppen = {}
	messungen = []
	misst = false
	_naechste = int(d.get("naechste", 1))
	for id in d.get("gruppen", {}):
		var g: Dictionary = d.gruppen[id]
		var lager := {}
		for l in g.lager:
			lager[l] = _um(g.lager[l], Defs.mid)
		gruppen[id] = {"ids": g.ids, "rect": g.rect, "kraft": g.kraft, "f": g.f, "steht": false, "rest": {}, "lager": lager,
			"rein": _um(g.rein, Defs.mid), "vorrat": _um(g.vorrat, Defs.mid), "konto": _um(g.konto, Defs.mid),
			"raus": g.raus.map(func(p): return [p[0], p[1], p[2], p[3], Defs.mid(p[4]), p[5], p[6]])}
	for m in game.machines.list.values():
		if m.has("sg") and not gruppen.has(int(m.sg)):
			m.erase("sg")
	# fehlt eine Maschine (Mod entfernt), ist das Siegel gebrochen
	for id in gruppen.keys():
		if not gruppen[id].ids.all(func(i): return game.machines.list.has(i)):
			oeffne(id)


# ---------------------------------------------------------------- Zeichnen

func _process(_dt: float) -> void:
	if not gruppen.is_empty() or not messungen.is_empty() or _war:
		_war = not gruppen.is_empty() or not messungen.is_empty()
		queue_redraw()


var _war := false


func _draw() -> void:
	if game.local == null:
		return
	var font := ThemeDB.fallback_font
	var tex: Texture2D = Icons.art("bau_siegel")
	for g in gruppen.values():
		var r := Rect2(g.rect.position * CELL, g.rect.size * CELL).grow(2.0)
		draw_rect(r, Color("#d8414a", 0.10))
		draw_rect(r, Color("#e5606a", 0.75), false, 1.0)
		if tex:
			draw_texture_rect(tex, _kasten(r.position + Vector2(r.size.x, 0), Rect2(-8, -8, 16, 16)), false)
		var t: String = g.get("text", "")
		if t == "":
			t = beschreibe(g)
			g.text = t
		if float(g.f) < 0.95:
			t += " (%d %%)" % roundi(g.f * 100.0)
		_schrift(font, r, t, Color.WHITE if float(g.f) >= 0.5 else Color("#ffb0a6"))
	for q in messungen:
		var r := Rect2(q.rect.position * CELL, q.rect.size * CELL).grow(2.0)
		var f := fmod(float(q.t) / (FENSTER * ANZAHL), 1.0) if q.t >= FENSTER * ANZAHL else float(q.t) / (FENSTER * ANZAHL)
		draw_rect(r, Color("#ffd84a", 0.8), false, 1.0)
		draw_rect(Rect2(r.position + Vector2(0, -3), Vector2(r.size.x * f, 2)), Color("#ffd84a"))
		var s := maxi(0, (FENSTER * ANZAHL - int(q.t)) / 60)
		_schrift(font, r, "Messung: noch %d:%02d" % [s / 60, s % 60] if s > 0 else "Messung: läuft noch ungleichmäßig", Color("#ffe27a"))


func _schrift(font: Font, r: Rect2, t: String, col: Color) -> void:
	var p := r.position + Vector2(0, -5)
	# groß gesetzt und verkleinert gezeichnet, damit die Schrift beim Heranzoomen scharf bleibt
	draw_set_transform(p, 0.0, Vector2(0.2, 0.2))
	draw_string_outline(font, Vector2.ZERO, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, 14, Color("#1c1827"))
	draw_string(font, Vector2.ZERO, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, col)
	draw_set_transform(Vector2.ZERO)


## Bild mit seinem Drehpunkt bei p, dazu der Rand, den jedes gerenderte Bild hat
func _kasten(p: Vector2, box: Rect2) -> Rect2:
	return Rect2(p + box.position, box.size).grow(game.machines.RAND)
