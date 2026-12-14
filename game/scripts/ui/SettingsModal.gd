class_name SettingsModal
extends Control
## Модальное окно настроек звука, текста ВН, сложности и ассистов (в т.ч. Казуал-режима).

signal closed

var _master_slider: HSlider
var _music_slider: HSlider
var _sfx_slider: HSlider
var _master_val: Label
var _music_val: Label
var _sfx_val: Label
var _text_speed_btns: Array[Button] = []
var _diff_btns: Dictionary = {}
var _casual_check: CheckButton
var _tc_check: CheckButton
var _abs_check: CheckButton
var _full_check: CheckButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func _build_ui() -> void:
	GenshinTheme.create_modal_backdrop(self, 0.62)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(820, 700)
	panel.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 20))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	# Заголовок с иконкой и кнопкой закрытия
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	vbox.add_child(hdr)

	var h_icon := GenshinTheme.make_icon_rect("settings", 22, GenshinTheme.ACCENT_HYDRO)
	h_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(h_icon)

	var title := Label.new()
	title.text = "НАСТРОЙКИ ИГРЫ И ЗВУКА"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	GenshinTheme.apply_font(title, GenshinTheme.font_display())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	var close_x := Button.new()
	close_x.custom_minimum_size = Vector2(40, 40)
	GenshinTheme.style_button(close_x, false, 16, "x", true)
	close_x.pressed.connect(_on_close)
	hdr.add_child(close_x)

	vbox.add_child(GenshinTheme.make_divider())

	# Секция 1: Звук и отображение
	var sec1 := _make_section_card(vbox, "volume-2", "Звук и визуальная новелла")
	_master_slider = _add_slider_row(sec1, "Общая громкость", AudioManager.master_volume, func(v: float) -> void:
		AudioManager.master_volume = v
		AudioManager.apply_volumes()
		_master_val.text = "%d%%" % int(round(v * 100.0))
	)
	_master_val = _master_slider.get_meta("val_lbl") as Label

	_music_slider = _add_slider_row(sec1, "Громкость музыки", AudioManager.music_volume, func(v: float) -> void:
		AudioManager.music_volume = v
		AudioManager.apply_volumes()
		_music_val.text = "%d%%" % int(round(v * 100.0))
	)
	_music_val = _music_slider.get_meta("val_lbl") as Label

	_sfx_slider = _add_slider_row(sec1, "Эффекты и звук мотора", AudioManager.sfx_volume, func(v: float) -> void:
		AudioManager.sfx_volume = v
		AudioManager.apply_volumes()
		_sfx_val.text = "%d%%" % int(round(v * 100.0))
	)
	_sfx_val = _sfx_slider.get_meta("val_lbl") as Label

	var ts_row := HBoxContainer.new()
	ts_row.add_theme_constant_override("separation", 10)
	sec1.add_child(ts_row)
	var ts_lbl := Label.new()
	ts_lbl.text = "Скорость текста ВН"
	ts_lbl.custom_minimum_size = Vector2(220, 0)
	ts_lbl.add_theme_font_size_override("font_size", 16)
	ts_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	ts_row.add_child(ts_lbl)

	var speeds: Array[String] = ["Медленно", "Средне", "Быстро", "Сразу"]
	for i: int in range(speeds.size()):
		var b := Button.new()
		b.text = speeds[i]
		b.custom_minimum_size = Vector2(106, 36)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		b.pressed.connect(func() -> void: _set_text_speed(idx))
		ts_row.add_child(b)
		_text_speed_btns.append(b)
	_set_text_speed(GameState.text_speed)

	# Секция 2: Пилотирование и Казуал-режим
	var sec2 := _make_section_card(vbox, "sliders-horizontal", "Пилотирование, сложность и ассисты")

	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 10)
	sec2.add_child(diff_row)
	var diff_lbl := Label.new()
	diff_lbl.text = "Сложность ИИ"
	diff_lbl.custom_minimum_size = Vector2(220, 0)
	diff_lbl.add_theme_font_size_override("font_size", 16)
	diff_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	diff_row.add_child(diff_lbl)

	for pair: Array in [["rookie", "Новичок"], ["racer", "Гонщик"], ["tutututu", "ТУТУТУТУ"]]:
		var did: String = pair[0]
		var db := Button.new()
		db.text = pair[1]
		db.custom_minimum_size = Vector2(130, 38)
		db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		db.pressed.connect(func() -> void: _set_difficulty(did))
		diff_row.add_child(db)
		_diff_btns[did] = db
	_set_difficulty(GameState.difficulty)

	# Выделенная карточка Казуал-режима (Вариант A)
	var casual_card := PanelContainer.new()
	casual_card.add_theme_stylebox_override("panel", GenshinTheme.make_glass_card(12, true, Color(0.13, 0.78, 0.94, 0.36)))
	sec2.add_child(casual_card)

	var casual_box := VBoxContainer.new()
	casual_box.add_theme_constant_override("separation", 4)
	casual_card.add_child(casual_box)

	_casual_check = CheckButton.new()
	_casual_check.text = "Казуал-режим (Авто DRS + Авто ERS для всех заездов и онлайна)"
	GenshinTheme.style_check_button(_casual_check, 16)
	_casual_check.button_pressed = bool(GameState.assists.get("casual_mode", false))
	_casual_check.toggled.connect(func(on: bool) -> void: GameState.assists["casual_mode"] = on)
	casual_box.add_child(_casual_check)

	var casual_hint := Label.new()
	casual_hint.text = "Авто DRS открывается через 0.38с (+8.5% макс.) и Auto-ERS включается на прямых (+4% скор. / +18% разгон). В ручном режиме (Pro) выше прибавка (+11% DRS и +6%/+28% ERS) и мгновенный тайминг."
	casual_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	casual_hint.add_theme_font_size_override("font_size", 13)
	casual_hint.add_theme_color_override("font_color", Color("#BAE6FD"))
	casual_box.add_child(casual_hint)

	var checks_row := HBoxContainer.new()
	checks_row.add_theme_constant_override("separation", 18)
	sec2.add_child(checks_row)

	_tc_check = CheckButton.new()
	_tc_check.text = "Трекшн-контроль (TC)"
	GenshinTheme.style_check_button(_tc_check, 15)
	_tc_check.button_pressed = bool(GameState.assists.get("tc", true))
	_tc_check.toggled.connect(func(on: bool) -> void: GameState.assists["tc"] = on)
	checks_row.add_child(_tc_check)

	_abs_check = CheckButton.new()
	_abs_check.text = "ABS"
	GenshinTheme.style_check_button(_abs_check, 15)
	_abs_check.button_pressed = bool(GameState.assists.get("abs", true))
	_abs_check.toggled.connect(func(on: bool) -> void: GameState.assists["abs"] = on)
	checks_row.add_child(_abs_check)

	_full_check = CheckButton.new()
	_full_check.text = "Полный экран"
	GenshinTheme.style_check_button(_full_check, 15)
	_full_check.button_pressed = GameState.fullscreen
	_full_check.toggled.connect(func(on: bool) -> void:
		GameState.fullscreen = on
		GameState.apply_display_settings()
	)
	checks_row.add_child(_full_check)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	var save_btn := Button.new()
	save_btn.text = "Сохранить настройки и закрыть"
	save_btn.custom_minimum_size = Vector2(0, 50)
	GenshinTheme.style_button(save_btn, true, 18, "check", true)
	save_btn.pressed.connect(_on_close)
	vbox.add_child(save_btn)

	GenshinTheme.animate_panel_enter(panel)


func _make_section_card(parent: Control, icon_name: String, title_text: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", GenshinTheme.make_glass_card(14, false))
	parent.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 8)
	box.add_child(hrow)

	var ic := GenshinTheme.make_icon_rect(icon_name, 16, GenshinTheme.ACCENT_HYDRO)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(ic)

	var lbl := Label.new()
	lbl.text = title_text.to_upper()
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
	GenshinTheme.apply_font(lbl, GenshinTheme.font_ui_bold())
	hrow.add_child(lbl)
	return box


func _add_slider_row(parent: Control, label_text: String, initial: float, on_changed: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(220, 0)
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = initial
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(on_changed)
	row.add_child(slider)

	var val_lbl := Label.new()
	val_lbl.text = "%d%%" % int(round(initial * 100.0))
	val_lbl.custom_minimum_size = Vector2(56, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_size_override("font_size", 15)
	val_lbl.add_theme_color_override("font_color", GenshinTheme.ACCENT_HYDRO)
	GenshinTheme.apply_font(val_lbl, GenshinTheme.font_mono_bold())
	row.add_child(val_lbl)

	slider.set_meta("val_lbl", val_lbl)
	return slider


func _set_text_speed(idx: int) -> void:
	GameState.text_speed = clampi(idx, 0, 3)
	for i: int in range(_text_speed_btns.size()):
		GenshinTheme.style_button(_text_speed_btns[i], i == GameState.text_speed, 14)


func _set_difficulty(did: String) -> void:
	GameState.difficulty = did
	for k: String in _diff_btns.keys():
		GenshinTheme.style_button(_diff_btns[k] as Button, k == did, 15)


func _on_close() -> void:
	SaveManager.save_settings()
	closed.emit()
	queue_free()
