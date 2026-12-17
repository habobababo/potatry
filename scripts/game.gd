extends Node2D
## Spielszene: verbindet Welt, Maschinen, Spieler, HUD und Netzwerk.
##
## Netzmodell: Der Host (Peer 1) simuliert alles. Clients schicken Anfragen (req_*),
## der Host antwortet mit Änderungen (rx_*): geänderte Chunks, fliegende Teilchen,
## Maschinen, Inventar, Fortschritt. Im Einzelspieler ist man einfach Host ohne Mitspieler.

const WorldScript := preload("res://scripts/world.gd")
const MachinesScript := preload("res://scripts/machines.gd")
const PlayerScript := preload("res://scripts/player.gd")
const HudScript := preload("res://scripts/hud.gd")
const WorldGen := preload("res://scripts/worldgen.gd")

const CELL := 2
const SAVE_DIR := "user://saves/"
const SAVE_EXT := ".potatry"
const NET_EVERY := 3            # alle 3 Ticks = 20 Hz
const DIG_RANGE := 90.0         # Zellen
const DIG_R := 4
const DIG_MAX := 14
const INV_CAP := 4000
const AUTOSAVE_SEC := 120.0

var world: Node2D
var machines: Node2D
var hud: CanvasLayer
var cam: Camera2D
var players_node: Node2D
var players := {}          # peer_id -> Player
var local: Node2D
var is_host := true
var initialized := false
var seed_value := 0
var spawn := Vector2i(512, 120)
var save_name := ""

# Host-Daten
var inventories := {}      # Spielername -> {mat_id: anzahl}
var peer_names := {}       # peer_id -> Name
var ready_peers := {}      # peer_id -> true (hat Welt geladen)
var _inv_dirty := {}
var _progress_dirty := false
var _machine_dirty := {}   # id -> true (Konfiguration/Neu)

# alle
var my_inv := {}
var delivered := {}        # mat_id -> anzahl
var tier := 0
var unlocked := {}
var tool := ""             # "" = Sauger, sonst Maschinen-Key
var build_dir := 1
var build_angle := 45
var spray_mat := -1
var zoom := 2.0

var _frame := 0
var _autosave := 0.0
var _lmb := false
var _rmb := false
var _lmb_edge := false
var _rmb_edge := false
var _dig_offsets: Array = []


func _ready() -> void:
	world = WorldScript.new()
	world.name = "World"
	add_child(world)
	machines = MachinesScript.new()
	machines.name = "Machines"
	machines.world = world
	machines.game = self
	world.machines = machines
	add_child(machines)
	players_node = Node2D.new()
	players_node.name = "Players"
	add_child(players_node)
	cam = Camera2D.new()
	cam.zoom = Vector2(zoom, zoom)
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 8.0
	add_child(cam)
	hud = HudScript.new()
	hud.game = self
	add_child(hud)
	_build_background()
	for dy in range(-DIG_R, DIG_R + 1):
		for dx in range(-DIG_R, DIG_R + 1):
			if dx * dx + dy * dy <= DIG_R * DIG_R:
				_dig_offsets.append(Vector2i(dx, dy))
	_dig_offsets.sort_custom(func(a, b): return a.length_squared() < b.length_squared())

	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.server_disconnected.connect(_on_server_lost)
	is_host = multiplayer.is_server()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--quit-after="):
			_quit_after = int(a.substr(13))
		if a.begins_with("--shot="):
			# --shot=FRAME:PFAD  speichert einen Screenshot (für Tests)
			_shot_frame = int(a.substr(7).get_slice(":", 0))
			_shot_path = a.substr(7).substr(a.substr(7).find(":") + 1)
	world.init_empty()
	if is_host:
		var ok := false
		if str(Net.session.get("save", "")) != "":
			ok = load_game(Net.session.save)
		if not ok:
			_new_world(int(Net.session.get("seed", 0)))
		var my_name: String = Net.session.get("name", "Knolle")
		peer_names[1] = my_name
		_ensure_inv(my_name)
		my_inv = inventories[my_name]
		_recompute_unlocks()
		_spawn_local(1, my_name)
		initialized = true
		hud.toast("Welt „%s“ · Seed %d" % [save_name, seed_value])
	else:
		hud.toast("Lade Welt vom Host …", 30.0)
		rpc_id(1, "req_hello", str(Net.session.get("name", "Knolle")), Defs.mod_signature)


func _new_world(s: int) -> void:
	if s == 0:
		s = randi() % 999999 + 1
	seed_value = s
	save_name = str(Net.session.get("save_name", ""))
	if save_name == "":
		save_name = "welt_%d" % s
	var info: Dictionary = WorldGen.generate(world, s)
	spawn = info.spawn
	world.mark_all_dirty()
	var z: Vector2i = info.ziel
	machines.create("mutterknolle", z.x, z.y, 1, 0)
	delivered = {}
	tier = 0


func _build_background() -> void:
	# Himmel + dunkler Erdhintergrund (fest, weil die Karte fest ist)
	var bw := WorldGen.W / 4
	var bh := WorldGen.H / 4
	var img := Image.create(bw, bh, false, Image.FORMAT_RGBA8)
	for x in bw:
		var s := WorldGen.surface_at(x * 4) / 4
		for y in bh:
			var c: Color
			if y < s:
				c = Color("#7fb6e6").lerp(Color("#cfe6f5"), float(y) / maxf(1.0, s))
			else:
				var d := clampf(float(y - s) / float(bh - s), 0.0, 1.0)
				c = Color("#3a2a1e").lerp(Color("#15121a"), d)
			img.set_pixel(x, y, c)
	var sp := Sprite2D.new()
	sp.texture = ImageTexture.create_from_image(img)
	sp.centered = false
	sp.scale = Vector2(4 * CELL, 4 * CELL)
	sp.z_index = -10
	add_child(sp)
	move_child(sp, 0)


func _spawn_local(pid: int, pname: String) -> void:
	local = _add_player(pid, pname)
	local.is_local = true
	local.position = Vector2(spawn.x * CELL, spawn.y * CELL - 1)
	cam.position = local.position
	cam.reset_smoothing()


func _add_player(pid: int, pname: String) -> Node2D:
	if players.has(pid):
		return players[pid]
	var p: Node2D = PlayerScript.new()
	p.peer_id = pid
	p.pname = pname
	p.world = world
	p.name = "P%d" % pid
	p.position = Vector2(spawn.x * CELL, spawn.y * CELL - 1)
	p.target = p.position
	players_node.add_child(p)
	players[pid] = p
	return p


func _remove_player(pid: int) -> void:
	if players.has(pid):
		players[pid].queue_free()
		players.erase(pid)


# ---------------------------------------------------------------- Schleife

var _smoke := "--smoke" in OS.get_cmdline_user_args()
var _smoke_us := 0
var _quit_after := 0
var _shot_path := ""
var _shot_frame := 0


func _physics_process(_dt: float) -> void:
	if not initialized:
		return
	_frame += 1
	if is_host:
		var t0 := Time.get_ticks_usec()
		world.step()
		var t1 := Time.get_ticks_usec()
		machines.tick_all()
		var t2 := Time.get_ticks_usec()
		world.step_flying()
		if _smoke:
			if _frame % 100 == 0:
				print("SMOKE step=%d machines=%d fly=%d" % [t1 - t0, t2 - t1, Time.get_ticks_usec() - t2])
			_smoke_step(Time.get_ticks_usec() - t0)
		if _frame % NET_EVERY == 0:
			_net_sync()
	elif _frame % NET_EVERY == 0 and local:
		rpc_id(1, "rx_pstate", local.position, local.flags, local.aim)
	if _quit_after > 0 and "--test-actions" in OS.get_cmdline_user_args():
		if _frame == 60:
			_send("req_build", ["band", spawn.x + 10, spawn.y - 2, 1, 0])
		if _frame > 70 and _frame < 120 and _frame % 2 == 0:
			_send("req_dig", [spawn.x + 4, spawn.y + 3])
	_handle_tools()
	_lmb_edge = false
	_rmb_edge = false


## Rauchtest: baut eine kleine Anlage, lässt sie laufen und meldet Zeiten.
func _smoke_step(us: int) -> void:
	if _frame > 30:
		_smoke_us += us
	if _frame % 100 == 0:
		var na := 0
		for v in world.active:
			na += v
		print("SMOKE f=%d tick_us=%d active_chunks=%d fly=%d" % [_frame, us, na, world.fm.size()])
	var sx := spawn.x
	var gy := spawn.y
	if _frame == 2:
		Defs.start_inventory[Defs.mid("kohle")] = 999
		my_inv[Defs.mid("stein")] = 3000
		my_inv[Defs.mid("kohle")] = 500
		my_inv[Defs.mid("sand")] = 500
		tier = 2
		_recompute_unlocks()
		req_build("trichter", sx + 10, gy - 20, 1, 0)
		req_build("verteiler", sx + 10, gy - 12, 1, 0)
		req_build("werfer", sx + 30, gy - 6, 1, 135)
		req_build("ofen", sx - 10, gy - 10, 1, 0)
		req_build("band", sx + 20, gy - 2, 1, 0)
		req_build("bohrer", sx + 40, gy - 6, 1, 0)
		req_build("werfer", sx - 30, gy - 6, 1, 45)
		print("SMOKE machines: ", machines.list.size())
	if _frame > 5 and _frame < 400 and _frame % 2 == 0:
		for k in 6:
			world.spawn_flying(sx + 14 + randf() * 2, gy - 40, 0, 0, Defs.mid("sand"))
		req_dig(sx + 60, gy + 3)
		world.spawn_flying(sx - 27, gy - 12, 0, 0, Defs.mid("sand"))
	if _frame == 540:
		hud.open_config(3)
		zoom = 3.0
		cam.zoom = Vector2(zoom, zoom)
	if _frame == 250:
		var w2: Dictionary = machines.list.values()[-1]
		print("SMOKE werfer2 type=%s n=%d fly=%d" % [w2.type, w2.n, world.fm.size()])
	if _frame == 600:
		print("SMOKE werfer buf=", machines.list.values()[3].n, " fly=", world.fm.size())
		print("SMOKE avg sim us/tick: ", _smoke_us / (_frame - 30))
		var full_t := Time.get_ticks_usec()
		world.mark_all_dirty()
		for k in 5:
			world.step()
		print("SMOKE full-world step us: ", (Time.get_ticks_usec() - full_t) / 5)
		print("SMOKE inv: ", my_inv, " delivered: ", delivered)
		save_game(true)
		print("SMOKE saved: ", load_game(save_name), " machines after load: ", machines.list.size())
		print("SMOKE world compressed bytes: ", world.cells.compress(FileAccess.COMPRESSION_ZSTD).size())
		get_tree().quit()


func _process(dt: float) -> void:
	if not initialized:
		return
	if _shot_path != "" and _frame >= _shot_frame:
		get_viewport().get_texture().get_image().save_png(_shot_path)
		print("SHOT ", _shot_path)
		_shot_path = ""
	if _quit_after > 0 and _frame >= _quit_after:
		print("NETTEST host=%s players=%d machines=%d inv=%s chunks_ok=%s" % [is_host, players.size(), machines.list.size(), my_inv, world.cells.count(0) < world.cells.size()])
		get_tree().quit()
		_quit_after = 0
	world.render_dirty()
	if local:
		cam.position = local.position + Vector2(0, -10)
	if is_host:
		_autosave += dt
		if _autosave >= AUTOSAVE_SEC:
			_autosave = 0.0
			save_game(true)


func _unhandled_input(ev: InputEvent) -> void:
	if not initialized:
		return
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_lmb = mb.pressed
			if mb.pressed:
				_lmb_edge = true
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_rmb = mb.pressed
			if mb.pressed:
				_rmb_edge = true
		elif mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var up := mb.button_index == MOUSE_BUTTON_WHEEL_UP
			if mb.shift_pressed:
				cycle_spray(-1 if up else 1)
			elif tool != "" and Defs.machines[tool].behavior == "werfer" and mb.ctrl_pressed:
				build_angle = posmod(build_angle + (5 if up else -5), 360)
			else:
				zoom = clampf(zoom * (1.15 if up else 1.0 / 1.15), 1.0, 5.0)
				cam.zoom = Vector2(zoom, zoom)
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		var k := ev as InputEventKey
		if k.physical_keycode >= KEY_1 and k.physical_keycode <= KEY_9:
			var list := build_list()
			var n := k.physical_keycode - KEY_1
			if n < list.size():
				set_tool(list[n])
		elif k.physical_keycode == KEY_0 or k.physical_keycode == KEY_ESCAPE and tool != "":
			set_tool("")
			get_viewport().set_input_as_handled()
		elif ev.is_action("drehen"):
			if tool != "" and Defs.machines[tool].behavior == "werfer":
				build_angle = posmod(build_angle + (-45 if k.shift_pressed else 45), 360)
			else:
				build_dir = -build_dir
		elif ev.is_action("material"):
			cycle_spray(1)
		elif ev.is_action("benutzen"):
			var m: Dictionary = machines.at_cell(_mouse_cell().x, _mouse_cell().y)
			if not m.is_empty():
				hud.open_config(m.id)
		elif ev.is_action("abreissen"):
			var m: Dictionary = machines.at_cell(_mouse_cell().x, _mouse_cell().y)
			if not m.is_empty():
				_send("req_remove", [m.id])
		elif ev.is_action("speichern") and is_host:
			save_game()


func set_tool(t: String) -> void:
	if t != "" and not unlocked.has(t):
		hud.toast("%s ist noch nicht freigeschaltet." % Defs.machines[t].name)
		return
	tool = t
	machines.ghost = {}


func build_list() -> Array:
	var out: Array = []
	for k in Defs.machine_order:
		if Defs.machines[k].get("buildable", true):
			out.append(k)
	return out


func cycle_spray(d: int) -> void:
	var ids: Array = []
	for id in Defs.item_ids():
		if int(my_inv.get(id, 0)) > 0:
			ids.append(id)
	if ids.is_empty():
		spray_mat = -1
		return
	var i := ids.find(spray_mat)
	spray_mat = ids[posmod(i + d, ids.size())] if i >= 0 else ids[0]


func _mouse_cell() -> Vector2i:
	var p := get_global_mouse_position()
	return Vector2i(int(floor(p.x / CELL)), int(floor(p.y / CELL)))


func _handle_tools() -> void:
	if local == null:
		return
	var mp := get_global_mouse_position()
	var mc := _mouse_cell()
	local.aim = mp
	local.flags &= ~3
	var hover: Dictionary = machines.at_cell(mc.x, mc.y)
	machines.hover_id = hover.get("id", 0)
	var in_range := local.position.distance_to(mp) <= DIG_RANGE * CELL
	if hud.blocks_mouse():
		machines.ghost = {}
		return
	if tool == "":
		machines.ghost = {}
		if spray_mat >= 0 and int(my_inv.get(spray_mat, 0)) <= 0:
			spray_mat = -1
		if spray_mat < 0:
			cycle_spray(1)
		if _lmb and in_range:
			local.flags |= 1
			if _frame % 2 == 0:
				_send("req_dig", [mc.x, mc.y])
		elif _rmb and spray_mat >= 0:
			local.flags |= 2
			local.spray_color = Defs.colors[spray_mat]
			if _frame % 2 == 0:
				_send("req_spray", [local.hand_pos(), mp, spray_mat])
		return
	# Baumodus
	var d: Dictionary = Defs.machines[tool]
	var gx := mc.x - int(d.w) / 2
	var gy := mc.y - int(d.h) / 2
	var ok: bool = in_range and machines.can_place(tool, gx, gy) and _can_afford(my_inv, tool)
	machines.ghost = {"type": tool, "x": gx, "y": gy, "dir": build_dir, "angle": build_angle, "ok": ok}
	if _lmb_edge and ok:
		_send("req_build", [tool, gx, gy, build_dir, build_angle])
	elif _rmb_edge and not hover.is_empty():
		_send("req_remove", [hover.id])


func _can_afford(inv: Dictionary, type: String) -> bool:
	var c := Defs.cost_ids(type)
	for id in c:
		if int(inv.get(id, 0)) < c[id]:
			return false
	return true


## Anfrage an den Host – im Host-Fall direkt ausführen
func _send(method: String, args: Array) -> void:
	if is_host:
		callv(method, args)
	else:
		callv("rpc_id", [1, method] + args)


func _sid() -> int:
	var s := multiplayer.get_remote_sender_id()
	return 1 if s == 0 else s


# ---------------------------------------------------------------- Host: Anfragen

func _ensure_inv(pname: String) -> void:
	if not inventories.has(pname):
		inventories[pname] = Defs.start_inventory.duplicate()


func _inv_for(pid: int):
	if not peer_names.has(pid):
		return null
	return inventories.get(peer_names[pid])


func _inv_total(inv: Dictionary) -> int:
	var n := 0
	for k in inv:
		n += int(inv[k])
	return n


func _mark_inv(pid: int) -> void:
	_inv_dirty[pid] = true


@rpc("any_peer", "call_remote", "reliable")
func req_hello(pname: String, sig: String) -> void:
	if not is_host:
		return
	var pid := _sid()
	if sig != Defs.mod_signature:
		rpc_id(pid, "rx_kick", "Andere Spielversion oder Mods.\nHost: %s\nDu: %s" % [Defs.mod_signature, sig])
		return
	pname = pname.strip_edges().substr(0, 20)
	if pname == "":
		pname = "Knolle"
	for other in peer_names:
		if other != pid and peer_names[other] == pname:
			pname = "%s_%d" % [pname, pid % 1000]
	peer_names[pid] = pname
	_ensure_inv(pname)
	var p := _add_player(pid, pname)
	p.position = Vector2(spawn.x * CELL, spawn.y * CELL - 1)
	var data := {
		"seed": seed_value, "spawn": spawn, "name": save_name,
		"cells": world.cells.compress(FileAccess.COMPRESSION_ZSTD), "size": world.cells.size(),
		"machines": machines.list.values(), "delivered": delivered, "tier": tier,
		"inv": inventories[pname], "you": pname,
		"names": peer_names,
	}
	rpc_id(pid, "rx_init", data)
	ready_peers[pid] = true
	_broadcast_toast("%s ist beigetreten." % pname)


@rpc("any_peer", "call_remote", "reliable")
func req_dig(cx: int, cy: int) -> void:
	if not is_host:
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	if inv == null:
		return
	var p: Node2D = players.get(pid)
	if p and p.position.distance_to(Vector2(cx, cy) * CELL) > (DIG_RANGE + 12) * CELL:
		return
	var total := _inv_total(inv)
	var got := 0
	for o in _dig_offsets:
		if got >= DIG_MAX or total >= INV_CAP:
			break
		var m: int = world.take(cx + o.x, cy + o.y)
		if m > 0:
			inv[m] = int(inv.get(m, 0)) + 1
			got += 1
			total += 1
	if got > 0:
		_mark_inv(pid)


@rpc("any_peer", "call_remote", "reliable")
func req_spray(from: Vector2, to: Vector2, mat: int) -> void:
	if not is_host:
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	if inv == null or int(inv.get(mat, 0)) <= 0:
		return
	var o := from / CELL
	var dir := (to / CELL - o).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	var n := mini(3, int(inv[mat]))
	for k in n:
		var v := dir.rotated(randf_range(-0.08, 0.08)) * randf_range(3.2, 3.9)
		world.spawn_flying(o.x + dir.x * 4.0, o.y + dir.y * 4.0, v.x, v.y, mat)
	inv[mat] = int(inv[mat]) - n
	if inv[mat] <= 0:
		inv.erase(mat)
	_mark_inv(pid)


@rpc("any_peer", "call_remote", "reliable")
func req_build(type: String, x: int, y: int, dir: int, angle: int) -> void:
	if not is_host:
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	if inv == null or not Defs.machines.has(type) or not unlocked.has(type):
		return
	if not Defs.machines[type].get("buildable", true):
		return
	if not _can_afford(inv, type) or not machines.can_place(type, x, y):
		return
	var c := Defs.cost_ids(type)
	for id in c:
		inv[id] = int(inv[id]) - c[id]
		if inv[id] <= 0:
			inv.erase(id)
	var m: Dictionary = machines.create(type, x, y, dir, angle)
	_machine_dirty[m.id] = true
	_mark_inv(pid)


@rpc("any_peer", "call_remote", "reliable")
func req_remove(id: int) -> void:
	if not is_host:
		return
	var pid := _sid()
	var inv = _inv_for(pid)
	var m: Dictionary = machines.list.get(id, {})
	if inv == null or m.is_empty() or m.beh == "ziel":
		return
	var c := Defs.cost_ids(m.type)
	for k in c:
		inv[k] = int(inv.get(k, 0)) + c[k]
	for k in m.buf:
		inv[k] = int(inv.get(k, 0)) + int(m.buf[k])
	for k in m.out:
		inv[k] = int(inv.get(k, 0)) + int(m.out[k])
	machines.remove(id)
	_mark_inv(pid)
	for peer in ready_peers:
		rpc_id(peer, "rx_machine_del", id)
	if hud.config_id == id:
		hud.close_config()


const CFG_KEYS := {
	"trichter": ["filter", "interval"],
	"verteiler": ["mode", "outs"],
	"werfer": ["angle", "power", "interval", "spread"],
}


@rpc("any_peer", "call_remote", "reliable")
func req_config(id: int, cfg: Dictionary, dir: int) -> void:
	if not is_host:
		return
	var m: Dictionary = machines.list.get(id, {})
	if m.is_empty():
		return
	if dir != 0:
		m.dir = 1 if dir > 0 else -1
	for k in CFG_KEYS.get(m.beh, []):
		if cfg.has(k):
			m.cfg[k] = cfg[k]
	if m.beh == "werfer":
		m.cfg.angle = posmod(int(m.cfg.angle), 360)
		m.cfg.power = clampi(int(m.cfg.power), 1, 24)
		m.cfg.interval = clampi(int(m.cfg.interval), 1, 30)
		m.cfg.spread = clampi(int(m.cfg.spread), 0, 10)
	if m.beh == "trichter":
		m.cfg.interval = clampi(int(m.cfg.interval), 1, 30)
	if m.beh == "verteiler":
		var outs: Array = m.cfg.outs
		if outs.size() != 3:
			m.cfg.outs = [["", 1], ["", 1], ["", 1]]
		for o in m.cfg.outs:
			o[1] = clampi(int(o[1]), 0, 9)
	_machine_dirty[id] = true
	machines.queue_redraw()


## Lieferung an die Mutterknolle (Host)
func deliver(mat: int) -> void:
	delivered[mat] = int(delivered.get(mat, 0)) + 1
	_progress_dirty = true
	if tier < Defs.tiers.size():
		var goal: Dictionary = Defs.tiers[tier].get("goal", {})
		for k in goal:
			if int(delivered.get(Defs.mid(k), 0)) < int(goal[k]):
				return
		var text: String = Defs.tiers[tier].get("text", "Neue Stufe!")
		tier += 1
		_recompute_unlocks()
		_broadcast_toast(text)


func _recompute_unlocks() -> void:
	unlocked = {}
	for k in Defs.start_unlocked:
		unlocked[k] = true
	for i in mini(tier, Defs.tiers.size()):
		for k in Defs.tiers[i].get("unlock", []):
			unlocked[k] = true


func _broadcast_toast(msg: String) -> void:
	hud.toast(msg)
	for peer in ready_peers:
		rpc_id(peer, "rx_toast", msg)


func _net_sync() -> void:
	if ready_peers.is_empty():
		world.net_dirty.fill(0)
		_inv_dirty.clear()
		_machine_dirty.clear()
		_progress_dirty = false
		return
	var chunks: PackedByteArray = world.encode_dirty()
	var chunks_z := chunks.compress(FileAccess.COMPRESSION_ZSTD) if chunks.size() > 0 else PackedByteArray()
	var fly: PackedByteArray = world.encode_flying()
	var fly_z := fly.compress(FileAccess.COMPRESSION_ZSTD)
	var ps := {}
	for pid in players:
		var p: Node2D = players[pid]
		ps[pid] = [p.position, p.flags, p.aim, p.pname, p.spray_color]
	var mset: Array = []
	for id in _machine_dirty:
		if machines.list.has(id):
			mset.append(machines.list[id])
	var states: Array = machines.get_states() if _frame % 15 == 0 else []
	for peer in ready_peers:
		if chunks.size() > 0:
			rpc_id(peer, "rx_chunks", chunks_z, chunks.size())
		rpc_id(peer, "rx_fly", fly_z, fly.size())
		rpc_id(peer, "rx_players", ps)
		if not mset.is_empty():
			rpc_id(peer, "rx_machines", mset)
		if not states.is_empty():
			rpc_id(peer, "rx_mstates", states)
		if _inv_dirty.has(peer):
			rpc_id(peer, "rx_inv", _inv_for(peer))
		if _progress_dirty:
			rpc_id(peer, "rx_progress", delivered, tier)
	_inv_dirty.clear()
	_machine_dirty.clear()
	_progress_dirty = false


func _on_peer_connected(_pid: int) -> void:
	pass  # wartet auf req_hello


func _on_peer_disconnected(pid: int) -> void:
	if is_host:
		var n: String = peer_names.get(pid, "?")
		ready_peers.erase(pid)
		peer_names.erase(pid)
		_remove_player(pid)
		_broadcast_toast("%s hat das Spiel verlassen." % n)


func _on_server_lost() -> void:
	Net.back_to_menu("Verbindung zum Host verloren.")


# ---------------------------------------------------------------- Client: Empfang

@rpc("authority", "call_remote", "reliable")
func rx_kick(reason: String) -> void:
	Net.back_to_menu(reason)


@rpc("authority", "call_remote", "reliable")
func rx_init(data: Dictionary) -> void:
	seed_value = data.seed
	spawn = data.spawn
	save_name = data.name
	world.cells = PackedByteArray(data.cells).decompress(int(data.size), FileAccess.COMPRESSION_ZSTD)
	world.owner_map.fill(0)
	machines.list.clear()
	for m in data.machines:
		machines.add_existing(m)
	world.mark_all_dirty()
	delivered = data.delivered
	tier = data.tier
	my_inv = data.inv
	_recompute_unlocks()
	var names: Dictionary = data.names
	for pid in names:
		if pid != multiplayer.get_unique_id():
			_add_player(pid, names[pid])
	_spawn_local(multiplayer.get_unique_id(), data.you)
	initialized = true
	hud.toast("Willkommen in „%s“!" % save_name)


@rpc("authority", "call_remote", "reliable")
func rx_chunks(data: PackedByteArray, size: int) -> void:
	world.apply_chunks(data.decompress(size, FileAccess.COMPRESSION_ZSTD))


@rpc("authority", "call_remote", "unreliable_ordered")
func rx_fly(data: PackedByteArray, size: int) -> void:
	if size == 0:
		world.apply_flying(PackedByteArray())
	else:
		world.apply_flying(data.decompress(size, FileAccess.COMPRESSION_ZSTD))


@rpc("authority", "call_remote", "unreliable_ordered")
func rx_players(ps: Dictionary) -> void:
	if not initialized:
		return
	var me := multiplayer.get_unique_id()
	for pid in ps:
		if pid == me:
			continue
		var s: Array = ps[pid]
		var p := _add_player(pid, s[3])
		p.target = s[0]
		p.flags = s[1]
		p.aim = s[2]
		p.spray_color = s[4]
	for pid in players.keys():
		if pid != me and not ps.has(pid):
			_remove_player(pid)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func rx_pstate(pos: Vector2, flags: int, aim: Vector2) -> void:
	if not is_host:
		return
	var p: Node2D = players.get(_sid())
	if p:
		p.target = pos
		p.flags = flags
		p.aim = aim


@rpc("authority", "call_remote", "reliable")
func rx_machines(ms: Array) -> void:
	for m in ms:
		machines.apply_remote(m)


@rpc("authority", "call_remote", "reliable")
func rx_machine_del(id: int) -> void:
	machines.remove(id)
	if hud.config_id == id:
		hud.close_config()


@rpc("authority", "call_remote", "unreliable_ordered")
func rx_mstates(states: Array) -> void:
	machines.apply_states(states)


@rpc("authority", "call_remote", "reliable")
func rx_inv(inv: Dictionary) -> void:
	my_inv = inv


@rpc("authority", "call_remote", "reliable")
func rx_progress(d: Dictionary, t: int) -> void:
	delivered = d
	tier = t
	_recompute_unlocks()


@rpc("authority", "call_remote", "reliable")
func rx_toast(msg: String) -> void:
	hud.toast(msg)


# ---------------------------------------------------------------- Speichern / Laden

static func list_saves() -> Array:
	var out: Array = []
	var d := DirAccess.open(SAVE_DIR)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(SAVE_EXT):
			out.append(f.trim_suffix(SAVE_EXT))
	out.sort()
	return out


func _ids_to_keys(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[Defs.mat_key(int(k))] = d[k]
	return out


func _keys_to_ids(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		var id := Defs.mid(str(k))
		if id > 0:
			out[id] = d[k]
	return out


func save_game(quiet: bool = false) -> void:
	if not is_host or not initialized:
		return
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var keys: Array = []
	for m in Defs.materials:
		keys.append(m.key)
	var ms: Array = []
	for m in machines.list.values():
		var c: Dictionary = m.duplicate(true)
		c.buf = _ids_to_keys(m.buf)
		c.out = _ids_to_keys(m.out)
		ms.append(c)
	var invs := {}
	for n in inventories:
		invs[n] = _ids_to_keys(inventories[n])
	var data := {
		"format": 1, "version": Defs.VERSION, "seed": seed_value, "spawn": spawn,
		"mats": keys, "size": world.cells.size(),
		"cells": world.cells.compress(FileAccess.COMPRESSION_ZSTD),
		"machines": ms, "next_id": machines.next_id, "inventories": invs,
		"delivered": _ids_to_keys(delivered), "tier": tier,
		"saved": Time.get_datetime_string_from_system(),
	}
	var f := FileAccess.open(SAVE_DIR + save_name + SAVE_EXT, FileAccess.WRITE)
	if f == null:
		hud.toast("Speichern fehlgeschlagen!")
		return
	f.store_var(data)
	f.close()
	if not quiet:
		hud.toast("Gespeichert: %s" % save_name)


func load_game(n: String) -> bool:
	var f := FileAccess.open(SAVE_DIR + n + SAVE_EXT, FileAccess.READ)
	if f == null:
		return false
	var data = f.get_var()
	f.close()
	if typeof(data) != TYPE_DICTIONARY or not data.has("cells"):
		return false
	save_name = n
	seed_value = int(data.seed)
	spawn = data.spawn
	var cells: PackedByteArray = PackedByteArray(data.cells).decompress(int(data.size), FileAccess.COMPRESSION_ZSTD)
	if cells.size() != world.W * world.H:
		return false
	# Material-IDs umschlüsseln (falls Mods dazugekommen/weggefallen sind)
	var lut := PackedByteArray()
	lut.resize(128)
	var same := true
	var mats: Array = data.mats
	for i in 128:
		var id := i
		if i < mats.size():
			id = maxi(Defs.mid(str(mats[i])), 0)
		lut[i] = id
		if id != i and i < mats.size():
			same = false
	if not same:
		for i in cells.size():
			var c := cells[i]
			cells[i] = lut[c & 127] | (c & 128)
	world.cells = cells
	world.owner_map.fill(0)
	for i in cells.size():
		if (cells[i] & 127) == Defs.MACH:
			world.cells[i] = 0
	machines.list.clear()
	for m in data.machines:
		if not Defs.machines.has(m.type):
			continue
		m.beh = Defs.machines[m.type].behavior
		m.buf = _keys_to_ids(m.buf)
		m.out = _keys_to_ids(m.out)
		machines.add_existing(m)
	machines.next_id = maxi(machines.next_id, int(data.get("next_id", 1)))
	inventories = {}
	for k in data.inventories:
		inventories[k] = _keys_to_ids(data.inventories[k])
	delivered = _keys_to_ids(data.delivered)
	tier = int(data.tier)
	world.mark_all_dirty()
	return true


func quit_to_menu() -> void:
	if is_host:
		save_game(true)
	Net.back_to_menu("")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_host and initialized:
		save_game(true)
