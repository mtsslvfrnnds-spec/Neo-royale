extends Node

const OUT_DIR := "res://previews/"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	call_deferred("_run_captures")


func _wait_frames(n: int = 10) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		var abs_path := ProjectSettings.globalize_path(OUT_DIR + filename)
		img.save_png(abs_path)
		print("SAVED_SHOT: " + abs_path)


func _run_captures() -> void:
	# Garante que GameState está em Bronze (0 PTS) para o print do Lobby v9
	if GameState != null:
		GameState.rank_points = 0

	# 1. Lobby com patente BRONZE (0 PTS) e atalhos polidos
	var lob_ps := load("res://scenes/lobby/lobby.tscn") as PackedScene
	var lob := lob_ps.instantiate()
	add_child(lob)
	await _wait_frames(18)
	await _save_shot("v9_lobby_bronze.png")

	# 2. Nova Loja / Vitrine de Skins estilo Farlight 84
	var shop_inst: Node = lob.call("open_scene", "shop", "characters")
	await _wait_frames(18)
	await _save_shot("v9_loja_farlight.png")
	if is_instance_valid(shop_inst):
		shop_inst.queue_free()
	lob.queue_free()
	await _wait_frames(6)

	# 3. Pré-Partida / Aquecimento na Ilha Verde com contador no topo central
	var iv_ps := load("res://scenes/arena/ilha_verde.tscn") as PackedScene
	var iv := iv_ps.instantiate()
	add_child(iv)
	await _wait_frames(10)
	if iv.has_method("configure_warmup_preview"):
		iv.call("configure_warmup_preview")
	await _wait_frames(16)
	await _save_shot("v9_pre_partida.png")

	iv.queue_free()
	await _wait_frames(4)
	get_tree().quit(0)
