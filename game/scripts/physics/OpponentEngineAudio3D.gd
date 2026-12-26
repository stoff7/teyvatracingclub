class_name OpponentEngineAudio3D
extends AudioStreamPlayer3D
## Позиционный 3D-звук двигателя соперника (ИИ или сетевого игрока) с эффектом Доплера.

var _configured: bool = false
var _active_slot: bool = false


func _ready() -> void:
	bus = "Engine"
	doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
	unit_size = 10.0
	max_distance = 95.0
	max_db = -4.0

	var src := _load_loop_stream("res://assets/audio/sfx/engine_mid.wav")
	if src == null:
		src = _load_loop_stream("res://assets/audio/sfx/engine_loop.wav")
	if src == null:
		_configured = false
		return

	stream = src
	volume_db = -80.0
	_configured = true


func _load_loop_stream(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var loaded: Variant = load(path)
	if not (loaded is AudioStream):
		return null
	var s := loaded as AudioStream
	if s is AudioStreamWAV:
		var wav_src := s as AudioStreamWAV
		if wav_src.loop_mode == AudioStreamWAV.LOOP_DISABLED and wav_src.format == AudioStreamWAV.FORMAT_16_BITS and wav_src.mix_rate > 0:
			var wav := wav_src.duplicate() as AudioStreamWAV
			if wav != null:
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				wav.loop_begin = 0
				wav.loop_end = maxi(1, int(round(wav.get_length() * float(wav.mix_rate))))
				return wav
	return s


func update_opponent_audio(speed_mps: float, active_slot: bool) -> void:
	_active_slot = active_slot
	if not _configured:
		return
	var is_paused := get_tree() != null and get_tree().paused
	if not active_slot or speed_mps < 2.0 or is_paused:
		if playing:
			stop()
		return
	pitch_scale = clampf(0.68 + (speed_mps / 85.0) * 0.92, 0.65, 1.75)
	volume_db = lerpf(-18.0, -5.0, clampf(speed_mps / 75.0, 0.0, 1.0))
	if not playing:
		play()
