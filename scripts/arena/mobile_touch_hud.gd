class_name MobileTouchHUD
extends Control
const HudLayoutEditorScript := preload("res://scenes/ui/hud_layout_editor.gd")
## Controles Touch Mobile (Android/iOS) do Neo Royale — estilo Farlight 84 / Blood Strike / PUBG Mobile.
## Joystick virtual ergonômico à esquerda + cluster curvo de combate à direita.

signal move_vector_changed(vec: Vector2)
signal fire_state_changed(active: bool)
signal ads_toggled(active: bool)
signal action_triggered(action_name: String)

const COL_CYAN := Color("#38BDF8")
const COL_EMERALD := Color("#10B981")
const COL_AMBER := Color("#FBBF24")
const COL_CORAL := Color("#FB7185")
const COL_PINK := Color("#F472B6")
const COL_SLATE := Color("#0F172A")
const COL_LIGHT := Color("#F8FAFC")


class VirtualThumbstick extends Control:
	signal vector_changed(vec: Vector2)

	const OUTER_SIZE := 166.0
	const KNOB_SIZE := 70.0
	const MAX_RADIUS := 50.0

	var move_vector: Vector2 = Vector2.ZERO
	var _active_touch_idx: int = -1
	var _mouse_dragging: bool = false

	func _init() -> void:
		name = "VirtualThumbstick"
		custom_minimum_size = Vector2(OUTER_SIZE, OUTER_SIZE)
		size = Vector2(OUTER_SIZE, OUTER_SIZE)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func get_move_vector() -> Vector2:
		return move_vector

	func set_vector_external(vec: Vector2) -> void:
		move_vector = vec.limit_length(1.0)
		queue_redraw()
		vector_changed.emit(move_vector)

	func reset_stick() -> void:
		_active_touch_idx = -1
		_mouse_dragging = false
		if move_vector != Vector2.ZERO:
			move_vector = Vector2.ZERO
			queue_redraw()
			vector_changed.emit(move_vector)

	func _gui_input(event: InputEvent) -> void:
		var center := size * 0.5
		if event is InputEventScreenTouch:
			var te := event as InputEventScreenTouch
			if te.pressed and not te.canceled and _active_touch_idx == -1:
				_active_touch_idx = te.index
				_update_from_local(te.position - center)
				accept_event()
			elif (not te.pressed or te.canceled) and te.index == _active_touch_idx:
				reset_stick()
				accept_event()
		elif event is InputEventScreenDrag:
			var de := event as InputEventScreenDrag
			if de.index == _active_touch_idx:
				_update_from_local(de.position - center)
				accept_event()
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			# Ignora o mouse emulado a partir do toque (evita processar o mesmo dedo duas vezes).
			if mb.device == InputEvent.DEVICE_ID_EMULATION:
				return
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_mouse_dragging = true
					_update_from_local(mb.position - center)
					accept_event()
				elif _mouse_dragging:
					reset_stick()
					accept_event()
		elif event is InputEventMouseMotion and _mouse_dragging and event.device != InputEvent.DEVICE_ID_EMULATION:
			var mm := event as InputEventMouseMotion
			_update_from_local(mm.position - center)
			accept_event()

	func _update_from_local(delta_pos: Vector2) -> void:
		var clamped := delta_pos
		if clamped.length() > MAX_RADIUS:
			clamped = clamped.normalized() * MAX_RADIUS
		var new_vec := clamped / MAX_RADIUS
		if new_vec.length() < 0.06:
			new_vec = Vector2.ZERO
		move_vector = new_vec
		queue_redraw()
		vector_changed.emit(move_vector)

	func _draw() -> void:
		var center := size * 0.5
		var outer_r := OUTER_SIZE * 0.5 - 3.0
		var knob_r := KNOB_SIZE * 0.5
		var active := move_vector.length() > 0.05

		# Soft outer glow ring
		draw_arc(center, outer_r + 2.0, 0.0, TAU, 56, Color(0.22, 0.74, 0.97, 0.24 if active else 0.14), 5.0, true)
		# Translucent dark slate base
		draw_circle(center, outer_r, Color(0.06, 0.09, 0.16, 0.58))
		# Inner guide ring
		draw_arc(center, outer_r * 0.62, 0.0, TAU, 48, Color(0.56, 0.85, 0.98, 0.18), 1.5, true)
		# Crisp cyan outer border
		draw_arc(center, outer_r, 0.0, TAU, 56, Color(0.22, 0.74, 0.97, 0.82 if active else 0.55), 2.5, true)

		# 4 directional chevron arrows (N / S / E / W)
		var dirs := [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]
		for d in dirs:
			var dv: Vector2 = d
			var tip := center + dv * (outer_r - 10.0)
			var perp := Vector2(-dv.y, dv.x)
			var base_a := tip - dv * 7.0 + perp * 6.0
			var base_b := tip - dv * 7.0 - perp * 6.0
			var dir_align := move_vector.dot(dv)
			var col := Color(0.22, 0.74, 0.97, 0.95) if dir_align > 0.35 else Color(0.82, 0.93, 0.99, 0.45)
			draw_line(base_a, tip, col, 2.2, true)
			draw_line(base_b, tip, col, 2.2, true)

		# Glowing cyan inner knob (62x62 px)
		var knob_pos := center + move_vector * MAX_RADIUS
		draw_circle(knob_pos, knob_r + 5.0, Color(0.22, 0.74, 0.97, 0.30 if active else 0.18))
		draw_circle(knob_pos, knob_r, Color(0.08, 0.24, 0.38, 0.90))
		draw_circle(knob_pos, knob_r - 5.0, Color(0.22, 0.74, 0.97, 0.86 if active else 0.68))
		draw_circle(knob_pos, knob_r * 0.42, Color(0.88, 0.97, 1.0, 0.92))
		draw_arc(knob_pos, knob_r, 0.0, TAU, 40, Color("#E0F2FE"), 2.2, true)


class TouchCircleButton extends Control:
	signal pressed_down()
	signal released_up()

	var diameter: float = 56.0
	var icon_text: String = ""
	var icon_texture: Texture2D = null
	var label_text: String = ""
	var badge_text: String = ""
	var accent_color: Color = Color("#38BDF8")
	var rim_color: Color = Color("#38BDF8")
	var fill_color: Color = Color(0.06, 0.09, 0.16, 0.72)
	var is_pressed: bool = false
	var is_toggled_on: bool = false
	var cooldown_text: String = ""
	var _touch_idx: int = -1

	func setup(p_name: String, p_diameter: float, p_icon: String, p_label: String, p_accent: Color, p_rim: Color = Color.TRANSPARENT, p_icon_path: String = "") -> void:
		name = p_name
		diameter = p_diameter
		icon_text = p_icon
		label_text = p_label
		accent_color = p_accent
		rim_color = p_rim if p_rim.a > 0.01 else p_accent
		custom_minimum_size = Vector2(diameter, diameter)
		size = Vector2(diameter, diameter)
		if p_icon_path != "" and ResourceLoader.exists(p_icon_path):
			icon_texture = load(p_icon_path) as Texture2D
		mouse_filter = Control.MOUSE_FILTER_STOP
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			var te := event as InputEventScreenTouch
			if te.pressed and not te.canceled and _touch_idx == -1:
				_touch_idx = te.index
				is_pressed = true
				queue_redraw()
				pressed_down.emit()
				accept_event()
			elif (not te.pressed or te.canceled) and te.index == _touch_idx:
				_release_press()
				accept_event()
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			# Ignora o mouse emulado a partir do toque (evita disparo duplo: pulo 2x, MIRA liga/desliga).
			if mb.device == InputEvent.DEVICE_ID_EMULATION:
				return
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					is_pressed = true
					queue_redraw()
					pressed_down.emit()
					accept_event()
				elif is_pressed:
					is_pressed = false
					queue_redraw()
					released_up.emit()
					accept_event()

	## Solta o botao (dedo/mouse) e emite released_up uma unica vez se estava pressionado.
	func _release_press() -> void:
		_touch_idx = -1
		if is_pressed:
			is_pressed = false
			queue_redraw()
			released_up.emit()

	## Cancela qualquer toque ativo sem deixar o botao preso como "pressionado".
	func cancel_touch() -> void:
		_release_press()

	func _draw() -> void:
		var center := size * 0.5
		var r := diameter * 0.5 - 2.5
		var lit := is_pressed or is_toggled_on
		var font := ThemeDB.fallback_font

		# Outer glow halo
		var halo_col := Color(rim_color.r, rim_color.g, rim_color.b, 0.42 if lit else 0.22)
		draw_circle(center, r + 3.0, halo_col)

		# Translucent dark slate core
		var core_col := Color(accent_color.r * 0.35, accent_color.g * 0.35, accent_color.b * 0.35, 0.88) if lit else fill_color
		draw_circle(center, r, core_col)

		# Subtle inner ring
		draw_arc(center, r - 4.0, 0.0, TAU, 40, Color(accent_color.r, accent_color.g, accent_color.b, 0.32), 1.5, true)

		# Crisp outer rim
		draw_arc(center, r, 0.0, TAU, 48, Color.WHITE if is_pressed else rim_color, 3.0 if diameter >= 76.0 else 2.4, true)

		if font != null:
			var icon_sz := 22 if diameter >= 76.0 else 16
			var lbl_sz := 10 if diameter >= 76.0 else 8
			var main_col := Color.WHITE if cooldown_text == "" else Color("#94A3B8")

			# Official PNG icon (fallback to glyph or cooldown text)
			if cooldown_text == "" and icon_texture != null:
				var tex_sz := diameter * (0.52 if label_text != "" else 0.62)
				var tex_cy := center.y - (5.0 if label_text != "" else 0.0)
				var dst := Rect2(center.x - tex_sz * 0.5, tex_cy - tex_sz * 0.5, tex_sz, tex_sz)
				draw_texture_rect(icon_texture, dst, false, main_col)
			else:
				var icon_str := cooldown_text if cooldown_text != "" else icon_text
				var icon_size_vec := font.get_string_size(icon_str, HORIZONTAL_ALIGNMENT_CENTER, -1, icon_sz)
				var icon_y := center.y + (2.0 if label_text != "" else icon_sz * 0.35)
				draw_string(font, Vector2(center.x - icon_size_vec.x * 0.5, icon_y), icon_str, HORIZONTAL_ALIGNMENT_LEFT, -1, icon_sz, main_col)

			# Micro label below icon
			if label_text != "":
				var lbl_size_vec := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_CENTER, -1, lbl_sz)
				var lbl_y := center.y + r * 0.58
				draw_string(font, Vector2(center.x - lbl_size_vec.x * 0.5, lbl_y), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, lbl_sz, Color("#E2E8F0"))

			# Top-right charge badge (e.g. Jetpack x2)
			if badge_text != "":
				var badge_pos := Vector2(center.x + r * 0.62, center.y - r * 0.62)
				draw_circle(badge_pos, 11.0, Color("#0F172A"))
				draw_arc(badge_pos, 11.0, 0.0, TAU, 24, accent_color, 2.0, true)
				var bsz := font.get_string_size(badge_text, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
				draw_string(font, Vector2(badge_pos.x - bsz.x * 0.5, badge_pos.y + 4.0), badge_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, accent_color)


var thumbstick: VirtualThumbstick
var fire_btn: TouchCircleButton
var ads_btn: TouchCircleButton
var jump_btn: TouchCircleButton
var reload_btn: TouchCircleButton
var jetpack_btn: TouchCircleButton
var heal_btn: TouchCircleButton
var roll_btn: TouchCircleButton
var crouch_btn: TouchCircleButton
var revive_btn: TouchCircleButton
var ability_btn: TouchCircleButton
var parachute_btn: TouchCircleButton
var pickup_btn: Button

var is_firing: bool = false
var is_ads_active: bool = false
var _bound_player: Node = null


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			release_all_inputs()
		NOTIFICATION_VISIBILITY_CHANGED:
			if is_inside_tree() and not is_visible_in_tree():
				release_all_inputs()


## Rastreia soltura/cancelamento pelo indice do dedo mesmo quando o dedo sai do controle,
## e soltura do mouse fora do botao. Garante que joystick/tiro nunca fiquem presos.
func bind_player(p: Node) -> void:
	if p == null or _bound_player == p:
		return
	_bound_player = p
	if not move_vector_changed.is_connected(_forward_move_to_player):
		move_vector_changed.connect(_forward_move_to_player)
	if not fire_state_changed.is_connected(_forward_fire_to_player):
		fire_state_changed.connect(_forward_fire_to_player)
	if not ads_toggled.is_connected(_forward_ads_to_player):
		ads_toggled.connect(_forward_ads_to_player)


func _forward_move_to_player(vec: Vector2) -> void:
	if _bound_player != null and is_instance_valid(_bound_player) and _bound_player.has_method("set_touch_move"):
		_bound_player.call("set_touch_move", vec)


func _forward_fire_to_player(active: bool) -> void:
	if _bound_player != null and is_instance_valid(_bound_player) and _bound_player.has_method("set_touch_fire"):
		_bound_player.call("set_touch_fire", active)


func _forward_ads_to_player(active: bool) -> void:
	if _bound_player != null and is_instance_valid(_bound_player) and _bound_player.has_method("set_touch_ads"):
		_bound_player.call("set_touch_ads", active)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		if te.pressed and not te.canceled:
			return
		if thumbstick != null and te.index == thumbstick._active_touch_idx:
			thumbstick.reset_stick()
		for btn in _circle_buttons():
			if te.index == btn._touch_idx:
				btn._release_press()
	elif event is InputEventScreenDrag:
		var de := event as InputEventScreenDrag
		if thumbstick != null and thumbstick.visible and de.index == thumbstick._active_touch_idx:
			var local_pos: Vector2 = thumbstick.get_global_transform_with_canvas().affine_inverse() * de.position
			thumbstick._update_from_local(local_pos - thumbstick.size * 0.5)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and mb.device != InputEvent.DEVICE_ID_EMULATION:
			if thumbstick != null and thumbstick._mouse_dragging:
				thumbstick.reset_stick()
			for btn in _circle_buttons():
				if btn.is_pressed and btn._touch_idx == -1:
					btn._release_press()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.device != InputEvent.DEVICE_ID_EMULATION and thumbstick != null and thumbstick.visible and thumbstick._mouse_dragging:
			var local_pos: Vector2 = thumbstick.get_global_transform_with_canvas().affine_inverse() * mm.position
			thumbstick._update_from_local(local_pos - thumbstick.size * 0.5)


func _circle_buttons() -> Array[TouchCircleButton]:
	var out: Array[TouchCircleButton] = []
	for b in [fire_btn, ads_btn, jump_btn, crouch_btn, reload_btn, jetpack_btn, heal_btn, roll_btn, revive_btn, ability_btn, parachute_btn]:
		if b != null:
			out.append(b)
	return out


## Libera joystick, tiro e botoes ativos (troca mobile/desktop, perda de foco, pausa do app).
func release_all_inputs() -> void:
	if thumbstick != null:
		thumbstick.reset_stick()
	for btn in _circle_buttons():
		btn.cancel_touch()
	if is_firing:
		is_firing = false
		fire_state_changed.emit(false)


func _ready() -> void:
	name = "MobileTouchHUD"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 40
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_controls()
	if GraphicsSettings != null and GraphicsSettings.has_method("get_hud_opacity"):
		apply_hud_preferences(GraphicsSettings.get_hud_opacity(), GraphicsSettings.get_hud_scale())


func _build_controls() -> void:
	# ── LEFT SIDE: Ergonomic Virtual Thumbstick (148×148 px) ──
	thumbstick = VirtualThumbstick.new()
	thumbstick.anchor_left = 0.0
	thumbstick.anchor_right = 0.0
	thumbstick.anchor_top = 1.0
	thumbstick.anchor_bottom = 1.0
	thumbstick.offset_left = 54.0
	thumbstick.offset_top = -214.0
	thumbstick.offset_right = 202.0
	thumbstick.offset_bottom = -66.0
	thumbstick.vector_changed.connect(func(v: Vector2) -> void:
		move_vector_changed.emit(v)
	)
	add_child(thumbstick)

	var move_hint := Label.new()
	move_hint.name = "ThumbstickLabel"
	move_hint.text = "MOVER"
	move_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	move_hint.anchor_left = 0.0
	move_hint.anchor_right = 0.0
	move_hint.anchor_top = 1.0
	move_hint.anchor_bottom = 1.0
	move_hint.offset_left = 54.0
	move_hint.offset_top = -60.0
	move_hint.offset_right = 202.0
	move_hint.offset_bottom = -42.0
	move_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	move_hint.add_theme_font_size_override("font_size", 10)
	move_hint.add_theme_color_override("font_color", Color(0.80, 0.92, 0.99, 0.78))
	add_child(move_hint)

	# ── RIGHT SIDE: Ergonomic Curved Battle Royale Action Cluster ──
	# 1. Large glowing ATIRAR button (84×84 px, coral/amber rim, hold-to-fire)
	fire_btn = _add_circle_btn("TouchFireButton", 112.0, "", "ATIRAR", COL_CORAL, COL_AMBER, -155.0, -195.0, "res://assets/ui/hud_icons/icon_fire.png")
	fire_btn.pressed_down.connect(func() -> void:
		is_firing = true
		fire_state_changed.emit(true)
	)
	fire_btn.released_up.connect(func() -> void:
		is_firing = false
		fire_state_changed.emit(false)
	)

	# 2. MIRA (ADS) toggle button (56×56 px, cyan)
	ads_btn = _add_circle_btn("TouchADSButton", 76.0, "", "MIRA", COL_CYAN, COL_CYAN, -104.0, -296.0, "res://assets/ui/hud_icons/icon_ads.png")
	ads_btn.pressed_down.connect(func() -> void:
		is_ads_active = not is_ads_active
		ads_btn.is_toggled_on = is_ads_active
		ads_btn.queue_redraw()
		ads_toggled.emit(is_ads_active)
	)

	# 3. PULAR / PARAQUEDAS button (58×58 px)
	jump_btn = _add_circle_btn("TouchJumpButton", 80.0, "", "PULAR", Color("#E0F2FE"), COL_CYAN, -198.0, -312.0, "res://assets/ui/hud_icons/icon_jump.png")
	jump_btn.pressed_down.connect(func() -> void:
		action_triggered.emit("jump")
	)

	# 4. RECARREGAR button (52×52 px, amber)
	reload_btn = _add_circle_btn("TouchReloadButton", 70.0, "", "RECAR.", COL_AMBER, COL_AMBER, -242.0, -206.0, "res://assets/ui/hud_icons/icon_reload.png")
	reload_btn.pressed_down.connect(func() -> void:
		action_triggered.emit("reload")
	)

	# 5. JETPACK button (60×60 px, cyan glow, shows charges)
	jetpack_btn = _add_circle_btn("TouchJetpackButton", 82.0, "", "JETPACK", COL_CYAN, Color("#7DD3FC"), -294.0, -294.0, "res://assets/ui/hud_icons/icon_jetpack.png")
	jetpack_btn.badge_text = "x2"
	jetpack_btn.queue_redraw()
	jetpack_btn.pressed_down.connect(func() -> void:
		action_triggered.emit("jetpack")
	)

	# 6. CURA button (54×54 px, emerald)
	heal_btn = _add_circle_btn("TouchHealButton", 72.0, "", "CURA", COL_EMERALD, Color("#34D399"), -262.0, -120.0, "res://assets/ui/hud_icons/icon_heal.png")
	heal_btn.pressed_down.connect(func() -> void:
		action_triggered.emit("heal")
	)

	# 7. ESQUIVA button (54×54 px, pink/magenta)
	roll_btn = _add_circle_btn("TouchRollButton", 74.0, "", "ESQUIVA", COL_PINK, Color("#F9A8D4"), -178.0, -92.0, "res://assets/ui/hud_icons/icon_dodge.png")

	# Dedicated AGACHAR button (52x52 px, icon_crouch.png)
	crouch_btn = _add_circle_btn("TouchCrouchButton", 74.0, "", "AGACHAR", Color("#94A3B8"), COL_CYAN, -94.0, -92.0, "res://assets/ui/hud_icons/icon_crouch.png")
	crouch_btn.pressed_down.connect(func() -> void:
		crouch_btn.is_toggled_on = not crouch_btn.is_toggled_on
		crouch_btn.queue_redraw()
		action_triggered.emit("crouch")
	)

	# Dedicated REVIVER button (52x52 px, icon_revive.png)
	revive_btn = _add_circle_btn("TouchReviveButton", 70.0, "", "REVIVER", COL_EMERALD, Color("#6EE7B7"), -332.0, -196.0, "res://assets/ui/hud_icons/icon_revive.png")
	revive_btn.pressed_down.connect(func() -> void:
		action_triggered.emit("revive")
	)

	# 8. HABILIDADE ÚNICA DA PERSONAGEM (58x58 px, acima do cluster de combate)
	ability_btn = _add_circle_btn("TouchAbilityButton", 78.0, "", "TURBO", COL_CYAN, Color("#FACC15"), -294.0, -392.0, "res://assets/ui/hud_icons/icon_ability.png")
	ability_btn.pressed_down.connect(func() -> void:
		action_triggered.emit("unique_ability")
	)

	# Contextual PARAQUEDAS button (visível APENAS em queda livre / nave)
	parachute_btn = _add_circle_btn("TouchParachuteButton", 88.0, "", "PARAQUEDAS", COL_AMBER, Color("#FDE68A"), -196.0, -396.0, "res://assets/ui/hud_icons/icon_jump.png")
	parachute_btn.visible = false
	parachute_btn.pressed_down.connect(func() -> void:
		action_triggered.emit("jump")
	)
	roll_btn.pressed_down.connect(func() -> void:
		action_triggered.emit("roll")
	)

	# 8. Context-sensitive PEGAR LOOT pill button (appears when near loot)
	pickup_btn = Button.new()
	pickup_btn.name = "TouchPickupButton"
	pickup_btn.text = "  PEGAR LOOT"
	if ResourceLoader.exists("res://assets/ui/hud_icons/icon_pickup.png"):
		pickup_btn.icon = load("res://assets/ui/hud_icons/icon_pickup.png") as Texture2D
		pickup_btn.expand_icon = true
	pickup_btn.visible = false
	pickup_btn.anchor_left = 1.0
	pickup_btn.anchor_right = 1.0
	pickup_btn.anchor_top = 1.0
	pickup_btn.anchor_bottom = 1.0
	pickup_btn.offset_left = -286.0
	pickup_btn.offset_top = -340.0
	pickup_btn.offset_right = -96.0
	pickup_btn.offset_bottom = -296.0
	pickup_btn.add_theme_font_size_override("font_size", 13)
	pickup_btn.add_theme_color_override("font_color", COL_LIGHT)
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.06, 0.14, 0.20, 0.90)
	psb.border_color = COL_AMBER
	psb.set_border_width_all(2)
	psb.set_corner_radius_all(20)
	psb.content_margin_left = 14
	psb.content_margin_right = 14
	psb.content_margin_top = 6
	psb.content_margin_bottom = 6
	var psb_press := psb.duplicate() as StyleBoxFlat
	psb_press.bg_color = Color(0.14, 0.30, 0.24, 0.95)
	psb_press.border_color = COL_EMERALD
	pickup_btn.add_theme_stylebox_override("normal", psb)
	pickup_btn.add_theme_stylebox_override("hover", psb)
	pickup_btn.add_theme_stylebox_override("pressed", psb_press)
	pickup_btn.pressed.connect(func() -> void:
		action_triggered.emit("pickup")
	)
	add_child(pickup_btn)
	if not resized.is_connected(_on_hud_resized):
		resized.connect(_on_hud_resized)
	call_deferred("apply_custom_layout")


func _on_hud_resized() -> void:
	if FileAccess.file_exists(HudLayoutEditorScript.LAYOUT_PATH):
		apply_custom_layout()


func apply_custom_layout(layout: Dictionary = {}) -> void:
	var data := layout if not layout.is_empty() else (HudLayoutEditorScript.load_layout() if FileAccess.file_exists(HudLayoutEditorScript.LAYOUT_PATH) else {})
	if data.is_empty():
		return
	var vs := size
	if vs.x < 10.0 or vs.y < 10.0:
		vs = get_viewport_rect().size
	if vs.x < 10.0 or vs.y < 10.0:
		return
	var map: Dictionary = {
		"VirtualThumbstick": thumbstick,
		"TouchFireButton": fire_btn,
		"TouchADSButton": ads_btn,
		"TouchJumpButton": jump_btn,
		"TouchCrouchButton": crouch_btn,
		"TouchRollButton": roll_btn,
		"TouchJetpackButton": jetpack_btn,
		"TouchAbilityButton": ability_btn,
		"TouchHealButton": heal_btn,
		"TouchReloadButton": reload_btn,
		"TouchReviveButton": revive_btn,
	}
	for k in map.keys():
		var ctrl := map[k] as Control
		if ctrl == null or not data.has(k):
			continue
		var cfg: Dictionary = data[k]
		var cx := clampf(float(cfg.get("x", 0.5)), 0.03, 0.97) * vs.x
		var cy := clampf(float(cfg.get("y", 0.5)), 0.14, 0.96) * vs.y
		var sc := clampf(float(cfg.get("scale", 1.15)), 0.70, 2.20)
		var al := clampf(float(cfg.get("alpha", 0.92)), 0.25, 1.00)
		ctrl.anchor_left = 0.0
		ctrl.anchor_right = 0.0
		ctrl.anchor_top = 0.0
		ctrl.anchor_bottom = 0.0
		var sz := ctrl.custom_minimum_size
		if sz.x < 1.0:
			sz = ctrl.size
		ctrl.offset_left = cx - sz.x * 0.5
		ctrl.offset_top = cy - sz.y * 0.5
		ctrl.offset_right = cx + sz.x * 0.5
		ctrl.offset_bottom = cy + sz.y * 0.5
		ctrl.pivot_offset = sz * 0.5
		ctrl.scale = Vector2(sc, sc)
		ctrl.modulate.a = al


func _add_circle_btn(node_name: String, diameter: float, icon_txt: String, label_txt: String, accent: Color, rim: Color, offset_l: float, offset_t: float, icon_path: String = "") -> TouchCircleButton:
	var btn := TouchCircleButton.new()
	btn.setup(node_name, diameter, icon_txt, label_txt, accent, rim, icon_path)
	btn.anchor_left = 1.0
	btn.anchor_right = 1.0
	btn.anchor_top = 1.0
	btn.anchor_bottom = 1.0
	btn.offset_left = offset_l
	btn.offset_top = offset_t
	btn.offset_right = offset_l + diameter
	btn.offset_bottom = offset_t + diameter
	add_child(btn)
	return btn


func get_move_vector() -> Vector2:
	if thumbstick != null:
		return thumbstick.get_move_vector()
	return Vector2.ZERO


func set_move_vector_for_test(vec: Vector2) -> void:
	if thumbstick != null:
		thumbstick.set_vector_external(vec)


func set_jetpack_charges(charges: int, _max_charges: int = 2) -> void:
	if jetpack_btn != null:
		jetpack_btn.badge_text = "x%d" % maxi(0, charges)
		jetpack_btn.queue_redraw()


func set_heal_cooldown(cd: float) -> void:
	if heal_btn != null:
		heal_btn.cooldown_text = "%ds" % int(ceil(cd)) if cd > 0.1 else ""
		heal_btn.queue_redraw()


func set_roll_cooldown(cd: float) -> void:
	if roll_btn != null:
		roll_btn.cooldown_text = "%ds" % int(ceil(cd)) if cd > 0.1 else ""
		roll_btn.queue_redraw()


func configure_unique_ability(short_label: String, accent: Color) -> void:
	if ability_btn == null:
		return
	ability_btn.label_text = short_label.to_upper()
	ability_btn.accent_color = accent
	ability_btn.rim_color = accent
	ability_btn.queue_redraw()


func set_unique_ability_cooldown(cd: float, active_rem: float = 0.0) -> void:
	if ability_btn == null:
		return
	if active_rem > 0.1:
		ability_btn.is_toggled_on = true
		ability_btn.badge_text = "ATIVO"
		ability_btn.cooldown_text = ""
	elif cd > 0.1:
		ability_btn.is_toggled_on = false
		ability_btn.badge_text = ""
		ability_btn.cooldown_text = "%ds" % int(ceil(cd))
	else:
		ability_btn.is_toggled_on = false
		ability_btn.badge_text = "V"
		ability_btn.cooldown_text = ""
	ability_btn.queue_redraw()


func set_ads_active(active: bool) -> void:
	is_ads_active = active
	if ads_btn != null:
		ads_btn.is_toggled_on = active
		ads_btn.queue_redraw()


func set_parachute_mode(in_drop: bool, can_open_chute: bool = false) -> void:
	if jump_btn == null:
		return
	if in_drop:
		jump_btn.label_text = "PARAQU." if can_open_chute else "PULAR"
		jump_btn.icon_text = ""
	else:
		jump_btn.label_text = "PULAR"
		jump_btn.icon_text = ""
	jump_btn.queue_redraw()


func set_loot_prompt(visible_flag: bool, item_label: String = "", accent: Color = COL_AMBER) -> void:
	if pickup_btn == null:
		return
	pickup_btn.visible = visible_flag
	if visible_flag:
		if item_label != "":
			var short_name := item_label if item_label.length() <= 16 else (item_label.substr(0, 15) + "…")
			pickup_btn.text = "PEGAR %s" % short_name.to_upper()
		else:
			pickup_btn.text = "PEGAR LOOT"
		var sb := pickup_btn.get_theme_stylebox("normal") as StyleBoxFlat
		if sb != null:
			sb.border_color = accent


## Ajusta botão contextual de PULAR / PARAQUEDAS durante o salto da Drop Ship (Android/Mobile).
func set_drop_phase(in_plane: bool, freefall: bool, parachute: bool, can_jump: bool) -> void:
	if parachute_btn == null:
		return
	if in_plane:
		parachute_btn.visible = true
		parachute_btn.label_text = "PULAR!" if can_jump else "AGUARDE"
		parachute_btn.is_toggled_on = can_jump
		parachute_btn.queue_redraw()
	elif freefall:
		parachute_btn.visible = true
		parachute_btn.label_text = "PARAQUEDAS"
		parachute_btn.is_toggled_on = true
		parachute_btn.queue_redraw()
	else:
		parachute_btn.visible = false
		parachute_btn.is_toggled_on = false


func apply_hud_preferences(opacity: float, btn_scale: float) -> void:
	modulate.a = clampf(opacity, 0.4, 1.0)
	var s := clampf(btn_scale, 0.70, 2.20)
	for btn in _circle_buttons():
		btn.pivot_offset = btn.size * 0.5
		btn.scale = Vector2(s, s)
	if thumbstick != null:
		thumbstick.pivot_offset = thumbstick.size * 0.5
		thumbstick.scale = Vector2(s, s)
