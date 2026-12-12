class_name SettingsModal
extends Control
## Модальное окно настроек звука, скорости текста ВН, сложности и помощников.

signal closed

var _master_slider: HSlider
var _music_slider: HSlider
var _sfx_slider: HSlider
var _master_val: Label
var _music_val: Label
var _sfx_val: Label
var _text_speed_btns: Array[Button] = []
var _diff_btns: Dictionary = {}
var _tc_check: CheckButton
var _abs_check: CheckButton
var _full_check: CheckButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.08, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760, 620)
	panel.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 16))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "✦  НАСТРОЙКИ ИГРЫ И ЗВУКА  ✦"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	vbox.add_child(title)
	vbox.add_child(GenshinTheme.make_divider())

	# Громкость
	_master_slider = _add_slider_row(vbox, "Общая громкость", AudioManager.master_volume, func(v: float) -> void:
		AudioManager.master_volume = v
		AudioManager.apply_volumes()
		_master_val.text = "%d%%" % int(round(v * 100.0))
	)
	_master_val = _master_slider.get_meta("val_lbl") as Label

	_music_slider = _add_slider_row(vbox, "Громкость музыки", AudioManager.music_volume, func(v: float) -> void:
		AudioManager.music_volume = v
		AudioManager.apply_volumes()
		_music_val.text = "%d%%" % int(round(v * 100.0))
	)
	_music_val = _music_slider.get_meta("val_lbl") as Label

	_sfx_slider = _add_slider_row(vbox, "Громкость эффектов и мотора", AudioManager.sfx_volume, func(v: float) -> void:
		AudioManager.sfx_volume = v
		AudioManager.apply_volumes()
		_sfx_val.text = "%d%%" % int(round(v * 100.0))
	)
	_sfx_val = _sfx_slider.get_meta("val_lbl") as Label

	vbox.add_child(GenshinTheme.make_divider())

	# Скорость текста ВН
	var ts_row := HBoxContainer.new()
	ts_row.add_theme_constant_override("separation", 10)
	vbox.add_child(ts_row)
	var ts_lbl := Label.new()
	ts_lbl.text = "Скорость текста ВН:"
	ts_lbl.custom_minimum_size = Vector2(230, 0)
	ts_lbl.add_theme_font_size_override("font_size", 17)
	ts_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	ts_row.add_child(ts_lbl)

	var speeds: Array[String] = ["Медленно", "Средне", "Быстро", "Сразу"]
	for i: int in range(speeds.size()):
		var b := Button.new()
		b.text = speeds[i]
		b.custom_minimum_size = Vector2(110, 38)
		var idx := i
		b.pressed.connect(func() -> void: _set_text_speed(idx))
		ts_row.add_child(b)
		_text_speed_btns.append(b)
	_set_text_speed(GameState.text_speed)

	# Сложность ИИ
	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 10)
	vbox.add_child(diff_row)
	var diff_lbl := Label.new()
	diff_lbl.text = "Сложность соперников:"
	diff_lbl.custom_minimum_size = Vector2(230, 0)
	diff_lbl.add_theme_font_size_override("font_size", 17)
	diff_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	diff_row.add_child(diff_lbl)

	for pair: Array in [["rookie", "Новичок"], ["racer", "Гонщик"], ["tutututu", "ТУТУТУТУ"]]:
		var did: String = pair[0]
		var db := Button.new()
		db.text = pair[1]
		db.custom_minimum_size = Vector2(140, 38)
		db.pressed.connect(func() -> void: _set_difficulty(did))
		diff_row.add_child(db)
		_diff_btns[did] = db
	_set_difficulty(GameState.difficulty)

	# Чекбоксы помощников и экрана
	_tc_check = CheckButton.new()
	_tc_check.text = "Трекшн-контроль (TC) — помощь при разгоне"
	_tc_check.button_pressed = bool(GameState.assists.get("tc", true))
	_tc_check.toggled.connect(func(on: bool) -> void: GameState.assists["tc"] = on)
	vbox.add_child(_tc_check)

	_abs_check = CheckButton.new()
	_abs_check.text = "Антиблокировка тормозов (ABS)"
	_abs_check.button_pressed = bool(GameState.assists.get("abs", true))
	_abs_check.toggled.connect(func(on: bool) -> void: GameState.assists["abs"] = on)
	vbox.add_child(_abs_check)

	_full_check = CheckButton.new()
	_full_check.text = "Полноэкранный режим"
	_full_check.button_pressed = GameState.fullscreen
	_full_check.toggled.connect(func(on: bool) -> void:
		GameState.fullscreen = on
		GameState.apply_display_settings()
	)
	vbox.add_child(_full_check)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	var save_btn := Button.new()
	save_btn.text = "Сохранить настройки и закрыть"
	save_btn.custom_minimum_size = Vector2(0, 52)
	GenshinTheme.style_button(save_btn, true, 20)
	save_btn.pressed.connect(_on_close)
	vbox.add_child(save_btn)


func _add_slider_row(parent: Control, label_text: String, initial: float, on_changed: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(250, 0)
	lbl.add_theme_font_size_override("font_size", 17)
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
	val_lbl.custom_minimum_size = Vector2(54, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_size_override("font_size", 16)
	val_lbl.add_theme_color_override("font_color", GenshinTheme.GOLD)
	row.add_child(val_lbl)

	slider.set_meta("val_lbl", val_lbl)
	return slider


func _set_text_speed(idx: int) -> void:
	GameState.text_speed = clampi(idx, 0, 3)
	for i: int in range(_text_speed_btns.size()):
		GenshinTheme.style_button(_text_speed_btns[i], i == GameState.text_speed, 15)


func _set_difficulty(did: String) -> void:
	GameState.difficulty = did
	for k: String in _diff_btns.keys():
		GenshinTheme.style_button(_diff_btns[k] as Button, k == did, 16)


func _on_close() -> void:
	SaveManager.save_settings()
	closed.emit()
	queue_free()
