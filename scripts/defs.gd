extends Node
## Defs – zentrale Spieldaten: Materialien, Maschinen, Rezepte, Stufen.
## Alles kommt aus res://data/*.json. Mods aus res://mods/<id>/ und user://mods/<id>/
## können Materialien, Maschinen und Rezepte ergänzen oder überschreiben (siehe MODDING.md).

const VERSION := "0.3.0"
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
var pal := PackedByteArray()   # id*16 + shade*4 -> RGBA
var colors: Array = []         # id -> Color
var MACH := 0

var machines := {}             # key -> def
var machine_order: Array = []
var recipes: Array = []        # {machine, in:{id:n}, out:{id:n}, time}
var accepts := {}              # machine key -> {id: true}
var start_inventory := {}
var start_unlocked: Array = []
var tiers: Array = []
var weapons := {}              # key -> def
var weapon_order: Array = []
var mobs := {}                 # key -> def
var start_weapons: Array = []
var day := {}                  # Tag/Nacht: length_sec, night_from, night_to, start
var food := {}                 # mat_id -> Heilung
var mods: Array = []           # geladene Mods {id, name, version, path}
var mod_signature := ""


func _ready() -> void:
	_setup_input()
	reload()


func reload() -> void:
	materials.clear(); mat_id.clear(); machines.clear(); machine_order.clear()
	recipes.clear(); accepts.clear(); tiers.clear(); mods.clear()
	weapons.clear(); weapon_order.clear(); mobs.clear(); food.clear()
	var raw_recipes: Array = []
	var prog := {}
	_merge(_read_json("res://data/materials.json"), raw_recipes, prog)
	_merge(_read_json("res://data/machines.json"), raw_recipes, prog)
	_merge(_read_json("res://data/recipes.json"), raw_recipes, prog)
	_merge(_read_json("res://data/progress.json"), raw_recipes, prog)
	_merge(_read_json("res://data/weapons.json"), raw_recipes, prog)
	_merge(_read_json("res://data/mobs.json"), raw_recipes, prog)
	_load_mods(raw_recipes, prog)
	_build_tables()
	_build_recipes(raw_recipes)
	start_inventory = {}
	for k in prog.get("start_inventory", {}):
		if mat_id.has(k):
			start_inventory[mat_id[k]] = int(prog["start_inventory"][k])
	start_unlocked = Array(prog.get("start_unlocked", [])) + Array(prog.get("extra_unlocks", []))
	tiers = prog.get("tiers", [])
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
	for key in d.get("mobs", {}):
		if mobs.has(key):
			for k in d.mobs[key]:
				mobs[key][k] = d.mobs[key][k]
		else:
			mobs[key] = d.mobs[key].duplicate()
	for r in d.get("recipes", []):
		raw_recipes.append(r)
	for k in ["start_inventory", "start_unlocked", "tiers", "start_weapons", "day"]:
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
	pal.resize(128 * 16); pal.fill(0)
	colors.clear(); colors.resize(128)
	for i in 128:
		colors[i] = Color.MAGENTA
	for id in materials.size():
		var m: Dictionary = materials[id]
		kind[id] = KINDS.get(m.get("kind", "pulver"), POWDER)
		density[id] = clampi(int(m.get("density", 40)), 0, 255)
		hardness[id] = clampi(int(m.get("hardness", 1)), 0, 9)
		var c := Color.from_string(str(m.get("color", "#ff00ff")), Color.MAGENTA)
		colors[id] = c
		var shades := [c.darkened(0.10), c, c.lightened(0.07), c.darkened(0.04)]
		for s in 4:
			var sc: Color = shades[s]
			var o := id * 16 + s * 4
			pal[o] = sc.r8; pal[o + 1] = sc.g8; pal[o + 2] = sc.b8; pal[o + 3] = c.a8
	MACH = mat_id.get("maschine", 0)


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
	var d: Dictionary = machines.get(type, {})
	return _ids(d.get("cost", {}), line_units(type, length))


## Wie oft die Grundkosten bei einer Linie der Länge length anfallen
func line_units(type: String, length: int) -> int:
	var d: Dictionary = machines.get(type, {})
	if str(d.get("line", "")) == "" or length <= 0:
		return 1
	return int(ceil(float(length) / maxf(1.0, float(d.get("cost_cells", 1)))))


func weapon_cost_ids(key: String) -> Dictionary:
	return _ids(weapons.get(key, {}).get("cost", {}), 1)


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
	_key("springen", [KEY_W, KEY_SPACE, KEY_UP])
	_key("runter", [KEY_S, KEY_DOWN])
	_key("drehen", [KEY_R])
	_key("benutzen", [KEY_E])
	_key("material", [KEY_Q])
	_key("abreissen", [KEY_X])
	_key("speichern", [KEY_F5])
	_key("hilfe", [KEY_F1])
	_key("spielerliste", [KEY_TAB])
	_key("waffe", [KEY_F])
	_key("werkbank", [KEY_C])
	_key("essen", [KEY_H])


func _key(action: String, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)
