extends Node
## Teste de integração: envia toques reais pela viewport da Ilha Verde.

var ilha: Node
var ds: DropShipSystem
var player: CharacterBody3D
var mobile: MobileTouchHUD
var failures: int = 0
var checks: int = 0
var capture: bool = false

func _ready() -> void:
	call_deferred("_run")

func wait_frames(n: int = 3) -> void:
	for i in range(n):
		await get_tree().process_frame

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

func point(x: float, y: float) -> Vector2:
	return get_viewport().get_visible_rect().size * Vector2(x, y)

func angles() -> Vector2:
	var cam := get_viewport().get_camera_3d()
	var f := -cam.global_transform.basis.z
	return Vector2(atan2(-f.x, -f.z), asin(clampf(f.y, -1.0, 1.0)))

func difference(a: Vector2, b: Vector2) -> Vector2:
	return Vector2(wrapf(b.x - a.x, -PI, PI), b.y - a.y)

func swipe(start: Vector2, delta: Vector2, idx: int = 3) -> Vector2:
	var before := angles()
	touch(idx, start, true)
	await wait_frames(1)
	for i in range(4):
		drag(idx, start + delta * float(i + 1) / 4.0, delta / 4.0)
		await wait_frames(1)
	touch(idx, start + delta, false)
	await wait_frames(2)
	return difference(before, angles())

func test_look(label: String, start: Vector2, delta: Vector2) -> void:
	var d := await swipe(start, delta)
	var expected := -delta * 0.0055 * float(GraphicsSettings.get_touch_sensitivity())
	check_result(d.distance_to(expected) < 0.015, "%s %s: yaw %.3f, pitch %.3f (esperado %.3f, %.3f)" % [ds.get_state_name(), label, d.x, d.y, expected.x, expected.y])

func test_blocked(label: String, start: Vector2) -> void:
	var d := await swipe(start, Vector2(30, 20))
	check_result(d.length() < 0.015, "%s %s não gira a câmera (%s)" % [ds.get_state_name(), label, str(d)])

func test_mouse() -> void:
	var start := point(0.5, 0.4)
	var before := angles()
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_RIGHT
	mb.position = start
	mb.global_position = start
	mb.pressed = true
	send(mb)
	var mm := InputEventMouseMotion.new()
	mm.position = start + Vector2(50, 30)
	mm.global_position = mm.position
	mm.relative = Vector2(50, 30)
	mm.button_mask = MOUSE_BUTTON_MASK_RIGHT
	send(mm)
	await wait_frames(2)
	var up := mb.duplicate() as InputEventMouseButton
	up.pressed = false
	send(up)
	await wait_frames(1)
	var d := difference(before, angles())
	check_result(absf(d.x + 0.14) < 0.015 and absf(d.y + 0.084) < 0.015, "%s arrastar mouse: %s" % [ds.get_state_name(), str(d)])
	await swipe(start, Vector2(-50, -30) * 0.0028 / 0.0055)

func screenshot(name: String) -> void:
	if not capture:
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/workspace/neo-camera-fix-backup/" + name + ".png")

func _run() -> void:
	capture = OS.get_cmdline_user_args().has("--capture")
	get_tree().root.content_scale_size = Vector2i(1280, 720)
	get_tree().root.size = Vector2i(1280, 720)
	ilha = (load("res://scenes/arena/ilha_verde.tscn") as PackedScene).instantiate()
	add_child(ilha)
	await wait_frames(4)
	ds = ilha.get_node("DropShipSystem") as DropShipSystem
	player = ilha.get("player") as CharacterBody3D
	mobile = ilha.get("mobile_touch_hud") as MobileTouchHUD
	ilha.call("set_mobile_touch_enabled", true)
	print("VIEWPORT ", get_viewport().get_visible_rect().size)

	await test_look("aquecimento", point(0.5, 0.4), Vector2(40, 20))
	ilha.call("_finish_warmup")
	await wait_frames(3)

	# Avião
	var ship_before := ds.get_ship_root().global_position
	await test_look("centro", point(0.5, 0.4), Vector2(80, 40))
	await test_look("esquerda inferior", point(0.12, 0.87), Vector2(-80, -40))
	await test_look("topo esquerdo", point(0.12, 0.2), Vector2(-40, 0))
	await test_look("topo esquerdo retorno", point(0.12, 0.2), Vector2(40, 0))
	await test_look("painel do avião", center_of(ds.get("_jump_zone_bar")), Vector2(40, 20))
	await test_look("painel retorno", point(0.5, 0.4), Vector2(-40, -20))
	var fire_center := center_of(mobile.fire_btn)
	# Ajuste para evitar sobreposição com outros botões reservados em telas quadradas.
	await test_look("área do botão de combate", fire_center, Vector2(40, 20))
	check_result(not bool(player.get("_touch_firing")), "arrastar sobre ATIRAR não dispara")
	await test_look("combate retorno", point(0.5, 0.4), Vector2(-40, -20))
	await test_mouse()
	await test_blocked("botão PULAR central", center_of(ds.get("_jump_btn")))
	await test_blocked("botão PULAR móvel", center_of(mobile.parachute_btn))
	var cam := get_viewport().get_camera_3d()
	check_result(ds.get_ship_root().global_position.distance_to(ship_before) > 0.1 and absf(cam.global_position.distance_to(ds.call("_plane_orbit_target")) - 25.0) < 0.1, "câmera acompanha o avião em movimento")

	var map := ilha.get("tactical_map_overlay") as Control
	map.call("open_map")
	await wait_frames(2)
	await test_blocked("mapa aberto", point(0.5, 0.4))
	map.call("close_map")
	map.call("set_waypoint", false, Vector2.ZERO)
	await wait_frames(2)

	# Uma volta completa em torno do avião.
	var full_before := angles()
	var full_delta := TAU / (0.0055 * float(GraphicsSettings.get_touch_sensitivity()))
	touch(4, point(0.4, 0.4), true)
	var accumulated := 0.0
	for i in range(12):
		var a := angles()
		drag(4, point(0.4, 0.4) + Vector2(float(i), 0), Vector2(full_delta / 12.0, 0))
		await wait_frames(1)
		accumulated += difference(a, angles()).x
		if i == 5:
			await screenshot("plane_front")
	touch(4, point(0.4, 0.4), false)
	check_result(absf(absf(accumulated) - TAU) < 0.04 and difference(full_before, angles()).length() < 0.04, "avião permite volta completa de 360 graus (%.3f)" % accumulated)
	await screenshot("plane")

	# Dedo mantido desde o avião até a queda livre.
	ds.flight_progress = 0.3
	ds.flight_elapsed = ds.crossing_duration * 0.3
	ds.call("_update_ship_transform")
	await wait_frames(2)
	var before_jump := angles()
	touch(5, point(0.5, 0.4), true)
	var jump_mobile := center_of(mobile.parachute_btn)
	touch(6, jump_mobile, true)
	await wait_frames(1)
	touch(6, jump_mobile, false)
	await wait_frames(1)
	check_result(ds.state == DropShipSystem.DropState.FREEFALL, "botão móvel PULAR inicia queda livre")
	check_result(difference(before_jump, angles()).length() < 0.03, "direção da câmera preservada ao pular")
	before_jump = angles()
	drag(5, point(0.5, 0.4) + Vector2(40, 0), Vector2(40, 0))
	await wait_frames(2)
	check_result(difference(before_jump, angles()).x < -0.18, "mesmo dedo continua girando após pular")
	touch(5, point(0.5, 0.4), false)
	await wait_frames(35)
	check_result(get_viewport().get_camera_3d() == player.get("camera"), "câmera do jogador ativa após transição do salto")

	for phase in range(2):
		if phase == 1:
			await wait_frames(2)
			var parachute_center := center_of(mobile.parachute_btn)
			touch(7, parachute_center, true)
			await wait_frames(1)
			touch(7, parachute_center, false)
			await wait_frames(3)
			check_result(ds.state == DropShipSystem.DropState.PARACHUTE, "botão móvel abre paraquedas")
		await test_look("direita", point(0.65, 0.35), Vector2(70, 35))
		await test_look("esquerda", point(0.35, 0.35), Vector2(-70, -35))
		await test_look("painel de altitude", center_of(ds.get("_alt_gauge_panel")), Vector2(-30, -20))
		await test_look("retorno altitude", point(0.5, 0.4), Vector2(30, 20))
		await test_mouse()

		var stick := center_of(mobile.thumbstick)
		touch(0, stick, true)
		drag(0, stick + Vector2(0, -45), Vector2(0, -45))
		await wait_frames(2)
		var cam_before := angles()
		touch(1, point(0.65, 0.35), true)
		drag(1, point(0.65, 0.35) + Vector2(90, 20), Vector2(90, 20))
		await wait_frames(2)
		var both := difference(cam_before, angles())
		check_result(both.x < -0.4 and both.y < -0.08, "%s multitoque: joystick + câmera %s" % [ds.get_state_name(), str(both)])
		touch(1, point(0.65, 0.35), false)
		for i in range(40):
			await get_tree().physics_frame
		var basis: Array = ds.call("_get_camera_flat_basis")
		var forward: Vector3 = basis[0]
		var v: Vector3 = ds.get("_dive_velocity")
		var horizontal := Vector3(v.x, 0, v.z).normalized()
		check_result(mobile.get_move_vector().y < -0.5 and horizontal.dot(forward) > 0.95, "%s joystick move para a direção da câmera (dot %.3f)" % [ds.get_state_name(), horizontal.dot(forward)])
		var moved := difference(cam_before, angles())
		check_result(moved.distance_to(both) < 0.015, "%s movimento não recentra a câmera" % ds.get_state_name())
		touch(0, stick, false)
		await wait_frames(2)
		await test_look("desfazer multitoque", point(0.5, 0.4), Vector2(-90, -20))
		await screenshot("freefall" if phase == 0 else "parachute")

	# Inclinação máxima para enxergar o local de pouso.
	await swipe(point(0.5, 0.3), Vector2(0, 600))
	check_result(absf(float(player.get("camera_pitch")) + 1.25) < 0.01, "inclinação inferior limitada sem inverter a câmera")
	await swipe(point(0.5, 0.3), Vector2(0, -150))

	# Pouso.
	var arm := player.get("spring_arm") as SpringArm3D
	var length_before := arm.spring_length
	var yaw_before: float = (player.get("camera_pivot") as Node3D).rotation.y
	touch(8, point(0.5, 0.4), true)
	ds.land_on_ground(true)
	check_result(absf(arm.spring_length - length_before) < 0.001, "pouso mantém distância inicial da câmera")
	check_result(absf(wrapf((player.get("camera_pivot") as Node3D).rotation.y - yaw_before, -PI, PI)) < 0.001, "pouso preserva direção horizontal")
	var land_before := angles()
	drag(8, point(0.5, 0.4) + Vector2(20, 0), Vector2(20, 0))
	await wait_frames(10)
	check_result(difference(land_before, angles()).x < -0.05, "dedo mantido continua movendo câmera após pouso")
	touch(8, point(0.5, 0.4), false)
	check_result(arm.spring_length < length_before and arm.spring_length > 4.2, "pouso aproxima a câmera gradualmente (%.2f)" % arm.spring_length)
	await wait_frames(50)
	check_result(absf(arm.spring_length - 4.2) < 0.01 and absf((player.get("camera_pivot") as Node3D).position.y - 1.38) < 0.01, "câmera a pé restaurada")
	check_result(not bool(player.get("drop_control_locked")) and get_viewport().get_camera_3d() == player.get("camera"), "controles normais restaurados após pouso")
	await test_look("após pouso", point(0.5, 0.4), Vector2(40, -20))

	remove_child(ilha)
	ilha.free()
	await wait_frames(2)
	print("DROP_CAMERA_RESULT checks=%d failures=%d" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)
