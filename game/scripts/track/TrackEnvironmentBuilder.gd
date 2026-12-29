class_name TrackEnvironmentBuilder
extends RefCounted
## Процедурный генератор окружения за трассой: F1-инфраструктура, леса MultiMesh, холмы, горы 360°, вода, облака и полярное сияние.

static var _mesh_cache: Dictionary = {}


static func build_f1_trackside_only(
	track: TrackBuilder,
	scenery_root: Node3D,
	offtrack_root: Node3D,
	wo: float,
	track_len: float,
	accent_col: Color,
	secondary_col: Color
) -> void:
	if track == null or track.path_node == null or track.path_node.curve == null:
		return
	var bounds := _compute_track_bounds(track.path_node.curve, track_len)
	var center: Vector2 = bounds["center"]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(abs(track.track_id.hash())) + 7331
	_build_f1_furniture(track, scenery_root, offtrack_root, wo, track_len, accent_col, secondary_col, false, false)
	var biome_id := str(track.track_config.get("biome", track.track_id))
	var sky_gnd_col := Color.from_string(str(track.track_config.get("sky_ground_color", track.track_config.get("ground_color", "#3F6212"))), Color("#3F6212"))
	_build_horizon_mountains(offtrack_root, biome_id, sky_gnd_col, center, float(bounds["r_max"]), 860.0)
	_build_tyre_walls(track, offtrack_root, wo, accent_col, secondary_col)
	_build_catch_fences(track, offtrack_root, wo)
	var time_of_day := str(track.track_config.get("time_of_day", "day"))
	if time_of_day in ["night", "dusk", "dawn"]:
		_build_sky_features(offtrack_root, biome_id, track.track_config, center, rng, false)


static func build_world_decor(track: TrackBuilder, scenery_root: Node3D, offtrack_root: Node3D) -> void:
	if track == null or track.path_node == null or track.path_node.curve == null:
		return
	var curve := track.path_node.curve
	var track_len := track.get_track_length()
	if curve.point_count < 3 or track_len <= 10.0:
		return

	var cfg: Dictionary = track.track_config
	var biome := str(cfg.get("biome", track.track_id))
	var accent_col := Color.from_string(str(cfg.get("curb_primary", "#DC2626")), Color("#DC2626"))
	var secondary_col := Color.from_string(str(cfg.get("curb_secondary", "#F8FAFC")), Color("#F8FAFC"))
	var ground_col := Color.from_string(str(cfg.get("ground_color", "#3F6212")), Color(0.25, 0.38, 0.07))
	var wo := track._wall_offset

	var rng := RandomNumberGenerator.new()
	rng.seed = int(abs(track.track_id.hash())) + 7331

	var bounds := _compute_track_bounds(curve, track_len)
	var center: Vector2 = bounds["center"]
	var r_max: float = bounds["r_max"]

	# Слой 1: F1-окружение вдоль полотна (щиты торможения, шинные стеки, билборды, флаги, маршалы, боковые трибуны)
	_build_f1_furniture(track, scenery_root, offtrack_root, wo, track_len, accent_col, secondary_col)

	# Слой 2: Густые леса, кусты, валуны и особая флора биома
	_build_forest_and_flora(track, offtrack_root, biome, wo, bounds, rng)

	# Слой 3: Холмы и дюны среднего плана (во внутреннем кольце и между трассой и горами)
	_build_midground_hills(track, offtrack_root, biome, ground_col, wo, bounds, rng)

	# Слой 4: Панорамное кольцо гор / каньонов / дюн на 360° за трассой
	_build_horizon_mountains(offtrack_root, biome, ground_col, center, r_max)

	# Слой 5: Внешние озёра, морские заливы или лавовые бассейны за пределами кольца
	_build_biome_water(offtrack_root, biome, center, r_max)

	# Слой 6: Объёмные 3D-облака, звёзды, луна и северное сияние
	_build_sky_features(offtrack_root, biome, cfg, center, rng)


static func _compute_track_bounds(curve: Curve3D, track_len: float) -> Dictionary:
	var min_x := 1e9
	var max_x := -1e9
	var min_z := 1e9
	var max_z := -1e9
	var pts: Array[Vector2] = []
	for i: int in range(96):
		var d := (float(i) / 96.0) * track_len
		var p := curve.sample_baked(d, false)
		pts.append(Vector2(p.x, p.z))
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.z)
		max_z = maxf(max_z, p.z)
	var center := Vector2((min_x + max_x) * 0.5, (min_z + max_z) * 0.5)
	var r_max := 0.0
	for p2: Vector2 in pts:
		r_max = maxf(r_max, p2.distance_to(center))
	return {
		"min": Vector2(min_x, min_z),
		"max": Vector2(max_x, max_z),
		"center": center,
		"r_max": r_max,
	}


static func _is_safe_offtrack(track: TrackBuilder, world_pos: Vector3, min_clearance: float) -> bool:
	if not track.is_clear_of_track(world_pos, min_clearance):
		return false
	var t := track.get_progress_at(world_pos)
	if t >= 0.87 or t <= 0.14:
		var lat := track.get_lateral_offset_at(world_pos)
		if lat > -3.5 and lat < 44.0:
			return false
	return true


# ---------------------------------------------------------------------------
# Слой 1: F1-инфраструктура трассы
# ---------------------------------------------------------------------------

static func _build_f1_furniture(
	track: TrackBuilder,
	scenery_root: Node3D,
	offtrack_root: Node3D,
	wo: float,
	track_len: float,
	accent_col: Color,
	secondary_col: Color,
	include_jumbotrons: bool = true,
	include_side_grandstands: bool = true
) -> void:
	var tire_xfs: Array[Transform3D] = []
	var tire_cols: Array[Color] = []
	var board_xfs: Array[Transform3D] = []
	var flag_pole_xfs: Array[Transform3D] = []
	var flag_cloth_xfs: Array[Transform3D] = []
	var flag_cols: Array[Color] = []

	# 1. Таблички торможения (150 / 100 / 50) перед крутыми поворотами
	var board_root := Node3D.new()
	board_root.name = "BrakingBoards"
	offtrack_root.add_child(board_root)
	var board_back_mat := track._make_mat(Color("#0F172A"), 0.45)
	var board_post_mat := track._make_mat(Color("#CBD5E1"), 0.5)
	var board_post_xfs: Array[Transform3D] = []
	var board_panel_xfs: Array[Transform3D] = []

	var sample_n := 140
	var last_brake_t := -1.0
	for i: int in range(sample_n):
		var t := float(i) / float(sample_n)
		if t > 0.88 or t < 0.10:
			continue
		var c_prev := track.get_curvature_at(t - 0.03)
		var c_info := track.get_signed_curvature_at(t)
		var curv := float(c_info["curvature"])
		if curv >= 0.14 and c_prev < 0.09 and (last_brake_t < 0.0 or t - last_brake_t > 0.08):
			last_brake_t = t
			var inner_s := float(c_info["inner_side"])
			var outer_s := -inner_s if absf(inner_s) > 0.1 else -1.0
			var markers: Array[Dictionary] = [
				{"label": "150", "dist": 72.0},
				{"label": "100", "dist": 48.0},
				{"label": "50", "dist": 24.0},
			]
			for m: Dictionary in markers:
				var bt := fposmod(t - float(m["dist"]) / track_len, 1.0)
				if bt > 0.88 or bt < 0.08:
					continue
				var xf := track.get_transform_at_progress(bt)
				var b_pos := xf.origin + xf.basis.x * ((wo + 1.85) * outer_s)
				b_pos.y = 0.0
				if not _is_safe_offtrack(track, b_pos, wo + 1.1):
					continue
				var b_xf := Transform3D(xf.basis, b_pos)
				board_post_xfs.append(b_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.9, 0.0)))
				board_panel_xfs.append(b_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.65, 0.0)))
				var lbl := Label3D.new()
				lbl.text = str(m["label"])
				lbl.font_size = 96
				lbl.pixel_size = 0.0085
				lbl.transform = Transform3D(b_xf.basis, b_xf * Vector3(0.0, 1.65, 0.09))
				lbl.modulate = Color("#FACC15")
				board_root.add_child(lbl)

	if not board_post_xfs.is_empty():
		var bp_mesh := BoxMesh.new()
		bp_mesh.size = Vector3(0.12, 1.8, 0.12)
		_spawn_simple_multimesh(board_root, "BrakingBoardPosts", bp_mesh, board_post_xfs, board_post_mat, false)
		var pan_mesh := BoxMesh.new()
		pan_mesh.size = Vector3(1.5, 1.05, 0.14)
		_spawn_simple_multimesh(board_root, "BrakingBoardPanels", pan_mesh, board_panel_xfs, board_back_mat, false)

	# 2. Внешние шинные / Tecpro барьеры в поворотах
	for i: int in range(120):
		var t := float(i) / 120.0
		var c_info := track.get_signed_curvature_at(t)
		var curv := float(c_info["curvature"])
		if curv > 0.12:
			var outer_s := -float(c_info["inner_side"])
			if absf(outer_s) < 0.1:
				outer_s = -1.0
			if outer_s > 0.0 and (t > 0.89 or t < 0.12):
				continue
			var xf := track.get_transform_at_progress(t)
			var tp := xf.origin + xf.basis.x * ((wo + 1.15) * outer_s)
			tp.y = 0.48
			if _is_safe_offtrack(track, tp, wo + 0.8):
				tire_xfs.append(Transform3D(xf.basis, tp))
				tire_cols.append(accent_col if (i % 2 == 0) else secondary_col)

	if not tire_xfs.is_empty():
		var t_mm := MultiMesh.new()
		t_mm.transform_format = MultiMesh.TRANSFORM_3D
		t_mm.use_colors = true
		var t_mesh := BoxMesh.new()
		t_mesh.size = Vector3(0.95, 0.96, 3.2)
		t_mm.mesh = t_mesh
		t_mm.instance_count = tire_xfs.size()
		for k: int in range(tire_xfs.size()):
			t_mm.set_instance_transform(k, tire_xfs[k])
			t_mm.set_instance_color(k, tire_cols[k])
		var t_mmi := MultiMeshInstance3D.new()
		t_mmi.name = "CornerTireStacks"
		t_mmi.multimesh = t_mm
		var t_mat := StandardMaterial3D.new()
		t_mat.vertex_color_use_as_albedo = true
		t_mat.roughness = 0.72
		t_mmi.material_override = t_mat
		t_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		offtrack_root.add_child(t_mmi)

	# 3. Спонсорские щиты и флаги по обе стороны полотна
	var flag_palette: Array[Color] = [accent_col, secondary_col, Color("#FACC15"), Color("#38BDF8"), Color("#EC4899")]
	for i: int in range(48):
		var t := fposmod(0.03 + float(i) * (1.0 / 48.0), 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var xf := track.get_transform_at_progress(t)
		var bp := xf.origin + xf.basis.x * ((wo + 2.4) * side)
		bp.y = 1.05
		if _is_safe_offtrack(track, bp, wo + 1.4):
			var b_basis := xf.basis.rotated(Vector3.UP, PI * 0.5 if side < 0.0 else -PI * 0.5)
			board_xfs.append(Transform3D(b_basis, bp))
		if i % 2 == 0:
			var fp := xf.origin + xf.basis.x * ((wo + 3.4) * (-side))
			fp.y = 0.0
			if _is_safe_offtrack(track, fp, wo + 2.2):
				flag_pole_xfs.append(Transform3D(Basis.IDENTITY, fp + Vector3(0.0, 3.6, 0.0)))
				var c_basis := xf.basis.rotated(Vector3.UP, 0.25)
				flag_cloth_xfs.append(Transform3D(c_basis, fp + Vector3(0.0, 6.2, 0.0) + xf.basis.z * 0.85))
				flag_cols.append(flag_palette[i % flag_palette.size()])

	if not board_xfs.is_empty():
		var b_mm := MultiMesh.new()
		b_mm.transform_format = MultiMesh.TRANSFORM_3D
		var b_box := BoxMesh.new()
		b_box.size = Vector3(6.4, 1.65, 0.25)
		b_mm.mesh = b_box
		b_mm.instance_count = board_xfs.size()
		for k: int in range(board_xfs.size()):
			b_mm.set_instance_transform(k, board_xfs[k])
		var b_mmi := MultiMeshInstance3D.new()
		b_mmi.name = "SponsorBillboards"
		b_mmi.multimesh = b_mm
		b_mmi.material_override = TrackMaterialLibrary.get_billboard_material(accent_col, secondary_col)
		offtrack_root.add_child(b_mmi)

	if not flag_pole_xfs.is_empty():
		var fp_mm := MultiMesh.new()
		fp_mm.transform_format = MultiMesh.TRANSFORM_3D
		var pole_cyl := CylinderMesh.new()
		pole_cyl.top_radius = 0.07
		pole_cyl.bottom_radius = 0.09
		pole_cyl.height = 7.2
		pole_cyl.radial_segments = 6
		fp_mm.mesh = pole_cyl
		fp_mm.instance_count = flag_pole_xfs.size()
		for k: int in range(flag_pole_xfs.size()):
			fp_mm.set_instance_transform(k, flag_pole_xfs[k])
		var fp_mmi := MultiMeshInstance3D.new()
		fp_mmi.name = "CircuitFlagPoles"
		fp_mmi.multimesh = fp_mm
		fp_mmi.material_override = track._make_mat(Color("#CBD5E1"), 0.45)
		fp_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		offtrack_root.add_child(fp_mmi)

		var fc_mm := MultiMesh.new()
		fc_mm.transform_format = MultiMesh.TRANSFORM_3D
		fc_mm.use_colors = true
		var cloth_box := BoxMesh.new()
		cloth_box.size = Vector3(0.06, 1.3, 1.8)
		fc_mm.mesh = cloth_box
		fc_mm.instance_count = flag_cloth_xfs.size()
		for k: int in range(flag_cloth_xfs.size()):
			fc_mm.set_instance_transform(k, flag_cloth_xfs[k])
			fc_mm.set_instance_color(k, flag_cols[k])
		var fc_mmi := MultiMeshInstance3D.new()
		fc_mmi.name = "CircuitFlags"
		fc_mmi.multimesh = fc_mm
		var fc_mat := StandardMaterial3D.new()
		fc_mat.vertex_color_use_as_albedo = true
		fc_mat.roughness = 0.65
		fc_mmi.material_override = fc_mat
		fc_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		offtrack_root.add_child(fc_mmi)

	# 4. Посты маршалов (6 детализированных будок на ключевых поворотах -> в BiomeScenery)
	var post_mat := track._make_mat(Color("#334155"), 0.7)
	var post_glass_mat := StandardMaterial3D.new()
	post_glass_mat.albedo_color = Color(0.22, 0.56, 0.80, 0.82)
	post_glass_mat.metallic = 0.65
	post_glass_mat.roughness = 0.14
	var rail_mat := track._make_mat(Color("#CBD5E1"), 0.42)
	var roof_mat := track._make_mat(accent_col, 0.55)
	var flag_mat := track._make_mat(Color("#FACC15"), 0.35, 1.35)
	for mi: int in range(6):
		var t := fposmod(0.16 + float(mi) * 0.13, 1.0)
		var side := 1.0 if (mi % 2 == 0) else -1.0
		var res := track._try_make_prop_transform(t, side, wo + 6.5, wo + 5.0)
		if not bool(res["ok"]):
			continue
		var xf := res["xf"] as Transform3D
		if not _is_safe_offtrack(track, xf.origin, wo + 5.0):
			continue
		var post: Node3D = track._spawn_landmark(scenery_root, "f1_marshal_post", xf, Vector3.ONE, "detail", mi, false)
		if post == null:
			post = Node3D.new()
			post.name = "MarshalPost_%d" % mi
			post.transform = xf
			track._add_box_part(post, Vector3(2.4, 2.4, 2.4), Vector3(0.0, 1.2, 0.0), post_mat)
			track._add_box_part(post, Vector3(2.55, 0.95, 1.9), Vector3(0.0, 1.75, 0.0), post_glass_mat)
			track._add_box_part(post, Vector3(2.8, 0.18, 2.8), Vector3(0.0, 2.55, 0.0), rail_mat)
			track._add_box_part(post, Vector3(2.9, 0.28, 2.9), Vector3(0.0, 3.85, 0.0), roof_mat)
			track._add_cyl_part(post, 0.06, 0.08, 1.4, Vector3(-1.05, 3.2, -1.05), rail_mat, 6)
			track._add_cyl_part(post, 0.06, 0.08, 1.4, Vector3(1.05, 3.2, -1.05), rail_mat, 6)
			track._add_cyl_part(post, 0.06, 0.08, 1.4, Vector3(-1.05, 3.2, 1.05), rail_mat, 6)
			track._add_cyl_part(post, 0.06, 0.08, 1.4, Vector3(1.05, 3.2, 1.05), rail_mat, 6)
			track._add_cyl_part(post, 0.025, 0.035, 1.35, Vector3(0.95, 4.65, 0.85), rail_mat, 6)
			track._add_box_part(post, Vector3(1.15, 0.65, 0.12), Vector3(0.0, 4.35, 0.0), flag_mat)
			scenery_root.add_child(post)
		else:
			post.name = "MarshalPost_%d" % mi

	# 4b. Трассовые LED-экраны трансляции (Jumbotron)
	if include_jumbotrons:
		var j_screen_mat := TrackMaterialLibrary.get_billboard_material(accent_col, secondary_col)
		var j_frame_mat := track._make_mat(Color("#0F172A"), 0.55)
		for ji: int in range(3):
			var jt: float = float([0.21, 0.48, 0.72][ji])
			var j_side := 1.0 if (ji % 2 == 0) else -1.0
			var jres := track._try_make_prop_transform(jt, j_side, wo + 12.0, wo + 10.0)
			if not bool(jres["ok"]):
				continue
			var jxf := jres["xf"] as Transform3D
			if not _is_safe_offtrack(track, jxf.origin, wo + 10.0):
				continue
			var jb := Node3D.new()
			jb.name = "CircuitJumbotron_%d" % ji
			jb.transform = jxf
			track._add_cyl_part(jb, 0.45, 0.62, 5.2, Vector3(0.0, 2.6, 0.0), j_frame_mat, 8)
			track._add_box_part(jb, Vector3(9.4, 5.0, 0.85), Vector3(0.0, 7.2, 0.0), j_frame_mat)
			track._add_box_part(jb, Vector3(8.6, 4.2, 0.16), Vector3(0.0, 7.2, 0.46), j_screen_mat)
			track._add_box_part(jb, Vector3(8.6, 4.2, 0.16), Vector3(0.0, 7.2, -0.46), j_screen_mat)
			track._add_box_part(jb, Vector3(9.8, 0.35, 1.3), Vector3(0.0, 9.85, 0.0), roof_mat)
			scenery_root.add_child(jb)

	# 5. Дополнительные зрительские трибуны в зрелищных секторах
	if include_side_grandstands:
		var stand_mat := track._make_mat(Color("#1E293B"), 0.8)
		var seat_palette: Array[Color] = [accent_col, secondary_col, Color("#38BDF8"), Color("#FACC15"), Color("#F8FAFC")]
		for si: int in range(3):
			var t: float = float([0.27, 0.54, 0.75][si])
			var res := track._try_make_prop_transform(t, -1.0 if (si % 2 == 0) else 1.0, wo + 18.5, wo + 13.5)
			if not bool(res["ok"]):
				continue
			var xf := res["xf"] as Transform3D
			if not _is_safe_offtrack(track, xf.origin, wo + 13.5):
				continue
			var side_sign := float(res["side"])
			var stand := Node3D.new()
			stand.name = "SideGrandstand_%d" % si
			stand.transform = xf
			if side_sign > 0.0:
				stand.rotate_object_local(Vector3.UP, PI)
			for tier: int in range(4):
				var tx := -float(tier) * 1.45 + 2.2
				var th := 1.1 + float(tier) * 1.15
				track._add_box_part(stand, Vector3(1.5, th, 42.0), Vector3(tx, th * 0.5, 0.0), stand_mat)
			track._add_box_part(stand, Vector3(9.0, 0.55, 44.0), Vector3(0.0, 6.4, 0.0), roof_mat)
			var smm := MultiMesh.new()
			smm.transform_format = MultiMesh.TRANSFORM_3D
			smm.use_colors = true
			var smesh := BoxMesh.new()
			smesh.size = Vector3(0.42, 0.85, 0.42)
			smm.mesh = smesh
			smm.instance_count = 80
			for k: int in range(80):
				var r_idx := k % 4
				var c_idx := k / 4
				var sx := -float(r_idx) * 1.45 + 2.2
				var sy := 1.1 + float(r_idx) * 1.15 + 0.42
				var sz := -19.0 + float(c_idx) * 2.0
				smm.set_instance_transform(k, Transform3D(Basis.IDENTITY, Vector3(sx, sy, sz)))
				smm.set_instance_color(k, seat_palette[(k * 5 + si) % seat_palette.size()])
			var smmi := MultiMeshInstance3D.new()
			smmi.name = "SideSpectators_%d" % si
			smmi.multimesh = smm
			var smat := StandardMaterial3D.new()
			smat.vertex_color_use_as_albedo = true
			smat.roughness = 0.78
			smmi.material_override = smat
			smmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			stand.add_child(smmi)
			scenery_root.add_child(stand)


# ---------------------------------------------------------------------------
# Слой 2: Густые леса, кусты, валуны и особая флора
# ---------------------------------------------------------------------------

static func _build_forest_and_flora(
	track: TrackBuilder,
	offtrack_root: Node3D,
	biome: String,
	wo: float,
	bounds: Dictionary,
	rng: RandomNumberGenerator
) -> void:
	var min_b: Vector2 = bounds["min"] - Vector2(240.0, 240.0)
	var max_b: Vector2 = bounds["max"] + Vector2(240.0, 240.0)

	# Определим палитры и архетипы деревьев под биом
	var arch_a := "broadleaf"
	var arch_b := "pine"
	var weight_a := 0.70
	var bark_col := Color("#5C3D28")
	var cols_a: Array[Color] = [Color("#2F7D32"), Color("#3E8E41"), Color("#5A9E3A"), Color("#256328")]
	var cols_b: Array[Color] = [Color("#1E4D2B"), Color("#2B6A3E"), Color("#183E22")]
	var bush_cols: Array[Color] = [Color("#2E7D32"), Color("#4CAF50"), Color("#8BC34A"), Color("#FACC15")]
	var rock_col := Color("#78716C")
	var tree_target := 230
	var bush_target := 180
	var rock_target := 85

	match biome:
		"mondstadt":
			cols_a = [Color("#2E7D32"), Color("#43A047"), Color("#689F38"), Color("#256B27")]
			cols_b = [Color("#1B4332"), Color("#2D6A4F"), Color("#1D4E35")]
			bush_cols = [Color("#388E3C"), Color("#66BB6A"), Color("#FDE047"), Color("#F8FAFC")]
			rock_col = Color("#94A3B8")
		"liyue":
			bark_col = Color("#6B4423")
			weight_a = 0.58
			cols_a = [Color("#D97706"), Color("#F59E0B"), Color("#DC2626"), Color("#B45309")]
			cols_b = [Color("#1F5132"), Color("#2B6B44"), Color("#174028")]
			bush_cols = [Color("#B45309"), Color("#D97706"), Color("#4D7C0F"), Color("#FDE68A")]
			rock_col = Color("#8C6743")
		"inazuma":
			bark_col = Color("#3A2431")
			arch_a = "sakura"
			arch_b = "pine"
			weight_a = 0.76
			cols_a = [Color("#F472B6"), Color("#F9A8D4"), Color("#EC4899"), Color("#FBCFE8")]
			cols_b = [Color("#2A1E3D"), Color("#3B2954"), Color("#211630")]
			bush_cols = [Color("#7E22CE"), Color("#A855F7"), Color("#F472B6"), Color("#4C1D95")]
			rock_col = Color("#475569")
		"sumeru_forest":
			bark_col = Color("#4A3520")
			arch_a = "jungle"
			arch_b = "broadleaf"
			weight_a = 0.72
			cols_a = [Color("#0E6E3B"), Color("#15803D"), Color("#22A052"), Color("#065F46")]
			cols_b = [Color("#16A34A"), Color("#10B981"), Color("#22C55E")]
			bush_cols = [Color("#10B981"), Color("#22C55E"), Color("#047857"), Color("#2DD4BF")]
			rock_col = Color("#4D6654")
			tree_target = 250
		"sumeru_desert":
			bark_col = Color("#6E4E2E")
			arch_a = "palm"
			arch_b = "palm"
			weight_a = 1.0
			cols_a = [Color("#4D7C0F"), Color("#65A30D"), Color("#3F6212"), Color("#84CC16")]
			bush_cols = [Color("#92703A"), Color("#A16207"), Color("#65A30D")]
			rock_col = Color("#B58952")
			tree_target = 95
			bush_target = 120
			rock_target = 135
		"fontaine":
			bark_col = Color("#574330")
			arch_a = "broadleaf"
			arch_b = "pine"
			weight_a = 0.65
			cols_a = [Color("#2D7A4F"), Color("#3D8B5B"), Color("#4EA36E"), Color("#266341")]
			cols_b = [Color("#1B4D3E"), Color("#245C4B")]
			bush_cols = [Color("#10B981"), Color("#38BDF8"), Color("#F472B6"), Color("#FACC15")]
			rock_col = Color("#CBD5E1")
			tree_target = 165
		"natlan":
			bark_col = Color("#3F271E")
			arch_a = "palm"
			arch_b = "broadleaf"
			weight_a = 0.65
			cols_a = [Color("#65A30D"), Color("#B45309"), Color("#854D0E"), Color("#CA8A04")]
			cols_b = [Color("#7C2D12"), Color("#9A3412"), Color("#B45309")]
			bush_cols = [Color("#9A3412"), Color("#EA580C"), Color("#65A30D")]
			rock_col = Color("#442C2A")
			tree_target = 115
			rock_target = 140
		"nodkrai":
			bark_col = Color("#332924")
			arch_a = "pine"
			arch_b = "pine"
			weight_a = 1.0
			cols_a = [Color("#1E4E47"), Color("#285E56"), Color("#163D38"), Color("#356E66")]
			bush_cols = [Color("#36534C"), Color("#475569"), Color("#64748B")]
			rock_col = Color("#475569")
			tree_target = 220
			rock_target = 120
		"snezhnaya":
			bark_col = Color("#3A2E28")
			arch_a = "pine"
			arch_b = "pine"
			weight_a = 1.0
			cols_a = [Color("#E2E8F0"), Color("#CBD5E1"), Color("#BAE6FD"), Color("#F8FAFC")]
			bush_cols = [Color("#CBD5E1"), Color("#93C5FD"), Color("#E2E8F0")]
			rock_col = Color("#94A3B8")
			tree_target = 230
			rock_target = 110

	# Собираем позиции деревьев (кольцо вдоль трассы + сетка инфилд/аутфилд)
	var a_trunks: Array[Transform3D] = []
	var a_canopies: Array[Transform3D] = []
	var a_colors: Array[Color] = []
	var b_trunks: Array[Transform3D] = []
	var b_canopies: Array[Transform3D] = []
	var b_colors: Array[Color] = []

	var tree_pts: Array[Vector3] = []
	var min_tree_clr := wo + 9.0
	# Сначала — плотная кромка леса вдоль всей трассы на разной глубине
	for i: int in range(110):
		var t := float(i) / 110.0 + rng.randf_range(-0.003, 0.003)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := wo + rng.randf_range(12.0, 58.0)
		var xf := track.get_transform_at_progress(t)
		var wp := xf.origin + xf.basis.x * (lat * side)
		wp.y = 0.0
		if _is_safe_offtrack(track, wp, min_tree_clr):
			tree_pts.append(wp)

	# Затем — заполняем инфилд (внутри трассы) и внешнее пространство
	var attempts := 0
	while tree_pts.size() < tree_target and attempts < tree_target * 8:
		attempts += 1
		var wx := rng.randf_range(min_b.x, max_b.x)
		var wz := rng.randf_range(min_b.y, max_b.y)
		var wp := Vector3(wx, 0.0, wz)
		if _is_safe_offtrack(track, wp, min_tree_clr):
			tree_pts.append(wp)

	for p: Vector3 in tree_pts:
		var use_a := (rng.randf() <= weight_a)
		var sc := rng.randf_range(0.78, 1.62)
		var rot_y := rng.randf_range(0.0, TAU)
		var tilt_x := rng.randf_range(-0.06, 0.06)
		var tilt_z := rng.randf_range(-0.06, 0.06)
		var b := Basis.from_euler(Vector3(tilt_x, rot_y, tilt_z)).scaled(Vector3.ONE * sc)
		var xf := Transform3D(b, p)
		if use_a:
			a_trunks.append(xf)
			a_canopies.append(xf)
			a_colors.append(cols_a[rng.randi() % cols_a.size()])
		else:
			b_trunks.append(xf)
			b_canopies.append(xf)
			b_colors.append(cols_b[rng.randi() % cols_b.size()])

	var bark_mat := TrackMaterialLibrary.get_bark_material(bark_col)
	var foliage_mat := TrackMaterialLibrary.get_foliage_material(true, Color.WHITE)

	_spawn_tree_batch(offtrack_root, "A", arch_a, a_trunks, a_canopies, a_colors, bark_mat, foliage_mat)
	if arch_b != arch_a or not b_trunks.is_empty():
		_spawn_tree_batch(offtrack_root, "B", arch_b, b_trunks, b_canopies, b_colors, bark_mat, foliage_mat)

	# Кусты и подлесок
	var bush_xfs: Array[Transform3D] = []
	var bush_cols_arr: Array[Color] = []
	var b_att := 0
	while bush_xfs.size() < bush_target and b_att < bush_target * 6:
		b_att += 1
		var wp := Vector3.ZERO
		if b_att % 2 == 0:
			var t := rng.randf()
			var s := -1.0 if (rng.randf() < 0.5) else 1.0
			var xf_t := track.get_transform_at_progress(t)
			wp = xf_t.origin + xf_t.basis.x * ((wo + rng.randf_range(6.5, 42.0)) * s)
			wp.y = 0.0
		else:
			wp = Vector3(rng.randf_range(min_b.x, max_b.x), 0.0, rng.randf_range(min_b.y, max_b.y))
		if _is_safe_offtrack(track, wp, wo + 5.5):
			var sc := rng.randf_range(0.75, 1.55)
			var bs := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.75, 1.15), sc))
			bush_xfs.append(Transform3D(bs, wp))
			bush_cols_arr.append(bush_cols[rng.randi() % bush_cols.size()])

	if not bush_xfs.is_empty():
		_spawn_colored_multimesh(offtrack_root, "BushClusters", _get_mesh("bush_cluster"), bush_xfs, bush_cols_arr, foliage_mat, false)

	# Скальные валуны и камни биома
	var rock_xfs: Array[Transform3D] = []
	var r_att := 0
	while rock_xfs.size() < rock_target and r_att < rock_target * 7:
		r_att += 1
		var wp := Vector3.ZERO
		if r_att % 3 == 0:
			var t := rng.randf()
			var s := -1.0 if (rng.randf() < 0.5) else 1.0
			var xf_r := track.get_transform_at_progress(t)
			wp = xf_r.origin + xf_r.basis.x * ((wo + rng.randf_range(8.0, 56.0)) * s)
			wp.y = 0.0
		else:
			wp = Vector3(rng.randf_range(min_b.x, max_b.x), 0.0, rng.randf_range(min_b.y, max_b.y))
		if _is_safe_offtrack(track, wp, wo + 6.5):
			var sx := rng.randf_range(1.4, 4.4)
			var sy := rng.randf_range(0.9, 3.0)
			var sz := rng.randf_range(1.4, 4.2)
			var bs := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sx, sy, sz))
			rock_xfs.append(Transform3D(bs, wp))

	if not rock_xfs.is_empty():
		var rock_mat := TrackMaterialLibrary.get_rock_material(rock_col, true, false)
		_spawn_simple_multimesh(offtrack_root, "BiomeRocks", _get_mesh("boulder_rock"), rock_xfs, rock_mat)

	# Светящиеся кристаллы / грибы (Инадзума, Сумеру Лес, Натлан, Снежная)
	if biome in ["inazuma", "sumeru_forest", "natlan", "snezhnaya"]:
		var sp_xfs: Array[Transform3D] = []
		for _s: int in range(36):
			var t := rng.randf()
			var side := -1.0 if (rng.randf() < 0.5) else 1.0
			var xf := track.get_transform_at_progress(t)
			var wp := xf.origin + xf.basis.x * ((wo + rng.randf_range(9.0, 48.0)) * side)
			wp.y = 0.0
			if _is_safe_offtrack(track, wp, wo + 7.0):
				var sc := rng.randf_range(0.8, 1.8)
				sp_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * 1.4, sc)), wp + Vector3(0.0, 0.8 * sc, 0.0)))
		if not sp_xfs.is_empty():
			var sp_col := Color("#A855F7")
			match biome:
				"sumeru_forest":
					sp_col = Color("#2DD4BF")
				"natlan":
					sp_col = Color("#F97316")
				"snezhnaya":
					sp_col = Color("#38BDF8")
			var sp_mesh := CylinderMesh.new()
			sp_mesh.top_radius = 0.08
			sp_mesh.bottom_radius = 0.65
			sp_mesh.height = 2.2
			sp_mesh.radial_segments = 5
			if biome == "sumeru_forest":
				sp_mesh.top_radius = 1.15
				sp_mesh.bottom_radius = 0.45
				sp_mesh.height = 1.2
			_spawn_simple_multimesh(offtrack_root, "BiomeSpecialFlora", sp_mesh, sp_xfs, track._make_mat(sp_col, 0.35, 1.5), false)


static func _spawn_tree_batch(
	parent: Node3D,
	suffix: String,
	arch: String,
	trunks: Array[Transform3D],
	canopies: Array[Transform3D],
	colors: Array[Color],
	bark_mat: Material,
	foliage_mat: Material
) -> void:
	if trunks.is_empty():
		return
	_spawn_simple_multimesh(parent, "TreeTrunks_%s" % suffix, _get_mesh("trunk_%s" % arch), trunks, bark_mat)
	_spawn_colored_multimesh(parent, "TreeCanopies_%s" % suffix, _get_mesh("canopy_%s" % arch), canopies, colors, foliage_mat)


static func _spawn_simple_multimesh(parent: Node3D, node_name: String, mesh: Mesh, xfs: Array[Transform3D], mat: Material, cast_shadow_enabled: bool = true) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	var origins := PackedVector3Array()
	origins.resize(xfs.size())
	for i: int in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
		origins[i] = xfs[i].origin
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow_enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.set_meta("instance_origins", origins)
	parent.add_child(mmi)


static func _spawn_colored_multimesh(
	parent: Node3D,
	node_name: String,
	mesh: Mesh,
	xfs: Array[Transform3D],
	colors: Array[Color],
	mat: Material,
	cast_shadow_enabled: bool = true
) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	var origins := PackedVector3Array()
	origins.resize(xfs.size())
	for i: int in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_color(i, colors[i])
		origins[i] = xfs[i].origin
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow_enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.set_meta("instance_origins", origins)
	parent.add_child(mmi)


# ---------------------------------------------------------------------------
# Слой 3: Холмы и дюны среднего плана
# ---------------------------------------------------------------------------

static func _build_midground_hills(
	track: TrackBuilder,
	offtrack_root: Node3D,
	biome: String,
	ground_col: Color,
	wo: float,
	bounds: Dictionary,
	rng: RandomNumberGenerator
) -> void:
	var min_b: Vector2 = bounds["min"] - Vector2(260.0, 260.0)
	var max_b: Vector2 = bounds["max"] + Vector2(260.0, 260.0)
	var hill_xfs: Array[Transform3D] = []
	var hill_cols: Array[Color] = []

	var palette: Array[Color] = [
		ground_col.darkened(0.08),
		ground_col.lightened(0.10),
		ground_col.lerp(Color("#64748B"), 0.20),
	]
	if biome == "fontaine":
		palette = [Color("#334155"), Color("#3E5443"), Color("#475569")]
	elif biome == "natlan":
		palette = [Color("#5C2319"), Color("#7C2D12"), Color("#3F1D1B")]

	var target := 38
	var att := 0
	while hill_xfs.size() < target and att < target * 12:
		att += 1
		var rad := rng.randf_range(20.0, 48.0)
		var h_y := rng.randf_range(4.5, 16.5)
		if biome == "fontaine":
			h_y *= 0.65
		elif biome == "sumeru_desert" or biome == "liyue":
			h_y *= 1.25
		var wp := Vector3(rng.randf_range(min_b.x, max_b.x), -0.1, rng.randf_range(min_b.y, max_b.y))
		if _is_safe_offtrack(track, wp, rad + wo + 12.0):
			var bs := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(rad, h_y, rad * rng.randf_range(0.75, 1.3)))
			hill_xfs.append(Transform3D(bs, wp))
			hill_cols.append(palette[rng.randi() % palette.size()])

	if hill_xfs.is_empty():
		return
	var mat := TrackMaterialLibrary.get_rock_material(ground_col, true, true)
	mat.roughness = 0.94
	_spawn_colored_multimesh(offtrack_root, "MidgroundHills", _get_mesh("hill_mound"), hill_xfs, hill_cols, mat)


# ---------------------------------------------------------------------------
# Слой 4: Панорамное кольцо гор на 360°
# ---------------------------------------------------------------------------

static func _build_horizon_mountains(
	offtrack_root: Node3D,
	biome: String,
	ground_col: Color,
	center: Vector2,
	r_max: float,
	r_inner_override: float = -1.0
) -> void:
	var r_inner := r_inner_override if r_inner_override > 0.0 else (r_max + 64.0)
	var r_outer := (r_inner_override + 850.0) if r_inner_override > 0.0 else (r_max + 1080.0)
	var ang_segs := 96
	var rad_rings := 9

	var grid_verts: Array[Vector3] = []
	var grid_cols: Array[Color] = []

	var low_col := ground_col
	var mid_col := ground_col.lerp(Color("#64748B"), 0.55)
	var peak_col := Color("#E2E8F0")
	var base_peak_h := 135.0
	match biome:
		"mondstadt":
			mid_col = Color("#4B5E6B")
			peak_col = Color("#F1F5F9")
			base_peak_h = 145.0
		"liyue":
			low_col = Color("#7C5A34")
			mid_col = Color("#9A6E3A")
			peak_col = Color("#D4A359")
			base_peak_h = 175.0
		"inazuma":
			low_col = Color("#2D2144")
			mid_col = Color("#4C2B73")
			peak_col = Color("#A855F7")
			base_peak_h = 155.0
		"sumeru_forest":
			low_col = Color("#1B4D2B")
			mid_col = Color("#27683E")
			peak_col = Color("#6EE7B7")
			base_peak_h = 125.0
		"sumeru_desert":
			low_col = Color("#9A713E")
			mid_col = Color("#C28F4E")
			peak_col = Color("#FDE68A")
			base_peak_h = 120.0
		"fontaine":
			low_col = Color("#334155")
			mid_col = Color("#64748B")
			peak_col = Color("#BAE6FD")
			base_peak_h = 140.0
		"natlan":
			low_col = Color("#4A1E17")
			mid_col = Color("#7C2D12")
			peak_col = Color("#FB923C")
			base_peak_h = 165.0
		"nodkrai":
			low_col = Color("#283546")
			mid_col = Color("#475569")
			peak_col = Color("#BAE6FD")
			base_peak_h = 155.0
		"snezhnaya":
			low_col = Color("#94A3B8")
			mid_col = Color("#CBD5E1")
			peak_col = Color("#F8FAFC")
			base_peak_h = 185.0

	for ri: int in range(rad_rings + 1):
		var u := float(ri) / float(rad_rings)
		var r := lerpf(r_inner, r_outer, u * u * 0.45 + u * 0.55)
		var env_profile := sin(clampf(u, 0.0, 1.0) * PI)
		if ri == 0:
			env_profile = 0.0
		for ai: int in range(ang_segs + 1):
			var theta := (float(ai % ang_segs) / float(ang_segs)) * TAU
			var ridge := 0.5 + 0.35 * sin(theta * 5.0 + u * 4.2) + 0.25 * cos(theta * 11.0 - u * 6.0) + 0.20 * absf(sin(theta * 17.0 + 1.1))
			# Характерный пик на одной из сторон (Драконий хребет / вулкан / пики Ли Юэ)
			var hero_bump := maxf(0.0, cos(theta - 0.85))
			var h := (base_peak_h * ridge + hero_bump * hero_bump * 85.0) * env_profile - (0.5 if ri == 0 else 0.0)
			var wx := center.x + cos(theta) * r
			var wz := center.y + sin(theta) * r
			grid_verts.append(Vector3(wx, h, wz))
			var h_norm := clampf(h / (base_peak_h * 1.15), 0.0, 1.0)
			var vc := low_col.lerp(mid_col, clampf(h_norm * 1.6, 0.0, 1.0))
			if h_norm > 0.58:
				vc = vc.lerp(peak_col, clampf((h_norm - 0.58) / 0.42, 0.0, 1.0))
			grid_cols.append(vc)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stride := ang_segs + 1
	for ri: int in range(rad_rings):
		for ai: int in range(ang_segs):
			var i00 := ri * stride + ai
			var i10 := ri * stride + ai + 1
			var i01 := (ri + 1) * stride + ai
			var i11 := (ri + 1) * stride + ai + 1
			_push_col_tri(st, grid_verts[i00], grid_verts[i10], grid_verts[i11], grid_cols[i00], grid_cols[i10], grid_cols[i11])
			_push_col_tri(st, grid_verts[i00], grid_verts[i11], grid_verts[i01], grid_cols[i00], grid_cols[i11], grid_cols[i01])

	st.generate_normals()
	var m_inst := MeshInstance3D.new()
	m_inst.name = "HorizonMountains"
	m_inst.mesh = st.commit()
	var r_mat := TrackMaterialLibrary.get_rock_material(Color.WHITE, true, true)
	r_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m_inst.material_override = r_mat
	m_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m_inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	offtrack_root.add_child(m_inst)


static func _build_tyre_walls(
	track: TrackBuilder,
	offtrack_root: Node3D,
	wo: float,
	accent_col: Color,
	secondary_col: Color
) -> void:
	var track_len := maxf(track.get_track_length(), 200.0)
	var steps := clampi(int(round(track_len / 2.2)), 200, 900)
	var xfs: Array[Transform3D] = []
	var cols: Array[Color] = []
	for i: int in range(steps):
		var t := float(i) / float(steps)
		var c_info := track.get_signed_curvature_at(t)
		var curv := float(c_info.get("curvature", 0.0))
		if curv <= 0.14:
			continue
		var outer_s := -float(c_info.get("inner_side", 1.0))
		if absf(outer_s) < 0.1:
			outer_s = -1.0
		if outer_s > 0.0 and (t > 0.87 or t < 0.14):
			continue
		var xf := track.get_transform_at_progress(t)
		var base_p := xf.origin + xf.basis.x * ((wo + 1.55) * outer_s)
		if not _is_safe_offtrack(track, base_p, wo + 1.0):
			continue
		var stripe_col := accent_col if ((i / 3) % 2 == 0) else secondary_col
		for row: int in range(2):
			var p := base_p
			p.y = 0.24 + float(row) * 0.44
			xfs.append(Transform3D(xf.basis, p))
			cols.append(stripe_col if row == 1 else Color("#1E242B"))
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.42
	cyl.bottom_radius = 0.42
	cyl.height = 0.40
	cyl.radial_segments = 8
	mm.mesh = cyl
	mm.instance_count = xfs.size()
	for k: int in range(xfs.size()):
		mm.set_instance_transform(k, xfs[k])
		mm.set_instance_color(k, cols[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "TyreWalls"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.82
	mmi.material_override = mat
	offtrack_root.add_child(mmi)


static func _build_catch_fences(
	track: TrackBuilder,
	offtrack_root: Node3D,
	wo: float
) -> void:
	var track_len := maxf(track.get_track_length(), 200.0)
	var step_t := 8.0 / track_len
	var post_xfs: Array[Transform3D] = []
	var panel_xfs: Array[Transform3D] = []
	var spans: Array[Vector2] = [Vector2(0.86, 1.0), Vector2(0.0, 0.16)]
	for sp: Vector2 in spans:
		var t := sp.x
		while t < sp.y - step_t * 0.25:
			var t_next := minf(t + step_t, sp.y)
			var xf_a := track.get_transform_at_progress(fposmod(t, 1.0))
			var xf_b := track.get_transform_at_progress(fposmod(t_next, 1.0))
			var pa := xf_a.origin + xf_a.basis.x * (-(wo + 0.85))
			var pb := xf_b.origin + xf_b.basis.x * (-(wo + 0.85))
			pa.y = 0.0
			pb.y = 0.0
			if _is_safe_offtrack(track, pa, wo + 0.65) and _is_safe_offtrack(track, pb, wo + 0.65):
				var seg_vec := pb - pa
				var seg_len := seg_vec.length()
				if seg_len > 1.5:
					post_xfs.append(Transform3D(Basis.IDENTITY, pa + Vector3(0.0, 2.55, 0.0)))
					var fwd := seg_vec / seg_len
					var up := Vector3.UP
					var right := up.cross(fwd).normalized()
					var panel_basis := Basis(right, up, fwd).scaled(Vector3(1.0, 1.0, seg_len))
					panel_xfs.append(Transform3D(panel_basis, (pa + pb) * 0.5 + Vector3(0.0, 2.75, 0.0)))
			t = t_next
	if post_xfs.is_empty():
		return

	var post_mm := MultiMesh.new()
	post_mm.transform_format = MultiMesh.TRANSFORM_3D
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.12, 3.1, 0.12)
	post_mm.mesh = post_mesh
	post_mm.instance_count = post_xfs.size()
	for k: int in range(post_xfs.size()):
		post_mm.set_instance_transform(k, post_xfs[k])
	var post_mmi := MultiMeshInstance3D.new()
	post_mmi.name = "CatchFencePosts"
	post_mmi.multimesh = post_mm
	post_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	post_mmi.material_override = track._make_mat(Color("#94A3B8"), 0.52)
	offtrack_root.add_child(post_mmi)

	var panel_mm := MultiMesh.new()
	panel_mm.transform_format = MultiMesh.TRANSFORM_3D
	var panel_mesh := BoxMesh.new()
	panel_mesh.size = Vector3(0.04, 2.6, 1.0)
	panel_mm.mesh = panel_mesh
	panel_mm.instance_count = panel_xfs.size()
	for k: int in range(panel_xfs.size()):
		panel_mm.set_instance_transform(k, panel_xfs[k])
	var panel_mmi := MultiMeshInstance3D.new()
	panel_mmi.name = "CatchFencePanels"
	panel_mmi.multimesh = panel_mm
	panel_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	panel_mmi.material_override = TrackMaterialLibrary.get_catch_fence_material()
	offtrack_root.add_child(panel_mmi)


static func _push_col_tri(
	st: SurfaceTool,
	v0: Vector3,
	v1: Vector3,
	v2: Vector3,
	c0: Color,
	c1: Color,
	c2: Color
) -> void:
	st.set_color(c0)
	st.add_vertex(v0)
	st.set_color(c1)
	st.add_vertex(v1)
	st.set_color(c2)
	st.add_vertex(v2)


# ---------------------------------------------------------------------------
# Слой 5: Водные / лавовые бассейны за пределами кольца трассы
# ---------------------------------------------------------------------------

static func _build_biome_water(offtrack_root: Node3D, biome: String, center: Vector2, r_max: float) -> void:
	if not (biome in ["mondstadt", "liyue", "inazuma", "fontaine", "nodkrai", "natlan"]):
		return
	var water_mat := TrackMaterialLibrary.get_water_material(biome)
	var size_m := 520.0
	var offset_r := r_max + 395.0 # ближайшее ребро >= r_max + 27 м от центра, трасса строго внутри r_max
	var angles: Array[float] = [-2.25]
	if biome == "inazuma" or biome == "fontaine" or biome == "natlan":
		angles = [-2.25, 0.95]

	for idx: int in range(angles.size()):
		var ang := angles[idx]
		var w_inst := MeshInstance3D.new()
		w_inst.name = "BiomeWater_%d" % idx
		var pl := PlaneMesh.new()
		pl.size = Vector2(size_m, size_m)
		w_inst.mesh = pl
		w_inst.position = Vector3(center.x + cos(ang) * offset_r, -0.025, center.y + sin(ang) * offset_r)
		w_inst.rotation_degrees = Vector3(0.0, rad_to_deg(-ang), 0.0)
		w_inst.material_override = water_mat
		w_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		offtrack_root.add_child(w_inst)


# ---------------------------------------------------------------------------
# Слой 6: Объёмные 3D-облака, звёзды и северное сияние
# ---------------------------------------------------------------------------

static func _build_sky_features(
	offtrack_root: Node3D,
	biome: String,
	cfg: Dictionary,
	center: Vector2,
	rng: RandomNumberGenerator,
	spawn_clouds: bool = true
) -> void:
	var sky_hor := Color.from_string(str(cfg.get("sky_horizon", "#BAE6FD")), Color("#BAE6FD"))
	var tod := str(cfg.get("time_of_day", "day"))
	if spawn_clouds:
		var cloud_col := Color(0.97, 0.98, 1.0, 0.88)
		var cloud_emit := 0.25
		match tod:
			"sunset":
				cloud_col = Color("#FED7AA").lerp(sky_hor, 0.45)
				cloud_emit = 0.45
			"dusk", "dawn":
				cloud_col = sky_hor.lightened(0.25)
				cloud_emit = 0.35
			"night":
				cloud_col = Color("#334155")
				cloud_emit = 0.15

		var cloud_xfs: Array[Transform3D] = []
		for _i: int in range(52):
			var ang := rng.randf_range(0.0, TAU)
			var rad := rng.randf_range(340.0, 1400.0)
			var cy := rng.randf_range(280.0, 365.0)
			var pos := Vector3(center.x + cos(ang) * rad, cy, center.y + sin(ang) * rad)
			var sc_xz := rng.randf_range(26.0, 56.0)
			var sc_y := rng.randf_range(10.0, 20.0)
			var bs := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc_xz, sc_y, sc_xz * 0.72))
			cloud_xfs.append(Transform3D(bs, pos))

		var cloud_mat := StandardMaterial3D.new()
		cloud_mat.albedo_color = Color(cloud_col.r, cloud_col.g, cloud_col.b, 0.86)
		cloud_mat.emission_enabled = true
		cloud_mat.emission = cloud_col
		cloud_mat.emission_energy_multiplier = cloud_emit
		cloud_mat.roughness = 0.95
		cloud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_spawn_simple_multimesh(offtrack_root, "CloudLayer", _get_mesh("cloud_cluster"), cloud_xfs, cloud_mat, false)

	var sky_root := Node3D.new()
	sky_root.name = "SkyCelestial"
	offtrack_root.add_child(sky_root)

	# Северное сияние в Нод-Крае и Снежной
	if biome in ["nodkrai", "snezhnaya"]:
		var aur_cols: Array[Color] = [Color(0.18, 0.96, 0.76, 0.34), Color(0.22, 0.74, 0.98, 0.28), Color(0.68, 0.42, 0.98, 0.24)]
		for idx: int in range(3):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var base_r := 920.0 + float(idx) * 140.0
			var base_y := 260.0 + float(idx) * 28.0
			var segs := 28
			for s: int in range(segs):
				var u0 := float(s) / float(segs)
				var u1 := float(s + 1) / float(segs)
				var a0 := -1.1 + u0 * 2.4 + float(idx) * 0.35
				var a1 := -1.1 + u1 * 2.4 + float(idx) * 0.35
				var r0 := base_r + sin(u0 * TAU * 1.5) * 85.0
				var r1 := base_r + sin(u1 * TAU * 1.5) * 85.0
				var h_band := 95.0 + cos(u0 * TAU) * 22.0
				var p0 := Vector3(center.x + cos(a0) * r0, base_y, center.y + sin(a0) * r0)
				var p1 := Vector3(center.x + cos(a1) * r1, base_y, center.y + sin(a1) * r1)
				var p2 := p1 + Vector3(0.0, h_band, 0.0)
				var p3 := p0 + Vector3(0.0, h_band, 0.0)
				st.add_vertex(p0)
				st.add_vertex(p1)
				st.add_vertex(p2)
				st.add_vertex(p0)
				st.add_vertex(p2)
				st.add_vertex(p3)
			st.generate_normals()
			var a_inst := MeshInstance3D.new()
			a_inst.name = "AuroraRibbon_%d" % idx
			a_inst.mesh = st.commit()
			var a_mat := StandardMaterial3D.new()
			var ac := aur_cols[idx]
			a_mat.albedo_color = ac
			a_mat.emission_enabled = true
			a_mat.emission = Color(ac.r, ac.g, ac.b)
			a_mat.emission_energy_multiplier = 2.0
			a_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			a_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			a_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			a_inst.material_override = a_mat
			a_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sky_root.add_child(a_inst)

	# Ночное небо: звёзды и луна для ночных / сумеречных трасс
	if biome == "inazuma":
		var bolt_mat := StandardMaterial3D.new()
		bolt_mat.albedo_color = Color("#E9D5FF")
		bolt_mat.emission_enabled = true
		bolt_mat.emission = Color("#A855F7")
		bolt_mat.emission_energy_multiplier = 3.2
		bolt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for bi: int in range(3):
			var ba := -0.75 + float(bi) * 0.95
			var br := 1050.0 + float(bi) * 90.0
			var base_p := Vector3(center.x + cos(ba) * br, 210.0, center.y + sin(ba) * br)
			var bolt := Node3D.new()
			bolt.name = "ElectroBolt_%d" % bi
			bolt.position = base_p
			var prev_p := Vector3(0.0, 290.0, 0.0)
			for si: int in range(6):
				var next_p := Vector3(
					rng.randf_range(-28.0, 28.0),
					290.0 - float(si + 1) * 48.0,
					rng.randf_range(-18.0, 18.0)
				)
				var mid := (prev_p + next_p) * 0.5
				var seg_v := next_p - prev_p
				var seg_m := MeshInstance3D.new()
				var box := BoxMesh.new()
				box.size = Vector3(4.2 - float(si) * 0.4, seg_v.length(), 4.2 - float(si) * 0.4)
				seg_m.mesh = box
				seg_m.position = mid
				var dir_n := seg_v.normalized()
				var up_ref := Vector3.RIGHT if absf(dir_n.dot(Vector3.UP)) > 0.95 else Vector3.UP
				seg_m.basis = Basis.looking_at(dir_n, up_ref) * Basis(Vector3.RIGHT, PI * 0.5)
				seg_m.material_override = bolt_mat
				seg_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				bolt.add_child(seg_m)
				prev_p = next_p
			sky_root.add_child(bolt)

	if tod in ["night", "dusk"]:
		var moon := MeshInstance3D.new()
		moon.name = "SkyMoon"
		var smesh := SphereMesh.new()
		smesh.radius = 42.0
		smesh.height = 84.0
		moon.mesh = smesh
		moon.position = Vector3(center.x - 950.0, 460.0, center.y - 820.0)
		var m_mat := StandardMaterial3D.new()
		m_mat.albedo_color = Color("#FEF9C3") if biome == "sumeru_desert" else Color("#E9D5FF")
		m_mat.emission_enabled = true
		m_mat.emission = m_mat.albedo_color
		m_mat.emission_energy_multiplier = 1.6
		m_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		moon.material_override = m_mat
		moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sky_root.add_child(moon)

		var star_xfs: Array[Transform3D] = []
		for _st: int in range(90):
			var sa := rng.randf_range(0.0, TAU)
			var sr := rng.randf_range(1150.0, 1550.0)
			var sy := rng.randf_range(290.0, 620.0)
			star_xfs.append(Transform3D(Basis.IDENTITY, Vector3(center.x + cos(sa) * sr, sy, center.y + sin(sa) * sr)))
		var star_box := BoxMesh.new()
		star_box.size = Vector3(2.8, 2.8, 2.8)
		var star_mat := StandardMaterial3D.new()
		star_mat.albedo_color = Color("#F8FAFC")
		star_mat.emission_enabled = true
		star_mat.emission = Color("#E0F2FE")
		star_mat.emission_energy_multiplier = 2.2
		star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_spawn_simple_multimesh(sky_root, "StarField", star_box, star_xfs, star_mat, false)


# ---------------------------------------------------------------------------
# Скульптурные прототипы ArrayMesh (кэшируемые)
# ---------------------------------------------------------------------------

static func _get_mesh(key: String) -> ArrayMesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh

	var ext_path := "res://assets/3d/props/%s.glb" % key
	if ResourceLoader.exists(ext_path):
		var ext_scene: Variant = load(ext_path)
		if ext_scene is PackedScene:
			var ext_inst := (ext_scene as PackedScene).instantiate()
			var ext_mesh: Mesh = _extract_first_mesh(ext_inst)
			if ext_inst != null:
				ext_inst.free()
			if ext_mesh is ArrayMesh:
				_mesh_cache[key] = ext_mesh
				return ext_mesh as ArrayMesh

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	match key:
		"trunk_broadleaf", "trunk_jungle":
			var h := 6.4 if key == "trunk_jungle" else 3.8
			var r_bot := 0.72 if key == "trunk_jungle" else 0.45
			var r_top := 0.34 if key == "trunk_jungle" else 0.22
			_append_frustum(st, Vector3(0.0, h * 0.5, 0.0), r_top, r_bot, h, 8, Basis.IDENTITY)
			# Ветки
			for bi: int in range(3):
				var ang := float(bi) * TAU / 3.0
				var b_basis := Basis(Vector3.UP, ang) * Basis(Vector3.FORWARD, 0.55)
				_append_frustum(st, Vector3(cos(ang) * 0.65, h * 0.85, -sin(ang) * 0.65), 0.08, 0.18, 2.0, 6, b_basis)
		"canopy_broadleaf", "canopy_jungle":
			var base_y := 7.6 if key == "canopy_jungle" else 4.6
			var rad := 3.4 if key == "canopy_jungle" else 2.2
			_append_lobe(st, Vector3(0.0, base_y + 0.6, 0.0), Vector3(rad, rad * 0.72, rad), 10, 6)
			_append_lobe(st, Vector3(rad * 0.55, base_y - 0.1, rad * 0.2), Vector3(rad * 0.68, rad * 0.55, rad * 0.68), 8, 5)
			_append_lobe(st, Vector3(-rad * 0.52, base_y, -rad * 0.28), Vector3(rad * 0.72, rad * 0.58, rad * 0.70), 8, 5)
			_append_lobe(st, Vector3(0.15, base_y - 0.15, -rad * 0.58), Vector3(rad * 0.65, rad * 0.50, rad * 0.65), 8, 5)
		"trunk_sakura":
			var lean := Basis(Vector3.FORWARD, 0.18)
			_append_frustum(st, Vector3(-0.28, 1.9, 0.0), 0.24, 0.48, 3.8, 8, lean)
			_append_frustum(st, Vector3(0.45, 3.3, 0.25), 0.10, 0.22, 2.2, 6, Basis(Vector3.FORWARD, -0.58))
			_append_frustum(st, Vector3(-0.95, 3.4, -0.35), 0.10, 0.20, 2.0, 6, Basis(Vector3.FORWARD, 0.62))
		"canopy_sakura":
			_append_lobe(st, Vector3(0.0, 4.7, 0.0), Vector3(2.9, 1.35, 2.8), 10, 5)
			_append_lobe(st, Vector3(1.5, 4.2, 0.5), Vector3(1.9, 1.05, 1.8), 8, 5)
			_append_lobe(st, Vector3(-1.4, 4.3, -0.4), Vector3(2.0, 1.1, 1.9), 8, 5)
			_append_lobe(st, Vector3(0.2, 5.4, -0.3), Vector3(1.8, 0.95, 1.7), 8, 4)
		"trunk_pine":
			_append_frustum(st, Vector3(0.0, 1.6, 0.0), 0.18, 0.34, 3.2, 7, Basis.IDENTITY)
		"canopy_pine":
			_append_frustum(st, Vector3(0.0, 3.0, 0.0), 0.85, 2.3, 2.4, 7, Basis.IDENTITY)
			_append_frustum(st, Vector3(0.0, 4.6, 0.0), 0.55, 1.85, 2.2, 7, Basis.IDENTITY)
			_append_frustum(st, Vector3(0.0, 6.1, 0.0), 0.25, 1.35, 2.0, 7, Basis.IDENTITY)
			_append_frustum(st, Vector3(0.0, 7.5, 0.0), 0.04, 0.78, 1.6, 7, Basis.IDENTITY)
		"trunk_palm":
			_append_frustum(st, Vector3(0.0, 1.4, 0.0), 0.30, 0.40, 2.8, 7, Basis(Vector3.FORWARD, -0.08))
			_append_frustum(st, Vector3(0.25, 3.9, 0.0), 0.22, 0.30, 2.6, 7, Basis(Vector3.FORWARD, -0.18))
			_append_frustum(st, Vector3(0.65, 5.8, 0.0), 0.16, 0.22, 1.8, 7, Basis(Vector3.FORWARD, -0.10))
		"canopy_palm":
			var crown_c := Vector3(0.75, 6.6, 0.0)
			for fi: int in range(6):
				var ang := float(fi) * TAU / 6.0
				var dir := Vector3(cos(ang), 0.0, sin(ang))
				var perp := Vector3(-sin(ang), 0.0, cos(ang))
				var p0 := crown_c
				var p1 := crown_c + dir * 1.4 + Vector3(0.0, 0.55, 0.0)
				var p2 := crown_c + dir * 2.8 - Vector3(0.0, 0.45, 0.0)
				_append_frond_quad(st, p0 - perp * 0.22, p0 + perp * 0.22, p1 + perp * 0.55, p1 - perp * 0.55)
				_append_frond_quad(st, p1 - perp * 0.55, p1 + perp * 0.55, p2 + perp * 0.18, p2 - perp * 0.18)
		"bush_cluster":
			_append_lobe(st, Vector3(0.0, 0.58, 0.0), Vector3(1.1, 0.72, 1.05), 8, 4)
			_append_lobe(st, Vector3(0.65, 0.45, 0.35), Vector3(0.75, 0.55, 0.75), 7, 4)
			_append_lobe(st, Vector3(-0.55, 0.42, -0.30), Vector3(0.80, 0.52, 0.78), 7, 4)
		"boulder_rock":
			_append_lobe(st, Vector3(0.0, 0.45, 0.0), Vector3(1.0, 0.78, 0.92), 6, 4, true)
		"hill_mound":
			_append_hill_dome(st, 16, 6)
		"cloud_cluster":
			_append_lobe(st, Vector3(0.0, 0.0, 0.0), Vector3(1.0, 0.52, 0.78), 10, 5)
			_append_lobe(st, Vector3(0.72, -0.08, 0.12), Vector3(0.70, 0.40, 0.60), 8, 4)
			_append_lobe(st, Vector3(-0.68, -0.10, -0.10), Vector3(0.74, 0.42, 0.62), 8, 4)
			_append_lobe(st, Vector3(0.10, 0.24, -0.12), Vector3(0.62, 0.44, 0.55), 8, 4)

	st.generate_normals()
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


static func _append_frustum(
	st: SurfaceTool,
	center: Vector3,
	r_top: float,
	r_bot: float,
	h: float,
	segs: int,
	xform: Basis
) -> void:
	var half_h := h * 0.5
	for i: int in range(segs):
		var a0 := (float(i) / float(segs)) * TAU
		var a1 := (float(i + 1) / float(segs)) * TAU
		var b0 := center + xform * Vector3(cos(a0) * r_bot, -half_h, sin(a0) * r_bot)
		var b1 := center + xform * Vector3(cos(a1) * r_bot, -half_h, sin(a1) * r_bot)
		var t1 := center + xform * Vector3(cos(a1) * r_top, half_h, sin(a1) * r_top)
		var t0 := center + xform * Vector3(cos(a0) * r_top, half_h, sin(a0) * r_top)
		_push_uv_quad(st, b0, b1, t1, t0, Vector2(float(i) / float(segs), 0.0), Vector2(float(i + 1) / float(segs), 1.0))


static func _append_lobe(
	st: SurfaceTool,
	center: Vector3,
	scale_v: Vector3,
	segs: int,
	rings: int,
	craggy: bool = false
) -> void:
	for ri: int in range(rings):
		var phi0 := (float(ri) / float(rings)) * PI
		var phi1 := (float(ri + 1) / float(rings)) * PI
		for si: int in range(segs):
			var th0 := (float(si) / float(segs)) * TAU
			var th1 := (float(si + 1) / float(segs)) * TAU
			var p00 := _lobe_pt(center, scale_v, phi0, th0, craggy)
			var p10 := _lobe_pt(center, scale_v, phi0, th1, craggy)
			var p11 := _lobe_pt(center, scale_v, phi1, th1, craggy)
			var p01 := _lobe_pt(center, scale_v, phi1, th0, craggy)
			_push_uv_quad(st, p00, p10, p11, p01, Vector2(float(si) / float(segs), float(ri) / float(rings)), Vector2(float(si + 1) / float(segs), float(ri + 1) / float(rings)))


static func _lobe_pt(center: Vector3, scale_v: Vector3, phi: float, theta: float, craggy: bool) -> Vector3:
	var sp := sin(phi)
	var disp := 1.0
	if craggy:
		disp = 0.82 + 0.28 * sin(theta * 3.0 + phi * 2.0) * cos(theta * 2.0 - phi)
	var v := Vector3(sp * cos(theta) * scale_v.x, cos(phi) * scale_v.y, sp * sin(theta) * scale_v.z) * disp
	return center + v


static func _append_frond_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
	_push_uv_quad(st, p0, p1, p2, p3, Vector2.ZERO, Vector2.ONE)
	_push_uv_quad(st, p3, p2, p1, p0, Vector2.ZERO, Vector2.ONE)


static func _append_hill_dome(st: SurfaceTool, segs: int, rings: int) -> void:
	for ri: int in range(rings):
		var u0 := float(ri) / float(rings)
		var u1 := float(ri + 1) / float(rings)
		var y0 := -0.08 + pow(cos(u0 * PI * 0.5), 1.35) * 1.08
		var y1 := -0.08 + pow(cos(u1 * PI * 0.5), 1.35) * 1.08
		var r0 := u0
		var r1 := u1
		for si: int in range(segs):
			var th0 := (float(si) / float(segs)) * TAU
			var th1 := (float(si + 1) / float(segs)) * TAU
			var d0 := 1.0 + 0.12 * sin(th0 * 3.0)
			var d1 := 1.0 + 0.12 * sin(th1 * 3.0)
			var p00 := Vector3(cos(th0) * r0 * d0, y0, sin(th0) * r0 * d0)
			var p10 := Vector3(cos(th1) * r0 * d1, y0, sin(th1) * r0 * d1)
			var p11 := Vector3(cos(th1) * r1 * d1, y1, sin(th1) * r1 * d1)
			var p01 := Vector3(cos(th0) * r1 * d0, y1, sin(th0) * r1 * d0)
			_push_uv_quad(st, p00, p10, p11, p01, Vector2(u0, float(si) / float(segs)), Vector2(u1, float(si + 1) / float(segs)))


static func _push_uv_quad(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	uv_min: Vector2,
	uv_max: Vector2
) -> void:
	st.set_uv(Vector2(uv_min.x, uv_min.y))
	st.add_vertex(p0)
	st.set_uv(Vector2(uv_max.x, uv_min.y))
	st.add_vertex(p1)
	st.set_uv(Vector2(uv_max.x, uv_max.y))
	st.add_vertex(p2)

	st.set_uv(Vector2(uv_min.x, uv_min.y))
	st.add_vertex(p0)
	st.set_uv(Vector2(uv_max.x, uv_max.y))
	st.add_vertex(p2)
	st.set_uv(Vector2(uv_min.x, uv_max.y))
	st.add_vertex(p3)


static func _extract_first_mesh(node: Node) -> Mesh:
	if node == null:
		return null
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return (node as MeshInstance3D).mesh
	for ch: Node in node.get_children():
		var m := _extract_first_mesh(ch)
		if m != null:
			return m
	return null
