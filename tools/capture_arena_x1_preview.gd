extends Node3D

const OUT_DIR := "res://design/"

func _ready() -> void:
	call_deferred("_run")


func _wait_frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame


func _save_shot(filename: String) -> void:
	await _wait_frames(6)
	var img := get_viewport().get_texture().get_image()
	if img != null:
		var abs_path := ProjectSettings.globalize_path(OUT_DIR + filename)
		var err := img.save_png(abs_path)
		print("[CAPTURE_ARENA_X1] ", filename, " -> err=", err, " size=", img.get_width(), "x", img.get_height())
	else:
		push_error("Viewport image null for " + filename)


func _run() -> void:
	var arena_ps := load("res://scenes/arena/arena_x1.tscn") as PackedScene
	var arena := arena_ps.instantiate()
	add_child(arena)
	await _wait_frames(6)

	if arena.has_method("get_arena_stats"):
		print("[ARENA_X1_STATS] ", arena.call("get_arena_stats"))
	if arena.has_method("get_spawn_transforms"):
		var st: Dictionary = arena.call("get_spawn_transforms")
		print("[ARENA_X1_SPAWNS] p1=", (st["player1"] as Transform3D).origin, " p2=", (st["player2"] as Transform3D).origin, " spec=", (st["spectator"] as Transform3D).origin)

	var cam := Camera3D.new()
	cam.name = "ArenaX1PreviewCam"
	cam.fov = 66.0
	cam.far = 250.0
	add_child(cam)
	cam.current = true

	# Shot 1: Player 1 Spawn / Ground Action View (olhando do spawn P1 para o centro e P2)
	cam.global_position = Vector3(-14.2, 2.65, 4.2)
	cam.look_at(Vector3(1.8, 1.25, -0.6), Vector3.UP)
	await _save_shot("arena_x1_preview_1.png")

	# Shot 2: Tactical Bird's-Eye / Elevated Spectator View (mostrando octogono completo e simetria)
	cam.fov = 62.0
	cam.global_position = Vector3(0.0, 22.5, 20.5)
	cam.look_at(Vector3(0.0, 0.5, -0.8), Vector3.UP)
	await _save_shot("arena_x1_preview_2.png")

	get_tree().quit(0)
