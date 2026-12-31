shader_type spatial;
render_mode cull_disabled, specular_disabled;

void vertex() {
	// Let gusts travel across neighbouring patches. Wind stays aligned to the
	// world even though each tuft has its own random scale and rotation.
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = sin(dot(p.xz, vec2(0.51, -0.27)) - TIME * 2.3);
	float rustle = sin(dot(p.xz, vec2(2.4, 1.2)) - TIME * 5.1);
	float tip = smoothstep(0.0, 0.67, VERTEX.y);
	vec3 wind = vec3(0.07, -0.01, -0.033) * tip * (0.55 + 0.48 * gust + 0.22 * rustle);
	VERTEX += transpose(MODEL_NORMAL_MATRIX) * wind;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.94;
}
