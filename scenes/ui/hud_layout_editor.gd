class_name HudLayoutEditor
extends Control
## Tela Dedicada em Tela Cheia de Editor de Layout de HUD Mobile (estilo Farlight 84 / PUBG Mobile / CODM).
## Fundo escuro tático próprio com grade 16x9 + mira guia central, ícones desenhados em PNG (zero emojis),
## arraste livre, Tamanho (70% a 220%), Opacidade (25% a 100%), Resetar, Cancelar e Salvar.

signal layout_saved(layout: Dictionary)
signal editor_closed()

const LAYOUT_PATH := "user://neo_royale_hud_layout.json"
const MIN_SCALE := 0.70
const MAX_SCALE := 2.20
const MIN_ALPHA := 0.25
const MAX_ALPHA := 1.00

## Metadados padrão dos 12 controles móveis (ícones desenhados PNG — zero emojis!).
const DEFAULT_BUTTONS: Array[Dictionary] = [
	{"id": "VirtualThumbstick", "label": "JOYSTICK", "icon_path": "", "is_stick": true, "size": 156.0, "color": "#38BDF8", "x": 0.115, "y": 0.770, "scale": 1.10, "alpha": 0.92},
	{"id": "TouchFireButton", "label": "ATIRAR", "icon_path": "res://assets/ui/hud_icons/icon_fire.png", "size": 106.0, "color": "#FB7185", "x": 0.910, "y": 0.745, "scale": 1.10, "alpha": 0.95},
	{"id": "TouchADSButton", "label": "MIRA", "icon_path": "res://assets/ui/hud_icons/icon_ads.png", "size": 72.0, "color": "#38BDF8", "x": 0.935, "y": 0.555, "scale": 1.05, "alpha": 0.92},
	{"id": "TouchJumpButton", "label": "PULAR", "icon_path": "res://assets/ui/hud_icons/icon_jump.png", "size": 74.0, "color": "#7DD3FC", "x": 0.840, "y": 0.560, "scale": 1.05, "alpha": 0.92},
	{"id": "TouchCrouchButton", "label": "AGACHAR", "icon_path": "res://assets/ui/hud_icons/icon_crouch.png", "size": 70.0, "color": "#94A3B8", "x": 0.935, "y": 0.905, "scale": 1.05, "alpha": 0.90},
	{"id": "TouchRollButton", "label": "ESQUIVA", "icon_path": "res://assets/ui/hud_icons/icon_dodge.png", "size": 70.0, "color": "#F472B6", "x": 0.835, "y": 0.905, "scale": 1.05, "alpha": 0.92},
	{"id": "TouchJetpackButton", "label": "JETPACK", "icon_path": "res://assets/ui/hud_icons/icon_jetpack.png", "size": 76.0, "color": "#38BDF8", "x": 0.745, "y": 0.585, "scale": 1.05, "alpha": 0.95},
	{"id": "TouchAbilityButton", "label": "HABILID.", "icon_path": "res://assets/ui/hud_icons/icon_ability.png", "size": 74.0, "color": "#FACC15", "x": 0.745, "y": 0.425, "scale": 1.05, "alpha": 0.95},
	{"id": "TouchHealButton", "label": "CURA", "icon_path": "res://assets/ui/hud_icons/icon_heal.png", "size": 68.0, "color": "#10B981", "x": 0.735, "y": 0.895, "scale": 1.05, "alpha": 0.92},
	{"id": "TouchReloadButton", "label": "RECAR.", "icon_path": "res://assets/ui/hud_icons/icon_reload.png", "size": 68.0, "color": "#FBBF24", "x": 0.805, "y": 0.735, "scale": 1.05, "alpha": 0.92},
	{"id": "TouchReviveButton", "label": "REVIVER", "icon_path": "res://assets/ui/hud_icons/icon_revive.png", "size": 68.0, "color": "#34D399", "x": 0.670, "y": 0.745, "scale": 1.05, "alpha": 0.90},
	{"id": "BackpackButton", "label": "MOCHILA", "icon_path": "res://assets/ui/hud_icons/icon_backpack.png", "size": 68.0, "color": "#38BDF8", "x": 0.055, "y": 0.515, "scale": 1.05, "alpha": 0.92},
]


class TacticalGridBackdrop extends Control:
	func _init() -> void:
		name = "TacticalGridBackdrop"
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 10.0 or h < 10.0:
			return
		# Fundo escuro tático dedicado (100% opaco — tela própria de edição!)
		draw_rect(Rect2(Vector2.ZERO, size), Color("#070D19"), true)
		# Vinheta sutil azul-petróleo no centro
		draw_circle(Vector2(w * 0.5, h * 0.52), maxf(w, h) * 0.42, Color(0.06, 0.16, 0.28, 0.22))

		# Grade tática 16x9
		var cols := 16
		var rows := 9
		var grid_col := Color(0.22, 0.74, 0.97, 0.085)
		var mid_col := Color(0.22, 0.74, 0.97, 0.18)
		for c in range(1, cols):
			var gx := (w / float(cols)) * float(c)
			draw_line(Vector2(gx, 0.0), Vector2(gx, h), mid_col if c == 8 else grid_col, 1.5 if c == 8 else 1.0)
		for r in range(1, rows):
			var gy := (h / float(rows)) * float(r)
			draw_line(Vector2(0.0, gy), Vector2(w, gy), mid_col if r == 5 else grid_col, 1.5 if r == 5 else 1.0)

		# Silhueta guia da área central de câmera/mira (referência ergonômica)
		var cx := w * 0.5
		var cy := h * 0.52
		draw_arc(Vector2(cx, cy), 22.0, 0.0, TAU, 36, Color(0.22, 0.74, 0.97, 0.40), 1.5, true)
		draw_line(Vector2(cx - 32.0, cy), Vector2(cx - 10.0, cy), Color(0.22, 0.74, 0.97, 0.50), 1.8)
		draw_line(Vector2(cx + 10.0, cy), Vector2(cx + 32.0, cy), Color(0.22, 0.74, 0.97, 0.50), 1.8)
		draw_line(Vector2(cx, cy - 32.0), Vector2(cx, cy - 10.0), Color(0.22, 0.74, 0.97, 0.50), 1.8)
		draw_line(Vector2(cx, cy + 10.0), Vector2(cx, cy + 32.0), Color(0.22, 0.74, 0.97, 0.50), 1.8)
		draw_circle(Vector2(cx, cy), 2.5, Color("#38BDF8"))

		# Silhueta discreta da personagem à esquerda da mira (visão 3ª pessoa)
		var px := cx - w * 0.075
		var py := cy + h * 0.07
		var sil_col := Color(0.45, 0.68, 0.88, 0.14)
		draw_circle(Vector2(px, py - 58.0), 14.0, sil_col)
		draw_rect(Rect2(px - 18.0, py - 40.0, 36.0, 56.0), sil_col, true)
		draw_rect(Rect2(px - 15.0, py + 18.0, 12.0, 52.0), sil_col, true)
		draw_rect(Rect2(px + 3.0, py + 18.0, 12.0, 52.0), sil_col, true)

		# Zonas ergonômicas de polegar (esquerda/direita)
		var zone_col := Color(0.22, 0.74, 0.97, 0.09)
		draw_arc(Vector2(w * 0.13, h * 0.76), h * 0.24, 0.0, TAU, 48, zone_col, 1.5, true)
		draw_arc(Vector2(w * 0.86, h * 0.74), h * 0.30, 0.0, TAU, 56, zone_col, 1.5, true)

		var f := ThemeDB.fallback_font
		if f != null:
			draw_string(f, Vector2(cx - 460.0, h - 16.0), "TOQUE E ARRASTE OS BOTÕES  •  AJUSTE TAMANHO (70% A 220%) E OPACIDADE NO TOPO", HORIZONTAL_ALIGNMENT_CENTER, 920.0, 12, Color(0.68, 0.82, 0.96, 0.88))


class DraggableHudToken extends Control:
	signal selected(token_id: String)
	signal moved(token_id: String, center_pos: Vector2)

	var token_id: String = ""
	var label_txt: String = ""
	var is_stick: bool = false
	var icon_tex: Texture2D = null
	var base_diameter: float = 76.0
	var accent: Color = Color("#38BDF8")
	var is_selected: bool = false
	var item_scale: float = 1.15
	var item_alpha: float = 0.92

	var _dragging: bool = false
	var _drag_touch_idx: int = -1
	var _drag_offset: Vector2 = Vector2.ZERO

	func setup(meta: Dictionary, scale_val: float, alpha_val: float) -> void:
		token_id = str(meta["id"])
		name = "Edit_" + token_id
		label_txt = str(meta["label"])
		is_stick = bool(meta.get("is_stick", false))
		var ipath := str(meta.get("icon_path", ""))
		if ipath != "" and ResourceLoader.exists(ipath):
			icon_tex = load(ipath) as Texture2D
		base_diameter = float(meta["size"])
		accent = Color(str(meta["color"]))
		item_scale = clampf(scale_val, MIN_SCALE, MAX_SCALE)
		item_alpha = clampf(alpha_val, MIN_ALPHA, MAX_ALPHA)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_MOVE
		_refresh_size()

	func _refresh_size() -> void:
		var d := base_diameter * item_scale
		custom_minimum_size = Vector2(d, d)
		size = Vector2(d, d)
		modulate.a = item_alpha
		queue_redraw()

	func set_scale_and_alpha(s: float, a: float) -> void:
		var old_center := position + size * 0.5
		item_scale = clampf(s, MIN_SCALE, MAX_SCALE)
		item_alpha = clampf(a, MIN_ALPHA, MAX_ALPHA)
		_refresh_size()
		position = old_center - size * 0.5
		_clamp_to_parent()

	func set_center_pos(c: Vector2) -> void:
		position = c - size * 0.5
		_clamp_to_parent()

	func get_center_pos() -> Vector2:
		return position + size * 0.5

	func _clamp_to_parent() -> void:
		var p := get_parent() as Control
		if p == null:
			return
		var ps := p.size
		if ps.x < 10.0 or ps.y < 10.0:
			return
		position.x = clampf(position.x, 4.0, maxf(4.0, ps.x - size.x - 4.0))
		position.y = clampf(position.y, 76.0, maxf(76.0, ps.y - size.y - 4.0))

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			var te := event as InputEventScreenTouch
			if te.pressed and not te.canceled:
				_drag_touch_idx = te.index
				_dragging = true
				_drag_offset = te.position
				selected.emit(token_id)
				accept_event()
			elif (not te.pressed or te.canceled) and te.index == _drag_touch_idx:
				_dragging = false
				_drag_touch_idx = -1
				accept_event()
		elif event is InputEventScreenDrag:
			var de := event as InputEventScreenDrag
			if _dragging and de.index == _drag_touch_idx:
				position += de.position - _drag_offset
				_clamp_to_parent()
				moved.emit(token_id, get_center_pos())
				accept_event()
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.device == InputEvent.DEVICE_ID_EMULATION:
				return
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_dragging = true
					_drag_offset = mb.position
					selected.emit(token_id)
					accept_event()
				elif _dragging:
					_dragging = false
					accept_event()
		elif event is InputEventMouseMotion and _dragging and event.device != InputEvent.DEVICE_ID_EMULATION:
			var mm := event as InputEventMouseMotion
			position += mm.position - _drag_offset
			_clamp_to_parent()
			moved.emit(token_id, get_center_pos())
			accept_event()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 3.0

		if is_selected:
			# Halo luminoso ciano + moldura com 4 alças nos cantos
			draw_arc(c, r + 5.0, 0.0, TAU, 56, Color("#38BDF8"), 2.5, true)
			var br := Rect2(Vector2(2.0, 2.0), size - Vector2(4.0, 4.0))
			draw_rect(br, Color(0.22, 0.74, 0.97, 0.45), false, 1.5)
			var hs := 8.0
			for corner: Vector2 in [br.position, Vector2(br.end.x - hs, br.position.y), Vector2(br.position.x, br.end.y - hs), br.end - Vector2(hs, hs)]:
				draw_rect(Rect2(corner, Vector2(hs, hs)), Color("#A3E635"), true)

		# Base circular estilizada
		draw_circle(c, r, Color(0.06, 0.11, 0.19, 0.84))
		draw_arc(c, r, 0.0, TAU, 48, Color("#F8FAFC") if is_selected else accent, 3.0 if is_selected else 2.2, true)

		if is_stick:
			# Desenho vetorial do Joystick virtual
			draw_arc(c, r * 0.62, 0.0, TAU, 40, Color(0.56, 0.85, 0.98, 0.30), 1.5, true)
			draw_circle(c, r * 0.38, Color(0.16, 0.42, 0.64, 0.85))
			draw_arc(c, r * 0.38, 0.0, TAU, 32, Color("#E0F2FE"), 2.0, true)
			var arr_d := r * 0.78
			for dir: Vector2 in [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]:
				var tip := c + dir * arr_d
				var perp := Vector2(-dir.y, dir.x) * (r * 0.09)
				draw_line(tip - dir * (r * 0.09) - perp, tip, Color(0.88, 0.96, 1.0, 0.7), 2.0)
				draw_line(tip - dir * (r * 0.09) + perp, tip, Color(0.88, 0.96, 1.0, 0.7), 2.0)
		elif icon_tex != null:
			# Ícone PNG desenhado centralizado!
			var icon_sz := r * 1.08
			var icon_rect := Rect2(c - Vector2(icon_sz * 0.5, icon_sz * 0.58), Vector2(icon_sz, icon_sz))
			draw_texture_rect(icon_tex, icon_rect, false, Color.WHITE)

		var font := ThemeDB.fallback_font
		if font != null:
			var lsz := clampi(int(round(r * 0.25)), 9, 14)
			var tw := font.get_string_size(label_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, lsz).x
			draw_string(font, Vector2(c.x - tw * 0.5, c.y + r * 0.76), label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, lsz, Color("#E2E8F0"))


var _canvas_host: Control
var _tokens: Dictionary = {}
var _working_layout: Dictionary = {}
var _selected_id: String = "TouchFireButton"

var _sel_label: Label
var _scale_slider: HSlider
var _scale_val: Label
var _alpha_slider: HSlider
var _alpha_val: Label
var _syncing: bool = false


func _ready() -> void:
	name = "HudLayoutEditor"
	top_level = true
	z_index = 200
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	_working_layout = load_layout()
	_build_ui()
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_on_vp_resized):
		get_viewport().size_changed.connect(_on_vp_resized)
	call_deferred("_on_vp_resized")
	if not resized.is_connected(_position_all_tokens):
		resized.connect(_position_all_tokens)


func _on_vp_resized() -> void:
	var vp := get_viewport_rect().size
	if vp.x > 10.0 and vp.y > 10.0:
		position = Vector2.ZERO
		size = vp
	_position_all_tokens()


static func get_default_layout() -> Dictionary:
	var out := {}
	for m in DEFAULT_BUTTONS:
		out[str(m["id"])] = {
			"x": float(m["x"]),
			"y": float(m["y"]),
			"scale": float(m["scale"]),
			"alpha": float(m["alpha"]),
		}
	return out


static func load_layout() -> Dictionary:
	var def := get_default_layout()
	if not FileAccess.file_exists(LAYOUT_PATH):
		return def
	var txt := FileAccess.get_file_as_string(LAYOUT_PATH)
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return def
	var d := parsed as Dictionary
	for k in def.keys():
		if d.has(k) and typeof(d[k]) == TYPE_DICTIONARY:
			var item := d[k] as Dictionary
			def[k] = {
				"x": clampf(float(item.get("x", def[k]["x"])), 0.03, 0.97),
				"y": clampf(float(item.get("y", def[k]["y"])), 0.14, 0.96),
				"scale": clampf(float(item.get("scale", def[k]["scale"])), MIN_SCALE, MAX_SCALE),
				"alpha": clampf(float(item.get("alpha", def[k]["alpha"])), MIN_ALPHA, MAX_ALPHA),
			}
	return def


static func save_layout(layout: Dictionary) -> void:
	var f := FileAccess.open(LAYOUT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(layout, "	"))
		f.close()


func _build_ui() -> void:
	# 1. Fundo próprio dedicado em tela cheia com grade tática
	var backdrop := TacticalGridBackdrop.new()
	add_child(backdrop)

	# 2. Área onde os botões arrastáveis vivem
	_canvas_host = Control.new()
	_canvas_host.name = "HudCanvasHost"
	_canvas_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas_host.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_canvas_host)

	for m in DEFAULT_BUTTONS:
		var bid := str(m["id"])
		var cfg: Dictionary = _working_layout.get(bid, m)
		var tok := DraggableHudToken.new()
		tok.setup(m, float(cfg.get("scale", 1.15)), float(cfg.get("alpha", 0.92)))
		tok.selected.connect(_on_token_selected)
		tok.moved.connect(_on_token_moved)
		_canvas_host.add_child(tok)
		_tokens[bid] = tok

	# 3. Barra compacta de controles no topo (Estilo Farlight 84 / PUBG Mobile)
	var top_panel := PanelContainer.new()
	top_panel.name = "HudEditorTopBar"
	top_panel.anchor_left = 0.02
	top_panel.anchor_right = 0.98
	top_panel.anchor_top = 0.015
	top_panel.anchor_bottom = 0.015
	top_panel.offset_bottom = 64.0
	top_panel.add_theme_stylebox_override("panel", NeoUITheme.make_box(Color(0.05, 0.09, 0.17, 0.96), Color("#38BDF8"), 2, 12, 16, 8))
	add_child(top_panel)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	top_panel.add_child(h)

	# Título + botão selecionado
	var title_box := VBoxContainer.new()
	title_box.custom_minimum_size = Vector2(185, 0)
	title_box.add_theme_constant_override("separation", 1)
	h.add_child(title_box)

	var t_lbl := Label.new()
	t_lbl.text = "EDITOR DE HUD"
	t_lbl.add_theme_font_size_override("font_size", 11)
	t_lbl.add_theme_color_override("font_color", Color("#38BDF8"))
	title_box.add_child(t_lbl)

	_sel_label = Label.new()
	_sel_label.name = "SelectedTokenLabel"
	_sel_label.text = "Selecionado: ATIRAR"
	_sel_label.add_theme_font_size_override("font_size", 13)
	_sel_label.add_theme_color_override("font_color", Color("#F8FAFC"))
	title_box.add_child(_sel_label)

	# Slider TAMANHO (70% - 220%)
	var sc_box := HBoxContainer.new()
	sc_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc_box.add_theme_constant_override("separation", 8)
	h.add_child(sc_box)
	var sc_t := Label.new()
	sc_t.text = "TAMANHO"
	sc_t.add_theme_font_size_override("font_size", 11)
	sc_t.add_theme_color_override("font_color", Color("#CBD5E1"))
	sc_box.add_child(sc_t)
	_scale_slider = HSlider.new()
	_scale_slider.name = "TokenScaleSlider"
	_scale_slider.min_value = 70.0
	_scale_slider.max_value = 220.0
	_scale_slider.step = 5.0
	_scale_slider.value = 115.0
	_scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scale_slider.value_changed.connect(_on_sliders_changed)
	sc_box.add_child(_scale_slider)
	_scale_val = Label.new()
	_scale_val.text = "115%"
	_scale_val.custom_minimum_size = Vector2(46, 0)
	_scale_val.add_theme_font_size_override("font_size", 12)
	_scale_val.add_theme_color_override("font_color", Color("#A3E635"))
	sc_box.add_child(_scale_val)

	# Slider OPACIDADE (25% - 100%)
	var al_box := HBoxContainer.new()
	al_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	al_box.add_theme_constant_override("separation", 8)
	h.add_child(al_box)
	var al_t := Label.new()
	al_t.text = "OPACIDADE"
	al_t.add_theme_font_size_override("font_size", 11)
	al_t.add_theme_color_override("font_color", Color("#CBD5E1"))
	al_box.add_child(al_t)
	_alpha_slider = HSlider.new()
	_alpha_slider.name = "TokenAlphaSlider"
	_alpha_slider.min_value = 25.0
	_alpha_slider.max_value = 100.0
	_alpha_slider.step = 5.0
	_alpha_slider.value = 95.0
	_alpha_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_alpha_slider.value_changed.connect(_on_sliders_changed)
	al_box.add_child(_alpha_slider)
	_alpha_val = Label.new()
	_alpha_val.text = "95%"
	_alpha_val.custom_minimum_size = Vector2(42, 0)
	_alpha_val.add_theme_font_size_override("font_size", 12)
	_alpha_val.add_theme_color_override("font_color", Color("#38BDF8"))
	al_box.add_child(_alpha_val)

	# Botões RESETAR / CANCELAR / SALVAR
	var reset_btn := Button.new()
	reset_btn.name = "ResetHudButton"
	reset_btn.text = "RESETAR"
	reset_btn.custom_minimum_size = Vector2(88, 36)
	reset_btn.add_theme_font_size_override("font_size", 11)
	reset_btn.add_theme_stylebox_override("normal", NeoUITheme.make_box(Color(0.16, 0.14, 0.08, 0.94), Color("#FBBF24"), 1, 8, 10, 6))
	reset_btn.add_theme_color_override("font_color", Color("#FDE68A"))
	reset_btn.pressed.connect(_on_reset_pressed)
	h.add_child(reset_btn)

	var cancel_btn := Button.new()
	cancel_btn.name = "CancelHudButton"
	cancel_btn.text = "CANCELAR"
	cancel_btn.custom_minimum_size = Vector2(92, 36)
	cancel_btn.add_theme_font_size_override("font_size", 11)
	cancel_btn.add_theme_stylebox_override("normal", NeoUITheme.make_box(Color(0.18, 0.08, 0.10, 0.94), Color("#FB7185"), 1, 8, 10, 6))
	cancel_btn.add_theme_color_override("font_color", Color("#FECDD3"))
	cancel_btn.pressed.connect(_on_cancel_pressed)
	h.add_child(cancel_btn)

	var save_btn := Button.new()
	save_btn.name = "SaveHudButton"
	save_btn.text = "SALVAR"
	save_btn.custom_minimum_size = Vector2(98, 36)
	save_btn.add_theme_font_size_override("font_size", 12)
	save_btn.add_theme_stylebox_override("normal", NeoUITheme.make_box(Color("#A3E635"), Color("#D9F99D"), 2, 8, 12, 6))
	save_btn.add_theme_color_override("font_color", Color("#09131F"))
	save_btn.pressed.connect(_on_save_pressed)
	h.add_child(save_btn)

	_on_token_selected("TouchFireButton")


func _position_all_tokens() -> void:
	if _canvas_host == null:
		return
	var vs := _canvas_host.size
	if vs.x < 10.0 or vs.y < 10.0:
		vs = get_viewport_rect().size
	if vs.x < 10.0 or vs.y < 10.0:
		return
	for bid in _tokens.keys():
		var tok: DraggableHudToken = _tokens[bid]
		var cfg: Dictionary = _working_layout.get(bid, {})
		var cx := clampf(float(cfg.get("x", 0.5)), 0.03, 0.97) * vs.x
		var cy := clampf(float(cfg.get("y", 0.5)), 0.14, 0.96) * vs.y
		tok.set_scale_and_alpha(float(cfg.get("scale", 1.15)), float(cfg.get("alpha", 0.92)))
		tok.set_center_pos(Vector2(cx, cy))


func _on_token_selected(token_id: String) -> void:
	_selected_id = token_id
	for k in _tokens.keys():
		var tok: DraggableHudToken = _tokens[k]
		tok.is_selected = (k == token_id)
		tok.queue_redraw()
	var sel: DraggableHudToken = _tokens.get(token_id, null)
	if sel != null:
		_sel_label.text = "Selecionado: %s" % sel.label_txt
		_syncing = true
		_scale_slider.value = round(sel.item_scale * 100.0)
		_scale_val.text = "%d%%" % int(round(_scale_slider.value))
		_alpha_slider.value = round(sel.item_alpha * 100.0)
		_alpha_val.text = "%d%%" % int(round(_alpha_slider.value))
		_syncing = false


func _on_token_moved(token_id: String, center_pos: Vector2) -> void:
	var vs := _canvas_host.size
	if vs.x < 10.0 or vs.y < 10.0:
		return
	if not _working_layout.has(token_id):
		_working_layout[token_id] = {"x": 0.5, "y": 0.5, "scale": 1.15, "alpha": 0.92}
	_working_layout[token_id]["x"] = clampf(center_pos.x / vs.x, 0.03, 0.97)
	_working_layout[token_id]["y"] = clampf(center_pos.y / vs.y, 0.14, 0.96)


func _on_sliders_changed(_v: float) -> void:
	if _syncing:
		return
	var s := clampf(_scale_slider.value / 100.0, MIN_SCALE, MAX_SCALE)
	var a := clampf(_alpha_slider.value / 100.0, MIN_ALPHA, MAX_ALPHA)
	_scale_val.text = "%d%%" % int(round(_scale_slider.value))
	_alpha_val.text = "%d%%" % int(round(_alpha_slider.value))
	var sel: DraggableHudToken = _tokens.get(_selected_id, null)
	if sel != null:
		sel.set_scale_and_alpha(s, a)
		if _working_layout.has(_selected_id):
			_working_layout[_selected_id]["scale"] = s
			_working_layout[_selected_id]["alpha"] = a


func _on_reset_pressed() -> void:
	if SoundManager:
		SoundManager.play_sfx("ui_click")
	_working_layout = get_default_layout()
	_position_all_tokens()
	_on_token_selected(_selected_id)


func _on_cancel_pressed() -> void:
	if SoundManager:
		SoundManager.play_sfx("ui_click")
	editor_closed.emit()
	queue_free()


func _on_save_pressed() -> void:
	if SoundManager:
		SoundManager.play_sfx("ui_confirm")
	save_layout(_working_layout)
	layout_saved.emit(_working_layout.duplicate(true))
	editor_closed.emit()
	queue_free()
