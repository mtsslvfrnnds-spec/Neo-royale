class_name JadeDetailAnimator
extends Node
## Micro-animações de detalhamento da Jade (leve para mobile, 0 draw calls extras):
## - Cabelo dinâmico: shader de vértice jade_hair_wind.gdshader na superfície Mat_Jade_Hair
## - Roupa dinâmica: shader de vértice jade_cloth_wind.gdshader em Mat_Jade_Turquoise,
##   Mat_Jade_CoatWhite e Mat_Jade_PinkAccent (barra da saia / barra do casaco)
## - Respiração aditiva + micro-sway nos ossos Spine, Chest e Head, aplicada DEPOIS do
##   AnimationPlayer e removida antes do próximo frame (zero drift / zero acúmulo)
## - Pausa automática da respiração durante o drop (avião / queda livre / paraquedas),
##   sem brigar com a pose procedural do ParachuteAnimator nem com reset_bone_poses()
##
## Uso (arena):  var d := JadeDetailAnimator.new(); player.add_child(d); d.setup(model, player, false)
## Uso (lobby):  var d := JadeDetailAnimator.new(); pivot.add_child(d); d.setup(jade, pivot, true)

const HAIR_SHADER := preload("res://shaders/jade_hair_wind.gdshader")
const CLOTH_SHADER := preload("res://shaders/jade_cloth_wind.gdshader")

const HAIR_SURFACES: Array[String] = ["Mat_Jade_Hair"]
const CLOTH_SURFACES: Array[String] = ["Mat_Jade_Turquoise", "Mat_Jade_CoatWhite", "Mat_Jade_PinkAccent"]

## Respiração: amplitudes em graus (Chest ~1°–1.5° no pico da inspiração).
const BREATH_HZ := 0.27
const CHEST_PITCH_DEG := 1.25
const CHEST_ROLL_DEG := 0.25
const SPINE_PITCH_DEG := 0.55
const HEAD_PITCH_DEG := 0.7
const HEAD_LAG := 0.55
## Micro-sway lento de peso (bem sutil).
const SWAY_HZ := 0.11
const SWAY_ROLL_DEG := 0.45
const SWAY_HEAD_YAW_DEG := 0.6

## Suavização tipo mola da velocidade aparente (cabelo mais leve que a roupa).
const HAIR_SPRING := 42.0
const HAIR_DAMP := 8.5
const CLOTH_SPRING := 30.0
const CLOTH_DAMP := 7.5
const MAX_MOTION := 22.0

var model_root: Node3D = null
var motion_source: Node3D = null
var is_lobby: bool = false
var mesh_instance: MeshInstance3D = null
var skeleton: Skeleton3D = null
var anim_player: AnimationPlayer = null

var hair_materials: Array[ShaderMaterial] = []
var cloth_materials: Array[ShaderMaterial] = []
## nome da superfície -> ShaderMaterial aplicado (para inspeção/testes)
var surface_materials: Dictionary = {}

var _setup_done: bool = false
var _time: float = 0.0
var _phase_offset: float = 0.0

# Movimento
var _body: CharacterBody3D = null
var _prev_source_pos: Vector3 = Vector3.ZERO
var _prev_source_yaw: float = 0.0
var _has_prev_source: bool = false
var _prev_body_vel: Vector3 = Vector3.ZERO
var _hair_motion: Vector3 = Vector3.ZERO
var _hair_motion_vel: Vector3 = Vector3.ZERO
var _cloth_motion: Vector3 = Vector3.ZERO
var _cloth_motion_vel: Vector3 = Vector3.ZERO
var _airflow: float = 0.0

# Respiração
var _breathing_enabled: bool = true
var _breath_weight: float = 1.0
var _bone_ids: Array[int] = []
var _applied: Array[bool] = []
var _base_pose: Array[Quaternion] = []
var _written_pose: Array[Quaternion] = []
var _skel_child_entered_connected: bool = false


func _ready() -> void:
	# Roda depois do AnimationPlayer (prioridade 0) no mesmo frame de idle.
	process_priority = 100
	# Remove o offset aditivo antes do AnimationPlayer do próximo frame escrever a pose.
	process_physics_priority = -100


func setup(p_model_root: Node3D, p_motion_source: Node3D = null, p_is_lobby: bool = false) -> void:
	model_root = p_model_root
	motion_source = p_motion_source if p_motion_source != null else p_model_root
	is_lobby = p_is_lobby
	if model_root == null:
		return
	mesh_instance = _find_mesh(model_root)
	skeleton = _find_skeleton(model_root)
	anim_player = _find_anim_player(model_root)
	_body = _find_character_body(motion_source)
	if _body == null:
		_body = _find_character_body(model_root)
	_phase_offset = float(get_instance_id() % 97) * 0.013
	_apply_detail_materials()
	_cache_bones()
	_has_prev_source = false
	_setup_done = true


func set_bone_breathing_enabled(enabled: bool) -> void:
	_breathing_enabled = enabled
	if not enabled:
		_remove_additive()


func is_bone_breathing_enabled() -> bool:
	return _breathing_enabled


## True quando a respiração está pausada pelo drop (avião, queda livre ou paraquedas).
func is_drop_active() -> bool:
	if _body != null and is_instance_valid(_body):
		var locked = _body.get("drop_control_locked")
		if locked != null and bool(locked):
			return true
	var rig := _find_parachute_rig()
	if rig != null:
		if rig.visible:
			return true
		var override_active = rig.get("_pose_override_active")
		if override_active != null and bool(override_active):
			return true
	return false


func get_hair_motion() -> Vector3:
	return _hair_motion


func get_cloth_motion() -> Vector3:
	return _cloth_motion


# ─────────────────────────────────────────────────────────────────────────────
# Materiais
# ─────────────────────────────────────────────────────────────────────────────

func _apply_detail_materials() -> void:
	hair_materials.clear()
	cloth_materials.clear()
	surface_materials.clear()
	if mesh_instance == null or mesh_instance.mesh == null:
		return
	var mesh := mesh_instance.mesh
	for s in mesh.get_surface_count():
		var current: Material = mesh_instance.get_surface_override_material(s)
		if current == null:
			current = mesh.surface_get_material(s)
		if current == null:
			continue
		var mat_name := _material_name(current, mesh, s)
		var is_hair := mat_name in HAIR_SURFACES
		var is_cloth := mat_name in CLOTH_SURFACES
		if not is_hair and not is_cloth:
			continue
		if current is ShaderMaterial and (current as ShaderMaterial).shader in [HAIR_SHADER, CLOTH_SHADER]:
			var existing := current as ShaderMaterial
			surface_materials[mat_name] = existing
			if is_hair:
				hair_materials.append(existing)
			else:
				cloth_materials.append(existing)
			continue
		var sm := ShaderMaterial.new()
		sm.shader = HAIR_SHADER if is_hair else CLOTH_SHADER
		sm.resource_name = mat_name + "_Detail"
		_copy_base_properties(current, sm)
		mesh_instance.set_surface_override_material(s, sm)
		surface_materials[mat_name] = sm
		if is_hair:
			hair_materials.append(sm)
		else:
			cloth_materials.append(sm)


func _material_name(mat: Material, mesh: Mesh, surface: int) -> String:
	if mat.resource_name != "":
		var n := mat.resource_name
		if n.ends_with("_Detail"):
			n = n.trim_suffix("_Detail")
		return n
	var base := mesh.surface_get_material(surface)
	return base.resource_name if base != null else ""


func _copy_base_properties(src: Material, dst: ShaderMaterial) -> void:
	if src is BaseMaterial3D:
		var bm := src as BaseMaterial3D
		dst.set_shader_parameter("albedo_color", bm.albedo_color)
		dst.set_shader_parameter("roughness_value", bm.roughness)
		dst.set_shader_parameter("metallic_value", bm.metallic)
		dst.set_shader_parameter("specular_value", bm.metallic_specular)
		if bm.albedo_texture != null:
			dst.set_shader_parameter("albedo_texture", bm.albedo_texture)
			dst.set_shader_parameter("use_texture", true)
		else:
			dst.set_shader_parameter("use_texture", false)
	elif src is ShaderMaterial:
		# Já convertido por outro sistema: copia os parâmetros equivalentes, se existirem.
		var ss := src as ShaderMaterial
		for pair in [["albedo_color", "albedo_color"], ["roughness", "roughness_value"], ["metallic", "metallic_value"]]:
			var v = ss.get_shader_parameter(pair[0])
			if v != null:
				dst.set_shader_parameter(pair[1], v)


# ─────────────────────────────────────────────────────────────────────────────
# Loop
# ─────────────────────────────────────────────────────────────────────────────

func _physics_process(_delta: float) -> void:
	# Antes do AnimationPlayer / ParachuteAnimator deste passo: devolve a pose base.
	_remove_additive()


func _process(delta: float) -> void:
	if not _setup_done or delta <= 0.0:
		return
	_time += delta
	var drop := is_drop_active() if not is_lobby else false
	_update_motion(delta, drop)
	_update_breathing(delta, drop)


func _update_motion(delta: float, drop: bool) -> void:
	if mesh_instance == null or not is_instance_valid(mesh_instance):
		return
	var target := Vector3.ZERO
	var mesh_basis := mesh_instance.global_transform.basis.orthonormalized()
	if is_lobby:
		# Giro do pedestal: velocidade tangencial aparente + vento do giro.
		if motion_source != null and is_instance_valid(motion_source):
			var yaw := motion_source.global_rotation.y
			if _has_prev_source:
				var dyaw := wrapf(yaw - _prev_source_yaw, -PI, PI)
				var omega := clampf(dyaw / delta, -16.0, 16.0)
				# Pontos na frente (+Z local) movem-se para -X quando o yaw aumenta;
				# o ar aparente empurra o cabelo no sentido oposto ao movimento.
				target = Vector3(-omega * 1.6, 0.0, 0.0)
			_prev_source_yaw = yaw
			_has_prev_source = true
	else:
		var world_vel := Vector3.ZERO
		if _body != null and is_instance_valid(_body) and not drop:
			world_vel = _body.velocity
			# Aceleração/frenagem: leve reforço de inércia ao arrancar e ao parar.
			var accel := (world_vel - _prev_body_vel) / delta
			_prev_body_vel = world_vel
			world_vel += accel.limit_length(40.0) * 0.06
		elif _body != null and is_instance_valid(_body):
			_prev_body_vel = _body.velocity
		elif motion_source != null and is_instance_valid(motion_source):
			var p := motion_source.global_position
			if _has_prev_source:
				world_vel = (p - _prev_source_pos) / delta
			_prev_source_pos = p
			_has_prev_source = true
		if drop and _body != null and is_instance_valid(_body):
			# Queda livre / paraquedas: vento relativo para cima (e contra o deslocamento horizontal).
			var dv := _body.velocity
			if dv.length() < 0.5 and motion_source != null and is_instance_valid(motion_source):
				var p2 := motion_source.global_position
				if _has_prev_source:
					dv = (p2 - _prev_source_pos) / delta
				_prev_source_pos = p2
				_has_prev_source = true
			world_vel = dv
		world_vel = world_vel.limit_length(MAX_MOTION)
		target = mesh_basis.inverse() * world_vel

	target = target.limit_length(MAX_MOTION)
	_spring(true, target, delta)
	_spring(false, target, delta)

	var airflow_target := 0.0
	if drop:
		airflow_target = clampf(target.length() / 30.0, 0.25, 1.2)
	_airflow = lerpf(_airflow, airflow_target, minf(1.0, delta * 3.0))

	for m in hair_materials:
		m.set_shader_parameter("motion_velocity", _hair_motion)
		m.set_shader_parameter("airflow_boost", _airflow)
	for m in cloth_materials:
		m.set_shader_parameter("motion_velocity", _cloth_motion)
		m.set_shader_parameter("airflow_boost", _airflow * 0.8)


func _spring(hair: bool, target: Vector3, delta: float) -> void:
	var k := HAIR_SPRING if hair else CLOTH_SPRING
	var d := HAIR_DAMP if hair else CLOTH_DAMP
	var pos := _hair_motion if hair else _cloth_motion
	var vel := _hair_motion_vel if hair else _cloth_motion_vel
	# Sub-passos para estabilidade com deltas grandes.
	var steps := maxi(1, int(ceil(delta / 0.02)))
	var h := delta / float(steps)
	for i in steps:
		var acc := (target - pos) * k - vel * d
		vel += acc * h
		pos += vel * h
	if hair:
		_hair_motion = pos
		_hair_motion_vel = vel
	else:
		_cloth_motion = pos
		_cloth_motion_vel = vel


# ─────────────────────────────────────────────────────────────────────────────
# Respiração aditiva
# ─────────────────────────────────────────────────────────────────────────────

func _cache_bones() -> void:
	_bone_ids.clear()
	_applied.clear()
	_base_pose.clear()
	_written_pose.clear()
	if skeleton == null or not is_instance_valid(skeleton):
		return
	for bn in ["Spine", "Chest", "Head"]:
		_bone_ids.append(skeleton.find_bone(bn))
		_applied.append(false)
		_base_pose.append(Quaternion.IDENTITY)
		_written_pose.append(Quaternion.IDENTITY)


func _update_breathing(delta: float, drop: bool) -> void:
	if skeleton == null or not is_instance_valid(skeleton):
		return
	var want := 1.0 if (_breathing_enabled and not drop) else 0.0
	_breath_weight = move_toward(_breath_weight, want, delta * 3.5)
	# Garante estado limpo (caso _physics_process não tenha rodado).
	_remove_additive()
	if _breath_weight <= 0.0005:
		return

	var t := _time + _phase_offset
	var breath := sin(t * TAU * BREATH_HZ)
	# Inspiração levemente mais rápida que a expiração.
	breath = breath + 0.12 * sin(t * TAU * BREATH_HZ * 2.0)
	var breath_lag := sin((t - HEAD_LAG) * TAU * BREATH_HZ) + 0.12 * sin((t - HEAD_LAG) * TAU * BREATH_HZ * 2.0)
	var sway := sin(t * TAU * SWAY_HZ + 0.8)
	var sway_lag := sin((t - 0.35) * TAU * SWAY_HZ + 0.8)
	var w := _breath_weight

	var e_spine := Vector3(
		deg_to_rad(SPINE_PITCH_DEG * breath),
		0.0,
		deg_to_rad(SWAY_ROLL_DEG * 0.5 * sway)) * w
	var e_chest := Vector3(
		deg_to_rad(-CHEST_PITCH_DEG * breath),
		0.0,
		deg_to_rad(CHEST_ROLL_DEG * breath + SWAY_ROLL_DEG * sway)) * w
	var e_head := Vector3(
		deg_to_rad(HEAD_PITCH_DEG * breath_lag),
		deg_to_rad(SWAY_HEAD_YAW_DEG * sway_lag),
		deg_to_rad(-SWAY_ROLL_DEG * 0.4 * sway_lag)) * w
	var eulers: Array[Vector3] = [e_spine, e_chest, e_head]

	for i in _bone_ids.size():
		var b := _bone_ids[i]
		if b < 0:
			continue
		var base := skeleton.get_bone_pose_rotation(b)
		var written := (base * Quaternion.from_euler(eulers[i])).normalized()
		skeleton.set_bone_pose_rotation(b, written)
		_base_pose[i] = base
		_written_pose[i] = written
		_applied[i] = true


## Remove o offset aditivo somente se ninguém sobrescreveu o osso depois de nós.
## Se o AnimationPlayer, reset_bone_poses() ou o ParachuteAnimator escreveu a pose,
## o valor atual já é a base limpa e não deve ser alterado.
func _remove_additive() -> void:
	if skeleton == null or not is_instance_valid(skeleton):
		return
	for i in _bone_ids.size():
		if not _applied[i]:
			continue
		_applied[i] = false
		var b := _bone_ids[i]
		if b < 0:
			continue
		var cur := skeleton.get_bone_pose_rotation(b)
		if absf(cur.dot(_written_pose[i])) > 0.9999995:
			skeleton.set_bone_pose_rotation(b, _base_pose[i])


func _exit_tree() -> void:
	_remove_additive()


# ─────────────────────────────────────────────────────────────────────────────
# Busca de nós
# ─────────────────────────────────────────────────────────────────────────────

func _find_mesh(root: Node) -> MeshInstance3D:
	var named := root.find_child("Jade_Mesh", true, false)
	if named is MeshInstance3D:
		return named as MeshInstance3D
	if root is MeshInstance3D and (root as MeshInstance3D).skin != null:
		return root as MeshInstance3D
	for c in root.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			if m != null and m.resource_name in HAIR_SURFACES:
				return mi
	return null


func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root as Skeleton3D
	var found := root.find_children("*", "Skeleton3D", true, false)
	return found[0] as Skeleton3D if not found.is_empty() else null


func _find_anim_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	var found := root.find_children("*", "AnimationPlayer", true, false)
	return found[0] as AnimationPlayer if not found.is_empty() else null


func _find_character_body(node: Node) -> CharacterBody3D:
	var n := node
	while n != null:
		if n is CharacterBody3D:
			return n as CharacterBody3D
		n = n.get_parent()
	return null


func _find_parachute_rig() -> Node3D:
	var roots: Array[Node] = []
	if _body != null and is_instance_valid(_body):
		roots.append(_body)
	if model_root != null and is_instance_valid(model_root):
		roots.append(model_root)
	for r in roots:
		var rig := r.find_child("ParachuteRig", true, false)
		if rig is Node3D:
			return rig as Node3D
	return null
