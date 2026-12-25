shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

#include "res://world/drylands/geology.gdshaderinc"

void fragment() {
	vec3 n = normalize(face);
	vec3 rock = stone(world, n);
	vec3 patch = texture(mineral, world.xz * 0.0072).rgb;
	float dip = world.y + world.x * 0.052 - world.z * 0.062 + 6.8 * patch.g;
	float seam = texture(mineral, vec2(world.x + world.z, dip * 8.0) * 0.0036).r;
	float oxidation = smoothstep(0.30, 0.72, seam * 0.48 + patch.b * 0.52);
	float screen = smoothstep(0.72, 0.96, abs(n.y));
	vec3 ore = mix(vec3(0.31, 0.31, 0.32), vec3(0.56, 0.34, 0.23), oxidation);
	vec3 dirt = mix(vec3(0.31, 0.26, 0.23), vec3(0.52, 0.33, 0.22), patch.r);
	ALBEDO = mix(ore, dirt, screen) * (0.18 + 1.30 * rock.g + 0.19 * patch.g);
	ROUGHNESS = 0.94;
}
