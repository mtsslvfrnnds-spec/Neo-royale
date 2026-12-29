extends Node

const HudLayoutEditorScript := preload("res://scenes/ui/hud_layout_editor.gd")

func _ready() -> void:
	await get_tree().process_frame
	await get_tree().process_frame

	# 1. v10_hud_editor.png — Dedicated full-screen HUD Layout Editor with drawn PNG icons & 70%-220% slider
	var ed := HudLayoutEditorScript.new() as Control
	add_child(ed)
	await _wait_frames(5)
	var sl := ed.find_child("TokenScaleSlider", true, false) as HSlider
	if sl != null:
		sl.value = 165.0
	await _wait_frames(4)
	await _save_shot("res://previews/v10_hud_editor.png")
	remove_child(ed)
	ed.free()
	await _wait_frames(2)

	# 2. v10_settings_fov_gyro.png — SettingsModal on Controles & Rede tab showing FOV (60-105) + Gyroscope
	var sm := (load("res://scenes/ui/settings_modal.tscn") as PackedScene).instantiate() as Control
	add_child(sm)
	await _wait_frames(4)
	if sm.has_method("select_tab"):
		sm.call("select_tab", "controles")
	await _wait_frames(4)
	# Scroll slightly down so FOV + Gyroscope + HUD scale are all prominently framed
	var sc := sm.find_child("ScrollContainer", true, false) as ScrollContainer
	if sc == null:
		for ch in sm.find_children("*", "ScrollContainer", true, false):
			if (ch as Control).is_visible_in_tree():
				sc = ch as ScrollContainer
				break
	if sc != null:
		sc.scroll_vertical = 220
	await _wait_frames(4)
	await _save_shot("res://previews/v10_settings_fov_gyro.png")
	remove_child(sm)
	sm.free()
	await _wait_frames(2)

	# 3. v10_parachute_unarmed.png — Ilha Verde with Heroina animated in parachute, 100% UNARMED (empty slots, empty hands)
	var ilha := (load("res://scenes/arena/ilha_verde.tscn") as PackedScene).instantiate()
	add_child(ilha)
	await _wait_frames(6)
	var ds := ilha.get_node_or_null("DropShipSystem")
	var player := ilha.get_node_or_null("JadePlayer")
	if player != null and player.has_method("clear_all_weapons"):
		player.call("clear_all_weapons")
	if ds != null and ds.has_method("configure_parachute_preview"):
		ds.call("configure_parachute_preview")
	# Hide warmup banner if visible
	var wu := ilha.find_child("WarmupBanner", true, false) as Control
	if wu != null:
		wu.visible = false
	if player != null and player.has_method("force_drop_animation"):
		player.call("force_drop_animation", "Jetpack_Hover")
	# Advance animation a few frames so Heroina is mid-hover pose in parachute
	await _wait_frames(18)
	await _save_shot("res://previews/v10_parachute_unarmed.png")
	remove_child(ilha)
	ilha.free()

	if SoundManager.has_method("shutdown_audio"):
		SoundManager.shutdown_audio()
	if OnlineClient != null and OnlineClient.has_method("shutdown_requests"):
		OnlineClient.shutdown_requests()
	await _wait_frames(4)
	print("ALL_V10_SHOTS_CAPTURED")
	get_tree().quit(0)


func _wait_frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame


func _save_shot(res_path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		img.save_png(abs_path)
		print("SAVED: ", abs_path)
