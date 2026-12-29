extends Node
## Глобальные настройки графики и пресеты качества (Low / Medium / High / Ultra).

signal settings_changed

const PRESET_ORDER: Array[String] = ["low", "medium", "high", "ultra"]
const FPS_CAP_OPTIONS: Array[int] = [0, 30, 60, 120, 144]
const RESOLUTION_OPTIONS: Array[String] = ["1280x720", "1600x900", "1920x1080", "2560x1440"]

const PRESETS: Dictionary = {
	"low": {
		"label": "Низкое",
		"render_scale": 1.0,
		"msaa_3d": Viewport.MSAA_DISABLED,
		"screen_space_aa": Viewport.SCREEN_SPACE_AA_DISABLED,
		"use_taa": false,
		"shadows_enabled": false,
		"shadow_size": 1024,
		"shadow_distance": 150.0,
		"ssao": false,
		"ssil": false,
		"ssr": false,
		"ssr_always_on": false,
		"ssr_max_steps": 0,
		"reflection_probes": false,
		"road_shader": false,
		"camera_juice_scale": 0.0,
		"skidmark_max_segments": 0,
		"glow": false,
		"foliage_density": 0.30,
		"crowd_density": 0.30,
		"clouds_mode": "off",
		"aurora_enabled": false,
		"camera_far": 1500.0,
		"max_3d_audio_cars": 3,
		"landmark_detail": "essential",
		"landmark_cull_dist": 460.0,
		"landmark_shadows": false,
		"animated_landmarks": false,
		"use_hdri_sky": false,
		"contact_shadows": true,
		"volumetric_floodlights": false,
		"racing_particles": "off",
		"color_grade_enabled": false,
		"speed_lines_enabled": false,
	},
	"medium": {
		"label": "Среднее",
		"render_scale": 1.0,
		"msaa_3d": Viewport.MSAA_2X,
		"screen_space_aa": Viewport.SCREEN_SPACE_AA_DISABLED,
		"use_taa": false,
		"shadows_enabled": true,
		"shadow_size": 2048,
		"shadow_distance": 220.0,
		"ssao": false,
		"ssil": false,
		"ssr": false,
		"ssr_always_on": false,
		"ssr_max_steps": 0,
		"reflection_probes": false,
		"road_shader": true,
		"camera_juice_scale": 0.75,
		"skidmark_max_segments": 180,
		"glow": true,
		"foliage_density": 0.60,
		"crowd_density": 0.60,
		"clouds_mode": "simple",
		"aurora_enabled": true,
		"camera_far": 2200.0,
		"max_3d_audio_cars": 6,
		"landmark_detail": "standard",
		"landmark_cull_dist": 780.0,
		"landmark_shadows": false,
		"animated_landmarks": true,
		"use_hdri_sky": true,
		"contact_shadows": true,
		"volumetric_floodlights": true,
		"racing_particles": "reduced",
		"color_grade_enabled": true,
		"speed_lines_enabled": true,
	},
	"high": {
		"label": "Высокое",
		"render_scale": 1.0,
		"msaa_3d": Viewport.MSAA_4X,
		"screen_space_aa": Viewport.SCREEN_SPACE_AA_DISABLED,
		"use_taa": false,
		"shadows_enabled": true,
		"shadow_size": 4096,
		"shadow_distance": 300.0,
		"ssao": true,
		"ssil": true,
		"ssr": true,
		"ssr_always_on": false,
		"ssr_max_steps": 32,
		"reflection_probes": true,
		"road_shader": true,
		"camera_juice_scale": 1.0,
		"skidmark_max_segments": 320,
		"glow": true,
		"foliage_density": 1.0,
		"crowd_density": 1.0,
		"clouds_mode": "full",
		"aurora_enabled": true,
		"camera_far": 2400.0,
		"max_3d_audio_cars": 10,
		"landmark_detail": "full",
		"landmark_cull_dist": 1250.0,
		"landmark_shadows": true,
		"animated_landmarks": true,
		"use_hdri_sky": true,
		"contact_shadows": true,
		"volumetric_floodlights": true,
		"racing_particles": "full",
		"color_grade_enabled": true,
		"speed_lines_enabled": true,
	},
	"ultra": {
		"label": "Ультра",
		"render_scale": 1.0,
		"msaa_3d": Viewport.MSAA_4X,
		"screen_space_aa": Viewport.SCREEN_SPACE_AA_DISABLED,
		"use_taa": false,
		"shadows_enabled": true,
		"shadow_size": 4096,
		"shadow_distance": 380.0,
		"ssao": true,
		"ssil": true,
		"ssr": true,
		"ssr_always_on": true,
		"ssr_max_steps": 48,
		"reflection_probes": true,
		"road_shader": true,
		"camera_juice_scale": 1.0,
		"skidmark_max_segments": 480,
		"glow": true,
		"foliage_density": 1.0,
		"crowd_density": 1.0,
		"clouds_mode": "full",
		"aurora_enabled": true,
		"camera_far": 2600.0,
		"max_3d_audio_cars": 10,
		"landmark_detail": "full",
		"landmark_cull_dist": 1700.0,
		"landmark_shadows": true,
		"animated_landmarks": true,
		"use_hdri_sky": true,
		"contact_shadows": true,
		"volumetric_floodlights": true,
		"racing_particles": "full",
		"color_grade_enabled": true,
		"speed_lines_enabled": true,
	},
}

var preset: String = "medium"
var vsync_enabled: bool = true
var fps_cap: int = 0
var resolution: String = "1280x720"
var show_fps: bool = false

var _fps_layer: CanvasLayer = null
var _fps_label: Label = null
var _fps_timer: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_fps_overlay()
	preset = detect_default_preset()
	apply_all()


func _process(delta: float) -> void:
	if _fps_layer == null or not _fps_layer.visible:
		return
	_fps_timer += delta
	if _fps_timer >= 0.25:
		_fps_timer = 0.0
		if _fps_label != null:
			_fps_label.text = "FPS: %d" % Engine.get_frames_per_second()


func _build_fps_overlay() -> void:
	_fps_layer = CanvasLayer.new()
	_fps_layer.name = "FPSOverlayLayer"
	_fps_layer.layer = 120
	_fps_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_fps_layer.visible = show_fps
	add_child(_fps_layer)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps_layer.add_child(root)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = -118.0
	panel.offset_right = -16.0
	panel.offset_top = 12.0
	panel.offset_bottom = 44.0

	var sb := StyleBoxFlat.new()
	sb.bg_color = TRCTheme.INK_BROADCAST
	sb.border_color = TRCTheme.GOLD_HAIRLINE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", sb)
	root.add_child(panel)

	_fps_label = Label.new()
	_fps_label.text = "FPS: 60"
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fps_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fps_label.add_theme_font_size_override("font_size", 14)
	_fps_label.add_theme_color_override("font_color", TRCTheme.GOLD_BRIGHT)
	panel.add_child(_fps_label)


func detect_default_preset() -> String:
	if DisplayServer.get_name() == "headless":
		return "medium"
	var gpu_name := RenderingServer.get_video_adapter_name().to_lower()
	if (
		gpu_name.contains("llvmpipe")
		or gpu_name.contains("swiftshader")
		or gpu_name.contains("intel(r) hd")
		or gpu_name.contains("intel(r) uhd")
	):
		return "low"
	if (
		gpu_name.contains("rtx")
		or gpu_name.contains("rx 6")
		or gpu_name.contains("rx 7")
		or gpu_name.contains("rx 8")
		or gpu_name.contains("apple m2")
		or gpu_name.contains("apple m3")
		or gpu_name.contains("apple m4")
	):
		return "high"
	return "medium"


func get_preset_config(preset_id: String = "") -> Dictionary:
	var key := preset_id if preset_id != "" else preset
	if not PRESETS.has(key):
		key = "medium"
	return (PRESETS[key] as Dictionary).duplicate()


func set_preset(preset_id: String, emit_change: bool = true) -> void:
	if not PRESETS.has(preset_id):
		return
	preset = preset_id
	apply_all(emit_change)


func apply_all(emit_change: bool = true) -> void:
	var cfg := get_preset_config(preset)
	Engine.max_fps = maxi(0, fps_cap)

	if _fps_layer != null:
		_fps_layer.visible = show_fps
		if show_fps and _fps_label != null:
			_fps_label.text = "FPS: %d" % Engine.get_frames_per_second()

	if DisplayServer.get_name() != "headless":
		var vsync_mode := DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED
		DisplayServer.window_set_vsync_mode(vsync_mode)

		var vp := get_viewport()
		if vp != null:
			var rs := float(cfg.get("render_scale", 1.0))
			vp.scaling_3d_scale = rs
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.msaa_3d = int(cfg.get("msaa_3d", Viewport.MSAA_2X))
			vp.screen_space_aa = int(cfg.get("screen_space_aa", Viewport.SCREEN_SPACE_AA_DISABLED))
			vp.use_taa = bool(cfg.get("use_taa", false))

		RenderingServer.directional_shadow_atlas_set_size(int(cfg.get("shadow_size", 2048)), true)

		var gs := get_node_or_null("/root/GameState")
		var is_fs := bool(gs.get("fullscreen")) if gs != null else false
		if not is_fs:
			var parts := resolution.split("x")
			if parts.size() == 2:
				var w := int(parts[0])
				var h := int(parts[1])
				if w >= 640 and h >= 360:
					DisplayServer.window_set_size(Vector2i(w, h))

	if emit_change:
		var lm := get_node_or_null("/root/LogManager")
		if lm != null and lm.has_method("info"):
			lm.call("info", "Graphics", "Applied preset=%s vsync=%s fps_cap=%d res=%s" % [preset, str(vsync_enabled), fps_cap, resolution])
		settings_changed.emit()


func apply_to_scene(env: Environment, sun: DirectionalLight3D, track: TrackBuilder, camera: Camera3D) -> void:
	var cfg := get_preset_config(preset)
	if env != null:
		env.glow_enabled = bool(cfg.get("glow", true))
		env.ssao_enabled = bool(cfg.get("ssao", false))
		env.ssao_radius = 1.1
		env.ssao_intensity = 1.55 if preset == "ultra" else 1.30
		env.ssao_power = 1.5
		env.ssao_detail = 0.45
		env.ssao_horizon = 0.08
		env.ssao_light_affect = 0.25
		env.ssil_enabled = bool(cfg.get("ssil", false))
		env.ssil_radius = 4.5
		env.ssil_intensity = 0.85 if preset == "ultra" else 0.70
		env.ssil_sharpness = 0.92
		env.ssil_normal_rejection = 1.0
		env.ssr_max_steps = maxi(1, int(cfg.get("ssr_max_steps", 32)))
		env.ssr_fade_in = 0.15
		env.ssr_fade_out = 2.0
		env.ssr_depth_tolerance = 0.25
		env.ssr_enabled = bool(cfg.get("ssr", false)) and bool(cfg.get("ssr_always_on", false))
	if sun != null:
		sun.shadow_enabled = bool(cfg.get("shadows_enabled", true))
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_fade_start = 0.8
		sun.directional_shadow_blend_splits = true
		sun.directional_shadow_split_1 = 0.08
		sun.directional_shadow_split_2 = 0.22
		sun.directional_shadow_split_3 = 0.52
		sun.shadow_bias = 0.03
		sun.shadow_normal_bias = 1.4
		sun.directional_shadow_max_distance = float(cfg.get("shadow_distance", 220.0))
	if camera != null:
		camera.near = 0.25
		camera.far = float(cfg.get("camera_far", 1400.0))
	if track != null and track.has_method("apply_graphics_settings"):
		track.apply_graphics_settings(cfg)


func to_dict() -> Dictionary:
	return {
		"preset": preset,
		"vsync_enabled": vsync_enabled,
		"fps_cap": fps_cap,
		"resolution": resolution,
		"show_fps": show_fps,
	}


func from_dict(data: Dictionary) -> void:
	var p := str(data.get("preset", ""))
	preset = p if PRESETS.has(p) else detect_default_preset()
	vsync_enabled = bool(data.get("vsync_enabled", true))
	var cap := int(data.get("fps_cap", 0))
	fps_cap = cap if cap in FPS_CAP_OPTIONS else 0
	var res := str(data.get("resolution", "1280x720"))
	resolution = res if res in RESOLUTION_OPTIONS else "1280x720"
	show_fps = bool(data.get("show_fps", false))
