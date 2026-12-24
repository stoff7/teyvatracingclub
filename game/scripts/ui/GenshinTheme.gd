class_name GenshinTheme
extends RefCounted
## Дизайн-система «Modern Anime Glass-Tech» (PlayStation + Glassmorphism + Celestia Gold).

# Поверхности и фон
const BG_NIGHT := Color("#080C14")
const BG_TWILIGHT := Color("#101728")
const PANEL_DARK := Color(0.06, 0.09, 0.16, 0.78)
const PANEL_ELEVATED := Color(0.09, 0.13, 0.22, 0.88)
const PANEL_SOFT := Color(0.13, 0.18, 0.30, 0.58)
const PANEL_HUD := Color(0.05, 0.08, 0.14, 0.72)
const PANEL_CREAM := Color(0.95, 0.96, 0.99, 0.94)

# Стеклянные границы (1px luminous hairline)
const BORDER_GLASS := Color(0.75, 0.89, 1.0, 0.18)
const BORDER_GLASS_BRIGHT := Color(0.78, 0.93, 1.0, 0.44)

# Брендовые и семантические акценты
const GOLD := Color("#E6C36A")
const GOLD_BRIGHT := Color("#F6DF9B")
const GOLD_DIM := Color(0.90, 0.76, 0.42, 0.32)
const ACCENT_PRIMARY := Color("#1888FF")
const ACCENT_HYDRO := Color("#22C7F0")
const ACCENT_DENDRO := Color("#22C55E")
const ACCENT_PYRO := Color("#F05252")
const ACCENT_AMBER := Color("#F59E0B")
const F1_RED := Color("#E10600")

# Текст
const TEXT_LIGHT := Color("#F4F7FB")
const TEXT_MUTED := Color("#94A3B8")
const TEXT_DARK := Color("#0B1120")

static var _font_cache: Dictionary = {}
static var _icon_cache: Dictionary = {}
static var _logo_cache: Dictionary = {}
static var _blur_shader: Shader = null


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


static func font_display_light() -> Font:
	return _load_font("res://assets/fonts/Manrope-Light.ttf")


static func font_display() -> Font:
	return _load_font("res://assets/fonts/Exo2-Bold.ttf")


static func font_display_semi() -> Font:
	return _load_font("res://assets/fonts/Exo2-SemiBold.ttf")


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


static func make_icon_rect(icon_name: String, sz: int = 18, tint: Color = TEXT_LIGHT) -> TextureRect:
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


static func make_vn_panel(cream: bool = false, radius: int = 18) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if cream:
		sb.bg_color = PANEL_CREAM
		sb.border_color = Color(0.12, 0.18, 0.30, 0.20)
	else:
		sb.bg_color = PANEL_DARK
		sb.border_color = BORDER_GLASS_BRIGHT
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.01, 0.02, 0.05, 0.45)
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(0, 6)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	return sb


static func make_glass_card(radius: int = 14, elevated: bool = false, border_col: Color = BORDER_GLASS) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_ELEVATED if elevated else PANEL_SOFT
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.0, 0.02, 0.06, 0.24)
	sb.shadow_size = 10
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	return sb


static func make_hud_panel(radius: int = 14, border_tint: Color = BORDER_GLASS) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_HUD
	sb.border_color = border_tint
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.0, 0.01, 0.04, 0.32)
	sb.shadow_size = 10
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb


static func make_pill_badge(
	text: String,
	fg: Color = TEXT_LIGHT,
	bg: Color = Color(0.10, 0.16, 0.28, 0.78),
	border: Color = BORDER_GLASS_BRIGHT,
	icon_name: String = "",
	font_size: int = 13
) -> PanelContainer:
	var pill := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(999)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	pill.add_theme_stylebox_override("panel", sb)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 7)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	pill.add_child(hbox)

	if icon_name != "":
		var ic := make_icon_rect(icon_name, maxi(14, font_size + 1), fg)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hbox.add_child(ic)

	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", fg)
	apply_font(lbl, font_ui_semibold())
	hbox.add_child(lbl)
	pill.set_meta("label", lbl)
	return pill


static func make_button_style(primary: bool = false, state: String = "normal", radius: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if primary:
		match state:
			"hover":
				sb.bg_color = ACCENT_HYDRO
				sb.border_color = Color("#E0F7FF")
				sb.set_border_width_all(2)
				sb.shadow_color = Color(0.13, 0.78, 0.94, 0.32)
				sb.shadow_size = 12
			"pressed":
				sb.bg_color = Color("#0E97C2")
				sb.border_color = Color("#E0F7FF")
				sb.set_border_width_all(2)
			"focus":
				sb.bg_color = ACCENT_PRIMARY
				sb.border_color = ACCENT_HYDRO
				sb.set_border_width_all(2)
			"disabled":
				sb.bg_color = Color(0.14, 0.18, 0.26, 0.55)
				sb.border_color = Color(0.50, 0.58, 0.70, 0.16)
				sb.set_border_width_all(1)
			_:
				sb.bg_color = ACCENT_PRIMARY
				sb.border_color = Color(0.55, 0.85, 1.0, 0.65)
				sb.set_border_width_all(1)
				sb.shadow_color = Color(0.09, 0.53, 1.0, 0.25)
				sb.shadow_size = 8
	else:
		match state:
			"hover":
				sb.bg_color = Color(0.12, 0.21, 0.36, 0.88)
				sb.border_color = ACCENT_HYDRO
				sb.set_border_width_all(1)
				sb.shadow_color = Color(0.13, 0.78, 0.94, 0.16)
				sb.shadow_size = 8
			"pressed":
				sb.bg_color = Color(0.09, 0.16, 0.28, 0.92)
				sb.border_color = Color("#BAE6FD")
				sb.set_border_width_all(1)
			"focus":
				sb.bg_color = Color(0.10, 0.16, 0.28, 0.82)
				sb.border_color = ACCENT_HYDRO
				sb.set_border_width_all(2)
			"disabled":
				sb.bg_color = Color(0.08, 0.10, 0.16, 0.45)
				sb.border_color = Color(0.50, 0.58, 0.70, 0.12)
				sb.set_border_width_all(1)
			_:
				sb.bg_color = Color(0.08, 0.12, 0.21, 0.72)
				sb.border_color = BORDER_GLASS
				sb.set_border_width_all(1)

	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


static func style_button(
	btn: Button,
	primary: bool = false,
	font_size: int = 17,
	icon_name: String = "",
	pill: bool = false
) -> void:
	var rad := 999 if pill else 12
	apply_font(btn, font_ui_semibold() if primary else font_ui())
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_stylebox_override("normal", make_button_style(primary, "normal", rad))
	btn.add_theme_stylebox_override("hover", make_button_style(primary, "hover", rad))
	btn.add_theme_stylebox_override("pressed", make_button_style(primary, "pressed", rad))
	btn.add_theme_stylebox_override("focus", make_button_style(primary, "focus", rad))
	btn.add_theme_stylebox_override("disabled", make_button_style(primary, "disabled", rad))

	if primary:
		btn.add_theme_color_override("font_color", Color("#F8FAFC"))
		btn.add_theme_color_override("font_hover_color", Color("#06111E"))
		btn.add_theme_color_override("font_pressed_color", Color("#06111E"))
		btn.add_theme_color_override("font_focus_color", Color("#F8FAFC"))
		btn.add_theme_color_override("icon_normal_color", Color("#F8FAFC"))
		btn.add_theme_color_override("icon_hover_color", Color("#06111E"))
		btn.add_theme_color_override("icon_pressed_color", Color("#06111E"))
		btn.add_theme_color_override("icon_focus_color", Color("#F8FAFC"))
	else:
		btn.add_theme_color_override("font_color", TEXT_LIGHT)
		btn.add_theme_color_override("font_hover_color", Color("#FFFFFF"))
		btn.add_theme_color_override("font_pressed_color", ACCENT_HYDRO)
		btn.add_theme_color_override("font_focus_color", Color("#FFFFFF"))
		btn.add_theme_color_override("icon_normal_color", Color("#BAE6FD"))
		btn.add_theme_color_override("icon_hover_color", Color("#FFFFFF"))
		btn.add_theme_color_override("icon_pressed_color", ACCENT_HYDRO)
		btn.add_theme_color_override("icon_focus_color", Color("#FFFFFF"))

	btn.add_theme_color_override("font_disabled_color", Color("#64748B"))
	btn.add_theme_color_override("icon_disabled_color", Color("#475569"))

	if icon_name != "":
		var tex := get_icon(icon_name)
		if tex != null:
			btn.icon = tex
			btn.add_theme_constant_override("icon_max_width", clampi(font_size + 2, 16, 22))
			btn.add_theme_constant_override("h_separation", 10)

	if not btn.has_meta("_trc_audio_wired"):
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


static func style_danger_button(btn: Button, font_size: int = 16, icon_name: String = "") -> void:
	style_button(btn, false, font_size, icon_name, false)
	var norm := make_button_style(false, "normal", 12)
	norm.bg_color = Color(0.28, 0.08, 0.11, 0.72)
	norm.border_color = Color(0.94, 0.32, 0.32, 0.45)
	var hov := make_button_style(false, "hover", 12)
	hov.bg_color = Color("#DC2626")
	hov.border_color = Color("#FCA5A5")
	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", hov)
	btn.add_theme_color_override("font_color", Color("#FCA5A5"))
	btn.add_theme_color_override("font_hover_color", Color("#FFFFFF"))
	btn.add_theme_color_override("icon_normal_color", Color("#FCA5A5"))
	btn.add_theme_color_override("icon_hover_color", Color("#FFFFFF"))


static func style_input(le: LineEdit, font_size: int = 17, mono: bool = false) -> void:
	apply_font(le, font_mono_bold() if mono else font_ui())
	le.add_theme_font_size_override("font_size", font_size)
	le.add_theme_color_override("font_color", TEXT_LIGHT)
	le.add_theme_color_override("font_placeholder_color", TEXT_MUTED)
	le.add_theme_color_override("caret_color", ACCENT_HYDRO)

	var norm := StyleBoxFlat.new()
	norm.bg_color = Color(0.05, 0.08, 0.14, 0.82)
	norm.border_color = BORDER_GLASS
	norm.set_border_width_all(1)
	norm.set_corner_radius_all(10)
	norm.content_margin_left = 14
	norm.content_margin_right = 14
	norm.content_margin_top = 8
	norm.content_margin_bottom = 8
	le.add_theme_stylebox_override("normal", norm)

	var foc := norm.duplicate() as StyleBoxFlat
	foc.border_color = ACCENT_HYDRO
	foc.set_border_width_all(2)
	le.add_theme_stylebox_override("focus", foc)


static func style_option_button(opt: OptionButton, font_size: int = 16) -> void:
	apply_font(opt, font_ui())
	opt.add_theme_font_size_override("font_size", font_size)
	opt.add_theme_color_override("font_color", TEXT_LIGHT)
	opt.add_theme_color_override("font_hover_color", Color("#FFFFFF"))
	opt.add_theme_stylebox_override("normal", make_button_style(false, "normal", 10))
	opt.add_theme_stylebox_override("hover", make_button_style(false, "hover", 10))
	opt.add_theme_stylebox_override("pressed", make_button_style(false, "pressed", 10))
	opt.add_theme_stylebox_override("focus", make_button_style(false, "focus", 10))


static func style_check_button(cb: CheckButton, font_size: int = 16) -> void:
	apply_font(cb, font_ui_semibold())
	cb.add_theme_font_size_override("font_size", font_size)
	cb.add_theme_color_override("font_color", TEXT_LIGHT)
	cb.add_theme_color_override("font_hover_color", Color("#FFFFFF"))
	cb.add_theme_color_override("font_pressed_color", ACCENT_HYDRO)
	cb.add_theme_color_override("font_focus_color", ACCENT_HYDRO)


static func style_progress_bar(bar: ProgressBar, fill_col: Color = ACCENT_HYDRO, radius: int = 999) -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.12, 0.20, 0.85)
	bg.border_color = Color(0.75, 0.89, 1.0, 0.12)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(radius)
	bar.add_theme_stylebox_override("background", bg)

	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_col
	fill.set_corner_radius_all(radius)
	bar.add_theme_stylebox_override("fill", fill)


static func make_divider() -> ColorRect:
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(0, 1)
	line.color = BORDER_GLASS
	return line


static func create_modal_backdrop(parent: Control, dim_alpha: float = 0.58) -> ColorRect:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.05, 0.10, dim_alpha)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if DisplayServer.get_name() != "headless":
		if _blur_shader == null and ResourceLoader.exists("res://assets/shaders/glass_blur.gdshader"):
			_blur_shader = ResourceLoader.load("res://assets/shaders/glass_blur.gdshader") as Shader
		if _blur_shader != null:
			var smat := ShaderMaterial.new()
			smat.shader = _blur_shader
			smat.set_shader_parameter("blur_amount", 2.0)
			smat.set_shader_parameter("tint_color", Color(0.03, 0.05, 0.11, dim_alpha))
			dim.material = smat
	parent.add_child(dim)
	return dim


static func animate_panel_enter(node: Control) -> void:
	if node == null or DisplayServer.get_name() == "headless":
		return
	node.modulate.a = 0.0
	var tw := node.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "modulate:a", 1.0, 0.20)


static func create_backdrop(parent: Control, bg_path: String = "", location_title: String = "") -> void:
	var tex := _load_texture_safe(bg_path)
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		parent.add_child(tr)

		# Атмосферный направленный градиент: плотнее слева под типографикой, прозрачнее справа под артом
		var grad := Gradient.new()
		grad.colors = PackedColorArray([Color(0.03, 0.05, 0.10, 0.80), Color(0.04, 0.06, 0.12, 0.30)])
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
		grad.colors = PackedColorArray([BG_NIGHT, BG_TWILIGHT])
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
		var loc := make_pill_badge(
			location_title.to_upper(),
			Color("#BAE6FD"),
			Color(0.05, 0.08, 0.15, 0.68),
			BORDER_GLASS,
			"flag",
			12
		)
		loc.anchor_left = 1.0
		loc.anchor_right = 1.0
		loc.anchor_top = 0.0
		loc.anchor_bottom = 0.0
		loc.offset_left = -390
		loc.offset_right = -28
		loc.offset_top = 22
		loc.offset_bottom = 54
		loc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(loc)
