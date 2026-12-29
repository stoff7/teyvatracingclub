class_name TrackMaterialLibrary
extends RefCounted
## Библиотека процедурных бесшовных PBR-текстур и материалов для трасс, грунта, архитектуры и природы.

static var _cache: Dictionary = {}


static func _load_external_pbr(folder_name: String) -> Dictionary:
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


static func get_asphalt_pbr_set() -> Dictionary:
	return _load_external_pbr("asphalt")


static func _tex_from_image(img: Image) -> ImageTexture:
	if img.has_mipmaps() == false:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _make_normal_tex(height_img: Image, strength: float) -> ImageTexture:
	var n_img := height_img.duplicate() as Image
	if n_img == null:
		return null
	n_img.bump_map_to_normal_map(strength)
	n_img.generate_mipmaps()
	return ImageTexture.create_from_image(n_img)


static func _noise_image(
	seed_val: int,
	freq: float,
	noise_type: FastNoiseLite.NoiseType = FastNoiseLite.TYPE_SIMPLEX_SMOOTH,
	fractal_type: FastNoiseLite.FractalType = FastNoiseLite.FRACTAL_FBM,
	octaves: int = 3,
	cellular_ret: FastNoiseLite.CellularReturnType = FastNoiseLite.RETURN_DISTANCE2_SUB,
	size: int = 128
) -> Image:
	var n := FastNoiseLite.new()
	n.seed = seed_val
	n.frequency = freq
	n.noise_type = noise_type
	n.fractal_type = fractal_type
	n.fractal_octaves = octaves
	if noise_type == FastNoiseLite.TYPE_CELLULAR:
		n.cellular_return_type = cellular_ret
	var img := n.get_seamless_image(size, size, false, false, 0.12)
	if img == null:
		img = Image.create(size, size, false, Image.FORMAT_L8)
		img.fill(Color(0.5, 0.5, 0.5))
	return img


static func get_ground_material(biome: String, base_color: Color, base_roughness: float) -> StandardMaterial3D:
	var key := "ground_%s_%s_%.2f" % [biome, base_color.to_html(false), base_roughness]
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D

	var ext_pbr := _load_external_pbr("ground_" + biome)
	if ext_pbr.is_empty():
		ext_pbr = _load_external_pbr("ground_default")
	if ext_pbr.has("albedo"):
		var ext_mat := StandardMaterial3D.new()
		ext_mat.albedo_texture = ext_pbr["albedo"] as Texture2D
		ext_mat.albedo_color = base_color.lerp(Color.WHITE, 0.70)
		if ext_pbr.has("normal"):
			ext_mat.normal_enabled = true
			ext_mat.normal_texture = ext_pbr["normal"] as Texture2D
			ext_mat.normal_scale = 1.0
		if ext_pbr.has("roughness"):
			ext_mat.roughness_texture = ext_pbr["roughness"] as Texture2D
			ext_mat.roughness = 1.0
		else:
			ext_mat.roughness = base_roughness
		ext_mat.uv1_scale = Vector3(240.0, 240.0, 1.0)
		ext_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_cache[key] = ext_mat
		return ext_mat

	var sz := 128
	var h_coarse := _noise_image(biome.hash() + 101, 0.045, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 3, FastNoiseLite.RETURN_DISTANCE, sz)
	var h_fine := _noise_image(biome.hash() + 307, 0.14, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 2, FastNoiseLite.RETURN_DISTANCE, sz)
	var h_cell: Image = null
	if biome == "fontaine" or biome == "natlan":
		h_cell = _noise_image(biome.hash() + 509, 0.08, FastNoiseLite.TYPE_CELLULAR, FastNoiseLite.FRACTAL_NONE, 1, FastNoiseLite.RETURN_DISTANCE2_SUB, sz)

	var albedo_img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var height_img := Image.create(sz, sz, false, Image.FORMAT_L8)
	var rough_img := Image.create(sz, sz, false, Image.FORMAT_L8)
	var emit_img: Image = null
	if biome == "natlan":
		emit_img = Image.create(sz, sz, false, Image.FORMAT_RGBA8)

	for y: int in range(sz):
		for x: int in range(sz):
			var c_val := h_coarse.get_pixel(x, y).r
			var f_val := h_fine.get_pixel(x, y).r
			var hv := c_val * 0.65 + f_val * 0.35
			var col := base_color
			var r_val := clampf(base_roughness + (f_val - 0.5) * 0.16, 0.35, 0.99)
			var u := float(x) / float(sz)
			var pix_hash := ((x * 73856093) ^ (y * 19349663) ^ ((x + y) * 83492791)) & 1023

			match biome:
				"mondstadt":
					var clover := base_color.lightened(0.24)
					var moss := base_color.darkened(0.26)
					col = moss.lerp(clover, clampf(c_val * 1.15, 0.0, 1.0))
					col = col.lerp(col.lightened(0.14), clampf((f_val - 0.5) * 0.6, 0.0, 0.35))
					if pix_hash < 5:
						col = Color("#FEF08A") if (pix_hash % 2 == 0) else Color("#F8FAFC")
				"liyue":
					var ochre := base_color.lightened(0.20)
					var amber_moss := Color("#6B5B2A")
					var streak := clampf(c_val * 0.7 + sin(u * TAU * 4.0 + f_val * 3.5) * 0.15 + 0.15, 0.0, 1.0)
					col = amber_moss.lerp(ochre, streak)
					hv = clampf(hv * 0.75 + streak * 0.25, 0.0, 1.0)
				"inazuma":
					var violet_moss := base_color.darkened(0.22)
					var twilight_turf := base_color.lightened(0.18)
					col = violet_moss.lerp(twilight_turf, c_val)
					if pix_hash < 16:
						col = Color("#F9A8D4") if (pix_hash % 3 != 0) else Color("#F472B6")
				"sumeru_forest":
					var humus := base_color.darkened(0.32)
					var fern := Color("#22A052")
					col = humus.lerp(base_color, clampf(c_val * 1.2, 0.0, 1.0))
					if f_val > 0.62:
						col = col.lerp(fern, clampf((f_val - 0.62) * 2.2, 0.0, 0.75))
				"sumeru_desert":
					var wave := 0.5 + 0.5 * sin(u * TAU * 8.0 + c_val * 5.0)
					hv = clampf(wave * 0.65 + f_val * 0.35, 0.0, 1.0)
					col = base_color.darkened(0.18).lerp(base_color.lightened(0.22), hv)
				"fontaine":
					var cell_v := h_cell.get_pixel(x, y).r if h_cell != null else 0.5
					var is_grout := cell_v < 0.08
					hv = 0.18 if is_grout else clampf(0.65 + f_val * 0.30, 0.0, 1.0)
					var stone := base_color.lerp(Color("#94A3B8"), f_val * 0.35)
					col = stone.darkened(0.45) if is_grout else stone.lightened(0.12 if (cell_v > 0.55) else 0.0)
					r_val = 0.92 if is_grout else clampf(0.62 + f_val * 0.20, 0.45, 0.85)
				"natlan":
					var crack_v := h_cell.get_pixel(x, y).r if h_cell != null else 0.5
					var is_crack := crack_v < 0.075
					var magma_glow := clampf(1.0 - crack_v / 0.075, 0.0, 1.0) if is_crack else 0.0
					hv = clampf((0.15 if is_crack else 0.72) + f_val * 0.22, 0.0, 1.0)
					var basalt := Color("#271A1C").lerp(base_color, clampf(c_val * 1.1, 0.0, 1.0))
					col = basalt.lerp(Color("#FB923C"), magma_glow * 0.85)
					if emit_img != null:
						emit_img.set_pixel(x, y, Color(1.0, 0.38, 0.08, 1.0) * magma_glow)
				"nodkrai":
					var slate := base_color.darkened(0.25)
					var lichen := Color("#64748B").lerp(Color("#A7F3D0"), 0.25)
					col = slate.lerp(lichen, clampf(c_val * 0.9 + (f_val - 0.5) * 0.3, 0.0, 1.0))
				"snezhnaya":
					var drift := 0.5 + 0.5 * sin(u * TAU * 4.0 + c_val * 4.5)
					hv = clampf(drift * 0.55 + f_val * 0.45, 0.0, 1.0)
					var ice_shadow := Color("#93C5FD").lerp(base_color, 0.55)
					col = ice_shadow.lerp(Color("#F8FAFC"), clampf(hv * 1.1, 0.0, 1.0))
					r_val = clampf(0.42 + (1.0 - hv) * 0.34, 0.35, 0.82)
				_:
					col = base_color.darkened(0.15).lerp(base_color.lightened(0.15), hv)

			albedo_img.set_pixel(x, y, Color(col.r, col.g, col.b, 1.0))
			height_img.set_pixel(x, y, Color(hv, hv, hv, 1.0))
			rough_img.set_pixel(x, y, Color(r_val, r_val, r_val, 1.0))

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _tex_from_image(albedo_img)
	mat.normal_enabled = true
	var n_strength := 2.6
	if biome == "sumeru_desert" or biome == "fontaine" or biome == "natlan":
		n_strength = 3.6
	mat.normal_texture = _make_normal_tex(height_img, n_strength)
	mat.normal_scale = 1.25 if (biome in ["sumeru_desert", "fontaine", "natlan"]) else 0.85
	mat.roughness_texture = _tex_from_image(rough_img)
	mat.roughness = 1.0
	if emit_img != null:
		mat.emission_enabled = true
		mat.emission_texture = _tex_from_image(emit_img)
		mat.emission = Color.WHITE
		mat.emission_energy_multiplier = 1.35
	mat.uv1_scale = Vector3(240.0, 240.0, 1.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func get_runoff_material(biome: String) -> StandardMaterial3D:
	var key := "runoff_%s" % biome
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D

	var ext_pbr := _load_external_pbr("runoff_" + biome)
	if ext_pbr.is_empty():
		ext_pbr = _load_external_pbr("runoff")
	if ext_pbr.has("albedo"):
		var ext_mat := StandardMaterial3D.new()
		ext_mat.albedo_texture = ext_pbr["albedo"] as Texture2D
		if ext_pbr.has("normal"):
			ext_mat.normal_enabled = true
			ext_mat.normal_texture = ext_pbr["normal"] as Texture2D
			ext_mat.normal_scale = 1.0
		if ext_pbr.has("roughness"):
			ext_mat.roughness_texture = ext_pbr["roughness"] as Texture2D
			ext_mat.roughness = 1.0
		else:
			ext_mat.roughness = 0.94
		ext_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		ext_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_cache[key] = ext_mat
		return ext_mat

	var base_col := Color("#9E9589")
	match biome:
		"fontaine":
			base_col = Color("#8D99AE")
		"liyue":
			base_col = Color("#B89F7A")
		"inazuma":
			base_col = Color("#3F354D")
		"sumeru_desert":
			base_col = Color("#C2955A")
		"natlan":
			base_col = Color("#57291E")
		"nodkrai":
			base_col = Color("#64748B")
		"snezhnaya":
			base_col = Color("#7C8EA3")
		"sumeru_forest":
			base_col = Color("#7E7968")

	var sz := 128
	var h_coarse := _noise_image(biome.hash() + 911, 0.12, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 2, FastNoiseLite.RETURN_DISTANCE, sz)
	var albedo_img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var height_img := Image.create(sz, sz, false, Image.FORMAT_L8)

	for y: int in range(sz):
		for x: int in range(sz):
			var c := h_coarse.get_pixel(x, y).r
			var pebble := float(((x * 1619) ^ (y * 31337) ^ (x * y * 6971)) & 255) / 255.0
			var hv := clampf(c * 0.45 + pebble * 0.55, 0.0, 1.0)
			var col := base_col.darkened(0.22).lerp(base_col.lightened(0.22), hv)
			albedo_img.set_pixel(x, y, col)
			height_img.set_pixel(x, y, Color(hv, hv, hv, 1.0))

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _tex_from_image(albedo_img)
	mat.normal_enabled = true
	mat.normal_texture = _make_normal_tex(height_img, 3.2)
	mat.normal_scale = 1.1
	mat.roughness = 0.94
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func get_barrier_material(wall_color: Color, accent_color: Color) -> StandardMaterial3D:
	var key := "barrier_%s_%s" % [wall_color.to_html(false), accent_color.to_html(false)]
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D

	var w := 128
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var h_img := Image.create(w, h, false, Image.FORMAT_L8)
	for y: int in range(h):
		var v := float(y) / float(h)
		for x: int in range(w):
			var grain := 0.92 + float(((x * 4999) ^ (y * 7919)) & 63) / 63.0 * 0.14
			var col := wall_color * grain
			var hv := 0.55
			if v < 0.20:
				# Нижний резиновый/тёмный отбойник + полоса контакта
				col = Color(0.14, 0.16, 0.20) * grain
				hv = 0.35
			elif v >= 0.46 and v <= 0.72:
				# Спонсорская гоночная полоса в цветах этапа (чередование блоков)
				var block_alt := ((x / 32) % 2 == 0)
				col = (accent_color if block_alt else Color(0.95, 0.97, 0.99)) * grain
				hv = 0.72
			elif v > 0.90:
				# Верхняя защитная кромка Tecpro
				col = accent_color.lerp(wall_color, 0.5) * grain
				hv = 0.80
			if x % 32 == 0:
				col = col.darkened(0.25)
				hv = 0.20
			img.set_pixel(x, y, Color(col.r, col.g, col.b, 1.0))
			h_img.set_pixel(x, y, Color(hv, hv, hv, 1.0))

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _tex_from_image(img)
	mat.normal_enabled = true
	mat.normal_texture = _make_normal_tex(h_img, 2.0)
	mat.normal_scale = 0.6
	mat.roughness = 0.58
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func get_asphalt_normal_texture() -> ImageTexture:
	if _cache.has("asphalt_normal"):
		return _cache["asphalt_normal"] as ImageTexture
	var sz := 128
	var h_img := Image.create(sz, sz, false, Image.FORMAT_L8)
	for y: int in range(sz):
		for x: int in range(sz):
			var hv := float(((x * 73856093) ^ (y * 19349663) ^ ((x + y) * 83492791)) & 255) / 255.0
			h_img.set_pixel(x, y, Color(hv, hv, hv, 1.0))
	var tex := _make_normal_tex(h_img, 2.2)
	_cache["asphalt_normal"] = tex
	return tex


static func get_bark_material(tint: Color) -> StandardMaterial3D:
	var key := "bark_%s" % tint.to_html(false)
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D

	var sz := 64
	var noise := _noise_image(tint.to_html(false).hash() + 42, 0.16, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_RIDGED, 2, FastNoiseLite.RETURN_DISTANCE, sz)
	var a_img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var h_img := Image.create(sz, sz, false, Image.FORMAT_L8)
	for y: int in range(sz):
		for x: int in range(sz):
			# Вертикальные борозды коры
			var v_stripe := 0.5 + 0.5 * sin(float(x) / float(sz) * TAU * 10.0 + noise.get_pixel(x, y).r * 3.0)
			var hv := clampf(v_stripe * 0.65 + noise.get_pixel(x, y).r * 0.35, 0.0, 1.0)
			var col := tint.darkened(0.32).lerp(tint.lightened(0.22), hv)
			a_img.set_pixel(x, y, col)
			h_img.set_pixel(x, y, Color(hv, hv, hv, 1.0))

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _tex_from_image(a_img)
	mat.normal_enabled = true
	mat.normal_texture = _make_normal_tex(h_img, 2.8)
	mat.normal_scale = 0.9
	mat.roughness = 0.90
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func get_foliage_material(use_vertex_color: bool = true, base_tint: Color = Color.WHITE) -> StandardMaterial3D:
	var key := "foliage_%s_%s" % [str(use_vertex_color), base_tint.to_html(false)]
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D

	var sz := 128
	var n1 := _noise_image(701, 0.11, FastNoiseLite.TYPE_CELLULAR, FastNoiseLite.FRACTAL_NONE, 1, FastNoiseLite.RETURN_DISTANCE, sz)
	var n2 := _noise_image(733, 0.18, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 2, FastNoiseLite.RETURN_DISTANCE, sz)
	var a_img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var h_img := Image.create(sz, sz, false, Image.FORMAT_L8)
	for y: int in range(sz):
		for x: int in range(sz):
			var c1 := n1.get_pixel(x, y).r
			var c2 := n2.get_pixel(x, y).r
			var hv := clampf((1.0 - c1) * 0.6 + c2 * 0.4, 0.0, 1.0)
			var shade := 0.72 + hv * 0.38
			var col := Color(base_tint.r * shade, base_tint.g * shade, base_tint.b * shade, 1.0)
			a_img.set_pixel(x, y, col)
			h_img.set_pixel(x, y, Color(hv, hv, hv, 1.0))

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _tex_from_image(a_img)
	mat.normal_enabled = true
	mat.normal_texture = _make_normal_tex(h_img, 2.4)
	mat.normal_scale = 0.75
	mat.roughness = 0.82
	mat.vertex_color_use_as_albedo = use_vertex_color
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func get_rock_material(base_color: Color, use_triplanar: bool = true, use_vertex_color: bool = false) -> StandardMaterial3D:
	var key := "rock_%s_%s_%s" % [base_color.to_html(false), str(use_triplanar), str(use_vertex_color)]
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D

	var sz := 128
	var n1 := _noise_image(base_color.to_html(false).hash() + 811, 0.06, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_RIDGED, 3, FastNoiseLite.RETURN_DISTANCE, sz)
	var n2 := _noise_image(base_color.to_html(false).hash() + 859, 0.17, FastNoiseLite.TYPE_CELLULAR, FastNoiseLite.FRACTAL_NONE, 1, FastNoiseLite.RETURN_DISTANCE2_SUB, sz)
	var a_img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var h_img := Image.create(sz, sz, false, Image.FORMAT_L8)
	for y: int in range(sz):
		for x: int in range(sz):
			var hv := clampf(n1.get_pixel(x, y).r * 0.65 + n2.get_pixel(x, y).r * 0.35, 0.0, 1.0)
			var col := base_color.darkened(0.28).lerp(base_color.lightened(0.24), hv)
			a_img.set_pixel(x, y, col)
			h_img.set_pixel(x, y, Color(hv, hv, hv, 1.0))

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _tex_from_image(a_img)
	mat.normal_enabled = true
	mat.normal_texture = _make_normal_tex(h_img, 3.6)
	mat.normal_scale = 1.25
	mat.roughness = 0.90
	mat.vertex_color_use_as_albedo = use_vertex_color
	if use_triplanar:
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3(0.06, 0.06, 0.06)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func get_building_wall_material(base_color: Color, lit_windows: bool = false, window_color: Color = Color("#FDE68A")) -> StandardMaterial3D:
	var key := "bwall_%s_%s_%s" % [base_color.to_html(false), str(lit_windows), window_color.to_html(false)]
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D

	var sz := 128
	var a_img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var h_img := Image.create(sz, sz, false, Image.FORMAT_L8)
	var e_img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8) if lit_windows else null

	for y: int in range(sz):
		var cy := y % 32
		var in_win_y := cy >= 8 and cy <= 22
		for x: int in range(sz):
			var cx := x % 24
			var in_win_x := cx >= 6 and cx <= 17
			var grain := 0.92 + float(((x * 3571) ^ (y * 7907)) & 31) / 31.0 * 0.14
			var col := base_color * grain
			var hv := 0.70
			var win_glow := 0.0
			if in_win_y and in_win_x:
				col = window_color if lit_windows else Color("#1E293B")
				hv = 0.25
				win_glow = 1.0 if lit_windows else 0.0
			elif cy < 2:
				col = base_color.darkened(0.22)
				hv = 0.50
			a_img.set_pixel(x, y, Color(col.r, col.g, col.b, 1.0))
			h_img.set_pixel(x, y, Color(hv, hv, hv, 1.0))
			if e_img != null:
				e_img.set_pixel(x, y, Color(window_color.r, window_color.g, window_color.b, 1.0) * win_glow)

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _tex_from_image(a_img)
	mat.normal_enabled = true
	mat.normal_texture = _make_normal_tex(h_img, 2.0)
	mat.normal_scale = 0.7
	mat.roughness = 0.75
	if e_img != null:
		mat.emission_enabled = true
		mat.emission_texture = _tex_from_image(e_img)
		mat.emission = Color.WHITE
		mat.emission_energy_multiplier = 1.15
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.22, 0.22, 0.22)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func get_roof_material(base_color: Color) -> StandardMaterial3D:
	var key := "roof_%s" % base_color.to_html(false)
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D

	var sz := 64
	var a_img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var h_img := Image.create(sz, sz, false, Image.FORMAT_L8)
	for y: int in range(sz):
		var row := y / 8
		var ry := y % 8
		for x: int in range(sz):
			var rx := (x + (row % 2) * 8) % 16
			var seam := (ry == 0 or rx == 0)
			var hv := 0.25 if seam else (0.60 + float(ry) / 14.0)
			var col := base_color.darkened(0.28) if seam else base_color.lerp(base_color.lightened(0.18), hv)
			a_img.set_pixel(x, y, col)
			h_img.set_pixel(x, y, Color(hv, hv, hv, 1.0))

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _tex_from_image(a_img)
	mat.normal_enabled = true
	mat.normal_texture = _make_normal_tex(h_img, 2.2)
	mat.normal_scale = 0.85
	mat.roughness = 0.62
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.35, 0.35, 0.35)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func get_water_material(biome: String) -> StandardMaterial3D:
	var key := "water_%s" % biome
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D

	var sz := 128
	var n_wave := _noise_image(biome.hash() + 991, 0.08, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 3, FastNoiseLite.RETURN_DISTANCE, sz)
	var mat := StandardMaterial3D.new()
	if biome == "natlan":
		var a_img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
		for y: int in range(sz):
			for x: int in range(sz):
				var v := n_wave.get_pixel(x, y).r
				var col := Color("#7C2D12").lerp(Color("#FB923C"), clampf(v * 1.35, 0.0, 1.0))
				a_img.set_pixel(x, y, col)
		mat.albedo_texture = _tex_from_image(a_img)
		mat.emission_enabled = true
		mat.emission = Color("#F97316")
		mat.emission_energy_multiplier = 1.65
		mat.roughness = 0.35
	else:
		var base_w := Color("#0284C7")
		match biome:
			"inazuma":
				base_w = Color("#312E81")
			"liyue":
				base_w = Color("#0D9488")
			"nodkrai":
				base_w = Color("#1E3A5F")
			"fontaine":
				base_w = Color("#0369A1")
		mat.albedo_color = base_w
		mat.metallic = 0.30
		mat.roughness = 0.14
	mat.normal_enabled = true
	mat.normal_texture = _make_normal_tex(n_wave, 2.4)
	mat.normal_scale = 0.45
	mat.uv1_scale = Vector3(24.0, 24.0, 1.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func get_water_shader_material(biome: String, sky_horizon: Color) -> Material:
	var key := "water_sh_%s_%s" % [biome, sky_horizon.to_html(false)]
	if _cache.has(key):
		return _cache[key] as Material
	var sh_path := "res://assets/shaders/water_surface.gdshader"
	if not ResourceLoader.exists(sh_path):
		return get_water_material(biome)
	var sh := load(sh_path) as Shader
	if sh == null:
		return get_water_material(biome)

	var deep_col := Color("#0C4A6E")
	var shallow_col := Color("#0284C7")
	match biome:
		"fontaine":
			deep_col = Color("#04396C")
			shallow_col = Color("#0EA5E9")
		"liyue":
			deep_col = Color("#0B4F4A")
			shallow_col = Color("#14B8A6")
		"inazuma":
			deep_col = Color("#1E1B4B")
			shallow_col = Color("#4338CA")
		"nodkrai":
			deep_col = Color("#102A43")
			shallow_col = Color("#38BDF8")
		"snezhnaya":
			deep_col = Color("#172554")
			shallow_col = Color("#60A5FA")
		"sumeru_forest":
			deep_col = Color("#064E3B")
			shallow_col = Color("#10B981")

	var n_tex_key := "water_wave_normal_256"
	var n_tex: ImageTexture = null
	if _cache.has(n_tex_key):
		n_tex = _cache[n_tex_key] as ImageTexture
	else:
		var n_img := _noise_image(409, 0.08, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 3, FastNoiseLite.RETURN_DISTANCE, 256)
		n_tex = _make_normal_tex(n_img, 2.6)
		_cache[n_tex_key] = n_tex

	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("normal_tex", n_tex)
	sm.set_shader_parameter("deep_color", deep_col)
	sm.set_shader_parameter("shallow_color", shallow_col)
	sm.set_shader_parameter("sky_horizon_color", sky_horizon)
	sm.set_shader_parameter("animate_waves", true)
	_cache[key] = sm
	return sm


static func get_billboard_material(primary: Color, secondary: Color) -> StandardMaterial3D:
	var key := "billboard_%s_%s" % [primary.to_html(false), secondary.to_html(false)]
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D

	var w := 128
	var h := 32
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y: int in range(h):
		var v := float(y) / float(h)
		for x: int in range(w):
			var u := float(x) / float(w)
			var col := primary
			if v < 0.14 or v > 0.86:
				col = Color("#0F172A")
			elif int(u * 4.0) % 2 == 1:
				col = secondary
			elif absf(v - 0.5) < 0.08:
				col = Color("#F8FAFC")
			img.set_pixel(x, y, col)

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _tex_from_image(img)
	mat.roughness = 0.48
	mat.emission_enabled = true
	mat.emission = primary.lerp(secondary, 0.5)
	mat.emission_energy_multiplier = 0.25
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func get_terrain_splat_material(track_id: String, terrain_cfg: Dictionary, rock_triplanar: bool = true) -> ShaderMaterial:
	var key := "terrain_splat_%s" % track_id
	if _cache.has(key):
		var cached := _cache[key] as ShaderMaterial
		cached.set_shader_parameter("rock_triplanar", rock_triplanar)
		return cached

	var sm := ShaderMaterial.new()
	if ResourceLoader.exists("res://assets/shaders/terrain_splat.gdshader"):
		var sh := load("res://assets/shaders/terrain_splat.gdshader") as Shader
		if sh != null:
			sm.shader = sh

	var defaults: Dictionary = {
		"base": {"tex": "", "tint": "#808080", "uv": 0.045, "roughness": 0.90},
		"rock": {"tex": "rock_generic", "tint": "#787878", "uv": 0.030, "roughness": 0.92},
		"detail": {"tex": "dirt_dry", "tint": "#8C7860", "uv": 0.060, "roughness": 0.88},
	}
	for layer_name: String in ["base", "rock", "detail"]:
		var def_l: Dictionary = defaults[layer_name]
		var layer_v: Variant = terrain_cfg.get(layer_name, {})
		var layer_cfg: Dictionary = (layer_v as Dictionary) if (layer_v is Dictionary) else {}
		var tex_folder := str(layer_cfg.get("tex", def_l["tex"]))
		var tint_str := str(layer_cfg.get("tint", def_l["tint"]))
		var uv_scale := float(layer_cfg.get("uv", def_l["uv"]))
		var rgh_val := float(layer_cfg.get("roughness", def_l["roughness"]))

		sm.set_shader_parameter("%s_tint" % layer_name, Color.from_string(tint_str, Color.WHITE))
		sm.set_shader_parameter("%s_uv" % layer_name, uv_scale)
		sm.set_shader_parameter("%s_roughness" % layer_name, rgh_val)

		var pbr := _load_external_pbr(tex_folder)
		if pbr.has("albedo"):
			sm.set_shader_parameter("%s_albedo" % layer_name, pbr["albedo"] as Texture2D)
			sm.set_shader_parameter("has_%s_albedo" % layer_name, true)
		else:
			sm.set_shader_parameter("has_%s_albedo" % layer_name, false)

		if pbr.has("normal"):
			sm.set_shader_parameter("%s_normal" % layer_name, pbr["normal"] as Texture2D)
			sm.set_shader_parameter("has_%s_normal" % layer_name, true)
		else:
			sm.set_shader_parameter("has_%s_normal" % layer_name, false)

	sm.set_shader_parameter("macro_variation", float(terrain_cfg.get("macro_variation", 0.18)))
	sm.set_shader_parameter("rock_triplanar", rock_triplanar)
	_cache[key] = sm
	return sm


static func get_catch_fence_material() -> StandardMaterial3D:
	var key := "catch_fence_wire"
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D

	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var wire_col := Color(0.23, 0.26, 0.30, 1.0)
	for y: int in range(sz):
		for x: int in range(sz):
			var d1 := absf(float((x + y) % 16) - 8.0)
			var d2 := absf(float(((x - y) + sz * 4) % 16) - 8.0)
			var is_frame := (y < 2 or y >= sz - 2)
			if is_frame or d1 < 0.75 or d2 < 0.75:
				img.set_pixel(x, y, wire_col)

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _tex_from_image(img)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.35
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.metallic = 0.35
	mat.roughness = 0.62
	mat.uv1_scale = Vector3(7.0, 2.5, 1.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func create_road_shader_material(
	base_color: Color,
	dry_roughness: float,
	albedo_tex: Texture2D,
	normal_tex: Texture2D,
	normal_strength: float,
	roughness_tex: Texture2D,
	sky_tint: Color,
	is_pit: bool = false
) -> ShaderMaterial:
	var sh_path := "res://assets/shaders/road_surface.gdshader"
	if not ResourceLoader.exists(sh_path):
		return null
	var sh := load(sh_path) as Shader
	if sh == null:
		return null

	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("albedo_color", base_color)
	sm.set_shader_parameter("dry_roughness", clampf(dry_roughness, 0.1, 1.0))
	sm.set_shader_parameter("normal_strength", normal_strength)
	sm.set_shader_parameter("wetness", 0.0)
	sm.set_shader_parameter("wet_sky_tint", sky_tint)
	sm.set_shader_parameter("rubber_line_strength", 0.10 if is_pit else 0.24)
	sm.set_shader_parameter("dust_edge_strength", 0.08 if is_pit else 0.14)
	if albedo_tex != null:
		sm.set_shader_parameter("albedo_tex", albedo_tex)
		sm.set_shader_parameter("has_albedo_tex", true)
	else:
		sm.set_shader_parameter("has_albedo_tex", false)
	if normal_tex != null:
		sm.set_shader_parameter("normal_tex", normal_tex)
		sm.set_shader_parameter("has_normal_tex", true)
	else:
		sm.set_shader_parameter("has_normal_tex", false)
	if roughness_tex != null:
		sm.set_shader_parameter("roughness_tex", roughness_tex)
		sm.set_shader_parameter("has_roughness_tex", true)
	else:
		sm.set_shader_parameter("has_roughness_tex", false)
	return sm
