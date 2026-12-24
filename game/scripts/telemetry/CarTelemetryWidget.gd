class_name CarTelemetryWidget
extends Control
## Векторная F1-инфографика повреждений (5 узлов) и состояния 4 шин в стеклянном стиле.

const COLOR_OK := Color("#22C55E")
const COLOR_WARN := Color("#FACC15")
const COLOR_CRIT := Color("#F05252")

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
var _panel_style: StyleBoxFlat


func _init() -> void:
	custom_minimum_size = Vector2(246, 260)
	_panel_style = GenshinTheme.make_hud_panel(14, GenshinTheme.BORDER_GLASS_BRIGHT)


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
	queue_redraw()


func _process(delta: float) -> void:
	if _flash_timers.is_empty():
		return
	var keys := _flash_timers.keys()
	for k: Variant in keys:
		var t := float(_flash_timers[k]) - delta
		if t <= 0.0:
			_flash_timers.erase(k)
		else:
			_flash_timers[k] = t
	queue_redraw()


func _state_color(node_id: String) -> Color:
	var st := str(damage_states.get(node_id, "ok"))
	var base := COLOR_OK
	if st == "warning":
		base = COLOR_WARN
	elif st == "critical":
		base = COLOR_CRIT
	if _flash_timers.has(node_id):
		var pulse := absf(sin(float(_flash_timers[node_id]) * 24.0))
		return base.lerp(Color.WHITE, pulse * 0.75)
	return base


func _tire_color(pct: float) -> Color:
	if pct >= 55.0:
		return COLOR_OK
	if pct >= 25.0:
		return COLOR_WARN
	return COLOR_CRIT


func _compound_badge() -> Dictionary:
	match tire_compound:
		"soft":
			return {"letter": "S", "color": Color("#F05252")}
		"hard":
			return {"letter": "H", "color": Color("#F1F5F9")}
		"inter":
			return {"letter": "I", "color": Color("#22C55E")}
	return {"letter": "M", "color": Color("#FACC15")}


func _draw() -> void:
	var w := size.x
	var h := size.y
	var cx := w * 0.5
	var cy := h * 0.53

	draw_style_box(_panel_style, Rect2(Vector2.ZERO, size))

	var title_font := GenshinTheme.font_ui_bold()
	var mono_font := GenshinTheme.font_mono_bold()
	draw_string(title_font, Vector2(14, 22), "ТЕЛЕМЕТРИЯ БОЛИДА", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GenshinTheme.TEXT_LIGHT)

	# Бейдж состава шин в правом верхнем углу
	var badge := _compound_badge()
	draw_circle(Vector2(w - 22, 18), 11.0, badge["color"])
	draw_string(mono_font, Vector2(w - 26, 23), str(badge["letter"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#06111E"))

	# 1. Переднее крыло (левое и правое)
	var fw_l := PackedVector2Array([
		Vector2(cx - 56, cy - 72),
		Vector2(cx - 4, cy - 82),
		Vector2(cx - 4, cy - 64),
		Vector2(cx - 56, cy - 58),
	])
	draw_colored_polygon(fw_l, _state_color("front_wing_left"))

	var fw_r := PackedVector2Array([
		Vector2(cx + 4, cy - 82),
		Vector2(cx + 56, cy - 72),
		Vector2(cx + 56, cy - 58),
		Vector2(cx + 4, cy - 64),
	])
	draw_colored_polygon(fw_r, _state_color("front_wing_right"))

	# 2. Нос, ось и днище (подвеска и шасси)
	var susp_col := _state_color("suspension")
	draw_line(Vector2(cx - 44, cy - 42), Vector2(cx + 44, cy - 42), susp_col, 4.0)
	draw_line(Vector2(cx - 44, cy + 44), Vector2(cx + 44, cy + 44), susp_col, 4.0)
	draw_line(Vector2(cx - 28, cy - 16), Vector2(cx - 25, cy + 56), Color(susp_col.r, susp_col.g, susp_col.b, 0.72), 3.0)
	draw_line(Vector2(cx + 28, cy - 16), Vector2(cx + 25, cy + 56), Color(susp_col.r, susp_col.g, susp_col.b, 0.72), 3.0)
	var nose_poly := PackedVector2Array([
		Vector2(cx - 9, cy - 76),
		Vector2(cx + 9, cy - 76),
		Vector2(cx + 16, cy - 16),
		Vector2(cx - 16, cy - 16),
	])
	draw_colored_polygon(nose_poly, susp_col)

	# 3. Силовая установка
	var pu_poly := PackedVector2Array([
		Vector2(cx - 24, cy - 14),
		Vector2(cx + 24, cy - 14),
		Vector2(cx + 20, cy + 54),
		Vector2(cx - 20, cy + 54),
	])
	draw_colored_polygon(pu_poly, _state_color("power_unit"))

	# Кокпит-контур
	draw_rect(Rect2(cx - 8, cy - 10, 16, 26), Color(0.06, 0.09, 0.14), true)

	# 4. Заднее крыло
	var rw_rect := Rect2(cx - 38, cy + 64, 76, 15)
	draw_rect(rw_rect, _state_color("rear_wing"), true)

	# 5. Четыре колеса + процент ресурса
	var wheel_offsets: Array[Vector2] = [
		Vector2(cx - 56, cy - 52),
		Vector2(cx + 38, cy - 52),
		Vector2(cx - 58, cy + 32),
		Vector2(cx + 40, cy + 32),
	]
	for i: int in range(4):
		var wp := wheel_offsets[i]
		var pct := float(tire_wear[i]) if i < tire_wear.size() else 100.0
		var t_col := _tire_color(pct)
		draw_rect(Rect2(wp, Vector2(18, 28)), Color(0.08, 0.11, 0.17), true)
		draw_rect(Rect2(wp, Vector2(18, 28)), t_col, false, 2.0)
		var fill_h := 24.0 * clampf(pct / 100.0, 0.0, 1.0)
		draw_rect(Rect2(wp.x + 3, wp.y + 26.0 - fill_h, 12, fill_h), Color(t_col.r, t_col.g, t_col.b, 0.55), true)
		var txt_x := wp.x - 38 if (i % 2 == 0) else wp.x + 22
		draw_string(mono_font, Vector2(txt_x, wp.y + 19), "%d%%" % int(round(pct)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, t_col)
