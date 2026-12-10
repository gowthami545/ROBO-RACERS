extends CanvasLayer
class_name RaceHUD
## In-game telemetry HUD: speedometer, minimap, EMP status, race position, timers, and results table.

signal restart_requested
signal main_menu_requested
signal garage_requested

@onready var _flag_label: Label = %FlagLabel
@onready var _pos_label: Label = %PositionLabel
@onready var _lap_label: Label = %LapLabel
@onready var _emp_label: Label = %EmpLabel
@onready var _pen_label: Label = %PenaltyLabel
@onready var _f1_tower_box: PanelContainer = %F1TowerBox
@onready var _tower_label: Label = %TowerLabel
@onready var _timer_label: Label = %TimerLabel
@onready var _best_label: Label = %BestLapLabel
@onready var _drs_label: Label = %DrsLabel
@onready var _f1_lights_panel: PanelContainer = %F1LightsPanel
@onready var _bulbs: Array[ColorRect] = [%Bulb1, %Bulb2, %Bulb3, %Bulb4, %Bulb5]
@onready var _banner_label: Label = %BannerLabel
@onready var _sub_banner_label: Label = %SubBannerLabel
@onready var _cam_toast: Label = %CamToastLabel
@onready var _speedometer: SpeedometerWidget = %Speedometer
@onready var _minimap: RaceMinimap = %Minimap
@onready var _finish_panel: PanelContainer = %FinishPanel
@onready var _finish_title: Label = %FinishTitleLabel
@onready var _finish_meta: Label = %FinishMetaLabel
@onready var _finish_highlights: Label = %FinishHighlightsLabel
@onready var _standings_grid: GridContainer = %StandingsGrid
@onready var _show_results_btn: Button = %ShowResultsBtn
@onready var _pause_panel: PanelContainer = %PausePanel

var _banner_timer: float = 0.0
var _toast_timer: float = 0.0
var _race_finished: bool = false


func _ready() -> void:
	_finish_panel.visible = false
	_show_results_btn.visible = false
	_pause_panel.visible = false
	_banner_label.visible = false
	_sub_banner_label.visible = false
	_cam_toast.visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_menu") and not _race_finished:
		toggle_pause()


func toggle_pause() -> void:
	var next_paused := not get_tree().paused
	get_tree().paused = next_paused
	_pause_panel.visible = next_paused
	AudioManager.play_sfx("ui_click", -6.0)


func setup_minimap(track_points: PackedVector3Array, racers: Array[RoboCar]) -> void:
	_minimap.setup_track(track_points, racers)


func set_free_roam_mode() -> void:
	_flag_label.text = "FREE ROAM"
	_pos_label.text = "FREE ROAM"
	_lap_label.text = "NEO-METRO CITY"
	_emp_label.text = "EXPLORE & STUNT RAMPS"
	_pen_label.visible = false
	_f1_tower_box.visible = false
	_drs_label.visible = false
	_f1_lights_panel.visible = false
	_timer_label.text = "OPEN WORLD"


func set_f1_lights(red_count: int, lights_visible: bool) -> void:
	_f1_lights_panel.visible = lights_visible
	for i in range(_bulbs.size()):
		if i < red_count:
			_bulbs[i].color = Color(1.0, 0.12, 0.18, 1.0)
		else:
			_bulbs[i].color = Color(0.18, 0.06, 0.08, 1.0)


func show_banner(text: String, color: Color = Color(0.0, 0.95, 1.0), duration: float = 1.1, sub_text: String = "") -> void:
	_banner_label.text = text
	_banner_label.add_theme_color_override("font_color", color)
	_banner_label.visible = true
	_banner_timer = duration

	if not sub_text.is_empty():
		_sub_banner_label.text = sub_text
		_sub_banner_label.visible = true
	else:
		_sub_banner_label.visible = false


func show_camera_toast(mode_name: String) -> void:
	_cam_toast.text = "CAMERA: " + mode_name
	_cam_toast.visible = true
	_toast_timer = 1.6


func update_race_hud(car: RoboCar, rank: int, total_racers: int, lap: int, total_laps: int, race_time: float, current_lap_time: float, best_lap: float, free_roam: bool, sorted_racers: Array[RoboCar] = [], race_started: bool = true, winner_declared: bool = false, cp_count: int = 10) -> void:
	if is_instance_valid(car):
		var max_spd := float(car.spec.get("max_speed_kmh", 245.0))
		_speedometer.update_telemetry(car.speed_kmh, max_spd, car.rpm_ratio, car.current_gear, car.boost_energy, car.is_boosting)

		if not free_roam:
			if car.emp_slow_timer > 0.0:
				_emp_label.text = "EMP DISRUPTED! (%.1fs)" % car.emp_slow_timer
				_emp_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
			elif car.emp_cooldown > 0.0:
				_emp_label.text = "EMP [E]: RECHARGING (%ds)" % int(ceil(car.emp_cooldown))
				_emp_label.add_theme_color_override("font_color", Color(0.65, 0.72, 0.82))
			elif car.boost_energy < 35.0:
				_emp_label.text = "EMP [E]: NEED 35% CORE"
				_emp_label.add_theme_color_override("font_color", Color(1.0, 0.75, 0.25))
			else:
				_emp_label.text = "EMP [E]: READY"
				_emp_label.add_theme_color_override("font_color", Color(0.0, 0.95, 1.0))

	if free_roam:
		_timer_label.text = "ROAM TIME  " + GameManager.format_time(race_time)
		_best_label.text = "BEST LAP   " + GameManager.format_time(best_lap)
	else:
		if not race_started:
			_flag_label.text = "F1 GRID // 5 RED LIGHTS"
			_flag_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
		elif winner_declared:
			_flag_label.text = "CHECKERED FLAG"
			_flag_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
		elif is_instance_valid(car) and car.emp_slow_timer > 0.0:
			_flag_label.text = "YELLOW FLAG // EMP"
			_flag_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
		else:
			_flag_label.text = "GREEN FLAG"
			_flag_label.add_theme_color_override("font_color", Color(0.25, 1.0, 0.65))

		var sector := clampi(int(floor((float(car.next_checkpoint_idx) / float(maxi(1, cp_count))) * 3.0)) + 1, 1, 3) if is_instance_valid(car) else 1
		_pos_label.text = "P%d / %d" % [rank, total_racers]
		_lap_label.text = "LAP %d / %d  |  S%d" % [mini(lap, total_laps), total_laps, sector]
		if is_instance_valid(car):
			_pen_label.text = "TRACK LIMITS: %d/3  |  PEN: +%ds" % [car.track_limit_strikes % 3, int(car.penalty_seconds)]
			_drs_label.text = "DRS: ACTIVE (+18 KM/H)" if car.drs_active else ("DRS: >32m" if (car.next_checkpoint_idx == 1 or car.next_checkpoint_idx == 5) else "DRS: STANDBY")
			_drs_label.add_theme_color_override("font_color", Color(0.0, 0.95, 1.0) if car.drs_active else Color(0.48, 0.62, 0.76))
		_timer_label.text = "TIME %s  |  LAP %s" % [GameManager.format_time(race_time), GameManager.format_time(current_lap_time)]
		_best_label.text = "BEST LAP  " + GameManager.format_time(best_lap)

		if not sorted_racers.is_empty():
			var tower_lines: Array[String] = []
			var leader_prog := sorted_racers[0].total_progress
			for idx in range(mini(6, sorted_racers.size())):
				var rc := sorted_racers[idx]
				var gap_str := "LEADER" if idx == 0 else ("FIN" if rc.finished else ("-%.1fs" % maxf(0.1, (leader_prog - rc.total_progress) / 62.0)))
				var pen_str := (" +%ds" % int(rc.penalty_seconds)) if rc.penalty_seconds > 0.0 else ""
				var you_mark := "*" if rc == car else " "
				tower_lines.append("%sP%d %-11s %s%s" % [you_mark, idx + 1, rc.racer_name.substr(0, 11), gap_str, pen_str])
			_tower_label.text = "\n".join(tower_lines)


func show_finish_screen(rank: int, total_racers: int, total_time: float, best_lap: float, standings: Array[Dictionary], is_new_record: bool = false, highlights_text: String = "") -> void:
	_race_finished = true
	_banner_label.visible = false
	_sub_banner_label.visible = false
	_finish_panel.visible = true
	_show_results_btn.visible = false
	update_finish_results(rank, total_racers, total_time, best_lap, standings, is_new_record, highlights_text)


func update_finish_results(rank: int, total_racers: int, total_time: float, best_lap: float, standings: Array[Dictionary], is_new_record: bool = false, highlights_text: String = "") -> void:
	if rank == 1:
		_finish_title.text = "VICTORY!  1ST OF %d" % total_racers
		_finish_title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.22))
	elif rank <= 3:
		_finish_title.text = "PODIUM FINISH!  %s OF %d" % [_ordinal(rank), total_racers]
		_finish_title.add_theme_color_override("font_color", Color(0.2, 0.95, 1.0))
	else:
		_finish_title.text = "RACE COMPLETE  —  %s OF %d" % [_ordinal(rank), total_racers]
		_finish_title.add_theme_color_override("font_color", Color(0.88, 0.92, 1.0))

	var rec_tag := "  (NEW RECORD!)" if is_new_record else ""
	_finish_meta.text = "TOTAL TIME: %s%s   |   BEST LAP: %s" % [
		GameManager.format_time(total_time),
		rec_tag,
		GameManager.format_time(best_lap),
	]
	_finish_highlights.text = highlights_text
	_finish_highlights.visible = not highlights_text.is_empty()
	update_finish_standings(standings)


func update_finish_standings(standings: Array[Dictionary]) -> void:
	for child in _standings_grid.get_children():
		child.queue_free()

	var headers := ["POS", "DRIVER", "CHASSIS", "TIME / STATUS"]
	for h: String in headers:
		var lbl := Label.new()
		lbl.text = h
		lbl.add_theme_color_override("font_color", Color(0.0, 0.88, 1.0))
		lbl.add_theme_font_size_override("font_size", 13)
		_standings_grid.add_child(lbl)

	for i in range(standings.size()):
		var row := standings[i]
		var is_you := bool(row.get("is_player", false))
		var col := Color(0.25, 1.0, 0.65) if is_you else Color(0.92, 0.96, 1.0)
		if i == 0 and not is_you:
			col = Color(1.0, 0.86, 0.35)

		var pen_sec := int(row.get("penalty", 0.0))
		var pen_tag := (" +%ds" % pen_sec) if pen_sec > 0 else ""
		var fast_tag := " [FL]" if bool(row.get("fastest_lap", false)) else ""
		var t_str := (GameManager.format_time(float(row["time"]) + float(pen_sec)) + pen_tag) if bool(row["finished"]) else ("LAP %d%s" % [int(row.get("lap", 1)), pen_tag])
		var cols_data := [
			_ordinal(i + 1),
			str(row["name"]) + (" (YOU)" if is_you else "") + fast_tag,
			str(row.get("chassis", "ROBO-GT")),
			t_str,
		]
		for txt: String in cols_data:
			var cell := Label.new()
			cell.text = txt
			cell.add_theme_color_override("font_color", col)
			cell.add_theme_font_size_override("font_size", 14)
			_standings_grid.add_child(cell)


func _process(delta: float) -> void:
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0:
			_banner_label.visible = false
			_sub_banner_label.visible = false
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_cam_toast.visible = false


func _ordinal(n: int) -> String:
	match n:
		1: return "1ST"
		2: return "2ND"
		3: return "3RD"
		_: return "%dTH" % n


func _on_resume_pressed() -> void:
	toggle_pause()


func _on_restart_pressed() -> void:
	get_tree().paused = false
	AudioManager.play_sfx("ui_click", -6.0)
	restart_requested.emit()


func _on_garage_pressed() -> void:
	get_tree().paused = false
	AudioManager.play_sfx("ui_click", -6.0)
	garage_requested.emit()


func _on_menu_pressed() -> void:
	get_tree().paused = false
	AudioManager.play_sfx("ui_click", -6.0)
	main_menu_requested.emit()


func _on_view_car_pressed() -> void:
	AudioManager.play_sfx("ui_click", -6.0)
	_finish_panel.visible = false
	_show_results_btn.visible = true


func _on_show_results_pressed() -> void:
	AudioManager.play_sfx("ui_click", -6.0)
	_finish_panel.visible = true
	_show_results_btn.visible = false
