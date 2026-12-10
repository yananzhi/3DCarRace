shader_type spatial;
render_mode specular_disabled, diffuse_lambert;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 macro = texture(grain, place.xz * 0.012).rgb;
	vec3 detail = texture(grain, place.zx * 0.061).rgb;
	float vegetation = smoothstep(1.4, 5.0, place.y);
	vec3 albedo = COLOR.rgb * (0.89 + 0.20 * detail.g);
	float cover = (macro.r - 0.50) + (detail.r - 0.50) * 0.45;
	albedo *= mix(1.0, 0.81 + macro.g * 0.37 + cover * 0.64, vegetation);
	albedo += vec3(0.028, 0.018, -0.017) * cover * vegetation;
	ALBEDO = albedo;
	ROUGHNESS = 0.98;
}
