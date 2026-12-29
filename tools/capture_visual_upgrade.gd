extends Node

const OUT_ILHA := "/workspace/neo-royale-godot/previews/ilha_verde_visual_upgrade.png"
const OUT_LOBBY := "/workspace/neo-royale-godot/previews/lobby_polished.png"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("/workspace/neo-royale-godot/previews")
	await _capture_ilha_verde()
	await _capture_lobby()
	print("CAPTURE_VISUAL_UPGRADE_DONE")
	get_tree().quit(0)


func _capture_ilha_verde() -> void:
	var ps := load("res://scenes/arena/ilha_verde.tscn") as PackedScene
	if ps == null:
		push_error("Failed to load ilha_verde.tscn")
		return
	var arena := ps.instantiate()
	add_child(arena)
	for _i in range(6):
		await get_tree().process_frame
	if arena.has_method("configure_visual_upgrade_preview"):
		arena.call("configure_visual_upgrade_preview")
	# Let physics, shaders, and wind sway settle for a few frames
	for _i in range(10):
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(OUT_ILHA)
		print("SAVED: ", OUT_ILHA, " ", img.get_width(), "x", img.get_height())
	arena.queue_free()
	for _i in range(3):
		await get_tree().process_frame


func _capture_lobby() -> void:
	var ps := load("res://scenes/lobby/lobby.tscn") as PackedScene
	if ps == null:
		push_error("Failed to load lobby.tscn")
		return
	var lobby := ps.instantiate()
	add_child(lobby)
	# Advance ~1.0s of frames so PlayButton glow hits bright peak and motes drift nicely
	for _i in range(18):
		await get_tree().process_frame
	# Show polished emerald online pill if OnlineClient isn't connected locally, or leave real state?
	# Keep real state (Modo Local in amber when server offline, Online in emerald when online)
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(OUT_LOBBY)
		print("SAVED: ", OUT_LOBBY, " ", img.get_width(), "x", img.get_height())
	lobby.queue_free()
	for _i in range(2):
		await get_tree().process_frame
