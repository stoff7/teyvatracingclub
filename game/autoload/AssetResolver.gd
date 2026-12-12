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
