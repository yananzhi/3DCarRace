shader_type spatial;
render_mode specular_disabled;

uniform sampler2D aggregate : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec2 portals;
uniform float road_half;
uniform vec4 paving : source_color = vec4(0.255, 0.285, 0.305, 1.0);
uniform vec4 white_paint : source_color = vec4(0.88, 0.90, 0.84, 1.0);

float line(float delta, float half_width, float aa) {
	return 1.0 - smoothstep(half_width - aa * 0.5, half_width + aa, abs(delta));
}

void fragment() {
	float x = UV.x;
	float s = UV.y;
	float inside = smoothstep(portals.x, portals.x + 15.0, s) * (1.0 - smoothstep(portals.y - 16.0, portals.y, s));
	float grit = texture(aggregate, UV * vec2(0.88, 0.73)).b;
	float mottling = texture(aggregate, UV * 0.022).r;
	float wheelpath = cos((abs(x) - 1.04) * 2.65);
	vec3 asphalt = paving.rgb * (0.92 + grit * 0.16 + mottling * 0.07 - smoothstep(0.30, 0.97, wheelpath) * 0.043);
	float aa = clamp(fwidth(x), 0.018, 0.36);
	float sides = line(abs(x) - road_half + 0.14, 0.082, aa);
	float dash = 1.0 - smoothstep(1.36, 1.48 + min(fwidth(s), 0.5), abs(mod(s, 10.0) - 5.0));
	float lanes = line(abs(x) - road_half / 3.0, 0.076, aa) * dash;
	asphalt = mix(asphalt, white_paint.rgb * (0.91 + grit * 0.10), max(sides, lanes));
	float grid = step(0.5, fract((floor((x + road_half) / 0.72) + floor(s / 0.72)) * 0.5));
	if (s < 1.44 && abs(x) < road_half) {
		asphalt = mix(vec3(0.08), white_paint.rgb, grid);
	}
	float pool = 0.5 + 0.5 * cos((s - portals.x - 6.0) * TAU / 14.0);
	ALBEDO = asphalt * mix(vec3(1.0), vec3(0.21, 0.25, 0.31), inside);
	EMISSION = inside * asphalt * vec3(0.29, 0.33, 0.38) * (0.79 + pool * 0.25);
	ROUGHNESS = 0.95;
}
