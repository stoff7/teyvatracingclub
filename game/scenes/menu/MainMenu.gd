extends Control
## Главное меню в стиле «Паддок» (docs/UI_DESIGN_SYSTEM.md §8.1).

var _debt_label: Label


func _ready() -> void:
	_build_ui()
	AudioManager.play_music("res://assets/audio/music/menu_theme.ogg")
	if SceneRouter.menu_nav != null:
		SceneRouter.menu_nav.focus_default_deferred(self)


func _build_ui() -> void:
	TRCTheme.create_backdrop(self, "res://assets/2d/backgrounds/menu_key_art.png", "")

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 72)
	margin.add_theme_constant_override("margin_top", 56)
	margin.add_theme_constant_override("margin_right", 72)
	margin.add_theme_constant_override("margin_bottom", 56)
	add_child(margin)

	# Левая колонка «Паддок» (правая часть полностью открыта под тёплый key art)
	var hero_wrap := HBoxContainer.new()
	hero_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(hero_wrap)

	var rail := PanelContainer.new()
	rail.custom_minimum_size = Vector2(560, 0)
	rail.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rail.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var rail_sb := TRCTheme.make_paddock_panel(false, 6)
	rail_sb.content_margin_left = 38
	rail_sb.content_margin_right = 38
	rail_sb.content_margin_top = 32
	rail_sb.content_margin_bottom = 28
	rail.add_theme_stylebox_override("panel", rail_sb)
	hero_wrap.add_child(rail)
	TRCTheme.attach_paddock_ornament(rail)

	var left_col := VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 14)
	rail.add_child(left_col)

	var eyebrow := Label.new()
	eyebrow.text = "ПОДАРОК ОТ ТАЙНОГО САНТЫ НА НОВЫЙ ГОД"
	eyebrow.add_theme_font_size_override("font_size", 12)
	eyebrow.add_theme_color_override("font_color", TRCTheme.GOLD)
	TRCTheme.apply_font(eyebrow, TRCTheme.font_ui_semibold())
	left_col.add_child(eyebrow)

	var title := Label.new()
	title.text = "TEYVAT RACING CLUB"
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(title, TRCTheme.font_paddock_display())
	left_col.add_child(title)

	var sub := Label.new()
	sub.text = "Девять наций на стартовой решётке — от паддока до клетчатого флага."
	sub.add_theme_font_size_override("font_size", 16)
	sub.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_col.add_child(sub)

	left_col.add_child(TRCTheme.make_divider())

	var btn_box := VBoxContainer.new()
	btn_box.add_theme_constant_override("separation", 10)
	left_col.add_child(btn_box)

	var latest_slot := SaveManager.get_latest_slot()
	if latest_slot >= 0:
		var summary := SaveManager.get_save_summary(SaveManager.get_slot_path(latest_slot))
		var cont_txt := "Продолжить (%s • Этап %d/%d)" % [
			str(summary.get("team_name", "")),
			int(summary.get("round_number", 1)),
			int(summary.get("total_rounds", 9)),
		]
		_add_menu_btn(btn_box, cont_txt, "primary", "play", func() -> void: _on_continue_slot(latest_slot))

	_add_menu_btn(btn_box, "Новая история", "primary" if latest_slot < 0 else "secondary", "sparkles", _on_new_career)
	_add_menu_btn(btn_box, "Мультиплеер (до 6 игроков)", "secondary", "users", _on_open_multiplayer)
	_add_menu_btn(btn_box, "Загрузить сохранение", "secondary", "folder-open", _on_open_load)
	_add_menu_btn(btn_box, "Быстрый заезд", "secondary", "zap", _on_quick_drive)

	left_col.add_child(TRCTheme.make_divider())

	var util_row := HBoxContainer.new()
	util_row.add_theme_constant_override("separation", 8)
	util_row.alignment = BoxContainer.ALIGNMENT_CENTER
	left_col.add_child(util_row)

	_add_ghost_btn(util_row, "Памятка", "book-open", _on_open_tutorial)
	_add_ghost_btn(util_row, "Настройки", "settings", _on_open_settings)
	_add_ghost_btn(util_row, "Выход", "log-out", _on_quit)

	# Бейдж-печать «Долг по шоколадкам» в правом нижнем углу
	var seal := PanelContainer.new()
	seal.anchor_left = 1.0
	seal.anchor_right = 1.0
	seal.anchor_top = 1.0
	seal.anchor_bottom = 1.0
	seal.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	seal.grow_vertical = Control.GROW_DIRECTION_BEGIN
	seal.offset_left = 0
	seal.offset_right = -48
	seal.offset_top = 0
	seal.offset_bottom = -36
	var seal_sb := TRCTheme.make_paddock_panel(false, 6)
	seal_sb.border_color = TRCTheme.GOLD
	seal_sb.content_margin_left = 18
	seal_sb.content_margin_right = 18
	seal_sb.content_margin_top = 10
	seal_sb.content_margin_bottom = 10
	seal.add_theme_stylebox_override("panel", seal_sb)
	seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(seal)

	var seal_row := HBoxContainer.new()
	seal_row.alignment = BoxContainer.ALIGNMENT_CENTER
	seal_row.add_theme_constant_override("separation", 10)
	seal.add_child(seal_row)

	var debt_ic := TRCTheme.make_icon_rect("trophy", 18, TRCTheme.GOLD_BRIGHT)
	debt_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	seal_row.add_child(debt_ic)

	_debt_label = Label.new()
	_debt_label.add_theme_font_size_override("font_size", 15)
	_debt_label.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(_debt_label, TRCTheme.font_ui_semibold())
	seal_row.add_child(_debt_label)
	_update_debt_label()

	TRCTheme.animate_panel_enter(rail)


func _add_menu_btn(parent: Control, text: String, variant: String, icon_name: String, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(0, 48)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	TRCTheme.style_button(btn, variant, 18, icon_name)
	btn.pressed.connect(cb)
	parent.add_child(btn)
	return btn


func _add_ghost_btn(parent: Control, text: String, icon_name: String, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(0, 44)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TRCTheme.style_button(btn, "ghost", 15, icon_name)
	btn.pressed.connect(cb)
	parent.add_child(btn)
	return btn


func _update_debt_label() -> void:
	if GameState.chocolate_debt > 0:
		_debt_label.text = "Долг к Новому году: %d шок." % GameState.chocolate_debt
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
