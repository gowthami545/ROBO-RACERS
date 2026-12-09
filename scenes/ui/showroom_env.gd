extends RefCounted
class_name ShowroomEnv
## Constructs a realistic 3D motorsport pit-bay / showroom hangar with studio lighting and reflections.


static func build_hangar(parent: Node3D, floor_mesh: MeshInstance3D = null) -> void:
	var floor_tex := TextureFactory.create_hangar_floor_textures()
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_texture = floor_tex["albedo"]
	floor_mat.roughness_texture = floor_tex["roughness"]
	floor_mat.uv1_scale = Vector3(12.0, 12.0, 1.0)
	floor_mat.metallic = 0.25
	floor_mat.clearcoat_enabled = true
	floor_mat.clearcoat = 0.35

	if floor_mesh:
		floor_mesh.material_override = floor_mat

	var root := Node3D.new()
	root.name = "HangarArchitecture"
	parent.add_child(root)

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.08, 0.10, 0.14)
	wall_mat.metallic = 0.45
	wall_mat.roughness = 0.55

	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.22, 0.25, 0.30)
	steel_mat.metallic = 0.85
	steel_mat.roughness = 0.28

	var softbox_mat := StandardMaterial3D.new()
	softbox_mat.albedo_color = Color(0.88, 0.93, 1.0)
	softbox_mat.emission_enabled = true
	softbox_mat.emission = Color(0.75, 0.88, 1.0)
	softbox_mat.emission_energy_multiplier = 0.95

	var accent_strip_mat := StandardMaterial3D.new()
	accent_strip_mat.albedo_color = Color(0.0, 0.82, 1.0)
	accent_strip_mat.emission_enabled = true
	accent_strip_mat.emission = Color(0.0, 0.82, 1.0)
	accent_strip_mat.emission_energy_multiplier = 1.35

	# Back & side hangar walls
	_add_box(root, Vector3(32.0, 10.0, 0.5), Vector3(0.0, 4.8, -8.5), wall_mat)
	_add_box(root, Vector3(0.5, 10.0, 24.0), Vector3(-12.0, 4.8, 1.0), wall_mat)
	_add_box(root, Vector3(0.5, 10.0, 24.0), Vector3(12.0, 4.8, 1.0), wall_mat)

	# Structural steel pillars along back wall
	for px: float in [-9.0, -4.5, 0.0, 4.5, 9.0]:
		_add_box(root, Vector3(0.45, 9.5, 0.65), Vector3(px, 4.7, -8.1), steel_mat)
		_add_box(root, Vector3(0.08, 7.2, 0.06), Vector3(px, 3.8, -7.75), accent_strip_mat)

	# Horizontal pit wall fascia & ceiling trusses
	_add_box(root, Vector3(26.0, 0.35, 0.7), Vector3(0.0, 3.2, -8.1), steel_mat)
	for tz: float in [-5.5, -1.5, 2.5]:
		_add_box(root, Vector3(24.0, 0.35, 0.35), Vector3(0.0, 6.2, tz), steel_mat)

	# Overhead studio softbox light panels (gives realistic sleek reflections on car hood & canopy)
	for sx: float in [-2.8, 0.0, 2.8]:
		_add_box(root, Vector3(1.8, 0.08, 5.2), Vector3(sx, 5.6, 0.0), softbox_mat)

	# Reflection probe so car metallic clearcoat reflects the studio lights & floor
	var probe := ReflectionProbe.new()
	probe.position = Vector3(0.0, 2.2, 0.0)
	probe.size = Vector3(22.0, 10.0, 20.0)
	probe.intensity = 0.85
	root.add_child(probe)


static func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
