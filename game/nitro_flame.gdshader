shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform bool vortex = false;

void vertex() {
	float flow = TIME * 36.0 - UV.y * 14.0;
	float ripple = sin(flow + UV.x * 6.28);
	VERTEX.xy *= 1.0 + ripple * 0.17 * UV.y;
	VERTEX.y += 0.07 * sin(flow * 0.58 + UV.x * 3.14) * UV.y * UV.y;
	float flutter = 0.105 * sin(TIME * 23.0) + 0.055 * sin(TIME * 59.0);
	VERTEX.z *= 1.0 + flutter * (vortex ? 0.13 : 1.0);
}

void fragment() {
	float axial = UV.y;
	float facing = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.75);
	if (vortex) {
		float twist = UV.x * 12.56637 - axial * 25.0 + TIME * 12.0;
		float helix = smoothstep(0.5, 1.0, cos(twist));
		float pulse = smoothstep(0.28, 1.0, cos(axial * 51.0 - TIME * 14.0));
		float core = smoothstep(0.23, 0.92, facing + 0.18 * pulse - 0.16 * axial);
		float burn = core + 0.18 * helix + 0.24 * (1.0 - axial);
		vec3 plasma = mix(vec3(1.0, 0.01, 0.09), vec3(1.0, 0.30, 0.015), smoothstep(0.1, 0.84, burn));
		ALBEDO = mix(plasma, vec3(1.0, 0.96, 0.74), smoothstep(0.85, 1.37, burn));
		ALPHA = (0.04 + 0.55 * facing + 0.28 * helix + 0.22 * core) * (1.0 - smoothstep(0.60, 1.0, axial));
	} else {
		float diamonds = smoothstep(0.22, 0.97, cos(axial * 48.0 - TIME * 31.0));
		float core = facing * (0.69 * (1.0 - smoothstep(0.12, 0.54, axial)) + 0.54 * diamonds);
		vec3 rim = vec3(0.38, 0.17, 1.0);
		vec3 blue = vec3(0.05, 0.63, 1.0);
		vec3 hot = vec3(0.80, 1.0, 1.0);
		ALBEDO = mix(mix(rim, blue, facing), hot, clamp(core, 0.0, 1.0));
		ALPHA = (0.44 + 0.4 * facing) * (1.0 - smoothstep(0.45, 1.0, axial));
	}
}
