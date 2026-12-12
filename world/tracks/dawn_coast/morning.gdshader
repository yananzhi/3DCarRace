shader_type sky;

uniform sampler2D clouds : source_color, repeat_enable, filter_linear_mipmap;
uniform vec3 sun_direction;

void sky() {
	vec3 ray = normalize(EYEDIR);
	float alt = asin(clamp(ray.y, -1.0, 1.0));
	float az = atan(ray.z, ray.x) - atan(sun_direction.z, sun_direction.x);
	float photo_alt = atan(tan(clamp(alt, 0.0, 1.57)) * 1.171 / tan(asin(sun_direction.y)));
	vec3 bank = texture(clouds, vec2(az / TAU + 0.599, clamp(1.0 - photo_alt * 2.0 / PI, 0.002, 0.998))).rgb;
	float eastern = 0.5 + 0.5 * cos(az);
	float mist = exp(-max(alt, 0.0) * 8.5) * (0.21 + 0.21 * eastern);
	bank = mix(bank, vec3(0.985, 0.88, 0.745), mist);
	float separation = length(ray - sun_direction);
	bank += vec3(0.17, 0.12, 0.06) * exp(-separation * 9.0);
	bank = mix(bank, vec3(1.75, 1.60, 1.33), 1.0 - smoothstep(0.006, 0.010, separation));
	COLOR = mix(vec3(0.51, 0.66, 0.73), bank, smoothstep(-0.005, 0.009, alt));
}
