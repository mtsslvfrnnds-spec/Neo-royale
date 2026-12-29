extends Control
const HudLayoutEditorScript := preload("res://scenes/ui/hud_layout_editor.gd")
## Modal de Configurações Oficial do Neo Royale — 3 Abas (Gráficos, Áudio, Controles).
## Integra ao vivo com GraphicsSettings (Baixo / Médio / Alto / Ultra + controles individuais + FPS na tela),
## SoundManager (BGM/SFX) e GameState (sensibilidade, FOV, controles e servidor online).

signal closed
signal logout_requested

var _status_lbl: Label
var _tab_buttons: Dictionary = {}
var _tab_pages: Dictionary = {}
var _active_tab: String = "graficos"

# Graphics Tab controls
var _preset_buttons: Dictionary = {}
var _preset_summary_lbl: Label
var _shadows_chk: CheckButton
var _fog_chk: CheckButton
var _glow_chk: CheckButton
var _stable_fps_chk: CheckButton
var _show_fps_chk: CheckButton
var _touch_controls_chk: CheckButton
var _scale_slider: HSlider
var _scale_val: Label
var _foliage_slider: HSlider
var _foliage_val: Label
var _fps_buttons: Dictionary = {}
var _resolution_buttons: Dictionary = {}
var _syncing_ui: bool = false

# Audio Tab controls
var _bgm_slider: HSlider
var _bgm_val: Label
var _sfx_slider: HSlider
var _sfx_val: Label

# Controls Tab controls
var _ctrl_opt: OptionButton
var _sens_slider: HSlider
var _sens_val: Label
var _fov_slider: HSlider
var _fov_val: Label
var _url_input: LineEdit


func _ready() -> void:
	var shell := NeoTheme.create_screen_shell(
		self,
		"CONFIGURAÇÕES",
		"Gráficos em tempo real (Baixo / Médio / Alto / Ultra), Áudio e Controles",
		_on_close_pressed,
		1080.0,
		630.0
	)
	_status_lbl = shell["status"]
	var body: VBoxContainer = shell["body"]
	body.add_theme_constant_override("separation", 10)

	# 1. Top Navigation Tabs: Gráficos | Áudio | Controles
	var tab_bar := HBoxContainer.new()
	tab_bar.name = "SettingsTabBar"
	tab_bar.add_theme_constant_override("separation", 10)
	body.add_child(tab_bar)

	var tabs := [
		{"id": "graficos", "label": "GRÁFICOS"},
		{"id": "audio", "label": "ÁUDIO"},
		{"id": "controles", "label": "CONTROLES & REDE"},
		{"id": "conta", "label": "CONTA & UPDATE"},
	]
	for t in tabs:
		var tid := str(t["id"])
		var btn := Button.new()
		btn.name = "Tab_" + tid.capitalize()
		btn.text = str(t["label"])
		btn.custom_minimum_size = Vector2(180, 38)
		btn.add_theme_font_size_override("font_size", 14)
		btn.pressed.connect(func() -> void: _select_tab(tid))
		tab_bar.add_child(btn)
		_tab_buttons[tid] = btn

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_bar.add_child(spacer)

	var reset_btn := Button.new()
	reset_btn.name = "ResetDefaultsButton"
	reset_btn.text = "Restaurar Padrão"
	reset_btn.custom_minimum_size = Vector2(150, 36)
	reset_btn.add_theme_font_size_override("font_size", 12)
	NeoTheme.style_secondary_button(reset_btn)
	reset_btn.pressed.connect(_on_reset_defaults)
	tab_bar.add_child(reset_btn)

	# 2. Content Container
	var content_holder := MarginContainer.new()
	content_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(content_holder)

	# v0.13: todas as abas ficam dentro de um ScrollContainer rolável por toque (Android).
	_tab_pages["graficos"] = _wrap_in_touch_scroll(_build_graphics_tab(), "GraphicsScroll")
	_tab_pages["audio"] = _wrap_in_touch_scroll(_build_audio_tab(), "AudioScroll")
	_tab_pages["controles"] = _wrap_in_touch_scroll(_build_controls_tab(), "ControlsScroll")
	_tab_pages["conta"] = _wrap_in_touch_scroll(_build_account_and_updates_tab(), "AccountScroll")

	for tid in _tab_pages.keys():
		var page: Control = _tab_pages[tid]
		page.size_flags_vertical = Control.SIZE_EXPAND_FILL
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		content_holder.add_child(page)

	# 3. Footer Save Bar
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 12)
	body.add_child(footer)

	var note_lbl := Label.new()
	note_lbl.text = "Alterações gráficas são aplicadas imediatamente em Ilha Verde e salvas no dispositivo."
	note_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note_lbl.add_theme_font_size_override("font_size", 12)
	note_lbl.add_theme_color_override("font_color", NeoTheme.SLATE_MUTED)
	footer.add_child(note_lbl)

	var save_btn := Button.new()
	save_btn.name = "SaveSettingsButton"
	save_btn.text = "SALVAR CONFIGURAÇÕES"
	save_btn.custom_minimum_size = Vector2(220, 42)
	save_btn.add_theme_font_size_override("font_size", 14)
	NeoTheme.style_primary_button(save_btn, NeoTheme.CYAN_PRIMARY)
	save_btn.pressed.connect(_on_save_pressed)
	footer.add_child(save_btn)

	_sync_graphics_from_autoload()
	_select_tab("graficos")


func select_tab(tab_id: String) -> void:
	_select_tab(tab_id)


func _select_tab(tab_id: String) -> void:
	_active_tab = tab_id
	for tid in _tab_buttons.keys():
		NeoTheme.style_tab_button(_tab_buttons[tid], tid == tab_id)
	for tid in _tab_pages.keys():
		(_tab_pages[tid] as Control).visible = (tid == tab_id)


func _build_graphics_tab() -> Control:
	var root_v := VBoxContainer.new()
	root_v.name = "GraphicsTab"
	root_v.add_theme_constant_override("separation", 12)

	# Preset Card
	var preset_card := PanelContainer.new()
	preset_card.add_theme_stylebox_override("panel", NeoTheme.make_box(NeoTheme.ICE_BG, Color("#B9DDE6"), 2, 12, 16, 12))
	root_v.add_child(preset_card)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	preset_card.add_child(pv)

	var ph := HBoxContainer.new()
	pv.add_child(ph)

	var pt_lbl := Label.new()
	pt_lbl.text = "PREDEFINIÇÃO DE QUALIDADE GRÁFICA"
	pt_lbl.add_theme_font_size_override("font_size", 13)
	pt_lbl.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
	pt_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ph.add_child(pt_lbl)

	_preset_summary_lbl = Label.new()
	_preset_summary_lbl.name = "PresetSummaryLabel"
	_preset_summary_lbl.text = ""
	_preset_summary_lbl.add_theme_font_size_override("font_size", 12)
	_preset_summary_lbl.add_theme_color_override("font_color", NeoTheme.CYAN_DARK)
	ph.add_child(_preset_summary_lbl)

	var pills_row := HBoxContainer.new()
	pills_row.name = "PresetPillsRow"
	pills_row.add_theme_constant_override("separation", 10)
	pv.add_child(pills_row)

	for p_name in ["Baixo", "Médio", "Alto", "Ultra"]:
		var btn := Button.new()
		btn.name = "Preset_" + p_name
		btn.text = p_name.to_upper()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 40)
		btn.add_theme_font_size_override("font_size", 14)
		btn.pressed.connect(func() -> void: _on_preset_clicked(p_name))
		pills_row.add_child(btn)
		_preset_buttons[p_name] = btn

	# Resolução / Nitidez: Padrão | HD | Full HD | Extremo
	_add_resolution_card(root_v)

	# Two-column grid of individual graphics controls
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 10)
	root_v.add_child(grid)

	# 1. Shadows toggle
	_shadows_chk = _add_toggle_card(grid, "Sombras em Tempo Real", "Sombras dinâmicas do sol (SunLight) no terreno e construções", "ShadowsToggle", func(on: bool) -> void:
		if not _syncing_ui and GraphicsSettings:
			GraphicsSettings.set_option("shadows_enabled", on)
			_sync_graphics_from_autoload()
			_set_status("Sombras: %s" % ("ATIVADAS" if on else "DESATIVADAS"))
	)

	# 2. Foliage & Props distance slider (55% - 135%)
	var fol_pair := _add_slider_card(grid, "Distância de Folhagem / Props", "Escala do DistanceOptimizer na Ilha Verde", "FoliageSlider", 55.0, 135.0, 5.0, 100.0, "%d%%", func(v: float) -> void:
		if not _syncing_ui and GraphicsSettings:
			GraphicsSettings.set_option("foliage_distance", v / 100.0)
			_sync_graphics_from_autoload()
	)
	_foliage_slider = fol_pair[0]
	_foliage_val = fol_pair[1]

	# 3. Atmospheric Fog toggle
	_fog_chk = _add_toggle_card(grid, "Névoa Atmosférica", "Perspectiva aérea azul-celeste no horizonte da ilha", "FogToggle", func(on: bool) -> void:
		if not _syncing_ui and GraphicsSettings:
			GraphicsSettings.set_option("fog_enabled", on)
			GraphicsSettings.set_option("fog_simple", false)
			_sync_graphics_from_autoload()
			_set_status("Névoa Atmosférica: %s" % ("ON" if on else "OFF"))
	)

	# 4. Glow / Bloom toggle
	_glow_chk = _add_toggle_card(grid, "Brilho / Glow HDR", "Realce sutil no céu, propulsores e zona segura", "GlowToggle", func(on: bool) -> void:
		if not _syncing_ui and GraphicsSettings:
			GraphicsSettings.set_option("glow_enabled", on)
			_sync_graphics_from_autoload()
			_set_status("Brilho / Glow: %s" % ("ON" if on else "OFF"))
	)

	# 5. 3D Resolution Scale slider (65% - 100%)
	var sc_pair := _add_slider_card(grid, "Escala de Resolução 3D", "Acompanha a Resolução / Nitidez (85% a 150%)", "Scale3DSlider", 85.0, 150.0, 5.0, 100.0, "%d%%", func(v: float) -> void:
		if not _syncing_ui and GraphicsSettings:
			GraphicsSettings.set_option("scale_3d", v / 100.0)
			_sync_graphics_from_autoload()
	)
	_scale_slider = sc_pair[0]
	_scale_val = sc_pair[1]

	# 6. FPS Limit Selector (30 / 60 / 90 / 120)
	_add_fps_limit_card(grid)

	# 7. Stable FPS Mode toggle
	_stable_fps_chk = _add_toggle_card(grid, "Modo FPS Estável (Mobile)", "Ajusta distância automaticamente se o FPS cair abaixo da meta", "StableFPSToggle", func(on: bool) -> void:
		if not _syncing_ui and GraphicsSettings:
			GraphicsSettings.set_option("stable_fps_mode", on)
			_sync_graphics_from_autoload()
			_set_status("Modo FPS Estável: %s" % ("ATIVADO" if on else "DESATIVADO"))
	)

	# 8. Show Live FPS Counter toggle
	_show_fps_chk = _add_toggle_card(grid, "Mostrar FPS na Tela", "Exibe contador de FPS em tempo real no canto da tela", "ShowFPSToggle", func(on: bool) -> void:
		if not _syncing_ui and GraphicsSettings:
			GraphicsSettings.set_option("show_fps", on)
			_set_status("Contador de FPS na tela: %s" % ("VISÍVEL" if on else "OCULTO"))
	)

	return root_v


func _build_audio_tab() -> Control:
	var v := VBoxContainer.new()
	v.name = "AudioTab"
	v.add_theme_constant_override("separation", 12)

	var s: Dictionary = GameState.settings if GameState else {}
	var bgm_pair := _add_slider_card(v, "Volume da Música (BGM)", "Trilha sonora do Lobby e menu principal", "BgmSlider", 0.0, 100.0, 1.0, float(s.get("music_volume", 70.0)), "%d%%", func(val: float) -> void:
		if GameState:
			GameState.settings["music_volume"] = val
		if SoundManager:
			SoundManager.apply_volumes()
	)
	_bgm_slider = bgm_pair[0]
	_bgm_val = bgm_pair[1]

	var sfx_pair := _add_slider_card(v, "Volume dos Efeitos (SFX)", "Cliques, abates, alertas de Safe Zone e habilidades da Heroína", "SfxSlider", 0.0, 100.0, 1.0, float(s.get("sfx_volume", 85.0)), "%d%%", func(val: float) -> void:
		if GameState:
			GameState.settings["sfx_volume"] = val
		if SoundManager:
			SoundManager.apply_volumes()
	)
	_sfx_slider = sfx_pair[0]
	_sfx_val = sfx_pair[1]

	return v


func _build_controls_tab() -> Control:
	var v := VBoxContainer.new()
	v.name = "ControlsTab"
	v.add_theme_constant_override("separation", 10)

	var g: Dictionary = GraphicsSettings.current if GraphicsSettings else {}
	var s: Dictionary = GameState.settings if GameState else {}

	# 1. Mobile Touch Controls + Auto-Loot toggles side by side
	var top_toggles := GridContainer.new()
	top_toggles.columns = 2
	top_toggles.add_theme_constant_override("h_separation", 10)
	top_toggles.add_theme_constant_override("v_separation", 8)
	v.add_child(top_toggles)

	_touch_controls_chk = _add_toggle_card(top_toggles, "Controles Touch (Mobile)", "Joystick e botões na tela (automático no Android)", "TouchControlsToggle", func(on: bool) -> void:
		if not _syncing_ui and GraphicsSettings:
			GraphicsSettings.set_option("touch_controls_enabled", on)
			_set_status("Controles Touch: %s" % ("LIGADO" if on else "DESLIGADO"))
	)
	if _touch_controls_chk and GraphicsSettings:
		_touch_controls_chk.button_pressed = bool(g.get("touch_controls_enabled", GraphicsSettings.touch_controls_enabled))
		_touch_controls_chk.text = "ON" if _touch_controls_chk.button_pressed else "OFF"

	var auto_loot_chk := _add_toggle_card(top_toggles, "Auto-Loot Inteligente", "Coleta munição, kits médicos e escudo ao passar perto", "AutoLootToggle", func(on: bool) -> void:
		if not _syncing_ui and GraphicsSettings:
			GraphicsSettings.set_option("auto_loot", on)
			_set_status("Auto-Loot Inteligente: %s" % ("ATIVADO" if on else "DESATIVADO"))
	)
	auto_loot_chk.button_pressed = bool(g.get("auto_loot", true))
	auto_loot_chk.text = "ON" if auto_loot_chk.button_pressed else "OFF"

	# 2. Touch Camera Sensitivity (0.4x - 2.5x)
	var cur_touch_sens := int(round(float(g.get("touch_sensitivity", 1.0)) * 100.0))
	var touch_pair := _add_slider_card(v, "Sensibilidade da Câmera (Toque)", "Velocidade ao girar a câmera arrastando o dedo na tela (40% a 250%)", "TouchSensSlider", 40.0, 250.0, 5.0, float(cur_touch_sens), "%d%%", func(val: float) -> void:
		if not _syncing_ui and GraphicsSettings:
			GraphicsSettings.set_option("touch_sensitivity", val / 100.0)
			_set_status("Sensibilidade da Câmera (Toque): %.2fx" % (val / 100.0))
	)
	_sens_slider = touch_pair[0]
	_sens_val = touch_pair[1]

	# 3. ADS Sensitivity (0.3x - 1.5x)
	var cur_ads_sens := int(round(float(g.get("ads_sensitivity", 0.65)) * 100.0))
	_add_slider_card(v, "Sensibilidade na Mira (ADS)", "Precisão ao mirar com a arma apontada (30% a 150%)", "AdsSensSlider", 30.0, 150.0, 5.0, float(cur_ads_sens), "%d%%", func(val: float) -> void:
		if not _syncing_ui and GraphicsSettings:
			GraphicsSettings.set_option("ads_sensitivity", val / 100.0)
			_set_status("Sensibilidade na Mira (ADS): %.2fx" % (val / 100.0))
	)

	# 4. Mobile HUD Opacity (40% - 100%)
	var cur_opacity := int(round(float(g.get("hud_opacity", 0.90)) * 100.0))
	_add_slider_card(v, "Opacidade da HUD Mobile", "Transparência do joystick e botões touch durante o combate (40% a 100%)", "HudOpacitySlider", 40.0, 100.0, 5.0, float(cur_opacity), "%d%%", func(val: float) -> void:
		if not _syncing_ui and GraphicsSettings:
			GraphicsSettings.set_option("hud_opacity", val / 100.0)
			_set_status("Opacidade da HUD Mobile: %d%%" % int(round(val)))
	)

	# 4b. Campo de Visão (FOV: 60° - 105°)
	var cur_fov := clampf(float(g.get("camera_fov", GraphicsSettings.camera_fov if GraphicsSettings else 78.0)), 60.0, 105.0)
	var fov_pair := _add_slider_card(v, "Campo de Visão (FOV)", "Aumente ou diminua o ângulo de visão da câmera na partida (60° a 105°)", "CameraFovSlider", 60.0, 105.0, 1.0, cur_fov, "%d°", func(val: float) -> void:
		if not _syncing_ui and GraphicsSettings:
			GraphicsSettings.set_option("camera_fov", val)
			if GameState:
				GameState.settings["fov"] = val
			_set_status("Campo de Visão (FOV): %d°" % int(round(val)))
	)
	_fov_slider = fov_pair[0]
	_fov_val = fov_pair[1]

	# 4c. Giroscópio (Desligado / Sempre Ativo / Só Mirando) + Sensibilidade + Inverter Y
	var gyro_card := PanelContainer.new()
	gyro_card.name = "GyroscopeCard"
	gyro_card.add_theme_stylebox_override("panel", NeoUITheme.make_box(Color(0.05, 0.10, 0.19, 0.90), Color("#38BDF8"), 1, 10, 14, 10))
	v.add_child(gyro_card)
	var gv := VBoxContainer.new()
	gv.add_theme_constant_override("separation", 8)
	gyro_card.add_child(gv)
	var gh := HBoxContainer.new()
	gh.add_theme_constant_override("separation", 10)
	gv.add_child(gh)
	var g_info := VBoxContainer.new()
	g_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gh.add_child(g_info)
	var g_title := Label.new()
	g_title.text = "Giroscópio (Mira por Movimento)"
	g_title.add_theme_font_size_override("font_size", 13)
	g_title.add_theme_color_override("font_color", Color("#F8FAFC"))
	g_info.add_child(g_title)
	var g_desc := Label.new()
	g_desc.text = "Mova o celular para mirar com precisão (Desligado, Sempre Ativo ou Só Mirando)"
	g_desc.add_theme_font_size_override("font_size", 11)
	g_desc.add_theme_color_override("font_color", Color("#94A3B8"))
	g_info.add_child(g_desc)

	var gyro_btns_box := HBoxContainer.new()
	gyro_btns_box.add_theme_constant_override("separation", 6)
	gh.add_child(gyro_btns_box)
	var cur_gyro_mode := str(g.get("gyro_mode", GraphicsSettings.gyro_mode if GraphicsSettings else "off"))
	var gyro_btn_map := {}
	var refresh_gyro_btns := func(active_mode: String) -> void:
		for mkey in gyro_btn_map.keys():
			var b: Button = gyro_btn_map[mkey]
			if mkey == active_mode:
				NeoUITheme.style_cyan_btn(b)
			else:
				b.add_theme_stylebox_override("normal", NeoUITheme.make_box(Color(0.08, 0.14, 0.24, 0.90), Color("#334155"), 1, 8, 10, 6))
				b.add_theme_color_override("font_color", Color("#CBD5E1"))
	for gspec in [["off", "DESLIGADO"], ["always", "SEMPRE"], ["ads_only", "SÓ MIRANDO"]]:
		var gb := Button.new()
		gb.name = "GyroMode_" + str(gspec[0])
		gb.text = str(gspec[1])
		gb.custom_minimum_size = Vector2(96, 32)
		gb.add_theme_font_size_override("font_size", 11)
		var mode_val: String = str(gspec[0])
		gb.pressed.connect(func() -> void:
			if SoundManager:
				SoundManager.play_sfx("ui_click")
			if GraphicsSettings:
				GraphicsSettings.set_option("gyro_mode", mode_val)
			refresh_gyro_btns.call(mode_val)
			_set_status("Giroscópio: %s" % str(gspec[1]))
		)
		gyro_btns_box.add_child(gb)
		gyro_btn_map[mode_val] = gb
	refresh_gyro_btns.call(cur_gyro_mode)

	var cur_gyro_sens := int(round(float(g.get("gyro_sensitivity", GraphicsSettings.gyro_sensitivity if GraphicsSettings else 1.0)) * 100.0))
	_add_slider_card(gv, "Sensibilidade do Giroscópio", "Velocidade da câmera ao inclinar o celular (20% a 300%)", "GyroSensSlider", 20.0, 300.0, 5.0, float(cur_gyro_sens), "%d%%", func(val: float) -> void:
		if not _syncing_ui and GraphicsSettings:
			GraphicsSettings.set_option("gyro_sensitivity", val / 100.0)
			_set_status("Sensibilidade do Giroscópio: %.2fx" % (val / 100.0))
	)

	var gyro_inv_chk := _add_toggle_card(gv, "Inverter Eixo Y do Giroscópio", "Inverte inclinação para cima/baixo no giroscópio", "GyroInvertYToggle", func(on: bool) -> void:
		if not _syncing_ui and GraphicsSettings:
			GraphicsSettings.set_option("gyro_invert_y", on)
			_set_status("Inverter Y do Giroscópio: %s" % ("LIGADO" if on else "DESLIGADO"))
	)
	gyro_inv_chk.button_pressed = bool(g.get("gyro_invert_y", false))
	gyro_inv_chk.text = "ON" if gyro_inv_chk.button_pressed else "OFF"

	# 5. HUD Button Scale (70% - 220%)
	var cur_scale := int(round(clampf(float(g.get("hud_scale", 1.15)), 0.70, 2.20) * 100.0))
	_add_slider_card(v, "Escala dos Botões da HUD", "Tamanho ergonômico dos botões e joystick no celular (70% a 220%)", "HudScaleSlider", 70.0, 220.0, 5.0, float(cur_scale), "%d%%", func(val: float) -> void:
		if not _syncing_ui and GraphicsSettings:
			GraphicsSettings.set_option("hud_scale", val / 100.0)
			_set_status("Escala dos Botões da HUD: %d%%" % int(round(val)))
	)

	# 6. Editor de HUD Customizável (arrastar botões, tamanho e opacidade)
	var hud_ed_card := PanelContainer.new()
	hud_ed_card.name = "CustomizeHudCard"
	hud_ed_card.add_theme_stylebox_override("panel", NeoUITheme.make_box(Color(0.05, 0.12, 0.22, 0.90), Color("#38BDF8"), 1, 10, 14, 10))
	v.add_child(hud_ed_card)
	var heh := HBoxContainer.new()
	heh.add_theme_constant_override("separation", 12)
	hud_ed_card.add_child(heh)
	var he_v := VBoxContainer.new()
	he_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	he_v.add_theme_constant_override("separation", 2)
	heh.add_child(he_v)
	var he_t := Label.new()
	he_t.text = "Layout dos Botões na Tela (HUD Mobile)"
	he_t.add_theme_font_size_override("font_size", 13)
	he_t.add_theme_color_override("font_color", Color("#F8FAFC"))
	he_v.add_child(he_t)
	var he_d := Label.new()
	he_d.text = "Arraste Joystick, Atirar, Mira, Jetpack, Slide e Habilidade para onde preferir"
	he_d.add_theme_font_size_override("font_size", 11)
	he_d.add_theme_color_override("font_color", Color("#94A3B8"))
	he_v.add_child(he_d)
	var he_btn := Button.new()
	he_btn.name = "OpenHudEditorButton"
	he_btn.text = "PERSONALIZAR HUD"
	he_btn.custom_minimum_size = Vector2(180, 36)
	NeoUITheme.style_cyan_btn(he_btn)
	he_btn.pressed.connect(func() -> void:
		var ed: Control = HudLayoutEditorScript.new()
		ed.layout_saved.connect(func(_ly: Dictionary) -> void:
			_set_status("Layout customizado da HUD salvo!")
		)
		add_child(ed)
	)
	heh.add_child(he_btn)

	# Keep server URL input for compatibility
	var url_card := PanelContainer.new()
	url_card.add_theme_stylebox_override("panel", NeoTheme.make_box(NeoTheme.WHITE_CARD, Color("#CDE4EC"), 1, 10, 14, 8))
	v.add_child(url_card)
	var uh := HBoxContainer.new()
	uh.add_theme_constant_override("separation", 10)
	url_card.add_child(uh)
	var ul := Label.new()
	ul.text = "URL do Servidor Online"
	ul.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ul.add_theme_font_size_override("font_size", 13)
	ul.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
	uh.add_child(ul)
	_url_input = LineEdit.new()
	_url_input.name = "ServerUrlInput"
	_url_input.text = str(s.get("server_url", "https://estimated-early-proceedings-police.trycloudflare.com"))
	_url_input.custom_minimum_size = Vector2(300, 32)
	uh.add_child(_url_input)

	return v


func _add_toggle_card(parent: Node, title: String, desc: String, node_name: String, on_toggled: Callable) -> CheckButton:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", NeoTheme.make_box(NeoTheme.WHITE_CARD, Color("#CDE4EC"), 1, 10, 14, 9))
	parent.add_child(card)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	card.add_child(h)

	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", 2)
	h.add_child(tv)

	var t_lbl := Label.new()
	t_lbl.text = title
	t_lbl.add_theme_font_size_override("font_size", 14)
	t_lbl.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
	tv.add_child(t_lbl)

	var d_lbl := Label.new()
	d_lbl.text = desc
	d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d_lbl.add_theme_font_size_override("font_size", 11)
	d_lbl.add_theme_color_override("font_color", NeoTheme.SLATE_MUTED)
	tv.add_child(d_lbl)

	var chk := CheckButton.new()
	chk.name = node_name
	chk.custom_minimum_size = Vector2(96, 34)
	chk.add_theme_font_size_override("font_size", 12)
	chk.add_theme_stylebox_override("normal", NeoTheme.make_box(Color("#E2EEF3"), Color("#94B8C7"), 1, 10, 10, 4))
	chk.add_theme_stylebox_override("hover", NeoTheme.make_box(Color("#D4EAF2"), NeoTheme.CYAN_PRIMARY, 2, 10, 10, 4))
	chk.add_theme_stylebox_override("pressed", NeoTheme.make_box(NeoTheme.CYAN_PRIMARY, NeoTheme.CYAN_BRIGHT, 2, 10, 10, 4))
	chk.add_theme_stylebox_override("hover_pressed", NeoTheme.make_box(NeoTheme.CYAN_PRIMARY.lightened(0.08), Color.WHITE, 2, 10, 10, 4))
	chk.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
	chk.add_theme_color_override("font_hover_color", NeoTheme.SLATE_DARK)
	chk.add_theme_color_override("font_pressed_color", Color.WHITE)
	chk.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	chk.text = "OFF"
	chk.toggled.connect(func(on: bool) -> void:
		chk.text = "ON" if on else "OFF"
		on_toggled.call(on)
	)
	h.add_child(chk)
	return chk


func _add_slider_card(parent: Node, title: String, desc: String, node_name: String, min_v: float, max_v: float, step_v: float, cur_v: float, fmt: String, on_changed: Callable) -> Array:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", NeoTheme.make_box(NeoTheme.WHITE_CARD, Color("#CDE4EC"), 1, 10, 14, 9))
	parent.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	card.add_child(v)

	var top_h := HBoxContainer.new()
	v.add_child(top_h)

	var t_lbl := Label.new()
	t_lbl.text = title
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.add_theme_font_size_override("font_size", 14)
	t_lbl.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
	top_h.add_child(t_lbl)

	var val_lbl := Label.new()
	val_lbl.text = fmt % int(round(cur_v))
	val_lbl.add_theme_font_size_override("font_size", 13)
	val_lbl.add_theme_color_override("font_color", NeoTheme.CYAN_DARK)
	top_h.add_child(val_lbl)

	var d_lbl := Label.new()
	d_lbl.text = desc
	d_lbl.add_theme_font_size_override("font_size", 11)
	d_lbl.add_theme_color_override("font_color", NeoTheme.SLATE_MUTED)
	v.add_child(d_lbl)

	var sl := HSlider.new()
	sl.name = node_name
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = cur_v
	sl.value_changed.connect(func(nv: float) -> void:
		val_lbl.text = fmt % int(round(nv))
		on_changed.call(nv)
	)
	v.add_child(sl)
	return [sl, val_lbl]


func _add_resolution_card(parent: Node) -> void:
	var card := PanelContainer.new()
	card.name = "ResolutionCard"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", NeoTheme.make_box(NeoTheme.WHITE_CARD, Color("#CDE4EC"), 1, 10, 14, 8))
	parent.add_child(card)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	card.add_child(h)

	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", 2)
	h.add_child(tv)

	var t_lbl := Label.new()
	t_lbl.name = "ResolutionTitle"
	t_lbl.text = "Resolução (Nitidez)"
	t_lbl.add_theme_font_size_override("font_size", 14)
	t_lbl.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
	tv.add_child(t_lbl)

	var d_lbl := Label.new()
	d_lbl.text = "Padrão 85% (bateria) • HD 100% • Full HD 125% • Extremo 150% + texturas nítidas"
	d_lbl.add_theme_font_size_override("font_size", 11)
	d_lbl.add_theme_color_override("font_color", NeoTheme.SLATE_MUTED)
	tv.add_child(d_lbl)

	var row := HBoxContainer.new()
	row.name = "ResolutionModeRow"
	row.add_theme_constant_override("separation", 8)
	h.add_child(row)

	var modes := [
		{"id": "padrao", "label": "Padrão"},
		{"id": "hd", "label": "HD"},
		{"id": "full_hd", "label": "Full HD"},
		{"id": "extremo", "label": "Extremo"},
	]
	for m in modes:
		var mid := str(m["id"])
		var btn := Button.new()
		btn.name = "Resolution_" + mid
		btn.text = str(m["label"])
		btn.custom_minimum_size = Vector2(104, 36)
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(func() -> void:
			if GraphicsSettings:
				GraphicsSettings.set_resolution_mode(mid)
				_sync_graphics_from_autoload()
				_set_status("Resolução (Nitidez): %s" % str(m["label"]).to_upper())
		)
		row.add_child(btn)
		_resolution_buttons[mid] = btn


func _add_fps_limit_card(parent: Node) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", NeoTheme.make_box(NeoTheme.WHITE_CARD, Color("#CDE4EC"), 1, 10, 14, 9))
	parent.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)

	var t_lbl := Label.new()
	t_lbl.text = "Limite de FPS"
	t_lbl.add_theme_font_size_override("font_size", 14)
	t_lbl.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
	v.add_child(t_lbl)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	v.add_child(h)

	for fps_val in [30, 60, 90, 0]:
		var btn := Button.new()
		btn.name = "FPS_Unlimited" if fps_val == 0 else ("FPS_%d" % fps_val)
		btn.text = "Ilimitado" if fps_val == 0 else ("%d FPS" % fps_val)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 32)
		btn.add_theme_font_size_override("font_size", 12)
		var fv_cap: int = fps_val
		btn.pressed.connect(func() -> void:
			if GraphicsSettings:
				GraphicsSettings.set_option("max_fps", fv_cap)
				_sync_graphics_from_autoload()
				_set_status("Limite de FPS: %s (VSync otimizado)." % ("Ilimitado" if fv_cap == 0 else ("%d FPS" % fv_cap)))
		)
		h.add_child(btn)
		_fps_buttons[fps_val] = btn


func _on_preset_clicked(preset_name: String) -> void:
	if GraphicsSettings:
		GraphicsSettings.apply_preset(preset_name)
	_sync_graphics_from_autoload()
	_set_status("Predefinição gráfica '%s' aplicada ao vivo!" % preset_name)


func _sync_graphics_from_autoload() -> void:
	if GraphicsSettings == null:
		return
	_syncing_ui = true
	var g: Dictionary = GraphicsSettings.current
	var active_preset := str(g.get("preset", "Alto"))

	for p_name in _preset_buttons.keys():
		NeoTheme.style_tab_button(_preset_buttons[p_name], p_name == active_preset)

	if _preset_summary_lbl:
		_preset_summary_lbl.text = GraphicsSettings.get_preset_summary(active_preset)

	if _shadows_chk:
		_shadows_chk.button_pressed = bool(g.get("shadows_enabled", true))
		_shadows_chk.text = "ON" if _shadows_chk.button_pressed else "OFF"
	if _fog_chk:
		_fog_chk.button_pressed = bool(g.get("fog_enabled", true))
		_fog_chk.text = "ON" if _fog_chk.button_pressed else "OFF"
	if _glow_chk:
		_glow_chk.button_pressed = bool(g.get("glow_enabled", true))
		_glow_chk.text = "ON" if _glow_chk.button_pressed else "OFF"
	if _stable_fps_chk:
		_stable_fps_chk.button_pressed = bool(g.get("stable_fps_mode", false))
		_stable_fps_chk.text = "ON" if _stable_fps_chk.button_pressed else "OFF"
	if _show_fps_chk:
		_show_fps_chk.button_pressed = bool(g.get("show_fps", false))
		_show_fps_chk.text = "ON" if _show_fps_chk.button_pressed else "OFF"
	if _touch_controls_chk:
		var t_on := bool(g.get("touch_controls_enabled", GraphicsSettings.touch_controls_enabled))
		_touch_controls_chk.button_pressed = t_on
		_touch_controls_chk.text = "Ligado" if t_on else "Desligado"

	var sc_pct := int(round(float(g.get("scale_3d", 1.0)) * 100.0))
	if _scale_slider:
		_scale_slider.value = float(sc_pct)
	if _scale_val:
		_scale_val.text = "%d%%" % sc_pct

	var fol_pct := int(round(float(g.get("foliage_distance", 1.0)) * 100.0))
	if _foliage_slider:
		_foliage_slider.value = float(fol_pct)
	if _foliage_val:
		_foliage_val.text = "%d%%" % fol_pct

	var cur_res := str(g.get("resolution_mode", "full_hd"))
	for rid in _resolution_buttons.keys():
		NeoTheme.style_tab_button(_resolution_buttons[rid], str(rid) == cur_res)

	var cur_fps := int(g.get("max_fps", 60))
	if cur_fps > 90:
		cur_fps = 0
	for fps_val in _fps_buttons.keys():
		NeoTheme.style_tab_button(_fps_buttons[fps_val], int(fps_val) == cur_fps)

	_syncing_ui = false


func _on_reset_defaults() -> void:
	if GraphicsSettings:
		GraphicsSettings.reset_to_defaults()
	_sync_graphics_from_autoload()
	_set_status("Configurações gráficas restauradas para o padrão (Alto).")


func _on_save_pressed() -> void:
	if GraphicsSettings:
		GraphicsSettings.save_settings()
		GraphicsSettings.apply_to_scene()
	if GameState:
		var updated := {
			"graphics_quality": str(GraphicsSettings.current.get("preset", "Alto")) if GraphicsSettings else "Alto",
		}
		if _ctrl_opt:
			updated["control_mode"] = _ctrl_opt.get_item_text(_ctrl_opt.selected)
		if _sens_slider:
			updated["sensitivity"] = _sens_slider.value
		if _fov_slider:
			updated["fov"] = _fov_slider.value
		if _bgm_slider:
			updated["music_volume"] = _bgm_slider.value
		if _sfx_slider:
			updated["sfx_volume"] = _sfx_slider.value
		if _url_input:
			var new_srv := _url_input.text.strip_edges()
			var oc := get_node_or_null("/root/OnlineClient")
			if oc != null and oc.has_method("set_base_url") and new_srv != "":
				oc.call("set_base_url", new_srv)
				new_srv = str(oc.get("base_url"))
				_url_input.text = new_srv
			if new_srv != "":
				updated["server_url"] = new_srv
		GameState.update_settings(updated)
	if SoundManager:
		SoundManager.apply_volumes()
		SoundManager.play_sfx("click")
	_set_status("✓ Configurações salvas e aplicadas em tempo real!")


func _set_status(msg: String) -> void:
	if _status_lbl:
		_status_lbl.text = msg


func _on_close_pressed() -> void:
	if SoundManager:
		SoundManager.play_sfx("click")
	closed.emit()
	queue_free()


func _build_account_and_updates_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 14)
	scroll.add_child(vb)

	# Card 1: Conta & ID Permanente
	var acc_card := PanelContainer.new()
	var asb := StyleBoxFlat.new()
	asb.bg_color = Color("#0F1D36")
	asb.border_color = Color("#38BDF8")
	asb.set_border_width_all(2)
	asb.set_corner_radius_all(12)
	asb.content_margin_left = 18
	asb.content_margin_right = 18
	asb.content_margin_top = 14
	asb.content_margin_bottom = 14
	acc_card.add_theme_stylebox_override("panel", asb)
	vb.add_child(acc_card)

	var avb := VBoxContainer.new()
	avb.add_theme_constant_override("separation", 8)
	acc_card.add_child(avb)

	var atitle := Label.new()
	atitle.text = "MINHA CONTA NEO ROYALE"
	atitle.add_theme_font_size_override("font_size", 16)
	atitle.add_theme_color_override("font_color", Color("#38BDF8"))
	avb.add_child(atitle)

	var uname := GameState.account_username if (GameState != null and GameState.account_username != "") else (GameState.player_name if GameState != null else "Jogador")
	var acc_id := GameState.account_id if (GameState != null and GameState.account_id != "") else "NR-XXXX"
	var acc_info := Label.new()
	acc_info.name = "SettingsAccountInfoLabel"
	acc_info.text = "Usuário: %s   •   ID Permanente: %s" % [uname, acc_id]
	acc_info.add_theme_font_size_override("font_size", 15)
	acc_info.add_theme_color_override("font_color", Color("#FACC15"))
	avb.add_child(acc_info)

	var acc_btns := HBoxContainer.new()
	acc_btns.add_theme_constant_override("separation", 10)
	avb.add_child(acc_btns)

	var copy_id_btn := Button.new()
	copy_id_btn.text = "COPIAR MEU ID"
	copy_id_btn.custom_minimum_size = Vector2(150, 38)
	NeoTheme.style_primary_button(copy_id_btn, NeoTheme.CYAN_PRIMARY)
	copy_id_btn.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(acc_id)
		_set_status("ID %s copiado para a área de transferência!" % acc_id)
	)
	acc_btns.add_child(copy_id_btn)

	var logout_btn := Button.new()
	logout_btn.name = "LogoutAccountButton"
	logout_btn.text = "TROCAR CONTA / SAIR"
	logout_btn.custom_minimum_size = Vector2(190, 38)
	NeoTheme.style_secondary_button(logout_btn)
	logout_btn.pressed.connect(func() -> void:
		if GameState != null:
			GameState.logout_account()
		logout_requested.emit()
		_on_close_pressed()
	)
	acc_btns.add_child(logout_btn)

	# Card 2: Atualizações In-App (sem desinstalar)
	var upd_card := PanelContainer.new()
	var usb := StyleBoxFlat.new()
	usb.bg_color = Color("#0F1D36")
	usb.border_color = Color("#4ADE80")
	usb.set_border_width_all(2)
	usb.set_corner_radius_all(12)
	usb.content_margin_left = 18
	usb.content_margin_right = 18
	usb.content_margin_top = 14
	usb.content_margin_bottom = 14
	upd_card.add_theme_stylebox_override("panel", usb)
	vb.add_child(upd_card)

	var uvb := VBoxContainer.new()
	uvb.add_theme_constant_override("separation", 8)
	upd_card.add_child(uvb)

	var utitle := Label.new()
	utitle.text = "ATUALIZAÇÃO DO JOGO (atualizar.js)"
	utitle.add_theme_font_size_override("font_size", 16)
	utitle.add_theme_color_override("font_color", Color("#4ADE80"))
	uvb.add_child(utitle)

	var cur_ver := str(ProjectSettings.get_setting("application/config/version", "0.12.0"))
	var udesc := Label.new()
	udesc.text = "Versão instalada: v%s  •  Pacote: com.novastudio.neoroyale\nNovas versões são instaladas por cima automaticamente, mantendo sua conta e configurações." % cur_ver
	udesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	udesc.add_theme_font_size_override("font_size", 13)
	udesc.add_theme_color_override("font_color", Color("#CBD5E1"))
	uvb.add_child(udesc)

	var upd_status_lbl := Label.new()
	upd_status_lbl.name = "UpdaterStatusLabel"
	upd_status_lbl.text = "Toque abaixo para checar se existe uma versão mais nova no GitHub Releases."
	upd_status_lbl.add_theme_font_size_override("font_size", 13)
	upd_status_lbl.add_theme_color_override("font_color", Color("#94A3B8"))
	uvb.add_child(upd_status_lbl)

	var upd_btns := HBoxContainer.new()
	upd_btns.add_theme_constant_override("separation", 10)
	uvb.add_child(upd_btns)

	var check_btn := Button.new()
	check_btn.name = "CheckUpdatesButton"
	check_btn.text = "VERIFICAR ATUALIZAÇÕES"
	check_btn.custom_minimum_size = Vector2(230, 42)
	NeoTheme.style_primary_button(check_btn, NeoTheme.CYAN_PRIMARY)
	check_btn.pressed.connect(func() -> void:
		var upd := get_node_or_null("/root/UpdaterSystem")
		if upd == null:
			upd_status_lbl.text = "Serviço de atualização indisponível."
			return
		upd_status_lbl.text = "Verificando GitHub Releases e servidor..."
		upd_status_lbl.add_theme_color_override("font_color", Color("#38BDF8"))
		if not upd.is_connected("update_available", _on_settings_update_available):
			upd.connect("update_available", _on_settings_update_available)
		if not upd.is_connected("update_not_available", _on_settings_update_not_available):
			upd.connect("update_not_available", _on_settings_update_not_available)
		if not upd.is_connected("update_check_failed", _on_settings_update_failed):
			upd.connect("update_check_failed", _on_settings_update_failed)
		upd.call("check_for_updates", false)
	)
	check_btn.text = "VERIFICAR AGORA"
	upd_btns.add_child(check_btn)

	var dl_btn := Button.new()
	dl_btn.name = "DownloadUpdateInAppButton"
	dl_btn.text = "BAIXAR NO APP"
	dl_btn.custom_minimum_size = Vector2(190, 42)
	NeoTheme.style_primary_button(dl_btn, Color("#16A34A"))
	dl_btn.pressed.connect(func() -> void:
		var upd := get_node_or_null("/root/UpdaterSystem")
		if upd == null:
			upd_status_lbl.text = "Serviço de atualização indisponível."
			return
		if bool(upd.get("has_update")):
			upd.call("start_download_with_ui", self, upd.get("latest_update_info"))
		else:
			upd_status_lbl.text = "Verificando antes de baixar..."
			_pending_download_after_check = true
			upd.call("check_for_updates", false)
	)
	upd_btns.add_child(dl_btn)

	var auto_toggle := CheckButton.new()
	auto_toggle.name = "AutoCheckUpdatesToggle"
	auto_toggle.text = "Verificar atualizações automaticamente ao abrir"
	auto_toggle.add_theme_font_size_override("font_size", 13)
	var upd0 := get_node_or_null("/root/UpdaterSystem")
	auto_toggle.button_pressed = bool(upd0.call("is_auto_check_enabled")) if upd0 != null else true
	auto_toggle.toggled.connect(func(on: bool) -> void:
		var upd := get_node_or_null("/root/UpdaterSystem")
		if upd != null:
			upd.call("set_auto_check_enabled", on)
		_set_status("Verificação automática de atualizações %s." % ("ativada" if on else "desativada"))
	)
	uvb.add_child(auto_toggle)

	var src_lbl := Label.new()
	src_lbl.text = "Fontes: servidor (/api/atualizar · atualizar.js) → GitHub Releases → atualizar.json. O download acontece dentro do jogo, com barra de progresso."
	src_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	src_lbl.add_theme_font_size_override("font_size", 11)
	src_lbl.add_theme_color_override("font_color", Color("#64748B"))
	uvb.add_child(src_lbl)

	return scroll


var _pending_download_after_check: bool = false


func _on_settings_update_available(info: Dictionary) -> void:
	var lbl := find_child("UpdaterStatusLabel", true, false) as Label
	var size_txt := ""
	var sz := int(info.get("file_size_bytes", 0))
	if sz > 0:
		size_txt = " (%s)" % ("%.1f MB" % (float(sz) / 1048576.0)).replace(".", ",")
	if lbl != null:
		lbl.text = "Nova versão %s disponível%s! Toque em BAIXAR NO APP." % [str(info.get("version", "")), size_txt]
		lbl.add_theme_color_override("font_color", Color("#4ADE80"))
	var upd := get_node_or_null("/root/UpdaterSystem")
	if upd == null:
		return
	if _pending_download_after_check:
		_pending_download_after_check = false
		upd.call("start_download_with_ui", self, info)
	else:
		upd.call("show_update_modal", self, info)


func _on_settings_update_not_available(ver: String) -> void:
	_pending_download_after_check = false
	var lbl := find_child("UpdaterStatusLabel", true, false) as Label
	if lbl != null:
		lbl.text = "Você já está na versão mais recente (v%s)!" % ver
		lbl.add_theme_color_override("font_color", Color("#4ADE80"))


func _on_settings_update_failed(reason: String) -> void:
	_pending_download_after_check = false
	var lbl := find_child("UpdaterStatusLabel", true, false) as Label
	if lbl != null:
		lbl.text = reason
		lbl.add_theme_color_override("font_color", Color("#FBBF24"))

# ── v0.13: rolagem por toque nas abas de Configurações ─────────────────────────
var _scroll_touch_idx: int = -1
var _scroll_touch_start: Vector2 = Vector2.ZERO
var _scroll_touch_last: Vector2 = Vector2.ZERO
var _scroll_touch_active: bool = false
var _scroll_touch_on_slider: bool = false
var _scroll_touch_horizontal: bool = false
var _scroll_target: ScrollContainer = null
const SCROLL_DRAG_THRESHOLD := 10.0


func _wrap_in_touch_scroll(content: Control, scroll_name: String) -> ScrollContainer:
	var scroll: ScrollContainer = null
	if content is ScrollContainer:
		scroll = content as ScrollContainer
	else:
		scroll = ScrollContainer.new()
		scroll.add_child(content)
		content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.name = scroll_name
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	_make_scroll_passthrough(scroll)
	return scroll


## Labels, painéis e containers decorativos deixam o arraste vertical chegar ao ScrollContainer.
func _make_scroll_passthrough(node: Node) -> void:
	for child in node.get_children():
		if child is Control:
			var c := child as Control
			var interactive := c is BaseButton or c is Slider or c is LineEdit or c is TextEdit or c is ScrollContainer or c is ItemList or c is TabBar
			if not interactive and c.mouse_filter == Control.MOUSE_FILTER_STOP:
				c.mouse_filter = Control.MOUSE_FILTER_PASS
		_make_scroll_passthrough(child)


func _active_scroll() -> ScrollContainer:
	var page: Control = _tab_pages.get(_active_tab, null)
	if page is ScrollContainer and page.is_visible_in_tree():
		return page as ScrollContainer
	return null


func _slider_under(node: Node, pos: Vector2) -> bool:
	if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree():
		return false
	if node is Slider:
		var c := node as Control
		if Rect2(Vector2.ZERO, c.size).has_point(c.get_global_transform_with_canvas().affine_inverse() * pos):
			return true
	if for_each_child_is_slider_check(node, pos):
		return true
	return false


func for_each_child_is_slider_check(node: Node, pos: Vector2) -> bool:
	for child in node.get_children():
		if _slider_under(child, pos):
			return true
	return false


func _scroll_max(scroll: ScrollContainer) -> int:
	var bar := scroll.get_v_scroll_bar()
	return int(maxf(0.0, bar.max_value - bar.page))


## Arraste vertical explícito: garante rolagem no Android mesmo começando em cima de
## sliders, botões ou painéis. Arraste horizontal sobre um HSlider continua ajustando o slider.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		if te.pressed and not te.canceled:
			var scroll := _active_scroll()
			if scroll != null and _scroll_touch_idx == -1 and scroll.get_global_rect().has_point(te.position) and _scroll_max(scroll) > 0:
				_scroll_touch_idx = te.index
				_scroll_touch_start = te.position
				_scroll_touch_last = te.position
				_scroll_touch_active = false
				_scroll_touch_horizontal = false
				_scroll_touch_on_slider = _slider_under(scroll, te.position)
				_scroll_target = scroll
		elif te.index == _scroll_touch_idx:
			_scroll_touch_idx = -1
			_scroll_touch_active = false
			_scroll_target = null
	elif event is InputEventScreenDrag:
		var de := event as InputEventScreenDrag
		if de.index != _scroll_touch_idx or _scroll_target == null or not is_instance_valid(_scroll_target):
			return
		var total := de.position - _scroll_touch_start
		if not _scroll_touch_active and not _scroll_touch_horizontal:
			if _scroll_touch_on_slider:
				if absf(total.x) > SCROLL_DRAG_THRESHOLD and absf(total.x) > absf(total.y):
					_scroll_touch_horizontal = true
					return
				if absf(total.y) > SCROLL_DRAG_THRESHOLD and absf(total.y) > absf(total.x) * 1.2:
					_scroll_touch_active = true
					_scroll_touch_last = de.position
			elif total.length() > SCROLL_DRAG_THRESHOLD:
				if absf(total.y) >= absf(total.x):
					_scroll_touch_active = true
					_scroll_touch_last = de.position
				else:
					_scroll_touch_horizontal = true
		if _scroll_touch_horizontal:
			return
		if _scroll_touch_active:
			var dy := de.position.y - _scroll_touch_last.y
			_scroll_touch_last = de.position
			_scroll_target.scroll_vertical = clampi(_scroll_target.scroll_vertical - int(round(dy)), 0, _scroll_max(_scroll_target))
			get_viewport().set_input_as_handled()
