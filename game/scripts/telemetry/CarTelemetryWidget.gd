class_name CarTelemetryWidget
extends Control
## Векторная инфографика повреждений (5 узлов) и состояния 4 шин в стиле «Трансляция».

var damage_states: Dictionary = {
	"front_wing_left": "ok",
	"front_wing_right": "ok",
	"rear_wing": "ok",
	"power_unit": "ok",
	"suspension": "ok",
}
var damage_hp: Dictionary = {
	"front_wing_left": 100.0,
	"front_wing_right": 100.0,
	"rear_wing": 100.0,
	"power_unit": 100.0,
	"suspension": 100.0,
}
var tire_wear: Array[float] = [100.0, 100.0, 100.0, 100.0]
var tire_compound: String = "medium"

var _flash_timers: Dictionary = {}
var _damage_alert_timer: float = 0.0
var _panel_style: StyleBoxFlat


func _init() -> void:
	custom_minimum_size = Vector2(226, 224)
	_panel_style = TRCTheme.make_broadcast_panel(Color.TRANSPARENT, 0.0)
	_panel_style.border_color = TRCTheme.GOLD_HAIRLINE
	_panel_style.set_border_width_all(1)


func bind_damage_system(ds: DamageSystem) -> void:
	if ds == null:
		return
	for node_id: String in DamageSystem.NODE_IDS:
		damage_states[node_id] = ds.get_state(node_id)
		damage_hp[node_id] = ds.get_hp(node_id)
	ds.damage_updated.connect(_on_damage_updated)
	queue_redraw()


func update_tires(wear_arr: Array[float], compound: String) -> void:
	tire_wear = wear_arr.duplicate()
	tire_compound = compound
	queue_redraw()


func _on_damage_updated(node_id: String, hp: float, state: String, delta_hp: float) -> void:
	damage_hp[node_id] = hp
	damage_states[node_id] = state
	if delta_hp < 0.0:
		_flash_timers[node_id] = 0.45
		_damage_alert_timer = 3.0
	queue_redraw()


func _process(delta: float) -> void:
	var dirty := false
	if _damage_alert_timer > 0.0:
		_damage_alert_timer = maxf(0.0, _damage_alert_timer - delta)
		_panel_style.border_color = TRCTheme.F1_RED if _damage_alert_timer > 0.0 else TRCTheme.GOLD_HAIRLINE
		_panel_style.set_border_width_all(2 if _damage_alert_timer > 0.0 else 1)
		dirty = true
	if not _flash_timers.is_empty():
		var keys := _flash_timers.keys()
		for k: Variant in keys:
			var t := float(_flash_timers[k]) - delta
			if t <= 0.0:
				_flash_timers.erase(k)
			else:
				_flash_timers[k] = t
		dirty = true
	if dirty:
		queue_redraw()


func _state_color(node_id: String) -> Color:
	var st := str(damage_states.get(node_id, "ok"))
	var base := TRCTheme.FLAG_GREEN
	if st == "warning":
		base = TRCTheme.FLAG_YELLOW
	elif st == "critical":
		base = TRCTheme.F1_RED
	if _flash_timers.has(node_id):
		var pulse := absf(sin(float(_flash_timers[node_id]) * 24.0))
		return base.lerp(TRCTheme.TEXT, pulse * 0.75)
	return base


func _tire_color(pct: float) -> Color:
	if pct >= 55.0:
		return TRCTheme.FLAG_GREEN
	if pct >= 25.0:
		return TRCTheme.FLAG_YELLOW
	return TRCTheme.F1_RED


func _compound_badge() -> Dictionary:
	match tire_compound:
		"soft":
			return {"letter": "S", "color": TRCTheme.TIRE_SOFT}
		"hard":
			return {"letter": "H", "color": TRCTheme.TIRE_HARD}
		"inter":
			return {"letter": "I", "color": TRCTheme.TIRE_INTER}
		"wet":
			return {"letter": "W", "color": TRCTheme.TIRE_WET}
	return {"letter": "M", "color": TRCTheme.TIRE_MEDIUM}


func _draw() -> void:
	var w := size.x
	var h := size.y
	var cx := w * 0.5
	var cy := h * 0.54

	draw_style_box(_panel_style, Rect2(Vector2.ZERO, size))

	var title_font := TRCTheme.font_ui_bold()
	var mono_font := TRCTheme.font_mono_bold()
	draw_string(title_font, Vector2(12, 20), "СОСТОЯНИЕ БОЛИДА", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TRCTheme.GOLD_BRIGHT)

	# Бейдж состава шин в правом верхнем углу
	var badge := _compound_badge()
	draw_circle(Vector2(w - 20, 17), 10.5, badge["color"])
	draw_string(mono_font, Vector2(w - 24, 21), str(badge["letter"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TRCTheme.INK_900)

	# 1. Переднее крыло (левое и правое)
	var fw_l := PackedVector2Array([
		Vector2(cx - 50, cy - 64),
		Vector2(cx - 4, cy - 73),
		Vector2(cx - 4, cy - 57),
		Vector2(cx - 50, cy - 51),
	])
	draw_colored_polygon(fw_l, _state_color("front_wing_left"))

	var fw_r := PackedVector2Array([
		Vector2(cx + 4, cy - 73),
		Vector2(cx + 50, cy - 64),
		Vector2(cx + 50, cy - 51),
		Vector2(cx + 4, cy - 57),
	])
	draw_colored_polygon(fw_r, _state_color("front_wing_right"))

	# 2. Нос, ось и днище (подвеска и шасси)
	var susp_col := _state_color("suspension")
	draw_line(Vector2(cx - 40, cy - 37), Vector2(cx + 40, cy - 37), susp_col, 3.8)
	draw_line(Vector2(cx - 40, cy + 39), Vector2(cx + 40, cy + 39), susp_col, 3.8)
	draw_line(Vector2(cx - 25, cy - 14), Vector2(cx - 22, cy + 50), Color(susp_col.r, susp_col.g, susp_col.b, 0.72), 2.8)
	draw_line(Vector2(cx + 25, cy - 14), Vector2(cx + 22, cy + 50), Color(susp_col.r, susp_col.g, susp_col.b, 0.72), 2.8)
	var nose_poly := PackedVector2Array([
		Vector2(cx - 8, cy - 68),
		Vector2(cx + 8, cy - 68),
		Vector2(cx + 14, cy - 14),
		Vector2(cx - 14, cy - 14),
	])
	draw_colored_polygon(nose_poly, susp_col)

	# 3. Силовая установка
	var pu_poly := PackedVector2Array([
		Vector2(cx - 21, cy - 12),
		Vector2(cx + 21, cy - 12),
		Vector2(cx + 18, cy + 48),
		Vector2(cx - 18, cy + 48),
	])
	draw_colored_polygon(pu_poly, _state_color("power_unit"))

	# Кокпит-контур
	draw_rect(Rect2(cx - 7, cy - 8, 14, 22), TRCTheme.INK_900, true)

	# 4. Заднее крыло
	draw_rect(Rect2(cx - 34, cy + 57, 68, 13), _state_color("rear_wing"), true)

	# 5. Четыре колеса + процент ресурса
	var wheel_offsets: Array[Vector2] = [
		Vector2(cx - 50, cy - 46),
		Vector2(cx + 34, cy - 46),
		Vector2(cx - 52, cy + 28),
		Vector2(cx + 36, cy + 28),
	]
	for i: int in range(4):
		var wp := wheel_offsets[i]
		var pct := float(tire_wear[i]) if i < tire_wear.size() else 100.0
		var t_col := _tire_color(pct)
		draw_rect(Rect2(wp, Vector2(16, 25)), TRCTheme.INK_800, true)
		draw_rect(Rect2(wp, Vector2(16, 25)), t_col, false, 2.0)
		var fill_h := 21.0 * clampf(pct / 100.0, 0.0, 1.0)
		draw_rect(Rect2(wp.x + 3, wp.y + 23.0 - fill_h, 10, fill_h), Color(t_col.r, t_col.g, t_col.b, 0.55), true)
		var txt_x := wp.x - 40 if (i % 2 == 0) else wp.x + 20
		draw_string(mono_font, Vector2(txt_x, wp.y + 17), "%d%%" % int(round(pct)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, t_col)
