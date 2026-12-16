shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform vec3 top_color : source_color = vec3(0.008, 0.007, 0.011);
uniform vec3 horizon_color : source_color = vec3(0.125, 0.058, 0.064);
uniform vec3 glow_color : source_color = vec3(0.90, 0.31, 0.10);
uniform float glow_strength = 0.52;

void fragment() {
	float height = smoothstep(0.0, 0.52, SCREEN_UV.y);
	vec3 col = mix(top_color, horizon_color, height);
	vec2 p = (SCREEN_UV - vec2(0.50, 0.55)) * vec2(1.30, 1.85);
	float glow = exp(-dot(p, p) * 3.1);
	col += glow_color * glow * glow_strength;
	ALBEDO = col;
}
