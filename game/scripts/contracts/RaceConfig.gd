class_name RaceConfig
extends RefCounted
## Контракт входных параметров заезда для 3D-сцены гонки.

var session_type: String = "race" # practice | q1 | q2 | race
var round_index: int = 0
var track_id: String = "mondstadt"
var laps: int = 12
var player_team_id: String = "barbatos_williams"
var difficulty: String = "racer" # rookie | racer | tutututu
var assists: Dictionary = {
	"racing_line": true,
	"tc": true,
	"abs": true,
}
var upgrades: Dictionary = {
	"speed": 0,
	"downforce": 0,
	"tire_wear": 0,
	"ers_capacity": 0,
}
var starting_grid: Array = []
var player_strategy: Dictionary = {
	"start_compound": "medium",
	"planned_pit_lap": 6,
	"next_compound": "hard",
}
var weather_plan: Dictionary = {
	"mode": "dry",
	"start_state": "dry",
	"rain_start_lap": -1,
	"rain_end_lap": -1,
	"is_fake_shamachurl": false,
}
var multiplayer_mode: bool = false
var multiplayer_roster: Array = []
var player_grid_slot: int = 0
var mp_rules: Dictionary = {
	"collisions_enabled": true,
	"invincible_car": false,
	"tire_wear_mult": 1.0,
	"drs_enabled": true,
	"ers_mode": "normal",
	"bots_enabled": true,
	"custom_laps": 0,
	"bot_count": -1,
	"mandatory_two_compounds": true,
}


func to_dict() -> Dictionary:
	return {
		"session_type": session_type,
		"round_index": round_index,
		"track_id": track_id,
		"laps": laps,
		"player_team_id": player_team_id,
		"difficulty": difficulty,
		"assists": assists.duplicate(true),
		"upgrades": upgrades.duplicate(true),
		"starting_grid": starting_grid.duplicate(),
		"player_strategy": player_strategy.duplicate(true),
		"weather_plan": weather_plan.duplicate(true),
		"multiplayer_mode": multiplayer_mode,
		"multiplayer_roster": multiplayer_roster.duplicate(true),
		"player_grid_slot": player_grid_slot,
		"mp_rules": mp_rules.duplicate(true),
	}


static func from_dict(d: Dictionary) -> RaceConfig:
	var cfg := RaceConfig.new()
	cfg.session_type = str(d.get("session_type", "race"))
	cfg.round_index = int(d.get("round_index", 0))
	cfg.track_id = str(d.get("track_id", "mondstadt"))
	cfg.laps = int(d.get("laps", 12))
	cfg.player_team_id = str(d.get("player_team_id", "barbatos_williams"))
	cfg.difficulty = str(d.get("difficulty", "racer"))
	var raw_assists: Variant = d.get("assists", {})
	if raw_assists is Dictionary:
		cfg.assists = (raw_assists as Dictionary).duplicate(true)
	var raw_upgrades: Variant = d.get("upgrades", {})
	if raw_upgrades is Dictionary:
		cfg.upgrades = (raw_upgrades as Dictionary).duplicate(true)
	var raw_grid: Variant = d.get("starting_grid", [])
	if raw_grid is Array:
		cfg.starting_grid = (raw_grid as Array).duplicate()
	var raw_strat: Variant = d.get("player_strategy", {})
	if raw_strat is Dictionary:
		cfg.player_strategy = (raw_strat as Dictionary).duplicate(true)
	var raw_weather: Variant = d.get("weather_plan", {})
	if raw_weather is Dictionary:
		cfg.weather_plan = (raw_weather as Dictionary).duplicate(true)
	cfg.multiplayer_mode = bool(d.get("multiplayer_mode", false))
	var raw_roster: Variant = d.get("multiplayer_roster", [])
	if raw_roster is Array:
		cfg.multiplayer_roster = (raw_roster as Array).duplicate(true)
	cfg.player_grid_slot = int(d.get("player_grid_slot", 0))
	var raw_rules: Variant = d.get("mp_rules", {})
	if raw_rules is Dictionary and not (raw_rules as Dictionary).is_empty():
		for k: Variant in (raw_rules as Dictionary).keys():
			cfg.mp_rules[k] = (raw_rules as Dictionary)[k]
	return cfg
