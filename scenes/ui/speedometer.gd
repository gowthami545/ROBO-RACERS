extends Control
class_name SpeedometerWidget
## Procedural cyber arc speedometer, RPM bar, gear indicator, and plasma boost gauge.

var speed_kmh: float = 0.0
var max_speed_kmh: float = 250.0
var rpm_ratio: float = 0.2
var current_gear: int = 1
var boost_energy: float = 100.0
var is_boosting: bool = false


func update_telemetry(spd: float, max_spd: float, rpm: float, gear: int, boost: float, boosting: bool) -> void:
	speed_kmh = spd
	max_speed_kmh = maxf(100.0, max_spd)
	rpm_ratio = clampf(rpm, 0.0, 1.0)
	current_gear = gear
	boost_energy = clampf(boost, 0.0, 100.0)
	is_boosting = boosting
	queue_redraw()


func _draw() -> void:
	var center := Vector2(size.x * 0.5, size.y * 0.56)
	var radius := minf(size.x, size.y) * 0.38

	# Backing circle
	draw_circle(center, radius + 14.0, Color(0.03, 0.06, 0.14, 0.78))
	draw_arc(center, radius + 14.0, 0.0, TAU, 48, Color(0.0, 0.85, 1.0, 0.35), 2.0, true)

	var start_ang := deg_to_rad(135.0)
	var sweep := deg_to_rad(270.0)

	# Speed track arc background
	draw_arc(center, radius, start_ang, start_ang + sweep, 40, Color(0.12, 0.18, 0.30, 0.9), 11.0, true)

	# Active speed arc
	var speed_frac := clampf(speed_kmh / max_speed_kmh, 0.0, 1.05)
	var speed_col := Color(0.0, 0.92, 1.0).lerp(Color(1.0, 0.2, 0.78), clampf((speed_frac - 0.5) * 2.0, 0.0, 1.0))
	if speed_frac > 0.01:
		draw_arc(center, radius, start_ang, start_ang + sweep * minf(speed_frac, 1.0), 40, speed_col, 11.0, true)

	# Inner RPM arc
	var rpm_r := radius - 16.0
	draw_arc(center, rpm_r, start_ang, start_ang + sweep, 32, Color(0.10, 0.14, 0.24, 0.85), 5.0, true)
	var rpm_col := Color(0.2, 1.0, 0.55) if rpm_ratio < 0.82 else Color(1.0, 0.35, 0.15)
	draw_arc(center, rpm_r, start_ang, start_ang + sweep * rpm_ratio, 32, rpm_col, 5.0, true)

	# Tick marks
	for i in range(9):
		var frac := float(i) / 8.0
		var ang := start_ang + sweep * frac
		var p1 := center + Vector2(cos(ang), sin(ang)) * (radius - 9.0)
		var p2 := center + Vector2(cos(ang), sin(ang)) * (radius + 6.0)
		draw_line(p1, p2, Color(0.7, 0.9, 1.0, 0.75), 2.0, true)

	# Digital Speed & Gear text
	var font := ThemeDB.fallback_font
	var spd_str := "%d" % int(round(speed_kmh))
	draw_string(font, center + Vector2(-36, 4), spd_str, HORIZONTAL_ALIGNMENT_CENTER, 72, 34, Color.WHITE)
	draw_string(font, center + Vector2(-28, 22), "KM/H", HORIZONTAL_ALIGNMENT_CENTER, 56, 12, Color(0.55, 0.85, 1.0))

	var gear_str := "R" if current_gear == 0 else ("G%d" % current_gear)
	var gear_col := Color(1.0, 0.35, 0.45) if current_gear == 0 else Color(0.2, 1.0, 0.6)
	draw_string(font, center + Vector2(-20, 44), gear_str, HORIZONTAL_ALIGNMENT_CENTER, 40, 16, gear_col)

	# Plasma Boost Bar along bottom
	var bar_w := size.x * 0.72
	var bar_h := 10.0
	var bar_pos := Vector2((size.x - bar_w) * 0.5, size.y - 16.0)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), Color(0.08, 0.12, 0.22, 0.9), true)
	var fill_w := bar_w * (boost_energy / 100.0)
	var boost_col := Color(1.0, 0.85, 0.15) if is_boosting else Color(0.0, 0.88, 1.0)
	draw_rect(Rect2(bar_pos, Vector2(fill_w, bar_h)), boost_col, true)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), Color(0.5, 0.9, 1.0, 0.6), false, 1.5)
