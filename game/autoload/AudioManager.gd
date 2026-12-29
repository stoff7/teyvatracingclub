extends Node
## Полифонический менеджер музыки, джинглов, SFX и динамических лупов на звуковых шинах.

const SFX_POOL_SIZE: int = 8
const BUS_NAMES: Array[String] = ["Master", "Music", "SFX", "Engine", "UI", "Jingles"]
const FEMALE_ENGINEER_TEAMS: Array[String] = ["narukami_electro", "fontaine_arrows", "red_boar", "nodkrai_gp"]

var master_volume: float = 0.85
var music_volume: float = 0.70
var sfx_volume: float = 0.85
var engine_volume: float = 0.85
var ui_volume: float = 0.85
var jingles_volume: float = 0.85

var _music_player: AudioStreamPlayer
var _jingle_player: AudioStreamPlayer
var _radio_player: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_rr_idx: int = 0
var _loop_players: Dictionary = {} # String channel -> {"player": AudioStreamPlayer, "path": String, "level": float}
var _stream_cache: Dictionary = {} # String path -> AudioStream

var _current_music_path: String = ""
var _jingle_duck_mult: float = 1.0
var _jingle_volume_scale: float = 1.0
var _last_ui_click_ms: int = -1000
var _last_ui_hover_ms: int = -1000
var _window_unfocused: bool = false
var _master_pause_lpf: AudioEffectLowPassFilter = null
var _master_lpf_idx: int = -1
var _prank_volume_override: bool = false


static func perceptual_volume_db(linear_v: float) -> float:
	var v := clampf(linear_v, 0.0, 1.0)
	if v <= 0.005:
		return -80.0
	return linear_to_db(v * v)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_audio_buses()

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.bus = "Music"
	add_child(_music_player)

	_jingle_player = AudioStreamPlayer.new()
	_jingle_player.name = "JinglePlayer"
	_jingle_player.bus = "Jingles"
	add_child(_jingle_player)

	_radio_player = AudioStreamPlayer.new()
	_radio_player.name = "RadioPlayer"
	_radio_player.bus = "SFX"
	add_child(_radio_player)

	for i: int in range(SFX_POOL_SIZE):
		var sp := AudioStreamPlayer.new()
		sp.name = "SFXPool_%d" % i
		sp.bus = "SFX"
		add_child(sp)
		_sfx_pool.append(sp)

	apply_volumes()


func _ensure_audio_buses() -> void:
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		_master_lpf_idx = -1
		for ei: int in range(AudioServer.get_bus_effect_count(master_idx)):
			var eff := AudioServer.get_bus_effect(master_idx, ei)
			if eff is AudioEffectLowPassFilter:
				_master_pause_lpf = eff as AudioEffectLowPassFilter
				_master_lpf_idx = ei
				break
		if _master_pause_lpf == null:
			var lpf := AudioEffectLowPassFilter.new()
			lpf.cutoff_hz = 650.0
			lpf.resonance = 0.45
			AudioServer.add_bus_effect(master_idx, lpf)
			_master_pause_lpf = lpf
			_master_lpf_idx = AudioServer.get_bus_effect_count(master_idx) - 1
		AudioServer.set_bus_effect_enabled(master_idx, _master_lpf_idx, false)

	for bus_name: String in ["Music", "SFX", "Engine", "UI", "Jingles"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_window_unfocused = true
		apply_volumes()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_window_unfocused = false
		apply_volumes()


func _exit_tree() -> void:
	_prank_volume_override = false
	if _music_player != null:
		_music_player.stop()
		_music_player.stream = null
	if _jingle_player != null:
		_jingle_player.stop()
		_jingle_player.stream = null
	if _radio_player != null:
		_radio_player.stop()
		_radio_player.stream = null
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
	var radio_active := _radio_player != null and _radio_player.playing
	var target_duck := 0.28 if (jingle_active or radio_active) else 1.0
	if not is_equal_approx(_jingle_duck_mult, target_duck):
		var rate := 8.0 if (jingle_active or radio_active) else 2.6
		_jingle_duck_mult = move_toward(_jingle_duck_mult, target_duck, delta * rate)
		_apply_music_volume()

	var is_paused := get_tree() != null and get_tree().paused
	if _master_lpf_idx >= 0:
		AudioServer.set_bus_effect_enabled(0, _master_lpf_idx, is_paused)
	for ch_v: Variant in _loop_players.keys():
		var info: Dictionary = _loop_players[ch_v]
		var lp := info.get("player") as AudioStreamPlayer
		if lp == null:
			continue
		var lvl := float(info.get("level", 0.0))
		if lvl <= 0.01:
			lp.volume_db = -80.0
		elif is_paused:
			lp.volume_db = _compute_sfx_db(lvl, -18.0)
		else:
			lp.volume_db = _compute_sfx_db(lvl, 0.0)


func set_prank_max_volume(enabled: bool) -> void:
	_prank_volume_override = enabled
	apply_volumes()


func apply_volumes() -> void:
	if _prank_volume_override:
		_apply_bus_volume("Master", 1.0, _window_unfocused)
		_apply_bus_volume("Music", 1.0, false)
		_apply_bus_volume("SFX", 1.0, false)
	else:
		_apply_bus_volume("Master", master_volume, _window_unfocused or master_volume <= 0.005)
		_apply_bus_volume("Music", music_volume, music_volume <= 0.005)
		_apply_bus_volume("SFX", sfx_volume, sfx_volume <= 0.005)
	_apply_bus_volume("Engine", engine_volume, engine_volume <= 0.005)
	_apply_bus_volume("UI", ui_volume, ui_volume <= 0.005)
	_apply_bus_volume("Jingles", jingles_volume, jingles_volume <= 0.005)

	_apply_music_volume()
	if _jingle_player != null:
		var jv := clampf(0.95 * _jingle_volume_scale, 0.0, 1.3)
		_jingle_player.volume_db = linear_to_db(maxf(0.001, jv))


func _apply_bus_volume(bus_name: String, vol: float, force_mute: bool) -> void:
	var bus_idx := AudioServer.get_bus_index(bus_name)
	if bus_idx < 0:
		return
	AudioServer.set_bus_mute(bus_idx, force_mute)
	AudioServer.set_bus_volume_db(bus_idx, perceptual_volume_db(vol))


func _apply_music_volume() -> void:
	if _music_player == null:
		return
	if _prank_volume_override:
		_music_player.volume_db = 3.0
		return
	_music_player.volume_db = linear_to_db(maxf(0.001, 0.62 * _jingle_duck_mult))


func _compute_sfx_db(linear_scale: float, db_offset: float) -> float:
	if linear_scale <= 0.005:
		return -80.0
	return linear_to_db(maxf(0.001, linear_scale)) + db_offset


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


static func resolve_radio_candidates(
	voice_id: String,
	team_id: String = "",
	speaker_role: String = "engineer",
	fallback_voice_id: String = ""
) -> Array[String]:
	var out: Array[String] = []
	var ids: Array[String] = []
	if voice_id.strip_edges() != "":
		ids.append(voice_id.strip_edges())
	if fallback_voice_id.strip_edges() != "" and fallback_voice_id.strip_edges() != voice_id.strip_edges():
		ids.append(fallback_voice_id.strip_edges())
	if ids.is_empty():
		return out

	var folders: Array[String] = []
	if speaker_role == "steward":
		folders.append("steward")
		folders.append("common")
	else:
		if team_id.strip_edges() != "":
			folders.append(team_id.strip_edges())
		folders.append("engineer_f" if FEMALE_ENGINEER_TEAMS.has(team_id) else "engineer_m")
		folders.append("common")

	for vid: String in ids:
		for folder: String in folders:
			for ext: String in ["ogg", "wav"]:
				var p := "res://assets/audio/radio/%s/%s.%s" % [folder, vid, ext]
				if not out.has(p):
					out.append(p)
	return out


func play_radio_voice(
	voice_id: String,
	team_id: String = "",
	speaker_role: String = "engineer",
	fallback_voice_id: String = ""
) -> float:
	if _radio_player == null or voice_id.strip_edges() == "":
		return 0.0
	var candidates := resolve_radio_candidates(voice_id, team_id, speaker_role, fallback_voice_id)
	for path: String in candidates:
		if not ResourceLoader.exists(path):
			continue
		var stream := _load_cached_stream(path)
		if stream == null:
			continue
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
		_radio_player.stream = play_stream
		_radio_player.volume_db = 2.0
		_radio_player.play()
		return maxf(0.0, play_stream.get_length())
	return 0.0


func stop_radio_voice() -> void:
	if _radio_player != null:
		_radio_player.stop()


func play_sfx(path: String, volume_db_offset: float = 0.0, pitch_scale: float = 1.0, bus_name: String = "SFX") -> void:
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

	chosen.bus = bus_name if AudioServer.get_bus_index(bus_name) >= 0 else "SFX"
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
		lp.bus = "SFX"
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
	lp.volume_db = _compute_sfx_db(clamped_lvl, -18.0 if is_paused else 0.0)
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
	play_sfx("res://assets/audio/sfx/ui_click.wav", -6.0, randf_range(0.97, 1.03), "UI")


func play_ui_hover() -> void:
	var now_ms := Time.get_ticks_msec()
	if (now_ms - _last_ui_hover_ms) < 60:
		return
	_last_ui_hover_ms = now_ms
	play_sfx("res://assets/audio/sfx/ui_hover.wav", -14.0, randf_range(0.98, 1.04), "UI")
