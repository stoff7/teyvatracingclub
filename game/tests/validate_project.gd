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
	_test_log_manager()
	_test_save_manager_roundtrip()
	_test_settings_roundtrip()
	_test_graphics_settings()
	_test_handling_and_physics_e4()
	_test_upgrade_balance_and_story_sim()
	_test_ai_racing_line_and_nations()
	_test_audio_buses_e3()
	_test_e2_e3_e4_extras()
	_test_multiplayer_systems()
	_test_mp_chat_and_prank()
	_test_blender_3d_assets_and_ui_s5()
	_test_windows_compat_quali_soft_and_ai_balance()
	_test_camera_dynamics_and_track_landmarks()
	_test_tier_a_tracks_and_budgets()
	_test_v121_bugfixes()
	_test_v122_visual_polish()
	_test_v123_water_ai_drivatar()
	_test_forward_plus_graphics_upgrade()
	_test_stage2_visual_upgrade()
	_test_ai_rebalance_stage2()
	_test_mp_collisions_and_pit_reset()
	_test_gamepad_menu_navigation()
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
		var min_scenery := 6 if tb.get_node_or_null("GeneratedTrack/CustomWorld") != null else 10
		_assert(scenery != null and scenery.get_child_count() >= min_scenery, "%s has BiomeScenery with >= %d props" % [tid, min_scenery])
		var gantry_node := tb.get_node_or_null("GeneratedTrack/StartGantry/f1_start_gantry_0") as Node3D
		if gantry_node != null:
			var right_pillar_x := gantry_node.position.x + 12.2 * gantry_node.scale.x
			_assert(right_pillar_x > TrackBuilder.PIT_OUTER_X, "%s StartGantry right pillar (%.2fm) clears pit lane (> %.2fm)" % [tid, right_pillar_x, TrackBuilder.PIT_OUTER_X])
		if scenery != null:
			var props_clear := true
			for prop: Node in scenery.get_children():
				if not (prop is Node3D):
					continue
				if prop.has_meta("overhead_arch"):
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
		if tb.get_node_or_null("GeneratedTrack/CustomWorld") != null:
			_assert(not has_clouds, "%s CustomWorld skips primitive 3D CloudLayer over HDRI sky" % tid)
		else:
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
	var metrics_frozen := is_equal_approx(float(bot_fast.get("finish_time")), fin_time) and is_equal_approx(float(bot_fast.get("total_progress")), fin_tprog)
	_assert(fin_ok and col_disabled and not bot_fast.visible and is_equal_approx(float(bot_fast.get("current_speed")), 0.0) and metrics_frozen, "Finished AI disables collider, hides off track, stops, and freezes metrics")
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
		var raw_text := ""
		var rf := FileAccess.open("res://data/dialogues/%s.json" % d_id, FileAccess.READ)
		if rf != null:
			raw_text = rf.get_as_text()
		_assert(not raw_text.contains("МЕМ-СЛОТ"), "Dialogue %s.json contains no leftover [МЕМ-СЛОТ] markers" % d_id)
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

	# Регрессия WeekendHub Q1: подсказка об улучшениях не сжимается по 1 символу и скрывается при 5/5
	var wh_packed: PackedScene = load("res://scenes/weekend/WeekendHub.tscn")
	if wh_packed != null:
		var prev_prac := bool(sm.get("practice_done"))
		var prev_q1 := bool(sm.get("q1_done"))
		var prev_pts := int(gs.get("development_points"))
		var prev_upg := (gs.get("car_upgrades") as Dictionary).duplicate(true)

		sm.set("practice_done", true)
		sm.set("q1_done", false)
		gs.set("development_points", 1)
		gs.set("car_upgrades", {"speed": 2, "downforce": 2, "tire_wear": 2, "ers_capacity": 2})

		var wh1 := wh_packed.instantiate() as Control
		root.add_child(wh1)
		var pbox1 := wh1.get("_phase_box") as Control
		var hint1 := pbox1.get_node_or_null("UpgradeHintRow/UpgradeHintLabel") as Label if pbox1 != null else null
		_assert(
			hint1 != null and (hint1.size_flags_horizontal & Control.SIZE_EXPAND_FILL) != 0,
			"WeekendHub Q1 UpgradeHintLabel uses SIZE_EXPAND_FILL so text never collapses vertically"
		)
		root.remove_child(wh1)
		wh1.free()

		gs.set("car_upgrades", {"speed": 5, "downforce": 5, "tire_wear": 5, "ers_capacity": 5})
		var wh2 := wh_packed.instantiate() as Control
		root.add_child(wh2)
		var pbox2 := wh2.get("_phase_box") as Control
		var hint2 := pbox2.get_node_or_null("UpgradeHintRow") if pbox2 != null else null
		_assert(
			not bool(wh2.call("_has_available_upgrades")) and hint2 == null,
			"WeekendHub Q1 hides UpgradeHintRow when all upgrades are maxed (5/5)"
		)
		root.remove_child(wh2)
		wh2.free()

		sm.set("practice_done", prev_prac)
		sm.set("q1_done", prev_q1)
		gs.set("development_points", prev_pts)
		gs.set("car_upgrades", prev_upg)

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
		var hero_vis: Variant = ts_inst.get("_hero_car_visual")
		_assert(hero_vis != null, "TeamSelect builds single Hero F1CarVisual in showroom")
		ts_inst.call("_set_camera_preset", 1)
		ts_inst.call("_set_camera_preset", 2)
		ts_inst.call("_set_preview_compound", "inter")
		ts_inst.call("_toggle_preview_drs")
		_assert(
			int(ts_inst.get("_active_cam_idx")) == 2
			and str(ts_inst.get("_preview_compound")) == "inter"
			and bool(ts_inst.get("_preview_drs_open")),
			"TeamSelect showroom camera presets, compound preview, and DRS toggle work cleanly"
		)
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
	var glb_rings: Array = vis.get("_glb_tire_ring_mats") as Array
	var is_glb := not glb_rings.is_empty()
	var parts_ok := false
	if is_glb:
		parts_ok = (
			vis.find_child("Monocoque", true, false) != null
			and vis.find_child("Halo", true, false) != null
			and vis.find_child("Helmet", true, false) != null
			and vis.find_child("DiffuserRamp", true, false) != null
			and vis.find_child("Wheel_FL", true, false) != null
		)
	else:
		parts_ok = (
			vis.get_node_or_null("Monocoque") != null
			and vis.get_node_or_null("Halo") != null
			and vis.get_node_or_null("Helmet") != null
			and vis.get_node_or_null("Diffuser") != null
			and vis.get_node_or_null("WheelPivot_0/WheelHub_0/TireRing") != null
		)
	_assert(parts_ok, "F1CarVisual spawns sculpted Monocoque, Halo, Helmet, Diffuser, and TireRing")
	vis.call("set_tire_compound", "inter")
	var ring_mat: StandardMaterial3D = (glb_rings[0] as StandardMaterial3D) if is_glb else (vis.get("_tire_ring_mat") as StandardMaterial3D)
	_assert(ring_mat != null and ring_mat.albedo_color.is_equal_approx(TRCTheme.TIRE_INTER), "TireRing updates compound color to green for Inter")
	# Проверка отсутствия платформ над передними колёсами и правильной ориентации пола (без разворота на 180°)
	_assert(vis.get_node_or_null("WheelPivot_0/WheelWinglet_FL") == null, "No WheelWinglet_FL platform above front wheels")
	var car_cls: GDScript = load("res://scripts/physics/F1CarController.gd")
	var id_basis := car_cls.call("compute_floor_tilt_basis", Vector3.UP) as Basis
	_assert(id_basis.is_equal_approx(Basis.IDENTITY), "compute_floor_tilt_basis(UP) returns IDENTITY (no 180-deg flip on start)")
	_assert(not FileAccess.file_exists("res://scripts/ui/PhysicsTuningModal.gd"), "PhysicsTuningModal removed cleanly")

	root.remove_child(vis)
	vis.free()

	# 3. Процедурный асфальт PBR, MultiMesh-толпа зрителей и 2-этажные VIP-боксы
	var tb := TrackBuilder.new()
	root.add_child(tb)
	tb.build_from_track_id("mondstadt")
	var road_mi := tb.get_node_or_null("GeneratedTrack/RoadMesh") as MeshInstance3D
	var has_road_albedo := false
	if road_mi != null:
		if road_mi.material_override is StandardMaterial3D:
			has_road_albedo = (road_mi.material_override as StandardMaterial3D).albedo_texture != null
		elif road_mi.material_override is ShaderMaterial:
			has_road_albedo = (road_mi.material_override as ShaderMaterial).get_shader_parameter("albedo_tex") != null
	_assert(has_road_albedo, "TrackBuilder RoadMesh has procedural PBR albedo_texture")
	var crowd := tb.get_node_or_null("GeneratedTrack/BiomeScenery/MainGrandstand/SpectatorCrowd")
	var has_cw := tb.get_node_or_null("GeneratedTrack/CustomWorld") != null
	_assert(crowd is MultiMeshInstance3D or has_cw, "MainGrandstand contains SpectatorCrowd or CustomWorld grandstands")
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
	_assert(TRCTheme.get_team_logo("barbatos_williams") != null, "TRCTheme.get_team_logo loads team emblem cleanly")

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


func _test_graphics_settings() -> void:
	var gfx: Node = root.get_node_or_null("GraphicsSettings")
	var sm: Node = root.get_node_or_null("SaveManager")
	var ar: Node = root.get_node_or_null("AssetResolver")
	_assert(gfx != null and sm != null and ar != null, "GraphicsSettings, SaveManager and AssetResolver autoloads present")
	if gfx == null or sm == null or ar == null:
		return

	var prev_state: Dictionary = gfx.call("to_dict") as Dictionary
	var presets: Dictionary = gfx.get("PRESETS") as Dictionary
	for pid: String in ["low", "medium", "high", "ultra"]:
		_assert(presets.has(pid), "GraphicsSettings has preset '%s'" % pid)

	# Roundtrip сохранения и загрузки настроек графики на временном файле
	var tmp_path := "user://_test_gfx_settings.json"
	gfx.set("preset", "low")
	gfx.set("vsync_enabled", false)
	gfx.set("fps_cap", 60)
	gfx.set("resolution", "1600x900")
	gfx.set("show_fps", true)
	var saved_ok := bool(sm.call("save_settings", tmp_path))
	gfx.set("preset", "high")
	gfx.set("vsync_enabled", true)
	gfx.set("fps_cap", 0)
	gfx.set("resolution", "1280x720")
	gfx.set("show_fps", false)
	var loaded_ok := bool(sm.call("load_settings", tmp_path))
	_assert(
		saved_ok and loaded_ok
		and str(gfx.get("preset")) == "low"
		and not bool(gfx.get("vsync_enabled"))
		and int(gfx.get("fps_cap")) == 60
		and str(gfx.get("resolution")) == "1600x900"
		and bool(gfx.get("show_fps")),
		"GraphicsSettings persists & restores preset/vsync/fps_cap/resolution/show_fps via SaveManager"
	)
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))

	# Применение пресетов к трассе, Environment, Sun и Camera3D (mondstadt + snezhnaya)
	var env := Environment.new()
	var sun := DirectionalLight3D.new()
	var cam := Camera3D.new()
	var tb := TrackBuilder.new()
	root.add_child(sun)
	root.add_child(cam)
	root.add_child(tb)
	tb.build_from_track_id("snezhnaya")

	gfx.call("set_preset", "low", false)
	gfx.call("apply_to_scene", env, sun, tb, cam)
	var clouds_low := tb.get_node_or_null("GeneratedTrack/OffTrackDecor/CloudLayer") as MultiMeshInstance3D
	var aurora_low := tb.get_node_or_null("GeneratedTrack/OffTrackDecor/SkyCelestial/AuroraRibbon_0") as Node3D
	var low_tree_ok := true
	var saw_tree := false
	var offtrack := tb.get_node_or_null("GeneratedTrack/OffTrackDecor")
	var scatter_low := tb.get_node_or_null("GeneratedTrack/CustomWorld/WorldScatter")
	var check_parent: Node = scatter_low if scatter_low != null else offtrack
	if check_parent != null:
		for ch: Node in check_parent.get_children():
			if ch is MultiMeshInstance3D and (String(ch.name).begins_with("TreeTrunks_") or String(ch.name).begins_with("WorldScatter_")):
				var mmi := ch as MultiMeshInstance3D
				if mmi.multimesh != null and mmi.multimesh.instance_count > 3:
					saw_tree = true
					if mmi.multimesh.visible_instance_count <= 0 or mmi.multimesh.visible_instance_count >= mmi.multimesh.instance_count:
						low_tree_ok = false
	_assert(
		(not env.glow_enabled) and (not env.ssao_enabled) and (not sun.shadow_enabled)
		and is_equal_approx(cam.far, 1500.0)
		and (clouds_low == null or not clouds_low.visible)
		and (aurora_low == null or not aurora_low.visible)
		and saw_tree and low_tree_ok,
		"Low preset disables glow/ssao/shadows/clouds/aurora, sets far=1500, reduces MultiMesh visible_instance_count"
	)

	gfx.call("set_preset", "high", false)
	gfx.call("apply_to_scene", env, sun, tb, cam)
	var high_tree_ok := true
	if check_parent != null:
		for ch: Node in check_parent.get_children():
			if ch is MultiMeshInstance3D and (String(ch.name).begins_with("TreeTrunks_") or String(ch.name).begins_with("WorldScatter_")):
				var mmi := ch as MultiMeshInstance3D
				if mmi.multimesh != null and mmi.multimesh.visible_instance_count != -1:
					high_tree_ok = false
	_assert(
		env.glow_enabled and env.ssao_enabled and sun.shadow_enabled
		and is_equal_approx(cam.far, 2400.0)
		and (clouds_low == null or not clouds_low.visible)
		and (aurora_low == null or aurora_low.visible)
		and high_tree_ok,
		"High preset enables glow/ssao/shadows/aurora, hides primitive CloudLayer under HDRI, sets far=2400, restores full MultiMesh count"
	)

	root.remove_child(tb)
	root.remove_child(cam)
	root.remove_child(sun)
	tb.free()
	cam.free()
	sun.free()

	# Проверка graceful fallback для HDRI и внешних PBR-текстур при отсутствии assets/3d/
	var hdri_res: Variant = ar.call("load_hdri_or_null", "mondstadt", "day")
	var pbr_res: Dictionary = TrackMaterialLibrary.get_asphalt_pbr_set()
	_assert(hdri_res == null or hdri_res is Texture2D, "AssetResolver.load_hdri_or_null returns Texture2D or null cleanly")
	_assert(pbr_res is Dictionary, "TrackMaterialLibrary.get_asphalt_pbr_set returns Dictionary cleanly")

	# Проверка 4 вкладок в SettingsModal
	var sm_script: GDScript = load("res://scripts/ui/SettingsModal.gd")
	var smodal: Control = sm_script.new()
	root.add_child(smodal)
	var tab_pages := smodal.get("_tab_pages") as Dictionary
	var tab_btns := smodal.get("_tab_buttons") as Dictionary
	_assert(
		tab_pages != null and tab_pages.size() == 4
		and tab_btns != null and tab_btns.size() == 4
		and tab_pages.has("graphics") and tab_pages.has("audio")
		and tab_pages.has("controls") and tab_pages.has("assists"),
		"SettingsModal builds 4 tabs: graphics, audio, controls, assists"
	)
	root.remove_child(smodal)
	smodal.free()

	# Восстанавливаем исходное состояние GraphicsSettings
	gfx.call("from_dict", prev_state)
	gfx.call("apply_all", false)


func _test_log_manager() -> void:
	var lm: Node = root.get_node_or_null("LogManager")
	_assert(lm != null, "LogManager autoload is registered")
	if lm == null:
		return
	var log_dir := str(lm.call("get_log_dir"))
	var latest_path := str(lm.call("get_latest_log_path"))
	lm.call("info", "Test", "validation ping")
	_assert(log_dir != "" and latest_path != "" and FileAccess.file_exists(latest_path), "LogManager writes session_latest.log to %s" % latest_path)


func _test_handling_and_physics_e4() -> void:
	var h_data: Variant = _read_json("res://data/handling.json")
	_assert(h_data is Dictionary, "handling.json parses as Dictionary")
	if h_data is Dictionary:
		var hd: Dictionary = h_data
		for req: String in ["aero_downforce_k", "offtrack_gravel_grip_mult", "gravity", "floor_snap_length", "steer_speed_sensitivity"]:
			_assert(hd.has(req), "handling.json has '%s'" % req)
		_assert(
			is_equal_approx(float(hd.get("brake_decel", 0.0)), 59.0)
			and is_equal_approx(float(hd.get("lateral_grip_scale", 0.0)), 3.05)
			and is_equal_approx(float(hd.get("no_tc_oversteer_gain", 0.0)), 0.09)
			and is_equal_approx(float(hd.get("steer_low_speed_yaw", 0.0)), 1.9)
			and is_equal_approx(float(hd.get("steer_high_speed_yaw", 0.0)), 1.46)
			and is_equal_approx(float(hd.get("steer_speed_sensitivity", 0.0)), 0.26),
			"handling.json matches tuned 'тест2' preset (reduced base rear slide)"
		)

	var tb := TrackBuilder.new()
	root.add_child(tb)
	tb.build_from_track_id("mondstadt")

	var car_script: GDScript = load("res://scripts/physics/F1CarController.gd")
	var car: CharacterBody3D = car_script.new()
	car.set("track_builder", tb)
	root.add_child(car)
	car.call("apply_handling_dict", car_script.get("HANDLING_DEFAULTS"))

	var half_w := tb.get_half_road_width()
	var xf := tb.get_transform_at_progress(0.35)
	var on_center: Dictionary = car.call("compute_surface_modifiers", xf.origin)
	var on_curb: Dictionary = car.call("compute_surface_modifiers", xf * Vector3(half_w + 1.0, 0.0, 0.0))
	var on_gravel: Dictionary = car.call("compute_surface_modifiers", xf * Vector3(half_w + 3.0, 0.0, 0.0))
	var pit_xf := tb.get_transform_at_progress(0.95)
	var on_pit: Dictionary = car.call("compute_surface_modifiers", pit_xf * Vector3(TrackBuilder.PIT_FAST_LANE_X, 0.0, 0.0))
	_assert(
		str(on_center["surface"]) == "asphalt" and is_equal_approx(float(on_center["grip_mult"]), 1.0)
		and str(on_curb["surface"]) == "curb" and float(on_curb["grip_mult"]) < 1.0
		and str(on_gravel["surface"]) == "gravel" and float(on_gravel["grip_mult"]) < 0.65 and float(on_gravel["drag"]) > 8.0
		and str(on_pit["surface"]) == "asphalt",
		"Off-track surface modifiers: asphalt -> curb -> gravel (pit stays asphalt)"
	)

	var aero_slow: Dictionary = car.call("compute_aero_multipliers", 25.0, 1.0)
	var aero_fast: Dictionary = car.call("compute_aero_multipliers", 80.0, 1.0)
	_assert(
		float(aero_fast["grip_mult"]) > float(aero_slow["grip_mult"]) + 0.35
		and float(aero_fast["brake_mult"]) > float(aero_slow["brake_mult"]) + 0.25,
		"Aero downforce increases grip and braking at high speed (80 vs 25 m/s)"
	)

	var imp_headon := float(car_script.call("compute_impact_speed", Vector3(0, 0, -40), Vector3(0, 0, 1)))
	var imp_graze := float(car_script.call("compute_impact_speed", Vector3(40, 0, -10), Vector3(0, 0, 1)))
	var imp_away := float(car_script.call("compute_impact_speed", Vector3(0, 0, 30), Vector3(0, 0, 1)))
	_assert(
		is_equal_approx(imp_headon, 40.0)
		and is_equal_approx(imp_graze, 10.0)
		and is_equal_approx(imp_away, 0.0),
		"Pre-slide impact speed projection matches head-on (40), graze (10), away (0)"
	)

	var s_two := float(car.call("step_steer_smooth", 0.0, 1.0, 30.0, 0.0, 0.016))
	s_two = float(car.call("step_steer_smooth", s_two, 1.0, 30.0, 0.0, 0.016))
	var s_one := float(car.call("step_steer_smooth", 0.0, 1.0, 30.0, 0.0, 0.032))
	var s_low_spd := float(car.call("step_steer_smooth", 0.0, 1.0, 10.0, 0.0, 0.25))
	var s_high_spd := float(car.call("step_steer_smooth", 0.0, 1.0, 82.0, 0.0, 0.25))
	_assert(
		absf(s_two - s_one) < 0.002 and s_high_spd < s_low_spd - 0.05,
		"Steering smoothing is frame-independent (diff=%.5f) and mildly speed-sensitive (low=%.2f > high=%.2f)" % [absf(s_two - s_one), s_low_spd, s_high_spd]
	)

	var slide_fresh: Dictionary = car.call("compute_worn_tire_slide_factors", 75.0)
	var slide_worn: Dictionary = car.call("compute_worn_tire_slide_factors", 22.0)
	var slide_dead: Dictionary = car.call("compute_worn_tire_slide_factors", 5.0)
	_assert(
		is_equal_approx(float(slide_fresh["lat_grip_mult"]), 1.0)
		and is_equal_approx(float(slide_fresh["oversteer_gain"]), 0.0)
		and float(slide_worn["lat_grip_mult"]) < 0.95 and float(slide_worn["oversteer_gain"]) > 0.05
		and float(slide_dead["lat_grip_mult"]) < float(slide_worn["lat_grip_mult"])
		and float(slide_dead["oversteer_gain"]) > float(slide_worn["oversteer_gain"]),
		"Dead/worn tires progressively drop rear lateral grip and increase oversteer"
	)

	root.remove_child(car)
	root.remove_child(tb)
	car.free()
	tb.free()


func _test_upgrade_balance_and_story_sim() -> void:
	var sm: Node = root.get_node_or_null("SeasonManager")
	var gs: Node = root.get_node_or_null("GameState")
	_assert(sm != null and gs != null, "SeasonManager and GameState present for balance & sim tests")
	if sm == null or gs == null:
		return

	var prev_career := bool(gs.get("in_career_mode"))
	var prev_upg := (gs.get("car_upgrades") as Dictionary).duplicate(true)
	var prev_round := int(sm.get("current_round"))
	var prev_phase := str(sm.get("weekend_phase"))

	gs.set("in_career_mode", true)
	gs.set("car_upgrades", {"speed": 5, "downforce": 5, "tire_wear": 5, "ers_capacity": 5})

	var base_team := {"id": "red_boar", "stats": {"speed": 8, "downforce": 8, "ers": 8, "tire_care": 8}}
	var rival_r9: Dictionary = sm.call("get_upgraded_team_dict", base_team, 8, false) as Dictionary
	var player_r9: Dictionary = sm.call("get_upgraded_team_dict", base_team, 8, true) as Dictionary
	var r_spd := float((rival_r9["stats"] as Dictionary)["speed"])
	var p_spd := float((player_r9["stats"] as Dictionary)["speed"])
	_assert(
		r_spd >= 9.0 and r_spd <= 9.6 and (p_spd - r_spd) <= 0.6,
		"AI R&D keeps season competitive at Round 9 (player_max=%.2f vs rival=%.2f)" % [p_spd, r_spd]
	)

	sm.call("start_new_season")
	var res1: RaceResult = sm.call("simulate_career_race", 1) as RaceResult
	_assert(
		res1 != null and res1.completed and res1.player_position == 1
		and res1.standings.size() == 10 and str(sm.get("weekend_phase")) == "vn_post",
		"simulate_career_race(1) produces valid P1 result and advances phase to vn_post"
	)
	var res9: RaceResult = sm.call("simulate_career_race", 9) as RaceResult
	_assert(res9 != null and res9.player_position == 9, "simulate_career_race(9) produces forced P9 result")

	var sim_modal_script: GDScript = load("res://scripts/ui/StorySimulatorModal.gd")
	var sim_modal: Control = sim_modal_script.new()
	root.add_child(sim_modal)
	_assert(sim_modal.get("_summary_lbl") != null, "StorySimulatorModal instantiates cleanly")
	root.remove_child(sim_modal)
	sim_modal.free()

	gs.set("in_career_mode", prev_career)
	gs.set("car_upgrades", prev_upg)
	sm.set("current_round", prev_round)
	sm.set("weekend_phase", prev_phase)


func _test_audio_buses_e3() -> void:
	var am: Node = root.get_node_or_null("AudioManager")
	var sm: Node = root.get_node_or_null("SaveManager")
	_assert(am != null and sm != null, "AudioManager and SaveManager present for E3 bus tests")
	if am == null or sm == null:
		return

	var missing_buses: Array[String] = []
	for bus_name: String in ["Master", "Music", "SFX", "Engine", "UI", "Jingles"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			missing_buses.append(bus_name)
	_assert(missing_buses.is_empty(), "All 6 audio buses exist (missing: %s)" % str(missing_buses))

	var am_script: GDScript = load("res://autoload/AudioManager.gd")
	var db_half := float(am_script.call("perceptual_volume_db", 0.5))
	var db_zero := float(am_script.call("perceptual_volume_db", 0.0))
	_assert(db_half >= -12.5 and db_half <= -11.5 and db_zero <= -79.0, "Perceptual volume curve maps 0.5 -> %.2fdB and 0.0 -> %.1fdB" % [db_half, db_zero])

	var prev_eng := float(am.get("engine_volume"))
	var prev_ui := float(am.get("ui_volume"))
	var prev_jng := float(am.get("jingles_volume"))
	var tmp_path := "user://_test_audio_e3_settings.json"
	am.set("engine_volume", 0.45)
	am.set("ui_volume", 0.30)
	am.set("jingles_volume", 0.60)
	var saved_ok := bool(sm.call("save_settings", tmp_path))
	am.set("engine_volume", 0.90)
	am.set("ui_volume", 0.90)
	am.set("jingles_volume", 0.90)
	var loaded_ok := bool(sm.call("load_settings", tmp_path))
	_assert(
		saved_ok and loaded_ok
		and is_equal_approx(float(am.get("engine_volume")), 0.45)
		and is_equal_approx(float(am.get("ui_volume")), 0.30)
		and is_equal_approx(float(am.get("jingles_volume")), 0.60),
		"Engine/UI/Jingles bus volumes roundtrip via SaveManager"
	)

	# Проверка разрешения путей озвучки радио и graceful fallback
	var c_steward: Array = am_script.call("resolve_radio_candidates", "steward_penalty", "barbatos_williams", "steward")
	var c_eng_m: Array = am_script.call("resolve_radio_candidates", "pit_ready", "barbatos_williams", "engineer")
	var c_eng_f: Array = am_script.call("resolve_radio_candidates", "dmg_critical_front_wing_left", "narukami_electro", "engineer", "dmg_critical")
	_assert(
		c_steward.size() >= 2 and str(c_steward[0]).ends_with("/steward/steward_penalty.ogg")
		and c_eng_m.size() >= 4 and str(c_eng_m[0]).ends_with("/barbatos_williams/pit_ready.ogg") and str(c_eng_m[2]).ends_with("/engineer_m/pit_ready.ogg")
		and c_eng_f.size() >= 6 and str(c_eng_f[2]).ends_with("/engineer_f/dmg_critical_front_wing_left.ogg") and c_eng_f.has("res://assets/audio/radio/engineer_f/dmg_critical.ogg"),
		"AudioManager.resolve_radio_candidates resolves steward/team/gender/fallback order"
	)
	var fallback_len := float(am.call("play_radio_voice", "nonexistent_radio_clip", "barbatos_williams", "engineer"))
	_assert(is_equal_approx(fallback_len, 0.0), "AudioManager.play_radio_voice gracefully returns 0.0 when audio files are missing")

	var wc := WeatherController.new()
	wc.configure({"mode": "fake_shamachurl", "is_fake_shamachurl": true})
	wc.on_lap_changed(2)
	var id_shaman := wc.last_warning_voice_id
	wc.configure({"mode": "planned_rain", "rain_start_lap": 4, "rain_end_lap": 6})
	wc.on_lap_changed(3)
	var id_soon := wc.last_warning_voice_id
	wc.on_lap_changed(4)
	var id_now := wc.last_warning_voice_id
	wc.on_lap_changed(7)
	var id_dry := wc.last_warning_voice_id
	wc.free()
	_assert(
		id_shaman == "weather_shaman_warn" and id_soon == "weather_rain_soon"
		and id_now == "weather_rain_now" and id_dry == "weather_dry",
		"WeatherController sets voice_id for shaman/soon/now/dry warnings"
	)

	var root_docs := ProjectSettings.globalize_path("res://").path_join("..")
	_assert(FileAccess.file_exists(root_docs.path_join("docs/RADIO_VOICE_SCRIPT.md")), "docs/RADIO_VOICE_SCRIPT.md exists")
	_assert(FileAccess.file_exists(root_docs.path_join("tools/audio/process_f1_radio.py")), "tools/audio/process_f1_radio.py exists")
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
	am.set("engine_volume", prev_eng)
	am.set("ui_volume", prev_ui)
	am.set("jingles_volume", prev_jng)
	am.call("apply_volumes")


func _test_e2_e3_e4_extras() -> void:
	# E2: наличие CREDITS.md, tools/blender/prepare_asset.py и fallback для пропов
	var root_dir := ProjectSettings.globalize_path("res://").path_join("..")
	_assert(FileAccess.file_exists(root_dir.path_join("CREDITS.md")), "CREDITS.md exists at repo root")
	_assert(FileAccess.file_exists(root_dir.path_join("tools/blender/prepare_asset.py")), "tools/blender/prepare_asset.py exists")
	var ar: Node = root.get_node_or_null("AssetResolver")
	_assert(ar != null and ar.call("load_prop_mesh_or_null", "nonexistent_prop") == null, "AssetResolver.load_prop_mesh_or_null returns null cleanly when assets/3d is absent")

	# E3.3: OpponentEngineAudio3D на AIDriver и RemoteCarProxy
	var ai_script: GDScript = load("res://scripts/ai/AIDriver.gd")
	var bot: Node3D = ai_script.new()
	bot.set("simulation_only", false)
	root.add_child(bot)
	var bot_audio := bot.get_node_or_null("OpponentEngineAudio3D") as AudioStreamPlayer3D
	_assert(
		bot_audio != null
		and bot_audio.bus == "Engine"
		and bot_audio.doppler_tracking == AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP,
		"AIDriver attaches OpponentEngineAudio3D on Engine bus with physics Doppler tracking"
	)
	if bot_audio != null:
		bot_audio.call("update_opponent_audio", 60.0, true)
		bot_audio.call("update_opponent_audio", 0.0, false)
	root.remove_child(bot)
	bot.free()

	var proxy_script: GDScript = load("res://scripts/multiplayer/RemoteCarProxy.gd")
	var proxy: Node3D = proxy_script.new()
	root.add_child(proxy)
	var proxy_audio := proxy.get_node_or_null("OpponentEngineAudio3D") as AudioStreamPlayer3D
	_assert(proxy_audio != null and proxy_audio.bus == "Engine", "RemoteCarProxy attaches OpponentEngineAudio3D on Engine bus")
	root.remove_child(proxy)
	proxy.free()

	# Проверка скрытия HUD во время стартового пролёта и показа после завершения катсцены
	var gs: Node = root.get_node_or_null("GameState")
	var sm: Node = root.get_node_or_null("SeasonManager")
	var race_packed: PackedScene = load("res://scenes/race/RaceScene.tscn")
	if gs != null and sm != null and race_packed != null:
		var prev_cfg: Variant = gs.get("pending_race_config")
		var sp_cfg: RaceConfig = sm.call("build_race_config", "mondstadt", "race", 3) as RaceConfig
		gs.set("pending_race_config", sp_cfg)
		var rs := race_packed.instantiate()
		root.add_child(rs)
		var hud_layer := rs.get("_hud_layer") as CanvasLayer
		var hidden_during_cutscene := (hud_layer != null and not hud_layer.visible)
		rs.call("_on_cutscene_finished", "start_grid")
		var shown_after_cutscene := (hud_layer != null and hud_layer.visible)
		var has_big_cd := rs.get("_countdown_big_label") != null
		_assert(
			hidden_during_cutscene and shown_after_cutscene and has_big_cd,
			"RaceScene hides HUD during track flyover, shows HUD + big countdown on start lights"
		)
		root.remove_child(rs)
		rs.free()
		gs.set("pending_race_config", prev_cfg)

	# E4.6: события геймпада в InputMap
	for act_name: String in ["accelerate", "brake", "steer_left", "steer_right", "ers_boost", "drs_toggle"]:
		var has_joy := false
		for ev: InputEvent in InputMap.action_get_events(act_name):
			if ev is InputEventJoypadMotion or ev is InputEventJoypadButton:
				has_joy = true
				break
		_assert(has_joy, "InputMap action '%s' has gamepad binding" % act_name)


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


func _test_ai_racing_line_and_nations() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	var tb := TrackBuilder.new()
	root.add_child(tb)
	tb.build_from_track_id("mondstadt")

	var ai_script: GDScript = load("res://scripts/ai/AIDriver.gd")
	var bot_w: Node3D = ai_script.new()
	var bot_f: Node3D = ai_script.new()
	bot_w.set("simulation_only", true)
	bot_f.set("simulation_only", true)
	bot_w.set("track_builder", tb)
	bot_f.set("track_builder", tb)
	root.add_child(bot_w)
	root.add_child(bot_f)

	bot_w.call("configure", "w_1", "Diluc", "DIL", gs.call("get_team", "barbatos_williams"), false, "racer", "medium", 5)
	bot_f.call("configure", "f_1", "Wrio", "WRI", gs.call("get_team", "fontaine_arrows"), false, "racer", "medium", 5)

	var max_lane := maxf(2.5, tb.get_half_road_width() - 1.6)
	var line_samples: Array[float] = []
	for i: int in range(20):
		line_samples.append(float(bot_f.call("compute_optimal_racing_line", float(i) / 20.0, max_lane)))
	var min_l := 999.0
	var max_l := -999.0
	for v: float in line_samples:
		min_l = minf(min_l, v)
		max_l = maxf(max_l, v)
	_assert(
		(max_l - min_l) > 2.5
		and float(bot_w.get("_straight_speed_mult")) > float(bot_f.get("_straight_speed_mult"))
		and float(bot_f.get("_corner_speed_bonus")) > float(bot_w.get("_corner_speed_bonus")),
		"AI uses optimal racing line (span=%.2fm) and distinct nation profiles (Williams straight > Fontaine corner)" % (max_l - min_l)
	)

	root.remove_child(bot_w)
	root.remove_child(bot_f)
	bot_w.free()
	bot_f.free()
	root.remove_child(tb)
	tb.free()

	# Проверка пост-финишного наблюдения и досимуляции в сюжете
	var sm: Node = root.get_node_or_null("SeasonManager")
	var race_packed: PackedScene = load("res://scenes/race/RaceScene.tscn")
	if gs != null and sm != null and race_packed != null:
		var prev_cfg: Variant = gs.get("pending_race_config")
		var prev_career := bool(gs.get("in_career_mode"))
		gs.set("in_career_mode", false)
		var sp_cfg: RaceConfig = sm.call("build_race_config", "mondstadt", "race", 3) as RaceConfig
		gs.set("pending_race_config", sp_cfg)
		var rs := race_packed.instantiate()
		root.add_child(rs)
		rs.call("_on_cutscene_finished", "start_grid")
		rs.call("_trigger_race_go")
		rs.call("_finish_race")
		var entered_spectate := bool(rs.get("_spectating"))
		var spectate_cam := rs.get("_spectate_cam") as Camera3D
		rs.call("_simulate_remaining_race_and_finalize")
		var finalized := bool(rs.get("_results_finalized")) and not bool(rs.get("_spectating")) and bool(rs.call("_all_ai_finished"))
		_assert(
			entered_spectate and spectate_cam != null and finalized,
			"Story RaceScene enters spectator mode after finish and fast-simulates remaining AI race"
		)

		# Проверка скрытия финишировавших машин, клетчатого флага и глазика наблюдения
		var tower := F1TimingTower.new()
		root.add_child(tower)
		var sample_table: Array[Dictionary] = [
			{"driver_id": "d_fin", "code": "FIN", "color": Color.WHITE, "is_player": false, "start_grid_pos": 1, "total_progress": 3.0, "finished": true, "penalties_sec": 0, "compound": "soft", "in_pit": false},
			{"driver_id": "d_eye", "code": "EYE", "color": Color.CYAN, "is_player": false, "start_grid_pos": 2, "total_progress": 2.6, "finished": false, "penalties_sec": 0, "compound": "medium", "in_pit": false},
		]
		tower.update_standings(sample_table, 3, 3, "FINISH", "", "--:--.---", "", "d_eye")
		var t_rows: Array = tower.get("_rows")
		var fin_flag := (t_rows[0] as Dictionary).get("flag") as Control
		var eye_icon := (t_rows[1] as Dictionary).get("eye") as Control
		var hdr_flag := tower.get("_header_flag") as Control
		_assert(
			hdr_flag != null and hdr_flag.visible
			and fin_flag != null and fin_flag.visible
			and eye_icon != null and eye_icon.visible,
			"F1TimingTower displays checkered flag on finished rows/header and eye badge on spectated row"
		)
		root.remove_child(tower)
		tower.free()

		var mm_test := MinimapWidget.new()
		root.add_child(mm_test)
		mm_test.update_racers([
			{"world_pos": Vector3.ZERO, "color": Color.WHITE, "is_player": false, "is_leader": true, "finished": true, "is_spectated": false},
			{"world_pos": Vector3(10, 0, 10), "color": Color.CYAN, "is_player": false, "is_leader": false, "finished": false, "is_spectated": true},
		])
		root.remove_child(mm_test)
		mm_test.free()

		var rp_fin_script: GDScript = load("res://scripts/multiplayer/RemoteCarProxy.gd")
		var rp_fin: Node3D = rp_fin_script.new()
		root.add_child(rp_fin)
		rp_fin.call("push_snapshot", {"pos": Vector3.ZERO, "rot_y": 0.0, "speed": 0.0, "finished": true})
		_assert(not rp_fin.visible, "RemoteCarProxy hides finished cars off track")
		root.remove_child(rp_fin)
		rp_fin.free()
		root.remove_child(rs)
		rs.free()
		gs.set("pending_race_config", prev_cfg)
		gs.set("in_career_mode", prev_career)


func _test_mp_chat_and_prank() -> void:
	var nm: Node = root.get_node_or_null("NetworkManager")
	var prank_script: GDScript = load("res://scripts/multiplayer/MultiplayerPrank.gd")
	var nm_script: GDScript = load("res://autoload/NetworkManager.gd")

	var should_match: Array[String] = [
		"etoki", "Etoki", "etokij", "етоки", "Етоки", "еtоki", "et0kij",
		"Дора", "дора", "Dora", "помидора", "Помидора", "pomidora", "п0мид0ра",
		"Даша", "даша", "Dasha", "dаshа", "Шаповалова", "шаповалова", "Shapovalova", "Дарья",
	]
	var bad_match := ""
	for n: String in should_match:
		if not bool(prank_script.call("is_target_name", n, [])):
			bad_match = n
			break
	_assert(bad_match == "", "MultiplayerPrank matches all RU/EN/mixed/leet target names (missed: '%s')" % bad_match)

	var safe_names: Array[String] = ["Юрио", "Дилюк", "Кинич", "MaxVerstappen", "Stas", "Пилот"]
	var false_hit := ""
	for s: String in safe_names:
		if bool(prank_script.call("is_target_name", s, [])):
			false_hit = s
			break
	_assert(false_hit == "", "MultiplayerPrank has no false positives on normal names (hit: '%s')" % false_hit)

	# Проверка динамического /bandasha списка
	_assert(bool(prank_script.call("is_target_name", "CustomFriend", ["customfriend"])), "MultiplayerPrank matches dynamic /bandasha extra nick")

	# Проверка rev-флага в пакете состояния
	var pkt_rev := nm_script.call("build_player_state_packet", Vector3.ZERO, 0.0, 20.0, 0.0, false, false, 0.1, 0.1, 1, 0.0, "soft", false, false, 0.0, 0, true) as Dictionary
	var parsed_rev := nm_script.call("parse_player_state_packet", pkt_rev) as Dictionary
	_assert(bool(parsed_rev.get("visual_reversed", false)), "NetworkManager syncs visual_reversed ('rev') flag")

	# Проверка саботажа шин и оси
	var car_script: GDScript = load("res://scripts/physics/F1CarController.gd")
	var car: CharacterBody3D = car_script.new()
	root.add_child(car)
	car.call("apply_mp_prank_sabotage")
	var ts := car.get("tire_system") as TireSystem
	var ds := car.get("damage_system") as DamageSystem
	_assert(
		ts != null and ts.get_min_wear() <= 2.1
		and ds != null and ds.get_state("suspension") == "critical",
		"F1CarController.apply_mp_prank_sabotage kills tires and axle/suspension"
	)
	root.remove_child(car)
	car.free()

	# Проверка chat widget инстанцирования (загрузка через load() чтобы не зависеть от порядка autoload)
	if nm != null:
		nm.call("add_bandasha_target", "TestTarget", 42)
		_assert(bool(nm.call("is_bandasha_active_for", "TestTarget", 42)), "NetworkManager tracks /bandasha targets")
		nm.call("remove_bandasha_target", "TestTarget", 42)
		_assert(not bool(nm.call("is_bandasha_active_for", "TestTarget", 42)), "NetworkManager removes /bandasha targets")
		var chat_script: GDScript = load("res://scripts/ui/MultiplayerChatWidget.gd")
		var chat_ui: Control = chat_script.new()
		chat_ui.set("mode", "lobby")
		root.add_child(chat_ui)
		_assert(chat_ui.get("_secret_popup") != null and not bool(chat_ui.call("is_typing")), "MultiplayerChatWidget instantiates cleanly")
		root.remove_child(chat_ui)
		chat_ui.free()
		nm.call("_reset_session_state", false)


func _test_blender_3d_assets_and_ui_s5() -> void:
	# 1. Blender f1_car.glb загружается и полностью биндится в F1CarVisual
	var ar: Node = root.get_node_or_null("AssetResolver")
	var car_scene: PackedScene = ar.call("load_car_scene_or_null") as PackedScene if ar != null else null
	_assert(car_scene != null, "AssetResolver loads Blender cars/f1_car.glb")

	var vis := F1CarVisual.new()
	root.add_child(vis)
	_assert((vis.get("_wheel_hubs") as Array).size() == 4, "F1CarVisual GLB binds 4 wheel hubs")
	_assert((vis.get("_front_pivots") as Array).size() == 2, "F1CarVisual GLB binds 2 front steering pivots")
	_assert(vis.get("_drs_flap") != null, "F1CarVisual GLB binds DRS_Flap node")
	_assert(vis.get("_brake_light_mat") != null, "F1CarVisual GLB binds brake_light material")
	_assert(
		not (vis.get("_glb_primary_mats") as Array).is_empty()
		and not (vis.get("_glb_secondary_mats") as Array).is_empty()
		and not (vis.get("_glb_accent_mats") as Array).is_empty()
		and not (vis.get("_glb_tire_ring_mats") as Array).is_empty(),
		"F1CarVisual GLB binds primary/secondary/accent/tire_ring livery materials"
	)
	vis.apply_team_colors({"primary": "#C81E1E", "secondary": "#EAB308", "accent": "#10B981"})
	vis.set_tire_compound("soft")
	root.remove_child(vis)
	vis.free()

	# 2. Blender окружение props/*.glb подхватывается TrackEnvironmentBuilder
	for pkey: String in ["trunk_pine", "canopy_pine", "boulder_rock", "canopy_sakura", "cloud_cluster"]:
		_assert(ResourceLoader.exists("res://assets/3d/props/%s.glb" % pkey), "Blender prop %s.glb exists and imports" % pkey)
		var mesh_obj: Mesh = TrackEnvironmentBuilder._get_mesh(pkey)
		_assert(mesh_obj != null and mesh_obj.get_surface_count() >= 1, "TrackEnvironmentBuilder loads mesh for %s" % pkey)

	# 3. F1TimingTower: русский язык (нет 'LAP ') и объединённая шапка
	var tower := F1TimingTower.new()
	root.add_child(tower)
	tower.set_session_header("Red Boar • Натлан", "0:42.123", "СУХО (10%)", TRCTheme.TEXT_MUTED, "", false)
	var lap_lbl := tower.get("_lap_lbl") as Label
	tower.update_standings([], 2, 5, "GREEN", "", "--:--.---", "")
	_assert(lap_lbl != null and lap_lbl.text.contains("КРУГ") and not lap_lbl.text.contains("LAP"), "F1TimingTower displays Russian lap label without 'LAP'")
	root.remove_child(tower)
	tower.free()

	# 4. Проверка якорной раскладки HUD на 1920x1080, 1920x1200 (16:10), 2560x1080 (21:9)
	for vp_sz: Vector2 in [Vector2(1920, 1080), Vector2(1920, 1200), Vector2(2560, 1080)]:
		var tl := Rect2(Vector2(24.0, 24.0), Vector2(348.0, 480.0))
		var tr := Rect2(Vector2(vp_sz.x - 260.0, 24.0), Vector2(236.0, 210.0))
		var br_cluster := Rect2(Vector2(vp_sz.x - 466.0, vp_sz.y - 160.0), Vector2(442.0, 136.0))
		var br_tel := Rect2(Vector2(vp_sz.x - 250.0, vp_sz.y - 396.0), Vector2(226.0, 224.0))
		var vp_rect := Rect2(Vector2.ZERO, vp_sz)
		var all_inside := vp_rect.encloses(tl) and vp_rect.encloses(tr) and vp_rect.encloses(br_cluster) and vp_rect.encloses(br_tel)
		var no_overlap := (not tl.intersects(tr)) and (not br_cluster.intersects(br_tel)) and (not tr.intersects(br_tel))
		_assert(all_inside and no_overlap, "HUD anchor layout fits cleanly without overlap at %dx%d" % [int(vp_sz.x), int(vp_sz.y)])


func _test_windows_compat_quali_soft_and_ai_balance() -> void:
	# 1. GL Compatibility renderer & no FSR in GraphicsSettings
	var gfx_src := FileAccess.get_file_as_string("res://autoload/GraphicsSettings.gd")
	_assert(
		gfx_src.contains("SCALING_3D_MODE_BILINEAR") and not gfx_src.contains("SCALING_3D_MODE_FSR"),
		"GraphicsSettings uses SCALING_3D_MODE_BILINEAR without FSR"
	)
	var proj_src := FileAccess.get_file_as_string("res://project.godot")
	_assert(
		proj_src.contains('renderer/rendering_method="forward_plus"')
		and proj_src.contains("Forward Plus")
		and proj_src.contains('renderer/rendering_method.mobile="gl_compatibility"'),
		"project.godot uses Forward Plus on desktop and preserves gl_compatibility fallback"
	)

	# 2. Qualifying Q1/Q2 automatically fit Soft tires
	var sm: Node = root.get_node_or_null("SeasonManager")
	var gs: Node = root.get_node_or_null("GameState")
	if sm != null:
		var q1_cfg: RaceConfig = sm.call("build_race_config", "mondstadt", "q1", 1) as RaceConfig
		var q2_cfg: RaceConfig = sm.call("build_race_config", "mondstadt", "q2", 1) as RaceConfig
		var race_cfg: RaceConfig = sm.call("build_race_config", "mondstadt", "race", 5) as RaceConfig
		_assert(
			str(q1_cfg.player_strategy.get("start_compound", "")) == "soft"
			and str(q2_cfg.player_strategy.get("start_compound", "")) == "soft"
			and str(race_cfg.player_strategy.get("start_compound", "")) != "soft",
			"SeasonManager fits Soft tires automatically on Q1/Q2 and preserves default for Race"
		)

	# 3. AI rebalance: tight Q1 spread on racer (< 2.5s) and Kinich tutututu straight speed < player DRS+ERS
	if sm != null and gs != null:
		var prev_career := bool(gs.get("in_career_mode"))
		gs.set("in_career_mode", false)
		var empty_ids: Array[String] = []
		var q_rows: Array = sm.call("simulate_qualifying_field", "mondstadt", "racer", "q1", empty_ids)
		gs.set("in_career_mode", prev_career)
		var min_lap := 9999.0
		var max_lap := 0.0
		for row: Variant in q_rows:
			var t := float((row as Dictionary).get("lap_sec", 0.0))
			min_lap = minf(min_lap, t)
			max_lap = maxf(max_lap, t)
		var spread := max_lap - min_lap
		_assert(
			q_rows.size() >= 9 and spread > 0.1 and spread < 2.5,
			"Racer Q1 AI field spread is tight (%.2fs, target < 2.50s)" % spread
		)

		var ai_script: GDScript = load("res://scripts/ai/AIDriver.gd")
		var kinich: Node3D = ai_script.new()
		kinich.set("simulation_only", true)
		root.add_child(kinich)
		var red_boar_team: Dictionary = gs.call("get_team", "red_boar")
		kinich.call("configure", "rb_lead", "Кинич", "КИН", red_boar_team, false, "tutututu", "soft", 12)
		var kinich_straight := float(kinich.get("base_speed")) * float(kinich.get("difficulty_mult")) * float(kinich.get("_straight_speed_mult"))
		var player_base := 76.0 + 7.5 * 1.15
		var player_drs_ers := player_base * F1CarController.DRS_MANUAL_MULT * F1CarController.ERS_MANUAL_SPEED_MULT
		_assert(
			kinich_straight < player_drs_ers,
			"Kinich tutututu straight speed (%.2f) < player DRS+ERS (%.2f)" % [kinich_straight, player_drs_ers]
		)
		root.remove_child(kinich)
		kinich.free()


func _test_camera_dynamics_and_track_landmarks() -> void:
	# 1. InputMap: look_back bound to Q/V and gamepad R3
	_assert(InputMap.has_action("look_back"), "InputMap has 'look_back' action")
	if InputMap.has_action("look_back"):
		var has_q := false
		var has_v := false
		var has_r3 := false
		for ev: InputEvent in InputMap.action_get_events("look_back"):
			if ev is InputEventKey:
				var kc := (ev as InputEventKey).physical_keycode
				if kc == KEY_Q:
					has_q = true
				elif kc == KEY_V:
					has_v = true
			elif ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == JOY_BUTTON_RIGHT_STICK:
				has_r3 = true
		_assert(has_q and has_v and has_r3, "look_back bound to KEY_Q, KEY_V, and JOY_BUTTON_RIGHT_STICK")

	# 2. Dynamic cornering camera offsets
	var off_left := F1CarController.compute_dynamic_camera_offsets(F1CarController.CameraMode.CHASE, 0.8, 60.0, 0.0, 8.0, true, true, true)
	var off_disabled := F1CarController.compute_dynamic_camera_offsets(F1CarController.CameraMode.CHASE, 0.8, 60.0, 0.0, 8.0, true, true, false)
	_assert(
		float(off_left["lat_x"]) > 0.1
		and float(off_left["apex_x"]) < -0.3
		and absf(float(off_left["roll_rad"])) > 0.003
		and absf(float(off_left["roll_rad"])) <= 0.026
		and float(off_left["fov_bonus"]) > 2.0,
		"Dynamic Chase camera swings smoothly outside, looks into apex, rolls mildly, and boosts FOV on DRS+ERS"
	)
	_assert(
		is_zero_approx(float(off_disabled["lat_x"]))
		and is_zero_approx(float(off_disabled["apex_x"]))
		and is_zero_approx(float(off_disabled["roll_rad"])),
		"Dynamic camera offsets zero out cleanly when disabled"
	)

	# 2b. Asymmetric camera return damping: fast snap back to center on corner exit
	var step_dt := 1.0 / 60.0
	var in_step := F1CarController.step_camera_axis(0.0, 1.0, 4.2, 12.5, step_dt)
	var ret_step := F1CarController.step_camera_axis(1.0, 0.0, 4.2, 12.5, step_dt)
	_assert(
		(1.0 - ret_step) > in_step * 2.0,
		"Camera returns to center faster than entering turn (in=%.4f, ret_prog=%.4f)" % [in_step, 1.0 - ret_step]
	)
	var settle_val := -0.70
	for _i: int in range(15):
		settle_val = F1CarController.step_camera_axis(settle_val, 0.0, 4.2, 12.5, step_dt)
	_assert(
		absf(settle_val) < 0.04,
		"Camera corner-exit offset settles within 0.25s (rem=%.4f)" % absf(settle_val)
	)
	var rev_step := F1CarController.step_camera_axis(-0.5, 0.5, 4.2, 12.5, step_dt)
	var expected_rev := lerpf(-0.5, 0.5, 1.0 - exp(-12.5 * step_dt))
	_assert(
		is_equal_approx(rev_step, expected_rev),
		"Opposite-direction camera swing uses fast return rate (got=%.4f, exp=%.4f)" % [rev_step, expected_rev]
	)

	# 3. Look-back flips camera orientation in all 3 modes
	var car := F1CarController.new()
	root.add_child(car)
	for mode: int in [F1CarController.CameraMode.CHASE, F1CarController.CameraMode.T_CAM, F1CarController.CameraMode.BUMPER]:
		car.camera_mode = mode
		car.looking_back = false
		car.call("_snap_camera_immediately")
		var fwd_norm := (-car.camera.global_transform.basis.z).normalized()
		car.looking_back = true
		car.call("_update_camera", 0.016, 40.0, 0.0, 0.0)
		var fwd_rear := (-car.camera.global_transform.basis.z).normalized()
		_assert(fwd_norm.dot(fwd_rear) < -0.5, "look_back flips camera backward in mode %d (dot=%.2f)" % [mode, fwd_norm.dot(fwd_rear)])
	root.remove_child(car)
	car.free()

	# 4. All 41 Blender landmark GLBs exist & load via AssetResolver
	var ar: Node = root.get_node_or_null("AssetResolver")
	var expected_landmarks: Array[String] = [
		"f1_start_gantry", "f1_grandstand", "f1_marshal_post", "f1_floodlight_tower",
		"mondstadt_cathedral_citadel", "mondstadt_windmill", "mondstadt_stone_wall",
		"liyue_jade_chamber", "liyue_harbor_pavilion", "liyue_pier_gate", "liyue_junk_ship", "liyue_karst_spire", "liyue_lantern_post",
		"inazuma_tenshukaku", "inazuma_torii_gate", "inazuma_shrine_house", "inazuma_stone_lantern",
		"sumeru_akademiya_dome", "sumeru_colossal_tree", "sumeru_gazebo", "sumeru_root_arch", "sumeru_waterfall_cliff",
		"desert_deshret_mausoleum", "desert_great_pyramid", "desert_obelisk", "desert_ruin_arch",
		"fontaine_palais_mermonia", "fontaine_aqueduct", "fontaine_townhouse", "fontaine_street_lamp",
		"natlan_canyon_arch", "natlan_tribal_stand", "natlan_painted_mesa", "natlan_obsidian_totem",
		"nodkrai_lighthouse", "nodkrai_arctic_station", "nodkrai_iceberg", "nodkrai_fjord_cliff",
		"snezhnaya_cathedral", "snezhnaya_overpass_bridge", "snezhnaya_imperial_hall",
	]
	var missing_lm: Array[String] = []
	for lk: String in expected_landmarks:
		var sc: PackedScene = ar.call("load_landmark_scene_or_null", lk) as PackedScene if ar != null else null
		if sc == null:
			missing_lm.append(lk)
	_assert(missing_lm.is_empty(), "All %d Blender landmark GLBs import & load via AssetResolver (missing: %s)" % [expected_landmarks.size(), str(missing_lm)])

	# 5. All 9 tracks build cleanly with landmarks & respect GraphicsSettings LOD tiers
	var gfx: Node = root.get_node_or_null("GraphicsSettings")
	var all_tracks: Array[String] = ["mondstadt", "liyue", "inazuma", "sumeru_forest", "sumeru_desert", "fontaine", "natlan", "nodkrai", "snezhnaya"]
	for tid: String in all_tracks:
		var tb := TrackBuilder.new()
		root.add_child(tb)
		tb.build_from_track_id(tid)
		var sc_root := tb.get_node_or_null("GeneratedTrack/BiomeScenery")
		var cw_root := tb.get_node_or_null("GeneratedTrack/CustomWorld")
		if cw_root != null:
			var core_l := cw_root.get_node_or_null("WorldLayer_core") as Node3D
			var mid_l := cw_root.get_node_or_null("WorldLayer_mid") as Node3D
			var det_l := cw_root.get_node_or_null("WorldLayer_detail") as Node3D
			_assert(core_l != null and mid_l != null and det_l != null, "CustomWorld '%s' loads core/mid/detail GLB layers" % tid)
			if gfx != null and core_l != null and mid_l != null and det_l != null:
				tb.apply_graphics_settings(gfx.call("get_preset_config", "low"))
				_assert(core_l.visible and not mid_l.visible and not det_l.visible, "CustomWorld '%s' shows only core on low preset" % tid)
				tb.apply_graphics_settings(gfx.call("get_preset_config", "medium"))
				_assert(core_l.visible and mid_l.visible and not det_l.visible, "CustomWorld '%s' shows core+mid on medium preset" % tid)
				tb.apply_graphics_settings(gfx.call("get_preset_config", "high"))
				_assert(core_l.visible and mid_l.visible and det_l.visible, "CustomWorld '%s' shows all 3 layers on high preset" % tid)
		else:
			var landmark_count := 0
			var has_detail := false
			if sc_root != null:
				for ch: Node in sc_root.get_children():
					if ch.has_meta("detail_tier"):
						landmark_count += 1
						if str(ch.get_meta("detail_tier")) == "detail":
							has_detail = true
			_assert(landmark_count >= 4, "Track '%s' spawns Blender landmarks (%d found)" % [tid, landmark_count])
			if gfx != null:
				var low_cfg: Dictionary = gfx.call("get_preset_config", "low")
				tb.apply_graphics_settings(low_cfg)
				var detail_hidden := true
				if sc_root != null and has_detail:
					for ch: Node in sc_root.get_children():
						if ch.has_meta("detail_tier") and str(ch.get_meta("detail_tier")) == "detail" and (ch as Node3D).visible:
							detail_hidden = false
				_assert(detail_hidden, "Track '%s' hides 'detail' landmarks on low preset" % tid)
				var high_cfg: Dictionary = gfx.call("get_preset_config", "high")
				tb.apply_graphics_settings(high_cfg)
		root.remove_child(tb)
		tb.free()

	# 6. Hybrid CC0 Poly Haven nature pack (15 species), terrain shader, ALL 9 CustomWorlds & MultiMesh scatter
	var nature_species: Array[String] = [
		"pine_tree_01", "fir_tree_01", "island_tree_01", "tree_small_02",
		"sakura_tree_01", "autumn_tree_01", "jungle_palm_01", "jungle_canopy_01", "snow_pine_01",
		"shrub_sorrel_01", "boulder_01", "red_boulder_01", "fern_02", "dandelion_01", "wine_barrel_01",
	]
	var missing_nature: Array[String] = []
	for sp: String in nature_species:
		var np := "res://assets/3d/nature/%s.glb" % sp
		if not ResourceLoader.exists(np) or not (load(np) is PackedScene):
			missing_nature.append(sp)
	_assert(missing_nature.is_empty(), "All %d CC0 Poly Haven nature GLBs exist & load (missing: %s)" % [nature_species.size(), str(missing_nature)])

	_assert(ResourceLoader.exists("res://assets/shaders/terrain_detail.gdshader") and (load("res://assets/shaders/terrain_detail.gdshader") is Shader), "terrain_detail.gdshader loads cleanly")

	for tid: String in all_tracks:
		var sp_path := "res://data/worlds/%s_scatter.json" % tid
		var sf := FileAccess.open(sp_path, FileAccess.READ)
		_assert(sf != null, "%s_scatter.json exists and opens" % tid)
		if sf != null:
			var ps: Variant = JSON.parse_string(sf.get_as_text())
			sf.close()
			var tot_s := 0
			if ps is Dictionary:
				for k: Variant in (ps as Dictionary).keys():
					var arr: Variant = (ps as Dictionary).get(k, [])
					if arr is Array:
						tot_s += (arr as Array).size()
			_assert(tot_s >= 600, "%s_scatter.json contains >= 600 instances (got %d)" % [tid, tot_s])
		var tb_w := TrackBuilder.new()
		root.add_child(tb_w)
		tb_w.build_from_track_id(tid)
		var ws_r := tb_w.get_node_or_null("GeneratedTrack/CustomWorld/WorldScatter")
		_assert(ws_r != null and ws_r.get_child_count() >= 4, "Track '%s' spawns >= 4 GPU-instanced WorldScatter MultiMeshInstance3D nodes (got %d)" % [tid, ws_r.get_child_count() if ws_r != null else 0])
		root.remove_child(tb_w)
		tb_w.free()

	var rs_f := FileAccess.open("res://scenes/race/RaceScene.gd", FileAccess.READ)
	if rs_f != null:
		var rs_src := rs_f.get_as_text()
		rs_f.close()
		_assert(rs_src.contains("GROW_DIRECTION_BEGIN") and not rs_src.contains("Камера: сзади [C] • Назад [Q/V]"), "RaceScene HUD _driver_cluster uses GROW_DIRECTION_BEGIN and compact _cam_label")


func _count_scene_triangles(node: Node) -> int:
	var total := 0
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si: int in range(mi.mesh.get_surface_count()):
				var arr := mi.mesh.surface_get_arrays(si)
				if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] is PackedInt32Array:
					total += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
				elif arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] is PackedVector3Array:
					total += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	for ch: Node in node.get_children():
		total += _count_scene_triangles(ch)
	return total


func _test_tier_a_tracks_and_budgets() -> void:
	var all_tracks: Array[String] = [
		"mondstadt", "liyue", "inazuma", "sumeru_forest", "sumeru_desert",
		"fontaine", "natlan", "nodkrai", "snezhnaya",
	]
	var small_species: Array[String] = ["shrub_sorrel_01", "fern_02", "dandelion_01", "wine_barrel_01", "grass_clump_01"]
	var layer_limits: Dictionary = {"core": 60000, "mid": 40000, "detail": 25000}

	for tid: String in all_tracks:
		# 1. Terrain JSON schema
		var td_v: Variant = _read_json("res://data/tracks/%s.json" % tid)
		_assert(td_v is Dictionary, "Tier A: %s.json loads" % tid)
		if not (td_v is Dictionary):
			continue
		var td := td_v as Dictionary
		var wall_offset := float(td.get("wall_offset", 11.5))
		var terr_v: Variant = td.get("terrain", null)
		var terr_ok := terr_v is Dictionary
		if terr_ok:
			var terr := terr_v as Dictionary
			var base_v: Variant = terr.get("base", null)
			terr_ok = (base_v is Dictionary) and str((base_v as Dictionary).get("tex", "")) != ""
			for ln: String in ["base", "rock", "detail"]:
				var lv: Variant = terr.get(ln, null)
				if lv is Dictionary:
					var hx := str((lv as Dictionary).get("tint", ""))
					if not hx.is_valid_html_color():
						terr_ok = false
		_assert(terr_ok, "Tier A: %s terrain schema & tints valid" % tid)

		# 2. GLB triangle budgets & non-empty mid/detail layers
		for lname: String in ["core", "mid", "detail"]:
			var glb_path := "res://assets/3d/worlds/%s_%s.glb" % [tid, lname]
			var packed := load(glb_path) as PackedScene
			var tri_count := 0
			if packed != null:
				var inst := packed.instantiate()
				tri_count = _count_scene_triangles(inst)
				inst.free()
			var max_t := int(layer_limits[lname])
			var min_t := 13 if lname != "core" else 1000
			_assert(tri_count >= min_t and tri_count <= max_t, "Tier A: %s_%s tris in [%d, %d] (got %d)" % [tid, lname, min_t, max_t, tri_count])

		# 3. Scatter budgets & track/pit clearance
		var sc_v: Variant = _read_json("res://data/worlds/%s_scatter.json" % tid)
		var tb := TrackBuilder.new()
		root.add_child(tb)
		tb.build_from_track_id(tid, true)
		var tot_s := 0
		var sm_s := 0
		var min_lat_seen := 9999.0
		var pit_hits := 0
		if sc_v is Dictionary:
			var sc := sc_v as Dictionary
			for sp_k: Variant in sc.keys():
				var sp_name := str(sp_k)
				var items_v: Variant = sc.get(sp_k, [])
				if not (items_v is Array):
					continue
				var is_sm := sp_name in small_species
				for entry_v: Variant in (items_v as Array):
					if not (entry_v is Array) or (entry_v as Array).size() < 3:
						continue
					var e := entry_v as Array
					var wp := Vector3(float(e[0]), 0.0, float(e[2]))
					tot_s += 1
					if is_sm:
						sm_s += 1
					var lat_signed := tb.get_lateral_offset_at(wp)
					var lat := absf(lat_signed)
					if lat < min_lat_seen:
						min_lat_seen = lat
					# TrackBuilder.is_on_pit_lane has no outer bound (> 9.2); check actual physical pit corridor [9.2, 42.0]
					if tb.is_on_pit_lane(wp) and lat_signed < 42.0:
						pit_hits += 1
		root.remove_child(tb)
		tb.free()
		_assert(
			tot_s <= 2600 and sm_s <= 1200 and min_lat_seen >= wall_offset + 4.0 and pit_hits == 0,
			"Tier A: %s scatter ok (tot=%d<=2600, small=%d<=1200, min_lat=%.2f>=%.2f, pit_hits=%d)" % [tid, tot_s, sm_s, min_lat_seen, wall_offset + 4.0, pit_hits]
		)

	# 4. Graceful fallback when splat textures are missing
	var fb_mat := TrackMaterialLibrary.get_terrain_splat_material("_test_missing_fallback", {
		"base": {"tex": "__missing__", "tint": "#888888", "uv": 0.04},
		"rock": {"tex": "__missing__", "tint": "#666666", "uv": 0.03},
		"detail": {"tex": "__missing__", "tint": "#999999", "uv": 0.05},
	})
	_assert(
		fb_mat != null
		and fb_mat.get_shader_parameter("has_base_albedo") == false
		and fb_mat.get_shader_parameter("has_rock_albedo") == false
		and fb_mat.get_shader_parameter("has_detail_albedo") == false,
		"Tier A: terrain_splat gracefully falls back without textures"
	)

	# 5. Release gate check: debug/test/simulation UI buttons gated behind OS.is_debug_build()
	for gate_info: Array in [
		["res://scenes/weekend/WeekendHub.gd", "Симуляция"],
		["res://scenes/race/RaceScene.gd", "Тест: Вызвать дождь шамачурлов"],
		["res://scenes/multiplayer/MultiplayerLobby.gd", "Сервер релея (Render / локальный тест)"],
	]:
		var g_path := str(gate_info[0])
		var g_label := str(gate_info[1])
		var gf := FileAccess.open(g_path, FileAccess.READ)
		var g_ok := false
		if gf != null:
			var g_src := gf.get_as_text()
			gf.close()
			var pos := g_src.find(g_label)
			if pos > 0:
				var before := g_src.substr(maxi(0, pos - 220), mini(220, pos))
				g_ok = before.contains("OS.is_debug_build()")
		_assert(g_ok, "Release gate: '%s' in %s is gated by OS.is_debug_build()" % [g_label, g_path.get_file()])


func _test_v121_bugfixes() -> void:
	# 1. terrain_splat.gdshader sampler budget <= 6 (OpenGL 3.3 safe)
	var sf := FileAccess.open("res://assets/shaders/terrain_splat.gdshader", FileAccess.READ)
	var sampler_count := 0
	if sf != null:
		var src := sf.get_as_text()
		sf.close()
		for line: String in src.split("\n"):
			if line.strip_edges().begins_with("uniform sampler2D "):
				sampler_count += 1
	_assert(sampler_count > 0 and sampler_count <= 6, "v121: terrain_splat.gdshader uses <= 6 sampler2D uniforms (got %d)" % sampler_count)

	# 2. GraphicsSettings gl_compatibility safety (no rescale flicker, no unsupported FXAA/TAA)
	var gfx: Node = root.get_node("GraphicsSettings")
	var low_cfg: Dictionary = gfx.call("get_preset_config", "low")
	var med_cfg: Dictionary = gfx.call("get_preset_config", "medium")
	var high_cfg: Dictionary = gfx.call("get_preset_config", "high")
	var ultra_cfg: Dictionary = gfx.call("get_preset_config", "ultra")
	_assert(
		int(low_cfg.get("screen_space_aa", -1)) == Viewport.SCREEN_SPACE_AA_DISABLED
		and is_equal_approx(float(low_cfg.get("render_scale", 0.0)), 1.0)
		and is_equal_approx(float(med_cfg.get("render_scale", 0.0)), 1.0)
		and (not bool(high_cfg.get("use_taa", true)))
		and (not bool(ultra_cfg.get("use_taa", true))),
		"v121: GraphicsSettings disables rescale/FXAA/TAA in gl_compatibility"
	)

	# 3. Camera near plane >= 0.2 for better 24-bit depth precision
	var car_tmp := F1CarController.new()
	root.add_child(car_tmp)
	_assert(car_tmp.camera != null and car_tmp.camera.near >= 0.2, "v121: F1CarController camera.near >= 0.2 (got %.2f)" % (car_tmp.camera.near if car_tmp.camera != null else -1.0))
	root.remove_child(car_tmp)
	car_tmp.free()

	# 4. Inazuma MW_Terrain casts no shadow even on high preset; WorldScatter visibility_range_end == 0.0
	var tb_ina := TrackBuilder.new()
	root.add_child(tb_ina)
	tb_ina.build_from_track_id("inazuma")
	tb_ina.apply_graphics_settings(high_cfg)
	var mw_terr := tb_ina.get_node_or_null("GeneratedTrack/CustomWorld/WorldLayer_core")
	var terrain_no_shadow := true
	var saw_terrain := false
	if mw_terr != null:
		for mi_v: Node in mw_terr.find_children("*", "MeshInstance3D", true, false):
			if String(mi_v.name).contains("MW_Terrain"):
				saw_terrain = true
				if (mi_v as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
					terrain_no_shadow = false
	var scatter_root := tb_ina.get_node_or_null("GeneratedTrack/CustomWorld/WorldScatter")
	var scatter_no_pop := true
	var saw_scatter := false
	if scatter_root != null:
		for ch: Node in scatter_root.get_children():
			if ch is MultiMeshInstance3D:
				saw_scatter = true
				if not is_zero_approx((ch as MultiMeshInstance3D).visibility_range_end):
					scatter_no_pop = false
	root.remove_child(tb_ina)
	tb_ina.free()
	_assert(saw_terrain and terrain_no_shadow, "v121: MW_Terrain has cast_shadow OFF on high preset")
	_assert(saw_scatter and scatter_no_pop, "v121: WorldScatter MultiMeshes disable visibility_range_end popping")

	# 5. Slipstream rectangular wake geometry checks
	var race_script := load("res://scenes/race/RaceScene.gd") as GDScript
	var rival_xf := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -20.0)) # facing -Z
	var p_center := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -8.0)) # 12m behind, 0m lat -> true
	var p_edge := Transform3D(Basis.IDENTITY, Vector3(2.0, 0.0, -2.0)) # 18m behind, 2m lat -> true
	var p_pit := Transform3D(Basis.IDENTITY, Vector3(10.0, 0.0, -10.0)) # 10m behind, +10m lat (dist 14.1m < 26m) -> false
	var p_close := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -18.0)) # 2m behind -> false
	var p_far := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 12.0)) # 32m behind -> false
	var p_ahead := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -30.0)) # ahead of rival -> false
	var p_opp := Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, -8.0)) # opposite heading -> false
	_assert(bool(race_script.call("is_in_slipstream_wake", p_center, rival_xf)), "v121: slipstream true directly behind rival (12m)")
	_assert(bool(race_script.call("is_in_slipstream_wake", p_edge, rival_xf)), "v121: slipstream true inside rectangular wake (18m, 2m lat)")
	_assert(not bool(race_script.call("is_in_slipstream_wake", p_pit, rival_xf)), "v121: slipstream false for lateral pit-lane rival (+10m lat)")
	_assert(not bool(race_script.call("is_in_slipstream_wake", p_close, rival_xf)), "v121: slipstream false when too close (2m)")
	_assert(not bool(race_script.call("is_in_slipstream_wake", p_far, rival_xf)), "v121: slipstream false when too far (32m)")
	_assert(not bool(race_script.call("is_in_slipstream_wake", p_ahead, rival_xf)), "v121: slipstream false when player is ahead of rival")
	_assert(not bool(race_script.call("is_in_slipstream_wake", p_opp, rival_xf)), "v121: slipstream false when facing opposite direction")

	# 6. Sumeru Desert night lighting & emissive DRS zones
	var sd_v: Variant = _read_json("res://data/tracks/sumeru_desert.json")
	_assert(
		sd_v is Dictionary
		and float((sd_v as Dictionary).get("sun_energy", 0.0)) >= 0.85
		and float((sd_v as Dictionary).get("ambient_energy", 0.0)) >= 0.65,
		"v121: sumeru_desert.json has brightened night sun_energy & ambient_energy"
	)
	var tb_sd := TrackBuilder.new()
	root.add_child(tb_sd)
	tb_sd.build_from_track_id("sumeru_desert")
	var road_mi := tb_sd.get_node_or_null("GeneratedTrack/RoadMesh") as MeshInstance3D
	var road_winding_ok := false
	var road_tangents_ok := false
	if road_mi != null and road_mi.mesh != null and road_mi.mesh.get_surface_count() > 0:
		var r_arr := road_mi.mesh.surface_get_arrays(0)
		var r_verts: Variant = r_arr[Mesh.ARRAY_VERTEX] if r_arr.size() > Mesh.ARRAY_VERTEX else null
		var r_tangs: Variant = r_arr[Mesh.ARRAY_TANGENT] if r_arr.size() > Mesh.ARRAY_TANGENT else null
		if r_verts is PackedVector3Array and (r_verts as PackedVector3Array).size() >= 3:
			var rv := r_verts as PackedVector3Array
			road_winding_ok = (rv[2] - rv[0]).cross(rv[1] - rv[0]).y > 0.0
		if r_tangs is PackedFloat32Array and (r_tangs as PackedFloat32Array).size() > 0:
			road_tangents_ok = true
	var drs_mi := tb_sd.get_node_or_null("GeneratedTrack/DRSLinesMesh") as MeshInstance3D
	var drs_mat := drs_mi.material_override as StandardMaterial3D if drs_mi != null else null
	var sc_node := tb_sd.get_node_or_null("GeneratedTrack/BiomeScenery")
	var flood_lights := 0
	if sc_node != null:
		for ch: Node in sc_node.get_children():
			if ch is OmniLight3D and bool(ch.get_meta("floodlight_omni", false)):
				flood_lights += 1
	root.remove_child(tb_sd)
	tb_sd.free()
	_assert(road_winding_ok and road_tangents_ok, "v121: RoadMesh has CW upward winding and generated tangents")
	_assert(
		drs_mat != null and drs_mat.emission_enabled and drs_mat.emission_energy_multiplier >= 1.2,
		"v121: sumeru_desert DRSLinesMesh has emission enabled (>= 1.2)"
	)
	_assert(flood_lights >= 8, "v121: sumeru_desert spawns 8 direct floodlight OmniLight3Ds (got %d)" % flood_lights)


func _test_v122_visual_polish() -> void:
	var gs := root.get_node_or_null("/root/GraphicsSettings")
	_assert(gs != null, "v122: GraphicsSettings autoload exists")
	if gs == null:
		return

	# 1. GraphicsSettings presets include all 5 polish keys scaled by quality
	var req_keys: Array[String] = [
		"contact_shadows", "volumetric_floodlights", "racing_particles",
		"color_grade_enabled", "speed_lines_enabled",
	]
	for p_id: String in ["low", "medium", "high", "ultra"]:
		var cfg := gs.call("get_preset_config", p_id) as Dictionary
		var ok := true
		for k: String in req_keys:
			if not cfg.has(k):
				ok = false
		_assert(ok, "v122: preset '%s' has all 5 visual polish keys" % p_id)
	var low_cfg := gs.call("get_preset_config", "low") as Dictionary
	_assert(
		bool(low_cfg.get("contact_shadows", false))
		and not bool(low_cfg.get("volumetric_floodlights", true))
		and str(low_cfg.get("racing_particles", "")) == "off"
		and not bool(low_cfg.get("color_grade_enabled", true))
		and not bool(low_cfg.get("speed_lines_enabled", true)),
		"v122: low preset enables only cheap contact_shadows and disables heavy effects"
	)

	# 2. F1CarVisual ContactShadow exists and toggles visibility
	var vis := F1CarVisual.new()
	root.add_child(vis)
	var cs := vis.get_node_or_null("ContactShadow") as MeshInstance3D
	_assert(cs != null and cs.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "v122: F1CarVisual has ContactShadow with cast_shadow OFF")
	vis.set_contact_shadow_visible(false)
	var toggled_off := (cs != null and not cs.visible)
	vis.set_contact_shadow_visible(true)
	var toggled_on := (cs != null and cs.visible)
	root.remove_child(vis)
	vis.free()
	_assert(toggled_off and toggled_on, "v122: F1CarVisual.set_contact_shadow_visible toggles cleanly")

	# 3. F1CarController racing particles respond to quality presets
	var car := F1CarController.new()
	root.add_child(car)
	var p_spray := car.get_node_or_null("RainSprayParticles") as CPUParticles3D
	var p_spark := car.get_node_or_null("SparkParticles") as CPUParticles3D
	var p_smoke := car.get_node_or_null("TireSmokeParticles") as CPUParticles3D
	var all_exist := (p_spray != null and p_spark != null and p_smoke != null)
	car.apply_graphics_settings(low_cfg)
	var low_hidden := all_exist and (not p_spray.visible and not p_spark.visible and not p_smoke.visible)
	car.apply_graphics_settings(gs.call("get_preset_config", "high") as Dictionary)
	var high_visible := all_exist and (p_spray.visible and p_spark.visible and p_smoke.visible)
	root.remove_child(car)
	car.free()
	_assert(all_exist and low_hidden and high_visible, "v122: racing particles exist, hide on low, show on high")

	# 4. Floodlight volumetric beams on sumeru_desert toggle with preset
	var tb := TrackBuilder.new()
	root.add_child(tb)
	tb.build_from_track_id("sumeru_desert")
	var beams: Array[MeshInstance3D] = []
	var sc := tb.get_node_or_null("GeneratedTrack/BiomeScenery")
	if sc != null:
		for ch: Node in sc.get_children():
			if ch is MeshInstance3D and bool(ch.get_meta("floodlight_beam", false)):
				beams.append(ch as MeshInstance3D)
	tb.apply_graphics_settings(low_cfg)
	var beams_hidden_low := beams.size() >= 4
	for b: MeshInstance3D in beams:
		if b.visible:
			beams_hidden_low = false
	tb.apply_graphics_settings(gs.call("get_preset_config", "medium") as Dictionary)
	var beams_visible_med := beams.size() >= 4
	for b: MeshInstance3D in beams:
		if not b.visible:
			beams_visible_med = false
	root.remove_child(tb)
	tb.free()
	_assert(beams.size() >= 4, "v122: sumeru_desert spawns >= 4 floodlight volumetric beams (got %d)" % beams.size())
	_assert(beams_hidden_low and beams_visible_med, "v122: floodlight beams hidden on low, visible on medium")

	# 5. All 9 tracks define valid color_grade block
	var track_ids: Array[String] = [
		"mondstadt", "liyue", "inazuma", "sumeru_forest",
		"sumeru_desert", "fontaine", "natlan", "nodkrai", "snezhnaya",
	]
	var cg_ok := true
	for tid: String in track_ids:
		var tv: Variant = _read_json("res://data/tracks/%s.json" % tid)
		if not (tv is Dictionary) or not ((tv as Dictionary).get("color_grade", null) is Dictionary):
			cg_ok = false
			continue
		var cg: Dictionary = (tv as Dictionary)["color_grade"]
		if not (cg.has("brightness") and cg.has("contrast") and cg.has("saturation")):
			cg_ok = false
	_assert(cg_ok, "v122: all 9 track JSON files define valid color_grade block")

	# 6. SpeedLinesOverlay visibility gating
	var sl := SpeedLinesOverlay.new()
	root.add_child(sl)
	sl.update_speed_lines(0.5, 100.0, false, false, true)
	var sl_slow := not sl.visible
	sl.update_speed_lines(0.5, 310.0, true, true, false)
	var sl_disabled := not sl.visible
	sl.update_speed_lines(0.5, 310.0, true, true, true)
	var sl_fast := sl.visible
	root.remove_child(sl)
	sl.free()
	_assert(sl_slow and sl_disabled and sl_fast, "v122: SpeedLinesOverlay gates visibility by speed & enabled flag")

	# 7. Asphalt dry color/roughness continuity across set_wetness_visual(0.0)
	var tb_dry := TrackBuilder.new()
	root.add_child(tb_dry)
	tb_dry.build_from_track_id("sumeru_desert")
	var road_mat := tb_dry.get("_road_mat") as StandardMaterial3D
	var dry_col := road_mat.albedo_color if road_mat != null else Color.BLACK
	var dry_rgh := road_mat.roughness if road_mat != null else -1.0
	tb_dry.set_wetness_visual(0.0)
	var dry_unchanged := (
		road_mat != null
		and dry_col.is_equal_approx(road_mat.albedo_color)
		and absf(dry_rgh - road_mat.roughness) < 0.001
	)
	tb_dry.set_wetness_visual(1.0)
	var wet_darker := (
		road_mat != null
		and road_mat.albedo_color.get_luminance() < dry_col.get_luminance()
		and road_mat.roughness <= 0.30
	)
	root.remove_child(tb_dry)
	tb_dry.free()
	_assert(dry_unchanged and wet_darker, "v122: asphalt dry color/roughness unchanged at wetness=0.0, darkens+glosses at 1.0")

	# 8. AI cornering floor and bounded yaw-rate smoothing on Fontaine
	var tb_fon := TrackBuilder.new()
	root.add_child(tb_fon)
	tb_fon.build_from_track_id("fontaine")
	var ai_bot := AIDriver.new()
	ai_bot.track_builder = tb_fon
	root.add_child(ai_bot)
	ai_bot.configure("yaw_test", "Yaw Bot", "YAW", {"id": "fontaine_arrows", "stats": {"speed": 8, "downforce": 8}, "colors": {"primary": "#2563EB"}}, false, "tutututu", "soft", 5)
	var min_cf := 1.0
	for k: int in range(100):
		min_cf = minf(min_cf, ai_bot.compute_corner_factor(float(k) / 100.0))
	ai_bot.progress = 0.05
	ai_bot.current_speed = 65.0
	ai_bot.lat_vel = 0.0
	ai_bot.sync_transform_from_progress(0.0)
	var start_q := ai_bot.global_transform.basis.get_rotation_quaternion()
	ai_bot.progress = 0.55 # large jump simulating sudden heading change
	ai_bot.sync_transform_from_progress(0.016)
	var step_ang := start_q.angle_to(ai_bot.global_transform.basis.get_rotation_quaternion())
	root.remove_child(ai_bot)
	ai_bot.free()
	root.remove_child(tb_fon)
	tb_fon.free()
	_assert(min_cf <= 0.45, "v122: AI slows deeper in Fontaine tight corners (min_cf=%.2f <= 0.45)" % min_cf)
	_assert(step_ang < 0.12, "v122: AI sync_transform_from_progress(0.016) caps per-frame yaw step (%.3f rad < 0.12)" % step_ang)


func _test_v123_water_ai_drivatar() -> void:
	var gs := root.get_node_or_null("/root/GraphicsSettings")
	_assert(gs != null, "v123: GraphicsSettings present")
	if gs == null:
		return

	# 1. Realistic water shader on Fontaine MW_Water meshes
	var tb_w := TrackBuilder.new()
	root.add_child(tb_w)
	tb_w.build_from_track_id("fontaine")
	var water_meshes: Array[MeshInstance3D] = []
	for m: Node in tb_w.find_children("*", "MeshInstance3D", true, false):
		if bool(m.get_meta("is_water_surface", false)):
			water_meshes.append(m as MeshInstance3D)
	var water_ok := not water_meshes.is_empty()
	var low_static := true
	var high_anim := true
	for wm: MeshInstance3D in water_meshes:
		if not (wm.material_override is ShaderMaterial):
			water_ok = false
	tb_w.apply_graphics_settings(gs.call("get_preset_config", "low") as Dictionary)
	for wm: MeshInstance3D in water_meshes:
		if wm.material_override is ShaderMaterial:
			if bool((wm.material_override as ShaderMaterial).get_shader_parameter("animate_waves")):
				low_static = false
	tb_w.apply_graphics_settings(gs.call("get_preset_config", "high") as Dictionary)
	for wm: MeshInstance3D in water_meshes:
		if wm.material_override is ShaderMaterial:
			if not bool((wm.material_override as ShaderMaterial).get_shader_parameter("animate_waves")):
				high_anim = false

	# 2. Backward-pass AI speed profile on Fontaine
	var prof_min := 999.0
	var prof_max := 0.0
	for k: int in range(256):
		var v := tb_w.get_ai_optimal_speed_at(float(k) / 256.0)
		prof_min = minf(prof_min, v)
		prof_max = maxf(prof_max, v)
	root.remove_child(tb_w)
	tb_w.free()
	_assert(water_ok and low_static and high_anim, "v123: Fontaine MW_Water uses water shader, static on low, animated on high (count=%d)" % water_meshes.size())
	_assert(prof_min > 25.0 and prof_min < 55.0 and prof_max > 80.0, "v123: AI backward-pass profile valid on Fontaine (min=%.1f, max=%.1f m/s)" % [prof_min, prof_max])

	# 3. Drivatar recorder -> build -> save -> load -> sample roundtrip
	var rec := DrivatarSystem.create_lap_recorder("mondstadt", "Tester", "soft", 0.0)
	for i: int in range(200):
		var p := float(i) / 200.0
		DrivatarSystem.record_sample(rec, p, sin(p * TAU) * 3.5, 65.0 + cos(p * TAU) * 15.0, 0.0 if i % 20 != 0 else 0.7)
	var prof := DrivatarSystem.build_profile_dict(rec, 22.5)
	var build_ok := (
		str(prof.get("schema", "")) == DrivatarSystem.SCHEMA_VERSION
		and (prof.get("samples", []) as Array).size() == 200
	)
	var sample := DrivatarSystem.sample_drivatar(prof, 0.25)
	var sample_ok := bool(sample.get("valid", false)) and absf(float(sample.get("lane", 0.0)) - 3.5) < 0.2
	var tmp_dir := "/tmp/trc_drivatar_test"
	var saved_path := DrivatarSystem.save_profile(prof, tmp_dir)
	var save_ok := saved_path != "" and FileAccess.file_exists(saved_path)
	if save_ok:
		DirAccess.remove_absolute(saved_path)
	_assert(build_ok and sample_ok and save_ok, "v123: DrivatarSystem record/build/sample/save roundtrip ok")
	_assert(str(ProjectSettings.get_setting("rendering/gl_compatibility/driver.windows", "")) == "opengl3_angle", "v123: Windows gl_compatibility uses opengl3_angle (Direct3D 11) to avoid Intel OpenGL 3.3 flicker")

	# 4. Pit-lane Fast Lane queue must ignore finished player & yielding Working Lane bots
	var fl_bot := AIDriver.new()
	fl_bot.simulation_only = true
	fl_bot.progress = 0.015
	fl_bot.lane_offset = TrackBuilder.PIT_FAST_LANE_X
	fl_bot.current_speed = 18.0
	var yield_bot := AIDriver.new()
	yield_bot.simulation_only = true
	yield_bot.yielding_pit_release = true
	yield_bot.progress = 0.018
	yield_bot.lane_offset = 16.0
	yield_bot.current_speed = 0.0
	var finished_player := {
		"finished": true,
		"in_pit_stop": true,
		"on_pit_lane": false,
		"lane_offset": 0.0,
		"progress": 0.02,
		"speed": 0.0,
	}
	var q_spd := fl_bot.call("_limit_speed_for_fast_lane_queue", [fl_bot, yield_bot], finished_player, 1000.0, 22.2) as float
	fl_bot.free()
	yield_bot.free()
	_assert(is_equal_approx(q_spd, 22.2), "v123: Fast Lane bot ignores finished player & yielding Working Lane bot (spd=%.1f)" % q_spd)

	# 5. /bandasha prank audio assets & non-destructive max-volume override
	_assert(
		ResourceLoader.exists("res://assets/audio/sfx/prank_shocked.wav")
		and ResourceLoader.exists("res://assets/audio/music/prank_truba_upala.ogg"),
		"v123: prank audio files (shocked + truba_upala) exist"
	)
	var am := root.get_node_or_null("/root/AudioManager")
	if am != null:
		var prev_master := float(am.get("master_volume"))
		var prev_music := float(am.get("music_volume"))
		am.call("set_prank_max_volume", true)
		am.call("set_prank_max_volume", false)
		_assert(
			is_equal_approx(float(am.get("master_volume")), prev_master)
			and is_equal_approx(float(am.get("music_volume")), prev_music),
			"v123: AudioManager.set_prank_max_volume preserves saved user volumes"
		)

	# 6. v1.3.1 MP flexible rules roundtrip, bots toggle & start payload extraction
	var rc := RaceConfig.new()
	rc.mp_rules = {
		"collisions_enabled": false,
		"invincible_car": true,
		"tire_wear_mult": 0.0,
		"drs_enabled": false,
		"ers_mode": "infinite",
		"bots_enabled": false,
	}
	var rc_back := RaceConfig.from_dict(rc.to_dict())
	_assert(
		not bool(rc_back.mp_rules.get("collisions_enabled", true))
		and bool(rc_back.mp_rules.get("invincible_car", false))
		and is_zero_approx(float(rc_back.mp_rules.get("tire_wear_mult", 1.0)))
		and not bool(rc_back.mp_rules.get("drs_enabled", true))
		and str(rc_back.mp_rules.get("ers_mode", "")) == "infinite"
		and not bool(rc_back.mp_rules.get("bots_enabled", true)),
		"v131: RaceConfig.mp_rules roundtrips cleanly"
	)
	var nm_script := load("res://autoload/NetworkManager.gd") as GDScript
	var roster_nobots: Array = nm_script.call("build_multiplayer_roster", [
		{"peer_id": 1, "name": "Host", "team_id": "barbatos_williams", "compound": "soft"},
		{"peer_id": 2, "name": "Guest", "team_id": "liyue_jade", "compound": "medium"},
	], gs.get_parent().get_node_or_null("/root/GameState").call("get_all_teams") if gs != null else [], false)
	_assert(roster_nobots.size() == 2, "v131: build_multiplayer_roster(..., false) excludes AI bots (got %d)" % roster_nobots.size())
	var parsed_cfg: RaceConfig = nm_script.call("build_race_config_from_start_payload", {
		"settings": {"track_id": "mondstadt", "laps": 5, "weather_mode": "dry", "difficulty": "racer"},
		"weather_plan": {"mode": "dry", "mp_rules": {"collisions_enabled": false, "ers_mode": "infinite", "tire_wear_mult": 2.0}},
		"roster": roster_nobots,
	}, 1)
	_assert(
		not bool(parsed_cfg.mp_rules.get("collisions_enabled", true))
		and str(parsed_cfg.mp_rules.get("ers_mode", "")) == "infinite"
		and is_equal_approx(float(parsed_cfg.mp_rules.get("tire_wear_mult", 1.0)), 2.0),
		"v131: build_race_config_from_start_payload extracts mp_rules from weather_plan"
	)
	var all_t: Array = gs.get_parent().get_node_or_null("/root/GameState").call("get_all_teams") if gs != null else []
	var two_humans := [
		{"peer_id": 1, "name": "Host", "team_id": "barbatos_williams", "compound": "soft"},
		{"peer_id": 2, "name": "Guest", "team_id": "liyue_jade", "compound": "medium"},
	]
	var roster_3bots: Array = nm_script.call("build_multiplayer_roster", two_humans, all_t, true, 3)
	var roster_cap10: Array = nm_script.call("build_multiplayer_roster", two_humans, all_t, true, 20)
	_assert(
		roster_3bots.size() == 5 and roster_cap10.size() == 10,
		"v131: custom bot_count=3 gives 5 cars, bot_count=20 caps at 10"
	)
	var custom_lap_cfg: RaceConfig = nm_script.call("build_race_config_from_start_payload", {
		"settings": {"track_id": "mondstadt", "laps": 5, "weather_mode": "dry", "difficulty": "racer"},
		"weather_plan": {"mode": "dry", "mp_rules": {"custom_laps": 25}},
		"roster": roster_3bots,
	}, 1)
	_assert(custom_lap_cfg.laps == 25, "v131: custom_laps=25 overrides cfg.laps cleanly (got %d)" % custom_lap_cfg.laps)
	_assert(
		TireSystem.is_two_compound_rule_violated(["medium"], true, 5)
		and not TireSystem.is_two_compound_rule_violated(["medium", "hard"], true, 5)
		and not TireSystem.is_two_compound_rule_violated(["medium", "inter"], true, 5)
		and not TireSystem.is_two_compound_rule_violated(["medium"], false, 5)
		and not TireSystem.is_two_compound_rule_violated(["medium"], true, 2),
		"v131: mandatory 2-compound tire rule enforces dry compounds, waives wet/disabled/<3 laps"
	)


func _test_forward_plus_graphics_upgrade() -> void:
	var gfx: Node = root.get_node_or_null("GraphicsSettings")
	_assert(gfx != null, "Forward+: GraphicsSettings autoload exists")
	if gfx == null:
		return

	var prev_state: Dictionary = gfx.call("to_dict") as Dictionary
	var low_cfg: Dictionary = gfx.call("get_preset_config", "low")
	var med_cfg: Dictionary = gfx.call("get_preset_config", "medium")
	var high_cfg: Dictionary = gfx.call("get_preset_config", "high")
	var ultra_cfg: Dictionary = gfx.call("get_preset_config", "ultra")

	var med_dist := float(med_cfg.get("shadow_distance", 0.0))
	var high_dist := float(high_cfg.get("shadow_distance", 0.0))
	var ultra_dist := float(ultra_cfg.get("shadow_distance", 0.0))
	_assert(
		med_dist >= 200.0 and med_dist <= 250.0
		and is_equal_approx(high_dist, 300.0)
		and ultra_dist >= 350.0 and ultra_dist <= 400.0,
		"Forward+: balanced shadow distances (med=%.0f, high=%.0f, ultra=%.0f)" % [med_dist, high_dist, ultra_dist]
	)
	_assert(
		(not bool(low_cfg.get("ssao", true))) and (not bool(low_cfg.get("ssil", true)))
		and (not bool(med_cfg.get("ssao", true))) and (not bool(med_cfg.get("ssil", true)))
		and bool(high_cfg.get("ssao", false)) and bool(high_cfg.get("ssil", false))
		and bool(ultra_cfg.get("ssao", false)) and bool(ultra_cfg.get("ssil", false)),
		"Forward+: SSAO/SSIL disabled on low/medium and enabled on high/ultra"
	)

	var env := Environment.new()
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	gfx.call("set_preset", "high", false)
	gfx.call("apply_to_scene", env, sun, null, null)
	_assert(
		sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		and is_equal_approx(sun.directional_shadow_fade_start, 0.8),
		"Forward+: DirectionalLight3D uses PSSM 4 splits with fade_start=0.8"
	)

	var wc := WeatherController.new()
	root.add_child(wc)
	wc.track_wetness = 0.0
	wc.apply_environment_wetness(env, low_cfg)
	var ssr_low := env.ssr_enabled
	wc.apply_environment_wetness(env, med_cfg)
	var ssr_med := env.ssr_enabled
	wc.apply_environment_wetness(env, high_cfg)
	var ssr_high_dry := env.ssr_enabled
	wc.track_wetness = 0.5
	wc.apply_environment_wetness(env, high_cfg)
	var ssr_high_wet := env.ssr_enabled
	wc.track_wetness = 0.0
	wc.apply_environment_wetness(env, ultra_cfg)
	var ssr_ultra_dry := env.ssr_enabled
	_assert(
		(not ssr_low) and (not ssr_med) and (not ssr_high_dry) and ssr_high_wet and ssr_ultra_dry,
		"Forward+: WeatherController enables SSR cleanly on wet high & ultra only"
	)
	root.remove_child(wc)
	wc.free()

	var tb := TrackBuilder.new()
	root.add_child(tb)
	tb.build_from_track_id("mondstadt")
	var road_mi := tb.get_node_or_null("GeneratedTrack/RoadMesh") as MeshInstance3D
	var curb_mi := tb.get_node_or_null("GeneratedTrack/CurbPrimaryMesh") as MeshInstance3D
	var gnd_mi := tb.get_node_or_null("GeneratedTrack/Ground/GroundMesh") as MeshInstance3D
	var grid_mmi := tb.get_node_or_null("GeneratedTrack/StartGridMarkings") as MultiMeshInstance3D
	var probe := tb.get_node_or_null("GeneratedTrack/StartGantry/StartStraightReflectionProbe") as ReflectionProbe
	var road_mat := tb.get("_road_mat") as StandardMaterial3D
	_assert(
		road_mat != null
		and road_mat.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		and road_mi != null and road_mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		and curb_mi != null and curb_mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		and gnd_mi != null and gnd_mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"Forward+: RoadMesh uses anisotropic filtering and flat track meshes disable cast_shadow"
	)
	_assert(
		grid_mmi != null and grid_mmi.multimesh != null and grid_mmi.multimesh.instance_count == 30,
		"Forward+: StartGridMarkings batched into MultiMeshInstance3D (30 instances)"
	)
	tb.apply_graphics_settings(low_cfg)
	var probe_low_vis := probe != null and probe.visible
	tb.apply_graphics_settings(high_cfg)
	var probe_high_vis := probe != null and probe.visible
	_assert(
		probe != null and (not probe_low_vis) and probe_high_vis,
		"Forward+: StartStraightReflectionProbe hidden on low, visible on high"
	)
	tb.set_wetness_visual(1.0)
	var wet_coat := road_mat != null and road_mat.clearcoat_enabled
	tb.set_wetness_visual(0.0)
	var dry_coat := road_mat != null and road_mat.clearcoat_enabled
	_assert(
		wet_coat and (not dry_coat),
		"Forward+: wet asphalt enables clearcoat at wetness=1.0 and disables at wetness=0.0"
	)
	root.remove_child(tb)
	tb.free()
	root.remove_child(sun)
	sun.free()

	var vis := F1CarVisual.new()
	root.add_child(vis)
	var car_clearcoat_ok := false
	var prim_mats: Array = vis.get("_glb_primary_mats") as Array
	if not prim_mats.is_empty():
		var m0 := prim_mats[0] as StandardMaterial3D
		car_clearcoat_ok = m0 != null and m0.clearcoat_enabled
	else:
		var pm := vis.get("_primary_mat") as StandardMaterial3D
		car_clearcoat_ok = pm != null and pm.clearcoat_enabled
	_assert(car_clearcoat_ok, "Forward+: F1CarVisual livery material enables clearcoat")
	root.remove_child(vis)
	vis.free()

	gfx.call("from_dict", prev_state)
	gfx.call("apply_all", false)


func _test_stage2_visual_upgrade() -> void:
	# 1. road_surface.gdshader loads cleanly
	_assert(
		ResourceLoader.exists("res://assets/shaders/road_surface.gdshader")
		and (load("res://assets/shaders/road_surface.gdshader") is Shader),
		"Stage2: road_surface.gdshader exists and loads as Shader"
	)

	# 2. GraphicsSettings keys for Stage 2
	var gfx: Node = root.get_node_or_null("GraphicsSettings")
	_assert(gfx != null, "Stage2: GraphicsSettings autoload present")
	if gfx == null:
		return
	var prev_state: Dictionary = gfx.call("to_dict") as Dictionary
	var low_cfg: Dictionary = gfx.call("get_preset_config", "low")
	var med_cfg: Dictionary = gfx.call("get_preset_config", "medium")
	var high_cfg: Dictionary = gfx.call("get_preset_config", "high")
	_assert(
		(not bool(low_cfg.get("road_shader", true)))
		and is_zero_approx(float(low_cfg.get("camera_juice_scale", 1.0)))
		and int(low_cfg.get("skidmark_max_segments", -1)) == 0
		and bool(med_cfg.get("road_shader", false))
		and bool(high_cfg.get("road_shader", false))
		and int(high_cfg.get("skidmark_max_segments", 0)) >= 320,
		"Stage2: GraphicsSettings presets expose road_shader, camera_juice_scale, skidmark_max_segments"
	)

	# 3. Road shader active on medium/high, StandardMaterial3D fallback on low, wetness uniform synced
	var tb := TrackBuilder.new()
	root.add_child(tb)
	tb.build_from_track_id("mondstadt")
	var road_mi := tb.get_node_or_null("GeneratedTrack/RoadMesh") as MeshInstance3D
	tb.apply_graphics_settings(low_cfg)
	var low_is_std := road_mi != null and road_mi.material_override is StandardMaterial3D
	tb.apply_graphics_settings(high_cfg)
	var high_is_sh := road_mi != null and road_mi.material_override is ShaderMaterial
	var wc := WeatherController.new()
	root.add_child(wc)
	wc.track_wetness = 0.65
	wc.apply_road_wetness(tb)
	var wet_param := -1.0
	if high_is_sh:
		wet_param = float((road_mi.material_override as ShaderMaterial).get_shader_parameter("wetness"))
	_assert(
		low_is_std and high_is_sh and absf(wet_param - 0.65) < 0.01,
		"Stage2: RoadMesh uses ShaderMaterial on high, falls back on low, syncs wetness (%.2f)" % wet_param
	)
	root.remove_child(wc)
	wc.free()
	root.remove_child(tb)
	tb.free()

	# 4. SkidmarkRibbon ring-buffer limit & low-preset disable
	var skid := SkidmarkRibbon.new()
	root.add_child(skid)
	skid.configure(12)
	for k: int in range(20):
		var xf := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -float(k) * 1.2))
		skid.update_from_car(xf, 140.0, 8.5, 0.0, true, "asphalt", 0.0)
	var capped_ok := skid.get_visible_segment_count() == 12
	skid.configure(0)
	var disabled_ok := skid.get_visible_segment_count() == 0
	root.remove_child(skid)
	skid.free()
	_assert(capped_ok and disabled_ok, "Stage2: SkidmarkRibbon caps ring buffer at max_segments and hides at 0")

	# 5. F1CarVisual rain-light HDR blink
	var vis := F1CarVisual.new()
	root.add_child(vis)
	vis.set_rain_light_active(true)
	var bl_mat := vis.get("_brake_light_mat") as StandardMaterial3D
	var rain_peak := bl_mat.emission_energy_multiplier if bl_mat != null else 0.0
	vis.set_rain_light_active(false)
	var idle_e := bl_mat.emission_energy_multiplier if bl_mat != null else 0.0
	root.remove_child(vis)
	vis.free()
	_assert(
		rain_peak > 1.35 and idle_e < 1.0,
		"Stage2: F1CarVisual rain-light peaks above HDR threshold (%.2f) and restores idle (%.2f)" % [rain_peak, idle_e]
	)

	# 6. TeamSelect showroom CoolRimLight & clearcoated ShowroomFloor
	var ts_packed := load("res://scenes/menu/TeamSelect.tscn") as PackedScene
	if ts_packed != null:
		var ts_inst := ts_packed.instantiate()
		root.add_child(ts_inst)
		var cool_rim := ts_inst.find_child("CoolRimLight", true, false) as DirectionalLight3D
		var sr_floor := ts_inst.find_child("ShowroomFloor", true, false) as MeshInstance3D
		var sr_floor_mat := sr_floor.material_override as StandardMaterial3D if sr_floor != null else null
		_assert(
			cool_rim != null and sr_floor_mat != null and sr_floor_mat.clearcoat_enabled,
			"Stage2: TeamSelect showroom has CoolRimLight and clearcoated ShowroomFloor"
		)
		root.remove_child(ts_inst)
		ts_inst.free()

	gfx.call("from_dict", prev_state)
	gfx.call("apply_all", false)


func _test_ai_rebalance_stage2() -> void:
	var sm: Node = root.get_node_or_null("SeasonManager")
	var gs: Node = root.get_node_or_null("GameState")
	_assert(sm != null and gs != null, "AI Rebalance: SeasonManager and GameState present")
	if sm == null or gs == null:
		return

	var prev_diff := str(gs.get("difficulty"))
	var prev_career := bool(gs.get("in_career_mode"))
	var prev_upg: Dictionary = (gs.get("car_upgrades") as Dictionary).duplicate(true)
	var prev_round := int(sm.get("current_round"))

	sm.set("current_round", 0)
	gs.set("in_career_mode", false)
	gs.set("difficulty", "rookie")
	var rookie_gold := float((sm.call("get_practice_targets") as Dictionary)["gold"])
	gs.set("difficulty", "racer")
	var racer_gold := float((sm.call("get_practice_targets") as Dictionary)["gold"])
	gs.set("difficulty", "tutututu")
	var tutu_gold := float((sm.call("get_practice_targets") as Dictionary)["gold"])
	_assert(
		tutu_gold < racer_gold - 1.0 and racer_gold < rookie_gold - 1.0,
		"AI Rebalance: practice gold scales with difficulty (tutu=%.1fs < racer=%.1fs < rookie=%.1fs)" % [tutu_gold, racer_gold, rookie_gold]
	)

	gs.set("in_career_mode", true)
	gs.set("difficulty", "tutututu")
	gs.set("car_upgrades", {"speed": 3, "downforce": 0, "tire_wear": 0, "ers_capacity": 0})
	var r0_bonus: Dictionary = sm.call("get_ai_season_upgrade_bonus", "red_boar", 0) as Dictionary
	_assert(
		float(r0_bonus.get("speed", 0.0)) >= 0.40 and float(r0_bonus.get("speed", 0.0)) <= 0.50,
		"AI Rebalance: career Round 0 AI mirrors player upgrades on tutututu (bonus=%.2f)" % float(r0_bonus.get("speed", 0.0))
	)

	gs.set("in_career_mode", false)
	var empty_ids: Array[String] = []
	var q_tutu: Array = sm.call("simulate_qualifying_field", "mondstadt", "tutututu", "q1", empty_ids)
	q_tutu.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["lap_sec"]) < float(b["lap_sec"])
	)
	var pole_tutu := float((q_tutu[0] as Dictionary)["lap_sec"]) if not q_tutu.is_empty() else 99.0
	var q2_tutu: Array = sm.call("simulate_qualifying_field", "mondstadt", "tutututu", "q2", empty_ids)
	q2_tutu.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["lap_sec"]) < float(b["lap_sec"])
	)
	var pole_q2 := float((q2_tutu[0] as Dictionary)["lap_sec"]) if not q2_tutu.is_empty() else 99.0
	_assert(
		pole_tutu >= 21.9 and pole_tutu <= 23.0 and absf(pole_tutu - tutu_gold) <= 0.7 and pole_q2 >= 21.7 and pole_q2 <= 22.9,
		"AI Rebalance: Mondstadt tutututu pole matches practice gold (gold=%.2fs, Q1=%.2fs, Q2=%.2fs)" % [tutu_gold, pole_tutu, pole_q2]
	)

	sm.set("current_round", prev_round)
	gs.set("difficulty", prev_diff)
	gs.set("in_career_mode", prev_career)
	gs.set("car_upgrades", prev_upg)


func _test_mp_collisions_and_pit_reset() -> void:
	# 1. Pit-lane R reset exploit guard on mondstadt
	var tb := TrackBuilder.new()
	root.add_child(tb)
	tb.build_from_track_id("mondstadt", true)
	var race_script := load("res://scenes/race/RaceScene.gd") as GDScript

	var pit_box_xf := tb.get_transform_at_progress(0.0)
	var pit_box_pos := pit_box_xf.origin + pit_box_xf.basis.x * 18.5
	var blocked_res: Dictionary = race_script.call("compute_reset_transform", tb, pit_box_pos, true, true)
	_assert(bool(blocked_res.get("blocked", false)), "PitReset: blocked during active pit stop")

	var pit_res: Dictionary = race_script.call("compute_reset_transform", tb, pit_box_pos, false, true)
	var pit_lat := tb.get_lateral_offset_at((pit_res["xf"] as Transform3D).origin)
	_assert(
		(not bool(pit_res.get("blocked", true)))
		and bool(pit_res.get("on_pit", false))
		and pit_lat >= 11.0,
		"PitReset: resetting on pit lane keeps car inside pit lane (lat=%.2f)" % pit_lat
	)

	var ramp_xf := tb.get_transform_at_progress(0.095)
	var ramp_pos := ramp_xf.origin + ramp_xf.basis.x * 12.0
	var ramp_res: Dictionary = race_script.call("compute_reset_transform", tb, ramp_pos, false, false)
	var ramp_lat := tb.get_lateral_offset_at((ramp_res["xf"] as Transform3D).origin)
	_assert(
		(not bool(ramp_res.get("blocked", true)))
		and bool(ramp_res.get("on_pit", false))
		and ramp_lat >= 9.0,
		"PitReset: resetting on pit exit ramp keeps car in pit corridor (lat=%.2f)" % ramp_lat
	)

	var main_xf := tb.get_transform_at_progress(0.30)
	var main_pos := main_xf.origin + main_xf.basis.x * 2.0
	var main_res: Dictionary = race_script.call("compute_reset_transform", tb, main_pos, false, false)
	var main_lat := tb.get_lateral_offset_at((main_res["xf"] as Transform3D).origin)
	_assert(
		(not bool(main_res.get("blocked", true)))
		and (not bool(main_res.get("on_pit", true)))
		and absf(main_lat) < 0.5,
		"PitReset: resetting on main track returns to track centerline (lat=%.2f)" % main_lat
	)
	root.remove_child(tb)
	tb.free()

	# 2. MP collisions_enabled=false propagation & fallback
	var nm_script := load("res://autoload/NetworkManager.gd") as GDScript
	var cfg_wp: RaceConfig = nm_script.call("build_race_config_from_start_payload", {
		"settings": {"track_id": "mondstadt", "laps": 5, "weather_mode": "dry", "difficulty": "racer", "mp_rules": {}},
		"weather_plan": {"mode": "dry", "mp_rules": {"collisions_enabled": false}},
		"roster": [],
	}, 1)
	_assert(not bool(cfg_wp.mp_rules.get("collisions_enabled", true)), "MP Collisions: empty settings.mp_rules does not shadow weather_plan.mp_rules.collisions_enabled=false")

	var cfg_fb: RaceConfig = nm_script.call("build_race_config_from_start_payload", {
		"settings": {"track_id": "mondstadt", "laps": 5, "weather_mode": "dry", "difficulty": "racer"},
		"weather_plan": {"mode": "dry"},
		"roster": [],
	}, 1, {"collisions_enabled": false})
	_assert(not bool(cfg_fb.mp_rules.get("collisions_enabled", true)), "MP Collisions: fallback_rules preserves collisions_enabled=false when payload omits mp_rules")

	var rs_src := FileAccess.get_file_as_string("res://scenes/race/RaceScene.gd")
	_assert(
		rs_src.contains("if cols_on:\n\t\t\tvar bot_incidents := AIDriver.resolve_bot_overlaps")
		and rs_src.contains("func _on_ai_contact(ai_driver: Node, speed_mps: float) -> void:\n\tif not _are_car_collisions_enabled():")
		and rs_src.contains("bot.ghost_mode = not _are_car_collisions_enabled()"),
		"MP Collisions: bot overlaps, steward penalties, and promoted bots respect collisions_enabled"
	)


func _test_gamepad_menu_navigation() -> void:
	# 1. InputMap gamepad menu bindings
	var expected_joy: Dictionary = {
		"ui_accept": JOY_BUTTON_A,
		"ui_cancel": JOY_BUTTON_B,
		"ui_up": JOY_BUTTON_DPAD_UP,
		"ui_down": JOY_BUTTON_DPAD_DOWN,
		"ui_left": JOY_BUTTON_DPAD_LEFT,
		"ui_right": JOY_BUTTON_DPAD_RIGHT,
		"menu_tab_prev": JOY_BUTTON_LEFT_SHOULDER,
		"menu_tab_next": JOY_BUTTON_RIGHT_SHOULDER,
	}
	for act_name: String in expected_joy.keys():
		var ev := InputEventJoypadButton.new()
		ev.button_index = expected_joy[act_name]
		_assert(
			InputMap.has_action(act_name) and InputMap.action_has_event(act_name, ev),
			"GamepadNav: InputMap '%s' has joypad button %d" % [act_name, int(expected_joy[act_name])]
		)

	# 2. SceneRouter.menu_nav exists and runs while paused
	var sr := root.get_node_or_null("SceneRouter")
	_assert(sr != null and sr.get("menu_nav") != null, "GamepadNav: SceneRouter.menu_nav initialized")
	if sr == null or sr.get("menu_nav") == null:
		return
	var nav := sr.get("menu_nav") as Node
	_assert(nav.process_mode == Node.PROCESS_MODE_ALWAYS, "GamepadNav: menu_nav uses PROCESS_MODE_ALWAYS")

	# 3. Focusable discovery & scope stack push/pop on key screens/modals
	var nav_script := load("res://scripts/ui/MenuControllerNav.gd") as GDScript
	var mm_ps := load("res://scenes/menu/MainMenu.tscn") as PackedScene
	if mm_ps != null:
		var mm := mm_ps.instantiate()
		root.add_child(mm)
		var f_mm: Control = nav_script.call("find_first_focusable", mm, true)
		_assert(f_mm != null, "GamepadNav: MainMenu exposes focusable control")
		root.remove_child(mm)
		mm.free()

	var sm_script := load("res://scripts/ui/SettingsModal.gd") as GDScript
	var sm_modal: Control = sm_script.new()
	root.add_child(sm_modal)
	var f_sm: Control = nav_script.call("find_first_focusable", sm_modal, true)
	_assert(f_sm != null and int(nav.call("get_active_scope_count")) >= 1, "GamepadNav: SettingsModal registers scope & has focusable control")
	root.remove_child(sm_modal)
	sm_modal.free()
	_assert(int(nav.call("get_active_scope_count")) == 0, "GamepadNav: SettingsModal unregisters scope on exit")

	var sl_script := load("res://scripts/ui/SaveLoadModal.gd") as GDScript
	var sl_modal: Control = sl_script.new("load")
	root.add_child(sl_modal)
	_assert(nav_script.call("find_first_focusable", sl_modal, true) != null, "GamepadNav: SaveLoadModal exposes focusable control")
	root.remove_child(sl_modal)
	sl_modal.free()

	var tut_script := load("res://scripts/ui/TutorialModal.gd") as GDScript
	var tut_modal: Control = tut_script.new()
	root.add_child(tut_modal)
	_assert(nav_script.call("find_first_focusable", tut_modal, true) != null, "GamepadNav: TutorialModal exposes focusable control")
	root.remove_child(tut_modal)
	tut_modal.free()
