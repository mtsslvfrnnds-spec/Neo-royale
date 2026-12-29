class_name MapChunkCuller
extends Node
## Culling Ativo Traseiro & Espacial da Ilha Verde (Neo Royale v7).
## Desativa imediatamente (visible = false) qualquer POI, prédio, pedra, árvore,
## célula de folhagem, loot crate ou bot distante que esteja ATRÁS da câmera
## ou além de cam.far + raio — economizando draw calls e vértices em celulares 60/90 Hz.

const UPDATE_INTERVAL := 0.05 ## 20 Hz (super leve em GDScript)
const BEHIND_DOT_THRESHOLD := -0.10
const BEHIND_SAFE_MARGIN := 18.0
const ANGLE_FORCE_DOT := 0.997 ## ~4.4 graus de rotação força atualização imediata
const MOVE_FORCE_DIST_SQ := 2.25 ## 1.5 m de movimento força atualização imediata

var _entries: Array[Dictionary] = []
var _accum: float = 0.0
var _last_cam_pos: Vector3 = Vector3(99999.0, 99999.0, 99999.0)
var _last_cam_fwd: Vector3 = Vector3.FORWARD
var _enabled: bool = true

var total_tracked: int = 0
var visible_count: int = 0
var culled_behind: int = 0
var culled_distance: int = 0


func setup(arena_root: Node) -> void:
	_entries.clear()
	if arena_root == null:
		return
	var map_root := arena_root.get_node_or_null("IlhaVerdeMap")
	if map_root != null:
		_collect_static_objects(map_root)
	var foliage_root := arena_root.get_node_or_null("FoliageField")
	if foliage_root != null:
		_collect_static_objects(foliage_root)
	var loot_root := arena_root.get_node_or_null("LootSystem")
	if loot_root != null:
		_collect_static_objects(loot_root)
	var bots_root := arena_root.get_node_or_null("BotManager")
	if bots_root != null:
		_collect_dynamic_bots(bots_root)
	total_tracked = _entries.size()
	force_update()


func _is_always_visible_name(node_name: String) -> bool:
	var low := node_name.to_lower()
	return (
		low.find("terrain") != -1
		or low.find("water") != -1
		or low.find("ocean") != -1
		or low.find("sea") != -1
		or low.find("grassfield") != -1
		or low.find("ground") != -1
		or low.find("sky") != -1
		or low.find("safezone") != -1
		or low.find("dropship") != -1
	)


func _collect_static_objects(root: Node) -> void:
	if root == null or not is_instance_valid(root):
		return
	if _is_always_visible_name(root.name):
		return
	if root is GeometryInstance3D:
		var gi := root as GeometryInstance3D
		if gi is MeshInstance3D or gi is MultiMeshInstance3D:
			var aabb := gi.get_aabb()
			if aabb.size.length_squared() > 0.001:
				var xform := gi.global_transform
				var center := xform * aabb.get_center()
				var scale_v := xform.basis.get_scale().abs()
				var max_s := maxf(scale_v.x, maxf(scale_v.y, scale_v.z))
				var radius := maxf(2.0, aabb.size.length() * 0.5 * max_s)
				# Ignora meshes gigantes que cobrem a ilha toda (terreno/água sem nome padrão)
				if radius < 360.0:
					_entries.append({
						"node": gi,
						"center": center,
						"radius": radius,
						"dynamic": false,
					})
		return
	for ch in root.get_children():
		_collect_static_objects(ch)


func _collect_dynamic_bots(bots_root: Node) -> void:
	for ch in bots_root.get_children():
		if ch is Node3D:
			var n3 := ch as Node3D
			_entries.append({
				"node": n3,
				"center": n3.global_position + Vector3(0.0, 1.0, 0.0),
				"radius": 2.4,
				"dynamic": true,
			})


func _process(delta: float) -> void:
	if not _enabled or _entries.is_empty():
		return
	var vp := get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam == null or not is_instance_valid(cam):
		return
	var cam_pos := cam.global_position
	var cam_fwd := (-cam.global_transform.basis.z).normalized()
	_accum += delta
	var moved_fast := cam_pos.distance_squared_to(_last_cam_pos) >= MOVE_FORCE_DIST_SQ
	var turned_fast := cam_fwd.dot(_last_cam_fwd) <= ANGLE_FORCE_DOT
	if _accum >= UPDATE_INTERVAL or moved_fast or turned_fast:
		_accum = 0.0
		_run_cull(cam, cam_pos, cam_fwd)


func force_update(cam_override: Camera3D = null) -> void:
	var cam := cam_override
	if cam == null:
		var vp := get_viewport()
		if vp != null:
			cam = vp.get_camera_3d()
	if cam == null or not is_instance_valid(cam):
		return
	var cam_pos := cam.global_position
	var cam_fwd := (-cam.global_transform.basis.z).normalized()
	_run_cull(cam, cam_pos, cam_fwd)


func _run_cull(cam: Camera3D, cam_pos: Vector3, cam_fwd: Vector3) -> void:
	_last_cam_pos = cam_pos
	_last_cam_fwd = cam_fwd
	var max_far: float = maxf(cam.far, 180.0)
	var vis := 0
	var c_behind := 0
	var c_dist := 0
	var i := 0
	var count := _entries.size()
	while i < count:
		var e: Dictionary = _entries[i]
		var raw_node: Variant = e.get("node", null)
		if raw_node == null or not is_instance_valid(raw_node):
			i += 1
			continue
		var n := raw_node as Node3D
		if n == null:
			i += 1
			continue
		var center: Vector3 = e["center"]
		var is_dyn: bool = bool(e["dynamic"])
		if is_dyn:
			center = n.global_position + Vector3(0.0, 1.0, 0.0)
			e["center"] = center
		var radius: float = float(e["radius"])
		var to_obj := center - cam_pos
		var dist := to_obj.length()
		if dist > max_far + radius:
			if n.visible:
				n.visible = false
			c_dist += 1
		elif dist > radius + BEHIND_SAFE_MARGIN:
			var d_dot := cam_fwd.dot(to_obj / dist)
			if d_dot < BEHIND_DOT_THRESHOLD:
				if n.visible:
					n.visible = false
				c_behind += 1
			else:
				if not n.visible:
					n.visible = true
				vis += 1
		else:
			if not n.visible:
				n.visible = true
			vis += 1
		i += 1
	total_tracked = count
	visible_count = vis
	culled_behind = c_behind
	culled_distance = c_dist


func get_stats() -> Dictionary:
	var culled := culled_behind + culled_distance
	var pct := (float(culled) / float(maxi(1, total_tracked))) * 100.0
	return {
		"total_tracked": total_tracked,
		"visible_count": visible_count,
		"culled_behind": culled_behind,
		"culled_distance": culled_distance,
		"culled_total": culled,
		"cull_pct": pct,
	}
