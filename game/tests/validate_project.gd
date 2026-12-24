extends SceneTree
## Headless-валидация JSON-данных, контрактов, DamageSystem, TrackBuilder и загрузки сцен.

var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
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
	_test_race_gameplay_fixes()
	_test_season_weekend_flow()
	_test_cutscenes_and_finale()
	_test_phase_4d_visuals_and_hitboxes()
	_test_save_manager_roundtrip()
	_test_settings_roundtrip()
	_test_multiplayer_systems()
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
	var track_ids: Array[String] = [
		"mondstadt", "liyue", "inazuma", "sumeru_forest",
		"sumeru_desert", "fontaine", "natlan", "nodkrai", "snezhnaya",
	]
	var sm: Node = root.get_node("SeasonManager")

	for tid: String in track_ids:
		var data: Variant = _read_json("res://data/tracks/%s.json" % tid)
		_assert(data is Dictionary, "Track JSON %s.json parses cleanly" % tid)
		if not (data is Dictionary):
			continue
		var td: Dictionary = data
		var pts: Array = td.get("points", [])
		var drs: Array = td.get("drs_zones", [])
		var tw := float(td.get("track_width", 16.0))
		var wo := float(td.get("wall_offset", 11.5))
		_assert(pts.size() >= 12, "%s.json has >= 12 points (got %d)" % [tid, pts.size()])
		_assert(drs.size() >= 1, "%s.json has >= 1 DRS zone" % tid)
		_assert(str(td.get("biome", "")) != "" and str(td.get("time_of_day", "")) != "", "%s.json has biome & time_of_day" % tid)
		_assert(int(td.get("default_laps", 0)) >= 10, "%s.json has default_laps >= 10" % tid)
		_assert(tw <= 17.5 and wo >= tw * 0.5 + 1.5, "%s.json track_width (%.1f) & wall_offset (%.1f) valid" % [tid, tw, wo])

		var tb := TrackBuilder.new()
		root.add_child(tb)
		tb.build_from_track_id(tid)
		var length := tb.get_track_length()
		_assert(length >= 1500.0 and length <= 3400.0, "TrackBuilder %s length in [1500, 3400]m (got %.1fm)" % [tid, length])

		# Проверка отсутствия самопересечений на 120 сэмплах
		var sample_n := 120
		var ring: Array[Vector2] = []
		for i: int in range(sample_n):
			var xf := tb.get_transform_at_progress(float(i) / float(sample_n))
			ring.append(Vector2(xf.origin.x, xf.origin.z))
		var min_nonadj := 1e9
		for i: int in range(sample_n):
			for j: int in range(i + 1, sample_n):
				var step_diff := mini(j - i, sample_n - (j - i))
				if step_diff >= 8:
					min_nonadj = minf(min_nonadj, ring[i].distance_to(ring[j]))
		_assert(min_nonadj >= 28.0, "%s has no self-intersections (min gap %.1fm >= 28m)" % [tid, min_nonadj])

		# Проверка стартовой решётки (10 слотов)
		var grid_ok := true
		for slot: int in range(10):
			var sxf := tb.get_start_transform(slot)
			if not sxf.basis.get_euler().is_finite() or absf(tb.get_lateral_offset_at(sxf.origin)) >= 5.0:
				grid_ok = false
				break
		_assert(grid_ok, "%s 10-car starting grid valid & inside track" % tid)

		# Проверка DRS-зон и миникарты
		for z: Variant in drs:
			if z is Array and (z as Array).size() >= 2:
				var mid := (float((z as Array)[0]) + float((z as Array)[1])) * 0.5
				_assert(tb.is_in_drs_zone(mid), "%s mid-DRS %.2f is active" % [tid, mid])
		var mm := tb.get_minimap_points(60)
		_assert((mm.get("track", []) as Array).size() == 60 and (mm.get("pit", []) as Array).size() >= 10, "%s minimap valid" % tid)

		# Проверка пит-лейна (Fast Lane + Working Lane) и 9 боксов команд + зазора от основной трассы
		for team_id: String in ["barbatos_williams", "liyue_jade", "nodkrai_gp"]:
			var p_t := tb.get_team_pit_t(team_id)
			var pxf := tb.get_transform_at_progress(p_t)
			var on_fast := pxf * Vector3(TrackBuilder.PIT_FAST_LANE_X, 0.0, 0.0)
			var on_box := pxf * Vector3(TrackBuilder.PIT_BOX_X, 0.0, 0.0)
			var on_main := pxf * Vector3(0.0, 0.0, 0.0)
			_assert(tb.is_on_pit_lane(on_fast) and tb.is_on_pit_lane(on_box) and not tb.is_on_pit_lane(on_main), "%s 2-lane pit detection for %s" % [tid, team_id])
			_assert(not tb.is_in_team_pit_box(on_fast, team_id) and tb.is_in_team_pit_box(on_box, team_id), "%s working-lane pit box isolation for %s" % [tid, team_id])

		var min_pit_gap := 1e9
		for i: int in range(24):
			var pt := fposmod(0.91 + (float(i) / 23.0) * 0.20, 1.0)
			var pxf := tb.get_transform_at_progress(pt)
			var p_pos := pxf * Vector3(TrackBuilder.PIT_OUTER_X, 0.0, 0.0)
			var p2 := Vector2(p_pos.x, p_pos.z)
			for j: int in range(sample_n):
				var tj := float(j) / float(sample_n)
				if tj >= 0.16 and tj <= 0.86:
					min_pit_gap = minf(min_pit_gap, p2.distance_to(ring[j]))
		_assert(min_pit_gap >= 20.0, "%s wide pit lane clear of main track (gap %.1fm >= 20m)" % [tid, min_pit_gap])

		# Проверка биом-декора и безопасной дистанции до полотна
		var scenery := tb.get_node_or_null("GeneratedTrack/BiomeScenery")
		_assert(scenery != null and scenery.get_child_count() >= 10, "%s has BiomeScenery with >= 10 props" % tid)
		if scenery != null:
			var props_clear := true
			for prop: Node in scenery.get_children():
				if not (prop is Node3D):
					continue
				var p3 := (prop as Node3D).position
				var closest := tb.path_node.curve.get_closest_point(p3)
				var d := Vector2(p3.x - closest.x, p3.z - closest.z).length()
				var min_d := (wo + 5.0) if prop.name == "MainGrandstand" else (wo + 2.0)
				if d < min_d:
					props_clear = false
					break
			_assert(props_clear, "%s all BiomeScenery props clear of track" % tid)

		var gnd_mesh := tb.get_node_or_null("GeneratedTrack/Ground/GroundMesh") as MeshInstance3D
		var gnd_mat := gnd_mesh.material_override as StandardMaterial3D if gnd_mesh != null else null
		_assert(gnd_mat != null and gnd_mat.albedo_texture != null and gnd_mat.normal_texture != null, "%s ground has PBR albedo & normal textures" % tid)

		var runoff_mesh := tb.get_node_or_null("GeneratedTrack/RunoffMesh") as MeshInstance3D
		var runoff_mat := runoff_mesh.material_override as StandardMaterial3D if runoff_mesh != null else null
		_assert(runoff_mat != null and runoff_mat.albedo_texture != null, "%s RunoffMesh has PBR texture" % tid)

		var offtrack := tb.get_node_or_null("GeneratedTrack/OffTrackDecor")
		var has_mountains := offtrack != null and offtrack.get_node_or_null("HorizonMountains") != null
		var has_clouds := offtrack != null and offtrack.get_node_or_null("CloudLayer") != null
		var tree_count := 0
		var decor_clear := true
		var bad_decor := ""
		if offtrack != null:
			for child: Node in offtrack.get_children():
				if child is MultiMeshInstance3D:
					var mmi := child as MultiMeshInstance3D
					if mmi.multimesh != null:
						if child.name.begins_with("TreeTrunks_"):
							tree_count += mmi.multimesh.instance_count
						if child.name.begins_with("TreeTrunks_") or child.name == "BiomeRocks" or child.name == "MidgroundHills":
							var pts_v: Variant = mmi.get_meta("instance_origins", PackedVector3Array())
							var origins: PackedVector3Array = pts_v if (pts_v is PackedVector3Array) else PackedVector3Array()
							if origins.size() != mmi.multimesh.instance_count:
								decor_clear = false
								bad_decor = "%s origins size mismatch (%d != %d)" % [child.name, origins.size(), mmi.multimesh.instance_count]
							else:
								for idx: int in range(mmi.multimesh.instance_count):
									var live_p3 := mmi.multimesh.get_instance_transform(idx).origin
									var p3 := live_p3 if live_p3 != Vector3.ZERO else origins[idx]
									var closest := tb.path_node.curve.get_closest_point(p3)
									var d := Vector2(p3.x - closest.x, p3.z - closest.z).length()
									if d < wo + 2.0:
										decor_clear = false
										bad_decor = "%s[%d] d=%.2f (need >= %.2f) p=%s" % [child.name, idx, d, wo + 2.0, str(p3)]
										break
				if not decor_clear:
					break
		_assert(has_mountains and has_clouds and tree_count >= 40, "%s OffTrackDecor has HorizonMountains, CloudLayer & >=40 trees (got %d)" % [tid, tree_count])
		_assert(decor_clear, "%s all OffTrackDecor trees/rocks/hills clear of road (%s)" % [tid, bad_decor])

		if sm != null:
			var ref_lap := float(sm.call("get_reference_lap_sec", tid))
			var def_laps := int(sm.call("get_track_default_laps", tid))
			_assert(ref_lap > 13.0 and def_laps >= 10, "%s SeasonManager ref_lap (%.1fs) & default_laps (%d) valid" % [tid, ref_lap, def_laps])

		tb.set_start_lights(3, false)
		tb.set_wetness_visual(0.8)
		tb.free()


func _test_contracts() -> void:
	var cfg := RaceConfig.new()
	cfg.track_id = "mondstadt"
	cfg.session_type = "practice"
	cfg.laps = 0
	cfg.player_team_id = "liyue_jade"
	var cfg_back := RaceConfig.from_dict(cfg.to_dict())
	_assert(cfg_back.track_id == "mondstadt" and cfg_back.player_team_id == "liyue_jade" and cfg_back.laps == 0 and cfg_back.session_type == "practice", "RaceConfig infinite practice (laps=0) roundtrip")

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

	# Проверка повышенной прочности оси/днища (suspension) и полного ремонта (repair_all)
	ds.reset_all()
	var light_graze := ds.apply_impact(Vector3(1.0, 0.0, 0.0), 10.0, true)
	_assert(light_graze == "" and is_equal_approx(ds.get_hp("suspension"), 100.0), "Light side graze (<12.5 m/s) leaves axle/floor undamaged")
	ds.apply_impact(Vector3(-0.6, 0.0, 0.8).normalized(), 32.0, true)
	var wing_hp := ds.get_hp("front_wing_right")
	ds.apply_impact(Vector3(1.0, 0.0, 0.0), 32.0, true)
	var susp_hp := ds.get_hp("suspension")
	_assert(susp_hp > wing_hp and susp_hp > 80.0, "Axle/floor suspension absorbs 32 m/s impact much better than front wing (susp=%.1f > wing=%.1f)" % [susp_hp, wing_hp])
	ds.apply_impact(Vector3(0.0, 0.0, 1.0), 42.0, true)
	ds.repair_all()
	_assert(not ds.has_any_damage() and ds.get_state("suspension") == "ok" and ds.get_state("power_unit") == "ok", "repair_all restores all 5 car nodes (wings, engine, axle/floor) to 100%")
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


func _test_race_gameplay_fixes() -> void:
	# 1. Арка PitInGate на t=0.940 и жёсткий пит-лимитер на F1CarController
	var tb := TrackBuilder.new()
	root.add_child(tb)
	tb.build_from_track_id("mondstadt")
	var gate_xf := tb.get_transform_at_progress(0.940)
	_assert(tb.is_on_pit_lane(gate_xf * Vector3(14.5, 0.0, 0.0)), "Pit lane active right at PitInGate (t=0.940, x=14.5)")
	_assert(not tb.is_on_pit_lane(gate_xf * Vector3(0.0, 0.0, 0.0)), "Main straight centerline at t=0.940 is NOT pit lane")

	var car_script: GDScript = load("res://scripts/physics/F1CarController.gd")
	var ai_script: GDScript = load("res://scripts/ai/AIDriver.gd")
	var car: CharacterBody3D = car_script.new()
	car.set("track_builder", tb)
	root.add_child(car)
	car.call("configure_from_team", {"stats": {"speed": 8, "downforce": 8, "tire_care": 7, "ers": 7}, "colors": {}}, {}, {"tc": true, "abs": true})
	car.call("set_controls_locked", false)
	car.global_transform = gate_xf * Transform3D(Basis.IDENTITY, Vector3(TrackBuilder.PIT_FAST_LANE_X, 0.1, 0.0))
	car.velocity = -car.global_transform.basis.z * 70.0
	car.set("pit_limiter_active", true)
	for _i: int in range(20):
		car._physics_process(0.05)
	_assert(car.velocity.length() <= 23.0, "Pit limiter clamps 70 m/s down to <= 23 m/s within 1.0s (got %.1f m/s)" % car.velocity.length())

	# Проверка зарядки ERS при отпускании газа (накат) и усиленной при торможении
	car.set("pit_limiter_active", false)
	car.set("ers_charge", 40.0)
	car.velocity = -car.global_transform.basis.z * 55.0
	for _i: int in range(10):
		car._physics_process(0.05)
	var coast_gain := float(car.get("ers_charge")) - 40.0
	car.set("ers_charge", 40.0)
	car.velocity = -car.global_transform.basis.z * 55.0
	Input.action_press("brake")
	for _i: int in range(10):
		car._physics_process(0.05)
	Input.action_release("brake")
	var brake_gain := float(car.get("ers_charge")) - 40.0
	_assert(coast_gain > 1.5 and brake_gain > coast_gain * 1.8, "Player ERS charges on coast (+%.1f) and stronger on brake (+%.1f)" % [coast_gain, brake_gain])

	# Проверка Казуал-режима (Вариант A: задержка Авто-DRS + гистерезис Auto-ERS + уступка ручному Pro)
	car.call("apply_assists_dict", {"tc": true, "abs": true, "casual_mode": true})
	car.set("ers_charge", 80.0)
	car.call("step_casual_systems_for_test", 0.20, true, 60.0, 1.0, 0.0, 0.0)
	var drs_early := bool(car.get("drs_active"))
	var ers_straight_on := bool(car.get("ers_active"))
	car.call("step_casual_systems_for_test", 0.25, true, 60.0, 1.0, 0.0, 0.0)
	var drs_after_delay := bool(car.get("drs_active"))
	car.set("ers_charge", 24.0)
	car.call("step_casual_systems_for_test", 0.05, true, 60.0, 1.0, 0.0, 0.0)
	var ers_off_low := not bool(car.get("ers_active"))
	var cas_m: Dictionary = car.call("compute_assist_multipliers", true, true, true)
	var pro_m: Dictionary = car.call("compute_assist_multipliers", true, true, false)
	_assert(
		(not drs_early)
		and drs_after_delay
		and ers_straight_on
		and ers_off_low
		and float(pro_m["top_speed_mult"]) > float(cas_m["top_speed_mult"]) + 0.03
		and float(pro_m["accel_mult"]) > float(cas_m["accel_mult"]) + 0.08,
		"Casual Mode (Option A) auto-engages DRS/ERS cleanly while keeping manual Pro faster"
	)
	car.free()

	# 2. Боты сбрасывают скорость перед шпильками на Фонтейне
	var tb_mon := TrackBuilder.new()
	root.add_child(tb_mon)
	tb_mon.build_from_track_id("fontaine")
	var bot1: Node3D = ai_script.new()
	bot1.set("track_builder", tb_mon)
	root.add_child(bot1)
	var sample_team := {"id": "liyue_jade", "stats": {"speed": 8, "downforce": 8}, "colors": {"primary": "#D97706"}}
	bot1.call("configure", "bot_1", "Bot 1", "B01", sample_team, false, "racer", "medium", 12)
	var min_cf := 1.0
	for k: int in range(100):
		min_cf = minf(min_cf, float(bot1.call("compute_corner_factor", float(k) / 100.0)))
	_assert(min_cf < 0.55, "AI slows down realistically in Fontaine hairpins (min corner_factor %.2f < 0.55)" % min_cf)

	# 3. Боты не проходят друг сквозь друга при совпадении координат
	var bot2: Node3D = ai_script.new()
	bot2.set("track_builder", tb_mon)
	root.add_child(bot2)
	bot2.call("configure", "bot_2", "Bot 2", "B02", sample_team, false, "racer", "hard", 12)
	bot1.set("progress", 0.30)
	bot1.set("lane_offset", 0.0)
	bot1.call("sync_transform_from_progress")
	bot2.set("progress", 0.30)
	bot2.set("lane_offset", 0.0)
	bot2.call("sync_transform_from_progress")
	ai_script.call("resolve_bot_overlaps", [bot1, bot2], tb_mon)
	var sep_dist := bot1.global_position.distance_to(bot2.global_position)
	_assert(sep_dist >= 1.85, "resolve_bot_overlaps separates overlapping bots (dist %.2fm >= 1.85m)" % sep_dist)

	# 4. Обязательный пит-стоп ИИ в сухой 12-круговой гонке
	var p_lap := int(bot1.get("planned_pit_lap"))
	_assert(p_lap >= 4 and p_lap <= 8, "AI medium strategy schedules mandatory pit lap (%d)" % p_lap)
	bot1.call("set_controls_locked", false)
	bot1.set("_launch_reaction_timer", 0.0)
	bot1.set("current_lap", p_lap)
	bot1.set("progress", 0.89)
	bot1.set("lane_offset", 4.0)
	bot1.set("current_speed", 45.0)
	bot1.call("sync_transform_from_progress")
	for _step: int in range(300):
		bot1.call("step_ai", 0.05, 0.0, false, Vector3(9999, 0, 9999), [bot1])
		if int(bot1.get("pit_stops_count")) >= 1:
			break
	var stops := int(bot1.get("pit_stops_count"))
	var ts_bot: TireSystem = bot1.get("tire_system")
	_assert(stops >= 1 and ts_bot.compound != "medium", "AI completes mandatory pit stop and switches compound (stops=%d, tyre=%s)" % [stops, ts_bot.compound])

	# 5. Жёсткий штраф темпа при 0% шин и разбитых крыльях/подвеске
	var ds_dmg := DamageSystem.new()
	ds_dmg.health["front_wing_left"] = 0.0
	ds_dmg.health["front_wing_right"] = 0.0
	ds_dmg.health["suspension"] = 0.0
	var dmg_mods := ds_dmg.get_physics_modifiers()
	_assert(float(dmg_mods["top_speed_mult"]) <= 0.75 and float(dmg_mods["downforce_mult"]) <= 0.35, "Broken wings+suspension cut top_speed (%.2f) and downforce (%.2f)" % [float(dmg_mods["top_speed_mult"]), float(dmg_mods["downforce_mult"])])
	ds_dmg.free()

	var ts_zero := TireSystem.new()
	ts_zero.reset("medium")
	ts_zero.wear = [0.0, 0.0, 0.0, 0.0]
	_assert(ts_zero.get_speed_multiplier() <= 0.75 and ts_zero.get_grip_multiplier(0.0) <= 0.35, "0%% tires cut speed_mult (%.2f) and grip (%.2f)" % [ts_zero.get_speed_multiplier(), ts_zero.get_grip_multiplier(0.0)])
	ts_zero.free()

	# 6. Боевой темп ИИ на сложности «ТУТУТУТУ» на Мондштадте
	var bot_fast: Node3D = ai_script.new()
	bot_fast.set("track_builder", tb)
	root.add_child(bot_fast)
	bot_fast.call("configure", "rb_fast", "Kinich", "KIN", {"id": "red_boar", "stats": {"speed": 9, "downforce": 9}, "colors": {"primary": "#1E293B"}}, false, "tutututu", "soft", 12)
	bot_fast.set("planned_pit_lap", 99)
	bot_fast.call("set_controls_locked", false)
	bot_fast.set("_launch_reaction_timer", 0.0)
	bot_fast.set("current_lap", 1)
	bot_fast.set("progress", 0.001)
	bot_fast.set("current_speed", 75.0)
	bot_fast.call("sync_transform_from_progress")
	var sim_lap_sec := 0.0
	for _s: int in range(900):
		bot_fast.call("step_ai", 0.05, 0.0, false, bot_fast.global_position, [bot_fast])
		sim_lap_sec += 0.05
		if int(bot_fast.get("current_lap")) >= 2:
			break
	_assert(sim_lap_sec >= 19.5 and sim_lap_sec <= 25.5, "AI 'tutututu' Mondstadt flying lap is competitive (%.2fs in [19.5, 25.5])" % sim_lap_sec)

	# 6b. Финишировавший бот едет круг остывания и отключает коллизию, не создавая стену на черте
	bot_fast.set("finished", false)
	bot_fast.set("_target_laps", 1)
	bot_fast.set("current_lap", 1)
	bot_fast.set("progress", 0.995)
	bot_fast.set("current_speed", 65.0)
	bot_fast.call("_set_collider_enabled", true)
	bot_fast.call("sync_transform_from_progress")
	for _c: int in range(6):
		bot_fast.call("step_ai", 0.05, 0.0, false, Vector3(9999, 0, 9999), [bot_fast])
	var fin_ok := bool(bot_fast.get("finished"))
	var fin_time := float(bot_fast.get("finish_time"))
	var fin_tprog := float(bot_fast.get("total_progress"))
	var start_prog := float(bot_fast.get("progress"))
	var col_node := bot_fast.get_node_or_null("AICollider") as CollisionObject3D
	var col_disabled := col_node == null or col_node.collision_layer == 0
	for _c: int in range(40):
		bot_fast.call("step_ai", 0.05, 0.0, false, Vector3(9999, 0, 9999), [bot_fast])
	var moved_m := fposmod(float(bot_fast.get("progress")) - start_prog, 1.0) * tb.get_track_length()
	var metrics_frozen := is_equal_approx(float(bot_fast.get("finish_time")), fin_time) and is_equal_approx(float(bot_fast.get("total_progress")), fin_tprog)
	_assert(fin_ok and col_disabled and moved_m >= 40.0 and metrics_frozen, "Finished AI disables collider & drives cooldown lap past finish line (moved %.1fm)" % moved_m)
	bot_fast.free()

	# 7. Реальное применение штрафа +15с на финише против недоехавшего близкого бота
	var race_script: GDScript = load("res://scenes/race/RaceScene.gd")
	var live_mock: Array[Dictionary] = [
		{"driver_id": "p", "name": "Yurio", "is_player": true, "finished": true, "finish_time": 315.0, "total_progress": 12.01, "best_lap": 25.5, "penalties_sec": 15},
		{"driver_id": "b", "name": "Kinich", "is_player": false, "finished": false, "finish_time": 0.0, "total_progress": 11.80, "best_lap": 25.0, "penalties_sec": 0},
	]
	var classified: Array = race_script.call("_build_final_classification", live_mock, 300.0, 12, 26.0)
	_assert(classified.size() == 2 and not bool((classified[0] as Dictionary)["is_player"]) and bool((classified[1] as Dictionary)["is_player"]), "Finish classification applies +15s penalty (bot overtakes penalized player)")

	# 8. Очередь в боксы (double-stacking)
	var mon_len := tb.get_track_length()
	var liyue_t := tb.get_team_pit_t("liyue_jade")
	var bot_q: Node3D = ai_script.new()
	bot_q.set("track_builder", tb)
	root.add_child(bot_q)
	bot_q.call("configure", "q_bot", "Zhongli", "ZHO", sample_team, true, "racer", "medium", 12)
	bot_q.call("set_controls_locked", false)
	bot_q.set("_launch_reaction_timer", 0.0)
	bot_q.set("current_lap", 6)
	bot_q.set("pit_requested", true)
	bot_q.set("progress", fposmod(liyue_t - 8.0 / mon_len, 1.0))
	bot_q.set("lane_offset", 18.0)
	bot_q.set("current_speed", 18.0)
	bot_q.call("sync_transform_from_progress")
	var occupied_state := {"in_pit_stop": true, "team_id": "liyue_jade", "on_pit_lane": true, "progress": liyue_t, "lane_offset": TrackBuilder.PIT_BOX_X}
	for _i: int in range(25):
		bot_q.call("step_ai", 0.05, 0.0, false, Vector3(9999, 0, 9999), [bot_q], occupied_state)
	_assert(bool(bot_q.get("waiting_in_pit_queue")) and not bool(bot_q.get("in_pit_stop")) and float(bot_q.get("current_speed")) <= 1.0, "Teammate bot queues outside occupied pit box")

	# 9. Уступление дороги при выезде из бокса в Fast Lane
	bot_q.set("pit_requested", false)
	bot_q.set("waiting_in_pit_queue", false)
	bot_q.set("yielding_pit_release", true)
	bot_q.set("_yield_wait_timer", 0.0)
	bot_q.set("progress", liyue_t)
	bot_q.set("lane_offset", TrackBuilder.PIT_BOX_X)
	bot_q.call("sync_transform_from_progress")
	var fast_traffic := {"in_pit_stop": false, "team_id": "red_boar", "on_pit_lane": true, "progress": fposmod(liyue_t - 5.0 / mon_len, 1.0), "lane_offset": TrackBuilder.PIT_FAST_LANE_X}
	for _i: int in range(10):
		bot_q.call("step_ai", 0.05, 0.0, false, Vector3(9999, 0, 9999), [bot_q], fast_traffic)
	var stayed_yielding := bool(bot_q.get("yielding_pit_release")) and float(bot_q.get("lane_offset")) > 16.0 and float(bot_q.get("current_speed")) == 0.0
	var clear_traffic := {"in_pit_stop": false, "team_id": "red_boar", "on_pit_lane": false, "progress": 0.4, "lane_offset": 0.0}
	bot_q.call("step_ai", 0.05, 0.0, false, Vector3(9999, 0, 9999), [bot_q], clear_traffic)
	_assert(stayed_yielding and not bool(bot_q.get("yielding_pit_release")), "Bot yields on pit release for Fast Lane traffic then exits when clear")
	bot_q.free()

	# 10. Логичный F1-уворот на трассе и зарядка ERS у ботов
	var bot_ev: Node3D = ai_script.new()
	var bot_slow: Node3D = ai_script.new()
	bot_ev.set("track_builder", tb)
	bot_slow.set("track_builder", tb)
	root.add_child(bot_ev)
	root.add_child(bot_slow)
	bot_ev.call("configure", "ev1", "Evader", "EVA", sample_team, false, "racer", "medium", 12)
	bot_slow.call("configure", "ev2", "Slow", "SLO", sample_team, false, "racer", "hard", 12)
	bot_ev.call("set_controls_locked", false)
	bot_ev.set("_launch_reaction_timer", 0.0)
	bot_ev.set("current_lap", 2)
	bot_ev.set("progress", 0.25)
	bot_ev.set("lane_offset", 0.0)
	bot_ev.set("current_speed", 70.0)
	bot_ev.set("ers_charge", 35.0)
	bot_ev.call("sync_transform_from_progress")
	bot_slow.call("set_controls_locked", false)
	bot_slow.set("current_lap", 2)
	bot_slow.set("progress", fposmod(0.25 + 14.0 / mon_len, 1.0))
	bot_slow.set("lane_offset", 0.0)
	bot_slow.set("current_speed", 30.0)
	bot_slow.call("sync_transform_from_progress")
	bot_ev.call("step_ai", 0.05, 0.0, false, Vector3(9999, 0, 9999), [bot_ev, bot_slow], clear_traffic)
	_assert(absf(float(bot_ev.get("target_lane_offset"))) >= 2.5, "AI takes F1 evasive line around slower car ahead (target_lane=%.2f)" % float(bot_ev.get("target_lane_offset")))

	bot_ev.set("progress", 0.18)
	bot_ev.set("lane_offset", 0.0)
	bot_ev.set("current_speed", 110.0)
	bot_ev.set("ers_charge", 35.0)
	bot_ev.call("sync_transform_from_progress")
	for _i: int in range(6):
		bot_ev.call("step_ai", 0.05, 0.0, false, Vector3(9999, 0, 9999), [bot_ev], clear_traffic)
	_assert(float(bot_ev.get("ers_charge")) > 35.0, "AI recharges ERS when braking/lifting into corner (ers=%.1f)" % float(bot_ev.get("ers_charge")))

	# 11. Судейская система (StewardSystem): удар сзади ботом, брейк-чек, подрезка, дайвбомба, боковой удар, 50/50
	var stew_script: GDScript = load("res://scripts/physics/StewardSystem.gd")
	var ctx_straight := {"track_len": mon_len, "half_road": 8.0, "curvature": 0.01, "inner_side": 0.0, "is_corner": false}
	var ctx_corner := {"track_len": mon_len, "half_road": 8.0, "curvature": 0.25, "inner_side": -1.0, "is_corner": true}

	# 11a. Бот врезается в игрока сзади на торможении в поворот -> виноват бот ("b"), не игрок ("a")
	var v_rear: Dictionary = stew_script.call(
		"evaluate_incident",
		{"progress": 0.25 + 3.2 / mon_len, "lane_offset": 0.0, "lat_vel": 0.0, "fwd_speed": 35.0, "brake_val": 0.8, "braking": true},
		{"progress": 0.25, "lane_offset": 0.0, "lat_vel": 0.0, "fwd_speed": 66.0, "brake_val": 0.0, "braking": false},
		ctx_corner
	)
	_assert(str(v_rear["culprit"]) == "b", "Steward blames rear-ending bot instead of player ahead")

	# 11b. Брейк-чек на прямой -> виноват впереди идущий ("a")
	var v_bc: Dictionary = stew_script.call(
		"evaluate_incident",
		{"progress": 0.05 + 3.5 / mon_len, "lane_offset": 0.0, "lat_vel": 0.0, "fwd_speed": 25.0, "brake_val": 0.9, "braking": true},
		{"progress": 0.05, "lane_offset": 0.0, "lat_vel": 0.0, "fwd_speed": 72.0, "brake_val": 0.0, "braking": false},
		ctx_straight
	)
	_assert(str(v_bc["culprit"]) == "a" and "Брейк-чек" in str(v_bc["reason"]), "Steward detects straight brake-check")

	# 11c. Подрезка на апексе внешней машиной ("b") и дайвбомба внутренней ("a")
	var v_cut: Dictionary = stew_script.call(
		"evaluate_incident",
		{"progress": 0.25, "lane_offset": -6.2, "lat_vel": 0.0, "fwd_speed": 45.0, "brake_val": 0.3, "braking": false},
		{"progress": 0.25, "lane_offset": -4.2, "lat_vel": -3.2, "fwd_speed": 46.0, "brake_val": 0.2, "braking": false},
		ctx_corner
	)
	_assert(str(v_cut["culprit"]) == "b" and "Подрезка" in str(v_cut["reason"]), "Steward detects apex cut-in by outer car")

	var v_dive: Dictionary = stew_script.call(
		"evaluate_incident",
		{"progress": 0.25 - 2.2 / mon_len, "lane_offset": -4.0, "lat_vel": 0.0, "fwd_speed": 64.0, "brake_val": 0.0, "braking": false},
		{"progress": 0.25, "lane_offset": -1.5, "lat_vel": -0.5, "fwd_speed": 42.0, "brake_val": 0.4, "braking": false},
		ctx_corner
	)
	_assert(str(v_dive["culprit"]) == "a" and "дайвбомба" in str(v_dive["reason"]), "Steward detects corner divebomb")

	# 11d. Боковой удар (движение + место уворота) и гоночный инцидент 50/50
	var v_side: Dictionary = stew_script.call(
		"evaluate_incident",
		{"progress": 0.10, "lane_offset": -2.0, "lat_vel": 3.5, "fwd_speed": 65.0, "brake_val": 0.0, "braking": false},
		{"progress": 0.10, "lane_offset": 0.0, "lat_vel": 0.0, "fwd_speed": 65.0, "brake_val": 0.0, "braking": false},
		ctx_straight
	)
	_assert(str(v_side["culprit"]) == "a", "Steward blames car swerving laterally into rival with room")

	var v_5050: Dictionary = stew_script.call(
		"evaluate_incident",
		{"progress": 0.10, "lane_offset": -1.0, "lat_vel": 0.5, "fwd_speed": 65.0, "brake_val": 0.0, "braking": false},
		{"progress": 0.10, "lane_offset": 1.0, "lat_vel": -0.5, "fwd_speed": 65.0, "brake_val": 0.0, "braking": false},
		ctx_straight
	)
	_assert(str(v_5050["culprit"]) == "none", "Steward treats symmetric light touch as racing incident")

	# 12. Столкновение ботов -> урон, штраф виновному и экстренный пит-стоп на ремонт крыла (+4с)
	bot_ev.set("total_race_time", 12.0)
	bot_ev.set("penalties_sec", 0)
	bot_ev.set("contact_warnings", 0)
	bot_ev.set("_last_contact_ms", -10000)
	bot_ev.set("progress", 0.05)
	bot_ev.set("lane_offset", 0.0)
	bot_ev.set("current_speed", 75.0)
	bot_ev.set("is_braking_hard", false)
	bot_ev.call("sync_transform_from_progress")

	bot_slow.set("total_race_time", 12.0)
	bot_slow.set("penalties_sec", 0)
	bot_slow.set("contact_warnings", 0)
	bot_slow.set("_last_contact_ms", -10000)
	bot_slow.set("progress", 0.05 + 3.2 / mon_len)
	bot_slow.set("lane_offset", 0.0)
	bot_slow.set("current_speed", 45.0)
	bot_slow.set("is_braking_hard", false)
	bot_slow.call("sync_transform_from_progress")

	var ds_ev: DamageSystem = bot_ev.get("damage_system")
	var ds_sl: DamageSystem = bot_slow.get("damage_system")
	ds_ev.reset_all()
	ds_sl.reset_all()
	var bot_incs: Array = ai_script.call("resolve_bot_overlaps", [bot_ev, bot_slow], tb)
	_assert(bot_incs.size() == 1 and int(bot_ev.get("penalties_sec")) == 5 and ds_ev.get_hp("front_wing_left") < 100.0 and ds_sl.get_hp("rear_wing") < 100.0, "Bot-vs-bot crash applies damage to both and +5s penalty to culprit")

	ds_ev.health["front_wing_left"] = 10.0
	bot_ev.set("current_lap", 2)
	bot_ev.set("pit_requested", false)
	bot_ev.set("pit_repair_wings", false)
	bot_ev.call("step_ai", 0.05, 0.0, false, Vector3(9999, 0, 9999), [bot_ev], clear_traffic)
	_assert(bool(bot_ev.get("pit_requested")) and bool(bot_ev.get("pit_repair_wings")), "Critical wing damage triggers AI emergency pit stop with repair")

	bot_ev.free()
	bot_slow.free()

	bot1.free()
	bot2.free()
	tb_mon.free()
	tb.free()


func _test_dialogues_json() -> void:
	var dialogue_ids: Array[String] = ["prologue"]
	for r: int in range(1, 10):
		dialogue_ids.append("round_%02d_pre" % r)
		dialogue_ids.append("round_%02d_post" % r)

	var branch_keys: Array[String] = [
		"node", "true_node", "false_node",
		"podium", "points", "outside",
		"champion", "midfield", "chaos",
		"zero", "low", "high", "default",
	]

	for d_id: String in dialogue_ids:
		var d: Variant = _read_json("res://data/dialogues/%s.json" % d_id)
		_assert(d is Dictionary and (d as Dictionary).has("nodes"), "Dialogue %s.json has 'nodes'" % d_id)
		if not (d is Dictionary):
			continue
		var nodes: Dictionary = (d as Dictionary)["nodes"]
		_assert(nodes.has("start") and (nodes["start"] as Array).size() > 0, "Dialogue %s.json has non-empty 'start' node" % d_id)

		var missing_targets: Array[String] = []
		for node_name: Variant in nodes.keys():
			var steps: Variant = nodes[node_name]
			if not (steps is Array):
				continue
			for step_v: Variant in (steps as Array):
				if not (step_v is Dictionary):
					continue
				var step: Dictionary = step_v
				for k: String in branch_keys:
					var target := str(step.get(k, ""))
					if target != "" and not nodes.has(target):
						missing_targets.append("%s->%s(%s)" % [str(node_name), target, k])
				var cases_v: Variant = step.get("cases", null)
				if cases_v is Dictionary:
					for c_key: Variant in (cases_v as Dictionary).keys():
						var c_target := str((cases_v as Dictionary)[c_key])
						if c_target != "" and not nodes.has(c_target):
							missing_targets.append("%s->%s(case:%s)" % [str(node_name), c_target, str(c_key)])
				var opts_v: Variant = step.get("options", null)
				if opts_v is Array:
					for opt_v: Variant in (opts_v as Array):
						if opt_v is Dictionary:
							var o_target := str((opt_v as Dictionary).get("next_node", ""))
							if o_target != "" and not nodes.has(o_target):
								missing_targets.append("%s->%s(choice)" % [str(node_name), o_target])
		_assert(missing_targets.is_empty(), "Dialogue %s.json has valid node links (missing: %s)" % [d_id, str(missing_targets)])


func _test_season_weekend_flow() -> void:
	var sm: Node = root.get_node("SeasonManager")
	var gs: Node = root.get_node("GameState")
	if sm == null or gs == null:
		_assert(false, "SeasonManager and GameState present")
		return
	sm.call("start_new_season")
	gs.set("development_points", 0)
	gs.set("chocolate_debt", 0)
	gs.set("difficulty", "racer")

	var targets: Dictionary = sm.call("get_practice_targets")
	var silver_lap := float(targets.get("silver", 30.0)) - 0.1
	var gold_lap := float(targets.get("gold", 27.0)) - 0.1
	var p_silv: Dictionary = sm.call("apply_practice_time", silver_lap)
	_assert(int(p_silv.get("points", 0)) == 2 and int(gs.get("development_points")) == 2, "Practice Silver awards +2 dev points")
	var p_gold: Dictionary = sm.call("apply_practice_time", gold_lap)
	_assert(int(p_gold.get("points", 0)) == 1 and int(gs.get("development_points")) == 3, "Upgrading practice to Gold awards +1 delta (total 3, no farming)")
	var p_repeat: Dictionary = sm.call("apply_practice_time", gold_lap - 0.3)
	_assert(int(p_repeat.get("points", 0)) == 0 and int(gs.get("development_points")) == 3, "Repeating Gold practice awards +0 extra points")
	_assert(int(gs.get("chocolate_debt")) == 0, "Free practice retries keep chocolate_debt at 0")

	var sim_res: Dictionary = sm.call("simulate_practice")
	_assert(int(sim_res.get("points", 0)) == 0 and bool(sm.get("practice_done")), "simulate_practice respects awarded points & marks practice_done")

	var mon_ref := float(sm.call("get_reference_lap_sec", "mondstadt"))
	var fon_ref := float(sm.call("get_reference_lap_sec", "fontaine"))
	_assert(mon_ref > 15.0 and fon_ref > 15.0 and absf(mon_ref - fon_ref) > 0.2, "Real AIDriver sim ref laps valid (mondstadt=%.2fs, fontaine=%.2fs)" % [mon_ref, fon_ref])

	var q1_res: Dictionary = sm.call("evaluate_qualifying", "q1", mon_ref - 1.5)
	_assert(bool(q1_res.get("simulated_bots", false)), "Q1 marks simulated_bots=true")
	_assert(bool(q1_res.get("advanced_to_q2", false)), "Fast Q1 lap (%.2fs) advances to Q2" % (mon_ref - 1.5))
	var q1_table: Array = q1_res.get("table", [])
	if q1_table.size() >= 10:
		var spread := float((q1_table[9] as Dictionary)["lap_sec"]) - float((q1_table[0] as Dictionary)["lap_sec"])
		_assert(spread < 3.5, "Q1 simulated field spread P1..P10 is realistic (< 3.5s, got %.2fs)" % spread)
	var q2_res: Dictionary = sm.call("evaluate_qualifying", "q2", mon_ref - 1.8)
	_assert(int(q2_res.get("player_pos", 99)) >= 1 and int(q2_res.get("player_pos", 99)) <= 6, "Q2 places player in top 6")
	var grid_full: Array = sm.get("qualifying_grid")
	_assert(grid_full.size() == 10, "Q2 preserves full 10-car qualifying_grid (got %d)" % grid_full.size())

	# Проверка чувствительности симуляции квалы к сложности (tutututu быстрее rookie)
	gs.set("difficulty", "rookie")
	var rookie_q: Dictionary = sm.call("evaluate_qualifying", "q1", 25.2)
	gs.set("difficulty", "tutututu")
	var tutu_q: Dictionary = sm.call("evaluate_qualifying", "q1", 25.2)
	var rookie_ai_sum := 0.0
	var tutu_ai_sum := 0.0
	for r: Variant in rookie_q.get("table", []):
		if r is Dictionary and not bool((r as Dictionary).get("is_player", false)):
			rookie_ai_sum += float((r as Dictionary).get("lap_sec", 0.0))
	for r: Variant in tutu_q.get("table", []):
		if r is Dictionary and not bool((r as Dictionary).get("is_player", false)):
			tutu_ai_sum += float((r as Dictionary).get("lap_sec", 0.0))
	_assert(tutu_ai_sum < rookie_ai_sum - 5.0, "Simulated Q1 bots are faster on tutututu (sum=%.2fs) than rookie (sum=%.2fs)" % [tutu_ai_sum, rookie_ai_sum])
	gs.set("difficulty", "racer")

	# Проверка season_rank и новых ВН-шагов (grant_upgrade, {teammate_name}, {season_rank})
	gs.set("selected_team_id", "barbatos_williams")
	sm.set("round_results", [{"round": 0}])
	var dp: Dictionary = sm.get("driver_points")
	dp["barbatos_williams_player"] = 25
	dp["red_boar_lead"] = 18
	_assert(int(sm.call("get_player_season_rank")) == 1, "Season rank is P1 when player leads driver_points")
	dp["red_boar_lead"] = 43
	_assert(int(sm.call("get_player_season_rank")) == 2, "Season rank drops to P2 when rival leads driver_points")

	var vn_packed: PackedScene = load("res://scenes/vn/VNScene.tscn")
	if vn_packed != null:
		var vn := vn_packed.instantiate()
		root.add_child(vn)
		var upg: Dictionary = gs.get("car_upgrades")
		var ers_before := int(upg.get("ers_capacity", 0))
		vn.set("_steps", [
			{"type": "grant_upgrade", "stat": "ers_capacity", "amount": 1, "once_flag": "_test_ers_once"},
			{"type": "grant_upgrade", "stat": "ers_capacity", "amount": 1, "once_flag": "_test_ers_once"},
			{"type": "say", "speaker": "Test", "text": "ok"},
		])
		vn.set("_step_idx", 0)
		vn.call("_run_until_wait")
		_assert(int(upg.get("ers_capacity", 0)) == mini(5, ers_before + 1), "VN grant_upgrade increments ers_capacity once without double-grant")
		var formatted := str(vn.call("_format_text", "{teammate_name} #{season_rank}"))
		_assert(formatted == "Дилюк #2", "VN formats lead_driver as {teammate_name} and {season_rank} (got '%s')" % formatted)
		root.remove_child(vn)
		vn.free()

	for bg_name: String in [
		"menu_key_art.png",
		"paddock_day.png",
		"garage_pitwall.png",
		"podium_ceremony.png",
		"track_mondstadt.png",
		"steward_office.png",
	]:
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
	var gs_assists: Dictionary = gs.get("assists")
	var prev_casual := bool(gs_assists.get("casual_mode", false))
	gs_assists["casual_mode"] = true
	_assert(bool(save_mgr.call("save_settings", tmp_set)), "SaveManager writes settings file")
	audio_mgr.set("music_volume", 0.9)
	gs.set("text_speed", 3)
	gs_assists["casual_mode"] = false
	_assert(bool(save_mgr.call("load_settings", tmp_set)), "SaveManager loads settings file")
	_assert(absf(float(audio_mgr.get("music_volume")) - 0.35) < 0.01, "Settings restores music_volume")
	_assert(int(gs.get("text_speed")) == 1 and bool((gs.get("assists") as Dictionary).get("casual_mode", false)), "Settings restores text_speed and casual_mode")
	gs_assists["casual_mode"] = prev_casual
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
	gs.set("chocolate_log", ["Переигровка в Мондштадте", "Срезка в Баку", "Штраф в Сузуке"])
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
	gs.set("chocolate_log", [])
	gs.set("story_flags", {})
	upg["speed"] = 0
	sm.set("current_round", 0)
	sm.set("weekend_phase", "vn_pre")
	sm.set("qualifying_grid", [])

	var loaded := bool(save_mgr.call("load_profile", tmp_path))
	_assert(loaded, "SaveManager loads save file cleanly")
	_assert(str(gs.get("selected_team_id")) == "liyue_jade", "SaveManager restores selected_team_id")
	_assert(int(gs.get("chocolate_debt")) == 3, "SaveManager restores chocolate_debt")
	var log_after: Array = gs.get("chocolate_log")
	_assert(log_after.size() == 3 and str(log_after[1]) == "Срезка в Баку", "SaveManager restores chocolate_log")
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
		"res://scenes/multiplayer/MultiplayerLobby.tscn",
		"res://scenes/vn/VNScene.tscn",
		"res://scenes/weekend/WeekendHub.tscn",
		"res://scenes/race/RaceScene.tscn",
		"res://scenes/finale/SeasonFinale.tscn",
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

	var ts_packed := load("res://scenes/menu/TeamSelect.tscn") as PackedScene
	if ts_packed != null:
		var prev_team := str(root.get_node("GameState").get("selected_team_id"))
		var ts_inst := ts_packed.instantiate() as Control
		root.add_child(ts_inst)
		var holders: Variant = ts_inst.get("_car_holders")
		_assert(holders is Array and (holders as Array).size() == 9, "TeamSelect builds 3D car drum with 9 F1 cars")
		ts_inst.call("_step_team", 1)
		ts_inst.call("_process", 0.1)
		_assert(str(ts_inst.get("_current_bg_path")).begins_with("res://assets/2d/backgrounds/track_"), "TeamSelect switches regional track backdrop dynamically")
		root.remove_child(ts_inst)
		ts_inst.free()
		root.get_node("GameState").set("selected_team_id", prev_team)


func _test_cutscenes_and_finale() -> void:
	var dir_script := load("res://scripts/cutscenes/RaceCutsceneDirector.gd") as GDScript
	var fin_script := load("res://scenes/finale/SeasonFinale.gd") as GDScript
	_assert(dir_script != null and fin_script != null, "RaceCutsceneDirector.gd & SeasonFinale.gd load cleanly")
	if dir_script == null or fin_script == null:
		return

	var director: Node3D = dir_script.new()
	var dummy_car := Node3D.new()
	var ret_cam := Camera3D.new()
	root.add_child(director)
	root.add_child(dummy_car)
	root.add_child(ret_cam)

	var finished_ids: Array[String] = []
	director.cutscene_finished.connect(func(cid: String) -> void:
		finished_ids.append(cid)
	)

	director.call("play_start_grid", dummy_car, Transform3D.IDENTITY, "МОНДШТАДТ", "Стартовая решётка", ret_cam)
	var ap: AnimationPlayer = director.get("anim_player") as AnimationPlayer
	_assert(str(director.get("active_cutscene")) == "start_grid" and ap != null and ap.has_animation("start_grid"), "Start grid cutscene builds AnimationPlayer track cleanly")
	if ap != null and ap.has_animation("start_grid"):
		_assert(ap.get_animation("start_grid").length >= 4.0, "Start grid animation duration ~5s (%.1fs)" % ap.get_animation("start_grid").length)

	director.call("skip_cutscene")
	_assert(str(director.get("active_cutscene")) == "" and finished_ids.has("start_grid"), "Skipping start_grid emits cutscene_finished and clears state")

	director.call("play_pit_stop", dummy_car, 3.0, ret_cam)
	_assert(str(director.get("active_cutscene")) == "pit_stop" and ap != null and ap.has_animation("pit_stop"), "Pit-stop cutscene builds orbit animation cleanly")
	director.call("stop_cutscene", false)

	var top3_sample: Array[Dictionary] = [
		{"team_id": "red_boar", "name": "Кинич"},
		{"team_id": "liyue_jade", "name": "Чжун Ли"},
		{"team_id": "barbatos_williams", "name": "Юрио"},
	]
	director.call(
		"play_podium_top3",
		top3_sample,
		Vector3(0.0, 200.0, 0.0),
		"ПОДИУМ",
		"Топ-3",
		ret_cam,
		false
	)
	var stage: Node = director.get("_podium_stage") as Node
	var has_3_cars := stage != null and stage.get_node_or_null("PodiumCar_P1") != null and stage.get_node_or_null("PodiumCar_P2") != null and stage.get_node_or_null("PodiumCar_P3") != null
	_assert(has_3_cars, "Podium Top-3 cutscene spawns all 3 liveried F1 cars")
	var p1_base := stage.get_node_or_null("PodiumBase_P1") as MeshInstance3D if stage != null else null
	var p1_trim := stage.get_node_or_null("PodiumTrim_P1") as MeshInstance3D if stage != null else null
	var p1_car := stage.get_node_or_null("PodiumCar_P1") as Node3D if stage != null else null
	var no_z_fight := p1_base != null and p1_trim != null and p1_car != null and (p1_base.position.y + (p1_base.mesh as BoxMesh).size.y * 0.5) <= (p1_trim.position.y - (p1_trim.mesh as BoxMesh).size.y * 0.5 + 0.001) and p1_car.position.y > (p1_trim.position.y + (p1_trim.mesh as BoxMesh).size.y * 0.5)
	_assert(no_z_fight, "Podium P1 base, trim, and car are strictly separated without Z-fighting")
	director.call("stop_cutscene", false)
	director.call("clear_podium_stage")

	root.remove_child(ret_cam)
	root.remove_child(dummy_car)
	root.remove_child(director)
	ret_cam.free()
	dummy_car.free()
	director.free()

	var sm: Node = root.get_node("SeasonManager")
	if sm != null:
		var drv_table: Array = sm.call("get_driver_standings")
		var con_table: Array = sm.call("get_constructor_standings")
		_assert(drv_table.size() == 10, "SeasonManager driver standings contain 10 drivers (got %d)" % drv_table.size())
		_assert(con_table.size() == 9, "SeasonManager constructor standings contain 9 teams (got %d)" % con_table.size())
		if drv_table.size() >= 2:
			_assert(int((drv_table[0] as Dictionary)["points"]) >= int((drv_table[1] as Dictionary)["points"]), "Driver standings sorted descending")

	var rec_0 := str(fin_script.call("build_chocolate_receipt_text", "Юрио", "Barbatos Williams GP", 0, []))
	var rec_2 := str(fin_script.call("build_chocolate_receipt_text", "Юрио", "Barbatos Williams GP", 2, ["Q1 в Баку", "Гонка в Монако"]))
	var rec_5 := str(fin_script.call("build_chocolate_receipt_text", "Юрио", "Barbatos Williams GP", 5, ["Этап 1", "Этап 2"]))
	_assert("0 шок." in rec_0 and "подарочная плитка" in rec_0.to_lower(), "Chocolate receipt formats 0 debt properly")
	_assert("2 шок." in rec_2 and "Q1 в Баку" in rec_2 and "Гонка в Монако" in rec_2, "Chocolate receipt lists itemized restart reasons")
	_assert("5 шок." in rec_5 and "5." in rec_5, "Chocolate receipt pads missing log lines up to exact debt")


func _test_phase_4d_visuals_and_hitboxes() -> void:
	var race_script := load("res://scenes/race/RaceScene.gd") as GDScript
	var car_script := load("res://scripts/physics/F1CarController.gd") as GDScript
	var ai_script := load("res://scripts/ai/AIDriver.gd") as GDScript
	var vis_script := load("res://scripts/physics/F1CarVisual.gd") as GDScript
	_assert(race_script != null and car_script != null and ai_script != null and vis_script != null, "Phase 4D scripts load cleanly")
	if race_script == null or car_script == null or ai_script == null or vis_script == null:
		return

	# 1. Точные хитбоксы боксов столкновений и проверка перекрытия колесо-в-колесо
	_assert(not bool(race_script.call("is_car_box_overlap", 0.0, 2.2)), "Side-by-side cars at 2.2m lateral gap do NOT trigger phantom overlap")
	_assert(bool(race_script.call("is_car_box_overlap", 1.5, 1.2)), "Real car box overlap at (1.5m fwd, 1.2m lat) is detected")

	var player_car: Node3D = car_script.new()
	var bot_car: Node3D = ai_script.new()
	root.add_child(player_car)
	root.add_child(bot_car)

	var p_box_ok := false
	for ch: Node in player_car.get_children():
		if ch is CollisionShape3D and (ch as CollisionShape3D).shape is BoxShape3D:
			var sz := ((ch as CollisionShape3D).shape as BoxShape3D).size
			if sz.x <= 1.65 and sz.z <= 4.35:
				p_box_ok = true
	var a_box_ok := false
	var ai_col := bot_car.get_node_or_null("AICollider")
	if ai_col != null:
		for ch: Node in ai_col.get_children():
			if ch is CollisionShape3D and (ch as CollisionShape3D).shape is BoxShape3D:
				var sz := ((ch as CollisionShape3D).shape as BoxShape3D).size
				if sz.x <= 1.65 and sz.z <= 4.35:
					a_box_ok = true
	_assert(p_box_ok and a_box_ok, "Player & AI collision boxes tightened (width <= 1.65m, length <= 4.35m)")

	root.remove_child(bot_car)
	root.remove_child(player_car)
	bot_car.free()
	player_car.free()

	# 2. Высокополигональный болид и цветовые кольца шин Pirelli
	var vis: Node3D = vis_script.new()
	root.add_child(vis)
	var parts_ok := (
		vis.get_node_or_null("Monocoque") != null
		and vis.get_node_or_null("Halo") != null
		and vis.get_node_or_null("Helmet") != null
		and vis.get_node_or_null("Diffuser") != null
		and vis.get_node_or_null("WheelPivot_0/WheelHub_0/TireRing") != null
	)
	_assert(parts_ok, "F1CarVisual spawns sculpted Monocoque, Halo, Helmet, Diffuser, and TireRing")
	vis.call("set_tire_compound", "inter")
	var ring_mat := vis.get("_tire_ring_mat") as StandardMaterial3D
	_assert(ring_mat != null and ring_mat.albedo_color.is_equal_approx(Color("#22C55E")), "TireRing updates compound color to green for Inter")
	root.remove_child(vis)
	vis.free()

	# 3. Процедурный асфальт PBR, MultiMesh-толпа зрителей и 2-этажные VIP-боксы
	var tb := TrackBuilder.new()
	root.add_child(tb)
	tb.build_from_track_id("mondstadt")
	var road_mi := tb.get_node_or_null("GeneratedTrack/RoadMesh") as MeshInstance3D
	var road_mat := road_mi.material_override as StandardMaterial3D if road_mi != null else null
	_assert(road_mat != null and road_mat.albedo_texture != null, "TrackBuilder RoadMesh has procedural PBR albedo_texture")
	var crowd := tb.get_node_or_null("GeneratedTrack/BiomeScenery/MainGrandstand/SpectatorCrowd")
	_assert(crowd is MultiMeshInstance3D, "MainGrandstand contains MultiMeshInstance3D SpectatorCrowd")
	var vip_win := tb.get_node_or_null("GeneratedTrack/PitGarage_barbatos_williams/VIPWindows")
	_assert(vip_win != null, "PitGarage has 2nd-floor VIPWindows")
	root.remove_child(tb)
	tb.free()

	# 4. Синтезированный / многослойный пакет F1 SFX
	_assert(FileAccess.file_exists("res://assets/shaders/glass_blur.gdshader"), "Glass blur shader exists")
	for font_name: String in [
		"Manrope-Light.ttf",
		"Manrope-Regular.ttf",
		"Manrope-SemiBold.ttf",
		"Manrope-Bold.ttf",
		"Exo2-SemiBold.ttf",
		"Exo2-Bold.ttf",
		"JetBrainsMono-Medium.ttf",
		"JetBrainsMono-Bold.ttf",
	]:
		_assert(FileAccess.file_exists("res://assets/fonts/%s" % font_name), "Modern Cyrillic font exists: %s" % font_name)

	for icon_name: String in [
		"play", "settings", "users", "trophy", "wrench", "save", "wifi", "copy", "check", "x", "log-out", "sparkles", "arrow-left", "arrow-right", "chevron-right"
	]:
		var ic_path := "res://assets/2d/ui/icons/%s.svg" % icon_name
		_assert(FileAccess.file_exists(ic_path), "Lucide SVG icon exists: %s" % icon_name)

	for logo_tid: String in [
		"barbatos_williams", "liyue_jade", "narukami_electro", "akademiya_green",
		"deshret_papaya", "fontaine_arrows", "red_boar", "fatui_haas", "nodkrai_gp"
	]:
		var lg_path := "res://assets/2d/logos/%s.png" % logo_tid
		_assert(FileAccess.file_exists(lg_path), "Team logo PNG exists: %s" % logo_tid)
	_assert(GenshinTheme.get_team_logo("barbatos_williams") != null, "GenshinTheme.get_team_logo loads team emblem cleanly")

	for bg_tid: String in [
		"mondstadt", "liyue", "inazuma", "sumeru_forest", "sumeru_desert",
		"fontaine", "natlan", "nodkrai", "snezhnaya"
	]:
		_assert(FileAccess.file_exists("res://assets/2d/backgrounds/track_%s.png" % bg_tid), "Track background PNG exists: track_%s" % bg_tid)

	for p0_cid: String in ["yurio", "ningguang", "varka", "furina", "neuvillette", "zhongli"]:
		for emo: String in ["neutral", "happy", "tense"]:
			_assert(FileAccess.file_exists("res://assets/2d/portraits/%s/%s.png" % [p0_cid, emo]), "P0 portrait exists: %s/%s" % [p0_cid, emo])

	for p1_pair: Array in [
		["nahida", "neutral"], ["alhaitham", "neutral"], ["kaveh", "tense"],
		["cyno", "neutral"], ["tighnari", "tense"], ["mavuika", "happy"],
		["kinich", "tense"], ["tartaglia", "happy"], ["pantalone", "tense"],
		["venti", "happy"], ["diluc", "tense"], ["kaeya", "happy"],
		["wriothesley", "happy"], ["raiden", "neutral"], ["ayato", "happy"],
		["yaemiko", "happy"], ["shamachurl", "neutral"],
	]:
		_assert(FileAccess.file_exists("res://assets/2d/portraits/%s/%s.png" % [p1_pair[0], p1_pair[1]]), "P1 portrait exists: %s/%s" % [p1_pair[0], p1_pair[1]])

	for sfx_name: String in [
		"engine_idle.wav",
		"engine_mid.wav",
		"engine_high.wav",
		"engine_loop.wav",
		"engine_shift_up.wav",
		"engine_shift_down.wav",
		"start_beep.wav",
		"start_go.wav",
		"pit_wheelgun.wav",
		"pit_limiter_beep.wav",
		"pit_jack_release.wav",
		"radio_beep_in.wav",
		"radio_beep_out.wav",
		"crash_light.wav",
		"crash_heavy.wav",
		"chocolate_deal.wav",
		"tire_screech.wav",
		"rain_loop.wav",
		"wind_rush.wav",
		"curb_rumble.wav",
		"ers_boost.wav",
		"drs_open.wav",
		"drs_close.wav",
		"lap_complete.wav",
		"fastest_lap.wav",
		"penalty_gavel.wav",
		"crowd_cheer.wav",
		"whoosh_overtake.wav",
		"damage_alarm.wav",
		"ui_click.wav",
		"ui_hover.wav",
		"vn_text_blip.wav",
		"lobby_join.wav",
	]:
		_assert(FileAccess.file_exists("res://assets/audio/sfx/%s" % sfx_name), "F1/UI SFX exists: %s" % sfx_name)

	for mus_name: String in [
		"menu_theme.ogg",
		"vn_paddock.ogg",
		"vn_tension.ogg",
		"race_01.ogg",
		"race_02.ogg",
		"race_03.ogg",
		"podium_fanfare.ogg",
		"tutututu_meme.ogg",
		"tamam_full.ogg",
		"tamam_meme.ogg",
	]:
		_assert(FileAccess.file_exists("res://assets/audio/music/%s" % mus_name), "Soundtrack OGG exists: %s" % mus_name)

	var am: Node = root.get_node_or_null("AudioManager")
	var pool_sz := (am.get("_sfx_pool") as Array).size() if am != null else 0
	_assert(
		am != null
		and am.has_method("play_jingle")
		and am.has_method("stop_jingle")
		and am.has_method("update_loop_sfx")
		and am.has_method("stop_all_loops")
		and am.has_method("play_ui_click")
		and pool_sz >= 6,
		"AudioManager provides polyphonic SFX pool (%d), jingle ducking, and loop channels" % pool_sz
	)

	# 5. Многослойная аудиосистема двигателя F1EngineAudio на F1CarController
	var eng_cls: GDScript = load("res://scripts/physics/F1EngineAudio.gd")
	var test_car: Node3D = car_script.new()
	root.add_child(test_car)
	var eng_audio := test_car.get_node_or_null("F1EngineAudio")
	var eng_bus_name: String = str(eng_cls.get("ENGINE_BUS")) if eng_cls != null else "Engine"
	var eng_bus_idx := AudioServer.get_bus_index(eng_bus_name)
	var has_lpf := false
	if eng_bus_idx >= 0:
		for ei: int in range(AudioServer.get_bus_effect_count(eng_bus_idx)):
			if AudioServer.get_bus_effect(eng_bus_idx, ei) is AudioEffectLowPassFilter:
				has_lpf = true
				break
	_assert(eng_audio != null and bool(eng_audio.get("_configured")) and eng_bus_idx >= 0 and has_lpf, "F1EngineAudio attaches to F1CarController & configures Engine bus LPF")
	if eng_audio != null:
		eng_audio.call("update_engine", 0.016, 0.20, 0.0, 0.0, "N", false, 0.0)
		eng_audio.call("update_engine", 0.016, 0.65, 1.0, 0.0, "3", false, 150.0)
		eng_audio.call("update_engine", 0.016, 0.92, 1.0, 0.0, "4", true, 185.0)
		eng_audio.call("update_engine", 0.016, 0.55, 0.0, 0.9, "3", false, 155.0)
		var lpf_eff := eng_audio.get("_lpf_effect") as AudioEffectLowPassFilter
		_assert(lpf_eff != null and lpf_eff.cutoff_hz > 600.0 and int(eng_audio.get("_prev_gear_num")) == 3, "F1EngineAudio steps RPM layers, LPF cutoff & gear shifts smoothly")
	root.remove_child(test_car)
	test_car.free()


func _test_multiplayer_systems() -> void:
	var nm: Node = root.get_node_or_null("NetworkManager")
	var gs: Node = root.get_node_or_null("GameState")
	var sm: Node = root.get_node_or_null("SeasonManager")
	_assert(nm != null and gs != null and sm != null, "NetworkManager autoload is registered alongside GameState & SeasonManager")
	if nm == null or gs == null or sm == null:
		return

	# 1. RaceConfig multiplayer contract roundtrip & default isolation
	var cfg_def := RaceConfig.new()
	_assert(not cfg_def.multiplayer_mode and cfg_def.multiplayer_roster.is_empty(), "RaceConfig defaults to singleplayer (multiplayer_mode=false)")
	var cfg_mp := RaceConfig.new()
	cfg_mp.multiplayer_mode = true
	cfg_mp.player_grid_slot = 3
	cfg_mp.multiplayer_roster = [{"slot": 0, "peer_id": 1, "is_bot": false}]
	var cfg_mp_back := RaceConfig.from_dict(cfg_mp.to_dict())
	_assert(cfg_mp_back.multiplayer_mode and cfg_mp_back.player_grid_slot == 3 and cfg_mp_back.multiplayer_roster.size() == 1, "RaceConfig multiplayer fields roundtrip cleanly")

	# 2. URL builders
	var nm_script := load("res://autoload/NetworkManager.gd") as GDScript
	_assert(str(nm_script.call("build_ws_url", "https://my-relay.onrender.com/")) == "wss://my-relay.onrender.com/ws", "NetworkManager build_ws_url converts https to wss/ws")
	_assert(str(nm_script.call("build_health_url", "wss://my-relay.onrender.com/ws")) == "https://my-relay.onrender.com/health", "NetworkManager build_health_url converts wss to https/health")
	_assert(str(nm_script.call("build_ws_url", "127.0.0.1:8765")) == "ws://127.0.0.1:8765/ws", "NetworkManager build_ws_url supports local IP:port")

	# 3. Packet serialization roundtrips
	var pkt := nm_script.call("build_player_state_packet", Vector3(12.34, 0.1, -45.67), 1.234, 68.5, -0.35, true, true, 0.42, 2.42, 3, 24.567, "soft", false, false, 0.0, 5) as Dictionary
	var parsed := nm_script.call("parse_player_state_packet", pkt) as Dictionary
	_assert((parsed["pos"] as Vector3).distance_to(Vector3(12.34, 0.1, -45.67)) < 0.05 and absf(float(parsed["speed"]) - 68.5) < 0.1 and bool(parsed["braking"]) and bool(parsed["drs"]) and int(parsed["penalties"]) == 5, "NetworkManager player state packet roundtrips accurately")

	var bot_pkt := nm_script.call("build_bots_snapshot_packet", [{"id": "red_boar_mpbot_1", "px": 5.0, "py": 0.1, "pz": 9.0, "spd": 71.0, "lap": 2, "tpr": 1.5, "cmp": "hard"}]) as Dictionary
	var parsed_bots := nm_script.call("parse_bots_snapshot_packet", bot_pkt) as Array
	_assert(parsed_bots.size() == 1 and str((parsed_bots[0] as Dictionary).get("driver_id", "")) == "red_boar_mpbot_1" and str((parsed_bots[0] as Dictionary).get("compound", "")) == "hard", "NetworkManager bots snapshot roundtrips accurately")

	# 4. Roster & start payload config
	var all_teams: Array = gs.call("get_all_teams")
	var sample_players := [
		{"peer_id": 1, "name": "Host", "team_id": "barbatos_williams", "compound": "soft"},
		{"peer_id": 2, "name": "GuestA", "team_id": "liyue_jade", "compound": "medium"},
		{"peer_id": 3, "name": "GuestB", "team_id": "red_boar", "compound": "hard"},
	]
	var roster: Array = nm_script.call("build_multiplayer_roster", sample_players, all_teams)
	_assert(roster.size() == 10, "build_multiplayer_roster fills all 10 grid slots (got %d)" % roster.size())
	var human_cnt := 0
	var bot_cnt := 0
	for r_v: Variant in roster:
		if r_v is Dictionary:
			if bool((r_v as Dictionary).get("is_bot", true)):
				bot_cnt += 1
			else:
				human_cnt += 1
	_assert(human_cnt == 3 and bot_cnt == 7, "build_multiplayer_roster has 3 humans + 7 bots")

	var start_cfg: RaceConfig = nm_script.call("build_race_config_from_start_payload", {
		"settings": {"track_id": "fontaine", "laps": 5, "weather_mode": "rain", "difficulty": "tutututu"},
		"roster": roster,
	}, 2)
	_assert(start_cfg.multiplayer_mode and start_cfg.track_id == "fontaine" and start_cfg.player_grid_slot == 1 and start_cfg.player_team_id == "liyue_jade" and str(start_cfg.weather_plan.get("mode", "")) == "planned_rain", "build_race_config_from_start_payload assigns peer slot, team, and rain plan")

	# 5. RemoteCarProxy smoothing, bounded extrapolation, and teleport snap
	var proxy_script := load("res://scripts/multiplayer/RemoteCarProxy.gd") as GDScript
	var proxy: Node3D = proxy_script.new()
	root.add_child(proxy)
	proxy.call("configure", {"peer_id": 2, "driver_id": "mp_peer_2", "name": "GuestA", "code": "GUE", "team_id": "liyue_jade", "compound": "soft", "is_bot": false, "slot": 1}, gs.call("get_team", "liyue_jade"))
	proxy.call("push_snapshot", {"pos": Vector3(0.0, 0.1, 0.0), "rot_y": 0.0, "speed": 50.0, "steer": 0.1, "braking": false, "drs": false, "compound": "soft", "progress": 0.1, "total_progress": 0.1, "lap": 1}, 1.0)
	proxy.call("push_snapshot", {"pos": Vector3(0.0, 0.1, -10.0), "rot_y": 0.0, "speed": 50.0, "steer": 0.1, "braking": false, "drs": false, "compound": "hard", "progress": 0.12, "total_progress": 0.12, "lap": 1}, 1.2)
	proxy.call("step_proxy", 0.016, 1.24) # render_t = 1.10 -> midpoint z = -5.0
	_assert(absf(proxy.global_position.z - (-5.0)) < 0.25 and str(proxy.get("compound")) == "hard", "RemoteCarProxy interpolates midpoint smoothly and updates tire compound")
	proxy.call("step_proxy", 0.016, 1.80) # render_t = 1.66 -> capped extrap 0.15s from z=-10 at 50m/s => z = -17.5
	_assert(absf(proxy.global_position.z - (-17.5)) < 0.5, "RemoteCarProxy caps extrapolation at 150ms (z=%.2f)" % proxy.global_position.z)
	proxy.call("push_snapshot", {"pos": Vector3(100.0, 0.1, 100.0), "rot_y": 0.0, "speed": 40.0}, 2.0)
	_assert(proxy.global_position.distance_to(Vector3(100.0, 0.1, 100.0)) < 0.2, "RemoteCarProxy snaps immediately on large teleport")
	root.remove_child(proxy)
	proxy.free()

	# 6. MultiplayerLobby enters & exits tree cleanly
	var lobby_packed: PackedScene = load("res://scenes/multiplayer/MultiplayerLobby.tscn")
	_assert(lobby_packed != null, "MultiplayerLobby.tscn loads")
	if lobby_packed != null:
		var lobby := lobby_packed.instantiate()
		root.add_child(lobby)
		_assert(lobby.get_node_or_null("PanelContainer") != null or lobby.get_child_count() > 0, "MultiplayerLobby builds UI cleanly in tree")
		root.remove_child(lobby)
		lobby.free()

	# 7. RaceScene multiplayer host & guest spawning without touching career/chocolate
	var prev_cfg: Variant = gs.get("pending_race_config")
	var prev_debt := int(gs.get("chocolate_debt"))
	var prev_round := int(sm.get("current_round"))
	var race_packed: PackedScene = load("res://scenes/race/RaceScene.tscn")

	var mp_roster_2p := nm_script.call("build_multiplayer_roster", [
		{"peer_id": 1, "name": "Host", "team_id": "barbatos_williams", "compound": "soft"},
		{"peer_id": 2, "name": "Guest", "team_id": "liyue_jade", "compound": "medium"},
	], all_teams) as Array

	# Host view (peer 1)
	nm.set("is_online", true)
	nm.set("is_host", true)
	nm.set("my_peer_id", 1)
	var host_cfg := nm_script.call("build_race_config_from_start_payload", {"settings": {"track_id": "mondstadt", "laps": 3, "weather_mode": "dry", "difficulty": "racer"}, "roster": mp_roster_2p}, 1) as RaceConfig
	gs.set("pending_race_config", host_cfg)
	var host_race := race_packed.instantiate()
	root.add_child(host_race)
	var host_ai: Array = host_race.get("_ai_drivers")
	var host_rp: Dictionary = host_race.get("_remote_players")
	var host_rb: Dictionary = host_race.get("_remote_bots")
	var host_table: Array = host_race.call("_collect_live_standings")
	_assert(host_ai.size() == 8 and host_rp.size() == 1 and host_rb.size() == 0 and host_table.size() == 10, "MP Host spawns 8 AIDriver + 1 RemoteCarProxy + local = 10 standings")
	root.remove_child(host_race)
	host_race.free()

	# Guest view (peer 2)
	nm.set("is_host", false)
	nm.set("my_peer_id", 2)
	var guest_cfg := nm_script.call("build_race_config_from_start_payload", {"settings": {"track_id": "mondstadt", "laps": 3, "weather_mode": "dry", "difficulty": "racer"}, "roster": mp_roster_2p}, 2) as RaceConfig
	gs.set("pending_race_config", guest_cfg)
	var guest_race := race_packed.instantiate()
	root.add_child(guest_race)
	var guest_ai: Array = guest_race.get("_ai_drivers")
	var guest_rp: Dictionary = guest_race.get("_remote_players")
	var guest_rb: Dictionary = guest_race.get("_remote_bots")
	var guest_table: Array = guest_race.call("_collect_live_standings")
	_assert(guest_ai.size() == 0 and guest_rp.size() == 1 and guest_rb.size() == 8 and guest_table.size() == 10, "MP Guest spawns 0 AIDriver + 1 remote human + 8 remote bots = 10 standings")
	root.remove_child(guest_race)
	guest_race.free()

	nm.call("_reset_session_state", false)
	gs.set("pending_race_config", prev_cfg)
	_assert(int(gs.get("chocolate_debt")) == prev_debt and int(sm.get("current_round")) == prev_round, "Multiplayer RaceScene leaves chocolate_debt and SeasonManager untouched")
