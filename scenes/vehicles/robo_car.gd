extends VehicleBody3D
class_name RoboCar
## Arcade-realistic futuristic robotic sports car built on VehicleBody3D.

signal boost_pad_hit
signal emp_triggered(source_car: RoboCar)

@export var is_player: bool = true
@export var racer_name: String = "PLAYER"
@export var car_index: int = 0
@export var showcase_mode: bool = false

# Multiplayer authority & remote interpolation state
var owner_peer_id: int = 1
var is_remote_proxy: bool = false
var _net_target_pos: Vector3 = Vector3.ZERO
var _net_target_rot: Quaternion = Quaternion.IDENTITY
var _net_target_vel: Vector3 = Vector3.ZERO
var _net_throttle: float = 0.0
var _net_brake: float = 0.0
var _net_steer: float = 0.0
var _net_boosting: bool = false
var _net_handbrake: bool = false
var _net_sync_timer: float = 0.0
var _net_initialized: bool = false

# Control inputs (-1..1 or 0..1), driven either by player input or AIController
var input_throttle: float = 0.0
var input_brake: float = 0.0
var input_steer: float = 0.0
var input_handbrake: bool = false
var input_boost: bool = false
var controls_locked: bool = false

# Car spec & runtime telemetry
var spec: Dictionary = {}
var speed_kmh: float = 0.0
var forward_speed_mps: float = 0.0
var lateral_slip_amount: float = 0.0
var current_gear: int = 1
var rpm_ratio: float = 0.15
var boost_energy: float = 100.0
var is_boosting: bool = false
var pad_boost_timer: float = 0.0
var emp_cooldown: float = 0.0
var emp_slow_timer: float = 0.0
var max_speed_reached: float = 0.0
var total_drift_time: float = 0.0
var emp_hits_landed: int = 0

# Race progress & F1 rules state (managed by RaceManager)
var current_lap: int = 1
var next_checkpoint_idx: int = 0
var checkpoints_passed_in_lap: int = 0
var finished: bool = false
var finish_time: float = 0.0
var finish_order: int = 0
var total_progress: float = 0.0
var last_safe_transform: Transform3D
var penalty_seconds: float = 0.0
var track_limit_strikes: int = 0
var track_warn_cooldown: float = 0.0
var off_track_timer: float = 0.0
var drs_active: bool = false
var best_lap_time: float = -1.0

var _wheels: Array[VehicleWheel3D] = []
var _front_wheels: Array[VehicleWheel3D] = []
var _rear_wheels: Array[VehicleWheel3D] = []
var _visuals: RoboCarVisuals

var _engine_audio: AudioStreamPlayer3D
var _tire_audio: AudioStreamPlayer3D
var _drift_particles_l: GPUParticles3D
var _drift_particles_r: GPUParticles3D
var _boost_particles: GPUParticles3D

var _base_rear_friction: float = 3.0
var _base_front_friction: float = 3.2
var _current_steer: float = 0.0


func _ready() -> void:
	_collect_wheels()
	if showcase_mode:
		for w in _wheels:
			w.position.y = w.wheel_radius
	apply_car_spec(car_index)
	if showcase_mode:
		freeze = true
		controls_locked = true
		set_physics_process(false)
		return
	_setup_audio()
	_setup_particles()
	last_safe_transform = global_transform
	if is_remote_proxy:
		set_remote_proxy_mode(owner_peer_id)


func set_remote_proxy_mode(peer_id: int) -> void:
	owner_peer_id = peer_id
	is_remote_proxy = true
	is_player = false
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	_net_target_pos = global_position
	_net_target_rot = Quaternion(global_transform.basis)
	_net_initialized = true


func _collect_wheels() -> void:
	_wheels.clear()
	_front_wheels.clear()
	_rear_wheels.clear()
	for name_str in ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]:
		var w := get_node_or_null(name_str) as VehicleWheel3D
		if w:
			_wheels.append(w)
			if w.use_as_steering:
				_front_wheels.append(w)
			else:
				_rear_wheels.append(w)


func apply_car_spec(idx: int) -> void:
	car_index = idx
	spec = GameManager.get_car_spec(idx)
	mass = float(spec.get("mass", 1250.0))
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.34, 0.06)

	var handling := float(spec.get("handling", 0.85))
	_base_front_friction = 2.9 + handling * 0.6
	_base_rear_friction = 2.75 + handling * 0.5

	for w in _front_wheels:
		w.wheel_friction_slip = _base_front_friction
		w.wheel_roll_influence = 0.10
	for w in _rear_wheels:
		w.wheel_friction_slip = _base_rear_friction
		w.wheel_roll_influence = 0.12

	_visuals = get_node_or_null("Visuals") as RoboCarVisuals
	if not _visuals:
		_visuals = RoboCarVisuals.new()
		_visuals.name = "Visuals"
		add_child(_visuals)
	_visuals.build_car(spec, _wheels, is_player and not showcase_mode)


func _setup_audio() -> void:
	_engine_audio = AudioStreamPlayer3D.new()
	_engine_audio.stream = AudioManager.get_engine_stream()
	_engine_audio.max_distance = 75.0
	_engine_audio.unit_size = 6.0
	_engine_audio.volume_db = -10.0 if is_player else -18.0
	_engine_audio.autoplay = false
	add_child(_engine_audio)
	_engine_audio.play()

	_tire_audio = AudioStreamPlayer3D.new()
	_tire_audio.stream = AudioManager.get_tire_stream()
	_tire_audio.max_distance = 65.0
	_tire_audio.unit_size = 5.0
	_tire_audio.volume_db = -60.0
	_tire_audio.autoplay = false
	add_child(_tire_audio)
	_tire_audio.play()


func _exit_tree() -> void:
	mute_for_showcase()


func mute_for_showcase() -> void:
	if is_instance_valid(_engine_audio):
		_engine_audio.stop()
		_engine_audio.stream = null
	if is_instance_valid(_tire_audio):
		_tire_audio.stop()
		_tire_audio.stream = null


func _setup_particles() -> void:
	var accent: Color = spec.get("accent_color", Color(0.0, 0.92, 1.0))

	_drift_particles_l = _create_smoke_emitter(Vector3(0.92, 0.12, -1.36))
	_drift_particles_r = _create_smoke_emitter(Vector3(-0.92, 0.12, -1.36))

	_boost_particles = GPUParticles3D.new()
	_boost_particles.position = Vector3(0.0, 0.42, -2.28)
	_boost_particles.amount = 22
	_boost_particles.lifetime = 0.18
	_boost_particles.emitting = false
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(0.45, 0.06, 0.05)
	pmat.direction = Vector3(0.0, 0.02, -1.0)
	pmat.spread = 8.0
	pmat.initial_velocity_min = 8.0
	pmat.initial_velocity_max = 14.0
	pmat.gravity = Vector3.ZERO
	pmat.scale_min = 0.5
	pmat.scale_max = 1.1
	pmat.color = accent
	_boost_particles.process_material = pmat

	var streak := BoxMesh.new()
	streak.size = Vector3(0.045, 0.045, 0.36)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = accent
	smat.emission_enabled = true
	smat.emission = accent
	smat.emission_energy_multiplier = 2.6
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_color.a = 0.82
	streak.material = smat
	_boost_particles.draw_pass_1 = streak
	add_child(_boost_particles)


func _create_smoke_emitter(pos: Vector3) -> GPUParticles3D:
	var gp := GPUParticles3D.new()
	gp.position = pos
	gp.amount = 18
	gp.lifetime = 0.45
	gp.emitting = false
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0.0, 0.25, -1.0)
	mat.spread = 18.0
	mat.initial_velocity_min = 1.2
	mat.initial_velocity_max = 2.8
	mat.gravity = Vector3(0.0, 0.8, 0.0)
	mat.scale_min = 0.16
	mat.scale_max = 0.36
	mat.color = Color(0.68, 0.74, 0.82, 0.22)
	gp.process_material = mat

	var mesh := SphereMesh.new()
	mesh.radius = 0.26
	mesh.height = 0.5
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.76, 0.82, 0.90, 0.20)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = m
	gp.draw_pass_1 = mesh
	add_child(gp)
	return gp


func _physics_process(delta: float) -> void:
	if is_remote_proxy:
		_process_remote_proxy(delta)
		return

	if is_player:
		_read_player_inputs()

	var fwd_dir := global_transform.basis.z
	var right_dir := global_transform.basis.x
	forward_speed_mps = linear_velocity.dot(fwd_dir)
	var lateral_speed := absf(linear_velocity.dot(right_dir))
	speed_kmh = linear_velocity.length() * 3.6
	lateral_slip_amount = lateral_speed / maxf(4.0, linear_velocity.length())

	if controls_locked:
		engine_force = 0.0
		brake = 45.0
		steering = move_toward(steering, 0.0, delta * 5.0)
		_update_telemetry_and_fx(delta, 0.0, 1.0)
		return

	var max_kmh: float = float(spec.get("max_speed_kmh", 245.0))
	var base_force: float = float(spec.get("engine_force", 3200.0))
	var brake_power: float = float(spec.get("brake_force", 115.0))
	var max_steer_rad: float = deg_to_rad(float(spec.get("steer_angle_deg", 30.0)))
	var drift_factor: float = float(spec.get("drift_factor", 0.80))

	# Boost & EMP cooldown handling
	if pad_boost_timer > 0.0:
		pad_boost_timer = maxf(0.0, pad_boost_timer - delta)
	if emp_cooldown > 0.0:
		emp_cooldown = maxf(0.0, emp_cooldown - delta)
	if emp_slow_timer > 0.0:
		emp_slow_timer = maxf(0.0, emp_slow_timer - delta)

	var want_manual_boost := input_boost and input_throttle > 0.1 and boost_energy > 2.0 and emp_slow_timer <= 0.0
	if want_manual_boost:
		if not is_boosting and is_player:
			AudioManager.play_sfx("boost", -6.0, 1.0)
		boost_energy = maxf(0.0, boost_energy - 28.0 * delta)
	else:
		var is_drifting_now := _any_wheel_grounded() and speed_kmh > 24.0 and (input_handbrake or lateral_slip_amount > 0.25)
		var recharge_rate := 28.0 if is_drifting_now else 10.0
		boost_energy = minf(100.0, boost_energy + recharge_rate * delta)

	is_boosting = want_manual_boost or pad_boost_timer > 0.0
	var drs_bonus := 18.0 if (drs_active and emp_slow_timer <= 0.0) else 0.0
	var active_max_kmh := (max_kmh + (42.0 if is_boosting else 0.0) + drs_bonus) * (0.58 if emp_slow_timer > 0.0 else 1.0)

	# Speed-sensitive steering (left = +1, right = -1 around +Y)
	var speed_norm := clampf(speed_kmh / max_kmh, 0.0, 1.0)
	var steer_limit := lerpf(max_steer_rad, max_steer_rad * 0.16, pow(speed_norm, 0.52))
	var target_steer := input_steer * steer_limit
	var steer_rate := 3.2 if absf(input_steer) > 0.05 else 6.0
	_current_steer = move_toward(_current_steer, target_steer, steer_rate * delta)
	steering = _current_steer

	# Acceleration / Braking / Reverse
	var applied_engine := 0.0
	var applied_brake := 0.0
	var boost_mult := 1.48 if is_boosting else 1.0

	if input_throttle > 0.05:
		if forward_speed_mps < -2.0:
			applied_brake = brake_power * 1.2
		else:
			var top_ratio := clampf(1.0 - (speed_kmh / active_max_kmh), 0.0, 1.0)
			var low_end_punch := 1.15 if speed_kmh < 70.0 else 1.0
			applied_engine = input_throttle * base_force * boost_mult * low_end_punch * (0.25 + 0.75 * top_ratio)
			if speed_kmh >= active_max_kmh:
				applied_engine = 0.0
	elif input_brake > 0.05:
		if forward_speed_mps > 1.5:
			applied_brake = input_brake * brake_power
		else:
			# Smooth reverse up to 78 km/h
			if speed_kmh < 78.0:
				applied_engine = -input_brake * base_force * 0.62
	else:
		# Subtle rolling drag when coasting
		applied_brake = 2.5

	# Handbrake drift physics
	var rear_slip := _base_rear_friction
	if input_handbrake:
		rear_slip = lerpf(1.45, 0.95, drift_factor)
		applied_brake = maxf(applied_brake, 18.0)
		if speed_kmh > 25.0 and absf(input_steer) > 0.1:
			apply_torque(global_transform.basis.y * input_steer * mass * 2.1)
	elif lateral_slip_amount > 0.28 and speed_kmh > 45.0:
		# Natural high-speed power slide feel
		rear_slip = _base_rear_friction * 0.82

	for w in _rear_wheels:
		w.wheel_friction_slip = move_toward(w.wheel_friction_slip, rear_slip, 12.0 * delta)

	engine_force = applied_engine
	brake = applied_brake

	# Aerodynamic downforce + subtle anti-flip stabilization
	var downforce := speed_kmh * speed_kmh * 0.075
	apply_central_force(-global_transform.basis.y * downforce)

	var up_dot := global_transform.basis.y.dot(Vector3.UP)
	if up_dot < 0.75:
		var correction := global_transform.basis.y.cross(Vector3.UP)
		apply_torque(correction * mass * 16.0)

	# Gentle forward velocity alignment assist at high speed so arcade driving feels razor sharp
	if not input_handbrake and speed_kmh > 30.0 and absf(input_steer) < 0.15 and _any_wheel_grounded():
		var desired_vel := fwd_dir * forward_speed_mps
		var lateral_vel := linear_velocity - desired_vel - Vector3.UP * linear_velocity.y
		apply_central_force(-lateral_vel * mass * 1.15)

	_update_telemetry_and_fx(delta, input_throttle, input_brake)
	if NetworkManager.is_multiplayer:
		_broadcast_net_state(delta)


func _read_player_inputs() -> void:
	input_throttle = Input.get_action_strength("accelerate")
	input_brake = Input.get_action_strength("brake_reverse")
	input_steer = Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right")
	input_handbrake = Input.is_action_pressed("handbrake")
	input_boost = Input.is_action_pressed("boost")

	if Input.is_action_just_pressed("reset_car") and not controls_locked:
		reset_to_safe_transform()
	if Input.is_action_just_pressed("emp_pulse") and not controls_locked:
		trigger_emp_pulse()


func trigger_emp_pulse() -> bool:
	if emp_cooldown > 0.0 or boost_energy < 35.0:
		return false
	boost_energy = maxf(0.0, boost_energy - 35.0)
	emp_cooldown = 10.0
	if is_player:
		AudioManager.play_sfx("emp", -3.0, 1.0)
	_spawn_emp_ring_fx()
	emp_triggered.emit(self)
	if NetworkManager.is_multiplayer:
		if NetworkManager.is_ws_mode:
			NetworkManager.ws_send_emp(global_position)
		elif multiplayer.has_multiplayer_peer():
			_rpc_emp_fx.rpc()
	return true


func receive_emp_hit() -> void:
	emp_slow_timer = 1.6
	if is_player:
		AudioManager.play_sfx("emp", -4.0, 0.72)


@rpc("any_peer", "reliable")
func _rpc_emp_fx() -> void:
	if multiplayer.get_remote_sender_id() != owner_peer_id:
		return
	_spawn_emp_ring_fx()
	emp_triggered.emit(self)


func _spawn_emp_ring_fx() -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.4
	torus.outer_radius = 1.8
	torus.rings = 32
	torus.ring_segments = 12
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.0, 0.92, 1.0, 0.85)
	mat.emission_enabled = true
	mat.emission = Color(0.0, 0.92, 1.0)
	mat.emission_energy_multiplier = 2.6
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = mat
	ring.position = Vector3(0.0, 0.65, 0.0)
	add_child(ring)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(9.5, 1.0, 9.5), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.42)
	tw.chain().tween_callback(ring.queue_free)


func reset_to_safe_transform() -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	var t := last_safe_transform
	t.origin.y += 0.45
	global_transform = t


func trigger_pad_boost(duration: float = 1.6) -> void:
	pad_boost_timer = maxf(pad_boost_timer, duration)
	boost_energy = minf(100.0, boost_energy + 25.0)
	if is_player:
		AudioManager.play_sfx("boost", -4.0, 1.15)
	boost_pad_hit.emit()


func _any_wheel_grounded() -> bool:
	for w in _wheels:
		if w.is_in_contact():
			return true
	return false


func _update_telemetry_and_fx(delta: float, throttle: float, braking: float) -> void:
	# Simulated 6-speed cyber gearbox for tachometer & engine pitch
	var max_kmh: float = float(spec.get("max_speed_kmh", 245.0))
	var ratio := clampf(speed_kmh / max_kmh, 0.0, 1.15)
	var prev_gear := current_gear
	if forward_speed_mps < -1.0:
		current_gear = 0  # Reverse
		rpm_ratio = clampf(0.2 + speed_kmh / 80.0, 0.2, 0.95)
	else:
		current_gear = clampi(int(ratio * 5.2) + 1, 1, 6)
		if is_player and current_gear > prev_gear and prev_gear > 0:
			AudioManager.play_sfx("gearshift", -7.0, 1.0)
		var gear_low := float(current_gear - 1) / 6.0
		var gear_high := float(current_gear) / 6.0
		var in_gear := clampf((ratio - gear_low) / maxf(0.08, gear_high - gear_low), 0.0, 1.0)
		rpm_ratio = clampf(0.22 + in_gear * 0.72 + (0.08 if throttle > 0.1 else 0.0), 0.18, 1.0)

	if _visuals:
		_visuals.update_visual_state(throttle, braking, is_boosting, clampf(speed_kmh / max_kmh, 0.0, 1.0))

	if _boost_particles:
		_boost_particles.emitting = is_boosting

	var grounded := _any_wheel_grounded() or is_remote_proxy
	var drifting := grounded and speed_kmh > 24.0 and (input_handbrake or _net_handbrake or lateral_slip_amount > 0.25)
	if not controls_locked:
		max_speed_reached = maxf(max_speed_reached, speed_kmh)
		if drifting:
			total_drift_time += delta
	if _drift_particles_l and _drift_particles_r:
		_drift_particles_l.emitting = drifting
		_drift_particles_r.emitting = drifting

	# Engine & tire audio modulation
	if _engine_audio:
		var target_pitch := lerpf(0.62, 2.25, rpm_ratio) + (0.28 if is_boosting else 0.0)
		_engine_audio.pitch_scale = lerpf(_engine_audio.pitch_scale, target_pitch, 10.0 * delta)
		var target_vol := (-11.0 if is_player else -20.0) + ratio * 4.5 + (2.5 if throttle > 0.1 else 0.0)
		_engine_audio.volume_db = lerpf(_engine_audio.volume_db, target_vol, 8.0 * delta)

	if _tire_audio:
		var target_tire_db := -60.0
		if drifting:
			var slip_power := clampf(lateral_slip_amount * 1.8 + (0.45 if (input_handbrake or _net_handbrake) else 0.0), 0.1, 1.0)
			target_tire_db = lerpf(-22.0, -7.0 if is_player else -17.0, slip_power)
			_tire_audio.pitch_scale = lerpf(0.88, 1.24, slip_power)
		_tire_audio.volume_db = lerpf(_tire_audio.volume_db, target_tire_db, 12.0 * delta)


func _process_remote_proxy(delta: float) -> void:
	if not _net_initialized:
		return
	_net_target_pos += _net_target_vel * delta
	global_position = global_position.lerp(_net_target_pos, clampf(16.0 * delta, 0.0, 1.0))
	var cur_q := Quaternion(global_transform.basis)
	global_transform = Transform3D(Basis(cur_q.slerp(_net_target_rot, clampf(16.0 * delta, 0.0, 1.0))), global_position)

	var fwd_dir := global_transform.basis.z
	forward_speed_mps = _net_target_vel.dot(fwd_dir)
	speed_kmh = _net_target_vel.length() * 3.6
	var right_dir := global_transform.basis.x
	lateral_slip_amount = absf(_net_target_vel.dot(right_dir)) / maxf(4.0, _net_target_vel.length())
	is_boosting = _net_boosting
	steering = _net_steer
	_update_telemetry_and_fx(delta, _net_throttle, _net_brake)


func _broadcast_net_state(delta: float) -> void:
	_net_sync_timer += delta
	if _net_sync_timer < 0.04:  # 25 Hz network state sync
		return
	_net_sync_timer = 0.0
	if NetworkManager.is_ws_mode:
		var yaw := atan2(global_transform.basis.z.x, global_transform.basis.z.z)
		var payload := {
			"x": global_position.x,
			"y": global_position.y,
			"z": global_position.z,
			"yaw": yaw,
			"spd": forward_speed_mps,
			"vx": linear_velocity.x,
			"vy": linear_velocity.y,
			"vz": linear_velocity.z,
			"str": _current_steer,
			"thr": input_throttle,
			"brk": input_brake,
			"bst": is_boosting,
			"hb": input_handbrake,
			"lap": current_lap,
			"ncp": next_checkpoint_idx,
			"prog": total_progress,
			"fin": finished,
			"ft": finish_time,
			"pen": penalty_seconds,
			"bl": best_lap_time,
			"car": car_index,
			"name": racer_name,
		}
		if not is_player and not is_remote_proxy:
			payload["bot"] = name
		NetworkManager.ws_send_state(payload)
	elif multiplayer.has_multiplayer_peer():
		_rpc_sync_state.rpc(
			global_position,
			Quaternion(global_transform.basis),
			linear_velocity,
			_current_steer,
			input_throttle,
			input_brake,
			is_boosting,
			input_handbrake,
			current_lap,
			next_checkpoint_idx,
			total_progress,
			finished,
			finish_time
		)


func apply_ws_state(m: Dictionary) -> void:
	if not is_remote_proxy:
		return
	_net_target_pos = Vector3(float(m.get("x", global_position.x)), float(m.get("y", 0.35)), float(m.get("z", global_position.z)))
	var yaw := float(m.get("yaw", 0.0))
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	_net_target_rot = Quaternion(Basis.looking_at(-fwd, Vector3.UP))
	_net_target_vel = Vector3(float(m.get("vx", fwd.x * float(m.get("spd", 0.0)))), float(m.get("vy", 0.0)), float(m.get("vz", fwd.z * float(m.get("spd", 0.0)))))
	_net_steer = float(m.get("str", 0.0))
	_net_throttle = float(m.get("thr", 0.0))
	_net_brake = float(m.get("brk", 0.0))
	_net_boosting = bool(m.get("bst", false))
	_net_handbrake = bool(m.get("hb", false))
	current_lap = int(m.get("lap", current_lap))
	next_checkpoint_idx = int(m.get("ncp", next_checkpoint_idx))
	total_progress = float(m.get("prog", total_progress))
	finished = bool(m.get("fin", finished))
	finish_time = float(m.get("ft", finish_time))
	penalty_seconds = float(m.get("pen", penalty_seconds))
	best_lap_time = float(m.get("bl", best_lap_time))
	_net_initialized = true


@rpc("any_peer", "unreliable_ordered")
func _rpc_sync_state(
	pos: Vector3,
	rot: Quaternion,
	vel: Vector3,
	steer_val: float,
	thr: float,
	brk: float,
	bst: bool,
	hb: bool,
	lap_num: int,
	next_cp: int,
	prog: float,
	is_fin: bool,
	fin_t: float
) -> void:
	if multiplayer.get_remote_sender_id() != owner_peer_id:
		return
	_net_target_pos = pos
	_net_target_rot = rot
	_net_target_vel = vel
	_net_steer = steer_val
	_net_throttle = thr
	_net_brake = brk
	_net_boosting = bst
	_net_handbrake = hb
	current_lap = lap_num
	next_checkpoint_idx = next_cp
	total_progress = prog
	finished = is_fin
	finish_time = fin_t
	_net_initialized = true
