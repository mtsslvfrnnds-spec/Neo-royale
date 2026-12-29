extends Control
## Central Ranqueada do Neo Royale (Temporada 05).
## Exibe patente atual, escudo de proteção, escada das 7 patentes com recompensas resgatáveis,
## regras oficiais de pontuação e histórico/estatísticas da temporada.

signal closed

var _active_tab: String = "ladder"
var _tab_btns: Dictionary = {}
var _online_leaderboard: Array = []
var _leaderboard_online: bool = false
var _leaderboard_loading: bool = false
var _content_host: Control
var _toast_lbl: Label

# Header dynamic refs
var _emblem_holder: Control
var _tier_title_lbl: Label
var _pts_progress_lbl: Label
var _progress_bar: ProgressBar
var _shield_panel: PanelContainer
var _shield_lbl: Label


func _ready() -> void:
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null and oc.has_signal("leaderboard_loaded") and not oc.leaderboard_loaded.is_connected(_on_leaderboard_loaded):
		oc.leaderboard_loaded.connect(_on_leaderboard_loaded)
	_build_ui()
	if RankSystem and RankSystem.has_signal("ranked_updated"):
		RankSystem.ranked_updated.connect(_refresh_all)
	if GameState and GameState.has_signal("profile_updated"):
		GameState.profile_updated.connect(_refresh_all)
	_refresh_all()


func _exit_tree() -> void:
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null and oc.has_signal("leaderboard_loaded") and oc.leaderboard_loaded.is_connected(_on_leaderboard_loaded):
		oc.leaderboard_loaded.disconnect(_on_leaderboard_loaded)


func open_tab(tab_name: String) -> void:
	if tab_name in ["ladder", "global", "rules", "history"]:
		_active_tab = tab_name
	else:
		_active_tab = "ladder"
	if _content_host != null:
		_refresh_all()


func _close() -> void:
	if SoundManager:
		SoundManager.play_sfx("ui_click")
	closed.emit()
	queue_free()


func _build_ui() -> void:
	# Backdrop
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.08, 0.14, 0.80)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var frame := PanelContainer.new()
	frame.name = "RankedFrame"
	frame.custom_minimum_size = Vector2(1100, 646)
	frame.add_theme_stylebox_override("panel", NeoTheme.make_box(NeoTheme.WHITE_PANEL, NeoTheme.CYAN_PRIMARY, 2, 16, 20, 16))
	center.add_child(frame)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	frame.add_child(root_v)

	# ── HEADER BANNER ──
	var header := PanelContainer.new()
	header.name = "HeaderBanner"
	header.add_theme_stylebox_override("panel", NeoTheme.make_box(NeoTheme.SLATE_DARK, NeoTheme.CYAN_BRIGHT, 2, 12, 16, 12))
	root_v.add_child(header)

	var hh := HBoxContainer.new()
	hh.add_theme_constant_override("separation", 16)
	header.add_child(hh)

	_emblem_holder = Control.new()
	_emblem_holder.custom_minimum_size = Vector2(68, 68)
	hh.add_child(_emblem_holder)

	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	hv.add_theme_constant_override("separation", 4)
	hh.add_child(hv)

	var season_lbl := Label.new()
	season_lbl.text = "CENTRAL RANQUEADA  •  TEMPORADA 05 — ILHA VERDE"
	season_lbl.add_theme_font_size_override("font_size", 11)
	season_lbl.add_theme_color_override("font_color", NeoTheme.CYAN_BRIGHT)
	hv.add_child(season_lbl)

	_tier_title_lbl = Label.new()
	_tier_title_lbl.text = "OURO  •  285 PTS"
	_tier_title_lbl.add_theme_font_size_override("font_size", 24)
	_tier_title_lbl.add_theme_color_override("font_color", NeoTheme.GOLD_ACCENT)
	hv.add_child(_tier_title_lbl)

	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 10)
	hv.add_child(bar_row)

	_progress_bar = ProgressBar.new()
	_progress_bar.custom_minimum_size = Vector2(320, 12)
	_progress_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_progress_bar.show_percentage = false
	_progress_bar.max_value = 100.0
	_progress_bar.add_theme_stylebox_override("background", NeoTheme.make_box(Color(0.12, 0.24, 0.34, 1.0), Color(0, 0, 0, 0), 0, 6, 0, 0))
	_progress_bar.add_theme_stylebox_override("fill", NeoTheme.make_box(NeoTheme.GOLD_ACCENT, Color(0, 0, 0, 0), 0, 6, 0, 0))
	bar_row.add_child(_progress_bar)

	_pts_progress_lbl = Label.new()
	_pts_progress_lbl.text = "285 / 400 PTS"
	_pts_progress_lbl.add_theme_font_size_override("font_size", 12)
	_pts_progress_lbl.add_theme_color_override("font_color", Color("#CBD5E1"))
	bar_row.add_child(_pts_progress_lbl)

	# Right side of header: Protection Shield pill + Close button
	var right_v := VBoxContainer.new()
	right_v.alignment = BoxContainer.ALIGNMENT_CENTER
	right_v.add_theme_constant_override("separation", 8)
	hh.add_child(right_v)

	var top_right_h := HBoxContainer.new()
	top_right_h.alignment = BoxContainer.ALIGNMENT_END
	top_right_h.add_theme_constant_override("separation", 8)
	right_v.add_child(top_right_h)

	_shield_panel = PanelContainer.new()
	_shield_panel.add_theme_stylebox_override("panel", NeoTheme.make_box(Color("#123C34"), NeoTheme.GREEN_OK, 2, 8, 10, 5))
	top_right_h.add_child(_shield_panel)

	_shield_lbl = Label.new()
	_shield_lbl.text = "❖ ESCUDO DE PROTEÇÃO: ATIVO (1)"
	_shield_lbl.add_theme_font_size_override("font_size", 12)
	_shield_lbl.add_theme_color_override("font_color", Color("#6EE7B7"))
	_shield_panel.add_child(_shield_lbl)

	var close_btn := Button.new()
	close_btn.name = "CloseButton"
	close_btn.text = "✕ Fechar"
	close_btn.custom_minimum_size = Vector2(96, 34)
	NeoTheme.style_close_button(close_btn)
	close_btn.pressed.connect(_close)
	top_right_h.add_child(close_btn)

	# ── TAB BAR + TOAST ──
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 10)
	root_v.add_child(tab_row)

	var tabs := [
		["ladder", "🏆  Patentes"],
		["global", "🌐  Ranking Global"],
		["rules", "📋  Regras PTS"],
		["history", "📊  Histórico"],
	]
	for t in tabs:
		var key: String = str(t[0])
		var b := Button.new()
		b.name = "Tab_" + key
		b.text = str(t[1])
		b.custom_minimum_size = Vector2(168, 36)
		b.add_theme_font_size_override("font_size", 13)
		b.pressed.connect(func() -> void:
			if SoundManager:
				SoundManager.play_sfx("ui_tab")
			_active_tab = key
			if key == "global":
				_request_global_leaderboard()
			_refresh_all()
		)
		tab_row.add_child(b)
		_tab_btns[key] = b

	_toast_lbl = Label.new()
	_toast_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_toast_lbl.add_theme_font_size_override("font_size", 12)
	_toast_lbl.add_theme_color_override("font_color", NeoTheme.GREEN_OK)
	_toast_lbl.text = ""
	tab_row.add_child(_toast_lbl)

	# ── CONTENT HOST ──
	_content_host = Control.new()
	_content_host.name = "ContentHost"
	_content_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_v.add_child(_content_host)


func _refresh_all() -> void:
	_refresh_header()
	for k in _tab_btns.keys():
		NeoTheme.style_tab_button(_tab_btns[k], str(k) == _active_tab)

	for ch in _content_host.get_children():
		ch.queue_free()

	match _active_tab:
		"ladder":
			_build_ladder_tab()
		"global":
			_build_global_tab()
		"rules":
			_build_rules_tab()
		"history":
			_build_history_tab()


func _refresh_header() -> void:
	var pts := int(GameState.rank_points) if GameState else 285
	var tier := RankSystem.get_tier(pts)
	var tier_id := str(tier["id"])
	var tier_color: Color = tier["color"]
	var max_pts := int(tier["max_pts"])
	var next_idx := mini(RankSystem.get_tier_index(pts) + 1, RankSystem.TIERS.size() - 1)
	var next_name := str(RankSystem.TIERS[next_idx]["name"])

	_tier_title_lbl.text = "%s  •  %d PTS" % [str(tier["name"]).to_upper(), pts]
	_tier_title_lbl.add_theme_color_override("font_color", tier_color)

	var prog := RankSystem.get_progress_to_next(pts) * 100.0
	_progress_bar.value = prog
	_progress_bar.add_theme_stylebox_override("fill", NeoTheme.make_box(tier_color, Color(0, 0, 0, 0), 0, 6, 0, 0))
	if max_pts < 0:
		_pts_progress_lbl.text = "Patente Máxima • Ranking Global Apex ∞"
	else:
		var rem := maxi(0, max_pts - pts)
		_pts_progress_lbl.text = "%d / %d PTS  •  Faltam %d PTS para %s" % [pts, max_pts, rem, next_name]

	for ch in _emblem_holder.get_children():
		ch.queue_free()
	var badge := _make_rank_badge(tier, 64)
	_emblem_holder.add_child(badge)

	var shields := int(RankSystem.demotion_shields)
	if shields > 0:
		_shield_panel.add_theme_stylebox_override("panel", NeoTheme.make_box(Color("#123C34"), NeoTheme.GREEN_OK, 2, 8, 10, 5))
		_shield_lbl.text = "❖ ESCUDO DE PROTEÇÃO: ATIVO (%d)" % shields
		_shield_lbl.add_theme_color_override("font_color", Color("#6EE7B7"))
	else:
		_shield_panel.add_theme_stylebox_override("panel", NeoTheme.make_box(Color("#3B2614"), Color("#F59E0B"), 2, 8, 10, 5))
		_shield_lbl.text = "❖ ESCUDO DE PROTEÇÃO: ESGOTADO"
		_shield_lbl.add_theme_color_override("font_color", Color("#FCD34D"))


func _make_rank_badge(tier: Dictionary, px_size: int) -> Control:
	var tier_id := str(tier["id"])
	var tier_color: Color = tier["color"]
	var tex := RankSystem.get_tier_badge_texture(tier_id)
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.custom_minimum_size = Vector2(px_size, px_size)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		return tr

	# Clean fallback emblem when PNG asset is not yet imported
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(px_size, px_size)
	p.add_theme_stylebox_override(
		"panel",
		NeoTheme.make_box(tier_color.darkened(0.68), tier_color, 3, int(px_size * 0.28), 2, 2)
	)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)

	var icon_lbl := Label.new()
	icon_lbl.text = "★" if tier_id in ["radiante", "apex"] else "◆"
	icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon_lbl.add_theme_font_size_override("font_size", maxi(12, int(px_size * 0.34)))
	icon_lbl.add_theme_color_override("font_color", tier_color)
	v.add_child(icon_lbl)

	var code_lbl := Label.new()
	code_lbl.text = str(tier["name"]).substr(0, 3).to_upper()
	code_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_lbl.add_theme_font_size_override("font_size", maxi(9, int(px_size * 0.20)))
	code_lbl.add_theme_color_override("font_color", Color.WHITE)
	v.add_child(code_lbl)
	return p


func _build_ladder_tab() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content_host.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)

	var cur_pts := int(GameState.rank_points) if GameState else 285
	var cur_tier_id := str(RankSystem.get_tier(cur_pts)["id"])

	for tier in RankSystem.TIERS:
		var tid := str(tier["id"])
		var is_current := tid == cur_tier_id
		var unlocked := RankSystem.is_tier_unlocked(tid)
		var claimed := RankSystem.is_tier_reward_claimed(tid)
		var tcol: Color = tier["color"]

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bg := Color("#E4F8FA") if is_current else NeoTheme.WHITE_CARD
		var border := tcol if is_current else Color("#CBE3EC")
		card.add_theme_stylebox_override("panel", NeoTheme.make_box(bg, border, 3 if is_current else 1, 12, 14, 10))
		list.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card.add_child(row)

		row.add_child(_make_rank_badge(tier, 46))

		# Tier name & range
		var info_v := VBoxContainer.new()
		info_v.custom_minimum_size = Vector2(220, 0)
		info_v.alignment = BoxContainer.ALIGNMENT_CENTER
		info_v.add_theme_constant_override("separation", 2)
		row.add_child(info_v)

		var name_h := HBoxContainer.new()
		name_h.add_theme_constant_override("separation", 8)
		info_v.add_child(name_h)

		var n_lbl := Label.new()
		n_lbl.text = str(tier["name"]).to_upper()
		n_lbl.add_theme_font_size_override("font_size", 17)
		n_lbl.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
		name_h.add_child(n_lbl)

		if is_current:
			var cur_pill := PanelContainer.new()
			cur_pill.add_theme_stylebox_override("panel", NeoTheme.make_box(NeoTheme.CYAN_PRIMARY, Color(0, 0, 0, 0), 0, 6, 8, 2))
			var cur_l := Label.new()
			cur_l.text = "ATUAL"
			cur_l.add_theme_font_size_override("font_size", 10)
			cur_l.add_theme_color_override("font_color", Color.WHITE)
			cur_pill.add_child(cur_l)
			name_h.add_child(cur_pill)

		var range_lbl := Label.new()
		range_lbl.text = str(tier["range_label"])
		range_lbl.add_theme_font_size_override("font_size", 12)
		range_lbl.add_theme_color_override("font_color", NeoTheme.SLATE_MUTED)
		info_v.add_child(range_lbl)

		# Entry fee pill
		var entry_cost := int(tier["entry_cost"])
		var fee_lbl := Label.new()
		fee_lbl.custom_minimum_size = Vector2(145, 0)
		fee_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		fee_lbl.text = "Taxa: Sem custo" if entry_cost == 0 else ("Taxa: %d PTS" % entry_cost)
		fee_lbl.add_theme_font_size_override("font_size", 13)
		fee_lbl.add_theme_color_override("font_color", NeoTheme.GREEN_OK if entry_cost == 0 else Color("#C2410C"))
		row.add_child(fee_lbl)

		# Season 05 Milestone Reward
		var rew_v := VBoxContainer.new()
		rew_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rew_v.alignment = BoxContainer.ALIGNMENT_CENTER
		rew_v.add_theme_constant_override("separation", 2)
		row.add_child(rew_v)

		var rew_top := Label.new()
		var c_val := int(tier["reward_coins"])
		var g_val := int(tier["reward_gems"])
		rew_top.text = "Recompensa T05:  🪙 %d Moedas%s" % [c_val, ("   💎 %d Gemas" % g_val) if g_val > 0 else ""]
		rew_top.add_theme_font_size_override("font_size", 13)
		rew_top.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
		rew_v.add_child(rew_top)

		var rew_title := Label.new()
		rew_title.text = "Título: '%s'" % str(tier["reward_title"])
		rew_title.add_theme_font_size_override("font_size", 11)
		rew_title.add_theme_color_override("font_color", NeoTheme.SLATE_MUTED)
		rew_v.add_child(rew_title)

		# Claim button
		var btn := Button.new()
		btn.name = "ClaimReward_" + tid
		btn.custom_minimum_size = Vector2(138, 36)
		btn.add_theme_font_size_override("font_size", 12)
		if claimed:
			btn.text = "✓ RESGATADO"
			btn.disabled = true
			NeoTheme.style_primary_button(btn, NeoTheme.GREEN_OK)
		elif unlocked:
			btn.text = "RESGATAR"
			NeoTheme.style_primary_button(btn, NeoTheme.CYAN_PRIMARY)
			btn.pressed.connect(func() -> void:
				var res := RankSystem.claim_tier_reward(tid)
				if bool(res.get("ok", false)):
					if SoundManager:
						SoundManager.play_sfx("rank_up")
					_toast_lbl.text = "✓ " + str(res.get("msg", "Recompensa resgatada!"))
					_refresh_all()
			)
		else:
			btn.text = "🔒 BLOQUEADO"
			btn.disabled = true
			NeoTheme.style_primary_button(btn, Color("#94A3B8"))
		row.add_child(btn)


func _build_rules_tab() -> void:
	var cols := HBoxContainer.new()
	cols.set_anchors_preset(Control.PRESET_FULL_RECT)
	cols.add_theme_constant_override("separation", 14)
	_content_host.add_child(cols)

	# Left Column: Placement Points + Combat/Survival Bonuses
	var left_card := PanelContainer.new()
	left_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_card.add_theme_stylebox_override("panel", NeoTheme.make_box(NeoTheme.WHITE_CARD, Color("#CBE3EC"), 1, 12, 16, 14))
	cols.add_child(left_card)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	left_card.add_child(lv)

	var lt := Label.new()
	lt.text = "PONTOS POR COLOCAÇÃO (40 JOGADORES)"
	lt.add_theme_font_size_override("font_size", 14)
	lt.add_theme_color_override("font_color", NeoTheme.CYAN_DARK)
	lv.add_child(lt)

	var p_grid := GridContainer.new()
	p_grid.columns = 2
	p_grid.add_theme_constant_override("h_separation", 18)
	p_grid.add_theme_constant_override("v_separation", 6)
	lv.add_child(p_grid)

	for row in RankSystem.PLACEMENT_TABLE:
		var l_pos := Label.new()
		l_pos.text = str(row["label"])
		l_pos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l_pos.add_theme_font_size_override("font_size", 13)
		l_pos.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
		p_grid.add_child(l_pos)

		var l_rp := Label.new()
		l_rp.text = "+%d PTS" % int(row["rp"])
		l_rp.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l_rp.add_theme_font_size_override("font_size", 13)
		l_rp.add_theme_color_override("font_color", NeoTheme.GREEN_OK if int(row["rp"]) > 0 else NeoTheme.SLATE_MUTED)
		p_grid.add_child(l_rp)

	var sep := HSeparator.new()
	lv.add_child(sep)

	var bt := Label.new()
	bt.text = "BÔNUS DE COMBATE, SOBREVIVÊNCIA & MVP"
	bt.add_theme_font_size_override("font_size", 14)
	bt.add_theme_color_override("font_color", NeoTheme.CYAN_DARK)
	lv.add_child(bt)

	var bonuses := [
		["Abates (Eliminações)", "+10 PTS / abate (máx. 10 abates = +100 PTS)"],
		["Bônus de Dano", "+1 PTS a cada 150 de dano (máx. +12 PTS)"],
		["Tempo de Sobrevivência", "+1 PTS a cada 45 s vivos (máx. +15 PTS)"],
		["Destaque MVP da Partida", "+12 PTS ao vencer (#1) ou liderar a partida"],
	]
	for b in bonuses:
		var bh := HBoxContainer.new()
		lv.add_child(bh)
		var bl := Label.new()
		bl.text = "• " + str(b[0])
		bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bl.add_theme_font_size_override("font_size", 13)
		bl.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
		bh.add_child(bl)
		var br := Label.new()
		br.text = str(b[1])
		br.add_theme_font_size_override("font_size", 12)
		br.add_theme_color_override("font_color", NeoTheme.SLATE_MUTED)
		bh.add_child(br)

	# Right Column: Entry Costs + Protection Shield
	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.add_theme_constant_override("separation", 12)
	cols.add_child(right_v)

	var fee_card := PanelContainer.new()
	fee_card.add_theme_stylebox_override("panel", NeoTheme.make_box(NeoTheme.WHITE_CARD, Color("#CBE3EC"), 1, 12, 16, 14))
	right_v.add_child(fee_card)

	var fv := VBoxContainer.new()
	fv.add_theme_constant_override("separation", 6)
	fee_card.add_child(fv)

	var ft := Label.new()
	ft.text = "TAXA DE ENTRADA POR PATENTE"
	ft.add_theme_font_size_override("font_size", 14)
	ft.add_theme_color_override("font_color", NeoTheme.CYAN_DARK)
	fv.add_child(ft)

	for tier in RankSystem.TIERS:
		var fh := HBoxContainer.new()
		fv.add_child(fh)
		var fn := Label.new()
		fn.text = "%s (%s)" % [str(tier["name"]), str(tier["range_label"])]
		fn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fn.add_theme_font_size_override("font_size", 13)
		fn.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
		fh.add_child(fn)
		var ec := int(tier["entry_cost"])
		var fv_lbl := Label.new()
		fv_lbl.text = "0 PTS" if ec == 0 else ("%d PTS" % ec)
		fv_lbl.add_theme_font_size_override("font_size", 13)
		fv_lbl.add_theme_color_override("font_color", NeoTheme.GREEN_OK if ec == 0 else Color("#DC2626"))
		fh.add_child(fv_lbl)

	var sh_card := PanelContainer.new()
	sh_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sh_card.add_theme_stylebox_override("panel", NeoTheme.make_box(Color("#EBFBF5"), NeoTheme.GREEN_OK, 2, 12, 16, 14))
	right_v.add_child(sh_card)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 6)
	sh_card.add_child(sv)

	var st := Label.new()
	st.text = "❖ ESCUDO DE PROTEÇÃO DE PATENTE"
	st.add_theme_font_size_override("font_size", 14)
	st.add_theme_color_override("font_color", Color("#0F766E"))
	sv.add_child(st)

	var sdesc := Label.new()
	sdesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sdesc.text = "Ao subir para uma nova patente, você recebe automaticamente 1 Escudo de Proteção.\n\nSe uma partida negativa fosse derrubar seus pontos abaixo do piso da sua patente atual, o Escudo absorve a queda e mantém você exatamente no piso da patente.\n\nAo subir novamente de patente, um novo Escudo é recarregado."
	sdesc.add_theme_font_size_override("font_size", 12)
	sdesc.add_theme_color_override("font_color", NeoTheme.SLATE_MID)
	sv.add_child(sdesc)


func _build_history_tab() -> void:
	var root_v := VBoxContainer.new()
	root_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_v.add_theme_constant_override("separation", 12)
	_content_host.add_child(root_v)

	var summary := RankSystem.get_season_summary()

	# Top 5 Summary Stat Cards
	var stats_h := HBoxContainer.new()
	stats_h.add_theme_constant_override("separation", 10)
	root_v.add_child(stats_h)

	var cards := [
		["PARTIDAS T05", str(summary["matches"]), "Sequência: %d" % int(summary["current_streak"])],
		["VITÓRIAS", "%d" % int(summary["wins"]), "%.1f%% Taxa" % float(summary["win_rate"])],
		["K/D RANQUEADO", "%.2f" % float(summary["kd"]), "%d Abates" % int(summary["kills"])],
		["MÉDIA COLOC.", "#%.1f" % float(summary["avg_placement"]), "%d MVPs" % int(summary["mvps"])],
		["MELHOR PATENTE", str(summary["best_tier_name"]).to_upper(), "%d PTS Máx." % int(summary["best_rp"])],
	]
	for c in cards:
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add_theme_stylebox_override("panel", NeoTheme.make_box(NeoTheme.WHITE_CARD, Color("#CBE3EC"), 1, 10, 12, 10))
		stats_h.add_child(p)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 2)
		p.add_child(cv)
		var t_l := Label.new()
		t_l.text = str(c[0])
		t_l.add_theme_font_size_override("font_size", 10)
		t_l.add_theme_color_override("font_color", NeoTheme.SLATE_MUTED)
		cv.add_child(t_l)
		var v_l := Label.new()
		v_l.text = str(c[1])
		v_l.add_theme_font_size_override("font_size", 20)
		v_l.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
		cv.add_child(v_l)
		var s_l := Label.new()
		s_l.text = str(c[2])
		s_l.add_theme_font_size_override("font_size", 11)
		s_l.add_theme_color_override("font_color", NeoTheme.CYAN_DARK)
		cv.add_child(s_l)

	# Recent Match History Scroll List
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_v.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)

	if RankSystem.match_history.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Nenhuma partida ranqueada registrada ainda. Jogue na Ilha Verde!"
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.add_theme_color_override("font_color", NeoTheme.SLATE_MUTED)
		list.add_child(empty_lbl)
		return

	for m in RankSystem.match_history:
		var place := int(m.get("placement", 20))
		var delta := int(m.get("rp_delta", 0))
		var is_win := place == 1
		var is_mvp := bool(m.get("is_mvp", false))
		var shield_used := bool(m.get("shield_used", false))

		var row_card := PanelContainer.new()
		row_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bcol := NeoTheme.GOLD_ACCENT if is_win else Color("#CBE3EC")
		row_card.add_theme_stylebox_override("panel", NeoTheme.make_box(NeoTheme.WHITE_CARD, bcol, 2 if is_win else 1, 10, 14, 9))
		list.add_child(row_card)

		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 14)
		row_card.add_child(rh)

		var pos_lbl := Label.new()
		pos_lbl.custom_minimum_size = Vector2(96, 0)
		pos_lbl.text = "#1 VITÓRIA" if is_win else ("#%d / %d" % [place, int(m.get("total_players", 40))])
		pos_lbl.add_theme_font_size_override("font_size", 14)
		pos_lbl.add_theme_color_override("font_color", Color("#B45309") if is_win else NeoTheme.SLATE_DARK)
		rh.add_child(pos_lbl)

		var mid_v := VBoxContainer.new()
		mid_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid_v.add_theme_constant_override("separation", 2)
		rh.add_child(mid_v)

		var secs := int(m.get("survival_sec", 0))
		var top_l := Label.new()
		top_l.text = "%s • %s   |   %d Abates  •  %d Dano  •  %02d:%02d" % [
			str(m.get("map_name", "Ilha Verde")),
			str(m.get("hero", "Heroína")).replace("Jade", "Heroína"),
			int(m.get("kills", 0)),
			int(m.get("damage", 0)),
			secs / 60,
			secs % 60,
		]
		top_l.add_theme_font_size_override("font_size", 13)
		top_l.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
		mid_v.add_child(top_l)

		var sub_tags := "%s → %s (%d PTS)  •  %s" % [
			str(m.get("rank_before", "Ouro")),
			str(m.get("rank_after", "Ouro")),
			int(m.get("points_after", 0)),
			str(m.get("timestamp", "")),
		]
		if is_mvp:
			sub_tags += "  •  ★ MVP"
		if shield_used:
			sub_tags += "  •  ❖ ESCUDO ATIVADO"
		var bot_l := Label.new()
		bot_l.text = sub_tags
		bot_l.add_theme_font_size_override("font_size", 11)
		bot_l.add_theme_color_override("font_color", NeoTheme.SLATE_MUTED)
		mid_v.add_child(bot_l)

		var delta_pill := PanelContainer.new()
		var d_bg := Color("#DCFCE7") if delta >= 0 else Color("#FEE2E2")
		var d_col := Color("#15803D") if delta >= 0 else Color("#B91C1C")
		delta_pill.add_theme_stylebox_override("panel", NeoTheme.make_box(d_bg, d_col, 1, 8, 12, 6))
		var d_lbl := Label.new()
		d_lbl.text = ("%+d PTS" % delta)
		d_lbl.add_theme_font_size_override("font_size", 14)
		d_lbl.add_theme_color_override("font_color", d_col)
		delta_pill.add_child(d_lbl)
		rh.add_child(delta_pill)


func _request_global_leaderboard() -> void:
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null and oc.has_method("fetch_leaderboard"):
		_leaderboard_loading = true
		oc.call("fetch_leaderboard", 20)


func _on_leaderboard_loaded(ok: bool, entries: Array) -> void:
	_leaderboard_loading = false
	_leaderboard_online = ok
	if ok:
		_online_leaderboard = entries.duplicate(true)
	if _active_tab == "global" and is_inside_tree():
		_refresh_all()


func _build_global_tab() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 10)
	_content_host.add_child(root)

	# Status header bar with SERVIDOR ONLINE / MODO OFFLINE badge
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 10)
	root.add_child(status_row)

	var badge := PanelContainer.new()
	badge.name = "ServerStatusBadge"
	var bcol := NeoTheme.GREEN_OK if _leaderboard_online else Color("#F59E0B")
	badge.add_theme_stylebox_override("panel", NeoTheme.make_box(Color(bcol.r, bcol.g, bcol.b, 0.14), bcol, 2, 10, 12, 4))
	status_row.add_child(badge)

	var badge_lbl := Label.new()
	badge_lbl.name = "ServerStatusLabel"
	badge_lbl.text = "● SERVIDOR ONLINE" if _leaderboard_online else ("◌ CONECTANDO..." if _leaderboard_loading else "○ MODO OFFLINE")
	badge_lbl.add_theme_font_size_override("font_size", 12)
	badge_lbl.add_theme_color_override("font_color", bcol)
	badge.add_child(badge_lbl)

	var sub_lbl := Label.new()
	sub_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sub_lbl.text = "Top 20 Jogadores — Temporada 05 (sincronizado ao vivo)" if _leaderboard_online else "Exibindo ranking local de contingência (servidor offline)"
	sub_lbl.add_theme_font_size_override("font_size", 12)
	sub_lbl.add_theme_color_override("font_color", NeoTheme.SLATE_MUTED)
	status_row.add_child(sub_lbl)

	var refresh_btn := Button.new()
	refresh_btn.name = "RefreshLeaderboardButton"
	refresh_btn.text = "↻ Atualizar"
	refresh_btn.custom_minimum_size = Vector2(115, 32)
	refresh_btn.add_theme_font_size_override("font_size", 12)
	NeoTheme.style_primary_button(refresh_btn, NeoTheme.CYAN_PRIMARY)
	refresh_btn.pressed.connect(func() -> void:
		_request_global_leaderboard()
		_refresh_all()
	)
	status_row.add_child(refresh_btn)

	# Build entries list (merge live server entries or clean offline fallback)
	var rows: Array = []
	if _leaderboard_online and not _online_leaderboard.is_empty():
		rows = _online_leaderboard
	else:
		var local_pts := int(GameState.rank_points) if GameState else 285
		var local_name := str(GameState.player_name) if GameState else "Você"
		rows = [
			{"position": 1, "name": "ApexNova_BR", "pts": 1840, "wins": 29, "kills": 214},
			{"position": 2, "name": "JadePrime", "pts": 1495, "wins": 22, "kills": 176},
			{"position": 3, "name": "VortexPRO", "pts": 1180, "wins": 17, "kills": 148},
			{"position": 4, "name": "LunaSky", "pts": 640, "wins": 9, "kills": 84},
			{"position": 5, "name": local_name, "pts": local_pts, "wins": int(RankSystem.season_stats.get("wins", 0)), "kills": int(RankSystem.season_stats.get("kills", 0)), "is_self": true},
		]
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("pts", 0)) > int(b.get("pts", 0)))
		for idx in range(rows.size()):
			rows[idx]["position"] = idx + 1

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)

	var self_name := str(GameState.player_name) if GameState else "Você"
	for i in range(rows.size()):
		var entry: Dictionary = rows[i]
		var pos := int(entry.get("position", i + 1))
		var ename := str(entry.get("name", entry.get("playerName", entry.get("playerId", "Jogador"))))
		var epts := int(entry.get("pts", entry.get("rp", 0)))
		var ewins := int(entry.get("wins", 0))
		var ekills := int(entry.get("kills", 0))
		var tier := RankSystem.get_tier(epts)
		var is_me := bool(entry.get("is_self", false)) or ename.to_lower() == self_name.to_lower()

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bg := Color("#E4F8FA") if is_me else NeoTheme.WHITE_CARD
		var border := NeoTheme.CYAN_PRIMARY if is_me else Color("#CBE3EC")
		card.add_theme_stylebox_override("panel", NeoTheme.make_box(bg, border, 2 if is_me else 1, 10, 14, 8))
		list.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var pos_lbl := Label.new()
		pos_lbl.custom_minimum_size = Vector2(44, 0)
		pos_lbl.text = "#%d" % pos
		pos_lbl.add_theme_font_size_override("font_size", 16)
		pos_lbl.add_theme_color_override("font_color", Color("#D97706") if pos <= 3 else NeoTheme.SLATE_DARK)
		row.add_child(pos_lbl)

		var name_lbl := Label.new()
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.text = ename + ("  (VOCÊ)" if is_me else "")
		name_lbl.add_theme_font_size_override("font_size", 14)
		name_lbl.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
		row.add_child(name_lbl)

		var tier_lbl := Label.new()
		tier_lbl.custom_minimum_size = Vector2(120, 0)
		tier_lbl.text = str(tier["name"]).to_upper()
		tier_lbl.add_theme_font_size_override("font_size", 12)
		tier_lbl.add_theme_color_override("font_color", tier["color"])
		row.add_child(tier_lbl)

		var stats_lbl := Label.new()
		stats_lbl.custom_minimum_size = Vector2(150, 0)
		stats_lbl.text = "🏆 %d Vit  •  🎯 %d Abates" % [ewins, ekills]
		stats_lbl.add_theme_font_size_override("font_size", 12)
		stats_lbl.add_theme_color_override("font_color", NeoTheme.SLATE_MUTED)
		row.add_child(stats_lbl)

		var pts_lbl := Label.new()
		pts_lbl.custom_minimum_size = Vector2(90, 0)
		pts_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pts_lbl.text = "%d PTS" % epts
		pts_lbl.add_theme_font_size_override("font_size", 15)
		pts_lbl.add_theme_color_override("font_color", NeoTheme.CYAN_DARK)
		row.add_child(pts_lbl)
