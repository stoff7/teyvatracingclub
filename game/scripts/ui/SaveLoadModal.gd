class_name SaveLoadModal
extends Control
## Модальное окно сохранения и загрузки в стиле «Паддок» (TRCTheme).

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
	if SceneRouter.menu_nav != null:
		SceneRouter.menu_nav.register_scope(self)


func _exit_tree() -> void:
	if SceneRouter.menu_nav != null:
		SceneRouter.menu_nav.unregister_scope(self)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		closed.emit()
		queue_free()
		get_viewport().set_input_as_handled()


func _build_ui() -> void:
	TRCTheme.create_modal_backdrop(self, 0.62)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(840, 620)
	panel.add_theme_stylebox_override("panel", TRCTheme.make_paddock_panel(false, 6))
	TRCTheme.attach_paddock_ornament(panel)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	vbox.add_child(hdr)

	var ic := TRCTheme.make_icon_rect("save" if mode == "save" else "folder-open", 22, TRCTheme.GOLD)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(ic)

	var title := Label.new()
	title.text = "Сохранение прогресса" if mode == "save" else "Загрузка карьеры"
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(title, TRCTheme.font_paddock_display())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	var close_x := Button.new()
	close_x.custom_minimum_size = Vector2(44, 44)
	TRCTheme.style_button(close_x, "ghost", 16, "x")
	close_x.pressed.connect(func() -> void:
		closed.emit()
		queue_free()
	)
	hdr.add_child(close_x)

	vbox.add_child(TRCTheme.make_divider())

	_slots_box = VBoxContainer.new()
	_slots_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_slots_box.add_theme_constant_override("separation", 12)
	vbox.add_child(_slots_box)

	_status_lbl = Label.new()
	_status_lbl.text = ""
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", 15)
	_status_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(_status_lbl, TRCTheme.font_ui_semibold())
	vbox.add_child(_status_lbl)

	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.custom_minimum_size = Vector2(0, 46)
	TRCTheme.style_button(close_btn, "secondary", 17, "x")
	close_btn.pressed.connect(func() -> void:
		closed.emit()
		queue_free()
	)
	vbox.add_child(close_btn)

	TRCTheme.animate_panel_enter(panel)


func _refresh_slots() -> void:
	for ch: Node in _slots_box.get_children():
		ch.queue_free()

	var summaries := SaveManager.get_all_slot_summaries()
	for s: Dictionary in summaries:
		var slot_idx := int(s["slot"])
		var exists := bool(s.get("exists", false))

		var card := PanelContainer.new()
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color(TRCTheme.INK_700.r, TRCTheme.INK_700.g, TRCTheme.INK_700.b, 0.78 if exists else 0.45)
		csb.border_color = TRCTheme.GOLD if exists else TRCTheme.GOLD_HAIRLINE
		csb.set_border_width_all(1)
		csb.set_corner_radius_all(6)
		csb.content_margin_left = 16
		csb.content_margin_right = 16
		csb.content_margin_top = 12
		csb.content_margin_bottom = 12
		card.add_theme_stylebox_override("panel", csb)
		_slots_box.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card.add_child(row)

		var info_col := VBoxContainer.new()
		info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_col.add_theme_constant_override("separation", 4)
		row.add_child(info_col)

		var head_row := HBoxContainer.new()
		head_row.add_theme_constant_override("separation", 10)
		info_col.add_child(head_row)

		var head := Label.new()
		head.text = str(s["slot_label"])
		head.add_theme_font_size_override("font_size", 18)
		head.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT if exists else TRCTheme.TEXT_MUTED)
		TRCTheme.apply_font(head, TRCTheme.font_ui_bold())
		head_row.add_child(head)

		if exists:
			var ts_lbl := Label.new()
			ts_lbl.text = str(s.get("saved_at", ""))
			ts_lbl.add_theme_font_size_override("font_size", 13)
			ts_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
			TRCTheme.apply_font(ts_lbl, TRCTheme.font_mono())
			ts_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			head_row.add_child(ts_lbl)

		var desc := Label.new()
		if exists:
			desc.text = "%s  |  Этап %d/%d (%s)  |  Шоколадок: %d" % [
				str(s.get("team_name", "")),
				int(s.get("round_number", 1)),
				int(s.get("total_rounds", 9)),
				str(s.get("weekend_phase", "")),
				int(s.get("chocolate_debt", 0)),
			]
			desc.add_theme_color_override("font_color", TRCTheme.TEXT)
		else:
			desc.text = "Свободная ячейка памяти"
			desc.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
		desc.add_theme_font_size_override("font_size", 14)
		info_col.add_child(desc)

		if mode == "save":
			var save_btn := Button.new()
			save_btn.text = "Записать"
			save_btn.custom_minimum_size = Vector2(142, 44)
			save_btn.disabled = (slot_idx == 0)
			TRCTheme.style_button(save_btn, "primary", 15, "save")
			save_btn.pressed.connect(func() -> void:
				if SaveManager.save_to_slot(slot_idx):
					_status_lbl.text = "Сохранено в %s" % str(s["slot_label"])
					_refresh_slots()
			)
			row.add_child(save_btn)
		else:
			var load_btn := Button.new()
			load_btn.text = "Загрузить"
			load_btn.custom_minimum_size = Vector2(142, 44)
			load_btn.disabled = not exists
			TRCTheme.style_button(load_btn, "primary", 15, "folder-open")
			load_btn.pressed.connect(func() -> void: _load_and_route(slot_idx))
			row.add_child(load_btn)

		if exists and slot_idx > 0:
			var del_btn := Button.new()
			del_btn.text = "Удалить"
			del_btn.custom_minimum_size = Vector2(124, 44)
			TRCTheme.style_button(del_btn, "danger", 14, "trash-2")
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
