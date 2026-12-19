extends Node
## Musik und Klänge der Oberfläche (klang/*.ogg aus tools/grafik/klang.py). Hängt an Net (Net.klang), läuft also über
## Szenenwechsel hinweg. Jeder Knopf klingt von selbst: Holz, Metall oder Kristall, je nach Zeitalter.
const Style := preload("res://scripts/style.gd")

var laut_musik := 0.6
var laut_klang := 0.7
var _musik: AudioStreamPlayer
var _mana: AudioStreamPlayer       # zweite Spur: Glocken und Chor für die späten Zeitalter
var _spieler: Array = []
var _ziel := 0.0
var _jetzt := 0.0
var _letzter := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var c := ConfigFile.new()
	c.load("user://settings.cfg")
	laut_musik = float(c.get_value("ton", "musik", laut_musik))
	laut_klang = float(c.get_value("ton", "klang", laut_klang))
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_spieler.append(p)
	get_tree().node_added.connect(_neu)


func _neu(n: Node) -> void:
	if n is BaseButton:
		n.pressed.connect(spiele.bind("klick"))
		n.mouse_entered.connect(func():
			if not n.disabled:
				spiele("hover"))


func spiele(was: String, laut: float = 1.0) -> void:
	if laut_klang <= 0.0 or DisplayServer.get_name() == "headless":
		return
	if was == "hover" and Time.get_ticks_msec() - _letzter < 45:
		return
	_letzter = Time.get_ticks_msec()
	var n := was + "_%d" % (Style.look / 2) if was in ["klick", "hover"] else was
	var s: AudioStream = load("res://klang/%s.ogg" % n)
	for p in _spieler:
		if not p.playing:
			p.stream = s
			p.volume_db = linear_to_db(laut_klang * laut)
			p.pitch_scale = randf_range(0.96, 1.05) if was in ["klick", "hover"] else 1.0
			p.play()
			return


## Menümusik ein- oder ausblenden
func musik(an: bool) -> void:
	_ziel = 1.0 if an else 0.0
	if an and _musik == null and DisplayServer.get_name() != "headless":
		_musik = AudioStreamPlayer.new()
		_mana = AudioStreamPlayer.new()
		for q in [[_musik, "musik"], [_mana, "musik_mana"]]:
			var s: AudioStreamOggVorbis = load("res://klang/%s.ogg" % q[1])
			s.loop = true
			q[0].stream = s
			q[0].volume_db = -80.0
			add_child(q[0])
		_musik.play()
		_mana.play()


func _process(dt: float) -> void:
	if _musik == null:
		return
	_jetzt = move_toward(_jetzt, _ziel, dt / 1.6)
	if _jetzt <= 0.0 and _ziel <= 0.0:
		_musik.queue_free()
		_mana.queue_free()
		_musik = null
		return
	var g := _jetzt * laut_musik * 0.7
	_musik.volume_db = linear_to_db(maxf(g, 0.0001))
	var m: float = [0.0, 0.0, 0.12, 0.35, 0.8, 1.0][Style.look]
	_mana.volume_db = move_toward(_mana.volume_db, linear_to_db(maxf(g * m, 0.0001)), dt * 60.0)
