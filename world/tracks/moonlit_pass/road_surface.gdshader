shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec2 world_xz;

float hash_cell(vec2 p) {
	p = fract(p * vec2(0.1031, 0.11369));
	p += dot(p, p.yx + 19.19);
	return fract((p.x + p.y) * p.x);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hash_cell(i), hash_cell(i + vec2(1.0, 0.0)), f.x),
		mix(hash_cell(i + vec2(0.0, 1.0)), hash_cell(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float footprint = max(length(dFdx(world_xz)), length(dFdy(world_xz)));
	float grit = (noise2(world_xz * 26.0) - 0.5) * (1.0 - smoothstep(0.014, 0.06, footprint));
	float stone = (noise2(world_xz * 3.1) - 0.5) * (1.0 - smoothstep(0.12, 0.50, footprint));
	float binder = noise2(world_xz * 0.24);
	// Four tire paths across the two lanes, drifting slightly along the road.
	float wander = 0.016 * sin(UV.y * 0.048) + 0.010 * sin(UV.y * 0.091);
	float lane = abs(fract((UV.x + wander) * 2.0) - 0.5);
	float tread = (1.0 - smoothstep(0.02, 0.15, abs(lane - 0.19))) * (1.0 - smoothstep(0.015, 0.065, fwidth(UV.x)));
	float damp = smoothstep(0.46, 0.79, noise2(world_xz * 0.051)) * tread;
	float repair = smoothstep(0.61, 0.71, noise2(vec2(UV.x * 4.4, UV.y * 0.085)) + (binder - 0.5) * 0.16);
	float tone = 1.0 + grit * 0.34 + stone * 0.18 + (binder - 0.5) * 0.14 - repair * 0.13 - tread * 0.07 - damp * 0.09;
	ALBEDO = vec3(0.14, 0.145, 0.153) * tone;
	ROUGHNESS = 0.87 - damp * 0.34;
	SPECULAR = 0.24;
}

void light() {
	float incoming = max(dot(NORMAL, LIGHT), 0.0);
	float spread = LIGHT_IS_DIRECTIONAL ? incoming * 0.34 : pow(incoming, 0.55) * 0.46;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * spread;
	vec3 halfway = normalize(VIEW + LIGHT);
	float gloss = clamp((0.87 - ROUGHNESS) / 0.34, 0.0, 1.0);
	float sheen = pow(max(dot(NORMAL, halfway), 0.0), mix(13.0, 40.0, gloss));
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * sheen * (0.003 + 0.04 * gloss) * smoothstep(0.0, 0.15, incoming);
}
