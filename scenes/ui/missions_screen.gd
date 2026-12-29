extends Control
## Tela de Missões do Neo Royale — Diárias persistentes (InventoryManager) + Semanais/Temporada.

signal closed

const BG_DARK := Color(0.043, 0.086, 0.141, 0.96)
const CARD_DARK := Color(0.067, 0.133, 0.212, 0.97)
const BORDER_SUBTLE := Color("#1E3A54")
const CYAN := Color("#16D3C9")
const CYAN_BRIGHT := Color("#46F4EA")
const ORANGE := Color("#F97316")
const GOLD := Color("#FFD86B")
const TEXT_MAIN := Color("#F1F5F9")
const TEXT_MUTED := Color("#94A3B8")

var current_tab: String = "daily"
var _tab_buttons: Dictionary = {}
var _list_box: VBoxContainer
var _status_lbl: Label
var _coins_lbl: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.05, 0.10, 0.78)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1020.0, 600.0)
	var p_sb := NeoTheme.make_box(BG_DARK, CYAN, 2, 16, 24, 20)
	p_sb.shadow_color = Color(0.0, 0.05, 0.10, 0.55)
	p_sb.shadow_size = 22
	panel.add_theme_stylebox_override("panel", p_sb)
	center.add_child(panel)

	var main_v := VBoxContainer.new()
	main_v.add_theme_constant_override("separation", 14)
	panel.add_child(main_v)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	main_v.add_child(header)

	var accent := ColorRect.new()
	accent.custom_minimum_size = Vector2(6, 44)
	accent.color = ORANGE
	header.add_child(accent)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)

	var title := Label.new()
	title.text = "MISSÕES DIÁRIAS & DESAFIOS"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", TEXT_MAIN)
	title_box.add_child(title)

	var sub := Label.new()
	sub.text = "Complete objetivos na Ilha Verde e resgate Moedas para a Loja"
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", TEXT_MUTED)
	title_box.add_child(sub)

	var coin_pill := PanelContainer.new()
	coin_pill.add_theme_stylebox_override("panel", NeoTheme.make_box(CARD_DARK, GOLD, 2, 10, 14, 7))
	header.add_child(coin_pill)
	_coins_lbl = Label.new()
	_coins_lbl.add_theme_font_size_override("font_size", 15)
	_coins_lbl.add_theme_color_override("font_color", GOLD)
	coin_pill.add_child(_coins_lbl)

	var close_btn := Button.new()
	close_btn.name = "CloseButton"
	close_btn.text = "✕  FECHAR"
	close_btn.custom_minimum_size = Vector2(115, 40)
	close_btn.add_theme_stylebox_override("normal", NeoTheme.make_box(CARD_DARK, BORDER_SUBTLE, 2, 10, 12, 6))
	close_btn.add_theme_stylebox_override("hover", NeoTheme.make_box(ORANGE, Color.WHITE, 2, 10, 12, 6))
	close_btn.add_theme_color_override("font_color", TEXT_MAIN)
	close_btn.pressed.connect(_on_close_pressed)
	header.add_child(close_btn)

	# Tabs
	var tab_bar := HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 10)
	main_v.add_child(tab_bar)

	for t in [["daily", "MISSÕES DIÁRIAS"], ["weekly", "SEMANAIS"], ["season", "TEMPORADA"]]:
		var btn := Button.new()
		btn.name = "Tab_" + str(t[0])
		btn.text = str(t[1])
		btn.custom_minimum_size = Vector2(170, 38)
		btn.add_theme_font_size_override("font_size", 13)
		var tid: String = str(t[0])
		btn.pressed.connect(func() -> void:
			if SoundManager:
				SoundManager.play_sfx("ui_tab")
			open_tab(tid)
		)
		tab_bar.add_child(btn)
		_tab_buttons[tid] = btn

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_v.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 12)
	scroll.add_child(_list_box)

	var footer := PanelContainer.new()
	footer.add_theme_stylebox_override("panel", NeoTheme.make_box(CARD_DARK, BORDER_SUBTLE, 1, 10, 14, 8))
	main_v.add_child(footer)
	_status_lbl = Label.new()
	_status_lbl.text = "Resgate recompensas concluídas para atualizar suas Moedas instantaneamente!"
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.add_theme_color_override("font_color", CYAN_BRIGHT)
	footer.add_child(_status_lbl)

	var inv_mgr := get_node_or_null("/root/InventoryManager")
	if inv_mgr != null:
		if inv_mgr.has_signal("missions_changed"):
			inv_mgr.missions_changed.connect(_rebuild_list)
		if inv_mgr.has_signal("coins_changed"):
			inv_mgr.coins_changed.connect(func(_c: int) -> void: _refresh_coins())
	if GameState:
		GameState.missions_updated.connect(_rebuild_list)

	_refresh_coins()
	open_tab(current_tab)


func _style_dark_tab(btn: Button, active: bool) -> void:
	if active:
		btn.add_theme_stylebox_override("normal", NeoTheme.make_box(CYAN, CYAN_BRIGHT, 2, 10, 14, 8))
		btn.add_theme_stylebox_override("hover", NeoTheme.make_box(CYAN.lightened(0.1), Color.WHITE, 2, 10, 14, 8))
		btn.add_theme_color_override("font_color", Color("#06131F"))
	else:
		btn.add_theme_stylebox_override("normal", NeoTheme.make_box(CARD_DARK, BORDER_SUBTLE, 1, 10, 14, 8))
		btn.add_theme_stylebox_override("hover", NeoTheme.make_box(CARD_DARK.lightened(0.1), CYAN, 1, 10, 14, 8))
		btn.add_theme_color_override("font_color", TEXT_MAIN)


func _refresh_coins() -> void:
	if _coins_lbl == null:
		return
	var inv_mgr := get_node_or_null("/root/InventoryManager")
	var c: int = int(inv_mgr.coins) if inv_mgr != null else (int(GameState.coins) if GameState else 500)
	_coins_lbl.text = "● %s MOEDAS" % (GameState.format_number(c) if GameState else str(c))


func open_tab(tab_id: String) -> void:
	if not _tab_buttons.has(tab_id):
		tab_id = "daily"
	current_tab = tab_id
	for k in _tab_buttons.keys():
		_style_dark_tab(_tab_buttons[k], k == current_tab)
	_rebuild_list()


func _rebuild_list() -> void:
	if _list_box == null:
		return
	for c in _list_box.get_children():
		c.queue_free()

	var inv_mgr := get_node_or_null("/root/InventoryManager")
	if current_tab == "daily" and inv_mgr != null:
		for raw_m in inv_mgr.daily_missions:
			_list_box.add_child(_create_daily_row(raw_m as Dictionary, inv_mgr))
		return

	if GameState:
		for m in GameState.missions:
			if str(m.get("tab", "")) != current_tab:
				continue
			_list_box.add_child(_create_legacy_row(m))


func _create_daily_row(m: Dictionary, inv_mgr: Node) -> PanelContainer:
	var mid: String = str(m.get("id", ""))
	var prog: int = int(m.get("progress", 0))
	var target: int = maxi(1, int(m.get("target", 1)))
	var reward: int = int(m.get("reward_coins", 150))
	var claimed: bool = bool(m.get("claimed", false))
	var ready_to_claim: bool = prog >= target and not claimed

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override(
		"panel",
		NeoTheme.make_box(CARD_DARK, ORANGE if ready_to_claim else BORDER_SUBTLE, 2, 12, 16, 12)
	)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	card.add_child(h)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	h.add_child(left)

	var title := Label.new()
	title.text = str(m.get("title", ""))
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", TEXT_MAIN)
	left.add_child(title)

	var desc := Label.new()
	desc.text = str(m.get("desc", ""))
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", TEXT_MUTED)
	left.add_child(desc)

	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 10)
	left.add_child(bar_row)

	var pb := ProgressBar.new()
	pb.min_value = 0
	pb.max_value = target
	pb.value = mini(prog, target)
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(300, 14)
	pb.add_theme_stylebox_override("background", NeoTheme.make_box(Color("#091320"), BORDER_SUBTLE, 1, 7, 0, 0))
	pb.add_theme_stylebox_override("fill", NeoTheme.make_box(CYAN if prog >= target else ORANGE, Color.TRANSPARENT, 0, 7, 0, 0))
	bar_row.add_child(pb)

	var prog_lbl := Label.new()
	prog_lbl.text = "%d / %d" % [mini(prog, target), target]
	prog_lbl.add_theme_font_size_override("font_size", 13)
	prog_lbl.add_theme_color_override("font_color", CYAN_BRIGHT)
	bar_row.add_child(prog_lbl)

	var claim_btn := Button.new()
	claim_btn.name = "Claim_" + mid
	claim_btn.custom_minimum_size = Vector2(210, 44)
	claim_btn.add_theme_font_size_override("font_size", 13)
	if claimed:
		claim_btn.text = "✓ RESGATADO"
		claim_btn.disabled = true
		claim_btn.add_theme_stylebox_override("disabled", NeoTheme.make_box(Color("#0C1E2E"), BORDER_SUBTLE, 1, 10, 12, 8))
		claim_btn.add_theme_color_override("font_disabled_color", TEXT_MUTED)
	elif ready_to_claim:
		claim_btn.text = "RESGATAR (+%d Moedas)" % reward
		claim_btn.add_theme_stylebox_override("normal", NeoTheme.make_box(ORANGE, Color("#FDBA74"), 2, 10, 14, 8))
		claim_btn.add_theme_stylebox_override("hover", NeoTheme.make_box(ORANGE.lightened(0.12), Color.WHITE, 2, 10, 14, 8))
		claim_btn.add_theme_color_override("font_color", Color.WHITE)
		claim_btn.pressed.connect(func() -> void:
			if SoundManager:
				SoundManager.play_sfx("ui_click")
			var res: Dictionary = inv_mgr.call("claim_daily_mission", mid)
			_status_lbl.text = str(res.get("msg", ""))
			_refresh_coins()
			_rebuild_list()
		)
	else:
		claim_btn.text = "+%d Moedas" % reward
		claim_btn.disabled = true
		claim_btn.add_theme_stylebox_override("disabled", NeoTheme.make_box(Color("#0C1A2A"), BORDER_SUBTLE, 1, 10, 12, 8))
		claim_btn.add_theme_color_override("font_disabled_color", GOLD)
	h.add_child(claim_btn)
	return card


func _create_legacy_row(m: Dictionary) -> PanelContainer:
	var mid: String = str(m.get("id", ""))
	var prog: int = int(m.get("progress", 0))
	var target: int = maxi(1, int(m.get("target", 1)))
	var claimed: bool = bool(m.get("claimed", false))
	var ready_to_claim: bool = prog >= target and not claimed

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", NeoTheme.make_box(CARD_DARK, CYAN if ready_to_claim else BORDER_SUBTLE, 2, 12, 16, 12))

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	card.add_child(h)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	h.add_child(left)

	var title := Label.new()
	title.text = str(m.get("title", ""))
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", TEXT_MAIN)
	left.add_child(title)

	var desc := Label.new()
	desc.text = "%s (%d/%d)" % [str(m.get("desc", "")), mini(prog, target), target]
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", TEXT_MUTED)
	left.add_child(desc)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(180, 40)
	if claimed:
		btn.text = "✓ RESGATADO"
		btn.disabled = true
	elif ready_to_claim:
		btn.text = "RESGATAR"
		NeoTheme.style_primary_button(btn, CYAN)
		btn.pressed.connect(func() -> void:
			if GameState.claim_mission(mid):
				_status_lbl.text = "Recompensa resgatada!"
				_rebuild_list()
		)
	else:
		btn.text = "EM ANDAMENTO"
		btn.disabled = true
	h.add_child(btn)
	return card


func _on_close_pressed() -> void:
	if SoundManager:
		SoundManager.play_sfx("ui_click")
	closed.emit()
	queue_free()
