extends Control
## Движок визуальной новеллы в стиле Modern Anime Glass-Tech.

var _dialogue_data: Dictionary = {}
var _current_node: String = "start"
var _step_idx: int = 0
var _steps: Array = []

var _bg_container: Control
var _portrait_slots: Dictionary = {}
var _speaker_panel: PanelContainer
var _speaker_lbl: Label
var _text_lbl: RichTextLabel
var _next_hint_lbl: Label
var _choice_box: VBoxContainer
var _auto_btn: Button

var _full_text: String = ""
var _visible_chars: float = 0.0
var _typing: bool = false
var _waiting_choice: bool = false
var _auto_mode: bool = false
var _auto_timer: float = 0.0
var _last_blip_char: int = 0
var _history: Array[Dictionary] = []
var _history_overlay: Control = null


func _ready() -> void:
	_build_ui()
	var d_id := GameState.current_vn_id if GameState.current_vn_id != "" else "prologue"
	_load_dialogue(d_id, GameState.current_vn_index)


func _build_ui() -> void:
	_bg_container = Control.new()
	_bg_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_bg_container)
	GenshinTheme.create_backdrop(_bg_container, "", "Паддок Тейвата")

	# 3 слота портретов (left, center, right)
	var portraits_layer := Control.new()
	portraits_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portraits_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(portraits_layer)

	var slot_positions: Dictionary = {
		"left": Vector2(120, 120),
		"center": Vector2(720, 100),
		"right": Vector2(1320, 120),
	}
	for s_name: String in slot_positions.keys():
		var slot := Control.new()
		slot.position = slot_positions[s_name]
		slot.size = Vector2(480, 680)
		slot.visible = false
		portraits_layer.add_child(slot)
		_portrait_slots[s_name] = slot

	# Контейнер вариантов выбора по центру
	var choice_center := CenterContainer.new()
	choice_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	choice_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(choice_center)

	_choice_box = VBoxContainer.new()
	_choice_box.add_theme_constant_override("separation", 12)
	_choice_box.visible = false
	choice_center.add_child(_choice_box)

	# Нижнее стеклянное диалоговое окно
	var dlg_anchor := Control.new()
	dlg_anchor.anchor_left = 0.08
	dlg_anchor.anchor_right = 0.92
	dlg_anchor.anchor_top = 0.69
	dlg_anchor.anchor_bottom = 0.95
	add_child(dlg_anchor)

	var dlg_panel := PanelContainer.new()
	dlg_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dlg_panel.offset_top = 24
	dlg_panel.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 22))
	dlg_panel.gui_input.connect(_on_dialogue_gui_input)
	dlg_anchor.add_child(dlg_panel)

	var dlg_vbox := VBoxContainer.new()
	dlg_vbox.add_theme_constant_override("separation", 10)
	dlg_panel.add_child(dlg_vbox)

	_text_lbl = RichTextLabel.new()
	_text_lbl.bbcode_enabled = false
	_text_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text_lbl.add_theme_font_size_override("normal_font_size", 23)
	_text_lbl.add_theme_color_override("default_color", GenshinTheme.TEXT_LIGHT)
	_text_lbl.add_theme_font_override("normal_font", GenshinTheme.font_ui())
	dlg_vbox.add_child(_text_lbl)

	# Верхняя плавающая стеклянная панель инструментов ВН
	var tools_panel := PanelContainer.new()
	tools_panel.anchor_left = 0.34
	tools_panel.anchor_right = 0.98
	tools_panel.anchor_top = 0.022
	tools_panel.anchor_bottom = 0.078
	var t_sb := GenshinTheme.make_hud_panel(999)
	t_sb.content_margin_left = 10
	t_sb.content_margin_right = 10
	t_sb.content_margin_top = 6
	t_sb.content_margin_bottom = 6
	tools_panel.add_theme_stylebox_override("panel", t_sb)
	add_child(tools_panel)

	var tools_row := HBoxContainer.new()
	tools_row.alignment = BoxContainer.ALIGNMENT_END
	tools_row.add_theme_constant_override("separation", 8)
	tools_panel.add_child(tools_row)

	_auto_btn = _add_tool_btn(tools_row, "Авто: Выкл", "play", _toggle_auto)
	_add_tool_btn(tools_row, "История", "history", _open_history)
	_add_tool_btn(tools_row, "Сохранить", "save", func() -> void: add_child(SaveLoadModal.new("save")))
	_add_tool_btn(tools_row, "Загрузить", "folder-open", func() -> void: add_child(SaveLoadModal.new("load")))
	_add_tool_btn(tools_row, "Настройки", "settings", func() -> void: add_child(SettingsModal.new()))
	_add_tool_btn(tools_row, "В меню", "log-out", func() -> void:
		SaveManager.save_profile()
		SceneRouter.go_to_main_menu()
	)

	# Нижняя строка диалогового окна: подсказка продолжения с иконкой
	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 6)
	dlg_vbox.add_child(bottom_row)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_row.add_child(spacer)

	_next_hint_lbl = Label.new()
	_next_hint_lbl.text = "Далее [Пробел / Клик]"
	_next_hint_lbl.add_theme_font_size_override("font_size", 14)
	_next_hint_lbl.add_theme_color_override("font_color", GenshinTheme.ACCENT_HYDRO)
	GenshinTheme.apply_font(_next_hint_lbl, GenshinTheme.font_ui_semibold())
	bottom_row.add_child(_next_hint_lbl)

	var n_ic := GenshinTheme.make_icon_rect("chevron-right", 16, GenshinTheme.ACCENT_HYDRO)
	n_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom_row.add_child(n_ic)

	# Плашка имени говорящего поверх верхнего края диалога
	_speaker_panel = PanelContainer.new()
	_speaker_panel.position = Vector2(28, 0)
	_speaker_panel.custom_minimum_size = Vector2(240, 44)
	var sp_sb := StyleBoxFlat.new()
	sp_sb.bg_color = GenshinTheme.ACCENT_PRIMARY
	sp_sb.border_color = Color("#BAE6FD")
	sp_sb.set_border_width_all(1)
	sp_sb.set_corner_radius_all(999)
	sp_sb.shadow_color = Color(0.09, 0.53, 1.0, 0.32)
	sp_sb.shadow_size = 10
	sp_sb.content_margin_left = 22
	sp_sb.content_margin_right = 22
	_speaker_panel.add_theme_stylebox_override("panel", sp_sb)
	dlg_anchor.add_child(_speaker_panel)

	_speaker_lbl = Label.new()
	_speaker_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speaker_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_speaker_lbl.add_theme_font_size_override("font_size", 19)
	_speaker_lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
	GenshinTheme.apply_font(_speaker_lbl, GenshinTheme.font_display())
	_speaker_panel.add_child(_speaker_lbl)


func _add_tool_btn(parent: Control, text: String, icon_name: String, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(108, 34)
	GenshinTheme.style_button(btn, false, 13, icon_name, true)
	btn.pressed.connect(cb)
	parent.add_child(btn)
	return btn


func _load_dialogue(dialogue_id: String, start_step: int = 0) -> void:
	GameState.current_vn_id = dialogue_id
	var path := "res://data/dialogues/%s.json" % dialogue_id
	if not FileAccess.file_exists(path):
		push_warning("Dialogue file missing: %s" % path)
		SceneRouter.go_to_weekend_hub()
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		return
	_dialogue_data = parsed
	var saved_node := str(GameState.story_flags.get("_vn_node_%s" % dialogue_id, "start"))
	_enter_node(saved_node if start_step > 0 else "start", start_step)


func _enter_node(node_id: String, start_idx: int = 0) -> void:
	var nodes: Dictionary = _dialogue_data.get("nodes", {})
	if not nodes.has(node_id):
		SceneRouter.go_to_weekend_hub()
		return
	_current_node = node_id
	GameState.story_flags["_vn_node_%s" % GameState.current_vn_id] = node_id
	_steps = nodes[node_id] as Array
	_step_idx = clampi(start_idx, 0, maxi(0, _steps.size() - 1))
	_run_until_wait()


func _run_until_wait() -> void:
	while _step_idx < _steps.size():
		GameState.current_vn_index = _step_idx
		var step: Dictionary = _steps[_step_idx]
		var stype := str(step.get("type", "say"))
		match stype:
			"bg":
				_set_bg(str(step.get("bg_id", "")), str(step.get("location", "")))
				_step_idx += 1
			"portrait":
				_set_portrait(str(step.get("slot", "left")), str(step.get("char_id", "")), str(step.get("name", "")), str(step.get("emotion", "neutral")))
				_step_idx += 1
			"clear_portraits":
				for s: Variant in _portrait_slots.values():
					(s as Control).visible = false
				_step_idx += 1
			"music":
				AudioManager.play_music("res://assets/audio/music/%s.ogg" % str(step.get("track", "vn_paddock")))
				_step_idx += 1
			"jingle":
				AudioManager.play_jingle("res://assets/audio/music/%s.ogg" % str(step.get("track", "")))
				_step_idx += 1
			"sfx":
				AudioManager.play_sfx("res://assets/audio/sfx/%s.wav" % str(step.get("sound", "")))
				_step_idx += 1
			"set_flag":
				GameState.story_flags[str(step.get("flag", ""))] = step.get("value", true)
				_step_idx += 1
			"branch_by_team":
				var cases: Dictionary = step.get("cases", {})
				var next_n := str(cases.get(GameState.selected_team_id, step.get("default", "")))
				if next_n != "":
					_enter_node(next_n, 0)
					return
				_step_idx += 1
			"branch_by_place":
				var place := GameState.last_race_result.player_position if GameState.last_race_result != null else 5
				var target := str(step.get("outside", ""))
				if place <= 3:
					target = str(step.get("podium", target))
				elif place <= 6:
					target = str(step.get("points", target))
				if target != "":
					_enter_node(target, 0)
					return
				_step_idx += 1
			"branch_by_flag":
				var flag_val := bool(GameState.story_flags.get(str(step.get("flag", "")), false))
				var target := str(step.get("true_node", "")) if flag_val else str(step.get("false_node", ""))
				if target != "":
					_enter_node(target, 0)
					return
				_step_idx += 1
			"branch_by_season_rank":
				var rank := SeasonManager.get_player_season_rank()
				var target := str(step.get("chaos", ""))
				if rank == 1:
					target = str(step.get("champion", target))
				elif rank <= 3:
					target = str(step.get("podium", target))
				elif rank <= 6:
					target = str(step.get("midfield", target))
				if target != "":
					_enter_node(target, 0)
					return
				_step_idx += 1
			"branch_by_chocolate":
				var debt := GameState.chocolate_debt
				var target := str(step.get("high", ""))
				if debt <= 0:
					target = str(step.get("zero", target))
				elif debt <= 3:
					target = str(step.get("low", target))
				if target != "":
					_enter_node(target, 0)
					return
				_step_idx += 1
			"jump":
				var target := str(step.get("node", ""))
				if target != "":
					_enter_node(target, 0)
					return
				_step_idx += 1
			"grant_upgrade":
				var stat := str(step.get("stat", "ers_capacity"))
				var amount := int(step.get("amount", 1))
				var once_flag := str(step.get("once_flag", "_granted_%s" % stat))
				if not bool(GameState.story_flags.get(once_flag, false)) and GameState.car_upgrades.has(stat):
					GameState.car_upgrades[stat] = mini(5, int(GameState.car_upgrades[stat]) + amount)
					GameState.story_flags[once_flag] = true
				_step_idx += 1
			"say":
				_show_say(step)
				return
			"choice":
				_show_choice(step)
				return
			"open_team_select":
				SaveManager.save_profile()
				SceneRouter.go_to_team_select()
				return
			"go_weekend_hub":
				SeasonManager.weekend_phase = "practice"
				SaveManager.save_profile()
				SceneRouter.go_to_weekend_hub()
				return
			"advance_round_and_hub":
				SeasonManager.advance_to_next_round()
				var next_pre := "round_%02d_pre" % (SeasonManager.current_round + 1)
				if FileAccess.file_exists("res://data/dialogues/%s.json" % next_pre):
					_load_dialogue(next_pre, 0)
					SaveManager.save_profile()
				else:
					SceneRouter.go_to_weekend_hub()
				return
			"next_dialogue":
				_load_dialogue(str(step.get("dialogue_id", "round_01_pre")), 0)
				return
			"open_season_finale":
				SaveManager.save_profile()
				SceneRouter.go_to_season_finale()
				return
			"go_main_menu":
				SaveManager.save_profile()
				SceneRouter.go_to_main_menu()
				return
			_:
				_step_idx += 1

	SceneRouter.go_to_weekend_hub()


func _set_bg(bg_id: String, location: String) -> void:
	for ch: Node in _bg_container.get_children():
		ch.queue_free()
	var path := "res://assets/2d/backgrounds/%s.png" % bg_id if bg_id != "" else ""
	GenshinTheme.create_backdrop(_bg_container, path, location)


func _set_portrait(slot_name: String, char_id: String, char_name: String, emotion: String) -> void:
	if not _portrait_slots.has(slot_name):
		return
	var slot: Control = _portrait_slots[slot_name]
	for ch: Node in slot.get_children():
		ch.queue_free()

	if char_id == "":
		slot.visible = false
		return

	slot.visible = true
	var tex: Texture2D = null
	for cand: String in [emotion, "neutral", "happy", "tense"]:
		tex = AssetResolver.load_texture_or_null("res://assets/2d/portraits/%s/%s.png" % [char_id, cand])
		if tex != null:
			break
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		slot.add_child(tr)
		return

	# Стилизованная стеклянная карточка персонажа (Graceful Fallback без PNG)
	var card := PanelContainer.new()
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.offset_left = 40
	card.offset_right = -40
	card.offset_top = 40
	card.offset_bottom = -40
	card.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 22))
	slot.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 14)
	card.add_child(vbox)

	var crest := GenshinTheme.make_icon_rect("sparkles", 40, GenshinTheme.ACCENT_HYDRO)
	crest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(crest)

	var nm := Label.new()
	nm.text = _format_text(char_name)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.add_theme_font_size_override("font_size", 28)
	nm.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	GenshinTheme.apply_font(nm, GenshinTheme.font_display())
	vbox.add_child(nm)

	var emo := Label.new()
	emo.text = emotion.to_upper()
	emo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	emo.add_theme_font_size_override("font_size", 13)
	emo.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	GenshinTheme.apply_font(emo, GenshinTheme.font_mono())
	vbox.add_child(emo)


func _show_say(step: Dictionary) -> void:
	_waiting_choice = false
	_choice_box.visible = false
	var speaker := _format_text(str(step.get("speaker", "")))
	_speaker_panel.visible = speaker != ""
	_speaker_lbl.text = speaker

	var active_slot := str(step.get("speaker_slot", ""))
	for s_name: String in _portrait_slots.keys():
		var sc: Control = _portrait_slots[s_name]
		if active_slot == "":
			sc.modulate = Color.WHITE
		else:
			sc.modulate = Color.WHITE if s_name == active_slot else Color(0.65, 0.68, 0.76)

	_full_text = _format_text(str(step.get("text", "")))
	_text_lbl.text = _full_text
	_history.append({"speaker": speaker, "text": _full_text})

	if GameState.text_speed >= 3:
		_text_lbl.visible_characters = -1
		_typing = false
	else:
		_visible_chars = 0.0
		_last_blip_char = 0
		_text_lbl.visible_characters = 0
		_typing = true
	_auto_timer = 0.0


func _show_choice(step: Dictionary) -> void:
	_waiting_choice = true
	_choice_box.visible = true
	for ch: Node in _choice_box.get_children():
		ch.queue_free()

	var options: Array = step.get("options", [])
	for opt: Variant in options:
		if not (opt is Dictionary):
			continue
		var od: Dictionary = opt
		var btn := Button.new()
		btn.text = _format_text(str(od.get("text", "")))
		btn.custom_minimum_size = Vector2(700, 56)
		GenshinTheme.style_button(btn, true, 18, "chevron-right", true)
		btn.pressed.connect(func() -> void:
			var flags: Variant = od.get("set_flags", {})
			if flags is Dictionary:
				for fk: Variant in (flags as Dictionary).keys():
					GameState.story_flags[str(fk)] = (flags as Dictionary)[fk]
			_waiting_choice = false
			_choice_box.visible = false
			var next_n := str(od.get("next_node", ""))
			if next_n != "":
				_enter_node(next_n, 0)
			else:
				_step_idx += 1
				_run_until_wait()
		)
		_choice_box.add_child(btn)


func _format_text(raw: String) -> String:
	var team := GameState.get_team(GameState.selected_team_id)
	var last_place := str(GameState.last_race_result.player_position) if GameState.last_race_result != null else "5"
	var out := raw
	out = out.replace("{player_name}", GameState.player_name)
	out = out.replace("{team_name}", str(team.get("name", "")))
	out = out.replace("{boss_name}", str(team.get("boss", "")))
	out = out.replace("{teammate_name}", str(team.get("lead_driver", "")))
	out = out.replace("{engineer_name}", str(team.get("engineer", "")))
	out = out.replace("{chocolate_debt}", str(GameState.chocolate_debt))
	out = out.replace("{last_place}", last_place)
	out = out.replace("{season_rank}", str(SeasonManager.get_player_season_rank()))
	return out


func _process(delta: float) -> void:
	if _typing:
		var cps := 28.0 if GameState.text_speed == 0 else (52.0 if GameState.text_speed == 1 else 95.0)
		_visible_chars += cps * delta
		var vis_int := int(_visible_chars)
		if vis_int >= _full_text.length():
			_text_lbl.visible_characters = -1
			_typing = false
		else:
			_text_lbl.visible_characters = vis_int
			if vis_int - _last_blip_char >= 4:
				_last_blip_char = vis_int
				AudioManager.play_sfx("res://assets/audio/sfx/vn_text_blip.wav", -12.0, randf_range(0.95, 1.06))
	elif _auto_mode and not _waiting_choice and _history_overlay == null:
		_auto_timer += delta
		if _auto_timer >= GameState.auto_speed:
			_advance_step()


func _unhandled_input(event: InputEvent) -> void:
	if _waiting_choice or _history_overlay != null:
		return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ers_boost"):
		_advance_step()


func _on_dialogue_gui_input(event: InputEvent) -> void:
	if _waiting_choice:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_advance_step()


func _advance_step() -> void:
	if _typing:
		_text_lbl.visible_characters = -1
		_typing = false
		return
	_step_idx += 1
	_run_until_wait()


func _toggle_auto() -> void:
	_auto_mode = not _auto_mode
	_auto_btn.text = "Авто: Вкл" if _auto_mode else "Авто: Выкл"
	GenshinTheme.style_button(_auto_btn, _auto_mode, 13, "pause" if _auto_mode else "play", true)


func _open_history() -> void:
	if _history_overlay != null:
		return
	_history_overlay = Control.new()
	_history_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_history_overlay)

	GenshinTheme.create_modal_backdrop(_history_overlay, 0.64)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_history_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(880, 620)
	panel.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 20))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	vbox.add_child(hrow)

	var hic := GenshinTheme.make_icon_rect("history", 22, GenshinTheme.ACCENT_HYDRO)
	hic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(hic)

	var hdr := Label.new()
	hdr.text = "ИСТОРИЯ ДИАЛОГОВ"
	hdr.add_theme_font_size_override("font_size", 24)
	hdr.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	GenshinTheme.apply_font(hdr, GenshinTheme.font_display())
	hrow.add_child(hdr)

	vbox.add_child(GenshinTheme.make_divider())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)

	for h: Dictionary in _history:
		var lbl := Label.new()
		var sp := str(h.get("speaker", ""))
		lbl.text = ("%s: %s" % [sp, str(h.get("text", ""))]) if sp != "" else str(h.get("text", ""))
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 16)
		lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
		list.add_child(lbl)

	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.custom_minimum_size = Vector2(0, 46)
	GenshinTheme.style_button(close_btn, true, 17, "x", true)
	close_btn.pressed.connect(func() -> void:
		_history_overlay.queue_free()
		_history_overlay = null
	)
	vbox.add_child(close_btn)
	GenshinTheme.animate_panel_enter(panel)
