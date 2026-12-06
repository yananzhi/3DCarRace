shader_type spatial;
render_mode diffuse_burley;

varying vec3 ground_p;

float noise(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	ground_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = ground_p.xz;
	float grain = noise(floor(p * 216.0));
	float grit = noise(floor(p * 7.0));
	vec2 cell = abs(fract(p / vec2(2.75, 3.3) + 0.5) - 0.5);
	float seams = smoothstep(0.487, 0.5, max(cell.x, cell.y));
	float pool = exp(-dot(p / vec2(4.2, 6.0), p / vec2(4.2, 6.0)));
	ALBEDO = mix(vec3(0.154, 0.139, 0.153), vec3(0.329, 0.255, 0.24), 0.42 * pool);
	ALBEDO *= 0.92 + grain * 0.055 + grit * 0.065 - seams * 0.23;
	ROUGHNESS = 0.51 + grain * 0.16;
	METALLIC = 0.12;
}
