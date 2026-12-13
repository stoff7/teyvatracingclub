@tool
class_name TrackBuilder
extends Node3D
## Параметрический @tool-генератор 3D-трассы по JSON-конфигу и замкнутому Path3D.

@export var track_id: String = "mondstadt"
@export var rebuild_now: bool = false:
	set(value):
		if value:
			build_from_track_id(track_id)

const PIT_INNER_X: float = 10.35
const PIT_FAST_LANE_X: float = 13.2
const PIT_DIVIDER_X: float = 16.0
const PIT_BOX_X: float = 19.2
const PIT_OUTER_X: float = 23.6

var track_config: Dictionary = {}
var path_node: Path3D
var drs_zones: Array = []
var sector_splits: Array = [0.33, 0.66]
var pit_lane_range: Array = [0.89, 0.07]
var _track_width: float = 16.0
var _wall_offset: float = 11.5
var _baked_length: float = 1.0
var _generated_root: Node3D
var _road_mat: StandardMaterial3D
var _pit_lane_mat: StandardMaterial3D
var _base_asphalt_color: Color = Color(0.15, 0.16, 0.19)
var curve_only_mode: bool = false
var _start_light_mats: Array[StandardMaterial3D] = []
var _team_pit_spots: Dictionary = {}


func _ready() -> void:
	if _generated_root == null:
		build_from_track_id(track_id, curve_only_mode)


func build_from_track_id(id: String, curve_only: bool = false) -> void:
	track_id = id
	curve_only_mode = curve_only
	var path := "res://data/tracks/%s.json" % track_id
	if not FileAccess.file_exists(path):
		push_warning("Track JSON not found: %s" % path)
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		return
	track_config = parsed
	_track_width = float(track_config.get("track_width", 16.0))
	_wall_offset = float(track_config.get("wall_offset", 11.5))
	drs_zones = track_config.get("drs_zones", [])
	sector_splits = track_config.get("sector_splits", [0.33, 0.66])
	pit_lane_range = track_config.get("pit_lane_range", [0.89, 0.07])

	_clear_generated()
	_build_curve()
	if curve_only:
		return
	_build_ground()
	_build_road_curbs_and_barriers()
	_build_start_gantry()
	_build_scenery_props()


func _clear_generated() -> void:
	if _generated_root != null and is_instance_valid(_generated_root):
		_generated_root.queue_free()
	var old := get_node_or_null("GeneratedTrack")
	if old != null:
		remove_child(old)
		old.queue_free()
	_generated_root = Node3D.new()
	_generated_root.name = "GeneratedTrack"
	add_child(_generated_root)

	if path_node != null and is_instance_valid(path_node):
		remove_child(path_node)
		path_node.queue_free()
	var old_path := get_node_or_null("TrackPath")
	if old_path != null:
		remove_child(old_path)
		old_path.queue_free()
	path_node = Path3D.new()
	path_node.name = "TrackPath"
	add_child(path_node)


func _build_curve() -> void:
	var raw_points: Array = track_config.get("points", [])
	var pts: Array[Vector3] = []
	for p: Variant in raw_points:
		if p is Array and (p as Array).size() >= 3:
			var arr: Array = p
			pts.append(Vector3(float(arr[0]), float(arr[1]), float(arr[2])))

	var curve := Curve3D.new()
	curve.bake_interval = 2.5
	var n := pts.size()
	if n >= 3:
		for i: int in range(n):
			var prev_p := pts[(i - 1 + n) % n]
			var curr_p := pts[i]
			var next_p := pts[(i + 1) % n]
			var tangent := (next_p - prev_p).normalized()
			var dist_prev := curr_p.distance_to(prev_p)
			var dist_next := curr_p.distance_to(next_p)
			var in_handle := -tangent * (dist_prev * 0.25)
			var out_handle := tangent * (dist_next * 0.25)
			curve.add_point(curr_p, in_handle, out_handle)
		curve.closed = true
	path_node.curve = curve
	_baked_length = maxf(1.0, curve.get_baked_length())


func _build_ground() -> void:
	var ground_body := StaticBody3D.new()
	ground_body.name = "Ground"
	var col := CollisionShape3D.new()
	var plane_shape := WorldBoundaryShape3D.new()
	col.shape = plane_shape
	ground_body.add_child(col)

	var center_x := 180.0
	var center_z := 0.0
	if path_node != null and path_node.curve != null and path_node.curve.point_count >= 3:
		var min_x := 1e9
		var max_x := -1e9
		var min_z := 1e9
		var max_z := -1e9
		for i: int in range(48):
			var p := path_node.curve.sample_baked((float(i) / 48.0) * _baked_length, false)
			min_x = minf(min_x, p.x)
			max_x = maxf(max_x, p.x)
			min_z = minf(min_z, p.z)
			max_z = maxf(max_z, p.z)
		center_x = (min_x + max_x) * 0.5
		center_z = (min_z + max_z) * 0.5

	var mesh_inst := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(3600.0, 3600.0)
	mesh_inst.mesh = plane
	mesh_inst.position = Vector3(center_x, -0.05, center_z)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.from_string(str(track_config.get("ground_color", "#3F6212")), Color(0.25, 0.38, 0.07))
	mat.roughness = float(track_config.get("ground_roughness", 0.95))
	mesh_inst.material_override = mat
	ground_body.add_child(mesh_inst)
	_generated_root.add_child(ground_body)


func _build_road_curbs_and_barriers() -> void:
	var curve := path_node.curve
	if curve == null or curve.point_count < 3:
		return

	var step_m := 6.0
	var count := maxi(24, int(round(_baked_length / step_m)))
	var half_road := _track_width * 0.5
	var curb_w := 1.4
	var wall_w := 0.7
	var wall_h := 1.4

	var st_road := SurfaceTool.new()
	st_road.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_curb_a := SurfaceTool.new()
	st_curb_a.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_curb_b := SurfaceTool.new()
	st_curb_b.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_drs := SurfaceTool.new()
	st_drs.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_wall := SurfaceTool.new()
	st_wall.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_pit_road := SurfaceTool.new()
	st_pit_road.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_pit_divider := SurfaceTool.new()
	st_pit_divider.begin(Mesh.PRIMITIVE_TRIANGLES)

	var collider_body := StaticBody3D.new()
	collider_body.name = "BarrierColliders"
	_generated_root.add_child(collider_body)

	var samples: Array[Dictionary] = []
	for i: int in range(count):
		var t := float(i) / float(count)
		var pos := curve.sample_baked(t * _baked_length, false)
		var pos_next := curve.sample_baked(fposmod((t + 1.0 / float(count)) * _baked_length, _baked_length), false)
		var fwd := (pos_next - pos).normalized()
		if fwd.length_squared() < 0.001:
			fwd = Vector3(0, 0, -1)
		var right := fwd.cross(Vector3.UP).normalized()
		samples.append({"t": t, "pos": pos, "fwd": fwd, "right": right})

	for i: int in range(count):
		var a: Dictionary = samples[i]
		var b: Dictionary = samples[(i + 1) % count]
		var pa: Vector3 = a["pos"]
		var pb: Vector3 = b["pos"]
		var ra: Vector3 = a["right"]
		var rb: Vector3 = b["right"]
		var ta: float = a["t"]

		# Асфальт
		_add_quad(
			st_road,
			pa - ra * half_road + Vector3(0, 0.02, 0),
			pa + ra * half_road + Vector3(0, 0.02, 0),
			pb + rb * half_road + Vector3(0, 0.02, 0),
			pb - rb * half_road + Vector3(0, 0.02, 0),
			Vector3.UP
		)

		# Полоса DRS на полотне
		if is_in_drs_zone(ta):
			_add_quad(
				st_drs,
				pa - ra * (half_road * 0.55) + Vector3(0, 0.035, 0),
				pa - ra * (half_road * 0.45) + Vector3(0, 0.035, 0),
				pb - rb * (half_road * 0.45) + Vector3(0, 0.035, 0),
				pb - rb * (half_road * 0.55) + Vector3(0, 0.035, 0),
				Vector3.UP
			)
			_add_quad(
				st_drs,
				pa + ra * (half_road * 0.45) + Vector3(0, 0.035, 0),
				pa + ra * (half_road * 0.55) + Vector3(0, 0.035, 0),
				pb + rb * (half_road * 0.55) + Vector3(0, 0.035, 0),
				pb + rb * (half_road * 0.45) + Vector3(0, 0.035, 0),
				Vector3.UP
			)

		# Поребрики (чередуем цвета; правый пропускаем на участке въезда/выезда пит-лейна)
		var curb_st := st_curb_a if (i % 2 == 0) else st_curb_b
		var in_pit_span := _in_wrapped_range(ta, 0.905, 0.110)
		var in_pit_wall_span := _in_wrapped_range(ta, 0.940, 0.080)

		# Левый поребрик
		_add_quad(
			curb_st,
			pa - ra * (half_road + curb_w) + Vector3(0, 0.03, 0),
			pa - ra * half_road + Vector3(0, 0.03, 0),
			pb - rb * half_road + Vector3(0, 0.03, 0),
			pb - rb * (half_road + curb_w) + Vector3(0, 0.03, 0),
			Vector3.UP
		)
		# Правый поребрик (только вне пит-лейна)
		if not in_pit_span:
			_add_quad(
				curb_st,
				pa + ra * half_road + Vector3(0, 0.03, 0),
				pa + ra * (half_road + curb_w) + Vector3(0, 0.03, 0),
				pb + rb * (half_road + curb_w) + Vector3(0, 0.03, 0),
				pb + rb * half_road + Vector3(0, 0.03, 0),
				Vector3.UP
			)

		# Полотно пит-лейна и пит-уолл справа на [0.905, 0.110]
		if in_pit_span:
			var pit_in_a := _pit_inner_x(ta, half_road)
			var pit_in_b := _pit_inner_x(fposmod(ta + 1.0 / float(count), 1.0), half_road)
			var pit_out_a := _pit_outer_x(ta)
			var pit_out_b := _pit_outer_x(fposmod(ta + 1.0 / float(count), 1.0))
			_add_quad(
				st_pit_road,
				pa + ra * pit_in_a + Vector3(0, 0.018, 0),
				pa + ra * pit_out_a + Vector3(0, 0.018, 0),
				pb + rb * pit_out_b + Vector3(0, 0.018, 0),
				pb + rb * pit_in_b + Vector3(0, 0.018, 0),
				Vector3.UP
			)
			# Пит-уолл между основной трассой и пит-лейном
			if in_pit_wall_span:
				_add_barrier_segment(st_wall, collider_body, pa, pb, ra, rb, 9.6, 0.75, 1.1, 1.0)
				# Разделительная линия между Fast Lane (слева) и Working Lane боксов (справа)
				_add_quad(
					st_pit_divider,
					pa + ra * (PIT_DIVIDER_X - 0.15) + Vector3(0, 0.025, 0),
					pa + ra * (PIT_DIVIDER_X + 0.15) + Vector3(0, 0.025, 0),
					pb + rb * (PIT_DIVIDER_X + 0.15) + Vector3(0, 0.025, 0),
					pb + rb * (PIT_DIVIDER_X - 0.15) + Vector3(0, 0.025, 0),
					Vector3.UP
				)

		# Отбойники слева и справа (справа на участке пит-лейна уходит наружу к PIT_OUTER_X)
		for side: float in [-1.0, 1.0]:
			var off_a := _wall_offset
			var off_b := _wall_offset
			if side > 0.0 and in_pit_span:
				off_a = _pit_outer_x(ta)
				off_b = _pit_outer_x(fposmod(ta + 1.0 / float(count), 1.0))
			_add_barrier_segment_tapered(st_wall, collider_body, pa, pb, ra, rb, off_a, off_b, wall_w, wall_h, side)

	_base_asphalt_color = Color.from_string(str(track_config.get("asphalt_color", "#262930")), Color(0.15, 0.16, 0.19))
	_road_mat = _finalize_mesh(st_road, "RoadMesh", _base_asphalt_color, 0.85)
	_pit_lane_mat = _finalize_mesh(st_pit_road, "PitLaneRoadMesh", _base_asphalt_color.darkened(0.08), 0.82)
	_finalize_mesh(st_pit_divider, "PitDividerMesh", Color(0.95, 0.85, 0.35), 0.55)
	_finalize_mesh(st_curb_a, "CurbPrimaryMesh", Color.from_string(str(track_config.get("curb_primary", "#DC2626")), Color.RED), 0.7)
	_finalize_mesh(st_curb_b, "CurbSecondaryMesh", Color.from_string(str(track_config.get("curb_secondary", "#F8FAFC")), Color.WHITE), 0.7)
	_finalize_mesh(st_drs, "DRSLinesMesh", Color(0.13, 0.85, 0.45), 0.5)
	_finalize_mesh(st_wall, "BarrierMesh", Color.from_string(str(track_config.get("wall_color", "#CBD5E1")), Color.LIGHT_GRAY), 0.5)
	_build_pit_garages()


func _add_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, norm: Vector3) -> void:
	st.set_normal(norm)
	st.add_vertex(p0)
	st.set_normal(norm)
	st.add_vertex(p1)
	st.set_normal(norm)
	st.add_vertex(p2)

	st.set_normal(norm)
	st.add_vertex(p0)
	st.set_normal(norm)
	st.add_vertex(p2)
	st.set_normal(norm)
	st.add_vertex(p3)


func _finalize_mesh(st: SurfaceTool, node_name: String, color: Color, roughness: float) -> StandardMaterial3D:
	var mesh := st.commit()
	var inst := MeshInstance3D.new()
	inst.name = node_name
	inst.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	inst.material_override = mat
	_generated_root.add_child(inst)
	return mat


func _pit_inner_x(t: float, half_road: float) -> float:
	if _in_wrapped_range(t, 0.905, 0.940):
		var u := clampf((t - 0.905) / 0.035, 0.0, 1.0)
		return lerpf(half_road, 10.35, u)
	if _in_wrapped_range(t, 0.080, 0.110):
		var u := clampf((t - 0.080) / 0.030, 0.0, 1.0)
		return lerpf(10.35, half_road, u)
	return 10.35


func _pit_outer_x(t: float) -> float:
	if _in_wrapped_range(t, 0.905, 0.940):
		var u := clampf((t - 0.905) / 0.035, 0.0, 1.0)
		return lerpf(_wall_offset, PIT_OUTER_X, u)
	if _in_wrapped_range(t, 0.080, 0.110):
		var u := clampf((t - 0.080) / 0.030, 0.0, 1.0)
		return lerpf(PIT_OUTER_X, _wall_offset, u)
	return PIT_OUTER_X


func _in_wrapped_range(t: float, start_t: float, end_t: float) -> bool:
	var w := fposmod(t, 1.0)
	if start_t <= end_t:
		return w >= start_t and w <= end_t
	return w >= start_t or w <= end_t


func _add_barrier_segment(st_wall: SurfaceTool, collider_body: StaticBody3D, pa: Vector3, pb: Vector3, ra: Vector3, rb: Vector3, offset: float, wall_w: float, wall_h: float, side: float) -> void:
	_add_barrier_segment_tapered(st_wall, collider_body, pa, pb, ra, rb, offset, offset, wall_w, wall_h, side)


func _add_barrier_segment_tapered(st_wall: SurfaceTool, collider_body: StaticBody3D, pa: Vector3, pb: Vector3, ra: Vector3, rb: Vector3, off_a: float, off_b: float, wall_w: float, wall_h: float, side: float) -> void:
	var inner_a := pa + ra * (off_a * side)
	var inner_b := pb + rb * (off_b * side)
	var outer_a := pa + ra * ((off_a + wall_w) * side)
	var outer_b := pb + rb * ((off_b + wall_w) * side)
	var top_off := Vector3(0, wall_h, 0)
	var inward_norm := -ra * side

	if side < 0.0:
		_add_quad(st_wall, inner_a, inner_b, inner_b + top_off, inner_a + top_off, inward_norm)
		_add_quad(st_wall, outer_a + top_off, inner_a + top_off, inner_b + top_off, outer_b + top_off, Vector3.UP)
	else:
		_add_quad(st_wall, inner_b, inner_a, inner_a + top_off, inner_b + top_off, inward_norm)
		_add_quad(st_wall, inner_a + top_off, outer_a + top_off, outer_b + top_off, inner_b + top_off, Vector3.UP)

	var seg_center := (inner_a + inner_b) * 0.5 + ra * (wall_w * 0.5 * side) + Vector3(0, wall_h * 0.5, 0)
	var seg_dir := (inner_b - inner_a)
	var seg_len := seg_dir.length()
	if seg_len > 0.2:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(wall_w, wall_h + 1.0, seg_len + 0.8)
		col.shape = box
		var basis := Basis.looking_at(seg_dir.normalized(), Vector3.UP)
		col.transform = Transform3D(basis, seg_center)
		collider_body.add_child(col)


func _build_pit_garages() -> void:
	_team_pit_spots.clear()
	_build_pit_gate(0.940, Color("#22C55E"), "PitInGate")
	_build_pit_gate(0.080, Color("#38BDF8"), "PitOutGate")

	var teams: Array = []
	if is_inside_tree() and get_node_or_null("/root/GameState") != null:
		teams = get_node("/root/GameState").call("get_all_teams")
	if teams.is_empty():
		for i: int in range(9):
			teams.append({
				"id": "team_%d" % i,
				"colors": {"primary": "#2563EB", "secondary": "#FACC15"},
			})

	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.09, 0.10, 0.13)
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.18, 0.21, 0.26)

	var start_t := 0.955
	var step_t := 0.014
	for i: int in range(mini(9, teams.size())):
		var t_dict: Dictionary = teams[i]
		var tid := str(t_dict.get("id", "team_%d" % i))
		var colors: Dictionary = t_dict.get("colors", {})
		var c_prim := Color.from_string(str(colors.get("primary", "#2563EB")), Color.BLUE)
		var c_sec := Color.from_string(str(colors.get("secondary", "#FACC15")), Color.YELLOW)

		var t_pos := fposmod(start_t + float(i) * step_t, 1.0)
		var xf := get_transform_at_progress(t_pos)

		# Здание бокса команды справа от пит-лейна (+22.8м)
		var garage := Node3D.new()
		garage.name = "PitGarage_%s" % tid
		garage.transform = xf
		_generated_root.add_child(garage)

		var prim_mat := StandardMaterial3D.new()
		prim_mat.albedo_color = c_prim
		var sec_mat := StandardMaterial3D.new()
		sec_mat.albedo_color = c_sec

		var body := MeshInstance3D.new()
		var body_m := BoxMesh.new()
		body_m.size = Vector3(6.0, 4.6, 16.0)
		body.mesh = body_m
		body.position = Vector3(27.0, 2.3, 0.0)
		body.material_override = wall_mat
		garage.add_child(body)

		var bay := MeshInstance3D.new()
		var bay_m := BoxMesh.new()
		bay_m.size = Vector3(0.4, 3.3, 11.0)
		bay.mesh = bay_m
		bay.position = Vector3(23.95, 1.65, 0.0)
		bay.material_override = dark_mat
		garage.add_child(bay)

		var canopy := MeshInstance3D.new()
		var canopy_m := BoxMesh.new()
		canopy_m.size = Vector3(2.2, 0.55, 16.2)
		canopy.mesh = canopy_m
		canopy.position = Vector3(23.3, 4.3, 0.0)
		canopy.material_override = prim_mat
		garage.add_child(canopy)

		var stripe := MeshInstance3D.new()
		var stripe_m := BoxMesh.new()
		stripe_m.size = Vector3(0.3, 0.45, 16.2)
		stripe.mesh = stripe_m
		stripe.position = Vector3(22.15, 4.3, 0.0)
		stripe.material_override = sec_mat
		garage.add_child(stripe)

		# Разметка пит-бокса в рабочей полосе пит-лейна (PIT_BOX_X)
		var pad := MeshInstance3D.new()
		var pad_m := BoxMesh.new()
		pad_m.size = Vector3(3.6, 0.05, 8.5)
		pad.mesh = pad_m
		pad.position = Vector3(PIT_BOX_X, 0.03, 0.0)
		var pad_mat := StandardMaterial3D.new()
		pad_mat.albedo_color = Color(c_prim.r, c_prim.g, c_prim.b, 0.9)
		pad.material_override = pad_mat
		garage.add_child(pad)

		# Яркий маяк над боксом игрока (включается при нажатии P)
		var beacon := MeshInstance3D.new()
		var beacon_m := CylinderMesh.new()
		beacon_m.top_radius = 0.35
		beacon_m.bottom_radius = 0.85
		beacon_m.height = 5.5
		beacon.mesh = beacon_m
		beacon.position = Vector3(PIT_BOX_X, 3.2, 0.0)
		beacon.visible = false
		var b_mat := StandardMaterial3D.new()
		b_mat.albedo_color = Color("#22C55E")
		b_mat.emission_enabled = true
		b_mat.emission = Color("#22C55E")
		b_mat.emission_energy_multiplier = 2.5
		b_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		b_mat.albedo_color.a = 0.55
		beacon.material_override = b_mat
		garage.add_child(beacon)

		var spot_world := xf * Vector3(PIT_BOX_X, 0.0, 0.0)
		_team_pit_spots[tid] = {
			"t": t_pos,
			"pos": spot_world,
			"xf": xf,
			"beacon": beacon,
		}


func _build_pit_gate(t_pos: float, color: Color, gate_name: String) -> void:
	var xf := get_transform_at_progress(t_pos)
	var gate := Node3D.new()
	gate.name = gate_name
	gate.transform = xf
	_generated_root.add_child(gate)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.2

	for sx: float in [10.0, 23.8]:
		var p := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.4, 4.4, 0.4)
		p.mesh = pm
		p.position = Vector3(sx, 2.2, 0.0)
		p.material_override = mat
		gate.add_child(p)

	var bar := MeshInstance3D.new()
	var bar_m := BoxMesh.new()
	bar_m.size = Vector3(14.2, 0.6, 0.5)
	bar.mesh = bar_m
	bar.position = Vector3(16.9, 4.4, 0.0)
	bar.material_override = mat
	gate.add_child(bar)


func _build_start_gantry() -> void:
	var start_xf := get_transform_at_progress(0.0)
	var gantry := Node3D.new()
	gantry.name = "StartGantry"
	gantry.transform = start_xf

	# Чёрно-белая линия старт-финиш на полотне
	var line_mesh := BoxMesh.new()
	line_mesh.size = Vector3(_track_width, 0.05, 2.0)
	var line_inst := MeshInstance3D.new()
	line_inst.mesh = line_mesh
	line_inst.position = Vector3(0, 0.03, 0)
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.95, 0.95, 0.95)
	line_inst.material_override = line_mat
	gantry.add_child(line_inst)

	# Опоры и перекладина арки
	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.12, 0.14, 0.18)
	for sx: float in [-1.0, 1.0]:
		var p_mesh := BoxMesh.new()
		p_mesh.size = Vector3(1.0, 7.5, 1.0)
		var p_inst := MeshInstance3D.new()
		p_inst.mesh = p_mesh
		p_inst.position = Vector3((_wall_offset + 0.5) * sx, 3.75, 0)
		p_inst.material_override = pillar_mat
		gantry.add_child(p_inst)

	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3((_wall_offset + 1.0) * 2.0, 1.4, 1.2)
	var bar_inst := MeshInstance3D.new()
	bar_inst.mesh = bar_mesh
	bar_inst.position = Vector3(0, 7.2, 0)
	bar_inst.material_override = pillar_mat
	gantry.add_child(bar_inst)

	# 5 стартовых огней (управляются через set_start_lights)
	_start_light_mats.clear()
	for i: int in range(5):
		var light_mat := StandardMaterial3D.new()
		light_mat.albedo_color = Color(0.15, 0.15, 0.17)
		light_mat.emission_enabled = true
		light_mat.emission = Color(0.0, 0.0, 0.0)
		var l_mesh := SphereMesh.new()
		l_mesh.radius = 0.28
		var l_inst := MeshInstance3D.new()
		l_inst.mesh = l_mesh
		l_inst.position = Vector3((i - 2) * 1.4, 7.2, 0.7)
		l_inst.material_override = light_mat
		gantry.add_child(l_inst)
		_start_light_mats.append(light_mat)
	set_start_lights(0, true)

	_generated_root.add_child(gantry)


func _is_clear_of_track(world_pos: Vector3, min_clearance: float) -> bool:
	if path_node == null or path_node.curve == null or _baked_length <= 0.0:
		return false
	var closest := path_node.curve.get_closest_point(world_pos)
	var dist := Vector2(world_pos.x - closest.x, world_pos.z - closest.z).length()
	if dist < min_clearance:
		return false
	var t := get_progress_at(world_pos)
	if _in_wrapped_range(t, 0.88, 0.13):
		var lat := get_lateral_offset_at(world_pos)
		if lat > -2.0 and lat < 35.0:
			return false
	return true


func _try_make_prop_transform(t: float, side: float, lateral_dist: float, min_clearance: float) -> Dictionary:
	for attempt_side: float in [side, -side]:
		var xf := get_transform_at_progress(t)
		xf.origin += xf.basis.x * (lateral_dist * attempt_side)
		xf.origin.y = 0.0
		if _is_clear_of_track(xf.origin, min_clearance):
			return {"ok": true, "xf": xf, "side": attempt_side}
	return {"ok": false}


func _make_mat(color: Color, roughness: float = 0.85, emission_energy: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission_energy
	return mat


func _add_box_part(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var inst := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	inst.mesh = m
	inst.position = pos
	inst.material_override = mat
	parent.add_child(inst)


func _add_cyl_part(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material, segs: int = 8) -> void:
	var inst := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = top_r
	m.bottom_radius = bot_r
	m.height = h
	m.radial_segments = segs
	inst.mesh = m
	inst.position = pos
	inst.material_override = mat
	parent.add_child(inst)


func _add_sphere_part(parent: Node3D, radius: float, pos: Vector3, mat: Material) -> void:
	var inst := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 10
	m.rings = 6
	inst.mesh = m
	inst.position = pos
	inst.material_override = mat
	parent.add_child(inst)


func _build_scenery_props() -> void:
	var scenery_root := Node3D.new()
	scenery_root.name = "BiomeScenery"
	_generated_root.add_child(scenery_root)

	# Главная трибуна слева от стартовой прямой с цветным козырьком трассы
	var stand_xf := get_transform_at_progress(0.02)
	var stand := Node3D.new()
	stand.name = "MainGrandstand"
	stand.transform = stand_xf
	stand.translate_object_local(Vector3(-(_wall_offset + 14.0), 0.0, 0.0))
	scenery_root.add_child(stand)

	var stand_mat := _make_mat(Color(0.20, 0.24, 0.32), 0.78)
	var accent_col := Color.from_string(str(track_config.get("curb_primary", "#DC2626")), Color.RED)
	var accent_mat := _make_mat(accent_col, 0.55)
	_add_box_part(stand, Vector3(10.0, 7.6, 68.0), Vector3(0.0, 3.8, 0.0), stand_mat)
	_add_box_part(stand, Vector3(11.6, 0.9, 70.0), Vector3(0.4, 8.0, 0.0), accent_mat)

	var biome := str(track_config.get("biome", track_id))
	match biome:
		"mondstadt":
			_build_biome_mondstadt(scenery_root)
		"liyue":
			_build_biome_liyue(scenery_root)
		"inazuma":
			_build_biome_inazuma(scenery_root)
		"sumeru_forest":
			_build_biome_sumeru_forest(scenery_root)
		"sumeru_desert":
			_build_biome_sumeru_desert(scenery_root)
		"fontaine":
			_build_biome_fontaine(scenery_root)
		"natlan":
			_build_biome_natlan(scenery_root)
		"nodkrai":
			_build_biome_nodkrai(scenery_root)
		"snezhnaya":
			_build_biome_snezhnaya(scenery_root)
		_:
			_build_biome_mondstadt(scenery_root)

	if bool(track_config.get("has_floodlights", false)):
		_build_floodlights(scenery_root)


func _build_biome_mondstadt(root: Node3D) -> void:
	var trunk_mat := _make_mat(Color(0.42, 0.28, 0.16), 0.9)
	var crown_mat := _make_mat(Color(0.16, 0.48, 0.18), 0.85)
	var stone_mat := _make_mat(Color(0.86, 0.84, 0.78), 0.85)
	var roof_mat := _make_mat(Color(0.75, 0.20, 0.18), 0.7)
	var sail_mat := _make_mat(Color(0.95, 0.92, 0.84), 0.75)

	for i: int in range(18):
		var t := fposmod(0.08 + float(i) * 0.05, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 14.0 + float((i * 7) % 14)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.5)
		if not bool(res["ok"]):
			continue
		var prop := Node3D.new()
		prop.transform = res["xf"] as Transform3D
		if i % 5 == 0:
			_add_cyl_part(prop, 2.2, 3.2, 13.0, Vector3(0.0, 6.5, 0.0), stone_mat)
			_add_cyl_part(prop, 0.2, 2.8, 4.0, Vector3(0.0, 15.0, 0.0), roof_mat)
			_add_box_part(prop, Vector3(11.0, 0.7, 0.4), Vector3(0.0, 11.2, 2.6), sail_mat)
			_add_box_part(prop, Vector3(0.7, 11.0, 0.4), Vector3(0.0, 11.2, 2.6), sail_mat)
		else:
			_add_cyl_part(prop, 0.45, 0.65, 4.2, Vector3(0.0, 2.1, 0.0), trunk_mat)
			_add_sphere_part(prop, 2.9, Vector3(0.0, 5.4, 0.0), crown_mat)
		root.add_child(prop)


func _build_biome_liyue(root: Node3D) -> void:
	var pillar_mat := _make_mat(Color(0.72, 0.14, 0.12), 0.65)
	var gold_roof_mat := _make_mat(Color(0.88, 0.66, 0.18), 0.45)
	var rock_mat := _make_mat(Color(0.56, 0.43, 0.28), 0.92)
	var lantern_mat := _make_mat(Color(0.98, 0.35, 0.15), 0.4, 1.8)

	for i: int in range(20):
		var t := fposmod(0.07 + float(i) * 0.047, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 14.0 + float((i * 5) % 14)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.5)
		if not bool(res["ok"]):
			continue
		var prop := Node3D.new()
		prop.transform = res["xf"] as Transform3D
		if i % 4 == 0:
			_add_box_part(prop, Vector3(6.8, 5.0, 6.8), Vector3(0.0, 2.5, 0.0), pillar_mat)
			_add_cyl_part(prop, 1.2, 5.6, 2.6, Vector3(0.0, 6.3, 0.0), gold_roof_mat, 4)
			_add_box_part(prop, Vector3(4.2, 3.4, 4.2), Vector3(0.0, 8.8, 0.0), pillar_mat)
			_add_cyl_part(prop, 0.4, 3.8, 2.4, Vector3(0.0, 11.7, 0.0), gold_roof_mat, 4)
		elif i % 2 == 0:
			_add_cyl_part(prop, 2.6, 4.8, 16.0 + float(i % 3) * 4.0, Vector3(0.0, 8.0, 0.0), rock_mat, 6)
		else:
			_add_cyl_part(prop, 0.22, 0.28, 5.0, Vector3(0.0, 2.5, 0.0), pillar_mat)
			_add_sphere_part(prop, 0.75, Vector3(0.0, 5.4, 0.0), lantern_mat)
		root.add_child(prop)


func _build_biome_inazuma(root: Node3D) -> void:
	var trunk_mat := _make_mat(Color(0.24, 0.16, 0.20), 0.9)
	var sakura_mat := _make_mat(Color(0.96, 0.62, 0.78), 0.8)
	var torii_mat := _make_mat(Color(0.84, 0.14, 0.16), 0.6)
	var electro_mat := _make_mat(Color(0.76, 0.38, 0.98), 0.35, 2.4)

	for i: int in range(22):
		var t := fposmod(0.06 + float(i) * 0.044, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 12.5 + float((i * 6) % 12)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.0)
		if not bool(res["ok"]):
			continue
		var prop := Node3D.new()
		prop.transform = res["xf"] as Transform3D
		if i % 5 == 0:
			_add_cyl_part(prop, 0.42, 0.48, 7.2, Vector3(-2.6, 3.6, 0.0), torii_mat)
			_add_cyl_part(prop, 0.42, 0.48, 7.2, Vector3(2.6, 3.6, 0.0), torii_mat)
			_add_box_part(prop, Vector3(7.8, 0.65, 0.8), Vector3(0.0, 7.2, 0.0), torii_mat)
			_add_box_part(prop, Vector3(6.4, 0.45, 0.6), Vector3(0.0, 5.7, 0.0), torii_mat)
		elif i % 3 == 0:
			_add_cyl_part(prop, 0.25, 0.32, 4.5, Vector3(0.0, 2.25, 0.0), trunk_mat)
			_add_box_part(prop, Vector3(0.9, 1.1, 0.9), Vector3(0.0, 4.9, 0.0), electro_mat)
		else:
			_add_cyl_part(prop, 0.42, 0.62, 4.4, Vector3(0.0, 2.2, 0.0), trunk_mat)
			_add_sphere_part(prop, 3.0, Vector3(0.0, 5.5, 0.0), sakura_mat)
		root.add_child(prop)


func _build_biome_sumeru_forest(root: Node3D) -> void:
	var trunk_mat := _make_mat(Color(0.32, 0.24, 0.16), 0.9)
	var canopy_mat := _make_mat(Color(0.11, 0.44, 0.24), 0.85)
	var shroom_stem := _make_mat(Color(0.84, 0.92, 0.82), 0.75)
	var shroom_cap := _make_mat(Color(0.22, 0.88, 0.65), 0.45, 1.4)

	for i: int in range(20):
		var t := fposmod(0.07 + float(i) * 0.047, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 13.5 + float((i * 5) % 13)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.5)
		if not bool(res["ok"]):
			continue
		var prop := Node3D.new()
		prop.transform = res["xf"] as Transform3D
		if i % 3 == 0:
			_add_cyl_part(prop, 0.45, 0.65, 3.6, Vector3(0.0, 1.8, 0.0), shroom_stem)
			_add_cyl_part(prop, 0.6, 2.8, 1.5, Vector3(0.0, 4.0, 0.0), shroom_cap)
		else:
			_add_cyl_part(prop, 0.85, 1.25, 9.0, Vector3(0.0, 4.5, 0.0), trunk_mat)
			_add_sphere_part(prop, 4.4, Vector3(0.0, 10.5, 0.0), canopy_mat)
		root.add_child(prop)


func _build_biome_sumeru_desert(root: Node3D) -> void:
	var sand_stone := _make_mat(Color(0.76, 0.60, 0.36), 0.92)
	var gold_tip := _make_mat(Color(0.98, 0.78, 0.25), 0.35, 2.0)
	var palm_trunk := _make_mat(Color(0.45, 0.31, 0.18), 0.9)
	var palm_leaf := _make_mat(Color(0.25, 0.52, 0.20), 0.8)

	for i: int in range(18):
		var t := fposmod(0.07 + float(i) * 0.052, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 16.0 + float((i * 6) % 16)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 7.5)
		if not bool(res["ok"]):
			continue
		var prop := Node3D.new()
		prop.transform = res["xf"] as Transform3D
		if i % 4 == 0:
			_add_cyl_part(prop, 0.4, 7.5, 11.0, Vector3(0.0, 5.5, 0.0), sand_stone, 4)
			_add_cyl_part(prop, 0.05, 1.3, 2.4, Vector3(0.0, 11.8, 0.0), gold_tip, 4)
		elif i % 2 == 0:
			_add_box_part(prop, Vector3(2.0, 11.0, 2.0), Vector3(0.0, 5.5, 0.0), sand_stone)
			_add_cyl_part(prop, 0.1, 1.4, 2.2, Vector3(0.0, 12.1, 0.0), gold_tip, 4)
		else:
			_add_cyl_part(prop, 0.32, 0.48, 5.8, Vector3(0.0, 2.9, 0.0), palm_trunk)
			_add_sphere_part(prop, 2.3, Vector3(0.0, 6.2, 0.0), palm_leaf)
		root.add_child(prop)


func _build_biome_fontaine(root: Node3D) -> void:
	var wall_mat := _make_mat(Color(0.88, 0.86, 0.80), 0.8)
	var roof_mat := _make_mat(Color(0.18, 0.34, 0.58), 0.65)
	var brass_mat := _make_mat(Color(0.84, 0.68, 0.28), 0.4)
	var lamp_mat := _make_mat(Color(0.98, 0.90, 0.62), 0.3, 2.0)

	for i: int in range(20):
		var t := fposmod(0.07 + float(i) * 0.047, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 12.0 + float((i * 4) % 10)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.0)
		if not bool(res["ok"]):
			continue
		var prop := Node3D.new()
		prop.transform = res["xf"] as Transform3D
		if i % 2 == 0:
			var h := 7.5 + float(i % 3) * 2.5
			_add_box_part(prop, Vector3(6.5, h, 7.5), Vector3(0.0, h * 0.5, 0.0), wall_mat)
			_add_box_part(prop, Vector3(7.0, 0.4, 8.0), Vector3(0.0, h + 0.2, 0.0), brass_mat)
			_add_cyl_part(prop, 2.4, 4.8, 2.6, Vector3(0.0, h + 1.6, 0.0), roof_mat, 4)
		else:
			_add_cyl_part(prop, 0.18, 0.26, 4.6, Vector3(0.0, 2.3, 0.0), brass_mat)
			_add_sphere_part(prop, 0.55, Vector3(0.0, 4.9, 0.0), lamp_mat)
		root.add_child(prop)


func _build_biome_natlan(root: Node3D) -> void:
	var mesa_mat := _make_mat(Color(0.58, 0.22, 0.14), 0.94)
	var obsidian_mat := _make_mat(Color(0.14, 0.12, 0.18), 0.65)
	var flame_mat := _make_mat(Color(0.98, 0.45, 0.10), 0.3, 2.5)

	for i: int in range(18):
		var t := fposmod(0.07 + float(i) * 0.052, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 14.0 + float((i * 6) % 14)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.5)
		if not bool(res["ok"]):
			continue
		var prop := Node3D.new()
		prop.transform = res["xf"] as Transform3D
		if i % 3 == 0:
			_add_box_part(prop, Vector3(2.2, 6.2, 2.2), Vector3(0.0, 3.1, 0.0), obsidian_mat)
			_add_sphere_part(prop, 1.15, Vector3(0.0, 6.8, 0.0), flame_mat)
		else:
			_add_cyl_part(prop, 3.4, 5.6, 11.0 + float(i % 3) * 3.0, Vector3(0.0, 5.5, 0.0), mesa_mat, 6)
		root.add_child(prop)


func _build_biome_nodkrai(root: Node3D) -> void:
	var rock_mat := _make_mat(Color(0.24, 0.28, 0.34), 0.9)
	var steel_mat := _make_mat(Color(0.52, 0.58, 0.66), 0.5)
	var beacon_mat := _make_mat(Color(0.22, 0.78, 0.98), 0.3, 2.4)
	var pine_mat := _make_mat(Color(0.14, 0.30, 0.28), 0.85)

	for i: int in range(20):
		var t := fposmod(0.06 + float(i) * 0.047, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 14.0 + float((i * 5) % 14)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.5)
		if not bool(res["ok"]):
			continue
		var prop := Node3D.new()
		prop.transform = res["xf"] as Transform3D
		if i % 4 == 0:
			_add_cyl_part(prop, 0.8, 1.6, 11.0, Vector3(0.0, 5.5, 0.0), steel_mat)
			_add_sphere_part(prop, 1.1, Vector3(0.0, 11.6, 0.0), beacon_mat)
		elif i % 2 == 0:
			_add_cyl_part(prop, 0.6, 3.8, 12.0, Vector3(0.0, 6.0, 0.0), rock_mat, 5)
		else:
			_add_cyl_part(prop, 0.25, 2.4, 7.5, Vector3(0.0, 4.5, 0.0), pine_mat, 6)
			_add_cyl_part(prop, 0.35, 0.45, 2.0, Vector3(0.0, 1.0, 0.0), rock_mat)
		root.add_child(prop)


func _build_biome_snezhnaya(root: Node3D) -> void:
	var snow_pine := _make_mat(Color(0.84, 0.92, 0.98), 0.72)
	var dark_trunk := _make_mat(Color(0.26, 0.20, 0.18), 0.9)
	var palace_mat := _make_mat(Color(0.86, 0.90, 0.96), 0.65)
	var ice_dome := _make_mat(Color(0.38, 0.78, 0.98), 0.3, 1.2)
	var banner_mat := _make_mat(Color(0.75, 0.12, 0.18), 0.7)

	for i: int in range(22):
		var t := fposmod(0.06 + float(i) * 0.044, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 14.0 + float((i * 5) % 14)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.5)
		if not bool(res["ok"]):
			continue
		var prop := Node3D.new()
		prop.transform = res["xf"] as Transform3D
		if i % 5 == 0:
			_add_box_part(prop, Vector3(5.4, 10.0, 5.4), Vector3(0.0, 5.0, 0.0), palace_mat)
			_add_sphere_part(prop, 2.8, Vector3(0.0, 11.4, 0.0), ice_dome)
			_add_box_part(prop, Vector3(0.4, 4.2, 1.8), Vector3(2.9, 6.2, 0.0), banner_mat)
		else:
			_add_cyl_part(prop, 0.3, 0.45, 2.2, Vector3(0.0, 1.1, 0.0), dark_trunk)
			_add_cyl_part(prop, 0.2, 2.5, 6.8, Vector3(0.0, 5.2, 0.0), snow_pine, 6)
		root.add_child(prop)


func _build_floodlights(root: Node3D) -> void:
	var pole_mat := _make_mat(Color(0.22, 0.25, 0.30), 0.6)
	var bulb_mat := _make_mat(Color(0.98, 0.96, 0.88), 0.2, 3.0)
	var omni_count := 0
	for i: int in range(12):
		var t := fposmod(0.04 + float(i) * (1.0 / 12.0), 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var res := _try_make_prop_transform(t, side, _wall_offset + 4.5, _wall_offset + 3.0)
		if not bool(res["ok"]):
			continue
		var mast := Node3D.new()
		mast.transform = res["xf"] as Transform3D
		_add_cyl_part(mast, 0.22, 0.32, 13.0, Vector3(0.0, 6.5, 0.0), pole_mat)
		_add_box_part(mast, Vector3(2.6, 0.8, 1.2), Vector3(0.0, 13.0, 0.0), bulb_mat)
		if i % 2 == 0 and omni_count < 6:
			var light := OmniLight3D.new()
			light.position = Vector3(0.0, 11.5, 0.0)
			light.omni_range = 65.0
			light.light_energy = 2.2
			light.light_color = Color(0.95, 0.95, 1.0)
			light.shadow_enabled = false
			mast.add_child(light)
			omni_count += 1
		root.add_child(mast)


func get_track_length() -> float:
	return _baked_length


func get_transform_at_progress(t: float) -> Transform3D:
	if path_node == null or path_node.curve == null or path_node.curve.point_count < 3:
		return Transform3D.IDENTITY
	var wrapped := fposmod(t, 1.0)
	var dist := wrapped * _baked_length
	var pos := path_node.curve.sample_baked(dist, false)
	var next_dist := fposmod(dist + 3.0, _baked_length)
	var pos_next := path_node.curve.sample_baked(next_dist, false)
	var fwd := (pos_next - pos).normalized()
	if fwd.length_squared() < 0.001:
		fwd = Vector3(0, 0, -1)
	var basis := Basis.looking_at(fwd, Vector3.UP)
	return Transform3D(basis, pos)


func get_start_transform(grid_slot: int) -> Transform3D:
	# Слот 0 — поул позади линии старт-финиш на ~14м, шахматный порядок
	var offset_m := 14.0 + float(grid_slot) * 9.0
	var t := fposmod(1.0 - (offset_m / _baked_length), 1.0)
	var xf := get_transform_at_progress(t)
	var lateral := -2.6 if (grid_slot % 2 == 0) else 2.6
	xf.origin += xf.basis.x * lateral
	xf.origin.y = 0.1
	return xf


func get_progress_at(world_pos: Vector3) -> float:
	if path_node == null or path_node.curve == null or _baked_length <= 0.0:
		return 0.0
	var closest_offset := path_node.curve.get_closest_offset(world_pos)
	return clampf(closest_offset / _baked_length, 0.0, 1.0)


func is_in_drs_zone(progress: float) -> bool:
	var t := fposmod(progress, 1.0)
	for zone: Variant in drs_zones:
		if zone is Array and (zone as Array).size() >= 2:
			var start_t := float((zone as Array)[0])
			var end_t := float((zone as Array)[1])
			if start_t <= end_t:
				if t >= start_t and t <= end_t:
					return true
			else:
				if t >= start_t or t <= end_t:
					return true
	return false


func is_in_pit_box(progress: float) -> bool:
	var t := fposmod(progress, 1.0)
	return _in_wrapped_range(t, 0.940, 0.080)


func get_half_road_width() -> float:
	return _track_width * 0.5


func get_lateral_offset_at(world_pos: Vector3) -> float:
	var t := get_progress_at(world_pos)
	var xf := get_transform_at_progress(t)
	return xf.basis.x.dot(world_pos - xf.origin)


func is_on_pit_lane(world_pos: Vector3) -> bool:
	var t := get_progress_at(world_pos)
	if not _in_wrapped_range(t, 0.936, 0.084):
		return false
	return get_lateral_offset_at(world_pos) > 9.2


func is_in_team_pit_box(world_pos: Vector3, team_id: String) -> bool:
	if not is_on_pit_lane(world_pos):
		return false
	if get_lateral_offset_at(world_pos) < 15.6:
		return false
	if not _team_pit_spots.has(team_id):
		return is_in_pit_box(get_progress_at(world_pos))
	var spot_pos: Vector3 = (_team_pit_spots[team_id] as Dictionary)["pos"]
	var flat_dist := Vector2(world_pos.x - spot_pos.x, world_pos.z - spot_pos.z).length()
	return flat_dist <= 5.5


func get_team_pit_t(team_id: String) -> float:
	if _team_pit_spots.has(team_id):
		return float((_team_pit_spots[team_id] as Dictionary)["t"])
	return 0.97


func highlight_player_pit_box(team_id: String, active: bool) -> void:
	for tid: Variant in _team_pit_spots.keys():
		var beacon: Node3D = (_team_pit_spots[tid] as Dictionary)["beacon"]
		if beacon != null and is_instance_valid(beacon):
			beacon.visible = active and (str(tid) == team_id)


func get_minimap_points(sample_count: int = 120) -> Dictionary:
	var track_pts: Array[Vector2] = []
	var pit_pts: Array[Vector2] = []
	if path_node == null or path_node.curve == null or _baked_length <= 0.0:
		return {"track": track_pts, "pit": pit_pts, "drs": drs_zones}
	for i: int in range(sample_count):
		var t := float(i) / float(sample_count)
		var p := path_node.curve.sample_baked(t * _baked_length, false)
		track_pts.append(Vector2(p.x, p.z))

	for i: int in range(24):
		var t := fposmod(0.910 + (float(i) / 23.0) * 0.20, 1.0)
		var xf := get_transform_at_progress(t)
		var pit_x := (_pit_inner_x(t, _track_width * 0.5) + _pit_outer_x(t)) * 0.5
		var wp := xf * Vector3(pit_x, 0.0, 0.0)
		pit_pts.append(Vector2(wp.x, wp.z))

	return {
		"track": track_pts,
		"pit": pit_pts,
		"drs": drs_zones.duplicate(true),
		"sample_count": sample_count,
	}


func set_start_lights(lit_count: int, all_green: bool = false) -> void:
	for i: int in range(_start_light_mats.size()):
		var mat := _start_light_mats[i]
		if all_green:
			mat.albedo_color = Color(0.12, 0.9, 0.38)
			mat.emission = Color(0.12, 0.9, 0.38)
			mat.emission_energy_multiplier = 2.0
		elif i < lit_count:
			mat.albedo_color = Color(0.95, 0.12, 0.12)
			mat.emission = Color(0.95, 0.12, 0.12)
			mat.emission_energy_multiplier = 2.4
		else:
			mat.albedo_color = Color(0.15, 0.15, 0.17)
			mat.emission = Color(0.0, 0.0, 0.0)
			mat.emission_energy_multiplier = 0.0


func set_wetness_visual(wetness: float) -> void:
	var w := clampf(wetness, 0.0, 1.0)
	if _road_mat != null:
		_road_mat.albedo_color = _base_asphalt_color.lerp(Color(0.07, 0.08, 0.10), w * 0.75)
		_road_mat.roughness = lerpf(0.85, 0.24, w)
	if _pit_lane_mat != null:
		_pit_lane_mat.albedo_color = _base_asphalt_color.darkened(0.08).lerp(Color(0.06, 0.07, 0.09), w * 0.75)
		_pit_lane_mat.roughness = lerpf(0.82, 0.24, w)


func get_curvature_at(t: float) -> float:
	var xf0 := get_transform_at_progress(t)
	var xf1 := get_transform_at_progress(t + 0.025)
	var f0 := -xf0.basis.z
	var f1 := -xf1.basis.z
	return 1.0 - clampf(f0.dot(f1), -1.0, 1.0)


func get_signed_curvature_at(t: float) -> Dictionary:
	var xf0 := get_transform_at_progress(t)
	var xf1 := get_transform_at_progress(t + 0.025)
	var f0 := -xf0.basis.z
	var f1 := -xf1.basis.z
	var curv := 1.0 - clampf(f0.dot(f1), -1.0, 1.0)
	var cross_y := f0.cross(f1).y
	var inner_side := -1.0 if cross_y > 0.03 else (1.0 if cross_y < -0.03 else 0.0)
	return {
		"curvature": curv,
		"inner_side": inner_side,
		"is_corner": curv > 0.10,
	}
