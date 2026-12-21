shader_type spatial;
render_mode unshaded, fog_disabled;

uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform sampler2D reefs : repeat_disable, filter_linear;
uniform vec3 sun_dir;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec3 delta = CAMERA_POSITION_WORLD - world_pos;
	float distance_m = length(delta);
	vec3 eye = normalize(delta);
	vec2 drift = vec2(0.023, -0.011) * TIME;
	vec2 wave = sin(p.yx * vec2(0.051, 0.024) + drift * 8.0);
	vec2 small = texture(noise_map, p * vec2(0.031, 0.098) + drift).rg - 0.5;
	vec2 swell = texture(noise_map, (p.yx + wave * 4.0) * vec2(0.009, 0.015) - drift * 0.5).rg - 0.5;
	vec3 normal = normalize(vec3(small.x * 0.28 + swell.x * 0.36, 1.0, small.y * 0.31 + swell.y * 0.40));
	vec2 chart = texture(reefs, p / 6400.0 + 0.5).rg;
	float shallows = clamp(chart.r + swell.y * 0.12, 0.0, 1.0);
	vec3 sea = mix(vec3(0.084, 0.238, 0.371), vec3(0.08, 0.58, 0.61), smoothstep(0.01, 0.72, shallows));
	sea = mix(sea, vec3(0.37, 0.72, 0.67), smoothstep(0.70, 0.96, shallows));
	float facing = max(0.0, dot(-eye, sun_dir));
	float grazing = pow(1.0 - clamp(dot(normal, eye), 0.0, 1.0), 3.0);
	vec3 reflected = mix(vec3(0.46, 0.48, 0.63), vec3(1.0, 0.63, 0.40), pow(facing, 7.0));
	sea = mix(sea, reflected, grazing * 0.67) + 0.062 * wave.x * swell.x;
	float glitter = max(0.0, dot(normal, normalize(sun_dir + eye)));
	sea += vec3(1.0, 0.71, 0.40) * (1.5 * pow(glitter, 440.0) + 0.21 * pow(glitter, 36.0));
	float breaker = smoothstep(0.21, 0.49, small.r + 0.48 * swell.y);
	sea += vec3(0.54, 0.67, 0.66) * breaker * (0.08 + 0.46 * shallows);
	sea *= 1.0 - chart.g * 0.30;
	vec3 horizon = mix(vec3(0.88, 0.64, 0.67), vec3(1.00, 0.64, 0.33), pow(facing, 4.0));
	vec3 far_sea = mix(horizon, vec3(0.175, 0.30, 0.46), smoothstep(0.0, 0.09, eye.y));
	ALBEDO = mix(sea, far_sea, smoothstep(420.0, 2700.0, distance_m));
}
