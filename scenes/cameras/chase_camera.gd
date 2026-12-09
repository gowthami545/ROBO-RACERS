extends Camera3D
class_name ChaseCamera
## Multi-mode smooth third-person chase camera with dynamic FOV and velocity lag.

enum CamMode {
	CHASE,
	WIDE,
	HOOD,
	DRONE,
}

const MODE_NAMES := ["CHASE CAM", "WIDE ACTION", "HOOD CAM", "DRONE CAM"]

signal camera_mode_changed(mode_name: String)

@export var target_path: NodePath

var target: RoboCar
var mode: CamMode = CamMode.CHASE
var victory_orbit: bool = false
var _smooth_pos: Vector3 = Vector3.ZERO
var _smooth_look: Vector3 = Vector3.ZERO
var _initialized: bool = false
var _drone_angle: float = 0.0
var _orbit_angle: float = 0.6


func _ready() -> void:
	if target_path != NodePath():
		target = get_node_or_null(target_path) as RoboCar
	current = true


func set_target(car: RoboCar) -> void:
	target = car
	_initialized = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("camera_switch"):
		mode = ((int(mode) + 1) % 4) as CamMode
		AudioManager.play_sfx("ui_click", -8.0, 1.1)
		camera_mode_changed.emit(MODE_NAMES[int(mode)])


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		return

	var car_pos := target.global_position
	var car_fwd := target.global_transform.basis.z.normalized()
	var car_up := Vector3.UP

	# Smoothly blend heading with velocity vector when moving fast forward
	var move_dir := car_fwd
	if target.forward_speed_mps > 6.0:
		var vel_flat := Vector3(target.linear_velocity.x, 0.0, target.linear_velocity.z)
		if vel_flat.length() > 1.0:
			move_dir = car_fwd.lerp(vel_flat.normalized(), 0.35).normalized()

	var desired_pos := car_pos
	var desired_look := car_pos + car_fwd * 6.0 + car_up * 1.1
	var pos_stiff := 11.0
	var look_stiff := 16.0
	var target_fov := 70.0

	if victory_orbit:
		_orbit_angle += delta * 0.55
		desired_pos = car_pos + Vector3(sin(_orbit_angle) * 6.6, 2.35, cos(_orbit_angle) * 6.6)
		desired_look = car_pos + car_up * 0.75
		pos_stiff = 4.5
		look_stiff = 8.0
		target_fov = 56.0
	else:
		match mode:
			CamMode.CHASE:
				desired_pos = car_pos - move_dir * 7.2 + car_up * 2.75
				desired_look = car_pos + move_dir * 7.5 + car_up * 1.15
				pos_stiff = 10.5
				look_stiff = 16.0
				target_fov = 68.0 + clampf(target.speed_kmh / 240.0, 0.0, 1.0) * 14.0
			CamMode.WIDE:
				desired_pos = car_pos - move_dir * 10.5 + car_up * 4.2
				desired_look = car_pos + move_dir * 9.0 + car_up * 1.2
				pos_stiff = 8.5
				look_stiff = 14.0
				target_fov = 76.0 + clampf(target.speed_kmh / 240.0, 0.0, 1.0) * 16.0
			CamMode.HOOD:
				desired_pos = target.to_global(Vector3(0.0, 1.38, 0.65))
				desired_look = target.to_global(Vector3(0.0, 1.22, 18.0))
				pos_stiff = 45.0
				look_stiff = 45.0
				target_fov = 78.0 + clampf(target.speed_kmh / 240.0, 0.0, 1.0) * 14.0
			CamMode.DRONE:
				_drone_angle += delta * 0.45
				var offset := Vector3(sin(_drone_angle) * 6.0, 4.4, cos(_drone_angle) * 6.0)
				desired_pos = car_pos - move_dir * 6.5 + offset
				desired_look = car_pos + move_dir * 4.0 + car_up * 0.9
				pos_stiff = 6.5
				look_stiff = 10.0
				target_fov = 72.0

	if target.is_boosting:
		target_fov += 7.0

	if mode != CamMode.HOOD:
		desired_pos.y = maxf(desired_pos.y, car_pos.y + 0.9)

	if not _initialized:
		_smooth_pos = desired_pos
		_smooth_look = desired_look
		_initialized = true
	else:
		_smooth_pos = _smooth_pos.lerp(desired_pos, clampf(pos_stiff * delta, 0.0, 1.0))
		_smooth_look = _smooth_look.lerp(desired_look, clampf(look_stiff * delta, 0.0, 1.0))

	global_position = _smooth_pos
	if _smooth_pos.distance_to(_smooth_look) > 0.1:
		look_at(_smooth_look, Vector3.UP)

	fov = lerpf(fov, target_fov, clampf(7.0 * delta, 0.0, 1.0))
