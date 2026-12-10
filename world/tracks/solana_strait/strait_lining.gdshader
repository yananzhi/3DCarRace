shader_type spatial;
render_mode unshaded;

uniform sampler2D aggregate : repeat_enable, filter_linear_mipmap;
uniform float entry;

void fragment() {
	// UV.x follows the section from left kerb to right kerb; UV.y is station in metres.
	float side = min(UV.x, 1.0 - UV.x);
	float s = UV.y - entry;
	float tiles = step(0.032, mod(s, 3.5)) * step(0.017, mod(side * 30.0, 0.54));
	float pool = 0.50 + 0.50 * cos((s - 6.0) * TAU / 14.0);
	float lower = 1.0 - smoothstep(0.17, 0.28, side);
	vec3 enamel = mix(vec3(0.17, 0.21, 0.24), vec3(0.36, 0.405, 0.43), lower);
	enamel *= (0.79 + 0.21 * tiles) * (0.66 + 0.34 * pool);
	enamel *= 0.97 + 0.06 * texture(aggregate, vec2(s, UV.x * 28.0) * 0.28).b;
	float band = smoothstep(0.060, 0.064, side) * (1.0 - smoothstep(0.103, 0.107, side));
	enamel = mix(enamel, vec3(0.08, 0.29, 0.32) * (0.69 + 0.31 * pool), band);
	float stripe = 1.0 - smoothstep(0.001, 0.0035, abs(side - 0.111));
	ALBEDO = mix(enamel, vec3(0.60, 0.72, 0.70), stripe);
}
