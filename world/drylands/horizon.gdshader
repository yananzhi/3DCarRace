shader_type sky;

uniform sampler2D panorama : source_color, repeat_enable, filter_linear;
uniform vec3 sun;
uniform float heading;
uniform vec4 earth : source_color;

void sky() {
	vec3 ray = normalize(EYEDIR);
	float elevation = asin(clamp(ray.y, -1.0, 1.0));
	float azimuth = atan(ray.z, ray.x);
	vec2 uv = vec2(azimuth / TAU + heading, clamp(0.933 - elevation * (1.866 / PI), 0.002, 0.998));
	vec3 light = texture(panorama, uv).rgb;
	float gap = length(ray - sun);
	light += vec3(0.21, 0.17, 0.10) * exp(-gap * 8.0);
	light += vec3(0.75, 0.61, 0.42) * (1.0 - smoothstep(0.005, 0.009, gap));
	COLOR = mix(earth.rgb, light, smoothstep(-0.13, -0.060, ray.y));
}
