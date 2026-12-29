extends Node

const OUT_DROP := "/workspace/neo-royale-godot/previews/dropship_atmosphere.png"
const OUT_ILHA := "/workspace/neo-royale-godot/previews/ilha_verde_atmosphere.png"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("/workspace/neo-royale-godot/previews")
	if GraphicsSettings:
		GraphicsSettings.apply_preset("Alto", false, true)
		GraphicsSettings.set_option("show_fps", false, false, true)
		GraphicsSettings.set_option("touch_controls_enabled", false, false, true)
	await _capture_dropship()
	await _capture_ground()
	print("CAPTURE_ATMOSPHERE_DONE")
	get_tree().quit(0)

func _hide_ui(root: Node) -> void:
	for c in root.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false

func _capture_dropship() -> void:
	var ilha := (load("res://scenes/arena/ilha_verde.tscn") as PackedScene).instantiate()
	add_child(ilha)
	await _wait(4)
	_hide_ui(ilha)
	var ds = ilha.get_node_or_null("DropShipSystem")
	ds.configure_dropship_preview()
	var hud_layer := ds.find_child("DropHudLayer", true, false) as Control
	if hud_layer:
		hud_layer.visible = false
	var vfx = ds.get_thruster_vfx()
	if vfx != null:
		vfx.set_thrust(1.08)
		vfx.set_ramp_open(true)
	var ship_root: Node3D = ds.get_ship_root()
	var cam := Camera3D.new()
	cam.fov = float(OS.get_environment("DROP_FOV")) if OS.get_environment("DROP_FOV") != "" else 62.0
	cam.near = 0.3
	cam.far = 6000.0
	ship_root.add_child(cam)
	cam.current = true
	var ang := deg_to_rad(float(OS.get_environment("DROP_ANG")) if OS.get_environment("DROP_ANG") != "" else 40.0)
	var dist := float(OS.get_environment("DROP_DIST")) if OS.get_environment("DROP_DIST") != "" else 30.0
	var height := float(OS.get_environment("DROP_H")) if OS.get_environment("DROP_H") != "" else 4.0
	var pitch_up := float(OS.get_environment("DROP_LOOK")) if OS.get_environment("DROP_LOOK") != "" else 6.0
	var cam_pos := Vector3(sin(ang) * dist, height, cos(ang) * dist + 4.2)
	var target := Vector3(0.0, 2.2 + pitch_up, 3.2)
	cam.transform = Transform3D(Basis.looking_at((target - cam_pos).normalized(), Vector3.UP), cam_pos)
	for w in range(26):
		await get_tree().process_frame
	_hide_ui(ilha)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var out := OS.get_environment("DROP_OUT") if OS.get_environment("DROP_OUT") != "" else OUT_DROP
	img.save_png(out)
	print("SAVED: ", out, " ", img.get_width(), "x", img.get_height(), " cam_fwd=", -cam.global_transform.basis.z)
	ilha.free()
	await _wait(2)

func _capture_ground() -> void:
	var arena := (load("res://scenes/arena/ilha_verde.tscn") as PackedScene).instantiate()
	add_child(arena)
	await _wait(6)
	if arena.has_method("configure_visual_upgrade_preview"):
		arena.call("configure_visual_upgrade_preview")
	await _wait(10)
	var player := arena.get_node_or_null("JadePlayer") as Node3D
	if player == null:
		for c in arena.get_children():
			if c is CharacterBody3D:
				player = c
	var yaw := deg_to_rad(float(OS.get_environment("GND_YAW")) if OS.get_environment("GND_YAW") != "" else 16.0)
	var pitch := deg_to_rad(float(OS.get_environment("GND_PITCH")) if OS.get_environment("GND_PITCH") != "" else 4.0)
	if player != null:
		var cp := player.get_node_or_null("CameraPivot") as Node3D
		var sa := player.get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D
		if cp:
			cp.rotation = Vector3(0.0, yaw, 0.0)
		if sa:
			sa.rotation.x = pitch
		var cam := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
		if cam:
			cam.far = 6000.0
			cam.make_current()
			print("GROUND cam fwd=", -cam.global_transform.basis.z, " pos=", cam.global_position)
	await _wait(8)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var out := OS.get_environment("GND_OUT") if OS.get_environment("GND_OUT") != "" else OUT_ILHA
	img.save_png(out)
	print("SAVED: ", out, " ", img.get_width(), "x", img.get_height())
	arena.free()

func _wait(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame
