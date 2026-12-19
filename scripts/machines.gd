extends Node2D
## Maschinen: Logik (nur Host) und Zeichnen (alle).
## Jede Maschine ist ein Dictionary – so lässt sie sich direkt speichern und übers Netz schicken.

const Raster := preload("res://scripts/raster.gd")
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
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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
		"faeller":
			return {"filter": ""}
		"lager":
			# was hineindarf und was seitlich herauskommt: "-" = nichts, "" = alles, sonst ein Material
			return {"in": "", "out": "-"}
		"sensor":
			return {"was": "", "ab": 500, "mehr": true, "kanal": 1}
		"schalter":
			return {"an": false, "kanal": 1}
		"teleport":
			return {"auf": true, "kanal": 1}
		"rampe":
			return {"auto": false}
		"fracht":
			return {"auf": not game.sterne.daheim(), "ort": "mond" if game.sterne.daheim() else "heimat"}
		"bahnhof":
			return {"auf": true, "filter": "", "name": ""}
		"bossraum":
			return {"boss": ""}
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
			if not world.bau_frei(yy * world.W + xx):
				return false
	if str(d.behavior) in ["rakete", "rampe"] and not game.sterne.daheim():
		return false
	if str(d.behavior) == "bossraum" and not game.bosse.platz_frei(x, y, w):
		return false
	if str(d.behavior) == "setzling":
		return game.antrieb.pflanzbar(x + w / 2, y + h)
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
	if d.get("filter", false):
		# Filterband: diese Stoffe fallen durch (durch = false: nur sie fahren weiter)
		m.cfg = {"stoffe": ["", "", ""], "durch": true}
	next_id += 1
	# loses Material im Weg weicht zur Seite
	var loses: PackedByteArray = world.raeume(m.x, m.y, m.w, m.h)
	add_existing(m)
	world.lege_ab(loses, zellen(m.x, m.y, m.w, m.h))
	return m


func zellen(x: int, y: int, w: int, h: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			out.append(yy * world.W + xx)
	return out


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
	m.erase("mv")          # Zähler aus einem alten Spielstand passt nicht zum neuen Takt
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
	if int(m.get("sg", 0)) > 0 and game.is_host:
		game.siegel.oeffne(int(m.sg))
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
			m.buf = s[1]; m.n = s[2]; m.out = s[3]; m.on = s[4]; m.prog = s[5]; m.fuel = s[6]; m.rec = s[7]; m.warn = s[8]
	queue_redraw()


func get_states() -> Array:
	var out: Array = []
	for m in list.values():
		if m.beh in ["band", "aufzug", "tuer", "bett", "werkbank", "truhe"]:
			continue
		out.append([m.id, m.buf, m.n, m.out, m.on, m.prog, m.fuel, m.rec, int(m.get("warn", 0))])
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


## Zellen je Tick. Forschung hebt alle Bänder auf einmal, darum steht das Tempo nicht in der Maschine.
func band_speed(m: Dictionary) -> float:
	return float(Defs.machines[m.type].get("speed", 0.25)) * game.fx("mal_band", 1.0)


func buffer(m: Dictionary, base: int) -> int:
	return int(int(Defs.machines[m.type].get("buffer", base)) * (game.fx("mal_puffer", 1.0) if m.beh != "sieb" else 1.0))


## Arbeitsschritte je Takt (Forschung), nach Maschinen-Key
func work(m: Dictionary) -> int:
	return maxi(1, roundi(game.fx("mal_tempo_" + str(m.type), 1.0)))


## Die Mutterpotato lässt in neuen Welten alle vor sich vorbei (eine Knolle ohne Füße käme sonst nicht über sie)
## Bänder sind für Spieler Plattformen: Nur wer von oben kommt, steht darauf (player.gd, _plattform)
func walk_through(id: int) -> bool:
	var m = list.get(id)
	return m != null and (m.beh in ["tuer", "band"] or m.type == "foerderkorb" or m.beh == "ziel" and game.evo.regeln >= 2)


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
	if int(m.get("sg", 0)) > 0:
		return game.siegel.nimm(m, mat)
	if not _absorb(m, mat, x, y):
		return false
	if game.siegel.misst:
		game.siegel.fluss(von, m.id, x, y, mat)
	return true


var von := 0          # wer gerade abgibt (0 = fällt frei), fürs Messen beim Versiegeln


func _absorb(m: Dictionary, mat: int, x: int, y: int) -> bool:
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
			if m.n >= buffer(m, 200):
				return false
		"sieb":
			# Rüttelsieb nimmt nur von oben (oberste Zeile), von der Seite prallt alles ab
			if y >= 0 and y > m.y:
				return false
			if m.n >= buffer(m, 100):
				return false
		"verteiler", "werfer":
			if m.n >= buffer(m, 100):
				return false
		"lager":
			if not lager_nimmt(m, mat) or m.n >= buffer(m, 3000):
				return false
		"prozessor":
			if not Defs.accepts.get(m.type, {}).has(mat) or not _passt_rezept(m, mat):
				return false
			if d.has("fuel") and mat == Defs.mid(str(d.fuel)) and _fuel_free(m):
				return true        # gemischte Bänder laufen weiter, die Kohle verglüht
			if int(m.buf.get(mat, 0)) >= 40:
				return false
		"kessel":
			if not game.rohre.kessel_nimmt(m, mat):
				return false
		"grube":
			m.mv = world.tick
			return true
		"teleport":
			if not m.cfg.get("auf", true) or m.n >= game.mana.PUFFER:
				return false
		"rampe":
			if not game.mana.rampe_nimmt(m, mat):
				return false
		"rakete":
			if not game.sterne.rakete_nimmt(m, mat):
				return false
		"bossraum":
			if not game.bosse.nimmt(m, mat):
				return false
		"fracht":
			if not m.cfg.get("auf", true) or m.n >= game.sterne.PUFFER:
				return false
		"bahnhof":
			if not m.cfg.get("auf", true) or m.n >= game.zug.LAGER or not game.zug.nimmt(m, mat):
				return false
		"faeller":
			# Asche düngt: zehn Stück je Baum
			if mat != Defs.mid("asche") or m.fuel >= 100:
				return false
			m.fuel += 1
			game.fabrik.verbraucht(mat, 1)
			return true
		"ziel":
			# gezählt wird nur, was sie gerade braucht. In den Vorrat kommt alles, und was nicht mehr passt, ist weg:
			# So stockt kein Band.
			if game.fabrik.will(m, mat):
				game.deliver(mat)
				game.fabrik.geliefert(mat)
			if m.n >= buffer(m, 10000):
				game.fabrik.vernichtet()
				return true
			game.fabrik.fuellung(int(m.n) + 1, buffer(m, 10000))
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
	m.mv = world.tick
	# oben liegendes Material darf wieder nachrutschen
	world.wake(m.x, m.y - 1)
	world.wake(m.x + m.w - 1, m.y - 1)


func _first(dict: Dictionary) -> int:
	for k in dict:
		if int(dict[k]) > 0:
			return k
	return -1


func tick_all() -> void:
	var sg: Node2D = game.siegel
	for m in list.values():
		if int(m.get("sg", 0)) > 0:
			if m.beh == "aufzug" and world.tick % 2 == 0:
				_scoop(m)
			continue
		if int(m.cfg.get("sig", 0)) != 0 and not game.strom.darf(m):
			m.warn = 0
			continue
		sg.wer = m.id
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
			"lager":
				_tick_lager(m)
			"faeller":
				game.antrieb.tick_faeller(m)
			"kessel":
				game.rohre.tick_kessel(m)
			"bossraum":
				game.bosse.tick_raum(m)
		if game.fabrik.bonus and world.tick % 4 == 0:
			_schritt(m)
		if game.antrieb.extra(m):
			_schritt(m)
		if world.tick % 30 == 0:
			_check_warn(m)
	sg.wer = 0


## Ein zusätzlicher Arbeitsschritt (Dank der Mutterpotato, Antrieb)
func _schritt(m: Dictionary) -> void:
	match m.beh:
		"sieb":
			_tick_sieb(m)
		"prozessor":
			_tick_prozessor(m)
		"bohrer":
			_tick_bohrer(m)
		"faeller":
			game.antrieb.tick_faeller(m)


## Gewähltes Rezept einer Maschine (Material-ID des Ergebnisses, 0 = automatisch)
func rezept(m: Dictionary) -> int:
	return maxi(0, Defs.mid(str(m.cfg.get("rezept", ""))))


## Nimmt die Maschine bei ihrem gewählten Rezept dieses Material an?
func _passt_rezept(m: Dictionary, mat: int) -> bool:
	var rz := rezept(m)
	if rz == 0 or mat == Defs.mid(str(Defs.machines[m.type].get("fuel", ""))):
		return true
	for r in Defs.recipes:
		if r.machine == m.type and r.out.has(rz) and r.in.has(mat):
			return true
	return false


## Lagertruhe: Darf das Material durch den Eingang? (Von Hand einlagern geht immer.)
func lager_nimmt(m: Dictionary, mat: int) -> bool:
	var f := str(m.cfg.get("in", ""))
	return f == "" or f != "-" and Defs.mid(f) == mat


## Lagertruhe: gibt auf Wunsch seitlich aus
func _tick_lager(m: Dictionary) -> void:
	var what := str(m.cfg.get("out", "-"))
	if what == "-" or m.n <= 0 or world.tick % 2 != 0:
		return
	var mat := _first(m.buf) if what == "" else Defs.mid(what)
	if int(m.buf.get(mat, 0)) > 0 and world.try_output(m.x + m.w if m.dir > 0 else m.x - 1, m.y + m.h - 2, mat, m.id):
		_take(m, mat)
		game.fabrik.raus(m)


# ---------------------------------------------------------------- Warnzeichen

const WARN_TEXT := ["", "Kohle fehlt", "Verstopft – die Ausgabe ist blockiert", "Bohrloch leer – hier gibt es nichts mehr", "Voll", "Keine Flüssigkeit darunter", "Wasser fehlt", "Antrieb fehlt: Dampfkessel, Rad oder Strommast in die Nähe bauen", "Zu wenig Strom: mehr Generatoren oder Antrieb bauen", "Kein Bahnhof nimmt die Ladung: Stützen, Filter und Platz prüfen", "Keine Manakristall-Ader darunter", "Kein freier Himmel über der Rampe", "Kein Empfänger in dieser Farbe", "Eingefroren: Das ganze Netz muss in der Nähe von Ofen, Kessel, Manaherd oder Heizung liegen", "Die Strecke ist voll: Am Ziel holt niemand ab"]


## Dasselbe in zwei, drei Wörtern für die Schilder an den Maschinen
const WARN_KURZ := ["", "Kohle fehlt", "Ausgang verstopft", "Loch leer", "Voll", "Nichts zu pumpen", "Wasser fehlt", "Antrieb fehlt", "Zu wenig Strom", "Kein Ziel", "Keine Ader", "Kein Himmel", "Kein Empfänger", "Eingefroren", "Strecke voll"]


## Was fehlt der Maschine? 0 = nichts, sonst Nummer in WARN_TEXT
func _trouble(m: Dictionary) -> int:
	var stuck: bool = world.tick - int(m.get("mv", 0)) > 110
	match m.beh:
		"prozessor":
			if m.on >= 40:
				return 2
			if Defs.machines[m.type].get("braucht", false) and float(m.get("kraft", 0.0)) <= 0.0 and (m.prog > 0 or _has_recipe(m)):
				return 7
			var fuel := Defs.mid(str(Defs.machines[m.type].get("fuel", "")))
			if fuel >= 0 and m.prog <= 0 and m.fuel <= 0 and m.n > 0 and int(m.buf.get(fuel, 0)) <= 0 and not _fuel_free(m) and _has_recipe(m):
				return 1
		"kessel":
			return game.rohre.kessel_warn(m)
		"pumpe", "rohr":
			if m.get("kalt", false) and world.frost:
				return 13
			if m.get("leer", false):
				return 5
		"heizung":
			return 7 if float(m.get("kraft", 0.0)) <= 0.0 else 0
		"fracht":
			return game.sterne.fracht_warn(m)
		"generator":
			if float(m.get("kraft", 0.0)) <= 0.0:
				return 7
			if m.get("knapp", false):
				return 8
		"managlut":
			if float(m.get("kraft", 0.0)) <= 0.0:
				return 10
		"rampe", "rakete":
			if m.get("zu", false):
				return 11
		"teleport":
			if m.cfg.get("auf", true) and m.n > 0:
				if m.get("kein_ziel", false):
					return 12
				if float(m.get("kraft", 0.0)) <= 0.0:
					return 7
		"bahnhof":
			if m.get("kein_ziel", false) and m.on > 0:
				return 9
		"faeller":
			if m.n > 500 and stuck:
				return 2
		"bohrer":
			if m.n >= buffer(m, 60) and stuck:
				return 2
			if m.get("leer", false) and m.n <= 0:
				return 3
		"trichter":
			if m.n >= buffer(m, 200) and stuck:
				return 2
		"verteiler", "werfer":
			if m.n >= buffer(m, 100) and stuck:
				return 2
		"sieb":
			if _count(m.out) >= 12 and stuck:
				return 2
		"lager":
			if m.n >= buffer(m, 3000):
				return 4
		"bossraum":
			if m.on >= game.bosse.VOLL and stuck:
				return 2
	return 0


func _has_recipe(m: Dictionary) -> bool:
	var rz := rezept(m)
	for r in Defs.recipes:
		if r.machine != m.type or rz > 0 and not r.out.has(rz):
			continue
		var ok := true
		for k in r.in:
			ok = ok and int(m.buf.get(k, 0)) >= int(r.in[k])
		if ok:
			return true
	return false


## Erst melden, wenn es zwei Sekunden anhält – kurze Staus sind normal
func _check_warn(m: Dictionary) -> void:
	var w := _trouble(m)
	m.wc = int(m.get("wc", 0)) + 1 if w != 0 else 0
	m.warn = w if m.wc >= 4 else 0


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


var _over := 0.0         # Überschuss des gerade übergebenen Teils (Zellen)


func _band_put(m: Dictionary, mat: int, p: float) -> bool:
	var ip: PackedFloat32Array = m.ip
	var im: PackedByteArray = m.im
	if _over > 0.0 and p <= 0.51:
		# von Band zu Band: so weit hineinschieben, wie das Teil in diesem Tick noch käme.
		# Sonst ginge nur ein Teil je Tick durch, egal wie schnell die Bänder sind.
		p += _over
		if not ip.is_empty():
			p = minf(p, ip[ip.size() - 1] - BAND_GAP)
			if p < 0.49:
				return false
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


## Fällt dieses Material durch die Klappe des Filterbands? Ohne gewählten Stoff bleibt alles auf dem Band.
func faellt(m: Dictionary, mat: int) -> bool:
	var key := Defs.mat_key(mat)
	var leer := true
	for k in m.cfg.stoffe:
		if str(k) == "":
			continue
		leer = false
		if str(k) == key:
			return bool(m.cfg.durch)
	return not leer and not bool(m.cfg.durch)


## Durch die Klappe: in die Maschine darunter oder ins Freie
func _durch(m: Dictionary, mat: int, p: float) -> bool:
	var x := int(floor(band_item_x(m, p)))
	for xx in [x, x - 1, x + 1]:
		if xx >= m.x and xx < m.x + m.w and world.try_output(xx, m.y + m.h, mat, m.id):
			return true
	return false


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
	var filter: bool = m.cfg.has("stoffe")
	var klappe: float = m.w * 0.5
	while i < ip.size():
		var np := minf(ip[i] + sp, limit)
		if filter and np >= klappe - 0.001 and faellt(m, im[i]):
			# wer erst hinter der Klappe aufs Band kam, fällt an Ort und Stelle
			np = minf(maxf(ip[i], klappe), limit)
			moved = true
			if _durch(m, im[i], np):
				game.fabrik.raus(m)
				ip.remove_at(i)
				im.remove_at(i)
			else:
				ip[i] = np
				limit = np - BAND_GAP
				i += 1
			continue
		if i == 0 and np >= L - 0.001:
			_over = clampf(ip[0] + sp - L, 0.0, sp)
			var gone := _band_hand_off(m, im[0])
			_over = 0.0
			if not gone:
				ip[0] = np
				limit = np - BAND_GAP
				i += 1
				continue
			game.fabrik.raus(m)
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
	if m.type == "foerderkorb":
		# steht genau darüber der nächste Schacht, fährt alles darin weiter
		var o: int = world.owner_map[(m.y - 1) * world.W + m.x + m.w / 2] if m.y > 1 else 0
		if o != 0 and list.has(o) and list[o].type == "foerderkorb":
			return _band_put(list[o], mat, 0.5)
	if m.beh == "aufzug":
		var ax: int = m.x + m.w if m.dir > 0 else m.x - 1
		for yy in [m.y, m.y + 1, m.y + 2]:
			if world.inside(ax, yy) and world.owner_map[yy * world.W + ax] != 0 and world.cells[yy * world.W + ax] == Defs.MACH:
				return _weiter(m, world.owner_map[yy * world.W + ax], mat, ax, yy)
		return world.try_output(ax, m.y, mat, m.id)
	var ex: int = m.x + m.w if m.dir > 0 else m.x - 1
	for yy in [m.y - 1, m.y, m.y + 1]:
		if not world.inside(ex, yy):
			continue
		var o: int = world.owner_map[yy * world.W + ex]
		if o != 0 and o != m.id and world.cells[yy * world.W + ex] == Defs.MACH:
			return _weiter(m, o, mat, ex, yy)
	return world.try_output(ex, m.y - 1, mat, m.id) or world.try_output(ex, m.y, mat, m.id)


func _weiter(m: Dictionary, o: int, mat: int, x: int, y: int) -> bool:
	von = m.id
	var ok := absorb_id(o, mat, x, y)
	von = 0
	return ok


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
			if game.siegel.nimm(m, c) if int(m.get("sg", 0)) > 0 else _band_put(m, c, 0.5):
				world.cells[i] = 0
				world._touch(i)
				if game.siegel.misst and int(m.get("sg", 0)) == 0:
					game.siegel.fluss(0, m.id, side, yy, c)
			return


## Clients bewegen Bandinhalte selbst weiter (nur Anzeige, der Host bleibt maßgeblich)
func tick_bands_visual() -> void:
	for m in list.values():
		if not carries(m) or m.ip.is_empty() or int(m.get("sg", 0)) > 0 or not game.strom.darf(m):
			continue
		var ip: PackedFloat32Array = m.ip
		var limit := float(length(m)) - 0.5
		var sp := band_speed(m)
		var filter: bool = m.cfg.has("stoffe")
		for i in ip.size():
			var ziel := minf(limit, m.w * 0.5) if filter and ip[i] <= m.w * 0.5 and faellt(m, m.im[i]) else limit
			ip[i] = maxf(ip[i], minf(ip[i] + sp, ziel))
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
		want = clampi(want, Raster.B, maxlen)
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
	if beh == "rohr":
		var hoch := absi(y1 - y0) > absi(x1 - x0)
		var step := (1 if y1 > y0 else -1) if hoch else (1 if x1 >= x0 else -1)
		var want := mini((absi(y1 - y0) if hoch else absi(x1 - x0)) + 1, maxlen)
		if want < 2:
			want = int(d.get("w", 12))
		want = maxi(want, Raster.B)
		var los := 0
		# in einem Rohr oder einer Maschine angesetzt: an ihrem Rand beginnen
		while los < 14 and at_cell(x0 + (0 if hoch else los * step), y0 + (los * step if hoch else 0)).size() > 0:
			los += 1
		var n := 0
		for k in range(los, maxi(want, los + 2)):
			if not (_free_row(x0, y0 + k * step, th) if hoch else _free_col(x0 + k * step, y0, th)):
				break
			n += 1
		plan.len = n
		plan.w = th if hoch else n
		plan.h = n if hoch else th
		plan.x = x0 if hoch else (x0 + los if step > 0 else x0 - los - n + 1)
		plan.y = y0 if not hoch else (y0 + los if step > 0 else y0 - los - n + 1)
		plan.ok = n >= 2
		if not plan.ok:
			plan.why = "Kein Platz"
		return plan
	# Mauer und Erde: ganze Blöcke im Raster
	var a: Vector2i = Raster.block(Vector2i(x0, y0))
	var b: Vector2i = Raster.block(Vector2i(x1, y1))
	var vertical := absi(b.y - a.y) > absi(b.x - a.x)
	var schritt := Vector2i(0, signi(b.y - a.y)) if vertical else Vector2i(signi(b.x - a.x), 0)
	var zahl := mini((absi(b.y - a.y) if vertical else absi(b.x - a.x)) / Raster.B + 1, maxlen / Raster.B)
	var cells: Array = []
	var im_weg := false
	for k in zahl:
		var o := a + schritt * Raster.B * k
		if _jemand_in(Rect2(o, Vector2(Raster.B, Raster.B))):
			im_weg = true          # niemanden einmauern
			continue
		for yy in range(o.y, o.y + Raster.B):
			for xx in range(o.x, o.x + Raster.B):
				if xx < 2 or yy < 1 or xx >= world.W - 2 or yy >= world.H - 2:
					continue
				if world.bau_frei(yy * world.W + xx) or world.is_liquid(xx, yy):
					cells.append(Vector2i(xx, yy))
	var letzter := a + schritt * Raster.B * (zahl - 1)
	plan.cells = cells
	plan.len = cells.size()
	plan.vertical = vertical
	plan.x = mini(a.x, letzter.x)
	plan.y = mini(a.y, letzter.y)
	plan.w = absi(letzter.x - a.x) + Raster.B
	plan.h = absi(letzter.y - a.y) + Raster.B
	plan.ok = cells.size() > 0
	if not plan.ok:
		plan.why = "Da steht jemand" if im_weg else "Alles schon belegt"
	return plan


func _jemand_in(r: Rect2) -> bool:
	for p in game.players.values():
		var c: Vector2 = p.position / CELL
		if r.intersects(Rect2(c.x - 1.9, c.y - 7.4, 3.8, 7.3)):
			return true
	return false


func _free_col(x: int, y: int, h: int) -> bool:
	if x < 2 or y < 1 or x >= world.W - 2 or y + h >= world.H - 2:
		return false
	for yy in range(y, y + h):
		if not world.bau_frei(yy * world.W + x):
			return false
	return true


func _free_row(x: int, y: int, w: int) -> bool:
	if x < 2 or y < 1 or x + w >= world.W - 2 or y >= world.H - 2:
		return false
	for xx in range(x, x + w):
		if not world.bau_frei(y * world.W + xx):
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
	var k_work := work(m)
	m.timer += 1
	# erst ausgeben, was schon gesiebt ist
	if not m.out.is_empty():
		for k in 2 * k_work:
			var o := _first(m.out)
			if o >= 0 and world.try_output(m.x + 2 + randi() % maxi(1, m.w - 4), m.y + m.h, o, m.id):
				_dec(m.out, o)
				game.fabrik.raus(m)
	if m.n <= 0:
		m.prog = maxi(0, m.prog - 1)
		return
	m.prog = 20
	if _count(m.out) < 12:
		game.fabrik.arbeitet(m)
	if m.timer < int(d.get("interval", 2)):
		return
	m.timer = 0
	for k in k_work:
		if _count(m.out) < 12:
			_sieve_one(m, d)


func _sieve_one(m: Dictionary, d: Dictionary) -> void:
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
	game.fabrik.verbraucht(mat, 1)
	var r := randf()
	for k in finds:
		r -= float(finds[k]) * game.fx("mal_siebfunde", 1.0)
		if r < 0.0:
			var id := Defs.mid(k)
			if id > 0:
				m.out[id] = int(m.out.get(id, 0)) + 1
				game.fabrik.gemacht(id, 1)
			return
	var side: Dictionary = d.get("side", {}).get(key, {})
	for k in side:
		if randf() < float(side[k]):
			# ist die Seite zu, zerbröselt der Rest – das Sieb bleibt nie stehen
			if world.try_output(m.x + m.w if m.dir > 0 else m.x - 1, m.y + 1, Defs.mid(k), m.id):
				game.fabrik.gemacht(Defs.mid(k), 1)
				game.fabrik.raus(m)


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
		game.fabrik.raus(m)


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
				game.fabrik.raus(m)
				return


func werfer_muzzle(m: Dictionary) -> Array:
	var a := deg_to_rad(float(m.cfg.get("angle", 45)))
	var dir := Vector2(cos(a), -sin(a))
	var c := Vector2(m.x + m.w * 0.5, m.y + m.h * 0.5)
	var pos := c + dir * (maxf(m.w, m.h) * 0.5 + 1.5)
	var speed := float(m.cfg.get("power", 8)) * 0.35
	return [pos, dir * speed]


func _tick_werfer(m: Dictionary) -> void:
	if game.antrieb.bewacht(m):
		return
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
	game.fabrik.raus(m)


func _tick_prozessor(m: Dictionary) -> void:
	var d: Dictionary = Defs.machines[m.type]
	# Ausgabe
	m.timer += 1
	if m.on > 0 and (m.timer % 2 == 0 or work(m) > 2):
		var mat := _first(m.out)
		if mat >= 0 and world.try_output(m.x + m.w / 2, m.y + m.h, mat, m.id):
			var c: int = int(m.out[mat]) - 1
			if c <= 0:
				m.out.erase(mat)
			else:
				m.out[mat] = c
			m.on -= 1
			game.fabrik.raus(m)
	if d.get("braucht", false):
		# läuft nur mit Antrieb, und so schnell, wie er reicht
		m.kb = float(m.get("kb", 0.0)) + float(m.get("kraft", 0.0))
		if m.kb < 1.0:
			return
		m.kb -= 1.0
	if m.prog > 0:
		game.fabrik.arbeitet(m)
		m.prog = maxi(0, m.prog - work(m))
		if m.prog == 0 and m.rec >= 0 and m.rec < Defs.recipes.size():
			var r: Dictionary = Defs.recipes[m.rec]
			for k in r.out:
				m.out[k] = int(m.out.get(k, 0)) + int(r.out[k])
				m.on += int(r.out[k])
				game.fabrik.gemacht(k, int(r.out[k]))
			m.rec = -1
		return
	if m.on >= 40:
		return
	var fuel_id := Defs.mid(str(d.get("fuel", "")))
	var rz := rezept(m)
	for ri in Defs.recipes.size():
		var r: Dictionary = Defs.recipes[ri]
		if r.machine != m.type or rz > 0 and not r.out.has(rz):
			continue
		var ok := true
		for k in r.in:
			if int(m.buf.get(k, 0)) < int(r.in[k]):
				ok = false
				break
		if not ok:
			continue
		if fuel_id >= 0 and not _fuel_free(m):
			if m.fuel <= 0:
				if int(m.buf.get(fuel_id, 0)) <= 0:
					return
				_take(m, fuel_id)
				game.fabrik.verbraucht(fuel_id, 1)
				m.fuel += int(d.get("fuel_ops", 6))
			m.fuel -= 1
		for k in r.in:
			for n in int(r.in[k]):
				_take(m, k)
			game.fabrik.verbraucht(k, int(r.in[k]))
		m.rec = ri
		m.prog = int(r.time)
		return


func _fuel_free(m: Dictionary) -> bool:
	return game.fx("frei_" + str(m.type), 0.0) > 0.0


func _tick_bohrer(m: Dictionary) -> void:
	m.timer += 1
	# Ausgabe zur Seite
	if m.n > 0 and (m.timer % 2 == 0 or work(m) > 2):
		var mat := _first(m.buf)
		var ox: int = m.x + m.w if m.dir > 0 else m.x - 1
		if mat >= 0 and world.try_output(ox, m.y + m.h - 1, mat, m.id):
			_take(m, mat)
			game.fabrik.raus(m)
	if game.fabrik.bohre(m, buffer(m, 60)):
		return
	if m.timer % 5 != 0:
		return
	for k in work(m):
		if m.n < buffer(m, 60):
			game.fabrik.arbeitet(m)
			_drill_one(m)


func _drill_one(m: Dictionary) -> void:
	var d: Dictionary = Defs.machines[m.type]
	var depth := maxi(int(d.get("depth", 96)), int(game.fx("bohrer_tiefe", 0.0)))
	var lvl := maxi(int(d.get("level", 1)), int(game.fx("bohrer_level", 0.0)))
	var W: int = world.W
	m.leer = true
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
			var got: int = world.take(m.x + dx, y, lvl)
			if got == -2:
				continue
			if got >= 0:
				m.buf[got] = int(m.buf.get(got, 0)) + 1
				m.n += 1
				game.fabrik.gemacht(got, 1)
			m.leer = false
			return


# ---------------------------------------------------------------- Zeichnen

func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for m in list.values():
		_draw_machine(m, t)
	for m in list.values():
		if int(m.get("warn", 0)) > 0:
			_draw_warn(m, t)
		if m.beh == "ziel":
			_draw_vorrat(m)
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
	if _draw_art(m, r, t):
		return
	match m.beh:
		"band":
			draw_rect(r, Color("#2b2636"))
			var look: Array = Icons.BAND_COLORS[clampi(game.band_level(), 0, Icons.BAND_COLORS.size() - 1)]
			draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), look[0])
			var sp := band_speed(m) * 60.0 * CELL
			var off := fmod(t * sp * m.dir, 8.0)
			var x := r.position.x + posmod(int(off), 8)
			while x < r.end.x - 2:
				draw_line(Vector2(x, r.position.y + 1.5), Vector2(x + m.dir * 2, r.position.y + 2.5), look[1], 1.0)
				draw_line(Vector2(x + m.dir * 2, r.position.y + 2.5), Vector2(x, r.position.y + 3.5), look[1], 1.0)
				x += 8
			draw_circle(Vector2(r.position.x + 2, r.get_center().y), 1.5, look[2])
			draw_circle(Vector2(r.end.x - 2, r.get_center().y), 1.5, look[2])
			var ip: PackedFloat32Array = m.ip
			var im: PackedByteArray = m.im
			for i in ip.size():
				var ix := band_item_x(m, ip[i])
				draw_rect(Rect2((ix - 0.5) * CELL, (m.y - 1) * CELL, CELL, CELL), Defs.colors[im[i]])
			_draw_wave(r)
		"aufzug":
			var look: Array = Icons.BAND_COLORS[clampi(game.band_level(), 0, Icons.BAND_COLORS.size() - 1)]
			draw_rect(r, Color("#241f2e"))
			draw_rect(Rect2(r.position, Vector2(1, r.size.y)), look[0])
			draw_rect(Rect2(r.end.x - 1, r.position.y, 1, r.size.y), look[0])
			var aoff := fmod(t * band_speed(m) * 60.0 * CELL, 8.0)
			var yy := r.end.y - aoff
			while yy > r.position.y + 1:
				draw_rect(Rect2(r.position.x + 1, yy - 1, r.size.x - 2, 1), Color(look[1], 0.75))
				yy -= 8
			var aip: PackedFloat32Array = m.ip
			for i in aip.size():
				draw_rect(Rect2((m.x + 0.5 + (i % 2)) * CELL, (m.y + m.h - aip[i] - 0.5) * CELL, CELL, CELL), Defs.colors[m.im[i]])
			_draw_wave(r)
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
		"werkbank":
			draw_rect(Rect2(r.position, Vector2(r.size.x, 3)), Color("#a96f42"))
			draw_rect(Rect2(r.position.x + 1, r.position.y + 3, 3, r.size.y - 3), Color("#6e4522"))
			draw_rect(Rect2(r.end.x - 4, r.position.y + 3, 3, r.size.y - 3), Color("#6e4522"))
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
			_fill_bar(m, r, buffer(m, 200))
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
			_draw_catapult(m, r, t)
			_fill_bar(m, r, buffer(m, 100))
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
			_fill_bar(m, r, buffer(m, 60))
		"lager":
			_draw_lager(m, r)
		"ziel":
			_draw_mutterknolle(r, t)
		_:
			draw_rect(r, Color("#555"))


# ---------------------------------------------------------------- gerenderte Maschinen (grafik/bau_*)

const RAND := 4.0   # Luft rund um jedes Maschinenbild (Spielpixel)


## Förderkorb: Schacht aus Balken und Schienen, darin laufende Seile und die Fracht
func _zeichne_korb(m: Dictionary, r: Rect2, t: float) -> bool:
	var schacht := _art("foerderkorb_schacht")
	var kopf := _art("foerderkorb")
	if schacht == null or kopf == null:
		return false
	var y := r.end.y
	while y > r.position.y + 0.01:
		var h := minf(16.0, y - r.position.y)
		draw_texture_rect_region(schacht, Rect2(r.position.x, y - h, r.size.x, h), Rect2(0, schacht.get_height() * (1.0 - h / 16.0), schacht.get_width(), schacht.get_height() * h / 16.0))
		y -= 16.0
	var off := fmod(t * 60.0, 12.0)
	var yy := r.end.y - off
	while yy > r.position.y:
		for x in [0.3, 0.7]:
			draw_rect(Rect2(r.position.x + r.size.x * x - 0.5, yy - 1.5, 1.0, 1.5), Color("#f0d090", 0.7))
		yy -= 12.0
	var ip: PackedFloat32Array = m.ip
	for i in ip.size():
		_item(Vector2((m.x + 2.5 + (i % 3) * 1.6) * CELL, (m.y + m.h - ip[i]) * CELL), m.im[i])
	draw_texture_rect(kopf, Rect2(r.position.x - 2.0, r.position.y - 4.0, r.size.x + 4.0, 12.0), false)
	_chute(r.end.x if m.dir > 0 else r.position.x, r.position.y + 2.0, m.dir)
	return true


func _art(name: String) -> Texture2D:
	return Icons.art("bau_" + name)


## Bild über die Maschine legen (mit Rand), auf Wunsch waagrecht gespiegelt
func _spr(tex: Texture2D, r: Rect2, flip: bool = false, mod: Color = Color.WHITE, off: Vector2 = Vector2.ZERO) -> void:
	var q := r.grow(RAND)
	q.position += off
	if flip:
		draw_set_transform(Vector2(q.get_center().x * 2.0, 0), 0.0, Vector2(-1, 1))
	draw_texture_rect(tex, q, false, mod)
	if flip:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Teil mit eigenem Drehpunkt: box = Ausschnitt (x0, z0, x1, z1) in Einheiten um den Drehpunkt
func _part(tex: Texture2D, at: Vector2, box: Rect2, rot: float = 0.0, sc: Vector2 = Vector2.ONE, mod: Color = Color.WHITE) -> void:
	draw_set_transform(at, rot, sc)
	draw_texture_rect(tex, Rect2(box.position.x, -box.end.y, box.size.x, box.size.y), false, mod)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Kleiner Pfeil: auf = hinauf in den Wagen, sonst herunter
func _pfeil(p: Vector2, auf: float) -> PackedVector2Array:
	return PackedVector2Array([p + Vector2(-2.6, 1.6 * auf), p + Vector2(0, -2.2 * auf), p + Vector2(2.6, 1.6 * auf)])


## Dampfwölkchen über einem Schlot
func _dampf(p: Vector2, t: float, id: int) -> void:
	for k in 4:
		var f := fmod(t * 0.5 + k * 0.25 + id * 0.13, 1.0)
		draw_circle(p + Vector2(sin(f * 5.0 + k) * 2.0 + f * 5.0, -f * 18.0), 1.5 + f * 3.5, Color(1, 1, 1, 0.45 * (1.0 - f)))


## Rohr mit Sichtfenster: Farbe und Füllstand zeigen, was darin fließt
func _draw_rohr(m: Dictionary, r: Rect2) -> void:
	var hoch: bool = m.h > m.w
	var quer := Vector2(1, 0) if hoch else Vector2(0, 1)
	var lang := Vector2(0, 1) if hoch else Vector2(1, 0)
	var l: float = r.size.dot(lang)
	draw_rect(r, Color("#7a3f34"))
	draw_rect(Rect2(r.position + quer * 0.5, r.size - quer), Color("#d9785c"))
	draw_rect(Rect2(r.position + quer * 0.8, lang * l + quer * 0.7), Color("#ffb79c"))
	var mat := int(m.rec)
	draw_rect(Rect2(r.position + quer * 1.6 + lang, lang * maxf(0.0, l - 2.0) + quer * 1.2), Color("#3a2340"))
	if mat > 0 and mat < Defs.materials.size() and m.prog > 0:
		draw_rect(Rect2(r.position + quer * 1.6 + lang, lang * maxf(0.0, l - 2.0) + quer * 1.2), Color(Defs.colors[mat].lightened(0.15), 0.35 + 0.65 * minf(1.0, m.prog / 60.0)))
	var k := 0.0
	while k < l:
		draw_rect(Rect2(r.position + lang * k - quer * 0.4, lang * 1.4 + quer * (r.size.dot(quer) + 0.8)), Color("#ffc84a"))
		k += 16.0
	draw_rect(Rect2(r.position + lang * (l - 1.4) - quer * 0.4, lang * 1.4 + quer * (r.size.dot(quer) + 0.8)), Color("#ffc84a"))


## Drehwinkel eines Rads; steht still, wenn es keinen Antrieb liefert
func _dreh(m: Dictionary, t: float, tempo: float) -> float:
	return fmod(t * tempo, TAU) + int(m.id) if float(m.get("kraft", 0.0)) > 0.0 else 0.4


## Ausgabe-Rutsche an der Seite
func _chute(x: float, y: float, dir: int) -> void:
	var tex := _art("rutsche")
	if tex:
		_part(tex, Vector2(x, y), Rect2(-1, -2, 6, 6), 0.0, Vector2(dir, 1))


## Lagertruhe: Pfeile zeigen, wo Material hineinkommt – oben und seitlich, außer auf der Ausgabeseite
func _draw_eingang(m: Dictionary, r: Rect2) -> void:
	var f := str(m.cfg.get("in", ""))
	if f == "-":
		return
	var col: Color = Color("#7fe8c8") if f == "" else Defs.colors[Defs.mid(f)].lightened(0.25) if Defs.mid(f) >= 0 else Color("#ff8a7a")
	var stellen := [[Vector2(r.get_center().x, r.position.y + 2.6), Vector2(0, 1)]]
	for seite in [-1, 1]:
		if str(m.cfg.get("out", "-")) == "-" or seite != m.dir:
			stellen.append([Vector2(r.end.x - 2.6 if seite > 0 else r.position.x + 2.6, r.get_center().y), Vector2(-seite, 0)])
	for s in stellen:
		var v: Vector2 = s[1]
		var q := Vector2(-v.y, v.x)
		for k in [[1.5, Color("#1d1a24")], [1.0, col]]:
			var g: float = k[0]
			draw_colored_polygon(PackedVector2Array([s[0] + v * 1.7 * g, s[0] - v * 1.1 * g + q * 1.7 * g, s[0] - v * 1.1 * g - q * 1.7 * g]), k[1])


func _draw_art(m: Dictionary, r: Rect2, t: float) -> bool:
	match m.beh:
		"band":
			var lvl := clampi(game.band_level(), 0, 3)
			var tile := _art("band_%d" % lvl)
			if tile == null:
				return false
			var x := r.position.x
			while x < r.end.x - 0.01:
				var w := minf(8.0, r.end.x - x)
				draw_texture_rect_region(tile, Rect2(x, r.position.y, w, r.size.y), Rect2(0, 0, tile.get_width() * w / 8.0, tile.get_height()))
				x += 8.0
			# Laufrichtung: helle Striche ziehen über das Band
			var look: Array = Icons.BAND_COLORS[lvl]
			var off := fmod(t * band_speed(m) * 60.0 * CELL * m.dir, 6.0)
			var lx := r.position.x + posmod(int(off * 4.0), 24) / 4.0
			while lx < r.end.x - 1.5:
				draw_line(Vector2(lx, r.position.y + 0.35), Vector2(lx + 1.2, r.position.y + 0.35), Color(look[1].lightened(0.4), 0.55), 0.5)
				lx += 6.0
			var ip: PackedFloat32Array = m.ip
			var im: PackedByteArray = m.im
			for i in ip.size():
				var ix := band_item_x(m, ip[i])
				_item(Vector2(ix * CELL, (m.y - 0.5) * CELL), im[i])
			_draw_wave(r)
			if m.cfg.has("stoffe"):
				# Klappe in der Mitte, darunter der erste gewählte Stoff
				var kx := r.get_center().x
				draw_rect(Rect2(kx - 4.5, r.position.y, 9.0, r.size.y), Color("#e2b548"))
				draw_rect(Rect2(kx - 3.0, r.position.y, 6.0, r.size.y), Color("#241b3a"))
				draw_colored_polygon(PackedVector2Array([Vector2(kx - 2.4, r.position.y + 0.8), Vector2(kx + 2.4, r.position.y + 0.8), Vector2(kx, r.position.y + 3.4)]), Color("#7ff0f8"))
				for k in m.cfg.stoffe:
					if str(k) != "":
						_badge(Vector2(kx, r.end.y + 4.0), str(k))
						break
		"aufzug":
			if m.type == "foerderkorb":
				return _zeichne_korb(m, r, t)
			var lvl := clampi(game.band_level(), 0, 3)
			var tile := _art("aufzug_%d" % lvl)
			var bucket := _art("eimer_%d" % lvl)
			if tile == null:
				return false
			var y := r.end.y
			while y > r.position.y + 0.01:
				var h := minf(8.0, y - r.position.y)
				draw_texture_rect_region(tile, Rect2(r.position.x, y - h, r.size.x, h), Rect2(0, tile.get_height() * (1.0 - h / 8.0), tile.get_width(), tile.get_height() * h / 8.0))
				y -= 8.0
			if bucket:
				var aoff := fmod(t * band_speed(m) * 60.0 * CELL, 8.0)
				var yy := r.end.y - aoff
				while yy > r.position.y + 3.0:
					draw_texture_rect(bucket, Rect2(r.position.x, yy - 3.0, r.size.x, 4.0), false)
					yy -= 8.0
			var aip: PackedFloat32Array = m.ip
			for i in aip.size():
				_item(Vector2((m.x + 1.0 + (i % 2)) * CELL, (m.y + m.h - aip[i]) * CELL), m.im[i])
			_draw_wave(r)
			_chute(r.end.x if m.dir > 0 else r.position.x, r.position.y + 2.0, m.dir)
		"sieb":
			var tex := _art("sieb")
			if tex == null:
				return false
			var sh := sin(t * 55.0) * 0.6 if m.prog > 0 else 0.0
			var fm := _first(m.buf)
			if fm >= 0:
				var fill := clampf(float(m.n) / 40.0, 0.0, 1.0) * 4.0
				draw_rect(Rect2(r.position.x + 2 + sh, r.position.y + 3.5 - fill, r.size.x - 4, fill), Defs.colors[fm])
			_spr(tex, r, false, Color.WHITE, Vector2(sh, 0))
			var ru := _art("sieb_rutsche")
			if ru:
				_spr(ru, r, m.dir < 0)
			# Eingang nur oben
			for k in [[1.5, Color("#1d1a24")], [1.0, Color("#7fe8c8")]]:
				var g: float = k[0]
				var ep := Vector2(r.get_center().x, r.position.y + 1.0)
				draw_colored_polygon(PackedVector2Array([ep + Vector2(0, 1.7 * g), ep + Vector2(1.7 * g, -1.1 * g), ep + Vector2(-1.7 * g, -1.1 * g)]), k[1])
		"trichter":
			var tex := _art("trichter")
			if tex == null:
				return false
			_spr(tex, r)
			var f: String = m.cfg.get("filter", "")
			if f != "":
				_badge(r.get_center() + Vector2(0, -1), f)
			_fill_bar(m, r, buffer(m, 200))
		"verteiler":
			var tex := _art("verteiler")
			if tex == null:
				return false
			_spr(tex, r)
			var outs: Array = m.cfg.get("outs", [])
			var c := Vector2(r.position.x + 8, r.end.y - 10)
			for o in 3:
				if o >= outs.size():
					continue
				var col := _mat_color(outs[o][0]) if int(outs[o][1]) > 0 else Color(0.3, 0.3, 0.3)
				var tip: Vector2 = [Vector2(r.position.x - 0.5, r.end.y - 2), Vector2(c.x, r.end.y + 0.5), Vector2(r.end.x + 0.5, r.end.y - 2)][o]
				draw_circle(tip, 1.4, Color("#1b1b24"))
				draw_circle(tip, 0.9, col if outs[o][0] != "" else Color("#9aa3b8"))
			# Zeiger in der Uhr: Reihum dreht, Überlauf steht
			var a := t * 2.0 if m.cfg.get("mode", "reihum") == "reihum" else -PI * 0.5
			draw_line(c, c + Vector2.from_angle(a) * 1.5, Color("#befffa"), 0.6)
		"werfer":
			var tex := _art("werfer")
			var arm := _art("werfer_arm")
			if tex == null or arm == null:
				return false
			var a := deg_to_rad(float(m.cfg.get("angle", 45)))
			var dir := Vector2(cos(a), -sin(a))
			var m_side := 1.0 if dir.x >= 0.0 else -1.0
			var swing := 0.0
			if int(m.n) > 0:
				var f := fmod(t * 1.9 + int(m.id) * 0.37, 1.0)
				swing = smoothstep(0.0, 0.16, f) if f < 0.3 else 1.0 - smoothstep(0.3, 1.0, f)
			var arm_dir := dir.rotated(-m_side * lerpf(2.5, 0.35, swing))
			var pivot := Vector2(r.position.x + 6.0, r.end.y - 8.6)
			_spr(tex, r)
			_part(arm, pivot, Rect2(-8, -4, 22, 8), arm_dir.angle(), Vector2(1, m_side))
			var load := _first(m.buf)
			if load >= 0 and swing < 0.8:
				_item(pivot + arm_dir * 10.9, load)
			_fill_bar(m, r, buffer(m, 100))
		"tuer":
			var tex := _art("tuer_offen" if _door_open(m) else "tuer")
			if tex == null:
				return false
			_spr(tex, r)
		"werkbank":
			var tex := _art("werkbank")
			if tex == null:
				return false
			_spr(tex, r)
		"bett":
			var tex := _art("bett")
			if tex == null:
				return false
			_spr(tex, r)
		"truhe":
			var open: bool = m.cfg.get("open", false)
			var tex := _art("truhe_offen" if open else "truhe_%d" % clampi(int(m.cfg.get("tier", 0)), 0, 2))
			if tex == null:
				return false
			_spr(tex, r)
			if not open and m.cfg.get("guards", []).is_empty():
				draw_arc(r.get_center(), 11.0 + sin(t * 3.0), 0, TAU, 24, Color("#1fbecc", 0.6), 1.0)
		"prozessor":
			if m.type == "ofen":
				var tex := _art("ofen")
				if tex == null:
					return false
				_spr(tex, r)
				var glut := _art("ofen_glut")
				if glut and m.prog > 0:
					var fl := 0.75 + 0.25 * sin(t * 13.0) * sin(t * 7.3 + 1.0)
					_spr(glut, r, false, Color(1, 1, 1, fl))
			elif m.type == "stampfer":
				var tex := _art("stampfer")
				var kol := _art("stampfer_kolben")
				if tex == null or kol == null:
					return false
				var stroke := 0.0
				if m.prog > 0:
					var f := fmod(t * 2.2 + int(m.id) * 0.3, 1.0)
					stroke = smoothstep(0.0, 0.5, f) if f < 0.6 else 1.0 - smoothstep(0.6, 1.0, f)
					stroke = 1.0 - pow(1.0 - stroke, 3.0)
				_spr(tex, r)
				_part(kol, Vector2(r.position.x + 10.0, r.end.y - 13.4 + stroke * 5.0), Rect2(-7, -8, 14, 10))
			elif m.type == "giesserei":
				var tex := _art("giesserei")
				var glut := _art("giesserei_glut")
				if tex == null:
					return false
				_spr(tex, r)
				if glut and m.prog > 0:
					_spr(glut, r, false, Color(1, 1, 1, 0.75 + 0.25 * sin(t * 9.0)))
			elif m.type == "hammer":
				var tex := _art("hammer")
				var kopf := _art("hammer_kopf")
				if tex == null or kopf == null:
					return false
				var hub := 0.0
				if m.prog > 0 and float(m.get("kraft", 0.0)) > 0.0:
					hub = 1.0 - pow(absf(sin(t * 5.0 + int(m.id))), 0.5)
					_dampf(Vector2(r.position.x + 12, r.position.y), t, int(m.id))
				_part(kopf, Vector2(r.position.x + 12.0, r.end.y - 15.5 + hub * 2.6), Rect2(-7, -9, 14, 12))
				_spr(tex, r)
			elif m.type == "eofen":
				var tex := _art("eofen")
				var glut := _art("eofen_glut")
				if tex == null:
					return false
				_spr(tex, r)
				if glut and m.prog > 0 and float(m.get("kraft", 0.0)) > 0.0:
					_spr(glut, r, randf() < 0.5, Color(1, 1, 1, 0.6 + 0.4 * randf()))
			elif m.type == "wickler":
				var tex := _art("wickler")
				var rolle := _art("wickler_rolle")
				if tex == null or rolle == null:
					return false
				_spr(tex, r)
				var dreh := absf(sin(t * 12.0 + int(m.id))) * 0.22 + 0.78 if m.prog > 0 else 1.0
				_part(rolle, Vector2(r.position.x + 12.0, r.end.y - 10.6), Rect2(-9, -6, 18, 12), 0.0, Vector2(1, dreh))
			elif m.type == "schleifer":
				var tex := _art("schleifer")
				var linse := _art("schleifer_linse")
				if tex == null or linse == null:
					return false
				_spr(tex, r)
				var an_: bool = m.prog > 0 and float(m.get("kraft", 0.0)) > 0.0
				_part(linse, Vector2(r.position.x + 10.0, r.end.y - 11.0), Rect2(-5, -5, 10, 10), t * 9.0 if an_ else 0.0)
				if an_:
					for k in 3:
						var sf := fmod(t * 4.0 + k / 3.0, 1.0)
						draw_circle(Vector2(r.position.x + 10.0 + (k - 1) * sf * 6.0, r.end.y - 14.5 + sf * sf * 8.0), 0.6, Color("#c8fbff", 1.0 - sf))
			elif m.type in ["raffinerie", "gewaechshaus"]:
				var tex := _art(m.type)
				if tex == null:
					return false
				_spr(tex, r)
				if m.type == "raffinerie" and m.prog > 0 and float(m.get("kraft", 0.0)) > 0.0:
					_dampf(Vector2(r.position.x + 6, r.position.y + 2), t, int(m.id))
			else:
				return false
			if m.fuel > 0:
				draw_circle(r.position + Vector2(r.size.x - 2.5, 2.5), 1.4, Color("#1b1b24"))
				draw_circle(r.position + Vector2(r.size.x - 2.5, 2.5), 0.9, Color("#ffae3a"))
		"bohrer" when m.type == "basaltbohrer":
			var tex := _art("basaltbohrer")
			var tip := _art("basaltbohrer_spitze")
			if tex == null or tip == null:
				return false
			_part(tip, Vector2(r.position.x + 10.0 + sin(t * 34.0) * 0.4, r.end.y - 3.6), Rect2(-7, -10, 14, 13), 0.0, Vector2(1.0 if fmod(t * 16.0, 2.0) < 1.0 else -1.0, 1))
			_spr(tex, r)
			_chute(r.end.x if m.dir > 0 else r.position.x, r.end.y - 5.0, m.dir)
			_fill_bar(m, r, buffer(m, 120))
		"managlut":
			var tex := _art("managlut")
			if tex == null:
				return false
			if float(m.get("kraft", 0.0)) > 0.0:
				for k in 3:
					draw_circle(r.position + Vector2(14, 8), 10.0 + k * 4.0 + sin(t * 2.0 + k) * 1.5, Color("#4fe6f0", 0.10))
			_spr(tex, r)
		"teleport":
			var tex := _art("teleport")
			if tex == null:
				return false
			_spr(tex, r)
			var tc: Color = game.strom.FARBEN[clampi(int(m.cfg.get("kanal", 1)), 1, 6) - 1][1]
			draw_colored_polygon(_pfeil(Vector2(r.position.x + 8.0, r.end.y - 10.0), 1.0 if m.cfg.get("auf", true) else -1.0), tc)
			_fill_bar(m, r, game.mana.PUFFER)
		"erdherz":
			var tex := _art("erdherz")
			if tex == null:
				return false
			var wach: bool = game.fabrik.herz
			var schlag := pow(maxf(0.0, sin(t * (3.2 if wach else 0.9))), 6.0)
			for k in 4:
				draw_circle(r.get_center(), (14.0 + k * 9.0) * (1.0 + schlag * 0.12), Color(1.0, 0.45, 0.25, 0.10) if wach else Color(0.6, 0.4, 0.9, 0.045))
			_spr(tex, r.grow(schlag * (1.6 if wach else 0.5)), false, Color.WHITE if wach else Color(0.62, 0.58, 0.75))
		"rakete", "heizung", "erdwaerme":
			var tex := _art(m.type)
			if tex == null:
				return false
			_spr(tex, r)
		"fracht":
			var tex := _art("fracht")
			if tex == null:
				return false
			_spr(tex, r)
			if not m.cfg.get("auf", true):
				_chute(r.end.x if m.dir > 0 else r.position.x, r.end.y - 5.0, m.dir)
			_fill_bar(m, r, game.sterne.PUFFER)
		"bossraum":
			var tex := _art("bossraum")
			var hinten := _art("bossraum_hinten")
			if tex == null or hinten == null:
				return false
			draw_rect(Rect2(r.position.x + 12, r.position.y - 46, r.size.x - 24, 46), Color("#221d2c"))
			draw_texture_rect(hinten, Rect2(r.position.x - 4, r.position.y - 72, 104, 76), false)
			_spr(tex, r)
			_chute(r.end.x if m.dir > 0 else r.position.x, r.end.y - 4.0, m.dir)
		"rampe":
			var tex := _art("rampe")
			if tex == null:
				return false
			_spr(tex, r)
			_chute(r.end.x if m.dir > 0 else r.position.x, r.end.y - 4.0, m.dir)
		"bohrer":
			var tex := _art("bohrer")
			var tip := _art("bohrer_spitze")
			if tex == null or tip == null:
				return false
			var wob := sin(t * 30.0) * 0.35
			var spin := 1.0 if fmod(t * 14.0, 2.0) < 1.0 else -1.0
			_part(tip, Vector2(r.position.x + 8.0 + wob, r.end.y - 3.6), Rect2(-6, -7, 12, 9), 0.0, Vector2(spin, 1))
			_spr(tex, r)
			_chute(r.end.x if m.dir > 0 else r.position.x, r.end.y - 5.0, m.dir)
			_fill_bar(m, r, buffer(m, 60))
		"rohr":
			_draw_rohr(m, r)
		"pumpe":
			var tex := _art("pumpe")
			if tex == null:
				return false
			var q: Vector2i = game.rohre.quelle(m.x, m.y + m.h, m.w)
			if q.x >= 0:
				var fuss := Vector2((q.x + 0.5) * CELL, (q.y + 1.5) * CELL)
				draw_line(Vector2(fuss.x, r.end.y - 1), fuss, Color("#4a3a5a"), 2.4)
				draw_line(Vector2(fuss.x, r.end.y - 1), fuss, Color("#7f8ba3"), 1.0)
			_spr(tex, r, false, Color.WHITE, Vector2(0, sin(t * 16.0) * 0.25 if int(m.prog) < 100 and q.x >= 0 else 0.0))
		"kessel":
			var tex := _art("kessel")
			var glut := _art("kessel_glut")
			if tex == null:
				return false
			_spr(tex, r)
			if m.prog > 0:
				if glut:
					_spr(glut, r, false, Color(1, 1, 1, 0.75 + 0.25 * sin(t * 11.0)))
				_dampf(Vector2(r.position.x + 19.2, r.position.y - 1), t, int(m.id))
		"generator", "mast", "stuetze", "bahnhof", "sensor":
			var tex := _art(m.beh)
			if tex == null:
				return false
			var wackelt: bool = m.beh == "generator" and float(m.get("kraft", 0.0)) > 0.0
			_spr(tex, r, false, Color.WHITE, Vector2(0, sin(t * 26.0 + int(m.id)) * 0.2 if wackelt else 0.0))
			if m.beh == "sensor":
				var c: Color = game.strom.FARBEN[clampi(int(m.cfg.get("kanal", 1)), 1, 6) - 1][1]
				draw_circle(r.get_center(), 1.8, c if m.prog > 0 else c.darkened(0.65))
			elif m.beh == "bahnhof":
				draw_colored_polygon(_pfeil(r.position + Vector2(5.0, 12.5), 1.0 if m.cfg.get("auf", true) else -1.0), Color("#7fe08a") if m.cfg.get("auf", true) else Color("#ffd84a"))
				var zeigt := _first(m.buf) if m.n > 0 else Defs.mid(str(m.cfg.get("filter", "")))
				if zeigt > 0:
					draw_texture_rect(Icons.mat(zeigt), Rect2(r.position + Vector2(12, 9), Vector2(8, 8)), false)
				_fill_bar(m, r, game.zug.LAGER)
		"speicher":
			var tex := _art("speicher")
			if tex == null:
				return false
			_spr(tex, r)
			for k in 5:
				draw_rect(Rect2(r.position.x + 3.4, r.end.y - 5.0 - k * 1.5, 9.2, 1.1), Color("#7fe08a") if m.prog >= k * 20 + 10 else Color("#3a3350"))
		"schalter":
			var tex := _art("schalter")
			var hebel := _art("schalter_hebel")
			if tex == null or hebel == null:
				return false
			_spr(tex, r)
			_part(hebel, Vector2(r.position.x + 4.0, r.end.y - 5.4), Rect2(-3, -2, 6, 10), 0.6 if m.cfg.get("an", false) else -0.6)
			var fc: Color = game.strom.FARBEN[clampi(int(m.cfg.get("kanal", 1)), 1, 6) - 1][1]
			draw_circle(Vector2(r.position.x + 4.0, r.end.y - 2.6), 1.0, fc if m.cfg.get("an", false) else fc.darkened(0.65))
		"grube":
			var tex := _art("grube")
			if tex == null:
				return false
			_spr(tex, r)
		"faeller":
			var tex := _art("faeller")
			var blatt := _art("faeller_blatt")
			if tex == null or blatt == null:
				return false
			_part(blatt, Vector2(r.position.x + 10.0, r.position.y - 0.5), Rect2(-6, -6, 12, 12), t * 22.0 if m.prog > 0 else 0.0)
			_spr(tex, r)
			_chute(r.end.x if m.dir > 0 else r.position.x, r.end.y - 4.0, m.dir)
		"windrad":
			var tex := _art("windrad")
			var fl := _art("windrad_fluegel")
			if tex == null or fl == null:
				return false
			_spr(tex, r)
			_part(fl, Vector2(r.position.x + 8.0, r.end.y - 37.0), Rect2(-18, -18, 36, 36), _dreh(m, t, 0.9))
		"wasserrad":
			var tex := _art("wasserrad")
			var rad := _art("wasserrad_rad")
			if tex == null or rad == null:
				return false
			_spr(tex, r)
			_part(rad, Vector2(r.position.x + 14.0, r.end.y - 12.0), Rect2(-15, -15, 30, 30), _dreh(m, t, 0.2))
		"lager":
			var tex := _art("lager")
			if tex == null:
				return false
			_spr(tex, r)
			var most := -1
			for k in m.buf:
				if most < 0 or int(m.buf[k]) > int(m.buf[most]):
					most = k
			if most >= 0:
				draw_texture_rect(Icons.mat(most), Rect2(Vector2(r.position.x + 10, r.end.y - 6.25) - Vector2(3.4, 3.4), Vector2(6.8, 6.8)), false)
			if str(m.cfg.get("out", "-")) != "-":
				_chute(r.end.x if m.dir > 0 else r.position.x, r.end.y - 4.0, m.dir)
			_draw_eingang(m, r)
			_fill_bar(m, r, buffer(m, 3000))
		"ziel":
			return _draw_mutter_art(r, t)
		_:
			return false
	return true


## Ein Krümel Material auf Band, Aufzug oder Wurfarm
func _item(p: Vector2, id: int) -> void:
	var c: Color = Defs.colors[id]
	draw_circle(p, 1.15, c.darkened(0.45))
	draw_circle(p, 0.85, c)
	draw_circle(p + Vector2(-0.3, -0.3), 0.3, c.lightened(0.35))


## Filter-Schild mit dem Material-Icon
func _badge(c: Vector2, key: String) -> void:
	draw_circle(c, 3.2, Color("#1b1b24"))
	draw_circle(c, 3.2, Color("#e0a83e"), false, 0.5)
	var id := Defs.mid(key)
	if id >= 0:
		draw_texture_rect(Icons.mat(id), Rect2(c - Vector2(2.6, 2.6), Vector2(5.2, 5.2)), false)
	else:
		draw_circle(c, 2.0, _mat_color(key))


## Mutterpotato aus dem Bild: blinzelt, leuchtet je Stufe stärker, treibt je Stufe einen Spross mehr
func _draw_mutter_art(r: Rect2, t: float) -> bool:
	var tier: int = game.tier if game else 0
	var asleep: bool = tier == 0 and game and game.delivered.is_empty()
	var blink := fmod(t, 4.0) < 0.12
	# ab dem Mana-Erwachen mit Kristallen und Adern am ganzen Körper
	var mana: bool = tier >= (5 if game and game.evo.regeln >= 4 else 4)
	var tex := _art("mutter_tief" if asleep else ("mutter_mana" + ("_zu" if blink else "") if mana else ("mutter_schlaf" if blink else "mutter_wach")))
	if tex == null:
		return false
	var q := Rect2(r.position.x - 6.0, r.end.y - 46.0, 68.0, 48.0)
	# Sprosse hinter dem Körper
	for k in tier + 1:
		var tr := _art("trieb_%d" % clampi(tier / 2, 0, 2))
		if tr == null:
			break
		# alle Triebe wachsen aus dem Garten auf dem Kopf
		var dx := (k - tier * 0.5) * minf(6.0, 20.0 / maxf(tier, 1.0))
		var bx := 28.0 + dx
		var bz := 34.0 - dx * dx * 0.02
		var sway := sin(t * 1.6 + k * 1.3) * 0.08
		_part(tr, Vector2(r.position.x + bx, r.end.y - bz), Rect2(-10, -3, 20, 20), sway + (k - tier * 0.5) * 0.12, Vector2(1 if k % 2 == 0 else -1, 1))
	draw_texture_rect(tex, q, false)
	var gl := _art("mutter_mana_glanz" if mana else "mutter_glanz")
	if gl and not asleep:
		var beat := 0.6 + 0.4 * sin(t * 2.4)
		var col := Color("#1fbecc").lerp(Color("#befffa"), beat * (0.25 + 0.15 * tier))
		draw_texture_rect(gl, q, false, Color(col, clampf(0.35 + 0.12 * tier, 0.0, 0.95) * (0.7 + 0.3 * beat)))
	return true


## Sprechblase über der Maschine: Kohle, Stau, leeres Bohrloch oder voll
func _draw_warn(m: Dictionary, t: float) -> void:
	var r := _r(m)
	var c := Vector2(r.get_center().x, r.position.y - 10.0 + sin(t * 4.0 + int(m.id)) * 0.8)
	var col := Color("#ff6a55") if int(m.warn) <= 2 else Color("#e7b862")
	draw_colored_polygon(PackedVector2Array([c + Vector2(-2, 4.5), c + Vector2(2, 4.5), c + Vector2(0, 8)]), col)
	draw_circle(c, 6.0, col)
	draw_circle(c, 5.0, Color("#1b1b24"))
	match int(m.warn):
		1:
			draw_texture_rect(Icons.mat(Defs.mid(str(Defs.machines[m.type].get("fuel", "kohle")))), Rect2(c - Vector2(4, 4), Vector2(8, 8)), false)
			draw_line(c + Vector2(-3.4, 3.4), c + Vector2(3.4, -3.4), col, 1.0)
		2:
			draw_line(c + Vector2(0, -3), c + Vector2(0, 0.8), col, 1.6)
			draw_circle(c + Vector2(0, 2.9), 0.9, col)
		3:
			draw_line(c + Vector2(0, -3), c + Vector2(0, 1), col, 1.2)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-2.2, 0), c + Vector2(2.2, 0), c + Vector2(0, 3)]), col)
			draw_line(c + Vector2(-3, 3.4), c + Vector2(3, 3.4), col, 0.8)
		_:
			for k in 3:
				draw_rect(Rect2(c.x - 2.6, c.y + 1.6 - k * 2.2, 5.2, 1.5), col)


func _draw_lager(m: Dictionary, r: Rect2) -> void:
	var wood := Color("#8d5f36")
	var dark := Color("#5e3b1e")
	draw_rect(r, dark)
	for k in 3:
		draw_rect(Rect2(r.position.x + 1, r.position.y + 4.6 + k * 3.8, r.size.x - 2, 3.2), wood)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 4)), wood.lightened(0.14))
	draw_rect(Rect2(r.position.x, r.position.y + 3.4, r.size.x, 0.8), dark)
	for x in [r.position.x + 2.5, r.end.x - 4.5]:
		draw_rect(Rect2(x, r.position.y, 2, r.size.y), Color("#7d8598"))
	# Schild mit dem Material, von dem am meisten da ist
	var most := -1
	for k in m.buf:
		if most < 0 or int(m.buf[k]) > int(m.buf[most]):
			most = k
	var c := r.get_center() + Vector2(0, 1.5)
	draw_rect(Rect2(c - Vector2(4.5, 4.5), Vector2(9, 9)), Color("#241f2e"))
	if most >= 0:
		draw_texture_rect(Icons.mat(most), Rect2(c - Vector2(4, 4), Vector2(8, 8)), false)
	if str(m.cfg.get("out", "-")) != "-":
		var ox: float = r.end.x if m.dir > 0 else r.position.x
		draw_colored_polygon(PackedVector2Array([Vector2(ox, r.end.y - 5), Vector2(ox + m.dir * 3, r.end.y - 3), Vector2(ox, r.end.y - 1)]), Color("#e7b862"))
	_draw_eingang(m, r)
	_fill_bar(m, r, buffer(m, 3000))


## Neue Bandstufe: Von der Mutterpotato läuft eine Mana-Welle über alle Bänder
func start_wave() -> void:
	_wave_at = Time.get_ticks_msec() / 1000.0


var _wave_at := -100.0
const WAVE_SPEED := 700.0      # Pixel/s
const WAVE_SEC := 5.0


func _draw_wave(r: Rect2) -> void:
	var age := Time.get_ticks_msec() / 1000.0 - _wave_at
	if age > WAVE_SEC:
		return
	var o := Vector2.ZERO
	for m in list.values():
		if m.beh == "ziel":
			o = _r(m).get_center()
			break
	var front := age * WAVE_SPEED
	var step := 4.0
	var n := int(ceil(maxf(r.size.x, r.size.y) / step))
	for k in n:
		var q := Rect2(r.position + Vector2(k * step, 0), Vector2(minf(step, r.size.x - k * step), r.size.y)) if r.size.x > r.size.y else Rect2(r.position + Vector2(0, k * step), Vector2(r.size.x, minf(step, r.size.y - k * step)))
		var behind := front - q.get_center().distance_to(o)
		if behind > 0.0 and behind < 260.0:
			draw_rect(q.grow(0.8), Color(Color("#befffa"), 0.85 * (1.0 - behind / 260.0)))


## Katapult auf Rädern: Der Arm schnellt in Wurfrichtung und wird langsam zurückgezogen
func _draw_catapult(m: Dictionary, r: Rect2, t: float) -> void:
	var wood := Color("#8a5a2e")
	var dark := Color("#5e3b1e")
	var a := deg_to_rad(float(m.cfg.get("angle", 45)))
	var dir := Vector2(cos(a), -sin(a))
	var m_side := 1.0 if dir.x >= 0.0 else -1.0
	var pivot := Vector2(r.get_center().x, r.position.y + 4.0)
	var base := r.end.y - 4.0
	# Gestell
	draw_line(Vector2(r.position.x + 2.5, base), pivot, dark, 1.8)
	draw_line(Vector2(r.end.x - 2.5, base), pivot, dark, 1.8)
	draw_line(Vector2(r.position.x + 2.5, base), pivot, wood, 0.9)
	draw_line(Vector2(r.end.x - 2.5, base), pivot, wood, 0.9)
	draw_rect(Rect2(r.position.x, base - 1.0, r.size.x, 2.4), wood)
	draw_rect(Rect2(r.position.x, base + 0.8, r.size.x, 0.7), dark)
	for wx in [r.position.x + 2.6, r.end.x - 2.6]:
		var wc := Vector2(wx, r.end.y - 2.2)
		draw_circle(wc, 2.4, dark)
		draw_circle(wc, 1.6, wood)
		draw_line(wc - Vector2(1.5, 0), wc + Vector2(1.5, 0), dark, 0.6)
		draw_line(wc - Vector2(0, 1.5), wc + Vector2(0, 1.5), dark, 0.6)
	# Wurfarm: 0 = gespannt, 1 = ausgeschlagen
	var swing := 0.0
	if int(m.n) > 0:
		var f := fmod(t * 1.9 + int(m.id) * 0.37, 1.0)
		swing = smoothstep(0.0, 0.16, f) if f < 0.3 else 1.0 - smoothstep(0.3, 1.0, f)
	var arm_dir := dir.rotated(-m_side * lerpf(2.5, 0.35, swing))
	var tip := pivot + arm_dir * 10.5
	var tail := pivot - arm_dir * 4.0
	draw_line(tail, tip, dark, 2.4)
	draw_line(tail, tip, wood.lightened(0.15), 1.2)
	# Gegengewicht, Löffel mit Ladung, Achse
	draw_rect(Rect2(tail - Vector2(1.8, 1.4), Vector2(3.6, 3.4)), Color("#3a3d4a"))
	draw_rect(Rect2(tail - Vector2(1.8, 1.4), Vector2(3.6, 0.8)), Color("#7d8598"))
	draw_circle(tip, 2.3, dark)
	draw_circle(tip, 1.6, Color("#b98a4e"))
	var load := _first(m.buf)
	if load >= 0 and swing < 0.8:
		draw_circle(tip, 1.5, Defs.colors[load])
	draw_circle(pivot, 1.4, Color("#e0a83e"))


func _fill_bar(m: Dictionary, r: Rect2, cap: int) -> void:
	if cap <= 0:
		return
	var f := clampf(float(m.n) / cap, 0.0, 1.0)
	draw_rect(Rect2(r.position.x, r.position.y - 2, r.size.x, 1), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(r.position.x, r.position.y - 2, r.size.x * f, 1), Color("#7fd16b") if f < 0.95 else Color("#e05a4a"))


const Stil := preload("res://scripts/style.gd")


## Vorrat der Mutterpotato: Balken mit Zahlen über ihren Trieben
func _draw_vorrat(m: Dictionary) -> void:
	var r := _r(m)
	var cap := maxi(1, buffer(m, 10000))
	var f := clampf(float(m.n) / cap, 0.0, 1.0)
	var b := Rect2(r.position.x, r.end.y - 63.0, r.size.x, 5.0)
	var col := Color("#8fd14a") if f < 0.75 else (Color("#f0c46c") if f < 1.0 else Color("#f0503c"))
	var text := "%d / %d" % [int(m.n), cap] if f < 1.0 else "Voll: Überschuss wird vernichtet"
	# groß zeichnen und verkleinern, sonst werden Rahmen und Schrift beim Zoomen matschig
	var font: Font = Stil.schrift(1)
	draw_set_transform(b.position, 0.0, Vector2(0.25, 0.25))
	draw_style_box(Stil.kasten("balken"), Rect2(Vector2.ZERO, b.size * 4.0))
	if f > 0.0:
		draw_style_box(Stil.fuellung(col), Rect2(0, 0, maxf(b.size.x * 4.0 * f, 18.0), b.size.y * 4.0))
	draw_set_transform(Vector2(b.get_center().x, b.position.y - 3.0), 0.0, Vector2(0.25, 0.25))
	draw_string_outline(font, Vector2(-300, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 600, 28, 8, Color("#1d1a24"))
	draw_string(font, Vector2(-300, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 600, 28, Color.WHITE)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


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
		if it.beh in ["band", "aufzug", "bohrer", "sieb", "lager"]:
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
	var io := io_marken(ghost.type, int(ghost.x), int(ghost.y), int(ghost.dir))
	for s in io.in:
		_io_pfeil(s[0], s[1], Color("#5fe08a"))
	for s in io.out:
		_io_pfeil(s[0], s[1], Color("#ffb03a"))
	if io.in.is_empty() and io.out.is_empty() and beh in ["band", "bohrer", "sieb", "lager", "faeller", "rampe", "fracht", "bossraum"]:
		var c := r.get_center()
		draw_line(c, c + Vector2(ghost.dir * 8, 0), Color.WHITE, 1.5)
		draw_line(c + Vector2(ghost.dir * 8, 0), c + Vector2(ghost.dir * 5, -2), Color.WHITE, 1.5)
		draw_line(c + Vector2(ghost.dir * 8, 0), c + Vector2(ghost.dir * 5, 2), Color.WHITE, 1.5)
	if beh == "bossraum":
		# so viel freie Höhe braucht der Boss darüber
		draw_rect(Rect2(r.position - Vector2(0, game.bosse.KOPF * CELL), Vector2(r.size.x, game.bosse.KOPF * CELL)), Color(col, 0.8), false, 1.0)
	elif beh == "werfer":
		var fake := {"x": ghost.x, "y": ghost.y, "w": int(d.w), "h": int(d.h), "cfg": {"angle": ghost.angle, "power": 8}}
		draw_trajectory(fake)


## Ein- und Ausgänge einer Maschine für die Bauvorschau: {in: [[Pixelpunkt, Richtung]], out: [...]}.
## Richtung zeigt, wohin das Material fließt (in die Maschine hinein bzw. aus ihr heraus).
func io_marken(type: String, x: int, y: int, dir: int) -> Dictionary:
	var d: Dictionary = Defs.machines.get(type, {})
	var ein: Array = []
	var aus: Array = []
	if d.is_empty():
		return {"in": ein, "out": aus}
	var w := int(d.w)
	var h := int(d.h)
	var r := Rect2(x * CELL, y * CELL, w * CELL, h * CELL)
	var oben := Vector2(r.get_center().x, r.position.y - 4.0)
	var unten := Vector2(r.get_center().x, r.end.y + 4.0)
	var seite := func(zeile: float) -> Vector2:
		return Vector2(r.end.x + 4.0 if dir > 0 else r.position.x - 4.0, (y + zeile + 0.5) * CELL)
	var rein := func(zeile: float) -> Vector2:
		return Vector2(r.position.x - 4.0 if dir > 0 else r.end.x + 4.0, (y + zeile + 0.5) * CELL)
	match str(d.behavior):
		"band":
			ein.append([oben, Vector2.DOWN])
			ein.append([rein.call(-0.5), Vector2(dir, 0)])
			aus.append([seite.call(-0.5), Vector2(dir, 0)])
			if type == "filterband":
				aus.append([unten, Vector2.DOWN])
		"aufzug":
			ein.append([Vector2(r.position.x - 4.0, (y + h - 1.5) * CELL), Vector2.RIGHT])
			ein.append([Vector2(r.end.x + 4.0, (y + h - 1.5) * CELL), Vector2.LEFT])
			aus.append([seite.call(0), Vector2(dir, 0)])
		"sieb":
			ein.append([oben, Vector2.DOWN])
			aus.append([unten, Vector2.DOWN])
			aus.append([seite.call(1), Vector2(dir, 0)])
		"trichter", "prozessor":
			ein.append([oben, Vector2.DOWN])
			aus.append([unten, Vector2.DOWN])
		"verteiler":
			ein.append([oben, Vector2.DOWN])
			var fake := {"x": x, "y": y, "w": w, "h": h}
			for o in 3:
				var c := out_cell(fake, o)
				var v := Vector2.DOWN if o == 1 else (Vector2.LEFT if o == 0 else Vector2.RIGHT)
				aus.append([(Vector2(c) + Vector2(0.5, 0.5)) * CELL + v * 3.0, v])
		"werfer", "kessel":
			ein.append([oben, Vector2.DOWN])
		"bohrer", "faeller":
			aus.append([seite.call(h - 1), Vector2(dir, 0)])
		"lager":
			ein.append([oben, Vector2.DOWN])
			ein.append([rein.call(h * 0.5 - 0.5), Vector2(dir, 0)])
			aus.append([seite.call(h - 2), Vector2(dir, 0)])
	return {"in": ein, "out": aus}


## Dicker Pfeil mit dunklem Rand; p = Mitte, v = Flussrichtung
func _io_pfeil(p: Vector2, v: Vector2, col: Color) -> void:
	var q := Vector2(-v.y, v.x)
	for k in [[1.0, Color("#1d1a24")], [0.0, col]]:
		var g: float = k[0]
		# Schaft
		draw_colored_polygon(PackedVector2Array([p - v * (3.0 + g) + q * (0.8 + g), p + v * 0.2 + q * (0.8 + g), p + v * 0.2 - q * (0.8 + g), p - v * (3.0 + g) - q * (0.8 + g)]), k[1])
		# Spitze
		draw_colored_polygon(PackedVector2Array([p + v * (3.0 + g * 1.4), p + q * (2.4 + g), p - q * (2.4 + g)]), k[1])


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
	elif str(d.behavior) == "rohr":
		var r := Rect2(plan.x * CELL, plan.y * CELL, int(plan.w) * CELL, int(plan.h) * CELL)
		draw_rect(r, good)
		draw_rect(r, Color(good, 0.95), false, 1.0)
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
		v.y = clampf(v.y + world.grav, -12.0, 8.0)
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
