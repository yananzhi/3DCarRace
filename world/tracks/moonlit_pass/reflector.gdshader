shader_type spatial;
render_mode cull_disabled, specular_disabled;

void fragment() {
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb * 0.055;
	ROUGHNESS = 0.92;
}

void light() {
	float facing = abs(dot(NORMAL, LIGHT));
	float returned = pow(max(dot(LIGHT, VIEW), 0.0), 14.0);
	vec3 illumination = LIGHT_COLOR * ATTENUATION;
	float peak = max(illumination.r, max(illumination.g, illumination.b));
	DIFFUSE_LIGHT += illumination * facing * 0.16
		+ illumination / (1.0 + peak * 0.36) * returned * (LIGHT_IS_DIRECTIONAL ? 0.035 : 0.54);
}
