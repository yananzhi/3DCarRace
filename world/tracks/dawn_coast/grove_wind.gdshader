shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D foliage : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float phase = TIME * 1.72 + dot(origin.xz, vec2(0.071, 0.057));
	float gust = 0.076 + 0.074 * sin(phase) + 0.029 * sin(phase * 1.81 + 0.8);
	vec3 wind = vec3(0.78, 0.0, 0.63) * gust * UV2.x;
	// MultiMesh stores rotated and scaled axes. Convert the common world wind to those axes.
	vec3 right = MODEL_MATRIX[0].xyz;
	vec3 up = MODEL_MATRIX[1].xyz;
	vec3 back = MODEL_MATRIX[2].xyz;
	VERTEX += vec3(dot(wind, right) / dot(right, right),
		dot(wind, up) / dot(up, up), dot(wind, back) / dot(back, back));
}

void fragment() {
	vec4 leaf = texture(foliage, UV);
	ALBEDO = COLOR.rgb * leaf.rgb;
	ROUGHNESS = 0.96;
	EMISSION = ALBEDO * 0.03;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = mix(0.39, 0.29, smoothstep(55.0, 230.0, length(VERTEX)));
}
