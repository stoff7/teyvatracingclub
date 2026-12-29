class_name StorySimulatorModal
extends Control
## Меню симуляции сюжетных гонок в стиле «Паддок» (TRCTheme).

signal closed

var _on_updated: Callable
var _log_lbl: RichTextLabel
var _summary_lbl: Label


func _init(on_updated: Callable = Callable()) -> void:
	_on_updated = on_updated


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	if SceneRouter.menu_nav != null:
		SceneRouter.menu_nav.register_scope(self)


func _exit_tree() -> void:
	if SceneRouter.menu_nav != null:
		SceneRouter.menu_nav.unregister_scope(self)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_close()
		get_viewport().set_input_as_handled()


func _build_ui() -> void:
	TRCTheme.create_modal_backdrop(self, 0.65)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(840, 620)
	panel.add_theme_stylebox_override("panel", TRCTheme.make_paddock_panel(false, 6))
	TRCTheme.attach_paddock_ornament(panel)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	# Заголовок
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	vbox.add_child(hdr)

	var ic := TRCTheme.make_icon_rect("sparkles", 22, TRCTheme.GOLD_BRIGHT)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(ic)

	var title := Label.new()
	title.text = "Симуляция сюжетных гонок и баланса"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(title, TRCTheme.font_paddock_display())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	var close_x := Button.new()
	close_x.custom_minimum_size = Vector2(44, 44)
	TRCTheme.style_button(close_x, "ghost", 16, "x")
	close_x.pressed.connect(_on_close)
	hdr.add_child(close_x)

	vbox.add_child(TRCTheme.make_divider())

	# Карточка сводки текущего этапа и баланса R&D
	var info_card := PanelContainer.new()
	var ic_sb := StyleBoxFlat.new()
	ic_sb.bg_color = Color(TRCTheme.INK_700.r, TRCTheme.INK_700.g, TRCTheme.INK_700.b, 0.72)
	ic_sb.border_color = TRCTheme.GOLD_HAIRLINE
	ic_sb.set_border_width_all(1)
	ic_sb.set_corner_radius_all(6)
	ic_sb.content_margin_left = 14
	ic_sb.content_margin_right = 14
	ic_sb.content_margin_top = 10
	ic_sb.content_margin_bottom = 10
	info_card.add_theme_stylebox_override("panel", ic_sb)
	vbox.add_child(info_card)

	_summary_lbl = Label.new()
	_summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary_lbl.add_theme_font_size_override("font_size", 14)
	_summary_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
	info_card.add_child(_summary_lbl)
	_refresh_summary()

	# Кнопки текущего этапа
	var sec_cur := _make_btn_card(vbox, "Текущий этап")
	var btn_pq := Button.new()
	btn_pq.text = "Симулировать практику + квалу"
	btn_pq.custom_minimum_size = Vector2(0, 44)
	TRCTheme.style_button(btn_pq, "secondary", 15, "play")
	btn_pq.pressed.connect(_on_sim_practice_and_quali)
	sec_cur.add_child(btn_pq)

	var btn_race := Button.new()
	btn_race.text = "Симулировать гонку (реалистично) → Пост-сюжет"
	btn_race.custom_minimum_size = Vector2(0, 46)
	TRCTheme.style_button(btn_race, "primary", 16, "flag")
	btn_race.pressed.connect(func() -> void: _on_sim_race(0))
	sec_cur.add_child(btn_race)

	var forced_row := HBoxContainer.new()
	forced_row.add_theme_constant_override("separation", 8)
	sec_cur.add_child(forced_row)
	for entry: Array in [[1, "Финиш P1 (Подиум)"], [5, "Финиш P5 (Очки)"], [9, "Финиш P9 (Вне очков)"]]:
		var fpos: int = entry[0]
		var fb := Button.new()
		fb.text = str(entry[1])
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb.custom_minimum_size = Vector2(0, 44)
		TRCTheme.style_button(fb, "secondary", 14)
		fb.pressed.connect(func() -> void: _on_sim_race(fpos))
		forced_row.add_child(fb)

	# Быстрая промотка до финала
	var sec_fast := _make_btn_card(vbox, "Быстрая проверка всего сезона")
	var ff_btn := Button.new()
	ff_btn.text = "Промотать оставшиеся этапы до финала (Этап 9 → Сюжет)"
	ff_btn.custom_minimum_size = Vector2(0, 44)
	TRCTheme.style_button(ff_btn, "secondary", 15, "zap")
	ff_btn.pressed.connect(_on_fast_forward_season)
	sec_fast.add_child(ff_btn)

	# Лог результатов симуляции
	_log_lbl = RichTextLabel.new()
	_log_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_lbl.bbcode_enabled = false
	_log_lbl.add_theme_font_size_override("normal_font_size", 13)
	_log_lbl.add_theme_color_override("default_color", TRCTheme.GOLD_BRIGHT)
	_log_lbl.text = "Здесь появятся результаты симуляций и прогресса команд.\n"
	vbox.add_child(_log_lbl)

	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.custom_minimum_size = Vector2(0, 44)
	TRCTheme.style_button(close_btn, "secondary", 15, "check")
	close_btn.pressed.connect(_on_close)
	vbox.add_child(close_btn)

	TRCTheme.animate_panel_enter(panel)


func _make_btn_card(parent: Control, heading: String) -> VBoxContainer:
	var card := PanelContainer.new()
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(TRCTheme.INK_700.r, TRCTheme.INK_700.g, TRCTheme.INK_700.b, 0.55)
	csb.border_color = TRCTheme.GOLD_HAIRLINE
	csb.set_border_width_all(1)
	csb.set_corner_radius_all(6)
	csb.content_margin_left = 14
	csb.content_margin_right = 14
	csb.content_margin_top = 10
	csb.content_margin_bottom = 10
	card.add_theme_stylebox_override("panel", csb)
	parent.add_child(card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)
	var lbl := Label.new()
	lbl.text = heading.to_upper()
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	TRCTheme.apply_font(lbl, TRCTheme.font_ui_bold())
	vb.add_child(lbl)
	return vb


func _refresh_summary() -> void:
	var r_idx := SeasonManager.current_round
	var r_info := SeasonManager.get_round_info(r_idx)
	var upg := GameState.car_upgrades
	var ai_bonus := SeasonManager.get_ai_season_upgrade_bonus("red_boar", r_idx)
	var rank := SeasonManager.get_player_season_rank()
	_summary_lbl.text = (
		"Этап %d / %d • %s | Фаза: %s | Позиция в чемпионате: P%d\n" % [
			r_idx + 1, SeasonManager.calendar.size(), str(r_info.get("title", "")), SeasonManager.weekend_phase, rank
		]
		+ "Прокачка игрока: SPD %d/5 (+%.2f) • DF %d/5 (+%.2f) • TIRE %d/5 (+%.2f) • ERS %d/5 (+%.2f) | Свободных очков: %d\n" % [
			int(upg.get("speed", 0)), float(upg.get("speed", 0)) * 0.30,
			int(upg.get("downforce", 0)), float(upg.get("downforce", 0)) * 0.30,
			int(upg.get("tire_wear", 0)), float(upg.get("tire_wear", 0)) * 0.35,
			int(upg.get("ers_capacity", 0)), float(upg.get("ers_capacity", 0)) * 0.35,
			GameState.development_points,
		]
		+ "Средний прогресс R&D соперников на этом этапе: SPD +%.2f • DF +%.2f • TIRE +%.2f • ERS +%.2f" % [
			float(ai_bonus["speed"]), float(ai_bonus["downforce"]),
			float(ai_bonus["tire_care"]), float(ai_bonus["ers"]),
		]
	)


func _on_sim_practice_and_quali() -> void:
	var p_res := SeasonManager.simulate_practice()
	var ref_lap := SeasonManager.get_reference_lap_sec()
	var q_lap := ref_lap + randf_range(-0.35, 0.55)
	var q1 := SeasonManager.evaluate_qualifying("q1", q_lap)
	var msg := "Практика: %s (+%d оч.) | Q1: P%d (%.2fс)" % [str(p_res["medal"]), int(p_res["points"]), int(q1["player_pos"]), q_lap]
	if bool(q1["advanced_to_q2"]):
		var q2_lap := ref_lap + randf_range(-0.55, 0.25)
		var q2 := SeasonManager.evaluate_qualifying("q2", q2_lap)
		msg += " → Q2: P%d (%.2fс)" % [int(q2["player_pos"]), q2_lap]
	_log_lbl.text += msg + "\n"
	_refresh_summary()
	if _on_updated.is_valid():
		_on_updated.call()


func _on_sim_race(forced_pos: int) -> void:
	var r_idx := SeasonManager.current_round
	var res := SeasonManager.simulate_career_race(forced_pos)
	var vn_id := "round_%02d_post" % (r_idx + 1)
	_log_lbl.text += "Этап %d завершён: P%d → переход в %s\n" % [r_idx + 1, res.player_position, vn_id]
	queue_free()
	SceneRouter.go_to_vn(vn_id, 0)


func _auto_spend_dev_points() -> void:
	var keys: Array[String] = ["speed", "downforce", "tire_wear", "ers_capacity"]
	while GameState.development_points > 0:
		var avail: Array[String] = []
		for k: String in keys:
			if int(GameState.car_upgrades.get(k, 0)) < 5:
				avail.append(k)
		if avail.is_empty():
			break
		var pick: String = avail[randi() % avail.size()]
		GameState.car_upgrades[pick] = int(GameState.car_upgrades.get(pick, 0)) + 1
		GameState.development_points -= 1


func _on_fast_forward_season() -> void:
	while SeasonManager.current_round < 8:
		var r_idx := SeasonManager.current_round
		SeasonManager.simulate_practice()
		_auto_spend_dev_points()
		var res := SeasonManager.simulate_career_race(0)
		_log_lbl.text += "Этап %d: P%d\n" % [r_idx + 1, res.player_position]
		SeasonManager.advance_to_next_round()
	SeasonManager.simulate_practice()
	_auto_spend_dev_points()
	var final_res := SeasonManager.simulate_career_race(0)
	_log_lbl.text += "Этап 9 (Финал): P%d → round_09_post\n" % final_res.player_position
	queue_free()
	SceneRouter.go_to_vn("round_09_post", 0)


func _on_close() -> void:
	closed.emit()
	queue_free()
