shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

uniform vec2 attitude = vec2(0.0);
uniform float pressure : hint_range(0.0, 1.0) = 0.5;
uniform float wings : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * vec2(2.29, -1.0);
	vec3 ink = vec3(0.026, 0.064, 0.107);
	vec3 ice = vec3(0.43, 0.92, 1.0);
	vec3 amber = vec3(1.0, 0.67, 0.24);
	float r = length(p);
	if (r < 0.46) {
		// Keep the aircraft symbol fixed. Bank and pitch the horizon behind it.
		float c = cos(attitude.x);
		float s = sin(attitude.x);
		vec2 horizon = mat2(vec2(c, s), vec2(-s, c)) * p;
		horizon.y += clamp(attitude.y * 0.55, -0.37, 0.37);
		vec3 sky = mix(vec3(0.06, 0.33, 0.55), vec3(0.08, 0.17, 0.28), clamp(horizon.y * 2.0, 0.0, 1.0));
		ink = mix(vec3(0.14, 0.18, 0.21), sky, smoothstep(-0.01, 0.01, horizon.y));
		float line = abs(fract(horizon.y * 7.0 + 0.5) - 0.5);
		if (abs(horizon.y) < 0.009 || (line < 0.05 && abs(horizon.x) < 0.105)) {
			ink = vec3(0.84, 0.93, 1.0);
		}
		if (r > 0.43) {
			ink = r > 0.446 ? ice : vec3(0.05, 0.12, 0.19);
		}
		if ((abs(p.y) < 0.017 && abs(p.x) < 0.27 && abs(p.x) > 0.085) || r < 0.029) {
			ink = amber;
		}
	}
	// Deployment schematic.
	vec2 q = vec2(abs(p.x + 0.778), p.y + 0.072);
	if (q.x < 0.061 && abs(q.y) < 0.17 - q.x * q.x * 7.0) {
		ink = vec3(0.54, 0.66, 0.74);
	}
	if (q.x < 0.105 + 0.16 * wings && abs(q.y + q.x * 0.26) < 0.04 - q.x * 0.09) {
		ink = ice;
	}
	if (q.x < 0.098 && abs(q.y + 0.135 + q.x * 0.32) < 0.014) {
		ink = ice;
	}
	if (abs(p.y + 0.37) < 0.03 && abs(p.x - 0.778) < 0.27) {
		float fill = (p.x - 0.508) / 0.54;
		ink = fill <= pressure ? (pressure < 0.15 ? amber : ice) : vec3(0.15, 0.26, 0.35);
		if (fract(fill * 10.0) < 0.18) {
			ink *= 0.25;
		}
	}
	ALBEDO = ink;
}
