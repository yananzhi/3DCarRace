shader_type sky;

const vec3 MOON = vec3(-0.405, 0.416, -0.814);

float hash_cell(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.13, 0.43));
	p *= 19.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 direction = normalize(EYEDIR);
	float altitude = max(direction.y, 0.0);
	vec3 horizon = vec3(0.073, 0.105, 0.164);
	vec3 zenith = vec3(0.008, 0.020, 0.047);
	vec3 color = mix(horizon, zenith, smoothstep(0.0, 0.65, altitude));
	float toward = max(dot(direction, MOON), 0.0);
	color += vec3(0.085, 0.123, 0.188) * pow(toward, 37.0);
	color += vec3(0.10, 0.15, 0.21) * pow(toward, 410.0);
	float disc = smoothstep(0.99970, 0.99977, toward);
	color = mix(color, vec3(0.86, 0.90, 0.86), disc);
	vec3 grid = direction * 228.0;
	float star = step(0.978, hash_cell(floor(grid))) * (1.0 - smoothstep(0.05, 0.24, length(fract(grid) - 0.5)));
	color += vec3(0.40, 0.51, 0.65) * star * smoothstep(0.04, 0.28, altitude) * (1.0 - disc);
	COLOR = color;
}
