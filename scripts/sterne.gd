extends Node2D
## Sternenzeit (Regelwerk 5): Rakete, Schälmond, Frostling und Frachtrampen.
## Gerechnet wird immer nur eine Welt. Die anderen liegen gepackt in "welten" (gleicher Aufbau wie im Spielstand).
## Während niemand dort ist, stehen sie still, bis auf versiegelte Werke, die nichts von außen brauchen: Was so ein
## Werk an Frachtrampen und Lagertruhen abgibt, läuft mit der gemessenen Menge pro Minute weiter.

const WorldGen := preload("res://scripts/worldgen.gd")
const CELL := 2
const W := 2048                # Größe der fremden Welten
const H := 512
const START := 420             # Ticks vom Knopfdruck bis zum Abflug
const STEIGT := 180            # davon hebt die Rakete sichtbar ab
const BAU := {"platte": 200, "manalinse": 60, "batterie": 40, "treibstoff": 200}
const TANK := "treibstoff"     # nur der Treibstoff wird verbraucht, das Schiff bleibt. Er reicht hin und zurück.
const LAGER := 4000            # so viel eines Materials wartet höchstens auf einer Frachtstrecke
const PUFFER := 120            # Frachtrampe
const TAKT := 240              # Ticks zwischen zwei Kapseln
const WARM := {"heizung": 40.0, "kessel": 26.0, "managlut": 30.0, "generator": 16.0, "ofen": 16.0, "eofen": 16.0, "giesserei": 16.0}
const PLANETEN := {
	"heimat": {"name": "Heimat", "karte": 3, "text": "Hier steht die Mutterpotato."},
	"mond": {"name": "Schälmond", "karte": 10, "nach": "zum Schälmond", "text": "Kaum Schwerkraft: Loses fällt langsam, Werfer schießen weit. Hier gibt es Mondstaub für Linsen.", "ankunft": "Der Schälmond! Alles fällt hier langsam, und du springst haushoch. Mondstaub liegt überall."},
	"frost": {"name": "Frostling", "karte": 11, "nach": "nach Frostling", "text": "Wasser gefriert, Rohre auch, wenn nichts sie wärmt. Hier gibt es Kälteeis für Spulen.", "ankunft": "Frostling! Wasser und Rohre gefrieren, wenn nichts in der Nähe sie wärmt."},
}

var game: Node2D
var ort := "heimat"
var welten := {}               # Ort -> gepackte Welt
var vorrat := {}               # "von>nach" -> {Material-Key: Anzahl}
var besucht := {}              # Ort -> true
var warte := {}                # Gäste, die die neue Welt noch laden
var abflug := 0                # Ticks bis zum Abflug (bei allen gezählt)
var _ziel := ""
var _rakete := 0               # Maschinen-ID der startenden Rakete
var _t := 0
var _warm_bis := {}            # Maschinen-ID -> Tick, bis zu dem sie noch wärmt
var _decke: ColorRect
var _schild: Label
var _dunkel := 0.0
var _teil := 0.0


func _ready() -> void:
	z_index = 4
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var ebene := CanvasLayer.new()
	ebene.layer = 60
	add_child(ebene)
	_decke = ColorRect.new()
	_decke.color = Color("#0d0a1c", 0.0)
	_decke.set_anchors_preset(Control.PRESET_FULL_RECT)
	_decke.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ebene.add_child(_decke)
	_schild = Label.new()
	_schild.set_anchors_preset(Control.PRESET_FULL_RECT)
	_schild.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_schild.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_schild.add_theme_font_size_override("font_size", 30)
	_schild.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_schild.modulate.a = 0.0
	ebene.add_child(_schild)


func neu() -> bool:
	return game.evo.regeln >= 5


func daheim() -> bool:
	return ort == "heimat"


func name_von(o: String) -> String:
	return str(PLANETEN.get(o, {}).get("name", o))


static func karte_zu_ort(karte: int) -> String:
	for k in PLANETEN:
		if int(PLANETEN[k].karte) == karte:
			return k
	return "heimat"


# ---------------------------------------------------------------- Host, jeder Tick

func tick() -> void:
	if not neu():
		return
	_t += 1
	if abflug > 0:
		abflug -= 1
		if not game.machines.list.has(_rakete):
			abflug = 0
			_melde_abflug()
			game._broadcast_toast("Start abgebrochen: Die Rakete ist weg.")
		elif abflug == 0:
			_fliege()
			return
	for m in game.machines.list.values():
		if m.beh == "fracht":
			_fracht(m)
		elif m.beh == "rakete" and _t % 60 == 0:
			m.zu = not game.mana.himmel(m.x, m.y, m.w)
	if _t % 60 == 0:
		_ferne()
	if game.world.frost:
		if _t % 30 == 0:
			_waerme()
		if _t % 6 == 0:
			_tauen()
	if _t % 90 == 0:
		for peer in game.ready_peers:
			game.rpc_id(peer, "rx_sterne", bild())


# ---------------------------------------------------------------- Frachtrampen

func _auf_strecke(strecke: String, mat: String) -> int:
	return int(vorrat.get(strecke, {}).get(mat, 0))


func _lege(strecke: String, mat: String, n: int) -> int:
	if not vorrat.has(strecke):
		vorrat[strecke] = {}
	var passt := mini(n, LAGER - _auf_strecke(strecke, mat))
	if passt > 0:
		vorrat[strecke][mat] = _auf_strecke(strecke, mat) + passt
	return maxi(0, passt)


## Sender: alle vier Sekunden eine Kapsel. Empfänger: ein Teil alle zwei Ticks, solange etwas auf der Strecke liegt.
func _fracht(m: Dictionary) -> void:
	m.timer += 1
	m.prog = maxi(0, int(m.prog) - 1)
	if m.timer % 60 == 0:
		m.zu = not game.mana.himmel(m.x, m.y, m.w)
	if m.get("zu", false) or not game.strom.darf(m):
		return
	var o := str(m.cfg.get("ort", ""))
	if o == ort or not PLANETEN.has(o):
		return
	if m.cfg.get("auf", true):
		if m.n <= 0 or m.timer % TAKT != 0:
			return
		var weg := 0
		for mat in m.buf.keys():
			var n := _lege(ort + ">" + o, Defs.mat_key(mat), int(m.buf[mat]))
			for k in n:
				game.machines._take(m, mat)
				game.fabrik.raus(m)
			weg += n
		m.voll = weg == 0
		if weg > 0:
			m.prog = 100
		return
	# empfangen
	if m.n < 40 and m.timer % 30 == 0:
		var strecke := o + ">" + ort
		var holt := 60
		for mat in vorrat.get(strecke, {}).keys():
			var id := Defs.mid(mat)
			var n := mini(holt, int(vorrat[strecke][mat]))
			vorrat[strecke][mat] -= n
			if vorrat[strecke][mat] <= 0:
				vorrat[strecke].erase(mat)
			if id > 0 and n > 0:
				m.buf[id] = int(m.buf.get(id, 0)) + n
				m.n += n
				holt -= n
			if holt <= 0:
				break
		if holt < 60 and m.prog <= 0:
			m.prog = 100
	if m.n > 0 and m.timer % 2 == 0:
		var mat: int = game.machines._first(m.buf)
		if mat >= 0 and game.world.try_output(m.x + m.w if m.dir > 0 else m.x - 1, m.y + m.h - 2, mat, m.id):
			game.machines._take(m, mat)
			game.fabrik.raus(m)


func fracht_warn(m: Dictionary) -> int:
	if m.get("zu", false):
		return 11
	return 14 if m.cfg.get("auf", true) and m.get("voll", false) and m.n > 0 else 0


func fracht_text(m: Dictionary) -> String:
	var o := str(m.cfg.get("ort", "mond"))
	var sendet: bool = m.cfg.get("auf", true)
	var strecke := ort + ">" + o if sendet else o + ">" + ort
	var t := "[b]%s %s[/b]" % ["Wartet auf Abholung für" if sendet else "Wartet auf der Strecke von", name_von(o)]
	var d: Dictionary = vorrat.get(strecke, {})
	if d.is_empty():
		t += "\nNichts."
	for k in d:
		t += "\n%s %d / %d" % [Defs.mat_name(Defs.mid(k)), int(d[k]), LAGER]
	if sendet:
		t += "\n[color=#bbb]Ist das Werk davor versiegelt und braucht nichts von außen, liefert es auch, wenn ihr weg seid. Dafür muss es die Rampe direkt beschicken.[/color]"
	return t


# ---------------------------------------------------------------- Rakete

func rakete_nimmt(m: Dictionary, mat: int) -> bool:
	var k := Defs.mat_key(mat)
	return daheim() and BAU.has(k) and int(m.buf.get(mat, 0)) < int(BAU[k])


func fertig(m: Dictionary) -> float:
	if not daheim():
		return 1.0             # der Treibstoff für den Rückweg ist an Bord
	if Defs.frei_bauen:
		return 1.0
	var f := 0.0
	for k in BAU:
		f += minf(1.0, float(m.buf.get(Defs.mid(k), 0)) / BAU[k])
	return f / BAU.size()


func rakete_text(m: Dictionary) -> String:
	if abflug > 0:
		return "[b]Abflug in %d Sekunden.[/b]" % ceili(abflug / 60.0)
	if not daheim():
		return "Der Treibstoff für den Rückweg ist an Bord."
	if Defs.frei_bauen:
		return "[b]Rakete: startklar[/b] (kostenloses Bauen)"
	var t := "[b]Rakete: %d %% bereit[/b]" % int(fertig(m) * 100.0)
	for k in BAU:
		var da := int(m.buf.get(Defs.mid(k), 0))
		t += "\n[color=%s]%s %d / %d[/color]" % ["#7fd16b" if da >= BAU[k] else "#ffffff", Defs.mat_name(Defs.mid(k)), da, BAU[k]]
	return t + "\n[color=#bbb]Jeder Flug kostet nur den Treibstoff. Was ihr in der Tasche habt, fliegt mit. Hier steht solange alles still, nur versiegelte Werke laufen weiter.[/color]"


## Aus der Tasche eines Spielers beladen
func belade(m: Dictionary, pid: int) -> void:
	var inv = game._inv_for(pid)
	if inv == null:
		return
	for k in BAU:
		var mat := Defs.mid(k)
		while int(inv.get(mat, 0)) > 0 and rakete_nimmt(m, mat):
			game._pay(inv, {mat: 1})
			m.buf[mat] = int(m.buf.get(mat, 0)) + 1
			m.n += 1
	game._mark_inv(pid)


## Wohin geht es von hier?
func ziele() -> Array:
	return ["mond", "frost"] if daheim() else ["heimat"]


func starte(m: Dictionary, nach: String, pid: int) -> void:
	if not neu() or abflug > 0 or not nach in ziele():
		return
	if fertig(m) < 1.0:
		game._toast_to(pid, "Die Rakete ist noch nicht bereit.")
		return
	if not game.mana.himmel(m.x, m.y, m.w):
		game._toast_to(pid, "Über der Rakete ist kein freier Himmel.")
		return
	_rakete = m.id
	_ziel = nach
	abflug = START
	_melde_abflug()
	game._broadcast_toast("%s startet die Rakete %s. In sieben Sekunden fliegen alle mit." % [game.peer_names.get(pid, "Jemand"), PLANETEN[nach].get("nach", "nach Hause")])


func _melde_abflug() -> void:
	for peer in game.ready_peers:
		game.rpc_id(peer, "rx_abflug", _rakete, _ziel, abflug)


func _fliege() -> void:
	var m: Dictionary = game.machines.list[_rakete]
	if daheim():
		var tank := Defs.mid(TANK)
		var n := int(m.buf.get(tank, 0))
		m.buf.erase(tank)
		m.n = maxi(0, m.n - n)
		game.fabrik.verbraucht(tank, n)
	reise(_ziel)


## Die ganze Gruppe wechselt die Welt (nur Host)
func reise(nach: String) -> void:
	game.hud.close_windows()
	game.hud.close_config()
	game.set_tool("")
	welten[ort] = _packe()
	ort = nach
	_warm_bis = {}
	game.mobs.list.clear()
	game.mobs.shots.clear()
	game.world.apply_flying(PackedByteArray())
	game.builder.vergiss()
	game.machines.ghost = {}
	if welten.has(nach):
		var d: Dictionary = welten[nach]
		welten.erase(nach)
		game.lade_welt(d)
		_nachholen(d)
	else:
		_erschaffe(nach)
	game._recompute_unlocks()
	game._build_background()
	# alle neben die Rakete stellen
	var platz := Vector2(game.spawn)
	for m in game.machines.list.values():
		if m.beh == "rakete":
			platz = Vector2(m.x + 4, m.y)
	for pid in game.players:
		var p: Node2D = game.players[pid]
		p.sleeping_bed = 0
		p.release_roots()
		p.position = platz * CELL - Vector2(0, 1)
		p.target = p.position
	game.rx_respawn(platz * CELL - Vector2(0, 1), "")
	game.world.net_dirty.fill(0)
	for peer in game.ready_peers:
		warte[peer] = true
		game.rpc_id(peer, "rx_init", game.init_daten(peer, true))
	if not besucht.has(nach) and nach != "heimat":
		besucht[nach] = true
		game._broadcast_toast(PLANETEN[nach].ankunft)
	else:
		game._broadcast_toast("Willkommen zurück!" if daheim() else "Gelandet: %s" % name_von(nach))
	game.save_game(true)


## Neue Welt: Gelände, Adern, Truhen und der Landeplatz mit der Rakete
func _erschaffe(nach: String) -> void:
	var s: int = game.seed_value + int(PLANETEN[nach].karte) * 1000
	game.machines.list.clear()
	if game.world.W == W and game.world.H == H:
		game.world.init_empty()
	else:
		game._apply_world_size(W, H)          # legt dabei schon alles leer an
	game.map_version = int(PLANETEN[nach].karte)
	var info: Dictionary = WorldGen.planet(game.world, game.map_version, s)
	game.spawn = info.spawn
	game.stumps = []
	game.beds = {}
	game.lade_teile({})
	game.fabrik.lege_adern(s)
	var rng := RandomNumberGenerator.new()
	rng.seed = s + 17
	for c in info.chests:
		game._fill_chest(game.machines.create("truhe", c.x, c.y, 1, 0), int(c.tier), rng)
	game.machines.create("rakete", game.spawn.x - 13, game.spawn.y - int(Defs.machines["rakete"].h), 1, 0)
	game.world.mark_all_dirty()


# ---------------------------------------------------------------- Welten, in denen gerade niemand ist

func _packe() -> Dictionary:
	var d: Dictionary = game.welt_stand()
	d.fluss = []               # [Ort, Material, Teile pro Minute] an Frachtrampen
	d.truhen = []              # [Maschine, Material, Teile pro Minute] in Lagertruhen
	d.weg = game.play_t
	var list: Dictionary = game.machines.list
	for g in game.siegel.gruppen.values():
		if not g.rein.is_empty() or g.f <= 0.0:
			continue
		var zehrt := false
		for id in g.lager:
			for mat in g.lager[id]:
				zehrt = zehrt or g.lager[id][mat] < 0.0
		if zehrt:
			continue
		for id in g.lager:
			for mat in g.lager[id]:
				d.truhen.append([id, Defs.mat_key(mat), g.lager[id][mat] * g.f])
		for p in g.raus:
			var z: Dictionary = list.get(p[1], {})
			if z.is_empty():
				continue
			if z.beh == "fracht" and z.cfg.get("auf", true) and not z.get("zu", false):
				d.fluss.append([str(z.cfg.ort), Defs.mat_key(p[4]), p[5] * g.f, 0.0])
			elif z.beh == "lager":
				d.truhen.append([z.id, Defs.mat_key(p[4]), p[5] * g.f])
	return d


func _ferne() -> void:
	for o in welten:
		for f in welten[o].get("fluss", []):
			f[3] += f[2] / 60.0
			var n := int(f[3])
			f[3] -= n
			if n > 0:
				_lege(o + ">" + str(f[0]), str(f[1]), n)


## Zurück in einer Welt: Lagertruhen bekommen, was ihre versiegelten Werke inzwischen gemacht haben
func _nachholen(d: Dictionary) -> void:
	var minuten := maxf(0.0, (game.play_t - float(d.get("weg", game.play_t))) / 60.0)
	for q in d.get("truhen", []):
		var m: Dictionary = game.machines.list.get(q[0], {})
		var mat := Defs.mid(str(q[1]))
		if m.is_empty() or mat <= 0:
			continue
		var n := mini(int(float(q[2]) * minuten), int(game.machines.buffer(m, 3000)) - int(m.n))
		if n > 0:
			m.buf[mat] = int(m.buf.get(mat, 0)) + n
			m.n += n


# ---------------------------------------------------------------- Frostling: Wärme

func _heizt(m: Dictionary) -> bool:
	match str(m.type):
		"heizung", "generator":
			return float(m.get("kraft", 0.0)) >= 0.5 and game.strom.darf(m)
		"managlut":
			return float(m.get("kraft", 0.0)) > 0.0
	return int(m.prog) > 0 or int(m.get("sg", 0)) > 0


func _waerme() -> void:
	var q: Array = []
	for m in game.machines.list.values():
		if not WARM.has(m.type):
			continue
		if _heizt(m):
			_warm_bis[m.id] = _t + 300
		if int(_warm_bis.get(m.id, 0)) > _t:
			q.append([m.x + m.w * 0.5, m.y + m.h * 0.5, WARM[m.type]])
	game.world.waerme = q


## Ist die ganze Maschine im Warmen? Lange Rohre an beiden Enden und in der Mitte
func warm(m: Dictionary) -> bool:
	var w: Node2D = game.world
	return w.ist_warm(m.x, m.y) and w.ist_warm(m.x + m.w - 1, m.y + m.h - 1) and w.ist_warm(m.x + m.w / 2, m.y + m.h / 2)


## Heizungen schmelzen Eis und Schnee um sich herum zu Wasser, auch den Boden unter den Füßen
func _tauen() -> void:
	var w: Node2D = game.world
	for m in game.machines.list.values():
		if m.beh != "heizung" or not _heizt(m):
			continue
		m.mv = w.tick
		for k in 4:
			var p := Vector2(m.x + m.w * 0.5, m.y + m.h * 0.5) + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * WARM.heizung * 0.6
			var mat: int = w.get_mat(int(p.x), int(p.y))
			if mat == w._ICE or mat == w._SNOW:
				w.set_cell(int(p.x), int(p.y), w._WATER)


# ---------------------------------------------------------------- Netz, Speichern

func bild() -> Dictionary:
	return {"ort": ort, "vorrat": vorrat, "besucht": besucht}


func empfange(d: Dictionary) -> void:
	ort = str(d.get("ort", "heimat"))
	vorrat = d.get("vorrat", {})
	besucht = d.get("besucht", {})


func stand() -> Dictionary:
	return {"ort": ort, "welten": welten, "vorrat": vorrat, "besucht": besucht}


func lade(d: Dictionary) -> void:
	ort = str(d.get("ort", "heimat"))
	welten = Dictionary(d.get("welten", {})).duplicate(true)
	vorrat = Dictionary(d.get("vorrat", {})).duplicate(true)
	besucht = Dictionary(d.get("besucht", {})).duplicate()
	abflug = 0
	_warm_bis = {}


# ---------------------------------------------------------------- Zeichnen

func _process(dt: float) -> void:
	if game.local == null or not neu():
		return
	if not game.is_host and abflug > 0:
		_teil += dt * 60.0
		abflug = maxi(1, abflug - int(_teil))        # bei 1 wartet der Gast im Dunkeln auf die neue Welt
		_teil -= int(_teil)
	var soll := 1.0 if abflug > 0 and abflug < 50 else 0.0
	_dunkel = move_toward(_dunkel, soll, dt * (1.5 if soll > 0.0 else 0.8))
	_decke.color.a = _dunkel
	_schild.modulate.a = _dunkel
	if soll > 0.0:
		_schild.text = "Flug %s …" % PLANETEN.get(_ziel, {}).get("nach", "nach Hause")
	queue_redraw()


func _draw() -> void:
	if game.local == null or not neu():
		return
	var t := Time.get_ticks_msec() / 1000.0
	var me: Vector2 = game.local.position
	for m in game.machines.list.values():
		if absf(m.x * CELL - me.x) > 1300.0:
			continue
		if m.beh == "rakete":
			_schiff(m, t)
		elif m.beh == "fracht":
			_kapsel(m, t)
		elif m.beh == "heizung" and float(m.get("kraft", 0.0)) >= 0.5:
			var c := Vector2(m.x + m.w * 0.5, m.y + m.h * 0.5) * CELL
			for k in 3:
				draw_circle(c, 12.0 + k * 7.0 + sin(t * 2.0 + k) * 2.0, Color("#ff9a4a", 0.07))


func _schiff(m: Dictionary, t: float) -> void:
	var tex: Texture2D = Icons.art("bau_schiff")
	if tex == null:
		return
	var fuss := Vector2(m.x + m.w * 0.5, m.y + 0.6) * CELL
	var gr := Vector2(44, 88)
	var f := fertig(m)
	if f < 1.0:
		if f > 0.0:
			var g := tex.get_size()
			draw_texture_rect(tex, Rect2(fuss + Vector2(-22, 2 - gr.y), gr), false, Color(0.45, 0.8, 1.0, 0.22))
			draw_texture_rect_region(tex, Rect2(fuss + Vector2(-22, 2.0 - gr.y * f), Vector2(gr.x, gr.y * f)), Rect2(0, g.y * (1.0 - f), g.x, g.y * f))
		return
	var o := fuss
	if abflug > 0 and m.id == _rakete:
		var p := clampf(1.0 - abflug / float(STEIGT), 0.0, 1.0)
		o -= Vector2(sin(t * 47.0) * 0.5, p * p * 900.0)
		for k in 14:
			var h := fmod(t * 3.0 + k / 14.0, 1.0)
			var stark := 1.0 if abflug < STEIGT + 60 else 0.35
			draw_circle(o + Vector2(sin(k * 2.4 + t * 9.0) * 4.0 * h, h * 46.0 * stark), 7.0 * (1.0 - h * 0.6) * stark, Color("#ffe27a").lerp(Color("#ff5a2a"), h) * Color(1, 1, 1, 1.0 - h))
		for k in 16:
			var h := fmod(t * 0.8 + k / 16.0, 1.0)
			draw_circle(fuss + Vector2((-1.0 if k % 2 else 1.0) * h * 80.0, -h * 14.0), 4.0 + h * 13.0, Color(1, 1, 1, 0.45 * (1.0 - h)))
	draw_texture_rect(tex, Rect2(o + Vector2(-22, 2 - gr.y), gr), false)


func _kapsel(m: Dictionary, t: float) -> void:
	var tex: Texture2D = Icons.art("bau_kapsel")
	if tex == null:
		return
	var fuss := Vector2(m.x + m.w * 0.5, m.y + 5.4) * CELL
	var auf: bool = m.cfg.get("auf", true)
	var y := 0.0
	if int(m.prog) > 0:
		var p: float = 1.0 - m.prog / 100.0
		if not auf:
			p = 1.0 - p
		y = p * p * 420.0
		for k in 6:
			var h := fmod(t * 3.0 + k / 6.0, 1.0)
			draw_circle(fuss - Vector2(0, y) + Vector2(0, h * 14.0), 2.4 * (1.0 - h * 0.6), Color("#8ff4fa", 1.0 - h))
	elif auf and m.n <= 0:
		return
	draw_texture_rect(tex, Rect2(fuss + Vector2(-6, -13 - y), Vector2(12, 14)), false)
