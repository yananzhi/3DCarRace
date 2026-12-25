shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://world/drylands/geology.gdshaderinc"

uniform int region;
uniform sampler2D meadow : source_color, filter_linear_mipmap, repeat_enable;

void fragment() {
	vec3 normal = normalize(face);
	vec2 p = world.xz;
	vec3 patches = texture(mineral, p*0.0038).rgb;
	float cover = texture(meadow, p*.029 + .064*patches.rg).g;
	float flecks = texture(mineral, p*.021).b;
	vec3 hill = mix(vec3(.22,.155,.043),vec3(.49,.39,.129),patches.b);
	vec3 wall = stone(world,normal);
	if (region == 1) {
		hill = mix(vec3(.09,.18,.066),vec3(.30,.36,.135),patches.r);
		wall *= vec3(.43,.50,.55);
	} else if (region == 2) {
		hill = mix(vec3(.045,.137,.08),vec3(.18,.32,.14),patches.g);
		wall *= vec3(.31,.40,.39);
	}
	float cut = 1.0 - smoothstep(.42,.83,normal.y+.25*(flecks-.5));
	vec3 soil = hill * (.34 + .91*cover + .46*flecks);
	ALBEDO = mix(soil, wall, cut);
	ROUGHNESS = .95;
}
