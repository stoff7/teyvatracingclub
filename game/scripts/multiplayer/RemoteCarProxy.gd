class_name RemoteCarProxy
extends Node3D
## Удалённый болид (живой игрок или реплицируемый у гостя ИИ-бот) с буфером интерполяции и экстраполяции.

const INTERP_DELAY_SEC: float = 0.14
const LIVE_INTERP_DELAY_SEC: float = 0.055
const LIVE_HUMAN_LEAD_SEC: float = 0.035
const MAX_EXTRAP_SEC: float = 0.15
const TELEPORT_SNAP_DIST: float = 35.0
const MAX_BUFFER_LEN: int = 24

var peer_id: int = 0
var driver_id: String = ""
var display_name: String = ""
var short_code: String = "RMT"
var team_id: String = ""
var team_color: Color = Color.WHITE
var is_bot: bool = false
var start_grid_pos: int = 1

var compound: String = "medium"
var on_pit: bool = false
var finished: bool = false
var finish_time: float = 0.0
var progress: float = 0.0
var total_progress: float = -0.02
var current_lap: int = 0
var best_lap_sec: float = 0.0
var penalties_sec: int = 0

var current_speed: float = 0.0
var steer_val: float = 0.0
var braking: bool = false
var drs_active: bool = false
var visual_reversed: bool = false
var _visual_reverse_yaw: float = 0.0
var estimated_velocity: Vector3 = Vector3.ZERO

var car_visual: F1CarVisual
var name_label: Label3D
var engine_audio_3d: OpponentEngineAudio3D = null

var _snapshots: Array[Dictionary] = []
var _last_rank: int = -1


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	car_visual = F1CarVisual.new()
	car_visual.name = "Visual"
	add_child(car_visual)

	name_label = Label3D.new()
	name_label.name = "NameLabel"
	name_label.position = Vector3(0.0, 1.85, 0.0)
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.pixel_size = 0.0085
	name_label.font_size = 40
	name_label.outline_size = 8
	name_label.outline_modulate = Color(0.04, 0.06, 0.10, 0.92)
	name_label.no_depth_test = false
	name_label.fixed_size = false
	add_child(name_label)

	engine_audio_3d = OpponentEngineAudio3D.new()
	engine_audio_3d.name = "OpponentEngineAudio3D"
	add_child(engine_audio_3d)


func configure(entry: Dictionary, team: Dictionary) -> void:
	peer_id = int(entry.get("peer_id", 0))
	driver_id = str(entry.get("driver_id", ""))
	display_name = str(entry.get("name", "Пилот"))
	short_code = str(entry.get("code", "RMT"))
	team_id = str(entry.get("team_id", team.get("id", "barbatos_williams")))
	is_bot = bool(entry.get("is_bot", false))
	compound = str(entry.get("compound", "medium"))
	start_grid_pos = int(entry.get("slot", 0)) + 1

	var colors: Dictionary = team.get("colors", {})
	team_color = Color.from_string(str(colors.get("primary", "#38BDF8")), Color.CYAN)
	if car_visual != null:
		car_visual.apply_team_colors(colors)
		car_visual.set_tire_compound(compound)

	if name_label != null:
		name_label.text = display_name if is_bot else ("★ " + display_name)
		name_label.modulate = TRCTheme.TEXT_MUTED if is_bot else TRCTheme.GOLD_BRIGHT
		name_label.font_size = 32 if is_bot else 42


func place_on_grid(xf: Transform3D, grid_slot: int) -> void:
	start_grid_pos = grid_slot + 1
	global_transform = xf
	_snapshots.clear()
	estimated_velocity = Vector3.ZERO
	current_speed = 0.0
	progress = 0.98
	total_progress = -0.02
	current_lap = 0
	finished = false
	visible = true


func push_snapshot(snap: Dictionary, now_sec: float = -1.0) -> void:
	var t_sec := now_sec if now_sec >= 0.0 else (float(Time.get_ticks_msec()) * 0.001)
	var pos: Vector3 = snap.get("pos", global_position) as Vector3
	var rot_y := float(snap.get("rot_y", rotation.y))
	var spd := float(snap.get("speed", current_speed))
	var str_v := float(snap.get("steer", 0.0))
	var brk := bool(snap.get("braking", false))
	var drs := bool(snap.get("drs", false))
	var rev := bool(snap.get("visual_reversed", visual_reversed))

	var new_comp := str(snap.get("compound", compound))
	if new_comp != "" and new_comp != compound:
		compound = new_comp
		if car_visual != null:
			car_visual.set_tire_compound(compound)

	on_pit = bool(snap.get("on_pit", on_pit))
	finished = bool(snap.get("finished", finished))
	if finished:
		visible = false
		if engine_audio_3d != null:
			engine_audio_3d.update_opponent_audio(0.0, false)
	else:
		visible = true
	finish_time = float(snap.get("finish_time", finish_time))
	progress = float(snap.get("progress", progress))
	total_progress = float(snap.get("total_progress", total_progress))
	current_lap = int(snap.get("lap", current_lap))
	best_lap_sec = float(snap.get("best_lap", best_lap_sec))
	penalties_sec = int(snap.get("penalties", penalties_sec))

	var was_empty := _snapshots.is_empty()
	var jumped := (not was_empty) and pos.distance_to(_snapshots[_snapshots.size() - 1]["pos"] as Vector3) > TELEPORT_SNAP_DIST
	if jumped:
		_snapshots.clear()

	_snapshots.append({
		"t": t_sec,
		"pos": pos,
		"rot_y": rot_y,
		"speed": spd,
		"steer": str_v,
		"braking": brk,
		"drs": drs,
		"rev": rev,
	})
	while _snapshots.size() > MAX_BUFFER_LEN:
		_snapshots.pop_front()

	if was_empty or jumped:
		global_position = pos
		rotation.y = rot_y
		current_speed = spd
		steer_val = str_v
		braking = brk
		drs_active = drs
		visual_reversed = rev


func step_proxy(delta: float, now_sec: float = -1.0) -> void:
	if finished:
		visible = false
		if engine_audio_3d != null:
			engine_audio_3d.update_opponent_audio(0.0, false)
		return
	if _snapshots.is_empty():
		if car_visual != null:
			car_visual.update_visuals(delta, 0.0, 0.0, false, false)
		return

	var is_live := now_sec < 0.0
	var t_now := now_sec if not is_live else (float(Time.get_ticks_msec()) * 0.001)
	var render_t := t_now - (LIVE_INTERP_DELAY_SEC if is_live else INTERP_DELAY_SEC)

	var target_pos: Vector3 = global_position
	var target_rot_y: float = rotation.y
	var target_spd: float = current_speed
	var target_steer: float = steer_val
	var target_brk: bool = braking
	var target_drs: bool = drs_active
	var target_rev: bool = visual_reversed

	var count := _snapshots.size()
	var first := _snapshots[0]
	var last := _snapshots[count - 1]
	var first_t := float(first["t"])
	var last_t := float(last["t"])

	if count == 1 or render_t <= first_t:
		target_pos = first["pos"] as Vector3
		target_rot_y = float(first["rot_y"])
		target_spd = float(first["speed"])
		target_steer = float(first["steer"])
		target_brk = bool(first["braking"])
		target_drs = bool(first["drs"])
		target_rev = bool(first.get("rev", visual_reversed))
		var fwd := Vector3(-sin(target_rot_y), 0.0, -cos(target_rot_y))
		estimated_velocity = fwd * target_spd
	elif render_t <= last_t:
		# Интерполяция между двумя кадрами буфера
		var idx_b := count - 1
		for i: int in range(1, count):
			if float(_snapshots[i]["t"]) >= render_t:
				idx_b = i
				break
		var a := _snapshots[idx_b - 1]
		var b := _snapshots[idx_b]
		var ta := float(a["t"])
		var tb := float(b["t"])
		var u := clampf((render_t - ta) / maxf(0.0001, tb - ta), 0.0, 1.0)
		var pa := a["pos"] as Vector3
		var pb := b["pos"] as Vector3
		target_pos = pa.lerp(pb, u)
		target_rot_y = lerp_angle(float(a["rot_y"]), float(b["rot_y"]), u)
		target_spd = lerpf(float(a["speed"]), float(b["speed"]), u)
		target_steer = lerpf(float(a["steer"]), float(b["steer"]), u)
		target_brk = bool(b["braking"])
		target_drs = bool(b["drs"])
		target_rev = bool(b.get("rev", visual_reversed))
		estimated_velocity = (pb - pa) / maxf(0.001, tb - ta)
	else:
		# Ограниченная экстраполяция при задержке пакета (до MAX_EXTRAP_SEC)
		var extrap_dt := minf(render_t - last_t, MAX_EXTRAP_SEC)
		target_rot_y = float(last["rot_y"])
		target_spd = float(last["speed"])
		target_steer = float(last["steer"])
		target_brk = bool(last["braking"])
		target_drs = bool(last["drs"])
		target_rev = bool(last.get("rev", visual_reversed))
		var fwd := Vector3(-sin(target_rot_y), 0.0, -cos(target_rot_y))
		estimated_velocity = fwd * target_spd
		target_pos = (last["pos"] as Vector3) + estimated_velocity * extrap_dt

	if is_live and not is_bot and estimated_velocity.length_squared() > 4.0:
		target_pos += (estimated_velocity * LIVE_HUMAN_LEAD_SEC).limit_length(3.0)

	var blend := (1.0 - exp(-14.0 * delta)) if is_live else 1.0
	global_position = global_position.lerp(target_pos, blend)
	rotation.y = lerp_angle(rotation.y, target_rot_y, blend)
	current_speed = lerpf(current_speed, target_spd, blend)
	steer_val = lerpf(steer_val, target_steer, blend)
	braking = target_brk
	drs_active = target_drs
	visual_reversed = target_rev

	if car_visual != null:
		var target_rev_yaw := PI if visual_reversed else 0.0
		_visual_reverse_yaw = lerp_angle(_visual_reverse_yaw, target_rev_yaw, 1.0 - exp(-7.5 * delta))
		car_visual.rotation.y = _visual_reverse_yaw
		car_visual.update_visuals(delta, current_speed, steer_val, braking, drs_active)


func update_hud_tag(position_rank: int) -> void:
	if name_label == null or position_rank == _last_rank:
		return
	_last_rank = position_rank
	if is_bot:
		name_label.text = "P%d %s" % [position_rank, display_name]
	else:
		name_label.text = "P%d • %s" % [position_rank, display_name]
