class_name NeoTheme
extends Object
## Paleta e utilitários Sci-Fi Glassmorphism escuro do Neo Royale (v5) — compatível com todas as telas.

const CYAN_PRIMARY := Color("#0EA5E9")
const CYAN_BRIGHT := Color("#38BDF8")
const CYAN_DARK := Color("#38BDF8")
const SLATE_DARK := Color("#F8FAFC")
const SLATE_MID := Color("#CBD5E1")
const SLATE_MUTED := Color("#94A3B8")
const WHITE_PANEL := Color(0.055, 0.10, 0.18, 0.96)
const WHITE_CARD := Color(0.075, 0.135, 0.235, 0.95)
const ICE_BG := Color(0.068, 0.125, 0.215, 0.95)
const PINK_ACCENT := Color("#F472B6")
const GOLD_ACCENT := Color("#FACC15")
const GREEN_OK := Color("#10B981")


static func make_box(bg: Color, border: Color = Color(0, 0, 0, 0), border_w: int = 0, radius: int = 10, pad_h: int = 12, pad_v: int = 8) -> StyleBoxFlat:
	# Convert legacy light colors automatically to dark glass if any caller still passes hardcoded white/ice
	var final_bg := bg
	if final_bg.r > 0.80 and final_bg.g > 0.80 and final_bg.b > 0.80 and final_bg.a > 0.5:
		final_bg = WHITE_CARD
	var final_border := border
	if final_border == Color("#B9DDE6") or final_border == Color("#D5EAF0"):
		final_border = Color(0.22, 0.42, 0.62, 0.70)
	return NeoUITheme.make_box(final_bg, final_border, border_w, radius, pad_h, pad_v)


static func style_primary_button(btn: Button, bg: Color = CYAN_PRIMARY) -> void:
	if bg == GOLD_ACCENT or bg == Color("#F59E0B") or bg == Color("#D97706"):
		NeoUITheme.style_gold_btn(btn)
		return
	if bg == GREEN_OK or bg == Color("#19B87A") or bg == Color("#10B981"):
		NeoUITheme.style_emerald_btn(btn)
		return
	var sb_n := NeoUITheme.make_box(bg, bg.lightened(0.25), 2, 10, 16, 9)
	var sb_h := NeoUITheme.make_box(bg.lightened(0.14), Color.WHITE, 2, 10, 16, 9)
	var sb_p := NeoUITheme.make_box(bg.darkened(0.14), bg.lightened(0.20), 2, 10, 16, 9)
	var sb_d := NeoUITheme.make_box(Color(0.13, 0.19, 0.27, 0.85), Color(0.25, 0.34, 0.45, 0.6), 1, 10, 16, 9)
	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_p)
	btn.add_theme_stylebox_override("disabled", sb_d)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", NeoUITheme.TEXT_MUTED)


static func style_secondary_button(btn: Button) -> void:
	NeoUITheme.style_ghost_btn(btn)


static func style_tab_button(btn: Button, active: bool) -> void:
	NeoUITheme.style_tab_btn(btn, active)


static func create_screen_shell(root: Control, title_text: String, subtitle_text: String, on_close: Callable, panel_w: float = 1080.0, panel_h: float = 628.0) -> Dictionary:
	return NeoUITheme.create_glass_shell(root, title_text, subtitle_text, on_close, NeoUITheme.CYAN_BRIGHT, Vector2(panel_w, panel_h))


static func style_lobby_overlay_button(btn: Button, bg: Color, border: Color = Color(0, 0, 0, 0), font_col: Color = Color.WHITE, radius: int = 8, pad_h: int = 10, pad_v: int = 6) -> void:
	var bw := 1 if border.a > 0.01 else 0
	btn.add_theme_stylebox_override("normal", NeoUITheme.make_box(bg, border, bw, radius, pad_h, pad_v))
	btn.add_theme_stylebox_override("hover", NeoUITheme.make_box(bg.lightened(0.10), border.lightened(0.15) if bw > 0 else NeoUITheme.CYAN_BRIGHT, 1, radius, pad_h, pad_v))
	btn.add_theme_stylebox_override("pressed", NeoUITheme.make_box(bg.darkened(0.10), border, bw, radius, pad_h, pad_v))
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", font_col)


static func style_close_button(btn: Button) -> void:
	NeoUITheme.style_ghost_btn(btn)
