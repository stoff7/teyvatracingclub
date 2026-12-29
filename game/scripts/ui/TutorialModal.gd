class_name TutorialModal
extends Control
## Оверлей с 6 карточками обучения в стиле «Паддок» (TRCTheme).

signal closed

var _cards: Array = []
var _index: int = 0
var _title_lbl: Label
var _keys_lbl: Label
var _body_lbl: Label
var _counter_lbl: Label
var _prev_btn: Button
var _next_btn: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cards = GameState.get_tutorials()
	_build_ui()
	_refresh()
	if SceneRouter.menu_nav != null:
		SceneRouter.menu_nav.register_scope(self, _next_btn)


func _exit_tree() -> void:
	if SceneRouter.menu_nav != null:
		SceneRouter.menu_nav.unregister_scope(self)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_close()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("menu_tab_prev"):
		_on_prev()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("menu_tab_next"):
		_on_next()
		get_viewport().set_input_as_handled()


func _build_ui() -> void:
	TRCTheme.create_modal_backdrop(self, 0.64)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(860, 480)
	panel.add_theme_stylebox_override("panel", TRCTheme.make_paddock_panel(false, 6))
	TRCTheme.attach_paddock_ornament(panel)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	panel.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	vbox.add_child(top_row)

	var ic := TRCTheme.make_icon_rect("book-open", 20, TRCTheme.GOLD)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(ic)

	var header := Label.new()
	header.text = "ПАМЯТКА ПИЛОТА FIA ТЕЙВАТА"
	header.add_theme_font_size_override("font_size", 14)
	header.add_theme_color_override("font_color", TRCTheme.GOLD)
	TRCTheme.apply_font(header, TRCTheme.font_ui_bold())
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(header)

	_counter_lbl = Label.new()
	_counter_lbl.add_theme_font_size_override("font_size", 15)
	_counter_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	TRCTheme.apply_font(_counter_lbl, TRCTheme.font_mono_bold())
	top_row.add_child(_counter_lbl)

	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 34)
	_title_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(_title_lbl, TRCTheme.font_paddock_display())
	vbox.add_child(_title_lbl)

	var key_box := PanelContainer.new()
	var k_sb := StyleBoxFlat.new()
	k_sb.bg_color = Color(TRCTheme.INK_700.r, TRCTheme.INK_700.g, TRCTheme.INK_700.b, 0.85)
	k_sb.border_color = TRCTheme.GOLD_HAIRLINE
	k_sb.set_border_width_all(1)
	k_sb.set_corner_radius_all(6)
	k_sb.content_margin_left = 14
	k_sb.content_margin_right = 14
	k_sb.content_margin_top = 10
	k_sb.content_margin_bottom = 10
	key_box.add_theme_stylebox_override("panel", k_sb)
	vbox.add_child(key_box)

	var key_row := HBoxContainer.new()
	key_row.add_theme_constant_override("separation", 10)
	key_box.add_child(key_row)

	var k_ic := TRCTheme.make_icon_rect("zap", 18, TRCTheme.GOLD_BRIGHT)
	k_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	key_row.add_child(k_ic)

	_keys_lbl = Label.new()
	_keys_lbl.add_theme_font_size_override("font_size", 16)
	_keys_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(_keys_lbl, TRCTheme.font_mono_bold())
	_keys_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_keys_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	key_row.add_child(_keys_lbl)

	_body_lbl = Label.new()
	_body_lbl.add_theme_font_size_override("font_size", 19)
	_body_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_body_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 14)
	vbox.add_child(btn_row)

	_prev_btn = Button.new()
	_prev_btn.text = "Назад"
	_prev_btn.custom_minimum_size = Vector2(140, 46)
	TRCTheme.style_button(_prev_btn, "secondary", 16, "arrow-left")
	_prev_btn.pressed.connect(_on_prev)
	btn_row.add_child(_prev_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_row.add_child(spacer)

	_next_btn = Button.new()
	_next_btn.text = "Далее"
	_next_btn.custom_minimum_size = Vector2(148, 46)
	TRCTheme.style_button(_next_btn, "primary", 16, "arrow-right")
	_next_btn.pressed.connect(_on_next)
	btn_row.add_child(_next_btn)

	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.custom_minimum_size = Vector2(142, 46)
	TRCTheme.style_button(close_btn, "secondary", 16, "x")
	close_btn.pressed.connect(_on_close)
	btn_row.add_child(close_btn)

	TRCTheme.animate_panel_enter(panel)


func _refresh() -> void:
	if _cards.is_empty():
		_title_lbl.text = "Нет карточек обучения"
		_keys_lbl.text = ""
		_body_lbl.text = ""
		_counter_lbl.text = "0 / 0"
		return
	_index = clampi(_index, 0, _cards.size() - 1)
	var card: Dictionary = _cards[_index]
	_title_lbl.text = str(card.get("title", ""))
	_keys_lbl.text = str(card.get("keys", ""))
	_body_lbl.text = str(card.get("body", ""))
	_counter_lbl.text = "%d / %d" % [_index + 1, _cards.size()]
	_prev_btn.disabled = _index == 0
	_next_btn.disabled = _index == _cards.size() - 1


func _on_prev() -> void:
	if _index > 0:
		_index -= 1
		_refresh()


func _on_next() -> void:
	if _index < _cards.size() - 1:
		_index += 1
		_refresh()


func _on_close() -> void:
	closed.emit()
	queue_free()
