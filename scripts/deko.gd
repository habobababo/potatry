extends Node2D
## Bewuchs und Steine: Gras, Blumen, Pilze, Farne, Tropfsteine, Ranken, Kristalle (Bilder: grafik/deko.png aus tools/grafik/deko.py).
## Reine Zierde, liegt hinter Gelände und Figuren und steht nicht im Spielstand. Wo was wächst, hängt nur am Ort und am
## gewachsenen Boden darunter, darum sehen alle Mitspieler dasselbe. Neu gerechnet wird nur, wo sich das Gelände ändert.

const WorldGen := preload("res://scripts/worldgen.gd")
const BILD := preload("res://grafik/deko.png")
const FELD := 128.0
const G := 32.0               # Größe eines Feldes in Spielpixeln
const BLOCK := 32             # Zellen je Zeichenblock (= Chunk der Welt)
const ZEIT := 2500             # so viele Mikrosekunden darf das Nachrechnen je Bild dauern

## Feld, Häufigkeit, kleinste und größte Größe, nötiger Platz in Zellen
const WIESE := [[0, 26, 0.6, 1.0, 3], [1, 5, 0.6, 0.85, 4], [2, 4, 0.6, 0.85, 4], [3, 5, 0.6, 0.85, 4], [4, 4, 0.8, 1.2, 5], [5, 3, 0.6, 0.9, 5], [6, 2, 0.6, 0.85, 4], [24, 2, 0.5, 0.9, 3]]
const OBEN := {
	"eis": [[15, 14, 0.5, 0.9, 4], [29, 3, 0.6, 1.1, 5], [24, 4, 0.5, 0.9, 3]],
	"bambus": [[14, 12, 0.7, 1.1, 6], [0, 18, 0.6, 1.0, 3], [5, 7, 0.6, 0.9, 5], [1, 3, 0.6, 0.8, 4], [25, 3, 0.6, 1.0, 4]],
	"dschungel": [[11, 12, 0.7, 1.2, 6], [12, 12, 0.7, 1.15, 6], [13, 4, 0.7, 1.0, 6], [23, 7, 0.8, 1.3, 5], [0, 12, 0.6, 0.9, 3]],
	"wiese": WIESE,
	"savanne": [[7, 26, 0.6, 1.05, 4], [8, 7, 0.7, 1.1, 5], [31, 3, 0.5, 0.9, 3]],
	"wueste": [[9, 4, 0.7, 1.1, 5], [10, 4, 0.6, 1.0, 4], [31, 5, 0.5, 1.0, 3], [7, 2, 0.5, 0.7, 4]],
}
const FELSIG := [[24, 8, 0.5, 0.9, 3], [25, 5, 0.5, 0.9, 4], [0, 5, 0.5, 0.7, 3]]
const MOND := [[30, 9, 0.5, 1.2, 4], [28, 2, 0.6, 1.0, 4]]
const FROST := [[15, 12, 0.5, 0.9, 4], [29, 7, 0.6, 1.2, 5]]
## Höhlen je Schicht: Boden und Decke
const BODEN := [
	[[16, 8, 0.6, 1.0, 4], [5, 5, 0.5, 0.8, 4], [26, 6, 0.6, 1.2, 6], [24, 6, 0.5, 1.0, 3], [25, 5, 0.6, 1.0, 4], [20, 12, 0.5, 0.8, 3]],
	[[17, 10, 0.6, 1.1, 5], [19, 10, 0.6, 1.0, 4], [26, 7, 0.7, 1.3, 6], [27, 2, 0.6, 1.0, 5], [25, 6, 0.6, 1.1, 4]],
	[[18, 10, 0.6, 1.15, 5], [22, 10, 0.6, 1.0, 4], [26, 8, 0.7, 1.4, 6], [28, 4, 0.6, 1.1, 5], [25, 6, 0.6, 1.1, 4]],
]
const DECKE := [
	[[32, 6, 0.6, 1.1, 7], [33, 6, 0.6, 1.1, 7], [34, 9, 0.6, 1.1, 9], [35, 8, 0.6, 1.0, 8]],
	[[32, 8, 0.6, 1.2, 8], [33, 8, 0.6, 1.2, 8], [36, 12, 0.7, 1.2, 9]],
	[[32, 9, 0.7, 1.3, 8], [33, 9, 0.7, 1.3, 8], [38, 12, 0.7, 1.2, 9]],
]
const DECKE_EIS := [[37, 22, 0.6, 1.2, 7]]
const SHADER := "shader_type canvas_item;
varying float ort;
void vertex() { ort = VERTEX.x; }
void fragment() {
	// Pflanzen (Zeilen 0-2) wiegen im Wind, hängende Ranken nur ganz leicht
	vec2 f = UV * vec2(8.0, 5.0), c = floor(f), l = fract(f);
	float h = c.y < 2.5 ? 1.0 - l.y : (c.y > 3.5 && c.x > 1.5 ? l.y * 0.4 : 0.0);
	l.x = clamp(l.x + sin(TIME * 1.4 + ort * 0.06) * h * h * 0.05, 0.004, 0.996);
	COLOR = COLOR * texture(TEXTURE, (c + l) / vec2(8.0, 5.0));
}
"

var game
var _offen := PackedByteArray()
var _bloecke := {}


func _ready() -> void:
	z_index = -1
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_d: float) -> void:
	var w: Node2D = game.world
	if game.surf.size() != w.W or _offen.size() != w.CW * w.CH:
		return
	var mitte: Vector2 = game.cam.get_screen_center_position() / (2.0 * BLOCK)
	var halb: Vector2 = get_viewport_rect().size / (game.zoom * 4.0 * BLOCK) + Vector2.ONE
	var ende := Time.get_ticks_usec() + ZEIT
	for cy in range(maxi(0, int(mitte.y - halb.y)), mini(w.CH, int(mitte.y + halb.y) + 1)):
		for cx in range(maxi(0, int(mitte.x - halb.x)), mini(w.CW, int(mitte.x + halb.x) + 1)):
			if _offen[cy * w.CW + cx] == 0:
				continue
			_offen[cy * w.CW + cx] = 0
			_baue(cx, cy)
			if Time.get_ticks_usec() > ende:
				return


## Meldung der Welt: in diesen Blöcken hat sich etwas geändert
func geaendert(dirty: PackedByteArray) -> void:
	if _offen.size() != dirty.size():
		_offen.resize(dirty.size())
		_offen.fill(1)
		for b in _bloecke.values():
			b.queue_free()
		_bloecke.clear()
		return
	var i := dirty.find(1)
	while i >= 0:
		_offen[i] = 1
		# der Block darüber hängt am Boden der ersten Zeile
		if i >= game.world.CW:
			_offen[i - game.world.CW] = 1
		i = dirty.find(1, i + 1)


## Was wächst hier? Drei Arten Bewuchs auf drei oder fünf Schichten verteilt
func _bewuchs_schicht(x: int, y: int) -> int:
	var L: int = WorldGen.schicht(x, y)
	return L if game.map_version == 3 else [0, 1, 1, 2, 2][L]


static func _zufall(x: int, y: int, s: int) -> int:
	var h := (x * 374761393 + y * 668265263 + s * 982451653) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return (h ^ (h >> 16)) & 0xffff


func _baue(cx: int, cy: int) -> void:
	var w: Node2D = game.world
	var cells: PackedByteArray = w.cells
	var ww: int = w.W
	var wh: int = w.H
	var liste: Array = []
	for y in range(maxi(2, cy * BLOCK), mini(wh - 4, (cy + 1) * BLOCK)):
		for x in range(maxi(3, cx * BLOCK), mini(ww - 3, (cx + 1) * BLOCK)):
			var i := y * ww + x
			if cells[i] != 0:
				continue
			var boden := cells[i + ww] >= 128
			if not boden and cells[i - ww] < 128:
				continue
			_waehle(liste, cells, ww, wh, x, y, boden)
	var b: Node2D = _bloecke.get(cy * w.CW + cx)
	if liste.is_empty():
		if b:
			b.queue_free()
			_bloecke.erase(cy * w.CW + cx)
		return
	if b == null:
		b = Node2D.new()
		b.material = _stoff()
		b.draw.connect(_zeichne.bind(b))
		add_child(b)
		_bloecke[cy * w.CW + cx] = b
	if not b.has_meta("liste") or b.get_meta("liste") != liste:
		b.set_meta("liste", liste)
		b.queue_redraw()


var _mat: ShaderMaterial
func _stoff() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = Shader.new()
		_mat.shader.code = SHADER
	return _mat


func _waehle(liste: Array, cells: PackedByteArray, ww: int, wh: int, x: int, y: int, boden: bool) -> void:
	var r := _zufall(x, y, 1 if boden else 2) % 1000
	if r > (430 if boden else 160):          # die meisten Stellen bleiben frei
		return
	var s: int = game.surf[x]
	var dy := 1 if boden else -1
	var stoff := cells[(y + dy) * ww + x] & 127
	var art := Defs.bewuchs(stoff)
	if art < 0:
		return
	var tabelle: Array
	var frost: bool = game.world.frost
	var mond: bool = game.world.leicht
	var biom := WorldGen.biome_key(x, game.map_version)
	if y < s + 7 and y > s - 40:
		if not boden:
			return
		tabelle = MOND if mond else FROST if frost else OBEN[biom] if art < 2 else FELSIG
	else:
		if y < s:
			return
		if mond or frost:
			if not boden:
				tabelle = DECKE_EIS if frost else [[33, 10, 0.6, 1.1, 7]]
			else:
				tabelle = MOND if mond else FROST
		else:
			var t := _bewuchs_schicht(x, y) if game.map_version in [3, 4] else clampi((y - s) * 3 / maxi(1, wh - s), 0, 2)
			tabelle = BODEN[t] if boden else (DECKE_EIS if biom == "eis" and y < s + 130 else DECKE[t])
	# gewichtet auswählen; die Summe der Gewichte bestimmt, wie dicht es wächst
	var z := _zufall(x, y, 3) % 100
	var wahl: Array = []
	for e in tabelle:
		z -= int(e[1])
		if z < 0:
			wahl = e
			break
	if wahl.is_empty():
		return
	# am Hang und an Kanten nichts: Boden muss links und rechts auch da sein
	for dx in [-1, 1]:
		if cells[(y + dy) * ww + x + dx] < 128 and cells[(y + dy * 2) * ww + x + dx] < 128:
			return
	var g := lerpf(float(wahl[2]), float(wahl[3]), (_zufall(x, y, 4) % 100) / 100.0)
	for k in range(1, int(wahl[4])):
		var yy := y - k * dy
		if yy < 1 or yy >= wh or cells[yy * ww + x] != 0:
			return
	liste.append([int(wahl[0]), x, y, g, _zufall(x, y, 5) % 2 == 0, stoff])


func _zeichne(b: Node2D) -> void:
	for e in b.get_meta("liste"):
		var gr := G * float(e[3])
		var feld := Rect2((int(e[0]) % 8) * FELD, (int(e[0]) / 8) * FELD, FELD, FELD)
		var haengt: bool = int(e[0]) >= 32
		var px := float(e[1]) * 2.0 + 1.0
		# Ansatz steckt ein Stück im Boden: im Bild liegt er ein Zwölftel vom Rand
		var py := float(e[2]) * 2.0 - gr / 12.0 - 1.0 if haengt else (float(e[2]) + 1.0) * 2.0 - gr + gr / 12.0 + 0.6
		var ziel := Rect2(px - gr * 0.5, py, gr, gr)
		if e[4]:
			ziel.size.x = -gr
		# Steine und Tropfsteine in der Farbe des Felses der Schicht
		var f := Color.WHITE
		if int(e[0]) in [24, 25, 26, 32, 33] and game.map_version in [3, 4]:
			f = [Color(0.95, 0.88, 0.86), Color(0.72, 0.84, 0.98), Color(0.84, 0.7, 0.95), Color(0.95, 0.66, 0.56), Color(0.75, 0.62, 0.95)][WorldGen.schicht(e[1], e[2])]
		b.draw_texture_rect_region(BILD, ziel, feld, f)
