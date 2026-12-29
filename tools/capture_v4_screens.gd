extends Node

func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _save_shot(out_path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(out_path)
		print("SAVED_SHOT: ", out_path)


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	if GraphicsSettings:
		GraphicsSettings.set_option("show_fps", false, false, true)
	await _wait_frames(3)

	# 1. Ilha Verde with Tactical HUD (TacticalCompass + KillStreakBanner + Mobile HUD + Backpack button)
	var ilha := (load("res://scenes/arena/ilha_verde.tscn") as PackedScene).instantiate()
	add_child(ilha)
	await _wait_frames(8)
	if ilha.has_method("configure_mobile_touch_preview"):
		ilha.call("configure_mobile_touch_preview")
	if ilha.get("kill_streak_banner") != null:
		ilha.get("kill_streak_banner").call("trigger_kill", 2, "Vex77")
	if ilha.get("damage_dir_hud") != null and ilha.get("player") != null:
		var ppos: Vector3 = ilha.get("player").global_position
		ilha.get("damage_dir_hud").call("add_damage_direction", ppos + Vector3(14.0, 0.0, -8.0))
	await _wait_frames(6)
	await _save_shot("/workspace/neo-royale-godot/previews/v4_arena_tactical_hud.png")

	# 2. Expanded Tactical Map Overlay with 12 POIs, Safe Zone & Cyan Waypoint
	if ilha.get("tactical_map_overlay") != null:
		var tmap = ilha.get("tactical_map_overlay")
		tmap.call("open_map")
		tmap.call("set_waypoint", true, Vector2(195.0, -240.0))
	await _wait_frames(6)
	await _save_shot("/workspace/neo-royale-godot/previews/v4_tactical_map.png")

	ilha.queue_free()
	await _wait_frames(4)

	# 3. Battle Pass (Levels 1-20)
	var bp := (load("res://scenes/ui/battle_pass_screen.tscn") as PackedScene).instantiate()
	add_child(bp)
	await _wait_frames(6)
	await _save_shot("/workspace/neo-royale-godot/previews/v4_battle_pass_profile.png")
	bp.queue_free()
	await _wait_frames(4)

	# 4. Settings Modal on Controles & Sensibilidade Tab
	var settings := (load("res://scenes/ui/settings_modal.tscn") as PackedScene).instantiate()
	add_child(settings)
	await _wait_frames(4)
	if settings.has_method("select_tab"):
		settings.call("select_tab", "controles")
	await _wait_frames(6)
	await _save_shot("/workspace/neo-royale-godot/previews/v4_settings_controls.png")
	settings.queue_free()
	await _wait_frames(2)

	print("ALL_V4_SHOTS_DONE")
	get_tree().quit(0)
