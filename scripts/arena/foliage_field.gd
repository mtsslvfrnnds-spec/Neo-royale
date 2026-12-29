class_name FoliageField
extends Node3D
## Campo de Grama 3D Estilizada e Flores Silvestres da Ilha Verde (Neo Royale — estilo Sausage Man).
## Gera 2 camadas leves de MultiMeshInstance3D:
##  - Layer A: ~5.000 tufos de grama 3D finos e esguios (8 lâminas delicadas) em manchas/faixas orgânicas
##    com paleta verde-prado quente (#4B7524 -> #6B9A34 -> #93BE44) e vento suave no shader.
##  - Layer B: ~250 aglomerados sutis e raros de flores silvestres para manter o foco no gramado vivo.
## Também expõe `upgrade_tree_foliage(map_root)` para atualizar troncos (#6B4423) e copas recortadas
## em 3 tons de verde vibrante (#8FD135 / #5EA826 / #356E1C).
## Respeita GraphicsSettings (Baixo=35%, Médio=65%, Alto=100%, Ultra=100% + alcance estendido).

const GRASS_TARGET_COUNT: int = 5000
const FLOWER_TARGET_COUNT: int = 250
const MIN_GROUND_Y: float = 1.25
const MIN_NORMAL_Y: float = 0.84

const GRASS_SHADER_PATH := "res://shaders/grass_field.gdshader"
const TreeFoliageUpgraderScript := preload("res://scripts/arena/tree_foliage_upgrader.gd")

# Áreas de pradaria ativas (Lago Azul / spawn bem natural + morros, beiras de estrada e POIs)
const MEADOW_ZONES: Array[Dictionary] = [
	{"pos": Vector2(-12.0, -26.0),  "r_min": 0.5,  "r_max": 34.0,  "weight": 5.8},  # Pradaria margem Lago Azul / spawn
	{"pos": Vector2(-22.0, -16.0),  "r_min": 2.0,  "r_max": 78.0,  "weight": 3.4},  # Margem Norte Lago Azul
	{"pos": Vector2(-25.0, -40.0),  "r_min": 20.0, "r_max": 165.0, "weight": 2.5},  # Orla e morros do Lago Azul
	{"pos": Vector2(118.0, -32.0),  "r_min": 4.0,  "r_max": 120.0, "weight": 1.4},  # Lago Azul Leste / beira de estrada
	{"pos": Vector2(-18.0, 128.0),  "r_min": 4.0,  "r_max": 135.0, "weight": 1.5},  # Lago Azul Sul / Campo
	{"pos": Vector2(-345.0, 130.0), "r_min": 8.0,  "r_max": 185.0, "weight": 1.6},  # Floresta
	{"pos": Vector2(95.0, 255.0),   "r_min": 6.0,  "r_max": 175.0, "weight": 1.6},  # Campo Aberto
	{"pos": Vector2(410.0, 170.0),  "r_min": 10.0, "r_max": 165.0, "weight": 1.4},  # Fazenda Abandonada
	{"pos": Vector2(-375.0, -120.0),"r_min": 12.0, "r_max": 150.0, "weight": 1.2},  # Vila Abandonada
	{"pos": Vector2(-465.0, -240.0),"r_min": 12.0, "r_max": 130.0, "weight": 1.0},  # Caminhos Porto Velho
	{"pos": Vector2(-105.0, -365.0),"r_min": 12.0, "r_max": 135.0, "weight": 0.9},  # Galpão Velho
	{"pos": Vector2(315.0, -110.0), "r_min": 12.0, "r_max": 145.0, "weight": 1.0},  # Ruínas
]

# Paleta floral suave e harmoniosa para complementar sem competir com o gramado vivo
const FLOWER_PALETTE: Array[Color] = [
	Color("#F0D35E"), # Amarelo-campo suave
	Color("#78BEE4"), # Azul-céu delicado
	Color("#EE98B6"), # Rosa silvestre suave
	Color("#F7F3E3"), # Branco creme natural
	Color("#E7B05A"), # Âmbar dourado suave
]

var grass_mmi: MultiMeshInstance3D = null
var flower_mmi: MultiMeshInstance3D = null
var _grass_mat: ShaderMaterial = null
var _flower_mat: ShaderMaterial = null

var _total_grass: int = 0
var _total_flowers: int = 0
var _current_quality_scale: float = 1.0
var _height_provider: Node = null
var _is_built: bool = false


func setup(height_provider: Node = null, initial_quality_scale: float = 1.0) -> void:
	_height_provider = height_provider
	_current_quality_scale = initial_quality_scale
	_build_foliage_layers()
	apply_quality_scale(_current_quality_scale)


func upgrade_tree_foliage(map_root: Node3D) -> Dictionary:
	return TreeFoliageUpgraderScript.upgrade_tree_foliage(map_root)


func _exit_tree() -> void:
	_height_provider = null
	_grass_mat = null
	_flower_mat = null
	grass_mmi = null
	flower_mmi = null


func apply_quality_scale(scale: float) -> void:
	_current_quality_scale = clampf(scale, 0.35, 1.45)
	var ratio: float = 1.0
	var fade_start: float = 95.0
	var fade_end: float = 165.0

	if _current_quality_scale <= 0.62:
		# Baixo / Mobile -> 10% das instâncias visíveis perto do jogador (super leve!)
		ratio = 0.10
		fade_start = 18.0
		fade_end = 30.0
	elif _current_quality_scale <= 0.86:
		# Médio -> 65% das instâncias visíveis
		ratio = 0.65
		fade_start = 76.0
		fade_end = 132.0
	elif _current_quality_scale <= 1.08:
		# Alto -> 100% das instâncias visíveis
		ratio = 1.0
		fade_start = 100.0
		fade_end = 170.0
	else:
		# Ultra -> 100% + alcance estendido
		ratio = 1.0
		fade_start = 135.0
		fade_end = 225.0

	var is_mobile := OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios")
	if is_mobile:
		fade_start = minf(fade_start, 28.0)
		fade_end = minf(fade_end, 45.0)
	if grass_mmi != null and grass_mmi.multimesh != null:
		grass_mmi.multimesh.visible_instance_count = clampi(int(round(float(_total_grass) * ratio)), 0, _total_grass)
		grass_mmi.visibility_range_end = 30.0 if (is_mobile or _current_quality_scale <= 0.62) else (fade_end + 10.0)
	if flower_mmi != null and flower_mmi.multimesh != null:
		flower_mmi.multimesh.visible_instance_count = clampi(int(round(float(_total_flowers) * ratio)), 0, _total_flowers)
		flower_mmi.visibility_range_end = 26.0 if (is_mobile or _current_quality_scale <= 0.62) else (fade_end + 6.0)

	if _grass_mat != null:
		_grass_mat.set_shader_parameter("fade_start", fade_start)
		_grass_mat.set_shader_parameter("fade_end", fade_end)
	if _flower_mat != null:
		_flower_mat.set_shader_parameter("fade_start", fade_start * 0.92)
		_flower_mat.set_shader_parameter("fade_end", fade_end * 0.95)


func _build_foliage_layers() -> void:
	if _is_built:
		return
	_is_built = true

	var rng := RandomNumberGenerator.new()
	rng.seed = 20260715

	var shader: Shader = load(GRASS_SHADER_PATH) as Shader

	# Parâmetros do material calibrados para verde-prado quente sem pontas brancas ou menta neon
	_grass_mat = ShaderMaterial.new()
	_grass_mat.shader = shader
	_grass_mat.set_shader_parameter("wind_speed", 1.75)
	_grass_mat.set_shader_parameter("wind_strength", 0.14)
	_grass_mat.set_shader_parameter("wind_turbulence", 0.085)
	_grass_mat.set_shader_parameter("sun_tip_boost", 0.10)
	_grass_mat.set_shader_parameter("translucency", 0.28)
	_grass_mat.set_shader_parameter("roughness_value", 0.76)

	_flower_mat = ShaderMaterial.new()
	_flower_mat.shader = shader
	_flower_mat.set_shader_parameter("wind_speed", 2.05)
	_flower_mat.set_shader_parameter("wind_strength", 0.12)
	_flower_mat.set_shader_parameter("wind_turbulence", 0.095)
	_flower_mat.set_shader_parameter("sun_tip_boost", 0.12)
	_flower_mat.set_shader_parameter("translucency", 0.24)
	_flower_mat.set_shader_parameter("roughness_value", 0.68)

	var grass_mesh := _create_grass_tuft_mesh()
	var flower_mesh := _create_wildflower_cluster_mesh()

	# Amostragem em manchas/faixas orgânicas agrupadas
	var is_mobile := OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios")
	var grass_budget := 1100 if is_mobile else GRASS_TARGET_COUNT
	var flower_budget := 70 if is_mobile else FLOWER_TARGET_COUNT
	var grass_samples := _sample_meadow_points(rng, grass_budget, true)
	var flower_samples := _sample_meadow_points(rng, flower_budget, false)

	_total_grass = grass_samples.size()
	_total_flowers = flower_samples.size()

	# Layer A: Tufos de grama 3D esguios estilo Sausage Man
	var g_mm := MultiMesh.new()
	g_mm.transform_format = MultiMesh.TRANSFORM_3D
	g_mm.use_colors = true
	g_mm.mesh = grass_mesh
	g_mm.instance_count = _total_grass

	for i in range(_total_grass):
		var s: Dictionary = grass_samples[i]
		var pos: Vector3 = s["pos"]
		var yaw: float = rng.randf_range(0.0, TAU)
		var sc_xz: float = rng.randf_range(0.84, 1.16)
		var sc_y: float = rng.randf_range(0.82, 1.14)
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc_xz, sc_y, sc_xz))
		g_mm.set_instance_transform(i, Transform3D(basis, pos + Vector3(0.0, -0.025, 0.0)))

		# Variação quente e sutil em torno do neutro (sem branco nem menta neon)
		var tint_t := rng.randf()
		var g_col := Color(0.86, 0.94, 0.78).lerp(Color(1.04, 1.05, 0.88), tint_t)
		g_mm.set_instance_color(i, g_col)

	grass_mmi = MultiMeshInstance3D.new()
	grass_mmi.name = "GrassTuftsMultiMesh"
	grass_mmi.multimesh = g_mm
	grass_mmi.material_override = _grass_mat
	grass_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grass_mmi)

	# Layer B: Flores silvestres bem sutis e raras
	var f_mm := MultiMesh.new()
	f_mm.transform_format = MultiMesh.TRANSFORM_3D
	f_mm.use_colors = true
	f_mm.mesh = flower_mesh
	f_mm.instance_count = _total_flowers

	for i in range(_total_flowers):
		var s: Dictionary = flower_samples[i]
		var pos: Vector3 = s["pos"]
		var yaw: float = rng.randf_range(0.0, TAU)
		var sc: float = rng.randf_range(0.65, 0.92)
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * rng.randf_range(0.88, 1.06), sc))
		f_mm.set_instance_transform(i, Transform3D(basis, pos + Vector3(0.0, -0.02, 0.0)))

		var base_flower_col: Color = FLOWER_PALETTE[int(s.get("color_idx", 0)) % FLOWER_PALETTE.size()]
		var jitter := rng.randf_range(0.92, 1.04)
		f_mm.set_instance_color(i, Color(
			clampf(base_flower_col.r * jitter, 0.0, 1.0),
			clampf(base_flower_col.g * jitter, 0.0, 1.0),
			clampf(base_flower_col.b * jitter, 0.0, 1.0),
			1.0
		))

	flower_mmi = MultiMeshInstance3D.new()
	flower_mmi.name = "WildflowersMultiMesh"
	flower_mmi.multimesh = f_mm
	flower_mmi.material_override = _flower_mat
	flower_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flower_mmi)


func _sample_meadow_points(rng: RandomNumberGenerator, target_count: int, is_grass: bool) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	var world := get_world_3d()
	var space: PhysicsDirectSpaceState3D = world.direct_space_state if world != null else null

	# Soma dos pesos das zonas de pradaria
	var total_w: float = 0.0
	for z in MEADOW_ZONES:
		total_w += float(z["weight"])

	# Manchas e faixas orgânicas agrupadas (tufos concentrados com pequenos claros naturais entre eles)
	var patch_centers: Array[Dictionary] = []
	if is_grass:
		# 185 manchas/faixas dentro das zonas ativas (spawn/Lago Azul, morros, beiras de estrada)
		for _p in range(185):
			var zone := _pick_zone(rng, total_w)
			var zp: Vector2 = zone["pos"]
			var r_min: float = float(zone["r_min"])
			var r_max: float = float(zone["r_max"])
			var rad: float = lerpf(r_min, r_max, sqrt(rng.randf()))
			var ang: float = rng.randf_range(0.0, TAU)
			var minor_r: float = rng.randf_range(1.6, 4.4)
			var stretch: float = rng.randf_range(1.35, 2.85)
			patch_centers.append({
				"pos": zp + Vector2(cos(ang), sin(ang)) * rad,
				"rx": minor_r * stretch,
				"rz": minor_r,
				"angle": rng.randf_range(0.0, TAU),
				"color_idx": 0,
			})
		# 35 manchas naturais espalhadas pelos morros gerais da ilha
		for _p2 in range(35):
			var minor_r2: float = rng.randf_range(2.2, 5.2)
			var stretch2: float = rng.randf_range(1.3, 2.5)
			patch_centers.append({
				"pos": Vector2(rng.randf_range(-520.0, 520.0), rng.randf_range(-430.0, 480.0)),
				"rx": minor_r2 * stretch2,
				"rz": minor_r2,
				"angle": rng.randf_range(0.0, TAU),
				"color_idx": 0,
			})
	else:
		# Pequenos grupos raros e discretos de flores silvestres
		for _f in range(55):
			var zone := _pick_zone(rng, total_w)
			var ang := rng.randf_range(0.0, TAU)
			var rad := sqrt(rng.randf()) * float(zone["r_max"])
			var zp: Vector2 = zone["pos"]
			patch_centers.append({
				"pos": zp + Vector2(cos(ang), sin(ang)) * rad,
				"color_idx": rng.randi_range(0, FLOWER_PALETTE.size() - 1),
				"radius": rng.randf_range(2.8, 7.5),
			})

	var max_attempts: int = target_count * 4
	var attempts: int = 0
	while results.size() < target_count and attempts < max_attempts:
		attempts += 1
		var x: float = 0.0
		var z: float = 0.0
		var color_idx: int = 0

		if is_grass:
			# 90% em manchas/faixas orgânicas agrupadas, 10% tufos de transição nas bordas
			if rng.randf() < 0.90:
				var patch: Dictionary = patch_centers[rng.randi_range(0, patch_centers.size() - 1)]
				var pp: Vector2 = patch["pos"]
				var rx: float = float(patch["rx"])
				var rz: float = float(patch["rz"])
				var pang: float = float(patch["angle"])
				# Concentração orgânica mais densa no miolo da mancha/faixa
				var radial_u: float = pow(rng.randf(), 0.72)
				var theta: float = rng.randf_range(0.0, TAU)
				var lx: float = cos(theta) * rx * radial_u
				var lz: float = sin(theta) * rz * radial_u
				var ca: float = cos(pang)
				var sa: float = sin(pang)
				x = pp.x + lx * ca - lz * sa
				z = pp.y + lx * sa + lz * ca
			else:
				var zone := _pick_zone(rng, total_w)
				var zp: Vector2 = zone["pos"]
				var r_min: float = float(zone["r_min"])
				var r_max: float = float(zone["r_max"])
				var rad: float = lerpf(r_min, r_max, sqrt(rng.randf()))
				var ang: float = rng.randf_range(0.0, TAU)
				x = zp.x + cos(ang) * rad
				z = zp.y + sin(ang) * rad
		else:
			var patch: Dictionary = patch_centers[rng.randi_range(0, patch_centers.size() - 1)]
			var pp: Vector2 = patch["pos"]
			var pr: float = float(patch["radius"]) * sqrt(rng.randf())
			var pang: float = rng.randf_range(0.0, TAU)
			x = pp.x + cos(pang) * pr
			z = pp.y + sin(pang) * pr
			color_idx = int(patch["color_idx"])

		var hit_info := _query_ground(space, x, z)
		if not bool(hit_info["ok"]):
			continue
		var gy: float = float(hit_info["y"])
		var ny: float = float(hit_info["ny"])
		if gy < MIN_GROUND_Y or ny < MIN_NORMAL_Y:
			continue

		results.append({
			"pos": Vector3(x, gy, z),
			"color_idx": color_idx,
		})

	return results


func _pick_zone(rng: RandomNumberGenerator, total_w: float) -> Dictionary:
	var pick := rng.randf_range(0.0, total_w)
	var acc := 0.0
	for z in MEADOW_ZONES:
		acc += float(z["weight"])
		if pick <= acc:
			return z
	return MEADOW_ZONES[0]


func _query_ground(space: PhysicsDirectSpaceState3D, x: float, z: float) -> Dictionary:
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, 220.0, z), Vector3(x, -30.0, z))
		q.collision_mask = 1
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var pos: Vector3 = hit["position"]
			var nrm: Vector3 = hit["normal"]
			return {"ok": true, "y": pos.y, "ny": nrm.y}
	if _height_provider != null and _height_provider.has_method("get_terrain_height"):
		var hy := float(_height_provider.call("get_terrain_height", x, z))
		return {"ok": true, "y": hy, "ny": 1.0}
	return {"ok": false, "y": 0.0, "ny": 0.0}


func _create_grass_tuft_mesh() -> ArrayMesh:
	# 8 lâminas finas, esguias e levemente inclinadas estilo Sausage Man
	# (largura 0.045-0.062 m, altura 0.24-0.40 m, 40 triângulos por tufo)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Paleta verde-prado quente (sem pontas brancas ou menta neon)
	var root_col := Color("#4B7524")
	var mid_col := Color("#6B9A34")
	var upper_col := Color("#7EAC3C")
	var tip_col := Color("#93BE44")

	# Arranjo em faixa/grupo orgânico com leve direção de inclinação natural
	var blade_configs := [
		{"angle": 0.14,  "height": 0.40, "width": 0.060, "lean": 0.15, "offset": Vector3( 0.048, 0.0,  0.012)},
		{"angle": 0.88,  "height": 0.34, "width": 0.054, "lean": 0.14, "offset": Vector3(-0.042, 0.0,  0.056)},
		{"angle": 1.66,  "height": 0.29, "width": 0.050, "lean": 0.12, "offset": Vector3(-0.066, 0.0, -0.018)},
		{"angle": 2.48,  "height": 0.37, "width": 0.058, "lean": 0.15, "offset": Vector3( 0.016, 0.0, -0.064)},
		{"angle": 3.30,  "height": 0.26, "width": 0.046, "lean": 0.11, "offset": Vector3( 0.072, 0.0, -0.032)},
		{"angle": 4.12,  "height": 0.32, "width": 0.052, "lean": 0.13, "offset": Vector3(-0.024, 0.0, -0.044)},
		{"angle": 4.94,  "height": 0.24, "width": 0.045, "lean": 0.10, "offset": Vector3( 0.010, 0.0,  0.038)},
		{"angle": 5.72,  "height": 0.35, "width": 0.056, "lean": 0.14, "offset": Vector3(-0.078, 0.0,  0.026)},
	]

	for cfg in blade_configs:
		var ang: float = float(cfg["angle"])
		var h: float = float(cfg["height"])
		var w: float = float(cfg["width"])
		var lean: float = float(cfg["lean"])
		var off: Vector3 = cfg["offset"]

		var right := Vector3(cos(ang), 0.0, sin(ang))
		var fwd := Vector3(-sin(ang), 0.0, cos(ang))
		var nrm := (fwd + Vector3(0.0, 0.78, 0.0)).normalized()

		# Arco orgânico esguio em 2 dobras afinando até uma ponta delicada
		var p0_l := off - right * (w * 0.50)
		var p0_r := off + right * (w * 0.50)
		var p1_l := off - right * (w * 0.31) + Vector3(0.0, h * 0.45, 0.0) + fwd * (lean * 0.22)
		var p1_r := off + right * (w * 0.31) + Vector3(0.0, h * 0.45, 0.0) + fwd * (lean * 0.22)
		var p2_l := off - right * (w * 0.14) + Vector3(0.0, h * 0.78, 0.0) + fwd * (lean * 0.62)
		var p2_r := off + right * (w * 0.14) + Vector3(0.0, h * 0.78, 0.0) + fwd * (lean * 0.62)
		var p3 := off + Vector3(0.0, h, 0.0) + fwd * lean

		_add_quad(st, p0_l, p0_r, p1_r, p1_l, root_col, mid_col, nrm, 0.0, 0.45)
		_add_quad(st, p1_l, p1_r, p2_r, p2_l, mid_col, upper_col, nrm, 0.45, 0.78)
		_add_tri(st, p2_l, p2_r, p3, upper_col, tip_col, nrm, 0.78, 1.0)

	return st.commit()


func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col_bot: Color, col_top: Color, nrm: Vector3, v_bot: float, v_top: float) -> void:
	st.set_normal(nrm)
	st.set_color(col_bot); st.set_uv(Vector2(0.0, v_bot)); st.add_vertex(a)
	st.set_color(col_bot); st.set_uv(Vector2(1.0, v_bot)); st.add_vertex(b)
	st.set_color(col_top); st.set_uv(Vector2(1.0, v_top)); st.add_vertex(c)
	st.set_color(col_bot); st.set_uv(Vector2(0.0, v_bot)); st.add_vertex(a)
	st.set_color(col_top); st.set_uv(Vector2(1.0, v_top)); st.add_vertex(c)
	st.set_color(col_top); st.set_uv(Vector2(0.0, v_top)); st.add_vertex(d)


func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, tip: Vector3, col_bot: Color, col_top: Color, nrm: Vector3, v_bot: float, v_top: float) -> void:
	st.set_normal(nrm)
	st.set_color(col_bot); st.set_uv(Vector2(0.0, v_bot)); st.add_vertex(a)
	st.set_color(col_bot); st.set_uv(Vector2(1.0, v_bot)); st.add_vertex(b)
	st.set_color(col_top); st.set_uv(Vector2(0.5, v_top)); st.add_vertex(tip)


func _create_wildflower_cluster_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stem_col := Color("#4B7524")
	var petal_col := Color(1.0, 1.0, 1.0, 1.0)
	var stems := [
		Vector3(0.0, 0.34, 0.0),
		Vector3(0.07, 0.28, 0.05),
		Vector3(-0.06, 0.30, -0.04),
	]
	for top: Vector3 in stems:
		var base := Vector3(top.x * 0.4, 0.0, top.z * 0.4)
		var r := Vector3(0.014, 0.0, 0.0)
		var nrm := Vector3(0.0, 1.0, 0.0)
		_add_quad(st, base - r, base + r, top + r * 0.6, top - r * 0.6, stem_col, stem_col, nrm, 0.0, 0.75)
		var pr := 0.048
		for p in range(4):
			var a0 := float(p) * (PI * 0.5)
			var a1 := a0 + PI * 0.42
			var v0 := top + Vector3(cos(a0) * pr, 0.015, sin(a0) * pr)
			var v1 := top + Vector3(cos(a1) * pr, 0.015, sin(a1) * pr)
			_add_tri(st, top, v0, v1, petal_col, petal_col, nrm, 0.82, 1.0)
	return st.commit()
