shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_tex : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_tint : source_color = vec4(1.0);
uniform float uv_scale_near = 1.0;
uniform float uv_scale_far = 0.23;
uniform float normal_strength = 0.9;
uniform float roughness_val = 0.92;
uniform bool has_normal = false;
uniform bool has_roughness = false;
uniform float macro_variation = 0.16;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv_near = UV * uv_scale_near;
	mat2 rot_far = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8));
	vec2 uv_far = (rot_far * UV) * uv_scale_far;

	float dist = length(VERTEX);
	float far_mix = smoothstep(45.0, 220.0, dist);

	vec3 alb_near = texture(albedo_tex, uv_near).rgb;
	vec3 alb_far = texture(albedo_tex, uv_far).rgb;
	vec3 base_col = mix(alb_near, alb_far, far_mix) * albedo_tint.rgb;

	// Subtle non-repeating world-space macro modulation to break up distant tiling
	float macro = sin(world_pos.x * 0.011 + cos(world_pos.z * 0.009) * 1.7) * cos(world_pos.z * 0.013 - world_pos.x * 0.007);
	float macro_2 = sin(world_pos.x * 0.027 - world_pos.z * 0.021) * 0.5;
	float shade = 1.0 + (macro * 0.7 + macro_2 * 0.3) * macro_variation;
	ALBEDO = clamp(base_col * shade, vec3(0.0), vec3(1.0));

	if (has_roughness) {
		float r_near = texture(roughness_tex, uv_near).r;
		float r_far = texture(roughness_tex, uv_far).r;
		ROUGHNESS = clamp(mix(r_near, r_far, far_mix) * roughness_val, 0.05, 1.0);
	} else {
		ROUGHNESS = roughness_val;
	}

	if (has_normal) {
		vec3 n_near = texture(normal_tex, uv_near).rgb;
		vec3 n_far = texture(normal_tex, uv_far).rgb;
		NORMAL_MAP = mix(n_near, n_far, far_mix);
		NORMAL_MAP_DEPTH = normal_strength * (1.0 - far_mix * 0.45);
	}
}
