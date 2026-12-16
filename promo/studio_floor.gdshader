shader_type spatial;
render_mode diffuse_burley;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float radius = length(world_pos.xz);
	vec3 center = vec3(0.070, 0.061, 0.074);
	vec3 edge = vec3(0.095, 0.047, 0.052);
	vec3 col = mix(center, edge, smoothstep(2.0, 26.0, radius));
	float grain = fract(sin(dot(world_pos.xz, vec2(12.9898, 78.233))) * 43758.5453);
	col += vec3((grain - 0.5) * 0.008);
	ALBEDO = col;
	ROUGHNESS = mix(0.38, 0.76, smoothstep(2.0, 20.0, radius));
	METALLIC = 0.18;
}
