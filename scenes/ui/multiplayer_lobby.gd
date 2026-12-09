extends Node3D
## Online Multiplayer Lobby (6-letter Room Code WebSocket Relay + Direct IP/LAN fallback + F1 Rules).

const ROBO_CAR_SCENE: PackedScene = preload("res://scenes/vehicles/robo_car.tscn")

@onready var _stage: Node3D = $ShowcaseStage
@onready var _cam: Camera3D = $Camera3D
@onready var _name_input: LineEdit = %NameInput
@onready var _car_label: Label = %CarLabel
@onready var _car_sub_label: Label = %CarSubLabel
@onready var _spd_bar: ProgressBar = %SpdBar
@onready var _acc_bar: ProgressBar = %AccBar
@onready var _han_bar: ProgressBar = %HanBar
@onready var _drf_bar: ProgressBar = %DrfBar
@onready var _connect_box: VBoxContainer = %ConnectBox
@onready var _room_box: VBoxContainer = %RoomBox
@onready var _relay_url_input: LineEdit = %RelayUrlInput
@onready var _join_code_input: LineEdit = %JoinCodeInput
@onready var _lan_box: VBoxContainer = %LanBox
@onready var _host_port_input: LineEdit = %HostPortInput
@onready var _join_ip_input: LineEdit = %JoinIPInput
@onready var _join_port_input: LineEdit = %JoinPortInput
@onready var _laps_btn: Button = %LapsBtn
@onready var _ai_fill_btn: Button = %AIFillBtn
@onready var _theme_btn: Button = %ThemeBtn
@onready var _cam_btn: Button = %CamBtn
@onready var _rules_panel: PanelContainer = %RulesPanel
@onready var _status_label: Label = %StatusLabel
@onready var _room_code_label: Label = %RoomCodeLabel
@onready var _ip_info_label: Label = %IPInfoLabel
@onready var _copy_ip_btn: Button = %CopyIPBtn
@onready var _roster_label: Label = %RosterLabel
@onready var _start_race_btn: Button = %StartRaceBtn
@onready var _ready_btn: Button = %ReadyBtn

var _preview_car: RoboCar
var _is_ready: bool = false
var _share_text: String = ""
var _cam_idx: int = 0


func _ready() -> void:
	ShowroomEnv.build_hangar(self, $Floor)
	_name_input.text = NetworkManager.player_name
	_relay_url_input.text = NetworkManager.ws_relay_url
	_host_port_input.text = str(NetworkManager.DEFAULT_PORT)
	_join_port_input.text = str(NetworkManager.DEFAULT_PORT)
	_join_ip_input.text = "127.0.0.1"

	NetworkManager.lobby_updated.connect(_refresh_room_ui)
	NetworkManager.connection_succeeded.connect(_on_connected)
	NetworkManager.connection_failed.connect(_on_conn_failed)
	NetworkManager.server_disconnected.connect(_on_server_disconnected)
	NetworkManager.upnp_resolved.connect(_on_upnp_resolved)
	NetworkManager.ws_status_changed.connect(func(msg: String) -> void: _status_label.text = msg)

	_spawn_preview_car()
	_refresh_config_buttons()
	_set_in_room(NetworkManager.is_multiplayer)


func _spawn_preview_car() -> void:
	if is_instance_valid(_preview_car):
		_preview_car.queue_free()
	_preview_car = ROBO_CAR_SCENE.instantiate() as RoboCar
	_preview_car.is_player = false
	_preview_car.showcase_mode = true
	_preview_car.car_index = GameManager.selected_car_index
	_stage.add_child(_preview_car)

	var spec := GameManager.get_selected_car_spec()
	_car_label.text = str(spec["name"])
	_car_label.add_theme_color_override("font_color", spec["accent_color"])
	_car_sub_label.text = str(spec.get("subtitle", "F1 Aero Hybrid"))
	_spd_bar.value = float(spec.get("stat_speed", 0.8)) * 100.0
	_acc_bar.value = float(spec.get("stat_accel", 0.8)) * 100.0
	_han_bar.value = float(spec.get("stat_handling", 0.8)) * 100.0
	_drf_bar.value = float(spec.get("stat_drift", 0.8)) * 100.0


func _process(delta: float) -> void:
	if is_instance_valid(_stage):
		_stage.rotate_y(delta * 0.35)


func _set_in_room(in_room: bool) -> void:
	_connect_box.visible = not in_room
	_room_box.visible = in_room
	if in_room:
		_refresh_room_ui()


func _refresh_config_buttons() -> void:
	_laps_btn.text = "LAPS: %d" % GameManager.total_laps
	_ai_fill_btn.text = "AI FILL: %s" % ("ON" if NetworkManager.fill_ai_bots else "OFF")
	var th := str(GameManager.get_selected_theme_spec()["name"])
	_theme_btn.text = "THEME: " + th.split(" ")[0]


func _refresh_room_ui() -> void:
	if NetworkManager.is_multiplayer and not _room_box.visible:
		_set_in_room(true)
		return
	var is_host := NetworkManager.is_local_host()
	_start_race_btn.visible = is_host
	_ready_btn.visible = not is_host
	_ready_btn.text = "READY: YES" if _is_ready else "READY: NO"
	_copy_ip_btn.visible = is_host or NetworkManager.is_ws_mode

	if NetworkManager.is_ws_mode and not NetworkManager.ws_room_code.is_empty():
		_room_code_label.visible = true
		_room_code_label.text = "ROOM CODE: %s" % NetworkManager.ws_room_code
		_share_text = NetworkManager.ws_room_code
		_ip_info_label.text = "Relay: %s\nShare Code %s with friends (%s, %d Laps)" % [
			NetworkManager.ws_relay_url,
			NetworkManager.ws_room_code,
			str(GameManager.get_selected_theme_spec()["name"]),
			GameManager.total_laps,
		]
		_status_label.text = "In Room %s! Waiting for host or players." % NetworkManager.ws_room_code
	else:
		_room_code_label.visible = false

	var lines: Array[String] = []
	var ids := NetworkManager.players.keys()
	ids.sort()
	for pid_val in ids:
		var pid := int(pid_val)
		var p: Dictionary = NetworkManager.players[pid]
		var spec := GameManager.get_car_spec(int(p.get("car_index", 0)))
		var tag := "[HOST]" if pid == 1 else ("[READY]" if bool(p.get("ready", false)) else "[WAIT]")
		lines.append("%s  %-14s  |  %s" % [tag, str(p.get("name", "RACER")), str(spec["name"])])

	if lines.is_empty():
		lines.append("Waiting for racers...")
	_roster_label.text = "\n".join(lines)


func _on_prev_car_pressed() -> void:
	GameManager.selected_car_index = (GameManager.selected_car_index - 1 + GameManager.CAR_SPECS.size()) % GameManager.CAR_SPECS.size()
	AudioManager.play_sfx("ui_click", -5.0, 0.95)
	_spawn_preview_car()
	NetworkManager.set_local_car(GameManager.selected_car_index)


func _on_next_car_pressed() -> void:
	GameManager.selected_car_index = (GameManager.selected_car_index + 1) % GameManager.CAR_SPECS.size()
	AudioManager.play_sfx("ui_click", -5.0, 1.05)
	_spawn_preview_car()
	NetworkManager.set_local_car(GameManager.selected_car_index)


func _on_laps_pressed() -> void:
	var options := [1, 2, 3, 5]
	var idx := options.find(GameManager.total_laps)
	GameManager.total_laps = options[(idx + 1) % options.size()]
	AudioManager.play_sfx("ui_click", -6.0)
	_refresh_config_buttons()


func _on_theme_pressed() -> void:
	GameManager.selected_theme_index = (GameManager.selected_theme_index + 1) % GameManager.THEME_SPECS.size()
	GameManager._save_records()
	AudioManager.play_sfx("ui_click", -6.0, 1.08)
	_refresh_config_buttons()


func _on_ai_fill_pressed() -> void:
	NetworkManager.fill_ai_bots = not NetworkManager.fill_ai_bots
	AudioManager.play_sfx("ui_click", -6.0)
	_refresh_config_buttons()


func _on_cam_pressed() -> void:
	_cam_idx = (_cam_idx + 1) % 3
	AudioManager.play_sfx("ui_click", -6.0)
	var names := ["GARAGE CAM: HERO", "GARAGE CAM: FRONT", "GARAGE CAM: TOP"]
	_cam_btn.text = names[_cam_idx]
	if _cam_idx == 0:
		_cam.position = Vector3(-1.35, 1.8, 5.65)
		_cam.rotation = Vector3(-0.18, -0.32, 0.0)
	elif _cam_idx == 1:
		_cam.position = Vector3(1.65, 1.2, 5.2)
		_cam.rotation = Vector3(-0.12, 0.0, 0.0)
	else:
		_cam.position = Vector3(1.65, 4.6, 3.2)
		_cam.rotation = Vector3(-0.92, 0.0, 0.0)


func _on_rules_pressed() -> void:
	AudioManager.play_sfx("ui_click", -6.0)
	_rules_panel.visible = not _rules_panel.visible


func _on_create_room_pressed() -> void:
	_status_label.text = "Connecting to relay & generating 6-letter Room Code..."
	var err := NetworkManager.ws_create_room(
		_relay_url_input.text,
		_name_input.text,
		GameManager.selected_car_index,
		GameManager.total_laps,
		GameManager.selected_theme_index,
		NetworkManager.fill_ai_bots
	)
	if err != OK:
		_status_label.text = "Could not connect to relay (err %d). Start web server or use LAN." % err


func _on_join_code_pressed() -> void:
	var code := _join_code_input.text.strip_edges().to_upper()
	if code.is_empty():
		_status_label.text = "Enter a 6-letter Room Code first!"
		return
	_status_label.text = "Joining Room %s..." % code
	var err := NetworkManager.ws_join_room(_relay_url_input.text, code, _name_input.text, GameManager.selected_car_index)
	if err != OK:
		_status_label.text = "Could not connect to relay (err %d)." % err


func _on_solo_pressed() -> void:
	NetworkManager.leave_game()
	GameManager.game_mode = GameManager.GameMode.RACE
	AudioManager.play_sfx("go", -5.0, 1.0)
	get_tree().change_scene_to_file("res://scenes/world/future_city.tscn")


func _on_toggle_lan_pressed() -> void:
	_lan_box.visible = not _lan_box.visible


func _on_host_pressed() -> void:
	var port := clampi(_host_port_input.text.to_int(), 1024, 65535)
	if port <= 0:
		port = NetworkManager.DEFAULT_PORT
	var err := NetworkManager.host_game(port, _name_input.text, GameManager.selected_car_index)
	if err != OK:
		_status_label.text = "Failed to host on UDP port %d (err %d)" % [port, err]
		return

	AudioManager.play_sfx("go", -6.0, 1.0)
	var locals := NetworkManager.get_local_ipv4_addresses()
	_share_text = "%s:%d" % [locals[0], port]
	_ip_info_label.text = "LAN IP: %s:%d\nChecking UPnP router port mapping..." % [locals[0], port]
	_status_label.text = "LAN Room created! Share IP & port %d with friends." % port
	_set_in_room(true)


func _on_join_pressed() -> void:
	var ip := _join_ip_input.text.strip_edges()
	var port := clampi(_join_port_input.text.to_int(), 1024, 65535)
	if port <= 0:
		port = NetworkManager.DEFAULT_PORT
	_status_label.text = "Connecting to %s:%d..." % [ip, port]
	var err := NetworkManager.join_game(ip, port, _name_input.text, GameManager.selected_car_index)
	if err != OK:
		_status_label.text = "Failed to start client (err %d)" % err


func _on_connected() -> void:
	AudioManager.play_sfx("checkpoint", -5.0)
	_is_ready = false
	if NetworkManager.is_ws_mode:
		_status_label.text = "Joined Room %s!" % NetworkManager.ws_room_code
	else:
		_status_label.text = "Connected to host!"
		_ip_info_label.text = "Connected to %s:%s" % [_join_ip_input.text.strip_edges(), _join_port_input.text.strip_edges()]
	_set_in_room(true)


func _on_conn_failed(reason: String) -> void:
	_status_label.text = reason
	_set_in_room(false)


func _on_server_disconnected() -> void:
	_status_label.text = "Host closed the room."
	_set_in_room(false)


func _on_upnp_resolved(status_text: String, ext_ip: String) -> void:
	if NetworkManager.is_ws_mode:
		return
	var locals := NetworkManager.get_local_ipv4_addresses()
	var port := clampi(_host_port_input.text.to_int(), 1024, 65535)
	if not ext_ip.is_empty():
		_share_text = "%s:%d" % [ext_ip, port]
		_ip_info_label.text = "%s %s:%d\nLAN IP: %s:%d" % [status_text, ext_ip, port, locals[0], port]
	else:
		_share_text = "%s:%d" % [locals[0], port]
		_ip_info_label.text = "%s\nLAN/VPN IP: %s:%d" % [status_text, locals[0], port]


func _on_copy_ip_pressed() -> void:
	if not _share_text.is_empty():
		DisplayServer.clipboard_set(_share_text)
		_status_label.text = "Copied %s to clipboard!" % _share_text
		AudioManager.play_sfx("ui_click", -5.0)


func _on_ready_pressed() -> void:
	_is_ready = not _is_ready
	AudioManager.play_sfx("ui_click", -5.0)
	NetworkManager.set_local_ready(_is_ready)
	_refresh_room_ui()


func _on_start_race_pressed() -> void:
	AudioManager.play_sfx("go", -4.0)
	NetworkManager.host_start_race()


func _on_leave_pressed() -> void:
	NetworkManager.leave_game()
	AudioManager.play_sfx("ui_click", -5.0)
	_status_label.text = "Left multiplayer room."
	_set_in_room(false)


func _on_back_pressed() -> void:
	NetworkManager.leave_game()
	AudioManager.play_sfx("ui_click", -5.0)
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
