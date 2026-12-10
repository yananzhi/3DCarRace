shader_type spatial;
render_mode specular_disabled, diffuse_lambert;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D rock_face : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 place;
varying vec3 slope;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	slope = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 broad = texture(grain, place.xz * 0.0078).rgb;
	vec3 leaves = texture(grain, place.zx * 0.053).rgb;
	float trees = clamp(0.22 + 0.54 * broad.b + (broad.r - 0.5) * 1.18, 0.0, 1.0);
	vec3 grove = mix(vec3(0.13,0.28,0.205), vec3(0.43,0.51,0.26), trees);
	grove *= 0.82 + leaves.g * 0.31 + (leaves.r - 0.5) * 0.34;
	vec3 w = pow(abs(normalize(slope)), vec3(4.0));
	w /= max(dot(w,vec3(1.0)), 0.001);
	vec3 rock = w.x * texture(rock_face, place.zy * 0.048).rgb + w.y * texture(rock_face, place.xz * 0.048).rgb
		+ w.z * texture(rock_face, place.xy * 0.048).rgb;
	float bare = 1.0 - smoothstep(0.47,0.78,slope.y + 0.32*(broad.r-0.5));
	vec3 stone_tint = mix(vec3(0.255,0.32,0.314), vec3(0.42,0.435,0.37), broad.b);
	ALBEDO = mix(grove, stone_tint * (0.67 + 1.06 * dot(rock,vec3(0.30,0.59,0.11))), bare);
	ROUGHNESS = 0.97;
}
