extends Control
## Экран выбора 1 из 9 команд Тейвата в стиле Modern Anime Glass-Tech.

var _teams: Array = []
var _selected_id: String = "barbatos_williams"
var _team_buttons: Dictionary = {}

var _detail_banner: ColorRect
var _detail_nation: Label
var _detail_name: Label
var _detail_ref: Label
var _detail_desc: Label
var _detail_roster: Label
var _stat_bars: Dictionary = {}
var _stat_vals: Dictionary = {}
var _diff_buttons: Dictionary = {}
var _quick_track_id: String = "mondstadt"


func _ready() -> void:
	_teams = GameState.get_all_teams()
	_selected_id = GameState.selected_team_id
	_build_ui()
	_select_team(_selected_id)
	_select_difficulty(GameState.difficulty)


func _build_ui() -> void:
	GenshinTheme.create_backdrop(self, "res://assets/2d/backgrounds/paddock_day.png", "Подписание контракта • 9 конюшен")

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 56)
	margin.add_theme_constant_override("margin_top", 44)
	margin.add_theme_constant_override("margin_right", 56)
	margin.add_theme_constant_override("margin_bottom", 42)
	add_child(margin)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 20)
	margin.add_child(outer)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 16)
	outer.add_child(top_bar)

	var back_btn := Button.new()
	back_btn.text = "В меню"
	back_btn.custom_minimum_size = Vector2(138, 44)
	GenshinTheme.style_button(back_btn, false, 16, "arrow-left", true)
	back_btn.pressed.connect(func() -> void: SceneRouter.go_to_main_menu())
	top_bar.add_child(back_btn)

	var heading := Label.new()
	heading.text = "ВЫБОР КОМАНДЫ ДЛЯ ЮРИО (ЛЮМИН)"
	heading.add_theme_font_size_override("font_size", 28)
	heading.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	GenshinTheme.apply_font(heading, GenshinTheme.font_display())
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(heading)

	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 28)
	outer.add_child(split)

	var left_glass := PanelContainer.new()
	left_glass.custom_minimum_size = Vector2(540, 0)
	left_glass.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_glass.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 18))
	split.add_child(left_glass)

	var left_scroll := ScrollContainer.new()
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_glass.add_child(left_scroll)

	var left_list := VBoxContainer.new()
	left_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_list.add_theme_constant_override("separation", 9)
	left_scroll.add_child(left_list)

	for item: Variant in _teams:
		if not (item is Dictionary):
			continue
		var team: Dictionary = item
		var tid := str(team.get("id", ""))
		var btn := _create_team_row_button(team)
		btn.pressed.connect(func() -> void: _select_team(tid))
		left_list.add_child(btn)
		_team_buttons[tid] = btn

	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 20))
	split.add_child(right_panel)

	var r_vbox := VBoxContainer.new()
	r_vbox.add_theme_constant_override("separation", 14)
	right_panel.add_child(r_vbox)

	_detail_banner = ColorRect.new()
	_detail_banner.custom_minimum_size = Vector2(0, 6)
	r_vbox.add_child(_detail_banner)

	_detail_nation = Label.new()
	_detail_nation.add_theme_font_size_override("font_size", 14)
	_detail_nation.add_theme_color_override("font_color", GenshinTheme.ACCENT_HYDRO)
	GenshinTheme.apply_font(_detail_nation, GenshinTheme.font_ui_bold())
	r_vbox.add_child(_detail_nation)

	_detail_name = Label.new()
	_detail_name.add_theme_font_size_override("font_size", 38)
	_detail_name.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	GenshinTheme.apply_font(_detail_name, GenshinTheme.font_display())
	r_vbox.add_child(_detail_name)

	_detail_ref = Label.new()
	_detail_ref.add_theme_font_size_override("font_size", 16)
	_detail_ref.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	r_vbox.add_child(_detail_ref)

	_detail_desc = Label.new()
	_detail_desc.add_theme_font_size_override("font_size", 17)
	_detail_desc.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r_vbox.add_child(_detail_desc)

	r_vbox.add_child(GenshinTheme.make_divider())

	var roster_card := PanelContainer.new()
	roster_card.add_theme_stylebox_override("panel", GenshinTheme.make_glass_card(12, false))
	r_vbox.add_child(roster_card)

	_detail_roster = Label.new()
	_detail_roster.add_theme_font_size_override("font_size", 16)
	_detail_roster.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	roster_card.add_child(_detail_roster)

	var stats_box := VBoxContainer.new()
	stats_box.add_theme_constant_override("separation", 10)
	r_vbox.add_child(stats_box)

	var stat_labels: Dictionary = {
		"speed": "Максималка и двигатель",
		"downforce": "Прижимная сила",
		"tire_care": "Бережливость к шинам",
		"ers": "Батарея ERS",
	}
	for skey: String in ["speed", "downforce", "tire_care", "ers"]:
		var srow := HBoxContainer.new()
		srow.add_theme_constant_override("separation", 12)
		stats_box.add_child(srow)
		var slbl := Label.new()
		slbl.text = stat_labels[skey]
		slbl.custom_minimum_size = Vector2(240, 0)
		slbl.add_theme_font_size_override("font_size", 15)
		slbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
		srow.add_child(slbl)

		var bar := ProgressBar.new()
		bar.max_value = 10.0
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 12)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		GenshinTheme.style_progress_bar(bar, GenshinTheme.ACCENT_HYDRO)
		srow.add_child(bar)
		_stat_bars[skey] = bar

		var v_lbl := Label.new()
		v_lbl.custom_minimum_size = Vector2(48, 0)
		v_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v_lbl.add_theme_font_size_override("font_size", 14)
		v_lbl.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
		GenshinTheme.apply_font(v_lbl, GenshinTheme.font_mono_bold())
		srow.add_child(v_lbl)
		_stat_vals[skey] = v_lbl

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r_vbox.add_child(spacer)

	if not GameState.in_career_mode:
		var track_row := HBoxContainer.new()
		track_row.add_theme_constant_override("separation", 12)
		r_vbox.add_child(track_row)

		var track_lbl := Label.new()
		track_lbl.text = "Трасса заезда"
		track_lbl.custom_minimum_size = Vector2(180, 0)
		track_lbl.add_theme_font_size_override("font_size", 16)
		track_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
		track_row.add_child(track_lbl)

		var track_opt := OptionButton.new()
		track_opt.custom_minimum_size = Vector2(360, 42)
		track_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		GenshinTheme.style_option_button(track_opt, 15)
		for i: int in range(SeasonManager.calendar.size()):
			var c_entry: Dictionary = SeasonManager.calendar[i]
			var tid: String = str(c_entry.get("track_id", "mondstadt"))
			var title: String = "%d. %s (%s)" % [i + 1, str(c_entry.get("title", tid)), str(c_entry.get("prototype", ""))]
			track_opt.add_item(title, i)
			track_opt.set_item_metadata(i, tid)
		track_opt.item_selected.connect(func(idx: int) -> void:
			_quick_track_id = str(track_opt.get_item_metadata(idx))
		)
		track_row.add_child(track_opt)

	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 10)
	r_vbox.add_child(diff_row)

	var diff_lbl := Label.new()
	diff_lbl.text = "Сложность ИИ"
	diff_lbl.custom_minimum_size = Vector2(180, 0)
	diff_lbl.add_theme_font_size_override("font_size", 16)
	diff_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	diff_row.add_child(diff_lbl)

	for d_entry: Array in [["rookie", "Новичок"], ["racer", "Гонщик"], ["tutututu", "ТУТУТУТУ"]]:
		var d_id: String = d_entry[0]
		var d_btn := Button.new()
		d_btn.text = d_entry[1]
		d_btn.custom_minimum_size = Vector2(132, 40)
		d_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d_btn.pressed.connect(func() -> void: _select_difficulty(d_id))
		diff_row.add_child(d_btn)
		_diff_buttons[d_id] = d_btn

	var start_btn := Button.new()
	start_btn.text = "Подписать контракт и начать сезон" if GameState.in_career_mode else "Выйти на трассу (Быстрый заезд)"
	start_btn.custom_minimum_size = Vector2(0, 56)
	GenshinTheme.style_button(start_btn, true, 19, "play", true)
	start_btn.pressed.connect(_on_confirm_team)
	r_vbox.add_child(start_btn)

	GenshinTheme.animate_panel_enter(right_panel)


func _create_team_row_button(team: Dictionary) -> Button:
	var colors: Dictionary = team.get("colors", {})
	var primary := Color.from_string(str(colors.get("primary", "#2563EB")), Color.BLUE)
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 58)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.text = "%s  •  %s" % [str(team.get("nation", "")), str(team.get("name", ""))]
	btn.set_meta("team_primary", primary)
	GenshinTheme.style_button(btn, false, 16)
	return btn


func _select_team(team_id: String) -> void:
	_selected_id = team_id
	GameState.selected_team_id = team_id
	var team := GameState.get_team(team_id)
	var colors: Dictionary = team.get("colors", {})
	var primary := Color.from_string(str(colors.get("primary", "#2563EB")), Color.BLUE)

	_detail_banner.color = primary
	_detail_nation.text = "РЕГИОН: %s" % str(team.get("nation", "")).to_upper()
	_detail_name.text = str(team.get("name", ""))
	_detail_ref.text = "Прототип F1: %s" % str(team.get("f1_reference", ""))
	_detail_desc.text = str(team.get("description", ""))
	_detail_roster.text = "Босс команды: %s  |  Напарник Юрио: %s\nКресло уступает: %s  |  Тим-радио: %s" % [
		str(team.get("boss", "")),
		str(team.get("lead_driver", "")),
		str(team.get("teammate", "")),
		str(team.get("engineer", "")),
	]

	var stats: Dictionary = team.get("stats", {})
	for skey: String in _stat_bars.keys():
		var val := float(stats.get(skey, 5))
		var bar := _stat_bars[skey] as ProgressBar
		bar.value = val
		GenshinTheme.style_progress_bar(bar, primary.lightened(0.18))
		(_stat_vals[skey] as Label).text = "%d/10" % int(round(val))

	for tid: String in _team_buttons.keys():
		var b := _team_buttons[tid] as Button
		var selected := (tid == team_id)
		var t_col := b.get_meta("team_primary", GenshinTheme.ACCENT_HYDRO) as Color
		var sb := GenshinTheme.make_button_style(false, "hover" if selected else "normal", 12)
		if selected:
			sb.bg_color = Color(t_col.r * 0.24, t_col.g * 0.24, t_col.b * 0.24, 0.88)
			sb.border_color = t_col.lightened(0.25)
			sb.set_border_width_all(2)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_color_override("font_color", Color("#FFFFFF") if selected else GenshinTheme.TEXT_LIGHT)


func _select_difficulty(diff_id: String) -> void:
	GameState.difficulty = diff_id
	for k: String in _diff_buttons.keys():
		GenshinTheme.style_button(_diff_buttons[k] as Button, k == diff_id, 15, "", k == diff_id)


func _on_confirm_team() -> void:
	if GameState.in_career_mode:
		SeasonManager.weekend_phase = "vn_pre"
		SaveManager.save_profile()
		SceneRouter.go_to_vn("round_01_pre", 0)
	else:
		SaveManager.save_profile()
		var laps := SeasonManager.get_track_default_laps(_quick_track_id)
		var cfg := SeasonManager.build_race_config(_quick_track_id, "race", laps)
		SceneRouter.start_race(cfg)
