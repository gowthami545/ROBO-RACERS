extends SceneTree
## Captures real Vulkan-rendered PNG previews across all 3 themes, F1 cars, Multiplayer, Race, and Finish.

const OUT_DIR := "C:/Users/admin/.gemini/antigravity/brain/669e1cbf-54bd-4079-ba8e-d3818ce41fae"

var _sim_time: float = 0.0
var _step: int = 0
var _scene: Node


func _initialize() -> void:
	var packed := ResourceLoader.load("res://scenes/ui/main_menu.tscn") as PackedScene
	_scene = packed.instantiate()
	root.add_child(_scene)


func _save_shot(filename: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	var path := OUT_DIR + "/" + filename
	var err := img.save_png(path)
	print("[PREVIEW] Saved ", path, " err=", err, " size=", img.get_size())


func _process(delta: float) -> bool:
	_sim_time += delta
	if _sim_time > 25.0:
		quit(0)
		return true

	if _step == 0 and _sim_time >= 0.9:
		_save_shot("preview_main_menu.png")
		_scene.queue_free()
		var garage_packed := ResourceLoader.load("res://scenes/ui/garage.tscn") as PackedScene
		_scene = garage_packed.instantiate()
		root.add_child(_scene)
		_step = 1
	elif _step == 1 and _sim_time >= 1.6:
		_scene.call("_spawn_showcase_car", 2)  # Show TITAN-F1 PAPAYA (twin horns + bi-plane wing)
		_step = 2
	elif _step == 2 and _sim_time >= 2.0:
		_save_shot("preview_garage.png")
		_scene.queue_free()
		var mp_packed := ResourceLoader.load("res://scenes/ui/multiplayer_lobby.tscn") as PackedScene
		_scene = mp_packed.instantiate()
		root.add_child(_scene)
		_step = 3
	elif _step == 3 and _sim_time >= 2.7:
		_save_shot("preview_multiplayer.png")
		_scene.queue_free()
		var gm := root.get_node("GameManager")
		gm.set("game_mode", 0)
		gm.set("ai_opponent_count", 3)
		gm.set("selected_car_index", 0)
		gm.set("selected_theme_index", 1)  # SOLAR CANYON F1
		var race_packed := ResourceLoader.load("res://scenes/world/future_city.tscn") as PackedScene
		_scene = race_packed.instantiate()
		root.add_child(_scene)
		_step = 4
	elif _step == 4 and _sim_time >= 3.4:
		_scene.set("_race_started", true)
		for r in _scene.get("racers"):
			r.controls_locked = false
		var pc: Node = _scene.get("player_car")
		pc.is_player = false
		pc.input_throttle = 1.0
		_step = 5
	elif _step == 5 and _sim_time >= 5.2:
		_save_shot("preview_theme_desert.png")
		_scene.queue_free()
		var gm := root.get_node("GameManager")
		gm.set("selected_theme_index", 2)  # ARCTIC GLACIER GP
		var race_packed := ResourceLoader.load("res://scenes/world/future_city.tscn") as PackedScene
		_scene = race_packed.instantiate()
		root.add_child(_scene)
		_step = 6
	elif _step == 6 and _sim_time >= 5.9:
		_scene.set("_race_started", true)
		for r in _scene.get("racers"):
			r.controls_locked = false
		var pc: Node = _scene.get("player_car")
		pc.is_player = false
		pc.input_throttle = 1.0
		_step = 7
	elif _step == 7 and _sim_time >= 7.7:
		_save_shot("preview_theme_arctic.png")
		_scene.queue_free()
		var gm := root.get_node("GameManager")
		gm.set("selected_theme_index", 0)  # NEO-TOKYO NIGHT GP
		var race_packed := ResourceLoader.load("res://scenes/world/future_city.tscn") as PackedScene
		_scene = race_packed.instantiate()
		root.add_child(_scene)
		_step = 8
	elif _step == 8 and _sim_time >= 8.4:
		_scene.set("_race_started", true)
		for r in _scene.get("racers"):
			r.controls_locked = false
		var pc: Node = _scene.get("player_car")
		pc.is_player = false
		pc.input_throttle = 1.0
		pc.input_boost = true
		_step = 9
	elif _step == 9 and _sim_time >= 10.8:
		_save_shot("preview_race.png")
		var pc: Node = _scene.get("player_car")
		pc.finished = true
		pc.finish_time = 112.45
		pc.total_progress = 99999.0
		_scene.call("_handle_player_finished")
		_step = 10
	elif _step == 10 and _sim_time >= 11.9:
		_save_shot("preview_finish.png")
		quit(0)
		return true
	return false
