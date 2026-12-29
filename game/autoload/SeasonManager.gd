extends Node
## Управление календарём 9 Гран-при, погодным сидом, практикой, квалой Q1/Q2 и очками F1.

const F1_POINTS: Array[int] = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1]
const RANDOM_RAIN_ELIGIBLE: Array[String] = ["inazuma", "sumeru_forest", "nodkrai"]

var calendar: Array = [
	{"round": 0, "track_id": "mondstadt", "title": "Гран-при Мондштадта", "prototype": "Монца", "weather_mode": "dry"},
	{"round": 1, "track_id": "liyue", "title": "Гран-при Ли Юэ", "prototype": "Баку", "weather_mode": "dry"},
	{"round": 2, "track_id": "inazuma", "title": "Гран-при Инадзумы", "prototype": "Сузука", "weather_mode": "dry"},
	{"round": 3, "track_id": "sumeru_forest", "title": "Гран-при Сумеру: Лес", "prototype": "Red Bull Ring", "weather_mode": "dry"},
	{"round": 4, "track_id": "sumeru_desert", "title": "Гран-при Сумеру: Пустыня", "prototype": "Бахрейн", "weather_mode": "fake_shamachurl"},
	{"round": 5, "track_id": "fontaine", "title": "Гран-при Фонтейна", "prototype": "Монако", "weather_mode": "planned_rain"},
	{"round": 6, "track_id": "natlan", "title": "Гран-при Натлана", "prototype": "Интерлагос", "weather_mode": "dry"},
	{"round": 7, "track_id": "nodkrai", "title": "Гран-при Нод-Края", "prototype": "Сильверстоун", "weather_mode": "dry"},
	{"round": 8, "track_id": "snezhnaya", "title": "Гран-при Снежной", "prototype": "Спа-Франкоршам", "weather_mode": "dry"},
]

var current_round: int = 0
var weekend_phase: String = "vn_pre" # vn_pre | practice | q1 | q2 | strategy | race | vn_post
var practice_done: bool = false
var practice_best_points_awarded: int = 0
var q1_done: bool = false
var q2_done: bool = false
var player_grid_pos: int = 5
var q1_results: Array = []
var q2_results: Array = []

var random_rain_track_id: String = "inazuma"
var qualifying_grid: Array = []
var round_results: Array = []
var driver_points: Dictionary = {}
var constructor_points: Dictionary = {}
var _sim_ref_lap_cache: Dictionary = {}


func get_round_info(round_idx: int) -> Dictionary:
	if calendar.is_empty():
		return {"round": 0, "track_id": "mondstadt", "title": "Гран-при Мондштадта", "prototype": "Монца", "weather_mode": "dry"}
	var idx := clampi(round_idx, 0, calendar.size() - 1)
	var item: Variant = calendar[idx]
	if item is Dictionary:
		return item as Dictionary
	return calendar[0] as Dictionary


func start_new_season() -> void:
	current_round = 0
	weekend_phase = "vn_pre"
	practice_done = false
	practice_best_points_awarded = 0
	q1_done = false
	q2_done = false
	player_grid_pos = 5
	q1_results.clear()
	q2_results.clear()
	qualifying_grid.clear()
	round_results.clear()
	random_rain_track_id = RANDOM_RAIN_ELIGIBLE[randi() % RANDOM_RAIN_ELIGIBLE.size()]
	driver_points.clear()
	constructor_points.clear()
	for team: Variant in GameState.get_all_teams():
		if team is Dictionary:
			var tid: String = str((team as Dictionary).get("id", ""))
			constructor_points[tid] = 0
			driver_points[tid] = 0


func _get_analytical_ref_lap_sec(tid: String) -> float:
	var path := "res://data/tracks/%s.json" % tid
	if not FileAccess.file_exists(path):
		return 26.2
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 26.2
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		return 26.2
	var pts: Array = (parsed as Dictionary).get("points", [])
	if pts.size() < 3:
		return 26.2
	var total_len := 0.0
	for i: int in range(pts.size()):
		var a: Array = pts[i]
		var b: Array = pts[(i + 1) % pts.size()]
		var va := Vector3(float(a[0]), float(a[1]), float(a[2]))
		var vb := Vector3(float(b[0]), float(b[1]), float(b[2]))
		total_len += va.distance_to(vb)
	# Ориентировочная средняя скорость болида F1 с учётом ERS/DRS (~79 м/с)
	return maxf(18.0, total_len / 79.0)


func get_reference_lap_sec(track_id: String = "", difficulty: String = "racer") -> float:
	var tid := track_id if track_id != "" else str(get_round_info(current_round).get("track_id", "mondstadt"))
	var diff := difficulty if difficulty != "" else "racer"
	var cache_key := "%s|%s" % [tid, diff]
	if _sim_ref_lap_cache.has(cache_key):
		return float(_sim_ref_lap_cache[cache_key])
	if not is_inside_tree():
		return _get_analytical_ref_lap_sec(tid)

	var tb_script := load("res://scripts/track/TrackBuilder.gd") as GDScript
	var ai_script := load("res://scripts/ai/AIDriver.gd") as GDScript
	if tb_script == null or ai_script == null:
		return _get_analytical_ref_lap_sec(tid)

	var sim_root := Node3D.new()
	sim_root.name = "SimRefRoot"
	add_child(sim_root)

	var sim_tb: Node3D = tb_script.new()
	sim_tb.set("track_id", tid)
	sim_tb.set("curve_only_mode", true)
	sim_root.add_child(sim_tb)

	var sim_bot: Node3D = ai_script.new()
	sim_bot.set("simulation_only", true)
	sim_root.add_child(sim_bot)

	var neutral_team := {
		"id": "ref_mid",
		"stats": {"speed": 7, "downforce": 7, "ers": 7},
	}
	var sim_time := float(sim_bot.call("simulate_qualifying_hotlap", sim_tb, neutral_team, diff, false, 1.0, 0.025))
	remove_child(sim_root)
	sim_root.free()

	if sim_time > 10.0 and sim_time < 59.9:
		_sim_ref_lap_cache[cache_key] = sim_time
		return sim_time
	return _get_analytical_ref_lap_sec(tid)


func get_track_default_laps(track_id: String = "") -> int:
	var tid := track_id if track_id != "" else str(get_round_info(current_round).get("track_id", "mondstadt"))
	var path := "res://data/tracks/%s.json" % tid
	if not FileAccess.file_exists(path):
		return 12
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 12
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		return 12
	return maxi(3, int((parsed as Dictionary).get("default_laps", 12)))


func get_practice_targets() -> Dictionary:
	var diff := GameState.difficulty
	var ref := get_reference_lap_sec("", diff)
	if GameState.in_career_mode:
		var upg: Dictionary = GameState.car_upgrades
		var avg_upg := (float(upg.get("speed", 0)) + float(upg.get("downforce", 0))) * 0.5
		ref *= clampf(1.0 - avg_upg * 0.008, 0.94, 1.0)
	match diff:
		"rookie":
			return {
				"gold": snappedf(ref * 1.06, 0.1),
				"silver": snappedf(ref * 1.15, 0.1),
			}
		"tutututu":
			return {
				"gold": snappedf(ref * 1.015, 0.1),
				"silver": snappedf(ref * 1.08, 0.1),
			}
		_:
			return {
				"gold": snappedf(ref * 1.03, 0.1),
				"silver": snappedf(ref * 1.11, 0.1),
			}


func simulate_practice() -> Dictionary:
	var delta_pts := maxi(0, 2 - practice_best_points_awarded)
	practice_best_points_awarded = maxi(practice_best_points_awarded, 2)
	practice_done = true
	weekend_phase = "q1"
	GameState.development_points += delta_pts
	SaveManager.save_profile()
	return {"medal": "Серебро", "points": delta_pts, "medal_points": 2, "simulated": true}


func apply_practice_time(lap_sec: float) -> Dictionary:
	var targets := get_practice_targets()
	var medal := "Бронза"
	var pts := 1
	if lap_sec > 0.0 and lap_sec <= float(targets["gold"]):
		medal = "Золото"
		pts = 3
	elif lap_sec > 0.0 and lap_sec <= float(targets["silver"]):
		medal = "Серебро"
		pts = 2
	var delta_pts := maxi(0, pts - practice_best_points_awarded)
	practice_best_points_awarded = maxi(practice_best_points_awarded, pts)
	practice_done = true
	weekend_phase = "q1"
	GameState.development_points += delta_pts
	SaveManager.save_profile()
	return {"medal": medal, "points": delta_pts, "medal_points": pts, "lap_sec": lap_sec, "simulated": false}


func simulate_qualifying_field(
	track_id: String,
	difficulty: String,
	stage: String = "q1",
	filter_driver_ids: Array[String] = [],
	existing_track: Node3D = null
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var tb_script := load("res://scripts/track/TrackBuilder.gd") as GDScript
	var ai_script := load("res://scripts/ai/AIDriver.gd") as GDScript
	if tb_script == null or ai_script == null:
		return out

	var sim_root := Node3D.new()
	sim_root.name = "SimQualiRoot"
	add_child(sim_root)

	var sim_track: Node3D = existing_track
	if sim_track == null or not is_instance_valid(sim_track):
		sim_track = tb_script.new()
		sim_track.set("track_id", track_id)
		sim_track.set("curve_only_mode", true)
		sim_root.add_child(sim_track)

	var sim_bot: Node3D = ai_script.new()
	sim_bot.set("simulation_only", true)
	sim_root.add_child(sim_bot)

	var entrants: Array[Dictionary] = []
	var player_team := GameState.get_team(GameState.selected_team_id)
	entrants.append({
		"driver_id": "%s_teammate" % GameState.selected_team_id,
		"name": str(player_team.get("lead_driver", "Напарник")),
		"team": player_team,
		"is_teammate": true,
	})
	for t: Variant in GameState.get_all_teams():
		if not (t is Dictionary):
			continue
		var td: Dictionary = t
		var tid := str(td.get("id", ""))
		if tid == GameState.selected_team_id:
			continue
		entrants.append({
			"driver_id": "%s_lead" % tid,
			"name": str(td.get("lead_driver", "Пилот")),
			"team": td,
			"is_teammate": false,
		})

	for entry: Dictionary in entrants:
		var did := str(entry["driver_id"])
		if not filter_driver_ids.is_empty() and not filter_driver_ids.has(did):
			continue
		var team_dict: Dictionary = entry["team"]
		var is_tm := bool(entry["is_teammate"])
		var pace_mult := 1.0
		if stage == "q2":
			pace_mult = randf_range(1.008, 1.022) if difficulty == "tutututu" else randf_range(1.004, 1.016)
		elif difficulty == "tutututu":
			pace_mult = randf_range(0.996, 1.010)
		else:
			pace_mult = randf_range(0.990, 1.006) if is_tm else randf_range(0.992, 1.008)

		var lap_t := float(sim_bot.call("simulate_qualifying_hotlap", sim_track, get_upgraded_team_dict(team_dict, current_round, is_tm), difficulty, is_tm, pace_mult, 0.025))
		out.append({
			"driver_id": did,
			"name": str(entry["name"]),
			"team_id": str(team_dict.get("id", "")),
			"team_name": str(team_dict.get("name", "")),
			"is_player": false,
			"lap_sec": lap_t,
		})

	remove_child(sim_root)
	sim_root.free()
	return out


func evaluate_qualifying(stage: String, player_lap_sec: float, existing_track: Node3D = null) -> Dictionary:
	var table: Array = []
	var player_team := GameState.get_team(GameState.selected_team_id)
	table.append({
		"driver_id": "%s_player" % GameState.selected_team_id,
		"name": GameState.player_name,
		"team_id": GameState.selected_team_id,
		"team_name": str(player_team.get("name", "")),
		"is_player": true,
		"lap_sec": maxf(10.0, player_lap_sec),
	})

	var tid := str(get_round_info(current_round).get("track_id", "mondstadt"))
	var q2_ids: Array[String] = []
	if stage == "q2" and q1_results.size() >= 6:
		for i: int in range(6):
			q2_ids.append(str((q1_results[i] as Dictionary).get("driver_id", "")))

	var ai_rows := simulate_qualifying_field(tid, GameState.difficulty, stage, q2_ids, existing_track)
	for row: Dictionary in ai_rows:
		table.append(row)

	table.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["lap_sec"]) < float(b["lap_sec"])
	)

	var player_pos := 1
	for i: int in range(table.size()):
		if bool((table[i] as Dictionary)["is_player"]):
			player_pos = i + 1
			break

	if stage == "q1":
		q1_results = table
		q1_done = true
		player_grid_pos = player_pos
		if player_pos <= 6:
			weekend_phase = "q2"
		else:
			q2_done = true
			weekend_phase = "strategy"
	else:
		q2_results = table
		q2_done = true
		player_grid_pos = player_pos
		weekend_phase = "strategy"

	qualifying_grid.clear()
	for r: Variant in table:
		qualifying_grid.append(str((r as Dictionary).get("driver_id", "")))
	if stage == "q2" and q1_results.size() > 6:
		for i: int in range(6, q1_results.size()):
			var q1_did := str((q1_results[i] as Dictionary).get("driver_id", ""))
			if q1_did != "" and not qualifying_grid.has(q1_did):
				qualifying_grid.append(q1_did)

	SaveManager.save_profile()
	return {
		"stage": stage,
		"player_pos": player_pos,
		"advanced_to_q2": stage == "q1" and player_pos <= 6,
		"table": table,
		"simulated_bots": true,
	}


func record_race_finish(res: RaceResult) -> void:
	round_results.append(res.to_dict())
	for i: int in range(mini(10, res.standings.size())):
		var entry: Dictionary = res.standings[i]
		var did := str(entry.get("driver_id", ""))
		var tid := str(entry.get("team_id", ""))
		var pts := F1_POINTS[i] if i < F1_POINTS.size() else 0
		if did == res.fastest_lap_driver_id:
			pts += 1
		driver_points[did] = int(driver_points.get(did, 0)) + pts
		constructor_points[tid] = int(constructor_points.get(tid, 0)) + pts
	weekend_phase = "vn_post"
	SaveManager.save_profile()


func get_player_season_rank() -> int:
	if round_results.is_empty() and GameState.last_race_result != null:
		return clampi(GameState.last_race_result.player_position, 1, 10)
	var player_did := "%s_player" % GameState.selected_team_id
	var active_dids: Array[String] = [
		player_did,
		"%s_teammate" % GameState.selected_team_id,
	]
	for t: Variant in GameState.get_all_teams():
		if not (t is Dictionary):
			continue
		var tid := str((t as Dictionary).get("id", ""))
		if tid != "" and tid != GameState.selected_team_id:
			active_dids.append("%s_lead" % tid)
	var player_pts := int(driver_points.get(player_did, 0))
	var higher_count := 0
	for did: String in active_dids:
		if did == player_did:
			continue
		if int(driver_points.get(did, 0)) > player_pts:
			higher_count += 1
	return clampi(1 + higher_count, 1, 10)


func get_driver_standings() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var player_team := GameState.get_team(GameState.selected_team_id)
	var p_colors: Dictionary = player_team.get("colors", {})
	var p_did := "%s_player" % GameState.selected_team_id
	rows.append({
		"driver_id": p_did,
		"name": GameState.player_name,
		"team_id": GameState.selected_team_id,
		"team_name": str(player_team.get("name", "")),
		"colors": p_colors,
		"color": Color.from_string(str(p_colors.get("primary", "#FACC15")), Color.YELLOW),
		"points": int(driver_points.get(p_did, 0)),
		"is_player": true,
	})

	var tm_did := "%s_teammate" % GameState.selected_team_id
	rows.append({
		"driver_id": tm_did,
		"name": str(player_team.get("lead_driver", "Напарник")),
		"team_id": GameState.selected_team_id,
		"team_name": str(player_team.get("name", "")),
		"colors": p_colors,
		"color": Color.from_string(str(p_colors.get("primary", "#FACC15")), Color.YELLOW),
		"points": int(driver_points.get(tm_did, 0)),
		"is_player": false,
	})

	for t: Variant in GameState.get_all_teams():
		if not (t is Dictionary):
			continue
		var td: Dictionary = t
		var tid := str(td.get("id", ""))
		if tid == "" or tid == GameState.selected_team_id:
			continue
		var did := "%s_lead" % tid
		var cols: Dictionary = td.get("colors", {})
		rows.append({
			"driver_id": did,
			"name": str(td.get("lead_driver", "Пилот")),
			"team_id": tid,
			"team_name": str(td.get("name", "")),
			"colors": cols,
			"color": Color.from_string(str(cols.get("primary", "#94A3B8")), Color.GRAY),
			"points": int(driver_points.get(did, 0)),
			"is_player": false,
		})

	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa := int(a["points"])
		var pb := int(b["points"])
		if pa != pb:
			return pa > pb
		return bool(a["is_player"]) and not bool(b["is_player"])
	)
	return rows


func get_constructor_standings() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for t: Variant in GameState.get_all_teams():
		if not (t is Dictionary):
			continue
		var td: Dictionary = t
		var tid := str(td.get("id", ""))
		var cols: Dictionary = td.get("colors", {})
		rows.append({
			"team_id": tid,
			"name": str(td.get("name", "")),
			"nation": str(td.get("nation", "")),
			"colors": cols,
			"color": Color.from_string(str(cols.get("primary", "#94A3B8")), Color.GRAY),
			"points": int(constructor_points.get(tid, 0)),
			"is_player": tid == GameState.selected_team_id,
		})

	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa := int(a["points"])
		var pb := int(b["points"])
		if pa != pb:
			return pa > pb
		return bool(a["is_player"]) and not bool(b["is_player"])
	)
	return rows


func advance_to_next_round() -> void:
	current_round = mini(current_round + 1, calendar.size() - 1)
	weekend_phase = "vn_pre"
	practice_done = false
	practice_best_points_awarded = 0
	q1_done = false
	q2_done = false
	player_grid_pos = 5
	q1_results.clear()
	q2_results.clear()
	SaveManager.save_profile()


func build_race_config(track_id: String = "mondstadt", session_type: String = "race", laps: int = 12) -> RaceConfig:
	var resolved_track := track_id
	if not FileAccess.file_exists("res://data/tracks/%s.json" % resolved_track):
		resolved_track = "mondstadt"

	var cfg := RaceConfig.new()
	cfg.session_type = session_type
	cfg.round_index = current_round
	cfg.track_id = resolved_track
	cfg.laps = laps
	cfg.player_team_id = GameState.selected_team_id
	cfg.difficulty = GameState.difficulty
	cfg.assists = GameState.assists.duplicate(true)
	cfg.upgrades = GameState.car_upgrades.duplicate(true)
	cfg.starting_grid = qualifying_grid.duplicate() if not qualifying_grid.is_empty() else [GameState.selected_team_id]

	if session_type in ["q1", "q2"]:
		cfg.player_strategy["start_compound"] = "soft"

	var weather_mode := "dry"
	for entry: Variant in calendar:
		if entry is Dictionary and str((entry as Dictionary).get("track_id", "")) == track_id:
			weather_mode = str((entry as Dictionary).get("weather_mode", "dry"))
			break
	if track_id == random_rain_track_id and weather_mode == "dry":
		weather_mode = "random_rain"

	var r_start := maxi(2, int(round(float(laps) * 0.33)))
	var r_end := maxi(r_start + 2, int(round(float(laps) * 0.75)))
	r_end = mini(r_end, maxi(r_start, laps - 1))

	cfg.weather_plan = {
		"mode": weather_mode,
		"start_state": "dry",
		"rain_start_lap": r_start if weather_mode in ["planned_rain", "random_rain"] else -1,
		"rain_end_lap": r_end if weather_mode in ["planned_rain", "random_rain"] else -1,
		"is_fake_shamachurl": weather_mode == "fake_shamachurl",
	}
	return cfg


func get_ai_season_upgrade_bonus(team_id: String, round_idx: int) -> Dictionary:
	var prog := clampf(float(round_idx) / 8.0, 0.0, 1.0)
	var h := float(abs(team_id.hash()) % 100) / 100.0
	var team_var := (h - 0.5) * 0.24 * prog
	var mirror_scale := 0.25 if GameState.difficulty == "rookie" else (0.50 if GameState.difficulty == "tutututu" else 0.40)
	var p_upg: Dictionary = GameState.car_upgrades if GameState.in_career_mode else {}
	var p_spd_b := float(clampi(int(p_upg.get("speed", 0)), 0, 5)) * 0.30 * mirror_scale
	var p_df_b := float(clampi(int(p_upg.get("downforce", 0)), 0, 5)) * 0.30 * mirror_scale
	var p_ers_b := float(clampi(int(p_upg.get("ers_capacity", 0)), 0, 5)) * 0.35 * mirror_scale
	var p_tire_b := float(clampi(int(p_upg.get("tire_wear", 0)), 0, 5)) * 0.35 * mirror_scale
	return {
		"speed": minf(1.38, maxf(1.28 * prog, p_spd_b) + team_var),
		"downforce": minf(1.38, maxf(1.28 * prog, p_df_b) + team_var * 0.8),
		"ers": minf(1.38, maxf(1.25 * prog, p_ers_b)),
		"tire_care": minf(1.38, maxf(1.25 * prog, p_tire_b)),
	}


func get_upgraded_team_dict(team: Dictionary, round_idx: int, is_teammate: bool = false) -> Dictionary:
	var out := team.duplicate(true)
	if not GameState.in_career_mode:
		return out
	var stats: Dictionary = (out.get("stats", {}) as Dictionary).duplicate()
	if is_teammate:
		var upg: Dictionary = GameState.car_upgrades
		stats["speed"] = minf(11.5, float(stats.get("speed", 7)) + float(clampi(int(upg.get("speed", 0)), 0, 5)) * 0.30)
		stats["downforce"] = minf(11.5, float(stats.get("downforce", 7)) + float(clampi(int(upg.get("downforce", 0)), 0, 5)) * 0.30)
		stats["ers"] = minf(11.5, float(stats.get("ers", 7)) + float(clampi(int(upg.get("ers_capacity", 0)), 0, 5)) * 0.35)
		stats["tire_care"] = minf(11.5, float(stats.get("tire_care", 7)) + float(clampi(int(upg.get("tire_wear", 0)), 0, 5)) * 0.35)
	else:
		var tid := str(out.get("id", ""))
		var bonus := get_ai_season_upgrade_bonus(tid, round_idx)
		stats["speed"] = minf(11.5, float(stats.get("speed", 7)) + float(bonus["speed"]))
		stats["downforce"] = minf(11.5, float(stats.get("downforce", 7)) + float(bonus["downforce"]))
		stats["ers"] = minf(11.5, float(stats.get("ers", 7)) + float(bonus["ers"]))
		stats["tire_care"] = minf(11.5, float(stats.get("tire_care", 7)) + float(bonus["tire_care"]))
	out["stats"] = stats
	return out


func simulate_career_race(forced_player_pos: int = 0) -> RaceResult:
	var r_info := get_round_info(current_round)
	var track_id := str(r_info.get("track_id", "mondstadt"))
	var laps := get_track_default_laps(track_id)
	var ref_lap := _get_analytical_ref_lap_sec(track_id)
	var diff_bonus := 0.0
	if GameState.difficulty == "rookie":
		diff_bonus = 0.75
	elif GameState.difficulty == "tutututu":
		diff_bonus = -0.75

	var entrants: Array[Dictionary] = []
	var player_team := GameState.get_team(GameState.selected_team_id)
	var p_team_up := get_upgraded_team_dict(player_team, current_round, true)
	var p_stats: Dictionary = p_team_up.get("stats", {})
	var p_score := (
		float(p_stats.get("speed", 7)) * 0.42
		+ float(p_stats.get("downforce", 7)) * 0.38
		+ float(p_stats.get("ers", 7)) * 0.20
		+ diff_bonus
		+ randf_range(-0.65, 0.65)
	)
	entrants.append({
		"driver_id": "%s_player" % GameState.selected_team_id,
		"name": GameState.player_name,
		"team_id": GameState.selected_team_id,
		"team_name": str(player_team.get("name", "")),
		"is_player": true,
		"score": p_score,
	})
	entrants.append({
		"driver_id": "%s_teammate" % GameState.selected_team_id,
		"name": str(player_team.get("lead_driver", "Напарник")),
		"team_id": GameState.selected_team_id,
		"team_name": str(player_team.get("name", "")),
		"is_player": false,
		"score": (
			float(p_stats.get("speed", 7)) * 0.42
			+ float(p_stats.get("downforce", 7)) * 0.38
			+ float(p_stats.get("ers", 7)) * 0.20
			+ randf_range(-0.65, 0.65)
		),
	})
	for t: Variant in GameState.get_all_teams():
		if not (t is Dictionary):
			continue
		var td: Dictionary = t
		var tid := str(td.get("id", ""))
		if tid == "" or tid == GameState.selected_team_id:
			continue
		var up_td := get_upgraded_team_dict(td, current_round, false)
		var st: Dictionary = up_td.get("stats", {})
		entrants.append({
			"driver_id": "%s_lead" % tid,
			"name": str(td.get("lead_driver", "Пилот")),
			"team_id": tid,
			"team_name": str(td.get("name", "")),
			"is_player": false,
			"score": (
				float(st.get("speed", 7)) * 0.42
				+ float(st.get("downforce", 7)) * 0.38
				+ float(st.get("ers", 7)) * 0.20
				+ randf_range(-0.65, 0.65)
			),
		})

	entrants.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["score"]) > float(b["score"])
	)

	if forced_player_pos >= 1 and forced_player_pos <= entrants.size():
		var p_idx := -1
		for i: int in range(entrants.size()):
			if bool((entrants[i] as Dictionary)["is_player"]):
				p_idx = i
				break
		if p_idx >= 0:
			var p_entry: Dictionary = entrants.pop_at(p_idx)
			entrants.insert(forced_player_pos - 1, p_entry)

	var res := RaceResult.new()
	res.session_type = "race"
	res.round_index = current_round
	res.completed = true
	res.total_time_sec = ref_lap * float(laps)
	res.player_telemetry = {
		"damage": {
			"front_wing_left": 100.0,
			"front_wing_right": 100.0,
			"rear_wing": 100.0,
			"power_unit": 100.0,
			"suspension": 100.0,
		},
		"pit_stops_count": 1,
		"compounds_used": ["medium", "hard"],
		"had_crash": false,
		"neuvillette_penalties": 0,
	}

	var standings: Array = []
	var best_overall := 9999.0
	var fastest_did := ""
	var base_total := ref_lap * float(laps)
	for i: int in range(entrants.size()):
		var e: Dictionary = entrants[i]
		var total_t := base_total + float(i) * randf_range(1.4, 3.8)
		var b_lap := ref_lap + float(i) * 0.08 + randf_range(-0.22, 0.22)
		if b_lap < best_overall:
			best_overall = b_lap
			fastest_did = str(e["driver_id"])
		if bool(e["is_player"]):
			res.player_position = i + 1
			res.best_lap_sec = b_lap
		standings.append({
			"driver_id": str(e["driver_id"]),
			"name": str(e["name"]),
			"team_id": str(e["team_id"]),
			"team_name": str(e["team_name"]),
			"is_player": bool(e["is_player"]),
			"position": i + 1,
			"total_time": total_t,
			"best_lap": b_lap,
		})

	res.standings = standings
	res.fastest_lap_driver_id = fastest_did
	GameState.last_race_result = res
	record_race_finish(res)
	return res
