extends CharacterBody3D
## Controlador 3D da Jade (Paramédica Aventureira) com movimentação estilo Farlight 84 clássico
## e sistema completo de Combate Battle Royale (Escudo, 2 slots de arma, consumível, ADS e recarga).

signal hud_updated(state: Dictionary)
signal shot_fired(origin: Vector3, direction: Vector3)
signal weapon_fired(origin: Vector3, direction: Vector3, weapon: Dictionary)
signal loadout_updated(state: Dictionary)
signal pickup_requested()
signal consumable_used(item_name: String, hp_gain: int, shield_gain: int)
signal unique_ability_triggered(char_id: String, ability_name: String, info: Dictionary)
signal radar_pulse_triggered(origin: Vector3, radius: float, duration: float)
signal player_eliminated()
signal damage_taken_from(attacker_pos: Vector3, amount: int)

@export_group("Movimento")
@export var move_speed: float = 7.2
@export var jump_velocity: float = 6.8
@export var gravity_force: float = 19.0
@export var rotation_speed: float = 12.0
@export var mouse_sensitivity: float = 0.0028

@export_group("Jetpack (Farlight 84 Clássico)")
@export var max_jetpack_charges: int = 2
@export var jetpack_recharge_time: float = 3.0
@export var jetpack_horizontal_boost: float = 17.5
@export var jetpack_vertical_boost: float = 9.2
@export var jetpack_dash_duration: float = 0.34

@export_group("Habilidades da Jade")
@export var max_hp: int = 100
@export var max_shield: float = 100.0
@export var heal_amount: int = 20
@export var heal_cooldown_time: float = 25.0
@export var roll_speed: float = 13.5
@export var roll_duration: float = 0.40
@export var roll_cooldown_time: float = 3.2

@onready var visual_root: Node3D = $VisualRoot
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var jetpack_vfx: GPUParticles3D = $VisualRoot/JetpackVFX
@onready var heal_vfx: MeshInstance3D = $VisualRoot/HealPulse
@onready var stylized_vfx: Node3D = get_node_or_null("VisualRoot/StylizedVFX") as Node3D

var hp: int = 100
var shield: float = 50.0
var jetpack_charges: int = 2
var jetpack_recharge_timer: float = 0.0
var jetpack_dash_timer: float = 0.0
var jetpack_dash_dir: Vector3 = Vector3.ZERO

var heal_cooldown: float = 0.0
var heal_anim_timer: float = 0.0
var heals_used: int = 0

var roll_timer: float = 0.0
var roll_cooldown: float = 0.0
var roll_dir: Vector3 = Vector3.ZERO

# Loadout de Combate: 2 slots de armas + 1 slot de consumível
var weapon_slots: Array[Dictionary] = []
var active_slot: int = 0
var last_equipped_slot: int = 0
var is_weapon_holstered: bool = false
var consumable_slot: Dictionary = {}
var fire_cooldown: float = 0.0
var reload_timer: float = 0.0
var is_reloading: bool = false
var is_ads: bool = false
var base_fov: float = 75.0

var camera_pitch: float = -0.22
var anim_player: AnimationPlayer = null
var current_anim: String = ""
var _footstep_timer: float = 0.0
var _jetpack_sfx_cd: float = 0.0
var _mp_sync_accum: float = 0.0
var drop_control_locked: bool = false
var _drop_camera_owner: Node = null

func set_drop_camera_owner(owner_node: Node) -> void:
	_drop_camera_owner = owner_node

func _drop_camera_handles_look() -> bool:
	return _drop_camera_owner != null and is_instance_valid(_drop_camera_owner) and bool(_drop_camera_owner.call("_drop_camera_input_active"))
var _touch_move_vec: Vector2 = Vector2.ZERO
var _cam_touch_idx: int = -1
@export var touch_look_sensitivity: float = 0.0055
var _touch_firing: bool = false
var _touch_ads: bool = false
var _touch_jump_queued: bool = false

## Blending suave entre os 20 clipes da Heroína Base v3 (locomoção, combate, slide e voo).
const LOOP_ANIMS: Array[String] = [
	"Idle", "Walk", "Run", "Sprint", "Fall",
	"Crouch_Idle", "Crouch_Walk",
	"Rifle_Idle", "Rifle_Run", "Revive",
	"Skydive_Freefall", "Jetpack_Hover", "Jetpack_Fly_Fwd",
]
const ONESHOT_ANIMS: Array[String] = [
	"Jump", "Roll", "Slide", "Rifle_Fire", "Rifle_Reload", "Heal", "Jetpack_Dash_Air",
]
const BLEND_DEFAULT: float = 0.14
const BLEND_LOCOMOTION: float = 0.18
const BLEND_ACTION_IN: float = 0.08
const BLEND_ACTION_OUT: float = 0.20
const BLEND_AIR: float = 0.14

const CAPSULE_STAND_HEIGHT: float = 1.56
const CAPSULE_STAND_Y: float = 0.78
const CAPSULE_CROUCH_HEIGHT: float = 0.98
const CAPSULE_CROUCH_Y: float = 0.49
const SLIDE_SPEED: float = 12.8
const SLIDE_DURATION: float = 0.62
const SLIDE_COOLDOWN_TIME: float = 1.05
const COYOTE_TIME: float = 0.12
const JUMP_BUFFER_TIME: float = 0.12
const GROUND_ACCEL: float = 28.0
const GROUND_DECEL: float = 34.0
const AIR_CONTROL: float = 13.0
const UNARMED_SPEED_MULT: float = 1.12


func _ready() -> void:
	hp = max_hp
	shield = 50.0
	jetpack_charges = max_jetpack_charges
	if GraphicsSettings != null:
		base_fov = clampf(float(GraphicsSettings.camera_fov), 60.0, 105.0)
	if camera != null:
		camera.fov = base_fov
	_init_default_loadout()
	_setup_heroina_rig()
	_find_animation_player(visual_root)
	_configure_animations()
	_play_anim("Idle")
	if anim_player != null and not anim_player.animation_finished.is_connected(_on_animation_finished):
		anim_player.animation_finished.connect(_on_animation_finished)
	if heal_vfx:
		heal_vfx.visible = false
	_set_jetpack_vfx(false)
	_setup_equipped_jetpack()
	_sync_active_weapon_visual()
	_emit_hud()
	_emit_loadout()


## Rig, animações (20 clipes), física de cabelo/saia e VFX da Heroína Base v3.
var _hair_physics: HeroinaHairPhysics = null
var _heroina_vfx: HeroinaVFX = null
var _equipped_jetpack: Node3D = null
var _jetpack_thruster_vfx: JetpackThrusterVFX = null
var _weapon_socket: Node3D = null
var _weapon_bone_attach: BoneAttachment3D = null
var _weapon_visual: Node3D = null
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _slide_jump_boost_timer: float = 0.0
var _slide_jump_dir: Vector3 = Vector3.ZERO
var _weapon_animator: WeaponAnimator = null
var _current_weapon_model_path: String = ""
var is_crouching: bool = false
var slide_timer: float = 0.0
var slide_cooldown: float = 0.0
var slide_dir: Vector3 = Vector3.ZERO
var jetpack_flight_timer: float = 0.0
var fire_anim_timer: float = 0.0
var revive_anim_timer: float = 0.0
var _combat_stance_timer: float = 0.0
var _c_key_held: bool = false
var _equipped_char_id: String = "char_ayla"
var unique_ability_cooldown: float = 0.0
var unique_ability_max_cd: float = 18.0
var unique_ability_active_timer: float = 0.0
var _ayla_passive_boost_timer: float = 0.0
var _sprint_turbo_timer: float = 0.0
var _sora_was_jetpacking: bool = false
var _nyx_eclipse_dash_timer: float = 0.0
var _nyx_eclipse_dash_dir: Vector3 = Vector3.ZERO
var _nyx_invuln_timer: float = 0.0
var _nyx_damage_buff_timer: float = 0.0
@onready var _collision_shape: CollisionShape3D = get_node_or_null("CollisionShape3D") as CollisionShape3D


func _setup_heroina_rig() -> void:
	if visual_root == null:
		return
	var model := visual_root.get_node_or_null("JadeModel") as Node3D
	if model == null:
		model = visual_root
	HeroinaAnimationLoader.attach_to_heroina(model)
	var skel := model.find_child("GeneralSkeleton", true, false) as Skeleton3D
	if skel == null:
		skel = model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		var hair := HeroinaHairPhysics.new()
		hair.name = "HeroinaHairPhysics"
		hair.animate_skirt = true
		hair.wind_strength = 0.20
		model.add_child(hair)
		hair.attach_to_skeleton(skel)
		_hair_physics = hair
	var hvfx := HeroinaVFX.new()
	hvfx.name = "PlayerHeroinaVFX"
	model.add_child(hvfx)
	hvfx.bind_character(model)
	_heroina_vfx = hvfx
	var inv_mgr := get_node_or_null("/root/InventoryManager")
	var cid := "char_ayla"
	if inv_mgr != null and inv_mgr.has_method("get_equipped_character_id"):
		cid = str(inv_mgr.call("get_equipped_character_id"))
	_equipped_char_id = cid
	var ab := HeroinaSkinApplier.get_character_ability(cid)
	unique_ability_max_cd = float(ab.get("active_cd", 18.0))
	HeroinaSkinApplier.apply_character_skin(model, cid)


func _apply_capsule_stance(low: bool) -> void:
	if _collision_shape == null:
		return
	var cap := _collision_shape.shape as CapsuleShape3D
	if cap == null:
		return
	cap.height = CAPSULE_CROUCH_HEIGHT if low else CAPSULE_STAND_HEIGHT
	_collision_shape.position.y = CAPSULE_CROUCH_Y if low else CAPSULE_STAND_Y


func _init_default_loadout() -> void:
	weapon_slots = [
		{},
		{},
	]
	active_slot = -1
	last_equipped_slot = -1
	is_weapon_holstered = true
	consumable_slot = WeaponCatalog.create_consumable_instance("medkit", 1)
	is_reloading = false
	reload_timer = 0.0
	fire_cooldown = 0.0


func _find_animation_player(node: Node) -> void:
	if node is AnimationPlayer:
		anim_player = node
		return
	for child in node.get_children():
		_find_animation_player(child)
		if anim_player != null:
			return


func _configure_animations() -> void:
	if anim_player == null:
		return
	for loop_name in LOOP_ANIMS:
		if anim_player.has_animation(loop_name):
			var anim := anim_player.get_animation(loop_name)
			if anim:
				anim.loop_mode = Animation.LOOP_LINEAR
	for shot_name in ONESHOT_ANIMS:
		if anim_player.has_animation(shot_name):
			var shot := anim_player.get_animation(shot_name)
			if shot:
				shot.loop_mode = Animation.LOOP_NONE
	_configure_blend_times()


func _configure_blend_times() -> void:
	var names: Array[String] = []
	for n in LOOP_ANIMS + ONESHOT_ANIMS:
		if anim_player.has_animation(n):
			names.append(n)
	for from_anim in names:
		for to_anim in names:
			if from_anim == to_anim:
				continue
			anim_player.set_blend_time(from_anim, to_anim, _blend_time_for(from_anim, to_anim))


func _blend_time_for(from_anim: String, to_anim: String) -> float:
	if to_anim in ["Jetpack_Dash_Air", "Roll", "Slide", "Heal", "Rifle_Fire", "Rifle_Reload"]:
		return BLEND_ACTION_IN
	if from_anim in ["Jetpack_Dash_Air", "Roll", "Slide", "Heal", "Rifle_Fire", "Rifle_Reload"]:
		return BLEND_ACTION_OUT
	if from_anim in ["Jump", "Fall", "Skydive_Freefall", "Jetpack_Hover", "Jetpack_Fly_Fwd"] or to_anim in ["Jump", "Fall", "Skydive_Freefall", "Jetpack_Hover", "Jetpack_Fly_Fwd"]:
		return BLEND_AIR
	if from_anim in LOOP_ANIMS and to_anim in LOOP_ANIMS:
		return BLEND_LOCOMOTION
	return BLEND_DEFAULT


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and _cam_touch_idx != -1:
		var te := event as InputEventScreenTouch
		if (not te.pressed or te.canceled) and te.index == _cam_touch_idx:
			_cam_touch_idx = -1


func _unhandled_input(event: InputEvent) -> void:
	# Durante a queda, DropShipSystem recebe os toques antes dos painéis da HUD.
	if _drop_camera_handles_look() and (event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouseMotion):
		return
	# Controle nativo de câmera por toque (Android/Mobile) — funciona em multitouch junto com o joystick esquerdo
	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		if te.pressed and not te.canceled and _cam_touch_idx == -1:
			var vp_sz := get_viewport().get_visible_rect().size
			var in_left_stick_zone := te.position.x < vp_sz.x * 0.28 and te.position.y > vp_sz.y * 0.52
			if not in_left_stick_zone:
				_cam_touch_idx = te.index
		elif (not te.pressed or te.canceled) and te.index == _cam_touch_idx:
			_cam_touch_idx = -1
		return
	elif event is InputEventScreenDrag:
		var de := event as InputEventScreenDrag
		if de.index == _cam_touch_idx:
			var sens_mult := GraphicsSettings.get_touch_sensitivity() if GraphicsSettings and GraphicsSettings.has_method("get_touch_sensitivity") else 1.0
			var ads_mult := GraphicsSettings.get_ads_sensitivity() if GraphicsSettings and GraphicsSettings.has_method("get_ads_sensitivity") else 0.65
			var t_sens := touch_look_sensitivity * sens_mult * (ads_mult if is_ads else 1.0)
			camera_pivot.rotate_y(-de.relative.x * t_sens)
			camera_pitch = clampf(camera_pitch - de.relative.y * t_sens, -0.85, 0.55)
			spring_arm.rotation.x = camera_pitch
		return

	if drop_control_locked:
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED and event.device != InputEvent.DEVICE_ID_EMULATION:
		var sens_mult := GraphicsSettings.get_touch_sensitivity() if GraphicsSettings and GraphicsSettings.has_method("get_touch_sensitivity") else 1.0
		var ads_mult := GraphicsSettings.get_ads_sensitivity() if GraphicsSettings and GraphicsSettings.has_method("get_ads_sensitivity") else 0.65
		var sens := mouse_sensitivity * sens_mult * (ads_mult if is_ads else 1.0)
		camera_pivot.rotate_y(-event.relative.x * sens)
		camera_pitch = clampf(camera_pitch - event.relative.y * sens, -0.85, 0.55)
		spring_arm.rotation.x = camera_pitch
	elif event.is_action_pressed("fire"):
		if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
			fire_active_weapon()
	elif event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_1:
			switch_weapon(0)
		elif kc == KEY_2:
			switch_weapon(1)
		elif kc == KEY_3:
			use_consumable()
		elif kc == KEY_F:
			pickup_requested.emit()
		elif kc == KEY_R:
			start_reload()
		elif kc == KEY_V:
			trigger_unique_ability()


func set_drop_control_locked(locked: bool) -> void:
	drop_control_locked = locked
	if locked:
		velocity = Vector3.ZERO
		is_ads = false
		_touch_firing = false
		_touch_ads = false


func set_touch_move(vec: Vector2) -> void:
	_touch_move_vec = vec.limit_length(1.0)


func set_touch_fire(active: bool) -> void:
	_touch_firing = active
	if active and not drop_control_locked:
		fire_active_weapon()


func set_touch_ads(active: bool) -> void:
	_touch_ads = active


func trigger_touch_action(action_name: String) -> void:
	if drop_control_locked:
		return
	match action_name:
		"jump":
			_touch_jump_queued = true
		"reload":
			start_reload()
		"jetpack":
			trigger_jetpack()
		"heal":
			trigger_heal()
		"roll":
			trigger_roll()
		"pickup":
			pickup_requested.emit()
		"crouch":
			trigger_crouch_or_slide()
		"revive":
			revive_anim_timer = 1.25
			_play_anim("Revive", true)
			trigger_heal()
		"ads":
			_touch_ads = not _touch_ads
		"weapon_1":
			switch_weapon(0)
		"weapon_2":
			switch_weapon(1)
		"consumable":
			use_consumable()
		"unique_ability":
			trigger_unique_ability()


func _physics_process(delta: float) -> void:
	if drop_control_locked:
		return
	_update_timers(delta)
	_update_combat(delta)
	_handle_abilities()

	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if _touch_move_vec.length() > 0.05:
		input_vec = _touch_move_vec
	var cam_basis := camera_pivot.global_transform.basis
	var forward := -cam_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := cam_basis.x
	right.y = 0.0
	right = right.normalized()
	var move_dir := (right * input_vec.x + forward * (-input_vec.y)).normalized()
	_update_jetpack_thruster_mode()
	_tick_multiplayer_sync(delta)

	# Coyote Time & Jump Buffering (resposta imediata estilo Farlight 84)
	if is_on_floor():
		_coyote_timer = COYOTE_TIME
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
	if Input.is_action_just_pressed("jump") or _touch_jump_queued:
		_jump_buffer_timer = JUMP_BUFFER_TIME
		_touch_jump_queued = false
	else:
		_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)
	if _slide_jump_boost_timer > 0.0:
		_slide_jump_boost_timer = maxf(0.0, _slide_jump_boost_timer - delta)
		if is_on_floor() and velocity.y <= 0.0:
			_slide_jump_boost_timer = 0.0

	if _nyx_eclipse_dash_timer > 0.0:
		velocity.x = _nyx_eclipse_dash_dir.x * 46.0
		velocity.z = _nyx_eclipse_dash_dir.z * 46.0
		velocity.y = maxf(velocity.y, 0.5)
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, atan2(_nyx_eclipse_dash_dir.x, _nyx_eclipse_dash_dir.z), rotation_speed * 2.2 * delta)
	elif jetpack_dash_timer > 0.0:
		var jp_dir := jetpack_dash_dir
		if move_dir.length() > 0.1:
			jp_dir = jp_dir.lerp(move_dir, delta * 4.5).normalized()
			jetpack_dash_dir = jp_dir
		velocity.x = jp_dir.x * jetpack_horizontal_boost
		velocity.z = jp_dir.z * jetpack_horizontal_boost
		velocity.y = lerpf(velocity.y, 1.8, delta * 4.0)
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, atan2(jp_dir.x, jp_dir.z), rotation_speed * 1.4 * delta)
	elif slide_timer > 0.0:
		# Combo Slide-Jump: pular no meio/final do Slide cancela em salto com impulso mantido!
		if _jump_buffer_timer > 0.0 and (_coyote_timer > 0.0 or is_on_floor()):
			_jump_buffer_timer = 0.0
			_coyote_timer = 0.0
			slide_timer = 0.0
			_apply_capsule_stance(false)
			velocity.y = jump_velocity * 1.08
			_slide_jump_boost_timer = 0.44
			_slide_jump_dir = slide_dir
			velocity.x = slide_dir.x * (SLIDE_SPEED * 0.92)
			velocity.z = slide_dir.z * (SLIDE_SPEED * 0.92)
			_play_anim("Jump", true)
		else:
			var t_ratio := clampf(slide_timer / SLIDE_DURATION, 0.0, 1.0)
			var cur_slide_spd := lerpf(move_speed * 0.72, SLIDE_SPEED, t_ratio)
			velocity.x = slide_dir.x * cur_slide_spd
			velocity.z = slide_dir.z * cur_slide_spd
			if not is_on_floor():
				velocity.y -= gravity_force * delta
			visual_root.rotation.y = lerp_angle(visual_root.rotation.y, atan2(slide_dir.x, slide_dir.z), rotation_speed * 1.3 * delta)
	elif roll_timer > 0.0:
		velocity.x = roll_dir.x * roll_speed
		velocity.z = roll_dir.z * roll_speed
		if not is_on_floor():
			velocity.y -= gravity_force * delta
	else:
		if not is_on_floor():
			velocity.y -= gravity_force * delta
		if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0:
			_jump_buffer_timer = 0.0
			_coyote_timer = 0.0
			if is_crouching:
				is_crouching = false
				_apply_capsule_stance(false)
			velocity.y = jump_velocity
			_play_anim("Jump", true)

		var sprinting := (not is_crouching and not is_ads and (input_vec.length() > 0.85 or Input.is_key_pressed(KEY_SHIFT)))
		var eff_speed := move_speed
		if is_crouching:
			eff_speed *= (0.58 * 1.12) if _equipped_char_id == "char_kira" else 0.58
		elif is_ads:
			eff_speed *= 0.72
		elif sprinting:
			eff_speed *= 1.18
		if is_weapon_holstered:
			eff_speed *= UNARMED_SPEED_MULT
		if _sprint_turbo_timer > 0.0:
			eff_speed *= 1.35

		var horiz_accel := GROUND_ACCEL if is_on_floor() else (16.5 if jetpack_flight_timer > 0.0 else AIR_CONTROL)
		var horiz_decel := GROUND_DECEL if is_on_floor() else 6.0
		if _slide_jump_boost_timer > 0.0:
			var boost_spd := maxf(eff_speed * 1.15, SLIDE_SPEED * 0.86)
			var air_dir := (_slide_jump_dir.lerp(move_dir, 0.35) if move_dir.length() > 0.05 else _slide_jump_dir).normalized()
			velocity.x = move_toward(velocity.x, air_dir.x * boost_spd, 20.0 * delta)
			velocity.z = move_toward(velocity.z, air_dir.z * boost_spd, 20.0 * delta)
			visual_root.rotation.y = lerp_angle(visual_root.rotation.y, atan2(air_dir.x, air_dir.z), rotation_speed * 1.2 * delta)
		elif move_dir.length() > 0.05:
			velocity.x = move_toward(velocity.x, move_dir.x * eff_speed, horiz_accel * delta)
			velocity.z = move_toward(velocity.z, move_dir.z * eff_speed, horiz_accel * delta)
			var target_yaw := atan2(move_dir.x, move_dir.z)
			visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_yaw, (rotation_speed * 1.35) * delta)
		else:
			velocity.x = move_toward(velocity.x, 0.0, horiz_decel * delta)
			velocity.z = move_toward(velocity.z, 0.0, horiz_decel * delta)

	move_and_slide()
	if _hair_physics != null and is_instance_valid(_hair_physics):
		_hair_physics.external_velocity = -velocity * 0.16
	_update_animation(move_dir, input_vec.length())


func _update_combat(delta: float) -> void:
	if fire_cooldown > 0.0:
		fire_cooldown = maxf(0.0, fire_cooldown - delta)

	if is_reloading:
		reload_timer -= delta
		if reload_timer <= 0.0:
			_finish_reload()
		else:
			_emit_loadout()

	# Full-auto firing while holding LMB or Touch Fire
	var w := get_active_weapon()
	if not w.is_empty() and bool(w.get("auto", false)):
		if _touch_firing or (Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED and Input.is_action_pressed("fire")):
			fire_active_weapon()

	# Smooth ADS zoom (RMB or Touch ADS toggle)
	is_ads = _touch_ads or (Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED and Input.is_action_pressed("aim"))
	if GraphicsSettings != null:
		base_fov = clampf(float(GraphicsSettings.camera_fov), 60.0, 105.0)
	if camera != null:
		var ads_target := clampf(base_fov - 22.0, 42.0, float(w.get("ads_fov", 55.0)))
		var target_fov := ads_target if (is_ads and not w.is_empty()) else base_fov
		if not is_ads and (_sprint_turbo_timer > 0.0 or _nyx_eclipse_dash_timer > 0.0 or jetpack_dash_timer > 0.0):
			target_fov = minf(115.0, target_fov + 8.0)
		camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 12.0, 0.0, 1.0))


func _update_timers(delta: float) -> void:
	var dirty := false

	if _ayla_passive_boost_timer > 0.0:
		_ayla_passive_boost_timer = maxf(0.0, _ayla_passive_boost_timer - delta)
	if unique_ability_cooldown > 0.0:
		unique_ability_cooldown = maxf(0.0, unique_ability_cooldown - delta)
		dirty = true
	if unique_ability_active_timer > 0.0:
		unique_ability_active_timer = maxf(0.0, unique_ability_active_timer - delta)
		dirty = true
	if _sprint_turbo_timer > 0.0:
		_sprint_turbo_timer = maxf(0.0, _sprint_turbo_timer - delta)
	if _nyx_eclipse_dash_timer > 0.0:
		_nyx_eclipse_dash_timer = maxf(0.0, _nyx_eclipse_dash_timer - delta)
	if _nyx_invuln_timer > 0.0:
		_nyx_invuln_timer = maxf(0.0, _nyx_invuln_timer - delta)
	if _nyx_damage_buff_timer > 0.0:
		_nyx_damage_buff_timer = maxf(0.0, _nyx_damage_buff_timer - delta)
	if _sora_was_jetpacking and is_on_floor() and jetpack_dash_timer <= 0.0:
		_sora_was_jetpacking = false
		if _equipped_char_id == "char_sora":
			add_shield(10.0)
			dirty = true

	if jetpack_charges < max_jetpack_charges:
		var jp_rate := 1.15 if (_equipped_char_id == "char_ayla" and _ayla_passive_boost_timer > 0.0) else 1.0
		jetpack_recharge_timer -= delta * jp_rate
		dirty = true
		if jetpack_recharge_timer <= 0.0:
			jetpack_charges += 1
			jetpack_recharge_timer = jetpack_recharge_time if jetpack_charges < max_jetpack_charges else 0.0

	if jetpack_dash_timer > 0.0:
		jetpack_dash_timer = maxf(0.0, jetpack_dash_timer - delta)
		if jetpack_vfx:
			jetpack_vfx.emitting = jetpack_dash_timer > 0.0
		if jetpack_dash_timer <= 0.0:
			_set_jetpack_vfx(false)

	if heal_cooldown > 0.0:
		heal_cooldown = maxf(0.0, heal_cooldown - delta)
		dirty = true

	if heal_anim_timer > 0.0:
		heal_anim_timer = maxf(0.0, heal_anim_timer - delta)
		if heal_vfx:
			heal_vfx.visible = heal_anim_timer > 0.0
			var pulse_scale := 1.0 + (0.7 - heal_anim_timer) * 1.4
			heal_vfx.scale = Vector3(pulse_scale, 1.0, pulse_scale)

	if roll_timer > 0.0:
		roll_timer = maxf(0.0, roll_timer - delta)

	if roll_cooldown > 0.0:
		roll_cooldown = maxf(0.0, roll_cooldown - delta)
		dirty = true

	if slide_timer > 0.0:
		slide_timer = maxf(0.0, slide_timer - delta)
		if slide_timer <= 0.0 and not is_crouching:
			_apply_capsule_stance(false)
	if slide_cooldown > 0.0:
		slide_cooldown = maxf(0.0, slide_cooldown - delta)
	if jetpack_flight_timer > 0.0:
		if is_on_floor():
			jetpack_flight_timer = 0.0
		else:
			jetpack_flight_timer = maxf(0.0, jetpack_flight_timer - delta)
	if fire_anim_timer > 0.0:
		fire_anim_timer = maxf(0.0, fire_anim_timer - delta)
	if revive_anim_timer > 0.0:
		revive_anim_timer = maxf(0.0, revive_anim_timer - delta)
	if _combat_stance_timer > 0.0:
		_combat_stance_timer = maxf(0.0, _combat_stance_timer - delta)

	if dirty:
		_emit_hud()


func _handle_abilities() -> void:
	if Input.is_action_just_pressed("jetpack"):
		trigger_jetpack()
	if Input.is_action_just_pressed("heal"):
		trigger_heal()
	if Input.is_action_just_pressed("roll"):
		trigger_roll()
	if Input.is_key_pressed(KEY_C) and not _c_key_held:
		_c_key_held = true
		trigger_crouch_or_slide()
	elif not Input.is_key_pressed(KEY_C):
		_c_key_held = false


func trigger_jetpack() -> void:
	if jetpack_charges <= 0:
		return
	jetpack_charges -= 1
	if jetpack_recharge_timer <= 0.0:
		jetpack_recharge_timer = jetpack_recharge_time

	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if _touch_move_vec.length() > 0.05:
		input_vec = _touch_move_vec
	var cam_basis := camera_pivot.global_transform.basis
	var forward := -cam_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := cam_basis.x
	right.y = 0.0
	right = right.normalized()

	var dash := (right * input_vec.x + forward * (-input_vec.y)).normalized()
	if dash.length() < 0.1:
		dash = forward
	jetpack_dash_dir = dash
	var jp_dur_mult := 1.20 if _equipped_char_id == "char_sora" else 1.0
	jetpack_dash_timer = jetpack_dash_duration * jp_dur_mult
	_sora_was_jetpacking = true
	velocity.y = jetpack_vertical_boost
	visual_root.rotation.y = atan2(dash.x, dash.z)
	if jetpack_vfx:
		jetpack_vfx.emitting = true
	if stylized_vfx and stylized_vfx.has_method("trigger_dash_burst"):
		stylized_vfx.call("trigger_dash_burst")
	if _jetpack_thruster_vfx != null and is_instance_valid(_jetpack_thruster_vfx):
		_jetpack_thruster_vfx.set_mode("dash")
		_jetpack_thruster_vfx.trigger_dash_burst(dash)
	var inv_mgr := get_node_or_null("/root/InventoryManager")
	if inv_mgr != null and inv_mgr.has_method("record_mission_progress"):
		inv_mgr.call("record_mission_progress", "dm_jetpack_uses", 1)
	jetpack_flight_timer = 1.05
	if _heroina_vfx != null and is_instance_valid(_heroina_vfx):
		_heroina_vfx.trigger_dash(0.45)
	if SoundManager:
		SoundManager.play_sfx("jetpack_dash", 0.05)
	_play_anim("Jetpack_Dash_Air", true)
	_emit_hud()


func trigger_heal() -> void:
	if heal_cooldown > 0.0:
		return
	hp = mini(max_hp, hp + heal_amount)
	heal_cooldown = heal_cooldown_time
	heal_anim_timer = 0.70
	heals_used += 1
	if heal_vfx:
		heal_vfx.visible = true
	if stylized_vfx and stylized_vfx.has_method("trigger_heal_pulse"):
		stylized_vfx.call("trigger_heal_pulse")
	if _heroina_vfx != null and is_instance_valid(_heroina_vfx):
		_heroina_vfx.trigger_heal(0.75)
	if SoundManager:
		SoundManager.play_sfx("heal")
	_play_anim("Heal", true)
	_emit_hud()


func trigger_roll() -> void:
	if roll_cooldown > 0.0 or roll_timer > 0.0:
		return
	if is_crouching:
		is_crouching = false
		_apply_capsule_stance(false)
	var forward := Vector3(sin(visual_root.rotation.y), 0.0, cos(visual_root.rotation.y)).normalized()
	roll_dir = forward
	roll_timer = roll_duration
	roll_cooldown = roll_cooldown_time
	if _equipped_char_id == "char_ayla":
		_ayla_passive_boost_timer = 4.5
	if SoundManager:
		SoundManager.play_sfx("dodge_roll", 0.05)
	_play_anim("Roll", true)
	_emit_hud()


func trigger_crouch_or_slide() -> void:
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and horiz_speed >= 3.8 and slide_cooldown <= 0.0 and slide_timer <= 0.0 and not is_crouching:
		var dir := Vector3(velocity.x, 0.0, velocity.z).normalized()
		if dir.length() < 0.1:
			dir = Vector3(sin(visual_root.rotation.y), 0.0, cos(visual_root.rotation.y)).normalized()
		slide_dir = dir
		slide_timer = SLIDE_DURATION
		slide_cooldown = SLIDE_COOLDOWN_TIME
		if _equipped_char_id == "char_ayla":
			_ayla_passive_boost_timer = 4.5
		is_crouching = false
		_apply_capsule_stance(true)
		if SoundManager:
			SoundManager.play_sfx("slide_swoosh", 0.05)
		_play_anim("Slide", true)
		return
	is_crouching = not is_crouching
	_apply_capsule_stance(is_crouching)


func play_landing_absorption(forward_dir: Vector3 = Vector3.ZERO) -> void:
	# Pequeno agachamento/rolamento de absorção ao pousar do paraquedas, sem consumir o cooldown da esquiva
	var dir := Vector3(forward_dir.x, 0.0, forward_dir.z)
	if dir.length() < 0.05:
		dir = Vector3(sin(visual_root.rotation.y), 0.0, cos(visual_root.rotation.y))
	roll_dir = dir.normalized()
	roll_timer = 0.28
	_play_anim("Roll", true)


func take_damage(amount: int, ignore_shield: bool = false, attacker_pos: Vector3 = Vector3.ZERO) -> void:
	if amount <= 0 or _nyx_invuln_timer > 0.0:
		return
	if attacker_pos != Vector3.ZERO:
		damage_taken_from.emit(attacker_pos, amount)
	var was_alive := hp > 0
	var rem := amount
	if not ignore_shield and shield > 0.0:
		var absorbed := minf(shield, float(rem))
		shield = maxf(0.0, shield - absorbed)
		rem = maxi(0, rem - int(round(absorbed)))
	if rem > 0:
		hp = maxi(0, hp - rem)
	_emit_hud()
	if was_alive and hp == 0:
		player_eliminated.emit()


func apply_authoritative_pvp_damage(new_hp: float, new_shield: float, attacker_pos: Vector3, dmg_amount: int) -> void:
	var was_alive := hp > 0
	var old_shield := shield
	hp = clampi(int(round(new_hp)), 0, max_hp)
	shield = clampf(new_shield, 0.0, max_shield)
	if attacker_pos != Vector3.ZERO:
		damage_taken_from.emit(attacker_pos, maxi(1, dmg_amount))
	if old_shield > 0.0 and shield <= 0.0 and SoundManager != null:
		SoundManager.play_sfx("shield_break")
	_emit_hud()
	if was_alive and hp == 0:
		player_eliminated.emit()


func _tick_multiplayer_sync(delta: float) -> void:
	var oc := get_node_or_null("/root/OnlineClient")
	if oc == null or not oc.has_method("is_in_multiplayer_match") or not bool(oc.call("is_in_multiplayer_match")):
		return
	_mp_sync_accum += delta
	if _mp_sync_accum < 0.05:
		return
	_mp_sync_accum = 0.0
	var w := get_active_weapon()
	var w_id := str(w.get("id", "ar"))
	var cur_anim: String = str(anim_player.current_animation) if (anim_player != null and anim_player.is_playing()) else "Idle"
	var vis_yaw := visual_root.rotation.y if visual_root != null else rotation.y
	var flying := (not is_on_floor()) and (jetpack_flight_timer > 0.0 or jetpack_dash_timer > 0.0)
	oc.call(
		"send_player_state",
		global_position,
		vis_yaw,
		cur_anim,
		str(oc.call("get_local_char_id")),
		str(oc.call("get_local_jetpack_skin")),
		w_id,
		is_weapon_holstered,
		float(hp),
		shield,
		flying
	)


func add_shield(amount: float) -> void:
	if amount <= 0.0:
		return
	shield = clampf(shield + amount, 0.0, max_shield)
	_emit_hud()


func add_hp(amount: int) -> void:
	if amount <= 0:
		return
	hp = mini(max_hp, hp + amount)
	_emit_hud()


func reset_hp() -> void:
	hp = max_hp
	shield = 50.0
	_emit_hud()


func get_active_weapon() -> Dictionary:
	if is_weapon_holstered or active_slot < 0 or active_slot >= weapon_slots.size():
		return {}
	return weapon_slots[active_slot]


func holster_weapon() -> void:
	if is_weapon_holstered:
		return
	if active_slot >= 0 and active_slot < weapon_slots.size() and not weapon_slots[active_slot].is_empty():
		last_equipped_slot = active_slot
	active_slot = -1
	is_weapon_holstered = true
	is_ads = false
	_touch_ads = false
	is_reloading = false
	reload_timer = 0.0
	_combat_stance_timer = 0.0
	fire_anim_timer = 0.0
	if SoundManager:
		SoundManager.play_sfx("ui_click", 0.04)
	_sync_active_weapon_visual()
	_emit_loadout()


func switch_weapon(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= weapon_slots.size():
		return
	if weapon_slots[slot_idx].is_empty():
		return
	# Clicar no slot já equipado -> guarda a arma (mãos vazias + corrida mais rápida)!
	if active_slot == slot_idx and not is_weapon_holstered:
		holster_weapon()
		return
	active_slot = slot_idx
	last_equipped_slot = slot_idx
	is_weapon_holstered = false
	is_reloading = false
	reload_timer = 0.0
	fire_cooldown = 0.10
	_combat_stance_timer = 2.2
	if SoundManager:
		SoundManager.play_sfx("loot_pickup", 0.04)
	_sync_active_weapon_visual()
	_emit_loadout()


func start_reload() -> void:
	if is_reloading:
		return
	var w := get_active_weapon()
	if w.is_empty():
		return
	var ammo: int = int(w.get("ammo", 0))
	var mag: int = int(w.get("mag", 30))
	var reserve: int = int(w.get("reserve", 0))
	if ammo >= mag or reserve <= 0:
		return
	is_reloading = true
	var r_mult := 0.85 if _equipped_char_id == "char_kira" else 1.0
	reload_timer = float(w.get("reload", 1.8)) * r_mult
	if SoundManager:
		SoundManager.play_sfx("gun_reload")
	if _weapon_animator != null and is_instance_valid(_weapon_animator):
		_weapon_animator.play_reload(str(w.get("id", "ar_neo")))
	_emit_loadout()


func _finish_reload() -> void:
	is_reloading = false
	reload_timer = 0.0
	var w := get_active_weapon()
	if w.is_empty():
		_emit_loadout()
		return
	var ammo: int = int(w.get("ammo", 0))
	var mag: int = int(w.get("mag", 30))
	var reserve: int = int(w.get("reserve", 0))
	var needed := mag - ammo
	var taken := mini(needed, reserve)
	w["ammo"] = ammo + taken
	w["reserve"] = reserve - taken
	weapon_slots[active_slot] = w
	_emit_loadout()


func use_consumable() -> bool:
	if consumable_slot.is_empty() or int(consumable_slot.get("count", 0)) <= 0:
		return false
	var hp_gain: int = int(consumable_slot.get("hp_gain", 0))
	var sh_gain: int = int(consumable_slot.get("shield_gain", 0))
	if hp_gain > 0 and hp >= max_hp and sh_gain <= 0:
		return false
	if sh_gain > 0 and shield >= max_shield and hp_gain <= 0:
		return false
	if hp_gain > 0:
		add_hp(hp_gain)
	if sh_gain > 0:
		add_shield(float(sh_gain))
	var cname := str(consumable_slot.get("name", "Item"))
	var new_cnt := int(consumable_slot.get("count", 1)) - 1
	if new_cnt <= 0:
		consumable_slot = {}
	else:
		consumable_slot["count"] = new_cnt
	if SoundManager:
		SoundManager.play_sfx("heal_cast")
	consumable_used.emit(cname, hp_gain, sh_gain)
	_emit_loadout()
	return true


func equip_pickup(pickup_data: Dictionary) -> String:
	var item: Dictionary = (pickup_data.get("item", {}) as Dictionary).duplicate(true)
	if item.is_empty():
		return ""
	var kind := str(item.get("kind", pickup_data.get("kind", "weapon")))
	if kind == "consumable":
		if not consumable_slot.is_empty() and str(consumable_slot.get("id", "")) == str(item.get("id", "")):
			var max_s: int = int(consumable_slot.get("max_stack", 3))
			consumable_slot["count"] = mini(max_s, int(consumable_slot.get("count", 1)) + int(item.get("count", 1)))
		else:
			consumable_slot = item
		_emit_loadout()
		return str(item.get("name", "Consumível"))

	# Arma (ou arma saída de caixa de eliminação)
	var target_slot := active_slot if (active_slot >= 0 and active_slot < weapon_slots.size()) else 0
	for i in range(weapon_slots.size()):
		if weapon_slots[i].is_empty():
			target_slot = i
			break
	weapon_slots[target_slot] = item
	active_slot = target_slot
	last_equipped_slot = target_slot
	is_weapon_holstered = false
	is_reloading = false
	reload_timer = 0.0
	_sync_active_weapon_visual()
	_emit_loadout()
	return "%s (%s)" % [str(item.get("name", "Arma")), str(item.get("rarity_name", "Comum"))]


func fire_active_weapon(force_allow: bool = false) -> bool:
	if camera == null:
		return false
	if not force_allow and (fire_cooldown > 0.0 or is_reloading):
		return false
	if is_weapon_holstered or active_slot < 0:
		var pull_idx := last_equipped_slot
		if pull_idx < 0 or pull_idx >= weapon_slots.size() or weapon_slots[pull_idx].is_empty():
			pull_idx = 0
		if pull_idx < weapon_slots.size() and not weapon_slots[pull_idx].is_empty():
			switch_weapon(pull_idx)
	var w := get_active_weapon()
	if w.is_empty():
		return false
	var ammo: int = int(w.get("ammo", 0))
	if ammo <= 0:
		start_reload()
		return false

	w["ammo"] = ammo - 1
	weapon_slots[active_slot] = w
	fire_cooldown = float(w.get("fire_rate", 0.15))

	var origin := camera.global_position
	var direction := -camera.global_transform.basis.z.normalized()
	if SoundManager:
		SoundManager.play_sfx(str(w.get("sfx", "gun_ar")), 0.04)
	if _weapon_animator != null and is_instance_valid(_weapon_animator):
		_weapon_animator.play_fire(str(w.get("id", "ar_neo")))
	fire_anim_timer = 0.22
	_combat_stance_timer = 2.6
	if is_on_floor() and slide_timer <= 0.0 and roll_timer <= 0.0 and not is_crouching:
		_play_anim("Rifle_Fire", true)
	shot_fired.emit(origin, direction)
	weapon_fired.emit(origin, direction, w.duplicate(true))
	_emit_loadout()
	if int(w["ammo"]) <= 0 and int(w.get("reserve", 0)) > 0:
		start_reload()
	return true


func _fire_weapon() -> void:
	fire_active_weapon()


func _update_animation(move_dir: Vector3, input_mag: float = 0.0) -> void:
	var moving := move_dir.length() > 0.1
	var dt_step := get_physics_process_delta_time()
	if _jetpack_sfx_cd > 0.0:
		_jetpack_sfx_cd = maxf(0.0, _jetpack_sfx_cd - dt_step)
	if not is_on_floor() and jetpack_flight_timer > 0.0 and jetpack_dash_timer <= 0.0 and _jetpack_sfx_cd <= 0.0:
		_jetpack_sfx_cd = 0.42
		if SoundManager:
			SoundManager.play_sfx("jetpack_ignite", 0.05)
	if is_on_floor() and moving and slide_timer <= 0.0 and roll_timer <= 0.0 and jetpack_dash_timer <= 0.0:
		_footstep_timer -= dt_step
		if _footstep_timer <= 0.0:
			var is_sprinting := input_mag > 0.85 or Input.is_key_pressed(KEY_SHIFT)
			_footstep_timer = 0.27 if is_sprinting else (0.48 if is_crouching else 0.35)
			if SoundManager:
				SoundManager.play_sfx("footstep_grass", 0.10)
	else:
		_footstep_timer = minf(_footstep_timer, 0.08)
	var has_weapon_in_hand := (not is_weapon_holstered and active_slot >= 0 and active_slot < weapon_slots.size() and not weapon_slots[active_slot].is_empty())
	var in_combat := has_weapon_in_hand and (is_ads or _combat_stance_timer > 0.0 or not (input_mag > 0.85 or Input.is_key_pressed(KEY_SHIFT)))
	if jetpack_dash_timer > 0.0:
		_play_anim("Jetpack_Dash_Air")
	elif slide_timer > 0.0:
		_play_anim("Slide")
	elif roll_timer > 0.0:
		_play_anim("Roll")
	elif revive_anim_timer > 0.0:
		_play_anim("Revive")
	elif heal_anim_timer > 0.0:
		_play_anim("Heal")
	elif is_reloading:
		_play_anim("Rifle_Reload")
	elif not is_on_floor():
		if jetpack_flight_timer > 0.0:
			_play_anim("Jetpack_Fly_Fwd" if moving else "Jetpack_Hover")
		elif velocity.y > 1.2:
			_play_anim("Jump")
		else:
			_play_anim("Fall")
	elif is_crouching:
		_play_anim("Crouch_Walk" if moving else "Crouch_Idle")
	elif fire_anim_timer > 0.0 and not moving:
		_play_anim("Rifle_Fire")
	elif moving:
		if in_combat:
			_play_anim("Rifle_Run")
		elif input_mag > 0.85 or Input.is_key_pressed(KEY_SHIFT):
			_play_anim("Sprint")
		elif input_mag > 0.01 and input_mag < 0.45:
			_play_anim("Walk")
		else:
			_play_anim("Run")
	else:
		_play_anim("Rifle_Idle" if in_combat else "Idle")


func _set_jetpack_vfx(active: bool) -> void:
	if stylized_vfx and stylized_vfx.has_method("set_jetpack_active"):
		stylized_vfx.call("set_jetpack_active", active)


func _on_animation_finished(anim_name: StringName) -> void:
	if String(anim_name) == current_anim and String(anim_name) in ONESHOT_ANIMS:
		current_anim = ""
		var horiz := Vector3(velocity.x, 0.0, velocity.z)
		_update_animation(horiz if horiz.length() > 0.6 else Vector3.ZERO)


func _play_anim(anim_name: String, force: bool = false) -> void:
	if anim_player == null or not anim_player.has_animation(anim_name):
		return
	if not force and current_anim == anim_name:
		if anim_name in LOOP_ANIMS and not anim_player.is_playing():
			anim_player.play(anim_name, BLEND_DEFAULT)
		return
	var blend := -1.0
	if current_anim != "":
		blend = _blend_time_for(current_anim, anim_name)
	current_anim = anim_name
	anim_player.play(anim_name, blend)


func get_damage_multiplier() -> float:
	return 1.15 if _nyx_damage_buff_timer > 0.0 else 1.0


func on_enemy_eliminated() -> void:
	if _equipped_char_id == "char_nyx":
		add_hp(25)
		add_shield(25.0)
		_spawn_ability_pulse_vfx(Color("#FACC15"), 2.2)
		_emit_hud()


func trigger_unique_ability() -> bool:
	if drop_control_locked or unique_ability_cooldown > 0.0:
		return false
	var ab := HeroinaSkinApplier.get_character_ability(_equipped_char_id)
	var ab_name := str(ab.get("active_name", "Habilidade"))
	unique_ability_max_cd = float(ab.get("active_cd", 18.0))
	unique_ability_cooldown = unique_ability_max_cd
	unique_ability_active_timer = float(ab.get("active_duration", 3.0))

	match _equipped_char_id:
		"char_ayla":
			_sprint_turbo_timer = 5.0
			jetpack_charges = mini(max_jetpack_charges, jetpack_charges + 1)
			if jetpack_charges >= max_jetpack_charges:
				jetpack_recharge_timer = 0.0
			if SoundManager:
				SoundManager.play_sfx("jetpack_dash", 0.04)
			_spawn_ability_pulse_vfx(Color("#38BDF8"), 2.6)
		"char_kira":
			if SoundManager:
				SoundManager.play_sfx("ui_confirm", 0.05)
			_spawn_ability_pulse_vfx(Color("#22F2E8"), 8.5)
			radar_pulse_triggered.emit(global_position, 65.0, 6.0)
		"char_sora":
			add_shield(45.0)
			if SoundManager:
				SoundManager.play_sfx("heal_cast", 0.04)
			_spawn_ability_pulse_vfx(Color("#F59E0B"), 3.2)
		"char_nyx":
			var cam_basis := camera_pivot.global_transform.basis
			var fwd := -cam_basis.z
			fwd.y = 0.0
			if fwd.length() < 0.05:
				fwd = Vector3(sin(visual_root.rotation.y), 0.0, cos(visual_root.rotation.y))
			_nyx_eclipse_dash_dir = fwd.normalized()
			_nyx_eclipse_dash_timer = 0.30
			_nyx_invuln_timer = 0.60
			_nyx_damage_buff_timer = 4.0
			if SoundManager:
				SoundManager.play_sfx("jetpack_dash", 0.06)
			_play_anim("Jetpack_Dash_Air", true)
			_spawn_ability_pulse_vfx(Color("#A855F7"), 3.6)
		_:
			_sprint_turbo_timer = 5.0

	unique_ability_triggered.emit(_equipped_char_id, ab_name, ab)
	_emit_hud()
	return true


func _spawn_ability_pulse_vfx(col: Color, target_radius: float) -> void:
	if visual_root == null:
		return
	var ring := MeshInstance3D.new()
	ring.name = "UniqueAbilityPulseVFX"
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.56
	tm.rings = 16
	tm.ring_segments = 6
	ring.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.85)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.4
	ring.material_override = mat
	ring.position = Vector3(0.0, 0.35, 0.0)
	visual_root.add_child(ring)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(target_radius, 0.4, target_radius), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.45)
	tw.finished.connect(func() -> void:
		if is_instance_valid(ring):
			ring.queue_free()
	)


func _emit_hud() -> void:
	var ab := HeroinaSkinApplier.get_character_ability(_equipped_char_id)
	hud_updated.emit({
		"hp": hp,
		"max_hp": max_hp,
		"shield": int(round(shield)),
		"max_shield": int(round(max_shield)),
		"jetpack_charges": jetpack_charges,
		"jetpack_max": max_jetpack_charges,
		"jetpack_recharge": jetpack_recharge_timer,
		"jetpack_cd": jetpack_recharge_timer,
		"heal_cooldown": heal_cooldown,
		"heal_cd": heal_cooldown,
		"roll_cooldown": roll_cooldown,
		"roll_cd": roll_cooldown,
		"char_id": _equipped_char_id,
		"unique_ability_cd": unique_ability_cooldown,
		"unique_ability_max_cd": unique_ability_max_cd,
		"unique_ability_active": unique_ability_active_timer,
		"unique_ability_short": str(ab.get("active_short", "HAB")),
		"unique_ability_name": str(ab.get("active_name", "Habilidade")),
	})


func _emit_loadout() -> void:
	loadout_updated.emit({
		"slots": weapon_slots,
		"active_slot": active_slot,
		"is_holstered": is_weapon_holstered,
		"last_equipped_slot": last_equipped_slot,
		"consumable": consumable_slot,
		"is_reloading": is_reloading,
		"reload_timer": reload_timer,
		"is_ads": is_ads,
	})


func _setup_equipped_jetpack() -> void:
	if _jetpack_thruster_vfx != null and is_instance_valid(_jetpack_thruster_vfx):
		_jetpack_thruster_vfx.detach()
		_jetpack_thruster_vfx.queue_free()
		_jetpack_thruster_vfx = null
	if _equipped_jetpack != null and is_instance_valid(_equipped_jetpack):
		var par := _equipped_jetpack.get_parent()
		if par != null:
			par.remove_child(_equipped_jetpack)
		_equipped_jetpack.queue_free()
		_equipped_jetpack = null

	if visual_root == null:
		return
	var inv_mgr := get_node_or_null("/root/InventoryManager")
	var should_equip := true
	var jp_path := "res://assets/equipment/jetpack_universal.glb"
	if inv_mgr != null:
		should_equip = bool(inv_mgr.call("is_jetpack_equipped"))
		jp_path = str(inv_mgr.call("get_equipped_jetpack_model_path"))
	if not should_equip or jp_path == "" or not ResourceLoader.exists(jp_path):
		return

	var ps := load(jp_path) as PackedScene
	if ps == null:
		return
	var jp := ps.instantiate() as Node3D
	if jp == null:
		return
	jp.name = "EquippedJetpack"
	var socket := visual_root.find_child("JetpackSocket", true, false) as Node3D
	if socket != null:
		socket.add_child(jp)
		jp.position = Vector3.ZERO
		jp.rotation = Vector3.ZERO
	else:
		visual_root.add_child(jp)
		jp.position = Vector3(0.0, 1.18, -0.18)
	_equipped_jetpack = jp
	var jp_skin := "jetpack_universal"
	if inv_mgr != null and inv_mgr.has_method("get_equipped_jetpack_skin_id"):
		jp_skin = str(inv_mgr.call("get_equipped_jetpack_skin_id"))
	HeroinaSkinApplier.apply_jetpack_skin(jp, jp_skin)
	_jetpack_thruster_vfx = JetpackThrusterVFX.new()
	jp.add_child(_jetpack_thruster_vfx)
	_jetpack_thruster_vfx.attach_to_jetpack(jp)


func _update_jetpack_thruster_mode() -> void:
	if _jetpack_thruster_vfx == null or not is_instance_valid(_jetpack_thruster_vfx):
		return
	if not is_on_floor():
		if velocity.length() > 11.0:
			_jetpack_thruster_vfx.set_mode("boost")
		else:
			_jetpack_thruster_vfx.set_mode("boost")
	else:
		_jetpack_thruster_vfx.set_mode("idle")


func _ensure_weapon_hand_attachment() -> Node3D:
	if _weapon_bone_attach != null and is_instance_valid(_weapon_bone_attach):
		return _weapon_bone_attach
	if visual_root == null:
		return null
	var skel := visual_root.find_child("GeneralSkeleton", true, false) as Skeleton3D
	if skel == null:
		skel = visual_root.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		var bone_idx := skel.find_bone("RightHand")
		if bone_idx == -1:
			bone_idx = skel.find_bone("J_Bip_R_Hand")
		if bone_idx != -1:
			var ba := BoneAttachment3D.new()
			ba.name = "RightHandWeaponAttach"
			ba.bone_idx = bone_idx
			skel.add_child(ba)
			_weapon_bone_attach = ba
			return ba
	if _weapon_socket == null or not is_instance_valid(_weapon_socket):
		_weapon_socket = visual_root.find_child("WeaponSocket_R", true, false) as Node3D
	return _weapon_socket


func _sync_active_weapon_visual() -> void:
	if _weapon_visual != null and is_instance_valid(_weapon_visual):
		var par := _weapon_visual.get_parent()
		if par != null:
			par.remove_child(_weapon_visual)
		_weapon_visual.queue_free()
		_weapon_visual = null
	_current_weapon_model_path = ""
	if visual_root == null or weapon_slots.is_empty():
		return
	if is_weapon_holstered or active_slot < 0 or active_slot >= weapon_slots.size():
		return
	var w: Dictionary = weapon_slots[active_slot]
	if w.is_empty():
		return
	var model_path := str(w.get("model", w.get("model_path", "")))
	if model_path == "" or not ResourceLoader.exists(model_path):
		return
	var ps := load(model_path) as PackedScene
	if ps == null:
		return
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return
	inst.name = "ActiveWeaponVisual"
	var wid := str(w.get("id", "ar_neo"))
	var attach := _ensure_weapon_hand_attachment()
	if attach != null:
		attach.add_child(inst)
		# Calibração de empunhadura na mão direita (RightHand do SkeletonProfileHumanoid)
		# Eixo local de RightHand: +Y aponta para os dedos, +Z para o dorso da mão
		inst.position = Vector3(0.02, 0.09, 0.02)
		inst.rotation_degrees = Vector3(6.0, -88.0, 0.0)
		var w_scale := 1.05
		if wid == "pistol_pulse":
			w_scale = 0.95
			inst.position = Vector3(0.012, 0.075, 0.025)
		elif wid == "sniper_nova":
			w_scale = 1.02
			inst.position = Vector3(0.018, 0.095, 0.04)
		inst.scale = Vector3.ONE * w_scale
	else:
		visual_root.add_child(inst)
		inst.position = Vector3(0.28, 1.05, 0.25)
	var inv_mgr := get_node_or_null("/root/InventoryManager")
	var wskin := "weapon_carbono"
	if inv_mgr != null and inv_mgr.has_method("get_equipped"):
		wskin = str(inv_mgr.call("get_equipped", "weapon_skin"))
	HeroinaSkinApplier.apply_weapon_skin(inst, wskin)
	_weapon_visual = inst
	_current_weapon_model_path = model_path


func _process(delta: float) -> void:
	# Atualiza FOV base em tempo real mesmo quando drop_control_locked está ativo
	if GraphicsSettings != null:
		base_fov = clampf(float(GraphicsSettings.camera_fov), 60.0, 105.0)
	if drop_control_locked and camera != null:
		camera.fov = lerpf(camera.fov, base_fov, clampf(delta * 8.0, 0.0, 1.0))
	_apply_gyroscope_look(delta)


func _apply_gyroscope_look(delta: float) -> void:
	if GraphicsSettings == null or camera_pivot == null or spring_arm == null:
		return
	var gmode: String = str(GraphicsSettings.gyro_mode)
	if gmode == "off":
		return
	if gmode == "ads_only" and not is_ads:
		return
	var gyro: Vector3 = Input.get_gyroscope()
	if gyro.length() < 0.015:
		return
	var sens: float = clampf(float(GraphicsSettings.gyro_sensitivity), 0.2, 3.0)
	var ads_mult: float = 0.72 if is_ads else 1.0
	var gx: float = gyro.x if absf(gyro.x) >= 0.015 else 0.0
	var gy: float = gyro.y if absf(gyro.y) >= 0.015 else 0.0
	var inv_y: float = -1.0 if bool(GraphicsSettings.gyro_invert_y) else 1.0
	# Landscape Android: gyro.y rotaciona yaw (esquerda/direita), gyro.x inclina pitch (cima/baixo)
	camera_pivot.rotate_y(gy * sens * ads_mult * delta * 1.35)
	var min_pitch := -1.25 if _drop_camera_handles_look() else -1.15
	var max_pitch := 0.65 if _drop_camera_handles_look() else 0.85
	camera_pitch = clampf(camera_pitch + gx * inv_y * sens * ads_mult * delta * 1.15, min_pitch, max_pitch)
	spring_arm.rotation.x = camera_pitch


func clear_all_weapons() -> void:
	weapon_slots = [{}, {}]
	active_slot = -1
	last_equipped_slot = -1
	is_weapon_holstered = true
	is_ads = false
	is_reloading = false
	reload_timer = 0.0
	fire_cooldown = 0.0
	_touch_firing = false
	_touch_ads = false
	_sync_active_weapon_visual()
	_emit_loadout()


func force_drop_animation(anim_name: String) -> void:
	if anim_player == null:
		_find_animation_player(visual_root)
	if anim_player == null:
		return
	anim_player.active = true
	var chosen := anim_name
	if not anim_player.has_animation(chosen):
		if anim_player.has_animation("Jetpack_Hover"):
			chosen = "Jetpack_Hover"
		elif anim_player.has_animation("Fall"):
			chosen = "Fall"
		else:
			return
	var a := anim_player.get_animation(chosen)
	if a != null:
		a.loop_mode = Animation.LOOP_LINEAR
	if current_anim != chosen or not anim_player.is_playing():
		current_anim = chosen
		anim_player.play(chosen, 0.14)
