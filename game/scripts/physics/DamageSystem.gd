class_name DamageSystem
extends Node
## Пресетная модель повреждений болида из 5 фиксированных узлов и 3 состояний.

signal damage_updated(node_id: String, hp: float, state: String, delta_hp: float)
signal part_state_changed(node_id: String, new_state: String)

const NODE_IDS: Array[String] = [
	"front_wing_left",
	"front_wing_right",
	"rear_wing",
	"power_unit",
	"suspension",
]

const THRESHOLD_OK: float = 65.0
const THRESHOLD_WARNING: float = 30.0
const IMPACT_COOLDOWN_MS: int = 500
const MIN_IMPACT_SPEED: float = 8.0
const SIDE_AXLE_MIN_SPEED: float = 12.5

# Боковая ось/днище и силовая установка заметно прочнее крыльев в аркадно-симкадном режиме.
const NODE_DAMAGE_MULT: Dictionary = {
	"front_wing_left": 0.90,
	"front_wing_right": 0.90,
	"rear_wing": 0.88,
	"power_unit": 0.48,
	"suspension": 0.42,
}

var health: Dictionary = {}
var _last_impact_ms: int = -10000


func _init() -> void:
	reset_all()


func reset_all() -> void:
	health.clear()
	for node_id: String in NODE_IDS:
		health[node_id] = 100.0


func get_hp(node_id: String) -> float:
	return float(health.get(node_id, 100.0))


func get_state(node_id: String) -> String:
	var hp := get_hp(node_id)
	if hp >= THRESHOLD_OK:
		return "ok"
	if hp >= THRESHOLD_WARNING:
		return "warning"
	return "critical"


func get_all_states() -> Dictionary:
	var out: Dictionary = {}
	for node_id: String in NODE_IDS:
		out[node_id] = get_state(node_id)
	return out


func apply_impact(local_normal: Vector3, impact_speed: float, bypass_cooldown: bool = false) -> String:
	if impact_speed < MIN_IMPACT_SPEED:
		return ""
	var now_ms := Time.get_ticks_msec()
	if not bypass_cooldown and (now_ms - _last_impact_ms) < IMPACT_COOLDOWN_MS:
		return ""
	var primary_node := _resolve_target_node(local_normal)
	if primary_node == "suspension" and impact_speed < SIDE_AXLE_MIN_SPEED:
		return ""
	_last_impact_ms = now_ms

	var base_damage := clampf((impact_speed - MIN_IMPACT_SPEED) * 1.45, 5.0, 52.0)
	_apply_damage_to_node(primary_node, base_damage)

	# Тяжёлый лобовой удар дополнительно бёт силовую установку и второе крыло.
	if local_normal.z > 0.55 and absf(local_normal.x) <= 0.25:
		var other_wing := "front_wing_right" if primary_node == "front_wing_left" else "front_wing_left"
		_apply_damage_to_node(other_wing, base_damage * 0.75)
		if impact_speed >= 28.0:
			_apply_damage_to_node("power_unit", base_damage * 0.45)
	elif primary_node == "suspension" and impact_speed >= 22.0:
		var side_wing := "front_wing_right" if local_normal.x < 0.0 else "front_wing_left"
		_apply_damage_to_node(side_wing, base_damage * 0.45)

	return primary_node


func _resolve_target_node(local_normal: Vector3) -> String:
	# В локальном пространстве болида нос направлен в -Z, правый борт в +X.
	# Нормаль столкновения направлена ОТ препятствия К болиду.
	if local_normal.z > 0.35:
		if local_normal.x < -0.15:
			return "front_wing_right"
		return "front_wing_left"
	if local_normal.z < -0.35:
		return "rear_wing"
	return "suspension"


func _apply_damage_to_node(node_id: String, amount: float) -> void:
	if not health.has(node_id):
		return
	var scaled_amount := amount * float(NODE_DAMAGE_MULT.get(node_id, 1.0))
	var prev_state := get_state(node_id)
	var prev_hp := float(health[node_id])
	var next_hp := clampf(prev_hp - scaled_amount, 0.0, 100.0)
	health[node_id] = next_hp
	var next_state := get_state(node_id)
	damage_updated.emit(node_id, next_hp, next_state, next_hp - prev_hp)
	if next_state != prev_state:
		part_state_changed.emit(node_id, next_state)


func has_any_damage() -> bool:
	for node_id: String in NODE_IDS:
		if get_hp(node_id) < 99.9:
			return true
	return false


func has_significant_damage() -> bool:
	for node_id: String in NODE_IDS:
		if get_state(node_id) != "ok":
			return true
	return false


func repair_all() -> void:
	for node_id: String in NODE_IDS:
		var prev_hp := float(health[node_id])
		if prev_hp < 100.0:
			var prev_state := get_state(node_id)
			health[node_id] = 100.0
			damage_updated.emit(node_id, 100.0, "ok", 100.0 - prev_hp)
			if prev_state != "ok":
				part_state_changed.emit(node_id, "ok")


func repair_wings() -> void:
	for wing_id: String in ["front_wing_left", "front_wing_right", "rear_wing"]:
		var prev_hp := float(health[wing_id])
		if prev_hp < 100.0:
			var prev_state := get_state(wing_id)
			health[wing_id] = 100.0
			damage_updated.emit(wing_id, 100.0, "ok", 100.0 - prev_hp)
			if prev_state != "ok":
				part_state_changed.emit(wing_id, "ok")


func get_physics_modifiers() -> Dictionary:
	var downforce_mult := 1.0
	var steer_bias := 0.0
	var rear_stability_mult := 1.0
	var top_speed_mult := 1.0
	var accel_mult := 1.0
	var brake_mult := 1.0
	var drs_allowed := true

	match get_state("front_wing_left"):
		"warning":
			downforce_mult -= 0.12
			top_speed_mult -= 0.03
			steer_bias += 0.07
		"critical":
			downforce_mult -= 0.28
			top_speed_mult -= 0.08
			steer_bias += 0.18

	match get_state("front_wing_right"):
		"warning":
			downforce_mult -= 0.12
			top_speed_mult -= 0.03
			steer_bias -= 0.07
		"critical":
			downforce_mult -= 0.28
			top_speed_mult -= 0.08
			steer_bias -= 0.18

	match get_state("rear_wing"):
		"warning":
			rear_stability_mult = 0.88
			downforce_mult -= 0.08
		"critical":
			rear_stability_mult = 0.72
			downforce_mult -= 0.18
			drs_allowed = false

	match get_state("power_unit"):
		"warning":
			top_speed_mult -= 0.06
			accel_mult *= 0.92
		"critical":
			top_speed_mult -= 0.14
			accel_mult *= 0.82

	match get_state("suspension"):
		"warning":
			brake_mult = 0.88
			downforce_mult -= 0.08
			top_speed_mult -= 0.04
		"critical":
			brake_mult = 0.72
			downforce_mult -= 0.18
			top_speed_mult -= 0.12
			accel_mult *= 0.85

	return {
		"downforce_mult": maxf(0.28, downforce_mult),
		"steer_bias": steer_bias,
		"rear_stability_mult": rear_stability_mult,
		"top_speed_mult": maxf(0.58, top_speed_mult),
		"accel_mult": accel_mult,
		"brake_mult": brake_mult,
		"drs_allowed": drs_allowed,
	}


static func get_node_label_ru(node_id: String) -> String:
	match node_id:
		"front_wing_left":
			return "Левое переднее крыло"
		"front_wing_right":
			return "Правое переднее крыло"
		"rear_wing":
			return "Заднее крыло"
		"power_unit":
			return "Силовая установка"
		"suspension":
			return "Ось, днище и подвеска"
	return node_id
