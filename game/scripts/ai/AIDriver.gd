class_name AIDriver
extends Node3D
## ИИ-соперник на трассе: движение по сплайну, обгоны, износ шин и пит-стопы.

signal lap_completed(driver: AIDriver, lap_num: int, lap_time: float)
signal finished_race(driver: AIDriver)

var driver_id: String = ""
var display_name: String = ""
var short_code: String = "BOT"
var team_id: String = ""
var team_color: Color = Color.WHITE
var is_teammate: bool = false

var track_builder: TrackBuilder = null
var damage_system: DamageSystem
var tire_system: TireSystem
var car_visual: F1CarVisual
var engine_audio_3d: OpponentEngineAudio3D = null

var base_speed: float = 64.0
var difficulty_mult: float = 0.96
var progress: float = 0.98
var current_lap: int = 0
var total_progress: float = -0.02
var total_race_time: float = 0.0
var current_lap_time: float = 0.0
var best_lap_sec: float = 0.0
var finished: bool = false
var finish_time: float = 0.0
var penalties_sec: int = 0
var start_grid_pos: int = 1

var lane_offset: float = 0.0
var target_lane_offset: float = 0.0
var planned_pit_lap: int = 3
var in_pit_stop: bool = false
var waiting_in_pit_queue: bool = false
var yielding_pit_release: bool = false
var pit_timer: float = 0.0
var pit_requested: bool = false
var pit_repair_wings: bool = false
var pit_stops_count: int = 0
var current_speed: float = 0.0
var lat_vel: float = 0.0
var is_braking_hard: bool = false
var contact_warnings: int = 0

var base_ers_capacity: float = 100.0
var ers_charge: float = 100.0
var ers_active: bool = false

# Характеристики болида и профиль нации
var stat_speed: float = 7.0
var stat_downforce: float = 7.0
var stat_tire_care: float = 7.0
var stat_ers: float = 7.0
var _straight_speed_mult: float = 1.0
var _corner_speed_bonus: float = 0.0
var _accel_mult: float = 1.0
var _brake_mult: float = 1.0
var _wet_pace_bonus: float = 0.0
var _tire_care_effective: float = 7.5
var _apex_bias: float = 0.88
var _overtake_aggression: float = 0.60
var _ers_deploy_threshold: float = 0.15
var _driver_line_bias: float = 0.0

var simulation_only: bool = false
var qualifying_mode: bool = false
var ghost_mode: bool = false

var _controls_locked: bool = true
var _target_laps: int = 5
var _lane_timer: float = 0.0
var _exiting_pit: bool = false
var _yield_wait_timer: float = 0.0
var _launch_reaction_timer: float = 0.0
var _last_contact_ms: int = -10000
var _drivatar_profile: Dictionary = {}
var _drivatar_loaded: bool = false


func _ready() -> void:
	damage_system = DamageSystem.new()
	damage_system.name = "DamageSystem"
	add_child(damage_system)

	tire_system = TireSystem.new()
	tire_system.name = "TireSystem"
	add_child(tire_system)

	if not simulation_only:
		car_visual = F1CarVisual.new()
		car_visual.name = "Visual"
		add_child(car_visual)

		var body := StaticBody3D.new()
		body.name = "AICollider"
		body.set_meta("ai_driver", self)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.54, 0.85, 4.20)
		col.shape = box
		col.position = Vector3(0, 0.50, -0.10)
		body.add_child(col)
		add_child(body)

		engine_audio_3d = OpponentEngineAudio3D.new()
		engine_audio_3d.name = "OpponentEngineAudio3D"
		add_child(engine_audio_3d)


func configure(
	p_driver_id: String,
	p_name: String,
	p_code: String,
	p_team: Dictionary,
	p_is_teammate: bool,
	p_difficulty: String,
	p_start_compound: String,
	p_target_laps: int
) -> void:
	driver_id = p_driver_id
	display_name = p_name
	short_code = p_code
	team_id = str(p_team.get("id", ""))
	is_teammate = p_is_teammate
	_target_laps = p_target_laps
	visible = true
	_set_collider_enabled(true)

	var colors: Dictionary = p_team.get("colors", {})
	team_color = Color.from_string(str(colors.get("primary", "#64748B")), Color.GRAY)
	if car_visual != null:
		car_visual.apply_team_colors(colors)

	var stats: Dictionary = p_team.get("stats", {})
	stat_speed = float(stats.get("speed", 7))
	stat_downforce = float(stats.get("downforce", 7))
	stat_tire_care = float(stats.get("tire_care", 7))
	stat_ers = float(stats.get("ers", 7))
	base_speed = 75.5 + stat_speed * 0.78 + stat_downforce * 0.24
	base_ers_capacity = 90.0 + stat_ers * 2.5
	ers_charge = base_ers_capacity
	ers_active = false
	_apply_nation_profile(p_team)
	_driver_line_bias = float((abs(driver_id.hash()) % 9) - 4) * 0.055

	match p_difficulty:
		"rookie":
			difficulty_mult = 0.87
		"tutututu":
			difficulty_mult = 1.050
		_:
			difficulty_mult = 0.995

	# Лидер Red Boar Racing чуть быстрее на любой сложности для вайба «ТУТУТУТУ»
	if team_id == "red_boar":
		difficulty_mult += 0.008

	var max_pit_lap := maxi(1, _target_laps - 1)
	var tire_pit_shift := clampi(int(round((stat_tire_care - 7.5) * 0.35)), -1, 1)
	match p_start_compound:
		"soft":
			planned_pit_lap = clampi(maxi(2, int(round(float(_target_laps) * 0.30)) + tire_pit_shift), 1, max_pit_lap)
		"hard":
			planned_pit_lap = clampi(maxi(2, int(round(float(_target_laps) * 0.65)) + tire_pit_shift), 1, max_pit_lap)
		_:
			planned_pit_lap = clampi(maxi(2, int(round(float(_target_laps) * 0.50)) + tire_pit_shift), 1, max_pit_lap)

	tire_system.reset(p_start_compound)
	if car_visual != null:
		car_visual.set_tire_compound(p_start_compound)
	if damage_system != null:
		damage_system.reset_all()
	pit_repair_wings = false
	contact_warnings = 0
	penalties_sec = 0
	_last_contact_ms = -10000
	lat_vel = 0.0
	is_braking_hard = false
	ghost_mode = false


func place_on_grid(grid_slot: int) -> void:
	if track_builder == null:
		return
	start_grid_pos = grid_slot + 1
	var xf := track_builder.get_start_transform(grid_slot)
	global_transform = xf
	reset_physics_interpolation()
	progress = track_builder.get_progress_at(xf.origin)
	current_lap = 0
	visible = true
	total_progress = progress - 1.0
	lane_offset = -2.6 if (grid_slot % 2 == 0) else 2.6
	target_lane_offset = lane_offset
	current_speed = 0.0
	_launch_reaction_timer = 0.0


func set_controls_locked(locked: bool) -> void:
	if not locked and _controls_locked and current_lap == 0 and total_race_time < 0.1:
		_launch_reaction_timer = randf_range(0.20, 0.25)
	_controls_locked = locked


func is_on_pit_lane() -> bool:
	return lane_offset > 9.2 and (progress >= 0.935 or progress <= 0.085)


func needs_wing_repair() -> bool:
	if damage_system == null:
		return false
	var warn_count := 0
	for w_id: String in ["front_wing_left", "front_wing_right", "rear_wing"]:
		var st := damage_system.get_state(w_id)
		if st == "critical":
			return true
		if st == "warning":
			warn_count += 1
	return warn_count >= 2


func has_any_wing_damage() -> bool:
	if damage_system == null:
		return false
	for w_id: String in ["front_wing_left", "front_wing_right", "rear_wing"]:
		if damage_system.get_state(w_id) != "ok":
			return true
	return false


func apply_contact_damage(local_normal: Vector3, impact_speed: float, bypass_cooldown: bool = false) -> String:
	if damage_system == null:
		return ""
	return damage_system.apply_impact(local_normal, impact_speed, bypass_cooldown)


func make_steward_snapshot() -> Dictionary:
	return {
		"id": driver_id,
		"progress": progress,
		"lane_offset": lane_offset,
		"lat_vel": lat_vel,
		"fwd_speed": current_speed,
		"brake_val": 0.85 if is_braking_hard else 0.0,
		"braking": is_braking_hard,
	}


func _apply_nation_profile(_p_team: Dictionary) -> void:
	_straight_speed_mult = 1.0 + (stat_speed - 7.5) * 0.004
	_corner_speed_bonus = (stat_downforce - 7.5) * 0.008
	_accel_mult = 1.0 + (stat_speed - 7.5) * 0.018
	_brake_mult = 1.0 + (stat_downforce - 7.5) * 0.022
	_wet_pace_bonus = 0.0
	_tire_care_effective = stat_tire_care
	_apex_bias = 0.88
	_overtake_aggression = 0.60
	_ers_deploy_threshold = 0.16

	match team_id:
		"barbatos_williams":
			# Мондштадт: пушечная максималка на прямых, мягче в медленных поворотах
			_straight_speed_mult += 0.018
			_corner_speed_bonus -= 0.008
			_apex_bias = 0.84
			_overtake_aggression = 0.65
		"liyue_jade":
			# Ли Юэ: мощный двигатель и выход из поворотов
			_straight_speed_mult += 0.022
			_accel_mult += 0.06
			_tire_care_effective -= 0.35
			_apex_bias = 0.87
			_overtake_aggression = 0.62
		"narukami_electro":
			# Инадзума: короли дождя и мгновенный ERS-отклик
			_wet_pace_bonus = 0.070
			_ers_deploy_threshold = 0.10
			_straight_speed_mult += 0.004
			_corner_speed_bonus += 0.016
			_apex_bias = 0.90
		"akademiya_green":
			# Сумеру (Лес): берегут резину лучше всех, ровный расчетливый пилотаж
			_tire_care_effective = stat_tire_care * 1.15 + 0.6
			_straight_speed_mult += 0.0
			_corner_speed_bonus += 0.014
			_apex_bias = 0.91
			_overtake_aggression = 0.45
		"deshret_papaya":
			# Сумеру (Пустыня): сбалансированная скорость в средних и быстрых связках
			_straight_speed_mult += 0.012
			_corner_speed_bonus += 0.018
			_apex_bias = 0.89
			_overtake_aggression = 0.72
		"fontaine_arrows":
			# Фонтейн: максимальный прижим, позднее торможение, самый острый апекс
			_corner_speed_bonus += 0.028
			_brake_mult += 0.09
			_apex_bias = 0.94
			_straight_speed_mult -= 0.004
			_overtake_aggression = 0.68
		"red_boar":
			# Натлан: сбалансированный топ-пакет, мощный разгон и обгоны
			_straight_speed_mult += 0.006
			_corner_speed_bonus += 0.012
			_accel_mult += 0.03
			_brake_mult += 0.03
			_apex_bias = 0.92
			_overtake_aggression = 0.86
		"fatui_haas":
			# Снежная: агрессивные дайвбомбы и позднее торможение
			_brake_mult += 0.08
			_wet_pace_bonus = 0.025
			_overtake_aggression = 0.92
			_apex_bias = 0.86
			_tire_care_effective -= 0.45
		"nodkrai_gp":
			# Нод-Край: сильный темп на мокрой и холодной трассе, ровный баланс
			_wet_pace_bonus = 0.045
			_corner_speed_bonus += 0.020
			_straight_speed_mult += 0.010
			_apex_bias = 0.90


func compute_optimal_racing_line(prog: float, max_lane: float) -> float:
	if track_builder == null or max_lane <= 0.1:
		return 0.0
	var c_prev := track_builder.get_signed_curvature_at(prog - 0.020)
	var c_now := track_builder.get_signed_curvature_at(prog)
	var c_near := track_builder.get_signed_curvature_at(prog + 0.022)
	var c_mid := track_builder.get_signed_curvature_at(prog + 0.048)
	var c_far := track_builder.get_signed_curvature_at(prog + 0.075)

	var k_prev := float(c_prev["curvature"])
	var k_now := float(c_now["curvature"])
	var k_near := float(c_near["curvature"])
	var k_mid := float(c_mid["curvature"])
	var k_far := float(c_far["curvature"])

	var s_prev := float(c_prev["inner_side"])
	var s_now := float(c_now["inner_side"])
	var s_near := float(c_near["inner_side"])
	var s_mid := float(c_mid["inner_side"])
	var s_far := float(c_far["inner_side"])

	var target := _driver_line_bias
	if k_now > 0.07 and s_now != 0.0:
		# Пик поворота: цепляем внутренний апекс
		var w := clampf((k_now - 0.06) / 0.18, 0.35, 1.0)
		target = s_now * max_lane * _apex_bias * w
	elif k_near > 0.07 and s_near != 0.0:
		# Вход в поворот: смещаемся наружу, либо начинаем нырять к апексу
		var w := clampf((k_near - 0.06) / 0.18, 0.25, 1.0)
		if k_now > 0.04 and s_now == s_near:
			target = s_near * max_lane * _apex_bias * 0.72 * w
		else:
			target = -s_near * max_lane * 0.78 * w
	elif k_prev > 0.07 and s_prev != 0.0:
		# Выход из поворота: распускаем болид на внешний край
		var w := clampf((k_prev - 0.06) / 0.18, 0.20, 0.95)
		target = -s_prev * max_lane * 0.72 * w
	elif k_mid > 0.08 and s_mid != 0.0:
		# Подготовка к следующему повороту
		var w := clampf((k_mid - 0.07) / 0.20, 0.15, 0.85)
		target = -s_mid * max_lane * 0.70 * w
	elif k_far > 0.09 and s_far != 0.0:
		var w := clampf((k_far - 0.08) / 0.22, 0.10, 0.55)
		target = -s_far * max_lane * 0.50 * w

	return clampf(target, -max_lane * 0.94, max_lane * 0.94)


func compute_corner_factor(prog: float) -> float:
	if track_builder == null:
		return 1.0
	var c0 := track_builder.get_curvature_at(prog)
	var c1 := track_builder.get_curvature_at(prog + 0.016)
	var c2 := track_builder.get_curvature_at(prog + 0.034)
	var c3 := track_builder.get_curvature_at(prog + 0.056)
	var eff := maxf(maxf(c0, c1 * 0.94), maxf(c2 * 0.78, c3 * 0.52))
	var base_cf := clampf(1.0 - maxf(0.0, eff - 0.025) * 1.15 - maxf(0.0, eff - 0.18) * 0.65, 0.34, 1.0)
	if eff > 0.04:
		var corner_severity := clampf((eff - 0.04) / 0.22, 0.0, 1.0)
		base_cf = clampf(base_cf + _corner_speed_bonus * corner_severity, 0.32, 1.0)
	return base_cf


func sync_transform_from_progress(delta: float = 0.0) -> void:
	if track_builder == null:
		return
	var xf := track_builder.get_transform_at_progress(progress)
	var target_pos := xf.origin + xf.basis.x * lane_offset
	target_pos.y = 0.025
	if delta <= 0.0 or simulation_only:
		global_transform = Transform3D(xf.basis, target_pos)
		return
	var spline_fwd := -xf.basis.z
	var travel_fwd := (spline_fwd * maxf(current_speed, 8.0) + xf.basis.x * clampf(lat_vel, -9.0, 9.0)).normalized()
	var target_basis := Basis.looking_at(travel_fwd, Vector3.UP)
	var cur_q := global_transform.basis.get_rotation_quaternion()
	var tgt_q := target_basis.get_rotation_quaternion()
	var ang := cur_q.angle_to(tgt_q)
	var max_step := clampf(2.8 + (1.0 - clampf(current_speed / 85.0, 0.0, 1.0)) * 1.4, 2.4, 4.2) * delta
	var frac := 1.0 if ang < 0.0005 else minf(1.0, max_step / ang)
	global_transform = Transform3D(Basis(cur_q.slerp(tgt_q, frac)), target_pos)


func simulate_qualifying_hotlap(
	p_track: TrackBuilder,
	p_team: Dictionary,
	p_difficulty: String,
	p_is_teammate: bool = false,
	pace_mult: float = 1.0,
	dt: float = 0.025
) -> float:
	if p_track == null:
		return 60.0
	track_builder = p_track
	qualifying_mode = true
	configure(
		"sim_%s" % str(p_team.get("id", "bot")),
		"Sim",
		"SIM",
		p_team,
		p_is_teammate,
		p_difficulty,
		"soft",
		3
	)
	difficulty_mult *= pace_mult
	progress = 0.90
	current_lap = 0
	total_progress = -0.10
	total_race_time = 0.0
	current_lap_time = 0.0
	best_lap_sec = 0.0
	finished = false
	_set_collider_enabled(true)
	current_speed = 46.0
	lane_offset = 0.0
	target_lane_offset = 0.0
	planned_pit_lap = 99
	pit_requested = false
	in_pit_stop = false
	waiting_in_pit_queue = false
	yielding_pit_release = false
	_exiting_pit = false
	ers_charge = base_ers_capacity
	ers_active = false
	set_controls_locked(false)
	_launch_reaction_timer = 0.0
	sync_transform_from_progress()

	var track_len := p_track.get_track_length()
	for _step: int in range(3600):
		step_ai(dt, 0.0, false, global_position, [], {})
		if current_lap >= 2 and best_lap_sec > 5.0:
			var overshoot := (progress * track_len) / maxf(10.0, current_speed)
			return maxf(10.0, best_lap_sec - clampf(overshoot, 0.0, dt))
	return 60.0


func step_ai(delta: float, track_wetness: float, is_raining: bool, player_pos: Vector3, all_bots: Array = [], player_state: Dictionary = {}) -> void:
	if _controls_locked or track_builder == null:
		return
	if finished:
		current_speed = 0.0
		visible = false
		if engine_audio_3d != null:
			engine_audio_3d.update_opponent_audio(0.0, false)
		return

	total_race_time += delta
	current_lap_time += delta

	if _launch_reaction_timer > 0.0:
		_launch_reaction_timer = maxf(0.0, _launch_reaction_timer - delta)
		return

	var track_len := track_builder.get_track_length()

	# Обработка пит-стопа в боксе
	if in_pit_stop:
		pit_timer -= delta
		current_speed = 0.0
		waiting_in_pit_queue = false
		lane_offset = lerpf(lane_offset, TrackBuilder.PIT_BOX_X, clampf(delta * 6.0, 0.0, 1.0))
		sync_transform_from_progress(0.0)
		if pit_timer <= 0.0:
			in_pit_stop = false
			pit_requested = false
			yielding_pit_release = true
			_yield_wait_timer = 0.0
			pit_stops_count += 1
			var next_comp := "inter"
			if not is_raining and track_wetness <= 0.4:
				match tire_system.compound:
					"soft":
						next_comp = "hard" if current_lap < _target_laps - 2 else "medium"
					"hard":
						next_comp = "soft" if current_lap >= _target_laps - 2 else "medium"
					"medium":
						next_comp = "hard" if current_lap < _target_laps - 2 else "soft"
					_:
						next_comp = "medium"
			tire_system.change_compound(next_comp)
			if car_visual != null:
				car_visual.set_tire_compound(next_comp)
			if pit_repair_wings and damage_system != null:
				damage_system.repair_all()
			pit_repair_wings = false
		return

	# Уступление дороги при выезде из бокса в Fast Lane (Safe Pit Release)
	if yielding_pit_release:
		_yield_wait_timer += delta
		target_lane_offset = TrackBuilder.PIT_BOX_X
		lane_offset = lerpf(lane_offset, target_lane_offset, clampf(delta * 6.0, 0.0, 1.0))
		if _is_fast_lane_busy(all_bots, player_state, track_len) and _yield_wait_timer < 2.5:
			current_speed = 0.0
			sync_transform_from_progress()
			return
		yielding_pit_release = false
		_exiting_pit = true

	waiting_in_pit_queue = false

	# Решение о пит-стопе: дождь, возврат на слики, критичные повреждения, износ < 28% или плановый пит
	if not qualifying_mode and current_lap >= 1 and current_lap < _target_laps:
		if needs_wing_repair() or (damage_system != null and damage_system.has_significant_damage()):
			pit_requested = true
			pit_repair_wings = true
		elif not pit_requested:
			if is_raining and track_wetness > 0.30 and tire_system.compound != "inter":
				pit_requested = true
			elif not is_raining and track_wetness < 0.15 and tire_system.compound == "inter":
				pit_requested = true
			elif tire_system.get_min_wear() < 28.0:
				pit_requested = true
			elif pit_stops_count == 0 and current_lap >= planned_pit_lap and progress >= 0.45:
				pit_requested = true

	var max_lane := maxf(2.5, track_builder.get_half_road_width() - 1.6)
	var pit_t := track_builder.get_team_pit_t(team_id)
	var to_box_m := (fposmod(pit_t - progress + 0.5, 1.0) - 0.5) * track_len
	var box_occupied := _is_team_box_occupied(all_bots, player_state)

	# Полосы движения: въездная рампа (0.900..0.940), 2-полосный пит-лейн (0.938..0.082), выезд (0.080..0.125)
	_lane_timer -= delta
	var in_pit_zone := progress >= 0.938 or progress <= 0.082
	var on_entry_ramp := pit_requested and progress >= 0.900 and progress < 0.940
	var on_pit_inside := (pit_requested or _exiting_pit) and in_pit_zone
	var on_exit_ramp := _exiting_pit and progress > 0.080 and progress <= 0.125

	if _exiting_pit and progress > 0.125 and progress < 0.85:
		_exiting_pit = false
		on_exit_ramp = false

	var evasive_active := false
	if on_entry_ramp:
		var u_in := clampf((progress - 0.900) / 0.036, 0.0, 1.0)
		target_lane_offset = lerpf(4.5, TrackBuilder.PIT_FAST_LANE_X, u_in)
	elif on_pit_inside:
		if pit_requested and to_box_m <= 18.0 and to_box_m > -4.0:
			target_lane_offset = TrackBuilder.PIT_BOX_X
			if box_occupied and to_box_m > 3.5 and to_box_m < 14.0:
				waiting_in_pit_queue = true
		else:
			target_lane_offset = TrackBuilder.PIT_FAST_LANE_X
	elif on_exit_ramp:
		if _is_main_merge_busy(all_bots, player_state, track_len):
			target_lane_offset = max_lane
		else:
			var u_out := clampf((progress - 0.080) / 0.042, 0.0, 1.0)
			target_lane_offset = lerpf(TrackBuilder.PIT_FAST_LANE_X, 2.5, u_out)

	var dmg_mods := damage_system.get_physics_modifiers() if damage_system != null else {"top_speed_mult": 1.0, "downforce_mult": 1.0, "drs_allowed": true}
	var corner_factor := compute_corner_factor(progress)
	var straight_bonus := _straight_speed_mult if corner_factor > 0.92 else lerpf(1.0, _straight_speed_mult, 0.35)
	var wet_mult := 1.0 + _wet_pace_bonus * clampf(track_wetness, 0.0, 1.0)
	var tire_grip := clampf(tire_system.get_grip_multiplier(track_wetness), 0.55, 1.10)
	var straight_tire_mult := clampf(tire_grip, 0.55, 1.00)
	var drs_bonus := 1.105 if (bool(dmg_mods["drs_allowed"]) and (current_lap >= 2 or qualifying_mode) and not is_raining and track_builder.is_in_drs_zone(progress)) else 1.0
	var fwd_vec := -global_transform.basis.z
	var catchup_mult := 1.0 if qualifying_mode else (1.06 if fwd_vec.dot(player_pos - global_position) > 95.0 else 1.0)
	var straight_top := base_speed * difficulty_mult * straight_bonus * wet_mult * float(dmg_mods["top_speed_mult"]) * straight_tire_mult * drs_bonus * catchup_mult

	var v_opt := track_builder.get_ai_optimal_speed_at(progress)
	var diff_corner_mult := 0.82 if difficulty_mult <= 0.92 else (0.96 if difficulty_mult <= 1.025 else 1.045)
	var df_corner_mult := clampf(1.0 + _corner_speed_bonus * 1.5, 0.92, 1.08) * clampf(0.55 + float(dmg_mods["downforce_mult"]) * 0.45, 0.50, 1.0) * clampf(tire_grip, 0.58, 1.10)
	var corner_cap := v_opt * diff_corner_mult * df_corner_mult

	var on_main_track := not on_entry_ramp and not on_pit_inside and not on_exit_ramp
	var drv_sample: Dictionary = {"valid": false}
	if on_main_track and not qualifying_mode:
		if not _drivatar_loaded:
			_drivatar_loaded = true
			_drivatar_profile = DrivatarSystem.load_track_drivatar(track_builder.track_id)
		if not _drivatar_profile.is_empty():
			drv_sample = DrivatarSystem.sample_drivatar(_drivatar_profile, progress)
			if bool(drv_sample.get("valid", false)):
				var drv_spd := clampf(float(drv_sample["speed"]) * difficulty_mult, corner_cap * 0.85, corner_cap * 1.12)
				corner_cap = lerpf(corner_cap, drv_spd, 0.40)

	var target_speed := minf(straight_top, corner_cap)
	var obstacles: Array[Dictionary] = []
	if not qualifying_mode and not ghost_mode:
		obstacles = _collect_track_obstacles(all_bots, player_state, player_pos, track_len)

	if on_main_track:
		target_lane_offset = compute_optimal_racing_line(progress, max_lane)
		if bool(drv_sample.get("valid", false)):
			var drv_lane := clampf(float(drv_sample["lane"]), -max_lane * 0.94, max_lane * 0.94)
			target_lane_offset = clampf(lerpf(target_lane_offset, drv_lane, 0.65), -max_lane * 0.94, max_lane * 0.94)
		if not qualifying_mode and not ghost_mode:
			var nav := _apply_f1_evasion_and_spacing(obstacles, max_lane, track_len, target_speed)
			target_lane_offset = float(nav["target_lane"])
			target_speed = float(nav["target_speed"])
			evasive_active = bool(nav["evasive"])

	if on_pit_inside:
		target_speed = minf(target_speed, 22.2)
		if target_lane_offset < 16.0:
			target_speed = _limit_speed_for_fast_lane_queue(all_bots, player_state, track_len, target_speed)
	elif on_entry_ramp:
		target_speed = minf(target_speed, 34.0)

	if waiting_in_pit_queue:
		target_speed = 0.0

	# Батарея ERS у ботов: заряд при торможении (сильнее) и при сбросе газа; расход на прямых
	var is_braking := target_speed < current_speed - 3.0
	var is_coasting := (target_speed < current_speed - 0.4) or (corner_factor < 0.90)
	if is_braking and current_speed > 12.0:
		ers_active = false
		ers_charge = minf(base_ers_capacity, ers_charge + 28.0 * delta)
	elif is_coasting and current_speed > 15.0:
		ers_active = false
		ers_charge = minf(base_ers_capacity, ers_charge + 10.5 * delta)
	elif on_main_track and corner_factor > 0.74 and current_speed > 30.0:
		var push_ers := qualifying_mode or _has_car_ahead_in_range(obstacles, track_len, 42.0)
		var charge_pct := ers_charge / maxf(1.0, base_ers_capacity)
		var deploy_min := 0.04 if qualifying_mode else _ers_deploy_threshold
		var hold_min := 0.01 if qualifying_mode else maxf(0.05, _ers_deploy_threshold - 0.07)
		if (push_ers and charge_pct > deploy_min) or charge_pct > 0.72:
			ers_active = true
		elif (not push_ers and charge_pct < 0.45) or charge_pct < hold_min:
			ers_active = false
		if ers_active:
			ers_charge = maxf(0.0, ers_charge - 22.0 * delta)
			target_speed *= (1.055 if qualifying_mode else 1.045)
		if ers_charge <= 0.5:
			ers_active = false
	else:
		ers_active = false

	var lane_rate := 5.5 if evasive_active else (5.0 if (on_entry_ramp or on_pit_inside or on_exit_ramp) else 2.8)
	var prev_lane := lane_offset
	var desired_lane := lerpf(lane_offset, target_lane_offset, clampf(delta * lane_rate, 0.0, 1.0))
	var max_lat_spd := clampf(current_speed * (0.28 if evasive_active else 0.18), 3.0, 13.5 if evasive_active else 9.5)
	if on_entry_ramp or on_pit_inside or on_exit_ramp:
		max_lat_spd = maxf(max_lat_spd, 8.5)
	lane_offset = move_toward(lane_offset, desired_lane, max_lat_spd * delta)
	lat_vel = (lane_offset - prev_lane) / maxf(delta, 0.001)
	is_braking_hard = is_braking

	if waiting_in_pit_queue:
		current_speed = move_toward(current_speed, 0.0, 55.0 * delta)
	elif target_speed > current_speed:
		var speed_factor := clampf(1.0 - (current_speed / maxf(1.0, target_speed)) * 0.45, 0.25, 1.0)
		var ai_accel := 40.0 * difficulty_mult * _accel_mult * clampf(tire_grip, 0.50, 1.10) * (1.26 if ers_active else 1.0) * speed_factor
		current_speed = move_toward(current_speed, target_speed, ai_accel * delta)
	else:
		current_speed = move_toward(current_speed, target_speed, 72.0 * _brake_mult * clampf(tire_grip, 0.55, 1.10) * delta)

	# Продвижение вдоль сплайна с учётом сокращения дуги на внутреннем апексе
	var prev_prog := progress
	var arc_mult := 1.0
	if on_main_track:
		var curv_apex := track_builder.get_signed_curvature_at(progress)
		var inner_s := float(curv_apex["inner_side"])
		if inner_s != 0.0:
			var k_eff := float(curv_apex["curvature"]) * 0.14
			arc_mult = clampf(1.0 - (lane_offset * inner_s) * k_eff, 0.92, 1.06)
	var delta_prog := (current_speed * delta) / maxf(1.0, track_len * arc_mult)
	progress = fposmod(progress + delta_prog, 1.0)

	# Пересечение линии старт-финиш
	if prev_prog > 0.82 and progress < 0.18:
		if current_lap >= 1:
			if best_lap_sec <= 0.0 or current_lap_time < best_lap_sec:
				best_lap_sec = current_lap_time
			lap_completed.emit(self, current_lap, current_lap_time)
		current_lap += 1
		current_lap_time = 0.0
		if current_lap > _target_laps:
			finished = true
			finish_time = total_race_time + float(penalties_sec)
			current_speed = 0.0
			visible = false
			_set_collider_enabled(false)
			if engine_audio_3d != null:
				engine_audio_3d.update_opponent_audio(0.0, false)
			finished_race.emit(self)

	total_progress = (progress - 1.0) if current_lap == 0 else (float(current_lap - 1) + progress)
	sync_transform_from_progress(delta)
	if finished:
		return

	# Заезд на обслуживание в свободный бокс своей команды (в рабочей полосе Working Lane)
	if pit_requested and not waiting_in_pit_queue and not box_occupied and lane_offset >= 15.6:
		var pit_dist_m := absf(fposmod(progress - pit_t + 0.5, 1.0) - 0.5) * track_len
		if pit_dist_m < 5.5 or track_builder.is_in_team_pit_box(global_position, team_id):
			in_pit_stop = true
			if has_any_wing_damage() or (damage_system != null and damage_system.has_any_damage()):
				pit_repair_wings = true
			pit_timer = randf_range(2.6, 3.2) + (3.0 if pit_repair_wings else 0.0)
			current_speed = 0.0
			return

	tire_system.update_wear(delta, current_speed, (1.0 - corner_factor) * 1.4, is_braking, track_wetness, _tire_care_effective)
	if car_visual != null:
		car_visual.update_visuals(delta, current_speed, clampf((target_lane_offset - lane_offset) * 0.2, -0.6, 0.6), is_braking, drs_bonus > 1.01)


func _set_collider_enabled(enabled: bool) -> void:
	var body := get_node_or_null("AICollider") as CollisionObject3D
	if body != null:
		body.collision_layer = 1 if enabled else 0
		body.collision_mask = 1 if enabled else 0


func _step_cooldown_lap(delta: float) -> void:
	var track_len := track_builder.get_track_length()
	var max_lane := maxf(2.0, track_builder.get_half_road_width() - 2.0)
	var cool_target := 36.0 * compute_corner_factor(progress)
	current_speed = move_toward(current_speed, cool_target, 26.0 * delta)
	var side_sign := -1.0 if (abs(driver_id.hash()) % 2 == 0) else 1.0
	lane_offset = lerpf(lane_offset, side_sign * max_lane * 0.72, clampf(delta * 2.5, 0.0, 1.0))
	progress = fposmod(progress + (current_speed * delta) / maxf(1.0, track_len), 1.0)
	sync_transform_from_progress(delta)
	if car_visual != null:
		car_visual.update_visuals(delta, current_speed, 0.0, current_speed > cool_target + 4.0, false)


func _is_team_box_occupied(all_bots: Array, player_state: Dictionary) -> bool:
	if bool(player_state.get("in_pit_stop", false)) and str(player_state.get("team_id", "")) == team_id:
		return true
	for other_v: Variant in all_bots:
		if not (other_v is AIDriver):
			continue
		var other := other_v as AIDriver
		if other != self and other.team_id == team_id and other.in_pit_stop:
			return true
	return false


func _is_fast_lane_busy(all_bots: Array, player_state: Dictionary, track_len: float) -> bool:
	if (
		not bool(player_state.get("finished", false))
		and not bool(player_state.get("in_pit_stop", false))
		and bool(player_state.get("on_pit_lane", false))
	):
		var p_lat := float(player_state.get("lane_offset", 99.0))
		if p_lat >= 9.2 and p_lat <= 15.8:
			var p_prog := float(player_state.get("progress", 0.0))
			var dz_m := (fposmod(p_prog - progress + 0.5, 1.0) - 0.5) * track_len
			if dz_m >= -20.0 and dz_m <= 8.0:
				return true
	for other_v: Variant in all_bots:
		if not (other_v is AIDriver):
			continue
		var other := other_v as AIDriver
		if other == self or other.finished or other.in_pit_stop or other.yielding_pit_release:
			continue
		if other.current_speed < 2.0:
			continue
		if other.is_on_pit_lane() and other.lane_offset >= 9.2 and other.lane_offset <= 15.8:
			var dz_m := (fposmod(other.progress - progress + 0.5, 1.0) - 0.5) * track_len
			if dz_m >= -20.0 and dz_m <= 8.0:
				return true
	return false


func _limit_speed_for_fast_lane_queue(all_bots: Array, player_state: Dictionary, track_len: float, base_spd: float) -> float:
	var spd := base_spd
	if (
		not bool(player_state.get("finished", false))
		and not bool(player_state.get("in_pit_stop", false))
		and bool(player_state.get("on_pit_lane", false))
	):
		var p_lat := float(player_state.get("lane_offset", 99.0))
		if p_lat >= 9.2 and p_lat <= 15.2:
			var dz_m := (fposmod(float(player_state.get("progress", 0.0)) - progress + 0.5, 1.0) - 0.5) * track_len
			if dz_m > 0.0 and dz_m < 5.5:
				return 0.0
			elif dz_m > 0.0 and dz_m < 10.5:
				spd = minf(spd, maxf(6.0, float(player_state.get("speed", 15.0)) * 0.85))
	for other_v: Variant in all_bots:
		if not (other_v is AIDriver):
			continue
		var other := other_v as AIDriver
		if other == self or other.finished or other.in_pit_stop or other.yielding_pit_release:
			continue
		if other.is_on_pit_lane() and other.lane_offset >= 9.2 and other.lane_offset <= 15.2:
			var dz_m := (fposmod(other.progress - progress + 0.5, 1.0) - 0.5) * track_len
			if dz_m > 0.0 and dz_m < 5.5:
				return 0.0
			elif dz_m > 0.0 and dz_m < 10.5:
				spd = minf(spd, maxf(6.0, other.current_speed * 0.85))
	return spd


func _is_main_merge_busy(all_bots: Array, player_state: Dictionary, track_len: float) -> bool:
	if not bool(player_state.get("on_pit_lane", false)) and not bool(player_state.get("in_pit_stop", false)) and not player_state.is_empty():
		var dz_m := (fposmod(float(player_state.get("progress", 0.0)) - progress + 0.5, 1.0) - 0.5) * track_len
		if dz_m >= -22.0 and dz_m <= 12.0 and float(player_state.get("lane_offset", 0.0)) > 0.0:
			return true
	for other_v: Variant in all_bots:
		if not (other_v is AIDriver):
			continue
		var other := other_v as AIDriver
		if other == self or other.finished or other.in_pit_stop or other.is_on_pit_lane():
			continue
		var dz_m := (fposmod(other.progress - progress + 0.5, 1.0) - 0.5) * track_len
		if dz_m >= -22.0 and dz_m <= 12.0 and other.lane_offset > 0.0:
			return true
	return false


func _collect_track_obstacles(all_bots: Array, player_state: Dictionary, player_pos: Vector3, track_len: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for other_v: Variant in all_bots:
		if not (other_v is AIDriver):
			continue
		var other := other_v as AIDriver
		if other == self or other.finished or other.in_pit_stop or other.is_on_pit_lane():
			continue
		var dz_m := (fposmod(other.progress - progress + 0.5, 1.0) - 0.5) * track_len
		out.append({"dz_m": dz_m, "lane": other.lane_offset, "speed": other.current_speed})

	if not player_state.is_empty() and not bool(player_state.get("on_pit_lane", false)) and not bool(player_state.get("in_pit_stop", false)):
		var p_prog := float(player_state.get("progress", track_builder.get_progress_at(player_pos)))
		var dz_m := (fposmod(p_prog - progress + 0.5, 1.0) - 0.5) * track_len
		out.append({
			"dz_m": dz_m,
			"lane": float(player_state.get("lane_offset", track_builder.get_lateral_offset_at(player_pos))),
			"speed": float(player_state.get("speed", current_speed)),
		})
	elif player_state.is_empty() and global_position.distance_to(player_pos) < 35.0:
		var p_prog := track_builder.get_progress_at(player_pos)
		var dz_m := (fposmod(p_prog - progress + 0.5, 1.0) - 0.5) * track_len
		out.append({"dz_m": dz_m, "lane": track_builder.get_lateral_offset_at(player_pos), "speed": current_speed * 0.9})
	return out


func _is_lane_blocked_sideways(obstacles: Array[Dictionary], cand_lane: float, _track_len: float) -> bool:
	for obs: Dictionary in obstacles:
		if absf(float(obs["dz_m"])) <= 5.5 and absf(float(obs["lane"]) - cand_lane) < 2.8:
			return true
	return false


func _has_car_ahead_in_range(obstacles: Array[Dictionary], _track_len: float, max_dist: float) -> bool:
	for obs: Dictionary in obstacles:
		var dz := float(obs["dz_m"])
		if dz > 1.0 and dz <= max_dist:
			return true
	return false


func _apply_f1_evasion_and_spacing(obstacles: Array[Dictionary], max_lane: float, _track_len: float, base_spd: float) -> Dictionary:
	var chosen_lane := target_lane_offset
	var chosen_spd := base_spd
	var evasive := false

	# 1. Находим ближайшее препятствие спереди, в которое можем врезаться
	var nearest_ahead: Dictionary = {}
	var min_ahead_dz := 9999.0
	for obs: Dictionary in obstacles:
		var dz_m := float(obs["dz_m"])
		var obs_spd := float(obs["speed"])
		var obs_lat := float(obs["lane"])
		var react_dist := clampf(12.0 + maxf(0.0, current_speed - obs_spd) * 0.95, 12.0, 28.0)
		if dz_m > 0.5 and dz_m < react_dist and absf(obs_lat - lane_offset) < 2.75:
			if dz_m < min_ahead_dz:
				min_ahead_dz = dz_m
				nearest_ahead = obs

	if not nearest_ahead.is_empty():
		var obs_lat := float(nearest_ahead["lane"])
		var obs_spd := float(nearest_ahead["speed"])
		var left_cand := obs_lat - 3.3
		var right_cand := obs_lat + 3.3
		var left_ok := left_cand >= -max_lane and not _is_lane_blocked_sideways(obstacles, left_cand, _track_len)
		var right_ok := right_cand <= max_lane and not _is_lane_blocked_sideways(obstacles, right_cand, _track_len)
		if left_ok and right_ok:
			var next_curv := track_builder.get_signed_curvature_at(progress + 0.025) if track_builder != null else {"inner_side": 0.0, "is_corner": false}
			if bool(next_curv.get("is_corner", false)) and _overtake_aggression >= 0.65:
				var inner_s := float(next_curv.get("inner_side", 0.0))
				if inner_s < 0.0:
					chosen_lane = left_cand
				elif inner_s > 0.0:
					chosen_lane = right_cand
				else:
					chosen_lane = left_cand if absf(left_cand - lane_offset) <= absf(right_cand - lane_offset) else right_cand
			else:
				chosen_lane = left_cand if absf(left_cand - lane_offset) <= absf(right_cand - lane_offset) else right_cand
			evasive = true
		elif left_ok:
			chosen_lane = left_cand
			evasive = true
		elif right_ok:
			chosen_lane = right_cand
			evasive = true

		if not evasive and min_ahead_dz > 10.0 and min_ahead_dz < 30.0:
			# Слипстрим перед попыткой обгона
			chosen_spd *= 1.035
		elif (not evasive and min_ahead_dz < 14.0) or (min_ahead_dz < 8.0 and absf(obs_lat - lane_offset) < 2.35):
			chosen_spd = minf(chosen_spd, maxf(0.0, obs_spd * 0.88))

	# 2. Борьба колесо в колесо («Leave a space»)
	for obs: Dictionary in obstacles:
		var dz_m := float(obs["dz_m"])
		var obs_lat := float(obs["lane"])
		if absf(dz_m) <= 5.5 and absf(obs_lat - lane_offset) < 3.4:
			var push_dir := -1.0 if lane_offset <= obs_lat else 1.0
			chosen_lane = clampf(obs_lat + push_dir * 2.8, -max_lane, max_lane)
			evasive = true

	return {"target_lane": chosen_lane, "target_speed": chosen_spd, "evasive": evasive}


static func resolve_bot_overlaps(bots: Array, tb: TrackBuilder) -> Array[Dictionary]:
	var incidents: Array[Dictionary] = []
	if tb == null:
		return incidents
	var track_len := maxf(1.0, tb.get_track_length())
	var max_lane := maxf(2.5, tb.get_half_road_width() - 1.5)

	for i: int in range(bots.size()):
		var a := bots[i] as AIDriver
		if a == null or not is_instance_valid(a) or a.finished or a.in_pit_stop:
			continue
		for j: int in range(i + 1, bots.size()):
			var b := bots[j] as AIDriver
			if b == null or not is_instance_valid(b) or b.finished or b.in_pit_stop:
				continue
			if a.is_on_pit_lane() != b.is_on_pit_lane():
				continue
			if a.global_position.distance_squared_to(b.global_position) >= 24.0:
				continue

			var dz := fposmod(b.progress - a.progress + 0.5, 1.0) - 0.5
			var fwd_sep := dz * track_len
			var lat_sep := b.lane_offset - a.lane_offset
			if absf(fwd_sep) >= 4.35 or absf(lat_sep) >= 1.85:
				continue

			# Реальное столкновение между ботами (урон + судейский разбор Стюардом)
			if absf(fwd_sep) < 4.15 and absf(lat_sep) < 1.65 and a.total_race_time >= 3.0 and b.total_race_time >= 3.0:
				var impact_spd := absf(a.current_speed - b.current_speed) + absf(a.lat_vel - b.lat_vel) * 1.6
				var now_ms := Time.get_ticks_msec()
				if impact_spd >= 11.0 and (now_ms - a._last_contact_ms) >= 2000 and (now_ms - b._last_contact_ms) >= 2000:
					a._last_contact_ms = now_ms
					b._last_contact_ms = now_ms
					if absf(fwd_sep) >= 2.5:
						var lead_car := b if fwd_sep >= 0.0 else a
						var trail_car := a if fwd_sep >= 0.0 else b
						lead_car.apply_contact_damage(Vector3(0.0, 0.0, -1.0), impact_spd, true)
						trail_car.apply_contact_damage(Vector3(0.0, 0.0, 1.0), impact_spd, true)
					else:
						var dir_ab := 1.0 if lat_sep >= 0.0 else -1.0
						a.apply_contact_damage(Vector3(-dir_ab, 0.0, 0.25).normalized(), impact_spd, true)
						b.apply_contact_damage(Vector3(dir_ab, 0.0, 0.25).normalized(), impact_spd, true)

					var curv_info := tb.get_signed_curvature_at((a.progress + b.progress) * 0.5)
					var ctx := {
						"track_len": track_len,
						"half_road": tb.get_half_road_width(),
						"curvature": float(curv_info["curvature"]),
						"inner_side": float(curv_info["inner_side"]),
						"is_corner": bool(curv_info["is_corner"]),
					}
					var verdict := StewardSystem.evaluate_incident(a.make_steward_snapshot(), b.make_steward_snapshot(), ctx)
					var culprit_key := str(verdict.get("culprit", "none"))
					if culprit_key == "a" or culprit_key == "b":
						var culprit := a if culprit_key == "a" else b
						var victim := b if culprit == a else a
						culprit.contact_warnings += 1
						var give_pen := bool(verdict.get("severe", false)) or culprit.contact_warnings >= 2
						if give_pen:
							culprit.penalties_sec += 5
						incidents.append({
							"culprit": culprit,
							"victim": victim,
							"reason": str(verdict.get("reason", "")),
							"penalty_added": 5 if give_pen else 0,
						})

			if absf(fwd_sep) < 3.4 and not a.is_on_pit_lane():
				var mid := (a.lane_offset + b.lane_offset) * 0.5
				if lat_sep >= 0.0:
					a.lane_offset = clampf(mid - 0.99, -max_lane, max_lane)
					b.lane_offset = clampf(a.lane_offset + 1.98, -max_lane, max_lane)
					if b.lane_offset - a.lane_offset < 1.92:
						a.lane_offset = clampf(b.lane_offset - 1.98, -max_lane, max_lane)
				else:
					b.lane_offset = clampf(mid - 0.99, -max_lane, max_lane)
					a.lane_offset = clampf(b.lane_offset + 1.98, -max_lane, max_lane)
					if a.lane_offset - b.lane_offset < 1.92:
						b.lane_offset = clampf(a.lane_offset - 1.98, -max_lane, max_lane)
			else:
				var leading := b if fwd_sep >= 0.0 else a
				var trailing := a if fwd_sep >= 0.0 else b
				var overlap_m := maxf(0.0, 4.45 - absf(fwd_sep))
				var push_prog := minf(overlap_m, 0.35) / track_len
				if trailing.progress >= push_prog + 0.002:
					trailing.progress = fposmod(trailing.progress - push_prog, 1.0)
				else:
					leading.progress = fposmod(leading.progress + push_prog, 1.0)
				trailing.current_speed = minf(trailing.current_speed, leading.current_speed * 0.94)
				trailing.total_progress = (trailing.progress - 1.0) if trailing.current_lap == 0 else (float(trailing.current_lap - 1) + trailing.progress)
				leading.total_progress = (leading.progress - 1.0) if leading.current_lap == 0 else (float(leading.current_lap - 1) + leading.progress)

			a.sync_transform_from_progress()
			b.sync_transform_from_progress()
	return incidents
