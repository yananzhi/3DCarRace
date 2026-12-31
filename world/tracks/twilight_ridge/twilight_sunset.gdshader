shader_type sky;

uniform vec3 sun_direction = vec3(0.817, 0.127, -0.562);
uniform vec4 zenith : source_color = vec4(0.105, 0.205, 0.365, 1.0);
uniform vec4 high_haze : source_color = vec4(0.405, 0.473, 0.605, 1.0);
uniform vec4 horizon : source_color = vec4(0.90, 0.621, 0.526, 1.0);
uniform vec4 sunset_horizon : source_color = vec4(1.0, 0.736, 0.391, 1.0);

uniform sampler2D cloud_sky : source_color, filter_linear, repeat_enable;

void sky() {
	vec3 ray = normalize(EYEDIR);
	float height = max(ray.y, 0.0);
	float sunward = max(dot(ray, sun_direction), 0.0);
	float warm = pow(sunward, 5.0);
	vec3 haze = mix(horizon.rgb, sunset_horizon.rgb, warm);
	vec3 color = mix(haze, high_haze.rgb, smoothstep(0.015, 0.365 + warm * 0.18, height));
	color = mix(color, zenith.rgb, smoothstep(0.25, 0.94, height));
	color = mix(color, vec3(0.18, 0.115, 0.12), smoothstep(0.0, 0.40, -ray.y));

	// The photograph wraps once around the horizon. Its sunlit opening is
	// centred on the light azimuth. Fade to the sky colour at the pole.
	vec2 toward = normalize(sun_direction.xz);
	float across = dot(ray.xz, vec2(-toward.y, toward.x));
	float along = dot(ray.xz, toward);
	float azimuth = atan(across, along + 0.00001);
	float v = 1.0 - asin(clamp(height, 0.0, 1.0)) * (2.0 / PI);
	vec2 uv = vec2(0.5 + azimuth / TAU, clamp(v, 0.0005, 0.9995));
	vec3 clouds = texture(cloud_sky, uv).rgb;
	float clarity = smoothstep(0.014, 0.143, height) * (1.0 - smoothstep(0.94, 1.0, height));
	color = mix(color, clouds, 0.82 * clarity);

	float angle = length(ray - sun_direction);
	float halo = exp(-angle * 7.7) * 0.19 + exp(-angle * 43.0) * 0.48;
	color += vec3(1.0, 0.50, 0.17) * halo;
	float disc = 1.0 - smoothstep(0.005, 0.0072, angle);
	COLOR = mix(color, vec3(3.4, 2.9, 1.85), disc);
}
