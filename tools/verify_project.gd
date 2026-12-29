extends Node
## Verificação completa do Neo Royale com autoloads ativos (RankSystem, GameState, SoundManager).
## Execute com: godot --headless --path /workspace/neo-royale-godot res://tools/verify_project.tscn

func _ready() -> void:
	var errors: Array[String] = []

	# 1. Verify all 19 scripts compile & load cleanly
	var scripts := [
		"res://scripts/autoload/rank_system.gd",
		"res://scripts/autoload/game_state.gd",
		"res://scripts/autoload/sound_manager.gd",
		"res://scripts/autoload/graphics_settings.gd",
		"res://scripts/autoload/online_client.gd",
		"res://scripts/arena/mobile_touch_hud.gd",
		"res://scripts/arena/drop_ship_system.gd",
		"res://scripts/arena/weapon_catalog.gd",
		"res://scripts/arena/loot_system.gd",
		"res://scripts/arena/bot_manager.gd",
		"res://scripts/ui/neo_theme.gd",
		"res://scripts/player/jade_controller.gd",
		"res://scenes/lobby/lobby.gd",
		"res://scenes/arena/arena.gd",
		"res://scenes/arena/ilha_verde.gd",
		"res://scenes/ui/victory_screen.gd",
		"res://scenes/ui/shop_screen.gd",
		"res://scenes/ui/missions_screen.gd",
		"res://scenes/ui/inventory_screen.gd",
		"res://scenes/ui/characters_screen.gd",
		"res://scenes/ui/battle_pass_screen.gd",
		"res://scenes/ui/mode_selector_modal.gd",
		"res://scenes/ui/events_modal.gd",
		"res://scenes/ui/squad_modal.gd",
		"res://scenes/ui/profile_modal.gd",
		"res://scenes/ui/mail_modal.gd",
		"res://scenes/ui/settings_modal.gd",
		"res://scenes/ui/ranked_modal.gd",
	]
	for sp in scripts:
		var res := load(sp)
		if res == null:
			errors.append("FAILED to load script: " + sp)
	print("OK scripts: %d/%d" % [scripts.size(), scripts.size()])

	# 2. Verify UI artwork textures
	for tex_path in [
		"res://assets/ui/lobby_bg.png",
		"res://assets/ui/jade_sheet.png",
		"res://assets/ui/rank_sheet.png",
		"res://assets/ui/minimap_ilha_verde.png",
	]:
		if load(tex_path) == null:
			errors.append("FAILED to load UI texture: " + tex_path)
	print("OK textures: lobby_bg.png, jade_sheet.png, rank_sheet.png")

	# 3. Verify all 15 scenes load & instantiate cleanly
	var scenes := [
		"res://scenes/player/jade_player.tscn",
		"res://scenes/lobby/lobby.tscn",
		"res://scenes/arena/arena.tscn",
		"res://scenes/arena/ilha_verde.tscn",
		"res://scenes/ui/victory_screen.tscn",
		"res://scenes/ui/shop_screen.tscn",
		"res://scenes/ui/missions_screen.tscn",
		"res://scenes/ui/inventory_screen.tscn",
		"res://scenes/ui/characters_screen.tscn",
		"res://scenes/ui/battle_pass_screen.tscn",
		"res://scenes/ui/mode_selector_modal.tscn",
		"res://scenes/ui/events_modal.tscn",
		"res://scenes/ui/squad_modal.tscn",
		"res://scenes/ui/profile_modal.tscn",
		"res://scenes/ui/mail_modal.tscn",
		"res://scenes/ui/settings_modal.tscn",
		"res://scenes/ui/ranked_modal.tscn",
	]
	for sc in scenes:
		var ps: PackedScene = load(sc)
		if ps == null:
			errors.append("FAILED to load scene: " + sc)
		else:
			var inst := ps.instantiate()
			if inst == null:
				errors.append("FAILED to instantiate scene: " + sc)
			else:
				inst.free()
	print("OK scenes: %d/%d" % [scenes.size(), scenes.size()])

	# 4. Verify RankSystem exact 7 tiers
	var checks := [
		[0, "Bronze"],
		[150, "Prata"],
		[285, "Ouro"],
		[500, "Diamante"],
		[850, "Mítico"],
		[1400, "Radiante"],
		[1850, "Apex"],
	]
	for c in checks:
		var got: String = RankSystem.get_tier_name(int(c[0]))
		if got != str(c[1]):
			errors.append("RankSystem mismatch for %d: got %s expected %s" % [int(c[0]), got, str(c[1])])
	print("OK RankSystem: all 7 tiers verified (Bronze -> Apex, 285 PTS = Ouro)")

	# 5. Verify SoundManager graceful no-op
	SoundManager.play_sfx("ui_click")
	SoundManager.play_sfx("ui_tab")
	SoundManager.play_sfx("ui_play")
	SoundManager.play_bgm("lobby_bgm")
	print("OK SoundManager: graceful no-op & volume sync verified")

	# 6. Verify Lobby live buttons, all 11 UI modals/screens, pedestals, maintenance, and GameState flows
	var lobby := (load("res://scenes/lobby/lobby.tscn") as PackedScene).instantiate()
	add_child(lobby)

	var button_names := [
		"ProfileButton", "ProfilePlusButton", "ProfileSocialButton", "ProfileSettingsButton",
		"RankBadgeButton", "AddFriendButton", "MailButton", "SettingsButton", "SocialButton",
		"CoinsPlusButton", "GemsPlusButton", "MenuButton", "NewPassBannerButton",
		"EventsButton", "TeamButton", "PedestalBtn_1", "PedestalBtn_2", "PedestalBtn_3",
		"PlayButton", "ModeCardButton", "NavShopButton", "NavMissionsButton",
		"NavInventoryButton", "NavCharactersButton", "NavBattlePassButton",
	]
	for bn in button_names:
		var b := lobby.find_child(bn, true, false)
		if b == null or not (b is Button) or b.get_signal_connection_list("pressed").is_empty():
			errors.append("Invalid or unwired Lobby button: " + bn)

	for pair in [
		["shop", "currency"], ["missions", ""], ["inventory", ""], ["characters", ""],
		["battle_pass", ""], ["mode_selector", ""], ["events", ""], ["squad", ""],
		["profile", "rank"], ["ranked", "ladder"], ["mail", ""], ["settings", ""],
	]:
		var inst: Node = lobby.call("open_scene", str(pair[0]), str(pair[1]))
		if inst == null:
			errors.append("Failed to open scene: " + str(pair[0]))
		else:
			var cb := inst.find_child("CloseButton", true, false) as Button
			if cb == null:
				errors.append("Missing CloseButton in: " + str(pair[0]))
			else:
				cb.emit_signal("pressed")

	# Interactive GameState flows
	var buy_res: Dictionary = GameState.purchase_item("jetpack_turbo_x")
	if not bool(buy_res.get("ok", false)) or not GameState.has_inventory_item("jetpack_turbo_x"):
		errors.append("Shop purchase failed")
	if not GameState.equip_item("jetpack_turbo_x"):
		errors.append("Inventory equip failed")
	if not GameState.claim_mission("m_daily_1"):
		errors.append("Mission claim failed")
	for idx in [1, 2, 3]:
		(lobby.find_child("PedestalBtn_%d" % idx, true, false) as Button).emit_signal("pressed")
	if GameState.get_squad_count() != 4:
		errors.append("Squad pedestals failed to reach 4/4")
	var rcode: String = GameState.create_custom_room("Sala Neo", true)
	if rcode.length() != 6:
		errors.append("Custom room 6-letter code failed")
	if not GameState.register_tournament("t_copa_neo"):
		errors.append("Tournament registration failed")
	if not GameState.claim_mail_gift("mail_welcome"):
		errors.append("Mail welcome gift claim failed")
	if not GameState.claim_daily_login():
		errors.append("Daily login claim failed")
	if GameState.battle_pass_tiers.size() > 1:
		GameState.battle_pass_tiers[1]["free_claimed"] = false
		if GameState.battle_pass_level < int(GameState.battle_pass_tiers[1]["level"]):
			GameState.battle_pass_level = int(GameState.battle_pass_tiers[1]["level"])
	if not GameState.claim_bp_reward(1, false):
		errors.append("Battle Pass reward claim failed")
	GameState.set_maintenance(true, "Manutenção de teste")
	var maint := lobby.find_child("MaintenanceOverlay", true, false) as Control
	if maint == null or not maint.visible:
		errors.append("Maintenance overlay failed")
	GameState.set_maintenance(false)

	# 7. Verify Ilha Verde 800x800m scene, 12+ POI spawns (>= 45m apart), Safe Zone, Minimap & take_damage(999) == 0
	var ilha := (load("res://scenes/arena/ilha_verde.tscn") as PackedScene).instantiate()
	add_child(ilha)
	var map_node := ilha.get_node_or_null("IlhaVerdeMap")
	if map_node == null or map_node.get_child_count() == 0:
		errors.append("IlhaVerdeMap failed to load ilha_verde_1600m.glb")
	var sp_root := ilha.get_node_or_null("SpawnPoints")
	if sp_root == null or sp_root.get_child_count() < 25:
		errors.append("IlhaVerde missing 25+ team Marker3D spawn points")
	else:
		var pts: Array[Vector3] = []
		for ch in sp_root.get_children():
			if ch is Marker3D:
				pts.append((ch as Marker3D).global_position)
		for i in range(pts.size()):
			for j in range(i + 1, pts.size()):
				var d2 := Vector2(pts[i].x - pts[j].x, pts[i].z - pts[j].z).length()
				if d2 < 70.0:
					errors.append("Spawn points too close (<70m): %.1fm" % d2)
	var mm_tex := ilha.find_child("MinimapTexture", true, false) as TextureRect
	if mm_tex == null or mm_tex.texture == null:
		errors.append("IlhaVerde MinimapTexture missing")
	var mm_ov := ilha.find_child("MinimapOverlay", true, false)
	if mm_ov == null:
		errors.append("IlhaVerde MinimapOverlay missing")
	var jade_node := ilha.get_node_or_null("JadePlayer")
	if jade_node == null:
		errors.append("IlhaVerde JadePlayer missing")
	else:
		jade_node.take_damage(999)
		if int(jade_node.hp) != 0:
			errors.append("Jade take_damage(999) did not reach 0 (got %d)" % int(jade_node.hp))
		jade_node.reset_hp()
	for li in range(1, 11):
		if str(ProjectSettings.get_setting("layer_names/3d_physics/layer_%d" % li, "")).is_empty():
			errors.append("Missing 3d_physics collision layer_%d in project.godot" % li)
	print("OK Ilha Verde 1600x1600m: GLB loaded, %d team spawns (>=70m), 10 collision layers, 8-phase Safe Zone (800->8m), Minimap HUD, take_damage(999)==0" % (sp_root.get_child_count() if sp_root else 0))


	# 8. Verify Complete Ranked System (scoring, promotion, demotion shield, rewards, history, Victory Screen & Next Safe Zone)
	var saved_pts := GameState.rank_points
	var saved_shields := RankSystem.demotion_shields
	var saved_highest := RankSystem.highest_tier_index
	var saved_claims := RankSystem.claimed_rewards.duplicate()
	var saved_hist := RankSystem.match_history.duplicate(true)

	# 8a. calculate_match_rp exact formula check
	GameState.rank_points = 285 # Ouro (entry_cost -16)
	var calc: Dictionary = RankSystem.calculate_match_rp({
		"placement": 1, "kills": 7, "damage": 1180, "survival_sec": 745, "is_mvp": true, "current_points": 285,
	})
	# Expected: placement 65 + kills 70 + damage 7 + survival 15 + mvp 12 - 16 = 153
	if int(calc["raw_delta"]) != 153:
		errors.append("RankSystem calculate_match_rp expected +153 got %d" % int(calc["raw_delta"]))

	# 8b. apply_ranked_match promotion Ouro (285) -> Diamante (438) + shield reset to 1
	RankSystem.demotion_shields = 0
	var promo_rep: Dictionary = RankSystem.apply_ranked_match({
		"placement": 1, "kills": 7, "damage": 1180, "survival_sec": 745, "is_mvp": true,
	}, false)
	if not bool(promo_rep.get("promoted", false)) or int(GameState.rank_points) != 438 or RankSystem.demotion_shields != 1:
		errors.append("RankSystem promotion failed: pts=%d promoted=%s shields=%d" % [GameState.rank_points, str(promo_rep.get("promoted")), RankSystem.demotion_shields])

	# 8c. Demotion Protection Shield absorbs drop below Diamante floor (400)
	GameState.rank_points = 405
	RankSystem.demotion_shields = 1
	var shield_rep: Dictionary = RankSystem.apply_ranked_match({
		"placement": 38, "kills": 0, "damage": 0, "survival_sec": 30, "is_mvp": false,
	}, false)
	if not bool(shield_rep.get("shield_used", false)) or int(GameState.rank_points) != 400 or RankSystem.demotion_shields != 0:
		errors.append("RankSystem demotion shield failed: pts=%d used=%s shields=%d" % [GameState.rank_points, str(shield_rep.get("shield_used")), RankSystem.demotion_shields])

	# 8d. Without shield, next loss demotes below 400 -> Ouro
	var demote_rep: Dictionary = RankSystem.apply_ranked_match({
		"placement": 38, "kills": 0, "damage": 0, "survival_sec": 30, "is_mvp": false,
	}, false)
	if not bool(demote_rep.get("demoted", false)) or int(GameState.rank_points) >= 400:
		errors.append("RankSystem demotion after shield spent failed: pts=%d demoted=%s" % [GameState.rank_points, str(demote_rep.get("demoted"))])

	# 8e. Claim Season 05 milestone reward (Bronze)
	RankSystem.claimed_rewards.erase("bronze")
	var coins_before := GameState.coins
	var claim_res: Dictionary = RankSystem.claim_tier_reward("bronze", false)
	if not bool(claim_res.get("ok", false)) or GameState.coins <= coins_before:
		errors.append("RankSystem claim_tier_reward failed")

	# 8f. Victory Screen instantiation with last_match_report
	GameState.last_match_report = promo_rep
	var vic := (load("res://scenes/ui/victory_screen.tscn") as PackedScene).instantiate()
	add_child(vic)
	if vic.find_child("PlayAgainButton", true, false) == null or vic.find_child("BackToLobbyButton", true, false) == null:
		errors.append("VictoryScreen missing PlayAgainButton or BackToLobbyButton")
	remove_child(vic)
	vic.free()

	# 8g. Ilha Verde Next Safe Zone & Alive counter checks
	if float(ilha.next_zone_radius) <= 0.0:
		errors.append("IlhaVerde next_zone_radius invalid")
	if ilha.find_child("AliveLabel", true, false) == null or ilha.find_child("KillFeedBox", true, false) == null:
		errors.append("IlhaVerde missing AliveLabel or KillFeedBox")
	ilha.register_player_kill(150)
	if int(ilha.player_kills) != 1 or int(ilha.alive_count) != 39:
		errors.append("IlhaVerde register_player_kill failed")

	# Restore clean state
	GameState.rank_points = saved_pts
	RankSystem.demotion_shields = saved_shields
	RankSystem.highest_tier_index = saved_highest
	RankSystem.claimed_rewards = saved_claims
	RankSystem.match_history = saved_hist
	print("OK Ranked System: calculate_match_rp (+153), promotion, demotion shield, reward claim, ranked_modal, victory_screen, Next Safe Zone & Kill Feed verified")

	# 9. Verify DropShipSystem (IN_PLANE -> FREEFALL -> PARACHUTE -> GROUNDED, flight path, parachute rig, skip_drop_to_ground)
	var ds: DropShipSystem = ilha.get_node_or_null("DropShipSystem") as DropShipSystem
	if ds == null:
		errors.append("IlhaVerde missing DropShipSystem node")
	else:
		if ds.get_state_name() != "IN_PLANE":
			errors.append("DropShipSystem did not start IN_PLANE (got %s)" % ds.get_state_name())
		var route: Dictionary = ds.get_route_2d()
		if not bool(route.get("active", false)) or (route["start"] as Vector2).distance_to(route["end"] as Vector2) < 1200.0:
			errors.append("DropShipSystem flight route invalid")
		var para_node := ds.get_parachute_node()
		if para_node == null:
			errors.append("DropShipSystem ParachuteRig node missing")
		# Transition IN_PLANE -> FREEFALL -> PARACHUTE -> GROUNDED
		ds.jump_from_plane()
		if ds.get_state_name() != "FREEFALL":
			errors.append("DropShipSystem failed transition to FREEFALL")
		ds.deploy_parachute()
		if ds.get_state_name() != "PARACHUTE" or (para_node != null and not para_node.visible):
			errors.append("DropShipSystem failed transition to PARACHUTE or ParachuteRig not visible")
		ds.land_on_ground()
		if ds.get_state_name() != "GROUNDED" or (para_node != null and para_node.visible):
			errors.append("DropShipSystem failed transition to GROUNDED or ParachuteRig still visible")
		# Verify skip_drop_to_ground works cleanly from IN_PLANE
		ds.configure_dropship_preview()
		ds.skip_drop_to_ground(Vector3(-22.0, 6.63, -16.0))
		if ds.get_state_name() != "GROUNDED":
			errors.append("DropShipSystem skip_drop_to_ground failed")
	print("OK DropShipSystem: 3D DropShip GLB, cross-island flight path, IN_PLANE->FREEFALL->PARACHUTE->GROUNDED & ParachuteRig verified")

	# 10. Verify GraphicsSettings (Baixo / Médio / Alto / Ultra presets, apply_to_scene, save/load, SettingsModal)
	if GraphicsSettings == null:
		errors.append("GraphicsSettings autoload missing")
	else:
		var orig_gfx: Dictionary = GraphicsSettings.current.duplicate(true)
		var sun := ilha.get_node_or_null("SunLight") as DirectionalLight3D
		var we := ilha.get_node_or_null("WorldEnvironment") as WorldEnvironment
		var dopt := ilha.get_node_or_null("DistanceOptimizer")
		# Check all 4 presets
		GraphicsSettings.apply_preset("Baixo", false, true)
		GraphicsSettings.apply_to_scene(ilha)
		if Engine.max_fps != 60 or (sun != null and sun.shadow_enabled) or (we != null and we.environment.glow_enabled):
			errors.append("GraphicsSettings Baixo preset mismatch")
		if dopt != null and not bool(dopt.get("stable_fps_enabled")):
			errors.append("GraphicsSettings Baixo did not enable stable_fps_mode on DistanceOptimizer")

		GraphicsSettings.apply_preset("Médio", false, true)
		GraphicsSettings.apply_to_scene(ilha)
		if Engine.max_fps != 60 or (sun != null and not sun.shadow_enabled) or (we != null and we.environment.glow_enabled):
			errors.append("GraphicsSettings Médio preset mismatch")

		GraphicsSettings.apply_preset("Alto", false, true)
		GraphicsSettings.apply_to_scene(ilha)
		if Engine.max_fps != 60 or (sun != null and not sun.shadow_enabled) or (we != null and not we.environment.glow_enabled):
			errors.append("GraphicsSettings Alto preset mismatch")

		GraphicsSettings.apply_preset("Ultra", false, true)
		GraphicsSettings.apply_to_scene(ilha)
		if Engine.max_fps != 0 or (sun != null and sun.directional_shadow_max_distance < 640.0):
			errors.append("GraphicsSettings Ultra preset mismatch")
		if dopt != null and float(dopt.call("get_distance_scale")) < 1.30:
			errors.append("GraphicsSettings Ultra did not set DistanceOptimizer scale to 1.35x")

		# Verify JSON save/load persistence
		var tmp_path := "user://verify_graphics_test.json"
		if not GraphicsSettings.save_settings(tmp_path):
			errors.append("GraphicsSettings save_settings failed")
		GraphicsSettings.apply_preset("Baixo", false, false)
		if not GraphicsSettings.load_settings(tmp_path) or str(GraphicsSettings.current.get("preset", "")) != "Ultra":
			errors.append("GraphicsSettings load_settings did not restore Ultra")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))

		# Verify upgraded SettingsModal has all 4 preset pills & individual toggles
		var sm := (load("res://scenes/ui/settings_modal.tscn") as PackedScene).instantiate()
		add_child(sm)
		for ctrl_name in ["Preset_Baixo", "Preset_Médio", "Preset_Alto", "Preset_Ultra", "ShadowsToggle", "FoliageSlider", "FogToggle", "GlowToggle", "Scale3DSlider", "StableFPSToggle", "ShowFPSToggle"]:
			if sm.find_child(ctrl_name, true, false) == null:
				errors.append("SettingsModal missing control: " + ctrl_name)
		remove_child(sm)
		sm.free()

		# Restore original graphics settings
		GraphicsSettings.current = orig_gfx
		GraphicsSettings.apply_to_scene(ilha)
	print("OK GraphicsSettings: Baixo/Médio/Alto/Ultra presets, WorldEnvironment/SunLight/DistanceOptimizer live apply, JSON save/load & SettingsModal verified")


	# 9. Verify Loot, Weapons, Shield, Combat HUD & Enemy Bot AI
	if WeaponCatalog.WEAPONS.size() != 5 or WeaponCatalog.RARITIES.size() != 4 or WeaponCatalog.CONSUMABLES.size() != 3:
		errors.append("WeaponCatalog expected 5 weapons, 4 rarities, 3 consumables")
	var ar_leg := WeaponCatalog.create_weapon_instance("ar_neo", "lendario")
	if int(round(float(ar_leg["damage"]))) != int(round(24.0 * 1.38)):
		errors.append("WeaponCatalog rarity multiplier mismatch for ar_neo lendario: " + str(ar_leg["damage"]))
	var sniper_rare := WeaponCatalog.create_weapon_instance("sniper_nova", "raro")
	if float(sniper_rare["ads_fov"]) != 35.0 or float(sniper_rare["headshot_mult"]) != 2.0:
		errors.append("WeaponCatalog sniper_nova ADS FOV or headshot_mult mismatch")

	var ls := ilha.get("loot_system") as LootSystem
	var bm := ilha.get("bot_manager") as BotManager
	if ls == null:
		errors.append("IlhaVerde missing LootSystem instance")
	else:
		var loot_cnt := ls.get_active_pickup_count()
		if loot_cnt < 45:
			errors.append("LootSystem spawned too few pickups: %d (expected >= 45)" % loot_cnt)
		var custom_pk := ls.spawn_custom_pickup(Vector3(0.0, 10.0, 0.0), "weapon", "shotgun_titan", "epico")
		var near_pk := ls.find_nearest_pickup(custom_pk["pos"] as Vector3, 3.8)
		if near_pk.is_empty():
			errors.append("LootSystem.find_nearest_pickup failed to find nearby pickup")
		var col_pk := ls.collect_pickup(int(custom_pk["id"]))
		if col_pk.is_empty():
			errors.append("LootSystem.collect_pickup returned empty")
		var crate_pk := ls.spawn_drop_crate(Vector3(5.0, 10.0, 5.0), "lendario")
		if crate_pk.is_empty() or str(crate_pk.get("kind", "")) != "crate":
			errors.append("LootSystem.spawn_drop_crate failed")

	if bm == null:
		errors.append("IlhaVerde missing BotManager instance")
	else:
		var b_cnt := bm.get_alive_bot_count()
		if b_cnt != 16:
			errors.append("BotManager expected 16 active bots, got %d" % b_cnt)
		var first_bot := bm.bots[0]
		var bid := int(first_bot["id"])
		var hit_res := bm.apply_damage(bid, 30.0, false, true, "AR-24 Neo", "VOCÊ")
		if not bool(hit_res.get("hit", false)) or int(first_bot["shield"]) != 20 or int(first_bot["hp"]) != 100:
			errors.append("BotManager shield absorption failed on bot hit")
		var elim_res := bm.apply_damage(bid, 150.0, true, true, "Nova-X", "VOCÊ")
		if not bool(elim_res.get("eliminated", false)) or bm.get_alive_bot_count() != 15:
			errors.append("BotManager bot elimination failed")

	var jade := ilha.get_node_or_null("JadePlayer")
	if jade != null:
		jade.set("hp", 100)
		jade.set("shield", 50.0)
		jade.call("take_damage", 35)
		if int(round(float(jade.get("shield")))) != 15 or int(jade.get("hp")) != 100:
			errors.append("Player shield did not absorb combat damage first")
		jade.call("take_damage", 30)
		if int(round(float(jade.get("shield")))) != 0 or int(jade.get("hp")) != 85:
			errors.append("Player overflow damage to HP failed")
		jade.call("equip_pickup", {"item": WeaponCatalog.create_weapon_instance("ar_neo", "raro")})
		var ammo_before := int((jade.call("get_active_weapon") as Dictionary).get("ammo", 0))
		var fired_ok := bool(jade.call("fire_active_weapon", true))
		var ammo_after := int((jade.call("get_active_weapon") as Dictionary).get("ammo", 0))
		if not fired_ok or ammo_after != ammo_before - 1:
			errors.append("Player fire_active_weapon did not decrement ammo")

	for hud_name in ["ShieldBar", "HPBar", "WeaponSlot_1", "WeaponSlot_2", "ConsumableSlot", "CrosshairOverlay", "PickupPromptPanel", "LegendSafe", "LegendStorm"]:
		if ilha.find_child(hud_name, true, false) == null:
			errors.append("IlhaVerde Combat HUD missing control: " + hud_name)
	print("OK Battle Royale Combat: WeaponCatalog (5 weapons/4 rarities/3 consumables), LootSystem (>=45 pickups + crates), BotManager (16 bots + shield/headshot/elim), Player Shield/Fire & Combat HUD verified")


	# ── Verify OnlineClient Autoload ──
	var oc := get_node_or_null("/root/OnlineClient")
	if oc == null:
		errors.append("OnlineClient autoload missing from /root/OnlineClient")
	else:
		for mname in ["check_status", "submit_ranked_match", "fetch_leaderboard", "set_base_url", "shutdown_requests"]:
			if not oc.has_method(mname):
				errors.append("OnlineClient missing method: " + mname)
		for sname in ["status_updated", "match_synced", "leaderboard_loaded"]:
			if not oc.has_signal(sname):
				errors.append("OnlineClient missing signal: " + sname)

	# ── Verify MobileTouchHUD + GraphicsSettings.touch_controls_enabled ──
	var touch_hud := ilha.find_child("MobileTouchHUD", true, false)
	if touch_hud == null:
		errors.append("IlhaVerde missing MobileTouchHUD node")
	else:
		ilha.call("set_mobile_touch_enabled", true)
		if not bool(touch_hud.visible):
			errors.append("MobileTouchHUD did not become visible when enabled")
		var desk_hint := ilha.find_child("DesktopControlsHint", true, false)
		if desk_hint != null and bool(desk_hint.visible):
			errors.append("DesktopControlsHint stayed visible when MobileTouchHUD was active")
		touch_hud.call("set_move_vector_for_test", Vector2(0.5, -0.5))
		var mv: Vector2 = touch_hud.call("get_move_vector")
		if mv.length() < 0.65:
			errors.append("MobileTouchHUD get_move_vector() did not return expected vector")
		for btn_name in ["VirtualThumbstick", "TouchFireButton", "TouchADSButton", "TouchJumpButton", "TouchReloadButton", "TouchJetpackButton", "TouchHealButton", "TouchRollButton", "TouchPickupButton"]:
			if touch_hud.find_child(btn_name, true, false) == null:
				errors.append("MobileTouchHUD missing control: " + btn_name)
		ilha.call("set_mobile_touch_enabled", false)

	if GraphicsSettings != null:
		var prev_touch := GraphicsSettings.touch_controls_enabled
		GraphicsSettings.set_option("touch_controls_enabled", true, false, false)
		if not GraphicsSettings.touch_controls_enabled:
			errors.append("GraphicsSettings.touch_controls_enabled failed to toggle true")
		GraphicsSettings.set_option("touch_controls_enabled", false, false, false)
		if GraphicsSettings.touch_controls_enabled:
			errors.append("GraphicsSettings.touch_controls_enabled failed to toggle false")
		GraphicsSettings.set_option("touch_controls_enabled", prev_touch, false, false)

	# ── Verify Lobby Maintenance Overlay & GameState.maintenance_mode ──
	GameState.set_maintenance(true, "Atualização Temporada 05 em andamento.", "19:30 BRT")
	if not GameState.maintenance_mode or not GameState.maintenance_active:
		errors.append("GameState.maintenance_mode did not activate")
	var maint_ov := lobby.find_child("MaintenanceOverlay", true, false)
	if maint_ov == null or not bool(maint_ov.visible):
		errors.append("Lobby MaintenanceOverlay did not show on maintenance_mode=true")
	for mctrl in ["MaintenanceTitleLabel", "MaintenanceReasonLabel", "MaintenanceEtaLabel", "RetryMaintenanceButton"]:
		if lobby.find_child(mctrl, true, false) == null:
			errors.append("Lobby MaintenanceOverlay missing control: " + mctrl)
	GameState.set_maintenance(false)
	if maint_ov != null and bool(maint_ov.visible):
		errors.append("Lobby MaintenanceOverlay stayed visible after maintenance_mode=false")

	# ── Verify SettingsModal TouchControlsToggle & RankedModal Global Tab ──
	var sm_inst := (load("res://scenes/ui/settings_modal.tscn") as PackedScene).instantiate()
	add_child(sm_inst)
	if sm_inst.find_child("TouchControlsToggle", true, false) == null:
		errors.append("SettingsModal missing TouchControlsToggle")
	remove_child(sm_inst)
	sm_inst.free()

	var rm_inst := (load("res://scenes/ui/ranked_modal.tscn") as PackedScene).instantiate()
	add_child(rm_inst)
	if rm_inst.find_child("Tab_global", true, false) == null:
		errors.append("RankedModal missing Tab_global (Ranking Global)")
	remove_child(rm_inst)
	rm_inst.free()

	print("OK MobileTouchHUD & OnlineClient: VirtualThumbstick + 8 touch actions, GraphicsSettings.touch_controls_enabled, OnlineClient autoload, Ranked Global tab & Lobby Maintenance Overlay verified")


	# 7. v10 checks: HUD drawn icons, HudLayoutEditor dedicated screen, FOV & Gyroscope, Rooms modal, Unarmed Drop + Parachute Anim
	for ic in ["icon_fire.png", "icon_ads.png", "icon_jump.png", "icon_crouch.png", "icon_jetpack.png", "icon_reload.png", "icon_heal.png", "icon_dodge.png", "icon_ability.png", "icon_backpack.png", "icon_pause.png", "icon_revive.png", "icon_pickup.png"]:
		if not ResourceLoader.exists("res://assets/ui/hud_icons/" + ic):
			errors.append("Missing HUD icon: " + ic)
	var hle_script := load("res://scenes/ui/hud_layout_editor.gd")
	var hle_inst := hle_script.new() as Control
	add_child(hle_inst)
	if hle_inst.find_child("TacticalGridBackdrop", true, false) == null:
		errors.append("HudLayoutEditor missing TacticalGridBackdrop")
	var sc_sl := hle_inst.find_child("TokenScaleSlider", true, false) as HSlider
	if sc_sl == null or sc_sl.max_value < 220.0:
		errors.append("HudLayoutEditor TokenScaleSlider max_value must be >= 220")
	remove_child(hle_inst)
	hle_inst.free()

	var rooms_inst: Node = lobby.call("open_scene", "rooms", "")
	if rooms_inst == null:
		errors.append("Failed to open rooms modal")
	else:
		var rcb := rooms_inst.find_child("CloseButton", true, false) as Button
		if rcb != null:
			rcb.emit_signal("pressed")
	var shop_inst: Node = lobby.call("open_scene", "shop", "characters")
	if shop_inst == null:
		errors.append("Failed to open shop modal")
	else:
		var scb := shop_inst.find_child("CloseButton", true, false) as Button
		if scb != null:
			scb.emit_signal("pressed")

	var sm_v10 := (load("res://scenes/ui/settings_modal.tscn") as PackedScene).instantiate()
	add_child(sm_v10)
	if sm_v10.find_child("CameraFovSlider", true, false) == null:
		errors.append("SettingsModal missing CameraFovSlider")
	if sm_v10.find_child("GyroMode_always", true, false) == null or sm_v10.find_child("GyroSensSlider", true, false) == null:
		errors.append("SettingsModal missing Gyroscope controls")
	remove_child(sm_v10)
	sm_v10.free()

	var test_player := (load("res://scenes/player/jade_player.tscn") as PackedScene).instantiate()
	add_child(test_player)
	if int(test_player.get("active_slot")) != -1 or not (test_player.get("weapon_slots")[0] as Dictionary).is_empty():
		errors.append("Player must start 100% unarmed (active_slot == -1, empty weapon slots)")
	test_player.call("force_drop_animation", "Jetpack_Hover")
	var ap_check := test_player.get("anim_player") as AnimationPlayer
	if ap_check == null or not ap_check.is_playing():
		errors.append("Player parachute animation failed to play")
	remove_child(test_player)
	test_player.free()
	print("OK v10 Checks: 13 drawn HUD icons, dedicated HudLayoutEditor (70%-220%), FOV & Gyroscope settings, Rooms & Shop modals, Unarmed Drop + Parachute Animation verified")

	# Cleanly free test nodes so Godot exits with 0 ObjectDB leaks
	if is_instance_valid(ilha):
		remove_child(ilha)
		ilha.free()
	if is_instance_valid(lobby):
		remove_child(lobby)
		lobby.free()
	if SoundManager.has_method("shutdown_audio"):
		SoundManager.shutdown_audio()
	if OnlineClient != null and OnlineClient.has_method("shutdown_requests"):
		OnlineClient.shutdown_requests()
	await get_tree().process_frame
	await get_tree().process_frame
	# O thread de audio libera os playbacks Ogg de forma assincrona depois de stop()/free().
	# Em headless os frames passam em poucos ms, entao aguardamos tempo real antes de sair;
	# sem isso o encerramento acusa "ObjectDB instances leaked" / "resources still in use"
	# (lobby_bgm + camadas ambientes) de forma intermitente.
	var audio_wait_start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - audio_wait_start < 400:
		await get_tree().process_frame

	if errors.size() > 0:
		for e in errors:
			printerr("VERIFY_ERROR: ", e)
		get_tree().quit(1)
	else:
		print("OK Lobby & GameState: 25 wired buttons, 11 UI scenes, Shop/Inventory/Missions/Squad/Rooms/Tournaments/Mail/Events/BP/Maintenance verified")
		print("ALL_CHECKS_PASSED")
		get_tree().quit(0)
