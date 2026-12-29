class_name SpectatorCamera
extends Node3D
## Câmera Flutuante de Espectador Minimalista (v12)
## - HUD limpo: apenas analógico flutuante (só aparece ao tocar na metade esquerda da tela),
##   botão "TELAR JOGADOR" (alterna para acompanhar jogadores vivos / próximo / câmera livre)
##   e botão discreto "SAIR" no canto superior esquerdo.
## - Arraste na metade direita da tela gira a câmera 360° (no voo livre e ao telar jogador).
## - No voo livre, o analógico move na direção exata do olhar (inclusive subir/descer olhando pra cima/baixo).

signal exit_requested

const MOVE_SPEED := 34.0
const FOLLOW_DISTANCE := 6.2
const FOLLOW_HEIGHT := 2.4

var camera: Camera3D
var _yaw: float = 0.0
var _pitch: float = -0.32
var _min_altitude: float = 1.6
var _max_altitude: float = 420.0

# Floating touch joystick (só visível enquanto o dedo toca na metade esquerda)
var _joy_touch_id: int = -1
var _joy_active: bool = false
var _joy_center: Vector2 = Vector2.ZERO
var _joy_radius: float = 68.0
var _joy_vec: Vector2 = Vector2.ZERO
var _look_touch_id: int = -1
var _mouse_looking: bool = false

# Follow-player ("Telar Jogador") state
var _targets_provider: Callable = Callable()
var _follow_mode: bool = false
var _follow_index: int = 0
var _follow_target_name: String = ""
var _follow_target_node: Node3D = null

# Minimal HUD nodes
var _hud_layer: CanvasLayer
var _joy_draw: _FloatingJoystickOverlay
var _follow_btn: Button
var _next_btn: Button
var _spectating_pill: PanelContainer
var _spectating_lbl: Label


class _FloatingJoystickOverlay extends Control:
	var active: bool = false
	var center: Vector2 = Vector2.ZERO
	var radius: float = 68.0
	var vec: Vector2 = Vector2.ZERO

	func _draw() -> void:
		if not active:
			return
		draw_circle(center, radius, Color(0.05, 0.11, 0.22, 0.36))
		draw_arc(center, radius, 0.0, TAU, 36, Color(0.22, 0.74, 0.97, 0.85), 2.5, true)
		var knob := center + vec * (radius * 0.65)
		draw_circle(knob, 24.0, Color(0.22, 0.74, 0.97, 0.78))
		draw_arc(knob, 24.0, 0.0, TAU, 24, Color.WHITE, 2.0, true)


func _ready() -> void:
	name = "SpectatorCameraRig"
	camera = Camera3D.new()
	camera.name = "SpectatorCamera3D"
	camera.fov = 74.0
	camera.near = 0.15
	camera.far = 2500.0
	add_child(camera)
	camera.current = true
	if position == Vector3.ZERO:
		position = Vector3(0.0, 42.0, 45.0)
	_apply_rotation()
	_build_hud()


func setup(start_pos: Vector3, look_target: Vector3 = Vector3.ZERO) -> void:
	position = start_pos
	var dir := (look_target - start_pos)
	if dir.length_squared() > 0.001:
		dir = dir.normalized()
		_yaw = atan2(-dir.x, -dir.z)
		_pitch = clampf(asin(clampf(dir.y, -0.99, 0.99)), deg_to_rad(-82.0), deg_to_rad(82.0))
	_apply_rotation()


func set_altitude_bounds(min_alt: float, max_alt: float) -> void:
	_min_altitude = min_alt
	_max_altitude = max_alt


func set_targets_provider(provider: Callable) -> void:
	_targets_provider = provider


func _apply_rotation() -> void:
	rotation = Vector3(0.0, _yaw, 0.0)
	if camera != null:
		camera.rotation = Vector3(_pitch, 0.0, 0.0)


func _make_sb(bg: Color, border: Color, radius: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "SpectatorHUD"
	_hud_layer.layer = 90
	add_child(_hud_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(root)

	# Analógico flutuante invisível até o jogador tocar na metade esquerda da tela
	_joy_draw = _FloatingJoystickOverlay.new()
	_joy_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_joy_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_joy_draw)

	# Botão discreto SAIR no canto superior esquerdo
	var exit_btn := Button.new()
	exit_btn.name = "SpectatorExitBtn"
	exit_btn.text = "← SAIR"
	exit_btn.anchor_left = 0.0
	exit_btn.anchor_top = 0.0
	exit_btn.offset_left = 18.0
	exit_btn.offset_top = 18.0
	exit_btn.offset_right = 118.0
	exit_btn.offset_bottom = 56.0
	exit_btn.add_theme_font_size_override("font_size", 14)
	exit_btn.add_theme_color_override("font_color", Color("#FCA5A5"))
	exit_btn.add_theme_stylebox_override("normal", _make_sb(Color(0.14, 0.06, 0.08, 0.78), Color("#EF4444"), 10))
	exit_btn.add_theme_stylebox_override("hover", _make_sb(Color(0.24, 0.09, 0.12, 0.90), Color("#F87171"), 10))
	exit_btn.pressed.connect(func() -> void:
		exit_requested.emit()
	)
	root.add_child(exit_btn)

	# Pill compacto no topo central (visível apenas quando está telando um jogador)
	_spectating_pill = PanelContainer.new()
	_spectating_pill.name = "SpectatingTargetPill"
	_spectating_pill.anchor_left = 0.5
	_spectating_pill.anchor_right = 0.5
	_spectating_pill.anchor_top = 0.0
	_spectating_pill.offset_left = -165.0
	_spectating_pill.offset_right = 165.0
	_spectating_pill.offset_top = 18.0
	_spectating_pill.offset_bottom = 56.0
	_spectating_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spectating_pill.visible = false
	_spectating_pill.add_theme_stylebox_override("panel", _make_sb(Color(0.04, 0.09, 0.18, 0.84), Color("#38BDF8"), 12))
	root.add_child(_spectating_pill)

	_spectating_lbl = Label.new()
	_spectating_lbl.text = "Telando: Jogador"
	_spectating_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_spectating_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_spectating_lbl.add_theme_font_size_override("font_size", 15)
	_spectating_lbl.add_theme_color_override("font_color", Color("#E0F2FE"))
	_spectating_pill.add_child(_spectating_lbl)

	# Botão "TELAR JOGADOR" (e "PRÓXIMO" quando estiver telando) no canto inferior direito
	var action_box := HBoxContainer.new()
	action_box.name = "SpectatorFollowBox"
	action_box.anchor_left = 1.0
	action_box.anchor_right = 1.0
	action_box.anchor_top = 1.0
	action_box.anchor_bottom = 1.0
	action_box.offset_left = -336.0
	action_box.offset_right = -24.0
	action_box.offset_top = -82.0
	action_box.offset_bottom = -26.0
	action_box.alignment = BoxContainer.ALIGNMENT_END
	action_box.add_theme_constant_override("separation", 10)
	action_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(action_box)

	_next_btn = Button.new()
	_next_btn.name = "SpectatorNextBtn"
	_next_btn.text = "PRÓXIMO ▸"
	_next_btn.custom_minimum_size = Vector2(118.0, 52.0)
	_next_btn.visible = false
	_next_btn.add_theme_font_size_override("font_size", 14)
	_next_btn.add_theme_color_override("font_color", Color.WHITE)
	_next_btn.add_theme_stylebox_override("normal", _make_sb(Color(0.06, 0.14, 0.28, 0.86), Color("#38BDF8"), 12))
	_next_btn.add_theme_stylebox_override("hover", _make_sb(Color(0.10, 0.22, 0.42, 0.94), Color("#7DD3FC"), 12))
	_next_btn.pressed.connect(_cycle_follow_target)
	action_box.add_child(_next_btn)

	_follow_btn = Button.new()
	_follow_btn.name = "SpectatorFollowBtn"
	_follow_btn.text = "TELAR JOGADOR"
	_follow_btn.custom_minimum_size = Vector2(174.0, 52.0)
	_follow_btn.add_theme_font_size_override("font_size", 14)
	_follow_btn.add_theme_color_override("font_color", Color("#05101E"))
	_follow_btn.add_theme_stylebox_override("normal", _make_sb(Color("#38BDF8"), Color("#E0F2FE"), 12))
	_follow_btn.add_theme_stylebox_override("hover", _make_sb(Color("#7DD3FC"), Color.WHITE, 12))
	_follow_btn.pressed.connect(_toggle_follow_mode)
	action_box.add_child(_follow_btn)


func _get_alive_targets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _targets_provider.is_valid():
		var res = _targets_provider.call()
		if res is Array:
			for item in res:
				if item is Dictionary:
					var n := item.get("node") as Node3D
					if n != null and is_instance_valid(n) and n.visible:
						out.append({"name": str(item.get("name", "Jogador")), "node": n})
	return out


func _toggle_follow_mode() -> void:
	if _follow_mode:
		_set_free_fly_mode()
		return
	var targets := _get_alive_targets()
	if targets.is_empty():
		if _spectating_pill != null and _spectating_lbl != null:
			_spectating_lbl.text = "Nenhum jogador vivo para telar"
			_spectating_pill.visible = true
		return
	_follow_mode = true
	_follow_index = clampi(_follow_index, 0, targets.size() - 1)
	_apply_follow_target(targets[_follow_index])


func _cycle_follow_target() -> void:
	var targets := _get_alive_targets()
	if targets.is_empty():
		_set_free_fly_mode()
		return
	_follow_index = (_follow_index + 1) % targets.size()
	_apply_follow_target(targets[_follow_index])


func _apply_follow_target(entry: Dictionary) -> void:
	_follow_target_node = entry.get("node") as Node3D
	_follow_target_name = str(entry.get("name", "Jogador"))
	_joy_active = false
	_joy_touch_id = -1
	_joy_vec = Vector2.ZERO
	if _joy_draw != null:
		_joy_draw.active = false
		_joy_draw.queue_redraw()
	if _spectating_pill != null and _spectating_lbl != null:
		_spectating_lbl.text = "Telando: %s" % _follow_target_name
		_spectating_pill.visible = true
	if _follow_btn != null:
		_follow_btn.text = "CÂMERA LIVRE"
	if _next_btn != null:
		_next_btn.visible = true


func _set_free_fly_mode() -> void:
	_follow_mode = false
	_follow_target_node = null
	_follow_target_name = ""
	if _spectating_pill != null:
		_spectating_pill.visible = false
	if _follow_btn != null:
		_follow_btn.text = "TELAR JOGADOR"
	if _next_btn != null:
		_next_btn.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		var vp_size := get_viewport().get_visible_rect().size
		if te.pressed and not te.canceled:
			if not _follow_mode and te.position.x < vp_size.x * 0.5 and _joy_touch_id == -1:
				_joy_touch_id = te.index
				_joy_active = true
				_joy_center = te.position
				_joy_vec = Vector2.ZERO
				if _joy_draw != null:
					_joy_draw.active = true
					_joy_draw.center = _joy_center
					_joy_draw.vec = Vector2.ZERO
					_joy_draw.queue_redraw()
			elif _look_touch_id == -1:
				_look_touch_id = te.index
		else:
			if te.index == _joy_touch_id:
				_joy_touch_id = -1
				_joy_active = false
				_joy_vec = Vector2.ZERO
				if _joy_draw != null:
					_joy_draw.active = false
					_joy_draw.vec = Vector2.ZERO
					_joy_draw.queue_redraw()
			elif te.index == _look_touch_id:
				_look_touch_id = -1
	elif event is InputEventScreenDrag:
		var de := event as InputEventScreenDrag
		if de.index == _joy_touch_id and _joy_active:
			var delta_v := de.position - _joy_center
			if delta_v.length() > _joy_radius:
				delta_v = delta_v.normalized() * _joy_radius
			_joy_vec = delta_v / _joy_radius
			if _joy_draw != null:
				_joy_draw.vec = _joy_vec
				_joy_draw.queue_redraw()
		elif de.index == _look_touch_id:
			_yaw -= de.relative.x * 0.0052
			_pitch = clampf(_pitch - de.relative.y * 0.0044, deg_to_rad(-82.0), deg_to_rad(82.0))
			_apply_rotation()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_LEFT:
			_mouse_looking = mb.pressed
	elif event is InputEventMouseMotion and _mouse_looking and event.device != InputEvent.DEVICE_ID_EMULATION:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.0048
		_pitch = clampf(_pitch - mm.relative.y * 0.0040, deg_to_rad(-82.0), deg_to_rad(82.0))
		_apply_rotation()
	elif event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_TAB:
			if _follow_mode:
				_cycle_follow_target()
			else:
				_toggle_follow_mode()
		elif kc == KEY_ESCAPE:
			exit_requested.emit()


func _process(delta: float) -> void:
	if _follow_mode:
		if _follow_target_node == null or not is_instance_valid(_follow_target_node) or not _follow_target_node.visible:
			var targets := _get_alive_targets()
			if targets.is_empty():
				_set_free_fly_mode()
			else:
				_follow_index = _follow_index % targets.size()
				_apply_follow_target(targets[_follow_index])
		if _follow_mode and _follow_target_node != null and is_instance_valid(_follow_target_node):
			var focus := _follow_target_node.global_position + Vector3(0.0, FOLLOW_HEIGHT, 0.0)
			var orbit_basis := Basis.from_euler(Vector3(_pitch, _yaw, 0.0), EULER_ORDER_YXZ)
			var desired_pos := focus + orbit_basis.z * FOLLOW_DISTANCE
			desired_pos.y = maxf(_min_altitude, desired_pos.y)
			global_position = global_position.lerp(desired_pos, clampf(delta * 10.0, 0.0, 1.0))
			_apply_rotation()
		return

	# Voo livre: move exatamente na direção do olhar (inclui subir/descer com o pitch da câmera)
	var move_2d := _joy_vec
	if move_2d.length() < 0.06:
		var kb := Vector2.ZERO
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			kb.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			kb.y += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			kb.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			kb.x += 1.0
		if kb.length() > 1.0:
			kb = kb.normalized()
		move_2d = kb

	var cam_basis := camera.global_transform.basis if camera != null else global_transform.basis
	var forward_3d := -cam_basis.z
	var right_3d := cam_basis.x
	var delta_move := (forward_3d * (-move_2d.y) + right_3d * move_2d.x) * MOVE_SPEED * delta

	if Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_E):
		delta_move.y += MOVE_SPEED * 0.75 * delta
	if Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_Q):
		delta_move.y -= MOVE_SPEED * 0.75 * delta

	position += delta_move
	position.y = clampf(position.y, _min_altitude, _max_altitude)
