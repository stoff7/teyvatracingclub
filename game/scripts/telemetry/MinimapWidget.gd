class_name MinimapWidget
extends Control
## Векторная миникарта трассы, пит-лейна, зон DRS и позиций гонщиков в стиле «Трансляция».

var _track_pts_2d: PackedVector2Array = PackedVector2Array()
var _pit_pts_2d: PackedVector2Array = PackedVector2Array()
var _drs_segments: Array = []
var _racers: Array[Dictionary] = []
var _track_ref: TrackBuilder = null

var _world_min: Vector2 = Vector2.ZERO
var _world_scale: float = 1.0
var _draw_offset: Vector2 = Vector2.ZERO
var _panel_style: StyleBoxFlat


func _init() -> void:
	custom_minimum_size = Vector2(236, 210)
	_panel_style = TRCTheme.make_broadcast_panel(Color.TRANSPARENT, 0.0)
	_panel_style.border_color = TRCTheme.GOLD_HAIRLINE
	_panel_style.set_border_width_all(1)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _track_ref != null:
		setup_from_track(_track_ref)


func setup_from_track(track: TrackBuilder) -> void:
	if track == null:
		return
	_track_ref = track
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
	var pad := Vector2(24.0, 34.0)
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
	draw_style_box(_panel_style, Rect2(Vector2.ZERO, size))

	var font := TRCTheme.font_ui_bold()
	draw_string(font, Vector2(14, 21), "ТРАССА И ПОЗИЦИИ", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TRCTheme.GOLD_BRIGHT)

	if _track_pts_2d.size() < 2:
		return

	if _pit_pts_2d.size() >= 2:
		draw_polyline(_pit_pts_2d, TRCTheme.GOLD, 2.5, true)

	draw_polyline(_track_pts_2d, TRCTheme.INK_900, 7.5, true)
	draw_polyline(_track_pts_2d, TRCTheme.TEXT_MUTED, 3.6, true)

	for seg: Variant in _drs_segments:
		if seg is PackedVector2Array:
			draw_polyline(seg as PackedVector2Array, TRCTheme.DRS_GREEN, 3.8, true)

	var p0 := _track_pts_2d[0]
	var p1 := _track_pts_2d[1]
	var dir := (p1 - p0).normalized()
	var perp := Vector2(-dir.y, dir.x)
	draw_line(p0 - perp * 5.5, p0 + perp * 5.5, TRCTheme.TEXT, 2.5)

	var player_pt := Vector2.ZERO
	var has_player := false
	var spectated_pt := Vector2.ZERO
	var spectated_col := TRCTheme.GOLD_BRIGHT
	var has_spectated := false
	for r: Dictionary in _racers:
		if bool(r.get("finished", false)):
			continue
		var wp: Vector3 = r.get("world_pos", Vector3.ZERO)
		var sp := _to_screen(Vector2(wp.x, wp.z))
		if bool(r.get("is_spectated", false)):
			spectated_pt = sp
			spectated_col = r.get("color", TRCTheme.GOLD_BRIGHT) as Color
			has_spectated = true
			continue
		if bool(r.get("is_player", false)):
			player_pt = sp
			has_player = true
			continue
		var col: Color = r.get("color", TRCTheme.TEXT)
		var is_leader := bool(r.get("is_leader", false))
		draw_circle(sp, 5.2, TRCTheme.INK_900)
		draw_circle(sp, 3.8, col)
		if is_leader:
			draw_arc(sp, 6.2, 0.0, TAU, 16, TRCTheme.GOLD_BRIGHT, 1.4)

	if has_player:
		draw_circle(player_pt, 7.6, TRCTheme.INK_900)
		draw_circle(player_pt, 5.4, TRCTheme.HYDRO)
		draw_arc(player_pt, 8.0, 0.0, TAU, 18, TRCTheme.TEXT, 1.6)

	if has_spectated:
		draw_circle(spectated_pt, 8.6, TRCTheme.INK_900)
		draw_circle(spectated_pt, 5.6, spectated_col)
		draw_arc(spectated_pt, 9.2, 0.0, TAU, 20, TRCTheme.GOLD_BRIGHT, 2.0)
		_draw_eye_marker(spectated_pt + Vector2(0.0, -14.5))


func _draw_eye_marker(center: Vector2) -> void:
	var pts := PackedVector2Array([
		center + Vector2(-7.0, 0.0),
		center + Vector2(-3.5, -3.6),
		center + Vector2(0.0, -4.4),
		center + Vector2(3.5, -3.6),
		center + Vector2(7.0, 0.0),
		center + Vector2(3.5, 3.6),
		center + Vector2(0.0, 4.4),
		center + Vector2(-3.5, 3.6),
		center + Vector2(-7.0, 0.0),
	])
	draw_colored_polygon(pts, TRCTheme.INK_BROADCAST)
	draw_polyline(pts, TRCTheme.GOLD_BRIGHT, 1.4, true)
	draw_circle(center, 2.2, TRCTheme.GOLD_BRIGHT)
	draw_circle(center, 1.0, TRCTheme.INK_900)
