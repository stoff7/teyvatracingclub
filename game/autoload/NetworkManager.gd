extends Node
## Сетевой клиент мультиплеера (до 6 игроков): пробуждение Render-сервера, WebSocketPeer, комнаты и синхронизация гонки.

signal server_status_changed(text: String)
signal connected_to_server()
signal disconnected_from_server(reason: String)
signal lobby_updated()
signal race_started(config: RaceConfig)
signal remote_state_received(peer_id: int, data: Dictionary)
signal bots_snapshot_received(bots: Array)
signal race_event_received(sender_id: int, kind: String, payload: Dictionary)
signal player_left(peer_id: int, player_name: String)
signal host_changed(new_host_id: int)
signal connection_error(msg: String)
signal chat_message_received(entry: Dictionary)
signal bandasha_targets_changed()
signal mp_rules_changed()

const DEFAULT_SERVER_URL: String = "wss://teyvat-racing-club-relay.onrender.com"
const LOCAL_SERVER_URL: String = "ws://127.0.0.1:8765"
const PING_INTERVAL_SEC: float = 5.0
const WAKE_TIMEOUT_SEC: float = 65.0
const DEFAULT_MP_RULES: Dictionary = {
	"collisions_enabled": true,
	"invincible_car": false,
	"tire_wear_mult": 1.0,
	"drs_enabled": true,
	"ers_mode": "normal",
	"bots_enabled": true,
	"custom_laps": 0,
	"bot_count": -1,
	"mandatory_two_compounds": true,
}

var is_online: bool = false
var is_host: bool = false
var room_code: String = ""
var my_peer_id: int = 0
var host_peer_id: int = 0
var my_player_name: String = "Юрио"
var my_team_id: String = "barbatos_williams"
var my_compound: String = "medium"
var my_ready: bool = false
var server_url: String = DEFAULT_SERVER_URL
var my_ping_ms: int = 0
var players: Dictionary = {} # int peer_id -> Dictionary
var players_ordered: Array[Dictionary] = []
var lobby_settings: Dictionary = {
	"track_id": "mondstadt",
	"laps": 5,
	"weather_mode": "dry",
	"difficulty": "racer",
}
var in_race: bool = false
var chat_history: Array[Dictionary] = []
var bandasha_extra_nicks: Array[String] = []
var bandasha_target_peers: Dictionary = {} # int peer_id -> bool
var mp_rules: Dictionary = DEFAULT_MP_RULES.duplicate()

const MAX_CHAT_HISTORY: int = 80

var _ws: WebSocketPeer = null
var _was_open: bool = false
var _http_wake: HTTPRequest = null
var _waking_server: bool = false
var _wake_retries: int = 0
var _ping_timer: float = 0.0
var _pending_action: Dictionary = {}


func _ready() -> void:
	_http_wake = HTTPRequest.new()
	_http_wake.name = "ServerWakeHTTP"
	_http_wake.timeout = WAKE_TIMEOUT_SEC
	add_child(_http_wake)
	_http_wake.request_completed.connect(_on_wake_completed)
	if GameState.multiplayer_server_url.strip_edges() != "":
		server_url = normalize_base_url(GameState.multiplayer_server_url)


func _process(delta: float) -> void:
	if _ws == null:
		return
	_ws.poll()
	var state := _ws.get_ready_state()

	if state == WebSocketPeer.STATE_OPEN:
		if not _was_open:
			_was_open = true
			is_online = true
			_ping_timer = 0.2
			server_status_changed.emit("Подключено к серверу")
			connected_to_server.emit()
			_flush_pending_action()

		while _ws.get_available_packet_count() > 0:
			var pkt := _ws.get_packet()
			var text := pkt.get_string_from_utf8()
			var parsed: Variant = JSON.parse_string(text)
			if parsed is Dictionary:
				_handle_server_message(parsed as Dictionary)

		_ping_timer -= delta
		if _ping_timer <= 0.0:
			_ping_timer = PING_INTERVAL_SEC
			_send_json({
				"type": "ping",
				"t": Time.get_ticks_msec(),
				"ping_ms": my_ping_ms,
			})
	elif state == WebSocketPeer.STATE_CLOSED:
		var had_open := _was_open
		var close_reason := _ws.get_close_reason()
		_ws = null
		_was_open = false
		var was_online := is_online
		_reset_session_state(false)
		if had_open or was_online:
			var reason_txt := close_reason if close_reason != "" else "Соединение с сервером закрыто"
			server_status_changed.emit(reason_txt)
			disconnected_from_server.emit(reason_txt)
		elif not _pending_action.is_empty():
			_pending_action.clear()
			var err_msg := "Не удалось подключиться к WebSocket (%s)" % build_ws_url(server_url)
			server_status_changed.emit(err_msg)
			connection_error.emit(err_msg)


func wake_and_connect(target_url: String = "") -> void:
	if target_url.strip_edges() != "":
		server_url = normalize_base_url(target_url)
	elif GameState.multiplayer_server_url.strip_edges() != "":
		server_url = normalize_base_url(GameState.multiplayer_server_url)
	else:
		server_url = DEFAULT_SERVER_URL

	if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		is_online = true
		_flush_pending_action()
		return
	if _waking_server:
		return
	if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_CONNECTING:
		return

	# Для локального сервера пропускаем HTTP-пробуждение, если он уже отвечает на WS, или пробуждаем /health мгновенно
	_waking_server = true
	_wake_retries = 0
	server_status_changed.emit("Пробуждаем сервер...")
	var health_url := build_health_url(server_url)
	var err := _http_wake.request(health_url)
	if err != OK:
		_waking_server = false
		_open_websocket()


func _on_wake_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if not _waking_server:
		return
	if (result != HTTPRequest.RESULT_SUCCESS or response_code >= 500) and _wake_retries < 1:
		_wake_retries += 1
		server_status_changed.emit("Сервер просыпается, повторный запрос...")
		var err := _http_wake.request(build_health_url(server_url))
		if err == OK:
			return
	_waking_server = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 400:
		# Пробуем WS напрямую — иногда /health заблокирован, но /ws открыт
		server_status_changed.emit("Подключение по WebSocket...")
		_open_websocket()
		return
	server_status_changed.emit("Сервер онлайн, подключаемся...")
	_open_websocket()


func _open_websocket() -> void:
	if _ws != null:
		_ws.close()
	_ws = WebSocketPeer.new()
	_was_open = false
	var ws_url := build_ws_url(server_url)
	var err := _ws.connect_to_url(ws_url)
	if err != OK:
		_ws = null
		_pending_action.clear()
		var msg := "Ошибка запуска WebSocket: код %d" % err
		server_status_changed.emit(msg)
		connection_error.emit(msg)


func disconnect_from_server(keep_url: bool = true) -> void:
	_waking_server = false
	if _http_wake != null:
		_http_wake.cancel_request()
	_pending_action.clear()
	if _ws != null:
		if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_send_json({"type": "leave_room"})
			_ws.close(1000, "Client left")
		_ws = null
	_was_open = false
	var saved_url := server_url
	_reset_session_state(false)
	if keep_url:
		server_url = saved_url
	server_status_changed.emit("Отключено")


func create_room(player_name: String, team_id: String, compound: String = "medium", target_url: String = "") -> void:
	my_player_name = _clean_name(player_name)
	my_team_id = team_id
	my_compound = compound
	var payload := {
		"type": "create_room",
		"player_name": my_player_name,
		"team_id": team_id,
		"compound": compound,
	}
	if target_url.strip_edges() != "" and normalize_base_url(target_url) != server_url:
		disconnect_from_server(true)
	if is_online and _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_send_json(payload)
	else:
		_pending_action = payload
		wake_and_connect(target_url)


func join_room(code: String, player_name: String, team_id: String, compound: String = "medium", target_url: String = "") -> void:
	var norm_code := code.strip_edges().to_upper()
	if norm_code == "":
		connection_error.emit("Введите 4-значный код комнаты.")
		return
	my_player_name = _clean_name(player_name)
	my_team_id = team_id
	my_compound = compound
	var payload := {
		"type": "join_room",
		"code": norm_code,
		"player_name": my_player_name,
		"team_id": team_id,
		"compound": compound,
	}
	if target_url.strip_edges() != "" and normalize_base_url(target_url) != server_url:
		disconnect_from_server(true)
	if is_online and _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_send_json(payload)
	else:
		_pending_action = payload
		wake_and_connect(target_url)


func leave_room() -> void:
	if is_online and _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_send_json({"type": "leave_room"})
	_reset_session_state(true)
	lobby_updated.emit()


func set_lobby_settings(track_id: String, laps: int, weather_mode: String, difficulty: String) -> void:
	if not is_host or room_code == "":
		return
	_send_json({
		"type": "set_lobby_settings",
		"track_id": track_id,
		"laps": clampi(laps, 3, 12),
		"weather_mode": weather_mode,
		"difficulty": difficulty,
	})


func set_player_ready(ready: bool, team_id: String = "", compound: String = "", player_name: String = "") -> void:
	my_ready = ready
	if team_id != "":
		my_team_id = team_id
	if compound != "":
		my_compound = compound
	if player_name.strip_edges() != "":
		my_player_name = _clean_name(player_name)
	if room_code == "":
		return
	_send_json({
		"type": "set_player_ready",
		"ready": my_ready,
		"team_id": my_team_id,
		"compound": my_compound,
		"player_name": my_player_name,
	})


func request_start_race() -> void:
	if not is_host or room_code == "":
		return
	var bc := int(mp_rules.get("bot_count", -1))
	var include_bots := bool(mp_rules.get("bots_enabled", true)) and (bc != 0)
	var roster := build_multiplayer_roster(players_ordered, GameState.get_all_teams(), include_bots, bc)
	var claps := int(mp_rules.get("custom_laps", 0))
	var laps := clampi(claps, 1, 50) if claps >= 1 else int(lobby_settings.get("laps", 5))
	var wmode := str(lobby_settings.get("weather_mode", "dry"))
	var weather_plan := build_weather_plan_for_mode(wmode, laps)
	weather_plan["mp_rules"] = mp_rules.duplicate(true)
	_send_json({
		"type": "start_race",
		"roster": roster,
		"weather_plan": weather_plan,
	})


func send_return_to_lobby() -> void:
	in_race = false
	if room_code != "" and is_host:
		_send_json({"type": "return_to_lobby"})


func send_race_loaded() -> void:
	send_race_event("race_loaded", {"peer_id": my_peer_id})


func send_player_state(snapshot: Dictionary) -> void:
	if not is_online or room_code == "":
		return
	_send_json({
		"type": "state",
		"data": snapshot,
	})


func send_bots_snapshot(bots: Array) -> void:
	if not is_online or not is_host or room_code == "":
		return
	_send_json(build_bots_snapshot_packet(bots))


func send_race_event(kind: String, payload: Dictionary = {}) -> void:
	if not is_online or room_code == "":
		return
	_send_json({
		"type": "race_event",
		"kind": kind,
		"payload": payload,
	})


func send_chat_message(text: String) -> bool:
	var clean := text.strip_edges()
	if clean == "":
		return false
	if clean.length() > 160:
		clean = clean.substr(0, 160)
	var sender_name := my_player_name.strip_edges()
	if sender_name == "":
		sender_name = GameState.player_name
	var entry := {
		"peer_id": my_peer_id,
		"sender": sender_name,
		"text": clean,
		"team_id": my_team_id,
		"is_local": true,
		"is_system": false,
	}
	_append_chat_entry(entry)
	if is_online and room_code != "":
		send_race_event("chat_msg", {
			"sender": sender_name,
			"text": clean,
			"team_id": my_team_id,
		})
	return true


func add_local_system_chat(text: String) -> void:
	_append_chat_entry({
		"peer_id": 0,
		"sender": "СИСТЕМА",
		"text": text,
		"team_id": "",
		"is_local": true,
		"is_system": true,
	})


func _append_chat_entry(entry: Dictionary) -> void:
	chat_history.append(entry)
	while chat_history.size() > MAX_CHAT_HISTORY:
		chat_history.pop_front()
	chat_message_received.emit(entry)


func add_bandasha_target(nick: String, peer_id: int = 0) -> void:
	var clean := nick.strip_edges()
	var changed := false
	if clean != "":
		var low := clean.to_lower()
		var exists := false
		for existing: String in bandasha_extra_nicks:
			if existing.to_lower() == low:
				exists = true
				break
		if not exists:
			bandasha_extra_nicks.append(clean)
			changed = true
	if peer_id > 0 and not bool(bandasha_target_peers.get(peer_id, false)):
		bandasha_target_peers[peer_id] = true
		changed = true
	if changed:
		_broadcast_bandasha_sync()
		bandasha_targets_changed.emit()


func remove_bandasha_target(nick: String, peer_id: int = 0) -> void:
	var clean := nick.strip_edges().to_lower()
	var changed := false
	if clean != "":
		for i: int in range(bandasha_extra_nicks.size() - 1, -1, -1):
			if bandasha_extra_nicks[i].to_lower() == clean:
				bandasha_extra_nicks.remove_at(i)
				changed = true
	if peer_id > 0 and bandasha_target_peers.has(peer_id):
		bandasha_target_peers.erase(peer_id)
		changed = true
	if changed:
		_broadcast_bandasha_sync()
		bandasha_targets_changed.emit()


func is_bandasha_active_for(nick: String, peer_id: int = 0) -> bool:
	if peer_id > 0 and bool(bandasha_target_peers.get(peer_id, false)):
		return true
	var clean := nick.strip_edges().to_lower()
	if clean != "":
		for existing: String in bandasha_extra_nicks:
			if existing.to_lower() == clean:
				return true
	return false


func _broadcast_bandasha_sync() -> void:
	if not is_online or room_code == "":
		return
	var peers_arr: Array[int] = []
	for k: Variant in bandasha_target_peers.keys():
		if bool(bandasha_target_peers[k]):
			peers_arr.append(int(k))
	send_race_event("bandasha_sync", {
		"nicks": bandasha_extra_nicks.duplicate(),
		"peers": peers_arr,
	})


func update_mp_rules(patch: Dictionary) -> void:
	if not is_host:
		return
	for k: String in DEFAULT_MP_RULES.keys():
		if patch.has(k):
			mp_rules[k] = patch[k]
	mp_rules["tire_wear_mult"] = clampf(float(mp_rules.get("tire_wear_mult", 1.0)), 0.0, 2.0)
	mp_rules["custom_laps"] = clampi(int(mp_rules.get("custom_laps", 0)), 0, 50)
	mp_rules["bot_count"] = clampi(int(mp_rules.get("bot_count", -1)), -1, 9)
	var em := str(mp_rules.get("ers_mode", "normal"))
	if em != "normal" and em != "infinite":
		mp_rules["ers_mode"] = "normal"
	_broadcast_mp_rules_sync()
	mp_rules_changed.emit()
	lobby_updated.emit()


func _broadcast_mp_rules_sync() -> void:
	if not is_online or room_code == "":
		return
	send_race_event("mp_rules_sync", mp_rules.duplicate(true))


func _apply_mp_rules_sync(payload: Dictionary) -> void:
	for k: String in DEFAULT_MP_RULES.keys():
		if payload.has(k):
			mp_rules[k] = payload[k]
	mp_rules["tire_wear_mult"] = clampf(float(mp_rules.get("tire_wear_mult", 1.0)), 0.0, 2.0)
	mp_rules["custom_laps"] = clampi(int(mp_rules.get("custom_laps", 0)), 0, 50)
	mp_rules["bot_count"] = clampi(int(mp_rules.get("bot_count", -1)), -1, 9)
	mp_rules_changed.emit()
	lobby_updated.emit()


func _apply_bandasha_sync(payload: Dictionary) -> void:
	var new_nicks: Array[String] = []
	var raw_nicks: Variant = payload.get("nicks", [])
	if raw_nicks is Array:
		for n_v: Variant in (raw_nicks as Array):
			var ns := str(n_v).strip_edges()
			if ns != "" and not new_nicks.has(ns):
				new_nicks.append(ns)
	bandasha_extra_nicks = new_nicks
	bandasha_target_peers.clear()
	var raw_peers: Variant = payload.get("peers", [])
	if raw_peers is Array:
		for p_v: Variant in (raw_peers as Array):
			var pid := int(p_v)
			if pid > 0:
				bandasha_target_peers[pid] = true
	bandasha_targets_changed.emit()


func _flush_pending_action() -> void:
	if _pending_action.is_empty():
		return
	var act := _pending_action.duplicate(true)
	_pending_action.clear()
	_send_json(act)


func _send_json(payload: Dictionary) -> void:
	if _ws == null or _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	_ws.send_text(JSON.stringify(payload))


func _handle_server_message(msg: Dictionary) -> void:
	var mtype := str(msg.get("type", ""))
	match mtype:
		"pong":
			var sent_t := int(msg.get("t", 0))
			if sent_t > 0:
				my_ping_ms = clampi(Time.get_ticks_msec() - sent_t, 1, 9999)
		"room_created", "room_joined":
			room_code = str(msg.get("code", "")).to_upper()
			my_peer_id = int(msg.get("peer_id", 0))
			is_host = bool(msg.get("is_host", false))
			in_race = false
			my_ready = false
			server_status_changed.emit("В комнате %s" % room_code)
		"lobby_state":
			_apply_lobby_state(msg)
		"race_starting":
			in_race = true
			var cfg := build_race_config_from_start_payload(msg, my_peer_id, mp_rules)
			mp_rules = cfg.mp_rules.duplicate(true)
			race_started.emit(cfg)
		"state":
			var pid := int(msg.get("peer_id", 0))
			var raw_data: Variant = msg.get("data", {})
			if pid > 0 and pid != my_peer_id and raw_data is Dictionary:
				remote_state_received.emit(pid, parse_player_state_packet(raw_data as Dictionary))
		"bots_state":
			if not is_host:
				var parsed_bots := parse_bots_snapshot_packet(msg)
				bots_snapshot_received.emit(parsed_bots)
		"race_event":
			var sender_id := int(msg.get("peer_id", 0))
			var kind := str(msg.get("kind", ""))
			var raw_p: Variant = msg.get("payload", {})
			var payload: Dictionary = raw_p as Dictionary if (raw_p is Dictionary) else {}
			if kind == "chat_msg":
				var c_text := str(payload.get("text", "")).strip_edges()
				if c_text != "":
					_append_chat_entry({
						"peer_id": sender_id,
						"sender": str(payload.get("sender", "Пилот")),
						"text": c_text.substr(0, 160),
						"team_id": str(payload.get("team_id", "")),
						"is_local": sender_id == my_peer_id,
						"is_system": false,
					})
			elif kind == "bandasha_sync":
				_apply_bandasha_sync(payload)
			elif kind == "mp_rules_sync":
				_apply_mp_rules_sync(payload)
			else:
				race_event_received.emit(sender_id, kind, payload)
		"player_left":
			var left_id := int(msg.get("peer_id", 0))
			var left_name := str(msg.get("name", "Пилот"))
			players.erase(left_id)
			_rebuild_ordered_players()
			player_left.emit(left_id, left_name)
		"host_changed":
			host_peer_id = int(msg.get("host_id", 0))
			is_host = (my_peer_id > 0 and my_peer_id == host_peer_id)
			host_changed.emit(host_peer_id)
		"error":
			var err_txt := str(msg.get("message", "Неизвестная ошибка сервера"))
			server_status_changed.emit(err_txt)
			connection_error.emit(err_txt)


func _apply_lobby_state(msg: Dictionary) -> void:
	room_code = str(msg.get("code", room_code)).to_upper()
	host_peer_id = int(msg.get("host_id", host_peer_id))
	is_host = (my_peer_id > 0 and my_peer_id == host_peer_id)
	in_race = bool(msg.get("in_race", false))
	var raw_set: Variant = msg.get("settings", {})
	if raw_set is Dictionary:
		lobby_settings = (raw_set as Dictionary).duplicate(true)

	var prev_count := players.size()
	players.clear()
	players_ordered.clear()
	var raw_players: Variant = msg.get("players", [])
	if raw_players is Array:
		for item: Variant in (raw_players as Array):
			if item is Dictionary:
				var pd := (item as Dictionary).duplicate(true)
				var pid := int(pd.get("peer_id", 0))
				if pid > 0:
					players[pid] = pd
					players_ordered.append(pd)
					if pid == my_peer_id:
						my_ready = bool(pd.get("ready", false))
						my_team_id = str(pd.get("team_id", my_team_id))
						my_compound = str(pd.get("compound", my_compound))
	if is_host and players.size() > prev_count and (not bandasha_extra_nicks.is_empty() or not bandasha_target_peers.is_empty()):
		_broadcast_bandasha_sync()
	if is_host and players.size() > prev_count:
		_broadcast_mp_rules_sync()
	lobby_updated.emit()


func _rebuild_ordered_players() -> void:
	players_ordered.clear()
	var keys := players.keys()
	keys.sort()
	for k: Variant in keys:
		var pd: Variant = players[k]
		if pd is Dictionary:
			players_ordered.append(pd as Dictionary)


func _reset_session_state(keep_connection: bool) -> void:
	if not keep_connection:
		is_online = false
	is_host = false
	room_code = ""
	my_peer_id = 0
	host_peer_id = 0
	my_ready = false
	in_race = false
	players.clear()
	players_ordered.clear()
	chat_history.clear()
	bandasha_extra_nicks.clear()
	bandasha_target_peers.clear()
	mp_rules = DEFAULT_MP_RULES.duplicate()


static func _clean_name(raw_name: String) -> String:
	var s := raw_name.strip_edges()
	if s == "":
		return "Пилот"
	if s.length() > 16:
		return s.substr(0, 16)
	return s


static func normalize_base_url(raw_url: String) -> String:
	var s := raw_url.strip_edges()
	if s == "":
		return DEFAULT_SERVER_URL
	while s.ends_with("/"):
		s = s.substr(0, s.length() - 1)
	if s.ends_with("/ws"):
		s = s.substr(0, s.length() - 3)
	elif s.ends_with("/health"):
		s = s.substr(0, s.length() - 7)
	if not (s.begins_with("ws://") or s.begins_with("wss://") or s.begins_with("http://") or s.begins_with("https://")):
		if s.begins_with("127.0.0.1") or s.begins_with("localhost"):
			s = "ws://" + s
		else:
			s = "wss://" + s
	if s.begins_with("http://"):
		s = "ws://" + s.substr(7)
	elif s.begins_with("https://"):
		s = "wss://" + s.substr(8)
	return s


static func build_ws_url(raw_url: String) -> String:
	var base := normalize_base_url(raw_url)
	return base + "/ws"


static func build_health_url(raw_url: String) -> String:
	var base := normalize_base_url(raw_url)
	if base.begins_with("wss://"):
		return "https://" + base.substr(6) + "/health"
	if base.begins_with("ws://"):
		return "http://" + base.substr(5) + "/health"
	return base + "/health"


static func build_player_state_packet(
	pos: Vector3,
	rot_y: float,
	speed: float,
	steer: float,
	braking: bool,
	drs: bool,
	progress: float,
	total_progress: float,
	lap: int,
	best_lap: float,
	compound: String,
	on_pit: bool,
	finished: bool,
	finish_time: float,
	penalties: int,
	visual_reversed: bool = false
) -> Dictionary:
	return {
		"px": snappedf(pos.x, 0.01),
		"py": snappedf(pos.y, 0.01),
		"pz": snappedf(pos.z, 0.01),
		"ry": snappedf(rot_y, 0.001),
		"spd": snappedf(speed, 0.05),
		"st": snappedf(steer, 0.01),
		"brk": 1 if braking else 0,
		"drs": 1 if drs else 0,
		"prg": snappedf(progress, 0.0001),
		"tpr": snappedf(total_progress, 0.0001),
		"lap": lap,
		"blp": snappedf(best_lap, 0.001),
		"cmp": compound,
		"pit": 1 if on_pit else 0,
		"fin": 1 if finished else 0,
		"ftm": snappedf(finish_time, 0.001),
		"pen": penalties,
		"rev": 1 if visual_reversed else 0,
	}


static func parse_player_state_packet(d: Dictionary) -> Dictionary:
	var pos := Vector3(
		float(d.get("px", 0.0)),
		float(d.get("py", 0.0)),
		float(d.get("pz", 0.0))
	)
	return {
		"pos": pos,
		"rot_y": float(d.get("ry", 0.0)),
		"speed": float(d.get("spd", 0.0)),
		"steer": float(d.get("st", 0.0)),
		"braking": int(d.get("brk", 0)) != 0 or bool(d.get("braking", false)),
		"drs": int(d.get("drs", 0)) != 0 or bool(d.get("drs", false)),
		"progress": float(d.get("prg", d.get("progress", 0.0))),
		"total_progress": float(d.get("tpr", d.get("total_progress", 0.0))),
		"lap": int(d.get("lap", 0)),
		"best_lap": float(d.get("blp", d.get("best_lap", 0.0))),
		"compound": str(d.get("cmp", d.get("compound", "medium"))),
		"on_pit": int(d.get("pit", 0)) != 0 or bool(d.get("on_pit", false)),
		"finished": int(d.get("fin", 0)) != 0 or bool(d.get("finished", false)),
		"finish_time": float(d.get("ftm", d.get("finish_time", 0.0))),
		"penalties": int(d.get("pen", d.get("penalties", 0))),
		"visual_reversed": int(d.get("rev", 0)) != 0 or bool(d.get("visual_reversed", false)),
	}


static func build_bots_snapshot_packet(bots: Array) -> Dictionary:
	var items: Array[Dictionary] = []
	for b_var: Variant in bots:
		if b_var is Dictionary:
			var bd := b_var as Dictionary
			items.append(bd.duplicate(true))
		elif b_var is Node3D:
			var bot := b_var as Node3D
			var comp := "medium"
			var ts_var: Variant = bot.get("tire_system")
			if ts_var is TireSystem:
				comp = (ts_var as TireSystem).compound
			var lane_off := float(bot.get("lane_offset"))
			var target_lane := float(bot.get("target_lane_offset"))
			var steer_est := clampf((target_lane - lane_off) * 0.2, -0.6, 0.6)
			var in_pit_lane := false
			if bot.has_method("is_on_pit_lane"):
				in_pit_lane = bool(bot.call("is_on_pit_lane"))
			var on_pit := bool(bot.get("in_pit_stop")) or bool(bot.get("waiting_in_pit_queue")) or bool(bot.get("yielding_pit_release")) or in_pit_lane
			var pkt := build_player_state_packet(
				bot.global_position,
				bot.rotation.y,
				float(bot.get("current_speed")),
				steer_est,
				bool(bot.get("is_braking_hard")),
				false,
				float(bot.get("progress")),
				float(bot.get("total_progress")),
				int(bot.get("current_lap")),
				float(bot.get("best_lap_sec")),
				comp,
				on_pit,
				bool(bot.get("finished")),
				float(bot.get("finish_time")),
				int(bot.get("penalties_sec"))
			)
			pkt["id"] = str(bot.get("driver_id"))
			items.append(pkt)
	return {"type": "bots_state", "bots": items}


static func parse_bots_snapshot_packet(d: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var raw_bots: Variant = d.get("bots", [])
	if not (raw_bots is Array):
		return out
	for item: Variant in (raw_bots as Array):
		if item is Dictionary:
			var bd := item as Dictionary
			var parsed := parse_player_state_packet(bd)
			parsed["driver_id"] = str(bd.get("id", bd.get("driver_id", "")))
			out.append(parsed)
	return out


static func _make_code(name_str: String) -> String:
	var clean := name_str.strip_edges().to_upper()
	if clean.length() >= 3:
		return clean.substr(0, 3)
	if clean == "":
		return "PLY"
	return clean


static func build_multiplayer_roster(players_list: Array, all_teams: Array, include_bots: bool = true, max_bots: int = -1) -> Array[Dictionary]:
	var roster: Array[Dictionary] = []
	var used_team_counts: Dictionary = {}
	var slot_idx := 0

	for p_var: Variant in players_list:
		if not (p_var is Dictionary):
			continue
		if slot_idx >= 10:
			break
		var pd := p_var as Dictionary
		var pname := str(pd.get("name", "Пилот"))
		var tid := str(pd.get("team_id", "barbatos_williams"))
		var pid := int(pd.get("peer_id", 0))
		var comp := str(pd.get("compound", "medium"))
		used_team_counts[tid] = int(used_team_counts.get(tid, 0)) + 1
		roster.append({
			"slot": slot_idx,
			"is_bot": false,
			"peer_id": pid,
			"driver_id": "mp_peer_%d" % pid,
			"name": pname,
			"code": _make_code(pname),
			"team_id": tid,
			"compound": comp,
		})
		slot_idx += 1

	# Подбираем команды для оставшихся ботов (сначала свободные конюшни по силе, затем вторые болиды)
	if not include_bots or max_bots == 0:
		return roster
	var target_total := 10 if max_bots < 0 else mini(10, roster.size() + max_bots)
	var sorted_teams: Array[Dictionary] = []
	for t_var: Variant in all_teams:
		if t_var is Dictionary:
			sorted_teams.append(t_var as Dictionary)
	sorted_teams.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: Dictionary = a.get("stats", {})
		var sb: Dictionary = b.get("stats", {})
		var pa := int(sa.get("speed", 7)) + int(sa.get("downforce", 7))
		var pb := int(sb.get("speed", 7)) + int(sb.get("downforce", 7))
		return pa > pb
	)

	var bot_compounds: Array[String] = ["soft", "medium", "hard"]
	var bot_counter := 0
	var pass_limit := 2
	for pass_idx: int in range(pass_limit):
		if roster.size() >= target_total or sorted_teams.is_empty():
			break
		for td: Dictionary in sorted_teams:
			if roster.size() >= target_total:
				break
			var tid := str(td.get("id", ""))
			var cnt := int(used_team_counts.get(tid, 0))
			if pass_idx == 0 and cnt > 0:
				continue
			if pass_idx == 1 and cnt >= 2:
				continue
			used_team_counts[tid] = cnt + 1
			var driver_name := str(td.get("lead_driver", "Пилот")) if cnt == 0 else str(td.get("teammate", str(td.get("lead_driver", "Резервист"))))
			bot_counter += 1
			roster.append({
				"slot": roster.size(),
				"is_bot": true,
				"peer_id": 0,
				"driver_id": "%s_mpbot_%d" % [tid, bot_counter],
				"name": driver_name,
				"code": _make_code(driver_name),
				"team_id": tid,
				"compound": bot_compounds[roster.size() % bot_compounds.size()],
			})

	# Фоллбэк на случай нехватки команд
	while roster.size() < target_total and not sorted_teams.is_empty():
		var td := sorted_teams[bot_counter % sorted_teams.size()]
		var tid := str(td.get("id", "barbatos_williams"))
		bot_counter += 1
		var driver_name := str(td.get("lead_driver", "Бот %d" % bot_counter))
		roster.append({
			"slot": roster.size(),
			"is_bot": true,
			"peer_id": 0,
			"driver_id": "%s_mpbot_%d" % [tid, bot_counter],
			"name": driver_name,
			"code": _make_code(driver_name),
			"team_id": tid,
			"compound": bot_compounds[roster.size() % bot_compounds.size()],
		})

	return roster


static func build_weather_plan_for_mode(weather_mode: String, laps: int) -> Dictionary:
	var r_start := maxi(2, int(round(float(laps) * 0.35)))
	var r_end := maxi(r_start + 1, int(round(float(laps) * 0.75)))
	r_end = mini(r_end, maxi(r_start, laps - 1))

	var resolved_mode := "dry"
	if weather_mode == "rain":
		resolved_mode = "planned_rain"
	elif weather_mode == "random":
		resolved_mode = "random_rain" if (randf() < 0.5) else "dry"

	return {
		"mode": resolved_mode,
		"start_state": "dry",
		"rain_start_lap": r_start if resolved_mode in ["planned_rain", "random_rain"] else -1,
		"rain_end_lap": r_end if resolved_mode in ["planned_rain", "random_rain"] else -1,
		"is_fake_shamachurl": false,
	}


static func build_race_config_from_start_payload(payload: Dictionary, local_peer_id: int, fallback_rules: Dictionary = {}) -> RaceConfig:
	var cfg := RaceConfig.new()
	var settings_v: Variant = payload.get("settings", {})
	var settings: Dictionary = settings_v as Dictionary if (settings_v is Dictionary) else {}
	var track_id := str(settings.get("track_id", "mondstadt"))
	if not FileAccess.file_exists("res://data/tracks/%s.json" % track_id):
		track_id = "mondstadt"

	cfg.session_type = "race"
	cfg.round_index = 0
	cfg.track_id = track_id
	cfg.laps = clampi(int(settings.get("laps", 5)), 3, 12)
	cfg.difficulty = str(settings.get("difficulty", "racer"))
	cfg.assists = GameState.assists.duplicate(true)
	cfg.upgrades = {"speed": 0, "downforce": 0, "tire_wear": 0, "ers_capacity": 0}
	cfg.multiplayer_mode = true

	var raw_roster: Variant = payload.get("roster", [])
	if raw_roster is Array:
		cfg.multiplayer_roster = (raw_roster as Array).duplicate(true)

	var found_slot := 0
	var found_team := GameState.selected_team_id
	var found_comp := "medium"
	for entry_v: Variant in cfg.multiplayer_roster:
		if entry_v is Dictionary:
			var ed := entry_v as Dictionary
			if not bool(ed.get("is_bot", true)) and int(ed.get("peer_id", -1)) == local_peer_id:
				found_slot = int(ed.get("slot", 0))
				found_team = str(ed.get("team_id", found_team))
				found_comp = str(ed.get("compound", "medium"))
				break

	cfg.player_grid_slot = clampi(found_slot, 0, 9)
	cfg.player_team_id = found_team
	cfg.player_strategy = {
		"start_compound": found_comp,
		"planned_pit_lap": maxi(2, cfg.laps / 2),
		"next_compound": "hard" if found_comp != "hard" else "medium",
	}

	var raw_wp: Variant = payload.get("weather_plan", {})
	if raw_wp is Dictionary and not (raw_wp as Dictionary).is_empty():
		cfg.weather_plan = (raw_wp as Dictionary).duplicate(true)
	else:
		cfg.weather_plan = build_weather_plan_for_mode(str(settings.get("weather_mode", "dry")), cfg.laps)
	var raw_rules: Dictionary = {}
	var s_rules: Variant = settings.get("mp_rules", null)
	if s_rules is Dictionary and not (s_rules as Dictionary).is_empty():
		raw_rules = s_rules as Dictionary
	else:
		var wp_rules: Variant = cfg.weather_plan.get("mp_rules", null)
		if wp_rules is Dictionary and not (wp_rules as Dictionary).is_empty():
			raw_rules = wp_rules as Dictionary
		elif not fallback_rules.is_empty():
			raw_rules = fallback_rules
	if not raw_rules.is_empty():
		for k: String in DEFAULT_MP_RULES.keys():
			if raw_rules.has(k):
				cfg.mp_rules[k] = raw_rules[k]
	var claps := int(cfg.mp_rules.get("custom_laps", 0))
	if claps >= 1:
		cfg.laps = clampi(claps, 1, 50)
	return cfg
