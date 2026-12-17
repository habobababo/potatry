extends Node
## Net – Verbindungsaufbau. Das Spiel selbst nutzt Godots High-Level-Multiplayer (RPCs),
## darunter liegt wahlweise:
##  * ENet  – direkt per IP (P2P/LAN), optional automatische Portfreigabe per UPnP
##  * Steam – über GodotSteam (SteamMultiplayerPeer + Lobby, Einladen über das Steam-Overlay).
##            Nur aktiv, wenn das GodotSteam-Plugin installiert ist (siehe README).
## Der Host ist immer die Autorität: Er simuliert die Welt, Clients schicken nur Eingaben.

signal status(msg: String)

const DEFAULT_PORT := 24570
const MAX_PLAYERS := 8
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


func _ready() -> void:
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	_init_steam()


func _process(_dt: float) -> void:
	if _steam_ok:
		_steam.call("run_callbacks")


# ---------------------------------------------------------------- Allgemein

func start_offline() -> void:
	leave()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	session.mode = "offline"
	info = "Einzelspieler"
	get_tree().change_scene_to_file(GAME_SCENE)


func leave() -> void:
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
	get_tree().change_scene_to_file(MENU_SCENE)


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
	get_tree().change_scene_to_file(GAME_SCENE)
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
	return OK


func _on_connected() -> void:
	status.emit("Verbunden – lade Welt …")
	get_tree().change_scene_to_file(GAME_SCENE)


func _on_failed() -> void:
	last_error = "Verbindung fehlgeschlagen."
	status.emit(last_error)
	leave()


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

func steam_available() -> bool:
	return _steam_ok and ClassDB.class_exists("SteamMultiplayerPeer")


func _init_steam() -> void:
	if not Engine.has_singleton("Steam"):
		return
	_steam = Engine.get_singleton("Steam")
	var r = _steam.call("steamInitEx")
	var st := -1
	if typeof(r) == TYPE_DICTIONARY:
		st = int(r.get("status", -1))
	elif typeof(r) == TYPE_BOOL:
		st = 0 if r else -1
	_steam_ok = st == 0
	if not _steam_ok:
		print("Steam nicht verfügbar: ", r)
		return
	_steam.connect("lobby_created", _on_lobby_created)
	_steam.connect("lobby_joined", _on_lobby_joined)
	_steam.connect("join_requested", _on_join_requested)
	print("Steam aktiv als ", _steam.call("getPersonaName"))


func steam_name() -> String:
	return str(_steam.call("getPersonaName")) if _steam_ok else ""


func host_steam() -> void:
	if not steam_available():
		last_error = "Steam/GodotSteam nicht verfügbar."
		status.emit(last_error)
		return
	leave()
	_pending_steam_host = true
	status.emit("Erstelle Steam-Lobby …")
	_steam.call("createLobby", 1, MAX_PLAYERS)  # 1 = nur Freunde


func _on_lobby_created(result: int, lobby_id: int) -> void:
	if result != 1:
		last_error = "Steam-Lobby fehlgeschlagen (%d)." % result
		status.emit(last_error)
		return
	_lobby_id = lobby_id
	_steam.call("setLobbyJoinable", lobby_id, true)
	_steam.call("setLobbyData", lobby_id, "game", "potatry")
	_steam.call("setLobbyData", lobby_id, "version", Defs.mod_signature)
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	var err: int = peer.call("create_host", 0)
	if err != OK:
		last_error = "Steam-Host fehlgeschlagen (%d)." % err
		status.emit(last_error)
		return
	multiplayer.multiplayer_peer = peer
	session.mode = "host"
	info = "Steam-Lobby offen – Freunde über das Steam-Overlay (Shift+Tab) einladen."
	_pending_steam_host = false
	get_tree().change_scene_to_file(GAME_SCENE)


func invite_steam_friends() -> void:
	if _steam_ok and _lobby_id != 0:
		_steam.call("activateGameOverlayInviteDialog", _lobby_id)


func _on_join_requested(lobby_id: int, _friend_id: int) -> void:
	status.emit("Trete Steam-Lobby bei …")
	_steam.call("joinLobby", lobby_id)


func _on_lobby_joined(lobby_id: int, _perm: int, _locked: bool, response: int) -> void:
	if _pending_steam_host:
		return  # eigene Lobby
	if response != 1:
		last_error = "Lobby-Beitritt fehlgeschlagen (%d)." % response
		status.emit(last_error)
		return
	var owner_id: int = _steam.call("getLobbyOwner", lobby_id)
	if owner_id == _steam.call("getSteamID"):
		return
	_lobby_id = lobby_id
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	var err: int = peer.call("create_client", owner_id, 0)
	if err != OK:
		last_error = "Steam-Verbindung fehlgeschlagen (%d)." % err
		status.emit(last_error)
		return
	multiplayer.multiplayer_peer = peer
	session.mode = "client"
	info = "Über Steam verbunden"
