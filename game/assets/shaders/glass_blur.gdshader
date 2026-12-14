shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur_amount : hint_range(0.0, 5.0) = 2.0;
uniform vec4 tint_color : source_color = vec4(0.03, 0.05, 0.11, 0.58);

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * max(blur_amount, 0.001) * 2.2;
	vec4 acc = texture(screen_tex, SCREEN_UV) * 0.24;
	acc += texture(screen_tex, SCREEN_UV + vec2(px.x, 0.0)) * 0.11;
	acc += texture(screen_tex, SCREEN_UV - vec2(px.x, 0.0)) * 0.11;
	acc += texture(screen_tex, SCREEN_UV + vec2(0.0, px.y)) * 0.11;
	acc += texture(screen_tex, SCREEN_UV - vec2(0.0, px.y)) * 0.11;
	acc += texture(screen_tex, SCREEN_UV + vec2(px.x, px.y)) * 0.08;
	acc += texture(screen_tex, SCREEN_UV + vec2(-px.x, px.y)) * 0.08;
	acc += texture(screen_tex, SCREEN_UV + vec2(px.x, -px.y)) * 0.08;
	acc += texture(screen_tex, SCREEN_UV + vec2(-px.x, -px.y)) * 0.08;
	COLOR = vec4(mix(acc.rgb, tint_color.rgb, tint_color.a), 1.0);
}
