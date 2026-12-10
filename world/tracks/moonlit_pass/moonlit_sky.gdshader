shader_type sky;

uniform vec3 moon_direction = vec3(0.76, 0.25, -0.60);

float hash21(vec2 p) {
	p = fract(p * vec2(0.1031, 0.11369));
	p += dot(p, p.yx + 19.19);
	return fract((p.x + p.y) * p.x);
}

float soft_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hash21(cell), hash21(cell + vec2(1.0, 0.0)), f.x),
		mix(hash21(cell + vec2(0.0, 1.0)), hash21(cell + 1.0), f.x), f.y);
}

void sky() {
	vec3 ray = normalize(EYEDIR);
	float altitude = max(ray.y, 0.0);
	float toward = max(dot(ray, moon_direction), 0.0);
	float light_arc = pow(toward, 6.0);

	vec3 horizon = mix(vec3(0.16, 0.205, 0.255), vec3(0.23, 0.28, 0.34), light_arc);
	vec3 color = mix(horizon, vec3(0.016, 0.028, 0.054), smoothstep(0.0, 0.46, altitude));
	color += vec3(0.060, 0.072, 0.085) * pow(toward, 69.0);
	color += vec3(0.15, 0.17, 0.19) * pow(toward, 910.0);

	// A thin low cloud bank leaves open sky around the moon.
	vec2 cloud_uv = ray.xz * 3.1 + vec2(altitude * 12.0, altitude * 46.0);
	float cloud = soft_noise(cloud_uv) * 0.68 + soft_noise(cloud_uv * 2.13 + 11.3) * 0.32;
	float veil = smoothstep(0.48, 0.84, cloud) * smoothstep(0.025, 0.096, altitude);
	veil *= (1.0 - smoothstep(0.10, 0.24, altitude)) * (1.0 - smoothstep(0.992, 0.999, toward));
	color += mix(vec3(0.025, 0.031, 0.037), vec3(0.115, 0.126, 0.134), light_arc) * veil;

	vec2 stars_uv = SKY_COORDS * vec2(360.0, 180.0);
	vec2 star_cell = floor(stars_uv);
	float star_strength = hash21(star_cell + 37.1);
	float star_radius = length(fract(stars_uv) - 0.5);
	float star = step(0.9981, hash21(star_cell)) * (1.0 - smoothstep(0.07, 0.23, star_radius));
	float clear_sky = smoothstep(0.12, 0.37, altitude) * (1.0 - smoothstep(0.941, 0.993, toward));
	color += vec3(0.42, 0.48, 0.54) * star * clear_sky * (0.37 + star_strength * 0.63);

	float moon = smoothstep(0.999886, 0.99991, toward);
	if (moon > 0.0) {
		vec2 moon_map = vec2(dot(ray, normalize(cross(moon_direction, vec3(0.0, 1.0, 0.0)))), ray.y - moon_direction.y) * 170.0;
		float maria = soft_noise(moon_map * 2.4 + 49.0) * 0.22 + soft_noise(moon_map * 7.7) * 0.08;
		vec3 moonlight = vec3(1.16, 1.17, 1.12) * (1.0 - maria);
		color = mix(color, moonlight, moon);
	}
	COLOR = color;
}
