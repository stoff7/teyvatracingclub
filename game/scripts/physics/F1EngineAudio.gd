class_name F1EngineAudio
extends Node
## Многослойный синтез звука двигателя F1: 3 слоя оборотов, динамический Low-Pass фильтр и переключения передач.

const ENGINE_BUS := "Engine"

var _idle_player: AudioStreamPlayer
var _mid_player: AudioStreamPlayer
var _high_player: AudioStreamPlayer
var _shift_player: AudioStreamPlayer
var _lpf_effect: AudioEffectLowPassFilter

var _shift_up_stream: AudioStream
var _shift_down_stream: AudioStream

var _rpm_smooth: float = 0.15
var _throttle_smooth: float = 0.0
var _prev_gear_num: int = 0
var _upshift_cut_timer: float = 0.0
var _downshift_blip_timer: float = 0.0
var _configured: bool = false


func setup() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_engine_bus()

	var idle_s := _prepare_loop_stream("res://assets/audio/sfx/engine_idle.wav")
	if idle_s == null:
		idle_s = _prepare_loop_stream("res://assets/audio/sfx/engine_loop.wav")
	var mid_s := _prepare_loop_stream("res://assets/audio/sfx/engine_mid.wav")
	if mid_s == null:
		mid_s = _prepare_loop_stream("res://assets/audio/sfx/engine_loop.wav")
	var high_s := _prepare_loop_stream("res://assets/audio/sfx/engine_high.wav")
	if high_s == null:
		high_s = _prepare_loop_stream("res://assets/audio/sfx/engine_loop.wav")

	if idle_s == null and mid_s == null and high_s == null:
		_configured = false
		return

	_idle_player = _make_bus_player(idle_s)
	_mid_player = _make_bus_player(mid_s)
	_high_player = _make_bus_player(high_s)
	_idle_player.play()
	_mid_player.play()
	_high_player.play()

	_shift_up_stream = _prepare_oneshot_stream("res://assets/audio/sfx/engine_shift_up.wav")
	_shift_down_stream = _prepare_oneshot_stream("res://assets/audio/sfx/engine_shift_down.wav")
	_shift_player = AudioStreamPlayer.new()
	_shift_player.bus = ENGINE_BUS
	_shift_player.volume_db = -80.0
	add_child(_shift_player)

	_configured = true


func _ensure_engine_bus() -> void:
	var bus_idx := AudioServer.get_bus_index(ENGINE_BUS)
	if bus_idx < 0:
		AudioServer.add_bus()
		bus_idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus_idx, ENGINE_BUS)
		AudioServer.set_bus_send(bus_idx, "Master")

		var lpf := AudioEffectLowPassFilter.new()
		lpf.cutoff_hz = 1200.0
		lpf.resonance = 0.55
		AudioServer.add_bus_effect(bus_idx, lpf)
		_lpf_effect = lpf

		var comp := AudioEffectCompressor.new()
		comp.threshold = -6.0
		comp.ratio = 3.0
		comp.attack_us = 2000.0
		comp.release_ms = 80.0
		AudioServer.add_bus_effect(bus_idx, comp)
	else:
		for ei: int in range(AudioServer.get_bus_effect_count(bus_idx)):
			var eff := AudioServer.get_bus_effect(bus_idx, ei)
			if eff is AudioEffectLowPassFilter:
				_lpf_effect = eff as AudioEffectLowPassFilter
				break
		if _lpf_effect == null:
			var lpf := AudioEffectLowPassFilter.new()
			lpf.cutoff_hz = 1200.0
			lpf.resonance = 0.55
			AudioServer.add_bus_effect(bus_idx, lpf)
			_lpf_effect = lpf


func _make_bus_player(stream: AudioStream) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = ENGINE_BUS
	p.stream = stream
	p.volume_db = -80.0
	add_child(p)
	return p


func _prepare_loop_stream(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var stream: Variant = load(path)
	if not (stream is AudioStream):
		return null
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
	return play_stream


func _prepare_oneshot_stream(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var stream: Variant = load(path)
	if not (stream is AudioStream):
		return null
	var play_stream: AudioStream = stream as AudioStream
	if play_stream is AudioStreamWAV:
		var wav := (play_stream as AudioStreamWAV).duplicate() as AudioStreamWAV
		if wav != null:
			wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
			play_stream = wav
	return play_stream


func _process(_delta: float) -> void:
	if not _configured:
		return
	var is_paused := get_tree() != null and get_tree().paused
	for p: AudioStreamPlayer in [_idle_player, _mid_player, _high_player, _shift_player]:
		if p != null:
			p.stream_paused = is_paused


func update_engine(
	delta: float,
	rpm_ratio: float,
	throttle_val: float,
	brake_val: float,
	gear_str: String,
	ers_active: bool,
	speed_kmh: float
) -> void:
	if not _configured:
		return

	_rpm_smooth = lerpf(_rpm_smooth, clampf(rpm_ratio, 0.05, 1.05), clampf(delta * 16.0, 0.0, 1.0))
	_throttle_smooth = lerpf(_throttle_smooth, clampf(throttle_val, 0.0, 1.0), clampf(delta * 12.0, 0.0, 1.0))

	var sfx_vol := 0.85
	var am := get_node_or_null("/root/AudioManager")
	if am != null:
		sfx_vol = clampf(float(am.get("sfx_volume")), 0.0, 1.0)

	# Отслеживание переключения передач
	var g_num := int(gear_str) if gear_str.is_valid_int() else 0
	if g_num >= 1 and _prev_gear_num >= 1 and g_num != _prev_gear_num and speed_kmh > 25.0:
		if g_num > _prev_gear_num:
			_upshift_cut_timer = 0.055
			if _shift_player != null and _shift_up_stream != null and sfx_vol > 0.005:
				_shift_player.stream = _shift_up_stream
				_shift_player.pitch_scale = 0.95 + _rpm_smooth * 0.15
				_shift_player.volume_db = linear_to_db(sfx_vol * 0.42)
				_shift_player.play()
		else:
			_downshift_blip_timer = 0.12
			if _shift_player != null and _shift_down_stream != null and sfx_vol > 0.005:
				_shift_player.stream = _shift_down_stream
				_shift_player.pitch_scale = 0.90 + _rpm_smooth * 0.25
				_shift_player.volume_db = linear_to_db(sfx_vol * 0.38)
				_shift_player.play()
	_prev_gear_num = g_num

	_upshift_cut_timer = maxf(0.0, _upshift_cut_timer - delta)
	_downshift_blip_timer = maxf(0.0, _downshift_blip_timer - delta)

	# Равномощностный кроссфейд 3 слоёв по оборотам
	var r := clampf(_rpm_smooth + (_downshift_blip_timer * 0.9), 0.0, 1.05)
	var w_idle := clampf(1.0 - maxf(0.0, r - 0.18) / 0.30, 0.0, 1.0)
	var w_mid := clampf(1.0 - absf(r - 0.50) / 0.34, 0.0, 1.0)
	var w_high := clampf((r - 0.52) / 0.32, 0.0, 1.0)
	var norm_denom := sqrt(maxf(0.001, w_idle * w_idle + w_mid * w_mid + w_high * w_high))
	w_idle /= norm_denom
	w_mid /= norm_denom
	w_high /= norm_denom

	if _idle_player != null:
		_idle_player.pitch_scale = lerpf(0.84, 1.32, clampf(r / 0.48, 0.0, 1.0))
	if _mid_player != null:
		_mid_player.pitch_scale = lerpf(0.78, 1.34, clampf((r - 0.15) / 0.70, 0.0, 1.0))
	if _high_player != null:
		_high_player.pitch_scale = lerpf(0.82, 1.30, clampf((r - 0.45) / 0.58, 0.0, 1.0))

	var load_gain := lerpf(0.32, 0.92, _throttle_smooth) * (1.08 if ers_active else 1.0)
	if brake_val > 0.2 and speed_kmh > 40.0:
		load_gain = maxf(load_gain, 0.46)
	if _upshift_cut_timer > 0.0:
		load_gain *= 0.42

	var master_lin := sfx_vol * 0.34 * load_gain
	_set_player_lin_vol(_idle_player, master_lin * w_idle)
	_set_player_lin_vol(_mid_player, master_lin * w_mid)
	_set_player_lin_vol(_high_player, master_lin * w_high)

	if _lpf_effect != null:
		var target_cutoff := lerpf(780.0, 6200.0, clampf(_throttle_smooth * 0.65 + r * 0.35, 0.0, 1.0))
		if ers_active:
			target_cutoff += 1400.0
		elif _throttle_smooth < 0.12:
			target_cutoff = minf(target_cutoff, 1100.0)
		_lpf_effect.cutoff_hz = lerpf(_lpf_effect.cutoff_hz, clampf(target_cutoff, 650.0, 8200.0), clampf(delta * 14.0, 0.0, 1.0))


func _set_player_lin_vol(player: AudioStreamPlayer, lin: float) -> void:
	if player == null:
		return
	player.volume_db = -80.0 if lin <= 0.001 else linear_to_db(lin)
