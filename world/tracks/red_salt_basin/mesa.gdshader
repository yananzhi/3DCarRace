shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://world/drylands/geology.gdshaderinc"

void fragment() {
	vec3 n = normalize(face);
	vec3 blocks = stone(world, n);
	vec3 runoff = texture(mineral, vec2(world.x + world.z, world.y * 0.49) * 0.0075).rgb;
	float fold = world.y + world.x * 0.012 - world.z * 0.055;
	float band = texture(mineral, vec2(world.x * 0.0009, fold * 0.017)).r;
	vec3 tint = mix(vec3(0.28, 0.16, 0.145), vec3(0.52, 0.38, 0.33), band);
	ALBEDO = blocks * tint * (0.56 + 0.79 * runoff.b) + vec3(0.04, 0.018, 0.014);
	ROUGHNESS = 0.96;
}
