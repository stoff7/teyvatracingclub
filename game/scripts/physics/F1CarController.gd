class_name F1CarController
extends CharacterBody3D
## Кастомный аркадно-симкадный контроллер болида F1 (без VehicleBody3D).

signal impact_occurred(node_id: String, state: String, speed_mps: float)
signal ai_contact(ai_driver: Node, speed_mps: float)
signal camera_mode_changed(mode_name: String)

enum CameraMode { CHASE, T_CAM, BUMPER }

const CAMERA_NAMES: Array[String] = ["Chase", "T-Cam", "Bumper"]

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

var _steer_smoothed: float = 0.0
var _controls_locked: bool = false
var _engine_player: AudioStreamPlayer


func _ready() -> void:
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

	camera = Camera3D.new()
	camera.name = "CarCamera"
	camera.fov = 68.0
	camera.far = 1800.0
	add_child(camera)
	_snap_camera_immediately()
	_setup_engine_audio()


func _setup_engine_audio() -> void:
	var path := "res://assets/audio/sfx/engine_loop.wav"
	if not ResourceLoader.exists(path):
		return
	var stream: Variant = load(path)
	if stream is AudioStream:
		var play_stream: AudioStream = stream as AudioStream
		if play_stream is AudioStreamWAV:
			var wav_src := play_stream as AudioStreamWAV
			if wav_src.loop_mode == AudioStreamWAV.LOOP_DISABLED and wav_src.format == AudioStreamWAV.FORMAT_16_BITS and wav_src.mix_rate > 0:
				var wav := wav_src.duplicate() as AudioStreamWAV
				if wav != null:
					wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
					wav.loop_begin = 0
					wav.loop_end = maxi(1, int(round(wav.get_length() * float(wav.mix_rate))))
					play_stream = wav
		_engine_player = AudioStreamPlayer.new()
		_engine_player.stream = play_stream
		_engine_player.volume_db = -18.0
		add_child(_engine_player)
		_engine_player.play()


func _setup_collision() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.56, 0.85, 4.25)
	col.shape = box
	col.position = Vector3(0, 0.50, -0.10)
	add_child(col)
	floor_max_angle = deg_to_rad(30.0)


func configure_from_team(team: Dictionary, upgrades: Dictionary, assists: Dictionary) -> void:
	var stats: Dictionary = team.get("stats", {})
	var spd := float(stats.get("speed", 7)) + float(upgrades.get("speed", 0)) * 0.4
	var df := float(stats.get("downforce", 7)) + float(upgrades.get("downforce", 0)) * 0.4
	var ers := float(stats.get("ers", 7)) + float(upgrades.get("ers_capacity", 0)) * 0.5

	base_top_speed = 76.0 + spd * 1.15
	base_accel = 29.0 + spd * 0.85
	base_grip = 13.2 + df * 0.52
	base_ers_capacity = 90.0 + ers * 2.5
	ers_charge = base_ers_capacity
	tire_care_stat = float(stats.get("tire_care", 7)) + float(upgrades.get("tire_wear", 0)) * 0.5

	assist_tc = bool(assists.get("tc", true))
	assist_abs = bool(assists.get("abs", true))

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


func _physics_process(delta: float) -> void:
	if _controls_locked or in_pit_stop:
		velocity = velocity.move_toward(Vector3.ZERO, 28.0 * delta)
		move_and_slide()
		_update_telemetry(0.0)
		return

	if Input.is_action_just_pressed("camera_switch"):
		cycle_camera()

	var steer_raw := Input.get_axis("steer_right", "steer_left")
	throttle_val = Input.get_action_strength("accelerate")
	brake_val = Input.get_action_strength("brake")

	var dmg_mods := damage_system.get_physics_modifiers()
	var tire_grip := tire_system.get_grip_multiplier(track_wetness)
	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := global_transform.basis.x
	right.y = 0.0
	right = right.normalized()

	var fwd_speed := velocity.dot(forward)
	var lat_speed := velocity.dot(right)
	var abs_speed := absf(fwd_speed)

	# Проверка зоны DRS (с учётом круга, дождя и интервала гонки)
	drs_available = false
	if track_builder != null and drs_allowed_by_race and track_wetness < 0.35:
		var prog := track_builder.get_progress_at(global_position)
		drs_available = track_builder.is_in_drs_zone(prog) and bool(dmg_mods["drs_allowed"])

	if Input.is_action_just_pressed("drs_toggle") and drs_available and fwd_speed > 25.0:
		drs_active = not drs_active
	if not drs_available or brake_val > 0.15 or fwd_speed < 20.0:
		drs_active = false

	# Батарея ERS (MGU-K: сильная зарядка на торможении и рекуперация при отпускании газа)
	ers_active = Input.is_action_pressed("ers_boost") and ers_charge > 1.0 and throttle_val > 0.2
	if ers_active:
		ers_charge = maxf(0.0, ers_charge - 22.0 * delta)
	elif brake_val > 0.1 and abs_speed > 8.0:
		ers_charge = minf(base_ers_capacity, ers_charge + 28.0 * brake_val * delta)
	elif throttle_val < 0.08 and abs_speed > 12.0:
		ers_charge = minf(base_ers_capacity, ers_charge + 10.5 * clampf(abs_speed / 55.0, 0.4, 1.2) * delta)

	# Максимальная скорость и разгон
	var top_speed := base_top_speed * float(dmg_mods["top_speed_mult"]) * tire_system.get_speed_multiplier()
	if drs_active:
		top_speed *= 1.11
	if ers_active:
		top_speed *= 1.06
	if slipstream_active:
		top_speed *= 1.05
	if pit_limiter_active:
		top_speed = minf(top_speed, 22.2) # 80 км/ч на пит-лейне

	var accel_force := base_accel * float(dmg_mods["accel_mult"]) * clampf(tire_grip, 0.32, 1.1)
	if ers_active:
		accel_force *= 1.28
	if slipstream_active:
		accel_force *= 1.06

	# Ускорение / торможение / задний ход
	if throttle_val > 0.05 and (not pit_limiter_active or fwd_speed < top_speed):
		var tc_mult := 1.0 if assist_tc else (0.94 if absf(steer_raw) > 0.5 and fwd_speed < 25.0 else 1.04)
		var speed_factor := clampf(1.0 - (fwd_speed / top_speed) * 0.45, 0.2, 1.0)
		fwd_speed += throttle_val * accel_force * speed_factor * tc_mult * delta
		if pit_limiter_active:
			fwd_speed = minf(fwd_speed, top_speed)
	if brake_val > 0.05:
		if fwd_speed > 1.5:
			var abs_mult := 1.0 if assist_abs else 0.92
			var brake_grip := clampf(tire_grip, 0.35, 1.08)
			fwd_speed = maxf(0.0, fwd_speed - brake_val * 54.0 * float(dmg_mods["brake_mult"]) * brake_grip * abs_mult * delta)
		else:
			# Задний ход
			fwd_speed = maxf(-18.0, fwd_speed - brake_val * 16.0 * delta)

	# Жёсткий пит-лимитер, аэродинамическое сопротивление и накат
	if pit_limiter_active and fwd_speed > top_speed:
		fwd_speed = move_toward(fwd_speed, top_speed, 75.0 * delta)
	elif throttle_val < 0.05 and brake_val < 0.05:
		fwd_speed = move_toward(fwd_speed, 0.0, (5.5 + abs_speed * 0.09) * delta)
	elif fwd_speed > top_speed:
		fwd_speed = move_toward(fwd_speed, top_speed, 22.0 * delta)

	# Рулевое управление (острое в медленных поворотах, стабильное на высокой скорости)
	var target_steer := steer_raw + float(dmg_mods["steer_bias"]) * clampf(abs_speed / 45.0, 0.0, 1.0)
	_steer_smoothed = lerpf(_steer_smoothed, target_steer, clampf(delta * 11.5, 0.0, 1.0))

	var corner_authority := clampf(tire_grip * float(dmg_mods["downforce_mult"]), 0.34, 1.12)
	var speed_turn_window := clampf(abs_speed / 6.0, 0.0, 1.0)
	var high_speed_damp := lerpf(2.35, 1.12, clampf(abs_speed / 82.0, 0.0, 1.0))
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
	var grip_transfer := clampf(corner_authority * 0.85, 0.32, 0.90)
	fwd_speed = lerpf(rotated_fwd, fwd_speed, grip_transfer)
	lat_speed = lerpf(rotated_lat, lat_speed, grip_transfer)
	var scrub := absf(yaw_rate) * abs_speed * lerpf(0.26, 0.07, clampf(corner_authority, 0.0, 1.0))
	fwd_speed = move_toward(fwd_speed, 0.0, scrub * delta)

	var grip := base_grip * tire_grip * float(dmg_mods["downforce_mult"]) * float(dmg_mods["rear_stability_mult"])
	lat_speed = move_toward(lat_speed, 0.0, grip * delta)
	lat_speed = clampf(lat_speed, -22.0, 22.0)

	var new_vel := updated_fwd * fwd_speed + updated_right * lat_speed
	new_vel.y = -4.0 if not is_on_floor() else 0.0
	velocity = new_vel

	if track_builder != null:
		var t_prog := track_builder.get_progress_at(global_position)
		var t_xf := track_builder.get_transform_at_progress(t_prog)
		track_lat_vel = t_xf.basis.x.dot(new_vel)
		track_fwd_speed = (-t_xf.basis.z).dot(new_vel)

	var pre_speed := velocity.length()
	move_and_slide()

	# Обработка столкновений и повреждений
	if get_slide_collision_count() > 0:
		_handle_collisions(pre_speed)

	# Обновление износа шин через TireSystem
	tire_system.update_wear(delta, abs_speed, absf(_steer_smoothed), brake_val > 0.1 and fwd_speed > 2.0, track_wetness, tire_care_stat)
	tire_wear = tire_system.wear.duplicate()
	tire_compound = tire_system.compound

	_update_telemetry(fwd_speed)
	if car_visual != null:
		car_visual.update_visuals(delta, fwd_speed, _steer_smoothed, brake_val > 0.1 and fwd_speed > 1.5, drs_active)
	_update_camera(delta, fwd_speed)


func _handle_collisions(pre_speed: float) -> void:
	for i: int in range(get_slide_collision_count()):
		var col := get_slide_collision(i)
		var norm := col.get_normal()
		if norm.y > 0.7:
			continue
		var impact_speed := absf(velocity.dot(norm) - pre_speed * 0.5)
		var approach := maxf(impact_speed, pre_speed * absf((-global_transform.basis.z).dot(-norm)))
		if approach > 7.5:
			var collider := col.get_collider()
			if collider != null and collider.has_meta("ai_driver"):
				ai_contact.emit(collider.get_meta("ai_driver"), approach)
			var local_norm := global_transform.basis.inverse() * norm
			var hit_node := damage_system.apply_impact(local_norm, approach)
			if hit_node != "":
				impact_occurred.emit(hit_node, damage_system.get_state(hit_node), approach)
				AudioManager.play_sfx("res://assets/audio/sfx/crash_light.wav")
			# Упругий отскок от стены чтобы не прилипать
			velocity = velocity.slide(norm) * 0.78 + norm * 2.5
			break


func _update_telemetry(fwd_speed: float) -> void:
	speed_kmh = absf(fwd_speed) * 3.6
	if fwd_speed < -1.0:
		gear = "R"
		rpm_ratio = clampf(absf(fwd_speed) / 18.0, 0.2, 0.95)
	elif speed_kmh < 4.0:
		gear = "N"
		rpm_ratio = 0.15 + throttle_val * 0.35
	else:
		var gear_idx := clampi(int(speed_kmh / 39.0) + 1, 1, 8)
		gear = str(gear_idx)
		var band_min := float(gear_idx - 1) * 39.0
		rpm_ratio = clampf(0.35 + ((speed_kmh - band_min) / 39.0) * 0.65, 0.3, 1.0)
	if _engine_player != null:
		_engine_player.pitch_scale = lerpf(0.7, 2.1, rpm_ratio)


func _update_camera(delta: float, fwd_speed: float) -> void:
	if camera == null:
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

	var t := clampf(delta * 14.0, 0.0, 1.0)
	camera.position = camera.position.lerp(target_pos, t)
	camera.look_at(to_global(target_look), Vector3.UP)
	camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 6.0, 0.0, 1.0))


func _snap_camera_immediately() -> void:
	if camera == null:
		return
	_update_camera(1.0, 0.0)
