extends Node

var cx_dbg := 0.0
var cz_dbg := 0.0

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("/workspace/neo-royale-godot/previews")
	if GraphicsSettings:
		GraphicsSettings.apply_preset("Alto", false, true)
		GraphicsSettings.set_option("show_fps", false, false, true)
		GraphicsSettings.set_option("touch_controls_enabled", false, false, true)
	var arena := (load("res://scenes/arena/ilha_verde.tscn") as PackedScene).instantiate()
	add_child(arena)
	await _wait(8)
	if arena.has_method("configure_visual_upgrade_preview"):
		arena.call("configure_visual_upgrade_preview")
	var ds = arena.get_node_or_null("DropShipSystem")
	if ds != null and ds.has_method("skip_drop_to_ground"):
		ds.skip_drop_to_ground()
	await _wait(10)
	_hide_ui(arena)
	var loot = arena.get("loot_system")
	var mode := OS.get_environment("COH_MODE")
	if mode == "":
		mode = "ground"
	var cam := Camera3D.new()
	cam.near = 0.2
	cam.far = 8000.0
	arena.add_child(cam)
	if mode == "ground":
		var px := float(_env("COH_X", "-105"))
		var pz := float(_env("COH_Z", "-340"))
		var gy: float = loot.get_terrain_height(px, pz) if loot != null else 5.0
		# place a loot crate v2 in front
		var crate_scene := load("res://assets/weapons/loot_crate.glb") as PackedScene
		if crate_scene != null and OS.get_environment("COH_NOCRATE") == "":
			var crate := crate_scene.instantiate() as Node3D
			arena.add_child(crate)
			cx_dbg = px + float(_env("COH_CX", "1.6"))
			cz_dbg = pz + float(_env("COH_CZ", "-6.0"))
			var cx := cx_dbg
			var cz := cz_dbg
			crate.global_position = Vector3(cx, loot.get_terrain_height(cx, cz), cz)
			crate.rotation.y = deg_to_rad(200.0)
			print("CRATE at ", crate.global_position, " exists=", ResourceLoader.exists("res://assets/weapons/loot_crate.glb"))
		var yaw := deg_to_rad(float(_env("COH_YAW", "0")))
		var dist := float(_env("COH_DIST", "16"))
		var h := float(_env("COH_H", "4.2"))
		var cam_pos := Vector3(px + sin(yaw) * dist, gy + h, pz + cos(yaw) * dist)
		var look := Vector3(px + float(_env("COH_LX", "0")), gy + float(_env("COH_LY", "2.0")), pz + float(_env("COH_LZ", "-8")))
		if loot != null:
			look.y = loot.get_terrain_height(cx_dbg, cz_dbg) + float(_env("COH_LY", "2.0"))
		cam.fov = 60.0
		var cam_gy: float = loot.get_terrain_height(cam_pos.x, cam_pos.z) if loot != null else gy
		cam_pos.y = cam_gy + h
		print("GY ", gy, " cam_gy ", cam_gy)
		cam.global_transform = Transform3D(Basis.looking_at((look - cam_pos).normalized(), Vector3.UP), cam_pos)
	else:
		var cam_pos := Vector3(float(_env("COH_X", "120")), float(_env("COH_H", "620")), float(_env("COH_Z", "980")))
		var look := Vector3(0, float(_env("COH_LY", "0")), -40)
		cam.fov = 55.0
		cam.global_transform = Transform3D(Basis.looking_at((look - cam_pos).normalized(), Vector3.UP), cam_pos)
	cam.current = true
	print("CAM ", cam.global_position, " fwd ", -cam.global_transform.basis.z)
	await _wait(12)
	_hide_ui(arena)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var out := _env("COH_OUT", "/workspace/neo-royale-godot/previews/ilha_verde_cohesion_%s.png" % mode)
	img.save_png(out)
	print("SAVED: ", out, " ", img.get_width(), "x", img.get_height())
	var we := arena.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we and we.environment:
		var e := we.environment
		print("ENV fog_density=", e.fog_density, " fog_color=", e.fog_light_color, " exposure=", e.tonemap_exposure, " adj=", e.adjustment_enabled, " sat=", e.adjustment_saturation, " con=", e.adjustment_contrast, " amb=", e.ambient_light_color, " ambE=", e.ambient_light_energy)
	var sun := arena.get_node_or_null("SunLight") as DirectionalLight3D
	if sun:
		print("SUN color=", sun.light_color, " energy=", sun.light_energy)
	var br := arena.find_child("PoiCohesionBeacons", true, false)
	if br:
		for b in br.get_children():
			print("BEACON ", b.name, " ", (b as Node3D).global_position)
	else:
		print("BEACON ROOT MISSING")
	arena.free()
	await _wait(3)
	print("CAPTURE_COHESION_DONE")
	get_tree().quit(0)

func _env(k: String, d: String) -> String:
	var v := OS.get_environment(k)
	return v if v != "" else d

func _hide_ui(root: Node) -> void:
	for c in root.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	for c in root.find_children("*", "Control", true, false):
		(c as Control).visible = false

func _wait(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame
