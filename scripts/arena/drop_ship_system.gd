class_name DropShipSystem
extends Node3D
## Sistema Oficial de Avião de Transporte + Queda Livre + Paraquedas do Neo Royale (Ilha Verde 1600x1600m).
## Máquina de estados completa: IN_PLANE -> FREEFALL -> PARACHUTE -> GROUNDED.

signal drop_state_changed(new_state: int, state_name: String)
signal player_jumped(jump_pos: Vector3)
signal parachute_deployed(deploy_pos: Vector3)
signal player_landed(land_pos: Vector3)

enum DropState {
	IN_PLANE = 0,
	FREEFALL = 1,
	PARACHUTE = 2,
	GROUNDED = 3,
}

const STATE_NAMES: Array[String] = ["IN_PLANE", "FREEFALL", "PARACHUTE", "GROUNDED"]

const ROUTE_RADIUS: float = 950.0
const FLIGHT_ALTITUDE: float = 260.0
const JUMP_START_PROGRESS: float = 0.10
const AUTO_EJECT_PROGRESS: float = 0.86
const AUTO_PARACHUTE_AGL: float = 75.0
const FREEFALL_MIN_DESCENT: float = 28.0
const FREEFALL_MAX_DESCENT: float = 55.0
const FREEFALL_HORIZ_SPEED: float = 26.0
const PARACHUTE_DESCENT: float = 7.5
const PARACHUTE_HORIZ_SPEED: float = 18.0
const DROPSHIP_GLB_PATH := "res://assets/vehicles/dropship.glb"
const DROPSHIP_TEX_ALBEDO := "res://assets/textures/vehicles/dropship/dropship_hull_albedo.png"
const DROPSHIP_TEX_NORMAL := "res://assets/textures/vehicles/dropship/dropship_hull_normal.png"
const DROPSHIP_TEX_ROUGH := "res://assets/textures/vehicles/dropship/dropship_hull_roughness.png"
const DROPSHIP_TEX_EMISSIVE := "res://assets/textures/vehicles/dropship/dropship_emissive_cyan.png"
const PARACHUTE_ANIM_SCRIPT := preload("res://scripts/vfx/parachute_animator.gd")

var state: int = DropState.IN_PLANE
var route_start: Vector3 = Vector3(-950.0, FLIGHT_ALTITUDE, -220.0)
var route_end: Vector3 = Vector3(950.0, FLIGHT_ALTITUDE, 220.0)
var crossing_duration: float = 35.0
var flight_elapsed: float = 0.0
var flight_progress: float = 0.0
var ship_active: bool = true
var qa_freeze: bool = false
var warmup_paused: bool = false

var current_altitude_agl: float = FLIGHT_ALTITUDE
var current_speed_mps: float = 0.0
var _dive_velocity: Vector3 = Vector3.ZERO
var _parachute_deploy_t: float = 0.0
var _sway_time: float = 0.0

var _player: CharacterBody3D = null
var _hud_root: Control = null
var _ship_root: Node3D = null
var _ship_model: Node3D = null
var _thruster_vfx: DropShipThrusterVFX = null
var _drop_camera: Camera3D = null
var _parachute_rig: Node3D = null
var _parachute_anim: Node3D = null

# Drop HUD controls
var _drop_hud_layer: Control = null
var _plane_prompt_panel: PanelContainer = null
var _jump_btn: Button = null
var _jump_zone_bar: ProgressBar = null
var _jump_zone_lbl: Label = null
var _action_prompt_panel: PanelContainer = null
var _action_prompt_lbl: Label = null
var _alt_gauge_panel: PanelContainer = null
var _alt_bar_fill: ColorRect = null
var _alt_val_lbl: Label = null
var _speed_val_lbl: Label = null
var _state_badge_lbl: Label = null


func setup(player_node: CharacterBody3D, hud_parent: Control, route_seed: int = 0) -> void:
	_player = player_node
	if _player.has_method("set_drop_camera_owner"):
		_player.call("set_drop_camera_owner", self)
	_hud_root = hud_parent
	_ensure_dropship_visual()
	_ensure_parachute_rig()
	_build_drop_hud()
	init_route(route_seed)
	_enter_in_plane()


func init_route(seed_val: int = 0) -> void:
	var rng := RandomNumberGenerator.new()
	if seed_val != 0:
		rng.seed = seed_val
	else:
		rng.randomize()

	var angle := rng.randf_range(0.0, TAU)
	var dir_2d := Vector2(cos(angle), sin(angle))
	var perp_2d := Vector2(-dir_2d.y, dir_2d.x)
	var center_offset := perp_2d * rng.randf_range(-140.0, 140.0)

	var p_start := center_offset - dir_2d * ROUTE_RADIUS
	var p_end := center_offset + dir_2d * ROUTE_RADIUS

	route_start = Vector3(p_start.x, FLIGHT_ALTITUDE, p_start.y)
	route_end = Vector3(p_end.x, FLIGHT_ALTITUDE, p_end.y)
	crossing_duration = rng.randf_range(32.0, 38.0)
	flight_elapsed = 0.0
	flight_progress = 0.0
	ship_active = true
	_update_ship_transform()


func get_state_name() -> String:
	return STATE_NAMES[clampi(state, 0, STATE_NAMES.size() - 1)]


func is_drop_active() -> bool:
	return (not warmup_paused) and state != DropState.GROUNDED


func pause_for_warmup() -> void:
	warmup_paused = true
	_end_drop_camera_input(false)
	_landing_blend_active = false
	if _ship_root:
		_ship_root.visible = false
	if _drop_hud_layer:
		_drop_hud_layer.visible = false
	if _parachute_rig:
		_parachute_rig.visible = false
	if _drop_camera:
		_drop_camera.current = false
	if _has_player():
		_player.visible = true
		_player.velocity = Vector3.ZERO
		_set_player_camera_active(4.2, 68.0)
		if _player.has_method("set_drop_control_locked"):
			_player.call("set_drop_control_locked", false)


func launch_from_warmup(route_seed: int = 0) -> void:
	warmup_paused = false
	if _ship_root:
		_ship_root.visible = true
	if _drop_hud_layer:
		_drop_hud_layer.visible = true
	init_route(route_seed)
	_enter_in_plane()


## Alias usado por ilha_verde.gd (_on_mobile_touch_action) para rotear o botao PULAR do touch.
func is_active() -> bool:
	return is_drop_active()


func _has_player() -> bool:
	return _player != null and is_instance_valid(_player)


## Botao PULAR do HUD touch durante o drop: no aviao pula (so dentro da janela de salto),
## em queda livre abre o paraquedas. Nunca dispara duas vezes nem age depois do pouso.
func trigger_jump_or_parachute() -> void:
	if state == DropState.IN_PLANE:
		if flight_progress >= JUMP_START_PROGRESS:
			jump_from_plane()
	elif state == DropState.FREEFALL:
		deploy_parachute()


func get_route_2d() -> Dictionary:
	var ship_pos3 := _ship_root.global_position if _ship_root else route_start
	var dir3 := (route_end - route_start)
	dir3.y = 0.0
	var dir2 := Vector2(dir3.x, dir3.z).normalized() if dir3.length() > 0.01 else Vector2.RIGHT
	var remaining := clampf((AUTO_EJECT_PROGRESS - flight_progress) / maxf(AUTO_EJECT_PROGRESS - JUMP_START_PROGRESS, 0.01), 0.0, 1.0)
	return {
		"start": Vector2(route_start.x, route_start.z),
		"end": Vector2(route_end.x, route_end.z),
		"ship_pos": Vector2(ship_pos3.x, ship_pos3.z),
		"ship_dir": dir2,
		"progress": flight_progress,
		"active": ship_active,
		"can_jump": state == DropState.IN_PLANE and flight_progress >= JUMP_START_PROGRESS and flight_progress <= AUTO_EJECT_PROGRESS,
		"remaining_jump_pct": remaining,
	}


func get_parachute_node() -> Node3D:
	return _parachute_rig


func get_ship_root() -> Node3D:
	return _ship_root


func get_ship_model() -> Node3D:
	return _ship_model


func get_thruster_vfx() -> DropShipThrusterVFX:
	return _thruster_vfx


func _unhandled_input(event: InputEvent) -> void:
	if warmup_paused or state == DropState.GROUNDED:
		return
	var space_pressed := false
	if event.is_action_pressed("jump"):
		space_pressed = true
	elif event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).keycode == KEY_SPACE:
			space_pressed = true

	if space_pressed:
		if state == DropState.IN_PLANE:
			if flight_progress >= JUMP_START_PROGRESS:
				jump_from_plane()
		elif state == DropState.FREEFALL:
			deploy_parachute()


func _physics_process(delta: float) -> void:
	if warmup_paused:
		return
	if qa_freeze:
		_update_drop_hud()
		return
	# Always advance the drop ship along its sky trajectory until it exits the sky
	if ship_active:
		flight_elapsed += delta
		flight_progress = clampf(flight_elapsed / maxf(crossing_duration, 1.0), 0.0, 1.05)
		_update_ship_transform()
		if flight_progress >= 1.04:
			ship_active = false
			if _ship_root:
				_ship_root.visible = false

	match state:
		DropState.IN_PLANE:
			_tick_in_plane(delta)
		DropState.FREEFALL:
			_tick_freefall(delta)
		DropState.PARACHUTE:
			_tick_parachute(delta)
		DropState.GROUNDED:
			if _parachute_anim != null and is_instance_valid(_parachute_anim):
				_parachute_anim.step_ground_collapse(delta)

	_update_drop_hud()


func _tick_in_plane(_delta: float) -> void:
	if _has_player() and _ship_root:
		_player.global_position = _ship_root.global_position + Vector3(0.0, -2.5, 0.0)
	if _plane_camera_interactive:
		_update_plane_orbit_camera(0.0)
	var in_jump_zone := flight_progress >= JUMP_START_PROGRESS and flight_progress <= AUTO_EJECT_PROGRESS
	if _thruster_vfx != null and is_instance_valid(_thruster_vfx):
		_thruster_vfx.set_ramp_open(in_jump_zone)
		_thruster_vfx.set_thrust(1.25 if in_jump_zone else 1.05)
	current_altitude_agl = get_altitude_above_ground(_ship_root.global_position if _ship_root else route_start)
	current_speed_mps = (route_end - route_start).length() / maxf(crossing_duration, 1.0)
	if flight_progress >= AUTO_EJECT_PROGRESS:
		jump_from_plane()


func _tick_freefall(delta: float) -> void:
	if not _has_player():
		return
	if _player.has_method("force_drop_animation"):
		_player.call("force_drop_animation", "Skydive_Freefall")
	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var tmv: Variant = _player.get("_touch_move_vec")
	if typeof(tmv) == TYPE_VECTOR2 and (tmv as Vector2).length() > 0.05:
		input_vec = tmv as Vector2
	var basis_ref := _get_camera_flat_basis()
	var forward: Vector3 = basis_ref[0]
	var right: Vector3 = basis_ref[1]

	# Forward input increases dive speed up to 55 m/s; back input flattens to 28 m/s
	var dive_t := clampf((-input_vec.y + 1.0) * 0.5, 0.0, 1.0)
	var target_down := lerpf(FREEFALL_MIN_DESCENT, FREEFALL_MAX_DESCENT, dive_t)
	var horiz_dir := (right * input_vec.x + forward * (-input_vec.y))
	if horiz_dir.length() > 1.0:
		horiz_dir = horiz_dir.normalized()
	var target_horiz := horiz_dir * FREEFALL_HORIZ_SPEED

	_dive_velocity.x = lerpf(_dive_velocity.x, target_horiz.x, delta * 3.5)
	_dive_velocity.z = lerpf(_dive_velocity.z, target_horiz.z, delta * 3.5)
	_dive_velocity.y = lerpf(_dive_velocity.y, -target_down, delta * 4.0)

	_player.velocity = _dive_velocity
	_player.move_and_slide()

	# Smooth skydiving forward tilt on VisualRoot
	var vr := _player.get_node_or_null("VisualRoot") as Node3D
	if vr:
		if horiz_dir.length() > 0.08:
			var yaw := atan2(horiz_dir.x, horiz_dir.z)
			vr.rotation.y = lerp_angle(vr.rotation.y, yaw, delta * 6.0)
		vr.rotation.x = lerpf(vr.rotation.x, lerpf(0.28, 0.72, dive_t), delta * 5.0)
		vr.rotation.z = lerpf(vr.rotation.z, -input_vec.x * 0.28, delta * 5.0)

	current_altitude_agl = get_altitude_above_ground(_player.global_position)
	current_speed_mps = _dive_velocity.length()

	if current_altitude_agl <= AUTO_PARACHUTE_AGL:
		deploy_parachute()


func _tick_parachute(delta: float) -> void:
	if not _has_player():
		return
	if _player.has_method("force_drop_animation"):
		_player.call("force_drop_animation", "Jetpack_Hover")
	_sway_time += delta
	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var tmv: Variant = _player.get("_touch_move_vec")
	if typeof(tmv) == TYPE_VECTOR2 and (tmv as Vector2).length() > 0.05:
		input_vec = tmv as Vector2
	var basis_ref := _get_camera_flat_basis()
	var forward: Vector3 = basis_ref[0]
	var right: Vector3 = basis_ref[1]

	var glide_dir := (right * input_vec.x + forward * (-input_vec.y))
	if glide_dir.length() < 0.05:
		glide_dir = forward * 0.42
	elif glide_dir.length() > 1.0:
		glide_dir = glide_dir.normalized()

	var target_vx := glide_dir.x * PARACHUTE_HORIZ_SPEED
	var target_vz := glide_dir.z * PARACHUTE_HORIZ_SPEED
	_dive_velocity.x = lerpf(_dive_velocity.x, target_vx, delta * 3.0)
	_dive_velocity.z = lerpf(_dive_velocity.z, target_vz, delta * 3.0)
	# Desaceleração vertical suave com leve recuo elástico no início da abertura
	var deploy_decel_rate := 8.5 if _parachute_deploy_t < 0.5 else 4.5
	_dive_velocity.y = lerpf(_dive_velocity.y, -PARACHUTE_DESCENT, minf(1.0, delta * deploy_decel_rate))

	_player.velocity = _dive_velocity
	_player.move_and_slide()

	var anim_state := {"body_roll": -input_vec.x * 0.16, "body_pitch": 0.09, "recoil_y": 0.0, "deploy_t": 1.0}
	if _parachute_anim != null and is_instance_valid(_parachute_anim):
		anim_state = _parachute_anim.step_parachute(delta, input_vec)
		_parachute_deploy_t = float(anim_state.get("deploy_t", 1.0))
	else:
		_parachute_deploy_t = minf(1.0, _parachute_deploy_t + delta / 0.45)

	# Leve recuo de câmera (distância/FOV) durante a abertura da vela
	var recoil_y := float(anim_state.get("recoil_y", 0.0))
	var arm := _player.get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D
	if arm != null:
		arm.spring_length = lerpf(arm.spring_length, 6.4 + recoil_y * 2.2, minf(1.0, delta * 6.0))

	var vr := _player.get_node_or_null("VisualRoot") as Node3D
	if vr:
		var h_vel := Vector2(_dive_velocity.x, _dive_velocity.z)
		if h_vel.length() > 0.4:
			var yaw := atan2(h_vel.x, h_vel.y)
			vr.rotation.y = lerp_angle(vr.rotation.y, yaw, delta * 4.5)
		vr.rotation.x = lerpf(vr.rotation.x, float(anim_state.get("body_pitch", 0.09)), delta * 6.0)
		vr.rotation.z = lerpf(vr.rotation.z, float(anim_state.get("body_roll", 0.0)), delta * 6.0)

	current_altitude_agl = get_altitude_above_ground(_player.global_position)
	current_speed_mps = _dive_velocity.length()

	if _player.is_on_floor() or current_altitude_agl <= 1.6:
		land_on_ground(true)


func jump_from_plane() -> void:
	if state != DropState.IN_PLANE:
		return
	var previous_camera_transform := _drop_camera.global_transform if _drop_camera else Transform3D.IDENTITY
	var previous_camera_fov := _drop_camera.fov if _drop_camera else 62.0
	state = DropState.FREEFALL
	if _has_player():
		_player.visible = true
		var spawn_p := _ship_root.global_position + Vector3(0.0, -5.0, 0.0) if _ship_root else Vector3(0.0, FLIGHT_ALTITUDE - 5.0, 0.0)
		_player.global_position = spawn_p
		var ship_dir := (route_end - route_start).normalized()
		_dive_velocity = Vector3(ship_dir.x * 16.0, -24.0, ship_dir.z * 16.0)
		_player.velocity = _dive_velocity
		_set_player_camera_active(5.4, 76.0)
		if _player.has_method("clear_all_weapons"):
			_player.call("clear_all_weapons")
		if _player.has_method("force_drop_animation"):
			_player.call("force_drop_animation", "Skydive_Freefall")
		elif _player.has_method("_play_anim"):
			_player.call("_play_anim", "Skydive_Freefall", true)
	if _drop_camera:
		_drop_camera.current = false
	if _plane_camera_interactive and _drop_camera:
		_drop_camera.global_transform = previous_camera_transform
		_drop_camera.fov = previous_camera_fov
		_begin_jump_camera_blend()
	if _parachute_anim != null and is_instance_valid(_parachute_anim):
		_parachute_anim.on_enter_freefall()
	elif _parachute_rig:
		_parachute_rig.visible = false
	current_altitude_agl = get_altitude_above_ground(_player.global_position if _has_player() else route_start)
	current_speed_mps = _dive_velocity.length()
	if SoundManager:
		SoundManager.play_sfx("click")
	player_jumped.emit(_player.global_position if _has_player() else Vector3.ZERO)
	drop_state_changed.emit(state, get_state_name())
	_update_drop_hud()


func deploy_parachute() -> void:
	if state != DropState.FREEFALL:
		return
	state = DropState.PARACHUTE
	_parachute_deploy_t = 0.0
	if _parachute_anim != null and is_instance_valid(_parachute_anim):
		_parachute_anim.on_deploy_parachute()
	elif _parachute_rig:
		_parachute_rig.visible = true
		_parachute_rig.scale = Vector3(0.2, 0.2, 0.2)
	if _has_player():
		var previous_arm := _player.get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D
		var previous_length := previous_arm.spring_length if previous_arm else 6.4
		_set_player_camera_active(6.4, 72.0)
		if _plane_camera_interactive and previous_arm:
			previous_arm.spring_length = previous_length
		if _jump_blend_active and _drop_camera:
			_drop_camera.current = true
		# Leve desaceleração/recuo vertical imediato ao inflar o dossel
		_dive_velocity.y = maxf(_dive_velocity.y * 0.45, -PARACHUTE_DESCENT * 1.55)
		if _player.has_method("force_drop_animation"):
			_player.call("force_drop_animation", "Jetpack_Hover")
		elif _player.has_method("_play_anim"):
			_player.call("_play_anim", "Jetpack_Hover", true)
	if SoundManager:
		SoundManager.play_sfx("safe_zone_alert")
	parachute_deployed.emit(_player.global_position if _has_player() else Vector3.ZERO)
	drop_state_changed.emit(state, get_state_name())
	_update_drop_hud()


func land_on_ground(animate_landing: bool = false) -> void:
	if state == DropState.GROUNDED:
		return
	var prev_state := state
	var smooth_landing := _plane_camera_interactive and not _skipping_camera_transition and _has_player()
	var landing_length := 6.4
	var landing_pivot := Vector3(0.0, 1.85, 0.0)
	var landing_fov := 68.0
	if smooth_landing:
		landing_length = (_player.get_node("CameraPivot/SpringArm3D") as SpringArm3D).spring_length
		landing_pivot = (_player.get_node("CameraPivot") as Node3D).position
		landing_fov = (_player.get_node("CameraPivot/SpringArm3D/Camera3D") as Camera3D).fov
	if _plane_camera_interactive:
		_end_drop_camera_input(not _skipping_camera_transition)
	var landing_horiz := Vector3(_dive_velocity.x, 0.0, _dive_velocity.z)
	state = DropState.GROUNDED
	if _parachute_anim != null and is_instance_valid(_parachute_anim):
		_parachute_anim.on_land(animate_landing and prev_state == DropState.PARACHUTE)
	elif _parachute_rig:
		_parachute_rig.visible = false
		_parachute_rig.scale = Vector3.ONE
	if _drop_camera:
		_drop_camera.current = false
	if _has_player():
		_player.visible = true
		_player.velocity = Vector3.ZERO
		var vr := _player.get_node_or_null("VisualRoot") as Node3D
		if vr:
			vr.position.y = 0.0
			vr.rotation.x = 0.0
			vr.rotation.z = 0.0
		_set_player_camera_active(4.2, 68.0)
		if smooth_landing:
			_begin_landing_camera_blend(landing_length, landing_pivot, landing_fov)
		else:
			_landing_blend_active = false
		if _player.has_method("set_drop_control_locked"):
			_player.call("set_drop_control_locked", false)
		if _drop_hud_layer != null:
			_drop_hud_layer.visible = false
		var arena_node := get_parent()
		if arena_node != null and arena_node.get("mobile_touch_hud") is MobileTouchHUD:
			var mh := arena_node.get("mobile_touch_hud") as MobileTouchHUD
			mh.move_to_front()
		if animate_landing and prev_state == DropState.PARACHUTE and _player.has_method("play_landing_absorption"):
			_player.call("play_landing_absorption", landing_horiz)
		elif _player.has_method("_play_anim"):
			_player.call("_play_anim", "Idle", true)
	current_altitude_agl = 0.0
	current_speed_mps = 0.0
	player_landed.emit(_player.global_position if _has_player() else Vector3.ZERO)
	drop_state_changed.emit(state, get_state_name())
	_update_drop_hud()


func skip_drop_to_ground(target_pos: Vector3 = Vector3.INF) -> void:
	warmup_paused = false
	qa_freeze = false
	if _has_player() and target_pos.is_finite():
		_player.global_position = target_pos
	_skipping_camera_transition = true
	land_on_ground()
	_skipping_camera_transition = false


func configure_dropship_preview() -> void:
	_plane_camera_interactive = false
	_jump_blend_active = false
	_landing_blend_active = false
	_drop_look_touch = -1
	if _drop_camera:
		_drop_camera.top_level = false
		_drop_camera.fov = 62.0
		var preview_pos := Vector3(16.5, 7.6, 19.5)
		var preview_target := Vector3(-0.5, 1.8, 2.2)
		_drop_camera.transform = Transform3D(Basis.looking_at((preview_target - preview_pos).normalized(), Vector3.UP), preview_pos)
	warmup_paused = false
	qa_freeze = true
	# Deterministic scenic flight right across central Ilha Verde (Lago Azul & island below)
	route_start = Vector3(-900.0, 205.0, -340.0)
	route_end = Vector3(900.0, 205.0, 340.0)
	crossing_duration = 35.0
	flight_progress = 0.43
	flight_elapsed = flight_progress * crossing_duration
	ship_active = true
	state = DropState.IN_PLANE
	if _ship_root:
		_ship_root.visible = true
	_update_ship_transform()
	if _has_player():
		_player.visible = false
		if _player.has_method("set_drop_control_locked"):
			_player.call("set_drop_control_locked", true)
		_player.global_position = _ship_root.global_position
	if _parachute_rig:
		_parachute_rig.visible = false
	if _thruster_vfx != null and is_instance_valid(_thruster_vfx):
		_thruster_vfx.set_thrust(1.25)
		_thruster_vfx.set_ramp_open(true)
	if _drop_camera:
		_drop_camera.current = true
	current_altitude_agl = 225.0
	current_speed_mps = 54.0
	_update_drop_hud()


func configure_parachute_preview() -> void:
	_plane_camera_interactive = false
	_jump_blend_active = false
	_landing_blend_active = false
	_drop_look_touch = -1
	warmup_paused = false
	qa_freeze = true
	# Scenic parachute glide over Lago Azul & Ilha Verde with full canopy + Altitude/Speed HUD
	route_start = Vector3(-900.0, 250.0, -340.0)
	route_end = Vector3(900.0, 250.0, 340.0)
	flight_progress = 0.72
	flight_elapsed = flight_progress * crossing_duration
	ship_active = true
	if _ship_root:
		_ship_root.visible = true
	_update_ship_transform()

	state = DropState.PARACHUTE
	_parachute_deploy_t = 1.0
	if _has_player():
		if _player.has_method("clear_all_weapons"):
			_player.call("clear_all_weapons")
		if _player.has_method("force_drop_animation"):
			_player.call("force_drop_animation", "Jetpack_Hover")
	if _drop_camera:
		_drop_camera.current = false
	if _has_player():
		_player.visible = true
		if _player.has_method("set_drop_control_locked"):
			_player.call("set_drop_control_locked", true)
		_player.global_position = Vector3(-110.0, 108.0, -95.0)
		_dive_velocity = Vector3(14.0, -7.5, 11.0)
		_player.velocity = _dive_velocity
		var vr := _player.get_node_or_null("VisualRoot") as Node3D
		if vr:
			vr.position.y = 0.0
			vr.rotation = Vector3(0.10, 0.78, 0.08)
		var pivot := _player.get_node_or_null("CameraPivot") as Node3D
		var arm := _player.get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D
		var cam := _player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
		if pivot:
			pivot.position = Vector3(0.0, 2.25, 0.0)
			# Ângulo 3/4 elegante mostrando a Jade segurando os tirantes, pernas dobradas, cordas e dossel
			pivot.rotation = Vector3(0.0, -2.02, 0.0)
		if arm:
			arm.spring_length = 6.2
			arm.rotation = Vector3(-0.24, 0.0, 0.0)
		if cam:
			cam.fov = 68.0
			cam.far = 4200.0
			cam.current = true
	if _parachute_anim != null and is_instance_valid(_parachute_anim):
		_parachute_anim.configure_preview_pose(-0.32, 0.14)
	elif _parachute_rig:
		_parachute_rig.visible = true
		_parachute_rig.scale = Vector3.ONE
	current_altitude_agl = 88.0
	current_speed_mps = 19.2
	_update_drop_hud()


func get_altitude_above_ground(pos: Vector3) -> float:
	var world := get_world_3d()
	if world != null:
		var space := world.direct_space_state
		if space != null:
			var from_p := Vector3(pos.x, maxf(pos.y + 4.0, 320.0), pos.z)
			var to_p := Vector3(pos.x, -50.0, pos.z)
			var q := PhysicsRayQueryParameters3D.create(from_p, to_p)
			if _has_player():
				q.exclude = [_player.get_rid()]
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				return maxf(0.0, pos.y - float((hit["position"] as Vector3).y))
	return maxf(0.0, pos.y - 6.0)


func _enter_in_plane() -> void:
	state = DropState.IN_PLANE
	if _has_player():
		_player.visible = false
		if _player.has_method("set_drop_control_locked"):
			_player.call("set_drop_control_locked", true)
	if _parachute_anim != null and is_instance_valid(_parachute_anim):
		_parachute_anim.on_enter_in_plane()
	elif _parachute_rig:
		_parachute_rig.visible = false
	if _ship_root:
		_ship_root.visible = true
	if _drop_camera:
		_drop_camera.current = true
	_begin_plane_orbit_camera()
	drop_state_changed.emit(state, get_state_name())
	_update_drop_hud()


func _update_ship_transform() -> void:
	if _ship_root == null:
		return
	var pos := route_start.lerp(route_end, clampf(flight_progress, 0.0, 1.05))
	# Gentle aerodynamic altitude swell
	pos.y += sin(flight_progress * PI) * 8.0
	_ship_root.global_position = pos
	var look_target := route_end + Vector3(0.0, sin(minf(1.0, flight_progress + 0.05) * PI) * 8.0, 0.0)
	if pos.distance_to(look_target) > 0.5:
		_ship_root.look_at(look_target, Vector3.UP)


func _get_camera_flat_basis() -> Array[Vector3]:
	if _has_player():
		var pivot := _player.get_node_or_null("CameraPivot") as Node3D
		if pivot:
			var b := pivot.global_transform.basis
			var fwd := -b.z
			fwd.y = 0.0
			fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
			var right := b.x
			right.y = 0.0
			right = right.normalized() if right.length() > 0.01 else Vector3.RIGHT
			return [fwd, right]
	return [Vector3.FORWARD, Vector3.RIGHT]


func _set_player_camera_active(spring_len: float, fov_deg: float) -> void:
	if not _has_player():
		return
	var pivot := _player.get_node_or_null("CameraPivot") as Node3D
	if pivot:
		pivot.position = Vector3(0.0, 1.38 if state == DropState.GROUNDED else 1.85, 0.0)
	var arm := _player.get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D
	if arm:
		arm.spring_length = spring_len
	var cam := _player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	if cam:
		cam.fov = fov_deg
		cam.far = 4200.0
		cam.current = true


func _ensure_dropship_visual() -> void:
	if _ship_root != null:
		return
	_ship_root = Node3D.new()
	_ship_root.name = "DropShipRoot"
	add_child(_ship_root)

	# Load sculpted Sci-Fi Drop Ship v2 (.glb: 16m x 5.32m x 18m, facing -Z)
	if ResourceLoader.exists(DROPSHIP_GLB_PATH):
		var packed := load(DROPSHIP_GLB_PATH) as PackedScene
		if packed:
			var model := packed.instantiate()
			model.name = "DropShipModel"
			if model is Node3D:
				var model3d := model as Node3D
				model3d.scale = Vector3(1.18, 1.18, 1.18)
				_ship_model = model3d
			_ship_root.add_child(model)
			if _ship_model != null:
				_apply_dropship_pbr_textures(_ship_model)
	else:
		var fallback := MeshInstance3D.new()
		fallback.name = "DropShipFallback"
		var cm := CapsuleMesh.new()
		cm.radius = 2.6
		cm.height = 18.0
		fallback.mesh = cm
		fallback.rotation_degrees.x = 90.0
		_ship_root.add_child(fallback)
		_ship_model = fallback

	# Attach dedicated DropShipThrusterVFX (twin plasma/fire flames, Mach shock rings,
	# sparks, wingtip nav strobes + contrails, ventral DropRamp + cyan bay light, flight turbulence)
	# Normalize Blender empty rotations on Thruster_L / Thruster_R so +Z points straight aft out the nozzles
	if _ship_model != null:
		for tname in ["Thruster_L", "Thruster_R"]:
			var tn := _ship_model.find_child(tname, true, false) as Node3D
			if tn != null:
				tn.rotation = Vector3.ZERO
		_thruster_vfx = DropShipThrusterVFX.new()
		_thruster_vfx.name = "DropShipThrusterVFX"
		_thruster_vfx.initial_thrust = 1.08
		_thruster_vfx.flame_length = 7.4
		_thruster_vfx.nozzle_radius = 0.88
		_thruster_vfx.enable_flight_turbulence = true
		_thruster_vfx.turbulence_rotation_deg = 1.05
		_thruster_vfx.turbulence_bob = 0.14
		_ship_root.add_child(_thruster_vfx)
		_thruster_vfx.attach_to_dropship(_ship_model)
		_thruster_vfx.set_thrust(1.08)
		_thruster_vfx.set_ramp_open(false)

	# Dramatic 3/4 rear-side chase camera framing BOTH roaring thruster flames,
	# open ventral ramp, orange/white delta wings, and Ilha Verde below
	_drop_camera = Camera3D.new()
	_drop_camera.name = "DropShipCamera"
	_drop_camera.position = Vector3(13.8, 6.6, 22.8)
	_drop_camera.fov = 62.0
	_drop_camera.near = 0.4
	_drop_camera.far = 4500.0
	_ship_root.add_child(_drop_camera)
	var cam_local_pos := Vector3(16.5, 7.6, 19.5)
	var cam_local_target := Vector3(-0.5, 1.8, 2.2)
	_drop_camera.transform = Transform3D(Basis.looking_at((cam_local_target - cam_local_pos).normalized(), Vector3.UP), cam_local_pos)


func _apply_dropship_pbr_textures(root_node: Node) -> void:
	var tex_albedo: Texture2D = load(DROPSHIP_TEX_ALBEDO) as Texture2D if ResourceLoader.exists(DROPSHIP_TEX_ALBEDO) else null
	var tex_normal: Texture2D = load(DROPSHIP_TEX_NORMAL) as Texture2D if ResourceLoader.exists(DROPSHIP_TEX_NORMAL) else null
	var tex_rough: Texture2D = load(DROPSHIP_TEX_ROUGH) as Texture2D if ResourceLoader.exists(DROPSHIP_TEX_ROUGH) else null
	var tex_emissive: Texture2D = load(DROPSHIP_TEX_EMISSIVE) as Texture2D if ResourceLoader.exists(DROPSHIP_TEX_EMISSIVE) else null
	_apply_pbr_recursive(root_node, tex_albedo, tex_normal, tex_rough, tex_emissive)


func _apply_pbr_recursive(node: Node, tex_albedo: Texture2D, tex_normal: Texture2D, tex_rough: Texture2D, tex_emissive: Texture2D) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var surf_count := mi.mesh.get_surface_count()
			for s in range(surf_count):
				var base_mat: Material = mi.get_active_material(s)
				if base_mat == null:
					base_mat = mi.mesh.surface_get_material(s)
				if base_mat == null or not (base_mat is StandardMaterial3D):
					continue
				var mat_name := base_mat.resource_name
				# Preserve orange/white tactical stripe accents and dark cockpit glass
				if mat_name == "Mat_Stripe_Orange" or mat_name == "Mat_Stripe_White" or mat_name == "Mat_Canopy_Glass":
					continue
				var mat := (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				if mat_name == "Mat_Hull_Main" or mat_name == "Mat_Hull_Dark" or mat_name == "Mat_Hull_Light" or mat_name == "Mat_Bay_Interior":
					if tex_albedo != null:
						mat.albedo_texture = tex_albedo
					if mat_name == "Mat_Hull_Main":
						mat.albedo_color = Color(1.0, 1.0, 1.0)
					elif mat_name == "Mat_Hull_Dark":
						mat.albedo_color = Color(0.76, 0.82, 0.88)
					elif mat_name == "Mat_Hull_Light":
						mat.albedo_color = Color(1.12, 1.16, 1.20)
					elif mat_name == "Mat_Bay_Interior":
						mat.albedo_color = Color(0.62, 0.78, 0.88)
					if tex_normal != null:
						mat.normal_enabled = true
						mat.normal_texture = tex_normal
						mat.normal_scale = 0.85
					if tex_rough != null:
						mat.roughness_texture = tex_rough
						mat.roughness = 0.92
					mat.uv1_triplanar = true
					mat.uv1_scale = Vector3(0.24, 0.24, 0.24)
					mi.set_surface_override_material(s, mat)
				elif mat_name == "Mat_Graphite" or mat_name == "Mat_Graphite_Dark":
					if tex_normal != null:
						mat.normal_enabled = true
						mat.normal_texture = tex_normal
						mat.normal_scale = 0.45
					if tex_rough != null:
						mat.roughness_texture = tex_rough
					mat.uv1_triplanar = true
					mat.uv1_scale = Vector3(0.32, 0.32, 0.32)
					mi.set_surface_override_material(s, mat)
				elif mat_name == "Mat_Emissive_Cyan":
					mat.emission_enabled = true
					mat.emission = Color("#2AF0FF")
					mat.emission_energy_multiplier = 4.5
					if tex_emissive != null:
						mat.emission_texture = tex_emissive
					mi.set_surface_override_material(s, mat)
	for child in node.get_children():
		_apply_pbr_recursive(child, tex_albedo, tex_normal, tex_rough, tex_emissive)


func _ensure_parachute_rig() -> void:
	if not _has_player() or _parachute_rig != null:
		return
	var parent_target := _player.get_node_or_null("VisualRoot") as Node3D
	if parent_target == null:
		parent_target = _player

	_parachute_anim = PARACHUTE_ANIM_SCRIPT.new() as Node3D
	parent_target.add_child(_parachute_anim)
	_parachute_anim.setup_for_player(parent_target)
	_parachute_rig = _parachute_anim


func _build_drop_hud() -> void:
	if _hud_root == null or _drop_hud_layer != null:
		return
	_drop_hud_layer = Control.new()
	_drop_hud_layer.name = "DropShipHUD"
	_drop_hud_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_drop_hud_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_drop_hud_layer)

	# 1. IN_PLANE Bottom-Center Jump Prompt & Jump Zone Remaining Bar
	_plane_prompt_panel = PanelContainer.new()
	_plane_prompt_panel.name = "DropJumpPromptPanel"
	_plane_prompt_panel.anchor_left = 0.30
	_plane_prompt_panel.anchor_top = 0.72
	_plane_prompt_panel.anchor_right = 0.70
	_plane_prompt_panel.anchor_bottom = 0.855
	var sb_plane := StyleBoxFlat.new()
	sb_plane.bg_color = Color(0.05, 0.11, 0.18, 0.90)
	sb_plane.border_color = Color("#16D3C9")
	sb_plane.set_border_width_all(2)
	sb_plane.set_corner_radius_all(12)
	sb_plane.content_margin_left = 16
	sb_plane.content_margin_right = 16
	sb_plane.content_margin_top = 10
	sb_plane.content_margin_bottom = 10
	_plane_prompt_panel.add_theme_stylebox_override("panel", sb_plane)
	_drop_hud_layer.add_child(_plane_prompt_panel)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 6)
	_plane_prompt_panel.add_child(pv)

	_jump_btn = Button.new()
	_jump_btn.name = "JumpFromPlaneButton"
	_jump_btn.text = "[ESPAÇO] PULAR DO AVIÃO"
	_jump_btn.custom_minimum_size = Vector2(0, 42)
	_jump_btn.add_theme_font_size_override("font_size", 17)
	NeoTheme.style_primary_button(_jump_btn, Color("#16D3C9"))
	_jump_btn.pressed.connect(jump_from_plane)
	pv.add_child(_jump_btn)

	var jz_h := HBoxContainer.new()
	jz_h.add_theme_constant_override("separation", 10)
	pv.add_child(jz_h)

	_jump_zone_lbl = Label.new()
	_jump_zone_lbl.text = "ZONA DE SALTO DISPONÍVEL • 85%"
	_jump_zone_lbl.add_theme_font_size_override("font_size", 12)
	_jump_zone_lbl.add_theme_color_override("font_color", Color("#FDE047"))
	jz_h.add_child(_jump_zone_lbl)

	_jump_zone_bar = ProgressBar.new()
	_jump_zone_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_jump_zone_bar.max_value = 100.0
	_jump_zone_bar.value = 85.0
	_jump_zone_bar.show_percentage = false
	_jump_zone_bar.custom_minimum_size = Vector2(0, 12)
	var jz_bg := StyleBoxFlat.new()
	jz_bg.bg_color = Color(0.12, 0.22, 0.32, 1.0)
	jz_bg.set_corner_radius_all(5)
	var jz_fill := StyleBoxFlat.new()
	jz_fill.bg_color = Color("#FACC15")
	jz_fill.set_corner_radius_all(5)
	_jump_zone_bar.add_theme_stylebox_override("background", jz_bg)
	_jump_zone_bar.add_theme_stylebox_override("fill", jz_fill)
	jz_h.add_child(_jump_zone_bar)

	# 2. FREEFALL / PARACHUTE Bottom-Center Action Banner
	_action_prompt_panel = PanelContainer.new()
	_action_prompt_panel.name = "DropActionPromptPanel"
	_action_prompt_panel.anchor_left = 0.31
	_action_prompt_panel.anchor_top = 0.76
	_action_prompt_panel.anchor_right = 0.69
	_action_prompt_panel.anchor_bottom = 0.825
	_action_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb_act := StyleBoxFlat.new()
	sb_act.bg_color = Color(0.05, 0.10, 0.16, 0.88)
	sb_act.border_color = Color("#38BDF8")
	sb_act.set_border_width_all(2)
	sb_act.set_corner_radius_all(10)
	sb_act.content_margin_left = 14
	sb_act.content_margin_right = 14
	sb_act.content_margin_top = 6
	sb_act.content_margin_bottom = 6
	_action_prompt_panel.add_theme_stylebox_override("panel", sb_act)
	_drop_hud_layer.add_child(_action_prompt_panel)

	_action_prompt_lbl = Label.new()
	_action_prompt_lbl.text = "[ESPAÇO] ABRIR PARAQUEDAS • WASD Direcionar"
	_action_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_action_prompt_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_action_prompt_lbl.add_theme_font_size_override("font_size", 14)
	_action_prompt_lbl.add_theme_color_override("font_color", Color("#F8FAFC"))
	_action_prompt_panel.add_child(_action_prompt_lbl)

	# 3. Right-Side Vertical Altitude & Speed Gauge (below Minimap, zero overlap!)
	_alt_gauge_panel = PanelContainer.new()
	_alt_gauge_panel.name = "AltitudeSpeedGauge"
	_alt_gauge_panel.anchor_left = 0.855
	_alt_gauge_panel.anchor_top = 0.43
	_alt_gauge_panel.anchor_right = 0.985
	_alt_gauge_panel.anchor_bottom = 0.79
	_alt_gauge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb_alt := StyleBoxFlat.new()
	sb_alt.bg_color = Color(0.04, 0.09, 0.15, 0.90)
	sb_alt.border_color = Color("#16D3C9")
	sb_alt.set_border_width_all(2)
	sb_alt.set_corner_radius_all(10)
	sb_alt.content_margin_left = 10
	sb_alt.content_margin_right = 10
	sb_alt.content_margin_top = 8
	sb_alt.content_margin_bottom = 8
	_alt_gauge_panel.add_theme_stylebox_override("panel", sb_alt)
	_drop_hud_layer.add_child(_alt_gauge_panel)

	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 6)
	_alt_gauge_panel.add_child(av)

	_state_badge_lbl = Label.new()
	_state_badge_lbl.text = "QUEDA LIVRE"
	_state_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_state_badge_lbl.add_theme_font_size_override("font_size", 12)
	_state_badge_lbl.add_theme_color_override("font_color", Color("#38BDF8"))
	av.add_child(_state_badge_lbl)

	var mid_h := HBoxContainer.new()
	mid_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_h.add_theme_constant_override("separation", 8)
	av.add_child(mid_h)

	# Vertical Altitude Track
	var track := ColorRect.new()
	track.custom_minimum_size = Vector2(22, 0)
	track.size_flags_vertical = Control.SIZE_EXPAND_FILL
	track.color = Color(0.11, 0.20, 0.30, 1.0)
	mid_h.add_child(track)

	_alt_bar_fill = ColorRect.new()
	_alt_bar_fill.anchor_left = 0.0
	_alt_bar_fill.anchor_right = 1.0
	_alt_bar_fill.anchor_top = 0.35
	_alt_bar_fill.anchor_bottom = 1.0
	_alt_bar_fill.color = Color("#16D3C9")
	track.add_child(_alt_bar_fill)

	# 75m Auto-Parachute Threshold Line (75 / 260 = 0.288 from bottom -> anchor_top = 0.71)
	var auto_line := ColorRect.new()
	auto_line.anchor_left = 0.0
	auto_line.anchor_right = 1.0
	auto_line.anchor_top = 0.705
	auto_line.anchor_bottom = 0.725
	auto_line.color = Color("#FDE047")
	track.add_child(auto_line)

	var stats_v := VBoxContainer.new()
	stats_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_v.alignment = BoxContainer.ALIGNMENT_CENTER
	stats_v.add_theme_constant_override("separation", 6)
	mid_h.add_child(stats_v)

	_alt_val_lbl = Label.new()
	_alt_val_lbl.name = "AltitudeLabel"
	_alt_val_lbl.text = "ALT:
185 m"
	_alt_val_lbl.add_theme_font_size_override("font_size", 14)
	_alt_val_lbl.add_theme_color_override("font_color", Color.WHITE)
	stats_v.add_child(_alt_val_lbl)

	_speed_val_lbl = Label.new()
	_speed_val_lbl.name = "SpeedLabel"
	_speed_val_lbl.text = "VEL:
44 m/s"
	_speed_val_lbl.add_theme_font_size_override("font_size", 13)
	_speed_val_lbl.add_theme_color_override("font_color", Color("#38BDF8"))
	stats_v.add_child(_speed_val_lbl)

	var auto_lbl := Label.new()
	auto_lbl.text = "▲ Auto: 75 m"
	auto_lbl.add_theme_font_size_override("font_size", 10)
	auto_lbl.add_theme_color_override("font_color", Color("#FDE047"))
	stats_v.add_child(auto_lbl)


	_ignore_passive_drop_hud(_drop_hud_layer)


func _update_drop_hud() -> void:
	if _drop_hud_layer == null:
		return
	var active := state != DropState.GROUNDED
	_drop_hud_layer.visible = active
	if not active:
		return

	if _plane_prompt_panel:
		_plane_prompt_panel.visible = (state == DropState.IN_PLANE)
	if _action_prompt_panel:
		_action_prompt_panel.visible = (state == DropState.FREEFALL or state == DropState.PARACHUTE)
	if _alt_gauge_panel:
		_alt_gauge_panel.visible = (state == DropState.FREEFALL or state == DropState.PARACHUTE)

	if state == DropState.IN_PLANE:
		var can_jump := flight_progress >= JUMP_START_PROGRESS and flight_progress <= AUTO_EJECT_PROGRESS
		var rem_pct := clampf((AUTO_EJECT_PROGRESS - flight_progress) / maxf(AUTO_EJECT_PROGRESS - JUMP_START_PROGRESS, 0.01), 0.0, 1.0) * 100.0
		if _jump_btn:
			_jump_btn.disabled = not can_jump
			_jump_btn.text = "[ESPAÇO] PULAR DO AVIÃO" if can_jump else "APROXIMANDO DA ILHA VERDE..."
		if _jump_zone_bar:
			_jump_zone_bar.value = rem_pct
		if _jump_zone_lbl:
			_jump_zone_lbl.text = "ZONA DE SALTO • %d%% restante" % int(round(rem_pct))

	elif state == DropState.FREEFALL:
		if _action_prompt_lbl:
			_action_prompt_lbl.text = "[ESPAÇO] ABRIR PARAQUEDAS  •  WASD Direcionar Mergulho"
		if _state_badge_lbl:
			_state_badge_lbl.text = "QUEDA LIVRE"
			_state_badge_lbl.add_theme_color_override("font_color", Color("#F97316"))

	elif state == DropState.PARACHUTE:
		if _action_prompt_lbl:
			_action_prompt_lbl.text = "PARAQUEDAS ABERTO  •  WASD Planagem  •  Pouso Seguro"
		if _state_badge_lbl:
			_state_badge_lbl.text = "PARAQUEDAS"
			_state_badge_lbl.add_theme_color_override("font_color", Color("#16D3C9"))

	if _alt_val_lbl:
		_alt_val_lbl.text = "ALT:
%d m" % int(round(current_altitude_agl))
	if _speed_val_lbl:
		_speed_val_lbl.text = "VEL:
%.0f m/s" % current_speed_mps
	if _alt_bar_fill:
		var frac := clampf(current_altitude_agl / FLIGHT_ALTITUDE, 0.0, 1.0)
		_alt_bar_fill.anchor_top = 1.0 - frac
		_alt_bar_fill.color = Color("#16D3C9") if state == DropState.PARACHUTE else Color("#38BDF8")


func _ease_out_back(x: float) -> float:
	var c1 := 1.70158
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(x - 1.0, 3.0) + c1 * pow(x - 1.0, 2.0)

# ── Câmera orbital durante avião, queda livre e paraquedas ──
const DROP_PITCH_MIN := -1.25
const DROP_PITCH_MAX := 0.65
const PLANE_ORBIT_TARGET := Vector3(0.0, 1.8, 0.0)
const PLANE_INITIAL_POS := Vector3(16.5, 7.6, 19.5)
const PLANE_ORBIT_DISTANCE := 25.0

var _drop_look_touch: int = -1
var _drop_mouse_button: int = 0
var _plane_camera_interactive: bool = false
var _plane_follow_pos: Vector3 = Vector3.ZERO
var _jump_blend_active: bool = false
var _jump_blend_t: float = 0.0
var _jump_blend_offset: Vector3 = Vector3.ZERO
var _jump_blend_fov: float = 62.0
var _landing_blend_active: bool = false
var _landing_blend_t: float = 0.0
var _landing_start_length: float = 6.4
var _landing_start_pivot: Vector3 = Vector3.ZERO
var _landing_start_fov: float = 68.0
var _skipping_camera_transition: bool = false


func _drop_camera_input_active() -> bool:
	return is_drop_active() and _has_player() and _plane_camera_interactive


func _drop_ui_contains(c: Control, pos: Vector2) -> bool:
	return Rect2(Vector2.ZERO, c.size).has_point(c.get_global_transform_with_canvas().affine_inverse() * pos)


func _drop_modal_open() -> bool:
	if get_tree().paused:
		return true
	var arena := get_parent()
	if arena != null:
		for key in ["tactical_map_overlay", "quick_backpack", "_pause_menu_overlay", "defeat_overlay"]:
			var overlay: Variant = arena.get(key)
			if overlay is Control and is_instance_valid(overlay) and (overlay as Control).is_visible_in_tree():
				return true
		if arena.get("_match_finished") == true or arena.get("is_eliminated") == true:
			return true
	var transition := get_node_or_null("/root/SceneTransition")
	if transition != null and transition.has_method("is_transitioning") and bool(transition.call("is_transitioning")):
		return true
	if transition != null:
		var tr: Variant = transition.get("_root")
		if tr is Control and (tr as Control).is_visible_in_tree():
			return true
	if _hud_root != null:
		var vp := get_viewport().get_visible_rect().size
		for child in _hud_root.get_children():
			if child is Control:
				var c := child as Control
				if c.is_visible_in_tree() and c.mouse_filter == Control.MOUSE_FILTER_STOP and c.size.x >= vp.x * 0.9 and c.size.y >= vp.y * 0.9:
					return true
	return false


func _drop_ui_reserved(node: Node, pos: Vector2, mobile: MobileTouchHUD) -> bool:
	if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree():
		return false
	if node is CanvasLayer and not (node as CanvasLayer).visible:
		return false
	if node is Control:
		var c := node as Control
		var interactive := c is BaseButton or c is Slider or c is LineEdit or c is TextEdit or c is ScrollContainer
		if c.name == "MinimapPanel":
			interactive = true
		if mobile != null:
			if c == mobile.thumbstick:
				interactive = state != DropState.IN_PLANE
			elif c == mobile.jump_btn or c == mobile.parachute_btn:
				interactive = state != DropState.PARACHUTE
			elif c is MobileTouchHUD.TouchCircleButton:
				# Botões de combate não têm ação durante a queda: arrastar sobre eles gira a câmera.
				interactive = false
		if interactive and _drop_ui_contains(c, pos):
			return true
	for child in node.get_children():
		if child is CanvasItem or child is CanvasLayer:
			if _drop_ui_reserved(child, pos, mobile):
				return true
	return false


func _can_start_drop_look(pos: Vector2) -> bool:
	if _drop_modal_open():
		return false
	var arena := get_parent()
	var mobile: MobileTouchHUD = null
	if arena != null and arena.get("mobile_touch_hud") is MobileTouchHUD:
		mobile = arena.get("mobile_touch_hud") as MobileTouchHUD
	if _hud_root != null and _drop_ui_reserved(_hud_root, pos, mobile):
		return false
	if mobile != null and (_hud_root == null or not _hud_root.is_ancestor_of(mobile)):
		if _drop_ui_reserved(mobile, pos, mobile):
			return false
	# Outras camadas de interface da arena, sem percorrer toda a geometria do mapa.
	if arena != null:
		for child in arena.get_children():
			if child is CanvasLayer and (_hud_root == null or not child.is_ancestor_of(_hud_root)):
				if _drop_ui_reserved(child, pos, mobile):
					return false
	return true


func _apply_drop_look(delta_angles: Vector2) -> void:
	if not _has_player():
		return
	var pivot := _player.get_node_or_null("CameraPivot") as Node3D
	var arm := _player.get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D
	if pivot == null or arm == null:
		return
	pivot.rotation.y = wrapf(pivot.rotation.y + delta_angles.x, -PI, PI)
	var pitch := clampf(float(_player.get("camera_pitch")) + delta_angles.y, DROP_PITCH_MIN, DROP_PITCH_MAX)
	_player.set("camera_pitch", pitch)
	arm.rotation.x = pitch
	if state == DropState.IN_PLANE:
		_update_plane_orbit_camera(0.0)


func _drop_look_angles(relative: Vector2, sensitivity: float) -> Vector2:
	var mult := 1.0
	if GraphicsSettings != null and GraphicsSettings.has_method("get_touch_sensitivity"):
		mult = float(GraphicsSettings.get_touch_sensitivity())
	return Vector2(-relative.x, -relative.y) * sensitivity * mult


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var released := event as InputEventScreenTouch
		if (not released.pressed or released.canceled) and released.index == _drop_look_touch:
			_drop_look_touch = -1
			if _drop_camera_input_active():
				get_viewport().set_input_as_handled()
			return
	elif event is InputEventMouseButton:
		var released_mouse := event as InputEventMouseButton
		if not released_mouse.pressed and released_mouse.button_index == _drop_mouse_button and released_mouse.device != InputEvent.DEVICE_ID_EMULATION:
			_drop_mouse_button = 0
			return

	if not _drop_camera_input_active():
		return

	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		if te.pressed and not te.canceled:
			if te.index == _drop_look_touch:
				_drop_look_touch = -1
			if _can_start_drop_look(te.position):
				if _drop_look_touch == -1:
					_drop_look_touch = te.index
				get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var de := event as InputEventScreenDrag
		if de.index == _drop_look_touch:
			if not _drop_modal_open():
				var touch_sens := float(_player.get("touch_look_sensitivity"))
				_apply_drop_look(_drop_look_angles(de.relative, touch_sens))
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var mb := event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
			if _drop_mouse_button == 0 and _can_start_drop_look(mb.position):
				_drop_mouse_button = mb.button_index
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		var mm := event as InputEventMouseMotion
		if _drop_mouse_button != 0 or Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
			if not _drop_modal_open():
				var mouse_sens := float(_player.get("mouse_sensitivity"))
				_apply_drop_look(_drop_look_angles(mm.relative, mouse_sens))
				get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_drop_look_touch = -1
		_drop_mouse_button = 0


func _plane_orbit_target() -> Vector3:
	var d := route_end - route_start
	var ship_yaw := atan2(-d.x, -d.z)
	return _ship_root.global_position + Basis(Vector3.UP, ship_yaw) * PLANE_ORBIT_TARGET


func _begin_plane_orbit_camera() -> void:
	if _drop_camera == null or _ship_root == null or not _has_player():
		return
	_landing_blend_active = false
	_jump_blend_active = false
	_plane_camera_interactive = true
	var previous := int(_player.get("_cam_touch_idx"))
	if previous != -1:
		_drop_look_touch = previous
	_player.set("_cam_touch_idx", -1)

	var d := route_end - route_start
	var ship_yaw := atan2(-d.x, -d.z)
	var initial_forward := (PLANE_ORBIT_TARGET - PLANE_INITIAL_POS).normalized()
	var yaw := wrapf(ship_yaw + atan2(-initial_forward.x, -initial_forward.z), -PI, PI)
	var pitch := asin(initial_forward.y)
	var pivot := _player.get_node("CameraPivot") as Node3D
	var arm := _player.get_node("CameraPivot/SpringArm3D") as SpringArm3D
	pivot.rotation = Vector3(0.0, wrapf(yaw - _player.global_rotation.y, -PI, PI), 0.0)
	_player.set("camera_pitch", pitch)
	arm.rotation.x = pitch

	_drop_camera.top_level = true
	_drop_camera.fov = 62.0
	_plane_follow_pos = _plane_orbit_target()
	_update_plane_orbit_camera(0.0)
	_drop_camera.current = true

	# O joystick não deve continuar acumulando movimento ao sair do avião.
	var arena := get_parent()
	if arena != null and arena.get("mobile_touch_hud") is MobileTouchHUD:
		var mobile := arena.get("mobile_touch_hud") as MobileTouchHUD
		mobile.release_all_inputs()
		_player.call("set_touch_move", Vector2.ZERO)


func _update_plane_orbit_camera(delta: float) -> void:
	if not _plane_camera_interactive or _drop_camera == null or _ship_root == null or not _has_player():
		return
	var target := _plane_orbit_target()
	# A trajetória do avião já é contínua; acompanhar sua posição evita atraso fixo.
	_plane_follow_pos = target
	var pivot := _player.get_node("CameraPivot") as Node3D
	var orientation := Basis.from_euler(Vector3(float(_player.get("camera_pitch")), pivot.global_rotation.y, 0.0), EULER_ORDER_YXZ)
	_drop_camera.global_transform = Transform3D(orientation, _plane_follow_pos + orientation.z * PLANE_ORBIT_DISTANCE)


func _begin_jump_camera_blend() -> void:
	if not _plane_camera_interactive or _drop_camera == null or not _has_player():
		return
	_jump_blend_offset = _drop_camera.global_position - _player.global_position
	_jump_blend_fov = _drop_camera.fov
	_jump_blend_t = 0.0
	_jump_blend_active = true
	_drop_camera.current = true


func _finish_jump_camera_blend() -> void:
	if not _jump_blend_active:
		return
	_jump_blend_active = false
	if _has_player():
		var cam := _player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
		if cam != null:
			cam.current = true


func _end_drop_camera_input(transfer_touch: bool) -> void:
	_finish_jump_camera_blend()
	if _has_player():
		_player.set("_cam_touch_idx", _drop_look_touch if transfer_touch else -1)
	_drop_look_touch = -1
	_drop_mouse_button = 0
	_plane_camera_interactive = false


func _begin_landing_camera_blend(length: float, pivot_pos: Vector3, fov: float) -> void:
	_landing_start_length = length
	_landing_start_pivot = pivot_pos
	_landing_start_fov = fov
	_landing_blend_t = 0.0
	_landing_blend_active = true
	var pivot := _player.get_node("CameraPivot") as Node3D
	var arm := _player.get_node("CameraPivot/SpringArm3D") as SpringArm3D
	var cam := _player.get_node("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	pivot.position = pivot_pos
	arm.spring_length = length
	cam.fov = fov


func _process(delta: float) -> void:
	if _plane_camera_interactive and not warmup_paused:
		if state == DropState.IN_PLANE:
			_update_plane_orbit_camera(delta)
		elif _jump_blend_active and _has_player():
			_jump_blend_t = minf(1.0, _jump_blend_t + delta / 0.45)
			var t := smoothstep(0.0, 1.0, _jump_blend_t)
			var cam := _player.get_node("CameraPivot/SpringArm3D/Camera3D") as Camera3D
			var pivot := _player.get_node("CameraPivot") as Node3D
			var start_vector := _player.global_position + _jump_blend_offset - pivot.global_position
			var end_vector := cam.global_position - pivot.global_position
			var start_dir := start_vector.normalized()
			var end_dir := end_vector.normalized()
			if start_vector.length() > 0.01 and end_vector.length() > 0.01 and start_dir.dot(end_dir) > -0.98:
				var direction := start_dir.slerp(end_dir, t)
				_drop_camera.global_position = pivot.global_position + direction * lerpf(start_vector.length(), end_vector.length(), t)
			else:
				_drop_camera.global_position = pivot.global_position + start_vector.lerp(end_vector, t)
			_drop_camera.global_basis = cam.global_basis.orthonormalized()
			_drop_camera.fov = lerpf(_jump_blend_fov, cam.fov, t)
			if _jump_blend_t >= 1.0:
				_finish_jump_camera_blend()


	if _landing_blend_active and _has_player():
		_landing_blend_t = minf(1.0, _landing_blend_t + delta / 0.65)
		var t := smoothstep(0.0, 1.0, _landing_blend_t)
		var pivot := _player.get_node("CameraPivot") as Node3D
		var arm := _player.get_node("CameraPivot/SpringArm3D") as SpringArm3D
		var cam := _player.get_node("CameraPivot/SpringArm3D/Camera3D") as Camera3D
		var target_fov := float(_player.get("base_fov"))
		pivot.position = _landing_start_pivot.lerp(Vector3(0.0, 1.38, 0.0), t)
		arm.spring_length = lerpf(_landing_start_length, 4.2, t)
		if not bool(_player.get("is_ads")):
			cam.fov = lerpf(_landing_start_fov, target_fov, t)
		# Preserva o olhar do jogador; só corrige suavemente inclinações extremas de queda.
		var pitch := float(_player.get("camera_pitch"))
		var normal_pitch := clampf(pitch, -0.85, 0.55)
		if not is_equal_approx(pitch, normal_pitch):
			var corrected := normal_pitch if _landing_blend_t >= 1.0 else lerpf(pitch, normal_pitch, clampf(delta * 8.0, 0.0, 1.0))
			_player.set("camera_pitch", corrected)
			arm.rotation.x = corrected
		if _landing_blend_t >= 1.0:
			_landing_blend_active = false


func _ignore_passive_drop_hud(node: Node) -> void:
	if node is BaseButton:
		return
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_passive_drop_hud(child)
