shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Процедурный шейдер асфальта: накатанная траектория, анти-тайлинг зерна и лужи в дождь.
// Совместим с Forward+ и gl_compatibility (всего 3 sampler2D).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_tex : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;

uniform bool has_albedo_tex = false;
uniform bool has_normal_tex = false;
uniform bool has_roughness_tex = false;

uniform vec4 albedo_color : source_color = vec4(0.18, 0.19, 0.22, 1.0);
uniform float dry_roughness : hint_range(0.1, 1.0) = 0.85;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.55;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

uniform float rubber_line_strength : hint_range(0.0, 0.6) = 0.24;
uniform float dust_edge_strength : hint_range(0.0, 0.4) = 0.14;
uniform float anti_tile_strength : hint_range(0.0, 0.35) = 0.14;
uniform float puddle_scale : hint_range(0.01, 0.2) = 0.055;
uniform float puddle_coverage : hint_range(0.1, 0.95) = 0.58;
uniform float puddle_roughness : hint_range(0.01, 0.2) = 0.04;
uniform vec3 wet_sky_tint : source_color = vec3(0.65, 0.78, 0.92);

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p) {
	float v = 0.0;
	v += 0.65 * vnoise(p);
	v += 0.35 * vnoise(p * 2.13 + vec2(17.3, 9.7));
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float dist = length(VERTEX);
	float far_mix = smoothstep(35.0, 160.0, dist);
	mat2 rot_far = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8));

	vec2 uv_near = UV;
	vec2 uv_far = (rot_far * UV) * 0.31;

	vec3 base_col = albedo_color.rgb;
	if (has_albedo_tex) {
		vec3 t_near = texture(albedo_tex, uv_near).rgb;
		vec3 t_far = texture(albedo_tex, uv_far).rgb;
		base_col *= mix(t_near, t_far, far_mix);
	}

	float base_rgh = dry_roughness;
	if (has_roughness_tex) {
		float r_near = texture(roughness_tex, uv_near).r;
		float r_far = texture(roughness_tex, uv_far).r;
		base_rgh = clamp(mix(r_near, r_far, far_mix) * dry_roughness, 0.12, 1.0);
	}

	// Анти-тайлинг: лёгкая макро-вариация зерна в мировых координатах
	float macro_n = fbm2(v_world_pos.xz * 0.032) - 0.5;
	base_col *= (1.0 + macro_n * anti_tile_strength * 2.0);

	// Накатанная гоночная траектория (rubbered-in line) с мягким смещением
	float groove_c = 0.5 + sin(v_world_pos.x * 0.013 + v_world_pos.z * 0.011) * 0.08;
	float d_center = abs(UV.x - groove_c);
	float band_main = 1.0 - smoothstep(0.06, 0.28, d_center);
	float tire_l = 1.0 - smoothstep(0.015, 0.085, abs(UV.x - (groove_c - 0.085)));
	float tire_r = 1.0 - smoothstep(0.015, 0.085, abs(UV.x - (groove_c + 0.085)));
	float rubber = clamp(band_main * 0.60 + max(tire_l, tire_r) * 0.55, 0.0, 1.0);

	base_col *= (1.0 - rubber * rubber_line_strength);
	base_rgh = clamp(base_rgh - rubber * 0.08, 0.12, 1.0);

	// Более светлые пыльные края полотна
	float edge = smoothstep(0.32, 0.49, abs(UV.x - 0.5));
	vec3 dust_tint = mix(base_col, base_col * 1.18 + vec3(0.028, 0.024, 0.018), dust_edge_strength);
	base_col = mix(base_col, dust_tint, edge);
	base_rgh = clamp(base_rgh + edge * 0.07, 0.12, 1.0);

	// Влажность и лужи в дождь
	float w = clamp(wetness, 0.0, 1.0);
	float p_noise = fbm2(v_world_pos.xz * puddle_scale) + edge * 0.14;
	float p_thresh = 1.0 - puddle_coverage;
	float puddle = smoothstep(p_thresh, p_thresh + 0.22, p_noise) * smoothstep(0.08, 0.85, w);

	base_col *= mix(1.0, 0.46, w) * mix(1.0, 0.82, puddle);
	float wet_rgh = mix(base_rgh, 0.22, w);
	float final_rgh = mix(wet_rgh, puddle_roughness, puddle);

	// Лёгкий френель-блик неба в лужах (работает и на gl_compatibility)
	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 4.0);
	base_col = mix(base_col, wet_sky_tint, clamp(fresnel * puddle * 0.22, 0.0, 0.30));

	ALBEDO = clamp(base_col, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(final_rgh, 0.02, 1.0);
	SPECULAR = mix(0.50, 0.85, max(w * 0.55, puddle));
	CLEARCOAT = clamp(w * 0.65 + puddle * 0.35, 0.0, 1.0);
	CLEARCOAT_ROUGHNESS = mix(0.30, 0.03, max(w * 0.60, puddle));

	if (has_normal_tex) {
		vec3 n_near = texture(normal_tex, uv_near).rgb;
		vec3 n_far = texture(normal_tex, uv_far).rgb;
		NORMAL_MAP = mix(n_near, n_far, far_mix);
		NORMAL_MAP_DEPTH = normal_strength * (1.0 - far_mix * 0.35) * (1.0 - puddle * 0.90);
	}
}
