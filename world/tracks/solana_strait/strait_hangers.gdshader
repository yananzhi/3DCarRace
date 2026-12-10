shader_type spatial;
render_mode specular_disabled;

void vertex() {
	// Keep distant suspenders continuous at the lower race resolution and in mirrors.
	vec4 axis = MODELVIEW_MATRIX * vec4(0.0, VERTEX.y, 0.0, 1.0);
	float metres_per_pixel = max(-axis.z, 0.0) * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float diameter = length(MODEL_MATRIX[0].xyz);
	VERTEX.xz *= clamp(metres_per_pixel * 0.92 / max(diameter, 0.01), 1.0, 3.0);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.81;
}
