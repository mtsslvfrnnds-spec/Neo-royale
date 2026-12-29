extends Node

const OUT_DIR := "/workspace/neo-royale-godot/previews/"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	await get_tree().process_frame
	await get_tree().process_frame

	var inv := get_node_or_null("/root/InventoryManager")
	if inv != null:
		inv.set("coins", 8500)
		for id in ["char_nyx", "jetpack_eclipse_nova", "weapon_supernova"]:
			if not bool(inv.call("is_owned", id)):
				inv.call("purchase_catalog_item", id)
		inv.call("equip_slot", "character", "char_nyx")
		inv.call("equip_slot", "jetpack_skin", "jetpack_eclipse_nova")
		inv.call("equip_slot", "weapon_skin", "weapon_supernova")

	# 1. Lobby 3D with Nyx Eclipse + Jetpack Eclipse Nova
	var lobby := (load("res://scenes/lobby/lobby.tscn") as PackedScene).instantiate()
	add_child(lobby)
	await _wait_frames(8)
	await _snap("v6_lobby_nyx_eclipse.png")

	# 2. Characters Screen (4 unique 3D portraits + abilities)
	lobby.call("open_scene", "characters")
	await _wait_frames(6)
	await _snap("v6_personagens_3d_unicos.png")

	# 3. Shop Screen (3D cards)
	lobby.call("open_scene", "shop")
	await _wait_frames(6)
	await _snap("v6_loja_3d_cards.png")

	remove_child(lobby)
	lobby.queue_free()
	await _wait_frames(3)

	# 4. Ilha Verde Gameplay with Nyx Eclipse + Weapon Supernova + Clean HUD + Unique Ability button
	if GraphicsSettings != null:
		GraphicsSettings.touch_controls_enabled = true
	var arena := (load("res://scenes/arena/ilha_verde.tscn") as PackedScene).instantiate()
	add_child(arena)
	await _wait_frames(8)

	# Put player cleanly on the ground with weapon out and HUD visible
	var ds = arena.get("drop_ship_system")
	if ds != null and ds.has_method("skip_drop_to_ground"):
		ds.call("skip_drop_to_ground", Vector3(18.0, 2.2, 26.0))
	var player = arena.get("player")
	if player != null:
		player.call("set_drop_control_locked", false)
		if player.has_method("_emit_hud"):
			player.call("_emit_hud")
	var mhud = arena.get("mobile_touch_hud")
	if mhud != null:
		mhud.visible = true
	await _wait_frames(8)
	await _snap("v6_arena_gameplay.png")

	remove_child(arena)
	arena.queue_free()
	await _wait_frames(2)
	print("ALL_4_V6_SCREENSHOTS_CAPTURED")
	get_tree().quit(0)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _snap(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(OUT_DIR + filename)
	print("SNAP ", filename, " err=", err, " size=", img.get_width(), "x", img.get_height())
