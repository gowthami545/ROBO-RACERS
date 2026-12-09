extends Node3D
## Main Menu with live 3D selected RoboCar showcase, race configuration, and navigation.

const ROBO_CAR_SCENE: PackedScene = preload("res://scenes/vehicles/robo_car.tscn")

@onready var _stage: Node3D = $ShowcaseStage
@onready var _selected_label: Label = %SelectedCarLabel
@onready var _records_label: Label = %RecordsLabel
@onready var _laps_btn: Button = %LapsBtn
@onready var _ai_btn: Button = %AIBtn
@onready var _theme_btn: Button = %ThemeBtn
@onready var _controls_panel: PanelContainer = %ControlsPanel

var _car: RoboCar


func _ready() -> void:
	_controls_panel.visible = false
	ShowroomEnv.build_hangar(self, $Floor)
	_spawn_preview_car()
	_refresh_labels()


func _spawn_preview_car() -> void:
	if is_instance_valid(_car):
		_car.queue_free()

	_car = ROBO_CAR_SCENE.instantiate() as RoboCar
	_car.is_player = false
	_car.showcase_mode = true
	_car.car_index = GameManager.selected_car_index
	_stage.add_child(_car)


func _refresh_labels() -> void:
	var spec := GameManager.get_selected_car_spec()
	_selected_label.text = "ACTIVE CHASSIS:  " + str(spec["name"])
	_selected_label.add_theme_color_override("font_color", spec["accent_color"])
	_records_label.text = "BEST LAP: %s  |  BEST RACE: %s  |  CREDITS: %d CR" % [
		GameManager.format_time(GameManager.best_lap_time),
		GameManager.format_time(GameManager.best_race_time),
		GameManager.cyber_credits,
	]
	_laps_btn.text = "LAPS: %d" % GameManager.total_laps
	_ai_btn.text = "OPPONENTS: %d AI" % GameManager.ai_opponent_count
	_theme_btn.text = "THEME: " + str(GameManager.get_selected_theme_spec()["name"])


func _process(delta: float) -> void:
	if is_instance_valid(_stage):
		_stage.rotate_y(delta * 0.35)


func _on_race_pressed() -> void:
	NetworkManager.leave_game()
	GameManager.game_mode = GameManager.GameMode.RACE
	AudioManager.play_sfx("go", -5.0, 1.0)
	get_tree().change_scene_to_file("res://scenes/world/future_city.tscn")


func _on_multiplayer_pressed() -> void:
	AudioManager.play_sfx("ui_click", -5.0)
	get_tree().change_scene_to_file("res://scenes/ui/multiplayer_lobby.tscn")


func _on_free_roam_pressed() -> void:
	NetworkManager.leave_game()
	GameManager.game_mode = GameManager.GameMode.FREE_ROAM
	AudioManager.play_sfx("ui_click", -5.0, 1.05)
	get_tree().change_scene_to_file("res://scenes/world/future_city.tscn")


func _on_garage_pressed() -> void:
	AudioManager.play_sfx("ui_click", -5.0)
	get_tree().change_scene_to_file("res://scenes/ui/garage.tscn")


func _on_laps_pressed() -> void:
	var options := [1, 2, 3, 5]
	var idx := options.find(GameManager.total_laps)
	GameManager.total_laps = options[(idx + 1) % options.size()]
	AudioManager.play_sfx("ui_click", -6.0)
	_refresh_labels()


func _on_theme_pressed() -> void:
	GameManager.selected_theme_index = (GameManager.selected_theme_index + 1) % GameManager.THEME_SPECS.size()
	GameManager._save_records()
	AudioManager.play_sfx("ui_click", -6.0, 1.08)
	_refresh_labels()


func _on_ai_pressed() -> void:
	var options := [1, 2, 3]
	var idx := options.find(GameManager.ai_opponent_count)
	GameManager.ai_opponent_count = options[(idx + 1) % options.size()]
	AudioManager.play_sfx("ui_click", -6.0)
	_refresh_labels()


func _on_controls_pressed() -> void:
	AudioManager.play_sfx("ui_click", -6.0)
	_controls_panel.visible = not _controls_panel.visible


func _on_quit_pressed() -> void:
	get_tree().quit()
