class_name StewardSystem
extends RefCounted
## Судейская система FIA (Стюард Нёвиллет): разбор инцидентов, брейк-чеков, подрезок и боковых ударов.


static func evaluate_incident(car_a: Dictionary, car_b: Dictionary, track_ctx: Dictionary) -> Dictionary:
	var track_len := maxf(1.0, float(track_ctx.get("track_len", 2000.0)))
	var half_road := maxf(4.0, float(track_ctx.get("half_road", 8.0)))
	var curvature := float(track_ctx.get("curvature", 0.0))
	var inner_side := float(track_ctx.get("inner_side", 0.0))
	var is_corner := bool(track_ctx.get("is_corner", curvature > 0.10))

	var prog_a := float(car_a.get("progress", 0.0))
	var prog_b := float(car_b.get("progress", 0.0))
	var dz := fposmod(prog_b - prog_a + 0.5, 1.0) - 0.5
	var fwd_sep := dz * track_len # > 0 означает, что B впереди A

	var lat_a := float(car_a.get("lane_offset", 0.0))
	var lat_b := float(car_b.get("lane_offset", 0.0))
	var lvel_a := float(car_a.get("lat_vel", 0.0))
	var lvel_b := float(car_b.get("lat_vel", 0.0))
	var spd_a := float(car_a.get("fwd_speed", 0.0))
	var spd_b := float(car_b.get("fwd_speed", 0.0))
	var brk_a := float(car_a.get("brake_val", 0.0))
	var brk_b := float(car_b.get("brake_val", 0.0))
	var braking_a := bool(car_a.get("braking", brk_a >= 0.45))
	var braking_b := bool(car_b.get("braking", brk_b >= 0.45))

	# 1. Продольный удар (нос в корму)
	if absf(fwd_sep) >= 2.5:
		var b_is_ahead := fwd_sep >= 0.0
		var ahead_tag := "b" if b_is_ahead else "a"
		var behind_tag := "a" if b_is_ahead else "b"
		var ahead_spd := spd_b if b_is_ahead else spd_a
		var behind_spd := spd_a if b_is_ahead else spd_b
		var ahead_brk := brk_b if b_is_ahead else brk_a
		var ahead_braking := braking_b if b_is_ahead else braking_a

		if not is_corner and curvature < 0.08 and (ahead_brk >= 0.55 or ahead_braking) and ahead_spd < behind_spd - 15.0:
			return {"culprit": ahead_tag, "reason": "Брейк-чек на прямой", "severe": true}
		return {
			"culprit": behind_tag,
			"reason": "Удар сзади / позднее торможение",
			"severe": (behind_spd - ahead_spd) > 18.0,
		}

	# 2. Контакт в повороте (дайвбомба, подрезка на апексе, выдавливание)
	if is_corner and absf(inner_side) > 0.5 and absf(fwd_sep) < 3.6:
		var a_is_inner := (lat_a * inner_side) >= (lat_b * inner_side)
		var inner_tag := "a" if a_is_inner else "b"
		var outer_tag := "b" if a_is_inner else "a"
		var inner_lat := lat_a if a_is_inner else lat_b
		var outer_lat := lat_b if a_is_inner else lat_a
		var inner_lvel := lvel_a if a_is_inner else lvel_b
		var outer_lvel := lvel_b if a_is_inner else lvel_a
		var inner_spd := spd_a if a_is_inner else spd_b
		var outer_spd := spd_b if a_is_inner else spd_a
		var in_fwd := -fwd_sep if a_is_inner else fwd_sep # > 0 если inner впереди outer

		var inner_margin := half_road - inner_lat * inner_side
		var outer_margin := half_road + outer_lat * inner_side
		var closing_outer := outer_lvel * inner_side
		var closing_inner := inner_lvel * (-inner_side)

		if in_fwd < -1.4 and inner_spd > outer_spd + 11.0:
			return {"culprit": inner_tag, "reason": "Опасная дайвбомба в повороте", "severe": true}
		if absf(fwd_sep) <= 1.8 and closing_outer > 1.6 and inner_margin < 2.4 and outer_margin > 2.2:
			return {"culprit": outer_tag, "reason": "Подрезка соперника на апексе", "severe": false}
		if absf(fwd_sep) <= 2.4 and closing_inner > 2.0 and outer_margin < 2.4 and inner_margin > 2.2:
			return {"culprit": inner_tag, "reason": "Выдавливание соперника на выходе из поворота", "severe": false}

	# 3. Боковой удар (направление смещения + наличие места для уворота)
	var dir_ab := 1.0 if lat_b >= lat_a else -1.0
	var toward_a := lvel_a * dir_ab
	var toward_b := lvel_b * (-dir_ab)
	var room_a := (lat_a + half_road) if dir_ab > 0.0 else (half_road - lat_a)
	var room_b := (half_road - lat_b) if dir_ab > 0.0 else (lat_b + half_road)

	var score_a := maxf(0.0, toward_a) * 1.4 - maxf(0.0, -toward_a) * 0.8 + (1.2 if room_a > 2.5 else -1.0)
	var score_b := maxf(0.0, toward_b) * 1.4 - maxf(0.0, -toward_b) * 0.8 + (1.2 if room_b > 2.5 else -1.0)

	if toward_a > 1.8 and score_a > score_b + 1.3:
		return {"culprit": "a", "reason": "Опасное смещение в соперника", "severe": toward_a > 4.0}
	if toward_b > 1.8 and score_b > score_a + 1.3:
		return {"culprit": "b", "reason": "Опасное смещение в соперника", "severe": toward_b > 4.0}

	return {"culprit": "none", "reason": "Гоночный инцидент (без штрафа)", "severe": false}
