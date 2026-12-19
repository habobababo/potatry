extends CanvasLayer
## Ladebildschirm: Szenenbild des Zeitalters, Fortschritt und ein Tipp. Hängt an Net (Net.lade), überlebt also den
## Szenenwechsel. Reihenfolge: zeige() -> schritt() … -> fertig(); weg() bricht ohne Überblenden ab.
const Style := preload("res://scripts/style.gd")
const Funken := preload("res://scripts/funken.gd")

const TIPPS := [
	"Abgebautes bleibt liegen. Halte E, um es einzusammeln, oder lass es gleich aufs Band fallen.",
	"Mit der rechten Maustaste schießt du Wurzeln. Bis zu drei halten dich gleichzeitig.",
	"Mittelklick auf eine Maschine baut sie samt ihren Einstellungen nach.",
	"V merkt sich Einstellungen, mit gehaltenem B überträgst du sie auf andere Maschinen.",
	"Halte Alt, um zu sehen, was deine Fabrik pro Minute schafft und wo es klemmt.",
	"Ein Bohrer über einer Ader versiegt nie. Ohne Ader ist das Loch irgendwann leer.",
	"L blendet das Bauraster ein. Solange es an ist, rastet beim Bauen alles ein.",
	"Strg+Z nimmt den letzten Bau zurück, Strg+Y stellt ihn wieder her.",
	"Nachts kommen die Tomaten. Ein Bett lässt dich die Nacht überspringen.",
	"Gefällte Bäume wachsen aus ihrem Stumpf nach. Lass ihn stehen.",
	"Ofenkartoffeln heilen mehr als Tomaten. H isst, was du dabeihast.",
	"Mit N speicherst du Baupläne und setzt ganze Anlagen auf einmal.",
	"Ist die Mutterpotato voll, vernichtet sie den Rest. Deine Bänder stocken also nie.",
	"K öffnet das Lexikon: Dort steht, woraus etwas entsteht und wo du es findest.",
	"Truhen in der Tiefe sind bewacht. Je tiefer, desto besser die Beute.",
	"Truhen enthalten auch Waffen und Tränke. Findest du eine Waffe doppelt, wird sie stärker.",
	"Besiegt ihr den ersten Boss, erwacht das Mana in euch. C öffnet deine Fähigkeiten.",
	"Jede Figur hat ihren eigenen Fähigkeitsbaum. Die Punkte gelten für alle.",
	"Tränke trinkst du über die Leiste. Gebraut werden sie an der Werkbank.",
]

var _wurzel: Control
var _bild: ColorRect
var _funken: Control
var _titel: Label
var _zeit: Label
var _text: Label
var _tipp: Label
var _balken: ProgressBar
var _ziel := 0.0
var _t := 0.0
var _tipp_t := 0.0
var _tipp_i := 0
var _blende := 0.0
var _an := false


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_wurzel = Control.new()
	_wurzel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wurzel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_wurzel)


func aktiv() -> bool:
	return _an


func _baue() -> void:
	for c in _wurzel.get_children():
		_wurzel.remove_child(c)
		c.queue_free()
	_wurzel.theme = Style.theme()
	_bild = ColorRect.new()
	_bild.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = load("res://grafik/buehne.gdshader")
	m.set_shader_parameter("bild", load("res://grafik/laden_%d.webp" % Style.look))
	var leer := GradientTexture1D.new()
	leer.gradient = Gradient.new()
	leer.gradient.colors = PackedColorArray([Color(0.25, 0, 0), Color(0.25, 0, 0)])
	m.set_shader_parameter("tiefe", leer)
	_bild.material = m
	_wurzel.add_child(_bild)
	_funken = Funken.new()
	_wurzel.add_child(_funken)
	# dunkler Verlauf unten, darauf Schrift und Balken
	var sch := TextureRect.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(Style.BASALT.darkened(0.5), 0.0), Color(Style.BASALT.darkened(0.5), 0.62), Color(Style.BASALT.darkened(0.6), 0.96)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_to = Vector2(0, 1)
	sch.texture = gt
	sch.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sch.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	sch.offset_top = -330
	_wurzel.add_child(sch)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	v.offset_left = 70
	v.offset_right = -70
	v.offset_bottom = -42
	v.grow_vertical = Control.GROW_DIRECTION_BEGIN
	v.add_theme_constant_override("separation", 7)
	_wurzel.add_child(v)
	_zeit = Label.new()
	_zeit.text = str(Style.ZEITALTER[Style.look].name)
	Style.titel(_zeit, 22)
	v.add_child(_zeit)
	_titel = Label.new()
	Style.titel(_titel, 54, Style.TEXT)
	v.add_child(_titel)
	_tipp = Label.new()
	_tipp.add_theme_font_size_override("font_size", 18)
	_tipp.add_theme_color_override("font_color", Color(Style.TEXT, 0.9))
	_tipp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_tipp)
	var ab := Control.new()
	ab.custom_minimum_size.y = 8
	v.add_child(ab)
	_balken = ProgressBar.new()
	_balken.custom_minimum_size = Vector2(0, 24)
	_balken.show_percentage = false
	_balken.max_value = 1.0
	_balken.step = 0.0
	Style.balken(_balken, Color(Style.funke()).lerp(Style.MANA, 0.45))
	v.add_child(_balken)
	_text = Label.new()
	_text.add_theme_font_size_override("font_size", 15)
	_text.add_theme_color_override("font_color", Color(Style.TEXT, 0.7))
	v.add_child(_text)
	for c in _wurzel.find_children("*", "Control", true, false):
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE


func zeige(titel: String, look: int = -1) -> void:
	if look >= 0 and look != Style.look:
		Style.setze(look)
	scale = Vector2.ONE
	_wurzel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_skaliere()
	_baue()
	_titel.text = titel
	_text.text = ""
	_ziel = 0.0
	_tipp_i = randi() % TIPPS.size()
	_tipp_t = 0.0
	_naechster_tipp()
	_an = true
	visible = true
	_blende = 0.0
	_wurzel.modulate.a = 0.0


## Was gerade passiert und wie weit es ist (0..1)
func schritt(text: String, anteil: float) -> void:
	if _an:
		_text.text = text
		_ziel = maxf(_ziel, anteil)
		# Test: --ladefoto=PFAD speichert ein Bild des Ladebilds, sobald die Welt erzeugt wird
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--ladefoto=") and anteil >= 0.3 and anteil < 0.5:
				await get_tree().create_timer(0.6).timeout
				get_viewport().get_texture().get_image().save_png(arg.substr(11))


func fertig() -> void:
	# das Spiel rechnet in echten Bildpunkten; das ausblendende Ladebild behält seine Größe
	var w := get_window()
	var f := w.content_scale_factor
	w.content_scale_factor = Defs.ui_f        # Oberfläche im Spiel: so groß wie in den Optionen gewählt
	scale = Vector2(f, f) / Defs.ui_f
	_wurzel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_wurzel.size = Vector2(w.size) / f
	if _an:
		schritt("Bereit", 1.0)
		_an = false


func weg() -> void:
	_an = false
	_blende = 0.0
	visible = false


## Menü und Ladebild sind für 900 Zeilen gebaut und wachsen mit dem Fenster, das Spiel rechnet in echten Bildpunkten
func _skaliere() -> void:
	var w := get_window()
	var s := Vector2(w.size)
	w.content_scale_factor = clampf(minf(s.x / 1600.0, s.y / 900.0), 0.7, 3.0) * Defs.ui_f


func _naechster_tipp() -> void:
	_tipp_i = (_tipp_i + 1) % TIPPS.size()
	_tipp.text = TIPPS[_tipp_i]


func _process(dt: float) -> void:
	if not visible:
		return
	dt = minf(dt, 0.1)
	_t += dt
	_blende = move_toward(_blende, 1.0 if _an else 0.0, dt / (0.35 if _an else 0.7))
	_wurzel.modulate.a = smoothstep(0.0, 1.0, _blende)
	if not _an and _blende <= 0.0:
		visible = false
		return
	_balken.value = lerpf(_balken.value, _ziel, 1.0 - exp(-dt * 6.0))
	_bild.material.set_shader_parameter("groesse", _wurzel.size)
	_bild.material.set_shader_parameter("zoom", 1.04 + 0.05 * (1.0 - exp(-_t * 0.05)))
	_bild.material.set_shader_parameter("blick", Vector2(sin(_t * 0.2), cos(_t * 0.16)) * 0.0)
	_tipp_t += dt
	_tipp.modulate.a = smoothstep(0.0, 0.5, _tipp_t) * (1.0 - smoothstep(6.5, 7.0, _tipp_t))
	if _tipp_t > 7.0:
		_tipp_t = 0.0
		_naechster_tipp()
