class_name FortniteCitiesBuilder
extends Node3D
## Construtor Modular de Cidades Estilizadas (Estilo Fortnite) + Interiores Entráveis e Loot (v12).
## - 3 cidades nomeadas completas (Torres Solares, Cidade Neon, Vila Central) + casas de apoio na Ilha Verde.
## - Materiais PBR compartilhados em cache (uv1_triplanar, albedo + normal + roughness + emissive) de
##   res://assets/textures/buildings/ — 100% compatível com gl_compatibility e Mobile.
## - TODAS as casas e prédios são 100% entráveis no térreo: porta aberta sem colisão bloqueando,
##   piso/paredes/teto internos, móveis e caixotes com visibility_range_end agressivo e loot real dentro!

const TEX_DIR := "res://assets/textures/buildings/"

const CITY_DEFS: Array[Dictionary] = [
	{
		"id": "torres_solares",
		"name": "TORRES SOLARES",
		"pos": Vector2(210.0, 75.0),
		"radius": 135.0,
		"style": "tilted",
	},
	{
		"id": "cidade_neon",
		"name": "CIDADE NEON",
		"pos": Vector2(-190.0, -230.0),
		"radius": 135.0,
		"style": "neon",
	},
	{
		"id": "vila_central",
		"name": "VILA CENTRAL",
		"pos": Vector2(-145.0, 260.0),
		"radius": 130.0,
		"style": "pleasant",
	},
]

var _mats: Dictionary = {}
var _tex_cache: Dictionary = {}
var _is_mobile: bool = false
var _vis_building: float = 380.0
var _vis_prop: float = 165.0
var _vis_interior: float = 68.0
var _terrain_fn: Callable
var _loot_ref: LootSystem = null
var _built: bool = false

var enterable_buildings_count: int = 0
var interior_loot_count: int = 0


func build_all(terrain_height_fn: Callable, loot_system: LootSystem = null) -> void:
	_terrain_fn = terrain_height_fn
	_loot_ref = loot_system
	_is_mobile = OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios")
	_vis_building = 250.0 if _is_mobile else 420.0
	_vis_prop = 115.0 if _is_mobile else 190.0
	_vis_interior = 55.0 if _is_mobile else 75.0
	_init_shared_materials()
	set_physics_process(true)


func _physics_process(_delta: float) -> void:
	if _built:
		set_physics_process(false)
		return
	_built = true
	set_physics_process(false)
	enterable_buildings_count = 0
	interior_loot_count = 0
	_build_torres_solares(Vector2(210.0, 75.0), _loot_ref)
	_build_cidade_neon(Vector2(-190.0, -230.0), _loot_ref)
	_build_vila_central(Vector2(-145.0, 260.0), _loot_ref)
	_build_island_outpost_houses(_loot_ref)
	_build_warmup_island_props(Vector2(-18.0, 128.0))
	if _is_mobile:
		var stats := _optimize_mobile_shadows(self)
		print("[FortniteCities] mobile shadow opt: ", stats)
	print("[FortniteCities] built enterable_buildings=", enterable_buildings_count, " interior_loot=", interior_loot_count)


func _h(x: float, z: float) -> float:
	if _terrain_fn.is_valid():
		return float(_terrain_fn.call(x, z))
	return 20.0


func _load_tex(filename: String) -> Texture2D:
	if _tex_cache.has(filename):
		return _tex_cache[filename] as Texture2D
	var full := TEX_DIR + filename
	var t: Texture2D = load(full) as Texture2D if ResourceLoader.exists(full) else null
	_tex_cache[filename] = t
	return t


func _make_mat(col: Color, rough: float = 0.72, metallic: float = 0.05, emission: Color = Color.BLACK, emit_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metallic
	if emit_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emit_energy
	return m


func _make_pbr_mat(
	family: String,
	tint: Color = Color.WHITE,
	uv_scale: float = 0.30,
	rough: float = 0.85,
	metallic: float = 0.0,
	normal_strength: float = 0.9,
	emissive_file: String = "",
	emissive_energy: float = 1.6
) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = rough
	m.metallic = metallic
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var tex_a := _load_tex(family + "_albedo.png")
	var tex_n := _load_tex(family + "_normal.png")
	var tex_r := _load_tex(family + "_roughness.png")
	if tex_a != null:
		m.albedo_texture = tex_a
	if tex_n != null:
		m.normal_enabled = true
		m.normal_texture = tex_n
		m.normal_scale = normal_strength
	if tex_r != null:
		m.roughness_texture = tex_r
	if emissive_file != "":
		var tex_e := _load_tex(emissive_file)
		if tex_e != null:
			m.emission_enabled = true
			m.emission = Color.WHITE
			m.emission_texture = tex_e
			m.emission_energy_multiplier = emissive_energy
	return m


func _init_shared_materials() -> void:
	_mats = {
		# Ruas, calçadas e praças (PBR triplanar compartilhado)
		"asphalt": _make_pbr_mat("asphalt_road", Color.WHITE, 0.20, 1.0, 0.0, 1.85),
		"road_white": _make_mat(Color("#FFF9E9"), 0.88, 0.0),
		"road_yellow": _make_mat(Color("#FFC928"), 0.88, 0.0),
		"road_curb": _make_mat(Color("#F5EBD3"), 0.85, 0.0),
		"road_curb_accent": _make_mat(Color("#E9A64F"), 0.85, 0.0),
		"road_curb_dark": _make_mat(Color("#303744"), 0.92, 0.0),
		"road_sidewalk": _make_pbr_mat("sidewalk_tiles", Color("#FFF8EC"), 0.38, 0.88, 0.0, 1.5),
		"sidewalk": _make_pbr_mat("sidewalk_tiles", Color("#BCC6D0"), 0.38, 0.88, 0.0, 1.05),
		"plaza": _make_pbr_mat("sidewalk_tiles", Color("#DDD5C5"), 0.32, 0.86, 0.0, 0.95),
		"stone_base": _make_pbr_mat("stone_masonry", Color("#DCE2E8"), 0.32, 0.88, 0.0, 1.05),

		# Fachadas estilizadas Fortnite (reboco pintado à mão com tinting limpo por cidade)
		"wall_cream": _make_pbr_mat("plaster_wall", Color("#FFF8EA"), 0.28, 0.82, 0.0, 0.85),
		"wall_blue": _make_pbr_mat("plaster_wall", Color("#5AA3FF"), 0.28, 0.78, 0.0, 0.85),
		"wall_coral": _make_pbr_mat("plaster_wall", Color("#FF8396"), 0.28, 0.80, 0.0, 0.85),
		"wall_gold": _make_pbr_mat("plaster_wall", Color("#FFD059"), 0.28, 0.78, 0.0, 0.85),
		"wall_teal": _make_pbr_mat("plaster_wall", Color("#3BD2C4"), 0.28, 0.78, 0.0, 0.85),
		"wall_indigo": _make_pbr_mat("plaster_wall", Color("#6B66F0"), 0.28, 0.76, 0.05, 0.85),

		# Fachadas futuristas Cidade Neon (painéis metálicos + emissivo ciano/magenta!)
		"wall_dark": _make_pbr_mat("neon_panel", Color("#7A94B8"), 0.22, 0.62, 0.28, 1.1, "neon_panel_emissive.png", 2.2),
		"wall_neon_indigo": _make_pbr_mat("neon_panel", Color("#6B7CE0"), 0.22, 0.60, 0.28, 1.1, "neon_panel_emissive.png", 2.2),

		# Telhados PBR (telhas terracota/ardósia/ciano + metal solar)
		"roof_red": _make_pbr_mat("roof_tiles", Color("#FF8F7A"), 0.34, 0.80, 0.0, 1.1),
		"roof_slate": _make_pbr_mat("roof_tiles", Color("#73859E"), 0.34, 0.82, 0.08, 1.05),
		"roof_cyan": _make_pbr_mat("roof_tiles", Color("#56C8FF"), 0.34, 0.72, 0.10, 1.0),
		"roof_metal": _make_pbr_mat("metal_painted", Color("#9CB4CC"), 0.32, 0.58, 0.38, 0.95),

		# Interiores acolhedores e móveis
		"interior_wall": _make_pbr_mat("plaster_wall", Color("#FFF3DC"), 0.32, 0.84, 0.0, 0.70),
		"interior_wall_neon": _make_pbr_mat("sidewalk_tiles", Color("#BBD0E8"), 0.34, 0.68, 0.12, 0.75),
		"floor_wood": _make_pbr_mat("wood_planks", Color("#F0D6B4"), 0.40, 0.80, 0.0, 0.95),
		"floor_tile": _make_pbr_mat("sidewalk_tiles", Color("#E4EBF2"), 0.45, 0.76, 0.0, 0.85),
		"wood": _make_pbr_mat("wood_planks", Color("#DFB482"), 0.42, 0.82, 0.0, 0.95),
		"metal": _make_pbr_mat("metal_painted", Color("#B4C6D8"), 0.35, 0.52, 0.48, 0.90),
		"rug_coral": _make_pbr_mat("plaster_wall", Color("#E86A7A"), 0.45, 0.92, 0.0, 0.5),
		"rug_teal": _make_pbr_mat("plaster_wall", Color("#34A8B8"), 0.45, 0.92, 0.0, 0.5),
		"sofa_blue": _make_pbr_mat("plaster_wall", Color("#4B7BD6"), 0.45, 0.88, 0.0, 0.55),

		# Vidros, emissivos, parque e água
		"window": _make_mat(Color("#80D8FF"), 0.16, 0.28, Color("#38BDF8"), 0.55),
		"neon_cyan": _make_mat(Color("#38F2FF"), 0.22, 0.10, Color("#38F2FF"), 2.2),
		"neon_pink": _make_mat(Color("#FF4FD8"), 0.22, 0.10, Color("#FF4FD8"), 2.0),
		"neon_gold": _make_mat(Color("#FACC15"), 0.22, 0.10, Color("#FACC15"), 1.85),
		"interior_lamp": _make_mat(Color("#FFF6D6"), 0.25, 0.0, Color("#FFE8A3"), 1.9),
		"grass_park": _make_mat(Color("#4EAD3B"), 0.86),
		"water": _make_mat(Color("#38BDF8"), 0.15, 0.1, Color("#0EA5E9"), 0.45),
	}
	for road_key in ["asphalt", "road_sidewalk"]:
		var road_mat := _mats[road_key] as StandardMaterial3D
		road_mat.uv1_world_triplanar = true
		road_mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	(_mats["road_white"] as StandardMaterial3D).metallic_specular = 0.15
	(_mats["road_yellow"] as StandardMaterial3D).metallic_specular = 0.15


# ─────────────────────────────────────────────────────────────────────────────
# SINALIZAÇÃO VIÁRIA — malhas combinadas por material compartilhado (mobile)
# ─────────────────────────────────────────────────────────────────────────────
func _road_quad(batch: Dictionary, key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	if not batch.has(key):
		batch[key] = {"v": [], "n": []}
	var entry: Dictionary = batch[key]
	var vs: Array = entry["v"]
	var ns: Array = entry["n"]
	var pts: Array = [a, b, c, a, c, d]
	# Godot usa sentido horário para faces frontais.
	if (b - a).cross(c - a).dot(normal) > 0.0:
		pts = [a, c, b, a, d, c]
	for p in pts:
		vs.append(p)
		ns.append(normal)


func _road_point(center: Vector2, along_x: bool, t: float, s: float, y: float) -> Vector3:
	if along_x:
		return Vector3(center.x + t, y, center.y + s)
	return Vector3(center.x + s, y, center.y + t)


func _road_rect(batch: Dictionary, key: String, center: Vector2, along_x: bool, t0: float, t1: float, s0: float, s1: float, top: float, bottom: float = -1000.0) -> void:
	if t1 - t0 < 0.01 or s1 - s0 < 0.01:
		return
	var nt := maxi(1, int(ceil((t1 - t0) / 2.0)))
	var ns := maxi(1, int(ceil((s1 - s0) / 2.0)))
	if nt == 1 and ns == 1:
		_road_rect_single(batch, key, center, along_x, t0, t1, s0, s1, top, bottom)
		return
	for i in range(nt):
		var ta := lerpf(t0, t1, float(i) / nt)
		var tb := lerpf(t0, t1, float(i + 1) / nt)
		for j in range(ns):
			var sa := lerpf(s0, s1, float(j) / ns)
			var sb := lerpf(s0, s1, float(j + 1) / ns)
			_road_rect_single(batch, key, center, along_x, ta, tb, sa, sb, top)
	if bottom > -999.0:
		var axis_t := Vector3.RIGHT if along_x else Vector3.BACK
		var axis_s := Vector3.BACK if along_x else Vector3.RIGHT
		for i in range(nt):
			var ta := lerpf(t0, t1, float(i) / nt)
			var tb := lerpf(t0, t1, float(i + 1) / nt)
			_road_side(batch, key, _road_point(center, along_x, ta, s0, top), _road_point(center, along_x, tb, s0, top), bottom, -axis_s)
			_road_side(batch, key, _road_point(center, along_x, ta, s1, top), _road_point(center, along_x, tb, s1, top), bottom, axis_s)
		for j in range(ns):
			var sa := lerpf(s0, s1, float(j) / ns)
			var sb := lerpf(s0, s1, float(j + 1) / ns)
			_road_side(batch, key, _road_point(center, along_x, t0, sa, top), _road_point(center, along_x, t0, sb, top), bottom, -axis_t)
			_road_side(batch, key, _road_point(center, along_x, t1, sa, top), _road_point(center, along_x, t1, sb, top), bottom, axis_t)


func _road_rect_single(batch: Dictionary, key: String, center: Vector2, along_x: bool, t0: float, t1: float, s0: float, s1: float, top: float, bottom: float = -1000.0) -> void:
	if t1 - t0 < 0.01 or s1 - s0 < 0.01:
		return
	var a := _road_point(center, along_x, t0, s0, top)
	var b := _road_point(center, along_x, t1, s0, top)
	var c := _road_point(center, along_x, t1, s1, top)
	var d := _road_point(center, along_x, t0, s1, top)
	_road_quad(batch, key, a, b, c, d, Vector3.UP)
	if bottom > -999.0:
		var tops: Array = [a, b, c, d]
		var axis_t := Vector3.RIGHT if along_x else Vector3.BACK
		var axis_s := Vector3.BACK if along_x else Vector3.RIGHT
		var normals: Array = [-axis_s, axis_t, axis_s, -axis_t]
		for i in range(4):
			var p: Vector3 = tops[i]
			var q: Vector3 = tops[(i + 1) % 4]
			var pb := Vector3(p.x, bottom, p.z)
			var qb := Vector3(q.x, bottom, q.z)
			_road_quad(batch, key, pb, qb, q, p, normals[i])


func _road_segment(batch: Dictionary, key: String, center: Vector2, along_x: bool, direction: float, t0: float, t1: float, s0: float, s1: float, top: float, bottom: float = -1000.0) -> void:
	var a := direction * t0
	var b := direction * t1
	_road_rect(batch, key, center, along_x, minf(a, b), maxf(a, b), minf(s0, s1), maxf(s0, s1), top, bottom)


func _add_crossing(batch: Dictionary, center: Vector2, along_x: bool, t: float, offset: float, width: float, top: float, length: float = 3.2) -> void:
	var usable := width - 1.5
	var count := maxi(5, int(floor(usable / 1.35)))
	var pitch := usable / float(count)
	for i in range(count):
		var s := offset - usable * 0.5 + (float(i) + 0.5) * pitch
		var stripe := pitch * 0.62
		_road_rect(batch, "road_white", center, along_x, t - length * 0.5, t + length * 0.5, s - stripe * 0.5, s + stripe * 0.5, top + 0.022)


func _finish_road_details(city: Node3D, batch: Dictionary) -> void:
	for key in batch.keys():
		var entry: Dictionary = batch[key]
		var vertices: Array = entry["v"]
		if vertices.is_empty():
			continue
		var normals: Array = entry["n"]
		for vi in range(vertices.size()):
			var original: Vector3 = vertices[vi]
			var displacement := _road_displacement(city, original.x, original.z)
			original.y += displacement
			vertices[vi] = original
			var normal: Vector3 = normals[vi]
			if normal.y > 0.9:
				var dx := _road_displacement(city, original.x + 1.0, original.z) - _road_displacement(city, original.x - 1.0, original.z)
				var dz := _road_displacement(city, original.x, original.z + 1.0) - _road_displacement(city, original.x, original.z - 1.0)
				normals[vi] = Vector3(-dx * 0.5, 1.0, -dz * 0.5).normalized()
		var uvs := PackedVector2Array()
		for v in vertices:
			var p: Vector3 = v
			uvs.append(Vector2(p.x, p.z))
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(vertices)
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array(normals)
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.name = "RoadDetails_" + str(key)
		mi.mesh = mesh
		mi.material_override = _mats[key]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = _vis_building
		mi.visibility_range_end_margin = 20.0
		city.add_child(mi)


func _add_road_arm_curbs(batch: Dictionary, center: Vector2, along_x: bool, direction: float, start: float, finish: float, offset: float, width: float, top: float, sidewalk_width: float) -> void:
	var half := width * 0.5
	for side in [-1.0, 1.0]:
		var sd: float = side
		var inner := offset + sd * half
		# Base escura para destacar o relevo do meio-fio.
		_road_segment(batch, "road_curb_dark", center, along_x, direction, start, finish, inner, inner + sd * 0.52, top + 0.055, top - 0.65)
		var t := start
		var index := 0
		while t < finish - 0.01:
			var end := minf(t + 2.4, finish)
			# Pequenas juntas escuras entre os blocos do meio-fio.
			var key := "road_curb" if index % 4 != 3 else "road_curb_accent"
			_road_segment(batch, key, center, along_x, direction, t, end - 0.055, inner, inner + sd * 0.52, top + 0.18, top + 0.045)
			t = end
			index += 1
		_road_segment(batch, "road_sidewalk", center, along_x, direction, start, finish, inner + sd * 0.52, inner + sd * (0.52 + sidewalk_width), top + 0.13, top - 0.65)


func _prepare_road_terrain(city: Node3D, center: Vector2, cy: float) -> void:
	var steps := 52
	var spacing := 2.0
	var extent := 52.0
	var heights := PackedFloat32Array()
	heights.resize((steps + 1) * (steps + 1))
	for iz in range(steps + 1):
		for ix in range(steps + 1):
			var x := center.x - extent + float(ix) * spacing
			var z := center.y - extent + float(iz) * spacing
			var terrain := _h(x, z)
			# Mantém as ruas acima do terreno e preserva a ligação sobre áreas baixas.
			heights[iz * (steps + 1) + ix] = maxf(0.0, terrain - cy)
	city.set_meta("road_grid", {"base": cy, "center": center, "heights": heights, "steps": steps, "spacing": spacing, "extent": extent})

	var batch: Dictionary = {}
	for ch in city.get_children():
		if not (ch is MeshInstance3D):
			continue
		var mi := ch as MeshInstance3D
		if mi.material_override != _mats["asphalt"] and mi.material_override != _mats["plaza"]:
			continue
		if not (mi.mesh is BoxMesh):
			continue
		var sz: Vector3 = (mi.mesh as BoxMesh).size
		var top := mi.position.y + sz.y * 0.5
		var key := "asphalt" if mi.material_override == _mats["asphalt"] else "plaza"
		_road_grid_rect(batch, key, Vector2.ZERO, mi.position.x - sz.x * 0.5, mi.position.x + sz.x * 0.5, mi.position.z - sz.z * 0.5, mi.position.z + sz.z * 0.5, top, top - 1.5)
		city.remove_child(mi)
		mi.free()
	_finish_road_details(city, batch)


func _road_displacement(city: Node3D, x: float, z: float) -> float:
	if not city.has_meta("road_grid"):
		return 0.0
	var grid: Dictionary = city.get_meta("road_grid")
	var center: Vector2 = grid["center"]
	var heights: PackedFloat32Array = grid["heights"]
	var steps: int = grid["steps"]
	var spacing: float = grid["spacing"]
	var extent: float = grid["extent"]
	var gx := clampf((x - center.x + extent) / spacing, 0.0, float(steps))
	var gz := clampf((z - center.y + extent) / spacing, 0.0, float(steps))
	var ix := mini(int(floor(gx)), steps - 1)
	var iz := mini(int(floor(gz)), steps - 1)
	var fx := gx - float(ix)
	var fz := gz - float(iz)
	var row := steps + 1
	var h00 := heights[iz * row + ix]
	var h10 := heights[iz * row + ix + 1]
	var h01 := heights[(iz + 1) * row + ix]
	var h11 := heights[(iz + 1) * row + ix + 1]
	return lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fz)


func _road_grid_rect(batch: Dictionary, key: String, center: Vector2, t0: float, t1: float, s0: float, s1: float, top: float, bottom: float) -> void:
	var nt := maxi(1, int(ceil((t1 - t0) / 2.0)))
	var ns := maxi(1, int(ceil((s1 - s0) / 2.0)))
	for i in range(nt):
		for j in range(ns):
			var a := _road_point(center, true, lerpf(t0, t1, float(i) / nt), lerpf(s0, s1, float(j) / ns), top)
			var b := _road_point(center, true, lerpf(t0, t1, float(i + 1) / nt), lerpf(s0, s1, float(j) / ns), top)
			var c := _road_point(center, true, lerpf(t0, t1, float(i + 1) / nt), lerpf(s0, s1, float(j + 1) / ns), top)
			var d := _road_point(center, true, lerpf(t0, t1, float(i) / nt), lerpf(s0, s1, float(j + 1) / ns), top)
			_road_quad(batch, key, a, b, c, d, Vector3.UP)
	for i in range(nt):
		var ta := lerpf(t0, t1, float(i) / nt)
		var tb := lerpf(t0, t1, float(i + 1) / nt)
		_road_side(batch, key, _road_point(center, true, ta, s0, top), _road_point(center, true, tb, s0, top), bottom, Vector3.FORWARD)
		_road_side(batch, key, _road_point(center, true, ta, s1, top), _road_point(center, true, tb, s1, top), bottom, Vector3.BACK)
	for j in range(ns):
		var sa := lerpf(s0, s1, float(j) / ns)
		var sb := lerpf(s0, s1, float(j + 1) / ns)
		_road_side(batch, key, _road_point(center, true, t0, sa, top), _road_point(center, true, t0, sb, top), bottom, Vector3.LEFT)
		_road_side(batch, key, _road_point(center, true, t1, sa, top), _road_point(center, true, t1, sb, top), bottom, Vector3.RIGHT)


func _road_side(batch: Dictionary, key: String, a: Vector3, b: Vector3, bottom: float, normal: Vector3) -> void:
	_road_quad(batch, key, Vector3(a.x, bottom, a.z), Vector3(b.x, bottom, b.z), b, a, normal)


func _add_crossroads_details(city: Node3D, center: Vector2, cy: float, length: float, width: float, has_plaza: bool) -> void:
	_prepare_road_terrain(city, center, cy)
	var batch: Dictionary = {}
	var top := cy + 0.20
	var paint := top + 0.020
	var half := width * 0.5
	var junction := 12.0 if has_plaza else half
	for axis in range(2):
		var along_x := axis == 0
		for direction in [-1.0, 1.0]:
			var dr: float = direction
			var finish := length * 0.5
			# Não desenhar marcações por baixo dos edifícios existentes no fim das avenidas.
			if has_plaza and not along_x:
				finish = 37.8 if dr < 0.0 else 37.3
			elif not has_plaza and along_x and dr < 0.0:
				finish = 34.8

			var cross_t := junction + 2.5
			var cross_end := cross_t + 1.6
			_add_crossing(batch, center, along_x, dr * cross_t, 0.0, width, top)
			# Linha de retenção na faixa de chegada.
			var lane_sign := -dr if along_x else dr
			var stop_t := cross_end + 0.65
			_road_segment(batch, "road_white", center, along_x, dr, stop_t, stop_t + 0.32, lane_sign * 0.3, lane_sign * (half - 0.65), paint)

			var line_start := stop_t + 1.1
			for side in [-1.0, 1.0]:
				var edge: float = float(side) * (half - 0.48)
				_road_segment(batch, "road_white", center, along_x, dr, junction + 0.15, cross_t - 1.8, edge - 0.13, edge + 0.13, paint)
				_road_segment(batch, "road_white", center, along_x, dr, cross_end + 0.2, finish, edge - 0.13, edge + 0.13, paint)

			var dash := line_start
			while dash < finish - 0.5:
				_road_segment(batch, "road_yellow", center, along_x, dr, dash, minf(dash + 2.8, finish), -0.17, 0.17, paint)
				dash += 5.0

			_add_road_arm_curbs(batch, center, along_x, dr, junction, finish, 0.0, width, top, 1.98)

	# Arremates nas quatro esquinas do cruzamento.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var fx: float = sx
			var fz: float = sz
			var extent := junction + 2.5
			# Preenche o retorno de cada esquina com calçada.
			if not has_plaza:
				_road_rect(batch, "road_sidewalk", center, true, minf(fx * half, fx * extent), maxf(fx * half, fx * extent), minf(fz * half, fz * extent), maxf(fz * half, fz * extent), top + 0.13, top - 0.65)
			else:
				continue

	if has_plaza:
		var plaza_top := cy + 0.33
		# Contorno contrastante da praça, interrompido nas entradas das quatro avenidas.
		for axis in range(2):
			for direction in [-1.0, 1.0]:
				var dr: float = direction
				for side in [-1.0, 1.0]:
					var sd: float = side
					_road_segment(batch, "road_curb_accent", center, axis == 0, dr, 11.55, 12.0, sd * half, sd * 12.0, plaza_top + 0.025)
	_finish_road_details(city, batch)


func _add_village_road_details(city: Node3D, center: Vector2, cy: float) -> void:
	_prepare_road_terrain(city, center, cy)
	var batch: Dictionary = {}
	var top := cy + 0.30
	var paint := top + 0.020
	for road_side in [-1.0, 1.0]:
		var offset: float = float(road_side) * 20.6
		var crossings: Array = [-32.0, 0.0, 32.0]
		for cross in crossings:
			_add_crossing(batch, center, true, float(cross), offset, 8.0, top, 3.0)
		var spans: Array = [
			Vector2(-41.7, -33.8),
			Vector2(-30.2, -1.8),
			Vector2(1.8, 30.2),
			Vector2(33.8, 41.7)
		]
		for span in spans:
			var sp: Vector2 = span
			for side in [-1.0, 1.0]:
				var edge := offset + float(side) * 3.55
				_road_rect(batch, "road_white", center, true, sp.x, sp.y, edge - 0.12, edge + 0.12, paint)
			var dash := sp.x + 0.7
			while dash < sp.y - 0.4:
				_road_rect(batch, "road_white", center, true, dash, minf(dash + 2.6, sp.y), offset - 0.15, offset + 0.15, paint)
				dash += 4.8
		_add_road_arm_curbs(batch, center, true, 1.0, -42.0, 42.0, offset, 8.0, top, 1.08)
		var rs: float = road_side
		_road_rect(batch, "road_sidewalk", center, false, minf(rs * 5.0, rs * 15.0), maxf(rs * 5.0, rs * 15.0), -1.6, 1.6, cy + 0.305)
	_finish_road_details(city, batch)






func _add_box(
	parent: Node3D,
	pos: Vector3,
	sz: Vector3,
	mat_key: String,
	with_collider: bool = true,
	is_prop: bool = false,
	rot_y: float = 0.0,
	vis_override: float = -1.0
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.rotation.y = rot_y
	mi.material_override = _mats.get(mat_key, _mats["wall_cream"])
	if vis_override > 0.0:
		mi.visibility_range_end = vis_override
	else:
		mi.visibility_range_end = _vis_prop if is_prop else _vis_building
	mi.visibility_range_end_margin = 16.0
	if is_prop or (vis_override > 0.0 and vis_override <= 85.0):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	if with_collider:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = sz
		cs.shape = bs
		sb.add_child(cs)
		mi.add_child(sb)
	return mi


func _add_enterable_building(
	parent: Node3D,
	cx: float,
	cz: float,
	w: float,
	d: float,
	floors: int,
	wall_key: String,
	trim_key: String,
	rot_y: float = 0.0,
	pitched_roof: bool = false,
	style: String = "tilted",
	loot_system: LootSystem = null
) -> Vector3:
	# Garante piso interno nivelado acima dos 4 cantos do terreno e sempre acima do nível da água!
	var hw := w * 0.42
	var hd := d * 0.42
	var ground_y := _h(cx, cz)
	ground_y = maxf(ground_y, _h(cx - hw, cz - hd))
	ground_y = maxf(ground_y, _h(cx + hw, cz - hd))
	ground_y = maxf(ground_y, _h(cx - hw, cz + hd))
	ground_y = maxf(ground_y, _h(cx + hw, cz + hd))
	var floor_y := maxf(ground_y + 0.16, 1.35)
	var floor_h := 4.0
	var wall_t := 0.36
	var door_w := 2.3
	var door_h := 2.85

	var b_root := Node3D.new()
	b_root.name = "EnterableBuilding_%d" % enterable_buildings_count
	b_root.position = Vector3(cx, floor_y, cz)
	b_root.rotation.y = rot_y
	parent.add_child(b_root)

	# 1. Fundação / Rodapé em pedra abaixo do piso (para nunca flutuar em declive ou beira d'água)
	_add_box(b_root, Vector3(0.0, -2.35, 0.0), Vector3(w + 0.30, 4.5, d + 0.30), "stone_base", true, false)

	# 2. Piso interno nivelado com colisão real
	var floor_mat := "floor_wood" if style == "pleasant" else "floor_tile"
	_add_box(b_root, Vector3(0.0, -0.08, 0.0), Vector3(w, 0.16, d), floor_mat, true, false)

	# Degrau / Soleira suave na frente da porta aberta (lado +d/2)
	_add_box(b_root, Vector3(0.0, -0.14, d * 0.5 + 0.55), Vector3(door_w + 1.0, 0.26, 1.1), "sidewalk", true, true)

	# 3. Paredes do TÉRREO ao redor de uma ABERTURA REAL DE PORTA (sem colisor no vão!)
	var side_w := maxf((w - door_w) * 0.5, 1.0)
	var front_z := d * 0.5 - wall_t * 0.5
	# Parede frontal esquerda & direita da porta
	_add_box(b_root, Vector3(-(door_w * 0.5 + side_w * 0.5), floor_h * 0.5, front_z), Vector3(side_w, floor_h, wall_t), wall_key, true, false)
	_add_box(b_root, Vector3((door_w * 0.5 + side_w * 0.5), floor_h * 0.5, front_z), Vector3(side_w, floor_h, wall_t), wall_key, true, false)
	# Bandeira / Lintel acima da porta aberta
	var lintel_h := maxf(floor_h - door_h, 0.5)
	_add_box(b_root, Vector3(0.0, door_h + lintel_h * 0.5, front_z), Vector3(door_w, lintel_h, wall_t), wall_key, true, false)

	# Moldura / Batente estilizado ao redor da porta aberta + folha da porta entreaberta para dentro!
	var frame_mat := "metal" if style == "neon" else "wood"
	_add_box(b_root, Vector3(-door_w * 0.5 + 0.08, door_h * 0.5, front_z + 0.06), Vector3(0.16, door_h, wall_t + 0.14), frame_mat, false, true)
	_add_box(b_root, Vector3(door_w * 0.5 - 0.08, door_h * 0.5, front_z + 0.06), Vector3(0.16, door_h, wall_t + 0.14), frame_mat, false, true)
	_add_box(b_root, Vector3(0.0, door_h + 0.10, front_z + 0.08), Vector3(door_w + 0.35, 0.20, wall_t + 0.22), trim_key, false, true)
	# Folha da porta aberta para dentro (sem bloquear o caminho!)
	_add_box(b_root, Vector3(-door_w * 0.5 + 0.22, door_h * 0.48, front_z - 0.62), Vector3(0.10, door_h * 0.94, 1.05), frame_mat, false, true, 0.25, _vis_interior)

	# Parede dos fundos (-d/2) e paredes laterais (-w/2 e +w/2) do térreo
	_add_box(b_root, Vector3(0.0, floor_h * 0.5, -d * 0.5 + wall_t * 0.5), Vector3(w, floor_h, wall_t), wall_key, true, false)
	_add_box(b_root, Vector3(-w * 0.5 + wall_t * 0.5, floor_h * 0.5, 0.0), Vector3(wall_t, floor_h, d - wall_t * 2.0), wall_key, true, false)
	_add_box(b_root, Vector3(w * 0.5 - wall_t * 0.5, floor_h * 0.5, 0.0), Vector3(wall_t, floor_h, d - wall_t * 2.0), wall_key, true, false)

	# Revestimento interno acolhedor (finíssimo, culling de interior para mobile!)
	var in_wall_mat := "interior_wall_neon" if style == "neon" else "interior_wall"
	var iw := w - wall_t * 2.0 - 0.16
	var id := d - wall_t * 2.0 - 0.16
	_add_box(b_root, Vector3(0.0, floor_h * 0.5, -id * 0.5), Vector3(iw, floor_h - 0.25, 0.06), in_wall_mat, false, true, 0.0, _vis_interior)
	_add_box(b_root, Vector3(-iw * 0.5, floor_h * 0.5, 0.0), Vector3(0.06, floor_h - 0.25, id), in_wall_mat, false, true, 0.0, _vis_interior)
	_add_box(b_root, Vector3(iw * 0.5, floor_h * 0.5, 0.0), Vector3(0.06, floor_h - 0.25, id), in_wall_mat, false, true, 0.0, _vis_interior)

	# 4. Laje / Teto do térreo (com colisão) + Luminária emissiva no teto interno
	_add_box(b_root, Vector3(0.0, floor_h + 0.12, 0.0), Vector3(w + 0.1, 0.24, d + 0.1), "sidewalk", true, false)
	var lamp_mat := "neon_cyan" if style == "neon" else "interior_lamp"
	_add_box(b_root, Vector3(0.0, floor_h - 0.08, 0.0), Vector3(minf(w * 0.34, 3.6), 0.14, 0.9), lamp_mat, false, true, 0.0, _vis_interior)

	# Janelas estilizadas no térreo (laterais e frente ao lado da porta)
	var side_win_w := maxf(side_w * 0.52, 1.2)
	_add_box(b_root, Vector3(-(door_w * 0.5 + side_w * 0.5), 2.15, d * 0.5 + 0.06), Vector3(side_win_w, 1.35, 0.12), "window", false, true)
	_add_box(b_root, Vector3((door_w * 0.5 + side_w * 0.5), 2.15, d * 0.5 + 0.06), Vector3(side_win_w, 1.35, 0.12), "window", false, true)
	_add_box(b_root, Vector3(w * 0.5 + 0.06, 2.15, 0.0), Vector3(0.12, 1.35, d * 0.58), "window", false, true)
	_add_box(b_root, Vector3(-w * 0.5 - 0.06, 2.15, 0.0), Vector3(0.12, 1.35, d * 0.58), "window", false, true)

	# 5. Andares superiores (acima do térreo entrável)
	var total_h := float(floors) * floor_h
	if floors > 1:
		var upper_h := float(floors - 1) * floor_h
		_add_box(b_root, Vector3(0.0, floor_h + upper_h * 0.5, 0.0), Vector3(w, upper_h, d), wall_key, true, false)
		for fl in range(1, floors):
			var wy := 2.1 + float(fl) * floor_h
			_add_box(b_root, Vector3(0.0, wy, d * 0.5 + 0.06), Vector3(w * 0.72, 1.35, 0.12), "window", false, true)
			_add_box(b_root, Vector3(0.0, wy, -d * 0.5 - 0.06), Vector3(w * 0.72, 1.35, 0.12), "window", false, true)
			_add_box(b_root, Vector3(w * 0.5 + 0.06, wy, 0.0), Vector3(0.12, 1.35, d * 0.68), "window", false, true)
			_add_box(b_root, Vector3(-w * 0.5 - 0.06, wy, 0.0), Vector3(0.12, 1.35, d * 0.68), "window", false, true)

	# 6. Telhado / Parapeito estilizado
	_add_box(b_root, Vector3(0.0, total_h + 0.35, 0.0), Vector3(w + 0.7, 0.7, d + 0.7), trim_key, true, false)
	if pitched_roof:
		_add_box(b_root, Vector3(0.0, total_h + 1.25, 0.0), Vector3(w * 0.80, 1.3, d * 0.86), trim_key, false, false)
		_add_box(b_root, Vector3(0.0, total_h + 2.25, 0.0), Vector3(w * 0.46, 1.0, d * 0.70), trim_key, false, false)

	# 7. Móveis, caixotes e props internos leves (culling mobile _vis_interior!)
	_populate_interior(b_root, iw, id, style)

	# 8. Loot real DENTRO da casa/prédio (posicionado no espaço mundial com lock_y!)
	if loot_system != null:
		var local_crate := Vector3(iw * 0.30, 0.03, -id * 0.26)
		var local_pickup := Vector3(-iw * 0.26, 0.86, -id * 0.18) # sobre a mesa interna!
		var world_crate := b_root.position + local_crate.rotated(Vector3.UP, rot_y)
		var world_pickup := b_root.position + local_pickup.rotated(Vector3.UP, rot_y)
		if loot_system.has_method("spawn_interior_crate"):
			loot_system.spawn_interior_crate(world_crate)
			interior_loot_count += 1
		if loot_system.has_method("spawn_interior_pickup"):
			var kind := "weapon" if (enterable_buildings_count % 3 != 2) else "consumable"
			loot_system.spawn_interior_pickup(world_pickup, kind)
			interior_loot_count += 1

	enterable_buildings_count += 1
	return Vector3(cx, floor_y + total_h + 0.75, cz)


func _populate_interior(b_root: Node3D, iw: float, id: float, style: String) -> void:
	var vis := _vis_interior
	# Tapete central estilizado
	var rug_mat := "rug_teal" if style == "neon" else "rug_coral"
	_add_box(b_root, Vector3(0.0, 0.025, 0.2), Vector3(minf(iw * 0.42, 4.2), 0.04, minf(id * 0.36, 3.4)), rug_mat, false, true, 0.0, vis)

	# Mesa / Balcão no quadrante esquerdo-fundo (onde fica o pickup de arma/item!)
	var tx := -iw * 0.26
	var tz := -id * 0.18
	var table_mat := "metal" if style == "neon" else "wood"
	_add_box(b_root, Vector3(tx, 0.78, tz), Vector3(2.2, 0.12, 1.15), table_mat, true, true, 0.0, vis)
	_add_box(b_root, Vector3(tx - 0.92, 0.38, tz - 0.42), Vector3(0.14, 0.76, 0.14), "metal", false, true, 0.0, vis)
	_add_box(b_root, Vector3(tx + 0.92, 0.38, tz - 0.42), Vector3(0.14, 0.76, 0.14), "metal", false, true, 0.0, vis)
	_add_box(b_root, Vector3(tx - 0.92, 0.38, tz + 0.42), Vector3(0.14, 0.76, 0.14), "metal", false, true, 0.0, vis)
	_add_box(b_root, Vector3(tx + 0.92, 0.38, tz + 0.42), Vector3(0.14, 0.76, 0.14), "metal", false, true, 0.0, vis)

	# Caixotes de suprimento empilhados no canto esquerdo-frente
	var cx1 := -iw * 0.36
	var cz1 := id * 0.22
	_add_box(b_root, Vector3(cx1, 0.50, cz1), Vector3(1.0, 1.0, 1.0), "wood", true, true, 0.18, vis)
	_add_box(b_root, Vector3(cx1 + 1.08, 0.42, cz1 + 0.10), Vector3(0.85, 0.84, 0.85), "metal", true, true, -0.15, vis)
	_add_box(b_root, Vector3(cx1 + 0.35, 1.32, cz1 - 0.05), Vector3(0.75, 0.65, 0.75), "wood", false, true, 0.32, vis)

	# Estante / Armário na parede dos fundos
	var shelf_mat := "metal" if style == "neon" else "wood"
	_add_box(b_root, Vector3(0.0, 1.15, -id * 0.5 + 0.38), Vector3(2.4, 2.3, 0.55), shelf_mat, true, true, 0.0, vis)
	if style == "neon":
		# Detalhe neon futurista no armário / console interno
		_add_box(b_root, Vector3(0.0, 2.05, -id * 0.5 + 0.68), Vector3(2.0, 0.14, 0.08), "neon_cyan", false, true, 0.0, vis)
		_add_box(b_root, Vector3(iw * 0.5 - 0.45, 1.20, id * 0.12), Vector3(0.55, 1.4, 2.2), "metal", true, true, 0.0, vis)
		_add_box(b_root, Vector3(iw * 0.5 - 0.75, 1.45, id * 0.12), Vector3(0.08, 0.65, 1.7), "neon_pink", false, true, 0.0, vis)
	else:
		# Sofá estilizado encostado na parede direita
		_add_box(b_root, Vector3(iw * 0.5 - 0.62, 0.38, id * 0.14), Vector3(0.95, 0.52, 2.35), "sofa_blue", true, true, 0.0, vis)
		_add_box(b_root, Vector3(iw * 0.5 - 0.24, 0.82, id * 0.14), Vector3(0.24, 0.68, 2.35), "sofa_blue", false, true, 0.0, vis)


func _add_streetlamp(parent: Node3D, x: float, z: float, glow_key: String = "neon_gold") -> void:
	var y := _h(x, z)
	_add_box(parent, Vector3(x, y + 3.0, z), Vector3(0.28, 6.0, 0.28), "metal", false, true)
	_add_box(parent, Vector3(x, y + 6.1, z), Vector3(0.9, 0.35, 0.9), glow_key, false, true)


func _add_styled_car(parent: Node3D, x: float, z: float, color_key: String, rot_y: float) -> void:
	var y := _h(x, z)
	if parent.has_meta("road_grid"):
		var grid: Dictionary = parent.get_meta("road_grid")
		var center: Vector2 = grid["center"]
		var rel := Vector2(x, z) - center
		var on_road := false
		if parent.name == "City_VilaCentral":
			on_road = absf(absf(rel.y) - 20.6) <= 4.0 and absf(rel.x) <= 42.0
		else:
			var half := 7.0 if parent.name == "City_TorresSolares" else 8.0
			on_road = absf(rel.x) <= half or absf(rel.y) <= half
		if on_road and grid.has("base"):
			y = maxf(y, float(grid["base"]) + _road_displacement(parent, x, z) - 0.05)
	var car := Node3D.new()
	car.position = Vector3(x, y, z)
	car.rotation.y = rot_y
	parent.add_child(car)
	_add_box(car, Vector3(0.0, 0.75, 0.0), Vector3(2.1, 0.9, 4.2), color_key, true, true)
	_add_box(car, Vector3(0.0, 1.45, -0.2), Vector3(1.85, 0.75, 2.1), "window", false, true)


func _add_city_sign(parent: Node3D, x: float, z: float, title: String, accent_col: Color) -> void:
	var y := _h(x, z)
	var lbl := Label3D.new()
	lbl.text = title
	lbl.position = Vector3(x, y + 18.0, z)
	lbl.pixel_size = 0.05
	lbl.font_size = 42
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = accent_col
	lbl.outline_modulate = Color(0.02, 0.05, 0.12, 0.95)
	lbl.outline_size = 12
	lbl.visibility_range_end = 260.0
	parent.add_child(lbl)


# ─────────────────────────────────────────────────────────────────────────────
# CIDADE 1: TORRES SOLARES (Estilo Tilted Towers — Vertical, Vibrante, Urbano)
# ─────────────────────────────────────────────────────────────────────────────
func _build_torres_solares(center: Vector2, loot_system: LootSystem) -> void:
	var city := Node3D.new()
	city.name = "City_TorresSolares"
	add_child(city)
	var cy := _h(center.x, center.y)

	# Calçadas base + cruzamento de avenidas asfaltadas + praça central
	_add_box(city, Vector3(center.x, cy + 0.04, center.y), Vector3(96.0, 0.18, 19.0), "sidewalk", false, false)
	_add_box(city, Vector3(center.x, cy + 0.04, center.y), Vector3(19.0, 0.18, 96.0), "sidewalk", false, false)
	_add_box(city, Vector3(center.x - 29.0, cy + 0.09, center.y), Vector3(34.0, 0.22, 14.0), "asphalt", false, false)
	_add_box(city, Vector3(center.x + 29.0, cy + 0.09, center.y), Vector3(34.0, 0.22, 14.0), "asphalt", false, false)
	_add_box(city, Vector3(center.x, cy + 0.09, center.y - 29.0), Vector3(14.0, 0.22, 34.0), "asphalt", false, false)
	_add_box(city, Vector3(center.x, cy + 0.09, center.y + 29.0), Vector3(14.0, 0.22, 34.0), "asphalt", false, false)
	_add_crossroads_details(city, center, cy, 92.0, 14.0, true)
	_add_box(city, Vector3(center.x, cy + 0.18, center.y), Vector3(24.0, 0.30, 24.0), "plaza", false, false)

	# 6 Torres multi-andares 100% entráveis com portas voltadas para as avenidas!
	var specs := [
		[-26.0, -24.0, 16.0, 14.0, 4, "wall_blue", "roof_metal", 0.0],
		[ 26.0, -24.0, 15.0, 15.0, 3, "wall_coral", "roof_red", 0.0],
		[-28.0,  24.0, 14.0, 18.0, 3, "wall_gold", "roof_slate", PI],
		[ 27.0,  25.0, 17.0, 14.0, 4, "wall_teal", "roof_cyan", PI],
		[  0.0, -44.0, 18.0, 12.0, 2, "wall_cream", "roof_red", 0.0],
		[  0.0,  44.0, 16.0, 13.0, 3, "wall_indigo", "roof_metal", PI],
	]
	for sp in specs:
		var roof_pos := _add_enterable_building(
			city,
			center.x + float(sp[0]),
			center.y + float(sp[1]),
			float(sp[2]),
			float(sp[3]),
			int(sp[4]),
			str(sp[5]),
			str(sp[6]),
			float(sp[7]),
			false,
			"tilted",
			loot_system
		)
		if int(sp[4]) >= 4 and loot_system != null and loot_system.has_method("spawn_drop_crate"):
			loot_system.spawn_drop_crate(roof_pos)

	for p in [Vector2(-11, -11), Vector2(11, -11), Vector2(-11, 11), Vector2(11, 11), Vector2(-36, 0), Vector2(36, 0)]:
		_add_streetlamp(city, center.x + p.x, center.y + p.y, "neon_gold")
	_add_styled_car(city, center.x - 16.0, center.y + 3.5, "wall_coral", 0.08)
	_add_styled_car(city, center.x + 18.0, center.y - 3.5, "wall_blue", 3.05)
	_add_box(city, Vector3(center.x - 6.0, cy + 1.0, center.y - 6.0), Vector3(2.4, 1.8, 2.4), "wood", true, true)
	_add_box(city, Vector3(center.x + 6.0, cy + 1.0, center.y + 6.0), Vector3(2.4, 1.8, 2.4), "wood", true, true)
	_add_city_sign(city, center.x, center.y, "TORRES SOLARES", Color("#FACC15"))


# ─────────────────────────────────────────────────────────────────────────────
# CIDADE 2: CIDADE NEON (Estilo Mega City — Urbano Futurista Colorido)
# ─────────────────────────────────────────────────────────────────────────────
func _build_cidade_neon(center: Vector2, loot_system: LootSystem) -> void:
	var city := Node3D.new()
	city.name = "City_CidadeNeon"
	add_child(city)
	var cy := _h(center.x, center.y)

	_add_box(city, Vector3(center.x, cy + 0.04, center.y), Vector3(92.0, 0.18, 21.0), "sidewalk", false, false)
	_add_box(city, Vector3(center.x, cy + 0.04, center.y), Vector3(21.0, 0.18, 92.0), "sidewalk", false, false)
	_add_box(city, Vector3(center.x, cy + 0.09, center.y), Vector3(88.0, 0.22, 16.0), "asphalt", false, false)
	_add_box(city, Vector3(center.x, cy + 0.09, center.y - 26.0), Vector3(16.0, 0.22, 36.0), "asphalt", false, false)
	_add_box(city, Vector3(center.x, cy + 0.09, center.y + 26.0), Vector3(16.0, 0.22, 36.0), "asphalt", false, false)
	_add_crossroads_details(city, center, cy, 88.0, 16.0, false)

	var specs := [
		[-25.0, -25.0, 15.0, 15.0, 4, "wall_neon_indigo", "neon_cyan", 0.0],
		[ 25.0, -25.0, 16.0, 14.0, 3, "wall_dark", "neon_pink", 0.0],
		[-25.0,  26.0, 16.0, 14.0, 3, "wall_teal", "neon_cyan", PI],
		[ 25.0,  25.0, 15.0, 16.0, 4, "wall_dark", "neon_gold", PI],
		[-44.0,   0.0, 12.0, 18.0, 2, "wall_blue", "neon_pink", PI * 0.5],
	]
	for sp in specs:
		var roof_pos := _add_enterable_building(
			city,
			center.x + float(sp[0]),
			center.y + float(sp[1]),
			float(sp[2]),
			float(sp[3]),
			int(sp[4]),
			str(sp[5]),
			str(sp[6]),
			float(sp[7]),
			false,
			"neon",
			loot_system
		)
		if int(sp[4]) >= 4 and loot_system != null and loot_system.has_method("spawn_drop_crate"):
			loot_system.spawn_drop_crate(roof_pos)

	# Portal Neon Central + Contêineres táticos
	_add_box(city, Vector3(center.x - 8.5, cy + 4.5, center.y), Vector3(1.1, 9.0, 1.1), "wall_dark", true, true)
	_add_box(city, Vector3(center.x + 8.5, cy + 4.5, center.y), Vector3(1.1, 9.0, 1.1), "wall_dark", true, true)
	_add_box(city, Vector3(center.x, cy + 9.2, center.y), Vector3(18.5, 1.0, 1.2), "neon_cyan", false, true)

	_add_box(city, Vector3(center.x + 14.0, cy + 1.4, center.y + 4.0), Vector3(6.2, 2.8, 2.6), "metal", true, true, 0.25)
	_add_box(city, Vector3(center.x - 14.0, cy + 1.4, center.y - 4.0), Vector3(6.2, 2.8, 2.6), "wall_teal", true, true, -0.2)
	for p in [Vector2(-12, -12), Vector2(12, -12), Vector2(-12, 12), Vector2(12, 12)]:
		_add_streetlamp(city, center.x + p.x, center.y + p.y, "neon_cyan")
	_add_styled_car(city, center.x + 4.0, center.y + 22.0, "wall_gold", 1.57)
	_add_city_sign(city, center.x, center.y, "CIDADE NEON", Color("#22D3EE"))


# ─────────────────────────────────────────────────────────────────────────────
# CIDADE 3: VILA CENTRAL (Estilo Pleasant Park — Casas Coloridas + Praça Verde)
# ─────────────────────────────────────────────────────────────────────────────
func _build_vila_central(center: Vector2, loot_system: LootSystem) -> void:
	var city := Node3D.new()
	city.name = "City_VilaCentral"
	add_child(city)
	var cy := _h(center.x, center.y)

	# Anel de rua estilizada ao redor do parque + parque verde + fonte em pedra
	_add_box(city, Vector3(center.x, cy - 0.20, center.y - 20.6), Vector3(84.0, 1.0, 8.0), "asphalt", false, false)
	_add_box(city, Vector3(center.x, cy - 0.20, center.y + 20.6), Vector3(84.0, 1.0, 8.0), "asphalt", false, false)
	_add_village_road_details(city, center, cy)
	_add_box(city, Vector3(center.x, cy + 0.14, center.y), Vector3(30.0, 0.28, 30.0), "grass_park", false, false)
	_add_box(city, Vector3(center.x, cy + 0.65, center.y), Vector3(7.5, 0.9, 7.5), "stone_base", true, true)
	_add_box(city, Vector3(center.x, cy + 0.95, center.y), Vector3(5.8, 0.5, 5.8), "water", false, true)
	_add_box(city, Vector3(center.x, cy + 2.2, center.y), Vector3(1.2, 2.5, 1.2), "stone_base", true, true)

	# 6 Casas suburbanas coloridas 100% entráveis voltadas para o parque!
	var houses := [
		[-32.0, -32.0, 13.0, 11.0, 2, "wall_cream", "roof_red", 0.0],
		[  0.0, -36.0, 14.0, 11.0, 2, "wall_blue", "roof_slate", 0.0],
		[ 32.0, -32.0, 13.0, 11.0, 2, "wall_gold", "roof_red", 0.0],
		[-32.0,  32.0, 13.0, 11.0, 2, "wall_teal", "roof_cyan", PI],
		[  0.0,  36.0, 14.0, 11.0, 2, "wall_coral", "roof_slate", PI],
		[ 32.0,  32.0, 13.0, 11.0, 2, "wall_cream", "roof_cyan", PI],
	]
	for hsp in houses:
		_add_enterable_building(
			city,
			center.x + float(hsp[0]),
			center.y + float(hsp[1]),
			float(hsp[2]),
			float(hsp[3]),
			int(hsp[4]),
			str(hsp[5]),
			str(hsp[6]),
			float(hsp[7]),
			true,
			"pleasant",
			loot_system
		)

	for p in [Vector2(-15, -15), Vector2(15, -15), Vector2(-15, 15), Vector2(15, 15)]:
		_add_streetlamp(city, center.x + p.x, center.y + p.y, "neon_gold")
		_add_box(city, Vector3(center.x + p.x * 0.72, cy + 0.55, center.y + p.y * 0.72), Vector3(2.8, 0.7, 0.9), "wood", true, true)
	_add_styled_car(city, center.x - 22.0, center.y + 4.0, "wall_teal", 0.0)
	_add_city_sign(city, center.x, center.y, "VILA CENTRAL", Color("#4ADE80"))


# ─────────────────────────────────────────────────────────────────────────────
# CASAS DE APOIO ENTRÁVEIS NA ILHA VERDE (perto de Lago Azul e Galpão Velho)
# ─────────────────────────────────────────────────────────────────────────────
func _build_island_outpost_houses(loot_system: LootSystem) -> void:
	var outposts := Node3D.new()
	outposts.name = "IslandEnterableHouses"
	add_child(outposts)
	var specs := [
		[48.0, -45.0, 11.0, 9.5, 1, "wall_cream", "roof_red", 0.4],
		[-62.0, -350.0, 12.0, 10.0, 1, "wall_gold", "roof_slate", -0.35],
	]
	for sp in specs:
		_add_enterable_building(
			outposts,
			float(sp[0]),
			float(sp[1]),
			float(sp[2]),
			float(sp[3]),
			int(sp[4]),
			str(sp[5]),
			str(sp[6]),
			float(sp[7]),
			true,
			"pleasant",
			loot_system
		)


# ─────────────────────────────────────────────────────────────────────────────
# PRÉ-PARTIDA (WARMUP AREA) — Props Estilizados
# ─────────────────────────────────────────────────────────────────────────────
func _build_warmup_island_props(center: Vector2) -> void:
	var wp := Node3D.new()
	wp.name = "WarmupAreaProps"
	add_child(wp)
	var cy := _h(center.x, center.y)

	_add_box(wp, Vector3(center.x, cy + 0.12, center.y), Vector3(24.0, 0.24, 24.0), "plaza", false, true)
	_add_box(wp, Vector3(center.x - 6.0, cy + 3.2, center.y - 10.0), Vector3(1.0, 6.4, 1.0), "wall_blue", true, true)
	_add_box(wp, Vector3(center.x + 6.0, cy + 3.2, center.y - 10.0), Vector3(1.0, 6.4, 1.0), "wall_blue", true, true)
	_add_box(wp, Vector3(center.x, cy + 6.6, center.y - 10.0), Vector3(13.6, 1.0, 1.2), "neon_gold", false, true)

	_add_box(wp, Vector3(center.x - 9.0, cy + 1.0, center.y + 4.0), Vector3(3.2, 2.0, 1.6), "wall_coral", true, true, 0.3)
	_add_box(wp, Vector3(center.x + 9.0, cy + 1.0, center.y + 4.0), Vector3(3.2, 2.0, 1.6), "wall_teal", true, true, -0.3)
	_add_box(wp, Vector3(center.x - 4.5, cy + 0.9, center.y + 8.5), Vector3(2.0, 1.8, 2.0), "wood", true, true)
	_add_box(wp, Vector3(center.x + 5.5, cy + 0.9, center.y - 4.5), Vector3(2.2, 1.8, 2.2), "wood", true, true)
	_add_streetlamp(wp, center.x - 10.0, center.y - 8.0, "neon_cyan")
	_add_streetlamp(wp, center.x + 10.0, center.y - 8.0, "neon_cyan")


## v0.13 (mobile 90 FPS): telhados, marcações de rua, interiores e props decorativos não
## projetam sombra no Android/iOS — reduz draw calls do passe de sombra sem mudar o visual
## quando as sombras estão desligadas (padrão mobile) e alivia quando o jogador as liga.
func _optimize_mobile_shadows(node: Node) -> Dictionary:
	var stats := {"shadows_off": 0, "range_tightened": 0}
	_optimize_mobile_shadows_rec(node, false, stats)
	return stats


func _optimize_mobile_shadows_rec(node: Node, inside_building: bool, stats: Dictionary) -> void:
	var inside := inside_building or str(node.name).begins_with("EnterableBuilding")
	if node is GeometryInstance3D:
		var gi := node as GeometryInstance3D
		var decorative := inside or str(gi.name).begins_with("RoadDetails")
		if not decorative and gi is MeshInstance3D:
			var mat := (gi as MeshInstance3D).material_override
			if mat != null:
				for rk in ["roof_red", "roof_slate", "roof_cyan", "roof_metal"]:
					if _mats.has(rk) and mat == _mats[rk]:
						decorative = true
						break
		if not decorative and gi.visibility_range_end > 0.0 and gi.visibility_range_end <= _vis_prop:
			decorative = true
		if decorative and gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			stats["shadows_off"] = int(stats["shadows_off"]) + 1
		# Props decorativos pequenos: encurta o alcance de visão no mobile quando ainda está longo.
		if decorative and not inside and gi.visibility_range_end > _vis_prop and gi.visibility_range_end <= _vis_building:
			var small := false
			if gi is VisualInstance3D:
				var aabb := gi.get_aabb()
				small = aabb.size.length() < 4.0
			if small:
				gi.visibility_range_end = _vis_prop
				stats["range_tightened"] = int(stats["range_tightened"]) + 1
	for child in node.get_children():
		_optimize_mobile_shadows_rec(child, inside, stats)
