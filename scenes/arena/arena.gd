extends Node3D
## Arena de Teste 3D do Neo Royale:
## - Plataformas low-poly para testar o Jetpack Duplo EMS da Jade (Farlight 84 clássico)
## - Zona Segura encolhendo progressivamente
## - 4 Bots-alvo elimináveis por tiro (raycast)
## - HUD da Jade com os 3 ícones de habilidades (JETPACK x2/3s, CURA +20 HP/25s, ESQUIVA/ROLAR)

@onready var player: CharacterBody3D = $JadePlayer
@onready var safe_zone_ring: MeshInstance3D = $SafeZoneRing
@onready var target_bots_root: Node3D = $TargetBots
@onready var hud_root: Control = $HUD/Root

var safe_zone_radius: float = 36.0
var min_safe_zone_radius: float = 8.0
var kills: int = 0
var total_bots: int = 4

var hp_bar: ProgressBar = null
var hp_label: Label = null
var jetpack_label: Label = null
var heal_label: Label = null
var roll_label: Label = null
var status_label: Label = null


func _ready() -> void:
	if not (OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios")):
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_spawn_target_bots()
	_build_hud()
	player.hud_updated.connect(_on_player_hud_updated)
	player.shot_fired.connect(_on_player_shot_fired)
	player._emit_hud()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE:
			var next_mode := Input.MOUSE_MODE_VISIBLE if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
			Input.set_mouse_mode(next_mode)
		elif event.keycode == KEY_V:
			_trigger_victory()


func _process(delta: float) -> void:
	safe_zone_radius = maxf(min_safe_zone_radius, safe_zone_radius - delta * 0.45)
	if safe_zone_ring:
		safe_zone_ring.scale = Vector3(safe_zone_radius, 1.0, safe_zone_radius)
	if status_label:
		status_label.text = "ELIMINAÇÕES: %d / %d   |   ZONA SEGURA: %dm   |   [ESC] Cursor   [V] Tela Vitória" % [kills, total_bots, int(safe_zone_radius)]


func _spawn_target_bots() -> void:
	var positions := [
		Vector3(-6, 1.0, -8),
		Vector3(7, 1.0, -10),
		Vector3(13, 5.4, -4),
		Vector3(-13, 4.2, 5),
	]
	for i in range(positions.size()):
		var bot := StaticBody3D.new()
		bot.name = "TargetBot_%d" % i
		bot.position = positions[i]
		bot.set_meta("is_target_bot", true)

		var mesh_inst := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.42
		cap.height = 1.6
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("#FF5A5F")
		mat.emission_enabled = true
		mat.emission = Color("#FF5A5F")
		mat.emission_energy_multiplier = 0.45
		cap.material = mat
		mesh_inst.mesh = cap
		bot.add_child(mesh_inst)

		var col := CollisionShape3D.new()
		var shape := CapsuleShape3D.new()
		shape.radius = 0.45
		shape.height = 1.65
		col.shape = shape
		bot.add_child(col)

		target_bots_root.add_child(bot)


func _on_player_shot_fired(origin: Vector3, direction: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 120.0)
	query.exclude = [player.get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return
	var collider: Object = hit["collider"]
	if collider is Node and collider.has_meta("is_target_bot"):
		collider.queue_free()
		kills += 1
		if kills >= total_bots:
			_trigger_victory()


func _trigger_victory() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	GameState.record_victory(maxi(kills, 1), 3, int(player.get("heals_used")))
	get_tree().change_scene_to_file("res://scenes/ui/victory_screen.tscn")


func _build_hud() -> void:
	# Barra superior de status da partida
	status_label = Label.new()
	status_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	status_label.offset_top = 12
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 16)
	status_label.add_theme_color_override("font_color", Color("#FFFFFF"))
	hud_root.add_child(status_label)

	# Mira central
	var crosshair := Label.new()
	crosshair.text = "+"
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.offset_left = -10
	crosshair.offset_top = -14
	crosshair.offset_right = 10
	crosshair.offset_bottom = 14
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.add_theme_font_size_override("font_size", 24)
	crosshair.add_theme_color_override("font_color", Color("#5CE1E6"))
	hud_root.add_child(crosshair)

	# Controles no canto superior esquerdo
	var help := Label.new()
	help.text = "WASD: Mover | Espaço: Pular | Shift/E: Jetpack
Q: Cura (+20 HP) | C/Ctrl: Esquiva/Rolar | Clique: Atirar"
	help.offset_left = 18
	help.offset_top = 48
	help.add_theme_font_size_override("font_size", 13)
	help.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 0.9))
	hud_root.add_child(help)

	# Botão rápido de voltar / vitória no canto superior direito
	var btn_box := HBoxContainer.new()
	btn_box.anchor_left = 0.78
	btn_box.anchor_right = 0.98
	btn_box.anchor_top = 0.06
	btn_box.anchor_bottom = 0.12
	btn_box.add_theme_constant_override("separation", 8)
	hud_root.add_child(btn_box)

	var win_btn := Button.new()
	win_btn.text = "Vitória / MVP"
	win_btn.pressed.connect(_trigger_victory)
	btn_box.add_child(win_btn)

	var lobby_btn := Button.new()
	lobby_btn.text = "Lobby"
	lobby_btn.pressed.connect(func():
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		if SceneTransition != null:
			SceneTransition.change_scene("res://scenes/lobby/lobby.tscn", "ENTRANDO NO LOBBY...")
		else:
			get_tree().change_scene_to_file("res://scenes/lobby/lobby.tscn")
	)
	btn_box.add_child(lobby_btn)

	# Barra de Vida (inferior esquerdo)
	var hp_panel := VBoxContainer.new()
	hp_panel.anchor_left = 0.03
	hp_panel.anchor_right = 0.28
	hp_panel.anchor_top = 0.85
	hp_panel.anchor_bottom = 0.95
	hud_root.add_child(hp_panel)

	hp_label = Label.new()
	hp_label.text = "JADE • HP 100 / 100"
	hp_label.add_theme_font_size_override("font_size", 15)
	hp_panel.add_child(hp_label)

	hp_bar = ProgressBar.new()
	hp_bar.min_value = 0
	hp_bar.max_value = 100
	hp_bar.value = 100
	hp_bar.custom_minimum_size = Vector2(0, 22)
	hp_panel.add_child(hp_bar)

	# 3 Ícones de Habilidades da Jade (inferior direito, fiel à folha de referência)
	var abil_box := HBoxContainer.new()
	abil_box.anchor_left = 0.56
	abil_box.anchor_right = 0.97
	abil_box.anchor_top = 0.81
	abil_box.anchor_bottom = 0.96
	abil_box.add_theme_constant_override("separation", 12)
	hud_root.add_child(abil_box)

	jetpack_label = _make_ability_card(abil_box, "JETPACK [Shift/E]
x2 • 3s", Color("#5CE1E6"))
	heal_label = _make_ability_card(abil_box, "CURA [Q]
+20 HP • 25s", Color("#4ADE80"))
	roll_label = _make_ability_card(abil_box, "ESQUIVA / ROLAR [C]
Pronto", Color("#F472B6"))


func _make_ability_card(parent: Node, initial_text: String, accent: Color) -> Label:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.10, 0.16, 0.88)
	sb.border_color = accent
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", sb)
	parent.add_child(panel)

	var lbl := Label.new()
	lbl.text = initial_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", accent)
	panel.add_child(lbl)
	return lbl


func _on_player_hud_updated(state: Dictionary) -> void:
	if hp_bar:
		hp_bar.max_value = int(state["max_hp"])
		hp_bar.value = int(state["hp"])
	if hp_label:
		hp_label.text = "JADE • HP %d / %d" % [int(state["hp"]), int(state["max_hp"])]
	if jetpack_label:
		var ch := int(state["jetpack_charges"])
		var rec := float(state["jetpack_recharge"])
		var rec_txt := ("Recarga %.1fs" % rec) if rec > 0.05 else "Pronto"
		jetpack_label.text = "JETPACK [Shift/E]
x%d / %d • %s" % [ch, int(state["jetpack_max"]), rec_txt]
	if heal_label:
		var hc := float(state["heal_cooldown"])
		heal_label.text = "CURA [Q]
+20 HP • %s" % (("Recarga %.0fs" % hc) if hc > 0.1 else "Pronto")
	if roll_label:
		var rc := float(state["roll_cooldown"])
		roll_label.text = "ESQUIVA / ROLAR [C]
%s" % (("Recarga %.1fs" % rc) if rc > 0.1 else "Pronto")
