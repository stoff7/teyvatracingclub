class_name TRCTheme
extends RefCounted
## Дизайн-система «Teyvat Grand Prix» (docs/UI_DESIGN_SYSTEM.md).
## Два режима на одной тёплой палитре: «Паддок» (VN, меню, хабы, модалки) и «Трансляция» (HUD гонки).

# 3.1 Базовые поверхности и текст
const INK_900 := Color("#0B0F1A")
const INK_800 := Color("#121826")
const INK_700 := Color("#1B2333")
const INK_PANEL := Color(0.0706, 0.0941, 0.1490, 0.92) # INK_800 @ 0.92
const INK_BROADCAST := Color(0.0431, 0.0588, 0.1020, 0.90) # INK_900 @ 0.90
const PARCHMENT := Color("#F3EAD7")
const PARCHMENT_DIM := Color("#D9CBAE")
const TEXT_ON_CREAM := Color("#2A2118")
const GOLD := Color("#D9B465")
const GOLD_BRIGHT := Color("#F2D899")
const GOLD_DEEP := Color("#A8823A")
const GOLD_HAIRLINE := Color(0.8510, 0.7059, 0.3961, 0.35) # GOLD @ 0.35
const TEXT := Color("#F5EFE3")
const TEXT_MUTED := Color("#A89F8E")
const TEXT_DISABLED := Color("#6B6457")

# 3.2 Стихии и нации
const ANEMO := Color("#4FD1B5")
const GEO := Color("#E8A93B")
const ELECTRO := Color("#A97CF5")
const DENDRO := Color("#7BC74D")
const SAND := Color("#D9A45B")
const HYDRO := Color("#3FA9F5")
const PYRO := Color("#F0643C")
const CRYO := Color("#9ED8F0")
const LUNAR := Color("#C9D6F2")

# 3.3 Сигналы гонки (только «Трансляция»)
const F1_RED := Color("#E10600")
const FLAG_YELLOW := Color("#FFD400")
const FLAG_GREEN := Color("#00C853")
const SECTOR_PURPLE := Color("#A23BEC")
const DRS_GREEN := Color("#22E06B")

# 3.4 Шины
const TIRE_SOFT := Color("#E10600")
const TIRE_MEDIUM := Color("#FFD400")
const TIRE_HARD := Color("#F2F2F2")
const TIRE_INTER := Color("#43B02A")
const TIRE_WET := Color("#0067AD")

# OpenType tag 'wght'
const _OT_WGHT := 2003265652

static var _font_cache: Dictionary = {}
static var _icon_cache: Dictionary = {}
static var _logo_cache: Dictionary = {}
static var _blur_shader: Shader = null
static var _cached_theme: Theme = null


static func get_nation_color(key: String) -> Color:
	var k := key.to_lower().strip_edges()
	if k.contains("ningguang") or k.contains("нин гуан") or k.contains("zhongli") or k.contains("чжун ли") or k.contains("ли юэ") or k.contains("liyue"):
		return GEO
	if k.contains("neuvillette") or k.contains("нёвиллет") or k.contains("невиллет") or k.contains("furina") or k.contains("фурина") or k.contains("wriothesley") or k.contains("ризли") or k.contains("фонтейн") or k.contains("fontaine"):
		return HYDRO
	if k.contains("venti") or k.contains("венти") or k.contains("diluc") or k.contains("дилюк") or k.contains("kaeya") or k.contains("кэйа") or k.contains("кейа") or k.contains("мондштадт") or k.contains("mondstadt"):
		return ANEMO
	if k.contains("varka") or k.contains("варка") or k.contains("нод-край") or k.contains("nodkrai") or k.contains("nod-krai"):
		return LUNAR
	if k.contains("raiden") or k.contains("райден") or k.contains("yaemiko") or k.contains("яэ") or k.contains("ayato") or k.contains("аято") or k.contains("инадзума") or k.contains("inazuma"):
		return ELECTRO
	if k.contains("cyno") or k.contains("сайно") or k.contains("пустын") or k.contains("desert"):
		return SAND
	if k.contains("nahida") or k.contains("нахида") or k.contains("tighnari") or k.contains("тигнари") or k.contains("alhaitham") or k.contains("аль-хайтам") or k.contains("kaveh") or k.contains("кавех") or k.contains("сумеру") or k.contains("sumeru"):
		return DENDRO
	if k.contains("mavuika") or k.contains("мавуика") or k.contains("kinich") or k.contains("кинич") or k.contains("натлан") or k.contains("natlan"):
		return PYRO
	if k.contains("tartaglia") or k.contains("тарталья") or k.contains("pantalone") or k.contains("панталоне") or k.contains("снежн") or k.contains("snezhnaya"):
		return CRYO
	return GOLD


static func _load_font(path: String) -> Font:
	if _font_cache.has(path):
		return _font_cache[path] as Font
	var f: Font = null
	if ResourceLoader.exists(path):
		f = ResourceLoader.load(path, "Font") as Font
	if f == null:
		f = ThemeDB.fallback_font
	_font_cache[path] = f
	return f


static func _load_var_font(key: String, path: String, weight: int, fallback: Font) -> Font:
	if _font_cache.has(key):
		return _font_cache[key] as Font
	var base := _load_font(path)
	if base == ThemeDB.fallback_font:
		_font_cache[key] = fallback
		return fallback
	var fv := FontVariation.new()
	fv.base_font = base
	fv.variation_opentype = {_OT_WGHT: weight}
	_font_cache[key] = fv
	return fv


static func font_paddock_display() -> Font:
	return _load_var_font(
		"cormorant_700",
		"res://assets/fonts/CormorantGaramond.ttf",
		700,
		_load_font("res://assets/fonts/Exo2-Bold.ttf")
	)


static func font_paddock_display_semi() -> Font:
	return _load_var_font(
		"cormorant_600",
		"res://assets/fonts/CormorantGaramond.ttf",
		600,
		font_paddock_display()
	)


static func font_broadcast_display() -> Font:
	return _load_var_font(
		"exo2_italic_800",
		"res://assets/fonts/Exo2-Italic.ttf",
		800,
		_load_font("res://assets/fonts/Exo2-Bold.ttf")
	)


static func font_ui() -> Font:
	return _load_font("res://assets/fonts/Manrope-Regular.ttf")


static func font_ui_semibold() -> Font:
	return _load_font("res://assets/fonts/Manrope-SemiBold.ttf")


static func font_ui_bold() -> Font:
	return _load_font("res://assets/fonts/Manrope-Bold.ttf")


static func font_mono() -> Font:
	return _load_font("res://assets/fonts/JetBrainsMono-Medium.ttf")


static func font_mono_bold() -> Font:
	return _load_font("res://assets/fonts/JetBrainsMono-Bold.ttf")


static func apply_font(ctrl: Control, f: Font) -> void:
	if ctrl != null and f != null:
		ctrl.add_theme_font_override("font", f)


static func _load_texture_safe(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return ResourceLoader.load(path, "Texture2D") as Texture2D


static func get_icon(icon_name: String) -> Texture2D:
	if icon_name == "":
		return null
	if _icon_cache.has(icon_name):
		return _icon_cache[icon_name] as Texture2D
	var path := "res://assets/2d/ui/icons/%s.svg" % icon_name
	var tex := _load_texture_safe(path)
	if tex != null:
		_icon_cache[icon_name] = tex
	return tex


static func make_icon_rect(icon_name: String, sz: int = 18, tint: Color = TEXT) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = get_icon(icon_name)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(sz, sz)
	tr.modulate = tint
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func get_team_logo(team_id: String) -> Texture2D:
	if team_id == "":
		return null
	if _logo_cache.has(team_id):
		return _logo_cache[team_id] as Texture2D
	var path := "res://assets/2d/logos/%s.png" % team_id
	var tex := _load_texture_safe(path)
	if tex != null:
		_logo_cache[team_id] = tex
	return tex


static func make_team_logo_rect(team_id: String, sz: int = 48) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = get_team_logo(team_id)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(sz, sz)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func make_paddock_panel(parchment: bool = false, radius: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if parchment:
		sb.bg_color = PARCHMENT
		sb.border_color = GOLD_DEEP
	else:
		sb.bg_color = INK_PANEL
		sb.border_color = GOLD_HAIRLINE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.02, 0.02, 0.04, 0.48)
	sb.shadow_size = 16
	sb.shadow_offset = Vector2(0, 6)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 22
	sb.content_margin_bottom = 22
	return sb


static func make_broadcast_panel(team_color: Color = Color.TRANSPARENT, skew_x: float = 0.18) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = INK_BROADCAST
	sb.border_color = GOLD_HAIRLINE
	sb.set_border_width_all(1)
	if team_color.a > 0.01:
		sb.border_color = team_color
		sb.border_width_left = 4
		sb.border_width_top = 0
		sb.border_width_right = 0
		sb.border_width_bottom = 0
	sb.skew = Vector2(skew_x, 0.0)
	sb.set_corner_radius_all(2)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	sb.shadow_size = 8
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


static func attach_paddock_ornament(
	panel: Control,
	line_color: Color = GOLD_HAIRLINE,
	diamond_color: Color = GOLD,
	inset: float = 6.0
) -> void:
	if panel == null or panel.has_meta("_trc_ornament_wired"):
		return
	panel.set_meta("_trc_ornament_wired", true)
	panel.draw.connect(func() -> void:
		var r := Rect2(Vector2(inset, inset), panel.size - Vector2(inset * 2.0, inset * 2.0))
		if r.size.x <= 16.0 or r.size.y <= 16.0:
			return
		panel.draw_rect(r, line_color, false, 1.0)
		var corners: Array[Vector2] = [
			r.position,
			Vector2(r.end.x, r.position.y),
			r.end,
			Vector2(r.position.x, r.end.y),
		]
		var d := 4.0
		for c: Vector2 in corners:
			var pts := PackedVector2Array([
				c + Vector2(0, -d),
				c + Vector2(d, 0),
				c + Vector2(0, d),
				c + Vector2(-d, 0),
			])
			panel.draw_colored_polygon(pts, diamond_color)
	)
	panel.resized.connect(panel.queue_redraw)
	panel.queue_redraw()


static func make_button_style(variant: String = "secondary", state: String = "normal", radius: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	match variant:
		"primary":
			match state:
				"hover":
					sb.bg_color = GOLD_BRIGHT
					sb.border_color = GOLD_BRIGHT
					sb.set_border_width_all(1)
					sb.shadow_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.28)
					sb.shadow_size = 10
				"pressed":
					sb.bg_color = GOLD_DEEP
					sb.border_color = GOLD_DEEP
					sb.set_border_width_all(1)
				"focus":
					sb.bg_color = GOLD_BRIGHT
					sb.border_color = Color("#FFF7DF")
					sb.set_border_width_all(3)
					sb.shadow_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.36)
					sb.shadow_size = 12
				"disabled":
					sb.bg_color = INK_700
					sb.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.15)
					sb.set_border_width_all(1)
				_:
					sb.bg_color = GOLD
					sb.border_color = GOLD_BRIGHT
					sb.set_border_width_all(1)
					sb.shadow_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.20)
					sb.shadow_size = 8
		"ghost":
			match state:
				"hover":
					sb.bg_color = Color(INK_700.r, INK_700.g, INK_700.b, 0.55)
					sb.border_color = GOLD_HAIRLINE
					sb.set_border_width_all(1)
				"pressed":
					sb.bg_color = Color(INK_800.r, INK_800.g, INK_800.b, 0.70)
					sb.border_color = GOLD_DEEP
					sb.set_border_width_all(1)
				"focus":
					sb.bg_color = Color(INK_700.r, INK_700.g, INK_700.b, 0.72)
					sb.border_color = GOLD_BRIGHT
					sb.set_border_width_all(2)
				_:
					sb.bg_color = Color.TRANSPARENT
					sb.border_color = Color.TRANSPARENT
					sb.set_border_width_all(0)
		"danger":
			match state:
				"hover", "pressed":
					sb.bg_color = F1_RED if state == "hover" else F1_RED.darkened(0.22)
					sb.border_color = F1_RED
					sb.set_border_width_all(1)
				"focus":
					sb.bg_color = Color(F1_RED.r, F1_RED.g, F1_RED.b, 0.24)
					sb.border_color = GOLD_BRIGHT
					sb.set_border_width_all(2)
				"disabled":
					sb.bg_color = Color.TRANSPARENT
					sb.border_color = Color(F1_RED.r, F1_RED.g, F1_RED.b, 0.25)
					sb.set_border_width_all(1)
				_:
					sb.bg_color = Color(F1_RED.r, F1_RED.g, F1_RED.b, 0.10)
					sb.border_color = F1_RED
					sb.set_border_width_all(1)
		_: # secondary
			match state:
				"hover":
					sb.bg_color = INK_700
					sb.border_color = GOLD
					sb.set_border_width_all(1)
				"pressed":
					sb.bg_color = INK_900
					sb.border_color = GOLD_DEEP
					sb.set_border_width_all(1)
				"focus":
					sb.bg_color = INK_700
					sb.border_color = GOLD_BRIGHT
					sb.set_border_width_all(2)
					sb.shadow_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.25)
					sb.shadow_size = 10
				"disabled":
					sb.bg_color = Color(INK_800.r, INK_800.g, INK_800.b, 0.45)
					sb.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.15)
					sb.set_border_width_all(1)
				_:
					sb.bg_color = Color(INK_800.r, INK_800.g, INK_800.b, 0.78)
					sb.border_color = GOLD_HAIRLINE
					sb.set_border_width_all(1)

	sb.set_corner_radius_all(radius)
	if variant == "ghost":
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
	else:
		sb.content_margin_left = 18
		sb.content_margin_right = 18
		sb.content_margin_top = 10
		sb.content_margin_bottom = 10
	return sb


static func _apply_button_colors(th_or_ctrl: Object, variant: String, is_theme: bool, type_name: String = "") -> void:
	var pairs: Dictionary = {}
	match variant:
		"primary":
			pairs = {
				"font_color": INK_900,
				"font_hover_color": INK_900,
				"font_pressed_color": INK_900,
				"font_focus_color": INK_900,
				"icon_normal_color": INK_900,
				"icon_hover_color": INK_900,
				"icon_pressed_color": INK_900,
				"icon_focus_color": INK_900,
			}
		"ghost":
			pairs = {
				"font_color": TEXT_MUTED,
				"font_hover_color": TEXT,
				"font_pressed_color": GOLD_BRIGHT,
				"font_focus_color": TEXT,
				"icon_normal_color": TEXT_MUTED,
				"icon_hover_color": TEXT,
				"icon_pressed_color": GOLD_BRIGHT,
				"icon_focus_color": GOLD_BRIGHT,
			}
		"danger":
			pairs = {
				"font_color": F1_RED,
				"font_hover_color": TEXT,
				"font_pressed_color": TEXT,
				"font_focus_color": F1_RED,
				"icon_normal_color": F1_RED,
				"icon_hover_color": TEXT,
				"icon_pressed_color": TEXT,
				"icon_focus_color": F1_RED,
			}
		_:
			pairs = {
				"font_color": TEXT,
				"font_hover_color": GOLD_BRIGHT,
				"font_pressed_color": GOLD_DEEP,
				"font_focus_color": GOLD_BRIGHT,
				"icon_normal_color": GOLD,
				"icon_hover_color": GOLD_BRIGHT,
				"icon_pressed_color": GOLD_DEEP,
				"icon_focus_color": GOLD_BRIGHT,
			}
	pairs["font_disabled_color"] = TEXT_DISABLED
	pairs["icon_disabled_color"] = TEXT_DISABLED
	for k: String in pairs.keys():
		if is_theme:
			(th_or_ctrl as Theme).set_color(k, type_name, pairs[k])
		else:
			(th_or_ctrl as Control).add_theme_color_override(k, pairs[k])


static func style_button(
	btn: Button,
	variant: String = "secondary",
	font_size: int = 18,
	icon_name: String = ""
) -> void:
	match variant:
		"primary":
			btn.theme_type_variation = &"ButtonPrimary"
		"ghost":
			btn.theme_type_variation = &"ButtonGhost"
		"danger":
			btn.theme_type_variation = &"ButtonDanger"
		_:
			btn.theme_type_variation = &"ButtonSecondary"
	apply_font(btn, font_ui_semibold() if variant == "primary" else font_ui())
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_stylebox_override("normal", make_button_style(variant, "normal", 6))
	btn.add_theme_stylebox_override("hover", make_button_style(variant, "hover", 6))
	btn.add_theme_stylebox_override("pressed", make_button_style(variant, "pressed", 6))
	btn.add_theme_stylebox_override("focus", make_button_style(variant, "focus", 6))
	btn.add_theme_stylebox_override("disabled", make_button_style(variant, "disabled", 6))
	_apply_button_colors(btn, variant, false)

	if icon_name != "":
		var tex := get_icon(icon_name)
		if tex != null:
			btn.icon = tex
			btn.add_theme_constant_override("icon_max_width", clampi(font_size + 2, 16, 22))
			btn.add_theme_constant_override("h_separation", 8 if btn.text != "" else 0)

	wire_button_audio(btn)


static func wire_button_audio(btn: Button) -> void:
	if btn == null or btn.has_meta("_trc_audio_wired"):
		return
	btn.set_meta("_trc_audio_wired", true)
	btn.pressed.connect(func() -> void:
		var am := btn.get_node_or_null("/root/AudioManager")
		if am != null:
			am.call("play_ui_click")
	)
	btn.mouse_entered.connect(func() -> void:
		if not btn.disabled:
			var am := btn.get_node_or_null("/root/AudioManager")
			if am != null:
				am.call("play_ui_hover")
	)
	btn.focus_entered.connect(func() -> void:
		if DisplayServer.get_name() == "headless" or btn.disabled:
			return
		var now_ms := Time.get_ticks_msec()
		var last_ms := int(btn.get_tree().root.get_meta("_trc_last_focus_sfx_ms", -1000)) if (btn.get_tree() != null and btn.get_tree().root != null) else -1000
		if now_ms - last_ms < 100:
			return
		if btn.get_tree() != null and btn.get_tree().root != null:
			btn.get_tree().root.set_meta("_trc_last_focus_sfx_ms", now_ms)
		var am := btn.get_node_or_null("/root/AudioManager")
		if am != null:
			am.call("play_ui_hover")
	)


static func make_input_style(focused: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = INK_900
	sb.border_color = GOLD_BRIGHT if focused else GOLD_HAIRLINE
	sb.set_border_width_all(2 if focused else 1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


static func make_progress_bg(radius: int = 2) -> StyleBoxFlat:
	var bg := StyleBoxFlat.new()
	bg.bg_color = INK_700
	bg.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.16)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(radius)
	return bg


static func make_progress_fill(fill_col: Color = GOLD, radius: int = 2) -> StyleBoxFlat:
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_col
	fill.set_corner_radius_all(radius)
	return fill


static func make_divider(col: Color = GOLD_HAIRLINE) -> ColorRect:
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(0, 1)
	line.color = col
	return line


static func make_badge(
	text: String,
	fg: Color = GOLD_BRIGHT,
	bg: Color = Color(INK_800.r, INK_800.g, INK_800.b, 0.90),
	border: Color = GOLD_HAIRLINE,
	icon_name: String = "",
	font_size: int = 12,
	radius: int = 6
) -> PanelContainer:
	var badge := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	badge.add_theme_stylebox_override("panel", sb)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 7)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	badge.add_child(hbox)

	if icon_name != "":
		var ic := make_icon_rect(icon_name, maxi(14, font_size + 2), fg)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hbox.add_child(ic)

	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", fg)
	apply_font(lbl, font_ui_semibold())
	hbox.add_child(lbl)
	badge.set_meta("label", lbl)
	return badge


static func create_modal_backdrop(parent: Control, dim_alpha: float = 0.62) -> ColorRect:
	var dim := ColorRect.new()
	dim.color = Color(INK_900.r, INK_900.g, INK_900.b, dim_alpha)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if DisplayServer.get_name() != "headless":
		var gs := parent.get_node_or_null("/root/GraphicsSettings") if parent != null else null
		var is_low := gs != null and str(gs.get("preset")) == "low"
		if not is_low:
			if _blur_shader == null and ResourceLoader.exists("res://assets/shaders/glass_blur.gdshader"):
				_blur_shader = ResourceLoader.load("res://assets/shaders/glass_blur.gdshader") as Shader
			if _blur_shader != null:
				var smat := ShaderMaterial.new()
				smat.shader = _blur_shader
				smat.set_shader_parameter("blur_amount", 2.0)
				smat.set_shader_parameter("tint_color", Color(INK_900.r, INK_900.g, INK_900.b, dim_alpha))
				dim.material = smat
	parent.add_child(dim)
	return dim


static func animate_panel_enter(node: Control, duration: float = 0.20) -> void:
	if node == null or DisplayServer.get_name() == "headless":
		return
	node.modulate.a = 0.0
	var tw := node.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "modulate:a", 1.0, duration)


static func create_backdrop(parent: Control, bg_path: String = "", location_title: String = "") -> void:
	var tex := _load_texture_safe(bg_path)
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		parent.add_child(tr)

		var grad := Gradient.new()
		grad.colors = PackedColorArray([Color(INK_900.r, INK_900.g, INK_900.b, 0.78), Color(INK_900.r, INK_900.g, INK_900.b, 0.26)])
		var gtex := GradientTexture2D.new()
		gtex.gradient = grad
		gtex.fill = GradientTexture2D.FILL_LINEAR
		gtex.fill_from = Vector2(0.0, 0.5)
		gtex.fill_to = Vector2(1.0, 0.4)
		var scrim := TextureRect.new()
		scrim.texture = gtex
		scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		scrim.stretch_mode = TextureRect.STRETCH_SCALE
		scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(scrim)
	else:
		var grad := Gradient.new()
		grad.colors = PackedColorArray([INK_900, INK_800])
		var gtex := GradientTexture2D.new()
		gtex.gradient = grad
		gtex.fill = GradientTexture2D.FILL_LINEAR
		gtex.fill_from = Vector2(0.0, 0.0)
		gtex.fill_to = Vector2(1.0, 1.0)
		var bg := TextureRect.new()
		bg.texture = gtex
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(bg)

	if location_title != "":
		var loc := make_badge(location_title.to_upper(), GOLD_BRIGHT, Color(INK_900.r, INK_900.g, INK_900.b, 0.82), GOLD_HAIRLINE, "flag", 12, 6)
		loc.anchor_left = 0.0
		loc.anchor_right = 0.0
		loc.anchor_top = 0.0
		loc.anchor_bottom = 0.0
		loc.offset_left = 28
		loc.offset_top = 24
		loc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(loc)


static func build_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme
	var th := Theme.new()
	th.default_font = font_ui()
	th.default_font_size = 16

	# Base Label / RichTextLabel
	th.set_color("font_color", "Label", TEXT)
	th.set_font("font", "Label", font_ui())
	th.set_font_size("font_size", "Label", 16)
	th.set_color("default_color", "RichTextLabel", TEXT)
	th.set_font("normal_font", "RichTextLabel", font_ui())

	# Named Label variations
	th.set_type_variation("LabelCaption", "Label")
	th.set_color("font_color", "LabelCaption", TEXT_MUTED)
	th.set_font("font", "LabelCaption", font_ui_semibold())
	th.set_font_size("font_size", "LabelCaption", 12)

	th.set_type_variation("LabelDisplay", "Label")
	th.set_color("font_color", "LabelDisplay", TEXT)
	th.set_font("font", "LabelDisplay", font_paddock_display())
	th.set_font_size("font_size", "LabelDisplay", 36)

	th.set_type_variation("LabelMono", "Label")
	th.set_color("font_color", "LabelMono", TEXT)
	th.set_font("font", "LabelMono", font_mono_bold())
	th.set_font_size("font_size", "LabelMono", 14)

	# Panel variations
	th.set_stylebox("panel", "PanelContainer", make_paddock_panel(false, 6))
	th.set_type_variation("PanelPaddock", "PanelContainer")
	th.set_stylebox("panel", "PanelPaddock", make_paddock_panel(false, 6))
	th.set_type_variation("PanelBroadcast", "PanelContainer")
	th.set_stylebox("panel", "PanelBroadcast", make_broadcast_panel())

	# Base Button + variations
	var btn_map: Dictionary = {
		"Button": "secondary",
		"ButtonPrimary": "primary",
		"ButtonSecondary": "secondary",
		"ButtonGhost": "ghost",
		"ButtonDanger": "danger",
	}
	for t_name: String in btn_map.keys():
		var variant: String = btn_map[t_name]
		if t_name != "Button":
			th.set_type_variation(t_name, "Button")
		th.set_font("font", t_name, font_ui_semibold() if variant == "primary" else font_ui())
		th.set_font_size("font_size", t_name, 18 if variant == "primary" else 16)
		th.set_stylebox("normal", t_name, make_button_style(variant, "normal", 6))
		th.set_stylebox("hover", t_name, make_button_style(variant, "hover", 6))
		th.set_stylebox("pressed", t_name, make_button_style(variant, "pressed", 6))
		th.set_stylebox("focus", t_name, make_button_style(variant, "focus", 6))
		th.set_stylebox("disabled", t_name, make_button_style(variant, "disabled", 6))
		_apply_button_colors(th, variant, true, t_name)

	# LineEdit
	th.set_stylebox("normal", "LineEdit", make_input_style(false))
	th.set_stylebox("focus", "LineEdit", make_input_style(true))
	th.set_color("font_color", "LineEdit", TEXT)
	th.set_color("font_placeholder_color", "LineEdit", TEXT_MUTED)
	th.set_color("caret_color", "LineEdit", GOLD_BRIGHT)
	th.set_font("font", "LineEdit", font_ui())

	# OptionButton
	th.set_stylebox("normal", "OptionButton", make_button_style("secondary", "normal", 6))
	th.set_stylebox("hover", "OptionButton", make_button_style("secondary", "hover", 6))
	th.set_stylebox("pressed", "OptionButton", make_button_style("secondary", "pressed", 6))
	th.set_stylebox("focus", "OptionButton", make_button_style("secondary", "focus", 6))
	th.set_color("font_color", "OptionButton", TEXT)
	th.set_color("font_hover_color", "OptionButton", GOLD_BRIGHT)

	# CheckButton
	var cb_focus := StyleBoxFlat.new()
	cb_focus.bg_color = Color(INK_700.r, INK_700.g, INK_700.b, 0.55)
	cb_focus.border_color = GOLD_BRIGHT
	cb_focus.set_border_width_all(2)
	cb_focus.set_corner_radius_all(6)
	cb_focus.content_margin_left = 6
	cb_focus.content_margin_right = 6
	cb_focus.content_margin_top = 4
	cb_focus.content_margin_bottom = 4
	th.set_stylebox("focus", "CheckButton", cb_focus)
	th.set_color("font_color", "CheckButton", TEXT)
	th.set_color("font_hover_color", "CheckButton", GOLD_BRIGHT)
	th.set_color("font_pressed_color", "CheckButton", GOLD)
	th.set_color("font_focus_color", "CheckButton", GOLD_BRIGHT)

	# HSlider
	th.set_stylebox("grabber_area", "HSlider", make_progress_fill(GOLD, 2))
	th.set_stylebox("grabber_area_highlight", "HSlider", make_progress_fill(GOLD_BRIGHT, 2))

	# ProgressBar
	th.set_stylebox("background", "ProgressBar", make_progress_bg(2))
	th.set_stylebox("fill", "ProgressBar", make_progress_fill(GOLD, 2))

	_cached_theme = th
	return th
