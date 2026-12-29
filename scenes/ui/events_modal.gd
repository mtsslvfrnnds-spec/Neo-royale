extends Control
## Modal de Eventos ativos e Bônus de Login Diário da Temporada 05.

signal closed

var _list_box: VBoxContainer
var _daily_btn: Button
var _status_lbl: Label


func _ready() -> void:
	var shell := NeoTheme.create_screen_shell(
		self,
		"EVENTOS",
		"Recompensas diárias e desafios especiais da Temporada 05",
		_on_close_pressed
	)
	_status_lbl = shell["status"]
	var body: VBoxContainer = shell["body"]

	# Daily Login Bonus banner
	var daily_panel := PanelContainer.new()
	daily_panel.add_theme_stylebox_override("panel", NeoTheme.make_box(Color("#FFF5F9"), NeoTheme.PINK_ACCENT, 2, 12, 16, 14))
	body.add_child(daily_panel)

	var dh := HBoxContainer.new()
	dh.add_theme_constant_override("separation", 14)
	daily_panel.add_child(dh)

	var dv := VBoxContainer.new()
	dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dh.add_child(dv)

	var dt := Label.new()
	dt.text = "BÔNUS DE LOGIN DIÁRIO — DIA %d / 7" % (GameState.daily_login_day if GameState else 3)
	dt.add_theme_font_size_override("font_size", 17)
	dt.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
	dv.add_child(dt)

	var dd := Label.new()
	dd.text = "Recompensa de hoje: +300 Moedas e +15 Gemas!"
	dd.add_theme_font_size_override("font_size", 13)
	dd.add_theme_color_override("font_color", NeoTheme.PINK_ACCENT)
	dv.add_child(dd)

	_daily_btn = Button.new()
	_daily_btn.name = "ClaimDailyLoginButton"
	_daily_btn.custom_minimum_size = Vector2(180, 42)
	_daily_btn.pressed.connect(_on_claim_daily)
	dh.add_child(_daily_btn)

	# Active events list
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_list_box)

	if GameState:
		GameState.events_updated.connect(_rebuild)

	_rebuild()


func _rebuild() -> void:
	if not GameState:
		return
	if GameState.daily_login_claimed:
		_daily_btn.text = "✓ RESGATADO HOJE"
		_daily_btn.disabled = true
		NeoTheme.style_secondary_button(_daily_btn)
	else:
		_daily_btn.text = "RESGATAR BÔNUS"
		_daily_btn.disabled = false
		NeoTheme.style_primary_button(_daily_btn, NeoTheme.PINK_ACCENT)

	for c in _list_box.get_children():
		c.queue_free()

	for ev in GameState.events_list:
		var eid: String = str(ev["id"])
		var claimed: bool = bool(ev["claimed"])
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", NeoTheme.make_box(NeoTheme.WHITE_CARD, NeoTheme.CYAN_PRIMARY, 2, 12, 16, 12))
		_list_box.add_child(card)

		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		card.add_child(h)

		var lv := VBoxContainer.new()
		lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lv.add_theme_constant_override("separation", 4)
		h.add_child(lv)

		var top := Label.new()
		top.text = "[%s]  %s  •  %s" % [str(ev["badge"]), str(ev["title"]), str(ev["ends"])]
		top.add_theme_font_size_override("font_size", 16)
		top.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
		lv.add_child(top)

		var desc := Label.new()
		desc.text = str(ev["desc"])
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 13)
		desc.add_theme_color_override("font_color", NeoTheme.SLATE_MUTED)
		lv.add_child(desc)

		var btn := Button.new()
		btn.name = "EventClaim_" + eid
		btn.custom_minimum_size = Vector2(160, 40)
		if claimed:
			btn.text = "✓ RESGATADO"
			btn.disabled = true
			NeoTheme.style_secondary_button(btn)
		else:
			btn.text = "+%d MOEDAS" % int(ev["reward_coins"])
			NeoTheme.style_primary_button(btn)
			btn.pressed.connect(func() -> void:
				SoundManager.play_sfx("ui_click")
				if GameState.claim_event_reward(eid):
					_status_lbl.text = "Recompensa do evento resgatada (+%d Moedas)!" % int(ev["reward_coins"])
					_rebuild()
			)
		h.add_child(btn)


func _on_claim_daily() -> void:
	SoundManager.play_sfx("ui_click")
	if GameState.claim_daily_login():
		_status_lbl.text = "Bônus de Login Diário resgatado: +300 Moedas e +15 Gemas!"
		_rebuild()


func _on_close_pressed() -> void:
	SoundManager.play_sfx("ui_click")
	closed.emit()
	queue_free()
