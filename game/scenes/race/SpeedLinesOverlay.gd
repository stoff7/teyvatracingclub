class_name SpeedLinesOverlay
extends Control
## Лёгкий 2D-оверлей радиальных линий скорости по краям экрана (фейковый Motion Blur).

var _intensity: float = 0.0
var _phase: float = 0.0
var _boost_tint: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func update_speed_lines(delta: float, speed_kmh: float, drs_on: bool, ers_on: bool, enabled: bool) -> void:
	var target := 0.0
	if enabled and speed_kmh >= 245.0:
		target = clampf((speed_kmh - 245.0) / 85.0, 0.0, 0.55) + (0.18 if drs_on else 0.0) + (0.17 if ers_on else 0.0)
		target = clampf(target, 0.0, 0.90)
	_intensity = lerpf(_intensity, target, 1.0 - exp(-8.0 * maxf(delta, 0.0)))
	if _intensity < 0.01:
		_intensity = 0.0
		visible = false
		return
	visible = true
	_phase = fposmod(_phase + maxf(delta, 0.0) * 14.0, TAU)
	_boost_tint = 1.0 if (drs_on or ers_on) else 0.0
	queue_redraw()


func _draw() -> void:
	if _intensity < 0.01:
		return
	var s := size
	var center := s * 0.5
	var diag := s.length()
	if diag <= 1.0:
		return
	var count := 28
	var base_col := Color(0.92, 0.96, 1.0)
	if _boost_tint > 0.5:
		base_col = base_col.lerp(Color(0.68, 0.96, 1.0), 0.45)
	for i: int in range(count):
		var frac := float(i) / float(count)
		var angle := frac * TAU + sin(_phase * 0.7 + float(i) * 2.13) * 0.035
		var pulse := 0.55 + 0.45 * sin(_phase * 1.9 + float(i) * 1.71)
		var alpha := clampf(_intensity * 0.34 * pulse, 0.0, 0.34)
		if alpha < 0.015:
			continue
		var r_inner := diag * lerpf(0.44, 0.38, clampf(_intensity, 0.0, 1.0) * (0.6 + 0.4 * pulse))
		var r_outer := diag * 0.54
		var dir := Vector2(cos(angle), sin(angle))
		var width := lerpf(1.2, 2.2, pulse * _intensity)
		draw_line(center + dir * r_inner, center + dir * r_outer, Color(base_col.r, base_col.g, base_col.b, alpha), width, true)
