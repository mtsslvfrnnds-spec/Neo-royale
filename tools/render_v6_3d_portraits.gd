extends Node3D

const OUT_DIR := "res://assets/ui/catalog/"

const RARITY_BG := {
	"comum": [Color("#060B16"), Color("#0E1F38"), Color("#38BDF8")],
	"raro": [Color("#05111E"), Color("#0B2E45"), Color("#22F2E8")],
	"epico": [Color("#120A1E"), Color("#2E1914"), Color("#F59E0B")],
	"lendario": [Color("#070810"), Color("#1F170B"), Color("#FACC15")],
}

var _vp: SubViewport
var _cam: Camera3D
var _stage: Node3D
var _key_light: DirectionalLight3D
var _rim_light: DirectionalLight3D
var _bg_mesh: MeshInstance3D
var _bg_mat: ShaderMaterial


func _ready() -> void:
	_setup_studio()
	await get_tree().process_frame
	await get_tree().process_frame

	await _render_characters()
	await _render_jetpacks()
	await _render_weapons()

	print("ALL_12_V6_3D_PORTRAITS_RENDERED")
	get_tree().quit(0)


func _setup_studio() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(512, 512)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.own_world_3d = true
	add_child(_vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#0B111E")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#CBD5E1")
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.18
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)

	_cam = Camera3D.new()
	_cam.fov = 34.0
	_cam.near = 0.05
	_cam.far = 50.0
	_vp.add_child(_cam)

	_key_light = DirectionalLight3D.new()
	_key_light.rotation_degrees = Vector3(-28.0, 32.0, 0.0)
	_key_light.light_energy = 0.92
	_key_light.light_color = Color("#FFF7ED")
	_vp.add_child(_key_light)

	var fill_light := DirectionalLight3D.new()
	fill_light.rotation_degrees = Vector3(-12.0, -48.0, 0.0)
	fill_light.light_energy = 0.48
	fill_light.light_color = Color("#BAE6FD")
	_vp.add_child(fill_light)

	_rim_light = DirectionalLight3D.new()
	_rim_light.rotation_degrees = Vector3(-18.0, 155.0, 0.0)
	_rim_light.light_energy = 1.55
	_rim_light.light_color = Color("#38BDF8")
	_vp.add_child(_rim_light)

	# Studio gradient backdrop quad attached to camera
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, depth_draw_never;
uniform vec4 col_top : source_color = vec4(0.04, 0.08, 0.15, 1.0);
uniform vec4 col_bot : source_color = vec4(0.12, 0.24, 0.38, 1.0);
uniform vec4 col_glow : source_color = vec4(0.22, 0.74, 0.97, 1.0);
void fragment() {
	vec2 uv = UV;
	vec3 base = mix(col_bot.rgb, col_top.rgb, smoothstep(0.0, 1.0, uv.y));
	float d = distance(uv, vec2(0.5, 0.44));
	float halo = exp(-d * d * 6.5) * 0.28;
	float vig = smoothstep(0.85, 0.25, distance(uv, vec2(0.5, 0.5)));
	ALBEDO = (base + col_glow.rgb * halo) * mix(0.62, 1.0, vig);
}
"""
	_bg_mat = ShaderMaterial.new()
	_bg_mat.shader = sh
	var qm := QuadMesh.new()
	qm.size = Vector2(9.0, 9.0)
	_bg_mesh = MeshInstance3D.new()
	_bg_mesh.mesh = qm
	_bg_mesh.material_override = _bg_mat
	_bg_mesh.position = Vector3(0.0, 0.0, -5.5)
	_cam.add_child(_bg_mesh)

	_stage = Node3D.new()
	_vp.add_child(_stage)


func _set_rarity_theme(rarity: String) -> void:
	var cols: Array = RARITY_BG.get(rarity, RARITY_BG["comum"])
	_bg_mat.set_shader_parameter("col_top", cols[0])
	_bg_mat.set_shader_parameter("col_bot", cols[1])
	_bg_mat.set_shader_parameter("col_glow", cols[2])
	_rim_light.light_color = cols[2]


func _clear_stage() -> void:
	for c in _stage.get_children():
		_stage.remove_child(c)
		c.free()


func _capture(filename: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	var full := ProjectSettings.globalize_path(OUT_DIR + filename)
	var err := img.save_png(full)
	print("SAVED ", filename, " err=", err, " size=", img.get_width(), "x", img.get_height())


func _render_characters() -> void:
	var hero_ps := load("res://assets/characters/heroina.glb") as PackedScene
	var specs := [
		["char_ayla", "comum", "char_ayla.png"],
		["char_kira", "raro", "char_kira.png"],
		["char_sora", "epico", "char_sora.png"],
		["char_nyx", "lendario", "char_nyx.png"],
	]
	for sp in specs:
		_clear_stage()
		_set_rarity_theme(sp[1])
		var hero := hero_ps.instantiate() as Node3D
		_stage.add_child(hero)
		HeroinaAnimationLoader.attach_to_heroina(hero)
		var ap := hero.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap != null and ap.has_animation("Idle"):
			ap.play("Idle")
			ap.advance(0.2)
		HeroinaSkinApplier.apply_character_skin(hero, sp[0])
		# Heroic 3/4 bust portrait framing
		hero.rotation_degrees.y = -18.0
		_cam.fov = 30.0
		var cam_pos := Vector3(0.0, 1.50, 1.28) if sp[0] != "char_nyx" else Vector3(0.0, 1.52, 1.48)
		_cam.look_at_from_position(cam_pos, Vector3(0.0, 1.44, 0.0), Vector3.UP)
		await _capture(sp[2])


func _render_jetpacks() -> void:
	var jp_ps := load("res://assets/equipment/jetpack_universal.glb") as PackedScene
	var specs := [
		["jetpack_universal", "comum", "jetpack_padrao.png"],
		["jetpack_onda_ciano", "raro", "jetpack_onda_ciano.png"],
		["jetpack_valkiria", "epico", "jetpack_valkiria.png"],
		["jetpack_eclipse_nova", "lendario", "jetpack_eclipse_nova.png"],
	]
	for sp in specs:
		_clear_stage()
		_set_rarity_theme(sp[1])
		var jp := jp_ps.instantiate() as Node3D
		_stage.add_child(jp)
		HeroinaSkinApplier.apply_jetpack_skin(jp, sp[0])
		# Jetpack back faces -Z, so rotate 152° around Y to show heroic back/3-4 angle with addons!
		jp.rotation_degrees = Vector3(8.0, 154.0, -4.0)
		_cam.fov = 34.0
		_cam.look_at_from_position(Vector3(0.0, 0.06, 1.92), Vector3(0.0, 0.0, 0.0), Vector3.UP)
		await _capture(sp[2])


func _render_weapons() -> void:
	var ar_ps := load("res://assets/weapons/ar_neo.glb") as PackedScene
	var sn_ps := load("res://assets/weapons/sniper_nova.glb") as PackedScene
	var specs := [
		["weapon_carbono", "comum", "weapon_carbono.png", ar_ps, 1.44],
		["weapon_pulso_ciano", "raro", "weapon_pulso_ciano.png", ar_ps, 1.44],
		["weapon_ambar_solar", "epico", "weapon_ambar_solar.png", ar_ps, 1.44],
		["weapon_supernova", "lendario", "weapon_supernova.png", sn_ps, 1.82],
	]
	for sp in specs:
		_clear_stage()
		_set_rarity_theme(sp[1])
		var w := (sp[3] as PackedScene).instantiate() as Node3D
		_stage.add_child(w)
		HeroinaSkinApplier.apply_weapon_skin(w, sp[0])
		w.rotation_degrees = Vector3(10.0, 74.0, -14.0)
		_cam.fov = 34.0
		_cam.look_at_from_position(Vector3(0.0, 0.06, float(sp[4])), Vector3(0.0, -0.01, -0.03), Vector3.UP)
		await _capture(sp[2])
