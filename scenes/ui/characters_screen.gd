extends Control
## Tela de Personagens v5 — 4 Heroínas jogáveis com raridades (Comum, Raro, Épico, Lendário)
## conectadas ao InventoryManager e aplicadas ao vivo no Lobby 3D e na Ilha Verde.

signal closed

var _cards_row: HBoxContainer
var _detail_panel: PanelContainer
var _status_lbl: Label
var _coins_lbl: Label
var _selected_id: String = "char_ayla"


func _ready() -> void:
	var inv := get_node_or_null("/root/InventoryManager")
	if inv != null and inv.has_method("get_equipped_character_id"):
		_selected_id = str(inv.call("get_equipped_character_id"))

	var shell := NeoUITheme.create_glass_shell(
		self,
		"PERSONAGENS — ESQUADRÃO NEO ROYALE",
		"4 Heroínas com kits 3D exclusivos, habilidades únicas jogáveis (Passiva + Ativa) e retratos 3D",
		_on_close_pressed,
		NeoUITheme.CYAN_BRIGHT,
		Vector2(1100.0, 635.0)
	)
	_status_lbl = shell["status"]
	var header_extra: HBoxContainer = shell["header_extra"]
	var body: VBoxContainer = shell["body"]

	# Live coins pill
	var coin_pill := PanelContainer.new()
	coin_pill.add_theme_stylebox_override("panel", NeoUITheme.make_box(Color(0.16, 0.13, 0.05, 0.95), NeoUITheme.GOLD, 1, 10, 14, 6))
	header_extra.add_child(coin_pill)
	_coins_lbl = Label.new()
	_coins_lbl.add_theme_font_size_override("font_size", 14)
	_coins_lbl.add_theme_color_override("font_color", NeoUITheme.GOLD)
	coin_pill.add_child(_coins_lbl)

	# 4 Character Cards Row
	_cards_row = HBoxContainer.new()
	_cards_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cards_row.add_theme_constant_override("separation", 14)
	body.add_child(_cards_row)

	# Selected character detail footer bar
	_detail_panel = PanelContainer.new()
	_detail_panel.custom_minimum_size = Vector2(0, 92)
	body.add_child(_detail_panel)

	if inv != null:
		if inv.has_signal("inventory_changed") and not inv.inventory_changed.is_connected(_rebuild):
			inv.inventory_changed.connect(_rebuild)
		if inv.has_signal("coins_changed") and not inv.coins_changed.is_connected(_on_coins_changed):
			inv.coins_changed.connect(_on_coins_changed)

	_rebuild()


func _on_coins_changed(_val: int) -> void:
	_update_coins()


func _update_coins() -> void:
	var inv := get_node_or_null("/root/InventoryManager")
	var c := int(inv.get("coins")) if inv != null else 0
	if _coins_lbl != null:
		_coins_lbl.text = "🪙  %d MOEDAS" % c


func _rebuild() -> void:
	_update_coins()
	for ch in _cards_row.get_children():
		ch.queue_free()

	var inv := get_node_or_null("/root/InventoryManager")
	if inv == null or not inv.has_method("get_characters"):
		return
	var chars: Array = inv.call("get_characters")
	var eq_id := str(inv.call("get_equipped_character_id"))

	for item_v in chars:
		var item: Dictionary = item_v
		var cid := str(item.get("id", ""))
		var owned := bool(inv.call("is_owned", cid))
		var equipped := (cid == eq_id)
		var card := _build_char_card(item, owned, equipped, cid == _selected_id)
		_cards_row.add_child(card)

	_rebuild_detail(inv, eq_id)


func _build_char_card(item: Dictionary, is_owned: bool, is_equipped: bool, is_selected: bool) -> PanelContainer:
	var cid := str(item.get("id", ""))
	var raw_r := str(item.get("rarity", "comum"))
	var rcol := NeoUITheme.rarity_color(raw_r)

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", NeoUITheme.make_rarity_card_box(raw_r, is_equipped or is_selected, 14, 12, 12))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)

	# Top: Rarity badge + status
	var top := HBoxContainer.new()
	vb.add_child(top)
	top.add_child(NeoUITheme.make_rarity_badge(raw_r))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	var st := Label.new()
	st.add_theme_font_size_override("font_size", 11)
	if is_equipped:
		st.text = "● NO LOBBY"
		st.add_theme_color_override("font_color", NeoUITheme.EMERALD_BRIGHT)
	elif is_owned:
		st.text = "DESBLOQUEADA"
		st.add_theme_color_override("font_color", NeoUITheme.CYAN_BRIGHT)
	else:
		st.text = "🪙 %d" % int(item.get("price", 0))
		st.add_theme_color_override("font_color", NeoUITheme.GOLD)
	top.add_child(st)

	# Portrait Showcase
	var frame := PanelContainer.new()
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.custom_minimum_size = Vector2(0, 178)
	frame.add_theme_stylebox_override("panel", NeoUITheme.make_box(NeoUITheme.rarity_bg(raw_r), Color(rcol.r, rcol.g, rcol.b, 0.55), 1, 10, 4, 4))
	vb.add_child(frame)

	var icon_path := str(item.get("icon_path", ""))
	if icon_path != "" and ResourceLoader.exists(icon_path):
		var tr := TextureRect.new()
		tr.texture = load(icon_path)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
		frame.add_child(tr)

	# Name + Subtitle
	var n_lbl := Label.new()
	n_lbl.text = str(item.get("name", "Heroína"))
	n_lbl.add_theme_font_size_override("font_size", 17)
	n_lbl.add_theme_color_override("font_color", NeoUITheme.TEXT_PRIMARY)
	vb.add_child(n_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = "%s • %s" % [str(item.get("subtitle", "")), str(item.get("role", ""))]
	sub_lbl.add_theme_font_size_override("font_size", 11)
	sub_lbl.add_theme_color_override("font_color", rcol)
	sub_lbl.clip_text = true
	vb.add_child(sub_lbl)

	var ab := HeroinaSkinApplier.get_character_ability(cid)
	var ab_box := PanelContainer.new()
	ab_box.add_theme_stylebox_override("panel", NeoUITheme.make_box(Color(0.05, 0.09, 0.16, 0.88), Color(rcol.r, rcol.g, rcol.b, 0.35), 1, 8, 8, 6))
	vb.add_child(ab_box)
	var ab_v := VBoxContainer.new()
	ab_v.add_theme_constant_override("separation", 2)
	ab_box.add_child(ab_v)

	var act_lbl := Label.new()
	act_lbl.text = "✦ ATIVA [V]: %s (%.0fs)" % [str(ab.get("active_name", "")), float(ab.get("active_cd", 18.0))]
	act_lbl.add_theme_font_size_override("font_size", 11)
	act_lbl.add_theme_color_override("font_color", rcol)
	act_lbl.clip_text = true
	ab_v.add_child(act_lbl)

	var pass_lbl := Label.new()
	pass_lbl.text = "PASSIVA: %s" % str(ab.get("passive_desc", item.get("passive", "")))
	pass_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pass_lbl.custom_minimum_size = Vector2(0, 30)
	pass_lbl.add_theme_font_size_override("font_size", 10)
	pass_lbl.add_theme_color_override("font_color", NeoUITheme.TEXT_SECONDARY)
	ab_v.add_child(pass_lbl)

	# Action Button
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 38)
	btn.add_theme_font_size_override("font_size", 12)
	if is_equipped:
		btn.text = "✓  EQUIPADA"
		btn.disabled = true
		NeoUITheme.style_emerald_btn(btn)
	elif is_owned:
		btn.text = "EQUIPAR HEROÍNA"
		NeoUITheme.style_cyan_btn(btn)
	else:
		btn.text = "DESBLOQUEAR • %d 🪙" % int(item.get("price", 0))
		NeoUITheme.style_gold_btn(btn)
	btn.pressed.connect(func() -> void:
		_on_char_action(cid)
	)
	vb.add_child(btn)

	return card


func _rebuild_detail(inv: Node, eq_id: String) -> void:
	for ch in _detail_panel.get_children():
		ch.queue_free()
	var item: Dictionary = inv.call("get_item", _selected_id)
	if item.is_empty():
		item = inv.call("get_item", eq_id)
	var raw_r := str(item.get("rarity", "comum"))
	var rcol := NeoUITheme.rarity_color(raw_r)
	_detail_panel.add_theme_stylebox_override("panel", NeoUITheme.make_box(NeoUITheme.PANEL_INNER, rcol, 1, 12, 16, 10))

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 16)
	_detail_panel.add_child(hb)

	var left_v := VBoxContainer.new()
	left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_v.add_theme_constant_override("separation", 4)
	hb.add_child(left_v)

	var title := Label.new()
	title.text = "EM DESTAQUE: %s (%s) — %s" % [
		str(item.get("name", "Ayla")).to_upper(),
		NeoUITheme.rarity_label(raw_r),
		str(item.get("subtitle", ""))
	]
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", rcol)
	left_v.add_child(title)

	var ab_sel := HeroinaSkinApplier.get_character_ability(str(item.get("id", eq_id)))
	var desc := Label.new()
	desc.text = "ATIVA [V] %s (CD %.0fs): %s  •  PASSIVA (%s): %s" % [
		str(ab_sel.get("active_name", "")),
		float(ab_sel.get("active_cd", 18.0)),
		str(ab_sel.get("active_desc", "")),
		str(ab_sel.get("passive_name", "")),
		str(ab_sel.get("passive_desc", "")),
	]
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 11)
	desc.add_theme_color_override("font_color", NeoUITheme.TEXT_SECONDARY)
	left_v.add_child(desc)


func _on_char_action(cid: String) -> void:
	_selected_id = cid
	var inv := get_node_or_null("/root/InventoryManager")
	if inv == null:
		return
	var sm := get_node_or_null("/root/SoundManager")
	if bool(inv.call("is_owned", cid)):
		inv.call("equip_slot", "character", cid)
		var item: Dictionary = inv.call("get_item", cid)
		_status_lbl.text = "✓ %s equipada no Lobby 3D e na Ilha Verde!" % str(item.get("name", cid))
		if sm != null and sm.has_method("play_sfx"):
			sm.call("play_sfx", "ui_confirm")
	else:
		var res: Dictionary = inv.call("purchase_catalog_item", cid)
		if bool(res.get("ok", false)):
			inv.call("equip_slot", "character", cid)
			_status_lbl.text = "★ " + str(res.get("msg", "Personagem desbloqueada!")) + " Equipada ao vivo!"
			if sm != null and sm.has_method("play_sfx"):
				sm.call("play_sfx", "ui_confirm")
		else:
			_status_lbl.text = "⚠ " + str(res.get("msg", "Moedas insuficientes."))
			if sm != null and sm.has_method("play_sfx"):
				sm.call("play_sfx", "ui_click")
	_rebuild()


func _on_close_pressed() -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play_sfx"):
		sm.call("play_sfx", "ui_click")
	closed.emit()
	queue_free()
