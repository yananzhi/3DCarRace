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

// Linear RGB baked from the course: projected sun, contact, warm luminaires.
uniform sampler2D ground_light : filter_linear, repeat_disable;
uniform bool realtime_shadows = false;

vec3 shade_street(vec2 xz, float depth, inout vec3 base) {
	vec2 uv = (xz + vec2(384.0, 416.0)) / vec2(768.0, 512.0);
	vec3 mask = texture(ground_light, uv).rgb;
	// The plaza extends beyond the street bake. Avoid stretching edge texels to the sea.
	vec2 edge = min(uv, 1.0 - uv);
	mask *= smoothstep(0.0, 0.012, min(edge.x, edge.y));
	// Match the last directional split's fade (0.72 * 94 m to 94 m).
	float baked = realtime_shadows ? smoothstep(67.68, 94.0, depth) : 1.0;
	base *= (1.0 - mask.g * 0.38) * (1.0 - vec3(0.32, 0.26, 0.18) * mask.r * baked);
	return vec3(0.155, 0.076, 0.025) * mask.b;
}
