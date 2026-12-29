extends CanvasLayer
## Autoload SceneTransition — Transições suaves com tela de loading NOVA STUDIO / NEO ROYALE
## e carregamento assíncrono via ResourceLoader.load_threaded_request (sem travar no Android).

const ECLIPSE_TEX_PATH := "res://assets/ui/nova_studio_ring_white.png"
const FADE_IN_SEC := 0.22
const FADE_OUT_SEC := 0.26

const LOADING_TIPS: Array[String] = [
	"Dica: Aperte Agachar correndo para dar Slide tático!",
	"Dica: Arraste o lado direito da tela para girar a câmera!",
	"Dica: Use o Jetpack no ar para ganhar altura ou dar Dash!",
	"Dica: Fique dentro da Safe Zone ciano para evitar dano da Tempestade!",
	"Dica: Toque no botão MIRA para aumentar a precisão a longa distância!",
]

var _root: Control = null
var _bg: ColorRect = null
var _eclipse_rect: TextureRect = null
var _title_lbl: Label = null
var _dest_lbl: Label = null
var _progress_bar: ProgressBar = null
var _pct_lbl: Label = null
var _tip_lbl: Label = null

var _is_transitioning: bool = false
var _target_scene: String = ""
var _loading_active: bool = false
var _displayed_progress: float = 0.0
var _pulse_time: float = 0.0
var _tip_timer: float = 0.0
var _tip_index: int = 0
var _preview_mode: bool = false


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_root.visible = false
	_root.modulate.a = 0.0


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "TransitionRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	_bg = ColorRect.new()
	_bg.name = "Backdrop"
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.color = Color(0.03, 0.05, 0.09, 1.0)
	_root.add_child(_bg)

	# Subtle top cyan accent hairline
	var top_line := ColorRect.new()
	top_line.anchor_left = 0.0
	top_line.anchor_right = 1.0
	top_line.anchor_top = 0.0
	top_line.anchor_bottom = 0.0
	top_line.offset_bottom = 3.0
	top_line.color = Color(0.086, 0.827, 0.788, 0.85)
	top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(top_line)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(560.0, 0.0)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 16)
	center.add_child(vbox)

	# White Eclipse Symbol (NOVA STUDIO)
	var emblem_wrap := CenterContainer.new()
	emblem_wrap.custom_minimum_size = Vector2(132.0, 132.0)
	vbox.add_child(emblem_wrap)

	_eclipse_rect = TextureRect.new()
	_eclipse_rect.name = "EclipseSymbol"
	_eclipse_rect.custom_minimum_size = Vector2(120.0, 120.0)
	_eclipse_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_eclipse_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_eclipse_rect.pivot_offset = Vector2(60.0, 60.0)
	if ResourceLoader.exists(ECLIPSE_TEX_PATH):
		_eclipse_rect.texture = load(ECLIPSE_TEX_PATH) as Texture2D
	emblem_wrap.add_child(_eclipse_rect)

	_title_lbl = Label.new()
	_title_lbl.name = "BrandHeader"
	_title_lbl.text = "NOVA STUDIO  •  NEO ROYALE"
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 15)
	_title_lbl.add_theme_color_override("font_color", Color(0.66, 0.80, 0.92, 0.88))
	vbox.add_child(_title_lbl)

	_dest_lbl = Label.new()
	_dest_lbl.name = "DestinationLabel"
	_dest_lbl.text = "CARREGANDO ILHA VERDE..."
	_dest_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dest_lbl.add_theme_font_size_override("font_size", 26)
	_dest_lbl.add_theme_color_override("font_color", Color("#F8FAFC"))
	vbox.add_child(_dest_lbl)

	# Progress bar container
	var bar_box := VBoxContainer.new()
	bar_box.add_theme_constant_override("separation", 6)
	vbox.add_child(bar_box)

	_progress_bar = ProgressBar.new()
	_progress_bar.name = "LoadingProgressBar"
	_progress_bar.custom_minimum_size = Vector2(520.0, 16.0)
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.value = 0.0
	_progress_bar.show_percentage = false
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.08, 0.13, 0.21, 0.95)
	bg_sb.border_color = Color(0.16, 0.34, 0.48, 0.85)
	bg_sb.set_border_width_all(1)
	bg_sb.set_corner_radius_all(8)
	_progress_bar.add_theme_stylebox_override("background", bg_sb)
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = Color("#16D3C9")
	fill_sb.set_corner_radius_all(7)
	_progress_bar.add_theme_stylebox_override("fill", fill_sb)
	bar_box.add_child(_progress_bar)

	_pct_lbl = Label.new()
	_pct_lbl.name = "ProgressPercentLabel"
	_pct_lbl.text = "0%"
	_pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pct_lbl.add_theme_font_size_override("font_size", 13)
	_pct_lbl.add_theme_color_override("font_color", Color("#38BDF8"))
	bar_box.add_child(_pct_lbl)

	# Tip pill at bottom of stack
	var tip_panel := PanelContainer.new()
	tip_panel.name = "TipPanel"
	var tip_sb := StyleBoxFlat.new()
	tip_sb.bg_color = Color(0.06, 0.11, 0.18, 0.88)
	tip_sb.border_color = Color(0.086, 0.827, 0.788, 0.38)
	tip_sb.set_border_width_all(1)
	tip_sb.set_corner_radius_all(10)
	tip_sb.content_margin_left = 18
	tip_sb.content_margin_right = 18
	tip_sb.content_margin_top = 10
	tip_sb.content_margin_bottom = 10
	tip_panel.add_theme_stylebox_override("panel", tip_sb)
	vbox.add_child(tip_panel)

	_tip_lbl = Label.new()
	_tip_lbl.name = "TipLabel"
	_tip_lbl.text = LOADING_TIPS[0]
	_tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_lbl.add_theme_font_size_override("font_size", 14)
	_tip_lbl.add_theme_color_override("font_color", Color("#E2E8F0"))
	tip_panel.add_child(_tip_lbl)


func _label_for_scene(scene_path: String) -> String:
	var lower := scene_path.to_lower()
	if lower.contains("ilha_verde"):
		return "CARREGANDO ILHA VERDE..."
	if lower.contains("lobby"):
		return "ENTRANDO NO LOBBY..."
	if lower.contains("victory"):
		return "CARREGANDO RESULTADOS..."
	if lower.contains("arena"):
		return "CARREGANDO ARENA..."
	return "CARREGANDO..."


func is_transitioning() -> bool:
	return _is_transitioning


## Troca de cena com fade suave e loading assíncrono (fallback síncrono em --headless).
func change_scene(scene_path: String, label_override: String = "") -> void:
	if _is_transitioning:
		return
	if DisplayServer.get_name() == "headless":
		get_tree().change_scene_to_file(scene_path)
		return

	_preview_mode = false
	_is_transitioning = true
	_target_scene = scene_path
	_displayed_progress = 0.0
	_tip_timer = 0.0
	_tip_index = randi() % LOADING_TIPS.size()

	_dest_lbl.text = label_override if not label_override.is_empty() else _label_for_scene(scene_path)
	_tip_lbl.text = LOADING_TIPS[_tip_index]
	_progress_bar.value = 0.0
	_pct_lbl.text = "0%"
	_root.visible = true
	_root.modulate.a = 0.0

	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 1.0, FADE_IN_SEC).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_callback(_begin_threaded_load)


func _begin_threaded_load() -> void:
	var err := ResourceLoader.load_threaded_request(_target_scene)
	if err != OK:
		get_tree().change_scene_to_file(_target_scene)
		_finish_fade_out()
		return
	_loading_active = true


func _process(delta: float) -> void:
	if not _root.visible:
		return

	_pulse_time += delta
	if _eclipse_rect != null:
		var s := 1.0 + sin(_pulse_time * 3.2) * 0.055
		_eclipse_rect.scale = Vector2(s, s)
		_eclipse_rect.modulate.a = 0.86 + sin(_pulse_time * 3.2) * 0.14

	if _preview_mode:
		return

	_tip_timer += delta
	if _tip_timer >= 2.8:
		_tip_timer = 0.0
		_tip_index = (_tip_index + 1) % LOADING_TIPS.size()
		_tip_lbl.text = LOADING_TIPS[_tip_index]

	if not _loading_active:
		return

	var prog: Array = []
	var status := ResourceLoader.load_threaded_get_status(_target_scene, prog)
	var raw_pct: float = float(prog[0]) * 100.0 if prog.size() > 0 else _displayed_progress
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		raw_pct = 100.0

	_displayed_progress = lerpf(_displayed_progress, maxf(_displayed_progress, raw_pct), clampf(delta * 10.0, 0.0, 1.0))
	if status == ResourceLoader.THREAD_LOAD_LOADED and _displayed_progress >= 96.0:
		_displayed_progress = 100.0
	_progress_bar.value = _displayed_progress
	_pct_lbl.text = "%d%%" % int(round(_displayed_progress))

	if status == ResourceLoader.THREAD_LOAD_LOADED and _displayed_progress >= 99.5:
		_loading_active = false
		var packed := ResourceLoader.load_threaded_get(_target_scene) as PackedScene
		if packed != null:
			get_tree().change_scene_to_packed(packed)
		else:
			get_tree().change_scene_to_file(_target_scene)
		call_deferred("_finish_fade_out")
	elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_loading_active = false
		get_tree().change_scene_to_file(_target_scene)
		call_deferred("_finish_fade_out")


func _finish_fade_out() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, FADE_OUT_SEC).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		_root.visible = false
		_is_transitioning = false
	)


## Helper para capturas de validação visual da tela de loading.
func show_preview_state(label_text: String = "CARREGANDO ILHA VERDE...", progress_pct: float = 68.0, tip_idx: int = 0) -> void:
	_preview_mode = true
	_is_transitioning = false
	_loading_active = false
	_dest_lbl.text = label_text
	_progress_bar.value = clampf(progress_pct, 0.0, 100.0)
	_pct_lbl.text = "%d%%" % int(round(clampf(progress_pct, 0.0, 100.0)))
	_tip_lbl.text = LOADING_TIPS[clampi(tip_idx, 0, LOADING_TIPS.size() - 1)]
	_root.visible = true
	_root.modulate.a = 1.0


func hide_preview_state() -> void:
	_preview_mode = false
	_root.visible = false
	_root.modulate.a = 0.0
