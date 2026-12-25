shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://world/drylands/geology.gdshaderinc"

void fragment() {
	vec3 n = normalize(face);
	vec3 patch = texture(mineral, world.xz * 0.0055).rgb;
	vec3 rock = stone(world, n) * 0.61;
	float dip = world.y + dot(world.xz, vec2(0.039, -0.032)) + 3.7 * patch.r;
	vec2 seams = texture(mineral, vec2(world.x + world.z, dip * 9.0) * 0.0027).rb;
	float bed = smoothstep(0.36, 0.63, seams.x);
	vec3 tint = mix(vec3(0.63, 0.42, 0.39), vec3(1.05, 0.83, 0.69), bed);
	float varnish = smoothstep(0.48, 0.79, patch.b * 0.54 + seams.y * 0.46);
	vec3 wall = rock * tint * mix(1.0, 0.58, varnish);
	vec3 rubble = vec3(0.38, 0.25, 0.17) * (0.36 + 1.17 * rock.g);
	ALBEDO = mix(wall, rubble, smoothstep(0.64, 0.94, n.y + 0.26 * (patch.g - 0.5)));
	ROUGHNESS = 0.98;
}
