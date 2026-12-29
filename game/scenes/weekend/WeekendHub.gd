extends Control
## Предгоночный хаб уик-энда в стиле Modern Anime Glass-Tech.

const TIRE_META: Dictionary = {
	"soft": {"label": "SOFT", "hint": "Темп", "color": TRCTheme.TIRE_SOFT},
	"medium": {"label": "MEDIUM", "hint": "Баланс", "color": TRCTheme.TIRE_MEDIUM},
	"hard": {"label": "HARD", "hint": "Ресурс", "color": TRCTheme.TIRE_HARD},
	"inter": {"label": "INTER", "hint": "Дождь", "color": TRCTheme.TIRE_INTER},
}

const UPGRADE_ITEMS: Array = [
	["speed", "Скорость двигателя"],
	["downforce", "Прижимная сила"],
	["tire_wear", "Бережливость к шинам"],
	["ers_capacity", "Ёмкость батареи ERS"],
]

var _round_info: Dictionary = {}
var _team: Dictionary = {}
var _weather_mode: String = "dry"

var _upgrades_nav_btn: Button = null
var _stepper_row: HBoxContainer = null
var _phase_box: VBoxContainer = null

var _start_compound: String = "medium"
var _pit_compound: String = "hard"

var _upgrades_overlay: Control = null
var _standings_overlay: Control = null
var _upg_pts_lbl: Label = null
var _upg_rows: Dictionary = {}


func _ready() -> void:
	_round_info = SeasonManager.get_round_info(SeasonManager.current_round)
	_team = GameState.get_team(GameState.selected_team_id)
	_weather_mode = _resolve_weather_mode()
	_build_ui()
	_refresh_all()
	AudioManager.play_music("res://assets/audio/music/vn_paddock.ogg")


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if _upgrades_overlay != null:
		if SceneRouter.menu_nav != null:
			SceneRouter.menu_nav.unregister_scope(_upgrades_overlay)
		_upgrades_overlay.queue_free()
		_upgrades_overlay = null
		_upg_rows.clear()
		_upg_pts_lbl = null
		get_viewport().set_input_as_handled()
	elif _standings_overlay != null:
		if SceneRouter.menu_nav != null:
			SceneRouter.menu_nav.unregister_scope(_standings_overlay)
		_standings_overlay.queue_free()
		_standings_overlay = null
		get_viewport().set_input_as_handled()


func _resolve_weather_mode() -> String:
	var mode: String = str(_round_info.get("weather_mode", "dry"))
	var track_id: String = str(_round_info.get("track_id", "mondstadt"))
	if track_id == SeasonManager.random_rain_track_id and mode == "dry":
		mode = "random_rain"
	return mode


func _build_ui() -> void:
	var track_id: String = str(_round_info.get("track_id", "mondstadt"))
	var track_bg: String = "res://assets/2d/backgrounds/track_%s.png" % track_id
	var bg_path: String = track_bg if AssetResolver.load_texture_or_null(track_bg) != null else "res://assets/2d/backgrounds/garage_pitwall.png"
	TRCTheme.create_backdrop(self, bg_path, "")

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 52)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_right", 52)
	margin.add_theme_constant_override("margin_bottom", 38)
	add_child(margin)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 22)
	margin.add_child(outer)

	# 1. Верхняя стеклянная панель навигации
	var top_panel := PanelContainer.new()
	top_panel.add_theme_stylebox_override("panel", TRCTheme.make_paddock_panel(false, 6))
	outer.add_child(top_panel)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	top_panel.add_child(top_bar)

	var left_info := HBoxContainer.new()
	left_info.add_theme_constant_override("separation", 12)
	left_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(left_info)

	var round_pill := TRCTheme.make_badge(
		"ЭТАП %d / %d" % [SeasonManager.current_round + 1, SeasonManager.calendar.size()],
		TRCTheme.GOLD_BRIGHT,
		Color(0.11, 0.16, 0.28, 0.85),
		TRCTheme.GOLD_DEEP,
		"flag",
		13
	)
	left_info.add_child(round_pill)

	var title_lbl := Label.new()
	title_lbl.text = str(_round_info.get("title", "Гран-при"))
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 22)
	title_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(title_lbl, TRCTheme.font_paddock_display())
	left_info.add_child(title_lbl)

	var w_info: Dictionary = _get_weather_badge_info()
	var w_col := w_info["color"] as Color
	var weather_pill := TRCTheme.make_badge(
		str(w_info["short"]),
		w_col,
		Color(0.08, 0.12, 0.21, 0.80),
		Color(w_col.r, w_col.g, w_col.b, 0.45),
		str(w_info["icon"]),
		13
	)
	left_info.add_child(weather_pill)

	_upgrades_nav_btn = _add_top_btn(top_bar, "Улучшения", "wrench", _open_upgrades, 150)
	if OS.is_debug_build():
		_add_top_btn(top_bar, "Симуляция", "sparkles", func() -> void:
			var sm_script: GDScript = load("res://scripts/ui/StorySimulatorModal.gd")
			add_child(sm_script.new(func() -> void: _refresh_all()))
		, 132)
	_add_top_btn(top_bar, "Таблица", "trophy", _open_standings, 122)
	_add_top_btn(top_bar, "Сейв", "save", func() -> void: add_child(SaveLoadModal.new("save")), 106)
	_add_top_btn(top_bar, "Настройки", "settings", func() -> void: add_child(SettingsModal.new()), 132)
	_add_top_btn(top_bar, "Меню", "log-out", func() -> void:
		SaveManager.save_profile()
		SceneRouter.go_to_main_menu()
	, 108)

	# 2. Стеклянный степпер уик-энда
	var stepper_center := CenterContainer.new()
	outer.add_child(stepper_center)

	var stepper_panel := PanelContainer.new()
	stepper_panel.custom_minimum_size = Vector2(780, 0)
	stepper_panel.add_theme_stylebox_override("panel", TRCTheme.make_paddock_panel(false, 6))
	stepper_center.add_child(stepper_panel)

	_stepper_row = HBoxContainer.new()
	_stepper_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stepper_row.add_theme_constant_override("separation", 10)
	stepper_panel.add_child(_stepper_row)

	# 3. Центральная стеклянная карточка шага
	var center_wrap := CenterContainer.new()
	center_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(center_wrap)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(800, 0)
	var card_sb := TRCTheme.make_paddock_panel(false, 6)
	card_sb.content_margin_left = 34
	card_sb.content_margin_right = 34
	card_sb.content_margin_top = 26
	card_sb.content_margin_bottom = 28
	card.add_theme_stylebox_override("panel", card_sb)
	center_wrap.add_child(card)

	_phase_box = VBoxContainer.new()
	_phase_box.add_theme_constant_override("separation", 16)
	card.add_child(_phase_box)

	TRCTheme.animate_panel_enter(card)


func _add_top_btn(parent: Control, text: String, icon_name: String, cb: Callable, min_w: int = 110) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(min_w, 40)
	TRCTheme.style_button(btn, "secondary", 14, icon_name)
	btn.pressed.connect(cb)
	parent.add_child(btn)
	return btn


func _get_weather_badge_info() -> Dictionary:
	if _weather_mode == "planned_rain":
		return {"short": "Дождь по прогнозу", "icon": "cloud-rain", "detail": "Во второй половине гонки пойдёт дождь — приготовь шины Inter.", "color": TRCTheme.GOLD_BRIGHT}
	if _weather_mode == "random_rain":
		return {"short": "Возможен ливень", "icon": "cloud-rain", "detail": "Синоптики не исключают внезапный ливень по ходу дистанции.", "color": TRCTheme.GOLD_BRIGHT}
	if _weather_mode == "fake_shamachurl":
		return {"short": "Радар 90% (Шамачурлы)", "icon": "zap", "detail": "Радар кричит про грозу из-за шамачурлов — верить ли прогнозу?", "color": TRCTheme.GOLD_BRIGHT}
	return {"short": "Сухо и ясно", "icon": "sun", "detail": "Трасса сухая, осадков на дистанцию не ожидается.", "color": TRCTheme.FLAG_GREEN}


func _refresh_all() -> void:
	_refresh_top_upgrades_btn()
	_refresh_stepper()
	_refresh_phase_card()


func _has_available_upgrades() -> bool:
	if GameState.development_points <= 0:
		return false
	for u_pair: Array in UPGRADE_ITEMS:
		if int(GameState.car_upgrades.get(str(u_pair[0]), 0)) < 5:
			return true
	return false


func _are_all_upgrades_maxed() -> bool:
	for u_pair: Array in UPGRADE_ITEMS:
		if int(GameState.car_upgrades.get(str(u_pair[0]), 0)) < 5:
			return false
	return true


func _refresh_top_upgrades_btn() -> void:
	if _upgrades_nav_btn == null:
		return
	if _has_available_upgrades():
		_upgrades_nav_btn.text = "Улучшения (+%d)" % GameState.development_points
		TRCTheme.style_button(_upgrades_nav_btn, "primary", 14, "wrench")
	elif _are_all_upgrades_maxed():
		_upgrades_nav_btn.text = "Улучшения (MAX)"
		TRCTheme.style_button(_upgrades_nav_btn, "secondary", 14, "wrench")
	else:
		_upgrades_nav_btn.text = "Улучшения"
		TRCTheme.style_button(_upgrades_nav_btn, "secondary", 14, "wrench")


func _refresh_stepper() -> void:
	for ch: Node in _stepper_row.get_children():
		ch.queue_free()

	var step1_done: bool = SeasonManager.practice_done
	var step2_done: bool = SeasonManager.q1_done and SeasonManager.q2_done
	var step1_active: bool = not step1_done
	var step2_active: bool = step1_done and not step2_done
	var step3_active: bool = step1_done and step2_done

	var s1_txt: String = "Практика"
	var s2_txt: String = "Квала"
	if step2_done:
		s2_txt = "Старт P%d" % SeasonManager.player_grid_pos
	elif SeasonManager.q1_done and not SeasonManager.q2_done:
		s2_txt = "Квала Q2"
	elif step2_active:
		s2_txt = "Квала Q1"
	var s3_txt: String = "Старт гонки"

	_stepper_row.add_child(_make_step_pill("1", s1_txt, step1_active, step1_done))
	_stepper_row.add_child(_make_step_connector(step1_done))
	_stepper_row.add_child(_make_step_pill("2", s2_txt, step2_active, step2_done))
	_stepper_row.add_child(_make_step_connector(step2_done))
	_stepper_row.add_child(_make_step_pill("3", s3_txt, step3_active, false))


func _make_step_pill(num: String, text: String, active: bool, done: bool) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(999)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	if active:
		sb.bg_color = Color(0.09, 0.25, 0.44, 0.85)
		sb.border_color = TRCTheme.GOLD_BRIGHT
		sb.set_border_width_all(2)
	elif done:
		sb.bg_color = Color(0.07, 0.22, 0.16, 0.80)
		sb.border_color = TRCTheme.FLAG_GREEN
		sb.set_border_width_all(1)
	else:
		sb.bg_color = Color(0.08, 0.11, 0.19, 0.60)
		sb.border_color = TRCTheme.GOLD_HAIRLINE
		sb.set_border_width_all(1)
	pc.add_theme_stylebox_override("panel", sb)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	pc.add_child(hbox)

	if done:
		var ic := TRCTheme.make_icon_rect("check", 15, TRCTheme.FLAG_GREEN)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hbox.add_child(ic)
	else:
		var num_lbl := Label.new()
		num_lbl.text = num
		num_lbl.add_theme_font_size_override("font_size", 14)
		num_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT if active else TRCTheme.TEXT_MUTED)
		TRCTheme.apply_font(num_lbl, TRCTheme.font_mono_bold())
		hbox.add_child(num_lbl)

	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", TRCTheme.TEXT if active else (TRCTheme.FLAG_GREEN if done else TRCTheme.TEXT_MUTED))
	TRCTheme.apply_font(lbl, TRCTheme.font_ui_semibold() if active else TRCTheme.font_ui())
	hbox.add_child(lbl)
	return pc


func _make_step_connector(lit: bool) -> CenterContainer:
	var cc := CenterContainer.new()
	cc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(56, 2)
	line.color = TRCTheme.GOLD_BRIGHT if lit else TRCTheme.GOLD_HAIRLINE
	cc.add_child(line)
	return cc


func _refresh_phase_card() -> void:
	for ch: Node in _phase_box.get_children():
		ch.queue_free()

	_add_team_meta_bar()

	if not SeasonManager.practice_done:
		_build_practice_card()
	elif not SeasonManager.q1_done:
		_build_q1_card()
	elif not SeasonManager.q2_done:
		_build_q2_card()
	else:
		_build_strategy_card()
	if _upgrades_overlay == null and _standings_overlay == null and SceneRouter.menu_nav != null:
		SceneRouter.menu_nav.focus_default_deferred(_phase_box)


func _add_team_meta_bar() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_phase_box.add_child(row)

	var tid := str(_team.get("id", GameState.selected_team_id))
	var logo_tex := TRCTheme.get_team_logo(tid)
	if logo_tex != null:
		var logo := TRCTheme.make_team_logo_rect(tid, 30)
		logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(logo)
	else:
		var colors: Dictionary = _team.get("colors", {})
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(10, 10)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.color = Color(str(colors.get("primary", "#22C7F0")))
		row.add_child(dot)

	var team_lbl := Label.new()
	team_lbl.text = "%s  |  %s" % [str(_team.get("name", "Команда")), GameState.player_name]
	team_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	team_lbl.add_theme_font_size_override("font_size", 14)
	team_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	row.add_child(team_lbl)

	if GameState.chocolate_debt > 0:
		var choc := TRCTheme.make_badge(
			"Долг: %d шок." % GameState.chocolate_debt,
			TRCTheme.GOLD_BRIGHT,
			Color(0.20, 0.15, 0.08, 0.85),
			TRCTheme.GOLD_DEEP,
			"trophy",
			12
		)
		row.add_child(choc)


func _add_card_title(title_txt: String, sub_txt: String, right_badge: PanelContainer = null) -> void:
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	_phase_box.add_child(hdr)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	hdr.add_child(col)

	var t := Label.new()
	t.text = title_txt
	t.add_theme_font_size_override("font_size", 28)
	t.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(t, TRCTheme.font_paddock_display())
	col.add_child(t)

	var s := Label.new()
	s.text = sub_txt
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.add_theme_font_size_override("font_size", 15)
	s.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	col.add_child(s)

	if right_badge != null:
		hdr.add_child(right_badge)

	_phase_box.add_child(TRCTheme.make_divider())


func _build_practice_card() -> void:
	_add_card_title("Свободная практика", "Бесконечное число кругов и бесплатный перезапуск. В зачёт идёт твой лучший круг!")

	var targets: Dictionary = SeasonManager.get_practice_targets()
	var medals := HBoxContainer.new()
	medals.add_theme_constant_override("separation", 14)
	_phase_box.add_child(medals)

	medals.add_child(_make_medal_tile("ЗОЛОТО", "<= %.1fс" % float(targets["gold"]), "+3 очка", TRCTheme.GOLD_BRIGHT))
	medals.add_child(_make_medal_tile("СЕРЕБРО", "<= %.1fс" % float(targets["silver"]), "+2 очка", TRCTheme.LUNAR))
	medals.add_child(_make_medal_tile("БРОНЗА", "Финиш круга", "+1 очко", TRCTheme.SAND))

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 14)
	_phase_box.add_child(btn_row)

	var drive_btn := Button.new()
	drive_btn.text = "Выехать на практику (∞ кругов)"
	drive_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drive_btn.custom_minimum_size = Vector2(0, 54)
	TRCTheme.style_button(drive_btn, "primary", 18, "play")
	drive_btn.pressed.connect(func() -> void:
		var cfg: RaceConfig = SeasonManager.build_race_config(str(_round_info["track_id"]), "practice", 0)
		SceneRouter.start_race(cfg)
	)
	btn_row.add_child(drive_btn)

	var sim_btn := Button.new()
	sim_btn.text = "Пропустить (+2 очка)"
	sim_btn.custom_minimum_size = Vector2(240, 54)
	TRCTheme.style_button(sim_btn, "secondary", 16, "chevron-right")
	sim_btn.pressed.connect(func() -> void:
		SeasonManager.simulate_practice()
		_refresh_all()
	)
	btn_row.add_child(sim_btn)


func _make_medal_tile(tier: String, goal: String, reward: String, accent: Color) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var psb := TRCTheme.make_paddock_panel(false, 6)
	psb.border_color = Color(accent.r, accent.g, accent.b, 0.55)
	pc.add_theme_stylebox_override("panel", psb)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	pc.add_child(vb)

	var t := Label.new()
	t.text = tier
	t.add_theme_font_size_override("font_size", 13)
	t.add_theme_color_override("font_color", accent)
	TRCTheme.apply_font(t, TRCTheme.font_ui_bold())
	vb.add_child(t)

	var g := Label.new()
	g.text = goal
	g.add_theme_font_size_override("font_size", 21)
	g.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(g, TRCTheme.font_mono_bold())
	vb.add_child(g)

	var r := Label.new()
	r.text = reward
	r.add_theme_font_size_override("font_size", 14)
	r.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	vb.add_child(r)
	return pc


func _build_q1_card() -> void:
	_add_card_title("Квалификация • Q1", "10 болидов сражаются за выход в финал Q2. На болид автоматически ставятся шины Soft.")

	var info_row := HBoxContainer.new()
	info_row.add_theme_constant_override("separation", 14)
	_phase_box.add_child(info_row)
	info_row.add_child(_make_info_tile("ФОРМАТ", "1 быстрый круг с хода"))
	info_row.add_child(_make_info_tile("ЦЕЛЬ", "Войти в Топ-6"))

	if _has_available_upgrades():
		var hint_row := HBoxContainer.new()
		hint_row.name = "UpgradeHintRow"
		hint_row.add_theme_constant_override("separation", 8)
		_phase_box.add_child(hint_row)
		var ic := TRCTheme.make_icon_rect("wrench", 16, TRCTheme.GOLD_BRIGHT)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hint_row.add_child(ic)
		var hint := Label.new()
		hint.name = "UpgradeHintLabel"
		hint.text = "Доступно %d оч. развития — можно улучшить болид в меню «Улучшения»." % GameState.development_points
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.add_theme_font_size_override("font_size", 14)
		hint.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
		hint_row.add_child(hint)

	var go_btn := Button.new()
	go_btn.text = "Выехать на Q1"
	go_btn.custom_minimum_size = Vector2(0, 56)
	TRCTheme.style_button(go_btn, "primary", 19, "play")
	go_btn.pressed.connect(func() -> void:
		var cfg: RaceConfig = SeasonManager.build_race_config(str(_round_info["track_id"]), "q1", 1)
		SceneRouter.start_race(cfg)
	)
	_phase_box.add_child(go_btn)


func _build_q2_card() -> void:
	var pos_pill := TRCTheme.make_badge(
		"Сейчас P%d" % SeasonManager.player_grid_pos,
		TRCTheme.GOLD_BRIGHT,
		Color(0.08, 0.18, 0.30, 0.88),
		TRCTheme.GOLD_BRIGHT,
		"crown",
		14
	)
	_add_card_title("Финал квалификации • Q2", "Ты прошла в Топ-6! Разыграй поул-позицию перед гонкой. На болид автоматически ставятся шины Soft.", pos_pill)

	var info_row := HBoxContainer.new()
	info_row.add_theme_constant_override("separation", 14)
	_phase_box.add_child(info_row)
	info_row.add_child(_make_info_tile("УЧАСТНИКИ", "6 быстрейших болидов"))
	info_row.add_child(_make_info_tile("СТАВКА", "Стартовая решётка P1–P6"))

	var go_btn := Button.new()
	go_btn.text = "Выехать на Q2 за поул"
	go_btn.custom_minimum_size = Vector2(0, 56)
	TRCTheme.style_button(go_btn, "primary", 19, "play")
	go_btn.pressed.connect(func() -> void:
		var cfg: RaceConfig = SeasonManager.build_race_config(str(_round_info["track_id"]), "q2", 1)
		SceneRouter.start_race(cfg)
	)
	_phase_box.add_child(go_btn)


func _make_info_tile(caption: String, value: String) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", TRCTheme.make_paddock_panel(false, 6))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	pc.add_child(vb)

	var c := Label.new()
	c.text = caption
	c.add_theme_font_size_override("font_size", 12)
	c.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	TRCTheme.apply_font(c, TRCTheme.font_ui_bold())
	vb.add_child(c)

	var v := Label.new()
	v.text = value
	v.add_theme_font_size_override("font_size", 18)
	v.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(v, TRCTheme.font_ui_semibold())
	vb.add_child(v)
	return pc


func _build_strategy_card() -> void:
	var grid_pill := TRCTheme.make_badge(
		"Старт: P%d" % SeasonManager.player_grid_pos,
		TRCTheme.GOLD_BRIGHT,
		Color(0.14, 0.17, 0.28, 0.90),
		TRCTheme.GOLD,
		"flag",
		14
	)
	_add_card_title("Выбор стратегии", "Подбери стартовый комплект и шины на пит-стоп.", grid_pill)

	var w_info: Dictionary = _get_weather_badge_info()
	var w_lbl := Label.new()
	w_lbl.text = str(w_info["detail"])
	w_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	w_lbl.add_theme_font_size_override("font_size", 15)
	w_lbl.add_theme_color_override("font_color", w_info["color"] as Color)
	_phase_box.add_child(w_lbl)

	_phase_box.add_child(_make_tire_selector_row("Старт:", ["soft", "medium", "hard"], _start_compound, func(c: String) -> void:
		_start_compound = c
		_refresh_phase_card()
	))

	var race_laps := SeasonManager.get_track_default_laps(str(_round_info["track_id"]))
	var planned_pit := maxi(2, race_laps / 2)

	_phase_box.add_child(_make_tire_selector_row("Пит-стоп (%d кр.):" % planned_pit, ["soft", "medium", "hard", "inter"], _pit_compound, func(c: String) -> void:
		_pit_compound = c
		_refresh_phase_card()
	))

	var race_btn := Button.new()
	race_btn.text = "На старт гонки (%d кругов)" % race_laps
	race_btn.custom_minimum_size = Vector2(0, 58)
	TRCTheme.style_button(race_btn, "primary", 19, "play")
	race_btn.pressed.connect(func() -> void:
		var cfg: RaceConfig = SeasonManager.build_race_config(str(_round_info["track_id"]), "race", race_laps)
		cfg.player_strategy = {
			"start_compound": _start_compound,
			"planned_pit_lap": planned_pit,
			"next_compound": _pit_compound,
		}
		SeasonManager.weekend_phase = "race"
		SaveManager.save_profile()
		SceneRouter.start_race(cfg)
	)
	_phase_box.add_child(race_btn)


func _make_tire_selector_row(label_txt: String, compounds: Array, selected: String, on_pick: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)

	var lbl := Label.new()
	lbl.text = label_txt
	lbl.custom_minimum_size = Vector2(168, 0)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
	row.add_child(lbl)

	for comp: String in compounds:
		var meta: Dictionary = TIRE_META[comp]
		var col: Color = meta["color"] as Color
		var is_sel: bool = (comp == selected)

		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 52)
		btn.text = "%s\n%s" % [str(meta["label"]), str(meta["hint"])]
		TRCTheme.apply_font(btn, TRCTheme.font_ui_semibold())

		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(col.r, col.g, col.b, 0.22 if is_sel else 0.08)
		sb.border_color = col if is_sel else TRCTheme.GOLD_HAIRLINE
		sb.set_border_width_all(2 if is_sel else 1)
		sb.set_corner_radius_all(12)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6

		var hover := sb.duplicate() as StyleBoxFlat
		hover.bg_color = Color(col.r, col.g, col.b, 0.30)
		hover.border_color = col

		btn.add_theme_font_size_override("font_size", 14)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", hover)
		btn.add_theme_stylebox_override("pressed", hover)
		btn.add_theme_color_override("font_color", col if is_sel else TRCTheme.TEXT)
		btn.add_theme_color_override("font_hover_color", col)
		btn.pressed.connect(func() -> void: on_pick.call(comp))
		row.add_child(btn)

	return row


func _open_upgrades() -> void:
	if _upgrades_overlay != null:
		return
	_upgrades_overlay = Control.new()
	_upgrades_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_upgrades_overlay)

	TRCTheme.create_modal_backdrop(_upgrades_overlay, 0.62)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_upgrades_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(680, 450)
	panel.add_theme_stylebox_override("panel", TRCTheme.make_paddock_panel(false, 6))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	vbox.add_child(hrow)

	var hic := TRCTheme.make_icon_rect("wrench", 22, TRCTheme.GOLD_BRIGHT)
	hic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(hic)

	var hdr := Label.new()
	hdr.text = "УЛУЧШЕНИЯ БОЛИДА"
	hdr.add_theme_font_size_override("font_size", 24)
	hdr.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(hdr, TRCTheme.font_paddock_display())
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hrow.add_child(hdr)

	_upg_pts_lbl = Label.new()
	_upg_pts_lbl.add_theme_font_size_override("font_size", 15)
	_upg_pts_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(_upg_pts_lbl, TRCTheme.font_mono_bold())
	hrow.add_child(_upg_pts_lbl)

	vbox.add_child(TRCTheme.make_divider())

	_upg_rows.clear()
	for u_pair: Array in UPGRADE_ITEMS:
		var ukey: String = str(u_pair[0])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		vbox.add_child(row)

		var ulbl := Label.new()
		ulbl.text = str(u_pair[1])
		ulbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ulbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ulbl.add_theme_font_size_override("font_size", 16)
		ulbl.add_theme_color_override("font_color", TRCTheme.TEXT)
		row.add_child(ulbl)

		var seg_box := HBoxContainer.new()
		seg_box.add_theme_constant_override("separation", 6)
		seg_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(seg_box)

		var segs: Array[ColorRect] = []
		for _i: int in range(5):
			var seg := ColorRect.new()
			seg.custom_minimum_size = Vector2(30, 12)
			seg_box.add_child(seg)
			segs.append(seg)

		var up_btn := Button.new()
		up_btn.text = "+1"
		up_btn.custom_minimum_size = Vector2(64, 40)
		TRCTheme.style_button(up_btn, "primary", 16)
		up_btn.pressed.connect(func() -> void: _buy_upgrade(ukey))
		row.add_child(up_btn)

		_upg_rows[ukey] = {"segs": segs, "btn": up_btn}

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	var close_btn := Button.new()
	close_btn.text = "Готово"
	close_btn.custom_minimum_size = Vector2(0, 48)
	TRCTheme.style_button(close_btn, "primary", 17, "check")
	close_btn.pressed.connect(func() -> void:
		if SceneRouter.menu_nav != null:
			SceneRouter.menu_nav.unregister_scope(_upgrades_overlay)
		_upgrades_overlay.queue_free()
		_upgrades_overlay = null
		_upg_rows.clear()
		_upg_pts_lbl = null
	)
	vbox.add_child(close_btn)

	_refresh_upgrades_modal()
	if SceneRouter.menu_nav != null:
		SceneRouter.menu_nav.register_scope(_upgrades_overlay)
	TRCTheme.animate_panel_enter(panel)


func _refresh_upgrades_modal() -> void:
	if _upg_pts_lbl != null:
		if _are_all_upgrades_maxed():
			_upg_pts_lbl.text = "Максимум (5/5) • Очки: %d" % GameState.development_points
		else:
			_upg_pts_lbl.text = "Очки: %d" % GameState.development_points
	for ukey: String in _upg_rows.keys():
		var row: Dictionary = _upg_rows[ukey]
		var lvl: int = int(GameState.car_upgrades.get(ukey, 0))
		var segs: Array = row["segs"]
		for i: int in range(segs.size()):
			var seg: ColorRect = segs[i] as ColorRect
			seg.color = TRCTheme.GOLD_BRIGHT if i < lvl else Color(1.0, 1.0, 1.0, 0.14)
		(row["btn"] as Button).disabled = (GameState.development_points <= 0 or lvl >= 5)


func _buy_upgrade(ukey: String) -> void:
	var lvl: int = int(GameState.car_upgrades.get(ukey, 0))
	if GameState.development_points <= 0 or lvl >= 5:
		return
	GameState.development_points -= 1
	GameState.car_upgrades[ukey] = lvl + 1
	SaveManager.save_profile()
	_refresh_upgrades_modal()
	_refresh_top_upgrades_btn()
	if SeasonManager.practice_done and not SeasonManager.q1_done:
		_refresh_phase_card()


func _open_standings() -> void:
	if _standings_overlay != null:
		return
	_standings_overlay = Control.new()
	_standings_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_standings_overlay)

	TRCTheme.create_modal_backdrop(_standings_overlay, 0.64)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_standings_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(740, 560)
	panel.add_theme_stylebox_override("panel", TRCTheme.make_paddock_panel(false, 6))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	vbox.add_child(hrow)

	var tic := TRCTheme.make_icon_rect("trophy", 22, TRCTheme.GOLD_BRIGHT)
	tic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(tic)

	var hdr := Label.new()
	hdr.text = "КУБОК КОНСТРУКТОРОВ"
	hdr.add_theme_font_size_override("font_size", 24)
	hdr.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(hdr, TRCTheme.font_paddock_display())
	hrow.add_child(hdr)

	vbox.add_child(TRCTheme.make_divider())

	var teams := GameState.get_all_teams().duplicate()
	teams.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa := int(SeasonManager.constructor_points.get(str(a["id"]), 0))
		var pb := int(SeasonManager.constructor_points.get(str(b["id"]), 0))
		return pa > pb
	)
	for i: int in range(teams.size()):
		var td: Dictionary = teams[i]
		var tid: String = str(td["id"])
		var pts: int = int(SeasonManager.constructor_points.get(tid, 0))
		var tcols: Dictionary = td.get("colors", {})
		var is_player: bool = (tid == GameState.selected_team_id)

		var row_card := PanelContainer.new()
		var rsb := TRCTheme.make_paddock_panel(false, 6)
		rsb.border_color = TRCTheme.GOLD_BRIGHT if is_player else TRCTheme.GOLD_HAIRLINE
		rsb.content_margin_left = 14
		rsb.content_margin_right = 14
		rsb.content_margin_top = 8
		rsb.content_margin_bottom = 8
		row_card.add_theme_stylebox_override("panel", rsb)
		vbox.add_child(row_card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row_card.add_child(row)

		var pos_lbl := Label.new()
		pos_lbl.text = "%d." % (i + 1)
		pos_lbl.custom_minimum_size = Vector2(30, 0)
		pos_lbl.add_theme_font_size_override("font_size", 16)
		pos_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT if is_player else TRCTheme.TEXT_MUTED)
		TRCTheme.apply_font(pos_lbl, TRCTheme.font_mono_bold())
		row.add_child(pos_lbl)

		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(6, 20)
		bar.color = Color(str(tcols.get("primary", "#22C7F0")))
		row.add_child(bar)

		if TRCTheme.get_team_logo(tid) != null:
			var s_logo := TRCTheme.make_team_logo_rect(tid, 24)
			s_logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(s_logo)

		var name_lbl := Label.new()
		name_lbl.text = "%s (%s)" % [str(td["name"]), str(td["nation"])]
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 16)
		name_lbl.add_theme_color_override("font_color", TRCTheme.TEXT if is_player else TRCTheme.TEXT)
		row.add_child(name_lbl)

		var pts_lbl := Label.new()
		pts_lbl.text = "%d оч." % pts
		pts_lbl.add_theme_font_size_override("font_size", 16)
		pts_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT if is_player else TRCTheme.GOLD_BRIGHT)
		TRCTheme.apply_font(pts_lbl, TRCTheme.font_mono_bold())
		row.add_child(pts_lbl)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.custom_minimum_size = Vector2(0, 46)
	TRCTheme.style_button(close_btn, "primary", 17, "x")
	close_btn.pressed.connect(func() -> void:
		if SceneRouter.menu_nav != null:
			SceneRouter.menu_nav.unregister_scope(_standings_overlay)
		_standings_overlay.queue_free()
		_standings_overlay = null
	)
	vbox.add_child(close_btn)
	if SceneRouter.menu_nav != null:
		SceneRouter.menu_nav.register_scope(_standings_overlay)
	TRCTheme.animate_panel_enter(panel)
