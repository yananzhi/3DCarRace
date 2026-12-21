shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float age : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float angle = atan(p.y, p.x);
	float gust = 0.016 * sin(9.0 * angle + 2.0 * age) + 0.009 * sin(19.0 * angle - 4.0 * age);
	float distance = length(p * vec2(1.0, 0.91)) + gust;
	float radius = 0.24 + 0.61 * (1.0 - pow(1.0 - age, 2.0));
	float mist = 1.0 - smoothstep(0.0, 0.28, abs(distance - radius + 0.10));
	float rim = 1.0 - smoothstep(0.012, 0.067, abs(distance - radius));
	ALBEDO = vec3(0.78, 0.93, 1.0);
	ALPHA = (0.27 * mist + 0.15 * rim) * (1.0 - age) * (1.0 - smoothstep(0.79, 1.0, distance));
}
