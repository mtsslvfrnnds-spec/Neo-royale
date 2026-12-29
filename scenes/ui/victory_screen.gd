extends Control
## Tela de Fim de Partida Ranqueada — Vitória / MVP (estilo Valorant / Neo Royale).
## Exibe estatísticas da partida, detalhamento completo de RP (colocação, abates, dano,
## sobrevivência, MVP, taxa de entrada e escudo de proteção) e barra animada de patente.

var _report: Dictionary = {}
var _progress_bar: ProgressBar
var _pts_counter_lbl: Label
var _progress_sub_lbl: Label
var _bar_tween: Tween


func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_report = _resolve_report()
	_build_ui()
	_animate_rank_progress()


func _resolve_report() -> Dictionary:
	if GameState and not GameState.last_match_report.is_empty():
		return GameState.last_match_report.duplicate(true)
	# Fallback realista para prévia direta da cena
	return {
		"placement": 1,
		"total_players": 40,
		"kills": 7,
		"damage": 1180,
		"survival_sec": 745,
		"is_mvp": true,
		"map_name": "Ilha Verde",
		"mode": "MODO CLÁSSICO - RANQUEADA",
		"hero": "Heroína",
		"points_before": 285,
		"points_after": 438,
		"rp_delta": 153,
		"tier_before_id": "ouro",
		"tier_before_name": "Ouro",
		"tier_after_id": "diamante",
		"tier_after_name": "Diamante",
		"placement_rp": 65,
		"kill_rp": 70,
		"damage_rp": 7,
		"survival_rp": 15,
		"mvp_rp": 12,
		"entry_cost": -16,
		"promoted": true,
		"demoted": false,
		"shield_used": false,
		"shields_remaining": 1,
	}


func _build_ui() -> void:
	var placement := int(_report.get("placement", 1))
	var is_victory := placement == 1
	var is_mvp := bool(_report.get("is_mvp", is_victory))
	var promoted := bool(_report.get("promoted", false))
	var shield_used := bool(_report.get("shield_used", false))
	var rp_delta := int(_report.get("rp_delta", 0))
	var pts_after := int(_report.get("points_after", 285))
	var tier_after := RankSystem.get_tier(pts_after)
	var tier_after_col: Color = tier_after["color"]

	# ── ATMOSPHERIC BACKDROP (Valorant emerald-teal for Victory, dark coral-slate for Defeat) ──
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color("#072227") if is_victory else Color("#181320")
	add_child(bg)

	# Subtle top glow strip
	var top_glow := ColorRect.new()
	top_glow.anchor_left = 0.0
	top_glow.anchor_top = 0.0
	top_glow.anchor_right = 1.0
	top_glow.anchor_bottom = 0.28
	top_glow.color = Color(0.09, 0.55, 0.52, 0.22) if is_victory else Color(0.75, 0.18, 0.28, 0.18)
	add_child(top_glow)

	# Giant translucent watermark typography behind content (Valorant signature look)
	var watermark := Label.new()
	watermark.text = "VITÓRIA" if is_victory else "ELIMINADO"
	watermark.anchor_left = 0.0
	watermark.anchor_top = -0.02
	watermark.anchor_right = 1.0
	watermark.anchor_bottom = 0.34
	watermark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	watermark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	watermark.add_theme_font_size_override("font_size", 148)
	watermark.add_theme_color_override("font_color", Color(0.36, 0.92, 0.84, 0.13) if is_victory else Color(0.98, 0.44, 0.52, 0.11))
	add_child(watermark)

	# Main padded layout
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 42)
	margin.add_theme_constant_override("margin_right", 42)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 18)
	margin.add_child(root_v)

	# ── TOP HEADER ──
	var header_h := HBoxContainer.new()
	header_h.add_theme_constant_override("separation", 16)
	root_v.add_child(header_h)

	var title_v := VBoxContainer.new()
	title_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_v.add_theme_constant_override("separation", 4)
	header_h.add_child(title_v)

	var sub_top := Label.new()
	sub_top.text = "%s  •  %s  •  TEMPORADA 05" % [
		str(_report.get("map_name", "Ilha Verde")).to_upper(),
		str(_report.get("mode", "MODO CLÁSSICO - RANQUEADA")).to_upper(),
	]
	sub_top.add_theme_font_size_override("font_size", 12)
	sub_top.add_theme_color_override("font_color", Color("#7DD3FC") if is_victory else Color("#FDA4AF"))
	title_v.add_child(sub_top)

	var main_title := Label.new()
	main_title.name = "ResultHeaderLabel"
	main_title.text = "VITÓRIA  #1" if is_victory else ("ELIMINADO  #%d" % placement)
	main_title.add_theme_font_size_override("font_size", 46)
	main_title.add_theme_color_override("font_color", Color("#5CE1E6") if is_victory else Color("#FB7185"))
	title_v.add_child(main_title)

	# MVP Glowing Badge on the right of Header
	if is_mvp:
		var mvp_panel := PanelContainer.new()
		mvp_panel.name = "MVPBadge"
		mvp_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mvp_panel.add_theme_stylebox_override("panel", NeoTheme.make_box(Color("#3B2C08"), Color("#FACC15"), 3, 12, 20, 10))
		header_h.add_child(mvp_panel)

		var mv := VBoxContainer.new()
		mv.alignment = BoxContainer.ALIGNMENT_CENTER
		mv.add_theme_constant_override("separation", 2)
		mvp_panel.add_child(mv)

		var m_top := Label.new()
		m_top.text = "★  MVP DA PARTIDA  ★"
		m_top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		m_top.add_theme_font_size_override("font_size", 18)
		m_top.add_theme_color_override("font_color", Color("#FDE047"))
		mv.add_child(m_top)

		var m_sub := Label.new()
		m_sub.text = "%s • %s (+%d PTS Bônus)" % [
			GameState.player_name if GameState else "Você",
			str(_report.get("hero", "Heroína")).replace("JADE", "HEROÍNA").replace("Jade", "Heroína"),
			int(_report.get("mvp_rp", 12)),
		]
		m_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		m_sub.add_theme_font_size_override("font_size", 12)
		m_sub.add_theme_color_override("font_color", Color("#FEF08A"))
		mv.add_child(m_sub)

	# ── MAIN 2-COLUMN BODY ──
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 20)
	root_v.add_child(cols)

	# LEFT COLUMN: Match Stats + Itemized RP Breakdown
	var left_v := VBoxContainer.new()
	left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_v.size_flags_stretch_ratio = 1.35
	left_v.add_theme_constant_override("separation", 14)
	cols.add_child(left_v)

	# 4 Stat Cards Row
	var stats_h := HBoxContainer.new()
	stats_h.add_theme_constant_override("separation", 10)
	left_v.add_child(stats_h)

	var surv_s := int(_report.get("survival_sec", 0))
	var stat_items := [
		["COLOCAÇÃO", "#%d / %d" % [placement, int(_report.get("total_players", 40))], Color("#FACC15") if is_victory else Color("#F8FAFC")],
		["ABATES", str(int(_report.get("kills", 0))), Color("#4ADE80")],
		["DANO CAUSADO", str(int(_report.get("damage", 0))), Color("#38BDF8")],
		["TEMPO VIVO", "%02d:%02d" % [surv_s / 60, surv_s % 60], Color("#E2E8F0")],
	]
	for st in stat_items:
		var sp := PanelContainer.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sp.add_theme_stylebox_override("panel", NeoTheme.make_box(Color(0.05, 0.12, 0.17, 0.90), Color(0.24, 0.45, 0.56, 0.70), 1, 10, 12, 10))
		stats_h.add_child(sp)
		var sv := VBoxContainer.new()
		sv.add_theme_constant_override("separation", 3)
		sp.add_child(sv)
		var sl := Label.new()
		sl.text = str(st[0])
		sl.add_theme_font_size_override("font_size", 10)
		sl.add_theme_color_override("font_color", Color("#94A3B8"))
		sv.add_child(sl)
		var sv_l := Label.new()
		sv_l.text = str(st[1])
		sv_l.add_theme_font_size_override("font_size", 24)
		sv_l.add_theme_color_override("font_color", st[2])
		sv.add_child(sv_l)

	# Itemized Ranked Points Breakdown Card
	var bd_card := PanelContainer.new()
	bd_card.name = "RPBreakdownCard"
	bd_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bd_card.add_theme_stylebox_override("panel", NeoTheme.make_box(Color(0.05, 0.11, 0.16, 0.92), Color("#38BDF8"), 2, 14, 20, 16))
	left_v.add_child(bd_card)

	var bdv := VBoxContainer.new()
	bdv.add_theme_constant_override("separation", 8)
	bd_card.add_child(bdv)

	var bdt := Label.new()
	bdt.text = "DETALHAMENTO DE PONTOS RANQUEADOS (PTS)"
	bdt.add_theme_font_size_override("font_size", 13)
	bdt.add_theme_color_override("font_color", Color("#5CE1E6"))
	bdv.add_child(bdt)

	var rows := [
		["Colocação (#%d)" % placement, int(_report.get("placement_rp", 0)), false],
		["Abates (%d × +10)" % int(_report.get("kills", 0)), int(_report.get("kill_rp", 0)), false],
		["Bônus de Dano (%d dmg)" % int(_report.get("damage", 0)), int(_report.get("damage_rp", 0)), false],
		["Tempo de Sobrevivência", int(_report.get("survival_rp", 0)), false],
		["Bônus MVP da Partida", int(_report.get("mvp_rp", 0)), false],
		["Taxa de Entrada (%s)" % str(_report.get("tier_before_name", "Ouro")), int(_report.get("entry_cost", 0)), true],
	]
	for r in rows:
		var rh := HBoxContainer.new()
		bdv.add_child(rh)
		var rl := Label.new()
		rl.text = str(r[0])
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rl.add_theme_font_size_override("font_size", 14)
		rl.add_theme_color_override("font_color", Color("#E2E8F0"))
		rh.add_child(rl)

		var val := int(r[1])
		var is_fee := bool(r[2])
		var rv_l := Label.new()
		rv_l.text = ("%+d PTS" % val) if val != 0 else "0 PTS"
		rv_l.add_theme_font_size_override("font_size", 14)
		if val > 0:
			rv_l.add_theme_color_override("font_color", Color("#4ADE80"))
		elif val < 0 or is_fee:
			rv_l.add_theme_color_override("font_color", Color("#FB7185") if val < 0 else Color("#94A3B8"))
		else:
			rv_l.add_theme_color_override("font_color", Color("#94A3B8"))
		rh.add_child(rv_l)

	if shield_used:
		var sh_row := HBoxContainer.new()
		bdv.add_child(sh_row)
		var sh_l := Label.new()
		sh_l.text = "❖ Escudo de Proteção de Patente"
		sh_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sh_l.add_theme_font_size_override("font_size", 14)
		sh_l.add_theme_color_override("font_color", Color("#6EE7B7"))
		sh_row.add_child(sh_l)
		var sh_v := Label.new()
		sh_v.text = "QUEDA BLOQUEADA"
		sh_v.add_theme_font_size_override("font_size", 13)
		sh_v.add_theme_color_override("font_color", Color("#34D399"))
		sh_row.add_child(sh_v)

	var sep := HSeparator.new()
	bdv.add_child(sep)

	var tot_h := HBoxContainer.new()
	bdv.add_child(tot_h)
	var tot_l := Label.new()
	tot_l.text = "TOTAL DA PARTIDA"
	tot_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tot_l.add_theme_font_size_override("font_size", 18)
	tot_l.add_theme_color_override("font_color", Color.WHITE)
	tot_h.add_child(tot_l)

	var tot_v := Label.new()
	tot_v.name = "TotalDeltaLabel"
	tot_v.text = "%+d PTS" % rp_delta
	tot_v.add_theme_font_size_override("font_size", 28)
	tot_v.add_theme_color_override("font_color", Color("#4ADE80") if rp_delta >= 0 else Color("#FB7185"))
	tot_h.add_child(tot_v)

	# RIGHT COLUMN: Rank Progression Showcase + Animated Progress Bar
	var right_card := PanelContainer.new()
	right_card.name = "RankProgressCard"
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.size_flags_stretch_ratio = 1.0
	right_card.add_theme_stylebox_override("panel", NeoTheme.make_box(Color(0.05, 0.11, 0.17, 0.94), tier_after_col, 3, 16, 22, 18))
	cols.add_child(right_card)

	var rv := VBoxContainer.new()
	rv.alignment = BoxContainer.ALIGNMENT_CENTER
	rv.add_theme_constant_override("separation", 12)
	right_card.add_child(rv)

	if promoted:
		var promo := PanelContainer.new()
		promo.name = "PromotionBanner"
		promo.add_theme_stylebox_override("panel", NeoTheme.make_box(Color("#113E3A"), Color("#46F4EA"), 2, 10, 14, 6))
		var pl := Label.new()
		pl.text = "★  PROMOÇÃO DE PATENTE!  ★"
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pl.add_theme_font_size_override("font_size", 16)
		pl.add_theme_color_override("font_color", Color("#FDE047"))
		promo.add_child(pl)
		rv.add_child(promo)
	elif shield_used:
		var sp_ban := PanelContainer.new()
		sp_ban.add_theme_stylebox_override("panel", NeoTheme.make_box(Color("#123C34"), NeoTheme.GREEN_OK, 2, 10, 14, 6))
		var sl_b := Label.new()
		sl_b.text = "❖  ESCUDO DE PROTEÇÃO ATIVADO"
		sl_b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl_b.add_theme_font_size_override("font_size", 14)
		sl_b.add_theme_color_override("font_color", Color("#6EE7B7"))
		sp_ban.add_child(sl_b)
		rv.add_child(sp_ban)

	var badge_center := CenterContainer.new()
	rv.add_child(badge_center)
	badge_center.add_child(_make_rank_badge(tier_after, 108))

	var tier_change_lbl := Label.new()
	var tb_name := str(_report.get("tier_before_name", "Ouro")).to_upper()
	var ta_name := str(_report.get("tier_after_name", "Ouro")).to_upper()
	tier_change_lbl.text = ("%s  ➜  %s" % [tb_name, ta_name]) if tb_name != ta_name else ta_name
	tier_change_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tier_change_lbl.add_theme_font_size_override("font_size", 24)
	tier_change_lbl.add_theme_color_override("font_color", tier_after_col)
	rv.add_child(tier_change_lbl)

	_pts_counter_lbl = Label.new()
	_pts_counter_lbl.name = "RankPointsCounterLabel"
	_pts_counter_lbl.text = "%d PTS" % int(_report.get("points_before", 285))
	_pts_counter_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pts_counter_lbl.add_theme_font_size_override("font_size", 30)
	_pts_counter_lbl.add_theme_color_override("font_color", Color.WHITE)
	rv.add_child(_pts_counter_lbl)

	_progress_bar = ProgressBar.new()
	_progress_bar.name = "RankProgressBar"
	_progress_bar.custom_minimum_size = Vector2(0, 18)
	_progress_bar.show_percentage = false
	_progress_bar.max_value = 100.0
	_progress_bar.add_theme_stylebox_override("background", NeoTheme.make_box(Color(0.11, 0.21, 0.30, 1.0), Color(0.25, 0.42, 0.55, 0.8), 1, 9, 0, 0))
	_progress_bar.add_theme_stylebox_override("fill", NeoTheme.make_box(tier_after_col, Color(0, 0, 0, 0), 0, 9, 0, 0))
	rv.add_child(_progress_bar)

	_progress_sub_lbl = Label.new()
	_progress_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_progress_sub_lbl.add_theme_font_size_override("font_size", 13)
	_progress_sub_lbl.add_theme_color_override("font_color", Color("#CBD5E1"))
	rv.add_child(_progress_sub_lbl)

	var shields_rem := int(_report.get("shields_remaining", RankSystem.demotion_shields if RankSystem else 1))
	var shield_pill := Label.new()
	shield_pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shield_pill.text = ("❖ Escudo de Proteção: ATIVO (%d)" % shields_rem) if shields_rem > 0 else "❖ Escudo de Proteção: Esgotado"
	shield_pill.add_theme_font_size_override("font_size", 12)
	shield_pill.add_theme_color_override("font_color", Color("#6EE7B7") if shields_rem > 0 else Color("#FCD34D"))
	rv.add_child(shield_pill)

	# ── BOTTOM ACTION BAR ──
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 18)
	root_v.add_child(actions)

	# Recompensas da Partida (Moedas + XP do Passe de Batalha + Patente)
	var rew_strip := PanelContainer.new()
	rew_strip.name = "MatchRewardsStrip"
	rew_strip.add_theme_stylebox_override("panel", NeoTheme.make_box(Color(0.06, 0.14, 0.22, 0.92), Color("#F5C23B"), 2, 10, 16, 8))
	root_v.add_child(rew_strip)
	root_v.move_child(rew_strip, root_v.get_child_count() - 2)

	var rew_h := HBoxContainer.new()
	rew_h.alignment = BoxContainer.ALIGNMENT_CENTER
	rew_h.add_theme_constant_override("separation", 28)
	rew_strip.add_child(rew_h)

	var coins_gain := int(_report.get("coins_earned", 280))
	var bp_xp_gain := int(_report.get("bp_xp_earned", 240))
	var bp_lvl := int(_report.get("bp_level", GameState.battle_pass_level if GameState else 5))
	for ritem in [
		["+%d MOEDAS" % coins_gain, Color("#FACC15")],
		["+%d XP PASSE (NV.%d/20)" % [bp_xp_gain, bp_lvl], Color("#38BDF8")],
		["ESTATÍSTICAS SALVAS", Color("#4ADE80")],
	]:
		var rl := Label.new()
		rl.text = str(ritem[0])
		rl.add_theme_font_size_override("font_size", 14)
		rl.add_theme_color_override("font_color", ritem[1])
		rew_h.add_child(rl)

	var play_again := Button.new()
	play_again.name = "PlayAgainButton"
	play_again.text = "▶   JOGAR NOVAMENTE"
	play_again.custom_minimum_size = Vector2(240, 48)
	play_again.add_theme_font_size_override("font_size", 16)
	NeoTheme.style_primary_button(play_again, NeoTheme.CYAN_PRIMARY)
	play_again.pressed.connect(func() -> void:
		if SoundManager:
			SoundManager.play_sfx("ui_play")
		if SceneTransition != null:
			SceneTransition.change_scene("res://scenes/arena/ilha_verde.tscn", "CARREGANDO ILHA VERDE...")
		else:
			get_tree().change_scene_to_file("res://scenes/arena/ilha_verde.tscn")
	)
	actions.add_child(play_again)

	var lobby_btn := Button.new()
	lobby_btn.name = "BackToLobbyButton"
	lobby_btn.text = "VOLTAR AO LOBBY"
	lobby_btn.custom_minimum_size = Vector2(220, 48)
	lobby_btn.add_theme_font_size_override("font_size", 16)
	NeoTheme.style_secondary_button(lobby_btn)
	lobby_btn.pressed.connect(func() -> void:
		if SoundManager:
			SoundManager.play_sfx("ui_click")
		if SceneTransition != null:
			SceneTransition.change_scene("res://scenes/lobby/lobby.tscn", "ENTRANDO NO LOBBY...")
		else:
			get_tree().change_scene_to_file("res://scenes/lobby/lobby.tscn")
	)
	actions.add_child(lobby_btn)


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

	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(px_size, px_size)
	p.add_theme_stylebox_override("panel", NeoTheme.make_box(tier_color.darkened(0.68), tier_color, 4, int(px_size * 0.28), 4, 4))
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)

	var icon_lbl := Label.new()
	icon_lbl.text = "★" if tier_id in ["radiante", "apex", "diamante"] else "◆"
	icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon_lbl.add_theme_font_size_override("font_size", int(px_size * 0.36))
	icon_lbl.add_theme_color_override("font_color", tier_color)
	v.add_child(icon_lbl)

	var code_lbl := Label.new()
	code_lbl.text = str(tier["name"]).to_upper()
	code_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_lbl.add_theme_font_size_override("font_size", 12)
	code_lbl.add_theme_color_override("font_color", Color.WHITE)
	v.add_child(code_lbl)
	return p


func _animate_rank_progress() -> void:
	var pts_before := int(_report.get("points_before", 285))
	var pts_after := int(_report.get("points_after", 438))
	var start_pct := RankSystem.get_progress_to_next(pts_before) * 100.0
	var end_pct := RankSystem.get_progress_to_next(pts_after) * 100.0
	if bool(_report.get("promoted", false)):
		start_pct = 0.0

	_progress_bar.value = start_pct
	_update_progress_labels(pts_before)

	if SoundManager:
		SoundManager.play_sfx("rank_points_tick")

	_bar_tween = create_tween()
	_bar_tween.set_parallel(true)
	_bar_tween.tween_property(_progress_bar, "value", end_pct, 1.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_bar_tween.tween_method(_update_progress_labels, pts_before, pts_after, 1.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func finish_animation_immediately() -> void:
	if _bar_tween and _bar_tween.is_running():
		_bar_tween.kill()
	var pts_after := int(_report.get("points_after", 438))
	_progress_bar.value = RankSystem.get_progress_to_next(pts_after) * 100.0
	_update_progress_labels(pts_after)


func _update_progress_labels(cur_pts: int) -> void:
	_pts_counter_lbl.text = "%d PTS" % cur_pts
	var tier := RankSystem.get_tier(cur_pts)
	var max_pts := int(tier["max_pts"])
	if max_pts < 0:
		_progress_sub_lbl.text = "Patente Máxima • Apex ∞"
	else:
		var next_idx := mini(RankSystem.get_tier_index(cur_pts) + 1, RankSystem.TIERS.size() - 1)
		var next_name := str(RankSystem.TIERS[next_idx]["name"])
		_progress_sub_lbl.text = "%d / %d PTS • Faltam %d PTS para %s" % [cur_pts, max_pts, maxi(0, max_pts - cur_pts), next_name]
