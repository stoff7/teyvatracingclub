extends Node
## Менеджер музыки и звуковых эффектов с настройками громкости и безопасным пропуском отсутствующих файлов.

var master_volume: float = 0.85
var music_volume: float = 0.70
var sfx_volume: float = 0.85

var _music_player: AudioStreamPlayer
var _sfx_player: AudioStreamPlayer
var _current_music_path: String = ""


func _ready() -> void:
	_music_player = AudioStreamPlayer.new()
	_sfx_player = AudioStreamPlayer.new()
	add_child(_music_player)
	add_child(_sfx_player)
	apply_volumes()


func apply_volumes() -> void:
	var bus_idx := AudioServer.get_bus_index("Master")
	if bus_idx >= 0:
		var m := clampf(master_volume, 0.0, 1.0)
		AudioServer.set_bus_mute(bus_idx, m <= 0.005)
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(maxf(0.001, m)))
	if _music_player != null:
		var mv := clampf(music_volume, 0.0, 1.0)
		_music_player.volume_db = -80.0 if mv <= 0.005 else linear_to_db(mv * 0.65)
	if _sfx_player != null:
		var sv := clampf(sfx_volume, 0.0, 1.0)
		_sfx_player.volume_db = -80.0 if sv <= 0.005 else linear_to_db(sv)


func play_music(path: String, _volume_db: float = -8.0) -> void:
	if path == _current_music_path and _music_player.playing:
		return
	if not ResourceLoader.exists(path):
		return
	var stream: Variant = load(path)
	if stream is AudioStream:
		_current_music_path = path
		_music_player.stream = stream
		apply_volumes()
		_music_player.play()


func stop_music() -> void:
	_current_music_path = ""
	_music_player.stop()


func play_sfx(path: String, _volume_db: float = -4.0) -> void:
	if not ResourceLoader.exists(path):
		return
	var stream: Variant = load(path)
	if stream is AudioStream:
		var play_stream: AudioStream = stream as AudioStream
		if play_stream is AudioStreamWAV:
			var wav := (play_stream as AudioStreamWAV).duplicate() as AudioStreamWAV
			if wav != null:
				wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
				play_stream = wav
		_sfx_player.stream = play_stream
		apply_volumes()
		_sfx_player.play()
