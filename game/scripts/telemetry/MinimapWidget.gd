class_name MinimapWidget
extends Control
## Векторная миникарта трассы, пит-лейна, зон DRS и позиций всех 10 гонщиков.

const COLOR_BG := Color(0.06, 0.08, 0.12, 0.86)
const COLOR_BORDER := Color(0.32, 0.38, 0.48, 0.75)

var _track_pts_2d: PackedVector2Array = PackedVector2Array()
var _pit_pts_2d: PackedVector2Array = PackedVector2Array()
var _drs_segments: Array = []
var _racers: Array[Dictionary] = []

var _world_min: Vector2 = Vector2.ZERO
var _world_scale: float = 1.0
var _draw_offset: Vector2 = Vector2.ZERO


func _init() -> void:
	custom_minimum_size = Vector2(230, 220)


func setup_from_track(track: TrackBuilder) -> void:
	if track == null:
		return
	var data := track.get_minimap_points(120)
	var raw_track: Array = data.get("track", [])
	var raw_pit: Array = data.get("pit", [])
	var drs_zones: Array = data.get("drs", [])

	if raw_track.is_empty():
		return

	var min_p := raw_track[0] as Vector2
	var max_p := raw_track[0] as Vector2
	for p: Vector2 in raw_track:
		min_p = min_p.min(p)
		max_p = max_p.max(p)
	for p: Vector2 in raw_pit:
		min_p = min_p.min(p)
		max_p = max_p.max(p)

	var span := (max_p - min_p).max(Vector2(10.0, 10.0))
	var pad := Vector2(24.0, 36.0)
	var usable := size.max(custom_minimum_size) - pad * 2.0
	_world_scale = minf(usable.x / span.x, usable.y / span.y)
	_world_min = min_p
	var scaled_size := span * _world_scale
	_draw_offset = (size.max(custom_minimum_size) - scaled_size) * 0.5 + Vector2(0.0, 10.0)

	_track_pts_2d.clear()
	for p: Vector2 in raw_track:
		_track_pts_2d.append(_to_screen(p))
	if not _track_pts_2d.is_empty():
		_track_pts_2d.append(_track_pts_2d[0])

	_pit_pts_2d.clear()
	for p: Vector2 in raw_pit:
		_pit_pts_2d.append(_to_screen(p))

	_drs_segments.clear()
	var n := raw_track.size()
	for z: Variant in drs_zones:
		if z is Array and (z as Array).size() >= 2:
			var s_idx := clampi(int(round(float((z as Array)[0]) * float(n))), 0, n - 1)
			var e_idx := clampi(int(round(float((z as Array)[1]) * float(n))), 0, n - 1)
			var seg := PackedVector2Array()
			var idx := s_idx
			for _step: int in range(n):
				seg.append(_track_pts_2d[idx])
				if idx == e_idx:
					break
				idx = (idx + 1) % n
			if seg.size() >= 2:
				_drs_segments.append(seg)

	queue_redraw()


func _to_screen(world_xz: Vector2) -> Vector2:
	return _draw_offset + (world_xz - _world_min) * _world_scale


func update_racers(racers: Array[Dictionary]) -> void:
	_racers = racers
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BG, true)
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BORDER, false, 2.0)

	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(12, 20), "ТРАССА И ПОЗИЦИИ", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.82, 0.87, 0.94))

	if _track_pts_2d.size() < 2:
		return

	# Пит-лейн (жёлтая ветка)
	if _pit_pts_2d.size() >= 2:
		draw_polyline(_pit_pts_2d, Color("#FACC15"), 2.5, true)

	# Основная трасса (обводка + полотно)
	draw_polyline(_track_pts_2d, Color(0.08, 0.1, 0.14), 7.5, true)
	draw_polyline(_track_pts_2d, Color(0.75, 0.80, 0.88), 3.8, true)

	# Зоны DRS (зелёные отрезки)
	for seg: Variant in _drs_segments:
		if seg is PackedVector2Array:
			draw_polyline(seg as PackedVector2Array, Color("#22C55E"), 3.8, true)

	# Линия старт-финиш
	var p0 := _track_pts_2d[0]
	var p1 := _track_pts_2d[1]
	var dir := (p1 - p0).normalized()
	var perp := Vector2(-dir.y, dir.x)
	draw_line(p0 - perp * 5.5, p0 + perp * 5.5, Color.WHITE, 2.5)

	# Точки соперников (игрок рисуется последним поверх всех)
	var player_pt := Vector2.ZERO
	var has_player := false
	for r: Dictionary in _racers:
		var wp: Vector3 = r.get("world_pos", Vector3.ZERO)
		var sp := _to_screen(Vector2(wp.x, wp.z))
		if bool(r.get("is_player", false)):
			player_pt = sp
			has_player = true
			continue
		var col: Color = r.get("color", Color.WHITE)
		var is_leader := bool(r.get("is_leader", false))
		draw_circle(sp, 5.2, Color(0.05, 0.06, 0.08))
		draw_circle(sp, 3.8, col)
		if is_leader:
			draw_arc(sp, 6.2, 0.0, TAU, 16, Color.WHITE, 1.4)

	if has_player:
		draw_circle(player_pt, 7.2, Color(0.05, 0.06, 0.08))
		draw_circle(player_pt, 5.4, Color("#FACC15"))
		draw_arc(player_pt, 7.6, 0.0, TAU, 18, Color.WHITE, 1.6)
