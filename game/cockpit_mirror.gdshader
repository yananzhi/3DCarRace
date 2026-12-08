shader_type spatial;
render_mode unshaded, fog_disabled;

uniform sampler2D rear_view : source_color, filter_linear, repeat_disable;

void fragment() {
	vec3 reflection = texture(rear_view, vec2(1.0 - UV.x, UV.y)).rgb;
	ALBEDO = reflection * vec3(0.88, 0.91, 0.94);
}
