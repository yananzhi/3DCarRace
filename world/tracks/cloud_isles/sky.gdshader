shader_type sky;

uniform sampler2D clouds : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 sun_dir;

void sky() {
	vec3 ray = normalize(EYEDIR);
	float bearing = atan(ray.z, ray.x);
	float altitude = asin(clamp(ray.y, -1.0, 1.0));
	float day = pow(max(dot(ray, sun_dir), 0.0), 4.0);
	float angle = length(ray - sun_dir);
	vec3 mist = mix(vec3(0.88, 0.64, 0.67), vec3(1.00, 0.64, 0.33), day);
	vec3 air = mix(mist, vec3(0.51, 0.47, 0.68), smoothstep(0.01, 0.34, ray.y));
	air = mix(air, vec3(0.102, 0.214, 0.45), smoothstep(0.12, 0.88, ray.y));
	// Retain the fine cloud contours but light them from below at sunset.
	vec2 uv = vec2(bearing / TAU + 0.615, clamp(1.0 - altitude * 0.72, 0.002, 0.997));
	vec3 bank = texture(clouds, uv).rgb;
	float mask = smoothstep(0.07, 0.67, bank.r) * smoothstep(0.004, 0.134, ray.y);
	vec3 dusk = mix(vec3(0.38, 0.31, 0.50), vec3(1.0, 0.63, 0.48), smoothstep(0.30, 0.88, bank.g));
	dusk += vec3(0.25, 0.11, 0.015) * day;
	air = mix(air, dusk, mask * 0.90);
	air += vec3(1.0, 0.42, 0.14) * (0.60 * exp(-angle * 8.0) + 0.46 * exp(-angle * angle * 210.0));
	vec3 disc = mix(vec3(1.55, 0.87, 0.33), vec3(2.0, 1.75, 1.20), smoothstep(-0.03, 0.03, ray.y - sun_dir.y));
	air = mix(air, disc, 1.0 - smoothstep(0.031, 0.033, angle));
	vec3 sea = mix(mist, vec3(0.175, 0.30, 0.46), smoothstep(0.0, 0.09, -ray.y));
	COLOR = mix(sea, air, smoothstep(-0.004, 0.001, ray.y));
}
