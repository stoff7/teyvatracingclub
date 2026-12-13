class_name SaveLoadModal
extends Control
## Модальное окно сохранения и загрузки (Автосейв + 3 ручных слота).

signal closed
signal slot_loaded(slot: int)

var mode: String = "load" # "save" | "load"
var _slots_box: VBoxContainer
var _status_lbl: Label


func _init(p_mode: String = "load") -> void:
	mode = p_mode


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	_refresh_slots()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.08, 0.80)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(820, 620)
	panel.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 16))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "✦  СОХРАНЕНИЕ ПРОГРЕССА  ✦" if mode == "save" else "✦  ЗАГРУЗКА КАРЬЕРЫ  ✦"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	vbox.add_child(title)
	vbox.add_child(GenshinTheme.make_divider())

	_slots_box = VBoxContainer.new()
	_slots_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_slots_box.add_theme_constant_override("separation", 12)
	vbox.add_child(_slots_box)

	_status_lbl = Label.new()
	_status_lbl.text = ""
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", 16)
	_status_lbl.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	vbox.add_child(_status_lbl)

	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.custom_minimum_size = Vector2(0, 48)
	GenshinTheme.style_button(close_btn, false, 18)
	close_btn.pressed.connect(func() -> void:
		closed.emit()
		queue_free()
	)
	vbox.add_child(close_btn)


func _refresh_slots() -> void:
	for ch: Node in _slots_box.get_children():
		ch.queue_free()

	var summaries := SaveManager.get_all_slot_summaries()
	for s: Dictionary in summaries:
		var slot_idx := int(s["slot"])
		var exists := bool(s.get("exists", false))

		var card := PanelContainer.new()
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color(0.15, 0.19, 0.30, 0.90)
		csb.border_color = GenshinTheme.GOLD if exists else GenshinTheme.GOLD_DIM
		csb.set_border_width_all(1)
		csb.set_corner_radius_all(10)
		csb.content_margin_left = 18
		csb.content_margin_right = 18
		csb.content_margin_top = 12
		csb.content_margin_bottom = 12
		card.add_theme_stylebox_override("panel", csb)
		_slots_box.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card.add_child(row)

		var info_col := VBoxContainer.new()
		info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info_col)

		var head := Label.new()
		head.text = str(s["slot_label"])
		head.add_theme_font_size_override("font_size", 18)
		head.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
		info_col.add_child(head)

		var desc := Label.new()
		if exists:
			desc.text = "%s  •  Этап %d/%d (%s)\nШоколадок: %d  •  %s" % [
				str(s.get("team_name", "")),
				int(s.get("round_number", 1)),
				int(s.get("total_rounds", 9)),
				str(s.get("weekend_phase", "")),
				int(s.get("chocolate_debt", 0)),
				str(s.get("saved_at", "")),
			]
			desc.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
		else:
			desc.text = "Пустая ячейка памяти"
			desc.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
		desc.add_theme_font_size_override("font_size", 14)
		info_col.add_child(desc)

		if mode == "save":
			var save_btn := Button.new()
			save_btn.text = "Записать"
			save_btn.custom_minimum_size = Vector2(130, 44)
			save_btn.disabled = (slot_idx == 0) # Слот 0 зарезервирован под автосейв
			GenshinTheme.style_button(save_btn, true, 16)
			save_btn.pressed.connect(func() -> void:
				if SaveManager.save_to_slot(slot_idx):
					_status_lbl.text = "Сохранено в %s!" % str(s["slot_label"])
					_refresh_slots()
			)
			row.add_child(save_btn)
		else:
			var load_btn := Button.new()
			load_btn.text = "Загрузить"
			load_btn.custom_minimum_size = Vector2(130, 44)
			load_btn.disabled = not exists
			GenshinTheme.style_button(load_btn, true, 16)
			load_btn.pressed.connect(func() -> void: _load_and_route(slot_idx))
			row.add_child(load_btn)

		if exists and slot_idx > 0:
			var del_btn := Button.new()
			del_btn.text = "Удалить"
			del_btn.custom_minimum_size = Vector2(100, 44)
			GenshinTheme.style_button(del_btn, false, 15)
			del_btn.pressed.connect(func() -> void:
				SaveManager.delete_save(SaveManager.get_slot_path(slot_idx))
				_refresh_slots()
			)
			row.add_child(del_btn)


func _load_and_route(slot_idx: int) -> void:
	if not SaveManager.load_from_slot(slot_idx):
		_status_lbl.text = "Не удалось загрузить слот."
		return
	slot_loaded.emit(slot_idx)
	get_tree().paused = false
	queue_free()
	if GameState.in_career_mode:
		if SeasonManager.weekend_phase in ["vn_pre", "vn_post"] and GameState.current_vn_id != "":
			SceneRouter.go_to_vn(GameState.current_vn_id, GameState.current_vn_index)
		else:
			SceneRouter.go_to_weekend_hub()
	else:
		var info := SeasonManager.get_round_info(SeasonManager.current_round)
		var tid := str(info.get("track_id", "mondstadt"))
		SceneRouter.start_race(SeasonManager.build_race_config(tid, "race", SeasonManager.get_track_default_laps(tid)))
