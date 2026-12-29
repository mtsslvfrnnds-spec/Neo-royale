class_name JetpackVFX
extends Node3D
## VFX estilizados da Jade:
## - Jetpack Duplo EMS: dois emissores (esquerdo/direito) com trilha ciano-branca + brilho suave.
## - Cura (+20 HP): anel expansivo + partículas/cruzes verde-esmeralda/ciano subindo ao redor.
## Usa CPUParticles3D (funciona em GL Compatibility, Mobile, Forward+ e headless).
## Integrável ao jade_player.tscn como filho de VisualRoot.

@export_group("Jetpack Duplo EMS")
@export var thruster_offset: Vector3 = Vector3(0.17, 0.78, -0.26) ## x = separação lateral de cada propulsor
@export var jetpack_amount: int = 26
@export var jetpack_color: Color = Color(0.30, 0.90, 1.0, 0.95)
@export var jetpack_core_color: Color = Color(0.92, 1.0, 1.0, 1.0)
@export var glow_energy: float = 2.2
@export var glow_range: float = 3.2
@export var enable_glow: bool = true

@export_group("Cura da Jade")
@export var heal_duration: float = 0.9
@export var heal_radius: float = 1.25
@export var heal_color: Color = Color(0.30, 0.98, 0.74, 0.85)
@export var heal_accent_color: Color = Color(0.45, 0.95, 1.0, 0.9)
@export var heal_particle_amount: int = 22

var _left: CPUParticles3D
var _right: CPUParticles3D
var _burst_left: CPUParticles3D
var _burst_right: CPUParticles3D
var _glow: OmniLight3D
var _active: bool = false
var _glow_level: float = 0.0

var _heal_ring: MeshInstance3D
var _heal_ring_mat: StandardMaterial3D
var _heal_particles: CPUParticles3D
var _heal_crosses: CPUParticles3D
var _heal_light: OmniLight3D
var _heal_timer: float = 0.0


func _ready() -> void:
	_build_jetpack()
	_build_heal()
	set_jetpack_active(false)


func _process(delta: float) -> void:
	var target := 1.0 if _active else 0.0
	_glow_level = move_toward(_glow_level, target, delta * 6.0)
	if _glow:
		_glow.light_energy = glow_energy * _glow_level * (0.9 + 0.1 * sin(Time.get_ticks_msec() * 0.03))
		_glow.visible = _glow_level > 0.01

	if _heal_timer > 0.0:
		_heal_timer = maxf(0.0, _heal_timer - delta)
		var t := 1.0 - _heal_timer / maxf(heal_duration, 0.001)
		var ease_out := 1.0 - pow(1.0 - t, 3.0)
		var s := lerpf(0.35, 1.0, ease_out) * heal_radius / 0.65
		_heal_ring.scale = Vector3(s, 1.0, s)
		_heal_ring.position.y = lerpf(0.08, 0.55, ease_out)
		_heal_ring.rotation.y += delta * 2.5
		_heal_ring_mat.albedo_color.a = heal_color.a * (1.0 - smoothstep(0.45, 1.0, t))
		if _heal_light:
			_heal_light.light_energy = 2.4 * (1.0 - t)
		if _heal_timer <= 0.0:
			_heal_ring.visible = false
			if _heal_light:
				_heal_light.visible = false


## Liga/desliga a chama contínua dos dois propulsores.
func set_jetpack_active(active: bool) -> void:
	_active = active
	if _left:
		_left.emitting = active
	if _right:
		_right.emitting = active
	if active:
		_glow_level = maxf(_glow_level, 0.6)


func is_jetpack_active() -> bool:
	return _active


## Rajada curta ao disparar o dash do Jetpack Duplo EMS.
func trigger_dash_burst() -> void:
	set_jetpack_active(true)
	if _burst_left:
		_burst_left.restart()
		_burst_left.emitting = true
	if _burst_right:
		_burst_right.restart()
		_burst_right.emitting = true
	_glow_level = 1.0


## Pulso visual da Cura (+20 HP).
func trigger_heal_pulse() -> void:
	_heal_timer = heal_duration
	if _heal_ring:
		_heal_ring.visible = true
		_heal_ring.scale = Vector3.ONE * 0.35
	if _heal_particles:
		_heal_particles.restart()
		_heal_particles.emitting = true
	if _heal_crosses:
		_heal_crosses.restart()
		_heal_crosses.emitting = true
	if _heal_light:
		_heal_light.visible = true
		_heal_light.light_energy = 2.4


# ---------------------------------------------------------------- construção

func _build_jetpack() -> void:
	_left = _make_thruster("ThrusterLeft", -thruster_offset.x, false)
	_right = _make_thruster("ThrusterRight", thruster_offset.x, false)
	_burst_left = _make_thruster("BurstLeft", -thruster_offset.x, true)
	_burst_right = _make_thruster("BurstRight", thruster_offset.x, true)
	if enable_glow:
		_glow = OmniLight3D.new()
		_glow.name = "JetpackGlow"
		_glow.position = Vector3(0.0, thruster_offset.y - 0.2, thruster_offset.z)
		_glow.light_color = jetpack_color
		_glow.light_energy = 0.0
		_glow.omni_range = glow_range
		_glow.shadow_enabled = false
		_glow.visible = false
		add_child(_glow)


func _make_thruster(node_name: String, x: float, burst: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = node_name
	p.position = Vector3(x, thruster_offset.y, thruster_offset.z)
	p.emitting = false
	p.amount = maxi(jetpack_amount if not burst else jetpack_amount / 2, 1)
	p.lifetime = 0.32 if not burst else 0.4
	p.one_shot = burst
	p.explosiveness = 0.0 if not burst else 0.9
	p.local_coords = false
	p.direction = Vector3(signf(x) * 0.12, -1.0, 0.3)
	p.spread = 9.0 if not burst else 28.0
	p.gravity = Vector3(0.0, -1.5, 0.0)
	p.initial_velocity_min = 4.0 if not burst else 5.5
	p.initial_velocity_max = 6.5 if not burst else 8.5
	p.scale_amount_min = 0.10
	p.scale_amount_max = 0.22 if not burst else 0.34
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.05))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, jetpack_core_color)
	grad.set_color(1, Color(jetpack_color.r, jetpack_color.g, jetpack_color.b, 0.0))
	grad.add_point(0.35, jetpack_color)
	p.color_ramp = grad
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 4
	mesh.material = _glow_material(false)
	p.mesh = mesh
	add_child(p)
	return p


func _build_heal() -> void:
	_heal_ring = MeshInstance3D.new()
	_heal_ring.name = "HealRing"
	_heal_ring.position = Vector3(0.0, 0.08, 0.0)
	_heal_ring.visible = false
	var torus := TorusMesh.new()
	torus.inner_radius = 0.52
	torus.outer_radius = 0.66
	torus.rings = 32
	torus.ring_segments = 8
	_heal_ring_mat = StandardMaterial3D.new()
	_heal_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_heal_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_heal_ring_mat.albedo_color = heal_color
	_heal_ring_mat.emission_enabled = true
	_heal_ring_mat.emission = Color(heal_color.r, heal_color.g, heal_color.b)
	_heal_ring_mat.emission_energy_multiplier = 2.2
	_heal_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	torus.material = _heal_ring_mat
	_heal_ring.mesh = torus
	add_child(_heal_ring)

	# Partículas luminosas subindo em espiral ao redor da personagem
	_heal_particles = CPUParticles3D.new()
	_heal_particles.name = "HealMotes"
	_heal_particles.emitting = false
	_heal_particles.one_shot = true
	_heal_particles.explosiveness = 0.35
	_heal_particles.amount = maxi(heal_particle_amount, 1)
	_heal_particles.lifetime = heal_duration
	_heal_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_heal_particles.emission_ring_axis = Vector3.UP
	_heal_particles.emission_ring_height = 0.2
	_heal_particles.emission_ring_radius = 0.75
	_heal_particles.emission_ring_inner_radius = 0.55
	_heal_particles.direction = Vector3.UP
	_heal_particles.spread = 8.0
	_heal_particles.gravity = Vector3(0.0, 0.6, 0.0)
	_heal_particles.initial_velocity_min = 1.2
	_heal_particles.initial_velocity_max = 2.2
	_heal_particles.orbit_velocity_min = 0.25
	_heal_particles.orbit_velocity_max = 0.45
	_heal_particles.scale_amount_min = 0.08
	_heal_particles.scale_amount_max = 0.16
	var pg := Gradient.new()
	pg.set_color(0, Color(heal_accent_color.r, heal_accent_color.g, heal_accent_color.b, 0.0))
	pg.set_color(1, Color(heal_color.r, heal_color.g, heal_color.b, 0.0))
	pg.add_point(0.2, heal_accent_color)
	pg.add_point(0.6, heal_color)
	_heal_particles.color_ramp = pg
	var pm := SphereMesh.new()
	pm.radius = 0.5
	pm.height = 1.0
	pm.radial_segments = 8
	pm.rings = 4
	pm.material = _glow_material(true)
	_heal_particles.mesh = pm
	add_child(_heal_particles)

	# Cruzes de cura (billboards em forma de cruz) subindo
	_heal_crosses = CPUParticles3D.new()
	_heal_crosses.name = "HealCrosses"
	_heal_crosses.emitting = false
	_heal_crosses.one_shot = true
	_heal_crosses.explosiveness = 0.5
	_heal_crosses.amount = 6
	_heal_crosses.lifetime = heal_duration * 1.1
	_heal_crosses.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_heal_crosses.emission_ring_axis = Vector3.UP
	_heal_crosses.emission_ring_height = 0.4
	_heal_crosses.emission_ring_radius = 0.7
	_heal_crosses.emission_ring_inner_radius = 0.45
	_heal_crosses.direction = Vector3.UP
	_heal_crosses.spread = 5.0
	_heal_crosses.gravity = Vector3.ZERO
	_heal_crosses.initial_velocity_min = 1.0
	_heal_crosses.initial_velocity_max = 1.6
	_heal_crosses.scale_amount_min = 0.22
	_heal_crosses.scale_amount_max = 0.32
	var cg := Gradient.new()
	cg.set_color(0, Color(1, 1, 1, 0))
	cg.set_color(1, Color(heal_color.r, heal_color.g, heal_color.b, 0))
	cg.add_point(0.2, Color(0.85, 1.0, 0.95, 1.0))
	cg.add_point(0.7, heal_color)
	_heal_crosses.color_ramp = cg
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	cmat.vertex_color_use_as_albedo = true
	cmat.albedo_texture = _cross_texture()
	cmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = cmat
	_heal_crosses.mesh = quad
	add_child(_heal_crosses)

	if enable_glow:
		_heal_light = OmniLight3D.new()
		_heal_light.name = "HealGlow"
		_heal_light.position = Vector3(0.0, 0.9, 0.0)
		_heal_light.light_color = heal_color
		_heal_light.omni_range = 3.5
		_heal_light.shadow_enabled = false
		_heal_light.visible = false
		add_child(_heal_light)


func _glow_material(additive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	m.emission_enabled = true
	m.emission = Color(1, 1, 1)
	m.emission_energy_multiplier = 1.6
	return m


func _cross_texture() -> ImageTexture:
	var size := 32
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	for y in range(size):
		for x in range(size):
			var in_v := x >= 12 and x < 20 and y >= 4 and y < 28
			var in_h := y >= 12 and y < 20 and x >= 4 and x < 28
			if in_v or in_h:
				img.set_pixel(x, y, Color(1, 1, 1, 1))
	return ImageTexture.create_from_image(img)
