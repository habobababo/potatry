extends RefCounted
## Steckbrief je Spielstand für das Hauptmenü: <name>.json (Stufe, Tag, Spielzeit) und <name>.webp (Vorschaubild) neben
## der Welt. Fehlt er (Welten bis 1.2), wird er einmal aus dem Spielstand gelesen.
const GameScript := preload("res://scripts/game.gd")
const Style := preload("res://scripts/style.gd")
const FORTSCHRITT := "user://fortschritt.cfg"


static func schreibe(name: String, d: Dictionary) -> Dictionary:
	var evo: Array = d.get("evo", [1, 2, 0])
	var i := {"name": name, "tier": int(d.get("tier", 0)), "regeln": int(evo[0]), "naechte": int(d.get("nights", 0)),
		"zeit": float(d.get("play_t", 0.0)), "gespeichert": str(d.get("saved", "")), "version": str(d.get("version", ""))}
	var f := FileAccess.open(GameScript.SAVE_DIR + name + ".json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(i))
	return i


static func info(name: String) -> Dictionary:
	var p := GameScript.SAVE_DIR + name
	if FileAccess.file_exists(p + ".json"):
		var i = JSON.parse_string(FileAccess.get_file_as_string(p + ".json"))
		if i is Dictionary and i.has("tier"):
			return i
	var f := FileAccess.open(p + GameScript.SAVE_EXT, FileAccess.READ)
	var d = f.get_var() if f else null
	return schreibe(name, d) if d is Dictionary else {"name": name, "tier": 0, "regeln": 5, "naechte": 0, "zeit": 0.0, "gespeichert": ""}


static func look(i: Dictionary) -> int:
	return Style.look_fuer(int(i.tier), int(i.regeln))


## alle Welten, die zuletzt gespielte zuerst
static func alle() -> Array:
	var l: Array = GameScript.list_saves().map(func(n): return info(n))
	l.sort_custom(func(a, b): return str(a.gespeichert) > str(b.gespeichert))
	return l


static func bild(name: String) -> Texture2D:
	var p := GameScript.SAVE_DIR + name + ".webp"
	if not FileAccess.file_exists(p):
		return null
	var img := Image.new()
	return ImageTexture.create_from_image(img) if img.load_webp_from_buffer(FileAccess.get_file_as_bytes(p)) == OK else null


static func bild_sichern(name: String, img: Image) -> void:
	if img == null or img.is_empty():
		return
	var h := int(img.get_width() * 9.0 / 16.0)
	if h < img.get_height():
		img = img.get_region(Rect2i(0, (img.get_height() - h) / 2, img.get_width(), h))
	img.resize(384, 216, Image.INTERPOLATE_LANCZOS)
	img.save_webp(GameScript.SAVE_DIR + name + ".webp", true, 0.8)


static func beschreibung(i: Dictionary) -> String:
	var m := int(float(i.zeit) / 60.0)
	return "%s  ·  Tag %d  ·  %s" % [Style.ZEITALTER[look(i)].name, int(i.naechte) + 1, "%d Std. %d Min." % [m / 60, m % 60] if m >= 60 else "%d Min." % m]


## Höchstes Zeitalter, das hier je erreicht wurde: Danach richtet sich das Hauptmenü
static func hoechster() -> int:
	var c := ConfigFile.new()
	if c.load(FORTSCHRITT) == OK:
		return int(c.get_value("ui", "look", 0))
	var n := 0
	for i in alle():
		n = maxi(n, look(i))
	merke(n)
	return n


static func merke(n: int) -> void:
	var c := ConfigFile.new()
	var neu := c.load(FORTSCHRITT) != OK
	if neu or int(c.get_value("ui", "look", 0)) < n:
		c.set_value("ui", "look", n)
		c.save(FORTSCHRITT)
