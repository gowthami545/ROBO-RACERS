extends Node
## Manages both 6-letter Room Code WebSocket multiplayer and direct ENetMultiplayerPeer sessions.

signal lobby_updated
signal connection_succeeded
signal connection_failed(reason: String)
signal server_disconnected
signal upnp_resolved(status_text: String, external_ip: String)
signal race_starting
signal ws_status_changed(status_text: String)
signal ws_state_received(sender_pid: int, state: Dictionary)
signal ws_emp_received(pos: Vector3)

const DEFAULT_PORT := 7777
const MAX_CLIENTS := 7  # Up to 8 racers total
const DEFAULT_RELAY_URL := "ws://127.0.0.1:8080/ws"

var is_multiplayer: bool = false
var is_ws_mode: bool = false
var player_name: String = "RACER"
var fill_ai_bots: bool = true
var players: Dictionary = {}  # peer_id (int) -> Dictionary

# WebSocket Room Code state
var ws_relay_url: String = DEFAULT_RELAY_URL
var ws_room_code: String = ""
var ws_my_id: String = ""
var ws_host_id: String = ""
var ws_my_pid: int = 1
var _ws_id_to_pid: Dictionary = {}
var _ws: WebSocketPeer
var _ws_pending_action: Dictionary = {}
var _ws_connected_ok: bool = false
var _ws_ping_timer: float = 0.0

# ENet state
var _peer: ENetMultiplayerPeer
var _upnp_thread: Thread
var _upnp_active: bool = false
var _upnp_port: int = DEFAULT_PORT


func _ready() -> void:
	player_name = _default_name()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _exit_tree() -> void:
	leave_game()


func _process(delta: float) -> void:
	if not is_ws_mode or _ws == null:
		return
	_ws.poll()
	var st := _ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if not _ws_connected_ok:
			_ws_connected_ok = true
			_ws_ping_timer = 0.0
			if not _ws_pending_action.is_empty():
				_ws_send_json(_ws_pending_action)
				_ws_pending_action = {}
		_ws_ping_timer += delta
		if _ws_ping_timer >= 20.0:
			_ws_ping_timer = 0.0
			_ws_send_json({"type": "ping"})
		while _ws.get_available_packet_count() > 0:
			var raw := _ws.get_packet().get_string_from_utf8()
			_handle_ws_packet(raw)
	elif st == WebSocketPeer.STATE_CLOSED:
		var was_connected := _ws_connected_ok
		var was_in_room := not ws_room_code.is_empty()
		leave_game()
		if was_in_room or was_connected:
			server_disconnected.emit()
		else:
			connection_failed.emit("Cannot reach WebSocket relay server (%s)." % ws_relay_url)


func _default_name() -> String:
	var env_user := OS.get_environment("USERNAME")
	if env_user.is_empty():
		env_user = "RACER-%d" % (randi() % 900 + 100)
	return env_user.to_upper().substr(0, 14)


static func normalize_relay_url(raw: String) -> String:
	var s := raw.strip_edges()
	if s.is_empty():
		return DEFAULT_RELAY_URL
	var q_idx := s.find("?")
	if q_idx >= 0:
		s = s.substr(0, q_idx)
	if s.begins_with("https://"):
		s = "wss://" + s.substr(8)
	elif s.begins_with("http://"):
		s = "ws://" + s.substr(7)
	elif not s.begins_with("ws://") and not s.begins_with("wss://"):
		s = "wss://" + s
	if s.ends_with("/"):
		s = s.substr(0, s.length() - 1)
	if not s.ends_with("/ws"):
		s += "/ws"
	return s


func get_local_pid() -> int:
	if is_ws_mode:
		return ws_my_pid
	if multiplayer.has_multiplayer_peer():
		return multiplayer.get_unique_id()
	return 1


func is_local_host() -> bool:
	if is_ws_mode:
		return not ws_my_id.is_empty() and ws_my_id == ws_host_id
	return multiplayer.has_multiplayer_peer() and multiplayer.is_server()


func ws_create_room(relay_raw: String, p_name: String, car_idx: int, laps: int, theme_idx: int, ai_fill: bool) -> Error:
	leave_game()
	player_name = p_name.strip_edges().substr(0, 14)
	if player_name.is_empty():
		player_name = "HOST"
	GameManager.selected_car_index = car_idx
	GameManager.total_laps = laps
	GameManager.selected_theme_index = theme_idx
	fill_ai_bots = ai_fill

	ws_relay_url = normalize_relay_url(relay_raw)
	_ws = WebSocketPeer.new()
	var err := _ws.connect_to_url(ws_relay_url)
	if err != OK:
		_ws = null
		return err

	is_ws_mode = true
	is_multiplayer = true
	_ws_connected_ok = false
	_ws_pending_action = {
		"type": "create_room",
		"name": player_name,
		"car": car_idx,
		"laps": laps,
		"theme": theme_idx,
		"aiFill": ai_fill,
	}
	return OK


func ws_join_room(relay_raw: String, code: String, p_name: String, car_idx: int) -> Error:
	leave_game()
	player_name = p_name.strip_edges().substr(0, 14)
	if player_name.is_empty():
		player_name = "RACER"
	GameManager.selected_car_index = car_idx

	ws_relay_url = normalize_relay_url(relay_raw)
	_ws = WebSocketPeer.new()
	var err := _ws.connect_to_url(ws_relay_url)
	if err != OK:
		_ws = null
		return err

	is_ws_mode = true
	is_multiplayer = true
	_ws_connected_ok = false
	_ws_pending_action = {
		"type": "join_room",
		"code": code.strip_edges().to_upper(),
		"name": player_name,
		"car": car_idx,
	}
	return OK


func _ws_send_json(payload: Dictionary) -> void:
	if is_ws_mode and _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(JSON.stringify(payload))


func ws_send_state(state: Dictionary) -> void:
	var msg := state.duplicate()
	msg["type"] = "state"
	_ws_send_json(msg)


func ws_send_emp(pos: Vector3) -> void:
	_ws_send_json({"type": "emp", "pos": [pos.x, pos.z]})


func _handle_ws_packet(raw: String) -> void:
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var m: Dictionary = parsed
	var t := str(m.get("type", ""))

	if t == "welcome":
		ws_my_id = str(m.get("id", ""))
	elif t == "error":
		var msg_txt := str(m.get("message", "Relay error"))
		ws_status_changed.emit(msg_txt)
		if ws_room_code.is_empty():
			leave_game()
			connection_failed.emit(msg_txt)
	elif t == "room_state":
		var was_empty := ws_room_code.is_empty()
		_apply_ws_room_data(m)
		if was_empty and not ws_my_id.is_empty() and ws_my_id != ws_host_id:
			connection_succeeded.emit()
		lobby_updated.emit()
	elif t == "race_start":
		_apply_ws_room_data(m)
		GameManager.total_laps = clampi(int(m.get("laps", 3)), 1, 10)
		GameManager.selected_theme_index = clampi(int(m.get("theme", 0)), 0, GameManager.THEME_SPECS.size() - 1)
		fill_ai_bots = bool(m.get("aiFill", true))
		GameManager.game_mode = GameManager.GameMode.RACE
		race_starting.emit()
		get_tree().change_scene_to_file("res://scenes/world/future_city.tscn")
	elif t == "state":
		var sid := str(m.get("sender", ""))
		if _ws_id_to_pid.has(sid):
			ws_state_received.emit(int(_ws_id_to_pid[sid]), m)
	elif t == "emp":
		var arr: Array = m.get("pos", [0.0, 0.0])
		if arr.size() >= 2:
			ws_emp_received.emit(Vector3(float(arr[0]), 0.0, float(arr[1])))


func _apply_ws_room_data(m: Dictionary) -> void:
	ws_room_code = str(m.get("code", ""))
	ws_host_id = str(m.get("hostId", ""))
	fill_ai_bots = bool(m.get("aiFill", true))
	GameManager.total_laps = clampi(int(m.get("laps", GameManager.total_laps)), 1, 10)
	GameManager.selected_theme_index = clampi(int(m.get("theme", GameManager.selected_theme_index)), 0, GameManager.THEME_SPECS.size() - 1)

	players.clear()
	_ws_id_to_pid.clear()
	var raw_players: Array = m.get("players", [])
	var next_client_pid := 2
	for i in range(raw_players.size()):
		var p: Dictionary = raw_players[i]
		var sid := str(p.get("id", ""))
		var pid := 1 if sid == ws_host_id else next_client_pid
		if sid != ws_host_id:
			next_client_pid += 1
		_ws_id_to_pid[sid] = pid
		if sid == ws_my_id:
			ws_my_pid = pid
		players[pid] = {
			"ws_id": sid,
			"name": str(p.get("name", "RACER")),
			"car_index": clampi(int(p.get("car", 0)), 0, GameManager.CAR_SPECS.size() - 1),
			"ready": bool(p.get("ready", false)),
			"slot": int(p.get("slot", i)),
		}


func host_game(port: int, p_name: String, car_idx: int) -> Error:
	leave_game()
	player_name = p_name.strip_edges().substr(0, 14)
	if player_name.is_empty():
		player_name = "HOST"

	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		_peer = null
		return err

	multiplayer.multiplayer_peer = _peer
	is_ws_mode = false
	is_multiplayer = true
	players.clear()
	players[1] = {
		"name": player_name,
		"car_index": car_idx,
		"ready": true,
		"slot": 0,
	}
	lobby_updated.emit()
	_start_upnp_async(port)
	return OK


func join_game(ip: String, port: int, p_name: String, car_idx: int) -> Error:
	leave_game()
	player_name = p_name.strip_edges().substr(0, 14)
	if player_name.is_empty():
		player_name = "GUEST"

	var clean_ip := ip.strip_edges()
	if clean_ip.is_empty():
		clean_ip = "127.0.0.1"

	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(clean_ip, port)
	if err != OK:
		_peer = null
		return err

	multiplayer.multiplayer_peer = _peer
	is_ws_mode = false
	is_multiplayer = true
	GameManager.selected_car_index = car_idx
	return OK


func leave_game() -> void:
	if _upnp_thread and _upnp_thread.is_started():
		_upnp_thread.wait_to_finish()
	_upnp_thread = null
	_upnp_active = false

	if _ws != null:
		if is_ws_mode and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN and not ws_room_code.is_empty():
			_ws.send_text(JSON.stringify({"type": "leave_room"}))
		_ws.close()
		_ws = null
	ws_room_code = ""
	ws_my_id = ""
	ws_host_id = ""
	ws_my_pid = 1
	_ws_id_to_pid.clear()
	_ws_pending_action = {}
	_ws_connected_ok = false
	is_ws_mode = false

	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	_peer = null
	players.clear()
	is_multiplayer = false


func get_local_ipv4_addresses() -> PackedStringArray:
	var result := PackedStringArray()
	for addr in IP.get_local_addresses():
		if addr.contains(".") and not addr.begins_with("127.") and not addr.begins_with("169.254."):
			result.append(addr)
	if result.is_empty():
		result.append("127.0.0.1")
	return result


func set_local_car(car_idx: int) -> void:
	GameManager.selected_car_index = car_idx
	if not is_multiplayer:
		return
	if is_ws_mode:
		var me: Dictionary = players.get(ws_my_pid, {})
		_ws_send_json({
			"type": "update_profile",
			"name": player_name,
			"car": car_idx,
			"ready": bool(me.get("ready", false)),
		})
	elif multiplayer.is_server():
		if players.has(1):
			players[1]["car_index"] = car_idx
			_broadcast_roster()
	else:
		_rpc_update_client_profile.rpc_id(1, player_name, car_idx, bool(players.get(multiplayer.get_unique_id(), {}).get("ready", false)))


func set_local_ready(ready: bool) -> void:
	if not is_multiplayer:
		return
	if is_ws_mode:
		_ws_send_json({
			"type": "update_profile",
			"name": player_name,
			"car": GameManager.selected_car_index,
			"ready": ready,
		})
	elif not multiplayer.is_server():
		_rpc_update_client_profile.rpc_id(1, player_name, GameManager.selected_car_index, ready)


func host_start_race() -> void:
	if not is_multiplayer or not is_local_host():
		return
	if is_ws_mode:
		_ws_send_json({"type": "start_race"})
		return

	var sorted_ids := players.keys()
	sorted_ids.sort()
	for i in range(sorted_ids.size()):
		var pid: int = int(sorted_ids[i])
		players[pid]["slot"] = i
	_rpc_begin_race.rpc(players, GameManager.total_laps, fill_ai_bots, GameManager.selected_theme_index)


func _on_peer_connected(_id: int) -> void:
	if multiplayer.is_server():
		pass


func _on_peer_disconnected(id: int) -> void:
	if players.has(id):
		players.erase(id)
		if multiplayer.is_server():
			_broadcast_roster()
		else:
			lobby_updated.emit()


func _on_connected_to_server() -> void:
	connection_succeeded.emit()
	_rpc_register_player.rpc_id(1, player_name, GameManager.selected_car_index)


func _on_connection_failed() -> void:
	leave_game()
	connection_failed.emit("Could not reach host IP/port. Check firewall, port forwarding, or VPN.")


func _on_server_disconnected() -> void:
	leave_game()
	server_disconnected.emit()


@rpc("any_peer", "reliable")
func _rpc_register_player(p_name: String, car_idx: int) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	players[sender] = {
		"name": p_name.strip_edges().substr(0, 14),
		"car_index": clampi(car_idx, 0, GameManager.CAR_SPECS.size() - 1),
		"ready": false,
		"slot": players.size(),
	}
	_broadcast_roster()


@rpc("any_peer", "reliable")
func _rpc_update_client_profile(p_name: String, car_idx: int, ready: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	players[sender]["name"] = p_name.strip_edges().substr(0, 14)
	players[sender]["car_index"] = clampi(car_idx, 0, GameManager.CAR_SPECS.size() - 1)
	players[sender]["ready"] = ready
	_broadcast_roster()


func _broadcast_roster() -> void:
	if multiplayer.is_server():
		_rpc_sync_roster.rpc(players)


@rpc("authority", "call_local", "reliable")
func _rpc_sync_roster(roster: Dictionary) -> void:
	players = roster.duplicate(true)
	lobby_updated.emit()


@rpc("authority", "call_local", "reliable")
func _rpc_begin_race(roster: Dictionary, laps: int, ai_fill: bool, theme_idx: int) -> void:
	players = roster.duplicate(true)
	GameManager.total_laps = laps
	GameManager.selected_theme_index = clampi(theme_idx, 0, GameManager.THEME_SPECS.size() - 1)
	fill_ai_bots = ai_fill
	GameManager.game_mode = GameManager.GameMode.RACE
	race_starting.emit()
	get_tree().change_scene_to_file("res://scenes/world/future_city.tscn")


func _start_upnp_async(port: int) -> void:
	_upnp_port = port
	_upnp_thread = Thread.new()
	_upnp_thread.start(_upnp_worker.bind(port))


func _upnp_worker(port: int) -> void:
	var upnp := UPNP.new()
	var disc_err := upnp.discover(2000, 2, "InternetGatewayDevice")
	if disc_err != UPNP.UPNP_RESULT_SUCCESS:
		call_deferred("_finish_upnp", "UPnP unavailable (use Port Forward UDP %d or Tailscale/ZeroTier)" % port, "")
		return

	var gw := upnp.get_gateway()
	if gw == null or not gw.is_valid_gateway():
		call_deferred("_finish_upnp", "No UPnP gateway found (forward UDP %d or use VPN)" % port, "")
		return

	var map_err := upnp.add_port_mapping(port, port, "RoboRacersFutureDrive", "UDP", 0)
	var ext_ip := upnp.query_external_address()
	if map_err == UPNP.UPNP_RESULT_SUCCESS:
		call_deferred("_finish_upnp", "UPnP Port %d UDP OPEN! Share Public IP:" % port, ext_ip)
	else:
		call_deferred("_finish_upnp", "UPnP map blocked (code %d). Forward UDP %d manually." % [map_err, port], ext_ip)


func _finish_upnp(status_text: String, ext_ip: String) -> void:
	_upnp_active = not ext_ip.is_empty()
	upnp_resolved.emit(status_text, ext_ip)
