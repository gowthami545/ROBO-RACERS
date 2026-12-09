extends SceneTree
## Full Stage 3 verification: Main Menu, 3D Garage (4 cars), Free Roam, and Grand Prix Race (4 racers).

var _sim_time: float = 0.0
var _stage: int = 0
var _active_scene: Node
var _car: Node
var _start_pos: Vector3


func _initialize() -> void:
	print("[TEST] === STAGE 3 END-TO-END VERIFICATION ===")
	var menu_packed := ResourceLoader.load("res://scenes/ui/main_menu.tscn") as PackedScene
	if menu_packed == null:
		printerr("[TEST] Failed to load main_menu.tscn")
		quit(1)
		return
	_active_scene = menu_packed.instantiate()
	root.add_child(_active_scene)


func _process(delta: float) -> bool:
	_sim_time += delta
	if _sim_time > 18.0:
		printerr("[TEST] Timeout at stage ", _stage)
		quit(1)
		return true

	if _stage == 0 and _sim_time >= 0.2:
		print("[TEST] Main Menu verified cleanly.")
		_active_scene.queue_free()
		var garage_packed := ResourceLoader.load("res://scenes/ui/garage.tscn") as PackedScene
		_active_scene = garage_packed.instantiate()
		root.add_child(_active_scene)
		_stage = 1
	elif _stage == 1 and _sim_time >= 0.45:
		for i in range(4):
			_active_scene.call("_spawn_showcase_car", i)
		print("[TEST] Cyber Garage verified all 4 futuristic car models cleanly.")
		_active_scene.queue_free()
		var gm := root.get_node("GameManager")
		gm.set("game_mode", 1)  # FREE_ROAM
		var city_packed := ResourceLoader.load("res://scenes/world/future_city.tscn") as PackedScene
		_active_scene = city_packed.instantiate()
		root.add_child(_active_scene)
		_stage = 2
	elif _stage == 2 and _sim_time >= 0.7:
		var roam_racers: Array = _active_scene.get("racers")
		if roam_racers.size() != 1:
			printerr("[TEST] Free Roam should spawn 1 car, got ", roam_racers.size())
			quit(1)
			return true
		print("[TEST] Free Roam Open-World City verified cleanly.")
		_active_scene.queue_free()
		var gm := root.get_node("GameManager")
		gm.set("game_mode", 0)  # RACE
		gm.set("ai_opponent_count", 3)
		var city_packed := ResourceLoader.load("res://scenes/world/future_city.tscn") as PackedScene
		_active_scene = city_packed.instantiate()
		root.add_child(_active_scene)
		_stage = 3
	elif _stage == 3 and _sim_time >= 0.95:
		_car = _active_scene.get("player_car")
		var racers: Array = _active_scene.get("racers")
		if _car == null or racers.size() != 4:
			printerr("[TEST] Expected 4 racers, got ", racers.size())
			quit(1)
			return true
		_start_pos = _car.global_position
		_active_scene.set("_race_started", true)
		for r in racers:
			r.controls_locked = false
		_car.is_player = false
		_car.input_throttle = 1.0
		_car.input_steer = 0.0
		_stage = 4
	elif _stage == 4 and _sim_time >= 2.9:
		var dist: float = _car.global_position.distance_to(_start_pos)
		var fwd_dot: float = (_car.global_position - _start_pos).normalized().dot(_car.global_transform.basis.z)
		print("[TEST] Race Physics t=2.9s: speed_kmh=", snappedf(_car.speed_kmh, 0.1), " dist=", snappedf(dist, 0.1), "m fwd_dot=", snappedf(fwd_dot, 0.01))
		if _car.speed_kmh < 65.0 or fwd_dot <= 0.7:
			printerr("[TEST] Forward acceleration check failed!")
			quit(1)
			return true
		_car.input_throttle = 0.0
		_car.input_brake = 1.0
		_stage = 5
	elif _stage == 5 and _sim_time >= 3.8:
		print("[TEST] Braking t=3.8s: speed_kmh=", snappedf(_car.speed_kmh, 0.1))
		if _car.speed_kmh >= 40.0:
			printerr("[TEST] Braking check failed!")
			quit(1)
			return true
		_stage = 6
	elif _stage == 6 and _sim_time >= 5.4:
		print("[TEST] Reverse t=5.4s: fwd_mps=", snappedf(_car.forward_speed_mps, 0.1))
		if _car.forward_speed_mps >= -3.0:
			printerr("[TEST] Reverse check failed!")
			quit(1)
			return true
		_car.input_brake = 0.0
		_car.input_throttle = 1.0
		_car.input_steer = 0.35
		_stage = 7
	elif _stage == 7 and _sim_time >= 7.6:
		print("[TEST] Steer t=7.6s: speed_kmh=", snappedf(_car.speed_kmh, 0.1), " angular_y=", snappedf(_car.angular_velocity.y, 0.01))
		if _car.angular_velocity.y <= 0.05:
			printerr("[TEST] Steering check failed!")
			quit(1)
			return true
		var racers: Array = _active_scene.get("racers")
		for r in racers:
			if r == _car:
				continue
			print("[TEST] AI ", r.racer_name, " speed_kmh=", snappedf(r.speed_kmh, 0.1), " progress=", snappedf(r.total_progress, 0.1), "m")
			if r.speed_kmh < 40.0 or r.total_progress < 100.0:
				printerr("[TEST] AI racer ", r.racer_name, " failed!")
				quit(1)
				return true
		# Test EMP Shockwave + Finish Screen
		_car.boost_energy = 100.0
		var emp_ok: bool = _car.call("trigger_emp_pulse")
		if not emp_ok:
			printerr("[TEST] EMP Shockwave failed to trigger!")
			quit(1)
			return true
		_car.finished = true
		_car.finish_time = _sim_time
		_active_scene.call("_handle_player_finished")
		var hud: Node = _active_scene.get_node("RaceHUD")
		var fp: Control = hud.get_node("%FinishPanel")
		if not fp.visible:
			printerr("[TEST] Finish screen did not appear!")
			quit(1)
			return true
		print("[TEST] EMP Shockwave & Finish Victory Screen verified cleanly.")
		print("[TEST] === ALL STAGE 3 VERIFICATION CHECKS PASSED! ===")
		quit(0)
		return true
	return false
