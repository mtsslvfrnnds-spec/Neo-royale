class_name DropShipThrusterVFX
extends Node3D
## Módulo de VFX otimizado da Nave de Transporte (Drop Ship) do Neo Royale.
## Compatível com gl_compatibility, Mobile e Forward+.

const FLAME_SHADER_PATH := "res://shaders/thruster_flame.gdshader"

const ANCHOR_THRUSTER_L := "Thruster_L"
const ANCHOR_THRUSTER_R := "Thruster_R"
const ANCHOR_WINGTIP_L := "Wingtip_L"
const ANCHOR_WINGTIP_R := "Wingtip_R"
const ANCHOR_DROPRAMP := "DropRamp"

@export_group("Anexação")
@export var auto_attach_parent: bool = false

@export_group("Fallbacks (nave voltada para -Z)")
@export var fallback_thruster_l: Vector3 = Vector3(-2.15, 2.84, 9.0)
@export var fallback_thruster_r: Vector3 = Vector3(2.15, 2.84, 9.0)
@export var fallback_wingtip_l: Vector3 = Vector3(-8.0, 2.3, 6.15)
@export var fallback_wingtip_r: Vector3 = Vector3(8.0, 2.3, 6.15)
@export var fallback_drop_ramp: Vector3 = Vector3(0.0, 1.32, -0.35)
@export var nozzle_radius: float = 0.95

@export_group("Empuxo")
@export_range(0.0, 1.5, 0.01) var initial_thrust: float = 1.0
@export var thrust_smoothing: float = 3.5
@export var flame_length: float = 6.0
@export var flame_light_energy: float = 5.0
@export var flame_light_range: float = 9.0
@export var flame_light_color: Color = Color(0.45, 0.88, 1.0)

@export_group("Pontas das asas")
@export var nav_light_color: Color = Color(0.25, 0.9, 1.0)
@export var nav_light_energy: float = 2.2
@export var nav_blink_period: float = 1.4
@export var nav_blink_right_offset: float = 0.0
@export var enable_contrails: bool = true
@export var contrail_color: Color = Color(0.86, 0.97, 1.0, 0.55)

@export_group("Rampa ventral")
@export var ramp_closed_angle_deg: float = 0.0
@export var ramp_open_angle_deg: float = 62.0
@export var ramp_speed: float = 1.6
@export var bay_light_color: Color = Color(0.2, 0.9, 1.0)
@export var bay_light_energy: float = 3.0
@export var bay_light_range: float = 6.0
@export var bay_light_offset: Vector3 = Vector3(0.0, 0.8, 1.8)

@export_group("Voo")
@export var enable_flight_turbulence: bool = true
@export var turbulence_rotation_deg: float = 0.9
@export var turbulence_bob: float = 0.12
@export var bank_angle: float = 0.0

var _ship_root: Node3D = null
var _flame_shader: Shader = null
var _rigs: Array[Node3D] = []
var _fallback_anchors: Array[Node3D] = []
var _thrusters: Array[Dictionary] = []
var _nav_meshes: Array[MeshInstance3D] = []
var _ramp_node: Node3D = null
var _ramp_base_rot: Vector3 = Vector3.ZERO
var _ramp_target_open: bool = false
var _ramp_open_amount: float = 0.0
var _target_thrust: float = 1.0
var _current_thrust: float = 1.0
var _time: float = 0.0
var _last_turb_pos: Vector3 = Vector3.ZERO
var _last_turb_rot: Vector3 = Vector3.ZERO


func _ready() -> void:
	_target_thrust = initial_thrust
	_current_thrust = initial_thrust
	if ResourceLoader.exists(FLAME_SHADER_PATH):
		_flame_shader = load(FLAME_SHADER_PATH) as Shader
	if auto_attach_parent and get_parent() is Node3D:
		attach_to_dropship(get_parent() as Node3D)


func _exit_tree() -> void:
	detach()


func attach_to_dropship(ship_root: Node3D) -> void:
	detach()
	if ship_root == null or not is_instance_valid(ship_root):
		push_warning("DropShipThrusterVFX.attach_to_dropship: ship_root inválido.")
		return
	_ship_root = ship_root
	if _flame_shader == null and ResourceLoader.exists(FLAME_SHADER_PATH):
		_flame_shader = load(FLAME_SHADER_PATH) as Shader

	var lite := _is_lite_mode()
	var tl := _find_or_make_anchor(ship_root, ANCHOR_THRUSTER_L, fallback_thruster_l)
	var tr := _find_or_make_anchor(ship_root, ANCHOR_THRUSTER_R, fallback_thruster_r)
	_build_thruster(tl, 0.0, lite)
	_build_thruster(tr, 1.7, lite)

	var wl := _find_or_make_anchor(ship_root, ANCHOR_WINGTIP_L, fallback_wingtip_l)
	var wr := _find_or_make_anchor(ship_root, ANCHOR_WINGTIP_R, fallback_wingtip_r)
	_build_nav_beacon(wl)
	_build_nav_beacon(wr)

	_ramp_node = ship_root.find_child(ANCHOR_DROPRAMP, true, false) as Node3D
	if _ramp_node != null:
		_ramp_base_rot = _ramp_node.rotation


func detach() -> void:
	if is_instance_valid(_ship_root):
		_ship_root.position -= _last_turb_pos
		_ship_root.rotation -= _last_turb_rot
	_last_turb_pos = Vector3.ZERO
	_last_turb_rot = Vector3.ZERO
	for r in _rigs:
		if is_instance_valid(r):
			r.queue_free()
	_rigs.clear()
	for fa in _fallback_anchors:
		if is_instance_valid(fa):
			fa.queue_free()
	_fallback_anchors.clear()
	_thrusters.clear()
	_nav_meshes.clear()
	_ramp_node = null
	_ship_root = null


func set_thrust(value: float) -> void:
	_target_thrust = clampf(value, 0.0, 1.5)


func set_ramp_open(open: bool) -> void:
	_ramp_target_open = open


func get_ramp_open() -> float:
	return _ramp_open_amount


func _is_lite_mode() -> bool:
	if OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios"):
		return true
	if has_node("/root/GraphicsSettings"):
		return str(get_node("/root/GraphicsSettings").current.get("preset", "")) == "Baixo"
	return false


func _find_or_make_anchor(root: Node3D, anchor_name: String, fallback_pos: Vector3) -> Node3D:
	var found := root.find_child(anchor_name, true, false) as Node3D
	if found != null:
		return found
	var n := Node3D.new()
	n.name = anchor_name + "_Fallback"
	n.position = fallback_pos
	root.add_child(n)
	_fallback_anchors.append(n)
	return n


func _build_thruster(anchor: Node3D, time_offset: float, lite: bool) -> void:
	var rig := Node3D.new()
	rig.name = "ThrusterVFX"
	anchor.add_child(rig)
	_rigs.append(rig)

	var r := nozzle_radius
	var mats: Array[ShaderMaterial] = []

	# Cone principal + núcleo interno (no mobile usa mobile_lite=true sem fbm loop)
	var m_outer := _make_flame_mesh(rig, "FlameOuter", r * 1.05, r * 0.12, flame_length, time_offset, lite, false)
	if m_outer != null:
		mats.append(m_outer)
	if not lite:
		var m_core := _make_flame_mesh(rig, "FlameCore", r * 0.55, r * 0.05, flame_length * 0.65, time_offset + 0.6, lite, false)
		if m_core != null:
			mats.append(m_core)
	var m_disc := _make_flame_mesh(rig, "NozzleGlowDisc", r * 0.85, r * 0.85, 0.1, time_offset, lite, true)
	if m_disc != null:
		mats.append(m_disc)

	var light: OmniLight3D = null
	if not lite:
		light = OmniLight3D.new()
		light.name = "ThrusterLight"
		light.light_color = flame_light_color
		light.light_energy = flame_light_energy
		light.omni_range = flame_light_range
		light.shadow_enabled = false
		light.position = Vector3(0.0, 0.0, 1.2)
		rig.add_child(light)

	_thrusters.append({"rig": rig, "mats": mats, "light": light, "offset": time_offset})


func _make_flame_mesh(parent: Node3D, node_name: String, r_base: float, r_tip: float, length: float, time_offset: float, lite: bool, is_disc: bool) -> ShaderMaterial:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if is_disc:
		var qm := QuadMesh.new()
		qm.size = Vector2(r_base * 2.0, r_base * 2.0)
		mi.mesh = qm
		mi.position = Vector3(0.0, 0.0, 0.08)
	else:
		var cm := CylinderMesh.new()
		cm.top_radius = r_base
		cm.bottom_radius = r_tip
		cm.height = length
		cm.radial_segments = 10 if lite else 16
		cm.rings = 2 if lite else 6
		cm.cap_top = false
		cm.cap_bottom = false
		mi.mesh = cm
		mi.rotation.x = PI * 0.5
		mi.position = Vector3(0.0, 0.0, length * 0.5)

	var sm: ShaderMaterial = null
	if _flame_shader != null:
		sm = ShaderMaterial.new()
		sm.shader = _flame_shader
		sm.set_shader_parameter("disc_mode", is_disc)
		sm.set_shader_parameter("mobile_lite", lite)
		sm.set_shader_parameter("time_offset", time_offset)
		sm.set_shader_parameter("thrust_intensity", _current_thrust)
		mi.material_override = sm
	else:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.albedo_color = Color(0.32, 0.82, 1.0, 0.65)
		mi.material_override = mat
	parent.add_child(mi)
	return sm


func _build_nav_beacon(anchor: Node3D) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "NavBeacon"
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.44
	sm.radial_segments = 8
	sm.rings = 4
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = nav_light_color
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	anchor.add_child(mi)
	_rigs.append(mi)
	_nav_meshes.append(mi)


func _process(delta: float) -> void:
	if _ship_root == null or not is_instance_valid(_ship_root):
		return
	_time += delta
	_current_thrust = lerpf(_current_thrust, _target_thrust, clampf(delta * thrust_smoothing, 0.0, 1.0))

	for t in _thrusters:
		var mats: Array = t["mats"]
		for m in mats:
			if m is ShaderMaterial:
				(m as ShaderMaterial).set_shader_parameter("thrust_intensity", _current_thrust)
		var l := t["light"] as OmniLight3D
		if l != null and is_instance_valid(l):
			var pulse := 0.92 + 0.08 * sin(_time * 12.0 + float(t["offset"]))
			l.light_energy = flame_light_energy * _current_thrust * pulse

	var blink := fmod(_time, maxf(nav_blink_period, 0.2)) < 0.22
	for nm in _nav_meshes:
		if is_instance_valid(nm):
			nm.visible = blink

	var target_r := 1.0 if _ramp_target_open else 0.0
	_ramp_open_amount = move_toward(_ramp_open_amount, target_r, delta * ramp_speed)
	if _ramp_node != null and is_instance_valid(_ramp_node):
		var ang := deg_to_rad(lerpf(ramp_closed_angle_deg, ramp_open_angle_deg, _ramp_open_amount))
		_ramp_node.rotation = _ramp_base_rot + Vector3(ang, 0.0, 0.0)

	if enable_flight_turbulence:
		_ship_root.position -= _last_turb_pos
		_ship_root.rotation -= _last_turb_rot
		var bob := sin(_time * 2.1) * turbulence_bob
		var roll := deg_to_rad(sin(_time * 1.4) * turbulence_rotation_deg + bank_angle)
		var pitch := deg_to_rad(cos(_time * 1.7) * turbulence_rotation_deg * 0.5)
		_last_turb_pos = Vector3(0.0, bob, 0.0)
		_last_turb_rot = Vector3(pitch, 0.0, roll)
		_ship_root.position += _last_turb_pos
		_ship_root.rotation += _last_turb_rot
