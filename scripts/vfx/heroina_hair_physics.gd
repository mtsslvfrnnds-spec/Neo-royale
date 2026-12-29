class_name HeroinaHairPhysics
extends Node

## Física procedural suave de cabelo e saia para a Heroína Base v3 (VRoid).
## - Compatível com gl_compatibility, Mobile e Forward+.
## - Solver de rotação pura (set_bone_pose_rotation sobre o rest pose): NUNCA estica.
## - Colisão esférica dinâmica contra cabeça, rosto, pescoço, tronco e ombros: NUNCA atravessa o rosto.
## - Rigidez e limites angulares diferenciados para franja frontal, mechas laterais, cabelo traseiro e saia.

enum ChainZone {
	FRONT_BANG,
	SIDE_CHEEK,
	SIDE_BACK,
	BACK_LONG,
	SKIRT,
}

@export var enabled: bool = true
@export var animate_skirt: bool = true
@export_range(4.0, 60.0, 0.5) var base_stiffness: float = 22.0
@export_range(1.0, 20.0, 0.25) var base_damping: float = 7.8
@export_range(0.0, 4.0, 0.05) var gravity_strength: float = 0.62
@export_range(0.0, 1.5, 0.02) var wind_strength: float = 0.18
@export var wind_direction: Vector3 = Vector3(0.32, 0.0, -0.95)
@export_range(0.2, 4.0, 0.1) var wind_frequency: float = 1.75
@export_range(0.2, 2.0, 0.05) var inertia_scale: float = 1.05
## Velocidade externa opcional do personagem no mundo (m/s) para arrasto aerodinâmico realista ao correr/voar.
@export var external_velocity: Vector3 = Vector3.ZERO
@export var target_skeleton_path: NodePath

var _skeleton: Skeleton3D = null
var _head_bone_idx: int = -1
var _neck_bone_idx: int = -1
var _upper_chest_bone_idx: int = -1
var _left_upper_arm_idx: int = -1
var _right_upper_arm_idx: int = -1

var _chains: Array[Dictionary] = []
var _time: float = 0.0
var _initialized: bool = false
var _colliders: Array[Dictionary] = []


func _ready() -> void:
	# Garante execução DEPOIS do AnimationPlayer atualizar a pose do esqueleto
	process_priority = 100
	var skel := _resolve_skeleton()
	if skel != null:
		attach_to_skeleton(skel)


func _resolve_skeleton() -> Skeleton3D:
	if not target_skeleton_path.is_empty():
		var n := get_node_or_null(target_skeleton_path)
		if n is Skeleton3D:
			return n
	var parent := get_parent()
	if parent != null:
		var gs := parent.get_node_or_null("%GeneralSkeleton")
		if gs is Skeleton3D:
			return gs
		return _find_skeleton(parent)
	return null


static func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var res := _find_skeleton(child)
		if res != null:
			return res
	return null


## Anexa e mapeia automaticamente todas as cadeias de cabelo (e saia) do Skeleton3D da Heroína.
func attach_to_skeleton(skeleton: Skeleton3D) -> int:
	_skeleton = skeleton
	_chains.clear()
	_initialized = false
	if _skeleton == null:
		return 0

	_head_bone_idx = _skeleton.find_bone("Head")
	if _head_bone_idx < 0:
		_head_bone_idx = _skeleton.find_bone("J_Bip_C_Head")
	_neck_bone_idx = _skeleton.find_bone("Neck")
	if _neck_bone_idx < 0:
		_neck_bone_idx = _skeleton.find_bone("J_Bip_C_Neck")
	_upper_chest_bone_idx = _skeleton.find_bone("UpperChest")
	if _upper_chest_bone_idx < 0:
		_upper_chest_bone_idx = _skeleton.find_bone("Chest")
	_left_upper_arm_idx = _skeleton.find_bone("LeftUpperArm")
	_right_upper_arm_idx = _skeleton.find_bone("RightUpperArm")

	var hair_bone_set: Dictionary = {}
	var skirt_bone_set: Dictionary = {}
	var children_map: Dictionary = {}

	for i in range(_skeleton.get_bone_count()):
		var bname := _skeleton.get_bone_name(i)
		var is_hair := _is_hair_bone_name(bname)
		var is_skirt := animate_skirt and _is_skirt_bone_name(bname)
		if is_hair or is_skirt:
			if is_hair:
				hair_bone_set[i] = true
			else:
				skirt_bone_set[i] = true
			var p := _skeleton.get_bone_parent(i)
			if not children_map.has(p):
				children_map[p] = []
			children_map[p].append(i)

	var head_rest_origin := Vector3.ZERO
	if _head_bone_idx >= 0:
		head_rest_origin = _skeleton.get_bone_global_rest(_head_bone_idx).origin

	var chain_idx := 0
	# 1. Cadeias de cabelo
	var hair_roots: Array[int] = []
	for bone_idx in hair_bone_set.keys():
		var p := _skeleton.get_bone_parent(bone_idx)
		if not hair_bone_set.has(p):
			hair_roots.append(bone_idx)
	hair_roots.sort()

	for root_idx in hair_roots:
		var chain_bones := _trace_chain(root_idx, children_map)
		if chain_bones.is_empty():
			continue
		var root_pos := _skeleton.get_bone_global_rest(root_idx).origin
		var tip_pos := _skeleton.get_bone_global_rest(chain_bones[chain_bones.size() - 1]).origin
		var zone := _classify_zone(root_pos - head_rest_origin, tip_pos - head_rest_origin, chain_bones.size())
		_register_chain(chain_bones, zone, float(chain_idx) * 1.17 + (root_pos.x - head_rest_origin.x) * 9.0, true)
		chain_idx += 1

	# 2. Cadeias sutis de saia (J_Sec_*_Skirt*)
	var skirt_roots: Array[int] = []
	for bone_idx in skirt_bone_set.keys():
		var p := _skeleton.get_bone_parent(bone_idx)
		if not skirt_bone_set.has(p):
			skirt_roots.append(bone_idx)
	skirt_roots.sort()

	for root_idx in skirt_roots:
		var chain_bones := _trace_chain(root_idx, children_map)
		# Ignora ossos "_end" na rotação (usa-os só para calcular o comprimento/direção)
		var active_bones: Array[int] = []
		for b in chain_bones:
			if not _skeleton.get_bone_name(b).ends_with("_end"):
				active_bones.append(b)
		if active_bones.is_empty():
			continue
		var root_pos := _skeleton.get_bone_global_rest(root_idx).origin
		_register_chain_with_end_hint(active_bones, chain_bones, ChainZone.SKIRT, float(chain_idx) * 0.95 + root_pos.x * 6.0, false)
		chain_idx += 1

	reset_secondary_bones()
	return get_animated_bone_count()


func _register_chain(chain_bones: Array[int], zone: ChainZone, phase: float, use_head_colliders: bool) -> void:
	_register_chain_with_end_hint(chain_bones, chain_bones, zone, phase, use_head_colliders)


func _register_chain_with_end_hint(active_bones: Array[int], full_chain: Array[int], zone: ChainZone, phase: float, use_head_colliders: bool) -> void:
	var bone_entries: Array[Dictionary] = []
	var count := active_bones.size()
	for seg_i in range(count):
		var b_idx := active_bones[seg_i]
		var p_idx := _skeleton.get_bone_parent(b_idx)
		var rest_xf := _skeleton.get_bone_rest(b_idx)
		var rest_dir_local := Vector3(0.0, -1.0, 0.0)
		var seg_len := 0.045

		var full_pos := full_chain.find(b_idx)
		if full_pos >= 0 and full_pos + 1 < full_chain.size():
			var child_rest := _skeleton.get_bone_rest(full_chain[full_pos + 1])
			var v := child_rest.origin
			if v.length() > 0.002:
				seg_len = v.length()
				rest_dir_local = v / seg_len
		elif seg_i > 0:
			var prev_entry: Dictionary = bone_entries[seg_i - 1]
			rest_dir_local = prev_entry["rest_dir_local"]
			seg_len = maxf(float(prev_entry["seg_len"]) * 0.85, 0.03)

		var t := float(seg_i) / maxf(float(count - 1), 1.0)
		var params := _zone_params(zone, t)

		bone_entries.append({
			"bone_idx": b_idx,
			"parent_idx": p_idx,
			"rest_local_pos": rest_xf.origin,
			"rest_local_basis": rest_xf.basis.orthonormalized(),
			"rest_dir_local": rest_dir_local,
			"seg_len": seg_len,
			"max_angle_rad": deg_to_rad(params["max_angle_deg"]),
			"stiff_mult": params["stiff_mult"],
			"damp_mult": params["damp_mult"],
			"grav_mult": params["grav_mult"],
			"wind_mult": params["wind_mult"],
			"prevent_back_into_face": (zone == ChainZone.FRONT_BANG),
			"use_colliders": use_head_colliders,
			"sim_tip_world": Vector3.ZERO,
			"vel_world": Vector3.ZERO,
		})

	_chains.append({
		"zone": zone,
		"phase": phase,
		"bones": bone_entries,
	})


func get_chain_count() -> int:
	return _chains.size()


func get_hair_chain_count() -> int:
	var n := 0
	for c in _chains:
		if c["zone"] != ChainZone.SKIRT:
			n += 1
	return n


func get_skirt_chain_count() -> int:
	var n := 0
	for c in _chains:
		if c["zone"] == ChainZone.SKIRT:
			n += 1
	return n


func get_animated_bone_count() -> int:
	var total := 0
	for c in _chains:
		total += (c["bones"] as Array).size()
	return total


## Reseta todos os ossos secundários para o rest pose e alinha o estado de simulação sem solavancos.
func reset_secondary_bones() -> void:
	if _skeleton == null:
		return
	var skel_xf := _skeleton.global_transform
	for chain in _chains:
		var bones: Array = chain["bones"]
		for entry in bones:
			var b_idx: int = entry["bone_idx"]
			var rest_basis: Basis = entry["rest_local_basis"]
			_skeleton.set_bone_pose_rotation(b_idx, rest_basis.get_rotation_quaternion())
	for chain in _chains:
		var bones: Array = chain["bones"]
		for entry in bones:
			var b_idx: int = entry["bone_idx"]
			var b_global := skel_xf * _skeleton.get_bone_global_pose(b_idx)
			var rest_dir_w := (b_global.basis.orthonormalized() * (entry["rest_dir_local"] as Vector3)).normalized()
			entry["sim_tip_world"] = b_global.origin + rest_dir_w * float(entry["seg_len"])
			entry["vel_world"] = Vector3.ZERO
	_initialized = true


var _mobile_accum: float = 0.0
var _mobile_frame_toggle: bool = false


func _process(delta: float) -> void:
	if not enabled or _skeleton == null or _chains.is_empty():
		return
	if OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios"):
		_mobile_accum += delta
		_mobile_frame_toggle = not _mobile_frame_toggle
		if _mobile_frame_toggle and _mobile_accum < 0.032:
			return
		var step_dt := minf(_mobile_accum, 0.033)
		_mobile_accum = 0.0
		step_physics(step_dt)
		return
	step_physics(delta)


## Avança a simulação em `delta` segundos (pode ser chamado manualmente em renders determinísticos).
func step_physics(delta: float) -> void:
	if not enabled or _skeleton == null or _chains.is_empty():
		return
	if not _initialized:
		reset_secondary_bones()
		return

	var dt := clampf(delta, 0.001, 0.033)
	_time += dt

	var skel_xf := _skeleton.global_transform
	_update_colliders(skel_xf)

	var head_xf := skel_xf
	if _head_bone_idx >= 0:
		head_xf = skel_xf * _skeleton.get_bone_global_pose(_head_bone_idx)
	var head_fwd := head_xf.basis.z.normalized()
	var wind_dir_n := wind_direction.normalized() if wind_direction.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
	var air_drag := -external_velocity * 0.22
	var lite_hair := OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios")
	if not lite_hair and has_node("/root/GraphicsSettings"):
		var gs := get_node("/root/GraphicsSettings")
		lite_hair = str(gs.current.get("preset", "")) == "Baixo"

	for chain in _chains:
		var phase: float = chain["phase"]
		var bones: Array = chain["bones"]
		var count := mini(bones.size(), 2) if lite_hair else bones.size()

		for seg_i in range(count):
			var entry: Dictionary = bones[seg_i]
			var b_idx: int = entry["bone_idx"]
			var p_idx: int = entry["parent_idx"]
			var seg_len: float = entry["seg_len"]

			var parent_world_xf := skel_xf
			if p_idx >= 0:
				parent_world_xf = skel_xf * _skeleton.get_bone_global_pose(p_idx)
			var parent_world_basis := parent_world_xf.basis.orthonormalized()

			var bone_world_pos: Vector3 = parent_world_xf * (entry["rest_local_pos"] as Vector3)
			var rest_world_basis := (parent_world_basis * (entry["rest_local_basis"] as Basis)).orthonormalized()
			var rest_dir_world := (rest_world_basis * (entry["rest_dir_local"] as Vector3)).normalized()
			var target_tip := bone_world_pos + rest_dir_world * seg_len

			var sim_tip: Vector3 = entry["sim_tip_world"]
			var vel: Vector3 = entry["vel_world"]

			if sim_tip.distance_to(target_tip) > seg_len * 4.5 + 0.35:
				sim_tip = target_tip
				vel = Vector3.ZERO

			if inertia_scale != 1.0:
				sim_tip = target_tip.lerp(sim_tip, clampf(inertia_scale, 0.0, 1.5))

			var stiff := base_stiffness * float(entry["stiff_mult"])
			var damp := base_damping * float(entry["damp_mult"])
			var accel := (target_tip - sim_tip) * stiff - vel * damp

			# Gravidade suave
			accel += Vector3.DOWN * (gravity_strength * float(entry["grav_mult"]))

			# Brisa orgânica multi-frequência + arrasto aerodinâmico de corrida/voo
			var w_phase := _time * wind_frequency + phase + float(seg_i) * 0.55
			var gust := 0.55 + 0.45 * sin(w_phase) + 0.25 * cos(w_phase * 1.73 + 0.8)
			var side_sway := head_xf.basis.x * (0.28 * sin(w_phase * 0.85 + 1.3))
			var w_mult := float(entry["wind_mult"])
			accel += ((wind_dir_n * gust + side_sway) * wind_strength + air_drag) * w_mult

			vel += accel * dt
			sim_tip += vel * dt

			# Limite frontal para franja: nunca recuar para dentro da testa/olhos
			if entry["prevent_back_into_face"]:
				var back_dot := (sim_tip - target_tip).dot(head_fwd)
				if back_dot < -0.002:
					sim_tip -= head_fwd * (back_dot + 0.002)
					var vn := vel.dot(head_fwd)
					if vn < 0.0:
						vel -= head_fwd * vn

			# Repulsão contra esferas de colisão (cabeça, rosto, pescoço, tronco, ombros)
			if entry["use_colliders"]:
				for col in _colliders:
					var c_pos: Vector3 = col["pos"]
					var c_rad: float = col["rad"]
					var diff := sim_tip - c_pos
					var dist := diff.length()
					if dist < c_rad and dist > 0.0001:
						var normal := diff / dist
						sim_tip = c_pos + normal * c_rad
						var vn := vel.dot(normal)
						if vn < 0.0:
							vel -= normal * vn * 1.1

			var desired_dir := sim_tip - bone_world_pos
			if desired_dir.length_squared() < 0.000001:
				desired_dir = rest_dir_world
			else:
				desired_dir = desired_dir.normalized()

			var angle := rest_dir_world.angle_to(desired_dir)
			var max_ang: float = entry["max_angle_rad"]
			if angle > max_ang and angle > 0.0001:
				var axis := rest_dir_world.cross(desired_dir)
				if axis.length_squared() > 0.000001:
					desired_dir = rest_dir_world.rotated(axis.normalized(), max_ang).normalized()
				else:
					desired_dir = rest_dir_world
				vel *= 0.65

			sim_tip = bone_world_pos + desired_dir * seg_len
			entry["sim_tip_world"] = sim_tip
			entry["vel_world"] = vel

			# Rotação pura (sem tocar em bone_pose_position!)
			var delta_q := _shortest_arc_quat(rest_dir_world, desired_dir)
			var target_world_basis := (Basis(delta_q) * rest_world_basis).orthonormalized()
			var local_basis := (parent_world_basis.inverse() * target_world_basis).orthonormalized()
			_skeleton.set_bone_pose_rotation(b_idx, local_basis.get_rotation_quaternion())


func _update_colliders(skel_xf: Transform3D) -> void:
	_colliders.clear()
	if _head_bone_idx >= 0:
		var h_xf := skel_xf * _skeleton.get_bone_global_pose(_head_bone_idx)
		_colliders.append({"pos": h_xf * Vector3(0.0, 0.082, -0.005), "rad": 0.104})
		_colliders.append({"pos": h_xf * Vector3(0.0, 0.045, 0.032), "rad": 0.090})
	if _neck_bone_idx >= 0:
		var n_xf := skel_xf * _skeleton.get_bone_global_pose(_neck_bone_idx)
		_colliders.append({"pos": n_xf * Vector3(0.0, 0.02, 0.0), "rad": 0.074})
	if _upper_chest_bone_idx >= 0:
		var c_xf := skel_xf * _skeleton.get_bone_global_pose(_upper_chest_bone_idx)
		_colliders.append({"pos": c_xf * Vector3(0.0, 0.03, 0.015), "rad": 0.135})
		_colliders.append({"pos": c_xf * Vector3(0.0, -0.08, 0.0), "rad": 0.128})
	if _left_upper_arm_idx >= 0:
		var la_xf := skel_xf * _skeleton.get_bone_global_pose(_left_upper_arm_idx)
		_colliders.append({"pos": la_xf.origin, "rad": 0.088})
	if _right_upper_arm_idx >= 0:
		var ra_xf := skel_xf * _skeleton.get_bone_global_pose(_right_upper_arm_idx)
		_colliders.append({"pos": ra_xf.origin, "rad": 0.088})


static func _is_hair_bone_name(bname: String) -> bool:
	return bname.begins_with("HairJoint") or bname.begins_with("J_Sec_Hair") or bname.to_lower().contains("hair")


static func _is_skirt_bone_name(bname: String) -> bool:
	return bname.begins_with("J_Sec_") and bname.contains("Skirt")


static func _trace_chain(root_idx: int, children_map: Dictionary) -> Array[int]:
	var chain: Array[int] = [root_idx]
	var cur := root_idx
	while children_map.has(cur):
		var kids: Array = children_map[cur]
		if kids.is_empty():
			break
		cur = kids[0]
		chain.append(cur)
	return chain


static func _classify_zone(rel_root: Vector3, rel_tip: Vector3, seg_count: int) -> ChainZone:
	if rel_root.z > 0.055 and absf(rel_root.x) < 0.085 and seg_count <= 4:
		return ChainZone.FRONT_BANG
	if rel_root.z > 0.015 or rel_tip.z > 0.045:
		return ChainZone.SIDE_CHEEK
	if rel_root.z < -0.06 and seg_count >= 5:
		return ChainZone.BACK_LONG
	return ChainZone.SIDE_BACK


static func _zone_params(zone: ChainZone, t: float) -> Dictionary:
	match zone:
		ChainZone.FRONT_BANG:
			return {
				"max_angle_deg": lerpf(5.0, 9.5, t),
				"stiff_mult": lerpf(2.8, 2.0, t),
				"damp_mult": 1.45,
				"grav_mult": 0.15,
				"wind_mult": 0.35,
			}
		ChainZone.SIDE_CHEEK:
			return {
				"max_angle_deg": lerpf(10.0, 19.0, t),
				"stiff_mult": lerpf(1.75, 1.25, t),
				"damp_mult": 1.2,
				"grav_mult": 0.45,
				"wind_mult": 0.70,
			}
		ChainZone.SIDE_BACK:
			return {
				"max_angle_deg": lerpf(13.0, 27.0, t),
				"stiff_mult": lerpf(1.25, 0.85, t),
				"damp_mult": 1.05,
				"grav_mult": 0.75,
				"wind_mult": 1.0,
			}
		ChainZone.BACK_LONG:
			return {
				"max_angle_deg": lerpf(15.0, 34.0, t),
				"stiff_mult": lerpf(1.05, 0.65, t),
				"damp_mult": 0.95,
				"grav_mult": 1.0,
				"wind_mult": 1.35,
			}
		ChainZone.SKIRT:
			return {
				"max_angle_deg": 7.5,
				"stiff_mult": 2.6,
				"damp_mult": 1.35,
				"grav_mult": 0.25,
				"wind_mult": 0.35,
			}
	return {
		"max_angle_deg": 15.0,
		"stiff_mult": 1.0,
		"damp_mult": 1.0,
		"grav_mult": 0.5,
		"wind_mult": 0.8,
	}


static func _shortest_arc_quat(from_v: Vector3, to_v: Vector3) -> Quaternion:
	var a := from_v.normalized()
	var b := to_v.normalized()
	var d := a.dot(b)
	if d >= 0.99999:
		return Quaternion.IDENTITY
	if d <= -0.99999:
		var ortho := Vector3.RIGHT if absf(a.x) < 0.9 else Vector3.UP
		return Quaternion(a.cross(ortho).normalized(), PI)
	var axis := a.cross(b).normalized()
	return Quaternion(axis, acos(clampf(d, -1.0, 1.0)))
