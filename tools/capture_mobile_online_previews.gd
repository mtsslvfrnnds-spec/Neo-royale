extends Node


func _ready() -> void:
	var out_dir := "/workspace/neo-royale-godot/previews"
	if GraphicsSettings:
		GraphicsSettings.apply_preset("Alto", false, true)
		GraphicsSettings.set_option("show_fps", false, false, true)

	# 1. Capture mobile_touch_hud.png (Jade on Ilha Verde with Android Mobile Touch Controls active)
	var ilha := (load("res://scenes/arena/ilha_verde.tscn") as PackedScene).instantiate()
	add_child(ilha)
	await _wait_frames(3)
	ilha.call("configure_mobile_touch_preview")
	await _wait_frames(4)
	var mth := ilha.find_child("MobileTouchHUD", true, false) as Control
	if mth:
		print("MTH rect=", mth.get_rect(), " vis=", mth.visible, " parent_rect=", (mth.get_parent() as Control).get_rect())
		var st := mth.find_child("VirtualThumbstick", true, false) as Control
		var fb := mth.find_child("TouchFireButton", true, false) as Control
		print("STICK rect=", st.get_rect() if st else "null", " FIRE rect=", fb.get_rect() if fb else "null")
	await _save_vp(out_dir + "/mobile_touch_hud.png")

	remove_child(ilha)
	ilha.free()
	await _wait_frames(2)

	# 2. Capture maintenance_mode.png (Lobby displaying classic JOGO EM MANUTENÇÃO lock overlay)
	var lobby := (load("res://scenes/lobby/lobby.tscn") as PackedScene).instantiate()
	add_child(lobby)
	await _wait_frames(3)
	GameState.set_maintenance(
		true,
		"Servidores em manutenção programada para atualização da Temporada 05 (Ilha Verde, Ranqueada e Balanceamento de Armas).",
		"19:30 BRT (~30 minutos)"
	)
	await _wait_frames(4)
	await _save_vp(out_dir + "/maintenance_mode.png")

	GameState.set_maintenance(false)
	remove_child(lobby)
	lobby.free()
	if OnlineClient != null and OnlineClient.has_method("shutdown_requests"):
		OnlineClient.shutdown_requests()
	await _wait_frames(2)
	print("CAPTURE_MOBILE_ONLINE_PREVIEWS_DONE")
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
