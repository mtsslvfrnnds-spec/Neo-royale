extends Node
## Cliente Online Oficial do Neo Royale (v8) — conecta o Godot 4 ao servidor Node.js via
## HTTP (Ranqueada / Manutenção / Fallback Salas) e WebSocket em tempo real (Salas Personalizadas + PvP 20Hz).
## Descarte 100% limpo no _exit_tree (zero vazamentos no ObjectDB) e fallback offline gracioso.

signal status_updated(online: bool, maintenance: bool, message: String, eta: String)
signal match_synced(ok: bool, server_response: Dictionary)
signal leaderboard_loaded(ok: bool, entries: Array)

# Sinais de Salas Personalizadas & Multiplayer em Tempo Real (v8)
signal ws_status_changed(connected: bool, label: String)
signal rooms_list_updated(rooms: Array)
signal room_state_updated(room: Dictionary)
signal room_chat_received(sender: String, text: String)
signal room_error_received(message: String)
signal match_started(match_data: Dictionary)
signal remote_state_received(player_id: String, state: Dictionary)
signal remote_player_left(player_id: String)
signal remote_player_shot(shooter_id: String, origin: Vector3, dir: Vector3, weapon_id: String)
signal pvp_damaged(attacker_id: String, damage: float, attacker_pos: Vector3, new_hp: float, new_shield: float)
signal pvp_eliminated(victim_id: String, victim_name: String, killer_name: String, weapon_name: String)
signal pvp_match_won(winner_name: String)

# Sinais de Amigos & Ranqueada Duo (v11)
signal friends_state_updated(state: Dictionary)
signal friend_request_received(request: Dictionary)
signal friend_action_result(action: String, ok: bool, message: String)
signal duo_party_updated(party: Dictionary)
signal duo_invite_received(invite: Dictionary)
signal duo_error_received(message: String)
signal auth_completed(ok: bool, data: Dictionary, error_msg: String)
signal matchmaking_status_updated(status: Dictionary)
signal matchmaking_found(match_data: Dictionary)
signal matchmaking_cancelled()
signal server_update_available(info: Dictionary) # atualizar.js: push WS "update_available"

const DEFAULT_BASE_URL := "https://possess-cooling-silly-detection.trycloudflare.com"
const REQUEST_TIMEOUT_SEC := 6.0
const PING_INTERVAL_SEC := 14.0
const RECONNECT_DELAY_SEC := 2.0

var base_url: String = DEFAULT_BASE_URL
var is_online: bool = false
var maintenance_active: bool = false
var maintenance_title: String = "JOGO EM MANUTENÇÃO"
var maintenance_message: String = ""
var maintenance_eta: String = ""
var server_version: String = ""
var last_leaderboard: Array = []
var last_sync_response: Dictionary = {}

# Estado WebSocket Multiplayer
var ws_connected: bool = false
var ws_connecting: bool = false
var ws_status_label: String = "OFFLINE"
var local_player_id: String = ""
var current_room: Dictionary = {}
var active_match: Dictionary = {}
var cached_rooms: Array = []

# Estado de Amigos & Grupo Duo (v11)
var local_friend_code: String = ""
var friends_list: Array = []
var incoming_friend_requests: Array = []
var outgoing_friend_requests: Array = []
var current_duo_party: Dictionary = {}
var pending_duo_invite: Dictionary = {}

var _active_requests: Array[HTTPRequest] = []
var _ws: WebSocketPeer = null
var _ws_was_open: bool = false
var _auto_reconnect: bool = false
var _reconnect_timer: float = 0.0
var _ping_timer: float = 0.0
var _outbound_queue: Array[Dictionary] = []


func _ready() -> void:
	_ensure_player_id()
	var env_url := OS.get_environment("NEO_SERVER_URL").strip_edges()
	if env_url != "":
		set_base_url(env_url)
	elif GameState != null and str(GameState.server_http_url).strip_edges() != "":
		var gs_url := str(GameState.server_http_url).strip_edges()
		var is_stale_tunnel := gs_url.find(".trycloudflare.com") != -1 and normalize_base_url(gs_url) != DEFAULT_BASE_URL
		if gs_url == "http://127.0.0.1:3000" or gs_url == "http://localhost:3000" or is_stale_tunnel:
			set_base_url(DEFAULT_BASE_URL)
		else:
			set_base_url(gs_url)


func _exit_tree() -> void:
	disconnect_ws()
	shutdown_requests()


func _ensure_player_id() -> void:
	if local_player_id != "":
		return
	if GameState != null and str(GameState.get("player_id")).strip_edges() != "":
		local_player_id = str(GameState.get("player_id")).strip_edges()
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	local_player_id = "nr_%d_%d" % [int(Time.get_unix_time_from_system()) % 100000, rng.randi_range(1000, 9999)]


func shutdown_requests() -> void:
	for req in _active_requests:
		if is_instance_valid(req):
			req.cancel_request()
			if req.get_parent() == self:
				remove_child(req)
			req.free()
	_active_requests.clear()


static func normalize_base_url(url: String) -> String:
	var clean := url.strip_edges()
	if clean == "":
		return ""
	if clean.begins_with("wss://"):
		clean = "https://" + clean.substr(6)
	elif clean.begins_with("ws://"):
		clean = "http://" + clean.substr(5)
	elif not clean.begins_with("https://") and not clean.begins_with("http://"):
		clean = "https://" + clean
	var changed := true
	while changed:
		changed = false
		while clean.ends_with("/"):
			clean = clean.substr(0, clean.length() - 1)
			changed = true
		for suffix in ["/api/health", "/api/rooms", "/ws"]:
			if clean.ends_with(suffix):
				clean = clean.substr(0, clean.length() - suffix.length())
				changed = true
	return clean


func set_base_url(url: String) -> void:
	var clean := normalize_base_url(url)
	if clean == "":
		return
	var changed := clean != base_url
	base_url = clean
	if GameState != null:
		GameState.server_http_url = clean
		GameState.server_ws_url = clean.replace("https://", "wss://").replace("http://", "ws://")
		GameState.settings["server_url"] = clean
	if changed and (_ws != null or _auto_reconnect):
		disconnect_ws()
		if DisplayServer.get_name() != "headless":
			connect_ws()


func get_ws_url() -> String:
	var ws_base := base_url
	if ws_base.begins_with("https://"):
		ws_base = "wss://" + ws_base.substr(8)
	elif ws_base.begins_with("http://"):
		ws_base = "ws://" + ws_base.substr(7)
	elif not ws_base.begins_with("ws://") and not ws_base.begins_with("wss://"):
		ws_base = "wss://" + ws_base
	if not ws_base.ends_with("/ws"):
		ws_base += "/ws"
	return ws_base


func is_in_multiplayer_match() -> bool:
	return not active_match.is_empty()


func get_local_nickname() -> String:
	if GameState != null and str(GameState.player_name).strip_edges() != "":
		return str(GameState.player_name).strip_edges()
	return "Jogador"


func get_local_char_id() -> String:
	var inv := get_node_or_null("/root/InventoryManager")
	if inv != null and inv.has_method("get_equipped_character_id"):
		return str(inv.call("get_equipped_character_id"))
	return "char_ayla"


func get_local_jetpack_skin() -> String:
	var inv := get_node_or_null("/root/InventoryManager")
	if inv != null and inv.has_method("get_equipped_jetpack_skin_id"):
		return str(inv.call("get_equipped_jetpack_skin_id"))
	if inv != null and inv.has_method("get_equipped_jetpack_id"):
		return str(inv.call("get_equipped_jetpack_id"))
	return "jetpack_universal"


func get_local_weapon_skin() -> String:
	var inv := get_node_or_null("/root/InventoryManager")
	if inv != null and inv.has_method("get_equipped_weapon_skin_id"):
		return str(inv.call("get_equipped_weapon_skin_id"))
	return "wpn_default"


# ───────────────────────── WEBSOCKET MULTIPLAYER ─────────────────────────

func connect_ws() -> void:
	_ensure_player_id()
	if _ws != null:
		var st := _ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN or st == WebSocketPeer.STATE_CONNECTING:
			return
	_auto_reconnect = true
	_reconnect_timer = 0.0
	_ws_was_open = false
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 65536
	_ws.outbound_buffer_size = 65536
	var ws_url := get_ws_url()
	var err: int
	if ws_url.begins_with("wss://"):
		err = _ws.connect_to_url(ws_url, TLSOptions.client())
	else:
		err = _ws.connect_to_url(ws_url)
	if err != OK:
		ws_connected = false
		ws_connecting = false
		ws_status_label = "OFFLINE"
		_ws = null
		ws_status_changed.emit(false, ws_status_label)
		return
	ws_connecting = true
	ws_connected = false
	ws_status_label = "CONECTANDO..."
	ws_status_changed.emit(false, ws_status_label)


func disconnect_ws() -> void:
	_auto_reconnect = false
	_reconnect_timer = 0.0
	_outbound_queue.clear()
	if _ws != null:
		var st := _ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN or st == WebSocketPeer.STATE_CONNECTING:
			_ws.close(1000, "client_disconnect")
		_ws = null
	_ws_was_open = false
	ws_connected = false
	ws_connecting = false
	ws_status_label = "OFFLINE"


func _send_ws(payload: Dictionary) -> void:
	if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(JSON.stringify(payload))
	else:
		if _outbound_queue.size() < 32:
			_outbound_queue.append(payload)
		if _ws == null and DisplayServer.get_name() != "headless":
			connect_ws()


func _process(delta: float) -> void:
	if _ws == null:
		if _auto_reconnect and DisplayServer.get_name() != "headless":
			_reconnect_timer += delta
			if _reconnect_timer >= RECONNECT_DELAY_SEC:
				_reconnect_timer = 0.0
				connect_ws()
		return

	_ws.poll()
	var state := _ws.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		if not _ws_was_open:
			_ws_was_open = true
			ws_connected = true
			ws_connecting = false
			is_online = true
			ws_status_label = "SERVIDOR ONLINE"
			_ping_timer = 0.0
			ws_status_changed.emit(true, ws_status_label)
			send_hello()
			for qmsg in _outbound_queue:
				_ws.send_text(JSON.stringify(qmsg))
			_outbound_queue.clear()

		while _ws.get_available_packet_count() > 0:
			var pkt := _ws.get_packet()
			if _ws.was_string_packet():
				_handle_ws_text(pkt.get_string_from_utf8())

		_ping_timer += delta
		if _ping_timer >= PING_INTERVAL_SEC:
			_ping_timer = 0.0
			_ws.send_text('{"type":"ping"}')
	elif state == WebSocketPeer.STATE_CLOSED:
		var was_active := _ws_was_open or ws_connecting
		_ws = null
		_ws_was_open = false
		ws_connected = false
		ws_connecting = false
		ws_status_label = "OFFLINE"
		if was_active:
			ws_status_changed.emit(false, ws_status_label)


func _handle_ws_text(raw: String) -> void:
	var json := JSON.new()
	if json.parse(raw) != OK:
		return
	if typeof(json.data) != TYPE_DICTIONARY:
		return
	var msg := json.data as Dictionary
	var t := str(msg.get("type", ""))
	match t:
		"welcome":
			var fc := str(msg.get("friendCode", msg.get("friend_code", "")))
			if fc != "":
				local_friend_code = fc
			if str(msg.get("player_id", "")) != "":
				local_player_id = str(msg.get("player_id"))
			if typeof(msg.get("rooms")) == TYPE_ARRAY:
				cached_rooms = (msg["rooms"] as Array).duplicate(true)
				rooms_list_updated.emit(cached_rooms)
		"rooms_list":
			if typeof(msg.get("rooms")) == TYPE_ARRAY:
				cached_rooms = (msg["rooms"] as Array).duplicate(true)
				rooms_list_updated.emit(cached_rooms)
		"room_state":
			if typeof(msg.get("room")) == TYPE_DICTIONARY:
				current_room = (msg["room"] as Dictionary).duplicate(true)
				room_state_updated.emit(current_room)
		"room_left":
			current_room = {}
			room_state_updated.emit({})
		"room_chat":
			room_chat_received.emit(str(msg.get("sender", "Jogador")), str(msg.get("text", "")))
		"error":
			room_error_received.emit(str(msg.get("message", "Erro no servidor.")))
		"match_start":
			active_match = msg.duplicate(true)
			match_started.emit(active_match)
		"matchmaking_status":
			matchmaking_status_updated.emit(msg)
		"matchmaking_found":
			active_match = msg.duplicate(true)
			matchmaking_found.emit(active_match)
		"matchmaking_cancelled":
			matchmaking_cancelled.emit()
		"remote_state":
			var pid := str(msg.get("player_id", ""))
			if pid != "" and pid != local_player_id:
				remote_state_received.emit(pid, msg)
		"remote_player_left", "player_left":
			var pid := str(msg.get("player_id", msg.get("playerId", "")))
			if pid != "" and pid != local_player_id:
				remote_player_left.emit(pid)
		"player_shoot":
			var sid := str(msg.get("shooter_id", ""))
			if sid != "" and sid != local_player_id:
				var o_arr: Array = msg.get("origin", [0, 0, 0]) if typeof(msg.get("origin")) == TYPE_ARRAY else [0, 0, 0]
				var d_arr: Array = msg.get("dir", [0, 0, -1]) if typeof(msg.get("dir")) == TYPE_ARRAY else [0, 0, -1]
				var o_v := Vector3(float(o_arr[0]), float(o_arr[1]), float(o_arr[2])) if o_arr.size() >= 3 else Vector3.ZERO
				var d_v := Vector3(float(d_arr[0]), float(d_arr[1]), float(d_arr[2])) if d_arr.size() >= 3 else Vector3.FORWARD
				remote_player_shot.emit(sid, o_v, d_v, str(msg.get("weapon_id", "ar")))
		"player_damaged":
			var tid := str(msg.get("target_id", ""))
			var atk_id := str(msg.get("attacker_id", ""))
			var dmg := float(msg.get("damage", 0.0))
			var nhp := float(msg.get("new_hp", 100.0))
			var nsh := float(msg.get("new_shield", 0.0))
			var ap_arr: Array = msg.get("attacker_pos", [0, 0, 0]) if typeof(msg.get("attacker_pos")) == TYPE_ARRAY else [0, 0, 0]
			var ap_v := Vector3(float(ap_arr[0]), float(ap_arr[1]), float(ap_arr[2])) if ap_arr.size() >= 3 else Vector3.ZERO
			if tid == local_player_id:
				pvp_damaged.emit(atk_id, dmg, ap_v, nhp, nsh)
			else:
				# Atualiza barra de HP do jogador remoto nos outros clientes
				remote_state_received.emit(tid, {"player_id": tid, "hp": nhp, "shield": nsh, "hp_only": true})
		"player_eliminated":
			pvp_eliminated.emit(
				str(msg.get("victim_id", "")),
				str(msg.get("victim_name", "Jogador")),
				str(msg.get("killer_name", "Jogador")),
				str(msg.get("weapon_name", "AR-24 Neo"))
			)
		"match_winner":
			pvp_match_won.emit(str(msg.get("winner_name", "Campeão")))
		"friends_state":
			var prof: Variant = msg.get("profile", {})
			if typeof(prof) == TYPE_DICTIONARY:
				var pfc := str((prof as Dictionary).get("friendCode", ""))
				if pfc != "":
					local_friend_code = pfc
			if typeof(msg.get("friends")) == TYPE_ARRAY:
				friends_list = (msg["friends"] as Array).duplicate(true)
			if typeof(msg.get("incomingRequests")) == TYPE_ARRAY:
				incoming_friend_requests = (msg["incomingRequests"] as Array).duplicate(true)
			if typeof(msg.get("outgoingRequests")) == TYPE_ARRAY:
				outgoing_friend_requests = (msg["outgoingRequests"] as Array).duplicate(true)
			var pty: Variant = msg.get("party", null)
			if typeof(pty) == TYPE_DICTIONARY:
				current_duo_party = (pty as Dictionary).duplicate(true)
				if GameState != null:
					GameState.duo_party = current_duo_party
				_sync_duo_partner_to_gamestate(current_duo_party)
				duo_party_updated.emit(current_duo_party)
			friends_state_updated.emit({
				"friendCode": get_local_friend_code(),
				"friends": friends_list,
				"incomingRequests": incoming_friend_requests,
				"outgoingRequests": outgoing_friend_requests,
				"party": current_duo_party,
			})
		"friend_request_received":
			if typeof(msg.get("request")) == TYPE_DICTIONARY:
				friend_request_received.emit((msg["request"] as Dictionary).duplicate(true))
		"friend_action_result":
			var act := str(msg.get("action", ""))
			var ok_act := bool(msg.get("ok", false))
			var err_msg := str(msg.get("error", ""))
			if err_msg == "" and ok_act:
				err_msg = "Ação concluída!"
			friend_action_result.emit(act, ok_act, err_msg)
		"duo_party_updated":
			var pty2: Variant = msg.get("party", null)
			if typeof(pty2) == TYPE_DICTIONARY:
				current_duo_party = (pty2 as Dictionary).duplicate(true)
			else:
				current_duo_party = {}
			if GameState != null:
				GameState.duo_party = current_duo_party
			_sync_duo_partner_to_gamestate(current_duo_party)
			duo_party_updated.emit(current_duo_party)
		"duo_invite_received":
			if typeof(msg.get("invite")) == TYPE_DICTIONARY:
				pending_duo_invite = (msg["invite"] as Dictionary).duplicate(true)
				duo_invite_received.emit(pending_duo_invite)
		"duo_invite_sent":
			friend_action_result.emit("duo_invite", true, "Convite Duo enviado para " + str(msg.get("targetName", "amigo")) + "!")
		"duo_invite_declined":
			duo_error_received.emit(str(msg.get("byName", "Amigo")) + " recusou o convite Duo.")
		"update_available":
			server_update_available.emit(msg.duplicate(true))
		"duo_error":
			duo_error_received.emit(str(msg.get("message", "Erro no grupo Duo.")))
		"pong":
			pass


# ── API de Salas e Partida ──

func send_hello() -> void:
	_ensure_player_id()
	var payload := {
		"type": "hello",
		"player_id": local_player_id,
		"nickname": get_local_nickname(),
		"char_id": get_local_char_id(),
		"jetpack_skin": get_local_jetpack_skin(),
		"weapon_skin": get_local_weapon_skin(),
	}
	if GameState != null:
		if GameState.account_id != "":
			payload["account_id"] = GameState.account_id
			payload["friendCode"] = GameState.account_id
		if GameState.auth_token != "":
			payload["token"] = GameState.auth_token
	_send_ws(payload)


func request_rooms_list() -> void:
	if ws_connected:
		_send_ws({"type": "list_rooms"})
	else:
		_fetch_rooms_http_fallback()


func _fetch_rooms_http_fallback() -> void:
	var req := _spawn_request()
	var url := base_url + "/api/rooms"
	req.request_completed.connect(func(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		_release_request(req)
		if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
			return
		var parsed: Variant = _parse_json_body(body)
		if typeof(parsed) == TYPE_DICTIONARY:
			var d := parsed as Dictionary
			if typeof(d.get("rooms")) == TYPE_ARRAY:
				cached_rooms = (d["rooms"] as Array).duplicate(true)
				rooms_list_updated.emit(cached_rooms)
	)
	if req.request(url, ["Accept: application/json"], HTTPClient.METHOD_GET) != OK:
		_release_request(req)


func create_room(room_name: String, mode: String = "Solo", max_players: int = 8, is_public: bool = true, fill_bots: bool = true, map_id: String = "ilha_verde", role: String = "player") -> void:
	if GameState != null:
		GameState.selected_custom_map = map_id
		GameState.is_spectator = (role == "spectator")
	_send_ws({
		"type": "create_room",
		"name": room_name,
		"mode": mode,
		"max_players": clampi(max_players, 2, 16),
		"is_public": is_public,
		"fill_bots": fill_bots,
		"map": map_id,
		"map_id": map_id,
		"role": role,
		"spectator": role == "spectator",
		"nickname": get_local_nickname(),
		"char_id": get_local_char_id(),
		"jetpack_skin": get_local_jetpack_skin(),
		"weapon_skin": get_local_weapon_skin(),
	})


func join_room(code: String, role: String = "player") -> void:
	var clean := code.strip_edges()
	if clean == "":
		room_error_received.emit("Digite o código da sala.")
		return
	if GameState != null:
		GameState.is_spectator = (role == "spectator")
	_send_ws({
		"type": "join_room",
		"code": clean,
		"role": role,
		"spectator": role == "spectator",
		"nickname": get_local_nickname(),
		"char_id": get_local_char_id(),
		"jetpack_skin": get_local_jetpack_skin(),
		"weapon_skin": get_local_weapon_skin(),
	})


func set_room_role(role: String) -> void:
	var clean_role := "spectator" if role == "spectator" else "player"
	if GameState != null:
		GameState.is_spectator = (clean_role == "spectator")
	_send_ws({"type": "set_role", "role": clean_role, "spectator": clean_role == "spectator"})


func set_ready(ready: bool) -> void:
	_send_ws({"type": "set_ready", "ready": ready})


func send_room_chat(text: String) -> void:
	var clean := text.strip_edges()
	if clean == "":
		return
	_send_ws({"type": "room_chat", "text": clean})


func leave_room() -> void:
	if ws_connected:
		_send_ws({"type": "leave_room"})
	current_room = {}
	room_state_updated.emit({})


func start_match() -> void:
	_send_ws({"type": "start_match"})


func clear_active_match() -> void:
	if ws_connected and not active_match.is_empty():
		_send_ws({"type": "match_leave"})
	active_match = {}
	current_room = {}


func send_player_state(pos: Vector3, yaw: float, anim: String, char_id: String, jetpack_skin: String, weapon_id: String, holstered: bool, hp: float, shield: float, is_flying: bool) -> void:
	if not ws_connected or active_match.is_empty():
		return
	_ws.send_text(JSON.stringify({
		"type": "player_state",
		"pos": [snappedf(pos.x, 0.01), snappedf(pos.y, 0.01), snappedf(pos.z, 0.01)],
		"yaw": snappedf(yaw, 0.01),
		"anim": anim,
		"char_id": char_id,
		"jetpack_skin": jetpack_skin,
		"weapon_id": weapon_id,
		"holstered": holstered,
		"hp": snappedf(hp, 0.1),
		"shield": snappedf(shield, 0.1),
		"is_flying": is_flying,
	}))


func send_player_shoot(origin: Vector3, dir: Vector3, weapon_id: String, weapon_name: String) -> void:
	if not ws_connected or active_match.is_empty():
		return
	_ws.send_text(JSON.stringify({
		"type": "player_shoot",
		"origin": [snappedf(origin.x, 0.01), snappedf(origin.y, 0.01), snappedf(origin.z, 0.01)],
		"dir": [snappedf(dir.x, 0.001), snappedf(dir.y, 0.001), snappedf(dir.z, 0.001)],
		"weapon_id": weapon_id,
		"weapon_name": weapon_name,
	}))


func send_player_hit(target_id: String, damage: float, is_headshot: bool, weapon_name: String, attacker_pos: Vector3) -> void:
	if not ws_connected or active_match.is_empty() or target_id == "":
		return
	_ws.send_text(JSON.stringify({
		"type": "player_hit",
		"target_id": target_id,
		"damage": snappedf(damage, 0.1),
		"is_headshot": is_headshot,
		"weapon_name": weapon_name,
		"attacker_pos": [snappedf(attacker_pos.x, 0.01), snappedf(attacker_pos.y, 0.01), snappedf(attacker_pos.z, 0.01)],
	}))


# ───────────────────────── HTTP REST (STATUS / RANQUEADA) ─────────────────────────

func _spawn_request() -> HTTPRequest:
	var req := HTTPRequest.new()
	req.timeout = REQUEST_TIMEOUT_SEC
	req.use_threads = false
	add_child(req)
	_active_requests.append(req)
	return req


func _release_request(req: HTTPRequest) -> void:
	_active_requests.erase(req)
	if is_instance_valid(req):
		if req.get_parent() == self:
			remove_child(req)
		req.queue_free()


func _parse_json_body(body: PackedByteArray) -> Variant:
	if body.is_empty():
		return null
	var text := body.get_string_from_utf8()
	if text.strip_edges() == "":
		return null
	var json := JSON.new()
	if json.parse(text) != OK:
		return null
	return json.data


func _apply_maintenance_response(response_code: int, parsed: Variant) -> bool:
	if response_code != 503 or typeof(parsed) != TYPE_DICTIONARY:
		return false
	var data := parsed as Dictionary
	var maint_val: Variant = data.get("maintenance", null)
	if typeof(maint_val) != TYPE_DICTIONARY:
		return false
	var md := maint_val as Dictionary
	if not bool(md.get("active", true)):
		return false
	is_online = true
	maintenance_active = true
	maintenance_title = str(md.get("title", data.get("error", "JOGO EM MANUTENÇÃO")))
	maintenance_message = str(md.get("message", "Servidores em manutenção programada. Voltamos em breve!"))
	maintenance_eta = str(md.get("estimatedReturn", "Em breve"))
	if GameState != null and GameState.has_method("set_maintenance"):
		GameState.call("set_maintenance", true, maintenance_message, maintenance_eta)
	return true


func check_status() -> void:
	var req := _spawn_request()
	var url := base_url + "/api/status"
	req.request_completed.connect(func(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		_release_request(req)
		if result == HTTPRequest.RESULT_SUCCESS and _apply_maintenance_response(response_code, _parse_json_body(body)):
			status_updated.emit(true, true, maintenance_message, maintenance_eta)
			return
		if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
			is_online = false
			maintenance_active = false
			maintenance_message = ""
			maintenance_eta = ""
			status_updated.emit(false, false, "", "")
			return

		var parsed: Variant = _parse_json_body(body)
		if typeof(parsed) != TYPE_DICTIONARY:
			is_online = false
			status_updated.emit(false, false, "", "")
			return

		var data := parsed as Dictionary
		is_online = true
		server_version = str(data.get("version", ""))
		var maint_val: Variant = data.get("maintenance", {})
		var maint: Dictionary = maint_val if typeof(maint_val) == TYPE_DICTIONARY else {}
		maintenance_active = bool(maint.get("active", false))
		maintenance_title = str(maint.get("title", "JOGO EM MANUTENÇÃO"))
		maintenance_message = str(maint.get("message", ""))
		maintenance_eta = str(maint.get("estimatedReturn", ""))
		if GameState != null and GameState.has_method("set_maintenance"):
			GameState.call("set_maintenance", maintenance_active, maintenance_message, maintenance_eta)
		status_updated.emit(true, maintenance_active, maintenance_message, maintenance_eta)
	)
	var err := req.request(url, ["Accept: application/json"], HTTPClient.METHOD_GET)
	if err != OK:
		_release_request(req)
		is_online = false
		status_updated.emit(false, false, "", "")


func submit_ranked_match(payload: Dictionary) -> void:
	sync_ranked_match(payload)


func sync_ranked_match(payload: Dictionary) -> void:
	var req := _spawn_request()
	var url := base_url + "/api/ranked/match-result"
	var json_str := JSON.stringify(payload)
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])

	req.request_completed.connect(func(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		_release_request(req)
		var parsed: Variant = _parse_json_body(body)
		if result == HTTPRequest.RESULT_SUCCESS and _apply_maintenance_response(response_code, parsed):
			last_sync_response = {"ok": false, "maintenance": true, "error": maintenance_title, "http_status": 503}
			status_updated.emit(true, true, maintenance_message, maintenance_eta)
			match_synced.emit(false, last_sync_response)
			return
		if result != HTTPRequest.RESULT_SUCCESS:
			is_online = false
			last_sync_response = {"ok": false, "offline": true, "error": "Sem conexão com o servidor"}
			match_synced.emit(false, last_sync_response)
			return

		var resp: Dictionary = parsed if typeof(parsed) == TYPE_DICTIONARY else {"ok": false, "error": "Resposta inválida do servidor"}
		resp["http_status"] = response_code
		var ok := response_code >= 200 and response_code < 300 and bool(resp.get("ok", true))
		if ok:
			is_online = true
		last_sync_response = resp
		match_synced.emit(ok, resp)
	)
	var err := req.request(url, headers, HTTPClient.METHOD_POST, json_str)
	if err != OK:
		_release_request(req)
		last_sync_response = {"ok": false, "error": "Falha ao iniciar requisição HTTP", "code": err}
		match_synced.emit(false, last_sync_response)


func fetch_leaderboard(limit: int = 20) -> void:
	var req := _spawn_request()
	var safe_limit := clampi(limit, 1, 100)
	var url := "%s/api/ranked/leaderboard?limit=%d" % [base_url, safe_limit]

	req.request_completed.connect(func(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		_release_request(req)
		if result == HTTPRequest.RESULT_SUCCESS and _apply_maintenance_response(response_code, _parse_json_body(body)):
			leaderboard_loaded.emit(false, [])
			status_updated.emit(true, true, maintenance_message, maintenance_eta)
			return
		if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
			is_online = false
			leaderboard_loaded.emit(false, [])
			return

		var parsed: Variant = _parse_json_body(body)
		if typeof(parsed) != TYPE_DICTIONARY:
			leaderboard_loaded.emit(false, [])
			return

		var data := parsed as Dictionary
		is_online = true
		var entries: Array = []
		var raw_list: Variant = data.get("leaderboard", data.get("entries", []))
		if typeof(raw_list) == TYPE_ARRAY:
			entries = (raw_list as Array).duplicate(true)
		last_leaderboard = entries
		leaderboard_loaded.emit(true, entries)
	)
	var err := req.request(url, ["Accept: application/json"], HTTPClient.METHOD_GET)
	if err != OK:
		_release_request(req)
		leaderboard_loaded.emit(false, [])


func fetch_rooms_http() -> void:
	var req := _spawn_request()
	var url := "%s/api/rooms" % base_url
	req.request_completed.connect(func(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		_release_request(req)
		if result == HTTPRequest.RESULT_SUCCESS and _apply_maintenance_response(response_code, _parse_json_body(body)):
			status_updated.emit(true, true, maintenance_message, maintenance_eta)
			room_error_received.emit("Servidor em manutenção: %s" % maintenance_message)
			return
		if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
			return
		var parsed: Variant = _parse_json_body(body)
		if typeof(parsed) != TYPE_DICTIONARY:
			return
		var data := parsed as Dictionary
		is_online = true
		var rlist: Variant = data.get("rooms", [])
		if typeof(rlist) == TYPE_ARRAY:
			cached_rooms = (rlist as Array).duplicate(true)
			rooms_list_updated.emit(cached_rooms)
	)
	var err := req.request(url, ["Accept: application/json"], HTTPClient.METHOD_GET)
	if err != OK:
		_release_request(req)


# ── API de Amigos & Ranqueada Duo (v11) ──

func get_local_friend_code() -> String:
	if GameState != null and GameState.account_id != "":
		local_friend_code = GameState.account_id
		return local_friend_code
	if local_friend_code != "":
		return local_friend_code
	_ensure_player_id()
	# Fallback determinístico offline NR-XXXX
	var h := absi(local_player_id.hash())
	const CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var out := "NR-"
	for _i in range(4):
		out += CHARS[h % CHARS.length()]
		h = int(h / CHARS.length()) + 7
	local_friend_code = out
	return local_friend_code


func request_friends_sync() -> void:
	_ensure_player_id()
	if ws_connected:
		_send_ws({"type": "friends_sync"})
		return
	var req := _spawn_request()
	var url := "%s/api/friends?playerId=%s&name=%s&char_id=%s" % [
		base_url,
		local_player_id.uri_encode(),
		get_local_nickname().uri_encode(),
		get_local_char_id().uri_encode()
	]
	req.request_completed.connect(func(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		_release_request(req)
		if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
			friends_state_updated.emit({
				"friendCode": get_local_friend_code(),
				"friends": friends_list,
				"incomingRequests": incoming_friend_requests,
				"outgoingRequests": outgoing_friend_requests,
				"party": current_duo_party,
				"offline": true,
			})
			return
		var parsed: Variant = _parse_json_body(body)
		if typeof(parsed) == TYPE_DICTIONARY:
			var d := parsed as Dictionary
			var prof: Variant = d.get("profile", {})
			if typeof(prof) == TYPE_DICTIONARY:
				var pfc := str((prof as Dictionary).get("friendCode", ""))
				if pfc != "":
					local_friend_code = pfc
			if typeof(d.get("friends")) == TYPE_ARRAY:
				friends_list = (d["friends"] as Array).duplicate(true)
			if typeof(d.get("incomingRequests")) == TYPE_ARRAY:
				incoming_friend_requests = (d["incomingRequests"] as Array).duplicate(true)
			if typeof(d.get("outgoingRequests")) == TYPE_ARRAY:
				outgoing_friend_requests = (d["outgoingRequests"] as Array).duplicate(true)
			friends_state_updated.emit({
				"friendCode": get_local_friend_code(),
				"friends": friends_list,
				"incomingRequests": incoming_friend_requests,
				"outgoingRequests": outgoing_friend_requests,
				"party": current_duo_party,
			})
	)
	if req.request(url, ["Accept: application/json"], HTTPClient.METHOD_GET) != OK:
		_release_request(req)


func send_friend_request(target: String) -> void:
	var clean := target.strip_edges()
	if clean == "":
		friend_action_result.emit("request", false, "Digite o Código NR ou Nick do amigo.")
		return
	if ws_connected:
		_send_ws({"type": "friend_request", "target": clean})
	else:
		# Fallback local / HTTP
		var req := _spawn_request()
		var payload := JSON.stringify({
			"playerId": local_player_id,
			"name": get_local_nickname(),
			"char_id": get_local_char_id(),
			"target": clean,
		})
		req.request_completed.connect(func(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
			_release_request(req)
			var parsed: Variant = _parse_json_body(body)
			if result != HTTPRequest.RESULT_SUCCESS:
				friend_action_result.emit("request", false, "Sem conexão com o servidor para adicionar amigo.")
				return
			var d: Dictionary = parsed if typeof(parsed) == TYPE_DICTIONARY else {}
			var ok_r := response_code >= 200 and response_code < 300 and bool(d.get("ok", false))
			friend_action_result.emit("request", ok_r, str(d.get("error", "Pedido enviado!" if ok_r else "Erro ao enviar pedido.")))
			if ok_r:
				request_friends_sync()
		)
		if req.request(base_url + "/api/friends/request", PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, payload) != OK:
			_release_request(req)


func respond_friend_request(request_id: String, accept: bool) -> void:
	if ws_connected:
		_send_ws({"type": "friend_respond", "requestId": request_id, "accept": accept})
	else:
		var req := _spawn_request()
		var payload := JSON.stringify({"playerId": local_player_id, "requestId": request_id, "accept": accept})
		req.request_completed.connect(func(_r: int, _c: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
			_release_request(req)
			request_friends_sync()
		)
		if req.request(base_url + "/api/friends/respond", PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, payload) != OK:
			_release_request(req)


func remove_friend(friend_id: String) -> void:
	if ws_connected:
		_send_ws({"type": "friend_remove", "friendId": friend_id})
	else:
		var req := _spawn_request()
		var payload := JSON.stringify({"playerId": local_player_id, "friendId": friend_id})
		req.request_completed.connect(func(_r: int, _c: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
			_release_request(req)
			request_friends_sync()
		)
		if req.request(base_url + "/api/friends/remove", PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, payload) != OK:
			_release_request(req)


func create_duo_party() -> void:
	if not ws_connected:
		connect_ws()
	_send_ws({"type": "duo_create"})


func join_duo_party(code: String) -> void:
	var clean := code.strip_edges().to_upper()
	if clean == "":
		duo_error_received.emit("Digite o código do grupo Duo.")
		return
	if not ws_connected:
		connect_ws()
	_send_ws({"type": "duo_join", "code": clean})


func invite_friend_to_duo(friend_id: String) -> void:
	if not ws_connected:
		connect_ws()
	_send_ws({"type": "duo_invite", "targetId": friend_id})


func respond_duo_invite(party_id: String, accept: bool) -> void:
	pending_duo_invite = {}
	_send_ws({"type": "duo_invite_respond", "partyId": party_id, "accept": accept})


func leave_duo_party() -> void:
	if ws_connected:
		_send_ws({"type": "duo_leave"})
	current_duo_party = {}
	if GameState != null:
		GameState.duo_party = {}
	duo_party_updated.emit({})


func start_duo_ranked_match() -> void:
	if ws_connected:
		_send_ws({"type": "duo_start_ranked"})


# ── Autenticação de Conta com ID Permanente (v12) ──

func register_account(username: String, password: String, keep_auto_login: bool = true) -> void:
	var clean_user := username.strip_edges()
	if clean_user.length() < 3:
		auth_completed.emit(false, {}, "Usuário deve ter pelo menos 3 caracteres.")
		return
	if password.length() < 4:
		auth_completed.emit(false, {}, "Senha deve ter pelo menos 4 caracteres.")
		return
	_ensure_player_id()
	var req := _spawn_request()
	var payload := {
		"username": clean_user,
		"password": password,
		"nickname": clean_user,
		"player_id": local_player_id,
	}
	var headers := PackedStringArray(["Content-Type: application/json"])
	req.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		_release_request(req)
		var parsed: Variant = _parse_json_body(body)
		if result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300 and typeof(parsed) == TYPE_DICTIONARY:
			var d := parsed as Dictionary
			var acc: Dictionary = d.get("account", d.get("user", d)) if typeof(d.get("account", d.get("user", d))) == TYPE_DICTIONARY else d
			var acc_id := str(acc.get("account_id", acc.get("accountId", acc.get("friendCode", acc.get("nr_id", d.get("account_id", "")))))).strip_edges().to_upper()
			var token := str(d.get("token", acc.get("token", "")))
			var uname := str(acc.get("username", acc.get("nickname", clean_user)))
			if acc_id == "":
				acc_id = GameState.generate_account_id() if GameState != null else get_local_friend_code()
			if GameState != null:
				GameState.set_logged_in_account(uname, acc_id, token, false, keep_auto_login)
			local_friend_code = acc_id
			if ws_connected:
				send_hello()
			auth_completed.emit(true, {"username": uname, "account_id": acc_id, "token": token, "offline_fallback": false}, "")
			return
		# Erros explícitos do servidor (ex: usuário já existe / inválido)
		if result == HTTPRequest.RESULT_SUCCESS and code >= 400 and code < 500 and code != 404:
			var err_msg := "Não foi possível criar a conta (HTTP %d)." % code
			if typeof(parsed) == TYPE_DICTIONARY:
				err_msg = str((parsed as Dictionary).get("error", (parsed as Dictionary).get("message", err_msg)))
			auth_completed.emit(false, {}, err_msg)
			return
		# Fallback gracioso offline: cria conta local salva + ID NR-XXXX permanente
		var local_id := GameState.account_id if (GameState != null and GameState.account_id != "") else (GameState.generate_account_id() if GameState != null else "NR-1001")
		if GameState != null:
			GameState.set_logged_in_account(clean_user, local_id, "", false, keep_auto_login)
		local_friend_code = local_id
		auth_completed.emit(true, {"username": clean_user, "account_id": local_id, "token": "", "offline_fallback": true}, "")
	)
	var err := req.request(base_url.rstrip("/") + "/api/auth/register", headers, HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		_release_request(req)
		var local_id := GameState.generate_account_id() if GameState != null else "NR-1001"
		if GameState != null:
			GameState.set_logged_in_account(clean_user, local_id, "", false, keep_auto_login)
		auth_completed.emit(true, {"username": clean_user, "account_id": local_id, "offline_fallback": true}, "")


func login_account(username: String, password: String, keep_auto_login: bool = true) -> void:
	var clean_user := username.strip_edges()
	if clean_user.length() < 3:
		auth_completed.emit(false, {}, "Digite seu nome de usuário.")
		return
	if password.length() < 4:
		auth_completed.emit(false, {}, "Digite sua senha (mínimo 4 caracteres).")
		return
	_ensure_player_id()
	var req := _spawn_request()
	var payload := {
		"username": clean_user,
		"password": password,
		"player_id": local_player_id,
	}
	var headers := PackedStringArray(["Content-Type: application/json"])
	req.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		_release_request(req)
		var parsed: Variant = _parse_json_body(body)
		if result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300 and typeof(parsed) == TYPE_DICTIONARY:
			var d := parsed as Dictionary
			var acc: Dictionary = d.get("account", d.get("user", d)) if typeof(d.get("account", d.get("user", d))) == TYPE_DICTIONARY else d
			var acc_id := str(acc.get("account_id", acc.get("accountId", acc.get("friendCode", acc.get("nr_id", d.get("account_id", "")))))).strip_edges().to_upper()
			var token := str(d.get("token", acc.get("token", "")))
			var uname := str(acc.get("username", acc.get("nickname", clean_user)))
			if acc_id == "":
				acc_id = GameState.account_id if (GameState != null and GameState.account_id != "") else (GameState.generate_account_id() if GameState != null else "NR-1001")
			if GameState != null:
				GameState.set_logged_in_account(uname, acc_id, token, false, keep_auto_login)
			local_friend_code = acc_id
			if ws_connected:
				send_hello()
			auth_completed.emit(true, {"username": uname, "account_id": acc_id, "token": token, "offline_fallback": false}, "")
			return
		if result == HTTPRequest.RESULT_SUCCESS and (code == 400 or code == 401 or code == 403):
			var err_msg := "Usuário ou senha inválidos."
			if typeof(parsed) == TYPE_DICTIONARY:
				err_msg = str((parsed as Dictionary).get("error", (parsed as Dictionary).get("message", err_msg)))
			auth_completed.emit(false, {}, err_msg)
			return
		# Fallback offline se o servidor não estiver acessível
		var fallback_id := GameState.account_id if (GameState != null and GameState.account_id != "") else (GameState.generate_account_id() if GameState != null else "NR-1001")
		if GameState != null:
			GameState.set_logged_in_account(clean_user, fallback_id, "", false, keep_auto_login)
		local_friend_code = fallback_id
		auth_completed.emit(true, {"username": clean_user, "account_id": fallback_id, "token": "", "offline_fallback": true}, "")
	)
	var err := req.request(base_url.rstrip("/") + "/api/auth/login", headers, HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		_release_request(req)
		var fallback_id := GameState.account_id if (GameState != null and GameState.account_id != "") else (GameState.generate_account_id() if GameState != null else "NR-1001")
		if GameState != null:
			GameState.set_logged_in_account(clean_user, fallback_id, "", false, keep_auto_login)
		auth_completed.emit(true, {"username": clean_user, "account_id": fallback_id, "offline_fallback": true}, "")


func _sync_duo_partner_to_gamestate(party: Dictionary) -> void:
	if GameState == null:
		return
	var members: Variant = party.get("members", [])
	if typeof(members) != TYPE_ARRAY:
		GameState.clear_duo_partner()
		return
	var my_nick := get_local_nickname()
	for m in (members as Array):
		if typeof(m) != TYPE_DICTIONARY:
			continue
		var md := m as Dictionary
		var mid := str(md.get("id", md.get("player_id", "")))
		var mnick := str(md.get("nickname", md.get("name", "")))
		if (mid != "" and mid == local_player_id) or (mid == "" and mnick == my_nick):
			continue
		GameState.set_duo_partner({
			"id": mid,
			"nickname": mnick if mnick != "" else "Amigo",
			"char_id": str(md.get("char_id", "char_kira_neon")),
			"jetpack_skin": str(md.get("jetpack_skin", "jp_neon_pulse")),
			"rank_name": str(md.get("rank_name", md.get("tier_name", "Bronze"))),
			"rank_points": int(md.get("rp", md.get("rank_points", 120))),
			"ready": bool(md.get("ready", true)),
			"friend_code": str(md.get("friendCode", md.get("account_id", ""))),
		})
		return
	GameState.clear_duo_partner()


# ───────────────────────── Pareamento Ranqueado (v12) ─────────────────────────

func join_ranked_matchmaking(mode: String = "solo_ranked", team_id: String = "") -> bool:
	if not ws_connected:
		return false
	_send_ws({
		"type": "matchmaking_join",
		"mode": mode,
		"nickname": get_local_nickname(),
		"char_id": get_local_char_id(),
		"jetpack_skin": get_local_jetpack_skin(),
		"weapon_skin": get_local_weapon_skin(),
		"team_id": team_id,
	})
	return true


func cancel_ranked_matchmaking() -> void:
	if ws_connected:
		_send_ws({"type": "matchmaking_cancel"})
