shader_type sky;

uniform sampler2D cloud_bank : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 sun_direction;
uniform vec4 distant_sea : source_color = vec4(0.20, 0.56, 0.72, 1.0);

void sky() {
	vec3 ray = normalize(EYEDIR);
	float altitude = asin(clamp(ray.y, -1.0, 1.0));
	float azimuth = atan(ray.z, ray.x) - atan(sun_direction.z, sun_direction.x);
	float sun_alt = asin(sun_direction.y);
	float lift = (radians(49.5) - sun_alt) / sin(2.0 * sun_alt);
	float photo_alt = altitude + lift * sin(2.0 * altitude);
	vec2 uv = vec2(azimuth / TAU + 0.599, clamp(1.0 - photo_alt / (PI * 0.5), 0.001, 0.999));
	vec3 color = texture(cloud_bank, uv).rgb;
	vec3 sea = mix(vec3(0.47, 0.67, 0.77), distant_sea.rgb, smoothstep(0.0, 0.066, -altitude));
	color = mix(sea, color, smoothstep(-0.004, 0.004, altitude));
	float angle = length(ray - sun_direction);
	color += vec3(0.10, 0.09, 0.04) * exp(-angle * 18.0);
	COLOR = mix(color, vec3(1.5, 1.48, 1.38), 1.0 - smoothstep(0.007, 0.010, angle));
}
