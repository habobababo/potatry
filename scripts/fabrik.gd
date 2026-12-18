extends Node2D
## Fabrik-Kern (Regelwerk 3, Welten ab 0.10): tiefe Adern, Appetit der Mutterpotato und Durchsatz.
## Adern: feste Punkte im Gestein, die ein Bohrer darüber dauerhaft und gleichmäßig anzapft.
## Appetit: Die Mutterpotato will eine Menge pro Minute, eine Weile am Stück (data/progress.json → tiers.appetit/halten).
## Durchsatz gilt in jeder Welt, auch in alten.

const WorldGen := preload("res://scripts/worldgen.gd")
const CELL := 2
const ADER_HALB := 13        # halbe Breite einer Ader (Zellen): Platz für drei Bohrer nebeneinander
const ADER_RATE := 150.0     # Teile pro Minute und Bohrer ohne Forschung
const FENSTER := 20          # Appetit wird über so viele Sekunden gemessen
const MESSEN := 300          # Ticks je Messung des Durchsatzes

var game: Node2D
var adern: Array = []        # [x, y, Material-Key]
var satt := 0.0              # Sekunden, die der Appetit schon gestillt ist
var bonus := false           # letzte Stufe wird weiter versorgt: Maschinen laufen ein Viertel schneller
var zufluss := {}            # mat_id -> Teile pro Minute an die Mutterpotato
var raten := {}              # Maschinen-ID -> [Teile pro Minute, Auslastung 0..1 oder -1]
var bilanz := {}             # mat_id -> [gemacht, verbraucht] pro Minute

var _jetzt := {}             # Lieferungen der laufenden Sekunde
var _ring: Array = []
var _cnt := {}
var _busy := {}
var _plus := {}
var _minus := {}
var _t := 0
var _abgelehnt := {}         # mat_id -> wann zuletzt gemeldet


func _ready() -> void:
	z_index = 1


func neu() -> bool:
	return game.evo.regeln >= 3


# ---------------------------------------------------------------- Adern

func lege_adern(s: int) -> void:
	adern = []
	var rng := RandomNumberGenerator.new()
	rng.seed = s + 313
	var w: Node2D = game.world
	var sx: int = game.spawn.x
	if game.map_version >= 10:
		_lege_planet(sx, rng)
		return
	# rund um den Start liegt von allem Einfachen etwas
	for a in [["erde", -28, 22], ["knolle", 40, 24], ["stein", -150, 30], ["kohle", 168, 32], ["sand", 232, 36], ["eisenerz", -225, 44], ["kupfererz", 300, 44], ["erde", -290, 26]]:
		_setze_ader(sx + int(a[1]) + rng.randi_range(-6, 6), int(a[2]) + rng.randi_range(0, 8), a[0], rng)
	var oben := ["erde", "eisenerz", "knolle", "kohle", "kupfererz", "sand", "stein"]
	var mitte := ["eisenerz", "golderz", "kohle", "kupfererz"]
	var tief := ["manakristall", "golderz", "eisenerz"]
	var i := rng.randi_range(0, 99)
	var x := 60 + rng.randi_range(0, 40)
	while x < w.W - 60:
		if absi(x - sx) > 345:
			_setze_ader(x, rng.randi_range(28, 70), oben[i % oben.size()], rng)
		if i % 2 == 0:
			_setze_ader(x + rng.randi_range(-20, 20), rng.randi_range(125, 210), mitte[(i / 2) % mitte.size()], rng)
		_setze_ader(x + rng.randi_range(-20, 20), rng.randi_range(260, 380), tief[i % tief.size()], rng)
		i += 1
		x += rng.randi_range(78, 118)
	w.mark_all_dirty()


## Fremde Planeten: ihr eigener Rohstoff liegt gleich neben dem Landeplatz
func _lege_planet(sx: int, rng: RandomNumberGenerator) -> void:
	var mond: bool = game.map_version == WorldGen.MOND
	var nah: Array = [["mondstaub", 90, 26], ["mondstaub", -110, 30], ["eisenerz", 190, 50], ["golderz", -210, 60], ["manakristall", 60, 190]] if mond \
		else [["kaelteeis", 95, 44], ["kohle", -100, 46], ["kupfererz", 200, 54], ["eis", -200, 24], ["manakristall", 50, 170]]
	for a in nah:
		_setze_ader(sx + int(a[1]) + rng.randi_range(-6, 6), int(a[2]) + rng.randi_range(0, 8), a[0], rng)
	var oben: Array = ["mondstaub", "eisenerz", "golderz", "mondstaub", "kupfererz"] if mond else ["kaelteeis", "kohle", "kupfererz", "kaelteeis", "eisenerz"]
	var i := 0
	var x := 60
	while x < game.world.W - 60:
		if absi(x - sx) > 260:
			_setze_ader(x, rng.randi_range(30, 80), oben[i % oben.size()], rng)
		if i % 2 == 0:
			_setze_ader(x + rng.randi_range(-20, 20), rng.randi_range(180, 270), "manakristall" if i % 4 == 0 else "golderz", rng)
		i += 1
		x += rng.randi_range(90, 130)
	game.world.mark_all_dirty()


func _setze_ader(x: int, tiefe: int, key: String, rng: RandomNumberGenerator) -> void:
	var w: Node2D = game.world
	var mat := Defs.mid(key)
	if mat <= 0 or x < 30 or x > w.W - 30:
		return
	var y := WorldGen.surface_at(x, game.map_version) + tiefe
	# sitzt die Ader in einer Höhle, rutscht sie in den Boden darunter
	for k in 60:
		if y >= w.H - 20:
			return
		if w.cells[y * w.W + x] >= 128 and w.cells[(y - 8) * w.W + x] >= 128:
			break
		y += 4
	if w.cells[y * w.W + x] < 128:
		return
	if Defs.level[w.cells[y * w.W + x] & 127] >= 2 and game.schichten():
		for i in WorldGen.GRENZEN.size():      # nicht in eine harte Grenze legen, sondern darunter
			if absi(y - WorldGen.grenze(i, x)) < WorldGen.GRENZ_HALB + 8:
				y = WorldGen.grenze(i, x) + WorldGen.GRENZ_HALB + 10
	for a in adern:
		if absi(a[0] - x) < ADER_HALB * 2 + 6 and absi(a[1] - y) < 60:
			return
	adern.append([x, y, key])
	var ersetzt := {}
	for m in ["erde", "stein", "sand", "sandstein", "schnee", "eis", "basalt", "mondstaub", "mondgestein"]:
		ersetzt[Defs.mid(m)] = true
	var c: PackedByteArray = w.cells
	WorldGen._blob(c, x, y, 7, mat, ersetzt, rng)
	w.cells = c


func bohrtiefe(type: String = "bohrer") -> int:
	return maxi(int(Defs.machines[type].get("depth", 96)), int(game.fx("bohrer_tiefe", 0.0)))


## Nur der Basaltbohrer zapft die tiefste Ader an, der Manaherd nur Manakristall, alle anderen die oberste.
## Ader, die ein Bohrer mit linker Kante x und Unterkante y anzapft, sonst -1
func ader_unter(x: int, y: int, w: int, type: String = "bohrer") -> int:
	if not neu():
		return -1
	var best := -1
	var tiefste: bool = Defs.machines[type].get("tiefste", false)
	var nur_mana: bool = str(Defs.machines[type].behavior) == "managlut"
	for i in adern.size():
		var a: Array = adern[i]
		if absf(x + w * 0.5 - a[0]) > ADER_HALB or a[1] < y or a[1] - y > bohrtiefe(type) or nur_mana and a[2] != "manakristall":
			continue
		if best < 0 or (a[1] > adern[best][1] if tiefste else a[1] < adern[best][1]):
			best = i
	return best


func ader_rate(type: String = "bohrer") -> float:
	return ADER_RATE * float(Defs.machines[type].get("mal_ader", 1.0)) * maxf(1.0, game.fx("mal_tempo_bohrer", 1.0))


## Bohrer auf einer Ader: liefert gleichmäßig und für immer. false = keine Ader, normal weitergraben.
func bohre(m: Dictionary, platz: int) -> bool:
	if not neu():
		return false
	if not m.has("ader") or int(m.ader) < 0 and int(m.timer) % 300 == 0:
		m.ader = ader_unter(m.x, m.y + m.h, m.w, m.type)
		game._machine_dirty[m.id] = true
	if int(m.ader) < 0 or int(m.ader) >= adern.size():
		return false
	m.leer = false
	if m.n >= platz:
		return true
	arbeitet(m)
	m.ak = float(m.get("ak", 0.0)) + ader_rate(m.type) / 3600.0
	while m.ak >= 1.0:
		m.ak -= 1.0
		var mat := Defs.mid(str(adern[m.ader][2]))
		m.buf[mat] = int(m.buf.get(mat, 0)) + 1
		m.n += 1
		gemacht(mat, 1)
	return true


# ---------------------------------------------------------------- Durchsatz (Host zählt, alle sehen das Ergebnis)

func raus(m: Dictionary) -> void:
	_cnt[m.id] = int(_cnt.get(m.id, 0)) + 1


func arbeitet(m: Dictionary) -> void:
	_busy[m.id] = int(_busy.get(m.id, 0)) + 1


func gemacht(mat: int, n: int) -> void:
	_plus[mat] = int(_plus.get(mat, 0)) + n
	if game.siegel.misst:
		game.siegel.konto(mat, n)


func verbraucht(mat: int, n: int) -> void:
	_minus[mat] = int(_minus.get(mat, 0)) + n
	if game.siegel.misst:
		game.siegel.konto(mat, -n)


func tick() -> void:
	_t += 1
	if _t % 60 == 0:
		_sekunde()
	if _t % MESSEN == 0:
		_auswerten()


func _auswerten() -> void:
	var f := 3600.0 / MESSEN
	var neue := {}
	for m in game.machines.list.values():
		if m.beh in ["wand", "tuer", "bett", "truhe", "ziel", "windrad", "wasserrad", "kessel", "rohr", "grube", "generator", "mast", "speicher", "sensor", "schalter", "stuetze", "managlut", "rakete", "heizung"]:
			continue
		if int(m.get("sg", 0)) > 0:
			neue[m.id] = raten.get(m.id, [0.0, -1.0])      # versiegelt: die gemessenen Werte gelten weiter
			continue
		var r := float(_cnt.get(m.id, 0)) * f
		var u := -1.0
		if m.beh in ["prozessor", "bohrer", "sieb", "faeller"]:
			u = clampf(float(_busy.get(m.id, 0)) / MESSEN, 0.0, 1.0)
		elif game.machines.carries(m):
			u = clampf(r / band_max(m), 0.0, 1.0)
		if raten.has(m.id):
			r = (r + float(raten[m.id][0])) * 0.5
			if u >= 0.0:
				u = (u + float(raten[m.id][1])) * 0.5
		neue[m.id] = [r, u]
	raten = neue
	var b := {}
	for k in _plus:
		b[k] = [_plus[k] * f, 0.0]
	for k in _minus:
		if not b.has(k):
			b[k] = [0.0, 0.0]
		b[k][1] = _minus[k] * f
	for k in bilanz:
		var alt: Array = bilanz[k]
		var n: Array = b.get(k, [0.0, 0.0])
		var mix := [(n[0] + alt[0]) * 0.5, (n[1] + alt[1]) * 0.5]
		if mix[0] + mix[1] >= 1.0:
			b[k] = mix
		else:
			b.erase(k)
	bilanz = b
	_cnt = {}
	_busy = {}
	_plus = {}
	_minus = {}
	for peer in game.ready_peers:
		game.rpc_id(peer, "rx_fabrik", raten, bilanz)


func band_max(m: Dictionary) -> float:
	return game.machines.band_speed(m) / game.machines.BAND_GAP * 3600.0


## Leistung einer Maschine als Text fürs Baumenü
func leistung(type: String) -> String:
	var d: Dictionary = Defs.machines[type]
	match str(d.behavior):
		"band", "aufzug":
			return "Schafft %d Teile pro Minute." % roundi(band_max({"type": type}))
		"bohrer":
			return ("Auf einer Ader %d pro Minute, ohne Ende." % roundi(ader_rate(type))) if neu() else ""
		"sieb":
			return "Siebt %d Teile pro Minute." % roundi(3600.0 / float(d.get("interval", 2)) * game.machines.work({"type": type}))
		"pumpe":
			var gh: Dictionary = game.machines.ghost
			var tx := "Pumpt %d Teile pro Minute." % roundi(game.rohre.PUMPE * 60.0)
			if gh.get("type", "") == type and gh.has("x"):
				var q: Vector2i = game.rohre.quelle(gh.x, gh.y + int(d.h), int(d.w))
				tx += " Hier ist nichts zu pumpen." if q.x < 0 else " Hier: %s%s" % [Defs.mat_name(game.world.get_mat(q.x, q.y)), ", wird nie leer" if game.rohre._gross(q) else ", wird irgendwann leer"]
			return tx
		"heizung":
			return "Wärmt %d Zellen weit." % int(game.sterne.WARM.heizung)
		"teleport":
			return "Schafft mit vollem Antrieb 3600 Teile pro Minute."
		"windrad", "wasserrad", "kessel", "managlut":
			var ghost: Dictionary = game.machines.ghost
			var s := "Antrieb bis %d, reicht %d Zellen weit." % [int(d.liefert), int(d.reichweite)]
			if ghost.get("type", "") == type and ghost.has("x"):
				var k: float = game.antrieb.leistung(type, ghost.x, ghost.y)
				s += (" Hier: %.1f" % k) if k > 0.0 else (" Hier ist kein Wasser." if type == "wasserrad" else " Keine Manakristall-Ader darunter." if type == "managlut" else " Hier ist kein freier Himmel.")
			return s
		"generator":
			return "Liefert bis %d Strom bei %d Antrieb." % [int(d.strom), int(d.kraft)]
		"speicher":
			return "Hält ein voll belastetes Netz mit %d Strom %d Sekunden am Laufen." % [12, int(game.strom.SPEICHER / 12.0)]
		"prozessor":
			var teile: Array = []
			for r in Defs.recipes:
				if r.machine != type or teile.size() >= 3:
					continue
				for k in r.out:
					teile.append("%d %s" % [roundi(3600.0 / float(r.time) * game.machines.work({"type": type}) * int(r.out[k])), Defs.mat_name(k)])
			return "Pro Minute bis zu " + " oder ".join(teile) + "."
	return ""


## Die eine Stelle, an der es gerade klemmt: [Text, Maschinen-ID]
func engpass() -> Array:
	for w in [1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14]:
		for m in game.machines.list.values():
			if int(m.get("warn", 0)) == w:
				return ["%s: %s" % [Defs.machines[m.type].name, game.machines.WARN_TEXT[w]], m.id]
	var best := {}
	var tief := 0.75
	for m in game.machines.list.values():
		if m.beh == "prozessor" and raten.has(m.id) and raten[m.id][0] > 0.0 and raten[m.id][1] < tief:
			tief = raten[m.id][1]
			best = m
	if not best.is_empty():
		return ["%s arbeitet nur zu %d %%: Es kommt zu wenig an." % [Defs.machines[best.type].name, roundi(tief * 100.0)], best.id]
	return []


# ---------------------------------------------------------------- Appetit

func appetit(t: int) -> Dictionary:
	if not neu() or t < 0 or t >= game.stufen():
		return {}
	return game.stufe_daten(t).get("appetit", {})


func halten() -> float:
	return float(game.stufe_daten(game.tier).get("halten", 60)) if game.tier < game.stufen() else 0.0


func geliefert(mat: int) -> void:
	_jetzt[mat] = int(_jetzt.get(mat, 0)) + 1
	_minus[mat] = int(_minus.get(mat, 0)) + 1


## Was die Mutterpotato gerade annimmt (Regelwerk 5): Lieferungen offener Quests, die laufende Forschung und ihren Appetit,
## sobald die Stufe in einer Quest dran ist. Nie mehr als nötig, damit nichts Wertvolles verschwindet.
func _hunger(dank: bool) -> Array:
	var l: Array = []
	if game.quests.stufe_dran:
		l.append(appetit(game.tier))
	if dank:
		l.append(appetit(game.tier - 1))
	return l


func wunschliste() -> Array:
	var out := {}
	for id in game.quests.wuensche:
		if int(game.delivered.get(id, 0)) < int(game.quests.wuensche[id]):
			out[id] = true
	if game.tech_active != "":
		var cost := Defs.tech_cost_ids(game.tech_active)
		for id in cost:
			if int(game.tech_prog.get(game.tech_active, {}).get(id, 0)) < int(cost[id]):
				out[id] = true
	for a in _hunger(game.machines.list.values().any(func(m): return m.beh == "ziel" and m.cfg.get("dank", false))):
		for k in a:
			out[Defs.mid(k)] = true
	return out.keys()


func will(m: Dictionary, mat: int) -> bool:
	if game.evo.regeln < 5 or Defs.quests.is_empty():
		return true
	if int(game.delivered.get(mat, 0)) < int(game.quests.wuensche.get(mat, 0)):
		return true
	if game.tech_active != "" and int(game.tech_prog.get(game.tech_active, {}).get(mat, 0)) < int(Defs.tech_cost_ids(game.tech_active).get(mat, 0)):
		return true
	var key: String = Defs.mat_key(mat)
	var soll := 0.0
	for a in _hunger(m.cfg.get("dank", false)):
		soll = maxf(soll, float(a.get(key, 0.0)))
	if soll > 0.0:
		# so viel, wie im Messfenster fehlt. Die älteste Sekunde fällt beim nächsten Messen heraus und zählt nicht mit
		var da := int(_jetzt.get(mat, 0))
		for i in range(1 if _ring.size() >= FENSTER else 0, _ring.size()):
			da += int(_ring[i].get(mat, 0))
		return da < ceili(soll * FENSTER / 60.0)
	if _t - int(_abgelehnt.get(mat, -9999)) > 3600:
		game._broadcast_toast("Die Mutterpotato braucht gerade kein %s. Behalte es, sie nimmt nur an, was Quest oder Forschung verlangen." % Defs.mat_name(mat))
		_abgelehnt[mat] = _t
	return false


func _gestillt(a: Dictionary) -> bool:
	for k in a:
		if float(zufluss.get(Defs.mid(k), 0.0)) < float(a[k]):
			return false
	return not a.is_empty()


func _sekunde() -> void:
	_ring.append(_jetzt)
	_jetzt = {}
	if _ring.size() > FENSTER:
		_ring.pop_front()
	zufluss = {}
	for s in _ring:
		for k in s:
			zufluss[k] = float(zufluss.get(k, 0.0)) + s[k] * 60.0 / FENSTER
	if not neu() or not game.sterne.daheim():
		return                # die Mutterpotato steht daheim und wartet
	var vorher := bonus
	bonus = _gestillt(appetit(game.tier - 1))
	if bonus and not vorher:
		game._broadcast_toast("Die Mutterpotato ist dankbar: Alle Maschinen laufen ein Viertel schneller.")
	var a := appetit(game.tier)
	if a.is_empty():
		satt = 0.0
	elif _gestillt(a):
		satt += 1.0
		if satt >= halten():
			satt = 0.0
			game.stufe_auf()
	else:
		satt = maxf(0.0, satt - 1.0)      # nie auf null: kurze Aussetzer kosten nur Zeit
	for peer in game.ready_peers:
		game.rpc_id(peer, "rx_appetit", zufluss, satt, bonus)


# ---------------------------------------------------------------- Speichern und Zeichnen

func stand() -> Dictionary:
	return {"adern": adern, "satt": satt}


func lade(d: Dictionary) -> void:
	adern = Array(d.get("adern", []))
	satt = float(d.get("satt", 0.0))
	raten = {}
	bilanz = {}
	_ring = []
	_jetzt = {}
	_abgelehnt = {}
	zufluss = {}
	bonus = false


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	if not neu() or game.local == null or not game.evo.arme():
		return
	var ghost: Dictionary = game.machines.ghost
	var gt := str(ghost.get("type", ""))
	var bohrt: bool = ghost.has("x") and Defs.machines.has(gt) and str(Defs.machines[gt].behavior) in ["bohrer", "managlut"]
	var ziel := ader_unter(ghost.x, ghost.y + int(Defs.machines[gt].h), int(Defs.machines[gt].w), gt) if bohrt else -1
	var t := Time.get_ticks_msec() / 1000.0
	var me: Vector2 = game.local.position
	for i in adern.size():
		var a: Array = adern[i]
		var c := Vector2(a[0], a[1]) * CELL
		if absf(c.x - me.x) > 900.0 or absf(c.y - me.y) > 600.0:
			continue
		var mat := Defs.mid(str(a[2]))
		if mat <= 0:
			continue
		var col: Color = Defs.colors[mat].lightened(0.25)
		var puls := 0.5 + 0.5 * sin(t * 2.0 + i)
		var alpha := 0.95 if i == ziel else (0.7 if bohrt else 0.3 + 0.12 * puls)
		for k in 16:
			var w0 := TAU * k / 16.0 + t * 0.15
			draw_line(c + Vector2(cos(w0) * ADER_HALB * CELL, sin(w0) * 15.0), c + Vector2(cos(w0 + 0.24) * ADER_HALB * CELL, sin(w0 + 0.24) * 15.0), Color(col, alpha), 1.6 if i == ziel else 1.0)
		draw_texture_rect(Icons.mat(mat), Rect2(c - Vector2(7, 7), Vector2(14, 14)), false, Color(1, 1, 1, minf(1.0, alpha + 0.2)))
		if i == ziel:
			var x: float = (ghost.x + int(Defs.machines[gt].w) * 0.5) * CELL
			draw_dashed_line(Vector2(x, (ghost.y + int(Defs.machines[gt].h)) * CELL), Vector2(x, c.y), Color(col, 0.9), 1.4, 4.0)
