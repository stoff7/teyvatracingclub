extends SceneTree
## Headless-валидация JSON-данных, контрактов, DamageSystem, TrackBuilder и загрузки сцен.

var _failures: int = 0


func _initialize() -> void:
	print("=== Teyvat Racing Club: Headless Project Validation ===")
	_test_teams_json()
	_test_tutorials_json()
	_test_memes_json()
	_test_dialogues_json()
	_test_track_json_and_builder()
	_test_contracts()
	_test_damage_system()
	_test_tire_system()
	_test_weather_controller()
	_test_season_weekend_flow()
	_test_save_manager_roundtrip()
	_test_settings_roundtrip()
	_test_scenes_load()

	if _failures > 0:
		printerr("FAILED: %d check(s) failed." % _failures)
		quit(1)
	else:
		print("ALL CHECKS PASSED.")
		quit(0)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		printerr("[FAIL] %s" % msg)
		_failures += 1
	else:
		print("[OK] %s" % msg)


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	return JSON.parse_string(f.get_as_text())


func _test_teams_json() -> void:
	var data: Variant = _read_json("res://data/teams.json")
	_assert(data is Dictionary and (data as Dictionary).has("teams"), "teams.json parses as Dictionary with 'teams'")
	if not (data is Dictionary):
		return
	var teams: Array = (data as Dictionary)["teams"]
	_assert(teams.size() == 9, "teams.json contains exactly 9 teams (got %d)" % teams.size())
	for t: Variant in teams:
		if not (t is Dictionary):
			_assert(false, "team entry is Dictionary")
			continue
		var td: Dictionary = t
		for req: String in ["id", "nation", "name", "boss", "lead_driver", "teammate", "engineer", "colors", "stats"]:
			_assert(td.has(req), "team '%s' has '%s'" % [str(td.get("id", "?")), req])


func _test_tutorials_json() -> void:
	var data: Variant = _read_json("res://data/tutorials.json")
	_assert(data is Dictionary and (data as Dictionary).has("cards"), "tutorials.json parses cleanly")
	if data is Dictionary:
		var cards: Array = (data as Dictionary)["cards"]
		_assert(cards.size() == 6, "tutorials.json contains 6 cards (got %d)" % cards.size())


func _test_memes_json() -> void:
	var data: Variant = _read_json("res://data/memes.json")
	_assert(data is Dictionary and (data as Dictionary).has("radio_templates"), "memes.json parses cleanly")


func _test_track_json_and_builder() -> void:
	var data: Variant = _read_json("res://data/tracks/mondstadt.json")
	_assert(data is Dictionary, "mondstadt.json parses cleanly")
	if data is Dictionary:
		var td: Dictionary = data
		_assert((td.get("points", []) as Array).size() >= 12, "mondstadt.json has >= 12 points")
		_assert((td.get("drs_zones", []) as Array).size() == 2, "mondstadt.json has 2 DRS zones")

	var tb := TrackBuilder.new()
	root.add_child(tb)
	tb.build_from_track_id("mondstadt")
	var length := tb.get_track_length()
	_assert(length > 1000.0, "TrackBuilder mondstadt length > 1000m (got %.1fm)" % length)
	var start_xf := tb.get_start_transform(0)
	_assert(start_xf.basis.get_euler().is_finite(), "Start transform 0 has finite basis")
	_assert(tb.is_in_drs_zone(0.08), "Progress 0.08 is inside DRS zone 1")
	_assert(not tb.is_in_drs_zone(0.45), "Progress 0.45 is outside DRS zones")
	_assert(tb.is_in_pit_box(0.96), "Progress 0.96 is inside pit box")
	var mm := tb.get_minimap_points(60)
	_assert((mm.get("track", []) as Array).size() == 60, "Minimap returns 60 track points")
	_assert((mm.get("pit", []) as Array).size() >= 10, "Minimap returns pit lane points")
	var liyue_pit_t := tb.get_team_pit_t("liyue_jade")
	var pit_xf := tb.get_transform_at_progress(liyue_pit_t)
	var on_pit_pos := pit_xf * Vector3(14.6, 0.0, 0.0)
	var on_main_pos := pit_xf * Vector3(0.0, 0.0, 0.0)
	_assert(tb.is_on_pit_lane(on_pit_pos), "Position +14.6m at pit_t is on pit lane")
	_assert(not tb.is_on_pit_lane(on_main_pos), "Centerline position is NOT on pit lane")
	_assert(tb.is_in_team_pit_box(on_pit_pos, "liyue_jade"), "Team pit box detection works for liyue_jade")
	tb.highlight_player_pit_box("liyue_jade", true)
	tb.set_start_lights(3, false)
	tb.set_wetness_visual(0.8)
	tb.queue_free()


func _test_contracts() -> void:
	var cfg := RaceConfig.new()
	cfg.track_id = "mondstadt"
	cfg.laps = 5
	cfg.player_team_id = "liyue_jade"
	var cfg_back := RaceConfig.from_dict(cfg.to_dict())
	_assert(cfg_back.track_id == "mondstadt" and cfg_back.player_team_id == "liyue_jade", "RaceConfig roundtrip")

	var res := RaceResult.new()
	res.completed = true
	res.player_position = 2
	res.best_lap_sec = 54.321
	var res_back := RaceResult.from_dict(res.to_dict())
	_assert(res_back.completed and res_back.player_position == 2, "RaceResult roundtrip")


func _test_damage_system() -> void:
	var ds := DamageSystem.new()
	var hit1 := ds.apply_impact(Vector3(-0.6, 0.0, 0.8).normalized(), 32.0, true)
	_assert(hit1 == "front_wing_right", "Right-front impact hits front_wing_right (got %s)" % hit1)
	var hit2 := ds.apply_impact(Vector3(-0.6, 0.0, 0.8).normalized(), 45.0, true)
	_assert(hit2 == "front_wing_right", "Second right-front impact hits front_wing_right")
	_assert(ds.get_state("front_wing_right") in ["warning", "critical"], "Right front wing degraded after 2 hits")

	# Ломаем заднее крыло в critical -> DRS должен отключиться
	ds.apply_impact(Vector3(0.0, 0.0, -1.0), 45.0, true)
	ds.apply_impact(Vector3(0.0, 0.0, -1.0), 45.0, true)
	_assert(ds.get_state("rear_wing") == "critical", "Rear wing reaches critical after heavy rear impacts")
	var mods := ds.get_physics_modifiers()
	_assert(not bool(mods["drs_allowed"]), "Critical rear_wing disables DRS")

	ds.repair_wings()
	_assert(ds.get_state("rear_wing") == "ok" and ds.get_state("front_wing_right") == "ok", "repair_wings restores wings to ok")
	ds.free()


func _test_tire_system() -> void:
	var ts := TireSystem.new()
	ts.reset("soft")
	var g_soft := ts.get_grip_multiplier(0.0)
	ts.reset("medium")
	var g_med := ts.get_grip_multiplier(0.0)
	ts.reset("hard")
	var g_hard := ts.get_grip_multiplier(0.0)
	_assert(g_soft > g_med and g_med > g_hard, "Dry grip order: Soft > Medium > Hard")

	# Клифф износа (< 25%)
	ts.wear = [15.0, 15.0, 15.0, 15.0]
	var g_cliff := ts.get_grip_multiplier(0.0)
	_assert(g_cliff < g_hard * 0.9, "Tire cliff drops grip noticeably below 25%")

	# Дождь: Inter >> Soft
	ts.reset("soft")
	var wet_soft := ts.get_grip_multiplier(0.9)
	ts.change_compound("inter")
	var wet_inter := ts.get_grip_multiplier(0.9)
	_assert(wet_inter > wet_soft * 1.5, "Wet grip: Inter significantly beats Soft in rain")
	ts.free()


func _test_weather_controller() -> void:
	var wc := WeatherController.new()
	wc.configure({"mode": "planned_rain", "rain_start_lap": 2, "rain_end_lap": 4, "is_fake_shamachurl": false})
	wc.on_lap_changed(2)
	_assert(wc.is_raining, "Planned rain starts on rain_start_lap")
	for _i: int in range(20):
		wc.update_weather(0.5)
	_assert(wc.track_wetness > 0.3, "Track wetness rises during rain")

	wc.configure({"mode": "fake_shamachurl", "is_fake_shamachurl": true})
	wc.on_lap_changed(2)
	wc.update_weather(5.0)
	_assert(wc.forecast_rain_pct == 90 and not wc.is_raining and wc.track_wetness == 0.0, "Shamachurl fake rain keeps forecast 90% and track completely dry")
	wc.free()


func _test_dialogues_json() -> void:
	for d_id: String in ["prologue", "round_01_pre", "round_01_post"]:
		var d: Variant = _read_json("res://data/dialogues/%s.json" % d_id)
		_assert(d is Dictionary and (d as Dictionary).has("nodes"), "Dialogue %s.json has 'nodes'" % d_id)
		if d is Dictionary:
			var nodes: Dictionary = (d as Dictionary)["nodes"]
			_assert(nodes.has("start") and (nodes["start"] as Array).size() > 0, "Dialogue %s.json has non-empty 'start' node" % d_id)


func _test_season_weekend_flow() -> void:
	var sm: Node = root.get_node("SeasonManager")
	var gs: Node = root.get_node("GameState")
	if sm == null or gs == null:
		_assert(false, "SeasonManager and GameState present")
		return
	sm.call("start_new_season")
	gs.set("development_points", 0)
	var sim_res: Dictionary = sm.call("simulate_practice")
	_assert(int(sim_res.get("points", 0)) == 2 and int(gs.get("development_points")) == 2, "simulate_practice awards +2 dev points")
	_assert(bool(sm.get("practice_done")), "simulate_practice marks practice_done")

	var q1_res: Dictionary = sm.call("evaluate_qualifying", "q1", 25.2)
	_assert(bool(q1_res.get("advanced_to_q2", false)), "Fast Q1 lap (25.2s) advances to Q2")
	var q1_table: Array = q1_res.get("table", [])
	if q1_table.size() >= 10:
		var spread := float((q1_table[9] as Dictionary)["lap_sec"]) - float((q1_table[0] as Dictionary)["lap_sec"])
		_assert(spread < 3.5, "Q1 field spread P1..P10 is realistic (< 3.5s, got %.2fs)" % spread)
	var q2_res: Dictionary = sm.call("evaluate_qualifying", "q2", 24.9)
	_assert(int(q2_res.get("player_pos", 99)) >= 1 and int(q2_res.get("player_pos", 99)) <= 6, "Q2 places player in top 6")

	for bg_name: String in ["menu_key_art.png", "paddock_day.png", "garage_pitwall.png"]:
		_assert(FileAccess.file_exists("res://assets/2d/backgrounds/%s" % bg_name), "Generated background exists: %s" % bg_name)


func _test_settings_roundtrip() -> void:
	var save_mgr: Node = root.get_node("SaveManager")
	var audio_mgr: Node = root.get_node("AudioManager")
	var gs: Node = root.get_node("GameState")
	if save_mgr == null or audio_mgr == null or gs == null:
		return
	var tmp_set := "/tmp/trc_settings_test.json"
	save_mgr.call("delete_save", tmp_set)
	audio_mgr.set("music_volume", 0.35)
	gs.set("text_speed", 1)
	_assert(bool(save_mgr.call("save_settings", tmp_set)), "SaveManager writes settings file")
	audio_mgr.set("music_volume", 0.9)
	gs.set("text_speed", 3)
	_assert(bool(save_mgr.call("load_settings", tmp_set)), "SaveManager loads settings file")
	_assert(absf(float(audio_mgr.get("music_volume")) - 0.35) < 0.01, "Settings restores music_volume")
	_assert(int(gs.get("text_speed")) == 1, "Settings restores text_speed")
	save_mgr.call("delete_save", tmp_set)


func _test_save_manager_roundtrip() -> void:
	var save_mgr: Node = root.get_node("SaveManager")
	var gs: Node = root.get_node("GameState")
	var sm: Node = root.get_node("SeasonManager")
	_assert(save_mgr != null and gs != null and sm != null, "Autoloads SaveManager/GameState/SeasonManager present")
	if save_mgr == null or gs == null or sm == null:
		return

	var tmp_path := "/tmp/trc_save_test.json"
	save_mgr.call("delete_save", tmp_path)

	gs.set("selected_team_id", "liyue_jade")
	gs.set("chocolate_debt", 3)
	gs.set("story_flags", {"el_plan": true})
	var upg: Dictionary = gs.get("car_upgrades")
	upg["speed"] = 2
	sm.set("current_round", 4)
	sm.set("weekend_phase", "q2")
	sm.set("qualifying_grid", ["liyue_jade", "red_boar"])

	var saved := bool(save_mgr.call("save_profile", tmp_path))
	_assert(saved and bool(save_mgr.call("has_save", tmp_path)), "SaveManager writes save file cleanly")

	# Сбрасываем значения в памяти и проверяем восстановление
	gs.set("selected_team_id", "barbatos_williams")
	gs.set("chocolate_debt", 0)
	gs.set("story_flags", {})
	upg["speed"] = 0
	sm.set("current_round", 0)
	sm.set("weekend_phase", "vn_pre")
	sm.set("qualifying_grid", [])

	var loaded := bool(save_mgr.call("load_profile", tmp_path))
	_assert(loaded, "SaveManager loads save file cleanly")
	_assert(str(gs.get("selected_team_id")) == "liyue_jade", "SaveManager restores selected_team_id")
	_assert(int(gs.get("chocolate_debt")) == 3, "SaveManager restores chocolate_debt")
	var flags_after: Dictionary = gs.get("story_flags")
	_assert(bool(flags_after.get("el_plan", false)), "SaveManager restores story_flags")
	var upg_after: Dictionary = gs.get("car_upgrades")
	_assert(int(upg_after.get("speed", 0)) == 2, "SaveManager restores car_upgrades")
	_assert(int(sm.get("current_round")) == 4 and str(sm.get("weekend_phase")) == "q2", "SaveManager restores round and weekend_phase")
	var grid_after: Array = sm.get("qualifying_grid")
	_assert(grid_after.size() == 2, "SaveManager restores qualifying_grid")

	var summary: Dictionary = save_mgr.call("get_save_summary", tmp_path)
	_assert(bool(summary.get("exists", false)) and int(summary.get("round_number", 0)) == 5, "SaveManager summary reports round 5")

	save_mgr.call("delete_save", tmp_path)
	_assert(not bool(save_mgr.call("has_save", tmp_path)), "SaveManager cleans up test save file")


func _test_scenes_load() -> void:
	for scene_path: String in [
		"res://scenes/menu/MainMenu.tscn",
		"res://scenes/menu/TeamSelect.tscn",
		"res://scenes/vn/VNScene.tscn",
		"res://scenes/weekend/WeekendHub.tscn",
		"res://scenes/race/RaceScene.tscn",
	]:
		var packed: Variant = load(scene_path)
		var ok := packed is PackedScene and (packed as PackedScene).can_instantiate()
		_assert(ok, "Scene loads & instantiates cleanly: %s" % scene_path)
		if ok:
			var inst := (packed as PackedScene).instantiate()
			_assert(inst != null and inst.get_script() != null, "Scene root script attached & valid: %s" % scene_path)
			if inst != null:
				inst.free()

	var mw := MinimapWidget.new()
	var ft := F1TimingTower.new()
	var sm_script: GDScript = load("res://scripts/ui/SettingsModal.gd")
	var slm_script: GDScript = load("res://scripts/ui/SaveLoadModal.gd")
	var sm: Control = sm_script.new()
	var slm: Control = slm_script.new("load")
	_assert(mw != null and ft != null and sm != null and slm != null, "MinimapWidget, F1TimingTower, SettingsModal, SaveLoadModal instantiate cleanly")
	mw.free()
	ft.free()
	sm.free()
	slm.free()
