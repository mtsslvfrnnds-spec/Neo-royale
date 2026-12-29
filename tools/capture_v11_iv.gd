extends Node

const OUT_DIR := "res://previews/"

func _ready() -> void:
	call_deferred("_run")

func _wait_frames(n: int = 3) -> void:
	for _i in range(n):
		await get_tree().process_frame

func _save_shot(filename: String) -> void:
	await _wait_frames(3)
	var img := get_viewport().get_texture().get_image()
	if img != null:
		var abs_path := ProjectSettings.globalize_path(OUT_DIR + filename)
		var err := img.save_png(abs_path)
		print("[CAPTURE_V11_IV] ", filename, " -> err=", err, " size=", img.get_width(), "x", img.get_height())

func _run() -> void:
	var iv_ps := load("res://scenes/arena/ilha_verde.tscn") as PackedScene
	var iv := iv_ps.instantiate()
	add_child(iv)
	await _wait_frames(3)
	if iv.has_method("configure_cities_preview"):
		iv.call("configure_cities_preview")
	await _save_shot("v11_cities_map.png")

	if iv.has_method("configure_duo_bots_preview"):
		iv.call("configure_duo_bots_preview")
	await _save_shot("v11_character_bots_duo.png")

	iv.queue_free()
	await _wait_frames(2)
	print("[CAPTURE_V11_IV] ALL_DONE")
	get_tree().quit(0)
