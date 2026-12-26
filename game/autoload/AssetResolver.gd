extends Node
## Безопасный загрузчик внешних 2D/3D ассетов с fallback на процедурные заглушки.


func load_texture_or_null(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	var res: Variant = load(path)
	if res is Texture2D:
		return res as Texture2D
	return null


func load_car_scene_or_null() -> PackedScene:
	var glb_path := "res://assets/3d/cars/f1_car.glb"
	if not ResourceLoader.exists(glb_path):
		return null
	var res: Variant = load(glb_path)
	if res is PackedScene:
		return res as PackedScene
	return null


var _prop_mesh_cache: Dictionary = {}
var _landmark_scene_cache: Dictionary = {}
var _world_layer_cache: Dictionary = {}


func load_world_layer_or_null(track_id: String, layer_name: String) -> PackedScene:
	if track_id == "" or layer_name == "":
		return null
	var k := "%s_%s" % [track_id, layer_name]
	if _world_layer_cache.has(k):
		return _world_layer_cache[k] as PackedScene
	var p := "res://assets/3d/worlds/%s_%s.glb" % [track_id, layer_name]
	if ResourceLoader.exists(p):
		var res: Variant = load(p)
		if res is PackedScene:
			_world_layer_cache[k] = res as PackedScene
			return res as PackedScene
	return null


func load_landmark_scene_or_null(landmark_key: String) -> PackedScene:
	if landmark_key == "":
		return null
	if _landmark_scene_cache.has(landmark_key):
		return _landmark_scene_cache[landmark_key] as PackedScene
	var p := "res://assets/3d/landmarks/%s.glb" % landmark_key
	if ResourceLoader.exists(p):
		var res: Variant = load(p)
		if res is PackedScene:
			_landmark_scene_cache[landmark_key] = res as PackedScene
			return res as PackedScene
	return null


func load_prop_mesh_or_null(prop_key: String) -> Mesh:
	if prop_key == "":
		return null
	if _prop_mesh_cache.has(prop_key):
		return _prop_mesh_cache[prop_key] as Mesh
	for ext: String in ["glb", "tscn"]:
		var p := "res://assets/3d/props/%s.%s" % [prop_key, ext]
		if ResourceLoader.exists(p):
			var res: Variant = load(p)
			if res is PackedScene:
				var inst := (res as PackedScene).instantiate()
				var found_mesh := _find_first_mesh(inst)
				if inst != null:
					inst.free()
				if found_mesh != null:
					_prop_mesh_cache[prop_key] = found_mesh
					return found_mesh
	return null


static func _find_first_mesh(node: Node) -> Mesh:
	if node == null:
		return null
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return (node as MeshInstance3D).mesh
	for ch: Node in node.get_children():
		var m := _find_first_mesh(ch)
		if m != null:
			return m
	return null


func load_hdri_or_null(track_id: String, time_of_day: String = "") -> Texture2D:
	var stems: Array[String] = []
	if track_id != "":
		stems.append(track_id)
	if time_of_day != "" and time_of_day != track_id:
		stems.append(time_of_day)
	var exts: Array[String] = ["hdr", "exr", "png", "jpg"]
	for stem: String in stems:
		for ext: String in exts:
			var p := "res://assets/3d/hdri/%s.%s" % [stem, ext]
			if ResourceLoader.exists(p):
				var res: Variant = load(p)
				if res is Texture2D:
					return res as Texture2D
	return null


func load_pbr_texture_set(folder_name: String) -> Dictionary:
	var out: Dictionary = {}
	if folder_name == "":
		return out
	var base_dir := "res://assets/3d/textures/%s" % folder_name
	for slot: String in ["albedo", "normal", "roughness"]:
		for ext: String in ["png", "jpg"]:
			var p := "%s/%s.%s" % [base_dir, slot, ext]
			if ResourceLoader.exists(p):
				var res: Variant = load(p)
				if res is Texture2D:
					out[slot] = res as Texture2D
					break
	return out


func create_placeholder_badge(label_text: String, bg_color: Color, size: Vector2 = Vector2(240, 120)) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = bg_color
	rect.custom_minimum_size = size
	var lbl := Label.new()
	lbl.text = label_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.add_child(lbl)
	return rect
