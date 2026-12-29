class_name F1CarController
extends CharacterBody3D
## Кастомный аркадно-симкадный контроллер болида F1 (без VehicleBody3D).

signal impact_occurred(node_id: String, state: String, speed_mps: float)
signal ai_contact(ai_driver: Node, speed_mps: float)
signal camera_mode_changed(mode_name: String)

enum CameraMode { CHASE, T_CAM, BUMPER }

const CAMERA_NAMES: Array[String] = ["Chase", "T-Cam", "Bumper"]
const DRS_MANUAL_MULT: float = 1.11
const DRS_CASUAL_MULT: float = 1.085
const DRS_AUTO_DELAY_SEC: float = 0.38
const ERS_MANUAL_SPEED_MULT: float = 1.06
const ERS_MANUAL_ACCEL_MULT: float = 1.28
const ERS_CASUAL_SPEED_MULT: float = 1.04
const ERS_CASUAL_ACCEL_MULT: float = 1.18
const ERS_AUTO_ON_PCT: float = 0.60
const ERS_AUTO_OFF_PCT: float = 0.25
const HANDLING_PATH: String = "res://data/handling.json"
const HANDLING_DEFAULTS: Dictionary = {
	"brake_decel": 59.0,
	"reverse_accel": 16.0,
	"max_reverse_speed": 18.0,
	"coast_drag_base": 6.5,
	"coast_drag_speed_k": 0.09,
	"overspeed_drag": 22.0,
	"aero_downforce_k": 0.00008,
	"aero_brake_k": 0.00006,
	"steer_rate_in": 11.5,
	"steer_rate_out": 15.0,
	"steer_low_speed_yaw": 1.9,
	"steer_high_speed_yaw": 1.46,
	"steer_ref_speed": 82.0,
	"steer_speed_sensitivity": 0.26,
	"grip_transfer_rate": 12.0,
	"lateral_grip_scale": 3.05,
	"max_lateral_speed": 22.0,
	"gravity": 26.0,
	"floor_snap_length": 0.35,
	"slope_tilt_rate": 10.0,
	"offtrack_curb_margin": 0.5,
	"offtrack_gravel_margin": 2.0,
	"offtrack_curb_grip_mult": 0.9,
	"offtrack_curb_drag": 1.8,
	"offtrack_curb_top_speed_mult": 0.96,
	"offtrack_gravel_grip_mult": 0.52,
	"offtrack_gravel_drag": 14.5,
	"offtrack_gravel_top_speed_mult": 0.64,
	"no_tc_oversteer_gain": 0.09,
	"worn_tire_slip_threshold": 30.0,
	"worn_tire_oversteer_gain": 0.42,
	"impact_threshold_mps": 7.5,
}

var damage_system: DamageSystem
var tire_system: TireSystem
var car_visual: F1CarVisual
var camera: Camera3D
var camera_mode: int = CameraMode.CHASE

var track_builder: TrackBuilder = null

# Характеристики болида (обновляются из teams.json + upgrades)
var base_top_speed: float = 82.0 # ~295 км/ч
var base_accel: float = 34.0
var base_grip: float = 13.5
var base_ers_capacity: float = 100.0
var tire_care_stat: float = 7.0

# Внешнее состояние от гонки и погоды
var track_wetness: float = 0.0
var slipstream_active: bool = false
var drs_allowed_by_race: bool = true
var pit_limiter_active: bool = false
var in_pit_stop: bool = false

# Помощники
var assist_tc: bool = true
var assist_abs: bool = true
var assist_casual_mode: bool = false
var assist_dynamic_camera: bool = true
var looking_back: bool = false

# Состояние вождения и телеметрия
var speed_kmh: float = 0.0
var gear: String = "N"
var rpm_ratio: float = 0.15
var ers_charge: float = 100.0
var ers_active: bool = false
var drs_available: bool = false
var drs_active: bool = false
var throttle_val: float = 0.0
var brake_val: float = 0.0
var tire_wear: Array[float] = [100.0, 100.0, 100.0, 100.0] # FL, FR, RL, RR
var tire_compound: String = "medium"
var track_lat_vel: float = 0.0
var track_fwd_speed: float = 0.0
var current_surface: String = "asphalt"

var _handling: Dictionary = HANDLING_DEFAULTS.duplicate()
var _visual_tilt_basis: Basis = Basis.IDENTITY
var _steer_smoothed: float = 0.0
var _controls_locked: bool = false
var input_blocked_by_ui: bool = false
var invincible_car: bool = false
var tire_wear_mult: float = 1.0
var infinite_ers: bool = false
var prank_visual_reversed: bool = false
var prank_invert_controls: bool = false
var _prank_visual_yaw: float = 0.0
var _prev_drs_active: bool = false
var _prev_pit_limiter: bool = false
var _gravel_rumble_cooldown: float = 0.0
var _drs_auto_timer: float = 0.0
var _auto_ers_latched: bool = false
var _prev_looking_back: bool = false
var _cam_lat_offset: float = 0.0
var _cam_apex_x: float = 0.0
var _cam_long_offset: float = 0.0
var _cam_roll_rad: float = 0.0
var _cam_long_accel_smooth: float = 0.0
var _prev_fwd_speed: float = 0.0
var engine_audio: F1EngineAudio
var _particles_mode: String = "full"
var _spray_particles: CPUParticles3D = null
var _spark_particles: CPUParticles3D = null
var _smoke_particles: CPUParticles3D = null


func _exit_tree() -> void:
	_silence_car_loops()


func _ready() -> void:
	_load_handling_config()
	_setup_collision()
	damage_system = DamageSystem.new()
	damage_system.name = "DamageSystem"
	add_child(damage_system)

	tire_system = TireSystem.new()
	tire_system.name = "TireSystem"
	add_child(tire_system)

	car_visual = F1CarVisual.new()
	car_visual.name = "Visual"
	add_child(car_visual)
	_setup_racing_particles()

	camera = Camera3D.new()
	camera.name = "CarCamera"
	camera.fov = 68.0
	camera.near = 0.25
	camera.far = 2200.0
	add_child(camera)
	_snap_camera_immediately()
	_setup_engine_audio()


func _setup_engine_audio() -> void:
	engine_audio = F1EngineAudio.new()
	engine_audio.name = "F1EngineAudio"
	add_child(engine_audio)
	engine_audio.setup()


func _load_handling_config() -> void:
	_handling = HANDLING_DEFAULTS.duplicate()
	if not FileAccess.file_exists(HANDLING_PATH):
		return
	var f := FileAccess.open(HANDLING_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		apply_handling_dict(parsed as Dictionary)


func get_handling_dict() -> Dictionary:
	return _handling.duplicate()


func apply_handling_dict(d: Dictionary) -> void:
	for k: String in HANDLING_DEFAULTS.keys():
		if d.has(k):
			_handling[k] = float(d[k])
	floor_snap_length = float(_handling.get("floor_snap_length", 0.35))


static func compute_floor_tilt_basis(local_up: Vector3) -> Basis:
	if local_up.length_squared() < 0.0001:
		return Basis.IDENTITY
	var up := local_up.normalized()
	if up.y <= 0.5:
		return Basis.IDENTITY
	var local_right := up.cross(Vector3.BACK).normalized()
	var local_back := local_right.cross(up).normalized()
	return Basis(local_right, up, local_back).orthonormalized()


func compute_surface_modifiers(world_pos: Vector3) -> Dictionary:
	if track_builder == null or track_builder.is_on_pit_lane(world_pos):
		return {"surface": "asphalt", "grip_mult": 1.0, "drag": 0.0, "top_speed_mult": 1.0}
	var lat_off := absf(track_builder.get_lateral_offset_at(world_pos))
	var half_w := track_builder.get_half_road_width()
	if lat_off <= half_w + float(_handling["offtrack_curb_margin"]):
		return {"surface": "asphalt", "grip_mult": 1.0, "drag": 0.0, "top_speed_mult": 1.0}
	if lat_off <= half_w + float(_handling["offtrack_gravel_margin"]):
		return {
			"surface": "curb",
			"grip_mult": float(_handling["offtrack_curb_grip_mult"]),
			"drag": float(_handling["offtrack_curb_drag"]),
			"top_speed_mult": float(_handling["offtrack_curb_top_speed_mult"]),
		}
	return {
		"surface": "gravel",
		"grip_mult": float(_handling["offtrack_gravel_grip_mult"]),
		"drag": float(_handling["offtrack_gravel_drag"]),
		"top_speed_mult": float(_handling["offtrack_gravel_top_speed_mult"]),
	}


func compute_aero_multipliers(abs_speed: float, downforce_mult: float) -> Dictionary:
	var v2 := abs_speed * abs_speed
	var df := clampf(downforce_mult, 0.25, 1.35)
	return {
		"grip_mult": 1.0 + float(_handling["aero_downforce_k"]) * v2 * df,
		"brake_mult": 1.0 + float(_handling["aero_brake_k"]) * v2 * df,
	}


static func compute_impact_speed(pre_vel: Vector3, collision_normal: Vector3) -> float:
	if collision_normal.length_squared() < 0.0001:
		return 0.0
	var n := collision_normal.normalized()
	return maxf(0.0, -pre_vel.dot(n))


func compute_worn_tire_slide_factors(min_wear: float) -> Dictionary:
	var thr := maxf(1.0, float(_handling.get("worn_tire_slip_threshold", 30.0)))
	if min_wear >= thr:
		return {"lat_grip_mult": 1.0, "oversteer_gain": 0.0}
	var u := clampf((thr - min_wear) / thr, 0.0, 1.0)
	var severe := clampf((15.0 - min_wear) / 15.0, 0.0, 1.0)
	var gain := float(_handling.get("worn_tire_oversteer_gain", 0.42))
	return {
		"lat_grip_mult": clampf(1.0 - u * 0.36 - severe * 0.24, 0.36, 1.0),
		"oversteer_gain": gain * (u * 0.55 + severe * 0.85),
	}


func apply_mp_prank_sabotage() -> void:
	if tire_system != null:
		tire_system.wear = [2.0, 2.0, 2.0, 2.0]
		if not tire_system.cliff_triggered:
			tire_system.cliff_triggered = true
			tire_system.cliff_reached.emit(tire_system.compound)
		tire_wear = tire_system.wear.duplicate()
	if damage_system != null and damage_system.health.has("suspension"):
		var prev_hp := float(damage_system.health["suspension"])
		var prev_state := damage_system.get_state("suspension")
		damage_system.health["suspension"] = 0.0
		var next_state := damage_system.get_state("suspension")
		damage_system.damage_updated.emit("suspension", 0.0, next_state, -prev_hp)
		if next_state != prev_state:
			damage_system.part_state_changed.emit("suspension", next_state)


func step_steer_smooth(
	current_steer: float,
	raw_steer: float,
	abs_speed: float,
	steer_bias: float,
	delta: float
) -> float:
	var speed_ratio := clampf(abs_speed / maxf(1.0, float(_handling["steer_ref_speed"])), 0.0, 1.0)
	var steer_limit := lerpf(1.0, 1.0 - float(_handling["steer_speed_sensitivity"]), speed_ratio)
	var target := raw_steer * steer_limit + steer_bias * clampf(abs_speed / 45.0, 0.0, 1.0)
	var rate := float(_handling["steer_rate_in"]) if absf(target) > absf(current_steer) else float(_handling["steer_rate_out"])
	return lerpf(current_steer, target, 1.0 - exp(-rate * delta))


func _setup_collision() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.56, 0.85, 4.25)
	col.shape = box
	col.position = Vector3(0, 0.405, -0.10)
	add_child(col)
	floor_max_angle = deg_to_rad(30.0)
	floor_snap_length = float(_handling["floor_snap_length"])


func configure_from_team(team: Dictionary, upgrades: Dictionary, assists: Dictionary) -> void:
	var stats: Dictionary = team.get("stats", {})
	var spd := float(stats.get("speed", 7)) + float(upgrades.get("speed", 0)) * 0.30
	var df := float(stats.get("downforce", 7)) + float(upgrades.get("downforce", 0)) * 0.30
	var ers := float(stats.get("ers", 7)) + float(upgrades.get("ers_capacity", 0)) * 0.35

	base_top_speed = 76.0 + spd * 1.15
	base_accel = 29.0 + spd * 0.85
	base_grip = 13.2 + df * 0.52
	base_ers_capacity = 90.0 + ers * 2.5
	ers_charge = base_ers_capacity
	tire_care_stat = float(stats.get("tire_care", 7)) + float(upgrades.get("tire_wear", 0)) * 0.35

	assist_tc = bool(assists.get("tc", true))
	assist_abs = bool(assists.get("abs", true))
	assist_casual_mode = bool(assists.get("casual_mode", false))
	assist_dynamic_camera = bool(assists.get("dynamic_camera", true))
	_drs_auto_timer = 0.0
	_auto_ers_latched = false

	if car_visual != null:
		car_visual.apply_team_colors(team.get("colors", {}))
		car_visual.set_tire_compound(tire_system.compound)


func set_controls_locked(locked: bool) -> void:
	_controls_locked = locked


func cycle_camera() -> void:
	camera_mode = (camera_mode + 1) % CAMERA_NAMES.size()
	camera_mode_changed.emit(CAMERA_NAMES[camera_mode])
	_snap_camera_immediately()


func get_camera_mode_name() -> String:
	return CAMERA_NAMES[camera_mode]


func apply_assists_dict(assists: Dictionary) -> void:
	assist_tc = bool(assists.get("tc", true))
	assist_abs = bool(assists.get("abs", true))
	assist_dynamic_camera = bool(assists.get("dynamic_camera", true))
	var next_casual := bool(assists.get("casual_mode", false))
	if next_casual != assist_casual_mode:
		assist_casual_mode = next_casual
		_drs_auto_timer = 0.0
		_auto_ers_latched = false
		drs_active = false
		ers_active = false


func compute_assist_multipliers(p_drs_active: bool, p_ers_active: bool, p_casual: bool) -> Dictionary:
	var spd_mult := 1.0
	var acc_mult := 1.0
	if p_drs_active:
		spd_mult *= (DRS_CASUAL_MULT if p_casual else DRS_MANUAL_MULT)
	if p_ers_active:
		spd_mult *= (ERS_CASUAL_SPEED_MULT if p_casual else ERS_MANUAL_SPEED_MULT)
		acc_mult *= (ERS_CASUAL_ACCEL_MULT if p_casual else ERS_MANUAL_ACCEL_MULT)
	return {"top_speed_mult": spd_mult, "accel_mult": acc_mult}


func step_casual_systems_for_test(
	delta: float,
	p_drs_avail: bool,
	p_fwd_speed: float,
	p_throttle: float,
	p_brake: float,
	p_steer: float
) -> void:
	drs_available = p_drs_avail
	if assist_casual_mode:
		if p_drs_avail and p_fwd_speed > 28.0 and p_brake <= 0.15 and absf(p_steer) < 0.28:
			_drs_auto_timer += delta
			drs_active = _drs_auto_timer >= DRS_AUTO_DELAY_SEC
		else:
			_drs_auto_timer = 0.0
			drs_active = false
		var straight_push := p_throttle > 0.85 and p_brake < 0.05 and p_fwd_speed > 28.0 and absf(p_steer) < 0.22 and not pit_limiter_active
		var charge_pct := ers_charge / maxf(1.0, base_ers_capacity)
		if straight_push and charge_pct >= ERS_AUTO_ON_PCT:
			_auto_ers_latched = true
		if not straight_push or charge_pct <= ERS_AUTO_OFF_PCT:
			_auto_ers_latched = false
		ers_active = _auto_ers_latched and ers_charge > 1.0
	if ers_active:
		ers_charge = maxf(0.0, ers_charge - 22.0 * delta)


func _physics_process(delta: float) -> void:
	if _controls_locked or in_pit_stop:
		looking_back = false
		velocity = velocity.move_toward(Vector3.ZERO, 28.0 * delta)
		move_and_slide()
		_update_telemetry(0.0)
		_silence_car_loops()
		return

	if not input_blocked_by_ui and Input.is_action_just_pressed("camera_switch"):
		cycle_camera()
	looking_back = (not input_blocked_by_ui) and Input.is_action_pressed("look_back")

	var steer_raw := 0.0
	if input_blocked_by_ui:
		throttle_val = 0.0
		brake_val = 0.0
	else:
		steer_raw = Input.get_axis("steer_right", "steer_left")
		throttle_val = Input.get_action_strength("accelerate")
		brake_val = Input.get_action_strength("brake")
		if prank_invert_controls:
			var tmp_t := throttle_val
			throttle_val = brake_val
			brake_val = tmp_t
			steer_raw = -steer_raw

	var dmg_mods := damage_system.get_physics_modifiers()
	var surf := compute_surface_modifiers(global_position)
	current_surface = str(surf["surface"])
	var surf_grip_mult := float(surf["grip_mult"])
	var surf_drag := float(surf["drag"])
	var surf_top_mult := float(surf["top_speed_mult"])

	var tire_grip := tire_system.get_grip_multiplier(track_wetness)
	var effective_tire_grip := tire_grip * surf_grip_mult
	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := global_transform.basis.x
	right.y = 0.0
	right = right.normalized()

	var fwd_speed := velocity.dot(forward)
	var start_fwd_speed := fwd_speed
	var lat_speed := velocity.dot(right)
	var abs_speed := absf(fwd_speed)
	var aero := compute_aero_multipliers(abs_speed, float(dmg_mods["downforce_mult"]))

	# Проверка зоны DRS и логика Казуал-режима (Вариант A)
	drs_available = false
	if track_builder != null and drs_allowed_by_race and track_wetness < 0.35:
		var prog := track_builder.get_progress_at(global_position)
		drs_available = track_builder.is_in_drs_zone(prog) and bool(dmg_mods["drs_allowed"])

	if assist_casual_mode:
		if drs_available and fwd_speed > 28.0 and brake_val <= 0.15 and absf(_steer_smoothed) < 0.28:
			_drs_auto_timer += delta
			drs_active = _drs_auto_timer >= DRS_AUTO_DELAY_SEC
		else:
			_drs_auto_timer = 0.0
			drs_active = false
	else:
		_drs_auto_timer = 0.0
		if not input_blocked_by_ui and Input.is_action_just_pressed("drs_toggle") and drs_available and fwd_speed > 25.0:
			drs_active = not drs_active
		if not drs_available or brake_val > 0.15 or fwd_speed < 20.0:
			drs_active = false

	# Батарея ERS (ручной Overtake vs консервативный Auto-ERS в Казуал-режиме)
	if assist_casual_mode:
		var straight_push := throttle_val > 0.85 and brake_val < 0.05 and fwd_speed > 28.0 and absf(_steer_smoothed) < 0.22 and not pit_limiter_active
		var charge_pct := ers_charge / maxf(1.0, base_ers_capacity)
		if straight_push and charge_pct >= ERS_AUTO_ON_PCT:
			_auto_ers_latched = true
		if not straight_push or charge_pct <= ERS_AUTO_OFF_PCT:
			_auto_ers_latched = false
		ers_active = _auto_ers_latched and ers_charge > 1.0
	else:
		_auto_ers_latched = false
		ers_active = (not input_blocked_by_ui) and Input.is_action_pressed("ers_boost") and ers_charge > 1.0 and throttle_val > 0.2

	if infinite_ers:
		ers_charge = base_ers_capacity
	elif ers_active:
		ers_charge = maxf(0.0, ers_charge - 22.0 * delta)
	elif brake_val > 0.1 and abs_speed > 8.0:
		ers_charge = minf(base_ers_capacity, ers_charge + 28.0 * brake_val * delta)
	elif throttle_val < 0.08 and abs_speed > 12.0:
		ers_charge = minf(base_ers_capacity, ers_charge + 10.5 * clampf(abs_speed / 55.0, 0.4, 1.2) * delta)

	# Максимальная скорость и разгон
	var top_speed := base_top_speed * float(dmg_mods["top_speed_mult"]) * tire_system.get_speed_multiplier()
	if drs_active:
		top_speed *= (DRS_CASUAL_MULT if assist_casual_mode else DRS_MANUAL_MULT)
	if ers_active:
		top_speed *= (ERS_CASUAL_SPEED_MULT if assist_casual_mode else ERS_MANUAL_SPEED_MULT)
	if slipstream_active:
		top_speed *= 1.05
	if pit_limiter_active:
		top_speed = minf(top_speed, 22.2) # 80 км/ч на пит-лейне
	else:
		top_speed *= surf_top_mult

	var accel_force := base_accel * float(dmg_mods["accel_mult"]) * clampf(effective_tire_grip, 0.30, 1.1)
	if ers_active:
		accel_force *= (ERS_CASUAL_ACCEL_MULT if assist_casual_mode else ERS_MANUAL_ACCEL_MULT)
	if slipstream_active:
		accel_force *= 1.06

	# Ускорение / торможение / задний ход
	if throttle_val > 0.05 and (not pit_limiter_active or fwd_speed < top_speed):
		var tc_mult := 1.0 if assist_tc else (0.94 if absf(steer_raw) > 0.5 and fwd_speed < 25.0 else 1.04)
		var speed_factor := clampf(1.0 - (fwd_speed / maxf(1.0, top_speed)) * 0.45, 0.2, 1.0)
		fwd_speed += throttle_val * accel_force * speed_factor * tc_mult * delta
		if pit_limiter_active:
			fwd_speed = minf(fwd_speed, top_speed)
	if brake_val > 0.05:
		if fwd_speed > 1.5:
			var abs_mult := 1.0 if assist_abs else 0.92
			var brake_grip := clampf(effective_tire_grip, 0.32, 1.08)
			fwd_speed = maxf(0.0, fwd_speed - brake_val * float(_handling["brake_decel"]) * float(dmg_mods["brake_mult"]) * brake_grip * float(aero["brake_mult"]) * abs_mult * delta)
		else:
			# Задний ход
			fwd_speed = maxf(-float(_handling["max_reverse_speed"]), fwd_speed - brake_val * float(_handling["reverse_accel"]) * delta)

	# Жёсткий пит-лимитер, сопротивление офф-трека, аэродинамическое сопротивление и накат
	if surf_drag > 0.0 and not pit_limiter_active:
		fwd_speed = move_toward(fwd_speed, 0.0, surf_drag * delta)
	if pit_limiter_active and fwd_speed > top_speed:
		fwd_speed = move_toward(fwd_speed, top_speed, 75.0 * delta)
	elif throttle_val < 0.05 and brake_val < 0.05:
		fwd_speed = move_toward(fwd_speed, 0.0, (float(_handling["coast_drag_base"]) + abs_speed * float(_handling["coast_drag_speed_k"])) * delta)
	elif fwd_speed > top_speed:
		fwd_speed = move_toward(fwd_speed, top_speed, float(_handling["overspeed_drag"]) * delta)

	# Рулевое управление (пресет тест2: speed-sensitive + frame-independent сглаживание)
	_steer_smoothed = step_steer_smooth(_steer_smoothed, steer_raw, abs_speed, float(dmg_mods["steer_bias"]), delta)

	var corner_authority := clampf(effective_tire_grip * float(dmg_mods["downforce_mult"]) * float(aero["grip_mult"]), 0.30, 1.25)
	var speed_turn_window := clampf(abs_speed / 6.0, 0.0, 1.0)
	var high_speed_damp := lerpf(float(_handling["steer_low_speed_yaw"]), float(_handling["steer_high_speed_yaw"]), clampf(abs_speed / maxf(1.0, float(_handling["steer_ref_speed"])), 0.0, 1.0))
	var turn_direction := 1.0 if fwd_speed >= -0.5 else -1.0
	var yaw_rate := _steer_smoothed * high_speed_damp * speed_turn_window * turn_direction * clampf(0.45 + corner_authority * 0.55, 0.55, 1.08)
	var pre_vel_h := Vector3(velocity.x, 0.0, velocity.z)
	rotate_y(yaw_rate * delta)

	# Боковое сцепление, реальный андерстир и потеря скорости в дуге на убитых шинах/крыльях
	var updated_fwd := -global_transform.basis.z
	updated_fwd.y = 0.0
	updated_fwd = updated_fwd.normalized()
	var updated_right := global_transform.basis.x
	updated_right.y = 0.0
	updated_right = updated_right.normalized()

	var rotated_fwd := pre_vel_h.dot(updated_fwd)
	var rotated_lat := pre_vel_h.dot(updated_right)
	var long_dv := fwd_speed - start_fwd_speed
	fwd_speed = lerpf(rotated_fwd, start_fwd_speed, 0.85) + long_dv
	var scrub := absf(yaw_rate) * abs_speed * lerpf(0.18, 0.05, clampf(corner_authority, 0.0, 1.0))
	fwd_speed = move_toward(fwd_speed, 0.0, scrub * delta)
	var worn_slide := compute_worn_tire_slide_factors(tire_system.get_min_wear())
	var lateral_grip := base_grip * float(_handling["lateral_grip_scale"]) * effective_tire_grip * float(worn_slide["lat_grip_mult"]) * float(aero["grip_mult"]) * float(dmg_mods["downforce_mult"]) * float(dmg_mods["rear_stability_mult"])
	lat_speed = move_toward(rotated_lat, 0.0, lateral_grip * delta)

	# Лёгкий контролируемый намёк на занос при газе в повороте с выключенным TC
	if float(_handling["no_tc_oversteer_gain"]) > 0.001 and not assist_tc and throttle_val > 0.65 and absf(_steer_smoothed) > 0.35 and abs_speed > 12.0 and abs_speed < 55.0:
		if effective_tire_grip < 0.95 or throttle_val > 0.85:
			lat_speed -= signf(_steer_smoothed) * float(_handling["no_tc_oversteer_gain"]) * throttle_val * 6.0 * delta

	# Заметный срыв задней оси на почти мёртвых (<30%) и убитых (<15%) шинах
	var worn_gain := float(worn_slide["oversteer_gain"])
	if worn_gain > 0.001 and absf(_steer_smoothed) > 0.20 and abs_speed > 10.0:
		var drive_load := 0.45 + throttle_val * 0.85
		var tc_damp := 0.65 if assist_tc else 1.15
		lat_speed -= signf(_steer_smoothed) * worn_gain * drive_load * tc_damp * clampf(abs_speed / 35.0, 0.4, 1.35) * 9.5 * delta

	var max_lat := float(_handling["max_lateral_speed"])
	lat_speed = clampf(lat_speed, -max_lat, max_lat)

	var new_vel := updated_fwd * fwd_speed + updated_right * lat_speed
	var vert_vel := velocity.y
	if is_on_floor():
		vert_vel = minf(0.0, vert_vel)
	else:
		vert_vel = maxf(-45.0, vert_vel - float(_handling["gravity"]) * delta)
	new_vel.y = vert_vel
	velocity = new_vel

	if track_builder != null:
		var t_prog := track_builder.get_progress_at(global_position)
		var t_xf := track_builder.get_transform_at_progress(t_prog)
		track_lat_vel = t_xf.basis.x.dot(new_vel)
		track_fwd_speed = (-t_xf.basis.z).dot(new_vel)

	var pre_velocity := velocity
	move_and_slide()

	# Обработка столкновений и повреждений
	if get_slide_collision_count() > 0:
		_handle_collisions(pre_velocity)

	# Плавный наклон визуала по нормали пола (исправленный порядок cross — без разворота на 180°)
	if car_visual != null:
		var target_tilt := Basis.IDENTITY
		if is_on_floor():
			var local_up := (global_transform.basis.inverse() * get_floor_normal()).normalized()
			target_tilt = compute_floor_tilt_basis(local_up)
		var tilt_alpha := 1.0 - exp(-float(_handling["slope_tilt_rate"]) * delta)
		_visual_tilt_basis = _visual_tilt_basis.slerp(target_tilt, tilt_alpha)
		var target_prank_yaw := PI if prank_visual_reversed else 0.0
		_prank_visual_yaw = lerp_angle(_prank_visual_yaw, target_prank_yaw, 1.0 - exp(-7.5 * delta))
		if absf(_prank_visual_yaw) > 0.001:
			car_visual.transform.basis = _visual_tilt_basis * Basis(Vector3.UP, _prank_visual_yaw)
		else:
			car_visual.transform.basis = _visual_tilt_basis

	# Проверка гравийного отклика на геймпад
	_gravel_rumble_cooldown = maxf(0.0, _gravel_rumble_cooldown - delta)
	if current_surface == "gravel" and abs_speed > 8.0 and _gravel_rumble_cooldown <= 0.0:
		_trigger_rumble(0.25, 0.08, 0.08)
		_gravel_rumble_cooldown = 0.09

	# Обновление износа шин через TireSystem
	tire_system.update_wear(delta * maxf(0.0, tire_wear_mult), abs_speed, absf(_steer_smoothed), brake_val > 0.1 and fwd_speed > 2.0, track_wetness, tire_care_stat)
	tire_wear = tire_system.wear.duplicate()
	tire_compound = tire_system.compound

	_update_telemetry(fwd_speed)
	if engine_audio != null:
		engine_audio.update_engine(delta, rpm_ratio, throttle_val, brake_val, gear, ers_active, speed_kmh)
	_update_car_sfx(abs_speed, lat_speed)
	_update_racing_particles(abs_speed, lat_speed)
	if car_visual != null:
		car_visual.update_visuals(delta, fwd_speed, _steer_smoothed, brake_val > 0.1 and fwd_speed > 1.5, drs_active)
	var raw_long_accel := clampf((fwd_speed - _prev_fwd_speed) / maxf(delta, 0.001), -38.0, 38.0)
	_prev_fwd_speed = fwd_speed
	_cam_long_accel_smooth = lerpf(_cam_long_accel_smooth, raw_long_accel, 1.0 - exp(-3.2 * delta))
	_update_camera(delta, fwd_speed, lat_speed, _cam_long_accel_smooth)


func _setup_racing_particles() -> void:
	_spray_particles = CPUParticles3D.new()
	_spray_particles.name = "RainSprayParticles"
	_spray_particles.position = Vector3(0.0, 0.28, 2.25)
	_spray_particles.amount = 48
	_spray_particles.lifetime = 0.42
	_spray_particles.emitting = false
	_spray_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_spray_particles.emission_box_extents = Vector3(0.95, 0.14, 0.25)
	_spray_particles.direction = Vector3(0.0, 0.35, 1.0)
	_spray_particles.spread = 22.0
	_spray_particles.gravity = Vector3(0.0, -3.5, 0.0)
	_spray_particles.initial_velocity_min = 4.0
	_spray_particles.initial_velocity_max = 9.0
	_spray_particles.scale_amount_min = 0.35
	_spray_particles.scale_amount_max = 0.90
	var spray_mesh := QuadMesh.new()
	spray_mesh.size = Vector2(0.55, 0.55)
	var spray_mat := StandardMaterial3D.new()
	spray_mat.albedo_color = Color(0.84, 0.90, 0.96, 0.32)
	spray_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spray_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	spray_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spray_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	spray_mat.billboard_keep_scale = true
	spray_mesh.material = spray_mat
	_spray_particles.mesh = spray_mesh
	_spray_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_spray_particles)

	_spark_particles = CPUParticles3D.new()
	_spark_particles.name = "SparkParticles"
	_spark_particles.position = Vector3(0.0, 0.14, 1.15)
	_spark_particles.amount = 28
	_spark_particles.lifetime = 0.28
	_spark_particles.emitting = false
	_spark_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_spark_particles.emission_box_extents = Vector3(0.42, 0.04, 0.25)
	_spark_particles.direction = Vector3(0.0, 0.22, 1.0)
	_spark_particles.spread = 18.0
	_spark_particles.gravity = Vector3(0.0, -14.0, 0.0)
	_spark_particles.initial_velocity_min = 10.0
	_spark_particles.initial_velocity_max = 18.0
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.025, 0.025, 0.24)
	var spark_mat := StandardMaterial3D.new()
	spark_mat.albedo_color = Color(1.0, 0.80, 0.32)
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mesh.material = spark_mat
	_spark_particles.mesh = spark_mesh
	_spark_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_spark_particles)

	_smoke_particles = CPUParticles3D.new()
	_smoke_particles.name = "TireSmokeParticles"
	_smoke_particles.position = Vector3(0.0, 0.20, 1.45)
	_smoke_particles.amount = 26
	_smoke_particles.lifetime = 0.45
	_smoke_particles.emitting = false
	_smoke_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_smoke_particles.emission_box_extents = Vector3(0.85, 0.08, 0.35)
	_smoke_particles.direction = Vector3(0.0, 0.45, 1.0)
	_smoke_particles.spread = 30.0
	_smoke_particles.gravity = Vector3(0.0, 0.4, 0.0)
	_smoke_particles.initial_velocity_min = 2.0
	_smoke_particles.initial_velocity_max = 5.0
	_smoke_particles.scale_amount_min = 0.35
	_smoke_particles.scale_amount_max = 0.85
	var smoke_mesh := QuadMesh.new()
	smoke_mesh.size = Vector2(0.45, 0.45)
	var smoke_mat := StandardMaterial3D.new()
	smoke_mat.albedo_color = Color(0.88, 0.88, 0.90, 0.26)
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	smoke_mat.billboard_keep_scale = true
	smoke_mesh.material = smoke_mat
	_smoke_particles.mesh = smoke_mesh
	_smoke_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_smoke_particles)


func apply_graphics_settings(cfg: Dictionary) -> void:
	if car_visual != null:
		car_visual.set_contact_shadow_visible(bool(cfg.get("contact_shadows", true)))
	_particles_mode = str(cfg.get("racing_particles", "full"))
	var off := (_particles_mode == "off")
	var spray_amt := 48 if _particles_mode == "full" else 24
	var spark_amt := 28 if _particles_mode == "full" else 14
	var smoke_amt := 26 if _particles_mode == "full" else 12
	if _spray_particles != null:
		_spray_particles.visible = not off
		if off:
			_spray_particles.emitting = false
		else:
			_spray_particles.amount = spray_amt
	if _spark_particles != null:
		_spark_particles.visible = not off
		if off:
			_spark_particles.emitting = false
		else:
			_spark_particles.amount = spark_amt
	if _smoke_particles != null:
		_smoke_particles.visible = not off
		if off:
			_smoke_particles.emitting = false
		else:
			_smoke_particles.amount = smoke_amt


func _update_racing_particles(_abs_speed: float, lat_speed: float) -> void:
	if _particles_mode == "off" or in_pit_stop:
		if _spray_particles != null:
			_spray_particles.emitting = false
		if _spark_particles != null:
			_spark_particles.emitting = false
		if _smoke_particles != null:
			_smoke_particles.emitting = false
		return
	if _spray_particles != null:
		var spray_on := track_wetness > 0.20 and speed_kmh > 65.0
		_spray_particles.emitting = spray_on
		if spray_on:
			_spray_particles.initial_velocity_max = clampf(6.0 + speed_kmh * 0.04, 6.0, 18.0)
	if _spark_particles != null:
		_spark_particles.emitting = speed_kmh > 215.0 and (current_surface == "curb" or speed_kmh > 265.0 or absf(lat_speed) > 5.0)
	if _smoke_particles != null:
		_smoke_particles.emitting = speed_kmh > 35.0 and track_wetness < 0.35 and ((brake_val > 0.72 and not assist_abs) or absf(lat_speed) > 6.5 or current_surface == "gravel")


func _silence_car_loops() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am == null:
		return
	for ch: String in ["tire_screech", "wind_rush", "curb_rumble", "ers_boost"]:
		am.call("stop_loop_sfx", ch)


func _update_car_sfx(abs_speed: float, lat_speed: float) -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am == null:
		return
	if drs_active != _prev_drs_active:
		_prev_drs_active = drs_active
		am.call("play_sfx", "res://assets/audio/sfx/drs_open.wav" if drs_active else "res://assets/audio/sfx/drs_close.wav", -4.0)
	if pit_limiter_active and not _prev_pit_limiter:
		am.call("play_sfx", "res://assets/audio/sfx/pit_limiter_beep.wav", -4.0)
	_prev_pit_limiter = pit_limiter_active

	var slip_mag := clampf((absf(lat_speed) - 3.0) / 10.0, 0.0, 0.75)
	if brake_val > 0.72 and not assist_abs and abs_speed > 20.0:
		slip_mag = maxf(slip_mag, 0.55)
	slip_mag *= (1.0 - track_wetness * 0.65)
	am.call("update_loop_sfx", "tire_screech", "res://assets/audio/sfx/tire_screech.wav", slip_mag * 0.72, clampf(0.92 + abs_speed / 160.0, 0.88, 1.15))

	var wind_lvl := clampf((speed_kmh - 170.0) / 170.0, 0.0, 1.0) * (0.42 if camera_mode == CameraMode.CHASE else 0.58)
	am.call("update_loop_sfx", "wind_rush", "res://assets/audio/sfx/wind_rush.wav", wind_lvl, clampf(0.85 + wind_lvl * 0.45, 0.85, 1.22))

	var curb_lvl := 0.0
	if track_builder != null and abs_speed > 10.0 and not pit_limiter_active:
		var lat_off := absf(track_builder.get_lateral_offset_at(global_position))
		var half_w := track_builder.get_half_road_width()
		if lat_off >= half_w - 0.6 and not track_builder.is_on_pit_lane(global_position):
			var off_factor := clampf((lat_off - (half_w - 0.6)) / 3.0, 0.25, 1.0)
			curb_lvl = off_factor * clampf(abs_speed / 55.0, 0.15, 0.78)
	am.call("update_loop_sfx", "curb_rumble", "res://assets/audio/sfx/curb_rumble.wav", curb_lvl, clampf(0.80 + abs_speed / 120.0, 0.80, 1.25))

	var ers_lvl := 0.42 if ers_active else 0.0
	am.call("update_loop_sfx", "ers_boost", "res://assets/audio/sfx/ers_boost.wav", ers_lvl, clampf(0.95 + speed_kmh / 420.0, 0.95, 1.35))


func _handle_collisions(pre_velocity: Vector3) -> void:
	var threshold := float(_handling["impact_threshold_mps"])
	for i: int in range(get_slide_collision_count()):
		var col := get_slide_collision(i)
		var norm := col.get_normal()
		if norm.y > 0.7:
			continue
		var approach := compute_impact_speed(pre_velocity, norm)
		if approach > threshold:
			var collider := col.get_collider()
			if collider != null and collider.has_meta("ai_driver"):
				ai_contact.emit(collider.get_meta("ai_driver"), approach)
			var local_norm := global_transform.basis.inverse() * norm
			if not invincible_car:
				var hit_node := damage_system.apply_impact(local_norm, approach)
				if hit_node != "":
					impact_occurred.emit(hit_node, damage_system.get_state(hit_node), approach)
					_trigger_rumble(clampf(approach / 55.0, 0.15, 0.7), clampf(approach / 40.0, 0.2, 1.0), 0.22)
					var am := get_node_or_null("/root/AudioManager")
					if am != null:
						var crash_path := "res://assets/audio/sfx/crash_heavy.wav" if approach >= 22.0 else "res://assets/audio/sfx/crash_light.wav"
						am.call("play_sfx", crash_path, 0.0, randf_range(0.94, 1.06))
			# Упругий отскок от стены чтобы не прилипать
			velocity = pre_velocity.slide(norm) * 0.78 + norm * 2.5
			break


func _trigger_rumble(weak: float, strong: float, duration: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return
	for jid: int in pads:
		Input.start_joy_vibration(jid, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), maxf(0.02, duration))


func _update_telemetry(fwd_speed: float) -> void:
	speed_kmh = absf(fwd_speed) * 3.6
	if fwd_speed < -1.0:
		gear = "R"
		rpm_ratio = clampf(absf(fwd_speed) / 18.0, 0.2, 0.95)
	elif speed_kmh < 4.0:
		gear = "N"
		rpm_ratio = 0.15 + throttle_val * 0.35
	else:
		const GEAR_THRESHOLDS: Array[float] = [0.0, 88.0, 134.0, 174.0, 212.0, 248.0, 282.0, 316.0, 365.0]
		var gear_idx := 8
		for gi: int in range(8):
			if speed_kmh < GEAR_THRESHOLDS[gi + 1]:
				gear_idx = gi + 1
				break
		gear = str(gear_idx)
		var band_min := GEAR_THRESHOLDS[gear_idx - 1]
		var band_max := GEAR_THRESHOLDS[gear_idx]
		var floor_rpm := 0.22 if gear_idx == 1 else 0.38
		var span := maxf(1.0, band_max - band_min)
		rpm_ratio = clampf(floor_rpm + ((speed_kmh - band_min) / span) * (1.0 - floor_rpm), floor_rpm, 1.0)


static func step_camera_axis(
	current: float,
	target: float,
	rate_in: float,
	rate_out: float,
	delta: float
) -> float:
	if delta >= 0.99:
		return target
	var moving_out := absf(target) > absf(current) and (is_zero_approx(current) or signf(target) == signf(current))
	var rate := rate_in if moving_out else rate_out
	return lerpf(current, target, 1.0 - exp(-rate * delta))


static func compute_dynamic_camera_offsets(
	mode: int,
	steer_smoothed: float,
	fwd_speed: float,
	lat_speed: float,
	long_accel: float,
	drs_on: bool,
	ers_on: bool,
	enabled: bool
) -> Dictionary:
	if not enabled:
		return {
			"lat_x": 0.0,
			"apex_x": 0.0,
			"long_z": 0.0,
			"roll_rad": 0.0,
			"fov_bonus": 0.0,
		}
	var abs_speed := absf(fwd_speed)
	var speed_factor := clampf(abs_speed / 30.0, 0.0, 1.0)
	var turn_signal := clampf(steer_smoothed + clampf(-lat_speed / 22.0, -0.25, 0.25), -1.15, 1.15)
	match mode:
		CameraMode.CHASE:
			return {
				"lat_x": clampf(turn_signal * 0.28 * speed_factor, -0.34, 0.34),
				"apex_x": clampf(-turn_signal * 0.68 * speed_factor, -0.85, 0.85),
				"long_z": clampf(long_accel * 0.008, -0.22, 0.28) + (0.12 if ers_on else 0.0),
				"roll_rad": clampf(-turn_signal * 0.016 * speed_factor, -0.020, 0.020),
				"fov_bonus": (1.2 if drs_on else 0.0) + (1.8 if ers_on else 0.0),
			}
		CameraMode.T_CAM:
			return {
				"lat_x": 0.0,
				"apex_x": clampf(-turn_signal * 0.48 * speed_factor, -0.60, 0.60),
				"long_z": 0.0,
				"roll_rad": clampf(-turn_signal * 0.010 * speed_factor, -0.012, 0.012),
				"fov_bonus": clampf(abs_speed / 90.0 * 5.0, 0.0, 5.0) + (1.0 if ers_on else 0.0),
			}
		CameraMode.BUMPER:
			return {
				"lat_x": 0.0,
				"apex_x": clampf(-turn_signal * 0.32 * speed_factor, -0.40, 0.40),
				"long_z": 0.0,
				"roll_rad": clampf(-turn_signal * 0.008 * speed_factor, -0.009, 0.009),
				"fov_bonus": clampf(abs_speed / 90.0 * 5.0, 0.0, 5.0) + (1.0 if ers_on else 0.0),
			}
	return {"lat_x": 0.0, "apex_x": 0.0, "long_z": 0.0, "roll_rad": 0.0, "fov_bonus": 0.0}


func _update_camera(delta: float, fwd_speed: float, lat_speed: float = 0.0, long_accel: float = 0.0) -> void:
	if camera == null:
		return
	var flipped := looking_back != _prev_looking_back
	_prev_looking_back = looking_back

	if looking_back:
		var r_pos := Vector3(0.0, 2.35, -5.8)
		var r_look := Vector3(0.0, 0.95, 16.0)
		var r_fov := 72.0
		match camera_mode:
			CameraMode.T_CAM:
				r_pos = Vector3(0.0, 1.38, -0.30)
				r_look = Vector3(0.0, 0.90, 20.0)
				r_fov = 76.0
			CameraMode.BUMPER:
				r_pos = Vector3(0.0, 0.85, 2.55)
				r_look = Vector3(0.0, 0.65, 20.0)
				r_fov = 78.0
		var rt := 1.0 if (flipped or delta >= 0.99) else (1.0 - exp(-18.0 * delta))
		camera.position = camera.position.lerp(r_pos, rt)
		camera.look_at(to_global(r_look), Vector3.UP)
		camera.fov = lerpf(camera.fov, r_fov, rt)
		if flipped:
			camera.reset_physics_interpolation()
		return

	var target_pos := Vector3.ZERO
	var target_look := Vector3.ZERO
	var target_fov := 68.0

	match camera_mode:
		CameraMode.CHASE:
			target_pos = Vector3(0.0, 2.55, 6.2)
			target_look = Vector3(0.0, 0.9, -8.0)
			target_fov = clampf(66.0 + (absf(fwd_speed) / 90.0) * 16.0, 66.0, 84.0)
		CameraMode.T_CAM:
			target_pos = Vector3(0.0, 1.32, 0.35)
			target_look = Vector3(0.0, 0.85, -18.0)
			target_fov = 74.0
		CameraMode.BUMPER:
			target_pos = Vector3(0.0, 0.62, -2.55)
			target_look = Vector3(0.0, 0.55, -20.0)
			target_fov = 78.0

	var dyn := compute_dynamic_camera_offsets(camera_mode, _steer_smoothed, fwd_speed, lat_speed, long_accel, drs_active, ers_active, assist_dynamic_camera)
	var cam_dt := 1.0 if flipped else delta
	_cam_lat_offset = step_camera_axis(_cam_lat_offset, float(dyn["lat_x"]), 4.2, 12.5, cam_dt)
	_cam_apex_x = step_camera_axis(_cam_apex_x, float(dyn["apex_x"]), 4.2, 12.5, cam_dt)
	_cam_long_offset = step_camera_axis(_cam_long_offset, float(dyn["long_z"]), 5.0, 9.5, cam_dt)
	_cam_roll_rad = step_camera_axis(_cam_roll_rad, float(dyn["roll_rad"]), 3.6, 11.5, cam_dt)

	target_pos.x += _cam_lat_offset
	target_pos.z += _cam_long_offset
	target_look.x += _cam_apex_x
	target_fov = clampf(target_fov + float(dyn["fov_bonus"]), 64.0, 90.0)

	var t := 1.0 if (flipped or delta >= 0.99) else (1.0 - exp(-14.0 * delta))
	camera.position = camera.position.lerp(target_pos, t)
	camera.look_at(to_global(target_look), Vector3.UP)
	if absf(_cam_roll_rad) > 0.0005:
		camera.rotate_object_local(Vector3.FORWARD, _cam_roll_rad)
	var fov_t := 1.0 if (flipped or delta >= 0.99) else (1.0 - exp(-6.0 * delta))
	camera.fov = lerpf(camera.fov, target_fov, fov_t)
	if flipped:
		camera.reset_physics_interpolation()


func _snap_camera_immediately() -> void:
	if camera == null:
		return
	_prev_looking_back = looking_back
	_update_camera(1.0, 0.0, 0.0, 0.0)
	camera.reset_physics_interpolation()
