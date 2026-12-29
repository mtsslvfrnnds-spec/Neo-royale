extends Control
## Modal de Correio (Inbox) com presente de boas-vindas resgatável.

signal closed

var _list_box: VBoxContainer
var _status_lbl: Label


func _ready() -> void:
	var shell := NeoTheme.create_screen_shell(
		self,
		"CORREIO",
		"Avisos da Equipe Neo Royale e presentes da Temporada 05",
		_on_close_pressed
	)
	_status_lbl = shell["status"]
	var body: VBoxContainer = shell["body"]

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_list_box)

	if GameState:
		GameState.mail_updated.connect(_rebuild)

	_rebuild()


func _rebuild() -> void:
	if _list_box == null or not GameState:
		return
	for c in _list_box.get_children():
		c.queue_free()

	for m in GameState.mail_messages:
		var mid: String = str(m["id"])
		var claimed: bool = bool(m["claimed"])
		var r_coins: int = int(m["reward_coins"])
		var r_gems: int = int(m["reward_gems"])
		var has_gift: bool = r_coins > 0 or r_gems > 0

		var card := PanelContainer.new()
		card.add_theme_stylebox_override(
			"panel",
			NeoTheme.make_box(NeoTheme.WHITE_CARD, NeoTheme.CYAN_PRIMARY if (has_gift and not claimed) else Color("#CBE5EC"), 2, 12, 16, 12)
		)
		_list_box.add_child(card)

		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		card.add_child(h)

		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 4)
		h.add_child(v)

		var subj := Label.new()
		subj.text = str(m["subject"])
		subj.add_theme_font_size_override("font_size", 16)
		subj.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
		v.add_child(subj)

		var meta := Label.new()
		meta.text = "De: %s  •  %s" % [str(m["sender"]), str(m["date"])]
		meta.add_theme_font_size_override("font_size", 11)
		meta.add_theme_color_override("font_color", NeoTheme.CYAN_DARK)
		v.add_child(meta)

		var b := Label.new()
		b.text = str(m["body"])
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", 13)
		b.add_theme_color_override("font_color", NeoTheme.SLATE_MID)
		v.add_child(b)

		if has_gift:
			var btn := Button.new()
			btn.name = "ClaimMail_" + mid
			btn.custom_minimum_size = Vector2(170, 40)
			if claimed:
				btn.text = "✓ RESGATADO"
				btn.disabled = true
				NeoTheme.style_secondary_button(btn)
			else:
				var gift_parts: Array[String] = []
				if r_coins > 0:
					gift_parts.append("+%d M" % r_coins)
				if r_gems > 0:
					gift_parts.append("+%d G" % r_gems)
				btn.text = "RESGATAR (" + " ".join(gift_parts) + ")"
				NeoTheme.style_primary_button(btn, NeoTheme.GREEN_OK)
				btn.pressed.connect(func() -> void:
					SoundManager.play_sfx("ui_click")
					if GameState.claim_mail_gift(mid):
						_status_lbl.text = "Presente de correio resgatado!"
						_rebuild()
				)
			h.add_child(btn)


func _on_close_pressed() -> void:
	SoundManager.play_sfx("ui_click")
	closed.emit()
	queue_free()
