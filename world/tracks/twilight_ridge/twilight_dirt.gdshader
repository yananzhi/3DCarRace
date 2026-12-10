shader_type spatial;
render_mode diffuse_burley, cull_disabled;

varying vec2 ground_position;
varying vec3 earth_color;

float grain(vec2 p) {
	p = fract(p * vec2(0.1031, 0.11369));
	p += dot(p, p.yx + 19.19);
	return fract((p.x + p.y) * p.x);
}

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	earth_color = COLOR.rgb;
}

void fragment() {
	float footprint = max(length(dFdx(ground_position)), length(dFdy(ground_position)));
	float grit = (grain(floor(ground_position * 18.0)) - 0.5)
		* (1.0 - smoothstep(0.045, 0.16, footprint));
	float ripples = sin(ground_position.x * 3.7 + ground_position.y * 1.8
		+ sin(ground_position.y * 0.68) * 1.2) * 0.036;
	vec2 p = ground_position;
	float wash = sin(p.y * 0.084 + p.x * 0.031 + sin(p.x * 0.057) * 1.8);
	float silt = smoothstep(0.56, 0.96, wash) * (0.5 + 0.25 * sin(p.x * 0.21) + 0.25 * cos(p.y * 0.18));
	float gravel = grain(floor(p * 4.2 + vec2(sin(p.y), cos(p.x))));
	float fleck = smoothstep(0.83, 0.97, gravel) * (1.0 - smoothstep(0.09, 0.35, footprint));
	ALBEDO = earth_color * mix(vec3(0.90, 0.87, 0.86), vec3(1.12, 1.05, 0.94), silt)
		* (0.97 + grit * 0.27 + ripples + fleck * 0.14);
	ROUGHNESS = 0.98;
	SPECULAR = 0.13;
}
