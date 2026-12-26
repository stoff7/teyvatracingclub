extends Node
## Менеджер логов с понятным путём сохранения на macOS и Windows и авто-flush при крашах.

const MAX_SESSION_LOGS: int = 10

var _log_dir: String = ""
var _latest_path: String = ""
var _session_path: String = ""
var _latest_file: FileAccess = null
var _session_file: FileAccess = null
var _ready_done: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_init_log_files()
	_write_header()


func _init_log_files() -> void:
	var candidates: Array[String] = []
	var docs_dir := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if docs_dir != "":
		candidates.append(docs_dir.path_join("TeyvatRacingClub/logs"))
	candidates.append(ProjectSettings.globalize_path("user://logs"))

	for dir_path: String in candidates:
		DirAccess.make_dir_recursive_absolute(dir_path)
		var probe_path := dir_path.path_join("session_latest.log")
		var probe := FileAccess.open(probe_path, FileAccess.WRITE)
		if probe != null:
			_log_dir = dir_path
			_latest_path = probe_path
			_latest_file = probe
			break

	if _log_dir == "":
		return

	var stamp := Time.get_datetime_string_from_system(false, false).replace(":", "-").replace("T", "_")
	_session_path = _log_dir.path_join("session_%s.log" % stamp)
	_session_file = FileAccess.open(_session_path, FileAccess.WRITE)
	_rotate_old_logs()
	_ready_done = true


func _rotate_old_logs() -> void:
	var da := DirAccess.open(_log_dir)
	if da == null:
		return
	var files: Array[String] = []
	da.list_dir_begin()
	var fn := da.get_next()
	while fn != "":
		if not da.current_is_dir() and fn.begins_with("session_") and fn.ends_with(".log") and fn != "session_latest.log":
			files.append(fn)
		fn = da.get_next()
	da.list_dir_end()
	files.sort()
	while files.size() > MAX_SESSION_LOGS:
		var old_name: String = files.pop_front()
		DirAccess.remove_absolute(_log_dir.path_join(old_name))


func _write_header() -> void:
	if not _ready_done:
		return
	var ver := Engine.get_version_info()
	var ver_str := "%d.%d.%d-%s" % [int(ver.get("major", 4)), int(ver.get("minor", 8)), int(ver.get("patch", 0)), str(ver.get("status", "stable"))]
	var gpu := "headless"
	if DisplayServer.get_name() != "headless":
		gpu = RenderingServer.get_video_adapter_name()
	info("System", "=== Teyvat Racing Club Session Start ===")
	info("System", "OS: %s | Engine: Godot %s | Display: %s | GPU: %s" % [OS.get_name(), ver_str, DisplayServer.get_name(), gpu])
	info("System", "Log dir: %s" % _log_dir)
	info("System", "Engine log: %s" % ProjectSettings.globalize_path("user://logs/godot_engine.log"))
	if DisplayServer.get_name() != "headless":
		var sz := DisplayServer.window_get_size()
		info("System", "Window size: %dx%d" % [sz.x, sz.y])


func _notification(what: int) -> void:
	if what == NOTIFICATION_CRASH:
		error("System", "NOTIFICATION_CRASH received! Last logs flushed.")
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		info("System", "Window close requested.")


func _exit_tree() -> void:
	if _ready_done:
		info("System", "=== Session End ===")
	if _latest_file != null:
		_latest_file.flush()
		_latest_file = null
	if _session_file != null:
		_session_file.flush()
		_session_file = null


func info(tag: String, msg: String) -> void:
	_write_line("INFO", tag, msg)


func warn(tag: String, msg: String) -> void:
	_write_line("WARN", tag, msg)


func error(tag: String, msg: String) -> void:
	_write_line("ERROR", tag, msg)


func _write_line(level: String, tag: String, msg: String) -> void:
	var ts := Time.get_time_string_from_system(false)
	var line := "[%s] [%s] [%s] %s" % [ts, level, tag, msg]
	if _latest_file != null:
		_latest_file.store_line(line)
		_latest_file.flush()
	if _session_file != null:
		_session_file.store_line(line)
		_session_file.flush()


func get_log_dir() -> String:
	return _log_dir


func get_latest_log_path() -> String:
	return _latest_path


func open_log_folder() -> void:
	if _log_dir == "" or DisplayServer.get_name() == "headless":
		return
	OS.shell_open("file://" + _log_dir)
