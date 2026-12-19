extends CanvasLayer
## HUD: Status, Ziele der Mutterknolle, Bauleiste, Maschinen-Einstellungen, Pausenmenü.

const Style := preload("res://scripts/style.gd")
const InventoryScript := preload("res://scripts/inventory.gd")
const TechScript := preload("res://scripts/techtree.gd")
const AnsichtScript := preload("res://scripts/fabrikansicht.gd")
const KarteScript := preload("res://scripts/karte.gd")
const EntwicklerScript := preload("res://scripts/entwickler.gd")
const QuestbuchScript := preload("res://scripts/questbuch.gd")
const HeldfensterScript := preload("res://scripts/heldfenster.gd")
const LagerScript := preload("res://scripts/lagerfenster.gd")
const BauplanScript := preload("res://scripts/bauplan.gd")
const LexikonScript := preload("res://scripts/lexikon.gd")
const TippsScript := preload("res://scripts/tipps.gd")
const WegzeichenScript := preload("res://scripts/wegzeichen.gd")

var game: Node2D
var config_id := 0

var _inv_label: RichTextLabel
var _goal_label: RichTextLabel
var _goal_panel: PanelContainer
var techtree: PanelContainer    # Forschung (T)
var karte: PanelContainer       # Karte (M)
var bauplan: PanelContainer     # Baupläne (N)
var entwickler: PanelContainer  # Ären-Sprung (F9)
var questbuch: PanelContainer   # Quests (J)
var heldfenster: PanelContainer # Fähigkeiten, Stufe, Mana (C)
var lager: PanelContainer       # Inhalt einer Lagertruhe (E)
var lexikon: PanelContainer     # Lexikon (K)
var wegzeichen: Control         # Wegpunkte, Todesort, Pfeil am Rand
var _reiter: PanelContainer     # Buch: Reiter über den großen Fenstern
var _reiter_knoepfe: Array = []
var inventory: PanelContainer   # Inventarfenster + Belegung der Leiste
var _toast: Label
var _maus_info: PanelContainer   # Material unter der Maus
var _maus_bild: TextureRect
var _maus_text: Label
var _toast_t := 0.0
var _help: Label
var _cfg_panel: PanelContainer
var _cfg_box: VBoxContainer
var _cfg_live: RichTextLabel
var _pause: PanelContainer
var _pause_info: Label
var _invite_box: VBoxContainer
var _plist: Label
var _clock: Label
var _hp_bar: ProgressBar
var _mana_bar: ProgressBar      # Mana (erst nach dem ersten Boss)
var _mana_label: Label
var _xp_bar: ProgressBar        # Erfahrung bis zur nächsten Stufe
var _stufe_label: Label
var _buff_label: Label          # laufende Tränke und Zauber
var _portrait: TextureRect
var _perk_label: Label
var _figur_shown := ""
var _figur_box: Control
var _hp_label: Label
var _craft_panel: PanelContainer
var _craft_box: VBoxContainer
var _craft_sig := ""
var _build_panel: PanelContainer
var _build_box: VBoxContainer
var _build_label: Label
var _build_sig := ""
var _refresh := 0.0
var _help_t := 0.0
var _bau_panel: PanelContainer
var _bau_label: RichTextLabel
var fabrikansicht: Control
var _arm_panels: Array = []   # erst ab Wurzelarmen sichtbar
var _evo_bar: ProgressBar
var schlank := false           # Bauraster an (L): fast kein HUD, kleine Leiste
var _inv_panel: PanelContainer
var _hb_panel: PanelContainer
var _hp_row: HBoxContainer
var _hp_bild: PanelContainer


const HELP_KEYS := "A/D laufen · Leertaste springen · Linksklick graben oder bauen · E benutzen, halten sammelt auf\nRechtsklick: Wurzel schießen · W/S hoch und runter · G Material ausschütten\n1–9 Leiste · 0 Spitzhacke · F Waffe · H essen · R drehen · X abreißen und kopieren · Strg+Z rückgängig\nTab öffnet das Buch: Bauen, Quests, Karte und mehr · Esc Pause · F1 Hilfe\n(Alle weiteren Tasten: Hauptmenü, Optionen)"
const HELP_PAD := "Linker Stick laufen, an Wurzeln hoch/runter · A springen, loslassen · rechter Stick zielen\nRT abbauen, bauen, angreifen, ausschütten · LT Wurzel schießen (bis zu 3)\nLB/RB Leiste und Reiter durchblättern · Y Baumenü: LB/RB Platz wählen, A belegen, X leeren\nX halten: Loses aufsammeln · X benutzen: Truhe, Werkbank, Bett, Maschine einstellen (beim Bearbeiten: nächster Modus) · B Spitzhacke, gehalten: rollen\nSteuerkreuz: links drehen (ohne Werkzeug: Durchsatz), rechts essen, hoch/runter zoomen · L3 rückgängig · R3 Maschine nachbauen\nAnsicht-Taste: Buch öffnen und blättern · Menü-Taste Pause"


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = Style.theme()
	root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # gerenderte Icons sauber verkleinern
	add_child(root)
	wegzeichen = WegzeichenScript.new()
	wegzeichen.game = game
	root.add_child(wegzeichen)

	# Füllstand und aktuelles Werkzeug oben links
	var inv_panel := _panel(Vector2(10, 10))
	_inv_label = _rich(Vector2(230, 10))
	inv_panel.add_child(_inv_label)
	root.add_child(inv_panel)
	_arm_panels.append(inv_panel)
	_inv_panel = inv_panel

	# Ziel oben rechts
	_goal_panel = _panel(Vector2(0, 10))
	var goal_panel := _goal_panel
	goal_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	goal_panel.offset_left = -10
	goal_panel.offset_right = -10
	goal_panel.offset_top = 10
	goal_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_goal_label = _rich(Vector2(300, 10))
	var goal_box := VBoxContainer.new()
	goal_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	goal_panel.add_child(goal_box)
	goal_box.add_child(_goal_label)
	_evo_bar = ProgressBar.new()
	_evo_bar.show_percentage = false
	_evo_bar.custom_minimum_size = Vector2(0, 20)
	_evo_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Style.balken(_evo_bar, Color("#8fd14a"))
	_evo_bar.visible = false
	goal_box.add_child(_evo_bar)
	root.add_child(goal_panel)

	# Frei belegbare Leiste unten (Inhalt: inventory.gd)
	var hb_panel := PanelContainer.new()
	hb_panel.add_theme_stylebox_override("panel", _style(0.55))
	hb_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hb_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hb_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hb_panel.position.y = -10
	var hb_box := VBoxContainer.new()
	hb_panel.add_child(hb_box)
	var bar_hint := Label.new()
	bar_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar_hint.add_theme_font_size_override("font_size", 12)
	bar_hint.visible = false
	hb_box.add_child(bar_hint)
	var bar_reiter := HBoxContainer.new()
	bar_reiter.alignment = BoxContainer.ALIGNMENT_CENTER
	bar_reiter.add_theme_constant_override("separation", 3)
	hb_box.add_child(bar_reiter)
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 4)
	hb_box.add_child(bar)
	root.add_child(hb_panel)
	_arm_panels.append(hb_panel)
	_hb_panel = hb_panel

	_bau_panel = PanelContainer.new()
	_bau_panel.add_theme_stylebox_override("panel", _style(0.85))
	_bau_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_bau_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bau_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bau_panel.position.y = -130
	_bau_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bau_panel.visible = false
	_bau_label = _rich(Vector2(440, 10))
	_bau_panel.add_child(_bau_label)
	root.add_child(_bau_panel)

	# Abriss / Kopieren / Einfügen: kleines Menü über der Bauleiste
	_build_panel = PanelContainer.new()
	_build_panel.add_theme_stylebox_override("panel", Style.kasten("leiste"))
	_build_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_build_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_build_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_build_panel.position.y = -130
	_build_panel.visible = false
	_build_box = VBoxContainer.new()
	_build_panel.add_child(_build_box)
	root.add_child(_build_panel)

	# Uhr + Leben oben Mitte
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top.position.y = 8
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	_clock = Label.new()
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock.add_theme_font_override("font", Style.schrift(2))
	_clock.add_theme_font_size_override("font_size", 18)
	_clock.add_theme_color_override("font_outline_color", Color.BLACK)
	_clock.add_theme_constant_override("outline_size", 5)
	top.add_child(_clock)
	var hp_box := Control.new()
	hp_box.custom_minimum_size = Vector2(250, 24)
	hp_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_bar = ProgressBar.new()
	_hp_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_bar.max_value = 100
	_hp_bar.show_percentage = false
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Style.balken(_hp_bar, Color("#f0503c"))
	hp_box.add_child(_hp_bar)
	_hp_label = Label.new()
	_hp_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hp_label.add_theme_font_size_override("font_size", 13)
	_hp_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_hp_label.add_theme_constant_override("outline_size", 3)
	hp_box.add_child(_hp_label)
	# Bild der eigenen Figur neben dem Lebensbalken, Perk darunter
	var hp_row := HBoxContainer.new()
	hp_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(40, 40)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var med := PanelContainer.new()
	med.add_theme_stylebox_override("panel", Style.kasten("platz_normal"))
	med.mouse_filter = Control.MOUSE_FILTER_IGNORE
	med.add_child(_portrait)
	_hp_row = hp_row
	_hp_bild = med
	hp_row.add_child(med)
	# darunter Mana und Erfahrung, links daneben die Stufe
	var balken := VBoxContainer.new()
	balken.add_theme_constant_override("separation", 2)
	balken.mouse_filter = Control.MOUSE_FILTER_IGNORE
	balken.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	balken.add_child(hp_box)
	var mana_box := Control.new()
	mana_box.custom_minimum_size = Vector2(250, 14)
	mana_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mana_bar = ProgressBar.new()
	_mana_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mana_bar.show_percentage = false
	_mana_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Style.balken(_mana_bar, Color("#4f9cff"))
	mana_box.add_child(_mana_bar)
	_mana_label = Label.new()
	_mana_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mana_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mana_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mana_label.add_theme_font_size_override("font_size", 10)
	_mana_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_mana_label.add_theme_constant_override("outline_size", 3)
	mana_box.add_child(_mana_label)
	balken.add_child(mana_box)
	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size = Vector2(250, 6)
	_xp_bar.show_percentage = false
	_xp_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	Style.balken(_xp_bar, Color("#ffd75a"))
	balken.add_child(_xp_bar)
	hp_row.add_child(balken)
	_stufe_label = Label.new()
	_stufe_label.custom_minimum_size = Vector2(40, 0)
	_stufe_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stufe_label.add_theme_font_override("font", Style.schrift(2))
	_stufe_label.add_theme_font_size_override("font_size", 20)
	_stufe_label.add_theme_color_override("font_color", Color("#ffd75a"))
	_stufe_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_stufe_label.add_theme_constant_override("outline_size", 5)
	_stufe_label.mouse_filter = Control.MOUSE_FILTER_PASS
	hp_row.add_child(_stufe_label)
	top.add_child(hp_row)
	_perk_label = Label.new()
	_perk_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_perk_label.add_theme_font_size_override("font_size", 13)
	_perk_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_perk_label.add_theme_constant_override("outline_size", 4)
	_perk_label.mouse_filter = Control.MOUSE_FILTER_PASS
	top.add_child(_perk_label)
	_buff_label = Label.new()
	_buff_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_buff_label.add_theme_font_size_override("font_size", 12)
	_buff_label.add_theme_color_override("font_color", Color("#9fe0ff"))
	_buff_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_buff_label.add_theme_constant_override("outline_size", 4)
	_buff_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_buff_label)
	root.add_child(top)

	# Werkbank (Rechtsklick auf die Station)
	_craft_panel = PanelContainer.new()
	_craft_panel.add_theme_stylebox_override("panel", Style.kasten("fenster"))
	_craft_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_craft_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_craft_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_craft_panel.custom_minimum_size = Vector2(620, 0)
	_craft_panel.visible = false
	var cm := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		cm.add_theme_constant_override("margin_" + side, 10)
	_craft_box = VBoxContainer.new()
	_craft_box.add_theme_constant_override("separation", 6)
	cm.add_child(_craft_box)
	_craft_panel.add_child(cm)
	root.add_child(_craft_panel)

	# Inventar (Tab)
	inventory = InventoryScript.new()
	inventory.game = game
	inventory.hud = self
	inventory.bar = bar
	inventory.reiter = bar_reiter
	inventory.bar_hint = bar_hint
	root.add_child(inventory)
	techtree = TechScript.new()
	techtree.game = game
	techtree.hud = self
	root.add_child(techtree)

	karte = KarteScript.new()
	karte.game = game
	karte.hud = self
	root.add_child(karte)
	bauplan = BauplanScript.new()
	bauplan.game = game
	bauplan.hud = self
	root.add_child(bauplan)
	questbuch = QuestbuchScript.new()
	questbuch.game = game
	questbuch.hud = self
	root.add_child(questbuch)
	heldfenster = HeldfensterScript.new()
	heldfenster.game = game
	heldfenster.hud = self
	root.add_child(heldfenster)
	entwickler = EntwicklerScript.new()
	entwickler.game = game
	entwickler.hud = self
	root.add_child(entwickler)
	lager = LagerScript.new()
	lager.game = game
	lager.hud = self
	root.add_child(lager)
	lexikon = LexikonScript.new()
	lexikon.game = game
	lexikon.hud = self
	root.add_child(lexikon)
	_baue_reiter(root)

	fabrikansicht = AnsichtScript.new()
	fabrikansicht.game = game
	fabrikansicht.visible = false
	root.add_child(fabrikansicht)
	root.move_child(fabrikansicht, 0)

	var klartext := preload("res://scripts/klartext.gd").new()
	klartext.game = game
	root.add_child(klartext)
	root.move_child(klartext, 0)

	# Hinweis über der Figur
	var tipps := TippsScript.new()
	tipps.game = game
	tipps.hud = self
	tipps.add_theme_stylebox_override("panel", _style(0.8))
	root.add_child(tipps)

	# Material unter der Maus
	_maus_info = PanelContainer.new()
	_maus_info.add_theme_stylebox_override("panel", _style(0.85))
	_maus_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_maus_info.visible = false
	var mh := HBoxContainer.new()
	mh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_maus_info.add_child(mh)
	_maus_bild = TextureRect.new()
	_maus_bild.custom_minimum_size = Vector2(24, 24)
	_maus_bild.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_maus_bild.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mh.add_child(_maus_bild)
	_maus_text = Label.new()
	_maus_text.add_theme_font_size_override("font_size", 15)
	mh.add_child(_maus_text)
	root.add_child(_maus_info)

	# Meldungen
	_toast = Label.new()
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.position.y = 108
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 20)
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 6)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_theme_stylebox_override("normal", _style(0.8))
	root.add_child(_toast)

	# Hilfe
	_help = Label.new()
	_help.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_help.position = Vector2(12, -160)
	_help.add_theme_font_size_override("font_size", 13)
	_help.add_theme_color_override("font_outline_color", Color.BLACK)
	_help.add_theme_constant_override("outline_size", 4)
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help.text = HELP_KEYS
	_help.visible = false      # F1; neue Spieler führen die Hinweise über der Figur (tipps.gd)
	root.add_child(_help)

	# Spielerliste
	_plist = Label.new()
	_plist.set_anchors_preset(Control.PRESET_CENTER)
	_plist.add_theme_font_size_override("font_size", 16)
	_plist.add_theme_color_override("font_outline_color", Color.BLACK)
	_plist.add_theme_constant_override("outline_size", 5)
	_plist.visible = false
	root.add_child(_plist)

	# Maschinen-Einstellungen rechts
	_cfg_panel = PanelContainer.new()
	_cfg_panel.add_theme_stylebox_override("panel", Style.kasten("fenster"))
	_cfg_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_cfg_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_cfg_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_cfg_panel.position.x = -20
	_cfg_panel.custom_minimum_size = Vector2(330, 0)
	_cfg_panel.visible = false
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 10)
	_cfg_box = VBoxContainer.new()
	m.add_child(_cfg_box)
	_cfg_panel.add_child(m)
	root.add_child(_cfg_panel)

	# Pausenmenü
	_pause = PanelContainer.new()
	_pause.add_theme_stylebox_override("panel", _style(0.92))
	_pause.set_anchors_preset(Control.PRESET_CENTER)
	_pause.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pause.grow_vertical = Control.GROW_DIRECTION_BOTH
	_pause.visible = false
	var pm := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pm.add_theme_constant_override("margin_" + side, 18)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	pv.custom_minimum_size = Vector2(380, 0)
	var pt := Label.new()
	pt.text = "Pause"
	Style.titel(pt, 36)
	pv.add_child(pt)
	_pause_info = Label.new()
	_pause_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pv.add_child(_pause_info)
	pv.add_child(_button("Weiterspielen", func(): _pause.visible = false))
	pv.add_child(_button("Figur wechseln", _toggle_figur))
	_figur_box = VBoxContainer.new()
	_figur_box.visible = false
	pv.add_child(_figur_box)
	var b_save := _button("Speichern (F5)", func(): game.save_game())
	b_save.name = "save"
	pv.add_child(b_save)
	_invite_box = VBoxContainer.new()
	_invite_box.visible = false
	pv.add_child(_invite_box)
	var gm := CheckBox.new()
	gm.name = "gemuetlich"
	gm.text = "Gemütlich: nachts keine Tomaten, halbe Mengen"
	gm.focus_mode = Control.FOCUS_NONE
	gm.toggled.connect(func(an): game.setze_gemuetlich(an))
	pv.add_child(gm)
	pv.add_child(_button("Zum Hauptmenü", func(): game.quit_to_menu()))
	pm.add_child(pv)
	_pause.add_child(pm)
	root.add_child(_pause)
	# Funken um offene Fenster und die Leiste; liegt über allem, fängt aber nichts ab
	_funken = preload("res://scripts/funken.gd").new()
	_funken.ziele = _funken_ziele.bind(hb_panel)
	root.add_child(_funken)
	Style.beseele(root)
	Net.invited.connect(_on_invited)
	Defs.pad.host = self


var _funken: Control
var _look_da := false        # ab jetzt wird ein neues Zeitalter gefeiert


func _funken_ziele(leiste: Control) -> Array:
	var w := pad_window()
	if w != null:
		return [w.get_global_rect()]
	return [leiste.get_global_rect()] if leiste.visible and Style.look >= 2 else []


## Die Oberfläche gehört zum Zeitalter der Mutterpotato (siehe style.gd)
func _pruefe_zeitalter() -> void:
	var l := Style.look_fuer(game.tier, game.evo.regeln)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--look="):
			l = int(a.substr(7))
		if a.begins_with("--look-auf=") and Engine.get_process_frames() > 100:
			l = int(a.substr(11))       # Test: Verwandlung in ein neues Zeitalter
	if _look_da and l == _look_ziel:
		return
	var auf := _look_da and l > _look_ziel
	_look_ziel = l
	_look_da = true
	load("res://scripts/welten.gd").merke(l)
	if auf:
		var v := preload("res://scripts/verwandlung.gd").new()
		v.neu = l
		get_child(0).add_child(v)
	elif l != Style.look:
		Style.setze(l)


var _look_ziel := 0
var _war_offen := false


func _on_invited(from_name: String, _lobby: int) -> void:
	toast("%s lädt dich ein – annehmen im Hauptmenü oder im Steam-Chat." % from_name, 8.0)


func _style(alpha: float) -> StyleBox:
	return Style.panel(alpha)


func _panel(pos: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(0.6))
	p.position = pos
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _rich(minsize: Vector2) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.custom_minimum_size = minsize
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_size_override("normal_font_size", 14)
	r.add_theme_font_size_override("bold_font_size", 15)
	return r


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	return b


func toast(msg: String, dur: float = 4.0) -> void:
	if _toast == null:
		await ready
	_toast.text = msg
	_toast.reset_size()          # nach einer längeren Meldung wieder schrumpfen
	_toast_t = dur


## Meldung, die wartet, bis die laufende gelesen ist
func toast_danach(msg: String) -> void:
	_wartend.append(msg)


var _wartend: Array = []


func is_paused() -> bool:
	return _pause.visible


# ---------------------------------------------------------------- Gamepad (siehe pad.gd)

var _pad_shown := false


func pad_window() -> Control:
	for w in [_pause, entwickler, _craft_panel, techtree, karte, bauplan, questbuch, heldfenster, lexikon, lager, inventory, _cfg_panel]:
		if w != null and w.visible:
			return w
	return null


func pad_back() -> void:
	match pad_window():
		_pause:
			_pause.visible = false
		entwickler:
			entwickler.toggle()
		_craft_panel:
			toggle_craft()
		techtree:
			techtree.toggle()
		karte:
			karte.toggle()
		bauplan:
			bauplan.toggle()
		questbuch:
			questbuch.toggle()
		heldfenster:
			heldfenster.toggle()
		lexikon:
			lexikon.toggle()
		lager:
			lager.zu()
		inventory:
			inventory.toggle()
		_cfg_panel:
			close_config()


func pad_button(b: int) -> bool:
	var w := pad_window()
	if b == JOY_BUTTON_START:
		if w == _pause:
			_pause.visible = false
		else:
			close_windows()
			toggle_pause()
		return true
	if w == inventory:
		match b:
			JOY_BUTTON_LEFT_SHOULDER:
				inventory.move_sel(-1)
			JOY_BUTTON_RIGHT_SHOULDER:
				inventory.move_sel(1)
			JOY_BUTTON_X:
				inventory.clear_slot(inventory.sel)
			JOY_BUTTON_Y:
				inventory.toggle()
			JOY_BUTTON_BACK:
				blaettern(1)
	elif w in [techtree, karte, bauplan, questbuch, heldfenster, lexikon] and b in [JOY_BUTTON_BACK, JOY_BUTTON_RIGHT_SHOULDER]:
		blaettern(1)
	elif w in [techtree, karte, bauplan, questbuch, heldfenster, lexikon] and b == JOY_BUTTON_LEFT_SHOULDER:
		blaettern(-1)
	elif w != _pause and b == JOY_BUTTON_Y:
		inventory.toggle()
	return true


func pad_accept(c: Control) -> bool:
	return inventory.visible and not _pause.visible and inventory.pad_accept(c)


func pad_first() -> Control:
	if _pause.visible:
		return null
	if techtree.visible:
		return techtree.first()
	if bauplan.visible:
		return bauplan.first()
	if lager.visible:
		return lager.first()
	if lexikon.visible:
		return lexikon.first()
	return inventory.first() if inventory.visible else null


# ---------------------------------------------------------------- Das Buch: ein Satz Reiter über allen großen Fenstern

## [Name, Aktion der Abkürzung, Fenster, umschalten, schon gebraucht?]
func _seiten() -> Array:
	var h: Dictionary = game.held.mein
	return [["Bauen", "inventar", inventory, inventory.toggle, true], ["Quests", "quests", questbuch, questbuch.toggle, game.quests.neu()],
		["Karte", "karte", karte, karte.toggle, true],
		["Forschung", "forschung", techtree, techtree.toggle, game.tier >= 1 or game.tech_active != ""],
		["Fähigkeiten", "faehigkeiten", heldfenster, heldfenster.toggle, int(h.get("punkte", 0)) > 0 or not h.get("raenge", {}).is_empty()],
		["Baupläne", "bauplaene", bauplan, bauplan.toggle, game.tier >= 2], ["Lexikon", "lexikon", lexikon, lexikon.toggle, true]]


func buch_offen() -> bool:
	return _seiten().any(func(s): return s[2].visible)


func _baue_reiter(root: Control) -> void:
	_reiter = PanelContainer.new()
	_reiter.add_theme_stylebox_override("panel", Style.kasten("leiste"))
	_reiter.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_reiter.offset_top = 4
	_reiter.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_reiter.visible = false
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	_reiter.add_child(hb)
	for s in _seiten():
		var b := Button.new()
		b.text = s[0]
		b.tooltip_text = "Abkürzung: %s" % Defs.taste_text(s[1])
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func():
			if not s[2].visible:
				s[3].call()
			_update_reiter())
		hb.add_child(b)
		_reiter_knoepfe.append(b)
	root.add_child(_reiter)


func _update_reiter() -> void:
	var offen := false
	var seiten := _seiten()
	for i in seiten.size():
		_reiter_knoepfe[i].set_pressed_no_signal(seiten[i][2].visible)
		offen = offen or seiten[i][2].visible
		_seite_da[i] = _seite_da.get(i, false) or seiten[i][4]
		_reiter_knoepfe[i].visible = _seite_da[i] or seiten[i][2].visible
	_reiter.visible = offen


var _seite_da := {}          # Seiten bleiben im Buch, wenn sie einmal da waren


func blaettern(d: int) -> void:
	var seiten := _seiten()
	for i in seiten.size():
		if seiten[i][2].visible:
			var n := posmod(i + d, seiten.size())
			while not _reiter_knoepfe[n].visible:
				n = posmod(n + d, seiten.size())
			seiten[n][3].call()
			return


## Figur wechseln (Pausenmenü): nur, wenn kein Gegner in der Nähe ist
func _toggle_figur() -> void:
	for c in _figur_box.get_children():
		c.queue_free()
	if _figur_box.visible:
		_figur_box.visible = false
		return
	_figur_box.visible = true
	if game.local:
		for m in game.mobs.list:
			if Vector2(m.x, m.y).distance_to(game.local.position / 2.0) < 70.0:
				var l := Label.new()
				l.text = "Nicht mitten im Kampf: Erst die Gegner in der Nähe loswerden."
				l.add_theme_color_override("font_color", Color("#ffb36b"))
				_figur_box.add_child(l)
				return
	var w = preload("res://scripts/figurwahl.gd").new(game.local.figur if game.local else "")
	w.gewaehlt.connect(func(key: String):
		game.change_figur(key)
		toast("Du spielst jetzt %s." % Defs.charaktere[key].get("name", key)))
	_figur_box.add_child(w)


func toggle_pause() -> void:
	if not _pause.visible:
		await game.vorschau()
	_pause.visible = not _pause.visible
	if _figur_box.visible:
		_toggle_figur()
	if _pause.visible:
		_build_invites()
	var sv := _pause.find_child("save", true, false)
	if sv:
		sv.visible = game.is_host
	var gm := _pause.find_child("gemuetlich", true, false) as CheckBox
	if gm:
		gm.visible = game.is_host
		gm.set_pressed_no_signal(game.evo.gemuetlich)


## Hinweise passend zum Eingabegerät; beim ersten Griff zum Gamepad kurz die Belegung zeigen
func _update_hints() -> void:
	var text := HELP_PAD if Defs.pad.active else HELP_KEYS
	if _help.text != text:
		_help.text = text
	if Defs.pad.active and not _pad_shown:
		_pad_shown = true
		if pad_window() == null:
			_help.visible = true
			_help_t = 30.0


func blocks_mouse() -> bool:
	if Defs.pad.active and Defs.pad.stick_aim:
		return pad_window() != null
	if _pause.visible or inventory.visible or techtree.visible or karte.visible or bauplan.visible or questbuch.visible or entwickler.visible or lexikon.visible or lager.visible:
		return true
	if _reiter.visible and _reiter.get_global_rect().has_point(get_viewport().get_mouse_position()):
		return true
	if _craft_panel.visible and _craft_panel.get_global_rect().has_point(get_viewport().get_mouse_position()):
		return true
	var h := get_viewport().gui_get_hovered_control()
	return h != null and h.mouse_filter == Control.MOUSE_FILTER_STOP


# ---------------------------------------------------------------- Laufend

## Schildchen neben der Maus: welches Material dort lose liegt, fließt oder auf dem Band fährt
func _update_maus_info() -> void:
	var z: Array = []
	if game.initialized and game.local != null and not (schlank and Defs.machines.has(game.tool)) and not blocks_mouse() and not (Defs.pad.active and Defs.pad.stick_aim):
		z = game.maus_material()
	_maus_info.visible = not z.is_empty()
	if z.is_empty():
		return
	_maus_bild.texture = Icons.mat(z[0])
	_maus_text.text = Defs.mat_name(z[0]) + {"lose": " · lose, E halten sammelt auf", "fluessig": "", "band": " · auf dem Band", "fest": ""}[z[1]]
	_maus_info.reset_size()
	var p := get_viewport().get_mouse_position() + Vector2(18, 14)
	var view := get_viewport().get_visible_rect().size
	_maus_info.position = Vector2(minf(p.x, view.x - _maus_info.size.x - 4), minf(p.y, view.y - _maus_info.size.y - 4))


## Bauraster an: Ziel, Tasche, Uhr und Figur verschwinden, die Leiste wird klein. Fenster zeigen wieder alles.
func _pruefe_schlank() -> void:
	var s: bool = game.initialized and game.raster.an and game.evo.arme() and not _reiter.visible
	if s == schlank:
		return
	schlank = s
	_refresh = 0.0             # sofort umschalten
	_hb_panel.modulate.a = 0.75 if s else 1.0
	_hb_panel.offset_top = -4 if s else -10
	_hb_panel.offset_bottom = _hb_panel.offset_top
	for p in [_bau_panel, _build_panel]:
		p.offset_top = -62 if s else -130
		p.offset_bottom = p.offset_top
	_bau_label.autowrap_mode = TextServer.AUTOWRAP_OFF if s else TextServer.AUTOWRAP_WORD_SMART
	_bau_label.custom_minimum_size.x = 10 if s else 440
	_hp_bild.visible = not s
	_stufe_label.visible = not s
	_xp_bar.visible = not s
	wegzeichen.visible = not s


func _process(dt: float) -> void:
	_update_reiter()
	_pruefe_schlank()
	_update_maus_info()
	if _toast_t <= 0.0 and not _wartend.is_empty():
		toast(_wartend.pop_front())
	_toast.visible = _toast_t > 0.0
	if _toast_t > 0.0:
		_toast_t -= dt
		_toast.modulate.a = clampf(_toast_t, 0.0, 1.0)
		# bei offenem Fenster direkt unter den Reitern, damit Leiste und Fenster frei bleiben
		_toast.position.y = 76.0 if _reiter.visible else 60.0 if schlank else 136.0
	if _help_t > 0.0:
		_help_t -= dt
		if _help_t <= 0.0:
			_help.visible = false
	_plist.visible = Input.is_action_pressed("spielerliste")
	var fenster := pad_window()
	if (fenster != null) != _war_offen:
		_war_offen = fenster != null
		Net.klang.spiele("auf" if _war_offen else "zu", 0.8)
	_refresh -= dt
	if _refresh > 0.0:
		return
	_refresh = 0.2
	if not game.initialized:
		return
	_pruefe_zeitalter()
	var arme: bool = game.evo.arme()
	for p in _arm_panels:
		p.visible = arme and not (schlank and p == _inv_panel)
	_perk_label.visible = arme and not schlank
	_update_inv()
	_update_bau()
	_update_goal()
	inventory.refresh()
	techtree.refresh()
	questbuch.refresh()
	heldfenster.refresh()
	entwickler.refresh()
	lager.refresh()
	_update_hints()
	_update_top()
	_update_build_panel()
	if _craft_panel.visible:
		if game.an_werkbank(game.local.position):
			_update_craft()
		else:
			toggle_craft()      # weggelaufen oder abgerissen
	if _plist.visible:
		var names: Array = []
		for pid in game.players:
			names.append(game.players[pid].pname + ("  (Host)" if pid == 1 else ""))
		_plist.text = "Spieler (%d)\n%s" % [names.size(), "\n".join(names)]
	if _cfg_panel.visible:
		_update_cfg_live()
	if _pause.visible:
		_pause_info.text = Net.info if Net.info != "" else "Einzelspieler"


func _hex(id: int) -> String:
	return Defs.colors[id].to_html(false)


func _update_inv() -> void:
	var r := _inv_label
	r.clear()
	r.add_text("Inventar (%s)  " % ("Y" if Defs.pad.active else "Tab"))
	r.push_bold()
	r.add_text("%d / %d" % [game._inv_total(game.my_inv), game.inv_cap()])
	r.pop()
	if int(game.my_inv.get(game.spray_mat, 0)) > 0:
		r.newline()
		r.add_text("Ausschütten: " if Defs.pad.active else "Ausschütten (G): ")
		r.add_image(Icons.mat(game.spray_mat), 18, 18)
		r.add_text(" %s %d" % [Defs.mat_name(game.spray_mat), int(game.my_inv[game.spray_mat])])


## Karte über der Leiste: was man gerade baut oder in der Hand hält, mit Kosten, Vorrat und Leistung
func _update_bau() -> void:
	var r := _bau_label
	var zeigt: bool = game.evo.arme() and pad_window() == null and (game.tool == "*waffe" and Defs.weapons.has(game.weapon) or Defs.machines.has(game.tool))
	if schlank and game.tool == "*waffe":
		zeigt = false
	_bau_panel.visible = zeigt
	if not zeigt:
		return
	r.clear()
	if schlank:
		_bau_kurz(r)
		return
	if game.tool == "*waffe" and Defs.weapons.has(game.weapon):
		var w: Dictionary = Defs.weapons[game.weapon]
		r.add_image(Icons.weapon(game.weapon), 24, 24)
		r.push_bold()
		r.add_text(" " + game.held.waffen_name(game.weapon))
		r.pop()
		var ammo := Defs.mid(str(w.get("ammo", "")))
		if w.has("mana_statt") and game.held.mein_frei():
			r.newline()
			r.add_text("Kostet %d Mana je Schuss" % int(w.mana_statt))
		elif ammo >= 0:
			r.newline()
			r.add_text("Munition: ")
			r.add_image(Icons.mat(ammo), 16, 16)
			r.add_text(" %s %d" % [Defs.mat_name(ammo), int(game.my_inv.get(ammo, 0))])
		r.newline()
		r.push_color(Color(0.75, 0.75, 0.75))
		r.add_text("LB/RB = Leiste · B = Spitzhacke" if Defs.pad.active else "F = nächste Waffe · 0/Esc = Spitzhacke")
		r.pop()
	elif Defs.machines.has(game.tool):
		var d: Dictionary = Defs.machines[game.tool]
		r.add_image(Icons.machine(game.tool), 24, 24)
		r.push_bold()
		r.add_text(" Bauen: %s" % d.name)
		r.pop()
		r.newline()
		var g: Dictionary = game.machines.ghost
		r.push_color(Color(0.8, 0.8, 0.8))
		if g.has("plan"):
			var unit := "Länge" if str(d.behavior) != "wand" else "Zellen"
			r.add_text("%s %d · Kosten: %s" % [unit, int(g.plan.len), Defs.ids_text(g.cost)])
			if not g.get("joints", []).is_empty():
				r.newline()
				r.push_color(Color("#8be07a"))
				r.add_text("rastet ein ✓ (läuft weiter wie das Band daneben)")
				r.pop()
			if str(g.get("why", "")) != "":
				r.newline()
				r.push_color(Color("#ff8a7a"))
				r.add_text(str(g.why))
				r.pop()
			r.newline()
			r.add_text(("RT halten und ziehen = Linie" if Defs.pad.active else "Klicken und ziehen = Linie") + ((" · Steuerkreuz links dreht" if Defs.pad.active else " · R dreht") if str(d.behavior) != "wand" else ""))
		else:
			r.add_text("Kosten: " + Defs.cost_text(game.tool))
		r.pop()
		# was davon da ist (Tasche + Truhen in der Nähe) – die volle Liste steht im Inventar
		var vr: Dictionary = game.mein_vorrat()
		var brauch: Dictionary = g.get("cost", {}) if g.has("plan") else Defs.cost_ids(game.tool)
		for id in Defs.cost_ids(game.tool):
			r.newline()
			r.add_image(Icons.mat(id), 16, 16)
			var da := int(vr.get(id, 0))
			var tr := da - int(game.my_inv.get(id, 0))
			var knapp := da < int(brauch.get(id, 0))
			if knapp:
				r.push_color(Color("#ff8a7a"))
			r.add_text(" %s: %d da%s" % [Defs.mat_name(id), da, " (%d in Truhen)" % tr if tr > 0 else ""])
			if knapp:
				r.add_text(" · fehlen %d" % (int(brauch.get(id, 0)) - da))
				r.pop()
		var l: String = game.fabrik.leistung(game.tool)
		if l != "":
			r.newline()
			r.push_color(Style.MANA_LIGHT)
			r.add_text(l)
			r.pop()
		if d.behavior == "bohrer" and game.fabrik.neu() and g.has("x"):
			var ad: int = game.fabrik.ader_unter(int(g.x), int(g.y) + int(d.h), int(d.w), game.tool)
			r.newline()
			r.push_color(Color("#8be07a") if ad >= 0 else Color("#ffcf7a"))
			r.add_text("✓ Trifft eine %s: %s, %d pro Minute" % [game.fabrik.ART[game.fabrik.groesse(ad)], Defs.mat_name(Defs.mid(str(game.fabrik.adern[ad][2]))), roundi(game.fabrik.ader_rate(game.tool, ad))] if ad >= 0 else "Keine Ader darunter: Das Loch wird irgendwann leer.")
			r.pop()
		if d.behavior == "werfer":
			r.newline()
			r.add_text(("Winkel %d° (Steuerkreuz links)" if Defs.pad.active else "Winkel %d° (R / Strg+Rad)") % game.build_angle)


## Eine Zeile statt der Karte: was man baut, was es kostet und was fehlt
func _bau_kurz(r: RichTextLabel) -> void:
	var g: Dictionary = game.machines.ghost
	var brauch: Dictionary = g.get("cost", {}) if g.has("plan") else Defs.cost_ids(game.tool)
	var vr: Dictionary = game.mein_vorrat()
	r.add_text(str(Defs.machines[game.tool].name))
	for id in brauch:
		var fehlt := int(brauch[id]) - int(vr.get(id, 0))
		r.add_text("  ")
		r.add_image(Icons.mat(id), 16, 16)
		r.push_color(Color("#ff8a7a") if fehlt > 0 else Color.WHITE)
		r.add_text(" %d" % int(brauch[id]) + (" (fehlen %d)" % fehlt if fehlt > 0 else ""))
		r.pop()
	if Defs.machines[game.tool].behavior == "werfer":
		r.add_text("  %d°" % game.build_angle)
	# fehlendes Material steht schon rot bei den Kosten
	if str(g.get("why", "")) != "" and game._has(vr, brauch):
		r.push_color(Color("#ff8a7a"))
		r.add_text("  " + str(g.why))
		r.pop()


func _update_top() -> void:
	var night: bool = game.is_night()
	var icon := "☾" if night else "☀"
	var day_num: int = game.nights + (0 if game.day_t >= float(Defs.day.night_from) else 1)
	var t := "%s  %s  ·  Tag %d" % [icon, game.clock_text(), maxi(1, day_num)]
	if night:
		t += "  ·  Tomaten unterwegs!"
	elif game.can_sleep():
		t += "  ·  Bald wird es dunkel"
	_clock.text = t
	_clock.visible = not schlank or night or game.can_sleep()      # vor der Nacht wird auch beim Bauen gewarnt
	_clock.add_theme_color_override("font_color", Color("#c9d4ff") if night else Color("#fff3c4"))
	if game.local:
		_hp_bar.max_value = game.max_hp()
		_hp_bar.value = game.local.hp
		_hp_label.text = "%d / %d" % [int(ceil(game.local.hp)), int(game.max_hp())]
		_update_held()
		_hp_row.visible = not schlank or game.local.hp < game.max_hp()
		if game.local.figur != _figur_shown:
			_figur_shown = game.local.figur
			var d: Dictionary = Defs.charaktere.get(_figur_shown, {})
			var pk: Dictionary = d.get("perk", {})
			_portrait.texture = Icons.portrait(str(d.get("bild", _figur_shown)))
			_perk_label.text = "%s · %s" % [d.get("name", ""), pk.get("name", "")] if not pk.is_empty() else str(d.get("name", ""))
			_perk_label.tooltip_text = str(pk.get("text", ""))
		var sh: bool = game.local.schild
		_perk_label.add_theme_color_override("font_color", Color("#9ff0f4") if sh else Style.GOLD)


## Ein Ziel als Satz mit dem, was dafür noch fehlt
func _schritt_text(s: Array) -> String:
	var z: Dictionary = s[2]
	var n: int = game.quests.soll(z)
	var t := "[b]%s[/b]" % game.quests.ziel_text(z)
	if game.quests.mit_zahl(z):
		t += "  %d / %d" % [game.quests.wert(s[0], s[1]), n]
	if str(z.art) == "stufe":
		t = "[b]Füttere die Mutterpotato[/b]" + _futter_text()
	elif game.quests.schritt_maschine() != "" and s[0] == game.quests.offene(true)[0]:
		var k: String = game.quests.schritt_maschine()
		var brauch := Defs.cost_ids(k)
		var vr: Dictionary = game.mein_vorrat()
		if z.art != "baue":
			t = "[b]Werkbank bauen[/b]"
		if not game._has(vr, brauch):
			t += "\n[color=#ffb08a]%s[/color]" % game.fehlt_text(vr, brauch)
	return t


## Was die laufende Stufe noch braucht
func _futter_text() -> String:
	var t := ""
	var m: Dictionary = game.fabrik.menge(game.tier)
	for k in m:
		var id := Defs.mid(k)
		var ist := mini(int(game.fabrik.gefressen.get(k, 0)), int(m[k]))
		var da: bool = ist >= int(m[k])
		t += "\n[color=#%s]■[/color] [color=%s]%s%s  %d / %d[/color]" % [_hex(id), "#7fd16b" if da else "#ffffff", "✓ " if da else "", Defs.mat_name(id), ist, int(m[k])]
	return t


## Oben rechts steht immer nur der eine nächste Schritt. Alles andere steht im Buch.
func _update_goal() -> void:
	_goal_panel.visible = not _cfg_panel.visible and not schlank
	if schlank:
		return
	var t := ""
	var evo: Node = game.evo
	_evo_bar.visible = false
	var s: Array = game.quests.schritt()
	if not evo.arme():
		var ab: int = evo.need(evo.stufe)
		var ziel: int = evo.need(evo.stufe + 1)
		_evo_bar.visible = true
		_evo_bar.max_value = maxi(1, ziel - ab)
		_evo_bar.value = evo.futter - ab
		t = "[b]Wildknollen fressen[/b]  %d / %d\n[color=#bbb]Dann wachsen: %s (%s)[/color]" % [evo.futter, ziel, evo.stufe_name(evo.stufe + 1), Defs.evolution[evo.stufe + 1].get("kann", "")]
	elif not game.sterne.daheim():
		var o: String = game.sterne.ort
		t = "[b]%s[/b]\n%s\n[color=#bbb]Zurück geht es mit der Rakete.[/color]" % [game.sterne.name_von(o), game.sterne.PLANETEN[o].text]
		if not s.is_empty():
			t = _schritt_text(s) + "\n\n" + t
	elif not s.is_empty():
		t = _schritt_text(s) + "\n[color=#c8c6cc]%s[/color]" % questbuch.erklaerung(s[0])
		if str(s[2].art) == "stufe":
			_evo_bar.visible = true
			_evo_bar.max_value = 1.0
			_evo_bar.value = game.fabrik.anteil()
	elif game.tier < game.stufen():
		# Welten ohne Quests
		t = "[b]Mutterpotato – Stufe %d: %s[/b]" % [game.tier + 1, game.stufe_daten(game.tier).get("name", "")]
		if game.fabrik.neu():
			t += _futter_text()
			_evo_bar.visible = true
			_evo_bar.max_value = 1.0
			_evo_bar.value = game.fabrik.anteil()
		else:
			var goal: Dictionary = game.stufe_daten(game.tier).get("goal", {})
			for k in goal:
				var id := Defs.mid(k)
				t += "\n[color=#%s]■[/color] %s %d / %d" % [_hex(id), Defs.mat_name(id), mini(int(game.delivered.get(id, 0)), int(goal[k])), int(goal[k])]
	else:
		t = "[b]Die Mutterpotato ist erwacht![/b]\nAlle Stufen geschafft."
	var q: String = wegzeichen.quest
	if q != "" and Defs.quests.has(q) and game.quests.offen(q):
		var n: Array = game.quests.schritt(q)
		if not n.is_empty():
			t += "\n\n[color=#9fd8ff]%s:[/color] %s" % [Defs.quests[q].name, _schritt_text(n)]
	if game.tech_active != "" and Defs.tech.has(game.tech_active):
		var cost := Defs.tech_cost_ids(game.tech_active)
		var offen: Array = []
		for id in cost:
			var fehlt := int(cost[id]) - int(game.tech_prog.get(game.tech_active, {}).get(id, 0))
			if fehlt > 0:
				offen.append("%d %s" % [fehlt, Defs.mat_name(id)])
		t += "\n\n[color=#1fbecc]Forschung %s:[/color] noch %s" % [Defs.tech[game.tech_active].name, ", ".join(offen)]
	_goal_label.text = t


const EDIT_MODES := [
	["*ausschneiden", "ausschneiden", "Ausschneiden", "Strg+X"],
	["*kopieren", "kopieren", "Kopieren", "Strg+C"],
	["*einfuegen", "einfuegen", "Einfügen", "Strg+V"],
	["*abriss", "abriss", "Abreißen", "Entf"],
]


## Versiegeln kommt mit der Stromzeit dazu
func edit_modes() -> Array:
	return EDIT_MODES + ([["*siegel", "siegel", "Versiegeln", "5"]] if game.siegel.frei() else [])


## Menü zum Bearbeiten (X): Ausschneiden, Kopieren, Einfügen, Abreißen
func _update_build_panel() -> void:
	var tool: String = game.tool
	var b: Node = game.builder
	_build_panel.visible = game.is_edit_tool(tool)
	if not _build_panel.visible:
		_build_sig = ""
		return
	var sig: String = "%s|%s|%s|%s" % [tool, b.filter, b.clip.is_empty(), Defs.pad.active]
	if sig != _build_sig:
		_build_sig = sig
		for c in _build_box.get_children():
			_build_box.remove_child(c)
			c.queue_free()
		var modes := HBoxContainer.new()
		modes.alignment = BoxContainer.ALIGNMENT_CENTER
		for i in edit_modes().size():
			var e: Array = edit_modes()[i]
			var mb := _button(e[2] if Defs.pad.active else "%d  %s" % [i + 1, e[2]], func(): _build_sig = ""; game.set_tool(e[0]); _update_build_panel())
			mb.icon = Icons.art("bau_siegel") if e[1] == "siegel" else Icons.ui(e[1])
			mb.add_theme_constant_override("icon_max_width", 24)
			mb.toggle_mode = true
			mb.button_pressed = tool == e[0]
			mb.focus_mode = Control.FOCUS_NONE
			mb.tooltip_text = "%s (%s)" % [e[2], e[3]]
			mb.disabled = e[0] == "*einfuegen" and b.clip.is_empty()
			modes.add_child(mb)
		modes.add_child(VSeparator.new())
		for u in [["zurueck", "Rückgängig (Strg+Z)", false], ["vor", "Wiederholen (Strg+Y)", true]]:
			var ub := _button("", func(): game._send("req_undo", [u[2]]))
			ub.icon = Icons.ui(u[0])
			ub.add_theme_constant_override("icon_max_width", 24)
			ub.focus_mode = Control.FOCUS_NONE
			ub.tooltip_text = u[1]
			modes.add_child(ub)
		if tool == "*einfuegen" and not b.clip.is_empty():
			var sb := _button("Als Bauplan speichern (N)", func():
				if not bauplan.visible:
					bauplan.toggle())
			sb.focus_mode = Control.FOCUS_NONE
			modes.add_child(sb)
		_build_box.add_child(modes)
		if tool == "*abriss":
			var row := HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			for f in b.FILTERS:
				var fb := _button(f[1], func(): _build_sig = ""; b.filter = f[0]; _update_build_panel())
				fb.toggle_mode = true
				fb.button_pressed = b.filter == f[0]
				fb.focus_mode = Control.FOCUS_NONE
				row.add_child(fb)
			_build_box.add_child(row)
		_build_label = Label.new()
		_build_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_build_box.add_child(_build_label)
	var close_hint := "X nächster Modus · B schließt" if Defs.pad.active else "X schließt"
	match tool:
		"*siegel":
			_build_label.text = "Rahmen um ein laufendes Werk ziehen: Es wird fünf Minuten gemessen und dann versiegelt.\nNoch einmal anklicken öffnet es wieder · " + close_hint
		"*abriss":
			var ids: Array = b.info.get("ids", [])
			if ids.size() == 1 and game.machines.list.has(ids[0]):
				_build_label.text = "Abreißen: %s" % Defs.machines[game.machines.list[ids[0]].type].name
			elif ids.size() > 1:
				_build_label.text = "Abreißen: %d Maschinen" % ids.size()
			else:
				_build_label.text = "Anklicken oder Rahmen ziehen · alles kommt ins Inventar zurück"
		"*ausschneiden":
			_build_label.text = "Anklicken oder Rahmen ziehen, danach an neuer Stelle einfügen · " + close_hint
		"*kopieren":
			_build_label.text = "Anklicken oder Rahmen um die Anlage ziehen · " + close_hint
		"*einfuegen":
			var cost: Dictionary = b.clip_cost()
			var text := "Kosten: %s · R spiegelt" % Defs.ids_text(cost)
			if not game._has(game.mein_vorrat(), cost):
				text += "\nMaterial reicht nicht für alles (%s). Der Rest wartet als Geisterbau auf Material." % game.fehlt_text(game.mein_vorrat(), cost)
			elif not b.info.get("near", true):
				text += "\nZu weit weg"
			elif not b.info.get("all_ok", true):
				text += "\nRote Teile haben keinen Platz oder sind noch gesperrt"
			_build_label.text = text


## Bauleisten-Knopf: nur Icon, Taste klein in der Ecke, Name + Beschreibung als Tooltip
func _hot_button(key: String, icon: Texture2D, tip: String, on: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.icon = icon
	b.toggle_mode = true
	b.button_pressed = on
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.expand_icon = true
	b.custom_minimum_size = Vector2(50, 50)
	b.theme_type_variation = "Platz"
	b.add_theme_constant_override("icon_max_width", 36)
	b.pressed.connect(cb)
	var l := Label.new()
	l.text = key
	l.position = Vector2(3, 0)
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)
	return b


# ---------------------------------------------------------------- Werkbank

func hide_help() -> void:
	_help.visible = false
	_help_t = 0.0


## Es ist immer nur eins der großen Fenster offen
func close_windows() -> void:
	_craft_panel.visible = false
	inventory.visible = false
	inventory.refresh()
	techtree.visible = false
	karte.visible = false
	bauplan.visible = false
	questbuch.visible = false
	heldfenster.visible = false
	entwickler.visible = false
	lexikon.visible = false
	lager.zu()
	close_config()
	hide_help()


func craft_offen() -> bool:
	return _craft_panel.visible


## Geht nur an einer gebauten Werkbank auf (Rechtsklick oder E, siehe game.gd)
func toggle_craft() -> void:
	if not _craft_panel.visible and game.braucht_arme():
		return
	var on := not _craft_panel.visible
	close_windows()
	_craft_panel.visible = on
	_craft_sig = ""
	if _craft_panel.visible:
		_update_craft()


func _update_craft() -> void:
	var sig := "%s|%s|%s|%s|%s|%s|%s" % [str(game.my_weapons), str(game.mein_vorrat()), game.tier, game.my_pick, Defs.frei_bauen, game.held.mein_frei(), game.held.mein.get("wstufe", {})]
	if sig == _craft_sig:
		return
	_craft_sig = sig
	for c in _craft_box.get_children():
		c.queue_free()
	var title := Label.new()
	title.text = "Werkbank"
	Style.titel(title, 28)
	_craft_box.add_child(title)
	# zwei Spalten: links Spitzhacken und Waffen (rollt, wenn es zu viele werden), rechts die Tränke
	var aussen := _craft_box
	var spalten := HBoxContainer.new()
	spalten.add_theme_constant_override("separation", 14)
	aussen.add_child(spalten)
	var rollen := ScrollContainer.new()
	rollen.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	spalten.add_child(rollen)
	var links := VBoxContainer.new()
	links.add_theme_constant_override("separation", 6)
	rollen.add_child(links)
	spalten.add_child(VSeparator.new())
	var rechts := VBoxContainer.new()
	rechts.add_theme_constant_override("separation", 6)
	spalten.add_child(rechts)
	_craft_box = links
	for k in game.tool_list():
		var td: Dictionary = Defs.tools[k]
		var owned := int(td.get("level", 0)) <= int(Defs.tools[game.my_pick].get("level", 0))
		if owned and k != game.my_pick:
			continue
		var tr := HBoxContainer.new()
		tr.add_theme_constant_override("separation", 8)
		var ti := TextureRect.new()
		ti.texture = Icons.tool(k)
		ti.custom_minimum_size = Vector2(32, 32)
		ti.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		tr.add_child(ti)
		var tl := Label.new()
		var tcost := Defs.tool_cost_ids(k, game.evo.regeln, game.mein_vorrat())
		var boss := Defs.tool_cost_boss(k, game.evo.regeln)
		tl.text = "%s\n%s" % [td.name, td.get("desc", "")] + ("" if owned else "\nKosten: %s" % Defs.ids_text(tcost)) + ("\nMit Beute vom Boss: %s" % Defs.ids_text(boss) if not owned and not boss.is_empty() and boss != tcost else "")
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tl.custom_minimum_size.x = 440
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.add_theme_font_size_override("font_size", 12)
		tr.add_child(tl)
		var tb := Button.new()
		tb.focus_mode = Control.FOCUS_NONE
		tb.text = "✓ hast du" if owned else "Bauen"
		tb.disabled = owned or not game._has(game.mein_vorrat(), tcost)
		if not owned and tb.disabled:
			tb.tooltip_text = game.fehlt_text(game.mein_vorrat(), tcost)
		if not owned:
			tb.pressed.connect(func(): game._send("req_craft_tool", [k]))
		tr.add_child(tb)
		_craft_box.add_child(tr)
	_craft_box.add_child(HSeparator.new())
	for k in Defs.weapon_order:
		var w: Dictionary = Defs.weapons[k]
		if w.get("truhe", false) and not game.my_weapons.has(k):
			continue           # Fundstücke gibt es nur in Truhen
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var ic := TextureRect.new()
		ic.texture = Icons.weapon(k)
		ic.custom_minimum_size = Vector2(32, 32)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		row.add_child(ic)
		var info := Label.new()
		var ammo := Defs.mid(str(w.get("ammo", "")))
		var line2 := "Schaden %s" % String.num(float(w.get("damage", 0)), 1).trim_suffix(".0")
		if int(w.get("pellets", 1)) > 1:
			line2 += " ×%d" % int(w.pellets)
		line2 += " · " + ("Nahkampf" if str(w.get("kind", "")) == "nah" else "Munition: %s" % Defs.mat_name(ammo))
		info.text = "%s  ·  %s\n%s" % [game.held.waffen_name(k), line2, w.get("desc", "")]
		if not game.my_weapons.has(k):
			info.text += "\nKosten: %s" % Defs.ids_text(Defs.weapon_cost_ids(k))
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.custom_minimum_size.x = 440
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_font_size_override("font_size", 12)
		row.add_child(info)
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		var cost := Defs.weapon_cost_ids(k)
		if game.my_weapons.has(k):
			b.text = "✓ gefunden" if w.get("truhe", false) else "✓ hast du"
			b.disabled = true
		elif game.tier < int(w.get("tier", 0)):
			b.text = "ab Stufe %d" % (int(w.tier) + 1)
			b.disabled = true
		else:
			b.text = "Bauen"
			b.disabled = not game._has(game.mein_vorrat(), cost)
			b.pressed.connect(func(): game._send("req_craft", [k]))
		b.tooltip_text = "Kosten: %s" % Defs.ids_text(cost) + ("\n" + game.fehlt_text(game.mein_vorrat(), cost) if b.text == "Bauen" and b.disabled else "")
		row.add_child(b)
		_craft_box.add_child(row)
	_craft_box = rechts
	_brauen()
	_craft_box = aussen
	var platz := links.get_combined_minimum_size()
	rollen.custom_minimum_size = Vector2(platz.x + 10, minf(platz.y, get_viewport().get_visible_rect().size.y - 190.0))
	var hint := Label.new()
	hint.text = "Essen (H): Ofenkartoffel +25, Tomate +10 Leben, sonst ein Heiltrank. Tränke trinkst du über die Leiste."
	hint.add_theme_font_size_override("font_size", 12)
	_craft_box.add_child(hint)
	_craft_box.add_child(_button("Schließen (E)", toggle_craft))


## Tränke an der Werkbank (data/held.json → brauen)
func _brauen() -> void:
	var l := Label.new()
	l.text = "Tränke brauen"
	Style.akzent(l)
	_craft_box.add_child(l)
	var grid := GridContainer.new()
	grid.columns = 1
	grid.add_theme_constant_override("v_separation", 8)
	_craft_box.add_child(grid)
	var br: Dictionary = game.held.D.get("brauen", {})
	for k in br:
		var id := Defs.mid(k)
		if id <= 0:
			continue
		var d: Dictionary = br[k]
		var cost := Defs._ids(d.get("kosten", {}), 1)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var ic := TextureRect.new()
		ic.texture = Icons.mat(id)
		ic.custom_minimum_size = Vector2(28, 28)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(ic)
		var info := Label.new()
		info.text = "%s (%d)\n%s" % [Defs.mat_name(id), int(game.my_inv.get(id, 0)), Defs.ids_text(cost)]
		info.custom_minimum_size.x = 190
		info.add_theme_font_size_override("font_size", 11)
		info.tooltip_text = str(Defs.materials[id].get("info", ""))
		info.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(info)
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		if d.get("mana", false) and not game.held.mein_frei():
			b.text = "Mana fehlt"
			b.disabled = true
			b.tooltip_text = "Erst wenn das Mana erwacht ist (erster Boss)."
		elif game.tier < int(d.get("ab", 0)):
			b.text = "ab Stufe %d" % (int(d.ab) + 1)
			b.disabled = true
		else:
			b.text = "Brauen"
			b.disabled = not game._has(game.mein_vorrat(), cost)
			if b.disabled:
				b.tooltip_text = game.fehlt_text(game.mein_vorrat(), cost)
			b.pressed.connect(func(): game._send("req_braue", [k]))
		row.add_child(b)
		grid.add_child(row)


# ---------------------------------------------------------------- Eingaben

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.physical_keycode == KEY_ESCAPE:
			if _craft_panel.visible:
				toggle_craft()
				get_viewport().set_input_as_handled()
			elif _cfg_panel.visible:
				close_config()
				get_viewport().set_input_as_handled()
			elif game.tool == "":
				toggle_pause()
				get_viewport().set_input_as_handled()
		elif ev.is_action("hilfe"):
			_help.visible = not _help.visible
			_help_t = 0.0


## Steam-Freunde direkt im Pausenmenü einladen (geht auch ohne Overlay)
func _build_invites() -> void:
	for c in _invite_box.get_children():
		c.queue_free()
	_invite_box.visible = Net.in_steam_lobby()
	if not _invite_box.visible:
		return
	_invite_box.add_child(_button("Lobby-Code kopieren", func():
		DisplayServer.clipboard_set(Net.lobby_code())
		toast("Code kopiert: %s" % Net.lobby_code())))
	var l := Label.new()
	l.text = "Steam-Freunde einladen:"
	_invite_box.add_child(l)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 170)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	_invite_box.add_child(sc)
	var friends := Net.steam_friends()
	if friends.is_empty():
		l.text = "Gerade ist kein Steam-Freund online."
		sc.visible = false
	for f in friends:
		var b := Button.new()
		b.text = f.name
		b.pressed.connect(func():
			if Net.invite_friend(f.id):
				b.text = "%s – eingeladen" % f.name
				b.disabled = true
			else:
				toast("Einladung an %s fehlgeschlagen." % f.name))
		list.add_child(b)


# ---------------------------------------------------------------- Maschinen-Einstellungen

var _mehr_auf := false


func close_config() -> void:
	config_id = 0
	_cfg_panel.visible = false


func open_config(id: int) -> void:
	var m: Dictionary = game.machines.list.get(id, {})
	if m.is_empty():
		return
	lager.zu()
	if id != config_id:
		_mehr_auf = false
	config_id = id
	var mehr := VBoxContainer.new()      # Feinheiten, klappen erst mit „Mehr“ auf
	for c in _cfg_box.get_children():
		c.queue_free()
	var d: Dictionary = Defs.machines[m.type]
	var title := Label.new()
	title.text = d.name
	title.add_theme_font_size_override("font_size", 20)
	_cfg_box.add_child(title)
	var desc := Label.new()
	desc.text = d.get("desc", "")
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size.x = 310
	desc.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
	_cfg_box.add_child(desc)
	_cfg_box.add_child(HSeparator.new())
	var cfg: Dictionary = m.cfg.duplicate(true)
	match m.beh:
		"ziel":
			if game.quests.neu():
				var will: Array = game.fabrik.wunschliste().map(func(k): return Defs.mat_name(k))
				var wl := Label.new()
				wl.text = "Braucht gerade: %s" % (", ".join(will) if not will.is_empty() else "nichts")
				wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				wl.custom_minimum_size.x = 310
				_cfg_box.add_child(wl)
				if game.tier > 0:
					var dk := CheckBox.new()
					dk.text = "Letzte Stufe weiter füttern"
					dk.tooltip_text = "Sie frisst dann auch, was die letzte Stufe verlangt hat. Dafür laufen alle Maschinen ein Viertel schneller."
					dk.focus_mode = Control.FOCUS_NONE
					dk.button_pressed = cfg.get("dank", false)
					dk.toggled.connect(func(v): cfg.dank = v; _send_cfg(cfg, 0); _reopen())
					mehr.add_child(dk)
		"band":
			var top := HBoxContainer.new()
			top.add_theme_constant_override("separation", 6)
			top.add_child(_icon_btn(Icons.ui("pfeil_rechts" if m.dir > 0 else "pfeil_links"), "Richtung umdrehen", false, func(): _send_cfg({}, -m.dir); _reopen()))
			_cfg_box.add_child(top)
			if not cfg.has("stoffe"):
				var bl := Label.new()
				bl.text = "Länge %d Zellen · %d Teile drauf" % [int(m.w), m.im.size()]
				_cfg_box.add_child(bl)
			else:
				# Filterband: nur Icons – Richtung, Durchlassen/Blockieren, drei Materialplätze
				desc.visible = false
				var lueck := Control.new()
				lueck.custom_minimum_size.x = 12
				top.add_child(lueck)
				var durch := bool(cfg.get("durch", true))
				top.add_child(_icon_btn(Icons.ui("durchlassen"), "Durchlassen: gewählte fallen durch, der Rest fährt weiter", durch, func(): cfg.durch = true; _send_cfg(cfg, 0); _reopen()))
				top.add_child(_icon_btn(Icons.ui("blockieren"), "Blockieren: gewählte fahren weiter, der Rest fällt durch", not durch, func(): cfg.durch = false; _send_cfg(cfg, 0); _reopen()))
				var plaetze := HBoxContainer.new()
				plaetze.add_theme_constant_override("separation", 6)
				_cfg_box.add_child(plaetze)
				var raster := GridContainer.new()
				raster.columns = 8
				raster.visible = false
				_cfg_box.add_child(raster)
				var offen := [-1]
				var frei: Dictionary = lexikon.freie_materialien()
				var wahl: Array = [""]
				for mi in Defs.item_ids():
					if frei.has(mi) or str(Defs.mat_key(mi)) in cfg.stoffe:
						wahl.append(Defs.mat_key(mi))
				for k in wahl:
					raster.add_child(_icon_btn(Icons.ui("leer") if k == "" else Icons.mat(Defs.mid(k)), "Leeren" if k == "" else Defs.mat_name(Defs.mid(k)), false, func():
						cfg.stoffe[offen[0]] = k
						_send_cfg(cfg, 0)
						_reopen()))
				for n in 3:
					var k := str(cfg.stoffe[n])
					var pb := _icon_btn(Icons.ui("leer") if k == "" else Icons.mat(Defs.mid(k)), "Leer" if k == "" else Defs.mat_name(Defs.mid(k)), false, func():
						offen[0] = -1 if offen[0] == n else n
						raster.visible = offen[0] >= 0
						for i in plaetze.get_child_count():
							(plaetze.get_child(i) as Button).set_pressed_no_signal(i == offen[0]))
					pb.toggle_mode = true
					plaetze.add_child(pb)
		"aufzug":
			_cfg_box.add_child(_button("Ausgabe oben wechseln (jetzt %s)" % ("rechts" if m.dir > 0 else "links"), func(): _send_cfg({}, -m.dir); _reopen()))
		"sieb":
			_cfg_box.add_child(_button("Sand-Seite wechseln (jetzt %s)" % ("rechts" if m.dir > 0 else "links"), func(): _send_cfg({}, -m.dir); _reopen()))
			var sl := Label.new()
			var rows: Array = []
			for mk in d.get("sieve", {}):
				var parts: Array = []
				for q in d.sieve[mk]:
					parts.append("%s %d %%" % [Defs.mat_name(Defs.mid(q)), roundi(float(d.sieve[mk][q]) * 100.0)])
				rows.append("%s → %s" % [Defs.mat_name(Defs.mid(mk)), ", ".join(parts)])
			sl.text = "\n".join(rows)
			sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sl.custom_minimum_size.x = 310
			_cfg_box.add_child(sl)
		"bohrer":
			_cfg_box.add_child(_button("Ausgabe-Seite wechseln (jetzt %s)" % ("rechts" if m.dir > 0 else "links"), func(): _send_cfg({}, -m.dir); _reopen()))
		"trichter":
			_cfg_box.add_child(_row("Nur annehmen:", _filter_option(cfg.get("filter", ""), false, func(v): cfg.filter = v; _send_cfg(cfg, 0))))
			mehr.add_child(_row("Abgabe alle … Ticks:", _spin(1, 30, int(cfg.get("interval", 2)), func(v): cfg.interval = int(v); _send_cfg(cfg, 0))))
		"verteiler":
			var mode := OptionButton.new()
			mode.add_item("Reihum (nach Gewicht)")
			mode.add_item("Überlauf (höchstes Gewicht zuerst)")
			mode.selected = 1 if cfg.get("mode", "reihum") == "ueberlauf" else 0
			mode.item_selected.connect(func(i): cfg.mode = "ueberlauf" if i == 1 else "reihum"; _send_cfg(cfg, 0))
			mehr.add_child(_row("Modus:", mode))
			var hint := Label.new()
			hint.text = "Gewicht: 2 gegen 1 heißt doppelt so viel, 0 heißt aus."
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			hint.custom_minimum_size.x = 310
			hint.add_theme_font_size_override("font_size", 12)
			hint.add_theme_color_override("font_color", Color(0.75, 0.75, 0.75))
			mehr.add_child(hint)
			var outs: Array = cfg.get("outs", [["", 1], ["", 1], ["", 1]])
			cfg.outs = outs
			for o in 3:
				var hb := HBoxContainer.new()
				var l := Label.new()
				l.text = ["◀ Links", "▼ Unten", "▶ Rechts"][o]
				l.custom_minimum_size.x = 70
				hb.add_child(l)
				hb.add_child(_filter_option("*aus" if int(outs[o][1]) == 0 else outs[o][0], true, func(v):
					if v == "*aus":
						outs[o][1] = 0
					else:
						outs[o][0] = v
						outs[o][1] = maxi(1, int(outs[o][1]))
					_send_cfg(cfg, 0)
					_reopen()))
				_cfg_box.add_child(hb)
				mehr.add_child(_row("Gewicht %s:" % l.text.substr(2), _spin(0, 9, int(outs[o][1]), func(v): outs[o][1] = int(v); _send_cfg(cfg, 0))))
		"werfer":
			var al := Label.new()
			al.text = "Winkel: %d°" % int(cfg.angle)
			_cfg_box.add_child(al)
			_cfg_box.add_child(_slider(0, 359, int(cfg.angle), func(v): cfg.angle = int(v); al.text = "Winkel: %d°" % int(v); _send_cfg(cfg, 0)))
			var quick := HBoxContainer.new()
			for a in [0, 30, 45, 60, 90, 120, 135, 150, 180]:
				var qb := _button("%d°" % a, func(): cfg.angle = a; _send_cfg(cfg, 0); _reopen())
				qb.add_theme_font_size_override("font_size", 11)
				quick.add_child(qb)
			_cfg_box.add_child(quick)
			var pl := Label.new()
			pl.text = "Kraft: %d" % int(cfg.power)
			_cfg_box.add_child(pl)
			_cfg_box.add_child(_slider(1, 24, int(cfg.power), func(v): cfg.power = int(v); pl.text = "Kraft: %d" % int(v); _send_cfg(cfg, 0)))
			mehr.add_child(_row("Schuss alle … Ticks:", _spin(1, 30, int(cfg.get("interval", 3)), func(v): cfg.interval = int(v); _send_cfg(cfg, 0))))
			if game.antrieb.neu():
				var zb := CheckBox.new()
				zb.text = "Wache: zielt selbst auf Tomaten"
				zb.tooltip_text = "Schießt nur, wenn Tomaten in Reichweite sind. Munition kommt vom Band, schwere Brocken tun mehr weh."
				zb.focus_mode = Control.FOCUS_NONE
				zb.button_pressed = cfg.get("ziel", false)
				zb.toggled.connect(func(v): cfg.ziel = v; _send_cfg(cfg, 0))
				mehr.add_child(zb)
			mehr.add_child(_row("Streuung (0 = exakt):", _spin(0, 10, int(cfg.get("spread", 1)), func(v): cfg.spread = int(v); _send_cfg(cfg, 0))))
		"lager":
			_cfg_box.add_child(_button("Inhalt öffnen", func(): lager.auf(id)))
			var ein := CheckBox.new()
			ein.text = "Eingang"
			ein.tooltip_text = "Was von oben, vom Band oder aus Rohren hineindarf. Anderes bleibt davor liegen.\nVon Hand einlagern geht immer."
			ein.focus_mode = Control.FOCUS_NONE
			ein.button_pressed = str(cfg.get("in", "")) != "-"
			ein.toggled.connect(func(v): cfg["in"] = "" if v else "-"; _send_cfg(cfg, 0); _reopen())
			var ez := HBoxContainer.new()
			ez.add_child(ein)
			if ein.button_pressed:
				ez.add_child(_filter_option(str(cfg.get("in", "")), false, func(v): cfg["in"] = v; _send_cfg(cfg, 0)))
			_cfg_box.add_child(ez)
			var ob := _filter_option(str(cfg.get("out", "-")) if str(cfg.get("out", "-")) != "-" else "", false, func(v): cfg.out = v; _send_cfg(cfg, 0); _reopen())
			var on := CheckBox.new()
			on.text = "Ausgabe"
			on.focus_mode = Control.FOCUS_NONE
			on.button_pressed = str(cfg.get("out", "-")) != "-"
			on.toggled.connect(func(v): cfg.out = "" if v else "-"; _send_cfg(cfg, 0); _reopen())
			var row := HBoxContainer.new()
			row.add_child(on)
			if on.button_pressed:
				row.add_child(ob)
				row.add_child(_button("▶" if m.dir > 0 else "◀", func(): _send_cfg({}, -m.dir); _reopen()))
			else:
				ob.free()
			_cfg_box.add_child(row)
		"faeller":
			_cfg_box.add_child(_button("Ausgabe-Seite wechseln (jetzt %s)" % ("rechts" if m.dir > 0 else "links"), func(): _send_cfg({}, -m.dir); _reopen()))
			mehr.add_child(_row("Nur behalten:", _filter_option(cfg.get("filter", ""), false, func(v): cfg.filter = v; _send_cfg(cfg, 0))))
		"sensor":
			_cfg_box.add_child(_row("Zählt:", _filter_option(cfg.get("was", ""), false, func(v): cfg.was = v; _send_cfg(cfg, 0))))
			var mo := OptionButton.new()
			mo.add_item("an ab")
			mo.add_item("an unter")
			mo.selected = 0 if cfg.get("mehr", true) else 1
			mo.item_selected.connect(func(i): cfg.mehr = i == 0; _send_cfg(cfg, 0))
			var mr := HBoxContainer.new()
			mr.add_child(mo)
			mr.add_child(_spin(0, 100000, int(cfg.get("ab", 500)), func(v): cfg.ab = int(v); _send_cfg(cfg, 0)))
			_cfg_box.add_child(_row("Schaltet", mr))
			_cfg_box.add_child(_row("Funkfarbe:", _farbwahl(int(cfg.get("kanal", 1)), func(v): cfg.kanal = v; _send_cfg(cfg, 0))))
		"schalter":
			_cfg_box.add_child(_button("Ausschalten" if cfg.get("an", false) else "Einschalten", func(): cfg.an = not cfg.get("an", false); _send_cfg(cfg, 0); _reopen()))
			_cfg_box.add_child(_row("Funkfarbe:", _farbwahl(int(cfg.get("kanal", 1)), func(v): cfg.kanal = v; _send_cfg(cfg, 0))))
		"bahnhof":
			var na := LineEdit.new()
			na.text = str(cfg.get("name", ""))
			na.placeholder_text = game.zug.name_von(m)
			na.max_length = 24
			na.custom_minimum_size.x = 180
			na.text_submitted.connect(func(_v): na.release_focus())
			na.focus_exited.connect(func():
				if na.text != str(cfg.get("name", "")) and config_id == id:
					cfg.name = na.text
					_send_cfg(cfg, 0))
			mehr.add_child(_row("Name:", na))
			_cfg_box.add_child(_button("Lädt auf, umstellen auf Entladen" if cfg.get("auf", true) else "Entlädt, umstellen auf Beladen", func(): cfg.auf = not cfg.get("auf", true); _send_cfg(cfg, 0); _reopen()))
			_cfg_box.add_child(_row("Nur:", _filter_option(cfg.get("filter", ""), false, func(v): cfg.filter = v; _send_cfg(cfg, 0))))
			var zl: Array = game.zug.ziele(id)
			if not zl.is_empty():
				var zt := Label.new()
				zt.text = "Mitfahren nach:"
				_cfg_box.add_child(zt)
				for q in zl:
					_cfg_box.add_child(_button(q[1], func(): game.zug.steig_ein(id, q[0]); close_config()))
		"teleport":
			_cfg_box.add_child(_button("Sendet, umstellen auf Empfangen" if cfg.get("auf", true) else "Empfängt, umstellen auf Senden", func(): cfg.auf = not cfg.get("auf", true); _send_cfg(cfg, 0); _reopen()))
			_cfg_box.add_child(_row("Verbindung:", _farbwahl(int(cfg.get("kanal", 1)), func(v): cfg.kanal = v; _send_cfg(cfg, 0))))
		"rakete":
			if game.sterne.daheim():
				_cfg_box.add_child(_button("Aus der Tasche beladen", func(): _send_cfg({"laden": true}, 0)))
			for o in game.sterne.ziele():
				var pb := _button("Nach Hause fliegen" if o == "heimat" else "Flug %s" % game.sterne.PLANETEN[o].nach, func(): _send_cfg({"flug": o}, 0))
				pb.icon = Icons.art("bau_welt_" + o)
				pb.expand_icon = true
				pb.custom_minimum_size.y = 52
				_cfg_box.add_child(pb)
				if o != "heimat":
					var pl2 := Label.new()
					pl2.text = game.sterne.PLANETEN[o].text
					pl2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					pl2.custom_minimum_size.x = 310
					pl2.add_theme_font_size_override("font_size", 13)
					_cfg_box.add_child(pl2)
		"bossraum":
			_cfg_box.add_child(_button("Zum Übungskampf fordern", func(): _send_cfg({"kampf": true}, 0); close_config()))
			var freunde: Array = game.bosse.freunde()
			if freunde.size() > 1:
				var bo := OptionButton.new()
				for k in freunde:
					bo.add_item(Defs.mobs[k].name)
				bo.selected = freunde.find(str(cfg.get("boss", "")))
				bo.item_selected.connect(func(i): _send_cfg({"boss": freunde[i]}, 0); _reopen())
				_cfg_box.add_child(_row("Hier wohnt:", bo))
			_cfg_box.add_child(_button("Ausgabe-Seite wechseln (jetzt %s)" % ("rechts" if m.dir > 0 else "links"), func(): _send_cfg({}, -m.dir); _reopen()))
		"fracht":
			_cfg_box.add_child(_button("Sendet, umstellen auf Empfangen" if cfg.get("auf", true) else "Empfängt, umstellen auf Senden", func(): cfg.auf = not cfg.get("auf", true); _send_cfg(cfg, 0); _reopen()))
			var fo := OptionButton.new()
			var orte: Array = game.sterne.PLANETEN.keys().filter(func(o): return o != game.sterne.ort)
			for o in orte:
				fo.add_item(game.sterne.name_von(o))
			fo.selected = maxi(0, orte.find(str(cfg.get("ort", ""))))
			fo.item_selected.connect(func(i): cfg.ort = orte[i]; _send_cfg(cfg, 0))
			_cfg_box.add_child(_row("Nach:" if cfg.get("auf", true) else "Von:", fo))
			if not cfg.get("auf", true):
				_cfg_box.add_child(_button("Ausgabe-Seite wechseln (jetzt %s)" % ("rechts" if m.dir > 0 else "links"), func(): _send_cfg({}, -m.dir); _reopen()))
		"rampe":
			_cfg_box.add_child(_button("Sonde starten", func(): _send_cfg({"start": true}, 0)))
			_cfg_box.add_child(_button("Ausgabe-Seite wechseln (jetzt %s)" % ("rechts" if m.dir > 0 else "links"), func(): _send_cfg({}, -m.dir); _reopen()))
			var au := CheckBox.new()
			au.text = "Startet von selbst, sobald sie fertig ist"
			au.focus_mode = Control.FOCUS_NONE
			au.button_pressed = cfg.get("auto", false)
			au.toggled.connect(func(v): cfg.auto = v; _send_cfg(cfg, 0))
			_cfg_box.add_child(au)
		"prozessor":
			var ro := OptionButton.new()
			var rk: Array = [""]
			ro.add_item("Automatisch")
			for r in Defs.recipes:
				if r.machine == m.type:
					for k in r.out:
						if not rk.has(Defs.mat_key(k)):
							rk.append(Defs.mat_key(k))
							ro.add_icon_item(Icons.mat(k), Defs.mat_name(k))
			ro.selected = maxi(0, rk.find(str(cfg.get("rezept", ""))))
			ro.item_selected.connect(func(i): cfg.rezept = rk[i]; _send_cfg(cfg, 0))
			_cfg_box.add_child(_row("Macht nur:", ro))
			var rl := Label.new()
			var lines: Array = []
			for r in Defs.recipes:
				if r.machine != m.type:
					continue
				var ins: Array = []
				for k in r.in:
					ins.append("%d %s" % [r.in[k], Defs.mat_name(k)])
				var outs2: Array = []
				for k in r.out:
					outs2.append("%d %s" % [r.out[k], Defs.mat_name(k)])
				lines.append("%s → %s" % [" + ".join(ins), " + ".join(outs2)])
			if d.has("fuel"):
				lines.append("Brennstoff: %s (reicht für %d Vorgänge)" % [Defs.mat_name(Defs.mid(d.fuel)), int(d.get("fuel_ops", 6))])
			rl.text = "\n".join(lines)
			_cfg_box.add_child(rl)
	if m.beh in game.strom.HOERT and (game.unlocked.has("schalter") or int(cfg.get("sig", 0)) != 0):
		var so := OptionButton.new()
		var werte: Array = [0]
		so.add_item("Läuft immer")
		for k in range(1, 7):
			for s in [k, -k]:
				so.add_icon_item(_farbbild(k), "Nur bei %s %s" % [game.strom.FARBEN[k - 1][0], "an" if s > 0 else "aus"])
				werte.append(s)
		so.selected = maxi(0, werte.find(int(cfg.get("sig", 0))))
		so.focus_mode = Control.FOCUS_NONE
		so.item_selected.connect(func(i): cfg.sig = werte[i]; _send_cfg(cfg, 0))
		mehr.add_child(_row("Funkfarbe:", so))
	if game.CFG_KEYS.has(m.beh):
		var tip := Label.new()
		tip.text = "V merkt Einstellungen, B überträgt sie auf andere."
		tip.add_theme_font_size_override("font_size", 12)
		tip.add_theme_color_override("font_color", Color(0.75, 0.75, 0.75))
		mehr.add_child(tip)
	if mehr.get_child_count() > 0:
		mehr.visible = _mehr_auf
		var mk := _button("Weniger" if _mehr_auf else "Mehr", func(): pass)
		mk.pressed.connect(func():
			_mehr_auf = not _mehr_auf
			mehr.visible = _mehr_auf
			mk.text = "Weniger" if _mehr_auf else "Mehr"
			_cfg_panel.reset_size())
		_cfg_box.add_child(mk)
		_cfg_box.add_child(mehr)
	else:
		mehr.free()
	_cfg_live = _rich(Vector2(310, 10))
	_cfg_box.add_child(_cfg_live)
	_cfg_box.add_child(_button("Schließen (Esc)", close_config))
	_cfg_panel.visible = true
	_update_cfg_live()


func _farbbild(k: int) -> Texture2D:
	var img := Image.create(14, 14, false, Image.FORMAT_RGBA8)
	img.fill(game.strom.FARBEN[k - 1][1])
	return ImageTexture.create_from_image(img)


func _farbwahl(jetzt: int, cb: Callable) -> OptionButton:
	var o := OptionButton.new()
	for k in range(1, 7):
		o.add_icon_item(_farbbild(k), game.strom.FARBEN[k - 1][0])
	o.selected = clampi(jetzt, 1, 6) - 1
	o.focus_mode = Control.FOCUS_NONE
	o.item_selected.connect(func(i): cb.call(i + 1))
	return o


func _reopen() -> void:
	# kurz warten, bis die Änderung zurück ist
	await get_tree().create_timer(0.15).timeout
	if config_id != 0:
		open_config(config_id)


func _send_cfg(cfg: Dictionary, dir: int) -> void:
	game._send("req_config", [config_id, cfg, dir])


func _update_cfg_live() -> void:
	var m: Dictionary = game.machines.list.get(config_id, {})
	if m.is_empty():
		close_config()
		return
	var warn: int = int(m.get("warn", 0))
	var alarm := "[color=#ff8a7a]⚠ %s[/color]\n" % game.machines.WARN_TEXT[warn] if warn > 0 else ""
	if m.beh == "lager":
		_cfg_live.text = alarm + "[b]%d / %d[/b]" % [int(m.n), game.machines.buffer(m, 3000)]
		return
	var t := alarm + "[b]Inhalt[/b] (%d)\n" % int(m.n)
	for k in m.buf:
		t += "[color=#%s]■[/color] %s %d\n" % [_hex(k), Defs.mat_name(k), int(m.buf[k])]
	if not m.out.is_empty():
		t += "[b]Fertig[/b]\n"
		for k in m.out:
			t += "[color=#%s]■[/color] %s %d\n" % [_hex(k), Defs.mat_name(k), int(m.out[k])]
	if m.beh == "prozessor":
		t += "Arbeitet …" if int(m.prog) > 0 else "wartet auf Material"
		if Defs.machines[m.type].has("fuel"):
			t += " · Glut: %d" % int(m.fuel)
	var md: Dictionary = Defs.machines[m.type]
	if m.beh == "rohr" or m.beh == "pumpe":
		t = alarm + ("Im Netz: %s, %d %% voll" % [Defs.mat_name(int(m.rec)), int(m.prog)] if int(m.rec) > 0 else "Das Netz ist leer.")
	if md.has("liefert"):
		t = (t + "\n\n" if m.beh == "kessel" else alarm) + "Antrieb: %.1f, davon genutzt %.1f\nReicht %d Zellen weit. Angetriebene Maschinen laufen bis doppelt so schnell." % [float(m.get("kraft", 0.0)), float(m.get("belegt", 0.0)), int(md.reichweite)]
	if m.beh == "faeller":
		t += "\nDünger: %d Asche (10 je Baum, wächst dann doppelt so schnell)" % int(m.fuel)
	if m.beh in ["mast", "generator", "speicher"]:
		t = alarm + game.strom.text(m.id)
	elif m.beh == "sensor":
		t = "Zählt gerade %d, also %s." % [int(m.n), "an" if int(m.prog) > 0 else "aus"]
	elif m.beh == "rampe":
		t = alarm + game.mana.rampe_text(m)
	elif m.beh == "rakete":
		t = alarm + game.sterne.rakete_text(m)
	elif m.beh == "bossraum":
		t = alarm + game.bosse.raum_text(m)
	elif m.beh == "fracht":
		t += game.sterne.fracht_text(m)
	elif m.beh == "heizung":
		t = alarm + ("Wärmt %d Zellen weit und taut Eis und Schnee dicht um sich herum auf." % int(game.sterne.WARM.heizung) if game.world.frost else "Hier ist es warm genug. Gebraucht wird sie auf Frostling.")
	elif m.beh == "schalter":
		t = "Steht auf %s." % ("an" if m.cfg.get("an", false) else "aus")
	elif m.beh == "bahnhof":
		var z: Dictionary = m.get("zug", {})
		if m.cfg.get("auf", true):
			t += "Wagen: %d / %d geladen, %s" % [int(m.on), game.zug.PLATZ, ["belädt", "unterwegs", "entlädt", "auf dem Rückweg"][int(z.get("st", 0))]]
	if int(m.get("sg", 0)) > 0:
		t += "\n[color=#ff9aa2]Versiegelt. Jede Änderung öffnet das Werk wieder.[/color]"
	if int(m.cfg.get("sig", 0)) != 0 and not game.strom.darf(m):
		t += "\n[color=#ffd84a]Steht: Die Funkfarbe schaltet sie gerade ab.[/color]"
	if md.has("kraft") and game.antrieb.neu():
		t += "\nAntrieb: %d %%" % roundi(float(m.get("kraft", 0.0)) * 100.0)
	var ra: Array = game.fabrik.raten.get(m.id, [])
	if not ra.is_empty():
		t += "\n[color=#befffa]%d pro Minute%s[/color]" % [roundi(ra[0]), " · Auslastung %d %%" % roundi(ra[1] * 100.0) if ra[1] >= 0.0 else ""]
	if m.beh == "ziel":
		t = "[b]Vorrat: %d / %d[/b]\n" % [int(m.n), game.machines.buffer(m, 10000)] + ("Was vom Band kommt und oben rechts steht, zählt als Lieferung. Alles andere kommt nur in den Vorrat." if game.quests.neu() else "Alles, was hineinfällt, zählt (oben rechts).")
	_cfg_live.text = t




## Knopf nur mit Bild (Name als Tooltip); an = hervorgehoben
func _icon_btn(tex: Texture2D, tip: String, an: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.icon = tex
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(40, 40)
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	if an:
		b.toggle_mode = true
		b.button_pressed = true
	b.pressed.connect(cb)
	return b


func _row(label: String, c: Control) -> HBoxContainer:
	var hb := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 150
	hb.add_child(l)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(c)
	return hb


func _filter_option(current: String, with_rest: bool, cb: Callable) -> OptionButton:
	var ob := OptionButton.new()
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var keys: Array = [""]
	ob.add_item("Alles")
	if with_rest:
		ob.add_item("Rest")
		ob.set_item_tooltip(1, "Alles, was keinen eigenen Ausgang hat")
		ob.add_item("Nichts (Ausgang zu)")
		keys.append_array(["*rest", "*aus"])
	for id in Defs.item_ids():
		ob.add_icon_item(Icons.mat(id), Defs.mat_name(id))
		keys.append(Defs.mat_key(id))
	ob.selected = maxi(0, keys.find(current))
	ob.item_selected.connect(func(i): cb.call(keys[i]))
	return ob


func _spin(lo: int, hi: int, v: int, cb: Callable) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.value = v
	s.value_changed.connect(cb)
	return s


func _slider(lo: int, hi: int, v: int, cb: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 1
	s.value = v
	s.custom_minimum_size.x = 300
	s.value_changed.connect(cb)
	return s


## Mana, Erfahrung, Stufe und laufende Wirkungen unter dem Lebensbalken
func _update_held() -> void:
	var h: Node = game.held
	var m: Dictionary = h.mein
	var frei: bool = h.mein_frei()
	_mana_bar.get_parent().visible = frei and not schlank
	if frei:
		_mana_bar.max_value = maxf(1.0, float(m.get("mana_max", 1)))
		_mana_bar.value = float(m.get("mana", 0))
		_mana_label.text = "%d / %d Mana" % [int(m.get("mana", 0)), int(m.get("mana_max", 0))]
	var bis := int(m.get("bis", 0))
	_xp_bar.max_value = maxi(1, bis)
	_xp_bar.value = int(m.get("in", 0)) if bis > 0 else 1
	_xp_bar.tooltip_text = "Erfahrung: %d / %d bis Stufe %d" % [int(m.get("in", 0)), bis, int(m.get("stufe", 1)) + 1] if bis > 0 else "Höchste Stufe erreicht"
	var pkt := int(m.get("punkte", 0))
	_stufe_label.text = str(int(m.get("stufe", 1))) + ("+" if pkt > 0 else "")
	_stufe_label.tooltip_text = "Stufe %d%s · C öffnet die Fähigkeiten" % [int(m.get("stufe", 1)), " · %d freie Punkte" % pkt if pkt > 0 else ""]
	var bs: Array = h.meine_buffs()
	_buff_label.visible = not bs.is_empty() and not schlank
	if not bs.is_empty():
		_buff_label.text = "  ".join(bs.map(func(b): return "%s %d s" % [b[0], ceili(b[1])]))
