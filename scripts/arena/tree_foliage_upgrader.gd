class_name TreeFoliageUpgrader
extends RefCounted
## Upgrade procedural de troncos e copas estilizadas (estilo Sausage Man) para as árvores da Ilha Verde.
## - Estende a base de cada tronco com uma saia de raiz cônica suave (-0.90 m) para nenhum tronco
##   flutuar em ladeiras, aplicando degradê vertical de casca (#4A2D16 base -> #734A26 tronco).
## - Substitui as superfícies pálidas de copa por clusters cheios e orgânicos de folhas recortadas
##   (ALPHA_SCISSOR sem serrilhado) em degradê suave de 3 tons (#2E6819 -> #5AA625 -> #96D838),
##   consolidados em 1 único MultiMeshInstance3D global para máxima performance mobile.
## - Preserva 100% dos nós de colisão (-colonly / StaticBody3D / CollisionShape3D).

const CANOPY_MMI_NAME := "StylizedTreeCanopiesMultiMesh"

# Degradê de casca do tronco (base/sombra -> tronco quente)
const TRUNK_GROUND_AO_COLOR := Color("#301B0C")
const TRUNK_BASE_COLOR := Color("#4A2D16")
const TRUNK_UPPER_COLOR := Color("#734A26")
const ROOT_EXTEND_DEPTH := 2.50

# Paleta Sausage Man em 3 tons de verde vibrante com degradê suave
const GREEN_BASE := Color("#2E6819")  # Verde-floresta na sombra inferior
const GREEN_MID := Color("#5AA625")   # Verde-folha vibrante no meio
const GREEN_TOP := Color("#96D838")   # Verde-limão ensolarado no topo

# Variação sutil para pinheiros mantendo a mesma família vibrante
const PINE_BASE := Color("#255A17")
const PINE_MID := Color("#4B9423")
const PINE_TOP := Color("#85CA34")

# Paleta 3 tons para as árvores floridas (fluffy_blossom)
const BLOSSOM_BASE := Color("#C24974")
const BLOSSOM_MID := Color("#EA739E")
const BLOSSOM_TOP := Color("#FFB5CE")


static func upgrade_tree_foliage(map_root: Node3D) -> Dictionary:
	var stats := {
		"trees_found": 0,
		"trunks_upgraded": 0,
		"canopies_upgraded": 0,
		"leaf_clusters": 0,
	}
	if map_root == null:
		return stats

	# Remove camada anterior se chamado novamente (idempotência)
	var existing := map_root.get_node_or_null(CANOPY_MMI_NAME)
	if existing != null:
		existing.get_parent().remove_child(existing)
		existing.queue_free()

	var bark_mat := _create_bark_material()
	var leaf_mat := _create_leaf_cluster_material()
	var cluster_mesh := _create_leaf_cluster_mesh()

	# Cache por template Mesh (apenas ~8 templates para todas as 562 árvores da Ilha Verde)
	var template_cache: Dictionary = {} # mesh_id -> Dictionary
	var tree_nodes: Array[MeshInstance3D] = []
	_collect_tree_meshes(map_root, tree_nodes)

	var cluster_transforms: Array[Transform3D] = []
	var cluster_colors: Array[Color] = []

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261228

	for mi in tree_nodes:
		var orig_mesh: Mesh = mi.get_meta("_orig_tree_mesh", mi.mesh) as Mesh
		if orig_mesh != null and not mi.has_meta("_orig_tree_mesh"):
			mi.set_meta("_orig_tree_mesh", orig_mesh)
		if orig_mesh == null:
			continue

		var mesh_id: int = orig_mesh.get_instance_id()
		if not template_cache.has(mesh_id):
			template_cache[mesh_id] = _analyze_and_build_template(orig_mesh, mi.name, bark_mat)

		var tmpl: Dictionary = template_cache[mesh_id]
		var has_trunk: bool = bool(tmpl["has_trunk"])
		var has_canopy: bool = bool(tmpl["has_canopy"])
		if not has_trunk and not has_canopy:
			continue

		stats["trees_found"] = int(stats["trees_found"]) + 1

		# Substitui pelo mesh com tronco degradê + raiz cônica fincada (-0.90m) e sem a bola pálida da copa
		var trunk_only_mesh: ArrayMesh = tmpl["trunk_mesh"] as ArrayMesh
		if trunk_only_mesh != null:
			mi.mesh = trunk_only_mesh
			for s in range(trunk_only_mesh.get_surface_count()):
				mi.set_surface_override_material(s, null)

		if has_trunk:
			stats["trunks_upgraded"] = int(stats["trunks_upgraded"]) + 1

		if has_canopy:
			stats["canopies_upgraded"] = int(stats["canopies_upgraded"]) + 1
			var canopy_points: Array = tmpl["canopy_points"]
			var palette_kind: String = str(tmpl["palette_kind"])
			var cluster_base_size: float = float(tmpl["cluster_size"])
			var rel_xform: Transform3D = _get_transform_relative_to(mi, map_root)

			# Sutil variação de tonalidade por árvore para o bosque parecer vivo
			var tree_tint := rng.randf_range(0.96, 1.04)

			var lite_mode := _is_mobile_or_low()
			var pt_idx := 0
			for pt_info in canopy_points:
				pt_idx += 1
				if lite_mode and (pt_idx % 2) == 0:
					continue
				var local_pos: Vector3 = pt_info["pos"]
				var h_norm: float = float(pt_info["h_norm"])
				var radial_norm: float = float(pt_info["radial_norm"])
				var size_mult: float = float(pt_info["size_mult"]) * (1.28 if lite_mode else 1.0)

				var jitter_pos := Vector3(
					rng.randf_range(-0.14, 0.14),
					rng.randf_range(-0.10, 0.12),
					rng.randf_range(-0.14, 0.14)
				) * cluster_base_size * 0.38

				var yaw := rng.randf_range(0.0, TAU)
				var pitch := rng.randf_range(-0.22, 0.22)
				var roll := rng.randf_range(-0.22, 0.22)
				var sc := cluster_base_size * size_mult * rng.randf_range(0.92, 1.16)
				var sc_y := sc * rng.randf_range(0.88, 1.10)

				var local_basis := Basis.from_euler(Vector3(pitch, yaw, roll)).scaled(Vector3(sc, sc_y, sc))
				var local_xform := Transform3D(local_basis, local_pos + jitter_pos)
				cluster_transforms.append(rel_xform * local_xform)

				var col := _sample_canopy_color(palette_kind, h_norm, radial_norm, tree_tint, rng)
				cluster_colors.append(col)

	var total_clusters := cluster_transforms.size()
	stats["leaf_clusters"] = total_clusters

	if total_clusters > 0:
		# Particiona copas em células espaciais (~240m) para frustum + distance culling real no mobile!
		var lite_mode := _is_mobile_or_low()
		var cell_size := 240.0
		var cells: Dictionary = {} # Vector2i -> {xforms: Array, cols: Array}
		for i in range(total_clusters):
			var xf: Transform3D = cluster_transforms[i]
			var cx := int(floor(xf.origin.x / cell_size))
			var cz := int(floor(xf.origin.z / cell_size))
			var key := Vector2i(cx, cz)
			if not cells.has(key):
				cells[key] = {"xforms": [], "cols": []}
			(cells[key]["xforms"] as Array).append(xf)
			(cells[key]["cols"] as Array).append(cluster_colors[i])

		var canopy_root := Node3D.new()
		canopy_root.name = CANOPY_MMI_NAME
		map_root.add_child(canopy_root)

		var vis_end := 165.0 if lite_mode else 380.0
		for key in cells.keys():
			var xfs: Array = cells[key]["xforms"]
			var cols: Array = cells[key]["cols"]
			var cell_center := Vector3.ZERO
			for xf_c in xfs:
				cell_center += (xf_c as Transform3D).origin
			cell_center /= float(maxi(1, xfs.size()))
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = cluster_mesh
			mm.instance_count = xfs.size()
			for j in range(xfs.size()):
				var xf_local: Transform3D = xfs[j]
				xf_local.origin -= cell_center
				mm.set_instance_transform(j, xf_local)
				mm.set_instance_color(j, cols[j])
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "CanopyCell_%d_%d" % [key.x, key.y]
			mmi.position = cell_center
			mmi.multimesh = mm
			mmi.material_override = leaf_mat
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if lite_mode else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			mmi.visibility_range_end = vis_end
			mmi.visibility_range_end_margin = 24.0
			canopy_root.add_child(mmi)

	return stats


static func _collect_tree_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var low := mi.name.to_lower()
		if not low.ends_with("-colonly") and not low.contains("colonly"):
			if _is_tree_node(mi, low):
				out.append(mi)
	for child in node.get_children():
		_collect_tree_meshes(child, out)


static func _is_tree_node(mi: MeshInstance3D, low_name: String) -> bool:
	if low_name.begins_with("fluffy_") or low_name.begins_with("tree_") or low_name.begins_with("tiered_"):
		return true
	if low_name.contains("arvore") or low_name.contains("pine") or low_name.contains("oak"):
		return true
	if mi.mesh != null:
		var mlow := mi.mesh.resource_name.to_lower()
		if mlow.contains("fluffy") or mlow.contains("pine") or mlow.contains("oak") or mlow.contains("tree"):
			return true
	return false


static func _classify_surface(mat_name: String, surf_name: String) -> String:
	var combined := (mat_name + " " + surf_name).to_lower()
	if combined.contains("blossom"):
		return "canopy_blossom"
	if combined.contains("pine"):
		return "canopy_pine"
	if combined.contains("leaf") or combined.contains("leaves") or combined.contains("foliage") or combined.contains("canopy") or combined.contains("copa"):
		return "canopy_green"
	if combined.contains("bark") or combined.contains("trunk") or combined.contains("tronco") or combined.contains("wood") or combined.begins_with("tree"):
		return "trunk"
	return "other"


static func _analyze_and_build_template(orig_mesh: Mesh, sample_node_name: String, bark_mat: Material) -> Dictionary:
	var surf_count := orig_mesh.get_surface_count()
	var trunk_mesh := ArrayMesh.new()
	var has_trunk := false
	var has_canopy := false
	var palette_kind := "green"
	var canopy_verts := PackedVector3Array()

	for s in range(surf_count):
		var smat := orig_mesh.surface_get_material(s)
		var mat_name := smat.resource_name if smat != null else ""
		var surf_name: String = (orig_mesh as ArrayMesh).surface_get_name(s) if orig_mesh is ArrayMesh else ""
		var kind := _classify_surface(mat_name, surf_name)

		if kind.begins_with("canopy"):
			has_canopy = true
			if kind == "canopy_blossom":
				palette_kind = "blossom"
			elif kind == "canopy_pine":
				palette_kind = "pine"
			var arr := orig_mesh.surface_get_arrays(s)
			if arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] is PackedVector3Array:
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				canopy_verts.append_array(verts)
		else:
			var arr := orig_mesh.surface_get_arrays(s)
			if arr.size() > 0:
				var prim: Mesh.PrimitiveType = (orig_mesh as ArrayMesh).surface_get_primitive_type(s) if orig_mesh is ArrayMesh else Mesh.PRIMITIVE_TRIANGLES
				if kind == "trunk":
					has_trunk = true
					_append_grounded_trunk_surface(trunk_mesh, arr, prim, bark_mat)
				else:
					var new_idx := trunk_mesh.get_surface_count()
					trunk_mesh.add_surface_from_arrays(prim, arr)
					if smat != null:
						trunk_mesh.surface_set_material(new_idx, smat)

	# Fallback por nome de nó caso o material não tenha nome descritivo
	var nlow := sample_node_name.to_lower()
	if palette_kind == "green":
		if nlow.contains("blossom"):
			palette_kind = "blossom"
		elif nlow.contains("pine"):
			palette_kind = "pine"

	var sampled := _sample_canopy_clusters(canopy_verts, palette_kind)
	return {
		"has_trunk": has_trunk,
		"has_canopy": has_canopy,
		"palette_kind": palette_kind,
		"trunk_mesh": trunk_mesh if trunk_mesh.get_surface_count() > 0 else null,
		"canopy_points": sampled["points"],
		"cluster_size": sampled["cluster_size"],
	}


static func _append_grounded_trunk_surface(trunk_mesh: ArrayMesh, arr: Array, prim: Mesh.PrimitiveType, bark_mat: Material) -> void:
	# 1) Aplica degradê vertical suave de casca (#4A2D16 base -> #734A26 tronco superior) via vertex color
	# 2) Adiciona uma base/raiz cônica suave descendo -0.90 m abaixo da base original para impedir
	#    que qualquer tronco flutue em ladeiras ou terrenos inclinados.
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] if arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] is PackedVector3Array else PackedVector3Array()
	if verts.is_empty():
		return

	var min_y: float = verts[0].y
	var max_y: float = verts[0].y
	for v in verts:
		if v.y < min_y:
			min_y = v.y
		if v.y > max_y:
			max_y = v.y

	var h_span: float = maxf(0.25, max_y - min_y)

	# Calcula o centro e o raio médio da base do tronco (vértices na faixa inferior)
	var base_band: float = min_y + clampf(h_span * 0.14, 0.08, 0.45)
	var base_cx := 0.0
	var base_cz := 0.0
	var base_count := 0
	for v in verts:
		if v.y <= base_band:
			base_cx += v.x
			base_cz += v.z
			base_count += 1
	if base_count > 0:
		base_cx /= float(base_count)
		base_cz /= float(base_count)

	var base_r_sum := 0.0
	var base_r_max := 0.0
	for v in verts:
		if v.y <= base_band:
			var r := Vector2(v.x - base_cx, v.z - base_cz).length()
			base_r_sum += r
			if r > base_r_max:
				base_r_max = r
	var base_r: float = clampf((base_r_sum / float(maxi(1, base_count))) * 1.04, 0.14, 1.35)
	if base_r_max > base_r * 1.15:
		base_r = lerpf(base_r, base_r_max, 0.35)

	# Copia os arrays do tronco injetando o degradê vertical de casca
	var painted_arr := arr.duplicate(true)
	var v_colors := PackedColorArray()
	v_colors.resize(verts.size())
	for i in range(verts.size()):
		var h_t := clampf((verts[i].y - min_y) / h_span, 0.0, 1.0)
		var grad_t := smoothstep(0.0, 0.68, h_t)
		v_colors[i] = TRUNK_BASE_COLOR.lerp(TRUNK_UPPER_COLOR, grad_t)
	painted_arr[Mesh.ARRAY_COLOR] = v_colors

	var trunk_surf_idx := trunk_mesh.get_surface_count()
	trunk_mesh.add_surface_from_arrays(prim, painted_arr)
	trunk_mesh.surface_set_material(trunk_surf_idx, bark_mat)

	# Constrói base sólida com raízes orgânicas alargadas + tampa inferior fechada estendendo até min_y - 2.50 m
	# Winding estritamente HORÁRIO (clockwise = front-face no Godot) para nunca sofrer backface-culling!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var segs := 18
	var y_top := min_y + minf(0.65, h_span * 0.22)
	var y_mid_up := min_y + minf(0.22, h_span * 0.08)
	var y_collar := min_y - 0.10
	var y_flare := min_y - 0.60
	var y_bot := min_y - ROOT_EXTEND_DEPTH

	var r_top := base_r * 0.96
	var r_mid_up := base_r * 1.03
	var r_collar := base_r * 1.14
	var r_flare := base_r * 1.30
	var r_bot := base_r * 1.52

	var col_top := TRUNK_BASE_COLOR.lerp(TRUNK_UPPER_COLOR, smoothstep(0.0, 0.68, clampf((y_top - min_y) / h_span, 0.0, 1.0)))
	var col_mid_up := TRUNK_BASE_COLOR.lerp(TRUNK_UPPER_COLOR, smoothstep(0.0, 0.68, clampf((y_mid_up - min_y) / h_span, 0.0, 1.0)))
	var col_collar := TRUNK_BASE_COLOR
	var col_flare := TRUNK_GROUND_AO_COLOR
	var col_bot := TRUNK_GROUND_AO_COLOR.darkened(0.20)

	var ring_heights := [y_top, y_mid_up, y_collar, y_flare, y_bot]
	var ring_radii := [r_top, r_mid_up, r_collar, r_flare, r_bot]
	var ring_flutes := [0.0, 0.03, 0.08, 0.13, 0.12]
	var ring_cols := [col_top, col_mid_up, col_collar, col_flare, col_bot]
	var ring_vs := [0.0, 0.15, 0.30, 0.55, 1.0]

	for band in range(4):
		var ya: float = ring_heights[band]
		var yb: float = ring_heights[band + 1]
		var ra_base: float = ring_radii[band]
		var rb_base: float = ring_radii[band + 1]
		var fa: float = ring_flutes[band]
		var fb: float = ring_flutes[band + 1]
		var ca: Color = ring_cols[band]
		var cb: Color = ring_cols[band + 1]
		var va: float = ring_vs[band]
		var vb: float = ring_vs[band + 1]

		for s_i in range(segs):
			var u0 := float(s_i) / float(segs)
			var u1 := float(s_i + 1) / float(segs)
			var a0 := u0 * TAU
			var a1 := u1 * TAU
			var dir0 := Vector3(cos(a0), 0.0, sin(a0))
			var dir1 := Vector3(cos(a1), 0.0, sin(a1))

			# 5 raízes radiais suaves alargando a base na interseção com o solo
			var ra0 := ra_base * (1.0 + fa * cos(a0 * 5.0))
			var ra1 := ra_base * (1.0 + fa * cos(a1 * 5.0))
			var rb0 := rb_base * (1.0 + fb * cos(a0 * 5.0))
			var rb1 := rb_base * (1.0 + fb * cos(a1 * 5.0))

			var p_a0 := Vector3(base_cx + dir0.x * ra0, ya, base_cz + dir0.z * ra0)
			var p_a1 := Vector3(base_cx + dir1.x * ra1, ya, base_cz + dir1.z * ra1)
			var p_b0 := Vector3(base_cx + dir0.x * rb0, yb, base_cz + dir0.z * rb0)
			var p_b1 := Vector3(base_cx + dir1.x * rb1, yb, base_cz + dir1.z * rb1)

			var n0 := (dir0 + Vector3(0.0, 0.22, 0.0)).normalized()
			var n1 := (dir1 + Vector3(0.0, 0.22, 0.0)).normalized()

			# Triângulos com winding horário visto de fora (front-face no Godot)
			_add_vert(st, p_a0, n0, Vector2(u0, va), ca)
			_add_vert(st, p_b0, n0, Vector2(u0, vb), cb)
			_add_vert(st, p_b1, n1, Vector2(u1, vb), cb)

			_add_vert(st, p_a0, n0, Vector2(u0, va), ca)
			_add_vert(st, p_b1, n1, Vector2(u1, vb), cb)
			_add_vert(st, p_a1, n1, Vector2(u1, va), ca)

	# Tampa inferior fechada (malha 100% sólida e fechada em y_bot)
	var cap_center := Vector3(base_cx, y_bot, base_cz)
	var n_down := Vector3(0.0, -1.0, 0.0)
	for s_i in range(segs):
		var u0 := float(s_i) / float(segs)
		var u1 := float(s_i + 1) / float(segs)
		var a0 := u0 * TAU
		var a1 := u1 * TAU
		var dir0 := Vector3(cos(a0), 0.0, sin(a0))
		var dir1 := Vector3(cos(a1), 0.0, sin(a1))
		var rb0 := r_bot * (1.0 + 0.12 * cos(a0 * 5.0))
		var rb1 := r_bot * (1.0 + 0.12 * cos(a1 * 5.0))
		var p_b0 := Vector3(base_cx + dir0.x * rb0, y_bot, base_cz + dir0.z * rb0)
		var p_b1 := Vector3(base_cx + dir1.x * rb1, y_bot, base_cz + dir1.z * rb1)

		_add_vert(st, cap_center, n_down, Vector2(0.5, 0.5), col_bot)
		_add_vert(st, p_b1,       n_down, Vector2(u1, 1.0),  col_bot)
		_add_vert(st, p_b0,       n_down, Vector2(u0, 1.0),  col_bot)

	var root_idx := trunk_mesh.get_surface_count()
	st.commit(trunk_mesh)
	trunk_mesh.surface_set_material(root_idx, bark_mat)


static func _sample_canopy_clusters(verts: PackedVector3Array, palette_kind: String) -> Dictionary:
	var points: Array = []
	if verts.is_empty():
		return {"points": points, "cluster_size": 1.0}

	var min_p := verts[0]
	var max_p := verts[0]
	for v in verts:
		min_p = min_p.min(v)
		max_p = max_p.max(v)

	var size := max_p - min_p
	var center := (min_p + max_p) * 0.5
	var max_dim := maxf(size.x, maxf(size.y, size.z))
	var horiz_radius := maxf(0.25, Vector2(size.x, size.z).length() * 0.36)
	var height_span := maxf(0.25, size.y)

	# Clusters bem cheios e volumosos sobre os galhos (estilo Sausage Man)
	var cluster_size: float = clampf(max_dim * 0.42, 0.95, 3.95)
	if palette_kind == "pine":
		cluster_size = clampf(max_dim * 0.36, 0.90, 3.45)

	var target_clusters: int = 34 if palette_kind != "pine" else 36
	var min_spacing: float = cluster_size * 0.44

	# Ordena candidatos cobrindo bem a casca externa + topo para silhueta cheia e orgânica
	var candidates: Array[Dictionary] = []
	var stride: int = maxi(1, verts.size() / 280)
	for i in range(0, verts.size(), stride):
		var v := verts[i]
		var h_norm := clampf((v.y - min_p.y) / height_span, 0.0, 1.0)
		var radial := Vector2(v.x - center.x, v.z - center.z).length()
		var radial_norm := clampf(radial / horiz_radius, 0.0, 1.0)
		candidates.append({
			"pos": v,
			"h_norm": h_norm,
			"radial_norm": radial_norm,
			"score": radial_norm * 0.52 + h_norm * 0.28 + float((i * 37) % 100) * 0.0018,
		})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["score"]) > float(b["score"])
	)

	# Seleção Poisson-like densa sem buracos
	var min_sq := min_spacing * min_spacing
	for c in candidates:
		if points.size() >= target_clusters - 5:
			break
		var pos: Vector3 = c["pos"]
		var too_close := false
		for p in points:
			if pos.distance_squared_to(p["pos"] as Vector3) < min_sq:
				too_close = true
				break
		if not too_close:
			# Puxa sutilmente para dentro (15%) para ancorar firmemente sobre os galhos sem frestas
			var anchored := pos.lerp(center, 0.15)
			var h_n: float = float(c["h_norm"])
			var size_mult := 1.0
			if palette_kind == "pine":
				size_mult = lerpf(1.16, 0.66, h_n)
			else:
				size_mult = lerpf(1.12, 0.96, h_n)
			points.append({
				"pos": anchored,
				"h_norm": h_n,
				"radial_norm": float(c["radial_norm"]),
				"size_mult": size_mult,
			})

	# 5 clusters de preenchimento interno/coroa para volume cheio e zero buracos de qualquer ângulo
	var core_offsets := [
		{"off": Vector3(0.0, -size.y * 0.20, 0.0),              "h": 0.24, "r": 0.18, "sm": 1.24},
		{"off": Vector3( size.x * 0.14, 0.0,  size.z * 0.10),   "h": 0.48, "r": 0.30, "sm": 1.18},
		{"off": Vector3(-size.x * 0.14, 0.04, -size.z * 0.10),  "h": 0.54, "r": 0.30, "sm": 1.18},
		{"off": Vector3(0.0,  size.y * 0.14, 0.0),              "h": 0.68, "r": 0.22, "sm": 1.16},
		{"off": Vector3(0.0,  size.y * 0.38, 0.0),              "h": 0.94, "r": 0.24, "sm": 0.88 if palette_kind == "pine" else 1.08},
	]
	for co in core_offsets:
		points.append({
			"pos": center + (co["off"] as Vector3),
			"h_norm": float(co["h"]),
			"radial_norm": float(co["r"]),
			"size_mult": float(co["sm"]),
		})

	return {"points": points, "cluster_size": cluster_size}


static func _sample_canopy_color(palette_kind: String, h_norm: float, radial_norm: float, tree_tint: float, rng: RandomNumberGenerator) -> Color:
	var c_base := GREEN_BASE
	var c_mid := GREEN_MID
	var c_top := GREEN_TOP
	if palette_kind == "pine":
		c_base = PINE_BASE
		c_mid = PINE_MID
		c_top = PINE_TOP
	elif palette_kind == "blossom":
		c_base = BLOSSOM_BASE
		c_mid = BLOSSOM_MID
		c_top = BLOSSOM_TOP

	# Degradê vertical suave por altura (#2E6819 -> #5AA625 -> #96D838) com transição contínua
	var raw_t := clampf(h_norm * 0.88 + radial_norm * 0.12 + rng.randf_range(-0.035, 0.035), 0.0, 1.0)
	var t := smoothstep(0.0, 1.0, raw_t)
	var col: Color
	if t < 0.5:
		col = c_base.lerp(c_mid, smoothstep(0.0, 1.0, t * 2.0))
	else:
		col = c_mid.lerp(c_top, smoothstep(0.0, 1.0, (t - 0.5) * 2.0))

	# Sombra interna suave no miolo da copa sem escurecer demais
	var ao := lerpf(0.88, 1.03, clampf(radial_norm * 0.55 + h_norm * 0.50, 0.0, 1.0))
	var mul := ao * tree_tint
	return Color(
		clampf(col.r * mul, 0.0, 1.0),
		clampf(col.g * mul, 0.0, 1.0),
		clampf(col.b * mul, 0.0, 1.0),
		1.0
	)


static func _get_transform_relative_to(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xform := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xform = (cur as Node3D).transform * xform
		cur = cur.get_parent()
	return xform


static func _create_bark_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = "Mat_SausageBark_Gradient"
	# Albedo branco para o vertex color aplicar exatamente o degradê #4A2D16 -> #734A26
	mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _generate_bark_texture()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.88
	mat.metallic = 0.0
	mat.uv1_scale = Vector3(2.0, 2.0, 2.0)
	return mat


static func _generate_bark_texture() -> ImageTexture:
	# Textura sutil de veios de madeira em tons claros neutros para modular o degradê #4A2D16 -> #734A26
	var w := 64
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var u := float(x) / float(w)
			var v := float(y) / float(h)
			var ridge := sin(u * TAU * 6.0 + sin(v * TAU * 2.0) * 0.7) * 0.5 + 0.5
			var fine := sin(u * TAU * 15.0 + v * TAU * 3.0) * 0.5 + 0.5
			var shade := lerpf(0.86, 1.04, ridge * 0.72 + fine * 0.28)
			img.set_pixel(x, y, Color(shade, shade * 0.98, shade * 0.95, 1.0))
	return ImageTexture.create_from_image(img)


static func _create_leaf_cluster_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = "Mat_SausageLeaves_Cluster"
	mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	mat.albedo_texture = _generate_leaf_cluster_texture()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.38
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.74
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	mat.backlight_enabled = true
	mat.backlight = Color(0.32, 0.42, 0.14)
	return mat


static func _generate_leaf_cluster_texture() -> ImageTexture:
	# Textura procedural 256x256 de buquê cheio e macio de folhas estilizadas (estilo Sausage Man)
	# Preenche RGB neutro nas áreas transparentes para mipmaps limpos sem borda escura/serrilhada
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.92, 0.94, 0.88, 0.0))

	# 30 folhas estilizadas mais cheias e arredondadas sobrepostas (sem buracos internos)
	var leaves := [
		# Anel externo orgânico (silhueta cheia e arredondada)
		{"cx": 0.50, "cy": 0.17, "rx": 0.125, "ry": 0.165, "ang": 0.04,  "tone": 0.96},
		{"cx": 0.70, "cy": 0.24, "rx": 0.122, "ry": 0.162, "ang": 0.60,  "tone": 0.94},
		{"cx": 0.82, "cy": 0.44, "rx": 0.122, "ry": 0.162, "ang": 1.30,  "tone": 0.90},
		{"cx": 0.76, "cy": 0.67, "rx": 0.122, "ry": 0.160, "ang": 2.08,  "tone": 0.86},
		{"cx": 0.57, "cy": 0.81, "rx": 0.125, "ry": 0.160, "ang": 2.86,  "tone": 0.82},
		{"cx": 0.37, "cy": 0.79, "rx": 0.122, "ry": 0.158, "ang": -2.65, "tone": 0.84},
		{"cx": 0.21, "cy": 0.62, "rx": 0.122, "ry": 0.160, "ang": -1.92, "tone": 0.88},
		{"cx": 0.19, "cy": 0.40, "rx": 0.122, "ry": 0.162, "ang": -1.18, "tone": 0.92},
		{"cx": 0.31, "cy": 0.23, "rx": 0.122, "ry": 0.164, "ang": -0.52, "tone": 0.96},
		# Anel intermediário denso
		{"cx": 0.52, "cy": 0.32, "rx": 0.135, "ry": 0.175, "ang": -0.18, "tone": 0.98},
		{"cx": 0.67, "cy": 0.48, "rx": 0.132, "ry": 0.170, "ang": 0.92,  "tone": 0.94},
		{"cx": 0.54, "cy": 0.67, "rx": 0.132, "ry": 0.170, "ang": 2.35,  "tone": 0.88},
		{"cx": 0.34, "cy": 0.55, "rx": 0.132, "ry": 0.170, "ang": -2.10, "tone": 0.92},
		{"cx": 0.37, "cy": 0.34, "rx": 0.132, "ry": 0.172, "ang": -0.82, "tone": 0.96},
		# Centro cheio
		{"cx": 0.50, "cy": 0.50, "rx": 0.18,  "ry": 0.18,  "ang": 0.30,  "tone": 1.00},
	]

	for lf in leaves:
		var cx: float = float(lf["cx"])
		var cy: float = float(lf["cy"])
		var rx: float = float(lf["rx"])
		var ry: float = float(lf["ry"])
		var ang: float = float(lf["ang"])
		var tone: float = float(lf["tone"])
		var ca := cos(ang)
		var sa := sin(ang)
		var min_x := maxi(0, int((cx - maxf(rx, ry) - 0.02) * size))
		var max_x := mini(size - 1, int((cx + maxf(rx, ry) + 0.02) * size))
		var min_y := maxi(0, int((cy - maxf(rx, ry) - 0.02) * size))
		var max_y := mini(size - 1, int((cy + maxf(rx, ry) + 0.02) * size))
		for y in range(min_y, max_y + 1):
			var v := (float(y) + 0.5) / float(size)
			var dy := v - cy
			for x in range(min_x, max_x + 1):
				var u := (float(x) + 0.5) / float(size)
				var dx := u - cx
				var lx := (dx * ca + dy * sa) / rx
				var ly := (-dx * sa + dy * ca) / ry
				var d2 := lx * lx + ly * ly
				if d2 <= 1.0:
					var edge := clampf((1.0 - sqrt(d2)) * 3.2, 0.0, 1.0)
					var shade := clampf(tone * (0.90 + 0.14 * (1.0 - d2)), 0.72, 1.0)
					var prev := img.get_pixel(x, y)
					var out_a := maxf(prev.a, edge)
					var out_c := Color(shade, shade * 1.01, shade * 0.96, out_a)
					img.set_pixel(x, y, prev.lerp(out_c, edge))

	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _create_leaf_cluster_mesh() -> ArrayMesh:
	# 2 planos cruzados leves (4 triângulos por cluster) para máximo FPS no Android
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := 0.62
	var planes := [
		{"rot": 0.0, "tilt": 0.12},
		{"rot": PI * 0.5, "tilt": -0.12},
	]
	for pl in planes:
		var b := Basis.from_euler(Vector3(float(pl["tilt"]), float(pl["rot"]), 0.0))
		var v0 := b * Vector3(-half, -half, 0.0)
		var v1 := b * Vector3( half, -half, 0.0)
		var v2 := b * Vector3( half,  half, 0.0)
		var v3 := b * Vector3(-half,  half, 0.0)
		var n := (b * Vector3(0.0, 0.35, 1.0)).normalized()
		st.set_normal(n)
		st.set_color(Color.WHITE)
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(v0)
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(v1)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(v2)
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(v0)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(v2)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(v3)
	return st.commit()


static func _is_mobile_or_low() -> bool:
	if OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios"):
		return true
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and tree.root.has_node("GraphicsSettings"):
		var gs := tree.root.get_node("GraphicsSettings")
		if "current" in gs and str(gs.current.get("preset", "")) == "Baixo":
			return true
	return false


static func _add_vert(st: SurfaceTool, pos: Vector3, nrm: Vector3, uv: Vector2, col: Color) -> void:
	st.set_normal(nrm)
	st.set_uv(uv)
	st.set_color(col)
	st.add_vertex(pos)
