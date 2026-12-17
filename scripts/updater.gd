extends Node
## Updater – holt neue Spielversionen von GitHub Releases.
##
## Aufbau: Das Spiel = Engine-Programm (ändert sich selten) + Inhaltspaket (.pck: Skripte, Daten).
## Ein Update ist nur ein neues Inhaltspaket. Es landet in user://updates/ und wird beim Start
## über das mitgelieferte gelegt – keine laufende Datei wird ersetzt, darum klappt das auch unter Windows.
##
## Dieses Skript ist das ERSTE Autoload: Es lädt das Paket, bevor die übrigen Skripte geladen werden.
## Es selbst wird durch ein Update nicht ersetzt – darum klein und stabil halten.
##
## Release-Seite: https://github.com/<REPO>/releases – latest.json beschreibt die neueste Version
## (tools/release.sh erzeugt alles).

signal state_changed

## Repo, aus dessen Releases aktualisiert wird. Muss öffentlich sein (Code darf in einem privaten Repo liegen,
## dann hier ein eigenes öffentliches Repo nur für Releases eintragen).
const REPO := "habobababo/potatry"
const MANIFEST_URL := "https://github.com/%s/releases/latest/download/latest.json"
const DIR := "user://updates/"
const CFG := "user://updates/installed.cfg"
const MAX_FAILED_BOOTS := 2

enum { IDLE, CHECKING, AVAILABLE, NEEDS_FULL, DOWNLOADING, READY, UP_TO_DATE, ERROR }

var state := IDLE
var message := ""
var remote := {}               # latest.json der neuesten Version
var pack_version := ""         # aktive Update-Version ("" = mitgelieferte)
var progress := 0.0
var _http: HTTPRequest
var _dl: HTTPRequest
var _checked := false


func _init() -> void:
	_apply_installed()


## Installiertes Update laden (vor allen anderen Skripten)
func _apply_installed() -> void:
	if "--no-update" in OS.get_cmdline_user_args() or not FileAccess.file_exists(CFG):
		return
	var c := ConfigFile.new()
	if c.load(CFG) != OK:
		return
	var file := str(c.get_value("update", "file", ""))
	var ver := str(c.get_value("update", "version", ""))
	var engine := str(c.get_value("update", "engine", ""))
	var failed := int(c.get_value("update", "failed_boots", 0))
	if file == "" or not FileAccess.file_exists(DIR + file):
		return
	var base := str(ProjectSettings.get_setting("application/config/version", "0"))
	if not newer(ver, base):
		# Komplett-Download ist neuer als das Update-Paket: Paket nicht mehr nötig
		print("Updater: Update %s ist nicht neuer als die installierte Version %s – wird entfernt." % [ver, base])
		DirAccess.remove_absolute(DIR + file)
		c.set_value("update", "file", "")
		c.save(CFG)
		return
	if engine != engine_version():
		print("Updater: Update %s passt nicht zur Engine %s – wird übersprungen." % [ver, engine_version()])
		return
	if failed >= MAX_FAILED_BOOTS:
		# Mit diesem Update kam das Spiel zweimal nicht bis ins Menü: zurück zur mitgelieferten Version
		print("Updater: Update %s startet nicht, nehme die mitgelieferte Version." % ver)
		c.set_value("update", "file", "")
		c.save(CFG)
		return
	c.set_value("update", "failed_boots", failed + 1)
	c.save(CFG)
	if ProjectSettings.load_resource_pack(DIR + file, true):
		pack_version = ver
		print("Updater: Version %s geladen." % ver)


## Vom Hauptmenü aufrufen, sobald es steht: Das Update startet also.
func mark_good() -> void:
	if pack_version == "" or not FileAccess.file_exists(CFG):
		return
	var c := ConfigFile.new()
	if c.load(CFG) == OK and int(c.get_value("update", "failed_boots", 0)) != 0:
		c.set_value("update", "failed_boots", 0)
		c.save(CFG)


static func engine_version() -> String:
	var v := Engine.get_version_info()
	return "%d.%d" % [v.major, v.minor]


## Versionsvergleich "0.3.1" > "0.3.0"
static func newer(a: String, b: String) -> bool:
	var pa := a.split(".")
	var pb := b.split(".")
	for i in maxi(pa.size(), pb.size()):
		var x := int(pa[i]) if i < pa.size() else 0
		var y := int(pb[i]) if i < pb.size() else 0
		if x != y:
			return x > y
	return false


## Laufende Version. Absichtlich nicht Defs.VERSION: Konstanten anderer Skripte setzt Godot beim Übersetzen
## fest ein – hier wäre das die Version VOR dem Laden des Updates.
func current_version() -> String:
	if pack_version != "":
		return pack_version
	return str(ProjectSettings.get_setting("application/config/version", "0"))


# ---------------------------------------------------------------- Prüfen

func check(force: bool = false) -> void:
	if state in [CHECKING, DOWNLOADING] or (_checked and not force):
		return
	if OS.has_feature("editor") and not "--update-test" in OS.get_cmdline_user_args():
		return    # im Editor nichts drüberladen
	_checked = true
	_state(CHECKING, "Suche nach Updates …")
	if _http == null:
		_http = HTTPRequest.new()
		_http.timeout = 15.0
		add_child(_http)
		_http.request_completed.connect(_on_manifest)
	var url: String = OS.get_environment("POTATRY_UPDATE_URL") if OS.get_environment("POTATRY_UPDATE_URL") != "" else MANIFEST_URL % REPO
	if _http.request(url) != OK:
		_state(ERROR, "Update-Prüfung nicht möglich.")


func _on_manifest(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_state(ERROR if code != 404 else UP_TO_DATE, "Keine Verbindung zum Update-Server." if code != 404 else "")
		return
	var d = JSON.parse_string(body.get_string_from_utf8())
	if typeof(d) != TYPE_DICTIONARY or not d.has("version"):
		_state(ERROR, "Update-Info ist beschädigt.")
		return
	remote = d
	if not newer(str(d.version), current_version()):
		_state(UP_TO_DATE, "Aktuell (v%s)." % current_version())
		return
	if str(d.get("engine", "")) != engine_version():
		_state(NEEDS_FULL, "Version %s braucht einen neuen Komplett-Download." % d.version)
		return
	_state(AVAILABLE, "Update auf v%s verfügbar." % d.version)


# ---------------------------------------------------------------- Laden + Installieren

func download() -> void:
	if state != AVAILABLE:
		return
	DirAccess.make_dir_recursive_absolute(DIR)
	var file := str(remote.get("pck", ""))
	if file == "" or file.contains("/") or file.contains(".."):
		_state(ERROR, "Update-Info ist beschädigt.")
		return
	var url := str(remote.get("pck_url", "https://github.com/%s/releases/download/v%s/%s" % [REPO, remote.version, file]))
	if _dl == null:
		_dl = HTTPRequest.new()
		_dl.timeout = 120.0
		add_child(_dl)
		_dl.request_completed.connect(_on_downloaded)
	_dl.download_file = DIR + file + ".part"
	progress = 0.0
	if _dl.request(url) != OK:
		_state(ERROR, "Download konnte nicht starten.")
		return
	_state(DOWNLOADING, "Lade v%s …" % remote.version)


func _process(_dt: float) -> void:
	if state == DOWNLOADING and _dl:
		var total := _dl.get_body_size()
		if total <= 0:
			total = int(remote.get("size", 0))
		if total > 0:
			progress = clampf(float(_dl.get_downloaded_bytes()) / total, 0.0, 1.0)
			state_changed.emit()


func _on_downloaded(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
	var file := str(remote.get("pck", ""))
	var part := DIR + file + ".part"
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		DirAccess.remove_absolute(part)
		_state(ERROR, "Download fehlgeschlagen (%d)." % code)
		return
	var sum := FileAccess.get_sha256(part)
	if sum != str(remote.get("sha256", "")).to_lower():
		DirAccess.remove_absolute(part)
		_state(ERROR, "Download beschädigt (Prüfsumme falsch).")
		return
	DirAccess.remove_absolute(DIR + file)
	DirAccess.rename_absolute(part, DIR + file)
	var c := ConfigFile.new()
	c.load(CFG)
	var old := str(c.get_value("update", "file", ""))
	c.set_value("update", "file", file)
	c.set_value("update", "version", str(remote.version))
	c.set_value("update", "engine", str(remote.engine))
	c.set_value("update", "sha256", sum)
	c.set_value("update", "failed_boots", 0)
	c.save(CFG)
	# ältere Pakete aufräumen
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".pck") and f != file and f != old:
			DirAccess.remove_absolute(DIR + f)
	_state(READY, "v%s installiert – Neustart nötig." % remote.version)


## Spiel neu starten, damit das Update geladen wird
func restart() -> void:
	OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()


func release_page() -> String:
	return str(remote.get("page", "https://github.com/%s/releases/latest" % REPO))


func _state(s: int, msg: String) -> void:
	state = s
	message = msg
	state_changed.emit()
