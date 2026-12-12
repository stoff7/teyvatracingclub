class_name GenshinTheme
extends RefCounted
## Единая палитра и фабрика стилей в уютном аниме-ВН стиле (дух Genshin Impact).

const BG_NIGHT := Color("#121728")
const BG_TWILIGHT := Color("#1B233B")
const PANEL_DARK := Color(0.11, 0.14, 0.23, 0.92)
const PANEL_CREAM := Color(0.96, 0.93, 0.87, 0.96)
const GOLD := Color("#DEC07D")
const GOLD_BRIGHT := Color("#F3D999")
const GOLD_DIM := Color(0.87, 0.75, 0.49, 0.45)
const TEXT_LIGHT := Color("#F5F0E6")
const TEXT_MUTED := Color("#B8B09E")
const TEXT_DARK := Color("#2B241B")
const ACCENT_HYDRO := Color("#5CC8E8")
const ACCENT_PYRO := Color("#E26A53")


static func make_vn_panel(cream: bool = false, radius: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_CREAM if cream else PANEL_DARK
	sb.border_color = GOLD
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	sb.shadow_size = 8
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	return sb


static func make_button_style(primary: bool = false, hover: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if primary:
		sb.bg_color = Color("#C99E4C") if not hover else Color("#DDB463")
		sb.border_color = GOLD_BRIGHT
	else:
		sb.bg_color = Color(0.15, 0.19, 0.31, 0.92) if not hover else Color(0.22, 0.28, 0.43, 0.96)
		sb.border_color = GOLD if hover else GOLD_DIM
	sb.set_border_width_all(2 if primary else 1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


static func style_button(btn: Button, primary: bool = false, font_size: int = 19) -> void:
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_stylebox_override("normal", make_button_style(primary, false))
	btn.add_theme_stylebox_override("hover", make_button_style(primary, true))
	btn.add_theme_stylebox_override("pressed", make_button_style(primary, true))
	btn.add_theme_color_override("font_color", Color("#1C160E") if primary else TEXT_LIGHT)
	btn.add_theme_color_override("font_hover_color", Color("#1C160E") if primary else GOLD_BRIGHT)
	btn.add_theme_color_override("font_disabled_color", Color("#6B7280"))


static func make_divider() -> ColorRect:
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(0, 2)
	line.color = GOLD_DIM
	return line


static func create_backdrop(parent: Control, bg_path: String = "", location_title: String = "") -> void:
	var tex := AssetResolver.load_texture_or_null(bg_path)
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		parent.add_child(tr)

		var tint := ColorRect.new()
		tint.color = Color(0.07, 0.09, 0.16, 0.26)
		tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		parent.add_child(tint)
		return

	var base := ColorRect.new()
	base.color = BG_NIGHT
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(base)

	var glow := ColorRect.new()
	glow.color = Color(0.18, 0.25, 0.44, 0.55)
	glow.anchor_left = 0.0
	glow.anchor_top = 0.35
	glow.anchor_right = 1.0
	glow.anchor_bottom = 1.0
	parent.add_child(glow)

	# Золотая декоративная рамка
	var frame := Panel.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 18
	frame.offset_top = 18
	frame.offset_right = -18
	frame.offset_bottom = -18
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = Color(0, 0, 0, 0)
	fsb.border_color = GOLD_DIM
	fsb.set_border_width_all(1)
	fsb.set_corner_radius_all(16)
	frame.add_theme_stylebox_override("panel", fsb)
	parent.add_child(frame)

	if location_title != "":
		var loc := Label.new()
		loc.text = "✦  %s  ✦" % location_title.to_upper()
		loc.position = Vector2(44, 28)
		loc.add_theme_font_size_override("font_size", 15)
		loc.add_theme_color_override("font_color", GOLD_DIM)
		parent.add_child(loc)
