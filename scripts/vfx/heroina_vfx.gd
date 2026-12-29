class_name HeroinaVFX
extends Node3D
## Efeitos Visuais (VFX) da Heroína Tática — Neo Royale (Godot 4.8)
## 100% compatível com GL Compatibility / Mobile (CPUParticles3D + StandardMaterial3D leve).
##
## Recursos:
## 1. Pulso suave nas linhas ciano emissivas do traje (Mat_Heroina_Suit / Mat_Heroina_TechCyan)
##    e no painel holográfico do antebraço esquerdo (Mat_Heroina_HoloPanel),
##    intensificando dinamicamente em boost / dash / heal.
## 2. Rastro energético ciano/roxo no Dash / JetpackDash (CPUParticles3D + aura leve).
## 3. Efeito visual de Cura (Heal): anel holográfico expansivo + partículas ciano/roxo/esmeralda
##    subindo ao redor da personagem + pulso luminoso suave.

@export_group("Referência da Personagem")
## Nó raiz do modelo heroina.glb (se vazio, busca no pai).
@export var character_root_path: NodePath = NodePath("..")

@export_group("Pulso Emissivo (Traje & Bracelete)")
@export var cyan_color: Color = Color(0.22, 0.74, 0.97, 1.0)       ## #38BDF8
@export var purple_color: Color = Color(0.545, 0.36, 0.965, 1.0)   ## #8B5CF6
@export var heal_color: Color = Color(0.24, 0.96, 0.78, 1.0)       ## Ciano-esmeralda de cura
@export var idle_pulse_speed: float = 2.6
@export var base_suit_emission: float = 1.35
@export var base_holo_emission: float = 2.20
@export var boost_emission_mult: float = 2.15
@export var dash_emission_mult: float = 2.85
@export var heal_emission_mult: float = 2.55

@export_group("Dash Trail (Ciano / Roxo)")
@export var dash_particle_amount: int = 28
@export var dash_burst_duration: float = 0.45
@export var enable_lights: bool = true

@export_group("Aura de Cura (Heal)")
@export var heal_duration: float = 1.15
@export var heal_radius: float = 1.15
@export var heal_particle_amount: int = 26

var _suit_mats: Array[StandardMaterial3D] = []
var _holo_mats: Array[StandardMaterial3D] = []
var _time: float = 0.0

var _is_boosting: bool = false
var _dash_timer: float = 0.0
var _heal_timer: float = 0.0
var _intensity_smooth: float = 1.0

var _dash_cyan_particles: CPUParticles3D
var _dash_purple_particles: CPUParticles3D
var _dash_light: OmniLight3D

var _heal_ring: MeshInstance3D
var _heal_ring_mat: StandardMaterial3D
var _heal_particles: CPUParticles3D
var _heal_light: OmniLight3D

var _holo_sparks: CPUParticles3D


var _soft_particle_tex: GradientTexture2D

func _get_soft_tex() -> GradientTexture2D:
	if _soft_particle_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.0)])
		_soft_particle_tex = GradientTexture2D.new()
		_soft_particle_tex.gradient = g
		_soft_particle_tex.fill = GradientTexture2D.FILL_RADIAL
		_soft_particle_tex.fill_from = Vector2(0.5, 0.5)
		_soft_particle_tex.fill_to = Vector2(1.0, 0.5)
		_soft_particle_tex.width = 64
		_soft_particle_tex.height = 64
	return _soft_particle_tex


func _ready() -> void:
	_collect_emissive_materials()
	_build_holo_sparks()
	_build_dash_vfx()
	_build_heal_vfx()
	set_dash_active(false)


## Re-escaneia materiais emissivos da heroina.glb (útil se instanciada dinamicamente).
func bind_character(root: Node) -> void:
	_suit_mats.clear()
	_holo_mats.clear()
	if root != null:
		_scan_node_materials(root)


func _collect_emissive_materials() -> void:
	var target: Node = get_node_or_null(character_root_path)
	if target == null:
		target = get_parent()
	if target != null:
		_scan_node_materials(target)


func _scan_node_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var mesh := mi.mesh
		if mesh != null:
			for surf_idx in range(mesh.get_surface_count()):
				var mat := mi.get_active_material(surf_idx)
				if mat is StandardMaterial3D:
					var sm := mat as StandardMaterial3D
					var mname := sm.resource_name.to_lower()
					if mname.contains("holo") or mname.contains("bracer"):
						var dup := sm.duplicate() as StandardMaterial3D
						dup.emission_enabled = true
						mi.set_surface_override_material(surf_idx, dup)
						_holo_mats.append(dup)
					elif mname.contains("techcyan") or mname.contains("suit") or sm.emission_enabled:
						var dup := sm.duplicate() as StandardMaterial3D
						dup.emission_enabled = true
						mi.set_surface_override_material(surf_idx, dup)
						_suit_mats.append(dup)
	for child in node.get_children():
		_scan_node_materials(child)


func _build_holo_sparks() -> void:
	# Partículas sutis ao redor do bracelete holográfico esquerdo
	_holo_sparks = CPUParticles3D.new()
	_holo_sparks.name = "HoloWristSparks"
	_holo_sparks.position = Vector3(0.36, 1.00, 0.02)
	_holo_sparks.amount = 10
	_holo_sparks.lifetime = 0.75
	_holo_sparks.emitting = true
	_holo_sparks.local_coords = true
	_holo_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_holo_sparks.emission_sphere_radius = 0.065
	_holo_sparks.direction = Vector3(0.3, 1.0, 0.0)
	_holo_sparks.spread = 45.0
	_holo_sparks.gravity = Vector3(0.0, 0.15, 0.0)
	_holo_sparks.initial_velocity_min = 0.08
	_holo_sparks.initial_velocity_max = 0.22
	_holo_sparks.scale_amount_min = 0.025
	_holo_sparks.scale_amount_max = 0.055

	var quad := SphereMesh.new()
	quad.radius = 0.32
	quad.height = 0.64
	quad.radial_segments = 8
	quad.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.albedo_texture = _get_soft_tex()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.45, 0.90, 1.0, 0.85)
	quad.material = mat
	_holo_sparks.mesh = quad
	add_child(_holo_sparks)


func _build_dash_vfx() -> void:
	# Rastro energético CIANO (#38BDF8)
	_dash_cyan_particles = _make_trail_particles("DashTrailCyan", cyan_color, dash_particle_amount, 0.34, 0.085)
	_dash_cyan_particles.position = Vector3(0.0, 1.05, -0.08)
	add_child(_dash_cyan_particles)

	# Rastro energético ROXO (#8B5CF6)
	_dash_purple_particles = _make_trail_particles("DashTrailPurple", purple_color, int(dash_particle_amount * 0.75), 0.42, 0.105)
	_dash_purple_particles.position = Vector3(0.0, 0.98, -0.14)
	add_child(_dash_purple_particles)

	if enable_lights:
		_dash_light = OmniLight3D.new()
		_dash_light.name = "DashGlowLight"
		_dash_light.position = Vector3(0.0, 1.05, -0.20)
		_dash_light.light_color = cyan_color
		_dash_light.light_energy = 0.0
		_dash_light.omni_range = 3.2
		_dash_light.visible = false
		add_child(_dash_light)


func _make_trail_particles(pname: String, col: Color, amt: int, life: float, scale_sz: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = pname
	p.amount = amt
	p.lifetime = life
	p.emitting = false
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.24, 0.45, 0.10)
	p.direction = Vector3(0.0, 0.08, -1.0)
	p.spread = 22.0
	p.gravity = Vector3(0.0, 0.2, 0.0)
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 3.4
	p.scale_amount_min = scale_sz * 0.45
	p.scale_amount_max = scale_sz * 1.15

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	grad.colors = PackedColorArray([
		Color(col.r, col.g, col.b, 0.95),
		Color(col.r, col.g, col.b, 0.55),
		Color(col.r, col.g, col.b, 0.0),
	])
	p.color_ramp = grad

	var quad := SphereMesh.new()
	quad.radius = 0.32
	quad.height = 0.64
	quad.radial_segments = 8
	quad.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.albedo_texture = _get_soft_tex()
	mat.vertex_color_use_as_albedo = true
	quad.material = mat
	p.mesh = quad
	return p


func _build_heal_vfx() -> void:
	# Anel holográfico expansivo ao redor da Heroína durante Heal
	_heal_ring = MeshInstance3D.new()
	_heal_ring.name = "HealRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.955
	torus.outer_radius = 1.00
	torus.rings = 24
	torus.ring_segments = 10
	_heal_ring.mesh = torus
	_heal_ring_mat = StandardMaterial3D.new()
	_heal_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_heal_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_heal_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_heal_ring_mat.albedo_color = Color(heal_color.r, heal_color.g, heal_color.b, 0.0)
	_heal_ring.material_override = _heal_ring_mat
	_heal_ring.position = Vector3(0.0, 0.12, 0.0)
	_heal_ring.visible = false
	add_child(_heal_ring)

	# Partículas ascendentes de cura (ciano + esmeralda)
	_heal_particles = CPUParticles3D.new()
	_heal_particles.name = "HealAuraParticles"
	_heal_particles.position = Vector3(0.0, 0.18, 0.0)
	_heal_particles.amount = heal_particle_amount
	_heal_particles.lifetime = 0.95
	_heal_particles.emitting = false
	_heal_particles.local_coords = true
	_heal_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_heal_particles.emission_ring_radius = 0.58
	_heal_particles.emission_ring_inner_radius = 0.34
	_heal_particles.emission_ring_height = 0.25
	_heal_particles.emission_ring_axis = Vector3.UP
	_heal_particles.direction = Vector3.UP
	_heal_particles.spread = 12.0
	_heal_particles.gravity = Vector3(0.0, 0.45, 0.0)
	_heal_particles.initial_velocity_min = 0.9
	_heal_particles.initial_velocity_max = 1.8
	_heal_particles.scale_amount_min = 0.035
	_heal_particles.scale_amount_max = 0.085

	var hgrad := Gradient.new()
	hgrad.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	hgrad.colors = PackedColorArray([
		Color(cyan_color.r, cyan_color.g, cyan_color.b, 0.95),
		Color(heal_color.r, heal_color.g, heal_color.b, 0.80),
		Color(purple_color.r, purple_color.g, purple_color.b, 0.0),
	])
	_heal_particles.color_ramp = hgrad

	var quad := SphereMesh.new()
	quad.radius = 0.32
	quad.height = 0.64
	quad.radial_segments = 8
	quad.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.albedo_texture = _get_soft_tex()
	mat.vertex_color_use_as_albedo = true
	quad.material = mat
	_heal_particles.mesh = quad
	add_child(_heal_particles)

	if enable_lights:
		_heal_light = OmniLight3D.new()
		_heal_light.name = "HealGlowLight"
		_heal_light.position = Vector3(0.0, 0.95, 0.0)
		_heal_light.light_color = heal_color
		_heal_light.light_energy = 0.0
		_heal_light.omni_range = 3.4
		_heal_light.visible = false
		add_child(_heal_light)


# ── API pública para o controlador da Heroína ─────────────────────────────

func set_boost_active(active: bool) -> void:
	_is_boosting = active
	if _dash_cyan_particles:
		_dash_cyan_particles.emitting = active or (_dash_timer > 0.0)
	if _dash_purple_particles:
		_dash_purple_particles.emitting = active or (_dash_timer > 0.0)


func set_dash_active(active: bool) -> void:
	if active:
		_dash_timer = maxf(_dash_timer, dash_burst_duration)
	else:
		_dash_timer = 0.0
	if _dash_cyan_particles:
		_dash_cyan_particles.emitting = active or _is_boosting
	if _dash_purple_particles:
		_dash_purple_particles.emitting = active or _is_boosting


func trigger_dash(duration: float = -1.0) -> void:
	_dash_timer = duration if duration > 0.0 else dash_burst_duration
	if _dash_cyan_particles:
		_dash_cyan_particles.emitting = true
	if _dash_purple_particles:
		_dash_purple_particles.emitting = true


func trigger_heal(duration: float = -1.0) -> void:
	_heal_timer = duration if duration > 0.0 else heal_duration
	if _heal_particles:
		_heal_particles.emitting = true
	if _heal_ring:
		_heal_ring.visible = true


func _process(delta: float) -> void:
	_time += delta

	# Timers de dash e heal
	if _dash_timer > 0.0:
		_dash_timer = maxf(0.0, _dash_timer - delta)
		if _dash_timer <= 0.0 and not _is_boosting:
			if _dash_cyan_particles:
				_dash_cyan_particles.emitting = false
			if _dash_purple_particles:
				_dash_purple_particles.emitting = false

	if _heal_timer > 0.0:
		_heal_timer = maxf(0.0, _heal_timer - delta)
		var t := 1.0 - (_heal_timer / maxf(heal_duration, 0.001))
		if _heal_ring:
			var sc := lerpf(0.45, heal_radius, t)
			_heal_ring.scale = Vector3(sc, 0.30, sc)
			_heal_ring.position.y = lerpf(0.10, 1.45, t)
			var alpha := sin(t * PI) * 0.82
			_heal_ring_mat.albedo_color = Color(heal_color.r, heal_color.g, heal_color.b, alpha)
		if _heal_light:
			_heal_light.visible = true
			_heal_light.light_energy = sin(t * PI) * 1.05
		if _heal_timer <= 0.0:
			if _heal_particles:
				_heal_particles.emitting = false
			if _heal_ring:
				_heal_ring.visible = false
			if _heal_light:
				_heal_light.visible = false
				_heal_light.light_energy = 0.0

	# Intensidade alvo do pulso nas linhas ciano emissivas e painel holográfico
	var target_mult := 1.0
	var pulse_freq := idle_pulse_speed
	if _dash_timer > 0.0:
		target_mult = dash_emission_mult
		pulse_freq = idle_pulse_speed * 2.8
	elif _heal_timer > 0.0:
		target_mult = heal_emission_mult
		pulse_freq = idle_pulse_speed * 2.2
	elif _is_boosting:
		target_mult = boost_emission_mult
		pulse_freq = idle_pulse_speed * 2.0

	_intensity_smooth = move_toward(_intensity_smooth, target_mult, delta * 5.5)
	var wave := 0.85 + 0.15 * sin(_time * pulse_freq)
	var suit_energy := base_suit_emission * _intensity_smooth * wave
	var holo_energy := base_holo_emission * _intensity_smooth * (0.82 + 0.18 * sin(_time * (pulse_freq * 1.35) + 0.8))

	for sm in _suit_mats:
		sm.emission_energy_multiplier = suit_energy
	for hm in _holo_mats:
		hm.emission_energy_multiplier = holo_energy

	if _dash_light:
		var dash_lvl := 1.0 if (_dash_timer > 0.0 or _is_boosting) else 0.0
		_dash_light.visible = dash_lvl > 0.01
		_dash_light.light_energy = 0.95 * dash_lvl * wave
