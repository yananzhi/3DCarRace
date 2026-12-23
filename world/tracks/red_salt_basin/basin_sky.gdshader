shader_type sky;

uniform sampler2D cloud_bank : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 sun_direction;

void sky() {
	vec3 ray = normalize(EYEDIR);
	float elevation = asin(clamp(ray.y, -1.0, 1.0));
	float azimuth = atan(ray.z, ray.x);
	float towards_sun = max(0.0, dot(ray, sun_direction));
	float haze = pow(1.0 - max(ray.y, 0.0), 8.0);
	vec3 upper = mix(vec3(0.155, 0.37, 0.59), vec3(0.38, 0.61, 0.75), 1.0 - max(ray.y, 0.0));
	vec3 horizon = mix(vec3(0.76, 0.78, 0.78), vec3(0.95, 0.75, 0.54), towards_sun);
	vec3 color = mix(upper, horizon, haze);
	vec3 bank = texture(cloud_bank, vec2(azimuth / TAU + 0.22,
		clamp(1.0 - max(elevation, 0.0) * 1.14, 0.008, 0.995))).rgb;
	float cloud = smoothstep(0.26, 0.82, min(bank.r, bank.g)) * smoothstep(0.018, 0.15, ray.y);
	color = mix(color, mix(vec3(0.62, 0.69, 0.76), vec3(0.96, 0.95, 0.89), bank.r), cloud * 0.77);
	float separation = length(ray - sun_direction);
	color += vec3(0.26, 0.16, 0.07) * exp(-separation * 5.1);
	color = mix(color, vec3(1.52, 1.38, 1.12), 1.0 - smoothstep(0.006, 0.012, separation));
	COLOR = mix(vec3(0.60, 0.49, 0.43), color, smoothstep(-0.053, 0.015, elevation));
}
