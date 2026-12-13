extends Node
## Навигация между сценами с плавным переходом.

const SCENE_MAIN_MENU: String = "res://scenes/menu/MainMenu.tscn"
const SCENE_TEAM_SELECT: String = "res://scenes/menu/TeamSelect.tscn"
const SCENE_MULTIPLAYER_LOBBY: String = "res://scenes/multiplayer/MultiplayerLobby.tscn"
const SCENE_VN: String = "res://scenes/vn/VNScene.tscn"
const SCENE_WEEKEND: String = "res://scenes/weekend/WeekendHub.tscn"
const SCENE_RACE: String = "res://scenes/race/RaceScene.tscn"
const SCENE_FINALE: String = "res://scenes/finale/SeasonFinale.tscn"

var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
var _is_transitioning: bool = false


func _ready() -> void:
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 100
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.04, 0.05, 0.08, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_layer.add_child(_fade_rect)
	add_child(_fade_layer)


func go_to_main_menu() -> void:
	_change_scene(SCENE_MAIN_MENU)


func go_to_team_select() -> void:
	_change_scene(SCENE_TEAM_SELECT)


func go_to_multiplayer_lobby() -> void:
	_change_scene(SCENE_MULTIPLAYER_LOBBY)


func go_to_vn(dialogue_id: String, start_index: int = 0) -> void:
	GameState.current_vn_id = dialogue_id
	GameState.current_vn_index = start_index
	_change_scene(SCENE_VN)


func go_to_weekend_hub() -> void:
	_change_scene(SCENE_WEEKEND)


func start_race(config: RaceConfig) -> void:
	GameState.pending_race_config = config
	_change_scene(SCENE_RACE)


func reload_current_race() -> void:
	_change_scene(SCENE_RACE)


func go_to_season_finale() -> void:
	_change_scene(SCENE_FINALE)


func _change_scene(scene_path: String) -> void:
	if _is_transitioning:
		return
	if DisplayServer.get_name() == "headless":
		get_tree().change_scene_to_file(scene_path)
		return
	_is_transitioning = true
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.16)
	tw.tween_callback(func() -> void:
		get_tree().paused = false
		get_tree().change_scene_to_file(scene_path)
	)
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.2)
	tw.tween_callback(func() -> void:
		_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_is_transitioning = false
	)
