extends Control
## Seletor de Modo & Mapa — Ranqueada Clássica (Solo/Duo/Squad), Salas Personalizadas, Campo de Treino e Torneios.

signal closed

var _selected_mode_id: String = "ranked"
var _selected_team: String = "4 TPP"
var _selected_map: String = "Ilha Verde"
var _mode_btns: Dictionary = {}
var _team_btns: Dictionary = {}
var _detail_box: VBoxContainer
var _status_lbl: Label


func _ready() -> void:
	if GameState:
		_selected_mode_id = GameState.selected_mode_id
		_selected_team = GameState.team_size
		_selected_map = GameState.selected_map

	var shell := NeoTheme.create_screen_shell(
		self,
		"SELEÇÃO DE MODO & MAPA",
		"Escolha o modo de batalha, tamanho da equipe ou entre em uma Sala Personalizada",
		_on_close_pressed
	)
	_status_lbl = shell["status"]
	var body: VBoxContainer = shell["body"]

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 10)
	body.add_child(mode_row)

	var modes := [
		["ranked", "RANQUEADA CLÁSSICA"],
		["custom", "SALAS PERSONALIZADAS"],
		["training", "CAMPO DE TREINO"],
		["tournament", "TORNEIOS"],
	]
	for m in modes:
		var btn := Button.new()
		btn.name = "Mode_" + str(m[0])
		btn.text = str(m[1])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 44)
		btn.add_theme_font_size_override("font_size", 13)
		var mid := str(m[0])
		btn.pressed.connect(func() -> void:
			if SoundManager:
				SoundManager.play_sfx("ui_tab")
			_select_mode(mid)
		)
		mode_row.add_child(btn)
		_mode_btns[mid] = btn

	# Team size row (Solo / Duo / Squad)
	var team_row := HBoxContainer.new()
	team_row.add_theme_constant_override("separation", 10)
	body.add_child(team_row)

	var tl := Label.new()
	tl.text = "EQUIPE:"
	tl.add_theme_font_size_override("font_size", 13)
	tl.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
	team_row.add_child(tl)

	for ts in [["1 TPP", "SOLO (1 TPP)"], ["2 TPP", "DUO (2 TPP)"], ["4 TPP", "SQUAD (4 TPP)"]]:
		var tb := Button.new()
		tb.text = str(ts[1])
		tb.custom_minimum_size = Vector2(140, 34)
		var tval := str(ts[0])
		tb.pressed.connect(func() -> void:
			_selected_team = tval
			_refresh_team_buttons()
		)
		team_row.add_child(tb)
		_team_btns[tval] = tb

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)

	_detail_box = VBoxContainer.new()
	_detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_detail_box)

	var confirm_btn := Button.new()
	confirm_btn.name = "ConfirmModeButton"
	confirm_btn.text = "✓  CONFIRMAR MODO SELECIONADO"
	confirm_btn.custom_minimum_size = Vector2(0, 46)
	confirm_btn.add_theme_font_size_override("font_size", 15)
	NeoTheme.style_primary_button(confirm_btn, NeoTheme.CYAN_PRIMARY)
	confirm_btn.pressed.connect(_on_confirm_pressed)
	body.add_child(confirm_btn)

	_refresh_team_buttons()
	_select_mode(_selected_mode_id if _mode_btns.has(_selected_mode_id) else "ranked")


func _refresh_team_buttons() -> void:
	for k in _team_btns.keys():
		NeoTheme.style_tab_button(_team_btns[k], k == _selected_team)


func _select_mode(mode_id: String) -> void:
	_selected_mode_id = mode_id
	for k in _mode_btns.keys():
		NeoTheme.style_tab_button(_mode_btns[k], k == _selected_mode_id)
	_rebuild_details()


func _rebuild_details() -> void:
	for ch in _detail_box.get_children():
		ch.queue_free()

	if _selected_mode_id == "ranked":
		_add_info_card(
			"ILHA VERDE — RANQUEADA CLÁSSICA (40 JOGADORES)",
			"Drop Ship, Zona Segura de 8 fases, 12 POIs táticos, Loot Crate v2, bots competitivos e progressão real de Patente (Bronze → Apex) + Moedas + XP do Passe."
		)
	elif _selected_mode_id == "training":
		_add_info_card(
			"CAMPO DE TREINO — PRÁTICA RÁPIDA NA ILHA VERDE",
			"Treine mira, recuo das 5 armas (AR-24, Viper-9, Titan-12, Nova-X, Pulse-P1), Slide tático e manobras aéreas de Jetpack sem risco de perder RP."
		)
	elif _selected_mode_id == "custom":
		_build_custom_rooms_ui()
	elif _selected_mode_id == "tournament":
		_build_tournaments_ui()


func _add_info_card(title: String, desc: String) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", NeoTheme.make_box(NeoTheme.ICE_BG, NeoTheme.CYAN_PRIMARY, 2, 12, 16, 14))
	_detail_box.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 16)
	t.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
	v.add_child(t)
	var d := Label.new()
	d.text = desc
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.add_theme_font_size_override("font_size", 13)
	d.add_theme_color_override("font_color", NeoTheme.SLATE_MUTED)
	v.add_child(d)


func _build_custom_rooms_ui() -> void:
	var mp_btn := Button.new()
	mp_btn.text = "🌐  ABRIR SALAS MULTIPLAYER ONLINE (JOGAR COM PRIMOS)"
	mp_btn.custom_minimum_size = Vector2(0, 48)
	mp_btn.add_theme_font_size_override("font_size", 14)
	NeoUITheme.style_gold_btn(mp_btn)
	mp_btn.pressed.connect(func() -> void:
		var lobby := get_tree().current_scene
		if lobby != null and lobby.has_method("open_scene"):
			lobby.call_deferred("open_scene", "rooms")
			_on_close_pressed()
	)
	_detail_box.add_child(mp_btn)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", NeoTheme.make_box(NeoTheme.WHITE_CARD, NeoTheme.CYAN_PRIMARY, 1, 12, 14, 12))
	_detail_box.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)

	var code_in := LineEdit.new()
	code_in.placeholder_text = "Código da sala (6 letras, ex: NEO84X)"
	code_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_in.custom_minimum_size = Vector2(0, 38)
	h.add_child(code_in)

	var join_btn := Button.new()
	join_btn.text = "ENTRAR POR CÓDIGO"
	join_btn.custom_minimum_size = Vector2(165, 38)
	NeoTheme.style_primary_button(join_btn, NeoTheme.CYAN_PRIMARY)
	join_btn.pressed.connect(func() -> void:
		var res := GameState.join_custom_room(code_in.text)
		_status_lbl.text = str(res["msg"])
	)
	h.add_child(join_btn)

	var create_btn := Button.new()
	create_btn.text = "+ CRIAR NOVA SALA"
	create_btn.custom_minimum_size = Vector2(160, 38)
	NeoTheme.style_secondary_button(create_btn)
	create_btn.pressed.connect(func() -> void:
		var code := GameState.create_custom_room("Sala de %s" % GameState.player_name, false)
		_status_lbl.text = "Sala criada! Código para compartilhar: %s" % code
		_rebuild_details()
	)
	h.add_child(create_btn)

	for r in GameState.custom_rooms:
		var rl := Label.new()
		rl.text = "• [%s] %s — Host: %s (%d/%d)" % [str(r["code"]), str(r["name"]), str(r["host"]), int(r["players"]), int(r["max_players"])]
		rl.add_theme_font_size_override("font_size", 12)
		rl.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
		v.add_child(rl)


func _build_tournaments_ui() -> void:
	for t in GameState.tournaments:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", NeoTheme.make_box(NeoTheme.WHITE_CARD, Color("#F59E0B"), 1, 10, 14, 10))
		_detail_box.add_child(p)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		p.add_child(h)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		var l1 := Label.new()
		l1.text = "%s  •  %s" % [str(t["name"]), str(t["date"])]
		l1.add_theme_font_size_override("font_size", 14)
		l1.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
		v.add_child(l1)
		var l2 := Label.new()
		l2.text = "Prêmio: %s  (%s)" % [str(t["prize"]), str(t["slots"])]
		l2.add_theme_font_size_override("font_size", 12)
		l2.add_theme_color_override("font_color", NeoTheme.SLATE_MUTED)
		v.add_child(l2)
		var reg_btn := Button.new()
		var is_reg := bool(t["registered"])
		reg_btn.text = "✓ INSCRITO" if is_reg else "INSCREVER-SE"
		reg_btn.disabled = is_reg
		reg_btn.custom_minimum_size = Vector2(130, 36)
		var tid := str(t["id"])
		reg_btn.pressed.connect(func() -> void:
			if GameState.register_tournament(tid):
				_status_lbl.text = "Inscrição confirmada em %s!" % str(t["name"])
				_rebuild_details()
		)
		h.add_child(reg_btn)


func _on_confirm_pressed() -> void:
	var labels := {
		"ranked": "MODO CLÁSSICO - RANQUEADA",
		"custom": "SALA PERSONALIZADA",
		"training": "CAMPO DE TREINO",
		"tournament": "TORNEIO - CAMPEONATO",
	}
	var label := str(labels.get(_selected_mode_id, "MODO CLÁSSICO - RANQUEADA"))
	GameState.set_game_mode(_selected_mode_id, label, _selected_team, _selected_map)
	if SoundManager:
		SoundManager.play_sfx("ui_click")
	_on_close_pressed()


func _on_close_pressed() -> void:
	closed.emit()
	queue_free()
