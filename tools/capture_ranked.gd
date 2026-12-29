extends Node

func _ready() -> void:
	get_viewport().size = Vector2i(1280, 720)
	var out_dir := "/workspace/neo-royale-godot/previews"
	DirAccess.make_dir_recursive_absolute(out_dir)

	# 1. Capture ranked_hub.png (Lobby with Central Ranqueada modal open)
	var lobby := (load("res://scenes/lobby/lobby.tscn") as PackedScene).instantiate()
	add_child(lobby)
	lobby.call("open_scene", "ranked", "ladder")
	await _wait_frames(8)
	await _save_vp(out_dir + "/ranked_hub.png")
	remove_child(lobby)
	lobby.free()
	await _wait_frames(2)

	# 2. Capture ranked_hud_safezone.png (Ilha Verde 1600m with Next Safe Zone + Phase Alert + Alive/Kill Feed HUD)
	var ilha := (load("res://scenes/arena/ilha_verde.tscn") as PackedScene).instantiate()
	add_child(ilha)
	await _wait_frames(6)
	ilha.call("configure_qa_preview")
	await _wait_frames(8)
	await _save_vp(out_dir + "/ranked_hud_safezone.png")
	remove_child(ilha)
	ilha.free()
	await _wait_frames(2)

	# 3. Capture ranked_victory_mvp.png (Valorant-style Victory #1 MVP + RP breakdown + Ouro -> Diamante Promotion)
	GameState.last_match_report = {
		"placement": 1,
		"total_players": 40,
		"kills": 7,
		"damage": 1180,
		"survival_sec": 745,
		"is_mvp": true,
		"map_name": "Ilha Verde",
		"mode": "MODO CLÁSSICO - RANQUEADA",
		"hero": "Jade",
		"points_before": 285,
		"points_after": 438,
		"rp_delta": 153,
		"tier_before_id": "ouro",
		"tier_before_name": "Ouro",
		"tier_after_id": "diamante",
		"tier_after_name": "Diamante",
		"placement_rp": 65,
		"kill_rp": 70,
		"damage_rp": 7,
		"survival_rp": 15,
		"mvp_rp": 12,
		"entry_cost": -16,
		"promoted": true,
		"demoted": false,
		"shield_used": false,
		"shields_remaining": 1,
	}
	var vic := (load("res://scenes/ui/victory_screen.tscn") as PackedScene).instantiate()
	add_child(vic)
	await _wait_frames(4)
	vic.call("finish_animation_immediately")
	await _wait_frames(6)
	await _save_vp(out_dir + "/ranked_victory_mvp.png")
	remove_child(vic)
	vic.free()

	print("CAPTURE_RANKED_DONE")
	get_tree().quit(0)


func _wait_frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame


func _save_vp(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(path)
		print("SAVED: ", path, " ", img.get_width(), "x", img.get_height())
