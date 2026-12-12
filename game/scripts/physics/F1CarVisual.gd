class_name F1CarVisual
extends Node3D
## Визуальная сборка болида F1: внешний .glb или составной примитивный болид в ливрее команды.

var _wheel_hubs: Array[Node3D] = []
var _front_pivots: Array[Node3D] = []
var _drs_flap: MeshInstance3D
var _brake_light_mat: StandardMaterial3D
var _primary_mat: StandardMaterial3D
var _secondary_mat: StandardMaterial3D
var _accent_mat: StandardMaterial3D


func _ready() -> void:
	_build_visual()


func _build_visual() -> void:
	var custom_scene := AssetResolver.load_car_scene_or_null()
	if custom_scene != null:
		var inst := custom_scene.instantiate()
		add_child(inst)
		return

	_primary_mat = StandardMaterial3D.new()
	_primary_mat.albedo_color = Color(0.11, 0.31, 0.85)
	_primary_mat.metallic = 0.35
	_primary_mat.roughness = 0.3

	_secondary_mat = StandardMaterial3D.new()
	_secondary_mat.albedo_color = Color(0.22, 0.85, 0.75)
	_secondary_mat.roughness = 0.4

	_accent_mat = StandardMaterial3D.new()
	_accent_mat.albedo_color = Color(0.95, 0.96, 0.98)
	_accent_mat.roughness = 0.4

	var carbon_mat := StandardMaterial3D.new()
	carbon_mat.albedo_color = Color(0.09, 0.1, 0.12)
	carbon_mat.roughness = 0.75

	var tire_mat := StandardMaterial3D.new()
	tire_mat.albedo_color = Color(0.08, 0.08, 0.09)
	tire_mat.roughness = 0.85

	# Основной монокок (нос смотрит в -Z)
	_add_box("Monocoque", Vector3(0.75, 0.45, 3.3), Vector3(0, 0.42, 0.1), _primary_mat)
	# Носовой обтекатель
	_add_box("Nose", Vector3(0.44, 0.28, 1.45), Vector3(0, 0.32, -1.95), _primary_mat)
	# Боковые понтоны
	_add_box("SidepodL", Vector3(0.45, 0.38, 1.8), Vector3(-0.56, 0.38, 0.35), _secondary_mat)
	_add_box("SidepodR", Vector3(0.45, 0.38, 1.8), Vector3(0.56, 0.38, 0.35), _secondary_mat)
	# Днище
	_add_box("Floor", Vector3(1.65, 0.08, 3.5), Vector3(0, 0.16, 0.25), carbon_mat)
	# Кокпит и Halo
	_add_box("Halo", Vector3(0.52, 0.24, 0.75), Vector3(0, 0.74, -0.35), carbon_mat)
	# Воздухозаборник над головой (T-Cam)
	_add_box("Airbox", Vector3(0.36, 0.34, 0.8), Vector3(0, 0.82, 0.35), _accent_mat)

	# Переднее крыло (левая и правая секции)
	_add_box("FrontWingL", Vector3(0.95, 0.1, 0.55), Vector3(-0.5, 0.16, -2.42), _secondary_mat)
	_add_box("FrontWingR", Vector3(0.95, 0.1, 0.55), Vector3(0.5, 0.16, -2.42), _secondary_mat)

	# Заднее крыло и подвижная створка DRS
	_add_box("RearWingMain", Vector3(1.18, 0.12, 0.45), Vector3(0, 0.88, 2.05), _primary_mat)
	_drs_flap = _add_box("DRSFlap", Vector3(1.14, 0.07, 0.28), Vector3(0, 0.99, 2.18), _accent_mat)
	_add_box("RearEndplateL", Vector3(0.06, 0.65, 0.55), Vector3(-0.6, 0.62, 2.05), carbon_mat)
	_add_box("RearEndplateR", Vector3(0.06, 0.65, 0.55), Vector3(0.6, 0.62, 2.05), carbon_mat)

	# Задний LED-фонарь (тормоз / ERS)
	_brake_light_mat = StandardMaterial3D.new()
	_brake_light_mat.albedo_color = Color(0.85, 0.08, 0.08)
	_brake_light_mat.emission_enabled = true
	_brake_light_mat.emission = Color(0.9, 0.05, 0.05)
	_brake_light_mat.emission_energy_multiplier = 0.5
	_add_box("RearLight", Vector3(0.16, 0.18, 0.1), Vector3(0, 0.38, 2.15), _brake_light_mat)

	# 4 колеса (передние в pivot-узлах для поворота)
	var wheel_mesh := CylinderMesh.new()
	wheel_mesh.top_radius = 0.34
	wheel_mesh.bottom_radius = 0.34
	wheel_mesh.height = 0.36

	var positions: Array[Vector3] = [
		Vector3(-0.88, 0.34, -1.55),
		Vector3(0.88, 0.34, -1.55),
		Vector3(-0.92, 0.34, 1.48),
		Vector3(0.92, 0.34, 1.48),
	]
	for i: int in range(4):
		var pivot := Node3D.new()
		pivot.position = positions[i]
		add_child(pivot)
		if i < 2:
			_front_pivots.append(pivot)

		var spin_hub := Node3D.new()
		pivot.add_child(spin_hub)
		_wheel_hubs.append(spin_hub)

		var w := MeshInstance3D.new()
		w.mesh = wheel_mesh
		w.rotation_degrees = Vector3(0, 0, 90)
		w.material_override = tire_mat
		spin_hub.add_child(w)

		# Контрастная спица/маркер, чтобы качение колеса было чётко видно
		var spoke := MeshInstance3D.new()
		var spoke_mesh := BoxMesh.new()
		spoke_mesh.size = Vector3(0.38, 0.52, 0.08)
		spoke.mesh = spoke_mesh
		spoke.material_override = _accent_mat
		spin_hub.add_child(spoke)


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
	if _primary_mat == null:
		return
	_primary_mat.albedo_color = Color.from_string(str(colors.get("primary", "#1B4FD8")), _primary_mat.albedo_color)
	_secondary_mat.albedo_color = Color.from_string(str(colors.get("secondary", "#38D9C0")), _secondary_mat.albedo_color)
	_accent_mat.albedo_color = Color.from_string(str(colors.get("accent", "#F8FAFC")), _accent_mat.albedo_color)


func update_visuals(delta: float, forward_speed: float, steer_input: float, braking: bool, drs_open: bool) -> void:
	for pivot: Node3D in _front_pivots:
		pivot.rotation.y = lerpf(pivot.rotation.y, steer_input * 0.42, clampf(delta * 12.0, 0.0, 1.0))

	var wheel_spin := (forward_speed / 0.34) * delta
	for hub: Node3D in _wheel_hubs:
		hub.rotation.x = wrapf(hub.rotation.x - wheel_spin, -PI, PI)

	if _drs_flap != null:
		var target_pitch := -0.45 if drs_open else 0.0
		_drs_flap.rotation.x = lerpf(_drs_flap.rotation.x, target_pitch, clampf(delta * 16.0, 0.0, 1.0))

	if _brake_light_mat != null:
		_brake_light_mat.emission_energy_multiplier = 3.2 if braking else 0.4
