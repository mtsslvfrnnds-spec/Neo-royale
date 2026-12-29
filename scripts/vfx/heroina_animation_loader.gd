class_name HeroinaAnimationLoader
extends Node

## Carregador modular de animações mocap (SkeletonProfileHumanoid) para a Heroína Base v3.
## Conecta clipes fluidos de ual1_standard, ual2_combat, mesh2motion_rifle_combat e flight_animations
## diretamente no AnimationPlayer da heroina.glb (%GeneralSkeleton).

const PACK_UAL1 := "res://assets/animations/ual1_standard.glb"
const PACK_UAL2 := "res://assets/animations/ual2_combat.glb"
const PACK_M2M := "res://assets/animations/mesh2motion_rifle_combat.glb"
const PACK_FLIGHT := "res://assets/animations/flight_animations.glb"

## Manifesto oficial de clipes: [nome_destino, pack_primario, anim_primaria, pack_fallback, anim_fallback, loop_mode]
const CLIP_SPECS: Array[Dictionary] = [
	{"name": &"Idle", "pack": PACK_UAL1, "source": "Idle", "loop": Animation.LOOP_LINEAR},
	{"name": &"Walk", "pack": PACK_UAL1, "source": "Walk", "loop": Animation.LOOP_LINEAR},
	{"name": &"Run", "pack": PACK_UAL1, "source": "Jog_Fwd", "loop": Animation.LOOP_LINEAR},
	{"name": &"Sprint", "pack": PACK_UAL1, "source": "Sprint", "loop": Animation.LOOP_LINEAR},
	{"name": &"Jump", "pack": PACK_UAL1, "source": "Jump_Start", "fallback_pack": PACK_UAL1, "fallback_source": "Jump", "loop": Animation.LOOP_NONE},
	{"name": &"Fall", "pack": PACK_M2M, "source": "Freefall", "loop": Animation.LOOP_LINEAR},
	{"name": &"Roll", "pack": PACK_UAL1, "source": "Roll", "loop": Animation.LOOP_NONE},
	{"name": &"Slide", "pack": PACK_UAL2, "source": "Slide", "loop": Animation.LOOP_NONE},
	{"name": &"Crouch_Idle", "pack": PACK_UAL1, "source": "Crouch_Idle", "loop": Animation.LOOP_LINEAR},
	{"name": &"Crouch_Walk", "pack": PACK_UAL1, "source": "Crouch_Fwd", "loop": Animation.LOOP_LINEAR},
	{"name": &"Rifle_Idle", "pack": PACK_M2M, "source": "Rifle_Idle", "loop": Animation.LOOP_LINEAR},
	{"name": &"Rifle_Run", "pack": PACK_M2M, "source": "Rifle_Run", "loop": Animation.LOOP_LINEAR},
	{"name": &"Rifle_Fire", "pack": PACK_M2M, "source": "Rifle_Fire", "loop": Animation.LOOP_NONE},
	{"name": &"Rifle_Reload", "pack": PACK_M2M, "source": "Rifle_Reload", "loop": Animation.LOOP_NONE},
	{"name": &"Heal", "pack": PACK_UAL2, "source": "Consume", "fallback_pack": PACK_M2M, "fallback_source": "Consume", "loop": Animation.LOOP_NONE},
	{"name": &"Revive", "pack": PACK_UAL1, "source": "Fixing_Kneeling", "loop": Animation.LOOP_LINEAR},
	# Clipes de voo (carregados automaticamente se flight_animations.glb estiver disponível)
	{"name": &"Skydive_Freefall", "pack": PACK_FLIGHT, "source": "Skydive_Freefall", "loop": Animation.LOOP_LINEAR, "optional": true},
	{"name": &"Jetpack_Hover", "pack": PACK_FLIGHT, "source": "Jetpack_Hover", "loop": Animation.LOOP_LINEAR, "optional": true},
	{"name": &"Jetpack_Fly_Fwd", "pack": PACK_FLIGHT, "source": "Jetpack_Fly_Fwd", "loop": Animation.LOOP_LINEAR, "optional": true},
	{"name": &"Jetpack_Dash_Air", "pack": PACK_FLIGHT, "source": "Jetpack_Dash_Air", "loop": Animation.LOOP_NONE, "optional": true},
]

@export var auto_load_on_ready: bool = true
@export var target_animation_player_path: NodePath
@export var library_name: StringName = &""

static var _cached_library: AnimationLibrary = null
static var _cached_heroina_scene: PackedScene = null

var loaded_clip_names: Array[StringName] = []


static func get_cached_heroina_scene(path: String = "res://assets/characters/heroina.glb") -> PackedScene:
	if _cached_heroina_scene != null:
		return _cached_heroina_scene
	if ResourceLoader.exists(path):
		_cached_heroina_scene = load(path) as PackedScene
	return _cached_heroina_scene


func _ready() -> void:
	if not auto_load_on_ready:
		return
	var ap := _resolve_animation_player()
	if ap != null:
		load_animations_into(ap, library_name)


func _resolve_animation_player() -> AnimationPlayer:
	if not target_animation_player_path.is_empty():
		var n := get_node_or_null(target_animation_player_path)
		if n is AnimationPlayer:
			return n
	var parent := get_parent()
	if parent != null:
		var found := _find_animation_player(parent)
		if found != null:
			return found
	return null


static func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var res := _find_animation_player(child)
		if res != null:
			return res
	return null


## Constrói uma AnimationLibrary completa com todos os clipes disponíveis, normalizados para %GeneralSkeleton.
static func build_animation_library() -> AnimationLibrary:
	if _cached_library != null:
		return _cached_library
	var lib := AnimationLibrary.new()
	var pack_cache: Dictionary = {}

	for spec in CLIP_SPECS:
		var anim := _extract_animation(spec["pack"], spec["source"], pack_cache)
		if anim == null and spec.has("fallback_pack") and spec.has("fallback_source"):
			anim = _extract_animation(spec["fallback_pack"], spec["fallback_source"], pack_cache)
		if anim == null:
			if not spec.get("optional", false):
				push_warning("HeroinaAnimationLoader: clipe '%s' não encontrado em %s." % [spec["name"], spec["pack"]])
			continue
		var dup: Animation = anim.duplicate(true)
		dup.loop_mode = spec["loop"]
		_normalize_skeleton_tracks(dup)
		lib.add_animation(spec["name"], dup)

	for pack_path in pack_cache.keys():
		var inst: Node = pack_cache[pack_path].get("root")
		if is_instance_valid(inst):
			inst.free()

	_cached_library = lib
	return lib


## Carrega e registra a AnimationLibrary no AnimationPlayer alvo. Retorna a quantidade de clipes carregados.
func load_animations_into(anim_player: AnimationPlayer, lib_name: StringName = &"") -> int:
	if anim_player == null:
		push_warning("HeroinaAnimationLoader: AnimationPlayer nulo.")
		return 0
	var lib := build_animation_library()
	if anim_player.has_animation_library(lib_name):
		anim_player.remove_animation_library(lib_name)
	anim_player.add_animation_library(lib_name, lib)
	loaded_clip_names.clear()
	for anim_name in lib.get_animation_list():
		loaded_clip_names.append(anim_name)
	return loaded_clip_names.size()


## Helper estático rápido para anexar todas as animações a uma instância de heroina.glb.
static func attach_to_heroina(heroina_root: Node, lib_name: StringName = &"") -> int:
	var ap := _find_animation_player(heroina_root)
	if ap == null:
		ap = AnimationPlayer.new()
		ap.name = "AnimationPlayer"
		heroina_root.add_child(ap)
	var lib := build_animation_library()
	if ap.has_animation_library(lib_name):
		ap.remove_animation_library(lib_name)
	ap.add_animation_library(lib_name, lib)
	return lib.get_animation_list().size()


static func _extract_animation(pack_path: String, anim_name: String, cache: Dictionary) -> Animation:
	if not ResourceLoader.exists(pack_path):
		return null
	if not cache.has(pack_path):
		var ps := load(pack_path) as PackedScene
		if ps == null:
			cache[pack_path] = {"root": null, "ap": null}
		else:
			var inst := ps.instantiate()
			var ap := _find_animation_player(inst)
			cache[pack_path] = {"root": inst, "ap": ap}
	var entry: Dictionary = cache[pack_path]
	var ap: AnimationPlayer = entry.get("ap")
	if ap == null:
		return null
	if ap.has_animation(anim_name):
		return ap.get_animation(anim_name)
	return null


static func _normalize_skeleton_tracks(anim: Animation) -> void:
	for i in range(anim.get_track_count()):
		var tpath := anim.track_get_path(i)
		var subnames := tpath.get_concatenated_subnames()
		if subnames.is_empty():
			continue
		var node_part := tpath.get_concatenated_names()
		if node_part != "%GeneralSkeleton" and (node_part.ends_with("GeneralSkeleton") or node_part.ends_with("Skeleton3D")):
			anim.track_set_path(i, NodePath("%GeneralSkeleton:" + subnames))


## Pose de exibição compartilhada entre Lobby e Loja.
## Mantém a animação da parte superior do Idle e não altera os clipes da partida.
static var _cached_preview_idle: Animation = null


static func play_preview_idle(hero: Node3D) -> void:
	var ap := _find_animation_player(hero)
	if ap == null:
		return
	var skel := hero.find_child("GeneralSkeleton", true, false) as Skeleton3D
	var body := hero.find_child("Body", true, false) as MeshInstance3D
	if skel == null or body == null or body.skin == null:
		if ap.has_animation("Idle"):
			ap.play("Idle")
		return
	if _cached_preview_idle == null:
		_cached_preview_idle = _build_preview_idle(ap, skel, body)
	if _cached_preview_idle == null:
		if ap.has_animation("Idle"):
			ap.play("Idle")
		return
	if not ap.has_animation_library(&"preview"):
		var lib := AnimationLibrary.new()
		lib.add_animation(&"Idle", _cached_preview_idle)
		ap.add_animation_library(&"preview", lib)
	ap.play(&"preview/Idle")
	ap.seek(0.0, true)


static func _preview_bind(skin: Skin, bone_name: String) -> Transform3D:
	for b in range(skin.get_bind_count()):
		if str(skin.get_bind_name(b)) == bone_name:
			return skin.get_bind_pose(b)
	return Transform3D.IDENTITY


static func _preview_set_basis(skel: Skeleton3D, bone: int, basis: Basis) -> void:
	var parent := skel.get_bone_parent(bone)
	var local := basis
	if parent >= 0:
		local = skel.get_bone_global_pose(parent).basis.inverse() * basis
	skel.set_bone_pose_rotation(bone, local.orthonormalized().get_rotation_quaternion())


static func _preview_frame(segment: Vector3, lateral: Vector3) -> Basis:
	var y := segment.normalized()
	var x := (lateral - y * lateral.dot(y)).normalized()
	var z := x.cross(y).normalized()
	x = y.cross(z).normalized()
	return Basis(x, y, z)


static func _preview_remove_tracks(anim: Animation, bones: Array[String]) -> void:
	for i in range(anim.get_track_count() - 1, -1, -1):
		var name := str(anim.track_get_path(i).get_concatenated_subnames())
		if bones.has(name):
			anim.remove_track(i)


static func _preview_write_bone(anim: Animation, skel: Skeleton3D, bone: int) -> void:
	var path := NodePath("%GeneralSkeleton:" + skel.get_bone_name(bone))
	# Mantém o comprimento original das pernas: apenas raiz e pelve usam trilhas de posição.
	# O AnimationPlayer multiplica essas trilhas pela escala de movimento do esqueleto.
	if skel.get_bone_name(bone) in ["Root", "Hips"]:
		var pos := anim.add_track(Animation.TYPE_POSITION_3D)
		anim.track_set_path(pos, path)
		var motion_scale := skel.motion_scale if not is_zero_approx(skel.motion_scale) else 1.0
		anim.position_track_insert_key(pos, 0.0, skel.get_bone_pose_position(bone) / motion_scale)
	var rot := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(rot, path)
	anim.rotation_track_insert_key(rot, 0.0, skel.get_bone_pose_rotation(bone))


static func _build_preview_idle(ap: AnimationPlayer, skel: Skeleton3D, body: MeshInstance3D) -> Animation:
	if not ap.has_animation("Idle"):
		return null
	var names: Array[String] = ["Root", "Hips"]
	for side in ["Left", "Right"]:
		for part in ["UpperLeg", "LowerLeg", "Foot", "Toes"]:
			names.append(side + part)
	for name in names:
		if skel.find_bone(name) < 0:
			return null

	var shoe_vertices := PackedVector3Array()
	for s in range(body.mesh.get_surface_count()):
		var mat := body.mesh.surface_get_material(s)
		if mat != null and mat.resource_name.contains("Shoes"):
			var arr := body.mesh.surface_get_arrays(s)
			shoe_vertices.append_array(arr[Mesh.ARRAY_VERTEX])
	if shoe_vertices.is_empty():
		return null

	var source := ap.get_animation("Idle")
	var anim := source.duplicate(true) as Animation
	anim.loop_mode = Animation.LOOP_LINEAR
	ap.play("Idle")
	ap.seek(0.0, true)

	var root_i := skel.find_bone("Root")
	var hips := skel.find_bone("Hips")
	skel.set_bone_pose_position(root_i, skel.get_bone_rest(root_i).origin)
	skel.set_bone_pose_rotation(root_i, skel.get_bone_rest(root_i).basis.get_rotation_quaternion())
	skel.set_bone_pose_position(hips, skel.get_bone_rest(hips).origin)
	# Pelve de frente, mantendo a respiração e os movimentos do tronco
	skel.set_bone_pose_rotation(hips, skel.get_bone_rest(hips).basis.get_rotation_quaternion())

	var feet: Dictionary = {}
	var hip_heights: Array[float] = []
	for side in ["Left", "Right"]:
		var sign_x := 1.0 if side == "Left" else -1.0
		var upper := skel.find_bone(side + "UpperLeg")
		var lower := skel.find_bone(side + "LowerLeg")
		var foot := skel.find_bone(side + "Foot")
		var toes := skel.find_bone(side + "Toes")
		for b in [upper, lower, foot, toes]:
			skel.reset_bone_pose(b)

		var yaw := Basis(Vector3.UP, deg_to_rad(3.0 * sign_x))
		# A importação do modelo alterou o repouso dos pés sem alterar a malha.
		# Usar a matriz de bind real deixa a sola, e não apenas o osso, horizontal.
		var foot_bind := _preview_bind(body.skin, side + "Foot")
		var toe_bind := _preview_bind(body.skin, side + "Toes")
		var foot_basis := yaw * foot_bind.basis.inverse()
		var toe_basis := yaw * toe_bind.basis.inverse()
		var min_sole := INF
		for v in shoe_vertices:
			if (side == "Left") == (v.x > 0.0):
				min_sole = minf(min_sole, (foot_basis * (foot_bind * v)).y)
		var target := Vector3(0.105 * sign_x, -min_sole, -0.025)
		feet[side] = {"target": target, "yaw": yaw, "foot": foot_basis, "toes": toe_basis}

		var a := skel.get_bone_global_rest(upper).origin
		var b0 := skel.get_bone_global_rest(lower).origin
		var c := skel.get_bone_global_rest(foot).origin
		var l1 := a.distance_to(b0)
		var l2 := b0.distance_to(c)
		var hip_joint := skel.get_bone_global_pose(upper).origin
		var horizontal := Vector2(target.x - hip_joint.x, target.z - hip_joint.z).length()
		var extension := (l1 + l2) * 0.994
		var vertical := sqrt(maxf(0.0, extension * extension - horizontal * horizontal))
		hip_heights.append(target.y + vertical - (hip_joint.y - skel.get_bone_global_pose(hips).origin.y))

	var hp := skel.get_bone_pose_position(hips)
	hp.y = minf(hip_heights[0], hip_heights[1])
	skel.set_bone_pose_position(hips, hp)

	for side in ["Left", "Right"]:
		var upper := skel.find_bone(side + "UpperLeg")
		var lower := skel.find_bone(side + "LowerLeg")
		var foot := skel.find_bone(side + "Foot")
		var toes := skel.find_bone(side + "Toes")
		var data: Dictionary = feet[side]
		var target: Vector3 = data["target"]
		var yaw: Basis = data["yaw"]
		var ra := skel.get_bone_global_rest(upper).origin
		var rb := skel.get_bone_global_rest(lower).origin
		var rc := skel.get_bone_global_rest(foot).origin
		var l1 := ra.distance_to(rb)
		var l2 := rb.distance_to(rc)
		var a := skel.get_bone_global_pose(upper).origin
		var d := minf(a.distance_to(target), l1 + l2 - 0.0001)
		var dir := (target - a).normalized()
		var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
		var height := sqrt(maxf(0.0, l1 * l1 - along * along))
		var pole := yaw * Vector3.BACK
		var bend := (pole - dir * pole.dot(dir)).normalized()
		var knee := a + dir * along + bend * height
		var lateral := yaw * Vector3.RIGHT

		var upper_delta := _preview_frame(knee - a, lateral) * _preview_frame(rb - ra, Vector3.RIGHT).inverse()
		_preview_set_basis(skel, upper, upper_delta * skel.get_bone_global_rest(upper).basis)
		var lower_delta := _preview_frame(target - knee, lateral) * _preview_frame(rc - rb, Vector3.RIGHT).inverse()
		_preview_set_basis(skel, lower, lower_delta * skel.get_bone_global_rest(lower).basis)
		_preview_set_basis(skel, foot, data["foot"])
		_preview_set_basis(skel, toes, data["toes"])

	_preview_remove_tracks(anim, names)
	for name in names:
		_preview_write_bone(anim, skel, skel.find_bone(name))
	_preview_apply_breathing_loop(anim, skel)
	return anim


static func _preview_apply_breathing_loop(anim: Animation, skel: Skeleton3D) -> void:
	# Respiração suave e natural (~3.0s) no tronco, ombros, braços e cabeça,
	# preservando 100% os pés retos e plantados no chão.
	const CYCLE := 3.0
	const STEPS := 12
	anim.length = CYCLE
	anim.loop_mode = Animation.LOOP_LINEAR
	var breath_specs: Array[Dictionary] = [
		{"bone": "Spine", "pitch": 0.024, "yaw": 0.008, "roll": 0.006, "phase": 0.0},
		{"bone": "Chest", "pitch": 0.036, "yaw": 0.010, "roll": 0.008, "phase": 0.25},
		{"bone": "UpperChest", "pitch": 0.028, "yaw": 0.008, "roll": 0.006, "phase": 0.4},
		{"bone": "LeftShoulder", "pitch": 0.012, "yaw": 0.0, "roll": 0.030, "phase": 0.35},
		{"bone": "RightShoulder", "pitch": 0.012, "yaw": 0.0, "roll": -0.030, "phase": 0.35},
		{"bone": "LeftUpperArm", "pitch": 0.018, "yaw": 0.012, "roll": -0.022, "phase": 0.55},
		{"bone": "RightUpperArm", "pitch": 0.018, "yaw": -0.012, "roll": 0.022, "phase": 0.55},
		{"bone": "Neck", "pitch": -0.016, "yaw": 0.014, "roll": 0.006, "phase": 0.65},
		{"bone": "Head", "pitch": -0.014, "yaw": 0.022, "roll": 0.010, "phase": 0.85},
	]
	var bone_names: Array[String] = []
	for sp in breath_specs:
		bone_names.append(str(sp["bone"]))
	_preview_remove_tracks(anim, bone_names)

	for sp in breath_specs:
		var bname := str(sp["bone"])
		var bi := skel.find_bone(bname)
		if bi < 0:
			continue
		var base_q := skel.get_bone_pose_rotation(bi)
		var track := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track, NodePath("%GeneralSkeleton:" + bname))
		anim.track_set_interpolation_type(track, Animation.INTERPOLATION_CUBIC)
		var amp_p := float(sp["pitch"])
		var amp_y := float(sp["yaw"])
		var amp_r := float(sp["roll"])
		var phase := float(sp["phase"])
		for step in range(STEPS + 1):
			var t := (float(step) / float(STEPS)) * CYCLE
			var w := (float(step) / float(STEPS)) * TAU
			var s_breath := sin(w - phase)
			var s_gentle := sin(w + phase * 0.7)
			var delta_q := Quaternion.from_euler(Vector3(amp_p * s_breath, amp_y * s_gentle, amp_r * s_breath))
			var q := (base_q * delta_q).normalized()
			anim.rotation_track_insert_key(track, t, q)
