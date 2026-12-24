extends Control
## Экран выбора 1 из 9 команд Тейвата: 3D-барабан болидов на фоне домашнего региона, нижний док эмблем и досье конструктора.

const DRUM_RADIUS: float = 6.0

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

var _teams: Array = []
var _selected_id: String = "barbatos_williams"
var _selected_idx: int = 0
var _team_buttons: Dictionary = {}

# Динамический фон региона с плавным кроссфейдом
var _bg_prev: TextureRect
var _bg_current: TextureRect
var _bg_tween: Tween
var _current_bg_path: String = ""

# 3D-барабан болидов F1
var _drum_pivot: Node3D
var _target_drum_angle: float = 0.0
var _hero_light: OmniLight3D
var _car_holders: Array[Node3D] = []
var _car_visuals: Array[F1CarVisual] = []
var _drum_caption_lbl: Label
var _dragging_drum: bool = false
var _drag_accum_x: float = 0.0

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
var _diff_buttons: Dictionary = {}
var _quick_track_id: String = "mondstadt"


func _ready() -> void:
	_teams = GameState.get_all_teams()
	_selected_id = GameState.selected_team_id
	_selected_idx = _find_team_index(_selected_id)
	_target_drum_angle = _angle_for_index(_selected_idx)
	_build_ui()
	if _drum_pivot != null:
		_drum_pivot.rotation.y = _target_drum_angle
	_select_team(_selected_id, false)
	_select_difficulty(GameState.difficulty)


func _find_team_index(team_id: String) -> int:
	for i: int in range(_teams.size()):
		if _teams[i] is Dictionary and str((_teams[i] as Dictionary).get("id", "")) == team_id:
			return i
	return 0


func _angle_for_index(idx: int) -> float:
	if _teams.is_empty():
		return 0.0
	return -float(idx) * (TAU / float(_teams.size()))


func _process(delta: float) -> void:
	if _drum_pivot == null or _teams.is_empty():
		return

	_drum_pivot.rotation.y = lerp_angle(_drum_pivot.rotation.y, _target_drum_angle, clampf(delta * 7.5, 0.0, 1.0))

	for i: int in range(_car_holders.size()):
		var holder := _car_holders[i]
		var car_vis := _car_visuals[i]
		if i == _selected_idx:
			holder.rotation.y = wrapf(holder.rotation.y + delta * 0.48, -PI, PI)
			holder.scale = holder.scale.lerp(Vector3.ONE * 1.05, clampf(delta * 6.0, 0.0, 1.0))
			if car_vis != null:
				car_vis.update_visuals(delta, 9.0, 0.0, false, false)
		else:
			holder.rotation.y = lerp_angle(holder.rotation.y, 0.58, clampf(delta * 4.0, 0.0, 1.0))
			holder.scale = holder.scale.lerp(Vector3.ONE * 0.88, clampf(delta * 6.0, 0.0, 1.0))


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


func _build_ui() -> void:
	_build_dynamic_backdrop()

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 38)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_right", 38)
	margin.add_theme_constant_override("margin_bottom", 26)
	add_child(margin)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 14)
	margin.add_child(outer)

	# Верхняя стеклянная полоса навигации
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 16)
	outer.add_child(top_bar)

	var back_btn := Button.new()
	back_btn.text = "В меню"
	back_btn.custom_minimum_size = Vector2(132, 42)
	GenshinTheme.style_button(back_btn, false, 15, "arrow-left", true)
	back_btn.pressed.connect(func() -> void: SceneRouter.go_to_main_menu())
	top_bar.add_child(back_btn)

	var heading := Label.new()
	heading.text = "ВЫБОР КОНЮШНИ • ТЕЙВАТ ГРАН-ПРИ"
	heading.add_theme_font_size_override("font_size", 26)
	heading.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	GenshinTheme.apply_font(heading, GenshinTheme.font_display())
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(heading)

	var mode_pill := GenshinTheme.make_pill_badge(
		"КАРЬЕРА • 9 ЭТАПОВ" if GameState.in_career_mode else "БЫСТРЫЙ ЗАЕЗД",
		GenshinTheme.ACCENT_HYDRO,
		Color(0.06, 0.12, 0.22, 0.85),
		GenshinTheme.BORDER_GLASS_BRIGHT,
		"flag" if GameState.in_career_mode else "zap",
		13
	)
	top_bar.add_child(mode_pill)

	# Основной сплит: слева/по центру 3D-барабан болидов + нижний док 9 эмблем; справа досье
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 20)
	outer.add_child(split)

	var stage_col := VBoxContainer.new()
	stage_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_col.add_theme_constant_override("separation", 12)
	split.add_child(stage_col)

	var stage_card := PanelContainer.new()
	stage_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var stage_sb := StyleBoxFlat.new()
	stage_sb.bg_color = Color(0.03, 0.06, 0.12, 0.22)
	stage_sb.border_color = GenshinTheme.BORDER_GLASS_BRIGHT
	stage_sb.set_border_width_all(1)
	stage_sb.set_corner_radius_all(22)
	stage_card.add_theme_stylebox_override("panel", stage_sb)
	stage_col.add_child(stage_card)

	var stage_wrap := Control.new()
	stage_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_wrap.gui_input.connect(_on_stage_gui_input)
	stage_card.add_child(stage_wrap)

	_build_3d_drum(stage_wrap)
	_build_stage_overlays(stage_wrap)

	# Нижний док из 9 эмблем конструкторов для быстрого переключения в 1 клик
	var dock_panel := PanelContainer.new()
	var dock_sb := GenshinTheme.make_vn_panel(false, 18)
	dock_sb.content_margin_left = 12
	dock_sb.content_margin_right = 12
	dock_sb.content_margin_top = 8
	dock_sb.content_margin_bottom = 8
	dock_panel.add_theme_stylebox_override("panel", dock_sb)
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

	# Правое стеклянное досье команды
	var right_panel := PanelContainer.new()
	right_panel.custom_minimum_size = Vector2(470, 0)
	right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override("panel", GenshinTheme.make_vn_panel(false, 22))
	split.add_child(right_panel)

	var r_vbox := VBoxContainer.new()
	r_vbox.add_theme_constant_override("separation", 11)
	right_panel.add_child(r_vbox)

	_detail_banner = ColorRect.new()
	_detail_banner.custom_minimum_size = Vector2(0, 5)
	r_vbox.add_child(_detail_banner)

	var hero_row := HBoxContainer.new()
	hero_row.add_theme_constant_override("separation", 14)
	r_vbox.add_child(hero_row)

	_detail_logo_panel = PanelContainer.new()
	_detail_logo_panel.custom_minimum_size = Vector2(86, 86)
	_detail_logo_panel.add_theme_stylebox_override("panel", GenshinTheme.make_glass_card(16, true, GenshinTheme.BORDER_GLASS_BRIGHT))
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
	_detail_nation.add_theme_color_override("font_color", GenshinTheme.ACCENT_HYDRO)
	GenshinTheme.apply_font(_detail_nation, GenshinTheme.font_ui_bold())
	hero_titles.add_child(_detail_nation)

	_detail_name = Label.new()
	_detail_name.add_theme_font_size_override("font_size", 27)
	_detail_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_name.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	GenshinTheme.apply_font(_detail_name, GenshinTheme.font_display())
	hero_titles.add_child(_detail_name)

	_detail_ref = Label.new()
	_detail_ref.add_theme_font_size_override("font_size", 14)
	_detail_ref.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
	GenshinTheme.apply_font(_detail_ref, GenshinTheme.font_ui_semibold())
	hero_titles.add_child(_detail_ref)

	_detail_desc = Label.new()
	_detail_desc.add_theme_font_size_override("font_size", 14)
	_detail_desc.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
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
		var rsb := GenshinTheme.make_glass_card(10, false)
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
		cap.add_theme_font_size_override("font_size", 10)
		cap.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
		GenshinTheme.apply_font(cap, GenshinTheme.font_ui_bold())
		r_box.add_child(cap)

		var val_lbl := Label.new()
		val_lbl.add_theme_font_size_override("font_size", 15)
		val_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
		GenshinTheme.apply_font(val_lbl, GenshinTheme.font_ui_semibold())
		r_box.add_child(val_lbl)
		_roster_values[rkey] = val_lbl

	var stats_card := PanelContainer.new()
	stats_card.add_theme_stylebox_override("panel", GenshinTheme.make_glass_card(12, false))
	r_vbox.add_child(stats_card)

	var stats_box := VBoxContainer.new()
	stats_box.add_theme_constant_override("separation", 7)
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
		slbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
		srow.add_child(slbl)

		var bar := ProgressBar.new()
		bar.max_value = 10.0
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 9)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		GenshinTheme.style_progress_bar(bar, GenshinTheme.ACCENT_HYDRO)
		srow.add_child(bar)
		_stat_bars[skey] = bar

		var v_lbl := Label.new()
		v_lbl.custom_minimum_size = Vector2(40, 0)
		v_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v_lbl.add_theme_font_size_override("font_size", 12)
		v_lbl.add_theme_color_override("font_color", GenshinTheme.GOLD_BRIGHT)
		GenshinTheme.apply_font(v_lbl, GenshinTheme.font_mono_bold())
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
		track_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
		track_row.add_child(track_lbl)

		var track_opt := OptionButton.new()
		track_opt.custom_minimum_size = Vector2(0, 38)
		track_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		GenshinTheme.style_option_button(track_opt, 14)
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
	diff_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	diff_row.add_child(diff_lbl)

	for d_entry: Array in [["rookie", "Новичок"], ["racer", "Гонщик"], ["tutututu", "ТУТУТУТУ"]]:
		var d_id: String = d_entry[0]
		var d_btn := Button.new()
		d_btn.text = d_entry[1]
		d_btn.custom_minimum_size = Vector2(96, 36)
		d_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d_btn.pressed.connect(func() -> void: _select_difficulty(d_id))
		diff_row.add_child(d_btn)
		_diff_buttons[d_id] = d_btn

	var start_btn := Button.new()
	start_btn.text = "Подписать контракт и начать сезон" if GameState.in_career_mode else "Выйти на трассу (Быстрый заезд)"
	start_btn.custom_minimum_size = Vector2(0, 50)
	GenshinTheme.style_button(start_btn, true, 17, "play", true)
	start_btn.pressed.connect(_on_confirm_team)
	r_vbox.add_child(start_btn)

	GenshinTheme.animate_panel_enter(stage_card)
	GenshinTheme.animate_panel_enter(right_panel)


func _build_dynamic_backdrop() -> void:
	var base := ColorRect.new()
	base.color = GenshinTheme.BG_NIGHT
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
	tint.color = Color(0.03, 0.06, 0.12, 0.44)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tint)


func _build_3d_drum(stage_wrap: Control) -> void:
	var svc := SubViewportContainer.new()
	svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	svc.stretch = true
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_wrap.add_child(svc)

	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svc.add_child(vp)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.91, 1.0)
	env.ambient_light_energy = 0.90
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env_node.environment = env
	vp.add_child(env_node)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-36.0, 32.0, 0.0)
	key_light.light_energy = 1.85
	vp.add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-18.0, -145.0, 0.0)
	rim_light.light_color = Color("#7DD3FC")
	rim_light.light_energy = 1.10
	vp.add_child(rim_light)

	_hero_light = OmniLight3D.new()
	_hero_light.position = Vector3(0.0, 2.2, 7.8)
	_hero_light.omni_range = 10.0
	_hero_light.light_energy = 1.60
	vp.add_child(_hero_light)

	var cam := Camera3D.new()
	cam.fov = 38.0
	cam.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 2.35, 11.4)).looking_at(Vector3(0.0, 0.55, 4.8), Vector3.UP)
	vp.add_child(cam)

	_drum_pivot = Node3D.new()
	_drum_pivot.name = "TeamCarDrum"
	vp.add_child(_drum_pivot)

	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 2.35
	disc_mesh.bottom_radius = 2.48
	disc_mesh.height = 0.10
	disc_mesh.radial_segments = 36

	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 2.32
	ring_mesh.outer_radius = 2.42
	ring_mesh.rings = 36
	ring_mesh.ring_segments = 8

	var count := maxi(1, _teams.size())
	_car_holders.clear()
	_car_visuals.clear()

	for i: int in range(_teams.size()):
		var team: Dictionary = _teams[i] if _teams[i] is Dictionary else {}
		var colors: Dictionary = team.get("colors", {})
		var p_col := Color.from_string(str(colors.get("primary", "#38BDF8")), GenshinTheme.ACCENT_HYDRO)
		var ang := float(i) * (TAU / float(count))

		var slot := Node3D.new()
		slot.position = Vector3(sin(ang) * DRUM_RADIUS, 0.0, cos(ang) * DRUM_RADIUS)
		_drum_pivot.add_child(slot)

		var base_mat := StandardMaterial3D.new()
		base_mat.albedo_color = Color(0.05, 0.07, 0.11)
		base_mat.metallic = 0.72
		base_mat.roughness = 0.24

		var podium := MeshInstance3D.new()
		podium.mesh = disc_mesh
		podium.material_override = base_mat
		slot.add_child(podium)

		var glow_mat := StandardMaterial3D.new()
		glow_mat.albedo_color = p_col
		glow_mat.emission_enabled = true
		glow_mat.emission = p_col
		glow_mat.emission_energy_multiplier = 1.1
		glow_mat.roughness = 0.2

		var ring := MeshInstance3D.new()
		ring.mesh = ring_mesh
		ring.position = Vector3(0.0, 0.05, 0.0)
		ring.material_override = glow_mat
		slot.add_child(ring)

		var holder := Node3D.new()
		holder.position = Vector3(0.0, 0.06, 0.0)
		holder.rotation.y = 0.58
		slot.add_child(holder)

		var car_vis := F1CarVisual.new()
		holder.add_child(car_vis)
		car_vis.apply_team_colors(colors)
		car_vis.set_tire_compound("soft")

		_car_holders.append(holder)
		_car_visuals.append(car_vis)


func _build_stage_overlays(stage_wrap: Control) -> void:
	# Верхний бейдж активного болида в 3D-шоуруме
	var cap_panel := PanelContainer.new()
	cap_panel.position = Vector2(18, 16)
	cap_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cap_sb := GenshinTheme.make_hud_panel(14, GenshinTheme.BORDER_GLASS_BRIGHT)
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
	_drum_caption_lbl.add_theme_font_size_override("font_size", 15)
	_drum_caption_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_LIGHT)
	GenshinTheme.apply_font(_drum_caption_lbl, GenshinTheme.font_display())
	cap_box.add_child(_drum_caption_lbl)

	var hint_lbl := Label.new()
	hint_lbl.text = "◀ / ▶ , A / D , перетаскивание или колёсико — крутить барабан"
	hint_lbl.add_theme_font_size_override("font_size", 11)
	hint_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
	cap_box.add_child(hint_lbl)

	# Кнопки вращения барабана влево/вправо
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
	GenshinTheme.style_button(prev_btn, false, 16, "chevron-left", true)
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
	GenshinTheme.style_button(next_btn, false, 16, "chevron-right", true)
	next_btn.pressed.connect(func() -> void: _step_team(1))
	stage_wrap.add_child(next_btn)


func _create_dock_tile(team: Dictionary) -> Button:
	var tid := str(team.get("id", ""))
	var colors: Dictionary = team.get("colors", {})
	var primary := Color.from_string(str(colors.get("primary", "#2563EB")), Color.BLUE)

	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(72, 74)
	btn.tooltip_text = "%s (%s)" % [str(team.get("name", "")), str(team.get("nation", ""))]
	btn.set_meta("team_primary", primary)
	GenshinTheme.style_button(btn, false, 12)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 3)
	btn.add_child(vbox)

	var logo_tex := GenshinTheme.get_team_logo(tid)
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
		GenshinTheme.apply_font(mlbl, GenshinTheme.font_display())
		vbox.add_child(mlbl)

	var nation_lbl := Label.new()
	nation_lbl.text = str(team.get("nation", "")).split(" ")[0].to_upper()
	nation_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nation_lbl.add_theme_font_size_override("font_size", 9)
	nation_lbl.add_theme_color_override("font_color", GenshinTheme.TEXT_MUTED)
	GenshinTheme.apply_font(nation_lbl, GenshinTheme.font_ui_bold())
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
			_dragging_drum = mb.pressed
			_drag_accum_x = 0.0
	elif event is InputEventMouseMotion and _dragging_drum:
		var mm := event as InputEventMouseMotion
		_drag_accum_x += mm.relative.x
		if _drag_accum_x >= 72.0:
			_drag_accum_x = 0.0
			_step_team(-1)
		elif _drag_accum_x <= -72.0:
			_drag_accum_x = 0.0
			_step_team(1)


func _step_team(delta_idx: int) -> void:
	if _teams.is_empty():
		return
	var next_idx := wrapi(_selected_idx + delta_idx, 0, _teams.size())
	var next_team: Dictionary = _teams[next_idx] if _teams[next_idx] is Dictionary else {}
	_select_team(str(next_team.get("id", "")), true)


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


func _select_team(team_id: String, animate_bg: bool = true) -> void:
	_selected_id = team_id
	_selected_idx = _find_team_index(team_id)
	_target_drum_angle = _angle_for_index(_selected_idx)
	GameState.selected_team_id = team_id

	var team := GameState.get_team(team_id)
	var colors: Dictionary = team.get("colors", {})
	var primary := Color.from_string(str(colors.get("primary", "#2563EB")), Color.BLUE)

	_update_regional_backdrop(team_id, animate_bg)

	if _hero_light != null:
		_hero_light.light_color = primary.lightened(0.28)
	if _drum_caption_lbl != null:
		_drum_caption_lbl.text = "%d/9 • %s • %s" % [_selected_idx + 1, str(team.get("nation", "")).to_upper(), str(team.get("name", ""))]

	_detail_banner.color = primary
	_detail_logo.texture = GenshinTheme.get_team_logo(team_id)
	_detail_logo_panel.add_theme_stylebox_override(
		"panel",
		GenshinTheme.make_glass_card(16, true, Color(primary.r, primary.g, primary.b, 0.72))
	)
	_detail_nation.text = "РЕГИОН: %s" % str(team.get("nation", "")).to_upper()
	_detail_name.text = str(team.get("name", ""))
	_detail_ref.text = "Прототип F1: %s" % str(team.get("f1_reference", ""))
	_detail_desc.text = str(team.get("description", ""))

	for rkey: String in _roster_values.keys():
		(_roster_values[rkey] as Label).text = str(team.get(rkey, ""))

	var stats: Dictionary = team.get("stats", {})
	for skey: String in _stat_bars.keys():
		var val := float(stats.get(skey, 5))
		var bar := _stat_bars[skey] as ProgressBar
		bar.value = val
		GenshinTheme.style_progress_bar(bar, primary.lightened(0.18))
		(_stat_vals[skey] as Label).text = "%d/10" % int(round(val))

	for tid: String in _team_buttons.keys():
		var b := _team_buttons[tid] as Button
		var selected := (tid == team_id)
		var t_col := b.get_meta("team_primary", GenshinTheme.ACCENT_HYDRO) as Color
		var sb := GenshinTheme.make_button_style(false, "hover" if selected else "normal", 14)
		if selected:
			sb.bg_color = Color(t_col.r * 0.28, t_col.g * 0.28, t_col.b * 0.28, 0.92)
			sb.border_color = t_col.lightened(0.32)
			sb.set_border_width_all(2)
			sb.shadow_color = Color(t_col.r, t_col.g, t_col.b, 0.38)
			sb.shadow_size = 12
		else:
			sb.bg_color = Color(0.08, 0.12, 0.21, 0.68)
		b.add_theme_stylebox_override("normal", sb)
		var nlbl := b.get_meta("name_lbl", null) as Label
		if nlbl != null:
			nlbl.add_theme_color_override("font_color", Color("#FFFFFF") if selected else GenshinTheme.TEXT_MUTED)


func _select_difficulty(diff_id: String) -> void:
	GameState.difficulty = diff_id
	for k: String in _diff_buttons.keys():
		GenshinTheme.style_button(_diff_buttons[k] as Button, k == diff_id, 14, "", k == diff_id)


func _on_confirm_team() -> void:
	if GameState.in_career_mode:
		SeasonManager.weekend_phase = "vn_pre"
		SaveManager.save_profile()
		SceneRouter.go_to_vn("round_01_pre", 0)
	else:
		SaveManager.save_profile()
		var laps := SeasonManager.get_track_default_laps(_quick_track_id)
		var cfg := SeasonManager.build_race_config(_quick_track_id, "race", laps)
		SceneRouter.start_race(cfg)
