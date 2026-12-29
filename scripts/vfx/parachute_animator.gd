class_name ParachuteAnimator
extends Node3D
## Controlador dedicado do Paraquedas Estilizado do Neo Royale:
## - Dossel ram-air de 7 células em ArrayMesh suave com shader de ondulação ao vento (parachute_canopy.gdshader)
## - Abertura elástica (unfurl/pop em ~0.45s) com curva mola e recuo vertical
## - Balanço pendular orgânico (dossel + atraso pendular no corpo da Jade)
## - Arnês, pacote dorsal, tirantes (risers), alças de controle (toggles) e 12 cordas dinamicamente conectadas
## - Pose procedural dos ossos da Jade (braços erguidos segurando os tirantes + pernas balançando) com restauração 100% limpa
## - Linhas sutis de vento/velocidade (FREEFALL e PARACHUTE) + colapso suave da vela no pouso

const CANOPY_SHADER_PATH := "res://shaders/parachute_canopy.gdshader"
const DEPLOY_DURATION := 0.45
const COLLAPSE_DURATION := 0.32

# Dimensões do dossel ram-air no espaço de VisualRoot (Jade: pés y=0, ombros y=0.985, topo cabeça y=1.54)
const CANOPY_BASE_Y := 3.75
const ARCH_RADIUS := 3.15
const ARC_SPAN_DEG := 102.0
const CELL_COUNT := 7
const CELL_CHORD := 1.88
const CELL_THICKNESS := 0.30

# Pontos de ancoragem do arnês/tirantes no espaço da Jade
const HARNESS_SHOULDER_L := Vector3(0.165, 1.03, -0.03)
const HARNESS_SHOULDER_R := Vector3(-0.165, 1.03, -0.03)
const PACK_BACK_POS := Vector3(0.0, 0.96, -0.17)
const RISER_TOP_BASE_L := Vector3(0.31, 1.66, 0.03)
const RISER_TOP_BASE_R := Vector3(-0.31, 1.66, 0.03)

var _visual_root: Node3D = null
var _skeleton: Skeleton3D = null
var _anim_player: AnimationPlayer = null

# Sub-nós do ParachuteRig (self é o próprio ParachuteRig retornado por get_parachute_node())
var _canopy_pivot: Node3D = null
var _canopy_mesh_root: Node3D = null
var _harness_root: Node3D = null
var _cords_root: Node3D = null
var _riser_l: MeshInstance3D = null
var _riser_r: MeshInstance3D = null
var _toggle_l: MeshInstance3D = null
var _toggle_r: MeshInstance3D = null
var _cord_entries: Array[Dictionary] = []
var _canopy_materials: Array[ShaderMaterial] = []

# Nós irmãos (fora de ParachuteRig) para linhas de vento e colapso no pouso
# Assim ParachuteRig.visible fica false imediatamente ao chamar land_on_ground()
var _wind_fx_root: Node3D = null
var _wind_particles_freefall: CPUParticles3D = null
var _wind_particles_glide: CPUParticles3D = null
var _wind_preview_streaks: Node3D = null
var _collapse_fx_root: Node3D = null
var _collapse_timer: float = 0.0
var _collapse_active: bool = false

# Estado de animação
var _deploy_t: float = 0.0
var _sway_time: float = 0.0
var _recoil_offset_y: float = 0.0
var _recoil_vel_y: float = 0.0

# Pêndulo amortecido (dossel + atraso no corpo)
var _canopy_roll: float = 0.0
var _canopy_roll_vel: float = 0.0
var _canopy_pitch: float = 0.0
var _canopy_pitch_vel: float = 0.0
var _body_roll: float = 0.0
var _body_pitch: float = 0.0
var _steer_smooth: float = 0.0
var _pitch_smooth: float = 0.0

# Índices dos ossos do Skeleton3D da Jade
var _bone_spine: int = -1
var _bone_chest: int = -1
var _bone_head: int = -1
var _bone_upper_l: int = -1
var _bone_fore_l: int = -1
var _bone_upper_r: int = -1
var _bone_fore_r: int = -1
var _bone_thigh_l: int = -1
var _bone_shin_l: int = -1
var _bone_thigh_r: int = -1
var _bone_shin_r: int = -1
var _pose_override_active: bool = false


func setup_for_player(visual_root: Node3D) -> void:
	_visual_root = visual_root
	name = "ParachuteRig"
	position = Vector3.ZERO
	visible = false
	_cache_skeleton_and_anim(visual_root)
	_build_canopy_and_rig()
	_build_wind_fx(visual_root)
	_build_collapse_fx(visual_root)


func _cache_skeleton_and_anim(root: Node) -> void:
	_skeleton = _find_node_of_type(root, "Skeleton3D") as Skeleton3D
	_anim_player = _find_node_of_type(root, "AnimationPlayer") as AnimationPlayer
	if _skeleton != null:
		_bone_spine = _skeleton.find_bone("Spine")
		_bone_chest = _skeleton.find_bone("Chest")
		_bone_head = _skeleton.find_bone("Head")
		_bone_upper_l = _skeleton.find_bone("UpperArm.L")
		_bone_fore_l = _skeleton.find_bone("Forearm.L")
		_bone_upper_r = _skeleton.find_bone("UpperArm.R")
		_bone_fore_r = _skeleton.find_bone("Forearm.R")
		_bone_thigh_l = _skeleton.find_bone("Thigh.L")
		_bone_shin_l = _skeleton.find_bone("Shin.L")
		_bone_thigh_r = _skeleton.find_bone("Thigh.R")
		_bone_shin_r = _skeleton.find_bone("Shin.R")


func _find_node_of_type(node: Node, type_name: String) -> Node:
	if node == null:
		return null
	if node.get_class() == type_name:
		return node
	for c in node.get_children():
		var found := _find_node_of_type(c, type_name)
		if found != null:
			return found
	return null


func on_enter_in_plane() -> void:
	visible = false
	_stop_collapse_fx()
	_set_wind_mode(0)
	restore_jade_pose()


func on_enter_freefall() -> void:
	visible = false
	_stop_collapse_fx()
	restore_jade_pose()
	_set_wind_mode(1)


func on_deploy_parachute() -> void:
	_stop_collapse_fx()
	visible = true
	_deploy_t = 0.0
	_sway_time = 0.0
	# Recuo vertical (tranco de abertura elástico para cima)
	_recoil_offset_y = 0.0
	_recoil_vel_y = 2.6
	_canopy_roll = 0.0
	_canopy_roll_vel = 0.0
	_canopy_pitch = -0.22
	_canopy_pitch_vel = 1.4
	_body_roll = 0.0
	_body_pitch = 0.20
	_steer_smooth = 0.0
	_pitch_smooth = 0.0
	_set_wind_mode(2)
	_apply_deploy_transform(0.02)
	_apply_jade_parachute_pose(0.0, 0.0, 0.0)


func on_land(animate_collapse: bool = false) -> void:
	var last_canopy_xform := _canopy_pivot.global_transform if _canopy_pivot != null and is_inside_tree() else Transform3D.IDENTITY
	var was_visible := visible
	visible = false
	scale = Vector3.ONE
	_deploy_t = 0.0
	_recoil_offset_y = 0.0
	_recoil_vel_y = 0.0
	_set_wind_mode(0)
	restore_jade_pose()
	if _visual_root != null:
		_visual_root.position.y = 0.0
	if animate_collapse and was_visible and _collapse_fx_root != null and is_inside_tree():
		_start_collapse_fx(last_canopy_xform)
	else:
		_stop_collapse_fx()


func configure_preview_pose(steer_input: float = -0.28, pitch_input: float = 0.15) -> void:
	_stop_collapse_fx()
	visible = true
	scale = Vector3.ONE
	_deploy_t = 1.0
	_sway_time = 1.35
	_recoil_offset_y = 0.0
	_recoil_vel_y = 0.0
	_steer_smooth = steer_input
	_pitch_smooth = pitch_input
	_canopy_roll = -steer_input * 0.22 + 0.04
	_canopy_pitch = 0.08 + pitch_input * 0.12
	_body_roll = -steer_input * 0.14
	_body_pitch = 0.09
	_apply_deploy_transform(1.0)
	_apply_jade_parachute_pose(steer_input, pitch_input, _sway_time)
	_update_shader_uniforms(1.0, steer_input)
	_set_wind_mode(2, true)


func step_parachute(delta: float, input_vec: Vector2) -> Dictionary:
	_sway_time += delta
	_deploy_t = minf(1.0, _deploy_t + delta / DEPLOY_DURATION)

	# 1. Recuo vertical amortecido (jerk/recoil ao abrir a vela)
	var spring_k := 58.0
	var spring_d := 11.5
	var acc_y := -spring_k * _recoil_offset_y - spring_d * _recoil_vel_y
	_recoil_vel_y += acc_y * delta
	_recoil_offset_y += _recoil_vel_y * delta
	if _visual_root != null:
		_visual_root.position.y = clampf(_recoil_offset_y, -0.06, 0.24)

	# 2. Suavização dos comandos de direção
	_steer_smooth = lerpf(_steer_smooth, input_vec.x, minf(1.0, delta * 5.5))
	_pitch_smooth = lerpf(_pitch_smooth, -input_vec.y, minf(1.0, delta * 5.0))

	# 3. Física de pêndulo orgânico (dossel inclina primeiro, corpo acompanha com leve atraso)
	var breeze_roll := sin(_sway_time * 1.45) * 0.032 + cos(_sway_time * 0.85) * 0.018
	var breeze_pitch := sin(_sway_time * 1.85 + 0.7) * 0.028
	var target_canopy_roll := -_steer_smooth * 0.26 + breeze_roll
	var target_canopy_pitch := 0.08 + _pitch_smooth * 0.14 + breeze_pitch

	var pend_k := 26.0
	var pend_d := 6.8
	_canopy_roll_vel += ((target_canopy_roll - _canopy_roll) * pend_k - _canopy_roll_vel * pend_d) * delta
	_canopy_roll += _canopy_roll_vel * delta
	_canopy_pitch_vel += ((target_canopy_pitch - _canopy_pitch) * pend_k - _canopy_pitch_vel * pend_d) * delta
	_canopy_pitch += _canopy_pitch_vel * delta

	# Corpo da Jade acompanha o dossel com atraso pendular suave
	_body_roll = lerpf(_body_roll, _canopy_roll * 0.72 + _steer_smooth * 0.04, minf(1.0, delta * 3.8))
	_body_pitch = lerpf(_body_pitch, 0.09 + _pitch_smooth * 0.10 + sin(_sway_time * 1.65) * 0.025, minf(1.0, delta * 3.6))

	# 4. Atualiza dossel, cordas, shader e pose da Jade
	_apply_deploy_transform(_deploy_t)
	_update_shader_uniforms(_deploy_t, _steer_smooth)
	_apply_jade_parachute_pose(_steer_smooth, _pitch_smooth, _sway_time)

	return {
		"body_roll": _body_roll,
		"body_pitch": _body_pitch,
		"recoil_y": _recoil_offset_y,
		"deploy_t": _deploy_t,
	}


func step_ground_collapse(delta: float) -> void:
	if not _collapse_active or _collapse_fx_root == null:
		return
	_collapse_timer += delta
	var t := clampf(_collapse_timer / COLLAPSE_DURATION, 0.0, 1.0)
	var ease_in := t * t
	# Colapso rápido e limpo: cai para trás/baixo e encolhe suavemente
	_collapse_fx_root.position.y -= delta * (2.6 + ease_in * 4.2)
	_collapse_fx_root.rotation.x = lerpf(0.0, -0.85, ease_in)
	var sx := lerpf(1.0, 0.18, ease_in)
	var sy := lerpf(1.0, 0.08, ease_in)
	var sz := lerpf(1.0, 0.25, ease_in)
	_collapse_fx_root.scale = Vector3(sx, sy, sz)
	if t >= 1.0:
		_stop_collapse_fx()


func restore_jade_pose() -> void:
	if not _pose_override_active:
		return
	_pose_override_active = false
	if _skeleton != null and is_instance_valid(_skeleton):
		_skeleton.reset_bone_poses()


# ==============================================================================
# ABERTURA ELÁSTICA (UNFURL / SPRING OVERSHOOT) & ATUALIZAÇÃO DINÂMICA DAS CORDAS
# ==============================================================================

func _spring_overshoot(t: float, freq: float = 1.15, damp: float = 5.4) -> float:
	if t <= 0.0:
		return 0.0
	if t >= 1.0:
		return 1.0
	var env := exp(-damp * t)
	var val := 1.0 - env * (cos(t * TAU * freq) + (damp / (TAU * freq)) * sin(t * TAU * freq))
	# Garante chegada exata em 1.0 quando t -> 1.0
	var blend_end := smoothstep(0.85, 1.0, t)
	return lerpf(val, 1.0, blend_end)


func _apply_deploy_transform(t: float) -> void:
	if _canopy_pivot == null:
		return
	# Curvas elásticas defasadas por eixo: Y estica primeiro, depois X infla com pop elástico
	var ty := clampf(t * 1.25, 0.0, 1.0)
	var tx := clampf((t - 0.06) / 0.94, 0.0, 1.0)
	var tz := clampf((t - 0.03) / 0.97, 0.0, 1.0)

	var sy := lerpf(0.10, 1.0, _spring_overshoot(ty, 1.05, 5.0))
	var sx := lerpf(0.08, 1.0, _spring_overshoot(tx, 1.22, 4.4))
	var sz := lerpf(0.12, 1.0, _spring_overshoot(tz, 1.10, 5.2))

	# O pivot do dossel sobe saindo do pacote nas costas (PACK_BACK_POS) até acima da Jade
	var rise_t := _spring_overshoot(ty, 0.95, 5.4)
	var pivot_y := lerpf(1.18, CANOPY_BASE_Y, rise_t)
	var pivot_z := lerpf(-0.18, -0.05, clampf(t * 1.6, 0.0, 1.0))

	_canopy_pivot.position = Vector3(0.0, pivot_y, pivot_z)
	_canopy_pivot.rotation = Vector3(_canopy_pitch, 0.0, _canopy_roll)
	_canopy_pivot.scale = Vector3(maxf(0.06, sx), maxf(0.06, sy), maxf(0.06, sz))

	# Atualiza tirantes e alças de controle (toggles) de acordo com o comando de direção
	var pull_l := maxf(0.0, -_steer_smooth) * 0.11
	var pull_r := maxf(0.0, _steer_smooth) * 0.11
	var riser_top_l := RISER_TOP_BASE_L + Vector3(_canopy_roll * -0.18, -pull_l * 0.35, 0.0)
	var riser_top_r := RISER_TOP_BASE_R + Vector3(_canopy_roll * -0.18, -pull_r * 0.35, 0.0)
	# Durante a abertura inicial, os tirantes esticam a partir dos ombros
	var riser_stretch := clampf(t * 2.2, 0.15, 1.0)
	var cur_top_l := HARNESS_SHOULDER_L.lerp(riser_top_l, riser_stretch)
	var cur_top_r := HARNESS_SHOULDER_R.lerp(riser_top_r, riser_stretch)

	if _riser_l != null:
		_align_cylinder_between(_riser_l, HARNESS_SHOULDER_L, cur_top_l, 0.017)
	if _riser_r != null:
		_align_cylinder_between(_riser_r, HARNESS_SHOULDER_R, cur_top_r, 0.017)

	# Alças (toggles) exatamente na posição das mãos da Jade
	var toggle_pos_l := _get_hand_target_pos(true, _steer_smooth)
	var toggle_pos_r := _get_hand_target_pos(false, _steer_smooth)
	if _toggle_l != null:
		_toggle_l.position = HARNESS_SHOULDER_L.lerp(toggle_pos_l, riser_stretch)
		_toggle_l.visible = t > 0.12
	if _toggle_r != null:
		_toggle_r.position = HARNESS_SHOULDER_R.lerp(toggle_pos_r, riser_stretch)
		_toggle_r.visible = t > 0.12

	# Atualiza todas as 12 cordas de suspensão + 2 linhas de freio ligando os pontos do dossel aos tirantes/toggles!
	var pivot_xform := _canopy_pivot.transform
	for entry in _cord_entries:
		var mesh_inst: MeshInstance3D = entry["node"] as MeshInstance3D
		var local_top: Vector3 = entry["local_top"] as Vector3
		var is_left: bool = bool(entry["is_left"])
		var is_brake: bool = bool(entry["is_brake"])
		var p_top := pivot_xform * local_top
		var p_bot: Vector3
		if is_brake:
			p_bot = (toggle_pos_l if is_left else toggle_pos_r)
			p_bot = (HARNESS_SHOULDER_L if is_left else HARNESS_SHOULDER_R).lerp(p_bot, riser_stretch)
		else:
			p_bot = cur_top_l if is_left else cur_top_r
		_align_cylinder_between(mesh_inst, p_bot, p_top, 0.0085 if is_brake else 0.0105)


func _align_cylinder_between(node: MeshInstance3D, p_a: Vector3, p_b: Vector3, radius: float) -> void:
	var diff := p_b - p_a
	var length := diff.length()
	if length < 0.001:
		node.visible = false
		return
	node.visible = true
	var up_dir := diff / length
	var ref_axis := Vector3.FORWARD if absf(up_dir.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var x_axis := up_dir.cross(ref_axis).normalized()
	var z_axis := x_axis.cross(up_dir).normalized()
	var basis := Basis(x_axis * radius, up_dir * length, z_axis * radius)
	node.transform = Transform3D(basis, (p_a + p_b) * 0.5)


func _get_hand_target_pos(is_left: bool, steer: float) -> Vector3:
	# Posição alvo das mãos segurando os tirantes/alças acima e ao lado dos ombros da Jade
	# +X é esquerda da Jade (UpperArm.L = +0.132), -X é direita (UpperArm.R = -0.132)
	var sign_x := 1.0 if is_left else -1.0
	var pull := (maxf(0.0, -steer) if is_left else maxf(0.0, steer)) * 0.11
	return Vector3(sign_x * 0.275, 1.31 - pull, 0.055)


func _update_shader_uniforms(deploy_t: float, steer: float) -> void:
	for mat in _canopy_materials:
		mat.set_shader_parameter("unfold_progress", deploy_t)
		mat.set_shader_parameter("steer_bias", steer)
		mat.set_shader_parameter("wind_strength", lerpf(1.45, 1.0, deploy_t))


# ==============================================================================
# POSE PROCEDURAL DOS OSSOS DA JADE PENDURADA NO PARAQUEDAS
# ==============================================================================

func _apply_jade_parachute_pose(steer: float, pitch_in: float, time_sec: float) -> void:
	if _skeleton == null or not is_instance_valid(_skeleton):
		return
	if _anim_player != null and is_instance_valid(_anim_player) and _anim_player.is_playing():
		_anim_player.stop()

	_pose_override_active = true
	# Começa de uma pose limpa para evitar acúmulo de erros
	_skeleton.reset_bone_poses()

	# Tronco e cabeça: leve inclinação natural olhando adiante e acompanhando a curva
	if _bone_spine >= 0:
		var q_spine := Quaternion.from_euler(Vector3(-0.06 + pitch_in * 0.05, -steer * 0.08, -steer * 0.06))
		_skeleton.set_bone_pose_rotation(_bone_spine, q_spine)
	if _bone_chest >= 0:
		var q_chest := Quaternion.from_euler(Vector3(-0.08, -steer * 0.07, -steer * 0.05))
		_skeleton.set_bone_pose_rotation(_bone_chest, q_chest)
	if _bone_head >= 0:
		var q_head := Quaternion.from_euler(Vector3(0.14 - pitch_in * 0.08, -steer * 0.22, steer * 0.06))
		_skeleton.set_bone_pose_rotation(_bone_head, q_head)

	# Braços erguidos segurando as alças/tirantes (puxando levemente o lado da curva!)
	var pull_l := maxf(0.0, -steer) * 0.26
	var pull_r := maxf(0.0, steer) * 0.26
	var arm_sway := sin(time_sec * 2.1) * 0.03

	# Braço esquerdo (+X): ombro -> cotovelo pra cima/fora/frente, antebraço -> alça esquerda
	_orient_bone_y_world(_bone_upper_l, Vector3(0.56, 0.78 - pull_l * 0.6 + arm_sway, 0.26))
	_orient_bone_y_world(_bone_fore_l, Vector3(0.24, 0.94 - pull_l * 0.4, 0.16))

	# Braço direito (-X): ombro -> cotovelo pra cima/fora/frente, antebraço -> alça direita
	_orient_bone_y_world(_bone_upper_r, Vector3(-0.56, 0.78 - pull_r * 0.6 - arm_sway, 0.26))
	_orient_bone_y_world(_bone_fore_r, Vector3(-0.24, 0.94 - pull_r * 0.4, 0.16))

	# Pernas levemente dobradas e balançando suavemente no vento (estilo paraquedista relaxado)
	var leg_swing_l := sin(time_sec * 2.3) * 0.12
	var leg_swing_r := sin(time_sec * 2.3 + 1.15) * 0.12
	var knee_swing_l := sin(time_sec * 2.3 - 0.55) * 0.14
	var knee_swing_r := sin(time_sec * 2.3 + 0.60) * 0.14

	# Coxas levemente para frente (+Z) e para baixo (-Y) com leve abertura natural
	_orient_bone_y_world(_bone_thigh_l, Vector3(0.09 - steer * 0.08, -0.84, 0.50 + leg_swing_l + pitch_in * 0.12))
	_orient_bone_y_world(_bone_thigh_r, Vector3(-0.09 - steer * 0.08, -0.88, 0.40 + leg_swing_r + pitch_in * 0.12))

	# Canelas dobradas para baixo e ligeiramente para trás (-Z) balançando com o vento
	_orient_bone_y_world(_bone_shin_l, Vector3(0.05 - steer * 0.10, -0.92, -0.34 + knee_swing_l))
	_orient_bone_y_world(_bone_shin_r, Vector3(-0.05 - steer * 0.10, -0.86, -0.46 + knee_swing_r))


func _orient_bone_y_world(bone_idx: int, desired_dir_skel: Vector3) -> void:
	if bone_idx < 0 or _skeleton == null:
		return
	var dir := desired_dir_skel.normalized()
	if dir.length_squared() < 0.0001:
		return
	var parent_idx := _skeleton.get_bone_parent(bone_idx)
	var parent_gbasis := Basis.IDENTITY
	if parent_idx >= 0:
		parent_gbasis = _skeleton.get_bone_global_pose(parent_idx).basis.orthonormalized()
	var rest_basis := _skeleton.get_bone_rest(bone_idx).basis.orthonormalized()
	var rest_gbasis := parent_gbasis * rest_basis
	var current_y := rest_gbasis.y.normalized()
	var q_delta := Quaternion(current_y, dir)
	var target_gbasis := (Basis(q_delta) * rest_gbasis).orthonormalized()
	var local_pose_basis := (parent_gbasis.inverse() * target_gbasis).orthonormalized()
	_skeleton.set_bone_pose_rotation(bone_idx, local_pose_basis.get_rotation_quaternion())


# ==============================================================================
# CONSTRUÇÃO DO DOSSEL RAM-AIR ESTILIZADO, ARNÊS, TIRANTES E CORDAS
# ==============================================================================

func _build_canopy_and_rig() -> void:
	_canopy_pivot = Node3D.new()
	_canopy_pivot.name = "CanopyPivot"
	_canopy_pivot.position = Vector3(0.0, CANOPY_BASE_Y, -0.05)
	add_child(_canopy_pivot)

	_canopy_mesh_root = Node3D.new()
	_canopy_mesh_root.name = "CanopyCells"
	_canopy_pivot.add_child(_canopy_mesh_root)

	var canopy_shader := load(CANOPY_SHADER_PATH) as Shader

	var mat_white := _make_canopy_mat(canopy_shader, Color("#F8FAFC"), Color("#38BDF8"), Color("#E0F2FE"), 0.08, 0.38, 0.0)
	var mat_cyan := _make_canopy_mat(canopy_shader, Color("#16D3C9"), Color("#38BDF8"), Color("#16D3C9"), 0.22, 0.42, 0.6)
	var mat_teal := _make_canopy_mat(canopy_shader, Color("#0E7490"), Color("#16D3C9"), Color("#0EA5E9"), 0.14, 0.30, 1.2)
	var mat_center := _make_canopy_mat(canopy_shader, Color("#22D3EE"), Color("#F8FAFC"), Color("#38BDF8"), 0.24, 0.45, 0.3)
	_canopy_materials = [mat_white, mat_cyan, mat_teal, mat_center]

	# Constrói 7 células ram-air contínuas com seção transversal em aerofólio inflado!
	var arc_span := deg_to_rad(ARC_SPAN_DEG)
	for i in range(CELL_COUNT):
		var u0 := float(i) / float(CELL_COUNT)
		var u1 := float(i + 1) / float(CELL_COUNT)
		var cell_mesh := _build_ram_air_cell_mesh(u0, u1, arc_span)
		var cell_node := MeshInstance3D.new()
		cell_node.name = "CanopyCell_%d" % i
		cell_node.mesh = cell_mesh
		if i == 0 or i == CELL_COUNT - 1:
			cell_node.material_override = mat_teal
		elif i == 3:
			cell_node.material_override = mat_center
		elif i == 1 or i == 5:
			cell_node.material_override = mat_cyan
		else:
			cell_node.material_override = mat_white
		_canopy_mesh_root.add_child(cell_node)

	# Estabilizadores laterais (wingtip fins) nas pontas esquerda e direita
	for side_idx in [0, 1]:
		var sign_s := -1.0 if side_idx == 0 else 1.0
		var tip_ang := sign_s * (arc_span * 0.5)
		var tip_pos := _arch_point(tip_ang)
		var fin := MeshInstance3D.new()
		fin.name = "WingtipFin_%d" % side_idx
		fin.mesh = _build_wingtip_fin_mesh(sign_s)
		fin.position = tip_pos
		fin.rotation = Vector3(0.06, 0.0, -tip_ang * 0.85)
		fin.material_override = mat_teal
		_canopy_mesh_root.add_child(fin)

	# Arnês compacto nas costas/ombros da Jade + tirantes + alças (toggles)
	_build_harness_and_risers()

	# 12 Cordas de suspensão + 2 linhas de freio (cilindro unitário escalado dinamicamente!)
	_cords_root = Node3D.new()
	_cords_root.name = "SuspensionCords"
	add_child(_cords_root)

	var unit_cyl := CylinderMesh.new()
	unit_cyl.top_radius = 1.0
	unit_cyl.bottom_radius = 1.0
	unit_cyl.height = 1.0
	unit_cyl.radial_segments = 6

	var mat_cord := StandardMaterial3D.new()
	mat_cord.albedo_color = Color("#132A3E")
	mat_cord.roughness = 0.55

	var mat_brake := StandardMaterial3D.new()
	mat_brake.albedo_color = Color("#F59E0B")
	mat_brake.emission_enabled = true
	mat_brake.emission = Color("#F59E0B")
	mat_brake.emission_energy_multiplier = 0.35
	mat_brake.roughness = 0.45

	# 6 nervuras (3 à esquerda +X, 3 à direita -X), cada uma com linha A (frontal) e linha B (traseira)
	var rib_fracs := [0.06, 0.22, 0.40, 0.60, 0.78, 0.94]
	for r_idx in range(rib_fracs.size()):
		var u := float(rib_fracs[r_idx])
		var ang := (u - 0.5) * arc_span
		var rib_pt := _arch_point(ang)
		var is_left := rib_pt.x >= 0.0
		for z_off in [0.48, -0.44]:
			var cord := MeshInstance3D.new()
			cord.name = "Cord_%d_%s" % [r_idx, "A" if z_off > 0.0 else "B"]
			cord.mesh = unit_cyl
			cord.material_override = mat_cord
			_cords_root.add_child(cord)
			_cord_entries.append({
				"node": cord,
				"local_top": Vector3(rib_pt.x, rib_pt.y - 0.04, z_off),
				"is_left": is_left,
				"is_brake": false,
			})

	# 2 linhas de freio/direção (amarelo-âmbar sutil) da borda traseira das pontas até as alças nas mãos!
	for side_u in [0.12, 0.88]:
		var ang := (float(side_u) - 0.5) * arc_span
		var rib_pt := _arch_point(ang)
		var is_left := rib_pt.x >= 0.0
		var brake_cord := MeshInstance3D.new()
		brake_cord.name = "BrakeLine_%s" % ("L" if is_left else "R")
		brake_cord.mesh = unit_cyl
		brake_cord.material_override = mat_brake
		_cords_root.add_child(brake_cord)
		_cord_entries.append({
			"node": brake_cord,
			"local_top": Vector3(rib_pt.x, rib_pt.y - 0.02, -0.82),
			"is_left": is_left,
			"is_brake": true,
		})


func _make_canopy_mat(sh: Shader, col: Color, accent: Color, emis: Color, emis_str: float, trans: float, phase: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("albedo_color", col)
	mat.set_shader_parameter("accent_color", accent)
	mat.set_shader_parameter("emission_color", emis)
	mat.set_shader_parameter("emission_strength", emis_str)
	mat.set_shader_parameter("translucency", trans)
	mat.set_shader_parameter("phase_offset", phase)
	return mat


func _arch_point(ang: float) -> Vector3:
	# Arco suave do paraquedas no espaço local do CanopyPivot (0,0,0 é o topo central)
	var x := sin(ang) * ARCH_RADIUS
	var y := (cos(ang) - 1.0) * ARCH_RADIUS * 0.62
	return Vector3(x, y, 0.0)


func _build_ram_air_cell_mesh(u0: float, u1: float, arc_span: float) -> ArrayMesh:
	# Constrói uma célula ram-air inflada (seção de aerofólio superior + inferior + nervuras laterais)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var span_segs := 4
	var chord_segs := 7

	# Perfil de aerofólio: v=0 é borda frontal (+Z = +CELL_CHORD*0.5), v=1 é borda traseira (-Z = -CELL_CHORD*0.5)
	var top_grid: Array = []
	var bot_grid: Array = []
	for si in range(span_segs + 1):
		var local_s := float(si) / float(span_segs)
		var u := lerpf(u0, u1, local_s)
		var ang := (u - 0.5) * arc_span
		var base_p := _arch_point(ang)
		# Abaulamento de célula inflada (mais gordinha no centro da célula, pinçada nas costuras 0 e 1)
		var pillow := sin(local_s * PI)
		var normal_up := Vector3(-sin(ang) * 0.65, cos(ang), 0.0).normalized()

		var top_row: Array[Dictionary] = []
		var bot_row: Array[Dictionary] = []
		for ci in range(chord_segs + 1):
			var v := float(ci) / float(chord_segs)
			# Corda: frente (+Z) para trás (-Z), leve curvatura de envergadura (planform elíptico suave)
			var tip_taper := 1.0 - pow(absf(u - 0.5) * 2.0, 2.2) * 0.22
			var chord := CELL_CHORD * tip_taper
			var z := lerpf(chord * 0.52, -chord * 0.48, v)
			# Perfil aerofólio: espessura máxima perto de v=0.25, afina suavemente até a borda traseira v=1.0
			var thickness := sin(pow(v, 0.72) * PI) * CELL_THICKNESS * (0.72 + 0.36 * pillow)
			# Boca frontal levemente aberta/chanfrada em v=0
			var camber := sin(v * PI) * 0.09
			var top_offset := (camber + thickness * 0.68)
			var bot_offset := (camber - thickness * 0.32)
			# Leve caimento traseiro (angle of attack)
			var aoa_y := -v * 0.10

			var p_top := base_p + normal_up * top_offset + Vector3(0.0, aoa_y, z)
			var p_bot := base_p + normal_up * bot_offset + Vector3(0.0, aoa_y, z)

			# Peso de ondulação no vertex color (R): menor na base onde as linhas ancoram, maior na borda traseira e topo
			var w_top := clampf(0.35 + 0.65 * v, 0.25, 1.0)
			var w_bot := clampf(0.10 + 0.85 * pow(v, 1.5), 0.08, 1.0)

			top_row.append({"pos": p_top, "uv": Vector2(u, v), "w": w_top})
			bot_row.append({"pos": p_bot, "uv": Vector2(u, v), "w": w_bot})
		top_grid.append(top_row)
		bot_grid.append(bot_row)

	# Triangula superfície superior e inferior
	for si in range(span_segs):
		for ci in range(chord_segs):
			_add_quad(st, top_grid[si][ci], top_grid[si + 1][ci], top_grid[si + 1][ci + 1], top_grid[si][ci + 1])
			_add_quad(st, bot_grid[si][ci], bot_grid[si][ci + 1], bot_grid[si + 1][ci + 1], bot_grid[si + 1][ci])

	# Fecha borda frontal (boca chanfrada estilizada)
	for si in range(span_segs):
		_add_quad(st, bot_grid[si][0], bot_grid[si + 1][0], top_grid[si + 1][0], top_grid[si][0])

	st.generate_normals()
	return st.commit()


func _add_quad(st: SurfaceTool, a: Dictionary, b: Dictionary, c: Dictionary, d: Dictionary) -> void:
	for vtx in [a, b, c, a, c, d]:
		var w := float(vtx["w"])
		st.set_color(Color(w, w, w, 1.0))
		st.set_uv(vtx["uv"] as Vector2)
		st.add_vertex(vtx["pos"] as Vector3)


func _build_wingtip_fin_mesh(sign_s: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p0 := Vector3(0.0, 0.02, 0.72)
	var p1 := Vector3(0.0, -0.06, -0.72)
	var p2 := Vector3(sign_s * 0.08, -0.44, -0.42)
	var p3 := Vector3(sign_s * 0.05, -0.34, 0.36)
	var verts := [
		{"pos": p0, "uv": Vector2(0.5, 0.0), "w": 0.25},
		{"pos": p1, "uv": Vector2(0.5, 1.0), "w": 0.85},
		{"pos": p2, "uv": Vector2(0.5, 0.9), "w": 0.90},
		{"pos": p3, "uv": Vector2(0.5, 0.2), "w": 0.35},
	]
	_add_quad(st, verts[0], verts[1], verts[2], verts[3])
	st.generate_normals()
	return st.commit()


func _build_harness_and_risers() -> void:
	_harness_root = Node3D.new()
	_harness_root.name = "HarnessAndRisers"
	add_child(_harness_root)

	var mat_pack := StandardMaterial3D.new()
	mat_pack.albedo_color = Color("#1E293B")
	mat_pack.roughness = 0.52

	var mat_strap := StandardMaterial3D.new()
	mat_strap.albedo_color = Color("#0F172A")
	mat_strap.roughness = 0.58

	var mat_riser := StandardMaterial3D.new()
	mat_riser.albedo_color = Color("#0E7490")
	mat_riser.roughness = 0.45

	var mat_toggle := StandardMaterial3D.new()
	mat_toggle.albedo_color = Color("#F59E0B")
	mat_toggle.emission_enabled = true
	mat_toggle.emission = Color("#F59E0B")
	mat_toggle.emission_energy_multiplier = 0.45
	mat_toggle.roughness = 0.35

	# Pacote compacto aberto nas costas (acima/integrado ao jetpack)
	var pack := MeshInstance3D.new()
	pack.name = "ParachutePack"
	var pmesh := BoxMesh.new()
	pmesh.size = Vector3(0.24, 0.28, 0.10)
	pack.mesh = pmesh
	pack.material_override = mat_pack
	pack.position = PACK_BACK_POS
	_harness_root.add_child(pack)

	# Alças de ombro ligando o pacote aos ombros esquerdo e direito
	var unit_cyl := CylinderMesh.new()
	unit_cyl.top_radius = 1.0
	unit_cyl.bottom_radius = 1.0
	unit_cyl.height = 1.0
	unit_cyl.radial_segments = 6

	for side_pt in [HARNESS_SHOULDER_L, HARNESS_SHOULDER_R]:
		var strap := MeshInstance3D.new()
		strap.mesh = unit_cyl
		strap.material_override = mat_strap
		_harness_root.add_child(strap)
		_align_cylinder_between(strap, PACK_BACK_POS + Vector3(side_pt.x * 0.55, 0.08, 0.02), side_pt, 0.022)

	# Tirantes (risers) esquerdo e direito
	_riser_l = MeshInstance3D.new()
	_riser_l.name = "Riser_L"
	_riser_l.mesh = unit_cyl
	_riser_l.material_override = mat_riser
	_harness_root.add_child(_riser_l)

	_riser_r = MeshInstance3D.new()
	_riser_r.name = "Riser_R"
	_riser_r.mesh = unit_cyl
	_riser_r.material_override = mat_riser
	_harness_root.add_child(_riser_r)

	# Alças de controle (toggles) nas mãos da Jade
	var toggle_mesh := TorusMesh.new()
	toggle_mesh.inner_radius = 0.022
	toggle_mesh.outer_radius = 0.040
	toggle_mesh.rings = 8
	toggle_mesh.ring_segments = 6

	_toggle_l = MeshInstance3D.new()
	_toggle_l.name = "Toggle_L"
	_toggle_l.mesh = toggle_mesh
	_toggle_l.material_override = mat_toggle
	_toggle_l.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_harness_root.add_child(_toggle_l)

	_toggle_r = MeshInstance3D.new()
	_toggle_r.name = "Toggle_R"
	_toggle_r.mesh = toggle_mesh
	_toggle_r.material_override = mat_toggle
	_toggle_r.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_harness_root.add_child(_toggle_r)


# ==============================================================================
# LINHAS SUTIS DE VENTO / VELOCIDADE (FREEFALL & PARACHUTE)
# ==============================================================================

func _build_wind_fx(parent_node: Node3D) -> void:
	_wind_fx_root = Node3D.new()
	_wind_fx_root.name = "ParachuteWindFX"
	_wind_fx_root.visible = false
	parent_node.add_child(_wind_fx_root)

	var mat_streak := StandardMaterial3D.new()
	mat_streak.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_streak.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat_streak.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_streak.albedo_color = Color(0.84, 0.97, 1.0, 0.24)
	mat_streak.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat_streak.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	# 1. Partículas de queda livre (rápidas e verticais)
	var mesh_ff := BoxMesh.new()
	mesh_ff.size = Vector3(0.012, 1.25, 0.012)
	mesh_ff.material = mat_streak

	_wind_particles_freefall = CPUParticles3D.new()
	_wind_particles_freefall.name = "WindFreefall"
	_wind_particles_freefall.local_coords = true
	_wind_particles_freefall.emitting = false
	_wind_particles_freefall.amount = 24
	_wind_particles_freefall.lifetime = 0.40
	_wind_particles_freefall.preprocess = 0.3
	_wind_particles_freefall.mesh = mesh_ff
	_wind_particles_freefall.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_wind_particles_freefall.emission_box_extents = Vector3(2.2, 0.8, 2.2)
	_wind_particles_freefall.position = Vector3(0.0, -1.6, 0.0)
	_wind_particles_freefall.direction = Vector3(0.0, 1.0, -0.15)
	_wind_particles_freefall.spread = 3.0
	_wind_particles_freefall.gravity = Vector3.ZERO
	_wind_particles_freefall.initial_velocity_min = 16.0
	_wind_particles_freefall.initial_velocity_max = 22.0
	_wind_fx_root.add_child(_wind_particles_freefall)

	# 2. Partículas de planagem (finas, sutis e perfeitamente alinhadas ao fluxo de ar)
	var mat_glide := mat_streak.duplicate() as StandardMaterial3D
	mat_glide.albedo_color = Color(0.88, 0.98, 1.0, 0.14)
	var mesh_gl := BoxMesh.new()
	mesh_gl.size = Vector3(0.008, 0.008, 0.95)
	mesh_gl.material = mat_glide

	_wind_particles_glide = CPUParticles3D.new()
	_wind_particles_glide.name = "WindGlide"
	_wind_particles_glide.local_coords = true
	_wind_particles_glide.emitting = false
	_wind_particles_glide.amount = 10
	_wind_particles_glide.lifetime = 0.65
	_wind_particles_glide.preprocess = 0.35
	_wind_particles_glide.mesh = mesh_gl
	_wind_particles_glide.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_wind_particles_glide.emission_box_extents = Vector3(2.8, 1.2, 1.2)
	_wind_particles_glide.position = Vector3(0.0, 2.3, 2.2)
	_wind_particles_glide.direction = Vector3(0.0, 0.14, -1.0)
	_wind_particles_glide.spread = 2.0
	_wind_particles_glide.gravity = Vector3.ZERO
	_wind_particles_glide.initial_velocity_min = 7.5
	_wind_particles_glide.initial_velocity_max = 10.5
	_wind_fx_root.add_child(_wind_particles_glide)

	# 3. Fitas aerodinâmicas sutis saindo das pontas das asas do dossel (acompanham o pêndulo!)
	_wind_preview_streaks = Node3D.new()
	_wind_preview_streaks.name = "WindWingtipRibbons"
	_wind_preview_streaks.visible = false
	if _canopy_pivot != null:
		_canopy_pivot.add_child(_wind_preview_streaks)
	else:
		_wind_fx_root.add_child(_wind_preview_streaks)

	var arc_span := deg_to_rad(ARC_SPAN_DEG)
	var tip_l := _arch_point(arc_span * 0.5)
	var tip_r := _arch_point(-arc_span * 0.5)
	var mid_l := _arch_point(arc_span * 0.32)
	var mid_r := _arch_point(-arc_span * 0.32)

	var streak_specs := [
		{"pos": tip_l + Vector3(0.02, -0.18, -1.65), "len": 1.95, "alpha": 0.22},
		{"pos": tip_r + Vector3(-0.02, -0.18, -1.65), "len": 1.95, "alpha": 0.22},
		{"pos": mid_l + Vector3(0.0, -0.06, -1.45), "len": 1.25, "alpha": 0.13},
		{"pos": mid_r + Vector3(0.0, -0.06, -1.45), "len": 1.25, "alpha": 0.13},
	]
	for s_idx in range(streak_specs.size()):
		var spec: Dictionary = streak_specs[s_idx]
		var rm := BoxMesh.new()
		rm.size = Vector3(0.011, 0.008, float(spec["len"]))
		var rmat := mat_glide.duplicate() as StandardMaterial3D
		rmat.albedo_color = Color(0.90, 0.99, 1.0, float(spec["alpha"]))
		rm.material = rmat
		var ri := MeshInstance3D.new()
		ri.name = "WindRibbon_%d" % s_idx
		ri.mesh = rm
		ri.position = spec["pos"] as Vector3
		ri.rotation = Vector3(-0.14, 0.0, 0.0)
		_wind_preview_streaks.add_child(ri)


func _set_wind_mode(mode: int, show_preview_ribbons: bool = false) -> void:
	# 0 = off, 1 = freefall, 2 = parachute
	if _wind_fx_root == null:
		return
	_wind_fx_root.visible = mode != 0
	if _wind_particles_freefall != null:
		_wind_particles_freefall.emitting = (mode == 1)
		_wind_particles_freefall.visible = (mode == 1)
	if _wind_particles_glide != null:
		_wind_particles_glide.emitting = (mode == 2)
		_wind_particles_glide.visible = (mode == 2)
	if _wind_preview_streaks != null:
		_wind_preview_streaks.visible = (mode == 2) or show_preview_ribbons


# ==============================================================================
# COLAPSO SUAVE DA VELA NO POUSO (FORA DE PARACHUTERIG PARA 0 CONFLITO)
# ==============================================================================

func _build_collapse_fx(parent_node: Node3D) -> void:
	_collapse_fx_root = Node3D.new()
	_collapse_fx_root.name = "ParachuteCollapseFX"
	_collapse_fx_root.visible = false
	parent_node.add_child(_collapse_fx_root)

	# Silhueta leve de 3 arcos para o colapso rápido (~0.32s) ao tocar o chão
	var mat_c := StandardMaterial3D.new()
	mat_c.albedo_color = Color("#16D3C9")
	mat_c.roughness = 0.48
	mat_c.cull_mode = BaseMaterial3D.CULL_DISABLED

	var mat_w := StandardMaterial3D.new()
	mat_w.albedo_color = Color("#F8FAFC")
	mat_w.roughness = 0.45
	mat_w.cull_mode = BaseMaterial3D.CULL_DISABLED

	var arc_span := deg_to_rad(ARC_SPAN_DEG)
	for i in range(CELL_COUNT):
		var u0 := float(i) / float(CELL_COUNT)
		var u1 := float(i + 1) / float(CELL_COUNT)
		var cm := MeshInstance3D.new()
		cm.mesh = _build_ram_air_cell_mesh(u0, u1, arc_span)
		cm.material_override = mat_c if (i % 2 == 1) else mat_w
		_collapse_fx_root.add_child(cm)


func _start_collapse_fx(world_xform: Transform3D) -> void:
	if _collapse_fx_root == null:
		return
	_collapse_fx_root.visible = true
	_collapse_fx_root.global_transform = world_xform
	_collapse_fx_root.scale = Vector3.ONE
	_collapse_timer = 0.0
	_collapse_active = true


func _stop_collapse_fx() -> void:
	_collapse_active = false
	_collapse_timer = 0.0
	if _collapse_fx_root != null:
		_collapse_fx_root.visible = false
		_collapse_fx_root.scale = Vector3.ONE
