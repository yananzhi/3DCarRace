shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec2 world_position;

float hash21(vec2 p) {
	p = fract(p * vec2(0.1031, 0.11369));
	p += dot(p, p.yx + 19.19);
	return fract((p.x + p.y) * p.x);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			   mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float pixel_width = max(length(dFdx(world_position)), length(dFdy(world_position)));
	float aggregate = (noise2(world_position * 12.0) - 0.5)
		* (1.0 - smoothstep(0.035, 0.24, pixel_width));
	float grains = (noise2(world_position * 36.0 + vec2(83.9, 36.3)) - 0.5)
		* (1.0 - smoothstep(0.015, 0.11, pixel_width));
	float patches = noise2(world_position * 0.21 + vec2(10.0, 30.0)) - 0.5;
	float band = 1.0 - abs(UV.x * 2.0 - 1.0);
	float rubber = exp(-pow((UV.x - 0.32) * 15.0, 2.0))
		+ exp(-pow((UV.x - 0.68) * 15.0, 2.0));
	float seam = exp(-abs(UV.x - 0.5) * 265.0) * 0.035;
	float level = 1.0 + aggregate * 0.18 + grains * 0.10 + patches * 0.17
		- band * 0.08 - rubber * 0.035 - seam;
	ALBEDO = vec3(0.107, 0.109, 0.130) * level;
	ROUGHNESS = 0.91 + aggregate * 0.05;
	SPECULAR = 0.22;
}
