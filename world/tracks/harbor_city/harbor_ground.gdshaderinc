// Non-periodic world-space detail for asphalt, paint and precast concrete.
float hash_cell(vec2 p) {
	p = fract(p * vec2(0.1031, 0.11369));
	p += dot(p, p.yx + 19.19);
	return fract((p.x + p.y) * p.x);
}

float mottling(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash_cell(i), hash_cell(i + vec2(1.0, 0.0)), f.x),
			mix(hash_cell(i + vec2(0.0, 1.0)), hash_cell(i + 1.0), f.x), f.y);
}
