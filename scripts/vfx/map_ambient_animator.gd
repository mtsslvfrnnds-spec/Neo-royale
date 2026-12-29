class_name MapAmbientAnimator
extends Node
## Anima props ambientes do mapa automaticamente por nome (case-insensitive) e/ou grupos:
## - Hélices de moinho (Fazenda): giram suavemente.
## - Barcos (Porto Velho / Praia): balançam na água (bobbing + pitch/roll), com as partes
##   de um mesmo barco agrupadas sob um pivô para não se separarem.
## - Avião Caído: fumaça estilizada subindo + faíscas ocasionais (CPUParticles3D, compatível
##   com GL Compatibility, Mobile e headless).
## Anexe à raiz da cena do mapa (ou defina "scan_root"). Chame refresh_targets() para
## reescanear props adicionados dinamicamente.

const META_HANDLED := &"ambient_handled"
const META_GENERATED := &"ambient_generated"

@export var scan_root: NodePath
@export var auto_refresh_interval: float = 0.0 ## > 0: reescaneia periodicamente (segundos)

@export_group("Moinho (hélices)")
@export var windmill_enabled: bool = true
@export var windmill_speed_deg: float = 28.0
@export var windmill_speed_variation: float = 0.2 ## variação relativa de velocidade por moinho
## Eixo local de rotação das hélices. Vector3.ZERO = detecta automaticamente (eixo mais fino da malha).
@export var windmill_axis: Vector3 = Vector3.ZERO

@export_group("Barcos")
@export var boats_enabled: bool = true
@export var boat_bob_amplitude: float = 0.18
@export var boat_bob_speed: float = 0.9
@export var boat_tilt_degrees: float = 3.0
@export var boat_tilt_speed: float = 0.7

@export_group("Avião Caído (fumaça / faíscas)")
@export var crash_smoke_enabled: bool = true
@export var smoke_amount: int = 18
@export var smoke_rise_speed: float = 1.6
@export var smoke_size: float = 1.8
@export var smoke_color: Color = Color(0.78, 0.80, 0.84, 0.55)
@export var sparks_enabled: bool = true
@export var sparks_amount: int = 10
@export var spark_color: Color = Color(1.0, 0.72, 0.28, 1.0)
@export var crash_cluster_radius: float = 45.0

const WINDMILL_KEYS: Array[String] = ["moinho", "windmill", "helice", "hélice", "blade", "propeller", "rotor"]
const WINDMILL_BLADE_KEYS: Array[String] = ["helice", "hélice", "blade", "propeller", "rotor", "fan"]
const BOAT_KEYS: Array[String] = ["barco", "boat", "canoa", "jangada", "ship", "raft", "pier_boat"]
const CRASH_KEYS: Array[String] = ["aviao", "avião", "airplane", "plane", "wreck", "crash"]

var _windmills: Array[Dictionary] = []
var _boats: Array[Dictionary] = []
var _crash_fx: Array[Node3D] = []
var _time: float = 0.0
var _refresh_timer: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	# Adiado: durante o _ready o pai ainda está montando os filhos e reparent() falharia.
	refresh_targets.call_deferred()


var _mob_accum: float = 0.0


func _process(delta: float) -> void:
	var step_dt := delta
	if OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios"):
		_mob_accum += delta
		if _mob_accum < 0.033:
			return
		step_dt = _mob_accum
		_mob_accum = 0.0
	_time += step_dt
	_animate_windmills(step_dt)
	_animate_boats()
	if auto_refresh_interval > 0.0:
		_refresh_timer += delta
		if _refresh_timer >= auto_refresh_interval:
			_refresh_timer = 0.0
			refresh_targets()


## Reescaneia a cena e registra novos alvos (os já registrados são mantidos).
func refresh_targets() -> void:
	var root := _get_scan_root()
	if root == null:
		return
	var nodes: Array[Node] = []
	_collect(root, nodes)

	var windmill_parts: Array[Node3D] = []
	var boat_parts: Array[Node3D] = []
	var crash_parts: Array[Node3D] = []

	for n in nodes:
		if not (n is Node3D):
			continue
		var n3 := n as Node3D
		if n3.has_meta(META_HANDLED) or n3.has_meta(META_GENERATED) or _is_generated_child(n3):
			continue
		var lname := String(n3.name).to_lower()
		if _is_collision_only(lname) or n3 is CollisionObject3D or n3 is CollisionShape3D:
			continue
		if windmill_enabled and (n3.is_in_group("ambient_windmill") or _matches(lname, WINDMILL_KEYS)):
			windmill_parts.append(n3)
		elif boats_enabled and not lname.contains("dropship") and (n3.is_in_group("ambient_boat") or _matches(lname, BOAT_KEYS)):
			boat_parts.append(n3)
		elif crash_smoke_enabled and (n3.is_in_group("ambient_crash_smoke") or _matches(lname, CRASH_KEYS)):
			crash_parts.append(n3)

	_register_windmills(windmill_parts)
	_register_boats(boat_parts)
	_register_crash_sites(crash_parts)


func get_target_counts() -> Dictionary:
	return {"windmills": _windmills.size(), "boats": _boats.size(), "crash_sites": _crash_fx.size()}


# ---------------------------------------------------------------- varredura

func _get_scan_root() -> Node:
	if not scan_root.is_empty():
		var r := get_node_or_null(scan_root)
		if r != null:
			return r
	var p := get_parent()
	return p if p != null else self


func _collect(n: Node, out: Array[Node]) -> void:
	out.append(n)
	for c in n.get_children():
		_collect(c, out)


func _matches(lname: String, keys: Array[String]) -> bool:
	for k in keys:
		if lname.contains(k):
			return true
	return false


func _is_collision_only(lname: String) -> bool:
	return lname.contains("colonly") or lname.contains("col_only")


func _is_generated_child(n: Node) -> bool:
	var p := n.get_parent()
	while p != null and p != self:
		if p.has_meta(META_GENERATED):
			return true
		p = p.get_parent()
	return false


## Chave da instância: "ship_sail_2_3" -> "ship_sail_2" (partes do mesmo objeto exportado).
func _instance_key(lname: String) -> String:
	var re := RegEx.new()
	re.compile("^(.*_\\d+)_\\d+$")
	var m := re.search(lname)
	if m != null:
		return m.get_string(1)
	return lname


func _phase_for(n: Node3D) -> float:
	var p := n.global_position if n.is_inside_tree() else n.position
	return fposmod(p.x * 0.731 + p.z * 1.137 + p.y * 0.377, TAU)


# ---------------------------------------------------------------- moinhos

func _register_windmills(parts: Array[Node3D]) -> void:
	var groups: Dictionary = {}
	for p in parts:
		var key := _instance_key(String(p.name).to_lower())
		if p.is_in_group("ambient_windmill"):
			key = "group:" + str(p.get_instance_id())
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(p)

	for key in groups:
		var members: Array = groups[key]
		var blades := _pick_blades(members)
		if blades == null:
			continue
		for m in members:
			(m as Node3D).set_meta(META_HANDLED, true)
		var axis := windmill_axis
		if axis.length() < 0.001:
			axis = _thin_axis(blades)
		var speed := deg_to_rad(windmill_speed_deg) * (1.0 + _rng.randf_range(-windmill_speed_variation, windmill_speed_variation))
		if _rng.randf() < 0.5:
			speed = -speed
		_windmills.append({"node": blades, "axis": axis.normalized(), "speed": speed})


func _pick_blades(members: Array) -> Node3D:
	# 1) grupo explícito ou nome indicando hélice
	for m in members:
		var n := m as Node3D
		if n.is_in_group("ambient_windmill") or _matches(String(n.name).to_lower(), WINDMILL_BLADE_KEYS):
			return n
	# 2) filhos com nome de hélice
	for m in members:
		for c in (m as Node3D).find_children("*", "Node3D", true, false):
			if _matches(String(c.name).to_lower(), WINDMILL_BLADE_KEYS):
				return c as Node3D
	# 3) várias partes (torre + hélices): a hélice é a parte mais alta
	if members.size() > 1:
		var best: Node3D = null
		var best_y := -INF
		for m in members:
			var n := m as Node3D
			var y := n.global_position.y if n.is_inside_tree() else n.position.y
			if y > best_y:
				best_y = y
				best = n
		return best
	# 4) parte única: só gira se a malha for centrada no pivô (formato de hélice)
	var only := members[0] as Node3D
	if only is MeshInstance3D:
		var aabb := (only as MeshInstance3D).get_aabb()
		var c := aabb.get_center()
		if absf(c.y) < aabb.size.y * 0.25 and absf(c.x) < aabb.size.x * 0.25:
			return only
		return null
	return only


func _thin_axis(n: Node3D) -> Vector3:
	if n is MeshInstance3D:
		var s := (n as MeshInstance3D).get_aabb().size
		if s.z <= s.x and s.z <= s.y:
			return Vector3.BACK
		if s.x <= s.y and s.x <= s.z:
			return Vector3.RIGHT
		return Vector3.UP
	return Vector3.BACK


func _animate_windmills(delta: float) -> void:
	if not windmill_enabled:
		return
	for w in _windmills:
		var raw: Variant = w.get("node")
		if not is_instance_valid(raw):
			continue
		var n := raw as Node3D
		if n == null:
			continue
		n.rotate_object_local(w["axis"] as Vector3, float(w["speed"]) * delta)


# ---------------------------------------------------------------- barcos

func _register_boats(parts: Array[Node3D]) -> void:
	var groups: Dictionary = {}
	for p in parts:
		var key := _instance_key(String(p.name).to_lower())
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(p)

	for key in groups:
		var members: Array = groups[key]
		var first := members[0] as Node3D
		var parent := first.get_parent()
		if parent == null:
			continue
		var center := Vector3.ZERO
		var count := 0
		for m in members:
			var n := m as Node3D
			if n.get_parent() != parent:
				continue
			center += n.global_position if n.is_inside_tree() else n.position
			count += 1
		if count == 0:
			continue
		center /= float(count)

		var pivot := Node3D.new()
		pivot.name = "AmbientBoatPivot_" + String(key).validate_node_name()
		pivot.set_meta(META_GENERATED, true)
		parent.add_child(pivot)
		if pivot.is_inside_tree() and parent is Node3D:
			pivot.global_position = center
		else:
			pivot.position = center
		for m in members:
			var n := m as Node3D
			if n.get_parent() == parent:
				n.reparent(pivot, true)
				n.set_meta(META_HANDLED, true)

		_boats.append({
			"pivot": pivot,
			"base_pos": pivot.position,
			"base_rot": pivot.rotation,
			"phase": _phase_for(pivot),
			"phase2": _rng.randf() * TAU,
			"speed_mul": _rng.randf_range(0.85, 1.15),
		})


func _animate_boats() -> void:
	if not boats_enabled:
		return
	for b in _boats:
		var raw: Variant = b.get("pivot")
		if not is_instance_valid(raw):
			continue
		var pivot := raw as Node3D
		if pivot == null:
			continue
		var ph := float(b["phase"])
		var ph2 := float(b["phase2"])
		var sm := float(b["speed_mul"])
		var t := _time * sm
		var bob := sin(t * boat_bob_speed * TAU * 0.5 + ph) * 0.75 + sin(t * boat_bob_speed * 1.37 + ph2) * 0.25
		var pitch := sin(t * boat_tilt_speed * TAU * 0.5 + ph + 0.9) * 0.7 + sin(t * boat_tilt_speed * 1.9 + ph2) * 0.3
		var roll := sin(t * boat_tilt_speed * TAU * 0.42 + ph2 + 1.7) * 0.7 + sin(t * boat_tilt_speed * 1.6 + ph) * 0.3
		pivot.position = (b["base_pos"] as Vector3) + Vector3(0.0, bob * boat_bob_amplitude, 0.0)
		var base_rot := b["base_rot"] as Vector3
		pivot.rotation = base_rot + Vector3(deg_to_rad(pitch * boat_tilt_degrees), 0.0, deg_to_rad(roll * boat_tilt_degrees))


# ---------------------------------------------------------------- avião caído

## Centro visual: origem do nó, ou centro da AABB mundial se a malha estiver longe da origem
## (malhas mescladas por POI, ex.: "POI_AviaoCaido-col", ficam com origem em (0,0,0)).
func _visual_center(n: Node3D) -> Vector3:
	var origin := n.global_position if n.is_inside_tree() else n.position
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		var local_center := mi.get_aabb().get_center()
		var world_center := (mi.global_transform * local_center) if mi.is_inside_tree() else (mi.transform * local_center)
		if world_center.distance_to(origin) > 5.0:
			return world_center
	return origin


func _register_crash_sites(parts: Array[Node3D]) -> void:
	if parts.is_empty():
		return
	# Agrupa partes próximas em um único foco de fumaça por destroço.
	var clusters: Array[Dictionary] = []
	for p in parts:
		p.set_meta(META_HANDLED, true)
		var pos := _visual_center(p)
		var placed := false
		for c in clusters:
			if (c["center"] as Vector3).distance_to(pos) <= crash_cluster_radius:
				var cnt := int(c["count"])
				c["center"] = ((c["center"] as Vector3) * float(cnt) + pos) / float(cnt + 1)
				c["count"] = cnt + 1
				var top := float(c["top"])
				c["top"] = maxf(top, pos.y)
				placed = true
				break
		if not placed:
			clusters.append({"center": pos, "count": 1, "top": pos.y, "node": p})

	for c in clusters:
		var anchor := c["node"] as Node3D
		var host := anchor.get_parent()
		if host == null:
			host = anchor
		var fx := _build_crash_fx()
		host.add_child(fx)
		var target := c["center"] as Vector3
		target.y = float(c["top"]) + 0.5
		if fx.is_inside_tree() and host is Node3D:
			fx.global_position = target
		else:
			fx.position = target
		_crash_fx.append(fx)


func _build_crash_fx() -> Node3D:
	var fx := Node3D.new()
	fx.name = "AmbientCrashSmoke"
	fx.set_meta(META_GENERATED, true)

	var smoke := CPUParticles3D.new()
	smoke.name = "Smoke"
	smoke.amount = maxi(smoke_amount, 1)
	smoke.lifetime = 5.5
	smoke.preprocess = 3.0
	smoke.randomness = 0.4
	smoke.local_coords = false
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 1.2
	smoke.direction = Vector3(0.25, 1.0, 0.1)
	smoke.spread = 12.0
	smoke.gravity = Vector3(0.35, 0.4, 0.1)
	smoke.initial_velocity_min = smoke_rise_speed * 0.7
	smoke.initial_velocity_max = smoke_rise_speed * 1.2
	smoke.angular_velocity_min = -25.0
	smoke.angular_velocity_max = 25.0
	smoke.scale_amount_min = smoke_size * 0.6
	smoke.scale_amount_max = smoke_size
	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.35))
	scale_curve.add_point(Vector2(1.0, 1.6))
	smoke.scale_amount_curve = scale_curve
	var grad := Gradient.new()
	grad.set_color(0, Color(smoke_color.r * 0.55, smoke_color.g * 0.52, smoke_color.b * 0.52, 0.0))
	grad.set_color(1, Color(smoke_color.r, smoke_color.g, smoke_color.b, 0.0))
	grad.add_point(0.15, Color(smoke_color.r * 0.6, smoke_color.g * 0.58, smoke_color.b * 0.58, smoke_color.a))
	grad.add_point(0.6, Color(smoke_color.r, smoke_color.g, smoke_color.b, smoke_color.a * 0.6))
	smoke.color_ramp = grad
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.vertex_color_use_as_albedo = true
	smat.albedo_texture = _soft_circle_texture()
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = smat
	smoke.mesh = quad
	fx.add_child(smoke)

	if sparks_enabled:
		var sparks := CPUParticles3D.new()
		sparks.name = "Sparks"
		sparks.amount = maxi(sparks_amount, 1)
		sparks.lifetime = 0.9
		sparks.explosiveness = 0.85
		sparks.randomness = 0.6
		sparks.local_coords = false
		sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		sparks.emission_sphere_radius = 0.6
		sparks.direction = Vector3(0.0, 1.0, 0.0)
		sparks.spread = 55.0
		sparks.gravity = Vector3(0.0, -6.0, 0.0)
		sparks.initial_velocity_min = 2.5
		sparks.initial_velocity_max = 5.0
		sparks.scale_amount_min = 0.08
		sparks.scale_amount_max = 0.16
		var sgrad := Gradient.new()
		sgrad.set_color(0, Color(1.0, 0.95, 0.7, 1.0))
		sgrad.set_color(1, Color(spark_color.r, spark_color.g * 0.4, spark_color.b * 0.2, 0.0))
		sgrad.add_point(0.4, spark_color)
		sparks.color_ramp = sgrad
		var smesh := SphereMesh.new()
		smesh.radius = 0.5
		smesh.height = 1.0
		smesh.radial_segments = 6
		smesh.rings = 3
		var sparkmat := StandardMaterial3D.new()
		sparkmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sparkmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sparkmat.vertex_color_use_as_albedo = true
		sparkmat.emission_enabled = true
		sparkmat.emission = spark_color
		sparkmat.emission_energy_multiplier = 2.5
		smesh.material = sparkmat
		sparks.mesh = smesh
		fx.add_child(sparks)
	return fx


func _soft_circle_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.55, Color(1, 1, 1, 0.55))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	return tex
