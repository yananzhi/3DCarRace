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
	float grit = (noise2(world_xz * 28.0) - 0.5) * (1.0 - smoothstep(0.03, 0.22, footprint));
	float patch = noise2(world_xz * 0.30) - 0.5;
	float wheelpath = exp(-pow((UV.x - 0.25) * 9.5, 2.0)) + exp(-pow((UV.x - 0.75) * 9.5, 2.0));
	float joint = exp(-abs(UV.x - 0.5) * 180.0) * 0.032;
	ALBEDO = vec3(0.113, 0.121, 0.137) * (1.0 + grit * 0.19 + patch * 0.20 - wheelpath * 0.10 - joint);
	ROUGHNESS = 0.86 + grit * 0.07;
	SPECULAR = 0.22;
}

void light() {
	float incoming = max(dot(NORMAL, LIGHT), 0.0);
	float spread = LIGHT_IS_DIRECTIONAL ? incoming * 0.34 : pow(incoming, 0.55) * 0.46;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * spread;
}
