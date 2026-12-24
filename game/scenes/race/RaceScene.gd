extends Node3D
## Основная 3D-сцена гонки: 10 болидов, 5 огней старта, шины, пит-стоп, погода, Timing Tower и итоги.

var _config: RaceConfig
var _team: Dictionary
var _track: TrackBuilder
var _car: F1CarController
var _weather: WeatherController
var _sun: DirectionalLight3D
var _base_sun_energy: float = 1.35
var _base_fog_density: float = 0.0
var _env: Environment
var _rain_particles: CPUParticles3D
var _biome_particles: CPUParticles3D
var _ai_drivers: Array[AIDriver] = []
var _cutscene: RaceCutsceneDirector
var _in_start_cutscene: bool = false
var _pending_finish_table: Array[Dictionary] = []
var _pending_player_pos: int = 1

# Стартовая процедура (5 красных огней)
var _countdown_stage: int = 0 # 0..4 зажигаются огни, 5 пауза перед стартом, 6 гонка идёт
var _countdown_timer: float = 0.7
var _start_hold_duration: float = 0.75
var _race_started: bool = false
var _race_finished: bool = false

# Телеметрия игрока
var _player_lap: int = 0
var _player_total_progress: float = -0.02
var _total_race_time: float = 0.0
var _lap_time: float = 0.0
var _best_lap: float = 0.0
var _prev_progress: float = 0.98
var _passed_s1: bool = false
var _passed_s2: bool = false
var _player_penalties_sec: int = 0
var _contact_warnings: int = 0
var _last_ai_contact_ms: int = -10000
var _had_crash: bool = false
var _last_red_boar_pos: int = 99
var _red_boar_radio_cooldown: float = 0.0
var _last_player_pos: int = 99
var _tamam_radio_cooldown: float = 0.0
var _overtake_whoosh_cooldown: float = 0.0
var _last_radio_sfx_ms: int = -10000
var _fastest_lap_driver_id: String = ""
var _fastest_lap_time: float = 0.0
var _fastest_lap_code: String = ""

# Пит-стоп игрока
var _pit_requested: bool = false
var _pit_target_compound: String = "hard"
var _pit_repair_all: bool = false
var _pit_key5_was_down: bool = false
var _pit_stop_timer: float = 0.0
var _pit_stop_total: float = 2.8
var _pit_stops_count: int = 0
var _pit_exit_cooldown: float = 0.0

# HUD-узлы
var _telemetry_widget: CarTelemetryWidget
var _minimap_widget: MinimapWidget
var _timing_tower: F1TimingTower
var _lap_label: Label
var _time_label: Label
var _best_label: Label
var _weather_label: Label
var _practice_hint_label: Label
var _drs_panel: PanelContainer
var _drs_label: Label
var _slipstream_label: Label
var _speed_label: Label
var _gear_label: Label
var _cam_label: Label
var _ers_bar: ProgressBar
var _ers_mode_lbl: Label
var _throttle_bar: ProgressBar
var _brake_bar: ProgressBar
var _rpm_leds: Array[ColorRect] = []

# Стартовые огни (HUD) + Пит-меню
var _lights_panel: PanelContainer
var _light_dots: Array[Panel] = []
var _tower_refresh_timer: float = 0.0
var _pit_panel: PanelContainer
var _pit_status_lbl: Label
var _pit_progress_panel: PanelContainer
var _pit_progress_bar: ProgressBar

# Тим-радио тост
var _radio_panel: PanelContainer
var _radio_sender_lbl: Label
var _radio_text_lbl: Label
var _radio_timer: float = 0.0

# Пауза и финиш
var _pause_overlay: Control
var _casual_check: CheckButton
var _tc_check: CheckButton
var _abs_check: CheckButton
var _rain_test_btn: Button
var _chocolate_toast: Label
var _chocolate_restarting: bool = false
var _practice_finish_btn: Button
var _finish_overlay: Control


var _player_grid_slot: int = 4

# Мультиплеер
var _is_mp: bool = false
var _mp_paused: bool = false
var _remote_players: Dictionary = {} # int peer_id -> RemoteCarProxy
var _remote_bots: Dictionary = {} # String driver_id -> RemoteCarProxy
var _mp_state_send_timer: float = 0.0
var _mp_bots_send_timer: float = 0.0
var _mp_waiting_sync: bool = false
var _mp_sync_timeout: float = 8.0
var _mp_loaded_peers: Dictionary = {}
var _mp_status_label: Label = null
var _mp_local_display_name: String = ""
var _mp_local_code: String = "YUR"
var _last_remote_contact_ms: int = -10000
var _mp_max_leader_lap: int = 1


func _ready() -> void:
	_config = GameState.pending_race_config
	if _config == null:
		_config = SeasonManager.build_race_config("mondstadt", "race", SeasonManager.get_track_default_laps("mondstadt"))
	_is_mp = _config.multiplayer_mode
	_team = GameState.get_team(_config.player_team_id)
	_pit_target_compound = str(_config.player_strategy.get("next_compound", "hard"))
	if _is_mp:
		_player_grid_slot = clampi(_config.player_grid_slot, 0, 9)
		_mp_local_display_name = _resolve_mp_local_name()
		_mp_local_code = _make_code(_mp_local_display_name)
	else:
		_player_grid_slot = clampi(SeasonManager.player_grid_pos - 1, 0, 9) if (GameState.in_career_mode and _config.session_type == "race") else 4

	_build_3d_world()
	if _is_mp:
		_spawn_multiplayer_grid()
	else:
		_spawn_ai_grid()
	_build_hud()
	_build_pause_menu()

	if _is_mp:
		_connect_mp_signals()
		if NetworkManager.is_host or not NetworkManager.is_online:
			_weather.on_lap_changed(1)
		_in_start_cutscene = false
		_lights_panel.visible = true
		_mp_waiting_sync = true
		_mp_sync_timeout = 8.0
		if _mp_status_label != null:
			_mp_status_label.visible = true
			_mp_status_label.text = "ОЖИДАНИЕ ПОДКЛЮЧЕНИЯ ПИЛОТОВ..."
		if NetworkManager.my_peer_id > 0:
			_mp_loaded_peers[NetworkManager.my_peer_id] = true
		NetworkManager.send_race_loaded()
		_show_radio(
			"ДИРЕКЦИЯ ГОНКИ",
			"Онлайн Гран-при! Стартуешь P%d, %s. Ждём 5 стартовых огней." % [_player_grid_slot + 1, _mp_local_display_name],
			4.5
		)
	elif _config.session_type != "race":
		_race_started = true
		_countdown_stage = 6
		_lights_panel.visible = false
		_timing_tower.visible = false
		_track.set_start_lights(0, true)
		_car.set_controls_locked(false)
		AudioManager.play_music(_get_race_music_path())
		var roll_xf := _track.get_transform_at_progress(0.90)
		roll_xf.origin.y = 0.12
		_car.global_transform = roll_xf
		_car.velocity = -roll_xf.basis.z * 46.0
		_prev_progress = 0.90
		_player_total_progress = -0.10
		if _config.session_type == "practice":
			_lap_label.text = "ПРАКТИКА • ПРОГРЕВ (∞)"
			var targets := SeasonManager.get_practice_targets()
			_practice_hint_label.text = "Золото <= %.1fс • Серебро <= %.1fс\n[ESC] Завершить или перезапустить бесплатно" % [float(targets["gold"]), float(targets["silver"])]
			_practice_hint_label.visible = true
			_show_radio("ИНЖЕНЕР %s" % str(_team.get("engineer", "Команды")).to_upper(), "Свободная практика: катайся сколько угодно кругов! [ESC] — завершить (в зачёт лучший круг) или перезапустить бесплатно.", 4.8)
		else:
			_lap_label.text = "%s • 1 КРУГ" % _config.session_type.to_upper()
			_practice_hint_label.visible = false
			_show_radio("ИНЖЕНЕР %s" % str(_team.get("engineer", "Команды")).to_upper(), "Старт с хода! Покажи чистое время круга.", 4.0)
	else:
		_weather.on_lap_changed(1)
		if _cutscene != null:
			_in_start_cutscene = true
			_lights_panel.visible = false
			_cutscene.play_start_grid(
				_car,
				_track.get_start_transform(0),
				"ГРАН-ПРИ: %s" % str(_track.track_config.get("nation", "ТЕЙВАТ")).to_upper(),
				"Стартовая решётка • %s стартует P%d" % [GameState.player_name, _player_grid_slot + 1],
				_car.camera
			)
		else:
			_show_radio(
				"ИНЖЕНЕР %s" % str(_team.get("engineer", "Команды")).to_upper(),
				"Стартуем P%d, %s! Следи за 5 огнями. [P] — пит-стоп, [E] — DRS со 2-го круга." % [_player_grid_slot + 1, GameState.player_name],
				4.5
			)


func _exit_tree() -> void:
	_disconnect_mp_signals()
	AudioManager.stop_all_loops()
	AudioManager.stop_jingle()


func _get_race_music_path() -> String:
	if _config != null and _config.track_id == "sumeru_desert":
		return "res://assets/audio/music/tamam_full.ogg"
	var tracks: Array[String] = [
		"res://assets/audio/music/race_01.ogg",
		"res://assets/audio/music/race_02.ogg",
		"res://assets/audio/music/race_03.ogg",
	]
	var idx := 0
	if _config != null:
		idx = abs(_config.round_index + _config.track_id.hash()) % tracks.size()
	return tracks[idx]


func _build_3d_world() -> void:
	_track = TrackBuilder.new()
	_track.name = "TrackBuilder"
	add_child(_track)
	_track.build_from_track_id(_config.track_id)
	_track.set_start_lights(0, false)

	_weather = WeatherController.new()
	_weather.name = "WeatherController"
	add_child(_weather)
	_weather.configure(_config.weather_plan)
	_weather.weather_warning.connect(func(msg: String) -> void:
		_show_radio("МЕТЕОРОЛОГ / %s" % str(_team.get("engineer", "Инженер")).to_upper(), msg, 5.2)
	)
	_weather.rain_state_changed.connect(_on_rain_state_changed)

	# Небо, туман и освещение биома
	var cfg_t: Dictionary = _track.track_config
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color.from_string(str(cfg_t.get("sky_top", "#2563EB")), Color(0.15, 0.39, 0.92))
	sky_mat.sky_horizon_color = Color.from_string(str(cfg_t.get("sky_horizon", "#BAE6FD")), Color(0.73, 0.90, 0.99))
	var sky_gnd := Color.from_string(str(cfg_t.get("sky_ground_color", cfg_t.get("ground_color", "#3F6212"))), Color(0.25, 0.38, 0.07))
	sky_mat.ground_horizon_color = sky_gnd
	sky_mat.ground_bottom_color = sky_gnd.darkened(0.35)
	sky_mat.sun_angle_max = 8.0
	sky_mat.sun_curve = 0.12
	sky.sky_material = sky_mat
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = float(cfg_t.get("ambient_energy", 0.72))
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 1.06
	_env.adjustment_enabled = true
	_env.adjustment_saturation = 1.08
	_env.adjustment_contrast = 1.03
	_env.glow_enabled = true
	_env.glow_bloom = 0.15
	_env.glow_intensity = 0.45
	_env.glow_hdr_threshold = 1.15

	var fog_on := bool(cfg_t.get("fog_enabled", false))
	_base_fog_density = float(cfg_t.get("fog_density", 0.00024)) if fog_on else 0.00022
	_env.fog_enabled = true
	_env.fog_light_color = Color.from_string(str(cfg_t.get("fog_color", cfg_t.get("sky_horizon", "#BAE6FD"))), Color(0.7, 0.8, 0.9))
	_env.fog_density = _base_fog_density
	_env.fog_aerial_perspective = 0.45 if not fog_on else 0.38

	var world_env := WorldEnvironment.new()
	world_env.environment = _env
	add_child(world_env)

	_sun = DirectionalLight3D.new()
	var sun_rot: Array = cfg_t.get("sun_rotation", [-48.0, 35.0, 0.0])
	if sun_rot.size() >= 3:
		_sun.rotation_degrees = Vector3(float(sun_rot[0]), float(sun_rot[1]), float(sun_rot[2]))
	else:
		_sun.rotation_degrees = Vector3(-48.0, 35.0, 0.0)
	_base_sun_energy = float(cfg_t.get("sun_energy", 1.35))
	_sun.light_color = Color.from_string(str(cfg_t.get("sun_color", "#FFFFFF")), Color.WHITE)
	_sun.light_energy = _base_sun_energy
	_sun.shadow_enabled = true
	add_child(_sun)

	# Болид игрока
	_car = F1CarController.new()
	_car.name = "PlayerCar"
	_car.track_builder = _track
	add_child(_car)
	_car.global_transform = _track.get_start_transform(_player_grid_slot)
	_car.reset_physics_interpolation()
	_car.configure_from_team(_team, _config.upgrades, _config.assists)
	_car.tire_system.reset(str(_config.player_strategy.get("start_compound", "medium")))
	if _car.car_visual != null:
		_car.car_visual.set_tire_compound(_car.tire_system.compound)
	_car.tire_system.cliff_reached.connect(func(_c: String) -> void:
		_show_radio("ИНЖЕНЕР %s" % str(_team.get("engineer", "Инженер")).to_upper(), "Шины на клиффе! Держак падает — жми [P] и заезжай в боксы!", 4.5)
	)
	_car.impact_occurred.connect(_on_car_impact)
	_car.ai_contact.connect(_on_ai_contact)
	_car.camera_mode_changed.connect(_on_camera_changed)
	_car.set_controls_locked(true)

	_prev_progress = _track.get_progress_at(_car.global_position)
	_player_total_progress = _prev_progress - 1.0

	# Частицы дождя над игроком
	_rain_particles = CPUParticles3D.new()
	_rain_particles.amount = 180
	_rain_particles.lifetime = 0.55
	_rain_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain_particles.emission_box_extents = Vector3(14.0, 1.0, 18.0)
	_rain_particles.direction = Vector3(0, -1, -0.25)
	_rain_particles.initial_velocity_min = 24.0
	_rain_particles.initial_velocity_max = 32.0
	_rain_particles.emitting = false
	var drop_mesh := BoxMesh.new()
	drop_mesh.size = Vector3(0.03, 0.55, 0.03)
	var drop_mat := StandardMaterial3D.new()
	drop_mat.albedo_color = Color(0.75, 0.88, 1.0, 0.65)
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mesh.material = drop_mat
	_rain_particles.mesh = drop_mesh
	_rain_particles.position = Vector3(0, 10.0, -4.0)
	_car.add_child(_rain_particles)

	_setup_biome_particles(str(cfg_t.get("biome", _config.track_id)))

	_cutscene = RaceCutsceneDirector.new()
	_cutscene.name = "RaceCutsceneDirector"
	add_child(_cutscene)
	_cutscene.cutscene_finished.connect(_on_cutscene_finished)


func _setup_biome_particles(biome: String) -> void:
	var p_col := Color.TRANSPARENT
	var emit_energy := 0.0
	var p_size := Vector3(0.14, 0.04, 0.14)
	var p_dir := Vector3(0.2, -1.0, 0.1)
	var p_grav := Vector3(0.0, -1.4, 0.0)
	var p_vel_min := 1.8
	var p_vel_max := 3.6
	match biome:
		"mondstadt":
			p_col = Color(0.98, 0.99, 0.94, 0.80)
			p_size = Vector3(0.08, 0.08, 0.08)
			p_dir = Vector3(0.7, -0.35, 0.2)
			p_grav = Vector3(0.3, -0.25, 0.1)
			p_vel_min = 1.6
			p_vel_max = 3.2
		"liyue":
			p_col = Color(0.96, 0.68, 0.18, 0.85)
			p_size = Vector3(0.14, 0.04, 0.12)
		"fontaine":
			p_col = Color(0.80, 0.94, 1.0, 0.65)
			emit_energy = 0.8
			p_size = Vector3(0.07, 0.07, 0.07)
			p_dir = Vector3(0.0, 0.3, 0.0)
			p_grav = Vector3(0.0, -0.2, 0.0)
			p_vel_min = 0.9
			p_vel_max = 1.8
		"inazuma":
			p_col = Color(0.98, 0.68, 0.84, 0.85)
		"sumeru_forest":
			p_col = Color(0.85, 0.96, 0.45, 0.85)
			emit_energy = 1.5
			p_size = Vector3(0.08, 0.08, 0.08)
		"sumeru_desert":
			p_col = Color(0.90, 0.72, 0.42, 0.48)
			p_dir = Vector3(1.0, -0.25, 0.4)
			p_grav = Vector3(0.8, -0.3, 0.0)
			p_vel_min = 4.5
			p_vel_max = 7.5
		"natlan":
			p_col = Color(0.99, 0.48, 0.14, 0.90)
			emit_energy = 2.0
			p_size = Vector3(0.07, 0.09, 0.07)
			p_dir = Vector3(0.0, 1.0, 0.0)
			p_grav = Vector3(0.0, 1.2, 0.0)
		"nodkrai", "snezhnaya":
			p_col = Color(0.94, 0.97, 1.0, 0.85)
			p_size = Vector3(0.09, 0.09, 0.09)
		_:
			return

	_biome_particles = CPUParticles3D.new()
	_biome_particles.name = "BiomeParticles"
	_biome_particles.amount = 70
	_biome_particles.lifetime = 2.2
	_biome_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_biome_particles.emission_box_extents = Vector3(16.0, 2.5, 22.0)
	_biome_particles.direction = p_dir
	_biome_particles.spread = 32.0
	_biome_particles.initial_velocity_min = p_vel_min
	_biome_particles.initial_velocity_max = p_vel_max
	_biome_particles.gravity = p_grav
	var bm := BoxMesh.new()
	bm.size = p_size
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = p_col
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emit_energy > 0.0:
		bmat.emission_enabled = true
		bmat.emission = p_col
		bmat.emission_energy_multiplier = emit_energy
	bm.material = bmat
	_biome_particles.mesh = bm
	_biome_particles.position = Vector3(0.0, 5.5, -10.0)
	_car.add_child(_biome_particles)


func _spawn_ai_grid() -> void:
	if _config.session_type != "race":
		return
	var all_teams := GameState.get_all_teams()
	var entrants: Array[Dictionary] = []

	# Напарник игрока — пилот #1 команды (Юрио занимает кресло второго пилота, см. GDD §3)
	entrants.append({
		"driver_id": "%s_teammate" % _config.player_team_id,
		"name": str(_team.get("lead_driver", "Напарник")),
		"code": _make_code(str(_team.get("lead_driver", "TEA"))),
		"team": _team,
		"teammate": true,
	})

	# Лидеры остальных 8 команд
	for t: Variant in all_teams:
		if not (t is Dictionary):
			continue
		var td: Dictionary = t
		var tid := str(td.get("id", ""))
		if tid == _config.player_team_id:
			continue
		var lead := str(td.get("lead_driver", "Пилот"))
		entrants.append({
			"driver_id": "%s_lead" % tid,
			"name": lead,
			"code": _make_code(lead),
			"team": td,
			"teammate": false,
		})

	if GameState.in_career_mode and _config.starting_grid.size() >= 6:
		var grid_ref: Array = _config.starting_grid
		entrants.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ia := grid_ref.find(str(a["driver_id"]))
			if ia < 0:
				ia = grid_ref.find(str((a["team"] as Dictionary).get("id", "")))
			var ib := grid_ref.find(str(b["driver_id"]))
			if ib < 0:
				ib = grid_ref.find(str((b["team"] as Dictionary).get("id", "")))
			if ia >= 0 and ib >= 0 and ia != ib:
				return ia < ib
			if ia >= 0 and ib < 0:
				return true
			if ib >= 0 and ia < 0:
				return false
			var sa: Dictionary = (a["team"] as Dictionary).get("stats", {})
			var sb: Dictionary = (b["team"] as Dictionary).get("stats", {})
			var pa := int(sa.get("speed", 7)) + int(sa.get("downforce", 7))
			var pb := int(sb.get("speed", 7)) + int(sb.get("downforce", 7))
			return pa > pb
		)
	else:
		# Сортируем соперников по скорости, чтобы лидеры (Red Boar, Liyue, Fontaine) были впереди
		entrants.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var sa: Dictionary = (a["team"] as Dictionary).get("stats", {})
			var sb: Dictionary = (b["team"] as Dictionary).get("stats", {})
			var pa := int(sa.get("speed", 7)) + int(sa.get("downforce", 7))
			var pb := int(sb.get("speed", 7)) + int(sb.get("downforce", 7))
			return pa > pb
		)

	var compounds: Array[String] = ["soft", "medium", "hard"]
	var slot_idx := 0
	for entry: Dictionary in entrants:
		if slot_idx == _player_grid_slot:
			slot_idx += 1 # Слот занят игроком
		var bot := AIDriver.new()
		bot.name = "AI_%s" % str(entry["code"])
		bot.track_builder = _track
		add_child(bot)
		var comp := compounds[slot_idx % compounds.size()]
		bot.configure(
			str(entry["driver_id"]),
			str(entry["name"]),
			str(entry["code"]),
			entry["team"] as Dictionary,
			bool(entry["teammate"]),
			_config.difficulty,
			comp,
			_config.laps
		)
		bot.place_on_grid(slot_idx)
		bot.set_controls_locked(true)
		bot.lap_completed.connect(_on_ai_lap_completed)
		_ai_drivers.append(bot)
		slot_idx += 1


func _make_code(driver_name: String) -> String:
	var clean := driver_name.strip_edges().to_upper()
	if clean.length() >= 3:
		return clean.substr(0, 3)
	return clean


func _build_hud() -> void:
	var hud_layer := CanvasLayer.new()
	hud_layer.name = "RaceHUD"
	add_child(hud_layer)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(root)

	# Верх-лево: информация о заезде, кругах и погоде
	var top_left := _make_panel(Vector2(370, 174))
	top_left.position = Vector2(28, 24)
	root.add_child(top_left)

	var tl_box := VBoxContainer.new()
	tl_box.add_theme_constant_override("separation", 5)
	top_left.add_child(tl_box)

	var team_lbl := Label.new()
	team_lbl.text = "%s • %s" % [str(_team.get("name", "")), str(_track.track_config.get("nation", "Тейват"))]
	team_lbl.add_theme_font_size_override("font_size", 14)
	team_lbl.add_theme_color_override("font_color", GenshinTheme.ACCENT_HYDRO)
	GenshinTheme.apply_font(team_lbl, GenshinTheme.font_ui_bold())
	tl_box.add_child(team_lbl)

	_lap_label = Label.new()
	_lap_label.text = "СТАРТ • 1 / %d" % _config.laps
	_lap_label.add_theme_font_size_override("font_size", 26)
	_lap_label.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	GenshinTheme.apply_font(_lap_label, GenshinTheme.font_display())
	tl_box.add_child(_lap_label)

	_time_label = Label.new()
	_time_label.text = "ВРЕМЯ: 0:00.000"
	_time_label.add_theme_font_size_override("font_size", 17)
	_time_label.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	GenshinTheme.apply_font(_time_label, GenshinTheme.font_mono_bold())
	tl_box.add_child(_time_label)

	_best_label = Label.new()
	_best_label.text = "ЛУЧШИЙ: --:--.---"
	_best_label.add_theme_font_size_override("font_size", 14)
	_best_label.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	GenshinTheme.apply_font(_best_label, GenshinTheme.font_mono())
	tl_box.add_child(_best_label)

	_weather_label = Label.new()
	_weather_label.add_theme_font_size_override("font_size", 13)
	_weather_label.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
	tl_box.add_child(_weather_label)

	_practice_hint_label = Label.new()
	_practice_hint_label.visible = false
	_practice_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_practice_hint_label.add_theme_font_size_override("font_size", 13)
	_practice_hint_label.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	tl_box.add_child(_practice_hint_label)

	# F1 Timing Tower (P1..P10) слева под блоком круга
	_timing_tower = F1TimingTower.new()
	_timing_tower.position = Vector2(28, 210)
	_timing_tower.size = Vector2(340, 442)
	root.add_child(_timing_tower)

	# Верх-центр: стеклянная пилюля DRS + Слипстрим + 5 круглых LED-огней старта
	_drs_panel = PanelContainer.new()
	_drs_panel.custom_minimum_size = Vector2(276, 44)
	_drs_panel.position = Vector2(822, 24)
	var drs_sb := GenshinTheme.make_hud_panel(999, GenshinTheme.BORDER_GLASS_BRIGHT)
	drs_sb.content_margin_left = 18
	drs_sb.content_margin_right = 18
	drs_sb.content_margin_top = 6
	drs_sb.content_margin_bottom = 6
	_drs_panel.add_theme_stylebox_override("panel", drs_sb)
	root.add_child(_drs_panel)
	_drs_label = Label.new()
	_drs_label.text = "DRS ОЖИДАНИЕ"
	_drs_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drs_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_drs_label.add_theme_font_size_override("font_size", 16)
	GenshinTheme.apply_font(_drs_label, GenshinTheme.font_display())
	_drs_panel.add_child(_drs_label)

	_slipstream_label = Label.new()
	_slipstream_label.text = "SLIPSTREAM +SPEED"
	_slipstream_label.position = Vector2(855, 74)
	_slipstream_label.add_theme_font_size_override("font_size", 14)
	_slipstream_label.add_theme_color_override("font_color", GenshinTheme.ACCENT_HYDRO)
	GenshinTheme.apply_font(_slipstream_label, GenshinTheme.font_mono_bold())
	_slipstream_label.visible = false
	root.add_child(_slipstream_label)

	_lights_panel = _make_panel(Vector2(320, 74))
	_lights_panel.position = Vector2(800, 108)
	root.add_child(_lights_panel)
	var lights_row := HBoxContainer.new()
	lights_row.alignment = BoxContainer.ALIGNMENT_CENTER
	lights_row.add_theme_constant_override("separation", 18)
	_lights_panel.add_child(lights_row)
	for i: int in range(5):
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(36, 36)
		var dot_sb := StyleBoxFlat.new()
		dot_sb.bg_color = Color("#1E293B")
		dot_sb.border_color = GenshinTheme.BORDER_GLASS
		dot_sb.set_border_width_all(1)
		dot_sb.set_corner_radius_all(999)
		dot.add_theme_stylebox_override("panel", dot_sb)
		dot.set_meta("sb", dot_sb)
		lights_row.add_child(dot)
		_light_dots.append(dot)

	_mp_status_label = Label.new()
	_mp_status_label.position = Vector2(660, 194)
	_mp_status_label.custom_minimum_size = Vector2(600, 32)
	_mp_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mp_status_label.add_theme_font_size_override("font_size", 18)
	_mp_status_label.add_theme_color_override("font_color", Color("#FACC15"))
	_mp_status_label.visible = false
	root.add_child(_mp_status_label)

	# Верх-право (левее миникарты): Тим-радио
	_radio_panel = _make_panel(Vector2(470, 118))
	_radio_panel.position = Vector2(1180, 24)
	_radio_panel.visible = false
	root.add_child(_radio_panel)

	var r_box := VBoxContainer.new()
	r_box.add_theme_constant_override("separation", 6)
	_radio_panel.add_child(r_box)

	_radio_sender_lbl = Label.new()
	_radio_sender_lbl.add_theme_font_size_override("font_size", 15)
	_radio_sender_lbl.add_theme_color_override("font_color", Color("#38BDF8"))
	r_box.add_child(_radio_sender_lbl)

	_radio_text_lbl = Label.new()
	_radio_text_lbl.add_theme_font_size_override("font_size", 17)
	_radio_text_lbl.add_theme_color_override("font_color", Color("#F8FAFC"))
	_radio_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r_box.add_child(_radio_text_lbl)

	# Панель запроса пит-стопа (справа под миникартой)
	_pit_panel = _make_panel(Vector2(340, 190))
	_pit_panel.position = Vector2(1556, 256)
	_pit_panel.visible = false
	root.add_child(_pit_panel)

	var pit_box := VBoxContainer.new()
	pit_box.add_theme_constant_override("separation", 5)
	_pit_panel.add_child(pit_box)

	_pit_status_lbl = Label.new()
	_pit_status_lbl.add_theme_font_size_override("font_size", 16)
	_pit_status_lbl.add_theme_color_override("font_color", Color("#FACC15"))
	pit_box.add_child(_pit_status_lbl)

	var pit_hint := Label.new()
	pit_hint.text = "[1] Soft  [2] Medium  [3] Hard\n[4] Inter (Дождь)\n[5] Полный ремонт (+3с)\nСверни под арку PIT IN в свой бокс!"
	pit_hint.add_theme_font_size_override("font_size", 14)
	pit_hint.add_theme_color_override("font_color", Color("#E2E8F0"))
	pit_box.add_child(pit_hint)

	# Прогресс-бар пит-стопа по центру экрана
	_pit_progress_panel = _make_panel(Vector2(420, 92))
	_pit_progress_panel.position = Vector2(750, 480)
	_pit_progress_panel.visible = false
	root.add_child(_pit_progress_panel)
	var pp_box := VBoxContainer.new()
	pp_box.add_theme_constant_override("separation", 8)
	_pit_progress_panel.add_child(pp_box)
	var pp_lbl := Label.new()
	pp_lbl.text = "ПИТ-СТОП: СМЕНА ШИН И ОБСЛУЖИВАНИЕ..."
	pp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pp_lbl.add_theme_font_size_override("font_size", 16)
	pp_lbl.add_theme_color_override("font_color", Color("#FACC15"))
	pp_box.add_child(pp_lbl)
	_pit_progress_bar = ProgressBar.new()
	_pit_progress_bar.max_value = 100.0
	_pit_progress_bar.custom_minimum_size = Vector2(0, 24)
	pp_box.add_child(_pit_progress_bar)

	# Верх-право: Миникарта трассы и позиций 10 пилотов
	_minimap_widget = MinimapWidget.new()
	_minimap_widget.position = Vector2(1666, 24)
	_minimap_widget.size = Vector2(230, 220)
	root.add_child(_minimap_widget)
	_minimap_widget.setup_from_track(_track)

	# Низ-право: Полупрозрачная векторная инфографика повреждений болида и 4 колёс
	_telemetry_widget = CarTelemetryWidget.new()
	_telemetry_widget.position = Vector2(1646, 796)
	_telemetry_widget.size = Vector2(250, 260)
	root.add_child(_telemetry_widget)
	_telemetry_widget.bind_damage_system(_car.damage_system)

	# Низ-центр: Стеклянный телеметрический док у нижнего края
	var dash := PanelContainer.new()
	dash.custom_minimum_size = Vector2(820, 66)
	dash.position = Vector2(550, 1002)
	var dash_sb := GenshinTheme.make_hud_panel(16, GenshinTheme.BORDER_GLASS_BRIGHT)
	dash_sb.content_margin_left = 18
	dash_sb.content_margin_right = 18
	dash_sb.content_margin_top = 6
	dash_sb.content_margin_bottom = 6
	dash.add_theme_stylebox_override("panel", dash_sb)
	root.add_child(dash)

	var d_box := VBoxContainer.new()
	d_box.add_theme_constant_override("separation", 5)
	dash.add_child(d_box)

	var rpm_row := HBoxContainer.new()
	rpm_row.add_theme_constant_override("separation", 5)
	d_box.add_child(rpm_row)
	for i: int in range(12):
		var led := ColorRect.new()
		led.custom_minimum_size = Vector2(0, 5)
		led.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		led.color = Color("#1E293B")
		rpm_row.add_child(led)
		_rpm_leds.append(led)

	var line_row := HBoxContainer.new()
	line_row.add_theme_constant_override("separation", 12)
	line_row.alignment = BoxContainer.ALIGNMENT_CENTER
	d_box.add_child(line_row)

	var brk_lbl := Label.new()
	brk_lbl.text = "BRK"
	brk_lbl.add_theme_font_size_override("font_size", 11)
	brk_lbl.add_theme_color_override("font_color", GenshinTheme.ACCENT_PYRO)
	GenshinTheme.apply_font(brk_lbl, GenshinTheme.font_mono_bold())
	line_row.add_child(brk_lbl)

	_brake_bar = ProgressBar.new()
	_brake_bar.max_value = 1.0
	_brake_bar.show_percentage = false
	_brake_bar.custom_minimum_size = Vector2(92, 10)
	_brake_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	GenshinTheme.style_progress_bar(_brake_bar, GenshinTheme.ACCENT_PYRO)
	line_row.add_child(_brake_bar)

	_gear_label = Label.new()
	_gear_label.text = "N"
	_gear_label.custom_minimum_size = Vector2(34, 0)
	_gear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gear_label.add_theme_font_size_override("font_size", 32)
	_gear_label.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	GenshinTheme.apply_font(_gear_label, GenshinTheme.font_display())
	line_row.add_child(_gear_label)

	_speed_label = Label.new()
	_speed_label.text = "000"
	_speed_label.custom_minimum_size = Vector2(78, 0)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_label.add_theme_font_size_override("font_size", 34)
	_speed_label.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	GenshinTheme.apply_font(_speed_label, GenshinTheme.font_mono_bold())
	line_row.add_child(_speed_label)

	var kmh_lbl := Label.new()
	kmh_lbl.text = "КМ/Ч"
	kmh_lbl.add_theme_font_size_override("font_size", 11)
	kmh_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
	GenshinTheme.apply_font(kmh_lbl, GenshinTheme.font_ui_bold())
	line_row.add_child(kmh_lbl)

	var thr_lbl := Label.new()
	thr_lbl.text = "THR"
	thr_lbl.add_theme_font_size_override("font_size", 11)
	thr_lbl.add_theme_color_override("font_color", GenshinTheme.ACCENT_DENDRO)
	GenshinTheme.apply_font(thr_lbl, GenshinTheme.font_mono_bold())
	line_row.add_child(thr_lbl)

	_throttle_bar = ProgressBar.new()
	_throttle_bar.max_value = 1.0
	_throttle_bar.show_percentage = false
	_throttle_bar.custom_minimum_size = Vector2(92, 10)
	_throttle_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	GenshinTheme.style_progress_bar(_throttle_bar, GenshinTheme.ACCENT_DENDRO)
	line_row.add_child(_throttle_bar)

	_ers_mode_lbl = Label.new()
	_ers_mode_lbl.text = "ERS AUTO" if _car.assist_casual_mode else "ERS"
	_ers_mode_lbl.add_theme_font_size_override("font_size", 11)
	_ers_mode_lbl.add_theme_color_override("font_color", GenshinTheme.ACCENT_HYDRO)
	GenshinTheme.apply_font(_ers_mode_lbl, GenshinTheme.font_mono_bold())
	line_row.add_child(_ers_mode_lbl)

	_ers_bar = ProgressBar.new()
	_ers_bar.max_value = 100.0
	_ers_bar.show_percentage = false
	_ers_bar.custom_minimum_size = Vector2(106, 10)
	_ers_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	GenshinTheme.style_progress_bar(_ers_bar, GenshinTheme.ACCENT_HYDRO)
	line_row.add_child(_ers_bar)

	_cam_label = Label.new()
	_cam_label.text = "Chase [C]"
	_cam_label.add_theme_font_size_override("font_size", 12)
	_cam_label.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
	GenshinTheme.apply_font(_cam_label, GenshinTheme.font_mono())
	line_row.add_child(_cam_label)


func _build_pause_menu() -> void:
	var pause_layer := CanvasLayer.new()
	pause_layer.name = "PauseLayer"
	pause_layer.layer = 50
	pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(pause_layer)

	_pause_overlay = Control.new()
	_pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.visible = false
	_pause_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	pause_layer.add_child(_pause_overlay)

	GenshinTheme.create_modal_backdrop(_pause_overlay, 0.62)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(center)

	var is_practice := (not _is_mp) and (_config.session_type == "practice")
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 0)
	panel.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 20))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 11)
	panel.add_child(box)

	var title := Label.new()
	title.text = "ОНЛАЙН ПАУЗА" if _is_mp else ("ПАУЗА ПРАКТИКИ" if is_practice else "ПАУЗА ЗАЕЗДА")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	GenshinTheme.apply_font(title, GenshinTheme.font_display())
	box.add_child(title)
	box.add_child(GenshinTheme.make_divider())

	var resume_btn := _make_pause_btn("Продолжить практику" if is_practice else "Продолжить гонку", true, "play")
	resume_btn.pressed.connect(_toggle_pause)
	box.add_child(resume_btn)

	if is_practice:
		_practice_finish_btn = _make_pause_btn("Завершить практику", true, "flag")
		_practice_finish_btn.pressed.connect(_on_finish_practice_from_pause)
		box.add_child(_practice_finish_btn)

	if not _is_mp:
		var save_btn := _make_pause_btn("Сохранить / Загрузить", false, "save")
		save_btn.pressed.connect(func() -> void:
			pause_layer.add_child(SaveLoadModal.new("save"))
		)
		box.add_child(save_btn)

	var settings_btn := _make_pause_btn("Настройки (Звук / Казуал-режим)", false, "settings")
	settings_btn.pressed.connect(func() -> void:
		var smodal := SettingsModal.new()
		smodal.closed.connect(func() -> void:
			if _car != null:
				_car.apply_assists_dict(GameState.assists)
			if is_instance_valid(_tc_check):
				_tc_check.button_pressed = bool(GameState.assists.get("tc", true))
			if is_instance_valid(_abs_check):
				_abs_check.button_pressed = bool(GameState.assists.get("abs", true))
			if is_instance_valid(_casual_check):
				_casual_check.button_pressed = bool(GameState.assists.get("casual_mode", false))
		)
		pause_layer.add_child(smodal)
	)
	box.add_child(settings_btn)

	var tut_btn := _make_pause_btn("Памятка пилота (Карточки)", false, "book-open")
	tut_btn.pressed.connect(func() -> void:
		pause_layer.add_child(TutorialModal.new())
	)
	box.add_child(tut_btn)

	if not _is_mp:
		_rain_test_btn = _make_pause_btn("Тест: Вызвать дождь шамачурлов", false, "cloud-rain")
		_rain_test_btn.pressed.connect(func() -> void:
			_weather.force_rain(not _weather.is_raining)
			_rain_test_btn.text = "Тест: Остановить дождь" if _weather.is_raining else "Тест: Вызвать дождь шамачурлов"
		)
		box.add_child(_rain_test_btn)

	_casual_check = CheckButton.new()
	_casual_check.text = "Казуал-режим (Авто DRS + Авто ERS)"
	GenshinTheme.style_check_button(_casual_check, 15)
	_casual_check.button_pressed = _car.assist_casual_mode
	_casual_check.toggled.connect(func(on: bool) -> void:
		GameState.assists["casual_mode"] = on
		_car.apply_assists_dict(GameState.assists)
		SaveManager.save_settings()
	)
	box.add_child(_casual_check)

	_tc_check = CheckButton.new()
	_tc_check.text = "Трекшн-контроль (TC)"
	GenshinTheme.style_check_button(_tc_check, 15)
	_tc_check.button_pressed = _car.assist_tc
	_tc_check.toggled.connect(func(on: bool) -> void:
		_car.assist_tc = on
		GameState.assists["tc"] = on
		SaveManager.save_settings()
	)
	box.add_child(_tc_check)

	_abs_check = CheckButton.new()
	_abs_check.text = "Антиблокировка тормозов (ABS)"
	GenshinTheme.style_check_button(_abs_check, 15)
	_abs_check.button_pressed = _car.assist_abs
	_abs_check.toggled.connect(func(on: bool) -> void:
		_car.assist_abs = on
		GameState.assists["abs"] = on
		SaveManager.save_settings()
	)
	box.add_child(_abs_check)

	if is_practice:
		var free_restart_btn := _make_pause_btn("Перезапустить практику (бесплатно)", false, "refresh-cw")
		free_restart_btn.pressed.connect(_on_free_restart_practice)
		box.add_child(free_restart_btn)
	elif not _is_mp:
		var choc_btn := _make_pause_btn("Переиграть за шоколадку", false, "sparkles")
		choc_btn.pressed.connect(_on_replay_for_chocolate)
		box.add_child(choc_btn)

	_chocolate_toast = Label.new()
	_chocolate_toast.text = ""
	_chocolate_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chocolate_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chocolate_toast.add_theme_font_size_override("font_size", 14)
	_chocolate_toast.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	box.add_child(_chocolate_toast)

	if _is_mp:
		var lobby_btn := _make_pause_btn("Вернуться в лобби", true, "users")
		lobby_btn.pressed.connect(_on_mp_return_to_lobby)
		box.add_child(lobby_btn)
	else:
		var team_btn := _make_pause_btn("Выбрать другую команду", false, "wrench")
		team_btn.pressed.connect(func() -> void:
			SaveManager.save_profile()
			get_tree().paused = false
			SceneRouter.go_to_team_select()
		)
		box.add_child(team_btn)

	var menu_btn := _make_pause_btn("В главное меню", false, "log-out")
	menu_btn.pressed.connect(func() -> void:
		if _is_mp:
			NetworkManager.disconnect_from_server(true)
		else:
			SaveManager.save_profile()
		get_tree().paused = false
		SceneRouter.go_to_main_menu()
	)
	box.add_child(menu_btn)


func _make_pause_btn(text: String, highlight: bool, icon_name: String = "") -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(0, 44)
	GenshinTheme.style_button(btn, highlight, 16, icon_name, highlight)
	return btn


func _make_panel(min_sz: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = min_sz
	panel.add_theme_stylebox_override("panel", GenshinTheme.make_hud_panel(14, GenshinTheme.BORDER_GLASS_BRIGHT))
	return panel


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("pause_toggle") and not _chocolate_restarting and not _race_finished:
		_toggle_pause()

	if get_tree().paused:
		return

	if _is_mp:
		_step_multiplayer_proxies(delta)
		if _race_finished:
			_mp_state_send_timer -= delta
			if _mp_state_send_timer <= 0.0:
				_mp_state_send_timer = 0.25
				_send_local_mp_state()
			return
	elif _race_finished:
		return

	_red_boar_radio_cooldown = maxf(0.0, _red_boar_radio_cooldown - delta)
	_tamam_radio_cooldown = maxf(0.0, _tamam_radio_cooldown - delta)
	_overtake_whoosh_cooldown = maxf(0.0, _overtake_whoosh_cooldown - delta)

	if not _race_started:
		if _in_start_cutscene:
			_update_hud_values(delta)
			return
		if _is_mp:
			_process_mp_countdown(delta)
		else:
			_process_start_lights(delta)
		_update_hud_values(delta)
		return

	if Input.is_action_just_pressed("reset_car"):
		_reset_car_on_track()

	_handle_pit_input()

	_total_race_time += delta
	_lap_time += delta

	# Погода и визуальный дождь
	_weather.update_weather(delta)
	_car.track_wetness = _weather.track_wetness
	_track.set_wetness_visual(_weather.track_wetness)
	if _sun != null:
		_sun.light_energy = lerpf(_base_sun_energy, _base_sun_energy * 0.52, _weather.track_wetness)
	AudioManager.update_loop_sfx("rain", "res://assets/audio/sfx/rain_loop.wav", _weather.track_wetness * 0.65)

	_update_player_pit_stop(delta)
	_update_lap_tracking()
	_update_slipstream_and_drs()
	_check_overtake_whoosh()
	_update_hud_values(delta)

	if _is_mp:
		_mp_state_send_timer -= delta
		if _mp_state_send_timer <= 0.0:
			_mp_state_send_timer = 0.05 # 20 Hz
			_send_local_mp_state()
		if NetworkManager.is_host or not NetworkManager.is_online:
			_mp_bots_send_timer -= delta
			if _mp_bots_send_timer <= 0.0:
				_mp_bots_send_timer = 0.066 # 15 Hz
				NetworkManager.send_bots_snapshot(_ai_drivers)

	_tower_refresh_timer -= delta
	if _tower_refresh_timer <= 0.0:
		_tower_refresh_timer = 0.2
		_refresh_timing_tower()


func _physics_process(delta: float) -> void:
	if get_tree().paused or _race_finished or not _race_started or _car == null or _track == null:
		return

	# ИИ-соперники шагают в одном физическом тике с болидом игрока (60 Hz + physics interpolation)
	var player_state := {
		"vel": _car.velocity,
		"speed": _car.velocity.length(),
		"team_id": _config.player_team_id,
		"in_pit_stop": _car.in_pit_stop,
		"on_pit_lane": _track.is_on_pit_lane(_car.global_position),
		"progress": _track.get_progress_at(_car.global_position),
		"lane_offset": _track.get_lateral_offset_at(_car.global_position),
	}
	if not _is_mp or NetworkManager.is_host or not NetworkManager.is_online:
		for bot: AIDriver in _ai_drivers:
			bot.step_ai(delta, _weather.track_wetness, _weather.is_raining, _car.global_position, _ai_drivers, player_state)
		var bot_incidents := AIDriver.resolve_bot_overlaps(_ai_drivers, _track)
		for inc: Dictionary in bot_incidents:
			var pen_add := int(inc.get("penalty_added", 0))
			if pen_add > 0:
				var c_bot := inc.get("culprit") as AIDriver
				if c_bot != null:
					AudioManager.play_sfx("res://assets/audio/sfx/penalty_gavel.wav", -3.0)
					_show_radio("СТЮАРД НЁВИЛЛЕТ", "Штраф +%dс для %s (%s): %s." % [pen_add, c_bot.display_name, c_bot.short_code, str(inc.get("reason", ""))], 4.2)
					break
		_check_bot_contact_with_player(player_state)

	if _is_mp:
		_check_remote_player_contacts()


func _process_start_lights(delta: float) -> void:
	_countdown_timer -= delta
	if _countdown_timer > 0.0:
		return

	if _countdown_stage < 5:
		_countdown_stage += 1
		_set_start_lights_count(_countdown_stage)
		_countdown_timer = 0.62 if _countdown_stage < 5 else randf_range(0.55, 1.05)
		if _is_mp:
			NetworkManager.send_race_event("start_lights", {"stage": _countdown_stage})
	elif _countdown_stage == 5:
		_trigger_race_go()
		if _is_mp:
			NetworkManager.send_race_event("start_go", {})


func _set_start_lights_count(lit_count: int) -> void:
	var clamped := clampi(lit_count, 0, 5)
	_countdown_stage = clamped
	for i: int in range(_light_dots.size()):
		var sb := _light_dots[i].get_meta("sb") as StyleBoxFlat
		if sb != null:
			sb.bg_color = GenshinTheme.ACCENT_PYRO if i < clamped else Color("#1E293B")
			sb.border_color = Color("#FCA5A5") if i < clamped else GenshinTheme.BORDER_GLASS
	_track.set_start_lights(clamped, false)
	if clamped > 0:
		AudioManager.play_sfx("res://assets/audio/sfx/start_beep.wav")


func _trigger_race_go() -> void:
	if _race_started:
		return
	_countdown_stage = 6
	_mp_waiting_sync = false
	_race_started = true
	if _mp_status_label != null:
		_mp_status_label.visible = false
	_track.set_start_lights(0, true)
	for dot: Panel in _light_dots:
		var sb := dot.get_meta("sb") as StyleBoxFlat
		if sb != null:
			sb.bg_color = GenshinTheme.ACCENT_DENDRO
			sb.border_color = Color("#86EFAC")
	AudioManager.play_sfx("res://assets/audio/sfx/start_go.wav")
	AudioManager.play_music(_get_race_music_path())
	if not _mp_paused:
		_car.set_controls_locked(false)
	for bot: AIDriver in _ai_drivers:
		bot.set_controls_locked(false)
	_lap_label.text = "КРУГ 1 / %d" % _config.laps
	var tw := create_tween()
	tw.tween_interval(1.1)
	tw.tween_callback(func() -> void:
		if is_instance_valid(_lights_panel):
			_lights_panel.visible = false
	)


func _handle_pit_input() -> void:
	if Input.is_action_just_pressed("pit_request") and not _car.in_pit_stop:
		_pit_requested = not _pit_requested
		_pit_panel.visible = _pit_requested
		_track.highlight_player_pit_box(_config.player_team_id, _pit_requested)
		if _pit_requested:
			if _car.damage_system.has_any_damage():
				_pit_repair_all = true
			_update_pit_panel_text()
			_show_radio("ПИТ-УОЛЛ", "Боксы готовы! Выбери шины [1..4] и сверни направо под арку PIT IN.", 3.8)

	if _pit_requested and not _car.in_pit_stop:
		if Input.is_key_pressed(KEY_1):
			_pit_target_compound = "soft"
			_update_pit_panel_text()
		elif Input.is_key_pressed(KEY_2):
			_pit_target_compound = "medium"
			_update_pit_panel_text()
		elif Input.is_key_pressed(KEY_3):
			_pit_target_compound = "hard"
			_update_pit_panel_text()
		elif Input.is_key_pressed(KEY_4):
			_pit_target_compound = "inter"
			_update_pit_panel_text()
		var key5_down := Input.is_key_pressed(KEY_5)
		if key5_down and not _pit_key5_was_down:
			_pit_repair_all = not _pit_repair_all
			_update_pit_panel_text()
		_pit_key5_was_down = key5_down
	else:
		_pit_key5_was_down = false


func _update_pit_panel_text() -> void:
	var repair_txt := "ДА (+3с)" if _pit_repair_all else "Нет"
	_pit_status_lbl.text = "ПИТ ЗАПРОШЕН • Шины: %s\nПолный ремонт болида: %s" % [_pit_target_compound.to_upper(), repair_txt]


func _update_player_pit_stop(delta: float) -> void:
	if _pit_exit_cooldown > 0.0:
		_pit_exit_cooldown -= delta

	if _car.in_pit_stop:
		_pit_stop_timer -= delta
		_pit_progress_bar.value = clampf((1.0 - _pit_stop_timer / _pit_stop_total) * 100.0, 0.0, 100.0)
		if _pit_stop_timer <= 0.0:
			_car.in_pit_stop = false
			_pit_requested = false
			_pit_exit_cooldown = 8.0
			_pit_panel.visible = false
			_pit_progress_panel.visible = false
			_track.highlight_player_pit_box(_config.player_team_id, false)
			_car.tire_system.change_compound(_pit_target_compound)
			if _car.car_visual != null:
				_car.car_visual.set_tire_compound(_pit_target_compound)
			var did_repair := _pit_repair_all
			if _pit_repair_all:
				_car.damage_system.repair_all()
				_pit_repair_all = false
			_pit_stops_count += 1
			AudioManager.play_sfx("res://assets/audio/sfx/pit_jack_release.wav", -2.0)
			if _cutscene != null:
				_cutscene.stop_cutscene(false)
			if did_repair:
				_show_radio("ПИТ-УОЛЛ", "Полный ремонт болида завершён! Новые %s на трассе." % _pit_target_compound.to_upper(), 3.4)
			else:
				_show_radio("ПИТ-УОЛЛ", "Готово, выезжай через PIT EXIT! Новые %s на трассе." % _pit_target_compound.to_upper(), 3.4)
		return

	var on_pit := _track.is_on_pit_lane(_car.global_position)
	_car.pit_limiter_active = on_pit
	if _pit_exit_cooldown <= 0.0 and on_pit and (_pit_requested or _car.speed_kmh < 105.0):
		if _track.is_in_team_pit_box(_car.global_position, _config.player_team_id):
			var teammate_in_box := false
			for bot: AIDriver in _ai_drivers:
				if bot.team_id == _config.player_team_id and bot.in_pit_stop:
					teammate_in_box = true
					break
			if teammate_in_box:
				_pit_panel.visible = true
				_pit_status_lbl.text = "БОКС ЗАНЯТ НАПАРНИКОМ — ОЖИДАНИЕ"
				_car.velocity = _car.velocity.move_toward(Vector3.ZERO, 45.0 * delta)
				return
			if _car.damage_system.has_significant_damage():
				_pit_repair_all = true
			_car.in_pit_stop = true
			_pit_stop_total = 2.8 + (3.0 if _pit_repair_all else 0.0)
			_pit_stop_timer = _pit_stop_total
			_pit_progress_panel.visible = true
			AudioManager.play_sfx("res://assets/audio/sfx/pit_wheelgun.wav")
			if _cutscene != null:
				_cutscene.play_pit_stop(_car, _pit_stop_total, _car.camera)


func _update_lap_tracking() -> void:
	var prog := _track.get_progress_at(_car.global_position)
	var s1 := float(_track.sector_splits[0]) if _track.sector_splits.size() > 0 else 0.33
	var s2 := float(_track.sector_splits[1]) if _track.sector_splits.size() > 1 else 0.66

	if prog >= s1 and prog < s2:
		_passed_s1 = true
	elif prog >= s2:
		_passed_s2 = true

	if _prev_progress > 0.82 and prog < 0.18:
		if _player_lap == 0:
			_player_lap = 1
			_lap_time = 0.0
			_passed_s1 = false
			_passed_s2 = false
			_lap_label.text = "ПРАКТИКА • КРУГ 1 (∞)" if _config.session_type == "practice" else ("КРУГ 1 / %d" % _config.laps)
		elif _passed_s1 and _passed_s2:
			var is_new_best := _best_lap <= 0.0 or _lap_time < _best_lap
			if is_new_best:
				_best_lap = _lap_time
				_best_label.text = "ЛУЧШИЙ: %s" % _format_time(_best_lap)
			var set_session_fl := _fastest_lap_time <= 0.0 or _lap_time < _fastest_lap_time
			if set_session_fl:
				_fastest_lap_time = _lap_time
				_fastest_lap_driver_id = "mp_peer_%d" % NetworkManager.my_peer_id if _is_mp else ("%s_player" % _config.player_team_id)
				_fastest_lap_code = _mp_local_code if _is_mp else "YUR"
			if _player_lap < _config.laps or _config.session_type != "race":
				if set_session_fl and _player_lap >= 2:
					AudioManager.play_sfx("res://assets/audio/sfx/fastest_lap.wav", -2.0)
				else:
					AudioManager.play_sfx("res://assets/audio/sfx/lap_complete.wav", -3.0)
			_player_lap += 1
			_lap_time = 0.0
			_passed_s1 = false
			_passed_s2 = false
			if _config.session_type == "practice":
				_lap_label.text = "ПРАКТИКА • КРУГ %d (∞)" % _player_lap
				if is_new_best:
					var targets := SeasonManager.get_practice_targets()
					var medal_hint := "Золото!" if _best_lap <= float(targets["gold"]) else ("Серебро!" if _best_lap <= float(targets["silver"]) else "Бронза (гони быстрее!)")
					_show_radio("ИНЖЕНЕР %s" % str(_team.get("engineer", "Команды")).to_upper(), "Новый лучший круг: %s (%s) — катай ещё или жми [ESC] для зачёта!" % [_format_time(_best_lap), medal_hint], 4.2)
				_player_total_progress = float(_player_lap - 1) + prog
				_prev_progress = prog
				return
			if _player_lap > _config.laps:
				if _config.session_type != "race":
					_finish_solo_session(_best_lap)
				else:
					_finish_race()
				return
			_lap_label.text = "КРУГ %d / %d" % [_player_lap, _config.laps]
			if not _is_mp:
				_weather.on_lap_changed(_player_lap)
			elif NetworkManager.is_host or not NetworkManager.is_online:
				if _player_lap > _mp_max_leader_lap:
					_mp_max_leader_lap = _player_lap
					_weather.on_lap_changed(_mp_max_leader_lap)
			if _player_lap == 2:
				_show_radio("ПИТ-УОЛЛ", "DRS активирован! Используй [E] в зелёных зонах в пределах 1.5с за соперником.", 4.0)

	_player_total_progress = (prog - 1.0) if _player_lap == 0 else (float(_player_lap - 1) + prog)
	_prev_progress = prog


func _update_slipstream_and_drs() -> void:
	var has_rivals := not _ai_drivers.is_empty() or not _remote_players.is_empty() or not _remote_bots.is_empty()
	if not has_rivals:
		_car.slipstream_active = false
		_slipstream_label.visible = false
		_car.drs_allowed_by_race = true
		return
	var min_ahead_dist := 9999.0
	for bot: AIDriver in _ai_drivers:
		if bot.total_progress > _player_total_progress:
			var d := _car.global_position.distance_to(bot.global_position)
			if d < min_ahead_dist:
				min_ahead_dist = d
	for p_var: Variant in _remote_players.values():
		var rp := p_var as RemoteCarProxy
		if rp != null and rp.total_progress > _player_total_progress:
			var d := _car.global_position.distance_to(rp.global_position)
			if d < min_ahead_dist:
				min_ahead_dist = d
	for b_var: Variant in _remote_bots.values():
		var rb := b_var as RemoteCarProxy
		if rb != null and rb.total_progress > _player_total_progress:
			var d := _car.global_position.distance_to(rb.global_position)
			if d < min_ahead_dist:
				min_ahead_dist = d
	_car.slipstream_active = min_ahead_dist < 26.0
	_slipstream_label.visible = _car.slipstream_active
	_car.drs_allowed_by_race = (_player_lap >= 2) and (min_ahead_dist < 52.0)


func _on_ai_lap_completed(bot: AIDriver, lap_num: int, lap_t: float) -> void:
	if _is_mp and (NetworkManager.is_host or not NetworkManager.is_online) and (lap_num + 1) > _mp_max_leader_lap:
		_mp_max_leader_lap = lap_num + 1
		_weather.on_lap_changed(_mp_max_leader_lap)
	if lap_t > 5.0 and (_fastest_lap_time <= 0.0 or lap_t < _fastest_lap_time):
		_fastest_lap_time = lap_t
		_fastest_lap_driver_id = bot.driver_id
		_fastest_lap_code = bot.short_code


func _refresh_timing_tower() -> void:
	var table := _collect_live_standings()
	var status := "FINISH" if _race_finished else ("PIT" if _car.pit_limiter_active else ("RAIN" if _weather.is_raining else "GREEN"))
	var fl_str := _format_time(_fastest_lap_time) if _fastest_lap_time > 0.0 else "--:--.---"
	_timing_tower.update_standings(table, _player_lap, _config.laps, status, _fastest_lap_driver_id, fl_str, _fastest_lap_code)

	var minimap_racers: Array[Dictionary] = []
	for i: int in range(table.size()):
		var entry: Dictionary = table[i]
		var did := str(entry.get("driver_id", ""))
		for p_var: Variant in _remote_players.values():
			var rp := p_var as RemoteCarProxy
			if rp != null and rp.driver_id == did:
				rp.update_hud_tag(i + 1)
				break
		if _remote_bots.has(did):
			var rb := _remote_bots[did] as RemoteCarProxy
			if rb != null:
				rb.update_hud_tag(i + 1)
		minimap_racers.append({
			"world_pos": entry.get("world_pos", Vector3.ZERO),
			"color": entry.get("color", Color.WHITE),
			"is_player": bool(entry["is_player"]),
			"is_leader": i == 0,
		})
		# Мем «ТУТУТУТУ», если лидер Red Boar Racing (Кинич) захватывает лидерство
		if did == "red_boar_lead" or did.begins_with("red_boar_mpbot_"):
			if (i + 1) < _last_red_boar_pos and _race_started:
				if i == 0 and _last_red_boar_pos > 1 and _red_boar_radio_cooldown <= 0.0:
					_red_boar_radio_cooldown = 15.0
					AudioManager.play_jingle("res://assets/audio/music/tutututu_meme.ogg")
					_show_radio("ПАДДОК", "ТУТУТУТУ! Кинич (Red Boar Racing) захватывает лидерство!", 3.8)
			_last_red_boar_pos = i + 1
		# Мем «ТАМАМ», если игрок сам вырывается на P1
		if bool(entry.get("is_player", false)):
			if (i + 1) < _last_player_pos and _race_started and _total_race_time > 4.0:
				if i == 0 and _last_player_pos > 1 and _tamam_radio_cooldown <= 0.0:
					_tamam_radio_cooldown = 35.0
					AudioManager.play_jingle("res://assets/audio/music/tamam_meme.ogg")
					AudioManager.play_sfx("res://assets/audio/sfx/crowd_cheer.wav", -4.0)
					_show_radio("ПАДДОК", "ТАМАМ! %s захватывает лидерство Гран-при!" % str(entry.get("name", GameState.player_name)), 4.0)
			_last_player_pos = i + 1
	_minimap_widget.update_racers(minimap_racers)


func _collect_live_standings() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var player_colors: Dictionary = _team.get("colors", {})
	var local_did := ("mp_peer_%d" % NetworkManager.my_peer_id) if _is_mp else ("%s_player" % _config.player_team_id)
	var local_name := _mp_local_display_name if (_is_mp and _mp_local_display_name != "") else GameState.player_name
	var local_code := _mp_local_code if _is_mp else "YUR"
	list.append({
		"driver_id": local_did,
		"name": local_name,
		"code": local_code,
		"team_id": _config.player_team_id,
		"team_name": str(_team.get("name", "")),
		"color": Color.from_string(str(player_colors.get("primary", "#FACC15")), Color.YELLOW),
		"is_player": true,
		"start_grid_pos": _player_grid_slot + 1,
		"world_pos": _car.global_position,
		"total_progress": _player_total_progress,
		"finished": _race_finished,
		"finish_time": _total_race_time + float(_player_penalties_sec),
		"best_lap": _best_lap,
		"penalties_sec": _player_penalties_sec,
		"compound": _car.tire_system.compound,
		"in_pit": _car.in_pit_stop or _car.pit_limiter_active,
	})
	for bot: AIDriver in _ai_drivers:
		list.append({
			"driver_id": bot.driver_id,
			"name": bot.display_name,
			"code": bot.short_code,
			"team_id": bot.team_id,
			"team_name": str(GameState.get_team(bot.team_id).get("name", "")),
			"color": bot.team_color,
			"is_player": false,
			"start_grid_pos": bot.start_grid_pos,
			"world_pos": bot.global_position,
			"total_progress": bot.total_progress,
			"finished": bot.finished,
			"finish_time": bot.finish_time,
			"best_lap": bot.best_lap_sec,
			"penalties_sec": bot.penalties_sec,
			"compound": bot.tire_system.compound,
			"in_pit": bot.in_pit_stop or bot.waiting_in_pit_queue or bot.yielding_pit_release or bot.is_on_pit_lane(),
		})
	for p_var: Variant in _remote_players.values():
		var rp := p_var as RemoteCarProxy
		if rp != null:
			list.append(_proxy_standing_dict(rp))
	for b_var: Variant in _remote_bots.values():
		var rb := b_var as RemoteCarProxy
		if rb != null:
			list.append(_proxy_standing_dict(rb))

	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if bool(a["finished"]) != bool(b["finished"]):
			return bool(a["finished"])
		if bool(a["finished"]):
			return float(a["finish_time"]) < float(b["finish_time"])
		return float(a["total_progress"]) > float(b["total_progress"])
	)
	return list


func _update_hud_values(delta: float) -> void:
	if _car == null:
		return
	_time_label.text = "ВРЕМЯ: %s" % _format_time(_lap_time)
	_speed_label.text = "%03d" % int(round(_car.speed_kmh))
	_gear_label.text = _car.gear
	_ers_bar.value = clampf((_car.ers_charge / maxf(1.0, _car.base_ers_capacity)) * 100.0, 0.0, 100.0)
	_throttle_bar.value = _car.throttle_val
	_brake_bar.value = _car.brake_val
	_telemetry_widget.update_tires(_car.tire_system.wear, _car.tire_system.compound)

	# Погода в верхнем блоке
	if _weather.is_raining:
		_weather_label.text = "ПОГОДА: ДОЖДЬ • ВЛАЖН. %d%%" % int(round(_weather.track_wetness * 100.0))
		_weather_label.add_theme_color_override("font_color", Color("#38BDF8"))
	elif _weather.is_fake_shamachurl and _weather.forecast_rain_pct >= 50:
		_weather_label.text = "ПРОГНОЗ: 90% ШАМАЧУРЛЫ!"
		_weather_label.add_theme_color_override("font_color", Color("#FACC15"))
	else:
		_weather_label.text = "ПОГОДА: СУХО (%d%%)" % _weather.forecast_rain_pct
		_weather_label.add_theme_color_override("font_color", Color("#94A3B8"))

	var lit_count := int(round(_car.rpm_ratio * float(_rpm_leds.size())))
	for i: int in range(_rpm_leds.size()):
		if i < lit_count:
			_rpm_leds[i].color = Color("#22C55E") if i < 4 else (Color("#EF4444") if i < 7 else Color("#38BDF8"))
		else:
			_rpm_leds[i].color = Color("#1E293B")

	if _car.pit_limiter_active:
		_drs_label.text = "PIT LIMITER 80"
		_drs_label.add_theme_color_override("font_color", GenshinTheme.ACCENT_AMBER)
	elif _car.damage_system.get_state("rear_wing") == "critical":
		_drs_label.text = "DRS ПОВРЕЖДЁН"
		_drs_label.add_theme_color_override("font_color", GenshinTheme.ACCENT_PYRO)
	elif _weather.track_wetness >= 0.35:
		_drs_label.text = "DRS ОТКЛЮЧЁН (ДОЖДЬ)"
		_drs_label.add_theme_color_override("font_color", GenshinTheme.ACCENT_HYDRO)
	elif _car.drs_active:
		_drs_label.text = "DRS AUTO • ОТКРЫТ" if _car.assist_casual_mode else "DRS ОТКРЫТ"
		_drs_label.add_theme_color_override("font_color", GenshinTheme.ACCENT_DENDRO)
	elif _car.drs_available:
		_drs_label.text = "DRS AUTO • ГОТОВ" if _car.assist_casual_mode else "DRS ГОТОВ [E]"
		_drs_label.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	else:
		_drs_label.text = "DRS AUTO" if _car.assist_casual_mode else "DRS ОЖИДАНИЕ"
		_drs_label.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)

	if _ers_mode_lbl != null:
		_ers_mode_lbl.text = "ERS AUTO" if _car.assist_casual_mode else "ERS"
		_ers_mode_lbl.add_theme_color_override("font_color", Color("#FFFFFF") if _car.ers_active else GenshinTheme.ACCENT_HYDRO)

	if _radio_timer > 0.0:
		_radio_timer -= delta
		if _radio_timer <= 0.0:
			_radio_panel.visible = false
			AudioManager.play_sfx("res://assets/audio/sfx/radio_beep_out.wav", -6.0)


func _on_rain_state_changed(is_raining: bool) -> void:
	if _rain_particles != null:
		_rain_particles.emitting = is_raining
	if _is_mp and (NetworkManager.is_host or not NetworkManager.is_online):
		NetworkManager.send_race_event("weather_change", {"is_raining": is_raining})


func _on_car_impact(node_id: String, state: String, _speed_mps: float) -> void:
	_had_crash = true
	var part_ru := DamageSystem.get_node_label_ru(node_id)
	var eng := str(_team.get("engineer", "Инженер")).to_upper()
	if state == "critical":
		AudioManager.play_sfx("res://assets/audio/sfx/damage_alarm.wav", -2.0)
		_show_radio("ИНЖЕНЕР %s" % eng, "Критично: %s! Заезжай в боксы [P] -> [5]!" % part_ru, 4.5)
	elif state == "warning":
		AudioManager.play_sfx("res://assets/audio/sfx/damage_alarm.wav", -5.0)
		_show_radio("ИНЖЕНЕР %s" % eng, "Урон узла: %s (жёлтый статус)." % part_ru, 3.6)


func _check_overtake_whoosh() -> void:
	if _overtake_whoosh_cooldown > 0.0 or _car == null or _car.velocity.length() < 32.0:
		return
	var p_pos := _car.global_position
	var min_d_sq := 9999.0
	for bot: AIDriver in _ai_drivers:
		if not bot.finished and not bot.in_pit_stop:
			min_d_sq = minf(min_d_sq, p_pos.distance_squared_to(bot.global_position))
	for p_var: Variant in _remote_players.values():
		var rp := p_var as RemoteCarProxy
		if rp != null and not rp.finished:
			min_d_sq = minf(min_d_sq, p_pos.distance_squared_to(rp.global_position))
	if min_d_sq < 40.0:
		_overtake_whoosh_cooldown = 2.6
		AudioManager.play_sfx("res://assets/audio/sfx/whoosh_overtake.wav", -4.0, randf_range(0.95, 1.08))


static func is_car_box_overlap(fwd_sep: float, lat_sep: float) -> bool:
	return absf(fwd_sep) < 4.15 and absf(lat_sep) < 1.62


func _check_bot_contact_with_player(player_state: Dictionary) -> void:
	if _total_race_time < 3.0 or _car == null or _track == null:
		return
	var now_ms := Time.get_ticks_msec()
	if (now_ms - _last_ai_contact_ms) < 2200:
		return
	var p_on_pit := bool(player_state.get("on_pit_lane", false))
	var p_vel := player_state.get("vel", Vector3.ZERO) as Vector3
	for bot: AIDriver in _ai_drivers:
		if bot.finished or bot.in_pit_stop or bot.is_on_pit_lane() != p_on_pit:
			continue
		var delta_w := bot.global_position - _car.global_position
		if delta_w.length_squared() >= 22.0:
			continue
		var fwd_sep := delta_w.dot(-_car.global_transform.basis.z)
		var lat_sep := delta_w.dot(_car.global_transform.basis.x)
		if not is_car_box_overlap(fwd_sep, lat_sep):
			continue
		var bot_vel := (-bot.global_transform.basis.z) * bot.current_speed + bot.global_transform.basis.x * bot.lat_vel
		var rel_spd := (p_vel - bot_vel).length()
		if rel_spd >= 11.5:
			var dir_from_bot := (_car.global_position - bot.global_position).normalized()
			var p_local_norm := _car.global_transform.basis.inverse() * dir_from_bot
			var hit_p := _car.damage_system.apply_impact(p_local_norm, rel_spd)
			if hit_p != "":
				_on_car_impact(hit_p, _car.damage_system.get_state(hit_p), rel_spd)
			bot.current_speed = minf(bot.current_speed, maxf(10.0, _car.track_fwd_speed * 0.85))
			_on_ai_contact(bot, rel_spd)
			break


func _on_ai_contact(ai_driver: Node, speed_mps: float) -> void:
	if speed_mps < 11.0 or not (ai_driver is AIDriver):
		return
	var now_ms := Time.get_ticks_msec()
	if (now_ms - _last_ai_contact_ms) < 2200:
		return
	_last_ai_contact_ms = now_ms

	var bot := ai_driver as AIDriver
	var dir_to_bot := (bot.global_position - _car.global_position).normalized()
	var bot_local_norm := bot.global_transform.basis.inverse() * (-dir_to_bot)
	bot.apply_contact_damage(bot_local_norm, speed_mps, true)

	var track_len := _track.get_track_length()
	var p_prog := _track.get_progress_at(_car.global_position)
	var p_lat := _track.get_lateral_offset_at(_car.global_position)
	var curv_info := _track.get_signed_curvature_at((p_prog + bot.progress) * 0.5)
	var ctx := {
		"track_len": track_len,
		"half_road": _track.get_half_road_width(),
		"curvature": float(curv_info["curvature"]),
		"inner_side": float(curv_info["inner_side"]),
		"is_corner": bool(curv_info["is_corner"]),
	}
	var player_snap := {
		"id": "player",
		"progress": p_prog,
		"lane_offset": p_lat,
		"lat_vel": _car.track_lat_vel,
		"fwd_speed": _car.track_fwd_speed,
		"brake_val": _car.brake_val,
		"braking": _car.brake_val >= 0.45,
	}
	var verdict := StewardSystem.evaluate_incident(player_snap, bot.make_steward_snapshot(), ctx)
	var culprit := str(verdict.get("culprit", "none"))
	var reason := str(verdict.get("reason", "Гоночный контакт"))
	var severe := bool(verdict.get("severe", false))

	if culprit == "a":
		_contact_warnings += 1
		AudioManager.play_sfx("res://assets/audio/sfx/penalty_gavel.wav", -3.0)
		if _contact_warnings == 1 and not severe:
			_show_radio("СТЮАРД НЁВИЛЛЕТ", "Предупреждение (%s): %s!" % [bot.short_code, reason], 4.2)
		else:
			_player_penalties_sec += 5
			_show_radio("СТЮАРД НЁВИЛЛЕТ", "Штраф +5с для %s: %s!" % [GameState.player_name, reason], 4.5)
	elif culprit == "b":
		bot.contact_warnings += 1
		AudioManager.play_sfx("res://assets/audio/sfx/penalty_gavel.wav", -4.0)
		if bot.contact_warnings == 1 and not severe:
			_show_radio("СТЮАРД НЁВИЛЛЕТ", "Предупреждение для %s (%s): %s." % [bot.display_name, bot.short_code, reason], 4.2)
		else:
			bot.penalties_sec += 5
			_show_radio("СТЮАРД НЁВИЛЛЕТ", "Штраф +5с сопернику %s (%s): %s!" % [bot.display_name, bot.short_code, reason], 4.5)
	else:
		_show_radio("СТЮАРД НЁВИЛЛЕТ", "Гоночный инцидент (%s) — без штрафов." % bot.short_code, 3.6)


func _on_camera_changed(mode_name: String) -> void:
	_cam_label.text = "%s [C]" % mode_name


func _show_radio(sender: String, message: String, duration: float) -> void:
	_radio_sender_lbl.text = "RADIO • %s" % sender
	_radio_text_lbl.text = message
	_radio_panel.visible = true
	_radio_timer = duration
	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_radio_sfx_ms >= 800:
		_last_radio_sfx_ms = now_ms
		AudioManager.play_sfx("res://assets/audio/sfx/radio_beep_in.wav")


func _reset_car_on_track() -> void:
	if _car == null or _track == null:
		return
	var prog := _track.get_progress_at(_car.global_position)
	var xf := _track.get_transform_at_progress(prog)
	xf.origin.y = 0.25
	_car.global_transform = xf
	_car.velocity = Vector3.ZERO
	_car.reset_physics_interpolation()


func _toggle_pause() -> void:
	if _is_mp:
		_mp_paused = not _mp_paused
		_pause_overlay.visible = _mp_paused
		if _car != null:
			_car.set_controls_locked(_mp_paused or not _race_started or _race_finished)
		return
	var next_paused := not get_tree().paused
	get_tree().paused = next_paused
	_pause_overlay.visible = next_paused
	if next_paused and _config.session_type == "practice" and _practice_finish_btn != null:
		if _best_lap > 0.0:
			_practice_finish_btn.text = "Завершить практику (лучший: %s)" % _format_time(_best_lap)
		else:
			_practice_finish_btn.text = "Вернуться в паддок (без зачёта)"


func _on_free_restart_practice() -> void:
	get_tree().paused = false
	SceneRouter.reload_current_race()


func _on_finish_practice_from_pause() -> void:
	get_tree().paused = false
	_pause_overlay.visible = false
	if _best_lap > 0.0:
		_finish_solo_session(_best_lap)
	else:
		SceneRouter.go_to_weekend_hub()


func _on_manual_save() -> void:
	if SaveManager.save_profile():
		_chocolate_toast.text = "Прогресс сохранён! (Этап %d/%d)" % [SeasonManager.current_round + 1, SeasonManager.calendar.size()]
	else:
		_chocolate_toast.text = "Не удалось записать файл сохранения."


func _on_replay_for_chocolate() -> void:
	if _chocolate_restarting:
		return
	_chocolate_restarting = true
	var new_debt := GameState.add_chocolate_debt("Переигровка в %s" % _config.track_id)
	AudioManager.play_sfx("res://assets/audio/sfx/chocolate_deal.wav")
	_chocolate_toast.text = "Стюард Нёвиллет фиксирует апелляцию.\nДолг перед Тайным Сантой: %d шок. Перезапуск..." % new_debt
	await get_tree().create_timer(1.1, true, false, true).timeout
	get_tree().paused = false
	SceneRouter.reload_current_race()


func _finish_race() -> void:
	if _race_finished:
		return
	_race_finished = true
	_mp_paused = false
	_pause_overlay.visible = false
	_car.set_controls_locked(true)
	AudioManager.stop_all_loops()
	AudioManager.play_music("res://assets/audio/music/podium_fanfare.ogg")
	AudioManager.play_sfx("res://assets/audio/sfx/crowd_cheer.wav", -2.0)
	if not _is_mp:
		for bot: AIDriver in _ai_drivers:
			bot.set_controls_locked(true)

	var ref_lap := SeasonManager.get_reference_lap_sec(_config.track_id)
	var final_table := _build_final_classification(_collect_live_standings(), _total_race_time, _config.laps, ref_lap)
	var player_pos := 1
	for i: int in range(final_table.size()):
		if bool(final_table[i]["is_player"]):
			player_pos = i + 1
			break

	if _is_mp:
		_send_local_mp_state()
		NetworkManager.send_race_event("car_finished", {
			"peer_id": NetworkManager.my_peer_id,
			"finish_time": _total_race_time + float(_player_penalties_sec),
			"best_lap": _best_lap,
		})
	else:
		var res := RaceResult.new()
		res.session_type = _config.session_type
		res.round_index = _config.round_index
		res.completed = true
		res.player_position = player_pos
		res.best_lap_sec = _best_lap
		res.total_time_sec = _total_race_time + float(_player_penalties_sec)
		res.standings = final_table
		res.player_telemetry = {
			"damage": _car.damage_system.health.duplicate(true),
			"pit_stops_count": _pit_stops_count,
			"compounds_used": _car.tire_system.compounds_used.duplicate(),
			"had_crash": _had_crash,
			"neuvillette_penalties": maxi(0, _contact_warnings - 1),
		}
		GameState.last_race_result = res
		if GameState.in_career_mode:
			SeasonManager.record_race_finish(res)
		else:
			SaveManager.save_profile()
	_pending_finish_table = final_table
	_pending_player_pos = player_pos
	if _cutscene != null and final_table.size() >= 1:
		var top3: Array[Dictionary] = []
		for i: int in range(mini(3, final_table.size())):
			top3.append(final_table[i])
		var p1_name := str(top3[0].get("name", "P1")) if top3.size() >= 1 else "---"
		var p2_name := str(top3[1].get("name", "P2")) if top3.size() >= 2 else "---"
		var p3_name := str(top3[2].get("name", "P3")) if top3.size() >= 3 else "---"
		_cutscene.play_podium_top3(
			top3,
			Vector3(0.0, 220.0, 0.0),
			"ПОДИУМ ГРАН-ПРИ: %s" % str(_track.track_config.get("nation", "ТЕЙВАТ")).to_upper(),
			"P1 %s  •  P2 %s  •  P3 %s" % [p1_name, p2_name, p3_name],
			_car.camera,
			false
		)
	else:
		_show_finish_overlay(final_table, player_pos)


func _on_cutscene_finished(cutscene_id: String) -> void:
	if cutscene_id == "start_grid":
		_in_start_cutscene = false
		_lights_panel.visible = true
		_countdown_timer = 0.65
		var assist_hint := "Казуал-режим активен (Авто DRS/ERS)." if (_car != null and _car.assist_casual_mode) else "[P] — пит-стоп, [E] — DRS со 2-го круга."
		_show_radio(
			"ИНЖЕНЕР %s" % str(_team.get("engineer", "Команды")).to_upper(),
			"Стартуем P%d, %s! Следи за 5 огнями. %s" % [_player_grid_slot + 1, GameState.player_name, assist_hint],
			4.5
		)
	elif cutscene_id == "podium_top3":
		if _cutscene != null:
			_cutscene.clear_podium_stage()
		if _finish_overlay == null:
			_show_finish_overlay(_pending_finish_table, _pending_player_pos)


func _finish_solo_session(lap_sec: float) -> void:
	if _race_finished:
		return
	_race_finished = true
	_car.set_controls_locked(true)

	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)

	var overlay := Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(overlay)

	GenshinTheme.create_modal_backdrop(overlay, 0.64)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(780, 560)
	panel.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 20))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	var title := Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	GenshinTheme.apply_font(title, GenshinTheme.font_display())
	box.add_child(title)

	if _config.session_type == "practice":
		var info := SeasonManager.apply_practice_time(lap_sec)
		var awarded := int(info["points"])
		title.text = "ПРАКТИКА ЗАВЕРШЕНА: %s" % str(info["medal"]).to_upper()
		var lbl := Label.new()
		var bonus_note := "\n(Награда за эту медаль уже получена ранее в этом уик-энде)" if awarded == 0 else ""
		lbl.text = "Лучшее время круга: %s\nНаграда: +%d очка(ов) развития болида!%s" % [_format_time(lap_sec), awarded, bonus_note]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 21)
		lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
		box.add_child(lbl)
	else:
		var q_res := SeasonManager.evaluate_qualifying(_config.session_type, lap_sec, _track)
		title.text = "%s: ТВОЯ ПОЗИЦИЯ P%d" % [_config.session_type.to_upper(), int(q_res["player_pos"])]
		var sub := Label.new()
		sub.text = "Реальная симуляция круга каждого бота • %s • сложность: %s" % [str(_track.track_config.get("nation", "Тейват")), _config.difficulty.to_upper()]
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.add_theme_font_size_override("font_size", 14)
		sub.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
		box.add_child(sub)
		var table: Array = q_res.get("table", [])
		var pole_time := float((table[0] as Dictionary)["lap_sec"]) if not table.is_empty() else lap_sec
		for i: int in range(mini(10, table.size())):
			var e: Dictionary = table[i]
			var lap_t := float(e["lap_sec"])
			var gap_str := "POLE" if i == 0 else "+%.3fс" % maxf(0.0, lap_t - pole_time)
			var row_lbl := Label.new()
			row_lbl.text = "P%-2d  %-16s  [%s]   %s  (%s)" % [i + 1, str(e["name"]), str(e["team_name"]), _format_time(lap_t), gap_str]
			row_lbl.add_theme_font_size_override("font_size", 17)
			row_lbl.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT if bool(e["is_player"]) else GenshinTheme.TEXT_LIGHT)
			box.add_child(row_lbl)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 14)
	box.add_child(btn_row)

	if _config.session_type == "practice":
		var retry_btn := Button.new()
		retry_btn.text = "Проехать ещё раз (бесплатно)"
		retry_btn.custom_minimum_size = Vector2(0, 50)
		retry_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		GenshinTheme.style_button(retry_btn, false, 17)
		retry_btn.pressed.connect(func() -> void:
			SceneRouter.reload_current_race()
		)
		btn_row.add_child(retry_btn)
	else:
		var choc_btn := Button.new()
		choc_btn.text = "Переиграть за шоколадку"
		choc_btn.custom_minimum_size = Vector2(0, 50)
		choc_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		GenshinTheme.style_button(choc_btn, false, 17)
		choc_btn.pressed.connect(func() -> void:
			GameState.add_chocolate_debt("Переигровка в %s" % _config.session_type)
			SceneRouter.reload_current_race()
		)
		btn_row.add_child(choc_btn)

	var hub_btn := Button.new()
	hub_btn.text = "Вернуться в паддок уик-энда"
	hub_btn.custom_minimum_size = Vector2(0, 50)
	hub_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	GenshinTheme.style_button(hub_btn, true, 18)
	hub_btn.pressed.connect(func() -> void: SceneRouter.go_to_weekend_hub())
	btn_row.add_child(hub_btn)


func _show_finish_overlay(table: Array[Dictionary], player_pos: int) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)

	_finish_overlay = Control.new()
	_finish_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_finish_overlay)

	GenshinTheme.create_modal_backdrop(_finish_overlay, 0.66)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_finish_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(880, 680)
	panel.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 20))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var title := Label.new()
	title.text = "ФИНИШ ГРАН-ПРИ! ТВОЁ МЕСТО: P%d" % player_pos
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT if player_pos <= 3 else GenshinTheme.TEXT_LIGHT)
	GenshinTheme.apply_font(title, GenshinTheme.font_display())
	box.add_child(title)
	box.add_child(GenshinTheme.make_divider())

	for i: int in range(mini(10, table.size())):
		var e: Dictionary = table[i]
		var pts := SeasonManager.F1_POINTS[i] if i < SeasonManager.F1_POINTS.size() else 0
		var pen := int(e.get("penalties_sec", 0))
		var pen_txt := " (+%dс штраф)" % pen if pen > 0 else ""
		var row_lbl := Label.new()
		row_lbl.text = "P%-2d  %-16s  [%s]  +%d оч.%s" % [
			i + 1,
			str(e.get("name", "")),
			str(e.get("team_name", "")),
			pts,
			pen_txt,
		]
		row_lbl.add_theme_font_size_override("font_size", 18)
		row_lbl.add_theme_color_override("font_color", Color("#FACC15") if bool(e["is_player"]) else Color("#E2E8F0"))
		box.add_child(row_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 14)
	box.add_child(btn_row)

	if _is_mp:
		var lobby_btn := _make_pause_btn("Вернуться в лобби", true, "users")
		lobby_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lobby_btn.pressed.connect(_on_mp_return_to_lobby)
		btn_row.add_child(lobby_btn)

		var mp_menu_btn := _make_pause_btn("В главное меню", false, "log-out")
		mp_menu_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mp_menu_btn.pressed.connect(func() -> void:
			NetworkManager.disconnect_from_server(true)
			SceneRouter.go_to_main_menu()
		)
		btn_row.add_child(mp_menu_btn)
	else:
		var choc_btn := _make_pause_btn("Переиграть за шоколадку", false, "sparkles")
		choc_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choc_btn.pressed.connect(func() -> void:
			GameState.add_chocolate_debt("Переигровка после финиша")
			SceneRouter.reload_current_race()
		)
		btn_row.add_child(choc_btn)

		var retry_btn := _make_pause_btn("Проехать ещё раз", false, "refresh-cw")
		retry_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		retry_btn.pressed.connect(func() -> void: SceneRouter.reload_current_race())
		btn_row.add_child(retry_btn)

		var menu_btn := _make_pause_btn("К пост-гоночному разбору (ВН)" if GameState.in_career_mode else "В главное меню", true, "play")
		menu_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		menu_btn.pressed.connect(func() -> void:
			if GameState.in_career_mode:
				var post_id := "round_%02d_post" % (_config.round_index + 1)
				if FileAccess.file_exists("res://data/dialogues/%s.json" % post_id):
					SceneRouter.go_to_vn(post_id, 0)
				else:
					SeasonManager.advance_to_next_round()
					SceneRouter.go_to_weekend_hub()
			else:
				SceneRouter.go_to_main_menu()
		)
		btn_row.add_child(menu_btn)


static func _build_final_classification(live_table: Array[Dictionary], race_time: float, total_laps: int, ref_lap_sec: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Dictionary in live_table:
		var entry := item.duplicate(true)
		var eff_time: float
		if bool(entry.get("finished", false)):
			eff_time = float(entry.get("finish_time", race_time))
		else:
			var rem_laps := maxf(0.0, float(total_laps) - float(entry.get("total_progress", 0.0)))
			var lap_est := float(entry.get("best_lap", 0.0)) if float(entry.get("best_lap", 0.0)) > 10.0 else ref_lap_sec
			eff_time = race_time + rem_laps * lap_est + float(entry.get("penalties_sec", 0))
		entry["finish_time"] = eff_time
		entry["finished"] = true
		out.append(entry)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["finish_time"]) < float(b["finish_time"])
	)
	return out


func _format_time(sec: float) -> String:
	var mins := int(sec / 60.0)
	var rem := fmod(sec, 60.0)
	return "%d:%06.3f" % [mins, rem]


func _resolve_mp_local_name() -> String:
	for entry_v: Variant in _config.multiplayer_roster:
		if entry_v is Dictionary:
			var ed := entry_v as Dictionary
			if not bool(ed.get("is_bot", true)) and int(ed.get("peer_id", -1)) == NetworkManager.my_peer_id:
				return str(ed.get("name", GameState.player_name))
	if NetworkManager.my_player_name.strip_edges() != "":
		return NetworkManager.my_player_name
	return GameState.player_name


func _spawn_multiplayer_grid() -> void:
	var roster: Array = _config.multiplayer_roster
	if roster.is_empty():
		var local_peer := NetworkManager.my_peer_id if NetworkManager.my_peer_id > 0 else 1
		roster = NetworkManager.build_multiplayer_roster([
			{
				"peer_id": local_peer,
				"name": _mp_local_display_name if _mp_local_display_name != "" else GameState.player_name,
				"team_id": _config.player_team_id,
				"compound": str(_config.player_strategy.get("start_compound", "medium")),
			}
		], GameState.get_all_teams())

	var local_peer_id := NetworkManager.my_peer_id
	var act_as_host := NetworkManager.is_host or not NetworkManager.is_online
	for entry_v: Variant in roster:
		if not (entry_v is Dictionary):
			continue
		var ed := entry_v as Dictionary
		var slot := clampi(int(ed.get("slot", 0)), 0, 9)
		var is_bot := bool(ed.get("is_bot", true))
		var pid := int(ed.get("peer_id", 0))
		if not is_bot and ((pid > 0 and pid == local_peer_id) or (local_peer_id <= 0 and slot == _player_grid_slot)):
			continue

		var tid := str(ed.get("team_id", "barbatos_williams"))
		var team_d := GameState.get_team(tid)
		var comp := str(ed.get("compound", "medium"))
		var start_xf := _track.get_start_transform(slot)

		if is_bot and act_as_host:
			var bot := AIDriver.new()
			bot.name = "MP_AI_%s_%d" % [str(ed.get("code", "BOT")), slot]
			bot.track_builder = _track
			add_child(bot)
			bot.configure(
				str(ed.get("driver_id", "mp_bot_%d" % slot)),
				str(ed.get("name", "Бот %d" % (slot + 1))),
				str(ed.get("code", "BOT")),
				team_d,
				false,
				_config.difficulty,
				comp,
				_config.laps
			)
			bot.place_on_grid(slot)
			bot.set_controls_locked(true)
			bot.lap_completed.connect(_on_ai_lap_completed)
			_ai_drivers.append(bot)
		else:
			var proxy := RemoteCarProxy.new()
			proxy.name = "Remote_%s_%d" % ["Bot" if is_bot else "Peer", pid if not is_bot else slot]
			add_child(proxy)
			proxy.configure(ed, team_d)
			proxy.place_on_grid(start_xf, slot)
			if is_bot:
				_remote_bots[proxy.driver_id] = proxy
			elif pid > 0:
				_remote_players[pid] = proxy


func _connect_mp_signals() -> void:
	if not NetworkManager.remote_state_received.is_connected(_on_mp_remote_state):
		NetworkManager.remote_state_received.connect(_on_mp_remote_state)
	if not NetworkManager.bots_snapshot_received.is_connected(_on_mp_bots_snapshot):
		NetworkManager.bots_snapshot_received.connect(_on_mp_bots_snapshot)
	if not NetworkManager.race_event_received.is_connected(_on_mp_race_event):
		NetworkManager.race_event_received.connect(_on_mp_race_event)
	if not NetworkManager.player_left.is_connected(_on_mp_player_left):
		NetworkManager.player_left.connect(_on_mp_player_left)
	if not NetworkManager.host_changed.is_connected(_on_mp_host_changed):
		NetworkManager.host_changed.connect(_on_mp_host_changed)
	if not NetworkManager.disconnected_from_server.is_connected(_on_mp_disconnected):
		NetworkManager.disconnected_from_server.connect(_on_mp_disconnected)


func _disconnect_mp_signals() -> void:
	if NetworkManager.remote_state_received.is_connected(_on_mp_remote_state):
		NetworkManager.remote_state_received.disconnect(_on_mp_remote_state)
	if NetworkManager.bots_snapshot_received.is_connected(_on_mp_bots_snapshot):
		NetworkManager.bots_snapshot_received.disconnect(_on_mp_bots_snapshot)
	if NetworkManager.race_event_received.is_connected(_on_mp_race_event):
		NetworkManager.race_event_received.disconnect(_on_mp_race_event)
	if NetworkManager.player_left.is_connected(_on_mp_player_left):
		NetworkManager.player_left.disconnect(_on_mp_player_left)
	if NetworkManager.host_changed.is_connected(_on_mp_host_changed):
		NetworkManager.host_changed.disconnect(_on_mp_host_changed)
	if NetworkManager.disconnected_from_server.is_connected(_on_mp_disconnected):
		NetworkManager.disconnected_from_server.disconnect(_on_mp_disconnected)


func _all_mp_peers_loaded() -> bool:
	if NetworkManager.players.is_empty():
		return true
	for pid_v: Variant in NetworkManager.players.keys():
		var pid := int(pid_v)
		if pid > 0 and not _mp_loaded_peers.has(pid):
			return false
	return true


func _process_mp_countdown(delta: float) -> void:
	if not (NetworkManager.is_host or not NetworkManager.is_online):
		return
	if _mp_waiting_sync:
		_mp_sync_timeout -= delta
		if _all_mp_peers_loaded() or _mp_sync_timeout <= 0.0:
			_mp_waiting_sync = false
			if _mp_status_label != null:
				_mp_status_label.visible = false
			_countdown_timer = 0.45
		return
	_process_start_lights(delta)


func _step_multiplayer_proxies(delta: float) -> void:
	for p_var: Variant in _remote_players.values():
		var rp := p_var as RemoteCarProxy
		if rp != null:
			rp.step_proxy(delta)
	for b_var: Variant in _remote_bots.values():
		var rb := b_var as RemoteCarProxy
		if rb != null:
			rb.step_proxy(delta)


func _send_local_mp_state() -> void:
	if not NetworkManager.is_online or _car == null:
		return
	var prog := _track.get_progress_at(_car.global_position)
	var pkt := NetworkManager.build_player_state_packet(
		_car.global_position,
		_car.rotation.y,
		_car.velocity.length(),
		clampf(Input.get_axis("steer_right", "steer_left"), -1.0, 1.0),
		_car.brake_val > 0.1 and _car.speed_kmh > 5.0,
		_car.drs_active,
		prog,
		_player_total_progress,
		_player_lap,
		_best_lap,
		_car.tire_system.compound,
		_car.in_pit_stop or _car.pit_limiter_active,
		_race_finished,
		_total_race_time + float(_player_penalties_sec),
		_player_penalties_sec
	)
	NetworkManager.send_player_state(pkt)


func _check_remote_player_contacts() -> void:
	if _total_race_time < 3.0 or _car == null:
		return
	var now_ms := Time.get_ticks_msec()
	if (now_ms - _last_remote_contact_ms) < 250:
		return
	var p_on_pit := _track.is_on_pit_lane(_car.global_position)
	var proxies: Array[RemoteCarProxy] = []
	for p_var: Variant in _remote_players.values():
		if p_var is RemoteCarProxy:
			proxies.append(p_var as RemoteCarProxy)
	for b_var: Variant in _remote_bots.values():
		if b_var is RemoteCarProxy:
			proxies.append(b_var as RemoteCarProxy)

	for pr: RemoteCarProxy in proxies:
		if pr.finished or pr.on_pit != p_on_pit:
			continue
		var delta_w := _car.global_position - pr.global_position
		delta_w.y = 0.0
		var dist_sq := delta_w.length_squared()
		if dist_sq < 0.001 or dist_sq >= 18.0:
			continue
		var fwd_sep := delta_w.dot(-_car.global_transform.basis.z)
		var lat_sep := delta_w.dot(_car.global_transform.basis.x)
		if is_car_box_overlap(fwd_sep, lat_sep):
			_last_remote_contact_ms = now_ms
			var push_dir := delta_w.normalized()
			var rel_spd := (_car.velocity - pr.estimated_velocity).length()
			var push_mag := clampf(rel_spd * 0.28, 1.5, 6.0)
			_car.velocity += push_dir * push_mag
			_car.velocity.y = 0.0
			if rel_spd >= 14.0:
				var local_n := _car.global_transform.basis.inverse() * push_dir
				var hit_n := _car.damage_system.apply_impact(local_n, rel_spd * 0.75)
				if hit_n != "":
					_on_car_impact(hit_n, _car.damage_system.get_state(hit_n), rel_spd)
			break


func _proxy_standing_dict(pr: RemoteCarProxy) -> Dictionary:
	var team_d := GameState.get_team(pr.team_id)
	return {
		"driver_id": pr.driver_id,
		"name": pr.display_name,
		"code": pr.short_code,
		"team_id": pr.team_id,
		"team_name": str(team_d.get("name", "")),
		"color": pr.team_color,
		"is_player": false,
		"start_grid_pos": pr.start_grid_pos,
		"world_pos": pr.global_position,
		"total_progress": pr.total_progress,
		"finished": pr.finished,
		"finish_time": pr.finish_time,
		"best_lap": pr.best_lap_sec,
		"penalties_sec": pr.penalties_sec,
		"compound": pr.compound,
		"in_pit": pr.on_pit,
	}


func _on_mp_remote_state(peer_id: int, data: Dictionary) -> void:
	if not _remote_players.has(peer_id):
		return
	var rp := _remote_players[peer_id] as RemoteCarProxy
	if rp == null:
		return
	rp.push_snapshot(data)
	var blp := float(data.get("best_lap", 0.0))
	if blp > 5.0 and (_fastest_lap_time <= 0.0 or blp < _fastest_lap_time):
		_fastest_lap_time = blp
		_fastest_lap_driver_id = rp.driver_id
		_fastest_lap_code = rp.short_code
	var r_lap := int(data.get("lap", 0))
	if (NetworkManager.is_host or not NetworkManager.is_online) and r_lap > _mp_max_leader_lap:
		_mp_max_leader_lap = r_lap
		_weather.on_lap_changed(_mp_max_leader_lap)


func _on_mp_bots_snapshot(bots: Array) -> void:
	for b_var: Variant in bots:
		if not (b_var is Dictionary):
			continue
		var bd := b_var as Dictionary
		var did := str(bd.get("driver_id", ""))
		if _remote_bots.has(did):
			var rb := _remote_bots[did] as RemoteCarProxy
			if rb != null:
				rb.push_snapshot(bd)
				var blp := float(bd.get("best_lap", 0.0))
				if blp > 5.0 and (_fastest_lap_time <= 0.0 or blp < _fastest_lap_time):
					_fastest_lap_time = blp
					_fastest_lap_driver_id = rb.driver_id
					_fastest_lap_code = rb.short_code


func _on_mp_race_event(sender_id: int, kind: String, payload: Dictionary) -> void:
	match kind:
		"race_loaded":
			var lp := int(payload.get("peer_id", sender_id))
			if lp > 0:
				_mp_loaded_peers[lp] = true
		"start_lights":
			if not NetworkManager.is_host:
				_mp_waiting_sync = false
				if _mp_status_label != null:
					_mp_status_label.visible = false
				_set_start_lights_count(int(payload.get("stage", 0)))
		"start_go":
			if not NetworkManager.is_host:
				_trigger_race_go()
		"weather_change":
			if not NetworkManager.is_host:
				_weather.force_rain(bool(payload.get("is_raining", false)))
		"car_finished":
			var f_peer := int(payload.get("peer_id", sender_id))
			if _remote_players.has(f_peer):
				var rp := _remote_players[f_peer] as RemoteCarProxy
				if rp != null:
					rp.finished = true
					rp.finish_time = float(payload.get("finish_time", _total_race_time))
					var bl := float(payload.get("best_lap", 0.0))
					if bl > 5.0:
						rp.best_lap_sec = bl
					_show_radio("ФИНИШ", "%s завершил(а) Гран-при!" % rp.display_name, 3.5)


func _on_mp_player_left(peer_id: int, p_name: String) -> void:
	_mp_loaded_peers.erase(peer_id)
	if _remote_players.has(peer_id):
		var rp := _remote_players[peer_id] as RemoteCarProxy
		_remote_players.erase(peer_id)
		if rp != null and is_instance_valid(rp):
			rp.queue_free()
	_show_radio("ДИРЕКЦИЯ ГОНКИ", "%s покинул(а) сессию." % p_name, 3.8)


func _on_mp_host_changed(new_host_id: int) -> void:
	if new_host_id != NetworkManager.my_peer_id:
		return
	_show_radio("ДИРЕКЦИЯ ГОНКИ", "Прежний хост вышел — ты назначен новым хостом гонки!", 4.2)
	# Переносим прокси-ботов в реальные AIDriver на новом хосте
	var bot_keys := _remote_bots.keys()
	for did_v: Variant in bot_keys:
		var did := str(did_v)
		var rb := _remote_bots[did] as RemoteCarProxy
		_remote_bots.erase(did)
		if rb == null or not is_instance_valid(rb):
			continue
		var bot := AIDriver.new()
		bot.name = "MP_AI_Promoted_%s" % rb.short_code
		bot.track_builder = _track
		add_child(bot)
		var td := GameState.get_team(rb.team_id)
		bot.configure(
			rb.driver_id,
			rb.display_name,
			rb.short_code,
			td,
			false,
			_config.difficulty,
			rb.compound,
			_config.laps
		)
		bot.start_grid_pos = rb.start_grid_pos
		bot.global_transform = rb.global_transform
		bot.reset_physics_interpolation()
		bot.progress = rb.progress
		bot.current_lap = rb.current_lap
		bot.total_progress = rb.total_progress
		bot.best_lap_sec = rb.best_lap_sec
		bot.penalties_sec = rb.penalties_sec
		bot.finished = rb.finished
		bot.finish_time = rb.finish_time
		bot.current_speed = rb.current_speed
		bot.lane_offset = _track.get_lateral_offset_at(rb.global_position)
		bot.target_lane_offset = bot.lane_offset
		bot.set_controls_locked(not _race_started)
		bot.lap_completed.connect(_on_ai_lap_completed)
		_ai_drivers.append(bot)
		rb.queue_free()

	if _mp_waiting_sync:
		_mp_waiting_sync = false
		if _mp_status_label != null:
			_mp_status_label.visible = false
		_countdown_timer = 0.5


func _on_mp_disconnected(reason: String) -> void:
	_show_radio("СВЯЗЬ ПОТЕРЯНА", reason, 5.0)


func _on_mp_return_to_lobby() -> void:
	_mp_paused = false
	get_tree().paused = false
	if NetworkManager.is_host:
		NetworkManager.send_return_to_lobby()
	SceneRouter.go_to_multiplayer_lobby()
