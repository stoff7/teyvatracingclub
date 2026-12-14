extends Control
## Главное меню в стиле Modern Anime Glass-Tech (PlayStation + Glassmorphism).

var _debt_label: Label


func _ready() -> void:
	_build_ui()
	AudioManager.play_music("res://assets/audio/music/menu_theme.ogg")


func _build_ui() -> void:
	GenshinTheme.create_backdrop(self, "res://assets/2d/backgrounds/menu_key_art.png", "Teyvat Grand Prix • Сезон Тайного Санты")

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 72)
	margin.add_theme_constant_override("margin_top", 56)
	margin.add_theme_constant_override("margin_right", 72)
	margin.add_theme_constant_override("margin_bottom", 40)
	add_child(margin)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 18)
	margin.add_child(main_vbox)

	# Левая асимметричная стеклянная колонка (правая часть открыта под ключевой арт)
	var hero_wrap := HBoxContainer.new()
	hero_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(hero_wrap)

	var glass_rail := PanelContainer.new()
	glass_rail.custom_minimum_size = Vector2(560, 0)
	glass_rail.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	glass_rail.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	glass_rail.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 22))
	hero_wrap.add_child(glass_rail)

	var left_col := VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 14)
	glass_rail.add_child(left_col)

	var badge_row := HBoxContainer.new()
	left_col.add_child(badge_row)
	var badge := GenshinTheme.make_pill_badge(
		"ВИЗУАЛЬНАЯ НОВЕЛЛА • 3D F1",
		GenshinTheme.ACCENT_HYDRO,
		Color(0.08, 0.14, 0.24, 0.85),
		Color(0.13, 0.78, 0.94, 0.42),
		"sparkles",
		12
	)
	badge_row.add_child(badge)

	var title := Label.new()
	title.text = "TEYVAT RACING CLUB"
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	GenshinTheme.apply_font(title, GenshinTheme.font_display_light())
	left_col.add_child(title)

	var sub := Label.new()
	sub.text = "Люмин «Юрио» выходит на стартовую решётку 9 наций. Интриги паддока с Нин Гуан и Варкой, пит-стопы и метеорологи-шамачурлы."
	sub.add_theme_font_size_override("font_size", 16)
	sub.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_col.add_child(sub)

	left_col.add_child(GenshinTheme.make_divider())

	var btn_box := VBoxContainer.new()
	btn_box.add_theme_constant_override("separation", 9)
	left_col.add_child(btn_box)

	var latest_slot := SaveManager.get_latest_slot()
	if latest_slot >= 0:
		var summary := SaveManager.get_save_summary(SaveManager.get_slot_path(latest_slot))
		var cont_txt := "Продолжить (%s • Этап %d/%d)" % [
			str(summary.get("team_name", "")),
			int(summary.get("round_number", 1)),
			int(summary.get("total_rounds", 9)),
		]
		_add_menu_btn(btn_box, cont_txt, true, "play", func() -> void: _on_continue_slot(latest_slot))

	_add_menu_btn(btn_box, "Новая история (Карьера)", latest_slot < 0, "sparkles", _on_new_career)
	_add_menu_btn(btn_box, "Мультиплеер (до 6 игроков)", false, "users", _on_open_multiplayer)
	_add_menu_btn(btn_box, "Загрузить сохранение", false, "folder-open", _on_open_load)
	_add_menu_btn(btn_box, "Быстрый заезд (Выбор трассы)", false, "zap", _on_quick_drive)

	var util_row := HBoxContainer.new()
	util_row.add_theme_constant_override("separation", 10)
	btn_box.add_child(util_row)

	var tut_btn := _add_compact_btn(util_row, "Памятка", "book-open", _on_open_tutorial)
	tut_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var set_btn := _add_compact_btn(util_row, "Настройки", "settings", _on_open_settings)
	set_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var quit_btn := _add_compact_btn(util_row, "Выход", "log-out", _on_quit)
	quit_btn.custom_minimum_size = Vector2(118, 44)

	# Нижняя стеклянная полоса управления и долга перед Сантой
	var footer_panel := PanelContainer.new()
	footer_panel.add_theme_stylebox_override("panel", GenshinTheme.make_hud_panel(14))
	main_vbox.add_child(footer_panel)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)
	footer_panel.add_child(footer)

	var k_ic := GenshinTheme.make_icon_rect("gauge", 16, GenshinTheme.ACCENT_HYDRO)
	k_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(k_ic)

	var hint := Label.new()
	hint.text = "WASD Управление  |  Space ERS  |  E DRS  |  P Пит-стоп  |  C Камера  |  R Возврат на трассу"
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
	GenshinTheme.apply_font(hint, GenshinTheme.font_mono())
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(hint)

	var debt_ic := GenshinTheme.make_icon_rect("trophy", 16, GenshinTheme.GOLD_BRIGHT)
	debt_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(debt_ic)

	_debt_label = Label.new()
	_debt_label.add_theme_font_size_override("font_size", 15)
	_debt_label.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	GenshinTheme.apply_font(_debt_label, GenshinTheme.font_ui_semibold())
	footer.add_child(_debt_label)
	_update_debt_label()

	GenshinTheme.animate_panel_enter(glass_rail)


func _add_menu_btn(parent: Control, text: String, primary: bool, icon_name: String, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(0, 48)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	GenshinTheme.style_button(btn, primary, 17, icon_name, primary)
	btn.pressed.connect(cb)
	parent.add_child(btn)
	return btn


func _add_compact_btn(parent: Control, text: String, icon_name: String, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(0, 44)
	GenshinTheme.style_button(btn, false, 15, icon_name)
	btn.pressed.connect(cb)
	parent.add_child(btn)
	return btn


func _update_debt_label() -> void:
	if GameState.chocolate_debt > 0:
		_debt_label.text = "Долг перед Тайным Сантой: %d шок." % GameState.chocolate_debt
	else:
		_debt_label.text = "Долг по шоколадкам: 0"


func _on_continue_slot(slot_idx: int) -> void:
	SaveManager.load_from_slot(slot_idx)
	if GameState.in_career_mode:
		if SeasonManager.weekend_phase in ["vn_pre", "vn_post"] and GameState.current_vn_id != "":
			SceneRouter.go_to_vn(GameState.current_vn_id, GameState.current_vn_index)
		else:
			SceneRouter.go_to_weekend_hub()
	else:
		var info := SeasonManager.get_round_info(SeasonManager.current_round)
		var tid := str(info.get("track_id", "mondstadt"))
		SceneRouter.start_race(SeasonManager.build_race_config(tid, "race", SeasonManager.get_track_default_laps(tid)))


func _on_new_career() -> void:
	GameState.reset_career_progress(true)
	GameState.in_career_mode = true
	SeasonManager.start_new_season()
	SaveManager.save_profile()
	SceneRouter.go_to_vn("prologue", 0)


func _on_open_multiplayer() -> void:
	GameState.in_career_mode = false
	SceneRouter.go_to_multiplayer_lobby()


func _on_open_load() -> void:
	add_child(SaveLoadModal.new("load"))


func _on_quick_drive() -> void:
	GameState.in_career_mode = false
	SceneRouter.go_to_team_select()


func _on_open_tutorial() -> void:
	add_child(TutorialModal.new())


func _on_open_settings() -> void:
	add_child(SettingsModal.new())


func _on_quit() -> void:
	get_tree().quit()
