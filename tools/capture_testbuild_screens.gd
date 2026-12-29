extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var gs := root.get_node_or_null("/root/GraphicsSettings")
	if gs != null:
		gs.set("touch_controls_enabled", true)
	var arena_ps := load("res://scenes/arena/ilha_verde.tscn") as PackedScene
	var arena := arena_ps.instantiate()
	root.add_child(arena)
	for i in range(10):
		await process_frame
	var spawn_pos := Vector3(0.0, 22.0, 0.0)
	if arena.has_method("_on_respawn_pressed"):
		arena.call("_on_respawn_pressed")
	else:
		var sp_root := arena.find_child("SpawnPoints", true, false)
		if sp_root != null and sp_root.get_child_count() > 0:
			var c := sp_root.get_child(0) as Node3D
			if c != null:
				spawn_pos = c.global_position + Vector3(0.0, 1.0, 0.0)
		var ds := arena.find_child("DropShipSystem", true, false)
		if ds != null and ds.has_method("skip_drop_to_ground"):
			ds.call("skip_drop_to_ground", spawn_pos)
	for i in range(25):
		await process_frame
	var player := arena.find_child("JadePlayer", true, false) as Node3D
	var arena_img := root.get_texture().get_image()
	arena_img.save_png("/workspace/neo-royale-godot/previews/testbuild_arena_heroina.png")
	print("[CAPTURE] Saved testbuild_arena_heroina.png pos=", player.global_position if player else Vector3.ZERO)
	arena.queue_free()
	for i in range(3):
		await process_frame
	quit(0)
