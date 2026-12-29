extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var lobby_scene: PackedScene = load("res://scenes/lobby/lobby.tscn")
	var lobby := lobby_scene.instantiate()
	root.add_child(lobby)
	for i in range(6):
		await process_frame
	var img1 := root.get_texture().get_image()
	img1.save_png("/workspace/neo-royale-godot/previews/lobby_main.png")
	print("SAVED lobby_main.png ", img1.get_width(), "x", img1.get_height())

	# Open Mode Selector modal if method or button exists
	if lobby.has_method("_open_modal"):
		lobby._open_modal("res://scenes/ui/mode_selector_modal.tscn")
		for i in range(4):
			await process_frame
		root.get_texture().get_image().save_png("/workspace/neo-royale-godot/previews/lobby_mode_selector.png")
		print("SAVED lobby_mode_selector.png")
	lobby.queue_free()
	await process_frame

	# Capture Characters screen
	var char_scene: PackedScene = load("res://scenes/ui/characters_screen.tscn")
	if char_scene:
		var ch := char_scene.instantiate()
		root.add_child(ch)
		for i in range(4):
			await process_frame
		root.get_texture().get_image().save_png("/workspace/neo-royale-godot/previews/lobby_characters.png")
		print("SAVED lobby_characters.png")
		ch.queue_free()
		await process_frame

	# Capture Battle Pass screen
	var bp_scene: PackedScene = load("res://scenes/ui/battle_pass_screen.tscn")
	if bp_scene:
		var bp := bp_scene.instantiate()
		root.add_child(bp)
		for i in range(4):
			await process_frame
		root.get_texture().get_image().save_png("/workspace/neo-royale-godot/previews/lobby_battle_pass.png")
		print("SAVED lobby_battle_pass.png")
		bp.queue_free()
		await process_frame

	quit(0)
