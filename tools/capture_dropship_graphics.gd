extends Node

func _ready() -> void:
	var out_dir := "/workspace/neo-royale-godot/previews"
	if GraphicsSettings:
		GraphicsSettings.apply_preset("Alto", false, true)
		GraphicsSettings.set_option("show_fps", false, false, true)

	# 1. Capture dropship_flight.png
	var ilha := (load("res://scenes/arena/ilha_verde.tscn") as PackedScene).instantiate()
	add_child(ilha)
	await _wait_frames(3)
	var ds := ilha.get_node_or_null("DropShipSystem")
	print("CAPTURE_DS_NODE: ", ds, " has_preview=", ds != null and ds.has_method("configure_dropship_preview"))
	if ds != null:
		ds.call("configure_dropship_preview")
		print("CAPTURE_STATE_1: ", ds.call("get_state_name"), " progress=", ds.get("flight_progress"))
	await _wait_frames(4)
	await _save_vp(out_dir + "/dropship_flight.png")

	# 2. Capture parachute_glide.png
	if ds != null:
		ds.call("configure_parachute_preview")
		print("CAPTURE_STATE_2: ", ds.call("get_state_name"))
	await _wait_frames(4)
	await _save_vp(out_dir + "/parachute_glide.png")

	remove_child(ilha)
	ilha.free()
	await _wait_frames(2)

	# 3. Capture graphics_settings.png
	if GraphicsSettings:
		GraphicsSettings.apply_preset("Alto", false, true)
		GraphicsSettings.set_option("show_fps", true, false, true)
	var lobby := (load("res://scenes/lobby/lobby.tscn") as PackedScene).instantiate()
	add_child(lobby)
	lobby.call("open_scene", "settings", "")
	await _wait_frames(4)
	await _save_vp(out_dir + "/graphics_settings.png")

	if GraphicsSettings:
		GraphicsSettings.set_option("show_fps", false, false, true)
	remove_child(lobby)
	lobby.free()
	print("CAPTURE_DROPSHIP_GRAPHICS_DONE")
	get_tree().quit(0)


func _wait_frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame


func _save_vp(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(path)
		print("SAVED: ", path, " ", img.get_width(), "x", img.get_height())
