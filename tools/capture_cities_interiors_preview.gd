extends Node

const OUT_DIR := "res://previews/"

func _ready() -> void:
	call_deferred("_run")

func _wait_frames(n: int = 5) -> void:
	for _i in range(n):
		await get_tree().process_frame

func _save_shot(filename: String) -> void:
	await _wait_frames(6)
	var img := get_viewport().get_texture().get_image()
	if img != null:
		var abs_path := ProjectSettings.globalize_path(OUT_DIR + filename)
		var err := img.save_png(abs_path)
		print("[CAPTURE_CITIES] ", filename, " -> err=", err, " size=", img.get_width(), "x", img.get_height())

func _hide_hud(iv: Node) -> void:
	for ch in iv.get_children():
		if ch is CanvasLayer:
			(ch as CanvasLayer).visible = false

func _run() -> void:
	var iv_ps := load("res://scenes/arena/ilha_verde.tscn") as PackedScene
	var iv := iv_ps.instantiate()
	add_child(iv)
	await _wait_frames(6)

	if iv.has_method("configure_cities_preview"):
		iv.call("configure_cities_preview")
	_hide_hud(iv)
	await _wait_frames(6)

	var cam := Camera3D.new()
	cam.name = "PreviewShowcaseCam"
	cam.fov = 62.0
	cam.far = 1600.0
	add_child(cam)
	cam.current = true

	var cb := iv.get_node_or_null("FortniteCitiesBuilder")
	var ts_node := cb.get_node_or_null("City_TorresSolares") as Node3D if cb else null
	var cn_node := cb.get_node_or_null("City_CidadeNeon") as Node3D if cb else null
	var vc_node := cb.get_node_or_null("City_VilaCentral") as Node3D if cb else null

	var ts_b0 := ts_node.find_child("EnterableBuilding_0", false, false) as Node3D if ts_node else null
	var ts_b1 := ts_node.find_child("EnterableBuilding_1", false, false) as Node3D if ts_node else null
	var cn_b0 := cn_node.find_child("EnterableBuilding_6", false, false) as Node3D if cn_node else null
	var vc_b2 := vc_node.find_child("EnterableBuilding_13", false, false) as Node3D if vc_node else null

	# Shot 1: TORRES SOLARES (avenida aberta sem telhado tampando a frente, mostrando ruas, fachadas, telhados e portas abertas)
	var ts_y := ts_b0.global_position.y if ts_b0 else 20.0
	cam.global_position = Vector3(210.0, ts_y + 18.0, 122.0)
	cam.look_at(Vector3(210.0, ts_y + 6.0, 62.0), Vector3.UP)
	await _save_shot("_tmp_torres_solares.png")

	# Shot 2: CIDADE NEON (avenida principal, portal neon, contêineres metálicos, prédios futuristas com portas abertas)
	var cn_y := cn_b0.global_position.y if cn_b0 else 20.0
	cam.global_position = Vector3(-190.0, cn_y + 14.0, -182.0)
	cam.look_at(Vector3(-190.0, cn_y + 6.0, -238.0), Vector3.UP)
	await _save_shot("_tmp_cidade_neon.png")

	# Shot 3: VILA CENTRAL (casas coloridas com telhas terracota/ciano + parque verde + fonte)
	var vc_y := vc_b2.global_position.y if vc_b2 else 10.0
	cam.global_position = Vector3(-102.0, vc_y + 22.0, 265.0)
	cam.look_at(Vector3(-148.0, vc_y + 3.0, 245.0), Vector3.UP)
	await _save_shot("_tmp_vila_central.png")

	# Shot 4 & 5: INTERIOR ENTRÁVEL SECO E ENSOLARADO (Casa da Vila Central EnterableBuilding_13 ou Torres Solares EnterableBuilding_1)
	var target_b := vc_b2 if vc_b2 != null else ts_b1
	if target_b != null:
		var bp := target_b.global_position
		print("[CAPTURE_CITIES] Dry interior target=", target_b.name, " pos=", bp)
		cam.fov = 72.0
		# Vista de fora entrando pela porta aberta (d=11 -> porta em +5.5)
		cam.global_position = Vector3(bp.x - 0.15, bp.y + 1.65, bp.z + 7.8)
		cam.look_at(Vector3(bp.x + 0.3, bp.y + 1.15, bp.z - 2.0), Vector3.UP)
		await _save_shot("_tmp_interior_doorway.png")

		# Vista de dentro mostrando piso de madeira, paredes internas, tapete, mesa com loot, baú, caixotes, estante e sofá!
		cam.fov = 76.0
		cam.global_position = Vector3(bp.x - 4.3, bp.y + 2.1, bp.z + 3.6)
		cam.look_at(Vector3(bp.x + 1.4, bp.y + 0.9, bp.z - 2.2), Vector3.UP)
		await _save_shot("_tmp_interior_inside.png")

	iv.queue_free()
	await _wait_frames(2)
	print("[CAPTURE_CITIES] ALL_DONE")
	get_tree().quit(0)
