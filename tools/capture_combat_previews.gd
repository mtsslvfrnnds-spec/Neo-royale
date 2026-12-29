extends Node

func _ready() -> void:
	var out_dir := "/workspace/neo-royale-godot/previews"
	if GraphicsSettings:
		GraphicsSettings.apply_preset("Alto", false, true)
		GraphicsSettings.set_option("show_fps", false, false, true)

	# 1. Capture combat_loot.png
	var ilha := (load("res://scenes/arena/ilha_verde.tscn") as PackedScene).instantiate()
	add_child(ilha)
	await _wait_frames(3)
	ilha.call("configure_combat_loot_preview")
	await _wait_frames(4)
	await _save_vp(out_dir + "/combat_loot.png")

	remove_child(ilha)
	ilha.free()
	await _wait_frames(2)

	# 2. Capture combat_firefight.png
	var ilha2 := (load("res://scenes/arena/ilha_verde.tscn") as PackedScene).instantiate()
	add_child(ilha2)
	await _wait_frames(3)
	ilha2.call("configure_combat_firefight_preview")
	await _wait_frames(4)
	await _save_vp(out_dir + "/combat_firefight.png")

	remove_child(ilha2)
	ilha2.free()
	await _wait_frames(2)
	print("CAPTURE_COMBAT_PREVIEWS_DONE")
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
