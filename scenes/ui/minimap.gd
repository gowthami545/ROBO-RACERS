extends Control
class_name RaceMinimap
## Live 2D vector minimap displaying the track circuit, start line, player arrow, and AI dots.

var _track_pts_2d: PackedVector2Array = PackedVector2Array()
var _bounds_min: Vector2 = Vector2.ZERO
var _bounds_max: Vector2 = Vector2.ONE
var _racers: Array[RoboCar] = []
var _start_pt_2d: Vector2 = Vector2.ZERO


func setup_track(world_points: PackedVector3Array, racers: Array[RoboCar]) -> void:
	_racers = racers
	_track_pts_2d.clear()
	if world_points.is_empty():
		return

	var min_p := Vector2(INF, INF)
	var max_p := Vector2(-INF, -INF)
	for p in world_points:
		var v := Vector2(p.x, p.z)
		min_p.x = minf(min_p.x, v.x)
		min_p.y = minf(min_p.y, v.y)
		max_p.x = maxf(max_p.x, v.x)
		max_p.y = maxf(max_p.y, v.y)

	_bounds_min = min_p
	_bounds_max = max_p

	for p in world_points:
		_track_pts_2d.append(_world_to_map(p))
	_start_pt_2d = _track_pts_2d[0]
	queue_redraw()


func _process(_delta: float) -> void:
	if not _track_pts_2d.is_empty():
		queue_redraw()


func _world_to_map(world_pos: Vector3) -> Vector2:
	var pad := 16.0
	var avail := size - Vector2(pad * 2.0, pad * 2.0)
	var span := _bounds_max - _bounds_min
	var max_span := maxf(span.x, span.y)
	if max_span < 1.0:
		return size * 0.5
	var scale_f := minf(avail.x, avail.y) / max_span
	var centered_offset := (avail - span * scale_f) * 0.5
	var rel := Vector2(world_pos.x, world_pos.z) - _bounds_min
	return Vector2(pad, pad) + centered_offset + rel * scale_f


func _draw() -> void:
	# Translucent radar backing
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.06, 0.14, 0.72), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.85, 1.0, 0.55), false, 2.0)

	if _track_pts_2d.size() < 3:
		return

	# Closed loop polyline
	var loop := PackedVector2Array(_track_pts_2d)
	loop.append(_track_pts_2d[0])
	draw_polyline(loop, Color(0.18, 0.28, 0.45, 0.9), 7.0, true)
	draw_polyline(loop, Color(0.0, 0.85, 1.0, 0.85), 2.5, true)

	# Start/Finish marker
	draw_circle(_start_pt_2d, 5.0, Color(1.0, 0.2, 0.75))

	# Draw AI dots first, then player directional arrow on top
	for car in _racers:
		if not is_instance_valid(car) or car.is_player:
			continue
		var mp := _world_to_map(car.global_position)
		var col: Color = car.spec.get("accent_color", Color(1.0, 0.55, 0.1))
		draw_circle(mp, 4.5, col)

	for car in _racers:
		if not is_instance_valid(car) or not car.is_player:
			continue
		var mp := _world_to_map(car.global_position)
		var fwd := car.global_transform.basis.z
		var dir2 := Vector2(fwd.x, fwd.z).normalized()
		var perp := Vector2(-dir2.y, dir2.x)
		var tri := PackedVector2Array([
			mp + dir2 * 8.5,
			mp - dir2 * 5.5 + perp * 5.5,
			mp - dir2 * 5.5 - perp * 5.5,
		])
		draw_colored_polygon(tri, Color(0.2, 1.0, 0.55))
