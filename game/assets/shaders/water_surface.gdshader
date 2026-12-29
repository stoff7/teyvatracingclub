shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 deep_color : source_color = vec3(0.03, 0.16, 0.30);
uniform vec3 shallow_color : source_color = vec3(0.07, 0.36, 0.50);
uniform vec3 sky_horizon_color : source_color = vec3(0.72, 0.86, 0.96);
uniform float wave_scale = 0.042;
uniform float wave_speed = 0.030;
uniform float fresnel_power = 3.6;
uniform float fresnel_strength = 0.72;
uniform float roughness_val = 0.10;
uniform float normal_strength = 0.45;
uniform bool animate_waves = true;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float macro_a = sin(v_world_pos.x * 0.021 + v_world_pos.z * 0.017) * 0.5 + 0.5;
	float macro_b = cos(v_world_pos.x * 0.013 - v_world_pos.z * 0.027) * 0.5 + 0.5;
	float depth_mix = clamp(0.25 + 0.50 * (macro_a * 0.6 + macro_b * 0.4), 0.25, 0.75);
	vec3 water_col = mix(deep_color, shallow_color, depth_mix);

	if (animate_waves) {
		vec2 uv1 = v_world_pos.xz * wave_scale + vec2(TIME * wave_speed, TIME * wave_speed * 0.62);
		vec2 uv2 = v_world_pos.xz * (wave_scale * 1.48) + vec2(-TIME * wave_speed * 0.74, TIME * wave_speed * 0.51);
		vec3 n1 = texture(normal_tex, uv1).rgb;
		vec3 n2 = texture(normal_tex, uv2).rgb;
		NORMAL_MAP = mix(n1, n2, 0.5);
		NORMAL_MAP_DEPTH = normal_strength;
	}

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, fresnel_power);
	ALBEDO = mix(water_col, sky_horizon_color, clamp(fresnel * fresnel_strength, 0.0, 0.88));
	ROUGHNESS = roughness_val;
	METALLIC = 0.12;
	SPECULAR = 0.68;
}
