shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 3-layer splat terrain shader compatible with Godot gl_compatibility (OpenGL 3 / WebGL 2).
// Total samplers: 9 (3 layers x albedo/normal/roughness), safely under the 16-sampler limit.
// Vertex color channels: R = rock weight, G = detail weight, B = macro brightness variation.

uniform sampler2D base_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D base_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D base_roughness : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_roughness : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D detail_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_roughness : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 base_tint : source_color = vec4(1.0);
uniform vec4 rock_tint : source_color = vec4(1.0);
uniform vec4 detail_tint : source_color = vec4(1.0);

uniform float base_uv = 0.045;
uniform float rock_uv = 0.030;
uniform float detail_uv = 0.060;
uniform float macro_variation = 0.18;
uniform bool rock_triplanar = true;

uniform bool has_base_albedo = false;
uniform bool has_base_normal = false;
uniform bool has_base_roughness = false;

uniform bool has_rock_albedo = false;
uniform bool has_rock_normal = false;
uniform bool has_rock_roughness = false;

uniform bool has_detail_albedo = false;
uniform bool has_detail_normal = false;
uniform bool has_detail_roughness = false;

varying vec3 world_pos;
varying vec3 world_norm;
varying vec3 splat_weights;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	splat_weights = COLOR.rgb;
}

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

float height_blend_factor(float weight, float h_a, float h_b) {
	float w = clamp(weight, 0.0, 1.0);
	float depth = 0.22;
	float ma = max(h_a * (1.0 - w), h_b * w) - depth;
	float ba = max(h_a * (1.0 - w) - ma, 0.0);
	float bb = max(h_b * w - ma, 0.0);
	float denom = ba + bb;
	return (denom > 0.0001) ? (bb / denom) : w;
}

vec3 sample_dual_color(sampler2D tex, vec2 uv_near, vec2 uv_far, float far_mix) {
	return mix(texture(tex, uv_near).rgb, texture(tex, uv_far).rgb, far_mix);
}

float sample_dual_r(sampler2D tex, vec2 uv_near, vec2 uv_far, float far_mix) {
	return mix(texture(tex, uv_near).r, texture(tex, uv_far).r, far_mix);
}

void fragment() {
	float dist = length(VERTEX);
	float far_mix = smoothstep(45.0, 220.0, dist);
	mat2 rot_far = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8));

	// Dual-scale world-XZ UVs for base & detail (and fallback rock)
	vec2 b_uv_near = world_pos.xz * base_uv;
	vec2 b_uv_far = (rot_far * b_uv_near) * 0.23;

	vec2 d_uv_near = world_pos.xz * detail_uv;
	vec2 d_uv_far = (rot_far * d_uv_near) * 0.25;

	vec2 r_uv_near = world_pos.xz * rock_uv;
	vec2 r_uv_far = (rot_far * r_uv_near) * 0.27;

	// Base layer
	vec3 b_col = has_base_albedo ? sample_dual_color(base_albedo, b_uv_near, b_uv_far, far_mix) * base_tint.rgb : base_tint.rgb;
	vec3 b_nrm = has_base_normal ? sample_dual_color(base_normal, b_uv_near, b_uv_far, far_mix) : vec3(0.5, 0.5, 1.0);
	float b_rgh = has_base_roughness ? sample_dual_r(base_roughness, b_uv_near, b_uv_far, far_mix) : 0.90;

	// Detail layer (trackside dirt / city cobblestone)
	vec3 d_col = has_detail_albedo ? sample_dual_color(detail_albedo, d_uv_near, d_uv_far, far_mix) * detail_tint.rgb : detail_tint.rgb;
	vec3 d_nrm = has_detail_normal ? sample_dual_color(detail_normal, d_uv_near, d_uv_far, far_mix) : vec3(0.5, 0.5, 1.0);
	float d_rgh = has_detail_roughness ? sample_dual_r(detail_roughness, d_uv_near, d_uv_far, far_mix) : 0.90;

	// Rock layer (triplanar YZ/XZ/XY on Medium/High/Ultra, dual XZ on Low)
	vec3 r_col;
	vec3 r_nrm;
	if (rock_triplanar) {
		vec3 tw = pow(abs(normalize(world_norm)), vec3(4.0));
		tw /= max(tw.x + tw.y + tw.z, 0.0001);
		vec2 uv_yz = world_pos.zy * rock_uv;
		vec2 uv_xz = world_pos.xz * rock_uv;
		vec2 uv_xy = world_pos.xy * rock_uv;
		if (has_rock_albedo) {
			vec3 cx = texture(rock_albedo, uv_yz).rgb;
			vec3 cy = texture(rock_albedo, uv_xz).rgb;
			vec3 cz = texture(rock_albedo, uv_xy).rgb;
			r_col = (cx * tw.x + cy * tw.y + cz * tw.z) * rock_tint.rgb;
		} else {
			r_col = rock_tint.rgb;
		}
		if (has_rock_normal) {
			vec3 nx = texture(rock_normal, uv_yz).rgb;
			vec3 ny = texture(rock_normal, uv_xz).rgb;
			vec3 nz = texture(rock_normal, uv_xy).rgb;
			r_nrm = nx * tw.x + ny * tw.y + nz * tw.z;
		} else {
			r_nrm = vec3(0.5, 0.5, 1.0);
		}
	} else {
		r_col = has_rock_albedo ? sample_dual_color(rock_albedo, r_uv_near, r_uv_far, far_mix) * rock_tint.rgb : rock_tint.rgb;
		r_nrm = has_rock_normal ? sample_dual_color(rock_normal, r_uv_near, r_uv_far, far_mix) : vec3(0.5, 0.5, 1.0);
	}
	float r_rgh = has_rock_roughness ? sample_dual_r(rock_roughness, r_uv_near, r_uv_far, far_mix) : 0.90;

	// Height-modulated blend: base -> detail -> rock
	float h_base = luma(b_col) + 0.15;
	float h_det = luma(d_col) + 0.15;
	float h_rock = luma(r_col) + 0.18;

	float w_detail = height_blend_factor(splat_weights.g, h_base, h_det);
	vec3 col = mix(b_col, d_col, w_detail);
	vec3 nrm = mix(b_nrm, d_nrm, w_detail);
	float rgh = mix(b_rgh, d_rgh, w_detail);
	float h_cur = mix(h_base, h_det, w_detail);

	float w_rock = height_blend_factor(splat_weights.r, h_cur, h_rock);
	col = mix(col, r_col, w_rock);
	nrm = mix(nrm, r_nrm, w_rock);
	rgh = mix(rgh, r_rgh, w_rock);

	// Macro brightness variation combining vertex B channel and non-orthogonal world-space breakup
	float v_macro = (splat_weights.b - 0.5) * 2.0;
	float w_macro = sin(world_pos.x * 0.0083 + world_pos.z * 0.0051) * cos(world_pos.z * 0.0071 - world_pos.x * 0.0043) * 0.6
		+ sin(world_pos.x * 0.019 - world_pos.z * 0.014) * 0.4;
	float shade = 1.0 + (v_macro * 0.70 + w_macro * 0.30) * macro_variation;

	ALBEDO = clamp(col * shade, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(rgh, 0.08, 1.0);
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = (1.0 - far_mix * 0.40) * mix(0.95, 1.25, w_rock);
}
