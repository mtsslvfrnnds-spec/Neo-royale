extends Node

func _ready() -> void:
	get_viewport().size = Vector2i(1280, 720)
	await get_tree().process_frame
	await get_tree().process_frame

	# 1. Ilha Verde Official Clean HUD v5
	var ilha := (load("res://scenes/arena/ilha_verde.tscn") as PackedScene).instantiate()
	add_child(ilha)
	for i in range(6):
		await get_tree().process_frame
	if ilha.has_method("configure_mobile_touch_preview"):
		ilha.call("configure_mobile_touch_preview")
	for i in range(4):
		await get_tree().process_frame
	await _save_shot("res://previews/v5_hud_oficial.png")
	ilha.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

	# 2. Lobby + Personagens (4 personagens com raridades)
	var lobby := (load("res://scenes/lobby/lobby.tscn") as PackedScene).instantiate()
	add_child(lobby)
	for i in range(6):
		await get_tree().process_frame

	var chars := (load("res://scenes/ui/characters_screen.tscn") as PackedScene).instantiate()
	lobby.add_child(chars)
	for i in range(4):
		await get_tree().process_frame
	await _save_shot("res://previews/v5_personagens_raridades.png")
	chars.queue_free()
	await get_tree().process_frame

	# 3. Loja com itens e raridades
	var shop := (load("res://scenes/ui/shop_screen.tscn") as PackedScene).instantiate()
	lobby.add_child(shop)
	for i in range(4):
		await get_tree().process_frame
	await _save_shot("res://previews/v5_loja_itens_raridades.png")
	shop.queue_free()
	await get_tree().process_frame

	# 4. Passe de Batalha Sci-Fi Glassmorphism
	var bp := (load("res://scenes/ui/battle_pass_screen.tscn") as PackedScene).instantiate()
	lobby.add_child(bp)
	for i in range(4):
		await get_tree().process_frame
	await _save_shot("res://previews/v5_passe_scifi.png")
	bp.queue_free()
	lobby.queue_free()

	print("V5_PREVIEWS_DONE")
	get_tree().quit(0)


func _save_shot(res_path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var abs_path := ProjectSettings.globalize_path(res_path)
	img.save_png(abs_path)
	print("SAVED:", abs_path)
