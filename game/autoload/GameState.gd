extends Node
## Глобальное состояние игрока, настройки, команды и счётчик шоколадок.

signal chocolate_debt_changed(new_value: int)

var player_name: String = "Юрио"
var selected_team_id: String = "barbatos_williams"
var difficulty: String = "racer" # rookie | racer | tutututu
var assists: Dictionary = {
	"racing_line": true,
	"tc": true,
	"abs": true,
	"casual_mode": false,
	"dynamic_camera": true,
}
var chocolate_debt: int = 0
var chocolate_log: Array = []
var free_replays_used: Dictionary = {}
var story_flags: Dictionary = {}
var car_upgrades: Dictionary = {
	"speed": 0,
	"downforce": 0,
	"tire_wear": 0,
	"ers_capacity": 0,
}

# Настройки ВН, экрана и состояние карьеры
var text_speed: int = 2 # 0=медленно, 1=средне, 2=быстро, 3=мгновенно
var auto_speed: float = 2.5
var fullscreen: bool = false
var multiplayer_server_url: String = ""
var multiplayer_nickname: String = ""
var in_career_mode: bool = false
var development_points: int = 0
var current_vn_id: String = ""
var current_vn_index: int = 0

var pending_race_config: RaceConfig = null
var last_race_result: RaceResult = null

var _teams: Array = []
var _teams_by_id: Dictionary = {}
var _tutorials: Array = []
var _memes: Dictionary = {}


func _ready() -> void:
	if get_tree() != null and get_tree().root != null:
		get_tree().root.theme = TRCTheme.build_theme()
	_register_input_actions()
	_load_static_data()


func _register_input_actions() -> void:
	var action_map: Dictionary = {
		"accelerate": [KEY_W, KEY_UP],
		"brake": [KEY_S, KEY_DOWN],
		"steer_left": [KEY_A, KEY_LEFT],
		"steer_right": [KEY_D, KEY_RIGHT],
		"ers_boost": [KEY_SPACE],
		"drs_toggle": [KEY_E],
		"pit_request": [KEY_P],
		"camera_switch": [KEY_C],
		"look_back": [KEY_Q, KEY_V],
		"pause_toggle": [KEY_ESCAPE],
		"reset_car": [KEY_R],
	}
	for action_name: String in action_map.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		var keys: Array = action_map[action_name]
		for key_code: Key in keys:
			var ev := InputEventKey.new()
			ev.physical_keycode = key_code
			if not InputMap.action_has_event(action_name, ev):
				InputMap.action_add_event(action_name, ev)

	# Поддержка геймпада (оси с deadzone + кнопки)
	var joy_axes: Array[Array] = [
		["accelerate", JOY_AXIS_TRIGGER_RIGHT, 1.0],
		["brake", JOY_AXIS_TRIGGER_LEFT, 1.0],
		["steer_left", JOY_AXIS_LEFT_X, -1.0],
		["steer_right", JOY_AXIS_LEFT_X, 1.0],
	]
	for item: Array in joy_axes:
		var act: String = item[0]
		var axis_ev := InputEventJoypadMotion.new()
		axis_ev.axis = item[1]
		axis_ev.axis_value = float(item[2])
		if not InputMap.action_has_event(act, axis_ev):
			InputMap.action_add_event(act, axis_ev)
	InputMap.action_set_deadzone("steer_left", 0.15)
	InputMap.action_set_deadzone("steer_right", 0.15)

	var joy_buttons: Dictionary = {
		"accelerate": [JOY_BUTTON_A],
		"brake": [JOY_BUTTON_X],
		"steer_left": [JOY_BUTTON_DPAD_LEFT],
		"steer_right": [JOY_BUTTON_DPAD_RIGHT],
		"ers_boost": [JOY_BUTTON_RIGHT_SHOULDER],
		"drs_toggle": [JOY_BUTTON_Y],
		"pit_request": [JOY_BUTTON_LEFT_SHOULDER],
		"camera_switch": [JOY_BUTTON_B],
		"look_back": [JOY_BUTTON_RIGHT_STICK],
		"pause_toggle": [JOY_BUTTON_START],
		"reset_car": [JOY_BUTTON_BACK],
	}
	for act_name: String in joy_buttons.keys():
		var btns: Array = joy_buttons[act_name]
		for btn_idx: JoyButton in btns:
			var bev := InputEventJoypadButton.new()
			bev.button_index = btn_idx
			if not InputMap.action_has_event(act_name, bev):
				InputMap.action_add_event(act_name, bev)

	# Геймпад-навигация в меню (без привязки LB/RB к ui_focus_next/prev)
	var menu_joy_buttons: Dictionary = {
		"ui_accept": [JOY_BUTTON_A],
		"ui_cancel": [JOY_BUTTON_B],
		"ui_up": [JOY_BUTTON_DPAD_UP],
		"ui_down": [JOY_BUTTON_DPAD_DOWN],
		"ui_left": [JOY_BUTTON_DPAD_LEFT],
		"ui_right": [JOY_BUTTON_DPAD_RIGHT],
		"menu_tab_prev": [JOY_BUTTON_LEFT_SHOULDER],
		"menu_tab_next": [JOY_BUTTON_RIGHT_SHOULDER],
	}
	for m_act: String in menu_joy_buttons.keys():
		if not InputMap.has_action(m_act):
			InputMap.add_action(m_act)
		var m_btns: Array = menu_joy_buttons[m_act]
		for m_btn: JoyButton in m_btns:
			var m_ev := InputEventJoypadButton.new()
			m_ev.button_index = m_btn
			if not InputMap.action_has_event(m_act, m_ev):
				InputMap.action_add_event(m_act, m_ev)


func _load_static_data() -> void:
	var teams_data: Variant = _read_json("res://data/teams.json")
	if teams_data is Dictionary and (teams_data as Dictionary).has("teams"):
		_teams = (teams_data as Dictionary)["teams"]
		_teams_by_id.clear()
		for item: Variant in _teams:
			if item is Dictionary:
				var team: Dictionary = item
				_teams_by_id[str(team.get("id", ""))] = team

	var tut_data: Variant = _read_json("res://data/tutorials.json")
	if tut_data is Dictionary and (tut_data as Dictionary).has("cards"):
		_tutorials = (tut_data as Dictionary)["cards"]

	var memes_data: Variant = _read_json("res://data/memes.json")
	if memes_data is Dictionary:
		_memes = memes_data


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		push_warning("JSON file missing: %s" % path)
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var text := f.get_as_text()
	var parsed: Variant = JSON.parse_string(text)
	return parsed


func get_all_teams() -> Array:
	return _teams


func get_team(team_id: String) -> Dictionary:
	if _teams_by_id.has(team_id):
		return _teams_by_id[team_id]
	if not _teams.is_empty():
		return _teams[0]
	return {
		"id": "fallback",
		"name": "Teyvat GP",
		"nation": "Тейват",
		"boss": "Нин Гуан",
		"lead_driver": "Напарник",
		"teammate": "Резервист",
		"engineer": "Инженер",
		"colors": {"primary": "#2563EB", "secondary": "#F8FAFC", "accent": "#FACC15"},
		"stats": {"speed": 7, "downforce": 7, "tire_care": 7, "ers": 7},
	}


func get_tutorials() -> Array:
	return _tutorials


func get_random_radio_meme() -> String:
	var templates: Array = _memes.get("radio_templates", [])
	if templates.is_empty():
		return "Держи темп, Юрио!"
	return str(templates[randi() % templates.size()])


func get_replay_key(track_id: String, session_type: String) -> String:
	return "r%d_%s_%s" % [SeasonManager.current_round, track_id, session_type]


func has_free_replay(track_id: String, session_type: String) -> bool:
	return not bool(free_replays_used.get(get_replay_key(track_id, session_type), false))


func consume_replay_attempt(track_id: String, session_type: String, reason: String = "") -> Dictionary:
	var key := get_replay_key(track_id, session_type)
	if not bool(free_replays_used.get(key, false)):
		free_replays_used[key] = true
		SaveManager.save_profile()
		return {"was_free": true, "debt": chocolate_debt}
	var new_debt := add_chocolate_debt(reason)
	return {"was_free": false, "debt": new_debt}


func add_chocolate_debt(reason: String = "") -> int:
	chocolate_debt += 1
	var entry := reason.strip_edges()
	if entry == "":
		entry = "Внеплановая апелляция #%d" % chocolate_debt
	chocolate_log.append(entry)
	story_flags["last_chocolate_reason"] = entry
	SaveManager.save_profile()
	chocolate_debt_changed.emit(chocolate_debt)
	return chocolate_debt


func apply_display_settings() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	DisplayServer.window_set_mode(mode)


func reset_career_progress(keep_chocolate_debt: bool = true) -> void:
	if not keep_chocolate_debt:
		chocolate_debt = 0
		chocolate_log.clear()
	free_replays_used.clear()
	story_flags.clear()
	car_upgrades = {
		"speed": 0,
		"downforce": 0,
		"tire_wear": 0,
		"ers_capacity": 0,
	}
	development_points = 0
	current_vn_id = ""
	current_vn_index = 0
	last_race_result = null
	SaveManager.save_profile()
