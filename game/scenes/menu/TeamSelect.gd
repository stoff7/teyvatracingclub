extends Control
## 3D-шоурум выбора 1 из 9 команд Тейвата: один крупный болид в центре без авто-вращения, анимация смены, ракурсы, шины и DRS.

const TEAM_BG_MAP: Dictionary = {
	"barbatos_williams": "res://assets/2d/backgrounds/track_mondstadt.png",
	"liyue_jade": "res://assets/2d/backgrounds/track_liyue.png",
	"narukami_electro": "res://assets/2d/backgrounds/track_inazuma.png",
	"akademiya_green": "res://assets/2d/backgrounds/track_sumeru_forest.png",
	"deshret_papaya": "res://assets/2d/backgrounds/track_sumeru_desert.png",
	"fontaine_arrows": "res://assets/2d/backgrounds/track_fontaine.png",
	"red_boar": "res://assets/2d/backgrounds/track_natlan.png",
	"fatui_haas": "res://assets/2d/backgrounds/track_snezhnaya.png",
	"nodkrai_gp": "res://assets/2d/backgrounds/track_nodkrai.png",
}

const CAMERA_PRESETS: Array[Dictionary] = [
	{"id": "hero", "label": "3/4 Шоурум", "pos": Vector3(0.0, 1.85, 5.85), "look": Vector3(0.0, 0.45, 0.0), "fov": 38.0},
	{"id": "profile", "label": "Профиль", "pos": Vector3(4.90, 1.20, 0.55), "look": Vector3(0.0, 0.48, 0.0), "fov": 35.0},
	{"id": "nose", "label": "Нос / Аэро", "pos": Vector3(-1.75, 0.88, 4.45), "look": Vector3(0.0, 0.42, -0.30), "fov": 42.0},
]

const COMPOUND_OPTIONS: Array[Array] = [
	["soft", "SOFT", TRCTheme.TIRE_SOFT],
	["medium", "MED", TRCTheme.TIRE_MEDIUM],
	["hard", "HARD", TRCTheme.TIRE_HARD],
	["inter", "INTER", TRCTheme.TIRE_INTER],
]

var _teams: Array = []
var _selected_id: String = "barbatos_williams"
var _selected_idx: int = 0
var _team_buttons: Dictionary = {}

# Динамический фон региона с плавным кроссфейдом
var _bg_prev: TextureRect
var _bg_current: TextureRect
var _bg_tween: Tween
var _current_bg_path: String = ""

# 3D-шоурум (1 крупный болид в центре)
var _showroom_vp: SubViewport
var _showroom_env: Environment
var _showroom_key_light: DirectionalLight3D
var _camera_3d: Camera3D
var _hero_light: OmniLight3D
var _spot_light: SpotLight3D
var _podium_ring_mat: StandardMaterial3D
var _hero_slot: Node3D
var _hero_car_holder: Node3D
var _hero_car_visual: F1CarVisual
var _swap_tween: Tween
var _swap_wheel_speed: float = 0.0
var _drum_caption_lbl: Label
var _dragging_car: bool = false
var _hero_yaw: float = 0.56
var _active_cam_idx: int = 0
var _cam_preset_btns: Array[Button] = []
var _preview_compound: String = "soft"
var _compound_btns: Dictionary = {}
var _preview_drs_open: bool = false
var _drs_btn: Button

# Правое досье команды
var _detail_banner: ColorRect
var _detail_logo_panel: PanelContainer
var _detail_logo: TextureRect
var _detail_nation: Label
var _detail_name: Label
var _detail_ref: Label
var _detail_desc: Label
var _roster_values: Dictionary = {}
var _stat_bars: Dictionary = {}
var _stat_vals: Dictionary = {}
var _stat_tween: Tween
var _diff_buttons: Dictionary = {}
var _quick_track_id: String = "mondstadt"


func _ready() -> void:
	LogManager.info("TeamSelect", "Enter TeamSelect scene")
	_teams = GameState.get_all_teams()
	_selected_id = GameState.selected_team_id
	_selected_idx = _find_team_index(_selected_id)
	_build_ui()
	_apply_graphics_settings()
	if not GraphicsSettings.settings_changed.is_connected(_apply_graphics_settings):
		GraphicsSettings.settings_changed.connect(_apply_graphics_settings)
	_select_team(_selected_id, false)
	_select_difficulty(GameState.difficulty)
	_set_camera_preset(0)
	_set_preview_compound(_preview_compound)
	if SceneRouter.menu_nav != null:
		SceneRouter.menu_nav.focus_default_deferred(self, _team_buttons.get(_selected_id, null) as Control)


func _exit_tree() -> void:
	if GraphicsSettings.settings_changed.is_connected(_apply_graphics_settings):
		GraphicsSettings.settings_changed.disconnect(_apply_graphics_settings)
	if _bg_tween != null and _bg_tween.is_valid():
		_bg_tween.kill()
	if _stat_tween != null and _stat_tween.is_valid():
		_stat_tween.kill()
	if _swap_tween != null and _swap_tween.is_valid():
		_swap_tween.kill()


func _apply_graphics_settings() -> void:
	var cfg := GraphicsSettings.get_preset_config()
	if _showroom_vp != null:
		if DisplayServer.get_name() == "headless":
			_showroom_vp.msaa_3d = Viewport.MSAA_DISABLED
			_showroom_vp.use_taa = false
		else:
			_showroom_vp.msaa_3d = int(cfg.get("msaa_3d", Viewport.MSAA_2X))
			_showroom_vp.screen_space_aa = int(cfg.get("screen_space_aa", Viewport.SCREEN_SPACE_AA_DISABLED))
			_showroom_vp.use_taa = bool(cfg.get("use_taa", false))
			_showroom_vp.scaling_3d_scale = float(cfg.get("render_scale", 1.0))
	if _showroom_env != null:
		_showroom_env.glow_enabled = bool(cfg.get("glow", true))
		_showroom_env.ssao_enabled = false
		_showroom_env.ssil_enabled = false
	if _showroom_key_light != null:
		_showroom_key_light.shadow_enabled = bool(cfg.get("shadows_enabled", true))


func _find_team_index(team_id: String) -> int:
	for i: int in range(_teams.size()):
		if _teams[i] is Dictionary and str((_teams[i] as Dictionary).get("id", "")) == team_id:
			return i
	return 0


func _process(delta: float) -> void:
	if _teams.is_empty():
		return

	if _camera_3d != null:
		var cp: Dictionary = CAMERA_PRESETS[clampi(_active_cam_idx, 0, CAMERA_PRESETS.size() - 1)]
		var target_pos: Vector3 = cp["pos"] as Vector3
		var target_look: Vector3 = cp["look"] as Vector3
		var target_fov := float(cp["fov"])
		var cam_alpha := 1.0 - exp(-6.5 * delta)
		_camera_3d.position = _camera_3d.position.lerp(target_pos, cam_alpha)
		_camera_3d.look_at(target_look, Vector3.UP)
		_camera_3d.fov = lerpf(_camera_3d.fov, target_fov, cam_alpha)

	if _hero_car_holder != null:
		var pads := Input.get_connected_joypads()
		for jid: int in pads:
			var rx := Input.get_joy_axis(jid, JOY_AXIS_RIGHT_X)
			if absf(rx) >= 0.20:
				_hero_yaw = wrapf(_hero_yaw + rx * 2.2 * delta, -PI, PI)
				break
		_hero_car_holder.rotation.y = lerp_angle(_hero_car_holder.rotation.y, _hero_yaw, 1.0 - exp(-10.0 * delta))
	if _hero_car_visual != null:
		_hero_car_visual.update_visuals(delta, _swap_wheel_speed, 0.0, false, _preview_drs_open)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.keycode == KEY_LEFT or k.keycode == KEY_A:
			_step_team(-1)
			get_viewport().set_input_as_handled()
		elif k.keycode == KEY_RIGHT or k.keycode == KEY_D:
			_step_team(1)
			get_viewport().set_input_as_handled()
		elif k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER:
			_on_confirm_team()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("menu_tab_prev"):
		_step_team(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("menu_tab_next"):
		_step_team(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		if SceneRouter.menu_nav == null or SceneRouter.menu_nav.get_active_scope_count() == 0:
			SceneRouter.go_to_main_menu()
			get_viewport().set_input_as_handled()


func _build_ui() -> void:
	_build_dynamic_backdrop()

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 38)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_right", 38)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	margin.add_child(outer)

	# Верхняя стеклянная полоса навигации
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 16)
	outer.add_child(top_bar)

	var back_btn := Button.new()
	back_btn.text = "В меню"
	back_btn.custom_minimum_size = Vector2(132, 44)
	TRCTheme.style_button(back_btn, "secondary", 15, "arrow-left")
	back_btn.pressed.connect(func() -> void: SceneRouter.go_to_main_menu())
	top_bar.add_child(back_btn)

	var heading := Label.new()
	heading.text = "Шоурум команд • Тейват Гран-при"
	heading.add_theme_font_size_override("font_size", 32)
	heading.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(heading, TRCTheme.font_paddock_display())
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(heading)

	var mode_pill := TRCTheme.make_badge(
		"КАРЬЕРА • 9 ЭТАПОВ" if GameState.in_career_mode else "БЫСТРЫЙ ЗАЕЗД",
		TRCTheme.GOLD_BRIGHT,
		TRCTheme.INK_PANEL,
		TRCTheme.GOLD_HAIRLINE,
		"flag" if GameState.in_career_mode else "zap",
		12
	)
	top_bar.add_child(mode_pill)

	# Основной сплит
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 20)
	outer.add_child(split)

	var stage_col := VBoxContainer.new()
	stage_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_col.add_theme_constant_override("separation", 10)
	split.add_child(stage_col)

	var stage_card := PanelContainer.new()
	stage_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_card.clip_contents = true
	var stage_sb := StyleBoxFlat.new()
	stage_sb.bg_color = Color(TRCTheme.INK_900.r, TRCTheme.INK_900.g, TRCTheme.INK_900.b, 0.94)
	stage_sb.border_color = TRCTheme.GOLD_HAIRLINE
	stage_sb.set_border_width_all(1)
	stage_sb.set_corner_radius_all(8)
	stage_card.add_theme_stylebox_override("panel", stage_sb)
	stage_col.add_child(stage_card)

	var stage_wrap := Control.new()
	stage_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_wrap.gui_input.connect(_on_stage_gui_input)
	stage_card.add_child(stage_wrap)

	_build_3d_showroom(stage_wrap)
	_build_stage_overlays(stage_wrap)

	# Нижний док из 9 эмблем конструкторов
	var dock_panel := PanelContainer.new()
	var dock_sb := TRCTheme.make_paddock_panel(false, 6)
	dock_sb.content_margin_left = 14
	dock_sb.content_margin_right = 14
	dock_sb.content_margin_top = 10
	dock_sb.content_margin_bottom = 10
	dock_panel.add_theme_stylebox_override("panel", dock_sb)
	TRCTheme.attach_paddock_ornament(dock_panel)
	stage_col.add_child(dock_panel)

	var dock_row := HBoxContainer.new()
	dock_row.alignment = BoxContainer.ALIGNMENT_CENTER
	dock_row.add_theme_constant_override("separation", 8)
	dock_panel.add_child(dock_row)

	for item: Variant in _teams:
		if not (item is Dictionary):
			continue
		var team: Dictionary = item
		var tid := str(team.get("id", ""))
		var tile := _create_dock_tile(team)
		tile.pressed.connect(func() -> void: _select_team(tid, true))
		dock_row.add_child(tile)
		_team_buttons[tid] = tile

	# Правое досье команды («Паддок»)
	var right_panel := PanelContainer.new()
	right_panel.custom_minimum_size = Vector2(476, 0)
	right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var right_sb := TRCTheme.make_paddock_panel(false, 6)
	right_sb.content_margin_left = 24
	right_sb.content_margin_right = 24
	right_sb.content_margin_top = 20
	right_sb.content_margin_bottom = 20
	right_panel.add_theme_stylebox_override("panel", right_sb)
	TRCTheme.attach_paddock_ornament(right_panel)
	split.add_child(right_panel)

	var r_vbox := VBoxContainer.new()
	r_vbox.add_theme_constant_override("separation", 11)
	right_panel.add_child(r_vbox)

	_detail_banner = ColorRect.new()
	_detail_banner.custom_minimum_size = Vector2(0, 4)
	r_vbox.add_child(_detail_banner)

	var hero_row := HBoxContainer.new()
	hero_row.add_theme_constant_override("separation", 14)
	r_vbox.add_child(hero_row)

	_detail_logo_panel = PanelContainer.new()
	_detail_logo_panel.custom_minimum_size = Vector2(86, 86)
	var logo_sb := StyleBoxFlat.new()
	logo_sb.bg_color = TRCTheme.INK_700
	logo_sb.border_color = TRCTheme.GOLD_HAIRLINE
	logo_sb.set_border_width_all(1)
	logo_sb.set_corner_radius_all(6)
	_detail_logo_panel.add_theme_stylebox_override("panel", logo_sb)
	hero_row.add_child(_detail_logo_panel)

	var logo_center := CenterContainer.new()
	_detail_logo_panel.add_child(logo_center)

	_detail_logo = TextureRect.new()
	_detail_logo.custom_minimum_size = Vector2(68, 68)
	_detail_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo_center.add_child(_detail_logo)

	var hero_titles := VBoxContainer.new()
	hero_titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_titles.alignment = BoxContainer.ALIGNMENT_CENTER
	hero_titles.add_theme_constant_override("separation", 3)
	hero_row.add_child(hero_titles)

	_detail_nation = Label.new()
	_detail_nation.add_theme_font_size_override("font_size", 12)
	_detail_nation.add_theme_color_override("font_color", TRCTheme.GOLD)
	TRCTheme.apply_font(_detail_nation, TRCTheme.font_ui_bold())
	hero_titles.add_child(_detail_nation)

	_detail_name = Label.new()
	_detail_name.add_theme_font_size_override("font_size", 30)
	_detail_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_name.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(_detail_name, TRCTheme.font_paddock_display())
	hero_titles.add_child(_detail_name)

	_detail_ref = Label.new()
	_detail_ref.add_theme_font_size_override("font_size", 14)
	_detail_ref.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	TRCTheme.apply_font(_detail_ref, TRCTheme.font_ui_semibold())
	hero_titles.add_child(_detail_ref)

	_detail_desc = Label.new()
	_detail_desc.add_theme_font_size_override("font_size", 14)
	_detail_desc.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r_vbox.add_child(_detail_desc)

	var roster_grid := GridContainer.new()
	roster_grid.columns = 2
	roster_grid.add_theme_constant_override("h_separation", 8)
	roster_grid.add_theme_constant_override("v_separation", 8)
	r_vbox.add_child(roster_grid)

	for r_pair: Array in [
		["boss", "БОСС КОМАНДЫ"],
		["lead_driver", "НАПАРНИК ЮРИО"],
		["teammate", "КРЕСЛО УСТУПАЕТ"],
		["engineer", "ГОНОЧНЫЙ ИНЖЕНЕР"],
	]:
		var rkey := str(r_pair[0])
		var r_card := PanelContainer.new()
		r_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var rsb := StyleBoxFlat.new()
		rsb.bg_color = Color(TRCTheme.INK_700.r, TRCTheme.INK_700.g, TRCTheme.INK_700.b, 0.72)
		rsb.border_color = TRCTheme.GOLD_HAIRLINE
		rsb.set_border_width_all(1)
		rsb.set_corner_radius_all(6)
		rsb.content_margin_left = 12
		rsb.content_margin_right = 12
		rsb.content_margin_top = 6
		rsb.content_margin_bottom = 6
		r_card.add_theme_stylebox_override("panel", rsb)
		roster_grid.add_child(r_card)

		var r_box := VBoxContainer.new()
		r_box.add_theme_constant_override("separation", 1)
		r_card.add_child(r_box)

		var cap := Label.new()
		cap.text = str(r_pair[1])
		cap.add_theme_font_size_override("font_size", 12)
		cap.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
		TRCTheme.apply_font(cap, TRCTheme.font_ui_semibold())
		r_box.add_child(cap)

		var val_lbl := Label.new()
		val_lbl.add_theme_font_size_override("font_size", 16)
		val_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
		TRCTheme.apply_font(val_lbl, TRCTheme.font_ui_semibold())
		r_box.add_child(val_lbl)
		_roster_values[rkey] = val_lbl

	var stats_card := PanelContainer.new()
	var sc_sb := StyleBoxFlat.new()
	sc_sb.bg_color = Color(TRCTheme.INK_700.r, TRCTheme.INK_700.g, TRCTheme.INK_700.b, 0.62)
	sc_sb.border_color = TRCTheme.GOLD_HAIRLINE
	sc_sb.set_border_width_all(1)
	sc_sb.set_corner_radius_all(6)
	sc_sb.content_margin_left = 14
	sc_sb.content_margin_right = 14
	sc_sb.content_margin_top = 10
	sc_sb.content_margin_bottom = 10
	stats_card.add_theme_stylebox_override("panel", sc_sb)
	r_vbox.add_child(stats_card)

	var stats_box := VBoxContainer.new()
	stats_box.add_theme_constant_override("separation", 8)
	stats_card.add_child(stats_box)

	var stat_labels: Dictionary = {
		"speed": "Максималка и двигатель",
		"downforce": "Прижимная сила",
		"tire_care": "Бережливость к шинам",
		"ers": "Батарея ERS",
	}
	for skey: String in ["speed", "downforce", "tire_care", "ers"]:
		var srow := HBoxContainer.new()
		srow.add_theme_constant_override("separation", 10)
		stats_box.add_child(srow)
		var slbl := Label.new()
		slbl.text = stat_labels[skey]
		slbl.custom_minimum_size = Vector2(182, 0)
		slbl.add_theme_font_size_override("font_size", 13)
		slbl.add_theme_color_override("font_color", TRCTheme.TEXT)
		srow.add_child(slbl)

		var bar := ProgressBar.new()
		bar.max_value = 10.0
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 9)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.add_theme_stylebox_override("background", TRCTheme.make_progress_bg(2))
		bar.add_theme_stylebox_override("fill", TRCTheme.make_progress_fill(TRCTheme.GOLD, 2))
		srow.add_child(bar)
		_stat_bars[skey] = bar

		var v_lbl := Label.new()
		v_lbl.custom_minimum_size = Vector2(44, 0)
		v_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v_lbl.add_theme_font_size_override("font_size", 12)
		v_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
		TRCTheme.apply_font(v_lbl, TRCTheme.font_mono_bold())
		srow.add_child(v_lbl)
		_stat_vals[skey] = v_lbl

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r_vbox.add_child(spacer)

	if not GameState.in_career_mode:
		var track_row := HBoxContainer.new()
		track_row.add_theme_constant_override("separation", 10)
		r_vbox.add_child(track_row)

		var track_lbl := Label.new()
		track_lbl.text = "Трасса"
		track_lbl.custom_minimum_size = Vector2(96, 0)
		track_lbl.add_theme_font_size_override("font_size", 14)
		track_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
		track_row.add_child(track_lbl)

		var track_opt := OptionButton.new()
		track_opt.custom_minimum_size = Vector2(0, 44)
		track_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for i: int in range(SeasonManager.calendar.size()):
			var c_entry: Dictionary = SeasonManager.calendar[i]
			var tid: String = str(c_entry.get("track_id", "mondstadt"))
			var title: String = "%d. %s" % [i + 1, str(c_entry.get("title", tid))]
			track_opt.add_item(title, i)
			track_opt.set_item_metadata(i, tid)
		track_opt.item_selected.connect(func(idx: int) -> void:
			_quick_track_id = str(track_opt.get_item_metadata(idx))
		)
		track_row.add_child(track_opt)

	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 8)
	r_vbox.add_child(diff_row)

	var diff_lbl := Label.new()
	diff_lbl.text = "ИИ"
	diff_lbl.custom_minimum_size = Vector2(38, 0)
	diff_lbl.add_theme_font_size_override("font_size", 14)
	diff_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
	diff_row.add_child(diff_lbl)

	for d_entry: Array in [["rookie", "Новичок"], ["racer", "Гонщик"], ["tutututu", "ТУТУТУТУ"]]:
		var d_id: String = d_entry[0]
		var d_btn := Button.new()
		d_btn.text = d_entry[1]
		d_btn.custom_minimum_size = Vector2(96, 44)
		d_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d_btn.pressed.connect(func() -> void: _select_difficulty(d_id))
		diff_row.add_child(d_btn)
		_diff_buttons[d_id] = d_btn

	var start_btn := Button.new()
	start_btn.text = "Подписать контракт и начать сезон" if GameState.in_career_mode else "Выйти на трассу (Быстрый заезд)"
	start_btn.custom_minimum_size = Vector2(0, 52)
	TRCTheme.style_button(start_btn, "primary", 17, "play")
	start_btn.pressed.connect(_on_confirm_team)
	r_vbox.add_child(start_btn)

	TRCTheme.animate_panel_enter(stage_card)
	TRCTheme.animate_panel_enter(right_panel)


func _build_dynamic_backdrop() -> void:
	var base := ColorRect.new()
	base.color = TRCTheme.INK_900
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(base)

	_bg_prev = TextureRect.new()
	_bg_prev.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_prev.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_prev.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_prev.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_prev)

	_bg_current = TextureRect.new()
	_bg_current.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_current.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_current.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_current.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_current)

	var tint := ColorRect.new()
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tint.color = Color(0.03, 0.06, 0.12, 0.48)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tint)


func _build_3d_showroom(stage_wrap: Control) -> void:
	LogManager.info("TeamSelect", "Building single-car 3D showroom SubViewport")
	var svc := SubViewportContainer.new()
	svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	svc.stretch = true
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_wrap.add_child(svc)

	_showroom_vp = SubViewport.new()
	_showroom_vp.transparent_bg = false
	_showroom_vp.own_world_3d = true
	_showroom_vp.msaa_3d = Viewport.MSAA_DISABLED if GraphicsSettings.preset == "low" else Viewport.MSAA_2X
	_showroom_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svc.add_child(_showroom_vp)

	var env_node := WorldEnvironment.new()
	_showroom_env = Environment.new()
	_showroom_env.background_mode = Environment.BG_SKY
	var studio_sky := Sky.new()
	var studio_sky_mat := ProceduralSkyMaterial.new()
	studio_sky_mat.sky_top_color = Color(0.032, 0.050, 0.095)
	studio_sky_mat.sky_horizon_color = Color(0.11, 0.16, 0.26)
	studio_sky_mat.ground_horizon_color = Color(0.04, 0.06, 0.10)
	studio_sky_mat.ground_bottom_color = Color(0.02, 0.03, 0.05)
	studio_sky_mat.sun_angle_max = 0.0
	studio_sky.sky_material = studio_sky_mat
	_showroom_env.sky = studio_sky
	_showroom_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_showroom_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_showroom_env.ambient_light_color = Color(0.76, 0.84, 1.0)
	_showroom_env.ambient_light_energy = 0.65
	_showroom_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_showroom_env.tonemap_exposure = 1.04
	var sr_cfg := GraphicsSettings.get_preset_config()
	_showroom_env.glow_enabled = bool(sr_cfg.get("glow", true))
	_showroom_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	_showroom_env.glow_bloom = 0.08
	_showroom_env.glow_intensity = 0.42
	_showroom_env.glow_hdr_threshold = 1.25
	_showroom_env.ssao_enabled = bool(sr_cfg.get("ssao", false))
	_showroom_env.ssr_enabled = bool(sr_cfg.get("ssr", false))
	_showroom_env.ssr_max_steps = 40
	_showroom_env.ssr_fade_in = 0.12
	_showroom_env.ssr_fade_out = 1.8
	_showroom_env.ssr_depth_tolerance = 0.25
	_showroom_env.fog_enabled = true
	_showroom_env.fog_light_color = Color(0.05, 0.08, 0.14)
	_showroom_env.fog_density = 0.025
	env_node.environment = _showroom_env
	_showroom_vp.add_child(env_node)

	var sr_probe := ReflectionProbe.new()
	sr_probe.name = "ShowroomReflectionProbe"
	sr_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	sr_probe.size = Vector3(24.0, 12.0, 24.0)
	sr_probe.position = Vector3(0.0, 3.0, 0.0)
	sr_probe.enable_shadows = false
	sr_probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	sr_probe.intensity = 1.05
	_showroom_vp.add_child(sr_probe)

	# Студийный 3-точечный свет + верхний софтбокс
	_showroom_key_light = DirectionalLight3D.new()
	_showroom_key_light.rotation_degrees = Vector3(-40.0, 34.0, 0.0)
	_showroom_key_light.light_energy = 1.95
	_showroom_key_light.shadow_enabled = false
	_showroom_vp.add_child(_showroom_key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.name = "WarmRimLight"
	rim_light.rotation_degrees = Vector3(-14.0, -142.0, 0.0)
	rim_light.light_color = Color(1.0, 0.88, 0.66)
	rim_light.light_energy = 1.55
	rim_light.shadow_enabled = false
	_showroom_vp.add_child(rim_light)

	var cool_rim_light := DirectionalLight3D.new()
	cool_rim_light.name = "CoolRimLight"
	cool_rim_light.rotation_degrees = Vector3(-12.0, 138.0, 0.0)
	cool_rim_light.light_color = Color(0.68, 0.86, 1.0)
	cool_rim_light.light_energy = 1.35
	cool_rim_light.shadow_enabled = false
	_showroom_vp.add_child(cool_rim_light)

	_spot_light = SpotLight3D.new()
	_spot_light.position = Vector3(0.0, 5.8, 0.2)
	_spot_light.rotation_degrees = Vector3(-88.0, 0.0, 0.0)
	_spot_light.spot_range = 15.0
	_spot_light.spot_angle = 38.0
	_spot_light.light_energy = 4.6
	_spot_light.light_color = Color(0.94, 0.97, 1.0)
	_showroom_vp.add_child(_spot_light)

	_hero_light = OmniLight3D.new()
	_hero_light.position = Vector3(0.0, 1.9, 3.2)
	_hero_light.omni_range = 10.0
	_hero_light.light_energy = 2.0
	_showroom_vp.add_child(_hero_light)

	# Глянцевый студийный пол
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "ShowroomFloor"
	var floor_mesh := CylinderMesh.new()
	floor_mesh.top_radius = 18.0
	floor_mesh.bottom_radius = 18.0
	floor_mesh.height = 0.08
	floor_mesh.radial_segments = 48
	floor_mi.mesh = floor_mesh
	floor_mi.position = Vector3(0.0, -0.10, 0.0)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.028, 0.038, 0.062)
	floor_mat.metallic = 0.58
	floor_mat.roughness = 0.11
	floor_mat.metallic_specular = 0.75
	floor_mat.clearcoat_enabled = true
	floor_mat.clearcoat = 0.92
	floor_mat.clearcoat_roughness = 0.06
	floor_mi.material_override = floor_mat
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_showroom_vp.add_child(floor_mi)

	# Камера шоурума
	_camera_3d = Camera3D.new()
	_camera_3d.fov = float(CAMERA_PRESETS[0]["fov"])
	_camera_3d.transform = Transform3D(Basis.IDENTITY, CAMERA_PRESETS[0]["pos"] as Vector3).looking_at(CAMERA_PRESETS[0]["look"] as Vector3, Vector3.UP)
	_showroom_vp.add_child(_camera_3d)

	# Один центральный подиум и один Hero-болид
	_hero_slot = Node3D.new()
	_hero_slot.name = "HeroPodium"
	_showroom_vp.add_child(_hero_slot)

	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 2.85
	disc_mesh.bottom_radius = 3.00
	disc_mesh.height = 0.11
	disc_mesh.radial_segments = 48
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.05, 0.07, 0.11)
	base_mat.metallic = 0.80
	base_mat.roughness = 0.12
	base_mat.clearcoat_enabled = true
	base_mat.clearcoat = 0.85
	base_mat.clearcoat_roughness = 0.08
	var podium := MeshInstance3D.new()
	podium.mesh = disc_mesh
	podium.material_override = base_mat
	_hero_slot.add_child(podium)

	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 2.80
	ring_mesh.outer_radius = 2.91
	ring_mesh.rings = 48
	ring_mesh.ring_segments = 8
	_podium_ring_mat = StandardMaterial3D.new()
	_podium_ring_mat.albedo_color = TRCTheme.GOLD
	_podium_ring_mat.emission_enabled = true
	_podium_ring_mat.emission = TRCTheme.GOLD
	_podium_ring_mat.emission_energy_multiplier = 1.65
	_podium_ring_mat.roughness = 0.18
	var ring := MeshInstance3D.new()
	ring.mesh = ring_mesh
	ring.position = Vector3(0.0, 0.055, 0.0)
	ring.material_override = _podium_ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hero_slot.add_child(ring)

	_hero_car_holder = Node3D.new()
	_hero_car_holder.name = "HeroCarHolder"
	_hero_car_holder.position = Vector3(0.0, 0.06, 0.0)
	_hero_car_holder.rotation.y = _hero_yaw
	_hero_slot.add_child(_hero_car_holder)

	_hero_car_visual = F1CarVisual.new()
	_hero_car_holder.add_child(_hero_car_visual)
	_hero_car_visual.set_tire_compound(_preview_compound)
	LogManager.info("TeamSelect", "Single-car 3D showroom ready")


func _build_stage_overlays(stage_wrap: Control) -> void:
	# Верхний бейдж активного болида
	var cap_panel := PanelContainer.new()
	cap_panel.position = Vector2(18, 16)
	cap_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cap_sb := TRCTheme.make_paddock_panel(false, 6)
	cap_sb.content_margin_left = 14
	cap_sb.content_margin_right = 16
	cap_sb.content_margin_top = 8
	cap_sb.content_margin_bottom = 8
	cap_panel.add_theme_stylebox_override("panel", cap_sb)
	stage_wrap.add_child(cap_panel)

	var cap_box := VBoxContainer.new()
	cap_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap_box.add_theme_constant_override("separation", 2)
	cap_panel.add_child(cap_box)

	_drum_caption_lbl = Label.new()
	_drum_caption_lbl.add_theme_font_size_override("font_size", 18)
	_drum_caption_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
	TRCTheme.apply_font(_drum_caption_lbl, TRCTheme.font_paddock_display())
	cap_box.add_child(_drum_caption_lbl)

	var hint_lbl := Label.new()
	hint_lbl.text = "Перетащи ЛКМ — покрутить болид • ◀ / ▶ , A / D или колесо — смена команды"
	hint_lbl.add_theme_font_size_override("font_size", 12)
	hint_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	cap_box.add_child(hint_lbl)

	# Верх-право: кнопки пресетов камеры
	var cam_panel := PanelContainer.new()
	cam_panel.anchor_left = 1.0
	cam_panel.anchor_right = 1.0
	cam_panel.offset_left = -354.0
	cam_panel.offset_right = -16.0
	cam_panel.offset_top = 16.0
	cam_panel.offset_bottom = 60.0
	var cam_sb := TRCTheme.make_paddock_panel(false, 6)
	cam_sb.content_margin_left = 6
	cam_sb.content_margin_right = 6
	cam_sb.content_margin_top = 4
	cam_sb.content_margin_bottom = 4
	cam_panel.add_theme_stylebox_override("panel", cam_sb)
	stage_wrap.add_child(cam_panel)

	var cam_row := HBoxContainer.new()
	cam_row.add_theme_constant_override("separation", 6)
	cam_panel.add_child(cam_row)

	_cam_preset_btns.clear()
	for i: int in range(CAMERA_PRESETS.size()):
		var cp: Dictionary = CAMERA_PRESETS[i]
		var cb := Button.new()
		cb.text = str(cp["label"])
		cb.custom_minimum_size = Vector2(0, 32)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		cb.pressed.connect(func() -> void: _set_camera_preset(idx))
		cam_row.add_child(cb)
		_cam_preset_btns.append(cb)

	# Низ-центр шоурума: превью комплектов шин и DRS
	var tools_panel := PanelContainer.new()
	tools_panel.anchor_left = 0.5
	tools_panel.anchor_right = 0.5
	tools_panel.anchor_top = 1.0
	tools_panel.anchor_bottom = 1.0
	tools_panel.offset_left = -230.0
	tools_panel.offset_right = 230.0
	tools_panel.offset_top = -58.0
	tools_panel.offset_bottom = -14.0
	var t_sb := TRCTheme.make_paddock_panel(false, 6)
	t_sb.content_margin_left = 8
	t_sb.content_margin_right = 8
	t_sb.content_margin_top = 4
	t_sb.content_margin_bottom = 4
	tools_panel.add_theme_stylebox_override("panel", t_sb)
	stage_wrap.add_child(tools_panel)

	var tools_row := HBoxContainer.new()
	tools_row.add_theme_constant_override("separation", 6)
	tools_panel.add_child(tools_row)

	for entry: Array in COMPOUND_OPTIONS:
		var cid: String = entry[0]
		var clbl: String = entry[1]
		var cbtn := Button.new()
		cbtn.text = clbl
		cbtn.custom_minimum_size = Vector2(66, 32)
		var comp_id := cid
		cbtn.pressed.connect(func() -> void: _set_preview_compound(comp_id))
		tools_row.add_child(cbtn)
		_compound_btns[cid] = cbtn

	_drs_btn = Button.new()
	_drs_btn.text = "DRS: ЗАКР"
	_drs_btn.custom_minimum_size = Vector2(118, 32)
	_drs_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_drs_btn.pressed.connect(_toggle_preview_drs)
	tools_row.add_child(_drs_btn)
	_refresh_drs_btn()

	# Кнопки листания влево / вправо
	var prev_btn := Button.new()
	prev_btn.custom_minimum_size = Vector2(54, 72)
	prev_btn.anchor_left = 0.0
	prev_btn.anchor_right = 0.0
	prev_btn.anchor_top = 0.5
	prev_btn.anchor_bottom = 0.5
	prev_btn.offset_left = 16
	prev_btn.offset_right = 70
	prev_btn.offset_top = -36
	prev_btn.offset_bottom = 36
	TRCTheme.style_button(prev_btn, "secondary", 16, "chevron-left")
	prev_btn.pressed.connect(func() -> void: _step_team(-1))
	stage_wrap.add_child(prev_btn)

	var next_btn := Button.new()
	next_btn.custom_minimum_size = Vector2(54, 72)
	next_btn.anchor_left = 1.0
	next_btn.anchor_right = 1.0
	next_btn.anchor_top = 0.5
	next_btn.anchor_bottom = 0.5
	next_btn.offset_left = -70
	next_btn.offset_right = -16
	next_btn.offset_top = -36
	next_btn.offset_bottom = 36
	TRCTheme.style_button(next_btn, "secondary", 16, "chevron-right")
	next_btn.pressed.connect(func() -> void: _step_team(1))
	stage_wrap.add_child(next_btn)


func _set_camera_preset(idx: int) -> void:
	_active_cam_idx = clampi(idx, 0, CAMERA_PRESETS.size() - 1)
	for i: int in range(_cam_preset_btns.size()):
		var b := _cam_preset_btns[i]
		var sel := (i == _active_cam_idx)
		TRCTheme.style_button(b, "secondary", 12)
		if sel:
			var sb := TRCTheme.make_button_style("secondary", "hover", 6)
			sb.border_color = TRCTheme.GOLD_BRIGHT
			sb.set_border_width_all(2)
			b.add_theme_stylebox_override("normal", sb)
			b.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)


func _set_preview_compound(compound: String) -> void:
	_preview_compound = compound
	if _hero_car_visual != null:
		_hero_car_visual.set_tire_compound(compound)
	for entry: Array in COMPOUND_OPTIONS:
		var cid: String = entry[0]
		var ccol: Color = entry[2] as Color
		var btn := _compound_btns.get(cid, null) as Button
		if btn == null:
			continue
		var sel := (cid == compound)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(ccol.r, ccol.g, ccol.b, 0.28 if sel else 0.08)
		sb.border_color = ccol if sel else TRCTheme.GOLD_HAIRLINE
		sb.set_border_width_all(2 if sel else 1)
		sb.set_corner_radius_all(6)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)
		btn.add_theme_color_override("font_color", ccol if sel else TRCTheme.TEXT_MUTED)
		btn.add_theme_font_size_override("font_size", 12)


func _toggle_preview_drs() -> void:
	_preview_drs_open = not _preview_drs_open
	_refresh_drs_btn()


func _refresh_drs_btn() -> void:
	if _drs_btn == null:
		return
	_drs_btn.text = "DRS: ОТКР" if _preview_drs_open else "DRS: ЗАКР"
	TRCTheme.style_button(_drs_btn, "secondary", 12)
	if _preview_drs_open:
		var sb := TRCTheme.make_button_style("secondary", "hover", 6)
		sb.border_color = TRCTheme.DRS_GREEN
		sb.set_border_width_all(2)
		_drs_btn.add_theme_stylebox_override("normal", sb)
		_drs_btn.add_theme_color_override("font_color", TRCTheme.DRS_GREEN)


func _create_dock_tile(team: Dictionary) -> Button:
	var tid := str(team.get("id", ""))
	var colors: Dictionary = team.get("colors", {})
	var primary := Color.from_string(str(colors.get("primary", "#2563EB")), TRCTheme.GOLD)

	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(72, 74)
	btn.tooltip_text = "%s (%s)" % [str(team.get("name", "")), str(team.get("nation", ""))]
	btn.set_meta("team_primary", primary)
	TRCTheme.style_button(btn, "secondary", 12)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 3)
	btn.add_child(vbox)

	var logo_tex := TRCTheme.get_team_logo(tid)
	if logo_tex != null:
		var logo := TextureRect.new()
		logo.texture = logo_tex
		logo.custom_minimum_size = Vector2(44, 44)
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(logo)
	else:
		var mlbl := Label.new()
		mlbl.text = str(team.get("name", "F1")).substr(0, 2).to_upper()
		mlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mlbl.add_theme_font_size_override("font_size", 18)
		TRCTheme.apply_font(mlbl, TRCTheme.font_paddock_display())
		vbox.add_child(mlbl)

	var nation_lbl := Label.new()
	nation_lbl.text = str(team.get("nation", "")).split(" ")[0].to_upper()
	nation_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nation_lbl.add_theme_font_size_override("font_size", 12)
	nation_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	TRCTheme.apply_font(nation_lbl, TRCTheme.font_ui_semibold())
	nation_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(nation_lbl)
	btn.set_meta("name_lbl", nation_lbl)

	return btn


func _on_stage_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_step_team(-1)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_step_team(1)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging_car = mb.pressed
	elif event is InputEventMouseMotion and _dragging_car:
		var mm := event as InputEventMouseMotion
		_hero_yaw = wrapf(_hero_yaw + mm.relative.x * 0.012, -PI, PI)


func _step_team(delta_idx: int) -> void:
	if _teams.is_empty():
		return
	var next_idx := wrapi(_selected_idx + delta_idx, 0, _teams.size())
	var next_team: Dictionary = _teams[next_idx] if _teams[next_idx] is Dictionary else {}
	_select_team(str(next_team.get("id", "")), true, delta_idx)


func _update_regional_backdrop(team_id: String, animate: bool) -> void:
	var bg_path := str(TEAM_BG_MAP.get(team_id, "res://assets/2d/backgrounds/paddock_day.png"))
	if bg_path == _current_bg_path:
		return
	var tex := AssetResolver.load_texture_or_null(bg_path)
	if tex == null:
		tex = AssetResolver.load_texture_or_null("res://assets/2d/backgrounds/paddock_day.png")
	if tex == null:
		return
	_current_bg_path = bg_path

	if not animate or _bg_current.texture == null:
		_bg_prev.texture = tex
		_bg_current.texture = tex
		_bg_current.modulate.a = 1.0
		return

	_bg_prev.texture = _bg_current.texture
	_bg_current.texture = tex
	_bg_current.modulate.a = 0.0
	if _bg_tween != null and _bg_tween.is_valid():
		_bg_tween.kill()
	_bg_tween = create_tween()
	_bg_tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_bg_tween.tween_property(_bg_current, "modulate:a", 1.0, 0.35)


func _apply_hero_visuals(colors: Dictionary, primary: Color) -> void:
	if _hero_car_visual != null:
		_hero_car_visual.apply_team_colors(colors)
		_hero_car_visual.set_tire_compound(_preview_compound)
	if _podium_ring_mat != null:
		_podium_ring_mat.albedo_color = primary
		_podium_ring_mat.emission = primary
	if _hero_light != null:
		_hero_light.light_color = primary.lightened(0.32)
	if _spot_light != null:
		_spot_light.light_color = Color.WHITE.lerp(primary.lightened(0.45), 0.25)


func _animate_car_swap(colors: Dictionary, primary: Color, dir_sign: int) -> void:
	if _hero_car_holder == null:
		_apply_hero_visuals(colors, primary)
		return
	if _swap_tween != null and _swap_tween.is_valid():
		_swap_tween.kill()

	var exit_x := -4.8 * float(dir_sign if dir_sign != 0 else 1)
	var enter_x := -exit_x
	_swap_wheel_speed = 18.0 * float(dir_sign if dir_sign != 0 else 1)

	_swap_tween = create_tween()
	_swap_tween.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	_swap_tween.tween_property(_hero_car_holder, "position:x", exit_x, 0.16)
	if _hero_light != null:
		_swap_tween.parallel().tween_property(_hero_light, "light_energy", 0.55, 0.16)
	_swap_tween.tween_callback(func() -> void:
		_apply_hero_visuals(colors, primary)
		_hero_car_holder.position.x = enter_x
		_hero_yaw = 0.56
		_hero_car_holder.rotation.y = _hero_yaw
	)
	_swap_tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUINT)
	_swap_tween.tween_property(_hero_car_holder, "position:x", 0.0, 0.28)
	if _hero_light != null:
		_swap_tween.parallel().tween_property(_hero_light, "light_energy", 2.15, 0.28)
	_swap_tween.tween_callback(func() -> void:
		_swap_wheel_speed = 0.0
	)


func _select_team(team_id: String, animate_bg: bool = true, dir_hint: int = 1) -> void:
	var prev_idx := _selected_idx
	_selected_id = team_id
	_selected_idx = _find_team_index(team_id)
	var dir_sign := dir_hint
	if dir_hint == 0:
		dir_sign = 1 if _selected_idx >= prev_idx else -1
	GameState.selected_team_id = team_id
	LogManager.info("TeamSelect", "Selected team=%s (%d/9)" % [team_id, _selected_idx + 1])

	var team := GameState.get_team(team_id)
	var colors: Dictionary = team.get("colors", {})
	var primary := Color.from_string(str(colors.get("primary", "#2563EB")), Color.BLUE)

	_update_regional_backdrop(team_id, animate_bg)

	if animate_bg:
		_animate_car_swap(colors, primary, dir_sign)
	else:
		_apply_hero_visuals(colors, primary)

	if _drum_caption_lbl != null:
		_drum_caption_lbl.text = "%d/9 • %s • %s" % [_selected_idx + 1, str(team.get("nation", "")).to_upper(), str(team.get("name", ""))]

	_detail_banner.color = primary
	_detail_logo.texture = TRCTheme.get_team_logo(team_id)
	var logo_sel_sb := StyleBoxFlat.new()
	logo_sel_sb.bg_color = TRCTheme.INK_700
	logo_sel_sb.border_color = Color(primary.r, primary.g, primary.b, 0.78)
	logo_sel_sb.set_border_width_all(1)
	logo_sel_sb.set_corner_radius_all(6)
	_detail_logo_panel.add_theme_stylebox_override("panel", logo_sel_sb)
	_detail_nation.text = "РЕГИОН: %s" % str(team.get("nation", "")).to_upper()
	_detail_name.text = str(team.get("name", ""))
	_detail_ref.text = "Прототип F1: %s" % str(team.get("f1_reference", ""))
	_detail_desc.text = str(team.get("description", ""))

	for rkey: String in _roster_values.keys():
		(_roster_values[rkey] as Label).text = str(team.get(rkey, ""))

	var stats: Dictionary = team.get("stats", {})
	if _stat_tween != null and _stat_tween.is_valid():
		_stat_tween.kill()
	if animate_bg:
		_stat_tween = create_tween().set_parallel(true)
		_stat_tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	for skey: String in _stat_bars.keys():
		var val := float(stats.get(skey, 5))
		var bar := _stat_bars[skey] as ProgressBar
		if animate_bg and _stat_tween != null:
			_stat_tween.tween_property(bar, "value", val, 0.28)
		else:
			bar.value = val
		bar.add_theme_stylebox_override("fill", TRCTheme.make_progress_fill(primary.lightened(0.18), 2))
		(_stat_vals[skey] as Label).text = "%d/10" % int(round(val))

	for tid: String in _team_buttons.keys():
		var b := _team_buttons[tid] as Button
		var selected := (tid == team_id)
		var t_col := b.get_meta("team_primary", TRCTheme.GOLD) as Color
		var sb := TRCTheme.make_button_style("secondary", "hover" if selected else "normal", 6)
		if selected:
			sb.bg_color = Color(t_col.r * 0.28, t_col.g * 0.28, t_col.b * 0.28, 0.92)
			sb.border_color = t_col.lightened(0.32)
			sb.set_border_width_all(2)
			sb.shadow_color = Color(t_col.r, t_col.g, t_col.b, 0.34)
			sb.shadow_size = 10
		else:
			sb.bg_color = Color(TRCTheme.INK_800.r, TRCTheme.INK_800.g, TRCTheme.INK_800.b, 0.72)
		b.add_theme_stylebox_override("normal", sb)
		var nlbl := b.get_meta("name_lbl", null) as Label
		if nlbl != null:
			nlbl.add_theme_color_override("font_color", TRCTheme.TEXT if selected else TRCTheme.TEXT_MUTED)


func _select_difficulty(diff_id: String) -> void:
	GameState.difficulty = diff_id
	for k: String in _diff_buttons.keys():
		var btn := _diff_buttons[k] as Button
		var sel := (k == diff_id)
		TRCTheme.style_button(btn, "secondary", 14)
		if sel:
			var sb := TRCTheme.make_button_style("secondary", "hover", 6)
			sb.border_color = TRCTheme.GOLD_BRIGHT
			sb.set_border_width_all(2)
			btn.add_theme_stylebox_override("normal", sb)
			btn.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)


func _on_confirm_team() -> void:
	LogManager.info("TeamSelect", "Confirm team=%s career=%s track=%s" % [_selected_id, str(GameState.in_career_mode), _quick_track_id])
	if GameState.in_career_mode:
		if not bool(GameState.story_flags.get("_tutorial_race_done", false)):
			var cfg := SeasonManager.build_race_config("mondstadt", "tutorial", 1)
			cfg.assists["racing_line"] = true
			SaveManager.save_profile()
			SceneRouter.start_race(cfg)
		else:
			SeasonManager.weekend_phase = "vn_pre"
			SaveManager.save_profile()
			SceneRouter.go_to_vn("round_01_pre", 0)
	else:
		SaveManager.save_profile()
		var laps := SeasonManager.get_track_default_laps(_quick_track_id)
		var cfg := SeasonManager.build_race_config(_quick_track_id, "race", laps)
		SceneRouter.start_race(cfg)
