extends Node3D

const GODOT_OUT := "/workspace/neo-royale-godot/design/heroina_godot_vfx_preview.png"

func _ready() -> void:
	# Clean studio environment local to this preview scene (does NOT touch project WorldEnvironment!)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.09, 0.11, 0.15, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.72, 1.0)
	env.ambient_light_energy = 0.65
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_strength = 0.95
	env.glow_bloom = 0.12
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# 3-point studio lights
	var key := DirectionalLight3D.new()
	key.light_energy = 1.05
	key.light_color = Color(1.0, 0.97, 0.92)
	key.rotation_degrees = Vector3(-32, 28, 0)
	add_child(key)

	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.55
	fill.light_color = Color(0.65, 0.82, 1.0)
	fill.rotation_degrees = Vector3(-18, -145, 0)
	add_child(fill)

	# Studio pedestal floor
	var floor_mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 2.8
	cyl.bottom_radius = 2.8
	cyl.height = 0.04
	floor_mi.mesh = cyl
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.14, 0.17, 0.22)
	fmat.roughness = 0.62
	floor_mi.material_override = fmat
	floor_mi.position = Vector3(0.0, -0.02, 0.0)
	add_child(floor_mi)

	var hero_ps := load("res://assets/characters/heroina.glb") as PackedScene
	var jp_ps := load("res://assets/equipment/jetpack_universal.glb") as PackedScene
	assert(hero_ps != null, "Failed to load res://assets/characters/heroina.glb")
	assert(jp_ps != null, "Failed to load res://assets/equipment/jetpack_universal.glb")

	# 1) LEFT: Heroína Front 3/4 with PBR + Cyan Emissive Pulse + Heal & Dash VFX active
	var hero_front := hero_ps.instantiate()
	hero_front.name = "Heroina_FrontVFX"
	hero_front.position = Vector3(-0.72, 0.0, 0.0)
	hero_front.rotation_degrees = Vector3(0, 18, 0)
	add_child(hero_front)

	var vfx_front := HeroinaVFX.new()
	vfx_front.name = "HeroinaVFX"
	hero_front.add_child(vfx_front)
	vfx_front.bind_character(hero_front)
	vfx_front.trigger_heal(3.0)
	vfx_front.trigger_dash(3.0)

	# Inspect Skeleton3D, AnimationPlayer, and Sockets on hero_front
	var skel := _find_type(hero_front, "Skeleton3D") as Skeleton3D
	var ap := _find_type(hero_front, "AnimationPlayer") as AnimationPlayer
	var jp_sock := _find_by_name(hero_front, "JetpackSocket")
	var wp_sock := _find_by_name(hero_front, "WeaponSocket_R")
	print("[GODOT_CHECK] Skeleton3D bones: ", skel.get_bone_count() if skel else -1)
	print("[GODOT_CHECK] AnimationPlayer anims: ", ap.get_animation_list() if ap else [])
	print("[GODOT_CHECK] JetpackSocket found: ", jp_sock != null, " path=", jp_sock.get_path() if jp_sock else "NONE")
	print("[GODOT_CHECK] WeaponSocket_R found: ", wp_sock != null, " path=", wp_sock.get_path() if wp_sock else "NONE")
	if ap and ap.has_animation("Idle"):
		ap.play("Idle")

	# 2) RIGHT: Heroína Back 3/4 with jetpack_universal.glb mounted directly into JetpackSocket!
	var hero_back := hero_ps.instantiate()
	hero_back.name = "Heroina_BackJetpack"
	hero_back.position = Vector3(0.76, 0.0, 0.0)
	hero_back.rotation_degrees = Vector3(0, 152, 0)
	add_child(hero_back)

	var jp_sock_back := _find_by_name(hero_back, "JetpackSocket")
	if jp_sock_back != null:
		var jp := jp_ps.instantiate()
		jp.name = "JetpackUniversal"
		jp_sock_back.add_child(jp)
		print("[GODOT_CHECK] Mounted jetpack_universal.glb into JetpackSocket OK!")

	var vfx_back := HeroinaVFX.new()
	vfx_back.name = "HeroinaVFX_Back"
	hero_back.add_child(vfx_back)
	vfx_back.bind_character(hero_back)
	vfx_back.set_boost_active(true)
	var ap_back := _find_type(hero_back, "AnimationPlayer") as AnimationPlayer
	if ap_back and ap_back.has_animation("Idle"):
		ap_back.play("Idle")

	# Camera framing both Heroína views cleanly
	var cam := Camera3D.new()
	cam.fov = 38.0
	cam.position = Vector3(0.02, 1.05, 3.35)
	add_child(cam)
	cam.look_at(Vector3(0.02, 0.88, 0.0), Vector3.UP)
	cam.current = true

	# Step frames so CPUParticles3D & VFX animate visibly
	for i in range(18):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw

	var img := get_viewport().get_texture().get_image()
	img.save_png(GODOT_OUT)
	print("[GODOT_CHECK] SAVED PREVIEW: ", GODOT_OUT, " ", img.get_width(), "x", img.get_height())
	get_tree().quit(0)


func _find_type(node: Node, type_name: String) -> Node:
	if node.get_class() == type_name:
		return node
	for c in node.get_children():
		var r := _find_type(c, type_name)
		if r != null:
			return r
	return null


func _find_by_name(node: Node, target_name: String) -> Node:
	if node.name == target_name:
		return node
	for c in node.get_children():
		var r := _find_by_name(c, target_name)
		if r != null:
			return r
	return null
