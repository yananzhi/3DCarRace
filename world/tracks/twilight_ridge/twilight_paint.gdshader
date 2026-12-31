shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#include "res://world/tracks/twilight_ridge/twilight_contact.gdshaderinc"
varying vec2 point;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 cell = fract(floor(point * 25.0) * vec2(0.1031, 0.11369));
	cell += dot(cell, cell.yx + 19.19);
	float chip = fract((cell.x + cell.y) * cell.x);
	float wear = (1.0 - smoothstep(0.01, 0.10, length(fwidth(point))))
		* (0.10 * chip + 0.46 * step(0.94, chip));
	ALBEDO = COLOR.rgb * (0.92 - wear);
	ROUGHNESS = 0.69 + wear * 0.43;
	SPECULAR = 0.24;
	shade_ground(point, VERTEX, ALBEDO, EMISSION);
}
