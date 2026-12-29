extends Control
## Modal de Equipe / Social — Amigos online, convite ao esquadrão (atualiza 1/4..4/4 no Lobby) e adicionar amigo.

signal closed

var _squad_lbl: Label
var _friends_box: VBoxContainer
var _nick_input: LineEdit
var _status_lbl: Label


func _ready() -> void:
	var shell := NeoTheme.create_screen_shell(
		self,
		"EQUIPE & AMIGOS",
		"Convide amigos online para os pedestais do seu esquadrão no Lobby",
		_on_close_pressed
	)
	_status_lbl = shell["status"]
	var header_extra: HBoxContainer = shell["header_extra"]
	var body: VBoxContainer = shell["body"]

	_squad_lbl = Label.new()
	_squad_lbl.add_theme_font_size_override("font_size", 15)
	_squad_lbl.add_theme_color_override("font_color", NeoTheme.CYAN_DARK)
	header_extra.add_child(_squad_lbl)

	# Add friend bar
	var add_panel := PanelContainer.new()
	add_panel.add_theme_stylebox_override("panel", NeoTheme.make_box(NeoTheme.ICE_BG, Color("#C4E5EE"), 2, 12, 14, 10))
	body.add_child(add_panel)

	var ah := HBoxContainer.new()
	ah.add_theme_constant_override("separation", 10)
	add_panel.add_child(ah)

	_nick_input = LineEdit.new()
	_nick_input.name = "AddFriendInput"
	_nick_input.placeholder_text = "Digite o apelido do jogador para adicionar..."
	_nick_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ah.add_child(_nick_input)

	var add_btn := Button.new()
	add_btn.name = "AddFriendButton"
	add_btn.text = "+ ADICIONAR AMIGO"
	add_btn.custom_minimum_size = Vector2(180, 38)
	NeoTheme.style_primary_button(add_btn)
	add_btn.pressed.connect(_on_add_friend)
	ah.add_child(add_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)

	_friends_box = VBoxContainer.new()
	_friends_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_friends_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_friends_box)

	if GameState:
		GameState.squad_updated.connect(_rebuild)

	_rebuild()


func _rebuild() -> void:
	if not GameState:
		return
	_squad_lbl.text = "ESQUADRÃO: %d / 4" % GameState.get_squad_count()

	for c in _friends_box.get_children():
		c.queue_free()

	for f in GameState.friends:
		var fname: String = str(f["name"])
		var online: bool = bool(f["online"])
		var in_sq: bool = bool(f["in_squad"])
		var rank_str := RankSystem.format_rank_badge(int(f["rank_pts"])) if RankSystem else "OURO"

		var card := PanelContainer.new()
		card.add_theme_stylebox_override(
			"panel",
			NeoTheme.make_box(NeoTheme.WHITE_CARD, NeoTheme.CYAN_PRIMARY if in_sq else Color("#CBE5EC"), 2, 12, 16, 10)
		)
		_friends_box.add_child(card)

		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		card.add_child(h)

		var dot := Label.new()
		dot.text = "●"
		dot.add_theme_font_size_override("font_size", 18)
		dot.add_theme_color_override("font_color", NeoTheme.GREEN_OK if online else NeoTheme.SLATE_MUTED)
		h.add_child(dot)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(info)

		var nm := Label.new()
		nm.text = "%s  (Nv. %d • %s)" % [fname, int(f["level"]), str(f["hero"]).replace("Jade", "Heroína")]
		nm.add_theme_font_size_override("font_size", 16)
		nm.add_theme_color_override("font_color", NeoTheme.SLATE_DARK)
		info.add_child(nm)

		var sub := Label.new()
		sub.text = "%s  •  %s" % ["Online no Lobby" if online else "Offline", rank_str]
		sub.add_theme_font_size_override("font_size", 12)
		sub.add_theme_color_override("font_color", NeoTheme.SLATE_MUTED)
		info.add_child(sub)

		var inv_btn := Button.new()
		inv_btn.name = "Invite_" + fname
		inv_btn.custom_minimum_size = Vector2(150, 38)
		if not online:
			inv_btn.text = "OFFLINE"
			inv_btn.disabled = true
			NeoTheme.style_secondary_button(inv_btn)
		elif in_sq:
			inv_btn.text = "REMOVER"
			NeoTheme.style_secondary_button(inv_btn)
			inv_btn.pressed.connect(func() -> void:
				SoundManager.play_sfx("ui_click")
				var res := GameState.invite_friend_to_squad(fname)
				_status_lbl.text = str(res.get("msg", ""))
			)
		else:
			inv_btn.text = "+ CONVIDAR"
			NeoTheme.style_primary_button(inv_btn)
			inv_btn.pressed.connect(func() -> void:
				SoundManager.play_sfx("ui_click")
				var res := GameState.invite_friend_to_squad(fname)
				_status_lbl.text = str(res.get("msg", ""))
			)
		h.add_child(inv_btn)


func _on_add_friend() -> void:
	SoundManager.play_sfx("ui_click")
	var nick := _nick_input.text.strip_edges()
	if GameState.add_friend(nick):
		_status_lbl.text = "%s adicionado(a) à sua lista de amigos!" % nick
		_nick_input.text = ""
	else:
		_status_lbl.text = "Digite um apelido novo e válido."


func _on_close_pressed() -> void:
	SoundManager.play_sfx("ui_click")
	closed.emit()
	queue_free()
