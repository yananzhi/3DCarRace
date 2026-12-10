shader_type spatial;
render_mode diffuse_lambert;

varying vec3 street_position;

void vertex() {
	street_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grain(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float noise = grain(floor(street_position.xz * 18.0)) - 0.5;
	float fade_grain = 1.0 - smoothstep(0.028, 0.092, length(fwidth(street_position.xz)));
	float lane = fract((UV.x * 4.0) + 0.5) - 0.5;
	float driving_line = exp(-lane * lane * 29.0);
	float patches = sin(street_position.x * 0.07 + cos(street_position.z * 0.17))
		* sin(street_position.z * 0.12) * 0.012;
	ALBEDO = vec3(0.18, 0.195, 0.224) + 0.030 * driving_line + 0.033 * noise * fade_grain + patches;
	ROUGHNESS = 0.86 - driving_line * 0.09;
	SPECULAR = 0.15;
}
