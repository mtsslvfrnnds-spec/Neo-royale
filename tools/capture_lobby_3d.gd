extends Node

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("/workspace/neo-royale-godot/previews")
	var lobby := (load("res://scenes/lobby/lobby.tscn") as PackedScene).instantiate()
	add_child(lobby)
	for i in range(12):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("/workspace/neo-royale-godot/previews/lobby_3d_front.png")
	print("SAVED_FRONT: ", img.get_width(), "x", img.get_height())
	lobby.call("set_jade_preview_yaw", deg_to_rad(135.0))
	for i in range(4):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img2 := get_viewport().get_texture().get_image()
	img2.save_png("/workspace/neo-royale-godot/previews/lobby_3d_rotated.png")
	print("SAVED_ROTATED yaw=", lobby.call("get_jade_preview_yaw"))
	get_tree().quit(0)
