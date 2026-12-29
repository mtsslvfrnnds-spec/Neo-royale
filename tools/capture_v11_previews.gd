extends Node

const OUT_DIR := "res://previews/"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	call_deferred("_run_captures")


func _wait_frames(n: int = 8) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _save_shot(filename: String) -> void:
	await _wait_frames(6)
	var img := get_viewport().get_texture().get_image()
	if img != null:
		var abs_path := ProjectSettings.globalize_path(OUT_DIR + filename)
		var err := img.save_png(abs_path)
		print("[CAPTURE_V11] ", filename, " -> err=", err, " size=", img.get_width(), "x", img.get_height())


func _run_captures() -> void:
	# 1. Lobby with Fortnite polish, Solo/Ranqueada Duo toggle & Amigos button
	if GameState != null:
		GameState.set_match_mode("duo_ranked")
	var lobby_ps := load("res://scenes/lobby/lobby.tscn") as PackedScene
	var lobby := lobby_ps.instantiate()
	add_child(lobby)
	await _wait_frames(12)
	await _save_shot("v11_lobby_duo_friends.png")

	# 2. Friends Modal (Friend Code, add friend, requests, Duo party)
	var fr_modal = lobby.call("open_scene", "friends")
	if fr_modal != null and fr_modal.has_method("configure_qa_preview"):
		fr_modal.call("configure_qa_preview")
	await _wait_frames(8)
	await _save_shot("v11_friends_modal.png")

	# 3. Shop forward-facing 3D character fix
	var shop = lobby.call("open_scene", "shop")
	await _wait_frames(14)
	await _save_shot("v11_shop_and_hud_fixes.png")

	lobby.queue_free()
	await _wait_frames(6)

	# 4. HUD Editor dedicated screen (no overlap, clean footer)
	var hud_ed_script := load("res://scenes/ui/hud_layout_editor.gd") as GDScript
	var hud_ed := hud_ed_script.new() as Control
	add_child(hud_ed)
	await _wait_frames(10)
	await _save_shot("v11_hud_editor_fix.png")
	hud_ed.queue_free()
	await _wait_frames(6)

	# 5. Ilha Verde: New Fortnite-style Cities (Torres Solares)
	var iv_ps := load("res://scenes/arena/ilha_verde.tscn") as PackedScene
	var iv := iv_ps.instantiate()
	add_child(iv)
	await _wait_frames(10)
	if iv.has_method("configure_cities_preview"):
		iv.call("configure_cities_preview")
	await _wait_frames(12)
	await _save_shot("v11_cities_map.png")

	# 6. Ilha Verde: Real Character Bots + Duo Teammate HUD
	if iv.has_method("configure_duo_bots_preview"):
		iv.call("configure_duo_bots_preview")
	await _wait_frames(12)
	await _save_shot("v11_character_bots_duo.png")

	iv.queue_free()
	await _wait_frames(4)
	print("[CAPTURE_V11] ALL_DONE")
	get_tree().quit(0)
