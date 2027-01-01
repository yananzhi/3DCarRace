shader_type spatial;
render_mode diffuse_lambert;

varying vec2 panel;
varying vec3 paint;

void vertex() {
	panel = VERTEX.xy + 0.5;
	paint = COLOR.rgb;
}

void fragment() {
	// Six articulated sections, rubber seals, inspection panes and a kick rail.
	vec2 edge = min(panel, 1.0 - panel);
	float y = fract(panel.y * 6.0);
	float aa = clamp(fwidth(panel.y) * 6.0, 0.01, 0.28);
	float joint = smoothstep(0.0, 0.045 + aa, min(y, 1.0 - y));
	float roll = 1.0 - smoothstep(0.04, 0.07 + aa, abs(y - 0.80));
	float shade = smoothstep(0.0, 0.12, min(edge.x, edge.y));
	float glazing = (1.0 - smoothstep(0.35, 0.39, abs(fract(panel.x * 4.0) - 0.5)))
		* (1.0 - smoothstep(0.036, 0.044, abs(panel.y - 0.583)));
	vec3 slat = paint * (0.55 + 0.45 * joint - 0.09 * roll) * (0.46 + 0.54 * shade);
	ALBEDO = mix(slat, vec3(0.13, 0.19, 0.23), glazing);
	ROUGHNESS = 0.58 - 0.33 * glazing;
	EMISSION = vec3(0.23, 0.14, 0.065) * glazing;
}
