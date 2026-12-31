shader_type spatial;
render_mode cull_disabled, diffuse_burley;

// The folded sheet uses UV.x = 2 + height; posts and terminals use ordinary box UVs.
void fragment() {
	vec2 px = max(fwidth(UV) * vec2(1.0, 5.8), vec2(0.001));
	ALBEDO = COLOR.rgb;
	METALLIC = 0.22;
	ROUGHNESS = 0.63;
	if (UV.x > 2.0) {
		float h = UV.x - 2.65;
		float x = (fract(UV.y + 0.5) - 0.5) * 5.8;
		float close_up = 1.0 - smoothstep(0.034, 0.17, max(px.x, px.y));
		float seam = 1.0 - smoothstep(0.0, 0.014 + px.y, abs(x - 0.115));
		float overlap = 1.0 - smoothstep(0.09, 0.124 + px.y, abs(x));
		// Two rows of carriage bolts at the lap, with a dark washer and a bright dome.
		vec2 delta = vec2(abs(x) - 0.067, abs(h) - 0.054);
		float r = length(delta);
		float aa = max(px.x, px.y) * 0.48;
		float washer = 1.0 - smoothstep(0.018 - aa, 0.022 + aa, r);
		float dome = 1.0 - smoothstep(0.010 - aa, 0.016 + aa, length(delta - vec2(0.0, 0.004)));
		float joint = (0.07 * overlap - 0.46 * seam - 0.54 * washer + 0.86 * dome) * close_up;
		float trough = 1.0 - smoothstep(0.0, 0.081, abs(h));
		float patch = sin(UV.y * 13.0 + 1.7 * sin(UV.y * 31.0) + 10.0 * h);
		float dust = 1.0 - smoothstep(-0.155, -0.032, h + patch * 0.016);
		ALBEDO *= vec3(0.94, 0.98, 1.03) * (1.0 - 0.24 * trough + joint + 0.037 * patch);
		ALBEDO = mix(ALBEDO, vec3(0.37, 0.27, 0.21), 0.42 * dust);
		ROUGHNESS = 0.39 + 0.07 * patch + 0.18 * dust + 0.12 * trough;
		METALLIC = 0.54 - 0.28 * dust;
	}
}
