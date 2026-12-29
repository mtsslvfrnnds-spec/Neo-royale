class_name QuickBackpackOverlay
extends Control
## Mochila Rápida In-Game (Backpack) — painel translúcido compacto para armas, munição e consumíveis.

signal closed()

var player_ref: Node = null
var _content_box: VBoxContainer = null
var _auto_loot_lbl: Label = null


func _ready() -> void:
	name = "QuickBackpackOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.06, 0.12, 0.55)
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if (ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed) or (ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed):
			close_backpack()
	)
	add_child(dim)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -260
	panel.offset_right = 260
	panel.offset_top = -195
	panel.offset_bottom = 195
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.11, 0.19, 0.94)
	sb.border_color = Color("#38BDF8")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)

	var hdr := HBoxContainer.new()
	v.add_child(hdr)

	var title := Label.new()
	title.text = "MOCHILA TÁTICA"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color("#38BDF8"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(38, 34)
	close_btn.pressed.connect(close_backpack)
	hdr.add_child(close_btn)

	_auto_loot_lbl = Label.new()
	_auto_loot_lbl.add_theme_font_size_override("font_size", 11)
	_auto_loot_lbl.add_theme_color_override("font_color", Color("#4ADE80"))
	v.add_child(_auto_loot_lbl)

	_content_box = VBoxContainer.new()
	_content_box.add_theme_constant_override("separation", 8)
	_content_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_content_box)


func open_backpack() -> void:
	visible = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	refresh()


func close_backpack() -> void:
	visible = false
	closed.emit()


func refresh() -> void:
	if _content_box == null:
		return
	for ch in _content_box.get_children():
		ch.queue_free()

	var auto_on := GraphicsSettings.is_auto_loot_enabled() if GraphicsSettings and GraphicsSettings.has_method("is_auto_loot_enabled") else true
	if _auto_loot_lbl != null:
		_auto_loot_lbl.text = "AUTO-LOOT INTELIGENTE: %s (configurável em Controles)" % ("ATIVO" if auto_on else "DESLIGADO")
		_auto_loot_lbl.add_theme_color_override("font_color", Color("#4ADE80") if auto_on else Color("#94A3B8"))

	if player_ref == null or not is_instance_valid(player_ref):
		return

	# Weapons section
	var w_hdr := Label.new()
	w_hdr.text = "ARMAS EQUIPADAS"
	w_hdr.add_theme_font_size_override("font_size", 12)
	w_hdr.add_theme_color_override("font_color", Color("#94A3B8"))
	_content_box.add_child(w_hdr)

	var slots = player_ref.get("weapon_slots")
	var active_idx: int = int(player_ref.get("active_slot")) if "active_slot" in player_ref else 0
	if slots is Array:
		for i in range(slots.size()):
			var w: Dictionary = slots[i]
			var row := _make_row_panel(i == active_idx)
			_content_box.add_child(row)
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 10)
			row.add_child(h)
			var info := Label.new()
			var wname := str(w.get("name", "Vazio"))
			var ammo := int(w.get("ammo", 0))
			var reserve := int(w.get("reserve", 0))
			info.text = "SLOT %d  •  %s  (%d / %d)" % [i + 1, wname, ammo, reserve]
			info.add_theme_font_size_override("font_size", 13)
			info.add_theme_color_override("font_color", Color.WHITE)
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(info)
			var btn := Button.new()
			btn.text = "EQUIPADA" if i == active_idx else "EQUIPAR"
			btn.disabled = (i == active_idx)
			btn.custom_minimum_size = Vector2(94, 32)
			var idx_copy := i
			btn.pressed.connect(func() -> void:
				if player_ref != null and player_ref.has_method("switch_weapon"):
					player_ref.call("switch_weapon", idx_copy)
					refresh()
			)
			h.add_child(btn)

	# Consumables & Status
	var c_hdr := Label.new()
	c_hdr.text = "SUPRIMENTOS & CONSUMÍVEIS"
	c_hdr.add_theme_font_size_override("font_size", 12)
	c_hdr.add_theme_color_override("font_color", Color("#94A3B8"))
	_content_box.add_child(c_hdr)

	var c_row := _make_row_panel(false)
	_content_box.add_child(c_row)
	var ch_box := HBoxContainer.new()
	ch_box.add_theme_constant_override("separation", 10)
	c_row.add_child(ch_box)

	var cons = player_ref.get("consumable_slot")
	var c_name := "Kit Médico / Escudo"
	var c_count := 0
	if cons is Dictionary and not cons.is_empty():
		c_name = str(cons.get("name", "Kit Médico"))
		c_count = int(cons.get("count", 1))
	var hp_val := int(player_ref.get("hp")) if "hp" in player_ref else 100
	var sh_val := int(round(float(player_ref.get("shield")))) if "shield" in player_ref else 0

	var c_lbl := Label.new()
	c_lbl.text = "%s (x%d)  •  HP %d  •  ESC %d" % [c_name, c_count, hp_val, sh_val]
	c_lbl.add_theme_font_size_override("font_size", 13)
	c_lbl.add_theme_color_override("font_color", Color("#E2E8F0"))
	c_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch_box.add_child(c_lbl)

	var use_btn := Button.new()
	use_btn.text = "USAR AGORA"
	use_btn.disabled = (c_count <= 0)
	use_btn.custom_minimum_size = Vector2(106, 32)
	use_btn.pressed.connect(func() -> void:
		if player_ref != null and player_ref.has_method("trigger_touch_action"):
			player_ref.call("trigger_touch_action", "consumable")
			refresh()
	)
	ch_box.add_child(use_btn)


func _make_row_panel(highlight: bool) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.18, 0.30, 0.85) if highlight else Color(0.08, 0.14, 0.23, 0.78)
	sb.border_color = Color("#38BDF8") if highlight else Color(0.30, 0.45, 0.60, 0.45)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	p.add_theme_stylebox_override("panel", sb)
	return p
