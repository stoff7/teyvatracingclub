class_name DrivatarSystem
extends RefCounted
## Компактный рекордер и загрузчик профилей пилотажа (trc_drivatar_v1).

const SCHEMA_VERSION: String = "trc_drivatar_v1"
const SAMPLE_COUNT: int = 200

static var _profile_cache: Dictionary = {}


static func get_telemetry_dir() -> String:
	return ProjectSettings.globalize_path("user://telemetry")


static func open_telemetry_folder() -> void:
	var dir_path := get_telemetry_dir()
	DirAccess.make_dir_recursive_absolute(dir_path)
	OS.shell_open(dir_path)


static func create_lap_recorder(track_id: String, pilot_name: String, compound: String, wetness: float) -> Dictionary:
	var bins: Array = []
	bins.resize(SAMPLE_COUNT)
	return {
		"track_id": track_id,
		"pilot": pilot_name if pilot_name.strip_edges() != "" else "Pilot",
		"compound": compound,
		"wetness": snappedf(wetness, 0.01),
		"bins": bins,
		"filled_count": 0,
	}


static func record_sample(rec: Dictionary, progress: float, lane_offset: float, speed_mps: float, brake_val: float) -> void:
	if rec.is_empty() or not rec.has("bins"):
		return
	var bins: Array = rec["bins"]
	if bins.size() != SAMPLE_COUNT:
		return
	var p := fposmod(progress, 1.0)
	var idx := clampi(int(floor(p * float(SAMPLE_COUNT))), 0, SAMPLE_COUNT - 1)
	if bins[idx] == null:
		rec["filled_count"] = int(rec.get("filled_count", 0)) + 1
	bins[idx] = [
		snappedf(float(idx) / float(SAMPLE_COUNT), 0.001),
		snappedf(lane_offset, 0.01),
		snappedf(speed_mps, 0.01),
		snappedf(clampf(brake_val, 0.0, 1.0), 0.01),
	]


static func build_profile_dict(rec: Dictionary, lap_time: float) -> Dictionary:
	if rec.is_empty() or lap_time < 8.0:
		return {}
	var filled := int(rec.get("filled_count", 0))
	if filled < int(float(SAMPLE_COUNT) * 0.65):
		return {}
	var bins: Array = rec["bins"]
	if bins.size() != SAMPLE_COUNT:
		return {}

	var samples: Array = []
	samples.resize(SAMPLE_COUNT)
	var valid_indices: Array[int] = []
	for i: int in range(SAMPLE_COUNT):
		if bins[i] is Array:
			samples[i] = bins[i]
			valid_indices.append(i)
	if valid_indices.is_empty():
		return {}

	# Интерполяция пропущенных бинов по ближайшим валидным соседям
	for i: int in range(SAMPLE_COUNT):
		if samples[i] is Array:
			continue
		var prev_i := -1
		var next_i := -1
		for d: int in range(1, SAMPLE_COUNT):
			var li := (i - d + SAMPLE_COUNT) % SAMPLE_COUNT
			if prev_i == -1 and bins[li] is Array:
				prev_i = li
			var ri := (i + d) % SAMPLE_COUNT
			if next_i == -1 and bins[ri] is Array:
				next_i = ri
			if prev_i != -1 and next_i != -1:
				break
		if prev_i == -1:
			prev_i = valid_indices[0]
		if next_i == -1:
			next_i = valid_indices[0]
		var pa: Array = bins[prev_i]
		var na: Array = bins[next_i]
		var span := float((next_i - prev_i + SAMPLE_COUNT) % SAMPLE_COUNT)
		var off := float((i - prev_i + SAMPLE_COUNT) % SAMPLE_COUNT)
		var t := (off / span) if span > 0.001 else 0.0
		samples[i] = [
			snappedf(float(i) / float(SAMPLE_COUNT), 0.001),
			snappedf(lerpf(float(pa[1]), float(na[1]), t), 0.01),
			snappedf(lerpf(float(pa[2]), float(na[2]), t), 0.01),
			snappedf(lerpf(float(pa[3]), float(na[3]), t), 0.01),
		]

	var brake_sum := 0.0
	var lane_abs_sum := 0.0
	var speed_sum := 0.0
	for s_v: Variant in samples:
		var sa: Array = s_v
		lane_abs_sum += absf(float(sa[1]))
		speed_sum += float(sa[2])
		brake_sum += float(sa[3])

	var n_f := float(SAMPLE_COUNT)
	return {
		"schema": SCHEMA_VERSION,
		"pilot": str(rec.get("pilot", "Pilot")),
		"track_id": str(rec.get("track_id", "")),
		"lap_time": snappedf(lap_time, 0.001),
		"compound": str(rec.get("compound", "medium")),
		"wetness": float(rec.get("wetness", 0.0)),
		"style": {
			"apex_hug": snappedf(clampf(lane_abs_sum / (n_f * 6.0), 0.0, 1.0), 0.01),
			"brake_ratio": snappedf(clampf(brake_sum / n_f, 0.0, 1.0), 0.01),
			"avg_speed": snappedf(speed_sum / n_f, 0.01),
		},
		"samples": samples,
	}


static func save_profile(profile: Dictionary, custom_dir: String = "") -> String:
	if profile.is_empty() or str(profile.get("schema", "")) != SCHEMA_VERSION:
		return ""
	var tid := str(profile.get("track_id", "")).strip_edges()
	if tid == "":
		return ""
	var raw_pilot := str(profile.get("pilot", "pilot")).to_lower()
	var safe_pilot := ""
	for i: int in range(raw_pilot.length()):
		var ch := raw_pilot[i]
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_":
			safe_pilot += ch
	if safe_pilot == "":
		safe_pilot = "pilot"
	var lap_ms := int(round(float(profile.get("lap_time", 0.0)) * 1000.0))
	var dir_path := custom_dir if custom_dir != "" else get_telemetry_dir()
	DirAccess.make_dir_recursive_absolute(dir_path)
	var file_path := dir_path.path_join("%s_%s_%dms.json" % [tid, safe_pilot, lap_ms])
	var f := FileAccess.open(file_path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(profile))
	f.close()
	_profile_cache.erase(tid)
	return file_path


static func _read_valid_profile(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return {}
	var d: Dictionary = parsed
	if str(d.get("schema", "")) != SCHEMA_VERSION:
		return {}
	var samples_v: Variant = d.get("samples", null)
	if not (samples_v is Array) or (samples_v as Array).size() < 20:
		return {}
	return d


static func load_track_drivatar(track_id: String) -> Dictionary:
	if track_id == "":
		return {}
	if _profile_cache.has(track_id):
		return _profile_cache[track_id] as Dictionary

	var res_path := "res://data/drivatars/%s.json" % track_id
	var prof := _read_valid_profile(res_path)
	if not prof.is_empty():
		_profile_cache[track_id] = prof
		return prof

	var best_prof: Dictionary = {}
	var best_time := 999999.0
	var tel_dir := get_telemetry_dir()
	if DirAccess.dir_exists_absolute(tel_dir):
		var d := DirAccess.open(tel_dir)
		if d != null:
			var prefix := "%s_" % track_id
			for fname: String in d.get_files():
				if fname.begins_with(prefix) and fname.ends_with(".json"):
					var cand := _read_valid_profile(tel_dir.path_join(fname))
					if not cand.is_empty():
						var lt := float(cand.get("lap_time", 999999.0))
						if lt > 8.0 and lt < best_time:
							best_time = lt
							best_prof = cand

	_profile_cache[track_id] = best_prof
	return best_prof


static func sample_drivatar(profile: Dictionary, progress: float) -> Dictionary:
	if profile.is_empty():
		return {"valid": false}
	var samples_v: Variant = profile.get("samples", null)
	if not (samples_v is Array):
		return {"valid": false}
	var samples: Array = samples_v
	var n := samples.size()
	if n < 2:
		return {"valid": false}
	var p := fposmod(progress, 1.0)
	var fidx := p * float(n)
	var i0 := int(floor(fidx)) % n
	var i1 := (i0 + 1) % n
	var t: float = fidx - floor(fidx)
	var s0: Array = samples[i0]
	var s1: Array = samples[i1]
	return {
		"valid": true,
		"lane": lerpf(float(s0[1]), float(s1[1]), t),
		"speed": lerpf(float(s0[2]), float(s1[2]), t),
		"brake": lerpf(float(s0[3]), float(s1[3]), t),
	}
