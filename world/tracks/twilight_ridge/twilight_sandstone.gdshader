shader_type spatial;
render_mode diffuse_burley, specular_disabled, cull_disabled;

varying vec3 world_position;
varying vec3 rock_color;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	rock_color = COLOR.rgb;
}

void fragment() {
	float seam = world_position.y + 0.22 * sin(world_position.x * 0.23 + world_position.z * 0.11)
		+ 0.13 * sin(world_position.z * 0.67);
	float fine = abs(fract(seam * 1.38) - 0.5);
	float fade = 1.0 - smoothstep(0.06, 0.42, fwidth(seam));
	float bedding = 0.92 + 0.10 * sin(seam * 1.57) + 0.04 * sin(seam * 4.7);
	bedding += (0.033 - smoothstep(0.34, 0.48, fine) * 0.10) * fade;
	vec3 iron = mix(vec3(0.92, 0.71, 0.69), vec3(1.10, 0.98, 0.87),
		sin(seam * 0.91) * 0.5 + 0.5);
	ALBEDO = rock_color * bedding * iron;
	ROUGHNESS = 0.96;
}
