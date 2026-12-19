extends Node2D
## Spielszene: verbindet Welt, Maschinen, Spieler, HUD und Netzwerk.
##
## Netzmodell: Der Host (Peer 1) simuliert alles. Clients schicken Anfragen (req_*),
## der Host antwortet mit Änderungen (rx_*): geänderte Chunks, fliegende Teilchen,
## Maschinen, Inventar, Fortschritt. Im Einzelspieler ist man einfach Host ohne Mitspieler.

const WorldScript := preload("res://scripts/world.gd")
const MachinesScript := preload("res://scripts/machines.gd")
const PlayerScript := preload("res://scripts/player.gd")
const HudScript := preload("res://scripts/hud.gd")
const WorldGen := preload("res://scripts/worldgen.gd")
const BuilderScript := preload("res://scripts/builder.gd")
const MobsScript := preload("res://scripts/mobs.gd")
const EvoScript := preload("res://scripts/evolution.gd")
const FabrikScript := preload("res://scripts/fabrik.gd")
const AntriebScript := preload("res://scripts/antrieb.gd")
const RohreScript := preload("res://scripts/rohre.gd")
const StromScript := preload("res://scripts/strom.gd")
const ZugScript := preload("res://scripts/zug.gd")
const SiegelScript := preload("res://scripts/siegel.gd")
const ManaScript := preload("res://scripts/mana.gd")
const SterneScript := preload("res://scripts/sterne.gd")
const QuestScript := preload("res://scripts/quests.gd")
const RasterScript := preload("res://scripts/raster.gd")
const BosseScript := preload("res://scripts/bosse.gd")
const HeldScript := preload("res://scripts/held.gd")
const GeisterScript := preload("res://scripts/geister.gd")

const CELL := 2
const SAVE_DIR := "user://saves/"
const SAVE_EXT := ".potatry"
const NET_EVERY := 3            # alle 3 Ticks = 20 Hz
const DIG_RANGE := 90.0         # Zellen, so weit reicht das Bauen
const NAH_R := 12               # so weit um die Figur sammelt die Option „von selbst aufsammeln“
const AUF_R := 6                # Radius beim Aufsammeln (E halten)
const DIG_R := 10               # größter Radius einer Spitzhacke
const ROT_CHANCE := 24          # lose Baumreste: Chance 1/n je Durchgang (~10 s) zu verrotten → im Schnitt ~4 min
const REGROW_MIN := 360.0       # Sekunden, bis aus einem Stumpf wieder ein Baum wird
const REGROW_MAX := 600.0
const OPEN_RANGE := 26.0
const BASE_INV := 10000
const AUTOSAVE_SEC := 120.0
const BASE_HP := 100.0
const HOUSE_LIMIT := 7000       # größter Innenraum (Zellen), der noch als Haus zählt

var world: Node2D
var machines: Node2D
var mobs: Node2D
var builder: Node
var fabrik: Node2D         # Adern, Appetit, Durchsatz
var antrieb: Node2D
var rohre: Node            # Pumpen, Rohre, Kessel
var strom: Node2D          # Stromnetz und Funkfarben
var zug: Node2D            # Schwebebahn
var siegel: Node2D         # versiegelte Werke
var mana: Node2D           # Manaherd, Teleport-Trichter, Startrampe
var sterne: Node2D         # Rakete, fremde Planeten, Frachtrampen
var raster: Node2D         # Bauraster
var bosse: Node2D          # Bosse und Bossräume
var held: Node             # Stufen, Erfahrung, Mana, Fähigkeiten, Tränke
var geister: Node2D        # Geisterbau: Teile, die auf Material warten
var quests: Node           # Haupt- und Nebenquests
var evo: Node              # Evolution und Regelwerk der Welt
var daylight: CanvasModulate
var hud: CanvasLayer
var cam: Camera2D
var players_node: Node2D
var players := {}          # peer_id -> Player
var local: Node2D
var is_host := true
var initialized := false
var seed_value := 0
var spawn := Vector2i(512, 120)
var map_version := WorldGen.MAP_VERSION:
	set(v):
		map_version = v
		WorldGen.setze_version(v)        # Lage der harten Grenzen
var surf := PackedInt32Array()     # Oberfläche je Spalte (für Licht in der Tiefe)
var save_name := ""

# Host-Daten
var inventories := {}      # Spielername -> {mat_id: anzahl}
var peer_names := {}       # peer_id -> Name
var ready_peers := {}      # peer_id -> true (hat Welt geladen)
var _inv_dirty := {}
var _progress_dirty := false
var _machine_dirty := {}   # id -> true (Konfiguration/Neu)
var hp := {}               # Spielername -> Lebenspunkte
var weapons_owned := {}    # Spielername -> [Waffen-Keys]
var picks := {}            # Spielername -> Spitzhacken-Key
var _dig_at := {}          # peer_id -> ms
var _auf_at := {}          # peer_id -> ms (Aufsammeln)
var _hint_at := {}         # peer_id -> ms (Hinweis „zu hart“)
var beds := {}             # Spielername -> Vector2i (Startpunkt am Bett)
var stumps := []           # Baumstümpfe, aus denen etwas nachwächst: [x, Boden-y, fällig ab play_t]
var play_t := 0.0          # gespielte Sekunden dieser Welt (Host)
var _hurt_at := {}         # Spielername -> Zeitpunkt des letzten Treffers (s)
var _perk_at := {}         # Spieler-ID -> letzte Manaentladung (s)
var _attack_at := {}       # peer_id -> ms

# alle
var my_inv := {}
var delivered := {}        # mat_id -> anzahl
var tier := 0
var unlocked := {}
var tech_done := {}        # Forschung -> true
var tech_active := ""      # woran gerade geforscht wird
var tech_prog := {}        # Forschung -> {mat_id: geliefert}
var tech_queue: Array = []  # Forschungen, die danach von selbst drankommen (höchstens TECH_QUEUE_MAX)
const TECH_QUEUE_MAX := 3
var _fx := {}              # zusammengerechnete Wirkungen (siehe data/tech.json)
var tool := ""             # "" = Spitzhacke, "*waffe", "*ausschneiden", "*kopieren", "*einfuegen", "*abriss", sonst Maschinen-Key
var build_dir := 1
var build_angle := 45
var spray_mat := -1
var zoom := 2.6
var day_t := 0.04          # Tageszeit 0..1 (0 = 6 Uhr morgens)
var nights := 0            # wie viele Nächte schon begonnen haben
var my_weapons: Array = []
var weapon := ""           # gewählte Waffe
var my_pick := "holz"
var _dig_cd := 0.0
var _auf_cd := 0.0
var sammelt := false       # E gehalten und loses Material in Reichweite
var _geschuettet := -99999  # wann zuletzt ausgeschüttet wurde (ms), damit es nicht gleich wieder eingesammelt wird
var _cave := 0.0           # 0 = oben, 1 = tief im Fels (Licht)
var _line_start := Vector2i(-1, -1)
var _lmb_release := false
var _attack_cd := 0.0

var _frame := 0
var _autosave := 0.0
var _lmb := false
var _rmb := false
var _lmb_edge := false
var _rmb_edge := false
var _dig_offsets: Array = []


func _ready() -> void:
	world = WorldScript.new()
	world.name = "World"
	add_child(world)
	var deko := preload("res://scripts/deko.gd").new()
	deko.name = "Deko"
	deko.game = self
	add_child(deko)
	world.deko = deko
	machines = MachinesScript.new()
	machines.name = "Machines"
	machines.world = world
	machines.game = self
	world.machines = machines
	add_child(machines)
	geister = GeisterScript.new()
	geister.name = "Geister"
	geister.game = self
	add_child(geister)
	mobs = MobsScript.new()
	mobs.name = "Mobs"
	mobs.world = world
	mobs.game = self
	add_child(mobs)
	builder = BuilderScript.new()
	builder.name = "Builder"
	builder.game = self
	builder.world = world
	builder.machines = machines
	add_child(builder)
	evo = EvoScript.new()
	evo.name = "Evolution"
	evo.game = self
	add_child(evo)
	fabrik = FabrikScript.new()
	fabrik.name = "Fabrik"
	fabrik.game = self
	add_child(fabrik)
	antrieb = AntriebScript.new()
	antrieb.name = "Antrieb"
	antrieb.game = self
	add_child(antrieb)
	rohre = RohreScript.new()
	rohre.name = "Rohre"
	rohre.game = self
	add_child(rohre)
	strom = StromScript.new()
	strom.name = "Strom"
	strom.game = self
	add_child(strom)
	zug = ZugScript.new()
	zug.name = "Zug"
	zug.game = self
	add_child(zug)
	siegel = SiegelScript.new()
	siegel.name = "Siegel"
	siegel.game = self
	add_child(siegel)
	mana = ManaScript.new()
	mana.name = "Mana"
	mana.game = self
	add_child(mana)
	sterne = SterneScript.new()
	sterne.name = "Sterne"
	sterne.game = self
	add_child(sterne)
	bosse = BosseScript.new()
	bosse.name = "Bosse"
	bosse.game = self
	add_child(bosse)
	held = HeldScript.new()
	held.name = "Held"
	held.game = self
	add_child(held)
	quests = QuestScript.new()
	quests.name = "Quests"
	quests.game = self
	add_child(quests)
	raster = RasterScript.new()
	raster.name = "Raster"
	raster.game = self
	add_child(raster)
	daylight = CanvasModulate.new()
	add_child(daylight)
	players_node = Node2D.new()
	players_node.name = "Players"
	add_child(players_node)
	cam = Camera2D.new()
	cam.zoom = Vector2(zoom, zoom) / Defs.ui_f
	cam.limit_left = 0
	cam.limit_top = 0
	_apply_world_size(world.W, world.H)
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 8.0
	add_child(cam)
	hud = HudScript.new()
	hud.game = self
	add_child(hud)
	for dy in range(-DIG_R, DIG_R + 1):
		for dx in range(-DIG_R, DIG_R + 1):
			if dx * dx + dy * dy <= DIG_R * DIG_R:
				_dig_offsets.append(Vector2i(dx, dy))
	_dig_offsets.sort_custom(func(a, b): return a.length_squared() < b.length_squared())

	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.server_disconnected.connect(_on_server_lost)
	is_host = multiplayer.is_server()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--quit-after="):
			_quit_after = int(a.substr(13))
		if a.begins_with("--zoom="):
			zoom = float(a.substr(7))
			cam.zoom = Vector2(zoom, zoom) / Defs.ui_f
		if a.begins_with("--stufe="):
			_test_stufe = int(a.substr(8))
		if a.begins_with("--figur="):
			_test_figur = a.substr(8)
		if a == "--figuren":
			_test_figuren = true
		if a.begins_with("--boss="):
			_test_boss = a.substr(7)
		if a == "--schau":
			_test_schau = true
		if a.begins_with("--raster="):
			raster.an = true       # --raster=band: Bauansicht mit diesem Werkzeug (für Bildschirmfotos)
			_test_tool = a.substr(9)
		if a == "--ohne-hud":
			hud.visible = false
		if a.begins_with("--pos="):
			_test_pos = Vector2(float(a.substr(6).get_slice(",", 0)), float(a.substr(6).get_slice(",", 1)))
		if a.begins_with("--shot="):
			# --shot=FRAME:PFAD  speichert einen Screenshot (für Tests)
			_shot_frame = int(a.substr(7).get_slice(":", 0))
			_shot_path = a.substr(7).substr(a.substr(7).find(":") + 1)
	var mit_hud: bool = hud.visible
	if Net.lade.aktiv():
		# hinter dem Ladebild: nichts zeichnen, nichts rechnen, bis die Welt steht
		process_mode = Node.PROCESS_MODE_DISABLED
		visible = false
		hud.visible = false
	if is_host:
		var ok := false
		if str(Net.session.get("save", "")) != "":
			await _lade_schritt("Deine Welt wird ausgegraben …", 0.4)
			ok = load_game(Net.session.save)
		if not ok:
			await _new_world(int(Net.session.get("seed", 0)))
		var my_name: String = Net.session.get("name", "Knolle")
		peer_names[1] = my_name
		_ensure_inv(my_name)
		my_inv = inventories[my_name]
		my_weapons = weapons_owned[my_name]
		my_pick = picks[my_name]
		_recompute_unlocks()
		await _lade_schritt("Berge und Wälder wachsen …", 0.75)
		var fern = await _im_hintergrund(_hintergrund_daten)
		await _lade_schritt("Licht fällt in die Höhlen …", 0.92)
		_build_background(fern)
		if "--night" in OS.get_cmdline_user_args():
			day_t = float(Defs.day.night_from) - 0.0002
		_spawn_local(1, my_name)
		if _test_boss != "":
			bosse.probe(_test_boss)
		local.set_hp(float(hp[my_name]))
		if beds.has(my_name):
			local.position = Vector2(beds[my_name]) * CELL
			cam.position = local.position
		initialized = true
		_lade_ende(mit_hud)
		if ok:
			hud.toast("Welt „%s“ · Seed %d" % [save_name, seed_value])
			if _legacy:
				hud.toast("Alte Karte: Höhlen und Truhen gibt es nur in einer neuen Welt. Du bekommst dafür die Eisenspitzhacke und Holz.", 10.0)
		else:
			hud.toast("Mana sickert in die Erde … du erwachst.", 5.0)
	else:
		Net.lade.schritt("Die Welt deines Hosts kommt an …", 0.5)
		# der Host steckt vielleicht selbst noch im Ladebild: nachfragen, bis die Welt da ist
		while not initialized:
			rpc_id(1, "req_hello", str(Net.session.get("name", "Knolle")), Defs.mod_signature)
			rpc_id(1, "req_figur", my_figur())
			for i in 30:
				await get_tree().create_timer(0.1).timeout
				if initialized or not is_inside_tree():
					break
			if not is_inside_tree():
				return
		_lade_ende(mit_hud)


# ---------------------------------------------------------------- Ladebildschirm (siehe lade.gd)

var _faden: Thread


## Text und Balken zeigen, bevor der Rechner kurz beschäftigt ist
func _lade_schritt(text: String, anteil: float) -> void:
	if not Net.lade.aktiv():
		return
	Net.lade.schritt(text, anteil)
	await get_tree().process_frame
	await get_tree().process_frame


## f in einem eigenen Faden rechnen, damit das Ladebild weiterläuft. f darf nur rechnen, keine Knoten anfassen.
func _im_hintergrund(f: Callable) -> Variant:
	if not Net.lade.aktiv():
		return f.call()
	_faden = Thread.new()
	_faden.start(f)
	while _faden.is_alive():
		await get_tree().process_frame
	var r = _faden.wait_to_finish()
	_faden = null
	return r


func _lade_ende(mit_hud: bool) -> void:
	process_mode = Node.PROCESS_MODE_INHERIT
	visible = true
	hud.visible = mit_hud
	if Net.lade.aktiv():
		for i in 8:          # die ersten Bilder laden Texturen nach und ruckeln
			await get_tree().process_frame
	Net.lade.fertig()


func _exit_tree() -> void:
	if _faden and _faden.is_started():
		_faden.wait_to_finish()


## Vorschaubild für das Hauptmenü: die Welt ohne Oberfläche (beim Öffnen des Pausenmenüs)
func vorschau() -> void:
	if not is_host or not initialized or not hud.visible or DisplayServer.get_name() == "headless":
		return
	hud.visible = false
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	hud.visible = true
	WorkerThreadPool.add_task(load("res://scripts/welten.gd").bild_sichern.bind(save_name, img))


## Weltgröße setzen (neue Welt, alter Spielstand, Beitritt) und die Kamera anpassen
func _apply_world_size(w: int, h: int) -> void:
	world.set_size(w, h)
	cam.limit_right = world.W * CELL
	cam.limit_bottom = world.H * CELL


func _new_world(s: int) -> void:
	if s == 0:
		s = randi() % 999999 + 1
	seed_value = s
	save_name = str(Net.session.get("save_name", ""))
	if save_name == "":
		save_name = "welt_%d" % s
	_apply_world_size(world.NEW_W, world.NEW_H)
	var t0 := Time.get_ticks_msec()
	await _lade_schritt("Fels, Erde und Adern schichten sich auf …", 0.3)
	var info: Dictionary = await _im_hintergrund(func(): return WorldGen.generate(world, s))
	await _lade_schritt("Die Mutterpotato schlägt Wurzeln …", 0.65)
	if _smoke:
		print("SMOKE worldgen ms: ", Time.get_ticks_msec() - t0)
		if OS.has_environment("POTATRY_MAPPNG"):
			var img := Image.create(world.W, world.H, false, Image.FORMAT_RGB8)
			for y in world.H:
				for x in world.W:
					var c: int = world.cells[y * world.W + x]
					img.set_pixel(x, y, Color("#9cc4f0") if c == 0 else Defs.colors[c & 127].darkened(0.0 if c < 128 else 0.12))
			img.save_png(OS.get_environment("POTATRY_MAPPNG"))
	spawn = info.spawn
	world.mark_all_dirty()
	var z: Vector2i = info.ziel
	map_version = WorldGen.MAP_VERSION
	machines.create("mutterknolle", z.x, z.y, 1, 0)
	var hz: Vector2i = info.herz
	machines.create("erdherz", hz.x - int(Defs.machines["erdherz"].w) / 2, hz.y - int(Defs.machines["erdherz"].h), 1, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = s + 17
	for c in info.chests:
		_fill_chest(machines.create("truhe", c.x, c.y, 1, 0), int(c.tier), rng)
	delivered = {}
	tier = 0
	tech_done = {}
	tech_active = ""
	tech_prog = {}
	tech_queue = []
	day_t = float(Defs.day.start)
	nights = 0
	evo.setze([7, 0, 0, false, bool(Net.session.get("gemuetlich", false))])
	lade_teile({})
	mana.lade({})
	sterne.lade({})
	bosse.setze_hoehlen(info.get("bossraeume", []))
	quests.lade({})
	held.lade({})
	_recompute_unlocks()
	fabrik.lege_adern(s)
	evo.bereite_welt(s)
	if _smoke or _ft or _test_schau or "--test-actions" in OS.get_cmdline_user_args() or "--vorlagen" in OS.get_cmdline_user_args():
		evo.stufe = EvoScript.ARME     # die Tests bauen sofort los
	elif _test_stufe >= 0:
		evo.stufe = _test_stufe
		evo.futter = evo.need(_test_stufe)


## Inhalt und Wächter einer Truhe (data/progress.json → chests)
func _fill_chest(m: Dictionary, t: int, rng: RandomNumberGenerator) -> void:
	if Defs.chests.is_empty():
		return
	t = clampi(t, 0, Defs.chests.size() - 1)
	var d: Dictionary = Defs.chests[t]
	var guards: Array = []
	for k in d.get("guards", {}):
		for n in int(d.guards[k]):
			guards.append(k)
	m.cfg = {"tier": t, "open": false, "guards": guards}
	var loot: Dictionary = d.get("loot", {})
	for k in loot:
		var id := Defs.mid(k)
		if id > 0:
			m.buf[id] = rng.randi_range(int(loot[k][0]), int(loot[k][1]))
			m.n += m.buf[id]


## Alles Gerechnete für Himmel, Horizont und Höhlenwand (ohne Knoten, läuft beim Laden in einem eigenen Faden)
func _hintergrund_daten() -> Array:
	var ober := PackedInt32Array()
	ober.resize(world.W)
	var gras := PackedByteArray()
	gras.resize(world.W)
	var biom := Image.create(world.W, 3, false, Image.FORMAT_RGBA8)
	for x in world.W:
		ober[x] = WorldGen.surface_at(x, map_version)
		var b: Dictionary = WorldGen.biome_look(x, map_version)
		gras[x] = int(b.gras)
		biom.set_pixel(x, 0, b.huegel)
		biom.set_pixel(x, 1, WorldGen.biome_mix(x, map_version))
		biom.set_pixel(x, 2, Color8(WorldGen.himmel_bis(x, map_version) / 2, 0, 0))
	var bw: int = world.W
	var bh: int = world.H
	var vein: PackedByteArray = WorldGen.noise_bytes(55, 0.016, bw / 2, bh / 2, func(n):
		n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		n.fractal_octaves = 3)
	return [biom, vein, gras, ober]


## Himmel in der Dämmerung der Mana-Welt, ferne Basaltberge, dahinter der dunkle Fels mit Manaadern
func _build_background(fern = null) -> void:
	RenderingServer.set_default_clear_color(Color("#78a8f4"))
	world.setze_planet(map_version)
	if fern == null:
		fern = _hintergrund_daten()
	var biom: Image = fern[0]
	var vein: PackedByteArray = fern[1]
	surf = fern[3]
	world.set_surface(surf, fern[2])
	var bw: int = world.W
	var bh: int = world.H
	if _bg:
		_bg.queue_free()
	_bg = Sprite2D.new()
	_bg.texture = ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_L8))
	_bg.scale = Vector2(bw * CELL, bh * CELL)
	_bg.centered = false
	_bg.z_index = -10
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://grafik/hintergrund.gdshader")
	mat.set_shader_parameter("hinten", ImageTexture.create_from_image(Image.create_from_data(bw / 2, bh / 2, false, Image.FORMAT_L8, vein)))
	for k in ["fels", "erde", "berge"]:
		mat.set_shader_parameter("w_" + k, load("res://grafik/welt_%s.png" % k))
	mat.set_shader_parameter("horizont", preload("res://grafik/welt_horizont.png"))
	mat.set_shader_parameter("licht", world.licht)
	mat.set_shader_parameter("licht0", world.licht0)
	mat.set_shader_parameter("planet", 1 if world.leicht else 2 if world.frost else 0)
	mat.set_shader_parameter("biom", ImageTexture.create_from_image(biom))
	mat.set_shader_parameter("tief", int(map_version == 4))
	world.setze_tief(map_version == 4)
	_bg.material = mat
	add_child(_bg)
	move_child(_bg, 0)


var _bg: Sprite2D


func _spawn_local(pid: int, pname: String) -> void:
	local = _add_player(pid, pname)
	local.is_local = true
	local.set_figur(my_figur())
	local.position = Vector2(spawn.x * CELL, spawn.y * CELL - 1)
	cam.position = local.position
	cam.reset_smoothing()


func _add_player(pid: int, pname: String) -> Node2D:
	if players.has(pid):
		return players[pid]
	var p: Node2D = PlayerScript.new()
	p.peer_id = pid
	p.pname = pname
	p.world = world
	p.game = self
	p.name = "P%d" % pid
	p.position = Vector2(spawn.x * CELL, spawn.y * CELL - 1)
	p.target = p.position
	p.max_hp = max_hp(pname) if is_host else max_hp()
	players_node.add_child(p)
	players[pid] = p
	return p


func _remove_player(pid: int) -> void:
	if players.has(pid):
		players[pid].queue_free()
		players.erase(pid)


# ---------------------------------------------------------------- Schleife

var _smoke := "--smoke" in OS.get_cmdline_user_args()
var _smoke_us := 0
var _quit_after := 0
var _shot_path := ""
var _test_stufe := -1             # --stufe=N: neue Welt beginnt auf dieser Evolutionsstufe
var _test_figur := ""             # --figur=KEY: eigene Figur (für Bildschirmfotos)
var _test_boss := ""        # --boss=ruebrecht | kuerbrand | zwiebold | raum
var _test_schau := false          # --schau: alle Maschinen und Gegner über dem Start aufbauen
var _test_vorlagen: RefCounted = null   # --vorlagen: alle Vorlagen bauen und prüfen (scripts/vorlagentest.gd)
var _test_figuren := false        # --figuren: alle Figuren nebeneinander zeigen
var _test_tool := ""
var _test_pos := Vector2(-1, -1)   # --pos=X,Y (Zellen): Spieler für Bildschirmfotos dorthin setzen
var _shot_frame := 0


func _physics_process(_dt: float) -> void:
	if not initialized:
		return
	_frame += 1
	if is_host:
		var t0 := Time.get_ticks_usec()
		world.step()
		var t1 := Time.get_ticks_usec()
		machines.tick_all()
		mobs.tick()
		evo.tick()
		fabrik.tick()
		antrieb.tick()
		rohre.tick()
		strom.tick()
		zug.tick()
		mana.tick()
		siegel.tick()
		sterne.tick()
		bosse.tick()
		quests.tick()
		geister.tick()
		held.tick()
		var t2 := Time.get_ticks_usec()
		world.step_flying()
		play_t += 1.0 / 60.0
		world.rot_step(ROT_CHANCE)
		if _frame % 60 == 0:
			_tick_stumps()
		_tick_day()
		_tick_health()
		_check_sleep()
		if _smoke:
			if _frame % 100 == 0:
				print("SMOKE step=%d machines=%d fly=%d" % [t1 - t0, t2 - t1, Time.get_ticks_usec() - t2])
			_smoke_step(Time.get_ticks_usec() - t0)
		if _ft:
			_feature_step()
		if _frame % NET_EVERY == 0:
			_net_sync()
	else:
		machines.tick_bands_visual()
		day_t = fmod(day_t + 1.0 / (60.0 * float(Defs.day.length_sec)), 1.0)
		if _frame % NET_EVERY == 0 and local:
			rpc_id(1, "rx_pstate", local.position, local.flags, local.aim, local.weapon, local.root_points())
	_dig_cd = maxf(0.0, _dig_cd - 1.0 / 60.0)
	_auf_cd = maxf(0.0, _auf_cd - 1.0 / 60.0)
	_attack_cd = maxf(0.0, _attack_cd - 1.0 / 60.0)
	if _quit_after > 0 and "--test-actions" in OS.get_cmdline_user_args():
		if _frame == 60:
			_send("req_build_line", ["band", spawn.x + 10, spawn.y - 3, spawn.x + 40, spawn.y - 3, 1])
		if _frame == 90:
			_send("req_attack", ["spaten", local.position + Vector2(20, 0)])
			_send("req_eat", [])
		if _frame > 70 and _frame < 120 and _frame % 2 == 0:
			_send("req_dig", [spawn.x + 4, spawn.y + 3])
	_poll_pad(_dt)
	_handle_tools()
	_lmb_edge = false
	_rmb_edge = false
	_lmb_release = false


## Rauchtest: baut eine kleine Anlage, lässt sie laufen und meldet Zeiten.
func _smoke_step(us: int) -> void:
	if _frame > 30:
		_smoke_us += us
	if _frame % 100 == 0:
		var na := 0
		for v in world.active:
			na += v
		print("SMOKE f=%d tick_us=%d active_chunks=%d fly=%d" % [_frame, us, na, world.fm.size()])
		if _frame == 600 and OS.has_environment("POTATRY_CHUNKS"):
			var lst := []
			for ci in world.active.size():
				if world.active[ci]:
					lst.append(Vector2i(ci % world.CW, ci / world.CW) * world.CS)
			print("SMOKE active at: ", lst)
	var sx := spawn.x
	var gy := spawn.y
	if _frame == 2:
		Defs.start_inventory[Defs.mid("kohle")] = 999
		my_inv[Defs.mid("stein")] = 3000
		my_inv[Defs.mid("holz")] = 500
		my_inv[Defs.mid("eisen")] = 100
		my_inv[Defs.mid("kohle")] = 500
		my_inv[Defs.mid("sand")] = 500
		tier = 2
		_recompute_unlocks()
		req_build("trichter", sx + 10, gy - 20, 1, 0)
		req_build("verteiler", sx + 10, gy - 12, 1, 0)
		req_build("werfer", sx + 30, gy - 6, 1, 135)
		req_build("ofen", sx - 10, gy - 10, 1, 0)
		req_build("band", sx + 20, gy - 2, 1, 0)
		req_build("bohrer", sx + 40, gy - 6, 1, 0)
		req_build("werfer", sx - 30, gy - 6, 1, 45)
		print("SMOKE machines: ", machines.list.size())
	if _frame > 5 and _frame < 400 and _frame % 2 == 0:
		for k in 6:
			world.spawn_flying(sx + 14 + randf() * 2, gy - 40, 0, 0, Defs.mid("sand"))
		req_dig(sx + 60, gy + 3)
		world.spawn_flying(sx - 27, gy - 12, 0, 0, Defs.mid("sand"))
	if _frame == 540:
		hud.open_config(3)
		zoom = 3.0
		cam.zoom = Vector2(zoom, zoom) / Defs.ui_f
	if _frame == 250:
		var w2: Dictionary = machines.list.values()[-1]
		print("SMOKE werfer2 type=%s n=%d fly=%d" % [w2.type, w2.n, world.fm.size()])
	if _frame == 590:
		# Ablegen: 200 Stein neben die Figur, Krümel: einzelne Zelle hält den Spieler nicht auf
		var before := int(my_inv.get(Defs.mid("stein"), 0))
		req_drop(Defs.mid("stein"), 200, local.hand_pos() + Vector2(30, -20))
		print("SMOKE drop stein: ", before, " -> ", int(my_inv.get(Defs.mid("stein"), 0)))
		var tx := int(local.position.x / CELL) - 30
		var ty := int(local.position.y / CELL) - 30
		world.set_cell(tx, ty, Defs.mid("erde") | 128)
		var one: bool = world.is_solid_player(tx, ty)
		world.set_cell(tx + 1, ty, Defs.mid("erde") | 128)
		var two: bool = world.is_solid_player(tx, ty)
		world.set_cell(tx + 2, ty, Defs.mid("erde") | 128)
		var three: bool = world.is_solid_player(tx, ty)
		print("SMOKE speck blocks 1/2/3 cells: ", one, " ", two, " ", three)
	if _frame == 600:
		print("SMOKE werfer buf=", machines.list.values()[3].n, " fly=", world.fm.size())
		print("SMOKE avg sim us/tick: ", _smoke_us / (_frame - 30))
		var full_t := Time.get_ticks_usec()
		world.mark_all_dirty()
		for k in 5:
			world.step()
		print("SMOKE full-world step us: ", (Time.get_ticks_usec() - full_t) / 5)
		print("SMOKE inv: ", my_inv, " delivered: ", delivered)
		save_game(true)
		print("SMOKE saved: ", load_game(save_name), " machines after load: ", machines.list.size())
		print("SMOKE world compressed bytes: ", world.cells.compress(FileAccess.COMPRESSION_ZSTD).size())
		get_tree().quit()


## Funktionstest (-- --featuretest): Bandkette, Haus, Nacht mit Tomaten, Waffen, Schlafen, Speichern
var _ft := "--featuretest" in OS.get_cmdline_user_args()
var _ft_bed := 0
var _ft_ok := true


func _check(name: String, ok: bool, info = "") -> void:
	print("TEST %s %s %s" % ["OK  " if ok else "FAIL", name, str(info)])
	if not ok:
		_ft_ok = false


func _feature_step() -> void:
	var S := Defs.mid("stein")
	var SA := Defs.mid("sand")
	match _frame:
		2:
			my_inv[S] = 3000
			my_inv[Defs.mid("erde")] = 500
			my_inv[Defs.mid("knolle")] = 50
			my_inv[Defs.mid("holz")] = 1000
			my_inv[Defs.mid("laub")] = 50
			tech_done = {"band2": true}
			_recompute_unlocks()
			# Band 1 endet direkt an der Mutterknolle (rechte Kante x=447), Band 2 speist Band 1
			req_build_line("band", 520, 100, 448, 100, -1)
			# Einrasten: vom rechten Ende von Band 1 aus nach rechts ziehen (Maus 2 Zellen daneben, 3 Zellen tiefer)
			var sn: Dictionary = machines.band_snap(Vector2i(523, 103), Vector2i(560, 103), true)
			_check("Anfang rastet am Bandende ein, übernimmt Laufrichtung", sn.start == Vector2i(521, 100) and sn.dir == -1 and sn.end.y == 100, sn)
			# Gegenprobe: von rechts kommend zum Bandende ziehen
			var sn2: Dictionary = machines.band_snap(Vector2i(560, 95), Vector2i(524, 102), true)
			_check("Ende rastet am Bandende ein", sn2.end == Vector2i(521, 100) and sn2.start.y == 100 and sn2.dir == -1, sn2)
			req_build_line("band", sn.start.x, sn.start.y, sn.end.x, sn.end.y, sn.dir)
			var bands: Array = machines.list.values().filter(func(m): return m.beh == "band")
			_check("zwei Bänder als Linie gebaut", bands.size() == 2, bands.map(func(m): return [m.x, m.w, m.dir]))
			_check("Bandkosten nach Länge (73+40 Zellen = 29 Holz)", int(my_inv[Defs.mid("holz")]) == 1000 - 29, my_inv[Defs.mid("holz")])
			req_build("trichter", 536, 94, 1, 0)
			_check("Trichter sitzt direkt auf dem Band", machines.list.values().filter(func(m): return m.beh != "truhe").size() == 4)
			# Haus: Wände, Dach, Bett
			req_build_line("wand", 465, 119, 465, 104, 1)
			req_build_line("wand", 504, 119, 504, 104, 1)
			req_build_line("wand", 465, 104, 505, 104, 1)
			req_build("bett", 480, 117, 1, 0)
			for m in machines.list.values():
				if m.beh == "bett":
					_ft_bed = m.id
			_check("Bett gebaut", _ft_bed != 0)
			var hc := house_check(machines.list[_ft_bed])
			_check("geschlossenes Haus erkannt", hc.ok, hc)
			world.set_cell(470, 104, 0)
			world.set_cell(470, 105, 0)
			world.set_cell(471, 104, 0)
			world.set_cell(471, 105, 0)
			hc = house_check(machines.list[_ft_bed])
			_check("Loch im Dach erkannt + markiert", not hc.ok and hc.leak.distance_to(Vector2i(470, 105)) < 4, hc)
			world.set_cell(470, 104, Defs.mid("mauer")); world.set_cell(470, 105, Defs.mid("mauer"))
			world.set_cell(471, 104, Defs.mid("mauer")); world.set_cell(471, 105, Defs.mid("mauer"))
			_check("Haus wieder dicht", house_check(machines.list[_ft_bed]).ok)
		_ when _frame > 5 and _frame < 200:
			world.spawn_flying(540.0 + randf() * 3.0, 80.0, 0.0, 0.0, SA)
			if _frame % 8 == 0:
				world.set_cell(530, 96, SA)
		600:
			_check("Sand kommt über Trichter → Band 2 → Band 1 in der Mutterknolle an", int(delivered.get(SA, 0)) > 100, delivered)
			var stuck := 0
			for y in range(90, 100):
				for x in range(448, 561):
					if world.get_mat(x, y) == SA:
						stuck += 1
			_check("kein Sand bleibt auf den Bändern liegen", stuck < 5, stuck)
			# Nacht
			day_t = float(Defs.day.night_from) - 0.0005
		700:
			_check("Nacht begonnen", is_night() and nights == 1, [day_t, nights])
		1200:
			_check("Tomaten erscheinen nachts", mobs.list.size() > 0, mobs.list.size())
			# eine Tomate direkt neben den Spieler setzen
			var m: Dictionary = {"id": 9999, "type": "tomate", "x": local.position.x / CELL + 6, "y": local.position.y / CELL, "vx": 0.0, "vy": 0.0, "hp": 16.0, "cd": 0, "jt": 5, "ground": false, "face": -1}
			mobs.list.append(m)
		1260:
			_check("Tomate trifft den Spieler", local.hp < max_hp(), local.hp)
			local.position = Vector2(482, 116) * CELL
		1265:
			# Steinschleuder bauen und auf eine Tomate schießen
			req_craft("schleuder")
			_check("ohne Werkbank keine Waffe", not my_weapons.has("schleuder"))
			req_build("werkbank", 490, 114, 1, 0)
			req_craft("schleuder")
			_check("Steinschleuder hergestellt", my_weapons.has("schleuder"), my_weapons)
			var t: Dictionary = {"id": 9998, "type": "kirschtomate", "x": 474.0, "y": 119.0, "vx": 0.0, "vy": 0.0, "hp": 5.0, "cd": 999, "jt": 999, "ground": true, "face": 1}
			mobs.list.append(t)
			_attack_at.clear()
			req_attack("schleuder", Vector2(474.0, 117.0) * CELL)
		1290:
			var alive: int = mobs.list.filter(func(m): return m.id == 9998).size()
			_check("Kirschtomate von der Schleuder zerplatzt", alive == 0)
			_attack_at.clear()
			var t2: Dictionary = {"id": 9997, "type": "tomate", "x": 482.0 + 6.0, "y": 119.0, "vx": 0.0, "vy": 0.0, "hp": 16.0, "cd": 999, "jt": 999, "ground": true, "face": -1}
			mobs.list.append(t2)
			req_attack("spaten", Vector2(482.0 + 6.0, 114.0) * CELL)
			_check("Spaten trifft", t2.hp < 16.0, t2.hp)
			mobs.list.erase(t2)
			for mm in mobs.list.duplicate():
				if mm.id == 9999:
					mobs.list.erase(mm)
		1300:
			req_sleep(_ft_bed)
			_check("im Bett eingeschlafen", local.sleeping_bed == _ft_bed)
		1303:
			_check("Nacht übersprungen, Tomaten weg, Leben voll", not is_night() and mobs.list.filter(func(m): return not m.has("home")).is_empty() and local.hp >= max_hp(), [day_t, mobs.list.size(), local.hp])
			_check("aufgewacht", local.sleeping_bed == 0)
			var h0 := float(hp[peer_names[1]])
			damage_player(1, 500.0, 0.0)
			_check("Tod: Neustart am Bett", local.position.distance_to(Vector2(beds[peer_names[1]]) * CELL) < 4.0 and float(hp[peer_names[1]]) == max_hp(), [local.position / CELL, h0])
		1310:
			save_game(true)
			var bands_before: Array = machines.list.values().filter(func(m): return m.beh == "band").map(func(m): return m.w)
			var ok := load_game(save_name)
			var bands_after: Array = machines.list.values().filter(func(m): return m.beh == "band").map(func(m): return m.w)
			_check("Speichern/Laden: Bänder, Waffen, Bett, Tageszeit", ok and bands_before == bands_after and weapons_owned[peer_names[1]].has("schleuder") and beds.has(peer_names[1]), [bands_after, weapons_owned, beds])
			print("TEST ERGEBNIS: ", "ALLES OK" if _ft_ok else "FEHLER")
			get_tree().quit()


func _process(dt: float) -> void:
	if not initialized:
		return
	if _shot_path != "" and _frame >= _shot_frame:
		get_viewport().get_texture().get_image().save_png(_shot_path)
		print("SHOT ", _shot_path)
		_shot_path = ""
	if _quit_after > 0 and _frame >= _quit_after:
		if "--test-speichern" in OS.get_cmdline_user_args():
			_quit_after = 0
			await vorschau()
			save_game(true)
		print("NETTEST host=%s players=%d machines=%d inv=%s chunks_ok=%s night=%s mobs=%d hp=%d" % [is_host, players.size(), machines.list.size(), my_inv, world.cells.count(0) < world.cells.size(), is_night(), mobs.list.size(), int(local.hp)])
		get_tree().quit()
		_quit_after = 0
	world.render_dirty()
	_update_daylight()
	if local:
		if _test_tool != "" and _frame >= 20:
			set_tool(_test_tool)
			_test_tool = ""
		if _test_pos.x >= 0.0:
			local.position = _test_pos * CELL
			local.vel = Vector2.ZERO
		if _test_schau and _frame >= 3 and is_host:
			_test_schau = false
			_schau()
		if _test_vorlagen == null and _frame >= 3 and is_host and "--vorlagen" in OS.get_cmdline_user_args():
			_test_vorlagen = preload("res://scripts/vorlagentest.gd").new(self)
			_test_vorlagen.aufbauen()
			_test_vorlagen.fenster()
		if _test_vorlagen and _frame >= 1900 and not _test_vorlagen.fertig:
			_test_vorlagen.bericht()
		if _test_figuren and _frame < 100:
			var i := 0
			for key in Defs.charakter_order:
				if key == local.figur:
					continue
				i += 1
				var q := _add_player(9000 + i, Defs.charaktere[key].get("name", key))
				q.set_figur(key)
				q.position = local.position + Vector2([-52.0, -26.0, 26.0, 52.0][(i - 1) % 4], 0)
				q.target = q.position
				q.flags = 8 if i % 2 else 0
			local.vel = Vector2.ZERO
		local.pick = my_pick
		if _frame % 30 == 0:
			_melde_schicht()
		cam.position = local.position + Vector2(0, -10)
		Defs.pad.cross = get_viewport().get_canvas_transform() * aim_pos()
	if is_host:
		_autosave += dt
		if Defs.autosave > 0.0 and _autosave >= Defs.autosave:
			_autosave = 0.0
			save_game(true)


## Ohne Arme: sagen, warum etwas noch nicht geht
func braucht_arme() -> bool:
	if evo.arme():
		return false
	hud.toast("Dafür brauchst du Wurzelarme. Friss weiter Wildknollen!", 2.5)
	return true


func _unhandled_input(ev: InputEvent) -> void:
	if not initialized:
		return
	if ev is InputEventJoypadButton:
		if ev.pressed:
			_pad_button(ev.button_index)
	elif ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if _lmb and not mb.pressed:
				_lmb_release = true
			_lmb = mb.pressed
			if mb.pressed:
				_lmb_edge = true
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_rmb = mb.pressed
			if mb.pressed:
				_rmb_edge = true
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			if mb.pressed:
				pipette()
		elif mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var up := mb.button_index == MOUSE_BUTTON_WHEEL_UP
			if mb.shift_pressed:
				cycle_spray(-1 if up else 1)
			elif tool_beh() == "werfer" and mb.ctrl_pressed:
				build_angle = posmod(build_angle + (5 if up else -5), 360)
			else:
				zoom = clampf(zoom * (1.15 if up else 1.0 / 1.15), 1.0, 6.0)
				cam.zoom = Vector2(zoom, zoom) / Defs.ui_f
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		var k := ev as InputEventKey
		if not evo.arme():
			if ev.is_action("benutzen"):
				_send("req_heim", [])
			elif ev.is_action("speichern") and is_host:
				save_game()
			return
		if k.ctrl_pressed or k.meta_pressed:
			# nach Beschriftung, nicht nach Lage: Strg+Z stimmt so auch auf deutschen Tastaturen
			match k.keycode:
				KEY_Z:
					_send("req_undo", [k.shift_pressed])
				KEY_Y:
					_send("req_undo", [true])
				KEY_X:
					set_tool("*ausschneiden")
				KEY_C:
					set_tool("*kopieren")
				KEY_V:
					set_tool("*einfuegen")
			if k.physical_keycode >= KEY_1 and k.physical_keycode <= KEY_9:
				hud.inventory.zeige_seite(k.physical_keycode - KEY_1)
			return
		if is_edit_tool(tool) and k.physical_keycode >= KEY_1 and k.physical_keycode < KEY_1 + hud.edit_modes().size():
			set_tool(hud.edit_modes()[k.physical_keycode - KEY_1][0])
		elif k.physical_keycode >= KEY_1 and k.physical_keycode <= KEY_9:
			hud.inventory.use_slot(k.physical_keycode - KEY_1)
		elif k.physical_keycode == KEY_0 or k.physical_keycode == KEY_ESCAPE and tool != "":
			set_tool("")
			get_viewport().set_input_as_handled()
		elif ev.is_action("reiter"):
			hud.inventory.naechste_seite(-1 if k.shift_pressed else 1)
		elif ev.is_action("raster"):
			raster.schalte()
		elif ev.is_action("einraeumen"):
			_send("req_einraeumen", [hud.inventory.leisten_material()])
		elif ev.is_action("waffe"):
			_cycle_weapon()
		elif ev.is_action("cfg_nehmen"):
			_take_cfg()
		elif ev.is_action("cfg_geben") and _cfg_clip.is_empty():
			hud.toast("Erst mit V die Einstellungen einer Maschine aufnehmen.", 2.0)
		elif ev.is_action("essen"):
			_send("req_eat", [])
		elif ev.is_action("drehen"):
			rotate_build(-45 if k.shift_pressed else 45)
		elif ev.is_action("material"):
			cycle_spray(1)
		elif ev.is_action("benutzen") and hud.craft_offen():
			hud.toggle_craft()
		elif ev.is_action("benutzen"):
			use_machine(machines.at_cell(_mouse_cell().x, _mouse_cell().y))
		elif ev.is_action("abreissen"):
			toggle_edit()
		elif k.physical_keycode == KEY_DELETE:
			set_tool("*abriss")
		elif ev.is_action("speichern") and is_host:
			save_game()


## Drehen: Richtung, Werfer-Winkel oder beim Einfügen spiegeln
func rotate_build(step: int) -> void:
	if tool == "*einfuegen":
		builder.mirror()
	elif tool_beh() == "werfer":
		build_angle = posmod(build_angle + step, 360)
	else:
		build_dir = -build_dir


## Steht eine Werkbank in Reichweite? (Weltposition)
func an_werkbank(pos: Vector2) -> bool:
	for m in machines.list.values():
		if m.beh == "werkbank" and _bank_nah(m, pos):
			return true
	return false


func _bank_nah(m: Dictionary, pos: Vector2) -> bool:
	return pos.distance_to(Vector2(m.x + m.w * 0.5, m.y + m.h) * CELL) <= STORE_RANGE * CELL


func _darf_werken(pid: int) -> bool:
	var p: Node2D = players.get(pid)
	if p != null and an_werkbank(p.position):
		return true
	_toast_to(pid, "Dafür musst du an einer Werkbank stehen.")
	return false


## Truhe oder Lagertruhe in Reichweite? Sonst schießt der Rechtsklick wie gewohnt eine Wurzel.
func _kiste_nah(m: Dictionary) -> bool:
	if not m.get("beh", "") in ["truhe", "lager"]:
		return false
	var r := OPEN_RANGE if m.beh == "truhe" and not m.cfg.get("open", false) else STORE_RANGE
	return local.position.distance_to(Vector2(m.x + m.w * 0.5, m.y + m.h) * CELL) <= r * CELL


func use_machine(m: Dictionary) -> void:
	if m.is_empty() or m.beh == "tuer":
		return
	if m.beh == "bett":
		_send("req_sleep", [m.id])
	elif m.beh == "truhe" and m.cfg.get("open", false):
		hud.lager.auf(m.id)
	elif m.beh == "truhe":
		_send("req_open", [m.id])
	elif m.beh in ["lager", "ziel"]:
		hud.lager.auf(m.id)
	elif m.beh == "erdherz":
		_send("req_herz", [m.id])
	elif m.beh == "werkbank":
		if _bank_nah(m, local.position):
			hud.toggle_craft()
		else:
			hud.toast("Geh näher heran: %s." % Defs.machines[m.type].name, 2.0)
	else:
		hud.open_config(m.id)


# ---------------------------------------------------------------- Gamepad

var _pad_rt := false
var _pad_lt := false
var _pad_pour := false     # rechter Trigger schüttet gerade aus
var pour_mode := false     # Material aus der Leiste gewählt: rechter Trigger schüttet


## Weltposition, auf die gezielt wird: Maus oder rechter Stick
func aim_pos() -> Vector2:
	if Defs.pad.stick_aim and local:
		return local.hand_pos() + Defs.pad.aim_at
	return get_global_mouse_position()


## Sticks und Trigger: rechter Trigger = linke Maustaste, linker Trigger = Wurzel schießen
func _poll_pad(dt: float) -> void:
	var pad: CanvasLayer = Defs.pad
	var blocked: bool = pad.window() != null
	var rt: bool = not blocked and pad.trigger(true)
	var lt: bool = not blocked and pad.trigger(false)
	if rt or lt:
		pad.active = true
	if not blocked:
		var half := get_viewport_rect().size / zoom * 0.5 - Vector2(8, 8)
		var reach := 110.0
		if tool == "":
			reach = (float(Defs.tools.get(my_pick, {}).get("reach", 30)) + 2.0) * CELL
		pad.move_aim(dt, tool != "" and tool != "*waffe", reach, half)
	_pad_pour = rt and pour_mode
	if pour_mode:
		rt = false
	if rt != _pad_rt:
		_pad_rt = rt
		_lmb = rt
		if rt:
			_lmb_edge = true
		else:
			_lmb_release = not blocked
	if lt and not _pad_lt:
		_rmb_edge = true
	_pad_lt = lt


func _pad_button(b: int) -> void:
	if not evo.arme() and not b in [JOY_BUTTON_START, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]:
		if b == JOY_BUTTON_X:
			_send("req_heim", [])
		return
	match b:
		JOY_BUTTON_LEFT_SHOULDER:
			hud.inventory.move_sel(-1)
		JOY_BUTTON_RIGHT_SHOULDER:
			hud.inventory.move_sel(1)
		JOY_BUTTON_Y:
			hud.inventory.toggle()
		JOY_BUTTON_X:
			if is_edit_tool(tool):
				_next_edit()
			else:
				# liegt am Fadenkreuz etwas Loses, sammelt X es auf (_handle_tools)
				var mz := _mouse_cell()
				if not machines.at_cell(mz.x, mz.y).is_empty() or sammel_ziel(aim_pos()).x < 0:
					_pad_use()
		JOY_BUTTON_B:
			set_tool("")
		JOY_BUTTON_LEFT_STICK:
			_send("req_undo", [false])
		JOY_BUTTON_RIGHT_STICK:
			pipette()
		JOY_BUTTON_DPAD_LEFT:
			if tool == "":
				hud.fabrikansicht.an = not hud.fabrikansicht.an
			else:
				rotate_build(15)
		JOY_BUTTON_DPAD_RIGHT:
			_send("req_eat", [])
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN:
			zoom = clampf(zoom * (1.15 if b == JOY_BUTTON_DPAD_UP else 1.0 / 1.15), 1.0, 6.0)
			cam.zoom = Vector2(zoom, zoom) / Defs.ui_f
		JOY_BUTTON_BACK:
			hud.inventory.toggle()
		JOY_BUTTON_START:
			hud.toggle_pause()


## Maschine unter dem Fadenkreuz, sonst die nächste neben der Figur
func _pad_use() -> void:
	var c := _mouse_cell()
	var m: Dictionary = machines.at_cell(c.x, c.y)
	if m.is_empty() or m.beh == "tuer":
		var best := 26.0
		var at: Vector2 = local.position / CELL - Vector2(0, 4)
		for q in machines.list.values():
			if q.beh in ["tuer", "ziel"] or q.beh == "truhe" and q.cfg.get("open", false) and int(q.n) <= 0:
				continue
			# Abstand zur Kante, damit lange Bänder und große Maschinen gleich behandelt werden
			var near := Vector2(clampf(at.x, q.x, q.x + q.w), clampf(at.y, q.y, q.y + q.h))
			var d := near.distance_to(at)
			if d < best:
				best = d
				m = q
	if m.is_empty() or m.beh == "tuer":
		hud.toast("Keine Maschine in der Nähe.", 1.5)
	else:
		use_machine(m)


func _next_edit() -> void:
	var modes: Array = hud.edit_modes().map(func(e): return e[0])
	var i := modes.find(tool)
	for k in modes.size():
		i = (i + 1) % modes.size()
		if modes[i] != "*einfuegen" or not builder.clip.is_empty():
			set_tool(modes[i])
			return


func is_edit_tool(t: String) -> bool:
	return t in ["*ausschneiden", "*kopieren", "*einfuegen", "*abriss", "*siegel"]


## X: Menü zum Bearbeiten öffnen (mit dem zuletzt benutzten Punkt) oder schließen
func toggle_edit() -> void:
	if is_edit_tool(tool):
		set_tool("")
	else:
		set_tool(_edit_last)


var _edit_last := "*ausschneiden"


func set_tool(t: String) -> void:
	if t != "" and braucht_arme():
		return
	if t == "*siegel" and not siegel.frei():
		return
	if t == "*einfuegen" and builder.clip.is_empty():
		hud.toast("Noch nichts kopiert. Strg+C, dann einen Rahmen um die Anlage ziehen.")
		return
	if t != "" and not t.begins_with("*") and not unlocked.has(t):
		hud.toast("%s ist noch nicht freigeschaltet." % Defs.machines[t].name)
		return
	tool = t
	pour_mode = false
	_pick_cfg = {}
	if is_edit_tool(t) and t != "*einfuegen":
		_edit_last = t
	_line_start = Vector2i(-1, -1)
	machines.ghost = {}
	builder.reset()


# ---------------------------------------------------------------- Pipette, Einstellungen übertragen

var _pick_cfg := {}        # Pipette: {type, cfg}
var _cfg_clip := {}        # V: {type, cfg, dir}
var _cfg_done := {}        # bei diesem Tastendruck schon übertragen


## Mittelklick: Maschine unter der Maus samt Einstellungen zum Bauen wählen, ins Leere = Spitzhacke
func pipette() -> void:
	var c := _mouse_cell()
	var m: Dictionary = machines.at_cell(c.x, c.y)
	var type := ""
	if not m.is_empty():
		type = str(m.type)
	elif world.inside(c.x, c.y) and world.get_mat(c.x, c.y) == Defs.mid("mauer"):
		type = "wand"
	if type == "" or not Defs.machines[type].get("buildable", true):
		set_tool("")
		return
	set_tool(type)
	if tool != type:
		return                 # noch nicht freigeschaltet
	build_dir = 1
	if not m.is_empty() and m.beh != "band":
		# beim Band bestimmt die Zugrichtung, wohin es läuft
		build_dir = int(m.dir)
	if not m.is_empty() and (m.beh != "band" or m.cfg.has("stoffe")):
		_pick_cfg = {"type": type, "cfg": m.cfg.duplicate(true)}
		build_angle = int(m.cfg.get("angle", build_angle))


## V: Einstellungen der Maschine unter der Maus merken
func _take_cfg() -> void:
	var c := _mouse_cell()
	var m: Dictionary = machines.at_cell(c.x, c.y)
	if m.is_empty() or not (CFG_KEYS.has(m.beh) or m.beh in ["band", "aufzug", "sieb", "bohrer"]):
		hud.toast("Zeig auf eine Maschine mit Einstellungen.", 2.0)
		return
	_cfg_clip = {"type": m.type, "cfg": m.cfg.duplicate(true), "dir": int(m.dir)}
	hud.toast("Einstellungen von %s gemerkt. B halten und über andere fahren." % Defs.machines[m.type].name, 2.5)


## B halten: auf jede gleiche Maschine unter der Maus übertragen
func _give_cfg(m: Dictionary) -> void:
	if not Input.is_action_pressed("cfg_geben") or get_viewport().gui_get_focus_owner() is LineEdit:
		_cfg_done.clear()
		return
	if _cfg_clip.is_empty() or m.is_empty() or _cfg_done.has(m.id):
		return
	_cfg_done[m.id] = true
	if m.type != _cfg_clip.type:
		hud.toast("Gemerkt ist %s, das passt hier nicht." % Defs.machines[_cfg_clip.type].name, 2.0)
		return
	_send("req_config", [m.id, _cfg_clip.cfg.duplicate(true), _cfg_clip.dir])
	mobs._play(["mana_klein", m.x + m.w * 0.5, m.y + m.h * 0.5])
	hud.toast("Einstellungen übertragen.", 1.2)


# ---------------------------------------------------------------- Lagertruhe und Vorrat der Mutterpotato

const STORE_RANGE := 60.0


## how: "alles" | "gleiches" (nur was schon drin liegt) | "rein" / "raus" (mat, höchstens anzahl, 0 = alles) | "raus_alles"
@rpc("any_peer", "call_remote", "reliable")
func req_store(id: int, how: String, mat: int, anzahl: int = 0) -> void:
	if not is_host:
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	var p: Node2D = players.get(pid)
	var m: Dictionary = machines.list.get(id, {})
	if inv == null or p == null or m.is_empty() or not m.beh in ["lager", "ziel", "truhe"]:
		return
	if m.beh == "truhe" and not m.cfg.get("open", false):
		return
	if p.position.distance_to(Vector2(m.x + m.w * 0.5, m.y + m.h) * CELL) > STORE_RANGE * CELL:
		_toast_to(pid, "Geh näher heran: %s." % Defs.machines[m.type].name)
		return
	var into := how in ["alles", "gleiches", "rein"]
	if int(m.get("sg", 0)) > 0:
		siegel.oeffne(int(m.sg))
	var from: Dictionary = inv if into else m.buf
	var to: Dictionary = m.buf if into else inv
	var room: int = machines.buffer(m, 3000) - int(m.n) if into else inv_cap() - _inv_total(inv)
	var moved := 0
	for k in from.keys():
		if how == "gleiches" and not m.buf.has(k) or how in ["rein", "raus"] and k != mat:
			continue
		var n := mini(int(from[k]), room - moved)
		if anzahl > 0:
			n = mini(n, anzahl)
		if n <= 0:
			continue
		to[k] = int(to.get(k, 0)) + n
		_pay(from, {k: n})
		moved += n
	if moved == 0:
		_toast_to(pid, "Hier passt nichts mehr hinein." if room <= 0 and into else ("Dein Inventar ist voll." if room <= 0 else "Nichts Passendes da."))
		return
	m.n = int(m.n) + (moved if into else -moved)
	_machine_dirty[id] = true
	_mark_inv(pid)


## Einräumen (U): Was schon in einer Lagertruhe oder offenen Truhe in der Nähe liegt, wandert aus der Tasche dazu.
## behalten: Material-IDs, die in der Tasche bleiben (auf der Leiste). Die Mutterpotato bleibt außen vor.
@rpc("any_peer", "call_remote", "reliable")
func req_einraeumen(behalten: Array) -> void:
	if not is_host or not evo.arme():
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	var p: Node2D = players.get(pid)
	if inv == null or p == null:
		return
	var moved := 0
	var kisten := 0
	for m in vorrats_quellen(p.position):
		if m.beh == "ziel":
			continue
		var room: int = machines.buffer(m, 3000) - int(m.n)
		var hier := 0
		for k in m.buf.keys():
			if room - hier <= 0:
				break
			if behalten.has(k) or int(inv.get(k, 0)) <= 0:
				continue
			var n := mini(int(inv[k]), room - hier)
			m.buf[k] = int(m.buf[k]) + n
			_pay(inv, {k: n})
			hier += n
		if hier > 0:
			m.n = int(m.n) + hier
			_machine_dirty[m.id] = true
			moved += hier
			kisten += 1
	if moved == 0:
		_toast_to(pid, "Nichts zum Einräumen: Keine Truhe in der Nähe hat schon etwas von dem, was du trägst.")
		return
	_mark_inv(pid)
	_toast_to(pid, "%d Teile in %d %s eingeräumt." % [moved, kisten, "Truhe" if kisten == 1 else "Truhen"])


## Verhalten der gewählten Maschine, "" wenn gerade nichts gebaut wird
func tool_beh() -> String:
	return str(Defs.machines.get(tool, {}).get("behavior", ""))


## Wo trifft die Spitzhacke? Erstes Gelände auf dem Weg von der Hand zur Maus.
## Ergebnis {x, y, hard: Material-ID, die zu hart ist, oder 0}
func dig_target(to: Vector2) -> Dictionary:
	var t: Dictionary = Defs.tools.get(my_pick, {})
	var o: Vector2 = local.hand_pos() / CELL
	var v := to / CELL - o
	var l := minf(v.length(), float(t.get("reach", 30)))
	var d := v.normalized()
	var r := float(t.get("radius", 4))
	var s := 0.0
	var p := o
	while s <= l:
		p = o + d * s
		s += 0.5
		var x := int(floor(p.x))
		var y := int(floor(p.y))
		if not world.inside(x, y):
			continue
		var c: int = world.cells[y * world.W + x]
		if c == 0 or c == Defs.MACH or world.is_liquid(x, y) or world.is_loose(x, y):
			continue        # was schon lose liegt, hält die Spitzhacke nicht auf
		if c >= world.FIXED and Defs.passable[c & 127] == 1 and s < l - r:
			continue        # Bäume und Wurzeln davor nur, wenn man auf sie zeigt
		var m := c & 127
		var hard: bool = Defs.hardness[m] == 0 or c >= world.FIXED and Defs.level[m] > hacke_level(my_pick)
		return {"x": x, "y": y, "hard": m if hard else 0}
	return {"x": int(floor(p.x)), "y": int(floor(p.y)), "hard": 0}


## Wo wird aufgesammelt? Loses Material an der Maus, sonst das erste auf dem Weg dorthin. (-1, -1) = nichts da
func sammel_ziel(to: Vector2) -> Vector2i:
	var o: Vector2 = local.hand_pos() / CELL
	var v := to / CELL - o
	var l := minf(v.length(), float(Defs.tools.get(my_pick, {}).get("reach", 30)))
	var d := v.normalized()
	var z := Vector2i((o + d * l).floor())
	for q in _dig_offsets:
		if q.length_squared() > AUF_R * AUF_R:
			break
		if world.is_loose(z.x + q.x, z.y + q.y):
			return z
	var s := 0.0
	while s <= l:
		var c := Vector2i((o + d * s).floor())
		if world.is_loose(c.x, c.y):
			return c
		s += 0.5
	return Vector2i(-1, -1)


## Option „von selbst aufsammeln“: Loses direkt neben der Figur. Was an Maschinen liegt oder gerade ausgeschüttet wird, bleibt liegen.
func _sammel_nah() -> Vector2i:
	if local.flags & 2:
		_geschuettet = Time.get_ticks_msec()
	if not Defs.auto_sammeln or Time.get_ticks_msec() - _geschuettet < 4000:
		return Vector2i(-1, -1)
	var c := Vector2i(local.position / CELL) - Vector2i(0, 3)
	for q in _dig_offsets:
		if q.length_squared() > NAH_R * NAH_R:
			break
		var z: Vector2i = c + q
		if world.is_loose(z.x, z.y) and [Vector2i.ZERO, Vector2i(8, 0), Vector2i(-8, 0), Vector2i(0, 8)].all(func(o): return machines.at_cell(z.x + o.x, z.y + o.y).is_empty()):
			return z
	return Vector2i(-1, -1)


## F: Waffe ziehen, nochmal F: nächste Waffe
func _cycle_weapon() -> void:
	if my_weapons.is_empty():
		hud.toast("Du hast keine Waffe. Waffen baust du an der Werkbank.")
		return
	if tool != "*waffe":
		if weapon == "" or not my_weapons.has(weapon):
			weapon = my_weapons[0]
		set_tool("*waffe")
	else:
		var i := my_weapons.find(weapon)
		weapon = my_weapons[(i + 1) % my_weapons.size()]
	hud.toast(held.waffen_name(weapon), 1.2)


## Eine bestimmte Waffe ziehen (Leiste)
func use_weapon(key: String) -> void:
	if not my_weapons.has(key):
		hud.toast(("%s hast du noch nicht. Es gibt sie nur in Truhen." if Defs.weapons[key].get("truhe", false) else "%s hast du noch nicht. Waffen baust du an der Werkbank.") % Defs.weapons[key].name)
		return
	weapon = key
	set_tool("*waffe")


func build_list() -> Array:
	var out: Array = []
	for k in Defs.machine_order:
		if Defs.machines[k].get("buildable", true) and int(Defs.machines[k].get("regeln", 0)) <= evo.regeln:
			out.append(k)
	return out


## Finale in der Tiefe: Das Erdherz nimmt, was es noch braucht, und schlägt, wenn es alles hat
@rpc("any_peer", "call_remote", "reliable")
func req_herz(id: int) -> void:
	if not is_host or not evo.arme():
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	var p: Node2D = players.get(pid)
	var m: Dictionary = machines.list.get(id, {})
	if inv == null or p == null or m.is_empty() or m.beh != "erdherz" or p.position.distance_to(Vector2(m.x + m.w * 0.5, m.y + m.h) * CELL) > 60.0 * CELL:
		return
	if fabrik.herz:
		_toast_to(pid, "Das Erdherz schlägt. Alle Adern daheim geben das Doppelte.")
		return
	var gab := 0
	var fehlt: Dictionary = fabrik.herz_fehlt(m)
	for k in fehlt:
		var n := mini(int(fehlt[k]), int(inv.get(k, 0)))
		if n > 0:
			inv[k] = int(inv[k]) - n
			m.buf[k] = int(m.buf.get(k, 0)) + n
			gab += n
	if gab > 0:
		_mark_inv(pid)
		_machine_dirty[m.id] = true
	fehlt = fabrik.herz_fehlt(m)
	if fehlt.is_empty():
		fabrik.herz = true
		for peer in ready_peers:
			rpc_id(peer, "rx_herz")
		mobs._play(["mana_klein", m.x + m.w * 0.5, m.y + m.h * 0.5])
		_broadcast_toast("Das Erdherz schlägt wieder! Alle Adern geben von jetzt an das Doppelte.")
		return
	var l: Array = []
	for k in fehlt:
		l.append("%d %s" % [fehlt[k], Defs.mat_name(k)])
	_toast_to(pid, "Das Erdherz schläft noch. Es fehlen: " + ", ".join(l))


@rpc("authority", "call_remote", "reliable")
func rx_herz() -> void:
	fabrik.herz = true


## Spitzhacken, die es in dieser Welt gibt
func tool_list() -> Array:
	return Defs.tool_order.filter(func(k): return int(Defs.tools[k].get("regeln", 0)) <= evo.regeln)


## Ist die Tiefe durch hartes Gestein in Schichten geteilt? (Welten ab 1.0, nur daheim)
func schichten() -> bool:
	return evo.regeln >= 5 and map_version in [3, 4]


## Härtestes Gestein, das diese Spitzhacke bricht. Ab der Sternenzeit kommt die Runenspitzhacke auch durch die Herzschale.
func hacke_level(key: String) -> int:
	var l := int(Defs.tools.get(key, {}).get("level", 0))
	return l + 1 if l >= 4 and tier >= 7 else l


## Was braucht man für dieses Gestein? ("" = geht gar nicht)
func hacke_fuer(mat: int) -> String:
	for k in tool_list():
		if hacke_level(k) >= Defs.level[mat]:
			return str(Defs.tools[k].name)
	for k in tool_list():
		if int(Defs.tools[k].level) == 4 and Defs.level[mat] == 5:
			return "%s in der Sternenzeit" % Defs.tools[k].name
	return ""


## Schicht an einer Stelle (Zellen): 0 = oben, dann eine Nummer je harter Grenze
func schicht(c: Vector2) -> int:
	return WorldGen.schicht(c.x, c.y) if schichten() else 0


var _schicht_zuletzt := 0


func _melde_schicht() -> void:
	var L := schicht(local.position / CELL)
	if L > _schicht_zuletzt:
		hud.toast(WorldGen.schicht_text(L, map_version), 5.0)
	_schicht_zuletzt = L


func cycle_spray(d: int) -> void:
	var ids: Array = []
	for id in Defs.item_ids():
		if int(my_inv.get(id, 0)) > 0:
			ids.append(id)
	if ids.is_empty():
		spray_mat = -1
		return
	var i := ids.find(spray_mat)
	spray_mat = ids[posmod(i + d, ids.size())] if i >= 0 else ids[0]


## Was liegt unter der Maus? [Material-ID, Art] mit Art "lose" | "fluessig" | "band"; [] = nichts Bewegliches
func maus_material() -> Array:
	var c := _mouse_cell()
	for q in [Vector2i.ZERO, Vector2i(0, 1)]:
		# Bandteilchen liegen eine Zeile über dem Band
		var m: Dictionary = machines.at_cell(c.x, c.y + 1) if q.y == 1 else {}
		if not m.is_empty() and machines.carries(m) and m.beh == "band":
			var best := -1
			var weit := 1.2
			for i in m.ip.size():
				var d := absf(machines.band_item_x(m, m.ip[i]) - (c.x + 0.5))
				if d < weit:
					weit = d
					best = int(m.im[i])
			if best > 0:
				return [best, "band"]
	if world.is_loose(c.x, c.y):
		return [world.get_mat(c.x, c.y), "lose"]
	if world.is_liquid(c.x, c.y):
		return [world.get_mat(c.x, c.y), "fluessig"]
	# fester Boden nur mit gehaltenem Alt, sonst stört das Schild beim Graben
	if Input.is_action_pressed("fabrik") and world.get_mat(c.x, c.y) > 0 and machines.at_cell(c.x, c.y).is_empty():
		return [world.get_mat(c.x, c.y), "fest"]
	return []


func _mouse_cell() -> Vector2i:
	var p := aim_pos()
	return Vector2i(int(floor(p.x / CELL)), int(floor(p.y / CELL)))


func _handle_tools() -> void:
	if local == null:
		return
	var mp := aim_pos()
	var mc := _mouse_cell()
	local.aim = mp
	local.flags &= ~(3 | 32)
	sammelt = false
	if not evo.arme() or local.flags & 64:
		machines.ghost = {}
		machines.dig_mark = {}
		machines.hover_id = 0
		return
	var hover: Dictionary = machines.at_cell(mc.x, mc.y)
	machines.hover_id = hover.get("id", 0)
	var in_range := local.position.distance_to(mp) <= DIG_RANGE * CELL
	machines.dig_mark = {}
	_give_cfg({} if hud.blocks_mouse() else hover)
	if hud.blocks_mouse():
		machines.ghost = {}
		return
	# Rechtsklick auf eine Werkbank, Truhe oder Lagertruhe öffnet sie, sonst Wurzelarme: beides geht mit jedem Werkzeug
	if _rmb_edge and hover.get("beh", "") == "werkbank" and _bank_nah(hover, local.position):
		use_machine(hover)
	elif _rmb_edge and _kiste_nah(hover):
		use_machine(hover)             # Truhe oder Lagertruhe: Rechtsklick öffnet sie
	elif _rmb_edge and hover.get("beh", "") == "band" and hover.get("cfg", {}).has("stoffe"):
		hud.open_config(hover.id)      # Filterband: Rechtsklick öffnet die Filter
	elif _rmb_edge:
		var msg: String = local.shoot_root(mp)
		if msg != "":
			hud.toast(msg, 2.0)
	if (_pad_pour or Input.is_action_pressed("schuetten")) and not get_viewport().gui_get_focus_owner() is LineEdit:
		if spray_mat < 0 or int(my_inv.get(spray_mat, 0)) <= 0:
			cycle_spray(1)
		if spray_mat >= 0:
			local.flags |= 2
			local.spray_color = Defs.colors[spray_mat]
			if _frame % 2 == 0:
				_send("req_spray", [local.hand_pos(), mp, spray_mat])
	# E halten: loses Material aufsammeln, geht mit jedem Werkzeug und auch während des Grabens
	var auf := Vector2i(-1, -1)
	if not is_edit_tool(tool) and not get_viewport().gui_get_focus_owner() is LineEdit \
			and (Input.is_action_pressed("benutzen") or Defs.pad.active and Defs.pad.held(JOY_BUTTON_X)):
		auf = sammel_ziel(mp)
		if auf.x < 0:
			auf = _sammel_nah()
	elif Defs.auto_sammeln and tool == "":
		auf = _sammel_nah()
	if auf.x >= 0:
		sammelt = true
		if _auf_cd <= 0.0:
			_auf_cd = 0.1
			_send("req_aufsammeln", [auf.x, auf.y])
	if is_edit_tool(tool):
		if tool != "*einfuegen":
			machines.ghost = {}
		builder.handle(tool, mc, _lmb_edge, _lmb, _lmb_release)
		return
	if tool == "":
		machines.ghost = {}
		if spray_mat >= 0 and int(my_inv.get(spray_mat, 0)) <= 0:
			spray_mat = -1
		if spray_mat < 0:
			cycle_spray(1)
		var t: Dictionary = Defs.tools.get(my_pick, {})
		var dt := dig_target(mp)
		machines.dig_mark = {"x": dt.x, "y": dt.y, "r": mini(dig_radius(t), DIG_R), "ok": dt.hard == 0}
		if sammelt and not _lmb:
			machines.dig_mark = {"x": auf.x, "y": auf.y, "r": AUF_R, "ok": true}
		if _lmb and not (local.flags & 2):
			local.flags |= 1
			if _dig_cd <= 0.0:
				_dig_cd = float(t.get("cooldown", 0.25))
				_send("req_dig", [dt.x, dt.y])
		return
	if tool == "*waffe":
		machines.ghost = {}
		local.flags |= 32
		local.weapon = weapon
		if _lmb and _attack_cd <= 0.0 and Defs.weapons.has(weapon):
			_attack_cd = float(Defs.weapons[weapon].get("cooldown", 0.4)) / fx("mal_waffentempo", 1.0) / (1.0 + held.mein_wert("angriffstempo"))
			var ammo := Defs.mid(str(Defs.weapons[weapon].get("ammo", "")))
			if ammo < 0 or int(my_inv.get(ammo, 0)) > 0:
				local.play_attack(weapon)
			_send("req_attack", [weapon, mp])
		return
	# Baumodus
	var d: Dictionary = Defs.machines[tool]
	if str(d.get("line", "")) != "":
		_handle_line(d, mc)
		return
	var gx := mc.x - int(d.w) / 2
	var gy := mc.y - int(d.h) / 2
	var fest: Vector2i = raster.setze(tool, gx, gy)
	gx = fest.x
	gy = fest.y
	if str(d.behavior) == "setzling":
		for k in 24:          # rastet am Boden unter oder über der Maus ein
			var v := (k + 1) / 2 * (1 if k % 2 == 0 else -1)
			if machines.can_place(tool, gx, gy + v):
				gy += v
				break
	var ok: bool = in_range and machines.can_place(tool, gx, gy) and _can_afford(mein_vorrat(), tool)
	machines.ghost = {"type": tool, "x": gx, "y": gy, "dir": build_dir, "angle": build_angle, "ok": ok}
	if _lmb_edge and ok:
		var cfg := {}
		if _pick_cfg.get("type", "") == tool:
			# mit der Pipette aufgenommen: Einstellungen mitgeben, der Winkel bleibt drehbar
			cfg = _pick_cfg.cfg.duplicate(true)
			if cfg.has("angle"):
				cfg.angle = build_angle
		_send("req_build", [tool, gx, gy, build_dir, build_angle, cfg])


## Linien bauen: Taste drücken = Anfang, ziehen, loslassen = bauen
func _handle_line(d: Dictionary, mc: Vector2i) -> void:
	var band := str(d.behavior) == "band"
	if _lmb_edge:
		_line_start = mc
	var dragging := _line_start.x >= 0 and (_lmb or _lmb_release)
	var start: Vector2i = _line_start if dragging else mc
	var end: Vector2i = mc if dragging else start
	var dir := build_dir
	var joints: Array = []
	if band:
		var sn: Dictionary = machines.band_snap(start, end, dragging)
		start = sn.start
		end = sn.end
		joints = sn.joints
		if sn.dir != 0:
			dir = sn.dir
		elif end.x != start.x:
			# frei gezogen: läuft in Zugrichtung, R kehrt um
			dir = (1 if end.x > start.x else -1) * build_dir
		if raster.an:
			var rb: Array = raster.band(start, end, joints, dir, int(d.h))
			start = rb[0]
			end = rb[1]
	if raster.an and str(d.behavior) in ["aufzug", "rohr"]:
		start = Vector2i(raster.halb(start.x), raster.halb(start.y))
		end = Vector2i(raster.halb(end.x), raster.halb(end.y))
	if str(d.behavior) == "aufzug":
		start = machines.lift_ground(start, int(d.w))
		end = Vector2i(start.x, mini(end.y, start.y) if dragging else start.y)
	var plan: Dictionary = machines.line_plan(tool, start.x, start.y, end.x, end.y, dir)
	var cost := Defs.cost_ids(tool, plan.len)
	var near := local.position.distance_to(Vector2(start) * CELL) <= (DIG_RANGE + 30) * CELL
	var ok: bool = plan.ok and near and _has(mein_vorrat(), cost)
	var why: String = plan.why
	if not near:
		why = "zu weit weg"
	elif plan.ok and not _has(mein_vorrat(), cost):
		why = fehlt_text(mein_vorrat(), cost)
	elif plan.ok and not joints.is_empty():
		why = ""
	machines.ghost = {"type": tool, "plan": plan, "ok": ok, "want_end": end, "cost": cost, "why": why, "joints": joints}
	if _lmb_release and _line_start.x >= 0:
		if ok:
			_send("req_build_line", [tool, start.x, start.y, end.x, end.y, dir, _pick_cfg.cfg.duplicate(true) if _pick_cfg.get("type", "") == tool else {}])
		elif why != "":
			hud.toast("%s: %s" % [d.name, why], 2.0)
		_line_start = Vector2i(-1, -1)


func _can_afford(inv: Dictionary, type: String) -> bool:
	return _has(inv, Defs.cost_ids(type))


func _has(inv: Dictionary, c: Dictionary) -> bool:
	for id in c:
		if int(inv.get(id, 0)) < c[id]:
			return false
	return true


func _pay(inv: Dictionary, c: Dictionary) -> void:
	for id in c:
		inv[id] = int(inv.get(id, 0)) - c[id]
		if inv[id] <= 0:
			inv.erase(id)


# ---------------------------------------------------------------- Vorrat in der Nähe (Tasche + Truhen)

## Truhen, deren Inhalt beim Bauen, Herstellen und Brauen mitzählt: Lagertruhen, offene Truhen und der Vorrat der
## Mutterpotato in Reichweite. Versiegelte Werke bleiben zu.
func vorrats_quellen(pos: Vector2) -> Array:
	var out: Array = []
	for m in machines.list.values():
		var b := str(m.get("beh", ""))
		if not b in ["lager", "ziel", "truhe"] or int(m.get("n", 0)) <= 0 or int(m.get("sg", 0)) > 0:
			continue
		if b == "truhe" and not m.cfg.get("open", false):
			continue
		if pos.distance_to(Vector2(m.x + m.w * 0.5, m.y + m.h) * CELL) <= STORE_RANGE * CELL:
			out.append(m)
	return out


## Tasche und Truhen zusammengezählt: {mat_id: anzahl}
func vorrat(inv: Dictionary, quellen: Array) -> Dictionary:
	var pool := inv.duplicate()
	for m in quellen:
		for k in m.buf:
			pool[k] = int(pool.get(k, 0)) + int(m.buf[k])
	return pool


var _nah_cache := {}
var _nah_frame := -1000


## Eigener Vorrat (Tasche + Truhen in der Nähe) für Bauvorschau und Fenster, alle 10 Bilder neu gezählt
func mein_vorrat() -> Dictionary:
	if local == null:
		return my_inv
	if _frame - _nah_frame >= 10 or _frame < _nah_frame:
		_nah_frame = _frame
		_nah_cache = vorrat(my_inv, vorrats_quellen(local.position))
	return _nah_cache


## Wie viel davon liegt in Truhen statt in der Tasche?
func aus_truhen(c: Dictionary) -> int:
	var n := 0
	for id in c:
		n += maxi(0, mini(int(c[id]), int(mein_vorrat().get(id, 0))) - int(my_inv.get(id, 0)))
	return n


## Was fehlt noch? Leer, wenn alles da ist. Text wie „fehlt: 12 Eisen, 4 Holz“ über fehlt_text().
func fehlt(have: Dictionary, c: Dictionary) -> Dictionary:
	var out := {}
	for id in c:
		var n := int(c[id]) - int(have.get(id, 0))
		if n > 0:
			out[id] = n
	return out


func fehlt_text(have: Dictionary, c: Dictionary) -> String:
	var f := fehlt(have, c)
	return "" if f.is_empty() else "fehlt: " + Defs.ids_text(f)


## Host: Beutel für eine Bezahlung. Bezahlt wird aus b.pool wie aus einer Tasche, danach rechnet _abrechnen(b) ab:
## erst die Tasche, dann die Truhen in der Nähe. Nur für Dinge, die nichts abreißen (sonst zählte ein Truheninhalt doppelt).
func _beutel(pid: int) -> Dictionary:
	var inv = _inv_for(pid)
	if inv == null:
		return {}
	var p: Node2D = players.get(pid)
	var q: Array = vorrats_quellen(p.position) if p != null else []
	var pool := vorrat(inv, q)
	return {"inv": inv, "quellen": q, "pool": pool, "vorher": pool.duplicate(), "pid": pid}


func _abrechnen(b: Dictionary) -> void:
	var inv: Dictionary = b.inv
	var keys := {}
	for k in b.vorher:
		keys[k] = true
	for k in b.pool:
		keys[k] = true
	for k in keys:
		var weg := int(b.vorher.get(k, 0)) - int(b.pool.get(k, 0))
		if weg < 0:
			inv[k] = int(inv.get(k, 0)) - weg          # Dazugekommenes landet in der Tasche
			continue
		var t := mini(weg, int(inv.get(k, 0)))
		if t > 0:
			_pay(inv, {k: t})
			weg -= t
		for m in b.quellen:
			if weg <= 0:
				break
			var n := mini(weg, int(m.buf.get(k, 0)))
			if n <= 0:
				continue
			_pay(m.buf, {k: n})
			m.n = maxi(0, int(m.n) - n)
			_machine_dirty[m.id] = true
			weg -= n
	_mark_inv(b.pid)


## Anfrage an den Host – im Host-Fall direkt ausführen
func _send(method: String, args: Array) -> void:
	if is_host:
		callv(method, args)
	else:
		callv("rpc_id", [1, method] + args)


func _sid() -> int:
	var s := multiplayer.get_remote_sender_id()
	return 1 if s == 0 else s


# ---------------------------------------------------------------- Host: Anfragen

func _ensure_inv(pname: String) -> void:
	if not inventories.has(pname):
		inventories[pname] = Defs.start_inventory.duplicate()
	if not weapons_owned.has(pname):
		weapons_owned[pname] = Defs.start_weapons.duplicate()
	if not picks.has(pname) or not Defs.tools.has(picks[pname]):
		picks[pname] = Defs.tool_order[0]
	if not hp.has(pname):
		hp[pname] = max_hp(pname)


func _inv_for(pid: int):
	if not peer_names.has(pid):
		return null
	return inventories.get(peer_names[pid])


func _inv_total(inv: Dictionary) -> int:
	var n := 0
	for k in inv:
		n += int(inv[k])
	return n


func _mark_inv(pid: int) -> void:
	_inv_dirty[pid] = true


## Ausstellung für Bildschirmfotos (--schau): Maschinen in zwei Reihen über dem Start, Gegner daneben
func _schau() -> void:
	var x0 := spawn.x - 60
	var y0 := spawn.y - 70
	var x := x0
	for t in ["sieb", "trichter", "verteiler", "werfer", "tuer", "bett", "werkbank", "ofen", "stampfer", "bohrer", "lager", "giesserei", "faeller", "wasserrad", "windrad", "pumpe", "kessel", "hammer", "grube", "generator", "mast", "speicher", "wickler", "eofen", "sensor", "schalter", "bahnhof", "stuetze", "basaltbohrer", "gewaechshaus", "raffinerie", "schleifer", "managlut", "teleport", "rampe", "rakete", "fracht", "heizung"]:
		var d: Dictionary = Defs.machines[t]
		var m: Dictionary = machines.create(t, x, y0 - int(d.h), 1, 60)
		m.prog = 1
		m.n = 20
		m.fuel = 3
		m.buf = {Defs.mid("erde"): 20}
		x += int(d.w) + 3
	x = x0
	var y1 := y0 + 30
	machines.create("band", x, y1, 1, 0, 30, 2)
	machines.create("aufzug", x + 32, y1 - 18, 1, 0, 3, 20)
	x += 40
	for k in 3:
		var c: Dictionary = machines.create("truhe", x, y1 - 6, 1, 0)
		c.cfg = {"tier": k, "guards": [], "open": false}
		x += 11
	var o: Dictionary = machines.create("truhe", x, y1 - 6, 1, 0)
	o.cfg = {"tier": 0, "guards": [], "open": true}
	var mx := spawn.x + 18.0
	for t in Defs.mobs:
		if Defs.mobs[t].get("boss", false):
			continue
		var mm := {"id": mobs.next_id, "type": t, "x": mx, "y": float(spawn.y) - 2.0, "vx": 0.0, "vy": 0.0, "hp": 9999.0, "cd": 999, "jt": 9999, "ground": true, "face": -1}
		mobs.next_id += 1
		mobs.list.append(mm)
		mx += float(Defs.mobs[t].get("size", 6)) + 4.0
	mobs.list[1].root = 600


## Gewählte Figur aus den Einstellungen
func my_figur() -> String:
	if _test_figur != "":
		return Defs.figur(_test_figur)
	var c := ConfigFile.new()
	c.load(Net.SETTINGS)
	return Defs.figur(str(c.get_value("spieler", "figur", "")))


## Figur wechseln (Menü): speichern, anzeigen, dem Host melden
func change_figur(key: String) -> void:
	key = Defs.figur(key)
	var c := ConfigFile.new()
	c.load(Net.SETTINGS)
	c.set_value("spieler", "figur", key)
	c.save(Net.SETTINGS)
	if local:
		local.set_figur(key)
		if is_host and held:
			held.figur_gewechselt(1)
	if not is_host and multiplayer.has_multiplayer_peer():
		rpc_id(1, "req_figur", key)


@rpc("any_peer", "call_remote", "reliable")
func req_figur(key: String) -> void:
	if not is_host:
		return
	var p: Node2D = players.get(_sid())
	if p:
		p.set_figur(key)
		held.figur_gewechselt(_sid())


# ---------------------------------------------------------------- Stufen, Mana, Fähigkeiten, Tränke (scripts/held.gd)

@rpc("any_peer", "call_remote", "reliable")
func req_wirke(key: String, aim: Vector2) -> void:
	if is_host and evo.arme():
		held.wirke(_sid(), key, aim)


@rpc("any_peer", "call_remote", "reliable")
func req_lerne(key: String) -> void:
	if is_host:
		held.lerne(_sid(), key)


@rpc("any_peer", "call_remote", "reliable")
func req_verlerne() -> void:
	if is_host:
		held.zuruecksetzen(_sid())


@rpc("any_peer", "call_remote", "reliable")
func req_trinke(mat: int) -> void:
	if is_host:
		held.trinke(_sid(), mat)


@rpc("any_peer", "call_remote", "reliable")
func req_braue(key: String) -> void:
	if is_host and _darf_werken(_sid()):
		held.braue(_sid(), key)


@rpc("authority", "call_remote", "reliable")
func rx_held(d: Dictionary) -> void:
	held.rx(d)


## Rückstoß oder Sprung aus einer Fähigkeit
@rpc("authority", "call_remote", "reliable")
func rx_sprung(v: Vector2) -> void:
	if local:
		local.vel += v
		local.on_ground = false


## Perk der Figur eines Spielers ({} wenn keiner)
func perk_of(pid: int) -> Dictionary:
	var p: Node2D = players.get(pid)
	return held.perk_stark(p.pname, Defs.perk(p.figur)) if p else {}


## Host: Ein Gegner wurde besiegt (m.by = wer zuletzt getroffen hat)
func on_kill(m: Dictionary) -> void:
	var pid := int(m.get("by", 0))
	held.bei_kill(m)
	var pk := perk_of(pid)
	if str(pk.get("art", "")) != "naehrend":
		return
	var at: Vector2 = players[pid].position / CELL
	var heal := float(pk.get("heilung", 6))
	for q in players:
		var pc: Vector2 = players[q].position / CELL
		var pname: String = peer_names.get(q, "")
		if pname == "" or pc.distance_to(at) > float(pk.get("radius", 70)):
			continue
		if float(hp.get(pname, max_hp(pname))) < max_hp(pname):
			_set_hp(q, minf(max_hp(pname), float(hp[pname]) + heal))
		mobs._event(["heilung", pc.x, pc.y - 5.0])


## Alles, was ein Gast zum Laden der Welt braucht. reise = er war schon da und steht jetzt neben der Rakete
func init_daten(pid: int, reise: bool = false) -> Dictionary:
	var pname: String = peer_names[pid]
	var data := {
		"seed": seed_value, "spawn": spawn, "name": save_name,
		"cells": world.cells.compress(FileAccess.COMPRESSION_ZSTD), "size": world.cells.size(),
		"machines": machines.list.values(), "delivered": delivered, "tier": tier,
		"inv": inventories[pname], "you": pname,
		"names": peer_names, "day_t": day_t, "nights": nights,
		"weapons": weapons_owned[pname], "hp": hp[pname], "bed": beds.get(pname, null),
		"pick": picks[pname], "map": map_version, "w": world.W, "h": world.H,
		"tech": [tech_done, tech_active, tech_prog, tech_queue], "evo": evo.stand(), "fabrik": fabrik.stand(), "antrieb": antrieb.stand(), "siegel": siegel.bild(), "sterne": sterne.bild(), "quests": quests.bild(), "bosse": bosse.stand(),
	}
	if reise:
		data.pos = players[pid].position
	return data


@rpc("any_peer", "call_remote", "reliable")
func req_hello(pname: String, sig: String) -> void:
	if not is_host:
		return
	var pid := _sid()
	if not initialized or ready_peers.has(pid):
		return          # noch im Ladebild (der Client fragt wieder) oder schon bedient
	if sig != Defs.mod_signature:
		rpc_id(pid, "rx_kick", "Andere Spielversion oder Mods.\nHost: %s\nDu: %s\nIm Hauptmenü unter Optionen → „Jetzt nach Updates suchen“ aktualisieren." % [Defs.mod_signature, sig])
		return
	pname = pname.strip_edges().substr(0, 20)
	if pname == "":
		pname = "Knolle"
	for other in peer_names:
		if other != pid and peer_names[other] == pname:
			pname = "%s_%d" % [pname, pid % 1000]
	peer_names[pid] = pname
	_ensure_inv(pname)
	var p := _add_player(pid, pname)
	p.position = Vector2(spawn.x * CELL, spawn.y * CELL - 1)
	rpc_id(pid, "rx_init", init_daten(pid))
	ready_peers[pid] = true
	_broadcast_toast("%s ist beigetreten." % pname)


## Spitzhacke: Gewachsenes bricht los und bleibt als loses Material liegen. Ins Inventar kommt es erst mit
## req_aufsammeln. Ausnahmen: Bäume, Flüssigkeiten und Mauern, die nicht als loser Haufen liegen können.
@rpc("any_peer", "call_remote", "reliable")
func req_dig(cx: int, cy: int) -> void:
	if not is_host or not evo.arme():
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	if inv == null:
		return
	var p: Node2D = players.get(pid)
	var t: Dictionary = Defs.tools.get(picks.get(peer_names[pid], ""), {})
	if p == null or t.is_empty() or p.sleeping_bed != 0:
		return
	var now := Time.get_ticks_msec()
	if now - int(_dig_at.get(pid, -10000)) < int(float(t.get("cooldown", 0.25)) * 700.0):
		return
	if p.position.distance_to(Vector2(cx, cy) * CELL) > (float(t.get("reach", 30)) + 14.0) * CELL:
		return
	_dig_at[pid] = now
	var r := mini(dig_radius(t), DIG_R)
	var lvl := hacke_level(str(picks.get(peer_names.get(pid, ""), "holz")))
	var power := float(t.get("power", 1))
	var scoop: bool = world.is_liquid(cx, cy)
	# Bäume fallen als Ganzes – kein loser Schutt. Entscheidend ist, was dem Klick am nächsten liegt:
	# ist das ein Baum, fällt er; sonst wird normal gegraben und Bäume ringsum bleiben stehen.
	for o in _dig_offsets:
		if o.length_squared() > 9:
			break
		var tx: int = cx + o.x
		var ty: int = cy + o.y
		if world.get_mat(tx, ty) <= 0:
			continue
		if world.is_tree(tx, ty):
			_fell(pid, inv, tx, ty)
			return
		break
	var total := _inv_total(inv)
	var got := 0
	var last := 0
	var hard := 0
	var lose := false
	var voll := false
	for o in _dig_offsets:
		if o.length_squared() > r * r:
			break
		var x: int = cx + o.x
		var y: int = cy + o.y
		if not scoop and world.is_liquid(x, y):
			continue
		if world.is_tree(x, y):
			continue
		if world.is_loose(x, y):
			lose = true
			continue
		var pulver: bool = Defs.kind[world.get_mat(x, y)] == Defs.POWDER
		if not pulver and total >= inv_cap():
			voll = true
			continue
		var m: int = world.take(x, y, lvl, power)
		if m > 0:
			last = m
			if pulver:
				world.set_cell(x, y, m)
			else:
				inv[m] = int(inv.get(m, 0)) + 1
				got += 1
				total += 1
		elif m == -2:
			hard = world.get_mat(x, y)
	if got > 0:
		_mark_inv(pid)
	if last > 0:
		mobs._event(["brocken", cx, cy, last])
	elif hard > 0:
		mobs._event(["klirr", cx, cy])
		var need := hacke_fuer(hard)
		if Defs.hardness[hard] == 0 or need == "":
			_hint(pid, "%s lässt sich nicht abbauen." % Defs.mat_name(hard))
		else:
			_hint(pid, "%s ist zu hart. Du brauchst: %s (Werkbank)" % [Defs.mat_name(hard), need])
	elif voll:
		_hint(pid, "Dein Inventar ist voll.")
	elif lose:
		_hint(pid, "Das liegt schon lose. E (Gamepad: X) halten sammelt es auf.")


## Loses Material rund um (cx, cy) ins Inventar nehmen. Gewachsenes bleibt, wo es ist.
@rpc("any_peer", "call_remote", "reliable")
func req_aufsammeln(cx: int, cy: int) -> void:
	if not is_host or not evo.arme():
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	var p: Node2D = players.get(pid)
	if inv == null or p == null or p.sleeping_bed != 0:
		return
	var now := Time.get_ticks_msec()
	if now - int(_auf_at.get(pid, -10000)) < 70:
		return
	var t: Dictionary = Defs.tools.get(picks.get(peer_names[pid], ""), {})
	if p.position.distance_to(Vector2(cx, cy) * CELL) > (float(t.get("reach", 30)) + 14.0) * CELL:
		return
	_auf_at[pid] = now
	var frei := inv_cap() - _inv_total(inv)
	var last := 0
	for o in _dig_offsets:
		if o.length_squared() > AUF_R * AUF_R:
			break
		if not world.is_loose(cx + o.x, cy + o.y):
			continue
		if frei <= 0:
			_hint(pid, "Dein Inventar ist voll.")
			break
		var m: int = world.take(cx + o.x, cy + o.y)
		if m > 0:
			inv[m] = int(inv.get(m, 0)) + 1
			frei -= 1
			last = m
	if last > 0:
		_mark_inv(pid)
		mobs._event(["brocken", cx, cy, last])


## Rollende Knolle drückt lockere Erde weg (evolution.gd)
@rpc("any_peer", "call_remote", "reliable")
func req_ram(foot: Vector2i, dir: int, tief: bool) -> void:
	if is_host:
		evo.ram(_sid(), foot, dir, tief)


## Ohne Arme kommt man aus Höhlen nicht heraus: Die Mutterpotato holt einen zurück
@rpc("any_peer", "call_remote", "reliable")
func req_heim() -> void:
	if not is_host or evo.arme():
		return
	var pid := _sid()
	var p: Node2D = players.get(pid)
	if p == null:
		return
	var pos := Vector2(spawn.x * CELL, spawn.y * CELL - 1)
	mobs._event(["mana", p.position.x / CELL, p.position.y / CELL - 4.0])
	p.position = pos
	p.target = pos
	if pid == 1:
		rx_respawn(pos, "Die Mutterpotato holt dich zurück.")
	else:
		rpc_id(pid, "rx_respawn", pos, "Die Mutterpotato holt dich zurück.")


## Ganzen Baum fällen: Holz und Laub zählen voll (Laub ist Rohstoff zum Weiterverarbeiten). Der Stumpf bleibt und treibt nach einigen
## Minuten neu aus; wer den Stumpf selbst abhackt, nimmt ihn mit, dann wächst dort nichts mehr.
func _fell(pid: int, inv: Dictionary, x: int, y: int) -> void:
	var space := inv_cap() - _inv_total(inv)
	if space <= 0:
		_hint(pid, "Dein Inventar ist voll.")
		return
	var res: Dictionary = world.fell_tree(x, y, true)
	if res.cells.is_empty():
		# nur noch der Stumpf: der geht jetzt mit, dann wächst hier nichts mehr
		res = world.fell_tree(x, y, false)
		if res.cells.is_empty():
			return
		for k in range(stumps.size() - 1, -1, -1):
			if not world.is_tree(int(stumps[k][0]), int(stumps[k][1]) - 1) and not world.is_tree(int(stumps[k][0]), int(stumps[k][1])):
				stumps.remove_at(k)
		antrieb.gefaellt(res, true)
	else:
		merke_stumpf(res, REGROW_MIN, REGROW_MAX)
		antrieb.gefaellt(res, false)
	var got := 0
	var mats: Dictionary = res.mats
	for m in mats:
		var n: int = int(mats[m])
		n = mini(n, space - got)
		if n <= 0:
			continue
		inv[m] = int(inv.get(m, 0)) + n
		got += n
	_mark_inv(pid)
	if got < res.cells.size() and space - got <= 0:
		_hint(pid, "Dein Inventar ist voll – ein Teil des Baums ist verloren.")
	var cl: Array = res.cells
	for k in mini(10, cl.size()):
		var i: int = cl[randi() % cl.size()]
		var m := 0
		for mm in mats:
			m = mm
			if Defs.tree_wood[mm] == 0:
				break
		mobs._event(["brocken", i % world.W, i / world.W, m])


## Aus diesem Stumpf wächst nach lo bis hi Sekunden ein neuer Baum
func merke_stumpf(res: Dictionary, lo: float, hi: float) -> void:
	if res.stump.x < 0 or res.cells.size() < 15:
		return
	res.stump = antrieb.heimholen(res.stump)
	for st in stumps:
		if absi(int(st[0]) - res.stump.x) <= 2 and absi(int(st[1]) - res.stump.y) <= 2:
			return
	stumps.append([res.stump.x, res.stump.y, play_t + randf_range(lo, hi)])


## Stümpfe treiben neu aus, sobald sie fällig sind und darüber Platz ist
func _tick_stumps() -> void:
	var k := stumps.size() - 1
	while k >= 0:
		var st: Array = stumps[k]
		var sx := int(st[0])
		var sy := int(st[1])
		if not world.is_tree(sx, sy - 1) and not world.is_tree(sx, sy):
			stumps.remove_at(k)          # Stumpf ist weg (abgebaut, überbaut)
		elif play_t >= float(st[2]):
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([seed_value, sx, sy, int(play_t)])
			if world.regrow(sx, sy, map_version, rng):
				stumps.remove_at(k)
			else:
				st[2] = play_t + 60.0       # kein Platz: später nochmal
		k -= 1


## Hinweis an einen Spieler, höchstens alle drei Sekunden
func _hint(pid: int, msg: String) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_hint_at.get(pid, -10000)) > 3000:
		_hint_at[pid] = now
		_toast_to(pid, msg)


@rpc("any_peer", "call_remote", "reliable")
func req_craft_tool(key: String) -> void:
	if not is_host or not evo.arme():
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	if inv == null or not key in tool_list() or not _darf_werken(pid):
		return
	var pname: String = peer_names[pid]
	if int(Defs.tools[key].level) <= int(Defs.tools[picks[pname]].level):
		return
	var bt := _beutel(pid)
	var cost := Defs.tool_cost_ids(key, evo.regeln, bt.pool)
	if not _has(bt.pool, cost):
		_toast_to(pid, "%s: %s." % [Defs.tools[key].name, fehlt_text(bt.pool, cost)])
		return
	_pay(bt.pool, cost)
	_abrechnen(bt)
	picks[pname] = key
	_send_weapons(pid)
	_broadcast_toast("%s hat jetzt die %s!" % [pname, Defs.tools[key].name])


@rpc("any_peer", "call_remote", "reliable")
func req_open(id: int) -> void:
	if not is_host or not evo.arme():
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	var p: Node2D = players.get(pid)
	var m: Dictionary = machines.list.get(id, {})
	if inv == null or p == null or m.is_empty() or m.beh != "truhe":
		return
	if m.cfg.get("open", false):
		_lager_auf(pid, id)
		return
	var c := Vector2(m.x + m.w * 0.5, m.y + m.h)
	if p.position.distance_to(c * CELL) > OPEN_RANGE * CELL:
		_toast_to(pid, "Geh näher an die Truhe.")
		return
	var left: int = m.cfg.get("guards", []).size()
	if left > 0:
		_toast_to(pid, "Die Truhe wird noch bewacht (%d)." % left)
		return
	# Die Beute bleibt in der Truhe liegen: herausgezogen wird im Truhenfenster (req_store), Waffen gibt es sofort
	var text := Defs.ids_text(m.buf)
	var extra: String = held.truhe(pid, int(m.cfg.get("tier", 0)), m.buf)
	if extra != "":
		text += ", " + extra
	m.n = 0
	for k in m.buf:
		m.n += int(m.buf[k])
	m.cfg.open = true
	_machine_dirty[id] = true
	_mark_inv(pid)
	mobs._event(["mana", c.x, c.y - 4.0])
	_broadcast_toast("%s öffnet eine Truhe: %s" % [peer_names[pid], text])
	_lager_auf(pid, id)


## Öffnet beim Spieler pid das Fenster der Truhe id
func _lager_auf(pid: int, id: int) -> void:
	if pid == 1:
		hud.lager.auf(id)
	elif ready_peers.has(pid):
		rpc_id(pid, "rx_lager_auf", id)


@rpc("authority", "call_remote", "reliable")
func rx_lager_auf(id: int) -> void:
	hud.lager.auf(id)


## Ein Wächter der Truhe c ist besiegt
func guard_down(c: Dictionary) -> void:
	_machine_dirty[c.id] = true
	if c.cfg.guards.is_empty():
		mobs._event(["mana", c.x + c.w * 0.5, c.y])
		_broadcast_toast("Die Wächter sind besiegt – E öffnet die Truhe.")


@rpc("any_peer", "call_remote", "reliable")
func req_demolish(rect: Rect2i, filter: String) -> void:
	if not is_host or not evo.arme():
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	var p: Node2D = players.get(pid)
	if inv == null or p == null or rect.size.x > builder.MAX_W or rect.size.y > builder.MAX_H:
		return
	if builder.demolish(peer_names[pid], inv, rect, filter) > 0:
		_mark_inv(pid)
	if geister.weg_im(rect) > 0:
		_toast_to(pid, "Geisterbau entfernt.")


@rpc("any_peer", "call_remote", "reliable")
func req_paste(items: Array, walls: PackedInt32Array) -> void:
	if not is_host or not evo.arme():
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	if inv == null:
		return
	var bt := _beutel(pid)
	_toast_to(pid, builder.paste(peer_names[pid], bt.pool, items, walls))
	_abrechnen(bt)


@rpc("any_peer", "call_remote", "reliable")
func req_undo(redo: bool) -> void:
	if not is_host or not evo.arme():
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	if inv == null:
		return
	_toast_to(pid, builder.step_back(peer_names[pid], inv, redo))
	_mark_inv(pid)


## Maschine ist weg: Mitspielern Bescheid geben
func machine_removed(id: int) -> void:
	_machine_dirty.erase(id)
	for peer in ready_peers:
		rpc_id(peer, "rx_machine_del", id)
	if hud.config_id == id:
		hud.close_config()


@rpc("any_peer", "call_remote", "reliable")
func req_spray(from: Vector2, to: Vector2, mat: int) -> void:
	if not is_host or not evo.arme():
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	if inv == null or int(inv.get(mat, 0)) <= 0:
		return
	var o := from / CELL
	var dir := (to / CELL - o).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	var n := mini(3, int(inv[mat]))
	for k in n:
		var v := dir.rotated(randf_range(-0.08, 0.08)) * randf_range(3.2, 3.9)
		world.spawn_flying(o.x + dir.x * 4.0, o.y + dir.y * 4.0, v.x, v.y, mat)
	inv[mat] = int(inv[mat]) - n
	if inv[mat] <= 0:
		inv.erase(mat)
	_mark_inv(pid)


## Material aus dem Inventar ablegen (Drag & Drop aus dem Inventarfenster in die Welt).
## Es landet als loser Haufen an der Stelle – höchstens so weit weg, wie die Wurzeln reichen.
@rpc("any_peer", "call_remote", "reliable")
func req_drop(mat: int, n: int, at: Vector2) -> void:
	if not is_host or not evo.arme():
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	if inv == null or not players.has(pid):
		return
	n = mini(n, int(inv.get(mat, 0)))
	if n <= 0 or mat <= 0 or mat == Defs.MACH:
		return
	var p: Node2D = players[pid]
	var from: Vector2 = p.hand_pos()
	var reach: float = maxf(p.root_range(), 60.0)
	if at.distance_to(from) > reach:
		at = from + (at - from).normalized() * reach
	var body := koerper()
	var start := Vector2i(int(at.x / CELL), int(at.y / CELL))
	if not world.inside(start.x, start.y) or world.cells[start.y * world.W + start.x] != 0 or _in_body(body, start):
		var side := 1.0 if at.x >= p.position.x else -1.0
		start = Vector2i(int((p.position.x + side * 12.0) / CELL), int(from.y / CELL))
	# Haufen: freie Zellen ringsum der Reihe nach füllen (Breitensuche), loses Material fällt dann von selbst
	var placed := 0
	var seen := {start: true}
	var todo: Array[Vector2i] = [start]
	var head := 0
	while head < todo.size() and placed < n and head < n * 6:
		var c: Vector2i = todo[head]
		head += 1
		if c.x <= 2 or c.x >= world.W - 3 or c.y <= 1 or c.y >= world.H - 2 or world.cells[c.y * world.W + c.x] != 0 or _in_body(body, c):
			continue
		world.set_cell(c.x, c.y, mat)
		placed += 1
		for d in [Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1)]:
			var q: Vector2i = c + d
			if not seen.has(q):
				seen[q] = true
				todo.append(q)
	if placed <= 0:
		_toast_to(pid, "Hier ist kein Platz zum Ablegen.")
		return
	inv[mat] = int(inv[mat]) - placed
	if inv[mat] <= 0:
		inv.erase(mat)
	_mark_inv(pid)


## Zellen, in denen (oder über denen) ein Spieler steht, bleiben beim Ablegen frei – sonst steckt man im Haufen
## und wird nach oben herausgeschoben, in der Höhle dann durch die Decke
func koerper() -> Array:
	var body := []
	for q in players:
		var pp: Vector2 = players[q].position
		body.append(Rect2i(int(floor((pp.x - 4.0) / CELL)) - 2, int(floor((pp.y - 15.0) / CELL)) - 40,
			int(ceil(8.0 / CELL)) + 5, 40 + int(ceil(15.0 / CELL)) + 1))
	return body


func _in_body(body: Array, c: Vector2i) -> bool:
	for r in body:
		if r.has_point(c):
			return true
	return false


@rpc("any_peer", "call_remote", "reliable")
func req_build(type: String, x: int, y: int, dir: int, angle: int, cfg: Dictionary = {}) -> void:
	if not is_host or not evo.arme():
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	if inv == null or not Defs.machines.has(type) or not unlocked.has(type):
		return
	if not Defs.machines[type].get("buildable", true):
		return
	var bt := _beutel(pid)
	if not _can_afford(bt.pool, type) or not machines.can_place(type, x, y):
		return
	_pay(bt.pool, Defs.cost_ids(type))
	_abrechnen(bt)
	if str(Defs.machines[type].behavior) == "setzling":
		var sd: Dictionary = Defs.machines[type]
		var loses: PackedByteArray = world.raeume(x, y, int(sd.w), int(sd.h))
		antrieb.pflanze(x + int(sd.w) / 2, y + int(sd.h))
		world.lege_ab(loses, machines.zellen(x, y, int(sd.w), int(sd.h)))
		return
	var m: Dictionary = machines.create(type, x, y, dir, angle)
	if not cfg.is_empty():
		apply_cfg(m, cfg)
	_machine_dirty[m.id] = true
	builder.record(peer_names[pid], {"add": [builder.copy_of(m.id)]})
	_mark_inv(pid)


@rpc("any_peer", "call_remote", "reliable")
func req_build_line(type: String, x0: int, y0: int, x1: int, y1: int, dir: int, cfg: Dictionary = {}) -> void:
	if not is_host or not evo.arme():
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	if inv == null or not Defs.machines.has(type) or not unlocked.has(type):
		return
	var d: Dictionary = Defs.machines[type]
	if str(d.get("line", "")) == "":
		return
	var p: Node2D = players.get(pid)
	if p and p.position.distance_to(Vector2(x0, y0) * CELL) > (DIG_RANGE + 50) * CELL:
		return
	if str(d.behavior) == "band":
		y1 = y0
	elif str(d.behavior) == "aufzug":
		x1 = x0
	var plan: Dictionary = machines.line_plan(type, x0, y0, x1, y1, dir)
	if not plan.ok:
		return
	var cost := Defs.cost_ids(type, plan.len)
	var bt := _beutel(pid)
	if not _has(bt.pool, cost):
		return
	if str(d.behavior) in ["band", "aufzug", "rohr"]:
		if not machines.can_place(type, plan.x, plan.y, plan.w, plan.h):
			return
		var m: Dictionary = machines.create(type, plan.x, plan.y, plan.dir, 0, plan.w, plan.h)
		if not cfg.is_empty():
			apply_cfg(m, cfg)
		_machine_dirty[m.id] = true
		builder.record(peer_names[pid], {"add": [builder.copy_of(m.id)]})
	else:
		var mat: int = builder._zelle(type)
		var idx := PackedInt32Array()
		var loses := PackedByteArray()
		for c in plan.cells:
			loses.append_array(world.raeume(c.x, c.y, 1, 1))
			world.set_cell(c.x, c.y, mat)
			idx.append(c.y * world.W + c.x)
		world.lege_ab(loses, idx)
		builder.record(peer_names[pid], {"adde" if d.get("gewachsen", false) else "addw": idx})
	_pay(bt.pool, cost)
	_abrechnen(bt)


@rpc("any_peer", "call_remote", "reliable")
func req_attack(key: String, aim: Vector2) -> void:
	if not is_host or not evo.arme():
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	var p: Node2D = players.get(pid)
	if inv == null or p == null or not Defs.weapons.has(key) or p.sleeping_bed != 0:
		return
	if not weapons_owned.get(peer_names[pid], []).has(key):
		return
	var w: Dictionary = Defs.weapons[key].duplicate()
	var pname: String = peer_names[pid]
	w.damage = float(w.get("damage", 3)) * fx("mal_schaden", 1.0) * (fx("mal_nahkampf", 1.0) if str(w.get("kind", "")) == "nah" else 1.0) * held.mal_schaden(pname, str(w.get("kind", "")), key)
	var now := Time.get_ticks_msec()
	if now - int(_attack_at.get(pid, 0)) < int(float(w.get("cooldown", 0.4)) * 900.0 / fx("mal_waffentempo", 1.0) / (1.0 + held.wert(pname, "angriffstempo"))):
		return
	_attack_at[pid] = now
	var origin: Vector2 = p.hand_pos() / CELL
	if str(w.get("kind", "schuss")) == "nah":
		mobs._event(["angriff", pid, key])
		mobs.melee(origin, aim / CELL, w, pid)
		return
	var ammo := Defs.mid(str(w.get("ammo", "")))
	if w.has("mana_statt") and held.zahle_mana(pid, float(w.mana_statt)):
		pass                   # Manastab: zahlt mit Mana statt mit Kristallen
	elif ammo >= 0:
		if int(inv.get(ammo, 0)) <= 0:
			_toast_to(pid, "Keine Munition: %s" % Defs.mat_name(ammo))
			return
		var pk := perk_of(pid)
		var spar := float(pk.get("sparen", 0.0)) if str(pk.get("art", "")) == "schaelschuss" else 0.0
		if randf() >= fx("munition_sparen", 0.0) + spar + held.wert(pname, "munition"):
			_pay(inv, {ammo: 1})
			_mark_inv(pid)
	mobs._event(["angriff", pid, key])
	mobs.shoot(origin, aim / CELL, w, int(w.bild) if w.has("bild") else ammo, pid)


@rpc("any_peer", "call_remote", "reliable")
func req_craft(key: String) -> void:
	if not is_host or not evo.arme():
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	if inv == null or not Defs.weapons.has(key) or not _darf_werken(pid):
		return
	var pname: String = peer_names[pid]
	var w: Dictionary = Defs.weapons[key]
	if weapons_owned[pname].has(key) or tier < int(w.get("tier", 0)) or w.get("truhe", false):
		return
	var cost := Defs.weapon_cost_ids(key)
	var bt := _beutel(pid)
	if not _has(bt.pool, cost):
		_toast_to(pid, "%s: %s." % [w.name, fehlt_text(bt.pool, cost)])
		return
	_pay(bt.pool, cost)
	_abrechnen(bt)
	weapons_owned[pname].append(key)
	_send_weapons(pid)
	_toast_to(pid, "%s hergestellt! F zum Ziehen." % w.name)


@rpc("any_peer", "call_remote", "reliable")
func req_eat() -> void:
	if not is_host:
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	if inv == null:
		return
	var pname: String = peer_names[pid]
	if float(hp[pname]) >= max_hp(pname) - 0.5:
		_toast_to(pid, "Du bist satt.")
		return
	var best := -1
	for id in Defs.food:
		if int(inv.get(id, 0)) > 0 and (best < 0 or Defs.food[id] > Defs.food[best]):
			best = id
	if best < 0:
		var tr := Defs.mid("heiltrank")
		if tr > 0 and int(inv.get(tr, 0)) > 0:
			held.trinke(pid, tr)
			return
		_toast_to(pid, "Nichts zu essen dabei (Ofenkartoffel, Tomate, Heiltrank).")
		return
	_pay(inv, {best: 1})
	_mark_inv(pid)
	_set_hp(pid, minf(max_hp(pname), float(hp[pname]) + Defs.food[best]))
	_toast_to(pid, "Mmh, %s (+%d)" % [Defs.mat_name(best), Defs.food[best]])


@rpc("any_peer", "call_remote", "reliable")
func req_sleep(bed_id: int) -> void:
	if not is_host:
		return
	var pid := _sid()
	var p: Node2D = players.get(pid)
	var m: Dictionary = machines.list.get(bed_id, {})
	if p == null or m.is_empty() or m.beh != "bett":
		return
	var bc := Vector2(m.x + m.w * 0.5, m.y)
	if p.position.distance_to(bc * CELL) > 40 * CELL:
		_toast_to(pid, "Geh näher ans Bett.")
		return
	var house := house_check(m)
	if not house.ok:
		_toast_to(pid, "Das Bett steht nicht in einem Haus: %s" % house.why)
		_send_marker(pid, house.leak, "hier ist es offen" if house.has("hole") else "zu groß")
		return
	var pname: String = peer_names[pid]
	beds[pname] = Vector2i(int(bc.x), m.y)
	if not can_sleep():
		_toast_to(pid, "Startpunkt gesetzt. Schlafen geht erst abends.")
		return
	_set_sleep(pid, bed_id)
	var n := 0
	for q in players.values():
		if q.sleeping_bed != 0:
			n += 1
	_broadcast_toast("%s schläft (%d/%d)" % [pname, n, players.size()])


@rpc("any_peer", "call_remote", "reliable")
func req_wake() -> void:
	if is_host:
		_set_sleep(_sid(), 0)


## Vom eigenen Spieler (Bewegungstaste beim Schlafen)
func wake_up() -> void:
	_send("req_wake", [])


func _set_sleep(pid: int, bed_id: int) -> void:
	var p: Node2D = players.get(pid)
	if p == null:
		return
	p.sleeping_bed = bed_id
	var pos: Vector2 = p.position
	var m: Dictionary = machines.list.get(bed_id, {})
	if not m.is_empty():
		pos = Vector2(m.x + m.w * 0.5, m.y) * CELL
		p.position = pos
		p.target = pos
	if pid == 1:
		rx_sleep(bed_id, pos)
	elif ready_peers.has(pid):
		rpc_id(pid, "rx_sleep", bed_id, pos)


func _send_weapons(pid: int) -> void:
	var list: Array = weapons_owned.get(peer_names.get(pid, ""), [])
	if pid == 1:
		my_weapons = list
		my_pick = picks[peer_names[1]]
	elif ready_peers.has(pid):
		rpc_id(pid, "rx_weapons", list, picks[peer_names[pid]])


func _toast_to(pid: int, msg: String) -> void:
	if pid == 1:
		hud.toast(msg)
	elif ready_peers.has(pid):
		rpc_id(pid, "rx_toast", msg)


func _send_marker(pid: int, pos: Vector2i, text: String) -> void:
	if pid == 1:
		rx_marker(pos, text)
	elif ready_peers.has(pid):
		rpc_id(pid, "rx_marker", pos, text)


# ---------------------------------------------------------------- Haus, Tag und Nacht, Leben

## Steht das Bett in einem geschlossenen Raum? Füllt den Innenraum ab der Stelle über dem Bett.
## Wände = alles Feste (Gelände, Mauer, Sand, Maschinen, Türen). Ergebnis {ok, why, leak}
func house_check(bed: Dictionary) -> Dictionary:
	var W: int = world.W
	var start := Vector2i(bed.x + bed.w / 2, bed.y - 1)
	if world.is_wall(start.x, start.y):
		return {"ok": false, "why": "über dem Bett ist kein Platz.", "leak": start}
	var dist := {}            # Zelle -> Abstand zum Bett
	var parent := {}
	var layers := PackedInt32Array([1])
	var queue: Array = [start]
	var si: int = start.y * W + start.x
	dist[si] = 0
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		if c.x <= 2 or c.x >= W - 3 or c.y <= 1 or c.y >= world.H - 2:
			return _leak(c, parent, layers, "der Raum ist nicht geschlossen.")
		if queue.size() > HOUSE_LIMIT:
			return _leak(c, parent, layers, "der Raum ist zu groß oder hat ein Loch.")
		var cd: int = dist[c.y * W + c.x]
		for dlt in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + dlt
			var ni: int = n.y * W + n.x
			if dist.has(ni) or world.is_wall(n.x, n.y):
				continue
			dist[ni] = cd + 1
			parent[ni] = c.y * W + c.x
			if layers.size() <= cd + 1:
				layers.append(0)
			layers[cd + 1] += 1
			queue.append(n)
	if queue.size() < 40:
		return {"ok": false, "why": "der Raum ist zu eng.", "leak": start}
	return {"ok": true, "why": "", "leak": start, "size": queue.size()}


## Wo ist das Loch? Die Füllung wird Schicht für Schicht breiter; wo sie auf dem Weg nach draußen
## am schmalsten wird, ist der Durchschlupf.
func _leak(c: Vector2i, parent: Dictionary, layers: PackedInt32Array, why: String) -> Dictionary:
	var W: int = world.W
	var path: Array = []
	var i: int = c.y * W + c.x
	path.append(c)
	while parent.has(i):
		i = parent[i]
		path.append(Vector2i(i % W, i / W))
	path.reverse()           # path[d] = Zelle im Abstand d
	var best := mini(path.size() - 1, 4)
	var last := mini(path.size() - 1, layers.size() - 2)
	for d in range(4, last + 1):
		if layers[d] < layers[best]:
			best = d
	return {"ok": false, "why": why, "leak": path[best], "hole": true}


func is_night() -> bool:
	return day_t >= float(Defs.day.night_from) and day_t < float(Defs.day.night_to)


func can_sleep() -> bool:
	return day_t >= float(Defs.day.night_from) - 0.06 and day_t < float(Defs.day.night_to)


## Uhrzeit als Text (0 = 6:00 Uhr)
func clock_text() -> String:
	var h := fmod(6.0 + day_t * 24.0, 24.0)
	return "%02d:%02d" % [int(h), int(fmod(h, 1.0) * 60.0)]


func _tick_day() -> void:
	var was_night := is_night()
	day_t += 1.0 / (60.0 * float(Defs.day.length_sec))
	if day_t >= 1.0:
		day_t -= 1.0
	if is_night() and not was_night:
		nights += 1
		_broadcast_toast("Es wird Nacht. Hier draußen gibt es keine Tomaten." if not sterne.daheim() else "Es wird Nacht. Im Bett kannst du sie verschlafen." if evo.gemuetlich else "Nacht %d bricht herein – die Tomaten kommen! Bett im Haus = Nacht überspringen." % nights)
	elif was_night and not is_night():
		_broadcast_toast("Die Sonne geht auf. Die Tomaten faulen weg." if sterne.daheim() and not evo.gemuetlich else "Die Sonne geht auf.")
	if _frame % 30 == 0:
		for peer in ready_peers:
			rpc_id(peer, "rx_time", day_t, nights)


func _check_sleep() -> void:
	if players.is_empty() or not can_sleep():
		return
	for p in players.values():
		if p.sleeping_bed == 0:
			return
	day_t = float(Defs.day.start)
	mobs.clear_all()
	for pid in players.keys():
		_set_sleep(pid, 0)
		_set_hp(pid, max_hp(peer_names.get(pid, "")))
	for peer in ready_peers:
		rpc_id(peer, "rx_time", day_t, nights)
	_broadcast_toast("Guten Morgen! Ihr habt die Nacht verschlafen.")
	save_game(true)


## Gemütlich an oder aus (Pausenmenü, nur Host)
func setze_gemuetlich(an: bool) -> void:
	if not is_host:
		return
	evo.gemuetlich = an
	evo.gib_futter(0)
	if an:
		mobs.clear_all()
	_progress_dirty = true
	_broadcast_toast("Gemütlich: nachts keine Tomaten, halbe Mengen." if an else "Gemütlich ist aus.")


func _tick_health() -> void:
	if _frame % 30 != 0:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var lava := Defs.mid("lava")
	for pid in players.keys():
		var pc: Vector2 = players[pid].position / CELL
		if world.get_mat(int(pc.x), int(pc.y) - 1) == lava or world.get_mat(int(pc.x), int(pc.y) - 4) == lava:
			damage_player(pid, 14.0, pc.x)
	for pid in players:
		var pname: String = peer_names.get(pid, "")
		if pname == "" or float(hp.get(pname, max_hp(pname))) >= max_hp(pname):
			continue
		if now - float(_hurt_at.get(pname, -100.0)) > 6.0 or antrieb.gleitet() and antrieb.sonne(players[pid]):
			_set_hp(pid, minf(max_hp(pname), float(hp[pname]) + fx("mal_heilung", 1.0) + held.wert(pname, "heilung")))
	# Basaltpanzer: Schild wächst nach einer Weile ohne Treffer
	for pid in players:
		var pk := perk_of(pid)
		if str(pk.get("art", "")) == "panzer":
			players[pid].schild = now - float(_hurt_at.get(peer_names.get(pid, ""), -100.0)) >= float(pk.get("schild_nach", 10))
		else:
			players[pid].schild = false


func _set_hp(pid: int, v: float) -> void:
	var pname: String = peer_names.get(pid, "")
	if pname == "":
		return
	hp[pname] = v
	if players.has(pid):
		players[pid].set_hp(v)


## Treffer durch eine Tomate (Host)
func damage_player(pid: int, dmg: float, _from_x: float) -> void:
	var pname: String = peer_names.get(pid, "")
	if pname == "":
		return
	var now := Time.get_ticks_msec() / 1000.0
	var p: Node2D = players.get(pid)
	var pk := perk_of(pid)
	match str(pk.get("art", "")):
		"panzer":
			if p.schild:
				# Kristallschild fängt den Treffer ganz ab
				p.schild = false
				_hurt_at[pname] = now
				mobs._event(["schild", p.position.x / CELL, p.position.y / CELL - 4.0])
				return
			dmg *= 1.0 - clampf(float(pk.get("schutz", 0.2)), 0.0, 0.9)
		"entladung":
			if now - float(_perk_at.get(pid, -100.0)) >= float(pk.get("abklingzeit", 4)):
				_perk_at[pid] = now
				mobs.burst(p.position / CELL - Vector2(0, 4), float(pk.get("radius", 22)), float(pk.get("schaden", 9)) * fx("mal_schaden", 1.0), float(pk.get("stoss", 2.2)), pid)
	_hurt_at[pname] = now
	dmg *= 1.0 - held.schutz(pname)
	var v := float(hp.get(pname, max_hp(pname))) - dmg
	if v > 0.0:
		_set_hp(pid, v)
		return
	_die(pid)


## Tod: zurück ans Bett (sonst an den Start). Verloren geht nichts.
func _die(pid: int) -> void:
	var pname: String = peer_names[pid]
	var p: Node2D = players[pid]
	var pos := Vector2(spawn) * CELL
	if beds.has(pname):
		var b: Vector2i = beds[pname]
		var m: Dictionary = machines.at_cell(b.x, b.y)
		if not m.is_empty() and m.beh == "bett":
			pos = Vector2(b) * CELL
		else:
			beds.erase(pname)
	_set_hp(pid, max_hp(pname))
	if pid == 1:
		rx_respawn(pos)
	else:
		p.position = pos
		p.target = pos
		rpc_id(pid, "rx_respawn", pos)
	_broadcast_toast("%s wurde zermatscht! Die Tasche ist noch da." % pname)


func _update_daylight() -> void:
	var nf := float(Defs.day.night_from)
	var nt := float(Defs.day.night_to)
	var dark := 0.0
	if day_t >= nf - 0.06 and day_t < nf + 0.02:
		dark = (day_t - (nf - 0.06)) / 0.08
	elif day_t >= nf + 0.02 and day_t < nt - 0.03:
		dark = 1.0
	elif day_t >= nt - 0.03:
		dark = 1.0 - (day_t - (nt - 0.03)) / (1.0 - (nt - 0.03))
	dark = clampf(dark, 0.0, 1.0)
	if world.leicht:
		dark = 0.0              # der Schälmond liegt immer in der Sonne, der Himmel ist trotzdem schwarz
	var dusk := Color(1.0, 0.72, 0.58)
	var night := Color(0.2, 0.23, 0.4)
	var sky := Color.WHITE.lerp(dusk, dark * 2.0) if dark < 0.5 else dusk.lerp(night, (dark - 0.5) * 2.0)
	# unter der Oberfläche wird es dunkel, das eigene Mana leuchtet
	if local and not surf.is_empty():
		var x := clampi(int(local.position.x / CELL), 0, surf.size() - 1)
		_cave = move_toward(_cave, clampf((local.position.y / CELL - surf[x] - 14.0) / 45.0, 0.0, 1.0), 0.02)
	daylight.color = sky.lerp(Color(0.66, 0.63, 0.76), _cave)
	world.set_ambient(daylight.color)
	if _bg:
		_bg.material.set_shader_parameter("umgebung", Vector3(daylight.color.r, daylight.color.g, daylight.color.b))
		_bg.material.set_shader_parameter("tag", day_t)
		_bg.material.set_shader_parameter("kamera", cam.get_screen_center_position())
	dark = maxf(dark, _cave * 0.85)
	for p in players.values():
		p.light.energy = clampf(dark * 1.3 - 0.2, 0.0, 1.0)
		p.light.enabled = p.light.energy > 0.01


const CFG_KEYS := {
	"ziel": ["dank"],
	"band": ["stoffe", "durch"],
	"trichter": ["filter", "interval"],
	"verteiler": ["mode", "outs"],
	"werfer": ["angle", "power", "interval", "spread", "ziel"],
	"lager": ["in", "out"],
	"prozessor": ["rezept"],
	"faeller": ["filter"],
	"sensor": ["was", "ab", "mehr", "kanal"],
	"schalter": ["an", "kanal"],
	"bahnhof": ["auf", "filter", "name"],
	"teleport": ["auf", "kanal"],
	"rampe": ["auto"],
	"fracht": ["auf", "ort"],
}


@rpc("any_peer", "call_remote", "reliable")
func req_config(id: int, cfg: Dictionary, dir: int) -> void:
	if not is_host:
		return
	var m: Dictionary = machines.list.get(id, {})
	if m.is_empty():
		return
	if m.beh == "rakete":
		if cfg.has("laden"):
			sterne.belade(m, _sid())
		if cfg.has("flug"):
			sterne.starte(m, str(cfg.flug), _sid())
		_machine_dirty[id] = true
		return
	if m.beh == "bossraum":
		if cfg.has("boss"):
			bosse.waehle(m, str(cfg.boss), str(m.cfg.get("boss", "")))
		if cfg.has("kampf"):
			bosse.fordere(m, _sid())
	siegel.oeffne(int(m.get("sg", 0)))
	if dir != 0:
		var nd := 1 if dir > 0 else -1
		if m.beh == "band" and nd != m.dir:
			# Inhalt spiegeln: Positionen zählen ab dem Bandanfang in Laufrichtung
			var ip := PackedFloat32Array()
			var im := PackedByteArray()
			for i in range(m.ip.size() - 1, -1, -1):
				ip.append(m.w - m.ip[i])
				im.append(m.im[i])
			m.ip = ip
			m.im = im
			m.bd = true
		m.dir = nd
	apply_cfg(m, cfg)
	_machine_dirty[id] = true
	machines.queue_redraw()


## Einstellungen übernehmen und auf erlaubte Werte begrenzen
func apply_cfg(m: Dictionary, cfg: Dictionary) -> void:
	for k in CFG_KEYS.get(m.beh, []):
		if cfg.has(k):
			m.cfg[k] = cfg[k].duplicate(true) if cfg[k] is Array else cfg[k]
	if cfg.has("sig") and m.beh in strom.HOERT:
		m.cfg.sig = clampi(int(cfg.sig), -6, 6)
	if m.beh == "band":
		if Defs.machines[m.type].get("filter", false):
			var st: Array = m.cfg.stoffe.slice(0, 3).map(func(v): return str(v)) if m.cfg.get("stoffe") is Array else []
			while st.size() < 3:
				st.append("")
			m.cfg.stoffe = st
			m.cfg.durch = bool(m.cfg.get("durch", true))
		else:
			m.cfg.erase("stoffe")
			m.cfg.erase("durch")
	if m.cfg.has("kanal"):
		m.cfg.kanal = clampi(int(m.cfg.kanal), 1, 6)
	if m.beh == "sensor":
		m.cfg.ab = clampi(int(m.cfg.ab), 0, 100000)
		m.cfg.mehr = bool(m.cfg.mehr)
	if m.beh == "schalter":
		m.cfg.an = bool(m.cfg.an)
	if m.beh == "teleport":
		m.cfg.auf = bool(m.cfg.auf)
	if m.beh == "rampe":
		m.cfg.auto = bool(m.cfg.auto)
		if cfg.has("start"):
			mana.starte(m)
	if m.beh == "fracht":
		m.cfg.auf = bool(m.cfg.auf)
		if not SterneScript.PLANETEN.has(str(m.cfg.ort)) or str(m.cfg.ort) == sterne.ort:
			m.cfg.ort = "mond" if sterne.daheim() else "heimat"
	if m.beh == "bahnhof":
		m.cfg.auf = bool(m.cfg.auf)
		m.cfg.name = str(m.cfg.name).left(24)
	if m.beh == "werfer":
		m.cfg.angle = posmod(int(m.cfg.angle), 360)
		m.cfg.power = clampi(int(m.cfg.power), 1, 24)
		m.cfg.interval = clampi(int(m.cfg.interval), 1, 30)
		m.cfg.spread = clampi(int(m.cfg.spread), 0, 10)
		if m.cfg.has("ziel"):
			m.cfg.ziel = bool(m.cfg.ziel)
	if m.beh == "lager":
		m.cfg["in"] = str(m.cfg.get("in", ""))
		m.cfg.out = str(m.cfg.get("out", "-"))
	if m.beh == "trichter":
		m.cfg.interval = clampi(int(m.cfg.interval), 1, 30)
	if m.beh == "verteiler":
		var outs: Array = m.cfg.outs
		if outs.size() != 3:
			m.cfg.outs = [["", 1], ["", 1], ["", 1]]
		for o in m.cfg.outs:
			o[1] = clampi(int(o[1]), 0, 9)


## Lieferung an die Mutterknolle (Host)
func deliver(mat: int) -> void:
	delivered[mat] = int(delivered.get(mat, 0)) + 1
	_research(mat)
	_progress_dirty = true
	if tier < stufen() and fabrik.menge(tier).is_empty():
		var goal: Dictionary = Defs.tiers[tier].get("goal", {})
		for k in goal:
			if int(delivered.get(Defs.mid(k), 0)) < int(goal[k]):
				return
		stufe_auf()


## Nächste Stufe der Mutterpotato (Host)
func stufe_auf() -> void:
	var d := stufe_daten(tier)
	var text: String = d.get("text7", d.get("text", "Neue Stufe!")) if quests.schaltet() else d.get("text", "Neue Stufe!")
	tier += 1
	_progress_dirty = true
	_recompute_unlocks()
	_broadcast_toast(text)
	held.xp_alle(held.xp_wert("stufe", 150))


## So viele Stufen hat die Mutterpotato nach den Regeln dieser Welt
func stufen() -> int:
	var n := 0
	for d in Defs.tiers:
		if int(d.get("regeln", 0)) <= evo.regeln:
			n += 1
	return n


## Hat die Mutterpotato diese Fähigkeit schon freigeschaltet? (gleiten, fernbau, siegel)
func kann(was: String) -> bool:
	for i in mini(tier, stufen()):
		if stufe_daten(i).get(was, false):
			return true
	return false


## Daten einer Mutterpotato-Stufe, in Welten ab 0.11 mit den Werten aus "ab11"
func stufe_daten(i: int) -> Dictionary:
	if i < 0 or i >= stufen():
		return {}
	var d: Dictionary = Defs.tiers[i]
	return d.merged(d.ab11, true) if evo.regeln >= 4 and d.has("ab11") else d


func _recompute_unlocks() -> void:
	unlocked = {}
	for k in Defs.start_unlocked + (Defs.start_unlocked_ab11 if evo.regeln >= 4 else []):
		unlocked[k] = true
	for i in mini(tier, stufen()):
		for k in stufe_daten(i).get("unlock", []):
			unlocked[k] = true
	# Regelwerk 7: Was eine Quest bringt, kommt erst mit ihr
	var per_quest: Dictionary = quests.gesperrt_von()
	for k in per_quest:
		if quests.erreicht(per_quest[k]):
			unlocked[k] = true
		else:
			unlocked.erase(k)
	if bosse.neu() and not bosse.freunde().is_empty():
		unlocked["bossraum"] = true
	_fx = {}
	for key in tech_done:
		var d: Dictionary = Defs.tech.get(key, {})
		for k in d.get("unlock", []):
			unlocked[k] = true
		var e: Dictionary = d.get("effect", {})
		for k in e:
			var v := float(e[k])
			if str(k).begins_with("mal_"):
				_fx[k] = float(_fx.get(k, 1.0)) * v
			elif str(k).begins_with("plus_"):
				_fx[k] = float(_fx.get(k, 0.0)) + v
			else:
				_fx[k] = maxf(float(_fx.get(k, v)), v)
	for p in players.values():
		p.max_hp = max_hp(p.pname) if is_host else max_hp()


# ---------------------------------------------------------------- Forschung

## Wirkung der Forschung; ohne passende Forschung der Grundwert
func fx(key: String, base: float) -> float:
	return float(_fx.get(key, base))


## Höchstes Leben: Forschung + Stufe und Fähigkeiten. pname "" = der eigene Spieler
func max_hp(pname: String = "") -> float:
	return BASE_HP + fx("plus_leben", 0.0) + (held.leben(pname) if held else 0.0)


func inv_cap() -> int:
	return BASE_INV + int(fx("plus_inventar", 0.0))


func dig_radius(t: Dictionary) -> int:
	return int(t.get("radius", 4)) + int(fx("plus_hacke", 0.0))


## Förderband-Stufe 0–3 (Aussehen)
func band_level() -> int:
	return int(fx("plus_bandstufe", 0.0))


## Warum geht die Forschung noch nicht? "" = sie geht
func tech_locked(key: String) -> String:
	var d: Dictionary = Defs.tech.get(key, {})
	if d.is_empty():
		return "unbekannt"
	if tier < int(d.get("tier", 0)):
		return "ab Mutterpotato-Stufe %d" % int(d.tier)
	for n in d.get("need", []):
		if not tech_done.has(n) and Defs.tech.has(n):
			return "braucht %s" % Defs.tech[n].name
	return ""


@rpc("any_peer", "call_remote", "reliable")
func req_research(key: String) -> void:
	if not is_host or tech_done.has(key) or key == tech_active:
		return
	var pid := _sid()
	var why := tech_locked(key)
	if why != "":
		_toast_to(pid, "Noch gesperrt: %s." % why)
		return
	tech_active = key
	tech_queue.erase(key)
	_progress_dirty = true
	_broadcast_toast("%s wählt die Forschung „%s“." % [peer_names.get(pid, "?"), Defs.tech[key].name])
	_check_research()


## Rechtsklick im Forschungsbaum: als Nächstes vormerken oder wieder aus der Warteschlange nehmen
@rpc("any_peer", "call_remote", "reliable")
func req_forschung_merken(key: String) -> void:
	if not is_host or not Defs.tech.has(key) or tech_done.has(key):
		return
	var pid := _sid()
	if tech_queue.has(key):
		tech_queue.erase(key)
	elif tech_active == "" and tech_locked(key) == "":
		req_research(key)            # läuft gerade nichts: gleich anfangen
		return
	elif key == tech_active:
		return
	elif tech_queue.size() >= TECH_QUEUE_MAX:
		_toast_to(pid, "Die Warteschlange ist voll (%d Forschungen)." % TECH_QUEUE_MAX)
		return
	else:
		tech_queue.append(key)
	_progress_dirty = true


## Nach einer fertigen Forschung: die erste vorgemerkte, die nicht mehr gesperrt ist
func _naechste_forschung() -> void:
	for k in tech_queue.duplicate():
		if tech_done.has(k) or not Defs.tech.has(k):
			tech_queue.erase(k)
			continue
		if tech_locked(k) == "":
			tech_queue.erase(k)
			tech_active = k
			_broadcast_toast("Als Nächstes geforscht: %s." % Defs.tech[k].name)
			_check_research()
			return


## Eine Lieferung zählt auch für die laufende Forschung (Host)
func _research(mat: int) -> void:
	if tech_active == "":
		return
	var need := int(Defs.tech_cost_ids(tech_active).get(mat, 0))
	if need <= 0:
		return
	if not tech_prog.has(tech_active):
		tech_prog[tech_active] = {}
	var have := int(tech_prog[tech_active].get(mat, 0))
	if have < need:
		tech_prog[tech_active][mat] = have + 1
		if have + 1 == need:
			_check_research()


func _check_research() -> void:
	var cost := Defs.tech_cost_ids(tech_active)
	if not _has(tech_prog.get(tech_active, {}), cost):
		return
	var key := tech_active
	tech_active = ""
	tech_prog.erase(key)
	var before := band_level()
	tech_done[key] = true
	_progress_dirty = true
	_recompute_unlocks()
	if band_level() > before:
		machines.start_wave()
	_broadcast_toast("Erforscht: %s!\n%s" % [Defs.tech[key].name, Defs.tech[key].get("desc", "")])
	held.xp_alle(held.xp_wert("forschung", 40))
	_naechste_forschung()


func _broadcast_toast(msg: String) -> void:
	hud.toast(msg)
	for peer in ready_peers:
		rpc_id(peer, "rx_toast", msg)


func _net_sync() -> void:
	if ready_peers.is_empty():
		world.net_dirty.fill(0)
		mobs._events.clear()
		_inv_dirty.clear()
		_machine_dirty.clear()
		_progress_dirty = false
		return
	var chunks: PackedByteArray = world.encode_dirty()
	var chunks_z := chunks.compress(FileAccess.COMPRESSION_ZSTD) if chunks.size() > 0 else PackedByteArray()
	var fly: PackedByteArray = world.encode_flying()
	var fly_z := fly.compress(FileAccess.COMPRESSION_ZSTD)
	var ps := {}
	for pid in players:
		var p: Node2D = players[pid]
		ps[pid] = [p.position, p.flags, p.aim, p.pname, p.spray_color, p.hp, p.weapon, p.root_points(), picks.get(p.pname, "holz"), p.figur, p.schild, p.stufe, p.max_hp]
	var mset: Array = []
	for id in _machine_dirty:
		if machines.list.has(id):
			mset.append(machines.list[id])
	var states: Array = machines.get_states() if _frame % 15 == 0 else []
	var bands: Array = machines.get_band_states()
	var mob_data: Array = mobs.encode()
	for peer in ready_peers:
		rpc_id(peer, "rx_mobs", mob_data)
		if not bands.is_empty():
			rpc_id(peer, "rx_bands", bands)
		if chunks.size() > 0:
			rpc_id(peer, "rx_chunks", chunks_z, chunks.size())
		rpc_id(peer, "rx_fly", fly_z, fly.size())
		rpc_id(peer, "rx_players", ps)
		if not mset.is_empty():
			rpc_id(peer, "rx_machines", mset)
		if not states.is_empty():
			rpc_id(peer, "rx_mstates", states)
		if _inv_dirty.has(peer):
			rpc_id(peer, "rx_inv", _inv_for(peer))
		if _progress_dirty:
			rpc_id(peer, "rx_progress", delivered, tier, [tech_done, tech_active, tech_prog, evo.stand(), tech_queue])
	_inv_dirty.clear()
	_machine_dirty.clear()
	_progress_dirty = false


func _on_peer_connected(_pid: int) -> void:
	pass  # wartet auf req_hello


func _on_peer_disconnected(pid: int) -> void:
	if is_host:
		var n: String = peer_names.get(pid, "?")
		ready_peers.erase(pid)
		sterne.warte.erase(pid)
		peer_names.erase(pid)
		_remove_player(pid)
		_broadcast_toast("%s hat das Spiel verlassen." % n)


func _on_server_lost() -> void:
	Net.back_to_menu("Verbindung zum Host verloren.")


# ---------------------------------------------------------------- Client: Empfang

@rpc("authority", "call_remote", "reliable")
func rx_kick(reason: String) -> void:
	Net.back_to_menu(reason)


@rpc("authority", "call_remote", "reliable")
func rx_init(data: Dictionary) -> void:
	seed_value = data.seed
	spawn = data.spawn
	save_name = data.name
	_apply_world_size(int(data.get("w", 1024)), int(data.get("h", 512)))
	world.cells = PackedByteArray(data.cells).decompress(int(data.size), FileAccess.COMPRESSION_ZSTD)
	world.owner_map.fill(0)
	machines.list.clear()
	for m in data.machines:
		machines.add_existing(m)
	world.mark_all_dirty()
	delivered = data.delivered
	tier = data.tier
	tech_done = data.tech[0]
	tech_active = data.tech[1]
	tech_prog = data.tech[2]
	tech_queue = Array(data.tech[3]) if data.tech.size() > 3 else []
	evo.setze(data.evo)
	fabrik.lade(data.fabrik)
	strom.lade()
	zug.lade()
	siegel.empfange(data.get("siegel", [{}, []]))
	sterne.empfange(data.get("sterne", {}))
	quests.lade(data.get("quests", {}))
	bosse.lade(data.get("bosse", {}))
	sterne.abflug = 0
	mobs.list.clear()
	hud.close_config()
	my_inv = data.inv
	day_t = float(data.get("day_t", 0.1))
	nights = int(data.get("nights", 0))
	my_weapons = data.get("weapons", [])
	my_pick = data.get("pick", "holz")
	map_version = int(data.get("map", WorldGen.MAP_VERSION))
	_build_background()
	_recompute_unlocks()
	var names: Dictionary = data.names
	for pid in names:
		if pid != multiplayer.get_unique_id():
			_add_player(pid, names[pid])
	_spawn_local(multiplayer.get_unique_id(), data.you)
	local.set_hp(float(data.get("hp", max_hp())))
	if data.get("bed") != null:
		local.position = Vector2(data.bed) * CELL
		cam.position = local.position
	initialized = true
	if data.has("pos"):
		rx_respawn(data.pos, "")
		rpc_id(1, "req_da")
	else:
		hud.toast("Willkommen in „%s“!" % save_name)


## Gast hat die neue Welt geladen: ab jetzt gilt wieder, was er über seine Position sagt
@rpc("any_peer", "call_remote", "reliable")
func req_da() -> void:
	if is_host:
		sterne.warte.erase(_sid())


@rpc("authority", "call_remote", "reliable")
func rx_abflug(id: int, ziel: String, ticks: int) -> void:
	sterne._rakete = id
	sterne._ziel = ziel
	sterne.abflug = ticks


@rpc("authority", "call_remote", "reliable")
func rx_geister(d: Array) -> void:
	geister.empfange(d)


@rpc("authority", "call_remote", "reliable")
func rx_quests(d: Dictionary) -> void:
	quests.lade(d)
	if quests.schaltet():
		_recompute_unlocks()


@rpc("authority", "call_remote", "reliable")
func rx_bosse(d: Dictionary) -> void:
	bosse.lade(d)
	_recompute_unlocks()


@rpc("authority", "call_remote", "unreliable_ordered")
func rx_sterne(d: Dictionary) -> void:
	if initialized and str(d.get("ort", "")) == sterne.ort:
		sterne.empfange(d)


@rpc("authority", "call_remote", "reliable")
func rx_chunks(data: PackedByteArray, size: int) -> void:
	world.apply_chunks(data.decompress(size, FileAccess.COMPRESSION_ZSTD))


@rpc("authority", "call_remote", "unreliable_ordered")
func rx_fly(data: PackedByteArray, size: int) -> void:
	if size == 0:
		world.apply_flying(PackedByteArray())
	else:
		world.apply_flying(data.decompress(size, FileAccess.COMPRESSION_ZSTD))


@rpc("authority", "call_remote", "unreliable_ordered")
func rx_players(ps: Dictionary) -> void:
	if not initialized:
		return
	var me := multiplayer.get_unique_id()
	for pid in ps:
		var s: Array = ps[pid]
		if pid == me:
			if local:
				local.set_hp(float(s[5]))
				if s.size() > 10:
					local.schild = bool(s[10])
			continue
		var p := _add_player(pid, s[3])
		p.target = s[0]
		p.flags = s[1]
		p.aim = s[2]
		p.spray_color = s[4]
		p.set_hp(float(s[5]))
		p.weapon = s[6]
		p.set_root_points(s[7])
		p.pick = s[8]
		if s.size() > 10:
			if p.figur != str(s[9]):
				p.set_figur(str(s[9]))
			p.schild = bool(s[10])
		if s.size() > 12:
			p.stufe = int(s[11])
			p.max_hp = float(s[12])
	for pid in players.keys():
		if pid != me and not ps.has(pid):
			_remove_player(pid)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func rx_pstate(pos: Vector2, flags: int, aim: Vector2, wpn: String, roots: PackedVector2Array) -> void:
	if not is_host:
		return
	var p: Node2D = players.get(_sid())
	if p and not sterne.warte.has(_sid()):
		if p.sleeping_bed == 0:
			p.target = pos
		p.flags = flags
		p.aim = aim
		p.weapon = wpn
		p.set_root_points(roots.slice(0, 8))
		p.pick = picks.get(p.pname, "holz")


@rpc("authority", "call_remote", "unreliable_ordered")
func rx_mobs(data: Array) -> void:
	mobs.apply(data)


@rpc("authority", "call_remote", "unreliable_ordered")
func rx_bands(states: Array) -> void:
	machines.apply_band_states(states)


@rpc("authority", "call_remote", "reliable")
func rx_time(t: float, n: int) -> void:
	day_t = t
	nights = n


@rpc("authority", "call_remote", "reliable")
func rx_weapons(list: Array, pick: String) -> void:
	my_weapons = list
	my_pick = pick


@rpc("authority", "call_remote", "reliable")
func rx_respawn(pos: Vector2, text: String = "Du bist wieder aufgewacht.") -> void:
	if local:
		local.position = pos
		local.vel = Vector2.ZERO
		local.release_roots()
		local.sleeping_bed = 0
		cam.position = pos
		cam.reset_smoothing()
	if text != "":
		hud.toast(text, 3.0)


@rpc("authority", "call_remote", "reliable")
func rx_sleep(bed_id: int, pos: Vector2) -> void:
	if local == null:
		return
	local.sleeping_bed = bed_id
	if bed_id != 0:
		local.position = pos
		local.vel = Vector2.ZERO
		hud.toast("Du schläfst. A/D/W = aufstehen.", 3.0)


@rpc("authority", "call_remote", "reliable")
func rx_marker(pos: Vector2i, text: String) -> void:
	mobs.mark(pos.x + 0.5, pos.y + 0.5, text)


@rpc("authority", "call_remote", "reliable")
func rx_machines(ms: Array) -> void:
	for m in ms:
		machines.apply_remote(m)


@rpc("authority", "call_remote", "reliable")
func rx_machine_del(id: int) -> void:
	machines.remove(id)
	if hud.config_id == id:
		hud.close_config()


@rpc("authority", "call_remote", "unreliable_ordered")
func rx_mstates(states: Array) -> void:
	machines.apply_states(states)


@rpc("authority", "call_remote", "reliable")
func rx_inv(inv: Dictionary) -> void:
	my_inv = inv


@rpc("authority", "call_remote", "reliable")
func rx_progress(d: Dictionary, t: int, tech: Array) -> void:
	delivered = d
	tier = t
	tech_done = tech[0]
	tech_active = tech[1]
	tech_prog = tech[2]
	evo.setze(tech[3])
	tech_queue = Array(tech[4]) if tech.size() > 4 else []
	var before := band_level()
	_recompute_unlocks()
	if band_level() > before:
		machines.start_wave()


@rpc("authority", "call_remote", "reliable")
func rx_fabrik(raten: Dictionary, bilanz: Dictionary) -> void:
	fabrik.raten = raten
	fabrik.bilanz = bilanz


@rpc("any_peer", "call_remote", "reliable")
func req_siegel(rect: Rect2i) -> void:
	if not is_host or not evo.arme() or not siegel.frei():
		return
	if rect.size.x > builder.MAX_W or rect.size.y > builder.MAX_H or rect.size.x < 1 or rect.size.y < 1:
		return
	_toast_to(_sid(), siegel.rahmen(rect))


@rpc("authority", "call_remote", "reliable")
func rx_siegel(a: Array) -> void:
	siegel.empfange(a)


@rpc("authority", "call_remote", "unreliable_ordered")
func rx_strom(an: Array, info: Array) -> void:
	strom.empfange(an, info)


@rpc("authority", "call_remote", "unreliable_ordered")
func rx_zug(z: Dictionary) -> void:
	zug.empfange(z)


## Bauplan an alle Mitspieler weitergeben
@rpc("any_peer", "call_remote", "reliable")
func req_bauplan(text: String) -> void:
	if not is_host or text.length() > hud.bauplan.MAX_CODE:
		return
	var pid := _sid()
	var von: String = peer_names.get(pid, "")
	if von == "":
		return
	for peer in ready_peers:
		if peer != pid:
			rpc_id(peer, "rx_bauplan", text, von)
	if pid != 1:
		hud.bauplan.empfange(text, von)


@rpc("authority", "call_remote", "reliable")
func rx_bauplan(text: String, von: String) -> void:
	hud.bauplan.empfange(text, von)


@rpc("authority", "call_remote", "unreliable_ordered")
func rx_antrieb(netz: Array) -> void:
	antrieb.empfange(netz)


@rpc("authority", "call_remote", "reliable")
func rx_appetit(zufluss: Dictionary, gefressen: Dictionary, bonus: bool) -> void:
	fabrik.zufluss = zufluss
	fabrik.gefressen = gefressen
	fabrik.bonus = bonus


@rpc("authority", "call_remote", "reliable")
func rx_toast(msg: String) -> void:
	hud.toast(msg)


# ---------------------------------------------------------------- Speichern / Laden

static func list_saves() -> Array:
	var out: Array = []
	var d := DirAccess.open(SAVE_DIR)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(SAVE_EXT):
			out.append(f.trim_suffix(SAVE_EXT))
	out.sort()
	return out


func _ids_to_keys(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[Defs.mat_key(int(k))] = d[k]
	return out


func _keys_to_ids(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		var id := Defs.mid(str(k))
		if id > 0:
			out[id] = d[k]
	return out


## Was zu einer einzelnen Welt gehört: Gelände, Maschinen, Adern. So liegt sie im Spielstand und, solange
## niemand dort ist, in sterne.welten.
func welt_stand() -> Dictionary:
	var keys: Array = []
	for m in Defs.materials:
		keys.append(m.key)
	var ms: Array = []
	for m in machines.list.values():
		var c: Dictionary = m.duplicate(true)
		c.buf = _ids_to_keys(m.buf)
		c.out = _ids_to_keys(m.out)
		ms.append(c)
	return {
		"map": map_version, "spawn": spawn, "mats": keys, "size": world.cells.size(), "w": world.W, "h": world.H,
		"cells": world.cells.compress(FileAccess.COMPRESSION_ZSTD), "machines": ms,
		"beds": beds.duplicate(), "stumps": stumps.duplicate(true), "fabrik": fabrik.stand(), "antrieb": antrieb.stand(), "siegel": siegel.stand(),
		"geister": geister.stand(),
	}


func save_game(quiet: bool = false) -> void:
	if not is_host or not initialized:
		return
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var invs := {}
	for n in inventories:
		invs[n] = _ids_to_keys(inventories[n])
	var research := {}
	for k in tech_prog:
		research[k] = _ids_to_keys(tech_prog[k])
	var data := welt_stand()
	data.merge({
		"tech_done": tech_done.keys(), "tech_active": tech_active, "tech_prog": research, "tech_queue": tech_queue,
		"format": 2, "picks": picks, "version": Defs.VERSION, "seed": seed_value,
		"next_id": machines.next_id, "inventories": invs,
		"delivered": _ids_to_keys(delivered), "tier": tier,
		"day_t": day_t, "nights": nights, "weapons": weapons_owned, "hp": hp,
		"play_t": play_t, "evo": evo.stand(), "mana": mana.stand(), "sterne": sterne.stand(), "quests": quests.bild(), "bosse": bosse.stand(),
		"held": held.stand(),
		"saved": Time.get_datetime_string_from_system(),
	})
	var f := FileAccess.open(SAVE_DIR + save_name + SAVE_EXT, FileAccess.WRITE)
	if f == null:
		hud.toast("Speichern fehlgeschlagen!")
		return
	f.store_var(data)
	f.close()
	load("res://scripts/welten.gd").schreibe(save_name, data)
	if not quiet:
		hud.toast("Gespeichert: %s" % save_name)


## Gelände und Maschinen einer Welt aus welt_stand() übernehmen
func lade_welt(d: Dictionary) -> bool:
	map_version = int(d.get("map", 1))
	spawn = d.spawn
	var cells: PackedByteArray = PackedByteArray(d.cells).decompress(int(d.size), FileAccess.COMPRESSION_ZSTD)
	var sw := int(d.get("w", 1024))
	var sh := int(d.get("h", 512))
	if cells.size() != sw * sh:
		return false
	_apply_world_size(sw, sh)
	# Material-IDs umschlüsseln (falls Mods dazugekommen/weggefallen sind)
	var lut := PackedByteArray()
	lut.resize(128)
	var same := true
	var mats: Array = d.mats
	for i in 128:
		var id := i
		if i < mats.size():
			id = maxi(Defs.mid(str(mats[i])), 0)
		lut[i] = id
		if id != i and i < mats.size():
			same = false
	if not same:
		for i in cells.size():
			var c := cells[i]
			cells[i] = lut[c & 127] | (c & 128)
	world.cells = cells
	world.owner_map.fill(0)
	for c in [Defs.MACH, Defs.MACH | 128]:
		var i := cells.find(c)
		while i >= 0:
			world.cells[i] = 0
			i = cells.find(c, i + 1)
	machines.list.clear()
	for m in d.machines:
		if not Defs.machines.has(m.type):
			continue
		m.beh = Defs.machines[m.type].behavior
		m.buf = _keys_to_ids(m.buf)
		m.out = _keys_to_ids(m.out)
		machines.add_existing(m)
	beds = d.get("beds", {}).duplicate()
	stumps = Array(d.get("stumps", [])).duplicate(true)
	lade_teile(d)
	world.mark_all_dirty()
	return true


func lade_teile(d: Dictionary) -> void:
	fabrik.lade(d.get("fabrik", {}))
	antrieb.lade(d.get("antrieb", {}))
	strom.lade()
	zug.lade()
	rohre.netze = []
	rohre._zahl = -1
	siegel.lade(d.get("siegel", {}))
	geister.lade(d.get("geister", {}))


func load_game(n: String) -> bool:
	var f := FileAccess.open(SAVE_DIR + n + SAVE_EXT, FileAccess.READ)
	if f == null:
		return false
	var data = f.get_var()
	f.close()
	if typeof(data) != TYPE_DICTIONARY or not data.has("cells"):
		return false
	save_name = n
	seed_value = int(data.seed)
	evo.setze(data.get("evo", [1, EvoScript.ARME, 0]))     # Welten bis 0.8 behalten die alten Regeln
	sterne.lade(data.get("sterne", {}))
	if not lade_welt(data):
		return false
	machines.next_id = maxi(machines.next_id, int(data.get("next_id", 1)))
	inventories = {}
	for k in data.inventories:
		inventories[k] = _keys_to_ids(data.inventories[k])
	delivered = _keys_to_ids(data.delivered)
	tier = int(data.tier)
	# bis 0.4 liefen alle Bänder mit dem Tempo der zweiten Stufe – das bleibt alten Welten erhalten
	tech_done = {}
	for k in data.get("tech_done", ["band2"]):
		if Defs.tech.has(k):
			tech_done[k] = true
	tech_active = str(data.get("tech_active", ""))
	if not Defs.tech.has(tech_active):
		tech_active = ""
	tech_queue = Array(data.get("tech_queue", [])).filter(func(k): return Defs.tech.has(k))
	tech_prog = {}
	for k in data.get("tech_prog", {}):
		if Defs.tech.has(k):
			tech_prog[k] = _keys_to_ids(data.tech_prog[k])
	day_t = float(data.get("day_t", Defs.day.start))
	nights = int(data.get("nights", 0))
	weapons_owned = {}
	var wo: Dictionary = data.get("weapons", {})
	for k in wo:
		weapons_owned[k] = Array(wo[k]).filter(func(w): return Defs.weapons.has(w))
	hp = data.get("hp", {}).duplicate()
	play_t = float(data.get("play_t", 0.0))
	mana.lade(data.get("mana", {}))
	quests.lade(data.get("quests", {}))
	bosse.lade(data.get("bosse", {}))
	held.lade(data.get("held", {}))
	_recompute_unlocks()
	picks = data.get("picks", {}).duplicate()
	_legacy = int(data.get("format", 1)) < 2
	if _legacy:
		# Karte bis 0.3: keine Bäume, Truhen oder Eisenerz – Starthilfe, damit es weitergeht
		for k in inventories:
			picks[k] = "eisen"
			inventories[k][Defs.mid("holz")] = int(inventories[k].get(Defs.mid("holz"), 0)) + 1500
	world.mark_all_dirty()
	return true


var _legacy := false


func quit_to_menu() -> void:
	if is_host:
		if not hud._pause.visible:
			await vorschau()      # sonst hat es toggle_pause() schon gemacht
		save_game(true)
	Net.back_to_menu("")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_host and initialized:
		save_game(true)
