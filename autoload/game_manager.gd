extends Node
## Global state, car specifications, input bindings, and best-time persistence.

enum GameMode {
	RACE,
	FREE_ROAM,
}

const CAR_SPECS: Array[Dictionary] = [
	{
		"id": "apex_01",
		"name": "APEX-F1 AMR-23",
		"subtitle": "Emerald-Lime Ground-Effect GP",
		"body_color": Color(0.04, 0.37, 0.33),
		"accent_color": Color(0.83, 0.94, 0.12),
		"trim_color": Color(0.08, 0.09, 0.12),
		"chassis_style": 0,
		"max_speed_kmh": 255.0,
		"engine_force": 5500.0,
		"brake_force": 145.0,
		"steer_angle_deg": 30.0,
		"handling": 0.88,
		"drift_factor": 0.78,
		"mass": 1220.0,
		"stat_speed": 0.84,
		"stat_accel": 0.82,
		"stat_handling": 0.88,
		"stat_drift": 0.78,
	},
	{
		"id": "volt_x",
		"name": "SCUDERIA VOLT-F1",
		"subtitle": "Crimson High-Downforce Formula",
		"body_color": Color(0.62, 0.06, 0.10),
		"accent_color": Color(1.0, 0.84, 0.18),
		"trim_color": Color(0.08, 0.08, 0.10),
		"chassis_style": 1,
		"max_speed_kmh": 248.0,
		"engine_force": 5950.0,
		"brake_force": 150.0,
		"steer_angle_deg": 33.0,
		"handling": 0.92,
		"drift_factor": 0.92,
		"mass": 1160.0,
		"stat_speed": 0.78,
		"stat_accel": 0.92,
		"stat_handling": 0.92,
		"stat_drift": 0.95,
	},
	{
		"id": "titan_9",
		"name": "TITAN-F1 PAPAYA",
		"subtitle": "Papaya-Carbon Top-Speed Spec",
		"body_color": Color(0.84, 0.34, 0.04),
		"accent_color": Color(0.08, 0.78, 1.0),
		"trim_color": Color(0.09, 0.09, 0.11),
		"chassis_style": 2,
		"max_speed_kmh": 276.0,
		"engine_force": 6300.0,
		"brake_force": 155.0,
		"steer_angle_deg": 28.0,
		"handling": 0.78,
		"drift_factor": 0.70,
		"mass": 1350.0,
		"stat_speed": 0.98,
		"stat_accel": 0.86,
		"stat_handling": 0.76,
		"stat_drift": 0.70,
	},
	{
		"id": "phantom_v",
		"name": "PHANTOM-F1 HYPERION",
		"subtitle": "Midnight-Lime Ground-Effect GP",
		"body_color": Color(0.06, 0.10, 0.24),
		"accent_color": Color(0.24, 1.0, 0.42),
		"trim_color": Color(0.07, 0.08, 0.11),
		"chassis_style": 3,
		"max_speed_kmh": 264.0,
		"engine_force": 5800.0,
		"brake_force": 150.0,
		"steer_angle_deg": 32.0,
		"handling": 0.95,
		"drift_factor": 0.85,
		"mass": 1140.0,
		"stat_speed": 0.91,
		"stat_accel": 0.86,
		"stat_handling": 0.96,
		"stat_drift": 0.85,
	},
]

const THEME_SPECS: Array[Dictionary] = [
	{
		"id": "neo_tokyo",
		"name": "NEO-TOKYO NIGHT GP",
		"sky_top": Color(0.025, 0.045, 0.12),
		"sky_horizon": Color(0.18, 0.14, 0.34),
		"ground_horizon": Color(0.10, 0.10, 0.22),
		"sun_color": Color(0.88, 0.85, 1.0),
		"sun_energy": 1.25,
		"ambient_energy": 0.85,
		"fog_color": Color(0.09, 0.10, 0.22),
		"ground_tint": Color(1.0, 1.0, 1.0),
		"curb_a": Color(0.86, 0.12, 0.22),
		"curb_b": Color(0.92, 0.94, 0.96),
		"tower_base": Color(0.08, 0.10, 0.14),
		"accents": [Color(0.25, 0.88, 1.0), Color(1.0, 0.45, 0.85), Color(0.45, 0.72, 1.0), Color(0.35, 1.0, 0.72)],
		"streetlights": true,
	},
	{
		"id": "solar_canyon",
		"name": "SOLAR CANYON F1",
		"sky_top": Color(0.12, 0.24, 0.48),
		"sky_horizon": Color(0.95, 0.56, 0.26),
		"ground_horizon": Color(0.58, 0.34, 0.18),
		"sun_color": Color(1.0, 0.86, 0.64),
		"sun_energy": 2.1,
		"ambient_energy": 1.05,
		"fog_color": Color(0.68, 0.42, 0.24),
		"ground_tint": Color(0.96, 0.68, 0.42),
		"curb_a": Color(0.95, 0.42, 0.06),
		"curb_b": Color(0.98, 0.94, 0.86),
		"tower_base": Color(0.32, 0.18, 0.12),
		"accents": [Color(1.0, 0.62, 0.15), Color(1.0, 0.85, 0.35), Color(0.98, 0.42, 0.20), Color(0.25, 0.92, 1.0)],
		"streetlights": false,
	},
	{
		"id": "arctic_glacier",
		"name": "ARCTIC GLACIER GP",
		"sky_top": Color(0.06, 0.18, 0.36),
		"sky_horizon": Color(0.46, 0.78, 0.94),
		"ground_horizon": Color(0.62, 0.78, 0.88),
		"sun_color": Color(0.90, 0.96, 1.0),
		"sun_energy": 1.75,
		"ambient_energy": 1.15,
		"fog_color": Color(0.48, 0.68, 0.82),
		"ground_tint": Color(0.84, 0.94, 1.0),
		"curb_a": Color(0.08, 0.58, 0.98),
		"curb_b": Color(0.96, 0.98, 1.0),
		"tower_base": Color(0.22, 0.34, 0.46),
		"accents": [Color(0.25, 0.92, 1.0), Color(0.55, 0.98, 0.82), Color(0.70, 0.88, 1.0), Color(0.35, 0.72, 1.0)],
		"streetlights": false,
	},
]

const SAVE_PATH := "user://robo_racers_save.cfg"

var selected_car_index: int = 0
var selected_theme_index: int = 0
var game_mode: GameMode = GameMode.RACE
var total_laps: int = 3
var ai_opponent_count: int = 3
var best_lap_time: float = -1.0
var best_race_time: float = -1.0
var cyber_credits: int = 0


func _ready() -> void:
	_setup_input_actions()
	_load_records()


func _setup_input_actions() -> void:
	var bindings: Dictionary = {
		"accelerate": [KEY_W, KEY_UP],
		"brake_reverse": [KEY_S, KEY_DOWN],
		"steer_left": [KEY_A, KEY_LEFT],
		"steer_right": [KEY_D, KEY_RIGHT],
		"handbrake": [KEY_SPACE],
		"camera_switch": [KEY_C],
		"boost": [KEY_SHIFT],
		"emp_pulse": [KEY_E],
		"reset_car": [KEY_R],
		"pause_menu": [KEY_ESCAPE],
	}
	for action_name: String in bindings.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		for key_code: Key in bindings[action_name]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key_code
			if not InputMap.action_has_event(action_name, ev):
				InputMap.action_add_event(action_name, ev)


func get_selected_car_spec() -> Dictionary:
	return get_car_spec(selected_car_index)


func get_car_spec(idx: int) -> Dictionary:
	var safe_idx := clampi(idx, 0, CAR_SPECS.size() - 1)
	return CAR_SPECS[safe_idx]


func get_selected_theme_spec() -> Dictionary:
	return get_theme_spec(selected_theme_index)


func get_theme_spec(idx: int) -> Dictionary:
	var safe_idx := clampi(idx, 0, THEME_SPECS.size() - 1)
	return THEME_SPECS[safe_idx]


func record_lap_time(lap_time: float) -> bool:
	if lap_time <= 0.0:
		return false
	if best_lap_time < 0.0 or lap_time < best_lap_time:
		best_lap_time = lap_time
		_save_records()
		return true
	return false


func record_race_time(race_time: float) -> bool:
	if race_time <= 0.0:
		return false
	if best_race_time < 0.0 or race_time < best_race_time:
		best_race_time = race_time
		_save_records()
		return true
	return false


func add_credits(amount: int) -> void:
	cyber_credits = maxi(0, cyber_credits + amount)
	_save_records()


func _save_records() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("records", "best_lap_time", best_lap_time)
	cfg.set_value("records", "best_race_time", best_race_time)
	cfg.set_value("profile", "selected_car_index", selected_car_index)
	cfg.set_value("profile", "selected_theme_index", selected_theme_index)
	cfg.set_value("profile", "cyber_credits", cyber_credits)
	cfg.save(SAVE_PATH)


func _load_records() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best_lap_time = float(cfg.get_value("records", "best_lap_time", -1.0))
		best_race_time = float(cfg.get_value("records", "best_race_time", -1.0))
		selected_car_index = clampi(int(cfg.get_value("profile", "selected_car_index", 0)), 0, CAR_SPECS.size() - 1)
		selected_theme_index = clampi(int(cfg.get_value("profile", "selected_theme_index", 0)), 0, THEME_SPECS.size() - 1)
		cyber_credits = int(cfg.get_value("profile", "cyber_credits", 0))


func format_time(seconds: float) -> String:
	if seconds < 0.0:
		return "--:--.--"
	var mins := int(seconds) / 60
	var secs := int(seconds) % 60
	var ms := int((seconds - floor(seconds)) * 100.0)
	return "%02d:%02d.%02d" % [mins, secs, ms]
