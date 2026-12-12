shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D grass_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sand_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cliff_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 world;
varying vec3 ground_normal;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ground_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec2 p = world.xz;
	vec3 patch = texture(grain, p * 0.0047).rgb;
	float clumps = texture(grain, p * 0.052 + patch.rg * 0.75).r;
	float dry = smoothstep(-27.0, 2.0, UV.y + (clumps - 0.5) * 37.0 + (patch.b - 0.5) * 26.0);
	float bushes = smoothstep(0.21, 0.76, patch.b * 0.68 + clumps * 0.32);
	vec3 turf = texture(grass_tex, p * 0.32).rgb;
	// A cool, dark understory in the gullies, pale flowering grass on the exposed terraces.
	float turf_value = dot(turf, vec3(0.28, 0.56, 0.16));
	vec3 meadow = mix(vec3(0.248, 0.361, 0.189), vec3(0.146, 0.237, 0.135), bushes);
	meadow *= 0.65 + 1.30 * turf_value + 0.29 * clumps;
	// Wind-scoured pastures have visible, irregular bands of scrub on the slopes.
	vec2 ridge_uv = p * vec2(0.017, 0.0054) + patch.rg * 0.65;
	float heath = smoothstep(0.42, 0.63, texture(grain, ridge_uv).b);
	meadow *= mix(vec3(0.83, 0.89, 0.84), vec3(1.10, 1.04, 0.96), heath);
	meadow = mix(meadow, turf * vec3(0.77, 0.94, 0.73), 0.18);
	float wet = 1.0 - smoothstep(3.0, 17.0, UV.x + 2.4 * patch.r);
	vec3 fine_sand = texture(sand_tex, p * vec2(0.21, 0.24)).rgb;
	float mineral = dot(fine_sand, vec3(0.28, 0.57, 0.15));
	vec3 sand = vec3(0.69, 0.64, 0.525) * (0.69 + mineral * 1.03);
	sand *= mix(vec3(1.0), vec3(0.65, 0.73, 0.78), wet);
	sand *= 0.92 + 0.14 * patch.r + 0.09 * clumps;
	vec3 albedo = mix(sand, meadow, dry);
	vec3 n = normalize(ground_normal);
	float exposed = smoothstep(0.13, 0.39, 1.0 - n.y + (patch.r - 0.5) * 0.17);
	if (exposed > 0.002) {
		vec2 cliff_uv = vec2(world.x * 0.74 + world.z * 0.49, -world.y);
		vec3 bedrock = texture(cliff_tex, cliff_uv * 0.095).rgb;
		albedo = mix(albedo, mix(bedrock, vec3(dot(bedrock, vec3(0.29, 0.57, 0.14))), 0.60) * vec3(0.69, 0.78, 0.72), exposed * dry);
	}
	ALBEDO = albedo;
	ROUGHNESS = mix(0.96, 0.65, wet);
}
