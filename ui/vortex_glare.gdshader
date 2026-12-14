shader_type canvas_item;
render_mode unshaded;

// Hot exhaust in the driver's sightline. No screen copy or blur pass.
void fragment() {
	vec2 p = (UV - vec2(0.5, 0.47)) * vec2(1.62, 1.0);
	float r = max(length(p), 0.002);
	vec2 ray = p / r;
	float ripple = sin(r * 32.0 - TIME * 11.0 + ray.y * 4.0);
	float streaks = sin(ray.x * 56.0 + ray.y * 28.0 + ripple * 0.9);
	float haze = 1.0 - smoothstep(0.09, 0.76, r + 0.021 * ripple + 0.036 * streaks);
	float burn = 1.0 - smoothstep(0.03, 0.42, r);
	vec3 tint = mix(vec3(0.88, 0.12, 0.045), vec3(1.0, 0.60, 0.16), haze);
	tint = mix(tint, vec3(1.0, 0.94, 0.72), burn);
	float alpha = 0.14 + haze * 0.54 + burn * 0.22 + 0.055 * streaks * (1.0 - burn);
	COLOR = vec4(tint, alpha * COLOR.a);
}
