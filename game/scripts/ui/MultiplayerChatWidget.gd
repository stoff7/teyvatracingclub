class_name MultiplayerChatWidget
extends Control
## Общий чат мультиплеера (лобби, гонка, наблюдение) со скрытой командой /bandasha.

signal typing_state_changed(is_typing: bool)

var mode: String = "lobby" # "lobby" | "race"
var roster_fallback: Array = []

var _panel: PanelContainer
var _scroll: ScrollContainer
var _messages_box: VBoxContainer
var _input_edit: LineEdit
var _send_btn: Button
var _collapsed: bool = false
var _toggle_btn: Button

var _secret_popup: PanelContainer
var _secret_list_box: VBoxContainer
var _secret_manual_edit: LineEdit


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	_connect_signals()
	_rebuild_from_history()


func _exit_tree() -> void:
	if NetworkManager.chat_message_received.is_connected(_on_chat_message_received):
		NetworkManager.chat_message_received.disconnect(_on_chat_message_received)
	if NetworkManager.lobby_updated.is_connected(_on_room_updated):
		NetworkManager.lobby_updated.disconnect(_on_room_updated)
	if NetworkManager.bandasha_targets_changed.is_connected(_on_room_updated):
		NetworkManager.bandasha_targets_changed.disconnect(_on_room_updated)


func _connect_signals() -> void:
	if not NetworkManager.chat_message_received.is_connected(_on_chat_message_received):
		NetworkManager.chat_message_received.connect(_on_chat_message_received)
	if not NetworkManager.lobby_updated.is_connected(_on_room_updated):
		NetworkManager.lobby_updated.connect(_on_room_updated)
	if not NetworkManager.bandasha_targets_changed.is_connected(_on_room_updated):
		NetworkManager.bandasha_targets_changed.connect(_on_room_updated)


func is_typing() -> bool:
	if _input_edit != null and _input_edit.has_focus():
		return true
	if _secret_manual_edit != null and _secret_manual_edit.has_focus():
		return true
	return false


func is_secret_popup_open() -> bool:
	return _secret_popup != null and _secret_popup.visible


func focus_input() -> void:
	if _collapsed:
		_set_collapsed(false)
	if _input_edit != null:
		_input_edit.grab_focus()


func release_input_focus() -> void:
	if _input_edit != null and _input_edit.has_focus():
		_input_edit.release_focus()
	if _secret_manual_edit != null and _secret_manual_edit.has_focus():
		_secret_manual_edit.release_focus()
	if _secret_popup != null and _secret_popup.visible:
		_secret_popup.visible = false
	typing_state_changed.emit(false)


func _build_ui() -> void:
	var root_vbox := VBoxContainer.new()
	if mode == "lobby":
		root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		root_vbox.anchor_left = 0.0
		root_vbox.anchor_right = 0.0
		root_vbox.anchor_top = 1.0
		root_vbox.anchor_bottom = 1.0
		root_vbox.offset_left = 24.0
		root_vbox.offset_right = 384.0
		root_vbox.offset_top = -256.0
		root_vbox.offset_bottom = -24.0
		root_vbox.alignment = BoxContainer.ALIGNMENT_END
	root_vbox.add_theme_constant_override("separation", 6)
	root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_vbox)

	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(TRCTheme.INK_800.r, TRCTheme.INK_800.g, TRCTheme.INK_800.b, 0.86 if mode == "lobby" else 0.72)
	sb.border_color = TRCTheme.GOLD_HAIRLINE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6 if mode == "lobby" else 2)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	_panel.add_theme_stylebox_override("panel", sb)
	if mode == "lobby":
		_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_panel.custom_minimum_size = Vector2(0, 128)
	else:
		_panel.custom_minimum_size = Vector2(360, 198)
	root_vbox.add_child(_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	_panel.add_child(v)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	v.add_child(hdr)

	var title := Label.new()
	title.text = "ЧАТ КОМНАТЫ" if mode == "lobby" else "ЧАТ [T]"
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(title, TRCTheme.font_ui_bold())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	if mode == "race":
		_toggle_btn = Button.new()
		_toggle_btn.text = "–"
		_toggle_btn.custom_minimum_size = Vector2(26, 22)
		_toggle_btn.focus_mode = Control.FOCUS_NONE
		TRCTheme.style_button(_toggle_btn, "ghost", 12)
		_toggle_btn.pressed.connect(func() -> void: _set_collapsed(not _collapsed))
		hdr.add_child(_toggle_btn)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(_scroll)

	_messages_box = VBoxContainer.new()
	_messages_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_messages_box.add_theme_constant_override("separation", 2)
	_scroll.add_child(_messages_box)

	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 6)
	v.add_child(input_row)

	_input_edit = LineEdit.new()
	_input_edit.placeholder_text = "Сообщение..."
	_input_edit.max_length = 160
	_input_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_input_edit.custom_minimum_size = Vector2(0, 32)
	_input_edit.add_theme_font_size_override("font_size", 13)
	_input_edit.text_submitted.connect(_on_submit_text)
	_input_edit.focus_entered.connect(func() -> void: typing_state_changed.emit(true))
	_input_edit.focus_exited.connect(func() -> void:
		if not is_typing():
			typing_state_changed.emit(false)
	)
	input_row.add_child(_input_edit)

	_send_btn = Button.new()
	_send_btn.text = "→"
	_send_btn.custom_minimum_size = Vector2(38, 32)
	_send_btn.focus_mode = Control.FOCUS_NONE
	TRCTheme.style_button(_send_btn, "secondary", 13)
	_send_btn.pressed.connect(func() -> void: _on_submit_text(_input_edit.text))
	input_row.add_child(_send_btn)

	_build_secret_popup()


func _set_collapsed(next_val: bool) -> void:
	_collapsed = next_val
	if _scroll != null:
		_scroll.visible = not _collapsed
	if _input_edit != null:
		_input_edit.get_parent().visible = not _collapsed
	if _panel != null:
		_panel.custom_minimum_size = Vector2(360, 34 if _collapsed else 198)
	if _toggle_btn != null:
		_toggle_btn.text = "+" if _collapsed else "–"


func _build_secret_popup() -> void:
	_secret_popup = PanelContainer.new()
	_secret_popup.visible = false
	_secret_popup.z_index = 40
	var sb := TRCTheme.make_paddock_panel(false, 6)
	sb.border_color = TRCTheme.F1_RED
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	_secret_popup.add_theme_stylebox_override("panel", sb)
	if mode == "lobby":
		_secret_popup.anchor_left = 0.0
		_secret_popup.anchor_right = 1.0
		_secret_popup.anchor_top = 0.0
		_secret_popup.anchor_bottom = 0.0
		_secret_popup.offset_top = -235.0
		_secret_popup.offset_bottom = -8.0
	else:
		_secret_popup.anchor_left = 0.0
		_secret_popup.anchor_right = 0.0
		_secret_popup.anchor_top = 1.0
		_secret_popup.anchor_bottom = 1.0
		_secret_popup.offset_left = 24.0
		_secret_popup.offset_right = 404.0
		_secret_popup.offset_top = -515.0
		_secret_popup.offset_bottom = -230.0
	add_child(_secret_popup)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_secret_popup.add_child(v)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	v.add_child(hdr)

	var lbl := Label.new()
	lbl.text = "Секретный список"
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", TRCTheme.F1_RED)
	TRCTheme.apply_font(lbl, TRCTheme.font_ui_bold())
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(lbl)

	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.custom_minimum_size = Vector2(78, 28)
	close_btn.focus_mode = Control.FOCUS_NONE
	TRCTheme.style_button(close_btn, "ghost", 12)
	close_btn.pressed.connect(func() -> void: _secret_popup.visible = false)
	hdr.add_child(close_btn)

	var list_scroll := ScrollContainer.new()
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.custom_minimum_size = Vector2(0, 120)
	v.add_child(list_scroll)

	_secret_list_box = VBoxContainer.new()
	_secret_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_secret_list_box.add_theme_constant_override("separation", 4)
	list_scroll.add_child(_secret_list_box)

	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 6)
	v.add_child(add_row)

	_secret_manual_edit = LineEdit.new()
	_secret_manual_edit.placeholder_text = "Добавить ник вручную..."
	_secret_manual_edit.max_length = 24
	_secret_manual_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_secret_manual_edit.add_theme_font_size_override("font_size", 13)
	_secret_manual_edit.text_submitted.connect(_on_manual_add_nick)
	_secret_manual_edit.focus_entered.connect(func() -> void: typing_state_changed.emit(true))
	_secret_manual_edit.focus_exited.connect(func() -> void:
		if not is_typing():
			typing_state_changed.emit(false)
	)
	add_row.add_child(_secret_manual_edit)

	var add_btn := Button.new()
	add_btn.text = "+"
	add_btn.custom_minimum_size = Vector2(36, 30)
	add_btn.focus_mode = Control.FOCUS_NONE
	TRCTheme.style_button(add_btn, "primary", 14)
	add_btn.pressed.connect(func() -> void: _on_manual_add_nick(_secret_manual_edit.text))
	add_row.add_child(add_btn)


func _on_submit_text(raw: String) -> void:
	var txt := raw.strip_edges()
	_input_edit.text = ""
	if txt == "":
		_input_edit.release_focus()
		typing_state_changed.emit(false)
		return

	# Секретная команда — перехватывается локально и никогда не отправляется в общий чат
	if txt.to_lower() == "/bandasha":
		_open_secret_popup()
		_input_edit.release_focus()
		typing_state_changed.emit(false)
		return
	if txt.to_lower().begins_with("/bandasha "):
		var arg := txt.substr(10).strip_edges()
		if arg != "":
			NetworkManager.add_bandasha_target(arg, 0)
			NetworkManager.add_local_system_chat("Добавлено в список: %s" % arg)
		_refresh_secret_list()
		_input_edit.release_focus()
		typing_state_changed.emit(false)
		return

	NetworkManager.send_chat_message(txt)
	if mode == "race":
		_input_edit.release_focus()
		typing_state_changed.emit(false)


func _on_manual_add_nick(raw: String) -> void:
	var nick := raw.strip_edges()
	if nick == "":
		return
	_secret_manual_edit.text = ""
	NetworkManager.add_bandasha_target(nick, 0)
	NetworkManager.add_local_system_chat("Добавлено в список: %s" % nick)
	_refresh_secret_list()


func _open_secret_popup() -> void:
	_refresh_secret_list()
	_secret_popup.visible = true


func _collect_room_humans() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen_ids: Dictionary = {}
	for p_var: Variant in NetworkManager.players_ordered:
		if p_var is Dictionary:
			var pd := p_var as Dictionary
			var pid := int(pd.get("peer_id", 0))
			if pid > 0 and not seen_ids.has(pid):
				seen_ids[pid] = true
				out.append({"peer_id": pid, "name": str(pd.get("name", "Пилот"))})
	for r_var: Variant in roster_fallback:
		if r_var is Dictionary:
			var rd := r_var as Dictionary
			if bool(rd.get("is_bot", true)):
				continue
			var pid := int(rd.get("peer_id", 0))
			if pid > 0 and not seen_ids.has(pid):
				seen_ids[pid] = true
				out.append({"peer_id": pid, "name": str(rd.get("name", "Пилот"))})
	if out.is_empty():
		var local_name := NetworkManager.my_player_name.strip_edges()
		if local_name == "":
			local_name = GameState.player_name
		out.append({"peer_id": NetworkManager.my_peer_id, "name": local_name})
	return out


func _refresh_secret_list() -> void:
	if _secret_list_box == null:
		return
	for ch: Node in _secret_list_box.get_children():
		ch.queue_free()

	var humans := _collect_room_humans()
	for hd: Dictionary in humans:
		var pid := int(hd.get("peer_id", 0))
		var pname := str(hd.get("name", "Пилот"))
		var builtin_hit := MultiplayerPrank.is_target_name(pname, [])
		var dynamic_hit := NetworkManager.is_bandasha_active_for(pname, pid)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_secret_list_box.add_child(row)

		var name_lbl := Label.new()
		name_lbl.text = pname + (" [авто]" if builtin_hit else "")
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 13)
		name_lbl.add_theme_color_override("font_color", TRCTheme.F1_RED if (builtin_hit or dynamic_hit) else TRCTheme.TEXT)
		row.add_child(name_lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(92, 26)
		btn.focus_mode = Control.FOCUS_NONE
		if dynamic_hit:
			btn.text = "Убрать"
			TRCTheme.style_button(btn, "danger", 12)
			btn.pressed.connect(func() -> void:
				NetworkManager.remove_bandasha_target(pname, pid)
				_refresh_secret_list()
			)
		else:
			btn.text = "Добавить"
			TRCTheme.style_button(btn, "secondary", 12)
			btn.pressed.connect(func() -> void:
				NetworkManager.add_bandasha_target(pname, pid)
				_refresh_secret_list()
			)
		row.add_child(btn)


func _on_room_updated() -> void:
	if _secret_popup != null and _secret_popup.visible:
		_refresh_secret_list()


func _rebuild_from_history() -> void:
	if _messages_box == null:
		return
	for ch: Node in _messages_box.get_children():
		ch.queue_free()
	for entry: Dictionary in NetworkManager.chat_history:
		_append_message_label(entry)


func _on_chat_message_received(entry: Dictionary) -> void:
	_append_message_label(entry)


func _append_message_label(entry: Dictionary) -> void:
	if _messages_box == null:
		return
	var lbl := Label.new()
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 13 if mode == "lobby" else 12)
	var sender := str(entry.get("sender", "Пилот"))
	var txt := str(entry.get("text", ""))
	if bool(entry.get("is_system", false)):
		lbl.text = "• %s" % txt
		lbl.add_theme_color_override("font_color", TRCTheme.F1_RED)
	else:
		lbl.text = "%s: %s" % [sender, txt]
		lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT if bool(entry.get("is_local", false)) else TRCTheme.TEXT)
	_messages_box.add_child(lbl)
	while _messages_box.get_child_count() > 60:
		var old := _messages_box.get_child(0)
		_messages_box.remove_child(old)
		old.queue_free()
	call_deferred("_scroll_to_bottom")


func _scroll_to_bottom() -> void:
	if is_instance_valid(_scroll):
		_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)
