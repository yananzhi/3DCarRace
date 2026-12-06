shader_type canvas_item;
render_mode unshaded;
uniform int direction = 0;
void fragment() {
	float h = 1.0 - smoothstep(0.07, 0.65, UV.x);
	if (direction == 1) {
		h = smoothstep(0.40, 1.02, UV.x);
	} else if (direction == 2) {
		h = 0.30;
	}
	float bottom = smoothstep(0.77, 1.0, UV.y);
	float top = 1.0 - smoothstep(0.0, 0.22, UV.y);
	COLOR = vec4(vec3(0.064, 0.047, 0.074), clamp(0.76 * h + 0.28 * bottom + 0.28 * top, 0.0, 0.94));
}
