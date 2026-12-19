extends Node
## Held: Stufen und Erfahrung (XP), Mana, Fähigkeiten (ein Baum je Figur), Tränke, Waffenfunde aus Truhen.
## Werte stehen in data/held.json. Der Host rechnet alles; jeder Spieler bekommt seinen eigenen Stand über rx_held.
## Mana erwacht für die ganze Welt mit dem ersten besiegten Boss (alte Welten ohne Bosse: ab Mutterpotato-Stufe mana_stufe_alt).
## Fähigkeitspunkte: einer je Stufe ab Stufe 2, dazu Alte Schriftrollen. Jede Figur verteilt dieselben Punkte für sich.

const CELL := 2
const SCHUTZ_MAX := 0.75

var game: Node2D
var D := {}                 # data/held.json
var daten := {}             # Host: Spielername -> {xp, bonus, mana, skills: {figur: {key: rang}}, wstufe: {waffe: stufe}}
var _buffs := {}            # Host: Spielername -> {quelle: {ende, werte, name}}
var _cd := {}               # Host: Spielername -> {skill: ende}
var _dirty := {}            # Host: Spielername -> true (Stand muss zum Spieler)
var _bekannt := {}          # Host: Spieler-ID -> true, hat seinen Stand schon bekommen
var _t := 0
var mein := {}              # eigener Stand (vom Host)
var _frei_stand := -1       # Host: 1 = Mana war beim letzten Takt schon wach, 0 = noch nicht, -1 = gerade geladen
# Testschalter: --xp=N (Host bekommt N Erfahrung), --mana-frei, --lerne=a,b,c, --fenster=held|werkbank, --trank=a,b
var _test_xp := 0
var _test_frei := false
var _test_lerne: Array = []
var _test_fenster := ""
var _test_trank := ""


func _ready() -> void:
	D = Defs._read_json("res://data/held.json")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--xp="):
			_test_xp = int(a.substr(5))
		elif a == "--mana-frei":
			_test_frei = true
		elif a.begins_with("--lerne="):
			_test_lerne = Array(a.substr(8).split(","))
		elif a.begins_with("--fenster="):
			_test_fenster = a.substr(10)
		elif a.begins_with("--trank="):
			_test_trank = a.substr(8)


# ---------------------------------------------------------------- Grundwerte

func st(key: String, base: float) -> float:
	return float(D.get("stufen", {}).get(key, base))


func xp_wert(key: String, base: float) -> float:
	return float(D.get("xp", {}).get(key, base))


func max_stufe() -> int:
	return int(st("max", 30))


## XP von Stufe n bis zur nächsten
func xp_bis(n: int) -> int:
	return roundi(st("xp_basis", 40) * pow(float(n), st("xp_exp", 1.45)))


## [Stufe, XP in der Stufe, XP bis zur nächsten]
func stufe_aus(xp: int) -> Array:
	var n := 1
	var rest := xp
	while n < max_stufe() and rest >= xp_bis(n):
		rest -= xp_bis(n)
		n += 1
	return [n, rest, xp_bis(n) if n < max_stufe() else 0]


## Ist das Mana schon erwacht? (für alle gleich)
func frei() -> bool:
	if _test_frei:
		return true
	if game.bosse.neu():
		return not game.bosse.siege.is_empty()
	return game.tier >= int(st("mana_stufe_alt", 3))


## Alle Fähigkeiten einer Figur
func baum(figur: String) -> Dictionary:
	return D.get("skills", {}).get(figur, {})


## Eine Fähigkeit, egal welcher Figur
func skill_def(key: String) -> Dictionary:
	for f in D.get("skills", {}):
		if D.skills[f].has(key):
			return D.skills[f][key]
	return {}


## Werte einer aktiven Fähigkeit beim Rang r
func skill_werte(d: Dictionary, r: int) -> Dictionary:
	var w: Dictionary = d.get("werte", {}).duplicate()
	var je: Dictionary = d.get("je_rang", {})
	for k in je:
		w[k] = float(w.get(k, 0.0)) + float(je[k]) * maxi(0, r - 1)
	return w


# ---------------------------------------------------------------- Host: Stand je Spieler

func _d(pname: String) -> Dictionary:
	if not daten.has(pname):
		daten[pname] = {"xp": 0, "bonus": 0, "mana": 0.0, "skills": {}, "wstufe": {}}
	return daten[pname]


func _pid(pname: String) -> int:
	for pid in game.peer_names:
		if game.peer_names[pid] == pname:
			return pid
	return 0


func _figur(pname: String) -> String:
	var p: Node2D = game.players.get(_pid(pname))
	return p.figur if p else ""


func stufe(pname: String) -> int:
	return stufe_aus(int(_d(pname).xp))[0]


func raenge(pname: String, figur: String = "") -> Dictionary:
	var s: Dictionary = _d(pname).skills
	var f := figur if figur != "" else _figur(pname)
	if not s.has(f):
		s[f] = {}
	return s[f]


func punkte(pname: String, figur: String = "") -> int:
	var ausgegeben := 0
	var r := raenge(pname, figur)
	for k in r:
		ausgegeben += int(r[k])
	return stufe(pname) - 1 + int(_d(pname).bonus) - ausgegeben


## Summe einer Wirkung aus Fähigkeiten und laufenden Tränken/Zaubern
func wert(pname: String, key: String) -> float:
	if pname == "":
		return 0.0
	var v := 0.0
	var b := baum(_figur(pname))
	var r := raenge(pname)
	for k in r:
		if b.has(k) and str(b[k].get("typ", "")) == "passiv":
			v += float(b[k].get("wirkung", {}).get(key, 0.0)) * int(r[k])
	for q in _buffs.get(pname, {}).values():
		v += float(q.werte.get(key, 0.0))
	return v


func wert_pid(pid: int, key: String) -> float:
	return wert(game.peer_names.get(pid, ""), key)


## Zusätzliche Leben aus Stufe und Fähigkeiten. "" = eigener Spieler (aus dem Stand vom Host)
func leben(pname: String = "") -> float:
	if pname == "":
		return float(mein.get("leben", 0.0))
	return (stufe(pname) - 1) * st("leben_je_stufe", 3) + wert(pname, "leben")


func mana_max(pname: String) -> float:
	return st("mana_basis", 40) + (stufe(pname) - 1) * st("mana_je_stufe", 4) + wert(pname, "mana")


func schutz(pname: String) -> float:
	return clampf(wert(pname, "schutz"), 0.0, SCHUTZ_MAX)


## Schaden einer Waffe oder eines Zaubers: Grund × Fähigkeiten × Waffenstufe
func mal_schaden(pname: String, art: String, waffe: String = "") -> float:
	var m := 1.0 + wert(pname, "schaden") + wert(pname, "nahkampf" if art == "nah" else ("fernkampf" if art == "schuss" else "zauber"))
	if waffe != "":
		m *= 1.0 + waffe_stufe(pname, waffe) * st("waffe_bonus", 0.15)
	return m


func waffe_stufe(pname: String, key: String) -> int:
	return int(_d(pname).wstufe.get(key, 0))


## Perk der Figur, verstärkt durch Fähigkeiten mit „perk“
func perk_stark(pname: String, pk: Dictionary) -> Dictionary:
	var f := wert(pname, "perk")
	if f <= 0.0 or pk.is_empty():
		return pk
	var out := pk.duplicate()
	for k in ["radius", "schaden", "stoss", "heilung", "dauer", "bonus"]:
		if out.has(k):
			out[k] = float(out[k]) * (1.0 + f)
	for k in ["abklingzeit", "schild_nach"]:
		if out.has(k):
			out[k] = float(out[k]) / (1.0 + f)
	if out.has("schutz"):
		out.schutz = minf(0.6, float(out.schutz) * (1.0 + f))
	if out.has("sparen"):
		out.sparen = minf(0.8, float(out.sparen) * (1.0 + f))
	return out


func markiere(pname: String) -> void:
	_dirty[pname] = true


# ---------------------------------------------------------------- Host: Erfahrung

func gib_xp(pid: int, n: float, still: bool = false) -> void:
	var pname: String = game.peer_names.get(pid, "")
	if pname == "" or n <= 0.0:
		return
	var d := _d(pname)
	var vorher := stufe(pname)
	d.xp = int(d.xp) + roundi(n * (1.0 + wert(pname, "xp")))
	markiere(pname)
	var nachher := stufe(pname)
	if nachher > vorher:
		_stufe_auf(pid, nachher)
	elif not still:
		_xp_zahl(pid, roundi(n * (1.0 + wert(pname, "xp"))))


func _xp_zahl(pid: int, n: int) -> void:
	var p: Node2D = game.players.get(pid)
	if p:
		game.mobs._event(["xp", p.position.x / CELL, p.position.y / CELL - 12.0, n])


func _stufe_auf(pid: int, n: int) -> void:
	var pname: String = game.peer_names[pid]
	var p: Node2D = game.players.get(pid)
	_d(pname).mana = mana_max(pname)
	game._set_hp(pid, game.max_hp(pname))
	if p:
		game.mobs._event(["stufe", p.position.x / CELL, p.position.y / CELL - 5.0])
	game._toast_to(pid, "Stufe %d! Du hast einen neuen Fähigkeitspunkt. C öffnet deine Fähigkeiten." % n)
	for q in game.peer_names:
		if q != pid:
			game._toast_to(q, "%s ist jetzt Stufe %d." % [pname, n])


## Für alle Spieler (Quests, Forschung, Stufen der Mutterpotato)
func xp_alle(n: float) -> void:
	for pid in game.players:
		gib_xp(pid, n)


## Gegner besiegt: der Schütze alles, Mitspieler in der Nähe einen Teil
func xp_geteilt(pid: int, n: float, at: Vector2) -> void:
	if not game.players.has(pid):
		return
	gib_xp(pid, n)
	for q in game.players:
		if q != pid and (game.players[q].position / CELL).distance_to(at) <= xp_wert("teilen_radius", 90):
			gib_xp(q, n * xp_wert("teilen_anteil", 0.5))


func bei_kill(m: Dictionary) -> void:
	if m.has("boss"):
		return             # Bosse zählen über boss_besiegt
	var d: Dictionary = Defs.mobs.get(m.type, {})
	var hp := float(m.get("mh", d.get("hp", 10)))
	xp_geteilt(int(m.get("by", 0)), maxf(1.0, hp * xp_wert("gegner_je_leben", 0.6)), Vector2(m.x, m.y))


func boss_besiegt(erstes: bool) -> void:
	xp_alle(xp_wert("boss_erst" if erstes else "boss_wieder", 500))


## Das Mana erwacht (erster Boss, in alten Welten die Mana-Stufe der Mutterpotato)
func _erwacht() -> void:
	for pid in game.players:
		var pname: String = game.peer_names[pid]
		_d(pname).mana = mana_max(pname)
		markiere(pname)
		var p: Node2D = game.players[pid]
		game.mobs._event(["stufe", p.position.x / CELL, p.position.y / CELL - 5.0])
	game._broadcast_toast("Das Mana ist in euch erwacht! Ein blauer Balken zeigt es an.\nC öffnet eure Fähigkeiten: Zauber kosten jetzt Mana.")


# ---------------------------------------------------------------- Host: Truhen und Tränke

## Zusätzliche Beute beim Öffnen einer Truhe: Waffe, Tränke, Schriftrolle, Erfahrung. Gibt den Text dafür zurück.
func truhe(pid: int, tier: int, inv: Dictionary) -> String:
	var tab: Array = D.get("truhen", [])
	if tab.is_empty():
		return ""
	var t: Dictionary = tab[clampi(tier, 0, tab.size() - 1)]
	var pname: String = game.peer_names[pid]
	var teile: Array = []
	var ws: Array = t.get("waffen", []).filter(func(k): return Defs.weapons.has(k))
	if not ws.is_empty() and randf() < float(t.get("waffe", 0.0)):
		teile.append(waffe_fund(pid, ws[randi() % ws.size()]))
	var tr: Dictionary = t.get("traenke", {})
	for k in tr:
		var id := Defs.mid(k)
		var n := randi_range(int(tr[k][0]), int(tr[k][1]))
		if id > 0 and n > 0:
			inv[id] = int(inv.get(id, 0)) + n
			teile.append("%d %s" % [n, Defs.mat_name(id)])
	if randf() < float(t.get("rolle", 0.0)):
		var r := Defs.mid("schriftrolle")
		if r > 0:
			inv[r] = int(inv.get(r, 0)) + 1
			teile.append("eine Alte Schriftrolle")
	var xs: Array = D.get("xp", {}).get("truhe", [40])
	var p: Node2D = game.players.get(pid)
	if p:
		xp_geteilt(pid, float(xs[clampi(tier, 0, xs.size() - 1)]), p.position / CELL)
	return ", ".join(teile.filter(func(s): return s != ""))


## Eine Waffe gefunden: neu ins Inventar, sonst wird die vorhandene stärker
func waffe_fund(pid: int, key: String) -> String:
	var pname: String = game.peer_names[pid]
	var w: Dictionary = Defs.weapons[key]
	var liste: Array = game.weapons_owned[pname]
	if not liste.has(key):
		liste.append(key)
		game._send_weapons(pid)
		return w.name
	var d := _d(pname)
	var s := waffe_stufe(pname, key)
	if s >= int(st("waffe_max", 5)):
		return "%s (schon ganz verstärkt)" % w.name
	d.wstufe[key] = s + 1
	markiere(pname)
	return "%s – jetzt +%d" % [w.name, s + 1]


func ist_trank(id: int) -> bool:
	return id > 0 and id < Defs.materials.size() and Defs.materials[id].has("trank")


func trinke(pid: int, id: int) -> void:
	var inv = game._inv_for(pid)
	var p: Node2D = game.players.get(pid)
	if inv == null or p == null or not ist_trank(id) or int(inv.get(id, 0)) <= 0:
		return
	var pname: String = game.peer_names[pid]
	var t: Dictionary = Defs.materials[id].trank
	var c: Vector2 = p.position / CELL - Vector2(0, 5)
	if t.has("heilung"):
		var mh: float = game.max_hp(pname)
		if float(game.hp.get(pname, mh)) >= mh - 0.5:
			game._toast_to(pid, "Du hast schon volles Leben.")
			return
		game._set_hp(pid, minf(mh, float(game.hp[pname]) + float(t.heilung)))
		game.mobs._event(["heilung", c.x, c.y])
	if t.has("mana"):
		if not frei():
			game._toast_to(pid, "Du spürst nichts. Das Mana erwacht erst nach dem ersten besiegten Boss.")
			return
		var d := _d(pname)
		d.mana = minf(mana_max(pname), float(d.mana) + float(t.mana))
		game.mobs._event(["mana_klein", c.x, c.y])
	if t.has("dauer"):
		var werte := {}
		for k in t:
			if k != "dauer":
				werte[k] = t[k]
		_buff(pname, "trank:" + Defs.mat_key(id), float(t.dauer), werte, Defs.mat_name(id))
		game.mobs._event(["zauber", c.x, c.y, 8.0, "#" + Defs.colors[id].to_html(false)])
	if t.has("xp"):
		var tx: Array = D.get("xp", {}).get("trank", [60, 25])
		gib_xp(pid, float(tx[0]) + float(tx[1]) * stufe(pname))
	if t.has("punkt"):
		_d(pname).bonus = int(_d(pname).bonus) + int(t.punkt)
		markiere(pname)
		game.mobs._event(["stufe", c.x, c.y])
		game._toast_to(pid, "Die Schrift leuchtet auf: +1 Fähigkeitspunkt (C).")
	game._pay(inv, {id: 1})
	game._mark_inv(pid)


func _buff(pname: String, quelle: String, dauer: float, werte: Dictionary, name: String) -> void:
	if pname == "":
		return
	if not _buffs.has(pname):
		_buffs[pname] = {}
	_buffs[pname][quelle] = {"ende": _jetzt() + dauer, "werte": werte, "name": name}
	markiere(pname)


func _jetzt() -> float:
	return Time.get_ticks_msec() / 1000.0


## Trank an der Werkbank brauen
func braue(pid: int, key: String) -> void:
	var b: Dictionary = D.get("brauen", {}).get(key, {})
	var inv = game._inv_for(pid)
	var id := Defs.mid(key)
	if b.is_empty() or inv == null or id <= 0:
		return
	if game.tier < int(b.get("ab", 0)) or b.get("mana", false) and not frei():
		return
	var cost := Defs._ids(b.get("kosten", {}), 1)
	var bt: Dictionary = game._beutel(pid)
	if not game._has(bt.pool, cost):
		game._toast_to(pid, "%s: %s." % [Defs.mat_name(id), game.fehlt_text(bt.pool, cost)])
		return
	game._pay(bt.pool, cost)
	game._abrechnen(bt)
	inv[id] = int(inv.get(id, 0)) + 1
	game._toast_to(pid, "%s gebraut." % Defs.mat_name(id))


# ---------------------------------------------------------------- Host: Fähigkeiten lernen

## Warum geht der Rang noch nicht? "" = geht
func sperre(pname: String, figur: String, key: String) -> String:
	var b := baum(figur)
	if not b.has(key):
		return "unbekannt"
	var d: Dictionary = b[key]
	var r := raenge(pname, figur)
	if int(r.get(key, 0)) >= int(d.get("max", 1)):
		return "ganz gelernt"
	if stufe(pname) < int(d.get("ab", 1)):
		return "ab Stufe %d" % int(d.ab)
	var vor := str(d.get("braucht", ""))
	if vor != "" and int(r.get(vor, 0)) <= 0:
		return "braucht %s" % str(b.get(vor, {}).get("name", vor))
	if punkte(pname, figur) <= 0:
		return "kein Punkt frei"
	return ""


func lerne(pid: int, key: String) -> void:
	var pname: String = game.peer_names.get(pid, "")
	var f := _figur(pname)
	if pname == "" or sperre(pname, f, key) != "":
		return
	var r := raenge(pname, f)
	r[key] = int(r.get(key, 0)) + 1
	markiere(pname)
	_neu_leben(pid)


func zuruecksetzen(pid: int) -> void:
	var pname: String = game.peer_names.get(pid, "")
	if pname == "":
		return
	_d(pname).skills[_figur(pname)] = {}
	markiere(pname)
	_neu_leben(pid)
	game._toast_to(pid, "Alle Punkte dieser Figur sind wieder frei.")


## Nach Änderungen an Stufe, Fähigkeiten oder Figur: Lebensbalken anpassen
func _neu_leben(pid: int) -> void:
	var pname: String = game.peer_names.get(pid, "")
	var p: Node2D = game.players.get(pid)
	if p == null:
		return
	var mh: float = game.max_hp(pname)
	p.max_hp = mh
	if float(game.hp.get(pname, mh)) > mh:
		game._set_hp(pid, mh)
	var d := _d(pname)
	d.mana = minf(float(d.mana), mana_max(pname))


func figur_gewechselt(pid: int) -> void:
	markiere(game.peer_names.get(pid, ""))
	_neu_leben(pid)


# ---------------------------------------------------------------- Host: Zaubern

func wirke(pid: int, key: String, aim: Vector2) -> void:
	var pname: String = game.peer_names.get(pid, "")
	var p: Node2D = game.players.get(pid)
	if pname == "" or p == null or p.sleeping_bed != 0:
		return
	var b := baum(p.figur)
	var d: Dictionary = b.get(key, {})
	var rang := int(raenge(pname).get(key, 0))
	if d.is_empty() or str(d.get("typ", "")) != "aktiv" or rang <= 0:
		return
	if not frei():
		game._toast_to(pid, "Noch kein Mana. Es erwacht, wenn ihr den ersten Boss besiegt.")
		return
	var jetzt := _jetzt()
	var bereit := float(_cd.get(pname, {}).get(key, 0.0))
	if jetzt < bereit - 0.05:
		return
	var md := _d(pname)
	var kosten := float(d.get("mana", 0))
	if float(md.mana) < kosten:
		game._toast_to(pid, "Zu wenig Mana für %s." % d.name)
		return
	md.mana = float(md.mana) - kosten
	if not _cd.has(pname):
		_cd[pname] = {}
	_cd[pname][key] = jetzt + float(d.get("abkling", 1.0))
	markiere(pname)
	var w := skill_werte(d, rang)
	var mal := mal_schaden(pname, "zauber")
	var c: Vector2 = p.position / CELL - Vector2(0, 4)
	var farbe := str(w.get("farbe", D.get("farben", {}).get(p.figur, _farbe(p.figur))))
	match str(d.get("art", "")):
		"nova":
			_welle(c, float(w.get("radius", 24)), float(w.get("schaden", 10)) * mal, float(w.get("stoss", 2.0)), pid, farbe)
		"geschoss":
			_geschoss(p, aim / CELL, w, mal, pid)
		"heilen":
			var r := float(w.get("radius", 60))
			for q in game.players:
				var qc: Vector2 = game.players[q].position / CELL
				if qc.distance_to(c) > r:
					continue
				var qn: String = game.peer_names.get(q, "")
				var mh: float = game.max_hp(qn)
				game._set_hp(q, minf(mh, float(game.hp.get(qn, mh)) + float(w.get("heilung", 20))))
				game.mobs._event(["heilung", qc.x, qc.y - 5.0])
			game.mobs._event(["zauber", c.x, c.y, r, farbe])
		"fessel":
			var r := float(w.get("radius", 30))
			for m in game.mobs.list:
				var s := float(game.mobs.def(m).get("size", 6))
				var mc := Vector2(m.x, m.y - s * 0.5)
				if mc.distance_to(c) > r + s * 0.5:
					continue
				if not m.has("boss"):
					m.root = maxi(int(m.get("root", 0)), int(float(w.get("dauer", 2)) * 60.0 * (0.5 if s >= 12.0 else 1.0)))
					m.root_bonus = maxf(float(m.get("root_bonus", 0.0)), 0.25)
				game.mobs.hurt(m, float(w.get("schaden", 0)) * mal, 0.0, pid)
				game.mobs._event(["fessel", m.x, m.y, s])
			game.mobs._event(["zauber", c.x, c.y, r, farbe])
		"schild", "rausch":
			var r := float(w.get("radius", 0))
			var werte := {}
			for k in ["schutz", "schaden", "angriffstempo", "tempo"]:
				if w.has(k):
					werte[k] = float(w[k])
			for q in game.players:
				var qc: Vector2 = game.players[q].position / CELL
				if q != pid and (r <= 0.0 or qc.distance_to(c) > r):
					continue
				_buff(game.peer_names.get(q, ""), "skill:" + key, float(w.get("dauer", 5)), werte, str(d.name))
				game.mobs._event(["schild" if str(d.art) == "schild" else "zauber", qc.x, qc.y - 4.0, 8.0, farbe])
			if r > 0.0:
				game.mobs._event(["zauber", c.x, c.y, r, farbe])
		"sprung":
			var dir := (aim / CELL - c).normalized()
			if dir == Vector2.ZERO:
				dir = Vector2.RIGHT
			_welle(c + dir * 8.0, float(w.get("radius", 16)), float(w.get("schaden", 8)) * mal, float(w.get("stoss", 2.0)), pid, farbe)
			var v := (-dir if int(w.get("rueckwaerts", 0)) == 1 else dir) * float(w.get("kraft", 400))
			v.y = minf(v.y, -140.0)
			if pid == 1:
				game.rx_sprung(v)
			else:
				game.rpc_id(pid, "rx_sprung", v)


func _farbe(figur: String) -> String:
	return {"rissling": "#4fe6f0", "goldi": "#ffd75a", "wurzelbert": "#9ad05a", "schaelbert": "#b48cff", "basalt": "#d0a878"}.get(figur, "#7ff6ff")


## Welle um einen Punkt: Schaden und Stoß, große Gegner fliegen weniger weit
func _welle(c: Vector2, r: float, dmg: float, push: float, pid: int, farbe: String) -> void:
	for m in game.mobs.list:
		var sz := float(game.mobs.def(m).get("size", 6))
		var dist := Vector2(m.x, m.y - sz * 0.5).distance_to(c)
		if dist < r + sz * 0.5:
			game.mobs.hurt(m, dmg, signf(m.x - c.x) * push * (1.0 if sz < 12.0 else 0.5), pid)
			if not m.has("boss"):
				m.vy = minf(m.vy, -1.2 * push / 2.0)
	game.mobs._event(["zauber", c.x, c.y, r, farbe])


func _geschoss(p: Node2D, aim: Vector2, w: Dictionary, mal: float, pid: int) -> void:
	var origin: Vector2 = p.hand_pos() / CELL
	var dir := (aim - origin).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	var bild = w.get("bild", -4)
	var mat := Defs.mid(str(bild)) if bild is String else int(bild)
	var n := int(w.get("anzahl", 1))
	var spread := deg_to_rad(float(w.get("streuung", 2)))
	var spd := float(w.get("tempo", 6))
	for k in n:
		var a := 0.0 if n == 1 else lerpf(-spread * 0.5, spread * 0.5, float(k) / (n - 1)) + randf_range(-0.03, 0.03)
		var v := dir.rotated(a) * spd * randf_range(0.95, 1.05)
		game.mobs.shots.append({"x": origin.x + dir.x * 3.0, "y": origin.y + dir.y * 3.0, "vx": v.x, "vy": v.y,
			"g": float(w.get("schwere", 0.0)), "dmg": float(w.get("schaden", 10)) * mal, "mat": mat, "zauber": true,
			"blast": float(w.get("explosion", 0)), "life": 240, "by": pid, "pierce": int(w.get("durchschlag", 0)), "hits": []})


## Waffe mit mana_statt: Mana zahlen, wenn es geht
func zahle_mana(pid: int, n: float) -> bool:
	var pname: String = game.peer_names.get(pid, "")
	if pname == "" or not frei():
		return false
	var d := _d(pname)
	if float(d.mana) < n:
		return false
	d.mana = float(d.mana) - n
	markiere(pname)
	return true


## Entwicklerfenster (F9)
func teste_mana() -> void:
	_test_frei = true


func teste_traenke() -> void:
	var inv = game._inv_for(1)
	if inv == null:
		return
	for m in Defs.materials:
		if m.has("trank"):
			inv[Defs.mid(m.key)] = int(inv.get(Defs.mid(m.key), 0)) + 3
	game._mark_inv(1)


# ---------------------------------------------------------------- Host: Takt, Speichern, Senden

func tick() -> void:
	_t += 1
	if _t % 30 != 0:
		return
	var jetzt := _jetzt()
	var f := 1 if frei() else 0
	if _frei_stand == 0 and f == 1:
		_erwacht()
	_frei_stand = f
	if game.players.has(1) and (_test_xp > 0 or not _test_lerne.is_empty() or _test_trank != ""):
		gib_xp(1, _test_xp)
		_test_xp = 0
		for k in _test_lerne:
			for n in 3:
				lerne(1, str(k).strip_edges())
		_test_lerne = []
		_d(game.peer_names[1]).mana = mana_max(game.peer_names[1])
		if _test_trank != "":
			var inv = game._inv_for(1)
			for k in _test_trank.split(","):
				if Defs.mid(k) > 0:
					inv[Defs.mid(k)] = int(inv.get(Defs.mid(k), 0)) + 3
			game._mark_inv(1)
			_test_trank = ""
	for pid in _bekannt.keys():
		if not game.players.has(pid):
			_bekannt.erase(pid)
	for pid in game.players:
		var pname: String = game.peer_names.get(pid, "")
		if pname == "":
			continue
		if not _bekannt.has(pid):
			_bekannt[pid] = true
			markiere(pname)
			_neu_leben(pid)
		var d := _d(pname)
		if frei():
			var mm := mana_max(pname)
			if float(d.mana) < mm:
				d.mana = minf(mm, float(d.mana) + st("mana_regen", 1.2) * 0.5 * (1.0 + wert(pname, "manaregen")))
				markiere(pname)
		var bs: Dictionary = _buffs.get(pname, {})
		for q in bs.keys():
			if jetzt >= float(bs[q].ende):
				bs.erase(q)
				markiere(pname)
		var cd: Dictionary = _cd.get(pname, {})
		for q in cd.keys():
			if jetzt >= float(cd[q]):
				cd.erase(q)
				markiere(pname)
	for pname in _dirty.keys():
		var pid := _pid(pname)
		if pid != 0:
			_sende(pid)
	_dirty.clear()


func _sende(pid: int) -> void:
	var pname: String = game.peer_names[pid]
	var p: Node2D = game.players.get(pid)
	var f: String = p.figur if p else ""
	var jetzt := _jetzt()
	var bs := {}
	for q in _buffs.get(pname, {}):
		var b: Dictionary = _buffs[pname][q]
		bs[q] = [float(b.ende) - jetzt, b.name, b.werte]
	var cd := {}
	for q in _cd.get(pname, {}):
		cd[q] = float(_cd[pname][q]) - jetzt
	var d := _d(pname)
	var st_ := stufe_aus(int(d.xp))
	var out := {"xp": int(d.xp), "stufe": st_[0], "in": st_[1], "bis": st_[2], "punkte": punkte(pname, f), "figur": f,
		"raenge": raenge(pname, f).duplicate(), "mana": float(d.mana), "mana_max": mana_max(pname), "frei": frei(),
		"leben": leben(pname), "buffs": bs, "cd": cd, "wstufe": d.wstufe.duplicate(),
		"tempo": wert(pname, "tempo"), "angriffstempo": wert(pname, "angriffstempo")}
	if p:
		p.max_hp = game.max_hp(pname)
		p.stufe = st_[0]
	if pid == 1:
		rx(out)
	else:
		game.rpc_id(pid, "rx_held", out)


func alle_senden() -> void:
	for pid in game.players:
		markiere(game.peer_names.get(pid, ""))


func stand() -> Dictionary:
	return daten.duplicate(true)


func lade(d: Dictionary) -> void:
	daten = d.duplicate(true)
	_buffs = {}
	_cd = {}
	_bekannt = {}
	_frei_stand = -1


# ---------------------------------------------------------------- Client: eigener Stand

func rx(d: Dictionary) -> void:
	var cd := {}
	var jetzt := _jetzt()
	for k in d.get("cd", {}):
		cd[k] = jetzt + float(d.cd[k])
	var bs := {}
	for k in d.get("buffs", {}):
		bs[k] = [jetzt + float(d.buffs[k][0]), d.buffs[k][1], d.buffs[k][2]]
	mein = d.duplicate()
	mein.cd = cd
	mein.buffs = bs
	if game.local:
		game.local.max_hp = game.max_hp()
		game.local.stufe = int(d.get("stufe", 1))
	if _test_fenster != "" and game.initialized:
		if _test_fenster == "held":
			game.hud.heldfenster.toggle()
		elif _test_fenster == "werkbank":
			if game.is_host and not game.an_werkbank(game.local.position):
				var c: Vector2 = game.local.position / CELL
				game.machines.create("werkbank", int(c.x) + 3, int(c.y) - int(Defs.machines["werkbank"].h), 1, 0)
			game.hud.toggle_craft()
		_test_fenster = ""


func mein_wert(key: String) -> float:
	return float(mein.get(key, 0.0))


func mein_rang(key: String) -> int:
	return int(mein.get("raenge", {}).get(key, 0))


## Restliche Abklingzeit in Sekunden
func mein_cd(key: String) -> float:
	return maxf(0.0, float(mein.get("cd", {}).get(key, 0.0)) - _jetzt())


func mein_frei() -> bool:
	return bool(mein.get("frei", false))


## Kann die Fähigkeit gerade gewirkt werden? (nur Anzeige, der Host prüft selbst)
func mein_bereit(key: String) -> bool:
	var d := skill_def(key)
	return mein_frei() and mein_rang(key) > 0 and mein_cd(key) <= 0.0 and float(mein.get("mana", 0.0)) >= float(d.get("mana", 0))


## Laufende Wirkungen: [[Name, Rest in s]]
func meine_buffs() -> Array:
	var out: Array = []
	var jetzt := _jetzt()
	for k in mein.get("buffs", {}):
		var b: Array = mein.buffs[k]
		if float(b[0]) > jetzt:
			out.append([str(b[1]), float(b[0]) - jetzt])
	return out


func waffen_name(key: String) -> String:
	var n: String = Defs.weapons.get(key, {}).get("name", key)
	var s := int(mein.get("wstufe", {}).get(key, 0))
	return n + (" +%d" % s if s > 0 else "")


## Fähigkeit auf der Leiste benutzt
func wirke_lokal(key: String) -> void:
	var d := skill_def(key)
	if d.is_empty():
		return
	if str(d.get("typ", "")) != "aktiv":
		game.hud.toast("%s wirkt von selbst." % d.name, 2.0)
		return
	if not mein_frei():
		game.hud.toast("Noch kein Mana. Es erwacht, wenn ihr den ersten Boss besiegt.", 3.0)
		return
	if mein_rang(key) <= 0:
		game.hud.toast("%s hast du noch nicht gelernt (C)." % d.name, 2.0)
		return
	if mein_cd(key) > 0.0:
		game.hud.toast("%s: noch %.0f s" % [d.name, ceilf(mein_cd(key))], 1.2)
		return
	if float(mein.get("mana", 0.0)) < float(d.get("mana", 0)):
		game.hud.toast("Zu wenig Mana.", 1.2)
		return
	game._send("req_wirke", [key, game.aim_pos()])
