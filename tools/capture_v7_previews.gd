extends Node

const OUT_DIR := "res://previews/"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	call_deferred("_run_captures")


func _wait_frames(n: int = 8) -> void:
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
	# 1. Lobby — conferir os pés da Heroína plantados no pedestal central
	var lob_ps := load("res://scenes/lobby/lobby.tscn") as PackedScene
	var lob := lob_ps.instantiate()
	add_child(lob)
	await _wait_frames(18)
	await _save_shot("v7_lobby_pes_chao.png")

	# 2. Configurações — seletor 30 / 60 / 90 / Ilimitado FPS + botão Personalizar HUD
	var sm_ps := load("res://scenes/ui/settings_modal.tscn") as PackedScene
	var sm := sm_ps.instantiate()
	lob.add_child(sm)
	await _wait_frames(6)
	# Mostra aba Gráficos (com 30/60/90/Ilimitado) e depois Controls? Melhor:
	# No screenshot de config_90fps, garantimos que 90 FPS esteja selecionado e visível!
	if GraphicsSettings != null:
		GraphicsSettings.set_option("max_fps", 90, false, true)
	if sm.has_method("_sync_graphics_from_autoload"):
		sm.call("_sync_graphics_from_autoload")
	await _wait_frames(8)
	await _save_shot("v7_config_90fps.png")
	lob.queue_free()
	await _wait_frames(4)

	# 3. Ilha Verde — Arma visível na mão direita (AR-24 Neo) + novo visual vibrante Farlight 84
	var iv_ps := load("res://scenes/arena/ilha_verde.tscn") as PackedScene
	var iv := iv_ps.instantiate()
	add_child(iv)
	await _wait_frames(12)
	var ds := iv.get_node_or_null("DropShipSystem")
	if ds != null and ds.has_method("skip_drop_to_ground"):
		ds.call("skip_drop_to_ground", Vector3(24.0, 16.0, -32.0))
	if iv.has_method("set_mobile_touch_enabled"):
		iv.call("set_mobile_touch_enabled", true)
	var player := iv.get_node_or_null("JadePlayer") as CharacterBody3D
	if player != null:
		# Garantir AR-24 Neo equipada na mão direita e câmera em 3/4 mostrando bem a arma + água/terreno/céu!
		if player.get("is_weapon_holstered"):
			player.call("switch_weapon", 0)
		player.set("_combat_stance_timer", 5.0)
		player.call("_play_anim", "Rifle_Idle", true)
		var vroot := player.get_node_or_null("VisualRoot") as Node3D
		var cpiv := player.get_node_or_null("CameraPivot") as Node3D
		var sarm := player.get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D
		if vroot != null and cpiv != null:
			vroot.rotation.y = deg_to_rad(135.0)
			cpiv.rotation.y = deg_to_rad(-18.0)
			cpiv.rotation.x = deg_to_rad(-6.0)
		if sarm != null:
			sarm.spring_length = 2.45
	await _wait_frames(16)
	await _save_shot("v7_arma_visivel_mao.png")

	# 4. Ilha Verde — Após clicar de novo no slot 0: arma guardada (mãos vazias) + correndo livre!
	if player != null:
		player.call("switch_weapon", 0) # Toggle -> guarda a arma!
		player.call("_play_anim", "Sprint", true)
		var sarm2 := player.get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D
		if sarm2 != null:
			sarm2.spring_length = 3.2
	await _wait_frames(14)
	await _save_shot("v7_desarmada_sprint.png")

	# 5. Editor de HUD Mobile Arrastável aberto sobre a Ilha Verde com botão selecionado
	if iv.has_method("open_hud_layout_editor"):
		var ed: Variant = iv.call("open_hud_layout_editor")
		await _wait_frames(8)
		if ed != null and ed.has_method("select_button"):
			ed.call("select_button", "TouchFireButton")
	await _wait_frames(10)
	await _save_shot("v7_editor_hud.png")

	iv.queue_free()
	await _wait_frames(4)
	get_tree().quit(0)
