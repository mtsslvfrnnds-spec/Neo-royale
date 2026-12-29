extends Node

var _failures: Array[String] = []


func _assert_ok(cond: bool, msg: String) -> void:
	if cond:
		print("[QA OK] ", msg)
	else:
		_failures.append(msg)
		push_error("[QA FAIL] " + msg)
		print("[QA FAIL] ", msg)


func _ready() -> void:
	await get_tree().process_frame
	await _test_inventory_persistence()
	await _test_lobby_modals_and_3d()
	await _test_ilha_verde_full_loop()

	if _failures.is_empty():
		print("QA_V6_ALL_PASSED")
		get_tree().quit(0)
	else:
		print("QA_V6_FAILED count=", _failures.size())
		get_tree().quit(1)


func _test_inventory_persistence() -> void:
	print("--- 1. INVENTORY PERSISTENCE ---")
	var inv := get_node_or_null("/root/InventoryManager")
	_assert_ok(inv != null, "InventoryManager autoload exists")
	if inv == null:
		return
	var orig_coins := int(inv.get("coins"))
	inv.set("coins", 99999)
	for item_id in ["char_nyx", "jetpack_eclipse_nova", "weapon_supernova"]:
		if not bool(inv.call("is_owned", item_id)):
			var res: Dictionary = inv.call("purchase_catalog_item", item_id)
			_assert_ok(bool(res.get("ok", false)), "Purchase " + item_id)
		_assert_ok(bool(inv.call("is_owned", item_id)), "Owned " + item_id)
	inv.call("equip_slot", "character", "char_nyx")
	inv.call("equip_slot", "jetpack_skin", "jetpack_eclipse_nova")
	inv.call("equip_slot", "weapon_skin", "weapon_supernova")
	inv.call("save_inventory")
	inv.call("load_inventory")
	_assert_ok(str(inv.call("get_equipped_character_id")) == "char_nyx", "Persist char_nyx")
	_assert_ok(str(inv.call("get_equipped_jetpack_skin_id")) == "jetpack_eclipse_nova", "Persist jetpack_eclipse_nova")
	_assert_ok(str(inv.call("get_equipped", "weapon_skin")) == "weapon_supernova", "Persist weapon_supernova")
	inv.set("coins", maxi(orig_coins, 5000))
	inv.call("save_inventory")


func _test_lobby_modals_and_3d() -> void:
	print("--- 2. LOBBY MODALS & LIVE 3D ACCESSORIES ---")
	var inv := get_node_or_null("/root/InventoryManager")
	var lobby_ps := load("res://scenes/lobby/lobby.tscn") as PackedScene
	_assert_ok(lobby_ps != null, "Load lobby.tscn")
	var lobby := lobby_ps.instantiate()
	add_child(lobby)
	await get_tree().process_frame
	await get_tree().process_frame

	# Switch through all 4 characters & check V6SkinAccessory nodes
	for cid in ["char_ayla", "char_kira", "char_sora", "char_nyx"]:
		if inv != null:
			inv.call("equip_slot", "character", cid)
		await get_tree().process_frame
		var found_acc := lobby.find_child("V6SkinAccessory_Head", true, false)
		_assert_ok(found_acc != null, "Lobby 3D V6SkinAccessory_Head attached for " + cid)

	# Switch jetpacks & check V6JetpackAddon
	for jid in ["jetpack_onda_ciano", "jetpack_valkiria", "jetpack_eclipse_nova"]:
		if inv != null:
			if not bool(inv.call("is_owned", jid)):
				inv.call("purchase_catalog_item", jid)
			inv.call("equip_slot", "jetpack_skin", jid)
		await get_tree().process_frame
		var addon := lobby.find_child("V6JetpackAddon", true, false)
		_assert_ok(addon != null, "Lobby 3D V6JetpackAddon attached for " + jid)

	# Open and close ALL modals
	var modal_keys := ["characters", "shop", "inventory", "battle_pass", "profile", "settings", "mode_selector", "missions"]
	for mk in modal_keys:
		lobby.call("open_scene", mk)
		await get_tree().process_frame
		var active_m: Node = lobby.get("_active_modal")
		_assert_ok(active_m != null and is_instance_valid(active_m), "Lobby opened modal: " + mk)
		if active_m != null and active_m.has_method("_on_close_pressed"):
			active_m.call("_on_close_pressed")
		elif lobby.has_method("_close_active_modal"):
			lobby.call("_close_active_modal")
		await get_tree().process_frame
		await get_tree().process_frame

	var modal_host: Control = lobby.get("_modal_host")
	_assert_ok(modal_host != null and modal_host.get_child_count() == 0, "Lobby modal_host has 0 leaked children")

	remove_child(lobby)
	lobby.queue_free()
	await get_tree().process_frame


func _test_ilha_verde_full_loop() -> void:
	print("--- 3. ILHA VERDE GAMEPLAY + 4 UNIQUE ABILITIES ---")
	var inv := get_node_or_null("/root/InventoryManager")
	if inv != null:
		inv.call("equip_slot", "character", "char_nyx")
		inv.call("equip_slot", "jetpack_skin", "jetpack_eclipse_nova")
		inv.call("equip_slot", "weapon_skin", "weapon_supernova")

	var arena_ps := load("res://scenes/arena/ilha_verde.tscn") as PackedScene
	_assert_ok(arena_ps != null, "Load ilha_verde.tscn")
	var arena := arena_ps.instantiate()
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	var player: CharacterBody3D = arena.get("player")
	_assert_ok(player != null, "Ilha Verde player spawned")
	_assert_ok(player.find_child("V6SkinAccessory_Head", true, false) != null, "Arena player has 3D accessory")
	_assert_ok(player.find_child("V6JetpackAddon", true, false) != null, "Arena player has Jetpack 3D addon")

	# Unlock drop control to test ground movement + combat + abilities
	if arena.get("drop_ship_system") != null:
		arena.get("drop_ship_system").call("force_land_now") if arena.get("drop_ship_system").has_method("force_land_now") else null
	player.call("set_drop_control_locked", false)
	await get_tree().process_frame

	# Slide, Jetpack, Weapon Switch
	player.call("trigger_jetpack")
	player.call("trigger_roll")
	player.call("fire_active_weapon", true)

	# Test all 4 unique abilities
	# 1. Nyx Eclipse active (invuln + dmg buff) & kill passive
	player.set("_equipped_char_id", "char_nyx")
	player.set("unique_ability_cooldown", 0.0)
	_assert_ok(bool(player.call("trigger_unique_ability")), "Nyx Salto Eclipse triggered")
	_assert_ok(float(player.call("get_damage_multiplier")) > 1.1, "Nyx +15% damage buff active")
	var hp_before := int(player.get("hp"))
	player.call("take_damage", 30, false, player.global_position + Vector3(5, 0, 0))
	_assert_ok(int(player.get("hp")) == hp_before, "Nyx 0.6s invulnerability blocked damage")
	player.set("_nyx_invuln_timer", 0.0)
	player.call("take_damage", 40, true, player.global_position + Vector3(5, 0, 0))
	var hp_after_hit := int(player.get("hp"))
	player.call("on_enemy_eliminated")
	_assert_ok(int(player.get("hp")) > hp_after_hit, "Nyx kill passive restored HP")

	# 2. Ayla active (Sprint Turbo +1 jetpack)
	player.set("_equipped_char_id", "char_ayla")
	player.set("unique_ability_cooldown", 0.0)
	player.set("jetpack_charges", 0)
	_assert_ok(bool(player.call("trigger_unique_ability")), "Ayla Sprint Turbo triggered")
	_assert_ok(int(player.get("jetpack_charges")) == 1, "Ayla Sprint Turbo restored 1 jetpack charge")

	# 3. Kira active (Pulso Radar)
	player.set("_equipped_char_id", "char_kira")
	player.set("unique_ability_cooldown", 0.0)
	var bm = arena.get("bot_manager")
	if bm != null:
		bm.call("spawn_bot_at", player.global_position + Vector3(12, 0, 0), "QA_Bot_Radar", player.global_position)
	_assert_ok(bool(player.call("trigger_unique_ability")), "Kira Pulso Radar triggered")
	if bm != null and bm.has_method("get_radar_revealed_positions"):
		var rev: Array = bm.call("get_radar_revealed_positions")
		_assert_ok(rev.size() >= 1, "Kira Pulso Radar revealed nearby bot (" + str(rev.size()) + ")")

	# 4. Sora active (Escudo Solar +45 shield)
	player.set("_equipped_char_id", "char_sora")
	player.set("unique_ability_cooldown", 0.0)
	player.set("shield", 20.0)
	_assert_ok(bool(player.call("trigger_unique_ability")), "Sora Escudo Solar triggered")
	_assert_ok(float(player.get("shield")) >= 64.9, "Sora Escudo Solar granted +45 shield")

	# Tactical Map + Quick Backpack open/close
	var tmap = arena.get("tactical_map_overlay")
	if tmap != null and tmap.has_method("toggle_map"):
		tmap.call("toggle_map")
		await get_tree().process_frame
		_assert_ok(tmap.visible, "Tactical map opened")
		tmap.call("toggle_map")
	var qbp = arena.get("quick_backpack")
	if qbp != null and qbp.has_method("toggle_backpack"):
		qbp.call("toggle_backpack")
		await get_tree().process_frame
		_assert_ok(qbp.visible, "Quick backpack opened")
		qbp.call("toggle_backpack")

	# MobileTouchHUD ability button exists
	var mhud = arena.get("mobile_touch_hud")
	_assert_ok(mhud != null and mhud.get("ability_btn") != null, "MobileTouchHUD has circular ability_btn")

	remove_child(arena)
	arena.queue_free()
	await get_tree().process_frame
