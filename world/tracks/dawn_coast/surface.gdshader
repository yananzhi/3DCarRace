shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float circuit_length;

float stripe(float d, float w, float aa) {
	return 1.0 - smoothstep(w - 0.5 * aa, w + 0.5 * aa, abs(d));
}

void fragment() {
	float x = UV.x;
	float s = UV.y;
	float half_road = UV2.x;
	float grit = texture(grain, UV * vec2(0.68, 0.72)).b;
	float wear = texture(grain, UV * vec2(0.031, 0.023)).r;
	float mottle = texture(grain, UV * 0.009).g;
	float wheelpath = cos((abs(x) - half_road * 0.53) * 3.35);
	vec3 tar = vec3(0.286, 0.297, 0.300) * (0.80 + 0.23 * grit + 0.14 * wear + 0.044 * mottle - 0.035 * wheelpath);
	float aa = clamp(fwidth(x), 0.015, 0.45);
	float edge = stripe(abs(x) - half_road + 0.21, 0.081, aa);
	float phase = mod(s + 3.0, 11.0);
	float dash = smoothstep(3.0, 3.12, phase) * (1.0 - smoothstep(6.45, 6.58, phase));
	float center = stripe(x, 0.087, aa) * dash;
	float chips = 0.86 + grit * 0.17;
	tar = mix(tar, vec3(0.86, 0.865, 0.81) * chips, edge);
	tar = mix(tar, vec3(0.94, 0.75, 0.36) * chips, center);
	// Staggered staging marks correspond to the three-column starting grid.
	float rear = circuit_length - s;
	if (rear > 3.0 && rear < 21.0) {
		float col = clamp(round(x / (half_road * 0.4)), -1.0, 1.0);
		float box_x = abs(x - col * half_road * 0.4);
		float box_s = mod(rear - 3.55 - (col + 1.0) * 1.25 + 3.85, 7.7) - 3.85;
		float bracket = max(stripe(box_s, 0.072, aa) * step(box_x, 0.99),
			stripe(box_x - 0.94, 0.064, aa) * step(0.0, box_s) * step(box_s, 0.85));
		tar = mix(tar, vec3(0.77, 0.79, 0.74), bracket);
	}
	if (s < 1.50) {
		float check = mod(floor((x + half_road) / 0.75) + floor(s / 0.75), 2.0);
		tar = mix(vec3(0.19, 0.20, 0.20), vec3(0.87, 0.86, 0.79), check) * chips;
	}
	float margin = abs(x) - half_road;
	float gravel = smoothstep(-0.05, 0.28, margin + (wear - 0.5) * 0.18);
	vec3 ballast = mix(vec3(0.35, 0.335, 0.29), vec3(0.54, 0.51, 0.42), 0.64 * grit + 0.36 * wear);
	ALBEDO = mix(tar, ballast, gravel);
	ROUGHNESS = 0.94;
}
