class_name F1TimingTower
extends PanelContainer
## Таблица позиций слева в стиле официальной ТВ-графики Формулы-1.

var _lap_lbl: Label
var _status_lbl: Label
var _fastest_lbl: Label
var _rows: Array[Dictionary] = []


func _init() -> void:
	custom_minimum_size = Vector2(332, 430)


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.11, 0.88)
	sb.border_color = Color(0.32, 0.38, 0.48, 0.80)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	add_child(vbox)

	# Красная фирменная полоса F1 сверху
	var top_accent := ColorRect.new()
	top_accent.custom_minimum_size = Vector2(0, 4)
	top_accent.color = Color("#E10600")
	vbox.add_child(top_accent)

	# Шапка: TEYVAT GP | LAP X/Y | STATUS
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	vbox.add_child(hdr)

	var title := Label.new()
	title.text = "TEYVAT GP"
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", Color("#F8FAFC"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	_lap_lbl = Label.new()
	_lap_lbl.text = "LAP 1/5"
	_lap_lbl.add_theme_font_size_override("font_size", 14)
	_lap_lbl.add_theme_color_override("font_color", Color("#FACC15"))
	hdr.add_child(_lap_lbl)

	_status_lbl = Label.new()
	_status_lbl.text = " GREEN "
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.add_theme_color_override("font_color", Color("#22C55E"))
	hdr.add_child(_status_lbl)

	# Заголовки столбцов
	var cols := Label.new()
	cols.text = "POS    PILOT           GAP     TYRE"
	cols.add_theme_font_size_override("font_size", 11)
	cols.add_theme_color_override("font_color", Color("#64748B"))
	vbox.add_child(cols)

	# 10 строк пилотов
	for i: int in range(10):
		var row_panel := PanelContainer.new()
		var r_sb := StyleBoxFlat.new()
		r_sb.bg_color = Color(0.08, 0.11, 0.17, 0.65)
		r_sb.set_corner_radius_all(4)
		r_sb.content_margin_left = 6
		r_sb.content_margin_right = 6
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
		pos_lbl.add_theme_font_size_override("font_size", 14)
		row.add_child(pos_lbl)

		var delta_lbl := Label.new()
		delta_lbl.custom_minimum_size = Vector2(18, 0)
		delta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		delta_lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(delta_lbl)

		var team_bar := ColorRect.new()
		team_bar.custom_minimum_size = Vector2(5, 19)
		row.add_child(team_bar)

		var code_lbl := Label.new()
		code_lbl.custom_minimum_size = Vector2(50, 0)
		code_lbl.add_theme_font_size_override("font_size", 15)
		row.add_child(code_lbl)

		var fl_lbl := Label.new()
		fl_lbl.custom_minimum_size = Vector2(22, 0)
		fl_lbl.add_theme_font_size_override("font_size", 11)
		fl_lbl.add_theme_color_override("font_color", Color("#C084FC"))
		row.add_child(fl_lbl)

		var gap_lbl := Label.new()
		gap_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		gap_lbl.add_theme_font_size_override("font_size", 13)
		row.add_child(gap_lbl)

		var tire_lbl := Label.new()
		tire_lbl.custom_minimum_size = Vector2(22, 0)
		tire_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tire_lbl.add_theme_font_size_override("font_size", 14)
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

	# Футер лучшего круга в фиолетовом стиле F1
	_fastest_lbl = Label.new()
	_fastest_lbl.text = "FL: --:--.---"
	_fastest_lbl.add_theme_font_size_override("font_size", 12)
	_fastest_lbl.add_theme_color_override("font_color", Color("#C084FC"))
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
	_status_lbl.text = " %s " % track_status
	match track_status:
		"RAIN":
			_status_lbl.add_theme_color_override("font_color", Color("#38BDF8"))
		"PIT":
			_status_lbl.add_theme_color_override("font_color", Color("#F97316"))
		"FINISH":
			_status_lbl.add_theme_color_override("font_color", Color("#FACC15"))
		_:
			_status_lbl.add_theme_color_override("font_color", Color("#22C55E"))

	for i: int in range(mini(10, table.size())):
		var e: Dictionary = table[i]
		var r: Dictionary = _rows[i]
		var is_player := bool(e.get("is_player", false))
		var style: StyleBoxFlat = r["style"]
		style.bg_color = Color(0.24, 0.20, 0.06, 0.85) if is_player else Color(0.08, 0.11, 0.17, 0.65)

		var pos_lbl: Label = r["pos"]
		pos_lbl.text = "%d" % (i + 1)
		pos_lbl.add_theme_color_override("font_color", Color("#FACC15") if is_player else Color("#CBD5E1"))

		var start_pos := int(e.get("start_grid_pos", i + 1))
		var diff := start_pos - (i + 1)
		var delta_lbl: Label = r["delta"]
		if diff > 0:
			delta_lbl.text = "▲"
			delta_lbl.add_theme_color_override("font_color", Color("#22C55E"))
		elif diff < 0:
			delta_lbl.text = "▼"
			delta_lbl.add_theme_color_override("font_color", Color("#EF4444"))
		else:
			delta_lbl.text = "·"
			delta_lbl.add_theme_color_override("font_color", Color("#64748B"))

		var bar: ColorRect = r["bar"]
		bar.color = e.get("color", Color.WHITE) as Color

		var code_lbl: Label = r["code"]
		code_lbl.text = str(e.get("code", "---"))
		code_lbl.add_theme_color_override("font_color", Color("#FACC15") if is_player else Color("#F8FAFC"))

		var fl_lbl: Label = r["fl"]
		fl_lbl.text = "FL" if (fastest_driver_id != "" and str(e.get("driver_id", "")) == fastest_driver_id) else ""

		var gap_lbl: Label = r["gap"]
		var pen := int(e.get("penalties_sec", 0))
		if bool(e.get("in_pit", false)):
			gap_lbl.text = "PIT"
			gap_lbl.add_theme_color_override("font_color", Color("#F97316"))
		elif pen > 0 and is_player:
			gap_lbl.text = "+%ds PEN" % pen
			gap_lbl.add_theme_color_override("font_color", Color("#EF4444"))
		elif i == 0:
			gap_lbl.text = "INTERVAL"
			gap_lbl.add_theme_color_override("font_color", Color("#F8FAFC"))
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
