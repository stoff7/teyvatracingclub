class_name SkidmarkRibbon
extends Node3D
## Лёгкий кольцевой буфер следов шин (MultiMeshInstance3D, без Decal и утечек памяти).

const DEFAULT_MAX_SEGMENTS: int = 320
const TIRE_WIDTH: float = 0.34
const MIN_SEGMENT_LEN: float = 0.55
const MAX_SEGMENT_LEN: float = 5.5
const SURFACE_Y_OFFSET: float = 0.038
const WHEEL_LOCAL_OFFSETS: Array[Vector3] = [
	Vector3(-0.88, 0.0, 1.48),
	Vector3(0.88, 0.0, 1.48),
]

var _mmi: MultiMeshInstance3D = null
var _mm: MultiMesh = null
var _max_segments: int = 0
var _write_idx: int = 0
var _used_count: int = 0
var _prev_wheel_pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _has_prev: Array[bool] = [false, false]


func _ready() -> void:
	configure(DEFAULT_MAX_SEGMENTS)


func configure(max_segments: int) -> void:
	var target := maxi(0, max_segments)
	if target == _max_segments and (_mmi != null or target == 0):
		return
	_max_segments = target
	_write_idx = 0
	_used_count = 0
	_has_prev = [false, false]

	if target == 0:
		if _mmi != null:
			_mmi.visible = false
			if _mm != null:
				_mm.visible_instance_count = 0
		return

	if _mmi == null:
		_mmi = MultiMeshInstance3D.new()
		_mmi.name = "SkidmarkMultiMesh"
		_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(_mmi)

	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	var quad := PlaneMesh.new()
	quad.size = Vector2(1.0, 1.0)
	_mm.mesh = quad
	_mm.instance_count = target
	_mm.visible_instance_count = 0
	_mmi.multimesh = _mm

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.roughness = 0.85
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 1
	_mmi.material_override = mat
	_mmi.visible = true


func clear_marks() -> void:
	_write_idx = 0
	_used_count = 0
	_has_prev = [false, false]
	if _mm != null:
		_mm.visible_instance_count = 0


func get_visible_segment_count() -> int:
	if _mm == null:
		return 0
	return _mm.visible_instance_count


func update_from_car(
	car_xf: Transform3D,
	speed_kmh: float,
	lat_vel: float,
	brake_val: float,
	assist_abs: bool,
	surface: String,
	wetness: float
) -> void:
	if _max_segments <= 0 or _mmi == null or _mm == null or not _mmi.visible:
		return

	var lat_slip := clampf((absf(lat_vel) - 4.8) / 7.0, 0.0, 1.0)
	var lock_slip := 0.0
	if brake_val > 0.72 and speed_kmh > 45.0:
		lock_slip = 0.85 if (not assist_abs) else clampf((absf(lat_vel) - 2.6) / 5.0, 0.0, 0.65)
	var intensity := maxf(lat_slip, lock_slip)
	var active := (intensity > 0.08) and (speed_kmh > 25.0) and (surface != "gravel")
	if not active:
		_has_prev[0] = false
		_has_prev[1] = false
		return

	var alpha := clampf((0.28 + intensity * 0.44) * (1.0 - clampf(wetness, 0.0, 1.0) * 0.55), 0.12, 0.72)
	var col := Color(0.05, 0.05, 0.06, alpha)

	for i: int in range(WHEEL_LOCAL_OFFSETS.size()):
		var w_pos := car_xf * WHEEL_LOCAL_OFFSETS[i]
		w_pos.y = SURFACE_Y_OFFSET
		if not _has_prev[i]:
			_prev_wheel_pos[i] = w_pos
			_has_prev[i] = true
			continue
		var seg := w_pos - _prev_wheel_pos[i]
		var dist := seg.length()
		if dist < MIN_SEGMENT_LEN:
			continue
		if dist > MAX_SEGMENT_LEN:
			_prev_wheel_pos[i] = w_pos
			continue
		var fwd := seg / dist
		var right := Vector3.UP.cross(fwd).normalized()
		if right.length_squared() < 0.001:
			_prev_wheel_pos[i] = w_pos
			continue
		var mid := (_prev_wheel_pos[i] + w_pos) * 0.5
		var b := Basis(right * TIRE_WIDTH, Vector3.UP, fwd * (dist * 1.06))
		_mm.set_instance_transform(_write_idx, Transform3D(b, mid))
		_mm.set_instance_color(_write_idx, col)
		_write_idx = (_write_idx + 1) % _max_segments
		_used_count = mini(_used_count + 1, _max_segments)
		_mm.visible_instance_count = _used_count
		_prev_wheel_pos[i] = w_pos
