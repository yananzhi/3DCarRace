shader_type spatial;
render_mode cull_disabled, specular_disabled;

void fragment() {
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb * 0.018;
	ROUGHNESS = 0.92;
}

void light() {
	float facing = abs(dot(NORMAL, LIGHT));
	float returned = pow(max(dot(LIGHT, VIEW), 0.0), 18.0);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ATTENUATION
		* (facing * 0.16 + returned * (LIGHT_IS_DIRECTIONAL ? 0.05 : 0.56));
}
