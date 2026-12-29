class_name F1CarVisual
extends Node3D
## Высокополигональный болид F1: умный загрузчик .glb или скульптурный лофтинг в ливрее команды.

static func _compound_color(compound: String) -> Color:
	match compound:
		"soft":
			return TRCTheme.TIRE_SOFT
		"hard":
			return TRCTheme.TIRE_HARD
		"inter":
			return TRCTheme.TIRE_INTER
		"wet":
			return TRCTheme.TIRE_WET
	return TRCTheme.TIRE_MEDIUM

var _wheel_hubs: Array[Node3D] = []
var _front_pivots: Array[Node3D] = []
var _drs_flap: Node3D
var _brake_light_mat: StandardMaterial3D
var _primary_mat: StandardMaterial3D
var _secondary_mat: StandardMaterial3D
var _accent_mat: StandardMaterial3D
var _tire_ring_mat: StandardMaterial3D
const RAIN_LIGHT_BLINK_HZ: float = 4.0
const RAIN_LIGHT_PEAK_ENERGY: float = 4.2
const BRAKE_LIGHT_ENERGY: float = 3.6
const IDLE_LIGHT_ENERGY: float = 0.45

var _compound: String = "medium"
var _rain_light_active: bool = false
var _rain_light_phase: float = 0.0
var _last_braking: bool = false

var _glb_primary_mats: Array[StandardMaterial3D] = []
var _glb_secondary_mats: Array[StandardMaterial3D] = []
var _glb_accent_mats: Array[StandardMaterial3D] = []
var _glb_tire_ring_mats: Array[StandardMaterial3D] = []

static var _contact_shadow_mat: StandardMaterial3D = null
var _contact_shadow: MeshInstance3D = null


func _ready() -> void:
	_build_visual()


func _process(delta: float) -> void:
	if not _rain_light_active or _brake_light_mat == null:
		return
	_rain_light_phase = wrapf(_rain_light_phase + delta, 0.0, 100.0)
	_apply_rear_light_energy()


func set_rain_light_active(active: bool) -> void:
	if _rain_light_active == active:
		return
	_rain_light_active = active
	if not active:
		_rain_light_phase = 0.0
	_apply_rear_light_energy()


func _apply_rear_light_energy() -> void:
	if _brake_light_mat == null:
		return
	_brake_light_mat.emission_enabled = true
	_brake_light_mat.emission = Color(1.0, 0.06, 0.05)
	if _rain_light_active:
		var on_cycle := fposmod(_rain_light_phase * RAIN_LIGHT_BLINK_HZ, 1.0) < 0.55
		var rain_e := RAIN_LIGHT_PEAK_ENERGY if on_cycle else 0.25
		_brake_light_mat.emission_energy_multiplier = maxf(BRAKE_LIGHT_ENERGY if _last_braking else 0.0, rain_e)
	else:
		_brake_light_mat.emission_energy_multiplier = BRAKE_LIGHT_ENERGY if _last_braking else IDLE_LIGHT_ENERGY


func _build_visual() -> void:
	var ar := get_node_or_null("/root/AssetResolver")
	var custom_scene: PackedScene = ar.call("load_car_scene_or_null") as PackedScene if ar != null else null
	if custom_scene != null:
		var inst := custom_scene.instantiate()
		add_child(inst)
		_setup_custom_glb(inst)
		_add_contact_shadow()
		return
	_build_procedural_car()
	_add_contact_shadow()


static func _get_contact_shadow_material() -> StandardMaterial3D:
	if _contact_shadow_mat != null:
		return _contact_shadow_mat
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y: int in range(size):
		var ny := (float(y) + 0.5) / float(size) * 2.0 - 1.0
		for x: int in range(size):
			var nx := (float(x) + 0.5) / float(size) * 2.0 - 1.0
			var d := sqrt(nx * nx + ny * ny)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * 0.68
			img.set_pixel(x, y, Color(0.02, 0.02, 0.03, a))
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	mat.render_priority = -1
	_contact_shadow_mat = mat
	return _contact_shadow_mat


func _add_contact_shadow() -> void:
	if _contact_shadow != null:
		return
	var mi := MeshInstance3D.new()
	mi.name = "ContactShadow"
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.35, 5.15)
	mi.mesh = pm
	mi.position = Vector3(0.0, 0.030, -0.05)
	mi.material_override = _get_contact_shadow_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_contact_shadow = mi


func set_contact_shadow_visible(vis: bool) -> void:
	if _contact_shadow != null:
		_contact_shadow.visible = vis


static func _tune_livery_material(mat: StandardMaterial3D, role: String) -> void:
	match role:
		"primary":
			mat.metallic = 0.40
			mat.roughness = 0.24
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.90
			mat.clearcoat_roughness = 0.08
		"secondary":
			mat.metallic = 0.28
			mat.roughness = 0.28
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.78
			mat.clearcoat_roughness = 0.12
		"accent":
			mat.metallic = 0.18
			mat.roughness = 0.30
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.65
			mat.clearcoat_roughness = 0.14
		"carbon":
			mat.metallic = 0.12
			mat.roughness = 0.46
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.25
			mat.clearcoat_roughness = 0.32
		"visor":
			mat.metallic = 0.78
			mat.roughness = 0.10
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.95
			mat.clearcoat_roughness = 0.05


func _setup_custom_glb(root_node: Node) -> void:
	var found_wheels: Dictionary = {}
	var found_pivots: Dictionary = {}
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		var lname := cur.name.to_lower()
		if cur is Node3D:
			if "wheelpivot_fl" in lname:
				found_pivots["fl"] = cur
			elif "wheelpivot_fr" in lname:
				found_pivots["fr"] = cur
			elif "wheel_fl" in lname:
				found_wheels["fl"] = cur
			elif "wheel_fr" in lname:
				found_wheels["fr"] = cur
			elif "wheel_rl" in lname:
				found_wheels["rl"] = cur
			elif "wheel_rr" in lname:
				found_wheels["rr"] = cur
			elif "drs_flap" in lname and _drs_flap == null:
				_drs_flap = cur as Node3D
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var mi_low := cur.name.to_lower()
			if ("tire_ring" in mi_low) or ("brake_light" in mi_low) or ("pitot" in mi_low) or ("led" in mi_low):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var mat_count := mi.get_surface_override_material_count()
			if mi.mesh != null:
				mat_count = maxi(mat_count, mi.mesh.get_surface_count())
			for s: int in range(mat_count):
				var mat: Material = mi.get_active_material(s)
				if mat is StandardMaterial3D:
					var mname := mat.resource_name.to_lower()
					var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					mi.set_surface_override_material(s, dup)
					if "tire_ring" in mname:
						_glb_tire_ring_mats.append(dup)
						mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					elif "brake_light" in mname:
						_brake_light_mat = dup
						mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					elif "secondary" in mname or "wing" in mname:
						_tune_livery_material(dup, "secondary")
						_glb_secondary_mats.append(dup)
					elif "accent" in mname or "trim" in mname:
						_tune_livery_material(dup, "accent")
						_glb_accent_mats.append(dup)
					elif "primary" in mname or "body" in mname or "paint" in mname:
						_tune_livery_material(dup, "primary")
						_glb_primary_mats.append(dup)
					elif "carbon" in mname or "floor" in mname or "halo" in mname:
						_tune_livery_material(dup, "carbon")
					elif "visor" in mname or "glass" in mname:
						_tune_livery_material(dup, "visor")
		for ch: Node in cur.get_children():
			stack.append(ch)

	for key: String in ["fl", "fr", "rl", "rr"]:
		if found_wheels.has(key):
			var wnode: Node3D = found_wheels[key] as Node3D
			_wheel_hubs.append(wnode)
			if key in ["fl", "fr"]:
				if found_pivots.has(key):
					_front_pivots.append(found_pivots[key] as Node3D)
				else:
					# Wrap wheel in a dedicated pivot so steering (Y) and spinning (X) never conflict.
					var parent_node := wnode.get_parent()
					if parent_node != null:
						var pivot := Node3D.new()
						pivot.name = "WheelPivot_%s" % key.to_upper()
						pivot.transform = wnode.transform
						parent_node.add_child(pivot)
						parent_node.remove_child(wnode)
						wnode.transform = Transform3D.IDENTITY
						pivot.add_child(wnode)
						_front_pivots.append(pivot)


func _build_procedural_car() -> void:
	_primary_mat = StandardMaterial3D.new()
	_primary_mat.albedo_color = Color(0.11, 0.31, 0.85)
	_tune_livery_material(_primary_mat, "primary")

	_secondary_mat = StandardMaterial3D.new()
	_secondary_mat.albedo_color = Color(0.22, 0.85, 0.75)
	_tune_livery_material(_secondary_mat, "secondary")

	_accent_mat = StandardMaterial3D.new()
	_accent_mat.albedo_color = Color(0.95, 0.96, 0.98)
	_tune_livery_material(_accent_mat, "accent")

	var carbon_mat := StandardMaterial3D.new()
	carbon_mat.albedo_color = Color(0.08, 0.09, 0.11)
	_tune_livery_material(carbon_mat, "carbon")

	var dark_intake_mat := StandardMaterial3D.new()
	dark_intake_mat.albedo_color = Color(0.02, 0.02, 0.03)
	dark_intake_mat.roughness = 0.95

	var chrome_mat := StandardMaterial3D.new()
	chrome_mat.albedo_color = Color(0.22, 0.24, 0.28)
	chrome_mat.metallic = 0.88
	chrome_mat.roughness = 0.22

	var visor_mat := StandardMaterial3D.new()
	visor_mat.albedo_color = Color(0.04, 0.07, 0.12)
	_tune_livery_material(visor_mat, "visor")

	var tire_mat := StandardMaterial3D.new()
	tire_mat.albedo_color = Color(0.07, 0.07, 0.08)
	tire_mat.roughness = 0.88

	_tire_ring_mat = StandardMaterial3D.new()
	var init_ring_col: Color = _compound_color(_compound)
	_tire_ring_mat.albedo_color = init_ring_col
	_tire_ring_mat.roughness = 0.35
	_tire_ring_mat.emission_enabled = true
	_tire_ring_mat.emission = init_ring_col
	_tire_ring_mat.emission_energy_multiplier = 0.25

	# 1. Лофтированный монокок + конусный нос + капот двигателя (нос смотрит в -Z)
	var mono_stations: Array[Dictionary] = [
		{"z": -2.42, "cy": 0.20, "rx": 0.08, "ry_top": 0.05, "ry_bot": 0.04},
		{"z": -2.05, "cy": 0.26, "rx": 0.16, "ry_top": 0.10, "ry_bot": 0.08},
		{"z": -1.45, "cy": 0.35, "rx": 0.25, "ry_top": 0.16, "ry_bot": 0.12},
		{"z": -0.82, "cy": 0.42, "rx": 0.33, "ry_top": 0.21, "ry_bot": 0.16},
		{"z": -0.25, "cy": 0.44, "rx": 0.35, "ry_top": 0.22, "ry_bot": 0.17},
		{"z": 0.35, "cy": 0.50, "rx": 0.34, "ry_top": 0.34, "ry_bot": 0.20},
		{"z": 1.05, "cy": 0.48, "rx": 0.26, "ry_top": 0.30, "ry_bot": 0.18},
		{"z": 1.72, "cy": 0.40, "rx": 0.14, "ry_top": 0.18, "ry_bot": 0.12},
		{"z": 2.08, "cy": 0.36, "rx": 0.08, "ry_top": 0.10, "ry_bot": 0.08},
	]
	var mono_mi := MeshInstance3D.new()
	mono_mi.name = "Monocoque"
	mono_mi.mesh = _build_lofted_mesh(mono_stations, 12)
	mono_mi.material_override = _primary_mat
	add_child(mono_mi)

	# Акулий плавник над капотом двигателя
	_add_box("SharkFin", Vector3(0.04, 0.36, 1.15), Vector3(0.0, 0.72, 1.08), _accent_mat)

	# 2. Подрезанные боковые понтоны (левый и правый) + тёмные воздухозаборники
	for sx: float in [-1.0, 1.0]:
		var side_name := "SidepodL" if sx < 0.0 else "SidepodR"
		var cx_base := sx * 0.54
		var pod_stations: Array[Dictionary] = [
			{"z": -0.35, "cx": cx_base * 0.94, "cy": 0.40, "rx": 0.21, "ry_top": 0.19, "ry_bot": 0.13},
			{"z": 0.05, "cx": cx_base * 1.04, "cy": 0.41, "rx": 0.24, "ry_top": 0.20, "ry_bot": 0.15},
			{"z": 0.65, "cx": cx_base * 0.98, "cy": 0.38, "rx": 0.21, "ry_top": 0.18, "ry_bot": 0.13},
			{"z": 1.25, "cx": cx_base * 0.72, "cy": 0.33, "rx": 0.14, "ry_top": 0.13, "ry_bot": 0.10},
			{"z": 1.65, "cx": cx_base * 0.46, "cy": 0.29, "rx": 0.07, "ry_top": 0.08, "ry_bot": 0.06},
		]
		var pod_mi := MeshInstance3D.new()
		pod_mi.name = side_name
		pod_mi.mesh = _build_lofted_mesh(pod_stations, 10)
		pod_mi.material_override = _secondary_mat
		add_child(pod_mi)

		_add_box("Intake_%s" % side_name, Vector3(0.32, 0.22, 0.08), Vector3(cx_base * 0.95, 0.42, -0.34), dark_intake_mat)
		_add_box("PodStripe_%s" % side_name, Vector3(0.05, 0.06, 1.55), Vector3(cx_base * 1.26, 0.44, 0.48), _accent_mat)

	# 3. Днище (граунд-эффект), бортики, дефлекторы, диффузор и выхлоп
	_add_box("Floor", Vector3(1.52, 0.06, 3.35), Vector3(0.0, 0.15, 0.28), carbon_mat)
	for sx: float in [-1.0, 1.0]:
		var floor_wing := _add_box("FloorEdge_%s" % ("L" if sx < 0.0 else "R"), Vector3(0.08, 0.09, 2.35), Vector3(sx * 0.77, 0.18, 0.42), carbon_mat)
		floor_wing.rotation_degrees.z = sx * 12.0
		var barge := _add_box("Bargeboard_%s" % ("L" if sx < 0.0 else "R"), Vector3(0.05, 0.28, 0.55), Vector3(sx * 0.48, 0.28, -0.78), carbon_mat)
		barge.rotation_degrees.y = sx * 14.0

	var diffuser := Node3D.new()
	diffuser.name = "Diffuser"
	diffuser.position = Vector3(0.0, 0.22, 1.88)
	add_child(diffuser)
	var diff_ramp := MeshInstance3D.new()
	var diff_bm := BoxMesh.new()
	diff_bm.size = Vector3(1.12, 0.05, 0.48)
	diff_ramp.mesh = diff_bm
	diff_ramp.rotation_degrees.x = -22.0
	diff_ramp.material_override = carbon_mat
	diffuser.add_child(diff_ramp)
	for vx: float in [-0.44, -0.22, 0.0, 0.22, 0.44]:
		var vane := MeshInstance3D.new()
		var vbm := BoxMesh.new()
		vbm.size = Vector3(0.03, 0.18, 0.42)
		vane.mesh = vbm
		vane.position = Vector3(vx, 0.02, 0.04)
		vane.material_override = carbon_mat
		diffuser.add_child(vane)

	var exhaust := MeshInstance3D.new()
	exhaust.name = "Exhaust"
	var ex_m := CylinderMesh.new()
	ex_m.top_radius = 0.065
	ex_m.bottom_radius = 0.075
	ex_m.height = 0.34
	ex_m.radial_segments = 12
	exhaust.mesh = ex_m
	exhaust.rotation_degrees.x = 90.0
	exhaust.position = Vector3(0.0, 0.42, 1.98)
	exhaust.material_override = chrome_mat
	add_child(exhaust)

	# 4. Кокпит, гнутый Halo (TorusMesh), шлем пилота и воздухозаборник с T-Cam
	_add_box("CockpitRecess", Vector3(0.42, 0.06, 0.72), Vector3(0.0, 0.58, -0.22), dark_intake_mat)

	var helmet := MeshInstance3D.new()
	helmet.name = "Helmet"
	var h_mesh := SphereMesh.new()
	h_mesh.radius = 0.165
	h_mesh.height = 0.31
	h_mesh.radial_segments = 20
	h_mesh.rings = 12
	helmet.mesh = h_mesh
	helmet.position = Vector3(0.0, 0.69, -0.05)
	helmet.material_override = _accent_mat
	add_child(helmet)

	var visor := MeshInstance3D.new()
	visor.name = "HelmetVisor"
	var v_mesh := CylinderMesh.new()
	v_mesh.top_radius = 0.169
	v_mesh.bottom_radius = 0.169
	v_mesh.height = 0.075
	v_mesh.radial_segments = 16
	visor.mesh = v_mesh
	visor.position = Vector3(0.0, 0.70, -0.065)
	visor.material_override = visor_mat
	add_child(visor)

	var halo := Node3D.new()
	halo.name = "Halo"
	halo.position = Vector3(0.0, 0.80, -0.18)
	add_child(halo)
	var halo_ring := MeshInstance3D.new()
	var t_mesh := TorusMesh.new()
	t_mesh.inner_radius = 0.25
	t_mesh.outer_radius = 0.30
	t_mesh.rings = 24
	t_mesh.ring_segments = 10
	halo_ring.mesh = t_mesh
	halo_ring.scale = Vector3(1.0, 1.0, 1.45)
	halo_ring.material_override = carbon_mat
	halo.add_child(halo_ring)
	var halo_pillar := MeshInstance3D.new()
	var hp_m := CylinderMesh.new()
	hp_m.top_radius = 0.028
	hp_m.bottom_radius = 0.036
	hp_m.height = 0.34
	halo_pillar.mesh = hp_m
	halo_pillar.position = Vector3(0.0, -0.12, -0.44)
	halo_pillar.rotation_degrees.x = -34.0
	halo_pillar.material_override = carbon_mat
	halo.add_child(halo_pillar)

	# Воздухозаборник над головой и камера T-Cam
	_add_box("Airbox", Vector3(0.28, 0.28, 0.68), Vector3(0.0, 0.84, 0.36), _primary_mat)
	_add_box("AirboxIntake", Vector3(0.20, 0.16, 0.06), Vector3(0.0, 0.86, 0.01), dark_intake_mat)
	_add_box("TCamStem", Vector3(0.05, 0.10, 0.08), Vector3(0.0, 1.02, 0.28), carbon_mat)
	_add_box("TCamBar", Vector3(0.32, 0.04, 0.07), Vector3(0.0, 1.07, 0.28), _accent_mat)

	# Зеркала заднего вида и антенна Пито на носовом обтекателе
	for sx: float in [-1.0, 1.0]:
		var sfx := "L" if sx < 0.0 else "R"
		_add_box("MirrorStay_%s" % sfx, Vector3(0.22, 0.025, 0.05), Vector3(sx * 0.36, 0.62, -0.52), carbon_mat)
		_add_box("Mirror_%s" % sfx, Vector3(0.16, 0.06, 0.12), Vector3(sx * 0.46, 0.65, -0.52), _accent_mat)
		_add_box("MirrorGlass_%s" % sfx, Vector3(0.13, 0.045, 0.02), Vector3(sx * 0.46, 0.65, -0.455), chrome_mat).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pitot_v := MeshInstance3D.new()
	pitot_v.name = "PitotTube"
	var pv_m := CylinderMesh.new()
	pv_m.top_radius = 0.008
	pv_m.bottom_radius = 0.012
	pv_m.height = 0.16
	pv_m.radial_segments = 8
	pitot_v.mesh = pv_m
	pitot_v.position = Vector3(0.0, 0.42, -1.65)
	pitot_v.material_override = chrome_mat
	pitot_v.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pitot_v)
	var pitot_h := MeshInstance3D.new()
	pitot_h.name = "PitotTubeTip"
	var ph_m := CylinderMesh.new()
	ph_m.top_radius = 0.007
	ph_m.bottom_radius = 0.007
	ph_m.height = 0.14
	ph_m.radial_segments = 8
	pitot_h.mesh = ph_m
	pitot_h.rotation_degrees.x = 90.0
	pitot_h.position = Vector3(0.0, 0.49, -1.71)
	pitot_h.material_override = chrome_mat
	pitot_h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pitot_h)

	# 5. Многоэлементное переднее крыло со стреловидностью и торцевыми пластинами
	for sx: float in [-1.0, 1.0]:
		var sfx := "L" if sx < 0.0 else "R"
		var main_w := _add_box("FrontWing%s" % sfx, Vector3(0.86, 0.04, 0.42), Vector3(sx * 0.46, 0.15, -2.36), _secondary_mat)
		main_w.rotation_degrees.y = -sx * 8.0
		var flap1 := _add_box("FrontFlap1_%s" % sfx, Vector3(0.82, 0.03, 0.20), Vector3(sx * 0.46, 0.19, -2.23), _primary_mat)
		flap1.rotation_degrees = Vector3(14.0, -sx * 8.0, 0.0)
		var flap2 := _add_box("FrontFlap2_%s" % sfx, Vector3(0.78, 0.025, 0.14), Vector3(sx * 0.45, 0.23, -2.14), _accent_mat)
		flap2.rotation_degrees = Vector3(24.0, -sx * 8.0, 0.0)
		var endplate := _add_box("FrontEndplate_%s" % sfx, Vector3(0.04, 0.24, 0.56), Vector3(sx * 0.88, 0.24, -2.34), _primary_mat)
		endplate.rotation_degrees.z = -sx * 8.0
		_add_box("NosePylon_%s" % sfx, Vector3(0.04, 0.14, 0.22), Vector3(sx * 0.10, 0.21, -2.30), carbon_mat)

	# 6. Заднее крыло («лебединая шея», бим-винг, торцы и створка DRS)
	_add_box("RearSwanNeck", Vector3(0.05, 0.42, 0.30), Vector3(0.0, 0.72, 1.98), carbon_mat)
	_add_box("BeamWing", Vector3(0.92, 0.04, 0.24), Vector3(0.0, 0.52, 2.02), carbon_mat)
	_add_box("RearWingMain", Vector3(1.12, 0.07, 0.36), Vector3(0.0, 0.90, 2.04), _primary_mat)
	_drs_flap = _add_box("DRSFlap", Vector3(1.08, 0.05, 0.24), Vector3(0.0, 0.98, 2.18), _accent_mat)
	for sx: float in [-1.0, 1.0]:
		var sfx := "L" if sx < 0.0 else "R"
		_add_box("RearEndplate%s" % sfx, Vector3(0.05, 0.62, 0.54), Vector3(sx * 0.58, 0.70, 2.06), _secondary_mat)

	# Задний LED-фонарь (тормоз / ERS) и полосы безопасности на торцевых пластинах
	_brake_light_mat = StandardMaterial3D.new()
	_brake_light_mat.albedo_color = Color(0.88, 0.08, 0.08)
	_brake_light_mat.emission_enabled = true
	_brake_light_mat.emission = Color(0.95, 0.05, 0.05)
	_brake_light_mat.emission_energy_multiplier = 0.5
	_add_box("RearLight", Vector3(0.12, 0.16, 0.08), Vector3(0.0, 0.34, 2.13), _brake_light_mat).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for sx: float in [-1.0, 1.0]:
		var sfx := "L" if sx < 0.0 else "R"
		_add_box("RearEndplateLED_%s" % sfx, Vector3(0.03, 0.38, 0.03), Vector3(sx * 0.58, 0.72, 2.34), _brake_light_mat).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 7. Двойные поперечные рычаги подвески и 4 высокополигональных колеса
	var susp_configs: Array[Dictionary] = [
		{"pos": Vector3(-0.56, 0.34, -1.55), "len": 0.64, "rot_y": 10.0},
		{"pos": Vector3(0.56, 0.34, -1.55), "len": 0.64, "rot_y": -10.0},
		{"pos": Vector3(-0.56, 0.34, 1.48), "len": 0.68, "rot_y": -8.0},
		{"pos": Vector3(0.56, 0.34, 1.48), "len": 0.68, "rot_y": 8.0},
	]
	for idx: int in range(susp_configs.size()):
		var sc: Dictionary = susp_configs[idx]
		var sp: Vector3 = sc["pos"] as Vector3
		var slen := float(sc["len"])
		var srot := float(sc["rot_y"])
		for dy: float in [-0.07, 0.07]:
			var arm := _add_box("Susp_%d_%s" % [idx, "lo" if dy < 0.0 else "hi"], Vector3(slen, 0.025, 0.05), sp + Vector3(0.0, dy, 0.0), carbon_mat)
			arm.rotation_degrees.y = srot

	var wheel_mesh := CylinderMesh.new()
	wheel_mesh.top_radius = 0.34
	wheel_mesh.bottom_radius = 0.34
	wheel_mesh.height = 0.36
	wheel_mesh.radial_segments = 24

	var rim_mesh := CylinderMesh.new()
	rim_mesh.top_radius = 0.21
	rim_mesh.bottom_radius = 0.21
	rim_mesh.height = 0.37
	rim_mesh.radial_segments = 16

	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.215
	ring_mesh.outer_radius = 0.245
	ring_mesh.rings = 24
	ring_mesh.ring_segments = 8

	var positions: Array[Vector3] = [
		Vector3(-0.84, 0.34, -1.55),
		Vector3(0.84, 0.34, -1.55),
		Vector3(-0.88, 0.34, 1.48),
		Vector3(0.88, 0.34, 1.48),
	]
	for i: int in range(4):
		var pivot := Node3D.new()
		pivot.name = "WheelPivot_%d" % i
		pivot.position = positions[i]
		add_child(pivot)
		if i < 2:
			_front_pivots.append(pivot)

		var spin_hub := Node3D.new()
		spin_hub.name = "WheelHub_%d" % i
		pivot.add_child(spin_hub)
		_wheel_hubs.append(spin_hub)

		var w := MeshInstance3D.new()
		w.mesh = wheel_mesh
		w.rotation_degrees = Vector3(0, 0, 90)
		w.material_override = tire_mat
		spin_hub.add_child(w)

		var rim := MeshInstance3D.new()
		rim.mesh = rim_mesh
		rim.rotation_degrees = Vector3(0, 0, 90)
		rim.material_override = chrome_mat
		spin_hub.add_child(rim)

		# Цветное кольцо Pirelli с внешней и внутренней боковины + центральная гайка
		var outer_sign := -1.0 if (i % 2 == 0) else 1.0
		var ring_mi := MeshInstance3D.new()
		ring_mi.name = "TireRing"
		ring_mi.mesh = ring_mesh
		ring_mi.rotation_degrees = Vector3(0, 0, 90)
		ring_mi.position = Vector3(outer_sign * 0.175, 0.0, 0.0)
		ring_mi.material_override = _tire_ring_mat
		ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spin_hub.add_child(ring_mi)

		var nut_mi := MeshInstance3D.new()
		nut_mi.name = "WheelNut"
		var nut_m := CylinderMesh.new()
		nut_m.top_radius = 0.055
		nut_m.bottom_radius = 0.068
		nut_m.height = 0.08
		nut_m.radial_segments = 6
		nut_mi.mesh = nut_m
		nut_mi.rotation_degrees = Vector3(0, 0, 90)
		nut_mi.position = Vector3(outer_sign * 0.19, 0.0, 0.0)
		nut_mi.material_override = _accent_mat
		nut_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spin_hub.add_child(nut_mi)

		# Многоспицевые крестовины на диске, чтобы вращение колёс чётко считывалось
		for ang: float in [0.0, 60.0, 120.0]:
			var spoke := MeshInstance3D.new()
			var spoke_mesh := BoxMesh.new()
			spoke_mesh.size = Vector3(0.38, 0.39, 0.035)
			spoke.mesh = spoke_mesh
			spoke.rotation_degrees.x = ang
			spoke.material_override = _accent_mat
			spin_hub.add_child(spoke)


func _build_lofted_mesh(stations: Array[Dictionary], segs: int = 12) -> ArrayMesh:
	var rings: Array[PackedVector3Array] = []
	for st_d: Dictionary in stations:
		var z := float(st_d["z"])
		var cx := float(st_d.get("cx", 0.0))
		var cy := float(st_d["cy"])
		var rx := float(st_d["rx"])
		var ry_top := float(st_d["ry_top"])
		var ry_bot := float(st_d["ry_bot"])
		var ring := PackedVector3Array()
		for k: int in range(segs):
			var theta := (float(k) / float(segs)) * TAU
			var sx := sin(theta)
			var sy := cos(theta)
			var ry := ry_top if sy >= 0.0 else ry_bot
			ring.append(Vector3(cx + sx * rx, cy + sy * ry, z))
		rings.append(ring)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)

	for r_idx: int in range(rings.size() - 1):
		var ra := rings[r_idx]
		var rb := rings[r_idx + 1]
		var za := float(stations[r_idx]["z"])
		var zb := float(stations[r_idx + 1]["z"])
		var c_mid := Vector3(
			(float(stations[r_idx].get("cx", 0.0)) + float(stations[r_idx + 1].get("cx", 0.0))) * 0.5,
			(float(stations[r_idx]["cy"]) + float(stations[r_idx + 1]["cy"])) * 0.5,
			(za + zb) * 0.5
		)
		for k: int in range(segs):
			var kn := (k + 1) % segs
			var a0 := ra[k]
			var a1 := ra[kn]
			var b0 := rb[k]
			var b1 := rb[kn]
			var exp_n := ((a0 + a1 + b0 + b1) * 0.25) - c_mid
			_add_tri_outward(st, a0, a1, b1, exp_n)
			_add_tri_outward(st, a0, b1, b0, exp_n)

	# Передняя и задняя торцевые заглушки
	if rings.size() >= 2:
		var front_ring := rings[0]
		var front_center := Vector3(float(stations[0].get("cx", 0.0)), float(stations[0]["cy"]), float(stations[0]["z"]))
		for k: int in range(segs):
			var kn := (k + 1) % segs
			_add_tri_outward(st, front_center, front_ring[kn], front_ring[k], Vector3(0.0, 0.0, -1.0))

		var last_idx := rings.size() - 1
		var back_ring := rings[last_idx]
		var back_center := Vector3(float(stations[last_idx].get("cx", 0.0)), float(stations[last_idx]["cy"]), float(stations[last_idx]["z"]))
		for k: int in range(segs):
			var kn := (k + 1) % segs
			_add_tri_outward(st, back_center, back_ring[k], back_ring[kn], Vector3(0.0, 0.0, 1.0))

	st.generate_normals()
	return st.commit()


func _add_tri_outward(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, out_dir: Vector3) -> void:
	var n := (p2 - p0).cross(p1 - p0)
	if n.dot(out_dir) < 0.0:
		st.add_vertex(p0)
		st.add_vertex(p2)
		st.add_vertex(p1)
	else:
		st.add_vertex(p0)
		st.add_vertex(p1)
		st.add_vertex(p2)


func _add_box(node_name: String, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	add_child(mi)
	return mi


func apply_team_colors(colors: Dictionary) -> void:
	var p_col := Color.from_string(str(colors.get("primary", "#1B4FD8")), Color(0.11, 0.31, 0.85))
	var s_col := Color.from_string(str(colors.get("secondary", "#38D9C0")), Color(0.22, 0.85, 0.75))
	var a_col := Color.from_string(str(colors.get("accent", "#F8FAFC")), Color(0.95, 0.96, 0.98))

	for m: StandardMaterial3D in _glb_primary_mats:
		m.albedo_color = p_col
	for m: StandardMaterial3D in _glb_secondary_mats:
		m.albedo_color = s_col
	for m: StandardMaterial3D in _glb_accent_mats:
		m.albedo_color = a_col

	if _primary_mat == null:
		return
	_primary_mat.albedo_color = p_col
	_secondary_mat.albedo_color = s_col
	_accent_mat.albedo_color = a_col


func set_tire_compound(compound: String) -> void:
	_compound = compound
	var c: Color = _compound_color(compound)
	for m: StandardMaterial3D in _glb_tire_ring_mats:
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
	if _tire_ring_mat == null:
		return
	_tire_ring_mat.albedo_color = c
	_tire_ring_mat.emission = c


func update_visuals(delta: float, forward_speed: float, steer_input: float, braking: bool, drs_open: bool) -> void:
	for pivot: Node3D in _front_pivots:
		pivot.rotation.y = lerpf(pivot.rotation.y, steer_input * 0.42, clampf(delta * 12.0, 0.0, 1.0))

	var wheel_spin := (forward_speed / 0.34) * delta
	for hub: Node3D in _wheel_hubs:
		hub.rotation.x = wrapf(hub.rotation.x - wheel_spin, -PI, PI)

	if _drs_flap != null:
		var target_pitch := -0.45 if drs_open else 0.0
		_drs_flap.rotation.x = lerpf(_drs_flap.rotation.x, target_pitch, clampf(delta * 16.0, 0.0, 1.0))

	_last_braking = braking
	_apply_rear_light_energy()
