shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;
void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float silhouette = pow(abs(p.x), 3.0) + pow(abs(p.y), 3.0);
	ALBEDO = vec3(0.023, 0.016, 0.023);
	ALPHA = 0.82 * (1.0 - smoothstep(0.10, 0.76, silhouette));
}
