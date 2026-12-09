shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 puff_color = vec3(0.51, 0.39, 0.41);
uniform float puff_opacity = 0.17;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float edge = length(uv);
	float variation = sin(uv.x * 11.0 + uv.y * 8.0) * 0.08;
	ALBEDO = puff_color;
	ALPHA = (1.0 - smoothstep(0.1, 1.0, edge + variation)) * puff_opacity;
}
