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
	# [z, w_bot, w_pod, w_top, y_bot, y_pod, y_top] - smooth 14-station x 16-pt AMR23 silhouette
	var airbox_h := 1.03 if style != 2 else 1.07
	var stations: Array = [
		[-2.16, 0.14, 0.19, 0.11, 0.21, 0.48, 0.56],
		[-1.78, 0.17, 0.23, 0.13, 0.19, 0.56, 0.66],
		[-1.35, 0.22, 0.30, 0.16, 0.18, 0.62, 0.78],
		[-0.90, 0.36, 0.48, 0.22, 0.18, 0.61, 0.88],
		[-0.45, 0.52, 0.66, 0.27, 0.18, 0.61, 0.96],
		[-0.05, 0.56, 0.72, 0.31, 0.18, 0.63, airbox_h],
		[0.26,  0.48, 0.68, 0.31, 0.19, 0.62, 0.88],
		[0.52,  0.34, 0.39, 0.29, 0.19, 0.60, 0.68],
		[0.86,  0.29, 0.32, 0.25, 0.19, 0.58, 0.63],
		[1.22,  0.23, 0.25, 0.20, 0.20, 0.50, 0.54],
		[1.58,  0.18, 0.20, 0.16, 0.21, 0.43, 0.46],
		[1.96,  0.15, 0.17, 0.13, 0.20, 0.35, 0.37],
		[2.30,  0.11, 0.13, 0.09, 0.18, 0.26, 0.28],
		[2.55,  0.045, 0.055, 0.035, 0.16, 0.20, 0.21],
	]

	var rings: Array[PackedVector3Array] = []
	for s in stations:
		var z: float = s[0]
		var wb: float = s[1]
		var wp: float = s[2]
		var wt: float = s[3]
		var yb: float = s[4]
		var yp: float = s[5]
		var yt: float = s[6]
		var right: Array[Vector3] = [
			Vector3(0.0, yt, z),
			Vector3(wt * 0.72, yt - (yt - yp) * 0.14, z),
			Vector3(wt * 1.05, yp + (yt - yp) * 0.42, z),
			Vector3(wp, yp, z),
			Vector3(wp * 0.92, yb + (yp - yb) * 0.48, z),
			Vector3(wb * 0.84, yb + (yp - yb) * 0.16, z),
			Vector3(wb * 0.95, yb + 0.015, z),
			Vector3(wb * 0.48, yb, z),
			Vector3(0.0, yb, z),
		]
		var ring := PackedVector3Array()
		for pt in right:
			ring.append(pt)
		for k in range(7, 0, -1):
			ring.append(Vector3(-right[k].x, right[k].y, z))
		rings.append(ring)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(1)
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

	st.set_smooth_group(2)
	_add_ring_cap(st, rings[0], true)
	_add_ring_cap(st, rings[rings.size() - 1], false)
	st.index()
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
	# Tapered carbon ground-effect Venturi floor & lime/accent edge swoosh
	_add_box(_body_root, Vector3(1.62, 0.042, 2.25), Vector3(0.0, 0.165, -0.18), trim_material)
	for side: float in [-1.0, 1.0]:
		_add_box(_body_root, Vector3(0.032, 0.022, 1.78), Vector3(side * 0.81, 0.178, 0.08), accent_material)
		var swoosh := _add_box(_body_root, Vector3(0.028, 0.022, 0.62), Vector3(side * 0.65, 0.20, 0.78), accent_material)
		swoosh.rotation_degrees.y = side * -25.0
		# Dark radiator air intake scoop & bargeboard floor fence
		_add_box(_body_root, Vector3(0.30, 0.24, 0.14), Vector3(side * 0.45, 0.45, 0.28), trim_material)
		var fence := _add_box(_body_root, Vector3(0.035, 0.25, 0.34), Vector3(side * 0.74, 0.30, 0.48), trim_material)
		fence.rotation_degrees.y = side * 9.0
		# Upper sidepod cooling louver gills
		for gi in range(4):
			var gill := _add_box(_body_root, Vector3(0.18, 0.018, 0.06), Vector3(side * 0.44, 0.65 - float(gi) * 0.012, -0.10 - float(gi) * 0.16), trim_material)
			gill.rotation_degrees.x = 10.0
			gill.rotation_degrees.z = side * -10.0
		# F1 Side mirrors on slender aero stalks
		_add_box(_body_root, Vector3(0.22, 0.022, 0.032), Vector3(side * 0.44, 0.66, 0.58), trim_material)
		_add_box(_body_root, Vector3(0.16, 0.055, 0.09), Vector3(side * 0.56, 0.68, 0.56), body_material)

	# Open Cockpit tub + Robotic Driver Helmet & Cyber Visor
	_add_box(_body_root, Vector3(0.42, 0.10, 0.54), Vector3(0.0, 0.62, 0.44), trim_material)
	var helmet := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.142
	hm.height = 0.27
	helmet.mesh = hm
	helmet.material_override = body_material
	helmet.position = Vector3(0.0, 0.75, 0.36)
	_body_root.add_child(helmet)

	var helm_band := _add_cylinder(_body_root, 0.145, 0.145, 0.055, Vector3(0.0, 0.77, 0.36), accent_material, 16)
	helm_band.scale = Vector3(1.0, 1.0, 1.0)

	var visor := _add_box(_body_root, Vector3(0.21, 0.055, 0.12), Vector3(0.0, 0.76, 0.44), visor_material)
	visor.rotation_degrees.x = 9.0

	# Curved Tubular Titanium F1 Halo Protection Hoop
	var halo_pts: Array[Vector3] = [
		Vector3(-0.24, 0.67, 0.24),
		Vector3(-0.24, 0.86, 0.50),
		Vector3(-0.14, 0.89, 0.74),
		Vector3(0.0, 0.90, 0.84),
		Vector3(0.14, 0.89, 0.74),
		Vector3(0.24, 0.86, 0.50),
		Vector3(0.24, 0.67, 0.24),
	]
	for hi in range(halo_pts.size() - 1):
		_add_tube(halo_pts[hi], halo_pts[hi + 1], 0.026, trim_material)
	_add_tube(Vector3(0.0, 0.59, 0.94), Vector3(0.0, 0.90, 0.84), 0.026, trim_material)

	# Swept mid-sidepod AMR23 accent stripe
	for side: float in [-1.0, 1.0]:
		var mid_s := _add_box(_body_root, Vector3(0.024, 0.020, 1.05), Vector3(side * 0.62, 0.44, -0.30), accent_material)
		mid_s.rotation_degrees = Vector3(-6.0, side * 10.0, 0.0)
	# Overhead F1 Broadcast T-Cam pod + Nose livery ridge
	_add_box(_body_root, Vector3(0.18, 0.12, 0.10), Vector3(0.0, 0.94, 0.12), trim_material)
	_add_box(_body_root, Vector3(0.04, 0.10, 0.05), Vector3(0.0, 1.08, 0.08), trim_material)
	_add_box(_body_root, Vector3(0.32, 0.036, 0.065), Vector3(0.0, 1.14, 0.08), accent_material)
	var ridge := _add_box(_body_root, Vector3(0.065, 0.018, 1.55), Vector3(0.0, 0.46, 1.66), accent_material)
	ridge.rotation_degrees.x = -11.0


func _build_f1_suspension(wheels: Array[VehicleWheel3D]) -> void:
	# Exposed cylindrical carbon A-arms & diagonal pushrod struts bolted cleanly to hubs
	for w in wheels:
		var side := 1.0 if w.position.x >= 0.0 else -1.0
		var is_front := w.position.z > 0.0
		var inner_x := side * (0.17 if is_front else 0.22)
		var outer_x := w.position.x - side * 0.15
		var hub_y := w.wheel_radius
		var z_w := w.position.z

		_add_tube(Vector3(inner_x, hub_y - 0.05, z_w - 0.15), Vector3(outer_x, hub_y - 0.04, z_w), 0.018, trim_material)
		_add_tube(Vector3(inner_x, hub_y - 0.05, z_w + 0.15), Vector3(outer_x, hub_y - 0.04, z_w), 0.018, trim_material)
		_add_tube(Vector3(inner_x, hub_y + 0.09, z_w - 0.14), Vector3(outer_x, hub_y + 0.07, z_w), 0.017, trim_material)
		_add_tube(Vector3(inner_x, hub_y + 0.09, z_w + 0.14), Vector3(outer_x, hub_y + 0.07, z_w), 0.017, trim_material)
		_add_tube(Vector3(inner_x, hub_y + 0.14, z_w - 0.04), Vector3(outer_x, hub_y - 0.01, z_w), 0.015, trim_material)


func _build_f1_wings_and_lights(style: int, accent_col: Color, enable_spots: bool) -> void:
	# 1. Swept Delta Multi-Element F1 Front Wing (z = +2.10 .. +2.54)
	for side: float in [-1.0, 1.0]:
		var m1 := _add_box(_body_root, Vector3(1.04, 0.032, 0.34), Vector3(side * 0.50, 0.155, 2.34), trim_material)
		m1.rotation_degrees.y = side * -12.0
		var m2 := _add_box(_body_root, Vector3(0.98, 0.026, 0.20), Vector3(side * 0.48, 0.195, 2.24), body_material)
		m2.rotation_degrees = Vector3(11.0, side * -10.0, 0.0)
		var m3 := _add_box(_body_root, Vector3(0.95, 0.024, 0.16), Vector3(side * 0.47, 0.232, 2.13), body_material)
		m3.rotation_degrees = Vector3(16.0, side * -8.0, 0.0)
		var endp := _add_box(_body_root, Vector3(0.04, 0.24, 0.46), Vector3(side * 1.00, 0.25, 2.22), trim_material)
		endp.rotation_degrees = Vector3(0.0, side * 5.0, side * 7.0)
		var end_stripe := _add_box(_body_root, Vector3(0.045, 0.03, 0.44), Vector3(side * 1.01, 0.36, 2.22), accent_material)
		end_stripe.rotation_degrees = Vector3(0.0, side * 5.0, side * 7.0)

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

	# Central brushed-titanium tailpipe sticking out under rear wing (2023 F1 look)
	var ti_mat := StandardMaterial3D.new()
	ti_mat.albedo_color = Color(0.84, 0.87, 0.92)
	ti_mat.metallic = 0.96
	ti_mat.roughness = 0.14
	var pipe := _add_cylinder(_body_root, 0.072, 0.084, 0.42, Vector3(0.0, 0.56, -1.96), ti_mat, 16)
	pipe.rotation_degrees.x = 90.0

	var cone := _add_cylinder(_body_root, 0.015, 0.075, 0.48, Vector3(0.0, 0.56, -2.35), thruster_material, 12)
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
			var ex2 := _add_cylinder(_spoiler_node, 0.055, 0.065, 0.22, Vector3(side * 0.16, 0.44, -2.18), ti_mat, 12)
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
		_add_box(_spoiler_node, Vector3(0.035, 0.46, 0.42), Vector3(side * (wing_w * 0.5), 0.94, -2.04), trim_material)
		_add_box(_spoiler_node, Vector3(0.018, 0.24, 0.018), Vector3(side * (wing_w * 0.5), 0.90, -2.24), brake_material)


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
	cr_torus.inner_radius = radius * 0.64
	cr_torus.outer_radius = radius * 0.71
	cr_torus.rings = 30
	cr_torus.ring_segments = 10
	compound_ring.mesh = cr_torus
	compound_ring.material_override = caliper_mat
	compound_ring.rotation_degrees.z = 90.0
	compound_ring.position = Vector3(side_sign * (width * 0.45), 0.0, 0.0)
	wheel.add_child(compound_ring)

	if not is_rear:
		# Curved 2023 F1 over-tire carbon wake deflector ("wheel brow")
		var brow := MeshInstance3D.new()
		var bt := TorusMesh.new()
		bt.inner_radius = radius * 1.06
		bt.outer_radius = radius * 1.16
		bt.rings = 24
		bt.ring_segments = 8
		brow.mesh = bt
		brow.material_override = trim_material
		brow.rotation_degrees = Vector3(32.0, 0.0, 90.0)
		brow.position = Vector3(-side_sign * (width * 0.46), 0.02, 0.02)
		wheel.add_child(brow)

	# Dark carbon F1 aero wheel cover & brushed titanium center-lock nut (2023 spec)
	var aero_cover := _add_cylinder(wheel, radius * 0.61, radius * 0.56, width * 0.96, Vector3.ZERO, alloy_mat, 22)
	aero_cover.rotation_degrees.z = 90.0
	var ti_nut_mat := StandardMaterial3D.new()
	ti_nut_mat.albedo_color = Color(0.84, 0.87, 0.92)
	ti_nut_mat.metallic = 0.95
	ti_nut_mat.roughness = 0.16
	var center_nut := _add_cylinder(wheel, radius * 0.16, radius * 0.16, width * 1.04, Vector3.ZERO, ti_nut_mat, 14)
	center_nut.rotation_degrees.z = 90.0


func _add_tube(p1: Vector3, p2: Vector3, r: float, mat: Material) -> MeshInstance3D:
	var dir := p2 - p1
	var length := dir.length()
	if length < 0.001:
		return null
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = r
	mesh.bottom_radius = r
	mesh.height = length
	mesh.radial_segments = 10
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = (p1 + p2) * 0.5
	var up := Vector3.UP
	var axis := up.cross(dir.normalized())
	if axis.length() > 0.0001:
		mi.quaternion = Quaternion(axis.normalized(), up.angle_to(dir.normalized()))
	_body_root.add_child(mi)
	return mi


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
