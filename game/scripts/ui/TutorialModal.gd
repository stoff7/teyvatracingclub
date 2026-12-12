class_name TutorialModal
extends Control
## Оверлей с 6 карточками обучения из data/tutorials.json.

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


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.06, 0.84)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(840, 460)
	panel.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 16))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	panel.add_child(vbox)

	var top_row := HBoxContainer.new()
	vbox.add_child(top_row)

	var header := Label.new()
	header.text = "✦  ПАМЯТКА ПИЛОТА FIA ТЕЙВАТА  ✦"
	header.add_theme_font_size_override("font_size", 16)
	header.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(header)

	_counter_lbl = Label.new()
	_counter_lbl.add_theme_font_size_override("font_size", 16)
	_counter_lbl.add_theme_color_override("font_color", Color("#94A3B8"))
	top_row.add_child(_counter_lbl)

	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 30)
	_title_lbl.add_theme_color_override("font_color", Color("#F8FAFC"))
	vbox.add_child(_title_lbl)

	var key_box := PanelContainer.new()
	var key_sb := StyleBoxFlat.new()
	key_sb.bg_color = Color("#1E293B")
	key_sb.set_corner_radius_all(8)
	key_sb.content_margin_left = 14
	key_sb.content_margin_right = 14
	key_sb.content_margin_top = 10
	key_sb.content_margin_bottom = 10
	key_box.add_theme_stylebox_override("panel", key_sb)
	vbox.add_child(key_box)

	_keys_lbl = Label.new()
	_keys_lbl.add_theme_font_size_override("font_size", 17)
	_keys_lbl.add_theme_color_override("font_color", Color("#38BDF8"))
	_keys_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	key_box.add_child(_keys_lbl)

	_body_lbl = Label.new()
	_body_lbl.add_theme_font_size_override("font_size", 21)
	_body_lbl.add_theme_color_override("font_color", Color("#E2E8F0"))
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_body_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 14)
	vbox.add_child(btn_row)

	_prev_btn = Button.new()
	_prev_btn.text = "← Назад"
	_prev_btn.custom_minimum_size = Vector2(140, 48)
	GenshinTheme.style_button(_prev_btn, false, 17)
	_prev_btn.pressed.connect(_on_prev)
	btn_row.add_child(_prev_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_row.add_child(spacer)

	_next_btn = Button.new()
	_next_btn.text = "Далее →"
	_next_btn.custom_minimum_size = Vector2(150, 48)
	GenshinTheme.style_button(_next_btn, true, 17)
	_next_btn.pressed.connect(_on_next)
	btn_row.add_child(_next_btn)

	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.custom_minimum_size = Vector2(150, 48)
	GenshinTheme.style_button(close_btn, false, 17)
	close_btn.pressed.connect(_on_close)
	btn_row.add_child(close_btn)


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
