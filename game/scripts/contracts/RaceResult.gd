class_name RaceResult
extends RefCounted
## Контракт выходных результатов заезда, возвращаемых в SeasonManager / ВН.

var session_type: String = "race"
var round_index: int = 0
var completed: bool = false
var player_position: int = 1
var fastest_lap_driver_id: String = ""
var best_lap_sec: float = 0.0
var total_time_sec: float = 0.0
var standings: Array = []
var player_telemetry: Dictionary = {
	"damage": {
		"front_wing_left": 100.0,
		"front_wing_right": 100.0,
		"rear_wing": 100.0,
		"power_unit": 100.0,
		"suspension": 100.0,
	},
	"pit_stops_count": 0,
	"compounds_used": ["medium"],
	"had_crash": false,
	"neuvillette_penalties": 0,
}


func to_dict() -> Dictionary:
	return {
		"session_type": session_type,
		"round_index": round_index,
		"completed": completed,
		"player_position": player_position,
		"fastest_lap_driver_id": fastest_lap_driver_id,
		"best_lap_sec": best_lap_sec,
		"total_time_sec": total_time_sec,
		"standings": standings.duplicate(true),
		"player_telemetry": player_telemetry.duplicate(true),
	}


static func from_dict(d: Dictionary) -> RaceResult:
	var res := RaceResult.new()
	res.session_type = str(d.get("session_type", "race"))
	res.round_index = int(d.get("round_index", 0))
	res.completed = bool(d.get("completed", false))
	res.player_position = int(d.get("player_position", 1))
	res.fastest_lap_driver_id = str(d.get("fastest_lap_driver_id", ""))
	res.best_lap_sec = float(d.get("best_lap_sec", 0.0))
	res.total_time_sec = float(d.get("total_time_sec", 0.0))
	var raw_standings: Variant = d.get("standings", [])
	if raw_standings is Array:
		res.standings = (raw_standings as Array).duplicate(true)
	var raw_tel: Variant = d.get("player_telemetry", {})
	if raw_tel is Dictionary:
		res.player_telemetry = (raw_tel as Dictionary).duplicate(true)
	return res
