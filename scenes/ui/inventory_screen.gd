extends Control
## Vestiário / Inventário Sci-Fi Glassmorphism (v5) — painel lateral esquerdo para manter a Heroína 3D ao vivo à direita!

signal closed
signal open_shop_requested(tab_id: String)

const TABS: Array[Dictionary] = [
	{"id": "character", "label": "PERSONAGENS", "shop": "characters"},
	{"id": "jetpack_skin", "label": "JETPACKS", "shop": "jetpack_skins"},
	{"id": "weapon_skin", "label": "ARMAS", "shop": "weapon_skins"},
	{"id": "emblem", "label": "EMBLEMAS", "shop": "emblems"},
]

var current_tab: String = "character"
var _tab_buttons: Dictionary = {}
var _grid: GridContainer
var _status_lbl: Label
var _coins_lbl: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var backdrop := ColorRect.new()
	backdrop.name = "LockerBackdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.05, 0.10, 0.42)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	var panel := PanelContainer.new()
	panel.name = "LockerPanel"
	panel.anchor_left = 0.02
	panel.anchor_top = 0.05
	panel.anchor_right = 0.54
	panel.anchor_bottom = 0.95
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := NeoUITheme.make_box(NeoUITheme.PANEL_GLASS, NeoUITheme.CYAN_BRIGHT, 2, 16, 20, 18)
	sb.shadow_color = Color(0.08, 0.65, 0.92, 0.25)
	sb.shadow_size = 20
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)

	var main_v := VBoxContainer.new()
	main_v.add_theme_constant_override("separation", 12)
	panel.add_child(main_v)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	main_v.add_child(header)

	var accent := ColorRect.new()
	accent.custom_minimum_size = Vector2(5, 42)
	accent.color = NeoUITheme.CYAN_BRIGHT
	header.add_child(accent)

	var tbox := VBoxContainer.new()
	tbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(tbox)

	var title := Label.new()
	title.text = "VESTIÁRIO & COLEÇÃO"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", NeoUITheme.TEXT_PRIMARY)
	tbox.add_child(title)

	var sub := Label.new()
	sub.text = "Troque sua Heroína, Skin 3D de Jetpack, Armas e Emblema ao vivo"
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", NeoUITheme.TEXT_MUTED)
	tbox.add_child(sub)

	_coins_lbl = Label.new()
	_coins_lbl.add_theme_font_size_override("font_size", 13)
	_coins_lbl.add_theme_color_override("font_color", NeoUITheme.GOLD)
	header.add_child(_coins_lbl)

	var close_btn := Button.new()
	close_btn.name = "CloseButton"
	close_btn.text = "✕ VOLTAR"
	close_btn.custom_minimum_size = Vector2(100, 36)
	NeoUITheme.style_ghost_btn(close_btn)
	close_btn.pressed.connect(_on_close_pressed)
	header.add_child(close_btn)

	# Tabs
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	main_v.add_child(tab_row)
	for t in TABS:
		var tid := str(t["id"])
		var tb := Button.new()
		tb.text = str(t["label"])
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 34)
		tb.add_theme_font_size_override("font_size", 11)
		tb.pressed.connect(func() -> void:
			_select_tab(tid)
		)
		tab_row.add_child(tb)
		_tab_buttons[tid] = tb

	# Grid of owned items
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main_v.add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(_grid)

	# Bottom bar
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	main_v.add_child(foot)

	_status_lbl = Label.new()
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.add_theme_color_override("font_color", NeoUITheme.CYAN_BRIGHT)
	foot.add_child(_status_lbl)

	var shop_btn := Button.new()
	shop_btn.text = "IR PARA A LOJA  →"
	shop_btn.custom_minimum_size = Vector2(165, 36)
	NeoUITheme.style_gold_btn(shop_btn)
	shop_btn.pressed.connect(_on_open_shop)
	foot.add_child(shop_btn)

	var inv := get_node_or_null("/root/InventoryManager")
	if inv != null and inv.has_signal("inventory_changed"):
		inv.inventory_changed.connect(_rebuild)

	_select_tab(current_tab)


func _select_tab(tid: String) -> void:
	current_tab = tid
	for k in _tab_buttons.keys():
		NeoUITheme.style_tab_btn(_tab_buttons[k] as Button, k == tid)
	_rebuild()


func _rebuild() -> void:
	var inv := get_node_or_null("/root/InventoryManager")
	if inv == null:
		return
	_coins_lbl.text = "🪙 %d" % int(inv.get("coins"))
	for ch in _grid.get_children():
		ch.queue_free()

	var owned_items: Array = inv.call("get_owned_items_for_slot", current_tab)
	var eq_id := str(inv.call("get_equipped", current_tab))
	for item_v in owned_items:
		var item: Dictionary = item_v
		var iid := str(item.get("id", ""))
		var card := NeoUITheme.build_catalog_card(item, true, iid == eq_id, _on_equip_item, Vector2(220, 260))
		_grid.add_child(card)


func _on_equip_item(item_id: String) -> void:
	var inv := get_node_or_null("/root/InventoryManager")
	if inv == null:
		return
	inv.call("equip_slot", current_tab, item_id)
	var item: Dictionary = inv.call("get_item", item_id)
	_status_lbl.text = "✓ %s equipado ao vivo!" % str(item.get("name", item_id))
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play_sfx"):
		sm.call("play_sfx", "ui_confirm")
	_rebuild()


func _on_open_shop() -> void:
	var shop_tab := "all"
	for t in TABS:
		if str(t["id"]) == current_tab:
			shop_tab = str(t["shop"])
			break
	open_shop_requested.emit(shop_tab)
	queue_free()


func _on_close_pressed() -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play_sfx"):
		sm.call("play_sfx", "ui_click")
	closed.emit()
	queue_free()
