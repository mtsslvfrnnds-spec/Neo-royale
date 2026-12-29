extends Node

const FRAMES_DIR := "/tmp/dropship_fire_frames"
const HERO_PNG := "/workspace/neo-royale-godot/previews/dropship_v2_fire_flight.png"
const TOTAL_FRAMES := 72

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(FRAMES_DIR)
	DirAccess.make_dir_recursive_absolute("/workspace/neo-royale-godot/previews")

	if GraphicsSettings:
		GraphicsSettings.apply_preset("Alto", false, true)
		GraphicsSettings.set_option("show_fps", false, false, true)
		GraphicsSettings.set_option("touch_controls_enabled", false, false, true)

	var ilha := (load("res://scenes/arena/ilha_verde.tscn") as PackedScene).instantiate()
	add_child(ilha)
	await _wait_frames(3)

	# Hide HUD CanvasLayers so the thruster fire showcase is crisp and unobstructed
	for child in ilha.get_children():
		if child is CanvasLayer:
			(child as CanvasLayer).visible = false

	var ds: DropShipSystem = ilha.get_node_or_null("DropShipSystem") as DropShipSystem
	if ds == null:
		push_error("DropShipSystem not found!")
		get_tree().quit(1)
		return

	ds.configure_dropship_preview()
	# Also hide DropShip HUD panel for the clean cinematic trailer shot
	var hud_layer := ds.find_child("DropHudLayer", true, false) as Control
	if hud_layer:
		hud_layer.visible = false

	var vfx: DropShipThrusterVFX = ds.get_thruster_vfx()
	if vfx != null:
		vfx.set_thrust(1.08)
		vfx.set_ramp_open(true)

	var ship_root: Node3D = ds.get_ship_root()
	var cam := Camera3D.new()
	cam.name = "FireShowcaseCamera"
	cam.fov = 56.0
	cam.near = 0.3
	cam.far = 4500.0
	ship_root.add_child(cam)
	cam.current = true

	# Warm up 22 frames so ramp finishes opening and sparks/contrails stream out cleanly
	for w in range(22):
		_position_orbit_cam(cam, 0.0)
		await get_tree().process_frame

	var base_progress: float = ds.flight_progress
	for f in range(TOTAL_FRAMES):
		var t: float = float(f) / float(TOTAL_FRAMES - 1)
		# Gentle forward glide over Lago Azul & Ilha Verde
		ds.flight_progress = base_progress + t * 0.045
		ds.call("_update_ship_transform")
		_position_orbit_cam(cam, t)

		# Subtle afterburner surge mid-clip so plasma flames visibly pulse & flare
		if vfx != null:
			vfx.set_thrust(0.95 + 0.25 * sin(t * PI))

		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if img != null:
			var frame_path := "%s/frame_%04d.png" % [FRAMES_DIR, f]
			img.save_png(frame_path)
			if f == 28:
				img.save_png(HERO_PNG)
				print("SAVED_HERO_PNG: ", HERO_PNG, " ", img.get_width(), "x", img.get_height())

	remove_child(ilha)
	ilha.free()
	print("CAPTURE_DROPSHIP_FIRE_DONE: ", TOTAL_FRAMES, " frames")
	get_tree().quit(0)


func _position_orbit_cam(cam: Camera3D, t: float) -> void:
	# Smooth close 3/4 rear orbit showing BOTH roaring thruster flames, open ventral ramp,
	# PBR hull panels, orange/white delta wings, and Ilha Verde / Lago Azul below.
	var angle_deg := lerpf(62.0, 22.0, t)
	var rad := deg_to_rad(angle_deg)
	var dist := lerpf(24.5, 21.5, sin(t * PI))
	var height := lerpf(7.8, 5.2, sin(t * PI))
	var cam_pos := Vector3(sin(rad) * dist, height, cos(rad) * dist + 4.2)
	var target := Vector3(0.0, 2.2, 3.2)
	cam.transform = Transform3D(Basis.looking_at((target - cam_pos).normalized(), Vector3.UP), cam_pos)


func _wait_frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame
