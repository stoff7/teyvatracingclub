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
var tire_system: TireSystem
var car_visual: F1CarVisual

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
var in_pit_stop: bool = false
var pit_timer: float = 0.0
var pit_requested: bool = false
var pit_stops_count: int = 0
var current_speed: float = 0.0

var _controls_locked: bool = true
var _target_laps: int = 5
var _lane_timer: float = 0.0
var _exiting_pit: bool = false
var _launch_reaction_timer: float = 0.0


func _ready() -> void:
	tire_system = TireSystem.new()
	tire_system.name = "TireSystem"
	add_child(tire_system)

	car_visual = F1CarVisual.new()
	car_visual.name = "Visual"
	add_child(car_visual)

	var body := StaticBody3D.new()
	body.name = "AICollider"
	body.set_meta("ai_driver", self)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.85, 0.9, 4.5)
	col.shape = box
	col.position = Vector3(0, 0.55, -0.1)
	body.add_child(col)
	add_child(body)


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

	var colors: Dictionary = p_team.get("colors", {})
	team_color = Color.from_string(str(colors.get("primary", "#64748B")), Color.GRAY)
	if car_visual != null:
		car_visual.apply_team_colors(colors)

	var stats: Dictionary = p_team.get("stats", {})
	var spd := float(stats.get("speed", 7))
	var df := float(stats.get("downforce", 7))
	base_speed = 73.0 + spd * 1.35 + df * 0.65

	match p_difficulty:
		"rookie":
			difficulty_mult = 0.86
		"tutututu":
			difficulty_mult = 1.06
		_:
			difficulty_mult = 0.98

	# Лидер Red Boar Racing чуть быстрее на любой сложности для вайба «ТУТУТУТУ»
	if team_id == "red_boar":
		difficulty_mult += 0.035

	tire_system.reset(p_start_compound)


func place_on_grid(grid_slot: int) -> void:
	if track_builder == null:
		return
	start_grid_pos = grid_slot + 1
	var xf := track_builder.get_start_transform(grid_slot)
	global_transform = xf
	progress = track_builder.get_progress_at(xf.origin)
	current_lap = 0
	total_progress = progress - 1.0
	lane_offset = -2.6 if (grid_slot % 2 == 0) else 2.6
	target_lane_offset = lane_offset
	current_speed = 0.0
	_launch_reaction_timer = 0.0


func set_controls_locked(locked: bool) -> void:
	if not locked and _controls_locked and current_lap == 0 and total_race_time < 0.1:
		_launch_reaction_timer = randf_range(0.20, 0.25)
	_controls_locked = locked


func step_ai(delta: float, track_wetness: float, is_raining: bool, player_pos: Vector3) -> void:
	if _controls_locked or track_builder == null or finished:
		return

	total_race_time += delta
	current_lap_time += delta

	if _launch_reaction_timer > 0.0:
		_launch_reaction_timer = maxf(0.0, _launch_reaction_timer - delta)
		return

	# Обработка пит-стопа
	if in_pit_stop:
		pit_timer -= delta
		current_speed = 0.0
		if pit_timer <= 0.0:
			in_pit_stop = false
			pit_requested = false
			_exiting_pit = true
			pit_stops_count += 1
			var next_comp := "inter" if (is_raining or track_wetness > 0.4) else ("hard" if current_lap < _target_laps - 2 else "medium")
			tire_system.change_compound(next_comp)
		return

	# Решение о пит-стопе (износ < 22% или пошёл дождь на сликах)
	if not pit_requested and current_lap >= 1 and current_lap < _target_laps:
		if is_raining and track_wetness > 0.35 and tire_system.compound != "inter":
			pit_requested = true
		elif not is_raining and track_wetness < 0.2 and tire_system.compound == "inter":
			pit_requested = true
		elif tire_system.get_min_wear() < 22.0:
			pit_requested = true

	# Выбор полосы движения: заезд на пит-лейн (+14.6м), выезд или гоночная траектория
	_lane_timer -= delta
	var on_pit_approach := pit_requested and (progress >= 0.89 or progress <= 0.09)
	if _exiting_pit:
		if progress > 0.09 and progress < 0.5:
			_exiting_pit = false
		else:
			target_lane_offset = 14.5
	elif on_pit_approach:
		target_lane_offset = 14.5
	elif _lane_timer <= 0.0:
		_lane_timer = randf_range(1.5, 3.2)
		target_lane_offset = randf_range(-4.2, 4.2)

	if not on_pit_approach and not _exiting_pit and global_position.distance_to(player_pos) < 8.5:
		var rel_x := global_transform.basis.x.dot(player_pos - global_position)
		target_lane_offset = clampf(lane_offset - signf(rel_x) * 2.5, -5.0, 5.0)

	lane_offset = lerpf(lane_offset, target_lane_offset, clampf(delta * (4.2 if (on_pit_approach or _exiting_pit) else 2.5), 0.0, 1.0))

	# Скорость с учётом поворотов, сцепления шин и DRS/ERS
	var curv := track_builder.get_curvature_at(progress)
	var corner_factor := clampf(1.0 - curv * 1.15, 0.64, 1.0)
	var tire_grip := clampf(tire_system.get_grip_multiplier(track_wetness), 0.58, 1.12)
	var drs_bonus := 1.09 if (current_lap >= 2 and not is_raining and track_builder.is_in_drs_zone(progress)) else 1.0
	var fwd_vec := -global_transform.basis.z
	var catchup_mult := 1.06 if fwd_vec.dot(player_pos - global_position) > 95.0 else 1.0
	var target_speed := base_speed * difficulty_mult * corner_factor * tire_grip * drs_bonus * catchup_mult
	if (on_pit_approach and (progress >= 0.91 or progress <= 0.08)) or _exiting_pit:
		target_speed = minf(target_speed, 22.0)

	if target_speed > current_speed:
		var speed_factor := clampf(1.0 - (current_speed / maxf(1.0, target_speed)) * 0.45, 0.25, 1.0)
		var ai_accel := 32.0 * difficulty_mult * speed_factor
		current_speed = move_toward(current_speed, target_speed, ai_accel * delta)
	else:
		current_speed = move_toward(current_speed, target_speed, 50.0 * delta)

	# Продвижение вдоль сплайна
	var track_len := track_builder.get_track_length()
	var prev_prog := progress
	var delta_prog := (current_speed * delta) / maxf(1.0, track_len)
	progress = fposmod(progress + delta_prog, 1.0)

	# Проверка заезда в бокс своей команды
	if pit_requested and lane_offset > 9.4 and track_builder.is_in_team_pit_box(global_position, team_id):
		in_pit_stop = true
		pit_timer = 2.9
		return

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
			finished_race.emit(self)

	total_progress = (progress - 1.0) if current_lap == 0 else (float(current_lap - 1) + progress)

	# Обновление трансформы и визуала колёс
	var xf := track_builder.get_transform_at_progress(progress)
	xf.origin += xf.basis.x * lane_offset
	xf.origin.y = 0.1
	global_transform = xf

	tire_system.update_wear(delta, current_speed, curv * 2.5, corner_factor < 0.78, track_wetness, 7.5)
	if car_visual != null:
		car_visual.update_visuals(delta, current_speed, clampf((target_lane_offset - lane_offset) * 0.2, -0.6, 0.6), corner_factor < 0.72, drs_bonus > 1.01)
