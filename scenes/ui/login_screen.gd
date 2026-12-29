extends Control
## Tela de Login / Criar Conta Neo Royale (v12)
## - Autentica via /api/auth/login e /api/auth/register com fallback local offline (user://account.cfg)
## - Gera e persiste ID permanente NR-XXXX + auto_login
## - Permite "Continuar como Convidado" para jogar imediatamente mesmo sem internet

signal login_completed(account_data: Dictionary)
signal closed

var _mode: String = "login" # "login" ou "register"
var _allow_close: bool = false

var _tab_login_btn: Button
var _tab_register_btn: Button
var _user_input: LineEdit
var _pass_input: LineEdit
var _pass_toggle_btn: Button
var _keep_login_chk: CheckButton
var _submit_btn: Button
var _guest_btn: Button
var _close_btn: Button
var _status_lbl: Label
var _id_preview_lbl: Label
var _subtitle_lbl: Label
var _is_busy: bool = false


func configure(allow_close: bool = false, start_mode: String = "login") -> void:
	_allow_close = allow_close
	_mode = "register" if start_mode == "register" else "login"
	if is_inside_tree():
		if _close_btn != null:
			_close_btn.visible = _allow_close
		_refresh_mode_ui()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_connect_online()
	_prefill_saved_fields()
	_refresh_mode_ui()


func _exit_tree() -> void:
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null and oc.is_connected("auth_completed", _on_auth_completed):
		oc.disconnect("auth_completed", _on_auth_completed)


func _connect_online() -> void:
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null and not oc.is_connected("auth_completed", _on_auth_completed):
		oc.connect("auth_completed", _on_auth_completed)


func _make_sb(bg: Color, border: Color, radius: int = 12, bw: int = 2, pad_x: int = 16, pad_y: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


func _build_ui() -> void:
	# Fundo escuro estilizado com gradiente sutil
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.06, 0.13, 0.94)
	add_child(bg)

	# Faixas neon decorativas no topo e base
	var top_bar := ColorRect.new()
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_top = 0.0
	top_bar.anchor_bottom = 0.0
	top_bar.offset_bottom = 4.0
	top_bar.color = Color("#38BDF8")
	add_child(top_bar)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.name = "LoginCard"
	card.custom_minimum_size = Vector2(520, 510)
	card.add_theme_stylebox_override("panel", _make_sb(Color("#0B1426"), Color("#38BDF8"), 20, 2, 28, 22))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	# Cabeçalho NOVA STUDIO / NEO ROYALE
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	vb.add_child(hdr)

	var title_vb := VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vb.add_theme_constant_override("separation", 2)
	hdr.add_child(title_vb)

	var studio_lbl := Label.new()
	studio_lbl.text = "NOVA STUDIO  •  CONTA OFICIAL"
	studio_lbl.add_theme_font_size_override("font_size", 11)
	studio_lbl.add_theme_color_override("font_color", Color("#38BDF8"))
	title_vb.add_child(studio_lbl)

	var title_lbl := Label.new()
	title_lbl.text = "NEO ROYALE"
	title_lbl.add_theme_font_size_override("font_size", 28)
	title_lbl.add_theme_color_override("font_color", Color.WHITE)
	title_vb.add_child(title_lbl)

	_id_preview_lbl = Label.new()
	_id_preview_lbl.name = "AccountIdPreview"
	_id_preview_lbl.text = "ID: NR-XXXX"
	_id_preview_lbl.add_theme_font_size_override("font_size", 13)
	_id_preview_lbl.add_theme_color_override("font_color", Color("#FACC15"))
	_id_preview_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hdr.add_child(_id_preview_lbl)

	_close_btn = Button.new()
	_close_btn.name = "CloseLoginButton"
	_close_btn.text = "✕"
	_close_btn.custom_minimum_size = Vector2(36, 36)
	_close_btn.visible = _allow_close
	_close_btn.add_theme_stylebox_override("normal", _make_sb(Color("#1E293B"), Color("#475569"), 8, 1, 6, 4))
	_close_btn.pressed.connect(func() -> void:
		closed.emit()
		queue_free()
	)
	hdr.add_child(_close_btn)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.text = "Entre para salvar seu progresso, amigos e ID único NR-XXXX."
	_subtitle_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_lbl.add_theme_font_size_override("font_size", 13)
	_subtitle_lbl.add_theme_color_override("font_color", Color("#94A3B8"))
	vb.add_child(_subtitle_lbl)

	# Abas ENTRAR / CRIAR CONTA
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	vb.add_child(tabs)

	_tab_login_btn = Button.new()
	_tab_login_btn.name = "TabLoginButton"
	_tab_login_btn.text = "ENTRAR"
	_tab_login_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_login_btn.custom_minimum_size = Vector2(0, 42)
	_tab_login_btn.add_theme_font_size_override("font_size", 15)
	_tab_login_btn.pressed.connect(func() -> void:
		_mode = "login"
		_refresh_mode_ui()
	)
	tabs.add_child(_tab_login_btn)

	_tab_register_btn = Button.new()
	_tab_register_btn.name = "TabRegisterButton"
	_tab_register_btn.text = "CRIAR CONTA"
	_tab_register_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_register_btn.custom_minimum_size = Vector2(0, 42)
	_tab_register_btn.add_theme_font_size_override("font_size", 15)
	_tab_register_btn.pressed.connect(func() -> void:
		_mode = "register"
		_refresh_mode_ui()
	)
	tabs.add_child(_tab_register_btn)

	# Campo Usuário
	var u_lbl := Label.new()
	u_lbl.text = "USUÁRIO / NICKNAME"
	u_lbl.add_theme_font_size_override("font_size", 12)
	u_lbl.add_theme_color_override("font_color", Color("#CBD5E1"))
	vb.add_child(u_lbl)

	_user_input = LineEdit.new()
	_user_input.name = "UsernameInput"
	_user_input.placeholder_text = "Ex: MatheusPro"
	_user_input.max_length = 16
	_user_input.custom_minimum_size = Vector2(0, 44)
	_user_input.add_theme_font_size_override("font_size", 15)
	_user_input.add_theme_stylebox_override("normal", _make_sb(Color("#0F1D36"), Color("#334155"), 10, 2, 14, 8))
	_user_input.add_theme_stylebox_override("focus", _make_sb(Color("#132544"), Color("#38BDF8"), 10, 2, 14, 8))
	vb.add_child(_user_input)

	# Campo Senha
	var p_lbl := Label.new()
	p_lbl.text = "SENHA"
	p_lbl.add_theme_font_size_override("font_size", 12)
	p_lbl.add_theme_color_override("font_color", Color("#CBD5E1"))
	vb.add_child(p_lbl)

	var pass_row := HBoxContainer.new()
	pass_row.add_theme_constant_override("separation", 8)
	vb.add_child(pass_row)

	_pass_input = LineEdit.new()
	_pass_input.name = "PasswordInput"
	_pass_input.placeholder_text = "Mínimo 4 caracteres"
	_pass_input.secret = true
	_pass_input.max_length = 32
	_pass_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pass_input.custom_minimum_size = Vector2(0, 44)
	_pass_input.add_theme_font_size_override("font_size", 15)
	_pass_input.add_theme_stylebox_override("normal", _make_sb(Color("#0F1D36"), Color("#334155"), 10, 2, 14, 8))
	_pass_input.add_theme_stylebox_override("focus", _make_sb(Color("#132544"), Color("#38BDF8"), 10, 2, 14, 8))
	_pass_input.text_submitted.connect(func(_t: String) -> void: _on_submit_pressed())
	pass_row.add_child(_pass_input)

	_pass_toggle_btn = Button.new()
	_pass_toggle_btn.text = "VER"
	_pass_toggle_btn.custom_minimum_size = Vector2(68, 44)
	_pass_toggle_btn.add_theme_stylebox_override("normal", _make_sb(Color("#162542"), Color("#475569"), 10, 1, 8, 6))
	_pass_toggle_btn.pressed.connect(func() -> void:
		_pass_input.secret = not _pass_input.secret
		_pass_toggle_btn.text = "VER" if _pass_input.secret else "OCULTAR"
	)
	pass_row.add_child(_pass_toggle_btn)

	# Manter conectado
	_keep_login_chk = CheckButton.new()
	_keep_login_chk.name = "KeepLoggedInCheck"
	_keep_login_chk.text = "Manter conta conectada neste aparelho"
	_keep_login_chk.button_pressed = true
	_keep_login_chk.add_theme_font_size_override("font_size", 13)
	_keep_login_chk.add_theme_color_override("font_color", Color("#E2E8F0"))
	vb.add_child(_keep_login_chk)

	# Status
	_status_lbl = Label.new()
	_status_lbl.name = "LoginStatusLabel"
	_status_lbl.text = ""
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.custom_minimum_size = Vector2(0, 20)
	_status_lbl.add_theme_font_size_override("font_size", 13)
	_status_lbl.add_theme_color_override("font_color", Color("#38BDF8"))
	vb.add_child(_status_lbl)

	# Botão principal
	_submit_btn = Button.new()
	_submit_btn.name = "SubmitAuthButton"
	_submit_btn.text = "ENTRAR NA CONTA"
	_submit_btn.custom_minimum_size = Vector2(0, 48)
	_submit_btn.add_theme_font_size_override("font_size", 16)
	_submit_btn.add_theme_color_override("font_color", Color("#071324"))
	var sub_sb := _make_sb(Color("#38BDF8"), Color("#BAE6FD"), 12, 2, 16, 10)
	_submit_btn.add_theme_stylebox_override("normal", sub_sb)
	var sub_hov := sub_sb.duplicate()
	sub_hov.bg_color = Color("#7DD3FC")
	_submit_btn.add_theme_stylebox_override("hover", sub_hov)
	_submit_btn.add_theme_stylebox_override("pressed", sub_hov)
	_submit_btn.pressed.connect(_on_submit_pressed)
	vb.add_child(_submit_btn)

	# Botão Convidado (Offline)
	_guest_btn = Button.new()
	_guest_btn.name = "GuestLoginButton"
	_guest_btn.text = "CONTINUAR COMO CONVIDADO (OFFLINE)"
	_guest_btn.custom_minimum_size = Vector2(0, 42)
	_guest_btn.add_theme_font_size_override("font_size", 13)
	_guest_btn.add_theme_color_override("font_color", Color("#CBD5E1"))
	var g_sb := _make_sb(Color("#132038"), Color("#334155"), 10, 1, 14, 8)
	_guest_btn.add_theme_stylebox_override("normal", g_sb)
	_guest_btn.add_theme_stylebox_override("hover", _make_sb(Color("#1C2F52"), Color("#64748B"), 10, 1, 14, 8))
	_guest_btn.pressed.connect(_on_guest_pressed)
	vb.add_child(_guest_btn)


func _prefill_saved_fields() -> void:
	if GameState == null:
		return
	if GameState.account_username != "":
		_user_input.text = GameState.account_username
	elif GameState.player_name != "" and GameState.player_name != "Você":
		_user_input.text = GameState.player_name
	if GameState.account_id != "":
		_id_preview_lbl.text = "ID: " + GameState.account_id
	else:
		_id_preview_lbl.text = "NOVO ID: NR-XXXX"


func _refresh_mode_ui() -> void:
	var is_login := (_mode == "login")
	var active_sb := _make_sb(Color("#0284C7"), Color("#7DD3FC"), 10, 2, 12, 8)
	var inactive_sb := _make_sb(Color("#101D34"), Color("#334155"), 10, 1, 12, 8)
	_tab_login_btn.add_theme_stylebox_override("normal", active_sb if is_login else inactive_sb)
	_tab_login_btn.add_theme_stylebox_override("hover", active_sb if is_login else inactive_sb)
	_tab_login_btn.add_theme_color_override("font_color", Color.WHITE if is_login else Color("#94A3B8"))
	_tab_register_btn.add_theme_stylebox_override("normal", active_sb if not is_login else inactive_sb)
	_tab_register_btn.add_theme_stylebox_override("hover", active_sb if not is_login else inactive_sb)
	_tab_register_btn.add_theme_color_override("font_color", Color.WHITE if not is_login else Color("#94A3B8"))

	if is_login:
		_subtitle_lbl.text = "Entre na sua conta Neo Royale para sincronizar seu ID NR-XXXX, amigos e rank."
		_submit_btn.text = "ENTRAR NA CONTA"
	else:
		_subtitle_lbl.text = "Crie sua conta agora e receba um ID único permanente (NR-XXXX) para adicionar amigos."
		_submit_btn.text = "CRIAR CONTA E GERAR ID"


func _set_busy(busy: bool, msg: String = "", col: Color = Color("#38BDF8")) -> void:
	_is_busy = busy
	_submit_btn.disabled = busy
	_guest_btn.disabled = busy
	if msg != "":
		_status_lbl.text = msg
		_status_lbl.add_theme_color_override("font_color", col)


func _on_submit_pressed() -> void:
	if _is_busy:
		return
	if SoundManager:
		SoundManager.play_sfx("ui_click")
	var uname := _user_input.text.strip_edges()
	var pwd := _pass_input.text
	if uname.length() < 3:
		_set_busy(false, "Digite um nome de usuário com pelo menos 3 letras.", Color("#F87171"))
		return
	if pwd.length() < 4:
		_set_busy(false, "A senha precisa ter pelo menos 4 caracteres.", Color("#F87171"))
		return
	var keep := _keep_login_chk.button_pressed
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null:
		_set_busy(true, "Conectando ao servidor..." if _mode == "login" else "Criando conta e gerando ID...", Color("#38BDF8"))
		if _mode == "register":
			oc.call("register_account", uname, pwd, keep)
		else:
			oc.call("login_account", uname, pwd, keep)
	else:
		var nid := GameState.generate_account_id() if GameState != null else "NR-1001"
		if GameState != null:
			GameState.set_logged_in_account(uname, nid, "", false, keep)
		_finish_login({"username": uname, "account_id": nid, "offline_fallback": true})


func _on_guest_pressed() -> void:
	if _is_busy:
		return
	if SoundManager:
		SoundManager.play_sfx("ui_click")
	var uname := _user_input.text.strip_edges()
	if uname == "":
		uname = "Jogador"
	var nid := GameState.account_id if (GameState != null and GameState.account_id != "") else (GameState.generate_account_id() if GameState != null else "NR-7K2M")
	if GameState != null:
		GameState.set_logged_in_account(uname, nid, "", true, true)
	_finish_login({"username": uname, "account_id": nid, "guest": true})


func _on_auth_completed(ok: bool, data: Dictionary, error_msg: String) -> void:
	if not is_inside_tree():
		return
	if ok:
		_finish_login(data)
	else:
		_set_busy(false, error_msg if error_msg != "" else "Falha ao autenticar.", Color("#F87171"))


func _finish_login(data: Dictionary) -> void:
	_is_busy = false
	var acc_id := str(data.get("account_id", GameState.account_id if GameState != null else "NR-XXXX"))
	_id_preview_lbl.text = "ID: " + acc_id
	if bool(data.get("offline_fallback", false)):
		_set_busy(false, "Conta salva localmente! Seu ID: %s (sincroniza ao conectar)" % acc_id, Color("#4ADE80"))
	else:
		_set_busy(false, "Bem-vindo! Seu ID permanente: %s" % acc_id, Color("#4ADE80"))
	login_completed.emit(data)
	queue_free()


func configure_qa_preview(mode_name: String = "register") -> void:
	_mode = mode_name
	_refresh_mode_ui()
	_user_input.text = "Matheus_NOVA"
	_pass_input.text = "••••••••"
	_id_preview_lbl.text = "ID: NR-7K2M"
	_status_lbl.text = "Sua conta e ID NR-7K2M ficam salvos neste aparelho."
	_status_lbl.add_theme_color_override("font_color", Color("#4ADE80"))
