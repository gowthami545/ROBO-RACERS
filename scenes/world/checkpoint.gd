extends Area3D
class_name RaceCheckpoint
## Ordered race checkpoint gate with holographic active-target feedback.

signal checkpoint_entered(car: RoboCar, index: int)

@export var checkpoint_index: int = 0
@export var is_finish_line: bool = false

var _beacon_mat_l: StandardMaterial3D
var _beacon_mat_r: StandardMaterial3D
var _arch_mat: StandardMaterial3D


func setup(idx: int, width: float, finish: bool = false) -> void:
	checkpoint_index = idx
	is_finish_line = finish

	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width + 2.0, 7.0, 4.5)
	col.shape = box
	col.position = Vector3(0.0, 3.0, 0.0)
	add_child(col)

	# Visual holographic side pylons
	var base_color := Color(1.0, 0.2, 0.75) if is_finish_line else Color(0.0, 0.85, 1.0)
	_beacon_mat_l = _make_glow_mat(base_color, 1.6 if not is_finish_line else 3.2)
	_beacon_mat_r = _beacon_mat_l
	_arch_mat = _make_glow_mat(base_color, 0.6 if not is_finish_line else 2.2)
	_arch_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_arch_mat.albedo_color.a = 0.25 if not is_finish_line else 0.45

	var half_w := width * 0.5 + 0.6
	for side in [-1.0, 1.0]:
		var pylon := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.45, 5.2, 0.45)
		pylon.mesh = pm
		pylon.material_override = _beacon_mat_l
		pylon.position = Vector3(side * half_w, 2.6, 0.0)
		add_child(pylon)

	var beam := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width + 1.4, 0.28, 0.32)
	beam.mesh = bm
	beam.material_override = _arch_mat
	beam.position = Vector3(0.0, 5.1, 0.0)
	add_child(beam)

	body_entered.connect(_on_body_entered)


func set_highlighted(active: bool) -> void:
	if not _beacon_mat_l or is_finish_line:
		return
	if active:
		_beacon_mat_l.albedo_color = Color(0.2, 1.0, 0.5)
		_beacon_mat_l.emission = Color(0.2, 1.0, 0.5)
		_beacon_mat_l.emission_energy_multiplier = 4.2
		_arch_mat.albedo_color = Color(0.2, 1.0, 0.5, 0.55)
		_arch_mat.emission = Color(0.2, 1.0, 0.5)
		_arch_mat.emission_energy_multiplier = 2.8
	else:
		_beacon_mat_l.albedo_color = Color(0.0, 0.75, 1.0)
		_beacon_mat_l.emission = Color(0.0, 0.75, 1.0)
		_beacon_mat_l.emission_energy_multiplier = 1.1
		_arch_mat.albedo_color = Color(0.0, 0.75, 1.0, 0.14)
		_arch_mat.emission = Color(0.0, 0.75, 1.0)
		_arch_mat.emission_energy_multiplier = 0.6


func _on_body_entered(body: Node3D) -> void:
	if body is RoboCar:
		checkpoint_entered.emit(body as RoboCar, checkpoint_index)


func _make_glow_mat(col: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = energy
	return mat
