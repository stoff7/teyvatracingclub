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
var _ai_speed_profile: PackedFloat32Array = PackedFloat32Array()
var _generated_root: Node3D
var _road_mat: StandardMaterial3D
var _pit_lane_mat: StandardMaterial3D
var _road_mesh_inst: MeshInstance3D
var _pit_mesh_inst: MeshInstance3D
var _road_shader_mat: ShaderMaterial
var _pit_shader_mat: ShaderMaterial
var _current_wetness: float = 0.0
var _base_asphalt_color: Color = Color(0.15, 0.16, 0.19)
var _dry_road_color: Color = Color(0.15, 0.16, 0.19)
var _dry_pit_color: Color = Color(0.13, 0.14, 0.17)
var _dry_road_roughness: float = 0.85
var _dry_pit_roughness: float = 0.82
var curve_only_mode: bool = false
var _start_light_mats: Array[StandardMaterial3D] = []
var _team_pit_spots: Dictionary = {}
var _animated_nodes: Array[Dictionary] = []
var _animated_landmarks_enabled: bool = true
var _anim_time: float = 0.0
var _landmark_scene_cache: Dictionary = {}

static var _cached_asphalt_tex: ImageTexture = null
static var _cached_checker_tex: ImageTexture = null


func _ready() -> void:
	if _generated_root == null:
		build_from_track_id(track_id, curve_only_mode)


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or not _animated_landmarks_enabled or _animated_nodes.is_empty():
		return
	_anim_time += delta
	for entry: Dictionary in _animated_nodes:
		var node: Node3D = entry.get("node") as Node3D
		if node == null or not is_instance_valid(node):
			continue
		var mode := str(entry.get("mode", ""))
		var speed := float(entry.get("speed", 1.0))
		match mode:
			"spin_z":
				node.rotate_object_local(Vector3.FORWARD, speed * delta)
			"spin_y":
				node.rotate_object_local(Vector3.UP, speed * delta)
			"bob_y":
				var base_y := float(entry.get("base_y", node.position.y))
				var amp := float(entry.get("amp", 1.2))
				var phase := float(entry.get("phase", 0.0))
				node.position.y = base_y + sin(_anim_time * speed + phase) * amp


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
	var gs := get_node_or_null("/root/GraphicsSettings")
	if gs != null and gs.has_method("get_preset_config"):
		apply_graphics_settings(gs.call("get_preset_config") as Dictionary)


func apply_graphics_settings(cfg: Dictionary) -> void:
	if _generated_root == null or not is_instance_valid(_generated_root):
		return
	var foliage_density := clampf(float(cfg.get("foliage_density", 1.0)), 0.0, 1.0)
	var crowd_density := clampf(float(cfg.get("crowd_density", 1.0)), 0.0, 1.0)
	var clouds_mode := str(cfg.get("clouds_mode", "full"))
	var aurora_enabled := bool(cfg.get("aurora_enabled", true))
	var landmark_detail := str(cfg.get("landmark_detail", "full"))
	var landmark_cull_dist := maxf(180.0, float(cfg.get("landmark_cull_dist", 1250.0)))
	var landmark_shadows := bool(cfg.get("landmark_shadows", true))
	_animated_landmarks_enabled = bool(cfg.get("animated_landmarks", true))
	var use_hdri := bool(cfg.get("use_hdri_sky", true))
	var volumetric_floodlights := bool(cfg.get("volumetric_floodlights", landmark_detail != "essential"))
	var reflection_probes := bool(cfg.get("reflection_probes", false))
	var use_road_shader := bool(cfg.get("road_shader", true))
	if _road_mesh_inst != null and is_instance_valid(_road_mesh_inst):
		_road_mesh_inst.material_override = _road_shader_mat if (use_road_shader and _road_shader_mat != null) else _road_mat
	if _pit_mesh_inst != null and is_instance_valid(_pit_mesh_inst):
		_pit_mesh_inst.material_override = _pit_shader_mat if (use_road_shader and _pit_shader_mat != null) else _pit_lane_mat
	set_wetness_visual(_current_wetness)
	_apply_graphics_recursive(_generated_root, foliage_density, crowd_density, clouds_mode, aurora_enabled, landmark_detail, landmark_cull_dist, landmark_shadows, use_hdri, volumetric_floodlights, reflection_probes)


func _load_world_layer(tid: String, layer_name: String) -> PackedScene:
	var ar := get_node_or_null("/root/AssetResolver")
	if ar != null and ar.has_method("load_world_layer_or_null"):
		var s: PackedScene = ar.call("load_world_layer_or_null", tid, layer_name) as PackedScene
		if s != null:
			return s
	var p := "res://assets/3d/worlds/%s_%s.glb" % [tid, layer_name]
	if ResourceLoader.exists(p):
		var res: Variant = load(p)
		if res is PackedScene:
			return res as PackedScene
	return null


func _has_custom_world(tid: String) -> bool:
	return ResourceLoader.exists("res://assets/3d/worlds/%s_core.glb" % tid)


func _build_custom_world_scenery(scenery_root: Node3D, offtrack_root: Node3D) -> void:
	# Hide flat procedural ground visual while keeping Ground physics WorldBoundaryShape3D intact
	var gnd_mesh := get_node_or_null("GeneratedTrack/Ground/GroundMesh") as MeshInstance3D
	if gnd_mesh != null:
		gnd_mesh.visible = false

	var cw_root := Node3D.new()
	cw_root.name = "CustomWorld"
	_generated_root.add_child(cw_root)

	for layer_name: String in ["core", "mid", "detail"]:
		var packed := _load_world_layer(track_id, layer_name)
		if packed == null:
			continue
		var inst := packed.instantiate() as Node3D
		if inst == null:
			continue
		inst.name = "WorldLayer_%s" % layer_name
		inst.set_meta("world_layer", layer_name)
		cw_root.add_child(inst)
		# Register animated windmill blades, spinning cores/astrolabes/lighthouses & floating Jade Chamber
		var b_idx := 0
		for bn: Node in inst.find_children("Blades_*", "Node3D", true, false):
			var bn3 := bn as Node3D
			if bn3 != null and not bn3.name.begins_with("BladesWood_") and not bn3.name.begins_with("BladesSail_"):
				_animated_nodes.append({
					"node": bn3,
					"mode": "spin_z",
					"speed": 0.55 + float(b_idx % 3) * 0.12,
					"base_y": bn3.position.y,
					"amp": 0.0,
					"phase": float(b_idx) * 0.8,
				})
				b_idx += 1
		for sn: Node in inst.find_children("Spin_*", "Node3D", true, false):
			var sn3 := sn as Node3D
			if sn3 != null and sn3.get_child_count() > 0:
				_animated_nodes.append({
					"node": sn3,
					"mode": "spin_y",
					"speed": 0.45,
					"base_y": sn3.position.y,
					"amp": 0.0,
					"phase": 0.0,
				})
		for bobn: Node in inst.find_children("Bob_*", "Node3D", true, false):
			var bob3 := bobn as Node3D
			if bob3 != null and bob3.get_child_count() > 0:
				_animated_nodes.append({
					"node": bob3,
					"mode": "bob_y",
					"speed": 0.85,
					"base_y": bob3.position.y,
					"amp": 1.8,
					"phase": 0.0,
				})

	# Apply dual-scale anti-tiling shader to custom world terrain meshes
	_apply_terrain_shader_recursive(cw_root)
	# Spawn GPU-instanced CC0 Poly Haven nature & prop scatter if present
	_build_custom_world_scatter(cw_root, track_id)

	# Keep F1 racing trackside furniture (braking boards, corner tire stacks, billboards)
	var accent_col := Color.from_string(str(track_config.get("curb_primary", "#14B8A6")), Color("#14B8A6"))
	var secondary_col := Color.from_string(str(track_config.get("curb_secondary", "#F8FAFC")), Color("#F8FAFC"))
	TrackEnvironmentBuilder.build_f1_trackside_only(self, scenery_root, offtrack_root, _wall_offset, _baked_length, accent_col, secondary_col)


func _apply_terrain_shader_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var nm := String(mi.name)
		if nm.contains("MW_Water"):
			var sky_h := Color.from_string(str(track_config.get("sky_horizon", "#BAE6FD")), Color(0.73, 0.90, 0.99))
			mi.material_override = TrackMaterialLibrary.get_water_shader_material(str(track_config.get("biome", track_id)), sky_h)
			mi.set_meta("is_water_surface", true)
			return
		if nm.contains("MW_Terrain") and track_config.has("terrain") and track_config["terrain"] is Dictionary:
			mi.material_override = TrackMaterialLibrary.get_terrain_splat_material(track_id, track_config["terrain"] as Dictionary, true)
			mi.set_meta("is_terrain_splat", true)
			return
		var is_grass := nm.contains("MW_Grass")
		var is_cliff := nm.contains("MW_Cliff")
		if (is_grass or is_cliff) and ResourceLoader.exists("res://assets/shaders/terrain_detail.gdshader"):
			var sh: Shader = load("res://assets/shaders/terrain_detail.gdshader") as Shader
			if sh != null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
				var base_mat: Material = mi.get_active_material(0)
				if base_mat is StandardMaterial3D:
					var std := base_mat as StandardMaterial3D
					if std.albedo_texture != null:
						var sm := ShaderMaterial.new()
						sm.shader = sh
						sm.set_shader_parameter("albedo_tex", std.albedo_texture)
						sm.set_shader_parameter("albedo_tint", std.albedo_color)
						sm.set_shader_parameter("uv_scale_near", 1.0)
						sm.set_shader_parameter("uv_scale_far", 0.23 if is_grass else 0.27)
						sm.set_shader_parameter("normal_strength", 0.85 if is_grass else 1.15)
						sm.set_shader_parameter("roughness_val", std.roughness)
						sm.set_shader_parameter("macro_variation", 0.20 if is_grass else 0.16)
						if std.normal_texture != null:
							sm.set_shader_parameter("normal_tex", std.normal_texture)
							sm.set_shader_parameter("has_normal", true)
						else:
							sm.set_shader_parameter("has_normal", false)
						if std.roughness_texture != null:
							sm.set_shader_parameter("roughness_tex", std.roughness_texture)
							sm.set_shader_parameter("has_roughness", true)
						else:
							sm.set_shader_parameter("has_roughness", false)
						mi.material_override = sm
	for ch: Node in node.get_children():
		_apply_terrain_shader_recursive(ch)


func _find_first_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for ch: Node in node.get_children():
		var found := _find_first_mesh_instance(ch)
		if found != null:
			return found
	return null


func _is_foliage_species(key: String) -> bool:
	return key in [
		"pine_tree_01", "fir_tree_01", "island_tree_01", "tree_small_02",
		"sakura_tree_01", "autumn_tree_01", "jungle_palm_01", "jungle_canopy_01", "snow_pine_01",
		"shrub_sorrel_01", "fern_02", "dandelion_01", "grass_clump_01",
	]


func _is_small_scatter_species(key: String) -> bool:
	return key in ["shrub_sorrel_01", "fern_02", "dandelion_01", "wine_barrel_01", "grass_clump_01"]


func _build_custom_world_scatter(parent: Node3D, tid: String) -> void:
	var scatter_path := "res://data/worlds/%s_scatter.json" % tid
	if not FileAccess.file_exists(scatter_path):
		return
	var f := FileAccess.open(scatter_path, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed
	var scatter_root := Node3D.new()
	scatter_root.name = "WorldScatter"
	parent.add_child(scatter_root)

	for species_v: Variant in data.keys():
		var key := str(species_v)
		var items_v: Variant = data.get(species_v, [])
		if not (items_v is Array):
			continue
		var items: Array = items_v
		if items.is_empty():
			continue
		var glb_path := "res://assets/3d/nature/%s.glb" % key
		if not ResourceLoader.exists(glb_path):
			continue
		var packed := load(glb_path) as PackedScene
		if packed == null:
			continue
		var tmp := packed.instantiate()
		var mi_src := _find_first_mesh_instance(tmp)
		var mesh_res: Mesh = null
		if mi_src != null and mi_src.mesh != null:
			mesh_res = mi_src.mesh.duplicate(false) as Mesh
			var is_foliage := _is_foliage_species(key)
			for si: int in range(mesh_res.get_surface_count()):
				var surf_mat: Material = mi_src.get_active_material(si)
				if surf_mat == null:
					surf_mat = mesh_res.surface_get_material(si)
				if surf_mat is StandardMaterial3D:
					var dup_mat := (surf_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					var m_low := String(dup_mat.resource_name).to_lower()
					var has_alpha_mat := (
						dup_mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
						or m_low.contains("leaf")
						or m_low.contains("leaves")
						or m_low.contains("twig")
						or m_low.contains("needle")
						or m_low.contains("foliage")
						or m_low.contains("fern")
						or m_low.contains("dandelion")
						or m_low.contains("flower")
						or m_low.contains("shrub")
						or m_low.contains("petal")
						or m_low.contains("grass")
						or (is_foliage and m_low != "" and not m_low.contains("bark") and not m_low.contains("trunk") and not m_low.contains("stem") and not m_low.contains("wood"))
					)
					if has_alpha_mat:
						dup_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
						dup_mat.alpha_scissor_threshold = 0.42
						dup_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
					mesh_res.surface_set_material(si, dup_mat)
		tmp.free()
		if mesh_res == null:
			continue

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh_res
		mm.instance_count = items.size()
		for i: int in range(items.size()):
			var entry_v: Variant = items[i]
			if not (entry_v is Array):
				continue
			var e: Array = entry_v
			if e.size() < 5:
				continue
			var pos := Vector3(float(e[0]), float(e[1]), float(e[2]))
			var yaw := float(e[3])
			var sc := float(e[4])
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), pos))

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "WorldScatter_%s" % key
		mmi.multimesh = mm
		mmi.set_meta("scatter_species", key)
		mmi.set_meta("scatter_small", _is_small_scatter_species(key))
		mmi.visibility_range_end = 0.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if _is_small_scatter_species(key) else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		scatter_root.add_child(mmi)


func _apply_world_layer_lod(cw_node: Node3D, landmark_detail: String, landmark_shadows: bool) -> void:
	var layer_name := str(cw_node.get_meta("world_layer", "core"))
	var vis := true
	if landmark_detail == "essential":
		vis = (layer_name == "core")
	elif landmark_detail == "standard":
		vis = (layer_name == "core" or layer_name == "mid")
	else:
		vis = true
	cw_node.visible = vis
	if vis:
		_set_world_layer_shadows(cw_node, landmark_shadows and layer_name != "detail")


func _set_world_layer_shadows(node: Node, allow_shadow: bool) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var is_terrain := String(mi.name).contains("MW_Terrain") or String(mi.name).contains("MW_Grass") or String(mi.name).contains("MW_Cliff") or String(mi.name).contains("MW_Water") or String(mi.name).contains("MW_Lava")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (allow_shadow and not is_terrain) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ch: Node in node.get_children():
		_set_world_layer_shadows(ch, allow_shadow)


func _apply_graphics_recursive(
	node: Node,
	foliage_density: float,
	crowd_density: float,
	clouds_mode: String,
	aurora_enabled: bool,
	landmark_detail: String = "full",
	landmark_cull_dist: float = 1250.0,
	landmark_shadows: bool = true,
	use_hdri: bool = true,
	volumetric_floodlights: bool = true,
	reflection_probes: bool = true
) -> void:
	if node is ReflectionProbe:
		(node as ReflectionProbe).visible = reflection_probes
		return
	if node is Node3D and node.has_meta("world_layer"):
		_apply_world_layer_lod(node as Node3D, landmark_detail, landmark_shadows)
		for smi: Node in node.find_children("*", "MeshInstance3D", true, false):
			if bool(smi.get_meta("is_terrain_splat", false)):
				var mat_s := (smi as MeshInstance3D).material_override
				if mat_s is ShaderMaterial:
					(mat_s as ShaderMaterial).set_shader_parameter("rock_triplanar", landmark_detail != "essential")
			elif bool(smi.get_meta("is_water_surface", false)):
				var mat_w := (smi as MeshInstance3D).material_override
				if mat_w is ShaderMaterial:
					(mat_w as ShaderMaterial).set_shader_parameter("animate_waves", landmark_detail != "essential")
		return
	if node is Node3D and node.has_meta("detail_tier"):
		var tier := str(node.get_meta("detail_tier"))
		var tier_idx := int(node.get_meta("detail_idx", 0))
		var vis := true
		match landmark_detail:
			"essential":
				if tier == "detail":
					vis = false
				elif tier == "major" and (tier_idx % 2 == 1):
					vis = false
			"standard":
				if tier == "detail" and (tier_idx % 2 == 1):
					vis = false
		(node as Node3D).visible = vis
		if vis:
			var allow_sh := landmark_shadows and bool(node.get_meta("allow_shadow", false))
			var cull_mult := 1.75 if tier == "hero" else (1.0 if tier == "major" else 0.55)
			_apply_landmark_mesh_lod(node, landmark_cull_dist * cull_mult, allow_sh)
	if node is MultiMeshInstance3D:
		var mmi := node as MultiMeshInstance3D
		if mmi.multimesh != null:
			var total := mmi.multimesh.instance_count
			var n_name := String(node.name)
			if n_name == "CloudLayer":
				if clouds_mode == "off" or use_hdri:
					mmi.visible = false
					mmi.multimesh.visible_instance_count = 0
				elif clouds_mode == "simple":
					mmi.visible = true
					mmi.multimesh.visible_instance_count = maxi(1, int(round(float(total) * 0.45))) if total > 0 else 0
				else:
					mmi.visible = true
					mmi.multimesh.visible_instance_count = -1
			elif n_name.begins_with("WorldScatter_"):
				var is_small := bool(mmi.get_meta("scatter_small", false))
				if foliage_density >= 0.999:
					mmi.multimesh.visible_instance_count = -1
				else:
					mmi.multimesh.visible_instance_count = maxi(1, int(round(float(total) * foliage_density))) if total > 0 else 0
				mmi.visibility_range_end = 0.0
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (landmark_shadows and not is_small) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif (
				n_name.begins_with("TreeTrunks_")
				or n_name.begins_with("TreeCanopies_")
				or n_name == "BiomeBushes"
				or n_name == "BiomeRocks"
			):
				if foliage_density >= 0.999:
					mmi.multimesh.visible_instance_count = -1
				else:
					mmi.multimesh.visible_instance_count = maxi(1, int(round(float(total) * foliage_density))) if total > 0 else 0
			elif n_name == "SpectatorCrowd" or n_name.begins_with("SideSpectators"):
				if crowd_density >= 0.999:
					mmi.multimesh.visible_instance_count = -1
				else:
					mmi.multimesh.visible_instance_count = maxi(1, int(round(float(total) * crowd_density))) if total > 0 else 0
	if node is OmniLight3D and bool(node.get_meta("floodlight_omni", false)):
		(node as OmniLight3D).visible = (landmark_detail != "essential")
	if node is MeshInstance3D and bool(node.get_meta("floodlight_beam", false)):
		(node as MeshInstance3D).visible = volumetric_floodlights
	if String(node.name).begins_with("AuroraRibbon_"):
		if node is Node3D:
			(node as Node3D).visible = aurora_enabled
	for child: Node in node.get_children():
		_apply_graphics_recursive(child, foliage_density, crowd_density, clouds_mode, aurora_enabled, landmark_detail, landmark_cull_dist, landmark_shadows, use_hdri, volumetric_floodlights, reflection_probes)


func _apply_landmark_mesh_lod(node: Node, cull_end: float, allow_shadow: bool) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.visibility_range_end = cull_end
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if allow_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ch: Node in node.get_children():
		_apply_landmark_mesh_lod(ch, cull_end, allow_shadow)


func _load_landmark_scene(key: String) -> PackedScene:
	if key == "":
		return null
	if _landmark_scene_cache.has(key):
		return _landmark_scene_cache[key] as PackedScene
	var ar := get_node_or_null("/root/AssetResolver")
	if ar != null and ar.has_method("load_landmark_scene_or_null"):
		var s: PackedScene = ar.call("load_landmark_scene_or_null", key) as PackedScene
		if s != null:
			_landmark_scene_cache[key] = s
			return s
	var p := "res://assets/3d/landmarks/%s.glb" % key
	if ResourceLoader.exists(p):
		var res: Variant = load(p)
		if res is PackedScene:
			_landmark_scene_cache[key] = res as PackedScene
			return res as PackedScene
	return null


func _spawn_landmark(
	parent: Node3D,
	key: String,
	xf: Transform3D,
	scale_v: Vector3 = Vector3.ONE,
	detail_tier: String = "major",
	tier_idx: int = 0,
	allow_shadow: bool = false,
	anim_spec: Dictionary = {}
) -> Node3D:
	var packed := _load_landmark_scene(key)
	if packed == null:
		return null
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return null
	inst.name = "%s_%d" % [key, tier_idx]
	inst.transform = Transform3D(xf.basis.scaled(scale_v), xf.origin)
	inst.set_meta("detail_tier", detail_tier)
	inst.set_meta("detail_idx", tier_idx)
	inst.set_meta("allow_shadow", allow_shadow)
	parent.add_child(inst)

	if not anim_spec.is_empty():
		var target_node_name := str(anim_spec.get("child", ""))
		var anim_target: Node3D = inst if target_node_name == "" else (inst.find_child(target_node_name, true, false) as Node3D)
		if anim_target != null:
			var entry := {
				"node": anim_target,
				"mode": str(anim_spec.get("mode", "spin_y")),
				"speed": float(anim_spec.get("speed", 0.6)),
				"base_y": anim_target.position.y,
				"amp": float(anim_spec.get("amp", 1.2)),
				"phase": float(tier_idx) * 1.1,
			}
			_animated_nodes.append(entry)
	return inst


func _clear_generated() -> void:
	_animated_nodes.clear()
	_road_mesh_inst = null
	_pit_mesh_inst = null
	_road_shader_mat = null
	_pit_shader_mat = null
	_current_wetness = 0.0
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
	_build_ai_speed_profile()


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
	mesh_inst.name = "GroundMesh"
	var plane := PlaneMesh.new()
	plane.size = Vector2(3600.0, 3600.0)
	mesh_inst.mesh = plane
	mesh_inst.position = Vector3(center_x, -0.05, center_z)
	var biome := str(track_config.get("biome", track_id))
	var gnd_col := Color.from_string(str(track_config.get("ground_color", "#3F6212")), Color(0.25, 0.38, 0.07))
	var gnd_rough := float(track_config.get("ground_roughness", 0.95))
	mesh_inst.material_override = TrackMaterialLibrary.get_ground_material(biome, gnd_col, gnd_rough)
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground_body.add_child(mesh_inst)
	_generated_root.add_child(ground_body)


func _build_road_curbs_and_barriers() -> void:
	var curve := path_node.curve
	if curve == null or curve.point_count < 3:
		return

	var step_m := 3.0
	var count := maxi(48, int(round(_baked_length / step_m)))
	var half_road := _track_width * 0.5
	var curb_w := 1.4
	var curb_h := 0.11
	var wall_w := 0.7
	var wall_h := 1.4

	var st_road := SurfaceTool.new()
	st_road.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_lines := SurfaceTool.new()
	st_lines.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_curb_a := SurfaceTool.new()
	st_curb_a.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_curb_b := SurfaceTool.new()
	st_curb_b.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_drs := SurfaceTool.new()
	st_drs.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_wall := SurfaceTool.new()
	st_wall.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_fence := SurfaceTool.new()
	st_fence.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_pit_road := SurfaceTool.new()
	st_pit_road.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_pit_divider := SurfaceTool.new()
	st_pit_divider.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_runoff := SurfaceTool.new()
	st_runoff.begin(Mesh.PRIMITIVE_TRIANGLES)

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

	var fence_posts: Array[Transform3D] = []
	var accum_v := 0.0
	for i: int in range(count):
		var a: Dictionary = samples[i]
		var b: Dictionary = samples[(i + 1) % count]
		var pa: Vector3 = a["pos"]
		var pb: Vector3 = b["pos"]
		var ra: Vector3 = a["right"]
		var rb: Vector3 = b["right"]
		var fa: Vector3 = a["fwd"]
		var ta: float = a["t"]
		var seg_m := pa.distance_to(pb)
		var v0 := accum_v / 12.0
		accum_v += seg_m
		var v1 := accum_v / 12.0

		# Асфальт с UV-развёрткой (зерно + прорезиненная траектория)
		_add_quad_uv(
			st_road,
			pa - ra * half_road + Vector3(0, 0.02, 0),
			pa + ra * half_road + Vector3(0, 0.02, 0),
			pb + rb * half_road + Vector3(0, 0.02, 0),
			pb - rb * half_road + Vector3(0, 0.02, 0),
			Vector3.UP,
			Vector2(0.0, v0),
			Vector2(1.0, v0),
			Vector2(1.0, v1),
			Vector2(0.0, v1)
		)

		var in_pit_span := _in_wrapped_range(ta, 0.905, 0.110)
		var in_pit_wall_span := _in_wrapped_range(ta, 0.940, 0.080)

		# Чёткие белые границы трассы
		_add_quad(
			st_lines,
			pa - ra * (half_road - 0.04) + Vector3(0, 0.032, 0),
			pa - ra * (half_road - 0.24) + Vector3(0, 0.032, 0),
			pb - rb * (half_road - 0.24) + Vector3(0, 0.032, 0),
			pb - rb * (half_road - 0.04) + Vector3(0, 0.032, 0),
			Vector3.UP
		)
		if not in_pit_span:
			_add_quad(
				st_lines,
				pa + ra * (half_road - 0.24) + Vector3(0, 0.032, 0),
				pa + ra * (half_road - 0.04) + Vector3(0, 0.032, 0),
				pb + rb * (half_road - 0.04) + Vector3(0, 0.032, 0),
				pb + rb * (half_road - 0.24) + Vector3(0, 0.032, 0),
				Vector3.UP
			)

		# Полоса DRS на полотне
		if is_in_drs_zone(ta):
			_add_quad(
				st_drs,
				pa - ra * (half_road * 0.58) + Vector3(0, 0.042, 0),
				pa - ra * (half_road * 0.42) + Vector3(0, 0.042, 0),
				pb - rb * (half_road * 0.42) + Vector3(0, 0.042, 0),
				pb - rb * (half_road * 0.58) + Vector3(0, 0.042, 0),
				Vector3.UP
			)
			_add_quad(
				st_drs,
				pa + ra * (half_road * 0.42) + Vector3(0, 0.042, 0),
				pa + ra * (half_road * 0.58) + Vector3(0, 0.042, 0),
				pb + rb * (half_road * 0.58) + Vector3(0, 0.042, 0),
				pb + rb * (half_road * 0.42) + Vector3(0, 0.042, 0),
				Vector3.UP
			)

		# Объёмные 3D-поребрики со скошенным профилем 0.11 м (чередование цветов по 2 шага = 6м)
		var curb_st := st_curb_a if ((i / 2) % 2 == 0) else st_curb_b
		var mid_w := half_road + curb_w * 0.45
		var outer_w := half_road + curb_w
		# Левый поребрик
		_add_quad(
			curb_st,
			pa - ra * half_road + Vector3(0, 0.025, 0),
			pa - ra * mid_w + Vector3(0, curb_h, 0),
			pb - rb * mid_w + Vector3(0, curb_h, 0),
			pb - rb * half_road + Vector3(0, 0.025, 0),
			Vector3.UP
		)
		_add_quad(
			curb_st,
			pa - ra * mid_w + Vector3(0, curb_h, 0),
			pa - ra * outer_w + Vector3(0, 0.03, 0),
			pb - rb * outer_w + Vector3(0, 0.03, 0),
			pb - rb * mid_w + Vector3(0, curb_h, 0),
			Vector3.UP
		)
		# Правый поребрик (только вне пит-лейна)
		if not in_pit_span:
			_add_quad(
				curb_st,
				pa + ra * half_road + Vector3(0, 0.025, 0),
				pa + ra * mid_w + Vector3(0, curb_h, 0),
				pb + rb * mid_w + Vector3(0, curb_h, 0),
				pb + rb * half_road + Vector3(0, 0.025, 0),
				Vector3.UP
			)
			_add_quad(
				curb_st,
				pa + ra * mid_w + Vector3(0, curb_h, 0),
				pa + ra * outer_w + Vector3(0, 0.03, 0),
				pb + rb * outer_w + Vector3(0, 0.03, 0),
				pb + rb * mid_w + Vector3(0, curb_h, 0),
				Vector3.UP
			)

		# Зоны вылета / гравийные ловушки между поребриком и отбойником
		var runoff_in := outer_w - 0.06
		var runoff_out := _wall_offset + 0.35
		if runoff_out > runoff_in:
			_add_quad_uv(
				st_runoff,
				pa - ra * runoff_out + Vector3(0, 0.010, 0),
				pa - ra * runoff_in + Vector3(0, 0.010, 0),
				pb - rb * runoff_in + Vector3(0, 0.010, 0),
				pb - rb * runoff_out + Vector3(0, 0.010, 0),
				Vector3.UP,
				Vector2(0.0, v0),
				Vector2(1.0, v0),
				Vector2(1.0, v1),
				Vector2(0.0, v1)
			)
			if not in_pit_span:
				_add_quad_uv(
					st_runoff,
					pa + ra * runoff_in + Vector3(0, 0.010, 0),
					pa + ra * runoff_out + Vector3(0, 0.010, 0),
					pb + rb * runoff_out + Vector3(0, 0.010, 0),
					pb + rb * runoff_in + Vector3(0, 0.010, 0),
					Vector3.UP,
					Vector2(0.0, v0),
					Vector2(1.0, v0),
					Vector2(1.0, v1),
					Vector2(0.0, v1)
				)

		# Полотно пит-лейна и пит-уолл справа на [0.905, 0.110]
		if in_pit_span:
			var pit_in_a := _pit_inner_x(ta, half_road)
			var pit_in_b := _pit_inner_x(fposmod(ta + 1.0 / float(count), 1.0), half_road)
			var pit_out_a := _pit_outer_x(ta)
			var pit_out_b := _pit_outer_x(fposmod(ta + 1.0 / float(count), 1.0))
			_add_quad_uv(
				st_pit_road,
				pa + ra * pit_in_a + Vector3(0, 0.018, 0),
				pa + ra * pit_out_a + Vector3(0, 0.018, 0),
				pb + rb * pit_out_b + Vector3(0, 0.018, 0),
				pb + rb * pit_in_b + Vector3(0, 0.018, 0),
				Vector3.UP,
				Vector2(0.0, v0),
				Vector2(1.0, v0),
				Vector2(1.0, v1),
				Vector2(0.0, v1)
			)
			# Пит-уолл между основной трассой и пит-лейном
			if in_pit_wall_span:
				_add_barrier_segment(st_wall, collider_body, pa, pb, ra, rb, 9.6, 0.75, 1.1, 1.0, v0, v1)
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
			_add_barrier_segment_tapered(st_wall, collider_body, pa, pb, ra, rb, off_a, off_b, wall_w, wall_h, side, v0, v1)

			# Верхняя сетка безопасности над отбойником + опоры каждые 9 м
			var f_a := pa + ra * ((off_a + wall_w * 0.5) * side)
			var f_b := pb + rb * ((off_b + wall_w * 0.5) * side)
			_add_quad(
				st_fence,
				f_a + Vector3(0, wall_h, 0),
				f_b + Vector3(0, wall_h, 0),
				f_b + Vector3(0, wall_h + 1.4, 0),
				f_a + Vector3(0, wall_h + 1.4, 0),
				-ra * side
			)
			if i % 3 == 0:
				var p_basis := Basis.looking_at(fa, Vector3.UP)
				fence_posts.append(Transform3D(p_basis, f_a + Vector3(0, wall_h + 0.7, 0)))

	var biome := str(track_config.get("biome", track_id))
	var accent_col := Color.from_string(str(track_config.get("curb_primary", "#DC2626")), Color.RED)
	var wall_col := Color.from_string(str(track_config.get("wall_color", "#CBD5E1")), Color.LIGHT_GRAY)
	var asphalt_n := TrackMaterialLibrary.get_asphalt_normal_texture()

	st_road.generate_tangents()
	st_pit_road.generate_tangents()
	st_runoff.generate_tangents()
	st_wall.generate_tangents()

	_base_asphalt_color = Color.from_string(str(track_config.get("asphalt_color", "#262930")), Color(0.15, 0.16, 0.19))
	var asphalt_pbr := TrackMaterialLibrary.get_asphalt_pbr_set()
	var asphalt_alb: Texture2D = asphalt_pbr["albedo"] if asphalt_pbr.has("albedo") else _get_asphalt_texture()
	var asphalt_nrm: Texture2D = asphalt_pbr["normal"] if asphalt_pbr.has("normal") else asphalt_n
	var road_col := _base_asphalt_color.lerp(Color.WHITE, 0.55) if asphalt_pbr.has("albedo") else _base_asphalt_color
	var pit_col := _base_asphalt_color.darkened(0.08).lerp(Color.WHITE, 0.50) if asphalt_pbr.has("albedo") else _base_asphalt_color.darkened(0.08)
	_dry_road_color = road_col
	_dry_pit_color = pit_col
	_dry_road_roughness = 1.0 if asphalt_pbr.has("roughness") else 0.85
	_dry_pit_roughness = 1.0 if asphalt_pbr.has("roughness") else 0.82
	_road_mat = _finalize_mesh(st_road, "RoadMesh", road_col, 0.85, asphalt_alb, false)
	_road_mat.normal_enabled = true
	_road_mat.normal_texture = asphalt_nrm
	_road_mat.normal_scale = 0.55 if asphalt_pbr.has("normal") else 0.32
	if asphalt_pbr.has("roughness"):
		_road_mat.roughness_texture = asphalt_pbr["roughness"] as Texture2D
		_road_mat.roughness = 1.0
	_pit_lane_mat = _finalize_mesh(st_pit_road, "PitLaneRoadMesh", pit_col, 0.82, asphalt_alb, false)
	_pit_lane_mat.normal_enabled = true
	_pit_lane_mat.normal_texture = asphalt_nrm
	_pit_lane_mat.normal_scale = 0.50 if asphalt_pbr.has("normal") else 0.30
	if asphalt_pbr.has("roughness"):
		_pit_lane_mat.roughness_texture = asphalt_pbr["roughness"] as Texture2D
		_pit_lane_mat.roughness = 1.0
	_road_mesh_inst = _generated_root.get_node_or_null("RoadMesh") as MeshInstance3D
	_pit_mesh_inst = _generated_root.get_node_or_null("PitLaneRoadMesh") as MeshInstance3D
	var sky_tint := Color.from_string(str(track_config.get("sky_horizon", "#BAE6FD")), Color(0.65, 0.78, 0.92))
	var rgh_tex: Texture2D = asphalt_pbr["roughness"] if asphalt_pbr.has("roughness") else null
	_road_shader_mat = TrackMaterialLibrary.create_road_shader_material(
		road_col,
		_dry_road_roughness,
		asphalt_alb,
		asphalt_nrm,
		_road_mat.normal_scale,
		rgh_tex,
		sky_tint,
		false
	)
	_pit_shader_mat = TrackMaterialLibrary.create_road_shader_material(
		pit_col,
		_dry_pit_roughness,
		asphalt_alb,
		asphalt_nrm,
		_pit_lane_mat.normal_scale,
		rgh_tex,
		sky_tint,
		true
	)

	var runoff_inst := MeshInstance3D.new()
	runoff_inst.name = "RunoffMesh"
	runoff_inst.mesh = st_runoff.commit()
	runoff_inst.material_override = TrackMaterialLibrary.get_runoff_material(biome)
	runoff_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_generated_root.add_child(runoff_inst)

	_finalize_mesh(st_lines, "TrackLinesMesh", Color(0.94, 0.96, 0.98), 0.55, null, false)
	_finalize_mesh(st_pit_divider, "PitDividerMesh", Color(0.95, 0.85, 0.35), 0.55, null, false)
	_finalize_mesh(st_curb_a, "CurbPrimaryMesh", accent_col, 0.7, null, false)
	_finalize_mesh(st_curb_b, "CurbSecondaryMesh", Color.from_string(str(track_config.get("curb_secondary", "#F8FAFC")), Color.WHITE), 0.7, null, false)
	var drs_mat := _finalize_mesh(st_drs, "DRSLinesMesh", Color("#22C55E"), 0.42, null, false)
	var drs_tod := str(track_config.get("time_of_day", "day"))
	drs_mat.emission_enabled = true
	drs_mat.emission = Color("#22C55E")
	drs_mat.emission_energy_multiplier = 1.65 if (drs_tod in ["night", "dusk"]) else 0.55

	var barrier_inst := MeshInstance3D.new()
	barrier_inst.name = "BarrierMesh"
	barrier_inst.mesh = st_wall.commit()
	barrier_inst.material_override = TrackMaterialLibrary.get_barrier_material(wall_col, accent_col)
	_generated_root.add_child(barrier_inst)

	var fence_mat := _finalize_mesh(st_fence, "CatchFenceMesh", Color(0.12, 0.14, 0.18, 0.28), 0.5, null, false)
	fence_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	if not fence_posts.is_empty():
		var pm := MultiMesh.new()
		pm.transform_format = MultiMesh.TRANSFORM_3D
		var p_box := BoxMesh.new()
		p_box.size = Vector3(0.16, 1.5, 0.16)
		pm.mesh = p_box
		pm.instance_count = fence_posts.size()
		for k: int in range(fence_posts.size()):
			pm.set_instance_transform(k, fence_posts[k])
		var p_mmi := MultiMeshInstance3D.new()
		p_mmi.name = "FencePostsMultiMesh"
		p_mmi.multimesh = pm
		p_mmi.material_override = _make_mat(Color(0.45, 0.50, 0.58), 0.45)
		p_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_generated_root.add_child(p_mmi)

	_build_sponsor_arches()
	_build_pit_garages()


func _add_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, norm: Vector3) -> void:
	if (p2 - p0).cross(p1 - p0).dot(norm) < 0.0:
		st.set_normal(norm)
		st.add_vertex(p0)
		st.set_normal(norm)
		st.add_vertex(p3)
		st.set_normal(norm)
		st.add_vertex(p2)

		st.set_normal(norm)
		st.add_vertex(p0)
		st.set_normal(norm)
		st.add_vertex(p2)
		st.set_normal(norm)
		st.add_vertex(p1)
	else:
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


func _add_quad_uv(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	norm: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	uv3: Vector2
) -> void:
	if (p2 - p0).cross(p1 - p0).dot(norm) < 0.0:
		st.set_normal(norm)
		st.set_uv(uv0)
		st.add_vertex(p0)
		st.set_normal(norm)
		st.set_uv(uv3)
		st.add_vertex(p3)
		st.set_normal(norm)
		st.set_uv(uv2)
		st.add_vertex(p2)

		st.set_normal(norm)
		st.set_uv(uv0)
		st.add_vertex(p0)
		st.set_normal(norm)
		st.set_uv(uv2)
		st.add_vertex(p2)
		st.set_normal(norm)
		st.set_uv(uv1)
		st.add_vertex(p1)
	else:
		st.set_normal(norm)
		st.set_uv(uv0)
		st.add_vertex(p0)
		st.set_normal(norm)
		st.set_uv(uv1)
		st.add_vertex(p1)
		st.set_normal(norm)
		st.set_uv(uv2)
		st.add_vertex(p2)

		st.set_normal(norm)
		st.set_uv(uv0)
		st.add_vertex(p0)
		st.set_normal(norm)
		st.set_uv(uv2)
		st.add_vertex(p2)
		st.set_normal(norm)
		st.set_uv(uv3)
		st.add_vertex(p3)


func _finalize_mesh(st: SurfaceTool, node_name: String, color: Color, roughness: float, albedo_tex: Texture2D = null, cast_shadow_enabled: bool = true) -> StandardMaterial3D:
	var mesh := st.commit()
	var inst := MeshInstance3D.new()
	inst.name = node_name
	inst.mesh = mesh
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow_enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if albedo_tex != null:
		mat.albedo_texture = albedo_tex
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	inst.material_override = mat
	_generated_root.add_child(inst)
	return mat


static func _get_asphalt_texture() -> ImageTexture:
	if _cached_asphalt_tex != null:
		return _cached_asphalt_tex
	var w := 256
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y: int in range(h):
		for x: int in range(w):
			var u := float(x) / float(w)
			var hash_v := ((x * 73856093) ^ (y * 19349663) ^ ((x + y) * 83492791)) & 255
			var grain := 0.88 + (float(hash_v) / 255.0) * 0.14
			# Прорезиненная гоночная траектория + мягкое затемнение краёв полотна
			var center_dist := absf(u - 0.5)
			var groove := 1.0 - maxf(0.0, 1.0 - center_dist / 0.26) * 0.20
			var edge_shade := 1.0 - clampf((center_dist - 0.36) / 0.14, 0.0, 1.0) * 0.14
			var agg := 1.0 if ((hash_v & 31) > 2) else 0.90
			var lum := clampf(grain * groove * edge_shade * agg, 0.60, 1.0)
			img.set_pixel(x, y, Color(lum, lum, lum, 1.0))
	img.generate_mipmaps()
	_cached_asphalt_tex = ImageTexture.create_from_image(img)
	return _cached_asphalt_tex


static func _get_checker_texture() -> ImageTexture:
	if _cached_checker_tex != null:
		return _cached_checker_tex
	var w := 64
	var h := 16
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y: int in range(h):
		for x: int in range(w):
			var cell := ((x / 4) + (y / 4)) % 2
			var c := Color(0.95, 0.96, 0.98) if cell == 0 else Color(0.08, 0.09, 0.12)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	_cached_checker_tex = ImageTexture.create_from_image(img)
	return _cached_checker_tex


func _build_sponsor_arches() -> void:
	var accent_col := Color.from_string(str(track_config.get("curb_primary", "#DC2626")), Color.RED)
	var arch_mat := _make_mat(accent_col, 0.50)
	var pillar_mat := _make_mat(Color(0.16, 0.19, 0.25), 0.65)
	var span_w := (_wall_offset + 1.0) * 2.0
	var concrete_mat := _make_mat(Color(0.36, 0.39, 0.44), 0.90)
	var trim_led_mat := _make_mat(accent_col, 0.25, 1.3)
	var arch_ts: Array[float] = [0.25, 0.52, 0.78]
	for idx: int in range(arch_ts.size()):
		var t_pos := arch_ts[idx]
		var xf := get_transform_at_progress(t_pos)
		var arch := Node3D.new()
		arch.name = "SponsorArch_%d" % idx
		arch.transform = xf
		_generated_root.add_child(arch)
		for sx: float in [-1.0, 1.0]:
			var px := (_wall_offset + 0.5) * sx
			_add_box_part(arch, Vector3(1.35, 0.75, 1.35), Vector3(px, 0.38, 0.0), concrete_mat)
			_add_box_part(arch, Vector3(0.68, 6.2, 0.68), Vector3(px, 3.1, 0.0), pillar_mat)
			_add_box_part(arch, Vector3(0.35, 5.4, 0.35), Vector3(px - sx * 0.55, 3.4, 0.0), pillar_mat)
		_add_box_part(arch, Vector3(span_w, 1.35, 1.15), Vector3(0.0, 6.05, 0.0), arch_mat)
		_add_box_part(arch, Vector3(span_w + 0.4, 0.22, 1.42), Vector3(0.0, 6.82, 0.0), pillar_mat)
		_add_box_part(arch, Vector3(span_w + 0.2, 0.14, 1.28), Vector3(0.0, 5.32, 0.0), trim_led_mat)
		for side_z: float in [0.62, -0.62]:
			var lbl := Label3D.new()
			lbl.text = "TEYVAT RACING CLUB • %s" % str(track_config.get("nation", "TEYVAT")).to_upper()
			lbl.font_size = 64
			lbl.pixel_size = 0.014
			lbl.position = Vector3(0.0, 6.05, side_z)
			if side_z < 0.0:
				lbl.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			lbl.modulate = Color("#FEF08A")
			arch.add_child(lbl)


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


func _add_barrier_segment(st_wall: SurfaceTool, collider_body: StaticBody3D, pa: Vector3, pb: Vector3, ra: Vector3, rb: Vector3, offset: float, wall_w: float, wall_h: float, side: float, v0: float = 0.0, v1: float = 1.0) -> void:
	_add_barrier_segment_tapered(st_wall, collider_body, pa, pb, ra, rb, offset, offset, wall_w, wall_h, side, v0, v1)


func _add_barrier_segment_tapered(st_wall: SurfaceTool, collider_body: StaticBody3D, pa: Vector3, pb: Vector3, ra: Vector3, rb: Vector3, off_a: float, off_b: float, wall_w: float, wall_h: float, side: float, v0: float = 0.0, v1: float = 1.0) -> void:
	var inner_a := pa + ra * (off_a * side)
	var inner_b := pb + rb * (off_b * side)
	var outer_a := pa + ra * ((off_a + wall_w) * side)
	var outer_b := pb + rb * ((off_b + wall_w) * side)
	var top_off := Vector3(0, wall_h, 0)
	var inward_norm := -ra * side

	if side < 0.0:
		_add_quad_uv(st_wall, inner_a, inner_b, inner_b + top_off, inner_a + top_off, inward_norm, Vector2(v0, 0.0), Vector2(v1, 0.0), Vector2(v1, 1.0), Vector2(v0, 1.0))
		_add_quad_uv(st_wall, outer_a + top_off, inner_a + top_off, inner_b + top_off, outer_b + top_off, Vector3.UP, Vector2(v0, 0.92), Vector2(v0, 0.98), Vector2(v1, 0.98), Vector2(v1, 0.92))
	else:
		_add_quad_uv(st_wall, inner_b, inner_a, inner_a + top_off, inner_b + top_off, inward_norm, Vector2(v1, 0.0), Vector2(v0, 0.0), Vector2(v0, 1.0), Vector2(v1, 1.0))
		_add_quad_uv(st_wall, inner_a + top_off, outer_a + top_off, outer_b + top_off, inner_b + top_off, Vector3.UP, Vector2(v0, 0.92), Vector2(v0, 0.98), Vector2(v1, 0.98), Vector2(v1, 0.92))

	var seg_dir := (inner_b - inner_a)
	var seg_len := seg_dir.length()
	if seg_len > 0.2:
		var seg_fwd := seg_dir.normalized()
		var seg_right := seg_fwd.cross(Vector3.UP).normalized()
		var seg_center := (inner_a + inner_b) * 0.5 + seg_right * (wall_w * 0.5 * side) + Vector3(0, wall_h * 0.5, 0)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(wall_w, wall_h + 1.0, seg_len + 0.10)
		col.shape = box
		var basis := Basis.looking_at(seg_fwd, Vector3.UP)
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
	dark_mat.albedo_color = Color(0.06, 0.07, 0.10)
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.18, 0.21, 0.26)
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.16, 0.36, 0.58, 0.85)
	glass_mat.metallic = 0.65
	glass_mat.roughness = 0.12
	var bay_led_mat := _make_mat(Color(0.92, 0.96, 1.0), 0.2, 1.8)
	var screen_mat := _make_mat(Color("#38BDF8"), 0.2, 2.2)
	var rack_soft_mat := _make_mat(Color("#EF4444"), 0.6)
	var rack_med_mat := _make_mat(Color("#FACC15"), 0.6)
	var rack_hard_mat := _make_mat(Color("#E2E8F0"), 0.6)

	var start_t := 0.955
	var step_t := 0.014
	for i: int in range(mini(9, teams.size())):
		var t_dict: Dictionary = teams[i]
		var tid := str(t_dict.get("id", "team_%d" % i))
		var t_name := str(t_dict.get("name", tid.to_upper()))
		var colors: Dictionary = t_dict.get("colors", {})
		var c_prim := Color.from_string(str(colors.get("primary", "#2563EB")), Color.BLUE)
		var c_sec := Color.from_string(str(colors.get("secondary", "#FACC15")), Color.YELLOW)

		var t_pos := fposmod(start_t + float(i) * step_t, 1.0)
		var xf := get_transform_at_progress(t_pos)

		# 2-этажное здание бокса команды справа от пит-лейна (+24..30м)
		var garage := Node3D.new()
		garage.name = "PitGarage_%s" % tid
		garage.transform = xf
		_generated_root.add_child(garage)

		var prim_mat := StandardMaterial3D.new()
		prim_mat.albedo_color = c_prim
		var sec_mat := StandardMaterial3D.new()
		sec_mat.albedo_color = c_sec

		# 1-й этаж: каркас, въезд в бокс и внутреннее освещение LED
		_add_box_part(garage, Vector3(6.4, 4.4, 16.0), Vector3(27.2, 2.2, 0.0), wall_mat)
		_add_box_part(garage, Vector3(0.45, 3.3, 11.2), Vector3(23.95, 1.65, 0.0), dark_mat, false)
		_add_box_part(garage, Vector3(0.15, 0.18, 10.6), Vector3(23.82, 3.22, 0.0), bay_led_mat, false)

		# 2-й этаж: VIP-ложа с панорамным остеклением и ограждением крыши
		var vip_deck := _add_box_ret(garage, "VIPDeck", Vector3(6.0, 3.1, 15.8), Vector3(27.4, 5.95, 0.0), wall_mat)
		vip_deck.get_child_count()
		_add_box_ret(garage, "VIPWindows", Vector3(0.25, 1.9, 13.8), Vector3(24.3, 6.0, 0.0), glass_mat)
		_add_box_part(garage, Vector3(0.16, 0.55, 15.6), Vector3(24.0, 7.75, 0.0), wall_mat)

		# Козырёк в ливрее и табличка команды Label3D
		_add_box_part(garage, Vector3(2.4, 0.55, 16.2), Vector3(23.1, 4.25, 0.0), prim_mat)
		_add_box_part(garage, Vector3(0.32, 0.45, 16.2), Vector3(21.9, 4.25, 0.0), sec_mat, false)
		var g_lbl := Label3D.new()
		g_lbl.text = t_name.to_upper()
		g_lbl.font_size = 42
		g_lbl.pixel_size = 0.012
		g_lbl.rotation_degrees = Vector3(0.0, -90.0, 0.0)
		g_lbl.position = Vector3(21.70, 4.25, 0.0)
		g_lbl.modulate = Color.WHITE
		garage.add_child(g_lbl)

		# Стойки запасных шин (Soft/Med/Hard) и 3 механика у бокса
		var rack_mats: Array[Material] = [rack_soft_mat, rack_med_mat, rack_hard_mat]
		for rk: int in range(3):
			_add_cyl_part(garage, 0.32, 0.32, 1.1, Vector3(23.2, 0.55, -4.4 + float(rk) * 0.78), rack_mats[rk], 12, false)
		for mk: int in range(3):
			var mz := -2.8 + float(mk) * 2.8
			_add_cyl_part(garage, 0.18, 0.22, 1.25, Vector3(22.6, 0.65, mz), prim_mat, 8, false)
			_add_sphere_part(garage, 0.19, Vector3(22.6, 1.48, mz), sec_mat, false)

		# Капитанский мостик (Pit Wall Desk) с экранами телеметрии и навесом на x = 9.6
		var desk := _add_box_ret(garage, "PitWallDesk", Vector3(0.95, 1.45, 5.2), Vector3(9.6, 1.65, 0.0), wall_mat)
		desk.get_child_count()
		for scr: int in range(3):
			_add_box_part(garage, Vector3(0.12, 0.48, 0.95), Vector3(10.08, 2.0, -1.4 + float(scr) * 1.4), screen_mat, false)
		_add_box_part(garage, Vector3(1.55, 0.16, 5.5), Vector3(9.6, 3.25, 0.0), prim_mat)
		for pz: float in [-2.4, 2.4]:
			_add_cyl_part(garage, 0.06, 0.07, 1.15, Vector3(9.6, 2.7, pz), dark_mat, 6, false)

		# Поворотная штанга пит-стопа (Pit Boom) над рабочей зоной бокса
		var boom_len := maxf(2.0, 23.8 - PIT_BOX_X)
		var boom_cx := PIT_BOX_X + boom_len * 0.5
		_add_box_part(garage, Vector3(boom_len, 0.14, 0.22), Vector3(boom_cx, 3.45, -1.6), prim_mat, false)
		_add_box_part(garage, Vector3(boom_len, 0.08, 0.12), Vector3(boom_cx, 3.36, -1.6), bay_led_mat, false)
		_add_cyl_part(garage, 0.05, 0.05, 1.15, Vector3(PIT_BOX_X, 2.88, -1.6), dark_mat, 6, false)

		# Светофор выезда из бокса (gantry light)
		_add_box_part(garage, Vector3(0.24, 0.65, 0.24), Vector3(PIT_BOX_X + 2.2, 3.05, 2.8), dark_mat, false)
		_add_sphere_part(garage, 0.10, Vector3(PIT_BOX_X + 2.05, 3.16, 2.8), bay_led_mat, false)

		# Разметка пит-бокса в рабочей полосе пит-лейна (PIT_BOX_X)
		var pad := MeshInstance3D.new()
		var pad_m := BoxMesh.new()
		pad_m.size = Vector3(3.6, 0.05, 8.5)
		pad.mesh = pad_m
		pad.position = Vector3(PIT_BOX_X, 0.03, 0.0)
		var pad_mat := StandardMaterial3D.new()
		pad_mat.albedo_color = Color(c_prim.r, c_prim.g, c_prim.b, 0.9)
		pad.material_override = pad_mat
		pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
		beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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

	# Клетчатая линия старт-финиш на полотне
	var line_mesh := BoxMesh.new()
	line_mesh.size = Vector3(_track_width, 0.05, 2.4)
	var line_inst := MeshInstance3D.new()
	line_inst.name = "FinishCheckerLine"
	line_inst.mesh = line_mesh
	line_inst.position = Vector3(0, 0.035, 0)
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color.WHITE
	line_mat.albedo_texture = _get_checker_texture()
	line_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	line_inst.material_override = line_mat
	line_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gantry.add_child(line_inst)

	# 10 нарисованных белых стартовых карманов на асфальте (MultiMesh вместо 30 отдельных нод)
	var grid_line_mat := _make_mat(Color(0.95, 0.96, 0.98), 0.5)
	var grid_mm := MultiMesh.new()
	grid_mm.transform_format = MultiMesh.TRANSFORM_3D
	var unit_box := BoxMesh.new()
	unit_box.size = Vector3.ONE
	grid_mm.mesh = unit_box
	grid_mm.instance_count = 30
	var g_idx := 0
	for slot: int in range(10):
		var sxf := get_start_transform(slot)
		var base_origin := Vector3(sxf.origin.x, 0.032, sxf.origin.z)
		var base_xf := Transform3D(sxf.basis, base_origin)
		grid_mm.set_instance_transform(g_idx, base_xf * Transform3D(Basis.from_scale(Vector3(2.2, 0.015, 0.16)), Vector3(0.0, 0.0, -2.3)))
		g_idx += 1
		grid_mm.set_instance_transform(g_idx, base_xf * Transform3D(Basis.from_scale(Vector3(0.16, 0.015, 2.2)), Vector3(-1.05, 0.0, -1.2)))
		g_idx += 1
		grid_mm.set_instance_transform(g_idx, base_xf * Transform3D(Basis.from_scale(Vector3(0.16, 0.015, 2.2)), Vector3(1.05, 0.0, -1.2)))
		g_idx += 1
	var grid_mmi := MultiMeshInstance3D.new()
	grid_mmi.name = "StartGridMarkings"
	grid_mmi.multimesh = grid_mm
	grid_mmi.material_override = grid_line_mat
	grid_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_generated_root.add_child(grid_mmi)

	# ReflectionProbe стартовой прямой (статичный IBL-бокс для болидов и мокрого асфальта)
	var start_probe := ReflectionProbe.new()
	start_probe.name = "StartStraightReflectionProbe"
	start_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	start_probe.size = Vector3(130.0, 42.0, 240.0)
	start_probe.position = Vector3(6.0, 14.0, 0.0)
	start_probe.blend_distance = 24.0
	start_probe.max_distance = 600.0
	start_probe.intensity = 0.85
	start_probe.enable_shadows = false
	start_probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	gantry.add_child(start_probe)

	# Опоры и перекладина стартовой арки с фермами и вывеской (Blender f1_start_gantry.glb + fallback)
	var accent_col := Color.from_string(str(track_config.get("curb_primary", "#DC2626")), Color.RED)
	var pillar_mat := _make_mat(Color(0.12, 0.14, 0.18), 0.58)
	var concrete_mat := _make_mat(Color(0.36, 0.39, 0.44), 0.88)
	var gantry_accent_mat := _make_mat(accent_col, 0.30, 0.85)
	# Span BOTH the main straight and the pit lane so the right tower stands cleanly outside PIT_OUTER_X (against PitGarage wall)
	var left_x := -(_wall_offset + 1.2)
	var right_x := PIT_OUTER_X + 0.8
	var gantry_cx := (left_x + right_x) * 0.5
	var gantry_half := (right_x - left_x) * 0.5
	var gantry_xf := Transform3D(Basis.IDENTITY, Vector3(gantry_cx, 0.0, 0.0))
	var gantry_scale := Vector3(gantry_half / 12.2, 1.0, 1.0)
	var gantry_glb := _spawn_landmark(gantry, "f1_start_gantry", gantry_xf, gantry_scale, "hero", 0, false)
	if gantry_glb == null:
		for px: float in [left_x, right_x]:
			var sx := -1.0 if px < gantry_cx else 1.0
			_add_box_part(gantry, Vector3(1.55, 0.85, 1.55), Vector3(px, 0.42, 0), concrete_mat)
			var p_mesh := BoxMesh.new()
			p_mesh.size = Vector3(1.0, 7.6, 1.0)
			var p_inst := MeshInstance3D.new()
			p_inst.mesh = p_mesh
			p_inst.position = Vector3(px, 3.8, 0)
			p_inst.material_override = pillar_mat
			gantry.add_child(p_inst)
			_add_box_part(gantry, Vector3(0.28, 6.2, 0.28), Vector3(px - sx * 0.65, 4.2, 0.0), pillar_mat)

		var bar_w := gantry_half * 2.0 + 1.6
		var bar_mesh := BoxMesh.new()
		bar_mesh.size = Vector3(bar_w, 1.55, 1.35)
		var bar_inst := MeshInstance3D.new()
		bar_inst.mesh = bar_mesh
		bar_inst.position = Vector3(gantry_cx, 7.25, 0)
		bar_inst.material_override = pillar_mat
		gantry.add_child(bar_inst)
		_add_box_part(gantry, Vector3(bar_w + 0.3, 0.22, 1.55), Vector3(gantry_cx, 8.12, 0), gantry_accent_mat)
		_add_box_part(gantry, Vector3(bar_w + 0.3, 0.14, 1.45), Vector3(gantry_cx, 6.44, 0), gantry_accent_mat)

	var sf_lbl := Label3D.new()
	sf_lbl.text = "TEYVAT GP • START / FINISH"
	sf_lbl.font_size = 54
	sf_lbl.pixel_size = 0.012
	sf_lbl.position = Vector3(0.0, 8.55, 0.0)
	sf_lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sf_lbl.modulate = Color("#F8FAFC")
	gantry.add_child(sf_lbl)

	# 5 двойных блоков стартовых огней в козырьках (управляются через set_start_lights)
	_start_light_mats.clear()
	for i: int in range(5):
		var lx := (i - 2) * 1.4
		_add_box_part(gantry, Vector3(0.86, 1.32, 0.42), Vector3(lx, 7.25, 0.66), pillar_mat)
		_add_box_part(gantry, Vector3(0.92, 0.12, 0.56), Vector3(lx, 7.90, 0.78), pillar_mat)
		var light_mat := StandardMaterial3D.new()
		light_mat.albedo_color = Color(0.15, 0.15, 0.17)
		light_mat.emission_enabled = true
		light_mat.emission = Color(0.0, 0.0, 0.0)
		for dy: float in [-0.28, 0.28]:
			var l_mesh := SphereMesh.new()
			l_mesh.radius = 0.22
			var l_inst := MeshInstance3D.new()
			l_inst.mesh = l_mesh
			l_inst.position = Vector3(lx, 7.25 + dy, 0.88)
			l_inst.material_override = light_mat
			l_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gantry.add_child(l_inst)
		_start_light_mats.append(light_mat)
	set_start_lights(0, true)

	_generated_root.add_child(gantry)


func is_clear_of_track(world_pos: Vector3, min_clearance: float) -> bool:
	return _is_clear_of_track(world_pos, min_clearance)


func try_make_prop_transform(t: float, side: float, lateral_dist: float, min_clearance: float) -> Dictionary:
	return _try_make_prop_transform(t, side, lateral_dist, min_clearance)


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


func _add_box_part(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, cast_shadow_enabled: bool = true) -> void:
	var inst := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	inst.mesh = m
	inst.position = pos
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow_enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)


func _add_box_ret(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.name = node_name
	var m := BoxMesh.new()
	m.size = size
	inst.mesh = m
	inst.position = pos
	inst.material_override = mat
	parent.add_child(inst)
	return inst


func _add_cyl_part(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material, segs: int = 8, cast_shadow_enabled: bool = true) -> void:
	var inst := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = top_r
	m.bottom_radius = bot_r
	m.height = h
	m.radial_segments = segs
	inst.mesh = m
	inst.position = pos
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow_enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)


func _add_sphere_part(parent: Node3D, radius: float, pos: Vector3, mat: Material, cast_shadow_enabled: bool = true) -> void:
	var inst := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 10
	m.rings = 6
	inst.mesh = m
	inst.position = pos
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow_enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)


func _build_scenery_props() -> void:
	var scenery_root := Node3D.new()
	scenery_root.name = "BiomeScenery"
	_generated_root.add_child(scenery_root)

	if _has_custom_world(track_id):
		var offtrack_cw := Node3D.new()
		offtrack_cw.name = "OffTrackDecor"
		_generated_root.add_child(offtrack_cw)
		_build_custom_world_scenery(scenery_root, offtrack_cw)
		if bool(track_config.get("has_floodlights", false)):
			_build_floodlights(scenery_root)
		return

	# Главная многоярусная трибуна слева от стартовой прямой + MultiMesh толпа зрителей
	var stand_xf := get_transform_at_progress(0.02)
	var stand := Node3D.new()
	stand.name = "MainGrandstand"
	stand.transform = stand_xf
	stand.translate_object_local(Vector3(-(_wall_offset + 14.0), 0.0, 0.0))
	scenery_root.add_child(stand)

	var stand_mat := _make_mat(Color(0.20, 0.24, 0.32), 0.78)
	var truss_mat := _make_mat(Color(0.35, 0.40, 0.48), 0.55)
	var accent_col := Color.from_string(str(track_config.get("curb_primary", "#DC2626")), Color.RED)
	var accent_mat := _make_mat(accent_col, 0.55)

	var gs_glb := _spawn_landmark(stand, "f1_grandstand", Transform3D.IDENTITY, Vector3.ONE, "hero", 0, true)
	if gs_glb == null:
		for tier: int in range(5):
			var tx := -float(tier) * 1.65 + 3.2
			var th := 1.4 + float(tier) * 1.35
			_add_box_part(stand, Vector3(1.8, th, 68.0), Vector3(tx, th * 0.5, 0.0), stand_mat)
		for tz: float in [-30.0, -10.0, 10.0, 30.0]:
			_add_box_part(stand, Vector3(0.55, 8.6, 0.55), Vector3(-4.2, 4.3, tz), truss_mat)
		_add_box_part(stand, Vector3(12.2, 0.75, 70.0), Vector3(0.2, 8.6, 0.0), accent_mat)

	var crowd_mm := MultiMesh.new()
	crowd_mm.transform_format = MultiMesh.TRANSFORM_3D
	crowd_mm.use_colors = true
	var spec_mesh := BoxMesh.new()
	spec_mesh.size = Vector3(0.45, 0.95, 0.45)
	crowd_mm.mesh = spec_mesh
	var total_specs := 160
	crowd_mm.instance_count = total_specs
	var palette: Array[Color] = [
		accent_col, Color("#FACC15"), Color("#38BDF8"),
		Color("#F8FAFC"), Color("#EC4899"), Color("#22C55E"),
	]
	for si: int in range(total_specs):
		var row_idx := si % 5
		var col_idx := si / 5
		var sx := -float(row_idx) * 1.65 + 3.2
		var sy := 1.4 + float(row_idx) * 1.35 + 0.48
		var sz := -31.0 + float(col_idx) * 2.0 + float((si % 3) - 1) * 0.2
		crowd_mm.set_instance_transform(si, Transform3D(Basis.IDENTITY, Vector3(sx, sy, sz)))
		crowd_mm.set_instance_color(si, palette[(si * 7) % palette.size()])
	var crowd_mmi := MultiMeshInstance3D.new()
	crowd_mmi.name = "SpectatorCrowd"
	crowd_mmi.multimesh = crowd_mm
	var crowd_mat := StandardMaterial3D.new()
	crowd_mat.vertex_color_use_as_albedo = true
	crowd_mat.roughness = 0.75
	crowd_mmi.material_override = crowd_mat
	crowd_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stand.add_child(crowd_mmi)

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

	_build_nation_skyline(scenery_root, biome)

	if bool(track_config.get("has_floodlights", false)):
		_build_floodlights(scenery_root)

	var offtrack_root := Node3D.new()
	offtrack_root.name = "OffTrackDecor"
	_generated_root.add_child(offtrack_root)
	TrackEnvironmentBuilder.build_world_decor(self, scenery_root, offtrack_root)


func _face_track_xf(res: Dictionary) -> Transform3D:
	var xf := res["xf"] as Transform3D
	var side := float(res.get("side", 1.0))
	return Transform3D(xf.basis.rotated(Vector3.UP, side * PI * 0.5), xf.origin)


func _build_biome_mondstadt(root: Node3D) -> void:
	# Hero sightlines matching track_mondstadt.png: Barbatos Cathedral citadel across lake + 5-sail windmills + stone walls
	var hero_xf := get_transform_at_progress(0.18)
	hero_xf.origin += hero_xf.basis.x * (-_wall_offset - 88.0)
	hero_xf.origin.y = 0.0
	_spawn_landmark(root, "mondstadt_cathedral_citadel", hero_xf, Vector3(1.85, 1.85, 1.85), "hero", 0, false)

	var placed_any := false
	for i: int in range(12):
		var t := fposmod(0.08 + float(i) * 0.075, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 15.0 + float((i * 7) % 14)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.5)
		if not bool(res["ok"]):
			continue
		var xf := _face_track_xf(res)
		if i % 2 == 0:
			var wm := _spawn_landmark(root, "mondstadt_windmill", xf, Vector3.ONE * (0.95 + float(i % 3) * 0.14), "major", i, true, {"child": "Blades", "mode": "spin_z", "speed": 0.65})
			if wm != null:
				placed_any = true
				continue
		else:
			var sw := _spawn_landmark(root, "mondstadt_stone_wall", xf, Vector3.ONE, "detail", i, false)
			if sw != null:
				placed_any = true
				continue
	if placed_any:
		return

	var trunk_mat := TrackMaterialLibrary.get_bark_material(Color(0.42, 0.28, 0.16))
	var crown_mat := TrackMaterialLibrary.get_foliage_material(false, Color(0.18, 0.52, 0.20))
	var stone_mat := TrackMaterialLibrary.get_building_wall_material(Color(0.86, 0.84, 0.78), false)
	var roof_mat := TrackMaterialLibrary.get_roof_material(Color(0.75, 0.20, 0.18))
	var sail_mat := _make_mat(Color(0.95, 0.92, 0.84), 0.75)

	for i: int in range(12):
		var t := fposmod(0.08 + float(i) * 0.075, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 15.0 + float((i * 7) % 14)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.5)
		if not bool(res["ok"]):
			continue
		var prop := Node3D.new()
		prop.transform = res["xf"] as Transform3D
		if i % 3 == 0:
			_add_cyl_part(prop, 2.2, 3.3, 13.5, Vector3(0.0, 6.75, 0.0), stone_mat, 10)
			_add_cyl_part(prop, 0.2, 2.9, 4.2, Vector3(0.0, 15.5, 0.0), roof_mat, 10)
			_add_box_part(prop, Vector3(11.4, 0.65, 0.35), Vector3(0.0, 11.4, 2.7), sail_mat)
			_add_box_part(prop, Vector3(0.65, 11.4, 0.35), Vector3(0.0, 11.4, 2.7), sail_mat)
		else:
			_add_cyl_part(prop, 0.45, 0.65, 4.4, Vector3(0.0, 2.2, 0.0), trunk_mat)
			_add_sphere_part(prop, 2.9, Vector3(0.0, 5.5, 0.0), crown_mat)
			_add_sphere_part(prop, 2.1, Vector3(1.5, 4.9, 0.4), crown_mat)
		root.add_child(prop)


func _build_biome_liyue(root: Node3D) -> void:
	# Floating Jade Chamber high in sunset sky visible from start straight
	var jc_xf := get_transform_at_progress(0.16)
	jc_xf.origin += jc_xf.basis.x * (-_wall_offset - 92.0)
	jc_xf.origin.y = 48.0
	_spawn_landmark(root, "liyue_jade_chamber", jc_xf, Vector3(1.9, 1.9, 1.9), "hero", 0, false, {"mode": "bob_y", "speed": 0.7, "amp": 2.4})

	var placed_any := false
	for i: int in range(16):
		var t := fposmod(0.07 + float(i) * 0.058, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 14.5 + float((i * 5) % 14)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.5)
		if not bool(res["ok"]):
			continue
		var xf := _face_track_xf(res)
		var node: Node3D = null
		if i % 4 == 0:
			node = _spawn_landmark(root, "liyue_harbor_pavilion", xf, Vector3.ONE * 1.12, "major", i, true)
		elif i % 4 == 1:
			node = _spawn_landmark(root, "liyue_pier_gate", xf, Vector3.ONE * 1.05, "major", i, false)
		elif i % 4 == 2:
			node = _spawn_landmark(root, "liyue_karst_spire", xf, Vector3.ONE * (0.9 + float(i % 3) * 0.25), "major", i, false)
		else:
			node = _spawn_landmark(root, "liyue_lantern_post", xf, Vector3.ONE, "detail", i, false)
		if node != null:
			placed_any = true
	if placed_any:
		return

	var pillar_mat := TrackMaterialLibrary.get_building_wall_material(Color(0.72, 0.16, 0.14), true, Color("#FDE68A"))
	var gold_roof_mat := TrackMaterialLibrary.get_roof_material(Color(0.88, 0.66, 0.18))
	var rock_mat := TrackMaterialLibrary.get_rock_material(Color(0.56, 0.43, 0.28), true, false)
	var lantern_mat := _make_mat(Color(0.98, 0.35, 0.15), 0.4, 1.8)

	for i: int in range(14):
		var t := fposmod(0.07 + float(i) * 0.065, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 15.0 + float((i * 5) % 14)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.5)
		if not bool(res["ok"]):
			continue
		var prop := Node3D.new()
		prop.transform = res["xf"] as Transform3D
		if i % 3 == 0:
			_add_box_part(prop, Vector3(7.0, 5.2, 7.0), Vector3(0.0, 2.6, 0.0), pillar_mat)
			_add_cyl_part(prop, 1.2, 5.8, 2.7, Vector3(0.0, 6.5, 0.0), gold_roof_mat, 4)
			_add_box_part(prop, Vector3(4.2, 3.4, 4.2), Vector3(0.0, 9.0, 0.0), pillar_mat)
			_add_cyl_part(prop, 0.4, 3.8, 2.4, Vector3(0.0, 11.9, 0.0), gold_roof_mat, 4)
		elif i % 2 == 0:
			_add_cyl_part(prop, 2.6, 5.0, 17.0 + float(i % 3) * 4.5, Vector3(0.0, 8.5, 0.0), rock_mat, 6)
		else:
			_add_cyl_part(prop, 0.22, 0.28, 5.2, Vector3(0.0, 2.6, 0.0), pillar_mat)
			_add_sphere_part(prop, 0.8, Vector3(0.0, 5.6, 0.0), lantern_mat)
		root.add_child(prop)


func _build_biome_inazuma(root: Node3D) -> void:
	# Tenshukaku castle keep overlooking the start straight
	var ten_xf := get_transform_at_progress(0.17)
	ten_xf.origin += ten_xf.basis.x * (-_wall_offset - 78.0)
	ten_xf.origin.y = 0.0
	_spawn_landmark(root, "inazuma_tenshukaku", ten_xf, Vector3(1.85, 1.85, 1.85), "hero", 0, false)

	var placed_any := false
	for i: int in range(16):
		var t := fposmod(0.06 + float(i) * 0.058, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 13.0 + float((i * 6) % 12)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.0)
		if not bool(res["ok"]):
			continue
		var xf := _face_track_xf(res)
		var node: Node3D = null
		if i % 3 == 0:
			node = _spawn_landmark(root, "inazuma_torii_gate", xf, Vector3.ONE * 1.15, "major", i, true)
		elif i % 3 == 1:
			node = _spawn_landmark(root, "inazuma_shrine_house", xf, Vector3.ONE * 1.1, "major", i, true)
		else:
			node = _spawn_landmark(root, "inazuma_stone_lantern", xf, Vector3.ONE * 1.2, "detail", i, false)
		if node != null:
			placed_any = true
	if placed_any:
		return

	var trunk_mat := TrackMaterialLibrary.get_bark_material(Color(0.24, 0.16, 0.20))
	var sakura_mat := TrackMaterialLibrary.get_foliage_material(false, Color(0.96, 0.62, 0.78))
	var torii_mat := _make_mat(Color(0.84, 0.14, 0.16), 0.55)
	var shrine_wall := TrackMaterialLibrary.get_building_wall_material(Color(0.28, 0.20, 0.36), true, Color("#E9D5FF"))
	var roof_mat := TrackMaterialLibrary.get_roof_material(Color(0.48, 0.22, 0.65))
	var electro_mat := _make_mat(Color(0.76, 0.38, 0.98), 0.35, 2.4)

	for i: int in range(14):
		var t := fposmod(0.06 + float(i) * 0.065, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 13.5 + float((i * 6) % 12)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.0)
		if not bool(res["ok"]):
			continue
		var prop := Node3D.new()
		prop.transform = res["xf"] as Transform3D
		if i % 4 == 0:
			_add_cyl_part(prop, 0.42, 0.48, 7.4, Vector3(-2.6, 3.7, 0.0), torii_mat)
			_add_cyl_part(prop, 0.42, 0.48, 7.4, Vector3(2.6, 3.7, 0.0), torii_mat)
			_add_box_part(prop, Vector3(8.0, 0.68, 0.85), Vector3(0.0, 7.4, 0.0), torii_mat)
			_add_box_part(prop, Vector3(6.6, 0.45, 0.6), Vector3(0.0, 5.8, 0.0), torii_mat)
		elif i % 4 == 2:
			_add_box_part(prop, Vector3(5.8, 5.2, 5.8), Vector3(0.0, 2.6, 0.0), shrine_wall)
			_add_cyl_part(prop, 0.6, 4.6, 2.6, Vector3(0.0, 6.4, 0.0), roof_mat, 4)
		elif i % 3 == 0:
			_add_cyl_part(prop, 0.25, 0.32, 4.5, Vector3(0.0, 2.25, 0.0), trunk_mat)
			_add_box_part(prop, Vector3(0.95, 1.2, 0.95), Vector3(0.0, 5.0, 0.0), electro_mat)
		else:
			_add_cyl_part(prop, 0.42, 0.62, 4.4, Vector3(0.0, 2.2, 0.0), trunk_mat)
			_add_sphere_part(prop, 3.1, Vector3(0.0, 5.5, 0.0), sakura_mat)
		root.add_child(prop)


func _build_biome_sumeru_forest(root: Node3D) -> void:
	# Akademiya domed palace with rotating golden ArmillarySphere
	var ak_xf := get_transform_at_progress(0.16)
	ak_xf.origin += ak_xf.basis.x * (-_wall_offset - 80.0)
	ak_xf.origin.y = 0.0
	_spawn_landmark(root, "sumeru_akademiya_dome", ak_xf, Vector3(1.75, 1.75, 1.75), "hero", 0, false, {"child": "ArmillarySphere", "mode": "spin_y", "speed": 0.45})

	# Track-spanning braided giant-root arches (clear span >= 28 m, clear height >= 10.5 m)
	for ai: int in range(2):
		var at: float = 0.24 if ai == 0 else 0.62
		var axf := get_transform_at_progress(at)
		axf.origin.y = 0.0
		var arch_n := _spawn_landmark(root, "sumeru_root_arch", axf, Vector3(1.08, 1.05, 1.08), "hero", ai + 1, false)
		if arch_n != null:
			arch_n.set_meta("overhead_arch", true)

	var placed_any := false
	for i: int in range(14):
		var t := fposmod(0.07 + float(i) * 0.065, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 15.0 + float((i * 5) % 13)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.5)
		if not bool(res["ok"]):
			continue
		var xf := res["xf"] as Transform3D
		var node: Node3D = null
		if i % 3 == 0:
			node = _spawn_landmark(root, "sumeru_colossal_tree", xf, Vector3.ONE * 1.15, "major", i, false)
		elif i % 3 == 1:
			node = _spawn_landmark(root, "sumeru_gazebo", xf, Vector3.ONE * 1.12, "major", i, true)
		else:
			node = _spawn_landmark(root, "sumeru_waterfall_cliff", xf, Vector3.ONE * 1.1, "detail", i, false)
		if node != null:
			placed_any = true
	if placed_any:
		return

	var trunk_mat := TrackMaterialLibrary.get_bark_material(Color(0.32, 0.24, 0.16))
	var canopy_mat := TrackMaterialLibrary.get_foliage_material(false, Color(0.12, 0.48, 0.26))
	var shroom_stem := _make_mat(Color(0.84, 0.92, 0.82), 0.75)
	var shroom_cap := _make_mat(Color(0.22, 0.88, 0.65), 0.45, 1.4)

	for i: int in range(14):
		var t := fposmod(0.07 + float(i) * 0.065, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 14.5 + float((i * 5) % 13)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.5)
		if not bool(res["ok"]):
			continue
		var prop := Node3D.new()
		prop.transform = res["xf"] as Transform3D
		if i % 2 == 0:
			_add_cyl_part(prop, 0.55, 0.78, 4.2, Vector3(0.0, 2.1, 0.0), shroom_stem)
			_add_cyl_part(prop, 0.65, 3.2, 1.7, Vector3(0.0, 4.6, 0.0), shroom_cap)
		else:
			_add_cyl_part(prop, 0.95, 1.45, 10.5, Vector3(0.0, 5.25, 0.0), trunk_mat)
			_add_sphere_part(prop, 4.6, Vector3(0.0, 11.4, 0.0), canopy_mat)
		root.add_child(prop)


func _build_biome_sumeru_desert(root: Node3D) -> void:
	# Deshret Mausoleum with rotating cyan CoreCrystal
	var dm_xf := get_transform_at_progress(0.18)
	dm_xf.origin += dm_xf.basis.x * (-_wall_offset - 92.0)
	dm_xf.origin.y = 0.0
	_spawn_landmark(root, "desert_deshret_mausoleum", dm_xf, Vector3(1.85, 1.85, 1.85), "hero", 0, false, {"child": "CoreCrystal", "mode": "spin_y", "speed": 0.9})

	var placed_any := false
	for i: int in range(14):
		var t := fposmod(0.07 + float(i) * 0.066, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 16.0 + float((i * 6) % 16)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 7.5)
		if not bool(res["ok"]):
			continue
		var xf := res["xf"] as Transform3D
		var node: Node3D = null
		if i % 3 == 0:
			node = _spawn_landmark(root, "desert_great_pyramid", xf, Vector3.ONE * 1.15, "major", i, false)
		elif i % 3 == 1:
			node = _spawn_landmark(root, "desert_obelisk", xf, Vector3.ONE * 1.15, "major", i, true)
		else:
			node = _spawn_landmark(root, "desert_ruin_arch", xf, Vector3.ONE * 1.15, "detail", i, false)
		if node != null:
			placed_any = true
	if placed_any:
		return

	var sand_stone := TrackMaterialLibrary.get_rock_material(Color(0.76, 0.60, 0.36), true, false)
	var gold_tip := _make_mat(Color(0.98, 0.78, 0.25), 0.35, 2.0)
	var palm_trunk := TrackMaterialLibrary.get_bark_material(Color(0.45, 0.31, 0.18))
	var palm_leaf := TrackMaterialLibrary.get_foliage_material(false, Color(0.25, 0.52, 0.20))

	for i: int in range(14):
		var t := fposmod(0.07 + float(i) * 0.066, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 16.0 + float((i * 6) % 16)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 7.5)
		if not bool(res["ok"]):
			continue
		var prop := Node3D.new()
		prop.transform = res["xf"] as Transform3D
		if i % 3 == 0:
			_add_cyl_part(prop, 0.4, 8.2, 12.0, Vector3(0.0, 6.0, 0.0), sand_stone, 4)
			_add_cyl_part(prop, 0.05, 1.4, 2.6, Vector3(0.0, 12.9, 0.0), gold_tip, 4)
		elif i % 2 == 0:
			_add_box_part(prop, Vector3(2.2, 11.5, 2.2), Vector3(0.0, 5.75, 0.0), sand_stone)
			_add_cyl_part(prop, 0.1, 1.5, 2.4, Vector3(0.0, 12.6, 0.0), gold_tip, 4)
		else:
			_add_cyl_part(prop, 0.32, 0.48, 5.8, Vector3(0.0, 2.9, 0.0), palm_trunk)
			_add_sphere_part(prop, 2.4, Vector3(0.0, 6.2, 0.0), palm_leaf)
		root.add_child(prop)


func _build_biome_fontaine(root: Node3D) -> void:
	# Palais Mermonia with patina copper dome & twin waterfalls
	var pm_xf := get_transform_at_progress(0.16)
	pm_xf.origin += pm_xf.basis.x * (-_wall_offset - 74.0)
	pm_xf.origin.y = 0.0
	_spawn_landmark(root, "fontaine_palais_mermonia", pm_xf, Vector3(1.65, 1.65, 1.65), "hero", 0, false)

	var placed_any := false
	for i: int in range(18):
		var t := fposmod(0.06 + float(i) * 0.052, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 12.5 + float((i * 4) % 10)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.0)
		if not bool(res["ok"]):
			continue
		var xf := _face_track_xf(res)
		var node: Node3D = null
		if i % 4 == 0:
			node = _spawn_landmark(root, "fontaine_aqueduct", xf, Vector3.ONE * 1.15, "major", i, false)
		elif i % 2 == 0:
			node = _spawn_landmark(root, "fontaine_townhouse", xf, Vector3.ONE * (0.95 + float(i % 3) * 0.14), "major", i, true)
		else:
			node = _spawn_landmark(root, "fontaine_street_lamp", xf, Vector3.ONE * 1.1, "detail", i, false)
		if node != null:
			placed_any = true
	if placed_any:
		return

	var wall_mat := TrackMaterialLibrary.get_building_wall_material(Color(0.88, 0.86, 0.80), true, Color("#BAE6FD"))
	var roof_mat := TrackMaterialLibrary.get_roof_material(Color(0.18, 0.34, 0.58))
	var brass_mat := _make_mat(Color(0.84, 0.68, 0.28), 0.35)
	var lamp_mat := _make_mat(Color(0.98, 0.90, 0.62), 0.3, 2.0)

	for i: int in range(16):
		var t := fposmod(0.07 + float(i) * 0.058, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 12.5 + float((i * 4) % 10)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.0)
		if not bool(res["ok"]):
			continue
		var prop := Node3D.new()
		prop.transform = res["xf"] as Transform3D
		if i % 2 == 0:
			var h := 8.2 + float(i % 3) * 2.8
			_add_box_part(prop, Vector3(7.0, h, 8.0), Vector3(0.0, h * 0.5, 0.0), wall_mat)
			_add_box_part(prop, Vector3(7.5, 0.45, 8.5), Vector3(0.0, h + 0.22, 0.0), brass_mat)
			_add_cyl_part(prop, 2.5, 5.1, 2.9, Vector3(0.0, h + 1.75, 0.0), roof_mat, 4)
		else:
			_add_cyl_part(prop, 0.18, 0.26, 4.8, Vector3(0.0, 2.4, 0.0), brass_mat)
			_add_sphere_part(prop, 0.58, Vector3(0.0, 5.1, 0.0), lamp_mat)
		root.add_child(prop)


func _build_biome_natlan(root: Node3D) -> void:
	# Track-spanning stratified red-rock canyon arches (clear width >= 28 m, clear height >= 10.5 m)
	for ai: int in range(2):
		var at: float = 0.22 if ai == 0 else 0.64
		var axf := get_transform_at_progress(at)
		axf.origin.y = 0.0
		var arch_n := _spawn_landmark(root, "natlan_canyon_arch", axf, Vector3(1.1, 1.08, 1.1), "hero", ai, false)
		if arch_n != null:
			arch_n.set_meta("overhead_arch", true)

	var placed_any := false
	for i: int in range(14):
		var t := fposmod(0.07 + float(i) * 0.066, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 15.0 + float((i * 6) % 14)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.5)
		if not bool(res["ok"]):
			continue
		var xf := _face_track_xf(res)
		var node: Node3D = null
		if i % 3 == 0:
			node = _spawn_landmark(root, "natlan_tribal_stand", xf, Vector3.ONE, "major", i, true)
		elif i % 3 == 1:
			node = _spawn_landmark(root, "natlan_painted_mesa", xf, Vector3.ONE * (0.95 + float(i % 3) * 0.2), "major", i, false)
		else:
			node = _spawn_landmark(root, "natlan_obsidian_totem", xf, Vector3.ONE * 1.1, "detail", i, false)
		if node != null:
			placed_any = true
	if placed_any:
		return

	var mesa_mat := TrackMaterialLibrary.get_rock_material(Color(0.58, 0.22, 0.14), true, false)
	var obsidian_mat := TrackMaterialLibrary.get_rock_material(Color(0.14, 0.12, 0.18), true, false)
	var flame_mat := _make_mat(Color(0.98, 0.45, 0.10), 0.3, 2.5)

	for i: int in range(14):
		var t := fposmod(0.07 + float(i) * 0.066, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 14.5 + float((i * 6) % 14)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.5)
		if not bool(res["ok"]):
			continue
		var prop := Node3D.new()
		prop.transform = res["xf"] as Transform3D
		if i % 2 == 0:
			_add_box_part(prop, Vector3(2.4, 6.6, 2.4), Vector3(0.0, 3.3, 0.0), obsidian_mat)
			_add_sphere_part(prop, 1.25, Vector3(0.0, 7.2, 0.0), flame_mat)
		else:
			_add_cyl_part(prop, 3.6, 6.0, 12.5 + float(i % 3) * 3.5, Vector3(0.0, 6.2, 0.0), mesa_mat, 6)
		root.add_child(prop)


func _build_biome_nodkrai(root: Node3D) -> void:
	# Arctic research station overlooking start straight + rotating beacon lighthouses
	var st_xf := get_transform_at_progress(0.18)
	st_xf.origin += st_xf.basis.x * (-_wall_offset - 62.0)
	st_xf.origin.y = 0.0
	_spawn_landmark(root, "nodkrai_arctic_station", st_xf, Vector3(1.65, 1.65, 1.65), "hero", 0, false)

	var placed_any := false
	for i: int in range(14):
		var t := fposmod(0.06 + float(i) * 0.066, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 15.0 + float((i * 5) % 14)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.5)
		if not bool(res["ok"]):
			continue
		var xf := res["xf"] as Transform3D
		var node: Node3D = null
		if i % 4 == 0:
			node = _spawn_landmark(root, "nodkrai_lighthouse", xf, Vector3.ONE * 1.15, "major", i, false, {"child": "BeaconBeam", "mode": "spin_y", "speed": 0.9})
		elif i % 2 == 0:
			node = _spawn_landmark(root, "nodkrai_fjord_cliff", xf, Vector3.ONE * (0.9 + float(i % 3) * 0.2), "major", i, false)
		else:
			node = _spawn_landmark(root, "nodkrai_iceberg", xf, Vector3.ONE * 0.95, "detail", i, false)
		if node != null:
			placed_any = true
	if placed_any:
		return

	var rock_mat := TrackMaterialLibrary.get_rock_material(Color(0.24, 0.28, 0.34), true, false)
	var steel_mat := TrackMaterialLibrary.get_building_wall_material(Color(0.52, 0.58, 0.66), true, Color("#38BDF8"))
	var beacon_mat := _make_mat(Color(0.22, 0.78, 0.98), 0.3, 2.4)
	var pine_mat := TrackMaterialLibrary.get_foliage_material(false, Color(0.14, 0.32, 0.30))

	for i: int in range(14):
		var t := fposmod(0.06 + float(i) * 0.066, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 14.5 + float((i * 5) % 14)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.5)
		if not bool(res["ok"]):
			continue
		var prop := Node3D.new()
		prop.transform = res["xf"] as Transform3D
		if i % 3 == 0:
			_add_cyl_part(prop, 0.9, 1.8, 12.0, Vector3(0.0, 6.0, 0.0), steel_mat)
			_add_sphere_part(prop, 1.2, Vector3(0.0, 12.6, 0.0), beacon_mat)
		elif i % 2 == 0:
			_add_cyl_part(prop, 0.6, 4.0, 13.0, Vector3(0.0, 6.5, 0.0), rock_mat, 5)
		else:
			_add_cyl_part(prop, 0.25, 2.5, 7.8, Vector3(0.0, 4.6, 0.0), pine_mat, 6)
			_add_cyl_part(prop, 0.35, 0.45, 2.0, Vector3(0.0, 1.0, 0.0), rock_mat)
		root.add_child(prop)


func _build_biome_snezhnaya(root: Node3D) -> void:
	# Zapolyarny Cathedral with multicolored onion domes under the aurora
	var cat_xf := get_transform_at_progress(0.16)
	cat_xf.origin += cat_xf.basis.x * (-_wall_offset - 76.0)
	cat_xf.origin.y = 0.0
	_spawn_landmark(root, "snezhnaya_cathedral", cat_xf, Vector3(1.85, 1.85, 1.85), "hero", 0, false)

	# Track-spanning enclosed steel overpass bridges
	for ai: int in range(2):
		var at: float = 0.26 if ai == 0 else 0.68
		var axf := get_transform_at_progress(at)
		axf.origin.y = 0.0
		var arch_n := _spawn_landmark(root, "snezhnaya_overpass_bridge", axf, Vector3(1.06, 1.05, 1.06), "hero", ai + 1, false)
		if arch_n != null:
			arch_n.set_meta("overhead_arch", true)

	var placed_any := false
	for i: int in range(12):
		var t := fposmod(0.06 + float(i) * 0.078, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 15.0 + float((i * 5) % 14)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.5)
		if not bool(res["ok"]):
			continue
		var xf := _face_track_xf(res)
		var node := _spawn_landmark(root, "snezhnaya_imperial_hall", xf, Vector3.ONE * (1.0 + float(i % 2) * 0.2), "major", i, true)
		if node != null:
			placed_any = true
	if placed_any:
		return

	var snow_pine := TrackMaterialLibrary.get_foliage_material(false, Color(0.84, 0.92, 0.98))
	var dark_trunk := TrackMaterialLibrary.get_bark_material(Color(0.26, 0.20, 0.18))
	var palace_mat := TrackMaterialLibrary.get_building_wall_material(Color(0.86, 0.90, 0.96), true, Color("#FEF08A"))
	var ice_dome := _make_mat(Color(0.38, 0.78, 0.98), 0.3, 1.2)
	var banner_mat := _make_mat(Color(0.75, 0.12, 0.18), 0.7)

	for i: int in range(14):
		var t := fposmod(0.06 + float(i) * 0.066, 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var lat := _wall_offset + 14.5 + float((i * 5) % 14)
		var res := _try_make_prop_transform(t, side, lat, _wall_offset + 6.5)
		if not bool(res["ok"]):
			continue
		var prop := Node3D.new()
		prop.transform = res["xf"] as Transform3D
		if i % 3 == 0:
			_add_box_part(prop, Vector3(5.6, 10.5, 5.6), Vector3(0.0, 5.25, 0.0), palace_mat)
			_add_sphere_part(prop, 2.9, Vector3(0.0, 11.9, 0.0), ice_dome)
			_add_box_part(prop, Vector3(0.4, 4.2, 1.8), Vector3(3.0, 6.4, 0.0), banner_mat)
		else:
			_add_cyl_part(prop, 0.3, 0.45, 2.2, Vector3(0.0, 1.1, 0.0), dark_trunk)
			_add_cyl_part(prop, 0.2, 2.6, 7.0, Vector3(0.0, 5.3, 0.0), snow_pine, 6)
		root.add_child(prop)


func _build_nation_skyline(root: Node3D, biome: String) -> void:
	var skyline_key := ""
	var skyline_scale := 1.6
	match biome:
		"mondstadt":
			skyline_key = "mondstadt_cathedral_citadel"
			skyline_scale = 1.45
		"liyue":
			skyline_key = "liyue_karst_spire"
			skyline_scale = 1.75
		"inazuma":
			skyline_key = "inazuma_tenshukaku"
			skyline_scale = 1.4
		"sumeru_forest":
			skyline_key = "sumeru_colossal_tree"
			skyline_scale = 1.45
		"sumeru_desert":
			skyline_key = "desert_great_pyramid"
			skyline_scale = 1.65
		"fontaine":
			skyline_key = "fontaine_aqueduct"
			skyline_scale = 1.7
		"natlan":
			skyline_key = "natlan_painted_mesa"
			skyline_scale = 1.75
		"nodkrai":
			skyline_key = "nodkrai_fjord_cliff"
			skyline_scale = 1.6
		"snezhnaya":
			skyline_key = "snezhnaya_imperial_hall"
			skyline_scale = 1.6

	for idx: int in range(5):
		var t := fposmod(0.14 + float(idx) * 0.17, 1.0)
		var side := -1.0 if (idx % 2 == 0) else 1.0
		var res := _try_make_prop_transform(t, side, _wall_offset + 58.0, _wall_offset + 34.0)
		if not bool(res["ok"]):
			continue
		var xf := res["xf"] as Transform3D
		if skyline_key != "":
			var sky_node := _spawn_landmark(root, skyline_key, xf, Vector3.ONE * skyline_scale, "major", 100 + idx, false)
			if sky_node != null:
				continue
		var landmark := Node3D.new()
		landmark.transform = xf
		_add_cyl_part(landmark, 2.0, 20.0, 40.0, Vector3(0.0, 20.0, 0.0), _make_mat(Color(0.42, 0.50, 0.58), 0.9), 6)
		root.add_child(landmark)

	# Water-borne junk ships in Liyue harbor
	if biome == "liyue":
		for ji: int in range(3):
			var jt := 0.25 + float(ji) * 0.22
			var jxf := get_transform_at_progress(jt)
			jxf.origin += jxf.basis.x * (-_wall_offset - 125.0 - float(ji) * 24.0)
			jxf.origin.y = 0.0
			_spawn_landmark(root, "liyue_junk_ship", jxf, Vector3(1.5, 1.5, 1.5), "detail", ji, false, {"mode": "bob_y", "speed": 0.9, "amp": 0.35})


func _build_floodlights(root: Node3D) -> void:
	var pole_mat := _make_mat(Color(0.22, 0.25, 0.30), 0.6)
	var bulb_mat := _make_mat(Color(0.98, 0.96, 0.88), 0.2, 3.0)
	var is_night := str(track_config.get("time_of_day", "day")) == "night"
	var omni_color := Color(1.0, 0.95, 0.86) if is_night else Color(0.92, 0.90, 1.0)

	var grad_img := Image.create(1, 64, false, Image.FORMAT_RGBA8)
	for gy: int in range(64):
		var a := 0.0
		if gy <= 3:
			a = float(gy) / 3.0
		else:
			var t_g := float(gy - 3) / 60.0
			a = pow(1.0 - t_g, 1.8)
		grad_img.set_pixel(0, gy, Color(1.0, 1.0, 1.0, clampf(a, 0.0, 1.0)))
	var beam_tex := ImageTexture.create_from_image(grad_img)

	var beam_mat := StandardMaterial3D.new()
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.albedo_texture = beam_tex
	beam_mat.albedo_color = Color(omni_color.r, omni_color.g, omni_color.b, 0.14 if is_night else 0.09)

	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.55
	beam_mesh.bottom_radius = 6.2
	beam_mesh.height = 14.5
	beam_mesh.radial_segments = 14
	beam_mesh.rings = 1
	beam_mesh.cap_top = false
	beam_mesh.cap_bottom = false

	var omni_count := 0
	for i: int in range(12):
		var t := fposmod(0.04 + float(i) * (1.0 / 12.0), 1.0)
		var side := -1.0 if (i % 2 == 0) else 1.0
		var res := _try_make_prop_transform(t, side, _wall_offset + 4.5, _wall_offset + 3.0)
		if not bool(res["ok"]):
			continue
		var xf := res["xf"] as Transform3D
		var actual_side := float(res.get("side", side))
		var mast := _spawn_landmark(root, "f1_floodlight_tower", xf, Vector3.ONE, "major", i, false)
		if mast == null:
			mast = Node3D.new()
			mast.transform = xf
			_add_cyl_part(mast, 0.22, 0.32, 13.0, Vector3(0.0, 6.5, 0.0), pole_mat)
			_add_box_part(mast, Vector3(2.6, 0.8, 1.2), Vector3(0.0, 13.0, 0.0), bulb_mat)
			root.add_child(mast)
		if omni_count < 8 and (i % 3 != 2):
			var light := OmniLight3D.new()
			light.position = xf.origin + Vector3(0.0, 13.5, 0.0)
			light.omni_range = 125.0
			light.light_energy = 3.6
			light.light_color = omni_color
			light.shadow_enabled = false
			light.set_meta("floodlight_omni", true)
			root.add_child(light)

			var inward := (-xf.basis.x * actual_side).normalized()
			if path_node != null and path_node.curve != null and _baked_length > 1.0:
				var track_pt := path_node.curve.sample_baked(t * _baked_length, false)
				var to_track := Vector3(track_pt.x - xf.origin.x, 0.0, track_pt.z - xf.origin.z)
				if to_track.length_squared() > 0.01:
					inward = to_track.normalized()
			var beam_dir := (Vector3(0.0, -1.0, 0.0) + inward * 0.42).normalized()
			var up_axis := -beam_dir
			var ref_fwd := Vector3.FORWARD if absf(up_axis.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
			var x_axis := up_axis.cross(ref_fwd).normalized()
			var z_axis := x_axis.cross(up_axis).normalized()
			var lamp_pos := xf.origin + Vector3(0.0, 12.8, 0.0)
			var beam := MeshInstance3D.new()
			beam.name = "FloodlightBeam_%d" % i
			beam.mesh = beam_mesh
			beam.material_override = beam_mat
			beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			beam.basis = Basis(x_axis, up_axis, z_axis)
			beam.position = lamp_pos + beam_dir * (beam_mesh.height * 0.5)
			beam.set_meta("floodlight_beam", true)
			beam.set_meta("overhead_arch", true)
			root.add_child(beam)
			omni_count += 1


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


func is_in_pit_corridor(world_pos: Vector3) -> bool:
	if is_on_pit_lane(world_pos):
		return true
	var t := get_progress_at(world_pos)
	if not _in_wrapped_range(t, 0.905, 0.110):
		return false
	return get_lateral_offset_at(world_pos) > get_half_road_width() + 0.5


func get_pit_reset_transform(progress_t: float) -> Transform3D:
	var t := fposmod(progress_t, 1.0)
	var xf := get_transform_at_progress(t)
	var pit_x := PIT_FAST_LANE_X
	if not _in_wrapped_range(t, 0.936, 0.084):
		pit_x = (_pit_inner_x(t, _track_width * 0.5) + _pit_outer_x(t)) * 0.5
	xf.origin += xf.basis.x * pit_x
	xf.origin.y = 0.25
	return xf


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
	_current_wetness = w
	if _road_mat != null:
		_road_mat.albedo_color = _dry_road_color.lerp(_dry_road_color.darkened(0.58), w * 0.80)
		_road_mat.roughness = lerpf(_dry_road_roughness, 0.16, w)
		_road_mat.clearcoat_enabled = (w > 0.05)
		_road_mat.clearcoat = w * 0.85
		_road_mat.clearcoat_roughness = lerpf(0.35, 0.08, w)
		_road_mat.metallic_specular = lerpf(0.50, 0.68, w)
	if _pit_lane_mat != null:
		_pit_lane_mat.albedo_color = _dry_pit_color.lerp(_dry_pit_color.darkened(0.58), w * 0.80)
		_pit_lane_mat.roughness = lerpf(_dry_pit_roughness, 0.16, w)
		_pit_lane_mat.clearcoat_enabled = (w > 0.05)
		_pit_lane_mat.clearcoat = w * 0.85
		_pit_lane_mat.clearcoat_roughness = lerpf(0.35, 0.08, w)
		_pit_lane_mat.metallic_specular = lerpf(0.50, 0.68, w)
	if _road_shader_mat != null:
		_road_shader_mat.set_shader_parameter("wetness", w)
	if _pit_shader_mat != null:
		_pit_shader_mat.set_shader_parameter("wetness", w)


func _build_ai_speed_profile() -> void:
	const N := 256
	_ai_speed_profile.resize(N)
	var ds := maxf(1.0, _baked_length / float(N))
	for i: int in range(N):
		var t_prev := fposmod(float(i - 1) / float(N), 1.0)
		var t_next := fposmod(float(i + 1) / float(N), 1.0)
		var f0 := -get_transform_at_progress(t_prev).basis.z
		var f1 := -get_transform_at_progress(t_next).basis.z
		var dtheta := acos(clampf(f0.dot(f1), -1.0, 1.0))
		var kappa := dtheta / (2.0 * ds)
		var v_corner := 118.0 if kappa < 0.0018 else clampf(sqrt(76.0 / kappa), 36.0, 118.0)
		_ai_speed_profile[i] = v_corner
	# 2 круговых обратных прохода торможения (Backward Pass)
	const A_BRAKE := 74.0
	for _pass: int in range(2):
		for k: int in range(N):
			var i := (N - 1) - k
			var ni := (i + 1) % N
			var vn := _ai_speed_profile[ni]
			var v_lim := sqrt(vn * vn + 2.0 * A_BRAKE * ds)
			if v_lim < _ai_speed_profile[i]:
				_ai_speed_profile[i] = v_lim


func get_ai_optimal_speed_at(t: float) -> float:
	var n := _ai_speed_profile.size()
	if n < 2:
		return 85.0
	var p := fposmod(t, 1.0)
	var fidx := p * float(n)
	var i0 := int(floor(fidx)) % n
	var i1 := (i0 + 1) % n
	var frac: float = fidx - floor(fidx)
	return lerpf(_ai_speed_profile[i0], _ai_speed_profile[i1], frac)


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
