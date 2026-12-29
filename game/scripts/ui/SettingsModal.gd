class_name SettingsModal
extends Control
## Модальное окно настроек с 4 вкладками: Графика, Звук, Управление, Ассисты.

signal closed

var _active_tab: String = "graphics"
var _tab_buttons: Dictionary = {}
var _tab_pages: Dictionary = {}

# Графика
var _preset_btns: Dictionary = {}
var _preset_desc_lbl: Label
var _full_check: CheckButton
var _res_btns: Dictionary = {}
var _res_hint_lbl: Label
var _vsync_check: CheckButton
var _show_fps_check: CheckButton
var _fps_cap_btns: Dictionary = {}

# Звук
var _master_slider: HSlider
var _music_slider: HSlider
var _sfx_slider: HSlider
var _engine_slider: HSlider
var _ui_slider: HSlider
var _jingles_slider: HSlider
var _master_val: Label
var _music_val: Label
var _sfx_val: Label
var _engine_val: Label
var _ui_val: Label
var _jingles_val: Label

# Управление
var _text_speed_btns: Array[Button] = []

# Ассисты
var _diff_btns: Dictionary = {}
var _casual_check: CheckButton
var _tc_check: CheckButton
var _abs_check: CheckButton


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
	elif event.is_action_pressed("menu_tab_prev") or event.is_action_pressed("menu_tab_next"):
		var order: Array[String] = ["graphics", "audio", "controls", "assists"]
		var cur_idx := maxi(0, order.find(_active_tab))
		var step := -1 if event.is_action_pressed("menu_tab_prev") else 1
		var next_id: String = order[wrapi(cur_idx + step, 0, order.size())]
		_switch_tab(next_id)
		var next_btn := _tab_buttons.get(next_id, null) as Button
		if next_btn != null:
			next_btn.grab_focus()
		get_viewport().set_input_as_handled()


func _build_ui() -> void:
	TRCTheme.create_modal_backdrop(self, 0.62)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(840, 680)
	panel.add_theme_stylebox_override("panel", TRCTheme.make_paddock_panel(false, 6))
	TRCTheme.attach_paddock_ornament(panel)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	# Заголовок
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	vbox.add_child(hdr)

	var h_icon := TRCTheme.make_icon_rect("settings", 22, TRCTheme.GOLD)
	h_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(h_icon)

	var title := Label.new()
	title.text = "Настройки игры"
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(title, TRCTheme.font_paddock_display())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	var close_x := Button.new()
	close_x.custom_minimum_size = Vector2(44, 44)
	TRCTheme.style_button(close_x, "ghost", 16, "x")
	close_x.pressed.connect(_on_close)
	hdr.add_child(close_x)

	# Панель вкладок
	var tabs_row := HBoxContainer.new()
	tabs_row.name = "TabsBar"
	tabs_row.add_theme_constant_override("separation", 8)
	vbox.add_child(tabs_row)

	var tab_defs: Array[Array] = [
		["graphics", "Графика", "monitor"],
		["audio", "Звук", "volume-2"],
		["controls", "Управление", "gamepad-2"],
		["assists", "Ассисты", "sliders-horizontal"],
	]
	for td: Array in tab_defs:
		var tid: String = td[0]
		var t_label: String = td[1]
		var t_icon: String = td[2]
		var tb := Button.new()
		tb.text = t_label
		tb.custom_minimum_size = Vector2(0, 42)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.set_meta("icon_name", t_icon)
		tb.pressed.connect(func() -> void: _switch_tab(tid))
		tabs_row.add_child(tb)
		_tab_buttons[tid] = tb

	vbox.add_child(TRCTheme.make_divider())

	# Контейнер страниц вкладок
	var pages_holder := Control.new()
	pages_holder.name = "TabPages"
	pages_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(pages_holder)

	_tab_pages["graphics"] = _build_graphics_tab(pages_holder)
	_tab_pages["audio"] = _build_audio_tab(pages_holder)
	_tab_pages["controls"] = _build_controls_tab(pages_holder)
	_tab_pages["assists"] = _build_assists_tab(pages_holder)

	_switch_tab(_active_tab)

	var footer_row := HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 12)
	vbox.add_child(footer_row)

	var logs_btn := Button.new()
	logs_btn.text = "Открыть папку логов"
	logs_btn.custom_minimum_size = Vector2(220, 50)
	logs_btn.tooltip_text = LogManager.get_log_dir()
	TRCTheme.style_button(logs_btn, "secondary", 15, "folder-open")
	logs_btn.pressed.connect(func() -> void: LogManager.open_log_folder())
	footer_row.add_child(logs_btn)

	var tel_btn := Button.new()
	tel_btn.text = "Папка телеметрии"
	tel_btn.custom_minimum_size = Vector2(210, 50)
	tel_btn.tooltip_text = DrivatarSystem.get_telemetry_dir()
	TRCTheme.style_button(tel_btn, "secondary", 15, "folder-open")
	tel_btn.pressed.connect(func() -> void: DrivatarSystem.open_telemetry_folder())
	footer_row.add_child(tel_btn)

	var save_btn := Button.new()
	save_btn.text = "Сохранить настройки и закрыть"
	save_btn.custom_minimum_size = Vector2(0, 50)
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TRCTheme.style_button(save_btn, "primary", 18, "check")
	save_btn.pressed.connect(_on_close)
	footer_row.add_child(save_btn)

	TRCTheme.animate_panel_enter(panel)


func _create_tab_page(parent: Control, page_name: String) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = page_name
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("separation", 12)
	parent.add_child(page)
	return page


func _build_graphics_tab(parent: Control) -> VBoxContainer:
	var page := _create_tab_page(parent, "TabGraphics")

	# Пресет качества
	var sec_preset := _make_section_card(page, "sparkles", "Пресет качества графики")
	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 8)
	sec_preset.add_child(p_row)

	for pid: String in GraphicsSettings.PRESET_ORDER:
		var pcfg := GraphicsSettings.get_preset_config(pid)
		var pb := Button.new()
		pb.text = str(pcfg.get("label", pid))
		pb.custom_minimum_size = Vector2(0, 42)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var preset_id := pid
		pb.pressed.connect(func() -> void: _set_graphics_preset(preset_id))
		p_row.add_child(pb)
		_preset_btns[pid] = pb

	_preset_desc_lbl = Label.new()
	_preset_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preset_desc_lbl.add_theme_font_size_override("font_size", 14)
	_preset_desc_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	sec_preset.add_child(_preset_desc_lbl)
	_refresh_preset_ui()

	# Экран и разрешение
	var sec_disp := _make_section_card(page, "monitor", "Экран и разрешение")
	var fs_row := HBoxContainer.new()
	fs_row.add_theme_constant_override("separation", 20)
	sec_disp.add_child(fs_row)

	_full_check = CheckButton.new()
	_full_check.text = "Полный экран"
	_full_check.add_theme_font_size_override("font_size", 15)
	_full_check.button_pressed = GameState.fullscreen
	_full_check.toggled.connect(func(on: bool) -> void:
		GameState.fullscreen = on
		GameState.apply_display_settings()
		GraphicsSettings.apply_all()
		_refresh_resolution_ui()
	)
	fs_row.add_child(_full_check)

	_vsync_check = CheckButton.new()
	_vsync_check.text = "Вертикальная синхронизация (VSync)"
	_vsync_check.add_theme_font_size_override("font_size", 15)
	_vsync_check.button_pressed = GraphicsSettings.vsync_enabled
	_vsync_check.toggled.connect(func(on: bool) -> void:
		GraphicsSettings.vsync_enabled = on
		GraphicsSettings.apply_all()
	)
	fs_row.add_child(_vsync_check)

	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override("separation", 8)
	sec_disp.add_child(res_row)
	var res_lbl := Label.new()
	res_lbl.text = "Разрешение окна"
	res_lbl.custom_minimum_size = Vector2(180, 0)
	res_lbl.add_theme_font_size_override("font_size", 15)
	res_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
	res_row.add_child(res_lbl)

	for r_opt: String in GraphicsSettings.RESOLUTION_OPTIONS:
		var rb := Button.new()
		rb.text = r_opt.replace("x", "×")
		rb.custom_minimum_size = Vector2(0, 36)
		rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var r_val := r_opt
		rb.pressed.connect(func() -> void: _set_resolution(r_val))
		res_row.add_child(rb)
		_res_btns[r_opt] = rb

	_res_hint_lbl = Label.new()
	_res_hint_lbl.text = "Разрешение применяется в оконном режиме."
	_res_hint_lbl.add_theme_font_size_override("font_size", 12)
	_res_hint_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	sec_disp.add_child(_res_hint_lbl)
	_refresh_resolution_ui()

	# Производительность и FPS
	var sec_perf := _make_section_card(page, "gauge", "Производительность и FPS")
	var fps_row := HBoxContainer.new()
	fps_row.add_theme_constant_override("separation", 8)
	sec_perf.add_child(fps_row)

	var fps_lbl := Label.new()
	fps_lbl.text = "Лимит FPS"
	fps_lbl.custom_minimum_size = Vector2(180, 0)
	fps_lbl.add_theme_font_size_override("font_size", 15)
	fps_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
	fps_row.add_child(fps_lbl)

	for cap: int in GraphicsSettings.FPS_CAP_OPTIONS:
		var cb := Button.new()
		cb.text = "Без лимита" if cap == 0 else str(cap)
		cb.custom_minimum_size = Vector2(0, 36)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_val := cap
		cb.pressed.connect(func() -> void: _set_fps_cap(cap_val))
		fps_row.add_child(cb)
		_fps_cap_btns[cap] = cb
	_refresh_fps_cap_ui()

	_show_fps_check = CheckButton.new()
	_show_fps_check.text = "Показывать счётчик FPS в правом верхнем углу"
	_show_fps_check.add_theme_font_size_override("font_size", 15)
	_show_fps_check.button_pressed = GraphicsSettings.show_fps
	_show_fps_check.toggled.connect(func(on: bool) -> void:
		GraphicsSettings.show_fps = on
		GraphicsSettings.apply_all()
	)
	sec_perf.add_child(_show_fps_check)

	return page


func _build_audio_tab(parent: Control) -> VBoxContainer:
	var page := _create_tab_page(parent, "TabAudio")
	var sec1 := _make_section_card(page, "volume-2", "Громкость звуковых шин (перцептивная шкала)")

	_master_slider = _add_slider_row(sec1, "Общая громкость", AudioManager.master_volume, func(v: float) -> void:
		AudioManager.master_volume = v
		AudioManager.apply_volumes()
		_master_val.text = "%d%%" % int(round(v * 100.0))
	)
	_master_val = _master_slider.get_meta("val_lbl") as Label

	_music_slider = _add_slider_row(sec1, "Музыка", AudioManager.music_volume, func(v: float) -> void:
		AudioManager.music_volume = v
		AudioManager.apply_volumes()
		_music_val.text = "%d%%" % int(round(v * 100.0))
	)
	_music_val = _music_slider.get_meta("val_lbl") as Label

	_sfx_slider = _add_slider_row(sec1, "Эффекты (SFX)", AudioManager.sfx_volume, func(v: float) -> void:
		AudioManager.sfx_volume = v
		AudioManager.apply_volumes()
		_sfx_val.text = "%d%%" % int(round(v * 100.0))
	)
	_sfx_val = _sfx_slider.get_meta("val_lbl") as Label

	_engine_slider = _add_slider_row(sec1, "Звук мотора", AudioManager.engine_volume, func(v: float) -> void:
		AudioManager.engine_volume = v
		AudioManager.apply_volumes()
		_engine_val.text = "%d%%" % int(round(v * 100.0))
	)
	_engine_val = _engine_slider.get_meta("val_lbl") as Label

	_ui_slider = _add_slider_row(sec1, "Интерфейс (UI)", AudioManager.ui_volume, func(v: float) -> void:
		AudioManager.ui_volume = v
		AudioManager.apply_volumes()
		_ui_val.text = "%d%%" % int(round(v * 100.0))
	)
	_ui_val = _ui_slider.get_meta("val_lbl") as Label

	_jingles_slider = _add_slider_row(sec1, "Джинглы", AudioManager.jingles_volume, func(v: float) -> void:
		AudioManager.jingles_volume = v
		AudioManager.apply_volumes()
		_jingles_val.text = "%d%%" % int(round(v * 100.0))
	)
	_jingles_val = _jingles_slider.get_meta("val_lbl") as Label

	var note := Label.new()
	note.text = "На паузе звук мягко приглушается фильтром низких частот; при сворачивании окна звук отключается."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 13)
	note.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	sec1.add_child(note)

	return page


func _build_controls_tab(parent: Control) -> VBoxContainer:
	var page := _create_tab_page(parent, "TabControls")

	var sec_vn := _make_section_card(page, "book-open", "Визуальная новелла")
	var ts_row := HBoxContainer.new()
	ts_row.add_theme_constant_override("separation", 10)
	sec_vn.add_child(ts_row)

	var ts_lbl := Label.new()
	ts_lbl.text = "Скорость текста ВН"
	ts_lbl.custom_minimum_size = Vector2(200, 0)
	ts_lbl.add_theme_font_size_override("font_size", 16)
	ts_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
	ts_row.add_child(ts_lbl)

	var speeds: Array[String] = ["Медленно", "Средне", "Быстро", "Сразу"]
	for i: int in range(speeds.size()):
		var b := Button.new()
		b.text = speeds[i]
		b.custom_minimum_size = Vector2(106, 38)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		b.pressed.connect(func() -> void: _set_text_speed(idx))
		ts_row.add_child(b)
		_text_speed_btns.append(b)
	_set_text_speed(GameState.text_speed)

	var sec_keys := _make_section_card(page, "keyboard", "Раскладка клавиш в гонке")
	var key_pairs: Array[Array] = [
		["W / S  или  ↑ / ↓", "Газ и тормоз"],
		["A / D  или  ← / →", "Руль влево / вправо"],
		["Space", "ERS Boost (ускорение)"],
		["E", "Открыть / закрыть DRS"],
		["P", "Запрос пит-стопа"],
		["C", "Переключить камеру"],
		["Q / V", "Взгляд назад (удерживать)"],
		["R", "Вернуть болид на трассу"],
		["Esc", "Пауза заезда"],
	]
	for kp: Array in key_pairs:
		var kr := HBoxContainer.new()
		kr.add_theme_constant_override("separation", 12)
		sec_keys.add_child(kr)

		var k_lbl := Label.new()
		k_lbl.text = str(kp[0])
		k_lbl.custom_minimum_size = Vector2(210, 0)
		k_lbl.add_theme_font_size_override("font_size", 15)
		k_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
		TRCTheme.apply_font(k_lbl, TRCTheme.font_mono_bold())
		kr.add_child(k_lbl)

		var d_lbl := Label.new()
		d_lbl.text = str(kp[1])
		d_lbl.add_theme_font_size_override("font_size", 15)
		d_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
		kr.add_child(d_lbl)

	var pad_lbl := Label.new()
	pad_lbl.text = "Геймпад (гонка): RT/LT — газ и тормоз • Левый стик — руль • RB — ERS • Y — DRS • LB — пит-стоп • B — камера • R3 — взгляд назад • Start — пауза.\nГеймпад (меню): D-Pad / левый стик — выбор • A — подтвердить • B — назад • LB / RB — вкладки и команды • Правый стик — вращение в шоуруме."
	pad_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pad_lbl.add_theme_font_size_override("font_size", 13)
	pad_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	sec_keys.add_child(pad_lbl)

	return page


func _build_assists_tab(parent: Control) -> VBoxContainer:
	var page := _create_tab_page(parent, "TabAssists")
	var sec := _make_section_card(page, "sliders-horizontal", "Сложность ИИ и помощники пилотирования")

	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 10)
	sec.add_child(diff_row)

	var diff_lbl := Label.new()
	diff_lbl.text = "Сложность ИИ"
	diff_lbl.custom_minimum_size = Vector2(180, 0)
	diff_lbl.add_theme_font_size_override("font_size", 16)
	diff_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
	diff_row.add_child(diff_lbl)

	for pair: Array in [["rookie", "Новичок"], ["racer", "Гонщик"], ["tutututu", "ТУТУТУТУ"]]:
		var did: String = pair[0]
		var db := Button.new()
		db.text = pair[1]
		db.custom_minimum_size = Vector2(130, 40)
		db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		db.pressed.connect(func() -> void: _set_difficulty(did))
		diff_row.add_child(db)
		_diff_btns[did] = db
	_set_difficulty(GameState.difficulty)

	# Карточка Казуал-режима (Вариант A)
	var casual_card := PanelContainer.new()
	var cc_sb := StyleBoxFlat.new()
	cc_sb.bg_color = Color(TRCTheme.INK_700.r, TRCTheme.INK_700.g, TRCTheme.INK_700.b, 0.72)
	cc_sb.border_color = TRCTheme.GOLD
	cc_sb.set_border_width_all(1)
	cc_sb.set_corner_radius_all(6)
	cc_sb.content_margin_left = 14
	cc_sb.content_margin_right = 14
	cc_sb.content_margin_top = 10
	cc_sb.content_margin_bottom = 10
	casual_card.add_theme_stylebox_override("panel", cc_sb)
	sec.add_child(casual_card)

	var casual_box := VBoxContainer.new()
	casual_box.add_theme_constant_override("separation", 6)
	casual_card.add_child(casual_box)

	_casual_check = CheckButton.new()
	_casual_check.text = "Казуал-режим (Авто DRS + Авто ERS для всех заездов и онлайна)"
	_casual_check.add_theme_font_size_override("font_size", 16)
	_casual_check.button_pressed = bool(GameState.assists.get("casual_mode", false))
	_casual_check.toggled.connect(func(on: bool) -> void: GameState.assists["casual_mode"] = on)
	casual_box.add_child(_casual_check)

	var casual_hint := Label.new()
	casual_hint.text = "Авто DRS открывается через 0.38с (+8.5% макс.) и Auto-ERS включается на прямых (+4% скор. / +18% разгон). В ручном режиме (Pro) выше прибавка (+11% DRS и +6%/+28% ERS) и мгновенный тайминг."
	casual_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	casual_hint.add_theme_font_size_override("font_size", 13)
	casual_hint.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	casual_box.add_child(casual_hint)

	var checks_row := HBoxContainer.new()
	checks_row.add_theme_constant_override("separation", 24)
	sec.add_child(checks_row)

	_tc_check = CheckButton.new()
	_tc_check.text = "Трекшн-контроль (TC)"
	_tc_check.add_theme_font_size_override("font_size", 15)
	_tc_check.button_pressed = bool(GameState.assists.get("tc", true))
	_tc_check.toggled.connect(func(on: bool) -> void: GameState.assists["tc"] = on)
	checks_row.add_child(_tc_check)

	_abs_check = CheckButton.new()
	_abs_check.text = "ABS"
	_abs_check.add_theme_font_size_override("font_size", 15)
	_abs_check.button_pressed = bool(GameState.assists.get("abs", true))
	_abs_check.toggled.connect(func(on: bool) -> void: GameState.assists["abs"] = on)
	checks_row.add_child(_abs_check)

	var dyn_cam_check := CheckButton.new()
	dyn_cam_check.text = "Динамическая камера в поворотах"
	dyn_cam_check.add_theme_font_size_override("font_size", 15)
	dyn_cam_check.button_pressed = bool(GameState.assists.get("dynamic_camera", true))
	dyn_cam_check.toggled.connect(func(on: bool) -> void: GameState.assists["dynamic_camera"] = on)
	sec.add_child(dyn_cam_check)

	return page


func _style_toggle_btn(btn: Button, selected: bool, font_size: int = 15, icon_name: String = "") -> void:
	TRCTheme.style_button(btn, "secondary", font_size, icon_name)
	if selected:
		var sb := TRCTheme.make_button_style("secondary", "hover", 6)
		sb.border_color = TRCTheme.GOLD_BRIGHT
		sb.set_border_width_all(2)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)


func _switch_tab(tab_id: String) -> void:
	if not _tab_pages.has(tab_id):
		return
	_active_tab = tab_id
	for k: String in _tab_pages.keys():
		(_tab_pages[k] as Control).visible = (k == tab_id)
	for k: String in _tab_buttons.keys():
		var b := _tab_buttons[k] as Button
		var ic := str(b.get_meta("icon_name", ""))
		_style_toggle_btn(b, k == tab_id, 15, ic)


func _make_section_card(parent: Control, icon_name: String, title_text: String) -> VBoxContainer:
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

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 8)
	box.add_child(hrow)

	var ic := TRCTheme.make_icon_rect(icon_name, 16, TRCTheme.GOLD)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(ic)

	var lbl := Label.new()
	lbl.text = title_text.to_upper()
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	TRCTheme.apply_font(lbl, TRCTheme.font_ui_bold())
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
	lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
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
	val_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(val_lbl, TRCTheme.font_mono_bold())
	row.add_child(val_lbl)

	slider.set_meta("val_lbl", val_lbl)
	return slider


func _set_graphics_preset(pid: String) -> void:
	GraphicsSettings.set_preset(pid)
	_refresh_preset_ui()


func _refresh_preset_ui() -> void:
	for pid: String in _preset_btns.keys():
		_style_toggle_btn(_preset_btns[pid] as Button, pid == GraphicsSettings.preset, 15)
	if _preset_desc_lbl != null:
		var cfg := GraphicsSettings.get_preset_config(GraphicsSettings.preset)
		var rs_pct := int(round(float(cfg.get("render_scale", 1.0)) * 100.0))
		var aa := "выкл"
		if bool(cfg.get("use_taa", false)):
			aa = "MSAA 4x + TAA"
		elif int(cfg.get("msaa_3d", 0)) == Viewport.MSAA_2X:
			aa = "MSAA 2x"
		elif int(cfg.get("msaa_3d", 0)) == Viewport.MSAA_4X:
			aa = "MSAA 4x"
		elif int(cfg.get("screen_space_aa", 0)) == Viewport.SCREEN_SPACE_AA_FXAA:
			aa = "FXAA"
		var sh_txt := "выкл"
		if bool(cfg.get("shadows_enabled", true)):
			sh_txt = "%d / %dм" % [int(cfg.get("shadow_size", 2048)), int(cfg.get("shadow_distance", 300.0))]
		var dens := int(round(float(cfg.get("foliage_density", 1.0)) * 100.0))
		var far_m := int(cfg.get("camera_far", 1400.0))
		_preset_desc_lbl.text = "Масштаб рендера: %d%% • Сглаживание: %s • Тени: %s • Лес/толпа: %d%% • Дальность: %dм" % [rs_pct, aa, sh_txt, dens, far_m]


func _set_resolution(res: String) -> void:
	GraphicsSettings.resolution = res
	GraphicsSettings.apply_all()
	_refresh_resolution_ui()


func _refresh_resolution_ui() -> void:
	for r_opt: String in _res_btns.keys():
		var rb := _res_btns[r_opt] as Button
		rb.disabled = GameState.fullscreen
		_style_toggle_btn(rb, r_opt == GraphicsSettings.resolution, 14)
	if _res_hint_lbl != null:
		_res_hint_lbl.text = "В полноэкранном режиме используется разрешение монитора." if GameState.fullscreen else "Разрешение применяется в оконном режиме."


func _set_fps_cap(cap: int) -> void:
	GraphicsSettings.fps_cap = cap
	GraphicsSettings.apply_all()
	_refresh_fps_cap_ui()


func _refresh_fps_cap_ui() -> void:
	for cap: int in _fps_cap_btns.keys():
		_style_toggle_btn(_fps_cap_btns[cap] as Button, cap == GraphicsSettings.fps_cap, 14)


func _set_text_speed(idx: int) -> void:
	GameState.text_speed = clampi(idx, 0, 3)
	for i: int in range(_text_speed_btns.size()):
		_style_toggle_btn(_text_speed_btns[i], i == GameState.text_speed, 14)


func _set_difficulty(did: String) -> void:
	GameState.difficulty = did
	for k: String in _diff_btns.keys():
		_style_toggle_btn(_diff_btns[k] as Button, k == did, 15)


func _on_close() -> void:
	SaveManager.save_settings()
	closed.emit()
	queue_free()
