extends Node

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("/workspace/neo-royale-godot/previews")
	var lobby := (load("res://scenes/lobby/lobby.tscn") as PackedScene).instantiate()
	add_child(lobby)
	for i in range(6):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png("/workspace/neo-royale-godot/previews/lobby_clean_v2.png")
		print("SAVED_LOBBY_V2: ", img.get_width(), "x", img.get_height())
	remove_child(lobby)
	lobby.free()
	get_tree().quit(0)
