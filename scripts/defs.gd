extends Node
## Defs – zentrale Spieldaten: Materialien, Maschinen, Rezepte, Stufen.
## Alles kommt aus res://data/*.json. Mods aus res://mods/<id>/ und user://mods/<id>/
## können Materialien, Maschinen und Rezepte ergänzen oder überschreiben (siehe MODDING.md).

const VERSION := "1.7.0"
const EMPTY := 0
const POWDER := 1
const LIQUID := 2
const STATIC := 3
const KINDS := {"leer": EMPTY, "pulver": POWDER, "fluessig": LIQUID, "fest": STATIC}
const MOD_DIRS := ["res://mods", "user://mods"]

var materials: Array = []      # Index = Material-ID, Einträge sind Dictionaries
var mat_id := {}               # key -> id
var kind := PackedByteArray()  # je ID (128 Einträge)
var density := PackedByteArray()
var hardness := PackedByteArray()
var level := PackedByteArray()      # nötige Spitzhacke (0 Holz, 1 Eisen, 2 Mana)
var passable := PackedByteArray()   # 1 = gewachsen durchlaufbar (Bäume, Wurzeln)
var tree_wood := PackedByteArray()  # 1 = Stamm eines Baums (Holz, Bambus, Kaktus) – der Rest einer Pflanze ist Laub
## Farben je Material: id*64 + n*4 -> RGBA. n 0–3 = loses Material, 4–11 = Felsmuster
## (4 = Riss, 5–10 = Platte dunkel bis hell, 11 = Glanzkante), 12 = Kante oben, 13 = Kante unten/seitlich
var pal := PackedByteArray()
var colors: Array = []         # id -> Color
## Materialtabelle für den Gelände-Shader (128 x 16): Zeilen 0–13 wie pal, 14 Akzent, 15 Info
var lut: Image
const TEXTURES := ["erde", "sand", "fels", "erz", "holz", "laub", "kristall", "kohle", "mauer", "basalt", "grundgestein", "knolle", "metall", "fluessig", "gras", "glatt"]
var MACH := 0

var machines := {}             # key -> def
var machine_order: Array = []
var recipes: Array = []        # {machine, in:{id:n}, out:{id:n}, time}
var accepts := {}              # machine key -> {id: true}
var start_inventory := {}
var start_unlocked: Array = []
var start_unlocked_ab11: Array = []
var frei_bauen := false        # Bauen und Werkbank kosten nichts (entwickler.gd)
var tiers: Array = []
var evolution: Array = []      # Stufen der Kartoffel {name, need, kann, text}, siehe evolution.gd
var weapons := {}              # key -> def
var weapon_order: Array = []
var mobs := {}                 # key -> def
var charaktere := {}           # key -> def (spielbare Figuren mit Perk)
var charakter_order: Array = []
var start_figur := "rissling"
var start_weapons: Array = []
var tech := {}                 # key -> def (Forschung)
var tech_order: Array = []
var tech_branches := {}
var tools := {}                # key -> def (Spitzhacken)
var tool_order: Array = []
var start_range := 45.0        # Wurzelarme in Zellen
var chests: Array = []         # Truhen je Tiefe {loot, guards}
var day := {}                  # Tag/Nacht: length_sec, night_from, night_to, start
var food := {}                 # mat_id -> Heilung
var mods: Array = []           # geladene Mods {id, name, version, path}
var mod_signature := ""


var quests := {}                # Quest -> Daten, in Reihenfolge der Datei (data/quests.json)
var fundorte := {}              # Material-Key -> Sätze fürs Lexikon (data/fundorte.json)
var vorlagen := {}              # Beispiel-Baupläne je Fabrik (data/vorlagen.json, erzeugt von tools/vorlagen.py)
var pad: CanvasLayer           # Gamepad (scripts/pad.gd)


func _ready() -> void:
	_setup_input()
	lade_tasten()
	lade_anzeige()
	pad = preload("res://scripts/pad.gd").new()
	add_child(pad)
	reload()


func reload() -> void:
	materials.clear(); mat_id.clear(); machines.clear(); machine_order.clear()
	recipes.clear(); accepts.clear(); tiers.clear(); mods.clear()
	weapons.clear(); weapon_order.clear(); mobs.clear(); food.clear()
	tools.clear(); tool_order.clear(); charaktere.clear(); charakter_order.clear()
	tech.clear(); tech_order.clear(); tech_branches.clear(); quests.clear(); fundorte.clear(); vorlagen.clear()
	var raw_recipes: Array = []
	var prog := {}
	_merge(_read_json("res://data/materials.json"), raw_recipes, prog)
	_merge(_read_json("res://data/machines.json"), raw_recipes, prog)
	_merge(_read_json("res://data/recipes.json"), raw_recipes, prog)
	_merge(_read_json("res://data/progress.json"), raw_recipes, prog)
	_merge(_read_json("res://data/weapons.json"), raw_recipes, prog)
	_merge(_read_json("res://data/mobs.json"), raw_recipes, prog)
	_merge(_read_json("res://data/tools.json"), raw_recipes, prog)
	_merge(_read_json("res://data/tech.json"), raw_recipes, prog)
	_merge(_read_json("res://data/charaktere.json"), raw_recipes, prog)
	_merge(_read_json("res://data/quests.json"), raw_recipes, prog)
	_merge(_read_json("res://data/fundorte.json"), raw_recipes, prog)
	_merge(_read_json("res://data/vorlagen.json"), raw_recipes, prog)
	_load_mods(raw_recipes, prog)
	_build_tables()
	_build_recipes(raw_recipes)
	start_inventory = {}
	for k in prog.get("start_inventory", {}):
		if mat_id.has(k):
			start_inventory[mat_id[k]] = int(prog["start_inventory"][k])
	start_unlocked = Array(prog.get("start_unlocked", [])) + Array(prog.get("extra_unlocks", []))
	start_unlocked_ab11 = Array(prog.get("start_unlocked_ab11", []))
	tiers = prog.get("tiers", [])
	evolution = prog.get("evolution", [])
	start_range = float(prog.get("start_range", 45))
	chests = prog.get("chests", [])
	start_weapons = Array(prog.get("start_weapons", []))
	day = {"length_sec": 600.0, "night_from": 0.62, "night_to": 0.96, "start": 0.04}
	var dd: Dictionary = prog.get("day", {})
	for k in dd:
		day[k] = float(dd[k])
	for id in materials.size():
		if float(materials[id].get("food", 0)) > 0:
			food[id] = int(materials[id]["food"])
	var sig: Array = []
	for m in mods:
		sig.append("%s@%s" % [m.id, m.version])
	sig.sort()
	mod_signature = VERSION + "|" + ",".join(sig)


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var txt := FileAccess.get_file_as_string(path)
	var d = JSON.parse_string(txt)
	if typeof(d) != TYPE_DICTIONARY:
		push_warning("Defs: %s ist kein gültiges JSON-Objekt" % path)
		return {}
	return d


func _merge(d: Dictionary, raw_recipes: Array, prog: Dictionary) -> void:
	for key in d.get("quests", {}):
		quests[key] = d.quests[key]
	for key in d.get("fundorte", {}):
		fundorte[key] = d.fundorte[key]
	for key in d.get("vorlagen", {}):
		if d.vorlagen[key] is Dictionary:
			vorlagen[key] = d.vorlagen[key]
	for m in d.get("materials", []):
		var key: String = m.get("key", "")
		if key == "":
			continue
		if mat_id.has(key):
			var old: Dictionary = materials[mat_id[key]]
			for k in m:
				old[k] = m[k]
		elif materials.size() < 127:
			mat_id[key] = materials.size()
			materials.append(m.duplicate())
	var ms: Dictionary = d.get("machines", {})
	for key in ms:
		if machines.has(key):
			for k in ms[key]:
				machines[key][k] = ms[key][k]
		else:
			machines[key] = ms[key].duplicate()
			machine_order.append(key)
	for key in d.get("weapons", {}):
		if weapons.has(key):
			for k in d.weapons[key]:
				weapons[key][k] = d.weapons[key][k]
		else:
			weapons[key] = d.weapons[key].duplicate()
			weapon_order.append(key)
	for key in d.get("tools", {}):
		if tools.has(key):
			for k in d.tools[key]:
				tools[key][k] = d.tools[key][k]
		else:
			tools[key] = d.tools[key].duplicate()
			tool_order.append(key)
	for key in d.get("tech", {}):
		if tech.has(key):
			for k in d.tech[key]:
				tech[key][k] = d.tech[key][k]
		else:
			tech[key] = d.tech[key].duplicate()
			tech_order.append(key)
	for key in d.get("tech_branches", {}):
		tech_branches[key] = d.tech_branches[key]
	for key in d.get("mobs", {}):
		if mobs.has(key):
			for k in d.mobs[key]:
				mobs[key][k] = d.mobs[key][k]
		else:
			mobs[key] = d.mobs[key].duplicate()
	for key in d.get("charaktere", {}):
		if charaktere.has(key):
			for k in d.charaktere[key]:
				charaktere[key][k] = d.charaktere[key][k]
		else:
			charaktere[key] = d.charaktere[key].duplicate(true)
			charakter_order.append(key)
	if d.has("start_figur"):
		start_figur = str(d.start_figur)
	for r in d.get("recipes", []):
		raw_recipes.append(r)
	for k in ["start_inventory", "start_unlocked", "start_unlocked_ab11", "tiers", "start_weapons", "evolution", "day", "start_range", "chests"]:
		if d.has(k):
			prog[k] = d[k]
	if d.has("extra_unlocks"):
		prog["extra_unlocks"] = prog.get("extra_unlocks", []) + Array(d["extra_unlocks"])


func _load_mods(raw_recipes: Array, prog: Dictionary) -> void:
	for base in MOD_DIRS:
		var dir := DirAccess.open(base)
		if dir == null:
			continue
		var names := dir.get_directories()
		var sorted: Array = Array(names)
		sorted.sort()
		for n in sorted:
			var path: String = base + "/" + n
			var info := _read_json(path + "/mod.json")
			if info.is_empty() or info.get("enabled", true) == false:
				continue
			if info.has("pack"):
				ProjectSettings.load_resource_pack(path + "/" + str(info["pack"]))
			for f in info.get("files", []):
				_merge(_read_json(path + "/" + str(f)), raw_recipes, prog)
			_merge(info, raw_recipes, prog)
			mods.append({"id": info.get("id", n), "name": info.get("name", n), "version": str(info.get("version", "1")), "path": path})
			print("Mod geladen: ", info.get("name", n))


func _build_tables() -> void:
	kind.resize(128); kind.fill(STATIC)
	density.resize(128); density.fill(99)
	hardness.resize(128); hardness.fill(0)
	level.resize(128); level.fill(0)
	passable.resize(128); passable.fill(0)
	tree_wood.resize(128); tree_wood.fill(0)
	pal.resize(128 * 64); pal.fill(0)
	colors.clear(); colors.resize(128)
	lut = Image.create(128, 16, false, Image.FORMAT_RGBA8)
	for i in 128:
		colors[i] = Color.MAGENTA
	for id in materials.size():
		var m: Dictionary = materials[id]
		kind[id] = KINDS.get(m.get("kind", "pulver"), POWDER)
		density[id] = clampi(int(m.get("density", 40)), 0, 255)
		hardness[id] = clampi(int(m.get("hardness", 1)), 0, 9)
		var c := Color.from_string(str(m.get("color", "#ff00ff")), Color.MAGENTA)
		colors[id] = c
		level[id] = clampi(int(m.get("level", 0)), 0, 9)
		passable[id] = 1 if m.get("pass", false) else 0
		tree_wood[id] = 1 if m.get("pass", false) and m.get("wood", str(m.get("tex", "")) == "holz") else 0
		# Stil „weich“: ruhige Töne, Zeile 7 = Grundton fest, 12 = Lichtkante oben, 13 = Schattenkante unten
		var g := Color.from_string(str(m.get("grund", "")), c)
		var b := Color(g, c.a)
		var shades: Array = [c.darkened(0.05), c, c.lightened(0.06), c.darkened(0.03), b.darkened(0.16)]
		for k in 6:
			shades.append(b.darkened(0.06 - k * 0.022))
		shades.append(b.lightened(0.12))
		shades.append(b.lerp(Color("#fff4dc"), 0.42))
		shades.append(b.lerp(Color("#5a4a8a"), 0.38))
		c = b
		for s in shades.size():
			var sc: Color = shades[s]
			var o := id * 64 + s * 4
			pal[o] = sc.r8; pal[o + 1] = sc.g8; pal[o + 2] = sc.b8; pal[o + 3] = c.a8
			lut.set_pixel(id, s, Color(sc, c.a))
		var own: Color = colors[id]
		lut.set_pixel(id, 14, own.lightened(0.12) if m.has("grund") else own.lightened(0.3))
		var tex := str(m.get("tex", ""))
		if not tex in TEXTURES:
			tex = "fluessig" if kind[id] == LIQUID else ("fels" if m.get("rock", false) else ("glatt" if kind[id] == STATIC else "erde"))
		lut.set_pixel(id, 15, Color8(TEXTURES.find(tex) * 16, int(clampf(float(m.get("glow", 0)), 0.0, 1.0) * 255), kind[id],
			255 - 64 * ((1 if passable[id] else 0) + (2 if m.get("runen", false) else 0))))   # Merkmale: 1 = Pflanze, 2 = Runen
	MACH = mat_id.get("maschine", 0)


## Worauf etwas wächst (deko.gd): 0 Erde, 1 Sand und Schnee, 2 Fels, -1 nichts (Mauern, Metall, Pflanzen)
func bewuchs(id: int) -> int:
	return [0, 1, 2, 2, -1, -1, 2, 2, -1, 2, -1, 0][mini(lut.get_pixel(id, 15).r8 / 16, 12)] if lut.get_pixel(id, 15).r8 / 16 < 12 and passable[id] == 0 else -1


func _build_recipes(raw: Array) -> void:
	for r in raw:
		var mk: String = r.get("machine", "")
		if not machines.has(mk):
			continue
		var rin := {}
		var rout := {}
		var ok := true
		for k in r.get("in", {}):
			if not mat_id.has(k):
				ok = false
				break
			rin[mat_id[k]] = int(r["in"][k])
		for k in r.get("out", {}):
			if not mat_id.has(k):
				ok = false
				break
			rout[mat_id[k]] = int(r["out"][k])
		if not ok or rin.is_empty():
			continue
		recipes.append({"machine": mk, "in": rin, "out": rout, "time": maxi(1, int(r.get("time", 20)))})
		if not accepts.has(mk):
			accepts[mk] = {}
		for id in rin:
			accepts[mk][id] = true
	for mk in machines:
		var f: String = str(machines[mk].get("fuel", ""))
		if f != "" and mat_id.has(f):
			if not accepts.has(mk):
				accepts[mk] = {}
			accepts[mk][mat_id[f]] = true


## Material-ID aus Key (-1 wenn unbekannt)
## Figur-Schlüssel prüfen (unbekannt = Startfigur)
func figur(key: String) -> String:
	if charaktere.has(key):
		return key
	return start_figur if charaktere.has(start_figur) else (charakter_order[0] if not charakter_order.is_empty() else "")


## Perk einer Figur ({} wenn keiner)
func perk(key: String) -> Dictionary:
	return charaktere.get(figur(key), {}).get("perk", {})


func mid(key: String) -> int:
	return mat_id.get(key, -1)


func mat_name(id: int) -> String:
	if id < 0 or id >= materials.size():
		return "?"
	return str(materials[id].get("name", "?"))


func mat_key(id: int) -> String:
	if id < 0 or id >= materials.size():
		return ""
	return str(materials[id].get("key", ""))


## Materialien, die Spieler in Filtern / Inventar sehen
func item_ids() -> Array:
	var out: Array = []
	for id in range(1, materials.size()):
		if id != MACH and hardness[id] > 0:
			out.append(id)
	return out


## Baukosten; bei Linien-Maschinen (Band, Mauer) für die Länge len in Zellen
func cost_ids(type: String, length: int = 0) -> Dictionary:
	return {} if frei_bauen else grundkosten(type, length)


## Was es regulär kostet, auch wenn Bauen gerade frei ist (Lexikon)
func grundkosten(type: String, length: int = 0) -> Dictionary:
	var d: Dictionary = machines.get(type, {})
	return _ids(d.get("cost", {}), line_units(type, length))


## Wie oft die Grundkosten bei einer Linie der Länge length anfallen
func line_units(type: String, length: int) -> int:
	var d: Dictionary = machines.get(type, {})
	if str(d.get("line", "")) == "" or length <= 0:
		return 1
	return int(ceil(float(length) / maxf(1.0, float(d.get("cost_cells", 1)))))


## Kosten einer Spitzhacke. Mit Beute vom Boss (cost6, ab Regelwerk 6) geht es billiger: Reicht have dafür, gilt dieser Preis.
func tool_cost_ids(key: String, regeln: int = 0, have: Dictionary = {}) -> Dictionary:
	if frei_bauen:
		return {}
	var boss := tool_cost_boss(key, regeln)
	if not boss.is_empty() and boss.keys().all(func(k): return int(have.get(k, 0)) >= int(boss[k])):
		return boss
	return _ids(tools.get(key, {}).get("cost", {}), 1)


func tool_cost_boss(key: String, regeln: int) -> Dictionary:
	return _ids(tools.get(key, {}).get("cost6", {}), 1) if regeln >= 6 else {}


## Reichweite der Wurzelarme (Zellen) auf Mutterpotato-Stufe t
func root_range(t: int) -> float:
	var r := start_range
	for i in mini(t, tiers.size()):
		r = maxf(r, float(tiers[i].get("range", 0)))
	return r


## Schweben in Sekunden auf Stufe t (0 = noch nicht freigeschaltet)
func hover_time(t: int) -> float:
	var r := 0.0
	for i in mini(t, tiers.size()):
		r = maxf(r, float(tiers[i].get("hover", 0)))
	return r


func tech_cost_ids(key: String) -> Dictionary:
	return _ids(tech.get(key, {}).get("cost", {}), 1)


func weapon_cost_ids(key: String) -> Dictionary:
	return {} if frei_bauen else _ids(weapons.get(key, {}).get("cost", {}), 1)


func _ids(c: Dictionary, mult: int) -> Dictionary:
	var out := {}
	for k in c:
		if mat_id.has(k):
			out[mat_id[k]] = int(c[k]) * mult
	return out


func cost_text(type: String, length: int = 0) -> String:
	return ids_text(cost_ids(type, length))


func ids_text(c: Dictionary) -> String:
	var parts: Array = []
	for id in c:
		parts.append("%d %s" % [c[id], mat_name(id)])
	return ", ".join(parts) if not parts.is_empty() else "kostenlos"


func _setup_input() -> void:
	_key("links", [KEY_A, KEY_LEFT])
	_key("rechts", [KEY_D, KEY_RIGHT])
	_key("springen", [KEY_SPACE])
	_key("hoch", [KEY_W, KEY_UP])
	_key("runter", [KEY_S, KEY_DOWN])
	_key("rollen", [KEY_SHIFT])
	_key("fabrik", [KEY_ALT])
	_key("karte", [KEY_M])
	_key("bauplaene", [KEY_N])
	_key("drehen", [KEY_R])
	_key("benutzen", [KEY_E])
	_key("material", [KEY_Q])
	_key("schuetten", [KEY_G])
	_key("abreissen", [KEY_X])
	_key("speichern", [KEY_F5])
	_key("hilfe", [KEY_F1])
	_key("entwickler", [KEY_F9])
	_key("inventar", [KEY_TAB])
	_key("spielerliste", [KEY_P])
	_key("waffe", [KEY_F])
	_key("essen", [KEY_H])
	_key("forschung", [KEY_T])
	_key("cfg_nehmen", [KEY_V])
	_key("cfg_geben", [KEY_B])
	_key("raster", [KEY_L])
	_key("quests", [KEY_J])
	_key("faehigkeiten", [KEY_C])
	_key("lexikon", [KEY_K])
	_key("reiter", [KEY_QUOTELEFT])       # links neben der 1
	_key("einraeumen", [KEY_U])
	# Gamepad: alles Übrige steht in game.gd (_pad_button)
	_pad_axis("links", JOY_AXIS_LEFT_X, -1.0)
	_pad_axis("rechts", JOY_AXIS_LEFT_X, 1.0)
	var a := InputEventJoypadButton.new()
	a.button_index = JOY_BUTTON_A
	a.device = -1
	InputMap.action_add_event("springen", a)
	# Auswahllisten (OptionButton) kennen von Haus aus nicht überall die Gamepad-Knöpfe
	for q in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var e := InputEventJoypadButton.new()
		e.button_index = q[1]
		e.device = -1
		if not InputMap.action_has_event(q[0], e):
			InputMap.action_add_event(q[0], e)


# ---------------------------------------------------------------- Tasten frei belegen (Optionen)

const SETTINGS := "user://settings.cfg"
## Belegbare Aktionen in der Reihenfolge der Optionen-Seite. Zahlen, Strg-Kürzel, Esc und Entf bleiben fest.
const TASTEN := [
	["links", "Nach links"], ["rechts", "Nach rechts"], ["hoch", "Hoch / einholen"], ["runter", "Runter / nachlassen"],
	["springen", "Springen"], ["rollen", "Einrollen"], ["benutzen", "Benutzen / aufsammeln"], ["schuetten", "Ausschütten"],
	["material", "Material wechseln"], ["drehen", "Drehen"], ["abreissen", "Bearbeiten"], ["waffe", "Waffe"],
	["essen", "Essen"], ["einraeumen", "In Truhen einräumen"], ["cfg_nehmen", "Einstellungen merken"],
	["cfg_geben", "Einstellungen übertragen"], ["raster", "Bauraster"], ["fabrik", "Durchsatz (halten)"],
	["inventar", "Inventar"], ["reiter", "Nächster Reiter"], ["karte", "Karte"], ["bauplaene", "Baupläne"],
	["forschung", "Forschung"], ["quests", "Quests"], ["faehigkeiten", "Fähigkeiten"], ["lexikon", "Lexikon"],
	["spielerliste", "Spielerliste"], ["speichern", "Speichern"], ["hilfe", "Hilfe"],
]
var _standard := {}          # Aktion -> [physische Tasten] wie ab Werk


## Eigene Belegung aus den Einstellungen anwenden. Gespeichert wird je Aktion genau eine Taste.
func lade_tasten() -> void:
	if _standard.is_empty():
		for t in TASTEN:
			_standard[t[0]] = _tasten_von(t[0])
	var c := ConfigFile.new()
	c.load(SETTINGS)
	for t in TASTEN:
		var k := int(c.get_value("tasten", t[0], 0))
		_belege(t[0], [k] if k > 0 else _standard[t[0]])


func _tasten_von(action: String) -> Array:
	var out: Array = []
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			out.append(int(ev.physical_keycode))
	return out


func _belege(action: String, keys: Array) -> void:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			InputMap.action_erase_event(action, ev)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


## Neue Taste für eine Aktion. Liegt sie schon auf einer anderen, tauschen die beiden. Ergebnis: die andere Aktion oder "".
func setze_taste(action: String, key: int) -> String:
	var c := ConfigFile.new()
	c.load(SETTINGS)
	var alt: Array = _tasten_von(action)
	var getauscht := ""
	for t in TASTEN:
		if t[0] != action and _tasten_von(t[0]).has(key):
			getauscht = t[0]
			var ersatz: int = alt[0] if not alt.is_empty() else 0
			c.set_value("tasten", t[0], ersatz)
			_belege(t[0], [ersatz] if ersatz > 0 else [])
	c.set_value("tasten", action, key)
	_belege(action, [key])
	c.save(SETTINGS)
	return getauscht


func tasten_zuruecksetzen() -> void:
	var c := ConfigFile.new()
	c.load(SETTINGS)
	if c.has_section("tasten"):
		c.erase_section("tasten")
	c.save(SETTINGS)
	lade_tasten()


## Lesbarer Name der Taste(n) einer Aktion, nach der eigenen Tastatur beschriftet
func taste_text(action: String) -> String:
	var l: Array = []
	for k in _tasten_von(action):
		var shown := DisplayServer.keyboard_get_label_from_physical(k)
		l.append(OS.get_keycode_string(shown if shown != KEY_NONE else k))
	return " / ".join(l) if not l.is_empty() else "–"


# ---------------------------------------------------------------- Anzeige-Einstellungen

var ui_f := 1.0              # UI-Größe aus den Optionen (1.0 = wie bisher)
var autosave := 120.0        # Sekunden zwischen zwei automatischen Speicherungen (0 = aus)
var auto_sammeln := false    # loses Material neben der Figur kommt von selbst in die Tasche


func lade_anzeige() -> void:
	var c := ConfigFile.new()
	c.load(SETTINGS)
	ui_f = clampf(float(c.get_value("anzeige", "ui_groesse", 1.0)), 0.6, 2.0)
	autosave = maxf(0.0, float(c.get_value("spiel", "autosave", 120.0)))
	auto_sammeln = bool(c.get_value("spiel", "auto_sammeln", false))


func _pad_axis(action: String, axis: JoyAxis, v: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = v
	ev.device = -1
	InputMap.action_add_event(action, ev)
	InputMap.action_set_deadzone(action, 0.4)


func _key(action: String, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)
