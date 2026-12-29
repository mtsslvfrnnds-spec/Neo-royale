extends Control
## Tela de Amigos & Adicionar por ID + Ranqueada Duo (v12)
## Abas dedicadas:
## - "ADICIONAR POR ID": card grande com seu ID NR-XXXX + campo dedicado para buscar/adicionar amigos por ID
## - "MEUS AMIGOS": lista de amigos com status online, Rank e botão "CONVIDAR P/ RANQUEADA" + barra de Grupo Duo
## - "PEDIDOS": pedidos recebidos (Aceitar / Recusar) e enviados

signal closed

var _active_tab: String = "add_id"
var _tab_btns: Dictionary = {}
var _tab_pages: Dictionary = {}
var _req_tab_btn: Button

var _friend_code_lbl: Label
var _my_big_id_lbl: Label
var _status_lbl: Label
var _add_input: LineEdit
var _duo_code_input: LineEdit
var _party_box: VBoxContainer
var _requests_box: VBoxContainer
var _friends_box: VBoxContainer
var _invite_banner: PanelContainer
var _invite_lbl: Label
var _current_invite_party_id: String = ""
var _demo_preview_mode: bool = false


func set_initial_tab(tab_name: String) -> void:
	if tab_name in ["add_id", "friends", "requests"]:
		_active_tab = tab_name
		if is_inside_tree():
			_select_tab(_active_tab)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	_connect_online()
	_refresh_from_cache()
	_select_tab(_active_tab)
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null:
		if not bool(oc.get("ws_connected")):
			oc.call("connect_ws")
		oc.call("request_friends_sync")


func _exit_tree() -> void:
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null:
		if oc.is_connected("friends_state_updated", _on_friends_state_updated):
			oc.disconnect("friends_state_updated", _on_friends_state_updated)
		if oc.is_connected("friend_action_result", _on_friend_action_result):
			oc.disconnect("friend_action_result", _on_friend_action_result)
		if oc.is_connected("duo_party_updated", _on_duo_party_updated):
			oc.disconnect("duo_party_updated", _on_duo_party_updated)
		if oc.is_connected("duo_invite_received", _on_duo_invite_received):
			oc.disconnect("duo_invite_received", _on_duo_invite_received)
		if oc.is_connected("duo_error_received", _on_duo_error_received):
			oc.disconnect("duo_error_received", _on_duo_error_received)


func _connect_online() -> void:
	var oc := get_node_or_null("/root/OnlineClient")
	if oc == null:
		return
	if not oc.is_connected("friends_state_updated", _on_friends_state_updated):
		oc.connect("friends_state_updated", _on_friends_state_updated)
	if not oc.is_connected("friend_action_result", _on_friend_action_result):
		oc.connect("friend_action_result", _on_friend_action_result)
	if not oc.is_connected("duo_party_updated", _on_duo_party_updated):
		oc.connect("duo_party_updated", _on_duo_party_updated)
	if not oc.is_connected("duo_invite_received", _on_duo_invite_received):
		oc.connect("duo_invite_received", _on_duo_invite_received)
	if not oc.is_connected("duo_error_received", _on_duo_error_received):
		oc.connect("duo_error_received", _on_duo_error_received)


func _make_box_style(bg: Color, border: Color, radius: int = 12, border_w: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


func _make_btn(text: String, bg: Color, border: Color, min_size: Vector2 = Vector2(110, 40)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_color_override("font_color", Color("#F8FAFC"))
	var sb := _make_box_style(bg, border, 10, 2)
	b.add_theme_stylebox_override("normal", sb)
	var hov := sb.duplicate()
	hov.bg_color = bg.lightened(0.14)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", hov)
	return b


func _get_my_id() -> String:
	if GameState != null and GameState.account_id != "":
		return GameState.account_id
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null:
		return str(oc.call("get_local_friend_code"))
	return "NR-XXXX"


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.05, 0.11, 0.84)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(1020, 620)
	card.add_theme_stylebox_override("panel", _make_box_style(Color("#0B1426"), Color("#38BDF8"), 18, 2))
	center.add_child(card)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	card.add_child(root_v)

	# Cabeçalho
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root_v.add_child(header)

	var title_v := VBoxContainer.new()
	title_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_v)

	var title := Label.new()
	title.text = "AMIGOS & RANQUEADA DUO"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color("#F8FAFC"))
	title_v.add_child(title)

	var sub := Label.new()
	sub.text = "Adicione amigos pelo ID único NR-XXXX e convide direto para o seu pedestal no Lobby"
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", Color("#94A3B8"))
	title_v.add_child(sub)

	var code_panel := PanelContainer.new()
	code_panel.add_theme_stylebox_override("panel", _make_box_style(Color("#12233E"), Color("#FACC15"), 10, 2))
	header.add_child(code_panel)

	var code_h := HBoxContainer.new()
	code_h.add_theme_constant_override("separation", 8)
	code_panel.add_child(code_h)

	_friend_code_lbl = Label.new()
	_friend_code_lbl.text = "SEU ID: " + _get_my_id()
	_friend_code_lbl.add_theme_font_size_override("font_size", 15)
	_friend_code_lbl.add_theme_color_override("font_color", Color("#FDE047"))
	code_h.add_child(_friend_code_lbl)

	var copy_btn := _make_btn("COPIAR", Color("#0284C7"), Color("#38BDF8"), Vector2(84, 34))
	copy_btn.pressed.connect(func() -> void:
		var code := _get_my_id()
		DisplayServer.clipboard_set(code)
		_set_status("ID %s copiado! Envie para seu amigo adicionar você." % code, Color("#4ADE80"))
	)
	code_h.add_child(copy_btn)

	var close_btn := _make_btn("FECHAR", Color("#991B1B"), Color("#F87171"), Vector2(96, 38))
	close_btn.pressed.connect(func() -> void:
		closed.emit()
		queue_free()
	)
	header.add_child(close_btn)

	# Banner de convite Duo recebido
	_invite_banner = PanelContainer.new()
	_invite_banner.visible = false
	_invite_banner.add_theme_stylebox_override("panel", _make_box_style(Color("#1E1B4B"), Color("#A855F7"), 12, 2))
	root_v.add_child(_invite_banner)

	var inv_h := HBoxContainer.new()
	inv_h.add_theme_constant_override("separation", 10)
	_invite_banner.add_child(inv_h)

	_invite_lbl = Label.new()
	_invite_lbl.text = "Convite para Ranqueada Duo recebido!"
	_invite_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_invite_lbl.add_theme_font_size_override("font_size", 15)
	_invite_lbl.add_theme_color_override("font_color", Color("#F5D0FE"))
	inv_h.add_child(_invite_lbl)

	var acc_inv := _make_btn("ACEITAR DUO", Color("#15803D"), Color("#4ADE80"), Vector2(130, 36))
	acc_inv.pressed.connect(func() -> void:
		var oc := get_node_or_null("/root/OnlineClient")
		if oc != null and _current_invite_party_id != "":
			oc.call("respond_duo_invite", _current_invite_party_id, true)
		_invite_banner.visible = false
	)
	inv_h.add_child(acc_inv)

	var dec_inv := _make_btn("RECUSAR", Color("#7F1D1D"), Color("#F87171"), Vector2(96, 36))
	dec_inv.pressed.connect(func() -> void:
		var oc := get_node_or_null("/root/OnlineClient")
		if oc != null and _current_invite_party_id != "":
			oc.call("respond_duo_invite", _current_invite_party_id, false)
		_invite_banner.visible = false
	)
	inv_h.add_child(dec_inv)

	# Abas dedicadas: ADICIONAR POR ID | MEUS AMIGOS | PEDIDOS
	var tab_bar := HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 10)
	root_v.add_child(tab_bar)

	var tab_defs := [
		{"id": "add_id", "label": "ADICIONAR POR ID"},
		{"id": "friends", "label": "MEUS AMIGOS & DUO"},
		{"id": "requests", "label": "PEDIDOS"},
	]
	for td in tab_defs:
		var tid := str(td["id"])
		var tb := Button.new()
		tb.name = "FriendsTab_" + tid
		tb.text = str(td["label"])
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 42)
		tb.add_theme_font_size_override("font_size", 15)
		tb.pressed.connect(func() -> void: _select_tab(tid))
		tab_bar.add_child(tb)
		_tab_btns[tid] = tb
		if tid == "requests":
			_req_tab_btn = tb

	# Área de conteúdo das abas
	var pages_holder := Control.new()
	pages_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_v.add_child(pages_holder)

	_tab_pages["add_id"] = _build_add_by_id_tab()
	_tab_pages["friends"] = _build_friends_and_duo_tab()
	_tab_pages["requests"] = _build_requests_tab()
	for k in _tab_pages.keys():
		var pg: Control = _tab_pages[k]
		pg.set_anchors_preset(Control.PRESET_FULL_RECT)
		pages_holder.add_child(pg)

	_status_lbl = Label.new()
	_status_lbl.text = "Compartilhe seu ID %s ou digite o ID de um amigo para jogar Ranqueada Duo." % _get_my_id()
	_status_lbl.add_theme_font_size_override("font_size", 13)
	_status_lbl.add_theme_color_override("font_color", Color("#94A3B8"))
	root_v.add_child(_status_lbl)


func _build_add_by_id_tab() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_box_style(Color("#0F1D36"), Color("#1E3A5F"), 14, 2))

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 18)
	panel.add_child(vb)

	# Card do Seu ID
	var my_card := PanelContainer.new()
	my_card.custom_minimum_size = Vector2(680, 96)
	my_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	my_card.add_theme_stylebox_override("panel", _make_box_style(Color("#122645"), Color("#FACC15"), 14, 2))
	vb.add_child(my_card)

	var mh := HBoxContainer.new()
	mh.add_theme_constant_override("separation", 16)
	my_card.add_child(mh)

	var mv := VBoxContainer.new()
	mv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mh.add_child(mv)

	var ml1 := Label.new()
	ml1.text = "SEU ID ÚNICO DE JOGADOR (PERMANENTE)"
	ml1.add_theme_font_size_override("font_size", 12)
	ml1.add_theme_color_override("font_color", Color("#94A3B8"))
	mv.add_child(ml1)

	_my_big_id_lbl = Label.new()
	_my_big_id_lbl.text = _get_my_id()
	_my_big_id_lbl.add_theme_font_size_override("font_size", 30)
	_my_big_id_lbl.add_theme_color_override("font_color", Color("#FDE047"))
	mv.add_child(_my_big_id_lbl)

	var copy_big := _make_btn("COPIAR MEU ID", Color("#0284C7"), Color("#7DD3FC"), Vector2(160, 48))
	copy_big.pressed.connect(func() -> void:
		var code := _get_my_id()
		DisplayServer.clipboard_set(code)
		_set_status("Seu ID %s foi copiado para a área de transferência!" % code, Color("#4ADE80"))
	)
	mh.add_child(copy_big)

	# Card grande de Adicionar Amigo por ID
	var add_card := PanelContainer.new()
	add_card.custom_minimum_size = Vector2(680, 190)
	add_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_card.add_theme_stylebox_override("panel", _make_box_style(Color("#0A1529"), Color("#38BDF8"), 14, 2))
	vb.add_child(add_card)

	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 12)
	add_card.add_child(av)

	var at := Label.new()
	at.text = "ADICIONAR AMIGO POR ID"
	at.add_theme_font_size_override("font_size", 18)
	at.add_theme_color_override("font_color", Color("#38BDF8"))
	av.add_child(at)

	var adesc := Label.new()
	adesc.text = "Digite o ID do seu amigo (formato NR-XXXX) ou o nickname dele para enviar o pedido de amizade."
	adesc.add_theme_font_size_override("font_size", 13)
	adesc.add_theme_color_override("font_color", Color("#CBD5E1"))
	av.add_child(adesc)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	av.add_child(row)

	_add_input = LineEdit.new()
	_add_input.name = "AddFriendIdInput"
	_add_input.placeholder_text = "Ex: NR-9P4Q ou Nickname"
	_add_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_input.custom_minimum_size = Vector2(0, 50)
	_add_input.add_theme_font_size_override("font_size", 18)
	_add_input.add_theme_color_override("font_color", Color("#FACC15"))
	_add_input.add_theme_stylebox_override("normal", _make_box_style(Color("#0F1D36"), Color("#334155"), 10, 2))
	_add_input.add_theme_stylebox_override("focus", _make_box_style(Color("#132544"), Color("#38BDF8"), 10, 2))
	_add_input.text_submitted.connect(func(_t: String) -> void: _on_send_friend_request())
	row.add_child(_add_input)

	var paste_btn := _make_btn("COLAR", Color("#1E293B"), Color("#64748B"), Vector2(96, 50))
	paste_btn.pressed.connect(func() -> void:
		var clip := DisplayServer.clipboard_get().strip_edges()
		if clip != "":
			_add_input.text = clip.to_upper() if clip.to_upper().begins_with("NR-") else clip
			_set_status("Código colado: " + _add_input.text, Color("#38BDF8"))
	)
	row.add_child(paste_btn)

	var send_btn := _make_btn("ENVIAR PEDIDO", Color("#0284C7"), Color("#7DD3FC"), Vector2(180, 50))
	send_btn.name = "SendFriendRequestButton"
	send_btn.pressed.connect(_on_send_friend_request)
	row.add_child(send_btn)

	return panel


func _build_friends_and_duo_tab() -> Control:
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 14)

	# Esquerda: Lista de Amigos com botão CONVIDAR P/ RANQUEADA
	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_panel.add_theme_stylebox_override("panel", _make_box_style(Color("#0F1D36"), Color("#1E3A5F"), 14, 2))
	hbox.add_child(left_panel)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	left_panel.add_child(lv)

	var l_hdr := HBoxContainer.new()
	lv.add_child(l_hdr)
	var lt := Label.new()
	lt.text = "MEUS AMIGOS"
	lt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lt.add_theme_font_size_override("font_size", 16)
	lt.add_theme_color_override("font_color", Color("#38BDF8"))
	l_hdr.add_child(lt)

	var go_add_btn := _make_btn("+ ADICIONAR POR ID", Color("#0369A1"), Color("#38BDF8"), Vector2(168, 32))
	go_add_btn.pressed.connect(func() -> void: _select_tab("add_id"))
	l_hdr.add_child(go_add_btn)

	var f_scroll := ScrollContainer.new()
	f_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(f_scroll)

	_friends_box = VBoxContainer.new()
	_friends_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_friends_box.add_theme_constant_override("separation", 8)
	f_scroll.add_child(_friends_box)

	# Direita: Grupo Ranqueada Duo
	var right_panel := PanelContainer.new()
	right_panel.custom_minimum_size = Vector2(360, 0)
	right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override("panel", _make_box_style(Color("#111B33"), Color("#FACC15"), 14, 2))
	hbox.add_child(right_panel)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	right_panel.add_child(rv)

	var rt := Label.new()
	rt.text = "GRUPO RANQUEADA DUO"
	rt.add_theme_font_size_override("font_size", 16)
	rt.add_theme_color_override("font_color", Color("#FACC15"))
	rv.add_child(rt)

	var rdesc := Label.new()
	rdesc.text = "Quando seu amigo aceitar o convite, a personagem 3D dele aparece direto no pedestal ao seu lado no Lobby!"
	rdesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rdesc.add_theme_font_size_override("font_size", 12)
	rdesc.add_theme_color_override("font_color", Color("#94A3B8"))
	rv.add_child(rdesc)

	_party_box = VBoxContainer.new()
	_party_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_party_box.add_theme_constant_override("separation", 8)
	rv.add_child(_party_box)

	var duo_row := HBoxContainer.new()
	duo_row.add_theme_constant_override("separation", 8)
	rv.add_child(duo_row)

	_duo_code_input = LineEdit.new()
	_duo_code_input.placeholder_text = "Código DUO-XXXX"
	_duo_code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_duo_code_input.custom_minimum_size = Vector2(0, 38)
	duo_row.add_child(_duo_code_input)

	var join_duo := _make_btn("ENTRAR", Color("#D97706"), Color("#FCD34D"), Vector2(90, 38))
	join_duo.pressed.connect(func() -> void:
		var oc := get_node_or_null("/root/OnlineClient")
		if oc != null:
			oc.call("join_duo_party", _duo_code_input.text)
	)
	duo_row.add_child(join_duo)

	var btns_row := HBoxContainer.new()
	btns_row.add_theme_constant_override("separation", 8)
	rv.add_child(btns_row)

	var create_duo := _make_btn("CRIAR DUO", Color("#15803D"), Color("#4ADE80"), Vector2(140, 40))
	create_duo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	create_duo.pressed.connect(func() -> void:
		if GameState != null:
			GameState.set_match_mode("duo_ranked")
		var oc := get_node_or_null("/root/OnlineClient")
		if oc != null:
			oc.call("create_duo_party")
	)
	btns_row.add_child(create_duo)

	var leave_duo := _make_btn("SAIR", Color("#7F1D1D"), Color("#F87171"), Vector2(88, 40))
	leave_duo.pressed.connect(func() -> void:
		var oc := get_node_or_null("/root/OnlineClient")
		if oc != null:
			oc.call("leave_duo_party")
		if GameState != null:
			GameState.clear_duo_partner()
	)
	btns_row.add_child(leave_duo)

	return hbox


func _build_requests_tab() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_box_style(Color("#0F1D36"), Color("#1E3A5F"), 14, 2))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	var t := Label.new()
	t.text = "PEDIDOS DE AMIZADE RECEBIDOS"
	t.add_theme_font_size_override("font_size", 16)
	t.add_theme_color_override("font_color", Color("#38BDF8"))
	vb.add_child(t)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	_requests_box = VBoxContainer.new()
	_requests_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_requests_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_requests_box)

	return panel


func _select_tab(tab_id: String) -> void:
	_active_tab = tab_id
	for k in _tab_pages.keys():
		(_tab_pages[k] as Control).visible = (k == tab_id)
	for k in _tab_btns.keys():
		var b: Button = _tab_btns[k]
		var active: bool = (str(k) == tab_id)
		var sb := _make_box_style(Color("#0284C7") if active else Color("#101D34"), Color("#7DD3FC") if active else Color("#334155"), 10, 2 if active else 1)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_color_override("font_color", Color.WHITE if active else Color("#94A3B8"))


func _on_send_friend_request() -> void:
	var target := _add_input.text.strip_edges()
	if target == "":
		_set_status("Digite o ID NR-XXXX ou nickname do amigo.", Color("#F87171"))
		return
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null:
		oc.call("send_friend_request", target)
		_set_status("Enviando pedido para %s..." % target, Color("#38BDF8"))
		_add_input.text = ""
	else:
		_set_status("Cliente online indisponível.", Color("#F87171"))


func _set_status(msg: String, col: Color = Color("#94A3B8")) -> void:
	if _status_lbl != null:
		_status_lbl.text = msg
		_status_lbl.add_theme_color_override("font_color", col)


func _refresh_from_cache() -> void:
	var my_id := _get_my_id()
	if _friend_code_lbl != null:
		_friend_code_lbl.text = "SEU ID: " + my_id
	if _my_big_id_lbl != null:
		_my_big_id_lbl.text = my_id
	var oc := get_node_or_null("/root/OnlineClient")
	if oc == null:
		return
	_render_requests(oc.get("incoming_friend_requests") if oc.get("incoming_friend_requests") != null else [])
	_render_friends(oc.get("friends_list") if oc.get("friends_list") != null else [])
	var pty: Variant = oc.get("current_duo_party")
	if typeof(pty) == TYPE_DICTIONARY:
		_render_party(pty as Dictionary)


func _clear_box(box: VBoxContainer) -> void:
	if box == null:
		return
	for c in box.get_children():
		c.queue_free()


func _render_requests(reqs: Array) -> void:
	_clear_box(_requests_box)
	if _req_tab_btn != null:
		_req_tab_btn.text = "PEDIDOS (%d)" % reqs.size() if reqs.size() > 0 else "PEDIDOS"
	if reqs.is_empty():
		var empty := Label.new()
		empty.text = "Nenhum pedido de amizade pendente no momento."
		empty.add_theme_color_override("font_color", Color("#64748B"))
		_requests_box.add_child(empty)
		return
	for r in reqs:
		if typeof(r) != TYPE_DICTIONARY:
			continue
		var rd := r as Dictionary
		var row_card := PanelContainer.new()
		row_card.add_theme_stylebox_override("panel", _make_box_style(Color("#152544"), Color("#38BDF8"), 10, 1))
		_requests_box.add_child(row_card)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		row_card.add_child(hb)
		var lbl := Label.new()
		lbl.text = "%s  •  ID: %s" % [str(rd.get("fromName", "Jogador")), str(rd.get("fromCode", "NR-????"))]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 15)
		hb.add_child(lbl)
		var req_id := str(rd.get("id", ""))
		var acc := _make_btn("ACEITAR", Color("#15803D"), Color("#4ADE80"), Vector2(104, 34))
		acc.pressed.connect(func() -> void:
			var oc := get_node_or_null("/root/OnlineClient")
			if oc != null:
				oc.call("respond_friend_request", req_id, true)
		)
		hb.add_child(acc)
		var dec := _make_btn("RECUSAR", Color("#7F1D1D"), Color("#F87171"), Vector2(96, 34))
		dec.pressed.connect(func() -> void:
			var oc := get_node_or_null("/root/OnlineClient")
			if oc != null:
				oc.call("respond_friend_request", req_id, false)
		)
		hb.add_child(dec)
