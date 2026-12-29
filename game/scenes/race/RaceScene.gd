extends Node3D
## Основная 3D-сцена гонки: 10 болидов, 5 огней старта, шины, пит-стоп, погода, Timing Tower и итоги.

var _config: RaceConfig
var _team: Dictionary
var _track: TrackBuilder
var _car: F1CarController
var _weather: WeatherController
var _sun: DirectionalLight3D
var _base_sun_energy: float = 1.35
const CAM_FOV_MIN: float = 64.0
const CAM_FOV_MAX: float = 90.0
const CAM_FOV_SPEED_BONUS_MAX: float = 4.5
const CAM_FOV_BOOST_BONUS_MAX: float = 2.5
const CAM_FOV_SMOOTH_RATE: float = 6.5
const CAM_SHAKE_CURB_AMP: float = 0.032
const CAM_SHAKE_BRAKE_AMP: float = 0.018
const CAM_SHAKE_IMPACT_AMP: float = 0.14
const CAM_SHAKE_DECAY_RATE: float = 3.2

var _base_fog_density: float = 0.0
var _cached_preset_cfg: Dictionary = {}
var _skidmarks: SkidmarkRibbon = null
var _cam_juice_fov: float = 68.0
var _cam_juice_fov_init: bool = false
var _cam_shake_time: float = 0.0
var _cam_impact_trauma: float = 0.0
var _last_rain_light_on: bool = false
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
var _player_finish_time: float = -1.0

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
var _tutorial_overlay: DrivingTutorialOverlay = null
var _pit_target_compound: String = "hard"
var _pit_repair_all: bool = false
var _pit_key5_was_down: bool = false
var _pit_pad_up_was_down: bool = false
var _pit_pad_down_was_down: bool = false
var _pit_stop_timer: float = 0.0
var _pit_stop_total: float = 2.8
var _pit_stops_count: int = 0
var _pit_exit_cooldown: float = 0.0

# HUD-узлы
var _hud_layer: CanvasLayer
var _speed_lines: SpeedLinesOverlay = null
var _telemetry_widget: CarTelemetryWidget
var _minimap_widget: MinimapWidget
var _timing_tower: F1TimingTower
var _session_hint_text: String = ""
var _lap_label_text: String = ""
var _drivatar_rec: Dictionary = {}
var _last_cam_mode_ru: String = "сзади"
var _prev_looking_back_ui: bool = false
var _drs_panel: PanelContainer
var _drs_label: Label
var _slipstream_label: Label
var _driver_cluster: PanelContainer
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
var _countdown_big_label: Label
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
var _mp_chat_layer: CanvasLayer = null
var _mp_chat_widget: Control = null
var _mp_prank_active: bool = false
var _mp_prank_pending_timer: float = -1.0
var _mp_prank_shocked_played_count: int = 0

# Пост-финишное наблюдение и досимуляция
var _results_finalized: bool = false
var _spectating: bool = false
var _spectate_cam: Camera3D = null
var _spectate_hud: PanelContainer = null
var _spectate_info_lbl: Label = null
var _spectate_cam_lbl: Label = null
var _spectate_targets: Array[Dictionary] = []
var _spectate_index: int = 0
var _spectate_yaw: float = 0.0
var _spectate_pitch: float = 0.28
var _spectate_dist: float = 7.4
var _spectate_cam_mode: int = 0 # 0 = Orbit, 1 = Chase, 2 = T-Cam
var _spectate_dragging: bool = false
var _spectate_auto_finish_timer: float = -1.0
var _spectate_chase_dir: Vector3 = Vector3.BACK
var _spectate_last_driver_id: String = ""
var _finish_layer: CanvasLayer = null


func _ready() -> void:
	_config = GameState.pending_race_config
	if _config == null:
		_config = SeasonManager.build_race_config("mondstadt", "race", SeasonManager.get_track_default_laps("mondstadt"))
	_is_mp = _config.multiplayer_mode
	LogManager.info("RaceScene", "Start track=%s session=%s laps=%d team=%s mp=%s" % [_config.track_id, _config.session_type, _config.laps, _config.player_team_id, str(_is_mp)])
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
		_build_mp_chat()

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
			4.5,
			"race_start_mp"
		)
	elif _config.session_type != "race":
		_race_started = true
		_countdown_stage = 6
		_lights_panel.visible = false
		_timing_tower.visible = false
		_track.set_start_lights(0, true)
		_car.set_controls_locked(false)
		AudioManager.play_music(_get_race_music_path())
		var roll_xf := _track.get_transform_at_progress(0.02 if _config.session_type == "tutorial" else 0.90)
		roll_xf.origin.y = 0.12
		_car.global_transform = roll_xf
		if _config.session_type == "tutorial":
			_car.velocity = Vector3.ZERO
			_prev_progress = 0.02
			_player_lap = 1
			_player_total_progress = 0.02
			_lap_label_text = "ОБУЧЕНИЕ • ШЕЙКДАУН (1 КРУГ)"
			_session_hint_text = "Следуй подсказкам на экране\n[ESC] Пауза или пропуск обучения"
			_tutorial_overlay = DrivingTutorialOverlay.new()
			_tutorial_overlay.skip_requested.connect(_finish_tutorial_and_continue)
			_tutorial_overlay.set_hud_targets({
				"ers": _driver_cluster,
				"drs": _drs_panel,
				"pit": _telemetry_widget,
				"camera": _minimap_widget,
			})
			add_child(_tutorial_overlay)
		elif _config.session_type == "practice":
			_car.velocity = -roll_xf.basis.z * 46.0
			_prev_progress = 0.90
			_player_total_progress = -0.10
			_lap_label_text = "ПРАКТИКА • ПРОГРЕВ (∞)"
			var targets := SeasonManager.get_practice_targets()
			_session_hint_text = "Золото <= %.1fс • Серебро <= %.1fс\n[ESC] Завершить или перезапустить бесплатно" % [float(targets["gold"]), float(targets["silver"])]
			_show_radio("ИНЖЕНЕР %s" % str(_team.get("engineer", "Команды")).to_upper(), "Свободная практика: катайся сколько угодно кругов! [ESC] — завершить (в зачёт лучший круг) или перезапустить бесплатно.", 4.8, "practice_start")
		else:
			_car.velocity = -roll_xf.basis.z * 46.0
			_prev_progress = 0.90
			_player_total_progress = -0.10
			_lap_label_text = "%s • 1 КРУГ" % _config.session_type.to_upper()
			_session_hint_text = ""
			_show_radio("ИНЖЕНЕР %s" % str(_team.get("engineer", "Команды")).to_upper(), "Старт с хода! Покажи чистое время круга.", 4.0, "quali_start")
	else:
		_weather.on_lap_changed(1)
		if _cutscene != null:
			_in_start_cutscene = true
			if _hud_layer != null:
				_hud_layer.visible = false
			_lights_panel.visible = false
			if _countdown_big_label != null:
				_countdown_big_label.visible = false
			_cutscene.play_start_grid(
				_car,
				_track.get_start_transform(0),
				"ГРАН-ПРИ: %s" % str(_track.track_config.get("nation", "ТЕЙВАТ")).to_upper(),
				"Стартовая решётка • %s стартует P%d" % [GameState.player_name, _player_grid_slot + 1],
				_car.camera,
				_track
			)
		else:
			var radio_msg := "Стартуем P%d, %s! Следи за 5 огнями. [P] — пит-стоп, [E] — DRS со 2-го круга." % [_player_grid_slot + 1, GameState.player_name]
			var story_info := _build_story_radio_info()
			var story_hint := str(story_info["text"])
			if story_hint != "":
				radio_msg += " " + story_hint
			_show_radio(
				"ИНЖЕНЕР %s" % str(_team.get("engineer", "Команды")).to_upper(),
				radio_msg,
				5.2 if story_hint != "" else 4.5,
				str(story_info["voice_id"]) if story_hint != "" else "race_start_sp",
				"engineer",
				"race_start_sp"
			)


func _build_story_radio_info() -> Dictionary:
	var flags: Dictionary = GameState.story_flags
	if bool(flags.get("varka_secret_exposed", false)) and _config != null and _config.round_index >= 7:
		return {"text": "Регламент чист — сегодня всё решает только темп.", "voice_id": "story_varka_clean"}
	if bool(flags.get("risky_upgrade", false)):
		return {"text": "Помни: экспериментальный чип ERS даёт лишний рывок на прямых.", "voice_id": "story_risky_ers"}
	if bool(flags.get("obeyed_team_orders", false)):
		return {"text": "После командной работы в Фонтейне пит-уолл полностью доверяет твоей тактике.", "voice_id": "story_fontaine_trust"}
	if bool(flags.get("protested_varka", false)):
		return {"text": "Судьи следят пристально — держи траекторию чисто.", "voice_id": "story_stewards_watch"}
	if bool(flags.get("r1_aggressive", false)):
		return {"text": "Береги переднее крыло на атаке поребриков.", "voice_id": "story_curbs_wing"}
	return {"text": "", "voice_id": ""}


func _build_story_radio_hint() -> String:
	return str(_build_story_radio_info()["text"])


func _exit_tree() -> void:
	if GraphicsSettings.settings_changed.is_connected(_apply_graphics_settings):
		GraphicsSettings.settings_changed.disconnect(_apply_graphics_settings)
	_disconnect_mp_signals()
	AudioManager.stop_all_loops()
	AudioManager.stop_jingle()
	AudioManager.stop_radio_voice()
	AudioManager.set_prank_max_volume(false)


func _apply_graphics_settings() -> void:
	var preset_cfg := GraphicsSettings.get_preset_config()
	_cached_preset_cfg = preset_cfg
	GraphicsSettings.apply_to_scene(_env, _sun, _track, _car.camera if _car != null else null)
	if _env != null:
		_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	if _weather != null:
		_weather.apply_environment_wetness(_env, preset_cfg, _base_fog_density)
		if _track != null:
			_weather.apply_road_wetness(_track)
	_apply_track_color_grade(preset_cfg)
	if _car != null:
		_car.apply_graphics_settings(preset_cfg)
		_enhance_car_particles(preset_cfg)
	if _skidmarks != null:
		_skidmarks.configure(int(preset_cfg.get("skidmark_max_segments", 180)))
	var show_contact := bool(preset_cfg.get("contact_shadows", true))
	for ai: AIDriver in _ai_drivers:
		if ai != null and ai.car_visual != null:
			ai.car_visual.set_contact_shadow_visible(show_contact)
	if _env != null and _env.sky != null and _track != null:
		var cfg_t: Dictionary = _track.track_config
		var use_hdri := bool(preset_cfg.get("use_hdri_sky", true))
		var hdri_tex: Texture2D = AssetResolver.load_hdri_or_null(_config.track_id, str(cfg_t.get("time_of_day", "day"))) if use_hdri else null
		if hdri_tex != null:
			if not (_env.sky.sky_material is PanoramaSkyMaterial):
				var pano_mat := PanoramaSkyMaterial.new()
				pano_mat.panorama = hdri_tex
				_env.sky.sky_material = pano_mat
		elif not (_env.sky.sky_material is ProceduralSkyMaterial):
			var sky_mat := ProceduralSkyMaterial.new()
			sky_mat.sky_top_color = Color.from_string(str(cfg_t.get("sky_top", "#2563EB")), Color(0.15, 0.39, 0.92))
			sky_mat.sky_horizon_color = Color.from_string(str(cfg_t.get("sky_horizon", "#BAE6FD")), Color(0.73, 0.90, 0.99))
			var sky_gnd := Color.from_string(str(cfg_t.get("sky_ground_color", cfg_t.get("ground_color", "#3F6212"))), Color(0.25, 0.38, 0.07))
			sky_mat.ground_horizon_color = sky_gnd
			sky_mat.ground_bottom_color = sky_gnd.darkened(0.35)
			sky_mat.sun_angle_max = 8.0
			sky_mat.sun_curve = 0.12
			_env.sky.sky_material = sky_mat


func _apply_track_color_grade(preset_cfg: Dictionary) -> void:
	if _env == null or _track == null:
		return
	if not bool(preset_cfg.get("color_grade_enabled", true)):
		_env.adjustment_enabled = false
		_env.adjustment_color_correction = null
		return
	var cg: Dictionary = _track.track_config.get("color_grade", {})
	_env.adjustment_enabled = true
	_env.adjustment_brightness = float(cg.get("brightness", 1.0))
	_env.adjustment_contrast = float(cg.get("contrast", 1.06))
	_env.adjustment_saturation = float(cg.get("saturation", 1.05))
	var tint_strength := clampf(float(cg.get("tint_strength", 0.0)), 0.0, 0.15)
	if tint_strength > 0.001:
		var tint_col := Color.from_string(str(cg.get("tint", "#FFFFFF")), Color.WHITE)
		var grad := Gradient.new()
		grad.set_color(0, Color(0.0, 0.0, 0.0))
		grad.set_color(1, Color.WHITE.lerp(tint_col, tint_strength))
		var gtex := GradientTexture1D.new()
		gtex.width = 64
		gtex.gradient = grad
		_env.adjustment_color_correction = gtex
	else:
		_env.adjustment_color_correction = null


func _get_race_music_path() -> String:
	if _config != null and _config.track_id == "sumeru_desert":
		return "res://assets/audio/music/tamam_full.ogg"
	if _config != null and _config.track_id == "inazuma" and ResourceLoader.exists("res://assets/audio/music/triple_threat.ogg"):
		return "res://assets/audio/music/triple_threat.ogg"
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
		_show_radio("МЕТЕОРОЛОГ / %s" % str(_team.get("engineer", "Инженер")).to_upper(), msg, 5.2, _weather.last_warning_voice_id)
	)
	_weather.rain_state_changed.connect(_on_rain_state_changed)

	# Небо, туман и освещение биома
	var cfg_t: Dictionary = _track.track_config
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	var use_hdri := bool(GraphicsSettings.get_preset_config().get("use_hdri_sky", true))
	var hdri_tex: Texture2D = AssetResolver.load_hdri_or_null(_config.track_id, str(cfg_t.get("time_of_day", "day"))) if use_hdri else null
	if hdri_tex != null:
		var pano_mat := PanoramaSkyMaterial.new()
		pano_mat.panorama = hdri_tex
		sky.sky_material = pano_mat
	else:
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
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.ambient_light_energy = float(cfg_t.get("ambient_energy", 0.72))
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var tod := str(cfg_t.get("time_of_day", "day"))
	_env.tonemap_exposure = 1.05 if (tod in ["night", "dusk", "dawn"]) else 1.00
	_env.adjustment_enabled = true
	_env.adjustment_saturation = 1.05
	_env.adjustment_contrast = 1.06
	_env.glow_enabled = true
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	_env.glow_bloom = 0.06
	_env.glow_intensity = 0.34
	_env.glow_strength = 0.85
	_env.glow_hdr_threshold = 1.35
	_env.glow_hdr_scale = 2.0
	_env.glow_hdr_luminance_cap = 12.0
	_env.set_glow_level(0, 0.0)
	_env.set_glow_level(1, 0.35)
	_env.set_glow_level(2, 0.75)
	_env.set_glow_level(3, 0.55)
	_env.set_glow_level(4, 0.20)
	_env.set_glow_level(5, 0.0)
	_env.set_glow_level(6, 0.0)

	var fog_on := bool(cfg_t.get("fog_enabled", false))
	_base_fog_density = float(cfg_t.get("fog_density", 0.00024)) if fog_on else 0.00022
	_env.fog_enabled = true
	_env.fog_light_color = Color.from_string(str(cfg_t.get("fog_color", cfg_t.get("sky_horizon", "#BAE6FD"))), Color(0.7, 0.8, 0.9))
	_env.fog_density = _base_fog_density
	_env.fog_aerial_perspective = 0.68 if fog_on else 0.72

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
	_car.invincible_car = bool(_config.mp_rules.get("invincible_car", false))
	_car.tire_wear_mult = float(_config.mp_rules.get("tire_wear_mult", 1.0))
	_car.infinite_ers = (str(_config.mp_rules.get("ers_mode", "normal")) == "infinite")
	var start_comp := str(_config.player_strategy.get("start_compound", "medium"))
	if _config.session_type in ["q1", "q2"]:
		start_comp = "soft"
		_config.player_strategy["start_compound"] = "soft"
	_car.tire_system.reset(start_comp)
	if _car.car_visual != null:
		_car.car_visual.set_tire_compound(_car.tire_system.compound)
	_car.tire_system.cliff_reached.connect(func(_c: String) -> void:
		_show_radio("ИНЖЕНЕР %s" % str(_team.get("engineer", "Инженер")).to_upper(), "Шины на клиффе! Держак падает — жми [P] и заезжай в боксы!", 4.5, "tire_cliff")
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
	drop_mat.albedo_color = Color(0.80, 0.90, 1.0, 0.72)
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_mesh.material = drop_mat
	_rain_particles.mesh = drop_mesh
	_rain_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain_particles.position = Vector3(0, 10.0, -4.0)
	_car.add_child(_rain_particles)

	_skidmarks = SkidmarkRibbon.new()
	_skidmarks.name = "SkidmarkRibbon"
	add_child(_skidmarks)

	_setup_biome_particles(str(cfg_t.get("biome", _config.track_id)))

	_cutscene = RaceCutsceneDirector.new()
	_cutscene.name = "RaceCutsceneDirector"
	add_child(_cutscene)
	_cutscene.cutscene_finished.connect(_on_cutscene_finished)

	_apply_graphics_settings()
	if not GraphicsSettings.settings_changed.is_connected(_apply_graphics_settings):
		GraphicsSettings.settings_changed.connect(_apply_graphics_settings)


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
	_biome_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
		var bot_team: Dictionary = SeasonManager.get_upgraded_team_dict(entry["team"] as Dictionary, _config.round_index, bool(entry["teammate"]))
		bot.configure(
			str(entry["driver_id"]),
			str(entry["name"]),
			str(entry["code"]),
			bot_team,
			bool(entry["teammate"]),
			_config.difficulty,
			comp,
			_config.laps
		)
		bot.place_on_grid(slot_idx)
		bot.set_controls_locked(true)
		if not _are_car_collisions_enabled():
			bot.call("_set_collider_enabled", false)
			bot.ghost_mode = true
		bot.lap_completed.connect(_on_ai_lap_completed)
		_ai_drivers.append(bot)
		slot_idx += 1


func _make_code(driver_name: String) -> String:
	var clean := driver_name.strip_edges().to_upper()
	if clean.length() >= 3:
		return clean.substr(0, 3)
	return clean


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "RaceHUD"
	add_child(_hud_layer)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(root)

	_speed_lines = SpeedLinesOverlay.new()
	_speed_lines.name = "SpeedLinesOverlay"
	_speed_lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_speed_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speed_lines.visible = false
	root.add_child(_speed_lines)

	var team_col := Color.from_string(str(_team.get("colors", {}).get("primary", "#D9B465")), TRCTheme.GOLD)

	# TL (верх-лево): объединённая таблица позиций + шапка сессии (круг, время, погода, флаг)
	_timing_tower = F1TimingTower.new()
	_timing_tower.anchor_left = 0.0
	_timing_tower.anchor_top = 0.0
	_timing_tower.anchor_right = 0.0
	_timing_tower.anchor_bottom = 0.0
	_timing_tower.offset_left = 24.0
	_timing_tower.offset_top = 24.0
	_timing_tower.offset_right = 372.0
	root.add_child(_timing_tower)

	# TC (верх-центр): чипы DRS и СЛИПСТРИМ (скрыты в ожидании) + стартовые огни
	_drs_panel = PanelContainer.new()
	_drs_panel.anchor_left = 0.5
	_drs_panel.anchor_right = 0.5
	_drs_panel.anchor_top = 0.0
	_drs_panel.anchor_bottom = 0.0
	_drs_panel.offset_left = -132.0
	_drs_panel.offset_right = 132.0
	_drs_panel.offset_top = 24.0
	_drs_panel.offset_bottom = 64.0
	var drs_sb := TRCTheme.make_broadcast_panel(TRCTheme.DRS_GREEN, 0.18)
	drs_sb.content_margin_left = 18
	drs_sb.content_margin_right = 18
	drs_sb.content_margin_top = 6
	drs_sb.content_margin_bottom = 6
	_drs_panel.add_theme_stylebox_override("panel", drs_sb)
	_drs_panel.visible = false
	root.add_child(_drs_panel)
	_drs_label = Label.new()
	_drs_label.text = "DRS ГОТОВ [E]"
	_drs_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drs_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_drs_label.add_theme_font_size_override("font_size", 16)
	TRCTheme.apply_font(_drs_label, TRCTheme.font_broadcast_display())
	_drs_panel.add_child(_drs_label)

	_slipstream_label = Label.new()
	_slipstream_label.text = "СЛИПСТРИМ"
	_slipstream_label.anchor_left = 0.5
	_slipstream_label.anchor_right = 0.5
	_slipstream_label.anchor_top = 0.0
	_slipstream_label.anchor_bottom = 0.0
	_slipstream_label.offset_left = -100.0
	_slipstream_label.offset_right = 100.0
	_slipstream_label.offset_top = 72.0
	_slipstream_label.offset_bottom = 96.0
	_slipstream_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_slipstream_label.add_theme_font_size_override("font_size", 14)
	_slipstream_label.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(_slipstream_label, TRCTheme.font_broadcast_display())
	_slipstream_label.visible = false
	root.add_child(_slipstream_label)

	_lights_panel = _make_panel(Vector2(320, 74))
	_lights_panel.anchor_left = 0.5
	_lights_panel.anchor_right = 0.5
	_lights_panel.anchor_top = 0.0
	_lights_panel.anchor_bottom = 0.0
	_lights_panel.offset_left = -160.0
	_lights_panel.offset_right = 160.0
	_lights_panel.offset_top = 104.0
	_lights_panel.offset_bottom = 178.0
	root.add_child(_lights_panel)

	_countdown_big_label = Label.new()
	_countdown_big_label.name = "CountdownBigLabel"
	_countdown_big_label.anchor_left = 0.5
	_countdown_big_label.anchor_right = 0.5
	_countdown_big_label.offset_left = -260.0
	_countdown_big_label.offset_right = 260.0
	_countdown_big_label.offset_top = 192.0
	_countdown_big_label.offset_bottom = 316.0
	_countdown_big_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_big_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_countdown_big_label.add_theme_font_size_override("font_size", 96)
	_countdown_big_label.add_theme_color_override("font_color", TRCTheme.TEXT)
	_countdown_big_label.add_theme_color_override("font_outline_color", Color(TRCTheme.INK_900.r, TRCTheme.INK_900.g, TRCTheme.INK_900.b, 0.92))
	_countdown_big_label.add_theme_constant_override("outline_size", 10)
	_countdown_big_label.pivot_offset = Vector2(260.0, 62.0)
	_countdown_big_label.visible = false
	TRCTheme.apply_font(_countdown_big_label, TRCTheme.font_broadcast_display())
	root.add_child(_countdown_big_label)

	var lights_row := HBoxContainer.new()
	lights_row.alignment = BoxContainer.ALIGNMENT_CENTER
	lights_row.add_theme_constant_override("separation", 18)
	_lights_panel.add_child(lights_row)
	for i: int in range(5):
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(36, 36)
		var dot_sb := StyleBoxFlat.new()
		dot_sb.bg_color = TRCTheme.INK_700
		dot_sb.border_color = TRCTheme.GOLD_HAIRLINE
		dot_sb.set_border_width_all(1)
		dot_sb.set_corner_radius_all(999)
		dot.add_theme_stylebox_override("panel", dot_sb)
		dot.set_meta("sb", dot_sb)
		lights_row.add_child(dot)
		_light_dots.append(dot)

	_mp_status_label = Label.new()
	_mp_status_label.anchor_left = 0.5
	_mp_status_label.anchor_right = 0.5
	_mp_status_label.offset_left = -300.0
	_mp_status_label.offset_right = 300.0
	_mp_status_label.offset_top = 190.0
	_mp_status_label.offset_bottom = 224.0
	_mp_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mp_status_label.add_theme_font_size_override("font_size", 18)
	_mp_status_label.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	_mp_status_label.visible = false
	root.add_child(_mp_status_label)

	# TR (верх-право): Миникарта и под ней тост тим-радио
	_minimap_widget = MinimapWidget.new()
	_minimap_widget.anchor_left = 1.0
	_minimap_widget.anchor_right = 1.0
	_minimap_widget.anchor_top = 0.0
	_minimap_widget.anchor_bottom = 0.0
	_minimap_widget.offset_left = -260.0
	_minimap_widget.offset_right = -24.0
	_minimap_widget.offset_top = 24.0
	_minimap_widget.offset_bottom = 234.0
	root.add_child(_minimap_widget)
	_minimap_widget.setup_from_track(_track)

	_radio_panel = PanelContainer.new()
	_radio_panel.anchor_left = 1.0
	_radio_panel.anchor_right = 1.0
	_radio_panel.anchor_top = 0.0
	_radio_panel.anchor_bottom = 0.0
	_radio_panel.offset_left = -364.0
	_radio_panel.offset_right = -24.0
	_radio_panel.offset_top = 246.0
	_radio_panel.offset_bottom = 356.0
	_radio_panel.add_theme_stylebox_override("panel", TRCTheme.make_broadcast_panel(team_col, 0.0))
	_radio_panel.visible = false
	root.add_child(_radio_panel)

	var r_box := VBoxContainer.new()
	r_box.add_theme_constant_override("separation", 5)
	_radio_panel.add_child(r_box)

	_radio_sender_lbl = Label.new()
	_radio_sender_lbl.add_theme_font_size_override("font_size", 14)
	_radio_sender_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(_radio_sender_lbl, TRCTheme.font_ui_bold())
	r_box.add_child(_radio_sender_lbl)

	_radio_text_lbl = Label.new()
	_radio_text_lbl.add_theme_font_size_override("font_size", 15)
	_radio_text_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
	_radio_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r_box.add_child(_radio_text_lbl)

	# BC (низ-центр): 5-плиточное пит-меню (появляется только при запросе пит-стопа)
	_pit_panel = PanelContainer.new()
	_pit_panel.anchor_left = 0.5
	_pit_panel.anchor_right = 0.5
	_pit_panel.anchor_top = 1.0
	_pit_panel.anchor_bottom = 1.0
	_pit_panel.offset_left = -280.0
	_pit_panel.offset_right = 280.0
	_pit_panel.offset_top = -148.0
	_pit_panel.offset_bottom = -24.0
	_pit_panel.add_theme_stylebox_override("panel", TRCTheme.make_broadcast_panel(TRCTheme.FLAG_YELLOW, 0.0))
	_pit_panel.visible = false
	root.add_child(_pit_panel)

	var pit_box := VBoxContainer.new()
	pit_box.add_theme_constant_override("separation", 8)
	_pit_panel.add_child(pit_box)

	_pit_status_lbl = Label.new()
	_pit_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pit_status_lbl.add_theme_font_size_override("font_size", 14)
	_pit_status_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(_pit_status_lbl, TRCTheme.font_ui_bold())
	pit_box.add_child(_pit_status_lbl)

	var pit_tiles := HBoxContainer.new()
	pit_tiles.alignment = BoxContainer.ALIGNMENT_CENTER
	pit_tiles.add_theme_constant_override("separation", 8)
	pit_box.add_child(pit_tiles)

	for ptile: Array in [
		["1", "S", "Soft", TRCTheme.TIRE_SOFT],
		["2", "M", "Med", TRCTheme.TIRE_MEDIUM],
		["3", "H", "Hard", TRCTheme.TIRE_HARD],
		["4", "I", "Inter", TRCTheme.TIRE_INTER],
		["5", "+", "Ремонт", TRCTheme.GOLD_BRIGHT],
	]:
		var tile := PanelContainer.new()
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tsb := StyleBoxFlat.new()
		tsb.bg_color = TRCTheme.INK_700
		tsb.border_color = ptile[3] as Color
		tsb.set_border_width_all(1)
		tsb.set_corner_radius_all(4)
		tsb.content_margin_left = 8
		tsb.content_margin_right = 8
		tsb.content_margin_top = 4
		tsb.content_margin_bottom = 4
		tile.add_theme_stylebox_override("panel", tsb)
		var tv := VBoxContainer.new()
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		tv.add_theme_constant_override("separation", 0)
		tile.add_child(tv)
		var k_lbl := Label.new()
		k_lbl.text = "[%s] %s" % [str(ptile[0]), str(ptile[1])]
		k_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		k_lbl.add_theme_font_size_override("font_size", 14)
		k_lbl.add_theme_color_override("font_color", ptile[3] as Color)
		TRCTheme.apply_font(k_lbl, TRCTheme.font_mono_bold())
		tv.add_child(k_lbl)
		var n_lbl := Label.new()
		n_lbl.text = str(ptile[2])
		n_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n_lbl.add_theme_font_size_override("font_size", 12)
		n_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
		tv.add_child(n_lbl)
		pit_tiles.add_child(tile)

	# Центр экрана: прогресс пит-стопа
	_pit_progress_panel = _make_panel(Vector2(420, 92))
	_pit_progress_panel.anchor_left = 0.5
	_pit_progress_panel.anchor_right = 0.5
	_pit_progress_panel.anchor_top = 0.5
	_pit_progress_panel.anchor_bottom = 0.5
	_pit_progress_panel.offset_left = -210.0
	_pit_progress_panel.offset_right = 210.0
	_pit_progress_panel.offset_top = -46.0
	_pit_progress_panel.offset_bottom = 46.0
	_pit_progress_panel.visible = false
	root.add_child(_pit_progress_panel)
	var pp_box := VBoxContainer.new()
	pp_box.add_theme_constant_override("separation", 8)
	_pit_progress_panel.add_child(pp_box)
	var pp_lbl := Label.new()
	pp_lbl.text = "ПИТ-СТОП: СМЕНА ШИН И ОБСЛУЖИВАНИЕ..."
	pp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pp_lbl.add_theme_font_size_override("font_size", 14)
	pp_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(pp_lbl, TRCTheme.font_ui_bold())
	pp_box.add_child(pp_lbl)
	_pit_progress_bar = ProgressBar.new()
	_pit_progress_bar.max_value = 100.0
	_pit_progress_bar.custom_minimum_size = Vector2(0, 22)
	_pit_progress_bar.add_theme_stylebox_override("background", TRCTheme.make_progress_bg(2))
	_pit_progress_bar.add_theme_stylebox_override("fill", TRCTheme.make_progress_fill(TRCTheme.GOLD, 2))
	pp_box.add_child(_pit_progress_bar)

	# BR (низ-право): компактная схема повреждений рядом с единым кластером пилота
	_telemetry_widget = CarTelemetryWidget.new()
	_telemetry_widget.anchor_left = 1.0
	_telemetry_widget.anchor_right = 1.0
	_telemetry_widget.anchor_top = 1.0
	_telemetry_widget.anchor_bottom = 1.0
	_telemetry_widget.offset_left = -250.0
	_telemetry_widget.offset_right = -24.0
	_telemetry_widget.offset_top = -396.0
	_telemetry_widget.offset_bottom = -172.0
	root.add_child(_telemetry_widget)
	_telemetry_widget.bind_damage_system(_car.damage_system)

	# Единый кластер пилота (BR): скорость 72 px, передача 48 px, RPM >= 8 px, ТОРМ / ГАЗ / ERS, камера
	_driver_cluster = PanelContainer.new()
	_driver_cluster.anchor_left = 1.0
	_driver_cluster.anchor_right = 1.0
	_driver_cluster.anchor_top = 1.0
	_driver_cluster.anchor_bottom = 1.0
	_driver_cluster.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_driver_cluster.offset_left = -492.0
	_driver_cluster.offset_right = -24.0
	_driver_cluster.offset_top = -160.0
	_driver_cluster.offset_bottom = -24.0
	var dc_sb := TRCTheme.make_broadcast_panel(team_col, 0.14)
	dc_sb.content_margin_left = 18
	dc_sb.content_margin_right = 18
	dc_sb.content_margin_top = 10
	dc_sb.content_margin_bottom = 10
	_driver_cluster.add_theme_stylebox_override("panel", dc_sb)
	root.add_child(_driver_cluster)

	var d_box := VBoxContainer.new()
	d_box.add_theme_constant_override("separation", 6)
	_driver_cluster.add_child(d_box)

	var rpm_row := HBoxContainer.new()
	rpm_row.add_theme_constant_override("separation", 4)
	d_box.add_child(rpm_row)
	for i: int in range(12):
		var led := ColorRect.new()
		led.custom_minimum_size = Vector2(0, 8)
		led.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		led.color = TRCTheme.INK_700
		rpm_row.add_child(led)
		_rpm_leds.append(led)

	var main_row := HBoxContainer.new()
	main_row.add_theme_constant_override("separation", 14)
	main_row.alignment = BoxContainer.ALIGNMENT_CENTER
	d_box.add_child(main_row)

	# Передача (48 px) в скошенной ячейке
	var gear_panel := PanelContainer.new()
	var g_sb := StyleBoxFlat.new()
	g_sb.bg_color = TRCTheme.INK_700
	g_sb.border_color = TRCTheme.GOLD
	g_sb.set_border_width_all(1)
	g_sb.set_corner_radius_all(2)
	g_sb.content_margin_left = 12
	g_sb.content_margin_right = 12
	g_sb.content_margin_top = 2
	g_sb.content_margin_bottom = 2
	gear_panel.add_theme_stylebox_override("panel", g_sb)
	main_row.add_child(gear_panel)

	_gear_label = Label.new()
	_gear_label.text = "N"
	_gear_label.custom_minimum_size = Vector2(40, 0)
	_gear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gear_label.add_theme_font_size_override("font_size", 48)
	_gear_label.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(_gear_label, TRCTheme.font_broadcast_display())
	gear_panel.add_child(_gear_label)

	# Скорость (72 px) + км/ч
	var speed_box := HBoxContainer.new()
	speed_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speed_box.add_theme_constant_override("separation", 6)
	speed_box.alignment = BoxContainer.ALIGNMENT_END
	main_row.add_child(speed_box)

	_speed_label = Label.new()
	_speed_label.text = "000"
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_label.add_theme_font_size_override("font_size", 68)
	_speed_label.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(_speed_label, TRCTheme.font_broadcast_display())
	speed_box.add_child(_speed_label)

	var kmh_lbl := Label.new()
	kmh_lbl.text = "км/ч"
	kmh_lbl.size_flags_vertical = Control.SIZE_SHRINK_END
	kmh_lbl.add_theme_font_size_override("font_size", 14)
	kmh_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	TRCTheme.apply_font(kmh_lbl, TRCTheme.font_ui_bold())
	speed_box.add_child(kmh_lbl)

	# Нижняя полоса педалей, ERS и камеры
	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 8)
	d_box.add_child(bar_row)

	var brk_lbl := Label.new()
	brk_lbl.text = "ТОРМ"
	brk_lbl.add_theme_font_size_override("font_size", 12)
	brk_lbl.add_theme_color_override("font_color", TRCTheme.F1_RED)
	TRCTheme.apply_font(brk_lbl, TRCTheme.font_ui_bold())
	bar_row.add_child(brk_lbl)

	_brake_bar = ProgressBar.new()
	_brake_bar.max_value = 1.0
	_brake_bar.show_percentage = false
	_brake_bar.custom_minimum_size = Vector2(46, 8)
	_brake_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_brake_bar.add_theme_stylebox_override("background", TRCTheme.make_progress_bg(2))
	_brake_bar.add_theme_stylebox_override("fill", TRCTheme.make_progress_fill(TRCTheme.F1_RED, 2))
	bar_row.add_child(_brake_bar)

	var thr_lbl := Label.new()
	thr_lbl.text = "ГАЗ"
	thr_lbl.add_theme_font_size_override("font_size", 12)
	thr_lbl.add_theme_color_override("font_color", TRCTheme.FLAG_GREEN)
	TRCTheme.apply_font(thr_lbl, TRCTheme.font_ui_bold())
	bar_row.add_child(thr_lbl)

	_throttle_bar = ProgressBar.new()
	_throttle_bar.max_value = 1.0
	_throttle_bar.show_percentage = false
	_throttle_bar.custom_minimum_size = Vector2(46, 8)
	_throttle_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_throttle_bar.add_theme_stylebox_override("background", TRCTheme.make_progress_bg(2))
	_throttle_bar.add_theme_stylebox_override("fill", TRCTheme.make_progress_fill(TRCTheme.FLAG_GREEN, 2))
	bar_row.add_child(_throttle_bar)

	_ers_mode_lbl = Label.new()
	_ers_mode_lbl.text = "ERS"
	_ers_mode_lbl.add_theme_font_size_override("font_size", 12)
	_ers_mode_lbl.add_theme_color_override("font_color", TRCTheme.HYDRO)
	TRCTheme.apply_font(_ers_mode_lbl, TRCTheme.font_mono_bold())
	bar_row.add_child(_ers_mode_lbl)

	_ers_bar = ProgressBar.new()
	_ers_bar.max_value = 100.0
	_ers_bar.show_percentage = false
	_ers_bar.custom_minimum_size = Vector2(52, 8)
	_ers_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ers_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_ers_bar.add_theme_stylebox_override("background", TRCTheme.make_progress_bg(2))
	_ers_bar.add_theme_stylebox_override("fill", TRCTheme.make_progress_fill(TRCTheme.HYDRO, 2))
	bar_row.add_child(_ers_bar)

	_cam_label = Label.new()
	_cam_label.text = "[C] сзади · [Q] назад"
	_cam_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cam_label.add_theme_font_size_override("font_size", 12)
	_cam_label.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	TRCTheme.apply_font(_cam_label, TRCTheme.font_ui_semibold())
	bar_row.add_child(_cam_label)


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

	TRCTheme.create_modal_backdrop(_pause_overlay, 0.62)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(center)

	var is_practice := (not _is_mp) and (_config.session_type == "practice")
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 0)
	panel.add_theme_stylebox_override("panel", TRCTheme.make_paddock_panel(false, 6))
	TRCTheme.attach_paddock_ornament(panel)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 11)
	panel.add_child(box)

	var title := Label.new()
	title.text = "Онлайн-пауза" if _is_mp else ("Пауза практики" if is_practice else "Пауза заезда")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(title, TRCTheme.font_paddock_display())
	box.add_child(title)
	box.add_child(TRCTheme.make_divider())

	var resume_btn := _make_pause_btn("Продолжить практику" if is_practice else "Продолжить гонку", true, "play")
	resume_btn.pressed.connect(_toggle_pause)
	box.add_child(resume_btn)

	if is_practice:
		_practice_finish_btn = _make_pause_btn("Завершить практику", false, "flag")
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

	if not _is_mp and OS.is_debug_build():
		_rain_test_btn = _make_pause_btn("Тест: Вызвать дождь шамачурлов", false, "cloud-rain")
		_rain_test_btn.pressed.connect(func() -> void:
			_weather.force_rain(not _weather.is_raining)
			_rain_test_btn.text = "Тест: Остановить дождь" if _weather.is_raining else "Тест: Вызвать дождь шамачурлов"
		)
		box.add_child(_rain_test_btn)

	_casual_check = CheckButton.new()
	_casual_check.text = "Казуал-режим (Авто DRS + Авто ERS)"
	_casual_check.add_theme_font_size_override("font_size", 15)
	_casual_check.button_pressed = _car.assist_casual_mode
	_casual_check.toggled.connect(func(on: bool) -> void:
		GameState.assists["casual_mode"] = on
		_car.apply_assists_dict(GameState.assists)
		SaveManager.save_settings()
	)
	box.add_child(_casual_check)

	_tc_check = CheckButton.new()
	_tc_check.text = "Трекшн-контроль (TC)"
	_tc_check.add_theme_font_size_override("font_size", 15)
	_tc_check.button_pressed = _car.assist_tc
	_tc_check.toggled.connect(func(on: bool) -> void:
		_car.assist_tc = on
		GameState.assists["tc"] = on
		SaveManager.save_settings()
	)
	box.add_child(_tc_check)

	_abs_check = CheckButton.new()
	_abs_check.text = "Антиблокировка тормозов (ABS)"
	_abs_check.add_theme_font_size_override("font_size", 15)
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
	elif _config.session_type == "tutorial":
		var skip_tut_btn := _make_pause_btn("Пропустить обучение (к Мондштадту)", false, "arrow-right")
		skip_tut_btn.pressed.connect(_finish_tutorial_and_continue)
		box.add_child(skip_tut_btn)
	elif not _is_mp:
		var free_lbl := "Переиграть (1-я бесплатно)" if GameState.has_free_replay(_config.track_id, _config.session_type) else "Переиграть за шоколадку"
		var choc_btn := _make_pause_btn(free_lbl, false, "sparkles")
		choc_btn.pressed.connect(_on_replay_for_chocolate)
		box.add_child(choc_btn)

	_chocolate_toast = Label.new()
	_chocolate_toast.text = ""
	_chocolate_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chocolate_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chocolate_toast.add_theme_font_size_override("font_size", 14)
	_chocolate_toast.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	box.add_child(_chocolate_toast)

	if _is_mp:
		var lobby_btn := _make_pause_btn("Вернуться в лобби", false, "users")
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
	TRCTheme.style_button(btn, "primary" if highlight else "secondary", 16, icon_name)
	return btn


func _make_panel(min_sz: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = min_sz
	panel.add_theme_stylebox_override("panel", TRCTheme.make_broadcast_panel(Color.TRANSPARENT, 0.0))
	return panel


func _is_chat_typing() -> bool:
	return _mp_chat_widget != null and is_instance_valid(_mp_chat_widget) and bool(_mp_chat_widget.call("is_typing"))


func _build_mp_chat() -> void:
	var chat_script: GDScript = load("res://scripts/ui/MultiplayerChatWidget.gd")
	if chat_script == null:
		return
	_mp_chat_layer = CanvasLayer.new()
	_mp_chat_layer.name = "MPChatLayer"
	_mp_chat_layer.layer = 42
	add_child(_mp_chat_layer)

	_mp_chat_widget = chat_script.new()
	_mp_chat_widget.set("mode", "race")
	_mp_chat_widget.set("roster_fallback", _config.multiplayer_roster.duplicate(true))
	_mp_chat_widget.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mp_chat_widget.connect("typing_state_changed", _on_chat_typing_changed)
	_mp_chat_layer.add_child(_mp_chat_widget)


func _on_chat_typing_changed(typing: bool) -> void:
	if _car != null:
		_car.input_blocked_by_ui = typing


func _count_mp_prank_targets() -> int:
	if not _is_mp or _config == null:
		return 0
	var count := 0
	for entry_v: Variant in _config.multiplayer_roster:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v
		if bool(entry.get("is_bot", true)):
			continue
		var nm := str(entry.get("name", ""))
		var pid := int(entry.get("peer_id", 0))
		if NetworkManager.is_bandasha_active_for(nm, pid) or MultiplayerPrank.is_target_name(nm, NetworkManager.bandasha_extra_nicks):
			count += 1
	return count


func _play_prank_shocked_burst(times: int) -> void:
	if times <= 0:
		return
	for i: int in range(times):
		if i == 0:
			AudioManager.play_sfx("res://assets/audio/sfx/prank_shocked.wav", 2.0)
		elif is_inside_tree():
			get_tree().create_timer(0.55 * float(i)).timeout.connect(func() -> void:
				if is_inside_tree():
					AudioManager.play_sfx("res://assets/audio/sfx/prank_shocked.wav", 2.0)
			)


func _sync_mp_prank_shocked_sfx() -> void:
	var target_count := _count_mp_prank_targets()
	if target_count > _mp_prank_shocked_played_count:
		var delta_count := target_count - _mp_prank_shocked_played_count
		_mp_prank_shocked_played_count = target_count
		_play_prank_shocked_burst(delta_count)


func _check_mp_prank_trigger() -> bool:
	if not _is_mp or _car == null:
		return false
	_sync_mp_prank_shocked_sfx()
	var active := NetworkManager.is_bandasha_active_for(_mp_local_display_name, NetworkManager.my_peer_id)
	if not active:
		active = MultiplayerPrank.is_target_name(_mp_local_display_name, NetworkManager.bandasha_extra_nicks)
	if active:
		_activate_mp_prank()
		return true
	return false


func _activate_mp_prank() -> void:
	if not _is_mp or _car == null:
		return
	if not _mp_prank_active:
		_mp_prank_active = true
		_car.prank_visual_reversed = true
		_car.prank_invert_controls = true
		_car.apply_mp_prank_sabotage()
		_send_local_mp_state()
		AudioManager.set_prank_max_volume(true)
		AudioManager.play_music("res://assets/audio/music/prank_truba_upala.ogg")
		_show_radio("СТЮАРД НЁВИЛЛЕТ", "Ой! Кажется, у %s сегодня особенный сетап... Удачи!" % _mp_local_display_name, 4.5, "steward_mp_prank", "steward")


func _on_mp_bandasha_changed() -> void:
	if _is_mp and _race_started and not _race_finished:
		_check_mp_prank_trigger()


func _input(event: InputEvent) -> void:
	if _is_mp and _mp_chat_widget != null and is_instance_valid(_mp_chat_widget):
		if event is InputEventKey and event.pressed and not event.echo:
			var ke := event as InputEventKey
			if _is_chat_typing():
				if ke.keycode == KEY_ESCAPE:
					_mp_chat_widget.call("release_input_focus")
					get_viewport().set_input_as_handled()
				return
			if ke.keycode == KEY_T and not _mp_paused and not _in_start_cutscene:
				_mp_chat_widget.call("focus_input")
				get_viewport().set_input_as_handled()
				return

	if not _is_chat_typing() and _pause_overlay != null and _pause_overlay.visible and event.is_action_pressed("ui_cancel"):
		if SceneRouter.menu_nav == null or SceneRouter.menu_nav.get_active_scope_count() <= 1:
			_toggle_pause()
			get_viewport().set_input_as_handled()
			return

	if not _spectating:
		return
	if _finish_overlay != null and _finish_overlay.visible:
		return
	if _is_chat_typing():
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_spectate_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_spectate_dist = clampf(_spectate_dist - 0.8, 3.8, 18.0)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_spectate_dist = clampf(_spectate_dist + 0.8, 3.8, 18.0)
	elif event is InputEventMouseMotion and _spectate_dragging:
		var mm := event as InputEventMouseMotion
		_spectate_yaw -= mm.relative.x * 0.0065
		_spectate_pitch = clampf(_spectate_pitch + mm.relative.y * 0.0055, 0.06, 1.15)
	elif event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_Q or ke.keycode == KEY_LEFT:
			_cycle_spectate_target(-1)
		elif ke.keycode == KEY_E or ke.keycode == KEY_RIGHT:
			_cycle_spectate_target(1)
		elif ke.keycode == KEY_C:
			_cycle_spectate_camera_mode()


func _process(delta: float) -> void:
	if _tutorial_overlay != null and _tutorial_overlay.is_showing_step():
		return
	if not _is_chat_typing() and Input.is_action_just_pressed("pause_toggle") and not _chocolate_restarting and (not _race_finished or (_spectating and _is_mp)):
		_toggle_pause()

	if get_tree().paused:
		return

	if _tutorial_overlay != null and not _race_finished:
		_tutorial_overlay.check_progress(maxf(0.0, _prev_progress), delta)

	if _spectating:
		_total_race_time += delta
		_refresh_spectate_targets()
		_update_spectator_camera(delta)
		_tower_refresh_timer -= delta
		if _tower_refresh_timer <= 0.0:
			_tower_refresh_timer = 0.2
			_refresh_timing_tower()
			_update_spectator_hud()
		if _is_mp:
			_step_multiplayer_proxies(delta)
			_mp_state_send_timer -= delta
			if _mp_state_send_timer <= 0.0:
				_mp_state_send_timer = 0.20
				_send_local_mp_state()
			if NetworkManager.is_host or not NetworkManager.is_online:
				_mp_bots_send_timer -= delta
				if _mp_bots_send_timer <= 0.0:
					_mp_bots_send_timer = 0.066
					NetworkManager.send_bots_snapshot(_ai_drivers)
		else:
			if _all_ai_finished():
				if _spectate_auto_finish_timer < 0.0:
					_spectate_auto_finish_timer = 1.4
				else:
					_spectate_auto_finish_timer -= delta
					if _spectate_auto_finish_timer <= 0.0:
						_finalize_story_race_results()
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

	if _mp_prank_pending_timer > 0.0:
		_mp_prank_pending_timer -= delta
		if _mp_prank_pending_timer <= 0.0:
			_mp_prank_pending_timer = -1.0
			_check_mp_prank_trigger()

	if _mp_prank_active and _car != null:
		if _car.tire_system.get_min_wear() > 2.0:
			_car.apply_mp_prank_sabotage()
		elif _car.damage_system.get_hp("suspension") > 0.1:
			_car.apply_mp_prank_sabotage()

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

	if not _is_chat_typing() and Input.is_action_just_pressed("reset_car"):
		_reset_car_on_track()

	if not _is_chat_typing():
		_handle_pit_input()

	_total_race_time += delta
	_lap_time += delta

	# Погода и визуальный дождь
	_weather.update_weather(delta)
	_car.track_wetness = _weather.track_wetness
	_weather.apply_road_wetness(_track)
	if _cached_preset_cfg.is_empty():
		_cached_preset_cfg = GraphicsSettings.get_preset_config()
	_weather.apply_environment_wetness(_env, _cached_preset_cfg, _base_fog_density)
	var wet_light := _weather.is_raining or _weather.track_wetness > 0.15
	if wet_light != _last_rain_light_on:
		_last_rain_light_on = wet_light
		_sync_all_rain_lights(wet_light)
	if _skidmarks != null and _car != null and not _car.in_pit_stop and not _race_finished:
		_skidmarks.update_from_car(
			_car.global_transform,
			_car.speed_kmh,
			_car.track_lat_vel,
			_car.brake_val,
			_car.assist_abs,
			_car.current_surface,
			_weather.track_wetness
		)
	_update_camera_juice(delta)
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
			_mp_state_send_timer = 0.033 # ~30 Hz
			_send_local_mp_state()
		if NetworkManager.is_host or not NetworkManager.is_online:
			_mp_bots_send_timer -= delta
			if _mp_bots_send_timer <= 0.0:
				_mp_bots_send_timer = 0.05 # 20 Hz
				NetworkManager.send_bots_snapshot(_ai_drivers)

	_tower_refresh_timer -= delta
	if _tower_refresh_timer <= 0.0:
		_tower_refresh_timer = 0.2
		_refresh_timing_tower()


func _physics_process(delta: float) -> void:
	if get_tree().paused or not _race_started or _car == null or _track == null:
		return
	if _race_finished and not _spectating:
		return

	# ИИ-соперники шагают в одном физическом тике с болидом игрока (60 Hz + physics interpolation)
	var player_state := {
		"vel": _car.velocity,
		"speed": _car.velocity.length(),
		"team_id": _config.player_team_id,
		"finished": _race_finished,
		"in_pit_stop": _car.in_pit_stop or _race_finished,
		"on_pit_lane": (not _race_finished) and _track.is_on_pit_lane(_car.global_position),
		"progress": _track.get_progress_at(_car.global_position),
		"lane_offset": _track.get_lateral_offset_at(_car.global_position),
	}
	if not _is_mp or NetworkManager.is_host or not NetworkManager.is_online:
		var cols_on := _are_car_collisions_enabled()
		for bot: AIDriver in _ai_drivers:
			bot.step_ai(delta, _weather.track_wetness, _weather.is_raining, _car.global_position, _ai_drivers, player_state)
		if cols_on:
			var bot_incidents := AIDriver.resolve_bot_overlaps(_ai_drivers, _track)
			for inc: Dictionary in bot_incidents:
				var pen_add := int(inc.get("penalty_added", 0))
				if pen_add > 0:
					var c_bot := inc.get("culprit") as AIDriver
					if c_bot != null:
						AudioManager.play_sfx("res://assets/audio/sfx/penalty_gavel.wav", -3.0)
						_show_radio("СТЮАРД НЁВИЛЛЕТ", "Штраф +%dс для %s (%s): %s." % [pen_add, c_bot.display_name, c_bot.short_code, str(inc.get("reason", ""))], 4.2, "steward_rival_penalty", "steward")
						break
		if not _race_finished and cols_on:
			_check_bot_contact_with_player(player_state)

	if _is_mp and not _race_finished and _are_car_collisions_enabled():
		_check_remote_player_contacts()

	if not _race_finished and _player_lap >= 1 and not _car.in_pit_stop and not bool(player_state["on_pit_lane"]):
		DrivatarSystem.record_sample(_drivatar_rec, float(player_state["progress"]), float(player_state["lane_offset"]), float(player_state["speed"]), _car.brake_val)

	_update_opponent_3d_audio()


func _update_opponent_3d_audio() -> void:
	if _car == null:
		return
	var max_cars := int(GraphicsSettings.get_preset_config().get("max_3d_audio_cars", 6))
	var candidates: Array[Dictionary] = []
	var player_pos := _car.global_position
	for bot: AIDriver in _ai_drivers:
		if is_instance_valid(bot) and bot.engine_audio_3d != null:
			if bot.finished:
				bot.engine_audio_3d.update_opponent_audio(0.0, false)
				continue
			candidates.append({
				"audio": bot.engine_audio_3d,
				"dist_sq": bot.global_position.distance_squared_to(player_pos),
				"speed": bot.current_speed,
			})
	for rp_v: Variant in _remote_players.values():
		var rp := rp_v as RemoteCarProxy
		if rp != null and is_instance_valid(rp) and rp.engine_audio_3d != null:
			if rp.finished:
				rp.engine_audio_3d.update_opponent_audio(0.0, false)
				continue
			candidates.append({
				"audio": rp.engine_audio_3d,
				"dist_sq": rp.global_position.distance_squared_to(player_pos),
				"speed": rp.current_speed,
			})
	for rb_v: Variant in _remote_bots.values():
		var rb := rb_v as RemoteCarProxy
		if rb != null and is_instance_valid(rb) and rb.engine_audio_3d != null:
			if rb.finished:
				rb.engine_audio_3d.update_opponent_audio(0.0, false)
				continue
			candidates.append({
				"audio": rb.engine_audio_3d,
				"dist_sq": rb.global_position.distance_squared_to(player_pos),
				"speed": rb.current_speed,
			})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist_sq"]) < float(b["dist_sq"])
	)
	for i: int in range(candidates.size()):
		var c: Dictionary = candidates[i]
		var audio := c["audio"] as OpponentEngineAudio3D
		if i < max_cars:
			audio.update_opponent_audio(float(c["speed"]), true)
		else:
			audio.update_opponent_audio(0.0, false)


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
			sb.bg_color = TRCTheme.F1_RED if i < clamped else TRCTheme.INK_700
			sb.border_color = TRCTheme.TEXT if i < clamped else TRCTheme.GOLD_HAIRLINE
	_track.set_start_lights(clamped, false)
	if _countdown_big_label != null and clamped >= 1 and clamped <= 5:
		var num_left := 6 - clamped
		_countdown_big_label.text = str(num_left)
		_countdown_big_label.add_theme_color_override("font_color", TRCTheme.F1_RED if clamped == 5 else TRCTheme.TEXT)
		_countdown_big_label.visible = true
		_countdown_big_label.modulate.a = 1.0
		_countdown_big_label.scale = Vector2(1.28, 1.28)
		var tw := create_tween()
		tw.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tw.tween_property(_countdown_big_label, "scale", Vector2.ONE, 0.24)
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
			sb.bg_color = TRCTheme.FLAG_GREEN
			sb.border_color = TRCTheme.DRS_GREEN
	if _countdown_big_label != null:
		_countdown_big_label.text = "СТАРТ!"
		_countdown_big_label.add_theme_color_override("font_color", TRCTheme.FLAG_GREEN)
		_countdown_big_label.visible = true
		_countdown_big_label.modulate.a = 1.0
		_countdown_big_label.scale = Vector2(1.32, 1.32)
		var go_tw := create_tween()
		go_tw.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		go_tw.tween_property(_countdown_big_label, "scale", Vector2.ONE, 0.22)
		go_tw.tween_interval(0.35)
		go_tw.tween_property(_countdown_big_label, "modulate:a", 0.0, 0.35)
		go_tw.tween_callback(func() -> void:
			if is_instance_valid(_countdown_big_label):
				_countdown_big_label.visible = false
		)
	AudioManager.play_sfx("res://assets/audio/sfx/start_go.wav")
	AudioManager.play_music(_get_race_music_path())
	if not _mp_paused:
		_car.set_controls_locked(false)
	for bot: AIDriver in _ai_drivers:
		bot.set_controls_locked(false)
	if _is_mp:
		_mp_prank_pending_timer = 0.35
	_lap_label_text = "КРУГ 1 / %d" % _config.laps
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
			_show_radio("ПИТ-УОЛЛ", "Боксы готовы! Выбери шины [1..4] и сверни направо под арку PIT IN.", 3.8, "pit_ready")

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
		var pad_up := false
		var pad_down := false
		for jid: int in Input.get_connected_joypads():
			if Input.is_joy_button_pressed(jid, JOY_BUTTON_DPAD_UP):
				pad_up = true
			if Input.is_joy_button_pressed(jid, JOY_BUTTON_DPAD_DOWN):
				pad_down = true
		if pad_up and not _pit_pad_up_was_down:
			var comps: Array[String] = ["soft", "medium", "hard", "inter"]
			var c_idx := comps.find(_pit_target_compound)
			_pit_target_compound = comps[wrapi(c_idx + 1, 0, comps.size())]
			_update_pit_panel_text()
		if pad_down and not _pit_pad_down_was_down:
			_pit_repair_all = not _pit_repair_all
			_update_pit_panel_text()
		_pit_pad_up_was_down = pad_up
		_pit_pad_down_was_down = pad_down
	else:
		_pit_key5_was_down = false
		_pit_pad_up_was_down = false
		_pit_pad_down_was_down = false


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
			if _mp_prank_active:
				_car.apply_mp_prank_sabotage()
			_pit_stops_count += 1
			AudioManager.play_sfx("res://assets/audio/sfx/pit_jack_release.wav", -2.0)
			if _cutscene != null:
				_cutscene.stop_cutscene(false)
			if _mp_prank_active:
				AudioManager.play_sfx("res://assets/audio/sfx/prank_shocked.wav", 2.0)
				_show_radio("ПИТ-УОЛЛ", "Эмм... кажется, механики всё ещё не смогли это починить!", 3.8, "pit_prank_fail")
			elif did_repair:
				_show_radio("ПИТ-УОЛЛ", "Полный ремонт болида завершён! Новые %s на трассе." % _pit_target_compound.to_upper(), 3.4, "pit_repair_done")
			else:
				_show_radio("ПИТ-УОЛЛ", "Готово, выезжай через PIT EXIT! Новые %s на трассе." % _pit_target_compound.to_upper(), 3.4, "pit_done")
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
			_drivatar_rec = DrivatarSystem.create_lap_recorder(_config.track_id, GameState.player_name, _car.tire_system.compound, _weather.track_wetness)
			_lap_label_text = "ПРАКТИКА • КРУГ 1 (∞)" if _config.session_type == "practice" else ("КРУГ 1 / %d" % _config.laps)
		elif _passed_s1 and _passed_s2:
			var is_new_best := _best_lap <= 0.0 or _lap_time < _best_lap
			if is_new_best:
				_best_lap = _lap_time
				if DisplayServer.get_name() != "headless" and not _drivatar_rec.is_empty():
					var drv_prof := DrivatarSystem.build_profile_dict(_drivatar_rec, _lap_time)
					if not drv_prof.is_empty():
						DrivatarSystem.save_profile(drv_prof)
			_drivatar_rec = DrivatarSystem.create_lap_recorder(_config.track_id, GameState.player_name, _car.tire_system.compound, _weather.track_wetness)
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
				_lap_label_text = "ПРАКТИКА • КРУГ %d (∞)" % _player_lap
				if is_new_best:
					var targets := SeasonManager.get_practice_targets()
					var medal_hint := "Золото!" if _best_lap <= float(targets["gold"]) else ("Серебро!" if _best_lap <= float(targets["silver"]) else "Бронза (гони быстрее!)")
					_show_radio("ИНЖЕНЕР %s" % str(_team.get("engineer", "Команды")).to_upper(), "Новый лучший круг: %s (%s) — катай ещё или жми [ESC] для зачёта!" % [_format_time(_best_lap), medal_hint], 4.2, "practice_pb")
				_player_total_progress = float(_player_lap - 1) + prog
				_prev_progress = prog
				return
			if _player_lap > _config.laps:
				if _config.session_type != "race":
					_finish_solo_session(_best_lap)
				else:
					_finish_race()
				return
			_lap_label_text = "КРУГ %d / %d" % [_player_lap, _config.laps]
			if not _is_mp:
				_weather.on_lap_changed(_player_lap)
			elif NetworkManager.is_host or not NetworkManager.is_online:
				if _player_lap > _mp_max_leader_lap:
					_mp_max_leader_lap = _player_lap
					_weather.on_lap_changed(_mp_max_leader_lap)
			if _player_lap == 2:
				_show_radio("ПИТ-УОЛЛ", "DRS активирован! Используй [E] в зелёных зонах в пределах 1.5с за соперником.", 4.0, "drs_enabled")
			elif (
				_is_two_compound_rule_active()
				and (_player_lap == _config.laps - 1 or (_config.laps == 3 and _player_lap == _config.laps))
				and TireSystem.is_two_compound_rule_violated(_car.tire_system.compounds_used, true, _config.laps)
			):
				_show_radio("ИНЖЕНЕР %s" % str(_team.get("engineer", "Команды")).to_upper(), "Напоминание: правило 2 типов шин! Заезжай в боксы [P] и поставь другой комплект, иначе +30с!", 5.0, "two_compound_warn")

	_player_total_progress = (prog - 1.0) if _player_lap == 0 else (float(_player_lap - 1) + prog)
	_prev_progress = prog


static func is_in_slipstream_wake(
	player_xf: Transform3D,
	rival_xf: Transform3D,
	min_long: float = 3.5,
	max_long: float = 28.0,
	half_width: float = 2.6
) -> bool:
	var p_fwd := -player_xf.basis.z
	p_fwd.y = 0.0
	var r_fwd := -rival_xf.basis.z
	r_fwd.y = 0.0
	if p_fwd.length_squared() < 0.0001 or r_fwd.length_squared() < 0.0001:
		return false
	p_fwd = p_fwd.normalized()
	r_fwd = r_fwd.normalized()
	if p_fwd.dot(r_fwd) < 0.75:
		return false
	var r_right := r_fwd.cross(Vector3.UP)
	if r_right.length_squared() < 0.0001:
		return false
	r_right = r_right.normalized()
	var rel := player_xf.origin - rival_xf.origin
	rel.y = 0.0
	var behind_dist := -rel.dot(r_fwd)
	if behind_dist < min_long or behind_dist > max_long:
		return false
	return absf(rel.dot(r_right)) <= half_width


func _is_pos_in_pit_corridor(world_pos: Vector3) -> bool:
	if _track == null or not _track.is_on_pit_lane(world_pos):
		return false
	var lat := _track.get_lateral_offset_at(world_pos)
	return lat > 9.2 and lat < 42.0


func _update_slipstream_and_drs() -> void:
	var has_rivals := not _ai_drivers.is_empty() or not _remote_players.is_empty() or not _remote_bots.is_empty()
	if not has_rivals:
		_car.slipstream_active = false
		_slipstream_label.visible = false
		_car.drs_allowed_by_race = true
		return
	var player_in_pit := _car.pit_limiter_active or _car.in_pit_stop or _is_pos_in_pit_corridor(_car.global_position)
	var min_ahead_dist := 9999.0
	var in_wake := false
	for bot: AIDriver in _ai_drivers:
		if not is_instance_valid(bot) or bot.finished or bot.in_pit_stop or bot.waiting_in_pit_queue or _is_pos_in_pit_corridor(bot.global_position):
			continue
		if bot.total_progress > _player_total_progress:
			var d := _car.global_position.distance_to(bot.global_position)
			if d < min_ahead_dist:
				min_ahead_dist = d
		if not in_wake and is_in_slipstream_wake(_car.global_transform, bot.global_transform):
			in_wake = true
	for p_var: Variant in _remote_players.values():
		var rp := p_var as RemoteCarProxy
		if rp == null or not is_instance_valid(rp) or rp.finished or rp.on_pit or _is_pos_in_pit_corridor(rp.global_position):
			continue
		if rp.total_progress > _player_total_progress:
			var d := _car.global_position.distance_to(rp.global_position)
			if d < min_ahead_dist:
				min_ahead_dist = d
		if not in_wake and is_in_slipstream_wake(_car.global_transform, rp.global_transform):
			in_wake = true
	for b_var: Variant in _remote_bots.values():
		var rb := b_var as RemoteCarProxy
		if rb == null or not is_instance_valid(rb) or rb.finished or rb.on_pit or _is_pos_in_pit_corridor(rb.global_position):
			continue
		if rb.total_progress > _player_total_progress:
			var d := _car.global_position.distance_to(rb.global_position)
			if d < min_ahead_dist:
				min_ahead_dist = d
		if not in_wake and is_in_slipstream_wake(_car.global_transform, rb.global_transform):
			in_wake = true
	_car.slipstream_active = (not player_in_pit) and (_car.speed_kmh >= 90.0) and in_wake
	_slipstream_label.visible = _car.slipstream_active
	var drs_rule_ok := bool(_config.mp_rules.get("drs_enabled", true))
	_car.drs_allowed_by_race = drs_rule_ok and (not player_in_pit) and (_player_lap >= 2) and (min_ahead_dist < 52.0)


func _on_ai_lap_completed(bot: AIDriver, lap_num: int, lap_t: float) -> void:
	if _is_mp and (NetworkManager.is_host or not NetworkManager.is_online) and (lap_num + 1) > _mp_max_leader_lap:
		_mp_max_leader_lap = lap_num + 1
		_weather.on_lap_changed(_mp_max_leader_lap)
	if lap_t > 5.0 and (_fastest_lap_time <= 0.0 or lap_t < _fastest_lap_time):
		_fastest_lap_time = lap_t
		_fastest_lap_driver_id = bot.driver_id
		_fastest_lap_code = bot.short_code


func _get_spectated_driver_id() -> String:
	if not _spectating or _spectate_targets.is_empty():
		return ""
	var idx := clampi(_spectate_index, 0, _spectate_targets.size() - 1)
	return str(_spectate_targets[idx].get("driver_id", ""))


func _refresh_timing_tower() -> void:
	var table := _collect_live_standings()
	var status := "FINISH" if _race_finished else ("PIT" if _car.pit_limiter_active else ("RAIN" if _weather.is_raining else "GREEN"))
	var fl_str := _format_time(_fastest_lap_time) if _fastest_lap_time > 0.0 else "--:--.---"
	var spectated_id := _get_spectated_driver_id()
	_timing_tower.update_standings(table, _player_lap, _config.laps, status, _fastest_lap_driver_id, fl_str, _fastest_lap_code, spectated_id)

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
			"finished": bool(entry.get("finished", false)),
			"is_spectated": (spectated_id != "" and did == spectated_id),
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
		"finish_time": _player_finish_time if (_race_finished and _player_finish_time >= 0.0) else (_total_race_time + float(_player_penalties_sec)),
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
	_speed_label.text = "%03d" % int(round(_car.speed_kmh))
	_gear_label.text = _car.gear
	_ers_bar.value = clampf((_car.ers_charge / maxf(1.0, _car.base_ers_capacity)) * 100.0, 0.0, 100.0)
	_throttle_bar.value = _car.throttle_val
	_brake_bar.value = _car.brake_val
	_telemetry_widget.update_tires(_car.tire_system.wear, _car.tire_system.compound)
	if _car.looking_back != _prev_looking_back_ui and _cam_label != null:
		_prev_looking_back_ui = _car.looking_back
		if _car.looking_back:
			_cam_label.text = "◀ ВИД НАЗАД"
			_cam_label.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
		else:
			_cam_label.text = "[C] %s · [Q] назад" % _last_cam_mode_ru
			_cam_label.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)

	var w_text := ""
	var w_col := TRCTheme.TEXT_MUTED
	if _weather.is_raining:
		w_text = "ДОЖДЬ • %d%%" % int(round(_weather.track_wetness * 100.0))
		w_col = TRCTheme.HYDRO
	elif _weather.is_fake_shamachurl and _weather.forecast_rain_pct >= 50:
		w_text = "ПРОГНОЗ: 90% ШАМАЧУРЛЫ!"
		w_col = TRCTheme.FLAG_YELLOW
	else:
		w_text = "СУХО (%d%%)" % _weather.forecast_rain_pct
		w_col = TRCTheme.TEXT_MUTED

	if _timing_tower != null:
		var header_title := "%s • %s" % [str(_team.get("name", "")), str(_track.track_config.get("nation", "Тейват"))]
		var is_solo := (not _is_mp) and (_config.session_type != "race")
		_timing_tower.set_session_header(header_title, _format_time(_lap_time), w_text, w_col, _session_hint_text, is_solo)

	var lit_count := int(round(_car.rpm_ratio * float(_rpm_leds.size())))
	for i: int in range(_rpm_leds.size()):
		if i < lit_count:
			_rpm_leds[i].color = TRCTheme.FLAG_GREEN if i < 4 else (TRCTheme.F1_RED if i < 7 else TRCTheme.HYDRO)
		else:
			_rpm_leds[i].color = TRCTheme.INK_700

	var show_drs_chip := true
	if _car.pit_limiter_active:
		_drs_label.text = "ЛИМИТ 80 • PIT"
		_drs_label.add_theme_color_override("font_color", TRCTheme.FLAG_YELLOW)
	elif _car.damage_system.get_state("rear_wing") == "critical":
		_drs_label.text = "DRS ПОВРЕЖДЁН"
		_drs_label.add_theme_color_override("font_color", TRCTheme.F1_RED)
	elif _weather.track_wetness >= 0.35 and _car.drs_available:
		_drs_label.text = "DRS ЗАКР (ДОЖДЬ)"
		_drs_label.add_theme_color_override("font_color", TRCTheme.HYDRO)
	elif _car.drs_active:
		_drs_label.text = "DRS АКТИВЕН"
		_drs_label.add_theme_color_override("font_color", TRCTheme.DRS_GREEN)
	elif _car.drs_available:
		_drs_label.text = "DRS АВТО • ГОТОВ" if _car.assist_casual_mode else "DRS ГОТОВ [E]"
		_drs_label.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	else:
		show_drs_chip = false
	_drs_panel.visible = show_drs_chip

	if _ers_mode_lbl != null:
		_ers_mode_lbl.text = "ERS*" if _car.assist_casual_mode else "ERS"
		_ers_mode_lbl.add_theme_color_override("font_color", TRCTheme.TEXT if _car.ers_active else TRCTheme.HYDRO)

	if _radio_timer > 0.0:
		_radio_timer -= delta
		if _radio_timer <= 0.0:
			_radio_panel.visible = false
			AudioManager.play_sfx("res://assets/audio/sfx/radio_beep_out.wav", -6.0)
	if _speed_lines != null:
		var sl_enabled := bool(GraphicsSettings.get_preset_config().get("speed_lines_enabled", true)) and not _car.looking_back
		_speed_lines.update_speed_lines(delta, _car.speed_kmh, _car.drs_active, _car.ers_active, sl_enabled)


func _on_rain_state_changed(is_raining: bool) -> void:
	if _rain_particles != null:
		_rain_particles.emitting = is_raining
	if _is_mp and (NetworkManager.is_host or not NetworkManager.is_online):
		NetworkManager.send_race_event("weather_change", {"is_raining": is_raining})


func _on_car_impact(node_id: String, state: String, speed_mps: float) -> void:
	_had_crash = true
	_cam_impact_trauma = clampf(_cam_impact_trauma + clampf(speed_mps / 36.0, 0.25, 0.95), 0.0, 1.0)
	var part_ru := DamageSystem.get_node_label_ru(node_id)
	var eng := str(_team.get("engineer", "Инженер")).to_upper()
	if state == "critical":
		AudioManager.play_sfx("res://assets/audio/sfx/damage_alarm.wav", -2.0)
		_show_radio("ИНЖЕНЕР %s" % eng, "Критично: %s! Заезжай в боксы [P] -> [5]!" % part_ru, 4.5, "dmg_critical_%s" % node_id, "engineer", "dmg_critical")
	elif state == "warning":
		AudioManager.play_sfx("res://assets/audio/sfx/damage_alarm.wav", -5.0)
		_show_radio("ИНЖЕНЕР %s" % eng, "Урон узла: %s (жёлтый статус)." % part_ru, 3.6, "dmg_warning_%s" % node_id, "engineer", "dmg_warning")


func _enhance_car_particles(preset_cfg: Dictionary) -> void:
	if _car == null:
		return
	var mode := str(preset_cfg.get("racing_particles", "full"))
	if mode == "off":
		return
	var is_full := (mode == "full")
	var spark := _car.get_node_or_null("SparkParticles") as CPUParticles3D
	if spark != null and spark.mesh is BoxMesh:
		var s_mat := (spark.mesh as BoxMesh).material as StandardMaterial3D
		if s_mat != null:
			s_mat.albedo_color = Color(1.0, 0.88, 0.45)
			s_mat.emission_enabled = true
			s_mat.emission = Color(1.0, 0.65, 0.18)
			s_mat.emission_energy_multiplier = 3.2 if is_full else 2.4
		spark.scale_amount_min = 0.9
		spark.scale_amount_max = 1.35
	var spray := _car.get_node_or_null("RainSprayParticles") as CPUParticles3D
	if spray != null and spray.mesh is QuadMesh:
		var w_mat := (spray.mesh as QuadMesh).material as StandardMaterial3D
		if w_mat != null:
			w_mat.albedo_color = Color(0.86, 0.92, 0.98, 0.44 if is_full else 0.38)
		spray.scale_amount_max = 1.15 if is_full else 0.95
	var smoke := _car.get_node_or_null("TireSmokeParticles") as CPUParticles3D
	if smoke != null and smoke.mesh is QuadMesh:
		var k_mat := (smoke.mesh as QuadMesh).material as StandardMaterial3D
		if k_mat != null:
			k_mat.albedo_color = Color(0.90, 0.91, 0.94, 0.38 if is_full else 0.32)


func _sync_all_rain_lights(active: bool) -> void:
	if _car != null and _car.car_visual != null:
		_car.car_visual.set_rain_light_active(active)
	for bot: AIDriver in _ai_drivers:
		if bot != null and bot.car_visual != null:
			bot.car_visual.set_rain_light_active(active)
	for p_var: Variant in _remote_players.values():
		var rp := p_var as RemoteCarProxy
		if rp != null and rp.car_visual != null:
			rp.car_visual.set_rain_light_active(active)


func _update_camera_juice(delta: float) -> void:
	if _car == null or _car.camera == null:
		return
	var cam := _car.camera
	var juice_scale := clampf(float(_cached_preset_cfg.get("camera_juice_scale", 1.0)), 0.0, 1.0)
	if juice_scale <= 0.001 or _in_start_cutscene or _car.looking_back or _car.in_pit_stop or _race_finished:
		cam.h_offset = 0.0
		cam.v_offset = 0.0
		_cam_impact_trauma = maxf(0.0, _cam_impact_trauma - delta * CAM_SHAKE_DECAY_RATE)
		return

	# Плавный динамический FOV (с жёстким ограничением, чтобы не укачивало)
	var spd_norm := clampf(_car.speed_kmh / 330.0, 0.0, 1.0)
	var boost_bonus := 0.0
	if _car.drs_active:
		boost_bonus += CAM_FOV_BOOST_BONUS_MAX * 0.45
	if _car.ers_active:
		boost_bonus += CAM_FOV_BOOST_BONUS_MAX * 0.55
	var desired_fov := clampf(
		cam.fov + (spd_norm * CAM_FOV_SPEED_BONUS_MAX + boost_bonus) * 0.18 * juice_scale,
		CAM_FOV_MIN,
		CAM_FOV_MAX
	)
	if not _cam_juice_fov_init:
		_cam_juice_fov = cam.fov
		_cam_juice_fov_init = true
	var fov_k := 1.0 - exp(-CAM_FOV_SMOOTH_RATE * delta)
	_cam_juice_fov = lerpf(_cam_juice_fov, desired_fov, fov_k)
	cam.fov = clampf(_cam_juice_fov, CAM_FOV_MIN, CAM_FOV_MAX)

	# Аккуратная микротряска (затухающий шум) на поребриках, торможении и ударах
	_cam_shake_time += delta
	_cam_impact_trauma = maxf(0.0, _cam_impact_trauma - delta * CAM_SHAKE_DECAY_RATE)
	var curb_amp := 0.0
	if (_car.current_surface == "curb" or _car.current_surface == "gravel") and _car.speed_kmh > 30.0:
		curb_amp = CAM_SHAKE_CURB_AMP * clampf(_car.speed_kmh / 180.0, 0.25, 1.0)
		if _car.current_surface == "gravel":
			curb_amp *= 1.45
	var brake_amp := 0.0
	if _car.brake_val > 0.65 and _car.speed_kmh > 90.0:
		brake_amp = CAM_SHAKE_BRAKE_AMP * ((_car.brake_val - 0.65) / 0.35)
	var impact_amp := _cam_impact_trauma * _cam_impact_trauma * CAM_SHAKE_IMPACT_AMP
	var total_amp := (curb_amp + brake_amp + impact_amp) * juice_scale
	if total_amp > 0.0005:
		var nx := sin(_cam_shake_time * 43.0) * 0.6 + sin(_cam_shake_time * 79.0 + 1.3) * 0.4
		var ny := cos(_cam_shake_time * 37.0 + 0.7) * 0.6 + sin(_cam_shake_time * 67.0 + 2.1) * 0.4
		cam.h_offset = nx * total_amp
		cam.v_offset = ny * total_amp * 0.78
	else:
		cam.h_offset = lerpf(cam.h_offset, 0.0, minf(1.0, delta * 18.0))
		cam.v_offset = lerpf(cam.v_offset, 0.0, minf(1.0, delta * 18.0))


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


func _are_car_collisions_enabled() -> bool:
	if _config == null:
		return true
	return bool(_config.mp_rules.get("collisions_enabled", true))


func _check_bot_contact_with_player(player_state: Dictionary) -> void:
	if not _are_car_collisions_enabled():
		return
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
			if not _car.invincible_car:
				var dir_from_bot := (_car.global_position - bot.global_position).normalized()
				var p_local_norm := _car.global_transform.basis.inverse() * dir_from_bot
				var hit_p := _car.damage_system.apply_impact(p_local_norm, rel_spd)
				if hit_p != "":
					_on_car_impact(hit_p, _car.damage_system.get_state(hit_p), rel_spd)
			bot.current_speed = minf(bot.current_speed, maxf(10.0, _car.track_fwd_speed * 0.85))
			_on_ai_contact(bot, rel_spd)
			break


func _on_ai_contact(ai_driver: Node, speed_mps: float) -> void:
	if not _are_car_collisions_enabled():
		return
	if speed_mps < 11.0 or not (ai_driver is AIDriver):
		return
	_cam_impact_trauma = clampf(_cam_impact_trauma + clampf(speed_mps / 36.0, 0.20, 0.85), 0.0, 1.0)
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
			_show_radio("СТЮАРД НЁВИЛЛЕТ", "Предупреждение (%s): %s!" % [bot.short_code, reason], 4.2, "steward_warn", "steward")
		else:
			_player_penalties_sec += 5
			_show_radio("СТЮАРД НЁВИЛЛЕТ", "Штраф +5с для %s: %s!" % [GameState.player_name, reason], 4.5, "steward_penalty", "steward")
	elif culprit == "b":
		bot.contact_warnings += 1
		AudioManager.play_sfx("res://assets/audio/sfx/penalty_gavel.wav", -4.0)
		if bot.contact_warnings == 1 and not severe:
			_show_radio("СТЮАРД НЁВИЛЛЕТ", "Предупреждение для %s (%s): %s." % [bot.display_name, bot.short_code, reason], 4.2, "steward_rival_warn", "steward")
		else:
			bot.penalties_sec += 5
			_show_radio("СТЮАРД НЁВИЛЛЕТ", "Штраф +5с сопернику %s (%s): %s!" % [bot.display_name, bot.short_code, reason], 4.5, "steward_rival_penalty", "steward")
	else:
		_show_radio("СТЮАРД НЁВИЛЛЕТ", "Гоночный инцидент (%s) — без штрафов." % bot.short_code, 3.6, "steward_no_action", "steward")


func _on_camera_changed(mode_name: String) -> void:
	_cam_juice_fov_init = false
	var ru_name := mode_name
	match mode_name.to_lower():
		"chase":
			ru_name = "сзади"
		"cockpit", "t-cam", "tcam":
			ru_name = "кокпит"
		"hood", "nose":
			ru_name = "капот"
		"tv", "orbit":
			ru_name = "обзор"
	_last_cam_mode_ru = ru_name
	if _car != null and _car.looking_back:
		_cam_label.text = "◀ ВИД НАЗАД"
		_cam_label.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	else:
		_cam_label.text = "[C] %s · [Q] назад" % ru_name
		_cam_label.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)


func _show_radio(
	sender: String,
	message: String,
	duration: float,
	voice_id: String = "",
	speaker_role: String = "engineer",
	fallback_voice_id: String = ""
) -> void:
	_radio_sender_lbl.text = "RADIO • %s" % sender
	_radio_text_lbl.text = message
	_radio_panel.visible = true
	var final_dur := duration
	if voice_id != "":
		var clip_len := AudioManager.play_radio_voice(voice_id, _config.player_team_id, speaker_role, fallback_voice_id)
		if clip_len > 0.0:
			final_dur = maxf(final_dur, clip_len + 0.4)
	_radio_timer = final_dur
	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_radio_sfx_ms >= 800:
		_last_radio_sfx_ms = now_ms
		AudioManager.play_sfx("res://assets/audio/sfx/radio_beep_in.wav")


static func compute_reset_transform(track: TrackBuilder, car_pos: Vector3, in_pit_stop: bool, pit_limiter_active: bool = false) -> Dictionary:
	if track == null or in_pit_stop:
		return {"blocked": true, "on_pit": true, "xf": Transform3D.IDENTITY}
	var prog := track.get_progress_at(car_pos)
	var in_pit := pit_limiter_active or track.is_in_pit_corridor(car_pos)
	if in_pit:
		return {"blocked": false, "on_pit": true, "xf": track.get_pit_reset_transform(prog)}
	var xf := track.get_transform_at_progress(prog)
	xf.origin.y = 0.25
	return {"blocked": false, "on_pit": false, "xf": xf}


func _reset_car_on_track() -> void:
	if _car == null or _track == null:
		return
	var res := compute_reset_transform(_track, _car.global_position, _car.in_pit_stop, _car.pit_limiter_active)
	if bool(res["blocked"]):
		return
	_car.global_transform = res["xf"] as Transform3D
	_car.velocity = Vector3.ZERO
	_car.pit_limiter_active = bool(res["on_pit"])
	_car.reset_physics_interpolation()


func _toggle_pause() -> void:
	if _is_mp:
		_mp_paused = not _mp_paused
		_pause_overlay.visible = _mp_paused
		if SceneRouter.menu_nav != null:
			if _mp_paused:
				SceneRouter.menu_nav.register_scope(_pause_overlay)
			else:
				SceneRouter.menu_nav.unregister_scope(_pause_overlay)
				SceneRouter.menu_nav.clear_focus()
		if _car != null:
			_car.set_controls_locked(_mp_paused or not _race_started or _race_finished)
		return
	var next_paused := not get_tree().paused
	get_tree().paused = next_paused
	_pause_overlay.visible = next_paused
	if SceneRouter.menu_nav != null:
		if next_paused:
			SceneRouter.menu_nav.register_scope(_pause_overlay)
		else:
			SceneRouter.menu_nav.unregister_scope(_pause_overlay)
			SceneRouter.menu_nav.clear_focus()
	if next_paused and _config.session_type == "practice" and _practice_finish_btn != null:
		if _best_lap > 0.0:
			_practice_finish_btn.text = "Завершить практику (лучший: %s)" % _format_time(_best_lap)
		else:
			_practice_finish_btn.text = "Вернуться в паддок (без зачёта)"


func _finish_tutorial_and_continue() -> void:
	get_tree().paused = false
	GameState.story_flags["_tutorial_race_done"] = true
	SeasonManager.weekend_phase = "vn_pre"
	SaveManager.save_profile()
	SceneRouter.go_to_vn("round_01_pre", 0)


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
	var res := GameState.consume_replay_attempt(_config.track_id, _config.session_type, "Переигровка в %s" % _config.track_id)
	if bool(res.get("was_free", false)):
		_chocolate_toast.text = "Первая переигровка бесплатно! Следующая — 1 шоколадка.\nПерезапуск..."
	else:
		AudioManager.play_sfx("res://assets/audio/sfx/chocolate_deal.wav")
		_chocolate_toast.text = "Стюард Нёвиллет фиксирует апелляцию.\nДолг по шоколадкам: %d шок. Перезапуск..." % int(res.get("debt", GameState.chocolate_debt))
	await get_tree().create_timer(1.1, true, false, true).timeout
	get_tree().paused = false
	SceneRouter.reload_current_race()


func _is_two_compound_rule_active() -> bool:
	if _config == null or _config.session_type != "race" or _config.laps < 3:
		return false
	if _is_mp:
		return bool(_config.mp_rules.get("mandatory_two_compounds", true))
	return true


func _finish_race() -> void:
	if _race_finished:
		return
	_race_finished = true
	if _is_two_compound_rule_active() and TireSystem.is_two_compound_rule_violated(_car.tire_system.compounds_used, true, _config.laps):
		_player_penalties_sec += 30
		AudioManager.play_sfx("res://assets/audio/sfx/penalty_gavel.wav", -2.0)
		_show_radio("СТЮАРД НЁВИЛЛЕТ", "Штраф +30с: нарушено правило 2 разных типов шин!", 5.0, "steward_two_compound_penalty", "steward")
	_player_finish_time = _total_race_time + float(_player_penalties_sec)
	_mp_paused = false
	_pause_overlay.visible = false
	_car.set_controls_locked(true)
	_car.visible = false
	_car.collision_layer = 0
	_car.collision_mask = 0
	AudioManager.stop_all_loops()

	if _is_mp:
		_send_local_mp_state()
		NetworkManager.send_race_event("car_finished", {
			"peer_id": NetworkManager.my_peer_id,
			"finish_time": _player_finish_time,
			"best_lap": _best_lap,
		})
		_enter_spectator_mode()
		return

	if not _all_ai_finished():
		_enter_spectator_mode()
		return

	_finalize_story_race_results()


func _all_ai_finished() -> bool:
	for bot: AIDriver in _ai_drivers:
		if is_instance_valid(bot) and not bot.finished:
			return false
	return true


func _enter_spectator_mode() -> void:
	if _spectating:
		return
	_spectating = true
	_spectate_auto_finish_timer = -1.0
	_spectate_cam_mode = 0
	_spectate_yaw = 0.0
	_spectate_pitch = 0.28
	_spectate_dist = 7.4
	if _car != null:
		_car.visible = false
		if _car.camera != null:
			_car.camera.current = false
	if _spectate_cam == null:
		_spectate_cam = Camera3D.new()
		_spectate_cam.name = "SpectateCamera"
		_spectate_cam.fov = 68.0
		_spectate_cam.far = 1800.0
		_spectate_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_spectate_cam)
	_spectate_cam.current = true
	_refresh_spectate_targets()
	_spectate_index = 0
	if _spectate_hud == null:
		_build_spectator_hud()
	_spectate_hud.visible = true
	_update_spectator_hud()
	_update_spectator_camera(1.0)
	_show_radio(
		"ФИНИШ",
		"Ты финишировал(а)! Наблюдай за гонкой с вращающейся камерой." if _is_mp else "Ты финишировал(а)! Наблюдай за борьбой или нажми «Досимулировать гонку».",
		4.5,
		"race_finish_mp" if _is_mp else "race_finish_sp"
	)


func _exit_spectator_mode() -> void:
	if not _spectating:
		return
	_spectating = false
	_spectate_dragging = false
	if _spectate_hud != null:
		_spectate_hud.visible = false
	if _spectate_cam != null:
		_spectate_cam.current = false
	if _car != null:
		_car.visible = true
		if _car.camera != null:
			_car.camera.current = true


func _build_spectator_hud() -> void:
	if _hud_layer == null:
		return
	_spectate_hud = PanelContainer.new()
	_spectate_hud.name = "SpectateHUD"
	_spectate_hud.anchor_left = 0.5
	_spectate_hud.anchor_right = 0.5
	_spectate_hud.anchor_top = 1.0
	_spectate_hud.anchor_bottom = 1.0
	_spectate_hud.offset_left = -410.0
	_spectate_hud.offset_right = 410.0
	_spectate_hud.offset_top = -124.0
	_spectate_hud.offset_bottom = -16.0
	_spectate_hud.add_theme_stylebox_override("panel", TRCTheme.make_broadcast_panel(TRCTheme.GOLD, 0.0))
	_hud_layer.add_child(_spectate_hud)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_spectate_hud.add_child(v)

	var top_r := HBoxContainer.new()
	top_r.add_theme_constant_override("separation", 10)
	v.add_child(top_r)

	var prev_btn := Button.new()
	prev_btn.text = "◀ [Q]"
	prev_btn.custom_minimum_size = Vector2(78, 36)
	prev_btn.focus_mode = Control.FOCUS_NONE
	TRCTheme.style_button(prev_btn, "secondary", 13)
	prev_btn.pressed.connect(func() -> void: _cycle_spectate_target(-1))
	top_r.add_child(prev_btn)

	_spectate_info_lbl = Label.new()
	_spectate_info_lbl.text = "НАБЛЮДЕНИЕ"
	_spectate_info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_spectate_info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spectate_info_lbl.add_theme_font_size_override("font_size", 16)
	_spectate_info_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(_spectate_info_lbl, TRCTheme.font_ui_bold())
	top_r.add_child(_spectate_info_lbl)

	var next_btn := Button.new()
	next_btn.text = "[E] ▶"
	next_btn.custom_minimum_size = Vector2(78, 36)
	next_btn.focus_mode = Control.FOCUS_NONE
	TRCTheme.style_button(next_btn, "secondary", 13)
	next_btn.pressed.connect(func() -> void: _cycle_spectate_target(1))
	top_r.add_child(next_btn)

	var cam_btn := Button.new()
	cam_btn.text = "Орбита [C]"
	cam_btn.custom_minimum_size = Vector2(118, 36)
	cam_btn.focus_mode = Control.FOCUS_NONE
	TRCTheme.style_button(cam_btn, "secondary", 13)
	cam_btn.pressed.connect(_cycle_spectate_camera_mode)
	top_r.add_child(cam_btn)
	_spectate_cam_lbl = Label.new()
	_spectate_cam_lbl.visible = false
	cam_btn.set_meta("is_cam_btn", true)
	top_r.set_meta("cam_btn", cam_btn)

	var bot_r := HBoxContainer.new()
	bot_r.add_theme_constant_override("separation", 12)
	v.add_child(bot_r)

	var hint_lbl := Label.new()
	hint_lbl.text = "ЛКМ — вращать камеру  |  Колесо — зум  |  [Q/E] пилот  |  [C] ракурс"
	hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_lbl.add_theme_font_size_override("font_size", 12)
	hint_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	bot_r.add_child(hint_lbl)

	var act_btn := Button.new()
	act_btn.focus_mode = Control.FOCUS_NONE
	act_btn.custom_minimum_size = Vector2(210, 40)
	if _is_mp:
		act_btn.text = "Результаты гонки"
		TRCTheme.style_button(act_btn, "primary", 14, "trophy")
		act_btn.pressed.connect(_open_mp_results_overlay)
	else:
		act_btn.text = "Досимулировать гонку"
		TRCTheme.style_button(act_btn, "primary", 14, "fast-forward")
		act_btn.pressed.connect(_simulate_remaining_race_and_finalize)
	bot_r.add_child(act_btn)
	_spectate_hud.set_meta("cam_btn", cam_btn)


func _refresh_spectate_targets() -> void:
	var prev_id := ""
	if not _spectate_targets.is_empty() and _spectate_index < _spectate_targets.size():
		prev_id = str(_spectate_targets[_spectate_index].get("driver_id", ""))

	var standings := _collect_live_standings()
	var next_targets: Array[Dictionary] = []
	for i: int in range(standings.size()):
		var st := standings[i]
		if bool(st.get("is_player", false)) or bool(st.get("finished", false)):
			continue
		var did := str(st.get("driver_id", ""))
		var node: Node3D = null
		for bot: AIDriver in _ai_drivers:
			if is_instance_valid(bot) and bot.driver_id == did:
				node = bot
				break
		if node == null:
			for p_var: Variant in _remote_players.values():
				var rp := p_var as RemoteCarProxy
				if rp != null and is_instance_valid(rp) and rp.driver_id == did:
					node = rp
					break
		if node == null and _remote_bots.has(did):
			var rb := _remote_bots[did] as RemoteCarProxy
			if rb != null and is_instance_valid(rb):
				node = rb
		if node != null:
			next_targets.append({
				"driver_id": did,
				"node": node,
				"name": str(st.get("name", "Пилот")),
				"team_name": str(st.get("team_name", "")),
				"rank": i + 1,
				"compound": str(st.get("compound", "medium")),
				"finished": bool(st.get("finished", false)),
			})

	_spectate_targets = next_targets
	if _spectate_targets.is_empty():
		_spectate_index = 0
		return
	if prev_id != "":
		for idx: int in range(_spectate_targets.size()):
			if str(_spectate_targets[idx].get("driver_id", "")) == prev_id:
				_spectate_index = idx
				return
	_spectate_index = clampi(_spectate_index, 0, _spectate_targets.size() - 1)


func _cycle_spectate_target(dir_step: int) -> void:
	_refresh_spectate_targets()
	if _spectate_targets.is_empty():
		return
	_spectate_index = posmod(_spectate_index + dir_step, _spectate_targets.size())
	_update_spectator_hud()


func _cycle_spectate_camera_mode() -> void:
	_spectate_cam_mode = (_spectate_cam_mode + 1) % 3
	if _spectate_hud != null and _spectate_hud.has_meta("cam_btn"):
		var btn := _spectate_hud.get_meta("cam_btn") as Button
		if btn != null:
			var mode_names := ["Орбита [C]", "Задний [C]", "T-Cam [C]"]
			btn.text = mode_names[_spectate_cam_mode]


func _update_spectator_hud() -> void:
	if _spectate_info_lbl == null or _spectate_targets.is_empty():
		return
	var t := _spectate_targets[clampi(_spectate_index, 0, _spectate_targets.size() - 1)]
	var node := t.get("node") as Node3D
	var spd_kmh := 0
	if node is AIDriver:
		spd_kmh = int(round((node as AIDriver).current_speed * 3.6))
	elif node is RemoteCarProxy:
		spd_kmh = int(round((node as RemoteCarProxy).current_speed * 3.6))
	var fin_tag := "  •  ФИНИШ" if bool(t.get("finished", false)) else ""
	_spectate_info_lbl.text = "P%d  %s  [%s]  •  %d км/ч  •  %s%s" % [
		int(t.get("rank", 1)),
		str(t.get("name", "")),
		str(t.get("team_name", "")),
		spd_kmh,
		TireSystem.get_compound_letter(str(t.get("compound", "medium"))),
		fin_tag,
	]


func _update_spectator_camera(delta: float) -> void:
	if _spectate_cam == null or _spectate_targets.is_empty():
		return
	var entry := _spectate_targets[clampi(_spectate_index, 0, _spectate_targets.size() - 1)]
	var target_node := entry.get("node") as Node3D
	if target_node == null or not is_instance_valid(target_node):
		return
	var t_xf := target_node.get_global_transform_interpolated()
	var back := t_xf.basis.z
	if back.length_squared() < 0.0001:
		back = Vector3.BACK
	else:
		back = back.normalized()

	var did := str(entry.get("driver_id", ""))
	if did != _spectate_last_driver_id or delta >= 0.99:
		_spectate_last_driver_id = did
		_spectate_chase_dir = back

	var anchor := t_xf.origin + Vector3(0.0, 0.9, 0.0)
	var desired_pos := anchor
	var look_pos := anchor

	match _spectate_cam_mode:
		0: # Orbit (жёсткая привязка к интерполированному болиду без отставания)
			var offset := Vector3(
				sin(_spectate_yaw) * cos(_spectate_pitch),
				sin(_spectate_pitch),
				cos(_spectate_yaw) * cos(_spectate_pitch)
			) * _spectate_dist
			desired_pos = anchor + offset
			look_pos = anchor
		1: # Chase (плавный только поворот, без продольной тряски)
			var alpha := 1.0 - exp(-8.0 * delta)
			_spectate_chase_dir = _spectate_chase_dir.lerp(back, alpha)
			if _spectate_chase_dir.length_squared() > 0.0001:
				_spectate_chase_dir = _spectate_chase_dir.normalized()
			else:
				_spectate_chase_dir = back
			desired_pos = t_xf.origin + _spectate_chase_dir * _spectate_dist + Vector3(0.0, 2.8, 0.0)
			look_pos = t_xf.origin - _spectate_chase_dir * 8.0 + Vector3(0.0, 0.8, 0.0)
		2: # T-Cam (жёстко закреплена на болиде)
			desired_pos = t_xf * Vector3(0.0, 1.38, 0.35)
			look_pos = t_xf * Vector3(0.0, 0.85, -18.0)

	_spectate_cam.global_position = desired_pos
	_spectate_cam.look_at(look_pos, Vector3.UP)


func _simulate_remaining_race_and_finalize() -> void:
	if _results_finalized or _is_mp:
		return
	var dt := 0.05
	for _step: int in range(6000):
		if _all_ai_finished():
			break
		for bot: AIDriver in _ai_drivers:
			if is_instance_valid(bot) and not bot.finished:
				bot.step_ai(dt, _weather.track_wetness, _weather.is_raining, _car.global_position, _ai_drivers, {})
		if _are_car_collisions_enabled():
			AIDriver.resolve_bot_overlaps(_ai_drivers, _track)
	_finalize_story_race_results()


func _finalize_story_race_results() -> void:
	if _results_finalized:
		return
	_results_finalized = true
	_exit_spectator_mode()
	for bot: AIDriver in _ai_drivers:
		if is_instance_valid(bot):
			bot.set_controls_locked(true)
	AudioManager.play_music("res://assets/audio/music/podium_fanfare.ogg")
	AudioManager.play_sfx("res://assets/audio/sfx/crowd_cheer.wav", -2.0)

	var ref_lap := SeasonManager.get_reference_lap_sec(_config.track_id)
	var final_table := _build_final_classification(_collect_live_standings(), _total_race_time, _config.laps, ref_lap)
	var player_pos := 1
	for i: int in range(final_table.size()):
		if bool(final_table[i]["is_player"]):
			player_pos = i + 1
			break

	var res := RaceResult.new()
	res.session_type = _config.session_type
	res.round_index = _config.round_index
	res.completed = true
	res.player_position = player_pos
	res.best_lap_sec = _best_lap
	res.total_time_sec = _player_finish_time if _player_finish_time >= 0.0 else (_total_race_time + float(_player_penalties_sec))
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


func _open_mp_results_overlay() -> void:
	var ref_lap := SeasonManager.get_reference_lap_sec(_config.track_id)
	var final_table := _build_final_classification(_collect_live_standings(), _total_race_time, _config.laps, ref_lap)
	var player_pos := 1
	for i: int in range(final_table.size()):
		if bool(final_table[i]["is_player"]):
			player_pos = i + 1
			break
	if _finish_layer != null and is_instance_valid(_finish_layer):
		_finish_layer.queue_free()
		_finish_layer = null
		_finish_overlay = null
	_show_finish_overlay(final_table, player_pos)


func _on_cutscene_finished(cutscene_id: String) -> void:
	if cutscene_id == "start_grid":
		_in_start_cutscene = false
		if _hud_layer != null:
			_hud_layer.visible = true
		_lights_panel.visible = true
		_countdown_timer = 0.65
		var assist_hint := "Казуал-режим активен (Авто DRS/ERS)." if (_car != null and _car.assist_casual_mode) else "[P] — пит-стоп, [E] — DRS со 2-го круга."
		var story_info := _build_story_radio_info()
		var story_vid := str(story_info["voice_id"])
		_show_radio(
			"ИНЖЕНЕР %s" % str(_team.get("engineer", "Команды")).to_upper(),
			"Стартуем P%d, %s! Следи за 5 огнями. %s" % [_player_grid_slot + 1, GameState.player_name, assist_hint],
			4.5,
			story_vid if story_vid != "" else "race_start_sp",
			"engineer",
			"race_start_sp"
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
	if SceneRouter.menu_nav != null:
		SceneRouter.menu_nav.register_scope(overlay)

	TRCTheme.create_modal_backdrop(overlay, 0.64)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(780, 560)
	panel.add_theme_stylebox_override("panel", TRCTheme.make_paddock_panel(false, 6))
	TRCTheme.attach_paddock_ornament(panel)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	var title := Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(title, TRCTheme.font_paddock_display())
	box.add_child(title)

	if _config.session_type == "tutorial":
		title.text = "ШЕЙКДАУН ПРОЙДЕН!"
		var tut_lbl := Label.new()
		tut_lbl.text = "Отличный дебютный круг: %s\nТы освоила управление, торможение, ERS, DRS и пит-стопы. Пора на настоящий старт в Мондштадте!" % _format_time(lap_sec)
		tut_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tut_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tut_lbl.add_theme_font_size_override("font_size", 20)
		tut_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
		box.add_child(tut_lbl)
		var start_gp_btn := Button.new()
		start_gp_btn.text = "На Гран-при Мондштадта →"
		start_gp_btn.custom_minimum_size = Vector2(0, 50)
		TRCTheme.style_button(start_gp_btn, "primary", 18, "play")
		start_gp_btn.pressed.connect(_finish_tutorial_and_continue)
		box.add_child(start_gp_btn)
		return
	elif _config.session_type == "practice":
		var info := SeasonManager.apply_practice_time(lap_sec)
		var awarded := int(info["points"])
		title.text = "ПРАКТИКА ЗАВЕРШЕНА: %s" % str(info["medal"]).to_upper()
		var lbl := Label.new()
		var bonus_note := "\n(Награда за эту медаль уже получена ранее в этом уик-энде)" if awarded == 0 else ""
		lbl.text = "Лучшее время круга: %s\nНаграда: +%d очка(ов) развития болида!%s" % [_format_time(lap_sec), awarded, bonus_note]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 21)
		lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
		box.add_child(lbl)
	else:
		var q_res := SeasonManager.evaluate_qualifying(_config.session_type, lap_sec, _track)
		title.text = "%s: ТВОЯ ПОЗИЦИЯ P%d" % [_config.session_type.to_upper(), int(q_res["player_pos"])]
		var sub := Label.new()
		sub.text = "Реальная симуляция круга каждого бота • %s • сложность: %s" % [str(_track.track_config.get("nation", "Тейват")), _config.difficulty.to_upper()]
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.add_theme_font_size_override("font_size", 14)
		sub.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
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
			row_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT if bool(e["is_player"]) else TRCTheme.TEXT)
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
		TRCTheme.style_button(retry_btn, "secondary", 17)
		retry_btn.pressed.connect(func() -> void:
			SceneRouter.reload_current_race()
		)
		btn_row.add_child(retry_btn)
	else:
		var is_free := GameState.has_free_replay(_config.track_id, _config.session_type)
		var choc_btn := Button.new()
		choc_btn.text = "Переиграть (1-я бесплатно)" if is_free else "Переиграть за шоколадку"
		choc_btn.custom_minimum_size = Vector2(0, 50)
		choc_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		TRCTheme.style_button(choc_btn, "secondary", 17)
		choc_btn.pressed.connect(func() -> void:
			GameState.consume_replay_attempt(_config.track_id, _config.session_type, "Переигровка в %s" % _config.session_type)
			SceneRouter.reload_current_race()
		)
		btn_row.add_child(choc_btn)

	var hub_btn := Button.new()
	hub_btn.text = "Вернуться в паддок уик-энда"
	hub_btn.custom_minimum_size = Vector2(0, 50)
	hub_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TRCTheme.style_button(hub_btn, "primary", 18)
	hub_btn.pressed.connect(func() -> void: SceneRouter.go_to_weekend_hub())
	btn_row.add_child(hub_btn)


func _show_finish_overlay(table: Array[Dictionary], player_pos: int) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	_finish_layer = layer

	_finish_overlay = Control.new()
	_finish_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_finish_overlay)

	TRCTheme.create_modal_backdrop(_finish_overlay, 0.66)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_finish_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(880, 680)
	panel.add_theme_stylebox_override("panel", TRCTheme.make_paddock_panel(false, 6))
	TRCTheme.attach_paddock_ornament(panel)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var title := Label.new()
	title.text = "ФИНИШ ГРАН-ПРИ! ТВОЁ МЕСТО: P%d" % player_pos
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT if player_pos <= 3 else TRCTheme.TEXT)
	TRCTheme.apply_font(title, TRCTheme.font_paddock_display())
	box.add_child(title)
	box.add_child(TRCTheme.make_divider())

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
		row_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT if bool(e["is_player"]) else TRCTheme.TEXT)
		box.add_child(row_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 14)
	box.add_child(btn_row)

	if _is_mp:
		var watch_btn := _make_pause_btn("Наблюдать за гонкой", false, "eye")
		watch_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		watch_btn.pressed.connect(func() -> void:
			if _finish_layer != null and is_instance_valid(_finish_layer):
				if SceneRouter.menu_nav != null and _finish_overlay != null:
					SceneRouter.menu_nav.unregister_scope(_finish_overlay)
					SceneRouter.menu_nav.clear_focus()
				_finish_layer.queue_free()
				_finish_layer = null
				_finish_overlay = null
			_enter_spectator_mode()
		)
		btn_row.add_child(watch_btn)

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
		if GameState.in_career_mode:
			var is_free := GameState.has_free_replay(_config.track_id, _config.session_type)
			var choc_btn := _make_pause_btn("Переиграть гонку (1-я бесплатно)" if is_free else "Переиграть за шоколадку", false, "sparkles")
			choc_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			choc_btn.pressed.connect(func() -> void:
				GameState.consume_replay_attempt(_config.track_id, _config.session_type, "Переигровка после финиша")
				SceneRouter.reload_current_race()
			)
			btn_row.add_child(choc_btn)
		else:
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
	if SceneRouter.menu_nav != null and _finish_overlay != null:
		SceneRouter.menu_nav.register_scope(_finish_overlay)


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
			var upgraded_mp_team: Dictionary = SeasonManager.get_upgraded_team_dict(team_d, 5, false)
			bot.configure(
				str(ed.get("driver_id", "mp_bot_%d" % slot)),
				str(ed.get("name", "Бот %d" % (slot + 1))),
				str(ed.get("code", "BOT")),
				upgraded_mp_team,
				false,
				_config.difficulty,
				comp,
				_config.laps
			)
			bot.place_on_grid(slot)
			bot.set_controls_locked(true)
			bot.call("_set_collider_enabled", false)
			bot.ghost_mode = not _are_car_collisions_enabled()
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
	if not NetworkManager.bandasha_targets_changed.is_connected(_on_mp_bandasha_changed):
		NetworkManager.bandasha_targets_changed.connect(_on_mp_bandasha_changed)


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
	if NetworkManager.bandasha_targets_changed.is_connected(_on_mp_bandasha_changed):
		NetworkManager.bandasha_targets_changed.disconnect(_on_mp_bandasha_changed)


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
		_player_finish_time if (_race_finished and _player_finish_time >= 0.0) else (_total_race_time + float(_player_penalties_sec)),
		_player_penalties_sec,
		_car.prank_visual_reversed
	)
	NetworkManager.send_player_state(pkt)


func _check_remote_player_contacts() -> void:
	if not _are_car_collisions_enabled():
		return
	if _total_race_time < 3.0 or _car == null:
		return
	var now_ms := Time.get_ticks_msec()
	if (now_ms - _last_remote_contact_ms) < 150:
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
			var pen := maxf(0.0, (1.85 - absf(lat_sep)) * 0.5)
			_car.global_position += push_dir * clampf(pen, 0.12, 0.75)
			var rel_spd := (_car.velocity - pr.estimated_velocity).length()
			var push_mag := clampf(rel_spd * 0.42, 2.5, 8.5)
			_car.velocity += push_dir * push_mag
			_car.velocity.y = 0.0
			if not _car.invincible_car and rel_spd >= 14.0:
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
	_show_radio("ДИРЕКЦИЯ ГОНКИ", "%s покинул(а) сессию." % p_name, 3.8, "mp_player_left")


func _on_mp_host_changed(new_host_id: int) -> void:
	if new_host_id != NetworkManager.my_peer_id:
		return
	_show_radio("ДИРЕКЦИЯ ГОНКИ", "Прежний хост вышел — ты назначен новым хостом гонки!", 4.2, "mp_host_promoted")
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
		bot.call("_set_collider_enabled", false)
		bot.ghost_mode = not _are_car_collisions_enabled()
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
