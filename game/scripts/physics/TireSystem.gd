class_name TireSystem
extends Node
## Система 4 составов шин (Soft/Medium/Hard/Inter), износа и эффекта «клиффа».

signal cliff_reached(compound: String)
signal compound_changed(new_compound: String)

const COMPOUNDS: Dictionary = {
	"soft": {
		"name": "Soft",
		"letter": "S",
		"color": "#EF4444",
		"dry_grip": 1.10,
		"wet_grip": 0.44,
		"wear_rate": 1.55,
		"dry_overheat_mult": 1.0,
	},
	"medium": {
		"name": "Medium",
		"letter": "M",
		"color": "#FACC15",
		"dry_grip": 1.00,
		"wet_grip": 0.46,
		"wear_rate": 1.00,
		"dry_overheat_mult": 1.0,
	},
	"hard": {
		"name": "Hard",
		"letter": "H",
		"color": "#F1F5F9",
		"dry_grip": 0.94,
		"wet_grip": 0.42,
		"wear_rate": 0.62,
		"dry_overheat_mult": 1.0,
	},
	"inter": {
		"name": "Inter",
		"letter": "I",
		"color": "#22C55E",
		"dry_grip": 0.90,
		"wet_grip": 0.96,
		"wear_rate": 1.05,
		"dry_overheat_mult": 1.85,
	},
}

var compound: String = "medium"
var wear: Array[float] = [100.0, 100.0, 100.0, 100.0] # FL, FR, RL, RR
var compounds_used: Array[String] = ["medium"]
var cliff_triggered: bool = false


func reset(start_compound: String = "medium") -> void:
	compound = start_compound if COMPOUNDS.has(start_compound) else "medium"
	wear = [100.0, 100.0, 100.0, 100.0]
	compounds_used = [compound]
	cliff_triggered = false


func change_compound(new_compound: String) -> void:
	var next := new_compound if COMPOUNDS.has(new_compound) else "medium"
	compound = next
	wear = [100.0, 100.0, 100.0, 100.0]
	if not compounds_used.has(compound):
		compounds_used.append(compound)
	cliff_triggered = false
	compound_changed.emit(compound)


static func is_two_compound_rule_violated(used: Array, rule_enabled: bool, total_laps: int) -> bool:
	if not rule_enabled or total_laps < 3:
		return false
	for c_v: Variant in used:
		var cs := str(c_v)
		if cs == "inter" or cs == "wet":
			return false
	var unique_dry: Dictionary = {}
	for c_v: Variant in used:
		var cs := str(c_v)
		if cs != "":
			unique_dry[cs] = true
	return unique_dry.size() < 2


func update_wear(delta: float, speed_mps: float, steer_abs: float, braking: bool, track_wetness: float, tire_care_stat: float = 7.0) -> void:
	if speed_mps < 4.0:
		return
	var spec: Dictionary = COMPOUNDS.get(compound, COMPOUNDS["medium"])
	var base_rate := float(spec["wear_rate"])
	var care_mult := clampf(1.18 - tire_care_stat * 0.025, 0.72, 1.15)
	var dry_overheat := float(spec["dry_overheat_mult"]) if track_wetness < 0.25 else 1.0

	# В среднем за 1 круг ~30с на скорости ~55м/с: Soft теряет ~22%, Medium ~14%, Hard ~8.5%
	var speed_factor := clampf(speed_mps / 62.0, 0.15, 1.4)
	var load_factor := 0.36 + steer_abs * 0.55 + (0.25 if braking else 0.0)
	var total_drop := base_rate * care_mult * dry_overheat * speed_factor * load_factor * delta

	# Передние шины нагружаются чуть сильнее в поворотах, задние при разгоне
	wear[0] = maxf(0.0, wear[0] - total_drop * (1.05 + steer_abs * 0.18))
	wear[1] = maxf(0.0, wear[1] - total_drop * (1.05 + steer_abs * 0.18))
	wear[2] = maxf(0.0, wear[2] - total_drop * 0.96)
	wear[3] = maxf(0.0, wear[3] - total_drop * 0.96)

	if not cliff_triggered and get_min_wear() < 25.0:
		cliff_triggered = true
		cliff_reached.emit(compound)


func get_grip_multiplier(track_wetness: float) -> float:
	var spec: Dictionary = COMPOUNDS.get(compound, COMPOUNDS["medium"])
	var dry_g := float(spec["dry_grip"])
	var wet_g := float(spec["wet_grip"])
	var surface_grip := lerpf(dry_g, wet_g, clampf(track_wetness, 0.0, 1.0))

	var min_w := get_min_wear()
	var wear_factor := 1.0
	if min_w >= 25.0:
		# Плавное падение 1.00 -> 0.90 от 100% до 25%
		wear_factor = lerpf(0.90, 1.0, (min_w - 25.0) / 75.0)
	else:
		# Жёсткий клифф: 0.90 -> 0.30 ниже 25%
		wear_factor = lerpf(0.30, 0.90, clampf(min_w / 25.0, 0.0, 1.0))

	return surface_grip * wear_factor


func get_speed_multiplier() -> float:
	var min_w := get_min_wear()
	if min_w >= 25.0:
		return 1.0
	return lerpf(0.72, 1.0, clampf(min_w / 25.0, 0.0, 1.0))


func get_min_wear() -> float:
	return minf(minf(wear[0], wear[1]), minf(wear[2], wear[3]))


func get_avg_wear() -> float:
	return (wear[0] + wear[1] + wear[2] + wear[3]) * 0.25


static func get_compound_letter(comp: String) -> String:
	var spec: Dictionary = COMPOUNDS.get(comp, COMPOUNDS["medium"])
	return str(spec["letter"])


static func get_compound_color(comp: String) -> Color:
	match comp:
		"soft":
			return TRCTheme.TIRE_SOFT
		"hard":
			return TRCTheme.TIRE_HARD
		"inter":
			return TRCTheme.TIRE_INTER
		"wet":
			return TRCTheme.TIRE_WET
	return TRCTheme.TIRE_MEDIUM
