extends Node
## Teste v0.14: UpdaterSystem (atualizar.js) — parsing, fallback e download in-app com progresso.
var passed := 0
var failed := 0
var progress_events := 0
var max_ratio := 0.0

func ok(cond: bool, name: String) -> void:
	if cond:
		passed += 1
		print("[PASS] ", name)
	else:
		failed += 1
		print("[FAIL] ", name)

func _ready() -> void:
	await get_tree().process_frame
	var upd := get_node("/root/UpdaterSystem")
	ok(upd.get_current_version() == "0.14.0", "versão instalada lida do project.godot = 0.14.0")

	# 1) Parsing do JSON do servidor /api/atualizar
	var srv := {
		"ok": true, "hasUpdate": true, "currentVersion": "0.13.0", "latestVersion": "0.14.0", "version": "0.14.0",
		"versionCode": 14, "fileName": "NeoRoyale-TestBuild-v14.apk", "fileSizeBytes": 122151475,
		"downloadUrl": "https://github.com/x/y/releases/download/v0.14.0/NeoRoyale-TestBuild-v14.apk",
		"apkUrl": "https://github.com/x/y/releases/download/v0.14.0/NeoRoyale-TestBuild-v14.apk",
		"changelog": ["Linha A", "Linha B"],
	}
	var n: Dictionary = upd.normalize_update_payload(srv, "server")
	ok(n["version"] == "0.14.0", "servidor: versão 0.14.0 extraída")
	ok(str(n["apk_url"]).ends_with("v14.apk"), "servidor: apkUrl extraída")
	ok(int(n["file_size_bytes"]) == 122151475, "servidor: tamanho do APK extraído")
	ok(str(n["changelog"]).contains("Linha A") and str(n["changelog"]).contains("Linha B"), "servidor: changelog em lista convertido para texto")

	# 2) Parsing do GitHub Releases API
	var gh := {"tag_name": "v0.15.0", "name": "Neo Royale v0.15.0", "body": "notas", "html_url": "https://github.com/x",
		"assets": [{"name": "notes.txt", "browser_download_url": "https://x/notes.txt"}, {"name": "NeoRoyale-TestBuild-v15.apk", "browser_download_url": "https://x/v15.apk", "size": 5000}]}
	var g: Dictionary = upd.normalize_update_payload(gh, "github")
	ok(g["version"] == "0.15.0" and g["apk_url"] == "https://x/v15.apk" and int(g["file_size_bytes"]) == 5000, "GitHub: tag/asset APK extraídos")
	ok(upd.compare_semver("0.14.0", "0.13.0") > 0 and upd.compare_semver("v0.14.0", "0.14.0") == 0, "comparação semver")
	ok(upd.format_mb(122151475) == "116,5 MB", "formatação MB pt-BR: " + upd.format_mb(122151475))

	# 3) Push WS update_available do servidor
	var pushed := [false]
	upd.update_available.connect(func(_i: Dictionary) -> void: pushed[0] = true)
	var oc := get_node("/root/OnlineClient")
	ok(oc.has_signal("server_update_available"), "OnlineClient expõe sinal server_update_available")
	oc.server_update_available.emit({"type": "update_available", "version": "0.14.0", "downloadUrl": "https://x/a.apk"})
	ok(not pushed[0], "push WS com mesma versão instalada é ignorado")
	oc.server_update_available.emit({"type": "update_available", "version": "0.99.0", "downloadUrl": "https://x/a.apk", "fileSizeBytes": 10})
	ok(pushed[0] and upd.has_update, "push WS com versão nova dispara update_available")

	# 4) Toggle de verificação automática persistido
	upd.set_auto_check_enabled(false)
	ok(not upd.is_auto_check_enabled(), "toggle auto-check desligado")
	upd.set_auto_check_enabled(true)
	ok(upd.is_auto_check_enabled(), "toggle auto-check ligado")

	# 5) Checagem real contra o servidor local /api/atualizar (fallback GitHub se offline)
	var done := [false]
	var status := [""]
	upd.update_available.connect(func(_i: Dictionary) -> void: done[0] = true; status[0] = "available")
	upd.update_not_available.connect(func(_v: String) -> void: done[0] = true; status[0] = "none")
	upd.update_check_failed.connect(func(_r: String) -> void: done[0] = true; status[0] = "failed")
	upd.check_for_updates(false)
	var t := 0.0
	while not done[0] and t < 30.0:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
	print("[INFO] check status=", status[0], " source=", upd.last_check_source, " msg=", upd.last_check_status)
	ok(done[0] and status[0] != "failed", "checagem de atualização concluiu via servidor/GitHub/manifesto")

	# 6) Download in-app com progresso (arquivo de teste ~3 MB servido localmente, com redirect 302)
	var prog := func(_g: int, _t: int, r: float) -> void:
		progress_events += 1
		max_ratio = maxf(max_ratio, r)
	upd.download_progress.connect(prog)
	var dl_done := [false]
	var dl_path := [""]
	var dl_err := [""]
	upd.download_completed.connect(func(p: String, _i: Dictionary) -> void: dl_done[0] = true; dl_path[0] = p)
	upd.download_failed.connect(func(r: String) -> void: dl_done[0] = true; dl_err[0] = r)
	var started: bool = upd.start_download({"apk_url": "http://127.0.0.1:3199/redirect.apk", "file_name": "NeoRoyale-test-download.apk", "file_size_bytes": 3 * 1024 * 1024, "version": "0.99.0"})
	ok(started, "download in-app iniciado")
	t = 0.0
	while not dl_done[0] and t < 60.0:
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	ok(dl_done[0] and dl_err[0] == "", "download concluído seguindo redirect 302 " + dl_err[0])
	ok(progress_events >= 2 and max_ratio >= 0.999, "sinais de progresso emitidos (eventos=%d, max=%.2f)" % [progress_events, max_ratio])
	ok(dl_path[0] != "" and FileAccess.file_exists(dl_path[0]), "arquivo baixado existe: " + dl_path[0])
	if dl_path[0] != "":
		var f := FileAccess.open(dl_path[0], FileAccess.READ)
		ok(f != null and f.get_length() == 3 * 1024 * 1024, "tamanho do arquivo baixado confere (3 MB)")

	# 7) Modal de progresso + cancelamento
	var modal: Control = upd.start_download_with_ui(self, {"apk_url": "http://127.0.0.1:3199/slow.apk", "file_name": "NeoRoyale-slow.apk", "file_size_bytes": 20 * 1024 * 1024, "version": "0.99.0"})
	await get_tree().create_timer(0.6).timeout
	ok(modal != null and modal.find_child("DownloadProgressBar", true, false) != null, "modal de progresso in-app criado com barra")
	var target_slow := "user://updates/NeoRoyale-slow.apk"
	upd.cancel_download()
	await get_tree().process_frame
	ok(not upd.is_downloading and not FileAccess.file_exists(target_slow), "cancelar aborta download e apaga arquivo parcial")

	# 8) Arquivo pequeno/ inválido é rejeitado
	dl_done[0] = false
	dl_err[0] = ""
	upd.start_download({"apk_url": "http://127.0.0.1:3199/small.apk", "file_name": "NeoRoyale-small.apk", "version": "0.99.0"})
	t = 0.0
	while not dl_done[0] and t < 20.0:
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	ok(dl_err[0] != "", "arquivo < 1 MB rejeitado: " + dl_err[0])

	print("RESULT: %d passed, %d failed" % [passed, failed])
	print("UPDATER_V14_TESTS_PASSED" if failed == 0 else "UPDATER_V14_TESTS_FAILED")
	get_tree().quit(0 if failed == 0 else 1)
