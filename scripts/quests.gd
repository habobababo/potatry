extends Node
## Quests (data/quests.json, Welten ab 1.0): die Hauptquest führt an der Mutterpotato entlang, Nebenquests zeigen den Rest.
## Der Stand gehört der ganzen Welt. Der Host prüft zweimal pro Sekunde, was erreicht ist; Erreichtes geht nicht mehr verloren.

const CELL := 2

const WorldGen := preload("res://scripts/worldgen.gd")
var game: Node2D
var fertig := {}             # Quest -> true
var stand := {}              # Quest -> [bester Wert je Ziel]
var wuensche := {}          # mat_id -> so viel muss insgesamt geliefert werden (offene Quests)
var stufe_dran := true      # eine offene Quest verlangt die nächste Stufe der Mutterpotato
var _t := 0


func neu() -> bool:
	return game.evo.regeln >= 5 and not Defs.quests.is_empty()


func lade(d: Dictionary) -> void:
	fertig = d.get("fertig", {}).duplicate()
	stand = d.get("stand", {}).duplicate(true)


## Entwickler-Sprung: Hauptquest genau bis zur Stufe t der Mutterpotato abhaken, ohne Belohnung
func springe(t: int) -> void:
	var haupt: Array = Defs.quests.keys().filter(func(k): return Defs.quests[k].get("haupt", false))
	var bis := -1
	for i in haupt.size():
		for z in Defs.quests[haupt[i]].get("ziele", []):
			if z.art == "stufe" and soll(z) <= t:
				bis = i
	for i in haupt.size():
		stand.erase(haupt[i])
		if i <= bis:
			fertig[haupt[i]] = true
		else:
			fertig.erase(haupt[i])
	rechne()
	for peer in game.ready_peers:
		game.rpc_id(peer, "rx_quests", bild())


func bild() -> Dictionary:
	return {"fertig": fertig, "stand": stand}


## Läuft gerade: Vorgänger fertig, selbst noch nicht
func offen(k: String) -> bool:
	return not fertig.has(k) and _da(k) and Defs.quests[k].get("nach", []).all(func(v): return fertig.has(v) or not _da(v))


## Gibt es diese Quest in dieser Welt? (regeln = erst ab diesem Regelwerk)
func _da(k: String) -> bool:
	return Defs.quests.has(k) and int(Defs.quests[k].get("regeln", 0)) <= game.evo.regeln


func rechne() -> void:
	wuensche = {}
	stufe_dran = true
	if not neu():
		return
	stufe_dran = offene(true).is_empty()
	for k in Defs.quests:
		if not offen(k):
			continue
		for z in Defs.quests[k].get("ziele", []):
			if z.art == "liefere":
				var id := Defs.mid(str(z.mat))
				wuensche[id] = maxi(int(wuensche.get(id, 0)), soll(z))
			elif z.art == "stufe" and soll(z) > int(game.tier):
				stufe_dran = true


func offene(haupt: bool) -> Array:
	return Defs.quests.keys().filter(func(k): return bool(Defs.quests[k].get("haupt", false)) == haupt and offen(k))


func soll(z: Dictionary) -> int:
	return int(z.get("n", 1))


func wert(k: String, i: int) -> int:
	var s: Array = stand.get(k, [])
	return int(s[i]) if i < s.size() else 0


func ziel_text(z: Dictionary) -> String:
	match str(z.art):
		"futter":
			return "Wildknollen fressen"
		"habe":
			return "%s besorgen" % Defs.mat_name(Defs.mid(str(z.mat)))
		"liefere":
			return "%s an die Mutterpotato liefern" % Defs.mat_name(Defs.mid(str(z.mat)))
		"baue":
			return "%s bauen" % Defs.machines.get(str(z.maschine), {}).get("name", "?")
		"stufe":
			return "Mutterpotato auf Stufe %d bringen" % soll(z)
		"hacke":
			for k in game.tool_list():
				if int(Defs.tools[k].get("level", 0)) >= soll(z):
					return "%s herstellen" % Defs.tools[k].name
		"boss":
			return "%s besiegen" % Defs.mobs.get(str(z.boss), {}).get("name", "?")
		"waffen":
			return "Waffe herstellen" if soll(z) <= 2 else "Waffen besitzen"
		"truhen":
			return "Truhe öffnen" if soll(z) == 1 else "Truhen öffnen"
		"tiefe":
			return "In die Schicht „%s“ vordringen" % WorldGen.SCHICHTEN[clampi(soll(z), 0, 4)] if game.map_version == 4 else "In die mittlere Tiefe vordringen" if soll(z) == 1 else "In die tiefste Schicht vordringen"
		"forschung":
			return "Forschung abschließen"
		"bett":
			return "Im geschlossenen Raum am Bett E drücken"
		"herz":
			return "Das Erdherz wecken"
		"siegel":
			return "Werk versiegeln"
		"planet":
			return "Zum Planeten %s fliegen" % game.sterne.name_von(str(z.ort))
	return "?"


## Lohnt sich eine Zahl hinter dem Ziel?
func mit_zahl(z: Dictionary) -> bool:
	return soll(z) > 1 and not str(z.art) in ["stufe", "hacke", "waffen", "tiefe"]


# ---------------------------------------------------------------- Host

func tick() -> void:
	_t += 1
	if _t % 30 != 0 or not neu():
		return
	var neues := false
	for k in Defs.quests:
		if not offen(k):
			continue
		var ziele: Array = Defs.quests[k].get("ziele", [])
		var s: Array = stand.get(k, [])
		s.resize(ziele.size())
		var alle := true
		for i in ziele.size():
			var alt := int(s[i]) if s[i] != null else 0
			var n := mini(maxi(alt, _messen(ziele[i])), soll(ziele[i]))
			if n != alt or s[i] == null:
				s[i] = n
				neues = true
			alle = alle and n >= soll(ziele[i])
		stand[k] = s
		if alle:
			_schaffe(k)
			neues = true
	rechne()
	if neues:
		for peer in game.ready_peers:
			game.rpc_id(peer, "rx_quests", bild())


func _schaffe(k: String) -> void:
	var q: Dictionary = Defs.quests[k]
	fertig[k] = true
	stand.erase(k)
	var lohn := Defs._ids(q.get("lohn", {}), 1)
	if not lohn.is_empty():
		for pid in game.peer_names:
			var inv = game._inv_for(pid)
			if inv == null or not game.players.has(pid):
				continue
			for id in lohn:
				inv[id] = int(inv.get(id, 0)) + int(lohn[id])
			game._mark_inv(pid)
	for p in game.players.values():
		game.mobs._event(["mana", p.position.x / CELL, p.position.y / CELL - 4.0])
	game.held.xp_alle(game.held.xp_wert("quest", 100))
	game._broadcast_toast("%s geschafft: %s%s" % ["Hauptquest" if q.get("haupt", false) else "Nebenquest", q.name, "\nBelohnung: " + Defs.ids_text(lohn) if not lohn.is_empty() else ""])


func _messen(z: Dictionary) -> int:
	match str(z.art):
		"futter":
			return maxi(int(game.evo.futter), soll(z) if game.evo.arme() else 0)
		"habe":
			var id := Defs.mid(str(z.mat))
			var best := int(game.delivered.get(id, 0))
			for inv in game.inventories.values():
				best = maxi(best, int(inv.get(id, 0)))
			return best
		"liefere":
			return int(game.delivered.get(Defs.mid(str(z.mat)), 0))
		"baue":
			var n := 0
			for m in game.machines.list.values():
				if m.type == z.maschine:
					n += 1
			return n
		"stufe":
			return int(game.tier)
		"hacke":
			var best := 0
			for k in game.picks.values():
				best = maxi(best, int(Defs.tools.get(k, {}).get("level", 0)))
			return best
		"boss":
			return int(game.bosse.siege.get(str(z.boss), 0))
		"waffen":
			var best := 0
			for l in game.weapons_owned.values():
				best = maxi(best, l.size())
			return best
		"truhen":
			return game.machines.list.values().filter(func(m): return m.beh == "truhe" and m.cfg.get("open", false)).size()
		"tiefe":
			var best := 0
			for p in game.players.values():
				best = maxi(best, game.schicht(p.position / CELL))
			return best
		"forschung":
			return game.tech_done.size()
		"bett":
			return game.beds.size()
		"herz":
			return int(game.fabrik.herz)
		"siegel":
			return game.siegel.gruppen.size()
		"planet":
			return 1 if game.sterne.besucht.has(str(z.ort)) else 0
	return 0
