class_name KillStreakBanner
extends Control
## Banners de Kill Streak estilizados no topo-centro (PRIMEIRO ABATE!, ABATE DUPLO!, ABATE TRIPLO!, IMPARÁVEL!).

var _panel: PanelContainer = null
var _title_lbl: Label = null
var _sub_lbl: Label = null
var _tween: Tween = null
var _streak_count: int = 0
var _last_kill_msec: int = 0


func _ready() -> void:
	name = "KillStreakBanner"
	anchor_left = 0.34
	anchor_right = 0.66
	anchor_top = 0.095
	anchor_bottom = 0.185
	offset_left = 0
	offset_right = 0
	offset_top = 0
	offset_bottom = 0
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.custom_minimum_size = Vector2(310, 56)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.11, 0.20, 0.88)
	sb.border_color = Color("#38BDF8")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.modulate.a = 0.0
	_panel.visible = false
	center.add_child(_panel)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(v)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 20)
	_title_lbl.add_theme_color_override("font_color", Color("#FBBF24"))
	v.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_lbl.add_theme_font_size_override("font_size", 11)
	_sub_lbl.add_theme_color_override("font_color", Color("#E2E8F0"))
	v.add_child(_sub_lbl)


func trigger_kill(total_kills: int, victim_name: String) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_kill_msec <= 12000:
		_streak_count += 1
	else:
		_streak_count = 1
	_last_kill_msec = now

	var title := "ABATE CONFIRMADO!"
	var accent := Color("#38BDF8")
	if total_kills == 1:
		title = "PRIMEIRO ABATE!"
		accent = Color("#38BDF8")
	elif _streak_count == 2:
		title = "ABATE DUPLO!"
		accent = Color("#FBBF24")
	elif _streak_count == 3:
		title = "ABATE TRIPLO!"
		accent = Color("#FB7185")
	elif _streak_count >= 4 or total_kills >= 5:
		title = "IMPARÁVEL!"
		accent = Color("#F472B6")

	show_banner(title, "ELIMINOU %s  •  %d ABATES" % [victim_name.to_upper(), total_kills], accent)
	if SoundManager != null and SoundManager.has_method("play_sfx"):
		SoundManager.play_sfx("headshot" if _streak_count >= 2 else "kill_confirm")


func show_banner(title: String, subtitle: String, accent: Color) -> void:
	if _panel == null:
		return
	var sb := _panel.get_theme_stylebox("panel") as StyleBoxFlat
	if sb != null:
		sb.border_color = accent
	_title_lbl.text = title
	_title_lbl.add_theme_color_override("font_color", accent)
	_sub_lbl.text = subtitle
	_panel.visible = true
	_panel.pivot_offset = _panel.size * 0.5
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_panel.scale = Vector2(0.78, 0.78)
	_panel.modulate.a = 0.0
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(_panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_panel, "modulate:a", 1.0, 0.16)
	_tween.chain().tween_interval(1.85)
	_tween.chain().tween_property(_panel, "modulate:a", 0.0, 0.40)
	_tween.chain().tween_callback(func() -> void:
		if _panel != null:
			_panel.visible = false
	)
