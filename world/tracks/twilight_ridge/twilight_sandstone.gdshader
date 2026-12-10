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
	// Joint faces carry vertical desert varnish; the thinner laminae mostly show on bluffs.
	vec2 p = world_position.xz;
	float dip = seam + 0.19 * p.x + 0.08 * p.y;
	float lamina = smoothstep(0.70, 0.96, sin(dip * 5.7 + sin(p.x * 0.63)));
	float wash = sin(p.x * 0.68 + sin(p.y * 0.82)) + sin(p.y * 0.97 + p.x * 0.36);
	float varnish = smoothstep(0.4, 1.84, wash) * (0.6 + 0.4 * sin(seam * 0.33));
	vec3 deposits = mix(vec3(1.0), vec3(0.72, 0.74, 0.79), varnish);
	ALBEDO = rock_color * bedding * iron * deposits * (1.0 + 0.10 * lamina * fade);
	ROUGHNESS = 0.96;
}
