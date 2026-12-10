shader_type spatial;
render_mode specular_schlick_ggx, diffuse_lambert;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D rock_face : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 p;
varying vec3 n;
void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec3 relief = texture(grain, p.xz * 0.031).rgb;
	vec3 sand = mix(vec3(0.70,0.67,0.52), vec3(0.88,0.80,0.61), smoothstep(0.4,2.1,p.y));
	sand *= 0.93 + relief.r * 0.13;
	float grass = smoothstep(1.8,4.2,p.y + (relief.b - 0.5) * 2.1);
	vec3 foliage = COLOR.rgb * vec3(0.68,0.76,0.65) * (0.83 + relief.g * 0.28);
	vec3 color = mix(sand, foliage, grass);
	vec3 weights = pow(abs(normalize(n)),vec3(4.0));
	weights /= max(dot(weights,vec3(1.0)),0.001);
	vec3 stone = weights.x * texture(rock_face, p.zy * 0.12).rgb + weights.y * texture(rock_face, p.xz * 0.12).rgb
		+ weights.z * texture(rock_face, p.xy * 0.12).rgb;
	float shelf = 1.0 - smoothstep(0.61,0.87,n.y + (relief.g - 0.5) * 0.20);
	float dry = smoothstep(0.4,2.9,p.y);
	color = mix(color, (vec3(0.21,0.23,0.22) + stone * 0.66) * mix(0.53,1.0,dry), shelf);
	ALBEDO = color;
	ROUGHNESS = mix(0.49,0.96,dry);
}
