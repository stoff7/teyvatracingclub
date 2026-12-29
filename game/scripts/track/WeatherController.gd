class_name WeatherController
extends Node
## Контроллер погоды и влажности трассы, включая сценарий фейкового дождя шамачурлов.

signal weather_warning(message: String)
signal rain_state_changed(is_raining: bool)

var mode: String = "dry" # dry | planned_rain | random_rain | fake_shamachurl
var rain_start_lap: int = -1
var rain_end_lap: int = -1
var is_fake_shamachurl: bool = false

var track_wetness: float = 0.0
var is_raining: bool = false
var forecast_rain_pct: int = 5
var last_warning_voice_id: String = ""
var wetness_visual_scale: float = 1.0

var _warned_upcoming: bool = false
var _warned_fake_done: bool = false


func configure(weather_plan: Dictionary) -> void:
	mode = str(weather_plan.get("mode", "dry"))
	rain_start_lap = int(weather_plan.get("rain_start_lap", -1))
	rain_end_lap = int(weather_plan.get("rain_end_lap", -1))
	is_fake_shamachurl = bool(weather_plan.get("is_fake_shamachurl", mode == "fake_shamachurl"))
	track_wetness = 0.0
	is_raining = false
	_warned_upcoming = false
	_warned_fake_done = false

	if is_fake_shamachurl:
		forecast_rain_pct = 90
	elif mode in ["planned_rain", "random_rain"]:
		forecast_rain_pct = 75
	else:
		forecast_rain_pct = 5


func on_lap_changed(current_lap: int) -> void:
	if is_fake_shamachurl:
		if current_lap == 2 and not _warned_upcoming:
			_warned_upcoming = true
			last_warning_voice_id = "weather_shaman_warn"
			weather_warning.emit("ТРЕВОГА! Радар показывает 90% грозу — шамачурлы в пустыне затевают ритуал!")
		elif current_lap >= 6 and not _warned_fake_done:
			_warned_fake_done = true
			forecast_rain_pct = 10
			last_warning_voice_id = "weather_shaman_fake"
			weather_warning.emit("Ложная тревога: шамачурлы наколдовали вхолостую, трасса остаётся сухой!")
		return

	if mode in ["planned_rain", "random_rain"] and rain_start_lap > 0:
		if current_lap == rain_start_lap - 1 and not _warned_upcoming:
			_warned_upcoming = true
			last_warning_voice_id = "weather_rain_soon"
			weather_warning.emit("На следующем круге ожидается дождь! Готовь пит-стоп на Intermediate.")
		if current_lap >= rain_start_lap and (rain_end_lap < 0 or current_lap <= rain_end_lap):
			_set_raining(true)
		elif rain_end_lap > 0 and current_lap > rain_end_lap:
			_set_raining(false)


func force_rain(enable: bool) -> void:
	_set_raining(enable)


func _set_raining(enable: bool) -> void:
	if is_raining == enable:
		return
	is_raining = enable
	forecast_rain_pct = 100 if enable else 15
	rain_state_changed.emit(is_raining)
	if is_raining:
		last_warning_voice_id = "weather_rain_now"
		weather_warning.emit("Пошёл дождь! Слики теряют сцепление — пора на Intermediate [P -> 4]!")
	else:
		last_warning_voice_id = "weather_dry"
		weather_warning.emit("Дождь прекратился, трасса начинает подсыхать.")


func update_weather(delta: float) -> void:
	if is_raining:
		track_wetness = move_toward(track_wetness, 1.0, delta * 0.045)
	else:
		track_wetness = move_toward(track_wetness, 0.0, delta * 0.028)


func apply_environment_wetness(env: Environment, preset_cfg: Dictionary, base_fog_density: float = -1.0) -> void:
	if env == null:
		return
	var w := clampf(track_wetness, 0.0, 1.0)
	var ssr_allowed := bool(preset_cfg.get("ssr", false))
	var ssr_always := bool(preset_cfg.get("ssr_always_on", false))
	var want_ssr := ssr_allowed and (ssr_always or w > 0.08)
	env.ssr_enabled = want_ssr
	if want_ssr:
		var base_steps := int(preset_cfg.get("ssr_max_steps", 32))
		env.ssr_max_steps = clampi(base_steps, 16, 64)
		env.ssr_fade_in = lerpf(0.18, 0.10, w)
		env.ssr_fade_out = lerpf(2.2, 1.6, w)
		env.ssr_depth_tolerance = 0.25
	if base_fog_density >= 0.0:
		env.fog_density = lerpf(base_fog_density, base_fog_density * 1.85 + 0.00035, w)


func apply_road_wetness(track: TrackBuilder) -> void:
	if track == null:
		return
	track.set_wetness_visual(clampf(track_wetness * wetness_visual_scale, 0.0, 1.0))
