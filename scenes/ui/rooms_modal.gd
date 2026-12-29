extends Control
## Tela de Salas Personalizadas & Multiplayer em Tempo Real (v8) — Sci-Fi Glassmorphism (NeoUITheme).
## Visão 1: Navegador de Salas (Entrar por Código, Criar Nova Sala, Salas Abertas, Status Online).
## Visão 2: Sala de Espera ao Vivo (Código Gigante + Copiar, Lista de Jogadores + Badges, Chat Rápido, Iniciar/Pronto).

signal closed

const HERO_DISPLAY_NAMES := {
	"char_ayla": "Ayla (Comum)",
	"char_kira": "Kira Neon (Raro)",
	"char_sora": "Sora Solar (Épico)",
	"char_nyx": "Nyx Eclipse (Lendário)",
}

var _status_btn: Button
var _toast_label: Label
var _browser_view: HBoxContainer
var _waiting_view: VBoxContainer

# Browser View Controls
var _code_input: LineEdit
var _room_name_input: LineEdit
var _selected_map: String = "ilha_verde"
var _selected_mode: String = "Squad"
var _selected_max: int = 8
var _map_btns: Dictionary = {}
var _mode_btns: Dictionary = {}
var _max_btns: Dictionary = {}
var _fill_bots_cb: CheckButton
var _public_cb: CheckButton
var _host_spectator_cb: CheckButton
var _toggle_spec_btn: Button
var _rooms_list_box: VBoxContainer

# Waiting Room Controls
var _wait_title_lbl: Label
var _wait_meta_lbl: Label
var _big_code_lbl: Label
var _players_header_lbl: Label
var _players_list_box: VBoxContainer
var _chat_scroll: ScrollContainer
var _chat_box: VBoxContainer
var _chat_input: LineEdit
var _primary_action_btn: Button

var _current_room: Dictionary = {}
var _is_preview_mode: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	_connect_online_signals()

	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null and DisplayServer.get_name() != "headless":
		oc.call("fetch_rooms_http")
		if not bool(oc.get("ws_connected")):
			oc.call("connect_ws")
		else:
			_on_ws_status_changed(true, "SERVIDOR ONLINE")
			oc.call("request_rooms_list")
		var existing_room: Variant = oc.get("current_room")
		if typeof(existing_room) == TYPE_DICTIONARY and not (existing_room as Dictionary).is_empty():
			_apply_room_state(existing_room as Dictionary)
		else:
			var cached: Variant = oc.get("cached_rooms")
			if typeof(cached) == TYPE_ARRAY:
				_rebuild_rooms_list(cached as Array)


func _exit_tree() -> void:
	_disconnect_online_signals()


func _build_ui() -> void:
	var shell := NeoUITheme.create_glass_shell(
		self,
		"SALAS PERSONALIZADAS • MULTIPLAYER",
		"Crie uma sala, passe o código pros seus primos e caiam juntos na Ilha Verde!",
		_on_close_pressed,
		NeoUITheme.CYAN_BRIGHT,
		Vector2(1120.0, 650.0)
	)
	var body: VBoxContainer = shell["body"]

	# Barra superior: Status Online + Toast de feedback
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	body.add_child(top_bar)

	_status_btn = Button.new()
	_status_btn.name = "ServerStatusButton"
	_status_btn.text = "🟡 CONECTANDO AO SERVIDOR..."
	_status_btn.custom_minimum_size = Vector2(290, 34)
	_status_btn.add_theme_font_size_override("font_size", 12)
	_status_btn.add_theme_stylebox_override("normal", NeoUITheme.make_box(Color(0.14, 0.12, 0.05, 0.92), NeoUITheme.AMBER, 1, 8, 12, 6))
	_status_btn.add_theme_color_override("font_color", NeoUITheme.GOLD)
	_status_btn.pressed.connect(_on_status_btn_pressed)
	top_bar.add_child(_status_btn)

	_toast_label = Label.new()
	_toast_label.name = "RoomsToastLabel"
	_toast_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 13)
	_toast_label.add_theme_color_override("font_color", NeoUITheme.TEAL_ACCENT)
	_toast_label.text = ""
	top_bar.add_child(_toast_label)

	# ─── VISÃO 1: NAVEGADOR DE SALAS ───
	_browser_view = HBoxContainer.new()
	_browser_view.name = "RoomsBrowserView"
	_browser_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_browser_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_browser_view.add_theme_constant_override("separation", 16)
	body.add_child(_browser_view)

	# Coluna Esquerda (Entrar por Código + Criar Nova Sala)
	var left_col := VBoxContainer.new()
	left_col.custom_minimum_size = Vector2(460, 0)
	left_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.add_theme_constant_override("separation", 12)
	_browser_view.add_child(left_col)

	# Painel 1: ENTRAR POR CÓDIGO
	var join_card := PanelContainer.new()
	join_card.add_theme_stylebox_override("panel", NeoUITheme.make_box(NeoUITheme.PANEL_INNER, NeoUITheme.CYAN_BRIGHT, 2, 14, 16, 14))
	left_col.add_child(join_card)

	var jv := VBoxContainer.new()
	jv.add_theme_constant_override("separation", 8)
	join_card.add_child(jv)

	var j_title := Label.new()
	j_title.text = "ENTRAR POR CÓDIGO"
	j_title.add_theme_font_size_override("font_size", 15)
	j_title.add_theme_color_override("font_color", NeoUITheme.CYAN_BRIGHT)
	jv.add_child(j_title)

	var j_row := HBoxContainer.new()
	j_row.add_theme_constant_override("separation", 10)
	jv.add_child(j_row)

	_code_input = LineEdit.new()
	_code_input.name = "RoomCodeInput"
	_code_input.placeholder_text = "Ex: NR4821"
	_code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_input.custom_minimum_size = Vector2(0, 46)
	_code_input.add_theme_font_size_override("font_size", 20)
	_code_input.add_theme_color_override("font_color", NeoUITheme.GOLD)
	_code_input.add_theme_stylebox_override("normal", NeoUITheme.make_box(Color(0.03, 0.06, 0.12, 0.95), NeoUITheme.BORDER_SUBTLE, 1, 10, 14, 8))
	_code_input.text_submitted.connect(func(_t: String) -> void: _on_join_code_pressed())
	j_row.add_child(_code_input)

	var join_btn := Button.new()
	join_btn.name = "JoinCodeButton"
	join_btn.text = "JOGAR"
	join_btn.custom_minimum_size = Vector2(96, 46)
	join_btn.add_theme_font_size_override("font_size", 14)
	NeoUITheme.style_cyan_btn(join_btn)
	join_btn.pressed.connect(func() -> void: _on_join_code_pressed("player"))
	j_row.add_child(join_btn)

	var spec_join_btn := Button.new()
	spec_join_btn.name = "JoinSpectatorCodeButton"
	spec_join_btn.text = "ESPECTADOR"
	spec_join_btn.custom_minimum_size = Vector2(124, 46)
	spec_join_btn.add_theme_font_size_override("font_size", 13)
	NeoUITheme.style_ghost_btn(spec_join_btn)
	spec_join_btn.pressed.connect(func() -> void: _on_join_code_pressed("spectator"))
	j_row.add_child(spec_join_btn)

	# Painel 2: CRIAR NOVA SALA
	var create_card := PanelContainer.new()
	create_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	create_card.add_theme_stylebox_override("panel", NeoUITheme.make_box(NeoUITheme.PANEL_INNER, NeoUITheme.GOLD.darkened(0.15), 2, 14, 16, 14))
	left_col.add_child(create_card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 10)
	create_card.add_child(cv)

	var c_title := Label.new()
	c_title.text = "✦  CRIAR NOVA SALA"
	c_title.add_theme_font_size_override("font_size", 15)
	c_title.add_theme_color_override("font_color", NeoUITheme.GOLD)
	cv.add_child(c_title)

	_room_name_input = LineEdit.new()
	_room_name_input.name = "RoomNameInput"
	var default_nick := GameState.player_name if GameState != null else "Jogador"
	_room_name_input.text = "Sala de %s" % default_nick
	_room_name_input.placeholder_text = "Nome da sala"
	_room_name_input.custom_minimum_size = Vector2(0, 40)
	_room_name_input.add_theme_font_size_override("font_size", 14)
	_room_name_input.add_theme_color_override("font_color", NeoUITheme.TEXT_PRIMARY)
	_room_name_input.add_theme_stylebox_override("normal", NeoUITheme.make_box(Color(0.03, 0.06, 0.12, 0.95), NeoUITheme.BORDER_SUBTLE, 1, 8, 12, 6))
	cv.add_child(_room_name_input)

	# Mapa (Ilha Verde BR / Arena X1 1v1)
	var map_row := HBoxContainer.new()
	map_row.add_theme_constant_override("separation", 8)
	cv.add_child(map_row)
	var map_lbl := Label.new()
	map_lbl.text = "MAPA:"
	map_lbl.custom_minimum_size = Vector2(72, 0)
	map_lbl.add_theme_font_size_override("font_size", 12)
	map_lbl.add_theme_color_override("font_color", NeoUITheme.TEXT_MUTED)
	map_row.add_child(map_lbl)
	for map_def in [
		{"id": "ilha_verde", "label": "ILHA VERDE (BR)"},
		{"id": "arena_x1", "label": "ARENA X1 (1v1)"},
	]:
		var map_b := Button.new()
		map_b.name = "MapBtn_" + str(map_def["id"])
		map_b.text = str(map_def["label"])
		map_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		map_b.custom_minimum_size = Vector2(0, 36)
		var mid_val: String = str(map_def["id"])
		map_b.pressed.connect(func() -> void:
			_selected_map = mid_val
			if mid_val == "arena_x1":
				_selected_mode = "Solo"
				_selected_max = 2
				if _fill_bots_cb != null:
					_fill_bots_cb.button_pressed = false
			_refresh_create_selectors()
		)
		map_row.add_child(map_b)
		_map_btns[mid_val] = map_b

	# Modo (Solo / Duo / Squad)
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	cv.add_child(mode_row)
	var m_lbl := Label.new()
	m_lbl.text = "MODO:"
	m_lbl.custom_minimum_size = Vector2(72, 0)
	m_lbl.add_theme_font_size_override("font_size", 12)
	m_lbl.add_theme_color_override("font_color", NeoUITheme.TEXT_MUTED)
	mode_row.add_child(m_lbl)
	for m_id in ["Solo", "Duo", "Squad"]:
		var mb := Button.new()
		mb.text = m_id.to_upper()
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.custom_minimum_size = Vector2(0, 34)
		var mode_val: String = m_id
		mb.pressed.connect(func() -> void:
			_selected_mode = mode_val
			_refresh_create_selectors()
		)
		mode_row.add_child(mb)
		_mode_btns[m_id] = mb

	# Máx jogadores (4 / 8 / 16)
	var max_row := HBoxContainer.new()
	max_row.add_theme_constant_override("separation", 8)
	cv.add_child(max_row)
	var p_lbl := Label.new()
	p_lbl.text = "VAGAS:"
	p_lbl.custom_minimum_size = Vector2(72, 0)
	p_lbl.add_theme_font_size_override("font_size", 12)
	p_lbl.add_theme_color_override("font_color", NeoUITheme.TEXT_MUTED)
	max_row.add_child(p_lbl)
	for cap in [2, 4, 8, 16]:
		var cb := Button.new()
		cb.text = "%d JOG." % cap
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.custom_minimum_size = Vector2(0, 34)
		var cap_val: int = cap
		cb.pressed.connect(func() -> void:
			_selected_max = cap_val
			_refresh_create_selectors()
		)
		max_row.add_child(cb)
		_max_btns[cap] = cb

	# Toggles: Bots + Pública
	var toggles_row := HBoxContainer.new()
	toggles_row.add_theme_constant_override("separation", 12)
	cv.add_child(toggles_row)

	_fill_bots_cb = CheckButton.new()
	_fill_bots_cb.text = "Preencher com Bots"
	_fill_bots_cb.button_pressed = true
	_fill_bots_cb.add_theme_font_size_override("font_size", 12)
	_fill_bots_cb.add_theme_color_override("font_color", NeoUITheme.TEXT_SECONDARY)
	toggles_row.add_child(_fill_bots_cb)

	_public_cb = CheckButton.new()
	_public_cb.text = "Sala Pública"
	_public_cb.button_pressed = true
	_public_cb.add_theme_font_size_override("font_size", 12)
	_public_cb.add_theme_color_override("font_color", NeoUITheme.TEXT_SECONDARY)
	toggles_row.add_child(_public_cb)

	_host_spectator_cb = CheckButton.new()
	_host_spectator_cb.name = "HostSpectatorCheck"
	_host_spectator_cb.text = "Entrar como Espectador (Câmera Flutuante)"
	_host_spectator_cb.button_pressed = false
	_host_spectator_cb.add_theme_font_size_override("font_size", 12)
	_host_spectator_cb.add_theme_color_override("font_color", Color("#7DD3FC"))
	cv.add_child(_host_spectator_cb)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cv.add_child(spacer)

	var create_btn := Button.new()
	create_btn.name = "CreateRoomButton"
	create_btn.text = "✦  CRIAR SALA AGORA"
	create_btn.custom_minimum_size = Vector2(0, 48)
	create_btn.add_theme_font_size_override("font_size", 15)
	NeoUITheme.style_gold_btn(create_btn)
	create_btn.pressed.connect(_on_create_room_pressed)
	cv.add_child(create_btn)

	# Coluna Direita: SALAS ABERTAS
	var right_card := PanelContainer.new()
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_card.add_theme_stylebox_override("panel", NeoUITheme.make_box(NeoUITheme.PANEL_INNER, NeoUITheme.BORDER_SUBTLE, 1, 14, 16, 14))
	_browser_view.add_child(right_card)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	right_card.add_child(rv)

	var rh := HBoxContainer.new()
	rh.add_theme_constant_override("separation", 8)
	rv.add_child(rh)

	var r_title := Label.new()
	r_title.text = "SALAS ABERTAS"
	r_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r_title.add_theme_font_size_override("font_size", 15)
	r_title.add_theme_color_override("font_color", NeoUITheme.TEXT_PRIMARY)
	rh.add_child(r_title)

	var refresh_btn := Button.new()
	refresh_btn.name = "RefreshRoomsButton"
	refresh_btn.text = "↻  ATUALIZAR"
	refresh_btn.custom_minimum_size = Vector2(126, 34)
	refresh_btn.add_theme_font_size_override("font_size", 12)
	NeoUITheme.style_ghost_btn(refresh_btn)
	refresh_btn.pressed.connect(func() -> void:
		if SoundManager:
			SoundManager.play_sfx("ui_click")
		var oc := get_node_or_null("/root/OnlineClient")
		if oc != null:
			oc.call("request_rooms_list")
	)
	rh.add_child(refresh_btn)

	var r_scroll := ScrollContainer.new()
	r_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rv.add_child(r_scroll)

	_rooms_list_box = VBoxContainer.new()
	_rooms_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rooms_list_box.add_theme_constant_override("separation", 8)
	r_scroll.add_child(_rooms_list_box)

	# ─── VISÃO 2: SALA DE ESPERA AO VIVO ───
	_waiting_view = VBoxContainer.new()
	_waiting_view.name = "WaitingRoomView"
	_waiting_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_waiting_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_waiting_view.add_theme_constant_override("separation", 12)
	_waiting_view.visible = false
	body.add_child(_waiting_view)

	# Banner do Código Gigante
	var code_banner := PanelContainer.new()
	code_banner.add_theme_stylebox_override("panel", NeoUITheme.make_box(Color(0.05, 0.12, 0.22, 0.98), NeoUITheme.GOLD, 2, 14, 18, 12))
	_waiting_view.add_child(code_banner)

	var cb_row := HBoxContainer.new()
	cb_row.add_theme_constant_override("separation", 16)
	code_banner.add_child(cb_row)

	var cb_info := VBoxContainer.new()
	cb_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cb_info.add_theme_constant_override("separation", 3)
	cb_row.add_child(cb_info)

	_wait_title_lbl = Label.new()
	_wait_title_lbl.text = "SALA DOS PRIMOS"
	_wait_title_lbl.add_theme_font_size_override("font_size", 20)
	_wait_title_lbl.add_theme_color_override("font_color", NeoUITheme.TEXT_PRIMARY)
	cb_info.add_child(_wait_title_lbl)

	_wait_meta_lbl = Label.new()
	_wait_meta_lbl.text = "SQUAD • ILHA VERDE • BOTS ATIVOS"
	_wait_meta_lbl.add_theme_font_size_override("font_size", 12)
	_wait_meta_lbl.add_theme_color_override("font_color", NeoUITheme.TEAL_ACCENT)
	cb_info.add_child(_wait_meta_lbl)

	var code_pill := PanelContainer.new()
	code_pill.add_theme_stylebox_override("panel", NeoUITheme.make_box(Color(0.03, 0.06, 0.12, 0.96), NeoUITheme.CYAN_BRIGHT, 2, 10, 18, 6))
	cb_row.add_child(code_pill)

	var cp_v := VBoxContainer.new()
	cp_v.add_theme_constant_override("separation", 0)
	code_pill.add_child(cp_v)

	var cp_sub := Label.new()
	cp_sub.text = "CÓDIGO DA SALA"
	cp_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cp_sub.add_theme_font_size_override("font_size", 10)
	cp_sub.add_theme_color_override("font_color", NeoUITheme.TEXT_MUTED)
	cp_v.add_child(cp_sub)

	_big_code_lbl = Label.new()
	_big_code_lbl.name = "BigRoomCodeLabel"
	_big_code_lbl.text = "NR4821"
	_big_code_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_big_code_lbl.add_theme_font_size_override("font_size", 32)
	_big_code_lbl.add_theme_color_override("font_color", NeoUITheme.GOLD)
	cp_v.add_child(_big_code_lbl)

	var copy_btn := Button.new()
	copy_btn.name = "CopyCodeButton"
	copy_btn.text = "📋 COPIAR
CÓDIGO"
	copy_btn.custom_minimum_size = Vector2(120, 56)
	copy_btn.add_theme_font_size_override("font_size", 12)
	NeoUITheme.style_cyan_btn(copy_btn)
	copy_btn.pressed.connect(_on_copy_code_pressed)
	cb_row.add_child(copy_btn)

	# Área Central: Jogadores (esquerda) + Chat (direita)
	var mid_row := HBoxContainer.new()
	mid_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_row.add_theme_constant_override("separation", 14)
	_waiting_view.add_child(mid_row)

	# Lista de jogadores
	var pl_card := PanelContainer.new()
	pl_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pl_card.size_flags_stretch_ratio = 1.25
	pl_card.add_theme_stylebox_override("panel", NeoUITheme.make_box(NeoUITheme.PANEL_INNER, NeoUITheme.BORDER_SUBTLE, 1, 14, 14, 12))
	mid_row.add_child(pl_card)

	var pl_v := VBoxContainer.new()
	pl_v.add_theme_constant_override("separation", 8)
	pl_card.add_child(pl_v)

	_players_header_lbl = Label.new()
	_players_header_lbl.text = "JOGADORES NA SALA (1 / 8)"
	_players_header_lbl.add_theme_font_size_override("font_size", 14)
	_players_header_lbl.add_theme_color_override("font_color", NeoUITheme.CYAN_BRIGHT)
	pl_v.add_child(_players_header_lbl)

	var pl_scroll := ScrollContainer.new()
	pl_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pl_v.add_child(pl_scroll)

	_players_list_box = VBoxContainer.new()
	_players_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_players_list_box.add_theme_constant_override("separation", 6)
	pl_scroll.add_child(_players_list_box)

	# Chat Rápido
	var ch_card := PanelContainer.new()
	ch_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch_card.size_flags_stretch_ratio = 1.0
	ch_card.add_theme_stylebox_override("panel", NeoUITheme.make_box(NeoUITheme.PANEL_INNER, NeoUITheme.BORDER_SUBTLE, 1, 14, 14, 12))
	mid_row.add_child(ch_card)

	var ch_v := VBoxContainer.new()
	ch_v.add_theme_constant_override("separation", 8)
	ch_card.add_child(ch_v)

	var ch_title := Label.new()
	ch_title.text = "CHAT DA SALA"
	ch_title.add_theme_font_size_override("font_size", 14)
	ch_title.add_theme_color_override("font_color", NeoUITheme.TEAL_ACCENT)
	ch_v.add_child(ch_title)

	_chat_scroll = ScrollContainer.new()
	_chat_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ch_v.add_child(_chat_scroll)

	_chat_box = VBoxContainer.new()
	_chat_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_box.add_theme_constant_override("separation", 4)
	_chat_scroll.add_child(_chat_box)

	# Botões rápidos de chat
	var quick_row := HBoxContainer.new()
	quick_row.add_theme_constant_override("separation", 6)
	ch_v.add_child(quick_row)
	for qtxt in ["Bora!", "Tô pronto!", "Espera 1 min"]:
		var qb := Button.new()
		qb.text = qtxt
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qb.custom_minimum_size = Vector2(0, 28)
		qb.add_theme_font_size_override("font_size", 11)
		NeoUITheme.style_ghost_btn(qb)
		var msg_val: String = qtxt
		qb.pressed.connect(func() -> void: _send_chat_message(msg_val))
		quick_row.add_child(qb)

	var ch_in_row := HBoxContainer.new()
	ch_in_row.add_theme_constant_override("separation", 8)
	ch_v.add_child(ch_in_row)

	_chat_input = LineEdit.new()
	_chat_input.placeholder_text = "Enviar mensagem..."
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_input.custom_minimum_size = Vector2(0, 36)
	_chat_input.add_theme_font_size_override("font_size", 13)
	_chat_input.add_theme_color_override("font_color", NeoUITheme.TEXT_PRIMARY)
	_chat_input.add_theme_stylebox_override("normal", NeoUITheme.make_box(Color(0.03, 0.06, 0.12, 0.95), NeoUITheme.BORDER_SUBTLE, 1, 8, 10, 4))
	_chat_input.text_submitted.connect(func(t: String) -> void:
		_send_chat_message(t)
		_chat_input.text = ""
	)
	ch_in_row.add_child(_chat_input)

	var send_btn := Button.new()
	send_btn.text = "ENVIAR"
	send_btn.custom_minimum_size = Vector2(86, 36)
	send_btn.add_theme_font_size_override("font_size", 12)
	NeoUITheme.style_cyan_btn(send_btn)
	send_btn.pressed.connect(func() -> void:
		_send_chat_message(_chat_input.text)
		_chat_input.text = ""
	)
	ch_in_row.add_child(send_btn)

	# Rodapé da Sala de Espera
	var foot_row := HBoxContainer.new()
	foot_row.add_theme_constant_override("separation", 14)
	_waiting_view.add_child(foot_row)

	var leave_btn := Button.new()
	leave_btn.name = "LeaveRoomButton"
	leave_btn.text = "←  SAIR DA SALA"
	leave_btn.custom_minimum_size = Vector2(180, 48)
	leave_btn.add_theme_font_size_override("font_size", 14)
	leave_btn.add_theme_stylebox_override("normal", NeoUITheme.make_box(Color(0.28, 0.08, 0.10, 0.94), Color("#F87171"), 1, 10, 14, 8))
	leave_btn.add_theme_color_override("font_color", Color("#FECACA"))
	leave_btn.pressed.connect(_on_leave_room_pressed)
	foot_row.add_child(leave_btn)

	var f_sp := Control.new()
	f_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot_row.add_child(f_sp)

	_primary_action_btn = Button.new()
	_primary_action_btn.name = "PrimaryRoomActionButton"
	_primary_action_btn.text = "▶  INICIAR PARTIDA"
	_primary_action_btn.custom_minimum_size = Vector2(300, 50)
	_primary_action_btn.add_theme_font_size_override("font_size", 16)
	NeoUITheme.style_gold_btn(_primary_action_btn)
	_primary_action_btn.pressed.connect(_on_primary_action_pressed)
	foot_row.add_child(_primary_action_btn)

	_refresh_create_selectors()
	_rebuild_rooms_list([])


func _refresh_create_selectors() -> void:
	for k in _map_btns.keys():
		var b: Button = _map_btns[k]
		if str(k) == _selected_map:
			NeoUITheme.style_gold_btn(b)
		else:
			NeoUITheme.style_ghost_btn(b)
	for k in _mode_btns.keys():
		NeoUITheme.style_tab_btn(_mode_btns[k], k == _selected_mode)
	for cap in _max_btns.keys():
		NeoUITheme.style_tab_btn(_max_btns[cap], cap == _selected_max)


func _connect_online_signals() -> void:
	var oc := get_node_or_null("/root/OnlineClient")
	if oc == null:
		return
	if not oc.ws_status_changed.is_connected(_on_ws_status_changed):
		oc.ws_status_changed.connect(_on_ws_status_changed)
	if not oc.rooms_list_updated.is_connected(_on_rooms_list_updated):
		oc.rooms_list_updated.connect(_on_rooms_list_updated)
	if not oc.room_state_updated.is_connected(_apply_room_state):
		oc.room_state_updated.connect(_apply_room_state)
	if not oc.room_chat_received.is_connected(_on_room_chat_received):
		oc.room_chat_received.connect(_on_room_chat_received)
	if not oc.room_error_received.is_connected(_on_room_error_received):
		oc.room_error_received.connect(_on_room_error_received)
	if not oc.match_started.is_connected(_on_match_started):
		oc.match_started.connect(_on_match_started)


func _disconnect_online_signals() -> void:
	var oc := get_node_or_null("/root/OnlineClient")
	if oc == null:
		return
	if oc.ws_status_changed.is_connected(_on_ws_status_changed):
		oc.ws_status_changed.disconnect(_on_ws_status_changed)
	if oc.rooms_list_updated.is_connected(_on_rooms_list_updated):
		oc.rooms_list_updated.disconnect(_on_rooms_list_updated)
	if oc.room_state_updated.is_connected(_apply_room_state):
		oc.room_state_updated.disconnect(_apply_room_state)
	if oc.room_chat_received.is_connected(_on_room_chat_received):
		oc.room_chat_received.disconnect(_on_room_chat_received)
	if oc.room_error_received.is_connected(_on_room_error_received):
		oc.room_error_received.disconnect(_on_room_error_received)
	if oc.match_started.is_connected(_on_match_started):
		oc.match_started.disconnect(_on_match_started)


func _on_ws_status_changed(connected: bool, label: String) -> void:
	if not is_instance_valid(self) or _status_btn == null:
		return
	if connected:
		_status_btn.text = "🟢  %s" % label
		_status_btn.add_theme_stylebox_override("normal", NeoUITheme.make_box(Color(0.04, 0.16, 0.12, 0.94), NeoUITheme.EMERALD_BRIGHT, 1, 8, 12, 6))
		_status_btn.add_theme_color_override("font_color", NeoUITheme.EMERALD_BRIGHT)
	elif label.contains("CONECT"):
		_status_btn.text = "🟡  %s" % label
		_status_btn.add_theme_stylebox_override("normal", NeoUITheme.make_box(Color(0.14, 0.12, 0.05, 0.92), NeoUITheme.AMBER, 1, 8, 12, 6))
		_status_btn.add_theme_color_override("font_color", NeoUITheme.GOLD)
	else:
		_status_btn.text = "🔴  OFFLINE — TOQUE P/ RECONECTAR"
		_status_btn.add_theme_stylebox_override("normal", NeoUITheme.make_box(Color(0.22, 0.06, 0.08, 0.94), Color("#F87171"), 1, 8, 12, 6))
		_status_btn.add_theme_color_override("font_color", Color("#FECACA"))


func _on_status_btn_pressed() -> void:
	if SoundManager:
		SoundManager.play_sfx("ui_click")
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null:
		oc.call("check_status")
		oc.call("fetch_rooms_http")
		oc.call("connect_ws")
		oc.call("request_rooms_list")
		_set_toast("Reconectando ao servidor...", false)


func _on_join_code_pressed(role: String = "player") -> void:
	if SoundManager:
		SoundManager.play_sfx("ui_click")
	var code := _code_input.text.strip_edges()
	if code == "":
		_set_toast("Digite o código da sala para entrar.", true)
		return
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null:
		oc.call("join_room", code, role)
		var role_lbl := "como Espectador" if role == "spectator" else "como Jogador"
		_set_toast("Entrando na sala %s %s..." % [code, role_lbl], false)


func _on_create_room_pressed() -> void:
	if SoundManager:
		SoundManager.play_sfx("ui_click")
	var rname := _room_name_input.text.strip_edges()
	if rname == "":
		rname = "Sala Neo Royale"
	var role := "spectator" if (_host_spectator_cb != null and _host_spectator_cb.button_pressed) else "player"
	if GameState != null:
		GameState.selected_custom_map = _selected_map
		GameState.is_spectator = (role == "spectator")
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null:
		oc.call("create_room", rname, _selected_mode, _selected_max, _public_cb.button_pressed, _fill_bots_cb.button_pressed, _selected_map, role)
		var m_lbl := "Arena X1" if _selected_map == "arena_x1" else "Ilha Verde"
		_set_toast("Criando sala '%s' (%s)..." % [rname, m_lbl], false)


func _on_rooms_list_updated(rooms: Array) -> void:
	if not is_instance_valid(self) or _is_preview_mode:
		return
	_rebuild_rooms_list(rooms)


func _rebuild_rooms_list(rooms: Array) -> void:
	if _rooms_list_box == null:
		return
	for ch in _rooms_list_box.get_children():
		ch.queue_free()

	if rooms.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Nenhuma sala pública aberta agora.

Crie uma sala ao lado e compartilhe o código com seus primos!"
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.add_theme_font_size_override("font_size", 14)
		empty_lbl.add_theme_color_override("font_color", NeoUITheme.TEXT_MUTED)
		_rooms_list_box.add_child(empty_lbl)
		return

	for item in rooms:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var r := item as Dictionary
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", NeoUITheme.make_box(NeoUITheme.CARD_BG, NeoUITheme.BORDER_SUBTLE, 1, 12, 14, 10))
		_rooms_list_box.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.add_theme_constant_override("separation", 2)
		row.add_child(info_v)

		var r_code := str(r.get("code", "NR0000"))
		var r_name := str(r.get("name", "Sala Neo"))
		var r_host := str(r.get("host_name", "Host"))
		var r_mode := str(r.get("mode", "Solo")).to_upper()
		var p_cnt := int(r.get("player_count", (r.get("players", []) as Array).size()))
		var p_max := int(r.get("max_players", r.get("maxPlayers", 8)))

		var title_l := Label.new()
		title_l.text = "%s   [%s]" % [r_name, r_code]
		title_l.add_theme_font_size_override("font_size", 15)
		title_l.add_theme_color_override("font_color", NeoUITheme.TEXT_PRIMARY)
		info_v.add_child(title_l)

		var sub_l := Label.new()
		sub_l.text = "Host: %s  •  %s  •  %d/%d jogadores" % [r_host, r_mode, p_cnt, p_max]
		sub_l.add_theme_font_size_override("font_size", 12)
		sub_l.add_theme_color_override("font_color", NeoUITheme.TEXT_MUTED)
		info_v.add_child(sub_l)

		var btn := Button.new()
		btn.text = "ENTRAR"
		btn.custom_minimum_size = Vector2(104, 38)
		btn.add_theme_font_size_override("font_size", 13)
		NeoUITheme.style_cyan_btn(btn)
		btn.pressed.connect(func() -> void:
			if SoundManager:
				SoundManager.play_sfx("ui_click")
			var oc := get_node_or_null("/root/OnlineClient")
			if oc != null:
				oc.call("join_room", r_code)
		)
		row.add_child(btn)


func _apply_room_state(room: Dictionary) -> void:
	_current_room = room.duplicate(true)
	if room.is_empty():
		_browser_view.visible = true
		_waiting_view.visible = false
		return

	_browser_view.visible = false
	_waiting_view.visible = true

	var r_name := str(room.get("name", "Sala Neo"))
	var r_code := str(room.get("code", "NR0000"))
	var r_mode := str(room.get("mode", "Solo")).to_upper()
	var bots_txt := "BOTS ATIVOS" if bool(room.get("fill_bots", true)) else "SOMENTE JOGADORES"
	var p_max := int(room.get("max_players", room.get("maxPlayers", 8)))
	var players: Array = room.get("players", []) if typeof(room.get("players")) == TYPE_ARRAY else []

	_wait_title_lbl.text = r_name.to_upper()
	_wait_meta_lbl.text = "%s  •  ILHA VERDE  •  %s" % [r_mode, bots_txt]
	_big_code_lbl.text = r_code
	_players_header_lbl.text = "JOGADORES NA SALA (%d / %d)" % [players.size(), p_max]

	for ch in _players_list_box.get_children():
		ch.queue_free()

	var oc := get_node_or_null("/root/OnlineClient")
	var my_id := str(oc.get("local_player_id")) if oc != null else ""
	var host_id := str(room.get("host_id", room.get("hostId", "")))
	var am_host := (my_id != "" and my_id == host_id) or _is_preview_mode
	var am_ready := false

	for p_item in players:
		if typeof(p_item) != TYPE_DICTIONARY:
			continue
		var p := p_item as Dictionary
		var pid := str(p.get("id", ""))
		var nick := str(p.get("nickname", p.get("name", "Jogador")))
		var cid := str(p.get("char_id", p.get("skin", "char_ayla")))
		var is_h := bool(p.get("is_host", pid == host_id))
		var is_r := bool(p.get("ready", false))
		if pid == my_id:
			am_ready = is_r

		var row_card := PanelContainer.new()
		var border_col := NeoUITheme.GOLD if is_h else (NeoUITheme.EMERALD_BRIGHT if is_r else NeoUITheme.BORDER_SUBTLE)
		row_card.add_theme_stylebox_override("panel", NeoUITheme.make_box(NeoUITheme.CARD_BG, border_col, 1, 10, 12, 8))
		_players_list_box.add_child(row_card)

		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		row_card.add_child(h)

		var nv := VBoxContainer.new()
		nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nv.add_theme_constant_override("separation", 1)
		h.add_child(nv)

		var nl := Label.new()
		nl.text = nick + ("  (VOCÊ)" if pid == my_id else "")
		nl.add_theme_font_size_override("font_size", 14)
		nl.add_theme_color_override("font_color", NeoUITheme.TEXT_PRIMARY)
		nv.add_child(nl)

		var hl := Label.new()
		hl.text = str(HERO_DISPLAY_NAMES.get(cid, "Heroína Base"))
		hl.add_theme_font_size_override("font_size", 11)
		hl.add_theme_color_override("font_color", NeoUITheme.TEXT_MUTED)
		nv.add_child(hl)

		var badge := PanelContainer.new()
		var b_lbl := Label.new()
		b_lbl.add_theme_font_size_override("font_size", 11)
		if is_h:
			badge.add_theme_stylebox_override("panel", NeoUITheme.make_box(Color(0.32, 0.22, 0.04, 0.95), NeoUITheme.GOLD, 1, 6, 10, 4))
			b_lbl.text = "★ HOST"
			b_lbl.add_theme_color_override("font_color", NeoUITheme.GOLD)
		elif is_r:
			badge.add_theme_stylebox_override("panel", NeoUITheme.make_box(Color(0.04, 0.24, 0.16, 0.95), NeoUITheme.EMERALD_BRIGHT, 1, 6, 10, 4))
			b_lbl.text = "✓ PRONTO"
			b_lbl.add_theme_color_override("font_color", NeoUITheme.EMERALD_BRIGHT)
		else:
			badge.add_theme_stylebox_override("panel", NeoUITheme.make_box(Color(0.10, 0.15, 0.22, 0.95), NeoUITheme.TEXT_MUTED, 1, 6, 10, 4))
			b_lbl.text = "AGUARDANDO"
			b_lbl.add_theme_color_override("font_color", NeoUITheme.TEXT_MUTED)
		badge.add_child(b_lbl)
		h.add_child(badge)

	if am_host:
		_primary_action_btn.text = "▶  INICIAR PARTIDA (%d JOG.)" % players.size()
		NeoUITheme.style_gold_btn(_primary_action_btn)
	else:
		if am_ready:
			_primary_action_btn.text = "✓  PRONTO! (CANCELAR)"
			NeoUITheme.style_emerald_btn(_primary_action_btn)
		else:
			_primary_action_btn.text = "✓  ESTOU PRONTO"
			NeoUITheme.style_cyan_btn(_primary_action_btn)


func _on_copy_code_pressed() -> void:
	var code := _big_code_lbl.text.strip_edges()
	if code != "":
		DisplayServer.clipboard_set(code)
		_set_toast("✓ Código %s copiado! Cole no WhatsApp pros primos." % code, false)
	if SoundManager:
		SoundManager.play_sfx("ui_click")


func _send_chat_message(text: String) -> void:
	var clean := text.strip_edges()
	if clean == "":
		return
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null:
		oc.call("send_room_chat", clean)


func _on_room_chat_received(sender: String, text: String) -> void:
	_append_chat_line(sender, text)


func _append_chat_line(sender: String, text: String) -> void:
	if _chat_box == null:
		return
	var lbl := Label.new()
	lbl.text = "%s: %s" % [sender, text]
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", NeoUITheme.TEXT_SECONDARY)
	_chat_box.add_child(lbl)
	while _chat_box.get_child_count() > 28:
		_chat_box.get_child(0).queue_free()


func _on_room_error_received(message: String) -> void:
	_set_toast("⚠ " + message, true)


func _on_leave_room_pressed() -> void:
	if SoundManager:
		SoundManager.play_sfx("ui_click")
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null:
		oc.call("leave_room")
	_apply_room_state({})


func _on_primary_action_pressed() -> void:
	if SoundManager:
		SoundManager.play_sfx("ui_play")
	var oc := get_node_or_null("/root/OnlineClient")
	if oc == null or _current_room.is_empty():
		return
	var my_id := str(oc.get("local_player_id"))
	var host_id := str(_current_room.get("host_id", _current_room.get("hostId", "")))
	if my_id == host_id:
		_set_toast("Iniciando partida sincronizada na Ilha Verde...", false)
		oc.call("start_match")
	else:
		var players: Array = _current_room.get("players", [])
		var cur_ready := false
		for p in players:
			if typeof(p) == TYPE_DICTIONARY and str((p as Dictionary).get("id", "")) == my_id:
				cur_ready = bool((p as Dictionary).get("ready", false))
				break
		oc.call("set_ready", not cur_ready)


func _on_match_started(match_data: Dictionary) -> void:
	if SoundManager:
		SoundManager.play_sfx("ui_play")
	var map_id := str(match_data.get("map_id", match_data.get("map", _selected_map))).to_lower()
	if GameState != null:
		if map_id == "arena_x1" or map_id == "x1":
			GameState.selected_custom_map = "arena_x1"
		elif map_id != "":
			GameState.selected_custom_map = "ilha_verde"
		if match_data.has("role"):
			GameState.is_spectator = (str(match_data.get("role", "")) == "spectator")
		elif match_data.has("spectator"):
			GameState.is_spectator = bool(match_data.get("spectator", false))
	var target_scene := GameState.get_selected_custom_map_scene() if GameState != null else "res://scenes/arena/ilha_verde.tscn"
	var banner := "ENTRANDO COMO ESPECTADOR..." if (GameState != null and GameState.is_spectator) else ("ENTRANDO NA ARENA X1..." if target_scene.ends_with("arena_x1.tscn") else "ENTRANDO NA PARTIDA MULTIPLAYER...")
	closed.emit()
	if SceneTransition != null:
		SceneTransition.change_scene(target_scene, banner)
	elif get_tree() != null:
		get_tree().change_scene_to_file(target_scene)


func _set_toast(text: String, is_err: bool) -> void:
	if _toast_label == null:
		return
	_toast_label.text = text
	_toast_label.add_theme_color_override("font_color", Color("#FCA5A5") if is_err else NeoUITheme.TEAL_ACCENT)


func _on_close_pressed() -> void:
	if SoundManager:
		SoundManager.play_sfx("ui_click")
	closed.emit()
	queue_free()


# ── Helpers para screenshots de QA (v8) ──

func configure_preview_browser(rooms: Array) -> void:
	_is_preview_mode = true
	_on_ws_status_changed(true, "SERVIDOR ONLINE")
	_set_toast("Conectado ao servidor global Neo Royale", false)
	_browser_view.visible = true
	_waiting_view.visible = false
	_rebuild_rooms_list(rooms)


func configure_preview_waiting(room: Dictionary, chat_messages: Array) -> void:
	_is_preview_mode = true
	_on_ws_status_changed(true, "SERVIDOR ONLINE")
	_set_toast("✓ Código %s pronto para compartilhar!" % str(room.get("code", "NR4821")), false)
	_apply_room_state(room)
	for ch in _chat_box.get_children():
		ch.queue_free()
	for cm in chat_messages:
		if typeof(cm) == TYPE_DICTIONARY:
			_append_chat_line(str(cm.get("sender", "Jogador")), str(cm.get("text", "")))
