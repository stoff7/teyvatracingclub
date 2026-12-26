class_name F1TimingTower
extends PanelContainer
## Таблица позиций слева в стиле «Трансляция» (docs/UI_DESIGN_SYSTEM.md):
## объединяет информацию о сессии, круге, времени, погоде и пелотоне P1..P10 без дублей.

class _CheckeredFlagBadge extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(18, 14)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_line(Vector2(2, 1), Vector2(2, 13), TRCTheme.TEXT, 1.6)
		var cols := 4
		var rows := 3
		var cw := 3.2
		var ch := 3.0
		var ox := 3.2
		var oy := 1.4
		for r: int in range(rows):
			for c: int in range(cols):
				var is_white := ((r + c) % 2) == 0
				draw_rect(Rect2(ox + c * cw, oy + r * ch, cw, ch), TRCTheme.TEXT if is_white else TRCTheme.INK_900)
		draw_rect(Rect2(ox, oy, cols * cw, rows * ch), Color(TRCTheme.TEXT.r, TRCTheme.TEXT.g, TRCTheme.TEXT.b, 0.45), false, 0.8)


class _SpectateEyeBadge extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(18, 14)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := Vector2(9.0, 7.0)
		var pts := PackedVector2Array([
			Vector2(1.5, c.y),
			Vector2(5.0, 2.5),
			Vector2(9.0, 1.8),
			Vector2(13.0, 2.5),
			Vector2(16.5, c.y),
			Vector2(13.0, 11.5),
			Vector2(9.0, 12.2),
			Vector2(5.0, 11.5),
			Vector2(1.5, c.y),
		])
		draw_colored_polygon(pts, Color(TRCTheme.GOLD.r, TRCTheme.GOLD.g, TRCTheme.GOLD.b, 0.25))
		draw_polyline(pts, TRCTheme.GOLD_BRIGHT, 1.4, true)
		draw_circle(c, 2.5, TRCTheme.GOLD_BRIGHT)
		draw_circle(c, 1.1, TRCTheme.INK_900)


class _FlagDot extends Control:
	var color: Color = TRCTheme.FLAG_GREEN

	func _init() -> void:
		custom_minimum_size = Vector2(12, 12)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(1.0, 2.0, 10.0, 8.0), color, true)
		draw_rect(Rect2(1.0, 2.0, 10.0, 8.0), Color(TRCTheme.TEXT.r, TRCTheme.TEXT.g, TRCTheme.TEXT.b, 0.45), false, 1.0)


var _team_lbl: Label
var _lap_lbl: Label
var _lap_time_lbl: Label
var _weather_lbl: Label
var _hint_lbl: Label
var _flag_dot: _FlagDot
var _header_flag: _CheckeredFlagBadge
var _cols_lbl: Label
var _rows_vbox: VBoxContainer
var _fastest_lbl: Label
var _rows: Array[Dictionary] = []
var _prev_positions: Dictionary = {}
var _pos_flash_timers: Array[float] = []
var _pos_flash_colors: Array[Color] = []
var _solo_mode: bool = false


func _init() -> void:
	custom_minimum_size = Vector2(348, 0)


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	var sb := TRCTheme.make_broadcast_panel(TRCTheme.GOLD, 0.0)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	add_child(vbox)

	# Акцентная полоса трансляции (красный F1 + золото)
	var accent_row := HBoxContainer.new()
	accent_row.add_theme_constant_override("separation", 4)
	vbox.add_child(accent_row)

	var top_red := ColorRect.new()
	top_red.custom_minimum_size = Vector2(0, 3)
	top_red.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_red.color = TRCTheme.F1_RED
	accent_row.add_child(top_red)

	var top_gold := ColorRect.new()
	top_gold.custom_minimum_size = Vector2(72, 3)
	top_gold.color = TRCTheme.GOLD
	accent_row.add_child(top_gold)

	# Команда / этап (объединённая шапка без отдельного верхне-левого блока)
	_team_lbl = Label.new()
	_team_lbl.text = "ТЕЙВАТ ГРАН-ПРИ"
	_team_lbl.add_theme_font_size_override("font_size", 12)
	_team_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(_team_lbl, TRCTheme.font_ui_bold())
	vbox.add_child(_team_lbl)

	# Шапка: КРУГ X/Y | флаг | финиш
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	vbox.add_child(hdr)

	_lap_lbl = Label.new()
	_lap_lbl.text = "КРУГ 1/5"
	_lap_lbl.add_theme_font_size_override("font_size", 22)
	_lap_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(_lap_lbl, TRCTheme.font_broadcast_display())
	_lap_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_lap_lbl)

	_flag_dot = _FlagDot.new()
	_flag_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(_flag_dot)

	_header_flag = _CheckeredFlagBadge.new()
	_header_flag.visible = false
	_header_flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(_header_flag)

	# Текущее время круга + погода
	var meta_row := HBoxContainer.new()
	meta_row.add_theme_constant_override("separation", 8)
	vbox.add_child(meta_row)

	_lap_time_lbl = Label.new()
	_lap_time_lbl.text = "0:00.000"
	_lap_time_lbl.add_theme_font_size_override("font_size", 15)
	_lap_time_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(_lap_time_lbl, TRCTheme.font_mono_bold())
	meta_row.add_child(_lap_time_lbl)

	_weather_lbl = Label.new()
	_weather_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weather_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_weather_lbl.add_theme_font_size_override("font_size", 12)
	_weather_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	TRCTheme.apply_font(_weather_lbl, TRCTheme.font_ui_semibold())
	meta_row.add_child(_weather_lbl)

	_hint_lbl = Label.new()
	_hint_lbl.visible = false
	_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_lbl.add_theme_font_size_override("font_size", 12)
	_hint_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	vbox.add_child(_hint_lbl)

	vbox.add_child(TRCTheme.make_divider(TRCTheme.GOLD_HAIRLINE))

	# Заголовки столбцов
	_cols_lbl = Label.new()
	_cols_lbl.text = "ПОЗ   ПИЛОТ            ИНТ    ШИНЫ"
	_cols_lbl.add_theme_font_size_override("font_size", 12)
	_cols_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	TRCTheme.apply_font(_cols_lbl, TRCTheme.font_mono())
	vbox.add_child(_cols_lbl)

	_rows_vbox = VBoxContainer.new()
	_rows_vbox.add_theme_constant_override("separation", 2)
	vbox.add_child(_rows_vbox)

	# 10 строк пилотов
	for i: int in range(10):
		_pos_flash_timers.append(0.0)
		_pos_flash_colors.append(Color.TRANSPARENT)

		var row_panel := PanelContainer.new()
		var r_sb := StyleBoxFlat.new()
		r_sb.bg_color = Color(TRCTheme.INK_700.r, TRCTheme.INK_700.g, TRCTheme.INK_700.b, 0.50)
		r_sb.set_corner_radius_all(2)
		r_sb.border_color = TRCTheme.GOLD_HAIRLINE
		r_sb.border_width_bottom = 1
		r_sb.content_margin_left = 7
		r_sb.content_margin_right = 7
		r_sb.content_margin_top = 3
		r_sb.content_margin_bottom = 3
		row_panel.add_theme_stylebox_override("panel", r_sb)
		_rows_vbox.add_child(row_panel)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row_panel.add_child(row)

		var pos_lbl := Label.new()
		pos_lbl.custom_minimum_size = Vector2(22, 0)
		pos_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pos_lbl.add_theme_font_size_override("font_size", 14)
		TRCTheme.apply_font(pos_lbl, TRCTheme.font_mono_bold())
		row.add_child(pos_lbl)

		var delta_lbl := Label.new()
		delta_lbl.custom_minimum_size = Vector2(14, 0)
		delta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		delta_lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(delta_lbl)

		var team_bar := ColorRect.new()
		team_bar.custom_minimum_size = Vector2(4, 18)
		row.add_child(team_bar)

		var code_lbl := Label.new()
		code_lbl.custom_minimum_size = Vector2(52, 0)
		code_lbl.add_theme_font_size_override("font_size", 14)
		TRCTheme.apply_font(code_lbl, TRCTheme.font_ui_bold())
		row.add_child(code_lbl)

		var fl_lbl := Label.new()
		fl_lbl.custom_minimum_size = Vector2(20, 0)
		fl_lbl.add_theme_font_size_override("font_size", 12)
		fl_lbl.add_theme_color_override("font_color", TRCTheme.SECTOR_PURPLE)
		TRCTheme.apply_font(fl_lbl, TRCTheme.font_mono_bold())
		row.add_child(fl_lbl)

		var eye_badge := _SpectateEyeBadge.new()
		eye_badge.visible = false
		eye_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(eye_badge)

		var flag_badge := _CheckeredFlagBadge.new()
		flag_badge.visible = false
		flag_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(flag_badge)

		var gap_lbl := Label.new()
		gap_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		gap_lbl.add_theme_font_size_override("font_size", 12)
		TRCTheme.apply_font(gap_lbl, TRCTheme.font_mono())
		row.add_child(gap_lbl)

		var tire_lbl := Label.new()
		tire_lbl.custom_minimum_size = Vector2(22, 0)
		tire_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tire_lbl.add_theme_font_size_override("font_size", 13)
		TRCTheme.apply_font(tire_lbl, TRCTheme.font_mono_bold())
		row.add_child(tire_lbl)

		_rows.append({
			"panel": row_panel,
			"style": r_sb,
			"pos": pos_lbl,
			"delta": delta_lbl,
			"bar": team_bar,
			"code": code_lbl,
			"fl": fl_lbl,
			"eye": eye_badge,
			"flag": flag_badge,
			"gap": gap_lbl,
			"tire": tire_lbl,
		})

	_fastest_lbl = Label.new()
	_fastest_lbl.text = "ЛУЧШИЙ КРУГ: --:--.---"
	_fastest_lbl.add_theme_font_size_override("font_size", 12)
	_fastest_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(_fastest_lbl, TRCTheme.font_mono())
	vbox.add_child(_fastest_lbl)


func set_session_header(
	team_and_track: String,
	lap_time_str: String,
	weather_text: String,
	weather_color: Color,
	hint_text: String = "",
	solo_mode: bool = false
) -> void:
	if _team_lbl == null:
		return
	_team_lbl.text = team_and_track
	_lap_time_lbl.text = lap_time_str
	_weather_lbl.text = weather_text
	_weather_lbl.add_theme_color_override("font_color", weather_color)
	_hint_lbl.text = hint_text
	_hint_lbl.visible = hint_text != ""
	_solo_mode = solo_mode
	if _cols_lbl != null:
		_cols_lbl.visible = not solo_mode
	if _rows_vbox != null:
		_rows_vbox.visible = not solo_mode


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i: int in range(_pos_flash_timers.size()):
		if _pos_flash_timers[i] > 0.0:
			_pos_flash_timers[i] = maxf(0.0, _pos_flash_timers[i] - delta)
			var alpha_t := _pos_flash_timers[i] / 0.40
			var sb: StyleBoxFlat = _rows[i]["style"]
			var fc := _pos_flash_colors[i]
			sb.bg_color = sb.bg_color.lerp(Color(fc.r, fc.g, fc.b, 0.35), alpha_t * 0.45)


func update_standings(
	table: Array[Dictionary],
	current_lap: int,
	total_laps: int,
	track_status: String,
	fastest_driver_id: String,
	fastest_time_str: String,
	fastest_code: String,
	spectated_driver_id: String = ""
) -> void:
	_lap_lbl.text = "КРУГ %d / %d" % [maxi(1, mini(current_lap, total_laps)), total_laps]
	var any_finished := (track_status == "FINISH")
	for e_check: Dictionary in table:
		if bool(e_check.get("finished", false)):
			any_finished = true
			break
	if _header_flag != null:
		_header_flag.visible = any_finished

	if _flag_dot != null:
		match track_status:
			"RAIN":
				_flag_dot.color = TRCTheme.HYDRO
			"PIT":
				_flag_dot.color = TRCTheme.FLAG_YELLOW
			"FINISH":
				_flag_dot.color = TRCTheme.GOLD_BRIGHT
			_:
				_flag_dot.color = TRCTheme.FLAG_GREEN
		_flag_dot.queue_redraw()

	if not _solo_mode:
		for i: int in range(mini(10, table.size())):
			var e: Dictionary = table[i]
			var r: Dictionary = _rows[i]
			var is_player := bool(e.get("is_player", false))
			var did := str(e.get("driver_id", ""))
			var is_finished := bool(e.get("finished", false))
			var is_spectated := (spectated_driver_id != "" and did == spectated_driver_id)

			if did != "" and _prev_positions.has(did) and int(_prev_positions[did]) != i:
				_pos_flash_timers[i] = 0.40
				_pos_flash_colors[i] = TRCTheme.FLAG_GREEN if i < int(_prev_positions[did]) else TRCTheme.F1_RED
			if did != "":
				_prev_positions[did] = i

			var style: StyleBoxFlat = r["style"]
			if is_spectated:
				style.bg_color = Color(TRCTheme.GOLD.r, TRCTheme.GOLD.g, TRCTheme.GOLD.b, 0.24)
				style.border_color = TRCTheme.GOLD_BRIGHT
				style.set_border_width_all(2)
			elif is_player:
				style.bg_color = Color(TRCTheme.HYDRO.r, TRCTheme.HYDRO.g, TRCTheme.HYDRO.b, 0.20)
				style.border_color = TRCTheme.HYDRO
				style.set_border_width_all(1)
			else:
				style.bg_color = Color(TRCTheme.INK_700.r, TRCTheme.INK_700.g, TRCTheme.INK_700.b, 0.50)
				style.border_color = TRCTheme.GOLD_HAIRLINE
				style.set_border_width_all(0)
				style.border_width_bottom = 1

			var pos_lbl: Label = r["pos"]
			pos_lbl.text = "%d" % (i + 1)
			pos_lbl.add_theme_color_override(
				"font_color",
				TRCTheme.GOLD_BRIGHT if is_spectated else (TRCTheme.HYDRO if is_player else TRCTheme.TEXT_MUTED)
			)

			var start_pos := int(e.get("start_grid_pos", i + 1))
			var diff := start_pos - (i + 1)
			var delta_lbl: Label = r["delta"]
			if diff > 0:
				delta_lbl.text = "▲"
				delta_lbl.add_theme_color_override("font_color", TRCTheme.FLAG_GREEN)
			elif diff < 0:
				delta_lbl.text = "▼"
				delta_lbl.add_theme_color_override("font_color", TRCTheme.F1_RED)
			else:
				delta_lbl.text = "·"
				delta_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_DISABLED)

			var bar: ColorRect = r["bar"]
			bar.color = e.get("color", TRCTheme.TEXT) as Color

			var code_lbl: Label = r["code"]
			code_lbl.text = str(e.get("code", "---"))
			code_lbl.add_theme_color_override(
				"font_color",
				TRCTheme.GOLD_BRIGHT if (is_player or is_spectated) else TRCTheme.TEXT
			)

			var fl_lbl: Label = r["fl"]
			fl_lbl.text = "FL" if (fastest_driver_id != "" and did == fastest_driver_id) else ""

			var eye_badge: _SpectateEyeBadge = r["eye"]
			eye_badge.visible = is_spectated

			var flag_badge: _CheckeredFlagBadge = r["flag"]
			flag_badge.visible = is_finished

			var gap_lbl: Label = r["gap"]
			var pen := int(e.get("penalties_sec", 0))
			if is_finished:
				gap_lbl.text = "ФИНИШ" if pen <= 0 else "+%dс" % pen
				gap_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT if i == 0 else TRCTheme.TEXT)
			elif bool(e.get("in_pit", false)):
				gap_lbl.text = "PIT"
				gap_lbl.add_theme_color_override("font_color", TRCTheme.FLAG_YELLOW)
			elif pen > 0:
				gap_lbl.text = "+%dс ШТР" % pen
				gap_lbl.add_theme_color_override("font_color", TRCTheme.F1_RED)
			elif i == 0:
				gap_lbl.text = "ЛИДЕР"
				gap_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
			else:
				var diff_prog := float(table[0]["total_progress"]) - float(e["total_progress"])
				var approx_sec := maxf(0.1, diff_prog * 32.0)
				gap_lbl.text = "+%.1fс" % approx_sec
				gap_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)

			var comp := str(e.get("compound", "medium"))
			var tire_lbl: Label = r["tire"]
			tire_lbl.text = TireSystem.get_compound_letter(comp)
			tire_lbl.add_theme_color_override("font_color", TireSystem.get_compound_color(comp))

	if fastest_code != "":
		_fastest_lbl.text = "ЛУЧШИЙ КРУГ • %s  %s" % [fastest_code, fastest_time_str]
	else:
		_fastest_lbl.text = "ЛУЧШИЙ КРУГ: --:--.---"
