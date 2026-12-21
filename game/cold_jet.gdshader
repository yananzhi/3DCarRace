shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

// UV.y starts at the valve. The core stays tight while the outer mist disperses.
void vertex() {
	float d = UV.y;
	float streak = UV.x * 6.2831853;
	float flow = TIME * 29.0 - 17.0 * d;
	float turbulence = 0.14 * sin(flow + streak * 3.0) + 0.10 * sin(flow * 1.7 - streak * 5.0);
	VERTEX.xy *= (0.24 + 0.76 * pow(d, 0.82)) * (1.0 + d * turbulence);
	VERTEX.xy += 0.13 * d * d * vec2(sin(flow), cos(flow * 0.85));
}

void fragment() {
	float d = UV.y;
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float angle = UV.x * 6.2831853;
	float streak = 0.5 + 0.5 * sin(angle * 7.0 - 3.0 * d + sin(TIME * 9.0 + angle * 3.0));
	float pulse = 0.5 + 0.5 * sin(d * 46.0 - TIME * 37.0);
	float core = 1.0 - smoothstep(0.015, 0.44, d);
	float opacity = mix(0.25 + 0.19 * streak, 0.76, core) * (0.82 + 0.18 * pulse);
	ALBEDO = mix(vec3(0.50, 0.77, 0.90), vec3(0.96, 1.0, 1.0), max(core, facing));
	ALPHA = opacity * (0.19 + 0.81 * facing) * (1.0 - smoothstep(0.12, 1.0, d));
}
