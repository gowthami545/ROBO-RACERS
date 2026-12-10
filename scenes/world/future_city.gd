extends Node3D
class_name FutureCity
## Procedural futuristic open-world city, neon GP circuit, boost pads, and lighting.

const TRACK_WIDTH := 18.0
const TRACK_SAMPLE_COUNT := 240
const CHECKPOINT_COUNT := 10

var track_curve: Curve3D
var track_points: PackedVector3Array = PackedVector3Array()
var track_tangents: PackedVector3Array = PackedVector3Array()
var track_length: float = 0.0
var checkpoints: Array[RaceCheckpoint] = []

var _city_root: Node3D
var _track_root: Node3D
var _checkpoint_root: Node3D
var _boost_pads_root: Node3D
var _theme: Dictionary = {}


func build_environment(free_roam: bool = false) -> void:
	_theme = GameManager.get_selected_theme_spec()
	_clear_children()
	_setup_world_environment()
	_setup_ground_floor()
	_build_track_curve()
	_build_track_mesh()
	_build_track_barriers(free_roam)
	_build_start_finish_gantry()
	_build_checkpoints()
	_build_boost_pads()
	_build_city_grid_and_skyscrapers(free_roam)


func _clear_children() -> void:
	for name_str in ["CityRoot", "TrackRoot", "CheckpointRoot", "BoostPadsRoot", "GroundBody", "WorldEnv", "SunLight", "CityReflectionProbe"]:
		var n := get_node_or_null(name_str)
		if n:
			n.queue_free()
	checkpoints.clear()


func _setup_world_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = _theme.get("sky_top", Color(0.025, 0.045, 0.12))
	sky_mat.sky_horizon_color = _theme.get("sky_horizon", Color(0.18, 0.14, 0.34))
	sky_mat.ground_bottom_color = Color(0.02, 0.025, 0.05)
	sky_mat.ground_horizon_color = _theme.get("ground_horizon", Color(0.10, 0.10, 0.22))
	sky_mat.sun_angle_max = 18.0
	sky.sky_material = sky_mat
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = float(_theme.get("ambient_energy", 0.85))
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.48
	env.glow_strength = 0.90
	env.glow_bloom = 0.09
	env.glow_hdr_threshold = 1.15
	env.fog_enabled = true
	env.fog_light_color = _theme.get("fog_color", Color(0.09, 0.10, 0.22))
	env.fog_density = 0.0012

	var we := WorldEnvironment.new()
	we.name = "WorldEnv"
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.light_color = _theme.get("sun_color", Color(0.88, 0.85, 1.0))
	sun.light_energy = float(_theme.get("sun_energy", 1.25))
	sun.rotation_degrees = Vector3(-36.0, -35.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 190.0
	add_child(sun)

	var probe := ReflectionProbe.new()
	probe.name = "CityReflectionProbe"
	probe.position = Vector3(110.0, 20.0, 0.0)
	probe.size = Vector3(700.0, 140.0, 700.0)
	probe.intensity = 0.75
	add_child(probe)


func _setup_ground_floor() -> void:
	var body := StaticBody3D.new()
	body.name = "GroundBody"
	body.collision_layer = 1
	body.collision_mask = 1

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1400.0, 4.0, 1400.0)
	col.shape = box
	col.position = Vector3(60.0, -2.0, 0.0)
	body.add_child(col)

	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1400.0, 1400.0)
	floor_mesh.mesh = plane
	floor_mesh.position = Vector3(60.0, -0.02, 0.0)

	var floor_tex := TextureFactory.create_hangar_floor_textures()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = _theme.get("ground_tint", Color(1.0, 1.0, 1.0))
	mat.albedo_texture = floor_tex["albedo"]
	mat.roughness_texture = floor_tex["roughness"]
	mat.uv1_scale = Vector3(140.0, 140.0, 1.0)
	mat.metallic = 0.14
	floor_mesh.material_override = mat
	body.add_child(floor_mesh)
	add_child(body)


func _build_track_curve() -> void:
	track_curve = Curve3D.new()
	var control_pts: Array[Vector3] = [
		Vector3(0.0, 0.0, -85.0),
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 95.0),
		Vector3(24.0, 0.0, 178.0),
		Vector3(112.0, 0.0, 224.0),
		Vector3(208.0, 0.0, 192.0),
		Vector3(260.0, 0.0, 108.0),
		Vector3(204.0, 0.0, 24.0),
		Vector3(258.0, 0.0, -68.0),
		Vector3(230.0, 0.0, -174.0),
		Vector3(122.0, 0.0, -228.0),
		Vector3(38.0, 0.0, -182.0),
		Vector3(0.0, 0.0, -135.0),
	]

	var n := control_pts.size()
	for i in range(n):
		var prev := control_pts[(i - 1 + n) % n]
		var curr := control_pts[i]
		var next := control_pts[(i + 1) % n]
		var tangent := (next - prev).normalized()
		var handle_len := minf(curr.distance_to(prev), curr.distance_to(next)) * 0.34
		track_curve.add_point(curr, -tangent * handle_len, tangent * handle_len)

	# Close the loop cleanly
	var first_in := track_curve.get_point_in(0)
	var first_out := track_curve.get_point_out(0)
	track_curve.add_point(control_pts[0], first_in, first_out)

	track_length = track_curve.get_baked_length()
	track_points.clear()
	track_tangents.clear()

	for i in range(TRACK_SAMPLE_COUNT):
		var d := (float(i) / float(TRACK_SAMPLE_COUNT)) * track_length
		var p := track_curve.sample_baked(d, true)
		var p_next := track_curve.sample_baked(fmod(d + 1.5, track_length), true)
		var tang := (p_next - p)
		tang.y = 0.0
		if tang.length_squared() < 0.0001:
			tang = Vector3.FORWARD
		track_points.append(p)
		track_tangents.append(tang.normalized())


func _build_track_mesh() -> void:
	_track_root = Node3D.new()
	_track_root.name = "TrackRoot"
	add_child(_track_root)

	# 1. Textured Wet Reflective Asphalt Road Ribbon
	var asphalt := TextureFactory.create_asphalt_textures()
	var road_mat := StandardMaterial3D.new()
	road_mat.albedo_texture = asphalt["albedo"]
	road_mat.roughness_texture = asphalt["roughness"]
	road_mat.metallic = 0.16
	road_mat.clearcoat_enabled = true
	road_mat.clearcoat = 0.35
	road_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var road_mesh := _create_ribbon_mesh(TRACK_WIDTH, 0.02, 0.0, 0.12)
	var road_mi := MeshInstance3D.new()
	road_mi.mesh = road_mesh
	road_mi.material_override = road_mat
	_track_root.add_child(road_mi)

	# 2. Racing Rumble Curbs (Theme-colored FIA strips on outer edges)
	var curb_mat := StandardMaterial3D.new()
	curb_mat.albedo_texture = TextureFactory.create_curb_texture(
		_theme.get("curb_a", Color(0.86, 0.12, 0.22)),
		_theme.get("curb_b", Color(0.92, 0.94, 0.96))
	)
	curb_mat.roughness = 0.65
	curb_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var curb_w := 0.85
	var curb_offset := TRACK_WIDTH * 0.5 + curb_w * 0.42
	_add_ribbon_child(_track_root, curb_w, 0.026, curb_offset, curb_mat, 0.35)
	_add_ribbon_child(_track_root, curb_w, 0.026, -curb_offset, curb_mat, 0.35)

	# 3. Crisp Painted White Edge Lines + Subtle Cyan Shoulder Strip
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.85, 0.88, 0.92)
	line_mat.roughness = 0.55
	line_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var edge_w := 0.22
	var edge_offset := TRACK_WIDTH * 0.5 - 0.35
	_add_ribbon_child(_track_root, edge_w, 0.028, edge_offset, line_mat, 0.2)
	_add_ribbon_child(_track_root, edge_w, 0.028, -edge_offset, line_mat, 0.2)

	# 4. Center Dashed Lane Line
	var dash_mat := StandardMaterial3D.new()
	dash_mat.albedo_color = Color(0.92, 0.78, 0.25)
	dash_mat.roughness = 0.5
	for i in range(0, TRACK_SAMPLE_COUNT, 3):
		var p := track_points[i]
		var tang := track_tangents[i]
		var dash := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.24, 0.015, 2.6)
		dash.mesh = bm
		dash.material_override = dash_mat
		dash.position = p + Vector3(0.0, 0.024, 0.0)
		dash.look_at_from_position(dash.position, dash.position + tang, Vector3.UP)
		_track_root.add_child(dash)


func _create_ribbon_mesh(width: float, y_offset: float, lateral_offset: float = 0.0, uv_v_scale: float = 0.15) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var n := track_points.size()
	var half_w := width * 0.5
	var dist_acc := 0.0
	for i in range(n):
		var next_i := (i + 1) % n
		var p0 := track_points[i]
		var p1 := track_points[next_i]
		var t0 := track_tangents[i]
		var t1 := track_tangents[next_i]
		var seg_len := p0.distance_to(p1)
		var v0 := dist_acc * uv_v_scale
		var v1 := (dist_acc + seg_len) * uv_v_scale
		dist_acc += seg_len

		var left0 := Vector3.UP.cross(t0).normalized()
		var left1 := Vector3.UP.cross(t1).normalized()

		var offset_vec0 := left0 * lateral_offset
		var offset_vec1 := left1 * lateral_offset

		var l0 := p0 + offset_vec0 + left0 * half_w + Vector3(0.0, y_offset, 0.0)
		var r0 := p0 + offset_vec0 - left0 * half_w + Vector3(0.0, y_offset, 0.0)
		var l1 := p1 + offset_vec1 + left1 * half_w + Vector3(0.0, y_offset, 0.0)
		var r1 := p1 + offset_vec1 - left1 * half_w + Vector3(0.0, y_offset, 0.0)

		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, v0))
		st.add_vertex(l0)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(1.0, v0))
		st.add_vertex(r0)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, v1))
		st.add_vertex(l1)

		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(1.0, v0))
		st.add_vertex(r0)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(1.0, v1))
		st.add_vertex(r1)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, v1))
		st.add_vertex(l1)

	return st.commit()


func _add_ribbon_child(parent: Node3D, width: float, y_offset: float, lateral_offset: float, mat: Material, uv_v_scale: float = 0.15) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _create_ribbon_mesh(width, y_offset, lateral_offset, uv_v_scale)
	mi.material_override = mat
	parent.add_child(mi)


func _build_track_barriers(free_roam: bool) -> void:
	var barrier_body := StaticBody3D.new()
	barrier_body.name = "TrackBarriers"
	barrier_body.collision_layer = 1
	barrier_body.collision_mask = 1
	_track_root.add_child(barrier_body)

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.16, 0.18, 0.22)
	wall_mat.metallic = 0.25
	wall_mat.roughness = 0.72

	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.42, 0.45, 0.52)
	steel_mat.metallic = 0.85
	steel_mat.roughness = 0.28

	var reflector_mat := _make_emissive_mat(Color(1.0, 0.65, 0.15), 1.4)
	var lamp_head_mat := _make_emissive_mat(Color(0.95, 0.96, 1.0), 2.4)
	var arch_mat := _make_emissive_mat(Color(0.25, 0.75, 1.0), 1.6)

	var n := track_points.size()
	var wall_offset := TRACK_WIDTH * 0.5 + 1.15
	var step := 2  # Every 2 samples (~11m segments)

	for i in range(0, n, step):
		# In Free Roam mode, leave open city exits around key junctions!
		if free_roam and ((i >= 30 and i <= 38) or (i >= 110 and i <= 118) or (i >= 180 and i <= 188)):
			continue

		var next_i := (i + step) % n
		var p0 := track_points[i]
		var p1 := track_points[next_i]
		var seg_dir := (p1 - p0)
		seg_dir.y = 0.0
		var seg_len := seg_dir.length()
		if seg_len < 0.2:
			continue
		var tang := seg_dir.normalized()
		var left := Vector3.UP.cross(tang).normalized()
		var mid := (p0 + p1) * 0.5

		for side: float in [-1.0, 1.0]:
			var w_pos: Vector3 = mid + left * (side * wall_offset)
			var col := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(0.85, 1.4, seg_len + 0.6)
			col.shape = box
			col.position = w_pos + Vector3(0.0, 0.7, 0.0)
			col.look_at_from_position(col.position, col.position + tang, Vector3.UP)
			barrier_body.add_child(col)

			# Concrete lower jersey barrier
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.58, 0.85, seg_len + 0.4)
			mi.mesh = bm
			mi.material_override = wall_mat
			mi.position = w_pos + Vector3(0.0, 0.42, 0.0)
			mi.look_at_from_position(mi.position, mi.position + tang, Vector3.UP)
			_track_root.add_child(mi)

			# Brushed steel upper guardrail
			var rail := MeshInstance3D.new()
			var rm := BoxMesh.new()
			rm.size = Vector3(0.16, 0.22, seg_len + 0.42)
			rail.mesh = rm
			rail.material_override = steel_mat
			rail.position = w_pos + Vector3(0.0, 1.0, 0.0)
			rail.look_at_from_position(rail.position, rail.position + tang, Vector3.UP)
			_track_root.add_child(rail)

			# Small amber reflector stud every other segment
			if i % 4 == 0:
				var stud := MeshInstance3D.new()
				var sm := BoxMesh.new()
				sm.size = Vector3(0.06, 0.08, 0.45)
				stud.mesh = sm
				stud.material_override = reflector_mat
				stud.position = w_pos - left * (side * 0.12) + Vector3(0.0, 1.0, 0.0)
				stud.look_at_from_position(stud.position, stud.position + tang, Vector3.UP)
				_track_root.add_child(stud)

		# Streetlights lining the circuit every 10 samples
		if i % 10 == 0:
			var lamp_side := 1.0 if ((i / 10) % 2 == 0) else -1.0
			var l_base := p0 + left * (lamp_side * (TRACK_WIDTH * 0.5 + 1.85))
			var pole := MeshInstance3D.new()
			var pm := CylinderMesh.new()
			pm.top_radius = 0.09
			pm.bottom_radius = 0.14
			pm.height = 7.2
			pole.mesh = pm
			pole.material_override = steel_mat
			pole.position = l_base + Vector3(0.0, 3.6, 0.0)
			_track_root.add_child(pole)

			var arm := MeshInstance3D.new()
			var am := BoxMesh.new()
			am.size = Vector3(2.8, 0.12, 0.14)
			arm.mesh = am
			arm.material_override = steel_mat
			arm.position = l_base - left * (lamp_side * 1.3) + Vector3(0.0, 7.1, 0.0)
			arm.look_at_from_position(arm.position, arm.position + tang, Vector3.UP)
			_track_root.add_child(arm)

			var head := MeshInstance3D.new()
			var hm := BoxMesh.new()
			hm.size = Vector3(0.95, 0.10, 0.36)
			head.mesh = hm
			head.material_override = lamp_head_mat
			head.position = l_base - left * (lamp_side * 2.5) + Vector3(0.0, 7.02, 0.0)
			head.look_at_from_position(head.position, head.position + tang, Vector3.UP)
			_track_root.add_child(head)

			if i % 20 == 0:
				var omni := OmniLight3D.new()
				omni.position = head.position - Vector3(0.0, 0.4, 0.0)
				omni.light_color = Color(0.85, 0.92, 1.0)
				omni.light_energy = 5.5
				omni.omni_range = 32.0
				omni.omni_attenuation = 1.4
				_track_root.add_child(omni)

		# Scenic steel-truss overhead gantry arches every 24 samples
		if i % 24 == 0 and i > 4:
			var arch := Node3D.new()
			arch.position = p0
			arch.look_at_from_position(p0, p0 + track_tangents[i], Vector3.UP)
			_track_root.add_child(arch)

			for side: float in [-1.0, 1.0]:
				var post := MeshInstance3D.new()
				var p_m := BoxMesh.new()
				p_m.size = Vector3(0.65, 8.2, 0.65)
				post.mesh = p_m
				post.material_override = steel_mat
				post.position = Vector3(side * (TRACK_WIDTH * 0.5 + 1.65), 4.1, 0.0)
				arch.add_child(post)

			var truss := MeshInstance3D.new()
			var trm := BoxMesh.new()
			trm.size = Vector3(TRACK_WIDTH + 4.0, 0.85, 0.75)
			truss.mesh = trm
			truss.material_override = wall_mat
			truss.position = Vector3(0.0, 8.2, 0.0)
			arch.add_child(truss)

			var top_bar := MeshInstance3D.new()
			var tm := BoxMesh.new()
			tm.size = Vector3(TRACK_WIDTH + 3.2, 0.16, 0.80)
			top_bar.mesh = tm
			top_bar.material_override = arch_mat
			top_bar.position = Vector3(0.0, 7.85, 0.0)
			arch.add_child(top_bar)


func _build_start_finish_gantry() -> void:
	var start_pos := track_points[0]
	var start_tang := track_tangents[0]

	var gantry := Node3D.new()
	gantry.name = "StartFinishGantry"
	gantry.position = start_pos
	gantry.look_at_from_position(start_pos, start_pos + start_tang, Vector3.UP)
	_track_root.add_child(gantry)

	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.12, 0.15, 0.24)
	frame_mat.metallic = 0.75
	frame_mat.roughness = 0.3

	var neon_pink := _make_emissive_mat(Color(1.0, 0.15, 0.72), 3.2)
	var neon_cyan := _make_emissive_mat(Color(0.0, 0.95, 1.0), 3.2)
	var white_glow := _make_emissive_mat(Color(0.95, 0.98, 1.0), 1.4)

	# Checkered finish strip on road
	var cols := 12
	var cell_w := TRACK_WIDTH / float(cols)
	for row in range(2):
		for c in range(cols):
			if (row + c) % 2 == 0:
				var sq := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(cell_w, 0.025, 1.1)
				sq.mesh = bm
				sq.material_override = white_glow
				sq.position = Vector3(-TRACK_WIDTH * 0.5 + cell_w * (c + 0.5), 0.03, (row - 0.5) * 1.15)
				gantry.add_child(sq)

	# Twin tower pillars & overhead bridge
	for side in [-1.0, 1.0]:
		var tower := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(1.1, 9.2, 1.4)
		tower.mesh = tm
		tower.material_override = frame_mat
		tower.position = Vector3(side * (TRACK_WIDTH * 0.5 + 1.6), 4.6, 0.0)
		gantry.add_child(tower)

		var strip := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.25, 8.6, 1.45)
		strip.mesh = sm
		strip.material_override = neon_cyan if side > 0 else neon_pink
		strip.position = Vector3(side * (TRACK_WIDTH * 0.5 + 1.05), 4.6, 0.0)
		gantry.add_child(strip)

	var header := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(TRACK_WIDTH + 4.4, 1.7, 1.3)
	header.mesh = hm
	header.material_override = frame_mat
	header.position = Vector3(0.0, 8.6, 0.0)
	gantry.add_child(header)

	var banner := MeshInstance3D.new()
	var bnm := BoxMesh.new()
	bnm.size = Vector3(TRACK_WIDTH + 2.2, 0.45, 1.4)
	banner.mesh = bnm
	banner.material_override = neon_pink
	banner.position = Vector3(0.0, 8.6, 0.0)
	gantry.add_child(banner)

	# Staggered white F1 Starting Grid boxes behind finish line
	for slot_i in range(6):
		var sp := get_spawn_transform(slot_i)
		var box_root := Node3D.new()
		box_root.transform = sp
		box_root.position.y = 0.03
		_track_root.add_child(box_root)

		var front_bar := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = Vector3(2.4, 0.02, 0.18)
		front_bar.mesh = fm
		front_bar.material_override = white_glow
		front_bar.position = Vector3(0.0, 0.0, 1.7)
		box_root.add_child(front_bar)

		for sx: float in [-1.15, 1.15]:
			var side_bar := MeshInstance3D.new()
			var sbm := BoxMesh.new()
			sbm.size = Vector3(0.16, 0.02, 1.6)
			side_bar.mesh = sbm
			side_bar.material_override = white_glow
			side_bar.position = Vector3(sx, 0.0, 0.95)
			box_root.add_child(side_bar)


func _build_checkpoints() -> void:
	_checkpoint_root = Node3D.new()
	_checkpoint_root.name = "CheckpointRoot"
	add_child(_checkpoint_root)

	for idx in range(CHECKPOINT_COUNT):
		var sample_idx := int((float(idx) / float(CHECKPOINT_COUNT)) * TRACK_SAMPLE_COUNT) % TRACK_SAMPLE_COUNT
		var pos := track_points[sample_idx]
		var tang := track_tangents[sample_idx]

		var cp := RaceCheckpoint.new()
		cp.name = "Checkpoint_%02d" % idx
		cp.setup(idx, TRACK_WIDTH, idx == 0)
		cp.position = pos
		cp.look_at_from_position(pos, pos + tang, Vector3.UP)
		_checkpoint_root.add_child(cp)
		checkpoints.append(cp)


func _build_boost_pads() -> void:
	_boost_pads_root = Node3D.new()
	_boost_pads_root.name = "BoostPadsRoot"
	add_child(_boost_pads_root)

	var pad_indices: Array[int] = [14, 64, 128, 198]
	var pad_mat := _make_emissive_mat(Color(0.1, 1.0, 0.85), 3.4)

	for s_idx: int in pad_indices:
		var idx: int = s_idx % TRACK_SAMPLE_COUNT
		var p := track_points[idx]
		var tang := track_tangents[idx]

		var area := Area3D.new()
		area.collision_layer = 0
		area.collision_mask = 1
		area.position = p
		area.look_at_from_position(p, p + tang, Vector3.UP)

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(4.2, 1.8, 6.5)
		col.shape = box
		col.position = Vector3(0.0, 0.8, 0.0)
		area.add_child(col)

		for row in range(3):
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(3.4, 0.04, 0.9)
			bar.mesh = bm
			bar.material_override = pad_mat
			bar.position = Vector3(0.0, 0.045, (row - 1) * 1.8)
			area.add_child(bar)

		area.body_entered.connect(func(body: Node3D) -> void:
			if body is RoboCar:
				(body as RoboCar).trigger_pad_boost(1.55)
		)
		_boost_pads_root.add_child(area)


func _build_city_grid_and_skyscrapers(free_roam: bool = false) -> void:
	_city_root = Node3D.new()
	_city_root.name = "CityRoot"
	add_child(_city_root)

	# Surrounding open-world futuristic avenue grid with wet asphalt
	var ave_tex := TextureFactory.create_asphalt_textures()
	var avenue_mat := StandardMaterial3D.new()
	avenue_mat.albedo_texture = ave_tex["albedo"]
	avenue_mat.roughness_texture = ave_tex["roughness"]
	avenue_mat.uv1_scale = Vector3(2.0, 60.0, 1.0)
	avenue_mat.metallic = 0.16

	var grid_line_mat := StandardMaterial3D.new()
	grid_line_mat.albedo_color = Color(0.88, 0.78, 0.28)
	grid_line_mat.roughness = 0.55

	for x_road in [-180.0, -90.0, 90.0, 180.0, 320.0]:
		var road := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(14.0, 0.015, 760.0)
		road.mesh = bm
		road.material_override = avenue_mat
		road.position = Vector3(x_road, 0.005, 0.0)
		_city_root.add_child(road)

		var stripe := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.22, 0.018, 760.0)
		stripe.mesh = sm
		stripe.material_override = grid_line_mat
		stripe.position = Vector3(x_road, 0.008, 0.0)
		_city_root.add_child(stripe)

	for z_road in [-280.0, -140.0, 0.0, 140.0, 280.0]:
		var road := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(760.0, 0.015, 14.0)
		road.mesh = bm
		road.material_override = avenue_mat
		road.position = Vector3(70.0, 0.004, z_road)
		_city_root.add_child(road)

	# Futuristic Illuminated Skyscrapers (lit glass window facades + architectural tiers)
	var bldg_body := StaticBody3D.new()
	bldg_body.name = "CityBuildingsCollider"
	bldg_body.collision_layer = 1
	bldg_body.collision_mask = 1
	_city_root.add_child(bldg_body)

	var dark_tower_mat := StandardMaterial3D.new()
	dark_tower_mat.albedo_color = _theme.get("tower_base", Color(0.08, 0.10, 0.14))
	dark_tower_mat.metallic = 0.45
	dark_tower_mat.roughness = 0.38

	var is_night := bool(_theme.get("streetlights", true))
	var facade_accents: Array = _theme.get("accents", [
		Color(0.25, 0.88, 1.0),
		Color(1.0, 0.45, 0.85),
		Color(0.45, 0.72, 1.0),
		Color(0.35, 1.0, 0.72),
	])
	var facade_mats: Array[StandardMaterial3D] = []
	for f_i in range(facade_accents.size()):
		var btex := TextureFactory.create_building_textures(2000 + f_i * 71, facade_accents[f_i])
		var fmat := StandardMaterial3D.new()
		fmat.albedo_color = Color.WHITE if is_night else _theme.get("tower_base", Color(0.5, 0.5, 0.5)).lightened(0.35)
		fmat.albedo_texture = btex["albedo"]
		fmat.emission_enabled = true
		fmat.emission_texture = btex["emission"]
		fmat.emission_energy_multiplier = 1.25 if is_night else 0.55
		fmat.metallic = 0.50
		fmat.roughness = 0.25
		fmat.uv1_scale = Vector3(2.0, 3.0, 1.0)
		facade_mats.append(fmat)

	var neon_palettes: Array[StandardMaterial3D] = []
	for acc_c: Color in facade_accents:
		neon_palettes.append(_make_emissive_mat(acc_c, 1.4 if is_night else 1.1))

	var rng := RandomNumberGenerator.new()
	rng.seed = 2077

	for gx in range(-6, 9):
		for gz in range(-6, 7):
			var cx := float(gx) * 58.0 + rng.randf_range(-10.0, 10.0)
			var cz := float(gz) * 58.0 + rng.randf_range(-10.0, 10.0)

			if _min_dist_to_track(Vector3(cx, 0.0, cz)) < 26.0:
				continue
			if _near_avenue(cx, [-180.0, -90.0, 90.0, 180.0, 320.0], 17.0):
				continue
			if _near_avenue(cz, [-280.0, -140.0, 0.0, 140.0, 280.0], 17.0):
				continue

			var w := rng.randf_range(16.0, 27.0)
			var d := rng.randf_range(16.0, 27.0)
			var h := rng.randf_range(34.0, 124.0)
			var f_idx := rng.randi() % facade_mats.size()
			var fmat: StandardMaterial3D = facade_mats[f_idx]
			var neon_mat: StandardMaterial3D = neon_palettes[f_idx]

			# Ground-level concrete/glass podium
			var podium_h := 8.0
			var podium := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(w + 2.4, podium_h, d + 2.4)
			podium.mesh = pm
			podium.material_override = dark_tower_mat
			podium.position = Vector3(cx, podium_h * 0.5, cz)
			_city_root.add_child(podium)

			# Main lit glass skyscraper shaft
			var tower := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(w, h, d)
			tower.mesh = bm
			tower.material_override = fmat
			tower.position = Vector3(cx, h * 0.5, cz)
			_city_root.add_child(tower)

			# Tower collision
			var col := CollisionShape3D.new()
			var cbox := BoxShape3D.new()
			cbox.size = Vector3(w + 2.4, h, d + 2.4)
			col.shape = cbox
			col.position = Vector3(cx, h * 0.5, cz)
			bldg_body.add_child(col)

			# Upper architectural setback tier on taller towers
			if h > 62.0:
				var top_h := h * 0.24
				var top_tier := MeshInstance3D.new()
				var tm := BoxMesh.new()
				tm.size = Vector3(w * 0.72, top_h, d * 0.72)
				top_tier.mesh = tm
				top_tier.material_override = fmat
				top_tier.position = Vector3(cx, h + top_h * 0.5, cz)
				_city_root.add_child(top_tier)

			# Crisp slim rooftop accent trim
			var crown := MeshInstance3D.new()
			var cm := BoxMesh.new()
			cm.size = Vector3(w + 0.35, 0.45, d + 0.35)
			crown.mesh = cm
			crown.material_override = neon_mat
			crown.position = Vector3(cx, h - 0.5, cz)
			_city_root.add_child(crown)

			if rng.randf() > 0.45:
				var spire := MeshInstance3D.new()
				var spm := CylinderMesh.new()
				spm.top_radius = 0.08
				spm.bottom_radius = 0.38
				spm.height = 16.0
				spire.mesh = spm
				spire.material_override = dark_tower_mat
				spire.position = Vector3(cx, h + (h * 0.24 if h > 62.0 else 0.0) + 8.0, cz)
				_city_root.add_child(spire)

	# Elevated Skybridges for iconic sci-fi city skyline depth
	for bridge_z in [-115.0, 65.0, 175.0]:
		var bridge := MeshInstance3D.new()
		var brm := BoxMesh.new()
		brm.size = Vector3(360.0, 1.8, 6.5)
		bridge.mesh = brm
		bridge.material_override = dark_tower_mat
		bridge.position = Vector3(110.0, 34.0, bridge_z)
		_city_root.add_child(bridge)

		var under_glow := MeshInstance3D.new()
		var ugm := BoxMesh.new()
		ugm.size = Vector3(360.0, 0.35, 1.8)
		under_glow.mesh = ugm
		under_glow.material_override = neon_palettes[0]
		under_glow.position = Vector3(110.0, 33.0, bridge_z)
		_city_root.add_child(under_glow)

	# City Boulevard Stunt Ramps
	var ramp_positions: Array[Vector3] = [
		Vector3(-90.0, 0.0, -70.0),
		Vector3(-180.0, 0.0, 70.0),
		Vector3(320.0, 0.0, 10.0),
	]
	var ramp_mat := _make_emissive_mat(Color(0.2, 1.0, 0.58), 1.8)
	for rpos: Vector3 in ramp_positions:
		var ramp_body := StaticBody3D.new()
		ramp_body.position = rpos + Vector3(0.0, 0.45, 0.0)
		ramp_body.rotation_degrees.x = -12.0
		var rcol := CollisionShape3D.new()
		var rbox := BoxShape3D.new()
		rbox.size = Vector3(7.5, 0.4, 11.0)
		rcol.shape = rbox
		ramp_body.add_child(rcol)

		var rmesh := MeshInstance3D.new()
		var rbm := BoxMesh.new()
		rbm.size = Vector3(7.5, 0.4, 11.0)
		rmesh.mesh = rbm
		rmesh.material_override = dark_tower_mat
		ramp_body.add_child(rmesh)

		var rstrip := MeshInstance3D.new()
		var rsm := BoxMesh.new()
		rsm.size = Vector3(7.6, 0.08, 1.2)
		rstrip.mesh = rsm
		rstrip.material_override = ramp_mat
		rstrip.position = Vector3(0.0, 0.22, 4.6)
		ramp_body.add_child(rstrip)
		_city_root.add_child(ramp_body)

	# Open-World Free Roam exit gate beacons
	if free_roam:
		var gate_mat := _make_emissive_mat(Color(0.2, 1.0, 0.55), 3.2)
		for g_idx: int in [34, 114, 184]:
			var gp := track_points[g_idx % TRACK_SAMPLE_COUNT]
			var gt := track_tangents[g_idx % TRACK_SAMPLE_COUNT]
			var g_left := Vector3.UP.cross(gt).normalized()
			for side: float in [-1.0, 1.0]:
				var marker := MeshInstance3D.new()
				var mm := CylinderMesh.new()
				mm.top_radius = 0.35
				mm.bottom_radius = 0.55
				mm.height = 8.5
				marker.mesh = mm
				marker.material_override = gate_mat
				marker.position = gp + g_left * (side * (TRACK_WIDTH * 0.5 + 1.8)) + Vector3(0.0, 4.25, 0.0)
				_city_root.add_child(marker)


func _min_dist_to_track(pos: Vector3) -> float:
	var best := 99999.0
	for p in track_points:
		var d := pos.distance_to(p)
		if d < best:
			best = d
	return best


func _near_avenue(coord: float, avenues: Array, min_clear: float) -> bool:
	for a in avenues:
		if absf(coord - float(a)) < min_clear:
			return true
	return false


func get_spawn_transform(grid_slot: int) -> Transform3D:
	# Place grid behind the finish line (moving backward along track_points)
	var row := grid_slot / 2
	var col := grid_slot % 2
	var back_dist := 12.0 + float(row) * 8.5
	var sample_d := fmod(track_length - back_dist + track_length, track_length)
	var p := track_curve.sample_baked(sample_d, true)
	var p_fwd := track_curve.sample_baked(fmod(sample_d + 2.0, track_length), true)
	var tang := (p_fwd - p)
	tang.y = 0.0
	tang = tang.normalized()
	var left := Vector3.UP.cross(tang).normalized()
	var lat := (3.2 if col == 0 else -3.2)

	var origin := p + left * lat + Vector3(0.0, 0.35, 0.0)
	var basis := Basis.looking_at(-tang, Vector3.UP)  # looking_at aligns -Z with target, so -tang puts +Z forward!
	return Transform3D(basis, origin)


func get_closest_forward_transform(world_pos: Vector3) -> Transform3D:
	var off := track_curve.get_closest_offset(world_pos)
	var p := track_curve.sample_baked(off, true)
	var p_fwd := track_curve.sample_baked(fmod(off + 2.0, track_length), true)
	var tang := p_fwd - p
	tang.y = 0.0
	if tang.length_squared() < 0.0001:
		tang = Vector3.FORWARD
	else:
		tang = tang.normalized()
	var basis := Basis.looking_at(-tang, Vector3.UP)
	return Transform3D(basis, p + Vector3(0.0, 0.38, 0.0))


func get_closest_track_distance(world_pos: Vector3) -> float:
	return track_curve.get_closest_offset(world_pos)


func get_track_lateral_distance(world_pos: Vector3) -> float:
	var off := track_curve.get_closest_offset(world_pos)
	var center := track_curve.sample_baked(off, true)
	return Vector2(world_pos.x - center.x, world_pos.z - center.z).length()


func _make_emissive_mat(col: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = energy
	return mat
