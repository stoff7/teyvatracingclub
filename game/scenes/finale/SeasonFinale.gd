extends Node3D
## Финальный экран чемпионата в стиле Modern Anime Glass-Tech: 3D-подиум, таблицы и Чек FIA.

var _content_row: HBoxContainer
var _toggle_ui_btn: Button
var _copy_btn: Button
var _cutscene: RaceCutsceneDirector
var _ui_hidden: bool = false


func _ready() -> void:
	_build_3d_stage()
	_build_ui()
	AudioManager.play_music("res://assets/audio/music/podium_fanfare.ogg")


func _build_3d_stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = TRCTheme.INK_900
	sky_mat.sky_horizon_color = TRCTheme.INK_700
	sky_mat.ground_horizon_color = TRCTheme.INK_900
	sky_mat.ground_bottom_color = TRCTheme.INK_900
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.02
	env.glow_enabled = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_bloom = 0.08
	env.glow_intensity = 0.40
	env.glow_hdr_threshold = 1.30

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 28.0, 0.0)
	sun.light_color = TRCTheme.GOLD_BRIGHT
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)

	GraphicsSettings.apply_to_scene(env, sun, null, null)

	_cutscene = RaceCutsceneDirector.new()
	_cutscene.name = "FinalePodiumDirector"
	add_child(_cutscene)

	var drivers := SeasonManager.get_driver_standings()
	var top3: Array[Dictionary] = []
	for i: int in range(mini(3, drivers.size())):
		top3.append(drivers[i])
	_cutscene.play_podium_top3(top3, Vector3.ZERO, "", "", null, true)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "FinaleHUD"
	layer.layer = 20
	add_child(layer)

	var root := MarginContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("margin_left", 36)
	root.add_theme_constant_override("margin_right", 36)
	root.add_theme_constant_override("margin_top", 24)
	root.add_theme_constant_override("margin_bottom", 26)
	layer.add_child(root)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 16)
	root.add_child(outer)

	# Верхний стеклянный баннер чемпионата (высокий контраст на тёмном стекле)
	var hdr_panel := PanelContainer.new()
	hdr_panel.add_theme_stylebox_override("panel", TRCTheme.make_paddock_panel(false, 6))
	TRCTheme.attach_paddock_ornament(hdr_panel)
	outer.add_child(hdr_panel)

	var hdr_row := HBoxContainer.new()
	hdr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr_row.add_theme_constant_override("separation", 16)
	hdr_panel.add_child(hdr_row)

	var p_tid := GameState.selected_team_id
	if TRCTheme.get_team_logo(p_tid) != null:
		var p_logo := TRCTheme.make_team_logo_rect(p_tid, 46)
		p_logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hdr_row.add_child(p_logo)

	var hdr_box := VBoxContainer.new()
	hdr_box.add_theme_constant_override("separation", 4)
	hdr_row.add_child(hdr_box)

	var title := Label.new()
	title.text = "Финал сезона Teyvat Racing Club"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(title, TRCTheme.font_paddock_display())
	hdr_box.add_child(title)

	var rank := SeasonManager.get_player_season_rank()
	var team := GameState.get_team(GameState.selected_team_id)
	var rank_title := _get_rank_badge(rank)
	var sub := Label.new()
	sub.text = "%s  •  Команда: %s  •  %s (P%d)" % [GameState.player_name, str(team.get("name", "")), rank_title, rank]
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 16)
	sub.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(sub, TRCTheme.font_ui_semibold())
	hdr_box.add_child(sub)

	var sky_spacer := Control.new()
	sky_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sky_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(sky_spacer)

	_content_row = HBoxContainer.new()
	_content_row.add_theme_constant_override("separation", 18)
	_content_row.custom_minimum_size = Vector2(0, 440)
	outer.add_child(_content_row)

	_content_row.add_child(_build_drivers_card())
	_content_row.add_child(_build_constructors_card())
	_content_row.add_child(_build_chocolate_receipt_card(str(team.get("name", ""))))

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 14)
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	outer.add_child(btn_row)

	_toggle_ui_btn = Button.new()
	_toggle_ui_btn.text = "Скрыть интерфейс (3D подиум)"
	_toggle_ui_btn.custom_minimum_size = Vector2(300, 48)
	TRCTheme.style_button(_toggle_ui_btn, "secondary", 15, "eye-off")
	_toggle_ui_btn.pressed.connect(_on_toggle_ui)
	btn_row.add_child(_toggle_ui_btn)

	var new_btn := Button.new()
	new_btn.text = "Новый сезон"
	new_btn.custom_minimum_size = Vector2(220, 48)
	TRCTheme.style_button(new_btn, "primary", 16, "refresh-cw")
	new_btn.pressed.connect(_on_new_season)
	btn_row.add_child(new_btn)

	var menu_btn := Button.new()
	menu_btn.text = "В главное меню"
	menu_btn.custom_minimum_size = Vector2(220, 48)
	TRCTheme.style_button(menu_btn, "secondary", 16, "log-out")
	menu_btn.pressed.connect(func() -> void:
		SaveManager.save_profile()
		SceneRouter.go_to_main_menu()
	)
	btn_row.add_child(menu_btn)
	if SceneRouter.menu_nav != null:
		SceneRouter.menu_nav.focus_default_deferred(layer, new_btn)


func _build_drivers_card() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_translucent_panel(TRCTheme.GOLD_HAIRLINE))
	TRCTheme.attach_paddock_ornament(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)

	var hdr := Label.new()
	hdr.text = "ЛИЧНЫЙ ЗАЧЁТ (ПИЛОТЫ)"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 18)
	hdr.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(hdr, TRCTheme.font_paddock_display())
	box.add_child(hdr)
	box.add_child(TRCTheme.make_divider())

	var rows := SeasonManager.get_driver_standings()
	for i: int in range(mini(10, rows.size())):
		var e: Dictionary = rows[i]
		var is_p := bool(e.get("is_player", false))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		box.add_child(row)

		var pos_l := Label.new()
		pos_l.text = "P%-2d" % (i + 1)
		pos_l.custom_minimum_size = Vector2(36, 0)
		pos_l.add_theme_font_size_override("font_size", 14)
		pos_l.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT if is_p else TRCTheme.TEXT_MUTED)
		TRCTheme.apply_font(pos_l, TRCTheme.font_mono_bold())
		row.add_child(pos_l)

		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(5, 18)
		bar.color = e.get("color", TRCTheme.TEXT) as Color
		row.add_child(bar)

		var c_tid := str(e.get("team_id", ""))
		if TRCTheme.get_team_logo(c_tid) != null:
			var c_logo := TRCTheme.make_team_logo_rect(c_tid, 22)
			c_logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(c_logo)

		var nm := Label.new()
		nm.text = "%s (%s)" % [str(e.get("name", "")), str(e.get("team_name", ""))]
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.clip_text = true
		nm.add_theme_font_size_override("font_size", 14)
		nm.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT if is_p else TRCTheme.TEXT)
		row.add_child(nm)

		var pts_l := Label.new()
		pts_l.text = "%d" % int(e.get("points", 0))
		pts_l.add_theme_font_size_override("font_size", 14)
		pts_l.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT if is_p else TRCTheme.GOLD)
		TRCTheme.apply_font(pts_l, TRCTheme.font_mono_bold())
		row.add_child(pts_l)

	return panel


func _build_constructors_card() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_translucent_panel(TRCTheme.GOLD_HAIRLINE))
	TRCTheme.attach_paddock_ornament(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	panel.add_child(box)

	var hdr := Label.new()
	hdr.text = "КУБОК КОНСТРУКТОРОВ"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 18)
	hdr.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(hdr, TRCTheme.font_paddock_display())
	box.add_child(hdr)
	box.add_child(TRCTheme.make_divider())

	var rows := SeasonManager.get_constructor_standings()
	for i: int in range(rows.size()):
		var e: Dictionary = rows[i]
		var is_p := bool(e.get("is_player", false))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		box.add_child(row)

		var pos_l := Label.new()
		pos_l.text = "%d." % (i + 1)
		pos_l.custom_minimum_size = Vector2(28, 0)
		pos_l.add_theme_font_size_override("font_size", 14)
		pos_l.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT if is_p else TRCTheme.TEXT_MUTED)
		TRCTheme.apply_font(pos_l, TRCTheme.font_mono_bold())
		row.add_child(pos_l)

		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(5, 18)
		bar.color = e.get("color", TRCTheme.TEXT) as Color
		row.add_child(bar)

		var c_tid := str(e.get("team_id", ""))
		if TRCTheme.get_team_logo(c_tid) != null:
			var c_logo := TRCTheme.make_team_logo_rect(c_tid, 22)
			c_logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(c_logo)

		var nm := Label.new()
		nm.text = str(e.get("name", ""))
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.clip_text = true
		nm.add_theme_font_size_override("font_size", 14)
		nm.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT if is_p else TRCTheme.TEXT)
		row.add_child(nm)

		var pts_l := Label.new()
		pts_l.text = "%d оч." % int(e.get("points", 0))
		pts_l.add_theme_font_size_override("font_size", 14)
		pts_l.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT if is_p else TRCTheme.GOLD)
		TRCTheme.apply_font(pts_l, TRCTheme.font_mono_bold())
		row.add_child(pts_l)

	return panel


func _build_chocolate_receipt_card(team_name: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_translucent_panel(TRCTheme.GOLD))
	TRCTheme.attach_paddock_ornament(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	var hdr := Label.new()
	hdr.text = "ЧЕК FIA НА ШОКОЛАДКИ"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 18)
	hdr.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(hdr, TRCTheme.font_paddock_display())
	box.add_child(hdr)
	box.add_child(TRCTheme.make_divider())

	var receipt_text := build_chocolate_receipt_text(
		GameState.player_name,
		team_name,
		GameState.chocolate_debt,
		GameState.chocolate_log
	)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)

	var txt := Label.new()
	txt.text = receipt_text
	txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt.add_theme_font_size_override("font_size", 13)
	txt.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(txt, TRCTheme.font_mono())
	scroll.add_child(txt)

	_copy_btn = Button.new()
	_copy_btn.text = "Скопировать чек"
	_copy_btn.custom_minimum_size = Vector2(0, 44)
	TRCTheme.style_button(_copy_btn, "secondary", 15, "copy")
	_copy_btn.pressed.connect(func() -> void:
		if DisplayServer.get_name() != "headless":
			DisplayServer.clipboard_set(receipt_text)
		_copy_btn.text = "Чек скопирован!"
	)
	box.add_child(_copy_btn)

	return panel


static func build_chocolate_receipt_text(player_name: String, team_name: String, debt: int, log: Array) -> String:
	var lines: Array[String] = [
		"ОПЕРА ХРОНИКС • СУДЕЙСКАЯ КОЛЛЕГИЯ FIA",
		"Пилот: %s (%s)" % [player_name, team_name],
		"--------------------------------",
	]
	if debt <= 0:
		lines.append("• Нарушений и апелляций: 0")
		lines.append("--------------------------------")
		lines.append("ИТОГО К ОПЛАТЕ: 0 шок.")
		lines.append("Вердикт Нёвиллета: Идеальная чистота сезона! Подарочная плитка к Новому году полагается самому пилоту от Тайного Санты.")
	else:
		var count := 0
		for item: Variant in log:
			count += 1
			lines.append("%d. %s — 1 шок." % [count, str(item)])
		while count < debt:
			count += 1
			lines.append("%d. Апелляция стюарду FIA — 1 шок." % count)
		lines.append("--------------------------------")
		lines.append("ИТОГО К ОПЛАТЕ: %d шок." % debt)
		if debt <= 3:
			lines.append("Вердикт Нёвиллета: Скромный счёт. Подлежит погашению на Новый год в отличном настроении!")
		else:
			lines.append("Вердикт Нёвиллета: Торжественный свиток длиной с пит-лейн! Фурина уже заказала шампанское к Новому году.")
	lines.append("")
	lines.append("С наступающим Новым годом! — Твой Тайный Санта")
	return "\n".join(lines)


func _make_translucent_panel(border_col: Color) -> StyleBoxFlat:
	var sb := TRCTheme.make_paddock_panel(false, 6)
	sb.border_color = border_col
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	return sb


func _get_rank_badge(rank: int) -> String:
	if rank == 1:
		return "Чемпион Тейвата"
	if rank <= 3:
		return "Сенсация подиума"
	if rank <= 6:
		return "Звезда паддока"
	return "Королева хаоса"


func _on_toggle_ui() -> void:
	_ui_hidden = not _ui_hidden
	_content_row.visible = not _ui_hidden
	_toggle_ui_btn.text = "Показать итоги и чек" if _ui_hidden else "Скрыть интерфейс (3D подиум)"
	TRCTheme.style_button(_toggle_ui_btn, "secondary", 15, "eye" if _ui_hidden else "eye-off")


func _on_new_season() -> void:
	GameState.reset_career_progress(true)
	SeasonManager.start_new_season()
	SceneRouter.go_to_vn("prologue", 0)
