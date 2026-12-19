extends PanelContainer
## Lexikon (K): Woher kommt ein Material, wozu braucht man es, was kann eine Maschine. Jeder Eintrag ist anklickbar.
## Alles wird aus den Spieldaten gerechnet und kennt damit auch Mods; nur die Fundorte stehen als Text in data/fundorte.json.
## Einträge: "m:eisen" = Material, "k:ofen" = Maschine (wie bei Icons.any).

const Style := preload("res://scripts/style.gd")
const WorldGen := preload("res://scripts/worldgen.gd")
const CELL := 2
const BREIT := 600            # Textbreite der Seite rechts
const GRAU := "#b9b0c8"

var game: Node2D
var hud: CanvasLayer
var eintrag := ""
var _verlauf: Array = []
var _suche: LineEdit
var _liste: VBoxContainer
var _seite: VBoxContainer
var _rolle: ScrollContainer
var _zurueck: Button
var _knoepfe := {}            # Eintrag -> Knopf links
var _da := {}                 # Material-ID -> true: kann man in dieser Welt bekommen
var _sig := ""


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_theme_stylebox_override("panel", Style.panel(0.96))
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	visible = false
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 2)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	m.add_child(v)
	var head := HBoxContainer.new()
	var title := Style.titel(_label("Lexikon", 20), 30)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_zurueck = _knopf("Zurück", zurueck)
	head.add_child(_zurueck)
	head.add_child(_knopf("Schließen (K)", toggle))
	v.add_child(head)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	v.add_child(cols)
	var links := VBoxContainer.new()
	cols.add_child(links)
	_suche = LineEdit.new()
	_suche.placeholder_text = "Suchen"
	_suche.focus_mode = Control.FOCUS_CLICK
	_suche.clear_button_enabled = true
	_suche.text_changed.connect(func(_t): _filtere())
	_suche.text_submitted.connect(func(_t):
		_suche.release_focus()
		for e in _knoepfe:
			if _knoepfe[e].visible:
				zeige(e)
				break)
	_suche.gui_input.connect(func(ev):
		if ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_ESCAPE:
			_suche.release_focus()
			_suche.accept_event())
	links.add_child(_suche)
	var sc := _scroll(links, Vector2(7 * 50 + 12, 440))
	_liste = VBoxContainer.new()
	sc.add_child(_liste)
	cols.add_child(VSeparator.new())
	_rolle = _scroll(cols, Vector2(BREIT + 14, 440))
	_seite = VBoxContainer.new()
	_seite.custom_minimum_size.x = BREIT
	_seite.add_theme_constant_override("separation", 6)
	_rolle.add_child(_seite)


func _scroll(parent: Control, gross: Vector2) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = gross
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(sc)
	return sc


func _label(text: String, px: int = 14, farbe: Color = Style.TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", farbe)
	return l


func _knopf(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


# ---------------------------------------------------------------- Öffnen und Blättern

func toggle() -> void:
	var on := not visible
	hud.close_windows()
	visible = on
	_suche.release_focus()
	if on:
		_suche.text = ""
		_baue_liste()
		_baue_seite()


## Seite eines Eintrags öffnen, auch von anderen Fenstern aus
func oeffne(e: String) -> void:
	if not visible:
		toggle()
	zeige(e)


func zeige(e: String) -> void:
	if e == eintrag or not _gibt(e):
		return
	if eintrag != "":
		_verlauf.append(eintrag)
	eintrag = e
	_baue_seite()


func zurueck() -> void:
	if not _verlauf.is_empty():
		eintrag = _verlauf.pop_back()
		_baue_seite()


func first() -> Control:
	return _knoepfe.get(eintrag)


func _input(ev: InputEvent) -> void:
	if not game.initialized or hud.is_paused() or not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	var k := ev as InputEventKey
	if k.ctrl_pressed or k.alt_pressed or k.meta_pressed or get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if ev.is_action("lexikon"):
		# über einem Eintrag im Inventar gleich dessen Seite öffnen
		var e: String = hud.inventory._hover if hud.inventory.visible else ""
		if e.begins_with("mat:"):
			oeffne("m:" + e.substr(4))
		elif Defs.machines.has(e):
			oeffne("k:" + e)
		else:
			toggle()
	elif visible and k.physical_keycode == KEY_ESCAPE:
		toggle()
	elif visible and k.physical_keycode == KEY_BACKSPACE:
		zurueck()
	else:
		return
	get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- Was es in dieser Welt gibt

func _gibt(e: String) -> bool:
	return _da.has(Defs.mid(e.substr(2))) if e.begins_with("m:") else Defs.machines.has(e.substr(2))


## Fundorte eines Materials nach den Regeln dieser Welt
func _fundorte(key: String) -> Array:
	var out: Array = []
	for f in Defs.fundorte.get(key, []):
		if f is Dictionary:
			if int(f.get("ab", 0)) <= game.evo.regeln and int(f.get("bis", 99)) >= game.evo.regeln:
				out.append(str(f.text))
		else:
			out.append(str(f))
	return out


## Alle Materialien, an die man herankommt: gefunden, aus Truhen, von Gegnern, dann alles, was sich daraus machen lässt
func _sammle() -> void:
	_da = _erreichbar(game.build_list())


## Materialien, an die man mit den freigeschalteten Maschinen schon herankommt (gesperrte fehlen)
func freie_materialien() -> Dictionary:
	var da := _erreichbar(game.build_list().filter(func(t): return game.unlocked.has(t)))
	for id in Defs.item_ids():
		if int(game.my_inv.get(id, 0)) > 0:
			da[id] = true
	return da


func _erreichbar(bau: Array) -> Dictionary:
	var da := {}
	for id in Defs.materials.size():
		if not _fundorte(Defs.mat_key(id)).is_empty():
			da[id] = true
	for c in Defs.chests:
		for k in c.get("loot", {}):
			_merke(da, k)
	for q in Defs.mobs.values():
		if int(q.get("regeln", 0)) > game.evo.regeln:
			continue
		for k in q.get("drop", {}):
			_merke(da, k)
	for t in bau:
		for teil in ["sieve", "side"]:
			for aus in Defs.machines[t].get(teil, {}).values():
				for k in aus:
					_merke(da, k)
	var mehr := true
	while mehr:
		mehr = false
		for r in Defs.recipes:
			if not r.machine in bau or not r.in.keys().all(func(i): return da.has(i)):
				continue
			for k in r.out:
				if not da.has(k):
					da[k] = true
					mehr = true
	return da


func _merke(da: Dictionary, key: String) -> void:
	if Defs.mid(key) > 0:
		da[Defs.mid(key)] = true


## Rezepte, die es in dieser Welt gibt
func _rezepte() -> Array:
	var bau: Array = game.build_list()
	return Defs.recipes.filter(func(r): return r.machine in bau and r.in.keys().all(func(i): return _da.has(i)))


# ---------------------------------------------------------------- Liste links

func _baue_liste() -> void:
	var sig := "%s|%s" % [game.evo.regeln, Defs.mod_signature]
	if sig == _sig:
		_filtere()
		return
	_sig = sig
	_sammle()
	_knoepfe.clear()
	for c in _liste.get_children():
		_liste.remove_child(c)
		c.queue_free()
	var mats := _da.keys()
	mats.sort()
	_abschnitt("Material", mats.map(func(id): return "m:" + Defs.mat_key(id)))
	_abschnitt("Maschinen und Haus", game.build_list().map(func(k): return "k:" + str(k)))
	if eintrag == "" or not _knoepfe.has(eintrag):
		eintrag = _knoepfe.keys()[0]
	_verlauf.clear()
	_filtere()


func _abschnitt(text: String, eintraege: Array) -> void:
	var l := _label(text, 16, Style.GOLD)
	_liste.add_child(l)
	var g := GridContainer.new()
	g.columns = 7
	g.add_theme_constant_override("h_separation", 4)
	g.add_theme_constant_override("v_separation", 4)
	g.set_meta("titel", l)
	_liste.add_child(g)
	for e in eintraege:
		var b: Button = hud._hot_button("", Icons.any(e), _name(e), false, func():
			zeige(e)
			_markiere())
		g.add_child(b)
		_knoepfe[e] = b


func _filtere() -> void:
	var such := _suche.text.strip_edges().to_lower()
	for e in _knoepfe:
		_knoepfe[e].visible = such == "" or _name(e).to_lower().contains(such)
	for g in _liste.get_children():
		if g is GridContainer:
			g.visible = g.get_children().any(func(b): return b.visible)
			g.get_meta("titel").visible = g.visible


func _markiere() -> void:
	for e in _knoepfe:
		_knoepfe[e].set_pressed_no_signal(e == eintrag)
	_zurueck.disabled = _verlauf.is_empty()


func _name(e: String) -> String:
	return Defs.mat_name(Defs.mid(e.substr(2))) if e.begins_with("m:") else str(Defs.machines[e.substr(2)].name)


# ---------------------------------------------------------------- Seite rechts

func _baue_seite() -> void:
	for c in _seite.get_children():
		_seite.remove_child(c)
		c.queue_free()
	_rolle.scroll_vertical = 0
	_markiere()
	var kopf := HBoxContainer.new()
	kopf.add_theme_constant_override("separation", 12)
	kopf.add_child(_bild(Icons.any(eintrag), 52))
	var l := _label(_name(eintrag), 22)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	kopf.add_child(l)
	_seite.add_child(kopf)
	if eintrag.begins_with("m:"):
		_material(Defs.mid(eintrag.substr(2)))
	else:
		_maschine(eintrag.substr(2))


func _material(id: int) -> void:
	var key := Defs.mat_key(id)
	if Defs.food.has(id):
		_text("Essbar (H): heilt %d Leben." % Defs.food[id])

	_titel("So kommst du dran")
	var start := _seite.get_child_count()
	var orte := _fundorte(key)
	for o in orte:
		_text(o)
	if not orte.is_empty() and Defs.level[id] > 0 and Defs.hardness[id] > 0:
		for k in game.tool_list():
			if game.hacke_level(k) >= Defs.level[id]:
				var hat: bool = game.hacke_level(game.my_pick) >= Defs.level[id]
				_zeile([Icons.tool(k), "Nötig: %s%s" % [Defs.tools[k].name, " (hast du)" if hat else " oder besser, Werkbank"]])
				break
	_adern(key)
	for r in _rezepte():
		if r.out.has(id):
			_rezept(r)
	for t in game.build_list():
		var d: Dictionary = Defs.machines[t]
		for aus in d.get("sieve", {}):
			if d.sieve[aus].has(key):
				var p := float(d.sieve[aus][key]) * float(game.fx("mal_siebfunde", 1.0)) * 100.0
				_zeile(["m:" + str(aus), "→", "k:" + str(t), "findet es in %s von 100 Teilen" % _zahl(p)])
		for aus in d.get("side", {}):
			if d.side[aus].has(key):
				_zeile(["m:" + str(aus), "→", "k:" + str(t), "gibt es seitlich mit ab"])
	var wo := ["oben", "in mittlerer Tiefe", "ganz tief"]
	for i in Defs.chests.size():
		if Defs.chests[i].get("loot", {}).has(key):
			var n: Array = Defs.chests[i].loot[key]
			_zeile([Icons.sprite("truhe_%d" % mini(i, 2)), "Truhen %s: %d bis %d Stück" % [wo[mini(i, 2)], n[0], n[1]]])
	var gegner: Array = []
	for q in Defs.mobs.values():
		if q.get("drop", {}).has(key) and int(q.get("regeln", 0)) <= game.evo.regeln:
			gegner.append("%s (%d)" % [q.name, int(q.drop[key])])
	if not gegner.is_empty():
		_text("Lassen Gegner fallen: " + ", ".join(gegner))
	if _seite.get_child_count() == start:
		_text("In dieser Welt nicht zu bekommen.")

	start = _seite.get_child_count()
	for r in _rezepte():
		if r.in.has(id):
			_rezept(r)
	for t in game.build_list():
		if Defs.machines[t].get("sieve", {}).has(key):
			var funde: Array = ["m:" + key, "→", "k:" + str(t), "→"]
			for k in Defs.machines[t].sieve[key]:
				funde.append("m:" + str(k))
			_zeile(funde)
	var heizt: Array = game.build_list().filter(func(t): return str(Defs.machines[t].get("fuel", "")) == key)
	if game.evo.regeln >= 4 and key in ["kohle", "ketchup", "treibstoff", "wasser"]:
		heizt.append("kessel")
	if not heizt.is_empty():
		_zeile(["Betreibt:"] + heizt.map(func(t): return "k:" + str(t)))
	var bau: Array = game.build_list().filter(func(t): return Defs.machines[t].get("cost", {}).has(key))
	if not bau.is_empty():
		_zeile(["Baustoff für:"] + bau.map(func(t): return "k:" + str(t)))
	var dinge: Array = []
	for k in game.tool_list():
		if Defs.tools[k].get("cost", {}).has(key) or Defs.tool_cost_boss(k, game.evo.regeln).has(Defs.mid(key)):
			dinge.append(Defs.tools[k].name)
	for k in Defs.weapon_order:
		if Defs.weapons[k].get("cost", {}).has(key):
			dinge.append(Defs.weapons[k].name)
	if not dinge.is_empty():
		_text("An der Werkbank: " + ", ".join(dinge))
	var muni: Array = Defs.weapon_order.filter(func(k): return str(Defs.weapons[k].get("ammo", "")) == key)
	if not muni.is_empty():
		_text("Munition für: " + ", ".join(muni.map(func(k): return Defs.weapons[k].name)))
	for p in [["rampe", game.mana.BAU], ["rakete", game.sterne.BAU]]:
		if p[0] in game.build_list() and p[1].has(key):
			_zeile(["k:" + str(p[0]), "braucht %d Stück für den Start" % int(p[1][key])])
	var forschung: Array = Defs.tech_order.filter(func(k): return Defs.tech[k].get("cost", {}).has(key))
	if not forschung.is_empty():
		_text("Forschung (T): " + ", ".join(forschung.map(func(k): return Defs.tech[k].name)))
	for i in game.stufen():
		var a: Dictionary = game.fabrik.menge(i) if game.fabrik.neu() else game.stufe_daten(i).get("goal", {})
		if a.has(key):
			_zeile([Icons.machine("mutterknolle"), "Mutterpotato, Stufe %d (%s): %d%s" % [i + 1, game.stufe_daten(i).name, int(a[key]), ", geschafft" if i < game.tier else ""]])
	if _seite.get_child_count() > start:
		var t := _titel("Dafür brauchst du es")
		_seite.move_child(t, start)


func _maschine(key: String) -> void:
	var d: Dictionary = Defs.machines[key]
	_text(str(d.get("desc", "")))
	var l: String = game.fabrik.leistung(key)
	if l != "":
		_text(l, GRAU)
	if not game.unlocked.has(key):
		_text(_gesperrt(key), "#ff8a7a")
	_vorlage(key)
	_titel("Baukosten" + (" je %d Zellen" % int(d.get("cost_cells", 1)) if str(d.get("line", "")) != "" else ""))
	_zeile(_mengen(Defs.grundkosten(key)))
	var rez := _rezepte().filter(func(r): return r.machine == key)
	if not rez.is_empty():
		_titel("Rezepte")
		if Defs.mid(str(d.get("fuel", ""))) > 0:
			_zeile(["Heizt mit", "m:" + str(d.fuel)])
		for r in rez:
			_rezept(r)
	if d.has("sieve"):
		_titel("Siebt")
		for aus in d.sieve:
			var z: Array = ["m:" + str(aus), "→"]
			for k in d.sieve[aus]:
				z.append_array(["m:" + str(k), "%s %%" % _zahl(float(d.sieve[aus][k]) * float(game.fx("mal_siebfunde", 1.0)) * 100.0)])
			_zeile(z)


## Beispielanlage aus den Vorlagen (data/vorlagen.json), bewegt, mit Knopf zum Bauen
func _vorlage(key: String) -> void:
	var vk: String = hud.bauplan.vorlage_fuer(key)
	if vk == "":
		return
	var d: Dictionary = Defs.vorlagen[vk]
	_titel("So arbeitet sie: " + str(d.name))
	var bild = preload("res://scripts/vorlagenbild.gd").new(game, Vector2(BREIT, 210))
	_seite.add_child(bild)
	bild.zeige(d)
	var z := HBoxContainer.new()
	z.add_theme_constant_override("separation", 4)
	_seite.add_child(z)
	hud.bauplan.zutaten(z, d)
	_text(str(d.get("text", "")))
	var b := _knopf("Als Bauplan nehmen", func():
		hud.bauplan.nimm_vorlage(vk))
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_seite.add_child(b)


func _gesperrt(key: String) -> String:
	var quest := str(game.quests.gesperrt_von().get(key, ""))
	if quest != "":
		return "Noch gesperrt: frei mit der Quest „%s“." % Defs.quests[quest].name
	for i in game.stufen():
		if key in game.stufe_daten(i).get("unlock", []):
			return "Noch gesperrt: frei ab Stufe %d der Mutterpotato (%s)." % [i + 1, game.stufe_daten(i).name]
	for k in Defs.tech_order:
		if key in Defs.tech[k].get("unlock", []):
			return "Noch gesperrt: erst erforschen (T): %s." % Defs.tech[k].name
	return "Noch gesperrt."


## Nächste tiefe Ader dieses Materials, samt Knopf zur Karte. Adern, die die Karte noch verbirgt, verrät auch das Lexikon nicht.
func _adern(key: String) -> void:
	if not game.fabrik.neu() or game.local == null:
		return
	var von: Vector2 = game.local.position / CELL
	var best: Array = []
	var zu_tief := false
	var da := false
	for a in game.fabrik.adern:
		if str(a[2]) != key:
			continue
		da = true
		if not hud.karte.sichtbar(a[0], a[1]):
			zu_tief = true
		elif best.is_empty() or von.distance_squared_to(Vector2(a[0], a[1])) < von.distance_squared_to(Vector2(best[0], best[1])):
			best = a
	if not da:
		return
	if best.is_empty():
		if zu_tief:
			_text("Tiefe Adern gibt es erst in einer Schicht, für die deine Spitzhacke noch nicht reicht.")
		return
	var dx := int(best[0] - von.x)
	var dy := int(best[1] - von.y)
	_zeile([Icons.machine("bohrer"), "Nächste Ader: %d Zellen %s, %d %s. Ein Bohrer darüber fördert ohne Ende." % [absi(dx), "rechts" if dx >= 0 else "links", absi(dy), "tiefer" if dy >= 0 else "höher"]])
	if not game.evo.arme():
		return               # ohne Arme gibt es noch keine Karte
	var b := _knopf("Auf der Karte zeigen", func(): hud.karte.zeige_adern(key, Vector2(best[0], best[1])))
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_seite.add_child(b)


# ---------------------------------------------------------------- Bausteine

func _zahl(p: float) -> String:
	return String.num(p, 1).trim_suffix(".0").replace(".", ",")


func _titel(text: String) -> Label:
	var l := _label(text, 16, Style.GOLD)
	_seite.add_child(l)
	return l


func _text(text: String, farbe: String = "#f4ecd8") -> void:
	var l := _label(text, 14, Color(farbe))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = BREIT
	_seite.add_child(l)


func _bild(tex: Texture2D, px: int) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.custom_minimum_size = Vector2(px, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return t


func _mengen(c: Dictionary) -> Array:
	var out: Array = []
	for id in c:
		out.append_array(["%d" % int(c[id]), "m:" + Defs.mat_key(id)])
	return out if not out.is_empty() else ["kostenlos"]


func _rezept(r: Dictionary) -> void:
	_zeile(_mengen(r.in) + ["→", "k:" + str(r.machine), "→"] + _mengen(r.out))


## Eine Zeile aus Texten, Bildern und anklickbaren Einträgen ("m:…", "k:…")
func _zeile(teile: Array) -> void:
	var f := HFlowContainer.new()
	f.custom_minimum_size.x = BREIT
	f.add_theme_constant_override("h_separation", 6)
	f.add_theme_constant_override("v_separation", 4)
	var nur := teile.filter(func(t): return t is String and _ist_eintrag(t)).size()
	for t in teile:
		if t is Texture2D:
			f.add_child(_bild(t, 30))
		elif _ist_eintrag(t):
			var ziel: String = t
			var b := _knopf(_name(ziel) if nur <= 5 else "", func(): zeige(ziel))
			b.icon = Icons.any(ziel)
			b.add_theme_constant_override("icon_max_width", 24)
			b.add_theme_font_size_override("font_size", 13)
			b.custom_minimum_size = Vector2(0 if nur <= 5 else 40, 34)
			b.tooltip_text = _name(ziel)
			if ziel == eintrag:          # hier ist man schon: hervorgehoben, aber nicht ausgegraut
				b.add_theme_stylebox_override("normal", Style.box(Color(Style.STONE, 0.4), Style.GOLD, 1, 14, 7))
			f.add_child(b)
		else:
			var l := _label(t)
			l.custom_minimum_size.y = 34
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			f.add_child(l)
	_seite.add_child(f)


func _ist_eintrag(t: String) -> bool:
	return t.begins_with("m:") and Defs.mid(t.substr(2)) > 0 or t.begins_with("k:") and Defs.machines.has(t.substr(2))
