extends Node
## Evolution der Kartoffel (neue Welten, Regelwerk 2). Die Stufe gehört der ganzen Welt: Was einer frisst,
## lässt alle wachsen, und wer später dazukommt, hat sofort die Stufe der Welt. Stufen: data/progress.json → "evolution".
## 0 = Knolle (rollt nur), 1 = Füßchen (läuft, springt), 2 = Wurzelarme (gräbt und baut wie bisher).
## Alte Welten (regeln = 1) stehen immer auf der letzten Stufe und spielen sich wie vorher.

const WorldGen := preload("res://scripts/worldgen.gd")
const CELL := 2
const ARME := 2
const RAM_TICKS := 5         # so oft (Ticks) darf eine rollende Knolle Erde wegdrücken
const BRUECKE := 520         # so weit um den Start ist die Oberfläche geschlossen (Zellen)

var game: Node2D
var regeln := 2
var stufe := 0
var futter := 0              # gefressene Wildknollen (Zellen)
var frei := false            # Entwickler: Bauen kostet nichts (entwickler.gd)
var gemuetlich := false      # keine Tomaten in der Nacht, die Mutterpotato und die Quests verlangen die Hälfte
var _t := 0
var _ram_at := {}            # Spieler-ID -> Tick
var _hit_at := {}            # Gegner-ID -> Tick


func arme() -> bool:
	return regeln < 2 or stufe >= ARME


func springt() -> bool:
	return regeln < 2 or stufe >= 1


func need(s: int) -> int:
	return int(Defs.evolution[s].get("need", 0)) / (2 if gemuetlich else 1) if s < Defs.evolution.size() else 0


func stufe_name(s: int) -> String:
	return str(Defs.evolution[s].get("name", "")) if s < Defs.evolution.size() else ""


func stand() -> Array:
	return [regeln, stufe, futter, frei, gemuetlich]


func setze(a: Array) -> void:
	regeln = int(a[0])
	stufe = int(a[1])
	futter = int(a[2])
	setze_frei(a.size() > 3 and bool(a[3]))
	gemuetlich = a.size() > 4 and bool(a[4])


func setze_frei(an: bool) -> void:
	frei = an
	Defs.frei_bauen = an


# ---------------------------------------------------------------- Neue Welt

## Rund um den Start: Löcher in der Oberfläche überdecken (ohne Sprung käme man nicht weiter) und Wildknollen verteilen
func bereite_welt(s: int) -> void:
	var w: Node2D = game.world
	var erde := Defs.mid("erde")
	var sx: int = game.spawn.x
	for x in range(maxi(4, sx - BRUECKE), mini(w.W - 4, sx + BRUECKE)):
		var y := WorldGen.surface_at(x, game.map_version)
		var leer := true
		for k in 6:
			if w.get_mat(x, y + k) != 0:
				leer = false
		if leer:
			for k in 5:
				w.set_cell(x, y + k, erde | 128)
	var rng := RandomNumberGenerator.new()
	rng.seed = s + 91
	for i in 14:
		var side := 1 if i % 2 == 0 else -1
		haufen(sx + side * (34 + (i / 2) * 62 + rng.randi_range(0, 24)))


## Kleiner Haufen loser Wildknollen auf der Oberfläche
func haufen(cx: int) -> bool:
	var w: Node2D = game.world
	var kn := Defs.mid("knolle")
	if kn <= 0 or cx < 12 or cx > w.W - 12:
		return false
	var n := 0
	for dx in range(-5, 6):
		var x := cx + dx
		var y := WorldGen.surface_at(x, game.map_version)
		if w.get_mat(x, y) <= 0 or w.is_liquid(x, y):
			continue
		for k in 4 - absi(dx) / 2:
			if w.get_mat(x, y - 1 - k) == 0:
				w.set_cell(x, y - 1 - k, kn)
				n += 1
	return n > 0


# ---------------------------------------------------------------- Host, jeder Tick

func tick() -> void:
	_t += 1
	if regeln < 2:
		return
	_rammen()
	if stufe >= ARME or stufe + 1 >= Defs.evolution.size():
		return
	if _t % 2 == 0:
		_fressen()
	if _t % 720 == 0:
		# Nachschub, falls alles in der Nähe gefressen oder verschüttet ist
		haufen(int(game.spawn.x) + (1 if randf() < 0.5 else -1) * randi_range(30, 260))


func _fressen() -> void:
	var w: Node2D = game.world
	var kn := Defs.mid("knolle")
	for p in game.players.values():
		if p.sleeping_bed != 0:
			continue
		var c := Vector2i(int(floor(p.position.x / CELL)), int(floor((p.position.y - 0.01) / CELL)))
		var n := 0
		for dy in range(-9, 3):
			for dx in range(-5, 6):
				if w.get_mat(c.x + dx, c.y + dy) == kn and w.take(c.x + dx, c.y + dy, 0) == kn:
					n += 1
		if n > 0:
			game.mobs._event(["brocken", c.x, c.y - 2, kn])
			gib_futter(n)


func gib_futter(n: int) -> void:
	futter += n
	game._progress_dirty = true
	while stufe < ARME and stufe + 1 < Defs.evolution.size() and futter >= need(stufe + 1):
		stufe += 1
		for p in game.players.values():
			game.mobs._event(["mana", p.position.x / CELL, p.position.y / CELL - 4.0])
		game._broadcast_toast(str(Defs.evolution[stufe].get("text", "")))


## Wer schnell rollt, rammt Gegner: die einzige Waffe, solange man keine Arme hat
func _rammen() -> void:
	for p in game.players.values():
		if not p.flags & 64 or absf(p._speed_x) < 95.0:
			continue
		for m in game.mobs.list:
			var s := float(game.mobs.def(m).get("size", 6))
			if absf(m.x - p.position.x / CELL) > s * 0.5 + 4.0 or absf(m.y - p.position.y / CELL) > s + 4.0:
				continue
			if _t - int(_hit_at.get(m.id, -100)) < 24:
				continue
			_hit_at[m.id] = _t
			game.mobs.hurt(m, 4.0 + absf(p._speed_x) * 0.03, signf(p._speed_x) * 1.6, p.peer_id)
	if _t % 600 == 0:
		_hit_at.clear()


# ---------------------------------------------------------------- Erde wegdrücken

## Zellen, die eine rollende Knolle vor sich wegdrückt. Der Gang steigt an, so kommt man aus jeder Grube; tief = nach unten.
func _ram_zellen(foot: Vector2i, dir: int, tief: bool) -> Array:
	var w: Node2D = game.world
	var out: Array = []
	for dy in (range(-9, 3) if tief else range(-11, -1)):
		for k in range(-4, 7):
			var x: int = foot.x + k * dir
			var y: int = foot.y + int(dy)
			var m: int = w.get_mat(x, y)
			if m > 0 and m != Defs.MACH and Defs.kind[m] == Defs.POWDER and Defs.hardness[m] == 1 and Defs.level[m] == 0 and not w.is_tree(x, y):
				out.append(Vector2i(x, y))
	return out


## Eigener Spieler stößt beim Rollen an: lässt sich das wegdrücken? Dann beim Host anfragen.
func ramme(p: Node2D, dir: int, tief: bool) -> bool:
	var foot := Vector2i(int(floor(p.position.x / CELL)), int(floor((p.position.y - 0.01) / CELL)))
	if _ram_zellen(foot, dir, tief).is_empty():
		return false
	game._send("req_ram", [foot, dir, tief])
	return true


func ram(pid: int, foot: Vector2i, dir: int, tief: bool) -> void:
	var p: Node2D = game.players.get(pid)
	var inv = game._inv_for(pid)
	if regeln < 2 or p == null or inv == null or p.sleeping_bed != 0 or absi(dir) != 1:
		return
	if p.position.distance_to(Vector2(foot) * CELL) > 30.0 * CELL:
		return
	if _t - int(_ram_at.get(pid, -1000)) < RAM_TICKS:
		return
	_ram_at[pid] = _t
	var kn := Defs.mid("knolle")
	var frei: int = game.inv_cap() - game._inv_total(inv)
	var gefressen := 0
	var last := 0
	for c in _ram_zellen(foot, dir, tief):
		var m: int = game.world.take(c.x, c.y, 0)
		if m <= 0:
			continue
		last = m
		if m == kn and stufe < ARME:
			gefressen += 1
		elif frei > 0:
			inv[m] = int(inv.get(m, 0)) + 1
			frei -= 1
	if last > 0:
		game._mark_inv(pid)
		game.mobs._event(["brocken", foot.x + dir * 4, foot.y - 4, last])
	if gefressen > 0:
		gib_futter(gefressen)
