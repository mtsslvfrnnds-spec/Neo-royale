extends Node
## Sistema de Atualização In-App (Neo Royale v12)
## Verifica GitHub Releases (e/ou /api/version do servidor) e abre o link direto do APK
## para atualizar por cima do aplicativo instalado sem precisar desinstalar (mesmo package + keystore).

signal update_check_started
signal update_available(info: Dictionary)
signal update_not_available(current_version: String)
signal update_check_failed(reason: String)

const GITHUB_REPO := "mtsslvfrnnds-spec/neo-royale"
const GITHUB_LATEST_RELEASE_URL := "https://api.github.com/repos/mtsslvfrnnds-spec/neo-royale/releases/latest"
const GITHUB_RELEASES_PAGE := "https://github.com/mtsslvfrnnds-spec/neo-royale/releases/latest"
const REQUEST_TIMEOUT_SEC := 8.0

var has_update: bool = false
var is_checking: bool = false
var latest_update_info: Dictionary = {}
var last_check_status: String = ""
var _active_requests: Array[HTTPRequest] = []


func get_current_version() -> String:
	var v := str(ProjectSettings.get_setting("application/config/version", "0.12.0")).strip_edges()
	return v if v != "" else "0.12.0"


func parse_semver(ver: String) -> Array[int]:
	var clean := ver.strip_edges().to_lower()
	if clean.begins_with("v"):
		clean = clean.substr(1)
	var dash_idx := clean.find("-")
	if dash_idx != -1:
		clean = clean.substr(0, dash_idx)
	var parts := clean.split(".")
	var nums: Array[int] = [0, 0, 0]
	for i in range(mini(3, parts.size())):
		var digits := ""
		for ch in parts[i]:
			if ch >= "0" and ch <= "9":
				digits += ch
			else:
				break
		if digits != "":
			nums[i] = int(digits)
	return nums


func compare_semver(a: String, b: String) -> int:
	var pa := parse_semver(a)
	var pb := parse_semver(b)
	for i in range(3):
		if pa[i] > pb[i]:
			return 1
		if pa[i] < pb[i]:
			return -1
	return 0


func _spawn_request() -> HTTPRequest:
	var req := HTTPRequest.new()
	req.timeout = REQUEST_TIMEOUT_SEC
	add_child(req)
	_active_requests.append(req)
	return req


func _release_request(req: HTTPRequest) -> void:
	_active_requests.erase(req)
	if is_instance_valid(req):
		req.queue_free()


func _exit_tree() -> void:
	for req in _active_requests.duplicate():
		if is_instance_valid(req):
			req.cancel_request()
			req.queue_free()
	_active_requests.clear()


func check_for_updates(silent: bool = true) -> void:
	if is_checking:
		return
	is_checking = true
	last_check_status = "Verificando atualizações..."
	update_check_started.emit()
	_check_server_version(silent)


func _check_server_version(silent: bool) -> void:
	var oc := get_node_or_null("/root/OnlineClient")
	var base := str(oc.get("base_url")) if oc != null else ""
	if base == "" or not base.begins_with("http"):
		_check_github_release(silent)
		return
	var req := _spawn_request()
	var url := base.rstrip("/") + "/api/version"
	req.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		_release_request(req)
		if result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300:
			var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
			if typeof(parsed) == TYPE_DICTIONARY:
				var d := parsed as Dictionary
				var remote_ver := str(d.get("latest_version", d.get("version", ""))).strip_edges()
				var apk_url := str(d.get("apk_url", d.get("download_url", ""))).strip_edges()
				if remote_ver != "" and compare_semver(remote_ver, get_current_version()) > 0 and apk_url != "":
					_finish_with_update({
						"version": remote_ver,
						"current_version": get_current_version(),
						"changelog": str(d.get("changelog", d.get("notes", "Nova versão com melhorias e correções."))),
						"apk_url": apk_url,
						"source": "server",
					})
					return
		_check_github_release(silent)
	)
	var err := req.request(url, PackedStringArray(["Accept: application/json"]))
	if err != OK:
		_release_request(req)
		_check_github_release(silent)


func _check_github_release(silent: bool) -> void:
	var req := _spawn_request()
	req.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		_release_request(req)
		is_checking = false
		if result != HTTPRequest.RESULT_SUCCESS or code < 200 or code >= 300:
			var msg := "Sem conexão com GitHub Releases (HTTP %d)." % code if code > 0 else "Não foi possível verificar atualizações agora."
			last_check_status = msg
			if not silent:
				update_check_failed.emit(msg)
			return
		var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
		if typeof(parsed) != TYPE_DICTIONARY:
			last_check_status = "Resposta inválida do GitHub."
			if not silent:
				update_check_failed.emit(last_check_status)
			return
		var d := parsed as Dictionary
		var tag := str(d.get("tag_name", d.get("name", ""))).strip_edges()
		var current := get_current_version()
		if tag == "" or compare_semver(tag, current) <= 0:
			has_update = false
			last_check_status = "Seu jogo está atualizado (v%s)." % current
			update_not_available.emit(current)
			return
		var apk_url := ""
		var assets: Variant = d.get("assets", [])
		if typeof(assets) == TYPE_ARRAY:
			for a in (assets as Array):
				if typeof(a) != TYPE_DICTIONARY:
					continue
				var ad := a as Dictionary
				var aname := str(ad.get("name", "")).to_lower()
				if aname.ends_with(".apk"):
					apk_url = str(ad.get("browser_download_url", ""))
					break
		if apk_url == "":
			apk_url = str(d.get("html_url", GITHUB_RELEASES_PAGE))
		_finish_with_update({
			"version": tag,
			"current_version": current,
			"changelog": str(d.get("body", "Nova atualização do Neo Royale pronta para instalar por cima da versão atual.")),
			"apk_url": apk_url,
			"source": "github",
		})
	)
	var headers := PackedStringArray([
		"Accept: application/vnd.github+json",
		"User-Agent: NeoRoyale-Updater/" + get_current_version(),
	])
	var err := req.request(GITHUB_LATEST_RELEASE_URL, headers)
	if err != OK:
		_release_request(req)
		is_checking = false
		last_check_status = "Erro ao iniciar verificação de atualização."
		if not silent:
			update_check_failed.emit(last_check_status)


func _finish_with_update(info: Dictionary) -> void:
	is_checking = false
	has_update = true
	latest_update_info = info
	last_check_status = "Nova versão %s disponível!" % str(info.get("version", ""))
	update_available.emit(info)


func open_update_download(url: String = "") -> void:
	var target := url.strip_edges()
	if target == "":
		target = str(latest_update_info.get("apk_url", GITHUB_RELEASES_PAGE))
	if target == "":
		target = GITHUB_RELEASES_PAGE
	OS.shell_open(target)


func show_update_modal(parent: Node, info: Dictionary = {}) -> Control:
	if parent == null:
		return null
	var data := info if not info.is_empty() else latest_update_info
	if data.is_empty():
		data = {
			"version": get_current_version(),
			"current_version": get_current_version(),
			"changelog": "Você já está na versão mais recente do Neo Royale.",
			"apk_url": GITHUB_RELEASES_PAGE,
		}
	var existing := parent.get_node_or_null("NeoUpdateModal") as Control
	if existing != null:
		existing.queue_free()

	var root := Control.new()
	root.name = "NeoUpdateModal"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.z_index = 95

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.05, 0.11, 0.78)
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(540, 320)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#0D182B")
	sb.border_color = Color("#38BDF8")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	card.add_theme_stylebox_override("panel", sb)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var title := Label.new()
	title.text = "NOVA ATUALIZAÇÃO DISPONÍVEL!"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color("#38BDF8"))
	vb.add_child(title)

	var ver_lbl := Label.new()
	ver_lbl.text = "Versão atual: v%s  →  Nova versão: %s" % [str(data.get("current_version", get_current_version())), str(data.get("version", ""))]
	ver_lbl.add_theme_font_size_override("font_size", 14)
	ver_lbl.add_theme_color_override("font_color", Color("#FACC15"))
	vb.add_child(ver_lbl)

	var info_lbl := Label.new()
	info_lbl.text = "Instale por cima do jogo atual — seus dados e conta são mantidos sem precisar apagar o app."
	info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_lbl.add_theme_font_size_override("font_size", 12)
	info_lbl.add_theme_color_override("font_color", Color("#94A3B8"))
	vb.add_child(info_lbl)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 110)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	var notes := Label.new()
	notes.text = str(data.get("changelog", "Melhorias de desempenho e novos recursos.")).strip_edges()
	notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notes.add_theme_font_size_override("font_size", 13)
	notes.add_theme_color_override("font_color", Color("#E2E8F0"))
	scroll.add_child(notes)

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_END
	btns.add_theme_constant_override("separation", 12)
	vb.add_child(btns)

	var later_btn := Button.new()
	later_btn.text = "DEPOIS"
	later_btn.custom_minimum_size = Vector2(120, 42)
	later_btn.pressed.connect(func() -> void: root.queue_free())
	btns.add_child(later_btn)

	var update_btn := Button.new()
	update_btn.text = "ATUALIZAR AGORA"
	update_btn.custom_minimum_size = Vector2(210, 42)
	var usb := StyleBoxFlat.new()
	usb.bg_color = Color("#16A34A")
	usb.border_color = Color("#86EFAC")
	usb.set_border_width_all(2)
	usb.set_corner_radius_all(10)
	update_btn.add_theme_stylebox_override("normal", usb)
	update_btn.add_theme_stylebox_override("hover", usb)
	update_btn.add_theme_color_override("font_color", Color.WHITE)
	update_btn.add_theme_font_size_override("font_size", 15)
	update_btn.pressed.connect(func() -> void:
		open_update_download(str(data.get("apk_url", "")))
		root.queue_free()
	)
	btns.add_child(update_btn)

	parent.add_child(root)
	return root
