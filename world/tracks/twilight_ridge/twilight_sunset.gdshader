shader_type sky;

uniform vec3 sun_direction = vec3(0.817, 0.127, -0.562);
uniform vec4 zenith : source_color = vec4(0.145, 0.176, 0.345, 1.0);
uniform vec4 high_haze : source_color = vec4(0.478, 0.367, 0.570, 1.0);
uniform vec4 horizon : source_color = vec4(0.820, 0.492, 0.495, 1.0);
uniform vec4 sunset_horizon : source_color = vec4(1.0, 0.675, 0.318, 1.0);
uniform vec4 cloud_shadow : source_color = vec4(0.273, 0.222, 0.379, 1.0);
uniform vec4 cloud_rim : source_color = vec4(1.0, 0.585, 0.342, 1.0);

float hash21(vec2 cell) {
	cell = fract(cell * vec2(0.1031, 0.11369));
	cell += dot(cell, cell.yx + 19.19);
	return fract((cell.x + cell.y) * cell.x);
}

float noise2(vec2 point, float longitude_period) {
	vec2 cell = floor(point);
	vec2 blend = fract(point);
	blend = blend * blend * (3.0 - 2.0 * blend);
	float next_longitude = mod(cell.x + 1.0, longitude_period);
	cell.x = mod(cell.x, longitude_period);
	return mix(mix(hash21(cell), hash21(vec2(next_longitude, cell.y)), blend.x),
		mix(hash21(cell + vec2(0.0, 1.0)), hash21(vec2(next_longitude, cell.y + 1.0)), blend.x), blend.y);
}

void sky() {
	vec3 direction = normalize(EYEDIR);
	float elevation = direction.y;
	float sun_dot = max(dot(direction, sun_direction), 0.0);
	float sunset = pow(sun_dot, 5.0);
	vec3 color = mix(horizon.rgb, sunset_horizon.rgb, sunset);
	color = mix(color, high_haze.rgb, smoothstep(-0.01, 0.34, elevation));
	color = mix(color, zenith.rgb, smoothstep(0.22, 0.80, elevation));
	color = mix(color, vec3(0.171, 0.096, 0.150), smoothstep(0.0, 0.49, -elevation));

	// Wrap the cloud bands around the horizon without a seam at the longitude boundary.
	float azimuth = atan(direction.z, direction.x);
	vec2 streak = vec2((azimuth / TAU + 0.5) * 24.0 + elevation * 3.8,
		elevation * 29.0 + sin(azimuth * 3.0 + elevation * 4.2) * 1.8) + vec2(16.2, 19.1);
	float pattern = noise2(streak, 24.0) * 0.58
		+ noise2(streak * 2.0 + vec2(6.0, 2.0), 48.0) * 0.28
		+ noise2(streak * 4.0 - vec2(3.0, 7.0), 96.0) * 0.14;
	float cloud_height = smoothstep(0.02, 0.13, elevation) * (1.0 - smoothstep(0.37, 0.65, elevation));
	float cloud = smoothstep(0.49, 0.70, pattern) * cloud_height;
	float edge = smoothstep(0.48, 0.64, pattern) - smoothstep(0.64, 0.78, pattern);
	vec3 lit_cloud = mix(cloud_shadow.rgb, cloud_rim.rgb, (0.28 + 0.65 * sunset) * edge);
	color = mix(color, lit_cloud, cloud * 0.67);

	float angle = length(direction - sun_direction);
	float halo = exp(-angle * 16.0) * 0.40 + exp(-angle * angle * 780.0) * 0.44;
	color += vec3(0.98, 0.36, 0.105) * halo;
	float disc = 1.0 - smoothstep(0.028, 0.031, angle);
	vec3 sun = mix(vec3(2.2, 0.82, 0.28), vec3(3.4, 2.4, 1.35),
		smoothstep(-0.03, 0.03, elevation - sun_direction.y));
	COLOR = mix(color, sun, disc);
}
