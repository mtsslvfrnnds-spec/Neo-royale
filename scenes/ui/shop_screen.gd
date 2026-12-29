extends Control
## Loja / Vitrine de Skins v9 — Inspirada no Farlight 84:
## Barra de abas superior limpa, centro livre com Heroína 3D rotacionável em tempo real,
## painel esquerdo translúcido com CTA verde-lima (#C6FF3D), detalhes limpos à direita
## e trilha horizontal de cards com retratos 3D reais na parte inferior.

signal closed

const HEROINA_MODEL_PATH := "res://assets/characters/heroina.glb"
const JETPACK_MODEL_PATH := "res://assets/equipment/jetpack_universal.glb"

const SHOP_TABS: Array[Dictionary] = [
	{"id": "all", "label": "DESTAQUES", "title": "Vitrine", "season": "T5 • DEBUT"},
	{"id": "characters", "label": "PERSONAGENS", "title": "Heroínas", "season": "T5 • ESQUADRÃO"},
	{"id": "skins", "label": "SKINS", "title": "Trajes", "season": "T5 • COLEÇÃO"},
	{"id": "jetpack_skins", "label": "JETPACKS", "title": "Jetpacks", "season": "T5 • PROPULSÃO"},
	{"id": "weapon_skins", "label": "ARMAS", "title": "Arsenal", "season": "T5 • TÁTICO"},
	{"id": "emblems", "label": "EMBLEMAS", "title": "Emblemas", "season": "T5 • HONRA"},
]

const LIME_CTA := Color("#C6FF3D")
const LIME_CTA_HOVER := Color("#D8FF6B")
const DARK_INK := Color("#0F172A")


class _FarlightBackdrop extends Control:
	var accent_color: Color = Color("#8B5CF6")

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 2.0 or h <= 2.0:
			return
		# Gradiente lavanda-cyber estilo vitrine Farlight 84 (limpo e luminoso)
		var bands := 24
		var c_top := Color(0.86, 0.85, 0.96, 1.0)
		var c_mid := Color(0.75, 0.71, 0.92, 1.0)
		var c_bot := Color(0.58, 0.54, 0.84, 1.0)
		for i in range(bands):
			var t0 := float(i) / float(bands)
			var t1 := float(i + 1) / float(bands)
			var col := c_top.lerp(c_mid, t0 * 2.0) if t0 < 0.5 else c_mid.lerp(c_bot, (t0 - 0.5) * 2.0)
			draw_rect(Rect2(0.0, t0 * h, w, (t1 - t0) * h + 1.0), col, true)

		# Painéis geométricos diagonais sutis (referência quadrinhos/cyber do Farlight 84)
		var panel_col := Color(1.0, 1.0, 1.0, 0.10)
		var line_col := Color(1.0, 1.0, 1.0, 0.18)
		var poly1 := PackedVector2Array([
			Vector2(w * 0.24, 0.0), Vector2(w * 0.54, 0.0),
			Vector2(w * 0.44, h), Vector2(w * 0.16, h),
		])
		draw_colored_polygon(poly1, panel_col)
		var poly2 := PackedVector2Array([
			Vector2(w * 0.57, 0.0), Vector2(w * 0.82, 0.0),
			Vector2(w * 0.74, h), Vector2(w * 0.48, h),
		])
		draw_colored_polygon(poly2, Color(1.0, 1.0, 1.0, 0.07))
		draw_line(Vector2(w * 0.24, 0.0), Vector2(w * 0.16, h), line_col, 2.0, true)
		draw_line(Vector2(w * 0.54, 0.0), Vector2(w * 0.44, h), line_col, 2.0, true)
		draw_line(Vector2(w * 0.82, 0.0), Vector2(w * 0.74, h), line_col, 2.0, true)

		# Halo luminoso central atrás da personagem 3D (com acento da raridade selecionada)
		var center := Vector2(w * 0.50, h * 0.48)
		var base_r := minf(w, h) * 0.36
		for k in range(4):
			var frac := 1.0 - float(k) * 0.22
			var a := 0.05 + float(k) * 0.035
			var halo_col := Color(accent_color.r, accent_color.g, accent_color.b, a)
			draw_circle(center, base_r * frac, halo_col)

		# Base luminosa sutil sob os pés
		draw_rect(Rect2(0.0, h * 0.78, w, h * 0.22), Color(0.10, 0.08, 0.22, 0.26), true)


var current_tab: String = "all"
var _selected_id: String = ""
var _current_items: Array[Dictionary] = []
var _tab_buttons: Dictionary = {}
var _card_panels: Dictionary = {}
var _tex_cache: Dictionary = {}

# UI refs
var _backdrop: _FarlightBackdrop
var _coins_lbl: Label
var _gems_lbl: Label
var _season_lbl: Label
var _collection_title_lbl: Label
var _price_box_lbl: Label
var _progress_fill: ColorRect
var _primary_cta_btn: Button
var _secondary_btn: Button
var _status_lbl: Label

# Right panel refs
var _item_name_lbl: Label
var _rarity_pill_host: HBoxContainer
var _item_desc_lbl: Label
var _ability_box: VBoxContainer

# Bottom track refs
var _track_row: HBoxContainer

# 3D Showcase refs
static var _cached_jetpack_scene: PackedScene = null

var _stage_container: SubViewportContainer
var _stage_viewport: SubViewport
var _hero_pivot: Node3D
var _hero_model: Node3D
var _jetpack_node: Node3D
var _jetpack_vfx: JetpackThrusterVFX = null
var _hero_yaw: float = 0.0
var _hero_yaw_target: float = 0.0
var _hero_yaw_vel: float = 0.0
var _dragging: bool = false
var _last_drag_x: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	_backdrop = _FarlightBackdrop.new()
	_backdrop.name = "FarlightBackdrop"
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)

	_build_3d_showcase()
	_build_top_nav()
	_build_left_card()
	_build_right_info()
	_build_bottom_track()

	var inv := get_node_or_null("/root/InventoryManager")
	if inv != null:
		if inv.has_signal("inventory_changed") and not inv.inventory_changed.is_connected(_on_inventory_changed):
			inv.inventory_changed.connect(_on_inventory_changed)
		if inv.has_signal("coins_changed") and not inv.coins_changed.is_connected(_on_coins_changed):
			inv.coins_changed.connect(_on_coins_changed)

	_select_tab(current_tab)


func _exit_tree() -> void:
	if _stage_viewport != null and is_instance_valid(_stage_viewport):
		_stage_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var inv := get_node_or_null("/root/InventoryManager")
	if inv != null:
		if inv.has_signal("inventory_changed") and inv.inventory_changed.is_connected(_on_inventory_changed):
			inv.inventory_changed.disconnect(_on_inventory_changed)
		if inv.has_signal("coins_changed") and inv.coins_changed.is_connected(_on_coins_changed):
			inv.coins_changed.disconnect(_on_coins_changed)
	if _jetpack_vfx != null and is_instance_valid(_jetpack_vfx):
		_jetpack_vfx.detach()
		_jetpack_vfx = null


func _process(delta: float) -> void:
	if _hero_pivot == null:
		return
	if not _dragging:
		if absf(_hero_yaw_vel) > 0.002:
			_hero_yaw += _hero_yaw_vel * delta
			_hero_yaw_target = _hero_yaw
			_hero_yaw_vel = move_toward(_hero_yaw_vel, 0.0, 4.2 * delta)
		else:
			_hero_yaw = lerpf(_hero_yaw, _hero_yaw_target, clampf(delta * 6.5, 0.0, 1.0))
	_hero_pivot.rotation.y = _hero_yaw


func open_tab(tab_id: String) -> void:
	var mapped := tab_id
	if mapped == "currency" or mapped == "featured":
		mapped = "all"
	elif mapped == "jetpacks":
		mapped = "jetpack_skins"
	elif mapped == "weapons" or mapped == "armas":
		mapped = "weapon_skins"
	if _tab_buttons.has(mapped):
		_select_tab(mapped)
	else:
		_select_tab("all")


# ───────────────────────── 3D SHOWCASE ─────────────────────────

func _build_3d_showcase() -> void:
	_stage_container = SubViewportContainer.new()
	_stage_container.name = "FarlightStage3D"
	_stage_container.stretch = true
	if OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios"):
		_stage_container.stretch_shrink = 2
	_stage_container.anchor_left = 0.24
	_stage_container.anchor_right = 0.76
	_stage_container.anchor_top = 0.075
	_stage_container.anchor_bottom = 0.745
	_stage_container.mouse_filter = Control.MOUSE_FILTER_STOP
	_stage_container.mouse_default_cursor_shape = Control.CURSOR_DRAG
	_stage_container.gui_input.connect(_on_stage_gui_input)
	add_child(_stage_container)

	_stage_viewport = SubViewport.new()
	_stage_viewport.name = "ShopHeroViewport"
	_stage_viewport.own_world_3d = true
	_stage_viewport.transparent_bg = true
	_stage_viewport.msaa_3d = Viewport.MSAA_DISABLED if (OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios")) else Viewport.MSAA_2X
	_stage_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_stage_viewport.handle_input_locally = false
	_stage_container.add_child(_stage_viewport)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.88, 0.86, 0.98)
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 0.88
	var we := WorldEnvironment.new()
	we.environment = env
	_stage_viewport.add_child(we)

	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.97, 0.92)
	key.light_energy = 0.92
	key.rotation_degrees = Vector3(-32.0, 26.0, 0.0)
	key.shadow_enabled = false
	_stage_viewport.add_child(key)

	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.45, 0.92, 1.0)
	rim.light_energy = 0.80
	rim.rotation_degrees = Vector3(-16.0, 200.0, 0.0)
	rim.shadow_enabled = false
	_stage_viewport.add_child(rim)

	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.85, 0.82, 1.0)
	fill.light_energy = 0.55
	fill.rotation_degrees = Vector3(-10.0, -45.0, 0.0)
	fill.shadow_enabled = false
	_stage_viewport.add_child(fill)

	var cam := Camera3D.new()
	cam.fov = 26.5
	cam.near = 0.05
	cam.far = 30.0
	_stage_viewport.add_child(cam)
	cam.position = Vector3(0.0, 0.92, 4.15)
	cam.look_at(Vector3(0.0, 0.88, 0.0), Vector3.UP)
	cam.current = true

	_hero_pivot = Node3D.new()
	_hero_pivot.name = "ShopHeroPivot"
	_hero_pivot.position = Vector3.ZERO
	_stage_viewport.add_child(_hero_pivot)

	if ResourceLoader.exists(HEROINA_MODEL_PATH):
		var ps := HeroinaAnimationLoader.get_cached_heroina_scene(HEROINA_MODEL_PATH)
		if ps != null:
			_hero_model = ps.instantiate() as Node3D
			_hero_model.name = "ShopHeroModel"
			_hero_pivot.add_child(_hero_model)
			HeroinaAnimationLoader.attach_to_heroina(_hero_model)
			var ap := _find_anim_player(_hero_model)
			if ap != null and ap.has_animation("Idle"):
				HeroinaAnimationLoader.play_preview_idle(_hero_model)
			_attach_preview_jetpack()


func _attach_preview_jetpack() -> void:
	if _hero_model == null or not is_instance_valid(_hero_model):
		return
	if _cached_jetpack_scene == null and ResourceLoader.exists(JETPACK_MODEL_PATH):
		_cached_jetpack_scene = load(JETPACK_MODEL_PATH) as PackedScene
	var ps := _cached_jetpack_scene
	if ps == null:
		return
	_jetpack_node = ps.instantiate() as Node3D
	if _jetpack_node == null:
		return
	_jetpack_node.name = "PreviewJetpack"
	var socket := _hero_model.find_child("JetpackSocket", true, false) as Node3D
	if socket != null:
		socket.add_child(_jetpack_node)
		_jetpack_node.position = Vector3.ZERO
		_jetpack_node.rotation = Vector3.ZERO
	else:
		_hero_model.add_child(_jetpack_node)
		_jetpack_node.position = Vector3(0.0, 1.12, -0.17)
	var vfx := JetpackThrusterVFX.new()
	vfx.name = "ShopJetpackVFX"
	_jetpack_node.add_child(vfx)
	vfx.attach_to_jetpack(_jetpack_node)
	vfx.set_mode("idle")
	_jetpack_vfx = vfx


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for ch in node.get_children():
		var found := _find_anim_player(ch)
		if found != null:
			return found
	return null


func _on_stage_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			_last_drag_x = mb.position.x
			if mb.pressed:
				_hero_yaw_vel = 0.0
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		var dx := mm.position.x - _last_drag_x
		_last_drag_x = mm.position.x
		_hero_yaw += dx * 0.012
		_hero_yaw_target = _hero_yaw
		_hero_yaw_vel = dx * 0.35
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		_dragging = st.pressed
		_last_drag_x = st.position.x
		if st.pressed:
			_hero_yaw_vel = 0.0
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_dragging = true
		_hero_yaw += sd.relative.x * 0.014
		_hero_yaw_target = _hero_yaw
		_hero_yaw_vel = sd.relative.x * 0.38


# ───────────────────────── TOP NAV BAR ─────────────────────────

func _build_top_nav() -> void:
	var bar := PanelContainer.new()
	bar.name = "FarlightTopBar"
	bar.anchor_left = 0.0
	bar.anchor_right = 1.0
	bar.anchor_top = 0.0
	bar.anchor_bottom = 0.0
	bar.offset_bottom = 58.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.09, 0.14, 0.94)
	sb.border_color = Color(1.0, 1.0, 1.0, 0.12)
	sb.border_width_bottom = 1
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	bar.add_theme_stylebox_override("panel", sb)
	add_child(bar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	bar.add_child(hbox)

	# Botão Voltar (CloseButton obrigatório para verify_project.gd)
	var close_btn := Button.new()
	close_btn.name = "CloseButton"
	close_btn.text = "◀  LOBBY"
	close_btn.custom_minimum_size = Vector2(116, 36)
	close_btn.add_theme_font_size_override("font_size", 13)
	close_btn.add_theme_color_override("font_color", Color.WHITE)
	var sb_close := StyleBoxFlat.new()
	sb_close.bg_color = Color(1.0, 1.0, 1.0, 0.10)
	sb_close.border_color = Color(1.0, 1.0, 1.0, 0.24)
	sb_close.set_border_width_all(1)
	sb_close.set_corner_radius_all(8)
	close_btn.add_theme_stylebox_override("normal", sb_close)
	var sb_close_h := sb_close.duplicate()
	sb_close_h.bg_color = Color(1.0, 1.0, 1.0, 0.20)
	close_btn.add_theme_stylebox_override("hover", sb_close_h)
	close_btn.add_theme_stylebox_override("pressed", sb_close_h)
	close_btn.pressed.connect(_on_close_pressed)
	hbox.add_child(close_btn)

	var sp_l := Control.new()
	sp_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(sp_l)

	# Abas centrais estilo Farlight 84
	var tabs_row := HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 6)
	hbox.add_child(tabs_row)

	for t in SHOP_TABS:
		var tid := str(t["id"])
		var tb := Button.new()
		tb.name = "ShopTab_" + tid
		tb.text = str(t["label"])
		tb.custom_minimum_size = Vector2(110, 36)
		tb.add_theme_font_size_override("font_size", 12)
		tb.pressed.connect(func() -> void:
			_select_tab(tid)
		)
		tabs_row.add_child(tb)
		_tab_buttons[tid] = tb

	var sp_r := Control.new()
	sp_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(sp_r)

	# Moedas + Gemas no canto superior direito
	var curr_row := HBoxContainer.new()
	curr_row.add_theme_constant_override("separation", 8)
	hbox.add_child(curr_row)

	var coin_pill := PanelContainer.new()
	coin_pill.add_theme_stylebox_override("panel", NeoUITheme.make_box(Color(0.18, 0.14, 0.04, 0.92), Color("#FACC15"), 1, 8, 12, 4))
	curr_row.add_child(coin_pill)
	_coins_lbl = Label.new()
	_coins_lbl.add_theme_font_size_override("font_size", 13)
	_coins_lbl.add_theme_color_override("font_color", Color("#FDE047"))
	coin_pill.add_child(_coins_lbl)

	var gem_pill := PanelContainer.new()
	gem_pill.add_theme_stylebox_override("panel", NeoUITheme.make_box(Color(0.05, 0.18, 0.24, 0.92), Color("#38BDF8"), 1, 8, 12, 4))
	curr_row.add_child(gem_pill)
	_gems_lbl = Label.new()
	_gems_lbl.add_theme_font_size_override("font_size", 13)
	_gems_lbl.add_theme_color_override("font_color", Color("#7DD3FC"))
	gem_pill.add_child(_gems_lbl)


func _style_farlight_tab(btn: Button, active: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	if active:
		sb.bg_color = Color(0.98, 0.98, 1.0, 0.96)
		sb.border_color = LIME_CTA
		sb.border_width_bottom = 3
		btn.add_theme_color_override("font_color", DARK_INK)
		btn.add_theme_color_override("font_hover_color", DARK_INK)
	else:
		sb.bg_color = Color(1.0, 1.0, 1.0, 0.05)
		sb.border_color = Color(1.0, 1.0, 1.0, 0.0)
		btn.add_theme_color_override("font_color", Color(0.84, 0.87, 0.94))
		btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_stylebox_override("normal", sb)
	var sb_h := sb.duplicate()
	if not active:
		sb_h.bg_color = Color(1.0, 1.0, 1.0, 0.14)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)


# ───────────────────────── LEFT FROSTED CARD (FARLIGHT 84) ─────────────────────────

func _build_left_card() -> void:
	var card := PanelContainer.new()
	card.name = "FarlightLeftCard"
	card.anchor_left = 0.025
	card.anchor_right = 0.255
	card.anchor_top = 0.135
	card.anchor_bottom = 0.675
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.92, 0.91, 0.98, 0.78)
	sb.border_color = Color(1.0, 1.0, 1.0, 0.75)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 18
	sb.content_margin_bottom = 16
	sb.shadow_color = Color(0.15, 0.12, 0.35, 0.18)
	sb.shadow_size = 16
	card.add_theme_stylebox_override("panel", sb)
	add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	_season_lbl = Label.new()
	_season_lbl.text = "T5 • DEBUT"
	_season_lbl.add_theme_font_size_override("font_size", 13)
	_season_lbl.add_theme_color_override("font_color", Color("#334155"))
	vb.add_child(_season_lbl)

	_collection_title_lbl = Label.new()
	_collection_title_lbl.text = "Vitrine"
	_collection_title_lbl.add_theme_font_size_override("font_size", 34)
	_collection_title_lbl.add_theme_color_override("font_color", DARK_INK)
	vb.add_child(_collection_title_lbl)

	var sub := Label.new()
	sub.text = "TEMPORADA 05 • ILHA VERDE"
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", Color("#64748B"))
	vb.add_child(sub)

	# Box de preço / status
	var price_panel := PanelContainer.new()
	var sb_p := StyleBoxFlat.new()
	sb_p.bg_color = Color(0.12, 0.14, 0.24, 0.10)
	sb_p.border_color = Color(0.12, 0.14, 0.24, 0.18)
	sb_p.set_border_width_all(1)
	sb_p.set_corner_radius_all(8)
	sb_p.content_margin_left = 12
	sb_p.content_margin_right = 12
	sb_p.content_margin_top = 8
	sb_p.content_margin_bottom = 8
	price_panel.add_theme_stylebox_override("panel", sb_p)
	vb.add_child(price_panel)

	var pvb := VBoxContainer.new()
	pvb.add_theme_constant_override("separation", 6)
	price_panel.add_child(pvb)

	_price_box_lbl = Label.new()
	_price_box_lbl.text = "🪙 1.500 MOEDAS"
	_price_box_lbl.add_theme_font_size_override("font_size", 15)
	_price_box_lbl.add_theme_color_override("font_color", DARK_INK)
	pvb.add_child(_price_box_lbl)

	var prog_track := ColorRect.new()
	prog_track.custom_minimum_size = Vector2(0, 6)
	prog_track.color = Color(0.10, 0.12, 0.22, 0.18)
	pvb.add_child(prog_track)

	_progress_fill = ColorRect.new()
	_progress_fill.anchor_top = 0.0
	_progress_fill.anchor_bottom = 1.0
	_progress_fill.anchor_left = 0.0
	_progress_fill.anchor_right = 1.0
	_progress_fill.color = Color("#7C3AED")
	prog_track.add_child(_progress_fill)

	# Botão secundário claro (estilo "BUY" branco do Farlight 84)
	_secondary_btn = Button.new()
	_secondary_btn.name = "RotatePreviewButton"
	_secondary_btn.text = "GIRAR 180°  (COSTAS / JETPACK)"
	_secondary_btn.custom_minimum_size = Vector2(0, 40)
	_secondary_btn.add_theme_font_size_override("font_size", 12)
	_secondary_btn.add_theme_color_override("font_color", DARK_INK)
	var sb_sec := StyleBoxFlat.new()
	sb_sec.bg_color = Color(0.99, 0.99, 1.0, 0.95)
	sb_sec.border_color = Color(0.15, 0.18, 0.28, 0.20)
	sb_sec.set_border_width_all(1)
	sb_sec.set_corner_radius_all(8)
	_secondary_btn.add_theme_stylebox_override("normal", sb_sec)
	var sb_sec_h := sb_sec.duplicate()
	sb_sec_h.bg_color = Color(1.0, 1.0, 1.0, 1.0)
	_secondary_btn.add_theme_stylebox_override("hover", sb_sec_h)
	_secondary_btn.add_theme_stylebox_override("pressed", sb_sec_h)
	_secondary_btn.pressed.connect(func() -> void:
		_hero_yaw_target += PI
		if SoundManager:
			SoundManager.play_sfx("ui_click")
	)
	vb.add_child(_secondary_btn)

	# Botão principal VERDE-LIMA vibrante (#C6FF3D — assinatura Farlight 84!)
	_primary_cta_btn = Button.new()
	_primary_cta_btn.name = "FarlightPrimaryCTA"
	_primary_cta_btn.text = "DESBLOQUEAR"
	_primary_cta_btn.custom_minimum_size = Vector2(0, 50)
	_primary_cta_btn.add_theme_font_size_override("font_size", 16)
	_primary_cta_btn.add_theme_color_override("font_color", DARK_INK)
	_primary_cta_btn.add_theme_color_override("font_hover_color", DARK_INK)
	_primary_cta_btn.add_theme_color_override("font_pressed_color", DARK_INK)
	var sb_cta := StyleBoxFlat.new()
	sb_cta.bg_color = LIME_CTA
	sb_cta.border_color = Color("#9AE61A")
	sb_cta.set_border_width_all(2)
	sb_cta.set_corner_radius_all(8)
	sb_cta.shadow_color = Color(0.65, 0.95, 0.15, 0.32)
	sb_cta.shadow_size = 10
	_primary_cta_btn.add_theme_stylebox_override("normal", sb_cta)
	var sb_cta_h := sb_cta.duplicate()
	sb_cta_h.bg_color = LIME_CTA_HOVER
	_primary_cta_btn.add_theme_stylebox_override("hover", sb_cta_h)
	_primary_cta_btn.add_theme_stylebox_override("pressed", sb_cta_h)
	_primary_cta_btn.pressed.connect(_on_primary_cta_pressed)
	vb.add_child(_primary_cta_btn)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sp)

	# Rodapé de bônus + status
	var bonus_box := PanelContainer.new()
	var sb_b := StyleBoxFlat.new()
	sb_b.bg_color = Color(0.45, 0.38, 0.72, 0.22)
	sb_b.set_corner_radius_all(8)
	sb_b.content_margin_left = 10
	sb_b.content_margin_right = 10
	sb_b.content_margin_top = 8
	sb_b.content_margin_bottom = 8
	bonus_box.add_theme_stylebox_override("panel", sb_b)
	vb.add_child(bonus_box)

	_status_lbl = Label.new()
	_status_lbl.text = "APLICADO NO LOBBY E NA ILHA VERDE"
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.add_theme_color_override("font_color", Color("#1E293B"))
	bonus_box.add_child(_status_lbl)


# ───────────────────────── RIGHT INFO PANEL (CLEAN) ─────────────────────────

func _build_right_info() -> void:
	var panel := PanelContainer.new()
	panel.name = "FarlightRightInfo"
	panel.anchor_left = 0.755
	panel.anchor_right = 0.975
	panel.anchor_top = 0.165
	panel.anchor_bottom = 0.66
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.94, 0.93, 0.99, 0.62)
	sb.border_color = Color(1.0, 1.0, 1.0, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 16
	sb.content_margin_bottom = 14
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	_item_name_lbl = Label.new()
	_item_name_lbl.text = "Nyx Eclipse"
	_item_name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_item_name_lbl.add_theme_font_size_override("font_size", 24)
	_item_name_lbl.add_theme_color_override("font_color", DARK_INK)
	vb.add_child(_item_name_lbl)

	_rarity_pill_host = HBoxContainer.new()
	_rarity_pill_host.add_theme_constant_override("separation", 8)
	vb.add_child(_rarity_pill_host)

	_item_desc_lbl = Label.new()
	_item_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_item_desc_lbl.add_theme_font_size_override("font_size", 12)
	_item_desc_lbl.add_theme_color_override("font_color", Color("#334155"))
	vb.add_child(_item_desc_lbl)

	_ability_box = VBoxContainer.new()
	_ability_box.add_theme_constant_override("separation", 6)
	vb.add_child(_ability_box)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sp)

	var hint := Label.new()
	hint.text = "⇄ Arraste no centro para girar 360°"
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color("#475569"))
	vb.add_child(hint)


# ───────────────────────── BOTTOM HORIZONTAL REWARD TRACK ─────────────────────────

func _build_bottom_track() -> void:
	var track_bg := PanelContainer.new()
	track_bg.name = "FarlightBottomTrack"
	track_bg.anchor_left = 0.025
	track_bg.anchor_right = 0.975
	track_bg.anchor_top = 0.725
	track_bg.anchor_bottom = 0.965
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.11, 0.18, 0.76)
	sb.border_color = Color(1.0, 1.0, 1.0, 0.20)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	track_bg.add_theme_stylebox_override("panel", sb)
	add_child(track_bg)

	var outer_vb := VBoxContainer.new()
	outer_vb.add_theme_constant_override("separation", 6)
	track_bg.add_child(outer_vb)

	var hdr := HBoxContainer.new()
	outer_vb.add_child(hdr)
	var tag := PanelContainer.new()
	var sb_t := StyleBoxFlat.new()
	sb_t.bg_color = LIME_CTA
	sb_t.set_corner_radius_all(4)
	sb_t.content_margin_left = 8
	sb_t.content_margin_right = 8
	sb_t.content_margin_top = 2
	sb_t.content_margin_bottom = 2
	tag.add_theme_stylebox_override("panel", sb_t)
	hdr.add_child(tag)
	var tag_lbl := Label.new()
	tag_lbl.text = "TRILHA DA VITRINE"
	tag_lbl.add_theme_font_size_override("font_size", 10)
	tag_lbl.add_theme_color_override("font_color", DARK_INK)
	tag.add_child(tag_lbl)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(sp)

	var tip := Label.new()
	tip.text = "Toque em um card para visualizar em 3D"
	tip.add_theme_font_size_override("font_size", 11)
	tip.add_theme_color_override("font_color", Color("#CBD5E1"))
	hdr.add_child(tip)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer_vb.add_child(scroll)

	_track_row = HBoxContainer.new()
	_track_row.add_theme_constant_override("separation", 10)
	scroll.add_child(_track_row)


# ───────────────────────── LOGIC & LIVE SYNC ─────────────────────────

func _on_coins_changed(_v: int) -> void:
	_update_currency()


func _on_inventory_changed() -> void:
	_rebuild_track()
	_refresh_selected_panels()


func _update_currency() -> void:
	var inv := get_node_or_null("/root/InventoryManager")
	var c := int(inv.get("coins")) if inv != null else (int(GameState.coins) if GameState else 0)
	var g := int(GameState.gems) if GameState else 0
	if _coins_lbl != null:
		_coins_lbl.text = "🪙  %d" % c
	if _gems_lbl != null:
		_gems_lbl.text = "💎  %d" % g


func _select_tab(tab_id: String) -> void:
	current_tab = tab_id
	for tid in _tab_buttons.keys():
		_style_farlight_tab(_tab_buttons[tid] as Button, tid == tab_id)
	for t in SHOP_TABS:
		if str(t["id"]) == tab_id:
			if _season_lbl != null:
				_season_lbl.text = str(t["season"])
			if _collection_title_lbl != null:
				_collection_title_lbl.text = str(t["title"])
			break

	var inv := get_node_or_null("/root/InventoryManager")
	_current_items.clear()
	if inv != null and inv.has_method("get_catalog_items_for_shop_tab"):
		var query_tab := "characters" if tab_id == "skins" else tab_id
		var raw: Array = inv.call("get_catalog_items_for_shop_tab", query_tab)
		for it in raw:
			if typeof(it) == TYPE_DICTIONARY:
				_current_items.append(it as Dictionary)

	if not _current_items.is_empty():
		var found_prev := false
		for it in _current_items:
			if str(it.get("id", "")) == _selected_id:
				found_prev = true
				break
		if not found_prev:
			_selected_id = str(_current_items[0].get("id", ""))
	else:
		_selected_id = ""

	_rebuild_track()
	_refresh_selected_panels()


func _rebuild_track() -> void:
	_update_currency()
	_card_panels.clear()
	for ch in _track_row.get_children():
		ch.queue_free()

	var inv := get_node_or_null("/root/InventoryManager")
	for item in _current_items:
		var iid := str(item.get("id", ""))
		var slot := str(item.get("slot", ""))
		var owned := bool(inv.call("is_owned", iid)) if inv != null else false
		var equipped := (str(inv.call("get_equipped", slot)) == iid) if inv != null else false
		var card := _build_track_card(item, owned, equipped, iid == _selected_id)
		_track_row.add_child(card)
		_card_panels[iid] = card


func _build_track_card(item: Dictionary, owned: bool, equipped: bool, selected: bool) -> Control:
	var iid := str(item.get("id", ""))
	var raw_r := str(item.get("rarity", "comum"))
	var rcol := NeoUITheme.rarity_color(raw_r)
	var price := int(item.get("price", 0))

	var btn := Button.new()
	btn.name = "TrackCard_" + iid
	btn.custom_minimum_size = Vector2(108, 114)
	btn.flat = true
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.pressed.connect(func() -> void:
		_selected_id = iid
		if SoundManager:
			SoundManager.play_sfx("ui_click")
		_rebuild_track()
		_refresh_selected_panels()
	)

	var frame := PanelContainer.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.17, 0.27, 0.96) if selected else Color(0.12, 0.13, 0.21, 0.92)
	sb.border_color = LIME_CTA if selected else Color(rcol.r, rcol.g, rcol.b, 0.55)
	sb.set_border_width_all(3 if selected else 1)
	sb.border_width_bottom = 5
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	frame.add_theme_stylebox_override("panel", sb)
	btn.add_child(frame)

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 3)
	frame.add_child(vb)

	var tex_rect := TextureRect.new()
	tex_rect.custom_minimum_size = Vector2(96, 74)
	tex_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tex_rect.texture = _load_portrait(str(item.get("icon_path", "")))
	vb.add_child(tex_rect)

	var foot := HBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(foot)

	var nm := Label.new()
	nm.text = str(item.get("name", iid)).split(" ")[0]
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.clip_text = true
	nm.add_theme_font_size_override("font_size", 10)
	nm.add_theme_color_override("font_color", Color.WHITE)
	foot.add_child(nm)

	var st := Label.new()
	st.add_theme_font_size_override("font_size", 10)
	if equipped:
		st.text = "★"
		st.add_theme_color_override("font_color", LIME_CTA)
	elif owned:
		st.text = "✓"
		st.add_theme_color_override("font_color", Color("#34D399"))
	else:
		st.text = "%d" % price
		st.add_theme_color_override("font_color", Color("#FDE047"))
	foot.add_child(st)

	return btn


func _load_portrait(path: String) -> Texture2D:
	if path == "":
		return null
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null:
		var abs_p := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_p):
			var img := Image.load_from_file(abs_p)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		_tex_cache[path] = tex
	return tex


func _get_selected_item() -> Dictionary:
	for it in _current_items:
		if str(it.get("id", "")) == _selected_id:
			return it
	return _current_items[0] if not _current_items.is_empty() else {}


func _refresh_selected_panels() -> void:
	_update_currency()
	var item := _get_selected_item()
	if item.is_empty():
		return

	var iid := str(item.get("id", ""))
	var slot := str(item.get("slot", ""))
	var raw_r := str(item.get("rarity", "comum"))
	var rcol := NeoUITheme.rarity_color(raw_r)
	var price := int(item.get("price", 0))

	if _backdrop != null:
		_backdrop.accent_color = rcol
		_backdrop.queue_redraw()

	var inv := get_node_or_null("/root/InventoryManager")
	var owned := bool(inv.call("is_owned", iid)) if inv != null else false
	var equipped := (str(inv.call("get_equipped", slot)) == iid) if inv != null else false
	var my_coins := int(inv.get("coins")) if inv != null else 0

	# Atualiza Painel Esquerdo
	if equipped:
		_price_box_lbl.text = "★ ITEM EQUIPADO NO LOBBY"
		_progress_fill.anchor_right = 1.0
		_progress_fill.color = Color("#16A34A")
		_primary_cta_btn.text = "✓  EQUIPADO"
		_primary_cta_btn.disabled = true
	elif owned:
		_price_box_lbl.text = "✓ ITEM DESBLOQUEADO"
		_progress_fill.anchor_right = 1.0
		_progress_fill.color = Color("#0284C7")
		_primary_cta_btn.text = "EQUIPAR AGORA"
		_primary_cta_btn.disabled = false
	else:
		_price_box_lbl.text = "🪙  %d MOEDAS" % price
		var ratio := clampf(float(my_coins) / float(maxi(price, 1)), 0.08, 1.0)
		_progress_fill.anchor_right = ratio
		_progress_fill.color = Color("#16A34A") if my_coins >= price else Color("#7C3AED")
		_primary_cta_btn.text = "DESBLOQUEAR • %d" % price
		_primary_cta_btn.disabled = false

	# Atualiza Painel Direito
	_item_name_lbl.text = str(item.get("name", iid))
	for ch in _rarity_pill_host.get_children():
		ch.queue_free()
	_rarity_pill_host.add_child(NeoUITheme.make_rarity_badge(raw_r))
	var cat_lbl := Label.new()
	cat_lbl.text = str(item.get("subtitle", str(item.get("category", "")).to_upper()))
	cat_lbl.add_theme_font_size_override("font_size", 11)
	cat_lbl.add_theme_color_override("font_color", Color("#475569"))
	_rarity_pill_host.add_child(cat_lbl)

	_item_desc_lbl.text = str(item.get("description", item.get("desc", "")))

	for ch in _ability_box.get_children():
		ch.queue_free()
	if slot == "character" and HeroinaSkinApplier.CHARACTER_ABILITIES.has(iid):
		var ab: Dictionary = HeroinaSkinApplier.CHARACTER_ABILITIES[iid]
		_add_ability_row("PASSIVA • " + str(ab.get("passive_name", "")), str(ab.get("passive_desc", "")), Color("#0EA5E9"))
		_add_ability_row("ATIVA • " + str(ab.get("active_name", "")), str(ab.get("active_desc", "")), Color("#7C3AED"))

	# Atualiza Preview 3D em tempo real!
	_apply_3d_preview(item)


func _add_ability_row(title: String, desc: String, accent: Color) -> void:
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 1.0, 1.0, 0.55)
	sb.border_color = accent
	sb.border_width_left = 3
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 8
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	box.add_theme_stylebox_override("panel", sb)
	_ability_box.add_child(box)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	box.add_child(vb)

	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 11)
	t.add_theme_color_override("font_color", accent.darkened(0.25))
	vb.add_child(t)

	var d := Label.new()
	d.text = desc
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.add_theme_font_size_override("font_size", 11)
	d.add_theme_color_override("font_color", Color("#334155"))
	vb.add_child(d)


func _apply_3d_preview(item: Dictionary) -> void:
	if _hero_model == null or not is_instance_valid(_hero_model):
		return
	var inv := get_node_or_null("/root/InventoryManager")
	var iid := str(item.get("id", ""))
	var slot := str(item.get("slot", ""))

	var char_id := str(inv.call("get_equipped_character_id")) if (inv != null and inv.has_method("get_equipped_character_id")) else "char_ayla"
	var jp_id := str(inv.call("get_equipped_jetpack_skin_id")) if (inv != null and inv.has_method("get_equipped_jetpack_skin_id")) else "jetpack_universal"

	if slot == "character":
		char_id = iid
		_hero_yaw_target = 0.0
		_hero_yaw = 0.0
	elif slot == "jetpack_skin":
		jp_id = iid
		_hero_yaw_target = 2.65 # Gira suavemente para exibir o Jetpack 3D nas costas!
	else:
		_hero_yaw_target = 0.0

	HeroinaSkinApplier.apply_character_skin(_hero_model, char_id)
	if _jetpack_node != null and is_instance_valid(_jetpack_node):
		HeroinaSkinApplier.apply_jetpack_skin(_jetpack_node, jp_id)


func _on_primary_cta_pressed() -> void:
	var item := _get_selected_item()
	if item.is_empty():
		return
	var inv := get_node_or_null("/root/InventoryManager")
	if inv == null:
		return
	var iid := str(item.get("id", ""))
	var slot := str(item.get("slot", ""))
	if bool(inv.call("is_owned", iid)):
		inv.call("equip_slot", slot, iid)
		if SoundManager:
			SoundManager.play_sfx("ui_click")
		_status_lbl.text = "✓ %s equipado no Lobby e Arena!" % str(item.get("name", iid))
	else:
		var res: Dictionary = inv.call("purchase_catalog_item", iid)
		if bool(res.get("ok", false)):
			inv.call("equip_slot", slot, iid)
			if SoundManager:
				SoundManager.play_sfx("victory_fanfare")
			_status_lbl.text = "★ %s desbloqueado e equipado!" % str(item.get("name", iid))
		else:
			if SoundManager:
				SoundManager.play_sfx("ui_click")
			_status_lbl.text = "⚠ " + str(res.get("msg", "Moedas insuficientes."))
	_rebuild_track()
	_refresh_selected_panels()


func _on_close_pressed() -> void:
	if SoundManager:
		SoundManager.play_sfx("ui_click")
	if _stage_viewport != null and is_instance_valid(_stage_viewport):
		_stage_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	closed.emit()
	queue_free()
