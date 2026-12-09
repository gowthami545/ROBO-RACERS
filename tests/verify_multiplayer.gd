extends SceneTree
## Two-process real ENetMultiplayerPeer integration test (--role=host or --role=client).

var _role: String = "host"
var _sim_time: float = 0.0
var _phase: int = 0
var _race_started_local: bool = false
var _remote_initial_pos: Vector3 = Vector3.ZERO
var _remote_captured: bool = false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			_role = arg.split("=")[1]
	print("[MP_TEST:", _role, "] Starting...")
	call_deferred("change_scene_to_file", "res://scenes/ui/multiplayer_lobby.tscn")


var _passed: bool = false


func _process(delta: float) -> bool:
	_sim_time += delta
	if _passed and _sim_time >= 9.0:
		root.get_node("NetworkManager").call("leave_game")
		quit(0)
		return true
	if _sim_time > 18.0:
		printerr("[MP_TEST:", _role, "] Timeout at phase ", _phase)
		quit(1)
		return true

	var nm := root.get_node("NetworkManager")

	if _phase == 0:
		if _role == "host" and _sim_time >= 0.2:
			var err: int = nm.call("host_game", 7788, "HOST_BOT", 0)
			if err != OK:
				printerr("[MP_TEST:host] host_game failed: ", err)
				quit(1)
				return true
			print("[MP_TEST:host] Server listening on 7788")
			_phase = 1
		elif _role == "client" and _sim_time >= 0.6:
			var err: int = nm.call("join_game", "127.0.0.1", 7788, "FRIEND_BOT", 1)
			if err != OK:
				printerr("[MP_TEST:client] join_game failed: ", err)
				quit(1)
				return true
			print("[MP_TEST:client] Connecting to 127.0.0.1:7788")
			_phase = 1
	elif _phase == 1:
		if _role == "host":
			var players: Dictionary = nm.get("players")
			if players.size() >= 2:
				print("[MP_TEST:host] Client connected! Roster size=", players.size(), " -> Starting race!")
				nm.set("fill_ai_bots", true)
				nm.call("host_start_race")
				_phase = 2
		else:
			if current_scene and current_scene.name == "RaceWorld":
				print("[MP_TEST:client] Entered RaceWorld!")
				_phase = 2
	elif _phase == 2 and _sim_time >= 4.0:
		if current_scene == null or current_scene.name != "RaceWorld":
			return false
		if not _race_started_local:
			_race_started_local = true
			current_scene.set("_race_started", true)
			var racers: Array = current_scene.get("racers")
			if racers.size() != 4:
				printerr("[MP_TEST:", _role, "] Expected 4 racers (2 human + 2 AI), got ", racers.size())
				quit(1)
				return true
			for r in racers:
				r.controls_locked = false
			var my_car: Node = current_scene.get("player_car")
			my_car.is_player = false
			my_car.input_throttle = 1.0
			print("[MP_TEST:", _role, "] Driving ", my_car.name, " with ", racers.size(), " racers on grid!")

		var racers_arr: Array = current_scene.get("racers")
		var my_car_ref: Node = current_scene.get("player_car")
		for r in racers_arr:
			if r != my_car_ref and r.name.begins_with("Car_Peer_"):
				if not _remote_captured:
					_remote_initial_pos = r.global_position
					_remote_captured = true
				elif not _passed and _sim_time >= 7.0:
					var moved: float = r.global_position.distance_to(_remote_initial_pos)
					print("[MP_TEST:", _role, "] Remote peer ", r.name, " moved ", snappedf(moved, 0.1), "m (speed=", snappedf(r.speed_kmh, 0.1), " km/h)")
					if moved < 5.0:
						printerr("[MP_TEST:", _role, "] Remote peer did not sync movement!")
						quit(1)
						return true
					print("[MP_TEST:", _role, "] PASS!")
					_passed = true
	return false
