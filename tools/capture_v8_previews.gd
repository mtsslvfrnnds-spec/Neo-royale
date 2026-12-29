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
	var iv_ps := load("res://scenes/arena/ilha_verde.tscn") as PackedScene
	var iv := iv_ps.instantiate()
	add_child(iv)
	await _wait_frames(12)

	var ds := iv.get_node_or_null("DropShipSystem")
	var ls := iv.get_node_or_null("LootSystem")
	var px := -12.0
	var pz := -24.0
	var py := float(ls.call("get_terrain_height", px, pz)) if (ls != null and ls.has_method("get_terrain_height")) else 6.2
	if ds != null and ds.has_method("skip_drop_to_ground"):
		ds.call("skip_drop_to_ground", Vector3(px, py + 0.08, pz))
	if iv.has_method("set_mobile_touch_enabled"):
		iv.call("set_mobile_touch_enabled", true)

	var phase_p := iv.find_child("PhaseAlertPanel", true, false) as Control
	if phase_p != null:
		phase_p.visible = false

	var player := iv.get_node_or_null("JadePlayer") as CharacterBody3D
	var rpm := iv.get_node_or_null("RemotePlayerManager")
	if player != null:
		player.global_position = Vector3(px, py + 0.08, pz)
		player.velocity = Vector3.ZERO
		if player.get("is_weapon_holstered"):
			player.call("switch_weapon", 0)
		player.call("_play_anim", "Rifle_Idle", true)
		var vroot := player.get_node_or_null("VisualRoot") as Node3D
		var cpiv := player.get_node_or_null("CameraPivot") as Node3D
		if vroot != null:
			vroot.rotation.y = 0.0
		if cpiv != null:
			cpiv.rotation = Vector3(deg_to_rad(-8.0), 0.0, 0.0)

	if rpm != null and rpm.has_method("spawn_preview_remote_player"):
		var r1_x := px + 2.2
		var r1_z := pz - 5.8
		var r1_y := float(ls.call("get_terrain_height", r1_x, r1_z)) if (ls != null and ls.has_method("get_terrain_height")) else py
		rpm.call("spawn_preview_remote_player", "primo_02", "PrimoLucas", "char_kira", "jetpack_onda_ciano", Vector3(r1_x, r1_y + 0.05, r1_z), deg_to_rad(165.0), 86.0, 42.0)

		var r2_x := px - 2.6
		var r2_z := pz - 7.4
		var r2_y := float(ls.call("get_terrain_height", r2_x, r2_z)) if (ls != null and ls.has_method("get_terrain_height")) else py
		rpm.call("spawn_preview_remote_player", "primo_03", "PrimoMatheus", "char_nyx", "jetpack_eclipse_nova", Vector3(r2_x, r2_y + 0.05, r2_z), deg_to_rad(-155.0), 100.0, 50.0)

	if iv.has_method("_push_kill_feed"):
		iv.call("_push_kill_feed", "🌐 PARTIDA MULTIPLAYER • SALA NR4821 (4 JOG.)", true)
		iv.call("_push_kill_feed", "★ PrimoLucas eliminou Bot_Vex77 [AR-24 Neo]", false)

	await _wait_frames(18)
	await _save_shot("v8_multiplayer_arena.png")
	get_tree().quit()
