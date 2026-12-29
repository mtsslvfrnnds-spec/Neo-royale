extends Node3D
class_name ArenaX1

## Mapa compacto e independente de X1 (1v1) para Salas Personalizadas do Neo Royale.
## Simetria rotacional 180°, otimizado para 90 FPS no mobile (materiais e texturas compartilhados).

const APOTHEM := 17.0 # Distancia do centro ate a face interna da parede (diametro interno ~34m)
const WALL_HEIGHT := 4.4
const WALL_THICKNESS := 0.85
const FENCE_HEIGHT := 2.4
const BARRIER_TOP := 11.5
const WORLD_LAYER := 1
const BARRIER_LAYER := 1 | (1 << 7) # world + limite_mapa

const TEX_DIR := "res://assets/textures/arena_x1/"

var _mats: Dictionary = {}
var _mesh_count: int = 0
var _body_count: int = 0
var _tex_count: int = 0


func _ready() -> void:
	if get_node_or_null("ArenaGeometry") != null:
		return
	_build_materials()
	var root := Node3D.new()
	root.name = "ArenaGeometry"
	add_child(root)

	_build_floor(root)
	_build_perimeter(root)
	_build_central_platform(root)
	_build_inner_ring_and_ramps(root)
	_build_crate_clusters(root)
	_build_spawn_pads(root)
	_build_ground_beacons(root)
	if get_tree() != null and get_tree().current_scene == self:
		call_deferred("_init_x1_runtime")


# --- API publica de Spawns ---

func get_player1_spawn() -> Marker3D:
	return get_node_or_null("Player1Spawn") as Marker3D


func get_player2_spawn() -> Marker3D:
	return get_node_or_null("Player2Spawn") as Marker3D


func get_spectator_spawn() -> Marker3D:
	return get_node_or_null("SpectatorSpawn") as Marker3D


func get_spawn_transforms() -> Dictionary:
	var p1 := get_player1_spawn()
	var p2 := get_player2_spawn()
	var sp := get_spectator_spawn()
	return {
		"player1": p1.global_transform if p1 else Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-13.2, 0.1, 0.0)),
		"player2": p2.global_transform if p2 else Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(13.2, 0.1, 0.0)),
		"spectator": sp.global_transform if sp else Transform3D(Basis.IDENTITY, Vector3(0.0, 10.5, 16.0)),
	}


func get_arena_stats() -> Dictionary:
	return {
		"apothem_m": APOTHEM,
		"vertex_radius_m": APOTHEM / cos(PI / 8.0),
		"inner_diameter_m": APOTHEM * 2.0,
		"shared_materials": _mats.size(),
		"loaded_textures": _tex_count,
		"mesh_instances": _mesh_count,
		"static_bodies": _body_count,
	}


# --- Materiais Compartilhados (Mobile 90 FPS) ---

func _load_tex(filename: String) -> Texture2D:
	var path := TEX_DIR + filename
	var tex := load(path) as Texture2D
	if tex != null:
		_tex_count += 1
	return tex


func _make_mat(
	color: Color,
	rough: float = 0.72,
	metal: float = 0.08,
	tex_file: String = "",
	uv_scale: Vector3 = Vector3.ONE,
	triplanar: bool = false
) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	if tex_file != "":
		var t := _load_tex(tex_file)
		if t != null:
			m.albedo_texture = t
			m.uv1_scale = uv_scale
			m.uv1_triplanar = triplanar
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return m


func _build_materials() -> void:
	_mats["floor"] = _make_mat(Color(1, 1, 1), 0.78, 0.06, "floor_concrete.png", Vector3(0.18, 0.18, 0.18), true)
	_mats["hazard"] = _make_mat(Color(1, 1, 1), 0.65, 0.08, "hazard_stripe.png", Vector3(0.85, 0.85, 0.85), true)
	_mats["wall"] = _make_mat(Color(1, 1, 1), 0.74, 0.10, "wall_panel.png", Vector3(3.0, 1.0, 1.0), false)
	_mats["cover"] = _make_mat(Color(1, 1, 1), 0.70, 0.12, "cover_wall.png", Vector3(1.0, 1.0, 1.0), false)
	_mats["crate_mil"] = _make_mat(Color(1, 1, 1), 0.62, 0.22, "crate_military.png")
	_mats["crate_org"] = _make_mat(Color(1, 1, 1), 0.58, 0.15, "crate_orange.png")
	_mats["crate_grn"] = _make_mat(Color(1, 1, 1), 0.60, 0.16, "crate_green.png")
	_mats["pallet"] = _make_mat(Color(1, 1, 1), 0.85, 0.02, "pallet_wood.png")

	_mats["slate_dark"] = _make_mat(Color(0.24, 0.29, 0.35), 0.52, 0.35)
	_mats["steel_mid"] = _make_mat(Color(0.36, 0.42, 0.49), 0.48, 0.38)
	_mats["orange_trim"] = _make_mat(Color(0.88, 0.51, 0.17), 0.45, 0.20)
	_mats["dark_recess"] = _make_mat(Color(0.10, 0.13, 0.17), 0.82, 0.15)

	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.11, 0.21, 0.31, 1.0)
	glass.roughness = 0.15
	glass.metallic = 0.65
	_mats["glass"] = glass

	var fence := StandardMaterial3D.new()
	fence.albedo_texture = _load_tex("chainlink_fence.png")
	fence.uv1_scale = Vector3(10.0, 2.0, 1.0)
	fence.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	fence.alpha_scissor_threshold = 0.45
	fence.cull_mode = BaseMaterial3D.CULL_DISABLED
	fence.roughness = 0.45
	fence.metallic = 0.55
	_mats["fence"] = fence

	var cyan := StandardMaterial3D.new()
	cyan.albedo_color = Color(0.22, 0.95, 1.0)
	cyan.emission_enabled = true
	cyan.emission = Color(0.18, 0.92, 1.0)
	cyan.emission_energy_multiplier = 2.6
	cyan.roughness = 0.25
	_mats["cyan_glow"] = cyan

	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color(1.0, 0.96, 0.86)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.93, 0.78)
	lamp.emission_energy_multiplier = 2.4
	lamp.roughness = 0.2
	_mats["lamp_glow"] = lamp

	var holo := StandardMaterial3D.new()
	holo.albedo_color = Color(0.20, 0.92, 1.0, 0.11)
	holo.emission_enabled = true
	holo.emission = Color(0.16, 0.88, 1.0)
	holo.emission_energy_multiplier = 0.72
	holo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	holo.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	holo.cull_mode = BaseMaterial3D.CULL_DISABLED
	holo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mats["holo_cyan"] = holo


# --- Helpers de Geometria e Colisao ---

func _add_box(
	parent: Node3D,
	pos: Vector3,
	size: Vector3,
	mat_key: String,
	rot_y: float = 0.0,
	with_collision: bool = true,
	col_layer: int = WORLD_LAYER,
	cast_shadow: bool = true
) -> Node3D:
	var holder: Node3D
	if with_collision:
		var body := StaticBody3D.new()
		body.collision_layer = col_layer
		body.collision_mask = 0
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
		holder = body
		_body_count += 1
	else:
		holder = Node3D.new()

	holder.position = pos
	holder.rotation.y = rot_y

	if mat_key != "":
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		bm.material = _mats[mat_key]
		mi.mesh = bm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
		_mesh_count += 1

	parent.add_child(holder)
	return holder


func _add_cyl(
	parent: Node3D,
	pos: Vector3,
	top_r: float,
	bot_r: float,
	height: float,
	sides: int,
	mat_key: String,
	rot_y: float = 0.0,
	cast_shadow: bool = true
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = height
	cm.radial_segments = sides
	cm.rings = 1
	cm.material = _mats[mat_key]
	mi.mesh = cm
	mi.position = pos
	mi.rotation.y = rot_y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	_mesh_count += 1
	return mi


func _add_ramp(parent: Node3D, pos: Vector3, width: float, length: float, height: float, rot_y: float) -> void:
	# Rampa em cunha: sobe ao longo de +Z local (de z = -length/2 em y=0 ate z = +length/2 em y=height)
	var hw := width * 0.5
	var hl := length * 0.5
	var pts := PackedVector3Array([
		Vector3(-hw, 0.0, -hl), Vector3(hw, 0.0, -hl),
		Vector3(-hw, 0.0, hl), Vector3(hw, 0.0, hl),
		Vector3(-hw, height, hl), Vector3(hw, height, hl),
	])

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var add_tri := func(a: Vector3, b: Vector3, c: Vector3, u0: Vector2, u1: Vector2, u2: Vector2) -> void:
		var n := (b - a).cross(c - a).normalized()
		st.set_normal(n); st.set_uv(u0); st.add_vertex(a)
		st.set_normal(n); st.set_uv(u1); st.add_vertex(b)
		st.set_normal(n); st.set_uv(u2); st.add_vertex(c)

	# Superficie inclinada (topo)
	add_tri.call(pts[0], pts[1], pts[5], Vector2(0, 0), Vector2(1, 0), Vector2(1, 1))
	add_tri.call(pts[0], pts[5], pts[4], Vector2(0, 0), Vector2(1, 1), Vector2(0, 1))
	# Parede traseira (+Z)
	add_tri.call(pts[2], pts[4], pts[5], Vector2(0, 0), Vector2(0, 1), Vector2(1, 1))
	add_tri.call(pts[2], pts[5], pts[3], Vector2(0, 0), Vector2(1, 1), Vector2(1, 0))
	# Laterais
	add_tri.call(pts[0], pts[4], pts[2], Vector2(0, 0), Vector2(1, 1), Vector2(1, 0))
	add_tri.call(pts[1], pts[3], pts[5], Vector2(0, 0), Vector2(1, 0), Vector2(1, 1))
	# Base
	add_tri.call(pts[0], pts[2], pts[3], Vector2(0, 0), Vector2(0, 1), Vector2(1, 1))
	add_tri.call(pts[0], pts[3], pts[1], Vector2(0, 0), Vector2(1, 1), Vector2(1, 0))

	var mesh := st.commit()
	mesh.surface_set_material(0, _mats["steel_mid"])

	var body := StaticBody3D.new()
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	body.position = pos
	body.rotation.y = rot_y

	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	body.add_child(mi)
	_mesh_count += 1

	var col := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	col.shape = shape
	body.add_child(col)
	_body_count += 1

	# Faixas taticas laterais laranja/amarelo na borda da rampa
	for sx: float in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var slope_len := sqrt(length * length + height * height)
		bm.size = Vector3(0.14, 0.08, slope_len)
		bm.material = _mats["hazard"]
		rail.mesh = bm
		rail.position = Vector3(sx * (hw - 0.06), height * 0.5 + 0.03, 0.0)
		rail.rotation.x = -atan2(height, length)
		body.add_child(rail)
		_mesh_count += 1

	parent.add_child(body)


# --- 1. Piso Modular + Faixas Taticas ---

func _build_floor(root: Node3D) -> void:
	var fnode := Node3D.new()
	fnode.name = "Floor"
	root.add_child(fnode)

	var vertex_r := APOTHEM / cos(PI / 8.0) + 0.6
	_add_cyl(fnode, Vector3(0.0, -0.25, 0.0), vertex_r, vertex_r, 0.5, 8, "floor", PI / 8.0, false)

	# Colisao plana unica do piso (sem emendas!)
	var floor_body := StaticBody3D.new()
	floor_body.name = "FloorCollision"
	floor_body.collision_layer = WORLD_LAYER
	floor_body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(40.0, 1.0, 40.0)
	col.shape = shape
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(col)
	fnode.add_child(floor_body)
	_body_count += 1

	# Faixas taticas amarelas/ambar no piso (perimetro da area central e corredores de spawn)
	for i in range(6):
		var a := i * (PI / 3.0) + PI / 6.0
		var r := 4.35
		_add_box(fnode, Vector3(cos(a) * r, 0.008, sin(a) * r), Vector3(3.4, 0.015, 0.42), "hazard", -a + PI * 0.5, false, WORLD_LAYER, false)

	# Linhas de delimitacao tatica nos corredores dos spawns (eixo X)
	for sx: float in [-1.0, 1.0]:
		_add_box(fnode, Vector3(sx * 10.6, 0.008, 0.0), Vector3(0.45, 0.015, 4.6), "hazard", 0.0, false, WORLD_LAYER, false)
		for sz: float in [-1.0, 1.0]:
			_add_box(fnode, Vector3(sx * 13.2, 0.008, sz * 2.55), Vector3(4.8, 0.015, 0.32), "hazard", 0.0, false, WORLD_LAYER, false)


# --- 2. Perimetro Octogonal (Paredes, Pilares Laranja/Ciano, Portoes, Cabines, Cerca, Refletores) ---

func _build_perimeter(root: Node3D) -> void:
	var pnode := Node3D.new()
	pnode.name = "Perimeter"
	root.add_child(pnode)

	var side_len := 2.0 * APOTHEM * tan(PI / 8.0) # ~14.08m
	var vertex_r := APOTHEM / cos(PI / 8.0)       # ~18.40m

	for i in range(8):
		var angle := i * (PI / 4.0) # 0 (+X), 45, 90 (+Z), 135, 180 (-X), 225, 270 (-Z), 315
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var wall_rot := -angle + PI * 0.5
		var wall_pos := dir * (APOTHEM + WALL_THICKNESS * 0.5)

		# Parede externa principal
		_add_box(pnode, Vector3(wall_pos.x, WALL_HEIGHT * 0.5, wall_pos.z), Vector3(side_len + 0.3, WALL_HEIGHT, WALL_THICKNESS), "wall", wall_rot, true)

		# Friso superior saliente em aco azul-ardosia
		var cap_pos := dir * (APOTHEM + WALL_THICKNESS * 0.35)
		_add_box(pnode, Vector3(cap_pos.x, WALL_HEIGHT + 0.14, cap_pos.z), Vector3(side_len + 0.4, 0.28, WALL_THICKNESS + 0.22), "slate_dark", wall_rot, false)

		# Cerca de tela metalica (chain-link) acima da parede
		var fence_pos := dir * (APOTHEM + 0.18)
		_add_box(pnode, Vector3(fence_pos.x, WALL_HEIGHT + 0.28 + FENCE_HEIGHT * 0.5, fence_pos.z), Vector3(side_len - 0.4, FENCE_HEIGHT, 0.06), "fence", wall_rot, false, WORLD_LAYER, false)
		# Travessa superior da cerca
		_add_box(pnode, Vector3(fence_pos.x, WALL_HEIGHT + 0.28 + FENCE_HEIGHT, fence_pos.z), Vector3(side_len, 0.12, 0.14), "slate_dark", wall_rot, false)
		# Postes intermediarios da cerca
		var tangent := Vector3(-sin(angle), 0.0, cos(angle))
		for p_off: float in [-4.4, 0.0, 4.4]:
			var post_p := fence_pos + tangent * p_off
			_add_box(pnode, Vector3(post_p.x, WALL_HEIGHT + 0.28 + FENCE_HEIGHT * 0.5, post_p.z), Vector3(0.14, FENCE_HEIGHT, 0.14), "slate_dark", wall_rot, false)

		# Barreira invisivel anti-jetpack sobre a parede
		var bar_h := BARRIER_TOP - WALL_HEIGHT
		_add_box(pnode, Vector3(wall_pos.x, WALL_HEIGHT + bar_h * 0.5, wall_pos.z), Vector3(side_len + 1.2, bar_h, 0.6), "", wall_rot, true, BARRIER_LAYER, false)

		# Paredes Norte (i=6, -Z) e Sul (i=2, +Z): Arco/Portao tatico + Cabine de Caster elevada
		if i == 2 or i == 6:
			_build_gate_and_caster_booth(pnode, dir, wall_rot)

	# Teto invisivel anti-jetpack
	_add_box(pnode, Vector3(0.0, BARRIER_TOP + 0.5, 0.0), Vector3(40.0, 1.0, 40.0), "", 0.0, true, BARRIER_LAYER, false)

	# 8 Pilares chanfrados nos vertices + abracadeiras laranja + luz ciano vertical + torres de refletores
	for i in range(8):
		var v_angle := i * (PI / 4.0) + (PI / 8.0)
		var v_dir := Vector3(cos(v_angle), 0.0, sin(v_angle))
		var v_pos := v_dir * (vertex_r - 0.15)
		var v_rot := -v_angle + PI * 0.5

		# Corpo principal do pilar
		_add_box(pnode, Vector3(v_pos.x, 2.55, v_pos.z), Vector3(1.55, 5.1, 1.55), "slate_dark", v_rot, true)
		# Chanfro frontal (voltado para o centro)
		var inner_p := v_dir * (vertex_r - 0.92)
		_add_box(pnode, Vector3(inner_p.x, 2.45, inner_p.z), Vector3(1.1, 4.7, 0.32), "steel_mid", v_rot, false)
		# Abracadeiras/suportes laranja-ambar no topo e na base
		var clamp_p := v_dir * (vertex_r - 0.85)
		_add_box(pnode, Vector3(clamp_p.x, 4.35, clamp_p.z), Vector3(1.42, 0.52, 0.58), "orange_trim", v_rot, false)
		_add_box(pnode, Vector3(clamp_p.x, 0.52, clamp_p.z), Vector3(1.42, 0.56, 0.58), "orange_trim", v_rot, false)
		# Faixa vertical emissiva ciano brilhante no recesso frontal
		var glow_p := v_dir * (vertex_r - 1.09)
		_add_box(pnode, Vector3(glow_p.x, 2.45, glow_p.z), Vector3(0.22, 3.25, 0.08), "cyan_glow", v_rot, false, WORLD_LAYER, false)

		# Torre de Refletor de Estadio (nos 8 cantos para silhueta de arena icônica)
		_build_stadium_light_tower(pnode, v_dir, vertex_r, v_rot)


func _build_gate_and_caster_booth(parent: Node3D, dir: Vector3, wall_rot: float) -> void:
	# Portao tatico recuado na base da parede
	var gate_p := dir * (APOTHEM - 0.12)
	_add_box(parent, Vector3(gate_p.x, 1.55, gate_p.z), Vector3(3.8, 3.1, 0.35), "dark_recess", wall_rot, false)
	# Moldura espessa do portao (colunas laterais + lintel)
	var tangent := Vector3(-dir.z, 0.0, dir.x)
	for side: float in [-1.0, 1.0]:
		var jamb := dir * (APOTHEM - 0.32) + tangent * (side * 2.15)
		_add_box(parent, Vector3(jamb.x, 1.75, jamb.z), Vector3(0.65, 3.5, 0.72), "slate_dark", wall_rot, true)
		_add_box(parent, Vector3(jamb.x, 2.95, jamb.z), Vector3(0.70, 0.36, 0.78), "orange_trim", wall_rot, false)
	var lintel := dir * (APOTHEM - 0.34)
	_add_box(parent, Vector3(lintel.x, 3.45, lintel.z), Vector3(5.0, 0.65, 0.80), "slate_dark", wall_rot, false)
	# Barra ciano acima do portao
	var g_glow := dir * (APOTHEM - 0.76)
	_add_box(parent, Vector3(g_glow.x, 3.45, g_glow.z), Vector3(3.2, 0.14, 0.08), "cyan_glow", wall_rot, false, WORLD_LAYER, false)

	# Cabine de Controle / Caster elevada acima da parede
	var booth_p := dir * (APOTHEM + 0.75)
	_add_box(parent, Vector3(booth_p.x, WALL_HEIGHT + 1.55, booth_p.z), Vector3(7.4, 2.6, 2.8), "slate_dark", wall_rot, false)
	# Janela de vidro escuro azulado voltada para a arena
	var win_p := dir * (APOTHEM - 0.66)
	_add_box(parent, Vector3(win_p.x, WALL_HEIGHT + 1.55, win_p.z), Vector3(6.2, 1.35, 0.12), "glass", wall_rot, false)
	# Friso laranja + teto saliente da cabine
	_add_box(parent, Vector3(booth_p.x, WALL_HEIGHT + 2.98, booth_p.z), Vector3(7.9, 0.32, 3.3), "steel_mid", wall_rot, false)
	var trim_p := dir * (APOTHEM - 0.62)
	_add_box(parent, Vector3(trim_p.x, WALL_HEIGHT + 0.68, trim_p.z), Vector3(6.6, 0.20, 0.18), "orange_trim", wall_rot, false)


func _build_stadium_light_tower(parent: Node3D, v_dir: Vector3, vertex_r: float, v_rot: float) -> void:
	var base_p := v_dir * (vertex_r + 0.25)
	# Mastro principal (duas hastes em trelica leve)
	var tangent := Vector3(-v_dir.z, 0.0, v_dir.x)
	for s: float in [-0.32, 0.32]:
		var leg := base_p + tangent * s
		_add_box(parent, Vector3(leg.x, 7.6, leg.z), Vector3(0.18, 5.6, 0.18), "slate_dark", v_rot, false)
	# Travessas da trelica
	for ty: float in [5.8, 7.2, 8.6, 9.9]:
		_add_box(parent, Vector3(base_p.x, ty, base_p.z), Vector3(0.84, 0.12, 0.16), "steel_mid", v_rot, false)

	# Cabeca de refletores inclinada para o centro da arena
	var head := Node3D.new()
	head.position = Vector3(base_p.x, 10.45, base_p.z)
	head.rotation.y = v_rot
	parent.add_child(head)

	var tilt := Node3D.new()
	tilt.rotation.x = 0.42
	head.add_child(tilt)

	_add_box(tilt, Vector3(0.0, 0.0, -0.15), Vector3(2.35, 1.05, 0.28), "slate_dark", 0.0, false)
	# Banco de 3x2 lampadas emissivas
	for row: float in [-0.22, 0.22]:
		for col: float in [-0.72, 0.0, 0.72]:
			_add_box(tilt, Vector3(col, row, -0.32), Vector3(0.56, 0.32, 0.08), "lamp_glow", 0.0, false, WORLD_LAYER, false)


# --- 3. Plataforma Central Hexagonal ---

func _build_central_platform(root: Node3D) -> void:
	var cnode := Node3D.new()
	cnode.name = "CentralPlatform"
	root.add_child(cnode)

	# Base hexagonal chanfrada
	_add_cyl(cnode, Vector3(0.0, 0.09, 0.0), 3.35, 3.65, 0.18, 6, "slate_dark", 0.0, true)
	_add_cyl(cnode, Vector3(0.0, 0.19, 0.0), 2.95, 3.05, 0.04, 6, "steel_mid", 0.0, false)

	# Colisao suave da plataforma central (cilindro baixo)
	var body := StaticBody3D.new()
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 3.35
	shape.height = 0.20
	col.shape = shape
	body.position = Vector3(0.0, 0.10, 0.0)
	body.add_child(col)
	cnode.add_child(body)
	_body_count += 1

	# Duplo anel hexagonal emissivo ciano brilhante
	for ring_data: Array in [[2.62, 2.86, 0.16], [1.62, 1.78, 0.13]]:
		var r: float = ring_data[0]
		var seg_len: float = ring_data[1]
		var seg_w: float = ring_data[2]
		for i in range(6):
			var a := i * (PI / 3.0) + (PI / 6.0)
			_add_box(cnode, Vector3(cos(a) * r, 0.22, sin(a) * r), Vector3(seg_len, 0.035, seg_w), "cyan_glow", -a + PI * 0.5, false, WORLD_LAYER, false)

	# Nucleo central hexagonal ciano
	_add_cyl(cnode, Vector3(0.0, 0.22, 0.0), 0.42, 0.42, 0.035, 6, "cyan_glow", 0.0, false)


# --- 4. Anel Interno de Coberturas, Rampas e Muretas (Simetria 180°) ---

func _build_inner_ring_and_ramps(root: Node3D) -> void:
	var rnode := Node3D.new()
	rnode.name = "InnerRing"
	root.add_child(rnode)

	# A) 2 Plataformas Taticas Elevadas nos flancos Norte/Sul (z = +-9.8) com 4 Rampas suaves
	for sz: float in [-1.0, 1.0]:
		var plat_h := 0.85
		var plat_z := sz * 9.8
		_add_box(rnode, Vector3(0.0, plat_h * 0.5, plat_z), Vector3(5.2, plat_h, 2.8), "slate_dark", 0.0, true)
		_add_box(rnode, Vector3(0.0, plat_h + 0.02, plat_z), Vector3(4.9, 0.05, 2.5), "floor", 0.0, false)
		# Parede de cobertura total na borda voltada ao centro (rampas laterais livres)
		var cover_z := plat_z - sz * 1.18
		_add_cover_wall(rnode, Vector3(0.0, plat_h, cover_z), 3.6, 2.20, 0.42, 0.0, "PlatformCover")
		# 2 Rampas largas (esquerda e direita) subindo para a plataforma
		for sx: float in [-1.0, 1.0]:
			# sx=-1: sobe de x=-6.2 ate x=-2.6 (+X); sx=+1: sobe de x=+6.2 ate x=+2.6 (-X)
			var ramp_rot := PI * 0.5 if sx < 0.0 else -PI * 0.5
			_add_ramp(rnode, Vector3(sx * 4.4, 0.0, plat_z), 2.8, 3.6, plat_h, ramp_rot)

	# B) Paredes de cobertura total formando anel balanceado (simetria 180°)
	# 2 Paredes frontais aos spawns (com espaco amplo de flanqueio acima e abaixo)
	for sx: float in [-1.0, 1.0]:
		_add_cover_wall(rnode, Vector3(sx * 8.4, 0.0, 0.0), 4.0, 2.40, 0.56, PI * 0.5, "SpawnCover")

	# 4 Paredes diagonais do anel interno
	var diag_specs := [
		[Vector3(-8.2, 0.0, -5.5), 3.4, 2.30, 0.54, PI * 0.25],
		[Vector3(8.2, 0.0, 5.5), 3.4, 2.30, 0.54, PI * 0.25],
		[Vector3(-8.2, 0.0, 5.5), 3.4, 2.30, 0.54, -PI * 0.25],
		[Vector3(8.2, 0.0, -5.5), 3.4, 2.30, 0.54, -PI * 0.25],
	]
	for sp: Array in diag_specs:
		_add_cover_wall(rnode, sp[0], sp[1], sp[2], sp[3], sp[4], "DiagonalCover")

	# C) 4 Paredes curtas internas flanqueando o hexagono central (peeks rapidos de 1v1)
	var inner_specs := [
		[Vector3(-4.5, 0.0, -4.4), 2.4, 2.20, 0.46, -PI * 0.25],
		[Vector3(4.5, 0.0, 4.4), 2.4, 2.20, 0.46, -PI * 0.25],
		[Vector3(-4.5, 0.0, 4.4), 2.4, 2.20, 0.46, PI * 0.25],
		[Vector3(4.5, 0.0, -4.4), 2.4, 2.20, 0.46, PI * 0.25],
	]
	for sp: Array in inner_specs:
		_add_cover_wall(rnode, sp[0], sp[1], sp[2], sp[3], sp[4], "InnerCover")


# height = altura total, incluindo a tampa superior. Cobertura total para personagens de ~1,75 m.
func _add_cover_wall(parent: Node3D, base_pos: Vector3, length: float, height: float, thickness: float, rot_y: float, wall_name: String = "CoverWall") -> void:
	var grp := Node3D.new()
	grp.name = wall_name
	grp.position = base_pos
	grp.rotation.y = rot_y
	parent.add_child(grp)

	# Dois paineis modulares sobrepostos mantem a proporcao da textura sem esticar as molduras.
	var cap_h := 0.10
	var panel_h := (height - cap_h) * 0.5
	var body := StaticBody3D.new()
	body.name = "CoverCollision"
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	body.position = Vector3(0.0, height * 0.5, 0.0)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(length, height, thickness)
	col.shape = shape
	body.add_child(col)
	grp.add_child(body)
	_body_count += 1

	for tier in range(2):
		_add_box(grp, Vector3(0.0, panel_h * (float(tier) + 0.5), 0.0), Vector3(length, panel_h, thickness), "cover", 0.0, false)

	# Travessa intermediaria, topo metalico e acabamentos com espessura fixa (nao esticados)
	_add_box(grp, Vector3(0.0, panel_h, 0.0), Vector3(length, 0.10, thickness + 0.06), "slate_dark", 0.0, false)
	_add_box(grp, Vector3(0.0, height - cap_h * 0.5, 0.0), Vector3(length + 0.12, cap_h, thickness + 0.10), "slate_dark", 0.0, false)
	# Cantos reforcados com detalhe laranja e luz ciano discreta nas extremidades
	for sx: float in [-1.0, 1.0]:
		var ex := sx * (length * 0.5 - 0.12)
		var post_h := height - cap_h
		_add_box(grp, Vector3(ex, post_h * 0.5, 0.0), Vector3(0.28, post_h, thickness + 0.12), "slate_dark", 0.0, false)
		_add_box(grp, Vector3(ex, height - 0.31, 0.0), Vector3(0.32, 0.22, thickness + 0.16), "orange_trim", 0.0, false)
		_add_box(grp, Vector3(ex, 0.32, 0.0), Vector3(0.32, 0.18, thickness + 0.16), "orange_trim", 0.0, false)
		_add_box(grp, Vector3(sx * (length * 0.5 + 0.04), height * 0.50, 0.0), Vector3(0.06, 0.64, 0.14), "cyan_glow", 0.0, false, WORLD_LAYER, false)


# --- 5. Pilhas de Caixotes Militares e Paletes (Simetria 180°) ---

func _make_crate_cluster(parent: Node3D, cluster_name: String, pos: Vector3, rot_y: float, s: float) -> Node3D:
	var grp := Node3D.new()
	grp.name = cluster_name + ("_Side1" if s > 0.0 else "_Side2")
	grp.position = Vector3(pos.x * s, pos.y, pos.z * s)
	grp.rotation.y = rot_y if s > 0.0 else rot_y + PI
	parent.add_child(grp)
	return grp


func _add_stack_piece(parent: Node3D, x: float, bottom: float, z: float, size: Vector3, mat_key: String) -> void:
	_add_box(parent, Vector3(x, bottom + size.y * 0.5, z), size, mat_key, 0.0, true)


func _build_crate_clusters(root: Node3D) -> void:
	var cnode := Node3D.new()
	cnode.name = "Crates"
	root.add_child(cnode)

	# 3 pares de clusters com simetria rotacional exata de 180°.
	# Cada coluna recebe dois niveis de caixas para oferecer cobertura total.
	for s: float in [1.0, -1.0]:
		# Cluster A: Corredor externo flanco (perto do spawn, cobertura de rotacao)
		var a := _make_crate_cluster(cnode, "ClusterA", Vector3(11.4, 0.0, 5.2), 0.25, s)
		_add_stack_piece(a, 0.0, 0.0, 0.0, Vector3(2.3, 0.18, 1.5), "pallet")
		_add_stack_piece(a, -0.555, 0.18, 0.0, Vector3(1.08, 1.06, 1.10), "crate_mil")
		_add_stack_piece(a, -0.555, 1.24, 0.0, Vector3(1.04, 1.16, 1.06), "crate_grn") # topo 2.40 m
		_add_stack_piece(a, 0.555, 0.18, 0.0, Vector3(1.04, 1.01, 1.04), "crate_org")
		_add_stack_piece(a, 0.555, 1.19, 0.0, Vector3(1.00, 1.01, 1.00), "crate_mil") # topo 2.20 m

		# Cluster B: Outro flanco do corredor externo
		var b := _make_crate_cluster(cnode, "ClusterB", Vector3(10.8, 0.0, -6.4), -0.35, s)
		_add_stack_piece(b, 0.0, 0.0, 0.0, Vector3(2.1, 0.18, 1.4), "pallet")
		_add_stack_piece(b, -0.40, 0.18, 0.0, Vector3(1.16, 1.06, 1.16), "crate_org")
		_add_stack_piece(b, -0.40, 1.24, 0.0, Vector3(1.10, 1.21, 1.10), "crate_mil") # topo 2.45 m
		_add_stack_piece(b, 0.60, 0.18, 0.0, Vector3(0.80, 1.00, 1.00), "crate_grn")
		_add_stack_piece(b, 0.60, 1.18, 0.0, Vector3(0.78, 0.97, 0.96), "crate_org") # topo 2.15 m

		# Cluster C: Caixotes taticos perto do miolo (entre a rampa e o centro)
		var c := _make_crate_cluster(cnode, "ClusterC", Vector3(5.2, 0.0, -0.9), 0.10, s)
		_add_stack_piece(c, 0.0, 0.0, 0.0, Vector3(1.35, 0.16, 1.35), "pallet")
		_add_stack_piece(c, 0.0, 0.16, 0.0, Vector3(1.12, 1.07, 1.12), "crate_grn")
		_add_stack_piece(c, 0.0, 1.23, 0.0, Vector3(1.06, 1.07, 1.06), "crate_org") # topo 2.30 m


# --- 6. Pads de Spawn Simetricos com Holograma Ciano ---

func _build_spawn_pads(root: Node3D) -> void:
	var snode := Node3D.new()
	snode.name = "SpawnPads"
	root.add_child(snode)

	for sx: float in [-1.0, 1.0]:
		var pad_pos := Vector3(sx * 13.2, 0.0, 0.0)
		# Base circular metalica
		_add_cyl(snode, pad_pos + Vector3(0.0, 0.04, 0.0), 1.65, 1.82, 0.08, 16, "slate_dark", 0.0, false)
		_add_cyl(snode, pad_pos + Vector3(0.0, 0.09, 0.0), 1.38, 1.45, 0.03, 16, "steel_mid", 0.0, false)

		# Duplo anel emissivo ciano (construido com 12 segmentos leves)
		for ring_r: float in [1.46, 0.92]:
			var seg_len := 2.0 * ring_r * tan(PI / 12.0) + 0.03
			for k in range(12):
				var a := k * (PI / 6.0)
				_add_box(snode, pad_pos + Vector3(cos(a) * ring_r, 0.115, sin(a) * ring_r), Vector3(seg_len, 0.03, 0.10), "cyan_glow", -a + PI * 0.5, false, WORLD_LAYER, false)

		# Cone/cilindro translucido de luz holografica ciano (aberto no topo/base)
		var holo_mi := _add_cyl(snode, pad_pos + Vector3(0.0, 1.35, 0.0), 1.05, 1.42, 2.5, 16, "holo_cyan", 0.0, false)
		(holo_mi.mesh as CylinderMesh).cap_top = false
		(holo_mi.mesh as CylinderMesh).cap_bottom = false

		# Totem / escudo holografico ciano junto a parede externa atras do spawn
		var totem_x := sx * 16.05
		_add_box(snode, Vector3(totem_x, 0.45, 0.0), Vector3(0.55, 0.90, 2.2), "slate_dark", 0.0, true)
		_add_box(snode, Vector3(totem_x - sx * 0.18, 0.45, 0.0), Vector3(0.24, 0.22, 1.8), "orange_trim", 0.0, false)
		# Painel holografico flutuante acima do totem
		_add_box(snode, Vector3(totem_x - sx * 0.22, 2.15, 0.0), Vector3(0.08, 1.95, 2.1), "holo_cyan", 0.0, false, WORLD_LAYER, false)
		# Moldura ciano do holograma
		_add_box(snode, Vector3(totem_x - sx * 0.22, 3.12, 0.0), Vector3(0.10, 0.09, 2.16), "cyan_glow", 0.0, false, WORLD_LAYER, false)
		_add_box(snode, Vector3(totem_x - sx * 0.22, 1.18, 0.0), Vector3(0.10, 0.09, 2.16), "cyan_glow", 0.0, false, WORLD_LAYER, false)


# --- 7. Mini Beacons / Lanternas Ciano no Chao ---

func _build_ground_beacons(root: Node3D) -> void:
	var bnode := Node3D.new()
	bnode.name = "GroundBeacons"
	root.add_child(bnode)

	var positions := [
		Vector3(-6.2, 0.0, -3.2), Vector3(6.2, 0.0, 3.2),
		Vector3(-6.2, 0.0, 3.2), Vector3(6.2, 0.0, -3.2),
		Vector3(-10.2, 0.0, -2.5), Vector3(10.2, 0.0, 2.5),
		Vector3(-10.2, 0.0, 2.5), Vector3(10.2, 0.0, -2.5),
	]
	for p: Vector3 in positions:
		_add_cyl(bnode, p + Vector3(0.0, 0.14, 0.0), 0.16, 0.22, 0.28, 6, "slate_dark", 0.0, false)
		_add_cyl(bnode, p + Vector3(0.0, 0.30, 0.0), 0.12, 0.12, 0.10, 6, "cyan_glow", 0.0, false)


# --- Runtime Jogavel X1 (1v1) & Modo Espectador (v12) ---

const _X1_PLAYER_SCENE := preload("res://scenes/player/jade_player.tscn")
const _X1_SPECTATOR_SCRIPT := preload("res://scripts/arena/spectator_camera.gd")
const _X1_REMOTE_MGR_SCRIPT := preload("res://scripts/arena/remote_player_manager.gd")

var _x1_runtime_started: bool = false
var _x1_player: CharacterBody3D = null
var _x1_bot_manager: BotManager = null
var _x1_remote_mgr: Node3D = null
var _x1_spectator_cam: Node3D = null
var _x1_hud_layer: CanvasLayer = null
var _x1_mobile_hud: MobileTouchHUD = null
var _x1_hp_lbl: Label = null
var _x1_status_lbl: Label = null
var _x1_end_panel: PanelContainer = null
var _x1_end_title: Label = null
var _x1_finished: bool = false


func _exit_tree() -> void:
	_x1_disconnect_mp()


func _init_x1_runtime() -> void:
	if _x1_runtime_started:
		return
	_x1_runtime_started = true

	var oc := get_node_or_null("/root/OnlineClient")
	var is_mp := oc != null and bool(oc.call("is_in_multiplayer_match"))
	var is_spec := GameState != null and GameState.is_spectator

	_x1_remote_mgr = _X1_REMOTE_MGR_SCRIPT.new()
	_x1_remote_mgr.name = "RemotePlayerManager"
	add_child(_x1_remote_mgr)
	if is_mp:
		_x1_connect_mp()

	var spawns := get_spawn_transforms()
	var p1_tf: Transform3D = spawns["player1"]
	var p2_tf: Transform3D = spawns["player2"]
	var sp_tf: Transform3D = spawns["spectator"]

	if is_spec:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		if not is_mp:
			_x1_bot_manager = BotManager.new()
			_x1_bot_manager.name = "X1BotManager"
			add_child(_x1_bot_manager)
			_x1_bot_manager.setup([], null, null, [], 0)
			_x1_bot_manager.spawn_bot_at(p1_tf.origin + Vector3(0.0, 0.2, 0.0), "KiraNeon", p2_tf.origin, "char_kira_neon")
			_x1_bot_manager.spawn_bot_at(p2_tf.origin + Vector3(0.0, 0.2, 0.0), "SoraSolar", p1_tf.origin, "char_sora_solar")
			_x1_bot_manager.update_zone(Vector2.ZERO, 40.0, 0.0, true)
		_x1_spectator_cam = _X1_SPECTATOR_SCRIPT.new()
		add_child(_x1_spectator_cam)
		if _x1_spectator_cam.has_method("setup"):
			_x1_spectator_cam.call("setup", sp_tf.origin, Vector3(0.0, 1.4, 0.0))
		if _x1_spectator_cam.has_method("set_altitude_bounds"):
			_x1_spectator_cam.call("set_altitude_bounds", 1.5, 42.0)
		if _x1_spectator_cam.has_method("set_targets_provider"):
			_x1_spectator_cam.call("set_targets_provider", Callable(self, "_x1_collect_spectator_targets"))
		if _x1_spectator_cam.has_signal("exit_requested"):
			_x1_spectator_cam.connect("exit_requested", _x1_return_to_lobby)
		return

	# Modo Jogável 1v1
	_x1_player = _X1_PLAYER_SCENE.instantiate() as CharacterBody3D
	_x1_player.name = "JadePlayer"
	add_child(_x1_player)
	_x1_player.global_transform = p1_tf
	_x1_player.global_position.y += 0.25
	if _x1_player.has_method("set_drop_control_locked"):
		_x1_player.call("set_drop_control_locked", false)
	var cam := _x1_player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	if cam != null:
		cam.current = true
	# Equipa 2 armas táticas prontas para o X1
	if _x1_player.has_method("equip_pickup"):
		_x1_player.call("equip_pickup", {"item": {
			"kind": "weapon", "id": "ar_neo", "name": "AR-24 Neo", "rarity_name": "Épica",
			"damage": 26, "fire_rate": 0.11, "mag_size": 30, "ammo": 30, "reserve": 180,
			"auto": true, "range": 140.0, "reload_time": 1.6, "ads_fov": 52.0
		}})
		_x1_player.call("equip_pickup", {"item": {
			"kind": "weapon", "id": "smg_pulse", "name": "Pulse-9 SMG", "rarity_name": "Rara",
			"damage": 19, "fire_rate": 0.08, "mag_size": 36, "ammo": 36, "reserve": 180,
			"auto": true, "range": 95.0, "reload_time": 1.35, "ads_fov": 56.0
		}})
	if _x1_player.has_signal("hud_updated"):
		_x1_player.connect("hud_updated", _x1_on_player_hud_updated)
	if _x1_player.has_signal("weapon_fired"):
		_x1_player.connect("weapon_fired", _x1_on_player_weapon_fired)
	if _x1_player.has_signal("player_eliminated"):
		_x1_player.connect("player_eliminated", _x1_on_player_eliminated)

	# Se não estiver em sala online com outro humano, cria oponente IA no Player2Spawn
	if not is_mp:
		_x1_bot_manager = BotManager.new()
		_x1_bot_manager.name = "X1BotManager"
		add_child(_x1_bot_manager)
		_x1_bot_manager.setup([], _x1_player, null, [], 0)
		_x1_bot_manager.spawn_bot_at(p2_tf.origin + Vector3(0.0, 0.25, 0.0), "KiraNeon (X1)", p1_tf.origin, "char_kira_neon")
		_x1_bot_manager.update_zone(Vector2.ZERO, 40.0, 0.0, true)
		_x1_bot_manager.bot_eliminated.connect(_x1_on_bot_eliminated)

	_x1_build_hud()


func _x1_build_hud() -> void:
	_x1_hud_layer = CanvasLayer.new()
	_x1_hud_layer.name = "X1HUDLayer"
	_x1_hud_layer.layer = 50
	add_child(_x1_hud_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_x1_hud_layer.add_child(root)

	# Barra superior compacta Arena X1
	var top_sb := StyleBoxFlat.new()
	top_sb.bg_color = Color(0.04, 0.08, 0.16, 0.85)
	top_sb.border_color = Color("#38BDF8")
	top_sb.set_border_width_all(2)
	top_sb.set_corner_radius_all(12)
	top_sb.content_margin_left = 14
	top_sb.content_margin_right = 14
	top_sb.content_margin_top = 6
	top_sb.content_margin_bottom = 6

	var top_panel := PanelContainer.new()
	top_panel.anchor_left = 0.5
	top_panel.anchor_right = 0.5
	top_panel.anchor_top = 0.0
	top_panel.offset_left = -210.0
	top_panel.offset_right = 210.0
	top_panel.offset_top = 14.0
	top_panel.offset_bottom = 56.0
	top_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_panel.add_theme_stylebox_override("panel", top_sb)
	root.add_child(top_panel)

	_x1_status_lbl = Label.new()
	_x1_status_lbl.text = "ARENA X1  •  1v1 TÁTICO"
	_x1_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_x1_status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_x1_status_lbl.add_theme_font_size_override("font_size", 15)
	_x1_status_lbl.add_theme_color_override("font_color", Color("#E0F2FE"))
	top_panel.add_child(_x1_status_lbl)

	# Botão SAIR no topo esquerdo
	var exit_btn := Button.new()
	exit_btn.text = "← LOBBY"
	exit_btn.anchor_left = 0.0
	exit_btn.anchor_top = 0.0
	exit_btn.offset_left = 16.0
	exit_btn.offset_top = 16.0
	exit_btn.offset_right = 120.0
	exit_btn.offset_bottom = 54.0
	exit_btn.add_theme_font_size_override("font_size", 14)
	exit_btn.add_theme_color_override("font_color", Color("#FCA5A5"))
	exit_btn.pressed.connect(_x1_return_to_lobby)
	root.add_child(exit_btn)

	# Vida / Escudo inferior central
	_x1_hp_lbl = Label.new()
	_x1_hp_lbl.text = "VIDA 100  •  ESCUDO 50"
	_x1_hp_lbl.anchor_left = 0.5
	_x1_hp_lbl.anchor_right = 0.5
	_x1_hp_lbl.anchor_top = 1.0
	_x1_hp_lbl.anchor_bottom = 1.0
	_x1_hp_lbl.offset_left = -150.0
	_x1_hp_lbl.offset_right = 150.0
	_x1_hp_lbl.offset_top = -48.0
	_x1_hp_lbl.offset_bottom = -16.0
	_x1_hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_x1_hp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_x1_hp_lbl.add_theme_font_size_override("font_size", 16)
	_x1_hp_lbl.add_theme_color_override("font_color", Color("#4ADE80"))
	root.add_child(_x1_hp_lbl)

	# Mobile Touch HUD
	_x1_mobile_hud = MobileTouchHUD.new()
	_x1_mobile_hud.name = "MobileTouchHUD"
	_x1_mobile_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_x1_mobile_hud)
	if _x1_player != null:
		_x1_mobile_hud.bind_player(_x1_player)
	_x1_mobile_hud.action_triggered.connect(func(act: String) -> void:
		if _x1_player != null and _x1_player.has_method("trigger_touch_action"):
			_x1_player.call("trigger_touch_action", act)
	)
	var touch_on := OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios") or (GraphicsSettings != null and GraphicsSettings.touch_controls_enabled)
	_x1_mobile_hud.visible = touch_on

	# Painel de fim de rodada X1
	_x1_end_panel = PanelContainer.new()
	_x1_end_panel.anchor_left = 0.5
	_x1_end_panel.anchor_right = 0.5
	_x1_end_panel.anchor_top = 0.5
	_x1_end_panel.anchor_bottom = 0.5
	_x1_end_panel.offset_left = -220.0
	_x1_end_panel.offset_right = 220.0
	_x1_end_panel.offset_top = -90.0
	_x1_end_panel.offset_bottom = 90.0
	_x1_end_panel.visible = false
	_x1_end_panel.add_theme_stylebox_override("panel", top_sb)
	root.add_child(_x1_end_panel)

	var evb := VBoxContainer.new()
	evb.alignment = BoxContainer.ALIGNMENT_CENTER
	evb.add_theme_constant_override("separation", 14)
	_x1_end_panel.add_child(evb)

	_x1_end_title = Label.new()
	_x1_end_title.text = "VITÓRIA NO X1!"
	_x1_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_x1_end_title.add_theme_font_size_override("font_size", 26)
	_x1_end_title.add_theme_color_override("font_color", Color("#4ADE80"))
	evb.add_child(_x1_end_title)

	var ehb := HBoxContainer.new()
	ehb.alignment = BoxContainer.ALIGNMENT_CENTER
	ehb.add_theme_constant_override("separation", 12)
	evb.add_child(ehb)

	var rematch_btn := Button.new()
	rematch_btn.text = "JOGAR NOVAMENTE"
	rematch_btn.pressed.connect(func() -> void:
		get_tree().reload_current_scene()
	)
	ehb.add_child(rematch_btn)

	var lobby_btn := Button.new()
	lobby_btn.text = "VOLTAR AO LOBBY"
	lobby_btn.pressed.connect(_x1_return_to_lobby)
	ehb.add_child(lobby_btn)


func _x1_on_player_hud_updated(data: Dictionary) -> void:
	if _x1_hp_lbl != null:
		_x1_hp_lbl.text = "VIDA %d  •  ESCUDO %d" % [int(data.get("hp", 100)), int(data.get("shield", 50))]


func _x1_on_player_weapon_fired(origin: Vector3, dir: Vector3, weapon_data: Dictionary) -> void:
	if _x1_finished:
		return
	var space := get_world_3d().direct_space_state
	var max_range := float(weapon_data.get("range", 120.0))
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir.normalized() * max_range)
	query.exclude = [_x1_player.get_rid()] if _x1_player != null else []
	query.collide_with_areas = true
	query.collide_with_bodies = true
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return
	var col = hit.get("collider")
	var dmg := float(weapon_data.get("damage", 24.0))
	var wname := str(weapon_data.get("name", "AR-24 Neo"))
	if col != null and col.has_meta("bot_id") and _x1_bot_manager != null:
		_x1_bot_manager.apply_damage(int(col.get_meta("bot_id")), dmg, bool(col.get_meta("is_head", false)), true, wname, "VOCÊ")
	elif col != null and col.has_meta("remote_player_id"):
		var oc := get_node_or_null("/root/OnlineClient")
		if oc != null and oc.has_method("send_pvp_hit"):
			oc.call("send_pvp_hit", str(col.get_meta("remote_player_id")), dmg, bool(col.get_meta("is_head", false)), wname)


func _x1_on_bot_eliminated(_bot_id: int, _bot_name: String, _killer_name: String, _pos: Vector3) -> void:
	_x1_show_end("🏆 VITÓRIA NO X1!", Color("#4ADE80"))


func _x1_on_player_eliminated() -> void:
	_x1_show_end("💀 ELIMINADO NO X1", Color("#F87171"))


func _x1_show_end(title_txt: String, col: Color) -> void:
	if _x1_finished:
		return
	_x1_finished = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if _x1_end_title != null:
		_x1_end_title.text = title_txt
		_x1_end_title.add_theme_color_override("font_color", col)
	if _x1_end_panel != null:
		_x1_end_panel.visible = true


func _x1_collect_spectator_targets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _x1_remote_mgr != null:
		var rdict = _x1_remote_mgr.get("_players")
		if rdict is Dictionary:
			for pid in (rdict as Dictionary).keys():
				var rec: Dictionary = rdict[pid]
				if bool(rec.get("alive", true)):
					var rn := rec.get("root") as Node3D
					if rn != null and is_instance_valid(rn):
						out.append({"name": str(rec.get("nickname", pid)), "node": rn})
	if _x1_bot_manager != null:
		var blist = _x1_bot_manager.get("bots")
		if blist is Array:
			for b in blist:
				if b is Dictionary and bool(b.get("alive", false)):
					var bn := b.get("node") as Node3D
					if bn != null and is_instance_valid(bn):
						out.append({"name": str(b.get("name", "Lutador")), "node": bn})
	return out


func _x1_connect_mp() -> void:
	var oc := get_node_or_null("/root/OnlineClient")
	if oc == null:
		return
	if not oc.remote_state_received.is_connected(_x1_on_remote_state):
		oc.remote_state_received.connect(_x1_on_remote_state)
	if not oc.remote_player_left.is_connected(_x1_on_remote_left):
		oc.remote_player_left.connect(_x1_on_remote_left)
	if not oc.pvp_damaged.is_connected(_x1_on_pvp_damaged):
		oc.pvp_damaged.connect(_x1_on_pvp_damaged)
	if not oc.pvp_match_won.is_connected(_x1_on_pvp_won):
		oc.pvp_match_won.connect(_x1_on_pvp_won)


func _x1_disconnect_mp() -> void:
	var oc := get_node_or_null("/root/OnlineClient")
	if oc == null:
		return
	if oc.remote_state_received.is_connected(_x1_on_remote_state):
		oc.remote_state_received.disconnect(_x1_on_remote_state)
	if oc.remote_player_left.is_connected(_x1_on_remote_left):
		oc.remote_player_left.disconnect(_x1_on_remote_left)
	if oc.pvp_damaged.is_connected(_x1_on_pvp_damaged):
		oc.pvp_damaged.disconnect(_x1_on_pvp_damaged)
	if oc.pvp_match_won.is_connected(_x1_on_pvp_won):
		oc.pvp_match_won.disconnect(_x1_on_pvp_won)


func _x1_on_remote_state(pid: String, state: Dictionary) -> void:
	if _x1_remote_mgr != null:
		_x1_remote_mgr.call("update_remote_state", pid, state)


func _x1_on_remote_left(pid: String) -> void:
	if _x1_remote_mgr != null:
		_x1_remote_mgr.call("remove_remote_player", pid)


func _x1_on_pvp_damaged(_attacker_id: String, damage: float, attacker_pos: Vector3, new_hp: float, new_shield: float) -> void:
	if _x1_player != null and _x1_player.has_method("apply_authoritative_pvp_damage"):
		_x1_player.call("apply_authoritative_pvp_damage", new_hp, new_shield, attacker_pos, int(round(damage)))


func _x1_on_pvp_won(winner_name: String) -> void:
	_x1_show_end("🏆 VITÓRIA DE %s!" % winner_name.to_upper(), Color("#4ADE80"))


func _x1_return_to_lobby() -> void:
	_x1_disconnect_mp()
	if GameState != null:
		GameState.is_spectator = false
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null and oc.has_method("clear_active_match"):
		oc.call("clear_active_match")
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if SceneTransition != null:
		SceneTransition.change_scene("res://scenes/lobby/lobby.tscn", "VOLTANDO AO LOBBY...")
	else:
		get_tree().change_scene_to_file("res://scenes/lobby/lobby.tscn")
