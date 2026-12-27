extends SceneTree
## GPU screenshot & metrics capture for all 9 tracks (or a single track).
## Usage:
##   godot --path game --resolution 1280x720 --script res://tests/capture_track_shots.gd -- <id|all> <tag>

const ALL_TRACKS: Array[String] = [
	"mondstadt", "liyue", "inazuma", "sumeru_forest", "sumeru_desert",
	"fontaine", "natlan", "nodkrai", "snezhnaya",
]

var _target_arg: String = "all"
var _tag: String = "before"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1 and args[0].strip_edges() != "":
		_target_arg = args[0].strip_edges()
	if args.size() >= 2 and args[1].strip_edges() != "":
		_tag = args[1].strip_edges()
	call_deferred("_run")


func _get_tracks() -> Array[String]:
	if _target_arg == "all":
		return ALL_TRACKS.duplicate()
	var out: Array[String] = []
	for part: String in _target_arg.split(","):
		var s := part.strip_edges()
		if s != "":
			out.append(s)
	return out


func _get_medium_cfg() -> Dictionary:
	var gs := root.get_node_or_null("GraphicsSettings")
	if gs != null:
		if gs.has_method("set_preset"):
			gs.call("set_preset", "medium")
		if gs.has_method("get_preset_config"):
			var cfg_v: Variant = gs.call("get_preset_config")
			if cfg_v is Dictionary:
				return cfg_v as Dictionary
	return {
		"foliage_density": 0.60,
		"crowd_density": 0.60,
		"clouds_mode": "simple",
		"aurora_enabled": true,
		"camera_far": 1400.0,
		"landmark_detail": "standard",
		"landmark_cull_dist": 780.0,
		"landmark_shadows": false,
		"animated_landmarks": true,
		"use_hdri_sky": true,
		"shadows_enabled": true,
		"glow": true,
	}


func _build_env_and_sun(container: Node3D, track_id: String, cfg_t: Dictionary, preset_cfg: Dictionary) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var use_hdri := bool(preset_cfg.get("use_hdri_sky", true))
	var hdri_tex: Texture2D = null
	var ar := root.get_node_or_null("AssetResolver")
	if use_hdri and ar != null and ar.has_method("load_hdri_or_null"):
		hdri_tex = ar.call("load_hdri_or_null", track_id, str(cfg_t.get("time_of_day", "day"))) as Texture2D
	if hdri_tex != null:
		var pano_mat := PanoramaSkyMaterial.new()
		pano_mat.panorama = hdri_tex
		sky.sky_material = pano_mat
	else:
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color.from_string(str(cfg_t.get("sky_top", "#2563EB")), Color(0.15, 0.39, 0.92))
		sky_mat.sky_horizon_color = Color.from_string(str(cfg_t.get("sky_horizon", "#BAE6FD")), Color(0.73, 0.90, 0.99))
		var sky_gnd := Color.from_string(str(cfg_t.get("sky_ground_color", cfg_t.get("ground_color", "#3F6212"))), Color(0.25, 0.38, 0.07))
		sky_mat.ground_horizon_color = sky_gnd
		sky_mat.ground_bottom_color = sky_gnd.darkened(0.35)
		sky_mat.sun_angle_max = 8.0
		sky_mat.sun_curve = 0.12
		sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = float(cfg_t.get("ambient_energy", 0.72))
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.04
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.05
	env.adjustment_contrast = 1.06
	env.glow_enabled = bool(preset_cfg.get("glow", true))
	env.glow_bloom = 0.08
	env.glow_intensity = 0.36
	env.glow_hdr_threshold = 1.25

	var fog_on := bool(cfg_t.get("fog_enabled", false))
	env.fog_enabled = true
	env.fog_light_color = Color.from_string(str(cfg_t.get("fog_color", cfg_t.get("sky_horizon", "#BAE6FD"))), Color(0.7, 0.8, 0.9))
	env.fog_density = float(cfg_t.get("fog_density", 0.00024)) if fog_on else 0.00022
	env.fog_aerial_perspective = 0.68 if fog_on else 0.72

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	container.add_child(world_env)

	var sun := DirectionalLight3D.new()
	var sun_rot: Array = cfg_t.get("sun_rotation", [-48.0, 35.0, 0.0])
	if sun_rot.size() >= 3:
		sun.rotation_degrees = Vector3(float(sun_rot[0]), float(sun_rot[1]), float(sun_rot[2]))
	else:
		sun.rotation_degrees = Vector3(-48.0, 35.0, 0.0)
	sun.light_color = Color.from_string(str(cfg_t.get("sun_color", "#FFFFFF")), Color.WHITE)
	sun.light_energy = float(cfg_t.get("sun_energy", 1.35))
	sun.shadow_enabled = bool(preset_cfg.get("shadows_enabled", true))
	container.add_child(sun)


func _wait_frames(n: int) -> void:
	for _i: int in range(n):
		await process_frame


func _capture_view(cam: Camera3D, pos: Vector3, target: Vector3, out_path: String) -> void:
	cam.global_position = pos
	cam.look_at(target, Vector3.UP)
	await _wait_frames(6)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png(out_path)
		print("  [SHOT] %s (%dx%d)" % [out_path, img.get_width(), img.get_height()])
	else:
		printerr("  [WARN] null image for %s" % out_path)


func _run() -> void:
	var preset_cfg := _get_medium_cfg()
	var repo_root := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	var out_dir := repo_root.path_join("build/shots/%s" % _tag)
	DirAccess.make_dir_recursive_absolute(out_dir)

	var metrics_path := out_dir.path_join("metrics.json")
	var metrics: Dictionary = {}
	if FileAccess.file_exists(metrics_path):
		var mf := FileAccess.open(metrics_path, FileAccess.READ)
		if mf != null:
			var parsed: Variant = JSON.parse_string(mf.get_as_text())
			mf.close()
			if parsed is Dictionary:
				metrics = parsed as Dictionary

	var tracks := _get_tracks()
	for tid: String in tracks:
		print("\n=== CAPTURE: %s [%s] ===" % [tid, _tag])
		var container := Node3D.new()
		container.name = "ShotContainer_%s" % tid
		root.add_child(container)

		var tb := TrackBuilder.new()
		tb.name = "TrackBuilder"
		container.add_child(tb)

		var t0 := Time.get_ticks_usec()
		tb.build_from_track_id(tid)
		var build_ms := float(Time.get_ticks_usec() - t0) / 1000.0
		tb.apply_graphics_settings(preset_cfg)

		_build_env_and_sun(container, tid, tb.track_config, preset_cfg)

		var cam := Camera3D.new()
		cam.fov = 62.0
		cam.near = 0.25
		cam.far = float(preset_cfg.get("camera_far", 1400.0))
		cam.current = true
		container.add_child(cam)

		# 1. Driver view (measure FPS & draw calls on this view)
		var d_xf := tb.get_transform_at_progress(0.01)
		var d_tgt_xf := tb.get_transform_at_progress(0.06)
		var d_pos := d_xf.origin + Vector3(0.0, 1.6, 0.0)
		var d_tgt := d_tgt_xf.origin + Vector3(0.0, 2.2, 0.0)
		cam.global_position = d_pos
		cam.look_at(d_tgt, Vector3.UP)
		await _wait_frames(8)
		var fps_t0 := Time.get_ticks_usec()
		var n_frames := 60
		await _wait_frames(n_frames)
		var fps_dt := float(Time.get_ticks_usec() - fps_t0) / 1_000_000.0
		var avg_fps := float(n_frames) / maxf(fps_dt, 0.001)
		var draw_calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var primitives := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		await _capture_view(cam, d_pos, d_tgt, out_dir.path_join("%s_driver.png" % tid))

		# 2. Corner view (highest curvature)
		var best_t := 0.25
		var best_c := -1.0
		for i: int in range(100):
			var tt := float(i) / 100.0
			var cc := tb.get_curvature_at(tt)
			if cc > best_c:
				best_c = cc
				best_t = tt
		var c_info := tb.get_signed_curvature_at(best_t)
		var outer_s := -float(c_info.get("inner_side", 1.0))
		if absf(outer_s) < 0.1:
			outer_s = 1.0
		var apex_xf := tb.get_transform_at_progress(best_t)
		var track_len := maxf(tb.get_track_length(), 100.0)
		var back_t := fposmod(best_t - 35.0 / track_len, 1.0)
		var back_xf := tb.get_transform_at_progress(back_t)
		var corner_pos := back_xf.origin + back_xf.basis.x * (outer_s * 6.0) + Vector3(0.0, 12.0, 0.0)
		var corner_tgt := apex_xf.origin + Vector3(0.0, 1.2, 0.0)
		await _capture_view(cam, corner_pos, corner_tgt, out_dir.path_join("%s_corner.png" % tid))

		# 3. Chase view
		var ch_xf := tb.get_transform_at_progress(0.35)
		var ch_fwd_xf := tb.get_transform_at_progress(fposmod(0.35 + 60.0 / track_len, 1.0))
		await _capture_view(cam, ch_xf.origin + Vector3(0.0, 3.6, 0.0), ch_fwd_xf.origin + Vector3(0.0, 1.8, 0.0), out_dir.path_join("%s_chase.png" % tid))

		# 4. Aerial view
		var mm := tb.get_minimap_points(120)
		var pts_v: Variant = mm.get("points", [])
		var min_x := 1e9
		var max_x := -1e9
		var min_z := 1e9
		var max_z := -1e9
		if pts_v is Array:
			for p: Variant in pts_v:
				if p is Vector2:
					var pv := p as Vector2
					min_x = minf(min_x, pv.x)
					max_x = maxf(max_x, pv.x)
					min_z = minf(min_z, pv.y)
					max_z = maxf(max_z, pv.y)
		if min_x > max_x:
			min_x = -200.0; max_x = 200.0; min_z = -200.0; max_z = 200.0
		var center := Vector3((min_x + max_x) * 0.5, 0.0, (min_z + max_z) * 0.5)
		var span := maxf(max_x - min_x, max_z - min_z)
		await _capture_view(cam, center + Vector3(-span * 0.45, span * 0.55, span * 0.55), center, out_dir.path_join("%s_aerial.png" % tid))

		metrics[tid] = {
			"build_ms": roundf(build_ms * 10.0) / 10.0,
			"avg_fps": roundf(avg_fps * 10.0) / 10.0,
			"draw_calls": draw_calls,
			"primitives": primitives,
			"corner_t": roundf(best_t * 1000.0) / 1000.0,
			"camera_far": cam.far,
		}
		print("  [METRICS] build=%.1fms fps=%.1f draws=%d prims=%d" % [build_ms, avg_fps, draw_calls, primitives])

		container.queue_free()
		await _wait_frames(3)

	var wf := FileAccess.open(metrics_path, FileAccess.WRITE)
	if wf != null:
		wf.store_string(JSON.stringify(metrics, "\t"))
		wf.close()
	print("Wrote metrics: %s" % metrics_path)
	quit(0)
