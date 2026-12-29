extends Node
const OUT_DIR := "res://previews/"
func _ready() -> void:
	call_deferred("_run")
func _wait_frames(n: int = 4) -> void:
	for _i in range(n):
		await get_tree().process_frame
func _save_shot(filename: String) -> void:
	await _wait_frames(4)
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(ProjectSettings.globalize_path(OUT_DIR + filename))
		print("[RECAP] ", filename)
func _run() -> void:
	if GameState != null:
		GameState.set_match_mode("duo_ranked")
	var l := (load("res://scenes/lobby/lobby.tscn") as PackedScene).instantiate()
	add_child(l)
	await _wait_frames(8)
	await _save_shot("v11_lobby_duo_friends.png")
	l.queue_free()
	await _wait_frames(3)
	var iv := (load("res://scenes/arena/ilha_verde.tscn") as PackedScene).instantiate()
	add_child(iv)
	await get_tree().physics_frame
	await get_tree().physics_frame
	await _wait_frames(3)
	iv.call("configure_cities_preview")
	await _save_shot("v11_cities_map.png")
	iv.call("configure_duo_bots_preview")
	await _save_shot("v11_character_bots_duo.png")
	iv.queue_free()
	get_tree().quit(0)
