extends Node
## Net – Verbindungsaufbau. Das Spiel selbst nutzt Godots High-Level-Multiplayer (RPCs),
## darunter liegt wahlweise:
##  * ENet  – direkt per IP (P2P/LAN), optional automatische Portfreigabe per UPnP
##  * Steam – über GodotSteam (SteamMultiplayerPeer + Lobby, Einladen über das Steam-Overlay).
##            Das Plugin liegt in addons/godotsteam; Steam muss laufen.
## Der Host ist immer die Autorität: Er simuliert die Welt, Clients schicken nur Eingaben.

signal status(msg: String)
signal invited(from_name: String, lobby_id: int)
signal friends_changed

const DEFAULT_PORT := 24570
const MAX_PLAYERS := 8
const STEAM_APP_ID := 480        # Valves Test-App; bei eigener Steam-Seite hier ersetzen
const FRIEND_FLAG := 4           # k_EFriendFlagImmediate = bestätigte Freunde
const LOBBY_FRIENDS_ONLY := 1
const CONNECT_TIMEOUT := 20.0
const SETTINGS := "user://settings.cfg"
const LOBBY_ERRORS := {2: "Lobby existiert nicht mehr", 3: "kein Zugriff", 4: "Lobby ist voll", 5: "Steam-Fehler", 6: "gesperrt", 7: "eingeschränktes Steam-Konto", 10: "vom Spieler blockiert", 11: "vom Spieler blockiert"}
const GAME_SCENE := "res://scenes/game.tscn"
const MENU_SCENE := "res://scenes/menu.tscn"

## Was das Spiel beim Start der Spielszene tun soll
var session := {"mode": "offline", "seed": 0, "save": "", "name": "Knolle", "save_name": ""}
var last_error := ""
var info := ""                 # Anzeige im Pausenmenü (IP/Port/Lobby)
var port := DEFAULT_PORT

var _upnp: UPNP
var _upnp_thread: Thread
var _steam: Object = null
var _steam_ok := false
var _lobby_id := 0
var _pending_steam_host := false
var _joining_lobby := 0
var _asked_lobbies := {}
var _attempt := 0              # zählt Verbindungsversuche, damit alte Zeitlimits nichts abbrechen
var last_invite := {}          # {name, lobby} – bleibt stehen, bis angenommen oder abgelehnt
var steam_message := ""        # Klartext zum Steam-Zustand für das Menü


var lade: CanvasLayer          # Ladebildschirm (lade.gd)
var klang: Node                # Musik und Klänge der Oberfläche (klaenge.gd)


func _ready() -> void:
	klang = preload("res://scripts/klaenge.gd").new()
	add_child(klang)
	lade = preload("res://scripts/lade.gd").new()
	add_child(lade)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.peer_connected.connect(_geduld)
	init_steam()
	# Steam startet das Spiel nach angenommener Einladung mit "+connect_lobby <id>"
	var args := OS.get_cmdline_args()
	var i := args.find("+connect_lobby")
	if i >= 0 and i + 1 < args.size():
		join_steam.call_deferred(int(args[i + 1]))


## Name aus den Einstellungen, sonst Steam-Name, sonst zufällig
func player_name() -> String:
	var c := ConfigFile.new()
	c.load(SETTINGS)
	var n := str(c.get_value("spieler", "name", "")).strip_edges()
	if n == "":
		n = steam_name().substr(0, 20)
	return n if n != "" else "Knolle%d" % (randi() % 900 + 100)


## Beim Laden und beim Flug zu einem anderen Planeten rechnet ein Rechner ein paar Sekunden am Stück und antwortet
## nicht. Das darf die Verbindung nicht kosten (Standard wären fünf Sekunden).
func _geduld(id: int) -> void:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer == null or not multiplayer.is_server() and id != 1:
		return
	var q := peer.get_peer(id)
	if q:
		q.set_timeout(32, 25000, 60000)


func _fail(msg: String) -> void:
	last_error = msg
	leave()
	status.emit(msg)


func _start_timeout() -> void:
	_attempt += 1
	var mine := _attempt
	await get_tree().create_timer(CONNECT_TIMEOUT).timeout
	if mine == _attempt:
		_fail("Keine Antwort vom Host.")


func _process(_dt: float) -> void:
	if _steam_ok:
		_steam.call("run_callbacks")


# ---------------------------------------------------------------- Allgemein

func start_offline() -> void:
	leave()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	session.mode = "offline"
	info = "Einzelspieler"
	_ins_spiel()


func leave() -> void:
	_attempt += 1
	_pending_steam_host = false
	_joining_lobby = 0
	if multiplayer.multiplayer_peer and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if _lobby_id != 0 and _steam_ok:
		_steam.call("leaveLobby", _lobby_id)
		_lobby_id = 0
	_remove_upnp()
	info = ""


func back_to_menu(msg: String = "") -> void:
	last_error = msg
	leave()
	_spielstart += 1
	lade.weg()
	get_tree().change_scene_to_file(MENU_SCENE)


var _spielstart := 0


## In die Spielszene wechseln: erst das Ladebild, dann Grafik im Hintergrund laden. Die Welt baut danach game.gd.
func _ins_spiel() -> void:
	klang.musik(false)
	if DisplayServer.get_name() == "headless":
		get_tree().change_scene_to_file.call_deferred(GAME_SCENE)
		return
	_spielstart += 1
	var mein := _spielstart
	var Welten = load("res://scripts/welten.gd")     # nicht preload: game.gd braucht selbst Net
	var Stil = load("res://scripts/style.gd")
	var sv := str(session.get("save", ""))
	var titel := "Eine neue Welt erwacht"
	var look := 0
	if session.mode == "client":
		titel = "Reise zu deinen Freunden"
		look = Stil.look
	elif sv != "":
		titel = sv
		look = Welten.look(Welten.info(sv))
	lade.zeige(titel, look)
	lade.schritt("Die Wurzeln strecken sich …", 0.05)
	await get_tree().create_timer(0.4).timeout
	ResourceLoader.load_threaded_request(GAME_SCENE)
	var p: Array = []
	while ResourceLoader.load_threaded_get_status(GAME_SCENE, p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		lade.schritt("Die Wurzeln strecken sich …", 0.05 + 0.15 * float(p[0]))
		await get_tree().process_frame
	if mein != _spielstart:
		return          # inzwischen abgebrochen (Host weg)
	lade.schritt("Werkzeug wird sortiert …", 0.2)
	get_tree().change_scene_to_packed(ResourceLoader.load_threaded_get(GAME_SCENE))


# ---------------------------------------------------------------- ENet (direkt / P2P)

func host_enet(p: int, use_upnp: bool) -> Error:
	leave()
	port = p
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(p, MAX_PLAYERS)
	if err != OK:
		last_error = "Port %d ist belegt oder gesperrt (%s)." % [p, error_string(err)]
		return err
	peer.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	multiplayer.multiplayer_peer = peer
	session.mode = "host"
	info = "Hoste auf Port %d · lokale IPs: %s" % [p, ", ".join(_local_ips())]
	if use_upnp:
		_upnp_thread = Thread.new()
		_upnp_thread.start(_upnp_open.bind(p))
	_ins_spiel()
	return OK


func join_enet(address: String) -> Error:
	leave()
	var host := address.strip_edges()
	var p := DEFAULT_PORT
	if host.count(":") == 1:
		p = int(host.get_slice(":", 1))
		host = host.get_slice(":", 0)
	if host == "":
		host = "127.0.0.1"
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(host, p)
	if err != OK:
		last_error = "Verbindung nicht möglich (%s)." % error_string(err)
		return err
	peer.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	multiplayer.multiplayer_peer = peer
	session.mode = "client"
	info = "Verbunden mit %s:%d" % [host, p]
	status.emit("Verbinde mit %s:%d …" % [host, p])
	_start_timeout()
	return OK


func _on_connected() -> void:
	_attempt += 1
	last_error = ""
	status.emit("Verbunden – lade Welt …")
	_ins_spiel()


func _on_failed() -> void:
	_fail("Verbindung fehlgeschlagen.")


func _local_ips() -> Array:
	var out: Array = []
	for ip in IP.get_local_addresses():
		if ip.contains(".") and not ip.begins_with("127.") and not ip.begins_with("169.254"):
			out.append(ip)
	return out


func _upnp_open(p: int) -> void:
	var u := UPNP.new()
	var r := u.discover(2000, 2, "InternetGatewayDevice")
	if r != UPNP.UPNP_RESULT_SUCCESS or u.get_gateway() == null or not u.get_gateway().is_valid_gateway():
		call_deferred("_upnp_done", "UPnP: kein Router gefunden – Port %d ggf. selbst freigeben." % p, null)
		return
	var m := u.add_port_mapping(p, p, "Potatry", "UDP")
	if m != UPNP.UPNP_RESULT_SUCCESS:
		call_deferred("_upnp_done", "UPnP: Portfreigabe abgelehnt (%d)." % m, null)
		return
	call_deferred("_upnp_done", "UPnP ok – öffentliche IP: %s:%d" % [u.query_external_address(), p], u)


func _upnp_done(msg: String, u) -> void:
	if _upnp_thread:
		_upnp_thread.wait_to_finish()
		_upnp_thread = null
	_upnp = u
	info += " · " + msg
	status.emit(msg)


func _remove_upnp() -> void:
	if _upnp_thread:
		_upnp_thread.wait_to_finish()
		_upnp_thread = null
	if _upnp:
		_upnp.delete_port_mapping(port, "UDP")
		_upnp = null


# ---------------------------------------------------------------- Steam (GodotSteam)
# Läuft ohne eigene Steam-App über Valves Test-App 480 ("Spacewar"). Damit es auch ohne
# Overlay klappt, gibt es eigene Wege: Freundesliste, Einladungen im Spiel, Lobby-Code.

func steam_available() -> bool:
	return _steam_ok and ClassDB.class_exists("SteamMultiplayerPeer")


func in_steam_lobby() -> bool:
	return _steam_ok and _lobby_id != 0


func lobby_code() -> String:
	return str(_lobby_id) if _lobby_id != 0 else ""


## Steam (erneut) verbinden – auch nutzbar, wenn Steam erst nach dem Spiel gestartet wurde
func init_steam() -> void:
	if _steam_ok:
		return
	if not Engine.has_singleton("Steam"):
		steam_message = "Das Steam-Plugin konnte nicht geladen werden. Liegen die mitgelieferten DLL-Dateien neben der Potatry.exe?"
		return
	_steam = Engine.get_singleton("Steam")
	var r: Dictionary = _steam.call("steamInitEx", STEAM_APP_ID, false)
	var st := int(r.get("status", -1))
	_steam_ok = st == 0
	if not _steam_ok:
		match st:
			2:
				steam_message = "Steam läuft nicht. Starte Steam, melde dich an und prüfe erneut."
			3:
				steam_message = "Dein Steam-Client ist veraltet. Bitte Steam aktualisieren."
			_:
				steam_message = "Steam antwortet nicht. Läuft Steam und bist du angemeldet?\n(%s)" % r.get("verbal", "?")
		print("Steam nicht verfügbar: ", r)
		return
	steam_message = "Angemeldet als %s" % steam_name()
	if not _steam.is_connected("lobby_created", _on_lobby_created):
		_steam.connect("lobby_created", _on_lobby_created)
		_steam.connect("lobby_joined", _on_lobby_joined)
		_steam.connect("join_requested", _on_join_requested)
		_steam.connect("lobby_invite", _on_lobby_invite)
		_steam.connect("lobby_data_update", _on_lobby_data_update)
	_steam.call("initRelayNetworkAccess")
	print("Steam aktiv als ", steam_name())


func steam_name() -> String:
	return str(_steam.call("getPersonaName")) if _steam_ok else ""


## Alle Online-Freunde: [{id, name, lobby}], lobby = 0, wenn keine Potatry-Lobby offen ist.
## Lobbydaten kommen verzögert; dann meldet sich friends_changed.
func steam_friends() -> Array:
	var out: Array = []
	if not _steam_ok:
		return out
	for i in int(_steam.call("getFriendCount", FRIEND_FLAG)):
		var fid: int = _steam.call("getFriendByIndex", i, FRIEND_FLAG)
		if int(_steam.call("getFriendPersonaState", fid)) == 0:
			continue
		var lobby := 0
		var g: Dictionary = _steam.call("getFriendGamePlayed", fid)
		if int(g.get("id", 0)) == STEAM_APP_ID:
			lobby = int(g.get("lobby", 0))
		if lobby != 0 and _steam.call("getLobbyData", lobby, "game") != "potatry":
			# Daten noch unbekannt (oder anderes Spiel mit App 480): einmal je Lobby anfragen
			if not _asked_lobbies.has(lobby):
				_asked_lobbies[lobby] = true
				_steam.call("requestLobbyData", lobby)
			lobby = 0
		out.append({"id": fid, "name": _friend_name(fid), "lobby": lobby})
	out.sort_custom(func(a, b): return a.name.naturalnocasecmp_to(b.name) < 0 if (a.lobby != 0) == (b.lobby != 0) else a.lobby != 0)
	return out


## Der Name kann leer sein, solange Steam ihn noch lädt
func _friend_name(fid: int) -> String:
	var n := str(_steam.call("getFriendPersonaName", fid))
	return n if n != "" else "Steam-Freund"


func forget_lobby_cache() -> void:
	_asked_lobbies.clear()


func invite_friend(fid: int) -> bool:
	return in_steam_lobby() and bool(_steam.call("inviteUserToLobby", _lobby_id, fid))


func host_steam() -> void:
	if not steam_available():
		_fail(steam_message)
		return
	leave()
	_pending_steam_host = true
	status.emit("Erstelle Steam-Lobby …")
	_steam.call("createLobby", LOBBY_FRIENDS_ONLY, MAX_PLAYERS)


func _on_lobby_created(result: int, lobby_id: int) -> void:
	if not _pending_steam_host:
		# Nutzer hat inzwischen etwas anderes gestartet
		if result == 1:
			_steam.call("leaveLobby", lobby_id)
		return
	_pending_steam_host = false
	if result != 1:
		_fail("Steam-Lobby fehlgeschlagen (Code %d). Ist Steam online?" % result)
		return
	_lobby_id = lobby_id
	_steam.call("setLobbyData", lobby_id, "game", "potatry")
	_steam.call("setLobbyData", lobby_id, "version", Defs.mod_signature)
	_steam.call("setLobbyJoinable", lobby_id, true)
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	var err: int = peer.call("create_host", 0)
	if err != OK:
		_fail("Steam-Host fehlgeschlagen (%s)." % error_string(err))
		return
	multiplayer.multiplayer_peer = peer
	session.mode = "host"
	info = "Steam-Lobby offen · Code: %d" % lobby_id
	_ins_spiel()


## Lobby beitreten – aus der Freundesliste, per Einladung oder per Code.
func join_steam(lobby_id: int) -> void:
	if not steam_available():
		_fail(steam_message)
		return
	if lobby_id == 0 or lobby_id == _lobby_id:
		return
	var scene := get_tree().current_scene
	if scene and scene.has_method("save_game"):
		# mitten im Spiel angenommen: Welt sichern, dann über das Menü wechseln
		scene.save_game(true)
		back_to_menu()
		await get_tree().process_frame
		await get_tree().process_frame
	else:
		leave()
	session = {"mode": "client", "seed": 0, "save": "", "name": player_name(), "save_name": ""}
	status.emit("Trete Steam-Lobby bei …")
	_joining_lobby = lobby_id
	last_invite = {}
	_start_timeout()
	_steam.call("joinLobby", lobby_id)


func _on_join_requested(lobby_id: int, _friend_id: int) -> void:
	join_steam(lobby_id)


func _on_lobby_invite(inviter: int, lobby_id: int, game: int) -> void:
	# Andere Spiele mit eigener App-ID ignorieren (game enthält ggf. Zusatzbits)
	if (game & 0xFFFFFF) == STEAM_APP_ID:
		var n := _friend_name(inviter)
		last_invite = {"name": n, "lobby": lobby_id}
		invited.emit(n, lobby_id)


func _on_lobby_data_update(_success: int, _lobby: int, _member: int) -> void:
	friends_changed.emit()


func _on_lobby_joined(lobby_id: int, _perm: int, _locked: bool, response: int) -> void:
	if lobby_id == _lobby_id:
		return  # eigene Lobby
	if lobby_id != _joining_lobby:
		# abgebrochener oder abgelaufener Beitritt
		if response == 1:
			_steam.call("leaveLobby", lobby_id)
		return
	_joining_lobby = 0
	if response != 1:
		_fail("Lobby-Beitritt fehlgeschlagen: %s" % LOBBY_ERRORS.get(response, "Code %d" % response))
		return
	_lobby_id = lobby_id
	if str(_steam.call("getLobbyData", lobby_id, "game")) != "potatry":
		_fail("Das ist keine Potatry-Lobby.")
		return
	var ver := str(_steam.call("getLobbyData", lobby_id, "version"))
	if ver != Defs.mod_signature:
		_fail("Andere Spielversion oder Mods.\nHost: %s\nDu: %s" % [ver, Defs.mod_signature])
		return
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	var err: int = peer.call("create_client", int(_steam.call("getLobbyOwner", lobby_id)), 0)
	if err != OK:
		_fail("Steam-Verbindung fehlgeschlagen (%s)." % error_string(err))
		return
	multiplayer.multiplayer_peer = peer
	info = "Über Steam verbunden · Code: %d" % lobby_id
	status.emit("Verbinde mit dem Host …")


func _exit_tree() -> void:
	leave()
