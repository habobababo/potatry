extends Node
## Bau-Werkzeuge: Abriss (auch als Rahmen), Ausschneiden, Kopieren, Einfügen, Rückgängig und Wiederholen.
## Auswahl und Zwischenablage liegen beim Spieler; gebaut und abgerissen wird nur beim Host.
##
## Eine Änderung ist {add, addw, adde, del, delw, dele}: hinzugefügte/entfernte Maschinen (Kopien), Mauer-
## und Erdzellen (Index). Rückgängig heißt: umgekehrt ausführen – das Ergebnis ist wieder eine Änderung.

const MAX_UNDO := 60
const MAX_ITEMS := 250
const MAX_W := 400
const MAX_H := 300
const FILTERS := [["alles", "Alles"], ["baender", "Nur Bänder + Aufzüge"], ["maschinen", "Nur Maschinen"], ["mauern", "Nur Mauern"]]

var game: Node2D
var world: Node2D
var machines: Node2D

# eigener Spieler
var filter := "alles"
var clip := {}                     # {w, h, items: [...], walls: [Vector2i]}
var info := {}                     # Anzeige fürs HUD {count, ids}
var _start := Vector2i(-1, -1)

# Host
var _undo := {}                    # Spielername -> [Änderungen]
var _redo := {}


func reset() -> void:
	_start = Vector2i(-1, -1)
	machines.select = Rect2i()
	machines.select_ids = []
	info = {}


# ---------------------------------------------------------------- Maus (eigener Spieler)

func handle(tool: String, mc: Vector2i, edge: bool, held: bool, released: bool) -> void:
	if tool == "*einfuegen":
		_handle_paste(mc, edge)
		return
	if edge:
		_start = mc
	var dragging := _start.x >= 0 and (held or released)
	var a := _start if dragging else mc
	var rect := Rect2i(mini(a.x, mc.x), mini(a.y, mc.y), absi(a.x - mc.x) + 1, absi(a.y - mc.y) + 1)
	rect.size = Vector2i(mini(rect.size.x, MAX_W), mini(rect.size.y, MAX_H))
	var demolish := tool == "*abriss"
	machines.select_color = Color("#ff6a55") if demolish else Color("#ffd84a") if tool == "*siegel" else Color("#5fe8ee")
	machines.select = rect if dragging else Rect2i()
	machines.select_ids = ids_in(rect, filter if demolish else "alles", demolish)
	if not dragging and not machines.select_ids.is_empty():
		machines.select = Rect2i(mc, Vector2i.ONE)
	info = {"ids": machines.select_ids}
	if not released or _start.x < 0:
		return
	_start = Vector2i(-1, -1)
	if tool == "*siegel":
		game._send("req_siegel", [rect])
		return
	if demolish:
		if rect.size == Vector2i.ONE and machines.select_ids.is_empty():
			# einzelner Klick auf eine Mauer: ein kleines Stück, ohne Maschinen daneben zu treffen
			if filter in ["alles", "mauern"]:
				game._send("req_demolish", [rect.grow(1), "mauern"])
		else:
			game._send("req_demolish", [rect, filter])
	else:
		var cut := tool == "*ausschneiden"
		if cut and ids_in(rect, "alles", false).size() > MAX_ITEMS:
			game.hud.toast("Zu viel auf einmal: höchstens %d Maschinen." % MAX_ITEMS, 3.0)
			return
		make_clip(rect)
		if clip.is_empty():
			game.hud.toast("Im Rahmen liegt keine Maschine oder Mauer.", 2.0)
		else:
			if cut:
				# Material kommt ins Inventar zurück und bezahlt so das Einfügen
				game._send("req_demolish", [rect, "alles"])
			game.set_tool("*einfuegen")
			var what := "%d Maschinen" % clip.items.size()
			if not clip.walls.is_empty():
				what += " und %d Mauerzellen" % clip.walls.size()
			game.hud.toast("%s %s – klicken zum Einfügen, R spiegelt." % [what, "ausgeschnitten" if cut else "kopiert"], 3.0)


## Material einer Zelle aus dem Baumenü: Mauer oder gewachsene Erde
func _zelle(art: String) -> int:
	var d: Dictionary = Defs.machines[art]
	return Defs.mid(str(d.get("material", "mauer"))) | (world.FIXED if d.get("gewachsen", false) else 0)


## Auf einem fremden Planeten ist die Rakete der einzige Weg nach Hause und bleibt stehen
func _fest(m: Dictionary) -> bool:
	return m.beh == "rakete" and not game.sterne.daheim()


## Andere Welt: was dort rückgängig zu machen wäre, gibt es hier nicht
func vergiss() -> void:
	_undo = {}
	_redo = {}


func ids_in(rect: Rect2i, f: String, demolish: bool) -> Array:
	var out: Array = []
	if f == "mauern":
		return out
	for m in machines.list.values():
		if m.beh == "ziel" or _fest(m) or m.beh == "truhe" and not (demolish and m.cfg.get("open", false)):
			continue
		var lane: bool = machines.carries(m)
		if f == "baender" and not lane or f == "maschinen" and lane:
			continue
		if rect.intersects(Rect2i(m.x, m.y, m.w, m.h)):
			out.append(m.id)
	return out


func walls_in(rect: Rect2i, f: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	if f == "baender" or f == "maschinen":
		return out
	var wall := Defs.mid("mauer")
	for y in range(maxi(1, rect.position.y), mini(world.H - 1, rect.end.y)):
		for x in range(maxi(1, rect.position.x), mini(world.W - 1, rect.end.x)):
			if world.cells[y * world.W + x] == wall:
				out.append(y * world.W + x)
	return out


func make_clip(rect: Rect2i) -> void:
	var items: Array = []
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := Vector2i(-1, -1)
	for id in ids_in(rect, "alles", false):
		if items.size() >= MAX_ITEMS:
			break
		var m: Dictionary = machines.list[id]
		items.append({"type": m.type, "beh": m.beh, "x": m.x, "y": m.y, "w": m.w, "h": m.h, "dir": m.dir, "cfg": m.cfg.duplicate(true)})
		lo = Vector2i(mini(lo.x, m.x), mini(lo.y, m.y))
		hi = Vector2i(maxi(hi.x, m.x + m.w), maxi(hi.y, m.y + m.h))
	var walls: Array = []
	for i in walls_in(rect, "alles"):
		var c := Vector2i(i % world.W, i / world.W)
		walls.append(c)
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x + 1), maxi(hi.y, c.y + 1))
	if hi.x < 0:
		clip = {}
		return
	for it in items:
		it.x -= lo.x
		it.y -= lo.y
	clip = {"org": lo, "w": hi.x - lo.x, "h": hi.y - lo.y, "items": items, "walls": walls.map(func(c): return c - lo)}


## R beim Einfügen: links und rechts vertauschen
func mirror() -> void:
	if clip.is_empty():
		return
	if clip.has("org"):
		clip.org.x = -(clip.org.x + clip.w)
	for it in clip.items:
		it.x = clip.w - it.x - it.w
		it.dir = -it.dir
		if it.beh == "werfer":
			it.cfg.angle = posmod(180 - int(it.cfg.angle), 360)
		elif it.beh == "verteiler":
			it.cfg.outs = [it.cfg.outs[2], it.cfg.outs[1], it.cfg.outs[0]]
	clip.walls = clip.walls.map(func(c): return Vector2i(clip.w - 1 - c.x, c.y))


func clip_cost(c: Dictionary = clip) -> Dictionary:
	var sum := {}
	if c.is_empty():
		return sum
	for it in c.items:
		_add(sum, _cost(it))
	if not c.walls.is_empty():
		_add(sum, Defs.cost_ids("wand", c.walls.size()))
	return sum


func _handle_paste(mc: Vector2i, edge: bool) -> void:
	if clip.is_empty():
		machines.ghost = {}
		return
	var o := mc - Vector2i(clip.w / 2, clip.h / 2)
	if game.raster.an and clip.has("org"):
		# so versetzt wie das Original, damit kopierte Mauern wieder im Raster liegen
		var b: int = game.raster.B
		o += Vector2i(posmod(clip.org.x - o.x + b / 2, b) - b / 2, posmod(clip.org.y - o.y + b / 2, b) - b / 2)
	var near: bool = game.local.position.distance_to(Vector2(mc) * 2.0) <= (game.DIG_RANGE + 40) * 2.0
	var fern: bool = not near and game.kann("fernbau")      # Pollen-Drohnen
	near = near or fern
	var items: Array = []
	var all_ok := near
	for it in clip.items:
		var ok: bool = near and game.unlocked.has(it.type) and machines.can_place(it.type, o.x + it.x, o.y + it.y, it.w, it.h)
		all_ok = all_ok and ok
		items.append({"type": it.type, "beh": it.beh, "x": o.x + it.x, "y": o.y + it.y, "w": it.w, "h": it.h, "dir": it.dir, "ok": ok})
	machines.ghost = {"type": "*teile", "items": items, "walls": clip.walls.map(func(c): return c + o), "ok": near}
	info = {"near": near, "all_ok": all_ok}
	if edge:
		if not near:
			game.hud.toast("Zu weit weg.", 2.0)
			return
		var walls := PackedInt32Array()
		for c in clip.walls:
			walls.append_array([c.x + o.x, c.y + o.y])
		if fern:
			game.zug.schwarm(Vector2(mc) * 2.0)
		game._send("req_paste", [clip.items.map(func(it): return [it.type, it.x + o.x, it.y + o.y, it.w, it.h, it.dir, it.cfg]), walls])


# ---------------------------------------------------------------- Host: ausführen

func _add(sum: Dictionary, c: Dictionary) -> void:
	for k in c:
		sum[k] = int(sum.get(k, 0)) + int(c[k])


func _cost(m: Dictionary) -> Dictionary:
	var lane := str(Defs.machines[m.type].get("line", "")) != ""
	return Defs.cost_ids(m.type, (int(m.h) if m.beh == "aufzug" else maxi(int(m.w), int(m.h)) if m.beh == "rohr" else int(m.w)) if lane else 0)


## Nimmt eine Maschine weg, Kosten und Inhalt gehen ins Inventar. Gibt eine leere Kopie zurück.
func remove_machine(inv: Dictionary, id: int) -> Dictionary:
	var m: Dictionary = machines.list.get(id, {})
	if m.is_empty() or m.beh == "ziel" or _fest(m) or m.beh == "truhe" and not m.cfg.get("open", false):
		return {}
	_add(inv, _cost(m))
	if machines.carries(m):
		for k in m.im:
			_add(inv, {int(k): 1})
	_add(inv, m.buf)
	_add(inv, m.out)
	if m.beh == "bett":
		for pid in game.players:
			if game.players[pid].sleeping_bed == id:
				game._set_sleep(pid, 0)
	var copy := {"id": id, "type": m.type, "beh": m.beh, "x": m.x, "y": m.y, "w": m.w, "h": m.h, "dir": m.dir, "cfg": m.cfg.duplicate(true)}
	machines.remove(id)
	game.machine_removed(id)
	return {} if m.beh == "truhe" else copy


## Baut aus einer Kopie. id > 0 = unter der alten Nummer. Ergebnis: "" oder Grund
func place_machine(inv: Dictionary, t: Dictionary, id: int = 0) -> Array:
	var d: Dictionary = Defs.machines.get(t.type, {})
	if d.is_empty() or not d.get("buildable", true) or str(d.behavior) in ["wand", "setzling"] or not game.unlocked.has(t.type):
		return [0, "gesperrt"]
	var line := str(d.get("line", ""))
	var w := clampi(int(t.w), 2, int(d.get("max_len", 200))) if line == "h" else int(d.w)
	var h := clampi(int(t.h), 4, int(d.get("max_len", 200))) if line == "v" else int(d.h)
	if str(d.behavior) == "rohr":
		# liegt oder steht, immer gleich dick
		w = clampi(int(t.w), 2, int(d.max_len)) if int(t.w) >= int(t.h) else int(d.h)
		h = int(d.h) if int(t.w) >= int(t.h) else clampi(int(t.h), 2, int(d.max_len))
	if str(d.behavior) == "tuer" and int(t.w) == 2:      # Tür aus der Zeit vor den Blöcken
		w = 2
		h = 9
	if not machines.can_place(t.type, int(t.x), int(t.y), w, h):
		return [0, "platz"]
	var cost := _cost({"type": t.type, "beh": str(d.behavior), "w": w, "h": h})
	if not game._has(inv, cost):
		return [0, "material"]
	game._pay(inv, cost)
	var keep: int = machines.next_id
	if id > 0 and not machines.list.has(id):
		machines.next_id = id
	var m: Dictionary = machines.create(t.type, int(t.x), int(t.y), int(t.dir), 0, w, h)
	machines.next_id = maxi(keep, machines.next_id)
	game.apply_cfg(m, t.get("cfg", {}))
	game._machine_dirty[m.id] = true
	return [m.id, ""]


func _remove_walls(inv: Dictionary, cells: PackedInt32Array, art: String = "wand") -> PackedInt32Array:
	var out := PackedInt32Array()
	var wall := _zelle(art)
	for i in cells:
		if world.cells[i] == wall:
			world.cells[i] = 0
			world._touch(i)
			out.append(i)
	if not out.is_empty():
		_add(inv, Defs.cost_ids(art, out.size()))
	return out


func _place_walls(inv: Dictionary, cells: PackedInt32Array, art: String = "wand") -> PackedInt32Array:
	var out := PackedInt32Array()
	var wall := _zelle(art)
	var one := Defs.cost_ids(art, 1)
	var loses := PackedByteArray()      # lag im Weg, weicht zur Seite
	for i in cells:
		if i < world.W or i >= world.W * (world.H - 1):
			continue
		if not world.bau_frei(i) and not world.is_liquid(i % world.W, i / world.W):
			continue
		if not game._has(inv, one):
			break
		game._pay(inv, one)
		loses.append_array(world.raeume(i % world.W, i / world.W, 1, 1))
		world.cells[i] = wall
		world._touch(i)
		out.append(i)
	world.lege_ab(loses, out)
	return out


func record(pname: String, c: Dictionary) -> void:
	for k in ["add", "del"]:
		if not c.has(k):
			c[k] = []
	for k in ["addw", "delw", "adde", "dele"]:
		if not c.has(k):
			c[k] = PackedInt32Array()
	if _empty(c):
		return
	_push(_undo, pname, c)
	_redo.erase(pname)


func _empty(c: Dictionary) -> bool:
	return c.add.is_empty() and c.del.is_empty() and c.addw.is_empty() and c.delw.is_empty() and c.adde.is_empty() and c.dele.is_empty() \
		and c.get("geist", []).is_empty() and c.get("geistw", PackedInt32Array()).is_empty()


func _push(stack: Dictionary, pname: String, c: Dictionary) -> void:
	if not stack.has(pname):
		stack[pname] = []
	stack[pname].append(c)
	if stack[pname].size() > MAX_UNDO:
		stack[pname].pop_front()


func copy_of(id: int) -> Dictionary:
	var m: Dictionary = machines.list[id]
	return {"id": id, "type": m.type, "beh": m.beh, "x": m.x, "y": m.y, "w": m.w, "h": m.h, "dir": m.dir, "cfg": m.cfg.duplicate(true)}


func demolish(pname: String, inv: Dictionary, rect: Rect2i, f: String) -> int:
	var c := {"del": [], "delw": _remove_walls(inv, walls_in(rect, f))}
	for id in ids_in(rect, f, true):
		var copy := remove_machine(inv, id)
		if not copy.is_empty():
			c.del.append(copy)
	record(pname, c)
	return c.del.size() + c.delw.size()


## items: [[type, x, y, w, h, dir, cfg]], walls: x,y-Paare. Ergebnis: Meldung
func paste(pname: String, inv: Dictionary, items: Array, walls: PackedInt32Array) -> String:
	var c := {"add": [], "geist": []}
	var why := {}
	var n := mini(items.size(), MAX_ITEMS)
	for k in n:
		var t: Array = items[k]
		var teil := {"type": str(t[0]), "x": t[1], "y": t[2], "w": t[3], "h": t[4], "dir": t[5], "cfg": t[6]}
		var res := place_machine(inv, teil)
		if res[0] > 0:
			c.add.append(copy_of(res[0]))
		else:
			why[res[1]] = int(why.get(res[1], 0)) + 1
			if res[1] == "material":
				# Geisterbau: wird gebaut, sobald das Material da ist
				var gid: int = game.geister.neu(pname, teil)
				if gid > 0:
					c.geist.append(gid)
	var cells := PackedInt32Array()
	for k in range(0, mini(walls.size() - 1, 40000), 2):
		if world.inside(walls[k], walls[k + 1]):
			cells.append(walls[k + 1] * world.W + walls[k])
	c.addw = _place_walls(inv, cells)
	if c.addw.size() < cells.size():
		# Mauern ohne Material: freie Zellen werden zu Geistern
		var gesetzt := {}
		for i in c.addw:
			gesetzt[i] = true
		var rest := PackedInt32Array()
		for i in cells:
			if not gesetzt.has(i) and (world.bau_frei(i) or world.is_liquid(i % world.W, i / world.W)):
				rest.append(i)
		game.geister.neue_waende(pname, rest)
		c.geistw = rest
	record(pname, c)
	var miss: int = n - c.add.size() + cells.size() - c.addw.size()
	if miss == 0:
		return "Eingefügt."
	var text := "%d von %d Teilen eingefügt" % [c.add.size() + c.addw.size(), n + cells.size()]
	if not c.geist.is_empty() or not c.get("geistw", PackedInt32Array()).is_empty():
		return text + " – der Rest wartet als Geisterbau und entsteht von selbst, sobald du mit genug Material in der Nähe bist."
	return text + (" – zu wenig Material." if why.has("material") or c.addw.size() < cells.size() and not why.has("platz") else " – der Rest hatte keinen Platz.")


func step_back(pname: String, inv: Dictionary, redo: bool) -> String:
	var from := _redo if redo else _undo
	var stack: Array = from.get(pname, [])
	if stack.is_empty():
		return "Nichts zu wiederholen." if redo else "Nichts rückgängig zu machen."
	var c: Dictionary = stack.pop_back()
	# Geister aus diesem Einfügen gehen mit weg (kommen beim Wiederholen nicht zurück)
	for gid in c.get("geist", []):
		game.geister.weg(int(gid))
	for i in c.get("geistw", PackedInt32Array()):
		game.geister.waende.erase(i)
		game.geister.art.erase(i)
		game.geister._dirty = true
	var done := {"add": [], "del": [], "delw": _remove_walls(inv, c.addw), "dele": _remove_walls(inv, c.adde, "erdblock")}
	for m in c.add:
		# nur entfernen, wenn unter der Nummer noch dieselbe Maschine steht
		if machines.list.has(m.id) and machines.list[m.id].type == m.type:
			var copy := remove_machine(inv, m.id)
			if not copy.is_empty():
				done.del.append(copy)
	var failed := 0
	for m in c.del:
		var res := place_machine(inv, m, m.id)
		if res[0] > 0:
			done.add.append(copy_of(res[0]))
		else:
			failed += 1
	done.addw = _place_walls(inv, c.delw)
	done.adde = _place_walls(inv, c.dele, "erdblock")
	if not _empty(done):
		_push(_undo if redo else _redo, pname, done)
	if failed > 0:
		return "%d Teile ließen sich nicht wiederherstellen (Platz oder Material fehlt)." % failed
	return "Wiederholt." if redo else "Rückgängig gemacht."
