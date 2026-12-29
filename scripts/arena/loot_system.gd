class_name LootSystem
extends Node3D
## Sistema de Loot 3D da Ilha Verde:
## - Gera ~54 itens de loot nos 12 POIs oficiais (armas com 4 raridades + kits médicos + escudos).
## - Carrega modelos .glb em res://assets/weapons/ quando disponíveis, com fallback 3D estilizado.
## - Feixes de luz verticais coloridos por raridade (estilo Fortnite/Apex) e animação suave.

signal pickup_collected(pickup_data: Dictionary)

const CRATE_MODEL_PATH: String = "res://assets/weapons/loot_crate.glb"
const CONSUMABLE_MODELS: Dictionary = {
	"medkit": "res://assets/items/medkit.glb",
	"mini_shield": "res://assets/items/shield_battery.glb",
	"shield_vest": "res://assets/items/armor_vest.glb",
	"grenade": "res://assets/items/grenade.glb",
	"ammo_pack": "res://assets/items/ammo_pack.glb",
	"shield_booster": "res://assets/items/shield_booster.glb",
	"med_syringe": "res://assets/items/med_syringe.glb",
	"backpack": "res://assets/items/backpack.glb",
}
const CRATE_POP_ITEM_PATHS: Array[String] = [
	"res://assets/items/shield_battery.glb",
	"res://assets/items/medkit.glb",
	"res://assets/items/grenade.glb",
	"res://assets/items/ammo_pack.glb",
	"res://assets/items/armor_vest.glb",
	"res://assets/items/shield_booster.glb",
	"res://assets/items/med_syringe.glb",
	"res://assets/items/backpack.glb",
]
const BOB_AMPLITUDE: float = 0.11
const BOB_SPEED: float = 2.4
const ROTATE_SPEED: float = 1.25
const ANIM_DISTANCE_SQ: float = 120.0 * 120.0

var pickups: Array[Dictionary] = []
var _next_id: int = 1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _spawn_markers: Array[Vector3] = []
var _elapsed: float = 0.0
var _regrounded: bool = false
var _model_cache: Dictionary = {}
var _opened_crates: Array[Dictionary] = []


func setup(pois: Array[Dictionary], spawn_markers: Array[Vector3] = [], seed_val: int = 20260521) -> void:
	clear_all()
	_rng.seed = seed_val
	_spawn_markers = spawn_markers
	_regrounded = false

	# Distribui 4 a 5 itens por POI (total ~54 itens nos 12 POIs oficiais)
	for poi in pois:
		var center2: Vector2 = poi["pos"]
		var radius: float = float(poi["radius"])
		var count := 4 + (_rng.randi() % 2) # 4 ou 5 por POI
		for i in range(count):
			var angle := (TAU * float(i) / float(count)) + _rng.randf_range(-0.35, 0.35)
			var dist := _rng.randf_range(8.0, minf(radius * 0.55, 58.0))
			var wx := center2.x + cos(angle) * dist
			var wz := center2.y + sin(angle) * dist
			var wy := get_terrain_height(wx, wz)
			if i < 3:
				var wid := WeaponCatalog.roll_random_weapon_id(_rng)
				var rid := WeaponCatalog.roll_random_rarity(_rng, 0)
				_spawn_pickup_internal(Vector3(wx, wy, wz), "weapon", wid, rid)
			else:
				var cid := WeaponCatalog.roll_random_consumable_id(_rng)
				_spawn_pickup_internal(Vector3(wx, wy, wz), "consumable", cid, "comum")


func clear_all() -> void:
	for p in pickups:
		var n := p.get("node") as Node3D
		if is_instance_valid(n):
			if n.get_parent() == self:
				remove_child(n)
			n.free()
	pickups.clear()
	for oc in _opened_crates:
		var cn := oc.get("node") as Node3D
		if is_instance_valid(cn):
			if cn.get_parent() == self:
				remove_child(cn)
			cn.free()
	_opened_crates.clear()
	_model_cache.clear()


func _exit_tree() -> void:
	clear_all()


func _physics_process(_delta: float) -> void:
	if not _regrounded and not pickups.is_empty():
		_regrounded = true
		reground_all_pickups()


func _process(delta: float) -> void:
	_elapsed += delta
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	var cam_pos := cam.global_position if cam != null else Vector3.ZERO
	var has_cam := cam != null

	for p in pickups:
		if bool(p.get("collected", false)):
			continue
		var node := p.get("node") as Node3D
		var vis := p.get("visual") as Node3D
		if not is_instance_valid(node) or not is_instance_valid(vis):
			continue
		if has_cam and node.global_position.distance_squared_to(cam_pos) > ANIM_DISTANCE_SQ:
			continue
		if str(p.get("kind", "")) == "crate":
			continue
		var phase: float = float(p.get("phase", 0.0))
		var hover_h: float = float(p.get("hover_y", 0.58))
		vis.position.y = hover_h + sin(_elapsed * BOB_SPEED + phase) * BOB_AMPLITUDE
		vis.rotation.y += ROTATE_SPEED * delta
	for i in range(_opened_crates.size() - 1, -1, -1):
		var oc := _opened_crates[i]
		oc["ttl"] = float(oc.get("ttl", 0.0)) - delta
		if float(oc["ttl"]) <= 0.0:
			var cn := oc.get("node") as Node3D
			if is_instance_valid(cn):
				if cn.get_parent() == self:
					remove_child(cn)
				cn.queue_free()
			_opened_crates.remove_at(i)


func reground_all_pickups() -> void:
	for p in pickups:
		if bool(p.get("collected", false)) or bool(p.get("lock_y", false)):
			continue
		var node := p.get("node") as Node3D
		if not is_instance_valid(node):
			continue
		var pos := node.global_position
		var gy := get_terrain_height(pos.x, pos.z)
		node.global_position = Vector3(pos.x, gy, pos.z)
		p["pos"] = node.global_position


func get_terrain_height(x: float, z: float) -> float:
	var world := get_world_3d()
	if world != null:
		var space := world.direct_space_state
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, 220.0, z), Vector3(x, -40.0, z))
			q.collision_mask = 1
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				var hy: float = float((hit["position"] as Vector3).y)
				if hy > -15.0:
					return hy
	# Fallback: altura do spawn marker mais próximo
	var best_d := 1e12
	var best_y := 6.6
	for m in _spawn_markers:
		var d := Vector2(m.x - x, m.z - z).length_squared()
		if d < best_d:
			best_d = d
			best_y = m.y
	return best_y


func spawn_custom_pickup(world_pos: Vector3, kind: String, item_id: String, rarity_id: String = "epico") -> Dictionary:
	var gy := get_terrain_height(world_pos.x, world_pos.z)
	return _spawn_pickup_internal(Vector3(world_pos.x, gy, world_pos.z), kind, item_id, rarity_id)


func spawn_drop_crate(world_pos: Vector3, rarity_override: String = "") -> Dictionary:
	var gy := get_terrain_height(world_pos.x, world_pos.z)
	var wid := WeaponCatalog.roll_random_weapon_id(_rng)
	var rid := rarity_override if rarity_override != "" else WeaponCatalog.roll_random_rarity(_rng, 2)
	return _spawn_pickup_internal(Vector3(world_pos.x, gy, world_pos.z), "crate", wid, rid)


func spawn_interior_pickup(world_pos: Vector3, kind: String = "weapon", item_id: String = "", rarity_id: String = "") -> Dictionary:
	var final_kind := kind if kind != "" else "weapon"
	var final_item := item_id
	var final_rarity := rarity_id
	if final_kind == "weapon":
		if final_item == "":
			final_item = WeaponCatalog.roll_random_weapon_id(_rng)
		if final_rarity == "":
			final_rarity = WeaponCatalog.roll_random_rarity(_rng, 1)
	else:
		if final_item == "":
			final_item = WeaponCatalog.roll_random_consumable_id(_rng)
		if final_rarity == "":
			final_rarity = "comum"
	var p := _spawn_pickup_internal(world_pos, final_kind, final_item, final_rarity)
	p["lock_y"] = true
	return p


func spawn_interior_crate(world_pos: Vector3, rarity_override: String = "") -> Dictionary:
	var wid := WeaponCatalog.roll_random_weapon_id(_rng)
	var rid := rarity_override if rarity_override != "" else WeaponCatalog.roll_random_rarity(_rng, 2)
	var p := _spawn_pickup_internal(world_pos, "crate", wid, rid)
	p["lock_y"] = true
	return p


func find_nearest_pickup(pos: Vector3, max_dist: float = 3.8) -> Dictionary:
	var best: Dictionary = {}
	var best_d := max_dist
	for p in pickups:
		if bool(p.get("collected", false)):
			continue
		var ppos: Vector3 = p.get("pos", Vector3.ZERO)
		var d := Vector2(ppos.x - pos.x, ppos.z - pos.z).length()
		if d <= best_d and absf(ppos.y - pos.y) <= 4.0:
			best_d = d
			best = p
	return best


func collect_pickup(pickup_id: int) -> Dictionary:
	for i in range(pickups.size()):
		var p := pickups[i]
		if int(p.get("id", -1)) == pickup_id and not bool(p.get("collected", false)):
			p["collected"] = true
			var node := p.get("node") as Node3D
			var kind_str := str(p.get("kind", "weapon"))
			var crate_anim := p.get("crate_animator") as LootCrateAnimator
			if kind_str == "crate" and is_instance_valid(node) and is_instance_valid(crate_anim):
				var beacon := p.get("beacon") as Node3D
				if is_instance_valid(beacon):
					beacon.visible = false
				_trigger_crate_open_sequence(node, crate_anim)
				var inv_mgr := get_node_or_null("/root/InventoryManager")
				if inv_mgr != null and inv_mgr.has_method("record_mission_progress"):
					inv_mgr.call("record_mission_progress", "dm_open_crates", 1)
				_opened_crates.append({"node": node, "ttl": 4.5})
			elif is_instance_valid(node):
				var par := node.get_parent()
				if par != null:
					par.remove_child(node)
				node.free()
			p["node"] = null
			p["visual"] = null
			var payload := {
				"id": pickup_id,
				"kind": str(p.get("kind", "weapon")),
				"item": (p.get("item", {}) as Dictionary).duplicate(true),
				"label_text": str(p.get("label_text", "")),
				"rarity_color": p.get("rarity_color", Color("#38BDF8")),
			}
			if SoundManager:
				SoundManager.play_sfx("crate_open" if str(p.get("kind", "")) == "crate" else "loot_pickup")
			pickup_collected.emit(payload)
			return payload
	return {}


func get_active_pickup_count() -> int:
	var c := 0
	for p in pickups:
		if not bool(p.get("collected", false)):
			c += 1
	return c


func _spawn_pickup_internal(pos: Vector3, kind: String, item_id: String, rarity_id: String) -> Dictionary:
	var item: Dictionary
	var beacon_color: Color
	var label_text: String
	var model_path: String = ""
	var hover_y: float = 0.60

	if kind == "weapon" or kind == "crate":
		item = WeaponCatalog.create_weapon_instance(item_id, rarity_id)
		beacon_color = item["rarity_color"]
		var prefix := "Caixa: " if kind == "crate" else ""
		label_text = "%s%s (%s)" % [prefix, str(item["name"]), str(item["rarity_name"])]
		model_path = CRATE_MODEL_PATH if kind == "crate" else str(item["model"])
		hover_y = 0.0 if kind == "crate" else 0.64
	else:
		item = WeaponCatalog.create_consumable_instance(item_id, 1)
		beacon_color = item["color"]
		var bonus := "+%d HP" % int(item["hp_gain"]) if int(item["hp_gain"]) > 0 else "+%d Escudo" % int(item["shield_gain"])
		label_text = "%s (%s)" % [str(item["name"]), bonus]
		model_path = str(CONSUMABLE_MODELS.get(item_id, ""))
		hover_y = 0.46

	var root := Node3D.new()
	root.name = "Loot_%d" % _next_id
	add_child(root)
	root.global_position = pos

	# Feixe de luz vertical translúcido + anel luminoso no chão (leitura imediata de raridade)
	var beacon_mat := StandardMaterial3D.new()
	beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beacon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beacon_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beacon_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beacon_mat.albedo_color = Color(beacon_color.r, beacon_color.g, beacon_color.b, 0.36 if kind == "crate" else 0.28)
	beacon_mat.no_depth_test = false

	var beacon_mesh := CylinderMesh.new()
	beacon_mesh.top_radius = 0.05
	beacon_mesh.bottom_radius = 0.44 if kind == "crate" else 0.32
	beacon_mesh.height = 5.4 if kind == "crate" else 3.9
	beacon_mesh.radial_segments = 8
	beacon_mesh.cap_top = false
	beacon_mesh.cap_bottom = false
	var beacon := MeshInstance3D.new()
	beacon.mesh = beacon_mesh
	beacon.material_override = beacon_mat
	beacon.position = Vector3(0.0, beacon_mesh.height * 0.5 + 0.06, 0.0)
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beacon)

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(beacon_color.r, beacon_color.g, beacon_color.b, 0.62)
	var ring_mesh := CylinderMesh.new()
	ring_mesh.top_radius = 0.62 if kind == "crate" else 0.48
	ring_mesh.bottom_radius = ring_mesh.top_radius
	ring_mesh.height = 0.04
	ring_mesh.radial_segments = 20
	var ring := MeshInstance3D.new()
	ring.mesh = ring_mesh
	ring.material_override = ring_mat
	ring.position = Vector3(0.0, 0.05, 0.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)

	# Visual 3D do item (GLB quando disponível ou malha estilizada suave)
	var vis := _build_pickup_visual(kind, item_id, model_path, beacon_color)
	vis.position = Vector3(0.0, hover_y, 0.0)
	root.add_child(vis)

	# Culling agressivo por distância em pickups/crates (evita centenas de draw calls de loot distante)
	var is_mob := OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios")
	var vis_end := (95.0 if is_mob else 135.0) if kind == "crate" else (50.0 if is_mob else 80.0)
	_apply_pickup_culling(root, vis_end)

	var crate_anim: LootCrateAnimator = null
	if kind == "crate":
		var crate_glb := vis.get_child(0) as Node3D if vis.get_child_count() > 0 else vis
		crate_anim = LootCrateAnimator.new()
		crate_anim.name = "LootCrateAnimator"
		root.add_child(crate_anim)
		crate_anim.bind_crate(crate_glb)

	var entry := {
		"id": _next_id,
		"node": root,
		"visual": vis,
		"beacon": beacon,
		"crate_animator": crate_anim,
		"kind": kind,
		"item": item,
		"rarity_color": beacon_color,
		"label_text": label_text,
		"hover_y": hover_y,
		"phase": _rng.randf_range(0.0, TAU),
		"pos": pos,
		"collected": false,
	}
	_next_id += 1
	pickups.append(entry)
	return entry


func _trigger_crate_open_sequence(crate_root: Node3D, crate_anim: LootCrateAnimator) -> void:
	crate_anim.play_open()
	var pop_items: Array[Node3D] = []
	var landing_pts: Array[Vector3] = []
	var base_pos := crate_root.global_position
	var count := 4
	for i in range(count):
		var idx := _rng.randi() % CRATE_POP_ITEM_PATHS.size()
		var path := CRATE_POP_ITEM_PATHS[idx]
		var inst := _try_load_glb(path)
		if inst == null:
			continue
		inst.name = "CratePopItem_%d" % i
		crate_root.add_child(inst)
		var ang := (TAU * float(i) / float(count)) + _rng.randf_range(-0.25, 0.25)
		var dist := _rng.randf_range(1.15, 1.85)
		var lx := base_pos.x + cos(ang) * dist
		var lz := base_pos.z + sin(ang) * dist
		var ly := get_terrain_height(lx, lz) + 0.18
		pop_items.append(inst)
		landing_pts.append(Vector3(lx, ly, lz))
	if not pop_items.is_empty():
		crate_anim.pop_out_items(pop_items, landing_pts, 0.08)


func _try_load_glb(path: String) -> Node3D:
	if path == "":
		return null
	if _model_cache.has(path):
		var cached: PackedScene = _model_cache[path] as PackedScene
		return cached.instantiate() as Node3D if cached != null else null
	if ResourceLoader.exists(path) or FileAccess.file_exists(path):
		var res := load(path)
		if res is PackedScene:
			_model_cache[path] = res
			return (res as PackedScene).instantiate() as Node3D
	_model_cache[path] = null
	return null


func _build_pickup_visual(kind: String, item_id: String, model_path: String, accent_col: Color) -> Node3D:
	var holder := Node3D.new()
	var glb_inst := _try_load_glb(model_path)
	if glb_inst != null:
		holder.add_child(glb_inst)
		var target_scale := 1.0 if kind == "crate" else (1.15 if kind == "consumable" else 1.05)
		glb_inst.scale = Vector3.ONE * target_scale
		return holder

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color("#1E293B")
	body_mat.metallic = 0.45
	body_mat.roughness = 0.35

	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = accent_col
	glow_mat.emission_enabled = true
	glow_mat.emission = accent_col
	glow_mat.emission_energy_multiplier = 1.6
	glow_mat.roughness = 0.25

	if kind == "crate":
		# Cápsula / baú tático hexagonal estilizado com faixas luminosas
		var pod := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.38
		pm.bottom_radius = 0.44
		pm.height = 0.48
		pm.radial_segments = 6
		pod.mesh = pm
		pod.material_override = body_mat
		holder.add_child(pod)

		var band := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.43
		bm.bottom_radius = 0.43
		bm.height = 0.11
		bm.radial_segments = 6
		band.mesh = bm
		band.material_override = glow_mat
		band.position.y = 0.04
		holder.add_child(band)

		var cap := MeshInstance3D.new()
		var cm := SphereMesh.new()
		cm.radius = 0.26
		cm.height = 0.20
		cap.mesh = cm
		cap.material_override = glow_mat
		cap.position.y = 0.26
		holder.add_child(cap)
		return holder

	if kind == "consumable":
		if item_id == "medkit":
			var med_mat := StandardMaterial3D.new()
			med_mat.albedo_color = Color("#F8FAFC")
			med_mat.roughness = 0.3
			var pack := MeshInstance3D.new()
			var pm := CapsuleMesh.new()
			pm.radius = 0.20
			pm.height = 0.52
			pack.mesh = pm
			pack.rotation.z = PI * 0.5
			pack.material_override = med_mat
			holder.add_child(pack)

			var cross := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.14
			cm.bottom_radius = 0.14
			cm.height = 0.44
			cross.mesh = cm
			cross.material_override = glow_mat
			holder.add_child(cross)
		else:
			# Célula de escudo / colete tático brilhante
			var cell := MeshInstance3D.new()
			var cm := CapsuleMesh.new()
			cm.radius = 0.20 if item_id == "shield_vest" else 0.15
			cm.height = 0.56 if item_id == "shield_vest" else 0.44
			cell.mesh = cm
			cell.material_override = glow_mat
			holder.add_child(cell)

			var collar := MeshInstance3D.new()
			var clm := CylinderMesh.new()
			clm.top_radius = 0.23
			clm.bottom_radius = 0.23
			clm.height = 0.14
			collar.mesh = clm
			collar.material_override = body_mat
			holder.add_child(collar)
		return holder

	# Silhueta 3D estilizada de arma futurista (cilindros e cápsulas suaves)
	var length_mult := 1.0
	if item_id == "sniper_nova":
		length_mult = 1.45
	elif item_id == "shotgun_titan":
		length_mult = 1.12
	elif item_id == "smg_viper" or item_id == "pistol_pulse":
		length_mult = 0.72

	var barrel := MeshInstance3D.new()
	var bmesh := CapsuleMesh.new()
	bmesh.radius = 0.068
	bmesh.height = 0.92 * length_mult
	barrel.mesh = bmesh
	barrel.rotation.z = PI * 0.5
	barrel.material_override = body_mat
	holder.add_child(barrel)

	var strip := MeshInstance3D.new()
	var smesh := CylinderMesh.new()
	smesh.top_radius = 0.032
	smesh.bottom_radius = 0.032
	smesh.height = 0.68 * length_mult
	strip.mesh = smesh
	strip.rotation.z = PI * 0.5
	strip.position = Vector3(0.06 * length_mult, 0.06, 0.0)
	strip.material_override = glow_mat
	holder.add_child(strip)

	var grip := MeshInstance3D.new()
	var gmesh := CapsuleMesh.new()
	gmesh.radius = 0.045
	gmesh.height = 0.28
	grip.mesh = gmesh
	grip.position = Vector3(-0.16 * length_mult, -0.14, 0.0)
	grip.rotation.z = 0.26
	grip.material_override = body_mat
	holder.add_child(grip)

	if item_id == "sniper_nova" or item_id == "ar_neo":
		var scope := MeshInstance3D.new()
		var scm := CylinderMesh.new()
		scm.top_radius = 0.038
		scm.bottom_radius = 0.032
		scm.height = 0.28
		scope.mesh = scm
		scope.rotation.z = PI * 0.5
		scope.position = Vector3(-0.04, 0.13, 0.0)
		scope.material_override = glow_mat
		holder.add_child(scope)

	holder.rotation.x = 0.18
	return holder


func _apply_pickup_culling(node: Node, range_end: float) -> void:
	if node is GeometryInstance3D:
		var g := node as GeometryInstance3D
		g.visibility_range_end = range_end
		g.visibility_range_end_margin = 10.0
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_apply_pickup_culling(c, range_end)
