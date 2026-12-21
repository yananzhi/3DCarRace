shader_type spatial;
render_mode diffuse_lambert;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;

float stripe(float d, float w, float aa) {
	return 1.0 - smoothstep(w - aa * 0.5, w + aa, abs(d));
}

void fragment() {
	float x = abs(UV.x);
	float s = UV.y;
	float aa = clamp(fwidth(UV.x), 0.012, 0.35);
	float aa_y = clamp(fwidth(s), 0.012, 0.5);
	float grit = texture(grain, UV * vec2(0.64, 0.46)).b;
	float wear = texture(grain, UV * vec2(0.28, 0.021)).g;
	vec3 tarmac = vec3(0.265, 0.284, 0.324) * (0.85 + 0.18 * grit + 0.13 * wear);
	tarmac *= 1.0 - 0.095 * smoothstep(0.1, 1.0, cos((x - 1.03) * 4.15));
	float line = stripe(x - 7.93, 0.085, aa);
	float dash = stripe(mod(s, 12.0) - 6.0, 2.22, aa_y);
	line = max(line, dash * stripe(x - 2.65, 0.085, aa));
	vec3 paint = vec3(0.97, 0.94, 0.85);
	if (x > 8.15) {
		float pattern = stripe(mod(s + x * 0.5, 6.0) - 3.0, 1.5, aa_y);
		tarmac = mix(tarmac, mix(vec3(0.91, 0.31, 0.15), paint, pattern), stripe(x - 8.70, 0.41, aa));
	}
	if (s < 290.0) {
		float zone = stripe(mod(s + 5.0, 64.0) - 32.0, 4.5, aa_y);
		line = max(line, zone * stripe(x - 6.18, 0.42, aa));
		tarmac = mix(tarmac, vec3(1.0, 0.70, 0.24), stripe(x - 7.62, 0.049, aa));
	}
	tarmac = mix(tarmac, paint, line);
	if (s < 1.72 && x < 7.93) {
		tarmac = mix(vec3(0.07), paint, mod(floor((UV.x + 8.0) / 0.8) + floor(s / 0.86), 2.0));
	}
	ALBEDO = tarmac * (0.92 + 0.14 * grit);
	ROUGHNESS = 0.80 + 0.16 * wear;
	SPECULAR = 0.16;
}
