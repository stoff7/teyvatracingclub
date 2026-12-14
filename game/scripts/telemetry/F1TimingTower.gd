class_name F1TimingTower
extends PanelContainer
## Таблица позиций слева в стиле Modern Anime Glass-Tech + ТВ-графики F1.

var _lap_lbl: Label
var _status_lbl: Label
var _fastest_lbl: Label
var _rows: Array[Dictionary] = []


func _init() -> void:
	custom_minimum_size = Vector2(340, 442)


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	var sb := GenshinTheme.make_hud_panel(14, GenshinTheme.BORDER_GLASS_BRIGHT)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	add_child(vbox)

	# Двухцветная акцентная линия сверху (F1 Красный + PlayStation Циан)
	var accent_row := HBoxContainer.new()
	accent_row.add_theme_constant_override("separation", 4)
	vbox.add_child(accent_row)

	var top_red := ColorRect.new()
	top_red.custom_minimum_size = Vector2(0, 3)
	top_red.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_red.color = GenshinTheme.F1_RED
	accent_row.add_child(top_red)

	var top_cyan := ColorRect.new()
	top_cyan.custom_minimum_size = Vector2(68, 3)
	top_cyan.color = GenshinTheme.ACCENT_HYDRO
	accent_row.add_child(top_cyan)

	# Шапка: TEYVAT GP | LAP X/Y | STATUS
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	vbox.add_child(hdr)

	var title := Label.new()
	title.text = "TEYVAT GP"
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	GenshinTheme.apply_font(title, GenshinTheme.font_display())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	_lap_lbl = Label.new()
	_lap_lbl.text = "LAP 1/5"
	_lap_lbl.add_theme_font_size_override("font_size", 13)
	_lap_lbl.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	GenshinTheme.apply_font(_lap_lbl, GenshinTheme.font_mono_bold())
	hdr.add_child(_lap_lbl)

	_status_lbl = Label.new()
	_status_lbl.text = "GREEN"
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.add_theme_color_override("font_color", GenshinTheme.ACCENT_DENDRO)
	GenshinTheme.apply_font(_status_lbl, GenshinTheme.font_mono_bold())
	hdr.add_child(_status_lbl)

	# Заголовки столбцов
	var cols := Label.new()
	cols.text = "POS   PILOT            GAP    TYRE"
	cols.add_theme_font_size_override("font_size", 10)
	cols.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
	GenshinTheme.apply_font(cols, GenshinTheme.font_mono())
	vbox.add_child(cols)

	# 10 строк пилотов
	for i: int in range(10):
		var row_panel := PanelContainer.new()
		var r_sb := StyleBoxFlat.new()
		r_sb.bg_color = Color(0.08, 0.12, 0.20, 0.52)
		r_sb.set_corner_radius_all(8)
		r_sb.content_margin_left = 7
		r_sb.content_margin_right = 7
		r_sb.content_margin_top = 3
		r_sb.content_margin_bottom = 3
		row_panel.add_theme_stylebox_override("panel", r_sb)
		vbox.add_child(row_panel)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row_panel.add_child(row)

		var pos_lbl := Label.new()
		pos_lbl.custom_minimum_size = Vector2(22, 0)
		pos_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pos_lbl.add_theme_font_size_override("font_size", 13)
		GenshinTheme.apply_font(pos_lbl, GenshinTheme.font_mono_bold())
		row.add_child(pos_lbl)

		var delta_lbl := Label.new()
		delta_lbl.custom_minimum_size = Vector2(16, 0)
		delta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		delta_lbl.add_theme_font_size_override("font_size", 11)
		row.add_child(delta_lbl)

		var team_bar := ColorRect.new()
		team_bar.custom_minimum_size = Vector2(4, 18)
		row.add_child(team_bar)

		var code_lbl := Label.new()
		code_lbl.custom_minimum_size = Vector2(52, 0)
		code_lbl.add_theme_font_size_override("font_size", 14)
		GenshinTheme.apply_font(code_lbl, GenshinTheme.font_display_semi())
		row.add_child(code_lbl)

		var fl_lbl := Label.new()
		fl_lbl.custom_minimum_size = Vector2(22, 0)
		fl_lbl.add_theme_font_size_override("font_size", 10)
		fl_lbl.add_theme_color_override("font_color", Color("#C084FC"))
		GenshinTheme.apply_font(fl_lbl, GenshinTheme.font_mono_bold())
		row.add_child(fl_lbl)

		var gap_lbl := Label.new()
		gap_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		gap_lbl.add_theme_font_size_override("font_size", 12)
		GenshinTheme.apply_font(gap_lbl, GenshinTheme.font_mono())
		row.add_child(gap_lbl)

		var tire_lbl := Label.new()
		tire_lbl.custom_minimum_size = Vector2(22, 0)
		tire_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tire_lbl.add_theme_font_size_override("font_size", 13)
		GenshinTheme.apply_font(tire_lbl, GenshinTheme.font_mono_bold())
		row.add_child(tire_lbl)

		_rows.append({
			"panel": row_panel,
			"style": r_sb,
			"pos": pos_lbl,
			"delta": delta_lbl,
			"bar": team_bar,
			"code": code_lbl,
			"fl": fl_lbl,
			"gap": gap_lbl,
			"tire": tire_lbl,
		})

	_fastest_lbl = Label.new()
	_fastest_lbl.text = "FL: --:--.---"
	_fastest_lbl.add_theme_font_size_override("font_size", 11)
	_fastest_lbl.add_theme_color_override("font_color", Color("#C084FC"))
	GenshinTheme.apply_font(_fastest_lbl, GenshinTheme.font_mono())
	vbox.add_child(_fastest_lbl)


func update_standings(
	table: Array[Dictionary],
	current_lap: int,
	total_laps: int,
	track_status: String,
	fastest_driver_id: String,
	fastest_time_str: String,
	fastest_code: String
) -> void:
	_lap_lbl.text = "LAP %d/%d" % [maxi(1, mini(current_lap, total_laps)), total_laps]
	_status_lbl.text = track_status
	match track_status:
		"RAIN":
			_status_lbl.add_theme_color_override("font_color", GenshinTheme.ACCENT_HYDRO)
		"PIT":
			_status_lbl.add_theme_color_override("font_color", GenshinTheme.ACCENT_AMBER)
		"FINISH":
			_status_lbl.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
		_:
			_status_lbl.add_theme_color_override("font_color", GenshinTheme.ACCENT_DENDRO)

	for i: int in range(mini(10, table.size())):
		var e: Dictionary = table[i]
		var r: Dictionary = _rows[i]
		var is_player := bool(e.get("is_player", false))
		var style: StyleBoxFlat = r["style"]
		if is_player:
			style.bg_color = Color(0.09, 0.23, 0.38, 0.78)
			style.border_color = GenshinTheme.ACCENT_HYDRO
			style.set_border_width_all(1)
		else:
			style.bg_color = Color(0.08, 0.12, 0.20, 0.52)
			style.set_border_width_all(0)

		var pos_lbl: Label = r["pos"]
		pos_lbl.text = "%d" % (i + 1)
		pos_lbl.add_theme_color_override("font_color", GenshinTheme.ACCENT_HYDRO if is_player else GenshinTheme.TEXT_MUTED)

		var start_pos := int(e.get("start_grid_pos", i + 1))
		var diff := start_pos - (i + 1)
		var delta_lbl: Label = r["delta"]
		if diff > 0:
			delta_lbl.text = "▲"
			delta_lbl.add_theme_color_override("font_color", GenshinTheme.ACCENT_DENDRO)
		elif diff < 0:
			delta_lbl.text = "▼"
			delta_lbl.add_theme_color_override("font_color", GenshinTheme.ACCENT_PYRO)
		else:
			delta_lbl.text = "·"
			delta_lbl.add_theme_color_override("font_color", Color("#64748B"))

		var bar: ColorRect = r["bar"]
		bar.color = e.get("color", Color.WHITE) as Color

		var code_lbl: Label = r["code"]
		code_lbl.text = str(e.get("code", "---"))
		code_lbl.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT if is_player else GenshinTheme.TEXT_LIGHT)

		var fl_lbl: Label = r["fl"]
		fl_lbl.text = "FL" if (fastest_driver_id != "" and str(e.get("driver_id", "")) == fastest_driver_id) else ""

		var gap_lbl: Label = r["gap"]
		var pen := int(e.get("penalties_sec", 0))
		if bool(e.get("in_pit", false)):
			gap_lbl.text = "PIT"
			gap_lbl.add_theme_color_override("font_color", GenshinTheme.ACCENT_AMBER)
		elif pen > 0:
			gap_lbl.text = "+%ds PEN" % pen
			gap_lbl.add_theme_color_override("font_color", GenshinTheme.ACCENT_PYRO)
		elif i == 0:
			gap_lbl.text = "LEADER"
			gap_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
		else:
			var diff_prog := float(table[0]["total_progress"]) - float(e["total_progress"])
			var approx_sec := maxf(0.1, diff_prog * 32.0)
			gap_lbl.text = "+%.1fs" % approx_sec
			gap_lbl.add_theme_color_override("font_color", Color("#CBD5E1"))

		var comp := str(e.get("compound", "medium"))
		var tire_lbl: Label = r["tire"]
		tire_lbl.text = TireSystem.get_compound_letter(comp)
		tire_lbl.add_theme_color_override("font_color", TireSystem.get_compound_color(comp))

	if fastest_code != "":
		_fastest_lbl.text = "FASTEST LAP • %s  %s" % [fastest_code, fastest_time_str]
	else:
		_fastest_lbl.text = "FASTEST LAP • ОЖИДАНИЕ..."
