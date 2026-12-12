extends Control
## Хаб гоночного уик-энда: Практика (играть/симулировать), Квала Q1/Q2, Стратегия, Апгрейды и Таблица.

var _round_info: Dictionary
var _team: Dictionary
var _phase_box: VBoxContainer
var _dev_pts_lbl: Label
var _upgrade_rows: Dictionary = {}
var _start_compound: String = "medium"
var _pit_compound: String = "hard"
var _standings_overlay: Control = null


func _ready() -> void:
	_round_info = SeasonManager.get_round_info(SeasonManager.current_round)
	_team = GameState.get_team(GameState.selected_team_id)
	_build_ui()
	_refresh_phase_panel()
	_refresh_upgrades()
	AudioManager.play_music("res://assets/audio/music/vn_paddock.ogg")


func _build_ui() -> void:
	GenshinTheme.create_backdrop(self, "res://assets/2d/backgrounds/garage_pitwall.png", str(_round_info.get("title", "Гран-при")))

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 60)
	margin.add_theme_constant_override("margin_top", 56)
	margin.add_theme_constant_override("margin_right", 60)
	margin.add_theme_constant_override("margin_bottom", 46)
	add_child(margin)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 18)
	margin.add_child(outer)

	# Верхняя панель этапа и навигации
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	outer.add_child(top_bar)

	var title := Label.new()
	title.text = "✦  ЭТАП %d/%d • %s (%s)" % [
		SeasonManager.current_round + 1,
		SeasonManager.calendar.size(),
		str(_round_info.get("title", "")),
		str(_round_info.get("prototype", "")),
	]
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title)

	_add_nav_btn(top_bar, "Таблица F1", _open_standings)
	_add_nav_btn(top_bar, "Сохранить", func() -> void: add_child(SaveLoadModal.new("save")))
	_add_nav_btn(top_bar, "Загрузить", func() -> void: add_child(SaveLoadModal.new("load")))
	_add_nav_btn(top_bar, "Настройки", func() -> void: add_child(SettingsModal.new()))
	_add_nav_btn(top_bar, "В меню", func() -> void:
		SaveManager.save_profile()
		SceneRouter.go_to_main_menu()
	)

	# Прогресс-лента уик-энда
	var step_bar := PanelContainer.new()
	step_bar.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 10))
	outer.add_child(step_bar)
	var step_lbl := Label.new()
	var p1 := "[✓] Практика" if SeasonManager.practice_done else "[•] 1. Практика"
	var p2 := "[✓] Квала Q1/Q2 (P%d)" % SeasonManager.player_grid_pos if (SeasonManager.q1_done and SeasonManager.q2_done) else "[•] 2. Квала Q1→Q2"
	var p3 := "[•] 3. Стратегия и Старт Гонки"
	step_lbl.text = "%s    ───►    %s    ───►    %s      |      Команда: %s (Долг: %d шок.)" % [
		p1, p2, p3, str(_team.get("name", "")), GameState.chocolate_debt
	]
	step_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	step_lbl.add_theme_font_size_override("font_size", 17)
	step_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	step_bar.add_child(step_lbl)

	# Основная сетка: слева активная сессия уик-энда, справа апгрейды болида
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 24)
	outer.add_child(split)

	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_panel.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 16))
	split.add_child(left_panel)

	_phase_box = VBoxContainer.new()
	_phase_box.add_theme_constant_override("separation", 16)
	left_panel.add_child(_phase_box)

	var right_panel := PanelContainer.new()
	right_panel.custom_minimum_size = Vector2(460, 0)
	right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 16))
	split.add_child(right_panel)

	var r_box := VBoxContainer.new()
	r_box.add_theme_constant_override("separation", 14)
	right_panel.add_child(r_box)

	var upg_hdr := Label.new()
	upg_hdr.text = "✦  РАЗВИТИЕ БОЛИДА И ПИЛОТА  ✦"
	upg_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	upg_hdr.add_theme_font_size_override("font_size", 19)
	upg_hdr.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	r_box.add_child(upg_hdr)

	_dev_pts_lbl = Label.new()
	_dev_pts_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dev_pts_lbl.add_theme_font_size_override("font_size", 18)
	_dev_pts_lbl.add_theme_color_override("font_color", GenshinTheme.ACCENT_HYDRO)
	r_box.add_child(_dev_pts_lbl)
	r_box.add_child(GenshinTheme.make_divider())

	for u_pair: Array in [
		["speed", "Двигатель (Скорость)"],
		["downforce", "Аэродинамика (Прижим)"],
		["tire_wear", "Бережливость к шинам"],
		["ers_capacity", "Ёмкость батареи ERS"],
	]:
		var ukey: String = u_pair[0]
		var urow := HBoxContainer.new()
		urow.add_theme_constant_override("separation", 10)
		r_box.add_child(urow)

		var ulbl := Label.new()
		ulbl.text = u_pair[1]
		ulbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ulbl.add_theme_font_size_override("font_size", 16)
		ulbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
		urow.add_child(ulbl)

		var lvl_lbl := Label.new()
		lvl_lbl.custom_minimum_size = Vector2(72, 0)
		lvl_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		lvl_lbl.add_theme_font_size_override("font_size", 16)
		lvl_lbl.add_theme_color_override("font_color", GenshinTheme.GOLD)
		urow.add_child(lvl_lbl)

		var up_btn := Button.new()
		up_btn.text = "+1"
		up_btn.custom_minimum_size = Vector2(56, 38)
		GenshinTheme.style_button(up_btn, true, 16)
		up_btn.pressed.connect(func() -> void: _buy_upgrade(ukey))
		urow.add_child(up_btn)

		_upgrade_rows[ukey] = {"lbl": lvl_lbl, "btn": up_btn}


func _add_nav_btn(parent: Control, text: String, cb: Callable) -> void:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(124, 42)
	GenshinTheme.style_button(btn, false, 15)
	btn.pressed.connect(cb)
	parent.add_child(btn)


func _refresh_phase_panel() -> void:
	for ch: Node in _phase_box.get_children():
		ch.queue_free()

	if not SeasonManager.practice_done:
		_build_practice_ui()
	elif not SeasonManager.q1_done:
		_build_q1_ui()
	elif not SeasonManager.q2_done:
		_build_q2_ui()
	else:
		_build_strategy_ui()


func _build_practice_ui() -> void:
	_add_phase_header("1. СВОБОДНАЯ ПРАКТИКА (В СТИЛЕ FIFA)", "Заработай очки развития для прокачки болида перед квалификацией.")
	var targets := SeasonManager.get_practice_targets()
	var desc := Label.new()
	desc.text = "Испытание круга:\n• Золото (<= %.1fс): +3 очка развития\n• Серебро (<= %.1fс): +2 очка развития\n• Бронза (> %.1fс): +1 очко развития\n\nЕсли не хочется тратить время — можно симулировать за гарантированное Серебро (+2)." % [
		float(targets["gold"]), float(targets["silver"]), float(targets["silver"])
	]
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 19)
	desc.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	_phase_box.add_child(desc)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_phase_box.add_child(spacer)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 16)
	_phase_box.add_child(btn_row)

	var drive_btn := Button.new()
	drive_btn.text = "Выехать на трассу (1 быстрый круг)"
	drive_btn.custom_minimum_size = Vector2(360, 56)
	GenshinTheme.style_button(drive_btn, true, 19)
	drive_btn.pressed.connect(func() -> void:
		var cfg := SeasonManager.build_race_config(str(_round_info["track_id"]), "practice", 1)
		SceneRouter.start_race(cfg)
	)
	btn_row.add_child(drive_btn)

	var sim_btn := Button.new()
	sim_btn.text = "Симулировать практику (+2 очка)"
	sim_btn.custom_minimum_size = Vector2(320, 56)
	GenshinTheme.style_button(sim_btn, false, 18)
	sim_btn.pressed.connect(func() -> void:
		SeasonManager.simulate_practice()
		_refresh_phase_panel()
		_refresh_upgrades()
	)
	btn_row.add_child(sim_btn)


func _build_q1_ui() -> void:
	_add_phase_header("2. КВАЛИФИКАЦИЯ • СЕССИЯ Q1", "10 болидов борются за выход в Топ-6. Покажи 1 быстрый круг с хода!")
	var desc := Label.new()
	desc.text = "• Топ-6 проходят в финальную битву за поул-позицию (Q2).\n• Места 7–10 фиксируются на стартовой решётке гонки."
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 19)
	desc.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	_phase_box.add_child(desc)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_phase_box.add_child(spacer)

	var go_btn := Button.new()
	go_btn.text = "ВЫЕХАТЬ НА Q1 (1 БЫСТРЫЙ КРУГ)"
	go_btn.custom_minimum_size = Vector2(0, 58)
	GenshinTheme.style_button(go_btn, true, 20)
	go_btn.pressed.connect(func() -> void:
		var cfg := SeasonManager.build_race_config(str(_round_info["track_id"]), "q1", 1)
		SceneRouter.start_race(cfg)
	)
	_phase_box.add_child(go_btn)


func _build_q2_ui() -> void:
	_add_phase_header("2. КВАЛИФИКАЦИЯ • ФИНАЛ Q2 (ТОП-6)", "Ты прошла Q1 на позиции P%d! Разыграй поул-позицию в Q2." % SeasonManager.player_grid_pos)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_phase_box.add_child(spacer)

	var go_btn := Button.new()
	go_btn.text = "ВЫЕХАТЬ НА Q2 ЗА ПОУЛ"
	go_btn.custom_minimum_size = Vector2(0, 58)
	GenshinTheme.style_button(go_btn, true, 20)
	go_btn.pressed.connect(func() -> void:
		var cfg := SeasonManager.build_race_config(str(_round_info["track_id"]), "q2", 1)
		SceneRouter.start_race(cfg)
	)
	_phase_box.add_child(go_btn)


func _build_strategy_ui() -> void:
	_add_phase_header("3. ПИТ-УОЛЛ • ВЫБОР СТРАТЕГИИ ГОНКИ", "Стартовая позиция Юрио: P%d. Выбери шины на старт и плановый пит-стоп." % SeasonManager.player_grid_pos)

	var w_mode := str(_round_info.get("weather_mode", "dry"))
	var w_txt := "Прогноз: Сухо и ясно."
	if w_mode == "planned_rain":
		w_txt = "Прогноз: Во второй половине гонки ожидается сильный дождь (готовь Inter!)."
	elif w_mode == "fake_shamachurl":
		w_txt = "Прогноз: Радар кричит про 90% грозу из-за шамачурлов!"

	var w_lbl := Label.new()
	w_lbl.text = w_txt
	w_lbl.add_theme_font_size_override("font_size", 18)
	w_lbl.add_theme_color_override("font_color", GenshinTheme.ACCENT_HYDRO)
	_phase_box.add_child(w_lbl)

	# Выбор стартовых шин
	var s_row := HBoxContainer.new()
	s_row.add_theme_constant_override("separation", 12)
	_phase_box.add_child(s_row)
	var s_lbl := Label.new()
	s_lbl.text = "Старт на шинах:"
	s_lbl.custom_minimum_size = Vector2(210, 0)
	s_lbl.add_theme_font_size_override("font_size", 18)
	s_row.add_child(s_lbl)
	for c: String in ["soft", "medium", "hard"]:
		var cb := Button.new()
		cb.text = c.to_upper()
		cb.custom_minimum_size = Vector2(120, 42)
		GenshinTheme.style_button(cb, c == _start_compound, 16)
		cb.pressed.connect(func() -> void:
			_start_compound = c
			_refresh_phase_panel()
		)
		s_row.add_child(cb)

	# Выбор шин на пит-стоп
	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 12)
	_phase_box.add_child(p_row)
	var p_lbl := Label.new()
	p_lbl.text = "План пит-стопа:"
	p_lbl.custom_minimum_size = Vector2(210, 0)
	p_lbl.add_theme_font_size_override("font_size", 18)
	p_row.add_child(p_lbl)
	for c: String in ["soft", "medium", "hard", "inter"]:
		var pb := Button.new()
		pb.text = c.to_upper()
		pb.custom_minimum_size = Vector2(105, 42)
		GenshinTheme.style_button(pb, c == _pit_compound, 16)
		pb.pressed.connect(func() -> void:
			_pit_compound = c
			_refresh_phase_panel()
		)
		p_row.add_child(pb)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_phase_box.add_child(spacer)

	var race_btn := Button.new()
	race_btn.text = "НА СТАРТОВУЮ РЕШЁТКУ (ГОНКА 5 КРУГОВ)"
	race_btn.custom_minimum_size = Vector2(0, 62)
	GenshinTheme.style_button(race_btn, true, 22)
	race_btn.pressed.connect(func() -> void:
		var cfg := SeasonManager.build_race_config(str(_round_info["track_id"]), "race", 5)
		cfg.player_strategy = {
			"start_compound": _start_compound,
			"planned_pit_lap": 3,
			"next_compound": _pit_compound,
		}
		SeasonManager.weekend_phase = "race"
		SaveManager.save_profile()
		SceneRouter.start_race(cfg)
	)
	_phase_box.add_child(race_btn)


func _add_phase_header(title_txt: String, sub_txt: String) -> void:
	var t := Label.new()
	t.text = "✦  %s" % title_txt
	t.add_theme_font_size_override("font_size", 24)
	t.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	_phase_box.add_child(t)

	var s := Label.new()
	s.text = sub_txt
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.add_theme_font_size_override("font_size", 17)
	s.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
	_phase_box.add_child(s)
	_phase_box.add_child(GenshinTheme.make_divider())


func _refresh_upgrades() -> void:
	_dev_pts_lbl.text = "Доступно очков развития: %d" % GameState.development_points
	for ukey: String in _upgrade_rows.keys():
		var row: Dictionary = _upgrade_rows[ukey]
		var lvl := int(GameState.car_upgrades.get(ukey, 0))
		(row["lbl"] as Label).text = "Ур. %d / 5" % lvl
		(row["btn"] as Button).disabled = (GameState.development_points <= 0 or lvl >= 5)


func _buy_upgrade(ukey: String) -> void:
	var lvl := int(GameState.car_upgrades.get(ukey, 0))
	if GameState.development_points <= 0 or lvl >= 5:
		return
	GameState.development_points -= 1
	GameState.car_upgrades[ukey] = lvl + 1
	SaveManager.save_profile()
	_refresh_upgrades()


func _open_standings() -> void:
	if _standings_overlay != null:
		return
	_standings_overlay = Control.new()
	_standings_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_standings_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.08, 0.80)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_standings_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_standings_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(720, 560)
	panel.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 16))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var hdr := Label.new()
	hdr.text = "✦  КУБОК КОНСТРУКТОРОВ (9 КОМАНД)  ✦"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 24)
	hdr.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	vbox.add_child(hdr)

	var teams := GameState.get_all_teams().duplicate()
	teams.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa := int(SeasonManager.constructor_points.get(str(a["id"]), 0))
		var pb := int(SeasonManager.constructor_points.get(str(b["id"]), 0))
		return pa > pb
	)
	for i: int in range(teams.size()):
		var td: Dictionary = teams[i]
		var tid := str(td["id"])
		var pts := int(SeasonManager.constructor_points.get(tid, 0))
		var lbl := Label.new()
		lbl.text = "%d. %-26s (%s) — %d оч." % [i + 1, str(td["name"]), str(td["nation"]), pts]
		lbl.add_theme_font_size_override("font_size", 18)
		lbl.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT if tid == GameState.selected_team_id else GenshinTheme.TEXT_LIGHT)
		vbox.add_child(lbl)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.custom_minimum_size = Vector2(0, 46)
	GenshinTheme.style_button(close_btn, true, 18)
	close_btn.pressed.connect(func() -> void:
		_standings_overlay.queue_free()
		_standings_overlay = null
	)
	vbox.add_child(close_btn)
