class_name DrivingTutorialOverlay
extends CanvasLayer
## Интерактивное обучение вождению (шейкдаун) в стиле Genshin Impact:
## пауза, затемнение экрана, золотой «прожектор»-вырез и визуальные клавиши-чипы.

signal skip_requested
signal step_closed(step_id: String)

const STEPS: Array[Dictionary] = [
	{
		"id": "start",
		"progress": -1.0,
		"delay": 0.50,
		"sender": "МАГИСТР ВАРКА • ШЕЙКДАУН",
		"title": "Газ и управление",
		"keys": [
			{"key": "W / ↑", "desc": "Газ"},
			{"key": "A / D", "desc": "Поворот"},
		],
		"body": "Добро пожаловать на тестовый круг! Удерживай газ и плавно подруливай. На первом круге соперников нет — спокойно почувствуй болид.",
		"spotlight": Rect2(0.28, 0.32, 0.44, 0.36),
		"card_pos": "top",
		"accept_keys": [KEY_W, KEY_UP, KEY_A, KEY_D, KEY_LEFT, KEY_RIGHT],
	},
	{
		"id": "brake",
		"progress": 0.08,
		"delay": 0.0,
		"sender": "ИНЖЕНЕР • ШЕЙКДАУН",
		"title": "Торможение и траектория",
		"keys": [
			{"key": "S / ↓", "desc": "Тормоз"},
		],
		"body": "Следи за линией на асфальте: зелёная — держи газ, жёлтая — сбрасывай, красная — тормози до входа в поворот! С торможением на прямой болид поворачивает гораздо чётче.",
		"spotlight": Rect2(0.24, 0.42, 0.52, 0.36),
		"card_pos": "top",
		"accept_keys": [KEY_S, KEY_DOWN],
	},
	{
		"id": "ers",
		"progress": 0.22,
		"delay": 0.0,
		"sender": "ИНЖЕНЕР • ШЕЙКДАУН",
		"title": "Ускорение ERS",
		"keys": [
			{"key": "ПРОБЕЛ", "desc": "ERS-буст"},
		],
		"body": "На выходе из поворотов и на длинных прямых зажимай Пробел — батарея ERS даст мощный рывок. Заряд восстанавливается на торможениях.",
		"target_key": "ers",
		"spotlight": Rect2(0.28, 0.84, 0.44, 0.14),
		"card_pos": "center",
		"accept_keys": [KEY_SPACE],
	},
	{
		"id": "drs",
		"progress": 0.42,
		"delay": 0.0,
		"sender": "ИНЖЕНЕР • ШЕЙКДАУН",
		"title": "Крыло DRS",
		"keys": [
			{"key": "E", "desc": "Открыть / закрыть DRS"},
		],
		"body": "В реальных гонках со 2-го круга на сухих прямых открывается зона DRS — нажми [E], чтобы снизить лобовое сопротивление и легко обойти соперника.",
		"target_key": "drs",
		"spotlight": Rect2(0.42, 0.03, 0.16, 0.08),
		"card_pos": "center",
		"accept_keys": [KEY_E],
	},
	{
		"id": "pit",
		"progress": 0.62,
		"delay": 0.0,
		"sender": "ПИТ-УОЛЛ • ШЕЙКДАУН",
		"title": "Шины, повреждения и пит-стоп",
		"keys": [
			{"key": "P", "desc": "Запрос пит-стопа"},
			{"key": "1–5", "desc": "Выбор шин / ремонта"},
		],
		"body": "Если шины стёрлись (<30% — начнёт заносить!) или повреждено крыло, жми [P] и заезжай в боксы. Помни: первая переигровка каждой гонки — бесплатно, дальше за шоколадку!",
		"target_key": "pit",
		"spotlight": Rect2(0.84, 0.62, 0.14, 0.28),
		"card_pos": "center",
		"accept_keys": [KEY_P],
	},
	{
		"id": "camera",
		"progress": 0.80,
		"delay": 0.0,
		"sender": "МАГИСТР ВАРКА • ШЕЙКДАУН",
		"title": "Камера и возврат на трассу",
		"keys": [
			{"key": "C", "desc": "Смена камеры"},
			{"key": "R", "desc": "Возврат на трассу"},
		],
		"body": "Если вылетел в гравий — [R] мгновенно вернёт болид на асфальт. [C] переключает вид. Пересеки финишную черту, чтобы отправиться на Гран-при Мондштадта!",
		"target_key": "camera",
		"spotlight": Rect2(0.84, 0.02, 0.14, 0.24),
		"card_pos": "center",
		"accept_keys": [KEY_C, KEY_R],
	},
]

var _root: Control
var _dim_top: ColorRect
var _dim_bot: ColorRect
var _dim_left: ColorRect
var _dim_right: ColorRect
var _frame: Control
var _card: PanelContainer
var _step_badge_lbl: Label
var _sender_lbl: Label
var _title_lbl: Label
var _keys_row: HBoxContainer
var _body_lbl: Label
var _ok_btn: Button

var _triggered: Dictionary = {}
var _active_step_idx: int = -1
var _elapsed: float = 0.0
var _spot_norm: Rect2 = Rect2(0.28, 0.32, 0.44, 0.36)
var _spot_px: Rect2 = Rect2()
var _hud_targets: Dictionary = {}
var _temp_shown_target: Control = null


func set_hud_targets(targets: Dictionary) -> void:
	_hud_targets = targets


class SpotlightFrame extends Control:
	var target_rect: Rect2 = Rect2()

	func _draw() -> void:
		if target_rect.size.x <= 4.0 or target_rect.size.y <= 4.0:
			return
		draw_rect(target_rect, TRCTheme.GOLD_BRIGHT, false, 2.5)
		var d := 6.0
		var corners: Array[Vector2] = [
			target_rect.position,
			Vector2(target_rect.end.x, target_rect.position.y),
			target_rect.end,
			Vector2(target_rect.position.x, target_rect.end.y),
		]
		for c: Vector2 in corners:
			var pts := PackedVector2Array([
				c + Vector2(0, -d),
				c + Vector2(d, 0),
				c + Vector2(0, d),
				c + Vector2(-d, 0),
			])
			draw_colored_polygon(pts, TRCTheme.GOLD_BRIGHT)


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_root.visible = false


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim_col := Color(TRCTheme.INK_900.r, TRCTheme.INK_900.g, TRCTheme.INK_900.b, 0.72)
	_dim_top = _make_dim(dim_col)
	_dim_bot = _make_dim(dim_col)
	_dim_left = _make_dim(dim_col)
	_dim_right = _make_dim(dim_col)

	var sf := SpotlightFrame.new()
	sf.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(sf)
	_frame = sf

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(640, 0)
	var sb := TRCTheme.make_paddock_panel(false, 6)
	sb.content_margin_left = 32
	sb.content_margin_right = 32
	sb.content_margin_top = 24
	sb.content_margin_bottom = 22
	_card.add_theme_stylebox_override("panel", sb)
	TRCTheme.attach_paddock_ornament(_card)
	_root.add_child(_card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	_card.add_child(vb)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	vb.add_child(top_row)

	var badge := TRCTheme.make_badge("ШАГ 1 / 6", TRCTheme.INK_900, TRCTheme.GOLD, TRCTheme.GOLD_BRIGHT, "", 12, 4)
	_step_badge_lbl = badge.get_meta("label") as Label
	top_row.add_child(badge)

	_sender_lbl = Label.new()
	_sender_lbl.add_theme_font_size_override("font_size", 12)
	_sender_lbl.add_theme_color_override("font_color", TRCTheme.GOLD)
	TRCTheme.apply_font(_sender_lbl, TRCTheme.font_ui_semibold())
	_sender_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(_sender_lbl)

	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 28)
	_title_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(_title_lbl, TRCTheme.font_paddock_display())
	vb.add_child(_title_lbl)

	_keys_row = HBoxContainer.new()
	_keys_row.add_theme_constant_override("separation", 14)
	vb.add_child(_keys_row)

	_body_lbl = Label.new()
	_body_lbl.custom_minimum_size = Vector2(576, 0)
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_lbl.add_theme_font_size_override("font_size", 17)
	_body_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(_body_lbl, TRCTheme.font_ui())
	vb.add_child(_body_lbl)

	vb.add_child(TRCTheme.make_divider())

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	vb.add_child(btn_row)

	var skip_btn := Button.new()
	skip_btn.text = "Пропустить обучение"
	skip_btn.custom_minimum_size = Vector2(0, 44)
	TRCTheme.style_button(skip_btn, "ghost", 15, "arrow-right")
	skip_btn.pressed.connect(_on_skip_pressed)
	btn_row.add_child(skip_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_row.add_child(spacer)

	_ok_btn = Button.new()
	_ok_btn.text = "Понятно [Пробел]"
	_ok_btn.custom_minimum_size = Vector2(220, 44)
	TRCTheme.style_button(_ok_btn, "primary", 16, "check")
	_ok_btn.pressed.connect(_close_active_step)
	btn_row.add_child(_ok_btn)

	get_viewport().size_changed.connect(_relayout)


func _make_dim(col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = col
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(r)
	return r


func _make_keycap(key_text: String, desc_text: String) -> HBoxContainer:
	var wrap := HBoxContainer.new()
	wrap.add_theme_constant_override("separation", 8)

	var cap := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = TRCTheme.INK_700
	sb.border_color = TRCTheme.GOLD
	sb.set_border_width_all(1)
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	cap.add_theme_stylebox_override("panel", sb)
	wrap.add_child(cap)

	var kl := Label.new()
	kl.text = key_text
	kl.add_theme_font_size_override("font_size", 15)
	kl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(kl, TRCTheme.font_mono_bold())
	cap.add_child(kl)

	var dl := Label.new()
	dl.text = desc_text
	dl.add_theme_font_size_override("font_size", 15)
	dl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	dl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wrap.add_child(dl)
	return wrap


func is_showing_step() -> bool:
	return _active_step_idx >= 0


func check_progress(progress: float, delta: float) -> void:
	if _active_step_idx >= 0:
		return
	if SceneRouter.is_transitioning():
		return
	_elapsed += delta
	for i: int in range(STEPS.size()):
		var step: Dictionary = STEPS[i]
		var sid := str(step["id"])
		if bool(_triggered.get(sid, false)):
			continue
		var need_p := float(step["progress"])
		var need_d := float(step["delay"])
		var ok := (_elapsed >= need_d) if need_p < 0.0 else (progress >= need_p)
		if ok:
			_show_step(i)
			return


func _show_step(idx: int) -> void:
	_active_step_idx = idx
	var step: Dictionary = STEPS[idx]
	_triggered[str(step["id"])] = true
	_step_badge_lbl.text = "ШАГ %d / %d" % [idx + 1, STEPS.size()]
	_sender_lbl.text = str(step["sender"])
	_title_lbl.text = str(step["title"])
	_body_lbl.text = str(step["body"])

	for ch: Node in _keys_row.get_children():
		ch.queue_free()
	var keys: Array = step.get("keys", [])
	for k: Variant in keys:
		if k is Dictionary:
			_keys_row.add_child(_make_keycap(str(k.get("key", "")), str(k.get("desc", ""))))

	_spot_norm = step["spotlight"] as Rect2
	_restore_temp_target()
	var t_key := str(step.get("target_key", ""))
	if t_key != "" and _hud_targets.has(t_key):
		var ctrl := _hud_targets[t_key] as Control
		if ctrl != null and is_instance_valid(ctrl) and not ctrl.visible:
			ctrl.visible = true
			_temp_shown_target = ctrl
	_root.visible = true
	_relayout()
	call_deferred("_relayout")
	if DisplayServer.get_name() != "headless":
		get_tree().paused = true
		TRCTheme.animate_panel_enter(_card, 0.20)
		AudioManager.play_sfx("res://assets/audio/sfx/radio_beep_in.wav", -6.0)


func _relayout() -> void:
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	var r := Rect2(
		vp.x * _spot_norm.position.x,
		vp.y * _spot_norm.position.y,
		vp.x * _spot_norm.size.x,
		vp.y * _spot_norm.size.y
	)
	if _active_step_idx >= 0 and _active_step_idx < STEPS.size():
		var t_key := str(STEPS[_active_step_idx].get("target_key", ""))
		if t_key != "" and _hud_targets.has(t_key):
			var ctrl := _hud_targets[t_key] as Control
			if ctrl != null and is_instance_valid(ctrl) and ctrl.is_visible_in_tree():
				var gr := ctrl.get_global_rect()
				if gr.size.x > 4.0 and gr.size.y > 4.0:
					gr = gr.grow(10.0)
					var x0 := clampf(gr.position.x, 4.0, vp.x - 4.0)
					var y0 := clampf(gr.position.y, 4.0, vp.y - 4.0)
					var x1 := clampf(gr.end.x, x0 + 8.0, vp.x - 4.0)
					var y1 := clampf(gr.end.y, y0 + 8.0, vp.y - 4.0)
					r = Rect2(Vector2(x0, y0), Vector2(x1 - x0, y1 - y0))
	_spot_px = r

	_dim_top.position = Vector2(0, 0)
	_dim_top.size = Vector2(vp.x, maxf(0.0, r.position.y))
	_dim_bot.position = Vector2(0, r.end.y)
	_dim_bot.size = Vector2(vp.x, maxf(0.0, vp.y - r.end.y))
	_dim_left.position = Vector2(0, r.position.y)
	_dim_left.size = Vector2(maxf(0.0, r.position.x), r.size.y)
	_dim_right.position = Vector2(r.end.x, r.position.y)
	_dim_right.size = Vector2(maxf(0.0, vp.x - r.end.x), r.size.y)

	if _frame is SpotlightFrame:
		(_frame as SpotlightFrame).target_rect = r
		_frame.queue_redraw()

	var pos_mode := "top"
	if _active_step_idx >= 0 and _active_step_idx < STEPS.size():
		pos_mode = str(STEPS[_active_step_idx].get("card_pos", "top"))
	var cw := 640.0
	_card.size = Vector2(cw, 0.0)
	var ch := clampf(_card.get_combined_minimum_size().y, 210.0, 340.0)
	var cx := clampf((vp.x - cw) * 0.5, 24.0, vp.x - cw - 24.0)
	var cy := 36.0 if pos_mode == "top" else clampf((vp.y - ch) * 0.5, 28.0, vp.y - ch - 28.0)
	_card.position = Vector2(cx, cy)
	_card.size = Vector2(cw, ch)


func _restore_temp_target() -> void:
	if _temp_shown_target != null and is_instance_valid(_temp_shown_target):
		_temp_shown_target.visible = false
	_temp_shown_target = null


func _close_active_step() -> void:
	if _active_step_idx < 0:
		return
	var sid := str(STEPS[_active_step_idx]["id"])
	_active_step_idx = -1
	_restore_temp_target()
	_root.visible = false
	if DisplayServer.get_name() != "headless":
		get_tree().paused = false
		AudioManager.play_sfx("res://assets/audio/sfx/radio_beep_out.wav", -8.0)
	step_closed.emit(sid)


func _on_skip_pressed() -> void:
	_active_step_idx = -1
	_restore_temp_target()
	_root.visible = false
	if DisplayServer.get_name() != "headless":
		get_tree().paused = false
	skip_requested.emit()


func _input(event: InputEvent) -> void:
	if _active_step_idx < 0:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var kc := (event as InputEventKey).physical_keycode
		if kc == KEY_SPACE or kc == KEY_ENTER or kc == KEY_KP_ENTER:
			_close_active_step()
			get_viewport().set_input_as_handled()
			return
		var accept_keys: Array = STEPS[_active_step_idx].get("accept_keys", [])
		if accept_keys.has(kc):
			_close_active_step()
			return
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		if (
			event.is_action_pressed("ui_accept")
			or event.is_action_pressed("accelerate")
			or event.is_action_pressed("brake")
			or event.is_action_pressed("ers_boost")
			or event.is_action_pressed("drs_toggle")
			or event.is_action_pressed("pit_request")
			or event.is_action_pressed("camera_switch")
			or event.is_action_pressed("reset_car")
		):
			_close_active_step()
			get_viewport().set_input_as_handled()
			return
