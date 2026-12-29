extends Control
## Лобби онлайн-мультиплеера (до 6 игроков + ИИ-боты до 10 машин) в стиле Modern Anime Glass-Tech.

var _selected_team_id: String = "barbatos_williams"
var _selected_compound: String = "medium"

var _status_label: Label
var _error_label: Label
var _nick_edit: LineEdit
var _team_buttons: Dictionary = {}
var _compound_buttons: Dictionary = {}
var _casual_check: CheckButton

var _server_box: VBoxContainer
var _server_toggle_btn: Button
var _server_edit: LineEdit

var _pre_room_panel: PanelContainer
var _code_edit: LineEdit

var _in_room_panel: PanelContainer
var _room_code_lbl: Label
var _copy_code_btn: Button
var _slot_rows: Array[Dictionary] = []

var _track_opt: OptionButton
var _lap_buttons: Dictionary = {}
var _weather_buttons: Dictionary = {}
var _diff_buttons: Dictionary = {}
var _collisions_check: CheckButton
var _invincible_check: CheckButton
var _laps_spin: SpinBox
var _bot_count_spin: SpinBox
var _bot_auto_btn: Button
var _grid_total_lbl: Label
var _drs_rule_check: CheckButton
var _two_compounds_check: CheckButton
var _wear_buttons: Dictionary = {}
var _ers_buttons: Dictionary = {}
var _player_count_badge: Label

var _ready_btn: Button
var _start_btn: Button
var _chat_widget: Control = null
var _syncing_ui: bool = false
var _known_player_count: int = 0


func _ready() -> void:
	AudioManager.play_music("res://assets/audio/music/menu_theme.ogg")
	_selected_team_id = GameState.selected_team_id
	if NetworkManager.my_team_id != "":
		_selected_team_id = NetworkManager.my_team_id
	if NetworkManager.my_compound != "":
		_selected_compound = NetworkManager.my_compound

	_build_ui()
	_connect_network_signals()

	if NetworkManager.room_code != "":
		if NetworkManager.in_race and NetworkManager.is_host:
			NetworkManager.send_return_to_lobby()
		_refresh_lobby_view()
	else:
		_refresh_lobby_view()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	var owner := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if owner is LineEdit:
		owner.release_focus()
		if SceneRouter.menu_nav != null:
			SceneRouter.menu_nav.focus_default_deferred(self)
		get_viewport().set_input_as_handled()
		return
	if NetworkManager.room_code == "" and (SceneRouter.menu_nav == null or SceneRouter.menu_nav.get_active_scope_count() == 0):
		SceneRouter.go_to_main_menu()
		get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	_disconnect_network_signals()


func _connect_network_signals() -> void:
	if not NetworkManager.server_status_changed.is_connected(_on_server_status_changed):
		NetworkManager.server_status_changed.connect(_on_server_status_changed)
	if not NetworkManager.lobby_updated.is_connected(_on_lobby_updated):
		NetworkManager.lobby_updated.connect(_on_lobby_updated)
	if not NetworkManager.race_started.is_connected(_on_race_started):
		NetworkManager.race_started.connect(_on_race_started)
	if not NetworkManager.connection_error.is_connected(_on_connection_error):
		NetworkManager.connection_error.connect(_on_connection_error)
	if not NetworkManager.disconnected_from_server.is_connected(_on_disconnected_from_server):
		NetworkManager.disconnected_from_server.connect(_on_disconnected_from_server)


func _disconnect_network_signals() -> void:
	if NetworkManager.server_status_changed.is_connected(_on_server_status_changed):
		NetworkManager.server_status_changed.disconnect(_on_server_status_changed)
	if NetworkManager.lobby_updated.is_connected(_on_lobby_updated):
		NetworkManager.lobby_updated.disconnect(_on_lobby_updated)
	if NetworkManager.race_started.is_connected(_on_race_started):
		NetworkManager.race_started.disconnect(_on_race_started)
	if NetworkManager.connection_error.is_connected(_on_connection_error):
		NetworkManager.connection_error.disconnect(_on_connection_error)
	if NetworkManager.disconnected_from_server.is_connected(_on_disconnected_from_server):
		NetworkManager.disconnected_from_server.disconnect(_on_disconnected_from_server)


func _build_ui() -> void:
	TRCTheme.create_backdrop(self, "res://assets/2d/backgrounds/paddock_day.png", "Онлайн Гран-при • До 6 игроков")

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 52)
	margin.add_theme_constant_override("margin_top", 40)
	margin.add_theme_constant_override("margin_right", 52)
	margin.add_theme_constant_override("margin_bottom", 36)
	add_child(margin)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 16)
	margin.add_child(outer)

	# Верхняя панель
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 14)
	outer.add_child(top_bar)

	var back_btn := Button.new()
	back_btn.text = "В меню"
	back_btn.custom_minimum_size = Vector2(132, 42)
	TRCTheme.style_button(back_btn, "secondary", 15, "arrow-left")
	back_btn.pressed.connect(_on_back_to_menu)
	top_bar.add_child(back_btn)

	var heading := Label.new()
	heading.text = "МУЛЬТИПЛЕЕР • БЫСТРЫЙ ГРАН-ПРИ (ДО 6 ИГРОКОВ)"
	heading.add_theme_font_size_override("font_size", 24)
	heading.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(heading, TRCTheme.font_paddock_display())
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(heading)

	var settings_btn := Button.new()
	settings_btn.text = "Настройки"
	settings_btn.custom_minimum_size = Vector2(142, 42)
	TRCTheme.style_button(settings_btn, "secondary", 15, "settings")
	settings_btn.pressed.connect(_on_open_settings)
	top_bar.add_child(settings_btn)

	var status_pill := PanelContainer.new()
	var sp_sb := StyleBoxFlat.new()
	sp_sb.bg_color = Color(0.06, 0.10, 0.19, 0.80)
	sp_sb.border_color = TRCTheme.GOLD_HAIRLINE
	sp_sb.set_border_width_all(1)
	sp_sb.set_corner_radius_all(999)
	sp_sb.content_margin_left = 14
	sp_sb.content_margin_right = 14
	sp_sb.content_margin_top = 6
	sp_sb.content_margin_bottom = 6
	status_pill.add_theme_stylebox_override("panel", sp_sb)
	top_bar.add_child(status_pill)

	var sp_row := HBoxContainer.new()
	sp_row.add_theme_constant_override("separation", 8)
	status_pill.add_child(sp_row)

	var wifi_ic := TRCTheme.make_icon_rect("wifi", 16, TRCTheme.GOLD_BRIGHT)
	wifi_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sp_row.add_child(wifi_ic)

	_status_label = Label.new()
	_status_label.text = "Готов к подключению"
	_status_label.add_theme_font_size_override("font_size", 14)
	_status_label.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(_status_label, TRCTheme.font_ui_semibold())
	sp_row.add_child(_status_label)

	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 24)
	outer.add_child(split)

	# Левая колонка: Профиль, болид, шины, Казуал-режим, релей
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(430, 0)
	left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_panel.add_theme_stylebox_override("panel", TRCTheme.make_paddock_panel(false, 6))
	split.add_child(left_panel)

	var l_vbox := VBoxContainer.new()
	l_vbox.add_theme_constant_override("separation", 11)
	left_panel.add_child(l_vbox)

	var nick_row := HBoxContainer.new()
	nick_row.add_theme_constant_override("separation", 10)
	l_vbox.add_child(nick_row)

	var nick_lbl := Label.new()
	nick_lbl.text = "Пилот"
	nick_lbl.custom_minimum_size = Vector2(68, 0)
	nick_lbl.add_theme_font_size_override("font_size", 16)
	nick_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
	nick_row.add_child(nick_lbl)

	_nick_edit = LineEdit.new()
	var init_nick := GameState.multiplayer_nickname.strip_edges()
	if init_nick == "":
		init_nick = GameState.player_name
	_nick_edit.text = init_nick
	_nick_edit.max_length = 16
	_nick_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nick_edit.add_theme_font_size_override("font_size", 16)
	_nick_edit.text_changed.connect(_on_nick_changed)
	nick_row.add_child(_nick_edit)

	var team_hdr := Label.new()
	team_hdr.text = "КОНЮШНЯ И ХАРАКТЕРИСТИКИ БОЛИДА"
	team_hdr.add_theme_font_size_override("font_size", 12)
	team_hdr.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	TRCTheme.apply_font(team_hdr, TRCTheme.font_ui_bold())
	l_vbox.add_child(team_hdr)

	var team_scroll := ScrollContainer.new()
	team_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	l_vbox.add_child(team_scroll)

	var team_list := VBoxContainer.new()
	team_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	team_list.add_theme_constant_override("separation", 6)
	team_scroll.add_child(team_list)

	for item: Variant in GameState.get_all_teams():
		if not (item is Dictionary):
			continue
		var td := item as Dictionary
		var tid := str(td.get("id", ""))
		var colors: Dictionary = td.get("colors", {})
		var primary := Color.from_string(str(colors.get("primary", "#38BDF8")), Color.CYAN)
		var stats: Dictionary = td.get("stats", {})

		var tbtn := Button.new()
		tbtn.custom_minimum_size = Vector2(0, 42)
		tbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tbtn.text = "%s  •  SPD %d  |  DF %d" % [str(td.get("name", tid)), int(stats.get("speed", 7)), int(stats.get("downforce", 7))]
		tbtn.set_meta("team_primary", primary)
		TRCTheme.style_button(tbtn, "secondary", 14)
		var t_logo := TRCTheme.get_team_logo(tid)
		if t_logo != null:
			tbtn.icon = t_logo
			tbtn.add_theme_constant_override("icon_max_width", 26)
			tbtn.add_theme_constant_override("h_separation", 10)
		tbtn.pressed.connect(func() -> void: _on_select_team(tid))
		team_list.add_child(tbtn)
		_team_buttons[tid] = tbtn

	var tire_row := HBoxContainer.new()
	tire_row.add_theme_constant_override("separation", 8)
	l_vbox.add_child(tire_row)

	var tire_lbl := Label.new()
	tire_lbl.text = "Шины:"
	tire_lbl.custom_minimum_size = Vector2(68, 0)
	tire_lbl.add_theme_font_size_override("font_size", 15)
	tire_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
	tire_row.add_child(tire_lbl)

	for comp_entry: Array in [["soft", "SOFT"], ["medium", "MEDIUM"], ["hard", "HARD"]]:
		var cid: String = comp_entry[0]
		var cbtn := Button.new()
		cbtn.text = comp_entry[1]
		cbtn.custom_minimum_size = Vector2(90, 36)
		cbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cbtn.pressed.connect(func() -> void: _on_select_compound(cid))
		tire_row.add_child(cbtn)
		_compound_buttons[cid] = cbtn

	# Личный переключатель Казуал-режима (Вариант A) прямо в лобби
	var casual_card := PanelContainer.new()
	var csb := TRCTheme.make_paddock_panel(false, 6)
	csb.border_color = TRCTheme.GOLD
	casual_card.add_theme_stylebox_override("panel", csb)
	l_vbox.add_child(casual_card)

	var c_vbox := VBoxContainer.new()
	c_vbox.add_theme_constant_override("separation", 2)
	casual_card.add_child(c_vbox)

	_casual_check = CheckButton.new()
	_casual_check.text = "Казуал-режим (Авто DRS + Авто ERS)"
	_casual_check.add_theme_font_size_override("font_size", 15)
	_casual_check.button_pressed = bool(GameState.assists.get("casual_mode", false))
	_casual_check.toggled.connect(func(on: bool) -> void:
		GameState.assists["casual_mode"] = on
		SaveManager.save_settings()
	)
	c_vbox.add_child(_casual_check)

	var c_hint := Label.new()
	c_hint.text = "Автоматика слабее ручного Pro (+8.5% DRS и +4%/+18% ERS против +11% и +6%/+28%)."
	c_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c_hint.add_theme_font_size_override("font_size", 12)
	c_hint.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	c_vbox.add_child(c_hint)

	# Сворачиваемое поле сервера (только в debug-сборке)
	if OS.is_debug_build():
		_server_toggle_btn = Button.new()
		_server_toggle_btn.text = "Сервер релея (Render / локальный тест)"
		_server_toggle_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		TRCTheme.style_button(_server_toggle_btn, "secondary", 13, "chevron-right")
		_server_toggle_btn.pressed.connect(_on_toggle_server_box)
		l_vbox.add_child(_server_toggle_btn)

		_server_box = VBoxContainer.new()
		_server_box.visible = false
		_server_box.add_theme_constant_override("separation", 6)
		l_vbox.add_child(_server_box)

		_server_edit = LineEdit.new()
		_server_edit.text = NetworkManager.server_url
		_server_edit.placeholder_text = NetworkManager.DEFAULT_SERVER_URL
		_server_edit.add_theme_font_size_override("font_size", 13)
		_server_edit.text_changed.connect(_on_server_url_changed)
		_server_box.add_child(_server_edit)

		var srv_presets := HBoxContainer.new()
		srv_presets.add_theme_constant_override("separation", 8)
		_server_box.add_child(srv_presets)

		var cloud_btn := Button.new()
		cloud_btn.text = "Облако Render"
		cloud_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		TRCTheme.style_button(cloud_btn, "secondary", 13)
		cloud_btn.pressed.connect(func() -> void: _set_server_preset(NetworkManager.DEFAULT_SERVER_URL))
		srv_presets.add_child(cloud_btn)

		var local_btn := Button.new()
		local_btn.text = "Локально (127.0.0.1:8765)"
		local_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		TRCTheme.style_button(local_btn, "secondary", 13)
		local_btn.pressed.connect(func() -> void: _set_server_preset(NetworkManager.LOCAL_SERVER_URL))
		srv_presets.add_child(local_btn)

	# Правая колонка: вход/создание или открытая комната
	var right_col := Control.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(right_col)

	_build_pre_room_panel(right_col)
	_build_in_room_panel(right_col)

	_update_team_and_compound_styles()
	TRCTheme.animate_panel_enter(left_panel)


func _build_pre_room_panel(parent: Control) -> void:
	_pre_room_panel = PanelContainer.new()
	_pre_room_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pre_room_panel.add_theme_stylebox_override("panel", TRCTheme.make_paddock_panel(false, 6))
	parent.add_child(_pre_room_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	_pre_room_panel.add_child(box)

	var intro_title := Label.new()
	intro_title.text = "ГОНКА С ДРУЗЬЯМИ ПО КОДУ КОМНАТЫ"
	intro_title.add_theme_font_size_override("font_size", 26)
	intro_title.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(intro_title, TRCTheme.font_paddock_display())
	box.add_child(intro_title)

	var intro_desc := Label.new()
	intro_desc.text = "Создай комнату или введи 4-значный код друга. На стартовой решётке всегда 10 болидов: свободные места займут ИИ-пилоты Тейвата. Одиночная карьера и долг шоколадок не затрагиваются."
	intro_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro_desc.add_theme_font_size_override("font_size", 16)
	intro_desc.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	box.add_child(intro_desc)

	box.add_child(TRCTheme.make_divider())

	var create_btn := Button.new()
	create_btn.text = "Создать комнату (Ты хост)"
	create_btn.custom_minimum_size = Vector2(0, 60)
	TRCTheme.style_button(create_btn, "primary", 20, "users")
	create_btn.pressed.connect(_on_create_room_pressed)
	box.add_child(create_btn)

	var join_card := PanelContainer.new()
	join_card.add_theme_stylebox_override("panel", TRCTheme.make_paddock_panel(false, 6))
	box.add_child(join_card)

	var jv := VBoxContainer.new()
	jv.add_theme_constant_override("separation", 12)
	join_card.add_child(jv)

	var join_hdr := Label.new()
	join_hdr.text = "Присоединиться по коду комнаты"
	join_hdr.add_theme_font_size_override("font_size", 16)
	join_hdr.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(join_hdr, TRCTheme.font_ui_semibold())
	jv.add_child(join_hdr)

	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 12)
	jv.add_child(join_row)

	_code_edit = LineEdit.new()
	_code_edit.placeholder_text = "TR4K"
	_code_edit.max_length = 6
	_code_edit.custom_minimum_size = Vector2(240, 54)
	_code_edit.add_theme_font_size_override("font_size", 24)
	_code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_edit.text_submitted.connect(func(_t: String) -> void: _on_join_room_pressed())
	join_row.add_child(_code_edit)

	var join_btn := Button.new()
	join_btn.text = "Войти по коду"
	join_btn.custom_minimum_size = Vector2(220, 54)
	join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TRCTheme.style_button(join_btn, "secondary", 18, "play")
	join_btn.pressed.connect(_on_join_room_pressed)
	join_row.add_child(join_btn)

	_error_label = Label.new()
	_error_label.text = ""
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.add_theme_font_size_override("font_size", 15)
	_error_label.add_theme_color_override("font_color", TRCTheme.F1_RED)
	box.add_child(_error_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)

	var note_row := HBoxContainer.new()
	note_row.add_theme_constant_override("separation", 8)
	box.add_child(note_row)
	var n_ic := TRCTheme.make_icon_rect("zap", 15, TRCTheme.TEXT_MUTED)
	n_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	note_row.add_child(n_ic)
	var note := Label.new()
	note.text = "При первом подключении бесплатный сервер Render просыпается около 30–50 секунд."
	note.add_theme_font_size_override("font_size", 13)
	note.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	note_row.add_child(note)


func _build_in_room_panel(parent: Control) -> void:
	_in_room_panel = PanelContainer.new()
	_in_room_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_in_room_panel.add_theme_stylebox_override("panel", TRCTheme.make_paddock_panel(false, 6))
	_in_room_panel.visible = false
	parent.add_child(_in_room_panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	_in_room_panel.add_child(outer)

	# Шапка комнаты
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	outer.add_child(hdr)

	_room_code_lbl = Label.new()
	_room_code_lbl.text = "КОД: ----"
	_room_code_lbl.add_theme_font_size_override("font_size", 26)
	_room_code_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(_room_code_lbl, TRCTheme.font_mono_bold())
	hdr.add_child(_room_code_lbl)

	_copy_code_btn = Button.new()
	_copy_code_btn.text = "Копировать код"
	_copy_code_btn.custom_minimum_size = Vector2(162, 38)
	TRCTheme.style_button(_copy_code_btn, "secondary", 13, "copy")
	_copy_code_btn.pressed.connect(_on_copy_code)
	hdr.add_child(_copy_code_btn)

	_player_count_badge = Label.new()
	_player_count_badge.text = "1 / 6 игроков"
	_player_count_badge.add_theme_font_size_override("font_size", 14)
	_player_count_badge.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	TRCTheme.apply_font(_player_count_badge, TRCTheme.font_ui_semibold())
	_player_count_badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_player_count_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hdr.add_child(_player_count_badge)

	var leave_btn := Button.new()
	leave_btn.text = "Покинуть"
	leave_btn.custom_minimum_size = Vector2(122, 38)
	TRCTheme.style_button(leave_btn, "danger", 13, "log-out")
	leave_btn.pressed.connect(func() -> void: NetworkManager.leave_room())
	hdr.add_child(leave_btn)

	outer.add_child(TRCTheme.make_divider())

	# Основная 2-колоночная раскладка внутри комнаты
	var room_split := HBoxContainer.new()
	room_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	room_split.add_theme_constant_override("separation", 14)
	outer.add_child(room_split)

	# Левая подколонка: 6 слотов + чат
	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_stretch_ratio = 1.15
	left_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.add_theme_constant_override("separation", 8)
	room_split.add_child(left_col)

	var slots_hdr := Label.new()
	slots_hdr.text = "ПИЛОТЫ В КОМНАТЕ"
	slots_hdr.add_theme_font_size_override("font_size", 12)
	slots_hdr.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	TRCTheme.apply_font(slots_hdr, TRCTheme.font_ui_bold())
	left_col.add_child(slots_hdr)

	var slots_box := VBoxContainer.new()
	slots_box.add_theme_constant_override("separation", 5)
	left_col.add_child(slots_box)

	for i: int in range(6):
		var row_p := PanelContainer.new()
		var sb := TRCTheme.make_paddock_panel(false, 6)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 5
		sb.content_margin_bottom = 5
		row_p.add_theme_stylebox_override("panel", sb)
		slots_box.add_child(row_p)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 8)
		row_p.add_child(hbox)

		var slot_lbl := Label.new()
		slot_lbl.text = "P%d" % (i + 1)
		slot_lbl.custom_minimum_size = Vector2(68, 0)
		slot_lbl.add_theme_font_size_override("font_size", 13)
		TRCTheme.apply_font(slot_lbl, TRCTheme.font_mono_bold())
		hbox.add_child(slot_lbl)

		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(5, 18)
		bar.color = TRCTheme.INK_700
		hbox.add_child(bar)

		var slot_logo := TextureRect.new()
		slot_logo.custom_minimum_size = Vector2(20, 20)
		slot_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		slot_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		slot_logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slot_logo.visible = false
		hbox.add_child(slot_logo)

		var name_lbl := Label.new()
		name_lbl.custom_minimum_size = Vector2(130, 0)
		name_lbl.add_theme_font_size_override("font_size", 14)
		TRCTheme.apply_font(name_lbl, TRCTheme.font_ui_semibold())
		hbox.add_child(name_lbl)

		var team_lbl := Label.new()
		team_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		team_lbl.add_theme_font_size_override("font_size", 13)
		hbox.add_child(team_lbl)

		var comp_lbl := Label.new()
		comp_lbl.custom_minimum_size = Vector2(28, 0)
		comp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		comp_lbl.add_theme_font_size_override("font_size", 13)
		TRCTheme.apply_font(comp_lbl, TRCTheme.font_mono_bold())
		hbox.add_child(comp_lbl)

		var ping_lbl := Label.new()
		ping_lbl.custom_minimum_size = Vector2(56, 0)
		ping_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		ping_lbl.add_theme_font_size_override("font_size", 12)
		ping_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
		TRCTheme.apply_font(ping_lbl, TRCTheme.font_mono())
		hbox.add_child(ping_lbl)

		var ready_lbl := Label.new()
		ready_lbl.custom_minimum_size = Vector2(68, 0)
		ready_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		ready_lbl.add_theme_font_size_override("font_size", 12)
		TRCTheme.apply_font(ready_lbl, TRCTheme.font_ui_bold())
		hbox.add_child(ready_lbl)

		_slot_rows.append({
			"slot": slot_lbl,
			"bar": bar,
			"logo": slot_logo,
			"name": name_lbl,
			"team": team_lbl,
			"comp": comp_lbl,
			"ping": ping_lbl,
			"ready": ready_lbl,
		})

	var chat_script: GDScript = load("res://scripts/ui/MultiplayerChatWidget.gd")
	if chat_script != null:
		_chat_widget = chat_script.new()
		_chat_widget.set("mode", "lobby")
		_chat_widget.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_chat_widget.custom_minimum_size = Vector2(0, 140)
		left_col.add_child(_chat_widget)

	# Правая подколонка: Настройки заезда и гибкие правила (скролл)
	var right_card := PanelContainer.new()
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.size_flags_stretch_ratio = 0.95
	right_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_card.add_theme_stylebox_override("panel", TRCTheme.make_paddock_panel(false, 6))
	room_split.add_child(right_card)

	var r_scroll := ScrollContainer.new()
	r_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.add_child(r_scroll)

	var r_box := VBoxContainer.new()
	r_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r_box.add_theme_constant_override("separation", 9)
	r_scroll.add_child(r_box)

	var sec_base := Label.new()
	sec_base.text = "ОСНОВНЫЕ НАСТРОЙКИ"
	sec_base.add_theme_font_size_override("font_size", 12)
	sec_base.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(sec_base, TRCTheme.font_ui_bold())
	r_box.add_child(sec_base)

	var trk_lbl := Label.new()
	trk_lbl.text = "Трасса"
	trk_lbl.add_theme_font_size_override("font_size", 13)
	trk_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	r_box.add_child(trk_lbl)

	_track_opt = OptionButton.new()
	_track_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_track_opt.custom_minimum_size = Vector2(0, 36)
	_track_opt.add_theme_font_size_override("font_size", 14)
	for i: int in range(SeasonManager.calendar.size()):
		var ce: Dictionary = SeasonManager.calendar[i]
		var tid := str(ce.get("track_id", "mondstadt"))
		_track_opt.add_item("%s (%s)" % [str(ce.get("title", tid)), str(ce.get("prototype", ""))], i)
		_track_opt.set_item_metadata(i, tid)
	_track_opt.item_selected.connect(_on_track_selected)
	r_box.add_child(_track_opt)

	var laps_hdr := Label.new()
	laps_hdr.text = "Круги"
	laps_hdr.add_theme_font_size_override("font_size", 13)
	laps_hdr.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	r_box.add_child(laps_hdr)

	var laps_row := HBoxContainer.new()
	laps_row.add_theme_constant_override("separation", 6)
	r_box.add_child(laps_row)
	for l_cnt: int in [3, 5, 10, 12]:
		var lbtn := Button.new()
		lbtn.text = "%d" % l_cnt
		lbtn.custom_minimum_size = Vector2(46, 32)
		lbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbtn.pressed.connect(func() -> void:
			_on_host_setting_changed({"laps": l_cnt})
			_on_host_rule_changed({"custom_laps": l_cnt})
		)
		laps_row.add_child(lbtn)
		_lap_buttons[l_cnt] = lbtn
	_laps_spin = SpinBox.new()
	_laps_spin.min_value = 1
	_laps_spin.max_value = 50
	_laps_spin.step = 1
	_laps_spin.value = 5
	_laps_spin.suffix = " кр."
	_laps_spin.custom_minimum_size = Vector2(94, 32)
	_laps_spin.value_changed.connect(func(v: float) -> void:
		if _syncing_ui or not NetworkManager.is_host:
			return
		var iv := clampi(int(round(v)), 1, 50)
		_on_host_rule_changed({"custom_laps": iv})
		if iv >= 3 and iv <= 12:
			_on_host_setting_changed({"laps": iv})
	)
	laps_row.add_child(_laps_spin)

	var w_hdr := Label.new()
	w_hdr.text = "Погода"
	w_hdr.add_theme_font_size_override("font_size", 13)
	w_hdr.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	r_box.add_child(w_hdr)

	var w_row := HBoxContainer.new()
	w_row.add_theme_constant_override("separation", 6)
	r_box.add_child(w_row)
	for w_entry: Array in [["dry", "Сухо"], ["rain", "Дождь"], ["random", "Случайно"]]:
		var wid: String = w_entry[0]
		var wbtn := Button.new()
		wbtn.text = w_entry[1]
		wbtn.custom_minimum_size = Vector2(76, 32)
		wbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wbtn.pressed.connect(func() -> void: _on_host_setting_changed({"weather_mode": wid}))
		w_row.add_child(wbtn)
		_weather_buttons[wid] = wbtn

	var d_hdr := Label.new()
	d_hdr.text = "Сложность ИИ-ботов"
	d_hdr.add_theme_font_size_override("font_size", 13)
	d_hdr.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	r_box.add_child(d_hdr)

	var d_row := HBoxContainer.new()
	d_row.add_theme_constant_override("separation", 6)
	r_box.add_child(d_row)
	for d_entry: Array in [["rookie", "Новичок"], ["racer", "Гонщик"], ["tutututu", "ТУТУТУТУ"]]:
		var did: String = d_entry[0]
		var dbtn := Button.new()
		dbtn.text = d_entry[1]
		dbtn.custom_minimum_size = Vector2(76, 32)
		dbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dbtn.pressed.connect(func() -> void: _on_host_setting_changed({"difficulty": did}))
		d_row.add_child(dbtn)
		_diff_buttons[did] = dbtn

	r_box.add_child(TRCTheme.make_divider())

	var sec_rules := Label.new()
	sec_rules.text = "ПРАВИЛА ГОНКИ"
	sec_rules.add_theme_font_size_override("font_size", 12)
	sec_rules.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(sec_rules, TRCTheme.font_ui_bold())
	r_box.add_child(sec_rules)

	_collisions_check = CheckButton.new()
	_collisions_check.text = "Коллизии машин"
	_collisions_check.add_theme_font_size_override("font_size", 14)
	_collisions_check.toggled.connect(func(on: bool) -> void: _on_host_rule_changed({"collisions_enabled": on}))
	r_box.add_child(_collisions_check)

	_invincible_check = CheckButton.new()
	_invincible_check.text = "Бесконечная прочность"
	_invincible_check.add_theme_font_size_override("font_size", 14)
	_invincible_check.toggled.connect(func(on: bool) -> void: _on_host_rule_changed({"invincible_car": on}))
	r_box.add_child(_invincible_check)

	var bc_hdr := Label.new()
	bc_hdr.text = "Количество ИИ-ботов (решётка до 10)"
	bc_hdr.add_theme_font_size_override("font_size", 13)
	bc_hdr.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	r_box.add_child(bc_hdr)

	var bc_row := HBoxContainer.new()
	bc_row.add_theme_constant_override("separation", 6)
	r_box.add_child(bc_row)
	_bot_count_spin = SpinBox.new()
	_bot_count_spin.min_value = 0
	_bot_count_spin.max_value = 9
	_bot_count_spin.step = 1
	_bot_count_spin.value = 9
	_bot_count_spin.custom_minimum_size = Vector2(88, 32)
	_bot_count_spin.value_changed.connect(func(v: float) -> void:
		if _syncing_ui or not NetworkManager.is_host:
			return
		var iv := clampi(int(round(v)), 0, 9)
		_on_host_rule_changed({"bot_count": iv, "bots_enabled": iv > 0})
	)
	bc_row.add_child(_bot_count_spin)

	var bc_zero := Button.new()
	bc_zero.text = "0"
	bc_zero.custom_minimum_size = Vector2(44, 32)
	bc_zero.pressed.connect(func() -> void: _on_host_rule_changed({"bot_count": 0, "bots_enabled": false}))
	bc_row.add_child(bc_zero)

	_bot_auto_btn = Button.new()
	_bot_auto_btn.text = "Авто (до 10)"
	_bot_auto_btn.custom_minimum_size = Vector2(96, 32)
	_bot_auto_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bot_auto_btn.pressed.connect(func() -> void: _on_host_rule_changed({"bot_count": -1, "bots_enabled": true}))
	bc_row.add_child(_bot_auto_btn)

	_grid_total_lbl = Label.new()
	_grid_total_lbl.text = "10 / 10"
	_grid_total_lbl.add_theme_font_size_override("font_size", 13)
	_grid_total_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(_grid_total_lbl, TRCTheme.font_mono_bold())
	bc_row.add_child(_grid_total_lbl)

	_drs_rule_check = CheckButton.new()
	_drs_rule_check.text = "DRS разрешён"
	_drs_rule_check.add_theme_font_size_override("font_size", 14)
	_drs_rule_check.toggled.connect(func(on: bool) -> void: _on_host_rule_changed({"drs_enabled": on}))
	r_box.add_child(_drs_rule_check)

	_two_compounds_check = CheckButton.new()
	_two_compounds_check.text = "Правило 2 типов шин (+30с)"
	_two_compounds_check.add_theme_font_size_override("font_size", 14)
	_two_compounds_check.toggled.connect(func(on: bool) -> void: _on_host_rule_changed({"mandatory_two_compounds": on}))
	r_box.add_child(_two_compounds_check)

	var wear_hdr := Label.new()
	wear_hdr.text = "Износ шин"
	wear_hdr.add_theme_font_size_override("font_size", 13)
	wear_hdr.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	r_box.add_child(wear_hdr)

	var wear_row := HBoxContainer.new()
	wear_row.add_theme_constant_override("separation", 6)
	r_box.add_child(wear_row)
	for wm_entry: Array in [[0.0, "Нет"], [1.0, "×1"], [2.0, "×2"]]:
		var wm_val: float = float(wm_entry[0])
		var wm_btn := Button.new()
		wm_btn.text = str(wm_entry[1])
		wm_btn.custom_minimum_size = Vector2(64, 30)
		wm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wm_btn.pressed.connect(func() -> void: _on_host_rule_changed({"tire_wear_mult": wm_val}))
		wear_row.add_child(wm_btn)
		_wear_buttons[wm_val] = wm_btn

	var ers_hdr := Label.new()
	ers_hdr.text = "Режим ERS"
	ers_hdr.add_theme_font_size_override("font_size", 13)
	ers_hdr.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	r_box.add_child(ers_hdr)

	var ers_row := HBoxContainer.new()
	ers_row.add_theme_constant_override("separation", 6)
	r_box.add_child(ers_row)
	for er_entry: Array in [["normal", "Стандарт"], ["infinite", "Бесконечный"]]:
		var er_id: String = str(er_entry[0])
		var er_btn := Button.new()
		er_btn.text = str(er_entry[1])
		er_btn.custom_minimum_size = Vector2(80, 30)
		er_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		er_btn.pressed.connect(func() -> void: _on_host_rule_changed({"ers_mode": er_id}))
		ers_row.add_child(er_btn)
		_ers_buttons[er_id] = er_btn

	# Нижняя панель действий
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 12)
	outer.add_child(act_row)

	_ready_btn = Button.new()
	_ready_btn.text = "Готов к старту"
	_ready_btn.custom_minimum_size = Vector2(0, 50)
	_ready_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TRCTheme.style_button(_ready_btn, "secondary", 17, "check")
	_ready_btn.pressed.connect(_on_toggle_ready)
	act_row.add_child(_ready_btn)

	_start_btn = Button.new()
	_start_btn.text = "Старт Гран-при"
	_start_btn.custom_minimum_size = Vector2(0, 50)
	_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TRCTheme.style_button(_start_btn, "primary", 18, "play")
	_start_btn.pressed.connect(_on_start_race_pressed)
	act_row.add_child(_start_btn)


func _on_open_settings() -> void:
	var modal := SettingsModal.new()
	modal.closed.connect(func() -> void:
		if is_instance_valid(_casual_check):
			_casual_check.button_pressed = bool(GameState.assists.get("casual_mode", false))
	)
	add_child(modal)


func _on_back_to_menu() -> void:
	NetworkManager.disconnect_from_server(true)
	SceneRouter.go_to_main_menu()


func _on_nick_changed(new_text: String) -> void:
	GameState.multiplayer_nickname = new_text.strip_edges()
	SaveManager.save_settings()
	if NetworkManager.room_code != "":
		NetworkManager.set_player_ready(NetworkManager.my_ready, _selected_team_id, _selected_compound, new_text)


func _on_select_team(team_id: String) -> void:
	_selected_team_id = team_id
	GameState.selected_team_id = team_id
	_update_team_and_compound_styles()
	if NetworkManager.room_code != "":
		NetworkManager.set_player_ready(NetworkManager.my_ready, _selected_team_id, _selected_compound, _nick_edit.text)


func _on_select_compound(compound_id: String) -> void:
	_selected_compound = compound_id
	_update_team_and_compound_styles()
	if NetworkManager.room_code != "":
		NetworkManager.set_player_ready(NetworkManager.my_ready, _selected_team_id, _selected_compound, _nick_edit.text)


func _update_team_and_compound_styles() -> void:
	for tid: String in _team_buttons.keys():
		var btn := _team_buttons[tid] as Button
		var selected := (tid == _selected_team_id)
		var t_col := btn.get_meta("team_primary", TRCTheme.GOLD_BRIGHT) as Color
		var sb := TRCTheme.make_button_style("secondary", "hover" if selected else "normal", 6)
		if selected:
			sb.bg_color = Color(t_col.r * 0.25, t_col.g * 0.25, t_col.b * 0.25, 0.88)
			sb.border_color = t_col.lightened(0.25)
			sb.set_border_width_all(2)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_color_override("font_color", TRCTheme.TEXT if selected else TRCTheme.TEXT)
	for cid: String in _compound_buttons.keys():
		TRCTheme.style_button(_compound_buttons[cid] as Button, ("primary" if (cid == _selected_compound) else "secondary"), 14)


func _on_toggle_server_box() -> void:
	if _server_box == null:
		return
	_server_box.visible = not _server_box.visible


func _on_server_url_changed(new_url: String) -> void:
	GameState.multiplayer_server_url = new_url.strip_edges()
	SaveManager.save_settings()


func _set_server_preset(url: String) -> void:
	if _server_edit != null:
		_server_edit.text = url
	GameState.multiplayer_server_url = url
	SaveManager.save_settings()


func _on_create_room_pressed() -> void:
	_error_label.text = ""
	var nick := _nick_edit.text.strip_edges()
	if nick == "":
		nick = GameState.player_name
	var srv_url := _server_edit.text if _server_edit != null else NetworkManager.DEFAULT_SERVER_URL
	NetworkManager.create_room(nick, _selected_team_id, _selected_compound, srv_url)


func _on_join_room_pressed() -> void:
	_error_label.text = ""
	var code := _code_edit.text.strip_edges().to_upper()
	if code.length() < 4:
		_error_label.text = "Введите 4-значный код комнаты."
		return
	var nick := _nick_edit.text.strip_edges()
	if nick == "":
		nick = GameState.player_name
	var srv_url := _server_edit.text if _server_edit != null else NetworkManager.DEFAULT_SERVER_URL
	NetworkManager.join_room(code, nick, _selected_team_id, _selected_compound, srv_url)


func _on_copy_code() -> void:
	if NetworkManager.room_code == "":
		return
	DisplayServer.clipboard_set(NetworkManager.room_code)
	_copy_code_btn.text = "Скопировано!"


func _on_toggle_ready() -> void:
	NetworkManager.set_player_ready(not NetworkManager.my_ready, _selected_team_id, _selected_compound, _nick_edit.text)


func _on_track_selected(idx: int) -> void:
	if _syncing_ui or not NetworkManager.is_host:
		return
	var tid := str(_track_opt.get_item_metadata(idx))
	_on_host_setting_changed({"track_id": tid})


func _on_host_setting_changed(patch: Dictionary) -> void:
	if not NetworkManager.is_host:
		return
	var st := NetworkManager.lobby_settings
	var tid := str(patch.get("track_id", st.get("track_id", "mondstadt")))
	var laps := int(patch.get("laps", st.get("laps", 5)))
	var wmode := str(patch.get("weather_mode", st.get("weather_mode", "dry")))
	var diff := str(patch.get("difficulty", st.get("difficulty", "racer")))
	NetworkManager.set_lobby_settings(tid, laps, wmode, diff)


func _on_host_rule_changed(patch: Dictionary) -> void:
	if _syncing_ui or not NetworkManager.is_host:
		return
	NetworkManager.update_mp_rules(patch)


func _on_start_race_pressed() -> void:
	if NetworkManager.is_host:
		NetworkManager.request_start_race()


func _on_server_status_changed(text: String) -> void:
	if is_instance_valid(_status_label):
		_status_label.text = text


func _on_connection_error(msg: String) -> void:
	if is_instance_valid(_error_label):
		_error_label.text = msg


func _on_disconnected_from_server(reason: String) -> void:
	if is_instance_valid(_error_label):
		_error_label.text = reason
	_refresh_lobby_view()


func _on_lobby_updated() -> void:
	_refresh_lobby_view()


func _on_race_started(config: RaceConfig) -> void:
	GameState.in_career_mode = false
	SceneRouter.start_race(config)


func _refresh_lobby_view() -> void:
	var in_room := NetworkManager.room_code != ""
	_pre_room_panel.visible = not in_room
	_in_room_panel.visible = in_room
	if not in_room:
		return

	_room_code_lbl.text = "КОД: %s" % NetworkManager.room_code
	var players_list := NetworkManager.players_ordered
	if _player_count_badge != null:
		_player_count_badge.text = "%d / 6 игроков" % players_list.size()
	if players_list.size() > _known_player_count and _known_player_count > 0:
		AudioManager.play_sfx("res://assets/audio/sfx/lobby_join.wav", -3.0)
	_known_player_count = players_list.size()
	var all_guests_ready := true
	for i: int in range(6):
		var r: Dictionary = _slot_rows[i]
		var slot_lbl: Label = r["slot"]
		var bar: ColorRect = r["bar"]
		var slot_logo: TextureRect = r["logo"]
		var name_lbl: Label = r["name"]
		var team_lbl: Label = r["team"]
		var comp_lbl: Label = r["comp"]
		var ping_lbl: Label = r["ping"]
		var ready_lbl: Label = r["ready"]

		if i < players_list.size():
			var p: Dictionary = players_list[i]
			var is_p_host := bool(p.get("is_host", false))
			var is_me := int(p.get("peer_id", -1)) == NetworkManager.my_peer_id
			var p_ready := bool(p.get("ready", false))
			if not is_p_host and not p_ready:
				all_guests_ready = false
			var td := GameState.get_team(str(p.get("team_id", "barbatos_williams")))
			var p_tid := str(td.get("id", "barbatos_williams"))
			var cols: Dictionary = td.get("colors", {})
			var p_col := Color.from_string(str(cols.get("primary", "#38BDF8")), Color.CYAN)
			var comp := str(p.get("compound", "medium"))

			slot_lbl.text = "P%d %s" % [i + 1, "ХОСТ" if is_p_host else ""]
			slot_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT if is_p_host else TRCTheme.TEXT)
			bar.color = p_col
			slot_logo.texture = TRCTheme.get_team_logo(p_tid)
			slot_logo.visible = slot_logo.texture != null
			name_lbl.text = str(p.get("name", "Пилот")) + (" (Вы)" if is_me else "")
			name_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT if is_me else TRCTheme.TEXT)
			team_lbl.text = str(td.get("name", ""))
			team_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
			comp_lbl.text = TireSystem.get_compound_letter(comp)
			comp_lbl.add_theme_color_override("font_color", TireSystem.get_compound_color(comp))
			var p_ms := NetworkManager.my_ping_ms if is_me else int(p.get("ping_ms", 0))
			ping_lbl.text = "%dms" % p_ms if p_ms > 0 else "--"
			ready_lbl.text = "ХОСТ" if is_p_host else ("ГОТОВ" if p_ready else "ЖДЁТ")
			ready_lbl.add_theme_color_override("font_color", TRCTheme.FLAG_GREEN if (p_ready or is_p_host) else TRCTheme.GOLD_BRIGHT)
		else:
			slot_lbl.text = "P%d" % (i + 1)
			slot_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
			bar.color = TRCTheme.INK_700
			slot_logo.visible = false
			name_lbl.text = "Свободно"
			name_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
			team_lbl.text = "Место займёт ИИ-бот"
			team_lbl.add_theme_color_override("font_color", TRCTheme.INK_700)
			comp_lbl.text = "-"
			comp_lbl.add_theme_color_override("font_color", TRCTheme.INK_700)
			ping_lbl.text = ""
			ready_lbl.text = "БОТ"
			ready_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)

	var st := NetworkManager.lobby_settings
	var cur_track := str(st.get("track_id", "mondstadt"))
	var cur_laps := int(st.get("laps", 5))
	var cur_weather := str(st.get("weather_mode", "dry"))
	var cur_diff := str(st.get("difficulty", "racer"))

	_syncing_ui = true
	for idx: int in range(_track_opt.item_count):
		if str(_track_opt.get_item_metadata(idx)) == cur_track:
			_track_opt.select(idx)
			break
	_syncing_ui = false

	var rules := NetworkManager.mp_rules
	var eff_laps := int(rules.get("custom_laps", 0))
	if eff_laps < 1:
		eff_laps = cur_laps
	_track_opt.disabled = not NetworkManager.is_host
	for l_cnt: int in _lap_buttons.keys():
		var lb := _lap_buttons[l_cnt] as Button
		lb.disabled = not NetworkManager.is_host
		TRCTheme.style_button(lb, ("primary" if (l_cnt == eff_laps) else "secondary"), 13)
	for wid: String in _weather_buttons.keys():
		var wb := _weather_buttons[wid] as Button
		wb.disabled = not NetworkManager.is_host
		TRCTheme.style_button(wb, ("primary" if (wid == cur_weather) else "secondary"), 13)
	for did: String in _diff_buttons.keys():
		var db := _diff_buttons[did] as Button
		db.disabled = not NetworkManager.is_host
		TRCTheme.style_button(db, ("primary" if (did == cur_diff) else "secondary"), 13)

	var max_bots := maxi(0, 10 - players_list.size())
	var raw_bc := int(rules.get("bot_count", -1))
	var eff_bots := max_bots if raw_bc < 0 else clampi(raw_bc, 0, max_bots)
	if not bool(rules.get("bots_enabled", true)):
		eff_bots = 0
	_syncing_ui = true
	if _laps_spin != null:
		_laps_spin.value = eff_laps
		_laps_spin.editable = NetworkManager.is_host
	if _bot_count_spin != null:
		_bot_count_spin.max_value = max_bots
		_bot_count_spin.value = eff_bots
		_bot_count_spin.editable = NetworkManager.is_host
	if _collisions_check != null:
		_collisions_check.button_pressed = bool(rules.get("collisions_enabled", true))
		_collisions_check.disabled = not NetworkManager.is_host
	if _invincible_check != null:
		_invincible_check.button_pressed = bool(rules.get("invincible_car", false))
		_invincible_check.disabled = not NetworkManager.is_host
	if _drs_rule_check != null:
		_drs_rule_check.button_pressed = bool(rules.get("drs_enabled", true))
		_drs_rule_check.disabled = not NetworkManager.is_host
	if _two_compounds_check != null:
		_two_compounds_check.button_pressed = bool(rules.get("mandatory_two_compounds", true))
		_two_compounds_check.disabled = not NetworkManager.is_host
	_syncing_ui = false
	if _bot_auto_btn != null:
		_bot_auto_btn.disabled = not NetworkManager.is_host
		TRCTheme.style_button(_bot_auto_btn, ("primary" if (raw_bc < 0 and bool(rules.get("bots_enabled", true))) else "secondary"), 12)
	if _grid_total_lbl != null:
		_grid_total_lbl.text = "%d / 10" % (players_list.size() + eff_bots)

	var cur_wear := float(rules.get("tire_wear_mult", 1.0))
	for wv: float in _wear_buttons.keys():
		var w_b := _wear_buttons[wv] as Button
		w_b.disabled = not NetworkManager.is_host
		TRCTheme.style_button(w_b, ("primary" if is_equal_approx(wv, cur_wear) else "secondary"), 13)
	var cur_ers := str(rules.get("ers_mode", "normal"))
	for eid: String in _ers_buttons.keys():
		var e_b := _ers_buttons[eid] as Button
		e_b.disabled = not NetworkManager.is_host
		TRCTheme.style_button(e_b, ("primary" if (eid == cur_ers) else "secondary"), 13)

	_ready_btn.visible = not NetworkManager.is_host
	_ready_btn.text = "Отменить готовность" if NetworkManager.my_ready else "Готов к старту"
	TRCTheme.style_button(_ready_btn, ("primary" if (NetworkManager.my_ready) else "secondary"), 17, "check")

	_start_btn.visible = NetworkManager.is_host
	_start_btn.disabled = not all_guests_ready
	_start_btn.text = "Старт Гран-при" if all_guests_ready else "Ждём готовности игроков..."
	if SceneRouter.menu_nav != null and get_viewport() != null:
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner == null or not focus_owner.is_visible_in_tree():
			var focus_root: Control = _in_room_panel if (_in_room_panel != null and _in_room_panel.visible) else _pre_room_panel
			if focus_root != null:
				SceneRouter.menu_nav.focus_default_deferred(focus_root)
