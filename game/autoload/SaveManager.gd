extends Node
## Многослотовое сохранение карьеры (слот 0 автосейв + слоты 1..3) и настроек.

const SAVE_PATH: String = "user://save_slot_0.json"
const SETTINGS_PATH: String = "user://settings.json"
const SCHEMA_VERSION: int = 1
const MAX_SLOTS: int = 4 # 0 = Автосохранение, 1..3 = Ручные слоты


func _ready() -> void:
	load_settings()
	var latest := get_latest_slot()
	if latest >= 0:
		load_from_slot(latest)


func get_slot_path(slot: int) -> String:
	return "user://save_slot_%d.json" % clampi(slot, 0, MAX_SLOTS - 1)


func has_save(path: String = SAVE_PATH) -> bool:
	return FileAccess.file_exists(path)


func has_any_save() -> bool:
	for s: int in range(MAX_SLOTS):
		if has_save(get_slot_path(s)):
			return true
	return false


func get_latest_slot() -> int:
	var best_slot := -1
	var best_time := ""
	for s: int in range(MAX_SLOTS):
		var p := get_slot_path(s)
		if not has_save(p):
			continue
		var data := _read_save_dict(p)
		var ts := str(data.get("saved_at", ""))
		if best_slot == -1 or ts >= best_time:
			best_slot = s
			best_time = ts
	return best_slot


func delete_save(path: String = SAVE_PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func save_to_slot(slot: int) -> bool:
	return save_profile(get_slot_path(slot))


func load_from_slot(slot: int) -> bool:
	return load_profile(get_slot_path(slot))


func save_profile(path: String = SAVE_PATH) -> bool:
	var payload: Dictionary = {
		"schema_version": SCHEMA_VERSION,
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"player_name": GameState.player_name,
		"selected_team_id": GameState.selected_team_id,
		"difficulty": GameState.difficulty,
		"assists": GameState.assists,
		"chocolate_debt": GameState.chocolate_debt,
		"chocolate_log": GameState.chocolate_log,
		"free_replays_used": GameState.free_replays_used.duplicate(true),
		"story_flags": GameState.story_flags,
		"car_upgrades": GameState.car_upgrades,
		"in_career_mode": GameState.in_career_mode,
		"development_points": GameState.development_points,
		"current_vn_id": GameState.current_vn_id,
		"current_vn_index": GameState.current_vn_index,
		"current_round": SeasonManager.current_round,
		"weekend_phase": SeasonManager.weekend_phase,
		"practice_done": SeasonManager.practice_done,
		"q1_done": SeasonManager.q1_done,
		"q2_done": SeasonManager.q2_done,
		"player_grid_pos": SeasonManager.player_grid_pos,
		"q1_results": SeasonManager.q1_results,
		"q2_results": SeasonManager.q2_results,
		"random_rain_track_id": SeasonManager.random_rain_track_id,
		"qualifying_grid": SeasonManager.qualifying_grid,
		"round_results": SeasonManager.round_results,
		"driver_points": SeasonManager.driver_points,
		"constructor_points": SeasonManager.constructor_points,
	}
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	return true


func load_profile(path: String = SAVE_PATH) -> bool:
	var data := _read_save_dict(path)
	if data.is_empty():
		return false
	GameState.player_name = str(data.get("player_name", "Юрио"))
	GameState.selected_team_id = str(data.get("selected_team_id", "barbatos_williams"))
	GameState.difficulty = str(data.get("difficulty", "racer"))
	if data.get("assists") is Dictionary:
		var loaded_assists := data["assists"] as Dictionary
		for ak: String in ["racing_line", "tc", "abs", "casual_mode"]:
			if loaded_assists.has(ak):
				GameState.assists[ak] = bool(loaded_assists[ak])
	GameState.chocolate_debt = int(data.get("chocolate_debt", 0))
	if data.get("chocolate_log") is Array:
		GameState.chocolate_log = (data["chocolate_log"] as Array).duplicate(true)
	else:
		GameState.chocolate_log = []
	if data.get("free_replays_used") is Dictionary:
		GameState.free_replays_used = (data["free_replays_used"] as Dictionary).duplicate(true)
	else:
		GameState.free_replays_used = {}
	if data.get("story_flags") is Dictionary:
		GameState.story_flags = (data["story_flags"] as Dictionary).duplicate(true)
	if data.get("car_upgrades") is Dictionary:
		GameState.car_upgrades = (data["car_upgrades"] as Dictionary).duplicate(true)
	GameState.in_career_mode = bool(data.get("in_career_mode", false))
	GameState.development_points = int(data.get("development_points", 0))
	GameState.current_vn_id = str(data.get("current_vn_id", ""))
	GameState.current_vn_index = int(data.get("current_vn_index", 0))

	SeasonManager.current_round = int(data.get("current_round", 0))
	SeasonManager.weekend_phase = str(data.get("weekend_phase", "race"))
	SeasonManager.practice_done = bool(data.get("practice_done", false))
	SeasonManager.q1_done = bool(data.get("q1_done", false))
	SeasonManager.q2_done = bool(data.get("q2_done", false))
	SeasonManager.player_grid_pos = int(data.get("player_grid_pos", 5))
	if data.get("q1_results") is Array:
		SeasonManager.q1_results = (data["q1_results"] as Array).duplicate(true)
	if data.get("q2_results") is Array:
		SeasonManager.q2_results = (data["q2_results"] as Array).duplicate(true)
	SeasonManager.random_rain_track_id = str(data.get("random_rain_track_id", "inazuma"))
	if data.get("qualifying_grid") is Array:
		SeasonManager.qualifying_grid = (data["qualifying_grid"] as Array).duplicate(true)
	if data.get("round_results") is Array:
		SeasonManager.round_results = (data["round_results"] as Array).duplicate(true)
	if data.get("driver_points") is Dictionary:
		SeasonManager.driver_points = (data["driver_points"] as Dictionary).duplicate(true)
	if data.get("constructor_points") is Dictionary:
		SeasonManager.constructor_points = (data["constructor_points"] as Dictionary).duplicate(true)
	return true


func get_save_summary(path: String = SAVE_PATH) -> Dictionary:
	var data := _read_save_dict(path)
	if data.is_empty():
		return {"exists": false}
	var team_id := str(data.get("selected_team_id", "barbatos_williams"))
	var team := GameState.get_team(team_id)
	var round_idx := int(data.get("current_round", 0))
	var round_info := SeasonManager.get_round_info(round_idx)
	return {
		"exists": true,
		"team_id": team_id,
		"team_name": str(team.get("name", team_id)),
		"round_number": round_idx + 1,
		"total_rounds": SeasonManager.calendar.size(),
		"track_title": str(round_info.get("title", "Гран-при Мондштадта")),
		"weekend_phase": str(data.get("weekend_phase", "race")),
		"current_vn_id": str(data.get("current_vn_id", "")),
		"in_career_mode": bool(data.get("in_career_mode", false)),
		"chocolate_debt": int(data.get("chocolate_debt", 0)),
		"saved_at": str(data.get("saved_at", "")),
	}


func get_all_slot_summaries() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for s: int in range(MAX_SLOTS):
		var summary := get_save_summary(get_slot_path(s))
		summary["slot"] = s
		summary["slot_label"] = "Автосохранение" if s == 0 else ("Слот %d" % s)
		list.append(summary)
	return list


func save_settings(path: String = SETTINGS_PATH) -> bool:
	var payload: Dictionary = {
		"master_volume": AudioManager.master_volume,
		"music_volume": AudioManager.music_volume,
		"sfx_volume": AudioManager.sfx_volume,
		"engine_volume": AudioManager.engine_volume,
		"ui_volume": AudioManager.ui_volume,
		"jingles_volume": AudioManager.jingles_volume,
		"text_speed": GameState.text_speed,
		"auto_speed": GameState.auto_speed,
		"fullscreen": GameState.fullscreen,
		"difficulty": GameState.difficulty,
		"assists": GameState.assists,
		"multiplayer_server_url": GameState.multiplayer_server_url,
		"multiplayer_nickname": GameState.multiplayer_nickname,
		"graphics": GraphicsSettings.to_dict(),
	}
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	return true


func load_settings(path: String = SETTINGS_PATH) -> bool:
	if not FileAccess.file_exists(path):
		GraphicsSettings.preset = GraphicsSettings.detect_default_preset()
		GraphicsSettings.apply_all()
		return false
	var data := _read_save_dict(path)
	if data.is_empty():
		GraphicsSettings.preset = GraphicsSettings.detect_default_preset()
		GraphicsSettings.apply_all()
		return false
	AudioManager.master_volume = float(data.get("master_volume", 0.85))
	AudioManager.music_volume = float(data.get("music_volume", 0.70))
	AudioManager.sfx_volume = float(data.get("sfx_volume", 0.85))
	AudioManager.engine_volume = float(data.get("engine_volume", 0.85))
	AudioManager.ui_volume = float(data.get("ui_volume", 0.85))
	AudioManager.jingles_volume = float(data.get("jingles_volume", 0.85))
	AudioManager.apply_volumes()
	GameState.text_speed = int(data.get("text_speed", 2))
	GameState.auto_speed = float(data.get("auto_speed", 2.5))
	GameState.fullscreen = bool(data.get("fullscreen", false))
	GameState.difficulty = str(data.get("difficulty", GameState.difficulty))
	if data.get("assists") is Dictionary:
		var loaded_assists := data["assists"] as Dictionary
		for ak: String in ["racing_line", "tc", "abs", "casual_mode"]:
			if loaded_assists.has(ak):
				GameState.assists[ak] = bool(loaded_assists[ak])
	GameState.multiplayer_server_url = str(data.get("multiplayer_server_url", ""))
	GameState.multiplayer_nickname = str(data.get("multiplayer_nickname", ""))
	if data.get("graphics") is Dictionary:
		GraphicsSettings.from_dict(data["graphics"] as Dictionary)
	else:
		GraphicsSettings.preset = GraphicsSettings.detect_default_preset()
	GameState.apply_display_settings()
	GraphicsSettings.apply_all()
	return true


func _read_save_dict(path: String) -> Dictionary:
	if not has_save(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}
