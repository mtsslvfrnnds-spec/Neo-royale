class_name RemotePlayerManager
extends Node3D
## Gerencia os avatares 3D em tempo real dos jogadores remotos (primos/amigos) na Ilha Verde (v8).
## Usa o modelo real da Heroína Base v3 + HeroinaSkinApplier + HeroinaAnimationLoader + Jetpack 3D,
## interpolação suave (lerp 12x), nameplate com barra de vida e hitboxes de corpo/cabeça na layer 3 (shot).

const HEROINA_GLB_PATH := "res://assets/characters/heroina.glb"
const JETPACK_GLB_PATH := "res://assets/equipment/jetpack_universal.glb"

var _heroina_scene: PackedScene = null
var _jetpack_scene: PackedScene = null
var _players: Dictionary = {} # player_id -> Dictionary


func _ready() -> void:
	if ResourceLoader.exists(HEROINA_GLB_PATH):
		_heroina_scene = load(HEROINA_GLB_PATH) as PackedScene
	if ResourceLoader.exists(JETPACK_GLB_PATH):
		_jetpack_scene = load(JETPACK_GLB_PATH) as PackedScene


func _exit_tree() -> void:
	clear_all()


func clear_all() -> void:
	for pid in _players.keys():
		var rec: Dictionary = _players[pid]
		var root: Node = rec.get("root") as Node
		if root != null and is_instance_valid(root):
			root.queue_free()
	_players.clear()


func get_remote_player_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for pid in _players.keys():
		var rec: Dictionary = _players[pid]
		if bool(rec.get("alive", true)):
			var root := rec.get("root") as Node3D
			if root != null and is_instance_valid(root):
				out.append(root.global_position)
	return out


func update_remote_state(player_id: String, state: Dictionary) -> void:
	if player_id == "":
		return
	var rec: Dictionary
	if not _players.has(player_id):
		if bool(state.get("hp_only", false)):
			return
		rec = _spawn_remote_player(player_id, state)
		if rec.is_empty():
			return
		_players[player_id] = rec
	else:
		rec = _players[player_id]

	# Atualização de HP/Escudo apenas (ex: após player_damaged)
	if state.has("hp"):
		rec["hp"] = float(state.get("hp", rec.get("hp", 100.0)))
	if state.has("shield"):
		rec["shield"] = float(state.get("shield", rec.get("shield", 0.0)))
	if state.has("alive"):
		rec["alive"] = bool(state.get("alive", true))
		var root_n := rec.get("root") as Node3D
		if root_n != null and is_instance_valid(root_n):
			root_n.visible = bool(rec["alive"])

	_refresh_nameplate(rec)

	if bool(state.get("hp_only", false)):
		return

	var pos_val: Variant = state.get("pos", null)
	if typeof(pos_val) == TYPE_ARRAY and (pos_val as Array).size() >= 3:
		var pa := pos_val as Array
		rec["target_pos"] = Vector3(float(pa[0]), float(pa[1]), float(pa[2]))
	if state.has("yaw"):
		rec["target_yaw"] = float(state.get("yaw", 0.0))

	var new_anim := str(state.get("anim", "Idle"))
	if new_anim != str(rec.get("anim", "")):
		rec["anim"] = new_anim
		_play_remote_anim(rec, new_anim)

	var new_char := str(state.get("char_id", ""))
	if new_char != "" and new_char != str(rec.get("char_id", "")):
		rec["char_id"] = new_char
		var mdl := rec.get("model") as Node3D
		if mdl != null and is_instance_valid(mdl):
			HeroinaSkinApplier.apply_character_skin(mdl, new_char)


func remove_remote_player(player_id: String) -> void:
	if not _players.has(player_id):
		return
	var rec: Dictionary = _players[player_id]
	var root := rec.get("root") as Node
	if root != null and is_instance_valid(root):
		root.queue_free()
	_players.erase(player_id)


func mark_eliminated(player_id: String) -> void:
	if not _players.has(player_id):
		return
	var rec: Dictionary = _players[player_id]
	rec["alive"] = false
	rec["hp"] = 0.0
	rec["shield"] = 0.0
	var root := rec.get("root") as Node3D
	if root != null and is_instance_valid(root):
		root.visible = false


func _spawn_remote_player(player_id: String, state: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "RemotePlayer_" + player_id.substr(0, 12)
	add_child(root)

	var pos_val: Variant = state.get("pos", [0.0, 20.0, 0.0])
	var init_pos := Vector3(0.0, 20.0, 0.0)
	if typeof(pos_val) == TYPE_ARRAY and (pos_val as Array).size() >= 3:
		var pa := pos_val as Array
		init_pos = Vector3(float(pa[0]), float(pa[1]), float(pa[2]))
	root.global_position = init_pos

	var visual := Node3D.new()
	visual.name = "VisualRoot"
	root.add_child(visual)

	var nick := str(state.get("nickname", "Jogador"))
	var char_id := str(state.get("char_id", "char_ayla"))
	var jp_skin := str(state.get("jetpack_skin", "jetpack_universal"))

	var model: Node3D = null
	var anim_player: AnimationPlayer = null
	if _heroina_scene != null:
		model = _heroina_scene.instantiate() as Node3D
		if model != null:
			model.name = "HeroinaModel"
			visual.add_child(model)
			HeroinaAnimationLoader.attach_to_heroina(model)
			HeroinaSkinApplier.apply_character_skin(model, char_id)
			anim_player = HeroinaAnimationLoader._find_animation_player(model)
			if anim_player != null and anim_player.has_animation("Idle"):
				anim_player.play("Idle")

	# Jetpack 3D acoplado
	if _jetpack_scene != null:
		var jp := _jetpack_scene.instantiate() as Node3D
		if jp != null:
			jp.name = "RemoteJetpack"
			var socket := visual.find_child("JetpackSocket", true, false) as Node3D
			if socket != null:
				socket.add_child(jp)
				jp.position = Vector3.ZERO
			else:
				visual.add_child(jp)
				jp.position = Vector3(0.0, 1.18, -0.18)
			HeroinaSkinApplier.apply_jetpack_skin(jp, jp_skin)

	# Hitboxes na layer 3 (bit 4 = "shot") para raycast de tiro detectar corpo e headshot!
	var body_hit := StaticBody3D.new()
	body_hit.name = "BodyHitbox"
	body_hit.collision_layer = 4
	body_hit.collision_mask = 0
	body_hit.add_to_group("remote_player")
	body_hit.set_meta("remote_player_id", player_id)
	body_hit.set_meta("is_headshot", false)
	var b_cs := CollisionShape3D.new()
	var b_cap := CapsuleShape3D.new()
	b_cap.radius = 0.40
	b_cap.height = 1.28
	b_cs.shape = b_cap
	b_cs.position = Vector3(0.0, 0.72, 0.0)
	body_hit.add_child(b_cs)
	root.add_child(body_hit)

	var head_hit := StaticBody3D.new()
	head_hit.name = "HeadHitbox"
	head_hit.collision_layer = 4
	head_hit.collision_mask = 0
	head_hit.add_to_group("remote_player")
	head_hit.set_meta("remote_player_id", player_id)
	head_hit.set_meta("is_headshot", true)
	var h_cs := CollisionShape3D.new()
	var h_sph := SphereShape3D.new()
	h_sph.radius = 0.27
	h_cs.shape = h_sph
	h_cs.position = Vector3(0.0, 1.54, 0.0)
	head_hit.add_child(h_cs)
	root.add_child(head_hit)

	# Nameplate + Barra de Vida flutuante (Label3D billboard leve)
	var name_lbl := Label3D.new()
	name_lbl.name = "NameLabel"
	name_lbl.text = nick
	name_lbl.position = Vector3(0.0, 2.18, 0.0)
	name_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_lbl.no_depth_test = true
	name_lbl.font_size = 38
	name_lbl.pixel_size = 0.0065
	name_lbl.modulate = Color("#F8FAFC")
	name_lbl.outline_modulate = Color(0.02, 0.06, 0.12, 0.95)
	name_lbl.outline_size = 10
	root.add_child(name_lbl)

	var hp_lbl := Label3D.new()
	hp_lbl.name = "HpBarLabel"
	hp_lbl.position = Vector3(0.0, 1.94, 0.0)
	hp_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	hp_lbl.no_depth_test = true
	hp_lbl.font_size = 26
	hp_lbl.pixel_size = 0.0055
	hp_lbl.modulate = Color("#34D399")
	hp_lbl.outline_modulate = Color(0.02, 0.06, 0.12, 0.95)
	hp_lbl.outline_size = 8
	root.add_child(hp_lbl)

	var rec := {
		"id": player_id,
		"nickname": nick,
		"char_id": char_id,
		"jetpack_skin": jp_skin,
		"root": root,
		"visual": visual,
		"model": model,
		"anim_player": anim_player,
		"name_lbl": name_lbl,
		"hp_lbl": hp_lbl,
		"target_pos": init_pos,
		"target_yaw": float(state.get("yaw", 0.0)),
		"anim": "Idle",
		"hp": float(state.get("hp", 100.0)),
		"shield": float(state.get("shield", 50.0)),
		"alive": true,
	}
	_refresh_nameplate(rec)
	return rec


func _refresh_nameplate(rec: Dictionary) -> void:
	var hp_lbl := rec.get("hp_lbl") as Label3D
	if hp_lbl == null or not is_instance_valid(hp_lbl):
		return
	var hp := clampf(float(rec.get("hp", 100.0)), 0.0, 100.0)
	var sh := clampf(float(rec.get("shield", 0.0)), 0.0, 100.0)
	var filled := int(round(hp / 12.5))
	var bar := "█".repeat(clampi(filled, 0, 8)) + "░".repeat(clampi(8 - filled, 0, 8))
	if sh > 0.0:
		hp_lbl.text = "%s  %d HP | %d SH" % [bar, int(round(hp)), int(round(sh))]
		hp_lbl.modulate = Color("#38BDF8")
	else:
		hp_lbl.text = "%s  %d HP" % [bar, int(round(hp))]
		hp_lbl.modulate = Color("#34D399") if hp > 45.0 else Color("#F87171")


func _play_remote_anim(rec: Dictionary, anim_name: String) -> void:
	var ap := rec.get("anim_player") as AnimationPlayer
	if ap == null or not is_instance_valid(ap):
		return
	if ap.has_animation(anim_name):
		ap.play(anim_name, 0.12)
	elif ap.has_animation("Idle"):
		ap.play("Idle", 0.15)


func _process(delta: float) -> void:
	var t := clampf(delta * 12.0, 0.0, 1.0)
	for pid in _players.keys():
		var rec: Dictionary = _players[pid]
		var root := rec.get("root") as Node3D
		var visual := rec.get("visual") as Node3D
		if root == null or not is_instance_valid(root):
			continue
		var tgt_pos: Vector3 = rec.get("target_pos", root.global_position)
		if root.global_position.distance_squared_to(tgt_pos) > 400.0:
			root.global_position = tgt_pos
		else:
			root.global_position = root.global_position.lerp(tgt_pos, t)
		if visual != null and is_instance_valid(visual):
			var tgt_yaw: float = float(rec.get("target_yaw", 0.0))
			visual.rotation.y = lerp_angle(visual.rotation.y, tgt_yaw, t)


## Helper para screenshot de QA (v8)
func spawn_preview_remote_player(player_id: String, nickname: String, char_id: String, jetpack_skin: String, pos: Vector3, yaw: float, hp: float = 82.0, shield: float = 35.0) -> void:
	update_remote_state(player_id, {
		"player_id": player_id,
		"nickname": nickname,
		"char_id": char_id,
		"jetpack_skin": jetpack_skin,
		"pos": [pos.x, pos.y, pos.z],
		"yaw": yaw,
		"anim": "Idle",
		"hp": hp,
		"shield": shield,
		"alive": true,
	})
