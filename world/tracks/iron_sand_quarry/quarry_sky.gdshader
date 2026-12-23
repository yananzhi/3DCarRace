shader_type sky;

uniform vec3 break_in_cloud;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.11369));
	p += dot(p, p.yx + 19.19);
	return fract((p.x + p.y) * p.x);
}

float noise2(vec2 p) {
	vec2 cell = floor(p);
	vec2 at = fract(p);
	at = at * at * (3.0 - 2.0 * at);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), at.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), at.x), at.y);
}

void sky() {
	vec3 ray = normalize(EYEDIR);
	float height = max(ray.y, 0.0);
	vec2 field = ray.xz / (0.24 + height) * vec2(2.9, 3.5) + vec2(11.7, 5.3);
	float sheet = 0.60 * noise2(field) + 0.28 * noise2(field * 2.09)
		+ 0.12 * noise2(field * 4.37);
	float horizon = exp(-height * 7.0);
	float skylight = pow(max(dot(ray, break_in_cloud), 0.0), 5.0);
	vec3 slate = vec3(0.34, 0.40, 0.48);
	vec3 silver = vec3(0.60, 0.66, 0.71);
	vec3 banks = mix(slate, silver, smoothstep(0.23, 0.77, sheet));
	vec3 color = mix(banks, vec3(0.64, 0.70, 0.74), horizon * 0.84);
	color += vec3(0.14, 0.12, 0.085) * skylight;
	COLOR = mix(vec3(0.51, 0.56, 0.61), color, smoothstep(-0.04, 0.01, ray.y));
}
