extends Node
## Навигация между сценами с полноценным стеклянным экраном загрузки для всей игры.

const SCENE_MAIN_MENU: String = "res://scenes/menu/MainMenu.tscn"
const SCENE_TEAM_SELECT: String = "res://scenes/menu/TeamSelect.tscn"
const SCENE_MULTIPLAYER_LOBBY: String = "res://scenes/multiplayer/MultiplayerLobby.tscn"
const SCENE_VN: String = "res://scenes/vn/VNScene.tscn"
const SCENE_WEEKEND: String = "res://scenes/weekend/WeekendHub.tscn"
const SCENE_RACE: String = "res://scenes/race/RaceScene.tscn"
const SCENE_FINALE: String = "res://scenes/finale/SeasonFinale.tscn"

const LOADING_TIPS: Array[String] = [
	"На выходе из медленных шпилек плавнее работай с газом, если выключен TC.",
	"DRS открывается только в специальных зонах и при сухой трассе (со 2-го круга).",
	"Используй [P], чтобы заранее запросить пит-стоп и увидеть маяк своего бокса.",
	"Пресет графики и показ FPS можно переключить во вкладке «Графика» настроек.",
	"Слипстрим за соперником на прямой даёт заметную прибавку к максималке.",
]

var _loading_layer: CanvasLayer
var _loading_root: Control
var _title_lbl: Label
var _status_lbl: Label
var _progress_bar: ProgressBar
var _tip_lbl: Label
var _is_transitioning: bool = false
var menu_nav: MenuControllerNav = null


func _ready() -> void:
	_build_loading_ui()
	menu_nav = MenuControllerNav.new()
	menu_nav.name = "MenuControllerNav"
	add_child(menu_nav)


func _build_loading_ui() -> void:
	_loading_layer = CanvasLayer.new()
	_loading_layer.name = "LoadingScreenLayer"
	_loading_layer.layer = 100
	_loading_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_loading_layer)

	_loading_root = Control.new()
	_loading_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loading_root.modulate.a = 0.0
	_loading_root.visible = false
	_loading_layer.add_child(_loading_root)

	var bg := ColorRect.new()
	bg.color = Color(TRCTheme.INK_900.r, TRCTheme.INK_900.g, TRCTheme.INK_900.b, 0.98)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading_root.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(680, 220)
	card.add_theme_stylebox_override("panel", TRCTheme.make_paddock_panel(false, 6))
	center.add_child(card)
	TRCTheme.attach_paddock_ornament(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	_title_lbl = Label.new()
	_title_lbl.text = "ЗАГРУЗКА..."
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 32)
	_title_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(_title_lbl, TRCTheme.font_paddock_display())
	vb.add_child(_title_lbl)

	_status_lbl = Label.new()
	_status_lbl.text = "Подготовка сцены и материалов..."
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", 15)
	_status_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
	vb.add_child(_status_lbl)

	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.value = 0.0
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(0, 8)
	_progress_bar.add_theme_stylebox_override("background", TRCTheme.make_progress_bg(2))
	_progress_bar.add_theme_stylebox_override("fill", TRCTheme.make_progress_fill(TRCTheme.GOLD, 2))
	vb.add_child(_progress_bar)

	_tip_lbl = Label.new()
	_tip_lbl.text = LOADING_TIPS[0]
	_tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_lbl.add_theme_font_size_override("font_size", 13)
	_tip_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	vb.add_child(_tip_lbl)


func _resolve_loading_title(scene_path: String) -> String:
	match scene_path:
		SCENE_MAIN_MENU:
			return "ГЛАВНОЕ МЕНЮ"
		SCENE_TEAM_SELECT:
			return "ШОУРУМ КОМАНД"
		SCENE_MULTIPLAYER_LOBBY:
			return "ОНЛАЙН-ЛОББИ"
		SCENE_VN:
			return "ПАДДОК • ИСТОРИЯ"
		SCENE_WEEKEND:
			return "УИК-ЭНД ГРАН-ПРИ"
		SCENE_FINALE:
			return "ФИНАЛ СЕЗОНА"
		SCENE_RACE:
			var cfg := GameState.pending_race_config
			if cfg != null:
				if cfg.session_type == "tutorial":
					return "ОБУЧЕНИЕ • ШЕЙКДАУН В МОНДШТАДТЕ"
				return "ЗАГРУЗКА ТРАССЫ • %s" % cfg.track_id.replace("_", " ").to_upper()
			return "ЗАГРУЗКА ГРАН-ПРИ"
		_:
			return "ЗАГРУЗКА..."


func is_transitioning() -> bool:
	return _is_transitioning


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
	var lm := get_node_or_null("/root/LogManager")
	if lm != null and lm.has_method("info"):
		lm.call("info", "SceneRouter", "Transition -> %s" % scene_path)
	if DisplayServer.get_name() == "headless":
		get_tree().change_scene_to_file(scene_path)
		if menu_nav != null:
			menu_nav.on_scene_changed(scene_path)
		return

	_is_transitioning = true
	_title_lbl.text = _resolve_loading_title(scene_path)
	_status_lbl.text = "Подготовка сцены и материалов..."
	_tip_lbl.text = LOADING_TIPS[randi() % LOADING_TIPS.size()]
	_progress_bar.value = 18.0
	_loading_root.visible = true
	_loading_root.mouse_filter = Control.MOUSE_FILTER_STOP

	var tw_in := create_tween()
	tw_in.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw_in.tween_property(_loading_root, "modulate:a", 1.0, 0.14)
	await tw_in.finished

	_progress_bar.value = 42.0
	await get_tree().process_frame
	await get_tree().process_frame

	_status_lbl.text = "Загрузка объектов и освещения..."
	_progress_bar.value = 74.0
	get_tree().paused = false
	get_tree().change_scene_to_file(scene_path)

	await get_tree().process_frame
	await get_tree().process_frame

	_status_lbl.text = "Готово!"
	var tw_bar := create_tween()
	tw_bar.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw_bar.tween_property(_progress_bar, "value", 100.0, 0.12)
	await tw_bar.finished

	var tw_out := create_tween()
	tw_out.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw_out.tween_property(_loading_root, "modulate:a", 0.0, 0.22)
	await tw_out.finished

	_loading_root.visible = false
	_loading_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_is_transitioning = false
	if menu_nav != null:
		menu_nav.on_scene_changed(scene_path)
