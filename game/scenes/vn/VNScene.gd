extends Control
## Движок визуальной новеллы в стиле «Паддок» (docs/UI_DESIGN_SYSTEM.md §8.2, вариант A: PARCHMENT).

var _dialogue_data: Dictionary = {}
var _current_node: String = "start"
var _step_idx: int = 0
var _steps: Array = []

var _bg_container: Control
var _location_badge: PanelContainer
var _location_lbl: Label
var _portrait_slots: Dictionary = {}
var _dlg_anchor: Control
var _speaker_panel: PanelContainer
var _speaker_style: StyleBoxFlat
var _speaker_lbl: Label
var _text_lbl: RichTextLabel
var _next_hint_lbl: Label
var _choice_overlay: Control
var _choice_box: VBoxContainer
var _auto_btn: Button
var _skip_btn: Button
var _back_btn: Button
var _interlude_overlay: Control
var _interlude_kicker_lbl: Label
var _interlude_title_lbl: Label
var _interlude_sub_lbl: Label
var _interlude_line_top: ColorRect
var _interlude_line_bot: ColorRect
var _interlude_hint_lbl: Label

var _full_text: String = ""
var _visible_chars: float = 0.0
var _typing: bool = false
var _waiting_choice: bool = false
var _showing_interlude: bool = false
var _auto_mode: bool = false
var _skip_mode: bool = false
var _ui_hidden: bool = false
var _auto_timer: float = 0.0
var _skip_timer: float = 0.0
var _blink_time: float = 0.0
var _last_blip_char: int = 0
var _history: Array[Dictionary] = []
var _say_back_stack: Array[Dictionary] = []
var _history_overlay: Control = null


func _ready() -> void:
	_build_ui()
	var d_id := GameState.current_vn_id if GameState.current_vn_id != "" else "prologue"
	_load_dialogue(d_id, GameState.current_vn_index)


func _build_ui() -> void:
	_bg_container = Control.new()
	_bg_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_bg_container)
	TRCTheme.create_backdrop(_bg_container, "", "")

	# Плашка локации — левый верх (больше не перекрывается тулбаром)
	_location_badge = TRCTheme.make_badge(
		"ПАДДОК ТЕЙВАТА",
		TRCTheme.GOLD_BRIGHT,
		Color(TRCTheme.INK_900.r, TRCTheme.INK_900.g, TRCTheme.INK_900.b, 0.86),
		TRCTheme.GOLD_HAIRLINE,
		"flag",
		12,
		6
	)
	_location_badge.anchor_left = 0.0
	_location_badge.anchor_right = 0.0
	_location_badge.anchor_top = 0.0
	_location_badge.anchor_bottom = 0.0
	_location_badge.offset_left = 28
	_location_badge.offset_top = 24
	_location_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_location_lbl = _location_badge.get_meta("label") as Label
	add_child(_location_badge)

	# 3 слота портретов (привязаны к низу экрана, уходят под окно диалога)
	var portraits_layer := Control.new()
	portraits_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portraits_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(portraits_layer)

	var slot_anchors: Dictionary = {
		"left": {"left": 0.03, "right": 0.41, "top": 0.10, "bottom": 1.0},
		"center": {"left": 0.31, "right": 0.69, "top": 0.10, "bottom": 1.0},
		"right": {"left": 0.59, "right": 0.97, "top": 0.10, "bottom": 1.0},
	}
	for s_name: String in slot_anchors.keys():
		var a: Dictionary = slot_anchors[s_name]
		var slot := Control.new()
		slot.anchor_left = float(a["left"])
		slot.anchor_right = float(a["right"])
		slot.anchor_top = float(a["top"])
		slot.anchor_bottom = float(a["bottom"])
		slot.offset_left = 0
		slot.offset_right = 0
		slot.offset_top = 0
		slot.offset_bottom = 0
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.visible = false
		portraits_layer.add_child(slot)
		_portrait_slots[s_name] = slot

	# Подложка-затемнение и варианты выбора по центру
	_choice_overlay = Control.new()
	_choice_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_choice_overlay.visible = false
	add_child(_choice_overlay)

	var choice_dim := ColorRect.new()
	choice_dim.color = Color(TRCTheme.INK_900.r, TRCTheme.INK_900.g, TRCTheme.INK_900.b, 0.42)
	choice_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_choice_overlay.add_child(choice_dim)

	var choice_center := CenterContainer.new()
	choice_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	choice_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choice_overlay.add_child(choice_center)

	_choice_box = VBoxContainer.new()
	_choice_box.add_theme_constant_override("separation", 12)
	choice_center.add_child(_choice_box)

	# Окно диалога «Паддок» (вариант A: тёплый пергамент PARCHMENT с тёмным текстом)
	_dlg_anchor = Control.new()
	_dlg_anchor.anchor_left = 0.15
	_dlg_anchor.anchor_right = 0.85
	_dlg_anchor.anchor_top = 0.72
	_dlg_anchor.anchor_bottom = 0.96
	add_child(_dlg_anchor)

	var dlg_panel := PanelContainer.new()
	dlg_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dlg_panel.offset_top = 24
	var dlg_sb := TRCTheme.make_paddock_panel(true, 6)
	dlg_sb.content_margin_left = 36
	dlg_sb.content_margin_right = 32
	dlg_sb.content_margin_top = 34
	dlg_sb.content_margin_bottom = 18
	dlg_panel.add_theme_stylebox_override("panel", dlg_sb)
	dlg_panel.gui_input.connect(_on_dialogue_gui_input)
	_dlg_anchor.add_child(dlg_panel)
	TRCTheme.attach_paddock_ornament(dlg_panel, Color(TRCTheme.GOLD_DEEP.r, TRCTheme.GOLD_DEEP.g, TRCTheme.GOLD_DEEP.b, 0.35), TRCTheme.GOLD_DEEP, 6.0)

	var dlg_vbox := VBoxContainer.new()
	dlg_vbox.add_theme_constant_override("separation", 8)
	dlg_panel.add_child(dlg_vbox)

	_text_lbl = RichTextLabel.new()
	_text_lbl.bbcode_enabled = false
	_text_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text_lbl.add_theme_font_size_override("normal_font_size", 22)
	_text_lbl.add_theme_color_override("default_color", TRCTheme.TEXT_ON_CREAM)
	_text_lbl.add_theme_font_override("normal_font", TRCTheme.font_ui())
	dlg_vbox.add_child(_text_lbl)

	# Нижняя строка: компактный иконочный тулбар + мигающий ▼
	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 6)
	dlg_vbox.add_child(bottom_row)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_row.add_child(spacer)

	var tools_row := HBoxContainer.new()
	tools_row.add_theme_constant_override("separation", 2)
	bottom_row.add_child(tools_row)

	_back_btn = _add_icon_tool(tools_row, "Назад", "arrow-left", _step_back)
	_auto_btn = _add_icon_tool(tools_row, "Авто", "play", _toggle_auto)
	_skip_btn = _add_icon_tool(tools_row, "Пропуск", "arrow-right", _toggle_skip)
	_add_icon_tool(tools_row, "История", "history", _open_history)
	_add_icon_tool(tools_row, "Сохранить", "save", func() -> void: add_child(SaveLoadModal.new("save")))
	_add_icon_tool(tools_row, "Загрузить", "folder-open", func() -> void: add_child(SaveLoadModal.new("load")))
	_add_icon_tool(tools_row, "Настройки", "settings", func() -> void: add_child(SettingsModal.new()))
	_add_icon_tool(tools_row, "Скрыть интерфейс", "eye-off", _toggle_ui_visibility)
	_add_icon_tool(tools_row, "В меню", "log-out", func() -> void:
		SaveManager.save_profile()
		SceneRouter.go_to_main_menu()
	)

	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(1, 20)
	sep.color = TRCTheme.PARCHMENT_DIM
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom_row.add_child(sep)

	_next_hint_lbl = Label.new()
	_next_hint_lbl.text = "▼"
	_next_hint_lbl.custom_minimum_size = Vector2(26, 26)
	_next_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_next_hint_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_next_hint_lbl.add_theme_font_size_override("font_size", 16)
	_next_hint_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_DEEP)
	TRCTheme.apply_font(_next_hint_lbl, TRCTheme.font_ui_bold())
	_next_hint_lbl.visible = false
	bottom_row.add_child(_next_hint_lbl)

	# Плашка имени говорящего (левый верх окна диалога, цвет нации)
	_speaker_panel = PanelContainer.new()
	_speaker_panel.position = Vector2(28, 0)
	_speaker_panel.custom_minimum_size = Vector2(240, 44)
	_speaker_panel.grow_horizontal = Control.GROW_DIRECTION_END
	_speaker_style = StyleBoxFlat.new()
	_speaker_style.bg_color = TRCTheme.INK_800
	_speaker_style.border_color = TRCTheme.GOLD
	_speaker_style.border_width_left = 4
	_speaker_style.border_width_top = 1
	_speaker_style.border_width_right = 1
	_speaker_style.border_width_bottom = 1
	_speaker_style.set_corner_radius_all(4)
	_speaker_style.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	_speaker_style.shadow_size = 8
	_speaker_style.content_margin_left = 20
	_speaker_style.content_margin_right = 20
	_speaker_style.content_margin_top = 6
	_speaker_style.content_margin_bottom = 6
	_speaker_panel.add_theme_stylebox_override("panel", _speaker_style)
	_dlg_anchor.add_child(_speaker_panel)

	_speaker_lbl = Label.new()
	_speaker_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speaker_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_speaker_lbl.add_theme_font_size_override("font_size", 22)
	_speaker_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(_speaker_lbl, TRCTheme.font_paddock_display())
	_speaker_panel.add_child(_speaker_lbl)

	# Полноэкранный экран-интерлюдия (чёрная пауза, перелёты, «Тем временем...»)
	_interlude_overlay = Control.new()
	_interlude_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_interlude_overlay.visible = false
	_interlude_overlay.gui_input.connect(_on_interlude_gui_input)
	add_child(_interlude_overlay)

	var int_bg := ColorRect.new()
	int_bg.color = TRCTheme.INK_900
	int_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	int_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interlude_overlay.add_child(int_bg)

	var int_center := CenterContainer.new()
	int_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	int_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interlude_overlay.add_child(int_center)

	var int_box := VBoxContainer.new()
	int_box.custom_minimum_size = Vector2(960, 0)
	int_box.add_theme_constant_override("separation", 18)
	int_box.alignment = BoxContainer.ALIGNMENT_CENTER
	int_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	int_center.add_child(int_box)

	_interlude_kicker_lbl = Label.new()
	_interlude_kicker_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_interlude_kicker_lbl.add_theme_font_size_override("font_size", 14)
	_interlude_kicker_lbl.add_theme_color_override("font_color", TRCTheme.GOLD)
	TRCTheme.apply_font(_interlude_kicker_lbl, TRCTheme.font_ui_semibold())
	int_box.add_child(_interlude_kicker_lbl)

	_interlude_line_top = TRCTheme.make_divider(TRCTheme.GOLD_HAIRLINE)
	int_box.add_child(_interlude_line_top)

	_interlude_title_lbl = Label.new()
	_interlude_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_interlude_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_interlude_title_lbl.add_theme_font_size_override("font_size", 44)
	_interlude_title_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(_interlude_title_lbl, TRCTheme.font_paddock_display())
	int_box.add_child(_interlude_title_lbl)

	_interlude_sub_lbl = Label.new()
	_interlude_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_interlude_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_interlude_sub_lbl.add_theme_font_size_override("font_size", 19)
	_interlude_sub_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	TRCTheme.apply_font(_interlude_sub_lbl, TRCTheme.font_ui())
	int_box.add_child(_interlude_sub_lbl)

	_interlude_line_bot = TRCTheme.make_divider(TRCTheme.GOLD_HAIRLINE)
	int_box.add_child(_interlude_line_bot)

	_interlude_hint_lbl = Label.new()
	_interlude_hint_lbl.text = "Нажмите Пробел или кликните, чтобы продолжить ▼"
	_interlude_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_interlude_hint_lbl.add_theme_font_size_override("font_size", 14)
	_interlude_hint_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	_interlude_hint_lbl.anchor_left = 0.0
	_interlude_hint_lbl.anchor_right = 1.0
	_interlude_hint_lbl.anchor_top = 1.0
	_interlude_hint_lbl.anchor_bottom = 1.0
	_interlude_hint_lbl.offset_top = -64
	_interlude_hint_lbl.offset_bottom = -28
	_interlude_hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interlude_overlay.add_child(_interlude_hint_lbl)


func _add_icon_tool(parent: Control, tip: String, icon_name: String, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = ""
	btn.tooltip_text = tip
	btn.custom_minimum_size = Vector2(34, 32)
	TRCTheme.style_button(btn, "ghost", 14, icon_name)
	# На кремовом пергаменте иконки делаем тёмными для контраста
	btn.add_theme_color_override("icon_normal_color", Color(TRCTheme.TEXT_ON_CREAM.r, TRCTheme.TEXT_ON_CREAM.g, TRCTheme.TEXT_ON_CREAM.b, 0.65))
	btn.add_theme_color_override("icon_hover_color", TRCTheme.TEXT_ON_CREAM)
	btn.add_theme_color_override("icon_pressed_color", TRCTheme.GOLD_DEEP)
	btn.add_theme_color_override("icon_focus_color", TRCTheme.TEXT_ON_CREAM)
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
			"interlude":
				_show_interlude(step)
				return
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
	TRCTheme.create_backdrop(_bg_container, path, "")
	if location != "" and _location_lbl != null:
		_location_lbl.text = location.to_upper()
		_location_badge.visible = not _ui_hidden
	elif location == "":
		_location_badge.visible = false


func _set_portrait(slot_name: String, char_id: String, char_name: String, emotion: String) -> void:
	if not _portrait_slots.has(slot_name):
		return
	var slot: Control = _portrait_slots[slot_name]
	var was_visible := slot.visible
	var prev_char := str(slot.get_meta("char_id", ""))
	slot.set_meta("char_id", char_id)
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
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		slot.add_child(tr)
	else:
		# Graceful Fallback: силуэт-плашка в цвете нации с именем (без отладочного текста эмоции)
		var nation_col := TRCTheme.get_nation_color(char_id)
		var card := PanelContainer.new()
		card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		card.offset_left = 48
		card.offset_right = -48
		card.offset_top = 80
		card.offset_bottom = 0
		var c_sb := TRCTheme.make_paddock_panel(false, 6)
		c_sb.border_color = nation_col
		c_sb.border_width_top = 4
		card.add_theme_stylebox_override("panel", c_sb)
		slot.add_child(card)
		TRCTheme.attach_paddock_ornament(card, Color(nation_col.r, nation_col.g, nation_col.b, 0.35), nation_col)

		var vbox := VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_theme_constant_override("separation", 12)
		card.add_child(vbox)

		var crest := TRCTheme.make_icon_rect("sparkles", 42, nation_col)
		crest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		vbox.add_child(crest)

		var nm := Label.new()
		nm.text = _format_text(char_name)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nm.add_theme_font_size_override("font_size", 28)
		nm.add_theme_color_override("font_color", TRCTheme.TEXT)
		TRCTheme.apply_font(nm, TRCTheme.font_paddock_display())
		vbox.add_child(nm)

	# Плавное появление fade + slide (0.2 s) при смене персонажа
	if DisplayServer.get_name() != "headless" and (not was_visible or prev_char != char_id):
		slot.modulate.a = 0.0
		slot.offset_top = 20
		slot.offset_bottom = 20
		var tw := create_tween().set_parallel(true)
		tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(slot, "modulate:a", 1.0, 0.20)
		tw.tween_property(slot, "offset_top", 0.0, 0.20)
		tw.tween_property(slot, "offset_bottom", 0.0, 0.20)


func _show_interlude(step: Dictionary) -> void:
	_waiting_choice = false
	_typing = false
	_showing_interlude = true
	_choice_overlay.visible = false
	_dlg_anchor.visible = false
	if _location_badge != null:
		_location_badge.visible = false
	var tone := str(step.get("tone", "travel"))
	var accent := TRCTheme.GOLD_BRIGHT
	var line_col := TRCTheme.GOLD_HAIRLINE
	match tone:
		"mystery":
			accent = TRCTheme.HYDRO
			line_col = Color(TRCTheme.HYDRO.r, TRCTheme.HYDRO.g, TRCTheme.HYDRO.b, 0.45)
		"tragedy":
			accent = TRCTheme.PYRO
			line_col = Color(TRCTheme.PYRO.r, TRCTheme.PYRO.g, TRCTheme.PYRO.b, 0.55)
		_:
			accent = TRCTheme.GOLD_BRIGHT
			line_col = TRCTheme.GOLD_HAIRLINE

	var kicker := _format_text(str(step.get("kicker", "ТЕМ ВРЕМЕНЕМ")))
	var title := _format_text(str(step.get("title", "")))
	var subtitle := _format_text(str(step.get("subtitle", "")))
	_interlude_kicker_lbl.text = kicker.to_upper()
	_interlude_kicker_lbl.add_theme_color_override("font_color", accent)
	_interlude_title_lbl.text = title
	_interlude_title_lbl.add_theme_color_override("font_color", accent if tone == "tragedy" else TRCTheme.TEXT)
	_interlude_sub_lbl.text = subtitle
	_interlude_sub_lbl.visible = subtitle != ""
	_interlude_line_top.color = line_col
	_interlude_line_bot.color = line_col
	_interlude_overlay.visible = true
	_history.append({"speaker": "— %s —" % kicker.to_upper(), "text": "%s %s" % [title, subtitle]})
	_auto_timer = 0.0
	_skip_timer = 0.0
	if DisplayServer.get_name() != "headless":
		_interlude_overlay.modulate.a = 0.0
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(_interlude_overlay, "modulate:a", 1.0, 0.25)


func _on_interlude_gui_input(event: InputEvent) -> void:
	if not _showing_interlude:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_advance_step()


func _show_say(step: Dictionary, push_history: bool = true) -> void:
	_waiting_choice = false
	_showing_interlude = false
	_interlude_overlay.visible = false
	_choice_overlay.visible = false
	_dlg_anchor.visible = not _ui_hidden
	if _location_badge != null:
		_location_badge.visible = not _ui_hidden and _location_lbl.text != ""
	var speaker := _format_text(str(step.get("speaker", "")))
	_speaker_panel.visible = speaker != ""
	_speaker_lbl.text = speaker

	var active_slot := str(step.get("speaker_slot", ""))
	var nation_col := TRCTheme.get_nation_color(speaker)
	if active_slot != "" and _portrait_slots.has(active_slot):
		var cid := str((_portrait_slots[active_slot] as Control).get_meta("char_id", ""))
		if cid != "":
			nation_col = TRCTheme.get_nation_color(cid)
	_speaker_style.border_color = nation_col

	for s_name: String in _portrait_slots.keys():
		var sc: Control = _portrait_slots[s_name]
		var is_active := active_slot == "" or s_name == active_slot
		var target_col := Color.WHITE if is_active else Color(0.62, 0.60, 0.58)
		var target_y := 0.0 if is_active else 8.0
		if DisplayServer.get_name() == "headless":
			sc.modulate = target_col
			sc.offset_top = target_y
			sc.offset_bottom = target_y
		else:
			var tw := create_tween().set_parallel(true)
			tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(sc, "modulate", target_col, 0.18)
			tw.tween_property(sc, "offset_top", target_y, 0.18)
			tw.tween_property(sc, "offset_bottom", target_y, 0.18)

	_full_text = _format_text(str(step.get("text", "")))
	_text_lbl.text = _full_text
	if push_history:
		_history.append({"speaker": speaker, "text": _full_text})
		if _say_back_stack.is_empty() or _say_back_stack[-1].get("node") != _current_node or int(_say_back_stack[-1].get("idx", -1)) != _step_idx:
			_say_back_stack.append({"node": _current_node, "idx": _step_idx})
			if _say_back_stack.size() > 80:
				_say_back_stack.pop_front()
	if _back_btn != null:
		_back_btn.disabled = _say_back_stack.size() <= 1

	if GameState.text_speed >= 3 or _skip_mode:
		_text_lbl.visible_characters = -1
		_typing = false
	else:
		_visible_chars = 0.0
		_last_blip_char = 0
		_text_lbl.visible_characters = 0
		_typing = true
	_next_hint_lbl.visible = not _typing
	_auto_timer = 0.0
	_skip_timer = 0.0


func _show_choice(step: Dictionary) -> void:
	_waiting_choice = true
	_skip_mode = false
	_update_skip_button_visual()
	_choice_overlay.visible = true
	_next_hint_lbl.visible = false
	for ch: Node in _choice_box.get_children():
		ch.queue_free()

	var options: Array = step.get("options", [])
	for opt: Variant in options:
		if not (opt is Dictionary):
			continue
		var od: Dictionary = opt
		var btn := Button.new()
		btn.text = _format_text(str(od.get("text", "")))
		btn.custom_minimum_size = Vector2(620, 50)
		TRCTheme.style_button(btn, "secondary", 18, "chevron-right")
		btn.pressed.connect(func() -> void:
			var flags: Variant = od.get("set_flags", {})
			if flags is Dictionary:
				for fk: Variant in (flags as Dictionary).keys():
					GameState.story_flags[str(fk)] = (flags as Dictionary)[fk]
			_waiting_choice = false
			_choice_overlay.visible = false
			if SceneRouter.menu_nav != null:
				SceneRouter.menu_nav.unregister_scope(_choice_overlay)
				SceneRouter.menu_nav.clear_focus()
			var next_n := str(od.get("next_node", ""))
			if next_n != "":
				_enter_node(next_n, 0)
			else:
				_step_idx += 1
				_run_until_wait()
		)
		_choice_box.add_child(btn)
	if SceneRouter.menu_nav != null:
		SceneRouter.menu_nav.register_scope(_choice_overlay)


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
			_next_hint_lbl.visible = not _waiting_choice
		else:
			_text_lbl.visible_characters = vis_int
			if vis_int - _last_blip_char >= 4:
				_last_blip_char = vis_int
				AudioManager.play_sfx("res://assets/audio/sfx/vn_text_blip.wav", -12.0, randf_range(0.95, 1.06))
	elif _showing_interlude and _history_overlay == null:
		_blink_time += delta
		_interlude_hint_lbl.modulate.a = 0.40 + 0.55 * absf(sin(_blink_time * 3.0))
		if _skip_mode:
			_skip_timer += delta
			if _skip_timer >= 0.22:
				_skip_timer = 0.0
				_advance_step()
		elif _auto_mode:
			_auto_timer += delta
			if _auto_timer >= maxf(2.6, GameState.auto_speed):
				_advance_step()
	elif not _waiting_choice and _history_overlay == null and not _ui_hidden:
		_blink_time += delta
		_next_hint_lbl.visible = true
		_next_hint_lbl.modulate.a = 0.45 + 0.55 * absf(sin(_blink_time * 3.2))
		if _skip_mode:
			_skip_timer += delta
			if _skip_timer >= 0.14:
				_skip_timer = 0.0
				_advance_step()
		elif _auto_mode:
			_auto_timer += delta
			if _auto_timer >= GameState.auto_speed:
				_advance_step()


func _unhandled_input(event: InputEvent) -> void:
	if _ui_hidden:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			_toggle_ui_visibility()
			return
		if event.is_action_pressed("ui_accept") or event.is_action_pressed("ers_boost") or event.is_action_pressed("pause_toggle"):
			_toggle_ui_visibility()
			return
		return
	if _waiting_choice or _history_overlay != null:
		if _history_overlay != null and event.is_action_pressed("ui_cancel"):
			if SceneRouter.menu_nav != null:
				SceneRouter.menu_nav.unregister_scope(_history_overlay)
				SceneRouter.menu_nav.clear_focus()
			_history_overlay.queue_free()
			_history_overlay = null
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_advance_step()
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var kc := (event as InputEventKey).physical_keycode
		if kc == KEY_LEFT or kc == KEY_BACKSPACE:
			_step_back()
			return
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		var jbtn := (event as InputEventJoypadButton).button_index
		if jbtn == JOY_BUTTON_B or jbtn == JOY_BUTTON_DPAD_LEFT:
			_step_back()
			get_viewport().set_input_as_handled()
			return
		if jbtn == JOY_BUTTON_Y:
			_auto_mode = not _auto_mode
			_auto_timer = 0.0
			get_viewport().set_input_as_handled()
			return
		if jbtn == JOY_BUTTON_X:
			_open_history()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ers_boost"):
		_advance_step()


func _on_dialogue_gui_input(event: InputEvent) -> void:
	if _waiting_choice or _ui_hidden:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_advance_step()


func _step_back() -> void:
	if _waiting_choice or _history_overlay != null or _showing_interlude or _say_back_stack.size() <= 1:
		return
	_auto_mode = false
	_skip_mode = false
	_update_skip_button_visual()
	_say_back_stack.pop_back()
	var prev: Dictionary = _say_back_stack[-1]
	var target_node := str(prev.get("node", "start"))
	var target_idx := int(prev.get("idx", 0))
	var nodes: Dictionary = _dialogue_data.get("nodes", {})
	if not nodes.has(target_node):
		return
	_current_node = target_node
	_steps = nodes[target_node] as Array
	_step_idx = clampi(target_idx, 0, maxi(0, _steps.size() - 1))
	# Мгновенно восстанавливаем фон и портреты до выбранной реплики
	for i: int in range(_step_idx):
		var st: Variant = _steps[i]
		if not (st is Dictionary):
			continue
		var sd := st as Dictionary
		match str(sd.get("type", "")):
			"bg":
				_set_bg(str(sd.get("bg_id", "")), str(sd.get("location", "")))
			"portrait":
				_set_portrait(str(sd.get("slot", "left")), str(sd.get("char_id", "")), str(sd.get("name", "")), str(sd.get("emotion", "neutral")))
			"clear_portraits":
				for s: Variant in _portrait_slots.values():
					(s as Control).visible = false
	var step_data: Variant = _steps[_step_idx]
	if step_data is Dictionary and str((step_data as Dictionary).get("type", "")) == "say":
		_show_say(step_data as Dictionary, false)
		_text_lbl.visible_characters = -1
		_typing = false
		_next_hint_lbl.visible = true


func _advance_step() -> void:
	if _showing_interlude:
		_showing_interlude = false
		_interlude_overlay.visible = false
		_dlg_anchor.visible = not _ui_hidden
		if _location_badge != null:
			_location_badge.visible = not _ui_hidden and _location_lbl.text != ""
		_step_idx += 1
		_run_until_wait()
		return
	if _typing:
		_text_lbl.visible_characters = -1
		_typing = false
		_next_hint_lbl.visible = true
		return
	_step_idx += 1
	_run_until_wait()


func _toggle_auto() -> void:
	_auto_mode = not _auto_mode
	if _auto_mode:
		_skip_mode = false
		_update_skip_button_visual()
	_auto_btn.icon = TRCTheme.get_icon("pause" if _auto_mode else "play")
	_auto_btn.tooltip_text = "Авто: Вкл" if _auto_mode else "Авто: Выкл"
	_auto_btn.add_theme_color_override("icon_normal_color", TRCTheme.GOLD_DEEP if _auto_mode else Color(TRCTheme.TEXT_ON_CREAM.r, TRCTheme.TEXT_ON_CREAM.g, TRCTheme.TEXT_ON_CREAM.b, 0.65))


func _toggle_skip() -> void:
	_skip_mode = not _skip_mode
	if _skip_mode:
		_auto_mode = false
		_auto_btn.icon = TRCTheme.get_icon("play")
		_auto_btn.tooltip_text = "Авто: Выкл"
	_update_skip_button_visual()


func _update_skip_button_visual() -> void:
	if _skip_btn == null:
		return
	_skip_btn.tooltip_text = "Пропуск: Вкл" if _skip_mode else "Пропуск"
	_skip_btn.add_theme_color_override("icon_normal_color", TRCTheme.GOLD_DEEP if _skip_mode else Color(TRCTheme.TEXT_ON_CREAM.r, TRCTheme.TEXT_ON_CREAM.g, TRCTheme.TEXT_ON_CREAM.b, 0.65))


func _toggle_ui_visibility() -> void:
	_ui_hidden = not _ui_hidden
	_dlg_anchor.visible = not _ui_hidden
	if _location_badge != null:
		_location_badge.visible = not _ui_hidden and _location_lbl.text != ""


func _open_history() -> void:
	if _history_overlay != null:
		return
	_history_overlay = Control.new()
	_history_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_history_overlay)

	TRCTheme.create_modal_backdrop(_history_overlay, 0.64)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_history_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(880, 620)
	panel.add_theme_stylebox_override("panel", TRCTheme.make_paddock_panel(false, 6))
	center.add_child(panel)
	TRCTheme.attach_paddock_ornament(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	vbox.add_child(hrow)

	var hic := TRCTheme.make_icon_rect("history", 22, TRCTheme.GOLD)
	hic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(hic)

	var hdr := Label.new()
	hdr.text = "ИСТОРИЯ ДИАЛОГОВ"
	hdr.add_theme_font_size_override("font_size", 28)
	hdr.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(hdr, TRCTheme.font_paddock_display())
	hrow.add_child(hdr)

	vbox.add_child(TRCTheme.make_divider())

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
		lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
		list.add_child(lbl)

	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.custom_minimum_size = Vector2(0, 46)
	TRCTheme.style_button(close_btn, "primary", 17, "x")
	close_btn.pressed.connect(func() -> void:
		if SceneRouter.menu_nav != null:
			SceneRouter.menu_nav.unregister_scope(_history_overlay)
			SceneRouter.menu_nav.clear_focus()
		_history_overlay.queue_free()
		_history_overlay = null
	)
	vbox.add_child(close_btn)
	if SceneRouter.menu_nav != null:
		SceneRouter.menu_nav.register_scope(_history_overlay)
	TRCTheme.animate_panel_enter(panel)
