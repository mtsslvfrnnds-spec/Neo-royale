class_name NeoUITheme
extends Object
## Tema visual oficial AAA Sci-Fi Glassmorphism do Neo Royale (v5).
## Painéis escuros translúcidos (#0B1628), bordas luminosas por raridade e alto contraste.

const OVERLAY_BG := Color(0.03, 0.06, 0.12, 0.86)
const PANEL_GLASS := Color(0.055, 0.10, 0.18, 0.96)
const PANEL_INNER := Color(0.075, 0.135, 0.235, 0.94)
const CARD_BG := Color(0.060, 0.114, 0.200, 0.96)
const CARD_BG_ACTIVE := Color(0.085, 0.165, 0.280, 0.98)
const BORDER_CYAN := Color("#38BDF8")
const BORDER_SUBTLE := Color(0.22, 0.36, 0.52, 0.65)
const CYAN_PRIMARY := Color("#0EA5E9")
const CYAN_BRIGHT := Color("#38BDF8")
const TEAL_ACCENT := Color("#16D3C9")
const GOLD := Color("#FACC15")
const AMBER := Color("#F59E0B")
const EMERALD := Color("#10B981")
const EMERALD_BRIGHT := Color("#34D399")
const TEXT_PRIMARY := Color("#F8FAFC")
const TEXT_SECONDARY := Color("#CBD5E1")
const TEXT_MUTED := Color("#94A3B8")

const RARITY_DATA: Dictionary = {
	"comum": {
		"label": "COMUM",
		"color": Color("#94A3B8"),
		"bg": Color(0.11, 0.16, 0.24, 0.95),
		"badge_bg": Color(0.20, 0.26, 0.36, 0.95),
	},
	"raro": {
		"label": "RARO",
		"color": Color("#38BDF8"),
		"bg": Color(0.06, 0.15, 0.26, 0.96),
		"badge_bg": Color(0.06, 0.28, 0.44, 0.95),
	},
	"epico": {
		"label": "ÉPICO",
		"color": Color("#C084FC"),
		"bg": Color(0.14, 0.08, 0.24, 0.96),
		"badge_bg": Color(0.32, 0.14, 0.48, 0.95),
	},
	"lendario": {
		"label": "LENDÁRIO",
		"color": Color("#FACC15"),
		"bg": Color(0.18, 0.13, 0.05, 0.96),
		"badge_bg": Color(0.42, 0.28, 0.04, 0.95),
	},
}


static func normalize_rarity(raw: String) -> String:
	var r := raw.to_lower().strip_edges()
	if r.contains("lend"):
		return "lendario"
	if r.contains("epic") or r.contains("épic"):
		return "epico"
	if r.contains("rar"):
		return "raro"
	return "comum"


static func rarity_color(raw: String) -> Color:
	var key := normalize_rarity(raw)
	return (RARITY_DATA[key] as Dictionary)["color"]


static func rarity_label(raw: String) -> String:
	var key := normalize_rarity(raw)
	return str((RARITY_DATA[key] as Dictionary)["label"])


static func rarity_bg(raw: String) -> Color:
	var key := normalize_rarity(raw)
	return (RARITY_DATA[key] as Dictionary)["bg"]


static func rarity_badge_bg(raw: String) -> Color:
	var key := normalize_rarity(raw)
	return (RARITY_DATA[key] as Dictionary)["badge_bg"]


static func make_box(bg: Color, border: Color = Color(0, 0, 0, 0), border_w: int = 0, radius: int = 12, pad_h: int = 14, pad_v: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func make_rarity_card_box(raw_rarity: String, highlighted: bool = false, radius: int = 14, pad_h: int = 12, pad_v: int = 12) -> StyleBoxFlat:
	var rcol := rarity_color(raw_rarity)
	var sb := make_box(CARD_BG_ACTIVE if highlighted else CARD_BG, rcol if highlighted else rcol.darkened(0.18), 2, radius, pad_h, pad_v)
	sb.border_width_top = 4
	sb.shadow_color = Color(rcol.r, rcol.g, rcol.b, 0.22 if highlighted else 0.10)
	sb.shadow_size = 12 if highlighted else 6
	return sb


static func make_rarity_badge(raw_rarity: String) -> PanelContainer:
	var rcol := rarity_color(raw_rarity)
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.add_theme_stylebox_override("panel", make_box(rarity_badge_bg(raw_rarity), rcol, 1, 6, 8, 2))
	var lbl := Label.new()
	lbl.text = rarity_label(raw_rarity)
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", rcol)
	p.add_child(lbl)
	return p


static func style_cyan_btn(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", make_box(Color("#0284C7"), CYAN_BRIGHT, 2, 10, 14, 8))
	btn.add_theme_stylebox_override("hover", make_box(Color("#0EA5E9"), Color.WHITE, 2, 10, 14, 8))
	btn.add_theme_stylebox_override("pressed", make_box(Color("#0369A1"), CYAN_BRIGHT, 2, 10, 14, 8))
	btn.add_theme_stylebox_override("disabled", make_box(Color(0.14, 0.20, 0.28, 0.8), BORDER_SUBTLE, 1, 10, 14, 8))
	btn.add_theme_color_override("font_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_disabled_color", TEXT_MUTED)


static func style_gold_btn(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", make_box(Color("#D97706"), GOLD, 2, 10, 14, 8))
	btn.add_theme_stylebox_override("hover", make_box(Color("#F59E0B"), Color("#FEF08A"), 2, 10, 14, 8))
	btn.add_theme_stylebox_override("pressed", make_box(Color("#B45309"), GOLD, 2, 10, 14, 8))
	btn.add_theme_stylebox_override("disabled", make_box(Color(0.18, 0.16, 0.14, 0.8), Color("#64748B"), 1, 10, 14, 8))
	btn.add_theme_color_override("font_color", Color("#0B1120"))
	btn.add_theme_color_override("font_hover_color", Color("#0B1120"))
	btn.add_theme_color_override("font_pressed_color", Color("#0B1120"))
	btn.add_theme_color_override("font_disabled_color", TEXT_MUTED)


static func style_emerald_btn(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", make_box(Color("#059669"), EMERALD_BRIGHT, 2, 10, 14, 8))
	btn.add_theme_stylebox_override("hover", make_box(Color("#10B981"), Color("#A7F3D0"), 2, 10, 14, 8))
	btn.add_theme_stylebox_override("pressed", make_box(Color("#047857"), EMERALD_BRIGHT, 2, 10, 14, 8))
	btn.add_theme_stylebox_override("disabled", make_box(Color(0.06, 0.24, 0.20, 0.90), EMERALD, 1, 10, 14, 8))
	btn.add_theme_color_override("font_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", EMERALD_BRIGHT)


static func style_ghost_btn(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", make_box(Color(0.09, 0.16, 0.26, 0.90), BORDER_SUBTLE, 1, 10, 14, 8))
	btn.add_theme_stylebox_override("hover", make_box(Color(0.13, 0.23, 0.36, 0.95), CYAN_BRIGHT, 1, 10, 14, 8))
	btn.add_theme_stylebox_override("pressed", make_box(Color(0.07, 0.13, 0.22, 0.95), CYAN_PRIMARY, 1, 10, 14, 8))
	btn.add_theme_color_override("font_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", CYAN_BRIGHT)


static func style_tab_btn(btn: Button, active: bool) -> void:
	if active:
		style_cyan_btn(btn)
	else:
		style_ghost_btn(btn)


static func create_glass_shell(root: Control, title_text: String, subtitle_text: String, on_close: Callable, accent_col: Color = CYAN_BRIGHT, panel_size: Vector2 = Vector2(1080.0, 628.0)) -> Dictionary:
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP

	var overlay := ColorRect.new()
	overlay.name = "GlassOverlay"
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = OVERLAY_BG
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "GlassPanel"
	panel.custom_minimum_size = panel_size
	var sb := make_box(PANEL_GLASS, accent_col, 2, 16, 24, 20)
	sb.shadow_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.22)
	sb.shadow_size = 24
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var main_v := VBoxContainer.new()
	main_v.add_theme_constant_override("separation", 14)
	panel.add_child(main_v)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	main_v.add_child(header)

	var accent_bar := ColorRect.new()
	accent_bar.custom_minimum_size = Vector2(6, 44)
	accent_bar.color = accent_col
	header.add_child(accent_bar)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)

	var title := Label.new()
	title.text = title_text
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", TEXT_PRIMARY)
	title_box.add_child(title)

	var sub := Label.new()
	sub.text = subtitle_text
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", TEXT_MUTED)
	title_box.add_child(sub)

	var header_extra := HBoxContainer.new()
	header_extra.add_theme_constant_override("separation", 10)
	header.add_child(header_extra)

	var close_btn := Button.new()
	close_btn.name = "CloseButton"
	close_btn.text = "✕  VOLTAR"
	close_btn.custom_minimum_size = Vector2(118, 40)
	close_btn.add_theme_font_size_override("font_size", 13)
	style_ghost_btn(close_btn)
	close_btn.pressed.connect(on_close)
	header.add_child(close_btn)

	# Divider
	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0, 1)
	div.color = Color(accent_col.r, accent_col.g, accent_col.b, 0.35)
	main_v.add_child(div)

	# Body
	var body := VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	main_v.add_child(body)

	# Status footer
	var status_lbl := Label.new()
	status_lbl.name = "StatusLabel"
	status_lbl.text = ""
	status_lbl.add_theme_font_size_override("font_size", 13)
	status_lbl.add_theme_color_override("font_color", CYAN_BRIGHT)
	main_v.add_child(status_lbl)

	return {
		"panel": panel,
		"body": body,
		"header_extra": header_extra,
		"status": status_lbl,
		"close_btn": close_btn,
	}


static func build_catalog_card(item: Dictionary, is_owned: bool, is_equipped: bool, on_action: Callable, card_min_size: Vector2 = Vector2(236, 290)) -> PanelContainer:
	var raw_r := str(item.get("rarity", "comum"))
	var rcol := rarity_color(raw_r)
	var card := PanelContainer.new()
	card.custom_minimum_size = card_min_size
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", make_rarity_card_box(raw_r, is_equipped))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)

	# Top row: Rarity badge + Price/Owned tag
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	vb.add_child(top_row)

	top_row.add_child(make_rarity_badge(raw_r))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(spacer)

	var tag_lbl := Label.new()
	tag_lbl.add_theme_font_size_override("font_size", 11)
	if is_equipped:
		tag_lbl.text = "● ATIVO"
		tag_lbl.add_theme_color_override("font_color", EMERALD_BRIGHT)
	elif is_owned:
		tag_lbl.text = "NA COLEÇÃO"
		tag_lbl.add_theme_color_override("font_color", CYAN_BRIGHT)
	else:
		tag_lbl.text = "🪙 %d" % int(item.get("price", 0))
		tag_lbl.add_theme_color_override("font_color", GOLD)
	top_row.add_child(tag_lbl)

	# Icon showcase frame
	var icon_frame := PanelContainer.new()
	icon_frame.custom_minimum_size = Vector2(0, 128)
	icon_frame.add_theme_stylebox_override("panel", make_box(rarity_bg(raw_r), Color(rcol.r, rcol.g, rcol.b, 0.45), 1, 10, 6, 6))
	vb.add_child(icon_frame)

	var icon_path := str(item.get("icon_path", ""))
	if icon_path != "" and ResourceLoader.exists(icon_path):
		var tr := TextureRect.new()
		tr.texture = load(icon_path)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
		icon_frame.add_child(tr)

	# Title
	var name_lbl := Label.new()
	name_lbl.text = str(item.get("name", "Item"))
	name_lbl.add_theme_font_size_override("font_size", 15)
	name_lbl.add_theme_color_override("font_color", TEXT_PRIMARY)
	name_lbl.clip_text = true
	vb.add_child(name_lbl)

	# Short description
	var desc_lbl := Label.new()
	desc_lbl.text = str(item.get("desc", item.get("description", "")))
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.custom_minimum_size = Vector2(0, 34)
	desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc_lbl.add_theme_font_size_override("font_size", 11)
	desc_lbl.add_theme_color_override("font_color", TEXT_MUTED)
	vb.add_child(desc_lbl)

	# Action button
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 36)
	btn.add_theme_font_size_override("font_size", 12)
	if is_equipped:
		btn.text = "✓  EQUIPADO"
		btn.disabled = true
		style_emerald_btn(btn)
	elif is_owned:
		btn.text = "EQUIPAR"
		style_cyan_btn(btn)
	else:
		var price := int(item.get("price", 0))
		btn.text = "COMPRAR • %d 🪙" % price
		style_gold_btn(btn)
	btn.pressed.connect(func() -> void:
		on_action.call(str(item.get("id", "")))
	)
	vb.add_child(btn)

	return card
