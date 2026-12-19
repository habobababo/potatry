extends RefCounted
## Prüft die Vorlagen (data/vorlagen.json) im echten Spiel:  godot --headless --path . -- --host --vorlagen --quit-after=2000
## Baut alle Vorlagen nebeneinander in den Himmel über dem Start, füllt Trichter (und Rohre) mit den Zutaten,
## lässt die Fabrik laufen und schaut, ob in der Lagertruhe ankommt, was die Vorlage verspricht.
## Ohne --headless bleibt das Fenster Baupläne auf dem Reiter Vorlagen offen (für Bildschirmfotos).

var game: Node2D
var gebaut: Array = []      # [Vorlage, Lagertruhe, erwartete Material-IDs]
var fertig := false


func _init(g: Node2D) -> void:
	game = g


func aufbauen() -> void:
	for k in Defs.machine_order:
		game.unlocked[k] = true
	for k in Defs.vorlagen:
		for m in Defs.vorlagen[k].get("braucht", []):
			game.my_inv[Defs.mid(str(m))] = 500
	var w: Node2D = game.world
	var x: int = maxi(10, game.spawn.x - 400)
	var boden: int = maxi(60, game.spawn.y - 120)
	for key in Defs.vorlagen:
		var v: Dictionary = Defs.vorlagen[key]
		var plan: Dictionary = v.plan
		var y0: int = boden - int(plan.h)
		# Platz freiräumen, darunter drei Zellen Erde als Boden
		for yy in range(y0 - 40, boden + 3):
			for xx in range(x - 2, x + int(plan.w) + 2):
				w.set_cell(xx, yy, Defs.mid("erde") if yy >= boden else 0)
		var ids: Array = []
		for it in plan.items:
			var m: Dictionary = game.machines.create(str(it[0]), x + int(it[1]), y0 + int(it[2]), int(it[5]), 0, int(it[3]), int(it[4]))
			if it[6] is Dictionary:
				m.cfg.merge(it[6], true)
			ids.append(m)
		var lager: Dictionary = {}
		var soll: Array = []
		for f in v.fluss:
			var mat := Defs.mid(str(f.mat))
			var erst: Dictionary = ids[int(f.weg[0])]
			var letzt: Dictionary = ids[int(f.weg[-1])]
			if letzt.beh == "lager":
				lager = letzt
				soll.append(mat)
			elif erst.beh == "trichter":
				erst.buf[mat] = 200
				erst.n += 200
			elif erst.beh == "pumpe":
				erst.buf = {mat: 400}
				erst.n = 400
		gebaut.append([key, lager, soll])
		x += int(plan.w) + 12


## Am Ende: Was liegt in den Truhen?
func bericht() -> void:
	fertig = true
	var ok := true
	for g in gebaut:
		var lager: Dictionary = g[1]
		var da: Dictionary = lager.get("buf", {})
		var treffer: Array = g[2].filter(func(m): return int(da.get(m, 0)) > 0)
		var gut := not treffer.is_empty()
		var art: String = Defs.vorlagen[g[0]].get("maschine", "")
		if art in ["bohrer", "basaltbohrer"]:
			gut = not da.is_empty()          # fördert, was im Boden liegt
		elif art == "faeller" and da.is_empty():
			print("VORLAGE ??   %s  Bäume wachsen erst nach 45–75 s, länger laufen lassen" % g[0])
			continue
		ok = ok and gut
		var inhalt: Array = []
		for m in da:
			inhalt.append("%s %d" % [Defs.mat_key(m), int(da[m])])
		print("VORLAGE %s %s  %s" % ["OK  " if gut else "FAIL", g[0], ", ".join(inhalt)])
	print("VORLAGEN ", "ALLES OK" if ok else "FEHLER")


## Fenster offen lassen, damit es aufs Foto kommt
func fenster() -> void:
	var b = game.hud.bauplan
	if not b.visible:
		b.toggle()
	b._setze_tab(1)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--vorlage="):
			b._waehle(a.substr(10))
