shader_type spatial;
render_mode diffuse_burley, specular_disabled;

// The cliff photography is shared with the Solana Strait terrain.
uniform sampler2D rock_face : source_color, repeat_enable, filter_linear_mipmap;

varying vec3 place;
varying vec3 stone_color;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	stone_color = COLOR.rgb;
}

void fragment() {
	vec2 p = place.xz;
	float strata = place.y + dot(p, vec2(0.016, -0.013)) + 0.86 * sin(p.x * 0.039 + p.y * 0.069);
	vec3 grain = texture(rock_face, vec2(p.x * 0.064 + p.y * 0.047, place.y * 0.066)).rgb;
	float fissures = dot(grain, vec3(0.24, 0.69, 0.07));
	float bedding = 0.90 + sin(strata * 0.52) * 0.10 + sin(strata * 1.49) * 0.056;
	float runoff = sin(dot(p, vec2(0.25, 0.13)) + sin(p.y * 0.15) * 1.7);
	bedding *= 1.0 - smoothstep(0.18, 0.93, runoff) * 0.12;
	ALBEDO = stone_color * (0.68 + fissures * 0.43) * bedding * 0.71;
	ROUGHNESS = 0.97;
}
