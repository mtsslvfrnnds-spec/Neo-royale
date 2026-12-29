class_name PoiCohesionUpgrader
extends Node

## Passe de coesão de direção de arte da Ilha Verde com a nova Heroína / Armas v2 / Baú v2 /
## Jetpack Universal / Drop Ship v2 (Battle Royale sci-fi estilizado, pegada Fortnite / Farlight 84).
## - Reharmoniza materiais de estruturas/props dos POIs via surface override com texturas PBR
##   compartilhadas em cache (uv1_triplanar, albedo + normal + roughness) em assets/textures/buildings/.
## - Vegetação (árvores, troncos, copas, flores, palmeiras), terreno e água não são tocados.
## - Adiciona balizas táticas leves (poste grafite + faixa laranja + topo ciano emissivo) nos POIs principais.
## - Idempotente e 100% compatível com gl_compatibility / Mobile.

const META_DONE := &"poi_cohesion_done"
const BEACON_ROOT_NAME := "PoiCohesionBeacons"
const TEX_DIR := "res://assets/textures/buildings/"

const ICE_WHITE := Color("#EDF2F7")
const ICE_WHITE_WARM := Color("#E6ECF2")
const SLATE := Color("#475569")
const GRAPHITE := Color("#2B3442")
const GRAPHITE_DEEP := Color("#1E293B")
const TACTICAL_ORANGE := Color("#FB923C")
const TACTICAL_ORANGE_DEEP := Color("#EA7A22")
const BEACON_CYAN := Color("#38BDF8")

## prefixo do nome do material -> [cor alvo, força da mistura, rugosidade (-1 mantém), metálico (-1 mantém), família PBR, escala UV]
const RULES := {
	# Galpão Velho
	"Mat_Galpao_Wall": [ICE_WHITE, 0.85, 0.80, 0.0, "plaster_wall", 0.28],
	"Mat_Galpao_Conc": [SLATE, 0.55, 0.85, 0.0, "sidewalk_tiles", 0.36],
	"Mat_Galpao_RoofRed": [TACTICAL_ORANGE, 0.72, 0.55, 0.15, "roof_tiles", 0.35],
	"Mat_Galpao_Steel": [GRAPHITE, 0.70, 0.50, 0.45, "metal_painted", 0.34],
	# Torre Caída
	"Mat_Torre_Concrete": [Color("#DCE3EA"), 0.70, 0.82, 0.0, "plaster_wall", 0.26],
	"Mat_Torre_Red": [TACTICAL_ORANGE, 0.85, 0.50, 0.20, "metal_painted", 0.32],
	"Mat_Torre_White": [ICE_WHITE, 0.90, 0.55, 0.10, "plaster_wall", 0.28],
	"Mat_Torre_Steel": [GRAPHITE, 0.75, 0.48, 0.50, "metal_painted", 0.35],
	# Avião Caído
	"Mat_Plane_White": [ICE_WHITE, 0.85, 0.55, 0.10, "metal_painted", 0.35],
	"Mat_Plane_Floor": [SLATE, 0.60, 0.70, 0.10, "sidewalk_tiles", 0.42],
	"Mat_Plane_Dark": [GRAPHITE_DEEP, 0.70, 0.55, 0.30, "metal_painted", 0.35],
	"Mat_Plane_Stripe": [BEACON_CYAN, 0.80, 0.45, 0.15, "metal_painted", 0.35],
	"Mat_Plane_Metal": [Color("#94A3B8"), 0.65, 0.45, 0.55, "metal_painted", 0.35],
	# Porto Velho
	"Mat_Quay_Stone": [Color("#C9D2DB"), 0.60, 0.85, 0.0, "stone_masonry", 0.30],
	# Pontes e ruínas
	"Mat_Bridge_Stone": [Color("#D5DCE3"), 0.60, 0.85, 0.0, "stone_masonry", 0.30],
	"Mat_Ruins_Column": [Color("#D8D5CC"), 0.45, 0.85, 0.0, "stone_masonry", 0.32],
	# Contêineres do porto
	"Container": [Color("#3F6478"), 0.70, 0.60, 0.25, "metal_painted", 0.32],
}

## Prefixos de nós de vegetação/terreno que nunca recebem override.
const SKIP_NODE_PREFIXES := ["terrain", "water", "tree", "fluffy", "tiered", "flowers", "praia_palm"]

const BEACONS := [
	["Galpao", -80.0, -392.0],
	["Torre", 462.0, -290.0],
	["Aviao", -160.0, 470.0],
	["Porto", -486.0, -226.0],
	["Ruins", 300.0, -96.0],
	["Mina", 186.0, -414.0],
]

var upgraded_surfaces: int = 0
var beacon_count: int = 0
var _cache: Dictionary = {}
var _tex_cache: Dictionary = {}


func apply(map_root: Node, height_cb: Callable = Callable()) -> void:
	if map_root == null or not is_instance_valid(map_root):
		return
	if map_root.has_meta(META_DONE):
		return
	map_root.set_meta(META_DONE, true)
	_upgrade_recursive(map_root)
	_spawn_beacons.call_deferred(map_root, height_cb)
	print("[PoiCohesion] surfaces=", upgraded_surfaces, " beacons=", beacon_count)


func _load_tex(filename: String) -> Texture2D:
	if _tex_cache.has(filename):
		return _tex_cache[filename] as Texture2D
	var full := TEX_DIR + filename
	var t: Texture2D = load(full) as Texture2D if ResourceLoader.exists(full) else null
	_tex_cache[filename] = t
	return t


func _upgrade_recursive(node: Node) -> void:
	var lname := String(node.name).to_lower()
	for p in SKIP_NODE_PREFIXES:
		if lname.begins_with(p):
			return
	if node is MeshInstance3D:
		_upgrade_mesh(node as MeshInstance3D)
	for ch in node.get_children():
		_upgrade_recursive(ch)


func _upgrade_mesh(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		var mat := mi.get_active_material(s)
		if mat == null or not (mat is BaseMaterial3D):
			continue
		var key := _rule_key(mat.resource_name)
		if key == "":
			continue
		if not _cache.has(mat.resource_name):
			_cache[mat.resource_name] = _make_variant(mat as BaseMaterial3D, RULES[key])
		mi.set_surface_override_material(s, _cache[mat.resource_name])
		upgraded_surfaces += 1


func _rule_key(mat_name: String) -> String:
	if RULES.has(mat_name):
		return mat_name
	if mat_name.begins_with("Container"):
		return "Container"
	return ""


func _make_variant(src: BaseMaterial3D, rule: Array) -> BaseMaterial3D:
	var dup := src.duplicate() as BaseMaterial3D
	var target: Color = rule[0]
	var strength: float = rule[1]
	var a := src.albedo_color
	var mixed := a.lerp(target, strength)
	mixed.a = a.a
	dup.albedo_color = mixed
	if float(rule[2]) >= 0.0:
		dup.roughness = float(rule[2])
	if float(rule[3]) >= 0.0:
		dup.metallic = float(rule[3])

	if dup is StandardMaterial3D and rule.size() >= 6:
		var sm := dup as StandardMaterial3D
		var fam := String(rule[4])
		var uv_s := float(rule[5])
		var tex_a := _load_tex(fam + "_albedo.png")
		var tex_n := _load_tex(fam + "_normal.png")
		var tex_r := _load_tex(fam + "_roughness.png")
		if tex_a != null:
			sm.albedo_texture = tex_a
			sm.uv1_triplanar = true
			sm.uv1_scale = Vector3(uv_s, uv_s, uv_s)
			sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if tex_n != null:
			sm.normal_enabled = true
			sm.normal_texture = tex_n
			sm.normal_scale = 0.85
		if tex_r != null:
			sm.roughness_texture = tex_r

	dup.resource_name = src.resource_name + "_CohesionPBR"
	return dup


func _spawn_beacons(map_root: Node, height_cb: Callable) -> void:
	if not is_instance_valid(map_root) or not map_root.is_inside_tree():
		return
	var parent := map_root.get_parent()
	if parent == null:
		parent = map_root
	if parent.get_node_or_null(BEACON_ROOT_NAME) != null:
		return
	var root := Node3D.new()
	root.name = BEACON_ROOT_NAME
	parent.add_child(root)

	var post_mat := StandardMaterial3D.new()
	post_mat.resource_name = "Mat_Beacon_Graphite"
	post_mat.albedo_color = GRAPHITE
	post_mat.roughness = 0.55
	post_mat.metallic = 0.35
	var band_mat := StandardMaterial3D.new()
	band_mat.resource_name = "Mat_Beacon_Orange"
	band_mat.albedo_color = TACTICAL_ORANGE
	band_mat.roughness = 0.5
	var base_mat := StandardMaterial3D.new()
	base_mat.resource_name = "Mat_Beacon_Base"
	base_mat.albedo_color = ICE_WHITE
	base_mat.roughness = 0.7
	var tip_mat := StandardMaterial3D.new()
	tip_mat.resource_name = "Mat_Beacon_Cyan"
	tip_mat.albedo_color = BEACON_CYAN
	tip_mat.emission_enabled = true
	tip_mat.emission = BEACON_CYAN
	tip_mat.emission_energy_multiplier = 1.6
	tip_mat.roughness = 0.35

	for b in BEACONS:
		var x: float = b[1]
		var z: float = b[2]
		var y := _ground_height(root, x, z, height_cb)
		var beacon := _build_beacon(String(b[0]), post_mat, band_mat, base_mat, tip_mat)
		root.add_child(beacon)
		beacon.global_position = Vector3(x, y, z)
		beacon_count += 1


func _ground_height(ctx: Node3D, x: float, z: float, height_cb: Callable) -> float:
	var world := ctx.get_world_3d()
	if world != null and world.direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, 220.0, z), Vector3(x, -40.0, z))
		q.collision_mask = 1
		var hit := world.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var hy := float((hit["position"] as Vector3).y)
			if hy > -15.0:
				return hy
	if height_cb.is_valid():
		return float(height_cb.call(x, z))
	return 0.0


func _build_beacon(id: String, post_mat: Material, band_mat: Material, base_mat: Material, tip_mat: Material) -> Node3D:
	var n := Node3D.new()
	n.name = "Beacon_" + id

	var base := MeshInstance3D.new()
	base.name = "Base"
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.42
	base_mesh.bottom_radius = 0.50
	base_mesh.height = 0.22
	base_mesh.radial_segments = 10
	base_mesh.rings = 1
	base.mesh = base_mesh
	base.material_override = base_mat
	base.position = Vector3(0.0, 0.11, 0.0)
	n.add_child(base)

	var post := MeshInstance3D.new()
	post.name = "Post"
	var post_mesh := CylinderMesh.new()
	post_mesh.top_radius = 0.11
	post_mesh.bottom_radius = 0.14
	post_mesh.height = 3.0
	post_mesh.radial_segments = 8
	post_mesh.rings = 1
	post.mesh = post_mesh
	post.material_override = post_mat
	post.position = Vector3(0.0, 1.7, 0.0)
	n.add_child(post)

	var band := MeshInstance3D.new()
	band.name = "OrangeBand"
	var band_mesh := CylinderMesh.new()
	band_mesh.top_radius = 0.16
	band_mesh.bottom_radius = 0.16
	band_mesh.height = 0.34
	band_mesh.radial_segments = 8
	band_mesh.rings = 1
	band.mesh = band_mesh
	band.material_override = band_mat
	band.position = Vector3(0.0, 2.25, 0.0)
	n.add_child(band)

	var tip := MeshInstance3D.new()
	tip.name = "CyanTip"
	var tip_mesh := SphereMesh.new()
	tip_mesh.radius = 0.20
	tip_mesh.height = 0.40
	tip_mesh.radial_segments = 10
	tip_mesh.rings = 5
	tip.mesh = tip_mesh
	tip.material_override = tip_mat
	tip.position = Vector3(0.0, 3.32, 0.0)
	tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(tip)
	return n
