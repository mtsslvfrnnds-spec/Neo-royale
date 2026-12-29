extends Node

const OUT_DIR := "/workspace/neo-royale-godot/previews"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	call_deferred("_run_captures")


func _wait_frames(count: int = 8) -> void:
	for _i in range(count):
		await get_tree().process_frame


func _save_vp(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		var path := OUT_DIR + "/" + filename
		img.save_png(path)
		print("SAVED: ", path)


func _run_captures() -> void:
	if GameState != null:
		GameState.set_logged_in_account("Matheus_NOVA", "NR-7K2M", "demo_token", false, true)

	# 1. Lobby with Duo Friend 3D Character on the second pad
	var lobby_ps := load("res://scenes/lobby/lobby.tscn") as PackedScene
	var lobby := lobby_ps.instantiate()
	add_child(lobby)
	await _wait_frames(12)
	if lobby.has_method("set_demo_duo_partner"):
		lobby.call("set_demo_duo_partner", {
			"id": "demo_partner_1",
			"nickname": "KiraNeon_Pro",
			"char_id": "char_kira_neon",
			"rank_name": "Ouro",
			"rank_points": 960,
			"ready": true,
			"friend_code": "NR-5X8B",
		})
	await _wait_frames(16)
	await _save_vp("v12_lobby_duo_pad.png")

	# 2. Login / Register Screen (over Lobby background)
	var login_inst: Node = lobby.call("open_login_screen", false)
	await _wait_frames(6)
	if login_inst != null and login_inst.has_method("configure_qa_preview"):
		login_inst.call("configure_qa_preview", "register")
	await _wait_frames(8)
	await _save_vp("v12_login_screen.png")

	# 3. Custom Rooms Modal showing Arena X1 map option + Spectator option
	var rooms_inst: Node = lobby.call("open_scene", "rooms")
	await _wait_frames(6)
	if rooms_inst != null and rooms_inst.has_method("configure_preview_browser"):
		rooms_inst.call("configure_preview_browser", [
			{"code": "X1-8842", "name": "X1 dos Primos (Arena X1)", "mode": "Solo", "map": "arena_x1", "players_count": 2, "max_players": 2, "status": "waiting"},
			{"code": "BR-4920", "name": "Ilha Verde Ranqueada", "mode": "Squad", "map": "ilha_verde", "players_count": 6, "max_players": 16, "status": "waiting"},
		])
	# Select Arena X1 button so it's highlighted in gold
	if rooms_inst != null:
		var x1_btn := rooms_inst.find_child("MapBtn_arena_x1", true, false) as Button
		if x1_btn != null:
			x1_btn.pressed.emit()
		var spec_cb := rooms_inst.find_child("HostSpectatorCheck", true, false) as CheckButton
		if spec_cb != null:
			spec_cb.button_pressed = true
	await _wait_frames(8)
	await _save_vp("v12_rooms_spectator_x1.png")

	print("ALL_V12_PREVIEWS_DONE")
	get_tree().quit(0)
