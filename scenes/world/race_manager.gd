extends Node3D
class_name RaceManager
## Orchestrates city generation, racer spawning, countdown, checkpoints, laps, and standings.

const ROBO_CAR_SCENE: PackedScene = preload("res://scenes/vehicles/robo_car.tscn")
const AI_CONTROLLER_SCRIPT = preload("res://scenes/vehicles/ai_controller.gd")

@onready var _city: FutureCity = $FutureCity
@onready var _camera: ChaseCamera = $ChaseCamera
@onready var _hud: RaceHUD = $RaceHUD

var racers: Array[RoboCar] = []
var player_car: RoboCar
var _lap_start_times: Dictionary = {}
var _player_best_lap: float = -1.0

var _race_started: bool = false
var _race_time: float = 0.0
var _free_roam: bool = false
var _lights_step: int = 0
var _lights_timer: float = 0.0
var _lights_hold: float = 0.8
var _jump_penalty_applied: bool = false
var _winner_declared: bool = false
var _finish_countdown: float = -1.0
var _finish_counter: int = 0
var _player_finish_is_record: bool = false
var _player_finish_highlights: String = ""
var _player_credits_awarded: bool = false


func _ready() -> void:
	_free_roam = (GameManager.game_mode == GameManager.GameMode.FREE_ROAM)
	_city.build_environment(_free_roam)

	for cp in _city.checkpoints:
		cp.checkpoint_entered.connect(_on_checkpoint_entered)

	_spawn_racers()

	_camera.set_target(player_car)
	_camera.camera_mode_changed.connect(_hud.show_camera_toast)

	_hud.setup_minimap(_city.track_points, racers)
	_hud.restart_requested.connect(_on_restart_requested)
	_hud.main_menu_requested.connect(_on_main_menu_requested)
	_hud.garage_requested.connect(_on_garage_requested)

	if NetworkManager.is_multiplayer:
		NetworkManager.server_disconnected.connect(_on_server_disconnected)
		if NetworkManager.is_ws_mode:
			NetworkManager.ws_state_received.connect(_on_ws_state_received)
			NetworkManager.ws_emp_received.connect(_on_ws_emp_received)
		else:
			multiplayer.peer_disconnected.connect(_on_peer_disconnected)

	if _free_roam:
		_race_started = true
		player_car.controls_locked = false
		_hud.set_free_roam_mode()
		_hud.show_banner("FREE ROAM", Color(0.2, 1.0, 0.7), 1.6)
	else:
		_start_countdown()


func _spawn_racers() -> void:
	racers.clear()
	if NetworkManager.is_multiplayer:
		_spawn_multiplayer_racers()
		return
	var ai_count := 0 if _free_roam else GameManager.ai_opponent_count
	var total_slots := 1 + ai_count

	# Spawn AI opponents ahead of player on grid, player at last slot for exciting overtakes
	var ai_names := ["NEXUS-AI", "KINETIX-BOT", "CYBER-V8", "PULSE-DRONE"]
	var ai_slot := 0
	for i in range(ai_count):
		var ai_car := ROBO_CAR_SCENE.instantiate() as RoboCar
		ai_car.is_player = false
		ai_car.racer_name = ai_names[i % ai_names.size()]
		var ai_car_idx := (GameManager.selected_car_index + i + 1) % GameManager.CAR_SPECS.size()
		ai_car.car_index = ai_car_idx
		ai_car.transform = _city.get_spawn_transform(ai_slot)
		ai_car.controls_locked = true
		add_child(ai_car)

		var ctrl := Node.new()
		ctrl.set_script(AI_CONTROLLER_SCRIPT)
		ctrl.name = "AIController"
		ai_car.add_child(ctrl)
		ctrl.setup(ai_car, _city, i, racers)

		_init_car_race_state(ai_car)
		racers.append(ai_car)
		ai_slot += 1

	# Spawn Player
	player_car = ROBO_CAR_SCENE.instantiate() as RoboCar
	player_car.is_player = true
	player_car.racer_name = GameManager.get_selected_car_spec().get("name", "PLAYER")
	player_car.car_index = GameManager.selected_car_index
	player_car.transform = _city.get_spawn_transform(total_slots - 1)
	player_car.controls_locked = not _free_roam
	add_child(player_car)

	_init_car_race_state(player_car)
	racers.append(player_car)
	_refresh_checkpoint_highlight()


func _spawn_multiplayer_racers() -> void:
	var my_id := NetworkManager.get_local_pid()
	var is_host := NetworkManager.is_local_host()
	var peer_ids := NetworkManager.players.keys()
	peer_ids.sort()

	var slot := 0
	for pid_val in peer_ids:
		var pid := int(pid_val)
		var info: Dictionary = NetworkManager.players[pid]
		var car := ROBO_CAR_SCENE.instantiate() as RoboCar
		car.name = "Car_Peer_%d" % pid
		car.racer_name = str(info.get("name", "RACER"))
		car.car_index = int(info.get("car_index", 0))
		car.owner_peer_id = pid
		car.transform = _city.get_spawn_transform(slot)
		car.controls_locked = not _free_roam

		if pid == my_id:
			car.is_player = true
			car.is_remote_proxy = false
			player_car = car
		else:
			car.is_player = false
			car.is_remote_proxy = true

		add_child(car)
		_init_car_race_state(car)
		racers.append(car)
		slot += 1

	# Optional AI Backfill up to 4 racers (Host authoritative)
	if NetworkManager.fill_ai_bots and not _free_roam:
		var ai_count := maxi(0, 4 - peer_ids.size())
		var ai_names := ["NEXUS-AI", "KINETIX-BOT", "CYBER-V8", "PULSE-DRONE"]
		for i in range(ai_count):
			var ai_car := ROBO_CAR_SCENE.instantiate() as RoboCar
			ai_car.name = "Car_AI_%d" % i
			ai_car.is_player = false
			ai_car.racer_name = ai_names[i % ai_names.size()]
			ai_car.car_index = (i + 1) % GameManager.CAR_SPECS.size()
			ai_car.owner_peer_id = 1
			ai_car.transform = _city.get_spawn_transform(slot)
			ai_car.controls_locked = true
			ai_car.is_remote_proxy = not is_host
			add_child(ai_car)

			if is_host:
				var ctrl := Node.new()
				ctrl.set_script(AI_CONTROLLER_SCRIPT)
				ctrl.name = "AIController"
				ai_car.add_child(ctrl)
				ctrl.setup(ai_car, _city, i, racers)

			_init_car_race_state(ai_car)
			racers.append(ai_car)
			slot += 1

	_refresh_checkpoint_highlight()


func _init_car_race_state(car: RoboCar) -> void:
	car.current_lap = 1
	car.next_checkpoint_idx = 1 if _city.checkpoints.size() > 1 else 0
	car.checkpoints_passed_in_lap = 0
	car.finished = false
	car.finish_time = 0.0
	car.finish_order = 0
	car.total_progress = 0.0
	car.last_safe_transform = car.global_transform
	car.penalty_seconds = 0.0
	car.track_limit_strikes = 0
	car.track_warn_cooldown = 0.0
	car.off_track_timer = 0.0
	car.drs_active = false
	car.best_lap_time = -1.0
	_lap_start_times[car] = 0.0
	if not car.emp_triggered.is_connected(_on_car_emp_triggered):
		car.emp_triggered.connect(_on_car_emp_triggered)


func _start_countdown() -> void:
	_race_started = false
	_race_time = 0.0
	_lights_step = 0
	_lights_timer = 0.0
	_lights_hold = randf_range(0.55, 1.20)
	_jump_penalty_applied = false
	_hud.set_f1_lights(0, true)
	var theme_name := str(GameManager.get_selected_theme_spec()["name"])
	var brief := "%s  |  %d LAPS  |  WAIT FOR LIGHTS OUT!" % [theme_name, GameManager.total_laps]
	_hud.show_banner("GRID READY", Color(0.0, 0.95, 1.0), 1.05, brief)
	AudioManager.play_sfx("countdown", -6.0, 0.95)


func _process(delta: float) -> void:
	if not _race_started and not _free_roam:
		if _lights_step >= 1 and Input.is_action_pressed("accelerate") and not _jump_penalty_applied and is_instance_valid(player_car):
			_jump_penalty_applied = true
			player_car.penalty_seconds += 5.0
			AudioManager.play_sfx("emp", -4.0, 0.65)
			_hud.show_banner("JUMP START!", Color(1.0, 0.25, 0.35), 1.35, "+5.0s TIME PENALTY APPLIED")

		_lights_timer += delta
		if _lights_step < 5 and _lights_timer >= 0.65:
			_lights_timer = 0.0
			_lights_step += 1
			_hud.set_f1_lights(_lights_step, true)
			AudioManager.play_sfx("countdown", -4.0, 0.95 + float(_lights_step) * 0.04)
		elif _lights_step == 5 and _lights_timer >= _lights_hold:
			_race_started = true
			_hud.set_f1_lights(0, false)
			for car in racers:
				car.controls_locked = false
				_lap_start_times[car] = 0.0
			var sub_go := "AWAY WE GO! (+5s JUMP START PENALTY)" if _jump_penalty_applied else "AND AWAY WE GO!"
			_hud.show_banner("LIGHTS OUT!", Color(0.2, 1.0, 0.55), 1.1, sub_go)
			AudioManager.play_sfx("go", -3.0, 1.0)
	else:
		_race_time += delta
		if _finish_countdown > 0.0 and is_instance_valid(player_car) and not player_car.finished:
			_finish_countdown -= delta
			if _finish_countdown <= 0.0:
				player_car.finished = true
				player_car.finish_time = _race_time
				_finish_counter += 1
				player_car.finish_order = _finish_counter
				_handle_player_finished()

	_update_progress_and_hud(delta)


func _update_progress_and_hud(delta: float) -> void:
	var track_len := maxf(1.0, _city.track_length)
	var cp_count := maxi(1, _city.checkpoints.size())

	# Track limits (Player) & DRS detection (all active racers)
	if _race_started and not _free_roam and is_instance_valid(player_car) and not player_car.finished:
		player_car.track_warn_cooldown = maxf(0.0, player_car.track_warn_cooldown - delta)
		var lat := _city.get_track_lateral_distance(player_car.global_position)
		if lat > FutureCity.TRACK_WIDTH * 0.435 and player_car.speed_kmh > 45.0:
			player_car.off_track_timer += delta
			if player_car.off_track_timer > 0.35 and player_car.track_warn_cooldown <= 0.0:
				player_car.off_track_timer = 0.0
				player_car.track_warn_cooldown = 2.4
				player_car.track_limit_strikes += 1
				if player_car.track_limit_strikes % 3 == 0:
					player_car.penalty_seconds += 5.0
					AudioManager.play_sfx("emp", -4.0, 0.65)
					_hud.show_banner("TRACK LIMITS +5s PENALTY", Color(1.0, 0.35, 0.25), 1.6, "STRIKE %d  —  TOTAL PENALTY: +%ds" % [player_car.track_limit_strikes, int(player_car.penalty_seconds)])
				else:
					AudioManager.play_sfx("countdown", -6.0, 0.85)
					_hud.show_banner("TRACK LIMITS WARNING", Color(1.0, 0.85, 0.2), 1.2, "STRIKE %d OF 3 (3RD = +5s PENALTY)" % (player_car.track_limit_strikes % 3))
		else:
			player_car.off_track_timer = 0.0

	for car in racers:
		if not is_instance_valid(car):
			continue
		if car.finished and car.finish_order == 0:
			_finish_counter += 1
			car.finish_order = _finish_counter
		if car.finished and not _winner_declared and not car.is_player:
			_announce_first_finisher(car)
		if car.is_remote_proxy:
			continue
		if car.finished:
			car.drs_active = false
			car.total_progress = float(GameManager.total_laps + 2) * track_len - (car.finish_time + car.penalty_seconds) * 0.001
		else:
			var drs := false
			if (car.next_checkpoint_idx == 1 or car.next_checkpoint_idx == 5) and car.emp_slow_timer <= 0.0:
				for rival in racers:
					if is_instance_valid(rival) and rival != car and rival.total_progress > car.total_progress and rival.global_position.distance_to(car.global_position) <= 32.0:
						drs = true
						break
			car.drs_active = drs

			var offset := _city.get_closest_track_distance(car.global_position)
			if _city.get_track_lateral_distance(car.global_position) < FutureCity.TRACK_WIDTH * 0.55:
				car.last_safe_transform = _city.get_closest_forward_transform(car.global_position)
			if car.checkpoints_passed_in_lap == 0 and car.next_checkpoint_idx == 1 and offset > track_len * 0.75:
				offset = maxf(-45.0, offset - track_len)
			elif car.checkpoints_passed_in_lap >= cp_count - 2 and offset < track_len * 0.25:
				offset += track_len
			car.total_progress = float(car.current_lap - 1) * track_len + offset

	var sorted := _get_sorted_racers()
	var rank := _get_player_rank(sorted)
	var current_lap_time := _race_time - float(_lap_start_times.get(player_car, 0.0))
	var best_to_show := _player_best_lap if _player_best_lap > 0.0 else GameManager.best_lap_time
	_hud.update_race_hud(
		player_car,
		rank,
		racers.size(),
		player_car.current_lap,
		GameManager.total_laps,
		_race_time,
		current_lap_time,
		best_to_show,
		_free_roam,
		sorted,
		_race_started,
		_winner_declared,
		cp_count
	)
	if is_instance_valid(player_car) and player_car.finished:
		var official_time := player_car.finish_time + player_car.penalty_seconds
		_hud.update_finish_results(rank, racers.size(), official_time, best_to_show, _build_standings_data(sorted), _player_finish_is_record, _player_finish_highlights)


func _get_player_rank(sorted_list: Array[RoboCar] = []) -> int:
	var sorted := sorted_list if not sorted_list.is_empty() else _get_sorted_racers()
	for i in range(sorted.size()):
		if sorted[i] == player_car:
			return i + 1
	return 1


func _get_sorted_racers() -> Array[RoboCar]:
	var arr := racers.duplicate()
	arr.sort_custom(func(a: RoboCar, b: RoboCar) -> bool:
		if a.finished != b.finished:
			return a.finished
		if a.finished and b.finished:
			var ta := a.finish_time + a.penalty_seconds
			var tb := b.finish_time + b.penalty_seconds
			if absf(ta - tb) > 0.001:
				return ta < tb
			if a.finish_order > 0 and b.finish_order > 0 and a.finish_order != b.finish_order:
				return a.finish_order < b.finish_order
			return a.name < b.name
		return a.total_progress > b.total_progress
	)
	return arr


func _on_checkpoint_entered(car: RoboCar, idx: int) -> void:
	if not _race_started or _free_roam or car.finished or car.is_remote_proxy:
		return
	if idx != car.next_checkpoint_idx:
		return

	car.last_safe_transform = _city.get_closest_forward_transform(car.global_position)
	car.checkpoints_passed_in_lap += 1

	var cp_count := _city.checkpoints.size()
	if idx == 0:
		# Completed a full lap across Finish Line
		var lap_time := _race_time - float(_lap_start_times.get(car, 0.0))
		_lap_start_times[car] = _race_time
		if car.best_lap_time < 0.0 or lap_time < car.best_lap_time:
			car.best_lap_time = lap_time

		if car.is_player:
			if _player_best_lap < 0.0 or lap_time < _player_best_lap:
				_player_best_lap = lap_time
			var is_new_record := GameManager.record_lap_time(lap_time)
			if car.current_lap < GameManager.total_laps:
				AudioManager.play_sfx("lap", -4.0, 1.0)
				if car.current_lap + 1 == GameManager.total_laps:
					_hud.show_banner("FINAL LAP!", Color(1.0, 0.85, 0.15), 1.6, "LAP %d/%d%s" % [car.current_lap + 1, GameManager.total_laps, "  •  NEW BEST LAP!" if is_new_record else ""])
				else:
					var lap_msg := "LAP %d / %d" % [car.current_lap + 1, GameManager.total_laps]
					_hud.show_banner(lap_msg, Color(0.0, 0.95, 1.0), 1.4, "BEST LAP!" if is_new_record else "")

		car.current_lap += 1
		car.checkpoints_passed_in_lap = 0
		car.next_checkpoint_idx = 1 if cp_count > 1 else 0

		if car.current_lap > GameManager.total_laps:
			car.finished = true
			car.finish_time = _race_time
			_finish_counter += 1
			car.finish_order = _finish_counter
			if car.is_player:
				_winner_declared = true
				_handle_player_finished()
			elif not _winner_declared:
				_announce_first_finisher(car)
	else:
		car.next_checkpoint_idx = (idx + 1) % cp_count
		if car.is_player:
			AudioManager.play_sfx("checkpoint", -10.0, 1.0)

	if car.is_player:
		_refresh_checkpoint_highlight()


func _refresh_checkpoint_highlight() -> void:
	if not is_instance_valid(player_car):
		return
	for cp in _city.checkpoints:
		cp.set_highlighted(cp.checkpoint_index == player_car.next_checkpoint_idx and not _free_roam)


func _on_car_emp_triggered(source_car: RoboCar) -> void:
	if not is_instance_valid(source_car):
		return
	var hits := 0
	for c in racers:
		if not is_instance_valid(c) or c == source_car:
			continue
		if c.global_position.distance_to(source_car.global_position) <= 16.0:
			c.receive_emp_hit()
			hits += 1
			source_car.emp_hits_landed += 1
			if c == player_car:
				_hud.show_banner("EMP HIT!", Color(1.0, 0.35, 0.35), 1.0, "THRUSTERS DISRUPTED FOR 1.6s")
	if source_car == player_car:
		if hits > 0:
			_hud.show_banner("EMP SHOCKWAVE!", Color(0.0, 0.95, 1.0), 1.0, "%d RIVAL DISRUPTED" % hits)
		else:
			_hud.show_banner("EMP PULSE", Color(0.0, 0.85, 1.0), 0.7, "NO RIVALS IN 16m RANGE")


func _announce_first_finisher(winner: RoboCar) -> void:
	_winner_declared = true
	_finish_countdown = 15.0
	AudioManager.play_sfx("lap", -3.0, 1.1)
	_hud.show_banner("%s WINS!" % winner.racer_name, Color(1.0, 0.55, 0.2), 2.2, "15 SECONDS TO CROSS THE FINISH LINE!")


func _handle_player_finished() -> void:
	AudioManager.play_sfx("finish", -3.0, 1.0)
	player_car.controls_locked = true
	_camera.victory_orbit = true
	_spawn_finish_fireworks()
	var official_time := player_car.finish_time + player_car.penalty_seconds
	_player_finish_is_record = GameManager.record_race_time(official_time)

	var sorted := _get_sorted_racers()
	var standings := _build_standings_data(sorted)
	var player_rank := _get_player_rank(sorted)
	var best_to_show := _player_best_lap if _player_best_lap > 0.0 else GameManager.best_lap_time

	if not _player_credits_awarded:
		_player_credits_awarded = true
		var cr_table := [1500, 1000, 650, 350]
		var credits_earned: int = cr_table[mini(player_rank - 1, cr_table.size() - 1)]
		GameManager.add_credits(credits_earned)

		var grade := "B"
		if player_rank == 1 and player_car.emp_hits_landed >= 1:
			grade = "S+"
		elif player_rank == 1:
			grade = "S"
		elif player_rank <= 2:
			grade = "A"

		var pen_txt := ("  |  PEN: +%ds" % int(player_car.penalty_seconds)) if player_car.penalty_seconds > 0.0 else ""
		_player_finish_highlights = "TOP SPEED: %d KM/H  |  DRIFT: %.1fs  |  EMP: %d%s  |  GRADE: %s  |  +%d CR" % [
			int(round(player_car.max_speed_reached)),
			player_car.total_drift_time,
			player_car.emp_hits_landed,
			pen_txt,
			grade,
			credits_earned,
		]

	_hud.show_finish_screen(player_rank, racers.size(), official_time, best_to_show, standings, _player_finish_is_record, _player_finish_highlights)


func _spawn_finish_fireworks() -> void:
	if not is_instance_valid(player_car):
		return
	var colors := [Color(1.0, 0.85, 0.2), Color(0.0, 0.95, 1.0), Color(1.0, 0.2, 0.8)]
	var offsets := [Vector3(-4.5, 5.5, 4.0), Vector3(4.5, 6.2, 4.0), Vector3(0.0, 7.2, 6.0)]
	for i in range(colors.size()):
		var gp := GPUParticles3D.new()
		gp.position = player_car.global_position + offsets[i]
		gp.amount = 42
		gp.lifetime = 1.6
		gp.explosiveness = 0.92
		gp.one_shot = false
		var pmat := ParticleProcessMaterial.new()
		pmat.direction = Vector3(0.0, 1.0, 0.0)
		pmat.spread = 180.0
		pmat.initial_velocity_min = 4.5
		pmat.initial_velocity_max = 9.5
		pmat.gravity = Vector3(0.0, -4.5, 0.0)
		pmat.scale_min = 0.6
		pmat.scale_max = 1.2
		gp.process_material = pmat

		var spark := BoxMesh.new()
		spark.size = Vector3(0.14, 0.14, 0.14)
		var smat := StandardMaterial3D.new()
		smat.albedo_color = colors[i]
		smat.emission_enabled = true
		smat.emission = colors[i]
		smat.emission_energy_multiplier = 2.8
		spark.material = smat
		gp.draw_pass_1 = spark
		add_child(gp)


func _build_standings_data(sorted_in: Array[RoboCar] = []) -> Array[Dictionary]:
	var sorted := sorted_in if not sorted_in.is_empty() else _get_sorted_racers()
	var best_lap_owner: RoboCar = null
	var best_lap_val := 999999.0
	for c in sorted:
		if is_instance_valid(c) and c.best_lap_time > 0.0 and c.best_lap_time < best_lap_val:
			best_lap_val = c.best_lap_time
			best_lap_owner = c

	var standings: Array[Dictionary] = []
	for c in sorted:
		if not is_instance_valid(c):
			continue
		standings.append({
			"name": c.racer_name,
			"chassis": str(c.spec.get("name", "ROBO-GT")),
			"finished": c.finished,
			"time": c.finish_time,
			"penalty": c.penalty_seconds,
			"fastest_lap": (c == best_lap_owner),
			"lap": mini(c.current_lap, GameManager.total_laps),
			"is_player": (c == player_car),
		})
	return standings


func _on_ws_state_received(sender_pid: int, state: Dictionary) -> void:
	var bot_key := str(state.get("bot", ""))
	if not bot_key.is_empty():
		for c in racers:
			if is_instance_valid(c) and c.name == bot_key and c.is_remote_proxy:
				c.apply_ws_state(state)
				return
		return
	for c in racers:
		if is_instance_valid(c) and c.owner_peer_id == sender_pid and not c.name.begins_with("Car_AI_") and c.is_remote_proxy:
			c.apply_ws_state(state)
			return


func _on_ws_emp_received(emp_pos: Vector3) -> void:
	if is_instance_valid(player_car) and player_car.global_position.distance_to(emp_pos) <= 16.0:
		player_car.receive_emp_hit()
		_hud.show_banner("EMP HIT!", Color(1.0, 0.35, 0.35), 1.0, "THRUSTERS DISRUPTED FOR 1.6s")


func _on_peer_disconnected(peer_id: int) -> void:
	for i in range(racers.size() - 1, -1, -1):
		var c := racers[i]
		if is_instance_valid(c) and c.owner_peer_id == peer_id and not c.name.begins_with("Car_AI_"):
			racers.remove_at(i)
			c.queue_free()
	_hud.setup_minimap(_city.track_points, racers)
	_hud.show_banner("RACER DISCONNECTED", Color(1.0, 0.55, 0.15), 1.6)


func _on_server_disconnected() -> void:
	_hud.show_banner("HOST DISCONNECTED", Color(1.0, 0.25, 0.3), 1.8)
	await get_tree().create_timer(1.5).timeout
	if is_inside_tree():
		_on_main_menu_requested()


func _on_restart_requested() -> void:
	if NetworkManager.is_multiplayer:
		if NetworkManager.is_local_host():
			NetworkManager.host_start_race()
		else:
			_hud.show_banner("WAITING FOR HOST...", Color(0.0, 0.9, 1.0), 1.4)
		return
	get_tree().reload_current_scene()


func _on_main_menu_requested() -> void:
	if NetworkManager.is_multiplayer:
		NetworkManager.leave_game()
	var menu_path := "res://scenes/ui/main_menu.tscn"
	if ResourceLoader.exists(menu_path):
		get_tree().change_scene_to_file(menu_path)
	else:
		get_tree().reload_current_scene()


func _on_garage_requested() -> void:
	if NetworkManager.is_multiplayer:
		NetworkManager.leave_game()
	var garage_path := "res://scenes/ui/garage.tscn"
	if ResourceLoader.exists(garage_path):
		get_tree().change_scene_to_file(garage_path)
	else:
		get_tree().reload_current_scene()
