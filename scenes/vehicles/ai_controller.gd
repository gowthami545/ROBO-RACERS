extends Node
class_name AIController
## Autonomous racing AI driving RoboCar via spline lookahead, corner braking, and overtaking avoidance.

var _car: RoboCar
var _city: FutureCity
var _base_lane_offset: float = 0.0
var _dynamic_lane_offset: float = 0.0
var _skill_factor: float = 0.90
var _stuck_timer: float = 0.0
var _reverse_timer: float = 0.0
var _all_racers: Array[RoboCar] = []


func setup(car: RoboCar, city: FutureCity, bot_index: int, racers_ref: Array[RoboCar] = []) -> void:
	_car = car
	_city = city
	_all_racers = racers_ref
	# Match grid column so bots don't cross paths at launch (even = left +3.2, odd = right -3.2)
	var lane_choices := [3.2, -3.2, 1.8, -1.8]
	_base_lane_offset = lane_choices[bot_index % lane_choices.size()]
	_dynamic_lane_offset = _base_lane_offset
	_skill_factor = 0.93 + float(bot_index % 3) * 0.035


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_car) or not is_instance_valid(_city):
		return
	if _car.controls_locked:
		_car.input_throttle = 0.0
		_car.input_brake = 0.0
		_car.input_steer = 0.0
		_car.input_handbrake = false
		_car.input_boost = false
		return

	var curve := _city.track_curve
	var track_len := maxf(1.0, _city.track_length)
	var current_offset := curve.get_closest_offset(_car.global_position)

	# Car-to-car overtaking / avoidance offset
	var desired_lane := _base_lane_offset + _compute_avoidance_shift()
	desired_lane = clampf(desired_lane, -5.8, 5.8)
	_dynamic_lane_offset = lerpf(_dynamic_lane_offset, desired_lane, clampf(4.0 * delta, 0.0, 1.0))

	# Lookahead scales with speed for smooth high-speed cornering
	var lookahead := lerpf(13.0, 28.0, clampf(_car.speed_kmh / 220.0, 0.0, 1.0))
	var target_offset := fmod(current_offset + lookahead, track_len)
	var target_pos := curve.sample_baked(target_offset, true)
	var ahead_pos := curve.sample_baked(fmod(target_offset + 2.5, track_len), true)
	var tang := (ahead_pos - target_pos)
	tang.y = 0.0
	if tang.length_squared() > 0.001:
		tang = tang.normalized()
		var left := Vector3.UP.cross(tang).normalized()
		target_pos += left * _dynamic_lane_offset

	# Compute local steering error (+Z forward, +X left)
	var local_target := _car.to_local(target_pos)
	var angle_err := atan2(local_target.x, maxf(0.5, local_target.z))

	# Detect sharp upcoming corner further ahead to modulate speed
	var far_offset := fmod(current_offset + 44.0, track_len)
	var far_pos := curve.sample_baked(far_offset, true)
	var local_far := _car.to_local(far_pos)
	var far_angle := absf(atan2(local_far.x, maxf(1.0, local_far.z)))

	# Stuck detection & recovery
	if _reverse_timer > 0.0:
		_reverse_timer -= delta
		_car.input_throttle = 0.0
		_car.input_brake = 0.85
		_car.input_steer = -signf(angle_err) * 0.8
		_car.input_handbrake = false
		_car.input_boost = false
		return

	if _car.speed_kmh < 6.0:
		_stuck_timer += delta
		if _stuck_timer > 2.2:
			_stuck_timer = 0.0
			_reverse_timer = 0.9
	else:
		_stuck_timer = 0.0

	var steer_cmd := clampf(angle_err * 2.0, -1.0, 1.0)
	var corner_severity := clampf(maxf(absf(angle_err), far_angle * 0.85) / 0.72, 0.0, 1.0)
	var target_corner_kmh := lerpf(248.0 * _skill_factor, 118.0, corner_severity)

	_car.input_steer = steer_cmd
	if _car.speed_kmh > target_corner_kmh + 12.0:
		_car.input_throttle = 0.0
		_car.input_brake = clampf((_car.speed_kmh - target_corner_kmh) / 42.0, 0.25, 0.95)
		_car.input_handbrake = absf(angle_err) > 0.55 and _car.speed_kmh > 95.0
		_car.input_boost = false
	else:
		_car.input_throttle = _skill_factor
		_car.input_brake = 0.0
		_car.input_handbrake = false
		_car.input_boost = (corner_severity < 0.15 and _car.boost_energy > 40.0 and _car.speed_kmh > 70.0)


func _compute_avoidance_shift() -> float:
	var shift := 0.0
	for other in _all_racers:
		if not is_instance_valid(other) or other == _car:
			continue
		var rel := _car.to_local(other.global_position)
		if rel.z > 0.5 and rel.z < 14.0 and absf(rel.x) < 3.4:
			# Car directly ahead: dodge toward opposite side
			var push_dir := -1.0 if rel.x >= 0.0 else 1.0
			shift += push_dir * (1.0 - rel.z / 14.0) * 4.2
	return clampf(shift, -4.5, 4.5)
