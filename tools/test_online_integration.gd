extends Node

var _status_done := false
var _status_res := {}
var _sync_done := false
var _sync_ok := false
var _sync_resp := {}
var _lb_done := false
var _lb_ok := false
var _lb_entries := []


func _ready() -> void:
	var mode := OS.get_environment("ONLINE_TEST_MODE").strip_edges()
	var url := OS.get_environment("NEO_SERVER_URL").strip_edges()
	if url == "":
		url = "http://127.0.0.1:3185"
	OnlineClient.set_base_url(url)

	if mode == "maintenance":
		OnlineClient.status_updated.connect(func(online: bool, maint: bool, msg: String, eta: String) -> void:
			_status_res = {"online": online, "maintenance": maint, "message": msg, "eta": eta}
			_status_done = true
		)
		OnlineClient.check_status()
		var t := 0.0
		while not _status_done and t < 6.0:
			await get_tree().process_frame
			t += get_process_delta_time()
		print("STATUS_TEST:", JSON.stringify(_status_res))
		OnlineClient.shutdown_requests()
		if bool(_status_res.get("online", false)) and bool(_status_res.get("maintenance", false)):
			print("ONLINE_MAINTENANCE_PASS")
			get_tree().quit(0)
		else:
			printerr("ONLINE_MAINTENANCE_FAIL")
			get_tree().quit(1)
		return

	# Default mode: match_sync + leaderboard
	OnlineClient.match_synced.connect(func(ok: bool, resp: Dictionary) -> void:
		_sync_ok = ok
		_sync_resp = resp
		_sync_done = true
	)
	OnlineClient.leaderboard_loaded.connect(func(ok: bool, entries: Array) -> void:
		_lb_ok = ok
		_lb_entries = entries
		_lb_done = true
	)

	var fake_hash := "a".repeat(64)
	OnlineClient.submit_ranked_match({
		"playerId": "jade_live_test",
		"playerName": "JadeLive",
		"matchId": "match_live_3185_01",
		"placement": 1,
		"totalPlayers": 40,
		"kills": 7,
		"damage": 1180,
		"survivalSeconds": 745,
		"mvp": true,
		"payload_hash": fake_hash,
	})
	var t1 := 0.0
	while not _sync_done and t1 < 6.0:
		await get_tree().process_frame
		t1 += get_process_delta_time()

	OnlineClient.fetch_leaderboard(20)
	var t2 := 0.0
	while not _lb_done and t2 < 6.0:
		await get_tree().process_frame
		t2 += get_process_delta_time()

	print("MATCH_SYNC_OK:", _sync_ok, " rpDelta:", _sync_resp.get("rpDelta", null), " payloadHash:", str(_sync_resp.get("payloadHash", "")).substr(0, 12))
	print("LEADERBOARD_OK:", _lb_ok, " count:", _lb_entries.size())
	OnlineClient.shutdown_requests()

	if _sync_ok and _lb_ok and _lb_entries.size() >= 1:
		print("ONLINE_SYNC_PASS")
		get_tree().quit(0)
	else:
		printerr("ONLINE_SYNC_FAIL: ", _sync_resp)
		get_tree().quit(1)
