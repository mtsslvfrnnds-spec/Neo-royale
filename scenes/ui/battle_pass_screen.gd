extends Control
## Tela do Passe de Batalha — Temporada 05 (Níveis 1 a 20, Trilhas GRÁTIS e PREMIUM) em Sci-Fi Glassmorphism.

signal closed

var _track_box: HBoxContainer
var _status_lbl: Label
var _xp_bar: ProgressBar
var _lvl_lbl: Label
var _prem_btn: Button


func _ready() -> void:
	var shell := NeoUITheme.create_glass_shell(
		self,
		"PASSE DE BATALHA — TEMPORADA 05 (NÍVEIS 1–20)",
		"Ganhe XP na Ilha Verde e desbloqueie Moedas, Gemas, Skins de Jetpack e Emblemas",
		_on_close_pressed,
		NeoUITheme.CYAN_BRIGHT,
		Vector2(1100.0, 635.0)
	)
	_status_lbl = shell["status"]
	var header_extra: HBoxContainer = shell["header_extra"]
	var body: VBoxContainer = shell["body"]

	_prem_btn = Button.new()
	_prem_btn.name = "UnlockPremiumButton"
	_prem_btn.custom_minimum_size = Vector2(236, 40)
	_prem_btn.add_theme_font_size_override("font_size", 13)
	_prem_btn.pressed.connect(_on_unlock_premium)
	header_extra.add_child(_prem_btn)

	# Progress summary glass bar
	var prog_panel := PanelContainer.new()
	prog_panel.add_theme_stylebox_override("panel", NeoUITheme.make_box(NeoUITheme.PANEL_INNER, NeoUITheme.CYAN_BRIGHT, 1, 12, 16, 12))
	body.add_child(prog_panel)

	var pv := HBoxContainer.new()
	pv.add_theme_constant_override("separation", 16)
	prog_panel.add_child(pv)

	_lvl_lbl = Label.new()
	_lvl_lbl.add_theme_font_size_override("font_size", 15)
	_lvl_lbl.add_theme_color_override("font_color", NeoUITheme.TEXT_PRIMARY)
	pv.add_child(_lvl_lbl)

	_xp_bar = ProgressBar.new()
	_xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_xp_bar.custom_minimum_size = Vector2(0, 20)
	var bg_sb := NeoUITheme.make_box(Color(0.04, 0.08, 0.14, 0.95), Color(0.20, 0.36, 0.55, 0.7), 1, 8, 0, 0)
	var fill_sb := NeoUITheme.make_box(NeoUITheme.CYAN_PRIMARY, NeoUITheme.CYAN_BRIGHT, 1, 8, 0, 0)
	_xp_bar.add_theme_stylebox_override("background", bg_sb)
	_xp_bar.add_theme_stylebox_override("fill", fill_sb)
	_xp_bar.add_theme_color_override("font_color", Color.WHITE)
	pv.add_child(_xp_bar)

	# Horizontal scrollable track
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)

	_track_box = HBoxContainer.new()
	_track_box.add_theme_constant_override("separation", 14)
	scroll.add_child(_track_box)

	_rebuild_track()


func _rebuild_track() -> void:
	var max_lvl := GameState.battle_pass_tiers.size()
	var claimable := GameState.get_claimable_bp_count()
	_lvl_lbl.text = "NÍVEL %d / %d  •  XP %d/%d  •  %d PARA RESGATAR" % [
		GameState.battle_pass_level, max_lvl, GameState.battle_pass_xp, GameState.battle_pass_xp_max, claimable
	]
	_xp_bar.max_value = GameState.battle_pass_xp_max
	_xp_bar.value = GameState.battle_pass_xp

	if GameState.battle_pass_premium:
		_prem_btn.text = "★  PASSE PREMIUM ATIVO"
		_prem_btn.disabled = true
		NeoUITheme.style_emerald_btn(_prem_btn)
	else:
		_prem_btn.text = "★  ATIVAR PREMIUM (150 GEMAS)"
		_prem_btn.disabled = false
		NeoUITheme.style_gold_btn(_prem_btn)

	for child in _track_box.get_children():
		child.queue_free()

	for tier in GameState.battle_pass_tiers:
		var lvl: int = int(tier["level"])
		var unlocked: bool = lvl <= GameState.battle_pass_level

		var col := VBoxContainer.new()
		col.custom_minimum_size = Vector2(188, 0)
		col.add_theme_constant_override("separation", 10)
		_track_box.add_child(col)

		# Level pill
		var lvl_pill := PanelContainer.new()
		lvl_pill.add_theme_stylebox_override("panel", NeoUITheme.make_box(
			Color(0.05, 0.34, 0.52, 0.96) if unlocked else Color(0.10, 0.15, 0.23, 0.90),
			NeoUITheme.CYAN_BRIGHT if unlocked else NeoUITheme.BORDER_SUBTLE,
			2 if unlocked else 1, 8, 8, 6
		))
		col.add_child(lvl_pill)
		var ll := Label.new()
		ll.text = "NÍVEL %02d  %s" % [lvl, "✓" if unlocked else "🔒"]
		ll.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ll.add_theme_font_size_override("font_size", 13)
		ll.add_theme_color_override("font_color", Color.WHITE if unlocked else NeoUITheme.TEXT_MUTED)
		lvl_pill.add_child(ll)

		# Free reward card
		col.add_child(_build_reward_card(lvl, false, str(tier.get("free_name", tier.get("free_label", ""))), bool(tier["free_claimed"]), unlocked))
		# Premium reward card
		col.add_child(_build_reward_card(lvl, true, str(tier.get("prem_name", tier.get("prem_label", ""))), bool(tier["prem_claimed"]), unlocked))


func _build_reward_card(lvl: int, is_premium: bool, reward_text: String, claimed: bool, unlocked: bool) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(188, 170)
	var rarity_key := "lendario" if (is_premium and (reward_text.contains("Apex") or reward_text.contains("Jetpack") or lvl >= 15)) else ("epico" if is_premium else "raro")
	var accent := NeoUITheme.GOLD if is_premium else NeoUITheme.CYAN_BRIGHT
	var bg := Color(0.15, 0.11, 0.05, 0.95) if is_premium else Color(0.06, 0.13, 0.23, 0.95)
	if claimed:
		bg = Color(0.05, 0.18, 0.15, 0.92)
		accent = NeoUITheme.EMERALD
	var sb := NeoUITheme.make_box(bg, accent if unlocked else NeoUITheme.BORDER_SUBTLE, 2 if unlocked else 1, 12, 12, 10)
	sb.border_width_top = 4
	card.add_theme_stylebox_override("panel", sb)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)

	var top := HBoxContainer.new()
	vb.add_child(top)
	var tag := Label.new()
	tag.text = "PREMIUM ★" if is_premium else "GRÁTIS"
	tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tag.add_theme_font_size_override("font_size", 11)
	tag.add_theme_color_override("font_color", NeoUITheme.GOLD if is_premium else NeoUITheme.CYAN_BRIGHT)
	top.add_child(tag)
	top.add_child(NeoUITheme.make_rarity_badge(rarity_key))

	var lbl := Label.new()
	lbl.text = reward_text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", NeoUITheme.TEXT_PRIMARY)
	vb.add_child(lbl)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 34)
	btn.add_theme_font_size_override("font_size", 11)
	if claimed:
		btn.text = "✓ RESGATADO"
		btn.disabled = true
		NeoUITheme.style_emerald_btn(btn)
	elif is_premium and not GameState.battle_pass_premium:
		btn.text = "🔒 REQUER PREMIUM"
		btn.disabled = true
		NeoUITheme.style_ghost_btn(btn)
	elif not unlocked:
		btn.text = "NÍVEL %d" % lvl
		btn.disabled = true
		NeoUITheme.style_ghost_btn(btn)
	else:
		btn.text = "RESGATAR"
		if is_premium:
			NeoUITheme.style_gold_btn(btn)
		else:
			NeoUITheme.style_cyan_btn(btn)
		btn.pressed.connect(func() -> void:
			var res: Variant = GameState.claim_bp_reward(lvl - 1, is_premium)
			if typeof(res) == TYPE_DICTIONARY:
				_status_lbl.text = str((res as Dictionary).get("msg", "Recompensa resgatada!"))
			else:
				_status_lbl.text = "✓ Recompensa do Nível %d resgatada!" % lvl if bool(res) else "⚠ Não foi possível resgatar."
			var sm := get_node_or_null("/root/SoundManager")
			if sm != null and sm.has_method("play_sfx"):
				sm.call("play_sfx", "ui_confirm")
			_rebuild_track()
		)
	vb.add_child(btn)
	return card


func _on_unlock_premium() -> void:
	var ok: bool = GameState.unlock_bp_premium()
	_status_lbl.text = "★ Passe Premium Temporada 05 ativado!" if ok else "⚠ Gemas insuficientes (150 Gemas necessárias)."
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play_sfx"):
		sm.call("play_sfx", "ui_confirm" if ok else "ui_click")
	_rebuild_track()


func _on_close_pressed() -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play_sfx"):
		sm.call("play_sfx", "ui_click")
	closed.emit()
	queue_free()
