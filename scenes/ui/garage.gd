extends Node3D
## 3D Cyber Garage with live rotating showcase of selectable futuristic robotic sports cars.

const ROBO_CAR_SCENE: PackedScene = preload("res://scenes/vehicles/robo_car.tscn")

@onready var _turntable: Node3D = $Turntable
@onready var _car_name_label: Label = %CarNameLabel
@onready var _car_sub_label: Label = %CarSubLabel
@onready var _top_speed_label: Label = %TopSpeedLabel
@onready var _speed_bar: ProgressBar = %SpeedBar
@onready var _accel_bar: ProgressBar = %AccelBar
@onready var _handling_bar: ProgressBar = %HandlingBar
@onready var _drift_bar: ProgressBar = %DriftBar
@onready var _index_label: Label = %IndexLabel

var _preview_idx: int = 0
var _showcase_car: RoboCar
var _ring_mat: StandardMaterial3D


func _ready() -> void:
	_preview_idx = GameManager.selected_car_index
	ShowroomEnv.build_hangar(self, $ShowroomFloor)
	_build_showroom()
	_spawn_showcase_car(_preview_idx)


func _build_showroom() -> void:
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.06, 0.08, 0.11)
	base_mat.metallic = 0.80
	base_mat.roughness = 0.22

	_ring_mat = StandardMaterial3D.new()
	_ring_mat.albedo_color = Color(0.0, 0.92, 1.0)
	_ring_mat.emission_enabled = true
	_ring_mat.emission = Color(0.0, 0.92, 1.0)
	_ring_mat.emission_energy_multiplier = 1.35

	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 3.6
	dm.bottom_radius = 3.9
	dm.height = 0.26
	dm.radial_segments = 48
	disc.mesh = dm
	disc.material_override = base_mat
	disc.position = Vector3(0.0, -0.14, 0.0)
	_turntable.add_child(disc)

	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 3.55
	rm.outer_radius = 3.72
	rm.rings = 48
	rm.ring_segments = 16
	ring.mesh = rm
	ring.material_override = _ring_mat
	ring.position = Vector3(0.0, 0.0, 0.0)
	_turntable.add_child(ring)


func _spawn_showcase_car(idx: int) -> void:
	if is_instance_valid(_showcase_car):
		_showcase_car.queue_free()

	_showcase_car = ROBO_CAR_SCENE.instantiate() as RoboCar
	_showcase_car.is_player = false
	_showcase_car.showcase_mode = true
	_showcase_car.car_index = idx
	_showcase_car.position = Vector3(0.0, 0.02, 0.0)
	_turntable.add_child(_showcase_car)

	var spec := GameManager.get_car_spec(idx)
	_car_name_label.text = str(spec["name"])
	_car_sub_label.text = str(spec["subtitle"])
	_top_speed_label.text = "TOP SPEED: %d KM/H" % int(spec["max_speed_kmh"])
	_speed_bar.value = float(spec["stat_speed"]) * 100.0
	_accel_bar.value = float(spec["stat_accel"]) * 100.0
	_handling_bar.value = float(spec["stat_handling"]) * 100.0
	_drift_bar.value = float(spec["stat_drift"]) * 100.0
	_index_label.text = "CHASSIS  %d / %d" % [idx + 1, GameManager.CAR_SPECS.size()]

	var accent: Color = spec["accent_color"]
	_car_name_label.add_theme_color_override("font_color", accent)
	if _ring_mat:
		_ring_mat.albedo_color = accent
		_ring_mat.emission = accent


func _process(delta: float) -> void:
	if is_instance_valid(_turntable):
		_turntable.rotate_y(delta * 0.45)


func _on_prev_pressed() -> void:
	_preview_idx = (_preview_idx - 1 + GameManager.CAR_SPECS.size()) % GameManager.CAR_SPECS.size()
	AudioManager.play_sfx("ui_click", -5.0, 0.95)
	_spawn_showcase_car(_preview_idx)


func _on_next_pressed() -> void:
	_preview_idx = (_preview_idx + 1) % GameManager.CAR_SPECS.size()
	AudioManager.play_sfx("ui_click", -5.0, 1.05)
	_spawn_showcase_car(_preview_idx)


func _on_select_race_pressed() -> void:
	GameManager.selected_car_index = _preview_idx
	GameManager.game_mode = GameManager.GameMode.RACE
	GameManager._save_records()
	AudioManager.play_sfx("go", -5.0, 1.0)
	get_tree().change_scene_to_file("res://scenes/world/future_city.tscn")


func _on_back_pressed() -> void:
	GameManager.selected_car_index = _preview_idx
	GameManager._save_records()
	AudioManager.play_sfx("ui_click", -5.0)
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
