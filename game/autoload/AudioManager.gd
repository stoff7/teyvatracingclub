extends Node
## Полифонический менеджер музыки, мем-джинглов, SFX и динамических лупов с безопасным пропуском отсутствующих файлов.

const SFX_POOL_SIZE: int = 8

var master_volume: float = 0.85
var music_volume: float = 0.70
var sfx_volume: float = 0.85

var _music_player: AudioStreamPlayer
var _jingle_player: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_rr_idx: int = 0
var _loop_players: Dictionary = {} # String channel -> {"player": AudioStreamPlayer, "path": String, "level": float}
var _stream_cache: Dictionary = {} # String path -> AudioStream

var _current_music_path: String = ""
var _jingle_duck_mult: float = 1.0
var _jingle_volume_scale: float = 1.0
var _last_ui_click_ms: int = -1000
var _last_ui_hover_ms: int = -1000


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	add_child(_music_player)

	_jingle_player = AudioStreamPlayer.new()
	_jingle_player.name = "JinglePlayer"
	add_child(_jingle_player)

	for i: int in range(SFX_POOL_SIZE):
		var sp := AudioStreamPlayer.new()
		sp.name = "SFXPool_%d" % i
		add_child(sp)
		_sfx_pool.append(sp)

	apply_volumes()


func _exit_tree() -> void:
	if _music_player != null:
		_music_player.stop()
		_music_player.stream = null
	if _jingle_player != null:
		_jingle_player.stop()
		_jingle_player.stream = null
	for sp: AudioStreamPlayer in _sfx_pool:
		sp.stop()
		sp.stream = null
	for ch_v: Variant in _loop_players.keys():
		var info: Dictionary = _loop_players[ch_v]
		var lp := info.get("player") as AudioStreamPlayer
		if lp != null:
			lp.stop()
			lp.stream = null
	_loop_players.clear()
	_stream_cache.clear()


func _process(delta: float) -> void:
	var jingle_active := _jingle_player != null and _jingle_player.playing
	var target_duck := 0.28 if jingle_active else 1.0
	if not is_equal_approx(_jingle_duck_mult, target_duck):
		var rate := 8.0 if jingle_active else 2.6
		_jingle_duck_mult = move_toward(_jingle_duck_mult, target_duck, delta * rate)
		_apply_music_volume()

	var is_paused := get_tree() != null and get_tree().paused
	for ch_v: Variant in _loop_players.keys():
		var info: Dictionary = _loop_players[ch_v]
		var lp := info.get("player") as AudioStreamPlayer
		if lp == null:
			continue
		if is_paused:
			lp.volume_db = -80.0
		else:
			var lvl := float(info.get("level", 0.0))
			lp.volume_db = _compute_sfx_db(lvl, 0.0) if lvl > 0.01 else -80.0


func apply_volumes() -> void:
	var bus_idx := AudioServer.get_bus_index("Master")
	if bus_idx >= 0:
		var m := clampf(master_volume, 0.0, 1.0)
		AudioServer.set_bus_mute(bus_idx, m <= 0.005)
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(maxf(0.001, m)))
	_apply_music_volume()
	if _jingle_player != null:
		var jv := clampf(sfx_volume * 0.95 * _jingle_volume_scale, 0.0, 1.2)
		_jingle_player.volume_db = -80.0 if sfx_volume <= 0.005 else linear_to_db(maxf(0.001, jv))


func _apply_music_volume() -> void:
	if _music_player == null:
		return
	var mv := clampf(music_volume, 0.0, 1.0)
	if mv <= 0.005:
		_music_player.volume_db = -80.0
	else:
		_music_player.volume_db = linear_to_db(maxf(0.001, mv * 0.62 * _jingle_duck_mult))


func _compute_sfx_db(linear_scale: float, db_offset: float) -> float:
	var sv := clampf(sfx_volume, 0.0, 1.0)
	if sv <= 0.005 or linear_scale <= 0.005:
		return -80.0
	return linear_to_db(maxf(0.001, sv * linear_scale)) + db_offset


func _load_cached_stream(path: String) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path] as AudioStream
	if not ResourceLoader.exists(path):
		return null
	var loaded: Variant = load(path)
	if loaded is AudioStream:
		var stream := loaded as AudioStream
		_stream_cache[path] = stream
		return stream
	return null


func play_music(path: String, _volume_db: float = -8.0) -> void:
	if path == _current_music_path and _music_player != null and _music_player.playing:
		return
	var stream := _load_cached_stream(path)
	if stream == null:
		return
	var play_stream := stream
	if play_stream is AudioStreamOggVorbis:
		var ogg := (play_stream as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
		if ogg != null:
			ogg.loop = true
			play_stream = ogg
	elif play_stream is AudioStreamWAV:
		var wav := (play_stream as AudioStreamWAV).duplicate() as AudioStreamWAV
		if wav != null and wav.format == AudioStreamWAV.FORMAT_16_BITS and wav.mix_rate > 0:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = maxi(1, int(round(wav.get_length() * float(wav.mix_rate))))
			play_stream = wav
	_current_music_path = path
	_music_player.stream = play_stream
	apply_volumes()
	_music_player.play()


func stop_music() -> void:
	_current_music_path = ""
	if _music_player != null:
		_music_player.stop()


func play_jingle(path: String, volume_scale: float = 1.0) -> void:
	var stream := _load_cached_stream(path)
	if stream == null or _jingle_player == null:
		return
	var play_stream := stream
	if play_stream is AudioStreamOggVorbis:
		var ogg := (play_stream as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
		if ogg != null:
			ogg.loop = false
			play_stream = ogg
	elif play_stream is AudioStreamWAV:
		var wav := (play_stream as AudioStreamWAV).duplicate() as AudioStreamWAV
		if wav != null:
			wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
			play_stream = wav
	_jingle_volume_scale = clampf(volume_scale, 0.2, 1.3)
	_jingle_player.stream = play_stream
	apply_volumes()
	_jingle_player.play()


func stop_jingle() -> void:
	if _jingle_player != null:
		_jingle_player.stop()
	_jingle_duck_mult = 1.0
	_apply_music_volume()


func play_sfx(path: String, volume_db_offset: float = 0.0, pitch_scale: float = 1.0) -> void:
	if _sfx_pool.is_empty():
		return
	var stream := _load_cached_stream(path)
	if stream == null:
		return
	var play_stream: AudioStream = stream
	if play_stream is AudioStreamWAV:
		var wav := (play_stream as AudioStreamWAV).duplicate() as AudioStreamWAV
		if wav != null:
			wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
			play_stream = wav
	elif play_stream is AudioStreamOggVorbis:
		var ogg := (play_stream as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
		if ogg != null:
			ogg.loop = false
			play_stream = ogg

	var chosen: AudioStreamPlayer = null
	for sp: AudioStreamPlayer in _sfx_pool:
		if not sp.playing:
			chosen = sp
			break
	if chosen == null:
		chosen = _sfx_pool[_sfx_rr_idx % _sfx_pool.size()]
		_sfx_rr_idx = (_sfx_rr_idx + 1) % _sfx_pool.size()

	chosen.stream = play_stream
	chosen.pitch_scale = clampf(pitch_scale, 0.5, 2.0)
	chosen.volume_db = _compute_sfx_db(1.0, volume_db_offset)
	chosen.play()


func update_loop_sfx(channel: String, path: String, level: float, pitch: float = 1.0) -> void:
	var clamped_lvl := clampf(level, 0.0, 1.5)
	if not _loop_players.has(channel):
		if clamped_lvl <= 0.01:
			return
		var stream := _load_cached_stream(path)
		if stream == null:
			return
		var play_stream := stream
		if play_stream is AudioStreamWAV:
			var wav := (play_stream as AudioStreamWAV).duplicate() as AudioStreamWAV
			if wav != null and wav.format == AudioStreamWAV.FORMAT_16_BITS and wav.mix_rate > 0:
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				wav.loop_begin = 0
				wav.loop_end = maxi(1, int(round(wav.get_length() * float(wav.mix_rate))))
				play_stream = wav
		var lp := AudioStreamPlayer.new()
		lp.name = "LoopSFX_%s" % channel
		lp.stream = play_stream
		lp.volume_db = -80.0
		add_child(lp)
		_loop_players[channel] = {"player": lp, "path": path, "level": 0.0}

	var info: Dictionary = _loop_players[channel]
	var lp := info.get("player") as AudioStreamPlayer
	if lp == null:
		return
	info["level"] = clamped_lvl
	if clamped_lvl <= 0.01:
		lp.volume_db = -80.0
		if lp.playing:
			lp.stop()
		return
	lp.pitch_scale = clampf(pitch, 0.5, 2.0)
	var is_paused := get_tree() != null and get_tree().paused
	lp.volume_db = -80.0 if is_paused else _compute_sfx_db(clamped_lvl, 0.0)
	if not lp.playing:
		lp.play()


func stop_loop_sfx(channel: String) -> void:
	if not _loop_players.has(channel):
		return
	var info: Dictionary = _loop_players[channel]
	var lp := info.get("player") as AudioStreamPlayer
	info["level"] = 0.0
	if lp != null and lp.playing:
		lp.stop()


func stop_all_loops() -> void:
	for ch_v: Variant in _loop_players.keys():
		stop_loop_sfx(str(ch_v))


func play_ui_click() -> void:
	var now_ms := Time.get_ticks_msec()
	if (now_ms - _last_ui_click_ms) < 40:
		return
	_last_ui_click_ms = now_ms
	play_sfx("res://assets/audio/sfx/ui_click.wav", -6.0, randf_range(0.97, 1.03))


func play_ui_hover() -> void:
	var now_ms := Time.get_ticks_msec()
	if (now_ms - _last_ui_hover_ms) < 60:
		return
	_last_ui_hover_ms = now_ms
	play_sfx("res://assets/audio/sfx/ui_hover.wav", -14.0, randf_range(0.98, 1.04))
