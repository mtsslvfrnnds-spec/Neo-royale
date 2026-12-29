extends Node
## Sistema de Atualização In-App (Neo Royale v0.14 — atualizar.js)
## 1) Consulta o servidor: GET /api/atualizar?currentVersion=X (alimentado por server/atualizar.js)
## 2) Fallback: GitHub Releases API (releases/latest)
## 3) Fallback: manifesto raw atualizar.json na branch main do GitHub
## Também escuta o evento WebSocket "update_available" enviado pelo servidor.
## Baixa o APK DENTRO do app (HTTPRequest + download_file) com barra de progresso e abre o instalador do Android.

signal update_check_started
signal update_available(info: Dictionary)
signal update_not_available(current_version: String)
signal update_check_failed(reason: String)

signal download_started(info: Dictionary)
signal download_progress(downloaded_bytes: int, total_bytes: int, ratio: float)
signal download_completed(local_path: String, info: Dictionary)
signal download_failed(reason: String)
signal download_cancelled

const GITHUB_REPO := "mtsslvfrnnds-spec/Neo-royale"
const GITHUB_LATEST_RELEASE_URL := "https://api.github.com/repos/mtsslvfrnnds-spec/Neo-royale/releases/latest"
const GITHUB_MANIFEST_URL := "https://raw.githubusercontent.com/mtsslvfrnnds-spec/Neo-royale/main/atualizar.json"
const GITHUB_RELEASES_PAGE := "https://github.com/mtsslvfrnnds-spec/Neo-royale/releases/latest"
const REQUEST_TIMEOUT_SEC := 8.0
const DOWNLOAD_TIMEOUT_SEC := 0.0 # sem timeout total: APK tem ~117 MB
const MIN_VALID_APK_BYTES := 1024 * 1024
const UPDATE_DIR := "user://updates"

var has_update: bool = false
var is_checking: bool = false
var latest_update_info: Dictionary = {}
var last_check_status: String = ""
var last_check_source: String = ""
var _active_requests: Array[HTTPRequest] = []

# Download state
var is_downloading: bool = false
var downloaded_apk_path: String = ""
var _dl_req: HTTPRequest = null
var _dl_target: String = ""
var _dl_info: Dictionary = {}
var _dl_expected_bytes: int = 0
var _dl_last_bytes: int = 0
var _progress_modal: Control = null


func _ready() -> void:
	set_process(false)
	var oc := get_node_or_null("/root/OnlineClient")
	if oc != null and oc.has_signal("server_update_available"):
		if not oc.is_connected("server_update_available", _on_server_update_push):
			oc.connect("server_update_available", _on_server_update_push)


func get_current_version() -> String:
	var v := str(ProjectSettings.get_setting("application/config/version", "0.14.0")).strip_edges()
	return v if v != "" else "0.14.0"


func is_auto_check_enabled() -> bool:
	var gs := get_node_or_null("/root/GameState")
	if gs != null:
		var s: Variant = gs.get("settings")
		if typeof(s) == TYPE_DICTIONARY and (s as Dictionary).has("auto_check_updates"):
			return bool((s as Dictionary)["auto_check_updates"])
	return true


func set_auto_check_enabled(enabled: bool) -> void:
	var gs := get_node_or_null("/root/GameState")
	if gs != null and gs.has_method("update_settings"):
		gs.call("update_settings", {"auto_check_updates": enabled})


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


static func format_version(v: String) -> String:
	var c := v.strip_edges()
	if c.begins_with("v") or c.begins_with("V"):
		c = c.substr(1)
	return "v" + c


static func format_mb(bytes: int) -> String:
	if bytes <= 0:
		return "-- MB"
	var mb := float(bytes) / (1024.0 * 1024.0)
	return ("%.1f MB" % mb).replace(".", ",")


static func changelog_to_text(cl: Variant) -> String:
	if typeof(cl) == TYPE_ARRAY:
		var lines: PackedStringArray = []
		for item in (cl as Array):
			var s := str(item).strip_edges()
			if s != "":
				lines.append("• " + s)
		return "\n".join(lines)
	return str(cl).strip_edges()


## Normaliza qualquer formato (servidor /api/atualizar, GitHub Release, atualizar.json) para um dicionário comum.
func normalize_update_payload(d: Dictionary, source: String) -> Dictionary:
	var ver := ""
	if source == "github":
		ver = str(d.get("tag_name", d.get("name", ""))).strip_edges()
	else:
		ver = str(d.get("latestVersion", d.get("latest_version", d.get("version", d.get("tag_name", ""))))).strip_edges()
	if ver.begins_with("v") or ver.begins_with("V"):
		ver = ver.substr(1)
	var apk_url := ""
	var file_name := str(d.get("fileName", ""))
	var size_bytes := int(d.get("fileSizeBytes", 0))
	if source == "github":
		var assets: Variant = d.get("assets", [])
		if typeof(assets) == TYPE_ARRAY:
			for a in (assets as Array):
				if typeof(a) != TYPE_DICTIONARY:
					continue
				var ad := a as Dictionary
				if str(ad.get("name", "")).to_lower().ends_with(".apk"):
					apk_url = str(ad.get("browser_download_url", ""))
					file_name = str(ad.get("name", ""))
					size_bytes = int(ad.get("size", 0))
					break
	else:
		apk_url = str(d.get("apkUrl", d.get("downloadUrl", d.get("apk_url", d.get("download_url", ""))))).strip_edges()
	var changelog: Variant
	if source == "github":
		changelog = d.get("body", "")
	else:
		changelog = d.get("changelog", d.get("notes", ""))
	var page := str(d.get("releasePageUrl", d.get("html_url", GITHUB_RELEASES_PAGE)))
	if apk_url == "":
		apk_url = page
	return {
		"version": ver,
		"version_code": int(d.get("versionCode", 0)),
		"current_version": get_current_version(),
		"title": str(d.get("title", d.get("name", ""))),
		"changelog": changelog_to_text(changelog) if changelog_to_text(changelog) != "" else "Nova atualização do Neo Royale pronta para instalar por cima da versão atual.",
		"apk_url": apk_url,
		"file_name": file_name,
		"file_size_bytes": size_bytes,
		"release_page_url": page,
		"source": source,
	}


func _spawn_request() -> HTTPRequest:
	var req := HTTPRequest.new()
	req.timeout = REQUEST_TIMEOUT_SEC
	req.max_redirects = 8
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


func _server_base() -> String:
	var oc := get_node_or_null("/root/OnlineClient")
	var base := str(oc.get("base_url")) if oc != null else ""
	if base.begins_with("http"):
		return base.rstrip("/")
	return ""


# ── Verificação (servidor -> GitHub Releases -> atualizar.json raw) ─────────────
func check_for_updates(silent: bool = true) -> void:
	if silent and not is_auto_check_enabled():
		return
	if is_checking:
		return
	is_checking = true
	last_check_status = "Verificando atualizações..."
	update_check_started.emit()
	_check_server_atualizar(silent)


func _check_server_atualizar(silent: bool) -> void:
	var base := _server_base()
	if base == "":
		_check_github_release(silent)
		return
	var req := _spawn_request()
	var url := base + "/api/atualizar?currentVersion=" + get_current_version().uri_encode()
	req.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		_release_request(req)
		if result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300:
			var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
			if typeof(parsed) == TYPE_DICTIONARY:
				var info := normalize_update_payload(parsed as Dictionary, "server")
				if str(info.get("version", "")) != "":
					_evaluate_info(info, silent)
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
		if result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300:
			var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
			if typeof(parsed) == TYPE_DICTIONARY:
				var info := normalize_update_payload(parsed as Dictionary, "github")
				if str(info.get("version", "")) != "":
					_evaluate_info(info, silent)
					return
		_check_manifest(silent, code)
	)
	var headers := PackedStringArray([
		"Accept: application/vnd.github+json",
		"User-Agent: NeoRoyale-Updater/" + get_current_version(),
	])
	var err := req.request(GITHUB_LATEST_RELEASE_URL, headers)
	if err != OK:
		_release_request(req)
		_check_manifest(silent, 0)


func _check_manifest(silent: bool, prev_code: int) -> void:
	var req := _spawn_request()
	req.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		_release_request(req)
		if result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300:
			var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
			if typeof(parsed) == TYPE_DICTIONARY:
				var info := normalize_update_payload(parsed as Dictionary, "manifest")
				if str(info.get("version", "")) != "":
					_evaluate_info(info, silent)
					return
		is_checking = false
		var msg := "Não foi possível verificar atualizações agora (sem conexão com servidor/GitHub)."
		if prev_code > 0 or code > 0:
			msg = "Não foi possível verificar atualizações agora (HTTP %d)." % (code if code > 0 else prev_code)
		last_check_status = msg
		if not silent:
			update_check_failed.emit(msg)
	)
	var err := req.request(GITHUB_MANIFEST_URL, PackedStringArray(["Accept: application/json", "User-Agent: NeoRoyale-Updater/" + get_current_version(), "Cache-Control: no-cache"]))
	if err != OK:
		_release_request(req)
		is_checking = false
		last_check_status = "Erro ao iniciar verificação de atualização."
		if not silent:
			update_check_failed.emit(last_check_status)


func _evaluate_info(info: Dictionary, _silent: bool) -> void:
	is_checking = false
	last_check_source = str(info.get("source", ""))
	var current := get_current_version()
	var remote := str(info.get("version", ""))
	if remote == "" or compare_semver(remote, current) <= 0:
		has_update = false
		latest_update_info = info
		last_check_status = "Seu jogo está atualizado (%s)." % format_version(current)
		update_not_available.emit(current)
		return
	_finish_with_update(info)


func _finish_with_update(info: Dictionary) -> void:
	is_checking = false
	has_update = true
	latest_update_info = info
	var size_txt := ""
	var sz := int(info.get("file_size_bytes", 0))
	if sz > 0:
		size_txt = " (%s)" % format_mb(sz)
	last_check_status = "Nova versão %s disponível%s!" % [format_version(str(info.get("version", ""))), size_txt]
	update_available.emit(info)


## Push do servidor via WebSocket: { type: "update_available", version, downloadUrl, ... }
func _on_server_update_push(msg: Dictionary) -> void:
	var info := normalize_update_payload(msg, "server_push")
	var remote := str(info.get("version", ""))
	if remote == "" or compare_semver(remote, get_current_version()) <= 0:
		return
	_finish_with_update(info)


func open_update_download(url: String = "") -> void:
	var target := url.strip_edges()
	if target == "":
		target = str(latest_update_info.get("apk_url", GITHUB_RELEASES_PAGE))
	if target == "":
		target = GITHUB_RELEASES_PAGE
	OS.shell_open(target)


# ── Download dentro do app ───────────────────────────────────────────────────
func _resolve_download_path(file_name: String) -> String:
	var fname := file_name.strip_edges()
	if fname == "" or not fname.to_lower().ends_with(".apk"):
		fname = "NeoRoyale-latest.apk"
	fname = fname.get_file()
	if OS.get_name() == "Android":
		var dl := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
		if dl != "":
			var probe := dl.path_join(".neoroyale_write_test")
			var f := FileAccess.open(probe, FileAccess.WRITE)
			if f != null:
				f.store_string("ok")
				f.close()
				DirAccess.remove_absolute(probe)
				return dl.path_join(fname)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(UPDATE_DIR))
	return UPDATE_DIR.path_join(fname)


func start_download(info: Dictionary = {}) -> bool:
	if is_downloading:
		return false
	var data := info if not info.is_empty() else latest_update_info
	var url := str(data.get("apk_url", "")).strip_edges()
	if url == "" or not url.begins_with("http"):
		download_failed.emit("Link do APK indisponível.")
		return false
	_dl_info = data.duplicate(true)
	_dl_expected_bytes = int(data.get("file_size_bytes", 0))
	_dl_target = _resolve_download_path(str(data.get("file_name", "")))
	if FileAccess.file_exists(_dl_target):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_dl_target))
	_dl_req = HTTPRequest.new()
	_dl_req.use_threads = true
	_dl_req.timeout = DOWNLOAD_TIMEOUT_SEC
	_dl_req.max_redirects = 10
	_dl_req.download_file = _dl_target
	add_child(_dl_req)
	_dl_req.request_completed.connect(_on_download_completed)
	var err := _dl_req.request(url, PackedStringArray(["User-Agent: NeoRoyale-Updater/" + get_current_version(), "Accept: application/octet-stream"]))
	if err != OK:
		_cleanup_download_request()
		download_failed.emit("Não foi possível iniciar o download (erro %d)." % err)
		return false
	is_downloading = true
	_dl_last_bytes = 0
	set_process(true)
	download_started.emit(_dl_info)
	download_progress.emit(0, _dl_expected_bytes, 0.0)
	return true


func _process(_delta: float) -> void:
	if not is_downloading or _dl_req == null or not is_instance_valid(_dl_req):
		return
	var got := _dl_req.get_downloaded_bytes()
	var total := _dl_req.get_body_size()
	if total <= 0:
		total = _dl_expected_bytes
	var ratio := 0.0
	if total > 0:
		ratio = clampf(float(got) / float(total), 0.0, 1.0)
	if got != _dl_last_bytes or total != _dl_expected_bytes:
		_dl_last_bytes = got
		download_progress.emit(got, total, ratio)


func cancel_download() -> void:
	if not is_downloading:
		return
	is_downloading = false
	set_process(false)
	if _dl_req != null and is_instance_valid(_dl_req):
		_dl_req.cancel_request()
	_cleanup_download_request()
	_delete_if_exists(_dl_target)
	download_cancelled.emit()


func _cleanup_download_request() -> void:
	if _dl_req != null and is_instance_valid(_dl_req):
		_dl_req.queue_free()
	_dl_req = null


func _delete_if_exists(p: String) -> void:
	if p == "":
		return
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _on_download_completed(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if not is_downloading:
		return # cancelado
	is_downloading = false
	set_process(false)
	_cleanup_download_request()
	if result != HTTPRequest.RESULT_SUCCESS or code < 200 or code >= 300:
		_delete_if_exists(_dl_target)
		download_failed.emit("Falha no download (resultado %d, HTTP %d). Tente pelo navegador." % [result, code])
		return
	var size := 0
	if FileAccess.file_exists(_dl_target):
		var f := FileAccess.open(_dl_target, FileAccess.READ)
		if f != null:
			size = f.get_length()
			f.close()
	if size <= MIN_VALID_APK_BYTES:
		_delete_if_exists(_dl_target)
		download_failed.emit("Arquivo baixado inválido (%d bytes). Tente pelo navegador." % size)
		return
	if _dl_expected_bytes > 0 and size != _dl_expected_bytes:
		_delete_if_exists(_dl_target)
		download_failed.emit("Download incompleto (%s de %s). Tente novamente." % [format_mb(size), format_mb(_dl_expected_bytes)])
		return
	downloaded_apk_path = _dl_target
	download_progress.emit(size, size, 1.0)
	download_completed.emit(_dl_target, _dl_info)


## Tenta abrir o APK baixado no instalador do Android. Retorna true se o SO aceitou abrir.
func open_downloaded_apk() -> bool:
	if downloaded_apk_path == "" or not FileAccess.file_exists(downloaded_apk_path):
		return false
	var abs_path := ProjectSettings.globalize_path(downloaded_apk_path)
	var err := OS.shell_open(abs_path)
	if err != OK:
		err = OS.shell_open("file://" + abs_path)
	return err == OK


# ── UI ───────────────────────────────────────────────────────────────────────
func _panel_style(border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#0D182B")
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	return sb


func _make_button(text: String, bg: Color, border: Color, min_w: float = 160.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 44)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_font_size_override("font_size", 14)
	return b


func _make_overlay(parent: Node, node_name: String) -> Array:
	var existing := parent.get_node_or_null(node_name) as Control
	if existing != null:
		existing.queue_free()
	var root := Control.new()
	root.name = node_name
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.z_index = 96
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.05, 0.11, 0.78)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	parent.add_child(root)
	return [root, center]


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
	var parts := _make_overlay(parent, "NeoUpdateModal")
	var root := parts[0] as Control
	var center := parts[1] as CenterContainer

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(580, 340)
	card.add_theme_stylebox_override("panel", _panel_style(Color("#38BDF8")))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var title := Label.new()
	title.text = "NOVA ATUALIZAÇÃO DISPONÍVEL!"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color("#38BDF8"))
	vb.add_child(title)

	var size_txt := ""
	if int(data.get("file_size_bytes", 0)) > 0:
		size_txt = "  •  %s" % format_mb(int(data.get("file_size_bytes", 0)))
	var ver_lbl := Label.new()
	ver_lbl.text = "Versão atual: %s  →  Nova versão: %s%s" % [format_version(str(data.get("current_version", get_current_version()))), format_version(str(data.get("version", ""))), size_txt]
	ver_lbl.add_theme_font_size_override("font_size", 14)
	ver_lbl.add_theme_color_override("font_color", Color("#FACC15"))
	vb.add_child(ver_lbl)

	var info_lbl := Label.new()
	info_lbl.text = "O download acontece dentro do jogo. Depois é só confirmar \"Atualizar\" no Android — seus dados e conta são mantidos sem precisar apagar o app."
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
	later_btn.custom_minimum_size = Vector2(120, 44)
	later_btn.pressed.connect(func() -> void: root.queue_free())
	btns.add_child(later_btn)

	var update_btn := _make_button("BAIXAR E ATUALIZAR NO APP", Color("#16A34A"), Color("#86EFAC"), 270)
	update_btn.name = "DownloadInAppButton"
	update_btn.pressed.connect(func() -> void:
		root.queue_free()
		start_download_with_ui(parent, data)
	)
	btns.add_child(update_btn)
	return root


## Inicia o download e mostra o modal de progresso.
func start_download_with_ui(parent: Node, info: Dictionary = {}) -> Control:
	var modal := show_download_progress_modal(parent, info)
	if not is_downloading:
		start_download(info)
	return modal


func show_download_progress_modal(parent: Node, info: Dictionary = {}) -> Control:
	if parent == null:
		parent = get_tree().root
	var data := info if not info.is_empty() else latest_update_info
	var parts := _make_overlay(parent, "NeoDownloadModal")
	var root := parts[0] as Control
	var center := parts[1] as CenterContainer
	_progress_modal = root

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(560, 280)
	card.add_theme_stylebox_override("panel", _panel_style(Color("#4ADE80")))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var ver := format_version(str(data.get("version", "")))
	var status := Label.new()
	status.name = "DownloadStatusLabel"
	status.text = "Baixando Neo Royale %s..." % ver
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_font_size_override("font_size", 20)
	status.add_theme_color_override("font_color", Color("#4ADE80"))
	vb.add_child(status)

	var bar := ProgressBar.new()
	bar.name = "DownloadProgressBar"
	bar.min_value = 0
	bar.max_value = 100
	bar.value = 0
	bar.show_percentage = true
	bar.custom_minimum_size = Vector2(0, 30)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#0B1220")
	bg.set_corner_radius_all(8)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#22C55E")
	fill.set_corner_radius_all(8)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	vb.add_child(bar)

	var bytes_lbl := Label.new()
	bytes_lbl.name = "DownloadBytesLabel"
	bytes_lbl.text = "0,0 MB / %s" % format_mb(int(data.get("file_size_bytes", 0)))
	bytes_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bytes_lbl.add_theme_font_size_override("font_size", 14)
	bytes_lbl.add_theme_color_override("font_color", Color("#E2E8F0"))
	vb.add_child(bytes_lbl)

	var note := Label.new()
	note.name = "DownloadNoteLabel"
	note.text = "Mantenha o jogo aberto até terminar o download."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 12)
	note.add_theme_color_override("font_color", Color("#94A3B8"))
	vb.add_child(note)

	var btns := HBoxContainer.new()
	btns.name = "DownloadButtons"
	btns.alignment = BoxContainer.ALIGNMENT_END
	btns.add_theme_constant_override("separation", 10)
	vb.add_child(btns)

	var cancel_btn := _make_button("CANCELAR", Color("#7F1D1D"), Color("#FCA5A5"), 140)
	cancel_btn.name = "DownloadCancelButton"
	cancel_btn.pressed.connect(func() -> void:
		cancel_download()
		if is_instance_valid(root):
			root.queue_free()
	)
	btns.add_child(cancel_btn)

	var on_progress := func(got: int, total: int, ratio: float) -> void:
		if not is_instance_valid(root) or not is_instance_valid(bar):
			return
		bar.value = ratio * 100.0
		bytes_lbl.text = "%s / %s" % [format_mb(got) if got > 0 else "0,0 MB", format_mb(total)]

	var on_done := func(local_path: String, done_info: Dictionary) -> void:
		if not is_instance_valid(root):
			return
		_show_download_complete(root, vb, status, bar, bytes_lbl, note, btns, local_path, done_info)

	var on_fail := func(reason: String) -> void:
		if not is_instance_valid(root):
			return
		status.text = "Não foi possível baixar a atualização"
		status.add_theme_color_override("font_color", Color("#F87171"))
		note.text = reason
		for c in btns.get_children():
			c.queue_free()
		var close_btn := _make_button("FECHAR", Color("#1E293B"), Color("#64748B"), 120)
		close_btn.pressed.connect(func() -> void: root.queue_free())
		btns.add_child(close_btn)
		var retry := _make_button("TENTAR DE NOVO", Color("#0E7490"), Color("#67E8F9"), 170)
		retry.pressed.connect(func() -> void:
			root.queue_free()
			start_download_with_ui(parent, data)
		)
		btns.add_child(retry)
		var browser := _make_button("BAIXAR PELO NAVEGADOR", Color("#1D4ED8"), Color("#93C5FD"), 230)
		browser.pressed.connect(func() -> void: open_update_download(str(data.get("apk_url", ""))))
		btns.add_child(browser)

	download_progress.connect(on_progress)
	download_completed.connect(on_done)
	download_failed.connect(on_fail)
	root.tree_exiting.connect(func() -> void:
		if download_progress.is_connected(on_progress):
			download_progress.disconnect(on_progress)
		if download_completed.is_connected(on_done):
			download_completed.disconnect(on_done)
		if download_failed.is_connected(on_fail):
			download_failed.disconnect(on_fail)
	)
	return root


func _show_download_complete(root: Control, _vb: VBoxContainer, status: Label, bar: ProgressBar, bytes_lbl: Label, note: Label, btns: HBoxContainer, local_path: String, done_info: Dictionary) -> void:
	bar.value = 100
	status.text = "Download concluído! Neo Royale %s" % format_version(str(done_info.get("version", "")))
	var abs_path := ProjectSettings.globalize_path(local_path)
	bytes_lbl.text = "Arquivo salvo em: %s" % abs_path
	bytes_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var opened := open_downloaded_apk()
	note.text = ("O instalador do Android foi aberto. " if opened else "Toque em ABRIR INSTALADOR. ") + "O Android vai pedir para confirmar \"Atualizar\" (e, na primeira vez, pode pedir para permitir a instalação de apps desta fonte). Não precisa desinstalar: a atualização entra por cima e mantém sua conta."
	for c in btns.get_children():
		c.queue_free()
	var close_btn := _make_button("FECHAR", Color("#1E293B"), Color("#64748B"), 110)
	close_btn.pressed.connect(func() -> void: root.queue_free())
	btns.add_child(close_btn)
	var browser := _make_button("BAIXAR PELO NAVEGADOR (SE O ANDROID BLOQUEAR)", Color("#1D4ED8"), Color("#93C5FD"), 300)
	browser.name = "DownloadBrowserFallbackButton"
	browser.pressed.connect(func() -> void: open_update_download(str(done_info.get("apk_url", ""))))
	btns.add_child(browser)
	var install := _make_button("ABRIR INSTALADOR", Color("#16A34A"), Color("#86EFAC"), 190)
	install.name = "OpenInstallerButton"
	install.pressed.connect(func() -> void:
		if not open_downloaded_apk():
			note.text = "O Android não deixou abrir o instalador direto pelo jogo. Use \"BAIXAR PELO NAVEGADOR\" e toque no APK baixado para instalar por cima."
	)
	btns.add_child(install)
