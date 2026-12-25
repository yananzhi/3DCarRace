shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://world/drylands/geology.gdshaderinc"

uniform sampler2D turf : source_color, repeat_enable, filter_linear_mipmap;

void fragment() {
	vec3 n = normalize(face);
	vec2 uv = world.xz;
	vec3 macro = texture(mineral, uv * 0.0036).rgb;
	vec2 grain = texture(mineral, uv * vec2(0.016, 0.008) + macro.rg * 0.34).rb;
	vec3 field = texture(turf, uv * 0.021).rgb;
	float dry = macro.b * 0.52 + grain.x * 0.33 + field.r * 0.15 + world.y * 0.0015;
	vec3 grass = mix(vec3(0.15, 0.20, 0.092), vec3(0.47, 0.328, 0.155), smoothstep(0.32, 0.67, dry));
	grass *= 0.35 + 1.15 * field.g + 0.36 * grain.y;
	float ledge = 1.0 - smoothstep(0.37, 0.65, n.y + 0.31 * (grain.x - 0.5));
	vec3 rock = stone(world, n) * vec3(0.48, 0.48, 0.46);
	ALBEDO = mix(grass, rock, ledge) * mix(0.62, 1.0, smoothstep(0.28, 0.54, macro.r));
	ROUGHNESS = 0.95;
}
