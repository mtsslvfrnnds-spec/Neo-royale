extends Control
## Lobby Oficial do Neo Royale — montado pixel a pixel com os recortes de
## assets/ui/lobby_exact/ + layout_coords.json, com a Jade 3D giratória (360°) no pedestal central.

const EXACT_DIR := "res://assets/ui/lobby_exact/"
const LAYOUT_PATH := "res://assets/ui/lobby_exact/layout_coords.json"
const SRC_W := 2096.0
const SRC_H := 1184.0

const SCENE_PATHS := {
	"shop": "res://scenes/ui/shop_screen.tscn",
	"missions": "res://scenes/ui/missions_screen.tscn",
	"inventory": "res://scenes/ui/inventory_screen.tscn",
	"characters": "res://scenes/ui/characters_screen.tscn",
	"battle_pass": "res://scenes/ui/battle_pass_screen.tscn",
	"mode_selector": "res://scenes/ui/mode_selector_modal.tscn",
	"events": "res://scenes/ui/events_modal.tscn",
	"squad": "res://scenes/ui/squad_modal.tscn",
	"profile": "res://scenes/ui/profile_modal.tscn",
	"ranked": "res://scenes/ui/ranked_modal.tscn",
	"mail": "res://scenes/ui/mail_modal.tscn",
	"settings": "res://scenes/ui/settings_modal.tscn",
	"rooms": "res://scenes/ui/rooms_modal.tscn",
	"friends": "res://scenes/ui/friends_modal.tscn",
	"login": "res://scenes/ui/login_screen.tscn",
}

const RANK_ICON_PATHS := {
	"bronze": "res://assets/ui/ranks/bronze.png",
	"prata": "res://assets/ui/ranks/prata.png",
	"ouro": "res://assets/ui/ranks/ouro.png",
	"diamante": "res://assets/ui/ranks/diamante.png",
	"mitico": "res://assets/ui/ranks/mitico.png",
	"mítico": "res://assets/ui/ranks/mitico.png",
	"radiante": "res://assets/ui/ranks/radiante.png",
	"apex": "res://assets/ui/ranks/apex.png",
}

## Os 3 botões "+" de squad (o recorte squad_plus_btn.png foi casado com a arte oficial nas 3 posições).
const SQUAD_PLUS_RECTS := [
	[603.0, 670.0, 174.0, 189.0],
	[1153.0, 670.0, 174.0, 189.0],
	[1354.0, 670.0, 174.0, 189.0],
]

var _layout: Dictionary = {}
var _modal_host: Control
var _active_modal: Node = null
var _menu_popup: PanelContainer
var _maintenance_overlay: Control
var _maintenance_msg_lbl: Label
var _maintenance_eta_lbl: Label
var _maintenance_status_lbl: Label
var _maintenance_close_preview_btn: Button
var _maintenance_is_local_preview: bool = false

var _rank_icon_rect: TextureRect
var _rank_name_lbl: Label
var _rank_pts_lbl: Label
var _rank_bar_fill: ColorRect
var _rank_bar_track: Control
var _squad_count_lbl: Label
var _server_lbl: Label
var _mail_dot: Control
var _bp_dot: Control
var _pedestal_btns: Array[Button] = []
var _pedestal_tags: Array[Label] = []
var _pedestal_checks: Array[Label] = []
var _play_btn: Button = null
var _play_art: TextureRect = null
var _toque_art: TextureRect = null
var _play_pulse_t: float = 0.0
var _play_hovered: bool = false
var _server_pill_panel: PanelContainer = null
var _server_pill_sb: StyleBoxFlat = null
var _friends_badge_lbl: Label = null
var _mode_solo_btn: Button = null
var _mode_duo_btn: Button = null
var _duo_status_lbl: Label = null

# ── Jade 3D preview ──
var _jade_stage: SubViewportContainer = null
var _jade_viewport: SubViewport = null
var _jade_pivot: Node3D = null
var _jade_model: Node3D = null
var _pedestal_jetpack: Node3D = null
var _pedestal_jetpack_vfx: JetpackThrusterVFX = null
var _coins_value_lbl: Label = null
var _jade_yaw: float = 0.0
var _jade_yaw_vel: float = 0.0
var _jade_dragging: bool = false
var _jade_drag_index: int = -1
var _font_italic: Font = null
var _font_regular: Font = null
var _signal_bars: Control = null

# ── Conta, Atualizador e Parceiro Duo 3D no 2º Pedestal (v12) ──
var _account_id_badge: Label = null
var _update_banner_btn: Button = null
var _partner_stage: SubViewportContainer = null
var _partner_viewport: SubViewport = null
var _partner_pivot: Node3D = null
var _partner_model: Node3D = null
var _partner_tag_panel: PanelContainer = null
var _partner_name_lbl: Label = null
var _partner_meta_lbl: Label = null
var _partner_applied_char: String = ""



class _PersonIcon extends Control:
	func _draw() -> void:
		var w := size.x
		var h := size.y
		var c := Color(0.95, 0.97, 1.0, 0.95)
		draw_circle(Vector2(w * 0.5, h * 0.30), w * 0.20, c)
		var body := PackedVector2Array()
		var cx := w * 0.5
		var top := h * 0.56
		for i in range(17):
			var ang := PI + PI * float(i) / 16.0
			body.append(Vector2(cx + cos(ang) * w * 0.36, top + sin(ang) * h * 0.10))
		body.append(Vector2(cx + w * 0.36, h * 0.92))
		body.append(Vector2(cx - w * 0.36, h * 0.92))
		draw_colored_polygon(body, c)


class _SignalBars extends Control:
	var bar_color: Color = Color("#34D399")

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var n := 4
		var gap := w * 0.08
		var bw := (w - gap * float(n - 1)) / float(n)
		for i in range(n):
			var bh := h * (0.32 + 0.22 * float(i))
			draw_rect(Rect2(float(i) * (bw + gap), h - bh, bw, bh), bar_color)


func _ready() -> void:
	_load_layout()
	_load_fonts()
	_build_background()
	_build_jade_stage()
	_build_partner_stage()
	_build_top_left()
	_build_rank_block()
	_build_top_center()
	_build_top_right()
	_build_right_sidebar()
	_build_center_pedestals_and_play()
	_build_bottom_left()
	_build_bottom_nav()
	_build_menu_popup()
	_build_modal_host()
	_build_update_banner()
	_build_maintenance_overlay()

	var inv_mgr := get_node_or_null("/root/InventoryManager")
	if inv_mgr != null:
		if inv_mgr.has_signal("equipment_changed"):
			inv_mgr.equipment_changed.connect(_on_inventory_equipment_changed)
		if inv_mgr.has_signal("coins_changed"):
			inv_mgr.coins_changed.connect(_on_inventory_coins_changed)
		if inv_mgr.has_signal("missions_changed"):
			inv_mgr.missions_changed.connect(_refresh_all)
	if GameState:
		GameState.profile_updated.connect(_refresh_all)
		GameState.currency_updated.connect(_refresh_all)
		GameState.squad_updated.connect(_refresh_all)
		GameState.mode_updated.connect(_refresh_all)
		GameState.mail_updated.connect(_refresh_all)
		GameState.battle_pass_updated.connect(_refresh_all)
		GameState.maintenance_changed.connect(_on_maintenance_changed)
		if GameState.has_signal("account_updated"):
			GameState.account_updated.connect(_refresh_all)
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null and oc.has_signal("status_updated") and not oc.status_updated.is_connected(_on_online_status_updated):
		oc.status_updated.connect(_on_online_status_updated)
	if oc != null and oc.has_method("check_status"):
		oc.call("check_status")
	if oc != null and oc.has_signal("duo_party_updated") and not oc.duo_party_updated.is_connected(_on_lobby_duo_party_updated):
		oc.duo_party_updated.connect(_on_lobby_duo_party_updated)

	var upd := get_node_or_null("/root/UpdaterSystem")
	if upd != null:
		if upd.has_signal("update_available") and not upd.is_connected("update_available", _on_update_available):
			upd.connect("update_available", _on_update_available)
		if DisplayServer.get_name() != "headless":
			upd.call_deferred("check_for_updates", true)

	_refresh_all()
	if SoundManager:
		SoundManager.play_bgm("lobby_ambient")
	call_deferred("_check_initial_login")


func _process(delta: float) -> void:
	_tick_ranked_matchmaking(delta)
	_play_pulse_t += delta
	var wave := 0.5 + 0.5 * sin(_play_pulse_t * 3.1)
	if _play_btn != null and not _play_hovered:
		_play_btn.pivot_offset = _play_btn.size * 0.5
		var sc := lerpf(1.0, 1.018, wave)
		_play_btn.scale = Vector2(sc, sc)
	if _play_art != null:
		_play_art.modulate = Color(1.0, 1.0, 1.0, 1.0).lerp(Color(1.12, 1.12, 1.12, 1.0), wave * 0.6)
	if _toque_art != null:
		_toque_art.modulate = Color(1, 1, 1, lerpf(0.62, 1.0, wave))

	# Inércia suave da rotação da Jade depois de soltar o arrasto
	if _jade_pivot != null and not _jade_dragging and absf(_jade_yaw_vel) > 0.001:
		_jade_yaw += _jade_yaw_vel * delta
		_jade_yaw_vel = move_toward(_jade_yaw_vel, 0.0, (3.2 + absf(_jade_yaw_vel) * 2.4) * delta)
		_apply_jade_yaw()


# ───────────────────────── helpers ─────────────────────────

func _load_layout() -> void:
	var txt := ""
	if FileAccess.file_exists(LAYOUT_PATH):
		txt = FileAccess.get_file_as_string(LAYOUT_PATH)
	var parsed = JSON.parse_string(txt) if txt != "" else null
	if parsed is Dictionary and (parsed as Dictionary).has("elements"):
		_layout = (parsed as Dictionary)["elements"]


func _load_fonts() -> void:
	var fi := _load_font_file("res://assets/fonts/roboto_italic_var.ttf")
	if fi != null:
		var fv := FontVariation.new()
		fv.base_font = fi
		fv.variation_opentype = {"wght": 850}
		_font_italic = fv
	var fr := _load_font_file("res://assets/fonts/roboto_var.ttf")
	if fr != null:
		var fv2 := FontVariation.new()
		fv2.base_font = fr
		fv2.variation_opentype = {"wght": 600}
		_font_regular = fv2


func _load_font_file(path: String) -> Font:
	if ResourceLoader.exists(path):
		var f := load(path) as Font
		if f != null:
			return f
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_path):
		var ff := FontFile.new()
		if ff.load_dynamic_font(abs_path) == OK:
			return ff
	return null


func _load_clean_texture(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var tex := load(res_path) as Texture2D
		if tex != null:
			return tex
	var abs_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img := Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


## Retorna [nx, ny, nw, nh] normalizado (0..1) de um recorte.
func _rect_of(file_name: String) -> Array:
	if _layout.has(file_name):
		var e: Dictionary = _layout[file_name]
		if e.has("nx"):
			return [float(e["nx"]), float(e["ny"]), float(e["nw"]), float(e["nh"])]
		return [float(e["x"]) / SRC_W, float(e["y"]) / SRC_H, float(e["w"]) / SRC_W, float(e["h"]) / SRC_H]
	push_warning("Lobby: layout sem " + file_name)
	return [0.0, 0.0, 0.1, 0.1]


func _anchor_ctrl(ctrl: Control, l: float, t: float, r: float, b: float) -> void:
	ctrl.anchor_left = l
	ctrl.anchor_top = t
	ctrl.anchor_right = r
	ctrl.anchor_bottom = b
	ctrl.offset_left = 0
	ctrl.offset_top = 0
	ctrl.offset_right = 0
	ctrl.offset_bottom = 0


func _anchor_norm_rect(ctrl: Control, rc: Array) -> void:
	_anchor_ctrl(ctrl, float(rc[0]), float(rc[1]), float(rc[0]) + float(rc[2]), float(rc[1]) + float(rc[3]))


## Retângulo em pixels da arte-fonte (2096×1184) → âncoras normalizadas.
func _anchor_src(ctrl: Control, x: float, y: float, w: float, h: float) -> void:
	_anchor_ctrl(ctrl, x / SRC_W, y / SRC_H, (x + w) / SRC_W, (y + h) / SRC_H)


func _make_art(file_name: String, node_name: String) -> TextureRect:
	var tr := TextureRect.new()
	tr.name = node_name
	tr.texture = _load_clean_texture(EXACT_DIR + file_name)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor_norm_rect(tr, _rect_of(file_name))
	return tr


func _clear_button_styles(btn: Button) -> void:
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		btn.add_theme_stylebox_override(st, empty)
	btn.text = ""
	btn.focus_mode = Control.FOCUS_NONE


## Botão invisível (hitbox) posicionado sobre a arte.
func _make_hitbox(node_name: String, rc: Array, cb: Callable, hover_target: CanvasItem = null) -> Button:
	var btn := Button.new()
	btn.name = node_name
	_clear_button_styles(btn)
	_anchor_norm_rect(btn, rc)
	btn.pressed.connect(cb)
	add_child(btn)
	_wire_hover_polish(btn, hover_target if hover_target != null else btn, 1.03)
	return btn


## Botão com a arte do recorte como visual.
func _make_art_button(file_name: String, node_name: String, cb: Callable, hover_scale: float = 1.03) -> Button:
	var btn := Button.new()
	btn.name = node_name
	_clear_button_styles(btn)
	_anchor_norm_rect(btn, _rect_of(file_name))
	var art := TextureRect.new()
	art.name = node_name + "Art"
	art.texture = _load_clean_texture(EXACT_DIR + file_name)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_SCALE
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	btn.add_child(art)
	btn.pressed.connect(cb)
	add_child(btn)
	_wire_hover_polish(btn, btn, hover_scale)
	return btn


func _wire_hover_polish(btn: Button, target: CanvasItem, hover_scale: float = 1.03) -> void:
	if btn == null:
		return
	btn.mouse_entered.connect(func() -> void:
		if btn == _play_btn:
			_play_hovered = true
		var c := target as Control
		if c != null:
			c.pivot_offset = c.size * 0.5
		var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(target, "scale", Vector2(hover_scale, hover_scale), 0.11)
		tw.parallel().tween_property(target, "modulate", Color(1.08, 1.08, 1.10, 1.0), 0.11)
	)
	btn.mouse_exited.connect(func() -> void:
		if btn == _play_btn:
			_play_hovered = false
		var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(target, "scale", Vector2.ONE, 0.12)
		tw.parallel().tween_property(target, "modulate", Color.WHITE, 0.12)
	)
	btn.button_down.connect(func() -> void:
		if SoundManager:
			pass
	)


func _sub_rect(parent_rc: Array, fx: float, fy: float, fw: float, fh: float) -> Array:
	return [float(parent_rc[0]) + fx * float(parent_rc[2]), float(parent_rc[1]) + fy * float(parent_rc[3]), fw * float(parent_rc[2]), fh * float(parent_rc[3])]


# ───────────────────────── background ─────────────────────────

func _build_background() -> void:
	var bg := TextureRect.new()
	bg.name = "LobbyBackground"
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.texture = _load_clean_texture(EXACT_DIR + "bg_hangar_clean.png")
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(bg)


# ───────────────────────── Jade 3D ─────────────────────────

const HEROINA_SCENE_PATH := "res://assets/characters/heroina.glb"


func _build_jade_stage() -> void:
	_jade_stage = SubViewportContainer.new()
	_jade_stage.name = "JadeStage3D"
	_jade_stage.stretch = true
	if OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios"):
		_jade_stage.stretch_shrink = 2
	_jade_stage.mouse_filter = Control.MOUSE_FILTER_STOP
	_jade_stage.mouse_default_cursor_shape = Control.CURSOR_DRAG
	# Palco central: entre os círculos "+" do squad, pés 100% plantados no pedestal central (atrás do JOGAR)
	_anchor_src(_jade_stage, 760.0, 186.0, 580.0, 690.0)
	add_child(_jade_stage)

	_jade_viewport = SubViewport.new()
	_jade_viewport.name = "JadeViewport"
	_jade_viewport.own_world_3d = true
	_jade_viewport.transparent_bg = true
	_jade_viewport.msaa_3d = Viewport.MSAA_DISABLED if (OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios")) else Viewport.MSAA_2X
	_jade_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_jade_viewport.handle_input_locally = false
	_jade_stage.add_child(_jade_viewport)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.88, 0.96)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 0.8
	var we := WorldEnvironment.new()
	we.name = "JadeStudioEnv"
	we.environment = env
	_jade_viewport.add_child(we)

	# Key light quente (sol do hangar, vindo da frente-esquerda)
	var key := DirectionalLight3D.new()
	key.name = "KeyLight"
	key.light_color = Color(1.0, 0.95, 0.86)
	key.light_energy = 0.75
	key.rotation_degrees = Vector3(-38.0, 28.0, 0.0)
	key.shadow_enabled = false
	_jade_viewport.add_child(key)

	# Rim light ciano (combina com o neon do hangar), vindo de trás-direita
	var rim := DirectionalLight3D.new()
	rim.name = "RimLightCyan"
	rim.light_color = Color(0.25, 0.92, 1.0)
	rim.light_energy = 0.7
	rim.rotation_degrees = Vector3(-18.0, 205.0, 0.0)
	_jade_viewport.add_child(rim)

	# Fill suave frio da frente-direita
	var fill := DirectionalLight3D.new()
	fill.name = "FillLight"
	fill.light_color = Color(0.80, 0.90, 1.0)
	fill.light_energy = 0.45
	fill.rotation_degrees = Vector3(-12.0, -40.0, 0.0)
	_jade_viewport.add_child(fill)

	var cam := Camera3D.new()
	cam.name = "JadePreviewCamera"
	cam.fov = 26.0
	cam.near = 0.05
	cam.far = 40.0
	_jade_viewport.add_child(cam)
	cam.position = Vector3(0.0, 0.86, 4.10)
	cam.look_at(Vector3(0.0, 0.81, 0.0), Vector3.UP)
	cam.current = true

	_jade_pivot = Node3D.new()
	_jade_pivot.name = "JadePivot"
	_jade_pivot.position = Vector3(0.0, -0.04, 0.0)
	_jade_viewport.add_child(_jade_pivot)

	var hero_scene := HeroinaAnimationLoader.get_cached_heroina_scene(HEROINA_SCENE_PATH)
	if hero_scene != null:
		var hero := hero_scene.instantiate()
		hero.name = "JadePreview"
		_jade_pivot.add_child(hero)
		HeroinaAnimationLoader.attach_to_heroina(hero)
		var ap := _find_anim_player(hero)
		if ap != null and ap.has_animation("Idle"):
			HeroinaAnimationLoader.play_preview_idle(hero as Node3D)
		# Física leve de cabelo e saia da Heroína Base v3 no Lobby
		var skel := hero.find_child("GeneralSkeleton", true, false) as Skeleton3D
		if skel == null:
			skel = hero.find_child("Skeleton3D", true, false) as Skeleton3D
		if skel != null:
			var hair := HeroinaHairPhysics.new()
			hair.name = "HeroinaHairPhysics"
			hair.wind_strength = 0.14
			hair.animate_skirt = true
			hero.add_child(hair)
			hair.attach_to_skeleton(skel)
		var hvfx := HeroinaVFX.new()
		hvfx.name = "LobbyHeroinaVFX"
		hero.add_child(hvfx)
		hvfx.bind_character(hero)
		_jade_model = hero as Node3D
		_sync_pedestal_character_skin()
		_sync_pedestal_jetpack()
		call_deferred("_ground_lobby_heroina_feet", hero)

	# Sombra suave de contato sob os pés
	var shadow := MeshInstance3D.new()
	shadow.name = "JadeContactShadow"
	var quad := PlaneMesh.new()
	quad.size = Vector2(1.06, 0.72)
	shadow.mesh = quad
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	grad.colors = PackedColorArray([Color(0.01, 0.04, 0.09, 0.80), Color(0.02, 0.07, 0.13, 0.44), Color(0.02, 0.10, 0.16, 0.0)])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.5)
	gtex.fill_to = Vector2(1.0, 0.5)
	gtex.width = 128
	gtex.height = 128
	sm.albedo_texture = gtex
	shadow.material_override = sm
	shadow.position = Vector3(0.0, 0.004, 0.0)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_jade_viewport.add_child(shadow)

	_jade_stage.gui_input.connect(_on_jade_stage_gui_input)
	_apply_jade_yaw()


func _find_anim_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var r := _find_anim_player(c)
		if r != null:
			return r
	return null


func _apply_jade_yaw() -> void:
	if _jade_pivot != null:
		_jade_pivot.rotation.y = _jade_yaw


## Define o ângulo (radianos) da Jade no pedestal — usado pelos scripts de captura.
func set_jade_preview_yaw(angle_rad: float) -> void:
	_jade_yaw = angle_rad
	_jade_yaw_vel = 0.0
	_apply_jade_yaw()


func get_jade_preview_yaw() -> float:
	return _jade_yaw


func _rotate_jade_by_pixels(dx: float) -> void:
	var stage_w := maxf(_jade_stage.size.x, 1.0)
	var d := dx / stage_w * TAU * 0.9
	_jade_yaw += d
	_jade_yaw_vel = clampf(lerpf(_jade_yaw_vel, d * 60.0, 0.5), -14.0, 14.0)
	_apply_jade_yaw()


func _on_jade_stage_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_jade_dragging = mb.pressed
			if mb.pressed:
				_jade_yaw_vel = 0.0
			_jade_stage.accept_event()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			pass
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if _jade_dragging and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_rotate_jade_by_pixels(mm.relative.x)
			_jade_stage.accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and _jade_drag_index == -1:
			_jade_drag_index = st.index
			_jade_dragging = true
			_jade_yaw_vel = 0.0
		elif not st.pressed and st.index == _jade_drag_index:
			_jade_drag_index = -1
			_jade_dragging = false
		_jade_stage.accept_event()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _jade_drag_index:
			_rotate_jade_by_pixels(sd.relative.x)
			_jade_stage.accept_event()


func _input(event: InputEvent) -> void:
	# Solta o arrasto mesmo se o dedo/mouse sair do palco
	if _jade_dragging:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
				_jade_dragging = false
		elif event is InputEventScreenTouch:
			var st := event as InputEventScreenTouch
			if not st.pressed and st.index == _jade_drag_index:
				_jade_drag_index = -1
				_jade_dragging = false


# ───────────────────────── top-left ─────────────────────────

func _build_top_left() -> void:
	var prof := _make_art("profile_box.png", "ProfileCard")
	add_child(prof)
	var prc := _rect_of("profile_box.png")

	# Hitboxes invisíveis sobre os elementos já desenhados no recorte do perfil
	_make_hitbox("ProfileButton", _sub_rect(prc, 0.015, 0.04, 0.30, 0.92), func() -> void: open_scene("profile", "profile"), prof)
	_make_hitbox("ProfilePlusButton", _sub_rect(prc, 0.86, 0.33, 0.13, 0.36), func() -> void: open_scene("profile", "profile"), prof)
	_make_hitbox("ProfileSocialButton", _sub_rect(prc, 0.33, 0.70, 0.13, 0.28), func() -> void: open_scene("squad"), prof)
	_make_hitbox("ProfileSettingsButton", _sub_rect(prc, 0.86, 0.70, 0.13, 0.28), func() -> void: open_scene("settings"), prof)


func _build_rank_block() -> void:
	var badge := _make_art_button("badge_ouro.png", "RankBadgeButton", func() -> void: open_scene("ranked", "ladder"), 1.04)
	_rank_icon_rect = badge.get_child(0) as TextureRect
	_rank_icon_rect.name = "RankBadgeIcon"

	_rank_name_lbl = Label.new()
	_rank_name_lbl.name = "RankTierLabel"
	_rank_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor_src(_rank_name_lbl, 178.0, 160.0, 300.0, 62.0)
	_rank_name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if _font_italic != null:
		_rank_name_lbl.add_theme_font_override("font", _font_italic)
	_rank_name_lbl.add_theme_font_size_override("font_size", 40)
	_rank_name_lbl.add_theme_color_override("font_color", Color("#FFD45A"))
	_rank_name_lbl.add_theme_color_override("font_outline_color", Color(0.35, 0.20, 0.02, 0.85))
	_rank_name_lbl.add_theme_constant_override("outline_size", 5)
	_rank_name_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.45))
	_rank_name_lbl.add_theme_constant_override("shadow_offset_x", 2)
	_rank_name_lbl.add_theme_constant_override("shadow_offset_y", 3)
	add_child(_rank_name_lbl)

	_rank_pts_lbl = Label.new()
	_rank_pts_lbl.name = "RankPointsLabel"
	_rank_pts_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor_src(_rank_pts_lbl, 182.0, 222.0, 300.0, 42.0)
	_rank_pts_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if _font_italic != null:
		_rank_pts_lbl.add_theme_font_override("font", _font_italic)
	_rank_pts_lbl.add_theme_font_size_override("font_size", 27)
	_rank_pts_lbl.add_theme_color_override("font_color", Color.WHITE)
	_rank_pts_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.10, 0.16, 0.8))
	_rank_pts_lbl.add_theme_constant_override("outline_size", 4)
	add_child(_rank_pts_lbl)

	# Barra de progresso do elo (amarela + trilho escuro), igual à arte oficial
	_rank_bar_track = Control.new()
	_rank_bar_track.name = "RankProgressTrack"
	_rank_bar_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor_src(_rank_bar_track, 181.0, 271.0, 348.0, 11.0)
	add_child(_rank_bar_track)
	var track_bg := ColorRect.new()
	track_bg.color = Color(0.16, 0.19, 0.23, 0.82)
	track_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	track_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rank_bar_track.add_child(track_bg)
	_rank_bar_fill = ColorRect.new()
	_rank_bar_fill.color = Color("#FFD45A")
	_rank_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rank_bar_fill.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_rank_bar_track.add_child(_rank_bar_fill)

	# Fileira de amigos (recorte da arte oficial)
	var friends := TextureRect.new()
	friends.name = "FriendsRow"
	friends.texture = _load_clean_texture(EXACT_DIR + "friends_row.png")
	friends.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	friends.stretch_mode = TextureRect.STRETCH_SCALE
	friends.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor_src(friends, 20.0, 298.0, 378.0, 76.0)
	add_child(friends)

	var add_btn := _make_art_button("btn_adicionar.png", "AddFriendButton", func() -> void: open_scene("friends", "add_id"))

	# Badge do ID único da conta (NR-XXXX) logo abaixo do bloco de rank
	var id_pill := PanelContainer.new()
	id_pill.name = "AccountIdPill"
	_anchor_src(id_pill, 22.0, 382.0, 260.0, 38.0)
	var id_sb := StyleBoxFlat.new()
	id_sb.bg_color = Color(0.04, 0.09, 0.19, 0.88)
	id_sb.border_color = Color("#38BDF8")
	id_sb.set_border_width_all(1)
	id_sb.set_corner_radius_all(8)
	id_sb.content_margin_left = 10
	id_sb.content_margin_right = 10
	id_sb.content_margin_top = 4
	id_sb.content_margin_bottom = 4
	id_pill.add_theme_stylebox_override("panel", id_sb)
	add_child(id_pill)

	_account_id_badge = Label.new()
	_account_id_badge.name = "AccountIdLabel"
	_account_id_badge.text = "ID: NR-XXXX"
	_account_id_badge.add_theme_font_size_override("font_size", 13)
	_account_id_badge.add_theme_color_override("font_color", Color("#FDE047"))
	id_pill.add_child(_account_id_badge)


# ───────────────────────── top-center / top-right ─────────────────────────

func _build_top_center() -> void:
	var bar := _make_art("top_utility_bar.png", "TopUtilityBar")
	add_child(bar)
	var rc := _rect_of("top_utility_bar.png")
	_make_hitbox("MailButton", _sub_rect(rc, 0.08, 0.10, 0.24, 0.80), func() -> void: open_scene("mail"), bar)
	_make_hitbox("SettingsButton", _sub_rect(rc, 0.38, 0.10, 0.24, 0.80), func() -> void: open_scene("settings"), bar)
	_make_hitbox("SocialButton", _sub_rect(rc, 0.68, 0.10, 0.26, 0.80), func() -> void: open_scene("squad"), bar)

	_mail_dot = _make_dot("MailNotificationDot", Color("#FB4B6B"))
	var mrc := _rect_of("top_utility_bar.png")
	_anchor_norm_rect(_mail_dot, _sub_rect(mrc, 0.25, 0.05, 0.035, 0.20))
	add_child(_mail_dot)


func _make_dot(node_name: String, col: Color) -> Control:
	var dot := Panel.new()
	dot.name = node_name
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(16)
	sb.border_color = Color.WHITE
	sb.set_border_width_all(1)
	dot.add_theme_stylebox_override("panel", sb)
	return dot


func _build_top_right() -> void:
	var coins := _make_art("pill_coins.png", "CoinsPill")
	add_child(coins)
	var crc := _rect_of("pill_coins.png")
	var c_panel := PanelContainer.new()
	c_panel.name = "CoinsLiveBadge"
	c_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var c_sb := StyleBoxFlat.new()
	c_sb.bg_color = Color("#0D1C2E")
	c_sb.set_corner_radius_all(8)
	c_sb.content_margin_left = 6
	c_sb.content_margin_right = 6
	c_sb.content_margin_top = 1
	c_sb.content_margin_bottom = 1
	c_panel.add_theme_stylebox_override("panel", c_sb)
	_anchor_norm_rect(c_panel, _sub_rect(crc, 0.25, 0.16, 0.43, 0.68))
	add_child(c_panel)
	_coins_value_lbl = Label.new()
	_coins_value_lbl.name = "CoinsValueLabel"
	_coins_value_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coins_value_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_coins_value_lbl.add_theme_font_size_override("font_size", 15)
	_coins_value_lbl.add_theme_color_override("font_color", Color("#FFD86B"))
	if _font_italic != null:
		_coins_value_lbl.add_theme_font_override("font", _font_italic)
	c_panel.add_child(_coins_value_lbl)
	_make_hitbox("CoinsPlusButton", _sub_rect(crc, 0.68, 0.05, 0.22, 0.90), func() -> void: open_scene("shop", "currency"), coins)

	var gems := _make_art("pill_gems.png", "GemsPill")
	add_child(gems)
	var grc := _rect_of("pill_gems.png")
	_make_hitbox("GemsPlusButton", _sub_rect(grc, 0.76, 0.05, 0.24, 0.90), func() -> void: open_scene("shop", "currency"), gems)

	_make_art_button("btn_menu.png", "MenuButton", _toggle_menu_popup, 1.06)


func _build_right_sidebar() -> void:
	_make_art_button("banner_passe.png", "NewPassBannerButton", func() -> void: open_scene("battle_pass"), 1.025)
	_make_art_button("btn_eventos.png", "EventsButton", func() -> void: open_scene("events"))
	_make_art_button("btn_equipe.png", "TeamButton", func() -> void: open_scene("squad"))


# ───────────────────────── center ─────────────────────────

func _build_center_pedestals_and_play() -> void:
	var tex := _load_clean_texture(EXACT_DIR + "squad_plus_btn.png")
	for i in range(3):
		var r: Array = SQUAD_PLUS_RECTS[i]
		var slot_idx := i + 1
		var btn := Button.new()
		btn.name = "PedestalBtn_%d" % slot_idx
		_clear_button_styles(btn)
		_anchor_src(btn, float(r[0]), float(r[1]), float(r[2]), float(r[3]))
		var art := TextureRect.new()
		art.name = "PedestalArt_%d" % slot_idx
		art.texture = tex
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_SCALE
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.set_anchors_preset(Control.PRESET_FULL_RECT)
		btn.add_child(art)
		var chk := Label.new()
		chk.name = "PedestalCheck_%d" % slot_idx
		chk.text = "✓"
		chk.visible = false
		chk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chk.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		chk.set_anchors_preset(Control.PRESET_TOP_WIDE)
		chk.anchor_bottom = 0.62
		chk.add_theme_font_size_override("font_size", 40)
		chk.add_theme_color_override("font_color", Color("#7CFFB2"))
		btn.add_child(chk)
		_pedestal_checks.append(chk)
		btn.pressed.connect(func() -> void:
			if SoundManager:
				SoundManager.play_sfx("ui_click")
			if DisplayServer.get_name() == "headless":
				if GameState:
					GameState.toggle_squad_slot(slot_idx)
				return
			if GameState:
				GameState.set_match_mode("duo_ranked")
			open_scene("friends", "friends")
		)
		add_child(btn)
		_wire_hover_polish(btn, btn, 1.06)
		_pedestal_btns.append(btn)

		var tag := Label.new()
		tag.name = "PedestalTag_%d" % slot_idx
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_anchor_src(tag, float(r[0]) - 40.0, float(r[1]) - 30.0, float(r[2]) + 80.0, 28.0)
		tag.add_theme_font_size_override("font_size", 13)
		tag.add_theme_color_override("font_color", Color.WHITE)
		tag.add_theme_color_override("font_outline_color", Color(0.03, 0.08, 0.14, 0.9))
		tag.add_theme_constant_override("outline_size", 4)
		add_child(tag)
		_pedestal_tags.append(tag)

	# ▶ JOGAR (arte oficial) — na frente da Jade 3D
	var play_btn := _make_art_button("btn_jogar.png", "PlayButton", _on_play_pressed, 1.035)
	_play_btn = play_btn
	_play_art = play_btn.get_child(0) as TextureRect

	_toque_art = _make_art("toque_para_jogar.png", "PlaySubtitle")
	add_child(_toque_art)


# ───────────────────────── bottom ─────────────────────────

func _build_bottom_left() -> void:
	_make_art_button("card_modo_ranqueada.png", "ModeCardButton", func() -> void: open_scene("mode_selector"), 1.02)

	# Botão direto de SALAS MULTIPLAYER (1 toque para jogar com os primos!)
	var rooms_btn := Button.new()
	rooms_btn.name = "RoomsLobbyButton"
	rooms_btn.text = "🌐 SALAS ONLINE"
	_anchor_src(rooms_btn, 254.0, 1054.0, 232.0, 56.0)
	if _font_regular != null:
		rooms_btn.add_theme_font_override("font", _font_regular)
	rooms_btn.add_theme_font_size_override("font_size", 16)
	rooms_btn.add_theme_color_override("font_color", Color("#F8FAFC"))
	var sb_rooms := StyleBoxFlat.new()
	sb_rooms.bg_color = Color(0.05, 0.10, 0.18, 0.90)
	sb_rooms.border_color = Color("#C6FF3D")
	sb_rooms.border_width_left = 4
	sb_rooms.border_width_right = 1
	sb_rooms.border_width_top = 1
	sb_rooms.border_width_bottom = 2
	sb_rooms.set_corner_radius_all(10)
	sb_rooms.shadow_color = Color(0.75, 1.0, 0.24, 0.22)
	sb_rooms.shadow_size = 8
	rooms_btn.add_theme_stylebox_override("normal", sb_rooms)
	var sb_rooms_hov := sb_rooms.duplicate()
	sb_rooms_hov.bg_color = Color(0.08, 0.24, 0.40, 0.96)
	rooms_btn.add_theme_stylebox_override("hover", sb_rooms_hov)
	rooms_btn.add_theme_stylebox_override("pressed", sb_rooms_hov)
	rooms_btn.pressed.connect(func() -> void: open_scene("rooms"))
	add_child(rooms_btn)

	# Botão direto de AMIGOS + badge de pedidos pendentes (v11 Estilo Fortnite)
	var friends_btn := Button.new()
	friends_btn.name = "FriendsLobbyButton"
	friends_btn.text = "AMIGOS"
	_anchor_src(friends_btn, 1814.0, 520.0, 246.0, 62.0)
	if _font_regular != null:
		friends_btn.add_theme_font_override("font", _font_regular)
	friends_btn.add_theme_font_size_override("font_size", 16)
	friends_btn.add_theme_color_override("font_color", Color("#F8FAFC"))
	var sb_fr := StyleBoxFlat.new()
	sb_fr.bg_color = Color(0.06, 0.14, 0.28, 0.92)
	sb_fr.border_color = Color("#38BDF8")
	sb_fr.border_width_left = 4
	sb_fr.border_width_right = 1
	sb_fr.border_width_top = 1
	sb_fr.border_width_bottom = 2
	sb_fr.set_corner_radius_all(10)
	friends_btn.add_theme_stylebox_override("normal", sb_fr)
	var sb_fr_hov := sb_fr.duplicate()
	sb_fr_hov.bg_color = Color(0.09, 0.26, 0.48, 0.96)
	friends_btn.add_theme_stylebox_override("hover", sb_fr_hov)
	friends_btn.add_theme_stylebox_override("pressed", sb_fr_hov)
	friends_btn.pressed.connect(func() -> void: open_scene("friends"))
	add_child(friends_btn)

	_friends_badge_lbl = Label.new()
	_friends_badge_lbl.name = "FriendsPendingBadge"
	_friends_badge_lbl.text = ""
	_friends_badge_lbl.visible = false
	_friends_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_friends_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_anchor_src(_friends_badge_lbl, 2036.0, 508.0, 30.0, 26.0)
	_friends_badge_lbl.add_theme_font_size_override("font_size", 13)
	_friends_badge_lbl.add_theme_color_override("font_color", Color.WHITE)
	var sb_bdg := StyleBoxFlat.new()
	sb_bdg.bg_color = Color("#EF4444")
	sb_bdg.set_corner_radius_all(12)
	_friends_badge_lbl.add_theme_stylebox_override("normal", sb_bdg)
	add_child(_friends_badge_lbl)

	# Seletor rápido SOLO | RANQUEADA DUO (Estilo Fortnite)
	var mode_bar := PanelContainer.new()
	mode_bar.name = "QuickModeToggleBar"
	_anchor_src(mode_bar, 1618.0, 938.0, 442.0, 56.0)
	var sb_mb := StyleBoxFlat.new()
	sb_mb.bg_color = Color(0.05, 0.10, 0.20, 0.92)
	sb_mb.border_color = Color("#FACC15")
	sb_mb.set_border_width_all(2)
	sb_mb.set_corner_radius_all(12)
	sb_mb.content_margin_left = 6
	sb_mb.content_margin_right = 6
	sb_mb.content_margin_top = 5
	sb_mb.content_margin_bottom = 5
	mode_bar.add_theme_stylebox_override("panel", sb_mb)
	add_child(mode_bar)

	var mode_h := HBoxContainer.new()
	mode_h.add_theme_constant_override("separation", 6)
	mode_bar.add_child(mode_h)

	_mode_solo_btn = Button.new()
	_mode_solo_btn.name = "QuickSoloButton"
	_mode_solo_btn.text = "SOLO"
	_mode_solo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_solo_btn.add_theme_font_size_override("font_size", 15)
	_mode_solo_btn.pressed.connect(func() -> void:
		if GameState != null:
			GameState.set_match_mode("solo")
		_refresh_mode_toggle()
	)
	mode_h.add_child(_mode_solo_btn)

	_mode_duo_btn = Button.new()
	_mode_duo_btn.name = "QuickDuoRankedButton"
	_mode_duo_btn.text = "RANQUEADA DUO"
	_mode_duo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_duo_btn.size_flags_stretch_ratio = 1.65
	_mode_duo_btn.add_theme_font_size_override("font_size", 15)
	_mode_duo_btn.pressed.connect(func() -> void:
		if GameState != null:
			GameState.set_match_mode("duo_ranked")
		_refresh_mode_toggle()
	)
	mode_h.add_child(_mode_duo_btn)

	_duo_status_lbl = Label.new()
	_duo_status_lbl.name = "DuoStatusTag"
	_duo_status_lbl.text = ""
	_duo_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor_src(_duo_status_lbl, 1618.0, 906.0, 442.0, 26.0)
	_duo_status_lbl.add_theme_font_size_override("font_size", 13)
	_duo_status_lbl.add_theme_color_override("font_color", Color("#FDE047"))
	_duo_status_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.06, 0.12, 0.92))
	_duo_status_lbl.add_theme_constant_override("outline_size", 4)
	add_child(_duo_status_lbl)
	_refresh_mode_toggle()

	# Contador de squad + status do servidor (canto inferior esquerdo), no estilo da arte oficial
	var squad_pill := PanelContainer.new()
	squad_pill.name = "SquadCountPill"
	squad_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor_src(squad_pill, 22.0, 1054.0, 196.0, 50.0)
	var sb_sq := StyleBoxFlat.new()
	sb_sq.bg_color = Color(0.04, 0.12, 0.18, 0.72)
	sb_sq.border_color = Color(0.30, 0.86, 0.88, 0.70)
	sb_sq.set_border_width_all(2)
	sb_sq.set_corner_radius_all(9)
	sb_sq.content_margin_left = 46
	sb_sq.content_margin_right = 34
	squad_pill.add_theme_stylebox_override("panel", sb_sq)
	add_child(squad_pill)

	var person := _PersonIcon.new()
	person.name = "SquadPersonIcon"
	person.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor_src(person, 36.0, 1064.0, 30.0, 30.0)
	add_child(person)

	_squad_count_lbl = Label.new()
	_squad_count_lbl.name = "SquadCountLabel"
	_squad_count_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if _font_regular != null:
		_squad_count_lbl.add_theme_font_override("font", _font_regular)
	_squad_count_lbl.add_theme_font_size_override("font_size", 19)
	_squad_count_lbl.add_theme_color_override("font_color", Color.WHITE)
	squad_pill.add_child(_squad_count_lbl)

	var sq_dot := _make_dot("SquadOnlineDot", Color("#34D399"))
	sq_dot.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_anchor_src(sq_dot, 184.0, 1070.0, 17.0, 17.0)
	add_child(sq_dot)

	_server_pill_panel = PanelContainer.new()
	_server_pill_panel.name = "ServerStatusPill"
	_server_pill_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor_src(_server_pill_panel, 6.0, 1114.0, 236.0, 62.0)
	_server_pill_sb = StyleBoxFlat.new()
	_server_pill_sb.bg_color = Color(0.03, 0.10, 0.15, 0.62)
	_server_pill_sb.border_color = Color(0.80, 0.90, 0.95, 0.70)
	_server_pill_sb.border_width_left = 3
	_server_pill_sb.border_width_bottom = 3
	_server_pill_sb.content_margin_left = 50
	_server_pill_sb.content_margin_right = 10
	_server_pill_panel.add_theme_stylebox_override("panel", _server_pill_sb)
	add_child(_server_pill_panel)

	var bars := _SignalBars.new()
	bars.name = "ServerSignalBars"
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor_src(bars, 18.0, 1128.0, 34.0, 34.0)
	add_child(bars)
	_signal_bars = bars

	_server_lbl = Label.new()
	_server_lbl.name = "ServerStatusLabel"
	_server_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if _font_regular != null:
		_server_lbl.add_theme_font_override("font", _font_regular)
	_server_lbl.add_theme_font_size_override("font_size", 19)
	_server_lbl.add_theme_color_override("font_color", Color.WHITE)
	_server_pill_panel.add_child(_server_lbl)


func _build_bottom_nav() -> void:
	var items := [
		["nav_loja.png", "NavShopButton", "shop"],
		["nav_missoes.png", "NavMissionsButton", "missions"],
		["nav_inventario.png", "NavInventoryButton", "inventory"],
		["nav_personagens.png", "NavCharactersButton", "characters"],
		["nav_passe_batalha.png", "NavBattlePassButton", "battle_pass"],
	]
	for it in items:
		var key: String = str(it[2])
		var btn := _make_art_button(str(it[0]), str(it[1]), func() -> void: open_scene(key), 1.03)
		if key == "battle_pass":
			_bp_dot = _make_dot("BattlePassNotificationDot", Color("#FB4B6B"))
			btn.add_child(_bp_dot)
			_bp_dot.set_anchors_preset(Control.PRESET_TOP_RIGHT)
			_bp_dot.anchor_left = 1.0
			_bp_dot.anchor_bottom = 0.0
			_bp_dot.offset_left = -22
			_bp_dot.offset_right = -8
			_bp_dot.offset_top = 4
			_bp_dot.offset_bottom = 18


func _build_menu_popup() -> void:
	_menu_popup = PanelContainer.new()
	_menu_popup.name = "MenuDropdown"
	_anchor_ctrl(_menu_popup, 0.78, 0.070, 0.988, 0.325)
	_menu_popup.visible = false
	_menu_popup.add_theme_stylebox_override("panel", NeoTheme.make_box(Color(0.05, 0.12, 0.20, 0.97), NeoTheme.CYAN_PRIMARY, 2, 12, 10, 10))
	add_child(_menu_popup)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_menu_popup.add_child(v)

	var entries := [
		["Configurações", func() -> void: open_scene("settings")],
		["Correio", func() -> void: open_scene("mail")],
		["Central Ranqueada (Bronze → Apex)", func() -> void: open_scene("ranked", "ladder")],
		["Testar Tela de Manutenção", _on_preview_maintenance],
	]
	for e in entries:
		var b := Button.new()
		b.text = str(e[0])
		NeoTheme.style_lobby_overlay_button(b, Color(0.09, 0.20, 0.30, 0.95), NeoTheme.CYAN_PRIMARY, Color.WHITE, 8, 10, 6)
		b.pressed.connect(e[1])
		v.add_child(b)


func _build_modal_host() -> void:
	_modal_host = Control.new()
	_modal_host.name = "ModalHost"
	_modal_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_modal_host)


func _build_maintenance_overlay() -> void:
	_maintenance_overlay = Control.new()
	_maintenance_overlay.name = "MaintenanceOverlay"
	_maintenance_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_maintenance_overlay.visible = false
	_maintenance_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_maintenance_overlay)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.02, 0.05, 0.10, 0.88)
	_maintenance_overlay.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_maintenance_overlay.add_child(center)

	var card := PanelContainer.new()
	card.name = "MaintenanceCard"
	card.custom_minimum_size = Vector2(580, 340)
	var sb_card := StyleBoxFlat.new()
	sb_card.bg_color = Color("#0F172A")
	sb_card.border_color = Color("#F59E0B")
	sb_card.set_border_width_all(2)
	sb_card.set_corner_radius_all(18)
	sb_card.content_margin_left = 32
	sb_card.content_margin_right = 32
	sb_card.content_margin_top = 26
	sb_card.content_margin_bottom = 26
	sb_card.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	sb_card.shadow_size = 20
	card.add_theme_stylebox_override("panel", sb_card)
	center.add_child(card)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	card.add_child(v)

	var emblem_center := CenterContainer.new()
	v.add_child(emblem_center)

	var emblem := PanelContainer.new()
	emblem.name = "MaintenanceEmblem"
	emblem.custom_minimum_size = Vector2(76, 76)
	var sb_emb := StyleBoxFlat.new()
	sb_emb.bg_color = Color(0.96, 0.62, 0.04, 0.16)
	sb_emb.border_color = Color("#FBBF24")
	sb_emb.set_border_width_all(3)
	sb_emb.set_corner_radius_all(38)
	emblem.add_theme_stylebox_override("panel", sb_emb)
	emblem_center.add_child(emblem)

	var emb_lbl := Label.new()
	emb_lbl.text = "⚙"
	emb_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	emb_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	emb_lbl.add_theme_font_size_override("font_size", 36)
	emb_lbl.add_theme_color_override("font_color", Color("#FBBF24"))
	emblem.add_child(emb_lbl)

	var t := Label.new()
	t.name = "MaintenanceTitleLabel"
	t.text = "JOGO EM MANUTENÇÃO"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 28)
	t.add_theme_color_override("font_color", Color("#F8FAFC"))
	v.add_child(t)

	_maintenance_msg_lbl = Label.new()
	_maintenance_msg_lbl.name = "MaintenanceReasonLabel"
	_maintenance_msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_maintenance_msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_maintenance_msg_lbl.add_theme_font_size_override("font_size", 15)
	_maintenance_msg_lbl.add_theme_color_override("font_color", Color("#CBD5E1"))
	v.add_child(_maintenance_msg_lbl)

	var eta_center := CenterContainer.new()
	v.add_child(eta_center)

	var eta_pill := PanelContainer.new()
	eta_pill.name = "MaintenanceEtaPill"
	var sb_eta := StyleBoxFlat.new()
	sb_eta.bg_color = Color(0.22, 0.74, 0.97, 0.14)
	sb_eta.border_color = Color("#38BDF8")
	sb_eta.set_border_width_all(1)
	sb_eta.set_corner_radius_all(12)
	sb_eta.content_margin_left = 18
	sb_eta.content_margin_right = 18
	sb_eta.content_margin_top = 6
	sb_eta.content_margin_bottom = 6
	eta_pill.add_theme_stylebox_override("panel", sb_eta)
	eta_center.add_child(eta_pill)

	_maintenance_eta_lbl = Label.new()
	_maintenance_eta_lbl.name = "MaintenanceEtaLabel"
	_maintenance_eta_lbl.text = "●  Previsão de retorno: 30 minutos"
	_maintenance_eta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_maintenance_eta_lbl.add_theme_font_size_override("font_size", 14)
	_maintenance_eta_lbl.add_theme_color_override("font_color", Color("#38BDF8"))
	eta_pill.add_child(_maintenance_eta_lbl)

	_maintenance_status_lbl = Label.new()
	_maintenance_status_lbl.name = "MaintenanceStatusLabel"
	_maintenance_status_lbl.text = "Novas partidas estão temporariamente pausadas para proteger seu progresso."
	_maintenance_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_maintenance_status_lbl.add_theme_font_size_override("font_size", 12)
	_maintenance_status_lbl.add_theme_color_override("font_color", Color("#94A3B8"))
	v.add_child(_maintenance_status_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 12)
	v.add_child(btn_row)

	var retry_btn := Button.new()
	retry_btn.name = "RetryMaintenanceButton"
	retry_btn.text = "↻  Tentar Novamente"
	retry_btn.custom_minimum_size = Vector2(220, 44)
	retry_btn.add_theme_font_size_override("font_size", 15)
	NeoTheme.style_primary_button(retry_btn, Color("#0EA5E9"))
	retry_btn.pressed.connect(_on_retry_maintenance_pressed)
	btn_row.add_child(retry_btn)

	_maintenance_close_preview_btn = Button.new()
	_maintenance_close_preview_btn.name = "CloseMaintenancePreviewButton"
	_maintenance_close_preview_btn.text = "Fechar Prévia"
	_maintenance_close_preview_btn.custom_minimum_size = Vector2(150, 44)
	_maintenance_close_preview_btn.visible = false
	NeoTheme.style_secondary_button(_maintenance_close_preview_btn)
	_maintenance_close_preview_btn.pressed.connect(func() -> void:
		_maintenance_is_local_preview = false
		if GameState:
			GameState.set_maintenance(false)
	)
	btn_row.add_child(_maintenance_close_preview_btn)


func open_scene(scene_key: String, initial_tab: String = "") -> Node:
	_menu_popup.visible = false
	if SoundManager:
		SoundManager.play_sfx("ui_tab")
	if _active_modal != null and is_instance_valid(_active_modal):
		_active_modal.queue_free()
		_active_modal = null

	var path: String = str(SCENE_PATHS.get(scene_key, ""))
	if path == "" or not ResourceLoader.exists(path):
		push_error("Lobby: scene not found for key: " + scene_key)
		return null

	var ps: PackedScene = load(path)
	if ps == null:
		return null
	var inst := ps.instantiate()
	_modal_host.add_child(inst)
	_active_modal = inst
	_set_locker_stage_framing(scene_key == "inventory")
	_set_lobby_3d_paused(scene_key != "inventory")
	if initial_tab != "" and inst.has_method("open_tab"):
		inst.call("open_tab", initial_tab)
	elif initial_tab != "" and inst.has_method("set_initial_tab"):
		inst.call("set_initial_tab", initial_tab)
	if inst.has_signal("logout_requested"):
		inst.connect("logout_requested", func() -> void:
			call_deferred("open_login_screen", false)
		)
	if inst.has_signal("open_shop_requested"):
		inst.connect("open_shop_requested", func(tab_id: String) -> void:
			open_scene("shop", tab_id)
		)
	if inst.has_signal("closed"):
		inst.connect("closed", func() -> void:
			if not is_instance_valid(self):
				return
			_active_modal = null
			_set_locker_stage_framing(false)
			_set_lobby_3d_paused(false)
			_refresh_all()
		)
	return inst


func _toggle_menu_popup() -> void:
	if SoundManager:
		SoundManager.play_sfx("ui_click")
	_menu_popup.visible = not _menu_popup.visible


var _mm_active: bool = false
var _mm_online: bool = false
var _mm_elapsed: float = 0.0
var _mm_players_count: int = 1
var _mm_overlay: PanelContainer = null
var _mm_title_lbl: Label = null
var _mm_timer_lbl: Label = null
var _mm_count_lbl: Label = null


func _ensure_matchmaking_overlay() -> void:
	if _mm_overlay != null:
		return
	_mm_overlay = PanelContainer.new()
	_mm_overlay.name = "RankedMatchmakingOverlay"
	_mm_overlay.anchor_left = 0.5
	_mm_overlay.anchor_right = 0.5
	_mm_overlay.anchor_top = 0.5
	_mm_overlay.anchor_bottom = 0.5
	_mm_overlay.offset_left = -210.0
	_mm_overlay.offset_right = 210.0
	_mm_overlay.offset_top = -105.0
	_mm_overlay.offset_bottom = 105.0
	_mm_overlay.z_index = 120
	_mm_overlay.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.09, 0.19, 0.95)
	sb.border_color = Color("#38BDF8")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	_mm_overlay.add_theme_stylebox_override("panel", sb)
	add_child(_mm_overlay)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 10)
	_mm_overlay.add_child(vb)

	_mm_title_lbl = Label.new()
	_mm_title_lbl.text = "PAREANDO..."
	_mm_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mm_title_lbl.add_theme_font_size_override("font_size", 22)
	_mm_title_lbl.add_theme_color_override("font_color", Color("#38BDF8"))
	vb.add_child(_mm_title_lbl)

	_mm_timer_lbl = Label.new()
	_mm_timer_lbl.text = "00:00"
	_mm_timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mm_timer_lbl.add_theme_font_size_override("font_size", 26)
	_mm_timer_lbl.add_theme_color_override("font_color", Color.WHITE)
	vb.add_child(_mm_timer_lbl)

	_mm_count_lbl = Label.new()
	_mm_count_lbl.text = "Jogadores na fila: 1"
	_mm_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mm_count_lbl.add_theme_font_size_override("font_size", 14)
	_mm_count_lbl.add_theme_color_override("font_color", Color("#94A3B8"))
	vb.add_child(_mm_count_lbl)

	var cancel_btn := Button.new()
	cancel_btn.name = "CancelMatchmakingBtn"
	cancel_btn.text = "CANCELAR"
	cancel_btn.custom_minimum_size = Vector2(160.0, 42.0)
	cancel_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cancel_btn.add_theme_font_size_override("font_size", 15)
	cancel_btn.add_theme_color_override("font_color", Color("#FCA5A5"))
	cancel_btn.pressed.connect(_cancel_ranked_matchmaking)
	vb.add_child(cancel_btn)


func _on_play_pressed() -> void:
	_menu_popup.visible = false
	var oc := get_node_or_null("/root/OnlineClient")
	var maint_blocked := (GameState != null and (GameState.maintenance_active or GameState.maintenance_mode)) or (oc != null and bool(oc.get("maintenance_active")))
	if maint_blocked:
		var msg := GameState.maintenance_message if GameState else "Servidor em manutenção programada."
		_on_maintenance_changed(true, msg)
		return
	if SoundManager:
		SoundManager.play_sfx("ui_play")
	if GameState != null:
		GameState.is_spectator = false
	var is_duo := GameState != null and GameState.is_duo_mode()
	var mode_id := "duo_ranked" if is_duo else "solo_ranked"
	var team_id := ""
	if is_duo and oc != null:
		var party_d: Dictionary = oc.get("current_duo_party")
		if not party_d.is_empty():
			team_id = "team_" + str(party_d.get("code", party_d.get("id", "")))

	_ensure_matchmaking_overlay()
	_mm_active = true
	_mm_elapsed = 0.0
	_mm_players_count = 1
	_mm_online = false
	if _mm_title_lbl != null:
		_mm_title_lbl.text = "PAREANDO • RANQUEADA DUO" if is_duo else "PAREANDO • SOLO RANQUEADA"
	if _mm_timer_lbl != null:
		_mm_timer_lbl.text = "00:00"
	if _mm_count_lbl != null:
		_mm_count_lbl.text = "Procurando jogadores online..."
	if _mm_overlay != null:
		_mm_overlay.visible = true
		_mm_overlay.move_to_front()

	if oc != null:
		if oc.has_signal("matchmaking_status_updated") and not oc.matchmaking_status_updated.is_connected(_on_mm_status_updated):
			oc.matchmaking_status_updated.connect(_on_mm_status_updated)
		if oc.has_signal("matchmaking_found") and not oc.matchmaking_found.is_connected(_on_mm_found):
			oc.matchmaking_found.connect(_on_mm_found)
		if oc.has_method("join_ranked_matchmaking"):
			_mm_online = bool(oc.call("join_ranked_matchmaking", mode_id, team_id))
	if not _mm_online and _mm_count_lbl != null:
		_mm_count_lbl.text = "Jogadores: 1  •  Preparando bots..."


func _on_mm_status_updated(status: Dictionary) -> void:
	if not _mm_active:
		return
	_mm_players_count = maxi(1, int(status.get("count", 1)))
	if _mm_count_lbl != null:
		_mm_count_lbl.text = "Jogadores: %d" % _mm_players_count


func _on_mm_found(_match_data: Dictionary) -> void:
	if not _mm_active:
		return
	_mm_active = false
	if _mm_overlay != null:
		_mm_overlay.visible = false
	_enter_ranked_ilha_verde("PARTIDA ENCONTRADA • CARREGANDO ILHA VERDE...")


func _cancel_ranked_matchmaking() -> void:
	_mm_active = false
	_mm_online = false
	if _mm_overlay != null:
		_mm_overlay.visible = false
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null and oc.has_method("cancel_ranked_matchmaking"):
		oc.call("cancel_ranked_matchmaking")


func _tick_ranked_matchmaking(delta: float) -> void:
	if not _mm_active:
		return
	_mm_elapsed += delta
	var secs := int(floor(_mm_elapsed))
	if _mm_timer_lbl != null:
		_mm_timer_lbl.text = "%02d:%02d" % [secs / 60, secs % 60]
	if not _mm_online and _mm_elapsed >= 2.0:
		_mm_active = false
		if _mm_overlay != null:
			_mm_overlay.visible = false
		_enter_ranked_ilha_verde("CARREGANDO ILHA VERDE...")
	elif _mm_online and _mm_elapsed >= 12.0:
		# Fallback de segurança caso o túnel/servidor desconecte durante o pareamento
		_cancel_ranked_matchmaking()
		_enter_ranked_ilha_verde("CARREGANDO ILHA VERDE...")


func _enter_ranked_ilha_verde(banner: String) -> void:
	if ResourceLoader.exists("res://scenes/arena/ilha_verde.tscn"):
		if SceneTransition != null:
			SceneTransition.change_scene("res://scenes/arena/ilha_verde.tscn", banner)
		else:
			get_tree().change_scene_to_file("res://scenes/arena/ilha_verde.tscn")
	elif ResourceLoader.exists("res://scenes/arena/arena.tscn"):
		if SceneTransition != null:
			SceneTransition.change_scene("res://scenes/arena/arena.tscn", "CARREGANDO ARENA...")
		else:
			get_tree().change_scene_to_file("res://scenes/arena/arena.tscn")


func _set_locker_stage_framing(locker_open: bool) -> void:
	if _jade_stage == null:
		return
	if locker_open:
		_jade_stage.anchor_left = 0.50
		_jade_stage.anchor_right = 0.96
	else:
		_anchor_src(_jade_stage, 770.0, 150.0, 560.0, 712.0)


func _on_inventory_equipment_changed(_slot: String, _item_id: String) -> void:
	_sync_pedestal_character_skin()
	_sync_pedestal_jetpack()


func _sync_pedestal_character_skin() -> void:
	if _jade_model == null or not is_instance_valid(_jade_model):
		return
	var inv_mgr := get_node_or_null("/root/InventoryManager")
	var cid := "char_ayla"
	if inv_mgr != null and inv_mgr.has_method("get_equipped_character_id"):
		cid = str(inv_mgr.call("get_equipped_character_id"))
	HeroinaSkinApplier.apply_character_skin(_jade_model, cid)


func _on_inventory_coins_changed(_new_coins: int) -> void:
	_refresh_all()


func _sync_pedestal_jetpack() -> void:
	if _pedestal_jetpack_vfx != null and is_instance_valid(_pedestal_jetpack_vfx):
		_pedestal_jetpack_vfx.detach()
		_pedestal_jetpack_vfx.queue_free()
		_pedestal_jetpack_vfx = null
	if _pedestal_jetpack != null and is_instance_valid(_pedestal_jetpack):
		var par := _pedestal_jetpack.get_parent()
		if par != null:
			par.remove_child(_pedestal_jetpack)
		_pedestal_jetpack.queue_free()
		_pedestal_jetpack = null

	if _jade_model == null or not is_instance_valid(_jade_model):
		return
	var inv_mgr := get_node_or_null("/root/InventoryManager")
	var should_equip := true
	var jp_path := "res://assets/equipment/jetpack_universal.glb"
	if inv_mgr != null:
		should_equip = bool(inv_mgr.call("is_jetpack_equipped"))
		jp_path = str(inv_mgr.call("get_equipped_jetpack_model_path"))
	if not should_equip or jp_path == "" or not ResourceLoader.exists(jp_path):
		return

	var ps := load(jp_path) as PackedScene
	if ps == null:
		return
	var jp := ps.instantiate() as Node3D
	if jp == null:
		return
	jp.name = "EquippedJetpack"
	var socket := _jade_model.find_child("JetpackSocket", true, false) as Node3D
	if socket != null:
		socket.add_child(jp)
		jp.position = Vector3.ZERO
		jp.rotation = Vector3.ZERO
	else:
		_jade_model.add_child(jp)
		jp.position = Vector3(0.0, 1.12, -0.17)
	_pedestal_jetpack = jp
	var jp_skin := "jetpack_universal"
	if inv_mgr != null and inv_mgr.has_method("get_equipped_jetpack_skin_id"):
		jp_skin = str(inv_mgr.call("get_equipped_jetpack_skin_id"))
	HeroinaSkinApplier.apply_jetpack_skin(jp, jp_skin)

	var vfx := JetpackThrusterVFX.new()
	vfx.name = "LobbyJetpackVFX"
	jp.add_child(vfx)
	vfx.attach_to_jetpack(jp)
	vfx.set_mode("idle")
	_pedestal_jetpack_vfx = vfx


func _exit_tree() -> void:
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null and oc.has_signal("status_updated") and oc.status_updated.is_connected(_on_online_status_updated):
		oc.status_updated.disconnect(_on_online_status_updated)


func _on_online_status_updated(online: bool, maintenance: bool, message: String, eta: String) -> void:
	_update_server_status_pill(online)
	if not online:
		if _maintenance_status_lbl != null and _maintenance_overlay != null and _maintenance_overlay.visible:
			_maintenance_status_lbl.text = "Servidor ainda indisponível. Tente novamente em instantes."
		return
	if maintenance:
		_maintenance_is_local_preview = false
		_on_maintenance_changed(true, message)
		if _maintenance_eta_lbl != null:
			_maintenance_eta_lbl.text = "●  Previsão de retorno: %s" % (eta if eta != "" else "Em breve")
		if _maintenance_status_lbl != null:
			_maintenance_status_lbl.text = "Status verificado com o servidor oficial do Neo Royale."
	else:
		if not _maintenance_is_local_preview:
			_on_maintenance_changed(false, "")


func _on_retry_maintenance_pressed() -> void:
	if SoundManager:
		SoundManager.play_sfx("ui_click")
	if _maintenance_status_lbl != null:
		_maintenance_status_lbl.text = "Verificando status do servidor..."
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null and oc.has_method("check_status"):
		oc.call("check_status")


func _on_maintenance_changed(active: bool, message: String) -> void:
	_maintenance_overlay.visible = active
	_maintenance_msg_lbl.text = message if message != "" else "Servidores em manutenção programada para atualização da Temporada 05."
	if _maintenance_eta_lbl != null and GameState != null:
		var eta_txt := str(GameState.maintenance_eta)
		_maintenance_eta_lbl.text = ("●  " + eta_txt) if eta_txt.begins_with("Previsão") else ("●  Previsão de retorno: " + (eta_txt if eta_txt != "" else "Em breve"))
	if _maintenance_close_preview_btn != null:
		_maintenance_close_preview_btn.visible = _maintenance_is_local_preview


func _refresh_mode_toggle() -> void:
	var is_duo := GameState != null and GameState.is_duo_mode()
	if _mode_solo_btn != null:
		var sb_s := StyleBoxFlat.new()
		sb_s.bg_color = Color("#0284C7") if not is_duo else Color(0.09, 0.16, 0.28, 0.75)
		sb_s.set_corner_radius_all(8)
		_mode_solo_btn.add_theme_stylebox_override("normal", sb_s)
		_mode_solo_btn.add_theme_stylebox_override("hover", sb_s)
		_mode_solo_btn.add_theme_color_override("font_color", Color.WHITE if not is_duo else Color("#94A3B8"))
	if _mode_duo_btn != null:
		var sb_d := StyleBoxFlat.new()
		sb_d.bg_color = Color("#EAB308") if is_duo else Color(0.09, 0.16, 0.28, 0.75)
		sb_d.set_corner_radius_all(8)
		_mode_duo_btn.add_theme_stylebox_override("normal", sb_d)
		_mode_duo_btn.add_theme_stylebox_override("hover", sb_d)
		_mode_duo_btn.add_theme_color_override("font_color", Color("#0B1324") if is_duo else Color("#94A3B8"))
	var oc := get_node_or_null("/root/OnlineClient")
	var reqs: Array = oc.get("incoming_friend_requests") if oc != null else []
	if _friends_badge_lbl != null:
		_friends_badge_lbl.visible = reqs.size() > 0
		_friends_badge_lbl.text = str(reqs.size())
	if _duo_status_lbl != null:
		if is_duo:
			var party_d: Dictionary = oc.get("current_duo_party") if oc != null else {}
			var members: Array = party_d.get("members", []) if typeof(party_d.get("members")) == TYPE_ARRAY else []
			if members.size() >= 2:
				_duo_status_lbl.text = "DUO PRONTO (2/2) • GRUPO %s" % str(party_d.get("code", ""))
			elif members.size() == 1:
				_duo_status_lbl.text = "DUO 1/2 (%s) • CONVIDE UM AMIGO OU JOGUE COM IA" % str(party_d.get("code", ""))
			else:
				_duo_status_lbl.text = "RANQUEADA DUO • AMIGO OU PARCEIRO IA"
		else:
			_duo_status_lbl.text = ""


func _refresh_all() -> void:
	_refresh_mode_toggle()
	if not GameState:
		return
	if _coins_value_lbl != null:
		var inv_mgr := get_node_or_null("/root/InventoryManager")
		var disp_coins: int = int(inv_mgr.coins) if inv_mgr != null else int(GameState.coins)
		_coins_value_lbl.text = GameState.format_number(disp_coins)

	# Rank badge + dynamic tier (texto ao lado do emblema recortado)
	if RankSystem:
		var tier := RankSystem.get_tier(GameState.rank_points)
		var tier_name := str(tier["name"])
		if _rank_name_lbl != null:
			_rank_name_lbl.text = tier_name.to_upper()
			var tcol: Color = tier["color"]
			if tier_name.to_lower() == "ouro":
				tcol = Color("#FFD45A")
			elif tier_name.to_lower() == "bronze":
				tcol = Color("#F2A663")
			_rank_name_lbl.add_theme_color_override("font_color", tcol)
			if _rank_bar_fill != null:
				_rank_bar_fill.color = tcol
		if _rank_pts_lbl != null:
			_rank_pts_lbl.text = "%d PTS" % GameState.rank_points
		if _rank_bar_fill != null:
			var prog := clampf(RankSystem.get_progress_to_next(GameState.rank_points), 0.0, 1.0)
			_rank_bar_fill.anchor_right = maxf(prog, 0.04)
			_rank_bar_fill.offset_right = 0
		if _rank_icon_rect != null and tier_name.to_lower() != "ouro":
			var icon_path: String = str(RANK_ICON_PATHS.get(tier_name.to_lower(), ""))
			var icon_tex := _load_clean_texture(icon_path) if icon_path != "" else null
			if icon_tex != null:
				_rank_icon_rect.texture = icon_tex
		elif _rank_icon_rect != null:
			_rank_icon_rect.texture = _load_clean_texture(EXACT_DIR + "badge_ouro.png")

	# Squad counter + server status
	if _squad_count_lbl != null:
		_squad_count_lbl.text = "%d/4" % GameState.get_squad_count()
	var oc := get_node_or_null("/root/OnlineClient")
	var is_online: bool = (oc != null and (oc.get("is_online") == true or oc.get("server_online") == true))
	_update_server_status_pill(is_online)

	# Pedestal buttons
	for i in range(mini(3, _pedestal_btns.size())):
		var slot: Dictionary = GameState.squad_slots[i + 1]
		var occupied: bool = bool(slot.get("occupied", false))
		if occupied:
			_pedestal_checks[i].visible = true
			_pedestal_tags[i].text = "%s (%s)" % [str(slot["name"]), str(slot["hero"]).replace("Jade", "Heroína")]
		else:
			_pedestal_checks[i].visible = false
			_pedestal_tags[i].text = ""

	# Notification dots
	if _mail_dot != null:
		_mail_dot.visible = GameState.get_unread_mail_count() > 0
	if _bp_dot != null:
		_bp_dot.visible = GameState.get_claimable_bp_count() > 0
	_maintenance_overlay.visible = GameState.maintenance_active
	_maintenance_msg_lbl.text = GameState.maintenance_message
	if _account_id_badge != null:
		var aid := GameState.account_id if GameState.account_id != "" else (str(oc.call("get_local_friend_code")) if oc != null else "NR-XXXX")
		var uname := GameState.account_username if GameState.account_username != "" else GameState.player_name
		_account_id_badge.text = "%s  •  ID: %s" % [uname, aid]
	_refresh_duo_partner_pad()


func _on_preview_maintenance() -> void:
	_menu_popup.visible = false
	if GameState:
		_maintenance_is_local_preview = true
		GameState.set_maintenance(true, "Servidores em manutenção programada para atualização da Temporada 05.", "19:30 BRT (~30 min)")


func _update_server_status_pill(is_online: bool) -> void:
	if _server_lbl == null:
		return
	if _signal_bars != null:
		_signal_bars.set("bar_color", Color("#34D399") if is_online else Color("#FBBF24"))
		_signal_bars.queue_redraw()
	var region := GameState.server_region if GameState != null else "SA"
	if is_online:
		_server_lbl.text = "Servidor: %s" % region
		_server_lbl.add_theme_color_override("font_color", Color.WHITE)
		if _server_pill_sb != null:
			_server_pill_sb.border_color = Color("#10B981")
			_server_pill_sb.bg_color = Color(0.03, 0.13, 0.12, 0.96)
	else:
		_server_lbl.text = "Servidor: %s" % region
		_server_lbl.add_theme_color_override("font_color", Color.WHITE)
		if _server_pill_sb != null:
			_server_pill_sb.border_color = Color("#F59E0B")
			_server_pill_sb.bg_color = Color(0.12, 0.09, 0.03, 0.96)


func _ground_lobby_heroina_feet(hero: Node) -> void:
	if _jade_pivot == null or hero == null or not is_instance_valid(hero):
		return
	var skel := hero.find_child("GeneralSkeleton", true, false) as Skeleton3D
	if skel == null:
		skel = hero.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return
	var preview_ap := _find_anim_player(hero)
	if preview_ap != null and preview_ap.assigned_animation == &"preview/Idle":
		# A pose de exibição coloca as duas solas exatamente em y = 0.
		_jade_pivot.position.y = 0.0
		var sh := _jade_viewport.get_node_or_null("JadeContactShadow") as Node3D
		if sh != null:
			sh.position.y = 0.002

func _set_lobby_3d_paused(paused: bool) -> void:
	if _jade_viewport != null and is_instance_valid(_jade_viewport):
		_jade_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED if paused else SubViewport.UPDATE_ALWAYS
	if _partner_viewport != null and is_instance_valid(_partner_viewport):
		var show_p := (not paused) and (_partner_stage != null and _partner_stage.visible)
		_partner_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if show_p else SubViewport.UPDATE_DISABLED
	if _jade_stage != null and is_instance_valid(_jade_stage):
		_jade_stage.visible = not paused


# ───────────────────────── Parceiro Duo 3D no 2º Pedestal (v12) ─────────────────────────

func _build_partner_stage() -> void:
	_partner_stage = SubViewportContainer.new()
	_partner_stage.name = "DuoPartnerStage3D"
	_partner_stage.stretch = true
	if OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios"):
		_partner_stage.stretch_shrink = 2
	_partner_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_partner_stage.visible = false
	# Posicionado centralizado sobre o 2º pedestal ciano à direita (centro x=1441, pés plantados no pad y~835)
	_anchor_src(_partner_stage, 1171.0, 206.0, 540.0, 655.0)
	add_child(_partner_stage)

	_partner_viewport = SubViewport.new()
	_partner_viewport.name = "DuoPartnerViewport"
	_partner_viewport.own_world_3d = true
	_partner_viewport.transparent_bg = true
	_partner_viewport.msaa_3d = Viewport.MSAA_DISABLED if (OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios")) else Viewport.MSAA_2X
	_partner_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_partner_viewport.handle_input_locally = false
	_partner_stage.add_child(_partner_viewport)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.88, 0.96)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 0.82
	var we := WorldEnvironment.new()
	we.environment = env
	_partner_viewport.add_child(we)

	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.95, 0.86)
	key.light_energy = 0.78
	key.rotation_degrees = Vector3(-38.0, 28.0, 0.0)
	_partner_viewport.add_child(key)

	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.25, 0.92, 1.0)
	rim.light_energy = 0.72
	rim.rotation_degrees = Vector3(-18.0, 205.0, 0.0)
	_partner_viewport.add_child(rim)

	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.80, 0.90, 1.0)
	fill.light_energy = 0.45
	fill.rotation_degrees = Vector3(-12.0, -40.0, 0.0)
	_partner_viewport.add_child(fill)

	var cam := Camera3D.new()
	cam.fov = 26.0
	cam.near = 0.05
	cam.far = 40.0
	_partner_viewport.add_child(cam)
	cam.position = Vector3(0.0, 0.86, 4.18)
	cam.look_at(Vector3(0.0, 0.81, 0.0), Vector3.UP)
	cam.current = true

	_partner_pivot = Node3D.new()
	_partner_pivot.name = "DuoPartnerPivot"
	_partner_pivot.position = Vector3(0.0, -0.04, 0.0)
	_partner_pivot.rotation_degrees.y = -12.0
	_partner_viewport.add_child(_partner_pivot)

	var hero_scene := HeroinaAnimationLoader.get_cached_heroina_scene(HEROINA_SCENE_PATH)
	if hero_scene != null:
		var phero := hero_scene.instantiate()
		phero.name = "DuoPartnerPreview"
		_partner_pivot.add_child(phero)
		HeroinaAnimationLoader.attach_to_heroina(phero)
		HeroinaAnimationLoader.play_preview_idle(phero as Node3D)
		var pskel := phero.find_child("GeneralSkeleton", true, false) as Skeleton3D
		if pskel == null:
			pskel = phero.find_child("Skeleton3D", true, false) as Skeleton3D
		if pskel != null:
			var phair := HeroinaHairPhysics.new()
			phair.name = "HeroinaHairPhysics"
			phair.wind_strength = 0.14
			phair.animate_skirt = true
			phero.add_child(phair)
			phair.attach_to_skeleton(pskel)
		_partner_model = phero as Node3D
		call_deferred("_ground_lobby_heroina_feet", phero)

	# Nametag flutuante + Rank + PRONTO acima da cabeça do parceiro
	_partner_tag_panel = PanelContainer.new()
	_partner_tag_panel.name = "DuoPartnerNametag"
	_partner_tag_panel.visible = false
	_anchor_src(_partner_tag_panel, 1316.0, 146.0, 250.0, 66.0)
	var tag_sb := StyleBoxFlat.new()
	tag_sb.bg_color = Color(0.04, 0.09, 0.19, 0.90)
	tag_sb.border_color = Color("#4ADE80")
	tag_sb.set_border_width_all(2)
	tag_sb.set_corner_radius_all(10)
	tag_sb.content_margin_left = 10
	tag_sb.content_margin_right = 10
	tag_sb.content_margin_top = 6
	tag_sb.content_margin_bottom = 6
	_partner_tag_panel.add_theme_stylebox_override("panel", tag_sb)
	add_child(_partner_tag_panel)

	var thb := HBoxContainer.new()
	thb.add_theme_constant_override("separation", 8)
	_partner_tag_panel.add_child(thb)

	var tvb := VBoxContainer.new()
	tvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tvb.add_theme_constant_override("separation", 1)
	thb.add_child(tvb)

	_partner_name_lbl = Label.new()
	_partner_name_lbl.text = "Amigo"
	_partner_name_lbl.add_theme_font_size_override("font_size", 14)
	_partner_name_lbl.add_theme_color_override("font_color", Color.WHITE)
	tvb.add_child(_partner_name_lbl)

	_partner_meta_lbl = Label.new()
	_partner_meta_lbl.text = "BRONZE  •  ● PRONTO"
	_partner_meta_lbl.add_theme_font_size_override("font_size", 11)
	_partner_meta_lbl.add_theme_color_override("font_color", Color("#4ADE80"))
	tvb.add_child(_partner_meta_lbl)

	var kick_btn := Button.new()
	kick_btn.text = "✕"
	kick_btn.custom_minimum_size = Vector2(28, 28)
	kick_btn.pressed.connect(func() -> void:
		var oc := get_node_or_null("/root/OnlineClient")
		if oc != null:
			oc.call("leave_duo_party")
		if GameState != null:
			GameState.clear_duo_partner()
	)
	thb.add_child(kick_btn)


func _refresh_duo_partner_pad() -> void:
	var partner: Dictionary = GameState.duo_partner if GameState != null else {}
	var has_partner := not partner.is_empty()
	if _partner_stage != null:
		_partner_stage.visible = has_partner
	if _partner_viewport != null:
		_partner_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if (has_partner and _active_modal == null) else SubViewport.UPDATE_DISABLED
	if _partner_tag_panel != null:
		_partner_tag_panel.visible = has_partner
	# Esconde os ícones "+" do lado direito enquanto o amigo estiver ocupando o 2º pedestal ciano
	if _pedestal_btns.size() >= 2:
		_pedestal_btns[1].visible = not has_partner
	if _pedestal_btns.size() >= 3:
		_pedestal_btns[2].visible = not has_partner
	if not has_partner:
		return
	var nick := str(partner.get("nickname", partner.get("name", "Amigo")))
	var rank_name := str(partner.get("rank_name", "Bronze")).to_upper()
	var is_ready := bool(partner.get("ready", true))
	if _partner_name_lbl != null:
		_partner_name_lbl.text = nick
	if _partner_meta_lbl != null:
		_partner_meta_lbl.text = "%s  •  %s" % [rank_name, "● PRONTO" if is_ready else "AGUARDANDO"]
		_partner_meta_lbl.add_theme_color_override("font_color", Color("#4ADE80") if is_ready else Color("#FACC15"))
	var cid := str(partner.get("char_id", "char_kira_neon"))
	if _partner_model != null and is_instance_valid(_partner_model) and cid != _partner_applied_char:
		_partner_applied_char = cid
		HeroinaSkinApplier.apply_character_skin(_partner_model, cid)


func set_demo_duo_partner(partner: Dictionary) -> void:
	if GameState != null:
		GameState.set_match_mode("duo_ranked")
		GameState.set_duo_partner(partner)
	_refresh_all()


func _on_lobby_duo_party_updated(_party: Dictionary) -> void:
	_refresh_all()


# ───────────────────────── Login & Banner de Atualização (v12) ─────────────────────────

func _check_initial_login() -> void:
	if not is_inside_tree() or GameState == null:
		return
	if DisplayServer.get_name() == "headless":
		return
	if get_tree() != null and get_tree().current_scene != self:
		return
	if not GameState.has_saved_account():
		open_login_screen(false)


func open_login_screen(allow_close: bool = true) -> Node:
	var inst := open_scene("login")
	if inst != null and inst.has_method("configure"):
		inst.call("configure", allow_close, "login")
	if inst != null and inst.has_signal("login_completed"):
		inst.connect("login_completed", func(_d: Dictionary) -> void:
			_active_modal = null
			_set_lobby_3d_paused(false)
			_refresh_all()
		)
	return inst


func _build_update_banner() -> void:
	_update_banner_btn = Button.new()
	_update_banner_btn.name = "UpdateAvailableBanner"
	_update_banner_btn.text = "✦ NOVA ATUALIZAÇÃO DISPONÍVEL! TOQUE PARA ATUALIZAR"
	_update_banner_btn.visible = false
	_anchor_src(_update_banner_btn, 720.0, 18.0, 656.0, 44.0)
	_update_banner_btn.add_theme_font_size_override("font_size", 13)
	_update_banner_btn.add_theme_color_override("font_color", Color("#052E16"))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#4ADE80")
	sb.border_color = Color("#BBF7D0")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	_update_banner_btn.add_theme_stylebox_override("normal", sb)
	_update_banner_btn.add_theme_stylebox_override("hover", sb)
	_update_banner_btn.pressed.connect(func() -> void:
		var upd := get_node_or_null("/root/UpdaterSystem")
		if upd != null:
			upd.call("show_update_modal", self)
	)
	add_child(_update_banner_btn)


func _on_update_available(info: Dictionary) -> void:
	if _update_banner_btn != null:
		_update_banner_btn.text = "✦ NOVA VERSÃO %s DISPONÍVEL! TOQUE PARA ATUALIZAR" % str(info.get("version", ""))
		_update_banner_btn.visible = true
