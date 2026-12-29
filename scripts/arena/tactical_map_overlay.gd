class_name TacticalMapOverlay
extends Control
## Mapa Tático Expansível da Ilha Verde (Tela Cheia) — estilo PUBG Mobile / COD Mobile.
## Exibe mapa oficial, 12 POIs nomeados, posição do jogador, Zona Segura + Próxima Zona, rota do Drop Ship e Waypoint interativo.

signal waypoint_changed(active: bool, world_pos: Vector2)
signal closed()

const MAP_TEX_PATHS: Array[String] = [
	"res://assets/ui/mapa_ilha_verde_tactical.webp",
	"res://references/mapa-ilha-verde-oficial.webp",
]

var arena_ref: Node = null
var waypoint_active: bool = false
var waypoint_world: Vector2 = Vector2.ZERO

var _map_canvas: Control = null
var _map_tex: Texture2D = null
var _info_lbl: Label = null
var _clear_wp_btn: Button = null


class MapDrawCanvas extends Control:
	var overlay_ref: TacticalMapOverlay = null
	var map_tex: Texture2D = null

	func _world_to_px(w: Vector2) -> Vector2:
		var sz := size
		var center_px := sz * 0.5
		var scale_x := (sz.x * 0.42) / 800.0
		var scale_y := (sz.y * 0.45) / 800.0
		return center_px + Vector2(w.x * scale_x, w.y * scale_y)

	func _px_to_world(p: Vector2) -> Vector2:
		var sz := size
		if sz.x < 10.0 or sz.y < 10.0:
			return Vector2.ZERO
		var center_px := sz * 0.5
		var scale_x := (sz.x * 0.42) / 800.0
		var scale_y := (sz.y * 0.45) / 800.0
		var rel := p - center_px
		return Vector2(clampf(rel.x / scale_x, -800.0, 800.0), clampf(rel.y / scale_y, -800.0, 800.0))

	func _gui_input(event: InputEvent) -> void:
		if overlay_ref == null:
			return
		var clicked := false
		var pos := Vector2.ZERO
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				clicked = true
				pos = mb.position
		elif event is InputEventScreenTouch:
			var st := event as InputEventScreenTouch
			if st.pressed:
				clicked = true
				pos = st.position
		if clicked:
			var wpos := _px_to_world(pos)
			overlay_ref.set_waypoint(true, wpos)
			accept_event()

	func _draw_world_circle(center_w: Vector2, radius_w: float, col: Color, width: float, dashed: bool = false) -> void:
		var segs := 72
		var pts := PackedVector2Array()
		for i in range(segs + 1):
			var a := TAU * float(i) / float(segs)
			var wx := center_w.x + cos(a) * radius_w
			var wy := center_w.y + sin(a) * radius_w
			pts.append(_world_to_px(Vector2(wx, wy)))
		if not dashed:
			draw_polyline(pts, col, width, true)
		else:
			for i in range(0, segs, 2):
				draw_line(pts[i], pts[i + 1], col, width, true)

	func _draw() -> void:
		var sz := size
		if sz.x < 20.0 or sz.y < 20.0:
			return
		if map_tex != null:
			draw_texture_rect(map_tex, Rect2(Vector2.ZERO, sz), false)
		else:
			draw_rect(Rect2(Vector2.ZERO, sz), Color(0.08, 0.22, 0.28, 1.0), true)

		# Subtle tactical grid
		var grid_col := Color(0.65, 0.90, 1.0, 0.10)
		for i in range(1, 8):
			var gx := sz.x * float(i) / 8.0
			var gy := sz.y * float(i) / 8.0
			draw_line(Vector2(gx, 0), Vector2(gx, sz.y), grid_col, 1.0)
			draw_line(Vector2(0, gy), Vector2(sz.x, gy), grid_col, 1.0)

		if overlay_ref == null or overlay_ref.arena_ref == null:
			return
		var arena := overlay_ref.arena_ref
		var font := ThemeDB.fallback_font

		# Drop Ship route
		if arena.get("drop_ship_system") != null:
			var ds = arena.get("drop_ship_system")
			if ds.has_method("get_route_2d"):
				var route: Dictionary = ds.call("get_route_2d")
				if route.has("start") and route.has("end"):
					var p0 := _world_to_px(route["start"])
					var p1 := _world_to_px(route["end"])
					var dir := (p1 - p0).normalized()
					var dist := p0.distance_to(p1)
					var d := 0.0
					while d < dist:
						draw_line(p0 + dir * d, p0 + dir * minf(d + 10.0, dist), Color(1.0, 0.80, 0.25, 0.88), 2.4, true)
						d += 18.0

		# Current Safe Zone (cyan) & Next Safe Zone (white dashed)
		var zc: Vector2 = arena.get("zone_center")
		var zr: float = float(arena.get("zone_radius"))
		var nzc: Vector2 = arena.get("next_zone_center")
		var nzr: float = float(arena.get("next_zone_radius"))
		_draw_world_circle(zc, zr, Color(0.18, 0.86, 1.0, 0.95), 3.0, false)
		_draw_world_circle(nzc, nzr, Color(1.0, 1.0, 1.0, 0.92), 2.2, true)

		# 12 Named POIs
		var pois = arena.get("POIS")
		if pois is Array and font != null:
			for poi in pois:
				var ppos: Vector2 = _world_to_px(poi["pos"])
				var pname: String = str(poi["name"])
				var tw := font.get_string_size(pname, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
				var rect := Rect2(ppos.x - tw * 0.5 - 6.0, ppos.y - 9.0, tw + 12.0, 18.0)
				draw_rect(rect, Color(0.05, 0.10, 0.18, 0.78), true)
				draw_rect(rect, Color(0.32, 0.80, 0.98, 0.50), false, 1.0)
				draw_string(font, Vector2(ppos.x - tw * 0.5, ppos.y + 4.0), pname, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.95, 0.98, 1.0, 0.96))

		# Player marker + directional cone
		var player = arena.get("player")
		if player != null and is_instance_valid(player):
			var p3: Vector3 = player.global_position
			var ppx := _world_to_px(Vector2(p3.x, p3.z))
			var yaw := 0.0
			if "camera_pivot" in player and player.camera_pivot != null:
				yaw = player.camera_pivot.rotation.y
			var fwd := Vector2(-sin(yaw), -cos(yaw)).normalized()
			var right := Vector2(-fwd.y, fwd.x)
			var tri := PackedVector2Array([
				ppx + fwd * 11.0,
				ppx - fwd * 7.0 + right * 7.0,
				ppx - fwd * 7.0 - right * 7.0,
			])
			draw_circle(ppx, 13.0, Color(0.18, 0.96, 0.65, 0.25))
			draw_colored_polygon(tri, Color(0.20, 1.0, 0.68, 1.0))

			# Line to waypoint if active
			if overlay_ref.waypoint_active:
				var wpx := _world_to_px(overlay_ref.waypoint_world)
				draw_line(ppx, wpx, Color(0.18, 0.90, 1.0, 0.70), 2.0, true)

		# Waypoint diamond
		if overlay_ref.waypoint_active:
			var wpx := _world_to_px(overlay_ref.waypoint_world)
			var dia := PackedVector2Array([
				wpx + Vector2(0, -10),
				wpx + Vector2(9, 0),
				wpx + Vector2(0, 10),
				wpx + Vector2(-9, 0),
			])
			draw_circle(wpx, 14.0, Color(0.16, 0.88, 1.0, 0.26))
			draw_colored_polygon(dia, Color(0.20, 0.92, 1.0, 1.0))
			if font != null:
				var wp_lbl := "MARCADOR"
				var tw := font.get_string_size(wp_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
				draw_string(font, Vector2(wpx.x - tw * 0.5, wpx.y - 14.0), wp_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.25, 0.95, 1.0, 1.0))


func _ready() -> void:
	name = "TacticalMapOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	for p in MAP_TEX_PATHS:
		if ResourceLoader.exists(p):
			_map_tex = load(p) as Texture2D
			if _map_tex != null:
				break

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.06, 0.12, 0.88)
	add_child(bg)

	var frame := PanelContainer.new()
	frame.anchor_left = 0.05
	frame.anchor_right = 0.95
	frame.anchor_top = 0.04
	frame.anchor_bottom = 0.96
	frame.offset_left = 0
	frame.offset_right = 0
	frame.offset_top = 0
	frame.offset_bottom = 0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.11, 0.19, 0.96)
	sb.border_color = Color(0.22, 0.78, 0.98, 0.65)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	frame.add_theme_stylebox_override("panel", sb)
	add_child(frame)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	frame.add_child(vbox)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vbox.add_child(header)

	var title := Label.new()
	title.text = "MAPA TÁTICO — ILHA VERDE (1600m × 1600m)"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color("#38BDF8"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	_clear_wp_btn = Button.new()
	_clear_wp_btn.text = "LIMPAR MARCADOR"
	_clear_wp_btn.custom_minimum_size = Vector2(150, 38)
	_clear_wp_btn.add_theme_font_size_override("font_size", 12)
	_clear_wp_btn.visible = false
	_clear_wp_btn.pressed.connect(func() -> void:
		set_waypoint(false, Vector2.ZERO)
	)
	header.add_child(_clear_wp_btn)

	var close_btn := Button.new()
	close_btn.name = "CloseMapButton"
	close_btn.text = "✕  FECHAR"
	close_btn.custom_minimum_size = Vector2(124, 42)
	close_btn.add_theme_font_size_override("font_size", 14)
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color("#EF4444")
	csb.set_corner_radius_all(8)
	close_btn.add_theme_stylebox_override("normal", csb)
	close_btn.add_theme_color_override("font_color", Color.WHITE)
	close_btn.pressed.connect(close_map)
	header.add_child(close_btn)

	# Map canvas
	var canvas := MapDrawCanvas.new()
	canvas.overlay_ref = self
	canvas.map_tex = _map_tex
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(canvas)
	_map_canvas = canvas

	# Footer legend
	_info_lbl = Label.new()
	_info_lbl.text = "TOQUE NO MAPA PARA COLOCAR MARCADOR (WAYPOINT)  •  CIANO: ZONA ATUAL  •  BRANCO: PRÓXIMA ZONA  •  [M] FECHAR"
	_info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_lbl.add_theme_font_size_override("font_size", 12)
	_info_lbl.add_theme_color_override("font_color", Color("#CBD5E1"))
	vbox.add_child(_info_lbl)


func open_map() -> void:
	visible = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if _map_canvas != null:
		_map_canvas.queue_redraw()
	_refresh_info()


func close_map() -> void:
	visible = false
	closed.emit()


func set_waypoint(active: bool, world_pos: Vector2) -> void:
	waypoint_active = active
	waypoint_world = world_pos
	if _clear_wp_btn != null:
		_clear_wp_btn.visible = active
	if _map_canvas != null:
		_map_canvas.queue_redraw()
	_refresh_info()
	if SoundManager != null and SoundManager.has_method("play_sfx"):
		SoundManager.play_sfx("ui_click")
	waypoint_changed.emit(active, world_pos)


func _refresh_info() -> void:
	if _info_lbl == null:
		return
	if waypoint_active and arena_ref != null and arena_ref.get("player") != null:
		var p3: Vector3 = arena_ref.get("player").global_position
		var dist := int(round(Vector2(p3.x, p3.z).distance_to(waypoint_world)))
		_info_lbl.text = "MARCADOR ATIVO A %dm  •  SINCRONIZADO NA BÚSSOLA SUPERIOR  •  TOQUE EM OUTRO PONTO PARA MOVER" % dist
	else:
		_info_lbl.text = "TOQUE NO MAPA PARA COLOCAR MARCADOR (WAYPOINT)  •  CIANO: ZONA ATUAL  •  BRANCO: PRÓXIMA ZONA  •  [M] FECHAR"


func _process(_delta: float) -> void:
	if visible and _map_canvas != null:
		_map_canvas.queue_redraw()
