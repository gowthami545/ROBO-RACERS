extends Node3D
class_name RoboCarVisuals
## Sculpted Futuristic F1 Formula Race Car with exposed wishbone suspension, halo, front/rear wings, and F1 wheels.

var accent_material: StandardMaterial3D
var visor_material: StandardMaterial3D
var brake_material: StandardMaterial3D
var thruster_material: StandardMaterial3D
var body_material: StandardMaterial3D
var trim_material: StandardMaterial3D
var glass_material: StandardMaterial3D

var _body_root: Node3D
var _thruster_cones: Array[MeshInstance3D] = []
var _spoiler_node: Node3D
var _headlights: Array[SpotLight3D] = []


func build_car(spec: Dictionary, wheels: Array[VehicleWheel3D], enable_headlight_spots: bool = false) -> void:
	if _body_root:
		_body_root.queue_free()
	_thruster_cones.clear()
	_headlights.clear()

	_body_root = Node3D.new()
	_body_root.name = "BodyMeshRoot"
	add_child(_body_root)

	var body_col: Color = spec.get("body_color", Color(0.11, 0.16, 0.22))
	var accent_col: Color = spec.get("accent_color", Color(0.0, 0.90, 0.86))
	var trim_col: Color = spec.get("trim_color", Color(0.08, 0.09, 0.12))
	var style: int = int(spec.get("chassis_style", 0))

	# Metallic F1 clearcoat livery paint
	body_material = StandardMaterial3D.new()
	body_material.albedo_color = body_col.lightened(0.06)
	body_material.metallic = 0.72
	body_material.roughness = 0.22
	body_material.clearcoat_enabled = true
	body_material.clearcoat = 0.88
	body_material.clearcoat_roughness = 0.08

	# Exposed carbon-fiber aero material
	trim_material = StandardMaterial3D.new()
	trim_material.albedo_color = trim_col
	trim_material.metallic = 0.42
	trim_material.roughness = 0.46

	# Dark glossy visor / halo / helmet glass
	glass_material = StandardMaterial3D.new()
	glass_material.albedo_color = Color(0.02, 0.03, 0.06, 0.98)
	glass_material.metallic = 0.92
	glass_material.roughness = 0.06
	glass_material.clearcoat_enabled = true
	glass_material.clearcoat = 1.0

	# Crisp F1 livery accent stripe
	accent_material = StandardMaterial3D.new()
	accent_material.albedo_color = accent_col
	accent_material.emission_enabled = true
	accent_material.emission = accent_col
	accent_material.emission_energy_multiplier = 1.45

	# Nose / Halo forward optic lights
	visor_material = StandardMaterial3D.new()
	visor_material.albedo_color = Color(0.92, 0.97, 1.0)
	visor_material.emission_enabled = true
	visor_material.emission = Color(0.85, 0.95, 1.0).lerp(accent_col, 0.3)
	visor_material.emission_energy_multiplier = 2.0

	# F1 Rear FIA Rain / Brake Light
	brake_material = StandardMaterial3D.new()
	brake_material.albedo_color = Color(1.0, 0.08, 0.10)
	brake_material.emission_enabled = true
	brake_material.emission = Color(1.0, 0.06, 0.10)
	brake_material.emission_energy_multiplier = 1.6

	# Rear plasma turbine afterburner
	thruster_material = StandardMaterial3D.new()
	thruster_material.albedo_color = accent_col
	thruster_material.emission_enabled = true
	thruster_material.emission = accent_col
	thruster_material.emission_energy_multiplier = 2.2
	thruster_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	thruster_material.albedo_color.a = 0.72

	# 1. Narrow F1 Monocoque + Sidepod Sculpted Shell
	var hull_mi := MeshInstance3D.new()
	hull_mi.mesh = _build_f1_monocoque_mesh(style)
	hull_mi.material_override = body_material
	_body_root.add_child(hull_mi)

	# 2. Carbon Ground-Effect Underfloor, Sidepods, Halo & Robotic Driver Helmet
	_build_f1_aero_and_cockpit(accent_col)

	# 3. Exposed Carbon-Fiber Double-Wishbone Suspension bolted to wheels
	_build_f1_suspension(wheels)

	# 4. Wide Multi-Element F1 Front Wing & Rear Exhaust / FIA Rain Light
	_build_f1_wings_and_lights(style, accent_col, enable_headlight_spots)

	# 5. F1 Wheels (Front narrower 0.36r, Rear wider 0.39r) with colored tire stripes & 5-spoke center-locks
	for wheel in wheels:
		_build_f1_wheel_mesh(wheel, accent_col)


func _build_f1_monocoque_mesh(style: int) -> ArrayMesh:
	# [z, w_bot, w_sh, w_top, y_bot, y_sh, y_top] - narrow F1 nose & coke-bottle rear!
	var airbox_h := 1.03 if style != 2 else 1.07
	var sections: Array = [
		[-2.15, 0.20, 0.24, 0.14, 0.22, 0.56, 0.64],  # Rear gearbox tail
		[-1.42, 0.28, 0.34, 0.16, 0.19, 0.66, 0.84],  # Coke-bottle rear axle clearance
		[-0.65, 0.62, 0.60, 0.26, 0.18, 0.62, 0.96],  # Sidepod taper
		[0.18,  0.70, 0.68, 0.30, 0.18, 0.64, airbox_h],  # Sidepod intakes & airbox
		[0.75,  0.34, 0.36, 0.26, 0.18, 0.60, 0.68],  # Cockpit bulkhead
		[1.50,  0.24, 0.26, 0.18, 0.20, 0.50, 0.54],  # Front suspension bulkhead (clear of wheels!)
		[2.12,  0.18, 0.20, 0.14, 0.19, 0.36, 0.39],  # Nose slope
		[2.44,  0.13, 0.14, 0.09, 0.18, 0.26, 0.28],  # Nose cone tip
	]

	var rings: Array[PackedVector3Array] = []
	for s in sections:
		var z: float = s[0]
		var wb: float = s[1]
		var ws: float = s[2]
		var wr: float = s[3]
		var yb: float = s[4]
		var ys: float = s[5]
		var yr: float = s[6]
		rings.append(PackedVector3Array([
			Vector3(wr, yr, z),
			Vector3(ws, ys, z),
			Vector3(wb, yb, z),
			Vector3(-wb, yb, z),
			Vector3(-ws, ys, z),
			Vector3(-wr, yr, z),
		]))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(rings.size() - 1):
		var r0 := rings[i]
		var r1 := rings[i + 1]
		var count := r0.size()
		for j in range(count):
			var jn := (j + 1) % count
			var v00 := r0[j]
			var v01 := r0[jn]
			var v10 := r1[j]
			var v11 := r1[jn]
			# Clockwise front-face winding for Godot CULL_BACK
			st.add_vertex(v00)
			st.add_vertex(v01)
			st.add_vertex(v10)

			st.add_vertex(v01)
			st.add_vertex(v11)
			st.add_vertex(v10)

	_add_ring_cap(st, rings[0], true)
	_add_ring_cap(st, rings[rings.size() - 1], false)
	st.generate_normals()
	return st.commit()


func _add_ring_cap(st: SurfaceTool, r: PackedVector3Array, reverse: bool) -> void:
	var center := Vector3.ZERO
	for v in r:
		center += v
	center /= float(r.size())
	var count := r.size()
	for j in range(count):
		var jn := (j + 1) % count
		if reverse:
			st.add_vertex(center)
			st.add_vertex(r[jn])
			st.add_vertex(r[j])
		else:
			st.add_vertex(center)
			st.add_vertex(r[j])
			st.add_vertex(r[jn])


func _build_f1_aero_and_cockpit(accent_col: Color) -> void:
	# Carbon ground-effect Venturi floor & side skirts
	_add_box(_body_root, Vector3(1.48, 0.045, 2.55), Vector3(0.0, 0.16, -0.25), trim_material)
	for side: float in [-1.0, 1.0]:
		_add_box(_body_root, Vector3(0.04, 0.02, 2.35), Vector3(side * 0.74, 0.17, -0.25), accent_material)
		# Dark radiator air intake scoop
		_add_box(_body_root, Vector3(0.32, 0.28, 0.16), Vector3(side * 0.46, 0.44, 0.22), trim_material)
		# Bargeboard aero turning vanes
		_add_box(_body_root, Vector3(0.035, 0.26, 0.46), Vector3(side * 0.66, 0.30, 0.65), trim_material)
		# F1 Side mirrors on slender aero stalks
		_add_box(_body_root, Vector3(0.24, 0.025, 0.04), Vector3(side * 0.44, 0.64, 0.56), trim_material)
		_add_box(_body_root, Vector3(0.16, 0.065, 0.10), Vector3(side * 0.56, 0.66, 0.54), body_material)

	# Open Cockpit tub + Robotic Driver Helmet & Cyber Visor
	_add_box(_body_root, Vector3(0.46, 0.14, 0.65), Vector3(0.0, 0.64, 0.44), trim_material)
	var helmet := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.145
	hm.height = 0.27
	helmet.mesh = hm
	helmet.material_override = body_material
	helmet.position = Vector3(0.0, 0.78, 0.34)
	_body_root.add_child(helmet)

	var visor := _add_box(_body_root, Vector3(0.22, 0.06, 0.14), Vector3(0.0, 0.79, 0.42), accent_material)
	visor.rotation_degrees.x = 12.0

	# Titanium F1 Halo Cockpit Protection Hoop
	var halo_post := _add_box(_body_root, Vector3(0.045, 0.26, 0.06), Vector3(0.0, 0.77, 0.80), trim_material)
	halo_post.rotation_degrees.x = -26.0
	for side: float in [-1.0, 1.0]:
		var arm := _add_box(_body_root, Vector3(0.05, 0.05, 0.68), Vector3(side * 0.22, 0.88, 0.46), trim_material)
		arm.rotation_degrees.y = side * -20.0
	_add_box(_body_root, Vector3(0.24, 0.045, 0.10), Vector3(0.0, 0.88, 0.76), trim_material)

	# Overhead F1 Broadcast T-Cam pod
	_add_box(_body_root, Vector3(0.05, 0.10, 0.06), Vector3(0.0, 1.08, 0.10), trim_material)
	_add_box(_body_root, Vector3(0.32, 0.04, 0.08), Vector3(0.0, 1.14, 0.10), accent_material)

	# Top nose livery stripe
	_add_box(_body_root, Vector3(0.09, 0.02, 1.45), Vector3(0.0, 0.48, 1.65), accent_material)


func _build_f1_suspension(wheels: Array[VehicleWheel3D]) -> void:
	# Build exposed upper/lower carbon wishbones connecting monocoque to exact wheel positions
	for w in wheels:
		var side := 1.0 if w.position.x >= 0.0 else -1.0
		var is_front := w.position.z > 0.0
		var inner_x := side * (0.20 if is_front else 0.22)
		var outer_x := w.position.x - side * 0.14
		var hub_y := w.wheel_radius
		var z_w := w.position.z

		var span := absf(outer_x - inner_x)
		var mid_x := (inner_x + outer_x) * 0.5

		# Upper & lower wishbone arms (swept V-angles)
		for z_off: float in [-0.14, 0.14]:
			var arm_low := _add_box(_body_root, Vector3(span, 0.032, 0.042), Vector3(mid_x, hub_y - 0.05, z_w + z_off * 0.5), trim_material)
			arm_low.rotation_degrees.y = side * (-z_off * 60.0)
			var arm_up := _add_box(_body_root, Vector3(span, 0.028, 0.038), Vector3(mid_x, hub_y + 0.09, z_w + z_off * 0.5), trim_material)
			arm_up.rotation_degrees.y = side * (-z_off * 60.0)

		# Diagonal pushrod strut
		var pushrod := _add_box(_body_root, Vector3(span * 1.05, 0.026, 0.028), Vector3(mid_x, hub_y + 0.12, z_w), trim_material)
		pushrod.rotation_degrees.z = side * -18.0


func _build_f1_wings_and_lights(style: int, accent_col: Color, enable_spots: bool) -> void:
	# 1. Wide Multi-Element F1 Front Wing (z = +2.15 .. +2.50, clear ahead of front wheels!)
	_add_box(_body_root, Vector3(1.98, 0.04, 0.36), Vector3(0.0, 0.14, 2.34), trim_material)
	var flap := _add_box(_body_root, Vector3(1.92, 0.035, 0.22), Vector3(0.0, 0.19, 2.24), body_material)
	flap.rotation_degrees.x = 14.0
	_add_box(_body_root, Vector3(1.94, 0.018, 0.04), Vector3(0.0, 0.15, 2.52), accent_material)
	for side: float in [-1.0, 1.0]:
		_add_box(_body_root, Vector3(0.04, 0.24, 0.44), Vector3(side * 0.99, 0.24, 2.32), body_material)
		_add_box(_body_root, Vector3(0.045, 0.03, 0.42), Vector3(side * 0.99, 0.35, 2.32), accent_material)

	# Forward cyber nose optics + optional SpotLight3D beams
	for side: float in [-1.0, 1.0]:
		_add_box(_body_root, Vector3(0.06, 0.04, 0.16), Vector3(side * 0.14, 0.31, 2.32), visor_material)
		if enable_spots:
			var spot := SpotLight3D.new()
			spot.light_color = Color(0.90, 0.96, 1.0)
			spot.light_energy = 5.5
			spot.spot_range = 68.0
			spot.spot_angle = 32.0
			spot.spot_attenuation = 1.4
			spot.position = Vector3(side * 0.24, 0.38, 2.42)
			spot.rotation_degrees = Vector3(-5.0, 180.0, 0.0)
			_body_root.add_child(spot)
			_headlights.append(spot)

	# 2. Rear Carbon Diffuser, Central Titanium Exhaust & FIA Flashing Rain/Brake Light
	_add_box(_body_root, Vector3(0.92, 0.12, 0.28), Vector3(0.0, 0.18, -2.14), trim_material)
	for x_fin: float in [-0.36, -0.14, 0.14, 0.36]:
		_add_box(_body_root, Vector3(0.03, 0.15, 0.30), Vector3(x_fin, 0.18, -2.16), trim_material)

	var metal_pipe := StandardMaterial3D.new()
	metal_pipe.albedo_color = Color(0.36, 0.38, 0.42)
	metal_pipe.metallic = 0.95
	metal_pipe.roughness = 0.2
	var pipe := _add_cylinder(_body_root, 0.085, 0.095, 0.26, Vector3(0.0, 0.44, -2.18), metal_pipe, 16)
	pipe.rotation_degrees.x = 90.0

	var cone := _add_cylinder(_body_root, 0.015, 0.075, 0.48, Vector3(0.0, 0.44, -2.44), thruster_material, 12)
	cone.rotation_degrees.x = -90.0
	_thruster_cones.append(cone)

	# FIA center brake/rain light
	_add_box(_body_root, Vector3(0.11, 0.14, 0.06), Vector3(0.0, 0.32, -2.24), brake_material)

	# 3. F1 Shark Fin + Style-Distinct Aero & DRS Rear Wing
	_spoiler_node = Node3D.new()
	_body_root.add_child(_spoiler_node)

	var fin_h := 0.28 if style != 3 else 0.42
	var fin := _add_box(_spoiler_node, Vector3(0.035, fin_h, 1.02), Vector3(0.0, 0.88, -0.95), body_material)
	fin.rotation_degrees.x = -6.0
	_add_box(_spoiler_node, Vector3(0.04, 0.025, 0.90), Vector3(0.0, 0.88 + fin_h * 0.45, -0.95), accent_material)

	# Style-specific distinct F1 body features
	if style == 1:
		# Scuderia Volt-F1: Sidepod cooling louver gills + split V-gull rear wing
		for side: float in [-1.0, 1.0]:
			for g_i in range(3):
				var gill := _add_box(_spoiler_node, Vector3(0.20, 0.025, 0.14), Vector3(side * 0.48, 0.65, -0.20 - float(g_i) * 0.22), trim_material)
				gill.rotation_degrees.x = 18.0
			var split_blade := _add_box(_spoiler_node, Vector3(0.74, 0.04, 0.24), Vector3(side * 0.44, 1.15, -2.08), body_material)
			split_blade.rotation_degrees.z = side * 8.0
	elif style == 2:
		# Titan-F1 Papaya: Twin ram-air turbo horns flanking airbox + heavy bi-plane rear drag wing
		for side: float in [-1.0, 1.0]:
			var horn := _add_cylinder(_spoiler_node, 0.075, 0.09, 0.55, Vector3(side * 0.24, 0.96, -0.05), trim_material, 12)
			horn.rotation_degrees.x = 90.0
			_add_box(_spoiler_node, Vector3(0.14, 0.04, 0.14), Vector3(side * 0.24, 0.96, 0.23), accent_material)
		var lower_beam := _add_box(_spoiler_node, Vector3(1.54, 0.045, 0.22), Vector3(0.0, 0.82, -2.04), trim_material)
		lower_beam.rotation_degrees.x = -10.0
	elif style == 3:
		# Phantom-F1 Hyperion: Forward delta nose canards + dual angled exhaust tips + sweeping winglet arches
		for side: float in [-1.0, 1.0]:
			var canard := _add_box(_spoiler_node, Vector3(0.28, 0.03, 0.16), Vector3(side * 0.24, 0.42, 1.85), accent_material)
			canard.rotation_degrees.y = side * -28.0
			var ex2 := _add_cylinder(_spoiler_node, 0.055, 0.065, 0.22, Vector3(side * 0.16, 0.44, -2.18), metal_pipe, 12)
			ex2.rotation_degrees.x = 90.0

	# Swan-neck rear wing pylon & main DRS wing
	_add_box(_spoiler_node, Vector3(0.045, 0.48, 0.20), Vector3(0.0, 0.82, -1.96), trim_material)
	var wing_w := 1.56 if style != 2 else 1.70
	var main_plane := _add_box(_spoiler_node, Vector3(wing_w, 0.04, 0.28), Vector3(0.0, 1.04, -2.02), trim_material)
	main_plane.rotation_degrees.x = -8.0
	if style != 1:
		var drs_flap := _add_box(_spoiler_node, Vector3(wing_w - 0.04, 0.035, 0.18), Vector3(0.0, 1.13, -2.10), body_material)
		drs_flap.rotation_degrees.x = -18.0
		_add_box(_spoiler_node, Vector3(wing_w - 0.06, 0.02, 0.04), Vector3(0.0, 1.16, -2.18), accent_material)

	for side: float in [-1.0, 1.0]:
		_add_box(_spoiler_node, Vector3(0.04, 0.46, 0.42), Vector3(side * (wing_w * 0.5), 0.94, -2.04), body_material)
		_add_box(_spoiler_node, Vector3(0.045, 0.34, 0.04), Vector3(side * (wing_w * 0.5), 0.94, -2.24), brake_material)


func _build_f1_wheel_mesh(wheel: VehicleWheel3D, accent_col: Color) -> void:
	for child in wheel.get_children():
		child.queue_free()

	var radius := wheel.wheel_radius
	var is_rear := wheel.position.z < 0.0
	var width := 0.34 if is_rear else 0.27

	var tire_mat := StandardMaterial3D.new()
	tire_mat.albedo_color = Color(0.04, 0.042, 0.048)
	tire_mat.roughness = 0.86
	tire_mat.metallic = 0.05

	var alloy_mat := StandardMaterial3D.new()
	alloy_mat.albedo_color = Color(0.24, 0.26, 0.30)
	alloy_mat.metallic = 0.90
	alloy_mat.roughness = 0.22

	var rotor_mat := StandardMaterial3D.new()
	rotor_mat.albedo_color = Color(0.32, 0.34, 0.38)
	rotor_mat.metallic = 0.85
	rotor_mat.roughness = 0.35

	var caliper_mat := StandardMaterial3D.new()
	caliper_mat.albedo_color = accent_col
	caliper_mat.emission_enabled = true
	caliper_mat.emission = accent_col
	caliper_mat.emission_energy_multiplier = 1.1

	# Hollow F1 Slick Tire (TorusMesh)
	var tire_mi := MeshInstance3D.new()
	var tire_torus := TorusMesh.new()
	tire_torus.inner_radius = radius * 0.58
	tire_torus.outer_radius = radius
	tire_torus.rings = 32
	tire_torus.ring_segments = 16
	tire_mi.mesh = tire_torus
	tire_mi.material_override = tire_mat
	tire_mi.rotation_degrees.z = 90.0
	tire_mi.scale = Vector3(1.0, width / (radius * 0.42), 1.0)
	wheel.add_child(tire_mi)

	# Pirelli-style colored compound ring on outer sidewall
	var side_sign := 1.0 if wheel.position.x >= 0.0 else -1.0
	var compound_ring := MeshInstance3D.new()
	var cr_torus := TorusMesh.new()
	cr_torus.inner_radius = radius * 0.62
	cr_torus.outer_radius = radius * 0.67
	cr_torus.rings = 28
	cr_torus.ring_segments = 8
	compound_ring.mesh = cr_torus
	compound_ring.material_override = caliper_mat
	compound_ring.rotation_degrees.z = 90.0
	compound_ring.position = Vector3(side_sign * (width * 0.44), 0.0, 0.0)
	wheel.add_child(compound_ring)

	# Recessed wheel barrel & brake rotor
	var barrel := _add_cylinder(wheel, radius * 0.58, radius * 0.58, width * 0.45, Vector3.ZERO, trim_material, 24)
	barrel.rotation_degrees.z = 90.0
	var rotor := _add_cylinder(wheel, radius * 0.46, radius * 0.46, width * 0.55, Vector3.ZERO, rotor_mat, 20)
	rotor.rotation_degrees.z = 90.0

	# 5-Spoke F1 Rim Star + Center-Lock Nut
	var rim_x := side_sign * (width * 0.40)
	for s_i in range(5):
		var ang := float(s_i) * (TAU / 5.0)
		var spoke := _add_box(wheel, Vector3(0.03, radius * 0.54, 0.042), Vector3(rim_x, cos(ang) * radius * 0.28, sin(ang) * radius * 0.28), alloy_mat)
		spoke.rotation.x = ang

	_add_box(wheel, Vector3(0.05, 0.11, 0.085), Vector3(side_sign * (width * 0.28), radius * 0.28, -radius * 0.16), caliper_mat)

	var center_nut := _add_cylinder(wheel, radius * 0.14, radius * 0.14, width * 0.92, Vector3.ZERO, caliper_mat, 12)
	center_nut.rotation_degrees.z = 90.0


func update_visual_state(throttle: float, braking: float, boosting: bool, speed_ratio: float) -> void:
	if brake_material:
		brake_material.emission_energy_multiplier = 4.4 if braking > 0.1 else 1.4
	if thruster_material:
		thruster_material.emission_energy_multiplier = 1.6 + speed_ratio * 1.5 + (2.6 if boosting else 0.0)
	for cone in _thruster_cones:
		var length_scale := 0.25 + absf(throttle) * 0.65 + speed_ratio * 0.45 + (0.95 if boosting else 0.0)
		cone.scale = Vector3(1.0 + (0.2 if boosting else 0.0), length_scale, 1.0 + (0.2 if boosting else 0.0))
		cone.visible = (throttle > 0.15 or boosting)


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _add_cylinder(parent: Node3D, top_r: float, bottom_r: float, height: float, pos: Vector3, mat: Material, radial_segs: int = 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = height
	mesh.radial_segments = radial_segs
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi
