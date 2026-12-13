extends Control
## Лобби онлайн-мультиплеера (до 6 игроков + ИИ-боты до 10 машин) в стиле GenshinTheme.

var _selected_team_id: String = "barbatos_williams"
var _selected_compound: String = "medium"

var _status_label: Label
var _error_label: Label
var _nick_edit: LineEdit
var _team_buttons: Dictionary = {}
var _compound_buttons: Dictionary = {}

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

var _ready_btn: Button
var _start_btn: Button
var _syncing_ui: bool = false


func _ready() -> void:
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
	GenshinTheme.create_backdrop(self, "res://assets/2d/backgrounds/paddock_day.png", "Онлайн Гран-при • До 6 игроков")

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 56)
	margin.add_theme_constant_override("margin_top", 44)
	margin.add_theme_constant_override("margin_right", 56)
	margin.add_theme_constant_override("margin_bottom", 40)
	add_child(margin)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 16)
	margin.add_child(outer)

	# Верхняя строка: назад, заголовок, статус сервера
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 16)
	outer.add_child(top_bar)

	var back_btn := Button.new()
	back_btn.text = "← В меню"
	back_btn.custom_minimum_size = Vector2(140, 44)
	GenshinTheme.style_button(back_btn, false, 17)
	back_btn.pressed.connect(_on_back_to_menu)
	top_bar.add_child(back_btn)

	var heading := Label.new()
	heading.text = "✦  МУЛЬТИПЛЕЕР • БЫСТРЫЙ ГРАН-ПРИ (ДО 6 ИГРОКОВ)  ✦"
	heading.add_theme_font_size_override("font_size", 28)
	heading.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(heading)

	_status_label = Label.new()
	_status_label.text = "Готов к подключению"
	_status_label.add_theme_font_size_override("font_size", 16)
	_status_label.add_theme_color_override("font_color", GenshinTheme.ACCENT_HYDRO)
	top_bar.add_child(_status_label)

	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 24)
	outer.add_child(split)

	# Левая колонка: Профиль пилота, выбор болида, шины, настройки сервера
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(540, 0)
	left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_panel.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 14))
	split.add_child(left_panel)

	var l_vbox := VBoxContainer.new()
	l_vbox.add_theme_constant_override("separation", 12)
	left_panel.add_child(l_vbox)

	var nick_row := HBoxContainer.new()
	nick_row.add_theme_constant_override("separation", 10)
	l_vbox.add_child(nick_row)

	var nick_lbl := Label.new()
	nick_lbl.text = "Имя пилота:"
	nick_lbl.add_theme_font_size_override("font_size", 17)
	nick_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	nick_row.add_child(nick_lbl)

	_nick_edit = LineEdit.new()
	var init_nick := GameState.multiplayer_nickname.strip_edges()
	if init_nick == "":
		init_nick = GameState.player_name
	_nick_edit.text = init_nick
	_nick_edit.max_length = 16
	_nick_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nick_edit.add_theme_font_size_override("font_size", 17)
	_nick_edit.text_changed.connect(_on_nick_changed)
	nick_row.add_child(_nick_edit)

	var team_hdr := Label.new()
	team_hdr.text = "Выбор конюшни (ливрея и характеристики болида):"
	team_hdr.add_theme_font_size_override("font_size", 15)
	team_hdr.add_theme_color_override("font_color", GenshinTheme.GOLD)
	l_vbox.add_child(team_hdr)

	var team_scroll := ScrollContainer.new()
	team_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	l_vbox.add_child(team_scroll)

	var team_list := VBoxContainer.new()
	team_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	team_list.add_theme_constant_override("separation", 7)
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
		tbtn.custom_minimum_size = Vector2(0, 44)
		tbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tbtn.text = "  %s  (SPD:%d DF:%d)" % [str(td.get("name", tid)), int(stats.get("speed", 7)), int(stats.get("downforce", 7))]
		tbtn.add_theme_font_size_override("font_size", 15)

		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.12, 0.16, 0.26, 0.90)
		sb.border_color = primary
		sb.border_width_left = 8
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
		sb.set_corner_radius_all(6)
		sb.content_margin_left = 10
		tbtn.add_theme_stylebox_override("normal", sb)
		tbtn.pressed.connect(func() -> void: _on_select_team(tid))
		team_list.add_child(tbtn)
		_team_buttons[tid] = tbtn

	var tire_row := HBoxContainer.new()
	tire_row.add_theme_constant_override("separation", 8)
	l_vbox.add_child(tire_row)

	var tire_lbl := Label.new()
	tire_lbl.text = "Стартовые шины:"
	tire_lbl.add_theme_font_size_override("font_size", 16)
	tire_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	tire_row.add_child(tire_lbl)

	for comp_entry: Array in [["soft", "SOFT"], ["medium", "MEDIUM"], ["hard", "HARD"]]:
		var cid: String = comp_entry[0]
		var cbtn := Button.new()
		cbtn.text = comp_entry[1]
		cbtn.custom_minimum_size = Vector2(96, 38)
		cbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cbtn.pressed.connect(func() -> void: _on_select_compound(cid))
		tire_row.add_child(cbtn)
		_compound_buttons[cid] = cbtn

	# Сворачиваемое поле сервера
	_server_toggle_btn = Button.new()
	_server_toggle_btn.text = "▸ Сервер релея (для локального теста / Render)"
	_server_toggle_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	GenshinTheme.style_button(_server_toggle_btn, false, 14)
	_server_toggle_btn.pressed.connect(_on_toggle_server_box)
	l_vbox.add_child(_server_toggle_btn)

	_server_box = VBoxContainer.new()
	_server_box.visible = false
	_server_box.add_theme_constant_override("separation", 6)
	l_vbox.add_child(_server_box)

	_server_edit = LineEdit.new()
	_server_edit.text = NetworkManager.server_url
	_server_edit.placeholder_text = NetworkManager.DEFAULT_SERVER_URL
	_server_edit.add_theme_font_size_override("font_size", 14)
	_server_edit.text_changed.connect(_on_server_url_changed)
	_server_box.add_child(_server_edit)

	var srv_presets := HBoxContainer.new()
	srv_presets.add_theme_constant_override("separation", 8)
	_server_box.add_child(srv_presets)

	var cloud_btn := Button.new()
	cloud_btn.text = "Облако Render"
	cloud_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	GenshinTheme.style_button(cloud_btn, false, 13)
	cloud_btn.pressed.connect(func() -> void: _set_server_preset(NetworkManager.DEFAULT_SERVER_URL))
	srv_presets.add_child(cloud_btn)

	var local_btn := Button.new()
	local_btn.text = "Локально (127.0.0.1:8765)"
	local_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	GenshinTheme.style_button(local_btn, false, 13)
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


func _build_pre_room_panel(parent: Control) -> void:
	_pre_room_panel = PanelContainer.new()
	_pre_room_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pre_room_panel.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 14))
	parent.add_child(_pre_room_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	_pre_room_panel.add_child(box)

	var intro_title := Label.new()
	intro_title.text = "ГОНКА С ДРУЗЬЯМИ ПО КОДУ КОМНАТЫ"
	intro_title.add_theme_font_size_override("font_size", 26)
	intro_title.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	box.add_child(intro_title)

	var intro_desc := Label.new()
	intro_desc.text = "Создай комнату или введи 4-значный код друга. На стартовой решётке всегда 10 болидов: свободные слоты автоматически займут ИИ-пилоты Тейвата.\nОдиночная карьера и счётчик шоколадок не затрагиваются."
	intro_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro_desc.add_theme_font_size_override("font_size", 17)
	intro_desc.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	box.add_child(intro_desc)

	box.add_child(GenshinTheme.make_divider())

	var create_btn := Button.new()
	create_btn.text = "✦  СОЗДАТЬ КОМНАТУ (ТЫ ХОСТ)  ✦"
	create_btn.custom_minimum_size = Vector2(0, 62)
	GenshinTheme.style_button(create_btn, true, 22)
	create_btn.pressed.connect(_on_create_room_pressed)
	box.add_child(create_btn)

	var join_hdr := Label.new()
	join_hdr.text = "Или присоединиться к существующей комнате:"
	join_hdr.add_theme_font_size_override("font_size", 17)
	join_hdr.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
	box.add_child(join_hdr)

	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 12)
	box.add_child(join_row)

	_code_edit = LineEdit.new()
	_code_edit.placeholder_text = "КОД (НАПР. TR4K)"
	_code_edit.max_length = 6
	_code_edit.custom_minimum_size = Vector2(280, 56)
	_code_edit.add_theme_font_size_override("font_size", 24)
	_code_edit.text_submitted.connect(func(_t: String) -> void: _on_join_room_pressed())
	join_row.add_child(_code_edit)

	var join_btn := Button.new()
	join_btn.text = "ВОЙТИ ПО КОДУ"
	join_btn.custom_minimum_size = Vector2(240, 56)
	join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	GenshinTheme.style_button(join_btn, false, 20)
	join_btn.pressed.connect(_on_join_room_pressed)
	join_row.add_child(join_btn)

	_error_label = Label.new()
	_error_label.text = ""
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.add_theme_font_size_override("font_size", 16)
	_error_label.add_theme_color_override("font_color", GenshinTheme.ACCENT_PYRO)
	box.add_child(_error_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)

	var note := Label.new()
	note.text = "Примечание: при первом входе бесплатный сервер Render просыпается ~30–50 секунд."
	note.add_theme_font_size_override("font_size", 14)
	note.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
	box.add_child(note)


func _build_in_room_panel(parent: Control) -> void:
	_in_room_panel = PanelContainer.new()
	_in_room_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_in_room_panel.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 14))
	_in_room_panel.visible = false
	parent.add_child(_in_room_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_in_room_panel.add_child(box)

	# Шапка комнаты
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	box.add_child(hdr)

	_room_code_lbl = Label.new()
	_room_code_lbl.text = "КОД КОМНАТЫ: ----"
	_room_code_lbl.add_theme_font_size_override("font_size", 26)
	_room_code_lbl.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	_room_code_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_room_code_lbl)

	_copy_code_btn = Button.new()
	_copy_code_btn.text = "Копировать код"
	_copy_code_btn.custom_minimum_size = Vector2(165, 42)
	GenshinTheme.style_button(_copy_code_btn, false, 15)
	_copy_code_btn.pressed.connect(_on_copy_code)
	hdr.add_child(_copy_code_btn)

	var leave_btn := Button.new()
	leave_btn.text = "Покинуть"
	leave_btn.custom_minimum_size = Vector2(120, 42)
	GenshinTheme.style_button(leave_btn, false, 15)
	leave_btn.pressed.connect(func() -> void: NetworkManager.leave_room())
	hdr.add_child(leave_btn)

	# 6 слотов игроков
	var slots_hdr := Label.new()
	slots_hdr.text = "СЛОТЫ ИГРОКОВ (свободные из 10 мест заполнят ИИ-боты):"
	slots_hdr.add_theme_font_size_override("font_size", 14)
	slots_hdr.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
	box.add_child(slots_hdr)

	var slots_box := VBoxContainer.new()
	slots_box.add_theme_constant_override("separation", 6)
	box.add_child(slots_box)

	for i: int in range(6):
		var row_p := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.09, 0.12, 0.20, 0.85)
		sb.border_color = Color(0.28, 0.34, 0.45, 0.6)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(6)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		row_p.add_theme_stylebox_override("panel", sb)
		slots_box.add_child(row_p)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 10)
		row_p.add_child(hbox)

		var slot_lbl := Label.new()
		slot_lbl.text = "P%d" % (i + 1)
		slot_lbl.custom_minimum_size = Vector2(80, 0)
		slot_lbl.add_theme_font_size_override("font_size", 15)
		hbox.add_child(slot_lbl)

		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(8, 22)
		bar.color = Color("#475569")
		hbox.add_child(bar)

		var name_lbl := Label.new()
		name_lbl.custom_minimum_size = Vector2(180, 0)
		name_lbl.add_theme_font_size_override("font_size", 16)
		hbox.add_child(name_lbl)

		var team_lbl := Label.new()
		team_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		team_lbl.add_theme_font_size_override("font_size", 15)
		hbox.add_child(team_lbl)

		var comp_lbl := Label.new()
		comp_lbl.custom_minimum_size = Vector2(36, 0)
		comp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		comp_lbl.add_theme_font_size_override("font_size", 15)
		hbox.add_child(comp_lbl)

		var ping_lbl := Label.new()
		ping_lbl.custom_minimum_size = Vector2(68, 0)
		ping_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		ping_lbl.add_theme_font_size_override("font_size", 14)
		ping_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
		hbox.add_child(ping_lbl)

		var ready_lbl := Label.new()
		ready_lbl.custom_minimum_size = Vector2(86, 0)
		ready_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		ready_lbl.add_theme_font_size_override("font_size", 14)
		hbox.add_child(ready_lbl)

		_slot_rows.append({
			"slot": slot_lbl,
			"bar": bar,
			"name": name_lbl,
			"team": team_lbl,
			"comp": comp_lbl,
			"ping": ping_lbl,
			"ready": ready_lbl,
		})

	box.add_child(GenshinTheme.make_divider())

	# Настройки заезда (активны у хоста)
	var track_row := HBoxContainer.new()
	track_row.add_theme_constant_override("separation", 10)
	box.add_child(track_row)

	var trk_lbl := Label.new()
	trk_lbl.text = "Трасса:"
	trk_lbl.custom_minimum_size = Vector2(110, 0)
	trk_lbl.add_theme_font_size_override("font_size", 16)
	trk_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	track_row.add_child(trk_lbl)

	_track_opt = OptionButton.new()
	_track_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_track_opt.custom_minimum_size = Vector2(0, 38)
	_track_opt.add_theme_font_size_override("font_size", 15)
	for i: int in range(SeasonManager.calendar.size()):
		var ce: Dictionary = SeasonManager.calendar[i]
		var tid := str(ce.get("track_id", "mondstadt"))
		_track_opt.add_item("%s (%s)" % [str(ce.get("title", tid)), str(ce.get("prototype", ""))], i)
		_track_opt.set_item_metadata(i, tid)
	_track_opt.item_selected.connect(_on_track_selected)
	track_row.add_child(_track_opt)

	var laps_row := HBoxContainer.new()
	laps_row.add_theme_constant_override("separation", 8)
	box.add_child(laps_row)

	var laps_lbl := Label.new()
	laps_lbl.text = "Кругов:"
	laps_lbl.custom_minimum_size = Vector2(110, 0)
	laps_lbl.add_theme_font_size_override("font_size", 16)
	laps_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	laps_row.add_child(laps_lbl)

	for l_cnt: int in [3, 5, 10, 12]:
		var lbtn := Button.new()
		lbtn.text = "%d" % l_cnt
		lbtn.custom_minimum_size = Vector2(72, 36)
		lbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbtn.pressed.connect(func() -> void: _on_host_setting_changed({"laps": l_cnt}))
		laps_row.add_child(lbtn)
		_lap_buttons[l_cnt] = lbtn

	var w_row := HBoxContainer.new()
	w_row.add_theme_constant_override("separation", 8)
	box.add_child(w_row)

	var w_lbl := Label.new()
	w_lbl.text = "Погода:"
	w_lbl.custom_minimum_size = Vector2(110, 0)
	w_lbl.add_theme_font_size_override("font_size", 16)
	w_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	w_row.add_child(w_lbl)

	for w_entry: Array in [["dry", "Сухо"], ["rain", "Дождь"], ["random", "Случайно"]]:
		var wid: String = w_entry[0]
		var wbtn := Button.new()
		wbtn.text = w_entry[1]
		wbtn.custom_minimum_size = Vector2(100, 36)
		wbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wbtn.pressed.connect(func() -> void: _on_host_setting_changed({"weather_mode": wid}))
		w_row.add_child(wbtn)
		_weather_buttons[wid] = wbtn

	var d_row := HBoxContainer.new()
	d_row.add_theme_constant_override("separation", 8)
	box.add_child(d_row)

	var d_lbl := Label.new()
	d_lbl.text = "ИИ-боты:"
	d_lbl.custom_minimum_size = Vector2(110, 0)
	d_lbl.add_theme_font_size_override("font_size", 16)
	d_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	d_row.add_child(d_lbl)

	for d_entry: Array in [["rookie", "Новичок"], ["racer", "Гонщик"], ["tutututu", "ТУТУТУТУ"]]:
		var did: String = d_entry[0]
		var dbtn := Button.new()
		dbtn.text = d_entry[1]
		dbtn.custom_minimum_size = Vector2(100, 36)
		dbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dbtn.pressed.connect(func() -> void: _on_host_setting_changed({"difficulty": did}))
		d_row.add_child(dbtn)
		_diff_buttons[did] = dbtn

	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 12)
	box.add_child(act_row)

	_ready_btn = Button.new()
	_ready_btn.text = "ГОТОВ К СТАРТУ"
	_ready_btn.custom_minimum_size = Vector2(0, 52)
	_ready_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	GenshinTheme.style_button(_ready_btn, false, 18)
	_ready_btn.pressed.connect(_on_toggle_ready)
	act_row.add_child(_ready_btn)

	_start_btn = Button.new()
	_start_btn.text = "СТАРТ ГРАН-ПРИ!"
	_start_btn.custom_minimum_size = Vector2(0, 52)
	_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	GenshinTheme.style_button(_start_btn, true, 20)
	_start_btn.pressed.connect(_on_start_race_pressed)
	act_row.add_child(_start_btn)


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
		var btn: Button = _team_buttons[tid] as Button
		btn.modulate = Color.WHITE if tid == _selected_team_id else Color(0.72, 0.76, 0.82)
		btn.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT if tid == _selected_team_id else GenshinTheme.TEXT_LIGHT)
	for cid: String in _compound_buttons.keys():
		GenshinTheme.style_button(_compound_buttons[cid] as Button, cid == _selected_compound, 15)


func _on_toggle_server_box() -> void:
	_server_box.visible = not _server_box.visible
	_server_toggle_btn.text = ("▾ " if _server_box.visible else "▸ ") + "Сервер релея (для локального теста / Render)"


func _on_server_url_changed(new_url: String) -> void:
	GameState.multiplayer_server_url = new_url.strip_edges()
	SaveManager.save_settings()


func _set_server_preset(url: String) -> void:
	_server_edit.text = url
	GameState.multiplayer_server_url = url
	SaveManager.save_settings()


func _on_create_room_pressed() -> void:
	_error_label.text = ""
	var nick := _nick_edit.text.strip_edges()
	if nick == "":
		nick = GameState.player_name
	NetworkManager.create_room(nick, _selected_team_id, _selected_compound, _server_edit.text)


func _on_join_room_pressed() -> void:
	_error_label.text = ""
	var code := _code_edit.text.strip_edges().to_upper()
	if code.length() < 4:
		_error_label.text = "Введите 4-значный код комнаты."
		return
	var nick := _nick_edit.text.strip_edges()
	if nick == "":
		nick = GameState.player_name
	NetworkManager.join_room(code, nick, _selected_team_id, _selected_compound, _server_edit.text)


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

	_room_code_lbl.text = "КОД КОМНАТЫ: %s" % NetworkManager.room_code
	var players_list := NetworkManager.players_ordered
	var all_guests_ready := true
	for i: int in range(6):
		var r: Dictionary = _slot_rows[i]
		var slot_lbl: Label = r["slot"]
		var bar: ColorRect = r["bar"]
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
			var cols: Dictionary = td.get("colors", {})
			var p_col := Color.from_string(str(cols.get("primary", "#38BDF8")), Color.CYAN)
			var comp := str(p.get("compound", "medium"))

			slot_lbl.text = "P%d %s" % [i + 1, "ХОСТ" if is_p_host else ""]
			slot_lbl.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT if is_p_host else GenshinTheme.TEXT_LIGHT)
			bar.color = p_col
			name_lbl.text = str(p.get("name", "Пилот")) + (" (Вы)" if is_me else "")
			name_lbl.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT if is_me else GenshinTheme.TEXT_LIGHT)
			team_lbl.text = str(td.get("name", ""))
			team_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
			comp_lbl.text = TireSystem.get_compound_letter(comp)
			comp_lbl.add_theme_color_override("font_color", TireSystem.get_compound_color(comp))
			var p_ms := NetworkManager.my_ping_ms if is_me else int(p.get("ping_ms", 0))
			ping_lbl.text = "%dms" % p_ms if p_ms > 0 else "--"
			ready_lbl.text = "ХОСТ" if is_p_host else ("ГОТОВ" if p_ready else "ЖДЁТ")
			ready_lbl.add_theme_color_override("font_color", Color("#22C55E") if (p_ready or is_p_host) else Color("#FACC15"))
		else:
			slot_lbl.text = "P%d" % (i + 1)
			slot_lbl.add_theme_color_override("font_color", Color("#64748B"))
			bar.color = Color("#334155")
			name_lbl.text = "Свободно"
			name_lbl.add_theme_color_override("font_color", Color("#64748B"))
			team_lbl.text = "Место займёт ИИ-бот"
			team_lbl.add_theme_color_override("font_color", Color("#475569"))
			comp_lbl.text = "-"
			comp_lbl.add_theme_color_override("font_color", Color("#475569"))
			ping_lbl.text = ""
			ready_lbl.text = "БОТ"
			ready_lbl.add_theme_color_override("font_color", Color("#64748B"))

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

	_track_opt.disabled = not NetworkManager.is_host
	for l_cnt: int in _lap_buttons.keys():
		var lb := _lap_buttons[l_cnt] as Button
		lb.disabled = not NetworkManager.is_host
		GenshinTheme.style_button(lb, l_cnt == cur_laps, 15)
	for wid: String in _weather_buttons.keys():
		var wb := _weather_buttons[wid] as Button
		wb.disabled = not NetworkManager.is_host
		GenshinTheme.style_button(wb, wid == cur_weather, 15)
	for did: String in _diff_buttons.keys():
		var db := _diff_buttons[did] as Button
		db.disabled = not NetworkManager.is_host
		GenshinTheme.style_button(db, did == cur_diff, 14)

	_ready_btn.visible = not NetworkManager.is_host
	_ready_btn.text = "ОТМЕНИТЬ ГОТОВНОСТЬ" if NetworkManager.my_ready else "ГОТОВ К СТАРТУ"
	GenshinTheme.style_button(_ready_btn, NetworkManager.my_ready, 18)

	_start_btn.visible = NetworkManager.is_host
	_start_btn.disabled = not all_guests_ready
	_start_btn.text = "СТАРТ ГРАН-ПРИ!" if all_guests_ready else "ЖДЁМ ГОТОВНОСТИ ИГРОКОВ..."
