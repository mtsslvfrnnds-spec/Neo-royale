class_name TacticalCompass
extends Control
## Bússola Tática Superior estilo PUBG Mobile / Farlight 84 — leve em 2D.
## Mostra N/NE/L/SE/S/SO/O/NO, graus (0-355), azimute central, seta da Próxima Zona Segura e Waypoint ciano.

const CARDINALS: Dictionary = {
	0: "N",
	45: "NE",
	90: "L",
	135: "SE",
	180: "S",
	225: "SO",
	270: "O",
	315: "NO",
}

var heading_deg: float = 0.0
var player_pos_2d: Vector2 = Vector2.ZERO
var safe_zone_center: Vector2 = Vector2.ZERO
var has_waypoint: bool = false
var waypoint_world: Vector2 = Vector2.ZERO

var _last_drawn_heading: float = -999.0
var _accum: float = 0.0
var _font: Font = null


func _ready() -> void:
	name = "TacticalCompass"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	anchor_left = 0.34
	anchor_right = 0.65
	anchor_top = 0.012
	anchor_bottom = 0.088
	offset_left = 0
	offset_right = 0
	offset_top = 0
	offset_bottom = 0


func update_compass(yaw_rad: float, p_pos: Vector2, next_zone: Vector2, wp_active: bool, wp_pos: Vector2) -> void:
	# Godot forward is -Z; convert yaw so -Z = 0 deg (N), +X = 90 deg (L), +Z = 180 deg (S), -X = 270 deg (O)
	var deg := fposmod(-rad_to_deg(yaw_rad), 360.0)
	heading_deg = deg
	player_pos_2d = p_pos
	safe_zone_center = next_zone
	has_waypoint = wp_active
	waypoint_world = wp_pos


func _process(delta: float) -> void:
	_accum += delta
	if _accum < 0.033: # 30 Hz cap for zero FPS overhead
		return
	_accum = 0.0
	if absf(heading_deg - _last_drawn_heading) > 0.15 or has_waypoint:
		_last_drawn_heading = heading_deg
		queue_redraw()


func _bearing_to_world(target: Vector2) -> float:
	var d := target - player_pos_2d
	if d.length_squared() < 1.0:
		return heading_deg
	# +X = 90 (East/L), -Y (which is -Z in world) = 0 (North/N)
	return fposmod(rad_to_deg(atan2(d.x, -d.y)), 360.0)


func _angle_diff(target_deg: float, current_deg: float) -> float:
	var diff := fposmod(target_deg - current_deg + 540.0, 360.0) - 180.0
	return diff


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 100.0 or h < 24.0:
		return
	var bar_w := maxf(240.0, w - 8.0)
	var x0 := (w - bar_w) * 0.5
	var y0 := 4.0
	var bar_h := 32.0
	var cx := x0 + bar_w * 0.5

	# Background pill
	draw_rect(Rect2(x0, y0, bar_w, bar_h), Color(0.05, 0.09, 0.16, 0.68), true)
	draw_rect(Rect2(x0, y0, bar_w, bar_h), Color(0.22, 0.74, 0.97, 0.42), false, 1.2)

	# Visible span: +/- 75 degrees
	var half_span := 75.0
	var px_per_deg := (bar_w * 0.5 - 12.0) / half_span

	# Draw ticks every 15 degrees
	var start_deg := int(floor((heading_deg - half_span) / 15.0)) * 15
	for step in range(13):
		var raw_deg := start_deg + step * 15
		var norm_deg := int(posmod(raw_deg, 360))
		var diff := _angle_diff(float(norm_deg), heading_deg)
		if absf(diff) > half_span:
			continue
		var tx := cx + diff * px_per_deg
		var alpha := clampf(1.0 - absf(diff) / (half_span * 1.05), 0.15, 1.0)
		var is_cardinal := CARDINALS.has(norm_deg)
		var tick_h := 8.0 if is_cardinal else 5.0
		var tick_col := Color(0.95, 0.98, 1.0, alpha) if is_cardinal else Color(0.58, 0.72, 0.85, alpha * 0.8)
		draw_line(Vector2(tx, y0 + bar_h - tick_h), Vector2(tx, y0 + bar_h - 1.0), tick_col, 1.5 if is_cardinal else 1.0)

		if _font != null:
			var label := str(CARDINALS[norm_deg]) if is_cardinal else str(norm_deg)
			var fsize := 13 if is_cardinal else 10
			var lcol := Color(0.22, 0.85, 1.0, alpha) if norm_deg == 0 else (Color(0.98, 0.99, 1.0, alpha) if is_cardinal else Color(0.75, 0.84, 0.92, alpha * 0.85))
			var tw := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
			draw_string(_font, Vector2(tx - tw * 0.5, y0 + 18.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, lcol)

	# Next Safe Zone directional arrow (green/white)
	var sz_bearing := _bearing_to_world(safe_zone_center)
	var sz_diff := clampf(_angle_diff(sz_bearing, heading_deg), -half_span, half_span)
	var sz_x := cx + sz_diff * px_per_deg
	var sz_pts := PackedVector2Array([
		Vector2(sz_x, y0 + 2.0),
		Vector2(sz_x - 5.0, y0 + 9.0),
		Vector2(sz_x + 5.0, y0 + 9.0),
	])
	draw_colored_polygon(sz_pts, Color(0.25, 0.95, 0.62, 0.95))

	# Player Waypoint marker (bright cyan diamond)
	if has_waypoint:
		var wp_bearing := _bearing_to_world(waypoint_world)
		var wp_diff := clampf(_angle_diff(wp_bearing, heading_deg), -half_span, half_span)
		var wp_x := cx + wp_diff * px_per_deg
		var wp_y := y0 + bar_h * 0.5
		var wp_pts := PackedVector2Array([
			Vector2(wp_x, wp_y - 6.0),
			Vector2(wp_x + 5.5, wp_y),
			Vector2(wp_x, wp_y + 6.0),
			Vector2(wp_x - 5.5, wp_y),
		])
		draw_colored_polygon(wp_pts, Color(0.15, 0.88, 1.0, 1.0))

	# Center azimuth indicator pill
	var pill_w := 56.0
	var pill_h := 16.0
	var pill_y := y0 + bar_h - 3.0
	draw_rect(Rect2(cx - pill_w * 0.5, pill_y, pill_w, pill_h), Color(0.06, 0.14, 0.24, 0.95), true)
	draw_rect(Rect2(cx - pill_w * 0.5, pill_y, pill_w, pill_h), Color(0.22, 0.85, 1.0, 0.92), false, 1.3)
	if _font != null:
		var deg_int := int(round(heading_deg)) % 360
		var az_txt := "%03d°" % deg_int
		var tw := _font.get_string_size(az_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_string(_font, Vector2(cx - tw * 0.5, pill_y + 12.0), az_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.96, 0.99, 1.0, 1.0))
