extends Control
## Главное меню в уютном аниме-ВН стиле (дух Genshin Impact).

var _debt_label: Label


func _ready() -> void:
	_build_ui()
	AudioManager.play_music("res://assets/audio/music/menu_theme.ogg")


func _build_ui() -> void:
	GenshinTheme.create_backdrop(self, "res://assets/2d/backgrounds/menu_key_art.png", "Teyvat Grand Prix • Сезон Тайного Санты")

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 96)
	margin.add_theme_constant_override("margin_top", 82)
	margin.add_theme_constant_override("margin_right", 96)
	margin.add_theme_constant_override("margin_bottom", 64)
	add_child(margin)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 20)
	margin.add_child(main_vbox)

	# Левая колонка: заголовок и классическое меню ВН (правая часть открыта под арт)
	var left_col := VBoxContainer.new()
	left_col.custom_minimum_size = Vector2(560, 0)
	left_col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.add_theme_constant_override("separation", 18)
	main_vbox.add_child(left_col)

	var badge := Label.new()
	badge.text = "✦  ВИЗУАЛЬНАЯ НОВЕЛЛА & 3D F1-АРКАДА  ✦"
	badge.add_theme_font_size_override("font_size", 17)
	badge.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	left_col.add_child(badge)

	var title := Label.new()
	title.text = "TEYVAT RACING CLUB"
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	left_col.add_child(title)

	var sub := Label.new()
	sub.text = "Люмин «Юрио» выходит на стартовую решётку 9 наций. Интриги паддока с Нин Гуан и Варкой, пит-стопы и метеорологи-шамачурлы."
	sub.add_theme_font_size_override("font_size", 19)
	sub.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_col.add_child(sub)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	left_col.add_child(gap)

	var btn_box := VBoxContainer.new()
	btn_box.custom_minimum_size = Vector2(460, 0)
	btn_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	btn_box.add_theme_constant_override("separation", 12)
	left_col.add_child(btn_box)

	var latest_slot := SaveManager.get_latest_slot()
	if latest_slot >= 0:
		var summary := SaveManager.get_save_summary(SaveManager.get_slot_path(latest_slot))
		var cont_txt := "Продолжить (%s • Этап %d/%d)" % [
			str(summary.get("team_name", "")),
			int(summary.get("round_number", 1)),
			int(summary.get("total_rounds", 9)),
		]
		_add_vn_btn(btn_box, cont_txt, true, func() -> void: _on_continue_slot(latest_slot))

	_add_vn_btn(btn_box, "Новая история (Карьера)", latest_slot < 0, _on_new_career)
	_add_vn_btn(btn_box, "Мультиплеер (до 6 игроков)", false, _on_open_multiplayer)
	_add_vn_btn(btn_box, "Загрузить сохранение", false, _on_open_load)
	_add_vn_btn(btn_box, "Быстрый заезд (Выбор трассы)", false, _on_quick_drive)
	_add_vn_btn(btn_box, "Памятка пилота (Обучение)", false, _on_open_tutorial)
	_add_vn_btn(btn_box, "Настройки звука и игры", false, _on_open_settings)
	_add_vn_btn(btn_box, "Выход", false, _on_quit)

	# Нижняя строка
	var footer := HBoxContainer.new()
	main_vbox.add_child(footer)

	var hint := Label.new()
	hint.text = "Управление: WASD • Space ERS • E DRS • P Пит-стоп • C Камера"
	hint.add_theme_font_size_override("font_size", 15)
	hint.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(hint)

	_debt_label = Label.new()
	_debt_label.add_theme_font_size_override("font_size", 17)
	_debt_label.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	footer.add_child(_debt_label)
	_update_debt_label()


func _add_vn_btn(parent: Control, text: String, primary: bool, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(460, 48)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	GenshinTheme.style_button(btn, primary, 20)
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
