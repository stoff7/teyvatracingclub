class_name RaceCutsceneDirector
extends Node3D
## Режиссёр 3D-катсцен на базе AnimationPlayer: стартовая решётка, пит-стоп и подиум топ-3.

signal cutscene_finished(cutscene_id: String)

var cam: Camera3D
var look_anchor: Node3D
var anim_player: AnimationPlayer
var active_cutscene: String = ""

var _skippable: bool = true
var _loop_active: bool = false
var _return_camera: Camera3D = null
var _podium_stage: Node3D = null

var _hud_layer: CanvasLayer
var _top_bar: ColorRect
var _bot_bar: ColorRect
var _banner_panel: PanelContainer
var _title_lbl: Label
var _sub_lbl: Label
var _skip_lbl: Label


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam = Camera3D.new()
	cam.name = "CutsceneCam"
	cam.fov = 58.0
	cam.near = 0.25
	cam.far = 2200.0
	cam.current = false
	add_child(cam)

	look_anchor = Node3D.new()
	look_anchor.name = "LookAnchor"
	add_child(look_anchor)

	anim_player = AnimationPlayer.new()
	anim_player.name = "CutsceneAnim"
	add_child(anim_player)
	anim_player.animation_finished.connect(_on_animation_finished)

	_build_overlay()


func _build_overlay() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "CutsceneOverlay"
	_hud_layer.layer = 45
	_hud_layer.visible = false
	add_child(_hud_layer)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(root)

	_top_bar = ColorRect.new()
	_top_bar.color = Color(0.02, 0.03, 0.05, 0.94)
	_top_bar.anchor_left = 0.0
	_top_bar.anchor_right = 1.0
	_top_bar.anchor_top = 0.0
	_top_bar.anchor_bottom = 0.0
	_top_bar.offset_bottom = 72.0
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_top_bar)

	_bot_bar = ColorRect.new()
	_bot_bar.color = Color(0.02, 0.03, 0.05, 0.94)
	_bot_bar.anchor_left = 0.0
	_bot_bar.anchor_right = 1.0
	_bot_bar.anchor_top = 1.0
	_bot_bar.anchor_bottom = 1.0
	_bot_bar.offset_top = -84.0
	_bot_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_bot_bar)

	_banner_panel = PanelContainer.new()
	_banner_panel.position = Vector2(44, 926)
	_banner_panel.custom_minimum_size = Vector2(680, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.14, 0.88)
	sb.border_color = TRCTheme.GOLD
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	_banner_panel.add_theme_stylebox_override("panel", sb)
	root.add_child(_banner_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	_banner_panel.add_child(vbox)

	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 22)
	_title_lbl.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	vbox.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.add_theme_font_size_override("font_size", 16)
	_sub_lbl.add_theme_color_override("font_color", TRCTheme.TEXT)
	vbox.add_child(_sub_lbl)

	_skip_lbl = Label.new()
	_skip_lbl.text = "[ПРОБЕЛ / ENTER / КЛИК] Пропустить"
	_skip_lbl.anchor_left = 1.0
	_skip_lbl.anchor_right = 1.0
	_skip_lbl.anchor_top = 1.0
	_skip_lbl.anchor_bottom = 1.0
	_skip_lbl.offset_left = -380.0
	_skip_lbl.offset_right = -36.0
	_skip_lbl.offset_top = -52.0
	_skip_lbl.offset_bottom = -20.0
	_skip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skip_lbl.add_theme_font_size_override("font_size", 16)
	_skip_lbl.add_theme_color_override("font_color", TRCTheme.TEXT_MUTED)
	root.add_child(_skip_lbl)


func _process(_delta: float) -> void:
	if active_cutscene == "" or cam == null or look_anchor == null:
		return
	if cam.position.distance_squared_to(look_anchor.position) > 0.01:
		cam.look_at(look_anchor.position, Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if active_cutscene == "" or not _skippable:
		return
	var skip_pressed := event.is_action_pressed("ui_accept") or event.is_action_pressed("ers_boost")
	if not skip_pressed and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		skip_pressed = mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	if skip_pressed:
		get_viewport().set_input_as_handled()
		skip_cutscene()


func play_start_grid(
	player_car: Node3D,
	grid_front_xf: Transform3D,
	title_text: String,
	subtitle_text: String,
	return_cam: Camera3D,
	track: TrackBuilder = null
) -> void:
	if player_car == null:
		return
	_return_camera = return_cam
	active_cutscene = "start_grid"
	_skippable = true
	_loop_active = false

	var front_pos := grid_front_xf.origin
	var fwd := (-grid_front_xf.basis.z).normalized()
	if fwd.length_squared() < 0.01:
		fwd = Vector3(0, 0, -1)
	var right := grid_front_xf.basis.x.normalized()
	var p_pos := player_car.global_position
	var p_fwd := (-player_car.global_transform.basis.z).normalized()
	var p_right := player_car.global_transform.basis.x.normalized()

	var dur := 6.0 if track != null else 4.8
	var cam_keys: Array[Dictionary]
	var look_keys: Array[Dictionary]
	if track != null:
		var xf_mid := track.get_transform_at_progress(0.62)
		var xf_s3 := track.get_transform_at_progress(0.84)
		var xf_str := track.get_transform_at_progress(0.015)
		cam_keys = [
			{"t": 0.0, "pos": xf_mid.origin + Vector3.UP * 34.0 + xf_mid.basis.x * 16.0},
			{"t": 1.9, "pos": xf_s3.origin + Vector3.UP * 21.0 - xf_s3.basis.x * 12.0},
			{"t": 3.5, "pos": xf_str.origin + Vector3.UP * 9.5 + xf_str.basis.x * 8.0},
			{"t": 4.7, "pos": p_pos - p_fwd * 4.2 + p_right * 5.8 + Vector3.UP * 2.1},
			{"t": dur, "pos": p_pos - p_fwd * 6.2 + Vector3.UP * 2.55},
		]
		look_keys = [
			{"t": 0.0, "pos": xf_s3.origin + Vector3.UP * 1.5},
			{"t": 1.9, "pos": front_pos + Vector3.UP * 1.8},
			{"t": 3.5, "pos": front_pos - fwd * 12.0 + Vector3.UP * 1.2},
			{"t": 4.7, "pos": p_pos + Vector3.UP * 0.85},
			{"t": dur, "pos": p_pos + p_fwd * 8.0 + Vector3.UP * 0.9},
		]
	else:
		cam_keys = [
			{"t": 0.0, "pos": front_pos + fwd * 14.0 + right * 4.5 + Vector3.UP * 5.2},
			{"t": 1.7, "pos": front_pos - fwd * 14.0 - right * 7.2 + Vector3.UP * 2.3},
			{"t": 3.3, "pos": p_pos - p_fwd * 3.8 + p_right * 5.8 + Vector3.UP * 1.9},
			{"t": dur, "pos": p_pos - p_fwd * 6.2 + Vector3.UP * 2.55},
		]
		look_keys = [
			{"t": 0.0, "pos": front_pos - fwd * 10.0 + Vector3.UP * 1.1},
			{"t": 1.7, "pos": p_pos + Vector3.UP * 0.9},
			{"t": 3.3, "pos": p_pos + Vector3.UP * 0.85},
			{"t": dur, "pos": p_pos + p_fwd * 8.0 + Vector3.UP * 0.9},
		]
	_install_and_play("start_grid", dur, cam_keys, look_keys, false)
	_show_banner(true, true, title_text, subtitle_text)


func play_pit_stop(player_car: Node3D, duration: float, return_cam: Camera3D) -> void:
	if player_car == null:
		return
	_return_camera = return_cam
	active_cutscene = "pit_stop"
	_skippable = false
	_loop_active = false

	var p_pos := player_car.global_position
	var p_fwd := (-player_car.global_transform.basis.z).normalized()
	var p_right := player_car.global_transform.basis.x.normalized()
	var dur := clampf(duration, 2.4, 8.5)

	var cam_keys: Array[Dictionary] = [
		{"t": 0.0, "pos": p_pos + p_fwd * 3.6 - p_right * 3.2 + Vector3.UP * 1.4},
		{"t": dur * 0.45, "pos": p_pos + p_fwd * 4.6 + p_right * 0.6 + Vector3.UP * 1.25},
		{"t": dur, "pos": p_pos - p_fwd * 4.2 + p_right * 3.4 + Vector3.UP * 1.8},
	]
	var look_pos := p_pos + Vector3.UP * 0.72
	var look_keys: Array[Dictionary] = [
		{"t": 0.0, "pos": look_pos},
		{"t": dur * 0.5, "pos": look_pos},
		{"t": dur, "pos": look_pos},
	]
	_install_and_play("pit_stop", dur, cam_keys, look_keys, false)
	_show_banner(false, false, "ПИТ-СТОП • ОБСЛУЖИВАНИЕ", "Смена шин и проверка крыльев в боксах")


func play_podium_top3(
	top3_entries: Array,
	stage_origin: Vector3,
	title_text: String,
	subtitle_text: String,
	return_cam: Camera3D = null,
	loop_orbit: bool = false
) -> void:
	clear_podium_stage()
	_return_camera = return_cam
	active_cutscene = "podium_top3"
	_skippable = not loop_orbit
	_loop_active = loop_orbit

	_build_podium_stage(top3_entries, stage_origin)

	var dur := 5.0
	var cam_keys: Array[Dictionary]
	var look_keys: Array[Dictionary]
	if loop_orbit:
		cam_keys = [
			{"t": 0.0, "pos": stage_origin + Vector3(0.0, 4.2, -13.5)},
			{"t": 1.25, "pos": stage_origin + Vector3(11.5, 3.6, -5.5)},
			{"t": 2.5, "pos": stage_origin + Vector3(0.0, 5.2, 8.8)},
			{"t": 3.75, "pos": stage_origin + Vector3(-11.5, 3.6, -5.5)},
			{"t": dur, "pos": stage_origin + Vector3(0.0, 4.2, -13.5)},
		]
		look_keys = [
			{"t": 0.0, "pos": stage_origin + Vector3(0.0, 1.15, 0.2)},
			{"t": 2.5, "pos": stage_origin + Vector3(0.0, 1.25, 0.2)},
			{"t": dur, "pos": stage_origin + Vector3(0.0, 1.15, 0.2)},
		]
	else:
		cam_keys = [
			{"t": 0.0, "pos": stage_origin + Vector3(9.2, 2.2, -6.2)},
			{"t": 1.7, "pos": stage_origin + Vector3(-8.8, 2.4, -6.8)},
			{"t": 3.3, "pos": stage_origin + Vector3(-2.6, 2.8, -8.2)},
			{"t": dur, "pos": stage_origin + Vector3(0.0, 4.6, -13.2)},
		]
		look_keys = [
			{"t": 0.0, "pos": stage_origin + Vector3(5.6, 0.9, 1.4)},
			{"t": 1.7, "pos": stage_origin + Vector3(-5.6, 1.0, 1.0)},
			{"t": 3.3, "pos": stage_origin + Vector3(0.0, 1.35, 0.0)},
			{"t": dur, "pos": stage_origin + Vector3(0.0, 1.2, 0.4)},
		]

	_install_and_play("podium_top3", dur, cam_keys, look_keys, loop_orbit)
	if loop_orbit:
		_hud_layer.visible = false
	else:
		_show_banner(true, true, title_text, subtitle_text)


func clear_podium_stage() -> void:
	if _podium_stage != null and is_instance_valid(_podium_stage):
		_podium_stage.queue_free()
	_podium_stage = null


func skip_cutscene() -> void:
	if active_cutscene == "" or not _skippable:
		return
	stop_cutscene(true)


func stop_cutscene(emit_done: bool = false) -> void:
	var finished_id := active_cutscene
	active_cutscene = ""
	_loop_active = false
	if anim_player != null and anim_player.is_playing():
		anim_player.stop()
	if cam != null:
		cam.current = false
	if _hud_layer != null:
		_hud_layer.visible = false
	if _return_camera != null and is_instance_valid(_return_camera):
		_return_camera.current = true
	if emit_done and finished_id != "":
		cutscene_finished.emit(finished_id)


func _install_and_play(
	anim_name: String,
	duration: float,
	cam_keys: Array[Dictionary],
	look_keys: Array[Dictionary],
	loop: bool
) -> void:
	var anim := Animation.new()
	anim.length = duration
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE

	var cam_track := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(cam_track, NodePath("CutsceneCam:position"))
	anim.track_set_interpolation_type(cam_track, Animation.INTERPOLATION_CUBIC)
	for kf: Dictionary in cam_keys:
		anim.track_insert_key(cam_track, float(kf["t"]), kf["pos"])

	var look_track := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(look_track, NodePath("LookAnchor:position"))
	anim.track_set_interpolation_type(look_track, Animation.INTERPOLATION_CUBIC)
	for kf: Dictionary in look_keys:
		anim.track_insert_key(look_track, float(kf["t"]), kf["pos"])

	if not cam_keys.is_empty():
		cam.position = cam_keys[0]["pos"] as Vector3
	if not look_keys.is_empty():
		look_anchor.position = look_keys[0]["pos"] as Vector3
		if cam.position.distance_squared_to(look_anchor.position) > 0.01:
			cam.look_at(look_anchor.position, Vector3.UP)

	var lib: AnimationLibrary
	if anim_player.has_animation_library(""):
		lib = anim_player.get_animation_library("")
	else:
		lib = AnimationLibrary.new()
		anim_player.add_animation_library("", lib)
	if lib.has_animation(anim_name):
		lib.remove_animation(anim_name)
	lib.add_animation(anim_name, anim)

	cam.current = true
	anim_player.play(anim_name)


func _show_banner(show_letterbox: bool, show_skip: bool, title_text: String, subtitle_text: String) -> void:
	if _hud_layer == null:
		return
	_hud_layer.visible = true
	_top_bar.visible = show_letterbox
	_bot_bar.visible = show_letterbox
	_skip_lbl.visible = show_skip
	_title_lbl.text = title_text
	_sub_lbl.text = subtitle_text
	_banner_panel.visible = (title_text != "" or subtitle_text != "")


func _on_animation_finished(_anim_name: StringName) -> void:
	if active_cutscene == "" or _loop_active:
		return
	stop_cutscene(true)


func _build_podium_stage(top3_entries: Array, stage_origin: Vector3) -> void:
	_podium_stage = Node3D.new()
	_podium_stage.name = "PodiumStage"
	_podium_stage.position = stage_origin
	add_child(_podium_stage)

	# Полированная арена подиума
	var floor_mi := MeshInstance3D.new()
	var floor_cyl := CylinderMesh.new()
	floor_cyl.top_radius = 18.0
	floor_cyl.bottom_radius = 18.5
	floor_cyl.height = 0.5
	floor_cyl.radial_segments = 32
	floor_mi.mesh = floor_cyl
	floor_mi.position = Vector3(0, -0.26, 0.5)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.07, 0.09, 0.14)
	floor_mat.metallic = 0.25
	floor_mat.roughness = 0.35
	floor_mi.material_override = floor_mat
	_podium_stage.add_child(floor_mi)

	# Задняя арка славы FIA / Тейвата
	var arch_mat := StandardMaterial3D.new()
	arch_mat.albedo_color = TRCTheme.GOLD
	arch_mat.metallic = 0.65
	arch_mat.roughness = 0.30
	for px: float in [-8.4, 8.4]:
		var pillar := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.7, 6.2, 0.7)
		pillar.mesh = pm
		pillar.position = Vector3(px, 3.1, 5.2)
		pillar.material_override = arch_mat
		_podium_stage.add_child(pillar)
	var beam := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(18.0, 0.85, 0.9)
	beam.mesh = bm
	beam.position = Vector3(0.0, 6.2, 5.2)
	beam.material_override = arch_mat
	_podium_stage.add_child(beam)

	var slots: Array[Dictionary] = [
		{"pos": Vector3(0.0, 0.0, 0.0), "h": 0.75, "rot_y": 0.0, "accent": TRCTheme.GOLD_BRIGHT, "label": "P1"},
		{"pos": Vector3(-5.6, 0.0, 1.0), "h": 0.45, "rot_y": 14.0, "accent": TRCTheme.LUNAR, "label": "P2"},
		{"pos": Vector3(5.6, 0.0, 1.4), "h": 0.25, "rot_y": -14.0, "accent": TRCTheme.SAND, "label": "P3"},
	]

	for i: int in range(slots.size()):
		var sl: Dictionary = slots[i]
		var s_pos: Vector3 = sl["pos"] as Vector3
		var h: float = float(sl["h"])
		var accent: Color = sl["accent"] as Color

		var base_h := maxf(0.10, h - 0.12)
		var base_mi := MeshInstance3D.new()
		base_mi.name = "PodiumBase_%s" % sl["label"]
		var base_box := BoxMesh.new()
		base_box.size = Vector3(3.4, base_h, 6.0)
		base_mi.mesh = base_box
		base_mi.position = Vector3(s_pos.x, base_h * 0.5, s_pos.z)
		var base_mat := StandardMaterial3D.new()
		base_mat.albedo_color = Color(0.11, 0.14, 0.22)
		base_mat.roughness = 0.45
		base_mi.material_override = base_mat
		_podium_stage.add_child(base_mi)

		var trim_mi := MeshInstance3D.new()
		trim_mi.name = "PodiumTrim_%s" % sl["label"]
		var trim_box := BoxMesh.new()
		trim_box.size = Vector3(3.52, 0.12, 6.12)
		trim_mi.mesh = trim_box
		trim_mi.position = Vector3(s_pos.x, h - 0.06, s_pos.z)
		var trim_mat := StandardMaterial3D.new()
		trim_mat.albedo_color = accent
		trim_mat.emission_enabled = true
		trim_mat.emission = accent
		trim_mat.emission_energy_multiplier = 0.8
		trim_mi.material_override = trim_mat
		_podium_stage.add_child(trim_mi)

		if i < top3_entries.size():
			var entry: Dictionary = top3_entries[i]
			var tid := str(entry.get("team_id", "barbatos_williams"))
			var team := GameState.get_team(tid)
			var car_vis := F1CarVisual.new()
			car_vis.name = "PodiumCar_%s" % sl["label"]
			car_vis.position = Vector3(s_pos.x, h + 0.01, s_pos.z)
			car_vis.rotation_degrees = Vector3(0.0, float(sl["rot_y"]), 0.0)
			_podium_stage.add_child(car_vis)
			car_vis.apply_team_colors(team.get("colors", {}))

		var spot := OmniLight3D.new()
		spot.position = Vector3(s_pos.x, 4.8, s_pos.z - 2.2)
		spot.light_color = Color(1.0, 0.96, 0.88)
		spot.light_energy = 3.2
		spot.omni_range = 14.0
		_podium_stage.add_child(spot)

	# Конфетти над подиумом
	var confetti := CPUParticles3D.new()
	confetti.position = Vector3(0.0, 6.8, -0.5)
	confetti.amount = 140
	confetti.lifetime = 2.6
	confetti.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	confetti.emission_box_extents = Vector3(8.5, 0.4, 3.5)
	confetti.direction = Vector3(0.0, -1.0, 0.0)
	confetti.spread = 35.0
	confetti.initial_velocity_min = 1.6
	confetti.initial_velocity_max = 3.4
	confetti.gravity = Vector3(0.0, -2.5, 0.0)
	var cm := BoxMesh.new()
	cm.size = Vector3(0.14, 0.03, 0.22)
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = TRCTheme.GOLD
	cmat.emission_enabled = true
	cmat.emission = TRCTheme.GOLD_BRIGHT
	cmat.emission_energy_multiplier = 0.65
	cm.material = cmat
	confetti.mesh = cm
	_podium_stage.add_child(confetti)
