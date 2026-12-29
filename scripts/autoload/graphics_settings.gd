extends Node
## Sistema Oficial de Configurações Gráficas do Neo Royale (Baixo / Médio / Alto / Ultra).
## Aplica ao vivo em WorldEnvironment, SunLight (DirectionalLight3D), Viewport.scaling_3d_scale,
## Engine.max_fps e DistanceOptimizer, com persistência em user://neo_royale_settings.json
## e contador de FPS ao vivo opcional na tela.

signal settings_changed(settings: Dictionary)
signal preset_applied(preset_name: String)

const SETTINGS_PATH := "user://neo_royale_settings.json"
const PRESET_ORDER: Array[String] = ["Baixo", "Médio", "Alto", "Ultra"]
const FPS_OPTIONS: Array[int] = [30, 60, 90, 0]
const RESOLUTION_CFG_PATH := "user://graphics_settings.cfg"
const RESOLUTION_ORDER: Array[String] = ["padrao", "hd", "full_hd", "extremo"]
const RESOLUTION_LABELS: Dictionary = {
	"padrao": "Padrão",
	"hd": "HD",
	"full_hd": "Full HD",
	"extremo": "Extremo",
}
## Resolução / Nitidez: escala 3D (supersampling acima de 100%), FXAA, MSAA e bias de mipmap.
const RESOLUTION_MODES: Dictionary = {
	"padrao": {"scale_3d": 0.70, "fxaa": false, "msaa": Viewport.MSAA_DISABLED, "mipmap_bias": 0.0},
	"hd": {"scale_3d": 1.00, "fxaa": true, "msaa": Viewport.MSAA_2X, "mipmap_bias": 0.0},
	"full_hd": {"scale_3d": 1.25, "fxaa": true, "msaa": Viewport.MSAA_4X, "mipmap_bias": 0.0},
	"extremo": {"scale_3d": 1.50, "fxaa": true, "msaa": Viewport.MSAA_4X, "mipmap_bias": -0.6},
}
const PRESET_RESOLUTION: Dictionary = {
	"Baixo": "padrao",
	"Médio": "hd",
	"Alto": "full_hd",
	"Ultra": "extremo",
}

## Névoa azul distante da Ilha Verde (só afeta o horizonte longe).
const STYLIZED_FOG_DENSITY := 0.00052
const STYLIZED_FOG_COLOR := Color(0.34, 0.72, 0.98, 1.0)
const STYLIZED_FOG_AERIAL := 0.65
const STYLIZED_FOG_SKY_AFFECT := 0.15

const PRESETS: Dictionary = {
	"Baixo": {
		"preset": "Baixo",
		"max_fps": 60,
		"shadows_enabled": false,
		"shadow_quality": "off",
		"shadow_distance": 0.0,
		"shadow_splits": 0,
		"shadow_blur": 1.8,
		"scale_3d": 0.70,
		"resolution_mode": "padrao",
		"foliage_distance": 0.55,
		"fog_enabled": true,
		"fog_simple": true,
		"glow_enabled": false,
		"stable_fps_mode": true,
		"summary": "60 FPS • Sombras OFF • Resolução Padrão (70%) • Folhagem Leve • Shaders Lite",
	},
	"Médio": {
		"preset": "Médio",
		"max_fps": 60,
		"shadows_enabled": true,
		"shadow_quality": "low",
		"shadow_distance": 220.0,
		"shadow_splits": 1,
		"shadow_blur": 1.6,
		"scale_3d": 1.00,
		"resolution_mode": "hd",
		"foliage_distance": 0.80,
		"fog_enabled": true,
		"fog_simple": false,
		"glow_enabled": false,
		"stable_fps_mode": false,
		"summary": "60 FPS • Sombras Suaves • Resolução HD (100%) • Folhagem 80% • Névoa ON",
	},
	"Alto": {
		"preset": "Alto",
		"max_fps": 60,
		"shadows_enabled": true,
		"shadow_quality": "high",
		"shadow_distance": 450.0,
		"shadow_splits": 2,
		"shadow_blur": 1.0,
		"scale_3d": 1.25,
		"resolution_mode": "full_hd",
		"foliage_distance": 1.00,
		"fog_enabled": true,
		"fog_simple": false,
		"glow_enabled": true,
		"stable_fps_mode": false,
		"summary": "60 FPS • Sombras Nítidas • Resolução Full HD (125%) • Folhagem 100% • Glow ON",
	},
	"Ultra": {
		"preset": "Ultra",
		"max_fps": 0,
		"shadows_enabled": true,
		"shadow_quality": "ultra",
		"shadow_distance": 650.0,
		"shadow_splits": 2,
		"shadow_blur": 0.85,
		"scale_3d": 1.50,
		"resolution_mode": "extremo",
		"foliage_distance": 1.35,
		"fog_enabled": true,
		"fog_simple": false,
		"glow_enabled": true,
		"stable_fps_mode": false,
		"summary": "FPS Ilimitado • Sombras Ultra (650m) • Resolução Extremo (150%) • Folhagem 135% • Glow ON",
	},
}

var current: Dictionary = {}
var touch_controls_enabled: bool = false
var camera_fov: float = 78.0
var gyro_mode: String = "off"
var gyro_sensitivity: float = 1.0
var gyro_invert_y: bool = false
var _fps_layer: CanvasLayer = null
var _fps_panel: PanelContainer = null
var _fps_label: Label = null
var _fps_accum: float = 0.0


func _ready() -> void:
	current = _make_default_settings()
	touch_controls_enabled = bool(current.get("touch_controls_enabled", false))
	load_settings()
	_build_fps_overlay()
	_update_fps_overlay_visibility()
	call_deferred("apply_to_scene")


func _process(delta: float) -> void:
	if _fps_panel == null or not _fps_panel.visible:
		return
	_fps_accum += delta
	if _fps_accum >= 0.25:
		_fps_accum = 0.0
		var fps := int(round(Engine.get_frames_per_second()))
		var preset_name := str(current.get("preset", "Alto")).to_upper()
		var scale_pct := int(round(float(current.get("scale_3d", 1.0)) * 100.0))
		var res_label := get_resolution_label(str(current.get("resolution_mode", "hd"))).to_upper()
		var cap_val := int(current.get("max_fps", 60))
		var cap_txt := "MAX" if cap_val <= 0 else str(cap_val)
		if _fps_label:
			_fps_label.text = "FPS: %d/%s  •  %s  •  %s %d%%" % [fps, cap_txt, preset_name, res_label, scale_pct]
			if fps >= 55:
				_fps_label.add_theme_color_override("font_color", Color("#4ADE80"))
			elif fps >= 25:
				_fps_label.add_theme_color_override("font_color", Color("#FACC15"))
			else:
				_fps_label.add_theme_color_override("font_color", Color("#F87171"))


static func is_mobile_platform() -> bool:
	return OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios")


static func detect_default_fps() -> int:
	if DisplayServer.get_name() != "headless":
		var rr := DisplayServer.screen_get_refresh_rate()
		if rr >= 85.0:
			return 90
	return 60


func _make_default_settings() -> Dictionary:
	var is_mob := is_mobile_platform()
	var d: Dictionary = (PRESETS["Baixo"] if is_mob else PRESETS["Alto"]).duplicate(true)
	var auto_fps := detect_default_fps()
	d["max_fps"] = auto_fps
	if is_mob:
		# Preset otimizado para Android/mobile no primeiro boot (60/90 FPS liso, sem MSAA/sombras pesadas/glow).
		d["scale_3d"] = 0.70
		d["resolution_mode"] = "padrao"
		d["shadows_enabled"] = false
		d["glow_enabled"] = false
		d["foliage_distance"] = 0.45
		d["fog_enabled"] = true
		d["fog_simple"] = true
		d["stable_fps_mode"] = true
	d["show_fps"] = is_mob
	d["touch_controls_enabled"] = is_mob
	d["touch_sensitivity"] = 1.0
	d["ads_sensitivity"] = 0.65
	d["hud_opacity"] = 0.90
	d["hud_scale"] = 1.0
	d["auto_loot"] = true
	return d


func get_resolution_label(mode: String) -> String:
	return str(RESOLUTION_LABELS.get(mode, "HD"))


func normalize_resolution_mode(mode: String) -> String:
	var m := mode.strip_edges().to_lower().replace(" ", "_").replace("ã", "a")
	if m == "padrão" or m == "standard" or m == "default":
		m = "padrao"
	elif m == "fullhd" or m == "full-hd":
		m = "full_hd"
	elif m == "extreme" or m == "externo":
		m = "extremo"
	return m if RESOLUTION_MODES.has(m) else "hd"


func set_resolution_mode(mode: String, persist: bool = true, apply_live: bool = true) -> void:
	var m := normalize_resolution_mode(mode)
	current["resolution_mode"] = m
	current["scale_3d"] = float(RESOLUTION_MODES[m]["scale_3d"])
	current["preset"] = _detect_matching_preset()
	_sync_gamestate()
	if apply_live:
		apply_to_scene()
	if persist:
		save_settings()
	settings_changed.emit(current.duplicate(true))


func get_preset_summary(preset_name: String) -> String:
	if PRESETS.has(preset_name):
		return str(PRESETS[preset_name].get("summary", ""))
	return "Configuração Personalizada"


func apply_preset(preset_name: String, persist: bool = true, apply_live: bool = true) -> void:
	if not PRESETS.has(preset_name):
		preset_name = "Alto"
	var show_fps_keep := bool(current.get("show_fps", false))
	var touch_keep := bool(current.get("touch_controls_enabled", touch_controls_enabled))
	current = PRESETS[preset_name].duplicate(true)
	current["show_fps"] = show_fps_keep
	current["touch_controls_enabled"] = touch_keep
	touch_controls_enabled = touch_keep
	_sync_gamestate()
	if apply_live:
		apply_to_scene()
	if persist:
		save_settings()
	preset_applied.emit(preset_name)
	settings_changed.emit(current.duplicate(true))


func set_option(key: String, value: Variant, persist: bool = true, apply_live: bool = true) -> void:
	if key == "preset":
		apply_preset(str(value), persist, apply_live)
		return
	current[key] = value
	if key == "shadows_enabled":
		if bool(value) and float(current.get("shadow_distance", 0.0)) <= 1.0:
			current["shadow_distance"] = 350.0
			current["shadow_quality"] = "high"
			current["shadow_splits"] = 2
	if key == "touch_controls_enabled":
		touch_controls_enabled = bool(value)
	if key == "resolution_mode":
		var m := normalize_resolution_mode(str(value))
		current["resolution_mode"] = m
		current["scale_3d"] = float(RESOLUTION_MODES[m]["scale_3d"])
	if key == "scale_3d":
		# Slider de escala 3D: escolhe o modo de resolução mais próximo.
		var sv := float(value)
		var best := "hd"
		var best_d := INF
		for rm in RESOLUTION_ORDER:
			var dd := absf(float(RESOLUTION_MODES[rm]["scale_3d"]) - sv)
			if dd < best_d:
				best_d = dd
				best = rm
		current["resolution_mode"] = best
		current["scale_3d"] = float(RESOLUTION_MODES[best]["scale_3d"])
	if key == "touch_sensitivity":
		current["touch_sensitivity"] = clampf(float(value), 0.4, 2.5)
	elif key == "ads_sensitivity":
		current["ads_sensitivity"] = clampf(float(value), 0.3, 1.5)
	elif key == "hud_opacity":
		current["hud_opacity"] = clampf(float(value), 0.4, 1.0)
	elif key == "hud_scale":
		current["hud_scale"] = clampf(float(value), 0.8, 1.25)
	elif key == "auto_loot":
		current["auto_loot"] = bool(value)
	var non_gfx_keys := ["show_fps", "preset", "touch_controls_enabled", "touch_sensitivity", "ads_sensitivity", "hud_opacity", "hud_scale", "auto_loot"]
	if not non_gfx_keys.has(key):
		current["preset"] = _detect_matching_preset()
	_sync_gamestate()
	if apply_live:
		apply_to_scene()
	if persist:
		save_settings()
	settings_changed.emit(current.duplicate(true))


func reset_to_defaults(persist: bool = true) -> void:
	current = _make_default_settings()
	_sync_gamestate()
	apply_to_scene()
	if persist:
		save_settings()
	preset_applied.emit("Alto")
	settings_changed.emit(current.duplicate(true))


func _detect_matching_preset() -> String:
	for p_name in PRESET_ORDER:
		var p: Dictionary = PRESETS[p_name]
		if int(current.get("max_fps", 60)) == int(p["max_fps"]) 			and bool(current.get("shadows_enabled", true)) == bool(p["shadows_enabled"]) 			and is_equal_approx(float(current.get("scale_3d", 1.0)), float(p["scale_3d"])) 			and is_equal_approx(float(current.get("foliage_distance", 1.0)), float(p["foliage_distance"])) 			and bool(current.get("fog_enabled", true)) == bool(p["fog_enabled"]) 			and bool(current.get("glow_enabled", true)) == bool(p["glow_enabled"]) 			and bool(current.get("stable_fps_mode", false)) == bool(p["stable_fps_mode"]):
			return p_name
	return "Personalizado"


func set_touch_controls_enabled(enabled: bool, persist: bool = true) -> void:
	set_option("touch_controls_enabled", enabled, persist, true)


func _sync_gamestate() -> void:
	touch_controls_enabled = bool(current.get("touch_controls_enabled", false))
	var gs := get_node_or_null("/root/GameState")
	if gs != null and "settings" in gs:
		gs.settings["graphics_quality"] = str(current.get("preset", "Alto"))
		gs.settings["touch_controls_enabled"] = touch_controls_enabled
		gs.settings["touch_sensitivity"] = float(current.get("touch_sensitivity", 1.0))
		gs.settings["ads_sensitivity"] = float(current.get("ads_sensitivity", 0.65))
		gs.settings["hud_opacity"] = float(current.get("hud_opacity", 0.90))
		gs.settings["hud_scale"] = float(current.get("hud_scale", 1.0))
		gs.settings["auto_loot"] = bool(current.get("auto_loot", true))


func apply_to_scene(root: Node = null) -> void:
	# 1. Engine FPS cap (0 = Ilimitado) + VSync desativado em >= 90 FPS / Ilimitado / Mobile (evita trava em 30 Hz)
	var raw_fps := int(current.get("max_fps", 60))
	if raw_fps <= 0:
		Engine.max_fps = 0
	else:
		Engine.max_fps = clampi(raw_fps, 30, 240)
	if DisplayServer.get_name() != "headless":
		if raw_fps <= 0 or raw_fps >= 90 or is_mobile_platform():
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		else:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)

	# 2. Viewport 3D resolution scaling
	var vp := get_viewport()
	if vp != null:
		_apply_resolution_to_viewport(vp)

	# 3. FPS Counter overlay visibility
	_update_fps_overlay_visibility()

	# 4. Walk scene root for WorldEnvironment, DirectionalLight3D (SunLight) & DistanceOptimizer
	var target_root := root
	if target_root == null and get_tree() != null:
		target_root = get_tree().current_scene
	if target_root == null:
		return

	_apply_recursive(target_root)


func _apply_resolution_to_viewport(vp: Viewport) -> void:
	if vp == null:
		return
	var mode := normalize_resolution_mode(str(current.get("resolution_mode", "hd")))
	var cfg: Dictionary = RESOLUTION_MODES[mode]
	var scale := clampf(float(cfg.get("scale_3d", 1.0)), 0.25, 2.0)
	# Protegido: em headless / alguns drivers o viewport pode limitar os valores.
	if "scaling_3d_scale" in vp:
		vp.scaling_3d_scale = scale
	# FXAA só existe nos renderizadores Forward+/Mobile; no GL Compatibility (usado pelo
	# projeto) a nitidez vem do supersampling (scaling_3d_scale) + MSAA, sem gerar avisos.
	var renderer := str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "forward_plus"))
	if OS.has_feature("mobile"):
		renderer = str(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile", renderer))
	if "screen_space_aa" in vp and renderer != "gl_compatibility":
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if bool(cfg.get("fxaa", true)) else Viewport.SCREEN_SPACE_AA_DISABLED
	if "msaa_3d" in vp:
		vp.msaa_3d = int(cfg.get("msaa", Viewport.MSAA_DISABLED)) as Viewport.MSAA
	if "texture_mipmap_bias" in vp:
		vp.texture_mipmap_bias = float(cfg.get("mipmap_bias", 0.0))


func _apply_recursive(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return

	if node is WorldEnvironment:
		var env: Environment = (node as WorldEnvironment).environment
		if env != null:
			var fog_on := bool(current.get("fog_enabled", true))
			var fog_simple := bool(current.get("fog_simple", false))
			env.fog_enabled = fog_on
			if fog_on:
				# Atmosfera azul distante da Ilha Verde: mantém a densidade/perspectiva aérea
				# definidas pela cena quando ela usa a névoa exponencial estilizada.
				# A Ilha Verde usa névoa exponencial estilizada; preserva (e reforça) os valores
				# autorais da cena: azul só no horizonte distante, primeiro plano sem filtro.
				var stylized_blue := env.fog_mode == Environment.FOG_MODE_EXPONENTIAL
				if stylized_blue:
					env.fog_density = STYLIZED_FOG_DENSITY
					env.fog_light_color = STYLIZED_FOG_COLOR
					env.fog_aerial_perspective = STYLIZED_FOG_AERIAL * (0.8 if fog_simple else 1.0)
					env.fog_sky_affect = STYLIZED_FOG_SKY_AFFECT
					env.fog_sun_scatter = 0.0 if fog_simple else 0.10
				elif fog_simple:
					env.fog_density = 0.0022
					env.fog_aerial_perspective = 0.0
					env.fog_sun_scatter = 0.0
				else:
					env.fog_density = 0.0007
					env.fog_aerial_perspective = 0.35
					env.fog_sun_scatter = 0.08
			env.glow_enabled = bool(current.get("glow_enabled", true))
			var lite_mode := _is_lite_mode()
			if lite_mode:
				env.ssao_enabled = false
				env.ssr_enabled = false
				env.sdfgi_enabled = false
				env.ssil_enabled = false
				env.volumetric_fog_enabled = false
			if env.sky != null and env.sky.sky_material is ShaderMaterial:
				_set_shader_mobile_lite(env.sky.sky_material as ShaderMaterial, lite_mode)

	elif node is OmniLight3D or node is SpotLight3D:
		if _is_lite_mode() and not _is_inside_lobby(node):
			(node as Light3D).visible = false
			(node as Light3D).shadow_enabled = false

	elif node is Camera3D:
		var cam := node as Camera3D
		if _is_lite_mode() and not _is_inside_lobby(node):
			var target_far := 520.0 if cam.name == "DropShipCamera" else 320.0
			if cam.far > target_far:
				cam.far = target_far

	elif node is MeshInstance3D or node is MultiMeshInstance3D:
		_apply_shader_lite_to_geometry(node as GeometryInstance3D, _is_lite_mode())

	elif node is DirectionalLight3D:
		var dl := node as DirectionalLight3D
		var shadows_on := bool(current.get("shadows_enabled", true))
		dl.shadow_enabled = shadows_on
		if shadows_on:
			var dist := float(current.get("shadow_distance", 450.0))
			if dist <= 1.0:
				dist = 350.0
			var splits := int(current.get("shadow_splits", 2))
			if is_mobile_platform():
				# v0.13: no Android limita a distância de sombra e usa um único split (mais barato no gl_compatibility).
				dist = minf(dist, 160.0)
				splits = 0
			dl.directional_shadow_max_distance = dist
			dl.shadow_blur = float(current.get("shadow_blur", 1.0))
			match splits:
				0:
					dl.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
				1:
					dl.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				_:
					dl.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS

	elif node.has_method("set_distance_scale") and "stable_fps_enabled" in node:
		var foliage_scale := clampf(float(current.get("foliage_distance", 1.0)), 0.55, 1.35)
		node.set("stable_fps_enabled", bool(current.get("stable_fps_mode", false)))
		if "target_fps" in node:
			var tfps := int(current.get("max_fps", 60))
			node.set("target_fps", 90 if tfps <= 0 else clampi(tfps, 30, 90))
		node.call("set_distance_scale", foliage_scale)

	for child in node.get_children():
		_apply_recursive(child)


func save_settings(path: String = SETTINGS_PATH) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(current, "	"))
	f.close()
	if path == SETTINGS_PATH:
		_save_resolution_cfg()
	return true


func _save_resolution_cfg() -> void:
	var cfg := ConfigFile.new()
	cfg.load(RESOLUTION_CFG_PATH)
	cfg.set_value("graphics", "resolution_mode", normalize_resolution_mode(str(current.get("resolution_mode", "hd"))))
	cfg.save(RESOLUTION_CFG_PATH)


func load_settings(path: String = SETTINGS_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var raw := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var merged := _make_default_settings()
	var d := parsed as Dictionary
	for k in d.keys():
		merged[k] = d[k]
	current = merged
	_ensure_resolution_mode(d.has("resolution_mode"), path == SETTINGS_PATH)
	_sync_gamestate()
	return true


func _ensure_resolution_mode(had_key: bool, allow_cfg: bool) -> void:
	if had_key:
		var m := normalize_resolution_mode(str(current.get("resolution_mode", "hd")))
		current["resolution_mode"] = m
		current["scale_3d"] = float(RESOLUTION_MODES[m]["scale_3d"])
		return
	if allow_cfg:
		var cfg := ConfigFile.new()
		if cfg.load(RESOLUTION_CFG_PATH) == OK and cfg.has_section_key("graphics", "resolution_mode"):
			var m2 := normalize_resolution_mode(str(cfg.get_value("graphics", "resolution_mode", "hd")))
			current["resolution_mode"] = m2
			current["scale_3d"] = float(RESOLUTION_MODES[m2]["scale_3d"])
			return
	# Saves antigos: mapeia pelo preset (Baixo→Padrão, Médio→HD, Alto→Full HD, Ultra→Extremo).
	var preset := str(current.get("preset", "Alto"))
	var mapped := str(PRESET_RESOLUTION.get(preset, "hd"))
	current["resolution_mode"] = mapped
	current["scale_3d"] = float(RESOLUTION_MODES[mapped]["scale_3d"])


func _build_fps_overlay() -> void:
	_fps_layer = CanvasLayer.new()
	_fps_layer.name = "GraphicsFPSOverlay"
	_fps_layer.layer = 100
	add_child(_fps_layer)

	_fps_panel = PanelContainer.new()
	_fps_panel.name = "FPSCounterPanel"
	_fps_panel.anchor_left = 0.012
	_fps_panel.anchor_top = 0.012
	_fps_panel.anchor_right = 0.21
	_fps_panel.anchor_bottom = 0.050
	_fps_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.09, 0.14, 0.84)
	sb.border_color = Color("#16D3C9")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	_fps_panel.add_theme_stylebox_override("panel", sb)
	_fps_layer.add_child(_fps_panel)

	_fps_label = Label.new()
	_fps_label.name = "FPSCounterLabel"
	_fps_label.text = "FPS: 60  •  ALTO  •  3D 100%"
	_fps_label.add_theme_font_size_override("font_size", 11)
	_fps_label.add_theme_color_override("font_color", Color("#4ADE80"))
	_fps_panel.add_child(_fps_label)


func _update_fps_overlay_visibility() -> void:
	if _fps_panel != null:
		_fps_panel.visible = bool(current.get("show_fps", false))


func _is_lite_mode() -> bool:
	return is_mobile_platform() or str(current.get("preset", "Alto")) == "Baixo"


func _is_inside_lobby(node: Node) -> bool:
	var cur := node
	while cur != null:
		if cur.name == "Lobby" or cur.name == "LobbyRoot":
			return true
		cur = cur.get_parent()
	return false


func _set_shader_mobile_lite(sm: ShaderMaterial, enabled: bool) -> void:
	if sm == null or sm.shader == null:
		return
	if sm.shader.code.find("mobile_lite") != -1:
		sm.set_shader_parameter("mobile_lite", enabled)


func _apply_shader_lite_to_geometry(gi: GeometryInstance3D, enabled: bool) -> void:
	if gi.material_override is ShaderMaterial:
		_set_shader_mobile_lite(gi.material_override as ShaderMaterial, enabled)
	if gi is MeshInstance3D:
		var mi := gi as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var m := mi.get_active_material(s)
				if m is ShaderMaterial:
					_set_shader_mobile_lite(m as ShaderMaterial, enabled)
	elif gi is MultiMeshInstance3D:
		var mmi := gi as MultiMeshInstance3D
		if mmi.multimesh != null and mmi.multimesh.mesh != null:
			for s in range(mmi.multimesh.mesh.get_surface_count()):
				var m := mmi.multimesh.mesh.surface_get_material(s)
				if m is ShaderMaterial:
					_set_shader_mobile_lite(m as ShaderMaterial, enabled)


func get_touch_sensitivity() -> float:
	return clampf(float(current.get("touch_sensitivity", 1.0)), 0.4, 2.5)


func get_ads_sensitivity() -> float:
	return clampf(float(current.get("ads_sensitivity", 0.65)), 0.3, 1.5)


func get_hud_opacity() -> float:
	return clampf(float(current.get("hud_opacity", 0.90)), 0.4, 1.0)


func get_hud_scale() -> float:
	return clampf(float(current.get("hud_scale", 1.0)), 0.8, 1.25)


func is_auto_loot_enabled() -> bool:
	return bool(current.get("auto_loot", true))
