class_name BotManager
extends Node3D
## Gerenciador de Bots 3D na Ilha Verde (v11 — Personagens Reais do Jogo + Parceiro Duo IA):
## - Todos os bots usam os personagens jogáveis reais (Ayla, Kira Neon, Sora Solar, Nyx Eclipse)
##   instanciados via HeroinaAnimationLoader (cacheado, sem lag) + HeroinaSkinApplier.
## - Suporte completo a Parceiro IA no modo Ranqueada Duo (segue o jogador, sem fogo amigo, atira em inimigos).
## - IA com máquina de estados: PATROL -> MOVE_TO_SAFE -> COMBAT / FOLLOW_ALLY.
## - Hitboxes na camada física 3 (layer 4) para detecção precisa de corpo e Headshot.

signal bot_hit(bot_id: int, damage: int, is_headshot: bool, world_pos: Vector3, hp_left: int, shield_left: int)
signal bot_eliminated(bot_name: String, weapon_name: String, killer_name: String, world_pos: Vector3, attacker_is_player: bool)
signal bot_fired(origin: Vector3, target: Vector3, color: Color)

enum BotState {
	PATROL = 0,
	MOVE_TO_SAFE = 1,
	COMBAT = 2,
	FOLLOW_ALLY = 3,
}

const DEFAULT_BOT_COUNT: int = 16
const BOT_DETECT_PLAYER_DIST: float = 65.0
const BOT_DETECT_BOT_DIST: float = 42.0
const HEROINA_GLB_PATH := "res://assets/characters/heroina.glb"

const CHARACTER_ROSTER: Array[Dictionary] = [
	{"id": "char_ayla", "label": "Ayla", "accent": Color("#38BDF8")},
	{"id": "char_kira", "label": "Kira Neon", "accent": Color("#22F2E8")},
	{"id": "char_sora", "label": "Sora Solar", "accent": Color("#FACC15")},
	{"id": "char_nyx", "label": "Nyx Eclipse", "accent": Color("#C084FC")},
]

const BOT_NAMES: Array[String] = [
	"Ayla_BR", "Kira_Vex", "Sora_Sun", "Nyx_Shadow",
	"Ayla_Jet", "Kira_Pulse", "Sora_Ace", "Nyx_Eclipse",
	"Ayla_Pro", "Kira_GG", "Sora_Nova", "Nyx_SA",
	"Ayla_Flux", "Kira_Neon", "Sora_Gold", "Nyx_Void",
]

var bots: Array[Dictionary] = []
var duo_ally_bot: Dictionary = {}
var _next_bot_id: int = 1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _loot_system: LootSystem = null
var _player: CharacterBody3D = null
var _spawn_markers: Array[Vector3] = []
var _regrounded: bool = false
var _storm_tick_accum: float = 0.0

var zone_center: Vector2 = Vector2.ZERO
var zone_radius: float = 800.0
var zone_dps: float = 1.0
var player_is_grounded: bool = false


func setup(pois: Array[Dictionary], player_ref: CharacterBody3D, loot_ref: LootSystem, spawn_markers: Array[Vector3] = [], bot_count: int = DEFAULT_BOT_COUNT) -> void:
	clear_all()
	_rng.seed = 20260531
	_player = player_ref
	_loot_system = loot_ref
	_spawn_markers = spawn_markers
	_regrounded = false

	# Pre-aquecer cena da Heroína em cache 1 única vez
	HeroinaAnimationLoader.get_cached_heroina_scene(HEROINA_GLB_PATH)

	for i in range(bot_count):
		var poi: Dictionary = pois[i % pois.size()]
		var c2: Vector2 = poi["pos"]
		var rad: float = float(poi["radius"])
		var ang := _rng.randf_range(0.0, TAU)
		var dist := _rng.randf_range(12.0, minf(rad * 0.55, 65.0))
		var wx := c2.x + cos(ang) * dist
		var wz := c2.y + sin(ang) * dist
		var wy := _get_terrain_height(wx, wz)
		var roster_entry: Dictionary = CHARACTER_ROSTER[i % CHARACTER_ROSTER.size()]
		var bname := BOT_NAMES[i % BOT_NAMES.size()]
		_create_bot(Vector3(wx, wy, wz), bname, c2, rad, str(roster_entry["id"]), false)


func spawn_duo_ai_partner(world_pos: Vector3, player_char_id: String = "char_ayla") -> Dictionary:
	# Escolhe um personagem diferente do jogador para o Parceiro Duo IA
	var partner_entry: Dictionary = CHARACTER_ROSTER[1]
	for entry in CHARACTER_ROSTER:
		if str(entry["id"]) != player_char_id:
			partner_entry = entry
			break
	var gy := _get_terrain_height(world_pos.x, world_pos.z)
	var pos := Vector3(world_pos.x, gy, world_pos.z)
	var pname := str(partner_entry["label"]) + " (DUO)"
	duo_ally_bot = _create_bot(pos, pname, Vector2(pos.x, pos.z), 40.0, str(partner_entry["id"]), true)
	return duo_ally_bot


func get_duo_ally_info() -> Dictionary:
	if duo_ally_bot.is_empty():
		return {}
	var node := duo_ally_bot.get("node") as Node3D
	return {
		"name": str(duo_ally_bot.get("name", "Parceiro Duo")),
		"char_id": str(duo_ally_bot.get("char_id", "char_kira")),
		"hp": int(duo_ally_bot.get("hp", 100)),
		"max_hp": int(duo_ally_bot.get("max_hp", 100)),
		"shield": int(duo_ally_bot.get("shield", 50)),
		"max_shield": int(duo_ally_bot.get("max_shield", 50)),
		"alive": bool(duo_ally_bot.get("alive", false)),
		"pos": node.global_position if is_instance_valid(node) else Vector3.ZERO,
	}


func clear_all() -> void:
	for b in bots:
		var n := b.get("node") as Node3D
		if is_instance_valid(n):
			if n.get_parent() == self:
				remove_child(n)
			n.free()
	bots.clear()
	duo_ally_bot = {}


func _exit_tree() -> void:
	clear_all()


func update_zone(center: Vector2, radius: float, dps: float, grounded: bool) -> void:
	zone_center = center
	zone_radius = radius
	zone_dps = dps
	player_is_grounded = grounded


func spawn_bot_at(world_pos: Vector3, bot_name: String = "Kira_Vex", face_pos: Vector3 = Vector3.ZERO, char_id: String = "") -> Dictionary:
	var gy := _get_terrain_height(world_pos.x, world_pos.z)
	var pos := Vector3(world_pos.x, gy, world_pos.z)
	var cid := char_id if char_id != "" else str(CHARACTER_ROSTER[_next_bot_id % CHARACTER_ROSTER.size()]["id"])
	var b := _create_bot(pos, bot_name, Vector2(pos.x, pos.z), 45.0, cid, false)
	var node := b.get("node") as Node3D
	if is_instance_valid(node) and face_pos != Vector3.ZERO:
		var delta := face_pos - pos
		delta.y = 0.0
		if delta.length() > 0.1:
			node.rotation.y = atan2(delta.x, delta.z)
	return b


func get_alive_bot_count() -> int:
	var c := 0
	for b in bots:
		if bool(b.get("alive", false)) and not bool(b.get("is_ally", false)):
			c += 1
	return c


func apply_radar_highlight(origin: Vector3, radius: float, duration: float = 4.5) -> int:
	return reveal_bots_in_radius(origin, radius, duration)


func reveal_bots_in_radius(origin: Vector3, radius: float, duration: float = 4.5) -> int:
	var count := 0
	for b in bots:
		if not bool(b.get("alive", false)) or bool(b.get("is_ally", false)):
			continue
		var node := b.get("node") as Node3D
		if not is_instance_valid(node):
			continue
		if node.global_position.distance_to(origin) <= radius:
			b["radar_timer"] = duration
			var name_lbl := b.get("name_label") as Label3D
			if is_instance_valid(name_lbl):
				name_lbl.modulate = Color("#22F2E8")
			count += 1
	return count


func get_radar_revealed_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for b in bots:
		if not bool(b.get("alive", false)) or bool(b.get("is_ally", false)):
			continue
		if float(b.get("radar_timer", 0.0)) > 0.0:
			var node := b.get("node") as Node3D
			if is_instance_valid(node):
				out.append(node.global_position)
	return out


func get_bot_by_id(bot_id: int) -> Dictionary:
	for b in bots:
		if int(b.get("id", -1)) == bot_id:
			return b
	return {}


func _physics_process(delta: float) -> void:
	if not _regrounded and not bots.is_empty():
		_regrounded = true
		for b in bots:
			if not bool(b.get("alive", false)):
				continue
			var n := b.get("node") as Node3D
			if is_instance_valid(n):
				var p := n.global_position
				n.global_position = Vector3(p.x, _get_terrain_height(p.x, p.z), p.z)

	_storm_tick_accum += delta
	var do_storm_tick := false
	if _storm_tick_accum >= 0.5:
		_storm_tick_accum -= 0.5
		do_storm_tick = true

	var p_pos := _player.global_position if is_instance_valid(_player) else Vector3(99999.0, 0.0, 99999.0)

	for b in bots:
		if not bool(b.get("alive", false)):
			continue
		var node := b.get("node") as Node3D
		if not is_instance_valid(node):
			continue

		var is_ally := bool(b.get("is_ally", false))

		# Radar reveal timer (Kira Neon Pulso Radar)
		var radar_t: float = float(b.get("radar_timer", 0.0))
		if radar_t > 0.0:
			radar_t = maxf(0.0, radar_t - delta)
			b["radar_timer"] = radar_t
			if radar_t <= 0.0:
				var nl := b.get("name_label") as Label3D
				if is_instance_valid(nl):
					nl.modulate = Color("#F8FAFC")

		var pos := node.global_position
		var dist_to_player := pos.distance_to(p_pos)

		# Otimização mobile: bots distantes atualizam a cada ~0.22s
		var ai_accum := float(b.get("ai_accum", 0.0)) + delta
		var update_interval := 0.0 if (is_ally or dist_to_player < 75.0) else 0.22
		if ai_accum < update_interval:
			b["ai_accum"] = ai_accum
			continue
		var ai_dt := ai_accum
		b["ai_accum"] = 0.0

		# Dano de tempestade fora da Safe Zone
		var d_zone := Vector2(pos.x - zone_center.x, pos.z - zone_center.y).length()
		if do_storm_tick and d_zone > zone_radius + 4.0 and not is_ally:
			apply_damage(int(b["id"]), zone_dps * 0.5, false, false, "Tempestade", "Tempestade")
			if not bool(b.get("alive", false)):
				continue

		var move_dir := Vector3.ZERO
		var move_spd := 4.4

		if is_ally:
			# Parceiro Duo IA: acompanha o jogador e atira em inimigos próximos
			if is_instance_valid(_player):
				var follow_target := p_pos + Vector3(3.2, 0.0, -2.5)
				var to_follow := Vector3(follow_target.x - pos.x, 0.0, follow_target.z - pos.z)
				var fd := to_follow.length()
				if fd > 55.0:
					# Teleporta suave se ficou muito atrás após o salto de paraquedas
					var gy_tp := _get_terrain_height(follow_target.x, follow_target.z)
					node.global_position = Vector3(follow_target.x, gy_tp, follow_target.z)
					pos = node.global_position
				elif fd > 4.5:
					move_dir = to_follow / fd
					move_spd = 6.2 if fd > 14.0 else 4.8
					node.rotation.y = lerp_angle(node.rotation.y, atan2(move_dir.x, move_dir.z), clampf(ai_dt * 8.0, 0.0, 1.0))

				# Procura bot inimigo próximo para dar fogo de cobertura
				if player_is_grounded:
					var nearest_enemy := _find_nearest_enemy_bot(pos, 52.0)
					if not nearest_enemy.is_empty():
						var enode := nearest_enemy.get("node") as Node3D
						if is_instance_valid(enode):
							var to_e := enode.global_position - pos
							to_e.y = 0.0
							if to_e.length() > 0.2:
								node.rotation.y = lerp_angle(node.rotation.y, atan2(to_e.x, to_e.z), clampf(ai_dt * 9.0, 0.0, 1.0))
							var fcd_a: float = float(b.get("fire_cd", 0.9)) - ai_dt
							if fcd_a <= 0.0:
								fcd_a = _rng.randf_range(0.85, 1.45)
								var muzzle := pos + Vector3(0.0, 1.38, 0.0)
								var target_p := enode.global_position + Vector3(0.0, 1.1, 0.0)
								bot_fired.emit(muzzle, target_p, Color("#38BDF8"))
								if _rng.randf() < 0.42:
									apply_damage(int(nearest_enemy["id"]), _rng.randf_range(12.0, 20.0), false, false, "AR-24 Neo", str(b["name"]))
							b["fire_cd"] = fcd_a
		else:
			# Bot inimigo: máquina de estados
			var state: int = BotState.PATROL
			if d_zone > zone_radius * 0.88:
				state = BotState.MOVE_TO_SAFE
			elif player_is_grounded and dist_to_player < BOT_DETECT_PLAYER_DIST:
				state = BotState.COMBAT
			b["state"] = state

			if state == BotState.MOVE_TO_SAFE:
				var to_c := Vector3(zone_center.x - pos.x, 0.0, zone_center.y - pos.z)
				if to_c.length() > 1.0:
					move_dir = to_c.normalized()
					node.rotation.y = lerp_angle(node.rotation.y, atan2(move_dir.x, move_dir.z), clampf(ai_dt * 6.0, 0.0, 1.0))
				move_spd = 5.6
			elif state == BotState.COMBAT:
				var to_p := Vector3(p_pos.x - pos.x, 0.0, p_pos.z - pos.z)
				var horiz_d := to_p.length()
				if horiz_d > 0.1:
					var fwd := to_p / horiz_d
					node.rotation.y = lerp_angle(node.rotation.y, atan2(fwd.x, fwd.z), clampf(ai_dt * 8.0, 0.0, 1.0))
					var strafe_t: float = float(b.get("strafe_timer", 0.0)) - ai_dt
					if strafe_t <= 0.0:
						strafe_t = _rng.randf_range(1.2, 2.5)
						b["strafe_sign"] = -float(b.get("strafe_sign", 1.0))
					b["strafe_timer"] = strafe_t
					var right := Vector3(-fwd.z, 0.0, fwd.x) * float(b.get("strafe_sign", 1.0))
					if horiz_d > 28.0:
						move_dir = (fwd * 0.65 + right * 0.35).normalized()
					elif horiz_d < 12.0:
						move_dir = (-fwd * 0.45 + right * 0.55).normalized()
					else:
						move_dir = right
					move_spd = 4.2

					var fcd: float = float(b.get("fire_cd", 1.0)) - ai_dt
					if fcd <= 0.0:
						fcd = _rng.randf_range(0.95, 1.65)
						_bot_fire_at_player(b, node, p_pos, horiz_d)
					b["fire_cd"] = fcd
			else:
				var wp: Vector3 = b.get("waypoint", pos)
				var to_wp := Vector3(wp.x - pos.x, 0.0, wp.z - pos.z)
				if to_wp.length() < 3.0:
					var poi_c: Vector2 = b.get("poi_center", Vector2.ZERO)
					var ang := _rng.randf_range(0.0, TAU)
					var r := _rng.randf_range(10.0, 48.0)
					b["waypoint"] = Vector3(poi_c.x + cos(ang) * r, pos.y, poi_c.y + sin(ang) * r)
				else:
					move_dir = to_wp.normalized()
					node.rotation.y = lerp_angle(node.rotation.y, atan2(move_dir.x, move_dir.z), clampf(ai_dt * 6.0, 0.0, 1.0))

		var is_moving := move_dir.length_squared() > 0.01
		if is_moving:
			var next_x := clampf(pos.x + move_dir.x * move_spd * ai_dt, -740.0, 740.0)
			var next_z := clampf(pos.z + move_dir.z * move_spd * ai_dt, -740.0, 740.0)
			var gy := _get_terrain_height(next_x, next_z)
			node.global_position = Vector3(next_x, gy, next_z)

		# Otimização 90 FPS mobile: AnimationPlayer ativo apenas para bots próximos (<65m) ou Parceiro Duo
		var ap := b.get("anim_player") as AnimationPlayer
		if is_instance_valid(ap):
			var near := is_ally or dist_to_player < 65.0
			ap.active = near
			if near:
				var want := "Run" if is_moving else "Idle"
				if str(b.get("cur_anim", "")) != want and ap.has_animation(want):
					ap.play(want, 0.15)
					b["cur_anim"] = want


func _find_nearest_enemy_bot(origin: Vector3, max_dist: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d := max_dist
	for b in bots:
		if not bool(b.get("alive", false)) or bool(b.get("is_ally", false)):
			continue
		var n := b.get("node") as Node3D
		if not is_instance_valid(n):
			continue
		var d := n.global_position.distance_to(origin)
		if d < best_d:
			best_d = d
			best = b
	return best


func _has_line_of_sight(from_pos: Vector3, to_pos: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var world := get_world_3d()
	if world == null or world.direct_space_state == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(from_pos, to_pos, 1)
	var excl: Array[RID] = []
	if is_instance_valid(_player) and _player is CollisionObject3D:
		excl.append((_player as CollisionObject3D).get_rid())
	q.exclude = excl
	var hit := world.direct_space_state.intersect_ray(q)
	return hit.is_empty()


func _bot_fire_at_player(_b: Dictionary, node: Node3D, p_pos: Vector3, horiz_d: float) -> void:
	var muzzle := node.global_position + Vector3(0.0, 1.38, 0.0)
	var aim_target := p_pos + Vector3(0.0, 1.1, 0.0)
	if not _has_line_of_sight(muzzle, aim_target):
		return
	var hit_chance := clampf(0.36 - horiz_d * 0.003, 0.12, 0.34)
	var did_hit := _rng.randf() < hit_chance
	if not did_hit:
		aim_target += Vector3(_rng.randf_range(-1.9, 1.9), _rng.randf_range(-0.6, 1.2), _rng.randf_range(-1.9, 1.9))
	bot_fired.emit(muzzle, aim_target, Color("#FB7185"))
	if did_hit and is_instance_valid(_player) and _player.has_method("take_damage"):
		var dmg := _rng.randi_range(8, 12)
		_player.call("take_damage", dmg, false, node.global_position)


func apply_damage(bot_id: int, amount: float, is_headshot: bool, attacker_is_player: bool, weapon_name: String = "AR-24 Neo", killer_name: String = "VOCÊ") -> Dictionary:
	var b := get_bot_by_id(bot_id)
	if b.is_empty() or not bool(b.get("alive", false)):
		return {"hit": false, "damage": 0, "is_headshot": false, "eliminated": false}
	# Sem fogo amigo no Parceiro Duo IA!
	if bool(b.get("is_ally", false)) and attacker_is_player:
		return {"hit": false, "damage": 0, "is_headshot": false, "eliminated": false, "friendly_fire_blocked": true}
	if amount <= 0.0 or is_nan(amount):
		return {"hit": false, "damage": 0, "is_headshot": false, "eliminated": false}

	var dmg_int := maxi(1, int(round(amount)))
	var shield_val: int = int(b.get("shield", 0))
	var hp_val: int = int(b.get("hp", 100))

	var rem := dmg_int
	var absorbed := 0
	if weapon_name != "Tempestade" and shield_val > 0:
		absorbed = mini(shield_val, rem)
		shield_val -= absorbed
		rem -= absorbed
	if rem > 0:
		hp_val = maxi(0, hp_val - rem)

	b["shield"] = shield_val
	b["hp"] = hp_val

	var node := b.get("node") as Node3D
	var hit_pos := (node.global_position + Vector3(0.0, 1.65 if is_headshot else 1.18, 0.0)) if is_instance_valid(node) else Vector3.ZERO
	_update_bot_bars(b)
	bot_hit.emit(bot_id, dmg_int, is_headshot, hit_pos, hp_val, shield_val)

	var eliminated := hp_val <= 0
	if eliminated:
		b["alive"] = false
		var drop_pos := node.global_position if is_instance_valid(node) else Vector3.ZERO
		if is_instance_valid(node):
			remove_child(node)
			node.free()
		b["node"] = null
		if _loot_system != null and weapon_name != "Tempestade" and not bool(b.get("is_ally", false)):
			_loot_system.spawn_drop_crate(drop_pos)
		bot_eliminated.emit(str(b["name"]), weapon_name, killer_name, drop_pos, attacker_is_player)

	return {
		"hit": true,
		"damage": dmg_int,
		"is_headshot": is_headshot,
		"eliminated": eliminated,
		"bot_name": str(b["name"]),
		"world_pos": hit_pos,
		"shield_damage": absorbed,
		"shield_broken": absorbed > 0 and shield_val <= 0,
	}


func _update_bot_bars(b: Dictionary) -> void:
	var bar_root := b.get("bar_root") as Node3D
	var hp_fill := b.get("hp_fill") as MeshInstance3D
	var sh_fill := b.get("shield_fill") as MeshInstance3D
	if not is_instance_valid(bar_root):
		return
	var hp_v: float = float(b.get("hp", 100))
	var max_hp: float = float(b.get("max_hp", 100))
	var sh_v: float = float(b.get("shield", 50))
	var max_sh: float = float(b.get("max_shield", 50))
	bar_root.visible = bool(b.get("is_ally", false)) or (hp_v < max_hp) or (sh_v < max_sh)
	if is_instance_valid(hp_fill):
		hp_fill.scale.x = clampf(hp_v / maxf(1.0, max_hp), 0.001, 1.0)
	if is_instance_valid(sh_fill):
		sh_fill.visible = sh_v > 0.0
		sh_fill.scale.x = clampf(sh_v / maxf(1.0, max_sh), 0.001, 1.0)


func _make_materials_unique(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			mi.mesh = mi.mesh.duplicate()
			var sc := mi.mesh.get_surface_count()
			for i in range(sc):
				var sm := mi.mesh.surface_get_material(i)
				if sm != null:
					mi.set_surface_override_material(i, sm.duplicate())
		if mi.material_override != null:
			mi.material_override = mi.material_override.duplicate()
	for c in node.get_children():
		_make_materials_unique(c)


func _apply_distance_culling_recursive(node: Node, max_range: float) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.visibility_range_end = max_range
		mi.visibility_range_end_margin = 16.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_apply_distance_culling_recursive(c, max_range)


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var found := _find_anim_player(c)
		if found != null:
			return found
	return null


func _create_bot(world_pos: Vector3, bot_name: String, poi_center: Vector2, _poi_radius: float, char_id: String = "char_ayla", is_ally: bool = false) -> Dictionary:
	var bid := _next_bot_id
	_next_bot_id += 1

	var root := Node3D.new()
	root.name = ("DuoAlly_%d" % bid) if is_ally else ("CharBot_%d" % bid)
	root.position = world_pos
	add_child(root)

	# Instancia o personagem jogável REAL do jogo (Ayla, Kira Neon, Sora Solar, Nyx Eclipse)
	var anim_player: AnimationPlayer = null
	var hero_scene := HeroinaAnimationLoader.get_cached_heroina_scene(HEROINA_GLB_PATH)
	if hero_scene != null:
		var hero_inst := hero_scene.instantiate() as Node3D
		if hero_inst != null:
			hero_inst.name = "CharacterModel"
			root.add_child(hero_inst)
			_make_materials_unique(hero_inst)
			HeroinaSkinApplier.apply_character_skin(hero_inst, char_id)
			HeroinaAnimationLoader.attach_to_heroina(hero_inst)
			anim_player = _find_anim_player(hero_inst)
			if anim_player != null and anim_player.has_animation("Idle"):
				var anim := anim_player.get_animation("Idle")
				if anim != null:
					anim.loop_mode = Animation.LOOP_LINEAR
				anim_player.play("Idle")
			var bot_vis_range := 125.0 if (OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios")) else 185.0
			_apply_distance_culling_recursive(hero_inst, bot_vis_range)

	# Nametag 3D estilo Fortnite acima da cabeça
	var name_lbl := Label3D.new()
	name_lbl.name = "BotNameTag"
	name_lbl.text = ("★ " + bot_name) if is_ally else bot_name
	name_lbl.position = Vector3(0.0, 2.26, 0.0)
	name_lbl.pixel_size = 0.0055
	name_lbl.font_size = 28
	name_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_lbl.no_depth_test = is_ally
	name_lbl.modulate = Color("#38BDF8") if is_ally else Color("#F8FAFC")
	name_lbl.outline_modulate = Color(0.02, 0.05, 0.10, 0.92)
	name_lbl.outline_size = 8
	root.add_child(name_lbl)

	# Hitbox StaticBody3D (body + head) apenas para inimigos (camada 4)
	if not is_ally:
		var body_sb := StaticBody3D.new()
		body_sb.name = "BotBodyHitbox"
		body_sb.collision_layer = 4
		body_sb.collision_mask = 0
		body_sb.set_meta("bot_id", bid)
		body_sb.set_meta("is_head", false)
		var bshape := CollisionShape3D.new()
		var bcaps := CapsuleShape3D.new()
		bcaps.radius = 0.36
		bcaps.height = 1.40
		bshape.shape = bcaps
		bshape.position = Vector3(0.0, 0.85, 0.0)
		body_sb.add_child(bshape)
		root.add_child(body_sb)

		var head_sb := StaticBody3D.new()
		head_sb.name = "BotHeadHitbox"
		head_sb.collision_layer = 4
		head_sb.collision_mask = 0
		head_sb.set_meta("bot_id", bid)
		head_sb.set_meta("is_head", true)
		var hshape := CollisionShape3D.new()
		var hs := SphereShape3D.new()
		hs.radius = 0.25
		hshape.shape = hs
		hshape.position = Vector3(0.0, 1.66, 0.0)
		head_sb.add_child(hshape)
		root.add_child(head_sb)

	# Barra de HP e Escudo 3D acima da cabeça
	var bar_root := Node3D.new()
	bar_root.name = "BotBar"
	bar_root.position = Vector3(0.0, 2.02, 0.0)
	bar_root.visible = is_ally
	root.add_child(bar_root)

	var hp_fill := MeshInstance3D.new()
	var hp_qm := QuadMesh.new()
	hp_qm.size = Vector2(0.90, 0.09)
	hp_fill.mesh = hp_qm
	var hp_mat := StandardMaterial3D.new()
	hp_mat.albedo_color = Color("#38BDF8") if is_ally else Color("#4ADE80")
	hp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hp_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hp_fill.material_override = hp_mat
	bar_root.add_child(hp_fill)

	var sh_fill := MeshInstance3D.new()
	var sh_qm := QuadMesh.new()
	sh_qm.size = Vector2(0.90, 0.06)
	sh_fill.mesh = sh_qm
	sh_fill.position = Vector3(0.0, 0.10, 0.0)
	var sh_mat := StandardMaterial3D.new()
	sh_mat.albedo_color = Color("#7DD3FC")
	sh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sh_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sh_fill.material_override = sh_mat
	bar_root.add_child(sh_fill)

	var entry := {
		"id": bid,
		"name": bot_name,
		"char_id": char_id,
		"is_ally": is_ally,
		"node": root,
		"anim_player": anim_player,
		"cur_anim": "Idle",
		"name_label": name_lbl,
		"bar_root": bar_root,
		"hp_fill": hp_fill,
		"shield_fill": sh_fill,
		"hp": 100,
		"max_hp": 100,
		"shield": 50,
		"max_shield": 50,
		"alive": true,
		"state": BotState.FOLLOW_ALLY if is_ally else BotState.PATROL,
		"poi_center": poi_center,
		"waypoint": world_pos,
		"fire_cd": _rng.randf_range(0.6, 1.4),
		"strafe_timer": 1.2,
		"strafe_sign": 1.0,
		"radar_timer": 0.0,
		"ai_accum": 0.0,
	}
	bots.append(entry)
	return entry


func _get_terrain_height(x: float, z: float) -> float:
	if get_parent() != null and get_parent().has_method("get_terrain_height"):
		return float(get_parent().call("get_terrain_height", x, z))
	return 0.0
