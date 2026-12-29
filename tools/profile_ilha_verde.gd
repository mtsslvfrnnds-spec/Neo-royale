extends Node

var _frame := 0
var _phys_times: Array[float] = []
var _proc_times: Array[float] = []
var _arena: Node = null

func _ready() -> void:
	print("=== PROFILER ILHA VERDE (PRESET MOBILE / BAIXO) ===")
	# Force mobile/low preset like Android first boot
	if has_node("/root/GraphicsSettings"):
		var gs := get_node("/root/GraphicsSettings")
		gs.apply_preset("Baixo")
		print("GraphicsSettings preset applied: ", gs.current.get("preset"), " scale_3d=", gs.current.get("scale_3d"), " shadows=", gs.current.get("shadows_enabled"))

	var t0 := Time.get_ticks_usec()
	var packed: PackedScene = load("res://scenes/arena/ilha_verde.tscn")
	_arena = packed.instantiate()
	add_child(_arena)
	var t1 := Time.get_ticks_usec()
	print("Instantiate + _ready time: %.2f ms" % ((t1 - t0) / 1000.0))

func _physics_process(_delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	# Measure next frame interval
	_phys_times.append(float(t0))

func _process(_delta: float) -> void:
	_frame += 1
	_proc_times.append(float(Time.get_ticks_usec()))
	if _frame == 25:
		_dump_report()
		if is_instance_valid(_arena):
			_arena.queue_free()
		get_tree().quit(0)

func _origin_bucket(n: Node) -> String:
	var cur: Node = n
	var path_names: Array[String] = []
	while cur != null and cur != _arena:
		path_names.push_front(cur.name)
		cur = cur.get_parent()
	if path_names.is_empty():
		return "root"
	var top := path_names[0]
	if path_names.size() >= 2 and (top == "ArenaWorld" or top == "World" or top == "IlhaVerde"):
		return top + "/" + path_names[1]
	return top

func _mesh_stats(m: Mesh) -> Dictionary:
	var surfs := 0
	var tris := 0
	var verts := 0
	if m == null:
		return {"surfs": 0, "tris": 0, "verts": 0}
	surfs = m.get_surface_count()
	for s in range(surfs):
		var arrays := m.surface_get_arrays(s)
		if arrays.is_empty():
			continue
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		verts += v.size()
		var idx = arrays[Mesh.ARRAY_INDEX]
		if idx != null and idx.size() > 0:
			tris += int(idx.size() / 3)
		else:
			tris += int(v.size() / 3)
	return {"surfs": surfs, "tris": tris, "verts": verts}

func _dump_report() -> void:
	var buckets := {}
	var total_mi := 0
	var total_mi_vis := 0
	var total_mmi := 0
	var total_mmi_vis := 0
	var total_surfs := 0
	var total_tris := 0
	var total_verts := 0
	var total_mmi_instances := 0
	var in_range_surfs := 0
	var in_range_tris := 0
	var in_range_mmi_inst := 0
	var active_cam := get_viewport().get_camera_3d()
	var cam_pos := active_cam.global_position if active_cam != null else Vector3.ZERO
	var cam_far := active_cam.far if active_cam != null else 4000.0

	var shader_map := {} # path -> {count, nodes_sample, has_fbm, has_noise, has_blend, has_for}
	var lights := []
	var concave_shapes := []
	var total_concave_tris := 0
	var total_col_shapes := 0
	var char_bodies := 0
	var rigid_bodies := 0
	var static_bodies := 0
	var subviewports := []
	var gpu_particles := []
	var cpu_particles := []
	var skeletons := []
	var total_bones := 0
	var cameras := []
	var vis_range_none := 0
	var vis_range_set := 0

	var stack: Array[Node] = [_arena]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)

		var bucket := _origin_bucket(n)
		if not buckets.has(bucket):
			buckets[bucket] = {"mi": 0, "mmi": 0, "surfs": 0, "tris": 0, "verts": 0, "instances": 0}

		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			total_mi += 1
			if mi.is_visible_in_tree():
				total_mi_vis += 1
				var st := _mesh_stats(mi.mesh)
				total_surfs += st.surfs
				total_tris += st.tris
				total_verts += st.verts
				buckets[bucket].mi += 1
				buckets[bucket].surfs += st.surfs
				buckets[bucket].tris += st.tris
				buckets[bucket].verts += st.verts
				if mi.visibility_range_end > 0.0:
					vis_range_set += 1
				else:
					vis_range_none += 1
				var max_d := minf(cam_far, mi.visibility_range_end) if mi.visibility_range_end > 0.0 else cam_far
				var aabb_c := (mi.global_transform * mi.get_aabb()).get_center()
				var aabb_r := (mi.global_transform * mi.get_aabb()).size.length() * 0.5
				if aabb_c.distance_to(cam_pos) - aabb_r <= max_d:
					in_range_surfs += st.surfs
					in_range_tris += st.tris
				_collect_materials(mi, shader_map)

		elif n is MultiMeshInstance3D:
			var mmi := n as MultiMeshInstance3D
			total_mmi += 1
			if mmi.is_visible_in_tree() and mmi.multimesh != null:
				total_mmi_vis += 1
				var inst_cnt := mmi.multimesh.visible_instance_count
				if inst_cnt < 0:
					inst_cnt = mmi.multimesh.instance_count
				var st := _mesh_stats(mmi.multimesh.mesh)
				total_surfs += st.surfs
				total_tris += st.tris * inst_cnt
				total_verts += st.verts * inst_cnt
				total_mmi_instances += inst_cnt
				buckets[bucket].mmi += 1
				buckets[bucket].surfs += st.surfs
				buckets[bucket].tris += st.tris * inst_cnt
				buckets[bucket].verts += st.verts * inst_cnt
				buckets[bucket].instances += inst_cnt
				var m_max_d := minf(cam_far, mmi.visibility_range_end) if mmi.visibility_range_end > 0.0 else cam_far
				var m_aabb := mmi.global_transform * mmi.get_aabb()
				if m_aabb.get_center().distance_to(cam_pos) - m_aabb.size.length() * 0.5 <= m_max_d:
					in_range_surfs += st.surfs
					in_range_tris += st.tris * inst_cnt
					in_range_mmi_inst += inst_cnt
				_collect_materials(mmi, shader_map)

		elif n is Light3D:
			var l := n as Light3D
			lights.append("%s (%s) vis=%s shadow=%s energy=%.2f" % [l.name, l.get_class(), str(l.is_visible_in_tree()), str(l.shadow_enabled), l.light_energy])

		elif n is CollisionShape3D:
			total_col_shapes += 1
			var cs := n as CollisionShape3D
			if cs.shape is ConcavePolygonShape3D:
				var faces: PackedVector3Array = (cs.shape as ConcavePolygonShape3D).get_faces()
				var ctris := int(faces.size() / 3)
				total_concave_tris += ctris
				concave_shapes.append("%s: %d tris (disabled=%s)" % [cs.get_parent().name + "/" + cs.name, ctris, str(cs.disabled)])

		elif n is CharacterBody3D:
			char_bodies += 1
		elif n is RigidBody3D:
			rigid_bodies += 1
		elif n is StaticBody3D:
			static_bodies += 1
		elif n is SubViewport:
			var sv := n as SubViewport
			subviewports.append("%s (%dx%d, update=%d)" % [sv.name, sv.size.x, sv.size.y, sv.render_target_update_mode])
		elif n is GPUParticles3D:
			var gp := n as GPUParticles3D
			gpu_particles.append("%s (vis=%s, emit=%s, amount=%d)" % [gp.name, str(gp.is_visible_in_tree()), str(gp.emitting), gp.amount])
		elif n is CPUParticles3D:
			var cp := n as CPUParticles3D
			cpu_particles.append("%s (vis=%s, emit=%s, amount=%d)" % [cp.name, str(cp.is_visible_in_tree()), str(cp.emitting), cp.amount])
		elif n is Skeleton3D:
			var sk := n as Skeleton3D
			var bc := sk.get_bone_count()
			total_bones += bc
			skeletons.append("%s (%d bones, vis=%s)" % [_origin_bucket(sk) + "/" + sk.name, bc, str(sk.is_visible_in_tree())])
		elif n is Camera3D:
			var cam := n as Camera3D
			cameras.append("%s (current=%s, far=%.1f, fov=%.1f)" % [cam.name, str(cam.current), cam.far, cam.fov])

	print("\n--- 1. MESHES, DRAW CALLS & TRIANGLES ---")
	print("MeshInstance3D: %d total (%d visible) | vis_range_set=%d, vis_range_none=%d" % [total_mi, total_mi_vis, vis_range_set, vis_range_none])
	print("MultiMeshInstance3D: %d total (%d visible, %d instances)" % [total_mmi, total_mmi_vis, total_mmi_instances])
	print("TOTAL VISIBLE SURFACES (draw calls est): %d" % total_surfs)
	print("TOTAL VISIBLE TRIANGLES: %d | VERTICES: %d" % [total_tris, total_verts])
	print("IN-RANGE (active within cam.far=%.0fm & vis_range): surfs=%d | tris=%d | mmi_inst=%d" % [cam_far, in_range_surfs, in_range_tris, in_range_mmi_inst])
	print("By bucket:")
	var bkeys := buckets.keys()
	bkeys.sort_custom(func(a, b): return buckets[a].tris > buckets[b].tris)
	for bk in bkeys:
		var d = buckets[bk]
		if d.surfs > 0 or d.tris > 0:
			print("  %-28s | MI=%4d MMI=%2d (inst=%5d) | surfs=%4d | tris=%9d" % [bk, d.mi, d.mmi, d.instances, d.surfs, d.tris])

	var culler := _arena.get_node_or_null("MapChunkCuller")
	if culler != null and culler.has_method("force_update") and culler.has_method("get_stats"):
		culler.call("force_update")
		var cs: Dictionary = culler.call("get_stats")
		print("\n--- 1B. MAP CHUNK CULLER (BACK-OF-CAMERA & SPATIAL) ---")
		var ds_node := _arena.get_node_or_null("DropShipSystem")
		if ds_node != null and ds_node.has_method("skip_drop_to_ground"):
			ds_node.call("skip_drop_to_ground", Vector3(0.0, 22.0, 0.0))
		var pl_cam := _arena.find_child("Camera3D", true, false) as Camera3D
		if pl_cam != null:
			pl_cam.current = true
			culler.call("force_update", pl_cam)
			cs = culler.call("get_stats")
		print("  [GROUND CAM] Tracked=%d | Visible=%d | CulledBehindCam=%d | CulledDistance=%d | TotalCulled=%d (%.1f%%)" % [
			int(cs.get("total_tracked", 0)),
			int(cs.get("visible_count", 0)),
			int(cs.get("culled_behind", 0)),
			int(cs.get("culled_distance", 0)),
			int(cs.get("culled_total", 0)),
			float(cs.get("cull_pct", 0.0)),
		])

	print("\n--- 2. SHADERS ACTIVE ---")
	for sp in shader_map.keys():
		var info = shader_map[sp]
		print("  %s | uses=%d | fbm=%s noise=%s for_loop=%s alpha=%s | sample=%s" % [sp, info.count, str(info.has_fbm), str(info.has_noise), str(info.has_for), str(info.has_alpha), info.sample])

	# Check WorldEnvironment sky shader too
	var envs := _find_by_class(_arena, "WorldEnvironment")
	for e in envs:
		var we := e as WorldEnvironment
		if we.environment != null:
			var env := we.environment
			print("  WorldEnvironment '%s': glow=%s ssao=%s ssr=%s sdfgi=%s fog=%s vol_fog=%s tonemap=%d" % [we.name, str(env.glow_enabled), str(env.ssao_enabled), str(env.ssr_enabled), str(env.sdfgi_enabled), str(env.fog_enabled), str(env.volumetric_fog_enabled), env.tonemap_mode])
			if env.sky != null and env.sky.sky_material is ShaderMaterial:
				var sm := env.sky.sky_material as ShaderMaterial
				if sm.shader != null:
					print("  Sky Shader: %s" % sm.shader.resource_path)

	print("\n--- 3. LIGHTS & CAMERAS ---")
	print("Lights (%d):" % lights.size())
	for l in lights:
		print("  " + l)
	print("Cameras (%d):" % cameras.size())
	for c in cameras:
		print("  " + c)

	print("\n--- 4. PHYSICS & COLLISION ---")
	print("CollisionShape3D=%d | StaticBody3D=%d | CharacterBody3D=%d | RigidBody3D=%d" % [total_col_shapes, static_bodies, char_bodies, rigid_bodies])
	print("ConcavePolygonShape3D count=%d | TOTAL CONCAVE TRIS=%d" % [concave_shapes.size(), total_concave_tris])
	for cs_str in concave_shapes.slice(0, 15):
		print("  " + cs_str)

	print("\n--- 5. VIEWPORTS, PARTICLES & SKELETONS ---")
	print("SubViewports (%d): %s" % [subviewports.size(), str(subviewports)])
	print("GPUParticles3D (%d): %s" % [gpu_particles.size(), str(gpu_particles.slice(0, 10))])
	print("CPUParticles3D (%d): %s" % [cpu_particles.size(), str(cpu_particles.slice(0, 10))])
	print("Skeleton3D (%d, total bones=%d):" % [skeletons.size(), total_bones])
	for sk_s in skeletons.slice(0, 10):
		print("  " + sk_s)

	print("\n--- 6. CPU FRAME TIMING (HEADLESS) ---")
	if _proc_times.size() > 5:
		var sum_dt := 0.0
		var max_dt := 0.0
		var cnt := 0
		for i in range(5, _proc_times.size()):
			var dt := (_proc_times[i] - _proc_times[i - 1]) / 1000.0
			sum_dt += dt
			if dt > max_dt:
				max_dt = dt
			cnt += 1
		print("Avg _process interval (frames 5..%d): %.2f ms (max %.2f ms)" % [_proc_times.size() - 1, sum_dt / max(1, cnt), max_dt])
	print("Performance monitors: FPS=%.1f, PROCESS_TIME=%.2f ms, PHYSICS_TIME=%.2f ms, OBJECT_COUNT=%d, NODE_COUNT=%d" % [
		Performance.get_monitor(Performance.TIME_FPS),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
	])
	print("=== END PROFILER ===")

func _collect_materials(gi: GeometryInstance3D, shader_map: Dictionary) -> void:
	var mats: Array[Material] = []
	if gi.material_override != null:
		mats.append(gi.material_override)
	if gi is MeshInstance3D:
		var mi := gi as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var sm := mi.get_active_material(s)
				if sm != null:
					mats.append(sm)
	elif gi is MultiMeshInstance3D:
		var mmi := gi as MultiMeshInstance3D
		if mmi.multimesh != null and mmi.multimesh.mesh != null:
			for s in range(mmi.multimesh.mesh.get_surface_count()):
				var sm := mmi.multimesh.mesh.surface_get_material(s)
				if sm != null:
					mats.append(sm)
	for m in mats:
		if m is ShaderMaterial:
			var sh := (m as ShaderMaterial).shader
			if sh == null:
				continue
			var key := sh.resource_path if sh.resource_path != "" else ("inline_shader_" + str(sh.get_instance_id()))
			if not shader_map.has(key):
				var code := sh.code
				shader_map[key] = {
					"count": 0,
					"sample": gi.name,
					"has_fbm": code.find("fbm") != -1,
					"has_noise": code.find("noise") != -1 or code.find("hash") != -1,
					"has_for": code.find("for (") != -1 or code.find("for(") != -1,
					"has_alpha": code.find("ALPHA") != -1 or code.find("blend_add") != -1,
				}
			shader_map[key].count += 1

func _find_by_class(node: Node, cls: String) -> Array[Node]:
	var res: Array[Node] = []
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.get_class() == cls:
			res.append(n)
		for c in n.get_children():
			stack.append(c)
	return res
