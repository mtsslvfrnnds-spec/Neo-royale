extends Node
## v0.13 regression: rolagem por toque nas Configurações + botões touch da partida (Ilha Verde e Arena X1).

var failures: int = 0
var checks: int = 0

func wait_frames(n: int = 3) -> void:
	for i in range(n):
		await get_tree().process_frame

func physics_frames(n: int) -> void:
	for i in range(n):
		await get_tree().physics_frame

func check_result(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("OK   " if ok else "FAIL ") + label)

func send(e: InputEvent) -> void:
	get_viewport().push_input(e, true)

func touch(idx: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = pos
	e.pressed = pressed
	send(e)

func drag(idx: int, pos: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = pos
	e.relative = rel
	send(e)

func center_of(c: Control) -> Vector2:
	return c.get_global_transform_with_canvas() * (c.size * 0.5)

func _ready() -> void:
	call_deferred("_run")

# ───────────── Settings ─────────────
func find_slider(n: Node, nm: String) -> HSlider:
	if n is HSlider and str(n.name) == nm:
		return n as HSlider
	for c in n.get_children():
		var r := find_slider(c, nm)
		if r != null:
			return r
	return null

func swipe_up(start: Vector2, steps: int = 6, step: float = 20.0, idx: int = 0) -> void:
	touch(idx, start, true)
	await wait_frames(1)
	for i in range(steps):
		drag(idx, start - Vector2(0, step * float(i + 1)), Vector2(0, -step))
		await wait_frames(1)
	touch(idx, start - Vector2(0, step * float(steps)), false)
	await wait_frames(3)

func test_settings() -> void:
	var lobby = (load("res://scenes/lobby/lobby.tscn") as PackedScene).instantiate()
	add_child(lobby)
	await wait_frames(10)
	var m = (load("res://scenes/ui/settings_modal.tscn") as PackedScene).instantiate()
	lobby.add_child(m)
	await wait_frames(5)
	var pages: Dictionary = m.get("_tab_pages")
	for tab in ["graficos", "audio", "controles", "conta"]:
		m.call("select_tab", tab)
		await wait_frames(4)
		var page: Control = pages[tab]
		var is_scroll := page is ScrollContainer
		var ok := is_scroll and page.size_flags_vertical == Control.SIZE_EXPAND_FILL and (page as ScrollContainer).vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO and (page as ScrollContainer).horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
		check_result(ok, "Configurações/%s usa ScrollContainer vertical (classe=%s)" % [tab, page.get_class()])
	# Controles & Rede: arraste vertical começando sobre um label/painel
	m.call("select_tab", "controles")
	await wait_frames(4)
	var cs: ScrollContainer = pages["controles"]
	cs.scroll_vertical = 0
	await wait_frames(2)
	var rect := cs.get_global_rect()
	check_result(cs.get_v_scroll_bar().max_value > rect.size.y, "Configurações/controles tem conteúdo maior que a área visível (%.0f > %.0f)" % [cs.get_v_scroll_bar().max_value, rect.size.y])
	await swipe_up(rect.position + Vector2(24, rect.size.y * 0.5))
	check_result(cs.scroll_vertical > 0, "Configurações/controles: arraste vertical sobre painel rola para baixo (scroll=%d)" % cs.scroll_vertical)
	# Arraste vertical começando em cima do slider de sensibilidade
	cs.scroll_vertical = 0
	await wait_frames(2)
	var sens := find_slider(cs, "TouchSensSlider")
	if sens == null:
		sens = m.get("_sens_slider") as HSlider
	var before_val := sens.value
	var sp := center_of(sens)
	if not rect.has_point(sp):
		sp = rect.get_center()
	await swipe_up(sp)
	check_result(cs.scroll_vertical > 0, "Configurações/controles: arraste vertical sobre o slider de sensibilidade rola (scroll=%d)" % cs.scroll_vertical)
	check_result(is_equal_approx(sens.value, before_val), "Configurações/controles: arraste vertical não altera a sensibilidade (%.0f -> %.0f)" % [before_val, sens.value])
	# Arraste horizontal sobre o slider continua ajustando o valor
	cs.scroll_vertical = 0
	await wait_frames(2)
	sens.value = 60.0
	await wait_frames(1)
	sp = sens.get_global_rect().position + Vector2(sens.size.x * 0.2, sens.size.y * 0.5)
	before_val = sens.value
	print("slider rect=", sens.get_global_rect(), " scroll rect=", cs.get_global_rect(), " editable=", sens.editable)
	touch(0, sp, true)
	await wait_frames(1)
	for i in range(5):
		drag(0, sp + Vector2(14.0 * float(i + 1), 0), Vector2(14, 0))
		await wait_frames(1)
	touch(0, sp + Vector2(70, 0), false)
	await wait_frames(3)
	if is_equal_approx(sens.value, before_val):
		# Slider do Godot responde a mouse; repete com mouse real (não emulado) caso o toque não seja convertido.
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.position = sp
		mb.global_position = sp
		mb.pressed = true
		send(mb)
		await wait_frames(1)
		for i in range(5):
			var mm := InputEventMouseMotion.new()
			mm.position = sp + Vector2(14.0 * float(i + 1), 0)
			mm.global_position = mm.position
			mm.relative = Vector2(14, 0)
			mm.button_mask = MOUSE_BUTTON_MASK_LEFT
			send(mm)
			await wait_frames(1)
		var mu := mb.duplicate() as InputEventMouseButton
		mu.pressed = false
		mu.position = sp + Vector2(70, 0)
		send(mu)
		await wait_frames(2)
		print("slider after mouse drag=", sens.value)
	check_result(sens.value > before_val and cs.scroll_vertical == 0, "Configurações/controles: arraste horizontal ajusta o slider sem rolar (%.0f -> %.0f, scroll=%d)" % [before_val, sens.value, cs.scroll_vertical])
	# Gráficos
	m.call("select_tab", "graficos")
	await wait_frames(4)
	var gs: ScrollContainer = pages["graficos"]
	gs.scroll_vertical = 0
	await wait_frames(2)
	var gr := gs.get_global_rect()
	await swipe_up(gr.position + Vector2(24, gr.size.y * 0.5))
	check_result(gs.scroll_vertical > 0, "Configurações/graficos: arraste vertical rola (scroll=%d)" % gs.scroll_vertical)
	remove_child(lobby)
	lobby.free()
	m = null
	await wait_frames(3)

# ───────────── Match buttons ─────────────
func test_match_buttons() -> void:
	var ilha = (load("res://scenes/arena/ilha_verde.tscn") as PackedScene).instantiate()
	add_child(ilha)
	await wait_frames(6)
	var mobile: MobileTouchHUD = ilha.get("mobile_touch_hud")
	var player: CharacterBody3D = ilha.get("player")
	ilha.call("set_mobile_touch_enabled", true)
	var ds = ilha.get_node_or_null("DropShipSystem")
	ilha.call("_finish_warmup")
	await wait_frames(3)
	ds.skip_drop_to_ground(Vector3(-18.0, 21.0, 128.0))
	await physics_frames(60)
	check_result(player.is_on_floor() and ds.state == DropShipSystem.DropState.GROUNDED, "Ilha Verde: jogador no chão após pouso")

	var stick := center_of(mobile.thumbstick)
	touch(0, stick, true)
	drag(0, stick + Vector2(0, -40), Vector2(0, -40))
	await wait_frames(2)
	check_result(mobile.get_move_vector().y < -0.5, "Joystick segurado pelo polegar esquerdo (vec=%s)" % str(mobile.get_move_vector()))
	var pos_before := player.global_position
	await physics_frames(20)
	var moved := Vector2(player.global_position.x - pos_before.x, player.global_position.z - pos_before.z).length()
	check_result(moved > 0.3, "Joystick move o personagem (%.2f m)" % moved)

	# FIRE (multitoque)
	var p := center_of(mobile.fire_btn)
	touch(1, p, true)
	await wait_frames(2)
	check_result(bool(player.get("_touch_firing")), "Botão ATIRAR dispara (multitoque com joystick)")
	touch(1, p, false)
	await wait_frames(2)
	check_result(not bool(player.get("_touch_firing")), "Botão ATIRAR solta o disparo")

	# JUMP
	await physics_frames(30)
	p = center_of(mobile.jump_btn)
	var y0 := player.global_position.y
	touch(1, p, true)
	await physics_frames(6)
	var jumped := player.velocity.y > 1.0 or player.global_position.y > y0 + 0.3
	touch(1, p, false)
	check_result(jumped, "Botão PULAR faz o personagem pular (vy=%.2f)" % player.velocity.y)
	await physics_frames(90)

	# CROUCH
	p = center_of(mobile.crouch_btn)
	# Com o joystick empurrado o AGACHAR vira SLIDE (design); parado, alterna agachado.
	var slide0 := float(player.get("slide_timer"))
	touch(1, p, true)
	await wait_frames(2)
	touch(1, p, false)
	await physics_frames(2)
	check_result(float(player.get("slide_timer")) > slide0 or str(player.get("current_anim")) == "Slide", "Botão AGACHAR em movimento faz SLIDE (multitoque com joystick)")
	touch(0, stick + Vector2(0, -40), false)
	await physics_frames(60)
	var c0 := bool(player.get("is_crouching"))
	touch(1, p, true)
	await wait_frames(2)
	touch(1, p, false)
	await physics_frames(4)
	check_result(bool(player.get("is_crouching")) != c0, "Botão AGACHAR parado alterna agachado (%s -> %s)" % [str(c0), str(player.get("is_crouching"))])
	touch(0, stick, true)
	drag(0, stick + Vector2(0, -40), Vector2(0, -40))
	await wait_frames(2)
	touch(1, p, true)
	await wait_frames(2)
	touch(1, p, false)
	await physics_frames(10)

	# RELOAD: precisa de arma com munição gasta e reserva
	if bool(player.get("is_weapon_holstered")) or int(player.get("active_slot")) < 0:
		player.set("is_weapon_holstered", false)
		player.set("active_slot", 0)
		if (player.get("weapon_slots") as Array)[0].is_empty():
			(player.get("weapon_slots") as Array)[0] = {"id": "ar_neo", "name": "AR Neo", "ammo": 10, "mag": 30, "reserve": 90, "reload": 1.2}

	var slots: Array = player.get("weapon_slots")
	var slot_i := int(player.get("active_slot"))
	if slot_i < 0 or slot_i >= slots.size() or not (slots[slot_i] is Dictionary) or (slots[slot_i] as Dictionary).is_empty():
		slot_i = 0
		player.set("active_slot", 0)
		slots[0] = {"id": "ar_neo", "name": "AR Neo", "ammo": 10, "mag": 30, "reserve": 90, "reload": 1.2}
	var w: Dictionary = slots[slot_i]
	w["ammo"] = maxi(0, int(w.get("mag", 30)) - 8)
	w["reserve"] = maxi(int(w.get("reserve", 0)), 30)
	print("reload setup slot=", slot_i, " weapon=", w, " active=", player.call("get_active_weapon"), " holstered=", player.get("is_weapon_holstered"), " active_slot=", player.get("active_slot"), " slots=", player.get("weapon_slots"))
	p = center_of(mobile.reload_btn)
	touch(1, p, true)
	await wait_frames(2)
	touch(1, p, false)
	await physics_frames(2)
	check_result(bool(player.get("is_reloading")), "Botão RECARREGAR inicia recarga")
	await physics_frames(150)

	# JETPACK
	var charges0 := int(player.get("jetpack_charges"))
	p = center_of(mobile.jetpack_btn)
	touch(1, p, true)
	await wait_frames(2)
	touch(1, p, false)
	await physics_frames(3)
	check_result(int(player.get("jetpack_charges")) < charges0, "Botão JETPACK usa carga (%d -> %d)" % [charges0, int(player.get("jetpack_charges"))])
	await physics_frames(90)

	# HEAL
	var heals0 := int(player.get("heals_used"))
	p = center_of(mobile.heal_btn)
	touch(1, p, true)
	await wait_frames(2)
	touch(1, p, false)
	await physics_frames(3)
	check_result(int(player.get("heals_used")) > heals0 or float(player.get("heal_cooldown")) > 0.0, "Botão CURA ativa cura (usos %d -> %d)" % [heals0, int(player.get("heals_used"))])
	await physics_frames(60)

	# PAUSE
	var hud_root: Control = ilha.get("hud_root")
	var pb := hud_root.get_node_or_null("PauseMenuButton") as Control
	p = center_of(pb)
	touch(1, p, true)
	await wait_frames(1)
	touch(1, p, false)
	await wait_frames(3)
	var pause_overlay: Control = ilha.get("_pause_menu_overlay")
	check_result(pause_overlay.visible, "Botão PAUSA abre o menu de pausa")
	ilha.call("_toggle_pause_menu")
	await wait_frames(3)

	check_result(mobile.get_move_vector().y < -0.5, "Joystick continua ativo enquanto os botões foram usados (vec=%s)" % str(mobile.get_move_vector()))
	touch(0, stick + Vector2(0, -40), false)
	await wait_frames(2)
	check_result(mobile.get_move_vector() == Vector2.ZERO, "Joystick zera ao soltar")
	remove_child(ilha)
	ilha.free()
	await wait_frames(3)

func test_x1_buttons() -> void:
	var arena = (load("res://scenes/arena/arena_x1.tscn") as PackedScene).instantiate()
	add_child(arena)
	get_tree().current_scene = arena
	if arena.has_method("_init_x1_runtime"):
		arena.call("_init_x1_runtime")
	await wait_frames(8)
	print("x1 children: ", arena.get_children().map(func(c): return str(c.name)))
	var mobile: MobileTouchHUD = arena.get("_x1_mobile_hud")
	var player: CharacterBody3D = arena.get("_x1_player")
	if mobile == null or player == null:
		check_result(false, "Arena X1: HUD touch e jogador presentes")
		return
	mobile.visible = true
	await wait_frames(3)
	var p := center_of(mobile.crouch_btn)
	var c0 := bool(player.get("is_crouching"))
	touch(1, p, true)
	await wait_frames(2)
	touch(1, p, false)
	await physics_frames(4)
	check_result(bool(player.get("is_crouching")) != c0, "Arena X1: botão AGACHAR alterna agachado")
	p = center_of(mobile.jump_btn)
	touch(1, p, true)
	await physics_frames(6)
	var jumped := player.velocity.y > 1.0
	touch(1, p, false)
	check_result(jumped, "Arena X1: botão PULAR faz pular (vy=%.2f)" % player.velocity.y)
	remove_child(arena)
	arena.free()
	await wait_frames(3)

func _run() -> void:
	get_tree().root.content_scale_size = Vector2i(1280, 720)
	get_tree().root.size = Vector2i(2400, 1080)
	DisplayServer.window_set_size(Vector2i(2400, 1080))
	await wait_frames(2)
	print("VIEWPORT ", get_viewport().get_visible_rect().size)
	await test_settings()
	await test_match_buttons()
	await test_x1_buttons()
	print("TOUCH_V13_RESULT checks=%d failures=%d" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)
