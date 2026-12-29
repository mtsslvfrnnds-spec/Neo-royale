extends Control
## Modal de Perfil & Patentes — Estilo Farlight 84 / PUBG Mobile.
## Editor de Nickname persistido em user://, estatísticas reais (Partidas, Vitórias, Abates, K/D, Win Rate %, Dano Médio),
## histórico de partidas recentes e progressão das 7 patentes (Bronze -> Apex).

signal closed

var current_tab: String = "profile"
var _tab_btns: Dictionary = {}
var _content_box: VBoxContainer
var _status_lbl: Label


func _ready() -> void:
	var shell := NeoTheme.create_screen_shell(
		self,
		"PERFIL DO JOGADOR & ESTATÍSTICAS",
		"Identidade salva, carreira Battle Royale, histórico de partidas e patentes",
		_on_close_pressed
	)
	_status_lbl = shell["status"]
	var body: VBoxContainer = shell["body"]

	var tab_bar := HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 10)
	body.add_child(tab_bar)

	for t in [["profile", "PERFIL & ESTATÍSTICAS"], ["rank", "PATENTES (7 NÍVEIS)"]]:
		var btn := Button.new()
		btn.name = "Tab_" + str(t[0])
		btn.text = str(t[1])
		btn.custom_minimum_size = Vector2(210, 38)
		var tid: String = str(t[0])
		btn.pressed.connect(func() -> void:
			if SoundManager:
				SoundManager.play_sfx("ui_tab")
			open_tab(tid)
		)
		tab_bar.add_child(btn)
		_tab_btns[tid] = btn

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)

	_content_box = VBoxContainer.new()
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.add_theme_constant_override("separation", 12)
	scroll.add_child(_content_box)

	open_tab(current_tab)


func open_tab(tab_id: String) -> void:
	current_tab = tab_id
	for k in _tab_btns.keys():
		NeoTheme.style_tab_button(_tab_btns[k], k == current_tab)
	_rebuild()


func _rebuild() -> void:
	if _content_box == null:
		return
	for ch in _content_box.get_children():
		ch.queue_free()
	if current_tab == "rank":
		_build_rank_view()
	else:
		_build_profile_view()


func _build_profile_view() -> void:
	var tier: Dictionary = RankSystem.get_tier(GameState.rank_points) if RankSystem else {"id": "ouro", "name": "Ouro", "color": Color("#F5C23B")}
	var next_tier: Dictionary = {}
	if RankSystem:
		for t in RankSystem.TIERS:
			if int(t.get("min_pts", 0)) > GameState.rank_points:
				next_tier = t
				break

	# Top Identity & Nickname Card
	var id_card := PanelContainer.new()
	id_card.add_theme_stylebox_override("panel", NeoTheme.make_box(NeoTheme.ICE_BG, NeoTheme.CYAN_PRIMARY, 2, 14, 18, 14))
	_content_box.add_child(id_card)

	var id_h := HBoxContainer.new()
	id_h.add_theme_constant_override("separation", 16)
	id_card.add_child(id_h)

	# Avatar Emblem
	var av_panel := PanelContainer.new()
	av_panel.custom_minimum_size = Vector2(78, 78)
	av_panel.add_theme_stylebox_override("panel", NeoTheme.make_box(Color("#0F172A"), Color(tier.get("color", Color("#38BDF8"))), 3, 14, 6, 6))
	id_h.add_child(av_panel)

	var av_v := VBoxContainer.new()
	av_v.alignment = BoxContainer.ALIGNMENT_CENTER
	av_panel.add_child(av_v)
	var av_txt := Label.new()
	av_txt.text = "NV.%d" % GameState.player_level
	av_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	av_txt.add_theme_font_size_override("font_size", 18)
	av_txt.add_theme_color_override("font_color", Color("#38BDF8"))
	av_v.add_child(av_txt)
	var av_sub := Label.new()
	av_sub.text = str(tier.get("name", "Ouro")).to_upper()
	av_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	av_sub.add_theme_font_size_override("font_size", 10)
	av_sub.add_theme_color_override("font_color", Color(tier.get("color", Color("#FACC15"))))
	av_v.add_child(av_sub)

	# Nickname editor + Rank progress
	var info_v := VBoxContainer.new()
	info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_v.add_theme_constant_override("separation", 6)
	id_h.add_child(info_v)

	var nick_row := HBoxContainer.new()
	nick_row.add_theme_constant_override("separation", 8)
	info_v.add_child(nick_row)

	var nick_lbl := Label.new()
	nick_lbl.text = "NICKNAME:"
	nick_lbl.add_theme_font_size_override("font_size", 12)
	nick_lbl.add_theme_color_override("font_color", NeoTheme.SLATE_MUTED)
	nick_row.add_child(nick_lbl)

	var nick_edit := LineEdit.new()
	nick_edit.name = "NicknameInput"
	nick_edit.text = GameState.player_name
	nick_edit.placeholder_text = "Seu apelido..."
	nick_edit.max_length = 16
	nick_edit.custom_minimum_size = Vector2(210, 34)
	nick_row.add_child(nick_edit)

	var save_btn := Button.new()
	save_btn.name = "SaveNicknameButton"
	save_btn.text = "SALVAR NICK"
	save_btn.custom_minimum_size = Vector2(126, 34)
	NeoTheme.style_primary_button(save_btn, NeoTheme.CYAN_PRIMARY)
	save_btn.pressed.connect(func() -> void:
		var clean := nick_edit.text.strip_edges()
		if clean == "":
			_status_lbl.text = "Digite um apelido válido."
			return
		GameState.set_player_name(clean)
		if SoundManager:
			SoundManager.play_sfx("loot_pickup")
		_status_lbl.text = "Nickname atualizado para '%s' (salvo no Lobby e na Arena)!" % GameState.player_name
	)
	nick_row.add_child(save_btn)

	# Rank Progress Bar
	var pts_now: int = GameState.rank_points
	var next_pts: int = int(next_tier.get("min_pts", pts_now + 100)) if not next_tier.is_empty() else pts_now
	var cur_min: int = int(tier.get("min_pts", 0))
	var rank_lbl := Label.new()
	rank_lbl.text = "PATENTE: %s (%d PTS)  •  Herói: %s  •  Passe Nível %d/20" % [
		str(tier.get("name", "Ouro")).to_upper(), pts_now, GameState.equipped_hero, GameState.battle_pass_level
	]
	rank_lbl.add_theme_font_size_override("font_size", 12)
	rank_lbl.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
	info_v.add_child(rank_lbl)

	var rbar := ProgressBar.new()
	rbar.min_value = float(cur_min)
	rbar.max_value = float(maxi(next_pts, cur_min + 1))
	rbar.value = float(pts_now)
	rbar.custom_minimum_size = Vector2(0, 14)
	rbar.show_percentage = false
	info_v.add_child(rbar)

	# 6 Career Stat Cards (3x2 grid)
	var cs: Dictionary = GameState.career_stats
	var matches := maxi(1, int(cs.get("matches", 1)))
	var wins := int(cs.get("wins", 0))
	var kills := int(cs.get("kills", 0))
	var deaths := maxi(1, int(cs.get("deaths", 1)))
	var total_dmg := int(cs.get("total_damage", kills * 280))
	var kd := float(kills) / float(deaths)
	var win_rate := (float(wins) / float(matches)) * 100.0
	var avg_dmg := int(round(float(total_dmg) / float(matches)))

	var stat_grid := GridContainer.new()
	stat_grid.columns = 3
	stat_grid.add_theme_constant_override("h_separation", 10)
	stat_grid.add_theme_constant_override("v_separation", 10)
	_content_box.add_child(stat_grid)

	var cards := [
		["PARTIDAS", str(matches), Color("#0284C7")],
		["VITÓRIAS ROYALE", str(wins), Color("#D97706")],
		["ABATES TOTAIS", str(kills), Color("#059669")],
		["RAZÃO K/D", "%.2f" % kd, Color("#7C3AED")],
		["TAXA DE VITÓRIA", "%.1f%%" % win_rate, Color("#EA580C")],
		["DANO MÉDIO", "%s DMG" % GameState.format_number(avg_dmg), Color("#0891B2")],
	]
	for c in cards:
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add_theme_stylebox_override("panel", NeoTheme.make_box(NeoTheme.WHITE_CARD, Color("#CDE4EC"), 1, 10, 14, 10))
		stat_grid.add_child(p)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		p.add_child(v)
		var l1 := Label.new()
		l1.text = str(c[0])
		l1.add_theme_font_size_override("font_size", 11)
		l1.add_theme_color_override("font_color", NeoTheme.SLATE_MUTED)
		v.add_child(l1)
		var l2 := Label.new()
		l2.text = str(c[1])
		l2.add_theme_font_size_override("font_size", 22)
		l2.add_theme_color_override("font_color", c[2])
		v.add_child(l2)

	# Recent Match History
	var hist_hdr := Label.new()
	hist_hdr.text = "HISTÓRICO RECENTE DE PARTIDAS"
	hist_hdr.add_theme_font_size_override("font_size", 13)
	hist_hdr.add_theme_color_override("font_color", NeoTheme.CYAN_DARK)
	_content_box.add_child(hist_hdr)

	var history: Array = GameState.match_history if "match_history" in GameState else []
	for item in history.slice(0, 6):
		var m: Dictionary = item
		var pl := int(m.get("placement", 10))
		var row_p := PanelContainer.new()
		row_p.add_theme_stylebox_override("panel", NeoTheme.make_box(
			Color("#F0FDF4") if pl == 1 else NeoTheme.WHITE_CARD,
			Color("#10B981") if pl == 1 else Color("#D5E6EE"),
			1, 8, 12, 8
		))
		_content_box.add_child(row_p)
		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 12)
		row_p.add_child(rh)

		var pos_lbl := Label.new()
		pos_lbl.text = "#1 VITÓRIA" if pl == 1 else "#%d / %d" % [pl, int(m.get("total_players", 40))]
		pos_lbl.custom_minimum_size = Vector2(105, 0)
		pos_lbl.add_theme_font_size_override("font_size", 13)
		pos_lbl.add_theme_color_override("font_color", Color("#059669") if pl == 1 else NeoTheme.SLATE_DARK)
		rh.add_child(pos_lbl)

		var det_lbl := Label.new()
		det_lbl.text = "%s • %d Abates • %d Dano • %s" % [
			str(m.get("map", "Ilha Verde")),
			int(m.get("kills", 0)),
			int(m.get("damage", 0)),
			str(m.get("date_label", "Hoje")),
		]
		det_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		det_lbl.add_theme_font_size_override("font_size", 12)
		det_lbl.add_theme_color_override("font_color", NeoTheme.SLATE_MUTED)
		rh.add_child(det_lbl)

		var rp_d := int(m.get("rp_delta", 0))
		var rp_lbl := Label.new()
		rp_lbl.text = "%+d RP  •  +%d M" % [rp_d, int(m.get("coins_earned", 0))]
		rp_lbl.add_theme_font_size_override("font_size", 12)
		rp_lbl.add_theme_color_override("font_color", Color("#0284C7") if rp_d >= 0 else Color("#DC2626"))
		rh.add_child(rp_lbl)


func _build_rank_view() -> void:
	var tiers: Array = RankSystem.TIERS if RankSystem else []
	var cur_tier: Dictionary = RankSystem.get_tier(GameState.rank_points) if RankSystem else {}
	var cur_id := str(cur_tier.get("id", "ouro"))
	for t in tiers:
		var is_cur := str(t["id"]) == cur_id
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", NeoTheme.make_box(
			NeoTheme.ICE_BG if is_cur else NeoTheme.WHITE_CARD,
			Color(t["color"]) if is_cur else Color("#D5E6EE"),
			2 if is_cur else 1, 10, 14, 10
		))
		_content_box.add_child(card)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		card.add_child(h)
		var nm := Label.new()
		nm.text = "%s%s" % [str(t["name"]).to_upper(), "  (ATUAL)" if is_cur else ""]
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.add_theme_font_size_override("font_size", 15)
		nm.add_theme_color_override("font_color", Color(t["color"]).darkened(0.25))
		h.add_child(nm)
		var req := Label.new()
		req.text = "%d+ PTS" % int(t["min_pts"])
		req.add_theme_font_size_override("font_size", 13)
		req.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
		h.add_child(req)


func _on_close_pressed() -> void:
	closed.emit()
	queue_free()
