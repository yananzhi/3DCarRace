shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

void vertex() {
	float flow = TIME * 36.0 - UV.y * 14.0;
	float ripple = sin(flow + UV.x * 6.28);
	VERTEX.xy *= 1.0 + ripple * 0.17 * UV.y;
	VERTEX.y += 0.07 * sin(flow * 0.58 + UV.x * 3.14) * UV.y * UV.y;
	VERTEX.z *= 1.0 + 0.105 * sin(TIME * 23.0) + 0.055 * sin(TIME * 59.0);
}

void fragment() {
	float axial = UV.y;
	float facing = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.75);
	float diamonds = smoothstep(0.22, 0.97, cos(axial * 48.0 - TIME * 31.0));
	float core = facing * (0.69 * (1.0 - smoothstep(0.12, 0.54, axial)) + 0.54 * diamonds);
	vec3 rim = vec3(0.38, 0.17, 1.0);
	vec3 blue = vec3(0.05, 0.63, 1.0);
	vec3 hot = vec3(0.80, 1.0, 1.0);
	ALBEDO = mix(mix(rim, blue, facing), hot, clamp(core, 0.0, 1.0));
	ALPHA = (0.44 + 0.4 * facing) * (1.0 - smoothstep(0.45, 1.0, axial));
}
